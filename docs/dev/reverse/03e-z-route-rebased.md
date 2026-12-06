# 03e — Z route/BAR2/GPIO/PMR1/DAC2PORT rebased onto `e9139c0`

Read-only design + rebased patch. No driver source was edited in the live
tree; the patch was applied and built in a temporary archive of
`e9139c0`. No QEMU/VM.

Target: `e9139c0` ("z: move InFX into cards/z/z_fx.c (C3)"), which includes
`6d60386` ("z: add Z/Zx/Z SE pin, GPIO, delay and optical data (4e)").
Basis: [03d-z-route-patch.md](03d-z-route-patch.md),
[03b-z-verbs.md](03b-z-verbs.md), current `cards/z/z.h`,
`cards/z/z/z.c`, `cards/z/z_cards.c`, `cards/z/z_family.c`.

Legend: **[E]** observed, **[D]** derived, **[?]** unverified/stubbed.

---

## 0. Why the 03d patch does not apply directly

`e9139c0` changed the include order and the card data:

```c
/* cards/z/z_family.c at e9139c0 */
#include "z/z.c"          /* data first: z_pincfg_*, z_gpio_z, z_optical_z */
#include "z_cards.c"      /* descriptors refer to those arrays */
#include "zxr/zxr_core.c" /* zxr_* helpers, struct zxr_route_entry */
```

03d's patch replaced `cards/z/z/z.c` with code that calls `zxr_read`,
`zxr_write`, `zxr_param`, `zxr_remap`, `zxr_playback_route`,
`zxr_gpio_command` and uses `struct zxr_route_entry`. Those are defined
**after** `z/z.c` at `e9139c0`, so that code cannot live in `z/z.c`
without moving the data or adding fragile forward declarations.

**Conflict resolution:**

* leave `cards/z/z/z.c` exactly as 4e left it — pin, GPIO, delay and
  optical data are preserved;
* put the route/GPIO/power hooks in a new translation unit
  `cards/z/z/z_route.c`, included **last** after `zxr_core.c`;
* add the hook prototypes and the two module-parameter globals to
  `cards/z/z.h`;
* make the hook functions non-static so `zxr_prepare_codec`,
  `zxr_route_init` and `zxr_setup_output` can call them;
* use the current descriptor fields (`d->gpio`, `d->optical`,
  `d->calib_delay_us`, `d->use_alt_dacmap`, `d->alt_dac_mapping`)
  instead of 03d's private copies;
* keep 03d's verified values unchanged.

This is why the diff touches three files, not only `z/z.c`.

---

## 1. Verified values carried over unchanged

These are the same values as 03d §1, re-checked against the current
descriptor layout:

| Value | Source | Status |
|---|---|---|
| 37-entry `Zx` / 20-entry `ZxR` type tables | `HDB14`/`HDB75`, `z_type_verbs[]` | **[E]** exact |
| Optical entries 18/19 `0x10c78c02`, `0x10e78b04` | type table | **[E]** |
| Route 12 words `1e0c0..1ebcb` | CA617 + HDA14/75 algorithm | **[D]**, generated |
| Route 4 words `1f8c0..1fbc7` | CA617 / shared | **[E]** |
| PMR1 `0x18b030` bits 3/4 | HDA14 `0x9e88`, HDA75 `0xa62c` | **[D]** |
| Pin table | `INF14`/`INF75`, `z_pincfg_zbase`/`z27` | **[E]** INF |
| GPIO 7/4/1 output values | CA617:1411-1431 | **[D]**, pin1 **[?]** |
| DAC2PORT `0x18`/`0x12` | CA617 | **[D]** |
| `0x18b09c=0x0c` | CA617 | **[D]** |
| 198 µs | INF `CalibDelay`, CA617 float | **[E]** INF, **[?]** kernel |
| BAR2 `0x01c=0x00820680`, `0xc0c=0x83`, `0xc08=0xc1` | CA617 | **[D]**, not in binary |

No value from 03d was dropped. The new descriptor fields replace the
private tables without changing any byte.

---

## 2. Rebased patch

`cards/z/z/z_route.c` is included last, so it can call the zxr helpers.
`z_pin1_verified` defaults to **false**: output switching writes GPIO 7
and 4 but skips GPIO 1 (192KSR) until a scope/loopback confirms 04e's
warning.

