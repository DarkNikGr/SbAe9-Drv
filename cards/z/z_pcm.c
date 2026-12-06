// SPDX-License-Identifier: GPL-2.0-or-later
// Z-family PCM engine: analog/Direct/optical playback, ACM mic, What U Hear.
//
// C5 moved the family engine out of cards/z/zxr/zxr_pcm.c. The card file is
// included at the end and keeps the DBpro/optical PCM 4/5/6 devices and the
// ZxR-specific descriptors. Device numbers, rates and channel maps come from
// struct z_pcm_profile (z.h); the ZxR profile preserves the old constants.

#include <linux/bitfield.h>
#include <linux/interrupt.h>
#include <linux/sizes.h>
#include <sound/pcm_params.h>


static const struct z_pcm_profile z_pcm_default = {
	.direct_pcm = 0xff,
	.optical_in_pcm = 3,
	.optical_out_pcm = 4,
	.passthrough_pcm = 0xff,
	.wuh_pcm = 2,
	.pcm0_channels = 2,
	.rate_max = 192000,
	.rate_max_6ch = 96000,
	.rates = SNDRV_PCM_RATE_44100 | SNDRV_PCM_RATE_48000 |
		 SNDRV_PCM_RATE_88200 | SNDRV_PCM_RATE_96000,
	.pcm0_capture = false,
	.main_optical = true,
	.wuh_6ch = false,
	.tag = "Z",
};

const struct z_pcm_profile *z_pcm_profile(const struct creative_chip *chip)
{
	const struct z_card_desc *d = z_card(chip);

	return d && d->pcm ? d->pcm : &z_pcm_default;
}

const struct creative_xcap *z_pcm_xcap_desc(const struct creative_chip *chip,
					    unsigned int i)
{
	const struct z_pcm_profile *p = z_pcm_profile(chip);

	return p->xcap_desc ? p->xcap_desc(i) : NULL;
}

unsigned int z_pcm_xcap_idx_for_device(const struct creative_chip *chip,
				       unsigned int device)
{
	const struct z_pcm_profile *p = z_pcm_profile(chip);

	if (p->wuh_pcm != 0xff && device == p->wuh_pcm)
		return CREATIVE_XCAP_WUH;
	if (p->xcap_idx_for_device)
		return p->xcap_idx_for_device(chip, device);
	return CREATIVE_XCAP_WUH;
}

#define Z_PCM_CAPTURE_NID		0x07

/* A CTHDA BDL entry must not cross a 4 KiB boundary (snd_hda_intel's
 * AZX_DCAPS_4K_BDLE_BOUNDARY), so every entry is at most one page. A period
 * is split into one entry per page segment; only the entry that ends a
 * period carries the completion interrupt, so ALSA still sees one period
 * per period. This makes any frame-aligned period work, not only 4 KiB
 * multiples: the 6-channel 12/24-byte frames no longer force 12 KiB.
 *
 * The range is bounded by the BDL page-split budget: a period is at most
 * one page (4 KiB), the ring is up to 32 periods (128 KiB), and the BDL
 * allows 64 entries (two per period when a boundary falls mid-page). The
 * 256-byte floor is 64 frames of S16 stereo (512 bytes for S32, 768/1536
 * bytes for 6 channels), which covers the 64/128/256-frame ASIO-sized
 * buffers. Periods step by 128 bytes because a BDL entry address must be
 * 128-byte aligned; with the frame size this also keeps every split entry
 * aligned for the DSP slots.
 */
#define Z_PCM_PERIOD_BYTES_MIN	256
#define Z_PCM_PERIOD_BYTES_STEP	128
/* One page per period keeps the BDL page-split bounded; large rings come
 * from up to 32 periods, so low latency and 128 KiB buffers both work. */
#define Z_PCM_PERIOD_BYTES_MAX	SZ_4K
#define Z_PCM_PERIODS_MAX		32
#define Z_PCM_BUFFER_BYTES_MAX	(Z_PCM_PERIODS_MAX * SZ_4K)
/* Capture periods stay <= one page: a larger arbitrary period can split
 * into many BDL entries and overflow the ring. Low-latency small periods
 * and large buffers (32 periods) both remain available. */
#define Z_PCM_CAP_PERIOD_BYTES_MAX SZ_4K
#define Z_PCM_CAP_PERIODS_MAX 32
#define Z_PCM_CAP_BUFFER_BYTES_MAX (Z_PCM_CAP_PERIODS_MAX * SZ_4K)


/* Windows' 5.1 order: FL FR FC LFE RL RR. Pin 0x10 carries C/LFE and
 * pin 0x11 rear, the reverse of ALSA's default pin order.
 */
static const struct snd_pcm_chmap_elem z_chmaps[] = {
	{ .channels = 2, .map = { SNDRV_CHMAP_FL, SNDRV_CHMAP_FR } },
	{ .channels = 6, .map = { SNDRV_CHMAP_FL, SNDRV_CHMAP_FR,
				  SNDRV_CHMAP_FC, SNDRV_CHMAP_LFE,
				  SNDRV_CHMAP_RL, SNDRV_CHMAP_RR } },
	{ }
};

static const unsigned int z_ch_list[] = { 2, 6 };
static const struct snd_pcm_hw_constraint_list z_ch_constraint = {
	.count = ARRAY_SIZE(z_ch_list),
	.list = z_ch_list,
};

static const struct snd_pcm_hardware z_pcm_hardware = {
	.info = SNDRV_PCM_INFO_MMAP | SNDRV_PCM_INFO_MMAP_VALID |
		SNDRV_PCM_INFO_INTERLEAVED,
	.formats = SNDRV_PCM_FMTBIT_S16_LE | SNDRV_PCM_FMTBIT_S32_LE,
	.subformats = SNDRV_PCM_SUBFMTBIT_MSBITS_24,
	/* Rates common to the ACM DAC and ADC; open adds their own rates. */
	.rates = SNDRV_PCM_RATE_44100 | SNDRV_PCM_RATE_48000 |
		 SNDRV_PCM_RATE_88200 | SNDRV_PCM_RATE_96000,
	.rate_min = 44100,
	.rate_max = 96000,
	.channels_min = 2,
	.channels_max = 2,
	.buffer_bytes_max = Z_PCM_BUFFER_BYTES_MAX,
	.period_bytes_min = Z_PCM_PERIOD_BYTES_MIN,
	.period_bytes_max = Z_PCM_PERIOD_BYTES_MAX,
	.periods_min = 2,
	.periods_max = Z_PCM_PERIODS_MAX,
};

