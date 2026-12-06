// SPDX-License-Identifier: GPL-2.0-or-later
// ZxR board hooks for the shared CA0132 controller driver.
// ZxR sequences adapted from Linux v7.3.3 sound/hda/codecs/ca0132.c.
// Copyright (c) 2011 Creative Technology Ltd. (original CA0132 code)

#include <linux/bitfield.h>
#include <linux/iopoll.h>
#include <sound/hda_verbs.h>
#include "ca0132_regs.h"

MODULE_INFO(zxr_revision, "22");

#define ZXR_MAIN_CAD		Z_MAIN_CAD
#define ZXR_CODEC_ID		Z_CODEC_ID
#define ZXR_CODEC_SUBSYS	Z_CODEC_SUBSYS_ZXR
#define ZXR_DBPRO_SUBSYS	0x1102003f
#define ZXR_FRONT_PIN		0x0b
#define ZXR_REAR_HP_PIN		0x0f
#define ZXR_ACM_HP_PIN		0x10
#define ZXR_CENTER_LFE_PIN	0x10	/* same widget as the ACM headphone pin */
#define ZXR_REAR_SURR_PIN	0x11
#define ZXR_MIC_PIN		0x12
#define ZXR_DAC			0x02
#define ZXR_ACM_PIN_DAC		0x03	/* ZxR center/LFE DAC */
#define ZXR_REAR_DAC		0x04	/* ZxR rear surround DAC */
#define ZXR_DIRECT_DAC		0x06
#define ZXR_DECODE_LOOP		0x0c
#define ZXR_ADC			0x07
#define ZXR_WUH_PIN		0x13
#define ZXR_WUH_CONN		0x0a
#define ZXR_SR_16		0x04
#define ZXR_SR_44_1		0x08
#define ZXR_SR_48		0x09
#define ZXR_SR_88_2		0x0a
#define ZXR_SR_96		0x0b
#define ZXR_SR_192		0x0e
#define ZXR_ROUTE_WORDS		256
#define ZXR_VOLUME_MAX		0x5a /* 0 dB, 1 dB per step */
#define ZXR_VOLUME_DEFAULT	(ZXR_VOLUME_MAX - 36)
#define ZXR_GPIO_CTL		0x320
#define ZXR_HP_GAIN_PIN		1
#define ZXR_GPIO_CMD_MASK	(GENMASK(3, 0) | BIT(8))
/*
 * Pin-sense bit 31 is the HDA presence-detect bit. The ACM jack is sampled
 * three times 10 ms apart and the majority is reported, so a single noisy
 * read cannot flip the read-only "Headphone Jack" control. Results are
 * cached for 250 ms because a control getter must not sleep on every poll.
 */
#define ZXR_PIN_SENSE_PRESENT	BIT(31)
#define ZXR_JACK_PIN		ZXR_ACM_HP_PIN
#define ZXR_JACK_SAMPLES	3
#define ZXR_JACK_SAMPLE_US	10000
#define ZXR_JACK_SAMPLE_US_MAX	12000
#define ZXR_JACK_CACHE_MS	250
#define ZXR_HEADPHONE_PIN_ON	(AC_PINCTL_OUT_EN | AC_PINCTL_HP_EN)
#define ZXR_CAPTURE_ZERO_DB	0x5a
#define ZXR_CAPTURE_MAX		0x63 /* +9 dB */
#define ZXR_LINE_IN_ADC		0x08 /* DBpro RCA line-in converter */
#define ZXR_LINE_IN_PIN		0x11 /* DBpro RCA line-in pin (codec 2) */
/*
 * ADC 0x08's input-amp register (caps 0x00031700: offset 0, 23 steps of
 * 0.75 dB) reads back exactly what is written but is not in the RCA audio
 * path: the captured level is identical at every step. Pin 0x11 has no
 * amp, so only its input enable is a real control (the mute switch).
 */
#define ZXR_LINE_IN_PIN_ON	(AC_PINCTL_IN_EN | AC_PINCTL_VREF_80)
#define ZXR_MIC_BOOST_MAX	3 /* +30 dB */

/*
 * Direct Stereo follows the output that was selected before it: Headphones
 * routes converter 0x06 to the ACM pin 0x10 (DAC2PORT 0x21, headphone relay),
 * Speakers keeps the front RCA pin 0x0b (DAC2PORT 0x24). This is decided at
 * the Direct transition and kept until the next one, so the pin that carries
 * a Direct stream is always known when the route is torn down.
 */
static u8 zxr_direct_pin(struct creative_chip *chip)
{
	return chip->zxr.direct_hp ? ZXR_ACM_HP_PIN : ZXR_FRONT_PIN;
}

