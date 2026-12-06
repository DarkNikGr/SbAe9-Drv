# 04f — C4 OutFX patch (`zxr_outfx.c` → `cards/z/z_fx.c`)

Status: apply-checkable C4 patch against `e9139c0`, build-checked in a
temporary worktree. No source in `/home/darknik/work/zxr-final` was modified;
no QEMU was run.

## 1. Result

| Item | Value |
|---|---|
| Target commit | `e9139c0` (`z: move InFX into cards/z/z_fx.c (C3)`) |
| Patch files | `cards/z/z.h`, `cards/z/z_fx.c`, `cards/z/zxr/zxr_core.c`, `cards/z/zxr/zxr_fx.c`; deletes `cards/z/zxr/zxr_outfx.c` |
| `git apply --check` | **PASS**, exit `0` on a clean worktree at `e9139c0` |
| `git diff --check` | **PASS**, exit `0` |
| Build | **PASS**: `make -j4` exit `0`; `snd-hda-codec-creative.ko` linked |
| Z/Zx/Z SE outfx controls | none: `.fx == NULL`; `z_fx_outfx_available()` false; init leaves `chip->z.outfx == NULL`; add-controls is a no-op |
| ZxR behavior | unchanged: same 19 InFX + OutFX/Speaker controls, names/order, defaults and 220 µs base delay |

Patch stat:

```text
 cards/z/z.h             |   12 +
 cards/z/z_fx.c          | 1140 +++++++++++++++++++++++++++++++++++++++++++++++
 cards/z/zxr/zxr_core.c  |    1 -
 cards/z/zxr/zxr_fx.c    |   16 +
 cards/z/zxr/zxr_outfx.c | 1080 --------------------------------------------
 5 files changed, 1166 insertions(+), 1083 deletions(-)
```

The size is large because C4 moves the whole 1080-line OutFX file into the
family `z_fx.c`; the logical change is small.

## 2. Patch

Extract the diff block and apply it to `e9139c0`:

```sh
python3 - <<'EOF'
import pathlib, re
s = pathlib.Path("docs/dev/reverse/04f-c4-outfx-patch.md").read_text()
m = re.search(r"^diff --git .*?(?=^\x60{3}$)", s, re.S | re.M)
pathlib.Path("/tmp/04f.patch").write_text(m.group(0))
EOF
git apply --check /tmp/04f.patch      # verified 0 on e9139c0
git apply /tmp/04f.patch
```