static bool z_pcm_optical_available(struct creative_chip *chip)
{
	const struct z_pcm_profile *p = z_pcm_profile(chip);

	return !p->optical_available || p->optical_available(chip);
}

static int z_pcm_optical_setup(struct creative_chip *chip)
{
	const struct z_pcm_profile *p = z_pcm_profile(chip);

	return p->optical_setup ? p->optical_setup(chip) : 0;
}

static void z_pcm_optical_error(struct creative_chip *chip, int err)
{
	const struct z_pcm_profile *p = z_pcm_profile(chip);

	if (p->optical_error)
		p->optical_error(chip, err);
}

static enum z_pcm_path z_pcm_path(struct snd_pcm_substream *substream)
{
	struct creative_chip *chip = snd_pcm_substream_chip(substream);
	const struct z_pcm_profile *p = z_pcm_profile(chip);

	if (substream->stream == SNDRV_PCM_STREAM_PLAYBACK)
		return substream->pcm->device == p->optical_out_pcm ||
		       (p->passthrough_pcm != 0xff &&
			substream->pcm->device == p->passthrough_pcm) ?
		       Z_PCM_OPTICAL : Z_PCM_PLAYBACK;
	return p->wuh_pcm != 0xff && substream->pcm->device == p->wuh_pcm ?
	       Z_PCM_WUH : Z_PCM_MIC;
}

static unsigned int z_pcm_base(struct creative_chip *chip,
				 enum z_pcm_path path)
{
	if (path == Z_PCM_OPTICAL)
		return CREATIVE_OPT_STREAM_BASE;
	if (path == Z_PCM_WUH)
		return creative_xcaps[CREATIVE_XCAP_WUH].base;
	return path == Z_PCM_MIC ? CREATIVE_CAP_STREAM_BASE :
	       chip->playback_stream_base;
}

static u16 *z_pcm_configured(struct creative_chip *chip,
			       enum z_pcm_path path)
{
	if (path == Z_PCM_OPTICAL)
		return &chip->opt_format;
	if (path == Z_PCM_WUH)
		return &chip->z.wuh_format;
	return path == Z_PCM_MIC ? &chip->cap_format : &chip->pb_format;
}

static int z_card_ready(struct creative_chip *chip)
{
	if (creative_dead(chip) || READ_ONCE(chip->unloading) ||
	    pci_dev_is_disconnected(chip->pci))
		return -ENODEV;
	if (READ_ONCE(chip->suspended) || !READ_ONCE(chip->dsp_done))
		return -EBUSY;
	return 0;
}

static int z_pcm_ready(struct creative_chip *chip, enum z_pcm_path path)
{
	const struct z_pcm_profile *p = z_pcm_profile(chip);

	if (path == Z_PCM_OPTICAL && !p->main_optical &&
	    !READ_ONCE(chip->zxr.optical_ready))
		return -ENODEV;
	return z_card_ready(chip);
}

void z_pcm_format(struct creative_chip *chip, enum z_pcm_path path,
			   u16 format)
{
	unsigned long flags;

	spin_lock_irqsave(&chip->z.start_lock, flags);
	WRITE_ONCE(*z_pcm_configured(chip, path), format);
	spin_unlock_irqrestore(&chip->z.start_lock, flags);
}

/* 5.1 is limited to 96 kHz; stereo keeps the 192 kHz rate. */
static int z_rule_rate_by_ch(struct snd_pcm_hw_params *params,
			       struct snd_pcm_hw_rule *rule)
{
	struct snd_interval *ch = hw_param_interval(params,
						    SNDRV_PCM_HW_PARAM_CHANNELS);
	struct snd_interval *rate = hw_param_interval(params,
						      SNDRV_PCM_HW_PARAM_RATE);
	unsigned int max6 = (unsigned int)(unsigned long)rule->private;
	struct snd_interval merge = { .min = 44100, .max = max6,
				      .integer = 1 };

	if (ch->min <= 2)
		return 0;
	return snd_interval_refine(rate, &merge);
}

static int z_rule_ch_by_rate(struct snd_pcm_hw_params *params,
			       struct snd_pcm_hw_rule *rule)
{
	struct snd_interval *ch = hw_param_interval(params,
						    SNDRV_PCM_HW_PARAM_CHANNELS);
	struct snd_interval *rate = hw_param_interval(params,
						      SNDRV_PCM_HW_PARAM_RATE);
	unsigned int max6 = (unsigned int)(unsigned long)rule->private;
	struct snd_interval stereo = { .min = 2, .max = 2, .integer = 1 };

	if (rate->min <= max6)
		return 0;
	return snd_interval_refine(ch, &stereo);
}

