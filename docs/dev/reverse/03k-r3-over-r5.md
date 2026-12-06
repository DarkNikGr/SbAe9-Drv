# 03k — R3 remainder rebased over R5

Rebase of the R3-remainder patch ([03j](03j-r3-remainder.md)) onto
**`36a61c4`** (`docs: update workstream 5 status`), the R5 tree
(`642498d` rename + `5f73811` common/AE call sites). No live source edits,
no module load/unload, no mixer writes, no QEMU. All apply/build/audit work
ran in temporary git worktrees.

Basis note: the live branch tip advanced from `36a61c4` through `1fee56e`
and `8d54416` while this ran. Those commits are docs-only;
`git diff 36a61c4 8d54416 -- ':!docs'` is empty, so the source patched here
is identical to the tip. The patch was apply-checked against `36a61c4`,
`1fee56e` and the `8d54416` working tree.

Legend: **[E]** observed (apply/build/audit), **[D]** derived, **[?]**
unverified (hardware).

---

## 0. Result

| Item | Result |
|---|---|
| Base source | `36a61c4` (R5 applied); tip `8d54416` source-identical [E] |
| `git apply --check` on clean `36a61c4` | **rc 0** [E] |
| `git apply --check` against tip (`1fee56e`/`8d54416`) | **rc 0** [E] |
| apply + clean module build | **rc 0**, `snd-hda-codec-creative.ko` = **9,234,872 B** [E] |
| `make W=1` clean build | **rc 0**; only the pre-existing `ae9_core.c:593` warning [E] |
| `git diff --check` | **rc 0** [E] |
| `tests/z-family-names.sh` before | **FAIL**, 9 files, 3 clean, **136** offending lines [E] |
| `tests/z-family-names.sh` after | **PASS**, 9/9 clean, **0** [E] |
| ZxR acceptance gate `--read-only` | **PASS**, 87 checks PASS / 0 FAIL / 5 SKIP; **rc 0** [E] |
| Patch | 2,230 lines; 14 files; `+792 / -692`; no files added/deleted |
| `sha256` | `b0e959ca4bdb19a6f4126bb5c5bd59ed0fd3352ca51335b1f4449682c38fb86e` |
| QEMU / module reload / mixer writes | not run |

### 0.1 Audit movement

| File | before R3-remainder | after |
|---|---:|---:|
| `cards/z/z_cards.c` | 6 | 0 |
| `cards/z/z_core.c` | 81 | 0 |
| `cards/z/z_fx.c` | 33 | 0 |
| `cards/z/z_pcm.c` | 12 | 0 |
| `cards/z/z_seq.c` | 2 | 0 |
| `cards/z/z.h` | 2 | 0 |
| `cards/z/z_dsp.c`, `z_family.c`, `z/z_route.c` | clean | clean |
| **total** | **136** | **0** |

The 136 are removed by the same ownership moves as 03j (card code/data and
generic hooks). At the R5 base the audit is 136 rather than 03j's 165 because
R5 already removed the 29 `creative_zxr_*` occurrences from family files.

---

## 1. Rebase: conflicts and resolutions

The 03j patch was generated against `6fb1b2b` and says so. On the R5 tree it
rejects in six places, all caused by R5's `creative_zxr_* -> z_*` rename or
by the test-script change:

| File | 03j failure | Resolution |
|---|---|---|
| `cards/z/z_core.c` | hunk removing `creative_zxr_unbind/bind_playback` no longer matches | rename every patch occurrence of the 16 family API symbols, then apply verbatim |
| `cards/z/z_fx.c` | context `creative_zxr_spk_follow` / `creative_zxr_stop_playback` | same rename: `z_spk_follow`, `z_stop_playback` |
| `cards/z/z_pcm.c` | context `creative_zxr_bind_playback` | same rename: `z_bind_playback` |
| `cards/z/zxr/zxr_data.c` | `.xcap_desc = creative_zxr_xcap_desc` | same rename: `z_xcap_desc` |
| `cards/z/zxr/zxr_seq.c` | first hunk context `// Included by creative_zxr_core.c` | R5 already changed that line to `// Included by zxr_core.c`; the rebased hunk removes the current line and adds the family-include comment |
| `tests/z-family-names.sh` | hunk adds the `creative_zxr_` exemption | **dropped**: R5 already removed the exemption and documents the new rule |

The rebase is therefore a mechanical transformation of 03j:

1. `creative_zxr_` -> `z_` throughout the patch. Every occurrence in 03j is
   one of the 16 symbols R5 renamed. The two deliberately card-local names
   (`creative_zxr_pcm_init`, `creative_zxr_optical_shutdown`) do not occur in
   the patch and are left alone [E].
2. Drop the test hunk. It would re-add an exemption that R5 deleted; the
   current test must keep reporting `creative_zxr_*` in family files.
3. Fix the one comment context in `zxr_seq.c` that R5 rewrote.

The resulting patch applies with plain `git apply` (no `--3way`, no fuzz).
The content delta from 03j is exactly the dropped test hunk
(`+8 / -1`) and the comment/rename text: 03j is `+800 / -693` over 15 files,
this is `+792 / -692` over 14. No hunk was re-authored or reordered.

---

## 2. What the rebased patch keeps

All of the R3 remainder's structural intent is preserved:

### 2.1 Include order

`cards/z/z_family.c` remains the single owner of the unity-build order:

```text
z/z.c
zxr/zxr_data.c
z_cards.c
zse/zse.c
z_core.c
z_seq.c
zxr/zxr_seq.c
z_fx.c
zxr/zxr_pcm.c
zxr/zxr_core.c
z/z_route.c
```

Both direct card includes are still removed:

```text
cards/z/z_pcm.c:#include "zxr/zxr_pcm.c"     removed
cards/z/z_seq.c:#include "zxr/zxr_seq.c"     removed
```

`zxr_core.c` no longer includes `../z_seq.c` / `../z_fx.c`.

### 2.2 Card helper/data relocation

* `z_set_dac_volume()` / `z_set_volume()`, `z_unbind_playback()` /
  `z_bind_playback()` (R5 names), the jack sample/cache helpers,
  `z_jack_get()`, `zxr_headphone_jack`, the debugfs `state`/`jack`/`init`
  block move from `z_core.c` to `cards/z/zxr/zxr_core.c`.
* `zxr_bar2_init()` moves from `z_seq.c` to `cards/z/zxr/zxr_seq.c`, next to
  its caller.
* `cards/z/zxr/zxr.h` owns `Z_ZXR_Z_CAPS`, the descriptor row as
  `Z_CARD_ROW_ZXR`, the card pin/DAC/ADC/jack macros, and the generic
  `capture_max` / `mic_boost_max` limits.
* `cards/z/z_cards.c` contains only `Z_CARD_ROW_ZXR,` for the ZxR.
* `cards/z/zxr/zxr_data.c` owns the OutFX tables object and
  `z_outfx_tables()`; no table is duplicated.

### 2.3 Generic hooks

* `z.h` declares `z_set_volume()` and `z_select_direct_output()`; the latter
  is implemented in `zxr_seq.c`.
* `struct z_pcm_profile` gains `optical_available`, `optical_setup`,
  `optical_error` and `xcap_idx_for_device`; the ZxR profile points at the
  card implementations, and a NULL hook keeps the old family default.
* `z_pcm_ops`, `z_pcm_format()` and `z_wuh_pcm_init()` are exported through
  `z.h`; `creative_pcm_track()`, `creative_spdif_verb()`,
  `creative_spdif_out_verb()`, `creative_opt_iec958_new()`, `struct
  creative_xcap` and the four `CREATIVE_*` constants move to `creative.h`.
* FX/ADC and recovery paths use `z_pin_hw(chip, Z_SEQ_*)`;
  `z_direct_available()` replaces the card-sounding helper;
  `z_card(chip)->capture_max|mic_boost_max|dbpro_cad` replace the ZxR
  macros.
* The ZxR profile keeps the same pointer/hook shape in the family table.

`creative_zxr_*` is **not** renamed by this patch; that is R5's job and is
already at the base.

---

## 3. Behavior preservation

Rebasing did not re-author any moved code. The 03j token comparison against
`6fb1b2b` therefore carries over for every moved block; the only difference
here is that identifiers R5 renamed now appear under their `z_*` names [D].

Expected invariants are unchanged [D/?]:

* 74 ZxR controls, same registration order; `Rear RCA In Mute Switch`
  remains the fourth capture control.
* PCM map unchanged: Direct 1, WUH 2, optical in 3, optical out 4,
  passthrough 5, PCM 0 six-channel; 192 kHz stereo / 96 kHz 6ch.
* `z_probe_ready=8`; same `ZxR:` log lines; no new log lines.
* No firmware, mixer format or persistent state change.

Hardware behavior is not re-proven by this step; see §6.

---

## 4. Patch

Extract with:

```sh
awk '/^```diff$/{f=1;next} f&&/^```$/{exit} f' \
    docs/dev/reverse/03k-r3-over-r5.md > /tmp/03k-r3-over-r5.patch
git -C <tree> apply --check /tmp/03k-r3-over-r5.patch
```

Apply to a clean `36a61c4` (or the source-identical `1fee56e`).

