// SPDX-License-Identifier: GPL-2.0-or-later
// ZxR card-only PCM devices: Direct Stereo, What U Hear, DBpro optical
// PCM 4/5 and DBpro capture PCM 3/6. Included by cards/z/z_pcm.c.
//
// The family engine (PCM 0 and the shared PCM callbacks) lives above this
// include; the profile data at the bottom attaches it to the ZxR.

#define ZXR_DIRECT_PCM		1
#define ZXR_OPTICAL_PCM		4
#define ZXR_PASSTHROUGH_PCM	5
#define ZXR_OPTICAL_PIN		0x0c
#define ZXR_RATE_MAX_6CH	96000

static bool zxr_optical_available(struct creative_chip *chip)
{
	u16 gcap;
	unsigned int inputs, outputs;

	if (!(chip->codec_ok_mask & BIT(CREATIVE_SPDIF_CAD)))
		return false;
	gcap = creative_hda_readw(chip, AZX_REG_GCAP);
	inputs = FIELD_GET(AZX_GCAP_ISS, gcap);
	outputs = FIELD_GET(AZX_GCAP_OSS, gcap);
	/* Reserve the first two outputs for analog and controller transfers. */
	return gcap != U16_MAX && inputs + 2 <= CREATIVE_OPT_STREAM_IDX &&
	       inputs + outputs > CREATIVE_OPT_STREAM_IDX;
}

/*
 * The DBpro input converters (codec 2 ADC 0x09 / pin 0x0e for TOSLINK, ADC
 * 0x08 / pin 0x11 for the RCA jacks) each need one HDA input descriptor.
 * The first is free at 0xa0; the second is 0xe0 and is only usable when the
 * controller reports four input descriptors (otherwise it is the first
 * playback descriptor).
 *
 * The PCMs are registered even when the DBpro is absent at probe: a capture
 * prepare then finds/wakes it (creative_zxr_dbpro_ready), so a DBpro that
 * connects or wakes later still works. Opening one while it is absent
 * succeeds, and prepare returns -ENODEV.
 */
static bool zxr_dbpro_input_available(struct creative_chip *chip,
				      unsigned int slot)
{
	unsigned int idx = slot == ZXR_XCAP_OPTICAL_IN ? 1 : 3;
	unsigned int base = CREATIVE_CAP_STREAM_BASE + 0x20 * idx;

	return base < chip->playback_stream_base;
}

static void zxr_dbpro_capture_init(struct creative_chip *chip)
{
	/*
	 * Register the DBpro capture PCMs only when the board was present at
	 * probe (STATESTS bit 2; a merely asleep DBpro still sets it). Without
	 * it, WirePlumber probing the profiles would open PCM 3/6, hit the
	 * -ENODEV prepare, and then send the hw_free verbs to the absent codec
	 * (two ~100 ms timeouts per close, enough to mark the card hung).
	 */
	if (!(chip->codec_mask & BIT(ZXR_DBPRO_CAD))) {
		dev_info(chip->dev,
			 "ZxR: DBpro not present at probe; PCM 3/6 not registered\n");
		return;
	}
	if (zxr_dbpro_input_available(chip, ZXR_XCAP_OPTICAL_IN) &&
	    !creative_xcap_new_device(chip, ZXR_XCAP_OPTICAL_IN,
					  ZXR_OPTICAL_IN_PCM))
		dev_info(chip->dev,
			 "ZxR: PCM 3 is DBpro optical in (48 kHz stereo)\n");
	if (zxr_dbpro_input_available(chip, ZXR_XCAP_LINE_IN) &&
	    !creative_xcap_new_device(chip, ZXR_XCAP_LINE_IN,
					  ZXR_LINE_IN_PCM))
		dev_info(chip->dev,
			 "ZxR: PCM 6 is DBpro RCA line in (48 kHz stereo)\n");
	else if (!zxr_dbpro_input_available(chip, ZXR_XCAP_LINE_IN))
		dev_info(chip->dev,
			 "ZxR: no free input descriptor for DBpro line in\n");
}