/*
 * Is the DBpro on the HDA link? STATESTS keeps a bit for every codec the
 * controller has seen, and is set when one connects after boot. The bit is
 * sticky, so a codec that disappears without a bus reset still shows here:
 * a verb timeout is what tells the capture path that it is really gone.
 */
static bool zxr_dbpro_present(struct creative_chip *chip)
{
	u16 statests;

	if (READ_ONCE(chip->codec_mask) & BIT(ZXR_DBPRO_CAD))
		return true;
	if (!chip->corb_buf || pci_dev_is_disconnected(chip->pci) ||
	    creative_dead(chip))
		return false;
	statests = creative_hda_readw(chip, AZX_REG_STATESTS);
	if (statests == U16_MAX || !(statests & BIT(ZXR_DBPRO_CAD)))
		return false;
	WRITE_ONCE(chip->codec_mask,
		   READ_ONCE(chip->codec_mask) | BIT(ZXR_DBPRO_CAD));
	WRITE_ONCE(chip->zxr.dbpro_hotplug, chip->zxr.dbpro_hotplug + 1);
	dev_info(chip->dev, "ZxR: DBpro connected (STATESTS %#06x)\n",
		 statests);
	return true;
}

/*
 * Confirm that the DBpro is present, wake its audio function group, and
 * identify it if probe/resume could not do so while it was asleep. The
 * capture path (creative_xcap_prepare) calls this before every
 * optical/line-in prepare, which also picks up a late hotplug. Returns
 * -ENODEV when it is absent or does not answer, so capture fails cleanly
 * instead of hanging on a dead codec address.
 */
int creative_zxr_dbpro_ready(struct creative_chip *chip)
{
	bool stayed_asleep = false;
	ktime_t deadline;
	unsigned int tries;
	u32 ssid = 0;
	int err;

	if (!chip->corb_buf || pci_dev_is_disconnected(chip->pci) ||
	    creative_dead(chip) || READ_ONCE(chip->unloading))
		return -ENODEV;
	if (!zxr_dbpro_present(chip)) {
		WRITE_ONCE(chip->zxr.dbpro_gone, chip->zxr.dbpro_gone + 1);
		return -ENODEV;
	}

	/* Its AFG can still be in D3 after a reload, resume or hotplug. */
	deadline = ktime_add_ms(ktime_get(), 2000);
	err = creative_zxr_wake_dbpro_node(chip, 0x01, deadline,
					   &stayed_asleep);
	if (err) {
		dev_warn_ratelimited(chip->dev,
				     "ZxR: DBpro did not wake (%d); capture needs it\n",
				     err);
		WRITE_ONCE(chip->zxr.dbpro_gone, chip->zxr.dbpro_gone + 1);
		return -ENODEV;
	}

	if (!(READ_ONCE(chip->codec_ok_mask) & BIT(ZXR_DBPRO_CAD))) {
		/* A just-woken codec can need another try to answer its ID. */
		for (tries = 0; tries < 5; tries++) {
			err = zxr_codec_id(chip, ZXR_DBPRO_CAD, &ssid);
			if (!err && ssid == ZXR_DBPRO_SUBSYS)
				break;
			if (tries < 4)
				msleep(20);
		}
		if (err || ssid != ZXR_DBPRO_SUBSYS) {
			dev_warn_ratelimited(chip->dev,
					     "ZxR: DBpro awake but not identified (%d, SSID %#010x)\n",
					     err, ssid);
			WRITE_ONCE(chip->zxr.dbpro_gone,
				   chip->zxr.dbpro_gone + 1);
			return -ENODEV;
		}
		WRITE_ONCE(chip->codec_ok_mask,
			   READ_ONCE(chip->codec_ok_mask) |
			   BIT(ZXR_DBPRO_CAD));
		dev_info(chip->dev,
			 "ZxR: DBpro confirmed (SSID %#010x)\n", ssid);
	}

	/*
	 * C8: the 248-dword CAD-2 codec init belongs here (01c Appendix A).
	 * The stub is a no-op until C8 adds the table and its gates.
	 */
	err = zxr_send_dbpro_verbs(chip);
	if (err) {
		dev_warn_ratelimited(chip->dev,
				     "ZxR: DBpro codec init failed (%d)\n", err);
		return err;
	}
	WRITE_ONCE(chip->zxr.dbpro_wakes, chip->zxr.dbpro_wakes + 1);
	return 0;
}

