// SPDX-License-Identifier: GPL-2.0-or-later
// Z-family core: verbs, volume and the master switch.
//
// C7a pilot slice from cards/z/zxr/zxr_core.c at 1118bff. Card-only
// identity/DBpro/600-ohm/Direct/RCA code stays in zxr_core.c.

#include <linux/kernel.h>
#include <sound/hda_verbs.h>
#include "ca0132_regs.h"
#include "creative.h"

#define ZXR_MAIN_CAD		Z_MAIN_CAD
#define ZXR_CODEC_ID		Z_CODEC_ID
#define ZXR_DAC			0x02
#define ZXR_ACM_PIN_DAC		0x03
#define ZXR_REAR_DAC		0x04
#define ZXR_VOLUME_MAX		0x5a
#define ZXR_VOLUME_DEFAULT	(ZXR_VOLUME_MAX - 36)

static int zxr_read(struct creative_chip *chip, u8 cad, u8 nid, u16 verb,
		    u16 value, u32 *response)
{
	int err = creative_corb_send_verb_sync(chip,
				creative_verb(cad, nid, verb, value), response);

	if (err)
		return err;
	return *response == U32_MAX ? -EIO : 0;
}

static int zxr_write(struct creative_chip *chip, u8 nid, u16 verb, u16 val)
{
	u32 response;

	return zxr_read(chip, ZXR_MAIN_CAD, nid, verb, val, &response);
}

static int zxr_chip_verb(struct creative_chip *chip, u16 verb, u8 val)
{
	return zxr_write(chip, WIDGET_CHIP_CTRL, verb, val);
}

static int zxr_codec_id(struct creative_chip *chip, u8 cad, u32 *ssid)
{
	u32 vendor;
	int err;

	err = zxr_read(chip, cad, 0, AC_VERB_PARAMETERS, AC_PAR_VENDOR_ID,
		       &vendor);
	if (err || vendor != ZXR_CODEC_ID)
		return err ?: -ENODEV;
	err = zxr_read(chip, cad, 0, AC_VERB_PARAMETERS, AC_PAR_SUBSYSTEM_ID,
		       ssid);
	if (!err && *ssid)
		return 0;
	return zxr_read(chip, cad, 1, AC_VERB_GET_SUBSYSTEM_ID, 0, ssid);
}

static int zxr_set_dac_volume(struct creative_chip *chip, u8 nid,
			      const u8 volume[2])
{
	u8 mute = chip->z.muted ? AC_AMP_MUTE : 0;
	int err;

	/*
	 * Master Playback Switch is the DAC amp mute bit on the two channels,
	 * not a DSP request: the gain word keeps the stored Master volume so
	 * unmuting restores the same level without a volume round-trip.
	 */
	err = zxr_write(chip, nid, AC_VERB_SET_AMP_GAIN_MUTE,
			AC_AMP_SET_OUTPUT | AC_AMP_SET_LEFT | mute | volume[0]);
	return err ?: zxr_write(chip, nid, AC_VERB_SET_AMP_GAIN_MUTE,
				AC_AMP_SET_OUTPUT | AC_AMP_SET_RIGHT | mute |
				volume[1]);
}

static int zxr_set_volume(struct creative_chip *chip, const u8 volume[2])
{
	int err;

	/* Front and Center/Sub were already programmed by the stereo path. */
	err = zxr_set_dac_volume(chip, ZXR_DAC, volume);
	err = err ?: zxr_set_dac_volume(chip, ZXR_ACM_PIN_DAC, volume);
	if (err)
		return err;
	/* Rear is new with 5.1. A missing/ asleep converter must not break
	 * the stereo and headphone paths that do not use it.
	 */
	err = zxr_set_dac_volume(chip, ZXR_REAR_DAC, volume);
	if (err)
		dev_warn_ratelimited(chip->dev,
				     "ZxR: rear DAC volume not applied (%d)\n", err);
	return 0;
}

static const DECLARE_TLV_DB_SCALE(zxr_volume_tlv, -9000, 100, 0);

