# 01n — R1 rebased over C7b/c (`5b840f3`)

Rebase of the [01m](01m-r1-rename.md) R1 family rename over the current
tree. R1 renames family-shared `ZXR_*` macros/enums/types/structs to
`Z_*`/`z_*`; card-only `ZXR_*` under `cards/z/zxr/` and `chip->zxr.*`
stay. This is a pure rename: no behavior, state or layout change.
**This subagent made no source edits in the main tree; no QEMU.**

## 1. Baseline and result

When this rebase started, the main tree's `HEAD` was `b0b9ac7`
("docs: add R1 rename plan and status"), which only adds `docs/` and
`tests/` on top of `5b840f3`. Later docs/test commits in the main tree
(`3cde4f2`, `14e9d8b`) also touch no source. The source at the
`5b840f3` commit is the baseline, so the diff is generated against
**`5b840f3`** and contains source changes only.

| item | value |
|---|---|
| baseline | `5b840f3` (C7b/C7c applied) |
| patch | `/tmp/opencode/01n-r1-rebased.patch` (reproduced in §8) |
| patch size | 2836 lines; 11 files; +610 / -610 |
| patch sha256 | `665c785a3e2eb06dee624a58625a36f37a74d568584e9eef09c6e88e75662947` |
| `git apply --check` on clean `5b840f3` | **exit 0** |
| clean build in temp worktree | **exit 0, 0 warnings** |
| QEMU / hardware | none performed |

## 2. Rebase method

The 01m patch was extracted verbatim from the fenced block in
`01m-r1-rename.md` (`/tmp/opencode/r1-u1.patch`). On a detached worktree
at `5b840f3` the patch applies to every file except one hunk:

- `cards/z/zxr/zxr_core.c` was the only conflicting file. Its first two
  hunks apply with offsets `-2` / `-95`; hunk 3
  (`@@ -407,3 +407,3 @@ int creative_zxr_bind_playback(...)`) fails because
  C7b/c moved `creative_zxr_bind_playback()` from `zxr_core.c` into
  `z_core.c`. The same rename was applied at its new home
  (`z_core.c:414`: `chip->z.output == Z_OUTPUT_DIRECT`).
- All other files (including `z.h`, `z_core.c`, `z_fx.c`, `z_pcm.c`,
  `z_seq.c`, `z/z_route.c`, `zxr.h`, `zxr_fx.c`, `zxr_pcm.c`,
  `zxr_seq.c`) applied/checked cleanly with line offsets.

C7b/c also moved ZxR output, jack, debugfs and control code from
`zxr_core.c` into `z_core.c`. Those new call sites did not exist when
R1 was generated, so the documented R1 map was applied to them as well:

| new C7b/c site | rename applied |
|---|---|
| `z_core.c` output control (`zxr_output_info/_put`, `zxr_apply_output`) | `enum zxr_output` → `enum z_output`; `ZXR_HEADPHONES`/`ZXR_SPEAKERS`/`ZXR_DIRECT` → `Z_OUTPUT_*` |
| `z_core.c` Output Select kcontrol | `zxr_output` / `&zxr_output` → `z_output` / `&z_output` |
| `z_core.c` debugfs `main_adcs[]` | `ZXR_WUH_ADC` → `Z_WUH_ADC` |
| `z_core.c` `creative_zxr_bind_playback()` | `ZXR_DIRECT` → `Z_OUTPUT_DIRECT` |
| `zxr_core.c` forward declaration of `zxr_apply_infx()` | `struct zxr_infx_state` → `struct z_infx_state` |

Deliberately **not** renamed, preserving R1's scope:

- `cards/z/zxr/zxr_core.c` keeps its `ZXR_MAIN_CAD` / `ZXR_CODEC_ID`
  aliases and its card-local `ZXR_SR_*` / `ZXR_VOLUME_*` macros.
- Card-only `ZXR_*` pin/DAC/jack/capture values stay `ZXR_*` (see §5).
- Family `zxr_*` function names, `struct zxr_outfx_state`,
  `struct zxr_outfx_param` and `zxr_outfx_*` functions stay for R2.
- `chip->zxr.*` is untouched.

The 01m rule that `ZXR_SR_16/48/96` is renamed **only in family files**
was honored: `zxr_core.c` keeps `ZXR_SR_96` (and `ZXR_SR_192`), while
`z/z_route.c` uses `Z_SR_96`.

## 3. Changed files

```text
 cards/z/z.h            | 108 ++++----
 cards/z/z/z_route.c    |  14 +-
 cards/z/z_core.c       |  96 ++++---
 cards/z/z_fx.c         | 724 ++++++++++++++++++++++++-------------------------
 cards/z/z_pcm.c        | 208 +++++++-------
 cards/z/z_seq.c        |   4 +-
 cards/z/zxr/zxr.h      |   6 +-
 cards/z/zxr/zxr_core.c |  24 +-
 cards/z/zxr/zxr_fx.c   |  14 +-
 cards/z/zxr/zxr_pcm.c  |   4 +-
 cards/z/zxr/zxr_seq.c  |  18 +-
 11 files changed, 610 insertions(+), 610 deletions(-)
```

Per file (same content as 01m, plus the C7b/c relocation fixes):

| file | rename |
|---|---|
| `z.h` | family enums/types/macros; adds `Z_CAPTURE_TAG`/`Z_WUH_ADC`; `ZXR_SPK_*` → `Z_SPK_*`; `struct zxr_outfx` → `struct z_outfx` |
| `z_core.c` | `Z_MAIN_CAD`/`Z_CODEC_ID`, `Z_VOLUME_*`; aliases removed; C7b/c output/jack/debugfs call sites renamed |
| `z_fx.c` | `Z_CV_*`, `Z_FX_*`, `Z_EQ_*`, `Z_MICEQ_*`, `Z_INFX_*`, `Z_SPK_*`, `Z_OUTFX_CONTROLS`, `Z_SBX_MASTER`, `Z_SCOUT`, `Z_SOUND_CM_S`, `Z_SPEAKER_CFG`, `Z_OUTPUT_*` |
| `z_pcm.c` | `Z_PCM_*` paths/engine constants, `Z_CAPTURE_TAG`, `Z_WUH_ADC`, `Z_OUTPUT_*` |
| `z_seq.c` | `Z_OUTPUT_DIRECT`, `Z_INFX_MASTER` |
| `z/z_route.c` | `Z_MAIN_CAD`, `Z_SOUND_CM_S`, `Z_SR_96` |
| `zxr/*` | call sites for renamed family symbols only |

## 4. Verification

```sh
cd /home/darknik/work/zxr-final
git worktree add --detach /tmp/opencode/zxr-r1-verify 5b840f3
cd /tmp/opencode/zxr-r1-verify
git apply --check /tmp/opencode/01n-r1-rebased.patch   # exit 0
git apply          /tmp/opencode/01n-r1-rebased.patch   # exit 0
make -C /lib/modules/$(uname -r)/build M=$PWD modules -j4
```

Results in the temp worktree:

- `git apply --check`: **exit 0** on clean `5b840f3`.
- `git apply`: clean.
- `git diff --check`: clean (no whitespace errors).
- `make ... modules -j4` (kernel `7.3.6-200.fc44.x86_64`):
  **exit 0, 0 warnings**, `snd-hda-codec-creative.ko` built
  (9,219,656 bytes). Only the usual "Skipping BTF generation" notice.
- `git apply -R --check` against the applied tree: **exit 0**, so the
  patch rolls back cleanly.

No QEMU or hardware run was performed.

## 5. Rename audit

Audit command (same as 01m §5):

```sh
grep -RhoE '\bZXR_[A-Za-z0-9_]+' \
  cards/z/z*.c cards/z/z.h cards/z/z/z*.c | sort -u
```

Result after the rebase — only card-only ZxR pin/DAC/jack/capture data
remains; no family-shared renamed name is left:

```text
ZXR_ACM_HP_PIN          ZXR_JACK_CACHE_MS       ZXR_REAR_HP_PIN
ZXR_ACM_PIN_DAC         ZXR_JACK_PIN            ZXR_REAR_SURR_PIN
ZXR_ADC                 ZXR_JACK_SAMPLES        ZXR_WUH_PIN
ZXR_CAPTURE_MAX         ZXR_JACK_SAMPLE_US      ZXR_XCAP_LINE_IN
ZXR_CAPTURE_ZERO_DB     ZXR_JACK_SAMPLE_US_MAX  ZXR_XCAP_OPTICAL_IN
ZXR_CENTER_LFE_PIN      ZXR_LINE_IN_PCM
ZXR_DAC                 ZXR_MIC_BOOST_MAX
ZXR_DBPRO_CAD           ZXR_MIC_PIN
ZXR_DECODE_LOOP         ZXR_PIN_SENSE_PRESENT
ZXR_DIRECT_DAC          ZXR_REAR_DAC
ZXR_FRONT_PIN           ZXR_HEADPHONE_PIN_ON
```

By file:

| file | remaining `ZXR_*` |
|---|---|
| `z.h` | none |
| `z_core.c` | `ZXR_DAC`, `ZXR_ACM_PIN_DAC`, `ZXR_REAR_DAC`, `ZXR_FRONT_PIN`, `ZXR_REAR_HP_PIN`, `ZXR_ACM_HP_PIN`, `ZXR_CENTER_LFE_PIN`, `ZXR_REAR_SURR_PIN`, `ZXR_MIC_PIN`, `ZXR_DIRECT_DAC`, `ZXR_DECODE_LOOP`, `ZXR_ADC`, `ZXR_WUH_PIN`, `ZXR_DBPRO_CAD`, `ZXR_PIN_SENSE_PRESENT`, `ZXR_JACK_*`, `ZXR_HEADPHONE_PIN_ON`, `ZXR_CAPTURE_ZERO_DB`, `ZXR_CAPTURE_MAX`, `ZXR_MIC_BOOST_MAX`, `ZXR_XCAP_LINE_IN`, `ZXR_XCAP_OPTICAL_IN` |
| `z_fx.c` | `ZXR_ADC`, `ZXR_ACM_HP_PIN`, `ZXR_FRONT_PIN` |
| `z_pcm.c` | `ZXR_LINE_IN_PCM`, `ZXR_XCAP_LINE_IN`, `ZXR_XCAP_OPTICAL_IN` |
| `z_seq.c`, `z/z_route.c` | none |

The 01m §4 baseline expected `ZXR_DAC`/`ZXR_ACM_PIN_DAC`/`ZXR_REAR_DAC`
in `z_core.c`, the line-in/XCAP names in `z_pcm.c`, and
`ZXR_ADC`/`ZXR_ACM_HP_PIN`/`ZXR_FRONT_PIN` in `z_fx.c`. C7b/c moved
more card-local `zxr_core.c`/`zxr.h` values into `z_core.c`; those are
the additional hits now seen there (`ZXR_JACK_*`,
`ZXR_PIN_SENSE_PRESENT`, `ZXR_HEADPHONE_PIN_ON`, `ZXR_CAPTURE_*`,
`ZXR_MIC_BOOST_MAX`, `ZXR_DBPRO_CAD`, `ZXR_DIRECT_DAC`,
`ZXR_DECODE_LOOP`, the extra pin nids). They are still ZxR card data and
are R3 material, not R1 renames.

Strict gate note: `tests/z-family-names.sh` (RENAMES rules 1–4) still
fails after R1 — 876 offending lines, 2 files clean. That is expected at
the R1 checkpoint: the script forbids **all** `zxr_`/`ZXR_` tokens in
family files, while R1 intentionally leaves `zxr_*` function names for
R2 and card-only `ZXR_*` values for R3. The R1 acceptance criterion is
the grep audit above, not that script.

## 6. ZxR acceptance gate and rollback

Gate to run later on hardware (not run here; no QEMU):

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

No new warnings; `type_verbs=0` still works; C5 PCM and C6 sequence
behavior unchanged.

Rollback: `git apply -R /tmp/opencode/01n-r1-rebased.patch` (verified
with `git apply -R --check`), or revert the commit. It is a pure rename
with no state/layout change. Remove worktrees with:

```sh
git worktree remove --force /tmp/opencode/zxr-r1-rebase
git worktree remove --force /tmp/opencode/zxr-r1-verify
```

## 7. Unknowns / residual

- Compile/apply verified only; no QEMU or hardware.
- C7b/c duplicated card-local `ZXR_*` constants into `z_core.c`. They
  remain `ZXR_*` by design until R3 relocates them to `zxr/`.
- R2 (family `zxr_*` function rename) and R3 (move card data to `zxr/`)
  are not part of this patch.
- `tests/z-family-names.sh` is a post-R3 gate; it is not expected to pass
  at this checkpoint.

## 8. Patch

Apply with `git apply` from the repository root at `5b840f3`.