static int z_pcm_open(struct snd_pcm_substream *substream)
{
	struct creative_chip *chip = snd_pcm_substream_chip(substream);
	struct snd_pcm_runtime *runtime = substream->runtime;
	struct snd_pcm_hardware *hw = &runtime->hw;
	const struct z_pcm_profile *p = z_pcm_profile(chip);
	enum z_pcm_path path = z_pcm_path(substream);
	int err;

	err = z_card_ready(chip);
	if (err)
		return err;
	*hw = z_pcm_hardware;
	hw->rates = p->rates;
	if (substream->stream == SNDRV_PCM_STREAM_CAPTURE) {
		hw->periods_max = Z_PCM_CAP_PERIODS_MAX;
		hw->buffer_bytes_max = Z_PCM_CAP_BUFFER_BYTES_MAX;
		hw->period_bytes_max = Z_PCM_CAP_PERIOD_BYTES_MAX;
	}
	switch (path) {
	case Z_PCM_OPTICAL:
		if (p->passthrough_pcm != 0xff &&
		    substream->pcm->device == p->passthrough_pcm)
			hw->formats = SNDRV_PCM_FMTBIT_S16_LE;
		break;
	case Z_PCM_PLAYBACK: /* DACs 0x02 and 0x06 both report 0x000a05e0 */
		if (p->rate_max >= 192000) {
			hw->rates |= SNDRV_PCM_RATE_192000;
			hw->rate_max = p->rate_max;
		}
		if (substream->pcm->device == 0 && p->pcm0_channels > 2) {
			/* Processed PCM 0: stereo or 5.1 through the DSP. */
			hw->channels_max = p->pcm0_channels;
			err = snd_pcm_hw_constraint_list(runtime, 0,
					SNDRV_PCM_HW_PARAM_CHANNELS,
					&z_ch_constraint);
			if (err < 0)
				return err;
			err = snd_pcm_hw_rule_add(runtime, 0,
					SNDRV_PCM_HW_PARAM_RATE,
					z_rule_rate_by_ch,
					(void *)(unsigned long)p->rate_max_6ch,
					SNDRV_PCM_HW_PARAM_CHANNELS, -1);
			if (err < 0)
				return err;
			err = snd_pcm_hw_rule_add(runtime, 0,
					SNDRV_PCM_HW_PARAM_CHANNELS,
					z_rule_ch_by_rate,
					(void *)(unsigned long)p->rate_max_6ch,
					SNDRV_PCM_HW_PARAM_RATE, -1);
			if (err < 0)
				return err;
		}
		break;
	case Z_PCM_MIC: /* ADC 0x07: PCM capability 0x000a01e4 */
		hw->rates |= SNDRV_PCM_RATE_16000;
		hw->rate_min = 16000;
		break;
	case Z_PCM_WUH:
		hw->formats = SNDRV_PCM_FMTBIT_S32_LE;
		hw->rates = SNDRV_PCM_RATE_48000;
		hw->rate_min = 48000;
		hw->rate_max = 48000;
		/* Windows reconfigures this capture endpoint to 48 kHz / 6 ch
		 * while its software encoder runs. The DSP's What U Hear tap
		 * feeds ADC 0x0a with the speaker mix, so expose 2 or 6
		 * channels (Windows order FL FR FC LFE RL RR). Two channels
		 * keep the existing stereo apps unchanged.
		 */
		if (p->wuh_6ch) {
			hw->channels_max = 6;
			err = snd_pcm_hw_constraint_list(runtime, 0,
					SNDRV_PCM_HW_PARAM_CHANNELS,
					&z_ch_constraint);
			if (err < 0)
				return err;
		}
		/* Period range/step come from the generic BDL constraints
		 * below; a 6-channel S32 frame is 24 bytes and the 128-byte
		 * step keeps every period frame-aligned. */
		break;
	default:
		return -EINVAL;
	}
	/* snd_pcm_hw_constraint_integer() returns >0 when it changed the
	 * interval, 0 when it was already satisfied, and <0 on error; the
	 * msbits helper returns 0 or <0. Only a negative value is an error.
	 * Returning the positive value aborted open() before
	 * playback_substream was set, so the IRQ handler never called
	 * snd_pcm_period_elapsed() and every write/drain timed out (~one
	 * buffer) with -EIO.
	 */
	err = snd_pcm_hw_constraint_msbits(runtime, 0, 32, 24);
	if (err < 0)
		return err;
	err = snd_pcm_hw_constraint_integer(runtime, SNDRV_PCM_HW_PARAM_PERIODS);
	if (err < 0)
		return err;
	/* BDL entry addresses are 128-byte aligned; a period and the ring
	 * built from it must keep that alignment at every entry start. */
	err = snd_pcm_hw_constraint_step(runtime, 0,
					SNDRV_PCM_HW_PARAM_PERIOD_BYTES,
					Z_PCM_PERIOD_BYTES_STEP);
	if (err < 0)
		return err;
	err = snd_pcm_hw_constraint_step(runtime, 0,
					SNDRV_PCM_HW_PARAM_BUFFER_BYTES,
					Z_PCM_PERIOD_BYTES_STEP);
	if (err < 0)
		return err;
	err = 0;
	if (path == Z_PCM_OPTICAL) {
		mutex_lock(&chip->z.mutex);
		/* PCM 4 and PCM 5 share one DMA descriptor and converter. */
		err = z_card_ready(chip);
		if (!err && !z_pcm_optical_available(chip))
			err = -ENODEV;
		if (!err && chip->opt_substream)
			err = -EBUSY;
		if (!err)
			WRITE_ONCE(chip->opt_substream, substream);
		mutex_unlock(&chip->z.mutex);
	} else if (path == Z_PCM_WUH) {
		WRITE_ONCE(chip->xcap[CREATIVE_XCAP_WUH].substream, substream);
	} else if (path == Z_PCM_MIC) {
		mutex_lock(&chip->z.mutex);
		WRITE_ONCE(chip->capture_substream, substream);
		mutex_unlock(&chip->z.mutex);
	} else {
		mutex_lock(&chip->z.mutex);
		/* The two playback PCMs share one hardware stream and BDL. */
		if (chip->playback_substream)
			err = -EBUSY;
		else
			WRITE_ONCE(chip->playback_substream, substream);
		mutex_unlock(&chip->z.mutex);
	}
	return err;
}

