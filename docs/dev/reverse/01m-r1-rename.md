# 01m — R1: family `ZXR_*` → `Z_*` rename

Workstream 1m, first step of [RENAMES.md](RENAMES.md). Safe rename of
family-shared `ZXR_*` macros/enums/types to `Z_*`; card-only `ZXR_*` in
`cards/z/zxr/` and `chip->zxr.*` stay. **No source edits**, no QEMU.

Baseline for the patch: clean `2d64fe7`. The current working tree also has
uncommitted C7b/c changes in `z_core.c`/`zxr_core.c`; this patch is against
the clean commit and will need rebasing over C7b/c (most of the renamed
definitions move there).

Results:

- `git apply --check /tmp/r1-u1.patch` in a clean worktree at `2d64fe7`:
  **clean**.
- `make ... modules -j4` there: **exit 0, 0 warnings**.
- All family files have no `ZXR_*` left except the card-only values listed in
  §4; the `/zxr/` files still use `ZXR_*`/`chip->zxr`.

---

## 1. Mapping

### 1.1 Enums / structs / types

| current | target |
|---|---|
| `enum zxr_output` | `enum z_output` |
| `ZXR_HEADPHONES` / `ZXR_SPEAKERS` / `ZXR_DIRECT` | `Z_OUTPUT_HEADPHONES` / `Z_OUTPUT_SPEAKERS` / `Z_OUTPUT_DIRECT` |
| `enum zxr_speaker_cfg` | `enum z_speaker_cfg` |
| `ZXR_SPK_2_0/2_1/4_0/4_1/5_1/COUNT` | `Z_SPK_*` |
| `enum zxr_pcm_path` | `enum z_pcm_path` |
| `ZXR_PCM_PLAYBACK/MIC/WUH/OPTICAL/COUNT` | `Z_PCM_*` |
| `enum zxr_dsp_playback_ref` | `enum z_dsp_playback_ref` |
| `ZXR_DSP_REF_ABSENT/OWNED/UNKNOWN` | `Z_DSP_REF_*` |
| `enum zxr_infx_control` | `enum z_infx_control` |
| `ZXR_INFX_*` | `Z_INFX_*` |
| `struct zxr_infx_state` | `struct z_infx_state` |
| `struct zxr_retained_dma` | `struct z_retained_dma` |
| `struct zxr_outfx` | `struct z_outfx` |

### 1.2 Macros / constants

| current | target |
|---|---|
| `ZXR_MAIN_CAD` | `Z_MAIN_CAD` (existing; z_core alias removed, zxr alias kept) |
| `ZXR_CODEC_ID` | `Z_CODEC_ID` (same handling) |
| `ZXR_WUH_ADC` | `Z_WUH_ADC` (defined in `z.h`; `zxr.h` alias remains) |
| `ZXR_CAPTURE_TAG` | `Z_CAPTURE_TAG` (same) |
| `ZXR_VOLUME_MAX` / `ZXR_VOLUME_DEFAULT` | `Z_VOLUME_MAX` / `Z_VOLUME_DEFAULT` |
| `ZXR_CV_*` | `Z_CV_*` |
| `ZXR_FX_*` | `Z_FX_*` |
| `ZXR_EQ_*` | `Z_EQ_*` |
| `ZXR_MICEQ_*` | `Z_MICEQ_*` |
| `ZXR_OUTFX_CONTROLS` | `Z_OUTFX_CONTROLS` |
| `ZXR_SBX_MASTER` / `ZXR_SCOUT` / `ZXR_SOUND_CM_S` / `ZXR_SPEAKER_CFG` | `Z_SBX_MASTER` / `Z_SCOUT` / `Z_SOUND_CM_S` / `Z_SPEAKER_CFG` |
| `ZXR_SPK_*` engine values (`CHANNELS`, `DELAY_US`, `XOVER*`, ...) | `Z_SPK_*` |
| `ZXR_BDL_ENTRY_BYTES`, `ZXR_*_BYTES_MAX`, `ZXR_PERIOD*`, `ZXR_CAP_*` | `Z_PCM_*` equivalents |
| `ZXR_CAPTURE_NID` | `Z_PCM_CAPTURE_NID` |
| `ZXR_SR_16/48/96` in family files | `Z_SR_16/48/96` (already in `z.h`) |

### 1.3 Collisions avoided

- `Z_MAIN_CAD`, `Z_CODEC_ID`, `Z_CODEC_SUBSYS_ZXR`, `Z_SR_*` already existed;
  the rename merges to them and removes the `#define ZXR_* Z_*` aliases from
  `z_core.c` (the ZxR aliases stay in `zxr_core.c`).
- `Z_OUTPUT_*`, `Z_SPK_*`, `Z_PCM_*`, `Z_INFX_*`, `Z_DSP_REF_*`, `Z_CV_*`,
  `Z_FX_*`, `Z_EQ_*`, `Z_MICEQ_*`, `Z_OUTFX_*`, `Z_SBX_MASTER`, `Z_SCOUT`,
  `Z_SOUND_CM_S`, `Z_SPEAKER_CFG`, `Z_VOLUME_*`, `Z_WUH_ADC`,
  `Z_CAPTURE_TAG` did not exist; checked with a repo-wide grep before the
  rename.
- `zxr_outfx` is renamed with a word boundary only; `zxr_outfx_*` family
  functions stay for R2 (`zxr_outfx_state`/`zxr_outfx_param` also stay).
- `chip->zxr.*` is untouched.

---

## 2. Patch

Generated with `git diff -U1` in a clean `2d64fe7` worktree.

