// SPDX-License-Identifier: GPL-2.0-or-later
// Z-family CrystalVoice/InFX controls and application to the microphone path.
// The ZxR profile lives in cards/z/zxr/zxr_fx.c; cards without a profile
// (Z/Zx/Z SE until measured) expose no InFX controls and apply no requests.

#define ZXR_CV_MODULE		0x95
#define ZXR_CV_AEC		0x00
#define ZXR_CV_NR		0x04
#define ZXR_CV_NR_LEVEL		0x05
#define ZXR_CV_FOCUS		0x06
#define ZXR_CV_FOCUS_SETUP	0x07
#define ZXR_CV_FOCUS_WIDTH	0x08
#define ZXR_CV_MORPH		0x0a
#define ZXR_CV_SVM		0x2c
#define ZXR_CV_SVM_LEVEL	0x2d
#define ZXR_CV_MICEQ		0x13
#define ZXR_CV_MICEQ_BAND0	0x14
#define ZXR_MICEQ_BANDS		8
/*
 * The Windows DSP command map proves the Mic EQ gain group is a float in
 * dB with 0.1 dB panel resolution (13-dsp-command-map.md 3.1), but the
 * slider limits come from the driver's runtime GetParamInfo and are not
 * in the static files. The recovered Windows preset curves span -5..+12 dB,
 * so expose +/-12 dB in 0.1 dB steps, the same convention as the proven
 * Graphic EQ control. Flat is 0 and the equalizer starts off.
 */
#define ZXR_MICEQ_GAIN_MIN	(-120)	/* tenths of a dB */
#define ZXR_MICEQ_GAIN_MAX	120

/* num/den as IEEE-754 single bits, without the FPU.  Same conversion as the
 * AE family's fx_f32(), kept local so z_fx.c does not depend on AE code.
 * |num/den| >= 2^-16.
 */
static u32 z_fx_f32(s32 num, u32 den)
{
	u64 q;
	u32 sign = num < 0 ? BIT(31) : 0, mant;
	int p, e;

	if (!num)
		return 0;
	q = div_u64((u64)abs(num) << 40, den);
	p = fls64(q) - 1;
	e = p - 40;
	if (p > 23)
		mant = (u32)((q + (1ULL << (p - 24))) >> (p - 23));
	else
		mant = (u32)(q << (23 - p));
	if (mant >> 24) {
		mant >>= 1;
		e++;
	}
	return sign | ((u32)(e + 127) << 23) | (mant & 0x7fffff);
}

static const struct z_fx_profile *z_fx_profile(const struct creative_chip *chip)
{
	const struct z_card_desc *d = z_card(chip);

	return d ? d->fx : NULL;
}

static bool z_fx_infx_available(const struct creative_chip *chip)
{
	const struct z_fx_profile *p = z_fx_profile(chip);

	return z_has_cap(chip, Z_CAP_CV) && p && p->infx;
}

static bool z_fx_outfx_available(const struct creative_chip *chip)
{
	const struct z_fx_profile *p = z_fx_profile(chip);

	return p && p->outfx;
}

static const char *z_fx_tag(const struct creative_chip *chip)
{
	const struct z_card_desc *d = z_card(chip);

	if (!d)
		return "Z-family";
	switch (d->id) {
	case Z_CARD_ZXR:
		return "ZxR";
	case Z_CARD_ZX:
		return "Zx";
	case Z_CARD_ZSE:
		return "Z SE";
	default:
		return "Z";
	}
}

static int zxr_voice_switch(struct creative_chip *chip, u8 request, bool on)
{
	return zxr_effect_scp(chip, ZXR_CV_MODULE, request, on ? 0x3f800000 : 0);
}

static bool zxr_voice_changed(const s16 *old, const s16 *next,
			      enum zxr_infx_control id)
{
	return !old || old[id] != next[id];
}

static bool zxr_voice_param_changed(const s16 *old, const s16 *next,
				    enum zxr_infx_control sw,
				    enum zxr_infx_control param)
{
	return next[sw] && (zxr_voice_changed(old, next, sw) ||
			    zxr_voice_changed(old, next, param));
}

static int zxr_voice_morph(struct creative_chip *chip, const s16 *next,
			   const s16 *old)
{
	const struct creative_voicefx_preset *presets;
	unsigned int count, i, preset = next[ZXR_INFX_MORPH_PRESET];
	int err = 0;

	if (!zxr_voice_param_changed(old, next, ZXR_INFX_MORPH,
				     ZXR_INFX_MORPH_PRESET)) {
		if (zxr_voice_changed(old, next, ZXR_INFX_MORPH))
			return zxr_voice_switch(chip, ZXR_CV_MORPH, false);
		return 0;
	}

	presets = creative_voicefx_presets(&count);
	if (preset >= count)
		return -EINVAL;
	if (old && old[ZXR_INFX_MORPH])
		err = zxr_voice_switch(chip, ZXR_CV_MORPH, false);
	/* The hardware switch is independent of the selected voice. */
	for (i = 1; !err && i < ARRAY_SIZE(presets[preset].vals); i++)
		err = zxr_effect_scp(chip, ZXR_CV_MODULE, ZXR_CV_MORPH + i,
				    presets[preset].vals[i]);
	return err ?: zxr_voice_switch(chip, ZXR_CV_MORPH, true);
}

/*
 * Mic EQ, module 0x95: the enable word at request 0x13 and the eight band
 * gains at 0x14..0x1b, each an IEEE-754 float in dB. The map recovered the
 * whole group (table + feature definition + firmware code); the centre
 * frequency (0x1c..0x23) and width (0x24..0x2b) groups are only [D] and
 * have no documented range, so this driver leaves them at the firmware
 * defaults Windows' own boot relies on and does not write them.
 *
 * Bands go before the enable so the first processed frame does not use
 * stale gains. A single band change is sent on its own; enabling sends all
 * eight, matching the Windows preset-apply path.
 */
static int zxr_miceq_apply(struct creative_chip *chip, const s16 *next,
			   const s16 *old)
{
	bool enable = zxr_voice_changed(old, next, ZXR_INFX_MICEQ);
	unsigned int i;
	int err = 0;

	if (!next[ZXR_INFX_MICEQ])
		return enable ? zxr_voice_switch(chip, ZXR_CV_MICEQ, false) : 0;

	for (i = 0; i < ZXR_MICEQ_BANDS; i++) {
		enum zxr_infx_control id = ZXR_INFX_MICEQ_BAND0 + i;

		if (!enable && !zxr_voice_changed(old, next, id))
			continue;
		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE,
					    ZXR_CV_MICEQ_BAND0 + i,
					    z_fx_f32(next[id], 10));
	}
	if (!err && enable)
		err = zxr_voice_switch(chip, ZXR_CV_MICEQ, true);
	return err;
}