static void zxr_optical_pcm_init(struct creative_chip *chip, size_t buffer)
{
	const struct z_pcm_profile *p = z_pcm_profile(chip);
	struct snd_pcm *pcm;
	int err;

	if (!zxr_optical_available(chip))
		return;
	err = snd_pcm_new(chip->card, "Sound Blaster ZxR DBpro Optical Out",
			  p->optical_out_pcm, 1, 0, &pcm);
	if (!err) {
		err = creative_opt_iec958_new(chip, pcm->device);
		if (err)
			snd_device_free(chip->card, pcm);
	}
	if (err) {
		dev_warn(chip->dev, "ZxR: optical PCM unavailable (%d)\n", err);
		return;
	}
	strscpy(pcm->name, "Sound Blaster ZxR DBpro Optical Out", sizeof(pcm->name));
	pcm->private_data = chip;
	snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_PLAYBACK, &zxr_pcm_ops);
	snd_pcm_lib_preallocate_pages_for_all(pcm, SNDRV_DMA_TYPE_DEV,
					      chip->dev, buffer, buffer);
	creative_pcm_track(chip, pcm);

	err = snd_pcm_new(chip->card,
			  "Sound Blaster ZxR DBpro Optical Passthrough",
			  p->passthrough_pcm, 1, 0, &pcm);
	if (err) {
		dev_warn(chip->dev, "ZxR: optical passthrough PCM unavailable (%d)\n", err);
		return;
	}
	strscpy(pcm->name, "Sound Blaster ZxR DBpro Optical Passthrough", sizeof(pcm->name));
	pcm->private_data = chip;
	snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_PLAYBACK, &zxr_pcm_ops);
	snd_pcm_lib_preallocate_pages_for_all(pcm, SNDRV_DMA_TYPE_DEV,
					      chip->dev, 0, buffer);
	creative_pcm_track(chip, pcm);

	err = creative_spdif_add_controls(chip);
	if (err)
		dev_warn(chip->dev, "ZxR: optical controls not added (%d)\n", err);
}


static int zxr_pcm_add_devices(struct creative_chip *chip)
{
	const struct z_pcm_profile *p = z_pcm_profile(chip);
	size_t buffer = creative_dma_size(chip, CREATIVE_PCM_BDL_MAX * ZXR_BDL_ENTRY_BYTES);
	struct snd_pcm *pcm;
	int err;

	if (p->direct_pcm != 0xff) {
		err = snd_pcm_new(chip->card, "ZxR Direct Stereo",
				  p->direct_pcm, 1, 0, &pcm);
		if (err)
			return err;
		strscpy(pcm->name, "ZxR Direct Stereo", sizeof(pcm->name));
		pcm->private_data = chip;
		creative_pcm_track(chip, pcm);
		snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_PLAYBACK, &zxr_pcm_ops);
		snd_pcm_lib_preallocate_pages_for_all(pcm, SNDRV_DMA_TYPE_DEV,
						      chip->dev, 0, buffer);
	}
	if (p->wuh_pcm != 0xff)
		zxr_wuh_pcm_init(chip);
	zxr_optical_pcm_init(chip, buffer);
	zxr_dbpro_capture_init(chip);
	return 0;
}

int creative_zxr_pcm_init(struct creative_chip *chip)
{
	int err = z_pcm_init_base(chip);

	if (err)
		return err;
	return zxr_pcm_add_devices(chip);
}