```diff
diff --git a/cards/z/z.h b/cards/z/z.h
index 245521d..9f75a22 100644
--- a/cards/z/z.h
+++ b/cards/z/z.h
@@ -24,2 +24,4 @@ struct creative_chip;
 #define Z_CAPTURE_ZERO_DB	0x5a
+#define Z_CAPTURE_TAG		2
+#define Z_WUH_ADC		0x0a
 
@@ -29,3 +31,3 @@ struct snd_pcm_runtime;
 struct creative_xcap;
-struct zxr_outfx;
+struct z_outfx;
 
@@ -90,6 +92,6 @@ enum z_card_id {
  * family rename step). */
-enum zxr_output {
-	ZXR_HEADPHONES,
-	ZXR_SPEAKERS,
-	ZXR_DIRECT,
+enum z_output {
+	Z_OUTPUT_HEADPHONES,
+	Z_OUTPUT_SPEAKERS,
+	Z_OUTPUT_DIRECT,
 };
@@ -97,26 +99,26 @@ enum zxr_output {
 /* DSP 0x80/0x04 speaker layout; 2.0 keeps the old stereo 1.0/8.0 toggle. */
-enum zxr_speaker_cfg {
-	ZXR_SPK_2_0,
-	ZXR_SPK_2_1,
-	ZXR_SPK_4_0,
-	ZXR_SPK_4_1,
-	ZXR_SPK_5_1,
-	ZXR_SPK_COUNT,
+enum z_speaker_cfg {
+	Z_SPK_2_0,
+	Z_SPK_2_1,
+	Z_SPK_4_0,
+	Z_SPK_4_1,
+	Z_SPK_5_1,
+	Z_SPK_COUNT,
 };
 
-enum zxr_dsp_playback_ref {
-	ZXR_DSP_REF_ABSENT,
-	ZXR_DSP_REF_OWNED,
-	ZXR_DSP_REF_UNKNOWN,
+enum z_dsp_playback_ref {
+	Z_DSP_REF_ABSENT,
+	Z_DSP_REF_OWNED,
+	Z_DSP_REF_UNKNOWN,
 };
 
-enum zxr_pcm_path {
-	ZXR_PCM_PLAYBACK,
-	ZXR_PCM_MIC,
-	ZXR_PCM_WUH,
-	ZXR_PCM_OPTICAL,
-	ZXR_PCM_COUNT,
+enum z_pcm_path {
+	Z_PCM_PLAYBACK,
+	Z_PCM_MIC,
+	Z_PCM_WUH,
+	Z_PCM_OPTICAL,
+	Z_PCM_COUNT,
 };
 
-struct zxr_retained_dma {
+struct z_retained_dma {
 	struct snd_dma_buffer audio;
@@ -127,13 +129,13 @@ struct zxr_retained_dma {
 
-enum zxr_infx_control {
-	ZXR_INFX_MASTER,
-	ZXR_INFX_NR,
-	ZXR_INFX_NR_LEVEL,
-	ZXR_INFX_AEC,
-	ZXR_INFX_SVM,
-	ZXR_INFX_SVM_LEVEL,
-	ZXR_INFX_FOCUS,
-	ZXR_INFX_FOCUS_WIDTH,
-	ZXR_INFX_MORPH,
-	ZXR_INFX_MORPH_PRESET,
+enum z_infx_control {
+	Z_INFX_MASTER,
+	Z_INFX_NR,
+	Z_INFX_NR_LEVEL,
+	Z_INFX_AEC,
+	Z_INFX_SVM,
+	Z_INFX_SVM_LEVEL,
+	Z_INFX_FOCUS,
+	Z_INFX_FOCUS_WIDTH,
+	Z_INFX_MORPH,
+	Z_INFX_MORPH_PRESET,
 	/*
@@ -143,16 +145,16 @@ enum zxr_infx_control {
 	 */
-	ZXR_INFX_MICEQ,
-	ZXR_INFX_MICEQ_BAND0,
-	ZXR_INFX_MICEQ_BAND1,
-	ZXR_INFX_MICEQ_BAND2,
-	ZXR_INFX_MICEQ_BAND3,
-	ZXR_INFX_MICEQ_BAND4,
-	ZXR_INFX_MICEQ_BAND5,
-	ZXR_INFX_MICEQ_BAND6,
-	ZXR_INFX_MICEQ_BAND7,
-	ZXR_INFX_COUNT,
+	Z_INFX_MICEQ,
+	Z_INFX_MICEQ_BAND0,
+	Z_INFX_MICEQ_BAND1,
+	Z_INFX_MICEQ_BAND2,
+	Z_INFX_MICEQ_BAND3,
+	Z_INFX_MICEQ_BAND4,
+	Z_INFX_MICEQ_BAND5,
+	Z_INFX_MICEQ_BAND6,
+	Z_INFX_MICEQ_BAND7,
+	Z_INFX_COUNT,
 };
 
-struct zxr_infx_state {
-	s16 value[ZXR_INFX_COUNT];
+struct z_infx_state {
+	s16 value[Z_INFX_COUNT];
 };
@@ -164,3 +166,3 @@ struct zxr_infx_state {
 struct z_fx_profile {
-	const struct zxr_infx_state *infx_defaults;
+	const struct z_infx_state *infx_defaults;
 	bool infx;
@@ -186,3 +188,3 @@ struct z_state {
 	spinlock_t		start_lock; /* PCM START versus route changes */
-	struct zxr_retained_dma	retained[ZXR_PCM_COUNT];
+	struct z_retained_dma	retained[Z_PCM_COUNT];
 	bool			in_reset; /* confirmed GCTL reset; under mutex */
@@ -195,3 +197,3 @@ struct z_state {
 	bool			optical_nonaudio;
-	enum zxr_output		output; /* under mutex */
+	enum z_output		output; /* under mutex */
 	bool			output_valid; /* under start_lock */
@@ -202,3 +204,3 @@ struct z_state {
 	bool			direct_hp; /* Direct follows Headphones (ACM) */
-	enum zxr_dsp_playback_ref dsp_playback_ref; /* under mutex */
+	enum z_dsp_playback_ref dsp_playback_ref; /* under mutex */
 	u8			dsp_ref_floor; /* count without our reference */
@@ -210,3 +212,3 @@ struct z_state {
 	bool			muted;
-	u8			speaker_cfg; /* enum zxr_speaker_cfg, under mutex */
+	u8			speaker_cfg; /* enum z_speaker_cfg, under mutex */
 	bool			hp_high_gain; /* under mutex */
@@ -234,3 +236,3 @@ struct z_state {
 	/* In the applied state, MASTER is the effective VIP route. */
-	struct zxr_infx_state	infx_requested, infx_applied;
+	struct z_infx_state	infx_requested, infx_applied;
 	bool			infx_valid;
@@ -241,3 +243,3 @@ struct z_state {
 	bool			wuh_pin_touched; /* under mutex */
-	struct zxr_outfx	*outfx; /* under mutex */
+	struct z_outfx	*outfx; /* under mutex */
 	/* Mic Monitor: the requested ALSA switch state, its 0..100 level, and
diff --git a/cards/z/z/z_route.c b/cards/z/z/z_route.c
index e23dd84..211d165 100644
--- a/cards/z/z/z_route.c
+++ b/cards/z/z/z_route.c
@@ -179,3 +179,3 @@ int __maybe_unused z_set_pin_configs(struct creative_chip *chip)
 	for (i = 0; i < d->pincfg_count; i++) {
-		err = zxr_read(chip, ZXR_MAIN_CAD, d->pincfg[i].nid,
+		err = zxr_read(chip, Z_MAIN_CAD, d->pincfg[i].nid,
 			       AC_VERB_GET_CONFIG_DEFAULT, 0, &got);
@@ -227,7 +227,7 @@ static int z_gpio_std_set(struct creative_chip *chip, u8 pin, bool value)
 
-	err = zxr_read(chip, ZXR_MAIN_CAD, 1,
+	err = zxr_read(chip, Z_MAIN_CAD, 1,
 		       AC_VERB_GET_GPIO_DIRECTION, 0, &dir);
-	err = err ?: zxr_read(chip, ZXR_MAIN_CAD, 1,
+	err = err ?: zxr_read(chip, Z_MAIN_CAD, 1,
 			      AC_VERB_GET_GPIO_MASK, 0, &mask);
-	err = err ?: zxr_read(chip, ZXR_MAIN_CAD, 1,
+	err = err ?: zxr_read(chip, Z_MAIN_CAD, 1,
 			      AC_VERB_GET_GPIO_DATA, 0, &data);
@@ -361,3 +361,3 @@ int z_route_init(struct creative_chip *chip)
 	}
-	err = zxr_playback_route(chip, 0x91, ZXR_SR_96);
+	err = zxr_playback_route(chip, 0x91, Z_SR_96);
 	if (err)
@@ -376,6 +376,6 @@ u32 z_spk_delay_val(struct creative_chip *chip,
 		      d->calib_delay_us[i] : 0;
-	s32 base = ZXR_SOUND_CM_S * base_us / 100;
+	s32 base = Z_SOUND_CM_S * base_us / 100;
 
 	return fx_f32(spk->distance[i] * 10000 + base,
-		      ZXR_SOUND_CM_S * 10000U);
+		      Z_SOUND_CM_S * 10000U);
 }
diff --git a/cards/z/z_core.c b/cards/z/z_core.c
index dc8755a..7295203 100644
--- a/cards/z/z_core.c
+++ b/cards/z/z_core.c
@@ -11,4 +11,2 @@
 
-#define ZXR_MAIN_CAD		Z_MAIN_CAD
-#define ZXR_CODEC_ID		Z_CODEC_ID
 #define ZXR_DAC			0x02
@@ -16,4 +14,4 @@
 #define ZXR_REAR_DAC		0x04
-#define ZXR_VOLUME_MAX		0x5a
-#define ZXR_VOLUME_DEFAULT	(ZXR_VOLUME_MAX - 36)
+#define Z_VOLUME_MAX		0x5a
+#define Z_VOLUME_DEFAULT	(Z_VOLUME_MAX - 36)
 
@@ -34,3 +32,3 @@ static int zxr_write(struct creative_chip *chip, u8 nid, u16 verb, u16 val)
 
-	return zxr_read(chip, ZXR_MAIN_CAD, nid, verb, val, &response);
+	return zxr_read(chip, Z_MAIN_CAD, nid, verb, val, &response);
 }
@@ -49,3 +47,3 @@ static int zxr_codec_id(struct creative_chip *chip, u8 cad, u32 *ssid)
 		       &vendor);
-	if (err || vendor != ZXR_CODEC_ID)
+	if (err || vendor != Z_CODEC_ID)
 		return err ?: -ENODEV;
@@ -103,3 +101,3 @@ static int zxr_volume_info(struct snd_kcontrol *kc,
 	info->value.integer.min = 0;
-	info->value.integer.max = ZXR_VOLUME_MAX;
+	info->value.integer.max = Z_VOLUME_MAX;
 	return 0;
@@ -138,4 +136,4 @@ static int zxr_volume_put(struct snd_kcontrol *kc,
 
-	if (left < 0 || left > ZXR_VOLUME_MAX ||
-	    right < 0 || right > ZXR_VOLUME_MAX)
+	if (left < 0 || left > Z_VOLUME_MAX ||
+	    right < 0 || right > Z_VOLUME_MAX)
 		return -EINVAL;
diff --git a/cards/z/z_fx.c b/cards/z/z_fx.c
index a399769..1158f12 100644
--- a/cards/z/z_fx.c
+++ b/cards/z/z_fx.c
@@ -5,15 +5,15 @@
 
-#define ZXR_CV_MODULE		0x95
-#define ZXR_CV_AEC		0x00
-#define ZXR_CV_NR		0x04
-#define ZXR_CV_NR_LEVEL		0x05
-#define ZXR_CV_FOCUS		0x06
-#define ZXR_CV_FOCUS_SETUP	0x07
-#define ZXR_CV_FOCUS_WIDTH	0x08
-#define ZXR_CV_MORPH		0x0a
-#define ZXR_CV_SVM		0x2c
-#define ZXR_CV_SVM_LEVEL	0x2d
-#define ZXR_CV_MICEQ		0x13
-#define ZXR_CV_MICEQ_BAND0	0x14
-#define ZXR_MICEQ_BANDS		8
+#define Z_CV_MODULE		0x95
+#define Z_CV_AEC		0x00
+#define Z_CV_NR		0x04
+#define Z_CV_NR_LEVEL		0x05
+#define Z_CV_FOCUS		0x06
+#define Z_CV_FOCUS_SETUP	0x07
+#define Z_CV_FOCUS_WIDTH	0x08
+#define Z_CV_MORPH		0x0a
+#define Z_CV_SVM		0x2c
+#define Z_CV_SVM_LEVEL	0x2d
+#define Z_CV_MICEQ		0x13
+#define Z_CV_MICEQ_BAND0	0x14
+#define Z_MICEQ_BANDS		8
 /*
@@ -26,4 +26,4 @@
  */
-#define ZXR_MICEQ_GAIN_MIN	(-120)	/* tenths of a dB */
-#define ZXR_MICEQ_GAIN_MAX	120
+#define Z_MICEQ_GAIN_MIN	(-120)	/* tenths of a dB */
+#define Z_MICEQ_GAIN_MAX	120
 
@@ -96,3 +96,3 @@ static int zxr_voice_switch(struct creative_chip *chip, u8 request, bool on)
 {
-	return zxr_effect_scp(chip, ZXR_CV_MODULE, request, on ? 0x3f800000 : 0);
+	return zxr_effect_scp(chip, Z_CV_MODULE, request, on ? 0x3f800000 : 0);
 }
@@ -100,3 +100,3 @@ static int zxr_voice_switch(struct creative_chip *chip, u8 request, bool on)
 static bool zxr_voice_changed(const s16 *old, const s16 *next,
-			      enum zxr_infx_control id)
+			      enum z_infx_control id)
 {
@@ -106,4 +106,4 @@ static bool zxr_voice_changed(const s16 *old, const s16 *next,
 static bool zxr_voice_param_changed(const s16 *old, const s16 *next,
-				    enum zxr_infx_control sw,
-				    enum zxr_infx_control param)
+				    enum z_infx_control sw,
+				    enum z_infx_control param)
 {
@@ -117,9 +117,9 @@ static int zxr_voice_morph(struct creative_chip *chip, const s16 *next,
 	const struct creative_voicefx_preset *presets;
-	unsigned int count, i, preset = next[ZXR_INFX_MORPH_PRESET];
+	unsigned int count, i, preset = next[Z_INFX_MORPH_PRESET];
 	int err = 0;
 
-	if (!zxr_voice_param_changed(old, next, ZXR_INFX_MORPH,
-				     ZXR_INFX_MORPH_PRESET)) {
-		if (zxr_voice_changed(old, next, ZXR_INFX_MORPH))
-			return zxr_voice_switch(chip, ZXR_CV_MORPH, false);
+	if (!zxr_voice_param_changed(old, next, Z_INFX_MORPH,
+				     Z_INFX_MORPH_PRESET)) {
+		if (zxr_voice_changed(old, next, Z_INFX_MORPH))
+			return zxr_voice_switch(chip, Z_CV_MORPH, false);
 		return 0;
@@ -130,9 +130,9 @@ static int zxr_voice_morph(struct creative_chip *chip, const s16 *next,
 		return -EINVAL;
-	if (old && old[ZXR_INFX_MORPH])
-		err = zxr_voice_switch(chip, ZXR_CV_MORPH, false);
+	if (old && old[Z_INFX_MORPH])
+		err = zxr_voice_switch(chip, Z_CV_MORPH, false);
 	/* The hardware switch is independent of the selected voice. */
 	for (i = 1; !err && i < ARRAY_SIZE(presets[preset].vals); i++)
-		err = zxr_effect_scp(chip, ZXR_CV_MODULE, ZXR_CV_MORPH + i,
+		err = zxr_effect_scp(chip, Z_CV_MODULE, Z_CV_MORPH + i,
 				    presets[preset].vals[i]);
-	return err ?: zxr_voice_switch(chip, ZXR_CV_MORPH, true);
+	return err ?: zxr_voice_switch(chip, Z_CV_MORPH, true);
 }
@@ -154,3 +154,3 @@ static int zxr_miceq_apply(struct creative_chip *chip, const s16 *next,
 {
-	bool enable = zxr_voice_changed(old, next, ZXR_INFX_MICEQ);
+	bool enable = zxr_voice_changed(old, next, Z_INFX_MICEQ);
 	unsigned int i;
@@ -158,7 +158,7 @@ static int zxr_miceq_apply(struct creative_chip *chip, const s16 *next,
 
-	if (!next[ZXR_INFX_MICEQ])
-		return enable ? zxr_voice_switch(chip, ZXR_CV_MICEQ, false) : 0;
+	if (!next[Z_INFX_MICEQ])
+		return enable ? zxr_voice_switch(chip, Z_CV_MICEQ, false) : 0;
 
-	for (i = 0; i < ZXR_MICEQ_BANDS; i++) {
-		enum zxr_infx_control id = ZXR_INFX_MICEQ_BAND0 + i;
+	for (i = 0; i < Z_MICEQ_BANDS; i++) {
+		enum z_infx_control id = Z_INFX_MICEQ_BAND0 + i;
 
@@ -166,4 +166,4 @@ static int zxr_miceq_apply(struct creative_chip *chip, const s16 *next,
 			continue;
-		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE,
-					    ZXR_CV_MICEQ_BAND0 + i,
+		err = err ?: zxr_effect_scp(chip, Z_CV_MODULE,
+					    Z_CV_MICEQ_BAND0 + i,
 					    z_fx_f32(next[id], 10));
@@ -171,3 +171,3 @@ static int zxr_miceq_apply(struct creative_chip *chip, const s16 *next,
 	if (!err && enable)
-		err = zxr_voice_switch(chip, ZXR_CV_MICEQ, true);
+		err = zxr_voice_switch(chip, Z_CV_MICEQ, true);
 	return err;
@@ -186,10 +186,10 @@ static int zxr_program_voice(struct creative_chip *chip, const s16 *next,
 	if (!old) {
-		err = zxr_effect_scp(chip, ZXR_CV_MODULE, 0x0b, creative_int_f32(400));
-		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, 0x0c, creative_int_f32(1400));
-		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, 0x0d, creative_int_f32(2000));
-		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, 0x0e, 0x3f800000);
-		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, 0x0f, 0x3f800000);
-		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, 0x10, 0x3f800000);
-		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, 0x11, 0);
-		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, 0x12, 0);
+		err = zxr_effect_scp(chip, Z_CV_MODULE, 0x0b, creative_int_f32(400));
+		err = err ?: zxr_effect_scp(chip, Z_CV_MODULE, 0x0c, creative_int_f32(1400));
+		err = err ?: zxr_effect_scp(chip, Z_CV_MODULE, 0x0d, creative_int_f32(2000));
+		err = err ?: zxr_effect_scp(chip, Z_CV_MODULE, 0x0e, 0x3f800000);
+		err = err ?: zxr_effect_scp(chip, Z_CV_MODULE, 0x0f, 0x3f800000);
+		err = err ?: zxr_effect_scp(chip, Z_CV_MODULE, 0x10, 0x3f800000);
+		err = err ?: zxr_effect_scp(chip, Z_CV_MODULE, 0x11, 0);
+		err = err ?: zxr_effect_scp(chip, Z_CV_MODULE, 0x12, 0);
 		if (err)
@@ -199,25 +199,25 @@ static int zxr_program_voice(struct creative_chip *chip, const s16 *next,
 	err = zxr_voice_morph(chip, next, old);
-	if (zxr_voice_param_changed(old, next, ZXR_INFX_NR, ZXR_INFX_NR_LEVEL))
-		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, ZXR_CV_NR_LEVEL,
-					   z_fx_f32(next[ZXR_INFX_NR_LEVEL], 100));
-	if (zxr_voice_changed(old, next, ZXR_INFX_NR)) {
-		err = err ?: zxr_voice_switch(chip, ZXR_CV_NR, next[ZXR_INFX_NR]);
+	if (zxr_voice_param_changed(old, next, Z_INFX_NR, Z_INFX_NR_LEVEL))
+		err = err ?: zxr_effect_scp(chip, Z_CV_MODULE, Z_CV_NR_LEVEL,
+					   z_fx_f32(next[Z_INFX_NR_LEVEL], 100));
+	if (zxr_voice_changed(old, next, Z_INFX_NR)) {
+		err = err ?: zxr_voice_switch(chip, Z_CV_NR, next[Z_INFX_NR]);
 		err = err ?: zxr_effect_scp(chip, 0x47, 0x00,
-					   next[ZXR_INFX_NR] ? 0x3f800000 : 0);
+					   next[Z_INFX_NR] ? 0x3f800000 : 0);
 	}
-	if (zxr_voice_changed(old, next, ZXR_INFX_AEC))
-		err = err ?: zxr_voice_switch(chip, ZXR_CV_AEC, next[ZXR_INFX_AEC]);
-	if (zxr_voice_param_changed(old, next, ZXR_INFX_SVM, ZXR_INFX_SVM_LEVEL))
-		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, ZXR_CV_SVM_LEVEL,
-					   z_fx_f32(next[ZXR_INFX_SVM_LEVEL], 100));
-	if (zxr_voice_changed(old, next, ZXR_INFX_SVM))
-		err = err ?: zxr_voice_switch(chip, ZXR_CV_SVM, next[ZXR_INFX_SVM]);
-	if (next[ZXR_INFX_FOCUS] && zxr_voice_changed(old, next, ZXR_INFX_FOCUS))
-		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, ZXR_CV_FOCUS_SETUP,
+	if (zxr_voice_changed(old, next, Z_INFX_AEC))
+		err = err ?: zxr_voice_switch(chip, Z_CV_AEC, next[Z_INFX_AEC]);
+	if (zxr_voice_param_changed(old, next, Z_INFX_SVM, Z_INFX_SVM_LEVEL))
+		err = err ?: zxr_effect_scp(chip, Z_CV_MODULE, Z_CV_SVM_LEVEL,
+					   z_fx_f32(next[Z_INFX_SVM_LEVEL], 100));
+	if (zxr_voice_changed(old, next, Z_INFX_SVM))
+		err = err ?: zxr_voice_switch(chip, Z_CV_SVM, next[Z_INFX_SVM]);
+	if (next[Z_INFX_FOCUS] && zxr_voice_changed(old, next, Z_INFX_FOCUS))
+		err = err ?: zxr_effect_scp(chip, Z_CV_MODULE, Z_CV_FOCUS_SETUP,
 					   0x3d4ccccd); /* Windows' 0.05 */
-	if (zxr_voice_param_changed(old, next, ZXR_INFX_FOCUS, ZXR_INFX_FOCUS_WIDTH))
-		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, ZXR_CV_FOCUS_WIDTH,
-					   creative_int_f32(next[ZXR_INFX_FOCUS_WIDTH]));
-	if (zxr_voice_changed(old, next, ZXR_INFX_FOCUS))
-		err = err ?: zxr_voice_switch(chip, ZXR_CV_FOCUS, next[ZXR_INFX_FOCUS]);
+	if (zxr_voice_param_changed(old, next, Z_INFX_FOCUS, Z_INFX_FOCUS_WIDTH))
+		err = err ?: zxr_effect_scp(chip, Z_CV_MODULE, Z_CV_FOCUS_WIDTH,
+					   creative_int_f32(next[Z_INFX_FOCUS_WIDTH]));
+	if (zxr_voice_changed(old, next, Z_INFX_FOCUS))
+		err = err ?: zxr_voice_switch(chip, Z_CV_FOCUS, next[Z_INFX_FOCUS]);
 	if (z_fx_profile(chip)->mic_eq)
@@ -229,4 +229,4 @@ static bool zxr_infx_reroute(const s16 *old, const s16 *next)
 {
-	return zxr_voice_changed(old, next, ZXR_INFX_MASTER) ||
-	       zxr_voice_changed(old, next, ZXR_INFX_FOCUS);
+	return zxr_voice_changed(old, next, Z_INFX_MASTER) ||
+	       zxr_voice_changed(old, next, Z_INFX_FOCUS);
 }
@@ -237,3 +237,3 @@ static int zxr_switch_infx(struct creative_chip *chip, const s16 *next,
 {
-	static const s16 off[ZXR_INFX_COUNT];
+	static const s16 off[Z_INFX_COUNT];
 	int err;
@@ -241,3 +241,3 @@ static int zxr_switch_infx(struct creative_chip *chip, const s16 *next,
 	if (!zxr_infx_reroute(old, next))
-		return next[ZXR_INFX_MASTER] ? zxr_program_voice(chip, next, old) : 0;
+		return next[Z_INFX_MASTER] ? zxr_program_voice(chip, next, old) : 0;
 
@@ -247,5 +247,5 @@ static int zxr_switch_infx(struct creative_chip *chip, const s16 *next,
 		return err;
-	if (next[ZXR_INFX_MASTER]) {
-		err = zxr_enable_infx(chip, next[ZXR_INFX_FOCUS],
-				      !old || old[ZXR_INFX_MASTER]);
+	if (next[Z_INFX_MASTER]) {
+		err = zxr_enable_infx(chip, next[Z_INFX_FOCUS],
+				      !old || old[Z_INFX_MASTER]);
 		err = err ?: zxr_program_voice(chip, next, off);
@@ -259,5 +259,5 @@ static int zxr_switch_infx(struct creative_chip *chip, const s16 *next,
 static int zxr_apply_infx(struct creative_chip *chip,
-			  const struct zxr_infx_state *requested, u8 binding)
+			  const struct z_infx_state *requested, u8 binding)
 {
-	struct zxr_infx_state next = *requested, previous = { };
+	struct z_infx_state next = *requested, previous = { };
 	const s16 *old = NULL;
@@ -269,11 +269,11 @@ static int zxr_apply_infx(struct creative_chip *chip,
 		return 0;
-	if (!next.value[ZXR_INFX_MASTER]) {
-		next.value[ZXR_INFX_NR] = 0;
-		next.value[ZXR_INFX_AEC] = 0;
-		next.value[ZXR_INFX_SVM] = 0;
-		next.value[ZXR_INFX_FOCUS] = 0;
+	if (!next.value[Z_INFX_MASTER]) {
+		next.value[Z_INFX_NR] = 0;
+		next.value[Z_INFX_AEC] = 0;
+		next.value[Z_INFX_SVM] = 0;
+		next.value[Z_INFX_FOCUS] = 0;
 		/* The VIP voice processor, Mic EQ included, is bypassed. */
-		next.value[ZXR_INFX_MICEQ] = 0;
+		next.value[Z_INFX_MICEQ] = 0;
 		/* Windows can route Voice Morph with Voice Clarity off. */
-		next.value[ZXR_INFX_MASTER] = next.value[ZXR_INFX_MORPH];
+		next.value[Z_INFX_MASTER] = next.value[Z_INFX_MORPH];
 	}
@@ -300,15 +300,15 @@ static int zxr_apply_infx(struct creative_chip *chip,
 	zxr_route_valid(chip, true);
-	if (zxr_voice_changed(old, next.value, ZXR_INFX_MASTER))
+	if (zxr_voice_changed(old, next.value, Z_INFX_MASTER))
 		dev_info(chip->dev, "%s: InFX %s (ADC stream/channel %#x)\n",
 			 z_fx_tag(chip),
-			 next.value[ZXR_INFX_MASTER] ? "enabled" : "disabled",
+			 next.value[Z_INFX_MASTER] ? "enabled" : "disabled",
 			 binding);
-	if (zxr_voice_changed(old, next.value, ZXR_INFX_NR))
+	if (zxr_voice_changed(old, next.value, Z_INFX_NR))
 		dev_info(chip->dev, "%s: Noise Reduction %s (level %u%%)\n",
 			 z_fx_tag(chip),
-			 next.value[ZXR_INFX_NR] ? "enabled" : "disabled",
-			 next.value[ZXR_INFX_NR_LEVEL]);
-	if (zxr_voice_changed(old, next.value, ZXR_INFX_MICEQ))
+			 next.value[Z_INFX_NR] ? "enabled" : "disabled",
+			 next.value[Z_INFX_NR_LEVEL]);
+	if (zxr_voice_changed(old, next.value, Z_INFX_MICEQ))
 		dev_info(chip->dev, "%s: Mic EQ %s\n", z_fx_tag(chip),
-			 next.value[ZXR_INFX_MICEQ] ? "enabled" : "disabled");
+			 next.value[Z_INFX_MICEQ] ? "enabled" : "disabled");
 	return 0;
@@ -316,3 +316,3 @@ static int zxr_apply_infx(struct creative_chip *chip,
 
-static void zxr_infx_range(enum zxr_infx_control id, int *min, int *max)
+static void zxr_infx_range(enum z_infx_control id, int *min, int *max)
 {
@@ -320,7 +320,7 @@ static void zxr_infx_range(enum zxr_infx_control id, int *min, int *max)
 	switch (id) {
-	case ZXR_INFX_NR_LEVEL:
-	case ZXR_INFX_SVM_LEVEL:
+	case Z_INFX_NR_LEVEL:
+	case Z_INFX_SVM_LEVEL:
 		*max = 100;
 		break;
-	case ZXR_INFX_FOCUS_WIDTH:
+	case Z_INFX_FOCUS_WIDTH:
 		*min = 20;
@@ -328,7 +328,7 @@ static void zxr_infx_range(enum zxr_infx_control id, int *min, int *max)
 		break;
-	case ZXR_INFX_MICEQ_BAND0 ... ZXR_INFX_MICEQ_BAND7:
-		*min = ZXR_MICEQ_GAIN_MIN;
-		*max = ZXR_MICEQ_GAIN_MAX;
+	case Z_INFX_MICEQ_BAND0 ... Z_INFX_MICEQ_BAND7:
+		*min = Z_MICEQ_GAIN_MIN;
+		*max = Z_MICEQ_GAIN_MAX;
 		break;
-	case ZXR_INFX_MORPH_PRESET: {
+	case Z_INFX_MORPH_PRESET: {
 		unsigned int count;
@@ -351,3 +351,3 @@ static int zxr_infx_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *info
 
-	if (kc->private_value == ZXR_INFX_MORPH_PRESET) {
+	if (kc->private_value == Z_INFX_MORPH_PRESET) {
 		presets = creative_voicefx_presets(&count);
@@ -375,3 +375,3 @@ static int zxr_infx_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	enum zxr_infx_control id = kc->private_value;
+	enum z_infx_control id = kc->private_value;
 	s16 value;
@@ -381,3 +381,3 @@ static int zxr_infx_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 	mutex_unlock(&chip->z.mutex);
-	if (id == ZXR_INFX_MORPH_PRESET)
+	if (id == Z_INFX_MORPH_PRESET)
 		val->value.enumerated.item[0] = value;
@@ -391,4 +391,4 @@ static int zxr_infx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	enum zxr_infx_control id = kc->private_value;
-	struct zxr_infx_state requested;
+	enum z_infx_control id = kc->private_value;
+	struct z_infx_state requested;
 	int min, max;
@@ -399,3 +399,3 @@ static int zxr_infx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 
-	if (id == ZXR_INFX_MORPH_PRESET)
+	if (id == Z_INFX_MORPH_PRESET)
 		value = val->value.enumerated.item[0];
@@ -417,3 +417,3 @@ static int zxr_infx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 		err = zxr_log_codec_power(chip, "infx-control", true);
-		err = err ?: zxr_read(chip, ZXR_MAIN_CAD, ZXR_ADC,
+		err = err ?: zxr_read(chip, Z_MAIN_CAD, ZXR_ADC,
 				       AC_VERB_GET_CONV, 0, &binding);
@@ -423,4 +423,4 @@ static int zxr_infx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 		if (!binding && !chip->z.infx_valid)
-			binding = ZXR_CAPTURE_TAG << 4;
-		if (binding != (ZXR_CAPTURE_TAG << 4)) {
+			binding = Z_CAPTURE_TAG << 4;
+		if (binding != (Z_CAPTURE_TAG << 4)) {
 			zxr_route_valid(chip, false);
@@ -444,3 +444,3 @@ out:
 
-#define ZXR_INFX_CTL(_name, _id) {		\
+#define Z_INFX_CTL(_name, _id) {		\
 	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,	\
@@ -454,6 +454,6 @@ out:
 /* Mic EQ gains are tenths of a dB, so show the decoder the same scale. */
-static const DECLARE_TLV_DB_SCALE(zxr_miceq_tlv, ZXR_MICEQ_GAIN_MIN * 10,
+static const DECLARE_TLV_DB_SCALE(zxr_miceq_tlv, Z_MICEQ_GAIN_MIN * 10,
 				  10, 0);
 
-#define ZXR_INFX_DB_CTL(_name, _id) {		\
+#define Z_INFX_DB_CTL(_name, _id) {		\
 	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,	\
@@ -470,13 +470,13 @@ static const DECLARE_TLV_DB_SCALE(zxr_miceq_tlv, ZXR_MICEQ_GAIN_MIN * 10,
 static const struct snd_kcontrol_new zxr_infx_controls[] = {
-	ZXR_INFX_CTL("Enable InFX Capture Switch", ZXR_INFX_MASTER),
-	ZXR_INFX_CTL("Noise Reduction Capture Switch", ZXR_INFX_NR),
-	ZXR_INFX_CTL("Noise Reduction Capture Volume", ZXR_INFX_NR_LEVEL),
-	ZXR_INFX_CTL("Acoustic Echo Cancellation Capture Switch", ZXR_INFX_AEC),
-	ZXR_INFX_CTL("Mic Smart Volume Capture Switch", ZXR_INFX_SVM),
-	ZXR_INFX_CTL("Mic Smart Volume Capture Volume", ZXR_INFX_SVM_LEVEL),
-	ZXR_INFX_CTL("Voice Focus Capture Switch", ZXR_INFX_FOCUS),
-	ZXR_INFX_CTL("Voice Focus Capture Volume", ZXR_INFX_FOCUS_WIDTH),
-	ZXR_INFX_CTL("Voice Morphing Capture Switch", ZXR_INFX_MORPH),
+	Z_INFX_CTL("Enable InFX Capture Switch", Z_INFX_MASTER),
+	Z_INFX_CTL("Noise Reduction Capture Switch", Z_INFX_NR),
+	Z_INFX_CTL("Noise Reduction Capture Volume", Z_INFX_NR_LEVEL),
+	Z_INFX_CTL("Acoustic Echo Cancellation Capture Switch", Z_INFX_AEC),
+	Z_INFX_CTL("Mic Smart Volume Capture Switch", Z_INFX_SVM),
+	Z_INFX_CTL("Mic Smart Volume Capture Volume", Z_INFX_SVM_LEVEL),
+	Z_INFX_CTL("Voice Focus Capture Switch", Z_INFX_FOCUS),
+	Z_INFX_CTL("Voice Focus Capture Volume", Z_INFX_FOCUS_WIDTH),
+	Z_INFX_CTL("Voice Morphing Capture Switch", Z_INFX_MORPH),
 	/* A distinct mixer name keeps alsamixer from merging it with the switch. */
-	ZXR_INFX_CTL("Voice Morphing Preset Capture Enum", ZXR_INFX_MORPH_PRESET),
+	Z_INFX_CTL("Voice Morphing Preset Capture Enum", Z_INFX_MORPH_PRESET),
 	/*
@@ -488,15 +488,15 @@ static const struct snd_kcontrol_new zxr_infx_controls[] = {
 	 */
-	ZXR_INFX_CTL("Mic EQ Capture Switch", ZXR_INFX_MICEQ),
-	ZXR_INFX_DB_CTL("Mic EQ Band 0 Capture Volume", ZXR_INFX_MICEQ_BAND0),
-	ZXR_INFX_DB_CTL("Mic EQ Band 1 Capture Volume", ZXR_INFX_MICEQ_BAND1),
-	ZXR_INFX_DB_CTL("Mic EQ Band 2 Capture Volume", ZXR_INFX_MICEQ_BAND2),
-	ZXR_INFX_DB_CTL("Mic EQ Band 3 Capture Volume", ZXR_INFX_MICEQ_BAND3),
-	ZXR_INFX_DB_CTL("Mic EQ Band 4 Capture Volume", ZXR_INFX_MICEQ_BAND4),
-	ZXR_INFX_DB_CTL("Mic EQ Band 5 Capture Volume", ZXR_INFX_MICEQ_BAND5),
-	ZXR_INFX_DB_CTL("Mic EQ Band 6 Capture Volume", ZXR_INFX_MICEQ_BAND6),
-	ZXR_INFX_DB_CTL("Mic EQ Band 7 Capture Volume", ZXR_INFX_MICEQ_BAND7),
+	Z_INFX_CTL("Mic EQ Capture Switch", Z_INFX_MICEQ),
+	Z_INFX_DB_CTL("Mic EQ Band 0 Capture Volume", Z_INFX_MICEQ_BAND0),
+	Z_INFX_DB_CTL("Mic EQ Band 1 Capture Volume", Z_INFX_MICEQ_BAND1),
+	Z_INFX_DB_CTL("Mic EQ Band 2 Capture Volume", Z_INFX_MICEQ_BAND2),
+	Z_INFX_DB_CTL("Mic EQ Band 3 Capture Volume", Z_INFX_MICEQ_BAND3),
+	Z_INFX_DB_CTL("Mic EQ Band 4 Capture Volume", Z_INFX_MICEQ_BAND4),
+	Z_INFX_DB_CTL("Mic EQ Band 5 Capture Volume", Z_INFX_MICEQ_BAND5),
+	Z_INFX_DB_CTL("Mic EQ Band 6 Capture Volume", Z_INFX_MICEQ_BAND6),
+	Z_INFX_DB_CTL("Mic EQ Band 7 Capture Volume", Z_INFX_MICEQ_BAND7),
 };
 
-#undef ZXR_INFX_DB_CTL
-#undef ZXR_INFX_CTL
+#undef Z_INFX_DB_CTL
+#undef Z_INFX_CTL
 
@@ -511,5 +511,5 @@ static const struct snd_kcontrol_new zxr_infx_controls[] = {
 enum zxr_outfx_type {
-	ZXR_FX_SWITCH, ZXR_FX_PERCENT, ZXR_FX_MODE, ZXR_FX_XOVER,
-	ZXR_FX_DB, ZXR_FX_PRESET, ZXR_FX_SPKCFG, ZXR_FX_SPKLVL,
-	ZXR_FX_SPKDIST, ZXR_FX_REDIR_XOVER,
+	Z_FX_SWITCH, Z_FX_PERCENT, Z_FX_MODE, Z_FX_XOVER,
+	Z_FX_DB, Z_FX_PRESET, Z_FX_SPKCFG, Z_FX_SPKLVL,
+	Z_FX_SPKDIST, Z_FX_REDIR_XOVER,
 };
@@ -526,10 +526,10 @@ struct zxr_outfx_param {
  */
-#define ZXR_EQ_SWITCH 0x09
-#define ZXR_EQ_FIRST 0x0a
-#define ZXR_EQ_VALUES 11
+#define Z_EQ_SWITCH 0x09
+#define Z_EQ_FIRST 0x0a
+#define Z_EQ_VALUES 11
 /* Software controls above the last headphone effect request (0x19). */
-#define ZXR_SBX_MASTER 0x1a
-#define ZXR_EQ_PRESET (ZXR_SBX_MASTER + 1)
-#define ZXR_SPEAKER_CFG (ZXR_EQ_PRESET + 1)
-#define ZXR_SCOUT (ZXR_SPEAKER_CFG + 1)
+#define Z_SBX_MASTER 0x1a
+#define Z_EQ_PRESET (Z_SBX_MASTER + 1)
+#define Z_SPEAKER_CFG (Z_EQ_PRESET + 1)
+#define Z_SCOUT (Z_SPEAKER_CFG + 1)
 
@@ -549,22 +549,22 @@ struct zxr_outfx_param {
  */
-#define ZXR_SPK_CHANNELS	6
+#define Z_SPK_CHANNELS	6
 /* Windows always writes eight channel slots on the wire (side pair = 0). */
-#define ZXR_SPK_WIRE_CHANNELS	8
-#define ZXR_SOUND_CM_S		34029	/* cm/s */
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
+#define Z_SPK_WIRE_CHANNELS	8
+#define Z_SOUND_CM_S		34029	/* cm/s */
+#define Z_SPK_DELAY_US	220	/* ZxR firmware default, center/LFE/rear */
+#define Z_SPK_LVL_MIN		(-12)	/* dB */
+#define Z_SPK_LVL_MAX		12
+#define Z_SPK_DIST_MAX	500	/* cm */
+#define Z_SPK_XOVER_MIN	10	/* Hz, upstream float_xbass_xover_lookup */
+#define Z_SPK_XOVER_MAX	1000
+#define Z_SPK_XOVER_STEP	10
+#define Z_SPK_XOVER_DEF	80	/* Windows Gaming/Bass profile and cold boot */
+#define Z_SPK_LEVEL_FIRST	(Z_SCOUT + 1)
+#define Z_SPK_DIST_FIRST	(Z_SPK_LEVEL_FIRST + Z_SPK_CHANNELS)
+#define Z_SPK_REDIRECT	(Z_SPK_DIST_FIRST + Z_SPK_CHANNELS)
+#define Z_SPK_XOVER		(Z_SPK_REDIRECT + 1)
+#define Z_SPK_FULL_FRONT	(Z_SPK_XOVER + 1)
+#define Z_SPK_FULL_REAR	(Z_SPK_FULL_FRONT + 1)
+#define Z_SPK_SUB_BOOST	(Z_SPK_FULL_REAR + 1)
+#define Z_SPK_EQ		(Z_SPK_SUB_BOOST + 1)
 /*
@@ -578,9 +578,9 @@ struct zxr_outfx_param {
  */
-#define ZXR_SPK_POLARITY_FIRST	(ZXR_SPK_EQ + 1)
-#define ZXR_OUTFX_CONTROLS	(ZXR_SPK_POLARITY_FIRST + ZXR_SPK_CHANNELS)
+#define Z_SPK_POLARITY_FIRST	(Z_SPK_EQ + 1)
+#define Z_OUTFX_CONTROLS	(Z_SPK_POLARITY_FIRST + Z_SPK_CHANNELS)
 
 struct zxr_speaker_state {
-	s16 level[ZXR_SPK_CHANNELS];	/* dB, -12..+12 */
-	s16 distance[ZXR_SPK_CHANNELS];	/* cm above the firmware base delay */
-	s16 polarity[ZXR_SPK_CHANNELS];	/* 0 normal, 1 inverted */
+	s16 level[Z_SPK_CHANNELS];	/* dB, -12..+12 */
+	s16 distance[Z_SPK_CHANNELS];	/* cm above the firmware base delay */
+	s16 polarity[Z_SPK_CHANNELS];	/* 0 normal, 1 inverted */
 	s16 xover;			/* bass-redirect crossover, Hz */
@@ -593,3 +593,3 @@ struct zxr_outfx_state {
 	struct zxr_speaker_state spk;
-	s16 value[ZXR_SBX_MASTER + 1];
+	s16 value[Z_SBX_MASTER + 1];
 	s16 speaker_eq;			/* 0 = bypass, 1 = use the firmware EQ */
@@ -598,7 +598,7 @@ struct zxr_outfx_state {
 
-struct zxr_outfx {
+struct z_outfx {
 	struct zxr_outfx_state settings;
-	struct snd_kcontrol *bands[ZXR_EQ_VALUES];
+	struct snd_kcontrol *bands[Z_EQ_VALUES];
 	struct snd_kcontrol *preset;
-	struct snd_kcontrol *controls[ZXR_OUTFX_CONTROLS];
+	struct snd_kcontrol *controls[Z_OUTFX_CONTROLS];
 	bool scout;
@@ -609,3 +609,3 @@ struct zxr_outfx {
 	bool saved_eq_on;
-	s16 saved_eq[ZXR_EQ_VALUES];
+	s16 saved_eq[Z_EQ_VALUES];
 	/* Per-output X-Bass (0x96/17,18,19): Windows keeps separate sets. */
@@ -616,47 +616,47 @@ struct zxr_outfx {
 static const struct zxr_outfx_param zxr_outfx_params[] = {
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
+	[0x00] = { "FX Surround Switch", Z_FX_SWITCH, 0, 1 },
+	[0x01] = { "FX Surround Volume", Z_FX_PERCENT, 0x00, 67 },
+	[0x02] = { "FX Dialog Plus Switch", Z_FX_SWITCH },
+	[0x03] = { "FX Dialog Plus Volume", Z_FX_PERCENT, 0x02, 50 },
+	[0x04] = { "FX Smart Volume Switch", Z_FX_SWITCH, 0, 1 },
+	[0x05] = { "FX Smart Volume Volume", Z_FX_PERCENT, 0x04, 74 },
+	[0x06] = { "FX Smart Volume Mode", Z_FX_MODE, 0x04 },
+	[0x07] = { "FX Crystalizer Switch", Z_FX_SWITCH, 0, 1 },
+	[0x08] = { "FX Crystalizer Volume", Z_FX_PERCENT, 0x07, 65 },
+	[Z_EQ_SWITCH] = { "EQ Switch", Z_FX_SWITCH },
+	[0x0a] = { "EQ Pre-gain Volume", Z_FX_DB, Z_EQ_SWITCH },
+	[0x0b] = { "EQ 31Hz Volume", Z_FX_DB, Z_EQ_SWITCH },
+	[0x0c] = { "EQ 62Hz Volume", Z_FX_DB, Z_EQ_SWITCH },
+	[0x0d] = { "EQ 125Hz Volume", Z_FX_DB, Z_EQ_SWITCH },
+	[0x0e] = { "EQ 250Hz Volume", Z_FX_DB, Z_EQ_SWITCH },
+	[0x0f] = { "EQ 500Hz Volume", Z_FX_DB, Z_EQ_SWITCH },
+	[0x10] = { "EQ 1kHz Volume", Z_FX_DB, Z_EQ_SWITCH },
+	[0x11] = { "EQ 2kHz Volume", Z_FX_DB, Z_EQ_SWITCH },
+	[0x12] = { "EQ 4kHz Volume", Z_FX_DB, Z_EQ_SWITCH },
+	[0x13] = { "EQ 8kHz Volume", Z_FX_DB, Z_EQ_SWITCH },
+	[0x14] = { "EQ 16kHz Volume", Z_FX_DB, Z_EQ_SWITCH },
+	[0x17] = { "FX Bass Crossover (10 Hz)", Z_FX_XOVER, 0x18, 8 },
+	[0x18] = { "FX Bass Switch", Z_FX_SWITCH, 0, 1 },
+	[0x19] = { "FX Bass Volume", Z_FX_PERCENT, 0x18, 10 },
+	[Z_SBX_MASTER] = { "SBX Switch", Z_FX_SWITCH },
+	[Z_EQ_PRESET] = { "EQ Preset", Z_FX_PRESET },
+	[Z_SPEAKER_CFG] = { "Speaker Config", Z_FX_SPKCFG },
+	[Z_SCOUT] = { "Scout Mode", Z_FX_SWITCH },
 	/* Speaker tuning (speakers output only; see zxr_speaker_tuning). */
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
+	[Z_SPK_LEVEL_FIRST + 0] = { "Speaker Level Front L Volume", Z_FX_SPKLVL },
+	[Z_SPK_LEVEL_FIRST + 1] = { "Speaker Level Front R Volume", Z_FX_SPKLVL },
+	[Z_SPK_LEVEL_FIRST + 2] = { "Speaker Level Center Volume", Z_FX_SPKLVL },
+	[Z_SPK_LEVEL_FIRST + 3] = { "Speaker Level Sub Volume", Z_FX_SPKLVL },
+	[Z_SPK_LEVEL_FIRST + 4] = { "Speaker Level Rear L Volume", Z_FX_SPKLVL },
+	[Z_SPK_LEVEL_FIRST + 5] = { "Speaker Level Rear R Volume", Z_FX_SPKLVL },
+	[Z_SPK_DIST_FIRST + 0] = { "Speaker Distance Front L", Z_FX_SPKDIST },
+	[Z_SPK_DIST_FIRST + 1] = { "Speaker Distance Front R", Z_FX_SPKDIST },
+	[Z_SPK_DIST_FIRST + 2] = { "Speaker Distance Center", Z_FX_SPKDIST },
+	[Z_SPK_DIST_FIRST + 3] = { "Speaker Distance Sub", Z_FX_SPKDIST },
+	[Z_SPK_DIST_FIRST + 4] = { "Speaker Distance Rear L", Z_FX_SPKDIST },
+	[Z_SPK_DIST_FIRST + 5] = { "Speaker Distance Rear R", Z_FX_SPKDIST },
+	[Z_SPK_REDIRECT] = { "Bass Redirect Switch", Z_FX_SWITCH },
+	[Z_SPK_XOVER] = { "Bass Redirect Crossover", Z_FX_REDIR_XOVER },
+	[Z_SPK_FULL_FRONT] = { "Full-Range Front Speakers", Z_FX_SWITCH },
+	[Z_SPK_FULL_REAR] = { "Full-Range Rear Speakers", Z_FX_SWITCH },
 	/*
@@ -668,3 +668,3 @@ static const struct zxr_outfx_param zxr_outfx_params[] = {
 	 */
-	[ZXR_SPK_SUB_BOOST] = { "Bass Redirect Sub Boost Switch", ZXR_FX_SWITCH },
+	[Z_SPK_SUB_BOOST] = { "Bass Redirect Sub Boost Switch", Z_FX_SWITCH },
 	/*
@@ -678,3 +678,3 @@ static const struct zxr_outfx_param zxr_outfx_params[] = {
 	 */
-	[ZXR_SPK_EQ] = { "Speaker EQ Switch", ZXR_FX_SWITCH },
+	[Z_SPK_EQ] = { "Speaker EQ Switch", Z_FX_SWITCH },
 	/*
@@ -683,14 +683,14 @@ static const struct zxr_outfx_param zxr_outfx_params[] = {
 	 */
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
+	[Z_SPK_POLARITY_FIRST + 0] = {
+		"Speaker Polarity Invert Front L Switch", Z_FX_SWITCH },
+	[Z_SPK_POLARITY_FIRST + 1] = {
+		"Speaker Polarity Invert Front R Switch", Z_FX_SWITCH },
+	[Z_SPK_POLARITY_FIRST + 2] = {
+		"Speaker Polarity Invert Center Switch", Z_FX_SWITCH },
+	[Z_SPK_POLARITY_FIRST + 3] = {
+		"Speaker Polarity Invert Sub Switch", Z_FX_SWITCH },
+	[Z_SPK_POLARITY_FIRST + 4] = {
+		"Speaker Polarity Invert Rear L Switch", Z_FX_SWITCH },
+	[Z_SPK_POLARITY_FIRST + 5] = {
+		"Speaker Polarity Invert Rear R Switch", Z_FX_SWITCH },
 };
@@ -698,3 +698,3 @@ static const struct zxr_outfx_param zxr_outfx_params[] = {
 /* Scout Mode's curve, in tenths of a dB. */
-static const s16 zxr_eq_scout[ZXR_EQ_VALUES] = {
+static const s16 zxr_eq_scout[Z_EQ_VALUES] = {
 	0, 20, 30, 30, -20, -20, 0, 30, 40, 30, 20
@@ -706,9 +706,9 @@ static const char * const zxr_spk_names[] = { "2.0", "2.1", "4.0", "4.1", "5.1"
 static const u32 zxr_spk_cfgs[] = { 1, 2, 5, 6, 8 };
-static_assert(ARRAY_SIZE(zxr_spk_names) == ZXR_SPK_COUNT);
-static_assert(ARRAY_SIZE(zxr_spk_cfgs) == ZXR_SPK_COUNT);
+static_assert(ARRAY_SIZE(zxr_spk_names) == Z_SPK_COUNT);
+static_assert(ARRAY_SIZE(zxr_spk_cfgs) == Z_SPK_COUNT);
 static const DECLARE_TLV_DB_SCALE(zxr_eq_tlv, -1200, 10, 0);
-static const DECLARE_TLV_DB_SCALE(zxr_spk_tlv, ZXR_SPK_LVL_MIN * 100, 100, 0);
+static const DECLARE_TLV_DB_SCALE(zxr_spk_tlv, Z_SPK_LVL_MIN * 100, 100, 0);
 
 /* The Z-series curves used by Linux ca0132, in tenths of a dB. */
-static const s16 zxr_eq_curves[][ZXR_EQ_VALUES] = {
+static const s16 zxr_eq_curves[][Z_EQ_VALUES] = {
 	{ 0 },						/* Flat */
@@ -733,13 +733,13 @@ static const struct {
 } zxr_outfx_ranges[] = {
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
+	[Z_FX_SWITCH]  = { 0, 1 },
+	[Z_FX_PERCENT] = { 0, 100 },
+	[Z_FX_MODE]    = { 0, ARRAY_SIZE(zxr_sv_modes) - 1 },
+	[Z_FX_XOVER]   = { 1, 100 },
+	[Z_FX_DB]      = { -120, 120 },
+	[Z_FX_PRESET]  = { 0, ARRAY_SIZE(zxr_eq_curves) },
+	[Z_FX_SPKCFG]  = { 0, Z_SPK_COUNT - 1 },
+	[Z_FX_SPKLVL]  = { Z_SPK_LVL_MIN, Z_SPK_LVL_MAX, 1 },
+	[Z_FX_SPKDIST] = { 0, Z_SPK_DIST_MAX, 1 },
+	[Z_FX_REDIR_XOVER] = { Z_SPK_XOVER_MIN, Z_SPK_XOVER_MAX,
+				 Z_SPK_XOVER_STEP },
 };
@@ -749,3 +749,3 @@ static int zxr_outfx_init(struct creative_chip *chip)
 	const struct z_fx_profile *p = z_fx_profile(chip);
-	struct zxr_outfx *fx;
+	struct z_outfx *fx;
 	unsigned int i;
@@ -775,4 +775,4 @@ static int zxr_outfx_init(struct creative_chip *chip)
 	fx->settings.spk.full_range[1] = 0;
-	chip->z.speaker_cfg = p->outfx_spk_cfg < ZXR_SPK_COUNT ?
-			      p->outfx_spk_cfg : ZXR_SPK_2_0;
+	chip->z.speaker_cfg = p->outfx_spk_cfg < Z_SPK_COUNT ?
+			      p->outfx_spk_cfg : Z_SPK_2_0;
 	/* Windows defaults: speakers 80 Hz/off/0.1, headphones 80 Hz/on/0.5. */
@@ -781,3 +781,3 @@ static int zxr_outfx_init(struct creative_chip *chip)
 	memcpy(&fx->settings.value[0x17],
-	       chip->z.output == ZXR_HEADPHONES ? fx->xbass_hp : fx->xbass_spk,
+	       chip->z.output == Z_OUTPUT_HEADPHONES ? fx->xbass_hp : fx->xbass_spk,
 	       sizeof(fx->xbass_hp));
@@ -792,3 +792,3 @@ static unsigned int zxr_eq_preset(const struct zxr_outfx_state *fx)
 	for (i = 0; i < ARRAY_SIZE(zxr_eq_curves); i++)
-		if (!memcmp(&fx->value[ZXR_EQ_FIRST], zxr_eq_curves[i],
+		if (!memcmp(&fx->value[Z_EQ_FIRST], zxr_eq_curves[i],
 			    sizeof(zxr_eq_curves[i])))
@@ -800,3 +800,3 @@ static bool zxr_outfx_on(const struct zxr_outfx_state *fx, unsigned int id)
 {
-	return fx->value[id] && (id == ZXR_EQ_SWITCH || fx->value[ZXR_SBX_MASTER]);
+	return fx->value[id] && (id == Z_EQ_SWITCH || fx->value[Z_SBX_MASTER]);
 }
@@ -809,6 +809,6 @@ static bool zxr_outfx_on(const struct zxr_outfx_state *fx, unsigned int id)
  */
-static void zxr_outfx_xbass_swap(struct creative_chip *chip, enum zxr_output from,
-			  enum zxr_output to)
+static void zxr_outfx_xbass_swap(struct creative_chip *chip, enum z_output from,
+			  enum z_output to)
 {
-	struct zxr_outfx *out;
+	struct z_outfx *out;
 	struct zxr_outfx_state *fx;
@@ -819,6 +819,6 @@ static void zxr_outfx_xbass_swap(struct creative_chip *chip, enum zxr_output fro
 	fx = &out->settings;
-	if (from == ZXR_HEADPHONES && to != ZXR_HEADPHONES) {
+	if (from == Z_OUTPUT_HEADPHONES && to != Z_OUTPUT_HEADPHONES) {
 		memcpy(out->xbass_hp, &fx->value[0x17], sizeof(out->xbass_hp));
 		memcpy(&fx->value[0x17], out->xbass_spk, sizeof(out->xbass_spk));
-	} else if (from != ZXR_HEADPHONES && to == ZXR_HEADPHONES) {
+	} else if (from != Z_OUTPUT_HEADPHONES && to == Z_OUTPUT_HEADPHONES) {
 		memcpy(out->xbass_spk, &fx->value[0x17], sizeof(out->xbass_spk));
@@ -853,5 +853,5 @@ static int zxr_speaker_config(struct creative_chip *chip, bool sbx)
 
-	if (cfg >= ZXR_SPK_COUNT)
-		cfg = ZXR_SPK_2_0;
-	if (cfg == ZXR_SPK_2_0 && !sbx)
+	if (cfg >= Z_SPK_COUNT)
+		cfg = Z_SPK_2_0;
+	if (cfg == Z_SPK_2_0 && !sbx)
 		return zxr_scp(chip, 0x80, 0x04, z_fx_f32(8, 1));
@@ -868,3 +868,3 @@ static int zxr_headphone_config(struct creative_chip *chip)
 	const struct zxr_outfx_state *fx = &chip->z.outfx->settings;
-	bool virt = fx->value[ZXR_SBX_MASTER];
+	bool virt = fx->value[Z_SBX_MASTER];
 
@@ -878,3 +878,3 @@ static bool zxr_spk_has_lfe(unsigned int cfg)
 {
-	return cfg == ZXR_SPK_2_1 || cfg == ZXR_SPK_4_1 || cfg == ZXR_SPK_5_1;
+	return cfg == Z_SPK_2_1 || cfg == Z_SPK_4_1 || cfg == Z_SPK_5_1;
 }
@@ -895,7 +895,7 @@ static u32 zxr_spk_delay_val(struct creative_chip *chip,
 	else if (i >= 2)
-		base_us = ZXR_SPK_DELAY_US;
+		base_us = Z_SPK_DELAY_US;
 
 	return z_fx_f32(spk->distance[i] * 10000 +
-			ZXR_SOUND_CM_S * base_us / 100,
-			ZXR_SOUND_CM_S * 10000U);
+			Z_SOUND_CM_S * base_us / 100,
+			Z_SOUND_CM_S * 10000U);
 }
@@ -933,4 +933,4 @@ static int zxr_speaker_tuning(struct creative_chip *chip,
 		return -ENODEV;
-	if (cfg >= ZXR_SPK_COUNT)
-		cfg = ZXR_SPK_2_0;
+	if (cfg >= Z_SPK_COUNT)
+		cfg = Z_SPK_2_0;
 	lfe = zxr_spk_has_lfe(cfg);
@@ -942,3 +942,3 @@ static int zxr_speaker_tuning(struct creative_chip *chip,
 	 */
-	for (i = 0; i < ZXR_SPK_CHANNELS; i++) {
+	for (i = 0; i < Z_SPK_CHANNELS; i++) {
 		err = zxr_effect_scp(chip, 0x96, 0x21 + i,
@@ -948,3 +948,3 @@ static int zxr_speaker_tuning(struct creative_chip *chip,
 	}
-	for (i = 0; i < ZXR_SPK_CHANNELS; i++) {
+	for (i = 0; i < Z_SPK_CHANNELS; i++) {
 		err = zxr_effect_scp(chip, 0x96, 0x29 + i,
@@ -954,3 +954,3 @@ static int zxr_speaker_tuning(struct creative_chip *chip,
 	}
-	for (i = 0; i < ZXR_SPK_CHANNELS; i++) {
+	for (i = 0; i < Z_SPK_CHANNELS; i++) {
 		err = zxr_effect_scp(chip, 0x96, 0x31 + i,
@@ -1010,3 +1010,3 @@ static int zxr_headphone_tuning(struct creative_chip *chip)
 
-	for (ch = 0; ch < ZXR_SPK_WIRE_CHANNELS; ch++) {
+	for (ch = 0; ch < Z_SPK_WIRE_CHANNELS; ch++) {
 		err = zxr_effect_scp(chip, 0x96, 0x21 + ch, 0);
@@ -1042,3 +1042,3 @@ static int zxr_speaker_ctl_apply(struct creative_chip *chip)
  */
-static void zxr_outfx_scout_set(struct zxr_outfx *out, bool on)
+static void zxr_outfx_scout_set(struct z_outfx *out, bool on)
 {
@@ -1050,4 +1050,4 @@ static void zxr_outfx_scout_set(struct zxr_outfx *out, bool on)
 		out->saved_sv_mode = fx->value[0x06];
-		out->saved_eq_on = fx->value[ZXR_EQ_SWITCH];
-		memcpy(out->saved_eq, &fx->value[ZXR_EQ_FIRST],
+		out->saved_eq_on = fx->value[Z_EQ_SWITCH];
+		memcpy(out->saved_eq, &fx->value[Z_EQ_FIRST],
 		       sizeof(out->saved_eq));
@@ -1055,4 +1055,4 @@ static void zxr_outfx_scout_set(struct zxr_outfx *out, bool on)
 		fx->value[0x06] = 0;
-		fx->value[ZXR_EQ_SWITCH] = 1;
-		memcpy(&fx->value[ZXR_EQ_FIRST], zxr_eq_scout,
+		fx->value[Z_EQ_SWITCH] = 1;
+		memcpy(&fx->value[Z_EQ_FIRST], zxr_eq_scout,
 		       sizeof(zxr_eq_scout));
@@ -1062,4 +1062,4 @@ static void zxr_outfx_scout_set(struct zxr_outfx *out, bool on)
 		fx->value[0x06] = out->saved_sv_mode;
-		fx->value[ZXR_EQ_SWITCH] = out->saved_eq_on;
-		memcpy(&fx->value[ZXR_EQ_FIRST], out->saved_eq,
+		fx->value[Z_EQ_SWITCH] = out->saved_eq_on;
+		memcpy(&fx->value[Z_EQ_FIRST], out->saved_eq,
 		       sizeof(out->saved_eq));
@@ -1073,3 +1073,3 @@ static void zxr_outfx_notify_others(struct creative_chip *chip,
 {
-	struct zxr_outfx *out = chip->z.outfx;
+	struct z_outfx *out = chip->z.outfx;
 	unsigned int i;
@@ -1090,6 +1090,6 @@ static int zxr_outfx_switches(struct creative_chip *chip,
 
-	for (i = 0; i < ZXR_SBX_MASTER; i++) {
+	for (i = 0; i < Z_SBX_MASTER; i++) {
 		bool on;
 
-		if (!zxr_outfx_params[i].name || zxr_outfx_params[i].type != ZXR_FX_SWITCH)
+		if (!zxr_outfx_params[i].name || zxr_outfx_params[i].type != Z_FX_SWITCH)
 			continue;
@@ -1122,6 +1122,6 @@ static int zxr_outfx_apply(struct creative_chip *chip,
 
-	if (!old || old->value[ZXR_SBX_MASTER] !=
-		     next->value[ZXR_SBX_MASTER]) {
+	if (!old || old->value[Z_SBX_MASTER] !=
+		     next->value[Z_SBX_MASTER]) {
 		err = speakers ?
-			zxr_speaker_config(chip, next->value[ZXR_SBX_MASTER]) :
+			zxr_speaker_config(chip, next->value[Z_SBX_MASTER]) :
 			zxr_headphone_config(chip);
@@ -1156,3 +1156,3 @@ static int zxr_outfx_apply(struct creative_chip *chip,
 
-	for (i = 0; i < ZXR_SBX_MASTER; i++) {
+	for (i = 0; i < Z_SBX_MASTER; i++) {
 		const struct zxr_outfx_param *p = &zxr_outfx_params[i];
@@ -1161,3 +1161,3 @@ static int zxr_outfx_apply(struct creative_chip *chip,
 
-		if (!p->name || p->type == ZXR_FX_SWITCH ||
+		if (!p->name || p->type == Z_FX_SWITCH ||
 		    !zxr_outfx_on(next, p->gate))
@@ -1167,7 +1167,7 @@ static int zxr_outfx_apply(struct creative_chip *chip,
 			continue;
-		if (p->type == ZXR_FX_PERCENT)
+		if (p->type == Z_FX_PERCENT)
 			scale = 100;
-		else if (p->type == ZXR_FX_DB)
+		else if (p->type == Z_FX_DB)
 			scale = 10;
-		else if (p->type == ZXR_FX_XOVER)
+		else if (p->type == Z_FX_XOVER)
 			value *= 10;
@@ -1216,3 +1216,3 @@ static int zxr_spk_cfg_apply(struct creative_chip *chip)
 	err = err ?: zxr_speaker_config(chip,
-			chip->z.outfx->settings.value[ZXR_SBX_MASTER]);
+			chip->z.outfx->settings.value[Z_SBX_MASTER]);
 	err = err ?: zxr_speaker_tuning(chip, &chip->z.outfx->settings);
@@ -1229,3 +1229,3 @@ void creative_zxr_spk_follow(struct creative_chip *chip, unsigned int channels)
 {
-	struct zxr_outfx *out;
+	struct z_outfx *out;
 	struct snd_kcontrol *kc;
@@ -1240,9 +1240,9 @@ void creative_zxr_spk_follow(struct creative_chip *chip, unsigned int channels)
 	mutex_lock(&chip->z.mutex);
-	if (!chip->z.output_valid || chip->z.output == ZXR_DIRECT)
+	if (!chip->z.output_valid || chip->z.output == Z_OUTPUT_DIRECT)
 		goto out;
 	want = chip->z.speaker_cfg;
-	if (channels == 6 && chip->z.speaker_cfg <= ZXR_SPK_2_1)
-		want = ZXR_SPK_5_1;
-	else if (channels == 2 && chip->z.speaker_cfg == ZXR_SPK_5_1)
-		want = ZXR_SPK_2_1;
+	if (channels == 6 && chip->z.speaker_cfg <= Z_SPK_2_1)
+		want = Z_SPK_5_1;
+	else if (channels == 2 && chip->z.speaker_cfg == Z_SPK_5_1)
+		want = Z_SPK_2_1;
 	if (want == chip->z.speaker_cfg)
@@ -1251,3 +1251,3 @@ void creative_zxr_spk_follow(struct creative_chip *chip, unsigned int channels)
 	chip->z.speaker_cfg = want;
-	if (chip->z.output == ZXR_SPEAKERS) {
+	if (chip->z.output == Z_OUTPUT_SPEAKERS) {
 		err = zxr_spk_cfg_apply(chip);
@@ -1263,3 +1263,3 @@ void creative_zxr_spk_follow(struct creative_chip *chip, unsigned int channels)
 		 z_fx_tag(chip), zxr_spk_names[want], channels);
-	kc = out->controls[ZXR_SPEAKER_CFG];
+	kc = out->controls[Z_SPEAKER_CFG];
 	if (kc)
@@ -1274,9 +1274,9 @@ static int zxr_outfx_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui)
 
-	if (type == ZXR_FX_MODE)
+	if (type == Z_FX_MODE)
 		return snd_ctl_enum_info(ui, 1, ARRAY_SIZE(zxr_sv_modes), zxr_sv_modes);
-	if (type == ZXR_FX_PRESET)
+	if (type == Z_FX_PRESET)
 		return snd_ctl_enum_info(ui, 1, ARRAY_SIZE(zxr_eq_names), zxr_eq_names);
-	if (type == ZXR_FX_SPKCFG)
-		return snd_ctl_enum_info(ui, 1, ZXR_SPK_COUNT, zxr_spk_names);
-	if (type == ZXR_FX_SWITCH)
+	if (type == Z_FX_SPKCFG)
+		return snd_ctl_enum_info(ui, 1, Z_SPK_COUNT, zxr_spk_names);
+	if (type == Z_FX_SWITCH)
 		return snd_ctl_boolean_mono_info(kc, ui);
@@ -1298,33 +1298,33 @@ static int zxr_outfx_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 	mutex_lock(&chip->z.mutex);
-	if (id == ZXR_EQ_PRESET)
+	if (id == Z_EQ_PRESET)
 		val->value.enumerated.item[0] = zxr_eq_preset(fx);
-	else if (id == ZXR_SPEAKER_CFG)
+	else if (id == Z_SPEAKER_CFG)
 		val->value.enumerated.item[0] = chip->z.speaker_cfg;
-	else if (id == ZXR_SCOUT)
+	else if (id == Z_SCOUT)
 		val->value.integer.value[0] = chip->z.outfx->scout;
-	else if (id >= ZXR_SPK_LEVEL_FIRST &&
-		 id < ZXR_SPK_LEVEL_FIRST + ZXR_SPK_CHANNELS)
+	else if (id >= Z_SPK_LEVEL_FIRST &&
+		 id < Z_SPK_LEVEL_FIRST + Z_SPK_CHANNELS)
 		val->value.integer.value[0] =
-			fx->spk.level[id - ZXR_SPK_LEVEL_FIRST];
-	else if (id >= ZXR_SPK_DIST_FIRST &&
-		 id < ZXR_SPK_DIST_FIRST + ZXR_SPK_CHANNELS)
+			fx->spk.level[id - Z_SPK_LEVEL_FIRST];
+	else if (id >= Z_SPK_DIST_FIRST &&
+		 id < Z_SPK_DIST_FIRST + Z_SPK_CHANNELS)
 		val->value.integer.value[0] =
-			fx->spk.distance[id - ZXR_SPK_DIST_FIRST];
-	else if (id == ZXR_SPK_REDIRECT)
+			fx->spk.distance[id - Z_SPK_DIST_FIRST];
+	else if (id == Z_SPK_REDIRECT)
 		val->value.integer.value[0] = fx->spk.bass_redirect;
-	else if (id == ZXR_SPK_XOVER)
+	else if (id == Z_SPK_XOVER)
 		val->value.integer.value[0] = fx->spk.xover;
-	else if (id == ZXR_SPK_FULL_FRONT)
+	else if (id == Z_SPK_FULL_FRONT)
 		val->value.integer.value[0] = fx->spk.full_range[0];
-	else if (id == ZXR_SPK_FULL_REAR)
+	else if (id == Z_SPK_FULL_REAR)
 		val->value.integer.value[0] = fx->spk.full_range[1];
-	else if (id == ZXR_SPK_SUB_BOOST)
+	else if (id == Z_SPK_SUB_BOOST)
 		val->value.integer.value[0] = fx->spk.sub_boost;
-	else if (id >= ZXR_SPK_POLARITY_FIRST &&
-		 id < ZXR_SPK_POLARITY_FIRST + ZXR_SPK_CHANNELS)
+	else if (id >= Z_SPK_POLARITY_FIRST &&
+		 id < Z_SPK_POLARITY_FIRST + Z_SPK_CHANNELS)
 		val->value.integer.value[0] =
-			fx->spk.polarity[id - ZXR_SPK_POLARITY_FIRST];
-	else if (id == ZXR_SPK_EQ)
+			fx->spk.polarity[id - Z_SPK_POLARITY_FIRST];
+	else if (id == Z_SPK_EQ)
 		val->value.integer.value[0] = fx->speaker_eq;
-	else if (zxr_outfx_params[id].type == ZXR_FX_MODE)
+	else if (zxr_outfx_params[id].type == Z_FX_MODE)
 		val->value.enumerated.item[0] = fx->value[id];
@@ -1343,4 +1343,4 @@ static bool zxr_is_speaker_control(unsigned int id)
 {
-	return (id >= ZXR_SPK_LEVEL_FIRST && id <= ZXR_SPK_SUB_BOOST) ||
-	       (id >= ZXR_SPK_POLARITY_FIRST && id < ZXR_OUTFX_CONTROLS);
+	return (id >= Z_SPK_LEVEL_FIRST && id <= Z_SPK_SUB_BOOST) ||
+	       (id >= Z_SPK_POLARITY_FIRST && id < Z_OUTFX_CONTROLS);
 }
@@ -1351,23 +1351,23 @@ static int zxr_speaker_put_locked(struct creative_chip *chip, unsigned int id,
 	struct zxr_outfx_state *fx = &chip->z.outfx->settings;
-	bool speakers = chip->z.output == ZXR_SPEAKERS;
+	bool speakers = chip->z.output == Z_OUTPUT_SPEAKERS;
 	int err, recovery;
 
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
+	if (id >= Z_SPK_LEVEL_FIRST &&
+	    id < Z_SPK_LEVEL_FIRST + Z_SPK_CHANNELS)
+		fx->spk.level[id - Z_SPK_LEVEL_FIRST] = value;
+	else if (id >= Z_SPK_DIST_FIRST &&
+		 id < Z_SPK_DIST_FIRST + Z_SPK_CHANNELS)
+		fx->spk.distance[id - Z_SPK_DIST_FIRST] = value;
+	else if (id >= Z_SPK_POLARITY_FIRST &&
+		 id < Z_SPK_POLARITY_FIRST + Z_SPK_CHANNELS)
+		fx->spk.polarity[id - Z_SPK_POLARITY_FIRST] = !!value;
+	else if (id == Z_SPK_REDIRECT)
 		fx->spk.bass_redirect = !!value;
-	else if (id == ZXR_SPK_XOVER)
-		fx->spk.xover = rounddown(value, ZXR_SPK_XOVER_STEP);
-	else if (id == ZXR_SPK_FULL_FRONT)
+	else if (id == Z_SPK_XOVER)
+		fx->spk.xover = rounddown(value, Z_SPK_XOVER_STEP);
+	else if (id == Z_SPK_FULL_FRONT)
 		fx->spk.full_range[0] = !!value;
-	else if (id == ZXR_SPK_FULL_REAR)
+	else if (id == Z_SPK_FULL_REAR)
 		fx->spk.full_range[1] = !!value;
-	else if (id == ZXR_SPK_SUB_BOOST)
+	else if (id == Z_SPK_SUB_BOOST)
 		fx->spk.sub_boost = !!value;
@@ -1375,3 +1375,3 @@ static int zxr_speaker_put_locked(struct creative_chip *chip, unsigned int id,
 		return 0;
-	if (!speakers || chip->z.output == ZXR_DIRECT)
+	if (!speakers || chip->z.output == Z_OUTPUT_DIRECT)
 		return 1;
@@ -1405,3 +1405,3 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	struct zxr_outfx *out = chip->z.outfx;
+	struct z_outfx *out = chip->z.outfx;
 	struct zxr_outfx_state *fx = &out->settings, old;
@@ -1409,4 +1409,4 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 	enum zxr_outfx_type type = zxr_outfx_params[id].type;
-	long value = type == ZXR_FX_MODE || type == ZXR_FX_PRESET ||
-		     type == ZXR_FX_SPKCFG ?
+	long value = type == Z_FX_MODE || type == Z_FX_PRESET ||
+		     type == Z_FX_SPKCFG ?
 		     (long)val->value.enumerated.item[0] : val->value.integer.value[0];
@@ -1435,4 +1435,4 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 	old_scout = out->scout;
-	scout_change = id == ZXR_SCOUT;
-	if (id == ZXR_SPEAKER_CFG) {
+	scout_change = id == Z_SCOUT;
+	if (id == Z_SPEAKER_CFG) {
 		if (value == chip->z.speaker_cfg && !old.dirty)
@@ -1444,3 +1444,3 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 		 */
-		if (chip->z.output != ZXR_SPEAKERS)
+		if (chip->z.output != Z_OUTPUT_SPEAKERS)
 			goto notify;
@@ -1457,3 +1457,3 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 			recovery = recovery ?: zxr_speaker_config(chip,
-					old.value[ZXR_SBX_MASTER]);
+					old.value[Z_SBX_MASTER]);
 			recovery = recovery ?: zxr_speaker_tuning(chip, &old);
@@ -1474,3 +1474,3 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 	}
-	if (id == ZXR_SCOUT) {
+	if (id == Z_SCOUT) {
 		if (!!value == out->scout)
@@ -1478,8 +1478,8 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 		zxr_outfx_scout_set(out, !!value);
-	} else if (id == ZXR_EQ_PRESET) {
+	} else if (id == Z_EQ_PRESET) {
 		/* Restoring "Custom" must leave the saved band values intact. */
 		if (value < ARRAY_SIZE(zxr_eq_curves))
-			memcpy(&fx->value[ZXR_EQ_FIRST], zxr_eq_curves[value],
+			memcpy(&fx->value[Z_EQ_FIRST], zxr_eq_curves[value],
 			       sizeof(zxr_eq_curves[value]));
-	} else if (id == ZXR_SPK_EQ) {
+	} else if (id == Z_SPK_EQ) {
 		fx->speaker_eq = !!value;
@@ -1488,3 +1488,3 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 	}
-	if ((!old.dirty || chip->z.output == ZXR_DIRECT) &&
+	if ((!old.dirty || chip->z.output == Z_OUTPUT_DIRECT) &&
 	    !memcmp(fx->value, old.value, sizeof(fx->value)) &&
@@ -1499,7 +1499,7 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 	/* Direct bypasses the DSP. Retain the requested settings for later. */
-	if (chip->z.output == ZXR_DIRECT)
+	if (chip->z.output == Z_OUTPUT_DIRECT)
 		goto notify;
-	speakers = chip->z.output == ZXR_SPEAKERS;
+	speakers = chip->z.output == Z_OUTPUT_SPEAKERS;
 	layout_change = speakers && (old.dirty ||
-			old.value[ZXR_SBX_MASTER] != fx->value[ZXR_SBX_MASTER] ||
+			old.value[Z_SBX_MASTER] != fx->value[Z_SBX_MASTER] ||
 			old.speaker_eq != fx->speaker_eq);
@@ -1540,8 +1540,8 @@ notify:
 		zxr_outfx_notify_others(chip, kc);
-	} else if (id == ZXR_EQ_PRESET) {
-		for (i = 0; i < ZXR_EQ_VALUES; i++)
-			if (old.value[ZXR_EQ_FIRST + i] != fx->value[ZXR_EQ_FIRST + i])
+	} else if (id == Z_EQ_PRESET) {
+		for (i = 0; i < Z_EQ_VALUES; i++)
+			if (old.value[Z_EQ_FIRST + i] != fx->value[Z_EQ_FIRST + i])
 				snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE,
 					       &out->bands[i]->id);
-	} else if (type == ZXR_FX_DB && zxr_eq_preset(&old) != zxr_eq_preset(fx)) {
+	} else if (type == Z_FX_DB && zxr_eq_preset(&old) != zxr_eq_preset(fx)) {
 		snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE, &out->preset->id);
@@ -1568,6 +1568,6 @@ static int zxr_add_outfx_one(struct creative_chip *chip, unsigned int i)
 		return 0;
-	if (p->type == ZXR_FX_DB) {
+	if (p->type == Z_FX_DB) {
 		kn.access |= SNDRV_CTL_ELEM_ACCESS_TLV_READ;
 		kn.tlv.p = zxr_eq_tlv;
-	} else if (p->type == ZXR_FX_SPKLVL) {
+	} else if (p->type == Z_FX_SPKLVL) {
 		kn.access |= SNDRV_CTL_ELEM_ACCESS_TLV_READ;
@@ -1580,5 +1580,5 @@ static int zxr_add_outfx_one(struct creative_chip *chip, unsigned int i)
 	chip->z.outfx->controls[i] = kc;
-	if (p->type == ZXR_FX_DB)
-		chip->z.outfx->bands[i - ZXR_EQ_FIRST] = kc;
-	else if (i == ZXR_EQ_PRESET)
+	if (p->type == Z_FX_DB)
+		chip->z.outfx->bands[i - Z_EQ_FIRST] = kc;
+	else if (i == Z_EQ_PRESET)
 		chip->z.outfx->preset = kc;
@@ -1594,3 +1594,3 @@ static int zxr_add_outfx_controls(struct creative_chip *chip)
 		return 0;
-	for (i = 0; i < ZXR_SPK_LEVEL_FIRST; i++) {
+	for (i = 0; i < Z_SPK_LEVEL_FIRST; i++) {
 		err = zxr_add_outfx_one(chip, i);
@@ -1613,3 +1613,3 @@ static int zxr_add_speaker_controls(struct creative_chip *chip)
 		return 0;
-	for (i = ZXR_SPK_LEVEL_FIRST; i < ZXR_OUTFX_CONTROLS; i++) {
+	for (i = Z_SPK_LEVEL_FIRST; i < Z_OUTFX_CONTROLS; i++) {
 		err = zxr_add_outfx_one(chip, i);
diff --git a/cards/z/z_pcm.c b/cards/z/z_pcm.c
index a8db9b1..128ce5c 100644
--- a/cards/z/z_pcm.c
+++ b/cards/z/z_pcm.c
@@ -60,3 +60,3 @@ unsigned int z_pcm_xcap_idx_for_device(const struct creative_chip *chip,
 
-#define ZXR_CAPTURE_NID		0x07
+#define Z_PCM_CAPTURE_NID		0x07
 
@@ -78,10 +78,10 @@ unsigned int z_pcm_xcap_idx_for_device(const struct creative_chip *chip,
  */
-#define ZXR_BDL_ENTRY_BYTES	SZ_4K
-#define ZXR_PERIOD_BYTES_MIN	256
-#define ZXR_PERIOD_BYTES_STEP	128
+#define Z_PCM_BDL_ENTRY_BYTES	SZ_4K
+#define Z_PCM_PERIOD_BYTES_MIN	256
+#define Z_PCM_PERIOD_BYTES_STEP	128
 /* One page per period keeps the BDL page-split bounded; large rings come
  * from up to 32 periods, so low latency and 128 KiB buffers both work. */
-#define ZXR_PERIOD_BYTES_MAX	SZ_4K
-#define ZXR_PERIODS_MAX		32
-#define ZXR_BUFFER_BYTES_MAX	(ZXR_PERIODS_MAX * SZ_4K)
+#define Z_PCM_PERIOD_BYTES_MAX	SZ_4K
+#define Z_PCM_PERIODS_MAX		32
+#define Z_PCM_BUFFER_BYTES_MAX	(Z_PCM_PERIODS_MAX * SZ_4K)
 /* Capture periods stay <= one page: a larger arbitrary period can split
@@ -89,5 +89,5 @@ unsigned int z_pcm_xcap_idx_for_device(const struct creative_chip *chip,
  * and large buffers (32 periods) both remain available. */
-#define ZXR_CAP_PERIOD_BYTES_MAX SZ_4K
-#define ZXR_CAP_PERIODS_MAX 32
-#define ZXR_CAP_BUFFER_BYTES_MAX (ZXR_CAP_PERIODS_MAX * SZ_4K)
+#define Z_PCM_CAP_PERIOD_BYTES_MAX SZ_4K
+#define Z_PCM_CAP_PERIODS_MAX 32
+#define Z_PCM_CAP_BUFFER_BYTES_MAX (Z_PCM_CAP_PERIODS_MAX * SZ_4K)
 
@@ -123,7 +123,7 @@ static const struct snd_pcm_hardware zxr_pcm_hardware = {
 	.channels_max = 2,
-	.buffer_bytes_max = ZXR_BUFFER_BYTES_MAX,
-	.period_bytes_min = ZXR_PERIOD_BYTES_MIN,
-	.period_bytes_max = ZXR_PERIOD_BYTES_MAX,
+	.buffer_bytes_max = Z_PCM_BUFFER_BYTES_MAX,
+	.period_bytes_min = Z_PCM_PERIOD_BYTES_MIN,
+	.period_bytes_max = Z_PCM_PERIOD_BYTES_MAX,
 	.periods_min = 2,
-	.periods_max = ZXR_PERIODS_MAX,
+	.periods_max = Z_PCM_PERIODS_MAX,
 };
@@ -134,3 +134,3 @@ static void zxr_optical_error_locked(struct creative_chip *chip, int err);
 
-static enum zxr_pcm_path zxr_pcm_path(struct snd_pcm_substream *substream)
+static enum z_pcm_path z_pcm_path(struct snd_pcm_substream *substream)
 {
@@ -143,5 +143,5 @@ static enum zxr_pcm_path zxr_pcm_path(struct snd_pcm_substream *substream)
 			substream->pcm->device == p->passthrough_pcm) ?
-		       ZXR_PCM_OPTICAL : ZXR_PCM_PLAYBACK;
+		       Z_PCM_OPTICAL : Z_PCM_PLAYBACK;
 	return p->wuh_pcm != 0xff && substream->pcm->device == p->wuh_pcm ?
-	       ZXR_PCM_WUH : ZXR_PCM_MIC;
+	       Z_PCM_WUH : Z_PCM_MIC;
 }
@@ -149,9 +149,9 @@ static enum zxr_pcm_path zxr_pcm_path(struct snd_pcm_substream *substream)
 static unsigned int zxr_pcm_base(struct creative_chip *chip,
-				 enum zxr_pcm_path path)
+				 enum z_pcm_path path)
 {
-	if (path == ZXR_PCM_OPTICAL)
+	if (path == Z_PCM_OPTICAL)
 		return CREATIVE_OPT_STREAM_BASE;
-	if (path == ZXR_PCM_WUH)
+	if (path == Z_PCM_WUH)
 		return creative_xcaps[CREATIVE_XCAP_WUH].base;
-	return path == ZXR_PCM_MIC ? CREATIVE_CAP_STREAM_BASE :
+	return path == Z_PCM_MIC ? CREATIVE_CAP_STREAM_BASE :
 	       chip->playback_stream_base;
@@ -160,9 +160,9 @@ static unsigned int zxr_pcm_base(struct creative_chip *chip,
 static u16 *zxr_pcm_configured(struct creative_chip *chip,
-			       enum zxr_pcm_path path)
+			       enum z_pcm_path path)
 {
-	if (path == ZXR_PCM_OPTICAL)
+	if (path == Z_PCM_OPTICAL)
 		return &chip->opt_format;
-	if (path == ZXR_PCM_WUH)
+	if (path == Z_PCM_WUH)
 		return &chip->z.wuh_format;
-	return path == ZXR_PCM_MIC ? &chip->cap_format : &chip->pb_format;
+	return path == Z_PCM_MIC ? &chip->cap_format : &chip->pb_format;
 }
@@ -179,3 +179,3 @@ static int zxr_card_ready(struct creative_chip *chip)
 
-static int zxr_pcm_ready(struct creative_chip *chip, enum zxr_pcm_path path)
+static int zxr_pcm_ready(struct creative_chip *chip, enum z_pcm_path path)
 {
@@ -183,3 +183,3 @@ static int zxr_pcm_ready(struct creative_chip *chip, enum zxr_pcm_path path)
 
-	if (path == ZXR_PCM_OPTICAL && !p->main_optical &&
+	if (path == Z_PCM_OPTICAL && !p->main_optical &&
 	    !READ_ONCE(chip->zxr.optical_ready))
@@ -189,3 +189,3 @@ static int zxr_pcm_ready(struct creative_chip *chip, enum zxr_pcm_path path)
 
-static void zxr_pcm_format(struct creative_chip *chip, enum zxr_pcm_path path,
+static void zxr_pcm_format(struct creative_chip *chip, enum z_pcm_path path,
 			   u16 format)
@@ -237,3 +237,3 @@ static int zxr_pcm_open(struct snd_pcm_substream *substream)
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
+	enum z_pcm_path path = z_pcm_path(substream);
 	int err;
@@ -246,8 +246,8 @@ static int zxr_pcm_open(struct snd_pcm_substream *substream)
 	if (substream->stream == SNDRV_PCM_STREAM_CAPTURE) {
-		hw->periods_max = ZXR_CAP_PERIODS_MAX;
-		hw->buffer_bytes_max = ZXR_CAP_BUFFER_BYTES_MAX;
-		hw->period_bytes_max = ZXR_CAP_PERIOD_BYTES_MAX;
+		hw->periods_max = Z_PCM_CAP_PERIODS_MAX;
+		hw->buffer_bytes_max = Z_PCM_CAP_BUFFER_BYTES_MAX;
+		hw->period_bytes_max = Z_PCM_CAP_PERIOD_BYTES_MAX;
 	}
 	switch (path) {
-	case ZXR_PCM_OPTICAL:
+	case Z_PCM_OPTICAL:
 		if (p->passthrough_pcm != 0xff &&
@@ -256,3 +256,3 @@ static int zxr_pcm_open(struct snd_pcm_substream *substream)
 		break;
-	case ZXR_PCM_PLAYBACK: /* DACs 0x02 and 0x06 both report 0x000a05e0 */
+	case Z_PCM_PLAYBACK: /* DACs 0x02 and 0x06 both report 0x000a05e0 */
 		if (p->rate_max >= 192000) {
@@ -285,3 +285,3 @@ static int zxr_pcm_open(struct snd_pcm_substream *substream)
 		break;
-	case ZXR_PCM_MIC: /* ADC 0x07: PCM capability 0x000a01e4 */
+	case Z_PCM_MIC: /* ADC 0x07: PCM capability 0x000a01e4 */
 		hw->rates |= SNDRV_PCM_RATE_16000;
@@ -289,3 +289,3 @@ static int zxr_pcm_open(struct snd_pcm_substream *substream)
 		break;
-	case ZXR_PCM_WUH:
+	case Z_PCM_WUH:
 		hw->formats = SNDRV_PCM_FMTBIT_S32_LE;
@@ -333,3 +333,3 @@ static int zxr_pcm_open(struct snd_pcm_substream *substream)
 					SNDRV_PCM_HW_PARAM_PERIOD_BYTES,
-					ZXR_PERIOD_BYTES_STEP);
+					Z_PCM_PERIOD_BYTES_STEP);
 	if (err < 0)
@@ -338,3 +338,3 @@ static int zxr_pcm_open(struct snd_pcm_substream *substream)
 					SNDRV_PCM_HW_PARAM_BUFFER_BYTES,
-					ZXR_PERIOD_BYTES_STEP);
+					Z_PCM_PERIOD_BYTES_STEP);
 	if (err < 0)
@@ -342,3 +342,3 @@ static int zxr_pcm_open(struct snd_pcm_substream *substream)
 	err = 0;
-	if (path == ZXR_PCM_OPTICAL) {
+	if (path == Z_PCM_OPTICAL) {
 		mutex_lock(&chip->z.mutex);
@@ -353,5 +353,5 @@ static int zxr_pcm_open(struct snd_pcm_substream *substream)
 		mutex_unlock(&chip->z.mutex);
-	} else if (path == ZXR_PCM_WUH) {
+	} else if (path == Z_PCM_WUH) {
 		WRITE_ONCE(chip->xcap[CREATIVE_XCAP_WUH].substream, substream);
-	} else if (path == ZXR_PCM_MIC) {
+	} else if (path == Z_PCM_MIC) {
 		mutex_lock(&chip->z.mutex);
@@ -374,5 +374,5 @@ static int zxr_pcm_close(struct snd_pcm_substream *substream)
 	struct creative_chip *chip = snd_pcm_substream_chip(substream);
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
+	enum z_pcm_path path = z_pcm_path(substream);
 
-	if (path == ZXR_PCM_OPTICAL) {
+	if (path == Z_PCM_OPTICAL) {
 		mutex_lock(&chip->z.mutex);
@@ -384,3 +384,3 @@ static int zxr_pcm_close(struct snd_pcm_substream *substream)
 		mutex_unlock(&chip->z.mutex);
-	} else if (path == ZXR_PCM_WUH) {
+	} else if (path == Z_PCM_WUH) {
 		WRITE_ONCE(chip->xcap[CREATIVE_XCAP_WUH].substream, NULL);
@@ -389,3 +389,3 @@ static int zxr_pcm_close(struct snd_pcm_substream *substream)
 			synchronize_irq(chip->pci->irq);
-	} else if (path == ZXR_PCM_MIC) {
+	} else if (path == Z_PCM_MIC) {
 		mutex_lock(&chip->z.mutex);
@@ -444,3 +444,3 @@ int creative_zxr_stop_playback(struct creative_chip *chip, bool reprepare)
 	if (reprepare)
-		zxr_pcm_format(chip, ZXR_PCM_PLAYBACK, 0);
+		zxr_pcm_format(chip, Z_PCM_PLAYBACK, 0);
 	if (creative_dead(chip))
@@ -455,6 +455,6 @@ int creative_zxr_stop_playback(struct creative_chip *chip, bool reprepare)
 
-static int zxr_adc_verb(struct creative_chip *chip, enum zxr_pcm_path path,
+static int zxr_adc_verb(struct creative_chip *chip, enum z_pcm_path path,
 			u16 verb, u16 value)
 {
-	u8 nid = path == ZXR_PCM_MIC ? ZXR_CAPTURE_NID : ZXR_WUH_ADC;
+	u8 nid = path == Z_PCM_MIC ? Z_PCM_CAPTURE_NID : Z_WUH_ADC;
 	u32 reply;
@@ -492,6 +492,6 @@ static int zxr_pcm_fence(struct creative_chip *chip, unsigned int base)
 static void zxr_retain_dma(struct creative_chip *chip, struct snd_pcm_substream *s,
-			   enum zxr_pcm_path path)
+			   enum z_pcm_path path)
 {
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
-	struct zxr_retained_dma *held = &chip->z.retained[path];
+	struct z_retained_dma *held = &chip->z.retained[path];
 	struct snd_dma_buffer *audio = s->runtime->dma_buffer_p;
@@ -499,3 +499,3 @@ static void zxr_retain_dma(struct creative_chip *chip, struct snd_pcm_substream
 
-	if (path == ZXR_PCM_OPTICAL) {
+	if (path == Z_PCM_OPTICAL) {
 		held->bdl = chip->opt_bdl_raw;
@@ -505,3 +505,3 @@ static void zxr_retain_dma(struct creative_chip *chip, struct snd_pcm_substream
 		chip->opt_bdl = NULL;
-	} else if (path == ZXR_PCM_PLAYBACK) {
+	} else if (path == Z_PCM_PLAYBACK) {
 		held->bdl = chip->playback_bdl_raw;
@@ -511,3 +511,3 @@ static void zxr_retain_dma(struct creative_chip *chip, struct snd_pcm_substream
 		chip->playback_bdl = NULL;
-	} else if (path == ZXR_PCM_MIC) {
+	} else if (path == Z_PCM_MIC) {
 		held->bdl = chip->cap_bdl_raw;
@@ -548,3 +548,3 @@ void creative_zxr_release_dma(struct creative_chip *chip)
 	for (i = 0; i < ARRAY_SIZE(chip->z.retained); i++) {
-		struct zxr_retained_dma *held = &chip->z.retained[i];
+		struct z_retained_dma *held = &chip->z.retained[i];
 
@@ -558,5 +558,5 @@ void creative_zxr_release_dma(struct creative_chip *chip)
 
-static void zxr_pcm_free_bdl(struct creative_chip *chip, enum zxr_pcm_path path)
+static void zxr_pcm_free_bdl(struct creative_chip *chip, enum z_pcm_path path)
 {
-	if (path == ZXR_PCM_OPTICAL) {
+	if (path == Z_PCM_OPTICAL) {
 		if (chip->opt_bdl_raw)
@@ -566,5 +566,5 @@ static void zxr_pcm_free_bdl(struct creative_chip *chip, enum zxr_pcm_path path)
 		chip->opt_bdl = NULL;
-	} else if (path == ZXR_PCM_WUH) {
+	} else if (path == Z_PCM_WUH) {
 		creative_xcap_bdl_free(chip, CREATIVE_XCAP_WUH);
-	} else if (path == ZXR_PCM_MIC) {
+	} else if (path == Z_PCM_MIC) {
 		creative_cap_bdl_free(chip);
@@ -578,6 +578,6 @@ static void zxr_pcm_free_bdl(struct creative_chip *chip, enum zxr_pcm_path path)
 
-static __le32 *zxr_pcm_bdl(struct creative_chip *chip, enum zxr_pcm_path path,
+static __le32 *zxr_pcm_bdl(struct creative_chip *chip, enum z_pcm_path path,
 			    dma_addr_t *dma)
 {
-	if (path == ZXR_PCM_OPTICAL) {
+	if (path == Z_PCM_OPTICAL) {
 		*dma = ALIGN(chip->opt_bdl_dma, 128);
@@ -585,3 +585,3 @@ static __le32 *zxr_pcm_bdl(struct creative_chip *chip, enum zxr_pcm_path path,
 	}
-	if (path == ZXR_PCM_WUH) {
+	if (path == Z_PCM_WUH) {
 		*dma = ALIGN(chip->xcap[CREATIVE_XCAP_WUH].bdl_dma, 128);
@@ -589,3 +589,3 @@ static __le32 *zxr_pcm_bdl(struct creative_chip *chip, enum zxr_pcm_path path,
 	}
-	if (path == ZXR_PCM_MIC) {
+	if (path == Z_PCM_MIC) {
 		*dma = ALIGN(chip->cap_bdl_dma, 128);
@@ -615,4 +615,4 @@ int creative_zxr_bdl_fill(__le32 *bdl, unsigned int period,
 			unsigned int chunk = min_t(unsigned int, left,
-					ZXR_BDL_ENTRY_BYTES -
-					(addr & (ZXR_BDL_ENTRY_BYTES - 1)));
+					Z_PCM_BDL_ENTRY_BYTES -
+					(addr & (Z_PCM_BDL_ENTRY_BYTES - 1)));
 
@@ -655,3 +655,3 @@ static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
+	enum z_pcm_path path = z_pcm_path(substream);
 	unsigned int base = zxr_pcm_base(chip, path);
@@ -666,3 +666,3 @@ static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
 	err = zxr_card_ready(chip);
-	if (!err && (!period || !periods || period < ZXR_PERIOD_BYTES_MIN))
+	if (!err && (!period || !periods || period < Z_PCM_PERIOD_BYTES_MIN))
 		err = -EINVAL;
@@ -674,3 +674,3 @@ static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
 		err = -EINVAL;
-	if (!err && path == ZXR_PCM_OPTICAL && !zxr_optical_available(chip))
+	if (!err && path == Z_PCM_OPTICAL && !zxr_optical_available(chip))
 		err = -ENODEV;
@@ -683,4 +683,4 @@ static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
 	 */
-	if (!err && path == ZXR_PCM_PLAYBACK &&
-	    chip->z.output == ZXR_DIRECT && params_channels(params) != 2)
+	if (!err && path == Z_PCM_PLAYBACK &&
+	    chip->z.output == Z_OUTPUT_DIRECT && params_channels(params) != 2)
 		err = -EINVAL;
@@ -693,4 +693,4 @@ static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
 	 */
-	if (path == ZXR_PCM_OPTICAL ||
-	    (path == ZXR_PCM_PLAYBACK && p->direct_pcm != 0xff &&
+	if (path == Z_PCM_OPTICAL ||
+	    (path == Z_PCM_PLAYBACK && p->direct_pcm != 0xff &&
 	     substream->pcm->device == p->direct_pcm)) {
@@ -701,8 +701,8 @@ static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
 	}
-	if (path == ZXR_PCM_OPTICAL) {
+	if (path == Z_PCM_OPTICAL) {
 		zxr_pcm_free_bdl(chip, path);
 		err = creative_opt_hw_params(substream, params);
-	} else if (path == ZXR_PCM_WUH) {
+	} else if (path == Z_PCM_WUH) {
 		err = creative_xcap_hw_params(substream, params);
-	} else if (path == ZXR_PCM_MIC) {
+	} else if (path == Z_PCM_MIC) {
 		err = creative_cap_hw_params(substream, params);
@@ -711,3 +711,3 @@ static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
 	}
-	if (!err && (!IS_ALIGNED(runtime->dma_addr, ZXR_BDL_ENTRY_BYTES) ||
+	if (!err && (!IS_ALIGNED(runtime->dma_addr, Z_PCM_BDL_ENTRY_BYTES) ||
 		     runtime->dma_buffer_p->bytes <
@@ -726,3 +726,3 @@ static int zxr_pcm_hw_free(struct snd_pcm_substream *substream)
 	struct creative_chip *chip = snd_pcm_substream_chip(substream);
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
+	enum z_pcm_path path = z_pcm_path(substream);
 	unsigned int base = zxr_pcm_base(chip, path);
@@ -741,6 +741,6 @@ static int zxr_pcm_hw_free(struct snd_pcm_substream *substream)
 		    !zxr_pcm_ready(chip, path) &&
-		    (path != ZXR_PCM_MIC || !chip->z.mic_needs_setup))
+		    (path != Z_PCM_MIC || !chip->z.mic_needs_setup))
 			err = zxr_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0);
 	}
-	if (path == ZXR_PCM_OPTICAL) {
+	if (path == Z_PCM_OPTICAL) {
 		mutex_lock(&chip->spdif_mutex);
@@ -754,3 +754,3 @@ static int zxr_pcm_hw_free(struct snd_pcm_substream *substream)
 	}
-	if (!err && path == ZXR_PCM_PLAYBACK && !zxr_pcm_ready(chip, path))
+	if (!err && path == Z_PCM_PLAYBACK && !zxr_pcm_ready(chip, path))
 		err = creative_zxr_unbind_playback(chip);
@@ -766,5 +766,5 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
+	enum z_pcm_path path = z_pcm_path(substream);
 	unsigned int base = zxr_pcm_base(chip, path);
-	unsigned int tag = path == ZXR_PCM_MIC ? ZXR_CAPTURE_TAG :
+	unsigned int tag = path == Z_PCM_MIC ? Z_CAPTURE_TAG :
 			   chip->playback_stream_tag;
@@ -789,3 +789,3 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 		goto out;
-	if (path == ZXR_PCM_OPTICAL) {
+	if (path == Z_PCM_OPTICAL) {
 		err = zxr_optical_setup(chip);
@@ -794,3 +794,3 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 	}
-	if (path == ZXR_PCM_PLAYBACK) {
+	if (path == Z_PCM_PLAYBACK) {
 		/* PCM 0 ("ZxR ACM") plays every output: the processed DSP
@@ -803,3 +803,3 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 		    substream->pcm->device == p->direct_pcm &&
-		    chip->z.output != ZXR_DIRECT)
+		    chip->z.output != Z_OUTPUT_DIRECT)
 			goto out;
@@ -810,3 +810,3 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 		/* Direct Stereo has no DSP mixer, so it is stereo only. */
-		if (chip->z.output == ZXR_DIRECT && runtime->channels != 2) {
+		if (chip->z.output == Z_OUTPUT_DIRECT && runtime->channels != 2) {
 			err = -EINVAL;
@@ -817,3 +817,3 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 		if (chip->z.reneg_runtime == runtime &&
-		    chip->z.output != ZXR_DIRECT && runtime->rate > 96000) {
+		    chip->z.output != Z_OUTPUT_DIRECT && runtime->rate > 96000) {
 			chip->z.reneg_runtime = NULL;
@@ -830,4 +830,4 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 	    runtime->periods > max_periods ||
-	    period < ZXR_PERIOD_BYTES_MIN ||
-	    period % frame || period % ZXR_PERIOD_BYTES_STEP ||
+	    period < Z_PCM_PERIOD_BYTES_MIN ||
+	    period % frame || period % Z_PCM_PERIOD_BYTES_STEP ||
 	    bytes != period * runtime->periods ||
@@ -839,7 +839,7 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 
-	if (path == ZXR_PCM_OPTICAL)
+	if (path == Z_PCM_OPTICAL)
 		tag = CREATIVE_OPT_STREAM_TAG;
-	else if (path == ZXR_PCM_WUH)
+	else if (path == Z_PCM_WUH)
 		tag = creative_xcaps[CREATIVE_XCAP_WUH].tag;
-	if (path == ZXR_PCM_MIC) {
+	if (path == Z_PCM_MIC) {
 		err = creative_zxr_recover_capture(chip);
@@ -865,3 +865,3 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 	creative_hda_writel(chip, base + AZX_REG_SD_BDLPU, upper_32_bits(bdl_dma));
-	if (path == ZXR_PCM_OPTICAL) {
+	if (path == Z_PCM_OPTICAL) {
 		mutex_lock(&chip->spdif_mutex);
@@ -875,6 +875,6 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 		mutex_unlock(&chip->spdif_mutex);
-	} else if (path == ZXR_PCM_PLAYBACK) {
+	} else if (path == Z_PCM_PLAYBACK) {
 		err = creative_zxr_bind_playback(chip, format, tag, runtime->rate);
 	} else {
-		if (path == ZXR_PCM_WUH)
+		if (path == Z_PCM_WUH)
 			err = creative_zxr_prepare_wuh(chip);
@@ -884,3 +884,3 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 	}
-	if (!err && path == ZXR_PCM_MIC) {
+	if (!err && path == Z_PCM_MIC) {
 		err = creative_zxr_prepare_capture(chip, tag << 4);
@@ -891,3 +891,3 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 	}
-	if (err && path == ZXR_PCM_WUH &&
+	if (err && path == Z_PCM_WUH &&
 	    zxr_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0))
@@ -896,3 +896,3 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 				     p->tag);
-	if (!err && path != ZXR_PCM_OPTICAL)
+	if (!err && path != Z_PCM_OPTICAL)
 		zxr_pcm_format(chip, path, format);
@@ -902,3 +902,3 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 	 */
-	if (!err && path == ZXR_PCM_PLAYBACK && chip->z.output != ZXR_DIRECT) {
+	if (!err && path == Z_PCM_PLAYBACK && chip->z.output != Z_OUTPUT_DIRECT) {
 		chip->spk_follow_ch = runtime->channels;
@@ -916,3 +916,3 @@ static int zxr_pcm_trigger(struct snd_pcm_substream *substream, int cmd)
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
+	enum z_pcm_path path = z_pcm_path(substream);
 	unsigned int base = zxr_pcm_base(chip, path);
@@ -928,4 +928,4 @@ static int zxr_pcm_trigger(struct snd_pcm_substream *substream, int cmd)
 			if (READ_ONCE(*configured) &&
-			    (path != ZXR_PCM_PLAYBACK || chip->z.output_valid) &&
-			    (path != ZXR_PCM_MIC || chip->z.infx_valid))
+			    (path != Z_PCM_PLAYBACK || chip->z.output_valid) &&
+			    (path != Z_PCM_MIC || chip->z.infx_valid))
 				creative_stream_start(chip, base);
@@ -954,3 +954,3 @@ static snd_pcm_uframes_t zxr_pcm_pointer(struct snd_pcm_substream *substream)
 	struct creative_chip *chip = snd_pcm_substream_chip(substream);
-	unsigned int base = zxr_pcm_base(chip, zxr_pcm_path(substream));
+	unsigned int base = zxr_pcm_base(chip, z_pcm_path(substream));
 	unsigned int pos;
@@ -987,3 +987,3 @@ static void zxr_wuh_pcm_init(struct creative_chip *chip)
 	const char *name = p->wuh_name ? p->wuh_name : "What U Hear";
-	size_t buffer = creative_dma_size(chip, ZXR_CAP_BUFFER_BYTES_MAX);
+	size_t buffer = creative_dma_size(chip, Z_PCM_CAP_BUFFER_BYTES_MAX);
 	struct snd_pcm *pcm;
@@ -1028,3 +1028,3 @@ int z_pcm_init_base(struct creative_chip *chip)
 			   (d && d->name ? d->name : p->tag);
-	size_t buffer = creative_dma_size(chip, CREATIVE_PCM_BDL_MAX * ZXR_BDL_ENTRY_BYTES);
+	size_t buffer = creative_dma_size(chip, CREATIVE_PCM_BDL_MAX * Z_PCM_BDL_ENTRY_BYTES);
 	struct snd_pcm *pcm;
diff --git a/cards/z/z_seq.c b/cards/z/z_seq.c
index 3f4af78..4eab62e 100644
--- a/cards/z/z_seq.c
+++ b/cards/z/z_seq.c
@@ -416,3 +416,3 @@ static int zxr_monitor_apply(struct creative_chip *chip, bool requested)
 		return -EBUSY;
-	active = requested && chip->z.output != ZXR_DIRECT;
+	active = requested && chip->z.output != Z_OUTPUT_DIRECT;
 	err = zxr_monitor_write(chip, active);
@@ -675,3 +675,3 @@ int creative_zxr_prepare_capture(struct creative_chip *chip, u8 binding)
 		 chip->z.capture_volume[1], chip->z.capture_enabled,
-		 chip->z.infx_applied.value[ZXR_INFX_MASTER]);
+		 chip->z.infx_applied.value[Z_INFX_MASTER]);
 	ctl = creative_hda_readb(chip,
diff --git a/cards/z/zxr/zxr.h b/cards/z/zxr/zxr.h
index 2ffe43f..a8069ae 100644
--- a/cards/z/zxr/zxr.h
+++ b/cards/z/zxr/zxr.h
@@ -9,6 +9,6 @@
 struct snd_kcontrol;
-struct zxr_outfx;
+struct z_outfx;
 
-#define ZXR_CAPTURE_TAG 2
-#define ZXR_WUH_ADC 0x0a
+#define ZXR_CAPTURE_TAG Z_CAPTURE_TAG
+#define ZXR_WUH_ADC Z_WUH_ADC
 
diff --git a/cards/z/zxr/zxr_core.c b/cards/z/zxr/zxr_core.c
index 9b4c3c2..aeeecad 100644
--- a/cards/z/zxr/zxr_core.c
+++ b/cards/z/zxr/zxr_core.c
@@ -250,4 +250,4 @@ static bool zxr_acm_headphones_active(const struct creative_chip *chip)
 {
-	return chip->z.output == ZXR_HEADPHONES ||
-	       (chip->z.output == ZXR_DIRECT && chip->zxr.direct_hp);
+	return chip->z.output == Z_OUTPUT_HEADPHONES ||
+	       (chip->z.output == Z_OUTPUT_DIRECT && chip->zxr.direct_hp);
 }
@@ -372,3 +372,3 @@ static void zxr_capture_unprepare(struct creative_chip *chip)
 static int zxr_apply_infx(struct creative_chip *chip,
-			  const struct zxr_infx_state *requested, u8 binding);
+			  const struct z_infx_state *requested, u8 binding);
 static int zxr_outfx_restore(struct creative_chip *chip, bool speakers);
@@ -407,3 +407,3 @@ int creative_zxr_bind_playback(struct creative_chip *chip, u16 format,
 {
-	bool direct = chip->z.output == ZXR_DIRECT;
+	bool direct = chip->z.output == Z_OUTPUT_DIRECT;
 	u8 nid = direct ? ZXR_DIRECT_DAC : ZXR_DAC;
@@ -718,4 +718,4 @@ static int zxr_dbg_state_show(struct seq_file *m, void *unused)
 		   chip->card_gone ? ", card GONE" : "",
-		   chip->z.output == ZXR_DIRECT ? "Direct Stereo" :
-		   chip->z.output == ZXR_SPEAKERS ? "Speakers" : "Headphones",
+		   chip->z.output == Z_OUTPUT_DIRECT ? "Direct Stereo" :
+		   chip->z.output == Z_OUTPUT_SPEAKERS ? "Speakers" : "Headphones",
 		   chip->z.output_valid ? "" : " (invalid)",
@@ -852,3 +852,3 @@ static void zxr_debugfs_init(struct creative_chip *chip)
 
-static int zxr_apply_output(struct creative_chip *chip, enum zxr_output output)
+static int zxr_apply_output(struct creative_chip *chip, enum z_output output)
 {
@@ -858,3 +858,3 @@ static int zxr_apply_output(struct creative_chip *chip, enum zxr_output output)
 	err = err ?: zxr_scp(chip, 0x96, 0x3a, 0x3f800000);
-	if (output == ZXR_DIRECT) {
+	if (output == Z_OUTPUT_DIRECT) {
 		err = err ?: zxr_outfx_bypass(chip);
@@ -872,4 +872,4 @@ static int zxr_apply_output(struct creative_chip *chip, enum zxr_output output)
 		 */
-		if ((chip->zxr.direct_hp && chip->z.output == ZXR_HEADPHONES) ||
-		    (!chip->zxr.direct_hp && chip->z.output == ZXR_SPEAKERS))
+		if ((chip->zxr.direct_hp && chip->z.output == Z_OUTPUT_HEADPHONES) ||
+		    (!chip->zxr.direct_hp && chip->z.output == Z_OUTPUT_SPEAKERS))
 			return err;
@@ -882,6 +882,6 @@ static int zxr_apply_output(struct creative_chip *chip, enum zxr_output output)
 	/* Headphones: 0 plain, 1.0 when SBX drives the virtualizer. */
-	if (output == ZXR_HEADPHONES)
+	if (output == Z_OUTPUT_HEADPHONES)
 		err = err ?: zxr_headphone_config(chip);
 	err = err ?: zxr_outfx_send_xbass(chip);
-	return err ?: zxr_setup_output(chip, output == ZXR_SPEAKERS);
+	return err ?: zxr_setup_output(chip, output == Z_OUTPUT_SPEAKERS);
 }
@@ -892,5 +892,5 @@ static int zxr_output_info(struct snd_kcontrol *kc,
 	static const char * const names[] = {
-		[ZXR_HEADPHONES] = "Headphones",
-		[ZXR_SPEAKERS] = "Speakers",
-		[ZXR_DIRECT] = "Direct Stereo",
+		[Z_OUTPUT_HEADPHONES] = "Headphones",
+		[Z_OUTPUT_SPEAKERS] = "Speakers",
+		[Z_OUTPUT_DIRECT] = "Direct Stereo",
 	};
@@ -917,3 +917,3 @@ static int zxr_output_put(struct snd_kcontrol *kc,
 	struct snd_pcm_runtime *runtime;
-	enum zxr_output previous;
+	enum z_output previous;
 	bool previous_direct_hp;
@@ -923,3 +923,3 @@ static int zxr_output_put(struct snd_kcontrol *kc,
 
-	if (output > ZXR_DIRECT)
+	if (output > Z_OUTPUT_DIRECT)
 		return -EINVAL;
@@ -929,3 +929,3 @@ retry:
 	previous_direct_hp = chip->zxr.direct_hp;
-	change_dac = (previous == ZXR_DIRECT) != (output == ZXR_DIRECT);
+	change_dac = (previous == Z_OUTPUT_DIRECT) != (output == Z_OUTPUT_DIRECT);
 	err = zxr_mixer_ready(chip);
@@ -958,3 +958,3 @@ retry:
 	 */
-	renegotiate = previous == ZXR_DIRECT && output != ZXR_DIRECT && runtime &&
+	renegotiate = previous == Z_OUTPUT_DIRECT && output != Z_OUTPUT_DIRECT && runtime &&
 		      runtime->state != SNDRV_PCM_STATE_OPEN &&
@@ -969,4 +969,4 @@ retry:
 				     chip->playback_substream->pcm->device,
-				     output == ZXR_HEADPHONES ? "headphones" :
-				     output == ZXR_SPEAKERS ? "speakers" : "new output");
+				     output == Z_OUTPUT_HEADPHONES ? "headphones" :
+				     output == Z_OUTPUT_SPEAKERS ? "speakers" : "new output");
 	}
@@ -988,6 +988,6 @@ retry:
 	 */
-	if (output != ZXR_DIRECT)
-		chip->zxr.direct_hp = output == ZXR_HEADPHONES;
-	else if (previous != ZXR_DIRECT)
-		chip->zxr.direct_hp = previous == ZXR_HEADPHONES;
+	if (output != Z_OUTPUT_DIRECT)
+		chip->zxr.direct_hp = output == Z_OUTPUT_HEADPHONES;
+	else if (previous != Z_OUTPUT_DIRECT)
+		chip->zxr.direct_hp = previous == Z_OUTPUT_HEADPHONES;
 	/* Both processed outputs use the same DAC and DMA stream. */
@@ -998,7 +998,7 @@ retry:
 				     "ZxR: output switch to %s failed (%d); trying %s\n",
-				     output == ZXR_HEADPHONES ? "Headphones" :
-				     output == ZXR_SPEAKERS ? "Speakers" : "Direct",
+				     output == Z_OUTPUT_HEADPHONES ? "Headphones" :
+				     output == Z_OUTPUT_SPEAKERS ? "Speakers" : "Direct",
 				     err,
-				     previous == ZXR_HEADPHONES ? "Headphones" :
-				     previous == ZXR_SPEAKERS ? "Speakers" : "Direct");
+				     previous == Z_OUTPUT_HEADPHONES ? "Headphones" :
+				     previous == Z_OUTPUT_SPEAKERS ? "Speakers" : "Direct");
 		chip->zxr.direct_hp = previous_direct_hp;
@@ -1068,3 +1068,3 @@ static int zxr_direct_output_put(struct snd_kcontrol *kc,
 		goto out;
-	if (chip->z.output != ZXR_DIRECT || !chip->z.output_valid) {
+	if (chip->z.output != Z_OUTPUT_DIRECT || !chip->z.output_valid) {
 		err = -EBUSY;
@@ -1116,3 +1116,3 @@ static const struct snd_kcontrol_new zxr_direct_output = {
 
-static const struct snd_kcontrol_new zxr_output = {
+static const struct snd_kcontrol_new z_output = {
 	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
@@ -1220,3 +1220,3 @@ static int zxr_monitor_put(struct snd_kcontrol *kc,
 		dev_info(chip->dev, "ZxR: Mic Monitor %s%s\n", on ? "on" : "off",
-			 on && chip->z.output == ZXR_DIRECT ?
+			 on && chip->z.output == Z_OUTPUT_DIRECT ?
 			 " (stored; Direct Stereo has no DSP monitor)" : "");
@@ -1317,3 +1317,3 @@ static int zxr_add_playback_controls(struct creative_chip *chip)
 
-	err = err ?: snd_ctl_add(chip->card, snd_ctl_new1(&zxr_output, chip));
+	err = err ?: snd_ctl_add(chip->card, snd_ctl_new1(&z_output, chip));
 	err = err ?: snd_ctl_add(chip->card, snd_ctl_new1(&zxr_direct_output, chip));
@@ -1840,3 +1840,3 @@ static int zxr_bringup(struct creative_chip *chip)
 	chip->zxr.direct_cleanup = false;
-	chip->z.dsp_playback_ref = ZXR_DSP_REF_ABSENT;
+	chip->z.dsp_playback_ref = Z_DSP_REF_ABSENT;
 	chip->z.processed_route_ready = false;
@@ -1877,6 +1877,6 @@ static int zxr_bringup(struct creative_chip *chip)
 		err = clock_err;
-	else if (chip->z.output == ZXR_DIRECT)
-		err = zxr_apply_output(chip, ZXR_DIRECT);
+	else if (chip->z.output == Z_OUTPUT_DIRECT)
+		err = zxr_apply_output(chip, Z_OUTPUT_DIRECT);
 	else
-		err = zxr_setup_output(chip, chip->z.output == ZXR_SPEAKERS);
+		err = zxr_setup_output(chip, chip->z.output == Z_OUTPUT_SPEAKERS);
 	if (creative_dead(chip))
@@ -1926,4 +1926,4 @@ static int zxr_bringup(struct creative_chip *chip)
 		 !chip->z.output_valid ? "playback unavailable" :
-		 chip->z.output == ZXR_DIRECT ? "RCA Direct Stereo selected" :
-		 chip->z.output == ZXR_SPEAKERS ? "RCA speakers configured" :
+		 chip->z.output == Z_OUTPUT_DIRECT ? "RCA Direct Stereo selected" :
+		 chip->z.output == Z_OUTPUT_SPEAKERS ? "RCA speakers configured" :
 		 "ACM headphones configured",
@@ -2002,3 +2002,3 @@ static void zxr_shutdown(struct creative_chip *chip, const char *why)
 			err = err ?: zxr_stop_playback_route(chip);
-			if (chip->z.dsp_playback_ref == ZXR_DSP_REF_OWNED)
+			if (chip->z.dsp_playback_ref == Z_DSP_REF_OWNED)
 				err = err ?: zxr_stream(chip, ZXR_DSP_PLAYBACK_STREAM, false);
diff --git a/cards/z/zxr/zxr_fx.c b/cards/z/zxr/zxr_fx.c
index 7ea2bea..a55fb96 100644
--- a/cards/z/zxr/zxr_fx.c
+++ b/cards/z/zxr/zxr_fx.c
@@ -7,9 +7,9 @@
 
-static const struct zxr_infx_state zxr_infx_defaults = {
+static const struct z_infx_state zxr_infx_defaults = {
 	.value = {
-		[ZXR_INFX_NR] = 1,
-		[ZXR_INFX_AEC] = 1,
-		[ZXR_INFX_NR_LEVEL] = 50,
-		[ZXR_INFX_SVM_LEVEL] = 74,
-		[ZXR_INFX_FOCUS_WIDTH] = 30,
+		[Z_INFX_NR] = 1,
+		[Z_INFX_AEC] = 1,
+		[Z_INFX_NR_LEVEL] = 50,
+		[Z_INFX_SVM_LEVEL] = 74,
+		[Z_INFX_FOCUS_WIDTH] = 30,
 	},
@@ -33,3 +33,3 @@ const struct z_fx_profile zxr_fx_profile = {
 	.outfx_default_count = ARRAY_SIZE(zxr_outfx_defaults),
-	.outfx_spk_cfg = ZXR_SPK_2_0,
+	.outfx_spk_cfg = Z_SPK_2_0,
 	.outfx_xover = 80,
diff --git a/cards/z/zxr/zxr_pcm.c b/cards/z/zxr/zxr_pcm.c
index b3685c3..4ace4a3 100644
--- a/cards/z/zxr/zxr_pcm.c
+++ b/cards/z/zxr/zxr_pcm.c
@@ -127,3 +127,3 @@ static int zxr_pcm_add_devices(struct creative_chip *chip)
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
-	size_t buffer = creative_dma_size(chip, CREATIVE_PCM_BDL_MAX * ZXR_BDL_ENTRY_BYTES);
+	size_t buffer = creative_dma_size(chip, CREATIVE_PCM_BDL_MAX * Z_PCM_BDL_ENTRY_BYTES);
 	struct snd_pcm *pcm;
@@ -166,3 +166,3 @@ static int zxr_optical_clear_locked(struct creative_chip *chip)
 	WRITE_ONCE(chip->zxr.optical_ready, false);
-	zxr_pcm_format(chip, ZXR_PCM_OPTICAL, 0);
+	zxr_pcm_format(chip, Z_PCM_OPTICAL, 0);
 	chip->zxr.optical_nonaudio = false;
diff --git a/cards/z/zxr/zxr_seq.c b/cards/z/zxr/zxr_seq.c
index df9f2b4..4e19816 100644
--- a/cards/z/zxr/zxr_seq.c
+++ b/cards/z/zxr/zxr_seq.c
@@ -370,3 +370,3 @@ static int zxr_setup_headphones(struct creative_chip *chip)
 	/* Direct left the ACM relay, DAC2PORT and 600 Ohm exactly as they are. */
-	bool same_relay = chip->z.output == ZXR_DIRECT && chip->zxr.direct_hp;
+	bool same_relay = chip->z.output == Z_OUTPUT_DIRECT && chip->zxr.direct_hp;
 	int err = 0;
@@ -476,3 +476,3 @@ static int zxr_enable_speaker_pins(struct creative_chip *chip)
 	err = zxr_enable_rca_pins(chip);
-	if (cfg == ZXR_SPK_2_0)
+	if (cfg == Z_SPK_2_0)
 		err = err ?: zxr_set_output_pin(chip, ZXR_CENTER_LFE_PIN, 0);
@@ -481,3 +481,3 @@ static int zxr_enable_speaker_pins(struct creative_chip *chip)
 						AC_PINCTL_OUT_EN);
-	if (cfg < ZXR_SPK_4_0)
+	if (cfg < Z_SPK_4_0)
 		return err ?: zxr_set_output_pin(chip, ZXR_REAR_SURR_PIN, 0);
@@ -490,3 +490,3 @@ static int zxr_setup_speakers(struct creative_chip *chip)
 	/* Direct from the RCA side already has the speaker relay and DAC2PORT. */
-	bool same_relay = chip->z.output == ZXR_DIRECT && !chip->zxr.direct_hp;
+	bool same_relay = chip->z.output == Z_OUTPUT_DIRECT && !chip->zxr.direct_hp;
 	int err = 0;
@@ -521,3 +521,3 @@ static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on)
 {
-	enum zxr_dsp_playback_ref target = on ? ZXR_DSP_REF_OWNED : ZXR_DSP_REF_ABSENT;
+	enum z_dsp_playback_ref target = on ? Z_DSP_REF_OWNED : Z_DSP_REF_ABSENT;
 	int refs, host, wuh, expected, actual, err, command_err;
@@ -540,3 +540,3 @@ static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on)
 	bindings = (host ? BIT(0) : 0) | (wuh ? BIT(1) : 0);
-	if (chip->z.dsp_playback_ref == ZXR_DSP_REF_UNKNOWN) {
+	if (chip->z.dsp_playback_ref == Z_DSP_REF_UNKNOWN) {
 		if (bindings != chip->z.dsp_ref_bindings)
@@ -544,5 +544,5 @@ static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on)
 		if (refs == chip->z.dsp_ref_floor)
-			chip->z.dsp_playback_ref = ZXR_DSP_REF_ABSENT;
+			chip->z.dsp_playback_ref = Z_DSP_REF_ABSENT;
 		else if (refs == chip->z.dsp_ref_floor + 1)
-			chip->z.dsp_playback_ref = ZXR_DSP_REF_OWNED;
+			chip->z.dsp_playback_ref = Z_DSP_REF_OWNED;
 		else
@@ -574,3 +574,3 @@ static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on)
 	}
-	chip->z.dsp_playback_ref = ZXR_DSP_REF_UNKNOWN;
+	chip->z.dsp_playback_ref = Z_DSP_REF_UNKNOWN;
 	dev_warn_ratelimited(chip->dev,
```