static int zxr_identify(struct creative_chip *chip)
{
	u32 ssid = 0;
	int err;

	err = zxr_codec_id(chip, ZXR_MAIN_CAD, &ssid);
	if (err || ssid != ZXR_CODEC_SUBSYS) {
		const char *name = creative_codec_name(ssid);

		if (name)
			dev_err(chip->dev,
				"ZxR: detected %s (codec SSID %#010x): not supported by this driver yet\n",
				name, ssid);
		else
			dev_err(chip->dev,
				"ZxR: main codec rejected (SSID %#010x)\n", ssid);
		return err ?: -ENODEV;
	}
	chip->codec_ok_mask = BIT(ZXR_MAIN_CAD);
	chip->z.codec_valid = true;
	dev_info(chip->dev, "ZxR: main codec confirmed (SSID %#010x)\n", ssid);

	/*
	 * Wake the DBpro before reading its identity: after a reload, resume
	 * or a cold probe its AFG can be in D3 and its vendor/subsystem reads
	 * then fail, which used to leave codec_ok_mask without bit 2 and the
	 * capture PCMs unregistered for the whole session.
	 */
	if (!zxr_dbpro_present(chip))
		return 0;
	err = creative_zxr_dbpro_ready(chip);
	if (err)
		dev_warn(chip->dev,
			 "ZxR: DBpro present but not ready (%d); capture will retry\n",
			 err);
	return 0;
}

static int zxr_gpio_command(struct creative_chip *chip, u16 command)
{
	u16 reply;

	lockdep_assert_held(&chip->z.mutex);
	creative_ext_writew(chip, ZXR_GPIO_CTL, command);
	/* This register echoes the last GPIO command. */
	reply = creative_ext_readw(chip, ZXR_GPIO_CTL);
	if (reply == U16_MAX)
		return -ENODEV;
	return (reply & ZXR_GPIO_CMD_MASK) == command ? 0 : -EIO;
}

static int zxr_set_headphone_gain(struct creative_chip *chip, bool high)
{
	int err = zxr_gpio_command(chip, ZXR_HP_GAIN_PIN | (high ? BIT(8) : 0));

	if (err) {
		chip->zxr.hp_gain_valid = false;
		return err;
	}
	chip->zxr.hp_high_gain = high;
	chip->zxr.hp_gain_valid = true;
	return 0;
}

/* The ACM (front-panel) headphones carry either the processed Headphones
 * output or a Direct Stereo stream routed to the ACM pin. */
static bool zxr_acm_headphones_active(const struct creative_chip *chip)
{
	return chip->z.output == ZXR_HEADPHONES ||
	       (chip->z.output == ZXR_DIRECT && chip->zxr.direct_hp);
}

/*
 * Re-apply the user's 600 ohm request. HPLoad_Sel is an independent line in
 * Windows: SetOutputMode does not reset it (06-gpio-relay.md 4.3), so an
 * output switch must never force it low. Skip the write when the confirmed
 * relay state already matches to avoid an unnecessary relay click.
 */
static int zxr_apply_headphone_load(struct creative_chip *chip)
{
	if (chip->zxr.hp_gain_valid &&
	    chip->zxr.hp_high_gain == chip->zxr.hp_load_requested)
		return 0;
	return zxr_set_headphone_gain(chip, chip->zxr.hp_load_requested);
}

static void zxr_headphone_gain_notify(struct creative_chip *chip,
				      bool was_valid, bool was_high)
{
	if (chip->card && chip->zxr.hp_gain_ctl &&
	    (was_valid != chip->zxr.hp_gain_valid ||
	     (chip->zxr.hp_gain_valid && was_high != chip->zxr.hp_high_gain)))
		snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE,
			       &chip->zxr.hp_gain_ctl->id);
}

static int zxr_apply_infx(struct creative_chip *chip,
			  const struct zxr_infx_state *requested, u8 binding);
static int zxr_outfx_restore(struct creative_chip *chip, bool speakers);
static int zxr_headphone_config(struct creative_chip *chip);

#include "../z_seq.c"
#include "zxr_fx.c"
#include "../z_fx.c"

/* Direct Stereo's own output, independent of the Output Select value. */
static const char * const zxr_direct_output_names[] = { "Headphones", "Speakers" };

static int zxr_direct_output_info(struct snd_kcontrol *kc,
				  struct snd_ctl_elem_info *info)
{
	return snd_ctl_enum_info(info, 1, ARRAY_SIZE(zxr_direct_output_names),
				 zxr_direct_output_names);
}

static int zxr_direct_output_get(struct snd_kcontrol *kc,
				 struct snd_ctl_elem_value *value)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);

	mutex_lock(&chip->z.mutex);
	value->value.enumerated.item[0] = chip->zxr.direct_hp ? 0 : 1;
	mutex_unlock(&chip->z.mutex);
	return 0;
}