static int zxr_program_voice(struct creative_chip *chip, const s16 *next,
			     const s16 *old)
{
	int err;

	/*
	 * Windows' voice/factory block starts with the fixed three-band
	 * VoiceFX setup: 400/1400/2000 Hz, all three bands enabled, the two
	 * following slots off (0x95/0b..12, captured in the factory reset).
	 */
	if (!old) {
		err = zxr_effect_scp(chip, ZXR_CV_MODULE, 0x0b, creative_int_f32(400));
		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, 0x0c, creative_int_f32(1400));
		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, 0x0d, creative_int_f32(2000));
		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, 0x0e, 0x3f800000);
		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, 0x0f, 0x3f800000);
		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, 0x10, 0x3f800000);
		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, 0x11, 0);
		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, 0x12, 0);
		if (err)
			return err;
	}

	err = zxr_voice_morph(chip, next, old);
	if (zxr_voice_param_changed(old, next, ZXR_INFX_NR, ZXR_INFX_NR_LEVEL))
		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, ZXR_CV_NR_LEVEL,
					   z_fx_f32(next[ZXR_INFX_NR_LEVEL], 100));
	if (zxr_voice_changed(old, next, ZXR_INFX_NR)) {
		err = err ?: zxr_voice_switch(chip, ZXR_CV_NR, next[ZXR_INFX_NR]);
		err = err ?: zxr_effect_scp(chip, 0x47, 0x00,
					   next[ZXR_INFX_NR] ? 0x3f800000 : 0);
	}
	if (zxr_voice_changed(old, next, ZXR_INFX_AEC))
		err = err ?: zxr_voice_switch(chip, ZXR_CV_AEC, next[ZXR_INFX_AEC]);
	if (zxr_voice_param_changed(old, next, ZXR_INFX_SVM, ZXR_INFX_SVM_LEVEL))
		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, ZXR_CV_SVM_LEVEL,
					   z_fx_f32(next[ZXR_INFX_SVM_LEVEL], 100));
	if (zxr_voice_changed(old, next, ZXR_INFX_SVM))
		err = err ?: zxr_voice_switch(chip, ZXR_CV_SVM, next[ZXR_INFX_SVM]);
	if (next[ZXR_INFX_FOCUS] && zxr_voice_changed(old, next, ZXR_INFX_FOCUS))
		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, ZXR_CV_FOCUS_SETUP,
					   0x3d4ccccd); /* Windows' 0.05 */
	if (zxr_voice_param_changed(old, next, ZXR_INFX_FOCUS, ZXR_INFX_FOCUS_WIDTH))
		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, ZXR_CV_FOCUS_WIDTH,
					   creative_int_f32(next[ZXR_INFX_FOCUS_WIDTH]));
	if (zxr_voice_changed(old, next, ZXR_INFX_FOCUS))
		err = err ?: zxr_voice_switch(chip, ZXR_CV_FOCUS, next[ZXR_INFX_FOCUS]);
	if (z_fx_profile(chip)->mic_eq)
		err = err ?: zxr_miceq_apply(chip, next, old);
	return err;
}

static bool zxr_infx_reroute(const s16 *old, const s16 *next)
{
	return zxr_voice_changed(old, next, ZXR_INFX_MASTER) ||
	       zxr_voice_changed(old, next, ZXR_INFX_FOCUS);
}

/* Called with zxr_mutex held, after the mic power and binding checks. */
static int zxr_switch_infx(struct creative_chip *chip, const s16 *next,
			   const s16 *old, u8 binding)
{
	static const s16 off[ZXR_INFX_COUNT];
	int err;

	if (!zxr_infx_reroute(old, next))
		return next[ZXR_INFX_MASTER] ? zxr_program_voice(chip, next, old) : 0;

	err = zxr_write(chip, ZXR_ADC, AC_VERB_SET_CHANNEL_STREAMID, 0);
	err = err ?: zxr_program_voice(chip, off, NULL);
	if (err)
		return err;
	if (next[ZXR_INFX_MASTER]) {
		err = zxr_enable_infx(chip, next[ZXR_INFX_FOCUS],
				      !old || old[ZXR_INFX_MASTER]);
		err = err ?: zxr_program_voice(chip, next, off);
	} else {
		err = zxr_setup_mic(chip);
	}
	return err ?: zxr_write(chip, ZXR_ADC, AC_VERB_SET_CHANNEL_STREAMID,
				binding);
}

static int zxr_apply_infx(struct creative_chip *chip,
			  const struct zxr_infx_state *requested, u8 binding)
{
	struct zxr_infx_state next = *requested, previous = { };
	const s16 *old = NULL;
	bool reroute;
	int err, restore;

	lockdep_assert_held(&chip->z.mutex);
	if (!z_fx_infx_available(chip))
		return 0;
	if (!next.value[ZXR_INFX_MASTER]) {
		next.value[ZXR_INFX_NR] = 0;
		next.value[ZXR_INFX_AEC] = 0;
		next.value[ZXR_INFX_SVM] = 0;
		next.value[ZXR_INFX_FOCUS] = 0;
		/* The VIP voice processor, Mic EQ included, is bypassed. */
		next.value[ZXR_INFX_MICEQ] = 0;
		/* Windows can route Voice Morph with Voice Clarity off. */
		next.value[ZXR_INFX_MASTER] = next.value[ZXR_INFX_MORPH];
	}
	if (chip->z.infx_valid) {
		previous = chip->z.infx_applied;
		old = previous.value;
	}
	reroute = zxr_infx_reroute(old, next.value);
	zxr_route_valid(chip, false);
	err = zxr_switch_infx(chip, next.value, old, binding);
	if (err) {
		restore = zxr_switch_infx(chip, previous.value,
					  reroute ? NULL : next.value, binding);
		zxr_route_valid(chip, old && !restore);
		if (restore)
			dev_warn(chip->dev, "%s: InFX rollback failed (%d)\n",
				 z_fx_tag(chip), restore);
		else
			chip->z.infx_applied = previous;
		return err;
	}

	chip->z.infx_applied = next;
	zxr_route_valid(chip, true);
	if (zxr_voice_changed(old, next.value, ZXR_INFX_MASTER))
		dev_info(chip->dev, "%s: InFX %s (ADC stream/channel %#x)\n",
			 z_fx_tag(chip),
			 next.value[ZXR_INFX_MASTER] ? "enabled" : "disabled",
			 binding);
	if (zxr_voice_changed(old, next.value, ZXR_INFX_NR))
		dev_info(chip->dev, "%s: Noise Reduction %s (level %u%%)\n",
			 z_fx_tag(chip),
			 next.value[ZXR_INFX_NR] ? "enabled" : "disabled",
			 next.value[ZXR_INFX_NR_LEVEL]);
	if (zxr_voice_changed(old, next.value, ZXR_INFX_MICEQ))
		dev_info(chip->dev, "%s: Mic EQ %s\n", z_fx_tag(chip),
			 next.value[ZXR_INFX_MICEQ] ? "enabled" : "disabled");
	return 0;
}

static void zxr_infx_range(enum zxr_infx_control id, int *min, int *max)
{
	*min = 0;
	switch (id) {
	case ZXR_INFX_NR_LEVEL:
	case ZXR_INFX_SVM_LEVEL:
		*max = 100;
		break;
	case ZXR_INFX_FOCUS_WIDTH:
		*min = 20;
		*max = 180;
		break;
	case ZXR_INFX_MICEQ_BAND0 ... ZXR_INFX_MICEQ_BAND7:
		*min = ZXR_MICEQ_GAIN_MIN;
		*max = ZXR_MICEQ_GAIN_MAX;
		break;
	case ZXR_INFX_MORPH_PRESET: {
		unsigned int count;

		creative_voicefx_presets(&count);
		*max = count - 1;
		break;
	}
	default:
		*max = 1;
		break;
	}
}

static int zxr_infx_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *info)
{
	const struct creative_voicefx_preset *presets;
	unsigned int count, item;
	int min, max;

	if (kc->private_value == ZXR_INFX_MORPH_PRESET) {
		presets = creative_voicefx_presets(&count);
		item = min_t(unsigned int, info->value.enumerated.item, count - 1);
		info->type = SNDRV_CTL_ELEM_TYPE_ENUMERATED;
		info->count = 1;
		info->value.enumerated.items = count;
		info->value.enumerated.item = item;
		strscpy(info->value.enumerated.name, presets[item].name);
		return 0;
	}
	zxr_infx_range(kc->private_value, &min, &max);
	if (max == 1)
		return snd_ctl_boolean_mono_info(kc, info);
	info->type = SNDRV_CTL_ELEM_TYPE_INTEGER;
	info->count = 1;
	info->value.integer.min = min;
	info->value.integer.max = max;
	info->value.integer.step = 1;
	return 0;
}