```diff
diff --git a/cards/common/creative.h b/cards/common/creative.h
index edcd1ef..6ef0956 100644
--- a/cards/common/creative.h
+++ b/cards/common/creative.h
@@ -177,6 +177,21 @@ struct creative_bar_layout {
 /* ------------------------------------------------------------------ */
 /* Main driver data structure					  */
 /* ------------------------------------------------------------------ */
+/* Extra capture-device descriptor (optical in / What U Hear / RCA in). */
+struct creative_xcap {
+	const char	*name;
+	unsigned int	base, tag, cad, nid;
+	unsigned int	rates, rate_min, rate_max;
+	unsigned int	signal_pin;	/* codec pin whose sense says "signal", 0 none */
+	unsigned int	in_pin;		/* DBpro input pin (ZxR), 0 none */
+	bool		in_pin_amp;	/* unmute that pin's input amp */
+};
+
+#define CREATIVE_PCM_BDL_MAX		64	/* page-split BDL entries */
+#define CREATIVE_SPDIF_CAD		2
+#define CREATIVE_SPDIF_OUT_NID	0x05
+#define CREATIVE_SPDIF_DIG1_PCM	0x15
+
 struct creative_chip {
 	bool posted_flush, trace_owner;
 	unsigned int scp_last_pr, scp_last_st, scp_last_cnt;
@@ -614,6 +629,11 @@ unsigned int creative_dma_stop_all(struct creative_chip *chip);
 unsigned int creative_sd_stop_running(struct creative_chip *chip, const char *why);
 void creative_spdif_out_refresh(struct creative_chip *chip);
 int creative_spdif_add_controls(struct creative_chip *chip);
+void creative_pcm_track(struct creative_chip *chip, struct snd_pcm *pcm);
+int creative_spdif_verb(struct creative_chip *chip, unsigned int nid,
+			unsigned int verb, unsigned int payload);
+int creative_spdif_out_verb(struct creative_chip *chip, u16 verb, u16 val);
+int creative_opt_iec958_new(struct creative_chip *chip, int device);
 void creative_dead_work(struct work_struct *w);
 void creative_r51_reset(struct creative_chip *chip);
 
diff --git a/cards/common/pcm.c b/cards/common/pcm.c
index bec1631..bc2dfa6 100644
--- a/cards/common/pcm.c
+++ b/cards/common/pcm.c
@@ -37,7 +37,6 @@
 #define CREATIVE_OPT_STREAM_TAG	3
 #define CREATIVE_PCM_CODEC_ADDR	1	/* main codec */
 #define CREATIVE_PCM_DAC_NID	0x02	/* front DSP DAC */
-#define CREATIVE_PCM_BDL_MAX		64	/* page-split BDL entries */
 #define CREATIVE_PCM_BDL_SIZE		(CREATIVE_PCM_BDL_MAX * 16)
 
 /* playback buffer limit (preallocated per substream); also optical out and
@@ -323,7 +322,7 @@ unsigned int creative_dma_stop_all(struct creative_chip *chip)
 	return stopped;
 }
 
-static void creative_pcm_track(struct creative_chip *chip, struct snd_pcm *pcm)
+void creative_pcm_track(struct creative_chip *chip, struct snd_pcm *pcm)
 {
 	if (chip->npcms < ARRAY_SIZE(chip->pcms))
 		chip->pcms[chip->npcms++] = pcm;
@@ -652,8 +651,6 @@ static const struct snd_kcontrol_new pcm_bits_control = {
 /* both up and enables them (DIGEN, keep-alive, pin out/in), so the	  */
 /* port sends a locked, silent signal until a converter gets a stream.	  */
 /* ------------------------------------------------------------------ */
-#define CREATIVE_SPDIF_CAD		2
-#define CREATIVE_SPDIF_OUT_NID	0x05
 #define CREATIVE_SPDIF_IN_NID	0x09
 #define CREATIVE_SPDIF_IN_PIN	0x0e
 
@@ -682,7 +679,7 @@ static int creative_spdif_verb_resp(struct creative_chip *chip, unsigned int nid
 	return creative_icw_send_verb(chip, v, resp);
 }
 
-static int creative_spdif_verb(struct creative_chip *chip, unsigned int nid,
+int creative_spdif_verb(struct creative_chip *chip, unsigned int nid,
 			  unsigned int verb, unsigned int payload)
 {
 	u32 resp;
@@ -721,10 +718,9 @@ MODULE_PARM_DESC(spdif_out, "Optical out on (1, default): the separate optical P
 
 /* 0x70d, digital converter 1: b0 DigEn, b2 VCFG, b4 COPY, b5 /AUDIO
  * (non-audio). The boot replay leaves 0x15 (Windows' PCM value). */
-#define CREATIVE_SPDIF_DIG1_PCM	0x15
 #define CREATIVE_SPDIF_DIG1_NONAUDIO	0x20
 
-static int creative_spdif_out_verb(struct creative_chip *chip, u16 verb, u16 val)
+int creative_spdif_out_verb(struct creative_chip *chip, u16 verb, u16 val)
 {
 	int err = creative_spdif_verb(chip, CREATIVE_SPDIF_OUT_NID, verb, val);
 
@@ -2605,7 +2601,7 @@ static int creative_iec958_mask_get(struct snd_kcontrol *kc, struct snd_ctl_elem
 	return 0;
 }
 
-static int creative_opt_iec958_new(struct creative_chip *chip, int device)
+int creative_opt_iec958_new(struct creative_chip *chip, int device)
 {
 	struct snd_kcontrol_new kn[] = {
 		{ .iface = SNDRV_CTL_ELEM_IFACE_PCM, .device = device,
@@ -2979,15 +2975,6 @@ void creative_cap_irq(struct creative_chip *chip)
 /*     capture stream. Windows calls it "Aux" (codec 2 on MS hdaudio).  */
 /*     Pin config and pin control (0x22) come from the cold table.	  */
 /* ------------------------------------------------------------------ */
-struct creative_xcap {
-	const char	*name;
-	unsigned int	base, tag, cad, nid;
-	unsigned int	rates, rate_min, rate_max;
-	unsigned int	signal_pin;	/* codec pin whose sense says "signal", 0 none */
-	unsigned int	in_pin;		/* DBpro input pin (ZxR), 0 none */
-	bool		in_pin_amp;	/* unmute that pin's input amp */
-};
-
 static const struct creative_xcap creative_xcaps[3] = {
 	/* no 176.4 kHz: converter 0x09's rate list (param 0x0a = 0x000a05f0,
 	 * Windows' boot read, capture 2026-11-09) has 32/44.1/48/88.2/96/192 */
diff --git a/cards/z/z.h b/cards/z/z.h
index 6621c64..134aa62 100644
--- a/cards/z/z.h
+++ b/cards/z/z.h
@@ -8,6 +8,7 @@
 
 #include <linux/bits.h>
 #include <linux/mutex.h>
+#include <linux/sizes.h>
 #include <linux/spinlock.h>
 #include <linux/types.h>
 #include <sound/memalloc.h>
@@ -23,13 +24,16 @@ struct creative_chip;
 #define Z_SR_96			0x0b
 #define Z_CAPTURE_ZERO_DB	0x5a
 #define Z_CAPTURE_TAG		2
+#define Z_PCM_BDL_ENTRY_BYTES	SZ_4K
 #define Z_WUH_ADC		0x0a
 
 struct snd_kcontrol;
 struct snd_pcm;
 struct snd_pcm_runtime;
+struct snd_pcm_ops;
 struct creative_xcap;
 struct z_outfx;
+struct z_outfx_param;
 
 /* PCM device map and limits. A card descriptor may point at its own row;
  * a NULL descriptor uses the Z/Zx/Z SE default (PCM 0/2/3/4, no Direct). */
@@ -50,6 +54,12 @@ struct z_pcm_profile {
 	const char *pcm0_name;	/* NULL = use the card shortname */
 	const char *wuh_name;
 	const struct creative_xcap *(*xcap_desc)(unsigned int i);
+	unsigned int (*xcap_idx_for_device)(const struct creative_chip *chip,
+					    unsigned int device);
+	/* Card-only optical transport hooks; NULL uses the family default. */
+	bool (*optical_available)(struct creative_chip *chip);
+	int (*optical_setup)(struct creative_chip *chip);
+	void (*optical_error)(struct creative_chip *chip, int err);
 };
 
 enum z_card_id {
@@ -181,6 +191,34 @@ struct z_fx_profile {
 	s16 outfx_xbass_hp[3];
 };
 
+/*
+ * OutFX schema consumed by the family engine. The ZxR owns the tables; a
+ * card with .fx == NULL never reaches these accessors.
+ */
+#define Z_EQ_VALUES 11
+
+struct z_outfx_range {
+	s16 min, max, step;
+};
+
+struct z_outfx_tables {
+	const struct z_outfx_param *params;
+	unsigned int param_count;
+	const s16 (*eq_curves)[Z_EQ_VALUES];
+	unsigned int eq_curve_count;
+	const char *const *eq_names;
+	unsigned int eq_name_count;
+	const s16 *eq_scout;
+	const char *const *sv_modes;
+	unsigned int sv_mode_count;
+	const char *const *spk_names;
+	const u32 *spk_cfgs;
+	unsigned int spk_count;
+	const struct z_outfx_range *ranges;
+};
+
+const struct z_outfx_tables *z_outfx_tables(const struct creative_chip *chip);
+
 
 /* Family Z state (chip->z; chip->zxr is the temporary alias). */
 struct z_state {
@@ -365,12 +403,12 @@ struct z_card_desc {
 	u8		pmr1_snsp;
 	u8		pmr1_pdsns;
 	bool		line_out_clamp;
+	u8		capture_max;	/* capture-volume steps, 0 = family default */
+	u8		mic_boost_max;	/* mic-boost steps, 0 = family default */
 };
 
 extern const struct z_card_desc z_cards[];
 extern const unsigned int z_card_count;
-extern const struct z_fx_profile zxr_fx_profile;
-extern const struct z_pcm_profile zxr_pcm_profile;
 
 const struct z_card_desc *z_card_by_pci(u16 subsys);
 const struct z_card_desc *z_card_by_codec(u32 ssid);
@@ -403,6 +441,9 @@ static inline u8 z_stream_hw(const struct creative_chip *chip,
 	return hw ? hw->streams[stream] : 0xff;
 }
 int z_pcm_init_base(struct creative_chip *chip);
+extern const struct snd_pcm_ops z_pcm_ops;
+void z_pcm_format(struct creative_chip *chip, enum z_pcm_path path, u16 format);
+void z_wuh_pcm_init(struct creative_chip *chip);
 const struct z_pcm_profile *z_pcm_profile(const struct creative_chip *chip);
 const struct creative_xcap *z_pcm_xcap_desc(const struct creative_chip *chip,
 					    unsigned int i);
@@ -413,6 +454,10 @@ int z_send_type_verbs(struct creative_chip *chip,
 		      const u32 *card_verbs, size_t card_n);
 bool z_is_card(const struct creative_chip *chip, enum z_card_id id);
 
+/* Card hooks implemented in cards/z/zxr/ (one per bound Z-family board). */
+int z_set_volume(struct creative_chip *chip, const u8 volume[2]);
+int z_select_direct_output(struct creative_chip *chip, bool hp);
+
 static inline bool z_has_cap(const struct creative_chip *chip, u32 cap)
 {
 	const struct z_card_desc *d = z_card(chip);
diff --git a/cards/z/z_cards.c b/cards/z/z_cards.c
index 1b227dc..6f24328 100644
--- a/cards/z/z_cards.c
+++ b/cards/z/z_cards.c
@@ -11,10 +11,6 @@
 /* Z/Zx/Z SE data (z_pincfg_zbase, z_pincfg_z27, z_gpio_z,
  * z_calib_delay_z, z_optical_z) lives in cards/z/z/z.c. */
 
-#define Z_ZXR_Z_CAPS	(Z_CORE_Z_CAPS | Z_CAP_DBPRO | Z_CAP_600OHM | \
-			 Z_CAP_I2S_DAC | Z_CAP_SURROUND_RELAY | \
-			 Z_CAP_FRONT_PANEL | Z_CAP_192KSR | Z_CAP_DIRECT)
-
 /* out_pins is the provisional in-tree table; pin 1 is 192KSR and must not
  * be driven from output switching until the 04c §7-5 capture lands. */
 #define Z_PROFILE_ROW(_id, _pci, _ssid, _name, _drv, _pincfg, _extra_caps) \
@@ -48,20 +44,8 @@ const struct z_card_desc z_cards[] = {
 		      "SB-Zx", z_pincfg_zbase, Z_CAP_FRONT_PANEL),
 	Z_PROFILE_ROW(Z_CARD_ZSE, 0x0028, 0x11020028, "Sound Blaster Z SE",
 		      "SB-ZSE", z_pincfg_zbase, 0),
-	{ .id = Z_CARD_ZXR, .pci_subsys = 0x0033, .codec_ssid = 0x11020033,
-	  .name = "Sound Blaster ZxR", .driver_id = "SB-ZxR",
-	  .z_caps = Z_ZXR_Z_CAPS,
-	  .fx = &zxr_fx_profile,
-	  .pcm = &zxr_pcm_profile, .seq_hw = &zxr_seq_hw,
-	  .pincfg = zxr_pincfgs, .pincfg_count = ARRAY_SIZE(zxr_pincfgs),
-	  .gpio = NULL, .optical = &zxr_optical,
-	  .out_pins = { 2, 3, 5 }, .out_spk = { 1, 1, 0 },
-	  .out_hp = { 0, 1, 1 }, .dac2port_spk = 0x24, .dac2port_hp = 0x21,
-	  .alt_dac_mapping = Z_ALT_DAC_MAPPING, .use_alt_dacmap = false,
-	  .calib_delay_us = { 0, 0, 220, 220, 220, 220 },
-	  .main_cad = 1, .dbpro_cad = 2, .dbpro_ssid = 0x1102003f,
-	  .firmware_name = "ctefx.bin", .dsp_ready_addr = 0x40004,
-	  .direct_capable = true, .pmr1_pdsns = 1, .line_out_clamp = false },
+	/* Card-owned row: data and pointer targets live in cards/z/zxr/. */
+	Z_CARD_ROW_ZXR,
 };
 const unsigned int z_card_count = ARRAY_SIZE(z_cards);
 
diff --git a/cards/z/z_core.c b/cards/z/z_core.c
index 555f239..0e97494 100644
--- a/cards/z/z_core.c
+++ b/cards/z/z_core.c
@@ -16,40 +16,14 @@
 #include "ca0132_regs.h"
 #include "creative.h"
 
-#define ZXR_DAC			0x02
-#define ZXR_ACM_PIN_DAC		0x03
-#define ZXR_REAR_DAC		0x04
 #define Z_VOLUME_MAX		0x5a
 #define Z_VOLUME_DEFAULT	(Z_VOLUME_MAX - 36)
 
-/* Card pin macros duplicated while the family/card split is mechanical. */
-#define ZXR_FRONT_PIN		0x0b
-#define ZXR_REAR_HP_PIN		0x0f
-#define ZXR_ACM_HP_PIN		0x10
-#define ZXR_CENTER_LFE_PIN	0x10
-#define ZXR_REAR_SURR_PIN	0x11
-#define ZXR_MIC_PIN		0x12
-#define ZXR_DIRECT_DAC		0x06
-#define ZXR_DECODE_LOOP		0x0c
-#define ZXR_ADC			0x07
-#define ZXR_WUH_PIN		0x13
-#define ZXR_PIN_SENSE_PRESENT	BIT(31)
-#define ZXR_JACK_PIN		ZXR_ACM_HP_PIN
-#define ZXR_JACK_SAMPLES	3
-#define ZXR_JACK_SAMPLE_US	10000
-#define ZXR_JACK_SAMPLE_US_MAX	12000
-#define ZXR_JACK_CACHE_MS	250
-#define ZXR_HEADPHONE_PIN_ON	(AC_PINCTL_OUT_EN | AC_PINCTL_HP_EN)
-#define ZXR_CAPTURE_ZERO_DB	0x5a
-#define ZXR_CAPTURE_MAX		0x63
-#define ZXR_MIC_BOOST_MAX	3
-
 /*
- * Forward declarations for helpers that still live in the card file or in
- * the sequence/FX units included later by zxr_core.c. C7b/C7c keeps the
- * move mechanical; a later hooks-table split removes these.
+ * Forward declarations for helpers that live in the sequence/FX units
+ * included after this file. Card-only helpers are reached through the
+ * generic hooks declared in z.h.
  */
-static u8 zxr_direct_pin(struct creative_chip *chip);
 static int z_set_output_pin(struct creative_chip *chip, u8 nid, u16 mode);
 static int z_scp(struct creative_chip *chip, u8 module, u8 request, u32 value);
 static int z_monitor_apply(struct creative_chip *chip, bool requested);
@@ -59,13 +33,6 @@ static int z_stop_playback_route(struct creative_chip *chip);
 static int z_set_dsp_playback_ref(struct creative_chip *chip, bool on);
 static int z_restore_processed_route(struct creative_chip *chip);
 static int z_setup_output(struct creative_chip *chip, bool speakers);
-static int zxr_select_acm_hp(struct creative_chip *chip);
-static int zxr_select_rca(struct creative_chip *chip);
-static int zxr_enable_acm_hp_pins(struct creative_chip *chip);
-static int zxr_enable_rca_pins(struct creative_chip *chip);
-static int zxr_direct_clock(struct creative_chip *chip, bool high_rate);
-static int zxr_direct_route(struct creative_chip *chip, unsigned int rate);
-static int z_wake_node(struct creative_chip *chip, u8 nid, bool *stayed_asleep);
 static bool z_power_is_d0(u32 state);
 static int z_set_mic_boost(struct creative_chip *chip, u8 boost);
 static int z_set_capture(struct creative_chip *chip, const u8 volume[2],
@@ -75,10 +42,6 @@ static int z_outfx_send_xbass(struct creative_chip *chip);
 static void z_outfx_xbass_swap(struct creative_chip *chip,
 				 enum z_output from, enum z_output to);
 static int z_headphone_config(struct creative_chip *chip);
-static int zxr_line_in_mute_get(struct snd_kcontrol *kc,
-				struct snd_ctl_elem_value *value);
-static int zxr_line_in_mute_put(struct snd_kcontrol *kc,
-				struct snd_ctl_elem_value *value);
 
 static int z_read(struct creative_chip *chip, u8 cad, u8 nid, u16 verb,
 		    u16 value, u32 *response)
@@ -119,43 +82,6 @@ static int z_codec_id(struct creative_chip *chip, u8 cad, u32 *ssid)
 	return z_read(chip, cad, 1, AC_VERB_GET_SUBSYSTEM_ID, 0, ssid);
 }
 
-static int z_set_dac_volume(struct creative_chip *chip, u8 nid,
-			      const u8 volume[2])
-{
-	u8 mute = chip->z.muted ? AC_AMP_MUTE : 0;
-	int err;
-
-	/*
-	 * Master Playback Switch is the DAC amp mute bit on the two channels,
-	 * not a DSP request: the gain word keeps the stored Master volume so
-	 * unmuting restores the same level without a volume round-trip.
-	 */
-	err = z_write(chip, nid, AC_VERB_SET_AMP_GAIN_MUTE,
-			AC_AMP_SET_OUTPUT | AC_AMP_SET_LEFT | mute | volume[0]);
-	return err ?: z_write(chip, nid, AC_VERB_SET_AMP_GAIN_MUTE,
-				AC_AMP_SET_OUTPUT | AC_AMP_SET_RIGHT | mute |
-				volume[1]);
-}
-
-static int z_set_volume(struct creative_chip *chip, const u8 volume[2])
-{
-	int err;
-
-	/* Front and Center/Sub were already programmed by the stereo path. */
-	err = z_set_dac_volume(chip, ZXR_DAC, volume);
-	err = err ?: z_set_dac_volume(chip, ZXR_ACM_PIN_DAC, volume);
-	if (err)
-		return err;
-	/* Rear is new with 5.1. A missing/ asleep converter must not break
-	 * the stereo and headphone paths that do not use it.
-	 */
-	err = z_set_dac_volume(chip, ZXR_REAR_DAC, volume);
-	if (err)
-		dev_warn_ratelimited(chip->dev,
-				     "ZxR: rear DAC volume not applied (%d)\n", err);
-	return 0;
-}
-
 static const DECLARE_TLV_DB_SCALE(z_volume_tlv, -9000, 100, 0);
 
 static int z_volume_info(struct snd_kcontrol *kc,
@@ -291,56 +217,6 @@ static const struct snd_kcontrol_new z_master_switch = {
 	.put = z_master_switch_put,
 };
 
-/*
- * Read one pin's presence with a small majority-vote debounce. HDA pin
- * sense is GET_PIN_SENSE (0xf09); bit 31 is presence detect, the low bits
- * are the measured impedance. Callers hold zxr_mutex and have already
- * checked that the codec is responsive.
- */
-static int z_jack_sample_locked(struct creative_chip *chip, u8 nid,
-				  u32 *sense_out, bool *present)
-{
-	unsigned int i, present_samples = 0;
-	u32 sense = 0;
-	int err;
-
-	for (i = 0; i < ZXR_JACK_SAMPLES; i++) {
-		err = z_read(chip, Z_MAIN_CAD, nid,
-			       AC_VERB_GET_PIN_SENSE, 0, &sense);
-		if (err)
-			return err;
-		if (sense & ZXR_PIN_SENSE_PRESENT)
-			present_samples++;
-		if (i + 1 < ZXR_JACK_SAMPLES)
-			usleep_range(ZXR_JACK_SAMPLE_US,
-				     ZXR_JACK_SAMPLE_US_MAX);
-	}
-	if (sense_out)
-		*sense_out = sense;
-	*present = present_samples >= (ZXR_JACK_SAMPLES + 1) / 2;
-	return 0;
-}
-
-/* Cached ACM-jack presence for the read-only mixer control. */
-static int z_jack_present_locked(struct creative_chip *chip, bool *present)
-{
-	int err;
-
-	if (chip->z.jack_valid &&
-	    time_before(jiffies, chip->z.jack_sampled +
-				 msecs_to_jiffies(ZXR_JACK_CACHE_MS))) {
-		*present = chip->z.jack_present;
-		return 0;
-	}
-	err = z_jack_sample_locked(chip, ZXR_JACK_PIN, NULL, present);
-	if (err)
-		return err;
-	chip->z.jack_present = *present;
-	chip->z.jack_valid = true;
-	chip->z.jack_sampled = jiffies;
-	return 0;
-}
-
 /* The PCM trigger runs in atomic context. Never hold this lock across HDA I/O. */
 static void z_route_valid(struct creative_chip *chip, bool valid)
 {
@@ -384,90 +260,6 @@ static void z_capture_unprepare(struct creative_chip *chip)
 		z_capture_xrun(chip);
 }
 
-int z_unbind_playback(struct creative_chip *chip)
-{
-	int detach = 0, mute = 0, stop = 0;
-
-	lockdep_assert_held(&chip->z.mutex);
-	if (chip->zxr.direct_cleanup)
-		mute = z_set_output_pin(chip, zxr_direct_pin(chip), 0);
-	if (chip->z.playback_nid) {
-		detach = z_write(chip, chip->z.playback_nid,
-				   AC_VERB_SET_CHANNEL_STREAMID, 0);
-		if (!detach)
-			chip->z.playback_nid = 0;
-	}
-	if (chip->zxr.direct_cleanup) {
-		stop = z_stop_playback_route(chip);
-		chip->zxr.direct_cleanup = mute || stop;
-	}
-	if (mute || detach || stop)
-		dev_warn_ratelimited(chip->dev,
-				     "ZxR: unbind failed mute %d detach %d stop %d\n",
-				     mute, detach, stop);
-	return mute ?: detach ?: stop;
-}
-
-int z_bind_playback(struct creative_chip *chip, u16 format,
-			       u8 tag, unsigned int rate)
-{
-	bool direct = chip->z.output == Z_OUTPUT_DIRECT;
-	u8 nid = direct ? ZXR_DIRECT_DAC : ZXR_DAC;
-	u32 binding;
-	int err;
-
-	lockdep_assert_held(&chip->z.mutex);
-	/* Keep RCA off until the Direct clock, tag and routes are ready. */
-	if (chip->z.playback_nid && chip->z.playback_nid != nid) {
-		err = z_unbind_playback(chip);
-		if (err)
-			return err;
-	}
-	if (direct)
-		chip->zxr.direct_cleanup = true;
-	err = direct ? z_set_output_pin(chip, zxr_direct_pin(chip), 0) : 0;
-	if (direct)
-		err = err ?: z_wake_node(chip, nid, NULL);
-	/* The converter's SDnFMT carries the host channel count. Leave DSP
-	 * stream 0x14 at two channels: on the ZxR it is the DAC0 front L/R
-	 * stream (upstream sbz_connect_streams() always programs 2). The
-	 * firmware feeds the host's 6 channels to the DSP through stream
-	 * 0x05, and the processed DSP output (stream 0x0c) is already six.
-	 */
-	err = err ?: z_write(chip, nid, AC_VERB_SET_STREAM_FORMAT, format);
-	if (direct) {
-		err = err ?: z_write(chip, nid, AC_VERB_SET_DIGI_CONVERT_1, 0x15);
-		err = err ?: z_write(chip, nid, AC_VERB_SET_DIGI_CONVERT_2, 0x12);
-		err = err ?: z_write(chip, nid, AC_VERB_SET_DIGI_CONVERT_3, 0x80);
-		/* Windows clears the CA0132 decode-loop flag for this PCM. */
-		err = err ?: z_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET, ZXR_DECODE_LOOP);
-		err = err ?: z_stop_playback_route(chip);
-		err = err ?: zxr_direct_clock(chip, rate == 192000);
-	}
-	if (!err) {
-		/* A timeout can leave the tag programmed. Keep the NID for cleanup. */
-		chip->z.playback_nid = nid;
-		err = z_write(chip, nid, AC_VERB_SET_CHANNEL_STREAMID, tag << 4);
-	}
-	if (direct) {
-		err = err ?: z_read(chip, Z_MAIN_CAD, nid, AC_VERB_GET_CONV, 0, &binding);
-		if (!err && binding != (u32)tag << 4)
-			err = -EIO;
-		err = err ?: zxr_direct_route(chip, rate);
-		err = err ?: (chip->zxr.direct_hp ?
-			      zxr_enable_acm_hp_pins(chip) :
-			      zxr_enable_rca_pins(chip));
-		if (err) {
-			int detach = z_unbind_playback(chip);
-
-			dev_warn_ratelimited(chip->dev,
-					     "ZxR: Direct prepare failed (%d), cleanup %d\n",
-					     err, detach);
-		}
-	}
-	return err;
-}
-
 static int z_playback_stream_format_show(struct seq_file *m, void *unused)
 {
 	struct creative_chip *chip = m->private;
@@ -555,12 +347,12 @@ static ssize_t z_dbg_cmd_write(struct file *f, const char __user *ubuf,
 			return -EINVAL;
 		cad = (v >> 28) & 0xf;
 		nid = (v >> 20) & 0xff;
-		if ((cad != Z_MAIN_CAD && cad != ZXR_DBPRO_CAD) ||
+		if ((cad != Z_MAIN_CAD && cad != z_card(chip)->dbpro_cad) ||
 		    !z_dbg_read_verb(v))
 			return -EINVAL;
 	} else if (!strncmp(buf, "r ", 2)) {
 		n = sscanf(buf + 2, "%x %x %x %x", &cad, &nid, &vid, &payload);
-		if (n < 3 || cad < Z_MAIN_CAD || cad > ZXR_DBPRO_CAD ||
+		if (n < 3 || cad < Z_MAIN_CAD || cad > z_card(chip)->dbpro_cad ||
 		    nid > 0xff || vid > 0xfff ||
 		    (vid <= 0xf ? payload > 0xffff : payload > 0xff))
 			return -EINVAL;
@@ -569,7 +361,7 @@ static ssize_t z_dbg_cmd_write(struct file *f, const char __user *ubuf,
 			return -EINVAL;
 	} else if (!strncmp(buf, "params ", 7)) {
 		n = sscanf(buf + 7, "%x %x %x", &cad, &nid, &payload);
-		if (n != 3 || cad < Z_MAIN_CAD || cad > ZXR_DBPRO_CAD ||
+		if (n != 3 || cad < Z_MAIN_CAD || cad > z_card(chip)->dbpro_cad ||
 		    nid > 0xff || payload > 0xff)
 			return -EINVAL;
 		v = creative_verb(cad, nid, AC_VERB_PARAMETERS, payload);
@@ -630,239 +422,12 @@ static const struct file_operations z_dbg_cmd_fops = {
 	.read  = z_dbg_cmd_read,
 };
 
-/* One pin or converter as the codec reports it; false when it does not
- * answer (a sleeping/absent DBpro: skip that codec's remaining nodes). */
-static bool z_dbg_node(struct seq_file *m, struct creative_chip *chip,
-			 unsigned int cad, u8 nid, const char *label)
-{
-	u32 power = 0, ctl = 0, fmt = 0, conv = 0, sense = 0;
-	int ep, ec, ef, ev, es;
-
-	ep = z_read(chip, cad, nid, AC_VERB_GET_POWER_STATE, 0, &power);
-	if (ep) {
-		seq_printf(m, "  cad%u nid 0x%02x %-14s no response (%d)\n",
-			   cad, nid, label, ep);
-		return false;
-	}
-	ec = z_read(chip, cad, nid, AC_VERB_GET_PIN_WIDGET_CONTROL, 0, &ctl);
-	ef = z_read(chip, cad, nid, AC_VERB_GET_STREAM_FORMAT, 0, &fmt);
-	ev = z_read(chip, cad, nid, AC_VERB_GET_CONV, 0, &conv);
-	es = z_read(chip, cad, nid, AC_VERB_GET_PIN_SENSE, 0, &sense);
-	seq_printf(m, "  cad%u nid 0x%02x %-14s pwr 0x%02x%s ctl 0x%08x%s fmt 0x%04x%s conv 0x%08x%s sense 0x%08x%s\n",
-		   cad, nid, label, power & 0xf, z_power_is_d0(power) ? " D0" : "",
-		   ctl, ec ? "?" : "", fmt, ef ? "?" : "", conv, ev ? "?" : "",
-		   sense, es ? "?" : "");
-	return true;
-}
-
-static void z_dbg_sd(struct seq_file *m, struct creative_chip *chip,
-		       unsigned int base, const char *label)
-{
-	if (!base || base >= 0x4000)
-		return;
-	seq_printf(m, "  %-14s base 0x%03x ctl 0x%08x sts 0x%02x lpib 0x%08x cbl 0x%08x lvi 0x%04x fmt 0x%04x\n",
-		   label, base,
-		   creative_hda_readl(chip, base + AZX_REG_SD_CTL),
-		   readb(chip->hda_regs + base + AZX_REG_SD_STS),
-		   creative_hda_readl(chip, base + AZX_REG_SD_LPIB),
-		   creative_hda_readl(chip, base + AZX_REG_SD_CBL),
-		   creative_hda_readw(chip, base + AZX_REG_SD_LVI),
-		   creative_hda_readw(chip, base + AZX_REG_SD_FORMAT));
-}
-
-/*
- * debugfs "state": the ZxR's pins, ADC converters and HDA stream
- * descriptors, plus what the driver believes. Read-only: only GET verbs
- * and SDn register reads, under zxr_mutex. A sleeping/absent DBpro is
- * reported as one "no response" line, not probed node by node.
- */
-static int z_dbg_state_show(struct seq_file *m, void *unused)
-{
-	struct creative_chip *chip = m->private;
-	static const struct {
-		u8 nid;
-		const char *name;
-	} main_pins[] = {
-		{ ZXR_FRONT_PIN, "front out" },
-		{ ZXR_REAR_HP_PIN, "rear headphone" },
-		{ ZXR_ACM_HP_PIN, "ACM hp/C-LFE" },
-		{ ZXR_REAR_SURR_PIN, "rear surround" },
-		{ ZXR_MIC_PIN, "mic in" },
-		{ ZXR_WUH_PIN, "What U Hear" },
-	}, main_adcs[] = {
-		{ ZXR_ADC, "mic ADC 0x07" },
-		{ Z_WUH_ADC, "WUH ADC 0x0a" },
-	}, dbpro_pins[] = {
-		{ 0x0c, "optical out" },
-		{ 0x0e, "optical in" },
-		{ 0x11, "RCA line in" },
-	}, dbpro_adcs[] = {
-		{ 0x09, "optical ADC 0x09" },
-		{ 0x08, "line ADC 0x08" },
-	};
-	bool dbpro_ok;
-	unsigned int i;
-	u16 gcap, statests;
-
-	if (!chip)
-		return -ENODEV;
-	gcap = creative_hda_readw(chip, AZX_REG_GCAP);
-	statests = creative_hda_readw(chip, AZX_REG_STATESTS);
-
-	mutex_lock(&chip->z.mutex);
-	seq_printf(m, "driver %s, %s\n", CREATIVE_DRV_VERSION,
-		   z_pcm_profile(chip)->tag);
-	seq_printf(m, "codecs: STATESTS 0x%04x, mask 0x%x, identified 0x%x\n",
-		   statests, READ_ONCE(chip->codec_mask),
-		   READ_ONCE(chip->codec_ok_mask));
-	seq_printf(m, "GCAP 0x%04x, input descriptors %u, playback base 0x%x\n",
-		   gcap, FIELD_GET(AZX_GCAP_ISS, gcap),
-		   chip->playback_stream_base);
-	seq_printf(m, "state: %s%s%s, output %s%s, pb fmt 0x%04x nid 0x%02x, cap fmt 0x%04x, WUH fmt 0x%04x\n",
-		   READ_ONCE(chip->suspended) ? "suspended" :
-		   READ_ONCE(chip->dsp_done) ? "up" : "down",
-		   chip->card_hung ? ", card STOPPED ANSWERING" : "",
-		   chip->card_gone ? ", card GONE" : "",
-		   chip->z.output == Z_OUTPUT_DIRECT ? "Direct Stereo" :
-		   chip->z.output == Z_OUTPUT_SPEAKERS ? "Speakers" : "Headphones",
-		   chip->z.output_valid ? "" : " (invalid)",
-		   READ_ONCE(chip->pb_format), chip->z.playback_nid,
-		   READ_ONCE(chip->cap_format), READ_ONCE(chip->z.wuh_format));
-	seq_printf(m, "optical: ready %d touched %d retry-blocked %d nonaudio %d\n",
-		   READ_ONCE(chip->zxr.optical_ready), chip->zxr.optical_touched,
-		   chip->zxr.optical_retry_blocked, chip->zxr.optical_nonaudio);
-	seq_printf(m, "DBpro: wakes %u, gone/failed %u, hotplug %u, optical-in %s, line-in %s\n",
-		   READ_ONCE(chip->zxr.dbpro_wakes),
-		   READ_ONCE(chip->zxr.dbpro_gone),
-		   READ_ONCE(chip->zxr.dbpro_hotplug),
-		   chip->xcap[ZXR_XCAP_OPTICAL_IN].substream ? "open" : "-",
-		   chip->xcap[ZXR_XCAP_LINE_IN].substream ? "open" : "-");
-
-	seq_puts(m, "streams (SD registers):\n");
-	z_dbg_sd(m, chip, chip->playback_stream_base, "playback");
-	z_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE, "mic capture");
-	z_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE + 0x20 * CREATIVE_WUH_STREAM_IDX,
-		   "What U Hear");
-	z_dbg_sd(m, chip, CREATIVE_OPT_STREAM_BASE, "optical out");
-	if (CREATIVE_CAP_STREAM_BASE + 0x20 < chip->playback_stream_base)
-		z_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE + 0x20,
-			   "optical in");
-	if (CREATIVE_CAP_STREAM_BASE + 0x60 < chip->playback_stream_base)
-		z_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE + 0x60, "line in");
-
-	if (READ_ONCE(chip->suspended) || chip->card_gone || chip->card_hung ||
-	    !chip->corb_buf) {
-		seq_puts(m, "codec state: not readable now (suspended, gone or not up)\n");
-		goto out;
-	}
-
-	seq_puts(m, "codec 1:\n");
-	for (i = 0; i < ARRAY_SIZE(main_pins); i++)
-		if (!z_dbg_node(m, chip, Z_MAIN_CAD, main_pins[i].nid,
-				  main_pins[i].name))
-			goto out;
-	for (i = 0; i < ARRAY_SIZE(main_adcs); i++)
-		if (!z_dbg_node(m, chip, Z_MAIN_CAD, main_adcs[i].nid,
-				  main_adcs[i].name))
-			goto out;
-
-	seq_puts(m, "codec 2 (DBpro):\n");
-	dbpro_ok = READ_ONCE(chip->codec_mask) & BIT(ZXR_DBPRO_CAD);
-	if (dbpro_ok)
-		for (i = 0; i < ARRAY_SIZE(dbpro_pins) && dbpro_ok; i++)
-			dbpro_ok = z_dbg_node(m, chip, ZXR_DBPRO_CAD,
-						dbpro_pins[i].nid,
-						dbpro_pins[i].name);
-	for (i = 0; i < ARRAY_SIZE(dbpro_adcs) && dbpro_ok; i++)
-		dbpro_ok = z_dbg_node(m, chip, ZXR_DBPRO_CAD,
-					dbpro_adcs[i].nid,
-					dbpro_adcs[i].name);
-	if (!dbpro_ok)
-		seq_puts(m, "  absent, asleep or not identified\n");
-out:
-	mutex_unlock(&chip->z.mutex);
-	return 0;
-}
-DEFINE_SHOW_ATTRIBUTE(z_dbg_state);
-
-/*
- * debugfs "jack": debounced pin-sense presence for the two HP-configured
- * pins. Read-only, like "state"; it updates the same cache the ALSA control
- * uses but never touches routing, relays or DAC2PORT.
- */
-static int z_dbg_jack_show(struct seq_file *m, void *unused)
-{
-	struct creative_chip *chip = m->private;
-	static const struct {
-		u8 nid;
-		const char *label;
-	} pins[] = {
-		{ ZXR_ACM_HP_PIN, "ACM headphone" },
-		{ ZXR_REAR_HP_PIN, "rear headphone" },
-	};
-	unsigned int i;
-	int err;
-
-	if (!chip)
-		return -ENODEV;
-
-	mutex_lock(&chip->z.mutex);
-	if (READ_ONCE(chip->suspended) || READ_ONCE(chip->unloading) ||
-	    pci_dev_is_disconnected(chip->pci) || creative_dead(chip) ||
-	    !chip->corb_buf) {
-		seq_puts(m, "jack: not readable now (suspended, gone or not up)\n");
-		goto out;
-	}
-	seq_printf(m, "debounce: %u samples, %u ms apart, cache %u ms\n",
-		   ZXR_JACK_SAMPLES, ZXR_JACK_SAMPLE_US / 1000,
-		   ZXR_JACK_CACHE_MS);
-	for (i = 0; i < ARRAY_SIZE(pins); i++) {
-		u32 sense = 0;
-		bool present = false;
-
-		err = z_jack_sample_locked(chip, pins[i].nid, &sense,
-					     &present);
-		if (err) {
-			seq_printf(m, "%s (nid 0x%02x): no response (%d)\n",
-				   pins[i].label, pins[i].nid, err);
-			continue;
-		}
-		if (pins[i].nid == ZXR_JACK_PIN) {
-			chip->z.jack_present = present;
-			chip->z.jack_valid = true;
-			chip->z.jack_sampled = jiffies;
-		}
-		seq_printf(m, "%s (nid 0x%02x): sense 0x%08x, present: %s\n",
-			   pins[i].label, pins[i].nid, sense,
-			   present ? "yes" : "no");
-	}
-out:
-	mutex_unlock(&chip->z.mutex);
-	return 0;
-}
-DEFINE_SHOW_ATTRIBUTE(z_dbg_jack);
-
-static void z_debugfs_init(struct creative_chip *chip)
-{
-	chip->dbg_dir = debugfs_create_dir(pci_name(chip->pci), NULL);
-	if (IS_ERR(chip->dbg_dir))
-		return;
-	debugfs_create_file("playback_stream_format", 0400, chip->dbg_dir, chip,
-			    &z_playback_stream_format_fops);
-	debugfs_create_file("cmd", 0600, chip->dbg_dir, chip,
-			    &z_dbg_cmd_fops);
-	debugfs_create_file("state", 0400, chip->dbg_dir, chip,
-			    &z_dbg_state_fops);
-	debugfs_create_file("jack", 0400, chip->dbg_dir, chip,
-			    &z_dbg_jack_fops);
-}
-
 /*
  * C5's PCM profile says whether a Direct PCM exists; Z_CAP_DIRECT says the
  * card has the Direct output path. Expose the Output Select/Direct Output
  * controls only when both agree (ZxR true; Z/Zx/Z SE false).
  */
-static bool zxr_direct_available(const struct creative_chip *chip)
+static bool z_direct_available(const struct creative_chip *chip)
 {
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
 
@@ -893,8 +458,7 @@ static int z_apply_output(struct creative_chip *chip, enum z_output output)
 		    (!chip->zxr.direct_hp && chip->z.output == Z_OUTPUT_SPEAKERS))
 			return err;
 		/* Unmute during prepare, once the new converter is ready. */
-		return err ?: (chip->zxr.direct_hp ?
-			       zxr_select_acm_hp(chip) : zxr_select_rca(chip));
+		return err ?: z_select_direct_output(chip, chip->zxr.direct_hp);
 	}
 	if (!chip->z.processed_route_ready)
 		err = err ?: z_restore_processed_route(chip);
@@ -914,7 +478,7 @@ static int z_output_info(struct snd_kcontrol *kc,
 		[Z_OUTPUT_DIRECT] = "Direct Stereo",
 	};
 	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	unsigned int count = zxr_direct_available(chip) ?
+	unsigned int count = z_direct_available(chip) ?
 			     ARRAY_SIZE(names) : ARRAY_SIZE(names) - 1;
 
 	return snd_ctl_enum_info(info, 1, count, names);
@@ -944,7 +508,7 @@ static int z_output_put(struct snd_kcontrol *kc,
 	int err, recovery, retries = 0;
 
 	if (output > Z_OUTPUT_DIRECT ||
-	    (output == Z_OUTPUT_DIRECT && !zxr_direct_available(chip)))
+	    (output == Z_OUTPUT_DIRECT && !z_direct_available(chip)))
 		return -EINVAL;
 retry:
 	mutex_lock(&chip->z.mutex);
@@ -1060,56 +624,6 @@ static const struct snd_kcontrol_new z_output = {
 	.put = z_output_put,
 };
 
-/*
- * Read-only headphone-jack presence. This is the Windows default behaviour:
- * report the pin-sense state without changing Output Select, DAC2PORT or any
- * relay. Windows' auto-mute is an opt-in control-panel policy
- * (HeadphoneMuteSpeaker), not something the INF enables.
- */
-static int z_jack_get(struct snd_kcontrol *kc,
-			struct snd_ctl_elem_value *value)
-{
-	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	bool present = false;
-	int err;
-
-	mutex_lock(&chip->z.mutex);
-	if (creative_dead(chip) || READ_ONCE(chip->unloading)) {
-		err = -ENODEV;
-		goto out;
-	}
-	err = z_mixer_ready(chip);
-	if (!err) {
-		err = z_jack_present_locked(chip, &present);
-		if (err) {
-			/* A transient verb failure must not make the read-only
-			 * control unreadable; fall back to the last sample. */
-			if (!chip->z.jack_valid)
-				goto out;
-			present = chip->z.jack_present;
-			err = 0;
-		}
-	} else {
-		/* Keep the last known answer across suspend; no sample is
-		 * possible while the codec is not up. An unknown jack reads
-		 * as not present rather than making the control unreadable. */
-		present = chip->z.jack_valid && chip->z.jack_present;
-		err = 0;
-	}
-	value->value.integer.value[0] = present;
-out:
-	mutex_unlock(&chip->z.mutex);
-	return err;
-}
-
-static const struct snd_kcontrol_new zxr_headphone_jack = {
-	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
-	.name = "Headphone Jack",
-	.access = SNDRV_CTL_ELEM_ACCESS_READ,
-	.info = snd_ctl_boolean_mono_info,
-	.get = z_jack_get,
-};
-
 /*
  * The AE-9's hardware mic monitor, same control name and semantics: the DSP
  * mixes the captured mic into what the selected output plays, with no host
@@ -1251,10 +765,12 @@ static const struct snd_kcontrol_new z_monitor_level_control = {
 static int z_mic_boost_info(struct snd_kcontrol *kc,
 			      struct snd_ctl_elem_info *info)
 {
+	struct creative_chip *chip = snd_kcontrol_chip(kc);
+
 	info->type = SNDRV_CTL_ELEM_TYPE_INTEGER;
 	info->count = 1;
 	info->value.integer.min = 0;
-	info->value.integer.max = ZXR_MIC_BOOST_MAX;
+	info->value.integer.max = z_card(chip)->mic_boost_max;
 	return 0;
 }
 
@@ -1278,7 +794,7 @@ static int z_mic_boost_put(struct snd_kcontrol *kc,
 	long boost = value->value.integer.value[0];
 	int err;
 
-	if (boost < 0 || boost > ZXR_MIC_BOOST_MAX)
+	if (boost < 0 || boost > z_card(chip)->mic_boost_max)
 		return -EINVAL;
 
 	mutex_lock(&chip->z.mutex);
@@ -1310,10 +826,12 @@ out:
 static int z_capture_volume_info(struct snd_kcontrol *kc,
 				   struct snd_ctl_elem_info *info)
 {
+	struct creative_chip *chip = snd_kcontrol_chip(kc);
+
 	info->type = SNDRV_CTL_ELEM_TYPE_INTEGER;
 	info->count = 2;
 	info->value.integer.min = 0;
-	info->value.integer.max = ZXR_CAPTURE_MAX;
+	info->value.integer.max = z_card(chip)->capture_max;
 	return 0;
 }
 
@@ -1371,8 +889,8 @@ static int z_capture_volume_put(struct snd_kcontrol *kc,
 	u8 volume[2];
 	int err;
 
-	if (left < 0 || left > ZXR_CAPTURE_MAX ||
-	    right < 0 || right > ZXR_CAPTURE_MAX)
+	if (left < 0 || left > z_card(chip)->capture_max ||
+	    right < 0 || right > z_card(chip)->capture_max)
 		return -EINVAL;
 	volume[0] = left;
 	volume[1] = right;
diff --git a/cards/z/z_family.c b/cards/z/z_family.c
index f2989ef..5bc1cfe 100644
--- a/cards/z/z_family.c
+++ b/cards/z/z_family.c
@@ -7,5 +7,9 @@
 #include "z_cards.c"
 #include "zse/zse.c"
 #include "z_core.c"
+#include "z_seq.c"
+#include "zxr/zxr_seq.c"
+#include "z_fx.c"
+#include "zxr/zxr_pcm.c"
 #include "zxr/zxr_core.c"
 #include "z/z_route.c"
diff --git a/cards/z/z_fx.c b/cards/z/z_fx.c
index 7791957..571294b 100644
--- a/cards/z/z_fx.c
+++ b/cards/z/z_fx.c
@@ -241,7 +241,8 @@ static int z_switch_infx(struct creative_chip *chip, const s16 *next,
 	if (!z_infx_reroute(old, next))
 		return next[Z_INFX_MASTER] ? z_program_voice(chip, next, old) : 0;
 
-	err = z_write(chip, ZXR_ADC, AC_VERB_SET_CHANNEL_STREAMID, 0);
+	err = z_write(chip, z_pin_hw(chip, Z_SEQ_ADC),
+		       AC_VERB_SET_CHANNEL_STREAMID, 0);
 	err = err ?: z_program_voice(chip, off, NULL);
 	if (err)
 		return err;
@@ -252,8 +253,8 @@ static int z_switch_infx(struct creative_chip *chip, const s16 *next,
 	} else {
 		err = z_setup_mic(chip);
 	}
-	return err ?: z_write(chip, ZXR_ADC, AC_VERB_SET_CHANNEL_STREAMID,
-				binding);
+	return err ?: z_write(chip, z_pin_hw(chip, Z_SEQ_ADC),
+				AC_VERB_SET_CHANNEL_STREAMID, binding);
 }
 
 static int z_apply_infx(struct creative_chip *chip,
@@ -415,7 +416,8 @@ static int z_infx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 	/* With no prepared PCM, keep the request for the next prepare. */
 	if (READ_ONCE(chip->cap_format) && (changed || !chip->z.infx_valid)) {
 		err = z_log_codec_power(chip, "infx-control", true);
-		err = err ?: z_read(chip, Z_MAIN_CAD, ZXR_ADC,
+		err = err ?: z_read(chip, Z_MAIN_CAD,
+				       z_pin_hw(chip, Z_SEQ_ADC),
 				       AC_VERB_GET_CONV, 0, &binding);
 		if (err)
 			goto out;
@@ -548,6 +550,7 @@ static const DECLARE_TLV_DB_SCALE(z_spk_tlv, Z_SPK_LVL_MIN * 100, 100, 0);
 static int z_outfx_init(struct creative_chip *chip)
 {
 	const struct z_fx_profile *p = z_fx_profile(chip);
+	const struct z_outfx_tables *t = z_outfx_tables(chip);
 	struct z_outfx *fx;
 	unsigned int i;
 
@@ -560,7 +563,7 @@ static int z_outfx_init(struct creative_chip *chip)
 	if (!fx)
 		return -ENOMEM;
 	for (i = 0; i < ARRAY_SIZE(fx->settings.value); i++) {
-		s16 initial = zxr_outfx_params[i].initial;
+		s16 initial = t->params[i].initial;
 
 		if (p->outfx_defaults && i < p->outfx_default_count)
 			initial = p->outfx_defaults[i];
@@ -586,13 +589,14 @@ static int z_outfx_init(struct creative_chip *chip)
 	return 0;
 }
 
-static unsigned int z_eq_preset(const struct z_outfx_state *fx)
+static unsigned int z_eq_preset(const struct z_outfx_tables *t,
+				const struct z_outfx_state *fx)
 {
 	unsigned int i;
 
-	for (i = 0; i < ARRAY_SIZE(zxr_eq_curves); i++)
-		if (!memcmp(&fx->value[Z_EQ_FIRST], zxr_eq_curves[i],
-			    sizeof(zxr_eq_curves[i])))
+	for (i = 0; i < t->eq_curve_count; i++)
+		if (!memcmp(&fx->value[Z_EQ_FIRST], t->eq_curves[i],
+			    sizeof(t->eq_curves[0])))
 			break;
 	return i;	/* Custom when none match. */
 }
@@ -650,13 +654,14 @@ static int z_outfx_send_xbass(struct creative_chip *chip)
  */
 static int z_speaker_config(struct creative_chip *chip, bool sbx)
 {
+	const struct z_outfx_tables *t = z_outfx_tables(chip);
 	u8 cfg = chip->z.speaker_cfg;
 
 	if (cfg >= Z_SPK_COUNT)
 		cfg = Z_SPK_2_0;
 	if (cfg == Z_SPK_2_0 && !sbx)
 		return z_scp(chip, 0x80, 0x04, z_fx_f32(8, 1));
-	return z_scp(chip, 0x80, 0x04, z_fx_f32(zxr_spk_cfgs[cfg], 1));
+	return z_scp(chip, 0x80, 0x04, z_fx_f32(t->spk_cfgs[cfg], 1));
 }
 
 /*
@@ -685,22 +690,6 @@ static bool z_spk_has_lfe(unsigned int cfg)
  * 220 us on center/LFE and rear (zxr_default_delay_values), so the front
  * pair is sent as is and the other four add that base.
  */
-static u32 zxr_spk_delay_val(struct creative_chip *chip,
-			     const struct z_speaker_state *spk, unsigned int i)
-{
-	const struct z_card_desc *d = z_card(chip);
-	u32 base_us = 0;
-
-	if (d && i < ARRAY_SIZE(d->calib_delay_us))
-		base_us = d->calib_delay_us[i];
-	else if (i >= 2)
-		base_us = Z_SPK_DELAY_US;
-
-	return z_fx_f32(spk->distance[i] * 10000 +
-			Z_SOUND_CM_S * base_us / 100,
-			Z_SOUND_CM_S * 10000U);
-}
-
 /*
  * Speaker tuning block, module 0x96. Must run with the DSP output muted
  * (0x96/0x3a = 1.0), as Windows and upstream do. Only the speakers output
@@ -755,7 +744,7 @@ static int z_speaker_tuning(struct creative_chip *chip,
 	}
 	for (i = 0; i < Z_SPK_CHANNELS; i++) {
 		err = z_effect_scp(chip, 0x96, 0x31 + i,
-				     zxr_spk_delay_val(chip, spk, i));
+				     z_spk_delay_val(chip, spk, i));
 		if (err)
 			return err;
 	}
@@ -841,8 +830,10 @@ static int z_speaker_ctl_apply(struct creative_chip *chip)
  * previous Smart Volume and EQ state is kept for the off transition;
  * nothing reaches the DSP while disabled.
  */
-static void z_outfx_scout_set(struct z_outfx *out, bool on)
+static void z_outfx_scout_set(struct creative_chip *chip,
+			      struct z_outfx *out, bool on)
 {
+	const struct z_outfx_tables *t = z_outfx_tables(chip);
 	struct z_outfx_state *fx = &out->settings;
 
 	if (on) {
@@ -855,8 +846,8 @@ static void z_outfx_scout_set(struct z_outfx *out, bool on)
 		fx->value[0x04] = 1;
 		fx->value[0x06] = 0;
 		fx->value[Z_EQ_SWITCH] = 1;
-		memcpy(&fx->value[Z_EQ_FIRST], zxr_eq_scout,
-		       sizeof(zxr_eq_scout));
+		memcpy(&fx->value[Z_EQ_FIRST], t->eq_scout,
+		       Z_EQ_VALUES * sizeof(*t->eq_scout));
 	} else {
 		fx->value[0x04] = out->saved_sv_on;
 		fx->value[0x05] = out->saved_sv_level;
@@ -886,13 +877,14 @@ static int z_outfx_switches(struct creative_chip *chip,
 			      const struct z_outfx_state *next,
 			      const struct z_outfx_state *old)
 {
+	const struct z_outfx_tables *t = z_outfx_tables(chip);
 	unsigned int i;
 	int err, first = 0;
 
 	for (i = 0; i < Z_SBX_MASTER; i++) {
 		bool on;
 
-		if (!zxr_outfx_params[i].name || zxr_outfx_params[i].type != Z_FX_SWITCH)
+		if (!t->params[i].name || t->params[i].type != Z_FX_SWITCH)
 			continue;
 		on = z_outfx_on(next, i);
 		if (old && on == z_outfx_on(old, i))
@@ -918,6 +910,7 @@ static int z_outfx_apply(struct creative_chip *chip,
 			   const struct z_outfx_state *next,
 			   const struct z_outfx_state *old, bool speakers)
 {
+	const struct z_outfx_tables *t = z_outfx_tables(chip);
 	unsigned int i;
 	int err;
 
@@ -956,7 +949,7 @@ static int z_outfx_apply(struct creative_chip *chip,
 	}
 
 	for (i = 0; i < Z_SBX_MASTER; i++) {
-		const struct z_outfx_param *p = &zxr_outfx_params[i];
+		const struct z_outfx_param *p = &t->params[i];
 		s32 value = next->value[i];
 		u32 scale = 1;
 
@@ -1028,6 +1021,7 @@ static int z_spk_cfg_apply(struct creative_chip *chip)
  */
 void z_spk_follow(struct creative_chip *chip, unsigned int channels)
 {
+	const struct z_outfx_tables *t = z_outfx_tables(chip);
 	struct z_outfx *out;
 	struct snd_kcontrol *kc;
 	unsigned int want;
@@ -1061,7 +1055,7 @@ void z_spk_follow(struct creative_chip *chip, unsigned int channels)
 		}
 	}
 	dev_info(chip->dev, "%s: Speaker Config %s (follows the %u-channel stream)\n",
-		 z_fx_tag(chip), zxr_spk_names[want], channels);
+		 z_fx_tag(chip), t->spk_names[want], channels);
 	kc = out->controls[Z_SPEAKER_CFG];
 	if (kc)
 		snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE, &kc->id);
@@ -1071,34 +1065,37 @@ out:
 
 static int z_outfx_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui)
 {
-	enum z_outfx_type type = zxr_outfx_params[kc->private_value].type;
+	struct creative_chip *chip = snd_kcontrol_chip(kc);
+	const struct z_outfx_tables *t = z_outfx_tables(chip);
+	enum z_outfx_type type = t->params[kc->private_value].type;
 
 	if (type == Z_FX_MODE)
-		return snd_ctl_enum_info(ui, 1, ARRAY_SIZE(zxr_sv_modes), zxr_sv_modes);
+		return snd_ctl_enum_info(ui, 1, t->sv_mode_count, t->sv_modes);
 	if (type == Z_FX_PRESET)
-		return snd_ctl_enum_info(ui, 1, ARRAY_SIZE(zxr_eq_names), zxr_eq_names);
+		return snd_ctl_enum_info(ui, 1, t->eq_name_count, t->eq_names);
 	if (type == Z_FX_SPKCFG)
-		return snd_ctl_enum_info(ui, 1, Z_SPK_COUNT, zxr_spk_names);
+		return snd_ctl_enum_info(ui, 1, Z_SPK_COUNT, t->spk_names);
 	if (type == Z_FX_SWITCH)
 		return snd_ctl_boolean_mono_info(kc, ui);
 	ui->type = SNDRV_CTL_ELEM_TYPE_INTEGER;
 	ui->count = 1;
-	ui->value.integer.min = zxr_outfx_ranges[type].min;
-	ui->value.integer.max = zxr_outfx_ranges[type].max;
-	ui->value.integer.step = zxr_outfx_ranges[type].step ?
-				 zxr_outfx_ranges[type].step : 1;
+	ui->value.integer.min = t->ranges[type].min;
+	ui->value.integer.max = t->ranges[type].max;
+	ui->value.integer.step = t->ranges[type].step ?
+				 t->ranges[type].step : 1;
 	return 0;
 }
 
 static int z_outfx_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 {
 	struct creative_chip *chip = snd_kcontrol_chip(kc);
+	const struct z_outfx_tables *t = z_outfx_tables(chip);
 	struct z_outfx_state *fx = &chip->z.outfx->settings;
 	unsigned int id = kc->private_value;
 
 	mutex_lock(&chip->z.mutex);
 	if (id == Z_EQ_PRESET)
-		val->value.enumerated.item[0] = z_eq_preset(fx);
+		val->value.enumerated.item[0] = z_eq_preset(t, fx);
 	else if (id == Z_SPEAKER_CFG)
 		val->value.enumerated.item[0] = chip->z.speaker_cfg;
 	else if (id == Z_SCOUT)
@@ -1127,7 +1124,7 @@ static int z_outfx_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 			fx->spk.polarity[id - Z_SPK_POLARITY_FIRST];
 	else if (id == Z_SPK_EQ)
 		val->value.integer.value[0] = fx->speaker_eq;
-	else if (zxr_outfx_params[id].type == Z_FX_MODE)
+	else if (t->params[id].type == Z_FX_MODE)
 		val->value.enumerated.item[0] = fx->value[id];
 	else
 		val->value.integer.value[0] = fx->value[id];
@@ -1193,7 +1190,7 @@ static int z_speaker_put_locked(struct creative_chip *chip, unsigned int id,
 		fx->dirty = true;
 		z_output_valid(chip, false);
 		stop_err = z_stop_playback(chip, false);
-		pin_err = z_set_output_pin(chip, ZXR_FRONT_PIN, 0);
+		pin_err = z_set_output_pin(chip, z_pin_hw(chip, Z_SEQ_FRONT_PIN), 0);
 		dev_warn_ratelimited(chip->dev,
 				     "%s: speaker tuning recovery failed (%d), DMA stop %d, pin mute %d; reselect output\n",
 				     z_fx_tag(chip), recovery, stop_err, pin_err);
@@ -1204,10 +1201,11 @@ static int z_speaker_put_locked(struct creative_chip *chip, unsigned int id,
 static int z_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 {
 	struct creative_chip *chip = snd_kcontrol_chip(kc);
+	const struct z_outfx_tables *t = z_outfx_tables(chip);
 	struct z_outfx *out = chip->z.outfx;
 	struct z_outfx_state *fx = &out->settings, old;
 	unsigned int i, id = kc->private_value;
-	enum z_outfx_type type = zxr_outfx_params[id].type;
+	enum z_outfx_type type = t->params[id].type;
 	long value = type == Z_FX_MODE || type == Z_FX_PRESET ||
 		     type == Z_FX_SPKCFG ?
 		     (long)val->value.enumerated.item[0] : val->value.integer.value[0];
@@ -1217,7 +1215,7 @@ static int z_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 
 	if (!chip->z.outfx)
 		return -ENODEV;
-	if (value < zxr_outfx_ranges[type].min || value > zxr_outfx_ranges[type].max)
+	if (value < t->ranges[type].min || value > t->ranges[type].max)
 		return -EINVAL;
 
 	mutex_lock(&chip->z.mutex);
@@ -1265,7 +1263,8 @@ static int z_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 				fx->dirty = true;
 				z_output_valid(chip, false);
 				stop_err = z_stop_playback(chip, false);
-				pin_err = z_set_output_pin(chip, ZXR_FRONT_PIN, 0);
+				pin_err = z_set_output_pin(chip,
+					z_pin_hw(chip, Z_SEQ_FRONT_PIN), 0);
 				dev_warn_ratelimited(chip->dev,
 						     "%s: speaker config recovery failed (%d), DMA stop %d, pin mute %d; reselect output\n",
 						     z_fx_tag(chip), recovery, stop_err, pin_err);
@@ -1276,12 +1275,12 @@ static int z_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 	if (id == Z_SCOUT) {
 		if (!!value == out->scout)
 			goto out;
-		z_outfx_scout_set(out, !!value);
+		z_outfx_scout_set(chip, out, !!value);
 	} else if (id == Z_EQ_PRESET) {
 		/* Restoring "Custom" must leave the saved band values intact. */
-		if (value < ARRAY_SIZE(zxr_eq_curves))
-			memcpy(&fx->value[Z_EQ_FIRST], zxr_eq_curves[value],
-			       sizeof(zxr_eq_curves[value]));
+		if (value < t->eq_curve_count)
+			memcpy(&fx->value[Z_EQ_FIRST], t->eq_curves[value],
+			       sizeof(t->eq_curves[0]));
 	} else if (id == Z_SPK_EQ) {
 		fx->speaker_eq = !!value;
 	} else {
@@ -1323,7 +1322,8 @@ static int z_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 		}
 		if (recovery) {
 			int stop_err, pin_err;
-			u8 pin = speakers ? ZXR_FRONT_PIN : ZXR_ACM_HP_PIN;
+			u8 pin = z_pin_hw(chip, speakers ? Z_SEQ_FRONT_PIN :
+						      Z_SEQ_ACM_HP_PIN);
 
 			fx->dirty = true;
 			z_output_valid(chip, false);
@@ -1344,7 +1344,8 @@ notify:
 			if (old.value[Z_EQ_FIRST + i] != fx->value[Z_EQ_FIRST + i])
 				snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE,
 					       &out->bands[i]->id);
-	} else if (type == Z_FX_DB && z_eq_preset(&old) != z_eq_preset(fx)) {
+	} else if (type == Z_FX_DB &&
+		   z_eq_preset(t, &old) != z_eq_preset(t, fx)) {
 		snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE, &out->preset->id);
 	}
 	err = 1;
@@ -1355,7 +1356,8 @@ out:
 
 static int z_add_outfx_one(struct creative_chip *chip, unsigned int i)
 {
-	const struct z_outfx_param *p = &zxr_outfx_params[i];
+	const struct z_outfx_tables *t = z_outfx_tables(chip);
+	const struct z_outfx_param *p = &t->params[i];
 	struct snd_kcontrol *kc;
 	struct snd_kcontrol_new kn = {
 		.iface = SNDRV_CTL_ELEM_IFACE_MIXER, .name = p->name,
diff --git a/cards/z/z_pcm.c b/cards/z/z_pcm.c
index b324ee6..2a666c9 100644
--- a/cards/z/z_pcm.c
+++ b/cards/z/z_pcm.c
@@ -51,10 +51,8 @@ unsigned int z_pcm_xcap_idx_for_device(const struct creative_chip *chip,
 
 	if (p->wuh_pcm != 0xff && device == p->wuh_pcm)
 		return CREATIVE_XCAP_WUH;
-	if (device == p->optical_in_pcm)
-		return ZXR_XCAP_OPTICAL_IN;
-	if (device == ZXR_LINE_IN_PCM)
-		return ZXR_XCAP_LINE_IN;
+	if (p->xcap_idx_for_device)
+		return p->xcap_idx_for_device(chip, device);
 	return CREATIVE_XCAP_WUH;
 }
 
@@ -76,7 +74,6 @@ unsigned int z_pcm_xcap_idx_for_device(const struct creative_chip *chip,
  * 128-byte aligned; with the frame size this also keeps every split entry
  * aligned for the DSP slots.
  */
-#define Z_PCM_BDL_ENTRY_BYTES	SZ_4K
 #define Z_PCM_PERIOD_BYTES_MIN	256
 #define Z_PCM_PERIOD_BYTES_STEP	128
 /* One page per period keeps the BDL page-split bounded; large rings come
@@ -128,9 +125,27 @@ static const struct snd_pcm_hardware z_pcm_hardware = {
 	.periods_max = Z_PCM_PERIODS_MAX,
 };
 
-static bool zxr_optical_available(struct creative_chip *chip);
-static int zxr_optical_setup(struct creative_chip *chip);
-static void zxr_optical_error_locked(struct creative_chip *chip, int err);
+static bool z_pcm_optical_available(struct creative_chip *chip)
+{
+	const struct z_pcm_profile *p = z_pcm_profile(chip);
+
+	return !p->optical_available || p->optical_available(chip);
+}
+
+static int z_pcm_optical_setup(struct creative_chip *chip)
+{
+	const struct z_pcm_profile *p = z_pcm_profile(chip);
+
+	return p->optical_setup ? p->optical_setup(chip) : 0;
+}
+
+static void z_pcm_optical_error(struct creative_chip *chip, int err)
+{
+	const struct z_pcm_profile *p = z_pcm_profile(chip);
+
+	if (p->optical_error)
+		p->optical_error(chip, err);
+}
 
 static enum z_pcm_path z_pcm_path(struct snd_pcm_substream *substream)
 {
@@ -187,7 +202,7 @@ static int z_pcm_ready(struct creative_chip *chip, enum z_pcm_path path)
 	return z_card_ready(chip);
 }
 
-static void z_pcm_format(struct creative_chip *chip, enum z_pcm_path path,
+void z_pcm_format(struct creative_chip *chip, enum z_pcm_path path,
 			   u16 format)
 {
 	unsigned long flags;
@@ -344,7 +359,7 @@ static int z_pcm_open(struct snd_pcm_substream *substream)
 		mutex_lock(&chip->z.mutex);
 		/* PCM 4 and PCM 5 share one DMA descriptor and converter. */
 		err = z_card_ready(chip);
-		if (!err && !zxr_optical_available(chip))
+		if (!err && !z_pcm_optical_available(chip))
 			err = -ENODEV;
 		if (!err && chip->opt_substream)
 			err = -EBUSY;
@@ -672,7 +687,7 @@ static int z_pcm_hw_params(struct snd_pcm_substream *substream,
 	 * zero matches the address prepare() will use. */
 	if (!err && z_bdl_entries(period, periods, 0, bdl_max) > bdl_max)
 		err = -EINVAL;
-	if (!err && path == Z_PCM_OPTICAL && !zxr_optical_available(chip))
+	if (!err && path == Z_PCM_OPTICAL && !z_pcm_optical_available(chip))
 		err = -ENODEV;
 	if (!err && chip->z.retained[path].bdl)
 		err = -EBUSY;
@@ -748,7 +763,7 @@ static int z_pcm_hw_free(struct snd_pcm_substream *substream)
 		if (!err && !z_pcm_ready(chip, path)) {
 			err = creative_spdif_out_apply_locked(chip);
 			if (err)
-				zxr_optical_error_locked(chip, err);
+				z_pcm_optical_error(chip, err);
 		}
 		mutex_unlock(&chip->spdif_mutex);
 	}
@@ -788,7 +803,7 @@ static int z_pcm_prepare(struct snd_pcm_substream *substream)
 	if (err)
 		goto out;
 	if (path == Z_PCM_OPTICAL) {
-		err = zxr_optical_setup(chip);
+		err = z_pcm_optical_setup(chip);
 		if (err)
 			goto out;
 	}
@@ -871,7 +886,7 @@ static int z_pcm_prepare(struct snd_pcm_substream *substream)
 		z_pcm_format(chip, path, format);
 		err = creative_spdif_out_apply_locked(chip);
 		if (err)
-			zxr_optical_error_locked(chip, err);
+			z_pcm_optical_error(chip, err);
 		mutex_unlock(&chip->spdif_mutex);
 	} else if (path == Z_PCM_PLAYBACK) {
 		err = z_bind_playback(chip, format, tag, runtime->rate);
@@ -963,7 +978,7 @@ static snd_pcm_uframes_t z_pcm_pointer(struct snd_pcm_substream *substream)
 	return bytes_to_frames(substream->runtime, pos);
 }
 
-static const struct snd_pcm_ops z_pcm_ops = {
+const struct snd_pcm_ops z_pcm_ops = {
 	.open = z_pcm_open,
 	.close = z_pcm_close,
 	.hw_params = z_pcm_hw_params,
@@ -981,7 +996,7 @@ static void z_wuh_pcm_free(struct snd_pcm *pcm)
 	creative_xcap_pcm_free(pcm);
 }
 
-static void z_wuh_pcm_init(struct creative_chip *chip)
+void z_wuh_pcm_init(struct creative_chip *chip)
 {
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
 	const char *name = p->wuh_name ? p->wuh_name : "What U Hear";
@@ -1055,5 +1070,3 @@ int z_pcm_init_base(struct creative_chip *chip)
 	chip->pcm = pcm;
 	return 0;
 }
-
-#include "zxr/zxr_pcm.c"
diff --git a/cards/z/z_seq.c b/cards/z/z_seq.c
index f5abb5c..e3f4b4c 100644
--- a/cards/z/z_seq.c
+++ b/cards/z/z_seq.c
@@ -16,22 +16,8 @@
 #include <sound/hda_verbs.h>
 #include "creative.h"
 #include "z.h"
-
-static void zxr_bar2_init(struct creative_chip *chip)
-{
-	static const struct { u16 offset; u32 value; } init[] = {
-		{ 0x400, 0 }, { 0x408, 0 }, { 0x40c, 0 },
-		{ 0x01c, 0x00880480 }, { 0xc0c, 0x80 },
-		{ 0xc00, 0x30 }, { 0xc04, 0 }, { 0xc0c, 0 },
-		{ 0xc0c, 3 }, { 0xc0c, 3 }, { 0xc0c, 3 },
-		{ 0xc08, 1 }, { 0xc08, 0xf1 }, { 0xc08, 1 },
-		{ 0xc08, 0xc7 }, { 0xc08, 0xc1 }, { 0xc04, 0x80 },
-	};
-	unsigned int i;
-
-	for (i = 0; i < ARRAY_SIZE(init); i++)
-		creative_ext_writel(chip, init[i].offset, init[i].value);
-}
+static int z_apply_infx(struct creative_chip *chip,
+			  const struct z_infx_state *requested, u8 binding);
 
 static int z_chip_status(struct creative_chip *chip, u32 *status)
 {
@@ -1215,5 +1201,3 @@ static int z_processed_route(struct creative_chip *chip)
 	chip->z.processed_route_ready = !err;
 	return err;
 }
-
-#include "zxr/zxr_seq.c"
diff --git a/cards/z/zxr/zxr.h b/cards/z/zxr/zxr.h
index 281df71..b53a72b 100644
--- a/cards/z/zxr/zxr.h
+++ b/cards/z/zxr/zxr.h
@@ -12,6 +12,33 @@ struct z_outfx;
 #define ZXR_CAPTURE_TAG 2
 #define ZXR_WUH_ADC 0x0a
 
+#define Z_ZXR_Z_CAPS	(Z_CORE_Z_CAPS | Z_CAP_DBPRO | Z_CAP_600OHM | \
+			 Z_CAP_I2S_DAC | Z_CAP_SURROUND_RELAY | \
+			 Z_CAP_FRONT_PANEL | Z_CAP_192KSR | Z_CAP_DIRECT)
+
+/*
+ * The ZxR descriptor row lives here, with the card data it points at. The
+ * family table includes it through this macro so cards/z/z_cards.c does not
+ * spell any card-only symbol; the macro name itself stays family-neutral.
+ */
+#define Z_CARD_ROW_ZXR {						\
+	.id = Z_CARD_ZXR, .pci_subsys = 0x0033, .codec_ssid = 0x11020033, \
+	.name = "Sound Blaster ZxR", .driver_id = "SB-ZxR",		\
+	.z_caps = Z_ZXR_Z_CAPS,						\
+	.fx = &zxr_fx_profile,						\
+	.pcm = &zxr_pcm_profile, .seq_hw = &zxr_seq_hw,			\
+	.pincfg = zxr_pincfgs, .pincfg_count = ARRAY_SIZE(zxr_pincfgs),	\
+	.gpio = NULL, .optical = &zxr_optical,				\
+	.out_pins = { 2, 3, 5 }, .out_spk = { 1, 1, 0 },		\
+	.out_hp = { 0, 1, 1 }, .dac2port_spk = 0x24, .dac2port_hp = 0x21, \
+	.alt_dac_mapping = Z_ALT_DAC_MAPPING, .use_alt_dacmap = false,	\
+	.calib_delay_us = { 0, 0, 220, 220, 220, 220 },			\
+	.main_cad = 1, .dbpro_cad = 2, .dbpro_ssid = 0x1102003f,	\
+	.firmware_name = "ctefx.bin", .dsp_ready_addr = 0x40004,	\
+	.direct_capable = true, .pmr1_pdsns = 1, .line_out_clamp = false, \
+	.capture_max = 0x63, .mic_boost_max = 3,			\
+}
+
 /* ZxR DBpro capture: TOSLINK in on input descriptor 1 (BAR0+0xa0) and the
  * RCA line-in on input descriptor 3 (BAR0+0xe0). The latter needs a fourth
  * input descriptor: on a controller with only three it would overlap the
@@ -27,6 +54,62 @@ struct z_outfx;
 #define ZXR_RATE_MAX_6CH	96000
 #define CREATIVE_XCAP_SLOTS		(ZXR_XCAP_LINE_IN + 1)
 
+#define ZXR_MAIN_CAD		Z_MAIN_CAD
+#define ZXR_CODEC_ID		Z_CODEC_ID
+#define ZXR_CODEC_SUBSYS	Z_CODEC_SUBSYS_ZXR
+#define ZXR_DBPRO_SUBSYS	0x1102003f
+#define ZXR_FRONT_PIN		0x0b
+#define ZXR_REAR_HP_PIN		0x0f
+#define ZXR_ACM_HP_PIN		0x10
+#define ZXR_CENTER_LFE_PIN	0x10	/* same widget as the ACM headphone pin */
+#define ZXR_REAR_SURR_PIN	0x11
+#define ZXR_MIC_PIN		0x12
+#define ZXR_DAC			0x02
+#define ZXR_ACM_PIN_DAC		0x03	/* ZxR center/LFE DAC */
+#define ZXR_REAR_DAC		0x04	/* ZxR rear surround DAC */
+#define ZXR_DIRECT_DAC		0x06
+#define ZXR_DECODE_LOOP		0x0c
+#define ZXR_ADC			0x07
+#define ZXR_WUH_PIN		0x13
+#define ZXR_WUH_CONN		0x0a
+#define ZXR_SR_16		0x04
+#define ZXR_SR_44_1		0x08
+#define ZXR_SR_48		0x09
+#define ZXR_SR_88_2		0x0a
+#define ZXR_SR_96		0x0b
+#define ZXR_SR_192		0x0e
+#define ZXR_ROUTE_WORDS		256
+#define ZXR_VOLUME_MAX		0x5a /* 0 dB, 1 dB per step */
+#define ZXR_VOLUME_DEFAULT	(ZXR_VOLUME_MAX - 36)
+#define ZXR_GPIO_CTL		0x320
+#define ZXR_HP_GAIN_PIN		1
+#define ZXR_GPIO_CMD_MASK	(GENMASK(3, 0) | BIT(8))
+/*
+ * Pin-sense bit 31 is the HDA presence-detect bit. The ACM jack is sampled
+ * three times 10 ms apart and the majority is reported, so a single noisy
+ * read cannot flip the read-only "Headphone Jack" control. Results are
+ * cached for 250 ms because a control getter must not sleep on every poll.
+ */
+#define ZXR_PIN_SENSE_PRESENT	BIT(31)
+#define ZXR_JACK_PIN		ZXR_ACM_HP_PIN
+#define ZXR_JACK_SAMPLES	3
+#define ZXR_JACK_SAMPLE_US	10000
+#define ZXR_JACK_SAMPLE_US_MAX	12000
+#define ZXR_JACK_CACHE_MS	250
+#define ZXR_HEADPHONE_PIN_ON	(AC_PINCTL_OUT_EN | AC_PINCTL_HP_EN)
+#define ZXR_CAPTURE_ZERO_DB	0x5a
+#define ZXR_CAPTURE_MAX		0x63 /* +9 dB */
+#define ZXR_LINE_IN_ADC		0x08 /* DBpro RCA line-in converter */
+#define ZXR_LINE_IN_PIN		0x11 /* DBpro RCA line-in pin (codec 2) */
+/*
+ * ADC 0x08's input-amp register (caps 0x00031700: offset 0, 23 steps of
+ * 0.75 dB) reads back exactly what is written but is not in the RCA audio
+ * path: the captured level is identical at every step. Pin 0x11 has no
+ * amp, so only its input enable is a real control (the mute switch).
+ */
+#define ZXR_LINE_IN_PIN_ON	(AC_PINCTL_IN_EN | AC_PINCTL_VREF_80)
+#define ZXR_MIC_BOOST_MAX	3 /* +30 dB */
+
 /* ZxR-only runtime state (chip->zxr); the family state is struct z_state. */
 struct zxr_state {
 	bool		optical_ready;
diff --git a/cards/z/zxr/zxr_core.c b/cards/z/zxr/zxr_core.c
index 1b8e386..b96a2ca 100644
--- a/cards/z/zxr/zxr_core.c
+++ b/cards/z/zxr/zxr_core.c
@@ -10,61 +10,7 @@
 
 MODULE_INFO(zxr_revision, "22");
 
-#define ZXR_MAIN_CAD		Z_MAIN_CAD
-#define ZXR_CODEC_ID		Z_CODEC_ID
-#define ZXR_CODEC_SUBSYS	Z_CODEC_SUBSYS_ZXR
-#define ZXR_DBPRO_SUBSYS	0x1102003f
-#define ZXR_FRONT_PIN		0x0b
-#define ZXR_REAR_HP_PIN		0x0f
-#define ZXR_ACM_HP_PIN		0x10
-#define ZXR_CENTER_LFE_PIN	0x10	/* same widget as the ACM headphone pin */
-#define ZXR_REAR_SURR_PIN	0x11
-#define ZXR_MIC_PIN		0x12
-#define ZXR_DAC			0x02
-#define ZXR_ACM_PIN_DAC		0x03	/* ZxR center/LFE DAC */
-#define ZXR_REAR_DAC		0x04	/* ZxR rear surround DAC */
-#define ZXR_DIRECT_DAC		0x06
-#define ZXR_DECODE_LOOP		0x0c
-#define ZXR_ADC			0x07
-#define ZXR_WUH_PIN		0x13
-#define ZXR_WUH_CONN		0x0a
-#define ZXR_SR_16		0x04
-#define ZXR_SR_44_1		0x08
-#define ZXR_SR_48		0x09
-#define ZXR_SR_88_2		0x0a
-#define ZXR_SR_96		0x0b
-#define ZXR_SR_192		0x0e
-#define ZXR_ROUTE_WORDS		256
-#define ZXR_VOLUME_MAX		0x5a /* 0 dB, 1 dB per step */
-#define ZXR_VOLUME_DEFAULT	(ZXR_VOLUME_MAX - 36)
-#define ZXR_GPIO_CTL		0x320
-#define ZXR_HP_GAIN_PIN		1
-#define ZXR_GPIO_CMD_MASK	(GENMASK(3, 0) | BIT(8))
-/*
- * Pin-sense bit 31 is the HDA presence-detect bit. The ACM jack is sampled
- * three times 10 ms apart and the majority is reported, so a single noisy
- * read cannot flip the read-only "Headphone Jack" control. Results are
- * cached for 250 ms because a control getter must not sleep on every poll.
- */
-#define ZXR_PIN_SENSE_PRESENT	BIT(31)
-#define ZXR_JACK_PIN		ZXR_ACM_HP_PIN
-#define ZXR_JACK_SAMPLES	3
-#define ZXR_JACK_SAMPLE_US	10000
-#define ZXR_JACK_SAMPLE_US_MAX	12000
-#define ZXR_JACK_CACHE_MS	250
-#define ZXR_HEADPHONE_PIN_ON	(AC_PINCTL_OUT_EN | AC_PINCTL_HP_EN)
-#define ZXR_CAPTURE_ZERO_DB	0x5a
-#define ZXR_CAPTURE_MAX		0x63 /* +9 dB */
-#define ZXR_LINE_IN_ADC		0x08 /* DBpro RCA line-in converter */
-#define ZXR_LINE_IN_PIN		0x11 /* DBpro RCA line-in pin (codec 2) */
-/*
- * ADC 0x08's input-amp register (caps 0x00031700: offset 0, 23 steps of
- * 0.75 dB) reads back exactly what is written but is not in the RCA audio
- * path: the captured level is identical at every step. Pin 0x11 has no
- * amp, so only its input enable is a real control (the mute switch).
- */
-#define ZXR_LINE_IN_PIN_ON	(AC_PINCTL_IN_EN | AC_PINCTL_VREF_80)
-#define ZXR_MIC_BOOST_MAX	3 /* +30 dB */
+static const struct snd_kcontrol_new zxr_headphone_jack;
 
 /*
  * Direct Stereo follows the output that was selected before it: Headphones
@@ -279,9 +225,6 @@ static int z_apply_infx(struct creative_chip *chip,
 static int z_outfx_restore(struct creative_chip *chip, bool speakers);
 static int z_headphone_config(struct creative_chip *chip);
 
-#include "../z_seq.c"
-#include "../z_fx.c"
-
 /* Direct Stereo's own output, independent of the Output Select value. */
 static const char * const zxr_direct_output_names[] = { "Headphones", "Speakers" };
 
@@ -373,7 +316,7 @@ static int zxr_add_playback_controls(struct creative_chip *chip)
 	int err = z_add_outfx_controls(chip);
 
 	err = err ?: snd_ctl_add(chip->card, snd_ctl_new1(&z_output, chip));
-	if (!err && zxr_direct_available(chip))
+	if (!err && z_direct_available(chip))
 		err = snd_ctl_add(chip->card,
 				  snd_ctl_new1(&zxr_direct_output, chip));
 	if (err)
@@ -897,3 +840,451 @@ const struct creative_board creative_board_zxr = {
 	.z = &z_cards[5],	/* the ZxR descriptor */
 	.ops = &zxr_ops,
 };
+
+/* Family volume hook: the ZxR's three output DACs. */
+static int z_set_dac_volume(struct creative_chip *chip, u8 nid,
+			    const u8 volume[2])
+{
+	u8 mute = chip->z.muted ? AC_AMP_MUTE : 0;
+	int err;
+
+	/*
+	 * Master Playback Switch is the DAC amp mute bit on the two channels,
+	 * not a DSP request: the gain word keeps the stored Master volume so
+	 * unmuting restores the same level without a volume round-trip.
+	 */
+	err = z_write(chip, nid, AC_VERB_SET_AMP_GAIN_MUTE,
+			AC_AMP_SET_OUTPUT | AC_AMP_SET_LEFT | mute | volume[0]);
+	return err ?: z_write(chip, nid, AC_VERB_SET_AMP_GAIN_MUTE,
+				AC_AMP_SET_OUTPUT | AC_AMP_SET_RIGHT | mute |
+				volume[1]);
+}
+
+int z_set_volume(struct creative_chip *chip, const u8 volume[2])
+{
+	int err;
+
+	/* Front and Center/Sub were already programmed by the stereo path. */
+	err = z_set_dac_volume(chip, ZXR_DAC, volume);
+	err = err ?: z_set_dac_volume(chip, ZXR_ACM_PIN_DAC, volume);
+	if (err)
+		return err;
+	/* Rear is new with 5.1. A missing/ asleep converter must not break
+	 * the stereo and headphone paths that do not use it.
+	 */
+	err = z_set_dac_volume(chip, ZXR_REAR_DAC, volume);
+	if (err)
+		dev_warn_ratelimited(chip->dev,
+				     "ZxR: rear DAC volume not applied (%d)\n", err);
+	return 0;
+}
+
+int z_unbind_playback(struct creative_chip *chip)
+{
+	int detach = 0, mute = 0, stop = 0;
+
+	lockdep_assert_held(&chip->z.mutex);
+	if (chip->zxr.direct_cleanup)
+		mute = z_set_output_pin(chip, zxr_direct_pin(chip), 0);
+	if (chip->z.playback_nid) {
+		detach = z_write(chip, chip->z.playback_nid,
+				   AC_VERB_SET_CHANNEL_STREAMID, 0);
+		if (!detach)
+			chip->z.playback_nid = 0;
+	}
+	if (chip->zxr.direct_cleanup) {
+		stop = z_stop_playback_route(chip);
+		chip->zxr.direct_cleanup = mute || stop;
+	}
+	if (mute || detach || stop)
+		dev_warn_ratelimited(chip->dev,
+				     "ZxR: unbind failed mute %d detach %d stop %d\n",
+				     mute, detach, stop);
+	return mute ?: detach ?: stop;
+}
+
+int z_bind_playback(struct creative_chip *chip, u16 format,
+			       u8 tag, unsigned int rate)
+{
+	bool direct = chip->z.output == Z_OUTPUT_DIRECT;
+	u8 nid = direct ? ZXR_DIRECT_DAC : ZXR_DAC;
+	u32 binding;
+	int err;
+
+	lockdep_assert_held(&chip->z.mutex);
+	/* Keep RCA off until the Direct clock, tag and routes are ready. */
+	if (chip->z.playback_nid && chip->z.playback_nid != nid) {
+		err = z_unbind_playback(chip);
+		if (err)
+			return err;
+	}
+	if (direct)
+		chip->zxr.direct_cleanup = true;
+	err = direct ? z_set_output_pin(chip, zxr_direct_pin(chip), 0) : 0;
+	if (direct)
+		err = err ?: z_wake_node(chip, nid, NULL);
+	/* The converter's SDnFMT carries the host channel count. Leave DSP
+	 * stream 0x14 at two channels: on the ZxR it is the DAC0 front L/R
+	 * stream (upstream sbz_connect_streams() always programs 2). The
+	 * firmware feeds the host's 6 channels to the DSP through stream
+	 * 0x05, and the processed DSP output (stream 0x0c) is already six.
+	 */
+	err = err ?: z_write(chip, nid, AC_VERB_SET_STREAM_FORMAT, format);
+	if (direct) {
+		err = err ?: z_write(chip, nid, AC_VERB_SET_DIGI_CONVERT_1, 0x15);
+		err = err ?: z_write(chip, nid, AC_VERB_SET_DIGI_CONVERT_2, 0x12);
+		err = err ?: z_write(chip, nid, AC_VERB_SET_DIGI_CONVERT_3, 0x80);
+		/* Windows clears the CA0132 decode-loop flag for this PCM. */
+		err = err ?: z_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET, ZXR_DECODE_LOOP);
+		err = err ?: z_stop_playback_route(chip);
+		err = err ?: zxr_direct_clock(chip, rate == 192000);
+	}
+	if (!err) {
+		/* A timeout can leave the tag programmed. Keep the NID for cleanup. */
+		chip->z.playback_nid = nid;
+		err = z_write(chip, nid, AC_VERB_SET_CHANNEL_STREAMID, tag << 4);
+	}
+	if (direct) {
+		err = err ?: z_read(chip, Z_MAIN_CAD, nid, AC_VERB_GET_CONV, 0, &binding);
+		if (!err && binding != (u32)tag << 4)
+			err = -EIO;
+		err = err ?: zxr_direct_route(chip, rate);
+		err = err ?: (chip->zxr.direct_hp ?
+			      zxr_enable_acm_hp_pins(chip) :
+			      zxr_enable_rca_pins(chip));
+		if (err) {
+			int detach = z_unbind_playback(chip);
+
+			dev_warn_ratelimited(chip->dev,
+					     "ZxR: Direct prepare failed (%d), cleanup %d\n",
+					     err, detach);
+		}
+	}
+	return err;
+}
+/*
+ * Read one pin's presence with a small majority-vote debounce. HDA pin
+ * sense is GET_PIN_SENSE (0xf09); bit 31 is presence detect, the low bits
+ * are the measured impedance. Callers hold zxr_mutex and have already
+ * checked that the codec is responsive.
+ */
+static int z_jack_sample_locked(struct creative_chip *chip, u8 nid,
+				  u32 *sense_out, bool *present)
+{
+	unsigned int i, present_samples = 0;
+	u32 sense = 0;
+	int err;
+
+	for (i = 0; i < ZXR_JACK_SAMPLES; i++) {
+		err = z_read(chip, Z_MAIN_CAD, nid,
+			       AC_VERB_GET_PIN_SENSE, 0, &sense);
+		if (err)
+			return err;
+		if (sense & ZXR_PIN_SENSE_PRESENT)
+			present_samples++;
+		if (i + 1 < ZXR_JACK_SAMPLES)
+			usleep_range(ZXR_JACK_SAMPLE_US,
+				     ZXR_JACK_SAMPLE_US_MAX);
+	}
+	if (sense_out)
+		*sense_out = sense;
+	*present = present_samples >= (ZXR_JACK_SAMPLES + 1) / 2;
+	return 0;
+}
+
+/* Cached ACM-jack presence for the read-only mixer control. */
+static int z_jack_present_locked(struct creative_chip *chip, bool *present)
+{
+	int err;
+
+	if (chip->z.jack_valid &&
+	    time_before(jiffies, chip->z.jack_sampled +
+				 msecs_to_jiffies(ZXR_JACK_CACHE_MS))) {
+		*present = chip->z.jack_present;
+		return 0;
+	}
+	err = z_jack_sample_locked(chip, ZXR_JACK_PIN, NULL, present);
+	if (err)
+		return err;
+	chip->z.jack_present = *present;
+	chip->z.jack_valid = true;
+	chip->z.jack_sampled = jiffies;
+	return 0;
+}
+
+/*
+ * Read-only headphone-jack presence. This is the Windows default behaviour:
+ * report the pin-sense state without changing Output Select, DAC2PORT or any
+ * relay. Windows' auto-mute is an opt-in control-panel policy
+ * (HeadphoneMuteSpeaker), not something the INF enables.
+ */
+static int z_jack_get(struct snd_kcontrol *kc,
+			struct snd_ctl_elem_value *value)
+{
+	struct creative_chip *chip = snd_kcontrol_chip(kc);
+	bool present = false;
+	int err;
+
+	mutex_lock(&chip->z.mutex);
+	if (creative_dead(chip) || READ_ONCE(chip->unloading)) {
+		err = -ENODEV;
+		goto out;
+	}
+	err = z_mixer_ready(chip);
+	if (!err) {
+		err = z_jack_present_locked(chip, &present);
+		if (err) {
+			/* A transient verb failure must not make the read-only
+			 * control unreadable; fall back to the last sample. */
+			if (!chip->z.jack_valid)
+				goto out;
+			present = chip->z.jack_present;
+			err = 0;
+		}
+	} else {
+		/* Keep the last known answer across suspend; no sample is
+		 * possible while the codec is not up. An unknown jack reads
+		 * as not present rather than making the control unreadable. */
+		present = chip->z.jack_valid && chip->z.jack_present;
+		err = 0;
+	}
+	value->value.integer.value[0] = present;
+out:
+	mutex_unlock(&chip->z.mutex);
+	return err;
+}
+
+static const struct snd_kcontrol_new zxr_headphone_jack = {
+	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
+	.name = "Headphone Jack",
+	.access = SNDRV_CTL_ELEM_ACCESS_READ,
+	.info = snd_ctl_boolean_mono_info,
+	.get = z_jack_get,
+};
+
+/* One pin or converter as the codec reports it; false when it does not
+ * answer (a sleeping/absent DBpro: skip that codec's remaining nodes). */
+static bool z_dbg_node(struct seq_file *m, struct creative_chip *chip,
+			 unsigned int cad, u8 nid, const char *label)
+{
+	u32 power = 0, ctl = 0, fmt = 0, conv = 0, sense = 0;
+	int ep, ec, ef, ev, es;
+
+	ep = z_read(chip, cad, nid, AC_VERB_GET_POWER_STATE, 0, &power);
+	if (ep) {
+		seq_printf(m, "  cad%u nid 0x%02x %-14s no response (%d)\n",
+			   cad, nid, label, ep);
+		return false;
+	}
+	ec = z_read(chip, cad, nid, AC_VERB_GET_PIN_WIDGET_CONTROL, 0, &ctl);
+	ef = z_read(chip, cad, nid, AC_VERB_GET_STREAM_FORMAT, 0, &fmt);
+	ev = z_read(chip, cad, nid, AC_VERB_GET_CONV, 0, &conv);
+	es = z_read(chip, cad, nid, AC_VERB_GET_PIN_SENSE, 0, &sense);
+	seq_printf(m, "  cad%u nid 0x%02x %-14s pwr 0x%02x%s ctl 0x%08x%s fmt 0x%04x%s conv 0x%08x%s sense 0x%08x%s\n",
+		   cad, nid, label, power & 0xf, z_power_is_d0(power) ? " D0" : "",
+		   ctl, ec ? "?" : "", fmt, ef ? "?" : "", conv, ev ? "?" : "",
+		   sense, es ? "?" : "");
+	return true;
+}
+
+static void z_dbg_sd(struct seq_file *m, struct creative_chip *chip,
+		       unsigned int base, const char *label)
+{
+	if (!base || base >= 0x4000)
+		return;
+	seq_printf(m, "  %-14s base 0x%03x ctl 0x%08x sts 0x%02x lpib 0x%08x cbl 0x%08x lvi 0x%04x fmt 0x%04x\n",
+		   label, base,
+		   creative_hda_readl(chip, base + AZX_REG_SD_CTL),
+		   readb(chip->hda_regs + base + AZX_REG_SD_STS),
+		   creative_hda_readl(chip, base + AZX_REG_SD_LPIB),
+		   creative_hda_readl(chip, base + AZX_REG_SD_CBL),
+		   creative_hda_readw(chip, base + AZX_REG_SD_LVI),
+		   creative_hda_readw(chip, base + AZX_REG_SD_FORMAT));
+}
+
+/*
+ * debugfs "state": the ZxR's pins, ADC converters and HDA stream
+ * descriptors, plus what the driver believes. Read-only: only GET verbs
+ * and SDn register reads, under zxr_mutex. A sleeping/absent DBpro is
+ * reported as one "no response" line, not probed node by node.
+ */
+static int z_dbg_state_show(struct seq_file *m, void *unused)
+{
+	struct creative_chip *chip = m->private;
+	static const struct {
+		u8 nid;
+		const char *name;
+	} main_pins[] = {
+		{ ZXR_FRONT_PIN, "front out" },
+		{ ZXR_REAR_HP_PIN, "rear headphone" },
+		{ ZXR_ACM_HP_PIN, "ACM hp/C-LFE" },
+		{ ZXR_REAR_SURR_PIN, "rear surround" },
+		{ ZXR_MIC_PIN, "mic in" },
+		{ ZXR_WUH_PIN, "What U Hear" },
+	}, main_adcs[] = {
+		{ ZXR_ADC, "mic ADC 0x07" },
+		{ Z_WUH_ADC, "WUH ADC 0x0a" },
+	}, dbpro_pins[] = {
+		{ 0x0c, "optical out" },
+		{ 0x0e, "optical in" },
+		{ 0x11, "RCA line in" },
+	}, dbpro_adcs[] = {
+		{ 0x09, "optical ADC 0x09" },
+		{ 0x08, "line ADC 0x08" },
+	};
+	bool dbpro_ok;
+	unsigned int i;
+	u16 gcap, statests;
+
+	if (!chip)
+		return -ENODEV;
+	gcap = creative_hda_readw(chip, AZX_REG_GCAP);
+	statests = creative_hda_readw(chip, AZX_REG_STATESTS);
+
+	mutex_lock(&chip->z.mutex);
+	seq_printf(m, "driver %s, %s\n", CREATIVE_DRV_VERSION,
+		   z_pcm_profile(chip)->tag);
+	seq_printf(m, "codecs: STATESTS 0x%04x, mask 0x%x, identified 0x%x\n",
+		   statests, READ_ONCE(chip->codec_mask),
+		   READ_ONCE(chip->codec_ok_mask));
+	seq_printf(m, "GCAP 0x%04x, input descriptors %u, playback base 0x%x\n",
+		   gcap, FIELD_GET(AZX_GCAP_ISS, gcap),
+		   chip->playback_stream_base);
+	seq_printf(m, "state: %s%s%s, output %s%s, pb fmt 0x%04x nid 0x%02x, cap fmt 0x%04x, WUH fmt 0x%04x\n",
+		   READ_ONCE(chip->suspended) ? "suspended" :
+		   READ_ONCE(chip->dsp_done) ? "up" : "down",
+		   chip->card_hung ? ", card STOPPED ANSWERING" : "",
+		   chip->card_gone ? ", card GONE" : "",
+		   chip->z.output == Z_OUTPUT_DIRECT ? "Direct Stereo" :
+		   chip->z.output == Z_OUTPUT_SPEAKERS ? "Speakers" : "Headphones",
+		   chip->z.output_valid ? "" : " (invalid)",
+		   READ_ONCE(chip->pb_format), chip->z.playback_nid,
+		   READ_ONCE(chip->cap_format), READ_ONCE(chip->z.wuh_format));
+	seq_printf(m, "optical: ready %d touched %d retry-blocked %d nonaudio %d\n",
+		   READ_ONCE(chip->zxr.optical_ready), chip->zxr.optical_touched,
+		   chip->zxr.optical_retry_blocked, chip->zxr.optical_nonaudio);
+	seq_printf(m, "DBpro: wakes %u, gone/failed %u, hotplug %u, optical-in %s, line-in %s\n",
+		   READ_ONCE(chip->zxr.dbpro_wakes),
+		   READ_ONCE(chip->zxr.dbpro_gone),
+		   READ_ONCE(chip->zxr.dbpro_hotplug),
+		   chip->xcap[ZXR_XCAP_OPTICAL_IN].substream ? "open" : "-",
+		   chip->xcap[ZXR_XCAP_LINE_IN].substream ? "open" : "-");
+
+	seq_puts(m, "streams (SD registers):\n");
+	z_dbg_sd(m, chip, chip->playback_stream_base, "playback");
+	z_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE, "mic capture");
+	z_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE + 0x20 * CREATIVE_WUH_STREAM_IDX,
+		   "What U Hear");
+	z_dbg_sd(m, chip, CREATIVE_OPT_STREAM_BASE, "optical out");
+	if (CREATIVE_CAP_STREAM_BASE + 0x20 < chip->playback_stream_base)
+		z_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE + 0x20,
+			   "optical in");
+	if (CREATIVE_CAP_STREAM_BASE + 0x60 < chip->playback_stream_base)
+		z_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE + 0x60, "line in");
+
+	if (READ_ONCE(chip->suspended) || chip->card_gone || chip->card_hung ||
+	    !chip->corb_buf) {
+		seq_puts(m, "codec state: not readable now (suspended, gone or not up)\n");
+		goto out;
+	}
+
+	seq_puts(m, "codec 1:\n");
+	for (i = 0; i < ARRAY_SIZE(main_pins); i++)
+		if (!z_dbg_node(m, chip, Z_MAIN_CAD, main_pins[i].nid,
+				  main_pins[i].name))
+			goto out;
+	for (i = 0; i < ARRAY_SIZE(main_adcs); i++)
+		if (!z_dbg_node(m, chip, Z_MAIN_CAD, main_adcs[i].nid,
+				  main_adcs[i].name))
+			goto out;
+
+	seq_puts(m, "codec 2 (DBpro):\n");
+	dbpro_ok = READ_ONCE(chip->codec_mask) & BIT(ZXR_DBPRO_CAD);
+	if (dbpro_ok)
+		for (i = 0; i < ARRAY_SIZE(dbpro_pins) && dbpro_ok; i++)
+			dbpro_ok = z_dbg_node(m, chip, ZXR_DBPRO_CAD,
+						dbpro_pins[i].nid,
+						dbpro_pins[i].name);
+	for (i = 0; i < ARRAY_SIZE(dbpro_adcs) && dbpro_ok; i++)
+		dbpro_ok = z_dbg_node(m, chip, ZXR_DBPRO_CAD,
+					dbpro_adcs[i].nid,
+					dbpro_adcs[i].name);
+	if (!dbpro_ok)
+		seq_puts(m, "  absent, asleep or not identified\n");
+out:
+	mutex_unlock(&chip->z.mutex);
+	return 0;
+}
+DEFINE_SHOW_ATTRIBUTE(z_dbg_state);
+
+/*
+ * debugfs "jack": debounced pin-sense presence for the two HP-configured
+ * pins. Read-only, like "state"; it updates the same cache the ALSA control
+ * uses but never touches routing, relays or DAC2PORT.
+ */
+static int z_dbg_jack_show(struct seq_file *m, void *unused)
+{
+	struct creative_chip *chip = m->private;
+	static const struct {
+		u8 nid;
+		const char *label;
+	} pins[] = {
+		{ ZXR_ACM_HP_PIN, "ACM headphone" },
+		{ ZXR_REAR_HP_PIN, "rear headphone" },
+	};
+	unsigned int i;
+	int err;
+
+	if (!chip)
+		return -ENODEV;
+
+	mutex_lock(&chip->z.mutex);
+	if (READ_ONCE(chip->suspended) || READ_ONCE(chip->unloading) ||
+	    pci_dev_is_disconnected(chip->pci) || creative_dead(chip) ||
+	    !chip->corb_buf) {
+		seq_puts(m, "jack: not readable now (suspended, gone or not up)\n");
+		goto out;
+	}
+	seq_printf(m, "debounce: %u samples, %u ms apart, cache %u ms\n",
+		   ZXR_JACK_SAMPLES, ZXR_JACK_SAMPLE_US / 1000,
+		   ZXR_JACK_CACHE_MS);
+	for (i = 0; i < ARRAY_SIZE(pins); i++) {
+		u32 sense = 0;
+		bool present = false;
+
+		err = z_jack_sample_locked(chip, pins[i].nid, &sense,
+					     &present);
+		if (err) {
+			seq_printf(m, "%s (nid 0x%02x): no response (%d)\n",
+				   pins[i].label, pins[i].nid, err);
+			continue;
+		}
+		if (pins[i].nid == ZXR_JACK_PIN) {
+			chip->z.jack_present = present;
+			chip->z.jack_valid = true;
+			chip->z.jack_sampled = jiffies;
+		}
+		seq_printf(m, "%s (nid 0x%02x): sense 0x%08x, present: %s\n",
+			   pins[i].label, pins[i].nid, sense,
+			   present ? "yes" : "no");
+	}
+out:
+	mutex_unlock(&chip->z.mutex);
+	return 0;
+}
+DEFINE_SHOW_ATTRIBUTE(z_dbg_jack);
+
+static void z_debugfs_init(struct creative_chip *chip)
+{
+	chip->dbg_dir = debugfs_create_dir(pci_name(chip->pci), NULL);
+	if (IS_ERR(chip->dbg_dir))
+		return;
+	debugfs_create_file("playback_stream_format", 0400, chip->dbg_dir, chip,
+			    &z_playback_stream_format_fops);
+	debugfs_create_file("cmd", 0600, chip->dbg_dir, chip,
+			    &z_dbg_cmd_fops);
+	debugfs_create_file("state", 0400, chip->dbg_dir, chip,
+			    &z_dbg_state_fops);
+	debugfs_create_file("jack", 0400, chip->dbg_dir, chip,
+			    &z_dbg_jack_fops);
+}
diff --git a/cards/z/zxr/zxr_data.c b/cards/z/zxr/zxr_data.c
index 90121fe..617df35 100644
--- a/cards/z/zxr/zxr_data.c
+++ b/cards/z/zxr/zxr_data.c
@@ -27,6 +27,13 @@ static const struct z_pincfg zxr_pincfgs[] = {
 /* ZxR codec 2 (DBpro): 0x0c out, 0x0e in. */
 static const struct z_optical zxr_optical = { 2, 0x0c, 0, 0x0e };
 
+/* Card PCM/optical hooks, defined with the other ZxR PCM code. */
+static bool zxr_optical_available(struct creative_chip *chip);
+static int zxr_optical_setup(struct creative_chip *chip);
+static void zxr_optical_error_locked(struct creative_chip *chip, int err);
+static unsigned int zxr_xcap_idx_for_device(const struct creative_chip *chip,
+					    unsigned int device);
+
 
 /* ZxR family sequence hardware profile (C6b2). */
 static const struct z_seq_hw zxr_seq_hw = {
@@ -108,6 +115,10 @@ const struct z_pcm_profile zxr_pcm_profile = {
 	.pcm0_name = "ZxR ACM",
 	.wuh_name = "ZxR What U Hear",
 	.xcap_desc = z_xcap_desc,
+	.xcap_idx_for_device = zxr_xcap_idx_for_device,
+	.optical_available = zxr_optical_available,
+	.optical_setup = zxr_optical_setup,
+	.optical_error = zxr_optical_error_locked,
 };
 
 enum z_outfx_type {
@@ -128,7 +139,6 @@ struct z_outfx_param {
  */
 #define Z_EQ_SWITCH 0x09
 #define Z_EQ_FIRST 0x0a
-#define Z_EQ_VALUES 11
 /* Software controls above the last headphone effect request (0x19). */
 #define Z_SBX_MASTER 0x1a
 #define Z_EQ_PRESET (Z_SBX_MASTER + 1)
@@ -293,9 +303,7 @@ static const char * const zxr_eq_names[] = {
 };
 static_assert(ARRAY_SIZE(zxr_eq_names) == ARRAY_SIZE(zxr_eq_curves) + 1);
 
-static const struct {
-	s16 min, max, step;
-} zxr_outfx_ranges[] = {
+static const struct z_outfx_range zxr_outfx_ranges[] = {
 	[Z_FX_SWITCH]  = { 0, 1 },
 	[Z_FX_PERCENT] = { 0, 100 },
 	[Z_FX_MODE]    = { 0, ARRAY_SIZE(zxr_sv_modes) - 1 },
@@ -309,6 +317,28 @@ static const struct {
 				 Z_SPK_XOVER_STEP },
 };
 
+const struct z_outfx_tables *z_outfx_tables(const struct creative_chip *chip)
+{
+	static const struct z_outfx_tables tables = {
+		.params = zxr_outfx_params,
+		.param_count = ARRAY_SIZE(zxr_outfx_params),
+		.eq_curves = zxr_eq_curves,
+		.eq_curve_count = ARRAY_SIZE(zxr_eq_curves),
+		.eq_names = zxr_eq_names,
+		.eq_name_count = ARRAY_SIZE(zxr_eq_names),
+		.eq_scout = zxr_eq_scout,
+		.sv_modes = zxr_sv_modes,
+		.sv_mode_count = ARRAY_SIZE(zxr_sv_modes),
+		.spk_names = zxr_spk_names,
+		.spk_cfgs = zxr_spk_cfgs,
+		.spk_count = ARRAY_SIZE(zxr_spk_names),
+		.ranges = zxr_outfx_ranges,
+	};
+
+	(void)chip;
+	return &tables;
+}
+
 static int zxr_line_in_mute_get(struct snd_kcontrol *kc,
 				struct snd_ctl_elem_value *value);
 static int zxr_line_in_mute_put(struct snd_kcontrol *kc,
diff --git a/cards/z/zxr/zxr_pcm.c b/cards/z/zxr/zxr_pcm.c
index 0828d2d..edaea1b 100644
--- a/cards/z/zxr/zxr_pcm.c
+++ b/cards/z/zxr/zxr_pcm.c
@@ -7,6 +7,17 @@
 
 #define ZXR_OPTICAL_PIN		0x0c
 
+static unsigned int zxr_xcap_idx_for_device(const struct creative_chip *chip,
+					    unsigned int device)
+{
+	(void)chip;
+	if (device == ZXR_OPTICAL_IN_PCM)
+		return ZXR_XCAP_OPTICAL_IN;
+	if (device == ZXR_LINE_IN_PCM)
+		return ZXR_XCAP_LINE_IN;
+	return CREATIVE_XCAP_WUH;
+}
+
 static bool zxr_optical_available(struct creative_chip *chip)
 {
 	u16 gcap;
diff --git a/cards/z/zxr/zxr_seq.c b/cards/z/zxr/zxr_seq.c
index beaec87..1904d89 100644
--- a/cards/z/zxr/zxr_seq.c
+++ b/cards/z/zxr/zxr_seq.c
@@ -1,7 +1,29 @@
 // SPDX-License-Identifier: GPL-2.0-or-later
 // ZxR sequences adapted from Linux v7.3.3 sound/hda/codecs/ca0132.c.
 // Copyright (c) 2011 Creative Technology Ltd. (original CA0132 code)
-// Included by zxr_core.c for its CORB verb helpers.
+// Included by cards/z/z_family.c after z_seq.c; the family code reaches
+// these helpers through the generic wrappers declared in z.h.
+static int z_gpio_command(struct creative_chip *chip, u16 command);
+static int z_outfx_restore(struct creative_chip *chip, bool speakers);
+static int zxr_apply_headphone_load(struct creative_chip *chip);
+static void zxr_headphone_gain_notify(struct creative_chip *chip,
+				      bool was_valid, bool was_high);
+
+static void zxr_bar2_init(struct creative_chip *chip)
+{
+	static const struct { u16 offset; u32 value; } init[] = {
+		{ 0x400, 0 }, { 0x408, 0 }, { 0x40c, 0 },
+		{ 0x01c, 0x00880480 }, { 0xc0c, 0x80 },
+		{ 0xc00, 0x30 }, { 0xc04, 0 }, { 0xc0c, 0 },
+		{ 0xc0c, 3 }, { 0xc0c, 3 }, { 0xc0c, 3 },
+		{ 0xc08, 1 }, { 0xc08, 0xf1 }, { 0xc08, 1 },
+		{ 0xc08, 0xc7 }, { 0xc08, 0xc1 }, { 0xc04, 0x80 },
+	};
+	unsigned int i;
+
+	for (i = 0; i < ARRAY_SIZE(init); i++)
+		creative_ext_writel(chip, init[i].offset, init[i].value);
+}
 
 static int z_mute_pins(struct creative_chip *chip)
 {
@@ -753,3 +775,9 @@ static int zxr_route_init(struct creative_chip *chip, int *clock_err)
 	}
 	return err;
 }
+
+/* Family hook: pick the card's Direct output pin pair. */
+int z_select_direct_output(struct creative_chip *chip, bool hp)
+{
+	return hp ? zxr_select_acm_hp(chip) : zxr_select_rca(chip);
+}
```