static int z_pcm_close(struct snd_pcm_substream *substream)
{
	struct creative_chip *chip = snd_pcm_substream_chip(substream);
	enum z_pcm_path path = z_pcm_path(substream);

	if (path == Z_PCM_OPTICAL) {
		mutex_lock(&chip->z.mutex);
		if (chip->opt_substream == substream) {
			WRITE_ONCE(chip->opt_substream, NULL);
			if (chip->z.irq_registered)
				synchronize_irq(chip->pci->irq);
		}
		mutex_unlock(&chip->z.mutex);
	} else if (path == Z_PCM_WUH) {
		WRITE_ONCE(chip->xcap[CREATIVE_XCAP_WUH].substream, NULL);
		/* Wait for an IRQ that still holds the previous substream. */
		if (chip->z.irq_registered)
			synchronize_irq(chip->pci->irq);
	} else if (path == Z_PCM_MIC) {
		mutex_lock(&chip->z.mutex);
		WRITE_ONCE(chip->capture_substream, NULL);
		mutex_unlock(&chip->z.mutex);
		/* The hardware monitor outlives a recording: keep its loopbacks
		 * applied if it is on. */
		z_monitor_sync_pcm(chip);
	} else {
		mutex_lock(&chip->z.mutex);
		if (!z_pcm_ready(chip, path))
			z_unbind_playback(chip);
		if (chip->z.reneg_runtime == substream->runtime)
			chip->z.reneg_runtime = NULL;
		WRITE_ONCE(chip->playback_substream, NULL);
		mutex_unlock(&chip->z.mutex);
	}
	return 0;
}

static bool z_stop_sd(struct creative_chip *chip, unsigned int base)
{
	u32 ctl;

	/* An unreadable descriptor must not be written back as a command. */
	ctl = readl(chip->hda_regs + base + AZX_REG_SD_CTL);
	if (ctl == U32_MAX)
		ctl = readl(chip->hda_regs + base + AZX_REG_SD_CTL);
	if (ctl == U32_MAX)
		return false;
	if (!(ctl & SD_CTL_DMA_START))
		return true;
	creative_sd_clear_run(chip, base, ctl);
	return creative_sd_wait_stopped(chip, base, "after ZxR PCM stop");
}

int z_stop_playback(struct creative_chip *chip, bool reprepare)
{
	const struct z_pcm_profile *p = z_pcm_profile(chip);
	struct snd_pcm_substream *substream = READ_ONCE(chip->playback_substream);
	struct snd_pcm_runtime *runtime;

	lockdep_assert_held(&chip->z.mutex);
	/* The caller has blocked START. ALSA may already be in XRUN. */
	if (reprepare && substream) {
		snd_pcm_stream_lock_irq(substream);
		/* PREPARED streams also need a new binding after a DAC change. */
		runtime = substream->runtime;
		if (runtime && (snd_pcm_running(substream) ||
				runtime->state == SNDRV_PCM_STATE_PREPARED))
			snd_pcm_stop(substream, SNDRV_PCM_STATE_XRUN);
		snd_pcm_stream_unlock_irq(substream);
	} else if (substream) {
		snd_pcm_stop_xrun(substream);
	}
	if (reprepare)
		z_pcm_format(chip, Z_PCM_PLAYBACK, 0);
	if (creative_dead(chip))
		return -ENODEV;
	if (!z_stop_sd(chip, chip->playback_stream_base)) {
		dev_warn_ratelimited(chip->dev, "%s: PCM stop failed at base %#x\n",
				     p->tag, chip->playback_stream_base);
		return creative_gone(chip, "ZxR playback stop") ? -ENODEV : -EIO;
	}
	return creative_dead(chip) ? -ENODEV : 0;
}

static int z_adc_verb(struct creative_chip *chip, enum z_pcm_path path,
			u16 verb, u16 value)
{
	u8 nid = path == Z_PCM_MIC ? Z_PCM_CAPTURE_NID : Z_WUH_ADC;
	u32 reply;
	int err;

	err = creative_corb_send_verb_sync(chip,
			creative_verb(1, nid, verb, value), &reply);
	return err ?: (reply == U32_MAX ? -EIO : 0);
}

static int z_pcm_fence(struct creative_chip *chip, unsigned int base)
{
	const struct z_pcm_profile *p = z_pcm_profile(chip);
	unsigned long flags;

	if (chip->z.in_reset || pci_dev_is_disconnected(chip->pci))
		return 0;
	if (chip->pci->current_state == PCI_D3hot || chip->pci->current_state == PCI_D3cold)
		return -ETIMEDOUT;
	if (READ_ONCE(chip->card_gone) || z_stop_sd(chip, base))
		return 0;
	spin_lock_irqsave(&chip->z.start_lock, flags);
	WRITE_ONCE(chip->card_hung, true);
	spin_unlock_irqrestore(&chip->z.start_lock, flags);
	pci_clear_master(chip->pci);
	dev_err(chip->dev, "%s: SD %#x did not stop; bus mastering disabled\n",
		p->tag, base);
	/* A confirmed controller reset fences all stream descriptors. */
	return z_hold_reset(chip) ?: -EIO;
}

/* Keep both allocations across close and snd_card_free until reset or
 * PCI disconnect confirms DMA cannot resume on this descriptor.
 */
static void z_retain_dma(struct creative_chip *chip, struct snd_pcm_substream *s,
			   enum z_pcm_path path)
{
	const struct z_pcm_profile *p = z_pcm_profile(chip);
	struct z_retained_dma *held = &chip->z.retained[path];
	struct snd_dma_buffer *audio = s->runtime->dma_buffer_p;
	struct creative_xcap_state *wuh = &chip->xcap[CREATIVE_XCAP_WUH];