```diff
diff --git a/cards/z/z.h b/cards/z/z.h
index 245521d..9f75a22 100644
--- a/cards/z/z.h
+++ b/cards/z/z.h
@@ -22,12 +22,14 @@ struct creative_chip;
 #define Z_SR_48			0x09
 #define Z_SR_96			0x0b
 #define Z_CAPTURE_ZERO_DB	0x5a
+#define Z_CAPTURE_TAG		2
+#define Z_WUH_ADC		0x0a
 
 struct snd_kcontrol;
 struct snd_pcm;
 struct snd_pcm_runtime;
 struct creative_xcap;
-struct zxr_outfx;
+struct z_outfx;
 
 /* PCM device map and limits. A card descriptor may point at its own row;
  * a NULL descriptor uses the Z/Zx/Z SE default (PCM 0/2/3/4, no Direct). */
@@ -88,73 +90,73 @@ enum z_card_id {
 
 /* Family-shared ZxR/Z/Zx/Z SE types (names keep the ZxR prefix until the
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
 	void *bdl;
 	dma_addr_t addr;
 	size_t size;
 };
 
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
 	 * Mic EQ: enable at VIP 0x95/0x13 and eight band gains at
 	 * 0x95/0x14..0x1b (float dB). The state is signed because the gains
 	 * are negative below flat; see creative_zxr_infx.c.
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
 
 /*
@@ -162,7 +164,7 @@ struct zxr_infx_state {
  * with .fx == NULL exposes no InFX controls and applies no requests.
  */
 struct z_fx_profile {
-	const struct zxr_infx_state *infx_defaults;
+	const struct z_infx_state *infx_defaults;
 	bool infx;
 	bool mic_eq;
 	/*
@@ -184,7 +186,7 @@ struct z_fx_profile {
 struct z_state {
 	struct mutex		mutex;
 	spinlock_t		start_lock; /* PCM START versus route changes */
-	struct zxr_retained_dma	retained[ZXR_PCM_COUNT];
+	struct z_retained_dma	retained[Z_PCM_COUNT];
 	bool			in_reset; /* confirmed GCTL reset; under mutex */
 	bool			codec_valid;
 	bool			streams_touched;
@@ -193,14 +195,14 @@ struct z_state {
 	bool			optical_touched;
 	bool			optical_retry_blocked;
 	bool			optical_nonaudio;
-	enum zxr_output		output; /* under mutex */
+	enum z_output		output; /* under mutex */
 	bool			output_valid; /* under start_lock */
 	bool			processed_route_ready; /* under mutex */
 	u8			src_clock; /* last verified clock, 0 if unknown */
 	u8			playback_nid; /* tag programmed or attempted */
 	bool			direct_cleanup; /* Direct pin and stream 0x14 */
 	bool			direct_hp; /* Direct follows Headphones (ACM) */
-	enum zxr_dsp_playback_ref dsp_playback_ref; /* under mutex */
+	enum z_dsp_playback_ref dsp_playback_ref; /* under mutex */
 	u8			dsp_ref_floor; /* count without our reference */
 	u8			dsp_ref_bindings; /* active 0x05 and 0x0b */
 	u8			volume[2]; /* HDA amp steps, under mutex */
@@ -208,7 +210,7 @@ struct z_state {
 	 * volume. Under mutex.
 	 */
 	bool			muted;
-	u8			speaker_cfg; /* enum zxr_speaker_cfg, under mutex */
+	u8			speaker_cfg; /* enum z_speaker_cfg, under mutex */
 	bool			hp_high_gain; /* under mutex */
 	bool			hp_gain_valid; /* under mutex */
 	/* User's 600 ohm request; survives output switches and suspend. The
@@ -232,14 +234,14 @@ struct z_state {
 	bool			line_in_prepared; /* under mutex */
 	bool			mic_needs_setup; /* under mutex */
 	/* In the applied state, MASTER is the effective VIP route. */
-	struct zxr_infx_state	infx_requested, infx_applied;
+	struct z_infx_state	infx_requested, infx_applied;
 	bool			infx_valid;
 	bool			capture_primed; /* under mutex */
 	bool			capture_diag_done; /* under mutex */
 	struct snd_pcm		*wuh_pcm;
 	u16			wuh_format;
 	bool			wuh_pin_touched; /* under mutex */
-	struct zxr_outfx	*outfx; /* under mutex */
+	struct z_outfx	*outfx; /* under mutex */
 	/* Mic Monitor: the requested ALSA switch state, its 0..100 level, and
 	 * the two internal mic-to-output loopbacks' applied state (0x37 req 8
 	 * and 0x10). Under mutex.
diff --git a/cards/z/z/z_route.c b/cards/z/z/z_route.c
index e23dd84..211d165 100644
--- a/cards/z/z/z_route.c
+++ b/cards/z/z/z_route.c
@@ -177,7 +177,7 @@ int __maybe_unused z_set_pin_configs(struct creative_chip *chip)
 		}
 	}
 	for (i = 0; i < d->pincfg_count; i++) {
-		err = zxr_read(chip, ZXR_MAIN_CAD, d->pincfg[i].nid,
+		err = zxr_read(chip, Z_MAIN_CAD, d->pincfg[i].nid,
 			       AC_VERB_GET_CONFIG_DEFAULT, 0, &got);
 		if (err)
 			dev_warn(chip->dev, "Z: pin 0x%02x read failed (%d)\n",
@@ -225,11 +225,11 @@ static int z_gpio_std_set(struct creative_chip *chip, u8 pin, bool value)
 	u32 dir, mask, data;
 	int err;
 
-	err = zxr_read(chip, ZXR_MAIN_CAD, 1,
+	err = zxr_read(chip, Z_MAIN_CAD, 1,
 		       AC_VERB_GET_GPIO_DIRECTION, 0, &dir);
-	err = err ?: zxr_read(chip, ZXR_MAIN_CAD, 1,
+	err = err ?: zxr_read(chip, Z_MAIN_CAD, 1,
 			      AC_VERB_GET_GPIO_MASK, 0, &mask);
-	err = err ?: zxr_read(chip, ZXR_MAIN_CAD, 1,
+	err = err ?: zxr_read(chip, Z_MAIN_CAD, 1,
 			      AC_VERB_GET_GPIO_DATA, 0, &data);
 	if (err)
 		return err;
@@ -359,7 +359,7 @@ int z_route_init(struct creative_chip *chip)
 			 z_hw_stage);
 		return 0;
 	}
-	err = zxr_playback_route(chip, 0x91, ZXR_SR_96);
+	err = zxr_playback_route(chip, 0x91, Z_SR_96);
 	if (err)
 		return err;
 	err = zxr_remap(chip, 0x14, z_route_14, ARRAY_SIZE(z_route_14));
@@ -374,10 +374,10 @@ u32 z_spk_delay_val(struct creative_chip *chip,
 	const struct z_card_desc *d = z_card(chip);
 	u16 base_us = d && i < ARRAY_SIZE(d->calib_delay_us) ?
 		      d->calib_delay_us[i] : 0;
-	s32 base = ZXR_SOUND_CM_S * base_us / 100;
+	s32 base = Z_SOUND_CM_S * base_us / 100;
 
 	return fx_f32(spk->distance[i] * 10000 + base,
-		      ZXR_SOUND_CM_S * 10000U);
+		      Z_SOUND_CM_S * 10000U);
 }
 
 static void __maybe_unused z_check_tables(void)
diff --git a/cards/z/z_core.c b/cards/z/z_core.c
index 297b5af..4ab4fc5 100644
--- a/cards/z/z_core.c
+++ b/cards/z/z_core.c
@@ -16,13 +16,11 @@
 #include "ca0132_regs.h"
 #include "creative.h"
 
-#define ZXR_MAIN_CAD		Z_MAIN_CAD
-#define ZXR_CODEC_ID		Z_CODEC_ID
 #define ZXR_DAC			0x02
 #define ZXR_ACM_PIN_DAC		0x03
 #define ZXR_REAR_DAC		0x04
-#define ZXR_VOLUME_MAX		0x5a
-#define ZXR_VOLUME_DEFAULT	(ZXR_VOLUME_MAX - 36)
+#define Z_VOLUME_MAX		0x5a
+#define Z_VOLUME_DEFAULT	(Z_VOLUME_MAX - 36)
 
 /* Card pin macros duplicated while the family/card split is mechanical. */
 #define ZXR_FRONT_PIN		0x0b
@@ -75,7 +73,7 @@ static int zxr_set_capture(struct creative_chip *chip, const u8 volume[2],
 static int zxr_outfx_bypass(struct creative_chip *chip);
 static int zxr_outfx_send_xbass(struct creative_chip *chip);
 static void zxr_outfx_xbass_swap(struct creative_chip *chip,
-				 enum zxr_output from, enum zxr_output to);
+				 enum z_output from, enum z_output to);
 static int zxr_headphone_config(struct creative_chip *chip);
 static int zxr_line_in_mute_get(struct snd_kcontrol *kc,
 				struct snd_ctl_elem_value *value);
@@ -97,7 +95,7 @@ static int zxr_write(struct creative_chip *chip, u8 nid, u16 verb, u16 val)
 {
 	u32 response;
 
-	return zxr_read(chip, ZXR_MAIN_CAD, nid, verb, val, &response);
+	return zxr_read(chip, Z_MAIN_CAD, nid, verb, val, &response);
 }
 
 static int zxr_chip_verb(struct creative_chip *chip, u16 verb, u8 val)
@@ -112,7 +110,7 @@ static int zxr_codec_id(struct creative_chip *chip, u8 cad, u32 *ssid)
 
 	err = zxr_read(chip, cad, 0, AC_VERB_PARAMETERS, AC_PAR_VENDOR_ID,
 		       &vendor);
-	if (err || vendor != ZXR_CODEC_ID)
+	if (err || vendor != Z_CODEC_ID)
 		return err ?: -ENODEV;
 	err = zxr_read(chip, cad, 0, AC_VERB_PARAMETERS, AC_PAR_SUBSYSTEM_ID,
 		       ssid);
@@ -166,7 +164,7 @@ static int zxr_volume_info(struct snd_kcontrol *kc,
 	info->type = SNDRV_CTL_ELEM_TYPE_INTEGER;
 	info->count = 2;
 	info->value.integer.min = 0;
-	info->value.integer.max = ZXR_VOLUME_MAX;
+	info->value.integer.max = Z_VOLUME_MAX;
 	return 0;
 }
 
@@ -201,8 +199,8 @@ static int zxr_volume_put(struct snd_kcontrol *kc,
 	bool changed;
 	int err;
 
-	if (left < 0 || left > ZXR_VOLUME_MAX ||
-	    right < 0 || right > ZXR_VOLUME_MAX)
+	if (left < 0 || left > Z_VOLUME_MAX ||
+	    right < 0 || right > Z_VOLUME_MAX)
 		return -EINVAL;
 	volume[0] = left;
 	volume[1] = right;
@@ -307,7 +305,7 @@ static int zxr_jack_sample_locked(struct creative_chip *chip, u8 nid,
 	int err;
 
 	for (i = 0; i < ZXR_JACK_SAMPLES; i++) {
-		err = zxr_read(chip, ZXR_MAIN_CAD, nid,
+		err = zxr_read(chip, Z_MAIN_CAD, nid,
 			       AC_VERB_GET_PIN_SENSE, 0, &sense);
 		if (err)
 			return err;
@@ -413,7 +411,7 @@ int creative_zxr_unbind_playback(struct creative_chip *chip)
 int creative_zxr_bind_playback(struct creative_chip *chip, u16 format,
 			       u8 tag, unsigned int rate)
 {
-	bool direct = chip->z.output == ZXR_DIRECT;
+	bool direct = chip->z.output == Z_OUTPUT_DIRECT;
 	u8 nid = direct ? ZXR_DIRECT_DAC : ZXR_DAC;
 	u32 binding;
 	int err;
@@ -452,7 +450,7 @@ int creative_zxr_bind_playback(struct creative_chip *chip, u16 format,
 		err = zxr_write(chip, nid, AC_VERB_SET_CHANNEL_STREAMID, tag << 4);
 	}
 	if (direct) {
-		err = err ?: zxr_read(chip, ZXR_MAIN_CAD, nid, AC_VERB_GET_CONV, 0, &binding);
+		err = err ?: zxr_read(chip, Z_MAIN_CAD, nid, AC_VERB_GET_CONV, 0, &binding);
 		if (!err && binding != (u32)tag << 4)
 			err = -EIO;
 		err = err ?: zxr_direct_route(chip, rate);
@@ -493,12 +491,12 @@ static int zxr_playback_stream_format_show(struct seq_file *m, void *unused)
 		err = -ENODATA;
 		goto unlock;
 	}
-	err = zxr_read(chip, ZXR_MAIN_CAD, nid, AC_VERB_GET_STREAM_FORMAT, 0,
+	err = zxr_read(chip, Z_MAIN_CAD, nid, AC_VERB_GET_STREAM_FORMAT, 0,
 		       &response);
 	if (err)
 		goto unlock;
 
-	seq_printf(m, "codec=0x%02x\nnid=0x%02x\n", ZXR_MAIN_CAD, nid);
+	seq_printf(m, "codec=0x%02x\nnid=0x%02x\n", Z_MAIN_CAD, nid);
 	seq_printf(m, "prepared_format=0x%04x\nconverter_format=0x%04x\n",
 		   format, response);
 unlock:
@@ -557,12 +555,12 @@ static ssize_t zxr_dbg_cmd_write(struct file *f, const char __user *ubuf,
 			return -EINVAL;
 		cad = (v >> 28) & 0xf;
 		nid = (v >> 20) & 0xff;
-		if ((cad != ZXR_MAIN_CAD && cad != ZXR_DBPRO_CAD) ||
+		if ((cad != Z_MAIN_CAD && cad != ZXR_DBPRO_CAD) ||
 		    !zxr_dbg_read_verb(v))
 			return -EINVAL;
 	} else if (!strncmp(buf, "r ", 2)) {
 		n = sscanf(buf + 2, "%x %x %x %x", &cad, &nid, &vid, &payload);
-		if (n < 3 || cad < ZXR_MAIN_CAD || cad > ZXR_DBPRO_CAD ||
+		if (n < 3 || cad < Z_MAIN_CAD || cad > ZXR_DBPRO_CAD ||
 		    nid > 0xff || vid > 0xfff ||
 		    (vid <= 0xf ? payload > 0xffff : payload > 0xff))
 			return -EINVAL;
@@ -571,7 +569,7 @@ static ssize_t zxr_dbg_cmd_write(struct file *f, const char __user *ubuf,
 			return -EINVAL;
 	} else if (!strncmp(buf, "params ", 7)) {
 		n = sscanf(buf + 7, "%x %x %x", &cad, &nid, &payload);
-		if (n != 3 || cad < ZXR_MAIN_CAD || cad > ZXR_DBPRO_CAD ||
+		if (n != 3 || cad < Z_MAIN_CAD || cad > ZXR_DBPRO_CAD ||
 		    nid > 0xff || payload > 0xff)
 			return -EINVAL;
 		v = creative_verb(cad, nid, AC_VERB_PARAMETERS, payload);
@@ -693,7 +691,7 @@ static int zxr_dbg_state_show(struct seq_file *m, void *unused)
 		{ ZXR_WUH_PIN, "What U Hear" },
 	}, main_adcs[] = {
 		{ ZXR_ADC, "mic ADC 0x07" },
-		{ ZXR_WUH_ADC, "WUH ADC 0x0a" },
+		{ Z_WUH_ADC, "WUH ADC 0x0a" },
 	}, dbpro_pins[] = {
 		{ 0x0c, "optical out" },
 		{ 0x0e, "optical in" },
@@ -725,8 +723,8 @@ static int zxr_dbg_state_show(struct seq_file *m, void *unused)
 		   READ_ONCE(chip->dsp_done) ? "up" : "down",
 		   chip->card_hung ? ", card STOPPED ANSWERING" : "",
 		   chip->card_gone ? ", card GONE" : "",
-		   chip->z.output == ZXR_DIRECT ? "Direct Stereo" :
-		   chip->z.output == ZXR_SPEAKERS ? "Speakers" : "Headphones",
+		   chip->z.output == Z_OUTPUT_DIRECT ? "Direct Stereo" :
+		   chip->z.output == Z_OUTPUT_SPEAKERS ? "Speakers" : "Headphones",
 		   chip->z.output_valid ? "" : " (invalid)",
 		   READ_ONCE(chip->pb_format), chip->z.playback_nid,
 		   READ_ONCE(chip->cap_format), READ_ONCE(chip->z.wuh_format));
@@ -760,11 +758,11 @@ static int zxr_dbg_state_show(struct seq_file *m, void *unused)
 
 	seq_puts(m, "codec 1:\n");
 	for (i = 0; i < ARRAY_SIZE(main_pins); i++)
-		if (!zxr_dbg_node(m, chip, ZXR_MAIN_CAD, main_pins[i].nid,
+		if (!zxr_dbg_node(m, chip, Z_MAIN_CAD, main_pins[i].nid,
 				  main_pins[i].name))
 			goto out;
 	for (i = 0; i < ARRAY_SIZE(main_adcs); i++)
-		if (!zxr_dbg_node(m, chip, ZXR_MAIN_CAD, main_adcs[i].nid,
+		if (!zxr_dbg_node(m, chip, Z_MAIN_CAD, main_adcs[i].nid,
 				  main_adcs[i].name))
 			goto out;
 
@@ -871,13 +869,13 @@ static bool zxr_direct_available(const struct creative_chip *chip)
 	return z_has_cap(chip, Z_CAP_DIRECT) && p->direct_pcm != 0xff;
 }
 
-static int zxr_apply_output(struct creative_chip *chip, enum zxr_output output)
+static int zxr_apply_output(struct creative_chip *chip, enum z_output output)
 {
 	int err;
 
 	err = zxr_mute_pins(chip);
 	err = err ?: zxr_scp(chip, 0x96, 0x3a, 0x3f800000);
-	if (output == ZXR_DIRECT) {
+	if (output == Z_OUTPUT_DIRECT) {
 		err = err ?: zxr_outfx_bypass(chip);
 		if (!err) {
 			/* A timed-out stop may already have removed the route. */
@@ -891,8 +889,8 @@ static int zxr_apply_output(struct creative_chip *chip, enum zxr_output output)
 		 * not re-drive that GPIO (or reset 600 Ohm); only a Direct entry
 		 * from the other output needs the relay switch.
 		 */
-		if ((chip->zxr.direct_hp && chip->z.output == ZXR_HEADPHONES) ||
-		    (!chip->zxr.direct_hp && chip->z.output == ZXR_SPEAKERS))
+		if ((chip->zxr.direct_hp && chip->z.output == Z_OUTPUT_HEADPHONES) ||
+		    (!chip->zxr.direct_hp && chip->z.output == Z_OUTPUT_SPEAKERS))
 			return err;
 		/* Unmute during prepare, once the new converter is ready. */
 		return err ?: (chip->zxr.direct_hp ?
@@ -901,19 +899,19 @@ static int zxr_apply_output(struct creative_chip *chip, enum zxr_output output)
 	if (!chip->z.processed_route_ready)
 		err = err ?: zxr_restore_processed_route(chip);
 	/* Headphones: 0 plain, 1.0 when SBX drives the virtualizer. */
-	if (output == ZXR_HEADPHONES)
+	if (output == Z_OUTPUT_HEADPHONES)
 		err = err ?: zxr_headphone_config(chip);
 	err = err ?: zxr_outfx_send_xbass(chip);
-	return err ?: zxr_setup_output(chip, output == ZXR_SPEAKERS);
+	return err ?: zxr_setup_output(chip, output == Z_OUTPUT_SPEAKERS);
 }
 
 static int zxr_output_info(struct snd_kcontrol *kc,
 			   struct snd_ctl_elem_info *info)
 {
 	static const char * const names[] = {
-		[ZXR_HEADPHONES] = "Headphones",
-		[ZXR_SPEAKERS] = "Speakers",
-		[ZXR_DIRECT] = "Direct Stereo",
+		[Z_OUTPUT_HEADPHONES] = "Headphones",
+		[Z_OUTPUT_SPEAKERS] = "Speakers",
+		[Z_OUTPUT_DIRECT] = "Direct Stereo",
 	};
 	struct creative_chip *chip = snd_kcontrol_chip(kc);
 	unsigned int count = zxr_direct_available(chip) ?
@@ -939,20 +937,20 @@ static int zxr_output_put(struct snd_kcontrol *kc,
 	struct creative_chip *chip = snd_kcontrol_chip(kc);
 	unsigned int output = value->value.enumerated.item[0];
 	struct snd_pcm_runtime *runtime;
-	enum zxr_output previous;
+	enum z_output previous;
 	bool previous_direct_hp;
 	bool change_dac;
 	bool renegotiate;
 	int err, recovery, retries = 0;
 
-	if (output > ZXR_DIRECT ||
-	    (output == ZXR_DIRECT && !zxr_direct_available(chip)))
+	if (output > Z_OUTPUT_DIRECT ||
+	    (output == Z_OUTPUT_DIRECT && !zxr_direct_available(chip)))
 		return -EINVAL;
 retry:
 	mutex_lock(&chip->z.mutex);
 	previous = chip->z.output;
 	previous_direct_hp = chip->zxr.direct_hp;
-	change_dac = (previous == ZXR_DIRECT) != (output == ZXR_DIRECT);
+	change_dac = (previous == Z_OUTPUT_DIRECT) != (output == Z_OUTPUT_DIRECT);
 	err = zxr_mixer_ready(chip);
 	if (err || (chip->z.output_valid && output == previous))
 		goto out;
@@ -981,7 +979,7 @@ retry:
 	 * OPEN keeps a stale rate; there is nothing to stop, let it through.
 	 * hw_params cannot change runtime->rate while buffer_mutex is held.
 	 */
-	renegotiate = previous == ZXR_DIRECT && output != ZXR_DIRECT && runtime &&
+	renegotiate = previous == Z_OUTPUT_DIRECT && output != Z_OUTPUT_DIRECT && runtime &&
 		      runtime->state != SNDRV_PCM_STATE_OPEN &&
 		      runtime->rate > 96000;
 	if (renegotiate) {
@@ -992,8 +990,8 @@ retry:
 				     "ZxR: leaving Direct with a %u Hz stream on PCM %u; stopping it for the %s, reopen at 96 kHz\n",
 				     runtime->rate,
 				     chip->playback_substream->pcm->device,
-				     output == ZXR_HEADPHONES ? "headphones" :
-				     output == ZXR_SPEAKERS ? "speakers" : "new output");
+				     output == Z_OUTPUT_HEADPHONES ? "headphones" :
+				     output == Z_OUTPUT_SPEAKERS ? "speakers" : "new output");
 	}
 	if (change_dac || !chip->z.output_valid) {
 		zxr_output_valid(chip, false);
@@ -1011,21 +1009,21 @@ retry:
 	 * the old pin selection until creative_zxr_unbind_playback() above has
 	 * muted the pin that actually carried the previous Direct stream.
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
 	zxr_outfx_xbass_swap(chip, previous, output);
 	err = zxr_apply_output(chip, output);
 	if (err) {
 		dev_warn_ratelimited(chip->dev,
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
 		recovery = zxr_apply_output(chip, previous);
 		if (recovery) {
@@ -1054,7 +1052,7 @@ out:
 	return err;
 }
 
-static const struct snd_kcontrol_new zxr_output = {
+static const struct snd_kcontrol_new z_output = {
 	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
 	.name = "Output Select",
 	.info = zxr_output_info,
@@ -1158,7 +1156,7 @@ static int zxr_monitor_put(struct snd_kcontrol *kc,
 		chip->z.monitor = on;
 		err = 1;
 		dev_info(chip->dev, "ZxR: Mic Monitor %s%s\n", on ? "on" : "off",
-			 on && chip->z.output == ZXR_DIRECT ?
+			 on && chip->z.output == Z_OUTPUT_DIRECT ?
 			 " (stored; Direct Stereo has no DSP monitor)" : "");
 	}
 out:
diff --git a/cards/z/z_fx.c b/cards/z/z_fx.c
index a399769..1158f12 100644
--- a/cards/z/z_fx.c
+++ b/cards/z/z_fx.c
@@ -3,19 +3,19 @@
 // The ZxR profile lives in cards/z/zxr/zxr_fx.c; cards without a profile
 // (Z/Zx/Z SE until measured) expose no InFX controls and apply no requests.
 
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
  * The Windows DSP command map proves the Mic EQ gain group is a float in
  * dB with 0.1 dB panel resolution (13-dsp-command-map.md 3.1), but the
@@ -24,8 +24,8 @@
  * so expose +/-12 dB in 0.1 dB steps, the same convention as the proven
  * Graphic EQ control. Flat is 0 and the equalizer starts off.
  */
-#define ZXR_MICEQ_GAIN_MIN	(-120)	/* tenths of a dB */
-#define ZXR_MICEQ_GAIN_MAX	120
+#define Z_MICEQ_GAIN_MIN	(-120)	/* tenths of a dB */
+#define Z_MICEQ_GAIN_MAX	120
 
 /* num/den as IEEE-754 single bits, without the FPU.  Same conversion as the
  * AE family's fx_f32(), kept local so z_fx.c does not depend on AE code.
@@ -94,18 +94,18 @@ static const char *z_fx_tag(const struct creative_chip *chip)
 
 static int zxr_voice_switch(struct creative_chip *chip, u8 request, bool on)
 {
-	return zxr_effect_scp(chip, ZXR_CV_MODULE, request, on ? 0x3f800000 : 0);
+	return zxr_effect_scp(chip, Z_CV_MODULE, request, on ? 0x3f800000 : 0);
 }
 
 static bool zxr_voice_changed(const s16 *old, const s16 *next,
-			      enum zxr_infx_control id)
+			      enum z_infx_control id)
 {
 	return !old || old[id] != next[id];
 }
 
 static bool zxr_voice_param_changed(const s16 *old, const s16 *next,
-				    enum zxr_infx_control sw,
-				    enum zxr_infx_control param)
+				    enum z_infx_control sw,
+				    enum z_infx_control param)
 {
 	return next[sw] && (zxr_voice_changed(old, next, sw) ||
 			    zxr_voice_changed(old, next, param));
@@ -115,26 +115,26 @@ static int zxr_voice_morph(struct creative_chip *chip, const s16 *next,
 			   const s16 *old)
 {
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
 	}
 
 	presets = creative_voicefx_presets(&count);
 	if (preset >= count)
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
 
 /*
@@ -152,24 +152,24 @@ static int zxr_voice_morph(struct creative_chip *chip, const s16 *next,
 static int zxr_miceq_apply(struct creative_chip *chip, const s16 *next,
 			   const s16 *old)
 {
-	bool enable = zxr_voice_changed(old, next, ZXR_INFX_MICEQ);
+	bool enable = zxr_voice_changed(old, next, Z_INFX_MICEQ);
 	unsigned int i;
 	int err = 0;
 
-	if (!next[ZXR_INFX_MICEQ])
-		return enable ? zxr_voice_switch(chip, ZXR_CV_MICEQ, false) : 0;
+	if (!next[Z_INFX_MICEQ])
+		return enable ? zxr_voice_switch(chip, Z_CV_MICEQ, false) : 0;
 
-	for (i = 0; i < ZXR_MICEQ_BANDS; i++) {
-		enum zxr_infx_control id = ZXR_INFX_MICEQ_BAND0 + i;
+	for (i = 0; i < Z_MICEQ_BANDS; i++) {
+		enum z_infx_control id = Z_INFX_MICEQ_BAND0 + i;
 
 		if (!enable && !zxr_voice_changed(old, next, id))
 			continue;
-		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE,
-					    ZXR_CV_MICEQ_BAND0 + i,
+		err = err ?: zxr_effect_scp(chip, Z_CV_MODULE,
+					    Z_CV_MICEQ_BAND0 + i,
 					    z_fx_f32(next[id], 10));
 	}
 	if (!err && enable)
-		err = zxr_voice_switch(chip, ZXR_CV_MICEQ, true);
+		err = zxr_voice_switch(chip, Z_CV_MICEQ, true);
 	return err;
 }
 
@@ -184,42 +184,42 @@ static int zxr_program_voice(struct creative_chip *chip, const s16 *next,
 	 * following slots off (0x95/0b..12, captured in the factory reset).
 	 */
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
 			return err;
 	}
 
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
 		err = err ?: zxr_miceq_apply(chip, next, old);
 	return err;
@@ -227,27 +227,27 @@ static int zxr_program_voice(struct creative_chip *chip, const s16 *next,
 
 static bool zxr_infx_reroute(const s16 *old, const s16 *next)
 {
-	return zxr_voice_changed(old, next, ZXR_INFX_MASTER) ||
-	       zxr_voice_changed(old, next, ZXR_INFX_FOCUS);
+	return zxr_voice_changed(old, next, Z_INFX_MASTER) ||
+	       zxr_voice_changed(old, next, Z_INFX_FOCUS);
 }
 
 /* Called with zxr_mutex held, after the mic power and binding checks. */
 static int zxr_switch_infx(struct creative_chip *chip, const s16 *next,
 			   const s16 *old, u8 binding)
 {
-	static const s16 off[ZXR_INFX_COUNT];
+	static const s16 off[Z_INFX_COUNT];
 	int err;
 
 	if (!zxr_infx_reroute(old, next))
-		return next[ZXR_INFX_MASTER] ? zxr_program_voice(chip, next, old) : 0;
+		return next[Z_INFX_MASTER] ? zxr_program_voice(chip, next, old) : 0;
 
 	err = zxr_write(chip, ZXR_ADC, AC_VERB_SET_CHANNEL_STREAMID, 0);
 	err = err ?: zxr_program_voice(chip, off, NULL);
 	if (err)
 		return err;
-	if (next[ZXR_INFX_MASTER]) {
-		err = zxr_enable_infx(chip, next[ZXR_INFX_FOCUS],
-				      !old || old[ZXR_INFX_MASTER]);
+	if (next[Z_INFX_MASTER]) {
+		err = zxr_enable_infx(chip, next[Z_INFX_FOCUS],
+				      !old || old[Z_INFX_MASTER]);
 		err = err ?: zxr_program_voice(chip, next, off);
 	} else {
 		err = zxr_setup_mic(chip);
@@ -257,9 +257,9 @@ static int zxr_switch_infx(struct creative_chip *chip, const s16 *next,
 }
 
 static int zxr_apply_infx(struct creative_chip *chip,
-			  const struct zxr_infx_state *requested, u8 binding)
+			  const struct z_infx_state *requested, u8 binding)
 {
-	struct zxr_infx_state next = *requested, previous = { };
+	struct z_infx_state next = *requested, previous = { };
 	const s16 *old = NULL;
 	bool reroute;
 	int err, restore;
@@ -267,15 +267,15 @@ static int zxr_apply_infx(struct creative_chip *chip,
 	lockdep_assert_held(&chip->z.mutex);
 	if (!z_fx_infx_available(chip))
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
 	if (chip->z.infx_valid) {
 		previous = chip->z.infx_applied;
@@ -298,39 +298,39 @@ static int zxr_apply_infx(struct creative_chip *chip,
 
 	chip->z.infx_applied = next;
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
 }
 
-static void zxr_infx_range(enum zxr_infx_control id, int *min, int *max)
+static void zxr_infx_range(enum z_infx_control id, int *min, int *max)
 {
 	*min = 0;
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
 		*max = 180;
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
 
 		creative_voicefx_presets(&count);
@@ -349,7 +349,7 @@ static int zxr_infx_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *info
 	unsigned int count, item;
 	int min, max;
 
-	if (kc->private_value == ZXR_INFX_MORPH_PRESET) {
+	if (kc->private_value == Z_INFX_MORPH_PRESET) {
 		presets = creative_voicefx_presets(&count);
 		item = min_t(unsigned int, info->value.enumerated.item, count - 1);
 		info->type = SNDRV_CTL_ELEM_TYPE_ENUMERATED;
@@ -373,13 +373,13 @@ static int zxr_infx_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *info
 static int zxr_infx_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 {
 	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	enum zxr_infx_control id = kc->private_value;
+	enum z_infx_control id = kc->private_value;
 	s16 value;
 
 	mutex_lock(&chip->z.mutex);
 	value = chip->z.infx_requested.value[id];
 	mutex_unlock(&chip->z.mutex);
-	if (id == ZXR_INFX_MORPH_PRESET)
+	if (id == Z_INFX_MORPH_PRESET)
 		val->value.enumerated.item[0] = value;
 	else
 		val->value.integer.value[0] = value;
@@ -389,15 +389,15 @@ static int zxr_infx_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 static int zxr_infx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 {
 	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	enum zxr_infx_control id = kc->private_value;
-	struct zxr_infx_state requested;
+	enum z_infx_control id = kc->private_value;
+	struct z_infx_state requested;
 	int min, max;
 	u32 binding;
 	long value;
 	bool changed;
 	int err;
 
-	if (id == ZXR_INFX_MORPH_PRESET)
+	if (id == Z_INFX_MORPH_PRESET)
 		value = val->value.enumerated.item[0];
 	else
 		value = val->value.integer.value[0];
@@ -415,14 +415,14 @@ static int zxr_infx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 	/* With no prepared PCM, keep the request for the next prepare. */
 	if (READ_ONCE(chip->cap_format) && (changed || !chip->z.infx_valid)) {
 		err = zxr_log_codec_power(chip, "infx-control", true);
-		err = err ?: zxr_read(chip, ZXR_MAIN_CAD, ZXR_ADC,
+		err = err ?: zxr_read(chip, Z_MAIN_CAD, ZXR_ADC,
 				       AC_VERB_GET_CONV, 0, &binding);
 		if (err)
 			goto out;
 		/* A failed reroute can leave this prepared ADC detached. */
 		if (!binding && !chip->z.infx_valid)
-			binding = ZXR_CAPTURE_TAG << 4;
-		if (binding != (ZXR_CAPTURE_TAG << 4)) {
+			binding = Z_CAPTURE_TAG << 4;
+		if (binding != (Z_CAPTURE_TAG << 4)) {
 			zxr_route_valid(chip, false);
 			err = -EIO;
 			goto out;
@@ -442,7 +442,7 @@ out:
 	return err;
 }
 
-#define ZXR_INFX_CTL(_name, _id) {		\
+#define Z_INFX_CTL(_name, _id) {		\
 	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,	\
 	.name = (_name),			\
 	.private_value = (_id),			\
@@ -452,10 +452,10 @@ out:
 }
 
 /* Mic EQ gains are tenths of a dB, so show the decoder the same scale. */
-static const DECLARE_TLV_DB_SCALE(zxr_miceq_tlv, ZXR_MICEQ_GAIN_MIN * 10,
+static const DECLARE_TLV_DB_SCALE(zxr_miceq_tlv, Z_MICEQ_GAIN_MIN * 10,
 				  10, 0);
 
-#define ZXR_INFX_DB_CTL(_name, _id) {		\
+#define Z_INFX_DB_CTL(_name, _id) {		\
 	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,	\
 	.name = (_name),			\
 	.access = SNDRV_CTL_ELEM_ACCESS_READWRITE | \
@@ -468,17 +468,17 @@ static const DECLARE_TLV_DB_SCALE(zxr_miceq_tlv, ZXR_MICEQ_GAIN_MIN * 10,
 }
 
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
 	 * Mic EQ, from the recovered Windows command map: enable 0x95/0x13,
 	 * band gains 0x95/0x14..0x1b. The centre frequency and width groups
@@ -486,19 +486,19 @@ static const struct snd_kcontrol_new zxr_infx_controls[] = {
 	 * they are deliberately not exposed; the firmware/Windows boot
 	 * defaults stay in place.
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
 
 
 /*
@@ -509,9 +509,9 @@ static const struct snd_kcontrol_new zxr_infx_controls[] = {
  */
 
 enum zxr_outfx_type {
-	ZXR_FX_SWITCH, ZXR_FX_PERCENT, ZXR_FX_MODE, ZXR_FX_XOVER,
-	ZXR_FX_DB, ZXR_FX_PRESET, ZXR_FX_SPKCFG, ZXR_FX_SPKLVL,
-	ZXR_FX_SPKDIST, ZXR_FX_REDIR_XOVER,
+	Z_FX_SWITCH, Z_FX_PERCENT, Z_FX_MODE, Z_FX_XOVER,
+	Z_FX_DB, Z_FX_PRESET, Z_FX_SPKCFG, Z_FX_SPKLVL,
+	Z_FX_SPKDIST, Z_FX_REDIR_XOVER,
 };
 
 struct zxr_outfx_param {
@@ -524,14 +524,14 @@ struct zxr_outfx_param {
 /* Index by the OUTPUT_CONTROL (0x96) request observed on the ZxR.
  * The EQ switch is independent of the five switches grouped under SBX.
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
 
 /*
  * Speaker tuning lives in the same DSP module (0x96) as the effects, but
@@ -547,26 +547,26 @@ struct zxr_outfx_param {
  * center/LFE and rear (zxr_default_delay_values), so a distance of 0 cm is
  * sent as that base delay for those four, not as no delay.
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
  * Per-speaker polarity invert. The six requests sit between the level block
  * (0x21..0x26) and the delay block (0x31..0x36) in the Windows playback
@@ -576,13 +576,13 @@ struct zxr_outfx_param {
  * positions are [E]; the payload, 0.0 normal / 1.0 inverted, is [D] and still
  * needs one Windows SCP trace, so the evidence-backed default is normal (0).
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
 	s16 bass_redirect;
 	s16 sub_boost;			/* Bass Management "Subwoofer Gain" */
@@ -591,74 +591,74 @@ struct zxr_speaker_state {
 
 struct zxr_outfx_state {
 	struct zxr_speaker_state spk;
-	s16 value[ZXR_SBX_MASTER + 1];
+	s16 value[Z_SBX_MASTER + 1];
 	s16 speaker_eq;			/* 0 = bypass, 1 = use the firmware EQ */
 	bool dirty;
 };
 
-struct zxr_outfx {
+struct z_outfx {
 	struct zxr_outfx_state settings;
-	struct snd_kcontrol *bands[ZXR_EQ_VALUES];
+	struct snd_kcontrol *bands[Z_EQ_VALUES];
 	struct snd_kcontrol *preset;
-	struct snd_kcontrol *controls[ZXR_OUTFX_CONTROLS];
+	struct snd_kcontrol *controls[Z_OUTFX_CONTROLS];
 	bool scout;
 	/* Scout Mode's saved Smart Volume and EQ state for the off transition. */
 	bool saved_sv_on;
 	s16 saved_sv_level;
 	s16 saved_sv_mode;
 	bool saved_eq_on;
-	s16 saved_eq[ZXR_EQ_VALUES];
+	s16 saved_eq[Z_EQ_VALUES];
 	/* Per-output X-Bass (0x96/17,18,19): Windows keeps separate sets. */
 	s16 xbass_spk[3];
 	s16 xbass_hp[3];
 };
 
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
 	 * Windows' Bass Management "Subwoofer Gain" is a checkbox and the
 	 * driver's eParamBassManagement_SubwooferBoost is sent as
@@ -666,7 +666,7 @@ static const struct zxr_outfx_param zxr_outfx_params[] = {
 	 * the speaker block and only reaches the DSP with bass redirection
 	 * on in a layout that has an LFE channel.
 	 */
-	[ZXR_SPK_SUB_BOOST] = { "Bass Redirect Sub Boost Switch", ZXR_FX_SWITCH },
+	[Z_SPK_SUB_BOOST] = { "Bass Redirect Sub Boost Switch", Z_FX_SWITCH },
 	/*
 	 * The ZxR boot leaves 0x96/0x1f = 0 (Speaker EQ bypass). Windows has
 	 * a "Fine-tuned for" type selector (Headphones/Built-in/External),
@@ -676,27 +676,27 @@ static const struct zxr_outfx_param zxr_outfx_params[] = {
 	 * volume/mute defaults. This switch only exposes the proven bypass
 	 * bit; there is deliberately no curve/preset selector yet.
 	 */
-	[ZXR_SPK_EQ] = { "Speaker EQ Switch", ZXR_FX_SWITCH },
+	[Z_SPK_EQ] = { "Speaker EQ Switch", Z_FX_SWITCH },
 	/*
 	 * Per-speaker polarity invert, 0x96/0x29..0x2e. The payload is the
 	 * Windows SpeakerCalibrator 0/1 flag, not the sign of the level.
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
 
 /* Scout Mode's curve, in tenths of a dB. */
-static const s16 zxr_eq_scout[ZXR_EQ_VALUES] = {
+static const s16 zxr_eq_scout[Z_EQ_VALUES] = {
 	0, 20, 30, 30, -20, -20, 0, 30, 40, 30, 20
 };
 
@@ -704,13 +704,13 @@ static const char * const zxr_sv_modes[] = { "Normal", "Loud", "Night" };
 /* DSP 0x80/0x04 values for the ZxR layout; ca0132's speaker_channel_cfgs. */
 static const char * const zxr_spk_names[] = { "2.0", "2.1", "4.0", "4.1", "5.1" };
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
 	{ 0,   0,  11,  20,  0,  0,   0,   0, 20, 20, 20 }, /* Acoustic */
 	{ 0,   0,  60,  60, 31,  0,   0,   0,  0, 31, 31 }, /* Classical */
@@ -731,23 +731,23 @@ static_assert(ARRAY_SIZE(zxr_eq_names) == ARRAY_SIZE(zxr_eq_curves) + 1);
 static const struct {
 	s16 min, max, step;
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
 
 static int zxr_outfx_init(struct creative_chip *chip)
 {
 	const struct z_fx_profile *p = z_fx_profile(chip);
-	struct zxr_outfx *fx;
+	struct z_outfx *fx;
 	unsigned int i;
 
 	if (!z_fx_outfx_available(chip)) {
@@ -773,13 +773,13 @@ static int zxr_outfx_init(struct creative_chip *chip)
 	fx->settings.spk.xover = p->outfx_xover;
 	fx->settings.spk.full_range[0] = 0;
 	fx->settings.spk.full_range[1] = 0;
-	chip->z.speaker_cfg = p->outfx_spk_cfg < ZXR_SPK_COUNT ?
-			      p->outfx_spk_cfg : ZXR_SPK_2_0;
+	chip->z.speaker_cfg = p->outfx_spk_cfg < Z_SPK_COUNT ?
+			      p->outfx_spk_cfg : Z_SPK_2_0;
 	/* Windows defaults: speakers 80 Hz/off/0.1, headphones 80 Hz/on/0.5. */
 	memcpy(fx->xbass_spk, p->outfx_xbass_spk, sizeof(fx->xbass_spk));
 	memcpy(fx->xbass_hp, p->outfx_xbass_hp, sizeof(fx->xbass_hp));
 	memcpy(&fx->settings.value[0x17],
-	       chip->z.output == ZXR_HEADPHONES ? fx->xbass_hp : fx->xbass_spk,
+	       chip->z.output == Z_OUTPUT_HEADPHONES ? fx->xbass_hp : fx->xbass_spk,
 	       sizeof(fx->xbass_hp));
 	chip->z.outfx = fx;
 	return 0;
@@ -790,7 +790,7 @@ static unsigned int zxr_eq_preset(const struct zxr_outfx_state *fx)
 	unsigned int i;
 
 	for (i = 0; i < ARRAY_SIZE(zxr_eq_curves); i++)
-		if (!memcmp(&fx->value[ZXR_EQ_FIRST], zxr_eq_curves[i],
+		if (!memcmp(&fx->value[Z_EQ_FIRST], zxr_eq_curves[i],
 			    sizeof(zxr_eq_curves[i])))
 			break;
 	return i;	/* Custom when none match. */
@@ -798,7 +798,7 @@ static unsigned int zxr_eq_preset(const struct zxr_outfx_state *fx)
 
 static bool zxr_outfx_on(const struct zxr_outfx_state *fx, unsigned int id)
 {
-	return fx->value[id] && (id == ZXR_EQ_SWITCH || fx->value[ZXR_SBX_MASTER]);
+	return fx->value[id] && (id == Z_EQ_SWITCH || fx->value[Z_SBX_MASTER]);
 }
 
 /*
@@ -807,20 +807,20 @@ static bool zxr_outfx_on(const struct zxr_outfx_state *fx, unsigned int id)
  * ALSA controls always read/write the current output's values; the output
  * transition swaps the stored set.
  */
-static void zxr_outfx_xbass_swap(struct creative_chip *chip, enum zxr_output from,
-			  enum zxr_output to)
+static void zxr_outfx_xbass_swap(struct creative_chip *chip, enum z_output from,
+			  enum z_output to)
 {
-	struct zxr_outfx *out;
+	struct z_outfx *out;
 	struct zxr_outfx_state *fx;
 
 	if (!chip->z.outfx || from == to)
 		return;
 	out = chip->z.outfx;
 	fx = &out->settings;
-	if (from == ZXR_HEADPHONES && to != ZXR_HEADPHONES) {
+	if (from == Z_OUTPUT_HEADPHONES && to != Z_OUTPUT_HEADPHONES) {
 		memcpy(out->xbass_hp, &fx->value[0x17], sizeof(out->xbass_hp));
 		memcpy(&fx->value[0x17], out->xbass_spk, sizeof(out->xbass_spk));
-	} else if (from != ZXR_HEADPHONES && to == ZXR_HEADPHONES) {
+	} else if (from != Z_OUTPUT_HEADPHONES && to == Z_OUTPUT_HEADPHONES) {
 		memcpy(out->xbass_spk, &fx->value[0x17], sizeof(out->xbass_spk));
 		memcpy(&fx->value[0x17], out->xbass_hp, sizeof(out->xbass_hp));
 	}
@@ -851,9 +851,9 @@ static int zxr_speaker_config(struct creative_chip *chip, bool sbx)
 {
 	u8 cfg = chip->z.speaker_cfg;
 
-	if (cfg >= ZXR_SPK_COUNT)
-		cfg = ZXR_SPK_2_0;
-	if (cfg == ZXR_SPK_2_0 && !sbx)
+	if (cfg >= Z_SPK_COUNT)
+		cfg = Z_SPK_2_0;
+	if (cfg == Z_SPK_2_0 && !sbx)
 		return zxr_scp(chip, 0x80, 0x04, z_fx_f32(8, 1));
 	return zxr_scp(chip, 0x80, 0x04, z_fx_f32(zxr_spk_cfgs[cfg], 1));
 }
@@ -866,7 +866,7 @@ static int zxr_speaker_config(struct creative_chip *chip, bool sbx)
 static int zxr_headphone_config(struct creative_chip *chip)
 {
 	const struct zxr_outfx_state *fx = &chip->z.outfx->settings;
-	bool virt = fx->value[ZXR_SBX_MASTER];
+	bool virt = fx->value[Z_SBX_MASTER];
 
 	if (!chip->z.outfx)
 		return -ENODEV;
@@ -876,7 +876,7 @@ static int zxr_headphone_config(struct creative_chip *chip)
 /* Bass redirection and the full-range pairs need an LFE channel. */
 static bool zxr_spk_has_lfe(unsigned int cfg)
 {
-	return cfg == ZXR_SPK_2_1 || cfg == ZXR_SPK_4_1 || cfg == ZXR_SPK_5_1;
+	return cfg == Z_SPK_2_1 || cfg == Z_SPK_4_1 || cfg == Z_SPK_5_1;
 }
 
 /*
@@ -893,11 +893,11 @@ static u32 zxr_spk_delay_val(struct creative_chip *chip,
 	if (d && i < ARRAY_SIZE(d->calib_delay_us))
 		base_us = d->calib_delay_us[i];
 	else if (i >= 2)
-		base_us = ZXR_SPK_DELAY_US;
+		base_us = Z_SPK_DELAY_US;
 
 	return z_fx_f32(spk->distance[i] * 10000 +
-			ZXR_SOUND_CM_S * base_us / 100,
-			ZXR_SOUND_CM_S * 10000U);
+			Z_SOUND_CM_S * base_us / 100,
+			Z_SOUND_CM_S * 10000U);
 }
 
 /*
@@ -931,8 +931,8 @@ static int zxr_speaker_tuning(struct creative_chip *chip,
 
 	if (!chip->z.outfx)
 		return -ENODEV;
-	if (cfg >= ZXR_SPK_COUNT)
-		cfg = ZXR_SPK_2_0;
+	if (cfg >= Z_SPK_COUNT)
+		cfg = Z_SPK_2_0;
 	lfe = zxr_spk_has_lfe(cfg);
 
 	/*
@@ -940,19 +940,19 @@ static int zxr_speaker_tuning(struct creative_chip *chip,
 	 * pair is only present in the headphone transition); see the factory
 	 * reset and Speakers captures.
 	 */
-	for (i = 0; i < ZXR_SPK_CHANNELS; i++) {
+	for (i = 0; i < Z_SPK_CHANNELS; i++) {
 		err = zxr_effect_scp(chip, 0x96, 0x21 + i,
 				     z_fx_f32(spk->level[i], 1));
 		if (err)
 			return err;
 	}
-	for (i = 0; i < ZXR_SPK_CHANNELS; i++) {
+	for (i = 0; i < Z_SPK_CHANNELS; i++) {
 		err = zxr_effect_scp(chip, 0x96, 0x29 + i,
 				     z_fx_f32(spk->polarity[i], 1));
 		if (err)
 			return err;
 	}
-	for (i = 0; i < ZXR_SPK_CHANNELS; i++) {
+	for (i = 0; i < Z_SPK_CHANNELS; i++) {
 		err = zxr_effect_scp(chip, 0x96, 0x31 + i,
 				     zxr_spk_delay_val(chip, spk, i));
 		if (err)
@@ -1008,7 +1008,7 @@ static int zxr_headphone_tuning(struct creative_chip *chip)
 	unsigned int ch;
 	int err;
 
-	for (ch = 0; ch < ZXR_SPK_WIRE_CHANNELS; ch++) {
+	for (ch = 0; ch < Z_SPK_WIRE_CHANNELS; ch++) {
 		err = zxr_effect_scp(chip, 0x96, 0x21 + ch, 0);
 		if (err)
 			return err;
@@ -1040,7 +1040,7 @@ static int zxr_speaker_ctl_apply(struct creative_chip *chip)
  * previous Smart Volume and EQ state is kept for the off transition;
  * nothing reaches the DSP while disabled.
  */
-static void zxr_outfx_scout_set(struct zxr_outfx *out, bool on)
+static void zxr_outfx_scout_set(struct z_outfx *out, bool on)
 {
 	struct zxr_outfx_state *fx = &out->settings;
 
@@ -1048,20 +1048,20 @@ static void zxr_outfx_scout_set(struct zxr_outfx *out, bool on)
 		out->saved_sv_on = fx->value[0x04];
 		out->saved_sv_level = fx->value[0x05];
 		out->saved_sv_mode = fx->value[0x06];
-		out->saved_eq_on = fx->value[ZXR_EQ_SWITCH];
-		memcpy(out->saved_eq, &fx->value[ZXR_EQ_FIRST],
+		out->saved_eq_on = fx->value[Z_EQ_SWITCH];
+		memcpy(out->saved_eq, &fx->value[Z_EQ_FIRST],
 		       sizeof(out->saved_eq));
 		fx->value[0x04] = 1;
 		fx->value[0x06] = 0;
-		fx->value[ZXR_EQ_SWITCH] = 1;
-		memcpy(&fx->value[ZXR_EQ_FIRST], zxr_eq_scout,
+		fx->value[Z_EQ_SWITCH] = 1;
+		memcpy(&fx->value[Z_EQ_FIRST], zxr_eq_scout,
 		       sizeof(zxr_eq_scout));
 	} else {
 		fx->value[0x04] = out->saved_sv_on;
 		fx->value[0x05] = out->saved_sv_level;
 		fx->value[0x06] = out->saved_sv_mode;
-		fx->value[ZXR_EQ_SWITCH] = out->saved_eq_on;
-		memcpy(&fx->value[ZXR_EQ_FIRST], out->saved_eq,
+		fx->value[Z_EQ_SWITCH] = out->saved_eq_on;
+		memcpy(&fx->value[Z_EQ_FIRST], out->saved_eq,
 		       sizeof(out->saved_eq));
 	}
 	out->scout = on;
@@ -1071,7 +1071,7 @@ static void zxr_outfx_scout_set(struct zxr_outfx *out, bool on)
 static void zxr_outfx_notify_others(struct creative_chip *chip,
 				    struct snd_kcontrol *self)
 {
-	struct zxr_outfx *out = chip->z.outfx;
+	struct z_outfx *out = chip->z.outfx;
 	unsigned int i;
 
 	for (i = 0; i < ARRAY_SIZE(out->controls); i++)
@@ -1088,10 +1088,10 @@ static int zxr_outfx_switches(struct creative_chip *chip,
 	unsigned int i;
 	int err, first = 0;
 
-	for (i = 0; i < ZXR_SBX_MASTER; i++) {
+	for (i = 0; i < Z_SBX_MASTER; i++) {
 		bool on;
 
-		if (!zxr_outfx_params[i].name || zxr_outfx_params[i].type != ZXR_FX_SWITCH)
+		if (!zxr_outfx_params[i].name || zxr_outfx_params[i].type != Z_FX_SWITCH)
 			continue;
 		on = zxr_outfx_on(next, i);
 		if (old && on == zxr_outfx_on(old, i))
@@ -1120,10 +1120,10 @@ static int zxr_outfx_apply(struct creative_chip *chip,
 	unsigned int i;
 	int err;
 
-	if (!old || old->value[ZXR_SBX_MASTER] !=
-		     next->value[ZXR_SBX_MASTER]) {
+	if (!old || old->value[Z_SBX_MASTER] !=
+		     next->value[Z_SBX_MASTER]) {
 		err = speakers ?
-			zxr_speaker_config(chip, next->value[ZXR_SBX_MASTER]) :
+			zxr_speaker_config(chip, next->value[Z_SBX_MASTER]) :
 			zxr_headphone_config(chip);
 		if (err)
 			return err;
@@ -1154,22 +1154,22 @@ static int zxr_outfx_apply(struct creative_chip *chip,
 			return err;
 	}
 
-	for (i = 0; i < ZXR_SBX_MASTER; i++) {
+	for (i = 0; i < Z_SBX_MASTER; i++) {
 		const struct zxr_outfx_param *p = &zxr_outfx_params[i];
 		s32 value = next->value[i];
 		u32 scale = 1;
 
-		if (!p->name || p->type == ZXR_FX_SWITCH ||
+		if (!p->name || p->type == Z_FX_SWITCH ||
 		    !zxr_outfx_on(next, p->gate))
 			continue;
 		if (old && zxr_outfx_on(old, p->gate) &&
 		    next->value[i] == old->value[i])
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
 		err = zxr_effect_scp(chip, 0x96, i, z_fx_f32(value, scale));
 		if (err)
@@ -1214,7 +1214,7 @@ static int zxr_spk_cfg_apply(struct creative_chip *chip)
 	err = zxr_speaker_mute(chip, true);
 	err = err ?: zxr_enable_speaker_pins(chip);
 	err = err ?: zxr_speaker_config(chip,
-			chip->z.outfx->settings.value[ZXR_SBX_MASTER]);
+			chip->z.outfx->settings.value[Z_SBX_MASTER]);
 	err = err ?: zxr_speaker_tuning(chip, &chip->z.outfx->settings);
 	return err ?: zxr_speaker_mute(chip, false);
 }
@@ -1227,7 +1227,7 @@ static int zxr_spk_cfg_apply(struct creative_chip *chip)
  */
 void creative_zxr_spk_follow(struct creative_chip *chip, unsigned int channels)
 {
-	struct zxr_outfx *out;
+	struct z_outfx *out;
 	struct snd_kcontrol *kc;
 	unsigned int want;
 
@@ -1238,18 +1238,18 @@ void creative_zxr_spk_follow(struct creative_chip *chip, unsigned int channels)
 	int err;
 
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
 		goto out;
 	old = chip->z.speaker_cfg;
 	chip->z.speaker_cfg = want;
-	if (chip->z.output == ZXR_SPEAKERS) {
+	if (chip->z.output == Z_OUTPUT_SPEAKERS) {
 		err = zxr_spk_cfg_apply(chip);
 		if (err) {
 			chip->z.speaker_cfg = old;
@@ -1261,7 +1261,7 @@ void creative_zxr_spk_follow(struct creative_chip *chip, unsigned int channels)
 	}
 	dev_info(chip->dev, "%s: Speaker Config %s (follows the %u-channel stream)\n",
 		 z_fx_tag(chip), zxr_spk_names[want], channels);
-	kc = out->controls[ZXR_SPEAKER_CFG];
+	kc = out->controls[Z_SPEAKER_CFG];
 	if (kc)
 		snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE, &kc->id);
 out:
@@ -1272,13 +1272,13 @@ static int zxr_outfx_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui)
 {
 	enum zxr_outfx_type type = zxr_outfx_params[kc->private_value].type;
 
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
 	ui->type = SNDRV_CTL_ELEM_TYPE_INTEGER;
 	ui->count = 1;
@@ -1296,37 +1296,37 @@ static int zxr_outfx_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 	unsigned int id = kc->private_value;
 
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
 	else
 		val->value.integer.value[0] = fx->value[id];
@@ -1341,39 +1341,39 @@ static int zxr_outfx_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
  */
 static bool zxr_is_speaker_control(unsigned int id)
 {
-	return (id >= ZXR_SPK_LEVEL_FIRST && id <= ZXR_SPK_SUB_BOOST) ||
-	       (id >= ZXR_SPK_POLARITY_FIRST && id < ZXR_OUTFX_CONTROLS);
+	return (id >= Z_SPK_LEVEL_FIRST && id <= Z_SPK_SUB_BOOST) ||
+	       (id >= Z_SPK_POLARITY_FIRST && id < Z_OUTFX_CONTROLS);
 }
 
 static int zxr_speaker_put_locked(struct creative_chip *chip, unsigned int id,
 				  long value, const struct zxr_outfx_state *old)
 {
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
 	if (!memcmp(&fx->spk, &old->spk, sizeof(fx->spk)))
 		return 0;
-	if (!speakers || chip->z.output == ZXR_DIRECT)
+	if (!speakers || chip->z.output == Z_OUTPUT_DIRECT)
 		return 1;
 
 	err = zxr_speaker_ctl_apply(chip);
@@ -1403,12 +1403,12 @@ static int zxr_speaker_put_locked(struct creative_chip *chip, unsigned int id,
 static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 {
 	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	struct zxr_outfx *out = chip->z.outfx;
+	struct z_outfx *out = chip->z.outfx;
 	struct zxr_outfx_state *fx = &out->settings, old;
 	unsigned int i, id = kc->private_value;
 	enum zxr_outfx_type type = zxr_outfx_params[id].type;
-	long value = type == ZXR_FX_MODE || type == ZXR_FX_PRESET ||
-		     type == ZXR_FX_SPKCFG ?
+	long value = type == Z_FX_MODE || type == Z_FX_PRESET ||
+		     type == Z_FX_SPKCFG ?
 		     (long)val->value.enumerated.item[0] : val->value.integer.value[0];
 	bool layout_change, speakers, scout_change, old_scout;
 	u8 old_cfg;
@@ -1433,8 +1433,8 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 		goto out;
 	}
 	old_scout = out->scout;
-	scout_change = id == ZXR_SCOUT;
-	if (id == ZXR_SPEAKER_CFG) {
+	scout_change = id == Z_SCOUT;
+	if (id == Z_SPEAKER_CFG) {
 		if (value == chip->z.speaker_cfg && !old.dirty)
 			goto out;
 		old_cfg = chip->z.speaker_cfg;
@@ -1442,7 +1442,7 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 		/* Headphones and Direct hold the value for the next Speakers
 		 * selection; only a live speakers route needs new pin/DSP work.
 		 */
-		if (chip->z.output != ZXR_SPEAKERS)
+		if (chip->z.output != Z_OUTPUT_SPEAKERS)
 			goto notify;
 		err = zxr_spk_cfg_apply(chip);
 		if (!err) {
@@ -1455,7 +1455,7 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 
 			recovery = recovery ?: zxr_enable_speaker_pins(chip);
 			recovery = recovery ?: zxr_speaker_config(chip,
-					old.value[ZXR_SBX_MASTER]);
+					old.value[Z_SBX_MASTER]);
 			recovery = recovery ?: zxr_speaker_tuning(chip, &old);
 			recovery = recovery ?: zxr_speaker_mute(chip, false);
 			if (recovery) {
@@ -1472,21 +1472,21 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 		}
 		goto out;
 	}
-	if (id == ZXR_SCOUT) {
+	if (id == Z_SCOUT) {
 		if (!!value == out->scout)
 			goto out;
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
 	} else {
 		fx->value[id] = value;
 	}
-	if ((!old.dirty || chip->z.output == ZXR_DIRECT) &&
+	if ((!old.dirty || chip->z.output == Z_OUTPUT_DIRECT) &&
 	    !memcmp(fx->value, old.value, sizeof(fx->value)) &&
 	    !memcmp(&fx->spk, &old.spk, sizeof(fx->spk)) &&
 	    fx->speaker_eq == old.speaker_eq) {
@@ -1497,11 +1497,11 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 		goto out;
 	}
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
 	if (layout_change)
 		err = zxr_speaker_mute(chip, true);
@@ -1538,12 +1538,12 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 notify:
 	if (scout_change) {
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
 	}
 	err = 1;
@@ -1566,10 +1566,10 @@ static int zxr_add_outfx_one(struct creative_chip *chip, unsigned int i)
 
 	if (!p->name)
 		return 0;
-	if (p->type == ZXR_FX_DB) {
+	if (p->type == Z_FX_DB) {
 		kn.access |= SNDRV_CTL_ELEM_ACCESS_TLV_READ;
 		kn.tlv.p = zxr_eq_tlv;
-	} else if (p->type == ZXR_FX_SPKLVL) {
+	} else if (p->type == Z_FX_SPKLVL) {
 		kn.access |= SNDRV_CTL_ELEM_ACCESS_TLV_READ;
 		kn.tlv.p = zxr_spk_tlv;
 	}
@@ -1578,9 +1578,9 @@ static int zxr_add_outfx_one(struct creative_chip *chip, unsigned int i)
 	if (err)
 		return err;
 	chip->z.outfx->controls[i] = kc;
-	if (p->type == ZXR_FX_DB)
-		chip->z.outfx->bands[i - ZXR_EQ_FIRST] = kc;
-	else if (i == ZXR_EQ_PRESET)
+	if (p->type == Z_FX_DB)
+		chip->z.outfx->bands[i - Z_EQ_FIRST] = kc;
+	else if (i == Z_EQ_PRESET)
 		chip->z.outfx->preset = kc;
 	return 0;
 }
@@ -1592,7 +1592,7 @@ static int zxr_add_outfx_controls(struct creative_chip *chip)
 
 	if (!z_fx_outfx_available(chip))
 		return 0;
-	for (i = 0; i < ZXR_SPK_LEVEL_FIRST; i++) {
+	for (i = 0; i < Z_SPK_LEVEL_FIRST; i++) {
 		err = zxr_add_outfx_one(chip, i);
 		if (err)
 			return err;
@@ -1611,7 +1611,7 @@ static int zxr_add_speaker_controls(struct creative_chip *chip)
 
 	if (!z_fx_outfx_available(chip))
 		return 0;
-	for (i = ZXR_SPK_LEVEL_FIRST; i < ZXR_OUTFX_CONTROLS; i++) {
+	for (i = Z_SPK_LEVEL_FIRST; i < Z_OUTFX_CONTROLS; i++) {
 		err = zxr_add_outfx_one(chip, i);
 		if (err)
 			return err;
diff --git a/cards/z/z_pcm.c b/cards/z/z_pcm.c
index a8db9b1..128ce5c 100644
--- a/cards/z/z_pcm.c
+++ b/cards/z/z_pcm.c
@@ -58,7 +58,7 @@ unsigned int z_pcm_xcap_idx_for_device(const struct creative_chip *chip,
 	return CREATIVE_XCAP_WUH;
 }
 
-#define ZXR_CAPTURE_NID		0x07
+#define Z_PCM_CAPTURE_NID		0x07
 
 /* A CTHDA BDL entry must not cross a 4 KiB boundary (snd_hda_intel's
  * AZX_DCAPS_4K_BDLE_BOUNDARY), so every entry is at most one page. A period
@@ -76,20 +76,20 @@ unsigned int z_pcm_xcap_idx_for_device(const struct creative_chip *chip,
  * 128-byte aligned; with the frame size this also keeps every split entry
  * aligned for the DSP slots.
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
  * into many BDL entries and overflow the ring. Low-latency small periods
  * and large buffers (32 periods) both remain available. */
-#define ZXR_CAP_PERIOD_BYTES_MAX SZ_4K
-#define ZXR_CAP_PERIODS_MAX 32
-#define ZXR_CAP_BUFFER_BYTES_MAX (ZXR_CAP_PERIODS_MAX * SZ_4K)
+#define Z_PCM_CAP_PERIOD_BYTES_MAX SZ_4K
+#define Z_PCM_CAP_PERIODS_MAX 32
+#define Z_PCM_CAP_BUFFER_BYTES_MAX (Z_PCM_CAP_PERIODS_MAX * SZ_4K)
 
 
 /* Windows' 5.1 order: FL FR FC LFE RL RR. Pin 0x10 carries C/LFE and
@@ -121,18 +121,18 @@ static const struct snd_pcm_hardware zxr_pcm_hardware = {
 	.rate_max = 96000,
 	.channels_min = 2,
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
 
 static bool zxr_optical_available(struct creative_chip *chip);
 static int zxr_optical_setup(struct creative_chip *chip);
 static void zxr_optical_error_locked(struct creative_chip *chip, int err);
 
-static enum zxr_pcm_path zxr_pcm_path(struct snd_pcm_substream *substream)
+static enum z_pcm_path z_pcm_path(struct snd_pcm_substream *substream)
 {
 	struct creative_chip *chip = snd_pcm_substream_chip(substream);
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
@@ -141,30 +141,30 @@ static enum zxr_pcm_path zxr_pcm_path(struct snd_pcm_substream *substream)
 		return substream->pcm->device == p->optical_out_pcm ||
 		       (p->passthrough_pcm != 0xff &&
 			substream->pcm->device == p->passthrough_pcm) ?
-		       ZXR_PCM_OPTICAL : ZXR_PCM_PLAYBACK;
+		       Z_PCM_OPTICAL : Z_PCM_PLAYBACK;
 	return p->wuh_pcm != 0xff && substream->pcm->device == p->wuh_pcm ?
-	       ZXR_PCM_WUH : ZXR_PCM_MIC;
+	       Z_PCM_WUH : Z_PCM_MIC;
 }
 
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
 }
 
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
 
 static int zxr_card_ready(struct creative_chip *chip)
@@ -177,17 +177,17 @@ static int zxr_card_ready(struct creative_chip *chip)
 	return 0;
 }
 
-static int zxr_pcm_ready(struct creative_chip *chip, enum zxr_pcm_path path)
+static int zxr_pcm_ready(struct creative_chip *chip, enum z_pcm_path path)
 {
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
 
-	if (path == ZXR_PCM_OPTICAL && !p->main_optical &&
+	if (path == Z_PCM_OPTICAL && !p->main_optical &&
 	    !READ_ONCE(chip->zxr.optical_ready))
 		return -ENODEV;
 	return zxr_card_ready(chip);
 }
 
-static void zxr_pcm_format(struct creative_chip *chip, enum zxr_pcm_path path,
+static void zxr_pcm_format(struct creative_chip *chip, enum z_pcm_path path,
 			   u16 format)
 {
 	unsigned long flags;
@@ -235,7 +235,7 @@ static int zxr_pcm_open(struct snd_pcm_substream *substream)
 	struct snd_pcm_runtime *runtime = substream->runtime;
 	struct snd_pcm_hardware *hw = &runtime->hw;
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
+	enum z_pcm_path path = z_pcm_path(substream);
 	int err;
 
 	err = zxr_card_ready(chip);
@@ -244,17 +244,17 @@ static int zxr_pcm_open(struct snd_pcm_substream *substream)
 	*hw = zxr_pcm_hardware;
 	hw->rates = p->rates;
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
 		    substream->pcm->device == p->passthrough_pcm)
 			hw->formats = SNDRV_PCM_FMTBIT_S16_LE;
 		break;
-	case ZXR_PCM_PLAYBACK: /* DACs 0x02 and 0x06 both report 0x000a05e0 */
+	case Z_PCM_PLAYBACK: /* DACs 0x02 and 0x06 both report 0x000a05e0 */
 		if (p->rate_max >= 192000) {
 			hw->rates |= SNDRV_PCM_RATE_192000;
 			hw->rate_max = p->rate_max;
@@ -283,11 +283,11 @@ static int zxr_pcm_open(struct snd_pcm_substream *substream)
 				return err;
 		}
 		break;
-	case ZXR_PCM_MIC: /* ADC 0x07: PCM capability 0x000a01e4 */
+	case Z_PCM_MIC: /* ADC 0x07: PCM capability 0x000a01e4 */
 		hw->rates |= SNDRV_PCM_RATE_16000;
 		hw->rate_min = 16000;
 		break;
-	case ZXR_PCM_WUH:
+	case Z_PCM_WUH:
 		hw->formats = SNDRV_PCM_FMTBIT_S32_LE;
 		hw->rates = SNDRV_PCM_RATE_48000;
 		hw->rate_min = 48000;
@@ -331,16 +331,16 @@ static int zxr_pcm_open(struct snd_pcm_substream *substream)
 	 * built from it must keep that alignment at every entry start. */
 	err = snd_pcm_hw_constraint_step(runtime, 0,
 					SNDRV_PCM_HW_PARAM_PERIOD_BYTES,
-					ZXR_PERIOD_BYTES_STEP);
+					Z_PCM_PERIOD_BYTES_STEP);
 	if (err < 0)
 		return err;
 	err = snd_pcm_hw_constraint_step(runtime, 0,
 					SNDRV_PCM_HW_PARAM_BUFFER_BYTES,
-					ZXR_PERIOD_BYTES_STEP);
+					Z_PCM_PERIOD_BYTES_STEP);
 	if (err < 0)
 		return err;
 	err = 0;
-	if (path == ZXR_PCM_OPTICAL) {
+	if (path == Z_PCM_OPTICAL) {
 		mutex_lock(&chip->z.mutex);
 		/* PCM 4 and PCM 5 share one DMA descriptor and converter. */
 		err = zxr_card_ready(chip);
@@ -351,9 +351,9 @@ static int zxr_pcm_open(struct snd_pcm_substream *substream)
 		if (!err)
 			WRITE_ONCE(chip->opt_substream, substream);
 		mutex_unlock(&chip->z.mutex);
-	} else if (path == ZXR_PCM_WUH) {
+	} else if (path == Z_PCM_WUH) {
 		WRITE_ONCE(chip->xcap[CREATIVE_XCAP_WUH].substream, substream);
-	} else if (path == ZXR_PCM_MIC) {
+	} else if (path == Z_PCM_MIC) {
 		mutex_lock(&chip->z.mutex);
 		WRITE_ONCE(chip->capture_substream, substream);
 		mutex_unlock(&chip->z.mutex);
@@ -372,9 +372,9 @@ static int zxr_pcm_open(struct snd_pcm_substream *substream)
 static int zxr_pcm_close(struct snd_pcm_substream *substream)
 {
 	struct creative_chip *chip = snd_pcm_substream_chip(substream);
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
+	enum z_pcm_path path = z_pcm_path(substream);
 
-	if (path == ZXR_PCM_OPTICAL) {
+	if (path == Z_PCM_OPTICAL) {
 		mutex_lock(&chip->z.mutex);
 		if (chip->opt_substream == substream) {
 			WRITE_ONCE(chip->opt_substream, NULL);
@@ -382,12 +382,12 @@ static int zxr_pcm_close(struct snd_pcm_substream *substream)
 				synchronize_irq(chip->pci->irq);
 		}
 		mutex_unlock(&chip->z.mutex);
-	} else if (path == ZXR_PCM_WUH) {
+	} else if (path == Z_PCM_WUH) {
 		WRITE_ONCE(chip->xcap[CREATIVE_XCAP_WUH].substream, NULL);
 		/* Wait for an IRQ that still holds the previous substream. */
 		if (chip->z.irq_registered)
 			synchronize_irq(chip->pci->irq);
-	} else if (path == ZXR_PCM_MIC) {
+	} else if (path == Z_PCM_MIC) {
 		mutex_lock(&chip->z.mutex);
 		WRITE_ONCE(chip->capture_substream, NULL);
 		mutex_unlock(&chip->z.mutex);
@@ -442,7 +442,7 @@ int creative_zxr_stop_playback(struct creative_chip *chip, bool reprepare)
 		snd_pcm_stop_xrun(substream);
 	}
 	if (reprepare)
-		zxr_pcm_format(chip, ZXR_PCM_PLAYBACK, 0);
+		zxr_pcm_format(chip, Z_PCM_PLAYBACK, 0);
 	if (creative_dead(chip))
 		return -ENODEV;
 	if (!zxr_stop_sd(chip, chip->playback_stream_base)) {
@@ -453,10 +453,10 @@ int creative_zxr_stop_playback(struct creative_chip *chip, bool reprepare)
 	return creative_dead(chip) ? -ENODEV : 0;
 }
 
-static int zxr_adc_verb(struct creative_chip *chip, enum zxr_pcm_path path,
+static int zxr_adc_verb(struct creative_chip *chip, enum z_pcm_path path,
 			u16 verb, u16 value)
 {
-	u8 nid = path == ZXR_PCM_MIC ? ZXR_CAPTURE_NID : ZXR_WUH_ADC;
+	u8 nid = path == Z_PCM_MIC ? Z_PCM_CAPTURE_NID : Z_WUH_ADC;
 	u32 reply;
 	int err;
 
@@ -490,26 +490,26 @@ static int zxr_pcm_fence(struct creative_chip *chip, unsigned int base)
  * PCI disconnect confirms DMA cannot resume on this descriptor.
  */
 static void zxr_retain_dma(struct creative_chip *chip, struct snd_pcm_substream *s,
-			   enum zxr_pcm_path path)
+			   enum z_pcm_path path)
 {
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
-	struct zxr_retained_dma *held = &chip->z.retained[path];
+	struct z_retained_dma *held = &chip->z.retained[path];
 	struct snd_dma_buffer *audio = s->runtime->dma_buffer_p;
 	struct creative_xcap_state *wuh = &chip->xcap[CREATIVE_XCAP_WUH];
 
-	if (path == ZXR_PCM_OPTICAL) {
+	if (path == Z_PCM_OPTICAL) {
 		held->bdl = chip->opt_bdl_raw;
 		held->addr = chip->opt_bdl_dma;
 		held->size = chip->opt_bdl_size;
 		chip->opt_bdl_raw = NULL;
 		chip->opt_bdl = NULL;
-	} else if (path == ZXR_PCM_PLAYBACK) {
+	} else if (path == Z_PCM_PLAYBACK) {
 		held->bdl = chip->playback_bdl_raw;
 		held->addr = chip->playback_bdl_dma;
 		held->size = chip->playback_bdl_size;
 		chip->playback_bdl_raw = NULL;
 		chip->playback_bdl = NULL;
-	} else if (path == ZXR_PCM_MIC) {
+	} else if (path == Z_PCM_MIC) {
 		held->bdl = chip->cap_bdl_raw;
 		held->addr = chip->cap_bdl_dma;
 		held->size = chip->cap_bdl_size;
@@ -546,7 +546,7 @@ void creative_zxr_release_dma(struct creative_chip *chip)
 
 	lockdep_assert_held(&chip->z.mutex);
 	for (i = 0; i < ARRAY_SIZE(chip->z.retained); i++) {
-		struct zxr_retained_dma *held = &chip->z.retained[i];
+		struct z_retained_dma *held = &chip->z.retained[i];
 
 		if (held->audio.area)
 			snd_dma_free_pages(&held->audio);
@@ -556,17 +556,17 @@ void creative_zxr_release_dma(struct creative_chip *chip)
 	}
 }
 
-static void zxr_pcm_free_bdl(struct creative_chip *chip, enum zxr_pcm_path path)
+static void zxr_pcm_free_bdl(struct creative_chip *chip, enum z_pcm_path path)
 {
-	if (path == ZXR_PCM_OPTICAL) {
+	if (path == Z_PCM_OPTICAL) {
 		if (chip->opt_bdl_raw)
 			dma_free_coherent(chip->dev, chip->opt_bdl_size,
 					  chip->opt_bdl_raw, chip->opt_bdl_dma);
 		chip->opt_bdl_raw = NULL;
 		chip->opt_bdl = NULL;
-	} else if (path == ZXR_PCM_WUH) {
+	} else if (path == Z_PCM_WUH) {
 		creative_xcap_bdl_free(chip, CREATIVE_XCAP_WUH);
-	} else if (path == ZXR_PCM_MIC) {
+	} else if (path == Z_PCM_MIC) {
 		creative_cap_bdl_free(chip);
 	} else if (chip->playback_bdl_raw) {
 		dma_free_coherent(chip->dev, chip->playback_bdl_size,
@@ -576,18 +576,18 @@ static void zxr_pcm_free_bdl(struct creative_chip *chip, enum zxr_pcm_path path)
 	}
 }
 
-static __le32 *zxr_pcm_bdl(struct creative_chip *chip, enum zxr_pcm_path path,
+static __le32 *zxr_pcm_bdl(struct creative_chip *chip, enum z_pcm_path path,
 			    dma_addr_t *dma)
 {
-	if (path == ZXR_PCM_OPTICAL) {
+	if (path == Z_PCM_OPTICAL) {
 		*dma = ALIGN(chip->opt_bdl_dma, 128);
 		return chip->opt_bdl;
 	}
-	if (path == ZXR_PCM_WUH) {
+	if (path == Z_PCM_WUH) {
 		*dma = ALIGN(chip->xcap[CREATIVE_XCAP_WUH].bdl_dma, 128);
 		return chip->xcap[CREATIVE_XCAP_WUH].bdl;
 	}
-	if (path == ZXR_PCM_MIC) {
+	if (path == Z_PCM_MIC) {
 		*dma = ALIGN(chip->cap_bdl_dma, 128);
 		return chip->cap_bdl;
 	}
@@ -613,8 +613,8 @@ int creative_zxr_bdl_fill(__le32 *bdl, unsigned int period,
 
 		while (left) {
 			unsigned int chunk = min_t(unsigned int, left,
-					ZXR_BDL_ENTRY_BYTES -
-					(addr & (ZXR_BDL_ENTRY_BYTES - 1)));
+					Z_PCM_BDL_ENTRY_BYTES -
+					(addr & (Z_PCM_BDL_ENTRY_BYTES - 1)));
 
 			if (entries >= max_entries)
 				return -EINVAL;
@@ -653,7 +653,7 @@ static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
 	struct creative_chip *chip = snd_pcm_substream_chip(substream);
 	struct snd_pcm_runtime *runtime = substream->runtime;
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
+	enum z_pcm_path path = z_pcm_path(substream);
 	unsigned int base = zxr_pcm_base(chip, path);
 	unsigned int period = params_period_bytes(params);
 	unsigned int periods = params_periods(params);
@@ -664,7 +664,7 @@ static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
 	mutex_lock(&chip->z.mutex);
 	zxr_pcm_format(chip, path, 0);
 	err = zxr_card_ready(chip);
-	if (!err && (!period || !periods || period < ZXR_PERIOD_BYTES_MIN))
+	if (!err && (!period || !periods || period < Z_PCM_PERIOD_BYTES_MIN))
 		err = -EINVAL;
 	if (!err && bytes != period * periods)
 		err = -EINVAL;
@@ -672,7 +672,7 @@ static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
 	 * zero matches the address prepare() will use. */
 	if (!err && zxr_bdl_entries(period, periods, 0, bdl_max) > bdl_max)
 		err = -EINVAL;
-	if (!err && path == ZXR_PCM_OPTICAL && !zxr_optical_available(chip))
+	if (!err && path == Z_PCM_OPTICAL && !zxr_optical_available(chip))
 		err = -ENODEV;
 	if (!err && chip->z.retained[path].bdl)
 		err = -EBUSY;
@@ -681,8 +681,8 @@ static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
 	 * DMA state is touched. prepare() repeats the check because Output
 	 * Select can change between hw_params and prepare.
 	 */
-	if (!err && path == ZXR_PCM_PLAYBACK &&
-	    chip->z.output == ZXR_DIRECT && params_channels(params) != 2)
+	if (!err && path == Z_PCM_PLAYBACK &&
+	    chip->z.output == Z_OUTPUT_DIRECT && params_channels(params) != 2)
 		err = -EINVAL;
 
 	err = err ?: zxr_pcm_fence(chip, base);
@@ -691,25 +691,25 @@ static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
 	/* Allocate a padded ring for Direct and optical. Their common
 	 * hw_params helpers then set the negotiated logical byte size.
 	 */
-	if (path == ZXR_PCM_OPTICAL ||
-	    (path == ZXR_PCM_PLAYBACK && p->direct_pcm != 0xff &&
+	if (path == Z_PCM_OPTICAL ||
+	    (path == Z_PCM_PLAYBACK && p->direct_pcm != 0xff &&
 	     substream->pcm->device == p->direct_pcm)) {
 		err = snd_pcm_lib_malloc_pages(substream,
 					       creative_dma_size(chip, params_buffer_bytes(params)));
 		if (err < 0)
 			goto out;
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
 	} else {
 		err = creative_pcm_hw_params(substream, params);
 	}
-	if (!err && (!IS_ALIGNED(runtime->dma_addr, ZXR_BDL_ENTRY_BYTES) ||
+	if (!err && (!IS_ALIGNED(runtime->dma_addr, Z_PCM_BDL_ENTRY_BYTES) ||
 		     runtime->dma_buffer_p->bytes <
 		     creative_dma_size(chip, params_buffer_bytes(params)))) {
 		zxr_pcm_free_bdl(chip, path);
@@ -724,7 +724,7 @@ out:
 static int zxr_pcm_hw_free(struct snd_pcm_substream *substream)
 {
 	struct creative_chip *chip = snd_pcm_substream_chip(substream);
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
+	enum z_pcm_path path = z_pcm_path(substream);
 	unsigned int base = zxr_pcm_base(chip, path);
 	dma_addr_t bdl_dma;
 	int err = 0;
@@ -739,10 +739,10 @@ static int zxr_pcm_hw_free(struct snd_pcm_substream *substream)
 			zxr_pcm_free_bdl(chip, path);
 		if (!err && substream->stream == SNDRV_PCM_STREAM_CAPTURE &&
 		    !zxr_pcm_ready(chip, path) &&
-		    (path != ZXR_PCM_MIC || !chip->z.mic_needs_setup))
+		    (path != Z_PCM_MIC || !chip->z.mic_needs_setup))
 			err = zxr_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0);
 	}
-	if (path == ZXR_PCM_OPTICAL) {
+	if (path == Z_PCM_OPTICAL) {
 		mutex_lock(&chip->spdif_mutex);
 		chip->zxr.optical_nonaudio = false;
 		if (!err && !zxr_pcm_ready(chip, path)) {
@@ -752,7 +752,7 @@ static int zxr_pcm_hw_free(struct snd_pcm_substream *substream)
 		}
 		mutex_unlock(&chip->spdif_mutex);
 	}
-	if (!err && path == ZXR_PCM_PLAYBACK && !zxr_pcm_ready(chip, path))
+	if (!err && path == Z_PCM_PLAYBACK && !zxr_pcm_ready(chip, path))
 		err = creative_zxr_unbind_playback(chip);
 	snd_pcm_lib_free_pages(substream);
 	mutex_unlock(&chip->z.mutex);
@@ -764,9 +764,9 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 	struct creative_chip *chip = snd_pcm_substream_chip(substream);
 	struct snd_pcm_runtime *runtime = substream->runtime;
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
+	enum z_pcm_path path = z_pcm_path(substream);
 	unsigned int base = zxr_pcm_base(chip, path);
-	unsigned int tag = path == ZXR_PCM_MIC ? ZXR_CAPTURE_TAG :
+	unsigned int tag = path == Z_PCM_MIC ? Z_CAPTURE_TAG :
 			   chip->playback_stream_tag;
 	unsigned int max_periods = zxr_bdl_max(substream);
 	unsigned int bdl_max = max_periods;
@@ -787,12 +787,12 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 	err = zxr_card_ready(chip);
 	if (err)
 		goto out;
-	if (path == ZXR_PCM_OPTICAL) {
+	if (path == Z_PCM_OPTICAL) {
 		err = zxr_optical_setup(chip);
 		if (err)
 			goto out;
 	}
-	if (path == ZXR_PCM_PLAYBACK) {
+	if (path == Z_PCM_PLAYBACK) {
 		/* PCM 0 ("ZxR ACM") plays every output: the processed DSP
 		 * route in Headphones and Speakers, and the Direct converter
 		 * when Output Select is Direct Stereo. PCM 1 remains the raw
@@ -801,21 +801,21 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 		 */
 		if (p->direct_pcm != 0xff &&
 		    substream->pcm->device == p->direct_pcm &&
-		    chip->z.output != ZXR_DIRECT)
+		    chip->z.output != Z_OUTPUT_DIRECT)
 			goto out;
 		if (!chip->z.output_valid) {
 			err = -EIO;
 			goto out;
 		}
 		/* Direct Stereo has no DSP mixer, so it is stereo only. */
-		if (chip->z.output == ZXR_DIRECT && runtime->channels != 2) {
+		if (chip->z.output == Z_OUTPUT_DIRECT && runtime->channels != 2) {
 			err = -EINVAL;
 			goto out;
 		}
 		/* Refuse only the stale runtime that was live in Direct; a
 		 * fresh 192 kHz stream on the processed path is unchanged. */
 		if (chip->z.reneg_runtime == runtime &&
-		    chip->z.output != ZXR_DIRECT && runtime->rate > 96000) {
+		    chip->z.output != Z_OUTPUT_DIRECT && runtime->rate > 96000) {
 			chip->z.reneg_runtime = NULL;
 			err = -EINVAL;
 			goto out;
@@ -828,8 +828,8 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 	bdl = zxr_pcm_bdl(chip, path, &bdl_dma);
 	if (!bdl || !frame || runtime->periods < 2 ||
 	    runtime->periods > max_periods ||
-	    period < ZXR_PERIOD_BYTES_MIN ||
-	    period % frame || period % ZXR_PERIOD_BYTES_STEP ||
+	    period < Z_PCM_PERIOD_BYTES_MIN ||
+	    period % frame || period % Z_PCM_PERIOD_BYTES_STEP ||
 	    bytes != period * runtime->periods ||
 	    zxr_bdl_entries(period, runtime->periods, runtime->dma_addr,
 			    bdl_max) > bdl_max) {
@@ -837,11 +837,11 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 		goto out;
 	}
 
-	if (path == ZXR_PCM_OPTICAL)
+	if (path == Z_PCM_OPTICAL)
 		tag = CREATIVE_OPT_STREAM_TAG;
-	else if (path == ZXR_PCM_WUH)
+	else if (path == Z_PCM_WUH)
 		tag = creative_xcaps[CREATIVE_XCAP_WUH].tag;
-	if (path == ZXR_PCM_MIC) {
+	if (path == Z_PCM_MIC) {
 		err = creative_zxr_recover_capture(chip);
 		if (err)
 			goto out;
@@ -863,7 +863,7 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 	creative_hda_writew(chip, base + AZX_REG_SD_FORMAT, format);
 	creative_hda_writel(chip, base + AZX_REG_SD_BDLPL, lower_32_bits(bdl_dma));
 	creative_hda_writel(chip, base + AZX_REG_SD_BDLPU, upper_32_bits(bdl_dma));
-	if (path == ZXR_PCM_OPTICAL) {
+	if (path == Z_PCM_OPTICAL) {
 		mutex_lock(&chip->spdif_mutex);
 		chip->zxr.optical_nonaudio =
 			p->passthrough_pcm != 0xff &&
@@ -873,34 +873,34 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 		if (err)
 			zxr_optical_error_locked(chip, err);
 		mutex_unlock(&chip->spdif_mutex);
-	} else if (path == ZXR_PCM_PLAYBACK) {
+	} else if (path == Z_PCM_PLAYBACK) {
 		err = creative_zxr_bind_playback(chip, format, tag, runtime->rate);
 	} else {
-		if (path == ZXR_PCM_WUH)
+		if (path == Z_PCM_WUH)
 			err = creative_zxr_prepare_wuh(chip);
 		err = err ?: zxr_adc_verb(chip, path, AC_VERB_SET_STREAM_FORMAT, format);
 		err = err ?: zxr_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID,
 					 tag << 4);
 	}
-	if (!err && path == ZXR_PCM_MIC) {
+	if (!err && path == Z_PCM_MIC) {
 		err = creative_zxr_prepare_capture(chip, tag << 4);
 		if (err && zxr_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0))
 			dev_warn_ratelimited(chip->dev,
 					     "%s: capture ADC detach failed\n",
 					     p->tag);
 	}
-	if (err && path == ZXR_PCM_WUH &&
+	if (err && path == Z_PCM_WUH &&
 	    zxr_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0))
 		dev_warn_ratelimited(chip->dev,
 				     "%s: What U Hear ADC detach failed\n",
 				     p->tag);
-	if (!err && path != ZXR_PCM_OPTICAL)
+	if (!err && path != Z_PCM_OPTICAL)
 		zxr_pcm_format(chip, path, format);
 	/* Speaker Config follows a stream that is still playing 1.5 s later,
 	 * as on the AE-9: PipeWire probes profiles at login, so a short-lived
 	 * 6-channel open must not flip the DSP.
 	 */
-	if (!err && path == ZXR_PCM_PLAYBACK && chip->z.output != ZXR_DIRECT) {
+	if (!err && path == Z_PCM_PLAYBACK && chip->z.output != Z_OUTPUT_DIRECT) {
 		chip->spk_follow_ch = runtime->channels;
 		mod_delayed_work(chip->wq, &chip->spk_follow_work,
 				 msecs_to_jiffies(1500));
@@ -914,7 +914,7 @@ static int zxr_pcm_trigger(struct snd_pcm_substream *substream, int cmd)
 {
 	struct creative_chip *chip = snd_pcm_substream_chip(substream);
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
+	enum z_pcm_path path = z_pcm_path(substream);
 	unsigned int base = zxr_pcm_base(chip, path);
 	u16 *configured = zxr_pcm_configured(chip, path);
 	unsigned long flags;
@@ -926,8 +926,8 @@ static int zxr_pcm_trigger(struct snd_pcm_substream *substream, int cmd)
 		err = zxr_pcm_ready(chip, path);
 		if (!err) {
 			if (READ_ONCE(*configured) &&
-			    (path != ZXR_PCM_PLAYBACK || chip->z.output_valid) &&
-			    (path != ZXR_PCM_MIC || chip->z.infx_valid))
+			    (path != Z_PCM_PLAYBACK || chip->z.output_valid) &&
+			    (path != Z_PCM_MIC || chip->z.infx_valid))
 				creative_stream_start(chip, base);
 			else
 				err = -EPIPE;
@@ -952,7 +952,7 @@ static int zxr_pcm_trigger(struct snd_pcm_substream *substream, int cmd)
 static snd_pcm_uframes_t zxr_pcm_pointer(struct snd_pcm_substream *substream)
 {
 	struct creative_chip *chip = snd_pcm_substream_chip(substream);
-	unsigned int base = zxr_pcm_base(chip, zxr_pcm_path(substream));
+	unsigned int base = zxr_pcm_base(chip, z_pcm_path(substream));
 	unsigned int pos;
 
 	if (creative_dead(chip))
@@ -985,7 +985,7 @@ static void zxr_wuh_pcm_init(struct creative_chip *chip)
 {
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
 	const char *name = p->wuh_name ? p->wuh_name : "What U Hear";
-	size_t buffer = creative_dma_size(chip, ZXR_CAP_BUFFER_BYTES_MAX);
+	size_t buffer = creative_dma_size(chip, Z_PCM_CAP_BUFFER_BYTES_MAX);
 	struct snd_pcm *pcm;
 	int err;
 
@@ -1026,7 +1026,7 @@ int z_pcm_init_base(struct creative_chip *chip)
 	const struct z_card_desc *d = z_card(chip);
 	const char *name = p->pcm0_name ? p->pcm0_name :
 			   (d && d->name ? d->name : p->tag);
-	size_t buffer = creative_dma_size(chip, CREATIVE_PCM_BDL_MAX * ZXR_BDL_ENTRY_BYTES);
+	size_t buffer = creative_dma_size(chip, CREATIVE_PCM_BDL_MAX * Z_PCM_BDL_ENTRY_BYTES);
 	struct snd_pcm *pcm;
 	int err;
 
diff --git a/cards/z/z_seq.c b/cards/z/z_seq.c
index 3f4af78..4eab62e 100644
--- a/cards/z/z_seq.c
+++ b/cards/z/z_seq.c
@@ -414,7 +414,7 @@ static int zxr_monitor_apply(struct creative_chip *chip, bool requested)
 	lockdep_assert_held(&chip->z.mutex);
 	if (!READ_ONCE(chip->dsp_done))
 		return -EBUSY;
-	active = requested && chip->z.output != ZXR_DIRECT;
+	active = requested && chip->z.output != Z_OUTPUT_DIRECT;
 	err = zxr_monitor_write(chip, active);
 	if (err) {
 		/* Do not leave one of the pair on after a failed set. */
@@ -673,7 +673,7 @@ int creative_zxr_prepare_capture(struct creative_chip *chip, u8 binding)
 		 "ZxR mic diag capture-prepare controls boost=%u capture=%#04x/%#04x enabled=%u infx=%u\n",
 		 chip->z.mic_boost, chip->z.capture_volume[0],
 		 chip->z.capture_volume[1], chip->z.capture_enabled,
-		 chip->z.infx_applied.value[ZXR_INFX_MASTER]);
+		 chip->z.infx_applied.value[Z_INFX_MASTER]);
 	ctl = creative_hda_readb(chip,
 				CREATIVE_CAP_STREAM_BASE + AZX_REG_SD_CTL + 2);
 	format = creative_hda_readw(chip,
diff --git a/cards/z/zxr/zxr.h b/cards/z/zxr/zxr.h
index 2ffe43f..a8069ae 100644
--- a/cards/z/zxr/zxr.h
+++ b/cards/z/zxr/zxr.h
@@ -7,10 +7,10 @@
 #include <linux/types.h>
 #include "../z.h"
 struct snd_kcontrol;
-struct zxr_outfx;
+struct z_outfx;
 
-#define ZXR_CAPTURE_TAG 2
-#define ZXR_WUH_ADC 0x0a
+#define ZXR_CAPTURE_TAG Z_CAPTURE_TAG
+#define ZXR_WUH_ADC Z_WUH_ADC
 
 /* ZxR DBpro capture: TOSLINK in on input descriptor 1 (BAR0+0xa0) and the
  * RCA line-in on input descriptor 3 (BAR0+0xe0). The latter needs a fourth
diff --git a/cards/z/zxr/zxr_core.c b/cards/z/zxr/zxr_core.c
index b864e51..6c9e1ab 100644
--- a/cards/z/zxr/zxr_core.c
+++ b/cards/z/zxr/zxr_core.c
@@ -246,8 +246,8 @@ static int zxr_set_headphone_gain(struct creative_chip *chip, bool high)
  * output or a Direct Stereo stream routed to the ACM pin. */
 static bool zxr_acm_headphones_active(const struct creative_chip *chip)
 {
-	return chip->z.output == ZXR_HEADPHONES ||
-	       (chip->z.output == ZXR_DIRECT && chip->zxr.direct_hp);
+	return chip->z.output == Z_OUTPUT_HEADPHONES ||
+	       (chip->z.output == Z_OUTPUT_DIRECT && chip->zxr.direct_hp);
 }
 
 /*
@@ -275,7 +275,7 @@ static void zxr_headphone_gain_notify(struct creative_chip *chip,
 }
 
 static int zxr_apply_infx(struct creative_chip *chip,
-			  const struct zxr_infx_state *requested, u8 binding);
+			  const struct z_infx_state *requested, u8 binding);
 static int zxr_outfx_restore(struct creative_chip *chip, bool speakers);
 static int zxr_headphone_config(struct creative_chip *chip);
 
@@ -320,7 +320,7 @@ static int zxr_direct_output_put(struct snd_kcontrol *kc,
 	err = zxr_mixer_ready(chip);
 	if (err)
 		goto out;
-	if (chip->z.output != ZXR_DIRECT || !chip->z.output_valid) {
+	if (chip->z.output != Z_OUTPUT_DIRECT || !chip->z.output_valid) {
 		err = -EBUSY;
 		goto out;
 	}
@@ -373,7 +373,7 @@ static int zxr_add_playback_controls(struct creative_chip *chip)
 	struct snd_kcontrol *kc;
 	int err = zxr_add_outfx_controls(chip);
 
-	err = err ?: snd_ctl_add(chip->card, snd_ctl_new1(&zxr_output, chip));
+	err = err ?: snd_ctl_add(chip->card, snd_ctl_new1(&z_output, chip));
 	if (!err && zxr_direct_available(chip))
 		err = snd_ctl_add(chip->card,
 				  snd_ctl_new1(&zxr_direct_output, chip));
@@ -698,7 +698,7 @@ static int zxr_bringup(struct creative_chip *chip)
 	WRITE_ONCE(chip->pb_format, 0);
 	chip->z.playback_nid = 0;
 	chip->zxr.direct_cleanup = false;
-	chip->z.dsp_playback_ref = ZXR_DSP_REF_ABSENT;
+	chip->z.dsp_playback_ref = Z_DSP_REF_ABSENT;
 	chip->z.processed_route_ready = false;
 	chip->z.src_clock = 0;
 	WRITE_ONCE(chip->cap_format, 0);
@@ -735,10 +735,10 @@ static int zxr_bringup(struct creative_chip *chip)
 	}
 	if (clock_err)
 		err = clock_err;
-	else if (chip->z.output == ZXR_DIRECT)
-		err = zxr_apply_output(chip, ZXR_DIRECT);
+	else if (chip->z.output == Z_OUTPUT_DIRECT)
+		err = zxr_apply_output(chip, Z_OUTPUT_DIRECT);
 	else
-		err = zxr_setup_output(chip, chip->z.output == ZXR_SPEAKERS);
+		err = zxr_setup_output(chip, chip->z.output == Z_OUTPUT_SPEAKERS);
 	if (creative_dead(chip))
 		err = -ENODEV;
 	if (err) {
@@ -784,8 +784,8 @@ static int zxr_bringup(struct creative_chip *chip)
 	zxr_monitor_sync(chip);
 	dev_info(chip->dev, "ZxR: %s, microphone %s\n",
 		 !chip->z.output_valid ? "playback unavailable" :
-		 chip->z.output == ZXR_DIRECT ? "RCA Direct Stereo selected" :
-		 chip->z.output == ZXR_SPEAKERS ? "RCA speakers configured" :
+		 chip->z.output == Z_OUTPUT_DIRECT ? "RCA Direct Stereo selected" :
+		 chip->z.output == Z_OUTPUT_SPEAKERS ? "RCA speakers configured" :
 		 "ACM headphones configured",
 		 chip->z.mic_needs_setup ? "waiting for D0" : "configured");
 out:
@@ -860,7 +860,7 @@ static void zxr_shutdown(struct creative_chip *chip, const char *why)
 			err = zxr_stream(chip, 0x03, false);
 			err = err ?: zxr_stream(chip, 0x04, false);
 			err = err ?: zxr_stop_playback_route(chip);
-			if (chip->z.dsp_playback_ref == ZXR_DSP_REF_OWNED)
+			if (chip->z.dsp_playback_ref == Z_DSP_REF_OWNED)
 				err = err ?: zxr_stream(chip, ZXR_DSP_PLAYBACK_STREAM, false);
 			err = err ?: zxr_rate(chip, 0x41, ZXR_SR_192);
 			err = err ?: zxr_rate(chip, 0x91, ZXR_SR_192);
diff --git a/cards/z/zxr/zxr_fx.c b/cards/z/zxr/zxr_fx.c
index 7ea2bea..a55fb96 100644
--- a/cards/z/zxr/zxr_fx.c
+++ b/cards/z/zxr/zxr_fx.c
@@ -5,13 +5,13 @@
 // (Z/Zx/Z SE until measured) exposes no InFX controls and applies no
 // requests. The ZxR keeps the existing 19 controls and defaults.
 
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
 };
 
@@ -31,7 +31,7 @@ const struct z_fx_profile zxr_fx_profile = {
 	.outfx = true,
 	.outfx_defaults = zxr_outfx_defaults,
 	.outfx_default_count = ARRAY_SIZE(zxr_outfx_defaults),
-	.outfx_spk_cfg = ZXR_SPK_2_0,
+	.outfx_spk_cfg = Z_SPK_2_0,
 	.outfx_xover = 80,
 	.outfx_xbass_spk = { 8, 0, 10 },
 	.outfx_xbass_hp = { 8, 1, 50 },
diff --git a/cards/z/zxr/zxr_pcm.c b/cards/z/zxr/zxr_pcm.c
index b3685c3..4ace4a3 100644
--- a/cards/z/zxr/zxr_pcm.c
+++ b/cards/z/zxr/zxr_pcm.c
@@ -125,7 +125,7 @@ static void zxr_optical_pcm_init(struct creative_chip *chip, size_t buffer)
 static int zxr_pcm_add_devices(struct creative_chip *chip)
 {
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
-	size_t buffer = creative_dma_size(chip, CREATIVE_PCM_BDL_MAX * ZXR_BDL_ENTRY_BYTES);
+	size_t buffer = creative_dma_size(chip, CREATIVE_PCM_BDL_MAX * Z_PCM_BDL_ENTRY_BYTES);
 	struct snd_pcm *pcm;
 	int err;
 
@@ -164,7 +164,7 @@ static int zxr_optical_clear_locked(struct creative_chip *chip)
 	lockdep_assert_held(&chip->z.mutex);
 	lockdep_assert_held(&chip->spdif_mutex);
 	WRITE_ONCE(chip->zxr.optical_ready, false);
-	zxr_pcm_format(chip, ZXR_PCM_OPTICAL, 0);
+	zxr_pcm_format(chip, Z_PCM_OPTICAL, 0);
 	chip->zxr.optical_nonaudio = false;
 	chip->spdif_out_sent = 0;
 	if (!chip->zxr.optical_touched)
diff --git a/cards/z/zxr/zxr_seq.c b/cards/z/zxr/zxr_seq.c
index df9f2b4..4e19816 100644
--- a/cards/z/zxr/zxr_seq.c
+++ b/cards/z/zxr/zxr_seq.c
@@ -368,7 +368,7 @@ static int zxr_setup_headphones(struct creative_chip *chip)
 	bool was_valid = chip->zxr.hp_gain_valid;
 	bool was_high = chip->zxr.hp_high_gain;
 	/* Direct left the ACM relay, DAC2PORT and 600 Ohm exactly as they are. */
-	bool same_relay = chip->z.output == ZXR_DIRECT && chip->zxr.direct_hp;
+	bool same_relay = chip->z.output == Z_OUTPUT_DIRECT && chip->zxr.direct_hp;
 	int err = 0;
 
 	if (!same_relay) {
@@ -474,12 +474,12 @@ static int zxr_enable_speaker_pins(struct creative_chip *chip)
 	int err;
 
 	err = zxr_enable_rca_pins(chip);
-	if (cfg == ZXR_SPK_2_0)
+	if (cfg == Z_SPK_2_0)
 		err = err ?: zxr_set_output_pin(chip, ZXR_CENTER_LFE_PIN, 0);
 	else
 		err = err ?: zxr_set_output_pin(chip, ZXR_CENTER_LFE_PIN,
 						AC_PINCTL_OUT_EN);
-	if (cfg < ZXR_SPK_4_0)
+	if (cfg < Z_SPK_4_0)
 		return err ?: zxr_set_output_pin(chip, ZXR_REAR_SURR_PIN, 0);
 	return err ?: zxr_set_output_pin(chip, ZXR_REAR_SURR_PIN,
 					 AC_PINCTL_OUT_EN);
@@ -488,7 +488,7 @@ static int zxr_enable_speaker_pins(struct creative_chip *chip)
 static int zxr_setup_speakers(struct creative_chip *chip)
 {
 	/* Direct from the RCA side already has the speaker relay and DAC2PORT. */
-	bool same_relay = chip->z.output == ZXR_DIRECT && !chip->zxr.direct_hp;
+	bool same_relay = chip->z.output == Z_OUTPUT_DIRECT && !chip->zxr.direct_hp;
 	int err = 0;
 
 	if (!same_relay)
@@ -519,7 +519,7 @@ static int zxr_setup_output(struct creative_chip *chip, bool speakers)
 
 static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on)
 {
-	enum zxr_dsp_playback_ref target = on ? ZXR_DSP_REF_OWNED : ZXR_DSP_REF_ABSENT;
+	enum z_dsp_playback_ref target = on ? Z_DSP_REF_OWNED : Z_DSP_REF_ABSENT;
 	int refs, host, wuh, expected, actual, err, command_err;
 	u8 bindings;
 
@@ -538,13 +538,13 @@ static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on)
 	    refs < !!host + !!wuh)
 		return -EIO;
 	bindings = (host ? BIT(0) : 0) | (wuh ? BIT(1) : 0);
-	if (chip->z.dsp_playback_ref == ZXR_DSP_REF_UNKNOWN) {
+	if (chip->z.dsp_playback_ref == Z_DSP_REF_UNKNOWN) {
 		if (bindings != chip->z.dsp_ref_bindings)
 			return -EAGAIN;
 		if (refs == chip->z.dsp_ref_floor)
-			chip->z.dsp_playback_ref = ZXR_DSP_REF_ABSENT;
+			chip->z.dsp_playback_ref = Z_DSP_REF_ABSENT;
 		else if (refs == chip->z.dsp_ref_floor + 1)
-			chip->z.dsp_playback_ref = ZXR_DSP_REF_OWNED;
+			chip->z.dsp_playback_ref = Z_DSP_REF_OWNED;
 		else
 			return -EIO;
 		if (chip->z.dsp_playback_ref == target)
@@ -572,7 +572,7 @@ static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on)
 		chip->z.dsp_playback_ref = target;
 		return 0;
 	}
-	chip->z.dsp_playback_ref = ZXR_DSP_REF_UNKNOWN;
+	chip->z.dsp_playback_ref = Z_DSP_REF_UNKNOWN;
 	dev_warn_ratelimited(chip->dev,
 			     "ZxR: cannot verify DSP playback references (%d -> %d, expected %d)\n",
 			     refs, actual, expected);
```