```diff
diff --git a/cards/z/z.h b/cards/z/z.h
index 97fd466..eb40bd9 100644
--- a/cards/z/z.h
+++ b/cards/z/z.h
@@ -305,4 +305,22 @@ extern const struct creative_board creative_board_z;
 extern const struct creative_board creative_board_zx;
 extern const struct creative_board creative_board_zse;
 
+/* Z route/GPIO/power hooks, implemented in cards/z/z/z_route.c. */
+struct zxr_speaker_state;
+extern int z_hw_stage;
+extern bool z_pin1_verified;
+
+int z_optical_codec(struct creative_chip *chip);
+void z_bar2_init(struct creative_chip *chip);
+int z_pre_dsp(struct creative_chip *chip);
+int z_set_pin_configs(struct creative_chip *chip);
+int z_pmr1(struct creative_chip *chip);
+int z_gpio_write(struct creative_chip *chip, enum z_gpio_fn id, bool value);
+int z_gpio_init(struct creative_chip *chip);
+int z_set_mic_regs(struct creative_chip *chip);
+int z_select_output(struct creative_chip *chip, bool speakers);
+int z_route_init(struct creative_chip *chip);
+u32 z_spk_delay_val(struct creative_chip *chip,
+		    const struct zxr_speaker_state *spk, unsigned int i);
+
 #endif /* __CREATIVE_Z_H */
diff --git a/cards/z/z/z_route.c b/cards/z/z/z_route.c
new file mode 100644
index 0000000..e23dd84
--- /dev/null
+++ b/cards/z/z/z_route.c
@@ -0,0 +1,387 @@
+// SPDX-License-Identifier: GPL-2.0-or-later
+// Sound Blaster Z / Zx / Z SE: route, GPIO, power and optical hooks.
+//
+// Included after zxr_core.c (which provides the zxr_* helpers and
+// struct zxr_route_entry). The card data lives in z/z.c and z_cards.c.
+// Values are verified in docs/dev/reverse/03b-z-verbs.md and
+// 03d-z-route-patch.md; every "UNVERIFIED" line needs a hardware capture.
+
+#include <linux/kernel.h>
+#include <linux/moduleparam.h>
+#include "creative.h"
+
+/*
+ * Bring-up stage gate. 0 = identify only (no codec writes); 1 = pins,
+ * power and BAR2; 2 = route and output; 3 = full audio.
+ * Default 0: the code is inert until a hardware session moves it.
+ */
+int z_hw_stage;
+module_param(z_hw_stage, int, 0444);
+MODULE_PARM_DESC(z_hw_stage,
+		 "Z bring-up stage: 0 identify, 1 pins/power, 2 route/IO, 3 full");
+
+/*
+ * Pin 1 is ExternalDAC_192KSR_Sel in the INF but is toggled per output by
+ * the in-tree table. Keep it out of output switching until a Z capture
+ * proves the polarity/meaning (04e data note, 03d §1.9).
+ */
+bool z_pin1_verified;
+module_param(z_pin1_verified, bool, 0444);
+MODULE_PARM_DESC(z_pin1_verified,
+		 "allow output switching to drive GPIO pin 1 (default 0)");
+
+static inline bool z_stage(int n)
+{
+	return z_hw_stage >= n;
+}
+
+/* ---- route words (03b §7.2; CA617 stream_remap_data[1]) ------------- */
+
+static const struct zxr_route_entry z_route_14[] = {
+	{ 0, 0x0001f8c0 },	/* dst f8 src c0 */
+	{ 1, 0x0001f9c1 },	/* dst f9 src c1 */
+	{ 2, 0x0001fac6 },	/* dst fa src c6 */
+	{ 3, 0x0001fbc7 },	/* dst fb src c7 */
+};
+
+static const struct zxr_route_entry z_route_0c[] = {
+	{ 0,  0x0001e0c0 },	/* dst e0 src c0 */
+	{ 1,  0x0001e1c1 },	/* dst e1 src c1 */
+	{ 2,  0x0001e4c2 },	/* dst e4 src c2 */
+	{ 3,  0x0001e5c3 },	/* dst e5 src c3 */
+	{ 4,  0x0001e2c4 },	/* dst e2 src c4 */
+	{ 5,  0x0001e3c5 },	/* dst e3 src c5 */
+	{ 6,  0x0001e8c6 },	/* dst e8 src c6 */
+	{ 7,  0x0001e9c7 },	/* dst e9 src c7 */
+	{ 8,  0x0001ecc8 },	/* dst ec src c8 */
+	{ 9,  0x0001edc9 },	/* dst ed src c9 */
+	{ 10, 0x0001eaca },	/* dst ea src ca */
+	{ 11, 0x0001ebcb },	/* dst eb src cb */
+};
+
+/* ---- helpers ------------------------------------------------------- */
+
+static int __maybe_unused z_send_verbs(struct creative_chip *chip,
+				       const u32 *verbs, unsigned int count)
+{
+	u32 resp;
+	unsigned int i;
+	int err;
+
+	for (i = 0; i < count; i++) {
+		err = creative_corb_send_verb_sync(chip, verbs[i], &resp);
+		if (err)
+			return err;
+		if (resp == U32_MAX)
+			return -EIO;
+	}
+	return 0;
+}
+
+/*
+ * The 37-entry type table in zxr_seq.c already sends the 0x78c/0x78b
+ * optical entries. This is the fallback when type_verbs=0.
+ */
+int __maybe_unused z_optical_codec(struct creative_chip *chip)
+{
+	const struct z_card_desc *d = z_card(chip);
+	u32 verbs[2];
+	unsigned int n = 0;
+
+	if (z_type_verbs_enable)
+		return 0;
+	if (!d || !d->optical)
+		return 0;
+	if (!z_stage(2)) {
+		dev_info(chip->dev, "Z: optical codec verbs skipped at stage %d\n",
+			 z_hw_stage);
+		return 0;
+	}
+	verbs[n++] = creative_verb(d->optical->cad, d->optical->out_nid,
+				   0x78c, 2);
+	if (d->optical->in_nid)
+		verbs[n++] = creative_verb(d->optical->cad, d->optical->in_nid,
+					   0x78b, 4);
+	return z_send_verbs(chip, verbs, n);
+}
+
+/* Z BAR2 init: CA617 ca0113_mmio_init_data_sbz, 03b §3.1. */
+void __maybe_unused z_bar2_init(struct creative_chip *chip)
+{
+	static const struct { u16 offset; u32 value; } init[] = {
+		{ 0x400, 0x00000000 }, { 0x408, 0x00000000 },
+		{ 0x40c, 0x00000000 },
+		{ 0x01c, 0x00820680 },	/* ZxR: 0x00880480 */
+		{ 0xc0c, 0x00000083 },	/* ZxR: 0x00000080 */
+		{ 0xc00, 0x00000030 }, { 0xc04, 0x00000000 },
+		{ 0xc0c, 0x00000003 },	/* ZxR: 0x00000000 */
+		{ 0xc0c, 0x00000003 }, { 0xc0c, 0x00000003 },
+		{ 0xc0c, 0x00000003 },
+		{ 0xc08, 0x000000c1 },	/* ZxR: 0x00000001 */
+		{ 0xc08, 0x000000f1 }, { 0xc08, 0x00000001 },
+		{ 0xc08, 0x000000c7 }, { 0xc08, 0x000000c1 },
+		{ 0xc04, 0x00000080 },
+	};
+	unsigned int i;
+
+	if (!z_stage(1)) {
+		dev_info(chip->dev, "Z: BAR2 init skipped at stage %d\n",
+			 z_hw_stage);
+		return;
+	}
+	for (i = 0; i < ARRAY_SIZE(init); i++)
+		creative_ext_writel(chip, init[i].offset, init[i].value);
+}
+
+/* Z pre-DSP: BAR2 0x01c twice, 0x18b0a4, pin 0x11 = 0x44 (CA617:9169). */
+int __maybe_unused z_pre_dsp(struct creative_chip *chip)
+{
+	int err;
+
+	if (!z_stage(1)) {
+		dev_info(chip->dev, "Z: pre-DSP skipped at stage %d\n",
+			 z_hw_stage);
+		return 0;
+	}
+	creative_ext_writel(chip, 0x01c, 0x00820680);
+	creative_ext_writel(chip, 0x01c, 0x00820680);
+	err = creative_dsp_chipio_write(chip, 0x18b0a4, 0x000000c2);
+	if (err)
+		return err;
+	return zxr_write(chip, 0x11, AC_VERB_SET_PIN_WIDGET_CONTROL, 0x44);
+}
+
+/* Pin config writer: consumes z_card(chip)->pincfg (z_cards.c). */
+int __maybe_unused z_set_pin_configs(struct creative_chip *chip)
+{
+	const struct z_card_desc *d = z_card(chip);
+	unsigned int i, byte;
+	u32 cfg, got;
+	int err;
+
+	if (!d || !d->pincfg)
+		return 0;
+	if (!z_stage(1)) {
+		dev_info(chip->dev, "Z: pin configs skipped at stage %d\n",
+			 z_hw_stage);
+		return 0;
+	}
+	for (i = 0; i < d->pincfg_count; i++) {
+		cfg = d->pincfg[i].cfg;
+		for (byte = 0; byte < 4; byte++, cfg >>= 8) {
+			err = zxr_write(chip, d->pincfg[i].nid,
+					AC_VERB_SET_CONFIG_DEFAULT_BYTES_0 + byte,
+					cfg & 0xff);
+			if (err)
+				return err;
+		}
+	}
+	for (i = 0; i < d->pincfg_count; i++) {
+		err = zxr_read(chip, ZXR_MAIN_CAD, d->pincfg[i].nid,
+			       AC_VERB_GET_CONFIG_DEFAULT, 0, &got);
+		if (err)
+			dev_warn(chip->dev, "Z: pin 0x%02x read failed (%d)\n",
+				 d->pincfg[i].nid, err);
+		else if (got != d->pincfg[i].cfg)
+			dev_warn(chip->dev,
+				 "Z: pin 0x%02x config %#010x, expected %#010x\n",
+				 d->pincfg[i].nid, got, d->pincfg[i].cfg);
+	}
+	return 0;
+}
+
+/* PMR1: Z has SNSP=0 and no PDSNS, so bits 3 and 4 end up clear. */
+int __maybe_unused z_pmr1(struct creative_chip *chip)
+{
+	const struct z_card_desc *d = z_card(chip);
+	u32 reg, new;
+	int err;
+
+	err = creative_dsp_chipio_read(chip, 0x18b030, &reg);
+	if (err)
+		return err;
+	if (reg == U32_MAX)
+		return -EIO;
+	new = reg & ~(BIT(3) | BIT(4));
+	if (d && d->pmr1_snsp)
+		new |= BIT(3);
+	if (d && d->pmr1_pdsns)
+		new |= BIT(4);
+	if (!z_stage(1)) {
+		dev_info(chip->dev,
+			 "Z: PMR1 0x18b030 %#x would become %#x (stage %d)\n",
+			 reg, new, z_hw_stage);
+		return 0;
+	}
+	err = creative_dsp_chipio_write(chip, 0x18b030, new);
+	if (!err)
+		dev_info(chip->dev, "Z: PMR1 0x18b030 %#x -> %#x\n", reg, new);
+	return err;
+}
+
+/* Standard NID-1 GPIO read-modify-write (path-0 pins 0/1/5). */
+static int z_gpio_std_set(struct creative_chip *chip, u8 pin, bool value)
+{
+	u32 dir, mask, data;
+	int err;
+
+	err = zxr_read(chip, ZXR_MAIN_CAD, 1,
+		       AC_VERB_GET_GPIO_DIRECTION, 0, &dir);
+	err = err ?: zxr_read(chip, ZXR_MAIN_CAD, 1,
+			      AC_VERB_GET_GPIO_MASK, 0, &mask);
+	err = err ?: zxr_read(chip, ZXR_MAIN_CAD, 1,
+			      AC_VERB_GET_GPIO_DATA, 0, &data);
+	if (err)
+		return err;
+
+	dir |= BIT(pin);
+	mask |= BIT(pin);
+	if (value)
+		data |= BIT(pin);
+	else
+		data &= ~BIT(pin);
+
+	err = zxr_write(chip, 1, AC_VERB_SET_GPIO_DIRECTION, dir);
+	err = err ?: zxr_write(chip, 1, AC_VERB_SET_GPIO_MASK, mask);
+	return err ?: zxr_write(chip, 1, AC_VERB_SET_GPIO_DATA, data);
+}
+
+int z_gpio_write(struct creative_chip *chip, enum z_gpio_fn id, bool value)
+{
+	const struct z_card_desc *d = z_card(chip);
+	const struct z_gpio *line;
+	bool phys;
+
+	if (!d || !d->gpio || id >= Z_GPIO_NR)
+		return -EINVAL;
+	line = &d->gpio[id];
+	if (!line->valid || line->input)
+		return -EINVAL;
+	phys = line->invert ? !value : value;
+	if (line->path)
+		return zxr_gpio_command(chip,
+				line->pin | (phys ? BIT(8) : 0));
+	return z_gpio_std_set(chip, line->pin, phys);
+}
+
+/*
+ * Z GPIO bring-up (CA617:3779-3790): pins 0..2 output, data 0x04 then
+ * 0x06. This is the standard-HDA path, not the ZxR BAR2 map.
+ */
+int __maybe_unused z_gpio_init(struct creative_chip *chip)
+{
+	int err;
+
+	if (!z_stage(1)) {
+		dev_info(chip->dev, "Z: GPIO init skipped at stage %d\n",
+			 z_hw_stage);
+		return 0;
+	}
+	err = zxr_write(chip, 1, AC_VERB_SET_GPIO_DIRECTION, 0x07);
+	err = err ?: zxr_write(chip, 1, AC_VERB_SET_GPIO_MASK, 0x07);
+	err = err ?: zxr_write(chip, 1, AC_VERB_SET_GPIO_DATA, 0x04);
+	return err ?: zxr_write(chip, 1, AC_VERB_SET_GPIO_DATA, 0x06);
+}
+
+/* Z mic registers: both 0x0c; the ZxR uses 0xcc at 0x18b09c. */
+int __maybe_unused z_set_mic_regs(struct creative_chip *chip)
+{
+	int err;
+
+	if (!z_stage(1)) {
+		dev_info(chip->dev, "Z: mic regs skipped at stage %d\n",
+			 z_hw_stage);
+		return 0;
+	}
+	err = creative_dsp_chipio_write(chip, 0x18b098, 0x0000000c);
+	return err ?: creative_dsp_chipio_write(chip, 0x18b09c, 0x0000000c);
+}
+
+/*
+ * Z output switch (CA617:1411-1431):
+ *   speakers:   GPIO 7=0, 4=1, 1=1; DAC2PORT 0x0d=0x18
+ *   headphones: GPIO 7=1, 4=1, 1=0; DAC2PORT 0x0d=0x12
+ * GPIO first, DAC2PORT last. Pin 1 is skipped unless z_pin1_verified.
+ */
+int z_select_output(struct creative_chip *chip, bool speakers)
+{
+	const struct z_card_desc *d = z_card(chip);
+	const struct z_gpio *ksr;
+	const u8 *vals;
+	unsigned int i;
+	int err;
+
+	if (!d)
+		return -ENODEV;
+	if (!z_stage(2)) {
+		dev_info(chip->dev,
+			 "Z: output switch %s skipped at stage %d\n",
+			 speakers ? "speakers" : "headphones", z_hw_stage);
+		return 0;
+	}
+	vals = speakers ? d->out_spk : d->out_hp;
+	ksr = d->gpio ? &d->gpio[Z_GPIO_192KSR] : NULL;
+	for (i = 0; i < ARRAY_SIZE(d->out_pins); i++) {
+		u8 pin = d->out_pins[i];
+
+		if (ksr && ksr->valid && pin == ksr->pin && !z_pin1_verified) {
+			dev_info_ratelimited(chip->dev,
+				"Z: output pin %u is 192KSR; skipped (set z_pin1_verified=1 after capture)\n",
+				pin);
+			continue;
+		}
+		err = zxr_gpio_command(chip, pin | (vals[i] ? BIT(8) : 0));
+		if (err)
+			return err;
+	}
+	return zxr_param(chip, 0x0d,
+			 speakers ? d->dac2port_spk : d->dac2port_hp);
+}
+
+/* Z processed route: 0x14 + 12-word 0x0c for the alt DAC map. */
+int z_route_init(struct creative_chip *chip)
+{
+	const struct z_card_desc *d = z_card(chip);
+	unsigned int i;
+	int err;
+
+	if (!d || !d->use_alt_dacmap)
+		return zxr_processed_route(chip);
+
+	if (!z_stage(2)) {
+		for (i = 0; i < ARRAY_SIZE(z_route_0c); i++)
+			dev_info(chip->dev,
+				 "Z: route 0x0c[%2u] = %#08x (dst %#02x src %#02x)\n",
+				 i, z_route_0c[i].value,
+				 (z_route_0c[i].value >> 8) & 0xff,
+				 z_route_0c[i].value & 0xff);
+		dev_info(chip->dev, "Z: route skipped at stage %d\n",
+			 z_hw_stage);
+		return 0;
+	}
+	err = zxr_playback_route(chip, 0x91, ZXR_SR_96);
+	if (err)
+		return err;
+	err = zxr_remap(chip, 0x14, z_route_14, ARRAY_SIZE(z_route_14));
+	if (err)
+		return err;
+	return zxr_remap(chip, 0x0c, z_route_0c, ARRAY_SIZE(z_route_0c));
+}
+
+u32 z_spk_delay_val(struct creative_chip *chip,
+		    const struct zxr_speaker_state *spk, unsigned int i)
+{
+	const struct z_card_desc *d = z_card(chip);
+	u16 base_us = d && i < ARRAY_SIZE(d->calib_delay_us) ?
+		      d->calib_delay_us[i] : 0;
+	s32 base = ZXR_SOUND_CM_S * base_us / 100;
+
+	return fx_f32(spk->distance[i] * 10000 + base,
+		      ZXR_SOUND_CM_S * 10000U);
+}
+
+static void __maybe_unused z_check_tables(void)
+{
+	BUILD_BUG_ON(ARRAY_SIZE(z_route_0c) != 12);
+	BUILD_BUG_ON(ARRAY_SIZE(z_route_14) != 4);
+}
diff --git a/cards/z/z_family.c b/cards/z/z_family.c
index 1772946..5963946 100644
--- a/cards/z/z_family.c
+++ b/cards/z/z_family.c
@@ -5,3 +5,4 @@
 #include "z/z.c"
 #include "z_cards.c"
 #include "zxr/zxr_core.c"
+#include "z/z_route.c"
```