	if (path == Z_PCM_OPTICAL) {
		held->bdl = chip->opt_bdl_raw;
		held->addr = chip->opt_bdl_dma;
		held->size = chip->opt_bdl_size;
		chip->opt_bdl_raw = NULL;
		chip->opt_bdl = NULL;
	} else if (path == Z_PCM_PLAYBACK) {
		held->bdl = chip->playback_bdl_raw;
		held->addr = chip->playback_bdl_dma;
		held->size = chip->playback_bdl_size;
		chip->playback_bdl_raw = NULL;
		chip->playback_bdl = NULL;
	} else if (path == Z_PCM_MIC) {
		held->bdl = chip->cap_bdl_raw;
		held->addr = chip->cap_bdl_dma;
		held->size = chip->cap_bdl_size;
		chip->cap_bdl_raw = NULL;
		chip->cap_bdl = NULL;
	} else {
		held->bdl = wuh->bdl_raw;
		held->addr = wuh->bdl_dma;
		held->size = wuh->bdl_size;
		wuh->bdl_raw = NULL;
		wuh->bdl = NULL;
	}
	if (audio) {
		held->audio = *audio;
		snd_pcm_set_runtime_buffer(s, NULL);
		/* Hand ownership, including the allocation charge, out of ALSA. */
		mutex_lock(&s->pcm->card->memory_mutex);
		s->pcm->card->total_pcm_alloc_bytes -= audio->bytes;
		mutex_unlock(&s->pcm->card->memory_mutex);
		if (audio == &s->dma_buffer) {
			audio->area = NULL;
			audio->bytes = 0;
		} else {
			kfree(audio);
		}
	}
	dev_err(chip->dev, "%s: retaining PCM %u DMA buffers until controller reset\n",
		p->tag, s->pcm->device);
}

void z_release_dma(struct creative_chip *chip)
{
	unsigned int i;

	lockdep_assert_held(&chip->z.mutex);
	for (i = 0; i < ARRAY_SIZE(chip->z.retained); i++) {
		struct z_retained_dma *held = &chip->z.retained[i];

		if (held->audio.area)
			snd_dma_free_pages(&held->audio);
		if (held->bdl)
			dma_free_coherent(chip->dev, held->size, held->bdl, held->addr);
		memset(held, 0, sizeof(*held));
	}
}

static void z_pcm_free_bdl(struct creative_chip *chip, enum z_pcm_path path)
{
	if (path == Z_PCM_OPTICAL) {
		if (chip->opt_bdl_raw)
			dma_free_coherent(chip->dev, chip->opt_bdl_size,
					  chip->opt_bdl_raw, chip->opt_bdl_dma);
		chip->opt_bdl_raw = NULL;
		chip->opt_bdl = NULL;
	} else if (path == Z_PCM_WUH) {
		creative_xcap_bdl_free(chip, CREATIVE_XCAP_WUH);
	} else if (path == Z_PCM_MIC) {
		creative_cap_bdl_free(chip);
	} else if (chip->playback_bdl_raw) {
		dma_free_coherent(chip->dev, chip->playback_bdl_size,
				  chip->playback_bdl_raw, chip->playback_bdl_dma);
		chip->playback_bdl_raw = NULL;
		chip->playback_bdl = NULL;
	}
}

static __le32 *z_pcm_bdl(struct creative_chip *chip, enum z_pcm_path path,
			    dma_addr_t *dma)
{
	if (path == Z_PCM_OPTICAL) {
		*dma = ALIGN(chip->opt_bdl_dma, 128);
		return chip->opt_bdl;
	}
	if (path == Z_PCM_WUH) {
		*dma = ALIGN(chip->xcap[CREATIVE_XCAP_WUH].bdl_dma, 128);
		return chip->xcap[CREATIVE_XCAP_WUH].bdl;
	}
	if (path == Z_PCM_MIC) {
		*dma = ALIGN(chip->cap_bdl_dma, 128);
		return chip->cap_bdl;
	}
	*dma = chip->playback_bdl_dma;
	return chip->playback_bdl;
}

/*
 * Fill a period layout into a BDL. A CTHDA entry stops at a 4 KiB page
 * boundary, so a period that starts or ends inside a page uses more than
 * one entry; the entry that ends the period gets the completion interrupt.
 * Returns the entry count, or -EINVAL if it would exceed max_entries.
 * bdl == NULL only counts the entries.
 */
int z_bdl_fill(__le32 *bdl, unsigned int period,
			  unsigned int periods, dma_addr_t addr,
			  unsigned int max_entries)
{
	unsigned int entries = 0, i;

	for (i = 0; i < periods; i++) {
		unsigned int left = period;

		while (left) {
			unsigned int chunk = min_t(unsigned int, left,
					Z_PCM_BDL_ENTRY_BYTES -
					(addr & (Z_PCM_BDL_ENTRY_BYTES - 1)));

			if (entries >= max_entries)
				return -EINVAL;
			if (bdl) {
				*bdl++ = cpu_to_le32(lower_32_bits(addr));
				*bdl++ = cpu_to_le32(upper_32_bits(addr));
				*bdl++ = cpu_to_le32(chunk);
				*bdl++ = cpu_to_le32(chunk == left);
			}
			addr += chunk;
			left -= chunk;
			entries++;
		}
	}
	return entries;
}

static unsigned int z_bdl_entries(unsigned int period, unsigned int periods,
				    dma_addr_t addr, unsigned int max_entries)
{
	int entries = z_bdl_fill(NULL, period, periods, addr,
					    max_entries);

	return entries < 0 ? max_entries + 1 : entries;
}

static unsigned int z_bdl_max(struct snd_pcm_substream *substream)
{
	return substream->stream == SNDRV_PCM_STREAM_PLAYBACK ?
	       CREATIVE_PCM_BDL_MAX : CREATIVE_CAP_BDL_MAX;
}

static int z_pcm_hw_params(struct snd_pcm_substream *substream,
			     struct snd_pcm_hw_params *params)
{
	struct creative_chip *chip = snd_pcm_substream_chip(substream);
	struct snd_pcm_runtime *runtime = substream->runtime;
	const struct z_pcm_profile *p = z_pcm_profile(chip);
	enum z_pcm_path path = z_pcm_path(substream);
	unsigned int base = z_pcm_base(chip, path);
	unsigned int period = params_period_bytes(params);
	unsigned int periods = params_periods(params);
	unsigned int bytes = params_buffer_bytes(params);
	unsigned int bdl_max = z_bdl_max(substream);
	int err;

