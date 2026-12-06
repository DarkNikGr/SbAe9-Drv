// SPDX-License-Identifier: GPL-2.0-or-later
// ZxR-only data: pin defaults, optical/sequence hardware, PCM/FX profiles,
// OutFX defaults and the mixer metadata that is specific to this card.
//
// Included by cards/z/z_family.c before z_cards.c and zxr_core.c. The
// family table keeps only pointers to these objects; no family implementation
// lives here.

#include <linux/kernel.h>
#include <sound/pcm.h>
#include "creative.h"
#include "zxr.h"

/* ZxR codec-1 pin defaults (INF20:733-750). */
static const struct z_pincfg zxr_pincfgs[] = {
	{ 0x0b, 0x01047110 },	/* RCA front L/R */
	{ 0x0c, 0x414510f0 },	/* disabled (no physical) */
	{ 0x0d, 0x014510f0 },	/* enabled, no connector identified */
	{ 0x0e, 0x41c520f0 },	/* disabled; DBpro codec 2 has optical in */
	{ 0x0f, 0x0122711f },	/* 6.3 mm rear HP */
	{ 0x10, 0x01017111 },	/* 3.5 mm ACM HP / Center-LFE */
	{ 0x11, 0x01017114 },	/* 3.5 mm Rear L/R */
	{ 0x12, 0x01a271f0 },	/* 6.3 mm Mic In */
	{ 0x13, 0x908700f0 },	/* What U Hear */
};

/* ZxR codec 2 (DBpro): 0x0c out, 0x0e in. */
static const struct z_optical zxr_optical = { 2, 0x0c, 0, 0x0e };

/* Card PCM/optical hooks, defined with the other ZxR PCM code. */
static bool zxr_optical_available(struct creative_chip *chip);
static int zxr_optical_setup(struct creative_chip *chip);
static void zxr_optical_error_locked(struct creative_chip *chip, int err);
static unsigned int zxr_xcap_idx_for_device(const struct creative_chip *chip,
					    unsigned int device);


/* ZxR family sequence hardware profile (C6b2). */
static const struct z_seq_hw zxr_seq_hw = {
	.main_cad = 1, .dbpro_cad = 2,
	.pins = {
		[Z_SEQ_FRONT_PIN] = 0x0b,
		[Z_SEQ_REAR_HP_PIN] = 0x0f,
		[Z_SEQ_ACM_HP_PIN] = 0x10,
		[Z_SEQ_CENTER_LFE_PIN] = 0x10,
		[Z_SEQ_REAR_SURR_PIN] = 0x11,
		[Z_SEQ_MIC_PIN] = 0x12,
		[Z_SEQ_ADC] = 0x07,
		[Z_SEQ_WUH_PIN] = 0x13,
		[Z_SEQ_WUH_ADC] = 0x0a,
		[Z_SEQ_DAC] = 0x02,
		[Z_SEQ_DIRECT_DAC] = 0x06,
	},
	.streams = {
		[Z_SEQ_PLAYBACK_STREAM] = 0x14,
		[Z_SEQ_DIRECT_REF_STREAM] = 0x07,
		[Z_SEQ_DSP_PLAYBACK_STREAM] = 0x0c,
		[Z_SEQ_PLAYBACK_CP] = 0x48,
		[Z_SEQ_RCA_SRC_CP] = 0x91,
		[Z_SEQ_WUH_CONN] = 0x0a,
	},
	.rca_src_ctl = 0x18a020,
	.src_clock_96 = 0x43, .src_clock_192 = 0x83,
	.pmr1_pdsns = 1,
};


static const struct z_infx_state zxr_infx_defaults = {
	.value = {
		[Z_INFX_NR] = 1,
		[Z_INFX_AEC] = 1,
		[Z_INFX_NR_LEVEL] = 50,
		[Z_INFX_SVM_LEVEL] = 74,
		[Z_INFX_FOCUS_WIDTH] = 30,
	},
};

/* ZxR OutFX defaults for 0x96 values 0x00..0x1a; zero means unset/default.
 * The per-output X-Bass and speaker layout live in the profile fields below.
 */