```diff
diff --git a/cards/z/z.h b/cards/z/z.h
index 97fd466..7836a67 100644
--- a/cards/z/z.h
+++ b/cards/z/z.h
@@ -132,6 +132,18 @@ struct z_fx_profile {
 	const struct zxr_infx_state *infx_defaults;
 	bool infx;
 	bool mic_eq;
+	/*
+	 * OutFX profile/defaults. NULL/outfx=false means no OutFX controls and
+	 * no effect requests; Z/Zx/Z SE stay here until measured. The ZxR
+	 * profile lives in cards/z/zxr/zxr_fx.c.
+	 */
+	bool outfx;
+	const s16 *outfx_defaults;
+	unsigned int outfx_default_count;
+	u8 outfx_spk_cfg;
+	s16 outfx_xover;
+	s16 outfx_xbass_spk[3];
+	s16 outfx_xbass_hp[3];
 };
 
 
diff --git a/cards/z/z_fx.c b/cards/z/z_fx.c
index a47a9ec..a399769 100644
--- a/cards/z/z_fx.c
+++ b/cards/z/z_fx.c
@@ -67,11 +67,29 @@ static bool z_fx_infx_available(const struct creative_chip *chip)
 	return z_has_cap(chip, Z_CAP_CV) && p && p->infx;
 }
 
+static bool z_fx_outfx_available(const struct creative_chip *chip)
+{
+	const struct z_fx_profile *p = z_fx_profile(chip);
+
+	return p && p->outfx;
+}
+
 static const char *z_fx_tag(const struct creative_chip *chip)
 {
 	const struct z_card_desc *d = z_card(chip);
 
-	return d && d->name ? d->name : "Z-family";
+	if (!d)
+		return "Z-family";
+	switch (d->id) {
+	case Z_CARD_ZXR:
+		return "ZxR";
+	case Z_CARD_ZX:
+		return "Zx";
+	case Z_CARD_ZSE:
+		return "Z SE";
+	default:
+		return "Z";
+	}
 }
 
 static int zxr_voice_switch(struct creative_chip *chip, u8 request, bool on)
@@ -122,7 +140,7 @@ static int zxr_voice_morph(struct creative_chip *chip, const s16 *next,
 /*
  * Mic EQ, module 0x95: the enable word at request 0x13 and the eight band
  * gains at 0x14..0x1b, each an IEEE-754 float in dB. The map recovered the
- * whole group (table + feature definition + AE-9 code); the centre
+ * whole group (table + feature definition + firmware code); the centre
  * frequency (0x1c..0x23) and width (0x24..0x2b) groups are only [D] and
  * have no documented range, so this driver leaves them at the firmware
  * defaults Windows' own boot relies on and does not write them.
@@ -482,3 +500,1121 @@ static const struct snd_kcontrol_new zxr_infx_controls[] = {
 #undef ZXR_INFX_DB_CTL
 #undef ZXR_INFX_CTL
 
+
+/*
+ * OutFX: ZxR stereo headphone/speaker effects. The implementation is
+ * family code; the ZxR control defaults/profile live in
+ * cards/z/zxr/zxr_fx.c. A card without an outfx profile exposes no
+ * controls and applies no requests (Z/Zx/Z SE until measured).
+ */
+
+enum zxr_outfx_type {
+	ZXR_FX_SWITCH, ZXR_FX_PERCENT, ZXR_FX_MODE, ZXR_FX_XOVER,
+	ZXR_FX_DB, ZXR_FX_PRESET, ZXR_FX_SPKCFG, ZXR_FX_SPKLVL,
+	ZXR_FX_SPKDIST, ZXR_FX_REDIR_XOVER,
+};
+
+struct zxr_outfx_param {
+	const char *name;
+	enum zxr_outfx_type type;
+	u8 gate;	/* effect switch that enables this parameter */
+	s16 initial;
+};
+
+/* Index by the OUTPUT_CONTROL (0x96) request observed on the ZxR.
+ * The EQ switch is independent of the five switches grouped under SBX.
+ */
+#define ZXR_EQ_SWITCH 0x09
+#define ZXR_EQ_FIRST 0x0a
+#define ZXR_EQ_VALUES 11
+/* Software controls above the last headphone effect request (0x19). */
+#define ZXR_SBX_MASTER 0x1a
+#define ZXR_EQ_PRESET (ZXR_SBX_MASTER + 1)
+#define ZXR_SPEAKER_CFG (ZXR_EQ_PRESET + 1)
+#define ZXR_SCOUT (ZXR_SPEAKER_CFG + 1)
+
+/*
+ * Speaker tuning lives in the same DSP module (0x96) as the effects, but
+ * these requests are not part of the effect-parameter table below: they
+ * are only sent on the speakers output, with the DSP muted.
+ *
+ * The request map is upstream patch_ca0132's ZxR map (QUIRK_ZXR): levels
+ * 0x21..0x26 in dB as an IEEE-754 float, delays 0x31..0x36 in seconds, bass
+ * redirection 0x15, its crossover 0x16, and the full-range pairs
+ * 0x1a..0x1c. The dB convention is the CA0132 one
+ * (float_vol_db_lookup: -90..+9 dB are sent as float dB); do not convert
+ * the level to a linear gain. Upstream's ZxR default is 220 us on
+ * center/LFE and rear (zxr_default_delay_values), so a distance of 0 cm is
+ * sent as that base delay for those four, not as no delay.
+ */
+#define ZXR_SPK_CHANNELS	6
+/* Windows always writes eight channel slots on the wire (side pair = 0). */
+#define ZXR_SPK_WIRE_CHANNELS	8
+#define ZXR_SOUND_CM_S		34029	/* cm/s */
+#define ZXR_SPK_DELAY_US	220	/* ZxR firmware default, center/LFE/rear */
+#define ZXR_SPK_LVL_MIN		(-12)	/* dB */
+#define ZXR_SPK_LVL_MAX		12
+#define ZXR_SPK_DIST_MAX	500	/* cm */
+#define ZXR_SPK_XOVER_MIN	10	/* Hz, upstream float_xbass_xover_lookup */
+#define ZXR_SPK_XOVER_MAX	1000
+#define ZXR_SPK_XOVER_STEP	10
+#define ZXR_SPK_XOVER_DEF	80	/* Windows Gaming/Bass profile and cold boot */
+#define ZXR_SPK_LEVEL_FIRST	(ZXR_SCOUT + 1)
+#define ZXR_SPK_DIST_FIRST	(ZXR_SPK_LEVEL_FIRST + ZXR_SPK_CHANNELS)
+#define ZXR_SPK_REDIRECT	(ZXR_SPK_DIST_FIRST + ZXR_SPK_CHANNELS)
+#define ZXR_SPK_XOVER		(ZXR_SPK_REDIRECT + 1)
+#define ZXR_SPK_FULL_FRONT	(ZXR_SPK_XOVER + 1)
+#define ZXR_SPK_FULL_REAR	(ZXR_SPK_FULL_FRONT + 1)
+#define ZXR_SPK_SUB_BOOST	(ZXR_SPK_FULL_REAR + 1)
+#define ZXR_SPK_EQ		(ZXR_SPK_SUB_BOOST + 1)
+/*
+ * Per-speaker polarity invert. The six requests sit between the level block
+ * (0x21..0x26) and the delay block (0x31..0x36) in the Windows playback
+ * table, in the FL, FR, FC, LFE, RL, RR order. That order is independently
+ * confirmed by the SpeakerCalibrator parameter IDs (inverts 9..14) and by the
+ * panel's own parameter names ("SpeakerCal FL Invert" ...). The command
+ * positions are [E]; the payload, 0.0 normal / 1.0 inverted, is [D] and still
+ * needs one Windows SCP trace, so the evidence-backed default is normal (0).
+ */
+#define ZXR_SPK_POLARITY_FIRST	(ZXR_SPK_EQ + 1)
+#define ZXR_OUTFX_CONTROLS	(ZXR_SPK_POLARITY_FIRST + ZXR_SPK_CHANNELS)
+
+struct zxr_speaker_state {
+	s16 level[ZXR_SPK_CHANNELS];	/* dB, -12..+12 */
+	s16 distance[ZXR_SPK_CHANNELS];	/* cm above the firmware base delay */
+	s16 polarity[ZXR_SPK_CHANNELS];	/* 0 normal, 1 inverted */
+	s16 xover;			/* bass-redirect crossover, Hz */
+	s16 bass_redirect;
+	s16 sub_boost;			/* Bass Management "Subwoofer Gain" */
+	s16 full_range[2];		/* front, rear: 1 = full range */
+};
+
+struct zxr_outfx_state {
+	struct zxr_speaker_state spk;
+	s16 value[ZXR_SBX_MASTER + 1];
+	s16 speaker_eq;			/* 0 = bypass, 1 = use the firmware EQ */
+	bool dirty;
+};
+
+struct zxr_outfx {
+	struct zxr_outfx_state settings;
+	struct snd_kcontrol *bands[ZXR_EQ_VALUES];
+	struct snd_kcontrol *preset;
+	struct snd_kcontrol *controls[ZXR_OUTFX_CONTROLS];
+	bool scout;
+	/* Scout Mode's saved Smart Volume and EQ state for the off transition. */
+	bool saved_sv_on;
+	s16 saved_sv_level;
+	s16 saved_sv_mode;
+	bool saved_eq_on;
+	s16 saved_eq[ZXR_EQ_VALUES];
+	/* Per-output X-Bass (0x96/17,18,19): Windows keeps separate sets. */
+	s16 xbass_spk[3];
+	s16 xbass_hp[3];
+};
+
+static const struct zxr_outfx_param zxr_outfx_params[] = {
+	[0x00] = { "FX Surround Switch", ZXR_FX_SWITCH, 0, 1 },
+	[0x01] = { "FX Surround Volume", ZXR_FX_PERCENT, 0x00, 67 },
+	[0x02] = { "FX Dialog Plus Switch", ZXR_FX_SWITCH },
+	[0x03] = { "FX Dialog Plus Volume", ZXR_FX_PERCENT, 0x02, 50 },
+	[0x04] = { "FX Smart Volume Switch", ZXR_FX_SWITCH, 0, 1 },
+	[0x05] = { "FX Smart Volume Volume", ZXR_FX_PERCENT, 0x04, 74 },
+	[0x06] = { "FX Smart Volume Mode", ZXR_FX_MODE, 0x04 },
+	[0x07] = { "FX Crystalizer Switch", ZXR_FX_SWITCH, 0, 1 },
+	[0x08] = { "FX Crystalizer Volume", ZXR_FX_PERCENT, 0x07, 65 },
+	[ZXR_EQ_SWITCH] = { "EQ Switch", ZXR_FX_SWITCH },
+	[0x0a] = { "EQ Pre-gain Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
+	[0x0b] = { "EQ 31Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
+	[0x0c] = { "EQ 62Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
+	[0x0d] = { "EQ 125Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
+	[0x0e] = { "EQ 250Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
+	[0x0f] = { "EQ 500Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
+	[0x10] = { "EQ 1kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
+	[0x11] = { "EQ 2kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
+	[0x12] = { "EQ 4kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
+	[0x13] = { "EQ 8kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
+	[0x14] = { "EQ 16kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
+	[0x17] = { "FX Bass Crossover (10 Hz)", ZXR_FX_XOVER, 0x18, 8 },
+	[0x18] = { "FX Bass Switch", ZXR_FX_SWITCH, 0, 1 },
+	[0x19] = { "FX Bass Volume", ZXR_FX_PERCENT, 0x18, 10 },
+	[ZXR_SBX_MASTER] = { "SBX Switch", ZXR_FX_SWITCH },
+	[ZXR_EQ_PRESET] = { "EQ Preset", ZXR_FX_PRESET },
+	[ZXR_SPEAKER_CFG] = { "Speaker Config", ZXR_FX_SPKCFG },
+	[ZXR_SCOUT] = { "Scout Mode", ZXR_FX_SWITCH },
+	/* Speaker tuning (speakers output only; see zxr_speaker_tuning). */
+	[ZXR_SPK_LEVEL_FIRST + 0] = { "Speaker Level Front L Volume", ZXR_FX_SPKLVL },
+	[ZXR_SPK_LEVEL_FIRST + 1] = { "Speaker Level Front R Volume", ZXR_FX_SPKLVL },
+	[ZXR_SPK_LEVEL_FIRST + 2] = { "Speaker Level Center Volume", ZXR_FX_SPKLVL },
+	[ZXR_SPK_LEVEL_FIRST + 3] = { "Speaker Level Sub Volume", ZXR_FX_SPKLVL },
+	[ZXR_SPK_LEVEL_FIRST + 4] = { "Speaker Level Rear L Volume", ZXR_FX_SPKLVL },
+	[ZXR_SPK_LEVEL_FIRST + 5] = { "Speaker Level Rear R Volume", ZXR_FX_SPKLVL },
+	[ZXR_SPK_DIST_FIRST + 0] = { "Speaker Distance Front L", ZXR_FX_SPKDIST },
+	[ZXR_SPK_DIST_FIRST + 1] = { "Speaker Distance Front R", ZXR_FX_SPKDIST },
+	[ZXR_SPK_DIST_FIRST + 2] = { "Speaker Distance Center", ZXR_FX_SPKDIST },
+	[ZXR_SPK_DIST_FIRST + 3] = { "Speaker Distance Sub", ZXR_FX_SPKDIST },
+	[ZXR_SPK_DIST_FIRST + 4] = { "Speaker Distance Rear L", ZXR_FX_SPKDIST },
+	[ZXR_SPK_DIST_FIRST + 5] = { "Speaker Distance Rear R", ZXR_FX_SPKDIST },
+	[ZXR_SPK_REDIRECT] = { "Bass Redirect Switch", ZXR_FX_SWITCH },
+	[ZXR_SPK_XOVER] = { "Bass Redirect Crossover", ZXR_FX_REDIR_XOVER },
+	[ZXR_SPK_FULL_FRONT] = { "Full-Range Front Speakers", ZXR_FX_SWITCH },
+	[ZXR_SPK_FULL_REAR] = { "Full-Range Rear Speakers", ZXR_FX_SWITCH },
+	/*
+	 * Windows' Bass Management "Subwoofer Gain" is a checkbox and the
+	 * driver's eParamBassManagement_SubwooferBoost is sent as
+	 * 0x96/0x1e = 0 or 1.0. It belongs to
+	 * the speaker block and only reaches the DSP with bass redirection
+	 * on in a layout that has an LFE channel.
+	 */
+	[ZXR_SPK_SUB_BOOST] = { "Bass Redirect Sub Boost Switch", ZXR_FX_SWITCH },
+	/*
+	 * The ZxR boot leaves 0x96/0x1f = 0 (Speaker EQ bypass). Windows has
+	 * a "Fine-tuned for" type selector (Headphones/Built-in/External),
+	 * but its curves are not in the extracted Windows data: the embedded
+	 * SoundCorePresets XML has only GraphicEQ, MicEQ, VoiceFX and
+	 * MicReverb, and SoundCoreFeatDefSettings only carries endpoint
+	 * volume/mute defaults. This switch only exposes the proven bypass
+	 * bit; there is deliberately no curve/preset selector yet.
+	 */
+	[ZXR_SPK_EQ] = { "Speaker EQ Switch", ZXR_FX_SWITCH },
+	/*
+	 * Per-speaker polarity invert, 0x96/0x29..0x2e. The payload is the
+	 * Windows SpeakerCalibrator 0/1 flag, not the sign of the level.
+	 */
+	[ZXR_SPK_POLARITY_FIRST + 0] = {
+		"Speaker Polarity Invert Front L Switch", ZXR_FX_SWITCH },
+	[ZXR_SPK_POLARITY_FIRST + 1] = {
+		"Speaker Polarity Invert Front R Switch", ZXR_FX_SWITCH },
+	[ZXR_SPK_POLARITY_FIRST + 2] = {
+		"Speaker Polarity Invert Center Switch", ZXR_FX_SWITCH },
+	[ZXR_SPK_POLARITY_FIRST + 3] = {
+		"Speaker Polarity Invert Sub Switch", ZXR_FX_SWITCH },
+	[ZXR_SPK_POLARITY_FIRST + 4] = {
+		"Speaker Polarity Invert Rear L Switch", ZXR_FX_SWITCH },
+	[ZXR_SPK_POLARITY_FIRST + 5] = {
+		"Speaker Polarity Invert Rear R Switch", ZXR_FX_SWITCH },
+};
+
+/* Scout Mode's curve, in tenths of a dB. */
+static const s16 zxr_eq_scout[ZXR_EQ_VALUES] = {
+	0, 20, 30, 30, -20, -20, 0, 30, 40, 30, 20
+};
+
+static const char * const zxr_sv_modes[] = { "Normal", "Loud", "Night" };
+/* DSP 0x80/0x04 values for the ZxR layout; ca0132's speaker_channel_cfgs. */
+static const char * const zxr_spk_names[] = { "2.0", "2.1", "4.0", "4.1", "5.1" };
+static const u32 zxr_spk_cfgs[] = { 1, 2, 5, 6, 8 };
+static_assert(ARRAY_SIZE(zxr_spk_names) == ZXR_SPK_COUNT);
+static_assert(ARRAY_SIZE(zxr_spk_cfgs) == ZXR_SPK_COUNT);
+static const DECLARE_TLV_DB_SCALE(zxr_eq_tlv, -1200, 10, 0);
+static const DECLARE_TLV_DB_SCALE(zxr_spk_tlv, ZXR_SPK_LVL_MIN * 100, 100, 0);
+
+/* The Z-series curves used by Linux ca0132, in tenths of a dB. */
+static const s16 zxr_eq_curves[][ZXR_EQ_VALUES] = {
+	{ 0 },						/* Flat */
+	{ 0,   0,  11,  20,  0,  0,   0,   0, 20, 20, 20 }, /* Acoustic */
+	{ 0,   0,  60,  60, 31,  0,   0,   0,  0, 31, 31 }, /* Classical */
+	{ 0, -12,   0,  13, 13, 11,   0,   0, 20, 31, 40 }, /* Country */
+	{ 0, -12,  20,  31, 42, -12, -12,  0,  0, 40, 40 }, /* Dance */
+	{ 0,   0,   0,  11, 40, 40,  40,   0, 11, 31, 31 }, /* Jazz */
+	{ 0,   0,  20,  20,  0,  0,   0,  11, 20, 20, 20 }, /* New Age */
+	{ 0, -16,   0,  20, 20,  0, -12, -12,  0, 31, 60 }, /* Pop */
+	{ 0, -12, -12,  11, 20, -12, -12,  0,  0, 40, 40 }, /* Rock */
+	{ 0, -20, -12, -12,  0, 31,  40,  31,  0,  0, 11 }, /* Vocal */
+};
+static const char * const zxr_eq_names[] = {
+	"Flat", "Acoustic", "Classical", "Country", "Dance", "Jazz",
+	"New Age", "Pop", "Rock", "Vocal", "Custom",
+};
+static_assert(ARRAY_SIZE(zxr_eq_names) == ARRAY_SIZE(zxr_eq_curves) + 1);
+
+static const struct {
+	s16 min, max, step;
+} zxr_outfx_ranges[] = {
+	[ZXR_FX_SWITCH]  = { 0, 1 },
+	[ZXR_FX_PERCENT] = { 0, 100 },
+	[ZXR_FX_MODE]    = { 0, ARRAY_SIZE(zxr_sv_modes) - 1 },
+	[ZXR_FX_XOVER]   = { 1, 100 },
+	[ZXR_FX_DB]      = { -120, 120 },
+	[ZXR_FX_PRESET]  = { 0, ARRAY_SIZE(zxr_eq_curves) },
+	[ZXR_FX_SPKCFG]  = { 0, ZXR_SPK_COUNT - 1 },
+	[ZXR_FX_SPKLVL]  = { ZXR_SPK_LVL_MIN, ZXR_SPK_LVL_MAX, 1 },
+	[ZXR_FX_SPKDIST] = { 0, ZXR_SPK_DIST_MAX, 1 },
+	[ZXR_FX_REDIR_XOVER] = { ZXR_SPK_XOVER_MIN, ZXR_SPK_XOVER_MAX,
+				 ZXR_SPK_XOVER_STEP },
+};
+
+static int zxr_outfx_init(struct creative_chip *chip)
+{
+	const struct z_fx_profile *p = z_fx_profile(chip);
+	struct zxr_outfx *fx;
+	unsigned int i;
+
+	if (!z_fx_outfx_available(chip)) {
+		chip->z.outfx = NULL;
+		return 0;
+	}
+
+	fx = devm_kzalloc(chip->dev, sizeof(*fx), GFP_KERNEL);
+	if (!fx)
+		return -ENOMEM;
+	for (i = 0; i < ARRAY_SIZE(fx->settings.value); i++) {
+		s16 initial = zxr_outfx_params[i].initial;
+
+		if (p->outfx_defaults && i < p->outfx_default_count)
+			initial = p->outfx_defaults[i];
+		fx->settings.value[i] = initial;
+	}
+	/* Windows declares only the LFE full-range (PKEY_AudioEngine_
+	 * FullRangeSpeaker=0x8), so front and rear start small and their bass
+	 * is redirected. Keep both controls as user overrides. Bass redirect
+	 * off, 0 dB levels, 0 cm above the firmware delay.
+	 */
+	fx->settings.spk.xover = p->outfx_xover;
+	fx->settings.spk.full_range[0] = 0;
+	fx->settings.spk.full_range[1] = 0;
+	chip->z.speaker_cfg = p->outfx_spk_cfg < ZXR_SPK_COUNT ?
+			      p->outfx_spk_cfg : ZXR_SPK_2_0;
+	/* Windows defaults: speakers 80 Hz/off/0.1, headphones 80 Hz/on/0.5. */
+	memcpy(fx->xbass_spk, p->outfx_xbass_spk, sizeof(fx->xbass_spk));
+	memcpy(fx->xbass_hp, p->outfx_xbass_hp, sizeof(fx->xbass_hp));
+	memcpy(&fx->settings.value[0x17],
+	       chip->z.output == ZXR_HEADPHONES ? fx->xbass_hp : fx->xbass_spk,
+	       sizeof(fx->xbass_hp));
+	chip->z.outfx = fx;
+	return 0;
+}
+
+static unsigned int zxr_eq_preset(const struct zxr_outfx_state *fx)
+{
+	unsigned int i;
+
+	for (i = 0; i < ARRAY_SIZE(zxr_eq_curves); i++)
+		if (!memcmp(&fx->value[ZXR_EQ_FIRST], zxr_eq_curves[i],
+			    sizeof(zxr_eq_curves[i])))
+			break;
+	return i;	/* Custom when none match. */
+}
+
+static bool zxr_outfx_on(const struct zxr_outfx_state *fx, unsigned int id)
+{
+	return fx->value[id] && (id == ZXR_EQ_SWITCH || fx->value[ZXR_SBX_MASTER]);
+}
+
+/*
+ * Per-output X-Bass: Windows keeps a separate set for speakers
+ * (80 Hz/off/0.1) and headphones (80 Hz/on/0.5) in 0x96/17,18,19.  The
+ * ALSA controls always read/write the current output's values; the output
+ * transition swaps the stored set.
+ */
+static void zxr_outfx_xbass_swap(struct creative_chip *chip, enum zxr_output from,
+			  enum zxr_output to)
+{
+	struct zxr_outfx *out;
+	struct zxr_outfx_state *fx;
+
+	if (!chip->z.outfx || from == to)
+		return;
+	out = chip->z.outfx;
+	fx = &out->settings;
+	if (from == ZXR_HEADPHONES && to != ZXR_HEADPHONES) {
+		memcpy(out->xbass_hp, &fx->value[0x17], sizeof(out->xbass_hp));
+		memcpy(&fx->value[0x17], out->xbass_spk, sizeof(out->xbass_spk));
+	} else if (from != ZXR_HEADPHONES && to == ZXR_HEADPHONES) {
+		memcpy(out->xbass_spk, &fx->value[0x17], sizeof(out->xbass_spk));
+		memcpy(&fx->value[0x17], out->xbass_hp, sizeof(out->xbass_hp));
+	}
+}
+
+static int zxr_outfx_send_xbass(struct creative_chip *chip)
+{
+	const struct zxr_outfx_state *fx;
+	int err;
+
+	if (!chip->z.outfx)
+		return 0;
+	fx = &chip->z.outfx->settings;
+
+	err = zxr_effect_scp(chip, 0x96, 0x17,
+			     z_fx_f32((s32)fx->value[0x17] * 10, 1));
+	err = err ?: zxr_effect_scp(chip, 0x96, 0x18,
+				    z_fx_f32(fx->value[0x18], 1));
+	return err ?: zxr_effect_scp(chip, 0x96, 0x19,
+				     z_fx_f32(fx->value[0x19], 100));
+}
+
+/* Upstream ca0132_alt_select_out(): 2.0 with SBX off keeps the Windows
+ * 8.0 "no DSP processing" value; every other layout sends its speaker
+ * config value even with SBX off.
+ */
+static int zxr_speaker_config(struct creative_chip *chip, bool sbx)
+{
+	u8 cfg = chip->z.speaker_cfg;
+
+	if (cfg >= ZXR_SPK_COUNT)
+		cfg = ZXR_SPK_2_0;
+	if (cfg == ZXR_SPK_2_0 && !sbx)
+		return zxr_scp(chip, 0x80, 0x04, z_fx_f32(8, 1));
+	return zxr_scp(chip, 0x80, 0x04, z_fx_f32(zxr_spk_cfgs[cfg], 1));
+}
+
+/*
+ * MASTERCONTROL 0x04 on the headphones: 0 is plain headphones, 1.0 lets
+ * SBX drive the headphone virtualizer. Speakers keep their own 2.0/5.1
+ * value above. Direct Stereo bypasses the DSP and never changes this.
+ */
+static int zxr_headphone_config(struct creative_chip *chip)
+{
+	const struct zxr_outfx_state *fx = &chip->z.outfx->settings;
+	bool virt = fx->value[ZXR_SBX_MASTER];
+
+	if (!chip->z.outfx)
+		return -ENODEV;
+	return zxr_scp(chip, 0x80, 0x04, z_fx_f32(virt ? 1 : 0, 1));
+}
+
+/* Bass redirection and the full-range pairs need an LFE channel. */
+static bool zxr_spk_has_lfe(unsigned int cfg)
+{
+	return cfg == ZXR_SPK_2_1 || cfg == ZXR_SPK_4_1 || cfg == ZXR_SPK_5_1;
+}
+
+/*
+ * Distance in cm to the DSP's delay in seconds. Upstream's ZxR default is
+ * 220 us on center/LFE and rear (zxr_default_delay_values), so the front
+ * pair is sent as is and the other four add that base.
+ */
+static u32 zxr_spk_delay_val(struct creative_chip *chip,
+			     const struct zxr_speaker_state *spk, unsigned int i)
+{
+	const struct z_card_desc *d = z_card(chip);
+	u32 base_us = 0;
+
+	if (d && i < ARRAY_SIZE(d->calib_delay_us))
+		base_us = d->calib_delay_us[i];
+	else if (i >= 2)
+		base_us = ZXR_SPK_DELAY_US;
+
+	return z_fx_f32(spk->distance[i] * 10000 +
+			ZXR_SOUND_CM_S * base_us / 100,
+			ZXR_SOUND_CM_S * 10000U);
+}
+
+/*
+ * Speaker tuning block, module 0x96. Must run with the DSP output muted
+ * (0x96/0x3a = 1.0), as Windows and upstream do. Only the speakers output
+ * calls it; headphones and Direct Stereo keep the values for later.
+ *
+ * Levels, polarity and delays go first, then bass redirection (only in a
+ * layout with an LFE channel), then the full-range pairs. Upstream stores
+ * zero for full-range and one for "redirect"; the center/LFE pair follows
+ * the rear pair. The speaker config (0x80/0x04) is sent by the caller.
+ *
+ * 0x96/0x20 (the SpeakerCalibrator CenterEQ / front-centre Above/Below
+ * position) is deliberately not sent: its command is proven, but the
+ * Above/Below value encoding is not decoded and there is no trace, so the
+ * driver exposes no guessed enum.
+ *
+ * The DSP refuses the crossover (0x16) at boot, so a refusal there is
+ * logged but does not fail the whole speaker setup (the DSP treats 0x16
+ * the same way). Every other request must succeed.
+ */
+static int zxr_speaker_tuning(struct creative_chip *chip,
+			      const struct zxr_outfx_state *state)
+{
+	const struct zxr_speaker_state *spk = &state->spk;
+	unsigned int cfg = chip->z.speaker_cfg;
+	u32 full_front, full_rear;
+	bool lfe;
+	unsigned int i;
+	int err, soft;
+
+	if (!chip->z.outfx)
+		return -ENODEV;
+	if (cfg >= ZXR_SPK_COUNT)
+		cfg = ZXR_SPK_2_0;
+	lfe = zxr_spk_has_lfe(cfg);
+
+	/*
+	 * Windows writes a six-channel block on the speaker path (the side
+	 * pair is only present in the headphone transition); see the factory
+	 * reset and Speakers captures.
+	 */
+	for (i = 0; i < ZXR_SPK_CHANNELS; i++) {
+		err = zxr_effect_scp(chip, 0x96, 0x21 + i,
+				     z_fx_f32(spk->level[i], 1));
+		if (err)
+			return err;
+	}
+	for (i = 0; i < ZXR_SPK_CHANNELS; i++) {
+		err = zxr_effect_scp(chip, 0x96, 0x29 + i,
+				     z_fx_f32(spk->polarity[i], 1));
+		if (err)
+			return err;
+	}
+	for (i = 0; i < ZXR_SPK_CHANNELS; i++) {
+		err = zxr_effect_scp(chip, 0x96, 0x31 + i,
+				     zxr_spk_delay_val(chip, spk, i));
+		if (err)
+			return err;
+	}
+
+	err = zxr_effect_scp(chip, 0x96, 0x15,
+			     z_fx_f32(lfe && spk->bass_redirect, 1));
+	if (err)
+		return err;
+	if (lfe) {
+		/*
+		 * Windows sends the crossover and subwoofer gain even when
+		 * bass redirection is off (factory reset: 0x15=0, 0x16=80,
+		 * 0x1e=0). Both are soft: the DSP may refuse them while it
+		 * is still coming up.
+		 */
+		soft = zxr_effect_scp(chip, 0x96, 0x16,
+				      z_fx_f32(spk->xover, 1));
+		if (soft)
+			dev_warn_ratelimited(chip->dev,
+					     "%s: bass redirect crossover not accepted (%d)\n",
+					     z_fx_tag(chip), soft);
+		soft = zxr_effect_scp(chip, 0x96, 0x1e,
+				      z_fx_f32(spk->sub_boost, 1));
+		if (soft)
+			dev_warn_ratelimited(chip->dev,
+					     "%s: subwoofer boost not accepted (%d)\n",
+					     z_fx_tag(chip), soft);
+	}
+
+	if (!lfe)
+		return 0;
+	full_front = spk->full_range[0] ? 0 : 0x3f800000;
+	full_rear = spk->full_range[1] ? 0 : 0x3f800000;
+	err = zxr_effect_scp(chip, 0x96, 0x1a, full_front);
+	err = err ?: zxr_effect_scp(chip, 0x96, 0x1b, full_rear);
+	err = err ?: zxr_effect_scp(chip, 0x96, 0x1c, full_rear);
+	/* 0x96/0x1d = 1.0 in every Windows 5.1 block (centre/capability). */
+	err = err ?: zxr_effect_scp(chip, 0x96, 0x1d, 0x3f800000);
+	/* CenterEQ position: Windows' factory reset sends 0 here. */
+	err = err ?: zxr_effect_scp(chip, 0x96, 0x20, 0);
+	return err;
+}
+
+/*
+ * The headphone path sends the same eight-channel block as Windows, but
+ * interleaved per channel (level, polarity, delay) and with bass redirection
+ * off. 0x80/0x04 is written by zxr_headphone_config() before this.
+ */
+static int zxr_headphone_tuning(struct creative_chip *chip)
+{
+	unsigned int ch;
+	int err;
+
+	for (ch = 0; ch < ZXR_SPK_WIRE_CHANNELS; ch++) {
+		err = zxr_effect_scp(chip, 0x96, 0x21 + ch, 0);
+		if (err)
+			return err;
+		err = zxr_effect_scp(chip, 0x96, 0x29 + ch, 0);
+		if (err)
+			return err;
+		err = zxr_effect_scp(chip, 0x96, 0x31 + ch, 0);
+		if (err)
+			return err;
+	}
+	return zxr_effect_scp(chip, 0x96, 0x15, 0);
+}
+
+/* A live speaker-tuning change: mute, send the block, unmute. */
+static int zxr_speaker_ctl_apply(struct creative_chip *chip)
+{
+	int err;
+
+	lockdep_assert_held(&chip->z.mutex);
+	err = zxr_speaker_mute(chip, true);
+	err = err ?: zxr_speaker_tuning(chip, &chip->z.outfx->settings);
+	return err ?: zxr_speaker_mute(chip, false);
+}
+
+/*
+ * Scout Mode is the ZxR's software preset: Smart Volume on in Normal mode
+ * plus its EQ curve. The Windows trace writes only 0x96/04=1 and 0x96/06=0,
+ * leaving the Smart Volume level at the user's value; do the same. The
+ * previous Smart Volume and EQ state is kept for the off transition;
+ * nothing reaches the DSP while disabled.
+ */
+static void zxr_outfx_scout_set(struct zxr_outfx *out, bool on)
+{
+	struct zxr_outfx_state *fx = &out->settings;
+
+	if (on) {
+		out->saved_sv_on = fx->value[0x04];
+		out->saved_sv_level = fx->value[0x05];
+		out->saved_sv_mode = fx->value[0x06];
+		out->saved_eq_on = fx->value[ZXR_EQ_SWITCH];
+		memcpy(out->saved_eq, &fx->value[ZXR_EQ_FIRST],
+		       sizeof(out->saved_eq));
+		fx->value[0x04] = 1;
+		fx->value[0x06] = 0;
+		fx->value[ZXR_EQ_SWITCH] = 1;
+		memcpy(&fx->value[ZXR_EQ_FIRST], zxr_eq_scout,
+		       sizeof(zxr_eq_scout));
+	} else {
+		fx->value[0x04] = out->saved_sv_on;
+		fx->value[0x05] = out->saved_sv_level;
+		fx->value[0x06] = out->saved_sv_mode;
+		fx->value[ZXR_EQ_SWITCH] = out->saved_eq_on;
+		memcpy(&fx->value[ZXR_EQ_FIRST], out->saved_eq,
+		       sizeof(out->saved_eq));
+	}
+	out->scout = on;
+}
+
+/* Scout Mode rewrites Smart Volume and EQ: refresh those controls. */
+static void zxr_outfx_notify_others(struct creative_chip *chip,
+				    struct snd_kcontrol *self)
+{
+	struct zxr_outfx *out = chip->z.outfx;
+	unsigned int i;
+
+	for (i = 0; i < ARRAY_SIZE(out->controls); i++)
+		if (out->controls[i] && out->controls[i] != self)
+			snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE,
+				       &out->controls[i]->id);
+}
+
+/* Try every switch even if one of the writes fails. */
+static int zxr_outfx_switches(struct creative_chip *chip,
+			      const struct zxr_outfx_state *next,
+			      const struct zxr_outfx_state *old)
+{
+	unsigned int i;
+	int err, first = 0;
+
+	for (i = 0; i < ZXR_SBX_MASTER; i++) {
+		bool on;
+
+		if (!zxr_outfx_params[i].name || zxr_outfx_params[i].type != ZXR_FX_SWITCH)
+			continue;
+		on = zxr_outfx_on(next, i);
+		if (old && on == zxr_outfx_on(old, i))
+			continue;
+		err = zxr_effect_scp(chip, 0x96, i, z_fx_f32(on, 1));
+		if (err && !first)
+			first = err;
+	}
+	return first;
+}
+
+static int zxr_outfx_bypass(struct creative_chip *chip)
+{
+	static const struct zxr_outfx_state bypass;
+
+	return zxr_outfx_switches(chip, &bypass, NULL);
+}
+
+/* Under zxr_mutex. Re-send parameters before enabling their effect. A
+ * slider on a disabled effect is saved without changing the live signal.
+ */
+static int zxr_outfx_apply(struct creative_chip *chip,
+			   const struct zxr_outfx_state *next,
+			   const struct zxr_outfx_state *old, bool speakers)
+{
+	unsigned int i;
+	int err;
+
+	if (!old || old->value[ZXR_SBX_MASTER] !=
+		     next->value[ZXR_SBX_MASTER]) {
+		err = speakers ?
+			zxr_speaker_config(chip, next->value[ZXR_SBX_MASTER]) :
+			zxr_headphone_config(chip);
+		if (err)
+			return err;
+	}
+	/*
+	 * Speaker EQ bypass bit. Windows does not write 0x96/0x1f at boot
+	 * (the DSP default is already bypass), only when the user changes
+	 * the speaker-EQ switch. Skip the redundant initial zero.
+	 */
+	if ((old && old->speaker_eq != next->speaker_eq) ||
+	    (!old && next->speaker_eq)) {
+		err = zxr_effect_scp(chip, 0x96, 0x1f,
+				     next->speaker_eq ? 0x3f800000 : 0);
+		if (err)
+			return err;
+	}
+	/* The speaker block is not an effect: send it on a restore or when a
+	 * speaker setting itself changed, not on every EQ or volume step. */
+	if (speakers && (!old || memcmp(&old->spk, &next->spk,
+				       sizeof(next->spk)))) {
+		err = zxr_speaker_tuning(chip, next);
+		if (err)
+			return err;
+	}
+	if (!speakers && !old) {
+		err = zxr_headphone_tuning(chip);
+		if (err)
+			return err;
+	}
+
+	for (i = 0; i < ZXR_SBX_MASTER; i++) {
+		const struct zxr_outfx_param *p = &zxr_outfx_params[i];
+		s32 value = next->value[i];
+		u32 scale = 1;
+
+		if (!p->name || p->type == ZXR_FX_SWITCH ||
+		    !zxr_outfx_on(next, p->gate))
+			continue;
+		if (old && zxr_outfx_on(old, p->gate) &&
+		    next->value[i] == old->value[i])
+			continue;
+		if (p->type == ZXR_FX_PERCENT)
+			scale = 100;
+		else if (p->type == ZXR_FX_DB)
+			scale = 10;
+		else if (p->type == ZXR_FX_XOVER)
+			value *= 10;
+		err = zxr_effect_scp(chip, 0x96, i, z_fx_f32(value, scale));
+		if (err)
+			return err;
+	}
+	return zxr_outfx_switches(chip, next, old);
+}
+
+/* Called while the output is muted at bring-up, or to roll back a failed
+ * mixer change. Optional effects must not take down the mic or headphones.
+ */
+static int zxr_outfx_restore(struct creative_chip *chip, bool speakers)
+{
+	struct zxr_outfx_state *fx;
+	int err, bypass_err;
+
+	lockdep_assert_held(&chip->z.mutex);
+	if (!chip->z.outfx)
+		return 0;
+	fx = &chip->z.outfx->settings;
+	err = zxr_outfx_apply(chip, fx, NULL, speakers);
+	fx->dirty = !!err;
+	if (err) {
+		bypass_err = zxr_outfx_bypass(chip);
+		if (speakers)
+			bypass_err = bypass_err ?: zxr_speaker_config(chip, false);
+		dev_warn_ratelimited(chip->dev,
+					     "%s: output effects restore failed (%d), bypass result %d; retry a mixer setting\n",
+				     z_fx_tag(chip), err, bypass_err);
+		return bypass_err;
+	}
+	return 0;
+}
+
+/* Live Speaker Config change while the speakers output is selected. */
+static int zxr_spk_cfg_apply(struct creative_chip *chip)
+{
+	int err;
+
+	if (!chip->z.outfx)
+		return 0;
+	err = zxr_speaker_mute(chip, true);
+	err = err ?: zxr_enable_speaker_pins(chip);
+	err = err ?: zxr_speaker_config(chip,
+			chip->z.outfx->settings.value[ZXR_SBX_MASTER]);
+	err = err ?: zxr_speaker_tuning(chip, &chip->z.outfx->settings);
+	return err ?: zxr_speaker_mute(chip, false);
+}
+
+/*
+ * The ZxR's Speaker Config follows the stream: a 6-channel
+ * stream moves a stereo layout to 5.1, and a 2-channel stream moves 5.1 back
+ * to 2.1. 4.0/4.1 stay the user's choice. Headphones hold the value for the
+ * next Speakers selection; Direct Stereo bypasses the DSP and is ignored.
+ */
+void creative_zxr_spk_follow(struct creative_chip *chip, unsigned int channels)
+{
+	struct zxr_outfx *out;
+	struct snd_kcontrol *kc;
+	unsigned int want;
+
+	if (!chip->z.outfx)
+		return;
+	out = chip->z.outfx;
+	u8 old;
+	int err;
+
+	mutex_lock(&chip->z.mutex);
+	if (!chip->z.output_valid || chip->z.output == ZXR_DIRECT)
+		goto out;
+	want = chip->z.speaker_cfg;
+	if (channels == 6 && chip->z.speaker_cfg <= ZXR_SPK_2_1)
+		want = ZXR_SPK_5_1;
+	else if (channels == 2 && chip->z.speaker_cfg == ZXR_SPK_5_1)
+		want = ZXR_SPK_2_1;
+	if (want == chip->z.speaker_cfg)
+		goto out;
+	old = chip->z.speaker_cfg;
+	chip->z.speaker_cfg = want;
+	if (chip->z.output == ZXR_SPEAKERS) {
+		err = zxr_spk_cfg_apply(chip);
+		if (err) {
+			chip->z.speaker_cfg = old;
+			dev_warn_ratelimited(chip->dev,
+					     "%s: Speaker Config follow failed (%d)\n",
+					     z_fx_tag(chip), err);
+			goto out;
+		}
+	}
+	dev_info(chip->dev, "%s: Speaker Config %s (follows the %u-channel stream)\n",
+		 z_fx_tag(chip), zxr_spk_names[want], channels);
+	kc = out->controls[ZXR_SPEAKER_CFG];
+	if (kc)
+		snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE, &kc->id);
+out:
+	mutex_unlock(&chip->z.mutex);
+}
+
+static int zxr_outfx_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui)
+{
+	enum zxr_outfx_type type = zxr_outfx_params[kc->private_value].type;
+
+	if (type == ZXR_FX_MODE)
+		return snd_ctl_enum_info(ui, 1, ARRAY_SIZE(zxr_sv_modes), zxr_sv_modes);
+	if (type == ZXR_FX_PRESET)
+		return snd_ctl_enum_info(ui, 1, ARRAY_SIZE(zxr_eq_names), zxr_eq_names);
+	if (type == ZXR_FX_SPKCFG)
+		return snd_ctl_enum_info(ui, 1, ZXR_SPK_COUNT, zxr_spk_names);
+	if (type == ZXR_FX_SWITCH)
+		return snd_ctl_boolean_mono_info(kc, ui);
+	ui->type = SNDRV_CTL_ELEM_TYPE_INTEGER;
+	ui->count = 1;
+	ui->value.integer.min = zxr_outfx_ranges[type].min;
+	ui->value.integer.max = zxr_outfx_ranges[type].max;
+	ui->value.integer.step = zxr_outfx_ranges[type].step ?
+				 zxr_outfx_ranges[type].step : 1;
+	return 0;
+}
+
+static int zxr_outfx_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
+{
+	struct creative_chip *chip = snd_kcontrol_chip(kc);
+	struct zxr_outfx_state *fx = &chip->z.outfx->settings;
+	unsigned int id = kc->private_value;
+
+	mutex_lock(&chip->z.mutex);
+	if (id == ZXR_EQ_PRESET)
+		val->value.enumerated.item[0] = zxr_eq_preset(fx);
+	else if (id == ZXR_SPEAKER_CFG)
+		val->value.enumerated.item[0] = chip->z.speaker_cfg;
+	else if (id == ZXR_SCOUT)
+		val->value.integer.value[0] = chip->z.outfx->scout;
+	else if (id >= ZXR_SPK_LEVEL_FIRST &&
+		 id < ZXR_SPK_LEVEL_FIRST + ZXR_SPK_CHANNELS)
+		val->value.integer.value[0] =
+			fx->spk.level[id - ZXR_SPK_LEVEL_FIRST];
+	else if (id >= ZXR_SPK_DIST_FIRST &&
+		 id < ZXR_SPK_DIST_FIRST + ZXR_SPK_CHANNELS)
+		val->value.integer.value[0] =
+			fx->spk.distance[id - ZXR_SPK_DIST_FIRST];
+	else if (id == ZXR_SPK_REDIRECT)
+		val->value.integer.value[0] = fx->spk.bass_redirect;
+	else if (id == ZXR_SPK_XOVER)
+		val->value.integer.value[0] = fx->spk.xover;
+	else if (id == ZXR_SPK_FULL_FRONT)
+		val->value.integer.value[0] = fx->spk.full_range[0];
+	else if (id == ZXR_SPK_FULL_REAR)
+		val->value.integer.value[0] = fx->spk.full_range[1];
+	else if (id == ZXR_SPK_SUB_BOOST)
+		val->value.integer.value[0] = fx->spk.sub_boost;
+	else if (id >= ZXR_SPK_POLARITY_FIRST &&
+		 id < ZXR_SPK_POLARITY_FIRST + ZXR_SPK_CHANNELS)
+		val->value.integer.value[0] =
+			fx->spk.polarity[id - ZXR_SPK_POLARITY_FIRST];
+	else if (id == ZXR_SPK_EQ)
+		val->value.integer.value[0] = fx->speaker_eq;
+	else if (zxr_outfx_params[id].type == ZXR_FX_MODE)
+		val->value.enumerated.item[0] = fx->value[id];
+	else
+		val->value.integer.value[0] = fx->value[id];
+	mutex_unlock(&chip->z.mutex);
+	return 0;
+}
+
+/*
+ * Speaker-tuning controls: stored on every output, sent only on speakers.
+ * Direct Stereo bypasses the DSP, and headphones use their own block; both
+ * keep the new value for the next Speakers selection.
+ */
+static bool zxr_is_speaker_control(unsigned int id)
+{
+	return (id >= ZXR_SPK_LEVEL_FIRST && id <= ZXR_SPK_SUB_BOOST) ||
+	       (id >= ZXR_SPK_POLARITY_FIRST && id < ZXR_OUTFX_CONTROLS);
+}
+
+static int zxr_speaker_put_locked(struct creative_chip *chip, unsigned int id,
+				  long value, const struct zxr_outfx_state *old)
+{
+	struct zxr_outfx_state *fx = &chip->z.outfx->settings;
+	bool speakers = chip->z.output == ZXR_SPEAKERS;
+	int err, recovery;
+
+	if (id >= ZXR_SPK_LEVEL_FIRST &&
+	    id < ZXR_SPK_LEVEL_FIRST + ZXR_SPK_CHANNELS)
+		fx->spk.level[id - ZXR_SPK_LEVEL_FIRST] = value;
+	else if (id >= ZXR_SPK_DIST_FIRST &&
+		 id < ZXR_SPK_DIST_FIRST + ZXR_SPK_CHANNELS)
+		fx->spk.distance[id - ZXR_SPK_DIST_FIRST] = value;
+	else if (id >= ZXR_SPK_POLARITY_FIRST &&
+		 id < ZXR_SPK_POLARITY_FIRST + ZXR_SPK_CHANNELS)
+		fx->spk.polarity[id - ZXR_SPK_POLARITY_FIRST] = !!value;
+	else if (id == ZXR_SPK_REDIRECT)
+		fx->spk.bass_redirect = !!value;
+	else if (id == ZXR_SPK_XOVER)
+		fx->spk.xover = rounddown(value, ZXR_SPK_XOVER_STEP);
+	else if (id == ZXR_SPK_FULL_FRONT)
+		fx->spk.full_range[0] = !!value;
+	else if (id == ZXR_SPK_FULL_REAR)
+		fx->spk.full_range[1] = !!value;
+	else if (id == ZXR_SPK_SUB_BOOST)
+		fx->spk.sub_boost = !!value;
+	if (!memcmp(&fx->spk, &old->spk, sizeof(fx->spk)))
+		return 0;
+	if (!speakers || chip->z.output == ZXR_DIRECT)
+		return 1;
+
+	err = zxr_speaker_ctl_apply(chip);
+	if (!err) {
+		fx->dirty = false;
+		return 1;
+	}
+
+	*fx = *old;
+	recovery = zxr_speaker_mute(chip, true);
+	recovery = recovery ?: zxr_speaker_tuning(chip, fx);
+	recovery = recovery ?: zxr_speaker_mute(chip, false);
+	if (recovery) {
+		int stop_err, pin_err;
+
+		fx->dirty = true;
+		zxr_output_valid(chip, false);
+		stop_err = creative_zxr_stop_playback(chip, false);
+		pin_err = zxr_set_output_pin(chip, ZXR_FRONT_PIN, 0);
+		dev_warn_ratelimited(chip->dev,
+				     "%s: speaker tuning recovery failed (%d), DMA stop %d, pin mute %d; reselect output\n",
+				     z_fx_tag(chip), recovery, stop_err, pin_err);
+	}
+	return err;
+}
+
+static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
+{
+	struct creative_chip *chip = snd_kcontrol_chip(kc);
+	struct zxr_outfx *out = chip->z.outfx;
+	struct zxr_outfx_state *fx = &out->settings, old;
+	unsigned int i, id = kc->private_value;
+	enum zxr_outfx_type type = zxr_outfx_params[id].type;
+	long value = type == ZXR_FX_MODE || type == ZXR_FX_PRESET ||
+		     type == ZXR_FX_SPKCFG ?
+		     (long)val->value.enumerated.item[0] : val->value.integer.value[0];
+	bool layout_change, speakers, scout_change, old_scout;
+	u8 old_cfg;
+	int err;
+
+	if (!chip->z.outfx)
+		return -ENODEV;
+	if (value < zxr_outfx_ranges[type].min || value > zxr_outfx_ranges[type].max)
+		return -EINVAL;
+
+	mutex_lock(&chip->z.mutex);
+	err = zxr_mixer_ready(chip);
+	if (err)
+		goto out;
+	if (!chip->z.output_valid) {
+		err = -EIO;
+		goto out;
+	}
+	old = *fx;
+	if (zxr_is_speaker_control(id)) {
+		err = zxr_speaker_put_locked(chip, id, value, &old);
+		goto out;
+	}
+	old_scout = out->scout;
+	scout_change = id == ZXR_SCOUT;
+	if (id == ZXR_SPEAKER_CFG) {
+		if (value == chip->z.speaker_cfg && !old.dirty)
+			goto out;
+		old_cfg = chip->z.speaker_cfg;
+		chip->z.speaker_cfg = value;
+		/* Headphones and Direct hold the value for the next Speakers
+		 * selection; only a live speakers route needs new pin/DSP work.
+		 */
+		if (chip->z.output != ZXR_SPEAKERS)
+			goto notify;
+		err = zxr_spk_cfg_apply(chip);
+		if (!err) {
+			err = 1;
+			goto notify;
+		}
+		chip->z.speaker_cfg = old_cfg;
+		{
+			int recovery = zxr_speaker_mute(chip, true);
+
+			recovery = recovery ?: zxr_enable_speaker_pins(chip);
+			recovery = recovery ?: zxr_speaker_config(chip,
+					old.value[ZXR_SBX_MASTER]);
+			recovery = recovery ?: zxr_speaker_tuning(chip, &old);
+			recovery = recovery ?: zxr_speaker_mute(chip, false);
+			if (recovery) {
+				int stop_err, pin_err;
+
+				fx->dirty = true;
+				zxr_output_valid(chip, false);
+				stop_err = creative_zxr_stop_playback(chip, false);
+				pin_err = zxr_set_output_pin(chip, ZXR_FRONT_PIN, 0);
+				dev_warn_ratelimited(chip->dev,
+						     "%s: speaker config recovery failed (%d), DMA stop %d, pin mute %d; reselect output\n",
+						     z_fx_tag(chip), recovery, stop_err, pin_err);
+			}
+		}
+		goto out;
+	}
+	if (id == ZXR_SCOUT) {
+		if (!!value == out->scout)
+			goto out;
+		zxr_outfx_scout_set(out, !!value);
+	} else if (id == ZXR_EQ_PRESET) {
+		/* Restoring "Custom" must leave the saved band values intact. */
+		if (value < ARRAY_SIZE(zxr_eq_curves))
+			memcpy(&fx->value[ZXR_EQ_FIRST], zxr_eq_curves[value],
+			       sizeof(zxr_eq_curves[value]));
+	} else if (id == ZXR_SPK_EQ) {
+		fx->speaker_eq = !!value;
+	} else {
+		fx->value[id] = value;
+	}
+	if ((!old.dirty || chip->z.output == ZXR_DIRECT) &&
+	    !memcmp(fx->value, old.value, sizeof(fx->value)) &&
+	    !memcmp(&fx->spk, &old.spk, sizeof(fx->spk)) &&
+	    fx->speaker_eq == old.speaker_eq) {
+		/* Scout can change only its own switch if the saved values
+		 * already match the preset; the DSP needs nothing then. */
+		if (scout_change)
+			goto notify;
+		goto out;
+	}
+	/* Direct bypasses the DSP. Retain the requested settings for later. */
+	if (chip->z.output == ZXR_DIRECT)
+		goto notify;
+	speakers = chip->z.output == ZXR_SPEAKERS;
+	layout_change = speakers && (old.dirty ||
+			old.value[ZXR_SBX_MASTER] != fx->value[ZXR_SBX_MASTER] ||
+			old.speaker_eq != fx->speaker_eq);
+	if (layout_change)
+		err = zxr_speaker_mute(chip, true);
+	err = err ?: zxr_outfx_apply(chip, fx, old.dirty ? NULL : &old, speakers);
+	if (!err && layout_change)
+		err = zxr_speaker_mute(chip, false);
+	if (err) {
+		int recovery;
+
+		*fx = old;
+		out->scout = old_scout;
+		if (speakers) {
+			recovery = zxr_speaker_mute(chip, true);
+			recovery = recovery ?: zxr_outfx_restore(chip, true);
+			recovery = recovery ?: zxr_speaker_mute(chip, false);
+		} else {
+			recovery = zxr_outfx_restore(chip, false);
+		}
+		if (recovery) {
+			int stop_err, pin_err;
+			u8 pin = speakers ? ZXR_FRONT_PIN : ZXR_ACM_HP_PIN;
+
+			fx->dirty = true;
+			zxr_output_valid(chip, false);
+			stop_err = creative_zxr_stop_playback(chip, false);
+			pin_err = zxr_set_output_pin(chip, pin, 0);
+			dev_warn_ratelimited(chip->dev,
+					     "%s: effects recovery failed (%d), DMA stop %d, pin mute %d; reselect output\n",
+					     z_fx_tag(chip), recovery, stop_err, pin_err);
+		}
+		goto out;
+	}
+	fx->dirty = false;
+notify:
+	if (scout_change) {
+		zxr_outfx_notify_others(chip, kc);
+	} else if (id == ZXR_EQ_PRESET) {
+		for (i = 0; i < ZXR_EQ_VALUES; i++)
+			if (old.value[ZXR_EQ_FIRST + i] != fx->value[ZXR_EQ_FIRST + i])
+				snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE,
+					       &out->bands[i]->id);
+	} else if (type == ZXR_FX_DB && zxr_eq_preset(&old) != zxr_eq_preset(fx)) {
+		snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE, &out->preset->id);
+	}
+	err = 1;
+out:
+	mutex_unlock(&chip->z.mutex);
+	return err;
+}
+
+static int zxr_add_outfx_one(struct creative_chip *chip, unsigned int i)
+{
+	const struct zxr_outfx_param *p = &zxr_outfx_params[i];
+	struct snd_kcontrol *kc;
+	struct snd_kcontrol_new kn = {
+		.iface = SNDRV_CTL_ELEM_IFACE_MIXER, .name = p->name,
+		.access = SNDRV_CTL_ELEM_ACCESS_READWRITE,
+		.info = zxr_outfx_info, .get = zxr_outfx_get,
+		.put = zxr_outfx_put, .private_value = i,
+	};
+	int err;
+
+	if (!p->name)
+		return 0;
+	if (p->type == ZXR_FX_DB) {
+		kn.access |= SNDRV_CTL_ELEM_ACCESS_TLV_READ;
+		kn.tlv.p = zxr_eq_tlv;
+	} else if (p->type == ZXR_FX_SPKLVL) {
+		kn.access |= SNDRV_CTL_ELEM_ACCESS_TLV_READ;
+		kn.tlv.p = zxr_spk_tlv;
+	}
+	kc = snd_ctl_new1(&kn, chip);
+	err = snd_ctl_add(chip->card, kc);
+	if (err)
+		return err;
+	chip->z.outfx->controls[i] = kc;
+	if (p->type == ZXR_FX_DB)
+		chip->z.outfx->bands[i - ZXR_EQ_FIRST] = kc;
+	else if (i == ZXR_EQ_PRESET)
+		chip->z.outfx->preset = kc;
+	return 0;
+}
+
+static int zxr_add_outfx_controls(struct creative_chip *chip)
+{
+	unsigned int i;
+	int err;
+
+	if (!z_fx_outfx_available(chip))
+		return 0;
+	for (i = 0; i < ZXR_SPK_LEVEL_FIRST; i++) {
+		err = zxr_add_outfx_one(chip, i);
+		if (err)
+			return err;
+	}
+	return 0;
+}
+
+/*
+ * Speaker tuning is registered after Output Select and Mic Monitor, so the
+ * mixer numbers of the existing controls do not move.
+ */
+static int zxr_add_speaker_controls(struct creative_chip *chip)
+{
+	unsigned int i;
+	int err;
+
+	if (!z_fx_outfx_available(chip))
+		return 0;
+	for (i = ZXR_SPK_LEVEL_FIRST; i < ZXR_OUTFX_CONTROLS; i++) {
+		err = zxr_add_outfx_one(chip, i);
+		if (err)
+			return err;
+	}
+	return 0;
+}
diff --git a/cards/z/zxr/zxr_core.c b/cards/z/zxr/zxr_core.c
index 09f4eea..929741e 100644
--- a/cards/z/zxr/zxr_core.c
+++ b/cards/z/zxr/zxr_core.c
@@ -575,7 +575,6 @@ static int zxr_headphone_config(struct creative_chip *chip);
 #include "zxr_seq.c"
 #include "zxr_fx.c"
 #include "../z_fx.c"
-#include "zxr_outfx.c"
 
 int creative_zxr_unbind_playback(struct creative_chip *chip)
 {
diff --git a/cards/z/zxr/zxr_fx.c b/cards/z/zxr/zxr_fx.c
index 96bf723..7ea2bea 100644
--- a/cards/z/zxr/zxr_fx.c
+++ b/cards/z/zxr/zxr_fx.c
@@ -15,8 +15,24 @@ static const struct zxr_infx_state zxr_infx_defaults = {
 	},
 };
 
+/* ZxR OutFX defaults for 0x96 values 0x00..0x1a; zero means unset/default.
+ * The per-output X-Bass and speaker layout live in the profile fields below.
+ */
+static const s16 zxr_outfx_defaults[0x1b] = {
+	[0x00] = 1, [0x01] = 67, [0x03] = 50,
+	[0x04] = 1, [0x05] = 74, [0x07] = 1, [0x08] = 65,
+	[0x17] = 8, [0x18] = 1, [0x19] = 10,
+};
+
 const struct z_fx_profile zxr_fx_profile = {
 	.infx_defaults = &zxr_infx_defaults,
 	.infx = true,
 	.mic_eq = true,
+	.outfx = true,
+	.outfx_defaults = zxr_outfx_defaults,
+	.outfx_default_count = ARRAY_SIZE(zxr_outfx_defaults),
+	.outfx_spk_cfg = ZXR_SPK_2_0,
+	.outfx_xover = 80,
+	.outfx_xbass_spk = { 8, 0, 10 },
+	.outfx_xbass_hp = { 8, 1, 50 },
 };
diff --git a/cards/z/zxr/zxr_outfx.c b/cards/z/zxr/zxr_outfx.c
deleted file mode 100644
index deeb5b8..0000000
--- a/cards/z/zxr/zxr_outfx.c
+++ /dev/null
@@ -1,1080 +0,0 @@
-// SPDX-License-Identifier: GPL-2.0-or-later
-// ZxR stereo headphone effects. Included by creative_zxr_core.c.
-// EQ preset data adapted from the Linux CA0132 driver, Copyright (c) 2011
-// Creative Technology Ltd.
-
-enum zxr_outfx_type {
-	ZXR_FX_SWITCH, ZXR_FX_PERCENT, ZXR_FX_MODE, ZXR_FX_XOVER,
-	ZXR_FX_DB, ZXR_FX_PRESET, ZXR_FX_SPKCFG, ZXR_FX_SPKLVL,
-	ZXR_FX_SPKDIST, ZXR_FX_REDIR_XOVER,
-};
-
-struct zxr_outfx_param {
-	const char *name;
-	enum zxr_outfx_type type;
-	u8 gate;	/* effect switch that enables this parameter */
-	s16 initial;
-};
-
-/* Index by the OUTPUT_CONTROL (0x96) request observed on the ZxR.
- * The EQ switch is independent of the five switches grouped under SBX.
- */
-#define ZXR_EQ_SWITCH 0x09
-#define ZXR_EQ_FIRST 0x0a
-#define ZXR_EQ_VALUES 11
-/* Software controls above the last headphone effect request (0x19). */
-#define ZXR_SBX_MASTER 0x1a
-#define ZXR_EQ_PRESET (ZXR_SBX_MASTER + 1)
-#define ZXR_SPEAKER_CFG (ZXR_EQ_PRESET + 1)
-#define ZXR_SCOUT (ZXR_SPEAKER_CFG + 1)
-
-/*
- * Speaker tuning lives in the same DSP module (0x96) as the effects, but
- * these requests are not part of the effect-parameter table below: they
- * are only sent on the speakers output, with the DSP muted.
- *
- * The request map is upstream patch_ca0132's ZxR map (QUIRK_ZXR): levels
- * 0x21..0x26 in dB as an IEEE-754 float, delays 0x31..0x36 in seconds, bass
- * redirection 0x15, its crossover 0x16, and the full-range pairs
- * 0x1a..0x1c. The dB convention is the CA0132 one
- * (float_vol_db_lookup: -90..+9 dB are sent as float dB); do not convert
- * the level to a linear gain. Upstream's ZxR default is 220 us on
- * center/LFE and rear (zxr_default_delay_values), so a distance of 0 cm is
- * sent as that base delay for those four, not as no delay.
- */
-#define ZXR_SPK_CHANNELS	6
-/* Windows always writes eight channel slots on the wire (side pair = 0). */
-#define ZXR_SPK_WIRE_CHANNELS	8
-#define ZXR_SOUND_CM_S		34029	/* cm/s, as the AE-9 uses */
-#define ZXR_SPK_DELAY_US	220	/* ZxR firmware default, center/LFE/rear */
-#define ZXR_SPK_LVL_MIN		(-12)	/* dB */
-#define ZXR_SPK_LVL_MAX		12
-#define ZXR_SPK_DIST_MAX	500	/* cm */
-#define ZXR_SPK_XOVER_MIN	10	/* Hz, upstream float_xbass_xover_lookup */
-#define ZXR_SPK_XOVER_MAX	1000
-#define ZXR_SPK_XOVER_STEP	10
-#define ZXR_SPK_XOVER_DEF	80	/* Windows Gaming/Bass profile and cold boot */
-#define ZXR_SPK_LEVEL_FIRST	(ZXR_SCOUT + 1)
-#define ZXR_SPK_DIST_FIRST	(ZXR_SPK_LEVEL_FIRST + ZXR_SPK_CHANNELS)
-#define ZXR_SPK_REDIRECT	(ZXR_SPK_DIST_FIRST + ZXR_SPK_CHANNELS)
-#define ZXR_SPK_XOVER		(ZXR_SPK_REDIRECT + 1)
-#define ZXR_SPK_FULL_FRONT	(ZXR_SPK_XOVER + 1)
-#define ZXR_SPK_FULL_REAR	(ZXR_SPK_FULL_FRONT + 1)
-#define ZXR_SPK_SUB_BOOST	(ZXR_SPK_FULL_REAR + 1)
-#define ZXR_SPK_EQ		(ZXR_SPK_SUB_BOOST + 1)
-/*
- * Per-speaker polarity invert. The six requests sit between the level block
- * (0x21..0x26) and the delay block (0x31..0x36) in the Windows playback
- * table, in the FL, FR, FC, LFE, RL, RR order. That order is independently
- * confirmed by the SpeakerCalibrator parameter IDs (inverts 9..14) and by the
- * panel's own parameter names ("SpeakerCal FL Invert" ...). The command
- * positions are [E]; the payload, 0.0 normal / 1.0 inverted, is [D] and still
- * needs one Windows SCP trace, so the evidence-backed default is normal (0).
- */
-#define ZXR_SPK_POLARITY_FIRST	(ZXR_SPK_EQ + 1)
-#define ZXR_OUTFX_CONTROLS	(ZXR_SPK_POLARITY_FIRST + ZXR_SPK_CHANNELS)
-
-struct zxr_speaker_state {
-	s16 level[ZXR_SPK_CHANNELS];	/* dB, -12..+12 */
-	s16 distance[ZXR_SPK_CHANNELS];	/* cm above the firmware base delay */
-	s16 polarity[ZXR_SPK_CHANNELS];	/* 0 normal, 1 inverted */
-	s16 xover;			/* bass-redirect crossover, Hz */
-	s16 bass_redirect;
-	s16 sub_boost;			/* Bass Management "Subwoofer Gain" */
-	s16 full_range[2];		/* front, rear: 1 = full range */
-};
-
-struct zxr_outfx_state {
-	struct zxr_speaker_state spk;
-	s16 value[ZXR_SBX_MASTER + 1];
-	s16 speaker_eq;			/* 0 = bypass, 1 = use the firmware EQ */
-	bool dirty;
-};
-
-struct zxr_outfx {
-	struct zxr_outfx_state settings;
-	struct snd_kcontrol *bands[ZXR_EQ_VALUES];
-	struct snd_kcontrol *preset;
-	struct snd_kcontrol *controls[ZXR_OUTFX_CONTROLS];
-	bool scout;
-	/* Scout Mode's saved Smart Volume and EQ state for the off transition. */
-	bool saved_sv_on;
-	s16 saved_sv_level;
-	s16 saved_sv_mode;
-	bool saved_eq_on;
-	s16 saved_eq[ZXR_EQ_VALUES];
-	/* Per-output X-Bass (0x96/17,18,19): Windows keeps separate sets. */
-	s16 xbass_spk[3];
-	s16 xbass_hp[3];
-};
-
-static const struct zxr_outfx_param zxr_outfx_params[] = {
-	[0x00] = { "FX Surround Switch", ZXR_FX_SWITCH, 0, 1 },
-	[0x01] = { "FX Surround Volume", ZXR_FX_PERCENT, 0x00, 67 },
-	[0x02] = { "FX Dialog Plus Switch", ZXR_FX_SWITCH },
-	[0x03] = { "FX Dialog Plus Volume", ZXR_FX_PERCENT, 0x02, 50 },
-	[0x04] = { "FX Smart Volume Switch", ZXR_FX_SWITCH, 0, 1 },
-	[0x05] = { "FX Smart Volume Volume", ZXR_FX_PERCENT, 0x04, 74 },
-	[0x06] = { "FX Smart Volume Mode", ZXR_FX_MODE, 0x04 },
-	[0x07] = { "FX Crystalizer Switch", ZXR_FX_SWITCH, 0, 1 },
-	[0x08] = { "FX Crystalizer Volume", ZXR_FX_PERCENT, 0x07, 65 },
-	[ZXR_EQ_SWITCH] = { "EQ Switch", ZXR_FX_SWITCH },
-	[0x0a] = { "EQ Pre-gain Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
-	[0x0b] = { "EQ 31Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
-	[0x0c] = { "EQ 62Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
-	[0x0d] = { "EQ 125Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
-	[0x0e] = { "EQ 250Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
-	[0x0f] = { "EQ 500Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
-	[0x10] = { "EQ 1kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
-	[0x11] = { "EQ 2kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
-	[0x12] = { "EQ 4kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
-	[0x13] = { "EQ 8kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
-	[0x14] = { "EQ 16kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
-	[0x17] = { "FX Bass Crossover (10 Hz)", ZXR_FX_XOVER, 0x18, 8 },
-	[0x18] = { "FX Bass Switch", ZXR_FX_SWITCH, 0, 1 },
-	[0x19] = { "FX Bass Volume", ZXR_FX_PERCENT, 0x18, 10 },
-	[ZXR_SBX_MASTER] = { "SBX Switch", ZXR_FX_SWITCH },
-	[ZXR_EQ_PRESET] = { "EQ Preset", ZXR_FX_PRESET },
-	[ZXR_SPEAKER_CFG] = { "Speaker Config", ZXR_FX_SPKCFG },
-	[ZXR_SCOUT] = { "Scout Mode", ZXR_FX_SWITCH },
-	/* Speaker tuning (speakers output only; see zxr_speaker_tuning). */
-	[ZXR_SPK_LEVEL_FIRST + 0] = { "Speaker Level Front L Volume", ZXR_FX_SPKLVL },
-	[ZXR_SPK_LEVEL_FIRST + 1] = { "Speaker Level Front R Volume", ZXR_FX_SPKLVL },
-	[ZXR_SPK_LEVEL_FIRST + 2] = { "Speaker Level Center Volume", ZXR_FX_SPKLVL },
-	[ZXR_SPK_LEVEL_FIRST + 3] = { "Speaker Level Sub Volume", ZXR_FX_SPKLVL },
-	[ZXR_SPK_LEVEL_FIRST + 4] = { "Speaker Level Rear L Volume", ZXR_FX_SPKLVL },
-	[ZXR_SPK_LEVEL_FIRST + 5] = { "Speaker Level Rear R Volume", ZXR_FX_SPKLVL },
-	[ZXR_SPK_DIST_FIRST + 0] = { "Speaker Distance Front L", ZXR_FX_SPKDIST },
-	[ZXR_SPK_DIST_FIRST + 1] = { "Speaker Distance Front R", ZXR_FX_SPKDIST },
-	[ZXR_SPK_DIST_FIRST + 2] = { "Speaker Distance Center", ZXR_FX_SPKDIST },
-	[ZXR_SPK_DIST_FIRST + 3] = { "Speaker Distance Sub", ZXR_FX_SPKDIST },
-	[ZXR_SPK_DIST_FIRST + 4] = { "Speaker Distance Rear L", ZXR_FX_SPKDIST },
-	[ZXR_SPK_DIST_FIRST + 5] = { "Speaker Distance Rear R", ZXR_FX_SPKDIST },
-	[ZXR_SPK_REDIRECT] = { "Bass Redirect Switch", ZXR_FX_SWITCH },
-	[ZXR_SPK_XOVER] = { "Bass Redirect Crossover", ZXR_FX_REDIR_XOVER },
-	[ZXR_SPK_FULL_FRONT] = { "Full-Range Front Speakers", ZXR_FX_SWITCH },
-	[ZXR_SPK_FULL_REAR] = { "Full-Range Rear Speakers", ZXR_FX_SWITCH },
-	/*
-	 * Windows' Bass Management "Subwoofer Gain" is a checkbox and the
-	 * driver's eParamBassManagement_SubwooferBoost is sent as
-	 * 0x96/0x1e = 0 or 1.0 (ae_fx.c K_SUBGAIN). It belongs to
-	 * the speaker block and only reaches the DSP with bass redirection
-	 * on in a layout that has an LFE channel.
-	 */
-	[ZXR_SPK_SUB_BOOST] = { "Bass Redirect Sub Boost Switch", ZXR_FX_SWITCH },
-	/*
-	 * The ZxR boot leaves 0x96/0x1f = 0 (Speaker EQ bypass). Windows has
-	 * a "Fine-tuned for" type selector (Headphones/Built-in/External),
-	 * but its curves are not in the extracted Windows data: the embedded
-	 * SoundCorePresets XML has only GraphicEQ, MicEQ, VoiceFX and
-	 * MicReverb, and SoundCoreFeatDefSettings only carries endpoint
-	 * volume/mute defaults. This switch only exposes the proven bypass
-	 * bit; there is deliberately no curve/preset selector yet.
-	 */
-	[ZXR_SPK_EQ] = { "Speaker EQ Switch", ZXR_FX_SWITCH },
-	/*
-	 * Per-speaker polarity invert, 0x96/0x29..0x2e. The payload is the
-	 * Windows SpeakerCalibrator 0/1 flag, not the sign of the level.
-	 */
-	[ZXR_SPK_POLARITY_FIRST + 0] = {
-		"Speaker Polarity Invert Front L Switch", ZXR_FX_SWITCH },
-	[ZXR_SPK_POLARITY_FIRST + 1] = {
-		"Speaker Polarity Invert Front R Switch", ZXR_FX_SWITCH },
-	[ZXR_SPK_POLARITY_FIRST + 2] = {
-		"Speaker Polarity Invert Center Switch", ZXR_FX_SWITCH },
-	[ZXR_SPK_POLARITY_FIRST + 3] = {
-		"Speaker Polarity Invert Sub Switch", ZXR_FX_SWITCH },
-	[ZXR_SPK_POLARITY_FIRST + 4] = {
-		"Speaker Polarity Invert Rear L Switch", ZXR_FX_SWITCH },
-	[ZXR_SPK_POLARITY_FIRST + 5] = {
-		"Speaker Polarity Invert Rear R Switch", ZXR_FX_SWITCH },
-};
-
-/* Scout Mode's curve, as the AE-9's fx_scout sends it (tenths of a dB). */
-static const s16 zxr_eq_scout[ZXR_EQ_VALUES] = {
-	0, 20, 30, 30, -20, -20, 0, 30, 40, 30, 20
-};
-
-static const char * const zxr_sv_modes[] = { "Normal", "Loud", "Night" };
-/* DSP 0x80/0x04 values for the ZxR layout; ca0132's speaker_channel_cfgs. */
-static const char * const zxr_spk_names[] = { "2.0", "2.1", "4.0", "4.1", "5.1" };
-static const u32 zxr_spk_cfgs[] = { 1, 2, 5, 6, 8 };
-static_assert(ARRAY_SIZE(zxr_spk_names) == ZXR_SPK_COUNT);
-static_assert(ARRAY_SIZE(zxr_spk_cfgs) == ZXR_SPK_COUNT);
-static const DECLARE_TLV_DB_SCALE(zxr_eq_tlv, -1200, 10, 0);
-static const DECLARE_TLV_DB_SCALE(zxr_spk_tlv, ZXR_SPK_LVL_MIN * 100, 100, 0);
-
-/* The Z-series curves used by Linux ca0132, in tenths of a dB. */
-static const s16 zxr_eq_curves[][ZXR_EQ_VALUES] = {
-	{ 0 },						/* Flat */
-	{ 0,   0,  11,  20,  0,  0,   0,   0, 20, 20, 20 }, /* Acoustic */
-	{ 0,   0,  60,  60, 31,  0,   0,   0,  0, 31, 31 }, /* Classical */
-	{ 0, -12,   0,  13, 13, 11,   0,   0, 20, 31, 40 }, /* Country */
-	{ 0, -12,  20,  31, 42, -12, -12,  0,  0, 40, 40 }, /* Dance */
-	{ 0,   0,   0,  11, 40, 40,  40,   0, 11, 31, 31 }, /* Jazz */
-	{ 0,   0,  20,  20,  0,  0,   0,  11, 20, 20, 20 }, /* New Age */
-	{ 0, -16,   0,  20, 20,  0, -12, -12,  0, 31, 60 }, /* Pop */
-	{ 0, -12, -12,  11, 20, -12, -12,  0,  0, 40, 40 }, /* Rock */
-	{ 0, -20, -12, -12,  0, 31,  40,  31,  0,  0, 11 }, /* Vocal */
-};
-static const char * const zxr_eq_names[] = {
-	"Flat", "Acoustic", "Classical", "Country", "Dance", "Jazz",
-	"New Age", "Pop", "Rock", "Vocal", "Custom",
-};
-static_assert(ARRAY_SIZE(zxr_eq_names) == ARRAY_SIZE(zxr_eq_curves) + 1);
-
-static const struct {
-	s16 min, max, step;
-} zxr_outfx_ranges[] = {
-	[ZXR_FX_SWITCH]  = { 0, 1 },
-	[ZXR_FX_PERCENT] = { 0, 100 },
-	[ZXR_FX_MODE]    = { 0, ARRAY_SIZE(zxr_sv_modes) - 1 },
-	[ZXR_FX_XOVER]   = { 1, 100 },
-	[ZXR_FX_DB]      = { -120, 120 },
-	[ZXR_FX_PRESET]  = { 0, ARRAY_SIZE(zxr_eq_curves) },
-	[ZXR_FX_SPKCFG]  = { 0, ZXR_SPK_COUNT - 1 },
-	[ZXR_FX_SPKLVL]  = { ZXR_SPK_LVL_MIN, ZXR_SPK_LVL_MAX, 1 },
-	[ZXR_FX_SPKDIST] = { 0, ZXR_SPK_DIST_MAX, 1 },
-	[ZXR_FX_REDIR_XOVER] = { ZXR_SPK_XOVER_MIN, ZXR_SPK_XOVER_MAX,
-				 ZXR_SPK_XOVER_STEP },
-};
-
-static int zxr_outfx_init(struct creative_chip *chip)
-{
-	struct zxr_outfx *fx;
-	unsigned int i;
-
-	fx = devm_kzalloc(chip->dev, sizeof(*fx), GFP_KERNEL);
-	if (!fx)
-		return -ENOMEM;
-	for (i = 0; i < ARRAY_SIZE(fx->settings.value); i++)
-		fx->settings.value[i] = zxr_outfx_params[i].initial;
-	/* Windows declares only the LFE full-range (PKEY_AudioEngine_
-	 * FullRangeSpeaker=0x8), so front and rear start small and their bass
-	 * is redirected. Keep both controls as user overrides. Bass redirect
-	 * off, 90 Hz crossover, 0 dB levels, 0 cm above the firmware delay.
-	 */
-	fx->settings.spk.xover = ZXR_SPK_XOVER_DEF;
-	fx->settings.spk.full_range[0] = 0;
-	fx->settings.spk.full_range[1] = 0;
-	chip->z.speaker_cfg = ZXR_SPK_2_0;
-	/* Windows defaults: speakers 80 Hz/off/0.1, headphones 80 Hz/on/0.5. */
-	fx->xbass_spk[0] = 8;   /* 80 Hz */
-	fx->xbass_spk[1] = 0;   /* off */
-	fx->xbass_spk[2] = 10;  /* 0.1 */
-	fx->xbass_hp[0] = 8;    /* 80 Hz */
-	fx->xbass_hp[1] = 1;    /* on */
-	fx->xbass_hp[2] = 50;   /* 0.5 */
-	memcpy(&fx->settings.value[0x17],
-	       chip->z.output == ZXR_HEADPHONES ? fx->xbass_hp : fx->xbass_spk,
-	       sizeof(fx->xbass_hp));
-	chip->z.outfx = fx;
-	return 0;
-}
-
-static unsigned int zxr_eq_preset(const struct zxr_outfx_state *fx)
-{
-	unsigned int i;
-
-	for (i = 0; i < ARRAY_SIZE(zxr_eq_curves); i++)
-		if (!memcmp(&fx->value[ZXR_EQ_FIRST], zxr_eq_curves[i],
-			    sizeof(zxr_eq_curves[i])))
-			break;
-	return i;	/* Custom when none match. */
-}
-
-static bool zxr_outfx_on(const struct zxr_outfx_state *fx, unsigned int id)
-{
-	return fx->value[id] && (id == ZXR_EQ_SWITCH || fx->value[ZXR_SBX_MASTER]);
-}
-
-/*
- * Per-output X-Bass: Windows keeps a separate set for speakers
- * (80 Hz/off/0.1) and headphones (80 Hz/on/0.5) in 0x96/17,18,19.  The
- * ALSA controls always read/write the current output's values; the output
- * transition swaps the stored set.
- */
-static void zxr_outfx_xbass_swap(struct creative_chip *chip, enum zxr_output from,
-			  enum zxr_output to)
-{
-	struct zxr_outfx *out = chip->z.outfx;
-	struct zxr_outfx_state *fx = &out->settings;
-
-	if (from == to)
-		return;
-	if (from == ZXR_HEADPHONES && to != ZXR_HEADPHONES) {
-		memcpy(out->xbass_hp, &fx->value[0x17], sizeof(out->xbass_hp));
-		memcpy(&fx->value[0x17], out->xbass_spk, sizeof(out->xbass_spk));
-	} else if (from != ZXR_HEADPHONES && to == ZXR_HEADPHONES) {
-		memcpy(out->xbass_spk, &fx->value[0x17], sizeof(out->xbass_spk));
-		memcpy(&fx->value[0x17], out->xbass_hp, sizeof(out->xbass_hp));
-	}
-}
-
-static int zxr_outfx_send_xbass(struct creative_chip *chip)
-{
-	const struct zxr_outfx_state *fx = &chip->z.outfx->settings;
-	int err;
-
-	err = zxr_effect_scp(chip, 0x96, 0x17,
-			     fx_f32((s32)fx->value[0x17] * 10, 1));
-	err = err ?: zxr_effect_scp(chip, 0x96, 0x18,
-				    fx_f32(fx->value[0x18], 1));
-	return err ?: zxr_effect_scp(chip, 0x96, 0x19,
-				     fx_f32(fx->value[0x19], 100));
-}
-
-/* Upstream ca0132_alt_select_out(): 2.0 with SBX off keeps the Windows
- * 8.0 "no DSP processing" value; every other layout sends its speaker
- * config value even with SBX off.
- */
-static int zxr_speaker_config(struct creative_chip *chip, bool sbx)
-{
-	u8 cfg = chip->z.speaker_cfg;
-
-	if (cfg >= ZXR_SPK_COUNT)
-		cfg = ZXR_SPK_2_0;
-	if (cfg == ZXR_SPK_2_0 && !sbx)
-		return zxr_scp(chip, 0x80, 0x04, fx_f32(8, 1));
-	return zxr_scp(chip, 0x80, 0x04, fx_f32(zxr_spk_cfgs[cfg], 1));
-}
-
-/*
- * MASTERCONTROL 0x04 on the headphones: 0 is plain headphones, 1.0 lets
- * SBX drive the headphone virtualizer. Speakers keep their own 2.0/5.1
- * value above. Direct Stereo bypasses the DSP and never changes this.
- */
-static int zxr_headphone_config(struct creative_chip *chip)
-{
-	const struct zxr_outfx_state *fx = &chip->z.outfx->settings;
-	bool virt = fx->value[ZXR_SBX_MASTER];
-
-	if (!creative_is_zxr(chip))
-		return -ENODEV;
-	return zxr_scp(chip, 0x80, 0x04, fx_f32(virt ? 1 : 0, 1));
-}
-
-/* Bass redirection and the full-range pairs need an LFE channel. */
-static bool zxr_spk_has_lfe(unsigned int cfg)
-{
-	return cfg == ZXR_SPK_2_1 || cfg == ZXR_SPK_4_1 || cfg == ZXR_SPK_5_1;
-}
-
-/*
- * Distance in cm to the DSP's delay in seconds. Upstream's ZxR default is
- * 220 us on center/LFE and rear (zxr_default_delay_values), so the front
- * pair is sent as is and the other four add that base.
- */
-static u32 zxr_spk_delay_val(const struct zxr_speaker_state *spk, unsigned int i)
-{
-	s32 base = i >= 2 ? ZXR_SOUND_CM_S * ZXR_SPK_DELAY_US / 100 : 0;
-
-	return fx_f32(spk->distance[i] * 10000 + base,
-		      ZXR_SOUND_CM_S * 10000U);
-}
-
-/*
- * Speaker tuning block, module 0x96. Must run with the DSP output muted
- * (0x96/0x3a = 1.0), as Windows and upstream do. Only the speakers output
- * calls it; headphones and Direct Stereo keep the values for later.
- *
- * Levels, polarity and delays go first, then bass redirection (only in a
- * layout with an LFE channel), then the full-range pairs. Upstream stores
- * zero for full-range and one for "redirect"; the center/LFE pair follows
- * the rear pair. The speaker config (0x80/0x04) is sent by the caller.
- *
- * 0x96/0x20 (the SpeakerCalibrator CenterEQ / front-centre Above/Below
- * position) is deliberately not sent: its command is proven, but the
- * Above/Below value encoding is not decoded and there is no trace, so the
- * driver exposes no guessed enum.
- *
- * The DSP refuses the crossover (0x16) at boot, so a refusal there is
- * logged but does not fail the whole speaker setup (the AE-9 treats 0x16
- * the same way). Every other request must succeed.
- */
-static int zxr_speaker_tuning(struct creative_chip *chip,
-			      const struct zxr_outfx_state *state)
-{
-	const struct zxr_speaker_state *spk = &state->spk;
-	unsigned int cfg = chip->z.speaker_cfg;
-	u32 full_front, full_rear;
-	bool lfe;
-	unsigned int i;
-	int err, soft;
-
-	if (!creative_is_zxr(chip))
-		return -ENODEV;
-	if (cfg >= ZXR_SPK_COUNT)
-		cfg = ZXR_SPK_2_0;
-	lfe = zxr_spk_has_lfe(cfg);
-
-	/*
-	 * Windows writes a six-channel block on the speaker path (the side
-	 * pair is only present in the headphone transition); see the factory
-	 * reset and Speakers captures.
-	 */
-	for (i = 0; i < ZXR_SPK_CHANNELS; i++) {
-		err = zxr_effect_scp(chip, 0x96, 0x21 + i,
-				     fx_f32(spk->level[i], 1));
-		if (err)
-			return err;
-	}
-	for (i = 0; i < ZXR_SPK_CHANNELS; i++) {
-		err = zxr_effect_scp(chip, 0x96, 0x29 + i,
-				     fx_f32(spk->polarity[i], 1));
-		if (err)
-			return err;
-	}
-	for (i = 0; i < ZXR_SPK_CHANNELS; i++) {
-		err = zxr_effect_scp(chip, 0x96, 0x31 + i,
-				     zxr_spk_delay_val(spk, i));
-		if (err)
-			return err;
-	}
-
-	err = zxr_effect_scp(chip, 0x96, 0x15,
-			     fx_f32(lfe && spk->bass_redirect, 1));
-	if (err)
-		return err;
-	if (lfe) {
-		/*
-		 * Windows sends the crossover and subwoofer gain even when
-		 * bass redirection is off (factory reset: 0x15=0, 0x16=80,
-		 * 0x1e=0). Both are soft: the DSP may refuse them while it
-		 * is still coming up.
-		 */
-		soft = zxr_effect_scp(chip, 0x96, 0x16,
-				      fx_f32(spk->xover, 1));
-		if (soft)
-			dev_warn_ratelimited(chip->dev,
-					     "ZxR: bass redirect crossover not accepted (%d)\n",
-					     soft);
-		soft = zxr_effect_scp(chip, 0x96, 0x1e,
-				      fx_f32(spk->sub_boost, 1));
-		if (soft)
-			dev_warn_ratelimited(chip->dev,
-					     "ZxR: subwoofer boost not accepted (%d)\n",
-					     soft);
-	}
-
-	if (!lfe)
-		return 0;
-	full_front = spk->full_range[0] ? 0 : 0x3f800000;
-	full_rear = spk->full_range[1] ? 0 : 0x3f800000;
-	err = zxr_effect_scp(chip, 0x96, 0x1a, full_front);
-	err = err ?: zxr_effect_scp(chip, 0x96, 0x1b, full_rear);
-	err = err ?: zxr_effect_scp(chip, 0x96, 0x1c, full_rear);
-	/* 0x96/0x1d = 1.0 in every Windows 5.1 block (centre/capability). */
-	err = err ?: zxr_effect_scp(chip, 0x96, 0x1d, 0x3f800000);
-	/* CenterEQ position: Windows' factory reset sends 0 here. */
-	err = err ?: zxr_effect_scp(chip, 0x96, 0x20, 0);
-	return err;
-}
-
-/*
- * The headphone path sends the same eight-channel block as Windows, but
- * interleaved per channel (level, polarity, delay) and with bass redirection
- * off. 0x80/0x04 is written by zxr_headphone_config() before this.
- */
-static int zxr_headphone_tuning(struct creative_chip *chip)
-{
-	unsigned int ch;
-	int err;
-
-	for (ch = 0; ch < ZXR_SPK_WIRE_CHANNELS; ch++) {
-		err = zxr_effect_scp(chip, 0x96, 0x21 + ch, 0);
-		if (err)
-			return err;
-		err = zxr_effect_scp(chip, 0x96, 0x29 + ch, 0);
-		if (err)
-			return err;
-		err = zxr_effect_scp(chip, 0x96, 0x31 + ch, 0);
-		if (err)
-			return err;
-	}
-	return zxr_effect_scp(chip, 0x96, 0x15, 0);
-}
-
-/* A live speaker-tuning change: mute, send the block, unmute. */
-static int zxr_speaker_ctl_apply(struct creative_chip *chip)
-{
-	int err;
-
-	lockdep_assert_held(&chip->z.mutex);
-	err = zxr_speaker_mute(chip, true);
-	err = err ?: zxr_speaker_tuning(chip, &chip->z.outfx->settings);
-	return err ?: zxr_speaker_mute(chip, false);
-}
-
-/*
- * Scout Mode is the ZxR's software preset: Smart Volume on in Normal mode
- * plus its EQ curve. The Windows trace writes only 0x96/04=1 and 0x96/06=0,
- * leaving the Smart Volume level at the user's value; do the same. The
- * previous Smart Volume and EQ state is kept for the off transition;
- * nothing reaches the DSP while disabled.
- */
-static void zxr_outfx_scout_set(struct zxr_outfx *out, bool on)
-{
-	struct zxr_outfx_state *fx = &out->settings;
-
-	if (on) {
-		out->saved_sv_on = fx->value[0x04];
-		out->saved_sv_level = fx->value[0x05];
-		out->saved_sv_mode = fx->value[0x06];
-		out->saved_eq_on = fx->value[ZXR_EQ_SWITCH];
-		memcpy(out->saved_eq, &fx->value[ZXR_EQ_FIRST],
-		       sizeof(out->saved_eq));
-		fx->value[0x04] = 1;
-		fx->value[0x06] = 0;
-		fx->value[ZXR_EQ_SWITCH] = 1;
-		memcpy(&fx->value[ZXR_EQ_FIRST], zxr_eq_scout,
-		       sizeof(zxr_eq_scout));
-	} else {
-		fx->value[0x04] = out->saved_sv_on;
-		fx->value[0x05] = out->saved_sv_level;
-		fx->value[0x06] = out->saved_sv_mode;
-		fx->value[ZXR_EQ_SWITCH] = out->saved_eq_on;
-		memcpy(&fx->value[ZXR_EQ_FIRST], out->saved_eq,
-		       sizeof(out->saved_eq));
-	}
-	out->scout = on;
-}
-
-/* Scout Mode rewrites Smart Volume and EQ: refresh those controls. */
-static void zxr_outfx_notify_others(struct creative_chip *chip,
-				    struct snd_kcontrol *self)
-{
-	struct zxr_outfx *out = chip->z.outfx;
-	unsigned int i;
-
-	for (i = 0; i < ARRAY_SIZE(out->controls); i++)
-		if (out->controls[i] && out->controls[i] != self)
-			snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE,
-				       &out->controls[i]->id);
-}
-
-/* Try every switch even if one of the writes fails. */
-static int zxr_outfx_switches(struct creative_chip *chip,
-			      const struct zxr_outfx_state *next,
-			      const struct zxr_outfx_state *old)
-{
-	unsigned int i;
-	int err, first = 0;
-
-	for (i = 0; i < ZXR_SBX_MASTER; i++) {
-		bool on;
-
-		if (!zxr_outfx_params[i].name || zxr_outfx_params[i].type != ZXR_FX_SWITCH)
-			continue;
-		on = zxr_outfx_on(next, i);
-		if (old && on == zxr_outfx_on(old, i))
-			continue;
-		err = zxr_effect_scp(chip, 0x96, i, fx_f32(on, 1));
-		if (err && !first)
-			first = err;
-	}
-	return first;
-}
-
-static int zxr_outfx_bypass(struct creative_chip *chip)
-{
-	static const struct zxr_outfx_state bypass;
-
-	return zxr_outfx_switches(chip, &bypass, NULL);
-}
-
-/* Under zxr_mutex. Re-send parameters before enabling their effect. A
- * slider on a disabled effect is saved without changing the live signal.
- */
-static int zxr_outfx_apply(struct creative_chip *chip,
-			   const struct zxr_outfx_state *next,
-			   const struct zxr_outfx_state *old, bool speakers)
-{
-	unsigned int i;
-	int err;
-
-	if (!old || old->value[ZXR_SBX_MASTER] !=
-		     next->value[ZXR_SBX_MASTER]) {
-		err = speakers ?
-			zxr_speaker_config(chip, next->value[ZXR_SBX_MASTER]) :
-			zxr_headphone_config(chip);
-		if (err)
-			return err;
-	}
-	/*
-	 * Speaker EQ bypass bit. Windows does not write 0x96/0x1f at boot
-	 * (the DSP default is already bypass), only when the user changes
-	 * the speaker-EQ switch. Skip the redundant initial zero.
-	 */
-	if ((old && old->speaker_eq != next->speaker_eq) ||
-	    (!old && next->speaker_eq)) {
-		err = zxr_effect_scp(chip, 0x96, 0x1f,
-				     next->speaker_eq ? 0x3f800000 : 0);
-		if (err)
-			return err;
-	}
-	/* The speaker block is not an effect: send it on a restore or when a
-	 * speaker setting itself changed, not on every EQ or volume step. */
-	if (speakers && (!old || memcmp(&old->spk, &next->spk,
-				       sizeof(next->spk)))) {
-		err = zxr_speaker_tuning(chip, next);
-		if (err)
-			return err;
-	}
-	if (!speakers && !old) {
-		err = zxr_headphone_tuning(chip);
-		if (err)
-			return err;
-	}
-
-	for (i = 0; i < ZXR_SBX_MASTER; i++) {
-		const struct zxr_outfx_param *p = &zxr_outfx_params[i];
-		s32 value = next->value[i];
-		u32 scale = 1;
-
-		if (!p->name || p->type == ZXR_FX_SWITCH ||
-		    !zxr_outfx_on(next, p->gate))
-			continue;
-		if (old && zxr_outfx_on(old, p->gate) &&
-		    next->value[i] == old->value[i])
-			continue;
-		if (p->type == ZXR_FX_PERCENT)
-			scale = 100;
-		else if (p->type == ZXR_FX_DB)
-			scale = 10;
-		else if (p->type == ZXR_FX_XOVER)
-			value *= 10;
-		err = zxr_effect_scp(chip, 0x96, i, fx_f32(value, scale));
-		if (err)
-			return err;
-	}
-	return zxr_outfx_switches(chip, next, old);
-}
-
-/* Called while the output is muted at bring-up, or to roll back a failed
- * mixer change. Optional effects must not take down the mic or headphones.
- */
-static int zxr_outfx_restore(struct creative_chip *chip, bool speakers)
-{
-	struct zxr_outfx_state *fx = &chip->z.outfx->settings;
-	int err, bypass_err;
-
-	lockdep_assert_held(&chip->z.mutex);
-	err = zxr_outfx_apply(chip, fx, NULL, speakers);
-	fx->dirty = !!err;
-	if (err) {
-		bypass_err = zxr_outfx_bypass(chip);
-		if (speakers)
-			bypass_err = bypass_err ?: zxr_speaker_config(chip, false);
-		dev_warn_ratelimited(chip->dev,
-					     "ZxR: output effects restore failed (%d), bypass result %d; retry a mixer setting\n",
-				     err, bypass_err);
-		return bypass_err;
-	}
-	return 0;
-}
-
-/* Live Speaker Config change while the speakers output is selected. */
-static int zxr_spk_cfg_apply(struct creative_chip *chip)
-{
-	int err;
-
-	err = zxr_speaker_mute(chip, true);
-	err = err ?: zxr_enable_speaker_pins(chip);
-	err = err ?: zxr_speaker_config(chip,
-			chip->z.outfx->settings.value[ZXR_SBX_MASTER]);
-	err = err ?: zxr_speaker_tuning(chip, &chip->z.outfx->settings);
-	return err ?: zxr_speaker_mute(chip, false);
-}
-
-/*
- * The ZxR's Speaker Config follows the stream, like the AE-9's: a 6-channel
- * stream moves a stereo layout to 5.1, and a 2-channel stream moves 5.1 back
- * to 2.1. 4.0/4.1 stay the user's choice. Headphones hold the value for the
- * next Speakers selection; Direct Stereo bypasses the DSP and is ignored.
- */
-void creative_zxr_spk_follow(struct creative_chip *chip, unsigned int channels)
-{
-	struct zxr_outfx *out = chip->z.outfx;
-	struct snd_kcontrol *kc;
-	unsigned int want;
-	u8 old;
-	int err;
-
-	mutex_lock(&chip->z.mutex);
-	if (!chip->z.output_valid || chip->z.output == ZXR_DIRECT)
-		goto out;
-	want = chip->z.speaker_cfg;
-	if (channels == 6 && chip->z.speaker_cfg <= ZXR_SPK_2_1)
-		want = ZXR_SPK_5_1;
-	else if (channels == 2 && chip->z.speaker_cfg == ZXR_SPK_5_1)
-		want = ZXR_SPK_2_1;
-	if (want == chip->z.speaker_cfg)
-		goto out;
-	old = chip->z.speaker_cfg;
-	chip->z.speaker_cfg = want;
-	if (chip->z.output == ZXR_SPEAKERS) {
-		err = zxr_spk_cfg_apply(chip);
-		if (err) {
-			chip->z.speaker_cfg = old;
-			dev_warn_ratelimited(chip->dev,
-					     "ZxR: Speaker Config follow failed (%d)\n",
-					     err);
-			goto out;
-		}
-	}
-	dev_info(chip->dev, "ZxR: Speaker Config %s (follows the %u-channel stream)\n",
-		 zxr_spk_names[want], channels);
-	kc = out->controls[ZXR_SPEAKER_CFG];
-	if (kc)
-		snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE, &kc->id);
-out:
-	mutex_unlock(&chip->z.mutex);
-}
-
-static int zxr_outfx_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui)
-{
-	enum zxr_outfx_type type = zxr_outfx_params[kc->private_value].type;
-
-	if (type == ZXR_FX_MODE)
-		return snd_ctl_enum_info(ui, 1, ARRAY_SIZE(zxr_sv_modes), zxr_sv_modes);
-	if (type == ZXR_FX_PRESET)
-		return snd_ctl_enum_info(ui, 1, ARRAY_SIZE(zxr_eq_names), zxr_eq_names);
-	if (type == ZXR_FX_SPKCFG)
-		return snd_ctl_enum_info(ui, 1, ZXR_SPK_COUNT, zxr_spk_names);
-	if (type == ZXR_FX_SWITCH)
-		return snd_ctl_boolean_mono_info(kc, ui);
-	ui->type = SNDRV_CTL_ELEM_TYPE_INTEGER;
-	ui->count = 1;
-	ui->value.integer.min = zxr_outfx_ranges[type].min;
-	ui->value.integer.max = zxr_outfx_ranges[type].max;
-	ui->value.integer.step = zxr_outfx_ranges[type].step ?
-				 zxr_outfx_ranges[type].step : 1;
-	return 0;
-}
-
-static int zxr_outfx_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
-{
-	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	struct zxr_outfx_state *fx = &chip->z.outfx->settings;
-	unsigned int id = kc->private_value;
-
-	mutex_lock(&chip->z.mutex);
-	if (id == ZXR_EQ_PRESET)
-		val->value.enumerated.item[0] = zxr_eq_preset(fx);
-	else if (id == ZXR_SPEAKER_CFG)
-		val->value.enumerated.item[0] = chip->z.speaker_cfg;
-	else if (id == ZXR_SCOUT)
-		val->value.integer.value[0] = chip->z.outfx->scout;
-	else if (id >= ZXR_SPK_LEVEL_FIRST &&
-		 id < ZXR_SPK_LEVEL_FIRST + ZXR_SPK_CHANNELS)
-		val->value.integer.value[0] =
-			fx->spk.level[id - ZXR_SPK_LEVEL_FIRST];
-	else if (id >= ZXR_SPK_DIST_FIRST &&
-		 id < ZXR_SPK_DIST_FIRST + ZXR_SPK_CHANNELS)
-		val->value.integer.value[0] =
-			fx->spk.distance[id - ZXR_SPK_DIST_FIRST];
-	else if (id == ZXR_SPK_REDIRECT)
-		val->value.integer.value[0] = fx->spk.bass_redirect;
-	else if (id == ZXR_SPK_XOVER)
-		val->value.integer.value[0] = fx->spk.xover;
-	else if (id == ZXR_SPK_FULL_FRONT)
-		val->value.integer.value[0] = fx->spk.full_range[0];
-	else if (id == ZXR_SPK_FULL_REAR)
-		val->value.integer.value[0] = fx->spk.full_range[1];
-	else if (id == ZXR_SPK_SUB_BOOST)
-		val->value.integer.value[0] = fx->spk.sub_boost;
-	else if (id >= ZXR_SPK_POLARITY_FIRST &&
-		 id < ZXR_SPK_POLARITY_FIRST + ZXR_SPK_CHANNELS)
-		val->value.integer.value[0] =
-			fx->spk.polarity[id - ZXR_SPK_POLARITY_FIRST];
-	else if (id == ZXR_SPK_EQ)
-		val->value.integer.value[0] = fx->speaker_eq;
-	else if (zxr_outfx_params[id].type == ZXR_FX_MODE)
-		val->value.enumerated.item[0] = fx->value[id];
-	else
-		val->value.integer.value[0] = fx->value[id];
-	mutex_unlock(&chip->z.mutex);
-	return 0;
-}
-
-/*
- * Speaker-tuning controls: stored on every output, sent only on speakers.
- * Direct Stereo bypasses the DSP, and headphones use their own block; both
- * keep the new value for the next Speakers selection.
- */
-static bool zxr_is_speaker_control(unsigned int id)
-{
-	return (id >= ZXR_SPK_LEVEL_FIRST && id <= ZXR_SPK_SUB_BOOST) ||
-	       (id >= ZXR_SPK_POLARITY_FIRST && id < ZXR_OUTFX_CONTROLS);
-}
-
-static int zxr_speaker_put_locked(struct creative_chip *chip, unsigned int id,
-				  long value, const struct zxr_outfx_state *old)
-{
-	struct zxr_outfx_state *fx = &chip->z.outfx->settings;
-	bool speakers = chip->z.output == ZXR_SPEAKERS;
-	int err, recovery;
-
-	if (id >= ZXR_SPK_LEVEL_FIRST &&
-	    id < ZXR_SPK_LEVEL_FIRST + ZXR_SPK_CHANNELS)
-		fx->spk.level[id - ZXR_SPK_LEVEL_FIRST] = value;
-	else if (id >= ZXR_SPK_DIST_FIRST &&
-		 id < ZXR_SPK_DIST_FIRST + ZXR_SPK_CHANNELS)
-		fx->spk.distance[id - ZXR_SPK_DIST_FIRST] = value;
-	else if (id >= ZXR_SPK_POLARITY_FIRST &&
-		 id < ZXR_SPK_POLARITY_FIRST + ZXR_SPK_CHANNELS)
-		fx->spk.polarity[id - ZXR_SPK_POLARITY_FIRST] = !!value;
-	else if (id == ZXR_SPK_REDIRECT)
-		fx->spk.bass_redirect = !!value;
-	else if (id == ZXR_SPK_XOVER)
-		fx->spk.xover = rounddown(value, ZXR_SPK_XOVER_STEP);
-	else if (id == ZXR_SPK_FULL_FRONT)
-		fx->spk.full_range[0] = !!value;
-	else if (id == ZXR_SPK_FULL_REAR)
-		fx->spk.full_range[1] = !!value;
-	else if (id == ZXR_SPK_SUB_BOOST)
-		fx->spk.sub_boost = !!value;
-	if (!memcmp(&fx->spk, &old->spk, sizeof(fx->spk)))
-		return 0;
-	if (!speakers || chip->z.output == ZXR_DIRECT)
-		return 1;
-
-	err = zxr_speaker_ctl_apply(chip);
-	if (!err) {
-		fx->dirty = false;
-		return 1;
-	}
-
-	*fx = *old;
-	recovery = zxr_speaker_mute(chip, true);
-	recovery = recovery ?: zxr_speaker_tuning(chip, fx);
-	recovery = recovery ?: zxr_speaker_mute(chip, false);
-	if (recovery) {
-		int stop_err, pin_err;
-
-		fx->dirty = true;
-		zxr_output_valid(chip, false);
-		stop_err = creative_zxr_stop_playback(chip, false);
-		pin_err = zxr_set_output_pin(chip, ZXR_FRONT_PIN, 0);
-		dev_warn_ratelimited(chip->dev,
-				     "ZxR: speaker tuning recovery failed (%d), DMA stop %d, pin mute %d; reselect output\n",
-				     recovery, stop_err, pin_err);
-	}
-	return err;
-}
-
-static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
-{
-	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	struct zxr_outfx *out = chip->z.outfx;
-	struct zxr_outfx_state *fx = &out->settings, old;
-	unsigned int i, id = kc->private_value;
-	enum zxr_outfx_type type = zxr_outfx_params[id].type;
-	long value = type == ZXR_FX_MODE || type == ZXR_FX_PRESET ||
-		     type == ZXR_FX_SPKCFG ?
-		     (long)val->value.enumerated.item[0] : val->value.integer.value[0];
-	bool layout_change, speakers, scout_change, old_scout;
-	u8 old_cfg;
-	int err;
-
-	if (!creative_is_zxr(chip))
-		return -ENODEV;
-	if (value < zxr_outfx_ranges[type].min || value > zxr_outfx_ranges[type].max)
-		return -EINVAL;
-
-	mutex_lock(&chip->z.mutex);
-	err = zxr_mixer_ready(chip);
-	if (err)
-		goto out;
-	if (!chip->z.output_valid) {
-		err = -EIO;
-		goto out;
-	}
-	old = *fx;
-	if (zxr_is_speaker_control(id)) {
-		err = zxr_speaker_put_locked(chip, id, value, &old);
-		goto out;
-	}
-	old_scout = out->scout;
-	scout_change = id == ZXR_SCOUT;
-	if (id == ZXR_SPEAKER_CFG) {
-		if (value == chip->z.speaker_cfg && !old.dirty)
-			goto out;
-		old_cfg = chip->z.speaker_cfg;
-		chip->z.speaker_cfg = value;
-		/* Headphones and Direct hold the value for the next Speakers
-		 * selection; only a live speakers route needs new pin/DSP work.
-		 */
-		if (chip->z.output != ZXR_SPEAKERS)
-			goto notify;
-		err = zxr_spk_cfg_apply(chip);
-		if (!err) {
-			err = 1;
-			goto notify;
-		}
-		chip->z.speaker_cfg = old_cfg;
-		{
-			int recovery = zxr_speaker_mute(chip, true);
-
-			recovery = recovery ?: zxr_enable_speaker_pins(chip);
-			recovery = recovery ?: zxr_speaker_config(chip,
-					old.value[ZXR_SBX_MASTER]);
-			recovery = recovery ?: zxr_speaker_tuning(chip, &old);
-			recovery = recovery ?: zxr_speaker_mute(chip, false);
-			if (recovery) {
-				int stop_err, pin_err;
-
-				fx->dirty = true;
-				zxr_output_valid(chip, false);
-				stop_err = creative_zxr_stop_playback(chip, false);
-				pin_err = zxr_set_output_pin(chip, ZXR_FRONT_PIN, 0);
-				dev_warn_ratelimited(chip->dev,
-						     "ZxR: speaker config recovery failed (%d), DMA stop %d, pin mute %d; reselect output\n",
-						     recovery, stop_err, pin_err);
-			}
-		}
-		goto out;
-	}
-	if (id == ZXR_SCOUT) {
-		if (!!value == out->scout)
-			goto out;
-		zxr_outfx_scout_set(out, !!value);
-	} else if (id == ZXR_EQ_PRESET) {
-		/* Restoring "Custom" must leave the saved band values intact. */
-		if (value < ARRAY_SIZE(zxr_eq_curves))
-			memcpy(&fx->value[ZXR_EQ_FIRST], zxr_eq_curves[value],
-			       sizeof(zxr_eq_curves[value]));
-	} else if (id == ZXR_SPK_EQ) {
-		fx->speaker_eq = !!value;
-	} else {
-		fx->value[id] = value;
-	}
-	if ((!old.dirty || chip->z.output == ZXR_DIRECT) &&
-	    !memcmp(fx->value, old.value, sizeof(fx->value)) &&
-	    !memcmp(&fx->spk, &old.spk, sizeof(fx->spk)) &&
-	    fx->speaker_eq == old.speaker_eq) {
-		/* Scout can change only its own switch if the saved values
-		 * already match the preset; the DSP needs nothing then. */
-		if (scout_change)
-			goto notify;
-		goto out;
-	}
-	/* Direct bypasses the DSP. Retain the requested settings for later. */
-	if (chip->z.output == ZXR_DIRECT)
-		goto notify;
-	speakers = chip->z.output == ZXR_SPEAKERS;
-	layout_change = speakers && (old.dirty ||
-			old.value[ZXR_SBX_MASTER] != fx->value[ZXR_SBX_MASTER] ||
-			old.speaker_eq != fx->speaker_eq);
-	if (layout_change)
-		err = zxr_speaker_mute(chip, true);
-	err = err ?: zxr_outfx_apply(chip, fx, old.dirty ? NULL : &old, speakers);
-	if (!err && layout_change)
-		err = zxr_speaker_mute(chip, false);
-	if (err) {
-		int recovery;
-
-		*fx = old;
-		out->scout = old_scout;
-		if (speakers) {
-			recovery = zxr_speaker_mute(chip, true);
-			recovery = recovery ?: zxr_outfx_restore(chip, true);
-			recovery = recovery ?: zxr_speaker_mute(chip, false);
-		} else {
-			recovery = zxr_outfx_restore(chip, false);
-		}
-		if (recovery) {
-			int stop_err, pin_err;
-			u8 pin = speakers ? ZXR_FRONT_PIN : ZXR_ACM_HP_PIN;
-
-			fx->dirty = true;
-			zxr_output_valid(chip, false);
-			stop_err = creative_zxr_stop_playback(chip, false);
-			pin_err = zxr_set_output_pin(chip, pin, 0);
-			dev_warn_ratelimited(chip->dev,
-					     "ZxR: effects recovery failed (%d), DMA stop %d, pin mute %d; reselect output\n",
-					     recovery, stop_err, pin_err);
-		}
-		goto out;
-	}
-	fx->dirty = false;
-notify:
-	if (scout_change) {
-		zxr_outfx_notify_others(chip, kc);
-	} else if (id == ZXR_EQ_PRESET) {
-		for (i = 0; i < ZXR_EQ_VALUES; i++)
-			if (old.value[ZXR_EQ_FIRST + i] != fx->value[ZXR_EQ_FIRST + i])
-				snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE,
-					       &out->bands[i]->id);
-	} else if (type == ZXR_FX_DB && zxr_eq_preset(&old) != zxr_eq_preset(fx)) {
-		snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE, &out->preset->id);
-	}
-	err = 1;
-out:
-	mutex_unlock(&chip->z.mutex);
-	return err;
-}
-
-static int zxr_add_outfx_one(struct creative_chip *chip, unsigned int i)
-{
-	const struct zxr_outfx_param *p = &zxr_outfx_params[i];
-	struct snd_kcontrol *kc;
-	struct snd_kcontrol_new kn = {
-		.iface = SNDRV_CTL_ELEM_IFACE_MIXER, .name = p->name,
-		.access = SNDRV_CTL_ELEM_ACCESS_READWRITE,
-		.info = zxr_outfx_info, .get = zxr_outfx_get,
-		.put = zxr_outfx_put, .private_value = i,
-	};
-	int err;
-
-	if (!p->name)
-		return 0;
-	if (p->type == ZXR_FX_DB) {
-		kn.access |= SNDRV_CTL_ELEM_ACCESS_TLV_READ;
-		kn.tlv.p = zxr_eq_tlv;
-	} else if (p->type == ZXR_FX_SPKLVL) {
-		kn.access |= SNDRV_CTL_ELEM_ACCESS_TLV_READ;
-		kn.tlv.p = zxr_spk_tlv;
-	}
-	kc = snd_ctl_new1(&kn, chip);
-	err = snd_ctl_add(chip->card, kc);
-	if (err)
-		return err;
-	chip->z.outfx->controls[i] = kc;
-	if (p->type == ZXR_FX_DB)
-		chip->z.outfx->bands[i - ZXR_EQ_FIRST] = kc;
-	else if (i == ZXR_EQ_PRESET)
-		chip->z.outfx->preset = kc;
-	return 0;
-}
-
-static int zxr_add_outfx_controls(struct creative_chip *chip)
-{
-	unsigned int i;
-	int err;
-
-	for (i = 0; i < ZXR_SPK_LEVEL_FIRST; i++) {
-		err = zxr_add_outfx_one(chip, i);
-		if (err)
-			return err;
-	}
-	return 0;
-}
-
-/*
- * Speaker tuning is registered after Output Select and Mic Monitor, so the
- * mixer numbers of the existing controls do not move.
- */
-static int zxr_add_speaker_controls(struct creative_chip *chip)
-{
-	unsigned int i;
-	int err;
-
-	for (i = ZXR_SPK_LEVEL_FIRST; i < ZXR_OUTFX_CONTROLS; i++) {
-		err = zxr_add_outfx_one(chip, i);
-		if (err)
-			return err;
-	}
-	return 0;
-}
```