Apply/check/build:

```sh
cd /home/darknik/work/zxr-final
git worktree add --detach /tmp/zxr-r1-wt 2d64fe7
cd /tmp/zxr-r1-wt
git apply --check /tmp/r1-u1.patch
git apply /tmp/r1-u1.patch
make -C /lib/modules/$(uname -r)/build M=$PWD modules -j4
```

---

## 3. What changed by file

| file | rename |
|---|---|
| `z.h` | all family enums/types/macros; adds `Z_WUH_ADC`/`Z_CAPTURE_TAG`; `ZXR_SPK_*`→`Z_SPK_*` |
| `z_core.c` | `Z_MAIN_CAD`/`Z_CODEC_ID`, `Z_VOLUME_*`; alias defines removed |
| `z_seq.c` | `Z_OUTPUT_DIRECT`, `Z_INFX_MASTER` |
| `z_pcm.c` | `Z_PCM_*` paths/engine constants, `Z_CAPTURE_TAG`, `Z_WUH_ADC`, `Z_OUTPUT_DIRECT` |
| `z_fx.c` | `Z_CV_*`, `Z_FX_*`, `Z_EQ_*`, `Z_MICEQ_*`, `Z_INFX_*`, `Z_SPK_*`, `Z_OUTFX_CONTROLS`, `Z_SBX_MASTER`, `Z_SCOUT`, `Z_SOUND_CM_S`, `Z_SPEAKER_CFG`, `Z_OUTPUT_*` |
| `z/z_route.c` | `Z_MAIN_CAD`, `Z_SOUND_CM_S`, `Z_SR_96` |
| `zxr/` | call sites for renamed family symbols only; card-only `ZXR_*`/`chip->zxr` unchanged |