static int zxr_direct_output_put(struct snd_kcontrol *kc,
				 struct snd_ctl_elem_value *value)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	unsigned int item = value->value.enumerated.item[0];
	bool hp, was_hp;
	int err;

	if (item > 1)
		return -EINVAL;
	hp = item == 0;

	mutex_lock(&chip->z.mutex);
	err = zxr_mixer_ready(chip);
	if (err)
		goto out;
	if (chip->z.output != ZXR_DIRECT || !chip->z.output_valid) {
		err = -EBUSY;
		goto out;
	}
	if (hp == chip->zxr.direct_hp)
		goto out;

	was_hp = chip->zxr.direct_hp;
	/* Mute both analog pins; the Direct DMA stream keeps running. */
	err = zxr_set_output_pin(chip, ZXR_ACM_HP_PIN, 0);
	err = err ?: zxr_set_output_pin(chip, ZXR_FRONT_PIN, 0);
	if (err) {
		chip->zxr.direct_hp = was_hp;
		goto out;
	}
	chip->zxr.direct_hp = hp;
	err = hp ? zxr_select_acm_hp(chip) : zxr_select_rca(chip);
	err = err ?: (hp ? zxr_enable_acm_hp_pins(chip) :
			   zxr_enable_rca_pins(chip));
	if (err) {
		int recovery = zxr_set_output_pin(chip, ZXR_ACM_HP_PIN, 0);

		recovery = recovery ?: zxr_set_output_pin(chip, ZXR_FRONT_PIN, 0);
		chip->zxr.direct_hp = was_hp;
		recovery = recovery ?: (was_hp ? zxr_select_acm_hp(chip) :
						  zxr_select_rca(chip));
		recovery = recovery ?: (was_hp ? zxr_enable_acm_hp_pins(chip) :
						  zxr_enable_rca_pins(chip));
		if (recovery)
			dev_warn_ratelimited(chip->dev,
					     "ZxR: Direct output recovery failed (%d)\n",
					     recovery);
		goto out;
	}
	err = 1;
out:
	mutex_unlock(&chip->z.mutex);
	return err;
}

static const struct snd_kcontrol_new zxr_direct_output = {
	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
	.name = "Direct Output",
	.info = zxr_direct_output_info,
	.get = zxr_direct_output_get,
	.put = zxr_direct_output_put,
};

static int zxr_add_playback_controls(struct creative_chip *chip)
{
	struct snd_kcontrol *kc;
	int err = zxr_add_outfx_controls(chip);

	err = err ?: snd_ctl_add(chip->card, snd_ctl_new1(&zxr_output, chip));
	if (!err && zxr_direct_available(chip))
		err = snd_ctl_add(chip->card,
				  snd_ctl_new1(&zxr_direct_output, chip));
	if (err)
		return err;
	/* Add last: keeps the mixer IDs of the controls above unchanged. */
	kc = snd_ctl_new1(&zxr_monitor_control, chip);
	err = snd_ctl_add(chip->card, kc);
	if (!err)
		chip->z.monitor_ctl = kc;
	/* The level follows the switch, so its mixer number also stays late. */
	err = err ?: snd_ctl_add(chip->card,
				snd_ctl_new1(&zxr_monitor_level_control, chip));
	/* Speaker tuning comes after the existing controls for the same reason. */
	err = zxr_add_speaker_controls(chip);
	if (err)
		return err;
	/* Read-only presence last, so existing mixer IDs do not move. */
	err = snd_ctl_add(chip->card, snd_ctl_new1(&zxr_headphone_jack, chip));
	if (err)
		return err;
	/*
	 * Master Playback Switch is registered after every existing control
	 * (including Headphone Jack), so no mixer ID moves. Its DAC amp mute
	 * is applied by zxr_set_volume() on output changes and bring-up.
	 */
	return snd_ctl_add(chip->card, snd_ctl_new1(&zxr_master_switch, chip));
}

static int zxr_headphone_gain_get(struct snd_kcontrol *kc,
				  struct snd_ctl_elem_value *value)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);

	mutex_lock(&chip->z.mutex);
	/* This is the user's requested 600 ohm state, not the last relay
	 * write. Reading it must not turn it into 0 after an output switch,
	 * resume or a protection-forced low. */
	value->value.integer.value[0] = chip->zxr.hp_load_requested;
	mutex_unlock(&chip->z.mutex);
	return 0;
}