---

## 5. Verification performed

All commands ran in temporary worktrees; the live checkout was not modified.

```sh
cd /home/darknik/work/zxr-final
git worktree add --detach /tmp/opencode/03k-wt 36a61c4
cd /tmp/opencode/03k-wt
git apply --check /tmp/03k-r3-over-r5.patch     # rc 0
git apply /tmp/03k-r3-over-r5.patch

# audit (source only)
tests/z-family-names.sh                          # PASS, 0

# normal build, then W=1 from clean
make -s -C /lib/modules/$(uname -r)/build M=$PWD modules
make -s -C /lib/modules/$(uname -r)/build M=$PWD clean
make -s -C /lib/modules/$(uname -r)/build M=$PWD W=1 modules
git diff --check

# freshness check: apply the generated patch to a second clean worktree
git worktree add --detach /tmp/opencode/03k-check 36a61c4
cd /tmp/opencode/03k-check
git apply --check /tmp/03k-r3-over-r5.patch      # rc 0
git apply /tmp/03k-r3-over-r5.patch
git diff | sha256sum                             # equals the patch sha256
tests/z-family-names.sh                          # PASS, 0
```

Observed:

| Check | Result |
|---|---|
| before audit on `36a61c4` | FAIL, 9 files, 3 clean, 136 offending lines |
| apply-check on `36a61c4` | rc 0 |
| apply-check on tip (`1fee56e`/`8d54416`) | rc 0 |
| after audit | PASS, 9/9 files clean |
| normal build | rc 0, 9,234,872-byte `.ko` |
| `make W=1` clean | rc 0; only pre-existing `ae9_core.c:593` |
| `git diff --check` | rc 0 |
| regenerated patch identity | `git diff` sha256 == patch sha256 |
| new warnings/errors | none |
| added/deleted files | none (`zxr_data.c` already exists at R5) |