static const s16 zxr_outfx_defaults[0x1b] = {
	[0x00] = 1, [0x01] = 67, [0x03] = 50,
	[0x04] = 1, [0x05] = 74, [0x07] = 1, [0x08] = 65,
	[0x17] = 8, [0x18] = 1, [0x19] = 10,
};

const struct z_fx_profile zxr_fx_profile = {
	.infx_defaults = &zxr_infx_defaults,
	.infx = true,
	.mic_eq = true,
	.outfx = true,
	.outfx_defaults = zxr_outfx_defaults,
	.outfx_default_count = ARRAY_SIZE(zxr_outfx_defaults),
	.outfx_spk_cfg = Z_SPK_2_0,
	.outfx_xover = 80,
	.outfx_xbass_spk = { 8, 0, 10 },
	.outfx_xbass_hp = { 8, 1, 50 },
};

/* ZxR sequence hooks: the family descriptor row points here through
 * Z_CARD_ROW_ZXR (zxr.h). The implementations are the card functions
 * declared above; none of this is family code.
 */
static const struct z_seq_ops zxr_seq_ops = {
	.pmr1 = zxr_pmr1,
	.mute_pins = z_mute_pins,
	.setup_output = z_setup_output,
	.direct_route = zxr_direct_route,
	.direct_clock = zxr_direct_clock,
	.set_dsp_ref = z_set_dsp_playback_ref,
	.start_streams = zxr_start_dsp_streams,
	.gpio_command = z_gpio_command,
};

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
	.xcap_desc = z_xcap_desc,
	.xcap_idx_for_device = zxr_xcap_idx_for_device,
	.optical_available = zxr_optical_available,
	.optical_setup = zxr_optical_setup,
	.optical_error = zxr_optical_error_locked,
};

enum z_outfx_type {
	Z_FX_SWITCH, Z_FX_PERCENT, Z_FX_MODE, Z_FX_XOVER,
	Z_FX_DB, Z_FX_PRESET, Z_FX_SPKCFG, Z_FX_SPKLVL,
	Z_FX_SPKDIST, Z_FX_REDIR_XOVER,
};

struct z_outfx_param {
	const char *name;
	enum z_outfx_type type;
	u8 gate;	/* effect switch that enables this parameter */
	s16 initial;
};

/* Index by the OUTPUT_CONTROL (0x96) request observed on the ZxR.
 * The EQ switch is independent of the five switches grouped under SBX.
 */
#define Z_EQ_SWITCH 0x09
#define Z_EQ_FIRST 0x0a
/* Software controls above the last headphone effect request (0x19). */
#define Z_SBX_MASTER 0x1a
#define Z_EQ_PRESET (Z_SBX_MASTER + 1)
#define Z_SPEAKER_CFG (Z_EQ_PRESET + 1)
#define Z_SCOUT (Z_SPEAKER_CFG + 1)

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
#define Z_SPK_CHANNELS	6
/* Windows always writes eight channel slots on the wire (side pair = 0). */
#define Z_SPK_WIRE_CHANNELS	8
#define Z_SOUND_CM_S		34029	/* cm/s */
#define Z_SPK_DELAY_US	220	/* ZxR firmware default, center/LFE/rear */
#define Z_SPK_LVL_MIN		(-12)	/* dB */
#define Z_SPK_LVL_MAX		12
#define Z_SPK_DIST_MAX	500	/* cm */
#define Z_SPK_XOVER_MIN	10	/* Hz, upstream float_xbass_xover_lookup */
#define Z_SPK_XOVER_MAX	1000
#define Z_SPK_XOVER_STEP	10
#define Z_SPK_XOVER_DEF	80	/* Windows Gaming/Bass profile and cold boot */
#define Z_SPK_LEVEL_FIRST	(Z_SCOUT + 1)
#define Z_SPK_DIST_FIRST	(Z_SPK_LEVEL_FIRST + Z_SPK_CHANNELS)
#define Z_SPK_REDIRECT	(Z_SPK_DIST_FIRST + Z_SPK_CHANNELS)
#define Z_SPK_XOVER		(Z_SPK_REDIRECT + 1)
#define Z_SPK_FULL_FRONT	(Z_SPK_XOVER + 1)
#define Z_SPK_FULL_REAR	(Z_SPK_FULL_FRONT + 1)
#define Z_SPK_SUB_BOOST	(Z_SPK_FULL_REAR + 1)
#define Z_SPK_EQ		(Z_SPK_SUB_BOOST + 1)
/*
 * Per-speaker polarity invert. The six requests sit between the level block
 * (0x21..0x26) and the delay block (0x31..0x36) in the Windows playback
 * table, in the FL, FR, FC, LFE, RL, RR order. That order is independently
 * confirmed by the SpeakerCalibrator parameter IDs (inverts 9..14) and by the
 * panel's own parameter names ("SpeakerCal FL Invert" ...). The command
 * positions are [E]; the payload, 0.0 normal / 1.0 inverted, is [D] and still
 * needs one Windows SCP trace, so the evidence-backed default is normal (0).
 */