---

## 3. Apply-check and clean build at `e9139c0`

```sh
# clean archive, not the live tree
git archive e9139c0 | tar -x -C /tmp/opencode/03e-check
cd /tmp/opencode/03e-check
git apply --check /tmp/opencode/03e.patch      # rc=0
git apply /tmp/opencode/03e.patch              # rc=0
make -s -C /lib/modules/$(uname -r)/build M=$PWD modules   # rc=0
```

Result:

* `git apply --check` on clean `e9139c0`: **rc 0**;
* build: **rc 0**, `snd-hda-codec-creative.ko` ~**9.12 MB**
  (9,126,072–9,126,096 B depending on the build-id);
* `W=1` build: **rc 0**; the only warning is the pre-existing
  `cards/ae/ae9/ae9_core.c:593` format-truncation warning, none in
  `cards/z/`.

The live working tree has uncommitted 4e/C3-adjacent edits in
`cards/z/z.h`, `cards/z/z/z.c`, `cards/z/z_cards.c`, `cards/z/z_family.c`;
the patch is against the **commit** `e9139c0`, not that dirty tree. Apply
to a clean `e9139c0` or rebase onto the current edits.

---

## 4. Integration hooks and call order at `e9139c0`

The hook file is included last, so these calls are legal. The current ZxR
source has these exact points:

| ZxR point | Line | Z action |
|---|---:|---|
| `zxr_hda_start` calls `z_send_type_verbs()` | `zxr_core.c:1976` | already sends 37-entry Zx table; keep |
| `zxr_bringup` after `zxr_hda_start` | `zxr_core.c:2049-2053` | stage-0 early return |
| `zxr_prepare_codec` | `zxr_seq.c:754` | branch on Z cards |
| `0x18b0a4=0xc2` | `zxr_seq.c:779` | `z_pre_dsp()` |
| `zxr_pmr1` | `zxr_seq.c:793` | `z_pmr1()` |
| `zxr_set_pin_configs` | `zxr_seq.c:794` | `z_set_pin_configs()` |
| wake mic | `zxr_seq.c:799` | same |
| `zxr_bar2_init` | `zxr_seq.c:813` | `z_bar2_init()` |
| `zxr_init_verbs` | `zxr_seq.c:833` | same (type table earlier) |
| `zxr_set_clocks` | `zxr_seq.c:834` | same + 0x189004/8 fixup |
| `z_load_firmware` | `zxr_core.c:2065` | same |
| `zxr_route_init` | `zxr_seq.c:1861` | add `z_gpio_init()` after firmware |
| `zxr_gpio_command(0x004)` | `zxr_seq.c:1880` | `z_gpio_write(Z_GPIO_192KSR, false)` |
| `zxr_processed_route` | `zxr_seq.c:1885` | `z_route_init()` (falls back for ZxR) |
| `zxr_setup_output` | `zxr_seq.c:1572` | `z_select_output()` |
| `zxr_setup_mic` | `zxr_seq.c:1331` | `z_set_mic_regs()` instead of 0xcc at `:1345` |
| `zxr_spk_delay_val` | `zxr_outfx.c:368` | `z_spk_delay_val(chip, spk, i)` |