`cards/z/zxr/` remains card code and keeps `zxr_*`/`ZXR_*` names; it is not
scanned by the audit. Only `creative_zxr_pcm_init` and
`creative_zxr_optical_shutdown` remain in the repository
(`cards/common/creative.h`, `cards/z/zxr/zxr_pcm.c`, `zxr_core.c`), all
outside the scanned family set.

### 5.1 ZxR acceptance gate

```sh
cd /tmp/opencode/03k-wt
tests/zxr-acceptance.sh --read-only
```

Result: **rc 0**, 12 steps (7 PASS, 0 FAIL, 5 SKIP), 87 checks PASS,
0 FAIL, 5 SKIP. The card `ZxR` was present and the loaded
`snd_hda_codec_creative` was the running module; the read-only gate exercised
the live card's state and the offline encoder, not the worktree-built `.ko`.
Full hardware acceptance, module reload and mixer writes were not run.

---

## 6. Remaining risks

1. **Hardware not exercised on the rebuilt module.** The only runtime check
   was `--read-only` against the already-loaded module. The include-order
   move changes which object contains `zxr_pcm.c`, so a full reload gate is
   required before trusting it (see §7).
2. **Object ownership moved.** `zxr_pcm.c` now compiles into
   `creative_core.o` (via `z_family.c`) instead of `pcm.o`. It depends on the
   newly exported `creative_pcm_track`, `creative_spdif_*`,
   `creative_opt_iec958_new`, `struct creative_xcap` and the `CREATIVE_*`
   constants. Any future use of another private `cards/common/pcm.c` symbol
   will fail at link time; do not re-include it elsewhere (duplicate
   symbols).