	mutex_lock(&chip->z.mutex);
	z_pcm_format(chip, path, 0);
	err = z_card_ready(chip);
	if (!err && (!period || !periods || period < Z_PCM_PERIOD_BYTES_MIN))
		err = -EINVAL;
	if (!err && bytes != period * periods)
		err = -EINVAL;
	/* The ring is page-aligned (checked below), so counting from offset
	 * zero matches the address prepare() will use. */
	if (!err && z_bdl_entries(period, periods, 0, bdl_max) > bdl_max)
		err = -EINVAL;
	if (!err && path == Z_PCM_OPTICAL && !z_pcm_optical_available(chip))
		err = -ENODEV;
	if (!err && chip->z.retained[path].bdl)
		err = -EBUSY;
	/* Direct Stereo bypasses the DSP and its 5.1 route, so only a stereo
	 * stream can run on it. Reject a wider stream before any hardware or
	 * DMA state is touched. prepare() repeats the check because Output
	 * Select can change between hw_params and prepare.
	 */
	if (!err && path == Z_PCM_PLAYBACK &&
	    chip->z.output == Z_OUTPUT_DIRECT && params_channels(params) != 2)
		err = -EINVAL;

	err = err ?: z_pcm_fence(chip, base);
	if (err)
		goto out;
	/* Allocate a padded ring for Direct and optical. Their common
	 * hw_params helpers then set the negotiated logical byte size.
	 */
	if (path == Z_PCM_OPTICAL ||
	    (path == Z_PCM_PLAYBACK && p->direct_pcm != 0xff &&
	     substream->pcm->device == p->direct_pcm)) {
		err = snd_pcm_lib_malloc_pages(substream,
					       creative_dma_size(chip, params_buffer_bytes(params)));
		if (err < 0)
			goto out;
	}
	if (path == Z_PCM_OPTICAL) {
		z_pcm_free_bdl(chip, path);
		err = creative_opt_hw_params(substream, params);
	} else if (path == Z_PCM_WUH) {
		err = creative_xcap_hw_params(substream, params);
	} else if (path == Z_PCM_MIC) {
		err = creative_cap_hw_params(substream, params);
	} else {
		err = creative_pcm_hw_params(substream, params);
	}
	if (!err && (!IS_ALIGNED(runtime->dma_addr, Z_PCM_BDL_ENTRY_BYTES) ||
		     runtime->dma_buffer_p->bytes <
		     creative_dma_size(chip, params_buffer_bytes(params)))) {
		z_pcm_free_bdl(chip, path);
		snd_pcm_lib_free_pages(substream);
		err = -ENOMEM;
	}
	/* Only an accepted configuration renegotiates the stale Direct
	 * runtime; a rejected hw_params keeps the one-shot refusal.
	 */
	if (!err && chip->z.reneg_runtime == runtime)
		chip->z.reneg_runtime = NULL;
out:
	mutex_unlock(&chip->z.mutex);
	return err;
}

static int z_pcm_hw_free(struct snd_pcm_substream *substream)
{
	struct creative_chip *chip = snd_pcm_substream_chip(substream);
	enum z_pcm_path path = z_pcm_path(substream);
	unsigned int base = z_pcm_base(chip, path);
	dma_addr_t bdl_dma;
	int err = 0;

	mutex_lock(&chip->z.mutex);
	/* Releasing the buffer ends the one-shot Direct-exit refusal. */
	if (chip->z.reneg_runtime == substream->runtime)
		chip->z.reneg_runtime = NULL;
	z_pcm_format(chip, path, 0);
	if (z_pcm_bdl(chip, path, &bdl_dma)) {
		err = z_pcm_fence(chip, base);
		if (err == -ETIMEDOUT)
			z_retain_dma(chip, substream, path);
		else
			z_pcm_free_bdl(chip, path);
		if (!err && substream->stream == SNDRV_PCM_STREAM_CAPTURE &&
		    !z_pcm_ready(chip, path) &&
		    (path != Z_PCM_MIC || !chip->z.mic_needs_setup))
			err = z_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0);
	}
	if (path == Z_PCM_OPTICAL) {
		mutex_lock(&chip->spdif_mutex);
		chip->zxr.optical_nonaudio = false;
		if (!err && !z_pcm_ready(chip, path)) {
			err = creative_spdif_out_apply_locked(chip);
			if (err)
				z_pcm_optical_error(chip, err);
		}
		mutex_unlock(&chip->spdif_mutex);
	}
	if (!err && path == Z_PCM_PLAYBACK && !z_pcm_ready(chip, path))
		err = z_unbind_playback(chip);
	snd_pcm_lib_free_pages(substream);
	mutex_unlock(&chip->z.mutex);
	return err;
}