Stage-0 early return:

```c
	err = zxr_hda_start(chip);
	if (err)
		goto out;

	if (z_is_card(chip, Z_CARD_Z) || z_is_card(chip, Z_CARD_ZX) ||
	    z_is_card(chip, Z_CARD_ZSE)) {
		if (z_hw_stage == 0) {
			dev_info(chip->dev, "Z: identify-only stage, stopping\n");
			goto out;
		}
	}

	err = zxr_prepare_codec(chip);
```

Prepare branch (the ZxR `zxr_bar2_init` is `void`):

```c
	/* line 779 */
	if (z_is_card(chip, Z_CARD_Z) || z_is_card(chip, Z_CARD_ZX) ||
	    z_is_card(chip, Z_CARD_ZSE))
		err = z_pre_dsp(chip);
	else
		err = creative_dsp_chipio_write(chip, 0x18b0a4, 0xc2);
	if (err)
		return err;

	/* ... reset x2, D0, mute ... */

	/* lines 793/794 */
	if (z_is_card(chip, Z_CARD_Z) || z_is_card(chip, Z_CARD_ZX) ||
	    z_is_card(chip, Z_CARD_ZSE)) {
		err = z_pmr1(chip);
		err = err ?: z_set_pin_configs(chip);
	} else {
		err = zxr_pmr1(chip);
		err = err ?: zxr_set_pin_configs(chip);
	}
	if (err)
		return err;

	/* ... wake mic ... */

	/* line 813 */
	if (z_is_card(chip, Z_CARD_Z) || z_is_card(chip, Z_CARD_ZX) ||
	    z_is_card(chip, Z_CARD_ZSE))
		z_bar2_init(chip);
	else
		zxr_bar2_init(chip);
```