static int zxr_volume_info(struct snd_kcontrol *kc,
			   struct snd_ctl_elem_info *info)
{
	info->type = SNDRV_CTL_ELEM_TYPE_INTEGER;
	info->count = 2;
	info->value.integer.min = 0;
	info->value.integer.max = ZXR_VOLUME_MAX;
	return 0;
}

static int zxr_volume_get(struct snd_kcontrol *kc,
			  struct snd_ctl_elem_value *value)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);

	mutex_lock(&chip->z.mutex);
	value->value.integer.value[0] = chip->z.volume[0];
	value->value.integer.value[1] = chip->z.volume[1];
	mutex_unlock(&chip->z.mutex);
	return 0;
}

static int zxr_mixer_ready(struct creative_chip *chip)
{
	if (creative_dead(chip) || READ_ONCE(chip->unloading))
		return -ENODEV;
	if (READ_ONCE(chip->suspended) || !READ_ONCE(chip->dsp_done))
		return -EBUSY;
	return 0;
}

static int zxr_volume_put(struct snd_kcontrol *kc,
			  struct snd_ctl_elem_value *value)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	long left = value->value.integer.value[0];
	long right = value->value.integer.value[1];
	u8 volume[2];
	bool changed;
	int err;

	if (left < 0 || left > ZXR_VOLUME_MAX ||
	    right < 0 || right > ZXR_VOLUME_MAX)
		return -EINVAL;
	volume[0] = left;
	volume[1] = right;

	mutex_lock(&chip->z.mutex);
	err = zxr_mixer_ready(chip);
	if (err)
		goto out;
	changed = memcmp(chip->z.volume, volume, sizeof(volume)) != 0;
	err = zxr_set_volume(chip, volume);
	if (err) {
		/* A failed verb may have left only part of the new level set. */
		zxr_set_volume(chip, chip->z.volume);
	} else {
		memcpy(chip->z.volume, volume, sizeof(volume));
		err = changed;
	}
out:
	mutex_unlock(&chip->z.mutex);
	return err;
}

static const struct snd_kcontrol_new zxr_master_volume = {
	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
	.name = "Master Playback Volume",
	.access = SNDRV_CTL_ELEM_ACCESS_READWRITE | SNDRV_CTL_ELEM_ACCESS_TLV_READ,
	.info = zxr_volume_info,
	.get = zxr_volume_get,
	.put = zxr_volume_put,
	.tlv.p = zxr_volume_tlv,
};

/*
 * Windows has a Master Playback switch next to the volume (the panel's
 * Mixer page). It is the DAC amp mute, the same SET_AMP_GAIN_MUTE path the
 * volume uses, not a DSP mute (0x96/0x3a has separate speaker-tune
 * semantics). The stored volume is never changed, so a route change or a
 * resume can re-send it and unmuting returns to the same level.
 */
static int zxr_master_switch_get(struct snd_kcontrol *kc,
				 struct snd_ctl_elem_value *value)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);

	mutex_lock(&chip->z.mutex);
	/* ALSA Playback Switch: 1 = on (unmuted), 0 = off (muted). */
	value->value.integer.value[0] = !chip->z.muted;
	mutex_unlock(&chip->z.mutex);
	return 0;
}

static int zxr_master_switch_put(struct snd_kcontrol *kc,
				 struct snd_ctl_elem_value *value)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	bool on = !!value->value.integer.value[0];
	bool was_muted;
	bool changed;
	int err;

	mutex_lock(&chip->z.mutex);
	err = zxr_mixer_ready(chip);
	if (err)
		goto out;
	was_muted = chip->z.muted;
	changed = was_muted != !on;
	chip->z.muted = !on;
	err = zxr_set_volume(chip, chip->z.volume);
	if (err) {
		/* A partial write can leave one DAC muted: put the old state
		 * back before reporting the failure.
		 */
		chip->z.muted = was_muted;
		zxr_set_volume(chip, chip->z.volume);
	} else {
		err = changed;
	}
out:
	mutex_unlock(&chip->z.mutex);
	return err;
}

static const struct snd_kcontrol_new zxr_master_switch = {
	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
	.name = "Master Playback Switch",
	.info = snd_ctl_boolean_mono_info,
	.get = zxr_master_switch_get,
	.put = zxr_master_switch_put,
};