static int zxr_infx_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	enum zxr_infx_control id = kc->private_value;
	s16 value;

	mutex_lock(&chip->z.mutex);
	value = chip->z.infx_requested.value[id];
	mutex_unlock(&chip->z.mutex);
	if (id == ZXR_INFX_MORPH_PRESET)
		val->value.enumerated.item[0] = value;
	else
		val->value.integer.value[0] = value;
	return 0;
}

static int zxr_infx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	enum zxr_infx_control id = kc->private_value;
	struct zxr_infx_state requested;
	int min, max;
	u32 binding;
	long value;
	bool changed;
	int err;

	if (id == ZXR_INFX_MORPH_PRESET)
		value = val->value.enumerated.item[0];
	else
		value = val->value.integer.value[0];
	zxr_infx_range(id, &min, &max);
	if (value < min || value > max)
		return -EINVAL;

	mutex_lock(&chip->z.mutex);
	err = zxr_mixer_ready(chip);
	if (err)
		goto out;
	requested = chip->z.infx_requested;
	changed = requested.value[id] != value;
	requested.value[id] = value;
	/* With no prepared PCM, keep the request for the next prepare. */
	if (READ_ONCE(chip->cap_format) && (changed || !chip->z.infx_valid)) {
		err = zxr_log_codec_power(chip, "infx-control", true);
		err = err ?: zxr_read(chip, ZXR_MAIN_CAD, ZXR_ADC,
				       AC_VERB_GET_CONV, 0, &binding);
		if (err)
			goto out;
		/* A failed reroute can leave this prepared ADC detached. */
		if (!binding && !chip->z.infx_valid)
			binding = ZXR_CAPTURE_TAG << 4;
		if (binding != (ZXR_CAPTURE_TAG << 4)) {
			zxr_route_valid(chip, false);
			err = -EIO;
			goto out;
		}
		err = zxr_apply_infx(chip, &requested, binding);
		if (err)
			goto out;
		/* InFX reroutes the mic: keep the hardware monitor in step. */
		zxr_monitor_sync(chip);
	}
	chip->z.infx_requested = requested;
	err = changed;
out:
	if (err < 0 && READ_ONCE(chip->cap_format) && !chip->z.infx_valid)
		zxr_capture_xrun(chip);
	mutex_unlock(&chip->z.mutex);
	return err;
}

#define ZXR_INFX_CTL(_name, _id) {		\
	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,	\
	.name = (_name),			\
	.private_value = (_id),			\
	.info = zxr_infx_info,			\
	.get = zxr_infx_get,			\
	.put = zxr_infx_put,			\
}

/* Mic EQ gains are tenths of a dB, so show the decoder the same scale. */
static const DECLARE_TLV_DB_SCALE(zxr_miceq_tlv, ZXR_MICEQ_GAIN_MIN * 10,
				  10, 0);

#define ZXR_INFX_DB_CTL(_name, _id) {		\
	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,	\
	.name = (_name),			\
	.access = SNDRV_CTL_ELEM_ACCESS_READWRITE | \
		  SNDRV_CTL_ELEM_ACCESS_TLV_READ, \
	.tlv.p = zxr_miceq_tlv,			\
	.private_value = (_id),			\
	.info = zxr_infx_info,			\
	.get = zxr_infx_get,			\
	.put = zxr_infx_put,			\
}

static const struct snd_kcontrol_new zxr_infx_controls[] = {
	ZXR_INFX_CTL("Enable InFX Capture Switch", ZXR_INFX_MASTER),
	ZXR_INFX_CTL("Noise Reduction Capture Switch", ZXR_INFX_NR),
	ZXR_INFX_CTL("Noise Reduction Capture Volume", ZXR_INFX_NR_LEVEL),
	ZXR_INFX_CTL("Acoustic Echo Cancellation Capture Switch", ZXR_INFX_AEC),
	ZXR_INFX_CTL("Mic Smart Volume Capture Switch", ZXR_INFX_SVM),
	ZXR_INFX_CTL("Mic Smart Volume Capture Volume", ZXR_INFX_SVM_LEVEL),
	ZXR_INFX_CTL("Voice Focus Capture Switch", ZXR_INFX_FOCUS),
	ZXR_INFX_CTL("Voice Focus Capture Volume", ZXR_INFX_FOCUS_WIDTH),
	ZXR_INFX_CTL("Voice Morphing Capture Switch", ZXR_INFX_MORPH),
	/* A distinct mixer name keeps alsamixer from merging it with the switch. */
	ZXR_INFX_CTL("Voice Morphing Preset Capture Enum", ZXR_INFX_MORPH_PRESET),
	/*
	 * Mic EQ, from the recovered Windows command map: enable 0x95/0x13,
	 * band gains 0x95/0x14..0x1b. The centre frequency and width groups
	 * (0x95/0x1c..0x2b) are only deduced and undocumented in range, so
	 * they are deliberately not exposed; the firmware/Windows boot
	 * defaults stay in place.
	 */
	ZXR_INFX_CTL("Mic EQ Capture Switch", ZXR_INFX_MICEQ),
	ZXR_INFX_DB_CTL("Mic EQ Band 0 Capture Volume", ZXR_INFX_MICEQ_BAND0),
	ZXR_INFX_DB_CTL("Mic EQ Band 1 Capture Volume", ZXR_INFX_MICEQ_BAND1),
	ZXR_INFX_DB_CTL("Mic EQ Band 2 Capture Volume", ZXR_INFX_MICEQ_BAND2),
	ZXR_INFX_DB_CTL("Mic EQ Band 3 Capture Volume", ZXR_INFX_MICEQ_BAND3),
	ZXR_INFX_DB_CTL("Mic EQ Band 4 Capture Volume", ZXR_INFX_MICEQ_BAND4),
	ZXR_INFX_DB_CTL("Mic EQ Band 5 Capture Volume", ZXR_INFX_MICEQ_BAND5),
	ZXR_INFX_DB_CTL("Mic EQ Band 6 Capture Volume", ZXR_INFX_MICEQ_BAND6),
	ZXR_INFX_DB_CTL("Mic EQ Band 7 Capture Volume", ZXR_INFX_MICEQ_BAND7),
};

#undef ZXR_INFX_DB_CTL
#undef ZXR_INFX_CTL


/*
 * OutFX: ZxR stereo headphone/speaker effects. The implementation is
 * family code; the ZxR control defaults/profile live in
 * cards/z/zxr/zxr_fx.c. A card without an outfx profile exposes no
 * controls and applies no requests (Z/Zx/Z SE until measured).
 */