static int zxr_optical_clear_locked(struct creative_chip *chip)
{
	int pin_err, detach_err, mode_err;

	lockdep_assert_held(&chip->z.mutex);
	lockdep_assert_held(&chip->spdif_mutex);
	WRITE_ONCE(chip->zxr.optical_ready, false);
	zxr_pcm_format(chip, ZXR_PCM_OPTICAL, 0);
	chip->zxr.optical_nonaudio = false;
	chip->spdif_out_sent = 0;
	if (!chip->zxr.optical_touched)
		return 0;
	if (!chip->corb_buf || !(chip->codec_ok_mask & BIT(CREATIVE_SPDIF_CAD)) ||
	    pci_dev_is_disconnected(chip->pci) || creative_dead(chip))
		return -ENODEV;

	/* A command can take effect even if its response was lost. */
	pin_err = creative_spdif_verb(chip, ZXR_OPTICAL_PIN, AC_VERB_SET_PIN_WIDGET_CONTROL, 0);
	detach_err = creative_spdif_verb(chip, CREATIVE_SPDIF_OUT_NID, AC_VERB_SET_CHANNEL_STREAMID, 0);
	mode_err = creative_spdif_out_verb(chip, AC_VERB_SET_DIGI_CONVERT_1, CREATIVE_SPDIF_DIG1_PCM);
	if (!pin_err && !detach_err && !mode_err)
		chip->zxr.optical_touched = false;
	return pin_err ?: detach_err ?: mode_err;
}

static void zxr_optical_error_locked(struct creative_chip *chip, int err)
{
	int cleanup = zxr_optical_clear_locked(chip);

	/* Do not turn repeated DBpro transport errors into a card-wide hang. */
	chip->zxr.optical_retry_blocked = true;
	dev_warn_ratelimited(chip->dev, "ZxR: DBpro transport error (%d), cleanup %d\n",
			     err, cleanup);
}

static int zxr_optical_setup(struct creative_chip *chip)
{
	bool stayed_asleep = false;
	ktime_t deadline;
	int err;

	lockdep_assert_held(&chip->z.mutex);
	if (READ_ONCE(chip->zxr.optical_ready))
		return 0;
	if (chip->zxr.optical_retry_blocked)
		return -EIO;
	if (!zxr_optical_available(chip))
		return -ENODEV;
	mutex_lock(&chip->spdif_mutex);
	/* Share one D0 polling budget across the function group and widgets. */
	deadline = ktime_add_ms(ktime_get(), 2000);
	/* Widgets cannot enter D0 while their audio function group sleeps. */
	err = creative_zxr_wake_dbpro_node(chip, 0x01, deadline, &stayed_asleep);
	if (!err)
		chip->zxr.optical_touched = true;
	err = err ?: creative_spdif_out_verb(chip, AC_VERB_SET_DIGI_CONVERT_3, 0x80);
	err = err ?: creative_zxr_wake_dbpro_node(chip, CREATIVE_SPDIF_OUT_NID,
						deadline, &stayed_asleep);
	err = err ?: creative_zxr_wake_dbpro_node(chip, ZXR_OPTICAL_PIN,
						 deadline, &stayed_asleep);
	err = err ?: creative_spdif_verb(chip, CREATIVE_SPDIF_OUT_NID,
				   AC_VERB_SET_CHANNEL_STREAMID, 0);
	err = err ?: creative_spdif_out_verb(chip, AC_VERB_SET_DIGI_CONVERT_1, 0x10);
	err = err ?: creative_spdif_out_verb(chip, AC_VERB_SET_STREAM_FORMAT >> 8,
				       0x0010);
	err = err ?: creative_spdif_out_verb(chip, AC_VERB_SET_DIGI_CONVERT_1, 0x11);
	err = err ?: creative_spdif_out_verb(chip, AC_VERB_SET_DIGI_CONVERT_1,
				       CREATIVE_SPDIF_DIG1_PCM);
	err = err ?: creative_spdif_verb(chip, CREATIVE_SPDIF_OUT_NID,
				   AC_VERB_SET_DIGI_CONVERT_2, 0x12);
	err = err ?: creative_spdif_verb(chip, CREATIVE_SPDIF_OUT_NID,
				   AC_VERB_SET_CVT_CHAN_COUNT, 1);
	err = err ?: creative_spdif_out_verb(chip, AC_VERB_SET_DIGI_CONVERT_3, 0x80);
	err = err ?: creative_spdif_verb(chip, ZXR_OPTICAL_PIN,
				   AC_VERB_SET_PIN_WIDGET_CONTROL, AC_PINCTL_OUT_EN);
	if (!err) {
		chip->spdif_out = true;
		WRITE_ONCE(chip->zxr.optical_ready, true);
		dev_info(chip->dev, "ZxR: DBpro optical path confirmed in D0\n");
	} else if (!stayed_asleep) {
		zxr_optical_error_locked(chip, err);
	} else {
		int cleanup = zxr_optical_clear_locked(chip);

		if (cleanup) {
			chip->zxr.optical_retry_blocked = true;
			dev_warn(chip->dev, "ZxR: DBpro cleanup incomplete (%d)\n", cleanup);
		}
	}
	mutex_unlock(&chip->spdif_mutex);
	return err;
}