After firmware, before route:

```c
	if (z_is_card(chip, Z_CARD_Z) || z_is_card(chip, Z_CARD_ZX) ||
	    z_is_card(chip, Z_CARD_ZSE))
		err = z_gpio_init(chip);
```

Route/output branch:

```c
	/* zxr_route_init(): replace the 0x004 write */
	if (z_is_card(chip, Z_CARD_Z) || z_is_card(chip, Z_CARD_ZX) ||
	    z_is_card(chip, Z_CARD_ZSE)) {
		*clock_err = zxr_write_src_clock(chip, ZXR_SRC_CLOCK_96);
		*clock_err = *clock_err ?:
			     z_gpio_write(chip, Z_GPIO_192KSR, false);
	} else {
		*clock_err = zxr_write_src_clock(chip, ZXR_SRC_CLOCK_96);
		*clock_err = *clock_err ?: zxr_gpio_command(chip, 0x004);
	}
	...
	err = z_route_init(chip);	/* falls back to zxr_processed_route */
```

```c
	/* zxr_setup_output() */
	if (z_is_card(chip, Z_CARD_Z) || z_is_card(chip, Z_CARD_ZX) ||
	    z_is_card(chip, Z_CARD_ZSE))
		return z_select_output(chip, speakers);
	return zxr_setup_output(chip, speakers);
```