enum zxr_outfx_type {
	ZXR_FX_SWITCH, ZXR_FX_PERCENT, ZXR_FX_MODE, ZXR_FX_XOVER,
	ZXR_FX_DB, ZXR_FX_PRESET, ZXR_FX_SPKCFG, ZXR_FX_SPKLVL,
	ZXR_FX_SPKDIST, ZXR_FX_REDIR_XOVER,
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

/*
 * Speaker tuning lives in the same DSP module (0x96) as the effects, but
 * these requests are not part of the effect-parameter table below: they
 * are only sent on the speakers output, with the DSP muted.
 *
 * The request map is upstream patch_ca0132's ZxR map (QUIRK_ZXR): levels
 * 0x21..0x26 in dB as an IEEE-754 float, delays 0x31..0x36 in seconds, bass
 * redirection 0x15, its crossover 0x16, and the full-range pairs
 * 0x1a..0x1c. The dB convention is the CA0132 one
 * (float_vol_db_lookup: -90..+9 dB are sent as float dB); do not convert
 * the level to a linear gain. Upstream's ZxR default is 220 us on
 * center/LFE and rear (zxr_default_delay_values), so a distance of 0 cm is
 * sent as that base delay for those four, not as no delay.
 */
#define ZXR_SPK_CHANNELS	6
/* Windows always writes eight channel slots on the wire (side pair = 0). */
#define ZXR_SPK_WIRE_CHANNELS	8
#define ZXR_SOUND_CM_S		34029	/* cm/s */
#define ZXR_SPK_DELAY_US	220	/* ZxR firmware default, center/LFE/rear */
#define ZXR_SPK_LVL_MIN		(-12)	/* dB */
#define ZXR_SPK_LVL_MAX		12
#define ZXR_SPK_DIST_MAX	500	/* cm */
#define ZXR_SPK_XOVER_MIN	10	/* Hz, upstream float_xbass_xover_lookup */
#define ZXR_SPK_XOVER_MAX	1000
#define ZXR_SPK_XOVER_STEP	10
#define ZXR_SPK_XOVER_DEF	80	/* Windows Gaming/Bass profile and cold boot */
#define ZXR_SPK_LEVEL_FIRST	(ZXR_SCOUT + 1)
#define ZXR_SPK_DIST_FIRST	(ZXR_SPK_LEVEL_FIRST + ZXR_SPK_CHANNELS)
#define ZXR_SPK_REDIRECT	(ZXR_SPK_DIST_FIRST + ZXR_SPK_CHANNELS)
#define ZXR_SPK_XOVER		(ZXR_SPK_REDIRECT + 1)
#define ZXR_SPK_FULL_FRONT	(ZXR_SPK_XOVER + 1)
#define ZXR_SPK_FULL_REAR	(ZXR_SPK_FULL_FRONT + 1)
#define ZXR_SPK_SUB_BOOST	(ZXR_SPK_FULL_REAR + 1)
#define ZXR_SPK_EQ		(ZXR_SPK_SUB_BOOST + 1)
/*
 * Per-speaker polarity invert. The six requests sit between the level block
 * (0x21..0x26) and the delay block (0x31..0x36) in the Windows playback
 * table, in the FL, FR, FC, LFE, RL, RR order. That order is independently
 * confirmed by the SpeakerCalibrator parameter IDs (inverts 9..14) and by the
 * panel's own parameter names ("SpeakerCal FL Invert" ...). The command
 * positions are [E]; the payload, 0.0 normal / 1.0 inverted, is [D] and still
 * needs one Windows SCP trace, so the evidence-backed default is normal (0).
 */
#define ZXR_SPK_POLARITY_FIRST	(ZXR_SPK_EQ + 1)
#define ZXR_OUTFX_CONTROLS	(ZXR_SPK_POLARITY_FIRST + ZXR_SPK_CHANNELS)

struct zxr_speaker_state {
	s16 level[ZXR_SPK_CHANNELS];	/* dB, -12..+12 */
	s16 distance[ZXR_SPK_CHANNELS];	/* cm above the firmware base delay */
	s16 polarity[ZXR_SPK_CHANNELS];	/* 0 normal, 1 inverted */
	s16 xover;			/* bass-redirect crossover, Hz */
	s16 bass_redirect;
	s16 sub_boost;			/* Bass Management "Subwoofer Gain" */
	s16 full_range[2];		/* front, rear: 1 = full range */
};

struct zxr_outfx_state {
	struct zxr_speaker_state spk;
	s16 value[ZXR_SBX_MASTER + 1];
	s16 speaker_eq;			/* 0 = bypass, 1 = use the firmware EQ */
	bool dirty;
};

struct zxr_outfx {
	struct zxr_outfx_state settings;
	struct snd_kcontrol *bands[ZXR_EQ_VALUES];
	struct snd_kcontrol *preset;
	struct snd_kcontrol *controls[ZXR_OUTFX_CONTROLS];
	bool scout;
	/* Scout Mode's saved Smart Volume and EQ state for the off transition. */
	bool saved_sv_on;
	s16 saved_sv_level;
	s16 saved_sv_mode;
	bool saved_eq_on;
	s16 saved_eq[ZXR_EQ_VALUES];
	/* Per-output X-Bass (0x96/17,18,19): Windows keeps separate sets. */
	s16 xbass_spk[3];
	s16 xbass_hp[3];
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
	/* Speaker tuning (speakers output only; see zxr_speaker_tuning). */
	[ZXR_SPK_LEVEL_FIRST + 0] = { "Speaker Level Front L Volume", ZXR_FX_SPKLVL },
	[ZXR_SPK_LEVEL_FIRST + 1] = { "Speaker Level Front R Volume", ZXR_FX_SPKLVL },
	[ZXR_SPK_LEVEL_FIRST + 2] = { "Speaker Level Center Volume", ZXR_FX_SPKLVL },
	[ZXR_SPK_LEVEL_FIRST + 3] = { "Speaker Level Sub Volume", ZXR_FX_SPKLVL },
	[ZXR_SPK_LEVEL_FIRST + 4] = { "Speaker Level Rear L Volume", ZXR_FX_SPKLVL },
	[ZXR_SPK_LEVEL_FIRST + 5] = { "Speaker Level Rear R Volume", ZXR_FX_SPKLVL },
	[ZXR_SPK_DIST_FIRST + 0] = { "Speaker Distance Front L", ZXR_FX_SPKDIST },
	[ZXR_SPK_DIST_FIRST + 1] = { "Speaker Distance Front R", ZXR_FX_SPKDIST },
	[ZXR_SPK_DIST_FIRST + 2] = { "Speaker Distance Center", ZXR_FX_SPKDIST },
	[ZXR_SPK_DIST_FIRST + 3] = { "Speaker Distance Sub", ZXR_FX_SPKDIST },
	[ZXR_SPK_DIST_FIRST + 4] = { "Speaker Distance Rear L", ZXR_FX_SPKDIST },
	[ZXR_SPK_DIST_FIRST + 5] = { "Speaker Distance Rear R", ZXR_FX_SPKDIST },
	[ZXR_SPK_REDIRECT] = { "Bass Redirect Switch", ZXR_FX_SWITCH },
	[ZXR_SPK_XOVER] = { "Bass Redirect Crossover", ZXR_FX_REDIR_XOVER },
	[ZXR_SPK_FULL_FRONT] = { "Full-Range Front Speakers", ZXR_FX_SWITCH },
	[ZXR_SPK_FULL_REAR] = { "Full-Range Rear Speakers", ZXR_FX_SWITCH },
	/*
	 * Windows' Bass Management "Subwoofer Gain" is a checkbox and the
	 * driver's eParamBassManagement_SubwooferBoost is sent as
	 * 0x96/0x1e = 0 or 1.0. It belongs to
	 * the speaker block and only reaches the DSP with bass redirection
	 * on in a layout that has an LFE channel.
	 */
	[ZXR_SPK_SUB_BOOST] = { "Bass Redirect Sub Boost Switch", ZXR_FX_SWITCH },
	/*
	 * The ZxR boot leaves 0x96/0x1f = 0 (Speaker EQ bypass). Windows has
	 * a "Fine-tuned for" type selector (Headphones/Built-in/External),
	 * but its curves are not in the extracted Windows data: the embedded
	 * SoundCorePresets XML has only GraphicEQ, MicEQ, VoiceFX and
	 * MicReverb, and SoundCoreFeatDefSettings only carries endpoint
	 * volume/mute defaults. This switch only exposes the proven bypass
	 * bit; there is deliberately no curve/preset selector yet.
	 */
	[ZXR_SPK_EQ] = { "Speaker EQ Switch", ZXR_FX_SWITCH },
	/*
	 * Per-speaker polarity invert, 0x96/0x29..0x2e. The payload is the
	 * Windows SpeakerCalibrator 0/1 flag, not the sign of the level.
	 */
	[ZXR_SPK_POLARITY_FIRST + 0] = {
		"Speaker Polarity Invert Front L Switch", ZXR_FX_SWITCH },
	[ZXR_SPK_POLARITY_FIRST + 1] = {
		"Speaker Polarity Invert Front R Switch", ZXR_FX_SWITCH },
	[ZXR_SPK_POLARITY_FIRST + 2] = {
		"Speaker Polarity Invert Center Switch", ZXR_FX_SWITCH },
	[ZXR_SPK_POLARITY_FIRST + 3] = {
		"Speaker Polarity Invert Sub Switch", ZXR_FX_SWITCH },
	[ZXR_SPK_POLARITY_FIRST + 4] = {
		"Speaker Polarity Invert Rear L Switch", ZXR_FX_SWITCH },
	[ZXR_SPK_POLARITY_FIRST + 5] = {
		"Speaker Polarity Invert Rear R Switch", ZXR_FX_SWITCH },
};

/* Scout Mode's curve, in tenths of a dB. */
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
static const DECLARE_TLV_DB_SCALE(zxr_spk_tlv, ZXR_SPK_LVL_MIN * 100, 100, 0);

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
	s16 min, max, step;
} zxr_outfx_ranges[] = {
	[ZXR_FX_SWITCH]  = { 0, 1 },
	[ZXR_FX_PERCENT] = { 0, 100 },
	[ZXR_FX_MODE]    = { 0, ARRAY_SIZE(zxr_sv_modes) - 1 },
	[ZXR_FX_XOVER]   = { 1, 100 },
	[ZXR_FX_DB]      = { -120, 120 },
	[ZXR_FX_PRESET]  = { 0, ARRAY_SIZE(zxr_eq_curves) },
	[ZXR_FX_SPKCFG]  = { 0, ZXR_SPK_COUNT - 1 },
	[ZXR_FX_SPKLVL]  = { ZXR_SPK_LVL_MIN, ZXR_SPK_LVL_MAX, 1 },
	[ZXR_FX_SPKDIST] = { 0, ZXR_SPK_DIST_MAX, 1 },
	[ZXR_FX_REDIR_XOVER] = { ZXR_SPK_XOVER_MIN, ZXR_SPK_XOVER_MAX,
				 ZXR_SPK_XOVER_STEP },
};

