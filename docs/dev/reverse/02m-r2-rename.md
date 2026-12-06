# 02m — R2 family function/type rename

Status: proposed patch, 2026-12-06. Basis: `3cde4f2`
(`test: add the Z-family naming audit`), with the current `cards/z/` tree.
No source edits were made in this repository and no QEMU/VM was run; the
patch below is apply-checkable.

Prompt note: the task text says C7b/C7c are uncommitted. In this checkout
they are committed as `5b840f3` (`z: move jack/output/debugfs/controls into
z_core.c`), followed by docs and the naming audit. The patch was generated
against the current worktree, which is clean except for an unrelated
untracked `docs/dev/reverse/04j-c6c-c8b.md`. It also applies to a tree where
the same C7b/C7c changes are merely uncommitted.

## 1. Scope and result

R2 renames family-owned `zxr_*` identifiers to `z_*` in:

```text
cards/z/z.h
cards/z/z_core.c
cards/z/z_seq.c
cards/z/z_pcm.c
cards/z/z_fx.c
cards/z/z/z_route.c
```

Call sites also have to follow the renamed API, so the patch updates:

```text
cards/z/zxr/zxr.h
cards/z/zxr/zxr_core.c
cards/z/zxr/zxr_fx.c
cards/z/zxr/zxr_pcm.c
cards/z/zxr/zxr_seq.c
creative_core.c                  # z_debugfs_init call/forward declaration
```

The patch changes 200 identifiers and 939 lines in 12 files. It is a pure
rename: no statements, control flow, values, mixer names, or ABI strings
change.

## 2. Mapping

### 2.1 Types and enums

| Current | Target |
| --- | --- |
| `enum zxr_output` | `enum z_output` |
| `enum zxr_speaker_cfg` | `enum z_speaker_cfg` |
| `enum zxr_dsp_playback_ref` | `enum z_dsp_playback_ref` |
| `enum zxr_pcm_path` | `enum z_pcm_path` |
| `enum zxr_infx_control` | `enum z_infx_control` |
| `struct zxr_infx_state` | `struct z_infx_state` |
| `struct zxr_retained_dma` | `struct z_retained_dma` |
| `struct zxr_outfx` | `struct z_outfx` |
| `enum zxr_outfx_type` | `enum z_outfx_type` |
| `struct zxr_outfx_param` | `struct z_outfx_param` |
| `struct zxr_outfx_state` | `struct z_outfx_state` |
| `struct zxr_speaker_state` | `struct z_speaker_state` |
| `struct zxr_route_entry` | `struct z_route_entry` |

`ZXR_*` enum constants/macros are **not** renamed here; that is R1. The R2
patch only changes the type tags and the code that uses them.

### 2.2 Family functions and family control objects

All family `zxr_*` identifiers are renamed by preserving the suffix, for
example:

| Current | Target |
| --- | --- |
| `zxr_read` / `zxr_write` / `zxr_chip_verb` | `z_read` / `z_write` / `z_chip_verb` |
| `zxr_scp` / `zxr_stream` / `zxr_effect_scp` | `z_scp` / `z_stream` / `z_effect_scp` |
| `zxr_param` / `zxr_rate` / `zxr_pll` / `zxr_8051_write` | `z_param` / `z_rate` / `z_pll` / `z_8051_write` |
| `zxr_wake_*` / `zxr_require_group_d0` / `zxr_power_is_d0` | `z_wake_*` / `z_require_group_d0` / `z_power_is_d0` |
| `zxr_monitor_*` / `zxr_capture_*` / `zxr_jack_*` | `z_monitor_*` / `z_capture_*` / `z_jack_*` |
| `zxr_master_volume` / `zxr_master_switch` / `zxr_capture_controls` | `z_master_volume` / `z_master_switch` / `z_capture_controls` |
| `zxr_output` / `zxr_output_*` / `zxr_apply_output` / `zxr_setup_output` | `z_output` / `z_output_*` / `z_apply_output` / `z_setup_output` |
| `zxr_headphone_config` / `zxr_headphone_tuning` | `z_headphone_config` / `z_headphone_tuning` |
| `zxr_pcm_*` (family engine and ops) | `z_pcm_*` |
| `zxr_outfx_*` (family functions) | `z_outfx_*` |
| `zxr_infx_*` (family functions and control array) | `z_infx_*` |
| `zxr_eq_preset` / `zxr_eq_tlv` | `z_eq_preset` / `z_eq_tlv` |
| `zxr_speaker_*` / `zxr_spk_has_lfe` / `zxr_spk_tlv` | `z_speaker_*` / `z_spk_has_lfe` / `z_spk_tlv` |
| `zxr_voice_*` / `zxr_program_voice` / `zxr_switch_infx` | `z_voice_*` / `z_program_voice` / `z_switch_infx` |
| `zxr_add_outfx_*` / `zxr_add_speaker_controls` | `z_add_outfx_*` / `z_add_speaker_controls` |
| `zxr_dbg_*` / `zxr_debugfs_init` | `z_dbg_*` / `z_debugfs_init` |
| `zxr_volume_*` / `zxr_capture_volume_*` / `zxr_mic_boost_*` | `z_volume_*` / `z_capture_volume_*` / `z_mic_boost_*` |
| `zxr_chmaps` / `zxr_ch_list` / `zxr_ch_constraint` | `z_chmaps` / `z_ch_list` / `z_ch_constraint` |
| `zxr_pcm_hardware` / `zxr_pcm_ops` | `z_pcm_hardware` / `z_pcm_ops` |

The full exhaustive mapping is the patch in section 5; the table above is
the naming rule. `zxr_gpio_command` is also family code: `cards/z/z/z_route.c`
uses it, so its definition in `cards/z/zxr/zxr_core.c` and all call sites
become `z_gpio_command`.

## 3. Kept as card-only / later R3 data

These intentionally keep `zxr_`:

- `chip->zxr.*` (the ZxR state fields), unchanged.
- `zxr_direct_*` (`zxr_direct_available`, clock, pin, route).
- `zxr_line_in_*` (`zxr_line_in_mute_get/put`).
- 600-ohm/ACM/RCA helpers:
  `zxr_enable_acm_hp_pins`, `zxr_select_acm_hp`,
  `zxr_enable_rca_pins`, `zxr_select_rca`.
- ZxR profile/pincfg/optical/sequence data:
  `zxr_pincfgs`, `zxr_optical`, `zxr_seq_hw`,
  `zxr_pcm_profile`, `zxr_fx_profile`.
- ZxR default tables moved later in R3:
  `zxr_eq_curves`, `zxr_eq_names`, `zxr_eq_scout`,
  `zxr_spk_names`, `zxr_spk_cfgs`, `zxr_sv_modes`,
  `zxr_outfx_params`, `zxr_outfx_ranges`,
  `zxr_infx_defaults`, `zxr_outfx_defaults`.
- `zxr_headphone_jack`: the unused ZxR-only Headphone Jack control object;
  it stays with the card-only code until R3.
- All `zxr_*`/`ZXR_*` inside `cards/z/zxr/` that are card code.
- `creative_zxr_*` names are left alone: R2 is the `zxr_*` prefix rename;
  the `creative_zxr_*` family API is a separate naming pass
  (`creative_zxr_dbpro_*`, `creative_zxr_line_in_*`,
  `creative_zxr_optical_shutdown` are card-only anyway).

## 4. Manual exceptions and collision avoidance

1. `zxr_bar2_init` stays. `z_bar2_init` already exists in
   `cards/z/z/z_route.c` with the Z init table; `zxr_bar2_init` is the
   ZxR table/helper and is called from `zxr_seq.c`. Renaming it would
   collide with the Z-specific function.
2. `zxr_spk_delay_val` stays. `z_spk_delay_val` already exists in
   `cards/z/z/z_route.c`; the `zxr_` one is the ZxR 220 us default helper.
3. `zxr_optical_available`, `zxr_optical_setup`,
   `zxr_optical_error_locked` stay. Their definitions live in
   `cards/z/zxr/zxr_pcm.c`, which is included at the end of
   `cards/z/z_pcm.c`; the family file only forward-declares/calls them.
   Renaming the declarations without moving the card definitions would
   break the included file.
4. `zxr_pcm_profile` and `zxr_fx_profile` stay. `z_pcm_profile` and
   `z_fx_profile` are already family types/tables; these two are ZxR
   profile data for R3.
5. `zxr_headphone_jack` stays. It is a ZxR-only control object and is not
   family API; R3 moves/removes it with the card-only code.
6. `creative_core.c` changes only `zxr_debugfs_init` to
   `z_debugfs_init` (forward declaration and call). This is required by
   the family function rename; no ZxR card code changes there.
7. All card call sites in `cards/z/zxr/*.c` were updated for renamed
   family API, but card-only `zxr_*` definitions and data were not.

## 5. Validation

### `git apply --check`

The patch in section 6 was tested against this checkout:

```text
$ git apply --check /tmp/opencode/r2-u1.patch
(no output; exit 0)
```

### Clean build

The patch was applied to a temporary copy of the current tree, then:

```text
$ make clean
$ make -j4
...
  LD [M]  snd-hda-codec-creative.ko
  BTF [M] snd-hda-codec-creative.ko
Skipping BTF generation ... due to unavailability of vmlinux
```

Exit 0, with **0 warnings** and no errors.

### Audit after the patch

- Remaining lowercase `zxr_` in the six family files is only the card-only
  list above, plus comments and the `#include "zxr/..."` path strings.
- `chip->zxr.*` is intact.
- Uppercase `ZXR_*` remains (R1 scope).
- `zxr_gpio_command` was the only family helper defined in a `zxr/` file
  whose name changed in this pass; all three callers moved to
  `z_gpio_command`.

### ZxR acceptance gate

R2 is a rename-only patch. The acceptance gate after applying it is:

```sh
make clean && make -j4
# install/reboot the rebuilt module on the ZxR machine
tests/zxr-acceptance.sh --read-only
tests/zxr-acceptance.sh --with-hardware
# or the project's usual hardware sequence for the ZxR
```

Require the same PASS set as the pre-R2 baseline, no new FAIL/SKIP except
intentional ones, no new WARN/BUG in dmesg, unchanged PCM/control names and
mixer order. `tests/z-family-*` remain SKIP on a ZxR-only host; run them
separately on a Z-family card when available.

Hardware acceptance was **not run** for this patch because the patch is not
applied to the live tree/module. No QEMU/VM was used.

### Rollback

```sh
git apply -R /tmp/opencode/r2-u1.patch
# or: git checkout -- cards/z/z.h cards/z/z_core.c cards/z/z_seq.c \
#       cards/z/z_pcm.c cards/z/z_fx.c cards/z/z/z_route.c \
#       cards/z/zxr/zxr.h cards/z/zxr/zxr_core.c cards/z/zxr/zxr_fx.c \
#       cards/z/zxr/zxr_pcm.c cards/z/zxr/zxr_seq.c creative_core.c
make clean && make -j4
# reinstall/reboot the old module
tests/zxr-acceptance.sh --read-only
```

## 6. Patch

The following is the complete patch, generated against the current tree.
Save it as `/tmp/opencode/r2-u1.patch` and run:

```sh
git apply --check /tmp/opencode/r2-u1.patch
git apply /tmp/opencode/r2-u1.patch
make clean && make -j4
```

