# 03d — Z route/pin/BAR2/PMR1/DAC2PORT verification and apply-checkable `z/z.c` patch

Read-only verification + patch document. No driver source was edited; the
patch was tested in a temporary extraction of `9b484f9`. No QEMU/VM.
Target: `cards/z/z/z.c`, branch `sb-refactor`.

Basis: [03c-z-route-c.md](03c-z-route-c.md), [03b-z-verbs.md](03b-z-verbs.md),
commit `9b484f9` ("z: send the codec-type init tables before CORB
(Zx 37 / ZxR 20)").

Legend: **[E]** observed, **[D]** derived, **[?]** unverified/stubbed.

---

## 0. What changed since 03c

`9b484f9` already landed the **37-entry `Zx` / 20-entry `ZxR` codec-type
tables** in `cards/z/zxr/zxr_seq.c` and calls them from
`zxr_hda_start()` via `z_send_type_verbs()` before CORB is initialised
(`zxr_core.c:1974`). The 03c `z_init_pre`/`z_optical_verbs`/`z_init_post`
split is therefore **obsolete**: do not duplicate it in `z/z.c`.

The patch below therefore contains only:

* the 12-word Z route and writer;
* Z BAR2 init, pin-config writer, GPIO helpers, PMR1, DAC2PORT/output,
  mic registers and the 198 µs helper;
* a conditional optical re-send for the case where the bulk type table is
  disabled;
* stage gating for build-only/first-probe use.

It does **not** touch `z.h`, `z_cards.c`, `zxr_seq.c` or the probe gate.
Those integration points are listed in §4.

---

## 1. Verification against the 2014 / 0075 binaries

### 1.1 37-entry `Zx` and 20-entry `ZxR` tables — MATCH

Source arrays: `cards/z/zxr/zxr_seq.c` `z_type_verbs[37]`,
`zxr_type_verbs[20]` (`9b484f9`). Binary tables:

| File | Table | RVA | File offset |
|---|---|---:|---:|
| `HDB14` | `Zx` | `0x6370` | `0x4170` |
| `HDB14` | `ZxR` | `0x6410` | `0x4210` |
| `HDB75` | `Zx` | `0x6370` | `0x4370` |
| `HDB75` | `ZxR` | `0x6410` | `0x4410` |

Result: the source arrays compare **exactly** with both binaries
(37/37 and 20/20 dwords, `True`). `9b484f9`'s comment "2014/0074/0075
identical" is confirmed for the `Zx` and `ZxR` tables. The two main-codec
optical entries are therefore already verified and sent:

```text
entry 18: 0x10c78c02   CAD1 NID 0x0c verb 0x78c payload 2
entry 19: 0x10e78b04   CAD1 NID 0x0e verb 0x78b payload 4
```

No optical re-send is needed while `type_verbs=1`.

### 1.2 Z route 12 words — algorithm MATCH, static words CA617-only

`ctHda.sys` does not contain the 12 dwords as a literal table
(`grep` for `c0 e0 01 00` etc. in `HDA14`/`HDA75` → no hits). It generates
them. The generator was checked in both binaries:

| Binary | Alt-DAC function | File offset | Map default | Map index | Bank subtract |
|---|---|---:|---|---|---|
| `HDA14` | RVA `0x12864` (VA `0x22864`) | `0x11c64` | `{1,0,2,0xff}` | `i/2` | `0x2000`, `0x1800` |
| `HDA75` | RVA `0x130dc` (VA `0x230dc`) | `0x124dc` | `{1,0,2,0xff}` | `i/2` | `0x2000`, `0x1800` |

Both read the `0x1584` head and `0x1478+slot` next pointers, mask
`0xffff00ff`, add `((i&1)+2*map[i/2])<<8`, and test control parameter 9 for
the second bank. For `AltDACMapping=0xff010200` (bytes `{0,2,1,0xff}`)
the destinations are computed as:

```text
first bank:  E0 E1 E4 E5 E2 E3
second bank: E8 E9 EC ED EA EB
```

That matches the patch's `z_route_0c[]`. The exact 12 **source** bytes
(`c0..cb`) are the CA617 `stream_remap_data[1]` values, not bytes in the
Windows binary; they are **[D]** until a Z CORB/BAR2 readback.

### 1.3 PMR1 `0x18b030` — MATCH

Checked in both drivers:

| Binary | Function | File offset | Bits |
|---|---|---:|---|
| `HDA14` | RVA `0x9e88` | `0x9288` | PDSNS → set bit 4, skip SNSP; else clear bit 4 and set/clear bit 3 |
| `HDA75` | RVA `0xa62c` | `0x9a2c` | same |

`PMR1_SNSP=0` and no `PMR1_PDSNS` for Z/Zx/Z SE (INF14:882-884,
INF75:874-877; ZxR PDSNS=1 at INF75:879). The Z result is therefore
**both bits 3 and 4 clear**. The patch's `z_pmr1()` does exactly that
(`reg & ~(BIT(3)|BIT(4))`, then ORs descriptor bits). The existing ZxR
`zxr_pmr1()` remains separate.

The same functions also do the `0x18b008` read → `0xf8` → `0xf0` pulse and
`chipio_set_control_param(4,0x3ff)`; both verified in `HDA14`/`HDA75`.
The patch does not duplicate these (family gap noted in 03b §6).

### 1.4 BAR2 init — NOT FOUND in 2014/0075 binaries

Searched `HDA14`, `HDA75`, `HDB14`, `HDB75` for the Z and ZxR literals:

```text
0x00820680 (Z 0x01c)      no hits
0x00880480 (ZxR 0x01c)    no hits
0x00000083 / 0x000000c1  only unrelated occurrences
```

The Z/ZxR BAR2 tables in the patch come from `CA617:9247-9324`
(`ca0132_mmio_init_data_sbz` / `_zxr`), not from the Windows binaries.
They are **[D]**, not binary-verified; a Z BAR2 trace is needed.

### 1.5 DAC2PORT `0x18`/`0x12` — NOT FOUND as a literal pair

Searched `HDA14`/`HDA75` for adjacent `0x18,0x12`, `0x24,0x21`,
`0x12,0x18`, `0x21,0x24` dwords; none. The output table may be byte
fields or generated. `CA617:1416/1424` gives `0x18`/`0x12` for Z and
`0x24`/`0x21` for ZxR; the patch uses the descriptor values
(`dac2port_spk/hp`) which are already `0x18`/`0x12` in `z_cards.c`.
Status: **[D]**, needs a Windows SCP trace (chip parameter 0x0d readback).

### 1.6 Pin table — INF MATCH, no binary table

`INF14:686-739` and `INF75:667-731` were compared as normalised
key/value pairs: 152 common Z/Zx keys, **0 value differences**; 2020 adds
the Z SE block. The patch consumes `z_card(chip)->pincfg`; it does not
duplicate the array. The `0027` global-fallback table is still
**[D]** (ctHda's SSID-keyed reader may leave codec defaults; 03b §4).

### 1.7 `0x18b09c = 0x0c` — CA617-only

`HDA14`/`HDA75` contain the `0x18b098` immediate and write both
`0x18b098`/`0x18b09c` from runtime fields (`HDA14` file `0x6271` region;
`HDA75` file `0x671d` region), not from a literal `0x0c`. The Z value
`0x0c` (ZxR `0xcc`) is `CA617:5164-5169`; status **[D]**.

### 1.8 198 µs — INF/user-mode, not kernel

`CalibDelay\FrontLR=0xC6` for Z/Zx/Z SE (`INF14:914-923`,
`INF75:910-923`); `CA617:7753-7756` has the equivalent float
`0x394f9e38` = 198 µs on FL/FR. The string is read by
`CtHdaCtl.DLL`/`CtHdaC64.DLL`, not `ctHda.sys`. The patch's
`z_calib_delay_us[6]={198,198,0,0,0,0}` is **[E]** as an INF value and
**[?]** as a kernel DSP request until playback is measured.

### 1.9 GPIO 7/4/1 — CA617/in-tree only

The Z output table (`CA617:1416-1431`) is the only source for
`7=0,4=1,1=1` / `7=1,4=1,1=0`; the INF only names the pins. Pin 1 is
`ExternalDAC_192KSR_SelPin` in the INF but is toggled per output by the
in-tree table, so the patch marks it **UNVERIFIED**. GPIO
standard/vendor transport split is **[D]** from the INF path flag and
`CA617:3779-3790`.

---

## 2. Corrections to 03c

1. **Do not add the 37-entry table again.** `9b484f9` already has
   `z_type_verbs[]`, `zxr_type_verbs[]` and `z_send_type_verbs()`;
   03c's `z_init_pre`/`z_optical_verbs`/`z_init_post` and
   `z_send_init_table()` are superseded. The patch retains only a
   conditional `z_optical_codec()` for `type_verbs=0`.
2. **03c's `z_gpio_write()` had an out-of-bounds read:** it formed
   `&z_gpio_z[id]` before checking `id >= Z_GPIO_COUNT`. The patch checks
   the id first.
3. **03c's `z_bar2_init()` is `void`;** the example `err = err ?:
   z_bar2_init(chip)` does not compile. The patch calls it separately.
4. **03c line numbers are stale** after `9b484f9`; §4 uses the current
   ones.
5. **03c's `z_check_tables()` referenced the removed init arrays;** the
   patch checks only the local route/delay/optical arrays.
6. **At `9b484f9`, `z_cards.c` has `.line_out_clamp = true` for every Z
   row.** 03b §10.2 proves `LineOutEx*_MaxVolume` has no consumer. The patch
   does not change `z_cards.c`; if the live tree still has the flag true,
   set it to `false` (or drop the field) before controls are exposed.
7. **At `9b484f9`, `calib_delay_us` is a scalar in `z.h`.** The patch uses
   its own six-element `z_calib_delay_us[]`, so it does not depend on the
   field. The live tree has a concurrent six-element field edit; if that
   lands, wire `z_spk_delay_val()` to it instead of the local array.

---

## 3. Apply-checkable patch for `cards/z/z/z.c`

Tested against **`9b484f9`**:

```sh
# temp tree, no repo source edit
git archive 9b484f9 | tar -x -C /tmp/opencode/03d-build
cd /tmp/opencode/03d-build
git apply /tmp/opencode/03d-z.patch        # rc=0
make -s -C /lib/modules/$(uname -r)/build M=$PWD modules   # rc=0
# snd-hda-codec-creative.ko 9,032,016 B; no warnings
```

The patch applies **only to a clean `9b484f9`** (or a tree where
`cards/z/z/z.c` is still the 8-line stub). The live working tree now has
concurrent Z pin-table edits in `cards/z/z/z.c`/`z.h` (another workstream);
`git apply --check` there fails with a context mismatch. Apply to the
`9b484f9` base, or rebase the patch onto those pin-table edits. The patch is
415 lines; the new file is the `b/` side. Extract the diff block below to a
file and apply it:

```sh
# save the diff block below as /tmp/03d-z-route-patch.patch, then
git apply /tmp/03d-z-route-patch.patch
```

```diff
--- a/cards/z/z/z.c
+++ b/cards/z/z/z.c
@@ -1,8 +1,407 @@
 // SPDX-License-Identifier: GPL-2.0-or-later
-// Sound Blaster Z / Zx / Z SE: shared Z-family quirks.
+// Sound Blaster Z / Zx / Z SE: card data and board hooks.
 //
-// The ZxR is the captured/reference board; the other Z-family cards use the
-// same CA0132 codec and the ZxR engine with a different jack/capability
-// profile. This file is the home for their differences (added as they are
-// verified); it must not contain AE-9 or AE-7 code.
+// The ZxR is the captured/reference board. Z/Zx/Z SE use the same CA0132
+// but select the 37-entry ctHDb "Zx" init table (already sent by
+// z_send_type_verbs() in zxr_seq.c), the alt DAC map, the Z pin/GPIO set
+// and the main-codec optical pins. Values are from
+// docs/dev/reverse/03b-z-verbs.md; every "UNVERIFIED" line needs a hardware
+// capture before it can be trusted.
+
+#include <linux/kernel.h>
+#include <linux/moduleparam.h>
 #include "creative.h"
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
+static inline bool z_stage(int n)
+{
+	return z_hw_stage >= n;
+}
+
+/* ---- stream 0x14 / 0x0c route words (03b §7.2) ---------------------- */
+
+static const struct zxr_route_entry z_route_14[] = {
+	{ 0, 0x0001f8c0 },	/* dst f8 src c0 */
+	{ 1, 0x0001f9c1 },	/* dst f9 src c1 */
+	{ 2, 0x0001fac6 },	/* dst fa src c6 */
+	{ 3, 0x0001fbc7 },	/* dst fb src c7 */
+};
+
+/*
+ * Z/Zx/Z SE stream 0x0c: 12 words, destinations
+ * E0 E1 E4 E5 E2 E3 E8 E9 EC ED EA EB.
+ * Do not use the ZxR 8-word table here.
+ */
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
+/*
+ * The two main-codec optical entries are entries 18..19 of z_type_verbs[]
+ * in zxr_seq.c and are normally sent by z_send_type_verbs() before CORB.
+ * Keep the named copy for the case where the bulk table is disabled.
+ */
+static const u32 z_optical_verbs[] = {
+	0x10c78c02,		/* NID 0x0c, verb 0x78c, payload 2 */
+	0x10e78b04,		/* NID 0x0e, verb 0x78b, payload 4 */
+};
+
+/* ---- GPIO descriptor (INF75:760-794; CA617:3779-3790) -------------- */
+
+enum z_gpio_id {
+	Z_GPIO_ANTIPOP,
+	Z_GPIO_EXT_DAC_RESET,
+	Z_GPIO_192KSR,
+	Z_GPIO_FP_DETECT,
+	Z_GPIO_HPAMP_SHDN,
+	Z_GPIO_FRONT_MUTE,
+	Z_GPIO_COUNT,
+};
+
+struct z_gpio_line {
+	u8	pin;
+	bool	vendor;		/* true: BAR2 0x320; false: NID-1 verbs */
+	bool	input;
+	bool	invert;
+};
+
+static const struct z_gpio_line z_gpio_z[Z_GPIO_COUNT] = {
+	[Z_GPIO_ANTIPOP]	= { 0, false, false, false },
+	[Z_GPIO_EXT_DAC_RESET]	= { 5, false, false, false },
+	[Z_GPIO_192KSR]		= { 1, false, false, false },
+	[Z_GPIO_FP_DETECT]	= { 2, true,  true,  true  },
+	[Z_GPIO_HPAMP_SHDN]	= { 4, true,  false, true  },
+	[Z_GPIO_FRONT_MUTE]	= { 7, true,  false, false },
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
+ * Only needed when z_type_verbs_enable is off: z_send_type_verbs() already
+ * sent entries 18..19 as part of the 37-dword table.
+ */
+static int __maybe_unused z_optical_codec(struct creative_chip *chip)
+{
+	if (z_type_verbs_enable)
+		return 0;
+	if (!z_stage(2)) {
+		dev_info(chip->dev, "Z: optical codec verbs skipped at stage %d\n",
+			 z_hw_stage);
+		return 0;
+	}
+	return z_send_verbs(chip, z_optical_verbs,
+			    ARRAY_SIZE(z_optical_verbs));
+}
+
+/* Z BAR2 init: CA617 ca0113_mmio_init_data_sbz, 03b §3.1. */
+static void __maybe_unused z_bar2_init(struct creative_chip *chip)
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
+static int __maybe_unused z_pre_dsp(struct creative_chip *chip)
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
+static int __maybe_unused z_set_pin_configs(struct creative_chip *chip)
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
+static int __maybe_unused z_pmr1(struct creative_chip *chip)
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
+static int __maybe_unused z_gpio_std_set(struct creative_chip *chip,
+					 u8 pin, bool value)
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
+static int __maybe_unused z_gpio_write(struct creative_chip *chip,
+				       enum z_gpio_id id, bool value)
+{
+	const struct z_gpio_line *line;
+	bool phys;
+
+	if (WARN_ON_ONCE(id >= Z_GPIO_COUNT))
+		return -EINVAL;
+	line = &z_gpio_z[id];
+	if (WARN_ON_ONCE(line->input))
+		return -EINVAL;
+	phys = line->invert ? !value : value;
+	if (line->vendor)
+		return zxr_gpio_command(chip,
+				line->pin | (phys ? BIT(8) : 0));
+	return z_gpio_std_set(chip, line->pin, phys);
+}
+
+/*
+ * Z GPIO bring-up (CA617:3779-3790): pins 0..2 output, data 0x04 then
+ * 0x06. This is the standard-HDA path, not the ZxR BAR2 map.
+ */
+static int __maybe_unused z_gpio_init(struct creative_chip *chip)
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
+static int __maybe_unused z_set_mic_regs(struct creative_chip *chip)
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
+ * GPIO first, DAC2PORT last. Pin 1 is 192KSR in the INF but is toggled
+ * per output by the in-tree table: UNVERIFIED until a Z capture.
+ */
+static int __maybe_unused z_select_output(struct creative_chip *chip,
+					  bool speakers)
+{
+	const struct z_card_desc *d = z_card(chip);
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
+	for (i = 0; i < ARRAY_SIZE(d->out_pins); i++) {
+		err = zxr_gpio_command(chip,
+				d->out_pins[i] | (vals[i] ? BIT(8) : 0));
+		if (err)
+			return err;
+	}
+	return zxr_param(chip, 0x0d,
+			 speakers ? d->dac2port_spk : d->dac2port_hp);
+}
+
+/* Z processed route: stream 0x14 + 12-word stream 0x0c. */
+static int __maybe_unused z_route_init(struct creative_chip *chip)
+{
+	unsigned int i;
+	int err;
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
+/*
+ * Z speaker distance base: 198 us on the front pair, 0 on C/LFE/Rear.
+ * The current outfx helper applies 220 us to i >= 2; this is the Z shape.
+ */
+static const u16 z_calib_delay_us[6] = { 198, 198, 0, 0, 0, 0 };
+
+static u32 __maybe_unused z_spk_delay_val(
+		const struct zxr_speaker_state *spk, unsigned int i)
+{
+	s32 base = ZXR_SOUND_CM_S * z_calib_delay_us[i] / 100;
+
+	return fx_f32(spk->distance[i] * 10000 + base,
+		      ZXR_SOUND_CM_S * 10000U);
+}
+
+static void __maybe_unused z_check_tables(void)
+{
+	BUILD_BUG_ON(ARRAY_SIZE(z_route_0c) != 12);
+	BUILD_BUG_ON(ARRAY_SIZE(z_route_14) != 4);
+	BUILD_BUG_ON(ARRAY_SIZE(z_calib_delay_us) != 6);
+	BUILD_BUG_ON(ARRAY_SIZE(z_optical_verbs) != 2);
+}
```

---

## 4. Integration hooks and exact call order vs the ZxR path

The patch functions are `static __maybe_unused` so the build stays clean
before they are called. When wiring them, add prototypes to `cards/z/z.h`
and drop `static` from the definitions (or add one non-static wrapper). The
stage variable is deliberately non-static: add `extern int z_hw_stage;` to
`z.h` so the stage-0 early return in `zxr_bringup` can read it.

`cards/z/z.h` hook block (add before `#endif`; drop `static` from the
matching definitions in the patch):

```c
extern int z_hw_stage;
struct creative_chip;
struct zxr_speaker_state;

int z_pre_dsp(struct creative_chip *chip);
int z_pmr1(struct creative_chip *chip);
int z_set_pin_configs(struct creative_chip *chip);
void z_bar2_init(struct creative_chip *chip);
int z_gpio_init(struct creative_chip *chip);
int z_gpio_write(struct creative_chip *chip, enum z_gpio_id id, bool value);
int z_set_mic_regs(struct creative_chip *chip);
int z_select_output(struct creative_chip *chip, bool speakers);
int z_route_init(struct creative_chip *chip);
int z_optical_codec(struct creative_chip *chip);
u32 z_spk_delay_val(const struct zxr_speaker_state *spk, unsigned int i);
```

`enum z_gpio_id` is defined in `z/z.c` after `z.h` is processed, so either
move that enum to `z.h` or keep `z_gpio_write` private and expose only the
higher-level helpers. The patch keeps it private; the prototype above is
shown for the move-to-header option.

The current ZxR source (same at `9b484f9` and `a602e5f`) has these exact
points:

| ZxR point | Line | Z action |
|---|---:|---|
| `zxr_hda_start` calls `z_send_type_verbs()` | `zxr_core.c:1974` | already sends 37-entry Zx table; keep |
| `zxr_bringup` after `zxr_hda_start` | `zxr_core.c:2047-2051` | stage-0 early return here |
| `zxr_prepare_codec` | `zxr_seq.c:754` | branch on Z cards |
| `0x18b0a4=0xc2` | `zxr_seq.c:779` | `z_pre_dsp()` (BAR2 0x01c x2, 0x18b0a4, pin 0x11=0x44) |
| `zxr_pmr1` | `zxr_seq.c:793` | `z_pmr1()` |
| `zxr_set_pin_configs` | `zxr_seq.c:794` | `z_set_pin_configs()` |
| wake mic | `zxr_seq.c:799` | same |
| `zxr_bar2_init` | `zxr_seq.c:813` | `z_bar2_init()` |
| `zxr_init_verbs` | `zxr_seq.c:833` | same (type table is earlier) |
| `zxr_set_clocks` | `zxr_seq.c:834` | same + 0x189004/8 fixup |
| `z_load_firmware` | `zxr_core.c:2063` | same |
| `zxr_route_init` | `zxr_seq.c:1861` | `z_route_init()` |
| `zxr_gpio_command(0x004)` | `zxr_seq.c:1880` | `z_gpio_write(Z_GPIO_192KSR, false)`; **0x004 is HPAMP on Z** |
| `zxr_processed_route` | `zxr_seq.c:1885` | replaced by `z_route_init()` |
| `zxr_setup_output` | `zxr_seq.c:1572` | `z_select_output()` |
| `zxr_setup_mic` | `zxr_seq.c:1331` | `z_set_mic_regs()` instead of 0xcc at `:1345` |
| `zxr_spk_delay_val` | `zxr_outfx.c:368` | `z_spk_delay_val()` for Z |

Stage-0 early return (must be **after** `zxr_hda_start`, before
`zxr_prepare_codec`):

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

Branch shape in `zxr_prepare_codec`. `z_pre_dsp()` replaces the
`0x18b0a4` write at line 779; `z_pmr1()`/`z_set_pin_configs()` replace the
calls at 793/794 (after the reset/D0); `z_bar2_init()` replaces line 813
(the ZxR function is `void`):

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

Route and output branch:

```c
	/* zxr_route_init(), replacing the 0x004 write and processed route */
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
	if (z_is_card(chip, Z_CARD_Z) || z_is_card(chip, Z_CARD_ZX) ||
	    z_is_card(chip, Z_CARD_ZSE))
		err = z_route_init(chip);
	else
		err = zxr_processed_route(chip);
```

```c
	/* zxr_setup_output() */
	if (z_is_card(chip, Z_CARD_Z) || z_is_card(chip, Z_CARD_ZX) ||
	    z_is_card(chip, Z_CARD_ZSE))
		return z_select_output(chip, speakers);
	return zxr_setup_output(chip, speakers);
```

`z_set_mic_regs()` must replace the `0x18b09c=0xcc` writes at
`zxr_seq.c:1345` for Z. `z_spk_delay_val()` requires the six-element
`calib_delay_us` field (see §2 item 7); until that lands it is unused.

The patch does **not** wire these calls; it is deliberately a compile-only
building block. The current probe gate (`creative_core.c:354-362`) still
refuses Z/Zx/Z SE, so the module remains inert even with the patch.

---

## 5. Build-only integration

```sh
# in the real tree, after applying the patch
make -C /lib/modules/$(uname -r)/build M=$PWD modules
make -C /lib/modules/$(uname -r)/build M=$PWD W=1 modules
modinfo snd-hda-codec-creative.ko | grep z_hw_stage
```

Expected:

* build rc 0, no `defined but not used` (all functions are
  `__maybe_unused`);
* `z_hw_stage` parameter present, default 0;
* loading on a machine without a Z card probes nothing;
* the current Z refusal in `creative_core.c` is unchanged, so even a Z
  card is left to the in-tree `ca0132` driver.

Do **not** open the probe gate in the same commit as the build-only patch.
The first probe needs the `zxr_identify()` Z branch and the `z_enable`
gate; otherwise the card is either refused or has no codec-valid path.

---

## 6. First-probe and rollback plan

Prerequisites: one Z/Zx/Z SE card, module built from the patched tree,
desktop audio stopped, and a way to bind one card (dormant
`config/z/z/00-z-override.rules` or `driver_override`). These commands
assume the `z_enable` gate and the `zxr_identify()` Z branch from §4 are
already added; the patch alone is inert. Do not use QEMU.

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
| `codec_ok_mask` | CAD 1 only, no CAD 2 | **[D]** |
| Writes | none beyond HDA controller/reset | **design** |
| DBpro PCMs | absent | **[E]** caps |

If identity fails, stop; no higher stage.

### 6.2 Stage 1 — pins/power/BAR2

```sh
sudo modprobe -r snd_hda_codec_creative
sudo modprobe snd_hda_codec_creative z_enable=1 z_hw_stage=1
dmesg | grep -E 'Z: (BAR2|PMR1|pin|GPIO|mic|pre-DSP)'
```

| Check | Expected | Status |
|---|---|---|
| BAR2 0x01c | `0x00820680` | **[D]** CA617; not in binary |
| BAR2 0xc0c | `0x83` | **[D]** CA617 |
| BAR2 0xc08 | `0xc1,f1,01,c7,c1` | **[D]** CA617 |
| PMR1 0x18b030 | bits 3/4 clear | **[D]** HDA14/75 |
| Pin readback | 9 INF values | **[E]** INF, fallback **[D]** |
| GPIO 0/1/2 | dir/mask 0x07, data 0x04/0x06 | **[D]** CA617 |
| Mic 0x18b098/9c | `0c/0c` | **[D]** CA617 |
| Codec alive after | vendor ID read succeeds | gate |

Any all-ones or hang: power-cycle, return to stage 0, mark that block wrong.

### 6.3 Stage 2 — route/output (no full audio)

```sh
sudo modprobe -r snd_hda_codec_creative
sudo modprobe snd_hda_codec_creative z_enable=1 z_hw_stage=2
dmesg | grep -E 'Z: (route|output|optical)'
```

| Check | Expected | Status |
|---|---|---|
| Route 0x0c | 12 words `1e0c0..1ebcb`, dst E0/E1/E4/E5/E2/E3/E8/E9/EC/ED/EA/EB | **[D]** |
| Route 0x14 | 4 words `1f8c0/1f9c1/1fac6/1fbc7` | **[E]** shared |
| 0x19042c | 1 | **[E]** ABI |
| Speakers | GPIO 0x007/0x104/0x101, DAC2PORT 0x18 | **[D]** |
| Headphones | GPIO 0x107/0x104/0x001, DAC2PORT 0x12 | **[D]** |
| Optical | entries 18/19 already sent by type table | **[E]** |

Do not play audio until the route words read back. If the DSP hangs, the
first suspect is the type table/route, not the patch (the 37 table is
already in `9b484f9`).

### 6.4 Stage 3 — full audio

```sh
sudo modprobe -r snd_hda_codec_creative
sudo modprobe snd_hda_codec_creative z_enable=1 z_hw_stage=3
./tests/z-family-smoke.sh
./tests/z-family-controls.sh
```

| Test | Expected | Status |
|---|---|---|
| Stereo 48 kHz playback | audible, no xrun | **[?]** |
| 5.1 playback | all six Z jacks | **[?]** |
| Mic capture | PCM 0, +30 dB | **[?]** |
| What U Hear | PCM 2, 48 kHz stereo | **[D]** |
| Main optical out/in | 0x0c/0x0d out, 0x0e in | **[?]** |
| 198 µs front base | `0x96/31..36` front pair | **[D]** |
| No 600 Ω / DBpro / Direct | controls absent | **[E]** caps |
| Suspend/resume | route/output restored | **[?]** |

### 6.5 Rollback

```sh
sudo modprobe -r snd_hda_codec_creative
sudo modprobe snd_hda_codec_creative z_enable=0 z_hw_stage=0
# remove/disable the copied 00-z-override.rules
```

A failed stage must leave the card on the in-tree `snd_hda_intel` path.

---

## 7. Unknowns carried by the patch

| Value | Why unknown | What closes it |
|---|---|---|
| BAR2 `0x01c=0x00820680`, `0xc0c=0x83`, `0xc08=0xc1` | CA617 only; no literal in HDA14/75 | BAR2 trace / scope |
| Route source bytes `c0..cb` | CA617 static; Windows generates | Z route readback |
| Pin 1 = 192KSR vs output toggle | INF name vs CA617 table | scope pin 1 at 96/192 |
| DAC2PORT `0x18/0x12` | CA617 only; no literal pair | chip param 0x0d readback |
| `0x18b09c=0x0c` | CA617 only; binary uses fields | codec register readback |
| 198 µs as a DSP value | INF/user DLL only | speaker tuning capture |
| Optical physical `0x0c` vs `0x0d` | INF configures both | optical loopback |
| GPIO polarity/timing (0/4/5/7) | CA617/in-tree only | scope/A-B |
| FP detect pin 2 | INF only | jack plug test |
| PMR1 Z write | HDA logic verified; Z write not captured | Z boot trace |
| Global `PinConfig` fallback for 0027/0x0c/0x0d/0x0e | ctHda reader is SSID-keyed | `GET_CONFIG_DEFAULT` |
| 5.1 / Direct | no Z capture | stage 3 |

---

## 8. Reproduce the verification

```sh
# 37/20 tables vs HDB14/HDB75
python3 - <<'PY'
import re, struct
src = open('cards/z/zxr/zxr_seq.c').read()
def arr(n):
    m = re.search(r'static const u32 ' + n + r'\[\] = \{(.*?)\};', src, re.S)
    b = re.sub(r'/\*.*?\*/', '', m.group(1), flags=re.S)
    return [int(x, 16) for x in re.findall(r'0x[0-9a-fA-F]+', b)]
files = {
    'HDB14': ('/home/darknik/work/zxr-v2-win/cd/Audio/program files/Creative/'
              'Sound Blaster Z-Series/Program/Driver/AMD64/ctHDb.sys',
              (0x4170, 0x4210)),
    'HDB75': ('/tmp/opencode/zxr0075/pf/Creative/Sound Blaster Z Series Driver/'
              'SBZZxRDriver/Driver/AMD64/ctHDb.sys',
              (0x4370, 0x4410)),
}
for name, count in [('z_type_verbs', 37), ('zxr_type_verbs', 20)]:
    got = arr(name)
    for tag, (path, offs) in files.items():
        off = offs[0] if name == 'z_type_verbs' else offs[1]
        vals = list(struct.unpack('<%dI' % count,
                                  open(path, 'rb').read()[off:off + count * 4]))
        print(name, tag, got == vals)
PY

# PMR1 / route function offsets
# HDA14: RVA 0x9e88 (PMR1), 0x12864 (alt DAC)
# HDA75: RVA 0xa62c (PMR1), 0x130dc (alt DAC)
# use objdump/capstone at base+RVA, file = 0x400 + RVA - 0x1000

# build-only (temp tree)
git archive 9b484f9 | tar -x -C /tmp/opencode/03d-build
cd /tmp/opencode/03d-build && git apply /tmp/opencode/03d-z.patch
make -s -C /lib/modules/$(uname -r)/build M=$PWD modules
```
