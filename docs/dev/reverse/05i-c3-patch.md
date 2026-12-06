# 05i — C3 InFX patch (apply-checkable)

Status: read-only plan/patch, 2026-12-06. No driver source in
`/home/darknik/work/zxr-final` was modified, no QEMU/VM. The patch was
generated and built in a detached worktree at the same HEAD.

Basis: `sb-refactor` at `3e234be` (`z: link the ZxR board to its
descriptor`) plus the current uncommitted `z.h`/`z_cards.c`/`z_family.c`/
`z/z.c` changes (the 04c route/GPIO/optical data), after C1b/C2 and
`9b484f9` (type-verbs).

`git apply --check` against `/home/darknik/work/zxr-final` (current
working tree, including the uncommitted 04c files): **exit 0, no output**.
`make -j4` in the worktree: **clean**, including `creative_core.o` and
`snd-hda-codec-creative.ko`.

## 1. Review against 05h

| 05h requirement | Patch | Verdict |
| --- | --- | --- |
| Move all 440 lines of `cards/z/zxr/zxr_infx.c` to `cards/z/z_fx.c` | rename with 88% similarity; only the listed edits | **done** |
| Replace `zxr_core.c` include | `zxr_seq.c`, `zxr_fx.c`, `../z_fx.c`, `zxr_outfx.c` | **done** |
| Card-only profile/defaults via `struct z_fx_profile` / `z_card_desc.fx` | new `struct z_fx_profile`, `.fx` in descriptor, `cards/z/zxr/zxr_fx.c` | **done** |
| Z/Zx/Z SE `fx = NULL` until measured | only the ZxR descriptor gets `.fx`; other descriptors stay NULL | **done** |
| ZxR keeps the existing 19 controls | `zxr_add_controls()` loops only when `z_fx_infx_available()` | **done** |
| Replace AE `fx_f32` | local `z_fx_f32()` with the same IEEE-754 conversion | **done** |
| Hard-coded `ZxR:` logs | `z_fx_tag(chip)` returns the descriptor name | **done**, log text changes |
| No new AE cap/API | no `creative_has(CREATIVE_CAP_*)`; uses `z_has_cap(Z_CAP_CV)` | **done** |

Expected differences from 05h:

- 05h proposed a `Z_FX_INFX_*` control mask; the patch uses the simpler
  `bool infx` + `bool mic_eq` in `struct z_fx_profile`. ZxR sets both;
  NULL cards get neither. This is sufficient for C3.
- Logs now read `Sound Blaster ZxR: InFX ...` instead of `ZxR: InFX ...`.
  No test greps those strings (`grep -rn 'ZxR: InFX' tests` returns
  nothing), but a human log comparison will see the longer tag.
- `zxr_infx_defaults` moves to `cards/z/zxr/zxr_fx.c`; `zxr_bringup()`
  still uses it because the worktree includes `zxr_fx.c` in the same TU.
  When C8 moves bring-up, change that one assignment to a family helper.
- C2b's duplicate `z_state` fields are unrelated to this patch; they remain
  in `z.h` if still present. C3 does not depend on them.

Type-verbs (`9b484f9`) is untouched: `z_send_type_verbs()` remains in
`zxr_seq.c`, still called before `creative_corb_init()`. C6 must move it
with the sequence code; C3 does not.

## 2. Exact patch

Save as `/tmp/c3.patch`, then:

```sh
cd /home/darknik/work/zxr-final
git apply --check /tmp/c3.patch
git apply /tmp/c3.patch
```