static int zxr_headphone_gain_put(struct snd_kcontrol *kc,
				  struct snd_ctl_elem_value *value)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	long high = value->value.integer.value[0];
	bool was_valid = false, was_high = false, changed = false;
	int err, recovery;

	if (high != 0 && high != 1)
		return -EINVAL;

	mutex_lock(&chip->z.mutex);
	err = zxr_mixer_ready(chip);
	if (err)
		goto out;
	changed = chip->zxr.hp_load_requested != high;
	if (!zxr_acm_headphones_active(chip)) {
		/* Not on the ACM headphones: keep the request for the next
		 * selection, but do not drive a relay that is out of path. */
		chip->zxr.hp_load_requested = high;
		err = changed;
		goto out;
	}
	if (!chip->z.output_valid) {
		err = -EBUSY;
		goto out;
	}
	/* Record the choice before touching the relay: it is the property
	 * that survives an output switch, suspend or a failed write. */
	chip->zxr.hp_load_requested = high;
	was_valid = chip->zxr.hp_gain_valid;
	was_high = chip->zxr.hp_high_gain;
	if (was_valid && high == was_high) {
		/* Off can reopen the pin after a failed change. */
		if (!high) {
			err = zxr_set_output_pin(chip, ZXR_ACM_HP_PIN,
						 ZXR_HEADPHONE_PIN_ON);
			if (err)
				goto notify;
		}
		err = changed;
		goto out;
	}
	/* Mute only the analog headphone pin while the relay changes. */
	err = zxr_set_output_pin(chip, ZXR_ACM_HP_PIN, 0);
	if (err) {
		/* The pin may be muted even if the readback failed. */
		chip->zxr.hp_gain_valid = false;
		goto notify;
	}
	if (high) {
		err = zxr_set_volume(chip, chip->z.volume);
		if (err)
			goto recover_low;
	}
	err = zxr_set_headphone_gain(chip, high);
	err = err ?: zxr_set_output_pin(chip, ZXR_ACM_HP_PIN,
					ZXR_HEADPHONE_PIN_ON);
	if (err)
		goto recover_low;
	err = changed;
	goto out;

recover_low:
	/* An unverified pin enable may have taken effect. Mute again first. */
	recovery = zxr_set_output_pin(chip, ZXR_ACM_HP_PIN, 0);
	recovery = recovery ?: zxr_set_headphone_gain(chip, false);
	recovery = recovery ?: zxr_set_output_pin(chip, ZXR_ACM_HP_PIN,
						  ZXR_HEADPHONE_PIN_ON);
	if (recovery) {
		chip->zxr.hp_gain_valid = false;
		dev_warn_ratelimited(chip->dev,
				     "ZxR: headphone gain recovery failed (%d); retry Low gain\n",
				     recovery);
	}
notify:
	zxr_headphone_gain_notify(chip, was_valid, was_high);
out:
	mutex_unlock(&chip->z.mutex);
	return err;
}

static const struct snd_kcontrol_new zxr_headphone_gain = {
	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
	.name = "ACM 600 Ohm Gain",
	.info = snd_ctl_boolean_mono_info,
	.get = zxr_headphone_gain_get,
	.put = zxr_headphone_gain_put,
};

/*
 * "Rear RCA In Mute Switch": DBpro RCA line-in (PCM 6) only.
 *
 * There is no usable capture gain on this path. ADC 0x08's input-amp
 * register accepts 0..23 (caps 0x00031700: offset 0, 23 steps of 0.75 dB)
 * and reads back exactly what is written, but it is not in the RCA audio
 * path: the captured level is bit-identical at every step. Pin 0x11 has
 * no amp (caps 0x0) and the converter's only connection is [0x11], so
 * there is no other gain element to program. The one real control is
 * pin 0x11's input enable: 0x24 = unmuted, 0x00 = muted. Exposing an
 * inert volume slider would be misleading, so only the mute is exposed.
 * The switch stores its state even when the line-in is closed and is
 * applied at prepare and on put while the stream is open. It does not
 * touch ADC 0x09 (optical in) or ADC 0x07 (mic).
 */
static int zxr_line_in_mute_get(struct snd_kcontrol *kc,
				struct snd_ctl_elem_value *value)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);

	mutex_lock(&chip->z.mutex);
	value->value.integer.value[0] = chip->zxr.line_in_enabled;
	mutex_unlock(&chip->z.mutex);
	return 0;
}

static int zxr_line_in_mute_put(struct snd_kcontrol *kc,
				struct snd_ctl_elem_value *value)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	long enabled = value->value.integer.value[0];
	bool changed;
	int err = 0;

	if (enabled != 0 && enabled != 1)
		return -EINVAL;

	mutex_lock(&chip->z.mutex);
	changed = chip->zxr.line_in_enabled != enabled;
	if (chip->zxr.line_in_prepared) {
		err = zxr_mixer_ready(chip);
		if (err)
			goto out;
		err = zxr_line_in_write(chip, enabled);
		if (err)
			goto out;
	}
	chip->zxr.line_in_enabled = enabled;
	err = changed;
out:
	mutex_unlock(&chip->z.mutex);
	return err;
}