static int zxr_outfx_init(struct creative_chip *chip)
{
	const struct z_fx_profile *p = z_fx_profile(chip);
	struct zxr_outfx *fx;
	unsigned int i;

	if (!z_fx_outfx_available(chip)) {
		chip->z.outfx = NULL;
		return 0;
	}

	fx = devm_kzalloc(chip->dev, sizeof(*fx), GFP_KERNEL);
	if (!fx)
		return -ENOMEM;
	for (i = 0; i < ARRAY_SIZE(fx->settings.value); i++) {
		s16 initial = zxr_outfx_params[i].initial;

		if (p->outfx_defaults && i < p->outfx_default_count)
			initial = p->outfx_defaults[i];
		fx->settings.value[i] = initial;
	}
	/* Windows declares only the LFE full-range (PKEY_AudioEngine_
	 * FullRangeSpeaker=0x8), so front and rear start small and their bass
	 * is redirected. Keep both controls as user overrides. Bass redirect
	 * off, 0 dB levels, 0 cm above the firmware delay.
	 */
	fx->settings.spk.xover = p->outfx_xover;
	fx->settings.spk.full_range[0] = 0;
	fx->settings.spk.full_range[1] = 0;
	chip->z.speaker_cfg = p->outfx_spk_cfg < ZXR_SPK_COUNT ?
			      p->outfx_spk_cfg : ZXR_SPK_2_0;
	/* Windows defaults: speakers 80 Hz/off/0.1, headphones 80 Hz/on/0.5. */
	memcpy(fx->xbass_spk, p->outfx_xbass_spk, sizeof(fx->xbass_spk));
	memcpy(fx->xbass_hp, p->outfx_xbass_hp, sizeof(fx->xbass_hp));
	memcpy(&fx->settings.value[0x17],
	       chip->z.output == ZXR_HEADPHONES ? fx->xbass_hp : fx->xbass_spk,
	       sizeof(fx->xbass_hp));
	chip->z.outfx = fx;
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

/*
 * Per-output X-Bass: Windows keeps a separate set for speakers
 * (80 Hz/off/0.1) and headphones (80 Hz/on/0.5) in 0x96/17,18,19.  The
 * ALSA controls always read/write the current output's values; the output
 * transition swaps the stored set.
 */
static void zxr_outfx_xbass_swap(struct creative_chip *chip, enum zxr_output from,
			  enum zxr_output to)
{
	struct zxr_outfx *out;
	struct zxr_outfx_state *fx;

	if (!chip->z.outfx || from == to)
		return;
	out = chip->z.outfx;
	fx = &out->settings;
	if (from == ZXR_HEADPHONES && to != ZXR_HEADPHONES) {
		memcpy(out->xbass_hp, &fx->value[0x17], sizeof(out->xbass_hp));
		memcpy(&fx->value[0x17], out->xbass_spk, sizeof(out->xbass_spk));
	} else if (from != ZXR_HEADPHONES && to == ZXR_HEADPHONES) {
		memcpy(out->xbass_spk, &fx->value[0x17], sizeof(out->xbass_spk));
		memcpy(&fx->value[0x17], out->xbass_hp, sizeof(out->xbass_hp));
	}
}

static int zxr_outfx_send_xbass(struct creative_chip *chip)
{
	const struct zxr_outfx_state *fx;
	int err;

	if (!chip->z.outfx)
		return 0;
	fx = &chip->z.outfx->settings;

	err = zxr_effect_scp(chip, 0x96, 0x17,
			     z_fx_f32((s32)fx->value[0x17] * 10, 1));
	err = err ?: zxr_effect_scp(chip, 0x96, 0x18,
				    z_fx_f32(fx->value[0x18], 1));
	return err ?: zxr_effect_scp(chip, 0x96, 0x19,
				     z_fx_f32(fx->value[0x19], 100));
}

/* Upstream ca0132_alt_select_out(): 2.0 with SBX off keeps the Windows
 * 8.0 "no DSP processing" value; every other layout sends its speaker
 * config value even with SBX off.
 */
static int zxr_speaker_config(struct creative_chip *chip, bool sbx)
{
	u8 cfg = chip->z.speaker_cfg;

	if (cfg >= ZXR_SPK_COUNT)
		cfg = ZXR_SPK_2_0;
	if (cfg == ZXR_SPK_2_0 && !sbx)
		return zxr_scp(chip, 0x80, 0x04, z_fx_f32(8, 1));
	return zxr_scp(chip, 0x80, 0x04, z_fx_f32(zxr_spk_cfgs[cfg], 1));
}

/*
 * MASTERCONTROL 0x04 on the headphones: 0 is plain headphones, 1.0 lets
 * SBX drive the headphone virtualizer. Speakers keep their own 2.0/5.1
 * value above. Direct Stereo bypasses the DSP and never changes this.
 */
static int zxr_headphone_config(struct creative_chip *chip)
{
	const struct zxr_outfx_state *fx = &chip->z.outfx->settings;
	bool virt = fx->value[ZXR_SBX_MASTER];

	if (!chip->z.outfx)
		return -ENODEV;
	return zxr_scp(chip, 0x80, 0x04, z_fx_f32(virt ? 1 : 0, 1));
}

/* Bass redirection and the full-range pairs need an LFE channel. */
static bool zxr_spk_has_lfe(unsigned int cfg)
{
	return cfg == ZXR_SPK_2_1 || cfg == ZXR_SPK_4_1 || cfg == ZXR_SPK_5_1;
}

/*
 * Distance in cm to the DSP's delay in seconds. Upstream's ZxR default is
 * 220 us on center/LFE and rear (zxr_default_delay_values), so the front
 * pair is sent as is and the other four add that base.
 */
static u32 zxr_spk_delay_val(struct creative_chip *chip,
			     const struct zxr_speaker_state *spk, unsigned int i)
{
	const struct z_card_desc *d = z_card(chip);
	u32 base_us = 0;

	if (d && i < ARRAY_SIZE(d->calib_delay_us))
		base_us = d->calib_delay_us[i];
	else if (i >= 2)
		base_us = ZXR_SPK_DELAY_US;

	return z_fx_f32(spk->distance[i] * 10000 +
			ZXR_SOUND_CM_S * base_us / 100,
			ZXR_SOUND_CM_S * 10000U);
}

/*
 * Speaker tuning block, module 0x96. Must run with the DSP output muted
 * (0x96/0x3a = 1.0), as Windows and upstream do. Only the speakers output
 * calls it; headphones and Direct Stereo keep the values for later.
 *
 * Levels, polarity and delays go first, then bass redirection (only in a
 * layout with an LFE channel), then the full-range pairs. Upstream stores
 * zero for full-range and one for "redirect"; the center/LFE pair follows
 * the rear pair. The speaker config (0x80/0x04) is sent by the caller.
 *
 * 0x96/0x20 (the SpeakerCalibrator CenterEQ / front-centre Above/Below
 * position) is deliberately not sent: its command is proven, but the
 * Above/Below value encoding is not decoded and there is no trace, so the
 * driver exposes no guessed enum.
 *
 * The DSP refuses the crossover (0x16) at boot, so a refusal there is
 * logged but does not fail the whole speaker setup (the DSP treats 0x16
 * the same way). Every other request must succeed.
 */
static int zxr_speaker_tuning(struct creative_chip *chip,
			      const struct zxr_outfx_state *state)
{
	const struct zxr_speaker_state *spk = &state->spk;
	unsigned int cfg = chip->z.speaker_cfg;
	u32 full_front, full_rear;
	bool lfe;
	unsigned int i;
	int err, soft;

	if (!chip->z.outfx)
		return -ENODEV;
	if (cfg >= ZXR_SPK_COUNT)
		cfg = ZXR_SPK_2_0;
	lfe = zxr_spk_has_lfe(cfg);

	/*
	 * Windows writes a six-channel block on the speaker path (the side
	 * pair is only present in the headphone transition); see the factory
	 * reset and Speakers captures.
	 */
	for (i = 0; i < ZXR_SPK_CHANNELS; i++) {
		err = zxr_effect_scp(chip, 0x96, 0x21 + i,
				     z_fx_f32(spk->level[i], 1));
		if (err)
			return err;
	}
	for (i = 0; i < ZXR_SPK_CHANNELS; i++) {
		err = zxr_effect_scp(chip, 0x96, 0x29 + i,
				     z_fx_f32(spk->polarity[i], 1));
		if (err)
			return err;
	}
	for (i = 0; i < ZXR_SPK_CHANNELS; i++) {
		err = zxr_effect_scp(chip, 0x96, 0x31 + i,
				     zxr_spk_delay_val(chip, spk, i));
		if (err)
			return err;
	}

	err = zxr_effect_scp(chip, 0x96, 0x15,
			     z_fx_f32(lfe && spk->bass_redirect, 1));
	if (err)
		return err;
	if (lfe) {
		/*
		 * Windows sends the crossover and subwoofer gain even when
		 * bass redirection is off (factory reset: 0x15=0, 0x16=80,
		 * 0x1e=0). Both are soft: the DSP may refuse them while it
		 * is still coming up.
		 */
		soft = zxr_effect_scp(chip, 0x96, 0x16,
				      z_fx_f32(spk->xover, 1));
		if (soft)
			dev_warn_ratelimited(chip->dev,
					     "%s: bass redirect crossover not accepted (%d)\n",
					     z_fx_tag(chip), soft);
		soft = zxr_effect_scp(chip, 0x96, 0x1e,
				      z_fx_f32(spk->sub_boost, 1));
		if (soft)
			dev_warn_ratelimited(chip->dev,
					     "%s: subwoofer boost not accepted (%d)\n",
					     z_fx_tag(chip), soft);
	}

	if (!lfe)
		return 0;
	full_front = spk->full_range[0] ? 0 : 0x3f800000;
	full_rear = spk->full_range[1] ? 0 : 0x3f800000;
	err = zxr_effect_scp(chip, 0x96, 0x1a, full_front);
	err = err ?: zxr_effect_scp(chip, 0x96, 0x1b, full_rear);
	err = err ?: zxr_effect_scp(chip, 0x96, 0x1c, full_rear);
	/* 0x96/0x1d = 1.0 in every Windows 5.1 block (centre/capability). */
	err = err ?: zxr_effect_scp(chip, 0x96, 0x1d, 0x3f800000);
	/* CenterEQ position: Windows' factory reset sends 0 here. */
	err = err ?: zxr_effect_scp(chip, 0x96, 0x20, 0);
	return err;
}

/*
 * The headphone path sends the same eight-channel block as Windows, but
 * interleaved per channel (level, polarity, delay) and with bass redirection
 * off. 0x80/0x04 is written by zxr_headphone_config() before this.
 */
static int zxr_headphone_tuning(struct creative_chip *chip)
{
	unsigned int ch;
	int err;

	for (ch = 0; ch < ZXR_SPK_WIRE_CHANNELS; ch++) {
		err = zxr_effect_scp(chip, 0x96, 0x21 + ch, 0);
		if (err)
			return err;
		err = zxr_effect_scp(chip, 0x96, 0x29 + ch, 0);
		if (err)
			return err;
		err = zxr_effect_scp(chip, 0x96, 0x31 + ch, 0);
		if (err)
			return err;
	}
	return zxr_effect_scp(chip, 0x96, 0x15, 0);
}

/* A live speaker-tuning change: mute, send the block, unmute. */
static int zxr_speaker_ctl_apply(struct creative_chip *chip)
{
	int err;

	lockdep_assert_held(&chip->z.mutex);
	err = zxr_speaker_mute(chip, true);
	err = err ?: zxr_speaker_tuning(chip, &chip->z.outfx->settings);
	return err ?: zxr_speaker_mute(chip, false);
}

/*
 * Scout Mode is the ZxR's software preset: Smart Volume on in Normal mode
 * plus its EQ curve. The Windows trace writes only 0x96/04=1 and 0x96/06=0,
 * leaving the Smart Volume level at the user's value; do the same. The
 * previous Smart Volume and EQ state is kept for the off transition;
 * nothing reaches the DSP while disabled.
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
	struct zxr_outfx *out = chip->z.outfx;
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
		err = zxr_effect_scp(chip, 0x96, i, z_fx_f32(on, 1));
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
	/*
	 * Speaker EQ bypass bit. Windows does not write 0x96/0x1f at boot
	 * (the DSP default is already bypass), only when the user changes
	 * the speaker-EQ switch. Skip the redundant initial zero.
	 */
	if ((old && old->speaker_eq != next->speaker_eq) ||
	    (!old && next->speaker_eq)) {
		err = zxr_effect_scp(chip, 0x96, 0x1f,
				     next->speaker_eq ? 0x3f800000 : 0);
		if (err)
			return err;
	}
	/* The speaker block is not an effect: send it on a restore or when a
	 * speaker setting itself changed, not on every EQ or volume step. */
	if (speakers && (!old || memcmp(&old->spk, &next->spk,
				       sizeof(next->spk)))) {
		err = zxr_speaker_tuning(chip, next);
		if (err)
			return err;
	}
	if (!speakers && !old) {
		err = zxr_headphone_tuning(chip);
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
		err = zxr_effect_scp(chip, 0x96, i, z_fx_f32(value, scale));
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
	struct zxr_outfx_state *fx;
	int err, bypass_err;

	lockdep_assert_held(&chip->z.mutex);
	if (!chip->z.outfx)
		return 0;
	fx = &chip->z.outfx->settings;
	err = zxr_outfx_apply(chip, fx, NULL, speakers);
	fx->dirty = !!err;
	if (err) {
		bypass_err = zxr_outfx_bypass(chip);
		if (speakers)
			bypass_err = bypass_err ?: zxr_speaker_config(chip, false);
		dev_warn_ratelimited(chip->dev,
					     "%s: output effects restore failed (%d), bypass result %d; retry a mixer setting\n",
				     z_fx_tag(chip), err, bypass_err);
		return bypass_err;
	}
	return 0;
}

/* Live Speaker Config change while the speakers output is selected. */
static int zxr_spk_cfg_apply(struct creative_chip *chip)
{
	int err;

	if (!chip->z.outfx)
		return 0;
	err = zxr_speaker_mute(chip, true);
	err = err ?: zxr_enable_speaker_pins(chip);
	err = err ?: zxr_speaker_config(chip,
			chip->z.outfx->settings.value[ZXR_SBX_MASTER]);
	err = err ?: zxr_speaker_tuning(chip, &chip->z.outfx->settings);
	return err ?: zxr_speaker_mute(chip, false);
}

/*
 * The ZxR's Speaker Config follows the stream: a 6-channel
 * stream moves a stereo layout to 5.1, and a 2-channel stream moves 5.1 back
 * to 2.1. 4.0/4.1 stay the user's choice. Headphones hold the value for the
 * next Speakers selection; Direct Stereo bypasses the DSP and is ignored.
 */
void creative_zxr_spk_follow(struct creative_chip *chip, unsigned int channels)
{
	struct zxr_outfx *out;
	struct snd_kcontrol *kc;
	unsigned int want;

	if (!chip->z.outfx)
		return;
	out = chip->z.outfx;
	u8 old;
	int err;

	mutex_lock(&chip->z.mutex);
	if (!chip->z.output_valid || chip->z.output == ZXR_DIRECT)
		goto out;
	want = chip->z.speaker_cfg;
	if (channels == 6 && chip->z.speaker_cfg <= ZXR_SPK_2_1)
		want = ZXR_SPK_5_1;
	else if (channels == 2 && chip->z.speaker_cfg == ZXR_SPK_5_1)
		want = ZXR_SPK_2_1;
	if (want == chip->z.speaker_cfg)
		goto out;
	old = chip->z.speaker_cfg;
	chip->z.speaker_cfg = want;
	if (chip->z.output == ZXR_SPEAKERS) {
		err = zxr_spk_cfg_apply(chip);
		if (err) {
			chip->z.speaker_cfg = old;
			dev_warn_ratelimited(chip->dev,
					     "%s: Speaker Config follow failed (%d)\n",
					     z_fx_tag(chip), err);
			goto out;
		}
	}
	dev_info(chip->dev, "%s: Speaker Config %s (follows the %u-channel stream)\n",
		 z_fx_tag(chip), zxr_spk_names[want], channels);
	kc = out->controls[ZXR_SPEAKER_CFG];
	if (kc)
		snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE, &kc->id);
out:
	mutex_unlock(&chip->z.mutex);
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
	ui->value.integer.step = zxr_outfx_ranges[type].step ?
				 zxr_outfx_ranges[type].step : 1;
	return 0;
}