No behavior change.

---

## 4. Remaining `ZXR_*` in family files (card-only, R3)

| file | remaining |
|---|---|
| `z_core.c` | `ZXR_DAC`, `ZXR_ACM_PIN_DAC`, `ZXR_REAR_DAC` |
| `z_pcm.c` | `ZXR_LINE_IN_PCM`, `ZXR_XCAP_OPTICAL_IN`, `ZXR_XCAP_LINE_IN` |
| `z_fx.c` | `ZXR_ACM_HP_PIN`, `ZXR_ADC`, `ZXR_FRONT_PIN` |

These are ZxR-only pin/DAC/DBpro values. RENAMES.md R3 moves them (and
`zxr_pincfgs`/`optical`/`seq_hw`/`pcm`/`fx` profiles) to `zxr/`; R1 leaves
them to keep the rename mechanical.

`zxr.h` still defines `ZXR_CAPTURE_TAG`/`ZXR_WUH_ADC` as aliases to the new
`Z_*` values for card code. `zxr_core.c` keeps `ZXR_MAIN_CAD`/`ZXR_CODEC_ID`/
`ZXR_CODEC_SUBSYS` aliases for its own card code.

---

## 5. C7b/c rebase note

The current dirty tree has C7b/c moving core/controls into `z_core.c` and
`zxr_core.c` changes. This patch is against clean `2d64fe7`; apply it before
or rebase it over C7b/c. Most renamed definitions (`ZXR_INFX_*`,
`ZXR_SPK_*`, `ZXR_FX_*`, etc.) are already in the family files at `2d64fe7`;
C7b/c only changes their location. After rebasing, rerun the rename audit:

```sh
grep -RhoE '\bZXR_[A-Za-z0-9_]+' cards/z/z*.c cards/z/z.h cards/z/z/z*.c | sort -u
```

The only expected hits are the R3 card-only values above (plus any new ones
from C7b/c).

---

## 6. ZxR acceptance gate and rollback

After applying:

```sh
tests/zxr-acceptance.sh
tests/zxr-testsuite.sh
tests/zxr-dbpro-test.sh --both
tests/zxr-v3-wuh.sh
tests/zxr-v6-miceq.sh
```

Expected logs unchanged:

```text
Z: codec-type ZxR, 20 dwords
ZxR: main codec confirmed (SSID 0x11020033)
ZxR: DSP ready (ctefx.bin, 0x40004 = 1)
```

No new warnings; `type_verbs=0` still works; C5 PCM and C6 sequence behavior
unchanged.

Rollback: `git apply -R /tmp/r1-u1.patch` or revert the commit; it is a pure
rename with no state/layout change. Remove the worktree with
`git worktree remove --force /tmp/zxr-r1-wt`.

---

## 7. Unknowns

- Compile/apply checked only against clean `2d64fe7`; C7b/c is uncommitted
  and may need a textual rebase.
- R2 (family `zxr_*` function rename) and R3 (move card data to `zxr/`) are
  not in this patch.
- No QEMU or hardware run was performed.