For `zxr_outfx.c`, the delay call becomes:

```c
	u32 val = z_spk_delay_val(chip, spk, i);
```

`z_optical_codec()` is a fallback only when `type_verbs=0`; with the
default type table it is a no-op and does not duplicate entries 18/19.

---

## 5. Build-only integration

```sh
# in the real tree on a clean e9139c0
make -C /lib/modules/$(uname -r)/build M=$PWD modules
make -C /lib/modules/$(uname -r)/build M=$PWD W=1 modules
modinfo snd-hda-codec-creative.ko | grep -E 'z_hw_stage|z_pin1_verified'
```

Expected:

* build rc 0; no warnings in `cards/z/`;
* `z_hw_stage` default 0, `z_pin1_verified` default 0;
* module can load without a Z card and probes nothing;
* current Z refusal in `creative_core.c` is untouched.

Do **not** open the probe gate in the same commit. The first probe needs
the `zxr_identify()` Z branch and the `z_enable` gate.

---

## 6. First-Z-probe and rollback

Prerequisites: one Z/Zx/Z SE card, patched module built from `e9139c0`,
desktop audio stopped, dormant `config/z/z/00-z-override.rules` or
`driver_override`, and the separate `z_enable`/identify gate. No QEMU.

### 6.1 Stage 0 — identify only

```sh
sudo modprobe -r snd_hda_codec_creative
sudo modprobe snd_hda_codec_creative z_enable=1 z_hw_stage=0
dmesg | grep -E 'Sound Blaster Z|Z: codec|identify-only'
cat /proc/asound/cards
```

| Check | Expected | Status |
|---|---|---|
| Codec SSID | `11020023/24/25/27/28` | **[E]** INF |
| codec mask | CAD 1 only, no CAD 2 | **[D]** |
| writes | none beyond probe/reset | **design** |
| DBpro PCMs | absent | **[E]** caps |

### 6.2 Stage 1 — pins/power/BAR2

```sh
sudo modprobe snd_hda_codec_creative z_enable=1 z_hw_stage=1
dmesg | grep -E 'Z: (BAR2|PMR1|pin|GPIO|mic|pre-DSP)'
```

| Check | Expected | Status |
|---|---|---|
| BAR2 0x01c | `0x00820680` | **[D]** CA617 |
| BAR2 0xc0c | `0x83` | **[D]** CA617 |
| BAR2 0xc08 | `0xc1,f1,01,c7,c1` | **[D]** CA617 |
| PMR1 | bits 3/4 clear | **[D]** HDA14/75 |
| pins | 9 INF values | **[E]** INF |
| GPIO 0/1/2 | dir/mask 0x07, data 0x04/0x06 | **[D]** CA617 |
| mic 0x18b098/9c | `0c/0c` | **[D]** CA617 |
| codec after | vendor ID still answers | gate |