static int zxr_outfx_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	struct zxr_outfx_state *fx = &chip->z.outfx->settings;
	unsigned int id = kc->private_value;

	mutex_lock(&chip->z.mutex);
	if (id == ZXR_EQ_PRESET)
		val->value.enumerated.item[0] = zxr_eq_preset(fx);
	else if (id == ZXR_SPEAKER_CFG)
		val->value.enumerated.item[0] = chip->z.speaker_cfg;
	else if (id == ZXR_SCOUT)
		val->value.integer.value[0] = chip->z.outfx->scout;
	else if (id >= ZXR_SPK_LEVEL_FIRST &&
		 id < ZXR_SPK_LEVEL_FIRST + ZXR_SPK_CHANNELS)
		val->value.integer.value[0] =
			fx->spk.level[id - ZXR_SPK_LEVEL_FIRST];
	else if (id >= ZXR_SPK_DIST_FIRST &&
		 id < ZXR_SPK_DIST_FIRST + ZXR_SPK_CHANNELS)
		val->value.integer.value[0] =
			fx->spk.distance[id - ZXR_SPK_DIST_FIRST];
	else if (id == ZXR_SPK_REDIRECT)
		val->value.integer.value[0] = fx->spk.bass_redirect;
	else if (id == ZXR_SPK_XOVER)
		val->value.integer.value[0] = fx->spk.xover;
	else if (id == ZXR_SPK_FULL_FRONT)
		val->value.integer.value[0] = fx->spk.full_range[0];
	else if (id == ZXR_SPK_FULL_REAR)
		val->value.integer.value[0] = fx->spk.full_range[1];
	else if (id == ZXR_SPK_SUB_BOOST)
		val->value.integer.value[0] = fx->spk.sub_boost;
	else if (id >= ZXR_SPK_POLARITY_FIRST &&
		 id < ZXR_SPK_POLARITY_FIRST + ZXR_SPK_CHANNELS)
		val->value.integer.value[0] =
			fx->spk.polarity[id - ZXR_SPK_POLARITY_FIRST];
	else if (id == ZXR_SPK_EQ)
		val->value.integer.value[0] = fx->speaker_eq;
	else if (zxr_outfx_params[id].type == ZXR_FX_MODE)
		val->value.enumerated.item[0] = fx->value[id];
	else
		val->value.integer.value[0] = fx->value[id];
	mutex_unlock(&chip->z.mutex);
	return 0;
}