static int zxr_add_controls(struct creative_chip *chip)
{
	struct snd_kcontrol *gain;
	unsigned int i;
	int err;

	err = snd_ctl_add(chip->card, snd_ctl_new1(&zxr_master_volume, chip));
	for (i = 0; !err && i < ARRAY_SIZE(zxr_capture_controls); i++)
		err = snd_ctl_add(chip->card,
				  snd_ctl_new1(&zxr_capture_controls[i], chip));
	if (z_fx_infx_available(chip))
		for (i = 0; !err && i < ARRAY_SIZE(zxr_infx_controls); i++)
			err = snd_ctl_add(chip->card,
					  snd_ctl_new1(&zxr_infx_controls[i], chip));
	if (err)
		return err;

	gain = snd_ctl_new1(&zxr_headphone_gain, chip);
	err = snd_ctl_add(chip->card, gain);
	if (!err)
		chip->zxr.hp_gain_ctl = gain;
	return err;
}

int creative_zxr_hold_reset(struct creative_chip *chip)
{
	u32 ctl;
	int err;

	creative_hda_writel(chip, AZX_REG_GCTL, 0);
	err = readl_poll_timeout(chip->hda_regs + AZX_REG_GCTL, ctl,
				 !(ctl & AZX_GCTL_RESET), 1000, 20000);
	chip->z.in_reset = !err;
	if (!err)
		creative_zxr_release_dma(chip);
	return err;
}

static int zxr_hda_start(struct creative_chip *chip)
{
	u16 gcap = creative_hda_readw(chip, AZX_REG_GCAP);
	unsigned int inputs = FIELD_GET(AZX_GCAP_ISS, gcap);
	u16 statests;
	int err;

	if (gcap == U16_MAX || !FIELD_GET(AZX_GCAP_OSS, gcap) || !inputs)
		return -ENODEV;
	if (chip->z.wuh_pcm && inputs <= CREATIVE_WUH_STREAM_IDX)
		return -ENODEV;
	chip->playback_stream_base = 0x80 + 0x20 * inputs;
	chip->playback_stream_tag = 1;

	creative_hda_writel(chip, AZX_REG_INTCTL, 0);
	err = creative_zxr_hold_reset(chip);
	if (err)
		return err;
	chip->z.in_reset = false;
	err = creative_hw_reset(chip);
	if (err)
		return err;

	/* Accept DSP reply announcements before starting the CORB and RIRB. */
	creative_hda_writel(chip, AZX_REG_GCTL, AZX_GCTL_RESET | AZX_GCTL_UNSOL);
	chip->unsol_parked = false;
	msleep(CREATIVE_CODEC_PROBE_DELAY_MS);
	statests = creative_hda_readw(chip, AZX_REG_STATESTS);
	if (statests == U16_MAX)
		return -ENODEV;
	chip->codec_mask = statests & 0x0f;
	creative_hda_writew(chip, AZX_REG_STATESTS, chip->codec_mask);
	dev_info(chip->dev, "ZxR: GCAP %#06x, STATESTS %#06x, output SD base %#x\n",
		 gcap, statests, chip->playback_stream_base);
	pci_set_master(chip->pci);
	err = z_send_type_verbs(chip, zxr_type_verbs,
				ARRAY_SIZE(zxr_type_verbs));
	if (err) {
		dev_err(chip->dev, "Z: codec-type init failed (%d)\n", err);
		return err;
	}
	err = creative_corb_init(chip);
	if (err)
		return err;
	return zxr_identify(chip);
}