```diff
diff --git a/cards/z/z.h b/cards/z/z.h
index 123db29..97fd466 100644
--- a/cards/z/z.h
+++ b/cards/z/z.h
@@ -124,6 +124,16 @@ struct zxr_infx_state {
 	s16 value[ZXR_INFX_COUNT];
 };
 
+/*
+ * Card-only FX capability/defaults. ZxR has the measured InFX map; a card
+ * with .fx == NULL exposes no InFX controls and applies no requests.
+ */
+struct z_fx_profile {
+	const struct zxr_infx_state *infx_defaults;
+	bool infx;
+	bool mic_eq;
+};
+
 
 /* Family Z state (chip->z; chip->zxr is the temporary alias). */
 struct z_state {
@@ -245,6 +255,7 @@ struct z_card_desc {
 	const char	*name;		/* card shortname */
 	const char	*driver_id;	/* card->driver, e.g. SB-ZxR */
 	u32		z_caps;		/* Z_CAP_* only; never CREATIVE_CAP_* */
+	const struct z_fx_profile *fx;	/* card-only InFX/FX profile, NULL = none */
 	const struct z_pincfg *pincfg;
 	unsigned int	pincfg_count;
 	const struct z_gpio *gpio;
@@ -271,6 +282,7 @@ struct z_card_desc {
 
 extern const struct z_card_desc z_cards[];
 extern const unsigned int z_card_count;
+extern const struct z_fx_profile zxr_fx_profile;
 
 const struct z_card_desc *z_card_by_pci(u16 subsys);
 const struct z_card_desc *z_card_by_codec(u32 ssid);
diff --git a/cards/z/z_cards.c b/cards/z/z_cards.c
index bb21471..d8b8dc0 100644
--- a/cards/z/z_cards.c
+++ b/cards/z/z_cards.c
@@ -66,6 +66,7 @@ const struct z_card_desc z_cards[] = {
 	{ .id = Z_CARD_ZXR, .pci_subsys = 0x0033, .codec_ssid = 0x11020033,
 	  .name = "Sound Blaster ZxR", .driver_id = "SB-ZxR",
 	  .z_caps = Z_ZXR_Z_CAPS,
+	  .fx = &zxr_fx_profile,
 	  .pincfg = zxr_pincfgs, .pincfg_count = ARRAY_SIZE(zxr_pincfgs),
 	  .gpio = NULL, .optical = &zxr_optical,
 	  .out_pins = { 2, 3, 5 }, .out_spk = { 1, 1, 0 },
diff --git a/cards/z/zxr/zxr_infx.c b/cards/z/z_fx.c
similarity index 88%
rename from cards/z/zxr/zxr_infx.c
rename to cards/z/z_fx.c
index 8ea34ad..a47a9ec 100644
--- a/cards/z/zxr/zxr_infx.c
+++ b/cards/z/z_fx.c
@@ -1,5 +1,7 @@
 // SPDX-License-Identifier: GPL-2.0-or-later
-// ZxR CrystalVoice mixer settings and application to the microphone path.
+// Z-family CrystalVoice/InFX controls and application to the microphone path.
+// The ZxR profile lives in cards/z/zxr/zxr_fx.c; cards without a profile
+// (Z/Zx/Z SE until measured) expose no InFX controls and apply no requests.
 
 #define ZXR_CV_MODULE		0x95
 #define ZXR_CV_AEC		0x00
@@ -25,15 +27,52 @@
 #define ZXR_MICEQ_GAIN_MIN	(-120)	/* tenths of a dB */
 #define ZXR_MICEQ_GAIN_MAX	120
 
-static const struct zxr_infx_state zxr_infx_defaults = {
-	.value = {
-		[ZXR_INFX_NR] = 1,
-		[ZXR_INFX_AEC] = 1,
-		[ZXR_INFX_NR_LEVEL] = 50,
-		[ZXR_INFX_SVM_LEVEL] = 74,
-		[ZXR_INFX_FOCUS_WIDTH] = 30,
-	},
-};
+/* num/den as IEEE-754 single bits, without the FPU.  Same conversion as the
+ * AE family's fx_f32(), kept local so z_fx.c does not depend on AE code.
+ * |num/den| >= 2^-16.
+ */
+static u32 z_fx_f32(s32 num, u32 den)
+{
+	u64 q;
+	u32 sign = num < 0 ? BIT(31) : 0, mant;
+	int p, e;
+
+	if (!num)
+		return 0;
+	q = div_u64((u64)abs(num) << 40, den);
+	p = fls64(q) - 1;
+	e = p - 40;
+	if (p > 23)
+		mant = (u32)((q + (1ULL << (p - 24))) >> (p - 23));
+	else
+		mant = (u32)(q << (23 - p));
+	if (mant >> 24) {
+		mant >>= 1;
+		e++;
+	}
+	return sign | ((u32)(e + 127) << 23) | (mant & 0x7fffff);
+}
+
+static const struct z_fx_profile *z_fx_profile(const struct creative_chip *chip)
+{
+	const struct z_card_desc *d = z_card(chip);
+
+	return d ? d->fx : NULL;
+}
+
+static bool z_fx_infx_available(const struct creative_chip *chip)
+{
+	const struct z_fx_profile *p = z_fx_profile(chip);
+
+	return z_has_cap(chip, Z_CAP_CV) && p && p->infx;
+}
+
+static const char *z_fx_tag(const struct creative_chip *chip)
+{
+	const struct z_card_desc *d = z_card(chip);
+
+	return d && d->name ? d->name : "Z-family";
+}
 
 static int zxr_voice_switch(struct creative_chip *chip, u8 request, bool on)
 {
@@ -109,7 +148,7 @@ static int zxr_miceq_apply(struct creative_chip *chip, const s16 *next,
 			continue;
 		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE,
 					    ZXR_CV_MICEQ_BAND0 + i,
-					    fx_f32(next[id], 10));
+					    z_fx_f32(next[id], 10));
 	}
 	if (!err && enable)
 		err = zxr_voice_switch(chip, ZXR_CV_MICEQ, true);
@@ -142,7 +181,7 @@ static int zxr_program_voice(struct creative_chip *chip, const s16 *next,
 	err = zxr_voice_morph(chip, next, old);
 	if (zxr_voice_param_changed(old, next, ZXR_INFX_NR, ZXR_INFX_NR_LEVEL))
 		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, ZXR_CV_NR_LEVEL,
-					   fx_f32(next[ZXR_INFX_NR_LEVEL], 100));
+					   z_fx_f32(next[ZXR_INFX_NR_LEVEL], 100));
 	if (zxr_voice_changed(old, next, ZXR_INFX_NR)) {
 		err = err ?: zxr_voice_switch(chip, ZXR_CV_NR, next[ZXR_INFX_NR]);
 		err = err ?: zxr_effect_scp(chip, 0x47, 0x00,
@@ -152,7 +191,7 @@ static int zxr_program_voice(struct creative_chip *chip, const s16 *next,
 		err = err ?: zxr_voice_switch(chip, ZXR_CV_AEC, next[ZXR_INFX_AEC]);
 	if (zxr_voice_param_changed(old, next, ZXR_INFX_SVM, ZXR_INFX_SVM_LEVEL))
 		err = err ?: zxr_effect_scp(chip, ZXR_CV_MODULE, ZXR_CV_SVM_LEVEL,
-					   fx_f32(next[ZXR_INFX_SVM_LEVEL], 100));
+					   z_fx_f32(next[ZXR_INFX_SVM_LEVEL], 100));
 	if (zxr_voice_changed(old, next, ZXR_INFX_SVM))
 		err = err ?: zxr_voice_switch(chip, ZXR_CV_SVM, next[ZXR_INFX_SVM]);
 	if (next[ZXR_INFX_FOCUS] && zxr_voice_changed(old, next, ZXR_INFX_FOCUS))
@@ -163,7 +202,8 @@ static int zxr_program_voice(struct creative_chip *chip, const s16 *next,
 					   creative_int_f32(next[ZXR_INFX_FOCUS_WIDTH]));
 	if (zxr_voice_changed(old, next, ZXR_INFX_FOCUS))
 		err = err ?: zxr_voice_switch(chip, ZXR_CV_FOCUS, next[ZXR_INFX_FOCUS]);
-	err = err ?: zxr_miceq_apply(chip, next, old);
+	if (z_fx_profile(chip)->mic_eq)
+		err = err ?: zxr_miceq_apply(chip, next, old);
 	return err;
 }
 
@@ -207,6 +247,8 @@ static int zxr_apply_infx(struct creative_chip *chip,
 	int err, restore;
 
 	lockdep_assert_held(&chip->z.mutex);
+	if (!z_fx_infx_available(chip))
+		return 0;
 	if (!next.value[ZXR_INFX_MASTER]) {
 		next.value[ZXR_INFX_NR] = 0;
 		next.value[ZXR_INFX_AEC] = 0;
@@ -229,8 +271,8 @@ static int zxr_apply_infx(struct creative_chip *chip,
 					  reroute ? NULL : next.value, binding);
 		zxr_route_valid(chip, old && !restore);
 		if (restore)
-			dev_warn(chip->dev, "ZxR: InFX rollback failed (%d)\n",
-				 restore);
+			dev_warn(chip->dev, "%s: InFX rollback failed (%d)\n",
+				 z_fx_tag(chip), restore);
 		else
 			chip->z.infx_applied = previous;
 		return err;
@@ -239,15 +281,17 @@ static int zxr_apply_infx(struct creative_chip *chip,
 	chip->z.infx_applied = next;
 	zxr_route_valid(chip, true);
 	if (zxr_voice_changed(old, next.value, ZXR_INFX_MASTER))
-		dev_info(chip->dev, "ZxR: InFX %s (ADC stream/channel %#x)\n",
+		dev_info(chip->dev, "%s: InFX %s (ADC stream/channel %#x)\n",
+			 z_fx_tag(chip),
 			 next.value[ZXR_INFX_MASTER] ? "enabled" : "disabled",
 			 binding);
 	if (zxr_voice_changed(old, next.value, ZXR_INFX_NR))
-		dev_info(chip->dev, "ZxR: Noise Reduction %s (level %u%%)\n",
+		dev_info(chip->dev, "%s: Noise Reduction %s (level %u%%)\n",
+			 z_fx_tag(chip),
 			 next.value[ZXR_INFX_NR] ? "enabled" : "disabled",
 			 next.value[ZXR_INFX_NR_LEVEL]);
 	if (zxr_voice_changed(old, next.value, ZXR_INFX_MICEQ))
-		dev_info(chip->dev, "ZxR: Mic EQ %s\n",
+		dev_info(chip->dev, "%s: Mic EQ %s\n", z_fx_tag(chip),
 			 next.value[ZXR_INFX_MICEQ] ? "enabled" : "disabled");
 	return 0;
 }
diff --git a/cards/z/zxr/zxr_core.c b/cards/z/zxr/zxr_core.c
index 17820f6..09f4eea 100644
--- a/cards/z/zxr/zxr_core.c
+++ b/cards/z/zxr/zxr_core.c
@@ -573,7 +573,8 @@ static int zxr_outfx_restore(struct creative_chip *chip, bool speakers);
 static int zxr_headphone_config(struct creative_chip *chip);
 
 #include "zxr_seq.c"
-#include "zxr_infx.c"
+#include "zxr_fx.c"
+#include "../z_fx.c"
 #include "zxr_outfx.c"
 
 int creative_zxr_unbind_playback(struct creative_chip *chip)
@@ -1909,9 +1910,10 @@ static int zxr_add_controls(struct creative_chip *chip)
 	for (i = 0; !err && i < ARRAY_SIZE(zxr_capture_controls); i++)
 		err = snd_ctl_add(chip->card,
 				  snd_ctl_new1(&zxr_capture_controls[i], chip));
-	for (i = 0; !err && i < ARRAY_SIZE(zxr_infx_controls); i++)
-		err = snd_ctl_add(chip->card,
-				  snd_ctl_new1(&zxr_infx_controls[i], chip));
+	if (z_fx_infx_available(chip))
+		for (i = 0; !err && i < ARRAY_SIZE(zxr_infx_controls); i++)
+			err = snd_ctl_add(chip->card,
+					  snd_ctl_new1(&zxr_infx_controls[i], chip));
 	if (err)
 		return err;
 
diff --git a/cards/z/zxr/zxr_fx.c b/cards/z/zxr/zxr_fx.c
new file mode 100644
index 0000000..96bf723
--- /dev/null
+++ b/cards/z/zxr/zxr_fx.c
@@ -0,0 +1,22 @@
+// SPDX-License-Identifier: GPL-2.0-or-later
+// ZxR-only InFX/CrystalVoice profile and defaults.
+//
+// The family implementation is cards/z/z_fx.c. A card without a profile
+// (Z/Zx/Z SE until measured) exposes no InFX controls and applies no
+// requests. The ZxR keeps the existing 19 controls and defaults.
+
+static const struct zxr_infx_state zxr_infx_defaults = {
+	.value = {
+		[ZXR_INFX_NR] = 1,
+		[ZXR_INFX_AEC] = 1,
+		[ZXR_INFX_NR_LEVEL] = 50,
+		[ZXR_INFX_SVM_LEVEL] = 74,
+		[ZXR_INFX_FOCUS_WIDTH] = 30,
+	},
+};
+
+const struct z_fx_profile zxr_fx_profile = {
+	.infx_defaults = &zxr_infx_defaults,
+	.infx = true,
+	.mic_eq = true,
+};
```