3. **Include order is load-bearing.** `zxr_data.c` must precede `z_cards.c`;
   `z_seq.c` must precede `zxr_seq.c`; `z_fx.c` and `zxr_pcm.c` must precede
   `zxr_core.c`. `z_seq.c` forward-declares `z_apply_infx()` and
   `zxr_seq.c` declares `z_gpio_command`, `z_outfx_restore`,
   `zxr_apply_headphone_load` and `zxr_headphone_gain_notify`. Reordering
   breaks the build or silently changes static visibility.
4. **`z_outfx_tables()` is ZxR-only today.** It returns the ZxR table object
   for every chip whose `.fx` is non-NULL. A future card with an FX profile
   must add its own accessor/table; otherwise it silently gets ZxR tables.
5. **Descriptor row is a header macro over statics.** `Z_CARD_ROW_ZXR`
   expands `zxr_pincfgs`, `zxr_fx_profile`, `zxr_pcm_profile`,
   `zxr_seq_hw` and `zxr_optical`; it is only valid in the unity TU after
   `zxr_data.c`. Expanding it from another TU will not compile.
6. **Audit scope.** `creative_zxr_pcm_init` / `creative_zxr_optical_shutdown`
   remain in `zxr_pcm.c`/`creative.h`; they are card-local and outside the
   scanned family set. Expanding the audit to `cards/z/zxr/` would report
   them and the intentional card names.