### 6.3 Stage 2 — route/output

```sh
sudo modprobe snd_hda_codec_creative z_enable=1 z_hw_stage=2
dmesg | grep -E 'Z: (route|output|optical)'
```

| Check | Expected | Status |
|---|---|---|
| route 0x0c | 12 words `1e0c0..1ebcb`, dst E0/E1/E4/E5/E2/E3/E8/E9/EC/ED/EA/EB | **[D]** |
| route 0x14 | 4 words `1f8c0/1f9c1/1fac6/1fbc7` | **[E]** |
| `0x19042c` | 1 | **[E]** |
| speakers | GPIO 7=0, 4=1; pin 1 skipped; DAC2PORT 0x18 | **[D]** |
| headphones | GPIO 7=1, 4=1; pin 1 skipped; DAC2PORT 0x12 | **[D]** |
| optical | entries 18/19 already sent | **[E]** |

`z_pin1_verified=1` is only for a later capture; leave it 0 here.

### 6.4 Stage 3 — full audio

```sh
sudo modprobe snd_hda_codec_creative z_enable=1 z_hw_stage=3
./tests/z-family-smoke.sh
./tests/z-family-controls.sh
```

| Test | Expected | Status |
|---|---|---|
| stereo 48 kHz | audible, no xrun | **[?]** |
| 5.1 | six Z jacks | **[?]** |
| mic capture | PCM 0, +30 dB | **[?]** |
| What U Hear | PCM 2, 48 kHz stereo | **[D]** |
| main optical out/in | 0x0c/0x0d out, 0x0e in | **[?]** |
| 198 µs front | `0x96/31..36` FL/FR base | **[D]** |
| no 600 Ω/DBpro/Direct | controls absent | **[E]** caps |
| suspend/resume | route/output restored | **[?]** |

### 6.5 Rollback

```sh
sudo modprobe -r snd_hda_codec_creative
sudo modprobe snd_hda_codec_creative z_enable=0 z_hw_stage=0 z_pin1_verified=0
# remove/disable the copied 00-z-override.rules
```

A failed stage must leave the card on the in-tree `snd_hda_intel` path.

---

## 7. Unverified values and deliberate stubs

| Value / behaviour | Why | Closure |
|---|---|---|
| BAR2 `0x01c=0x00820680`, `0xc0c=0x83`, `0xc08=0xc1` | CA617 only; no literal in HDA14/75 | BAR2 trace/scope |
| Route source bytes `c0..cb` | CA617 static; Windows generates | Z readback |
| GPIO pin 1 = 192KSR vs output toggle | INF name vs CA617 table | scope pin 1; then `z_pin1_verified=1` |
| DAC2PORT `0x18/0x12` | CA617 only; no literal pair | chip param 0x0d readback |
| `0x18b09c=0x0c` | CA617 only; binary uses fields | codec register readback |
| 198 µs as DSP value | INF/user DLL only | speaker tuning capture |
| optical physical 0x0c vs 0x0d | INF configures both | optical loopback |
| GPIO polarity/timing 0/4/5/7 | CA617/in-tree only | scope/A-B |
| FP detect pin 2 | INF only | jack plug test |
| PMR1 Z write | HDA logic verified, Z write not captured | Z boot trace |
| global `PinConfig` fallback | ctHda reader is SSID-keyed | `GET_CONFIG_DEFAULT` |
| 5.1 / Direct | no Z capture | stage 3 |

Deliberate stubs in this patch:

* `z_pin1_verified` default 0: GPIO 1 is not driven by output switching;
* stage < 2: the route is logged but not written;
* stage < 1: BAR2/PMR1/pins/GPIO/mic only log;
* `z_optical_codec()` only runs when `type_verbs=0`;
* `z_hw_stage=0` stops `zxr_bringup` before codec writes once the
  integration branch is added.

---

## 8. Notes / carried corrections

* `z_cards.c` still sets `.line_out_clamp = true` for Z rows. 03b §10.2
  shows the INF key has no consumer; leave the data as 4e left it and fix
  it in a separate controls commit.
* `z/z.c` is **not modified** by this patch; all 4e pin/GPIO/delay/optical
  data is preserved.
* The type table is already in `9b484f9`; this patch does not duplicate it.
* The live tree's uncommitted changes are not part of this diff.