## 3. Build and acceptance gate

After `git apply`:

```sh
make -j4
sudo make -C /lib/modules/$(uname -r)/build M=$PWD modules_install
sudo modprobe -r snd-hda-codec-creative 2>/dev/null
sudo modprobe snd-hda-codec-creative
tests/zxr-acceptance.sh --with-hardware --release-pipewire
cd ../sbc && python3 -m unittest discover -s tests -q
cd ../audiomon && python3 -m unittest discover -s tests -q
```

Expected:

- Build clean. In the worktree, `make -j4` compiled `creative_core.o` and
  linked `snd-hda-codec-creative.ko` with no `WARNING`.
- `dmesg` still shows `Z: codec-type ZxR, 20 dwords` (type-verbs) and
  `ZxR: DSP ready (ctefx.bin, 0x40004 = 1)`.
- InFX logs now use the descriptor name, e.g.
  `Sound Blaster ZxR: InFX enabled (ADC stream/channel 0x20)`,
  `Sound Blaster ZxR: Noise Reduction enabled (level 50%)`,
  `Sound Blaster ZxR: Mic EQ enabled`. No test greps the old `ZxR:` text
  (`grep -rn 'ZxR: InFX' tests` returns nothing).
- `amixer -c ZxR scontrols` has the same 19 InFX controls in the same
  order: Enable InFX; NR switch/volume; AEC; SVM switch/volume; Voice
  Focus switch/volume; Voice Morphing switch/preset; Mic EQ switch and
  eight bands.
