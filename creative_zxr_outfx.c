// SPDX-License-Identifier: GPL-2.0-or-later
// ZxR stereo headphone effects. Included by creative_zxr_core.c.
// EQ preset data adapted from the Linux CA0132 driver, Copyright (c) 2011
// Creative Technology Ltd.

enum zxr_outfx_type {
	ZXR_FX_SWITCH, ZXR_FX_PERCENT, ZXR_FX_MODE, ZXR_FX_XOVER,
	ZXR_FX_DB, ZXR_FX_PRESET, ZXR_FX_SPKCFG,
};

struct zxr_outfx_param {
	const char *name;
	enum zxr_outfx_type type;
	u8 gate;	/* effect switch that enables this parameter */
	s16 initial;
};

/* Index by the OUTPUT_CONTROL (0x96) request observed on the ZxR.
 * The EQ switch is independent of the five switches grouped under SBX.
 */
#define ZXR_EQ_SWITCH 0x09
#define ZXR_EQ_FIRST 0x0a
#define ZXR_EQ_VALUES 11
/* Software controls above the last headphone effect request (0x19). */
#define ZXR_SBX_MASTER 0x1a
#define ZXR_EQ_PRESET (ZXR_SBX_MASTER + 1)
#define ZXR_SPEAKER_CFG (ZXR_EQ_PRESET + 1)
#define ZXR_SCOUT (ZXR_SPEAKER_CFG + 1)

struct zxr_outfx_state {
	s16 value[ZXR_SBX_MASTER + 1];
	bool dirty;
};

struct zxr_outfx {
	struct zxr_outfx_state settings;
	struct snd_kcontrol *bands[ZXR_EQ_VALUES];
	struct snd_kcontrol *preset;
	struct snd_kcontrol *controls[ZXR_SCOUT + 1];
	bool scout;
	/* Scout Mode's saved Smart Volume and EQ state for the off transition. */
	bool saved_sv_on;
	s16 saved_sv_level;
	s16 saved_sv_mode;
	bool saved_eq_on;
	s16 saved_eq[ZXR_EQ_VALUES];
};