#define Z_SPK_POLARITY_FIRST	(Z_SPK_EQ + 1)
#define Z_OUTFX_CONTROLS	(Z_SPK_POLARITY_FIRST + Z_SPK_CHANNELS)

static const struct z_outfx_param zxr_outfx_params[] = {
	[0x00] = { "FX Surround Switch", Z_FX_SWITCH, 0, 1 },
	[0x01] = { "FX Surround Volume", Z_FX_PERCENT, 0x00, 67 },
	[0x02] = { "FX Dialog Plus Switch", Z_FX_SWITCH },
	[0x03] = { "FX Dialog Plus Volume", Z_FX_PERCENT, 0x02, 50 },
	[0x04] = { "FX Smart Volume Switch", Z_FX_SWITCH, 0, 1 },
	[0x05] = { "FX Smart Volume Volume", Z_FX_PERCENT, 0x04, 74 },
	[0x06] = { "FX Smart Volume Mode", Z_FX_MODE, 0x04 },
	[0x07] = { "FX Crystalizer Switch", Z_FX_SWITCH, 0, 1 },
	[0x08] = { "FX Crystalizer Volume", Z_FX_PERCENT, 0x07, 65 },
	[Z_EQ_SWITCH] = { "EQ Switch", Z_FX_SWITCH },
	[0x0a] = { "EQ Pre-gain Volume", Z_FX_DB, Z_EQ_SWITCH },
	[0x0b] = { "EQ 31Hz Volume", Z_FX_DB, Z_EQ_SWITCH },
	[0x0c] = { "EQ 62Hz Volume", Z_FX_DB, Z_EQ_SWITCH },
	[0x0d] = { "EQ 125Hz Volume", Z_FX_DB, Z_EQ_SWITCH },
	[0x0e] = { "EQ 250Hz Volume", Z_FX_DB, Z_EQ_SWITCH },
	[0x0f] = { "EQ 500Hz Volume", Z_FX_DB, Z_EQ_SWITCH },
	[0x10] = { "EQ 1kHz Volume", Z_FX_DB, Z_EQ_SWITCH },
	[0x11] = { "EQ 2kHz Volume", Z_FX_DB, Z_EQ_SWITCH },
	[0x12] = { "EQ 4kHz Volume", Z_FX_DB, Z_EQ_SWITCH },
	[0x13] = { "EQ 8kHz Volume", Z_FX_DB, Z_EQ_SWITCH },
	[0x14] = { "EQ 16kHz Volume", Z_FX_DB, Z_EQ_SWITCH },
	[0x17] = { "FX Bass Crossover (10 Hz)", Z_FX_XOVER, 0x18, 8 },
	[0x18] = { "FX Bass Switch", Z_FX_SWITCH, 0, 1 },
	[0x19] = { "FX Bass Volume", Z_FX_PERCENT, 0x18, 10 },
	[Z_SBX_MASTER] = { "SBX Switch", Z_FX_SWITCH },
	[Z_EQ_PRESET] = { "EQ Preset", Z_FX_PRESET },
	[Z_SPEAKER_CFG] = { "Speaker Config", Z_FX_SPKCFG },
	[Z_SCOUT] = { "Scout Mode", Z_FX_SWITCH },
	/* Speaker tuning (speakers output only; see zxr_speaker_tuning). */
	[Z_SPK_LEVEL_FIRST + 0] = { "Speaker Level Front L Volume", Z_FX_SPKLVL },
	[Z_SPK_LEVEL_FIRST + 1] = { "Speaker Level Front R Volume", Z_FX_SPKLVL },
	[Z_SPK_LEVEL_FIRST + 2] = { "Speaker Level Center Volume", Z_FX_SPKLVL },
	[Z_SPK_LEVEL_FIRST + 3] = { "Speaker Level Sub Volume", Z_FX_SPKLVL },
	[Z_SPK_LEVEL_FIRST + 4] = { "Speaker Level Rear L Volume", Z_FX_SPKLVL },
	[Z_SPK_LEVEL_FIRST + 5] = { "Speaker Level Rear R Volume", Z_FX_SPKLVL },
	[Z_SPK_DIST_FIRST + 0] = { "Speaker Distance Front L", Z_FX_SPKDIST },
	[Z_SPK_DIST_FIRST + 1] = { "Speaker Distance Front R", Z_FX_SPKDIST },
	[Z_SPK_DIST_FIRST + 2] = { "Speaker Distance Center", Z_FX_SPKDIST },
	[Z_SPK_DIST_FIRST + 3] = { "Speaker Distance Sub", Z_FX_SPKDIST },
	[Z_SPK_DIST_FIRST + 4] = { "Speaker Distance Rear L", Z_FX_SPKDIST },
	[Z_SPK_DIST_FIRST + 5] = { "Speaker Distance Rear R", Z_FX_SPKDIST },
	[Z_SPK_REDIRECT] = { "Bass Redirect Switch", Z_FX_SWITCH },
	[Z_SPK_XOVER] = { "Bass Redirect Crossover", Z_FX_REDIR_XOVER },
	[Z_SPK_FULL_FRONT] = { "Full-Range Front Speakers", Z_FX_SWITCH },
	[Z_SPK_FULL_REAR] = { "Full-Range Rear Speakers", Z_FX_SWITCH },
	/*
	 * Windows' Bass Management "Subwoofer Gain" is a checkbox and the
	 * driver's eParamBassManagement_SubwooferBoost is sent as
	 * 0x96/0x1e = 0 or 1.0. It belongs to
	 * the speaker block and only reaches the DSP with bass redirection
	 * on in a layout that has an LFE channel.
	 */
	[Z_SPK_SUB_BOOST] = { "Bass Redirect Sub Boost Switch", Z_FX_SWITCH },
	/*
	 * The ZxR boot leaves 0x96/0x1f = 0 (Speaker EQ bypass). Windows has
	 * a "Fine-tuned for" type selector (Headphones/Built-in/External),
	 * but its curves are not in the extracted Windows data: the embedded
	 * SoundCorePresets XML has only GraphicEQ, MicEQ, VoiceFX and
	 * MicReverb, and SoundCoreFeatDefSettings only carries endpoint
	 * volume/mute defaults. This switch only exposes the proven bypass
	 * bit; there is deliberately no curve/preset selector yet.
	 */
	[Z_SPK_EQ] = { "Speaker EQ Switch", Z_FX_SWITCH },
	/*
	 * Per-speaker polarity invert, 0x96/0x29..0x2e. The payload is the
	 * Windows SpeakerCalibrator 0/1 flag, not the sign of the level.
	 */
	[Z_SPK_POLARITY_FIRST + 0] = {
		"Speaker Polarity Invert Front L Switch", Z_FX_SWITCH },
	[Z_SPK_POLARITY_FIRST + 1] = {
		"Speaker Polarity Invert Front R Switch", Z_FX_SWITCH },
	[Z_SPK_POLARITY_FIRST + 2] = {
		"Speaker Polarity Invert Center Switch", Z_FX_SWITCH },
	[Z_SPK_POLARITY_FIRST + 3] = {
		"Speaker Polarity Invert Sub Switch", Z_FX_SWITCH },
	[Z_SPK_POLARITY_FIRST + 4] = {
		"Speaker Polarity Invert Rear L Switch", Z_FX_SWITCH },
	[Z_SPK_POLARITY_FIRST + 5] = {
		"Speaker Polarity Invert Rear R Switch", Z_FX_SWITCH },
};