7. **Concurrent branch movement.** The branch advanced from `36a61c4` to
   `8d54416` (docs only) during this work, and other docs were modified in the
   live checkout. Re-run `git apply --check` immediately before committing if
   source changes again.
8. **No new token diff in this step.** The rebase is mechanical and the
   audit/build are clean [E]; the 03j token-for-token proof is relied on for
   the moved blocks [D].

---

## 7. Acceptance gate to run before release

Not run here (no reload/QEMU by instruction). Because this touches the
core/PCM include order and moves live control/debugfs code, rerun the full
gate:

```sh
make -j4
tests/z-family-smoke.sh
tests/zxr-acceptance.sh --read-only
amixer -c ZxR scontrols > /tmp/after.scontrols
diff -u /tmp/before.scontrols /tmp/after.scontrols      # must be empty
tests/zxr-acceptance.sh --with-hardware --release-pipewire
(cd ../sbc && python3 -m unittest discover -s tests -q)
(cd ../audiomon && python3 -m unittest discover -s tests -q)
tests/zxr-testsuite.sh --strict-parity
```

Expected: last recorded **288 PASS / 0 FAIL** acceptance (R5 recorded 295);
smoke **74 controls**, 48 kHz playback, **4 capture devices**; strict parity
**79 PASS / 0 FAIL / 3 SKIP**; SBC 612 OK; AudioMon 149 OK; `z_probe_ready=8`;
same `ZxR:` log lines and no `WARNING`/`BUG`/`Oops`/timeout.