static int z_pcm_prepare(struct snd_pcm_substream *substream)
{
	struct creative_chip *chip = snd_pcm_substream_chip(substream);
	struct snd_pcm_runtime *runtime = substream->runtime;
	const struct z_pcm_profile *p = z_pcm_profile(chip);
	enum z_pcm_path path = z_pcm_path(substream);
	unsigned int base = z_pcm_base(chip, path);
	unsigned int tag = path == Z_PCM_MIC ? Z_CAPTURE_TAG :
			   chip->playback_stream_tag;
	unsigned int max_periods = z_bdl_max(substream);
	unsigned int bdl_max = max_periods;
	unsigned int bytes = snd_pcm_lib_buffer_bytes(substream);
	unsigned int period = snd_pcm_lib_period_bytes(substream);
	unsigned int frame = snd_pcm_format_physical_width(runtime->format) / 8 *
			     runtime->channels;
	u16 format = creative_stream_format(runtime->channels,
			runtime->format == SNDRV_PCM_FORMAT_S16_LE ? 16 : 24,
			runtime->rate);
	dma_addr_t bdl_dma;
	__le32 *bdl;
	unsigned int entries = 0;
	int err;

	mutex_lock(&chip->z.mutex);
	z_pcm_format(chip, path, 0);
	err = z_card_ready(chip);
	if (err)
		goto out;
	if (path == Z_PCM_OPTICAL) {
		err = z_pcm_optical_setup(chip);
		if (err)
			goto out;
	}
	if (path == Z_PCM_PLAYBACK) {
		/* PCM 0 ("ZxR ACM") plays every output: the processed DSP
		 * route in Headphones and Speakers, and the Direct converter
		 * when Output Select is Direct Stereo. PCM 1 remains the raw
		 * ALSA Direct-only interface; while it is selected for a
		 * processed output, leave START gated (as before).
		 */
		if (p->direct_pcm != 0xff &&
		    substream->pcm->device == p->direct_pcm &&
		    chip->z.output != Z_OUTPUT_DIRECT)
			goto out;
		if (!chip->z.output_valid) {
			err = -EIO;
			goto out;
		}
		/* Direct Stereo has no DSP mixer, so it is stereo only. */
		if (chip->z.output == Z_OUTPUT_DIRECT && runtime->channels != 2) {
			err = -EINVAL;
			goto out;
		}
		/* Refuse only the stale runtime that was live in Direct; a
		 * fresh 192 kHz stream on the processed path is unchanged. */
		if (chip->z.reneg_runtime == runtime &&
		    chip->z.output != Z_OUTPUT_DIRECT && runtime->rate > 96000) {
			chip->z.reneg_runtime = NULL;
			err = -EINVAL;
			goto out;
		}
	}
	err = z_pcm_fence(chip, base);
	if (err)
		goto out;

	bdl = z_pcm_bdl(chip, path, &bdl_dma);
	if (!bdl || !frame || runtime->periods < 2 ||
	    runtime->periods > max_periods ||
	    period < Z_PCM_PERIOD_BYTES_MIN ||
	    period % frame || period % Z_PCM_PERIOD_BYTES_STEP ||
	    bytes != period * runtime->periods ||
	    z_bdl_entries(period, runtime->periods, runtime->dma_addr,
			    bdl_max) > bdl_max) {
		err = -EINVAL;
		goto out;
	}

	if (path == Z_PCM_OPTICAL)
		tag = CREATIVE_OPT_STREAM_TAG;
	else if (path == Z_PCM_WUH)
		tag = creative_xcaps[CREATIVE_XCAP_WUH].tag;
	if (path == Z_PCM_MIC) {
		err = z_recover_capture(chip);
		if (err)
			goto out;
	}
	creative_stream_reset(chip, base);
	err = z_bdl_fill(bdl, period, runtime->periods,
				    runtime->dma_addr, bdl_max);
	if (err < 0) {
		err = -EINVAL;
		goto out;
	}
	entries = err;
	/* Publish the BDL before handing its address to the controller. */
	wmb();
	creative_hda_writel(chip, base + AZX_REG_SD_CTL, tag << 20);
	creative_hda_writeb(chip, base + AZX_REG_SD_STS, SD_INT_MASK);
	creative_hda_writel(chip, base + AZX_REG_SD_CBL, bytes);
	creative_hda_writew(chip, base + AZX_REG_SD_LVI, entries - 1);
	creative_hda_writew(chip, base + AZX_REG_SD_FORMAT, format);
	creative_hda_writel(chip, base + AZX_REG_SD_BDLPL, lower_32_bits(bdl_dma));
	creative_hda_writel(chip, base + AZX_REG_SD_BDLPU, upper_32_bits(bdl_dma));
	if (path == Z_PCM_OPTICAL) {
		mutex_lock(&chip->spdif_mutex);
		chip->zxr.optical_nonaudio =
			p->passthrough_pcm != 0xff &&
			substream->pcm->device == p->passthrough_pcm;
		z_pcm_format(chip, path, format);
		err = creative_spdif_out_apply_locked(chip);
		if (err)
			z_pcm_optical_error(chip, err);
		mutex_unlock(&chip->spdif_mutex);
	} else if (path == Z_PCM_PLAYBACK) {
		err = z_bind_playback(chip, format, tag, runtime->rate);
	} else {
		if (path == Z_PCM_WUH)
			err = z_prepare_wuh(chip);
		err = err ?: z_adc_verb(chip, path, AC_VERB_SET_STREAM_FORMAT, format);
		err = err ?: z_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID,
					 tag << 4);
	}
	if (!err && path == Z_PCM_MIC) {
		err = z_prepare_capture(chip, tag << 4);
		if (err && z_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0))
			dev_warn_ratelimited(chip->dev,
					     "%s: capture ADC detach failed\n",
					     p->tag);
	}
	if (err && path == Z_PCM_WUH &&
	    z_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0))
		dev_warn_ratelimited(chip->dev,
				     "%s: What U Hear ADC detach failed\n",
				     p->tag);
	if (!err && path != Z_PCM_OPTICAL)
		z_pcm_format(chip, path, format);
	/* Speaker Config follows a stream that is still playing 1.5 s later,
	 * as on the AE-9: PipeWire probes profiles at login, so a short-lived
	 * 6-channel open must not flip the DSP.
	 */
	if (!err && path == Z_PCM_PLAYBACK && chip->z.output != Z_OUTPUT_DIRECT &&
	    creative_is_zxr(chip)) {
		chip->spk_follow_ch = runtime->channels;
		mod_delayed_work(chip->wq, &chip->spk_follow_work,
				 msecs_to_jiffies(1500));
	}
	/* A successful prepare is a fresh, accepted runtime. */
	if (!err && chip->z.reneg_runtime == runtime)
		chip->z.reneg_runtime = NULL;
out:
	mutex_unlock(&chip->z.mutex);
	return err;
}