static int zxr_bringup(struct creative_chip *chip)
{
	int err, clock_err = 0;

	mutex_lock(&chip->z.mutex);
	if (!chip->card) {
		chip->z.volume[0] = ZXR_VOLUME_DEFAULT;
		chip->z.volume[1] = ZXR_VOLUME_DEFAULT;
		/* Windows starts with the Master switch on; the value is kept
		 * across suspend so bring-up re-applies the same mute state.
		 */
		chip->z.muted = false;
		/*
		 * Windows VolumeSettings: Mic1Topo_Volume=+3 dB and
		 * Mic1Topo_Boost=+30 dB. Capture Volume is 1 dB/step with
		 * 0 dB at ZXR_CAPTURE_ZERO_DB (0x5a); the boost control is
		 * 0..ZXR_MIC_BOOST_MAX in 10 dB steps. The 0.75 dB/step
		 * register is the inert DBpro RCA line-in amp, not this path.
		 */
		chip->z.capture_volume[0] = ZXR_CAPTURE_ZERO_DB + 3;
		chip->z.capture_volume[1] = ZXR_CAPTURE_ZERO_DB + 3;
		chip->z.mic_boost = ZXR_MIC_BOOST_MAX;
		chip->z.capture_enabled = true;
		chip->zxr.line_in_enabled = true;
		/*
		 * Windows' monitoring slider is an endpoint volume with no
		 * static default; 100% keeps the proven full-mix loopback
		 * value (0) so the new control changes nothing until used.
		 */
		chip->z.monitor_level = 100;
		chip->z.infx_requested = zxr_infx_defaults;
		err = zxr_outfx_init(chip);
		if (err)
			goto out;
	}
	chip->z.codec_valid = false;
	chip->z.streams_touched = false;
	chip->z.mic_needs_setup = false;
	zxr_route_valid(chip, false);
	zxr_output_valid(chip, false);
	chip->z.jack_valid = false;
	chip->z.jack_sampled = 0;
	chip->z.capture_primed = false;
	chip->zxr.line_in_prepared = false;
	chip->z.capture_diag_done = false;
	chip->card_hung = false;
	chip->card_gone = false;
	chip->corb_to_run = 0;
	chip->codec_ok_mask = 0;
	WRITE_ONCE(chip->pb_format, 0);
	chip->z.playback_nid = 0;
	chip->zxr.direct_cleanup = false;
	chip->z.dsp_playback_ref = ZXR_DSP_REF_ABSENT;
	chip->z.processed_route_ready = false;
	chip->z.src_clock = 0;
	WRITE_ONCE(chip->cap_format, 0);
	WRITE_ONCE(chip->z.wuh_format, 0);
	chip->z.wuh_pin_touched = false;
	chip->z.monitor_active = false;
	WRITE_ONCE(chip->dsp_done, 0);
	creative_dsp_chipio_addr_invalidate();

	err = zxr_hda_start(chip);
	if (err) {
		dev_err(chip->dev, "ZxR: HDA/codec probe failed (%d)\n", err);
		goto out;
	}
	err = zxr_prepare_codec(chip);
	if (err) {
		dev_err(chip->dev, "ZxR: codec setup failed (%d)\n", err);
		goto out;
	}
	/* Enable the DSP widget after the group resets, before DSP_INIT. */
	err = zxr_write(chip, WIDGET_DSP_CTRL, AC_VERB_SET_UNSOLICITED_ENABLE,
			AC_USRSP_EN);
	if (err)
		dev_warn(chip->dev,
			 "ZxR: DSP reply announcement setup failed (%d)\n", err);
	err = z_load_firmware(chip);
	if (err)
		goto out;
	chip->z.streams_touched = true;
	err = zxr_route_init(chip, &clock_err);
	if (err) {
		dev_err(chip->dev, "ZxR: routing failed (%d)\n", err);
		goto out;
	}
	if (clock_err)
		err = clock_err;
	else if (chip->z.output == ZXR_DIRECT)
		err = zxr_apply_output(chip, ZXR_DIRECT);
	else
		err = zxr_setup_output(chip, chip->z.output == ZXR_SPEAKERS);
	if (creative_dead(chip))
		err = -ENODEV;
	if (err) {
		int mute_err;

		if (err == -ENODEV) {
			dev_err(chip->dev, "ZxR: output routing failed (%d)\n", err);
			goto out;
		}
		/* Keep capture available only after confirming the outputs are off. */
		mute_err = zxr_mute_pins(chip);
		if (creative_dead(chip))
			mute_err = -ENODEV;
		if (mute_err) {
			dev_err(chip->dev,
				"ZxR: output routing failed (%d), output mute failed (%d)\n",
				err, mute_err);
			err = mute_err;
			goto out;
		}
		dev_warn(chip->dev, "ZxR: playback unavailable (%d); reselect the output to retry\n",
			 err);
	} else {
		zxr_output_valid(chip, true);
	}
	memset(&chip->z.infx_applied, 0, sizeof(chip->z.infx_applied));
	zxr_route_valid(chip, !chip->z.mic_needs_setup);
	err = creative_dead(chip) ? -ENODEV : 0;
	if (err)
		goto out;
	/*
	 * The firmware/DSP bring-up resets the codec side and wipes the pin
	 * configuration defaults written by zxr_prepare_codec(). Apply the
	 * table again now that DSP setup is complete; the readback here is the
	 * one that reports a real mismatch.
	 */
	err = zxr_set_pin_configs(chip);
	if (err)
		goto out;
	WRITE_ONCE(chip->dsp_done, 1);
	WRITE_ONCE(chip->suspended, false);
	/* The bring-up reset the DSP: put a requested hardware monitor back. */
	zxr_monitor_sync(chip);
	dev_info(chip->dev, "ZxR: %s, microphone %s\n",
		 !chip->z.output_valid ? "playback unavailable" :
		 chip->z.output == ZXR_DIRECT ? "RCA Direct Stereo selected" :
		 chip->z.output == ZXR_SPEAKERS ? "RCA speakers configured" :
		 "ACM headphones configured",
		 chip->z.mic_needs_setup ? "waiting for D0" : "configured");
out:
	mutex_unlock(&chip->z.mutex);
	return err;
}