void creative_zxr_optical_shutdown(struct creative_chip *chip)
{
	int err;

	mutex_lock(&chip->spdif_mutex);
	err = zxr_optical_clear_locked(chip);
	chip->zxr.optical_retry_blocked = false;
	mutex_unlock(&chip->spdif_mutex);
	if (err)
		dev_warn(chip->dev, "ZxR: DBpro shutdown incomplete (%d)\n", err);
}

/* DBpro capture descriptors (ZxR only) */
static const struct creative_xcap zxr_xcaps[2] = {
	{ .name = "Sound Blaster ZxR DBpro Optical In", .base = 0xa0, .tag = 4,
	  .cad = ZXR_DBPRO_CAD, .nid = 0x09,
	  .rates = SNDRV_PCM_RATE_44100 | SNDRV_PCM_RATE_48000 |
		   SNDRV_PCM_RATE_88200 | SNDRV_PCM_RATE_96000,
	  .rate_min = 44100, .rate_max = 96000,
	  .signal_pin = 0x0e, .in_pin = 0x0e },
	{ .name = "Sound Blaster ZxR DBpro Rear RCA In", .base = 0xe0, .tag = 5,
	  .cad = ZXR_DBPRO_CAD, .nid = 0x08,
	  .rates = SNDRV_PCM_RATE_44100 | SNDRV_PCM_RATE_48000 |
		   SNDRV_PCM_RATE_88200 | SNDRV_PCM_RATE_96000,
	  .rate_min = 44100, .rate_max = 96000,
	  .in_pin = 0x11, .in_pin_amp = true },
};


const struct creative_xcap *creative_zxr_xcap_desc(unsigned int i)
{
	return &zxr_xcaps[i - ZXR_XCAP_OPTICAL_IN];
}


const struct z_pcm_profile zxr_pcm_profile = {
	.direct_pcm = ZXR_DIRECT_PCM,
	.optical_in_pcm = ZXR_OPTICAL_IN_PCM,
	.optical_out_pcm = ZXR_OPTICAL_PCM,
	.passthrough_pcm = ZXR_PASSTHROUGH_PCM,
	.wuh_pcm = CREATIVE_XCAP_WUH + 1,
	.pcm0_channels = 6,
	.rate_max = 192000,
	.rate_max_6ch = ZXR_RATE_MAX_6CH,
	.rates = SNDRV_PCM_RATE_44100 | SNDRV_PCM_RATE_48000 |
		 SNDRV_PCM_RATE_88200 | SNDRV_PCM_RATE_96000,
	.pcm0_capture = true,
	.main_optical = false,
	.wuh_6ch = true,
	.tag = "ZxR",
	.pcm0_name = "ZxR ACM",
	.wuh_name = "ZxR What U Hear",
	.xcap_desc = creative_zxr_xcap_desc,
};