static int z_pcm_trigger(struct snd_pcm_substream *substream, int cmd)
{
	struct creative_chip *chip = snd_pcm_substream_chip(substream);
	const struct z_pcm_profile *p = z_pcm_profile(chip);
	enum z_pcm_path path = z_pcm_path(substream);
	unsigned int base = z_pcm_base(chip, path);
	u16 *configured = z_pcm_configured(chip, path);
	unsigned long flags;
	int err;

	switch (cmd) {
	case SNDRV_PCM_TRIGGER_START:
		spin_lock_irqsave(&chip->z.start_lock, flags);
		err = z_pcm_ready(chip, path);
		if (!err) {
			if (READ_ONCE(*configured) &&
			    (path != Z_PCM_PLAYBACK || chip->z.output_valid) &&
			    (path != Z_PCM_MIC || chip->z.infx_valid))
				creative_stream_start(chip, base);
			else
				err = -EPIPE;
		}
		spin_unlock_irqrestore(&chip->z.start_lock, flags);
		return err;
	case SNDRV_PCM_TRIGGER_STOP:
	case SNDRV_PCM_TRIGGER_SUSPEND:
		if (!READ_ONCE(chip->suspended) && !READ_ONCE(chip->card_gone) &&
		    !z_stop_sd(chip, base)) {
			dev_warn_ratelimited(chip->dev,
					     "%s: SD %#x STOP unconfirmed\n",
					     p->tag, base);
			return -EIO;
		}
		return 0;
	default:
		return -EINVAL;
	}
}

static snd_pcm_uframes_t z_pcm_pointer(struct snd_pcm_substream *substream)
{
	struct creative_chip *chip = snd_pcm_substream_chip(substream);
	unsigned int base = z_pcm_base(chip, z_pcm_path(substream));
	unsigned int pos;

	if (creative_dead(chip))
		return SNDRV_PCM_POS_XRUN;
	pos = creative_hda_readl(chip, base + AZX_REG_SD_LPIB);
	if (pos >= snd_pcm_lib_buffer_bytes(substream))
		return 0;
	return bytes_to_frames(substream->runtime, pos);
}

const struct snd_pcm_ops z_pcm_ops = {
	.open = z_pcm_open,
	.close = z_pcm_close,
	.hw_params = z_pcm_hw_params,
	.hw_free = z_pcm_hw_free,
	.prepare = z_pcm_prepare,
	.trigger = z_pcm_trigger,
	.pointer = z_pcm_pointer,
};

static void z_wuh_pcm_free(struct snd_pcm *pcm)
{
	struct creative_chip *chip = pcm->private_data;

	WRITE_ONCE(chip->z.wuh_pcm, NULL);
	creative_xcap_pcm_free(pcm);
}

void z_wuh_pcm_init(struct creative_chip *chip)
{
	const struct z_pcm_profile *p = z_pcm_profile(chip);
	const char *name = p->wuh_name ? p->wuh_name : "What U Hear";
	size_t buffer = creative_dma_size(chip, Z_PCM_CAP_BUFFER_BYTES_MAX);
	struct snd_pcm *pcm;
	int err;

	/* The first output descriptor follows all HDA input descriptors. */
	if (chip->playback_stream_base <= creative_xcaps[CREATIVE_XCAP_WUH].base) {
		dev_warn(chip->dev, "%s: no input descriptor for What U Hear\n",
			 p->tag);
		return;
	}
	err = snd_pcm_new(chip->card, name, p->wuh_pcm, 0, 1, &pcm);
	if (err) {
		dev_warn(chip->dev, "%s: What U Hear PCM unavailable (%d)\n",
			 p->tag, err);
		return;
	}
	strscpy(pcm->name, name, sizeof(pcm->name));
	pcm->private_data = chip;
	pcm->private_free = z_wuh_pcm_free;
	creative_pcm_track(chip, pcm);
	snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_CAPTURE, &z_pcm_ops);
	err = snd_pcm_add_chmap_ctls(pcm, SNDRV_PCM_STREAM_CAPTURE,
				     z_chmaps, p->wuh_6ch ? 6 : 2, 0, NULL);
	if (err < 0)
		dev_warn(chip->dev,
			 "%s: What U Hear channel map unavailable (%d)\n",
			 p->tag, err);
	snd_pcm_lib_preallocate_pages_for_all(pcm, SNDRV_DMA_TYPE_DEV, chip->dev,
					     buffer, buffer);
	WRITE_ONCE(chip->z.wuh_pcm, pcm);
	dev_info(chip->dev, "%s: PCM %u is What U Hear (48 kHz %s)\n",
		 p->tag, p->wuh_pcm,
		 p->wuh_6ch ? "stereo or 5.1" : "stereo");
}

int z_pcm_init_base(struct creative_chip *chip)
{
	const struct z_pcm_profile *p = z_pcm_profile(chip);
	const struct z_card_desc *d = z_card(chip);
	const char *name = p->pcm0_name ? p->pcm0_name :
			   (d && d->name ? d->name : p->tag);
	size_t buffer = creative_dma_size(chip, CREATIVE_PCM_BDL_MAX * Z_PCM_BDL_ENTRY_BYTES);
	struct snd_pcm *pcm;
	int err;

	err = snd_pcm_new(chip->card, name, 0, 1, p->pcm0_capture ? 1 : 0,
			  &pcm);
	if (err)
		return err;
	strscpy(pcm->name, name, sizeof(pcm->name));
	pcm->private_data = chip;
	pcm->private_free = creative_pcm_free;
	creative_pcm_track(chip, pcm);
	snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_PLAYBACK, &z_pcm_ops);
	if (p->pcm0_capture)
		snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_CAPTURE, &z_pcm_ops);
	snd_pcm_lib_preallocate_pages_for_all(pcm, SNDRV_DMA_TYPE_DEV, chip->dev,
					     buffer, buffer);
	if (p->pcm0_channels > 2) {
		err = snd_pcm_add_chmap_ctls(pcm, SNDRV_PCM_STREAM_PLAYBACK,
					     z_chmaps, p->pcm0_channels, 0,
					     NULL);
		if (err < 0)
			dev_warn(chip->dev,
				 "%s: playback channel map unavailable (%d)\n",
				 p->tag, err);
	}
	chip->pcm = pcm;
	return 0;
}