/*
 * Speaker-tuning controls: stored on every output, sent only on speakers.
 * Direct Stereo bypasses the DSP, and headphones use their own block; both
 * keep the new value for the next Speakers selection.
 */
static bool zxr_is_speaker_control(unsigned int id)
{
	return (id >= ZXR_SPK_LEVEL_FIRST && id <= ZXR_SPK_SUB_BOOST) ||
	       (id >= ZXR_SPK_POLARITY_FIRST && id < ZXR_OUTFX_CONTROLS);
}

static int zxr_speaker_put_locked(struct creative_chip *chip, unsigned int id,
				  long value, const struct zxr_outfx_state *old)
{
	struct zxr_outfx_state *fx = &chip->z.outfx->settings;
	bool speakers = chip->z.output == ZXR_SPEAKERS;
	int err, recovery;

	if (id >= ZXR_SPK_LEVEL_FIRST &&
	    id < ZXR_SPK_LEVEL_FIRST + ZXR_SPK_CHANNELS)
		fx->spk.level[id - ZXR_SPK_LEVEL_FIRST] = value;
	else if (id >= ZXR_SPK_DIST_FIRST &&
		 id < ZXR_SPK_DIST_FIRST + ZXR_SPK_CHANNELS)
		fx->spk.distance[id - ZXR_SPK_DIST_FIRST] = value;
	else if (id >= ZXR_SPK_POLARITY_FIRST &&
		 id < ZXR_SPK_POLARITY_FIRST + ZXR_SPK_CHANNELS)
		fx->spk.polarity[id - ZXR_SPK_POLARITY_FIRST] = !!value;
	else if (id == ZXR_SPK_REDIRECT)
		fx->spk.bass_redirect = !!value;
	else if (id == ZXR_SPK_XOVER)
		fx->spk.xover = rounddown(value, ZXR_SPK_XOVER_STEP);
	else if (id == ZXR_SPK_FULL_FRONT)
		fx->spk.full_range[0] = !!value;
	else if (id == ZXR_SPK_FULL_REAR)
		fx->spk.full_range[1] = !!value;
	else if (id == ZXR_SPK_SUB_BOOST)
		fx->spk.sub_boost = !!value;
	if (!memcmp(&fx->spk, &old->spk, sizeof(fx->spk)))
		return 0;
	if (!speakers || chip->z.output == ZXR_DIRECT)
		return 1;

	err = zxr_speaker_ctl_apply(chip);
	if (!err) {
		fx->dirty = false;
		return 1;
	}

	*fx = *old;
	recovery = zxr_speaker_mute(chip, true);
	recovery = recovery ?: zxr_speaker_tuning(chip, fx);
	recovery = recovery ?: zxr_speaker_mute(chip, false);
	if (recovery) {
		int stop_err, pin_err;

		fx->dirty = true;
		zxr_output_valid(chip, false);
		stop_err = creative_zxr_stop_playback(chip, false);
		pin_err = zxr_set_output_pin(chip, ZXR_FRONT_PIN, 0);
		dev_warn_ratelimited(chip->dev,
				     "%s: speaker tuning recovery failed (%d), DMA stop %d, pin mute %d; reselect output\n",
				     z_fx_tag(chip), recovery, stop_err, pin_err);
	}
	return err;
}