/* Scout Mode's curve, in tenths of a dB. */
static const s16 zxr_eq_scout[Z_EQ_VALUES] = {
	0, 20, 30, 30, -20, -20, 0, 30, 40, 30, 20
};

static const char * const zxr_sv_modes[] = { "Normal", "Loud", "Night" };
/* DSP 0x80/0x04 values for the ZxR layout; ca0132's speaker_channel_cfgs. */
static const char * const zxr_spk_names[] = { "2.0", "2.1", "4.0", "4.1", "5.1" };
static const u32 zxr_spk_cfgs[] = { 1, 2, 5, 6, 8 };
static_assert(ARRAY_SIZE(zxr_spk_names) == Z_SPK_COUNT);
static_assert(ARRAY_SIZE(zxr_spk_cfgs) == Z_SPK_COUNT);
/* The Z-series curves used by Linux ca0132, in tenths of a dB. */
static const s16 zxr_eq_curves[][Z_EQ_VALUES] = {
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

static const struct z_outfx_range zxr_outfx_ranges[] = {
	[Z_FX_SWITCH]  = { 0, 1 },
	[Z_FX_PERCENT] = { 0, 100 },
	[Z_FX_MODE]    = { 0, ARRAY_SIZE(zxr_sv_modes) - 1 },
	[Z_FX_XOVER]   = { 1, 100 },
	[Z_FX_DB]      = { -120, 120 },
	[Z_FX_PRESET]  = { 0, ARRAY_SIZE(zxr_eq_curves) },
	[Z_FX_SPKCFG]  = { 0, Z_SPK_COUNT - 1 },
	[Z_FX_SPKLVL]  = { Z_SPK_LVL_MIN, Z_SPK_LVL_MAX, 1 },
	[Z_FX_SPKDIST] = { 0, Z_SPK_DIST_MAX, 1 },
	[Z_FX_REDIR_XOVER] = { Z_SPK_XOVER_MIN, Z_SPK_XOVER_MAX,
				 Z_SPK_XOVER_STEP },
};

const struct z_outfx_tables *z_outfx_tables(const struct creative_chip *chip)
{
	static const struct z_outfx_tables tables = {
		.params = zxr_outfx_params,
		.param_count = ARRAY_SIZE(zxr_outfx_params),
		.eq_curves = zxr_eq_curves,
		.eq_curve_count = ARRAY_SIZE(zxr_eq_curves),
		.eq_names = zxr_eq_names,
		.eq_name_count = ARRAY_SIZE(zxr_eq_names),
		.eq_scout = zxr_eq_scout,
		.sv_modes = zxr_sv_modes,
		.sv_mode_count = ARRAY_SIZE(zxr_sv_modes),
		.spk_names = zxr_spk_names,
		.spk_cfgs = zxr_spk_cfgs,
		.spk_count = ARRAY_SIZE(zxr_spk_names),
		.ranges = zxr_outfx_ranges,
	};

	(void)chip;
	return &tables;
}

static int zxr_line_in_mute_get(struct snd_kcontrol *kc,
				struct snd_ctl_elem_value *value);
static int zxr_line_in_mute_put(struct snd_kcontrol *kc,
				struct snd_ctl_elem_value *value);

/* Card-only line-in switch, kept with the other ZxR mixer metadata. */
static const struct snd_kcontrol_new zxr_line_in_mute_control = {
	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
	.name = "Rear RCA In Mute Switch",
	.info = snd_ctl_boolean_mono_info,
	.get = zxr_line_in_mute_get,
	.put = zxr_line_in_mute_put,
};