```diff
diff --git a/cards/z/z.h b/cards/z/z.h
index 245521d..9172708 100644
--- a/cards/z/z.h
+++ b/cards/z/z.h
@@ -29,3 +29,3 @@ struct snd_pcm_runtime;
 struct creative_xcap;
-struct zxr_outfx;
+struct z_outfx;
 
@@ -90,3 +90,3 @@ enum z_card_id {
  * family rename step). */
-enum zxr_output {
+enum z_output {
 	ZXR_HEADPHONES,
@@ -97,3 +97,3 @@ enum zxr_output {
 /* DSP 0x80/0x04 speaker layout; 2.0 keeps the old stereo 1.0/8.0 toggle. */
-enum zxr_speaker_cfg {
+enum z_speaker_cfg {
 	ZXR_SPK_2_0,
@@ -106,3 +106,3 @@ enum zxr_speaker_cfg {
 
-enum zxr_dsp_playback_ref {
+enum z_dsp_playback_ref {
 	ZXR_DSP_REF_ABSENT,
@@ -112,3 +112,3 @@ enum zxr_dsp_playback_ref {
 
-enum zxr_pcm_path {
+enum z_pcm_path {
 	ZXR_PCM_PLAYBACK,
@@ -120,3 +120,3 @@ enum zxr_pcm_path {
 
-struct zxr_retained_dma {
+struct z_retained_dma {
 	struct snd_dma_buffer audio;
@@ -127,3 +127,3 @@ struct zxr_retained_dma {
 
-enum zxr_infx_control {
+enum z_infx_control {
 	ZXR_INFX_MASTER,
@@ -155,3 +155,3 @@ enum zxr_infx_control {
 
-struct zxr_infx_state {
+struct z_infx_state {
 	s16 value[ZXR_INFX_COUNT];
@@ -164,3 +164,3 @@ struct zxr_infx_state {
 struct z_fx_profile {
-	const struct zxr_infx_state *infx_defaults;
+	const struct z_infx_state *infx_defaults;
 	bool infx;
@@ -186,3 +186,3 @@ struct z_state {
 	spinlock_t		start_lock; /* PCM START versus route changes */
-	struct zxr_retained_dma	retained[ZXR_PCM_COUNT];
+	struct z_retained_dma	retained[ZXR_PCM_COUNT];
 	bool			in_reset; /* confirmed GCTL reset; under mutex */
@@ -195,3 +195,3 @@ struct z_state {
 	bool			optical_nonaudio;
-	enum zxr_output		output; /* under mutex */
+	enum z_output		output; /* under mutex */
 	bool			output_valid; /* under start_lock */
@@ -202,3 +202,3 @@ struct z_state {
 	bool			direct_hp; /* Direct follows Headphones (ACM) */
-	enum zxr_dsp_playback_ref dsp_playback_ref; /* under mutex */
+	enum z_dsp_playback_ref dsp_playback_ref; /* under mutex */
 	u8			dsp_ref_floor; /* count without our reference */
@@ -234,3 +234,3 @@ struct z_state {
 	/* In the applied state, MASTER is the effective VIP route. */
-	struct zxr_infx_state	infx_requested, infx_applied;
+	struct z_infx_state	infx_requested, infx_applied;
 	bool			infx_valid;
@@ -241,3 +241,3 @@ struct z_state {
 	bool			wuh_pin_touched; /* under mutex */
-	struct zxr_outfx	*outfx; /* under mutex */
+	struct z_outfx	*outfx; /* under mutex */
 	/* Mic Monitor: the requested ALSA switch state, its 0..100 level, and
@@ -425,3 +425,3 @@ extern const struct creative_board creative_board_zse;
 /* Z route/GPIO/power hooks, implemented in cards/z/z/z_route.c. */
-struct zxr_speaker_state;
+struct z_speaker_state;
 extern int z_hw_stage;
@@ -440,3 +440,3 @@ int z_route_init(struct creative_chip *chip);
 u32 z_spk_delay_val(struct creative_chip *chip,
-		    const struct zxr_speaker_state *spk, unsigned int i);
+		    const struct z_speaker_state *spk, unsigned int i);
 
diff --git a/cards/z/z/z_route.c b/cards/z/z/z_route.c
index e23dd84..342ec13 100644
--- a/cards/z/z/z_route.c
+++ b/cards/z/z/z_route.c
@@ -39,3 +39,3 @@ static inline bool z_stage(int n)
 
-static const struct zxr_route_entry z_route_14[] = {
+static const struct z_route_entry z_route_14[] = {
 	{ 0, 0x0001f8c0 },	/* dst f8 src c0 */
@@ -46,3 +46,3 @@ static const struct zxr_route_entry z_route_14[] = {
 
-static const struct zxr_route_entry z_route_0c[] = {
+static const struct z_route_entry z_route_0c[] = {
 	{ 0,  0x0001e0c0 },	/* dst e0 src c0 */
@@ -150,3 +150,3 @@ int __maybe_unused z_pre_dsp(struct creative_chip *chip)
 		return err;
-	return zxr_write(chip, 0x11, AC_VERB_SET_PIN_WIDGET_CONTROL, 0x44);
+	return z_write(chip, 0x11, AC_VERB_SET_PIN_WIDGET_CONTROL, 0x44);
 }
@@ -171,3 +171,3 @@ int __maybe_unused z_set_pin_configs(struct creative_chip *chip)
 		for (byte = 0; byte < 4; byte++, cfg >>= 8) {
-			err = zxr_write(chip, d->pincfg[i].nid,
+			err = z_write(chip, d->pincfg[i].nid,
 					AC_VERB_SET_CONFIG_DEFAULT_BYTES_0 + byte,
@@ -179,3 +179,3 @@ int __maybe_unused z_set_pin_configs(struct creative_chip *chip)
 	for (i = 0; i < d->pincfg_count; i++) {
-		err = zxr_read(chip, ZXR_MAIN_CAD, d->pincfg[i].nid,
+		err = z_read(chip, ZXR_MAIN_CAD, d->pincfg[i].nid,
 			       AC_VERB_GET_CONFIG_DEFAULT, 0, &got);
@@ -227,7 +227,7 @@ static int z_gpio_std_set(struct creative_chip *chip, u8 pin, bool value)
 
-	err = zxr_read(chip, ZXR_MAIN_CAD, 1,
+	err = z_read(chip, ZXR_MAIN_CAD, 1,
 		       AC_VERB_GET_GPIO_DIRECTION, 0, &dir);
-	err = err ?: zxr_read(chip, ZXR_MAIN_CAD, 1,
+	err = err ?: z_read(chip, ZXR_MAIN_CAD, 1,
 			      AC_VERB_GET_GPIO_MASK, 0, &mask);
-	err = err ?: zxr_read(chip, ZXR_MAIN_CAD, 1,
+	err = err ?: z_read(chip, ZXR_MAIN_CAD, 1,
 			      AC_VERB_GET_GPIO_DATA, 0, &data);
@@ -243,5 +243,5 @@ static int z_gpio_std_set(struct creative_chip *chip, u8 pin, bool value)
 
-	err = zxr_write(chip, 1, AC_VERB_SET_GPIO_DIRECTION, dir);
-	err = err ?: zxr_write(chip, 1, AC_VERB_SET_GPIO_MASK, mask);
-	return err ?: zxr_write(chip, 1, AC_VERB_SET_GPIO_DATA, data);
+	err = z_write(chip, 1, AC_VERB_SET_GPIO_DIRECTION, dir);
+	err = err ?: z_write(chip, 1, AC_VERB_SET_GPIO_MASK, mask);
+	return err ?: z_write(chip, 1, AC_VERB_SET_GPIO_DATA, data);
 }
@@ -261,3 +261,3 @@ int z_gpio_write(struct creative_chip *chip, enum z_gpio_fn id, bool value)
 	if (line->path)
-		return zxr_gpio_command(chip,
+		return z_gpio_command(chip,
 				line->pin | (phys ? BIT(8) : 0));
@@ -279,6 +279,6 @@ int __maybe_unused z_gpio_init(struct creative_chip *chip)
 	}
-	err = zxr_write(chip, 1, AC_VERB_SET_GPIO_DIRECTION, 0x07);
-	err = err ?: zxr_write(chip, 1, AC_VERB_SET_GPIO_MASK, 0x07);
-	err = err ?: zxr_write(chip, 1, AC_VERB_SET_GPIO_DATA, 0x04);
-	return err ?: zxr_write(chip, 1, AC_VERB_SET_GPIO_DATA, 0x06);
+	err = z_write(chip, 1, AC_VERB_SET_GPIO_DIRECTION, 0x07);
+	err = err ?: z_write(chip, 1, AC_VERB_SET_GPIO_MASK, 0x07);
+	err = err ?: z_write(chip, 1, AC_VERB_SET_GPIO_DATA, 0x04);
+	return err ?: z_write(chip, 1, AC_VERB_SET_GPIO_DATA, 0x06);
 }
@@ -332,3 +332,3 @@ int z_select_output(struct creative_chip *chip, bool speakers)
 		}
-		err = zxr_gpio_command(chip, pin | (vals[i] ? BIT(8) : 0));
+		err = z_gpio_command(chip, pin | (vals[i] ? BIT(8) : 0));
 		if (err)
@@ -336,3 +336,3 @@ int z_select_output(struct creative_chip *chip, bool speakers)
 	}
-	return zxr_param(chip, 0x0d,
+	return z_param(chip, 0x0d,
 			 speakers ? d->dac2port_spk : d->dac2port_hp);
@@ -348,3 +348,3 @@ int z_route_init(struct creative_chip *chip)
 	if (!d || !d->use_alt_dacmap)
-		return zxr_processed_route(chip);
+		return z_processed_route(chip);
 
@@ -361,9 +361,9 @@ int z_route_init(struct creative_chip *chip)
 	}
-	err = zxr_playback_route(chip, 0x91, ZXR_SR_96);
+	err = z_playback_route(chip, 0x91, ZXR_SR_96);
 	if (err)
 		return err;
-	err = zxr_remap(chip, 0x14, z_route_14, ARRAY_SIZE(z_route_14));
+	err = z_remap(chip, 0x14, z_route_14, ARRAY_SIZE(z_route_14));
 	if (err)
 		return err;
-	return zxr_remap(chip, 0x0c, z_route_0c, ARRAY_SIZE(z_route_0c));
+	return z_remap(chip, 0x0c, z_route_0c, ARRAY_SIZE(z_route_0c));
 }
@@ -371,3 +371,3 @@ int z_route_init(struct creative_chip *chip)
 u32 z_spk_delay_val(struct creative_chip *chip,
-		    const struct zxr_speaker_state *spk, unsigned int i)
+		    const struct z_speaker_state *spk, unsigned int i)
 {
diff --git a/cards/z/z_core.c b/cards/z/z_core.c
index 297b5af..da14c6c 100644
--- a/cards/z/z_core.c
+++ b/cards/z/z_core.c
@@ -54,11 +54,11 @@
 static u8 zxr_direct_pin(struct creative_chip *chip);
-static int zxr_set_output_pin(struct creative_chip *chip, u8 nid, u16 mode);
-static int zxr_scp(struct creative_chip *chip, u8 module, u8 request, u32 value);
-static int zxr_monitor_apply(struct creative_chip *chip, bool requested);
-static void zxr_monitor_sync(struct creative_chip *chip);
-static int zxr_mute_pins(struct creative_chip *chip);
-static int zxr_stop_playback_route(struct creative_chip *chip);
-static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on);
-static int zxr_restore_processed_route(struct creative_chip *chip);
-static int zxr_setup_output(struct creative_chip *chip, bool speakers);
+static int z_set_output_pin(struct creative_chip *chip, u8 nid, u16 mode);
+static int z_scp(struct creative_chip *chip, u8 module, u8 request, u32 value);
+static int z_monitor_apply(struct creative_chip *chip, bool requested);
+static void z_monitor_sync(struct creative_chip *chip);
+static int z_mute_pins(struct creative_chip *chip);
+static int z_stop_playback_route(struct creative_chip *chip);
+static int z_set_dsp_playback_ref(struct creative_chip *chip, bool on);
+static int z_restore_processed_route(struct creative_chip *chip);
+static int z_setup_output(struct creative_chip *chip, bool speakers);
 static int zxr_select_acm_hp(struct creative_chip *chip);
@@ -69,12 +69,12 @@ static int zxr_direct_clock(struct creative_chip *chip, bool high_rate);
 static int zxr_direct_route(struct creative_chip *chip, unsigned int rate);
-static int zxr_wake_node(struct creative_chip *chip, u8 nid, bool *stayed_asleep);
-static bool zxr_power_is_d0(u32 state);
-static int zxr_set_mic_boost(struct creative_chip *chip, u8 boost);
-static int zxr_set_capture(struct creative_chip *chip, const u8 volume[2],
+static int z_wake_node(struct creative_chip *chip, u8 nid, bool *stayed_asleep);
+static bool z_power_is_d0(u32 state);
+static int z_set_mic_boost(struct creative_chip *chip, u8 boost);
+static int z_set_capture(struct creative_chip *chip, const u8 volume[2],
 			   bool enabled);
-static int zxr_outfx_bypass(struct creative_chip *chip);
-static int zxr_outfx_send_xbass(struct creative_chip *chip);
-static void zxr_outfx_xbass_swap(struct creative_chip *chip,
-				 enum zxr_output from, enum zxr_output to);
-static int zxr_headphone_config(struct creative_chip *chip);
+static int z_outfx_bypass(struct creative_chip *chip);
+static int z_outfx_send_xbass(struct creative_chip *chip);
+static void z_outfx_xbass_swap(struct creative_chip *chip,
+				 enum z_output from, enum z_output to);
+static int z_headphone_config(struct creative_chip *chip);
 static int zxr_line_in_mute_get(struct snd_kcontrol *kc,
@@ -84,3 +84,3 @@ static int zxr_line_in_mute_put(struct snd_kcontrol *kc,
 
-static int zxr_read(struct creative_chip *chip, u8 cad, u8 nid, u16 verb,
+static int z_read(struct creative_chip *chip, u8 cad, u8 nid, u16 verb,
 		    u16 value, u32 *response)
@@ -95,3 +95,3 @@ static int zxr_read(struct creative_chip *chip, u8 cad, u8 nid, u16 verb,
 
-static int zxr_write(struct creative_chip *chip, u8 nid, u16 verb, u16 val)
+static int z_write(struct creative_chip *chip, u8 nid, u16 verb, u16 val)
 {
@@ -99,11 +99,11 @@ static int zxr_write(struct creative_chip *chip, u8 nid, u16 verb, u16 val)
 
-	return zxr_read(chip, ZXR_MAIN_CAD, nid, verb, val, &response);
+	return z_read(chip, ZXR_MAIN_CAD, nid, verb, val, &response);
 }
 
-static int zxr_chip_verb(struct creative_chip *chip, u16 verb, u8 val)
+static int z_chip_verb(struct creative_chip *chip, u16 verb, u8 val)
 {
-	return zxr_write(chip, WIDGET_CHIP_CTRL, verb, val);
+	return z_write(chip, WIDGET_CHIP_CTRL, verb, val);
 }
 
-static int zxr_codec_id(struct creative_chip *chip, u8 cad, u32 *ssid)
+static int z_codec_id(struct creative_chip *chip, u8 cad, u32 *ssid)
 {
@@ -112,3 +112,3 @@ static int zxr_codec_id(struct creative_chip *chip, u8 cad, u32 *ssid)
 
-	err = zxr_read(chip, cad, 0, AC_VERB_PARAMETERS, AC_PAR_VENDOR_ID,
+	err = z_read(chip, cad, 0, AC_VERB_PARAMETERS, AC_PAR_VENDOR_ID,
 		       &vendor);
@@ -116,3 +116,3 @@ static int zxr_codec_id(struct creative_chip *chip, u8 cad, u32 *ssid)
 		return err ?: -ENODEV;
-	err = zxr_read(chip, cad, 0, AC_VERB_PARAMETERS, AC_PAR_SUBSYSTEM_ID,
+	err = z_read(chip, cad, 0, AC_VERB_PARAMETERS, AC_PAR_SUBSYSTEM_ID,
 		       ssid);
@@ -120,6 +120,6 @@ static int zxr_codec_id(struct creative_chip *chip, u8 cad, u32 *ssid)
 		return 0;
-	return zxr_read(chip, cad, 1, AC_VERB_GET_SUBSYSTEM_ID, 0, ssid);
+	return z_read(chip, cad, 1, AC_VERB_GET_SUBSYSTEM_ID, 0, ssid);
 }
 
-static int zxr_set_dac_volume(struct creative_chip *chip, u8 nid,
+static int z_set_dac_volume(struct creative_chip *chip, u8 nid,
 			      const u8 volume[2])
@@ -134,5 +134,5 @@ static int zxr_set_dac_volume(struct creative_chip *chip, u8 nid,
 	 */
-	err = zxr_write(chip, nid, AC_VERB_SET_AMP_GAIN_MUTE,
+	err = z_write(chip, nid, AC_VERB_SET_AMP_GAIN_MUTE,
 			AC_AMP_SET_OUTPUT | AC_AMP_SET_LEFT | mute | volume[0]);
-	return err ?: zxr_write(chip, nid, AC_VERB_SET_AMP_GAIN_MUTE,
+	return err ?: z_write(chip, nid, AC_VERB_SET_AMP_GAIN_MUTE,
 				AC_AMP_SET_OUTPUT | AC_AMP_SET_RIGHT | mute |
@@ -141,3 +141,3 @@ static int zxr_set_dac_volume(struct creative_chip *chip, u8 nid,
 
-static int zxr_set_volume(struct creative_chip *chip, const u8 volume[2])
+static int z_set_volume(struct creative_chip *chip, const u8 volume[2])
 {
@@ -146,4 +146,4 @@ static int zxr_set_volume(struct creative_chip *chip, const u8 volume[2])
 	/* Front and Center/Sub were already programmed by the stereo path. */
-	err = zxr_set_dac_volume(chip, ZXR_DAC, volume);
-	err = err ?: zxr_set_dac_volume(chip, ZXR_ACM_PIN_DAC, volume);
+	err = z_set_dac_volume(chip, ZXR_DAC, volume);
+	err = err ?: z_set_dac_volume(chip, ZXR_ACM_PIN_DAC, volume);
 	if (err)
@@ -153,3 +153,3 @@ static int zxr_set_volume(struct creative_chip *chip, const u8 volume[2])
 	 */
-	err = zxr_set_dac_volume(chip, ZXR_REAR_DAC, volume);
+	err = z_set_dac_volume(chip, ZXR_REAR_DAC, volume);
 	if (err)
@@ -160,5 +160,5 @@ static int zxr_set_volume(struct creative_chip *chip, const u8 volume[2])
 
-static const DECLARE_TLV_DB_SCALE(zxr_volume_tlv, -9000, 100, 0);
+static const DECLARE_TLV_DB_SCALE(z_volume_tlv, -9000, 100, 0);
 
-static int zxr_volume_info(struct snd_kcontrol *kc,
+static int z_volume_info(struct snd_kcontrol *kc,
 			   struct snd_ctl_elem_info *info)
@@ -172,3 +172,3 @@ static int zxr_volume_info(struct snd_kcontrol *kc,
 
-static int zxr_volume_get(struct snd_kcontrol *kc,
+static int z_volume_get(struct snd_kcontrol *kc,
 			  struct snd_ctl_elem_value *value)
@@ -184,3 +184,3 @@ static int zxr_volume_get(struct snd_kcontrol *kc,
 
-static int zxr_mixer_ready(struct creative_chip *chip)
+static int z_mixer_ready(struct creative_chip *chip)
 {
@@ -193,3 +193,3 @@ static int zxr_mixer_ready(struct creative_chip *chip)
 
-static int zxr_volume_put(struct snd_kcontrol *kc,
+static int z_volume_put(struct snd_kcontrol *kc,
 			  struct snd_ctl_elem_value *value)
@@ -210,3 +210,3 @@ static int zxr_volume_put(struct snd_kcontrol *kc,
 	mutex_lock(&chip->z.mutex);
-	err = zxr_mixer_ready(chip);
+	err = z_mixer_ready(chip);
 	if (err)
@@ -214,6 +214,6 @@ static int zxr_volume_put(struct snd_kcontrol *kc,
 	changed = memcmp(chip->z.volume, volume, sizeof(volume)) != 0;
-	err = zxr_set_volume(chip, volume);
+	err = z_set_volume(chip, volume);
 	if (err) {
 		/* A failed verb may have left only part of the new level set. */
-		zxr_set_volume(chip, chip->z.volume);
+		z_set_volume(chip, chip->z.volume);
 	} else {
@@ -227,3 +227,3 @@ out:
 
-static const struct snd_kcontrol_new zxr_master_volume = {
+static const struct snd_kcontrol_new z_master_volume = {
 	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
@@ -231,6 +231,6 @@ static const struct snd_kcontrol_new zxr_master_volume = {
 	.access = SNDRV_CTL_ELEM_ACCESS_READWRITE | SNDRV_CTL_ELEM_ACCESS_TLV_READ,
-	.info = zxr_volume_info,
-	.get = zxr_volume_get,
-	.put = zxr_volume_put,
-	.tlv.p = zxr_volume_tlv,
+	.info = z_volume_info,
+	.get = z_volume_get,
+	.put = z_volume_put,
+	.tlv.p = z_volume_tlv,
 };
@@ -244,3 +244,3 @@ static const struct snd_kcontrol_new zxr_master_volume = {
  */
-static int zxr_master_switch_get(struct snd_kcontrol *kc,
+static int z_master_switch_get(struct snd_kcontrol *kc,
 				 struct snd_ctl_elem_value *value)
@@ -256,3 +256,3 @@ static int zxr_master_switch_get(struct snd_kcontrol *kc,
 
-static int zxr_master_switch_put(struct snd_kcontrol *kc,
+static int z_master_switch_put(struct snd_kcontrol *kc,
 				 struct snd_ctl_elem_value *value)
@@ -266,3 +266,3 @@ static int zxr_master_switch_put(struct snd_kcontrol *kc,
 	mutex_lock(&chip->z.mutex);
-	err = zxr_mixer_ready(chip);
+	err = z_mixer_ready(chip);
 	if (err)
@@ -272,3 +272,3 @@ static int zxr_master_switch_put(struct snd_kcontrol *kc,
 	chip->z.muted = !on;
-	err = zxr_set_volume(chip, chip->z.volume);
+	err = z_set_volume(chip, chip->z.volume);
 	if (err) {
@@ -278,3 +278,3 @@ static int zxr_master_switch_put(struct snd_kcontrol *kc,
 		chip->z.muted = was_muted;
-		zxr_set_volume(chip, chip->z.volume);
+		z_set_volume(chip, chip->z.volume);
 	} else {
@@ -287,3 +287,3 @@ out:
 
-static const struct snd_kcontrol_new zxr_master_switch = {
+static const struct snd_kcontrol_new z_master_switch = {
 	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
@@ -291,4 +291,4 @@ static const struct snd_kcontrol_new zxr_master_switch = {
 	.info = snd_ctl_boolean_mono_info,
-	.get = zxr_master_switch_get,
-	.put = zxr_master_switch_put,
+	.get = z_master_switch_get,
+	.put = z_master_switch_put,
 };
@@ -301,3 +301,3 @@ static const struct snd_kcontrol_new zxr_master_switch = {
  */
-static int zxr_jack_sample_locked(struct creative_chip *chip, u8 nid,
+static int z_jack_sample_locked(struct creative_chip *chip, u8 nid,
 				  u32 *sense_out, bool *present)
@@ -309,3 +309,3 @@ static int zxr_jack_sample_locked(struct creative_chip *chip, u8 nid,
 	for (i = 0; i < ZXR_JACK_SAMPLES; i++) {
-		err = zxr_read(chip, ZXR_MAIN_CAD, nid,
+		err = z_read(chip, ZXR_MAIN_CAD, nid,
 			       AC_VERB_GET_PIN_SENSE, 0, &sense);
@@ -326,3 +326,3 @@ static int zxr_jack_sample_locked(struct creative_chip *chip, u8 nid,
 /* Cached ACM-jack presence for the read-only mixer control. */
-static int zxr_jack_present_locked(struct creative_chip *chip, bool *present)
+static int z_jack_present_locked(struct creative_chip *chip, bool *present)
 {
@@ -336,3 +336,3 @@ static int zxr_jack_present_locked(struct creative_chip *chip, bool *present)
 	}
-	err = zxr_jack_sample_locked(chip, ZXR_JACK_PIN, NULL, present);
+	err = z_jack_sample_locked(chip, ZXR_JACK_PIN, NULL, present);
 	if (err)
@@ -346,3 +346,3 @@ static int zxr_jack_present_locked(struct creative_chip *chip, bool *present)
 /* The PCM trigger runs in atomic context. Never hold this lock across HDA I/O. */
-static void zxr_route_valid(struct creative_chip *chip, bool valid)
+static void z_route_valid(struct creative_chip *chip, bool valid)
 {
@@ -355,3 +355,3 @@ static void zxr_route_valid(struct creative_chip *chip, bool valid)
 
-static void zxr_output_valid(struct creative_chip *chip, bool valid)
+static void z_output_valid(struct creative_chip *chip, bool valid)
 {
@@ -366,3 +366,3 @@ static void zxr_output_valid(struct creative_chip *chip, bool valid)
 /* Capture close and hw_free serialize with mixer updates on zxr_mutex. */
-static void zxr_capture_xrun(struct creative_chip *chip)
+static void z_capture_xrun(struct creative_chip *chip)
 {
@@ -375,3 +375,3 @@ static void zxr_capture_xrun(struct creative_chip *chip)
 
-static void zxr_capture_unprepare(struct creative_chip *chip)
+static void z_capture_unprepare(struct creative_chip *chip)
 {
@@ -385,3 +385,3 @@ static void zxr_capture_unprepare(struct creative_chip *chip)
 	if (prepared)
-		zxr_capture_xrun(chip);
+		z_capture_xrun(chip);
 }
@@ -394,5 +394,5 @@ int creative_zxr_unbind_playback(struct creative_chip *chip)
 	if (chip->zxr.direct_cleanup)
-		mute = zxr_set_output_pin(chip, zxr_direct_pin(chip), 0);
+		mute = z_set_output_pin(chip, zxr_direct_pin(chip), 0);
 	if (chip->z.playback_nid) {
-		detach = zxr_write(chip, chip->z.playback_nid,
+		detach = z_write(chip, chip->z.playback_nid,
 				   AC_VERB_SET_CHANNEL_STREAMID, 0);
@@ -402,3 +402,3 @@ int creative_zxr_unbind_playback(struct creative_chip *chip)
 	if (chip->zxr.direct_cleanup) {
-		stop = zxr_stop_playback_route(chip);
+		stop = z_stop_playback_route(chip);
 		chip->zxr.direct_cleanup = mute || stop;
@@ -429,5 +429,5 @@ int creative_zxr_bind_playback(struct creative_chip *chip, u16 format,
 		chip->zxr.direct_cleanup = true;
-	err = direct ? zxr_set_output_pin(chip, zxr_direct_pin(chip), 0) : 0;
+	err = direct ? z_set_output_pin(chip, zxr_direct_pin(chip), 0) : 0;
 	if (direct)
-		err = err ?: zxr_wake_node(chip, nid, NULL);
+		err = err ?: z_wake_node(chip, nid, NULL);
 	/* The converter's SDnFMT carries the host channel count. Leave DSP
@@ -438,10 +438,10 @@ int creative_zxr_bind_playback(struct creative_chip *chip, u16 format,
 	 */
-	err = err ?: zxr_write(chip, nid, AC_VERB_SET_STREAM_FORMAT, format);
+	err = err ?: z_write(chip, nid, AC_VERB_SET_STREAM_FORMAT, format);
 	if (direct) {
-		err = err ?: zxr_write(chip, nid, AC_VERB_SET_DIGI_CONVERT_1, 0x15);
-		err = err ?: zxr_write(chip, nid, AC_VERB_SET_DIGI_CONVERT_2, 0x12);
-		err = err ?: zxr_write(chip, nid, AC_VERB_SET_DIGI_CONVERT_3, 0x80);
+		err = err ?: z_write(chip, nid, AC_VERB_SET_DIGI_CONVERT_1, 0x15);
+		err = err ?: z_write(chip, nid, AC_VERB_SET_DIGI_CONVERT_2, 0x12);
+		err = err ?: z_write(chip, nid, AC_VERB_SET_DIGI_CONVERT_3, 0x80);
 		/* Windows clears the CA0132 decode-loop flag for this PCM. */
-		err = err ?: zxr_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET, ZXR_DECODE_LOOP);
-		err = err ?: zxr_stop_playback_route(chip);
+		err = err ?: z_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET, ZXR_DECODE_LOOP);
+		err = err ?: z_stop_playback_route(chip);
 		err = err ?: zxr_direct_clock(chip, rate == 192000);
@@ -451,6 +451,6 @@ int creative_zxr_bind_playback(struct creative_chip *chip, u16 format,
 		chip->z.playback_nid = nid;
-		err = zxr_write(chip, nid, AC_VERB_SET_CHANNEL_STREAMID, tag << 4);
+		err = z_write(chip, nid, AC_VERB_SET_CHANNEL_STREAMID, tag << 4);
 	}
 	if (direct) {
-		err = err ?: zxr_read(chip, ZXR_MAIN_CAD, nid, AC_VERB_GET_CONV, 0, &binding);
+		err = err ?: z_read(chip, ZXR_MAIN_CAD, nid, AC_VERB_GET_CONV, 0, &binding);
 		if (!err && binding != (u32)tag << 4)
@@ -472,3 +472,3 @@ int creative_zxr_bind_playback(struct creative_chip *chip, u16 format,
 
-static int zxr_playback_stream_format_show(struct seq_file *m, void *unused)
+static int z_playback_stream_format_show(struct seq_file *m, void *unused)
 {
@@ -482,3 +482,3 @@ static int zxr_playback_stream_format_show(struct seq_file *m, void *unused)
 	mutex_lock(&chip->z.mutex);
-	err = zxr_mixer_ready(chip);
+	err = z_mixer_ready(chip);
 	if (err)
@@ -495,3 +495,3 @@ static int zxr_playback_stream_format_show(struct seq_file *m, void *unused)
 	}
-	err = zxr_read(chip, ZXR_MAIN_CAD, nid, AC_VERB_GET_STREAM_FORMAT, 0,
+	err = z_read(chip, ZXR_MAIN_CAD, nid, AC_VERB_GET_STREAM_FORMAT, 0,
 		       &response);
@@ -507,3 +507,3 @@ unlock:
 }
-DEFINE_SHOW_ATTRIBUTE(zxr_playback_stream_format);
+DEFINE_SHOW_ATTRIBUTE(z_playback_stream_format);
 
@@ -523,3 +523,3 @@ DEFINE_SHOW_ATTRIBUTE(zxr_playback_stream_format);
  */
-static bool zxr_dbg_read_verb(u32 v)
+static bool z_dbg_read_verb(u32 v)
 {
@@ -537,3 +537,3 @@ static bool zxr_dbg_read_verb(u32 v)
 
-static ssize_t zxr_dbg_cmd_write(struct file *f, const char __user *ubuf,
+static ssize_t z_dbg_cmd_write(struct file *f, const char __user *ubuf,
 				 size_t len, loff_t *ppos)
@@ -560,3 +560,3 @@ static ssize_t zxr_dbg_cmd_write(struct file *f, const char __user *ubuf,
 		if ((cad != ZXR_MAIN_CAD && cad != ZXR_DBPRO_CAD) ||
-		    !zxr_dbg_read_verb(v))
+		    !z_dbg_read_verb(v))
 			return -EINVAL;
@@ -569,3 +569,3 @@ static ssize_t zxr_dbg_cmd_write(struct file *f, const char __user *ubuf,
 		v = creative_verb(cad, nid, vid, payload);
-		if (!zxr_dbg_read_verb(v))
+		if (!z_dbg_read_verb(v))
 			return -EINVAL;
@@ -617,3 +617,3 @@ static ssize_t zxr_dbg_cmd_write(struct file *f, const char __user *ubuf,
 
-static ssize_t zxr_dbg_cmd_read(struct file *f, char __user *ubuf,
+static ssize_t z_dbg_cmd_read(struct file *f, char __user *ubuf,
 				size_t len, loff_t *ppos)
@@ -628,6 +628,6 @@ static ssize_t zxr_dbg_cmd_read(struct file *f, char __user *ubuf,
 
-static const struct file_operations zxr_dbg_cmd_fops = {
+static const struct file_operations z_dbg_cmd_fops = {
 	.owner = THIS_MODULE,
-	.write = zxr_dbg_cmd_write,
-	.read  = zxr_dbg_cmd_read,
+	.write = z_dbg_cmd_write,
+	.read  = z_dbg_cmd_read,
 };
@@ -636,3 +636,3 @@ static const struct file_operations zxr_dbg_cmd_fops = {
  * answer (a sleeping/absent DBpro: skip that codec's remaining nodes). */
-static bool zxr_dbg_node(struct seq_file *m, struct creative_chip *chip,
+static bool z_dbg_node(struct seq_file *m, struct creative_chip *chip,
 			 unsigned int cad, u8 nid, const char *label)
@@ -642,3 +642,3 @@ static bool zxr_dbg_node(struct seq_file *m, struct creative_chip *chip,
 
-	ep = zxr_read(chip, cad, nid, AC_VERB_GET_POWER_STATE, 0, &power);
+	ep = z_read(chip, cad, nid, AC_VERB_GET_POWER_STATE, 0, &power);
 	if (ep) {
@@ -648,8 +648,8 @@ static bool zxr_dbg_node(struct seq_file *m, struct creative_chip *chip,
 	}
-	ec = zxr_read(chip, cad, nid, AC_VERB_GET_PIN_WIDGET_CONTROL, 0, &ctl);
-	ef = zxr_read(chip, cad, nid, AC_VERB_GET_STREAM_FORMAT, 0, &fmt);
-	ev = zxr_read(chip, cad, nid, AC_VERB_GET_CONV, 0, &conv);
-	es = zxr_read(chip, cad, nid, AC_VERB_GET_PIN_SENSE, 0, &sense);
+	ec = z_read(chip, cad, nid, AC_VERB_GET_PIN_WIDGET_CONTROL, 0, &ctl);
+	ef = z_read(chip, cad, nid, AC_VERB_GET_STREAM_FORMAT, 0, &fmt);
+	ev = z_read(chip, cad, nid, AC_VERB_GET_CONV, 0, &conv);
+	es = z_read(chip, cad, nid, AC_VERB_GET_PIN_SENSE, 0, &sense);
 	seq_printf(m, "  cad%u nid 0x%02x %-14s pwr 0x%02x%s ctl 0x%08x%s fmt 0x%04x%s conv 0x%08x%s sense 0x%08x%s\n",
-		   cad, nid, label, power & 0xf, zxr_power_is_d0(power) ? " D0" : "",
+		   cad, nid, label, power & 0xf, z_power_is_d0(power) ? " D0" : "",
 		   ctl, ec ? "?" : "", fmt, ef ? "?" : "", conv, ev ? "?" : "",
@@ -659,3 +659,3 @@ static bool zxr_dbg_node(struct seq_file *m, struct creative_chip *chip,
 
-static void zxr_dbg_sd(struct seq_file *m, struct creative_chip *chip,
+static void z_dbg_sd(struct seq_file *m, struct creative_chip *chip,
 		       unsigned int base, const char *label)
@@ -680,3 +680,3 @@ static void zxr_dbg_sd(struct seq_file *m, struct creative_chip *chip,
  */
-static int zxr_dbg_state_show(struct seq_file *m, void *unused)
+static int z_dbg_state_show(struct seq_file *m, void *unused)
 {
@@ -743,12 +743,12 @@ static int zxr_dbg_state_show(struct seq_file *m, void *unused)
 	seq_puts(m, "streams (SD registers):\n");
-	zxr_dbg_sd(m, chip, chip->playback_stream_base, "playback");
-	zxr_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE, "mic capture");
-	zxr_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE + 0x20 * CREATIVE_WUH_STREAM_IDX,
+	z_dbg_sd(m, chip, chip->playback_stream_base, "playback");
+	z_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE, "mic capture");
+	z_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE + 0x20 * CREATIVE_WUH_STREAM_IDX,
 		   "What U Hear");
-	zxr_dbg_sd(m, chip, CREATIVE_OPT_STREAM_BASE, "optical out");
+	z_dbg_sd(m, chip, CREATIVE_OPT_STREAM_BASE, "optical out");
 	if (CREATIVE_CAP_STREAM_BASE + 0x20 < chip->playback_stream_base)
-		zxr_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE + 0x20,
+		z_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE + 0x20,
 			   "optical in");
 	if (CREATIVE_CAP_STREAM_BASE + 0x60 < chip->playback_stream_base)
-		zxr_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE + 0x60, "line in");
+		z_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE + 0x60, "line in");
 
@@ -762,3 +762,3 @@ static int zxr_dbg_state_show(struct seq_file *m, void *unused)
 	for (i = 0; i < ARRAY_SIZE(main_pins); i++)
-		if (!zxr_dbg_node(m, chip, ZXR_MAIN_CAD, main_pins[i].nid,
+		if (!z_dbg_node(m, chip, ZXR_MAIN_CAD, main_pins[i].nid,
 				  main_pins[i].name))
@@ -766,3 +766,3 @@ static int zxr_dbg_state_show(struct seq_file *m, void *unused)
 	for (i = 0; i < ARRAY_SIZE(main_adcs); i++)
-		if (!zxr_dbg_node(m, chip, ZXR_MAIN_CAD, main_adcs[i].nid,
+		if (!z_dbg_node(m, chip, ZXR_MAIN_CAD, main_adcs[i].nid,
 				  main_adcs[i].name))
@@ -774,3 +774,3 @@ static int zxr_dbg_state_show(struct seq_file *m, void *unused)
 		for (i = 0; i < ARRAY_SIZE(dbpro_pins) && dbpro_ok; i++)
-			dbpro_ok = zxr_dbg_node(m, chip, ZXR_DBPRO_CAD,
+			dbpro_ok = z_dbg_node(m, chip, ZXR_DBPRO_CAD,
 						dbpro_pins[i].nid,
@@ -778,3 +778,3 @@ static int zxr_dbg_state_show(struct seq_file *m, void *unused)
 	for (i = 0; i < ARRAY_SIZE(dbpro_adcs) && dbpro_ok; i++)
-		dbpro_ok = zxr_dbg_node(m, chip, ZXR_DBPRO_CAD,
+		dbpro_ok = z_dbg_node(m, chip, ZXR_DBPRO_CAD,
 					dbpro_adcs[i].nid,
@@ -787,3 +787,3 @@ out:
 }
-DEFINE_SHOW_ATTRIBUTE(zxr_dbg_state);
+DEFINE_SHOW_ATTRIBUTE(z_dbg_state);
 
@@ -794,3 +794,3 @@ DEFINE_SHOW_ATTRIBUTE(zxr_dbg_state);
  */
-static int zxr_dbg_jack_show(struct seq_file *m, void *unused)
+static int z_dbg_jack_show(struct seq_file *m, void *unused)
 {
@@ -824,3 +824,3 @@ static int zxr_dbg_jack_show(struct seq_file *m, void *unused)
 
-		err = zxr_jack_sample_locked(chip, pins[i].nid, &sense,
+		err = z_jack_sample_locked(chip, pins[i].nid, &sense,
 					     &present);
@@ -844,5 +844,5 @@ out:
 }
-DEFINE_SHOW_ATTRIBUTE(zxr_dbg_jack);
+DEFINE_SHOW_ATTRIBUTE(z_dbg_jack);
 
-static void zxr_debugfs_init(struct creative_chip *chip)
+static void z_debugfs_init(struct creative_chip *chip)
 {
@@ -852,9 +852,9 @@ static void zxr_debugfs_init(struct creative_chip *chip)
 	debugfs_create_file("playback_stream_format", 0400, chip->dbg_dir, chip,
-			    &zxr_playback_stream_format_fops);
+			    &z_playback_stream_format_fops);
 	debugfs_create_file("cmd", 0600, chip->dbg_dir, chip,
-			    &zxr_dbg_cmd_fops);
+			    &z_dbg_cmd_fops);
 	debugfs_create_file("state", 0400, chip->dbg_dir, chip,
-			    &zxr_dbg_state_fops);
+			    &z_dbg_state_fops);
 	debugfs_create_file("jack", 0400, chip->dbg_dir, chip,
-			    &zxr_dbg_jack_fops);
+			    &z_dbg_jack_fops);
 }
@@ -873,3 +873,3 @@ static bool zxr_direct_available(const struct creative_chip *chip)
 
-static int zxr_apply_output(struct creative_chip *chip, enum zxr_output output)
+static int z_apply_output(struct creative_chip *chip, enum z_output output)
 {
@@ -877,6 +877,6 @@ static int zxr_apply_output(struct creative_chip *chip, enum zxr_output output)
 
-	err = zxr_mute_pins(chip);
-	err = err ?: zxr_scp(chip, 0x96, 0x3a, 0x3f800000);
+	err = z_mute_pins(chip);
+	err = err ?: z_scp(chip, 0x96, 0x3a, 0x3f800000);
 	if (output == ZXR_DIRECT) {
-		err = err ?: zxr_outfx_bypass(chip);
+		err = err ?: z_outfx_bypass(chip);
 		if (!err) {
@@ -884,5 +884,5 @@ static int zxr_apply_output(struct creative_chip *chip, enum zxr_output output)
 			chip->z.processed_route_ready = false;
-			err = zxr_stop_playback_route(chip);
+			err = z_stop_playback_route(chip);
 		}
-		err = err ?: zxr_set_dsp_playback_ref(chip, false);
+		err = err ?: z_set_dsp_playback_ref(chip, false);
 		/*
@@ -901,11 +901,11 @@ static int zxr_apply_output(struct creative_chip *chip, enum zxr_output output)
 	if (!chip->z.processed_route_ready)
-		err = err ?: zxr_restore_processed_route(chip);
+		err = err ?: z_restore_processed_route(chip);
 	/* Headphones: 0 plain, 1.0 when SBX drives the virtualizer. */
 	if (output == ZXR_HEADPHONES)
-		err = err ?: zxr_headphone_config(chip);
-	err = err ?: zxr_outfx_send_xbass(chip);
-	return err ?: zxr_setup_output(chip, output == ZXR_SPEAKERS);
+		err = err ?: z_headphone_config(chip);
+	err = err ?: z_outfx_send_xbass(chip);
+	return err ?: z_setup_output(chip, output == ZXR_SPEAKERS);
 }
 
-static int zxr_output_info(struct snd_kcontrol *kc,
+static int z_output_info(struct snd_kcontrol *kc,
 			   struct snd_ctl_elem_info *info)
@@ -924,3 +924,3 @@ static int zxr_output_info(struct snd_kcontrol *kc,
 
-static int zxr_output_get(struct snd_kcontrol *kc,
+static int z_output_get(struct snd_kcontrol *kc,
 			  struct snd_ctl_elem_value *value)
@@ -935,3 +935,3 @@ static int zxr_output_get(struct snd_kcontrol *kc,
 
-static int zxr_output_put(struct snd_kcontrol *kc,
+static int z_output_put(struct snd_kcontrol *kc,
 			  struct snd_ctl_elem_value *value)
@@ -941,3 +941,3 @@ static int zxr_output_put(struct snd_kcontrol *kc,
 	struct snd_pcm_runtime *runtime;
-	enum zxr_output previous;
+	enum z_output previous;
 	bool previous_direct_hp;
@@ -955,3 +955,3 @@ retry:
 	change_dac = (previous == ZXR_DIRECT) != (output == ZXR_DIRECT);
-	err = zxr_mixer_ready(chip);
+	err = z_mixer_ready(chip);
 	if (err || (chip->z.output_valid && output == previous))
@@ -998,3 +998,3 @@ retry:
 	if (change_dac || !chip->z.output_valid) {
-		zxr_output_valid(chip, false);
+		z_output_valid(chip, false);
 		err = creative_zxr_stop_playback(chip, change_dac);
@@ -1005,3 +1005,3 @@ retry:
 		if (err) {
-			zxr_mute_pins(chip);
+			z_mute_pins(chip);
 			goto out;
@@ -1018,4 +1018,4 @@ retry:
 	/* Both processed outputs use the same DAC and DMA stream. */
-	zxr_outfx_xbass_swap(chip, previous, output);
-	err = zxr_apply_output(chip, output);
+	z_outfx_xbass_swap(chip, previous, output);
+	err = z_apply_output(chip, output);
 	if (err) {
@@ -1029,3 +1029,3 @@ retry:
 		chip->zxr.direct_hp = previous_direct_hp;
-		recovery = zxr_apply_output(chip, previous);
+		recovery = z_apply_output(chip, previous);
 		if (recovery) {
@@ -1033,6 +1033,6 @@ retry:
 
-			zxr_output_valid(chip, false);
-			zxr_monitor_apply(chip, false);
+			z_output_valid(chip, false);
+			z_monitor_apply(chip, false);
 			stop_err = creative_zxr_stop_playback(chip, false);
-			mute_err = zxr_mute_pins(chip);
+			mute_err = z_mute_pins(chip);
 			dev_warn_ratelimited(chip->dev,
@@ -1041,3 +1041,3 @@ retry:
 		} else {
-			zxr_output_valid(chip, true);
+			z_output_valid(chip, true);
 		}
@@ -1048,4 +1048,4 @@ retry:
 	 * a DSP output enables them again if the switch is still on. */
-	zxr_monitor_sync(chip);
-	zxr_output_valid(chip, true);
+	z_monitor_sync(chip);
+	z_output_valid(chip, true);
 	err = 1;
@@ -1056,8 +1056,8 @@ out:
 
-static const struct snd_kcontrol_new zxr_output = {
+static const struct snd_kcontrol_new z_output = {
 	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
 	.name = "Output Select",
-	.info = zxr_output_info,
-	.get = zxr_output_get,
-	.put = zxr_output_put,
+	.info = z_output_info,
+	.get = z_output_get,
+	.put = z_output_put,
 };
@@ -1070,3 +1070,3 @@ static const struct snd_kcontrol_new zxr_output = {
  */
-static int zxr_jack_get(struct snd_kcontrol *kc,
+static int z_jack_get(struct snd_kcontrol *kc,
 			struct snd_ctl_elem_value *value)
@@ -1082,5 +1082,5 @@ static int zxr_jack_get(struct snd_kcontrol *kc,
 	}
-	err = zxr_mixer_ready(chip);
+	err = z_mixer_ready(chip);
 	if (!err) {
-		err = zxr_jack_present_locked(chip, &present);
+		err = z_jack_present_locked(chip, &present);
 		if (err) {
@@ -1111,3 +1111,3 @@ static const struct snd_kcontrol_new zxr_headphone_jack = {
 	.info = snd_ctl_boolean_mono_info,
-	.get = zxr_jack_get,
+	.get = z_jack_get,
 };
@@ -1122,3 +1122,3 @@ static const struct snd_kcontrol_new zxr_headphone_jack = {
  */
-static int zxr_monitor_get(struct snd_kcontrol *kc,
+static int z_monitor_get(struct snd_kcontrol *kc,
 			   struct snd_ctl_elem_value *value)
@@ -1133,3 +1133,3 @@ static int zxr_monitor_get(struct snd_kcontrol *kc,
 
-static int zxr_monitor_put(struct snd_kcontrol *kc,
+static int z_monitor_put(struct snd_kcontrol *kc,
 			   struct snd_ctl_elem_value *value)
@@ -1141,3 +1141,3 @@ static int zxr_monitor_put(struct snd_kcontrol *kc,
 	mutex_lock(&chip->z.mutex);
-	err = zxr_mixer_ready(chip);
+	err = z_mixer_ready(chip);
 	if (err)
@@ -1155,3 +1155,3 @@ static int zxr_monitor_put(struct snd_kcontrol *kc,
 	}
-	err = zxr_monitor_apply(chip, on);
+	err = z_monitor_apply(chip, on);
 	if (!err) {
@@ -1168,3 +1168,3 @@ out:
 
-static const struct snd_kcontrol_new zxr_monitor_control = {
+static const struct snd_kcontrol_new z_monitor_control = {
 	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
@@ -1172,4 +1172,4 @@ static const struct snd_kcontrol_new zxr_monitor_control = {
 	.info = snd_ctl_boolean_mono_info,
-	.get = zxr_monitor_get,
-	.put = zxr_monitor_put,
+	.get = z_monitor_get,
+	.put = z_monitor_put,
 };
@@ -1185,3 +1185,3 @@ static const struct snd_kcontrol_new zxr_monitor_control = {
  */
-static int zxr_monitor_level_info(struct snd_kcontrol *kc,
+static int z_monitor_level_info(struct snd_kcontrol *kc,
 				  struct snd_ctl_elem_info *ui)
@@ -1196,3 +1196,3 @@ static int zxr_monitor_level_info(struct snd_kcontrol *kc,
 
-static int zxr_monitor_level_get(struct snd_kcontrol *kc,
+static int z_monitor_level_get(struct snd_kcontrol *kc,
 				 struct snd_ctl_elem_value *value)
@@ -1207,3 +1207,3 @@ static int zxr_monitor_level_get(struct snd_kcontrol *kc,
 
-static int zxr_monitor_level_put(struct snd_kcontrol *kc,
+static int z_monitor_level_put(struct snd_kcontrol *kc,
 				 struct snd_ctl_elem_value *value)
@@ -1218,3 +1218,3 @@ static int zxr_monitor_level_put(struct snd_kcontrol *kc,
 	mutex_lock(&chip->z.mutex);
-	err = zxr_mixer_ready(chip);
+	err = z_mixer_ready(chip);
 	if (err)
@@ -1228,3 +1228,3 @@ static int zxr_monitor_level_put(struct snd_kcontrol *kc,
 	if (chip->z.monitor) {
-		err = zxr_monitor_apply(chip, true);
+		err = z_monitor_apply(chip, true);
 		if (err) {
@@ -1234,3 +1234,3 @@ static int zxr_monitor_level_put(struct snd_kcontrol *kc,
 			 */
-			zxr_monitor_sync(chip);
+			z_monitor_sync(chip);
 			goto out;
@@ -1244,11 +1244,11 @@ out:
 
-static const struct snd_kcontrol_new zxr_monitor_level_control = {
+static const struct snd_kcontrol_new z_monitor_level_control = {
 	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
 	.name = "Mic Monitor Playback Volume",
-	.info = zxr_monitor_level_info,
-	.get = zxr_monitor_level_get,
-	.put = zxr_monitor_level_put,
+	.info = z_monitor_level_info,
+	.get = z_monitor_level_get,
+	.put = z_monitor_level_put,
 };
 
-static int zxr_mic_boost_info(struct snd_kcontrol *kc,
+static int z_mic_boost_info(struct snd_kcontrol *kc,
 			      struct snd_ctl_elem_info *info)
@@ -1262,3 +1262,3 @@ static int zxr_mic_boost_info(struct snd_kcontrol *kc,
 
-static int zxr_mic_boost_get(struct snd_kcontrol *kc,
+static int z_mic_boost_get(struct snd_kcontrol *kc,
 			     struct snd_ctl_elem_value *value)
@@ -1275,3 +1275,3 @@ static int zxr_mic_boost_get(struct snd_kcontrol *kc,
 
-static int zxr_mic_boost_put(struct snd_kcontrol *kc,
+static int z_mic_boost_put(struct snd_kcontrol *kc,
 			     struct snd_ctl_elem_value *value)
@@ -1286,3 +1286,3 @@ static int zxr_mic_boost_put(struct snd_kcontrol *kc,
 	mutex_lock(&chip->z.mutex);
-	err = zxr_mixer_ready(chip);
+	err = z_mixer_ready(chip);
 	if (err)
@@ -1296,7 +1296,7 @@ static int zxr_mic_boost_put(struct snd_kcontrol *kc,
 		goto out;
-	err = zxr_set_mic_boost(chip, boost);
+	err = z_set_mic_boost(chip, boost);
 	if (err) {
-		chip->z.boost_dirty = !!zxr_set_mic_boost(chip, chip->z.mic_boost);
+		chip->z.boost_dirty = !!z_set_mic_boost(chip, chip->z.mic_boost);
 		if (chip->z.boost_dirty)
-			zxr_capture_unprepare(chip);
+			z_capture_unprepare(chip);
 		goto out;
@@ -1311,3 +1311,3 @@ out:
 
-static int zxr_capture_volume_info(struct snd_kcontrol *kc,
+static int z_capture_volume_info(struct snd_kcontrol *kc,
 				   struct snd_ctl_elem_info *info)
@@ -1321,3 +1321,3 @@ static int zxr_capture_volume_info(struct snd_kcontrol *kc,
 
-static int zxr_capture_volume_get(struct snd_kcontrol *kc,
+static int z_capture_volume_get(struct snd_kcontrol *kc,
 				  struct snd_ctl_elem_value *value)
@@ -1336,6 +1336,6 @@ static int zxr_capture_volume_get(struct snd_kcontrol *kc,
 /* Call with zxr_mutex held and try to restore settings after a failed write. */
-static int zxr_capture_update(struct creative_chip *chip, const u8 volume[2],
+static int z_capture_update(struct creative_chip *chip, const u8 volume[2],
 			       bool enabled)
 {
-	int err = zxr_mixer_ready(chip);
+	int err = z_mixer_ready(chip);
 
@@ -1350,8 +1350,8 @@ static int zxr_capture_update(struct creative_chip *chip, const u8 volume[2],
 	if (!chip->z.mic_needs_setup) {
-		err = zxr_set_capture(chip, volume, enabled);
+		err = z_set_capture(chip, volume, enabled);
 		if (err) {
-			chip->z.capture_dirty = !!zxr_set_capture(chip,
+			chip->z.capture_dirty = !!z_set_capture(chip,
 				chip->z.capture_volume, chip->z.capture_enabled);
 			if (chip->z.capture_dirty)
-				zxr_capture_unprepare(chip);
+				z_capture_unprepare(chip);
 			return err;
@@ -1366,3 +1366,3 @@ static int zxr_capture_update(struct creative_chip *chip, const u8 volume[2],
 
-static int zxr_capture_volume_put(struct snd_kcontrol *kc,
+static int z_capture_volume_put(struct snd_kcontrol *kc,
 				  struct snd_ctl_elem_value *value)
@@ -1382,3 +1382,3 @@ static int zxr_capture_volume_put(struct snd_kcontrol *kc,
 	mutex_lock(&chip->z.mutex);
-	err = zxr_capture_update(chip, volume, chip->z.capture_enabled);
+	err = z_capture_update(chip, volume, chip->z.capture_enabled);
 	mutex_unlock(&chip->z.mutex);
@@ -1387,3 +1387,3 @@ static int zxr_capture_volume_put(struct snd_kcontrol *kc,
 
-static int zxr_capture_switch_get(struct snd_kcontrol *kc,
+static int z_capture_switch_get(struct snd_kcontrol *kc,
 				  struct snd_ctl_elem_value *value)
@@ -1400,3 +1400,3 @@ static int zxr_capture_switch_get(struct snd_kcontrol *kc,
 
-static int zxr_capture_switch_put(struct snd_kcontrol *kc,
+static int z_capture_switch_put(struct snd_kcontrol *kc,
 				  struct snd_ctl_elem_value *value)
@@ -1411,3 +1411,3 @@ static int zxr_capture_switch_put(struct snd_kcontrol *kc,
 	mutex_lock(&chip->z.mutex);
-	err = zxr_capture_update(chip, chip->z.capture_volume, enabled);
+	err = z_capture_update(chip, chip->z.capture_volume, enabled);
 	mutex_unlock(&chip->z.mutex);
@@ -1416,5 +1416,5 @@ static int zxr_capture_switch_put(struct snd_kcontrol *kc,
 
-static const DECLARE_TLV_DB_SCALE(zxr_capture_tlv, -9000, 100, 0);
+static const DECLARE_TLV_DB_SCALE(z_capture_tlv, -9000, 100, 0);
 
-static const struct snd_kcontrol_new zxr_capture_controls[] = {
+static const struct snd_kcontrol_new z_capture_controls[] = {
 	{
@@ -1424,5 +1424,5 @@ static const struct snd_kcontrol_new zxr_capture_controls[] = {
 			  SNDRV_CTL_ELEM_ACCESS_TLV_READ,
-		.info = zxr_mic_boost_info,
-		.get = zxr_mic_boost_get,
-		.put = zxr_mic_boost_put,
+		.info = z_mic_boost_info,
+		.get = z_mic_boost_get,
+		.put = z_mic_boost_put,
 		.tlv.p = mic_boost_tlv,
@@ -1433,6 +1433,6 @@ static const struct snd_kcontrol_new zxr_capture_controls[] = {
 			  SNDRV_CTL_ELEM_ACCESS_TLV_READ,
-		.info = zxr_capture_volume_info,
-		.get = zxr_capture_volume_get,
-		.put = zxr_capture_volume_put,
-		.tlv.p = zxr_capture_tlv,
+		.info = z_capture_volume_info,
+		.get = z_capture_volume_get,
+		.put = z_capture_volume_put,
+		.tlv.p = z_capture_tlv,
 	}, {
@@ -1441,4 +1441,4 @@ static const struct snd_kcontrol_new zxr_capture_controls[] = {
 		.info = snd_ctl_boolean_mono_info,
-		.get = zxr_capture_switch_get,
-		.put = zxr_capture_switch_put,
+		.get = z_capture_switch_get,
+		.put = z_capture_switch_put,
 	}, {
diff --git a/cards/z/z_fx.c b/cards/z/z_fx.c
index a399769..5cd3e66 100644
--- a/cards/z/z_fx.c
+++ b/cards/z/z_fx.c
@@ -94,9 +94,9 @@ static const char *z_fx_tag(const struct creative_chip *chip)
 
-static int zxr_voice_switch(struct creative_chip *chip, u8 request, bool on)
+static int z_voice_switch(struct creative_chip *chip, u8 request, bool on)
 {
-	return zxr_effect_scp(chip, ZXR_CV_MODULE, request, on ? 0x3f800000 : 0);
+	return z_effect_scp(chip, ZXR_CV_MODULE, request, on ? 0x3f800000 : 0);
 }
 
-static bool zxr_voice_changed(const s16 *old, const s16 *next,
-			      enum zxr_infx_control id)
+static bool z_voice_changed(const s16 *old, const s16 *next,
+			      enum z_infx_control id)
 {
@@ -105,11 +105,11 @@ static bool zxr_voice_changed(const s16 *old, const s16 *next,
 
-static bool zxr_voice_param_changed(const s16 *old, const s16 *next,
-				    enum zxr_infx_control sw,
-				    enum zxr_infx_control param)
+static bool z_voice_param_changed(const s16 *old, const s16 *next,
+				    enum z_infx_control sw,
+				    enum z_infx_control param)
 {
-	return next[sw] && (zxr_voice_changed(old, next, sw) ||
-			    zxr_voice_changed(old, next, param));
+	return next[sw] && (z_voice_changed(old, next, sw) ||
+			    z_voice_changed(old, next, param));
 }
 
-static int zxr_voice_morph(struct creative_chip *chip, const s16 *next,
+static int z_voice_morph(struct creative_chip *chip, const s16 *next,
 			   const s16 *old)
@@ -120,6 +120,6 @@ static int zxr_voice_morph(struct creative_chip *chip, const s16 *next,
 
-	if (!zxr_voice_param_changed(old, next, ZXR_INFX_MORPH,
+	if (!z_voice_param_changed(old, next, ZXR_INFX_MORPH,
 				     ZXR_INFX_MORPH_PRESET)) {
-		if (zxr_voice_changed(old, next, ZXR_INFX_MORPH))
-			return zxr_voice_switch(chip, ZXR_CV_MORPH, false);
+		if (z_voice_changed(old, next, ZXR_INFX_MORPH))
+			return z_voice_switch(chip, ZXR_CV_MORPH, false);
 		return 0;
@@ -131,8 +131,8 @@ static int zxr_voice_morph(struct creative_chip *chip, const s16 *next,
 	if (old && old[ZXR_INFX_MORPH])
-		err = zxr_voice_switch(chip, ZXR_CV_MORPH, false);
+		err = z_voice_switch(chip, ZXR_CV_MORPH, false);
 	/* The hardware switch is independent of the selected voice. */
 	for (i = 1; !err && i < ARRAY_SIZE(presets[preset].vals); i++)
-		err = zxr_effect_scp(chip, ZXR_CV_MODULE, ZXR_CV_MORPH + i,
+		err = z_effect_scp(chip, ZXR_CV_MODULE, ZXR_CV_MORPH + i,
 				    presets[preset].vals[i]);
-	return err ?: zxr_voice_switch(chip, ZXR_CV_MORPH, true);
+	return err ?: z_voice_switch(chip, ZXR_CV_MORPH, true);
 }
@@ -151,6 +151,6 @@ static int zxr_voice_morph(struct creative_chip *chip, const s16 *next,
  */
-static int zxr_miceq_apply(struct creative_chip *chip, const s16 *next,
+static int z_miceq_apply(struct creative_chip *chip, const s16 *next,
 			   const s16 *old)
 {
-	bool enable = zxr_voice_changed(old, next, ZXR_INFX_MICEQ);
+	bool enable = z_voice_changed(old, next, ZXR_INFX_MICEQ);
 	unsigned int i;
@@ -159,10 +159,10 @@ static int zxr_miceq_apply(struct creative_chip *chip, const s16 *next,
 	if (!next[ZXR_INFX_MICEQ])
-		return enable ? zxr_voice_switch(chip, ZXR_CV_MICEQ, false) : 0;
+		return enable ? z_voice_switch(chip, ZXR_CV_MICEQ, false) : 0;
 
 	for (i = 0; i < ZXR_MICEQ_BANDS; i++) {
-		enum zxr_infx_control id = ZXR_INFX_MICEQ_BAND0 + i;
+		enum z_infx_control id = ZXR_INFX_MICEQ_BAND0 + i;
 
-		if (!enable && !zxr_voice_changed(old, next, id))
+		if (!enable && !z_voice_changed(old, next, id))
 			continue;
-		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE,
+		err = err ?: z_effect_scp(chip, ZXR_CV_MODULE,
 					    ZXR_CV_MICEQ_BAND0 + i,
@@ -171,3 +171,3 @@ static int zxr_miceq_apply(struct creative_chip *chip, const s16 *next,
 	if (!err && enable)
-		err = zxr_voice_switch(chip, ZXR_CV_MICEQ, true);
+		err = z_voice_switch(chip, ZXR_CV_MICEQ, true);
 	return err;
@@ -175,3 +175,3 @@ static int zxr_miceq_apply(struct creative_chip *chip, const s16 *next,
 
-static int zxr_program_voice(struct creative_chip *chip, const s16 *next,
+static int z_program_voice(struct creative_chip *chip, const s16 *next,
 			     const s16 *old)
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
+		err = z_effect_scp(chip, ZXR_CV_MODULE, 0x0b, creative_int_f32(400));
+		err = err ?: z_effect_scp(chip, ZXR_CV_MODULE, 0x0c, creative_int_f32(1400));
+		err = err ?: z_effect_scp(chip, ZXR_CV_MODULE, 0x0d, creative_int_f32(2000));
+		err = err ?: z_effect_scp(chip, ZXR_CV_MODULE, 0x0e, 0x3f800000);
+		err = err ?: z_effect_scp(chip, ZXR_CV_MODULE, 0x0f, 0x3f800000);
+		err = err ?: z_effect_scp(chip, ZXR_CV_MODULE, 0x10, 0x3f800000);
+		err = err ?: z_effect_scp(chip, ZXR_CV_MODULE, 0x11, 0);
+		err = err ?: z_effect_scp(chip, ZXR_CV_MODULE, 0x12, 0);
 		if (err)
@@ -198,28 +198,28 @@ static int zxr_program_voice(struct creative_chip *chip, const s16 *next,
 
-	err = zxr_voice_morph(chip, next, old);
-	if (zxr_voice_param_changed(old, next, ZXR_INFX_NR, ZXR_INFX_NR_LEVEL))
-		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, ZXR_CV_NR_LEVEL,
+	err = z_voice_morph(chip, next, old);
+	if (z_voice_param_changed(old, next, ZXR_INFX_NR, ZXR_INFX_NR_LEVEL))
+		err = err ?: z_effect_scp(chip, ZXR_CV_MODULE, ZXR_CV_NR_LEVEL,
 					   z_fx_f32(next[ZXR_INFX_NR_LEVEL], 100));
-	if (zxr_voice_changed(old, next, ZXR_INFX_NR)) {
-		err = err ?: zxr_voice_switch(chip, ZXR_CV_NR, next[ZXR_INFX_NR]);
-		err = err ?: zxr_effect_scp(chip, 0x47, 0x00,
+	if (z_voice_changed(old, next, ZXR_INFX_NR)) {
+		err = err ?: z_voice_switch(chip, ZXR_CV_NR, next[ZXR_INFX_NR]);
+		err = err ?: z_effect_scp(chip, 0x47, 0x00,
 					   next[ZXR_INFX_NR] ? 0x3f800000 : 0);
 	}
-	if (zxr_voice_changed(old, next, ZXR_INFX_AEC))
-		err = err ?: zxr_voice_switch(chip, ZXR_CV_AEC, next[ZXR_INFX_AEC]);
-	if (zxr_voice_param_changed(old, next, ZXR_INFX_SVM, ZXR_INFX_SVM_LEVEL))
-		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, ZXR_CV_SVM_LEVEL,
+	if (z_voice_changed(old, next, ZXR_INFX_AEC))
+		err = err ?: z_voice_switch(chip, ZXR_CV_AEC, next[ZXR_INFX_AEC]);
+	if (z_voice_param_changed(old, next, ZXR_INFX_SVM, ZXR_INFX_SVM_LEVEL))
+		err = err ?: z_effect_scp(chip, ZXR_CV_MODULE, ZXR_CV_SVM_LEVEL,
 					   z_fx_f32(next[ZXR_INFX_SVM_LEVEL], 100));
-	if (zxr_voice_changed(old, next, ZXR_INFX_SVM))
-		err = err ?: zxr_voice_switch(chip, ZXR_CV_SVM, next[ZXR_INFX_SVM]);
-	if (next[ZXR_INFX_FOCUS] && zxr_voice_changed(old, next, ZXR_INFX_FOCUS))
-		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, ZXR_CV_FOCUS_SETUP,
+	if (z_voice_changed(old, next, ZXR_INFX_SVM))
+		err = err ?: z_voice_switch(chip, ZXR_CV_SVM, next[ZXR_INFX_SVM]);
+	if (next[ZXR_INFX_FOCUS] && z_voice_changed(old, next, ZXR_INFX_FOCUS))
+		err = err ?: z_effect_scp(chip, ZXR_CV_MODULE, ZXR_CV_FOCUS_SETUP,
 					   0x3d4ccccd); /* Windows' 0.05 */
-	if (zxr_voice_param_changed(old, next, ZXR_INFX_FOCUS, ZXR_INFX_FOCUS_WIDTH))
-		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, ZXR_CV_FOCUS_WIDTH,
+	if (z_voice_param_changed(old, next, ZXR_INFX_FOCUS, ZXR_INFX_FOCUS_WIDTH))
+		err = err ?: z_effect_scp(chip, ZXR_CV_MODULE, ZXR_CV_FOCUS_WIDTH,
 					   creative_int_f32(next[ZXR_INFX_FOCUS_WIDTH]));
-	if (zxr_voice_changed(old, next, ZXR_INFX_FOCUS))
-		err = err ?: zxr_voice_switch(chip, ZXR_CV_FOCUS, next[ZXR_INFX_FOCUS]);
+	if (z_voice_changed(old, next, ZXR_INFX_FOCUS))
+		err = err ?: z_voice_switch(chip, ZXR_CV_FOCUS, next[ZXR_INFX_FOCUS]);
 	if (z_fx_profile(chip)->mic_eq)
-		err = err ?: zxr_miceq_apply(chip, next, old);
+		err = err ?: z_miceq_apply(chip, next, old);
 	return err;
@@ -227,6 +227,6 @@ static int zxr_program_voice(struct creative_chip *chip, const s16 *next,
 
-static bool zxr_infx_reroute(const s16 *old, const s16 *next)
+static bool z_infx_reroute(const s16 *old, const s16 *next)
 {
-	return zxr_voice_changed(old, next, ZXR_INFX_MASTER) ||
-	       zxr_voice_changed(old, next, ZXR_INFX_FOCUS);
+	return z_voice_changed(old, next, ZXR_INFX_MASTER) ||
+	       z_voice_changed(old, next, ZXR_INFX_FOCUS);
 }
@@ -234,3 +234,3 @@ static bool zxr_infx_reroute(const s16 *old, const s16 *next)
 /* Called with zxr_mutex held, after the mic power and binding checks. */
-static int zxr_switch_infx(struct creative_chip *chip, const s16 *next,
+static int z_switch_infx(struct creative_chip *chip, const s16 *next,
 			   const s16 *old, u8 binding)
@@ -240,7 +240,7 @@ static int zxr_switch_infx(struct creative_chip *chip, const s16 *next,
 
-	if (!zxr_infx_reroute(old, next))
-		return next[ZXR_INFX_MASTER] ? zxr_program_voice(chip, next, old) : 0;
+	if (!z_infx_reroute(old, next))
+		return next[ZXR_INFX_MASTER] ? z_program_voice(chip, next, old) : 0;
 
-	err = zxr_write(chip, ZXR_ADC, AC_VERB_SET_CHANNEL_STREAMID, 0);
-	err = err ?: zxr_program_voice(chip, off, NULL);
+	err = z_write(chip, ZXR_ADC, AC_VERB_SET_CHANNEL_STREAMID, 0);
+	err = err ?: z_program_voice(chip, off, NULL);
 	if (err)
@@ -248,9 +248,9 @@ static int zxr_switch_infx(struct creative_chip *chip, const s16 *next,
 	if (next[ZXR_INFX_MASTER]) {
-		err = zxr_enable_infx(chip, next[ZXR_INFX_FOCUS],
+		err = z_enable_infx(chip, next[ZXR_INFX_FOCUS],
 				      !old || old[ZXR_INFX_MASTER]);
-		err = err ?: zxr_program_voice(chip, next, off);
+		err = err ?: z_program_voice(chip, next, off);
 	} else {
-		err = zxr_setup_mic(chip);
+		err = z_setup_mic(chip);
 	}
-	return err ?: zxr_write(chip, ZXR_ADC, AC_VERB_SET_CHANNEL_STREAMID,
+	return err ?: z_write(chip, ZXR_ADC, AC_VERB_SET_CHANNEL_STREAMID,
 				binding);
@@ -258,6 +258,6 @@ static int zxr_switch_infx(struct creative_chip *chip, const s16 *next,
 
-static int zxr_apply_infx(struct creative_chip *chip,
-			  const struct zxr_infx_state *requested, u8 binding)
+static int z_apply_infx(struct creative_chip *chip,
+			  const struct z_infx_state *requested, u8 binding)
 {
-	struct zxr_infx_state next = *requested, previous = { };
+	struct z_infx_state next = *requested, previous = { };
 	const s16 *old = NULL;
@@ -283,9 +283,9 @@ static int zxr_apply_infx(struct creative_chip *chip,
 	}
-	reroute = zxr_infx_reroute(old, next.value);
-	zxr_route_valid(chip, false);
-	err = zxr_switch_infx(chip, next.value, old, binding);
+	reroute = z_infx_reroute(old, next.value);
+	z_route_valid(chip, false);
+	err = z_switch_infx(chip, next.value, old, binding);
 	if (err) {
-		restore = zxr_switch_infx(chip, previous.value,
+		restore = z_switch_infx(chip, previous.value,
 					  reroute ? NULL : next.value, binding);
-		zxr_route_valid(chip, old && !restore);
+		z_route_valid(chip, old && !restore);
 		if (restore)
@@ -299,4 +299,4 @@ static int zxr_apply_infx(struct creative_chip *chip,
 	chip->z.infx_applied = next;
-	zxr_route_valid(chip, true);
-	if (zxr_voice_changed(old, next.value, ZXR_INFX_MASTER))
+	z_route_valid(chip, true);
+	if (z_voice_changed(old, next.value, ZXR_INFX_MASTER))
 		dev_info(chip->dev, "%s: InFX %s (ADC stream/channel %#x)\n",
@@ -305,3 +305,3 @@ static int zxr_apply_infx(struct creative_chip *chip,
 			 binding);
-	if (zxr_voice_changed(old, next.value, ZXR_INFX_NR))
+	if (z_voice_changed(old, next.value, ZXR_INFX_NR))
 		dev_info(chip->dev, "%s: Noise Reduction %s (level %u%%)\n",
@@ -310,3 +310,3 @@ static int zxr_apply_infx(struct creative_chip *chip,
 			 next.value[ZXR_INFX_NR_LEVEL]);
-	if (zxr_voice_changed(old, next.value, ZXR_INFX_MICEQ))
+	if (z_voice_changed(old, next.value, ZXR_INFX_MICEQ))
 		dev_info(chip->dev, "%s: Mic EQ %s\n", z_fx_tag(chip),
@@ -316,3 +316,3 @@ static int zxr_apply_infx(struct creative_chip *chip,
 
-static void zxr_infx_range(enum zxr_infx_control id, int *min, int *max)
+static void z_infx_range(enum z_infx_control id, int *min, int *max)
 {
@@ -345,3 +345,3 @@ static void zxr_infx_range(enum zxr_infx_control id, int *min, int *max)
 
-static int zxr_infx_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *info)
+static int z_infx_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *info)
 {
@@ -361,3 +361,3 @@ static int zxr_infx_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *info
 	}
-	zxr_infx_range(kc->private_value, &min, &max);
+	z_infx_range(kc->private_value, &min, &max);
 	if (max == 1)
@@ -372,6 +372,6 @@ static int zxr_infx_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *info
 
-static int zxr_infx_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
+static int z_infx_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 {
 	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	enum zxr_infx_control id = kc->private_value;
+	enum z_infx_control id = kc->private_value;
 	s16 value;
@@ -388,7 +388,7 @@ static int zxr_infx_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 
-static int zxr_infx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
+static int z_infx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 {
 	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	enum zxr_infx_control id = kc->private_value;
-	struct zxr_infx_state requested;
+	enum z_infx_control id = kc->private_value;
+	struct z_infx_state requested;
 	int min, max;
@@ -403,3 +403,3 @@ static int zxr_infx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 		value = val->value.integer.value[0];
-	zxr_infx_range(id, &min, &max);
+	z_infx_range(id, &min, &max);
 	if (value < min || value > max)
@@ -408,3 +408,3 @@ static int zxr_infx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 	mutex_lock(&chip->z.mutex);
-	err = zxr_mixer_ready(chip);
+	err = z_mixer_ready(chip);
 	if (err)
@@ -416,4 +416,4 @@ static int zxr_infx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 	if (READ_ONCE(chip->cap_format) && (changed || !chip->z.infx_valid)) {
-		err = zxr_log_codec_power(chip, "infx-control", true);
-		err = err ?: zxr_read(chip, ZXR_MAIN_CAD, ZXR_ADC,
+		err = z_log_codec_power(chip, "infx-control", true);
+		err = err ?: z_read(chip, ZXR_MAIN_CAD, ZXR_ADC,
 				       AC_VERB_GET_CONV, 0, &binding);
@@ -425,3 +425,3 @@ static int zxr_infx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 		if (binding != (ZXR_CAPTURE_TAG << 4)) {
-			zxr_route_valid(chip, false);
+			z_route_valid(chip, false);
 			err = -EIO;
@@ -429,3 +429,3 @@ static int zxr_infx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 		}
-		err = zxr_apply_infx(chip, &requested, binding);
+		err = z_apply_infx(chip, &requested, binding);
 		if (err)
@@ -433,3 +433,3 @@ static int zxr_infx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 		/* InFX reroutes the mic: keep the hardware monitor in step. */
-		zxr_monitor_sync(chip);
+		z_monitor_sync(chip);
 	}
@@ -439,3 +439,3 @@ out:
 	if (err < 0 && READ_ONCE(chip->cap_format) && !chip->z.infx_valid)
-		zxr_capture_xrun(chip);
+		z_capture_xrun(chip);
 	mutex_unlock(&chip->z.mutex);
@@ -448,5 +448,5 @@ out:
 	.private_value = (_id),			\
-	.info = zxr_infx_info,			\
-	.get = zxr_infx_get,			\
-	.put = zxr_infx_put,			\
+	.info = z_infx_info,			\
+	.get = z_infx_get,			\
+	.put = z_infx_put,			\
 }
@@ -454,3 +454,3 @@ out:
 /* Mic EQ gains are tenths of a dB, so show the decoder the same scale. */
-static const DECLARE_TLV_DB_SCALE(zxr_miceq_tlv, ZXR_MICEQ_GAIN_MIN * 10,
+static const DECLARE_TLV_DB_SCALE(z_miceq_tlv, ZXR_MICEQ_GAIN_MIN * 10,
 				  10, 0);
@@ -462,10 +462,10 @@ static const DECLARE_TLV_DB_SCALE(zxr_miceq_tlv, ZXR_MICEQ_GAIN_MIN * 10,
 		  SNDRV_CTL_ELEM_ACCESS_TLV_READ, \
-	.tlv.p = zxr_miceq_tlv,			\
+	.tlv.p = z_miceq_tlv,			\
 	.private_value = (_id),			\
-	.info = zxr_infx_info,			\
-	.get = zxr_infx_get,			\
-	.put = zxr_infx_put,			\
+	.info = z_infx_info,			\
+	.get = z_infx_get,			\
+	.put = z_infx_put,			\
 }
 
-static const struct snd_kcontrol_new zxr_infx_controls[] = {
+static const struct snd_kcontrol_new z_infx_controls[] = {
 	ZXR_INFX_CTL("Enable InFX Capture Switch", ZXR_INFX_MASTER),
@@ -510,3 +510,3 @@ static const struct snd_kcontrol_new zxr_infx_controls[] = {
 
-enum zxr_outfx_type {
+enum z_outfx_type {
 	ZXR_FX_SWITCH, ZXR_FX_PERCENT, ZXR_FX_MODE, ZXR_FX_XOVER,
@@ -516,5 +516,5 @@ enum zxr_outfx_type {
 
-struct zxr_outfx_param {
+struct z_outfx_param {
 	const char *name;
-	enum zxr_outfx_type type;
+	enum z_outfx_type type;
 	u8 gate;	/* effect switch that enables this parameter */
@@ -581,3 +581,3 @@ struct zxr_outfx_param {
 
-struct zxr_speaker_state {
+struct z_speaker_state {
 	s16 level[ZXR_SPK_CHANNELS];	/* dB, -12..+12 */
@@ -591,4 +591,4 @@ struct zxr_speaker_state {
 
-struct zxr_outfx_state {
-	struct zxr_speaker_state spk;
+struct z_outfx_state {
+	struct z_speaker_state spk;
 	s16 value[ZXR_SBX_MASTER + 1];
@@ -598,4 +598,4 @@ struct zxr_outfx_state {
 
-struct zxr_outfx {
-	struct zxr_outfx_state settings;
+struct z_outfx {
+	struct z_outfx_state settings;
 	struct snd_kcontrol *bands[ZXR_EQ_VALUES];
@@ -615,3 +615,3 @@ struct zxr_outfx {
 
-static const struct zxr_outfx_param zxr_outfx_params[] = {
+static const struct z_outfx_param zxr_outfx_params[] = {
 	[0x00] = { "FX Surround Switch", ZXR_FX_SWITCH, 0, 1 },
@@ -708,4 +708,4 @@ static_assert(ARRAY_SIZE(zxr_spk_names) == ZXR_SPK_COUNT);
 static_assert(ARRAY_SIZE(zxr_spk_cfgs) == ZXR_SPK_COUNT);
-static const DECLARE_TLV_DB_SCALE(zxr_eq_tlv, -1200, 10, 0);
-static const DECLARE_TLV_DB_SCALE(zxr_spk_tlv, ZXR_SPK_LVL_MIN * 100, 100, 0);
+static const DECLARE_TLV_DB_SCALE(z_eq_tlv, -1200, 10, 0);
+static const DECLARE_TLV_DB_SCALE(z_spk_tlv, ZXR_SPK_LVL_MIN * 100, 100, 0);
 
@@ -746,6 +746,6 @@ static const struct {
 
-static int zxr_outfx_init(struct creative_chip *chip)
+static int z_outfx_init(struct creative_chip *chip)
 {
 	const struct z_fx_profile *p = z_fx_profile(chip);
-	struct zxr_outfx *fx;
+	struct z_outfx *fx;
 	unsigned int i;
@@ -787,3 +787,3 @@ static int zxr_outfx_init(struct creative_chip *chip)
 
-static unsigned int zxr_eq_preset(const struct zxr_outfx_state *fx)
+static unsigned int z_eq_preset(const struct z_outfx_state *fx)
 {
@@ -798,3 +798,3 @@ static unsigned int zxr_eq_preset(const struct zxr_outfx_state *fx)
 
-static bool zxr_outfx_on(const struct zxr_outfx_state *fx, unsigned int id)
+static bool z_outfx_on(const struct z_outfx_state *fx, unsigned int id)
 {
@@ -809,7 +809,7 @@ static bool zxr_outfx_on(const struct zxr_outfx_state *fx, unsigned int id)
  */
-static void zxr_outfx_xbass_swap(struct creative_chip *chip, enum zxr_output from,
-			  enum zxr_output to)
+static void z_outfx_xbass_swap(struct creative_chip *chip, enum z_output from,
+			  enum z_output to)
 {
-	struct zxr_outfx *out;
-	struct zxr_outfx_state *fx;
+	struct z_outfx *out;
+	struct z_outfx_state *fx;
 
@@ -828,5 +828,5 @@ static void zxr_outfx_xbass_swap(struct creative_chip *chip, enum zxr_output fro
 
-static int zxr_outfx_send_xbass(struct creative_chip *chip)
+static int z_outfx_send_xbass(struct creative_chip *chip)
 {
-	const struct zxr_outfx_state *fx;
+	const struct z_outfx_state *fx;
 	int err;
@@ -837,7 +837,7 @@ static int zxr_outfx_send_xbass(struct creative_chip *chip)
 
-	err = zxr_effect_scp(chip, 0x96, 0x17,
+	err = z_effect_scp(chip, 0x96, 0x17,
 			     z_fx_f32((s32)fx->value[0x17] * 10, 1));
-	err = err ?: zxr_effect_scp(chip, 0x96, 0x18,
+	err = err ?: z_effect_scp(chip, 0x96, 0x18,
 				    z_fx_f32(fx->value[0x18], 1));
-	return err ?: zxr_effect_scp(chip, 0x96, 0x19,
+	return err ?: z_effect_scp(chip, 0x96, 0x19,
 				     z_fx_f32(fx->value[0x19], 100));
@@ -849,3 +849,3 @@ static int zxr_outfx_send_xbass(struct creative_chip *chip)
  */
-static int zxr_speaker_config(struct creative_chip *chip, bool sbx)
+static int z_speaker_config(struct creative_chip *chip, bool sbx)
 {
@@ -856,4 +856,4 @@ static int zxr_speaker_config(struct creative_chip *chip, bool sbx)
 	if (cfg == ZXR_SPK_2_0 && !sbx)
-		return zxr_scp(chip, 0x80, 0x04, z_fx_f32(8, 1));
-	return zxr_scp(chip, 0x80, 0x04, z_fx_f32(zxr_spk_cfgs[cfg], 1));
+		return z_scp(chip, 0x80, 0x04, z_fx_f32(8, 1));
+	return z_scp(chip, 0x80, 0x04, z_fx_f32(zxr_spk_cfgs[cfg], 1));
 }
@@ -865,5 +865,5 @@ static int zxr_speaker_config(struct creative_chip *chip, bool sbx)
  */
-static int zxr_headphone_config(struct creative_chip *chip)
+static int z_headphone_config(struct creative_chip *chip)
 {
-	const struct zxr_outfx_state *fx = &chip->z.outfx->settings;
+	const struct z_outfx_state *fx = &chip->z.outfx->settings;
 	bool virt = fx->value[ZXR_SBX_MASTER];
@@ -872,3 +872,3 @@ static int zxr_headphone_config(struct creative_chip *chip)
 		return -ENODEV;
-	return zxr_scp(chip, 0x80, 0x04, z_fx_f32(virt ? 1 : 0, 1));
+	return z_scp(chip, 0x80, 0x04, z_fx_f32(virt ? 1 : 0, 1));
 }
@@ -876,3 +876,3 @@ static int zxr_headphone_config(struct creative_chip *chip)
 /* Bass redirection and the full-range pairs need an LFE channel. */
-static bool zxr_spk_has_lfe(unsigned int cfg)
+static bool z_spk_has_lfe(unsigned int cfg)
 {
@@ -887,3 +887,3 @@ static bool zxr_spk_has_lfe(unsigned int cfg)
 static u32 zxr_spk_delay_val(struct creative_chip *chip,
-			     const struct zxr_speaker_state *spk, unsigned int i)
+			     const struct z_speaker_state *spk, unsigned int i)
 {
@@ -921,6 +921,6 @@ static u32 zxr_spk_delay_val(struct creative_chip *chip,
  */
-static int zxr_speaker_tuning(struct creative_chip *chip,
-			      const struct zxr_outfx_state *state)
+static int z_speaker_tuning(struct creative_chip *chip,
+			      const struct z_outfx_state *state)
 {
-	const struct zxr_speaker_state *spk = &state->spk;
+	const struct z_speaker_state *spk = &state->spk;
 	unsigned int cfg = chip->z.speaker_cfg;
@@ -935,3 +935,3 @@ static int zxr_speaker_tuning(struct creative_chip *chip,
 		cfg = ZXR_SPK_2_0;
-	lfe = zxr_spk_has_lfe(cfg);
+	lfe = z_spk_has_lfe(cfg);
 
@@ -943,3 +943,3 @@ static int zxr_speaker_tuning(struct creative_chip *chip,
 	for (i = 0; i < ZXR_SPK_CHANNELS; i++) {
-		err = zxr_effect_scp(chip, 0x96, 0x21 + i,
+		err = z_effect_scp(chip, 0x96, 0x21 + i,
 				     z_fx_f32(spk->level[i], 1));
@@ -949,3 +949,3 @@ static int zxr_speaker_tuning(struct creative_chip *chip,
 	for (i = 0; i < ZXR_SPK_CHANNELS; i++) {
-		err = zxr_effect_scp(chip, 0x96, 0x29 + i,
+		err = z_effect_scp(chip, 0x96, 0x29 + i,
 				     z_fx_f32(spk->polarity[i], 1));
@@ -955,3 +955,3 @@ static int zxr_speaker_tuning(struct creative_chip *chip,
 	for (i = 0; i < ZXR_SPK_CHANNELS; i++) {
-		err = zxr_effect_scp(chip, 0x96, 0x31 + i,
+		err = z_effect_scp(chip, 0x96, 0x31 + i,
 				     zxr_spk_delay_val(chip, spk, i));
@@ -961,3 +961,3 @@ static int zxr_speaker_tuning(struct creative_chip *chip,
 
-	err = zxr_effect_scp(chip, 0x96, 0x15,
+	err = z_effect_scp(chip, 0x96, 0x15,
 			     z_fx_f32(lfe && spk->bass_redirect, 1));
@@ -972,3 +972,3 @@ static int zxr_speaker_tuning(struct creative_chip *chip,
 		 */
-		soft = zxr_effect_scp(chip, 0x96, 0x16,
+		soft = z_effect_scp(chip, 0x96, 0x16,
 				      z_fx_f32(spk->xover, 1));
@@ -978,3 +978,3 @@ static int zxr_speaker_tuning(struct creative_chip *chip,
 					     z_fx_tag(chip), soft);
-		soft = zxr_effect_scp(chip, 0x96, 0x1e,
+		soft = z_effect_scp(chip, 0x96, 0x1e,
 				      z_fx_f32(spk->sub_boost, 1));
@@ -990,9 +990,9 @@ static int zxr_speaker_tuning(struct creative_chip *chip,
 	full_rear = spk->full_range[1] ? 0 : 0x3f800000;
-	err = zxr_effect_scp(chip, 0x96, 0x1a, full_front);
-	err = err ?: zxr_effect_scp(chip, 0x96, 0x1b, full_rear);
-	err = err ?: zxr_effect_scp(chip, 0x96, 0x1c, full_rear);
+	err = z_effect_scp(chip, 0x96, 0x1a, full_front);
+	err = err ?: z_effect_scp(chip, 0x96, 0x1b, full_rear);
+	err = err ?: z_effect_scp(chip, 0x96, 0x1c, full_rear);
 	/* 0x96/0x1d = 1.0 in every Windows 5.1 block (centre/capability). */
-	err = err ?: zxr_effect_scp(chip, 0x96, 0x1d, 0x3f800000);
+	err = err ?: z_effect_scp(chip, 0x96, 0x1d, 0x3f800000);
 	/* CenterEQ position: Windows' factory reset sends 0 here. */
-	err = err ?: zxr_effect_scp(chip, 0x96, 0x20, 0);
+	err = err ?: z_effect_scp(chip, 0x96, 0x20, 0);
 	return err;
@@ -1005,3 +1005,3 @@ static int zxr_speaker_tuning(struct creative_chip *chip,
  */
-static int zxr_headphone_tuning(struct creative_chip *chip)
+static int z_headphone_tuning(struct creative_chip *chip)
 {
@@ -1011,9 +1011,9 @@ static int zxr_headphone_tuning(struct creative_chip *chip)
 	for (ch = 0; ch < ZXR_SPK_WIRE_CHANNELS; ch++) {
-		err = zxr_effect_scp(chip, 0x96, 0x21 + ch, 0);
+		err = z_effect_scp(chip, 0x96, 0x21 + ch, 0);
 		if (err)
 			return err;
-		err = zxr_effect_scp(chip, 0x96, 0x29 + ch, 0);
+		err = z_effect_scp(chip, 0x96, 0x29 + ch, 0);
 		if (err)
 			return err;
-		err = zxr_effect_scp(chip, 0x96, 0x31 + ch, 0);
+		err = z_effect_scp(chip, 0x96, 0x31 + ch, 0);
 		if (err)
@@ -1021,3 +1021,3 @@ static int zxr_headphone_tuning(struct creative_chip *chip)
 	}
-	return zxr_effect_scp(chip, 0x96, 0x15, 0);
+	return z_effect_scp(chip, 0x96, 0x15, 0);
 }
@@ -1025,3 +1025,3 @@ static int zxr_headphone_tuning(struct creative_chip *chip)
 /* A live speaker-tuning change: mute, send the block, unmute. */
-static int zxr_speaker_ctl_apply(struct creative_chip *chip)
+static int z_speaker_ctl_apply(struct creative_chip *chip)
 {
@@ -1030,5 +1030,5 @@ static int zxr_speaker_ctl_apply(struct creative_chip *chip)
 	lockdep_assert_held(&chip->z.mutex);
-	err = zxr_speaker_mute(chip, true);
-	err = err ?: zxr_speaker_tuning(chip, &chip->z.outfx->settings);
-	return err ?: zxr_speaker_mute(chip, false);
+	err = z_speaker_mute(chip, true);
+	err = err ?: z_speaker_tuning(chip, &chip->z.outfx->settings);
+	return err ?: z_speaker_mute(chip, false);
 }
@@ -1042,5 +1042,5 @@ static int zxr_speaker_ctl_apply(struct creative_chip *chip)
  */
-static void zxr_outfx_scout_set(struct zxr_outfx *out, bool on)
+static void z_outfx_scout_set(struct z_outfx *out, bool on)
 {
-	struct zxr_outfx_state *fx = &out->settings;
+	struct z_outfx_state *fx = &out->settings;
 
@@ -1070,6 +1070,6 @@ static void zxr_outfx_scout_set(struct zxr_outfx *out, bool on)
 /* Scout Mode rewrites Smart Volume and EQ: refresh those controls. */
-static void zxr_outfx_notify_others(struct creative_chip *chip,
+static void z_outfx_notify_others(struct creative_chip *chip,
 				    struct snd_kcontrol *self)
 {
-	struct zxr_outfx *out = chip->z.outfx;
+	struct z_outfx *out = chip->z.outfx;
 	unsigned int i;
@@ -1083,5 +1083,5 @@ static void zxr_outfx_notify_others(struct creative_chip *chip,
 /* Try every switch even if one of the writes fails. */
-static int zxr_outfx_switches(struct creative_chip *chip,
-			      const struct zxr_outfx_state *next,
-			      const struct zxr_outfx_state *old)
+static int z_outfx_switches(struct creative_chip *chip,
+			      const struct z_outfx_state *next,
+			      const struct z_outfx_state *old)
 {
@@ -1095,6 +1095,6 @@ static int zxr_outfx_switches(struct creative_chip *chip,
 			continue;
-		on = zxr_outfx_on(next, i);
-		if (old && on == zxr_outfx_on(old, i))
+		on = z_outfx_on(next, i);
+		if (old && on == z_outfx_on(old, i))
 			continue;
-		err = zxr_effect_scp(chip, 0x96, i, z_fx_f32(on, 1));
+		err = z_effect_scp(chip, 0x96, i, z_fx_f32(on, 1));
 		if (err && !first)
@@ -1105,7 +1105,7 @@ static int zxr_outfx_switches(struct creative_chip *chip,
 
-static int zxr_outfx_bypass(struct creative_chip *chip)
+static int z_outfx_bypass(struct creative_chip *chip)
 {
-	static const struct zxr_outfx_state bypass;
+	static const struct z_outfx_state bypass;
 
-	return zxr_outfx_switches(chip, &bypass, NULL);
+	return z_outfx_switches(chip, &bypass, NULL);
 }
@@ -1115,5 +1115,5 @@ static int zxr_outfx_bypass(struct creative_chip *chip)
  */
-static int zxr_outfx_apply(struct creative_chip *chip,
-			   const struct zxr_outfx_state *next,
-			   const struct zxr_outfx_state *old, bool speakers)
+static int z_outfx_apply(struct creative_chip *chip,
+			   const struct z_outfx_state *next,
+			   const struct z_outfx_state *old, bool speakers)
 {
@@ -1125,4 +1125,4 @@ static int zxr_outfx_apply(struct creative_chip *chip,
 		err = speakers ?
-			zxr_speaker_config(chip, next->value[ZXR_SBX_MASTER]) :
-			zxr_headphone_config(chip);
+			z_speaker_config(chip, next->value[ZXR_SBX_MASTER]) :
+			z_headphone_config(chip);
 		if (err)
@@ -1137,3 +1137,3 @@ static int zxr_outfx_apply(struct creative_chip *chip,
 	    (!old && next->speaker_eq)) {
-		err = zxr_effect_scp(chip, 0x96, 0x1f,
+		err = z_effect_scp(chip, 0x96, 0x1f,
 				     next->speaker_eq ? 0x3f800000 : 0);
@@ -1146,3 +1146,3 @@ static int zxr_outfx_apply(struct creative_chip *chip,
 				       sizeof(next->spk)))) {
-		err = zxr_speaker_tuning(chip, next);
+		err = z_speaker_tuning(chip, next);
 		if (err)
@@ -1151,3 +1151,3 @@ static int zxr_outfx_apply(struct creative_chip *chip,
 	if (!speakers && !old) {
-		err = zxr_headphone_tuning(chip);
+		err = z_headphone_tuning(chip);
 		if (err)
@@ -1157,3 +1157,3 @@ static int zxr_outfx_apply(struct creative_chip *chip,
 	for (i = 0; i < ZXR_SBX_MASTER; i++) {
-		const struct zxr_outfx_param *p = &zxr_outfx_params[i];
+		const struct z_outfx_param *p = &zxr_outfx_params[i];
 		s32 value = next->value[i];
@@ -1162,5 +1162,5 @@ static int zxr_outfx_apply(struct creative_chip *chip,
 		if (!p->name || p->type == ZXR_FX_SWITCH ||
-		    !zxr_outfx_on(next, p->gate))
+		    !z_outfx_on(next, p->gate))
 			continue;
-		if (old && zxr_outfx_on(old, p->gate) &&
+		if (old && z_outfx_on(old, p->gate) &&
 		    next->value[i] == old->value[i])
@@ -1173,3 +1173,3 @@ static int zxr_outfx_apply(struct creative_chip *chip,
 			value *= 10;
-		err = zxr_effect_scp(chip, 0x96, i, z_fx_f32(value, scale));
+		err = z_effect_scp(chip, 0x96, i, z_fx_f32(value, scale));
 		if (err)
@@ -1177,3 +1177,3 @@ static int zxr_outfx_apply(struct creative_chip *chip,
 	}
-	return zxr_outfx_switches(chip, next, old);
+	return z_outfx_switches(chip, next, old);
 }
@@ -1183,5 +1183,5 @@ static int zxr_outfx_apply(struct creative_chip *chip,
  */
-static int zxr_outfx_restore(struct creative_chip *chip, bool speakers)
+static int z_outfx_restore(struct creative_chip *chip, bool speakers)
 {
-	struct zxr_outfx_state *fx;
+	struct z_outfx_state *fx;
 	int err, bypass_err;
@@ -1192,8 +1192,8 @@ static int zxr_outfx_restore(struct creative_chip *chip, bool speakers)
 	fx = &chip->z.outfx->settings;
-	err = zxr_outfx_apply(chip, fx, NULL, speakers);
+	err = z_outfx_apply(chip, fx, NULL, speakers);
 	fx->dirty = !!err;
 	if (err) {
-		bypass_err = zxr_outfx_bypass(chip);
+		bypass_err = z_outfx_bypass(chip);
 		if (speakers)
-			bypass_err = bypass_err ?: zxr_speaker_config(chip, false);
+			bypass_err = bypass_err ?: z_speaker_config(chip, false);
 		dev_warn_ratelimited(chip->dev,
@@ -1207,3 +1207,3 @@ static int zxr_outfx_restore(struct creative_chip *chip, bool speakers)
 /* Live Speaker Config change while the speakers output is selected. */
-static int zxr_spk_cfg_apply(struct creative_chip *chip)
+static int z_spk_cfg_apply(struct creative_chip *chip)
 {
@@ -1213,8 +1213,8 @@ static int zxr_spk_cfg_apply(struct creative_chip *chip)
 		return 0;
-	err = zxr_speaker_mute(chip, true);
-	err = err ?: zxr_enable_speaker_pins(chip);
-	err = err ?: zxr_speaker_config(chip,
+	err = z_speaker_mute(chip, true);
+	err = err ?: z_enable_speaker_pins(chip);
+	err = err ?: z_speaker_config(chip,
 			chip->z.outfx->settings.value[ZXR_SBX_MASTER]);
-	err = err ?: zxr_speaker_tuning(chip, &chip->z.outfx->settings);
-	return err ?: zxr_speaker_mute(chip, false);
+	err = err ?: z_speaker_tuning(chip, &chip->z.outfx->settings);
+	return err ?: z_speaker_mute(chip, false);
 }
@@ -1229,3 +1229,3 @@ void creative_zxr_spk_follow(struct creative_chip *chip, unsigned int channels)
 {
-	struct zxr_outfx *out;
+	struct z_outfx *out;
 	struct snd_kcontrol *kc;
@@ -1252,3 +1252,3 @@ void creative_zxr_spk_follow(struct creative_chip *chip, unsigned int channels)
 	if (chip->z.output == ZXR_SPEAKERS) {
-		err = zxr_spk_cfg_apply(chip);
+		err = z_spk_cfg_apply(chip);
 		if (err) {
@@ -1270,5 +1270,5 @@ out:
 
-static int zxr_outfx_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui)
+static int z_outfx_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui)
 {
-	enum zxr_outfx_type type = zxr_outfx_params[kc->private_value].type;
+	enum z_outfx_type type = zxr_outfx_params[kc->private_value].type;
 
@@ -1291,6 +1291,6 @@ static int zxr_outfx_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui)
 
-static int zxr_outfx_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
+static int z_outfx_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 {
 	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	struct zxr_outfx_state *fx = &chip->z.outfx->settings;
+	struct z_outfx_state *fx = &chip->z.outfx->settings;
 	unsigned int id = kc->private_value;
@@ -1299,3 +1299,3 @@ static int zxr_outfx_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 	if (id == ZXR_EQ_PRESET)
-		val->value.enumerated.item[0] = zxr_eq_preset(fx);
+		val->value.enumerated.item[0] = z_eq_preset(fx);
 	else if (id == ZXR_SPEAKER_CFG)
@@ -1341,3 +1341,3 @@ static int zxr_outfx_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
  */
-static bool zxr_is_speaker_control(unsigned int id)
+static bool z_is_speaker_control(unsigned int id)
 {
@@ -1347,6 +1347,6 @@ static bool zxr_is_speaker_control(unsigned int id)
 
-static int zxr_speaker_put_locked(struct creative_chip *chip, unsigned int id,
-				  long value, const struct zxr_outfx_state *old)
+static int z_speaker_put_locked(struct creative_chip *chip, unsigned int id,
+				  long value, const struct z_outfx_state *old)
 {
-	struct zxr_outfx_state *fx = &chip->z.outfx->settings;
+	struct z_outfx_state *fx = &chip->z.outfx->settings;
 	bool speakers = chip->z.output == ZXR_SPEAKERS;
@@ -1378,3 +1378,3 @@ static int zxr_speaker_put_locked(struct creative_chip *chip, unsigned int id,
 
-	err = zxr_speaker_ctl_apply(chip);
+	err = z_speaker_ctl_apply(chip);
 	if (!err) {
@@ -1385,5 +1385,5 @@ static int zxr_speaker_put_locked(struct creative_chip *chip, unsigned int id,
 	*fx = *old;
-	recovery = zxr_speaker_mute(chip, true);
-	recovery = recovery ?: zxr_speaker_tuning(chip, fx);
-	recovery = recovery ?: zxr_speaker_mute(chip, false);
+	recovery = z_speaker_mute(chip, true);
+	recovery = recovery ?: z_speaker_tuning(chip, fx);
+	recovery = recovery ?: z_speaker_mute(chip, false);
 	if (recovery) {
@@ -1392,5 +1392,5 @@ static int zxr_speaker_put_locked(struct creative_chip *chip, unsigned int id,
 		fx->dirty = true;
-		zxr_output_valid(chip, false);
+		z_output_valid(chip, false);
 		stop_err = creative_zxr_stop_playback(chip, false);
-		pin_err = zxr_set_output_pin(chip, ZXR_FRONT_PIN, 0);
+		pin_err = z_set_output_pin(chip, ZXR_FRONT_PIN, 0);
 		dev_warn_ratelimited(chip->dev,
@@ -1402,9 +1402,9 @@ static int zxr_speaker_put_locked(struct creative_chip *chip, unsigned int id,
 
-static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
+static int z_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 {
 	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	struct zxr_outfx *out = chip->z.outfx;
-	struct zxr_outfx_state *fx = &out->settings, old;
+	struct z_outfx *out = chip->z.outfx;
+	struct z_outfx_state *fx = &out->settings, old;
 	unsigned int i, id = kc->private_value;
-	enum zxr_outfx_type type = zxr_outfx_params[id].type;
+	enum z_outfx_type type = zxr_outfx_params[id].type;
 	long value = type == ZXR_FX_MODE || type == ZXR_FX_PRESET ||
@@ -1422,3 +1422,3 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 	mutex_lock(&chip->z.mutex);
-	err = zxr_mixer_ready(chip);
+	err = z_mixer_ready(chip);
 	if (err)
@@ -1430,4 +1430,4 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 	old = *fx;
-	if (zxr_is_speaker_control(id)) {
-		err = zxr_speaker_put_locked(chip, id, value, &old);
+	if (z_is_speaker_control(id)) {
+		err = z_speaker_put_locked(chip, id, value, &old);
 		goto out;
@@ -1446,3 +1446,3 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 			goto notify;
-		err = zxr_spk_cfg_apply(chip);
+		err = z_spk_cfg_apply(chip);
 		if (!err) {
@@ -1453,9 +1453,9 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 		{
-			int recovery = zxr_speaker_mute(chip, true);
+			int recovery = z_speaker_mute(chip, true);
 
-			recovery = recovery ?: zxr_enable_speaker_pins(chip);
-			recovery = recovery ?: zxr_speaker_config(chip,
+			recovery = recovery ?: z_enable_speaker_pins(chip);
+			recovery = recovery ?: z_speaker_config(chip,
 					old.value[ZXR_SBX_MASTER]);
-			recovery = recovery ?: zxr_speaker_tuning(chip, &old);
-			recovery = recovery ?: zxr_speaker_mute(chip, false);
+			recovery = recovery ?: z_speaker_tuning(chip, &old);
+			recovery = recovery ?: z_speaker_mute(chip, false);
 			if (recovery) {
@@ -1464,5 +1464,5 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 				fx->dirty = true;
-				zxr_output_valid(chip, false);
+				z_output_valid(chip, false);
 				stop_err = creative_zxr_stop_playback(chip, false);
-				pin_err = zxr_set_output_pin(chip, ZXR_FRONT_PIN, 0);
+				pin_err = z_set_output_pin(chip, ZXR_FRONT_PIN, 0);
 				dev_warn_ratelimited(chip->dev,
@@ -1477,3 +1477,3 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 			goto out;
-		zxr_outfx_scout_set(out, !!value);
+		z_outfx_scout_set(out, !!value);
 	} else if (id == ZXR_EQ_PRESET) {
@@ -1506,6 +1506,6 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 	if (layout_change)
-		err = zxr_speaker_mute(chip, true);
-	err = err ?: zxr_outfx_apply(chip, fx, old.dirty ? NULL : &old, speakers);
+		err = z_speaker_mute(chip, true);
+	err = err ?: z_outfx_apply(chip, fx, old.dirty ? NULL : &old, speakers);
 	if (!err && layout_change)
-		err = zxr_speaker_mute(chip, false);
+		err = z_speaker_mute(chip, false);
 	if (err) {
@@ -1516,7 +1516,7 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 		if (speakers) {
-			recovery = zxr_speaker_mute(chip, true);
-			recovery = recovery ?: zxr_outfx_restore(chip, true);
-			recovery = recovery ?: zxr_speaker_mute(chip, false);
+			recovery = z_speaker_mute(chip, true);
+			recovery = recovery ?: z_outfx_restore(chip, true);
+			recovery = recovery ?: z_speaker_mute(chip, false);
 		} else {
-			recovery = zxr_outfx_restore(chip, false);
+			recovery = z_outfx_restore(chip, false);
 		}
@@ -1527,5 +1527,5 @@ static int zxr_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val
 			fx->dirty = true;
-			zxr_output_valid(chip, false);
+			z_output_valid(chip, false);
 			stop_err = creative_zxr_stop_playback(chip, false);
-			pin_err = zxr_set_output_pin(chip, pin, 0);
+			pin_err = z_set_output_pin(chip, pin, 0);
 			dev_warn_ratelimited(chip->dev,
@@ -1539,3 +1539,3 @@ notify:
 	if (scout_change) {
-		zxr_outfx_notify_others(chip, kc);
+		z_outfx_notify_others(chip, kc);
 	} else if (id == ZXR_EQ_PRESET) {
@@ -1545,3 +1545,3 @@ notify:
 					       &out->bands[i]->id);
-	} else if (type == ZXR_FX_DB && zxr_eq_preset(&old) != zxr_eq_preset(fx)) {
+	} else if (type == ZXR_FX_DB && z_eq_preset(&old) != z_eq_preset(fx)) {
 		snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE, &out->preset->id);
@@ -1554,5 +1554,5 @@ out:
 
-static int zxr_add_outfx_one(struct creative_chip *chip, unsigned int i)
+static int z_add_outfx_one(struct creative_chip *chip, unsigned int i)
 {
-	const struct zxr_outfx_param *p = &zxr_outfx_params[i];
+	const struct z_outfx_param *p = &zxr_outfx_params[i];
 	struct snd_kcontrol *kc;
@@ -1561,4 +1561,4 @@ static int zxr_add_outfx_one(struct creative_chip *chip, unsigned int i)
 		.access = SNDRV_CTL_ELEM_ACCESS_READWRITE,
-		.info = zxr_outfx_info, .get = zxr_outfx_get,
-		.put = zxr_outfx_put, .private_value = i,
+		.info = z_outfx_info, .get = z_outfx_get,
+		.put = z_outfx_put, .private_value = i,
 	};
@@ -1570,6 +1570,6 @@ static int zxr_add_outfx_one(struct creative_chip *chip, unsigned int i)
 		kn.access |= SNDRV_CTL_ELEM_ACCESS_TLV_READ;
-		kn.tlv.p = zxr_eq_tlv;
+		kn.tlv.p = z_eq_tlv;
 	} else if (p->type == ZXR_FX_SPKLVL) {
 		kn.access |= SNDRV_CTL_ELEM_ACCESS_TLV_READ;
-		kn.tlv.p = zxr_spk_tlv;
+		kn.tlv.p = z_spk_tlv;
 	}
@@ -1587,3 +1587,3 @@ static int zxr_add_outfx_one(struct creative_chip *chip, unsigned int i)
 
-static int zxr_add_outfx_controls(struct creative_chip *chip)
+static int z_add_outfx_controls(struct creative_chip *chip)
 {
@@ -1595,3 +1595,3 @@ static int zxr_add_outfx_controls(struct creative_chip *chip)
 	for (i = 0; i < ZXR_SPK_LEVEL_FIRST; i++) {
-		err = zxr_add_outfx_one(chip, i);
+		err = z_add_outfx_one(chip, i);
 		if (err)
@@ -1606,3 +1606,3 @@ static int zxr_add_outfx_controls(struct creative_chip *chip)
  */
-static int zxr_add_speaker_controls(struct creative_chip *chip)
+static int z_add_speaker_controls(struct creative_chip *chip)
 {
@@ -1614,3 +1614,3 @@ static int zxr_add_speaker_controls(struct creative_chip *chip)
 	for (i = ZXR_SPK_LEVEL_FIRST; i < ZXR_OUTFX_CONTROLS; i++) {
-		err = zxr_add_outfx_one(chip, i);
+		err = z_add_outfx_one(chip, i);
 		if (err)
diff --git a/cards/z/z_pcm.c b/cards/z/z_pcm.c
index a8db9b1..c1c7912 100644
--- a/cards/z/z_pcm.c
+++ b/cards/z/z_pcm.c
@@ -97,3 +97,3 @@ unsigned int z_pcm_xcap_idx_for_device(const struct creative_chip *chip,
  */
-static const struct snd_pcm_chmap_elem zxr_chmaps[] = {
+static const struct snd_pcm_chmap_elem z_chmaps[] = {
 	{ .channels = 2, .map = { SNDRV_CHMAP_FL, SNDRV_CHMAP_FR } },
@@ -105,9 +105,9 @@ static const struct snd_pcm_chmap_elem zxr_chmaps[] = {
 
-static const unsigned int zxr_ch_list[] = { 2, 6 };
-static const struct snd_pcm_hw_constraint_list zxr_ch_constraint = {
-	.count = ARRAY_SIZE(zxr_ch_list),
-	.list = zxr_ch_list,
+static const unsigned int z_ch_list[] = { 2, 6 };
+static const struct snd_pcm_hw_constraint_list z_ch_constraint = {
+	.count = ARRAY_SIZE(z_ch_list),
+	.list = z_ch_list,
 };
 
-static const struct snd_pcm_hardware zxr_pcm_hardware = {
+static const struct snd_pcm_hardware z_pcm_hardware = {
 	.info = SNDRV_PCM_INFO_MMAP | SNDRV_PCM_INFO_MMAP_VALID |
@@ -134,3 +134,3 @@ static void zxr_optical_error_locked(struct creative_chip *chip, int err);
 
-static enum zxr_pcm_path zxr_pcm_path(struct snd_pcm_substream *substream)
+static enum z_pcm_path z_pcm_path(struct snd_pcm_substream *substream)
 {
@@ -148,4 +148,4 @@ static enum zxr_pcm_path zxr_pcm_path(struct snd_pcm_substream *substream)
 
-static unsigned int zxr_pcm_base(struct creative_chip *chip,
-				 enum zxr_pcm_path path)
+static unsigned int z_pcm_base(struct creative_chip *chip,
+				 enum z_pcm_path path)
 {
@@ -159,4 +159,4 @@ static unsigned int zxr_pcm_base(struct creative_chip *chip,
 
-static u16 *zxr_pcm_configured(struct creative_chip *chip,
-			       enum zxr_pcm_path path)
+static u16 *z_pcm_configured(struct creative_chip *chip,
+			       enum z_pcm_path path)
 {
@@ -169,3 +169,3 @@ static u16 *zxr_pcm_configured(struct creative_chip *chip,
 
-static int zxr_card_ready(struct creative_chip *chip)
+static int z_card_ready(struct creative_chip *chip)
 {
@@ -179,3 +179,3 @@ static int zxr_card_ready(struct creative_chip *chip)
 
-static int zxr_pcm_ready(struct creative_chip *chip, enum zxr_pcm_path path)
+static int z_pcm_ready(struct creative_chip *chip, enum z_pcm_path path)
 {
@@ -186,6 +186,6 @@ static int zxr_pcm_ready(struct creative_chip *chip, enum zxr_pcm_path path)
 		return -ENODEV;
-	return zxr_card_ready(chip);
+	return z_card_ready(chip);
 }
 
-static void zxr_pcm_format(struct creative_chip *chip, enum zxr_pcm_path path,
+static void z_pcm_format(struct creative_chip *chip, enum z_pcm_path path,
 			   u16 format)
@@ -195,3 +195,3 @@ static void zxr_pcm_format(struct creative_chip *chip, enum zxr_pcm_path path,
 	spin_lock_irqsave(&chip->z.start_lock, flags);
-	WRITE_ONCE(*zxr_pcm_configured(chip, path), format);
+	WRITE_ONCE(*z_pcm_configured(chip, path), format);
 	spin_unlock_irqrestore(&chip->z.start_lock, flags);
@@ -200,3 +200,3 @@ static void zxr_pcm_format(struct creative_chip *chip, enum zxr_pcm_path path,
 /* 5.1 is limited to 96 kHz; stereo keeps the 192 kHz rate. */
-static int zxr_rule_rate_by_ch(struct snd_pcm_hw_params *params,
+static int z_rule_rate_by_ch(struct snd_pcm_hw_params *params,
 			       struct snd_pcm_hw_rule *rule)
@@ -216,3 +216,3 @@ static int zxr_rule_rate_by_ch(struct snd_pcm_hw_params *params,
 
-static int zxr_rule_ch_by_rate(struct snd_pcm_hw_params *params,
+static int z_rule_ch_by_rate(struct snd_pcm_hw_params *params,
 			       struct snd_pcm_hw_rule *rule)
@@ -231,3 +231,3 @@ static int zxr_rule_ch_by_rate(struct snd_pcm_hw_params *params,
 
-static int zxr_pcm_open(struct snd_pcm_substream *substream)
+static int z_pcm_open(struct snd_pcm_substream *substream)
 {
@@ -237,9 +237,9 @@ static int zxr_pcm_open(struct snd_pcm_substream *substream)
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
+	enum z_pcm_path path = z_pcm_path(substream);
 	int err;
 
-	err = zxr_card_ready(chip);
+	err = z_card_ready(chip);
 	if (err)
 		return err;
-	*hw = zxr_pcm_hardware;
+	*hw = z_pcm_hardware;
 	hw->rates = p->rates;
@@ -266,3 +266,3 @@ static int zxr_pcm_open(struct snd_pcm_substream *substream)
 					SNDRV_PCM_HW_PARAM_CHANNELS,
-					&zxr_ch_constraint);
+					&z_ch_constraint);
 			if (err < 0)
@@ -271,3 +271,3 @@ static int zxr_pcm_open(struct snd_pcm_substream *substream)
 					SNDRV_PCM_HW_PARAM_RATE,
-					zxr_rule_rate_by_ch,
+					z_rule_rate_by_ch,
 					(void *)(unsigned long)p->rate_max_6ch,
@@ -278,3 +278,3 @@ static int zxr_pcm_open(struct snd_pcm_substream *substream)
 					SNDRV_PCM_HW_PARAM_CHANNELS,
-					zxr_rule_ch_by_rate,
+					z_rule_ch_by_rate,
 					(void *)(unsigned long)p->rate_max_6ch,
@@ -304,3 +304,3 @@ static int zxr_pcm_open(struct snd_pcm_substream *substream)
 					SNDRV_PCM_HW_PARAM_CHANNELS,
-					&zxr_ch_constraint);
+					&z_ch_constraint);
 			if (err < 0)
@@ -345,3 +345,3 @@ static int zxr_pcm_open(struct snd_pcm_substream *substream)
 		/* PCM 4 and PCM 5 share one DMA descriptor and converter. */
-		err = zxr_card_ready(chip);
+		err = z_card_ready(chip);
 		if (!err && !zxr_optical_available(chip))
@@ -371,6 +371,6 @@ static int zxr_pcm_open(struct snd_pcm_substream *substream)
 
-static int zxr_pcm_close(struct snd_pcm_substream *substream)
+static int z_pcm_close(struct snd_pcm_substream *substream)
 {
 	struct creative_chip *chip = snd_pcm_substream_chip(substream);
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
+	enum z_pcm_path path = z_pcm_path(substream);
 
@@ -398,3 +398,3 @@ static int zxr_pcm_close(struct snd_pcm_substream *substream)
 		mutex_lock(&chip->z.mutex);
-		if (!zxr_pcm_ready(chip, path))
+		if (!z_pcm_ready(chip, path))
 			creative_zxr_unbind_playback(chip);
@@ -408,3 +408,3 @@ static int zxr_pcm_close(struct snd_pcm_substream *substream)
 
-static bool zxr_stop_sd(struct creative_chip *chip, unsigned int base)
+static bool z_stop_sd(struct creative_chip *chip, unsigned int base)
 {
@@ -444,6 +444,6 @@ int creative_zxr_stop_playback(struct creative_chip *chip, bool reprepare)
 	if (reprepare)
-		zxr_pcm_format(chip, ZXR_PCM_PLAYBACK, 0);
+		z_pcm_format(chip, ZXR_PCM_PLAYBACK, 0);
 	if (creative_dead(chip))
 		return -ENODEV;
-	if (!zxr_stop_sd(chip, chip->playback_stream_base)) {
+	if (!z_stop_sd(chip, chip->playback_stream_base)) {
 		dev_warn_ratelimited(chip->dev, "%s: PCM stop failed at base %#x\n",
@@ -455,3 +455,3 @@ int creative_zxr_stop_playback(struct creative_chip *chip, bool reprepare)
 
-static int zxr_adc_verb(struct creative_chip *chip, enum zxr_pcm_path path,
+static int z_adc_verb(struct creative_chip *chip, enum z_pcm_path path,
 			u16 verb, u16 value)
@@ -467,3 +467,3 @@ static int zxr_adc_verb(struct creative_chip *chip, enum zxr_pcm_path path,
 
-static int zxr_pcm_fence(struct creative_chip *chip, unsigned int base)
+static int z_pcm_fence(struct creative_chip *chip, unsigned int base)
 {
@@ -476,3 +476,3 @@ static int zxr_pcm_fence(struct creative_chip *chip, unsigned int base)
 		return -ETIMEDOUT;
-	if (READ_ONCE(chip->card_gone) || zxr_stop_sd(chip, base))
+	if (READ_ONCE(chip->card_gone) || z_stop_sd(chip, base))
 		return 0;
@@ -491,7 +491,7 @@ static int zxr_pcm_fence(struct creative_chip *chip, unsigned int base)
  */
-static void zxr_retain_dma(struct creative_chip *chip, struct snd_pcm_substream *s,
-			   enum zxr_pcm_path path)
+static void z_retain_dma(struct creative_chip *chip, struct snd_pcm_substream *s,
+			   enum z_pcm_path path)
 {
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
-	struct zxr_retained_dma *held = &chip->z.retained[path];
+	struct z_retained_dma *held = &chip->z.retained[path];
 	struct snd_dma_buffer *audio = s->runtime->dma_buffer_p;
@@ -548,3 +548,3 @@ void creative_zxr_release_dma(struct creative_chip *chip)
 	for (i = 0; i < ARRAY_SIZE(chip->z.retained); i++) {
-		struct zxr_retained_dma *held = &chip->z.retained[i];
+		struct z_retained_dma *held = &chip->z.retained[i];
 
@@ -558,3 +558,3 @@ void creative_zxr_release_dma(struct creative_chip *chip)
 
-static void zxr_pcm_free_bdl(struct creative_chip *chip, enum zxr_pcm_path path)
+static void z_pcm_free_bdl(struct creative_chip *chip, enum z_pcm_path path)
 {
@@ -578,3 +578,3 @@ static void zxr_pcm_free_bdl(struct creative_chip *chip, enum zxr_pcm_path path)
 
-static __le32 *zxr_pcm_bdl(struct creative_chip *chip, enum zxr_pcm_path path,
+static __le32 *z_pcm_bdl(struct creative_chip *chip, enum z_pcm_path path,
 			    dma_addr_t *dma)
@@ -634,3 +634,3 @@ int creative_zxr_bdl_fill(__le32 *bdl, unsigned int period,
 
-static unsigned int zxr_bdl_entries(unsigned int period, unsigned int periods,
+static unsigned int z_bdl_entries(unsigned int period, unsigned int periods,
 				    dma_addr_t addr, unsigned int max_entries)
@@ -643,3 +643,3 @@ static unsigned int zxr_bdl_entries(unsigned int period, unsigned int periods,
 
-static unsigned int zxr_bdl_max(struct snd_pcm_substream *substream)
+static unsigned int z_bdl_max(struct snd_pcm_substream *substream)
 {
@@ -649,3 +649,3 @@ static unsigned int zxr_bdl_max(struct snd_pcm_substream *substream)
 
-static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
+static int z_pcm_hw_params(struct snd_pcm_substream *substream,
 			     struct snd_pcm_hw_params *params)
@@ -655,4 +655,4 @@ static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
-	unsigned int base = zxr_pcm_base(chip, path);
+	enum z_pcm_path path = z_pcm_path(substream);
+	unsigned int base = z_pcm_base(chip, path);
 	unsigned int period = params_period_bytes(params);
@@ -660,3 +660,3 @@ static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
 	unsigned int bytes = params_buffer_bytes(params);
-	unsigned int bdl_max = zxr_bdl_max(substream);
+	unsigned int bdl_max = z_bdl_max(substream);
 	int err;
@@ -664,4 +664,4 @@ static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
 	mutex_lock(&chip->z.mutex);
-	zxr_pcm_format(chip, path, 0);
-	err = zxr_card_ready(chip);
+	z_pcm_format(chip, path, 0);
+	err = z_card_ready(chip);
 	if (!err && (!period || !periods || period < ZXR_PERIOD_BYTES_MIN))
@@ -672,3 +672,3 @@ static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
 	 * zero matches the address prepare() will use. */
-	if (!err && zxr_bdl_entries(period, periods, 0, bdl_max) > bdl_max)
+	if (!err && z_bdl_entries(period, periods, 0, bdl_max) > bdl_max)
 		err = -EINVAL;
@@ -687,3 +687,3 @@ static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
 
-	err = err ?: zxr_pcm_fence(chip, base);
+	err = err ?: z_pcm_fence(chip, base);
 	if (err)
@@ -702,3 +702,3 @@ static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
 	if (path == ZXR_PCM_OPTICAL) {
-		zxr_pcm_free_bdl(chip, path);
+		z_pcm_free_bdl(chip, path);
 		err = creative_opt_hw_params(substream, params);
@@ -714,3 +714,3 @@ static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
 		     creative_dma_size(chip, params_buffer_bytes(params)))) {
-		zxr_pcm_free_bdl(chip, path);
+		z_pcm_free_bdl(chip, path);
 		snd_pcm_lib_free_pages(substream);
@@ -723,7 +723,7 @@ out:
 
-static int zxr_pcm_hw_free(struct snd_pcm_substream *substream)
+static int z_pcm_hw_free(struct snd_pcm_substream *substream)
 {
 	struct creative_chip *chip = snd_pcm_substream_chip(substream);
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
-	unsigned int base = zxr_pcm_base(chip, path);
+	enum z_pcm_path path = z_pcm_path(substream);
+	unsigned int base = z_pcm_base(chip, path);
 	dma_addr_t bdl_dma;
@@ -732,13 +732,13 @@ static int zxr_pcm_hw_free(struct snd_pcm_substream *substream)
 	mutex_lock(&chip->z.mutex);
-	zxr_pcm_format(chip, path, 0);
-	if (zxr_pcm_bdl(chip, path, &bdl_dma)) {
-		err = zxr_pcm_fence(chip, base);
+	z_pcm_format(chip, path, 0);
+	if (z_pcm_bdl(chip, path, &bdl_dma)) {
+		err = z_pcm_fence(chip, base);
 		if (err == -ETIMEDOUT)
-			zxr_retain_dma(chip, substream, path);
+			z_retain_dma(chip, substream, path);
 		else
-			zxr_pcm_free_bdl(chip, path);
+			z_pcm_free_bdl(chip, path);
 		if (!err && substream->stream == SNDRV_PCM_STREAM_CAPTURE &&
-		    !zxr_pcm_ready(chip, path) &&
+		    !z_pcm_ready(chip, path) &&
 		    (path != ZXR_PCM_MIC || !chip->z.mic_needs_setup))
-			err = zxr_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0);
+			err = z_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0);
 	}
@@ -747,3 +747,3 @@ static int zxr_pcm_hw_free(struct snd_pcm_substream *substream)
 		chip->zxr.optical_nonaudio = false;
-		if (!err && !zxr_pcm_ready(chip, path)) {
+		if (!err && !z_pcm_ready(chip, path)) {
 			err = creative_spdif_out_apply_locked(chip);
@@ -754,3 +754,3 @@ static int zxr_pcm_hw_free(struct snd_pcm_substream *substream)
 	}
-	if (!err && path == ZXR_PCM_PLAYBACK && !zxr_pcm_ready(chip, path))
+	if (!err && path == ZXR_PCM_PLAYBACK && !z_pcm_ready(chip, path))
 		err = creative_zxr_unbind_playback(chip);
@@ -761,3 +761,3 @@ static int zxr_pcm_hw_free(struct snd_pcm_substream *substream)
 
-static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
+static int z_pcm_prepare(struct snd_pcm_substream *substream)
 {
@@ -766,7 +766,7 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
-	unsigned int base = zxr_pcm_base(chip, path);
+	enum z_pcm_path path = z_pcm_path(substream);
+	unsigned int base = z_pcm_base(chip, path);
 	unsigned int tag = path == ZXR_PCM_MIC ? ZXR_CAPTURE_TAG :
 			   chip->playback_stream_tag;
-	unsigned int max_periods = zxr_bdl_max(substream);
+	unsigned int max_periods = z_bdl_max(substream);
 	unsigned int bdl_max = max_periods;
@@ -785,4 +785,4 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 	mutex_lock(&chip->z.mutex);
-	zxr_pcm_format(chip, path, 0);
-	err = zxr_card_ready(chip);
+	z_pcm_format(chip, path, 0);
+	err = z_card_ready(chip);
 	if (err)
@@ -823,3 +823,3 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 	}
-	err = zxr_pcm_fence(chip, base);
+	err = z_pcm_fence(chip, base);
 	if (err)
@@ -827,3 +827,3 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 
-	bdl = zxr_pcm_bdl(chip, path, &bdl_dma);
+	bdl = z_pcm_bdl(chip, path, &bdl_dma);
 	if (!bdl || !frame || runtime->periods < 2 ||
@@ -833,3 +833,3 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 	    bytes != period * runtime->periods ||
-	    zxr_bdl_entries(period, runtime->periods, runtime->dma_addr,
+	    z_bdl_entries(period, runtime->periods, runtime->dma_addr,
 			    bdl_max) > bdl_max) {
@@ -870,3 +870,3 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 			substream->pcm->device == p->passthrough_pcm;
-		zxr_pcm_format(chip, path, format);
+		z_pcm_format(chip, path, format);
 		err = creative_spdif_out_apply_locked(chip);
@@ -880,4 +880,4 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 			err = creative_zxr_prepare_wuh(chip);
-		err = err ?: zxr_adc_verb(chip, path, AC_VERB_SET_STREAM_FORMAT, format);
-		err = err ?: zxr_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID,
+		err = err ?: z_adc_verb(chip, path, AC_VERB_SET_STREAM_FORMAT, format);
+		err = err ?: z_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID,
 					 tag << 4);
@@ -886,3 +886,3 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 		err = creative_zxr_prepare_capture(chip, tag << 4);
-		if (err && zxr_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0))
+		if (err && z_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0))
 			dev_warn_ratelimited(chip->dev,
@@ -892,3 +892,3 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 	if (err && path == ZXR_PCM_WUH &&
-	    zxr_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0))
+	    z_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0))
 		dev_warn_ratelimited(chip->dev,
@@ -897,3 +897,3 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
 	if (!err && path != ZXR_PCM_OPTICAL)
-		zxr_pcm_format(chip, path, format);
+		z_pcm_format(chip, path, format);
 	/* Speaker Config follows a stream that is still playing 1.5 s later,
@@ -912,3 +912,3 @@ out:
 
-static int zxr_pcm_trigger(struct snd_pcm_substream *substream, int cmd)
+static int z_pcm_trigger(struct snd_pcm_substream *substream, int cmd)
 {
@@ -916,5 +916,5 @@ static int zxr_pcm_trigger(struct snd_pcm_substream *substream, int cmd)
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
-	unsigned int base = zxr_pcm_base(chip, path);
-	u16 *configured = zxr_pcm_configured(chip, path);
+	enum z_pcm_path path = z_pcm_path(substream);
+	unsigned int base = z_pcm_base(chip, path);
+	u16 *configured = z_pcm_configured(chip, path);
 	unsigned long flags;
@@ -925,3 +925,3 @@ static int zxr_pcm_trigger(struct snd_pcm_substream *substream, int cmd)
 		spin_lock_irqsave(&chip->z.start_lock, flags);
-		err = zxr_pcm_ready(chip, path);
+		err = z_pcm_ready(chip, path);
 		if (!err) {
@@ -939,3 +939,3 @@ static int zxr_pcm_trigger(struct snd_pcm_substream *substream, int cmd)
 		if (!READ_ONCE(chip->suspended) && !READ_ONCE(chip->card_gone) &&
-		    !zxr_stop_sd(chip, base)) {
+		    !z_stop_sd(chip, base)) {
 			dev_warn_ratelimited(chip->dev,
@@ -951,6 +951,6 @@ static int zxr_pcm_trigger(struct snd_pcm_substream *substream, int cmd)
 
-static snd_pcm_uframes_t zxr_pcm_pointer(struct snd_pcm_substream *substream)
+static snd_pcm_uframes_t z_pcm_pointer(struct snd_pcm_substream *substream)
 {
 	struct creative_chip *chip = snd_pcm_substream_chip(substream);
-	unsigned int base = zxr_pcm_base(chip, zxr_pcm_path(substream));
+	unsigned int base = z_pcm_base(chip, z_pcm_path(substream));
 	unsigned int pos;
@@ -965,13 +965,13 @@ static snd_pcm_uframes_t zxr_pcm_pointer(struct snd_pcm_substream *substream)
 
-static const struct snd_pcm_ops zxr_pcm_ops = {
-	.open = zxr_pcm_open,
-	.close = zxr_pcm_close,
-	.hw_params = zxr_pcm_hw_params,
-	.hw_free = zxr_pcm_hw_free,
-	.prepare = zxr_pcm_prepare,
-	.trigger = zxr_pcm_trigger,
-	.pointer = zxr_pcm_pointer,
+static const struct snd_pcm_ops z_pcm_ops = {
+	.open = z_pcm_open,
+	.close = z_pcm_close,
+	.hw_params = z_pcm_hw_params,
+	.hw_free = z_pcm_hw_free,
+	.prepare = z_pcm_prepare,
+	.trigger = z_pcm_trigger,
+	.pointer = z_pcm_pointer,
 };
 
-static void zxr_wuh_pcm_free(struct snd_pcm *pcm)
+static void z_wuh_pcm_free(struct snd_pcm *pcm)
 {
@@ -983,3 +983,3 @@ static void zxr_wuh_pcm_free(struct snd_pcm *pcm)
 
-static void zxr_wuh_pcm_init(struct creative_chip *chip)
+static void z_wuh_pcm_init(struct creative_chip *chip)
 {
@@ -1005,7 +1005,7 @@ static void zxr_wuh_pcm_init(struct creative_chip *chip)
 	pcm->private_data = chip;
-	pcm->private_free = zxr_wuh_pcm_free;
+	pcm->private_free = z_wuh_pcm_free;
 	creative_pcm_track(chip, pcm);
-	snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_CAPTURE, &zxr_pcm_ops);
+	snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_CAPTURE, &z_pcm_ops);
 	err = snd_pcm_add_chmap_ctls(pcm, SNDRV_PCM_STREAM_CAPTURE,
-				     zxr_chmaps, p->wuh_6ch ? 6 : 2, 0, NULL);
+				     z_chmaps, p->wuh_6ch ? 6 : 2, 0, NULL);
 	if (err < 0)
@@ -1040,5 +1040,5 @@ int z_pcm_init_base(struct creative_chip *chip)
 	creative_pcm_track(chip, pcm);
-	snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_PLAYBACK, &zxr_pcm_ops);
+	snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_PLAYBACK, &z_pcm_ops);
 	if (p->pcm0_capture)
-		snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_CAPTURE, &zxr_pcm_ops);
+		snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_CAPTURE, &z_pcm_ops);
 	snd_pcm_lib_preallocate_pages_for_all(pcm, SNDRV_DMA_TYPE_DEV, chip->dev,
@@ -1047,3 +1047,3 @@ int z_pcm_init_base(struct creative_chip *chip)
 		err = snd_pcm_add_chmap_ctls(pcm, SNDRV_PCM_STREAM_PLAYBACK,
-					     zxr_chmaps, p->pcm0_channels, 0,
+					     z_chmaps, p->pcm0_channels, 0,
 					     NULL);
diff --git a/cards/z/z_seq.c b/cards/z/z_seq.c
index 3f4af78..2c4da5a 100644
--- a/cards/z/z_seq.c
+++ b/cards/z/z_seq.c
@@ -35,5 +35,5 @@ static void zxr_bar2_init(struct creative_chip *chip)
 
-static int zxr_chip_status(struct creative_chip *chip, u32 *status)
+static int z_chip_status(struct creative_chip *chip, u32 *status)
 {
-	return zxr_read(chip, Z_MAIN_CAD, WIDGET_CHIP_CTRL,
+	return z_read(chip, Z_MAIN_CAD, WIDGET_CHIP_CTRL,
 			VENDOR_CHIPIO_STATUS, 0, status);
@@ -41,3 +41,3 @@ static int zxr_chip_status(struct creative_chip *chip, u32 *status)
 
-static int zxr_param(struct creative_chip *chip, u8 id, u8 val)
+static int z_param(struct creative_chip *chip, u8 id, u8 val)
 {
@@ -47,6 +47,6 @@ static int zxr_param(struct creative_chip *chip, u8 id, u8 val)
 	if (id < 32 && val < 8)
-		return zxr_chip_verb(chip, VENDOR_CHIPIO_PARAM_SET,
+		return z_chip_verb(chip, VENDOR_CHIPIO_PARAM_SET,
 				     (val << 5) | id);
 
-	err = read_poll_timeout(zxr_chip_status, io_err, io_err || !status,
+	err = read_poll_timeout(z_chip_status, io_err, io_err || !status,
 				1000, 100000, false, chip, &status);
@@ -54,16 +54,16 @@ static int zxr_param(struct creative_chip *chip, u8 id, u8 val)
 		return err ?: io_err;
-	err = zxr_chip_verb(chip, VENDOR_CHIPIO_PARAM_EX_ID_SET, id);
+	err = z_chip_verb(chip, VENDOR_CHIPIO_PARAM_EX_ID_SET, id);
 	if (err)
 		return err;
-	return zxr_chip_verb(chip, VENDOR_CHIPIO_PARAM_EX_VALUE_SET, val);
+	return z_chip_verb(chip, VENDOR_CHIPIO_PARAM_EX_VALUE_SET, val);
 }
 
-static int zxr_rate(struct creative_chip *chip, u8 connection, u8 rate)
+static int z_rate(struct creative_chip *chip, u8 connection, u8 rate)
 {
-	int err = zxr_param(chip, CONTROL_PARAM_CONN_POINT_ID, connection);
+	int err = z_param(chip, CONTROL_PARAM_CONN_POINT_ID, connection);
 
-	return err ?: zxr_param(chip, CONTROL_PARAM_CONN_POINT_SR, rate);
+	return err ?: z_param(chip, CONTROL_PARAM_CONN_POINT_SR, rate);
 }
 
-static int zxr_8051_write(struct creative_chip *chip, u16 addr,
+static int z_8051_write(struct creative_chip *chip, u16 addr,
 			  u16 write_verb, u8 value)
@@ -72,15 +72,15 @@ static int zxr_8051_write(struct creative_chip *chip, u16 addr,
 
-	err = zxr_chip_verb(chip, VENDOR_CHIPIO_8051_ADDRESS_LOW, addr & 0xff);
+	err = z_chip_verb(chip, VENDOR_CHIPIO_8051_ADDRESS_LOW, addr & 0xff);
 	if (!err)
-		err = zxr_chip_verb(chip, VENDOR_CHIPIO_8051_ADDRESS_HIGH,
+		err = z_chip_verb(chip, VENDOR_CHIPIO_8051_ADDRESS_HIGH,
 				    addr >> 8);
-	return err ?: zxr_chip_verb(chip, write_verb, value);
+	return err ?: z_chip_verb(chip, write_verb, value);
 }
 
-static int zxr_pll(struct creative_chip *chip, u8 reg, u8 val)
+static int z_pll(struct creative_chip *chip, u8 reg, u8 val)
 {
-	return zxr_8051_write(chip, reg, VENDOR_CHIPIO_PLL_PMU_WRITE, val);
+	return z_8051_write(chip, reg, VENDOR_CHIPIO_PLL_PMU_WRITE, val);
 }
 
-static int zxr_set_output_pin(struct creative_chip *chip, u8 nid, u16 mode)
+static int z_set_output_pin(struct creative_chip *chip, u8 nid, u16 mode)
 {
@@ -89,4 +89,4 @@ static int zxr_set_output_pin(struct creative_chip *chip, u8 nid, u16 mode)
 
-	err = zxr_write(chip, nid, AC_VERB_SET_PIN_WIDGET_CONTROL, mode);
-	err = err ?: zxr_read(chip, Z_MAIN_CAD, nid,
+	err = z_write(chip, nid, AC_VERB_SET_PIN_WIDGET_CONTROL, mode);
+	err = err ?: z_read(chip, Z_MAIN_CAD, nid,
 			      AC_VERB_GET_PIN_WIDGET_CONTROL, 0, &ctl);
@@ -98,3 +98,3 @@ static int zxr_set_output_pin(struct creative_chip *chip, u8 nid, u16 mode)
 /* ca0132_init_verbs0/1 as used by QUIRK_ZXR, before the firmware. */
-static int zxr_init_verbs(struct creative_chip *chip)
+static int z_init_verbs(struct creative_chip *chip)
 {
@@ -121,3 +121,3 @@ static int zxr_init_verbs(struct creative_chip *chip)
 	for (i = 0; i < ARRAY_SIZE(init); i++) {
-		err = zxr_chip_verb(chip, init[i].verb, init[i].value);
+		err = z_chip_verb(chip, init[i].verb, init[i].value);
 		if (err)
@@ -136,3 +136,3 @@ static int zxr_init_verbs(struct creative_chip *chip)
  */
-static int zxr_set_clocks(struct creative_chip *chip)
+static int z_set_clocks(struct creative_chip *chip)
 {
@@ -156,6 +156,6 @@ static int zxr_set_clocks(struct creative_chip *chip)
 	/* Keep the ASI routing set by the driver (zxr_pre_dsp_setup). */
-	err = zxr_8051_write(chip, 0xfa92, VENDOR_CHIPIO_8051_DATA_WRITE, 0x22);
-	err = err ?: zxr_pll(chip, 0x51, 0x98);
-	err = err ?: zxr_chip_verb(chip, 0x725, 0x82);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_ASI, 3);
+	err = z_8051_write(chip, 0xfa92, VENDOR_CHIPIO_8051_DATA_WRITE, 0x22);
+	err = err ?: z_pll(chip, 0x51, 0x98);
+	err = err ?: z_chip_verb(chip, 0x725, 0x82);
+	err = err ?: z_param(chip, CONTROL_PARAM_ASI, 3);
 	err = err ?: creative_dsp_chipio_write(chip, 0x18902c, 0);
@@ -169,3 +169,3 @@ static int zxr_set_clocks(struct creative_chip *chip)
 	for (i = 0; i < ARRAY_SIZE(pll); i++) {
-		err = zxr_pll(chip, pll[i].reg, pll[i].value);
+		err = z_pll(chip, pll[i].reg, pll[i].value);
 		if (err)
@@ -354,10 +354,10 @@ int z_send_type_verbs(struct creative_chip *chip,
 
-static int zxr_stream(struct creative_chip *chip, u8 id, bool on)
+static int z_stream(struct creative_chip *chip, u8 id, bool on)
 {
-	int err = zxr_param(chip, CONTROL_PARAM_STREAM_ID, id);
+	int err = z_param(chip, CONTROL_PARAM_STREAM_ID, id);
 
-	return err ?: zxr_param(chip, CONTROL_PARAM_STREAM_CONTROL, on);
+	return err ?: z_param(chip, CONTROL_PARAM_STREAM_CONTROL, on);
 }
 
-static int zxr_scp(struct creative_chip *chip, u8 module, u8 request, u32 value)
+static int z_scp(struct creative_chip *chip, u8 module, u8 request, u32 value)
 {
@@ -391,3 +391,3 @@ static int zxr_scp(struct creative_chip *chip, u8 module, u8 request, u32 value)
 
-static u32 zxr_monitor_value(const struct creative_chip *chip)
+static u32 z_monitor_value(const struct creative_chip *chip)
 {
@@ -398,9 +398,9 @@ static u32 zxr_monitor_value(const struct creative_chip *chip)
 
-static int zxr_monitor_write(struct creative_chip *chip, bool active)
+static int z_monitor_write(struct creative_chip *chip, bool active)
 {
-	u32 value = active ? zxr_monitor_value(chip) : Z_MONITOR_OFF;
+	u32 value = active ? z_monitor_value(chip) : Z_MONITOR_OFF;
 	int err;
 
-	err = zxr_scp(chip, 0x37, 0x08, value);
-	return err ?: zxr_scp(chip, 0x37, 0x10, value);
+	err = z_scp(chip, 0x37, 0x08, value);
+	return err ?: z_scp(chip, 0x37, 0x10, value);
 }
@@ -408,3 +408,3 @@ static int zxr_monitor_write(struct creative_chip *chip, bool active)
 /* Under zxr_mutex. Direct Stereo bypasses the DSP, so it never monitors. */
-static int zxr_monitor_apply(struct creative_chip *chip, bool requested)
+static int z_monitor_apply(struct creative_chip *chip, bool requested)
 {
@@ -417,6 +417,6 @@ static int zxr_monitor_apply(struct creative_chip *chip, bool requested)
 	active = requested && chip->z.output != ZXR_DIRECT;
-	err = zxr_monitor_write(chip, active);
+	err = z_monitor_write(chip, active);
 	if (err) {
 		/* Do not leave one of the pair on after a failed set. */
-		zxr_monitor_write(chip, false);
+		z_monitor_write(chip, false);
 		chip->z.monitor_active = false;
@@ -434,3 +434,3 @@ static int zxr_monitor_apply(struct creative_chip *chip, bool requested)
  */
-static void zxr_monitor_sync(struct creative_chip *chip)
+static void z_monitor_sync(struct creative_chip *chip)
 {
@@ -442,3 +442,3 @@ static void zxr_monitor_sync(struct creative_chip *chip)
 		return;
-	err = zxr_monitor_apply(chip, chip->z.monitor);
+	err = z_monitor_apply(chip, chip->z.monitor);
 	if (!err)
@@ -461,3 +461,3 @@ void creative_zxr_monitor_sync(struct creative_chip *chip)
 	mutex_lock(&chip->z.mutex);
-	zxr_monitor_sync(chip);
+	z_monitor_sync(chip);
 	mutex_unlock(&chip->z.mutex);
@@ -465,6 +465,6 @@ void creative_zxr_monitor_sync(struct creative_chip *chip)
 
-static int zxr_effect_scp(struct creative_chip *chip, u8 module, u8 request,
+static int z_effect_scp(struct creative_chip *chip, u8 module, u8 request,
 			  u32 value)
 {
-	int err = zxr_scp(chip, module, request, value);
+	int err = z_scp(chip, module, request, value);
 
@@ -475,3 +475,3 @@ static int zxr_effect_scp(struct creative_chip *chip, u8 module, u8 request,
 
-static int zxr_speaker_mute(struct creative_chip *chip, bool muted)
+static int z_speaker_mute(struct creative_chip *chip, bool muted)
 {
@@ -486,3 +486,3 @@ static int zxr_speaker_mute(struct creative_chip *chip, bool muted)
 			usleep_range(10000, 11000);
-		err = zxr_effect_scp(chip, 0x96, 0x3a, target);
+		err = z_effect_scp(chip, 0x96, 0x3a, target);
 		err = err ?: creative_dsp_out_mute_get(chip, &mute);
@@ -501,3 +501,3 @@ failed:
 
-static void zxr_read_infx_status(struct creative_chip *chip, u32 value)
+static void z_read_infx_status(struct creative_chip *chip, u32 value)
 {
@@ -522,3 +522,3 @@ static void zxr_read_infx_status(struct creative_chip *chip, u32 value)
 
-static int zxr_enable_infx(struct creative_chip *chip, bool focus, bool restart)
+static int z_enable_infx(struct creative_chip *chip, bool focus, bool restart)
 {
@@ -528,18 +528,18 @@ static int zxr_enable_infx(struct creative_chip *chip, bool focus, bool restart)
 	/* Focus selects the two-channel voice route observed on the ZxR. */
-	err = zxr_stream(chip, 0x03, false);
-	err = err ?: zxr_stream(chip, 0x04, false);
+	err = z_stream(chip, 0x03, false);
+	err = err ?: z_stream(chip, 0x04, false);
 	if (restart) {
 		/* Windows stops the voice processor when changing the mic mode. */
-		err = err ?: zxr_param(chip, CONTROL_PARAM_VIP_SOURCE, 0);
-		err = err ?: zxr_scp(chip, 0x80, 0x05, 0);
+		err = err ?: z_param(chip, CONTROL_PARAM_VIP_SOURCE, 0);
+		err = err ?: z_scp(chip, 0x80, 0x05, 0);
 		if (!err)
-			zxr_read_infx_status(chip, 0);
+			z_read_infx_status(chip, 0);
 	}
-	err = err ?: zxr_rate(chip, 0x03, 0x04); /* MICIN1, SR 16 kHz */
-	err = err ?: zxr_rate(chip, 0x0c, 0x04); /* MICOUT1, SR 16 kHz */
-	err = err ?: zxr_scp(chip, 0x80, 0x00, focus ? 0x40000000 : enabled);
-	err = err ?: zxr_scp(chip, 0x80, 0x05, enabled);
+	err = err ?: z_rate(chip, 0x03, 0x04); /* MICIN1, SR 16 kHz */
+	err = err ?: z_rate(chip, 0x0c, 0x04); /* MICOUT1, SR 16 kHz */
+	err = err ?: z_scp(chip, 0x80, 0x00, focus ? 0x40000000 : enabled);
+	err = err ?: z_scp(chip, 0x80, 0x05, enabled);
 	if (!err)
-		zxr_read_infx_status(chip, enabled);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_VIP_SOURCE, 1);
+		z_read_infx_status(chip, enabled);
+	err = err ?: z_param(chip, CONTROL_PARAM_VIP_SOURCE, 1);
 	if (err)
@@ -548,9 +548,9 @@ static int zxr_enable_infx(struct creative_chip *chip, bool focus, bool restart)
 	msleep(60);
-	err = zxr_stream(chip, 0x03, true);
-	return err ?: zxr_stream(chip, 0x04, true);
+	err = z_stream(chip, 0x03, true);
+	return err ?: z_stream(chip, 0x04, true);
 }
 
-static int zxr_read_power(struct creative_chip *chip, u8 nid, u32 *state)
+static int z_read_power(struct creative_chip *chip, u8 nid, u32 *state)
 {
-	return zxr_read(chip, Z_MAIN_CAD, nid, AC_VERB_GET_POWER_STATE, 0,
+	return z_read(chip, Z_MAIN_CAD, nid, AC_VERB_GET_POWER_STATE, 0,
 			state);
@@ -558,3 +558,3 @@ static int zxr_read_power(struct creative_chip *chip, u8 nid, u32 *state)
 
-static bool zxr_power_is_d0(u32 state)
+static bool z_power_is_d0(u32 state)
 {
@@ -563,8 +563,8 @@ static bool zxr_power_is_d0(u32 state)
 
-static bool zxr_diag_chipio_read(struct creative_chip *chip, const char *stage,
+static bool z_diag_chipio_read(struct creative_chip *chip, const char *stage,
 				 u32 addr, u32 *value);
-static void zxr_log_stream_routes(struct creative_chip *chip, const char *stage,
+static void z_log_stream_routes(struct creative_chip *chip, const char *stage,
 				  u8 stream);
 
-static int zxr_log_codec_power(struct creative_chip *chip, const char *stage,
+static int z_log_codec_power(struct creative_chip *chip, const char *stage,
 			       bool require_d0)
@@ -577,3 +577,3 @@ static int zxr_log_codec_power(struct creative_chip *chip, const char *stage,
 	for (i = 0; i < ARRAY_SIZE(nids); i++) {
-		err = zxr_read_power(chip, nids[i], &state);
+		err = z_read_power(chip, nids[i], &state);
 		if (err) {
@@ -585,3 +585,3 @@ static int zxr_log_codec_power(struct creative_chip *chip, const char *stage,
 		}
-		if (require_d0 && !zxr_power_is_d0(state)) {
+		if (require_d0 && !z_power_is_d0(state)) {
 			dev_warn_ratelimited(chip->dev,
@@ -601,6 +601,6 @@ static int zxr_log_codec_power(struct creative_chip *chip, const char *stage,
 
-static int zxr_set_capture(struct creative_chip *chip, const u8 volume[2],
+static int z_set_capture(struct creative_chip *chip, const u8 volume[2],
 			   bool enabled);
-static int zxr_set_mic_boost(struct creative_chip *chip, u8 boost);
-static void zxr_monitor_sync(struct creative_chip *chip);
+static int z_set_mic_boost(struct creative_chip *chip, u8 boost);
+static void z_monitor_sync(struct creative_chip *chip);
 
@@ -634,5 +634,5 @@ int creative_zxr_prepare_capture(struct creative_chip *chip, u8 binding)
 	lockdep_assert_held(&chip->z.mutex);
-	err = zxr_log_codec_power(chip, "capture-prepare", true);
+	err = z_log_codec_power(chip, "capture-prepare", true);
 	if (!err && chip->z.boost_dirty) {
-		err = zxr_set_mic_boost(chip, chip->z.mic_boost);
+		err = z_set_mic_boost(chip, chip->z.mic_boost);
 		chip->z.boost_dirty = !!err;
@@ -640,3 +640,3 @@ int creative_zxr_prepare_capture(struct creative_chip *chip, u8 binding)
 	if (!err && chip->z.capture_primed && chip->z.capture_dirty) {
-		err = zxr_set_capture(chip, chip->z.capture_volume,
+		err = z_set_capture(chip, chip->z.capture_volume,
 				      chip->z.capture_enabled);
@@ -644,3 +644,3 @@ int creative_zxr_prepare_capture(struct creative_chip *chip, u8 binding)
 	}
-	err = err ?: zxr_apply_infx(chip, &chip->z.infx_requested, binding);
+	err = err ?: z_apply_infx(chip, &chip->z.infx_requested, binding);
 	if (err)
@@ -648,3 +648,3 @@ int creative_zxr_prepare_capture(struct creative_chip *chip, u8 binding)
 	/* InFX can rebuild the mic route: re-assert the monitor loopbacks. */
-	zxr_monitor_sync(chip);
+	z_monitor_sync(chip);
 
@@ -652,5 +652,5 @@ int creative_zxr_prepare_capture(struct creative_chip *chip, u8 binding)
 	if (!chip->z.capture_primed) {
-		err = zxr_set_capture(chip, chip->z.capture_volume, false);
+		err = z_set_capture(chip, chip->z.capture_volume, false);
 		if (!err && chip->z.capture_enabled)
-			err = zxr_set_capture(chip, chip->z.capture_volume, true);
+			err = z_set_capture(chip, chip->z.capture_volume, true);
 		chip->z.capture_dirty = !!err;
@@ -688,3 +688,3 @@ int creative_zxr_prepare_capture(struct creative_chip *chip, u8 binding)
 	for (i = 0; i < ARRAY_SIZE(reads); i++) {
-		err = zxr_read(chip, Z_MAIN_CAD, reads[i].nid, reads[i].verb,
+		err = z_read(chip, Z_MAIN_CAD, reads[i].nid, reads[i].verb,
 			       reads[i].param, &value);
@@ -715,3 +715,3 @@ int creative_zxr_prepare_capture(struct creative_chip *chip, u8 binding)
 
-static int zxr_wake_codec_node(struct creative_chip *chip, u8 cad, u8 nid,
+static int z_wake_codec_node(struct creative_chip *chip, u8 cad, u8 nid,
 			       ktime_t deadline, bool *stayed_asleep)
@@ -726,3 +726,3 @@ static int zxr_wake_codec_node(struct creative_chip *chip, u8 cad, u8 nid,
 
-	err = zxr_read(chip, cad, nid, AC_VERB_GET_POWER_STATE, 0, &state);
+	err = z_read(chip, cad, nid, AC_VERB_GET_POWER_STATE, 0, &state);
 	if (err && !dbpro)
@@ -731,3 +731,3 @@ static int zxr_wake_codec_node(struct creative_chip *chip, u8 cad, u8 nid,
 				     cad, nid);
-	if (!err && zxr_power_is_d0(state))
+	if (!err && z_power_is_d0(state))
 		return 0;
@@ -745,3 +745,3 @@ static int zxr_wake_codec_node(struct creative_chip *chip, u8 cad, u8 nid,
 				nid, err);
-		io_err = zxr_read(chip, cad, nid, AC_VERB_SET_POWER_STATE,
+		io_err = z_read(chip, cad, nid, AC_VERB_SET_POWER_STATE,
 				  AC_PWRST_D0, &state);
@@ -764,4 +764,4 @@ static int zxr_wake_codec_node(struct creative_chip *chip, u8 cad, u8 nid,
 	}
-	err = read_poll_timeout(zxr_read, io_err,
-				io_err || zxr_power_is_d0(state),
+	err = read_poll_timeout(z_read, io_err,
+				io_err || z_power_is_d0(state),
 				interval, timeout, false, chip, cad, nid,
@@ -785,3 +785,3 @@ timeout:
 
-static int zxr_wake_mic(struct creative_chip *chip, bool *stayed_asleep)
+static int z_wake_mic(struct creative_chip *chip, bool *stayed_asleep)
 {
@@ -792,6 +792,6 @@ static int zxr_wake_mic(struct creative_chip *chip, bool *stayed_asleep)
 		return -EOPNOTSUPP;
-	err = zxr_wake_codec_node(chip, hw->main_cad,
+	err = z_wake_codec_node(chip, hw->main_cad,
 				  z_pin_hw(chip, Z_SEQ_MIC_PIN), 0, stayed_asleep);
 
-	return err ?: zxr_wake_codec_node(chip, hw->main_cad,
+	return err ?: z_wake_codec_node(chip, hw->main_cad,
 					 z_pin_hw(chip, Z_SEQ_ADC), 0, stayed_asleep);
@@ -799,8 +799,8 @@ static int zxr_wake_mic(struct creative_chip *chip, bool *stayed_asleep)
 
-static int zxr_require_group_d0(struct creative_chip *chip)
+static int z_require_group_d0(struct creative_chip *chip)
 {
 	u32 state;
-	int err = zxr_read_power(chip, 1, &state);
+	int err = z_read_power(chip, 1, &state);
 
-	if (err || !zxr_power_is_d0(state))
+	if (err || !z_power_is_d0(state))
 		return dev_err_probe(chip->dev, err ?: -EIO,
@@ -810,3 +810,3 @@ static int zxr_require_group_d0(struct creative_chip *chip)
 
-static int zxr_wake_codec(struct creative_chip *chip)
+static int z_wake_codec(struct creative_chip *chip)
 {
@@ -814,4 +814,4 @@ static int zxr_wake_codec(struct creative_chip *chip)
 
-	zxr_log_codec_power(chip, "before-d0", false);
-	err = zxr_write(chip, 1, AC_VERB_SET_POWER_STATE, AC_PWRST_D0);
+	z_log_codec_power(chip, "before-d0", false);
+	err = z_write(chip, 1, AC_VERB_SET_POWER_STATE, AC_PWRST_D0);
 	if (err)
@@ -839,5 +839,5 @@ int creative_zxr_prepare_wuh(struct creative_chip *chip)
 	/* Windows wakes the internal input pin before its converter. */
-	err = zxr_wake_codec_node(chip, hw->main_cad,
+	err = z_wake_codec_node(chip, hw->main_cad,
 				  z_pin_hw(chip, Z_SEQ_WUH_PIN), 0, NULL);
-	err = err ?: zxr_wake_codec_node(chip, hw->main_cad,
+	err = err ?: z_wake_codec_node(chip, hw->main_cad,
 					 z_pin_hw(chip, Z_SEQ_WUH_ADC), 0, NULL);
@@ -847,10 +847,10 @@ int creative_zxr_prepare_wuh(struct creative_chip *chip)
 	chip->z.wuh_pin_touched = true;
-	err = zxr_write(chip, z_pin_hw(chip, Z_SEQ_WUH_PIN), AC_VERB_SET_PIN_WIDGET_CONTROL,
+	err = z_write(chip, z_pin_hw(chip, Z_SEQ_WUH_PIN), AC_VERB_SET_PIN_WIDGET_CONTROL,
 			AC_PINCTL_IN_EN);
 	/* The ZxR Windows trace and ca0132 select source 2.0 at 48 kHz. */
-	err = err ?: zxr_rate(chip, z_stream_hw(chip, Z_SEQ_WUH_CONN), Z_SR_48);
-	return err ?: zxr_scp(chip, 0x31, 0x00, 0x40000000);
+	err = err ?: z_rate(chip, z_stream_hw(chip, Z_SEQ_WUH_CONN), Z_SR_48);
+	return err ?: z_scp(chip, 0x31, 0x00, 0x40000000);
 }
 
-static void zxr_release_wuh(struct creative_chip *chip)
+static void z_release_wuh(struct creative_chip *chip)
 {
@@ -862,4 +862,4 @@ static void zxr_release_wuh(struct creative_chip *chip)
 
-	detach = zxr_write(chip, z_pin_hw(chip, Z_SEQ_WUH_ADC), AC_VERB_SET_CHANNEL_STREAMID, 0);
-	pin_off = zxr_write(chip, z_pin_hw(chip, Z_SEQ_WUH_PIN), AC_VERB_SET_PIN_WIDGET_CONTROL, 0);
+	detach = z_write(chip, z_pin_hw(chip, Z_SEQ_WUH_ADC), AC_VERB_SET_CHANNEL_STREAMID, 0);
+	pin_off = z_write(chip, z_pin_hw(chip, Z_SEQ_WUH_PIN), AC_VERB_SET_PIN_WIDGET_CONTROL, 0);
 	if (detach || pin_off)
@@ -869,3 +869,3 @@ static void zxr_release_wuh(struct creative_chip *chip)
 
-static void zxr_log_mic_state(struct creative_chip *chip, const char *stage)
+static void z_log_mic_state(struct creative_chip *chip, const char *stage)
 {
@@ -876,3 +876,3 @@ static void zxr_log_mic_state(struct creative_chip *chip, const char *stage)
 		return;
-	if (zxr_diag_chipio_read(chip, stage, DSPDMAC_CHNLSTART_INST_OFFSET, &word)) {
+	if (z_diag_chipio_read(chip, stage, DSPDMAC_CHNLSTART_INST_OFFSET, &word)) {
 		channels = word & DSPDMAC_CHNLSTART_EN_MASK;
@@ -881,3 +881,3 @@ static void zxr_log_mic_state(struct creative_chip *chip, const char *stage)
 	}
-	if (zxr_diag_chipio_read(chip, stage, DSPDMAC_ACTIVE_INST_OFFSET, &word)) {
+	if (z_diag_chipio_read(chip, stage, DSPDMAC_ACTIVE_INST_OFFSET, &word)) {
 		aar = FIELD_GET(DSPDMAC_ACTIVE_AAR_MASK, word);
@@ -890,3 +890,3 @@ static void zxr_log_mic_state(struct creative_chip *chip, const char *stage)
 		if ((channels & BIT(i)) &&
-		    zxr_diag_chipio_read(chip, stage, DSPDMAC_AUDCHSEL_INST_OFFSET(i), &word))
+		    z_diag_chipio_read(chip, stage, DSPDMAC_AUDCHSEL_INST_OFFSET(i), &word))
 			dev_info(chip->dev, "ZxR diag %s dma channel=%u audchsel=0x%08x\n",
@@ -895,7 +895,7 @@ static void zxr_log_mic_state(struct creative_chip *chip, const char *stage)
 
-	zxr_log_stream_routes(chip, stage, 0x03);
-	zxr_log_stream_routes(chip, stage, 0x04);
+	z_log_stream_routes(chip, stage, 0x03);
+	z_log_stream_routes(chip, stage, 0x04);
 }
 
-static int zxr_set_mic_boost(struct creative_chip *chip, u8 boost)
+static int z_set_mic_boost(struct creative_chip *chip, u8 boost)
 {
@@ -904,5 +904,5 @@ static int zxr_set_mic_boost(struct creative_chip *chip, u8 boost)
 	/* Match the two input amp writes from the ZxR Windows driver. */
-	err = zxr_write(chip, z_pin_hw(chip, Z_SEQ_MIC_PIN), AC_VERB_SET_AMP_GAIN_MUTE,
+	err = z_write(chip, z_pin_hw(chip, Z_SEQ_MIC_PIN), AC_VERB_SET_AMP_GAIN_MUTE,
 			AC_AMP_SET_INPUT | AC_AMP_SET_LEFT | boost);
-	return err ?: zxr_write(chip, z_pin_hw(chip, Z_SEQ_MIC_PIN), AC_VERB_SET_AMP_GAIN_MUTE,
+	return err ?: z_write(chip, z_pin_hw(chip, Z_SEQ_MIC_PIN), AC_VERB_SET_AMP_GAIN_MUTE,
 				AC_AMP_SET_INPUT | AC_AMP_SET_RIGHT | boost);
@@ -910,3 +910,3 @@ static int zxr_set_mic_boost(struct creative_chip *chip, u8 boost)
 
-static int zxr_set_capture(struct creative_chip *chip, const u8 volume[2],
+static int z_set_capture(struct creative_chip *chip, const u8 volume[2],
 			   bool enabled)
@@ -919,11 +919,11 @@ static int zxr_set_capture(struct creative_chip *chip, const u8 volume[2],
 	/* Windows clears fractional gain before programming each channel. */
-	err = zxr_write(chip, z_pin_hw(chip, Z_SEQ_ADC), 0x797, 0);
-	err = err ?: zxr_write(chip, z_pin_hw(chip, Z_SEQ_ADC), AC_VERB_SET_AMP_GAIN_MUTE,
+	err = z_write(chip, z_pin_hw(chip, Z_SEQ_ADC), 0x797, 0);
+	err = err ?: z_write(chip, z_pin_hw(chip, Z_SEQ_ADC), AC_VERB_SET_AMP_GAIN_MUTE,
 			       adc | AC_AMP_SET_LEFT | volume[0]);
-	err = err ?: zxr_write(chip, z_pin_hw(chip, Z_SEQ_ADC), 0x798, 0);
-	err = err ?: zxr_write(chip, z_pin_hw(chip, Z_SEQ_ADC), AC_VERB_SET_AMP_GAIN_MUTE,
+	err = err ?: z_write(chip, z_pin_hw(chip, Z_SEQ_ADC), 0x798, 0);
+	err = err ?: z_write(chip, z_pin_hw(chip, Z_SEQ_ADC), AC_VERB_SET_AMP_GAIN_MUTE,
 			       adc | AC_AMP_SET_RIGHT | volume[1]);
-	err = err ?: zxr_scp(chip, 0x37, 0x01, 0); /* DSP unmute */
-	err = err ?: zxr_scp(chip, 0x37, 0x02, left);
-	return err ?: zxr_scp(chip, 0x37, 0x03, right);
+	err = err ?: z_scp(chip, 0x37, 0x01, 0); /* DSP unmute */
+	err = err ?: z_scp(chip, 0x37, 0x02, left);
+	return err ?: z_scp(chip, 0x37, 0x03, right);
 }
@@ -942,3 +942,3 @@ static int zxr_set_capture(struct creative_chip *chip, const u8 volume[2],
  */
-static int zxr_set_mic1_direct(struct creative_chip *chip)
+static int z_set_mic1_direct(struct creative_chip *chip)
 {
@@ -946,8 +946,8 @@ static int zxr_set_mic1_direct(struct creative_chip *chip)
 
-	err = zxr_rate(chip, 0x03, Z_SR_96); /* MICIN1 */
-	err = err ?: zxr_rate(chip, 0x0c, Z_SR_96); /* MICOUT1 */
-	return err ?: zxr_scp(chip, 0x80, 0x00, 0x40400000);
+	err = z_rate(chip, 0x03, Z_SR_96); /* MICIN1 */
+	err = err ?: z_rate(chip, 0x0c, Z_SR_96); /* MICOUT1 */
+	return err ?: z_scp(chip, 0x80, 0x00, 0x40400000);
 }
 
-static int zxr_setup_mic(struct creative_chip *chip)
+static int z_setup_mic(struct creative_chip *chip)
 {
@@ -957,12 +957,12 @@ static int zxr_setup_mic(struct creative_chip *chip)
 	/* Initialize the direct rear-mic path. */
-	err = zxr_stream(chip, 0x03, false);
-	err = err ?: zxr_stream(chip, 0x04, false);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_VIP_SOURCE, 0);
-	err = err ?: zxr_scp(chip, 0x80, 0x05, 0);
-	err = err ?: zxr_set_mic1_direct(chip);
-	err = err ?: zxr_stream(chip, 0x03, true);
-	err = err ?: zxr_stream(chip, 0x04, true);
+	err = z_stream(chip, 0x03, false);
+	err = err ?: z_stream(chip, 0x04, false);
+	err = err ?: z_param(chip, CONTROL_PARAM_VIP_SOURCE, 0);
+	err = err ?: z_scp(chip, 0x80, 0x05, 0);
+	err = err ?: z_set_mic1_direct(chip);
+	err = err ?: z_stream(chip, 0x03, true);
+	err = err ?: z_stream(chip, 0x04, true);
 	err = err ?: creative_dsp_chipio_write(chip, 0x18b098, 0x0c);
 	err = err ?: creative_dsp_chipio_write(chip, 0x18b09c, 0xcc);
-	err = err ?: zxr_write(chip, z_pin_hw(chip, Z_SEQ_MIC_PIN), AC_VERB_SET_PIN_WIDGET_CONTROL,
+	err = err ?: z_write(chip, z_pin_hw(chip, Z_SEQ_MIC_PIN), AC_VERB_SET_PIN_WIDGET_CONTROL,
 			       AC_PINCTL_IN_EN | AC_PINCTL_VREF_80);
@@ -970,4 +970,4 @@ static int zxr_setup_mic(struct creative_chip *chip)
 		return err;
-	err = zxr_write(chip, z_pin_hw(chip, Z_SEQ_MIC_PIN), AC_VERB_SET_AMP_GAIN_MUTE, inputs);
-	err = err ?: zxr_set_mic_boost(chip, chip->z.mic_boost);
+	err = z_write(chip, z_pin_hw(chip, Z_SEQ_MIC_PIN), AC_VERB_SET_AMP_GAIN_MUTE, inputs);
+	err = err ?: z_set_mic_boost(chip, chip->z.mic_boost);
 	chip->z.boost_dirty = !!err;
@@ -975,3 +975,3 @@ static int zxr_setup_mic(struct creative_chip *chip)
 		return err;
-	err = zxr_set_capture(chip, chip->z.capture_volume,
+	err = z_set_capture(chip, chip->z.capture_volume,
 			      chip->z.capture_enabled);
@@ -989,5 +989,5 @@ int creative_zxr_recover_capture(struct creative_chip *chip)
 
-	err = zxr_require_group_d0(chip);
-	err = err ?: zxr_wake_mic(chip, NULL);
-	err = err ?: zxr_setup_mic(chip);
+	err = z_require_group_d0(chip);
+	err = err ?: z_wake_mic(chip, NULL);
+	err = err ?: z_setup_mic(chip);
 	if (err)
@@ -996,3 +996,3 @@ int creative_zxr_recover_capture(struct creative_chip *chip)
 	chip->z.mic_needs_setup = false;
-	zxr_route_valid(chip, true);
+	z_route_valid(chip, true);
 	dev_info(chip->dev, "ZxR: mic woke and direct capture route restored\n");
@@ -1002,3 +1002,3 @@ int creative_zxr_recover_capture(struct creative_chip *chip)
 /* Keep the Windows status read at each voice processor transition. */
-struct zxr_route_entry {
+struct z_route_entry {
 	u8 slot;
@@ -1007,4 +1007,4 @@ struct zxr_route_entry {
 
-static int zxr_remap(struct creative_chip *chip, u8 stream,
-		     const struct zxr_route_entry *map, unsigned int count)
+static int z_remap(struct creative_chip *chip, u8 stream,
+		     const struct z_route_entry *map, unsigned int count)
 {
@@ -1047,3 +1047,3 @@ static int zxr_remap(struct creative_chip *chip, u8 stream,
 
-static int zxr_disable_dsp_dma(struct creative_chip *chip)
+static int z_disable_dsp_dma(struct creative_chip *chip)
 {
@@ -1059,3 +1059,3 @@ static int zxr_disable_dsp_dma(struct creative_chip *chip)
 			continue;
-		err = zxr_scp(chip, 0x80, 10, i);
+		err = z_scp(chip, 0x80, 10, i);
 		if (err)
@@ -1066,3 +1066,3 @@ static int zxr_disable_dsp_dma(struct creative_chip *chip)
 
-static bool zxr_diag_chipio_read(struct creative_chip *chip, const char *stage,
+static bool z_diag_chipio_read(struct creative_chip *chip, const char *stage,
 				 u32 addr, u32 *value)
@@ -1082,3 +1082,3 @@ static bool zxr_diag_chipio_read(struct creative_chip *chip, const char *stage,
 
-static void zxr_log_stream_routes(struct creative_chip *chip, const char *stage,
+static void z_log_stream_routes(struct creative_chip *chip, const char *stage,
 				  u8 stream)
@@ -1107,3 +1107,3 @@ static void zxr_log_stream_routes(struct creative_chip *chip, const char *stage,
 		}
-		if (!zxr_diag_chipio_read(chip, stage, 0x190000 + 4 * slot, &word))
+		if (!z_diag_chipio_read(chip, stage, 0x190000 + 4 * slot, &word))
 			return;
@@ -1127,3 +1127,3 @@ static void zxr_log_stream_routes(struct creative_chip *chip, const char *stage,
 
-static int zxr_check_idle_queue(struct creative_chip *chip)
+static int z_check_idle_queue(struct creative_chip *chip)
 {
@@ -1136,3 +1136,3 @@ static int zxr_check_idle_queue(struct creative_chip *chip)
 
-static int zxr_idle_stream_refs(struct creative_chip *chip, u16 address)
+static int z_idle_stream_refs(struct creative_chip *chip, u16 address)
 {
@@ -1145,3 +1145,3 @@ static int zxr_idle_stream_refs(struct creative_chip *chip, u16 address)
 	mutex_lock(&chip->replay_mutex);
-	refs = zxr_check_idle_queue(chip);
+	refs = z_check_idle_queue(chip);
 	if (!refs)
@@ -1152,3 +1152,3 @@ static int zxr_idle_stream_refs(struct creative_chip *chip, u16 address)
 
-static int zxr_stop_playback_route(struct creative_chip *chip)
+static int z_stop_playback_route(struct creative_chip *chip)
 {
@@ -1162,3 +1162,3 @@ static int zxr_stop_playback_route(struct creative_chip *chip)
 
-	refs = zxr_idle_stream_refs(chip, address);
+	refs = z_idle_stream_refs(chip, address);
 	if (refs <= 0)
@@ -1167,3 +1167,3 @@ static int zxr_stop_playback_route(struct creative_chip *chip)
 		return -EBUSY;
-	err = zxr_stream(chip, hw->streams[Z_SEQ_PLAYBACK_STREAM], false);
+	err = z_stream(chip, hw->streams[Z_SEQ_PLAYBACK_STREAM], false);
 	if (err)
@@ -1175,3 +1175,3 @@ static int zxr_stop_playback_route(struct creative_chip *chip)
 
-static int zxr_playback_route(struct creative_chip *chip, u8 dest, u8 rate)
+static int z_playback_route(struct creative_chip *chip, u8 dest, u8 rate)
 {
@@ -1184,14 +1184,14 @@ static int zxr_playback_route(struct creative_chip *chip, u8 dest, u8 rate)
 
-	err = zxr_param(chip, CONTROL_PARAM_STREAM_ID, hw->streams[Z_SEQ_PLAYBACK_STREAM]);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_STREAM_SOURCE_CONN, hw->streams[Z_SEQ_PLAYBACK_CP]);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_STREAM_DEST_CONN, dest);
-	err = err ?: zxr_rate(chip, hw->streams[Z_SEQ_PLAYBACK_CP], rate);
+	err = z_param(chip, CONTROL_PARAM_STREAM_ID, hw->streams[Z_SEQ_PLAYBACK_STREAM]);
+	err = err ?: z_param(chip, CONTROL_PARAM_STREAM_SOURCE_CONN, hw->streams[Z_SEQ_PLAYBACK_CP]);
+	err = err ?: z_param(chip, CONTROL_PARAM_STREAM_DEST_CONN, dest);
+	err = err ?: z_rate(chip, hw->streams[Z_SEQ_PLAYBACK_CP], rate);
 	if (dest == hw->streams[Z_SEQ_RCA_SRC_CP])
-		err = err ?: zxr_rate(chip, dest, Z_SR_96);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_STREAM_ID, hw->streams[Z_SEQ_PLAYBACK_STREAM]);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_STREAMS_CHANNELS, 2);
-	return err ?: zxr_stream(chip, hw->streams[Z_SEQ_PLAYBACK_STREAM], true);
+		err = err ?: z_rate(chip, dest, Z_SR_96);
+	err = err ?: z_param(chip, CONTROL_PARAM_STREAM_ID, hw->streams[Z_SEQ_PLAYBACK_STREAM]);
+	err = err ?: z_param(chip, CONTROL_PARAM_STREAMS_CHANNELS, 2);
+	return err ?: z_stream(chip, hw->streams[Z_SEQ_PLAYBACK_STREAM], true);
 }
 
-static int zxr_processed_route(struct creative_chip *chip)
+static int z_processed_route(struct creative_chip *chip)
 {
@@ -1202,6 +1202,6 @@ static int zxr_processed_route(struct creative_chip *chip)
 
-	static const struct zxr_route_entry dac[] = {
+	static const struct z_route_entry dac[] = {
 		{ 0, 0x1f8c0 }, { 1, 0x1f9c1 }, { 2, 0x1fac6 }, { 3, 0x1fbc7 },
 	};
-	static const struct zxr_route_entry dsp[] = {
+	static const struct z_route_entry dsp[] = {
 		{ 2, 0x140c2 }, { 3, 0x141c3 }, { 4, 0x150c4 }, { 5, 0x151c5 },
@@ -1211,5 +1211,5 @@ static int zxr_processed_route(struct creative_chip *chip)
 
-	err = zxr_playback_route(chip, hw->streams[Z_SEQ_RCA_SRC_CP], Z_SR_96);
-	err = err ?: zxr_remap(chip, hw->streams[Z_SEQ_PLAYBACK_STREAM], dac, ARRAY_SIZE(dac));
-	err = err ?: zxr_remap(chip, hw->streams[Z_SEQ_DSP_PLAYBACK_STREAM], dsp, ARRAY_SIZE(dsp));
+	err = z_playback_route(chip, hw->streams[Z_SEQ_RCA_SRC_CP], Z_SR_96);
+	err = err ?: z_remap(chip, hw->streams[Z_SEQ_PLAYBACK_STREAM], dac, ARRAY_SIZE(dac));
+	err = err ?: z_remap(chip, hw->streams[Z_SEQ_DSP_PLAYBACK_STREAM], dsp, ARRAY_SIZE(dsp));
 	chip->z.processed_route_ready = !err;
diff --git a/cards/z/zxr/zxr.h b/cards/z/zxr/zxr.h
index 2ffe43f..4ce517c 100644
--- a/cards/z/zxr/zxr.h
+++ b/cards/z/zxr/zxr.h
@@ -9,3 +9,3 @@
 struct snd_kcontrol;
-struct zxr_outfx;
+struct z_outfx;
 
diff --git a/cards/z/zxr/zxr_core.c b/cards/z/zxr/zxr_core.c
index b864e51..f539c4b 100644
--- a/cards/z/zxr/zxr_core.c
+++ b/cards/z/zxr/zxr_core.c
@@ -145,3 +145,3 @@ int creative_zxr_dbpro_ready(struct creative_chip *chip)
 		for (tries = 0; tries < 5; tries++) {
-			err = zxr_codec_id(chip, ZXR_DBPRO_CAD, &ssid);
+			err = z_codec_id(chip, ZXR_DBPRO_CAD, &ssid);
 			if (!err && ssid == ZXR_DBPRO_SUBSYS)
@@ -185,3 +185,3 @@ static int zxr_identify(struct creative_chip *chip)
 
-	err = zxr_codec_id(chip, ZXR_MAIN_CAD, &ssid);
+	err = z_codec_id(chip, ZXR_MAIN_CAD, &ssid);
 	if (err || ssid != ZXR_CODEC_SUBSYS) {
@@ -218,3 +218,3 @@ static int zxr_identify(struct creative_chip *chip)
 
-static int zxr_gpio_command(struct creative_chip *chip, u16 command)
+static int z_gpio_command(struct creative_chip *chip, u16 command)
 {
@@ -233,3 +233,3 @@ static int zxr_set_headphone_gain(struct creative_chip *chip, bool high)
 {
-	int err = zxr_gpio_command(chip, ZXR_HP_GAIN_PIN | (high ? BIT(8) : 0));
+	int err = z_gpio_command(chip, ZXR_HP_GAIN_PIN | (high ? BIT(8) : 0));
 
@@ -276,6 +276,6 @@ static void zxr_headphone_gain_notify(struct creative_chip *chip,
 
-static int zxr_apply_infx(struct creative_chip *chip,
-			  const struct zxr_infx_state *requested, u8 binding);
-static int zxr_outfx_restore(struct creative_chip *chip, bool speakers);
-static int zxr_headphone_config(struct creative_chip *chip);
+static int z_apply_infx(struct creative_chip *chip,
+			  const struct z_infx_state *requested, u8 binding);
+static int z_outfx_restore(struct creative_chip *chip, bool speakers);
+static int z_headphone_config(struct creative_chip *chip);
 
@@ -319,3 +319,3 @@ static int zxr_direct_output_put(struct snd_kcontrol *kc,
 	mutex_lock(&chip->z.mutex);
-	err = zxr_mixer_ready(chip);
+	err = z_mixer_ready(chip);
 	if (err)
@@ -331,4 +331,4 @@ static int zxr_direct_output_put(struct snd_kcontrol *kc,
 	/* Mute both analog pins; the Direct DMA stream keeps running. */
-	err = zxr_set_output_pin(chip, ZXR_ACM_HP_PIN, 0);
-	err = err ?: zxr_set_output_pin(chip, ZXR_FRONT_PIN, 0);
+	err = z_set_output_pin(chip, ZXR_ACM_HP_PIN, 0);
+	err = err ?: z_set_output_pin(chip, ZXR_FRONT_PIN, 0);
 	if (err) {
@@ -342,5 +342,5 @@ static int zxr_direct_output_put(struct snd_kcontrol *kc,
 	if (err) {
-		int recovery = zxr_set_output_pin(chip, ZXR_ACM_HP_PIN, 0);
+		int recovery = z_set_output_pin(chip, ZXR_ACM_HP_PIN, 0);
 
-		recovery = recovery ?: zxr_set_output_pin(chip, ZXR_FRONT_PIN, 0);
+		recovery = recovery ?: z_set_output_pin(chip, ZXR_FRONT_PIN, 0);
 		chip->zxr.direct_hp = was_hp;
@@ -373,5 +373,5 @@ static int zxr_add_playback_controls(struct creative_chip *chip)
 	struct snd_kcontrol *kc;
-	int err = zxr_add_outfx_controls(chip);
+	int err = z_add_outfx_controls(chip);
 
-	err = err ?: snd_ctl_add(chip->card, snd_ctl_new1(&zxr_output, chip));
+	err = err ?: snd_ctl_add(chip->card, snd_ctl_new1(&z_output, chip));
 	if (!err && zxr_direct_available(chip))
@@ -382,3 +382,3 @@ static int zxr_add_playback_controls(struct creative_chip *chip)
 	/* Add last: keeps the mixer IDs of the controls above unchanged. */
-	kc = snd_ctl_new1(&zxr_monitor_control, chip);
+	kc = snd_ctl_new1(&z_monitor_control, chip);
 	err = snd_ctl_add(chip->card, kc);
@@ -388,5 +388,5 @@ static int zxr_add_playback_controls(struct creative_chip *chip)
 	err = err ?: snd_ctl_add(chip->card,
-				snd_ctl_new1(&zxr_monitor_level_control, chip));
+				snd_ctl_new1(&z_monitor_level_control, chip));
 	/* Speaker tuning comes after the existing controls for the same reason. */
-	err = zxr_add_speaker_controls(chip);
+	err = z_add_speaker_controls(chip);
 	if (err)
@@ -402,3 +402,3 @@ static int zxr_add_playback_controls(struct creative_chip *chip)
 	 */
-	return snd_ctl_add(chip->card, snd_ctl_new1(&zxr_master_switch, chip));
+	return snd_ctl_add(chip->card, snd_ctl_new1(&z_master_switch, chip));
 }
@@ -431,3 +431,3 @@ static int zxr_headphone_gain_put(struct snd_kcontrol *kc,
 	mutex_lock(&chip->z.mutex);
-	err = zxr_mixer_ready(chip);
+	err = z_mixer_ready(chip);
 	if (err)
@@ -454,3 +454,3 @@ static int zxr_headphone_gain_put(struct snd_kcontrol *kc,
 		if (!high) {
-			err = zxr_set_output_pin(chip, ZXR_ACM_HP_PIN,
+			err = z_set_output_pin(chip, ZXR_ACM_HP_PIN,
 						 ZXR_HEADPHONE_PIN_ON);
@@ -463,3 +463,3 @@ static int zxr_headphone_gain_put(struct snd_kcontrol *kc,
 	/* Mute only the analog headphone pin while the relay changes. */
-	err = zxr_set_output_pin(chip, ZXR_ACM_HP_PIN, 0);
+	err = z_set_output_pin(chip, ZXR_ACM_HP_PIN, 0);
 	if (err) {
@@ -470,3 +470,3 @@ static int zxr_headphone_gain_put(struct snd_kcontrol *kc,
 	if (high) {
-		err = zxr_set_volume(chip, chip->z.volume);
+		err = z_set_volume(chip, chip->z.volume);
 		if (err)
@@ -475,3 +475,3 @@ static int zxr_headphone_gain_put(struct snd_kcontrol *kc,
 	err = zxr_set_headphone_gain(chip, high);
-	err = err ?: zxr_set_output_pin(chip, ZXR_ACM_HP_PIN,
+	err = err ?: z_set_output_pin(chip, ZXR_ACM_HP_PIN,
 					ZXR_HEADPHONE_PIN_ON);
@@ -484,5 +484,5 @@ recover_low:
 	/* An unverified pin enable may have taken effect. Mute again first. */
-	recovery = zxr_set_output_pin(chip, ZXR_ACM_HP_PIN, 0);
+	recovery = z_set_output_pin(chip, ZXR_ACM_HP_PIN, 0);
 	recovery = recovery ?: zxr_set_headphone_gain(chip, false);
-	recovery = recovery ?: zxr_set_output_pin(chip, ZXR_ACM_HP_PIN,
+	recovery = recovery ?: z_set_output_pin(chip, ZXR_ACM_HP_PIN,
 						  ZXR_HEADPHONE_PIN_ON);
@@ -549,3 +549,3 @@ static int zxr_line_in_mute_put(struct snd_kcontrol *kc,
 	if (chip->zxr.line_in_prepared) {
-		err = zxr_mixer_ready(chip);
+		err = z_mixer_ready(chip);
 		if (err)
@@ -569,10 +569,10 @@ static int zxr_add_controls(struct creative_chip *chip)
 
-	err = snd_ctl_add(chip->card, snd_ctl_new1(&zxr_master_volume, chip));
-	for (i = 0; !err && i < ARRAY_SIZE(zxr_capture_controls); i++)
+	err = snd_ctl_add(chip->card, snd_ctl_new1(&z_master_volume, chip));
+	for (i = 0; !err && i < ARRAY_SIZE(z_capture_controls); i++)
 		err = snd_ctl_add(chip->card,
-				  snd_ctl_new1(&zxr_capture_controls[i], chip));
+				  snd_ctl_new1(&z_capture_controls[i], chip));
 	if (z_fx_infx_available(chip))
-		for (i = 0; !err && i < ARRAY_SIZE(zxr_infx_controls); i++)
+		for (i = 0; !err && i < ARRAY_SIZE(z_infx_controls); i++)
 			err = snd_ctl_add(chip->card,
-					  snd_ctl_new1(&zxr_infx_controls[i], chip));
+					  snd_ctl_new1(&z_infx_controls[i], chip));
 	if (err)
@@ -679,3 +679,3 @@ static int zxr_bringup(struct creative_chip *chip)
 		chip->z.infx_requested = zxr_infx_defaults;
-		err = zxr_outfx_init(chip);
+		err = z_outfx_init(chip);
 		if (err)
@@ -686,4 +686,4 @@ static int zxr_bringup(struct creative_chip *chip)
 	chip->z.mic_needs_setup = false;
-	zxr_route_valid(chip, false);
-	zxr_output_valid(chip, false);
+	z_route_valid(chip, false);
+	z_output_valid(chip, false);
 	chip->z.jack_valid = false;
@@ -715,3 +715,3 @@ static int zxr_bringup(struct creative_chip *chip)
 	}
-	err = zxr_prepare_codec(chip);
+	err = z_prepare_codec(chip);
 	if (err) {
@@ -721,3 +721,3 @@ static int zxr_bringup(struct creative_chip *chip)
 	/* Enable the DSP widget after the group resets, before DSP_INIT. */
-	err = zxr_write(chip, WIDGET_DSP_CTRL, AC_VERB_SET_UNSOLICITED_ENABLE,
+	err = z_write(chip, WIDGET_DSP_CTRL, AC_VERB_SET_UNSOLICITED_ENABLE,
 			AC_USRSP_EN);
@@ -738,5 +738,5 @@ static int zxr_bringup(struct creative_chip *chip)
 	else if (chip->z.output == ZXR_DIRECT)
-		err = zxr_apply_output(chip, ZXR_DIRECT);
+		err = z_apply_output(chip, ZXR_DIRECT);
 	else
-		err = zxr_setup_output(chip, chip->z.output == ZXR_SPEAKERS);
+		err = z_setup_output(chip, chip->z.output == ZXR_SPEAKERS);
 	if (creative_dead(chip))
@@ -751,3 +751,3 @@ static int zxr_bringup(struct creative_chip *chip)
 		/* Keep capture available only after confirming the outputs are off. */
-		mute_err = zxr_mute_pins(chip);
+		mute_err = z_mute_pins(chip);
 		if (creative_dead(chip))
@@ -764,6 +764,6 @@ static int zxr_bringup(struct creative_chip *chip)
 	} else {
-		zxr_output_valid(chip, true);
+		z_output_valid(chip, true);
 	}
 	memset(&chip->z.infx_applied, 0, sizeof(chip->z.infx_applied));
-	zxr_route_valid(chip, !chip->z.mic_needs_setup);
+	z_route_valid(chip, !chip->z.mic_needs_setup);
 	err = creative_dead(chip) ? -ENODEV : 0;
@@ -783,3 +783,3 @@ static int zxr_bringup(struct creative_chip *chip)
 	/* The bring-up reset the DSP: put a requested hardware monitor back. */
-	zxr_monitor_sync(chip);
+	z_monitor_sync(chip);
 	dev_info(chip->dev, "ZxR: %s, microphone %s\n",
@@ -807,3 +807,3 @@ static void zxr_shutdown(struct creative_chip *chip, const char *why)
 	mutex_lock(&chip->z.mutex);
-	zxr_output_valid(chip, false);
+	z_output_valid(chip, false);
 	chip->z.jack_valid = false;
@@ -813,3 +813,3 @@ static void zxr_shutdown(struct creative_chip *chip, const char *why)
 	if (READ_ONCE(chip->dsp_done) && !creative_dead(chip)) {
-		mon_err = zxr_monitor_write(chip, false);
+		mon_err = z_monitor_write(chip, false);
 		if (mon_err)
@@ -832,5 +832,5 @@ static void zxr_shutdown(struct creative_chip *chip, const char *why)
 	if (codec_io) {
-		err = zxr_mute_pins(chip);
+		err = z_mute_pins(chip);
 		/* A different pin may have failed after the ACM pin was muted. */
-		gain_err = err ? zxr_set_output_pin(chip, ZXR_ACM_HP_PIN, 0) : 0;
+		gain_err = err ? z_set_output_pin(chip, ZXR_ACM_HP_PIN, 0) : 0;
 		/* Protection sequence: park the relay low, but keep the user's
@@ -850,3 +850,3 @@ static void zxr_shutdown(struct creative_chip *chip, const char *why)
 		if (!err) {
-			mic_err = zxr_write(chip, ZXR_MIC_PIN,
+			mic_err = z_write(chip, ZXR_MIC_PIN,
 					    AC_VERB_SET_PIN_WIDGET_CONTROL, 0);
@@ -859,14 +859,14 @@ static void zxr_shutdown(struct creative_chip *chip, const char *why)
 		if (!err && chip->z.streams_touched) {
-			err = zxr_stream(chip, 0x03, false);
-			err = err ?: zxr_stream(chip, 0x04, false);
-			err = err ?: zxr_stop_playback_route(chip);
+			err = z_stream(chip, 0x03, false);
+			err = err ?: z_stream(chip, 0x04, false);
+			err = err ?: z_stop_playback_route(chip);
 			if (chip->z.dsp_playback_ref == ZXR_DSP_REF_OWNED)
-				err = err ?: zxr_stream(chip, ZXR_DSP_PLAYBACK_STREAM, false);
-			err = err ?: zxr_rate(chip, 0x41, ZXR_SR_192);
-			err = err ?: zxr_rate(chip, 0x91, ZXR_SR_192);
+				err = err ?: z_stream(chip, ZXR_DSP_PLAYBACK_STREAM, false);
+			err = err ?: z_rate(chip, 0x41, ZXR_SR_192);
+			err = err ?: z_rate(chip, 0x91, ZXR_SR_192);
 			err = err ?: creative_dsp_chipio_write(chip, 0x18a020, 0x83);
 		}
-		zxr_release_wuh(chip);
-		err = err ?: zxr_write(chip, 1, AC_VERB_SET_POWER_STATE, AC_PWRST_D3);
-		err = err ?: zxr_chip_verb(chip, VENDOR_CHIPIO_CT_EXTENSIONS_ENABLE, 0);
+		z_release_wuh(chip);
+		err = err ?: z_write(chip, 1, AC_VERB_SET_POWER_STATE, AC_PWRST_D3);
+		err = err ?: z_chip_verb(chip, VENDOR_CHIPIO_CT_EXTENSIONS_ENABLE, 0);
 		if (err)
diff --git a/cards/z/zxr/zxr_fx.c b/cards/z/zxr/zxr_fx.c
index 7ea2bea..37c6127 100644
--- a/cards/z/zxr/zxr_fx.c
+++ b/cards/z/zxr/zxr_fx.c
@@ -7,3 +7,3 @@
 
-static const struct zxr_infx_state zxr_infx_defaults = {
+static const struct z_infx_state zxr_infx_defaults = {
 	.value = {
diff --git a/cards/z/zxr/zxr_pcm.c b/cards/z/zxr/zxr_pcm.c
index b3685c3..e72215a 100644
--- a/cards/z/zxr/zxr_pcm.c
+++ b/cards/z/zxr/zxr_pcm.c
@@ -99,3 +99,3 @@ static void zxr_optical_pcm_init(struct creative_chip *chip, size_t buffer)
 	pcm->private_data = chip;
-	snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_PLAYBACK, &zxr_pcm_ops);
+	snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_PLAYBACK, &z_pcm_ops);
 	snd_pcm_lib_preallocate_pages_for_all(pcm, SNDRV_DMA_TYPE_DEV,
@@ -113,3 +113,3 @@ static void zxr_optical_pcm_init(struct creative_chip *chip, size_t buffer)
 	pcm->private_data = chip;
-	snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_PLAYBACK, &zxr_pcm_ops);
+	snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_PLAYBACK, &z_pcm_ops);
 	snd_pcm_lib_preallocate_pages_for_all(pcm, SNDRV_DMA_TYPE_DEV,
@@ -139,3 +139,3 @@ static int zxr_pcm_add_devices(struct creative_chip *chip)
 		creative_pcm_track(chip, pcm);
-		snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_PLAYBACK, &zxr_pcm_ops);
+		snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_PLAYBACK, &z_pcm_ops);
 		snd_pcm_lib_preallocate_pages_for_all(pcm, SNDRV_DMA_TYPE_DEV,
@@ -144,3 +144,3 @@ static int zxr_pcm_add_devices(struct creative_chip *chip)
 	if (p->wuh_pcm != 0xff)
-		zxr_wuh_pcm_init(chip);
+		z_wuh_pcm_init(chip);
 	zxr_optical_pcm_init(chip, buffer);
@@ -166,3 +166,3 @@ static int zxr_optical_clear_locked(struct creative_chip *chip)
 	WRITE_ONCE(chip->zxr.optical_ready, false);
-	zxr_pcm_format(chip, ZXR_PCM_OPTICAL, 0);
+	z_pcm_format(chip, ZXR_PCM_OPTICAL, 0);
 	chip->zxr.optical_nonaudio = false;
diff --git a/cards/z/zxr/zxr_seq.c b/cards/z/zxr/zxr_seq.c
index df9f2b4..c26097d 100644
--- a/cards/z/zxr/zxr_seq.c
+++ b/cards/z/zxr/zxr_seq.c
@@ -5,3 +5,3 @@
 
-static int zxr_mute_pins(struct creative_chip *chip)
+static int z_mute_pins(struct creative_chip *chip)
 {
@@ -13,3 +13,3 @@ static int zxr_mute_pins(struct creative_chip *chip)
 	for (i = 0; i < ARRAY_SIZE(pins); i++) {
-		err = zxr_set_output_pin(chip, pins[i], 0);
+		err = z_set_output_pin(chip, pins[i], 0);
 		if (err)
@@ -17,3 +17,3 @@ static int zxr_mute_pins(struct creative_chip *chip)
 	}
-	return zxr_write(chip, ZXR_FRONT_PIN, AC_VERB_SET_EAPD_BTLENABLE, 0);
+	return z_write(chip, ZXR_FRONT_PIN, AC_VERB_SET_EAPD_BTLENABLE, 0);
 }
@@ -27,7 +27,7 @@ static void zxr_force_amps_off(struct creative_chip *chip)
 {
-	zxr_gpio_command(chip, 0x002); /* front amp off */
-	zxr_gpio_command(chip, 0x003); /* surround amp off */
-	zxr_gpio_command(chip, 0x005); /* HP amp off */
-	zxr_set_output_pin(chip, ZXR_FRONT_PIN, 0);
-	zxr_set_output_pin(chip, ZXR_ACM_HP_PIN, 0);
+	z_gpio_command(chip, 0x002); /* front amp off */
+	z_gpio_command(chip, 0x003); /* surround amp off */
+	z_gpio_command(chip, 0x005); /* HP amp off */
+	z_set_output_pin(chip, ZXR_FRONT_PIN, 0);
+	z_set_output_pin(chip, ZXR_ACM_HP_PIN, 0);
 }
@@ -58,3 +58,3 @@ static int zxr_set_pin_configs(struct creative_chip *chip)
 		for (byte = 0; byte < 4; byte++, cfg >>= 8) {
-			err = zxr_write(chip, zxr_pin_configs[i].nid,
+			err = z_write(chip, zxr_pin_configs[i].nid,
 					AC_VERB_SET_CONFIG_DEFAULT_BYTES_0 + byte,
@@ -70,3 +70,3 @@ static int zxr_set_pin_configs(struct creative_chip *chip)
 	for (i = 0; i < ARRAY_SIZE(zxr_pin_configs); i++) {
-		err = zxr_read(chip, ZXR_MAIN_CAD, zxr_pin_configs[i].nid,
+		err = z_read(chip, ZXR_MAIN_CAD, zxr_pin_configs[i].nid,
 			       AC_VERB_GET_CONFIG_DEFAULT, 0, &got);
@@ -86,5 +86,5 @@ static int zxr_set_pin_configs(struct creative_chip *chip)
 
-static int zxr_wake_node(struct creative_chip *chip, u8 nid, bool *stayed_asleep)
+static int z_wake_node(struct creative_chip *chip, u8 nid, bool *stayed_asleep)
 {
-	return zxr_wake_codec_node(chip, ZXR_MAIN_CAD, nid, 0, stayed_asleep);
+	return z_wake_codec_node(chip, ZXR_MAIN_CAD, nid, 0, stayed_asleep);
 }
@@ -94,3 +94,3 @@ int creative_zxr_wake_dbpro_node(struct creative_chip *chip, u8 nid,
 {
-	return zxr_wake_codec_node(chip, ZXR_DBPRO_CAD, nid, deadline, stayed_asleep);
+	return z_wake_codec_node(chip, ZXR_DBPRO_CAD, nid, deadline, stayed_asleep);
 }
@@ -176,3 +176,3 @@ int zxr_send_dbpro_verbs(struct creative_chip *chip)
 
-static int zxr_prepare_codec(struct creative_chip *chip)
+static int z_prepare_codec(struct creative_chip *chip)
 {
@@ -197,5 +197,5 @@ static int zxr_prepare_codec(struct creative_chip *chip)
 
-	err = zxr_wake_codec(chip);
-	err = err ?: zxr_mute_pins(chip);
-	err = err ?: zxr_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET,
+	err = z_wake_codec(chip);
+	err = err ?: z_mute_pins(chip);
+	err = err ?: z_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET,
 				   CONTROL_FLAG_IDLE_ENABLE);
@@ -208,9 +208,9 @@ static int zxr_prepare_codec(struct creative_chip *chip)
 	 */
-	zxr_log_codec_power(chip, "before-reset", false);
-	err = zxr_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
-	err = err ?: zxr_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
-	err = err ?: zxr_write(chip, 1, AC_VERB_SET_POWER_STATE, AC_PWRST_D0);
+	z_log_codec_power(chip, "before-reset", false);
+	err = z_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
+	err = err ?: z_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
+	err = err ?: z_write(chip, 1, AC_VERB_SET_POWER_STATE, AC_PWRST_D0);
 	if (!err)
-		zxr_log_codec_power(chip, "after-reset", false);
-	err = err ?: zxr_mute_pins(chip);
+		z_log_codec_power(chip, "after-reset", false);
+	err = err ?: z_mute_pins(chip);
 	err = err ?: zxr_pmr1(chip);
@@ -221,5 +221,5 @@ static int zxr_prepare_codec(struct creative_chip *chip)
 	 */
-	err = err ?: zxr_wake_mic(chip, &mic_asleep);
+	err = err ?: z_wake_mic(chip, &mic_asleep);
 	if (mic_asleep) {
-		err = zxr_require_group_d0(chip);
+		err = z_require_group_d0(chip);
 		if (!err) {
@@ -233,12 +233,12 @@ static int zxr_prepare_codec(struct creative_chip *chip)
 	if (!mic_asleep)
-		zxr_log_codec_power(chip, "after-mic-d0", false);
+		z_log_codec_power(chip, "after-mic-d0", false);
 
 	zxr_bar2_init(chip);
-	err = zxr_rate(chip, ZXR_WUH_CONN, ZXR_SR_48);
-	err = err ?: zxr_rate(chip, 0x0b, ZXR_SR_48);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_SPDIF1_SOURCE, 0);
-	err = err ?: zxr_param(chip, 0, 0);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_VIP_SOURCE, 0);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_PORTA_160OHM_GAIN, 6);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_PORTD_160OHM_GAIN, 6);
+	err = z_rate(chip, ZXR_WUH_CONN, ZXR_SR_48);
+	err = err ?: z_rate(chip, 0x0b, ZXR_SR_48);
+	err = err ?: z_param(chip, CONTROL_PARAM_SPDIF1_SOURCE, 0);
+	err = err ?: z_param(chip, 0, 0);
+	err = err ?: z_param(chip, CONTROL_PARAM_VIP_SOURCE, 0);
+	err = err ?: z_param(chip, CONTROL_PARAM_PORTA_160OHM_GAIN, 6);
+	err = err ?: z_param(chip, CONTROL_PARAM_PORTD_160OHM_GAIN, 6);
 	if (err)
@@ -246,3 +246,3 @@ static int zxr_prepare_codec(struct creative_chip *chip)
 	for (i = 0; i < ARRAY_SIZE(flags); i++) {
-		err = zxr_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET, flags[i]);
+		err = z_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET, flags[i]);
 		if (err)
@@ -251,11 +251,11 @@ static int zxr_prepare_codec(struct creative_chip *chip)
 
-	err = zxr_chip_verb(chip, VENDOR_CHIPIO_CT_EXTENSIONS_ENABLE, 1);
-	err = err ?: zxr_write(chip, ZXR_DAC, 0x797, 0);
-	err = err ?: zxr_write(chip, ZXR_DAC, 0x798, 0);
-	err = err ?: zxr_pll(chip, 0x49, 0x88);
-	err = err ?: zxr_init_verbs(chip);
-	return err ?: zxr_set_clocks(chip);
+	err = z_chip_verb(chip, VENDOR_CHIPIO_CT_EXTENSIONS_ENABLE, 1);
+	err = err ?: z_write(chip, ZXR_DAC, 0x797, 0);
+	err = err ?: z_write(chip, ZXR_DAC, 0x798, 0);
+	err = err ?: z_pll(chip, 0x49, 0x88);
+	err = err ?: z_init_verbs(chip);
+	return err ?: z_set_clocks(chip);
 }
 
-static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on);
+static int z_set_dsp_playback_ref(struct creative_chip *chip, bool on);
 
@@ -269,4 +269,4 @@ static int zxr_start_dsp_streams(struct creative_chip *chip)
 	for (i = 0; i < ARRAY_SIZE(streams); i++) {
-		err = zxr_param(chip, CONTROL_PARAM_STREAM_ID, streams[i]);
-		err = err ?: zxr_read(chip, ZXR_MAIN_CAD, WIDGET_CHIP_CTRL,
+		err = z_param(chip, CONTROL_PARAM_STREAM_ID, streams[i]);
+		err = err ?: z_read(chip, ZXR_MAIN_CAD, WIDGET_CHIP_CTRL,
 				      VENDOR_CHIPIO_PARAM_GET,
@@ -276,3 +276,3 @@ static int zxr_start_dsp_streams(struct creative_chip *chip)
 		if (on) {
-			err = zxr_param(chip, CONTROL_PARAM_STREAM_CONTROL, 0);
+			err = z_param(chip, CONTROL_PARAM_STREAM_CONTROL, 0);
 			if (err)
@@ -281,5 +281,5 @@ static int zxr_start_dsp_streams(struct creative_chip *chip)
 	}
-	err = zxr_disable_dsp_dma(chip);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_STREAM_ID, streams[0]);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_STREAMS_CHANNELS, 6);
+	err = z_disable_dsp_dma(chip);
+	err = err ?: z_param(chip, CONTROL_PARAM_STREAM_ID, streams[0]);
+	err = err ?: z_param(chip, CONTROL_PARAM_STREAMS_CHANNELS, 6);
 	if (err)
@@ -288,4 +288,4 @@ static int zxr_start_dsp_streams(struct creative_chip *chip)
 	for (i = 0; i < ARRAY_SIZE(streams); i++) {
-		err = i ? zxr_stream(chip, streams[i], true) :
-			  zxr_set_dsp_playback_ref(chip, true);
+		err = i ? z_stream(chip, streams[i], true) :
+			  z_set_dsp_playback_ref(chip, true);
 		if (err)
@@ -381,7 +381,7 @@ static int zxr_setup_headphones(struct creative_chip *chip)
 		 */
-		err = zxr_gpio_command(chip, 0x002);
-		err = err ?: zxr_gpio_command(chip, 0x103);
+		err = z_gpio_command(chip, 0x002);
+		err = err ?: z_gpio_command(chip, 0x103);
 		err = err ?: zxr_apply_headphone_load(chip);
-		err = err ?: zxr_gpio_command(chip, 0x105);
-		err = err ?: zxr_param(chip, 0x0d, 0x21); /* DAC2PORT: headphones */
+		err = err ?: z_gpio_command(chip, 0x105);
+		err = err ?: z_param(chip, 0x0d, 0x21); /* DAC2PORT: headphones */
 		if (err)
@@ -390,10 +390,10 @@ static int zxr_setup_headphones(struct creative_chip *chip)
 	}
-	err = err ?: zxr_scp(chip, 0x8f, 0x01, 0); /* EQ bypass attenuation */
-	err = err ?: zxr_scp(chip, 0x96, 0x1f, 0); /* bypass speaker EQ */
-	err = err ?: zxr_set_volume(chip, chip->z.volume);
-	err = err ?: zxr_outfx_restore(chip, false);
-	err = err ?: zxr_set_output_pin(chip, ZXR_ACM_HP_PIN, ZXR_HEADPHONE_PIN_ON);
+	err = err ?: z_scp(chip, 0x8f, 0x01, 0); /* EQ bypass attenuation */
+	err = err ?: z_scp(chip, 0x96, 0x1f, 0); /* bypass speaker EQ */
+	err = err ?: z_set_volume(chip, chip->z.volume);
+	err = err ?: z_outfx_restore(chip, false);
+	err = err ?: z_set_output_pin(chip, ZXR_ACM_HP_PIN, ZXR_HEADPHONE_PIN_ON);
 	if (err)
 		return err;
-	return zxr_scp(chip, 0x96, 0x3a, 0); /* release DSP mute last */
+	return z_scp(chip, 0x96, 0x3a, 0); /* release DSP mute last */
 }
@@ -416,6 +416,6 @@ static int zxr_select_rca(struct creative_chip *chip)
 	 */
-	err = zxr_gpio_command(chip, 0x005);        /* HP amp off first */
-	err = err ?: zxr_param(chip, 0x0d, 0x24);   /* DAC2PORT: speakers */
-	err = err ?: zxr_gpio_command(chip, 0x103); /* surround on */
-	err = err ?: zxr_gpio_command(chip, 0x102); /* front on last */
+	err = z_gpio_command(chip, 0x005);        /* HP amp off first */
+	err = err ?: z_param(chip, 0x0d, 0x24);   /* DAC2PORT: speakers */
+	err = err ?: z_gpio_command(chip, 0x103); /* surround on */
+	err = err ?: z_gpio_command(chip, 0x102); /* front on last */
 	if (err)
@@ -429,5 +429,5 @@ static int zxr_enable_rca_pins(struct creative_chip *chip)
 
-	err = zxr_write(chip, ZXR_FRONT_PIN, AC_VERB_SET_EAPD_BTLENABLE,
+	err = z_write(chip, ZXR_FRONT_PIN, AC_VERB_SET_EAPD_BTLENABLE,
 			AC_EAPDBTL_EAPD);
-	return err ?: zxr_set_output_pin(chip, ZXR_FRONT_PIN, AC_PINCTL_OUT_EN);
+	return err ?: z_set_output_pin(chip, ZXR_FRONT_PIN, AC_PINCTL_OUT_EN);
 }
@@ -452,7 +452,7 @@ static int zxr_select_acm_hp(struct creative_chip *chip)
 	 */
-	err = zxr_gpio_command(chip, 0x002);
-	err = err ?: zxr_gpio_command(chip, 0x103);
+	err = z_gpio_command(chip, 0x002);
+	err = err ?: z_gpio_command(chip, 0x103);
 	err = err ?: zxr_apply_headphone_load(chip);
-	err = err ?: zxr_gpio_command(chip, 0x105);
-	err = err ?: zxr_param(chip, 0x0d, 0x21); /* DAC2PORT: headphones */
+	err = err ?: z_gpio_command(chip, 0x105);
+	err = err ?: z_param(chip, 0x0d, 0x21); /* DAC2PORT: headphones */
 	if (err)
@@ -465,3 +465,3 @@ static int zxr_enable_acm_hp_pins(struct creative_chip *chip)
 {
-	return zxr_set_output_pin(chip, ZXR_ACM_HP_PIN, ZXR_HEADPHONE_PIN_ON);
+	return z_set_output_pin(chip, ZXR_ACM_HP_PIN, ZXR_HEADPHONE_PIN_ON);
 }
@@ -470,3 +470,3 @@ static int zxr_enable_acm_hp_pins(struct creative_chip *chip)
  * 2.0 keeps the previous front-RCA-only pin state. */
-static int zxr_enable_speaker_pins(struct creative_chip *chip)
+static int z_enable_speaker_pins(struct creative_chip *chip)
 {
@@ -477,9 +477,9 @@ static int zxr_enable_speaker_pins(struct creative_chip *chip)
 	if (cfg == ZXR_SPK_2_0)
-		err = err ?: zxr_set_output_pin(chip, ZXR_CENTER_LFE_PIN, 0);
+		err = err ?: z_set_output_pin(chip, ZXR_CENTER_LFE_PIN, 0);
 	else
-		err = err ?: zxr_set_output_pin(chip, ZXR_CENTER_LFE_PIN,
+		err = err ?: z_set_output_pin(chip, ZXR_CENTER_LFE_PIN,
 						AC_PINCTL_OUT_EN);
 	if (cfg < ZXR_SPK_4_0)
-		return err ?: zxr_set_output_pin(chip, ZXR_REAR_SURR_PIN, 0);
-	return err ?: zxr_set_output_pin(chip, ZXR_REAR_SURR_PIN,
+		return err ?: z_set_output_pin(chip, ZXR_REAR_SURR_PIN, 0);
+	return err ?: z_set_output_pin(chip, ZXR_REAR_SURR_PIN,
 					 AC_PINCTL_OUT_EN);
@@ -495,12 +495,12 @@ static int zxr_setup_speakers(struct creative_chip *chip)
 		err = zxr_select_rca(chip);
-	err = err ?: zxr_scp(chip, 0x96, 0x1f, 0); /* bypass speaker EQ */
-	err = err ?: zxr_set_volume(chip, chip->z.volume);
+	err = err ?: z_scp(chip, 0x96, 0x1f, 0); /* bypass speaker EQ */
+	err = err ?: z_set_volume(chip, chip->z.volume);
 	/* The outfx restore sends the speaker block too (levels, delays, bass
 	 * redirect, full range), still inside the output mute. */
-	err = err ?: zxr_outfx_restore(chip, true);
-	err = err ?: zxr_enable_speaker_pins(chip);
-	return err ?: zxr_speaker_mute(chip, false);
+	err = err ?: z_outfx_restore(chip, true);
+	err = err ?: z_enable_speaker_pins(chip);
+	return err ?: z_speaker_mute(chip, false);
 }
 
-static int zxr_setup_output(struct creative_chip *chip, bool speakers)
+static int z_setup_output(struct creative_chip *chip, bool speakers)
 {
@@ -519,5 +519,5 @@ static int zxr_setup_output(struct creative_chip *chip, bool speakers)
 
-static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on)
+static int z_set_dsp_playback_ref(struct creative_chip *chip, bool on)
 {
-	enum zxr_dsp_playback_ref target = on ? ZXR_DSP_REF_OWNED : ZXR_DSP_REF_ABSENT;
+	enum z_dsp_playback_ref target = on ? ZXR_DSP_REF_OWNED : ZXR_DSP_REF_ABSENT;
 	int refs, host, wuh, expected, actual, err, command_err;
@@ -531,3 +531,3 @@ static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on)
 	 */
-	refs = zxr_idle_stream_refs(chip, CREATIVE_XRAM_STREAM0C_REFS);
+	refs = z_idle_stream_refs(chip, CREATIVE_XRAM_STREAM0C_REFS);
 	if (refs < 0 || refs >= U8_MAX)
@@ -555,4 +555,4 @@ static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on)
 	if (on && !refs) {
-		err = zxr_param(chip, CONTROL_PARAM_STREAM_ID, ZXR_DSP_PLAYBACK_STREAM);
-		err = err ?: zxr_param(chip, CONTROL_PARAM_STREAMS_CHANNELS, 6);
+		err = z_param(chip, CONTROL_PARAM_STREAM_ID, ZXR_DSP_PLAYBACK_STREAM);
+		err = err ?: z_param(chip, CONTROL_PARAM_STREAMS_CHANNELS, 6);
 		if (err)
@@ -564,3 +564,3 @@ static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on)
 	chip->z.dsp_ref_bindings = bindings;
-	command_err = zxr_stream(chip, ZXR_DSP_PLAYBACK_STREAM, on);
+	command_err = z_stream(chip, ZXR_DSP_PLAYBACK_STREAM, on);
 	err = read_poll_timeout(creative_8051_xram_byte, actual,
@@ -569,3 +569,3 @@ static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on)
 	if (!err && command_err && actual == expected)
-		actual = zxr_idle_stream_refs(chip, CREATIVE_XRAM_STREAM0C_REFS);
+		actual = z_idle_stream_refs(chip, CREATIVE_XRAM_STREAM0C_REFS);
 	if (!err && actual == expected && !creative_dead(chip)) {
@@ -610,7 +610,7 @@ static int zxr_direct_clock(struct creative_chip *chip, bool high_rate)
 	chip->z.src_clock = 0;
-	err = zxr_rate(chip, ZXR_RCA_SRC_CP, high_rate ? ZXR_SR_192 : ZXR_SR_96);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_STREAM_ID, ZXR_DIRECT_REF_STREAM);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_STREAM_DEST_CONN, ZXR_RCA_SRC_CP);
+	err = z_rate(chip, ZXR_RCA_SRC_CP, high_rate ? ZXR_SR_192 : ZXR_SR_96);
+	err = err ?: z_param(chip, CONTROL_PARAM_STREAM_ID, ZXR_DIRECT_REF_STREAM);
+	err = err ?: z_param(chip, CONTROL_PARAM_STREAM_DEST_CONN, ZXR_RCA_SRC_CP);
 	err = err ?: zxr_write_src_clock(chip, target);
-	err = err ?: zxr_gpio_command(chip, high_rate ? 0x104 : 0x004);
+	err = err ?: z_gpio_command(chip, high_rate ? 0x104 : 0x004);
 	if (!err)
@@ -623,3 +623,3 @@ static int zxr_direct_copy_routes(struct creative_chip *chip, unsigned int pairs
 {
-	struct zxr_route_entry entries[ZXR_DIRECT_MAX_PAIRS];
+	struct z_route_entry entries[ZXR_DIRECT_MAX_PAIRS];
 	DECLARE_BITMAP(seen, ZXR_ROUTE_WORDS);
@@ -633,3 +633,3 @@ static int zxr_direct_copy_routes(struct creative_chip *chip, unsigned int pairs
 	mutex_lock(&chip->replay_mutex);
-	err = zxr_check_idle_queue(chip);
+	err = z_check_idle_queue(chip);
 	if (err)
@@ -649,3 +649,3 @@ static int zxr_direct_copy_routes(struct creative_chip *chip, unsigned int pairs
 			goto out;
-		entries[n++] = (struct zxr_route_entry){ dest, (to & ~0xffU) | (from & 0xff) };
+		entries[n++] = (struct z_route_entry){ dest, (to & ~0xffU) | (from & 0xff) };
 		src = creative_8051_xram_byte_locked(chip, CREATIVE_XRAM_SLOT_NEXT + src);
@@ -703,3 +703,3 @@ static int zxr_direct_route(struct creative_chip *chip, unsigned int rate)
 	}
-	err = zxr_playback_route(chip, 0, cp_rate);
+	err = z_playback_route(chip, 0, cp_rate);
 	return err ?: zxr_direct_copy_routes(chip, pairs, rate == 192000);
@@ -707,3 +707,3 @@ static int zxr_direct_route(struct creative_chip *chip, unsigned int rate)
 
-static int zxr_restore_processed_route(struct creative_chip *chip)
+static int z_restore_processed_route(struct creative_chip *chip)
 {
@@ -711,6 +711,6 @@ static int zxr_restore_processed_route(struct creative_chip *chip)
 
-	err = zxr_stop_playback_route(chip);
+	err = z_stop_playback_route(chip);
 	err = err ?: zxr_direct_clock(chip, false);
-	err = err ?: zxr_set_dsp_playback_ref(chip, true);
-	return err ?: zxr_processed_route(chip);
+	err = err ?: z_set_dsp_playback_ref(chip, true);
+	return err ?: z_processed_route(chip);
 }
@@ -722,11 +722,11 @@ static int zxr_route_init(struct creative_chip *chip, int *clock_err)
 	/* Keep the analog outputs off while programming the DSP and relays. */
-	err = zxr_mute_pins(chip);
-	err = err ?: zxr_scp(chip, 0x96, 0x3a, 0x3f800000);
+	err = z_mute_pins(chip);
+	err = err ?: z_scp(chip, 0x96, 0x3a, 0x3f800000);
 	/* Match ca0132's mic setup before the first DSP stream allocation. */
-	err = err ?: zxr_set_mic1_direct(chip);
-	err = err ?: zxr_rate(chip, 0x05, ZXR_SR_96); /* MICIN2 */
-	err = err ?: zxr_rate(chip, 0x0e, ZXR_SR_96); /* MICOUT2 */
-	err = err ?: zxr_scp(chip, 0x80, 0x01, 0);
+	err = err ?: z_set_mic1_direct(chip);
+	err = err ?: z_rate(chip, 0x05, ZXR_SR_96); /* MICIN2 */
+	err = err ?: z_rate(chip, 0x0e, ZXR_SR_96); /* MICOUT2 */
+	err = err ?: z_scp(chip, 0x80, 0x01, 0);
 	if (!err)
-		zxr_log_mic_state(chip, "before-start");
+		z_log_mic_state(chip, "before-start");
 	err = err ?: zxr_start_dsp_streams(chip);
@@ -734,5 +734,5 @@ static int zxr_route_init(struct creative_chip *chip, int *clock_err)
 		return err;
-	zxr_log_mic_state(chip, "after-start");
+	z_log_mic_state(chip, "after-start");
 	*clock_err = zxr_write_src_clock(chip, ZXR_SRC_CLOCK_96);
-	*clock_err = *clock_err ?: zxr_gpio_command(chip, 0x004);
+	*clock_err = *clock_err ?: z_gpio_command(chip, 0x004);
 	if (*clock_err == -ENODEV || creative_dead(chip))
@@ -741,13 +741,13 @@ static int zxr_route_init(struct creative_chip *chip, int *clock_err)
 		chip->z.src_clock = ZXR_SRC_CLOCK_96;
-		err = zxr_processed_route(chip);
+		err = z_processed_route(chip);
 	}
-	err = err ?: zxr_scp(chip, 0x32, 0, 0x40000000);
-	err = err ?: zxr_scp(chip, 0x80, 4, 0);
+	err = err ?: z_scp(chip, 0x32, 0, 0x40000000);
+	err = err ?: z_scp(chip, 0x80, 4, 0);
 	/* Disable the two internal mic-to-output loopback paths. */
-	err = err ?: zxr_monitor_write(chip, false);
+	err = err ?: z_monitor_write(chip, false);
 	chip->z.monitor_active = false;
 	if (!err && !chip->z.mic_needs_setup) {
-		err = zxr_setup_mic(chip);
+		err = z_setup_mic(chip);
 		if (!err)
-			zxr_log_mic_state(chip, "after-mic");
+			z_log_mic_state(chip, "after-mic");
 	}
diff --git a/creative_core.c b/creative_core.c
index 982a6ea..7a6d985 100644
--- a/creative_core.c
+++ b/creative_core.c
@@ -51,3 +51,3 @@ static int zxr_add_controls(struct creative_chip *chip);
 static int zxr_add_playback_controls(struct creative_chip *chip);
-static void zxr_debugfs_init(struct creative_chip *chip);
+static void z_debugfs_init(struct creative_chip *chip);
 static void zxr_shutdown(struct creative_chip *chip, const char *why);
@@ -4219,3 +4219,3 @@ static int creative_probe(struct pci_dev *pdev,
 	if (creative_is_zxr(chip)) {
-		zxr_debugfs_init(chip);
+		z_debugfs_init(chip);
 		dev_info(chip->dev, "ZxR: ACM PCMs registered\n");
```

Back to [reverse-engineering index](README.md).