static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	struct zxr_outfx *out = chip->z.outfx;
	struct zxr_outfx_state *fx = &out->settings, old;
	unsigned int i, id = kc->private_value;
	enum zxr_outfx_type type = zxr_outfx_params[id].type;
	long value = type == ZXR_FX_MODE || type == ZXR_FX_PRESET ||
		     type == ZXR_FX_SPKCFG ?
		     (long)val->value.enumerated.item[0] : val->value.integer.value[0];
	bool layout_change, speakers, scout_change, old_scout;
	u8 old_cfg;
	int err;

	if (!chip->z.outfx)
		return -ENODEV;
	if (value < zxr_outfx_ranges[type].min || value > zxr_outfx_ranges[type].max)
		return -EINVAL;

	mutex_lock(&chip->z.mutex);
	err = zxr_mixer_ready(chip);
	if (err)
		goto out;
	if (!chip->z.output_valid) {
		err = -EIO;
		goto out;
	}
	old = *fx;
	if (zxr_is_speaker_control(id)) {
		err = zxr_speaker_put_locked(chip, id, value, &old);
		goto out;
	}
	old_scout = out->scout;
	scout_change = id == ZXR_SCOUT;
	if (id == ZXR_SPEAKER_CFG) {
		if (value == chip->z.speaker_cfg && !old.dirty)
			goto out;
		old_cfg = chip->z.speaker_cfg;
		chip->z.speaker_cfg = value;
		/* Headphones and Direct hold the value for the next Speakers
		 * selection; only a live speakers route needs new pin/DSP work.
		 */
		if (chip->z.output != ZXR_SPEAKERS)
			goto notify;
		err = zxr_spk_cfg_apply(chip);
		if (!err) {
			err = 1;
			goto notify;
		}
		chip->z.speaker_cfg = old_cfg;
		{
			int recovery = zxr_speaker_mute(chip, true);

			recovery = recovery ?: zxr_enable_speaker_pins(chip);
			recovery = recovery ?: zxr_speaker_config(chip,
					old.value[ZXR_SBX_MASTER]);
			recovery = recovery ?: zxr_speaker_tuning(chip, &old);
			recovery = recovery ?: zxr_speaker_mute(chip, false);
			if (recovery) {
				int stop_err, pin_err;

				fx->dirty = true;
				zxr_output_valid(chip, false);
				stop_err = creative_zxr_stop_playback(chip, false);
				pin_err = zxr_set_output_pin(chip, ZXR_FRONT_PIN, 0);
				dev_warn_ratelimited(chip->dev,
						     "%s: speaker config recovery failed (%d), DMA stop %d, pin mute %d; reselect output\n",
						     z_fx_tag(chip), recovery, stop_err, pin_err);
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
	} else if (id == ZXR_SPK_EQ) {
		fx->speaker_eq = !!value;
	} else {
		fx->value[id] = value;
	}
	if ((!old.dirty || chip->z.output == ZXR_DIRECT) &&
	    !memcmp(fx->value, old.value, sizeof(fx->value)) &&
	    !memcmp(&fx->spk, &old.spk, sizeof(fx->spk)) &&
	    fx->speaker_eq == old.speaker_eq) {
		/* Scout can change only its own switch if the saved values
		 * already match the preset; the DSP needs nothing then. */
		if (scout_change)
			goto notify;
		goto out;
	}
	/* Direct bypasses the DSP. Retain the requested settings for later. */
	if (chip->z.output == ZXR_DIRECT)
		goto notify;
	speakers = chip->z.output == ZXR_SPEAKERS;
	layout_change = speakers && (old.dirty ||
			old.value[ZXR_SBX_MASTER] != fx->value[ZXR_SBX_MASTER] ||
			old.speaker_eq != fx->speaker_eq);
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
					     "%s: effects recovery failed (%d), DMA stop %d, pin mute %d; reselect output\n",
					     z_fx_tag(chip), recovery, stop_err, pin_err);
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
	mutex_unlock(&chip->z.mutex);
	return err;
}

static int zxr_add_outfx_one(struct creative_chip *chip, unsigned int i)
{
	const struct zxr_outfx_param *p = &zxr_outfx_params[i];
	struct snd_kcontrol *kc;
	struct snd_kcontrol_new kn = {
		.iface = SNDRV_CTL_ELEM_IFACE_MIXER, .name = p->name,
		.access = SNDRV_CTL_ELEM_ACCESS_READWRITE,
		.info = zxr_outfx_info, .get = zxr_outfx_get,
		.put = zxr_outfx_put, .private_value = i,
	};
	int err;

	if (!p->name)
		return 0;
	if (p->type == ZXR_FX_DB) {
		kn.access |= SNDRV_CTL_ELEM_ACCESS_TLV_READ;
		kn.tlv.p = zxr_eq_tlv;
	} else if (p->type == ZXR_FX_SPKLVL) {
		kn.access |= SNDRV_CTL_ELEM_ACCESS_TLV_READ;
		kn.tlv.p = zxr_spk_tlv;
	}
	kc = snd_ctl_new1(&kn, chip);
	err = snd_ctl_add(chip->card, kc);
	if (err)
		return err;
	chip->z.outfx->controls[i] = kc;
	if (p->type == ZXR_FX_DB)
		chip->z.outfx->bands[i - ZXR_EQ_FIRST] = kc;
	else if (i == ZXR_EQ_PRESET)
		chip->z.outfx->preset = kc;
	return 0;
}

static int zxr_add_outfx_controls(struct creative_chip *chip)
{
	unsigned int i;
	int err;

	if (!z_fx_outfx_available(chip))
		return 0;
	for (i = 0; i < ZXR_SPK_LEVEL_FIRST; i++) {
		err = zxr_add_outfx_one(chip, i);
		if (err)
			return err;
	}
	return 0;
}

/*
 * Speaker tuning is registered after Output Select and Mic Monitor, so the
 * mixer numbers of the existing controls do not move.
 */
static int zxr_add_speaker_controls(struct creative_chip *chip)
{
	unsigned int i;
	int err;

	if (!z_fx_outfx_available(chip))
		return 0;
	for (i = ZXR_SPK_LEVEL_FIRST; i < ZXR_OUTFX_CONTROLS; i++) {
		err = zxr_add_outfx_one(chip, i);
		if (err)
			return err;
	}
	return 0;
}