Specific things to confirm after reload:

* `amixer -c ZxR scontrols` byte-identical to the pre-R3-remainder baseline;
  `Rear RCA In Mute Switch` still fourth among capture controls.
* `Output Select` still offers Headphones/Speakers/Direct Stereo; `Direct
  Output`, `ACM 600 Ohm Gain`, `Headphone Jack` unchanged.
* PCM map unchanged: Direct 1, WUH 2, optical in 3, optical out 4,
  passthrough 5, PCM 0 six-channel.
* debugfs has exactly `playback_stream_format`, `cmd`, `state`, `jack`;
  `state` still starts with `driver 0.14.0-zxr, ZxR`.
* 10 unload/reload cycles: no BDL/DMA leak, clean dmesg.

---

## 8. Rollback

```sh
git apply -R /tmp/03k-r3-over-r5.patch
make -j4
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative
```

or revert the commit carrying this patch. The reverse patch restores the two
direct includes, the family-held helpers, the original `z_cards.c` row and
`z_core.c` blocks. R5 renames and the R3 data move stay applied; no firmware,
mixer format or persistent state changes. Rollback only affects the Z-family
path.

---

## 9. Reproduce

```sh
cd /home/darknik/work/zxr-final
git worktree add --detach /tmp/opencode/03k-repro 36a61c4
cd /tmp/opencode/03k-repro
awk '/^```diff$/{f=1;next} f&&/^```$/{exit} f' \
    /home/darknik/work/zxr-final/docs/dev/reverse/03k-r3-over-r5.md \
    > /tmp/03k-r3-over-r5.patch
git apply --check /tmp/03k-r3-over-r5.patch
git apply /tmp/03k-r3-over-r5.patch
tests/z-family-names.sh
make -s -C /lib/modules/$(uname -r)/build M=$PWD modules
```