## 3. What C4 changes

| Area | Change |
|---|---|
| `cards/z/z_fx.c` | Appends the whole OutFX implementation after InFX: types, request constants, state, parameter table, EQ/speaker/Scout helpers, init, apply/bypass/restore, controls, work/recovery. |
| `cards/z/zxr/zxr_outfx.c` | Deleted; its content now lives in `z_fx.c`. |
| `cards/z/zxr/zxr_core.c` | Drops `#include "zxr_outfx.c"`; `zxr_seq.c`, `zxr_fx.c`, `z_fx.c` remain in that order. |
| `cards/z/zxr/zxr_fx.c` | Adds the ZxR OutFX defaults/profile: default value array, speaker layout, X-Bass, crossover. |
| `cards/z/z.h` | Extends `struct z_fx_profile` with `outfx`, `outfx_defaults`, `outfx_default_count`, `outfx_spk_cfg`, `outfx_xover`, `outfx_xbass_spk/hp`. |
| AE dependency | All `fx_f32()` calls in OutFX become `z_fx_f32()` (C3's local identical helper); no `fx_f32` remains in `z_fx.c` or OutFX. |
| Logs | All OutFX `"ZxR: ..."` strings become `"%s: ..."` with `z_fx_tag(chip)`. `z_fx_tag()` now returns short card tags (`ZxR`, `Zx`, `Z SE`, `Z`) instead of the full ALSA name, so the ZxR log text stays `ZxR: ...`. |
| Delay | `zxr_spk_delay_val()` reads the per-channel `z_card(chip)->calib_delay_us[i]`; the ZxR descriptor `{0,0,220,220,220,220}` reproduces the old 220 µs base for C/LFE/rear and 0 for front. |
| Gating | `z_fx_outfx_available()` is `profile && profile->outfx`; add-controls, init, restore, X-Bass swap/send, speaker-config apply and `creative_zxr_spk_follow()` all guard on it / on `chip->z.outfx`. |

## 4. ZxR behavior-preservation evidence

Static checks run in the temp worktree after applying the patch:

- The `zxr_outfx_params[]` control table is identical to the deleted file
  except one AE-ownership comment; all control names, types, gates and
  initial values are unchanged.
- `zxr_eq_curves[]`, `zxr_eq_names[]`, `zxr_spk_names[]`, `zxr_spk_cfgs[]`
  and the range table compare byte-identical to `e9139c0`.
- The new `zxr_outfx_defaults[0x1b]` in `zxr_fx.c` matches every relevant
  `zxr_outfx_params[0x00..0x1a].initial` value; the comparison reported
  `mismatches []`.
- `ZXR_SPK_DELAY_US` remains only as a fallback when no descriptor exists.
  On the ZxR the descriptor array is `{0,0,220,220,220,220}`, identical to
  the old `i >= 2 ? 220 : 0` logic.
- The old speaker/X-Bass defaults (xover 80, 2.0 layout, 80/off/0.1 and
  80/on/0.5) now come from `zxr_fx_profile` with the same values.
- No `fx_f32()` call or `creative_is_zxr()` test remains in the moved code.
- No `"ZxR:"` literal remains in `z_fx.c`; `z_fx_tag()` produces it for
  `Z_CARD_ZXR`.

Compile-time check:

```text
make -j4
  CC [M] creative_core.o
  ...
  LD [M] snd-hda-codec-creative.ko
  MODPOST Module.symvers
exit 0
```

## 5. Z/Zx/Z SE gating

`Z_PROFILE_ROW` does not set `.fx`, so the Z/Zx/Z SE descriptors have
`.fx == NULL`. Therefore:

- `z_fx_infx_available()` remains false (C3 behavior).
- `z_fx_outfx_available()` is false.
- `zxr_outfx_init()` sets `chip->z.outfx = NULL` and returns 0.
- `zxr_add_outfx_controls()` and `zxr_add_speaker_controls()` return 0;
  no SBX/EQ/Speaker Config/Scout/OutFX controls appear on a Z card.
- `zxr_outfx_restore()`, X-Bass send/swap, speaker-config apply and
  `creative_zxr_spk_follow()` return early when `chip->z.outfx` is NULL.

No Z profile is added in C4; that waits for a measured
`cards/z/z/z_fx.c`.

## 6. ZxR acceptance gate

Not run here: no card, no QEMU, and the host cards remain on the live
driver. The gate to run after committing C4 is:

```sh
make -j4
tests/zxr-acceptance.sh --read-only
# card released from the desktop stack:
tests/zxr-acceptance.sh --with-hardware --release-pipewire
cd ../sbc && python3 -m unittest discover -s tests -q
cd ../audiomon && python3 -m unittest discover -s tests -q
```

Expected:

- `amixer -c ZxR scontrols` byte-identical to the pre-C4 golden list:
  the 19 InFX controls and the OutFX/Speaker controls in the same order.
- `dmesg` still has `ZxR: DSP ready (ctefx.bin, 0x40004 = 1)`,
  `Z: codec-type ZxR, 20 dwords`, no new `WARNING`/`BUG`.
- InFX/OutFX logs remain `ZxR: ...` (now via `z_fx_tag()`).
- SBX/EQ/Scout/Speaker Config/Speaker Level/Distance/Polarity operations
  behave as before; 220 µs base delay unchanged.
- Direct/SBX/EQ tests and the SBC/AudioMon suites pass; baseline from
  `e9139c0` is documented in `05h-c3-infx.md`.

## 7. Rollback

C4 is one commit. Rollback:

```sh
git revert <c4-commit>       # or: git apply -R /tmp/04f.patch
make -j4
```

Restores `cards/z/zxr/zxr_outfx.c` and the `#include "zxr_outfx.c"` line,
and removes the profile fields/defaults. No persistent state, firmware or
mixer format changes. C3 (`e9139c0`) is independent; do not revert it for a
C4 regression.

## 8. Remaining dependencies / unknowns

- `cards/z/zxr/zxr_seq.c:878` still calls the AE-declared `fx_f32()`.
  That is outside C4 (OutFX); C4 removes the dependency only from the moved
  OutFX code. A later cleanup can export `z_fx_f32()` or add a family
  prototype.
- The OutFX implementation still contains the ZxR request map/control names
  in `z_fx.c`; only the **defaults/profile** moved to `zxr_fx.c`. A future
  Z/Zx/Z SE OutFX profile must not reuse these defaults until measured.
- The Z/Zx/Z SE OutFX behavior, speaker layout, delay base and control set
  remain unmeasured; C4 deliberately exposes none of them.
- Hardware acceptance remains pending; C4 is build/static-check only.