- `tests/zxr-acceptance.sh` baseline: **288 PASS** (from `9b484f9`),
  SBC 612, AudioMon 149; no new FAIL/SKIP for a previous PASS.
- `tests/zxr-v6-miceq.sh` and `tests/zxr-v4-controls.sh` pass; no capture
  xrun/route failure in the mic tests.

The patch is a pure ownership/gating change for ZxR: the profile is
attached, so the same controls are added and the same SCP requests run.

### Rollback

- `git apply -R /tmp/c3.patch` restores `zxr_infx.c`, the old include and
  the old `fx_f32` calls. Rebuild and reload.
- No state layout, on-disk format or module-option change. If a card was
  left with an InFX route bound, reload the module or power-cycle; no
  QEMU.
- Type-verbs remains independent; do not revert it for a C3 regression.

## 4. AE/Z leak audit

| Item | Before | After C3 |
| --- | --- | --- |
| `fx_f32()` from `cards/ae/ae_fx.c` | InFX used AE helper | replaced by local `z_fx_f32()`; no AE call |
| `creative_int_f32()` core static | used by Voice Focus width | still used; visible through `creative_core.c` TU; export before C7 makes `z_fx.c` separate |
| `creative_voicefx_presets()` | common `dsp.c` | unchanged; safe |
| `Z_CAP_CV` | z cap, not AE | `z_fx_infx_available()` requires it plus a profile |
| Z/Zx/Z SE controls | none yet | `.fx = NULL` → no InFX controls, `zxr_apply_infx()` returns 0 |
| hard-coded `ZxR:` logs | InFX apply | descriptor name via `z_fx_tag()` |
| `ZXR_ADC`/`ZXR_MAIN_CAD` | card constants | still used; Z profile NULL means not reached; move to descriptor fields when a Z profile lands |
| `creative_is_zxr()`/`ZXR_*` in common | 50/11 refs | unchanged; C9 cleanup |

No new AE code or AE capability is introduced. The only remaining
cross-object dependency is `creative_int_f32()`, which is generic core
code, not AE.

## 5. Sources

- `05h-c3-infx.md` §2-4.
- Current tree `3e234be` plus the uncommitted 04c files; C1b `934b06c`, C2 `d095ec4`,
  type-verbs `9b484f9`.
- `cards/z/zxr/zxr_infx.c:1-440`; `zxr_core.c:575-577,1902-1923`;
  `z.h:113-115,205-230`; `z_cards.c:92-101`.
- `cards/ae/ae_fx.c:420` (`fx_f32`); `creative_core.c:3145`
  (`creative_int_f32`); `cards/common/dsp.c:3728`
  (`creative_voicefx_presets`).
- Patch generation: detached worktree at `3e234be` with the current
  uncommitted 04c files committed as a temporary base; `git diff` produced
  the 261-line patch; `git apply --check` in `/home/darknik/work/zxr-final`
  (current working tree) returned exit 0.