static const struct zxr_outfx_param zxr_outfx_params[] = {
	[0x00] = { "FX Surround Switch", ZXR_FX_SWITCH, 0, 1 },
	[0x01] = { "FX Surround Volume", ZXR_FX_PERCENT, 0x00, 67 },
	[0x02] = { "FX Dialog Plus Switch", ZXR_FX_SWITCH },
	[0x03] = { "FX Dialog Plus Volume", ZXR_FX_PERCENT, 0x02, 50 },
	[0x04] = { "FX Smart Volume Switch", ZXR_FX_SWITCH, 0, 1 },
	[0x05] = { "FX Smart Volume Volume", ZXR_FX_PERCENT, 0x04, 74 },
	[0x06] = { "FX Smart Volume Mode", ZXR_FX_MODE, 0x04 },
	[0x07] = { "FX Crystalizer Switch", ZXR_FX_SWITCH, 0, 1 },
	[0x08] = { "FX Crystalizer Volume", ZXR_FX_PERCENT, 0x07, 65 },
	[ZXR_EQ_SWITCH] = { "EQ Switch", ZXR_FX_SWITCH },
	[0x0a] = { "EQ Pre-gain Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
	[0x0b] = { "EQ 31Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
	[0x0c] = { "EQ 62Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
	[0x0d] = { "EQ 125Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
	[0x0e] = { "EQ 250Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
	[0x0f] = { "EQ 500Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
	[0x10] = { "EQ 1kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
	[0x11] = { "EQ 2kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
	[0x12] = { "EQ 4kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
	[0x13] = { "EQ 8kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
	[0x14] = { "EQ 16kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
	[0x17] = { "FX Bass Crossover (10 Hz)", ZXR_FX_XOVER, 0x18, 8 },
	[0x18] = { "FX Bass Switch", ZXR_FX_SWITCH, 0, 1 },
	[0x19] = { "FX Bass Volume", ZXR_FX_PERCENT, 0x18, 10 },
	[ZXR_SBX_MASTER] = { "SBX Switch", ZXR_FX_SWITCH },
	[ZXR_EQ_PRESET] = { "EQ Preset", ZXR_FX_PRESET },
	[ZXR_SPEAKER_CFG] = { "Speaker Config", ZXR_FX_SPKCFG },
	[ZXR_SCOUT] = { "Scout Mode", ZXR_FX_SWITCH },
};

/* Scout Mode's curve, as the AE-9's fx_scout sends it (tenths of a dB). */
static const s16 zxr_eq_scout[ZXR_EQ_VALUES] = {
	0, 20, 30, 30, -20, -20, 0, 30, 40, 30, 20
};

static const char * const zxr_sv_modes[] = { "Normal", "Loud", "Night" };
/* DSP 0x80/0x04 values for the ZxR layout; ca0132's speaker_channel_cfgs. */
static const char * const zxr_spk_names[] = { "2.0", "2.1", "4.0", "4.1", "5.1" };
static const u32 zxr_spk_cfgs[] = { 1, 2, 5, 6, 8 };
static_assert(ARRAY_SIZE(zxr_spk_names) == ZXR_SPK_COUNT);
static_assert(ARRAY_SIZE(zxr_spk_cfgs) == ZXR_SPK_COUNT);
static const DECLARE_TLV_DB_SCALE(zxr_eq_tlv, -1200, 10, 0);

/* The Z-series curves used by Linux ca0132, in tenths of a dB. */
static const s16 zxr_eq_curves[][ZXR_EQ_VALUES] = {
	{ 0 },						/* Flat */
	{ 0,   0,  11,  20,  0,  0,   0,   0, 20, 20, 20 }, /* Acoustic */
	{ 0,   0,  60,  60, 31,  0,   0,   0,  0, 31, 31 }, /* Classical */
	{ 0, -12,   0,  13, 13, 11,   0,   0, 20, 31, 40 }, /* Country */
	{ 0, -12,  20,  31, 42, -12, -12,  0,  0, 40, 40 }, /* Dance */
	{ 0,   0,   0,  11, 40, 40,  40,   0, 11, 31, 31 }, /* Jazz */
	{ 0,   0,  20,  20,  0,  0,   0,  11, 20, 20, 20 }, /* New Age */
	{ 0, -16,   0,  20, 20,  0, -12, -12,  0, 31, 60 }, /* Pop */
	{ 0, -12, -12,  11, 20, -12, -12,  0,  0, 40, 40 }, /* Rock */
	{ 0, -20, -12, -12,  0, 31,  40,  31,  0,  0, 11 }, /* Vocal */
};
static const char * const zxr_eq_names[] = {
	"Flat", "Acoustic", "Classical", "Country", "Dance", "Jazz",
	"New Age", "Pop", "Rock", "Vocal", "Custom",
};
static_assert(ARRAY_SIZE(zxr_eq_names) == ARRAY_SIZE(zxr_eq_curves) + 1);

static const struct {
	s16 min, max;
} zxr_outfx_ranges[] = {
	[ZXR_FX_SWITCH]  = { 0, 1 },
	[ZXR_FX_PERCENT] = { 0, 100 },
	[ZXR_FX_MODE]    = { 0, ARRAY_SIZE(zxr_sv_modes) - 1 },
	[ZXR_FX_XOVER]   = { 1, 100 },
	[ZXR_FX_DB]      = { -120, 120 },
	[ZXR_FX_PRESET]  = { 0, ARRAY_SIZE(zxr_eq_curves) },
	[ZXR_FX_SPKCFG]  = { 0, ZXR_SPK_COUNT - 1 },
};

static int zxr_outfx_init(struct creative_chip *chip)
{
	struct zxr_outfx *fx;
	unsigned int i;

	fx = devm_kzalloc(chip->dev, sizeof(*fx), GFP_KERNEL);
	if (!fx)
		return -ENOMEM;
	for (i = 0; i < ARRAY_SIZE(fx->settings.value); i++)
		fx->settings.value[i] = zxr_outfx_params[i].initial;
	chip->zxr_speaker_cfg = ZXR_SPK_2_0;
	chip->zxr_outfx = fx;
	return 0;
}

static unsigned int zxr_eq_preset(const struct zxr_outfx_state *fx)
{
	unsigned int i;

	for (i = 0; i < ARRAY_SIZE(zxr_eq_curves); i++)
		if (!memcmp(&fx->value[ZXR_EQ_FIRST], zxr_eq_curves[i],
			    sizeof(zxr_eq_curves[i])))
			break;
	return i;	/* Custom when none match. */
}

static bool zxr_outfx_on(const struct zxr_outfx_state *fx, unsigned int id)
{
	return fx->value[id] && (id == ZXR_EQ_SWITCH || fx->value[ZXR_SBX_MASTER]);
}

/* Upstream ca0132_alt_select_out(): 2.0 with SBX off keeps the Windows
 * 8.0 "no DSP processing" value; every other layout sends its speaker
 * config value even with SBX off.
 */
static int zxr_speaker_config(struct creative_chip *chip, bool sbx)
{
	u8 cfg = chip->zxr_speaker_cfg;

	if (cfg >= ZXR_SPK_COUNT)
		cfg = ZXR_SPK_2_0;
	if (cfg == ZXR_SPK_2_0 && !sbx)
		return zxr_scp(chip, 0x80, 0x04, fx_f32(8, 1));
	return zxr_scp(chip, 0x80, 0x04, fx_f32(zxr_spk_cfgs[cfg], 1));
}

/*
 * MASTERCONTROL 0x04 on the headphones: 0 is plain headphones, 1.0 lets
 * SBX drive the headphone virtualizer. Speakers keep their own 2.0/5.1
 * value above. Direct Stereo bypasses the DSP and never changes this.
 */
static int zxr_headphone_config(struct creative_chip *chip)
{
	const struct zxr_outfx_state *fx = &chip->zxr_outfx->settings;
	bool virt = fx->value[ZXR_SBX_MASTER];

	if (!ae9_is_zxr(chip))
		return -ENODEV;
	return zxr_scp(chip, 0x80, 0x04, fx_f32(virt ? 1 : 0, 1));
}

/*
 * Scout Mode is the AE-9's software preset: Smart Volume on at 90 in
 * Normal mode, plus its EQ curve. The previous Smart Volume and EQ state
 * is kept for the off transition; nothing reaches the DSP while disabled.
 */
static void zxr_outfx_scout_set(struct zxr_outfx *out, bool on)
{
	struct zxr_outfx_state *fx = &out->settings;

	if (on) {
		out->saved_sv_on = fx->value[0x04];
		out->saved_sv_level = fx->value[0x05];
		out->saved_sv_mode = fx->value[0x06];
		out->saved_eq_on = fx->value[ZXR_EQ_SWITCH];
		memcpy(out->saved_eq, &fx->value[ZXR_EQ_FIRST],
		       sizeof(out->saved_eq));
		fx->value[0x04] = 1;
		fx->value[0x05] = 90;
		fx->value[0x06] = 0;
		fx->value[ZXR_EQ_SWITCH] = 1;
		memcpy(&fx->value[ZXR_EQ_FIRST], zxr_eq_scout,
		       sizeof(zxr_eq_scout));
	} else {
		fx->value[0x04] = out->saved_sv_on;
		fx->value[0x05] = out->saved_sv_level;
		fx->value[0x06] = out->saved_sv_mode;
		fx->value[ZXR_EQ_SWITCH] = out->saved_eq_on;
		memcpy(&fx->value[ZXR_EQ_FIRST], out->saved_eq,
		       sizeof(out->saved_eq));
	}
	out->scout = on;
}

/* Scout Mode rewrites Smart Volume and EQ: refresh those controls. */
static void zxr_outfx_notify_others(struct creative_chip *chip,
				    struct snd_kcontrol *self)
{
	struct zxr_outfx *out = chip->zxr_outfx;
	unsigned int i;

	for (i = 0; i < ARRAY_SIZE(out->controls); i++)
		if (out->controls[i] && out->controls[i] != self)
			snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE,
				       &out->controls[i]->id);
}

/* Try every switch even if one of the writes fails. */
static int zxr_outfx_switches(struct creative_chip *chip,
			      const struct zxr_outfx_state *next,
			      const struct zxr_outfx_state *old)
{
	unsigned int i;
	int err, first = 0;

	for (i = 0; i < ZXR_SBX_MASTER; i++) {
		bool on;

		if (!zxr_outfx_params[i].name || zxr_outfx_params[i].type != ZXR_FX_SWITCH)
			continue;
		on = zxr_outfx_on(next, i);
		if (old && on == zxr_outfx_on(old, i))
			continue;
		err = zxr_effect_scp(chip, 0x96, i, fx_f32(on, 1));
		if (err && !first)
			first = err;
	}
	return first;
}

static int zxr_outfx_bypass(struct creative_chip *chip)
{
	static const struct zxr_outfx_state bypass;

	return zxr_outfx_switches(chip, &bypass, NULL);
}

/* Under zxr_mutex. Re-send parameters before enabling their effect. A
 * slider on a disabled effect is saved without changing the live signal.
 */
static int zxr_outfx_apply(struct creative_chip *chip,
			   const struct zxr_outfx_state *next,
			   const struct zxr_outfx_state *old, bool speakers)
{
	unsigned int i;
	int err;

	if (!old || old->value[ZXR_SBX_MASTER] !=
		     next->value[ZXR_SBX_MASTER]) {
		err = speakers ?
			zxr_speaker_config(chip, next->value[ZXR_SBX_MASTER]) :
			zxr_headphone_config(chip);
		if (err)
			return err;
	}

	for (i = 0; i < ZXR_SBX_MASTER; i++) {
		const struct zxr_outfx_param *p = &zxr_outfx_params[i];
		s32 value = next->value[i];
		u32 scale = 1;

		if (!p->name || p->type == ZXR_FX_SWITCH ||
		    !zxr_outfx_on(next, p->gate))
			continue;
		if (old && zxr_outfx_on(old, p->gate) &&
		    next->value[i] == old->value[i])
			continue;
		if (p->type == ZXR_FX_PERCENT)
			scale = 100;
		else if (p->type == ZXR_FX_DB)
			scale = 10;
		else if (p->type == ZXR_FX_XOVER)
			value *= 10;
		err = zxr_effect_scp(chip, 0x96, i, fx_f32(value, scale));
		if (err)
			return err;
	}
	return zxr_outfx_switches(chip, next, old);
}

/* Called while the output is muted at bring-up, or to roll back a failed
 * mixer change. Optional effects must not take down the mic or headphones.
 */
static int zxr_outfx_restore(struct creative_chip *chip, bool speakers)
{
	struct zxr_outfx_state *fx = &chip->zxr_outfx->settings;
	int err, bypass_err;

	lockdep_assert_held(&chip->zxr_mutex);
	err = zxr_outfx_apply(chip, fx, NULL, speakers);
	fx->dirty = !!err;
	if (err) {
		bypass_err = zxr_outfx_bypass(chip);
		if (speakers)
			bypass_err = bypass_err ?: zxr_speaker_config(chip, false);
		dev_warn_ratelimited(chip->dev,
					     "ZxR: output effects restore failed (%d), bypass result %d; retry a mixer setting\n",
				     err, bypass_err);
		return bypass_err;
	}
	return 0;
}

/* Live Speaker Config change while the speakers output is selected. */
static int zxr_spk_cfg_apply(struct creative_chip *chip)
{
	struct zxr_outfx_state *fx = &chip->zxr_outfx->settings;
	int err;

	err = zxr_speaker_mute(chip, true);
	err = err ?: zxr_enable_speaker_pins(chip);
	err = err ?: zxr_speaker_config(chip, fx->value[ZXR_SBX_MASTER]);
	return err ?: zxr_speaker_mute(chip, false);
}

static int zxr_outfx_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui)
{
	enum zxr_outfx_type type = zxr_outfx_params[kc->private_value].type;

	if (type == ZXR_FX_MODE)
		return snd_ctl_enum_info(ui, 1, ARRAY_SIZE(zxr_sv_modes), zxr_sv_modes);
	if (type == ZXR_FX_PRESET)
		return snd_ctl_enum_info(ui, 1, ARRAY_SIZE(zxr_eq_names), zxr_eq_names);
	if (type == ZXR_FX_SPKCFG)
		return snd_ctl_enum_info(ui, 1, ZXR_SPK_COUNT, zxr_spk_names);
	if (type == ZXR_FX_SWITCH)
		return snd_ctl_boolean_mono_info(kc, ui);
	ui->type = SNDRV_CTL_ELEM_TYPE_INTEGER;
	ui->count = 1;
	ui->value.integer.min = zxr_outfx_ranges[type].min;
	ui->value.integer.max = zxr_outfx_ranges[type].max;
	ui->value.integer.step = 1;
	return 0;
}

static int zxr_outfx_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	struct zxr_outfx_state *fx = &chip->zxr_outfx->settings;
	unsigned int id = kc->private_value;

	mutex_lock(&chip->zxr_mutex);
	if (id == ZXR_EQ_PRESET)
		val->value.enumerated.item[0] = zxr_eq_preset(fx);
	else if (id == ZXR_SPEAKER_CFG)
		val->value.enumerated.item[0] = chip->zxr_speaker_cfg;
	else if (id == ZXR_SCOUT)
		val->value.integer.value[0] = chip->zxr_outfx->scout;
	else if (zxr_outfx_params[id].type == ZXR_FX_MODE)
		val->value.enumerated.item[0] = fx->value[id];
	else
		val->value.integer.value[0] = fx->value[id];
	mutex_unlock(&chip->zxr_mutex);
	return 0;
}

static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	struct zxr_outfx *out = chip->zxr_outfx;
	struct zxr_outfx_state *fx = &out->settings, old;
	unsigned int i, id = kc->private_value;
	enum zxr_outfx_type type = zxr_outfx_params[id].type;
	long value = type == ZXR_FX_MODE || type == ZXR_FX_PRESET ||
		     type == ZXR_FX_SPKCFG ?
		     (long)val->value.enumerated.item[0] : val->value.integer.value[0];
	bool layout_change, speakers, scout_change, old_scout;
	u8 old_cfg;
	int err;

	if (!ae9_is_zxr(chip))
		return -ENODEV;
	if (value < zxr_outfx_ranges[type].min || value > zxr_outfx_ranges[type].max)
		return -EINVAL;

	mutex_lock(&chip->zxr_mutex);
	err = zxr_mixer_ready(chip);
	if (err)
		goto out;
	if (!chip->zxr_output_valid) {
		err = -EIO;
		goto out;
	}
	old = *fx;
	old_scout = out->scout;
	scout_change = id == ZXR_SCOUT;
	if (id == ZXR_SPEAKER_CFG) {
		if (value == chip->zxr_speaker_cfg && !old.dirty)
			goto out;
		old_cfg = chip->zxr_speaker_cfg;
		chip->zxr_speaker_cfg = value;
		/* Headphones and Direct hold the value for the next Speakers
		 * selection; only a live speakers route needs new pin/DSP work.
		 */
		if (chip->zxr_output != ZXR_SPEAKERS)
			goto notify;
		err = zxr_spk_cfg_apply(chip);
		if (!err) {
			err = 1;
			goto notify;
		}
		chip->zxr_speaker_cfg = old_cfg;
		{
			int recovery = zxr_speaker_mute(chip, true);

			recovery = recovery ?: zxr_enable_speaker_pins(chip);
			recovery = recovery ?: zxr_speaker_config(chip,
					old.value[ZXR_SBX_MASTER]);
			recovery = recovery ?: zxr_speaker_mute(chip, false);
			if (recovery) {
				int stop_err, pin_err;

				fx->dirty = true;
				zxr_output_valid(chip, false);
				stop_err = creative_zxr_stop_playback(chip, false);
				pin_err = zxr_set_output_pin(chip, ZXR_FRONT_PIN, 0);
				dev_warn_ratelimited(chip->dev,
						     "ZxR: speaker config recovery failed (%d), DMA stop %d, pin mute %d; reselect output\n",
						     recovery, stop_err, pin_err);
			}
		}
		goto out;
	}
	if (id == ZXR_SCOUT) {
		if (!!value == out->scout)
			goto out;
		zxr_outfx_scout_set(out, !!value);
	} else if (id == ZXR_EQ_PRESET) {
		/* Restoring "Custom" must leave the saved band values intact. */
		if (value < ARRAY_SIZE(zxr_eq_curves))
			memcpy(&fx->value[ZXR_EQ_FIRST], zxr_eq_curves[value],
			       sizeof(zxr_eq_curves[value]));
	} else {
		fx->value[id] = value;
	}
	if ((!old.dirty || chip->zxr_output == ZXR_DIRECT) &&
	    !memcmp(fx->value, old.value, sizeof(fx->value))) {
		/* Scout can change only its own switch if the saved values
		 * already match the preset; the DSP needs nothing then. */
		if (scout_change)
			goto notify;
		goto out;
	}
	/* Direct bypasses the DSP. Retain the requested settings for later. */
	if (chip->zxr_output == ZXR_DIRECT)
		goto notify;
	speakers = chip->zxr_output == ZXR_SPEAKERS;
	layout_change = speakers && (old.dirty ||
			old.value[ZXR_SBX_MASTER] != fx->value[ZXR_SBX_MASTER]);
	if (layout_change)
		err = zxr_speaker_mute(chip, true);
	err = err ?: zxr_outfx_apply(chip, fx, old.dirty ? NULL : &old, speakers);
	if (!err && layout_change)
		err = zxr_speaker_mute(chip, false);
	if (err) {
		int recovery;

		*fx = old;
		out->scout = old_scout;
		if (speakers) {
			recovery = zxr_speaker_mute(chip, true);
			recovery = recovery ?: zxr_outfx_restore(chip, true);
			recovery = recovery ?: zxr_speaker_mute(chip, false);
		} else {
			recovery = zxr_outfx_restore(chip, false);
		}
		if (recovery) {
			int stop_err, pin_err;
			u8 pin = speakers ? ZXR_FRONT_PIN : ZXR_ACM_HP_PIN;

			fx->dirty = true;
			zxr_output_valid(chip, false);
			stop_err = creative_zxr_stop_playback(chip, false);
			pin_err = zxr_set_output_pin(chip, pin, 0);
			dev_warn_ratelimited(chip->dev,
					     "ZxR: effects recovery failed (%d), DMA stop %d, pin mute %d; reselect output\n",
					     recovery, stop_err, pin_err);
		}
		goto out;
	}
	fx->dirty = false;
notify:
	if (scout_change) {
		zxr_outfx_notify_others(chip, kc);
	} else if (id == ZXR_EQ_PRESET) {
		for (i = 0; i < ZXR_EQ_VALUES; i++)
			if (old.value[ZXR_EQ_FIRST + i] != fx->value[ZXR_EQ_FIRST + i])
				snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE,
					       &out->bands[i]->id);
	} else if (type == ZXR_FX_DB && zxr_eq_preset(&old) != zxr_eq_preset(fx)) {
		snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE, &out->preset->id);
	}
	err = 1;
out:
	mutex_unlock(&chip->zxr_mutex);
	return err;
}

static int zxr_add_outfx_controls(struct creative_chip *chip)
{
	unsigned int i;
	int err;

	for (i = 0; i < ARRAY_SIZE(zxr_outfx_params); i++) {
		const struct zxr_outfx_param *p = &zxr_outfx_params[i];
		struct snd_kcontrol *kc;
		struct snd_kcontrol_new kn = {
			.iface = SNDRV_CTL_ELEM_IFACE_MIXER, .name = p->name,
			.access = SNDRV_CTL_ELEM_ACCESS_READWRITE,
			.info = zxr_outfx_info, .get = zxr_outfx_get,
			.put = zxr_outfx_put, .private_value = i,
		};

		if (!p->name)
			continue;
		if (p->type == ZXR_FX_DB) {
			kn.access |= SNDRV_CTL_ELEM_ACCESS_TLV_READ;
			kn.tlv.p = zxr_eq_tlv;
		}
		kc = snd_ctl_new1(&kn, chip);
		err = snd_ctl_add(chip->card, kc);
		if (err)
			return err;
		chip->zxr_outfx->controls[i] = kc;
		if (p->type == ZXR_FX_DB)
			chip->zxr_outfx->bands[i - ZXR_EQ_FIRST] = kc;
		else if (i == ZXR_EQ_PRESET)
			chip->zxr_outfx->preset = kc;
	}
	return 0;
}