static void zxr_shutdown(struct creative_chip *chip, const char *why)
{
	bool codec_io, was_valid, was_high;
	unsigned int i;
	int err = 0, mic_err, gain_err, mon_err;

	/* Remove and probe unwind can reach here after snd_card_free(). */
	if (chip->card) {
		for (i = 0; i < chip->npcms; i++)
			snd_pcm_suspend_all(chip->pcms[i]);
	}
	mutex_lock(&chip->z.mutex);
	zxr_output_valid(chip, false);
	chip->z.jack_valid = false;
	chip->z.jack_sampled = 0;
	/* Never leave the internal mic loopbacks armed across suspend or
	 * unload; the requested switch state is restored on the next bring-up. */
	if (READ_ONCE(chip->dsp_done) && !creative_dead(chip)) {
		mon_err = zxr_monitor_write(chip, false);
		if (mon_err)
			dev_warn(chip->dev,
				 "ZxR: mic monitor shutdown failed (%d)\n",
				 mon_err);
	}
	chip->z.monitor_active = false;
	WRITE_ONCE(chip->dsp_done, 0);
	creative_irq_hands_off(chip);
	if (chip->z.irq_registered)
		synchronize_irq(chip->pci->irq);
	/* Stop the optical-in signal watch before the DBpro powers down. */
	creative_sense_stop(chip);
	creative_zxr_optical_shutdown(chip);
	codec_io = chip->corb_buf && chip->z.codec_valid &&
		   !creative_dead(chip);
	was_valid = chip->zxr.hp_gain_valid;
	was_high = chip->zxr.hp_high_gain;
	if (codec_io) {
		err = zxr_mute_pins(chip);
		/* A different pin may have failed after the ACM pin was muted. */
		gain_err = err ? zxr_set_output_pin(chip, ZXR_ACM_HP_PIN, 0) : 0;
		/* Protection sequence: park the relay low, but keep the user's
		 * 600 ohm request so bring-up can re-apply it. */
		gain_err = gain_err ?: zxr_set_headphone_gain(chip, false);
		if (gain_err) {
			chip->zxr.hp_gain_valid = false;
			dev_warn(chip->dev,
				 "ZxR: headphone gain shutdown incomplete (%d)\n",
				 gain_err);
		}
	} else {
		chip->zxr.hp_gain_valid = false;
	}
	zxr_headphone_gain_notify(chip, was_valid, was_high);
	if (codec_io) {
		if (!err) {
			mic_err = zxr_write(chip, ZXR_MIC_PIN,
					    AC_VERB_SET_PIN_WIDGET_CONTROL, 0);
			if (mic_err)
				dev_warn(chip->dev,
					 "ZxR: mic pin shutdown failed (%d)\n", mic_err);
		}
		/* Leave line-in at 0 dB, muted; prepare restores the slider. */
		zxr_line_in_restore_locked(chip);
		if (!err && chip->z.streams_touched) {
			err = zxr_stream(chip, 0x03, false);
			err = err ?: zxr_stream(chip, 0x04, false);
			err = err ?: zxr_stop_playback_route(chip);
			if (chip->z.dsp_playback_ref == ZXR_DSP_REF_OWNED)
				err = err ?: zxr_stream(chip, ZXR_DSP_PLAYBACK_STREAM, false);
			err = err ?: zxr_rate(chip, 0x41, ZXR_SR_192);
			err = err ?: zxr_rate(chip, 0x91, ZXR_SR_192);
			err = err ?: creative_dsp_chipio_write(chip, 0x18a020, 0x83);
		}
		zxr_release_wuh(chip);
		err = err ?: zxr_write(chip, 1, AC_VERB_SET_POWER_STATE, AC_PWRST_D3);
		err = err ?: zxr_chip_verb(chip, VENDOR_CHIPIO_CT_EXTENSIONS_ENABLE, 0);
		if (err)
			dev_warn(chip->dev, "ZxR: codec shutdown incomplete (%d)\n", err);
	} else {
		chip->zxr.line_in_prepared = false;
	}
	if (chip->corb_buf)
		creative_corb_free(chip);
	err = creative_zxr_hold_reset(chip);
	pci_clear_master(chip->pci);
	if (err)
		dev_warn(chip->dev, "ZxR: controller reset timed out (%d)\n", err);
	dev_info(chip->dev, "ZxR: %s, bus mastering disabled\n", why);
	mutex_unlock(&chip->z.mutex);
}

static const struct creative_board_ops zxr_ops = {
	.pcm_init = creative_zxr_pcm_init,
};

const struct creative_board creative_board_zxr = {
	.subsys = CREATIVE_SUBSYS_ZXR_PCI,
	.name = "Sound Blaster ZxR",
	.driver_id = "SB-ZxR",
	.family = CREATIVE_FAMILY_Z,
	.z = &z_cards[5],	/* the ZxR descriptor */
	.ops = &zxr_ops,
};
