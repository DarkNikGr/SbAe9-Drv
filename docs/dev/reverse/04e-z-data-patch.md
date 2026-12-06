# 04e — Z data integration patch (P0–P4)

Status: apply-checkable patch against commit `9b484f9`, build-checked in a
temporary worktree. No source in `/home/darknik/work/zxr-final` was modified;
no QEMU was run.

## 1. Target and result

| Item | Value |
|---|---|
| Target commit | `9b484f9` (`z: send the codec-type init tables before CORB`) |
| Patch files | `cards/z/z.h`, `cards/z/z/z.c`, `cards/z/z_cards.c`, `cards/z/z_family.c` |
| `git apply --check` | **PASS**, exit `0`, on a clean worktree at `9b484f9` |
| `git diff --check` | **PASS**, exit `0` |
| Build | **PASS** after applying in a temp worktree: `make -j4` exit `0`; `snd-hda-codec-creative.ko` linked |
| ZxR source changes | none; `cards/z/zxr/*` is untouched |

Patch stat:

```text
 cards/z/z.h        |  43 +++++++++++++++++++-
 cards/z/z/z.c      |  46 +++++++++++++++++++++
 cards/z/z_cards.c  | 107 ++++++++++++++++++++--------------------------
 cards/z/z_family.c |   2 +-
 4 files changed, 130 insertions(+), 68 deletions(-)
```

## 2. Patch

Extract this block to a file and apply it to `9b484f9`:

```sh
python3 - <<'EOF'
import pathlib, re
s = pathlib.Path("docs/dev/reverse/04e-z-data-patch.md").read_text()
m = re.search(r"^diff --git .*?(?=^\x60{3}$)", s, re.S | re.M)
pathlib.Path("/tmp/04e.patch").write_text(m.group(0))
EOF
git apply --check /tmp/04e.patch      # verified 0 on 9b484f9
git apply /tmp/04e.patch
```

```diff
diff --git a/cards/z/z.h b/cards/z/z.h
index 0f8b81e..123db29 100644
--- a/cards/z/z.h
+++ b/cards/z/z.h
@@ -43,6 +43,16 @@ enum z_card_id {
 #define Z_CAP_SPK_SETUP		BIT(15)	/* speaker levels/distances */
 #define Z_CAP_DIRECT		BIT(16)	/* Direct output */
 
+#define Z_CORE_Z_CAPS	(Z_CAP_INPUTS | Z_CAP_SURROUND | Z_CAP_SBX | \
+			 Z_CAP_EQ | Z_CAP_CV | Z_CAP_SPK_SETUP)
+
+/* All Z/Zx/Z SE common bits; 0025 adds Z_CAP_FRONT_PANEL in its row. */
+#define Z_PROFILE_Z_CAPS (Z_CORE_Z_CAPS | Z_CAP_MAIN_OPTICAL | \
+			  Z_CAP_ALT_DACMAP | Z_CAP_HPAMP_SHDN | \
+			  Z_CAP_FP_DETECT | Z_CAP_192KSR)
+
+#define Z_ALT_DAC_MAPPING 0xff010200u
+
 /* Family-shared ZxR/Z/Zx/Z SE types (names keep the ZxR prefix until the
  * family rename step). */
 enum zxr_output {
@@ -198,6 +208,32 @@ struct z_pincfg {
 	u32	cfg;
 };
 
+enum z_gpio_fn {
+	Z_GPIO_ANTIPOP,
+	Z_GPIO_EXT_DAC_RESET,
+	Z_GPIO_192KSR,
+	Z_GPIO_FP_DETECT,
+	Z_GPIO_HPAMP_SHDN,
+	Z_GPIO_FRONT_MUTE,
+	Z_GPIO_NR,
+};
+
+struct z_gpio {
+	u8	pin;		/* 0..7 */
+	bool	valid;
+	u8	path;		/* 0 = NID 1 GPIO verbs, 1 = CA0113 BAR2 0x320 */
+	bool	input;		/* false = output */
+	bool	invert;		/* INF bit 25 */
+	u8	on_value;	/* enabled/unmuted/run/192k; 0xff unknown */
+};
+
+struct z_optical {
+	u8	cad;		/* 1 for Z/Zx/Z SE */
+	u8	out_nid;	/* 0x0c */
+	u8	out_nid_alt;	/* 0x0d, 0 if none */
+	u8	in_nid;		/* 0x0e */
+};
+
 /*
  * One PCI/codec variant. Z has three PCI subsystems/codec SSIDs and shares
  * one board; Zx, Z SE and ZxR each have one.
@@ -211,12 +247,17 @@ struct z_card_desc {
 	u32		z_caps;		/* Z_CAP_* only; never CREATIVE_CAP_* */
 	const struct z_pincfg *pincfg;
 	unsigned int	pincfg_count;
+	const struct z_gpio *gpio;
+	const struct z_optical *optical;	/* pointer: static z_cards[] cannot
+						 * copy a struct value */
 	u8		out_pins[3];	/* output-switch GPIO pins */
 	u8		out_spk[3];	/* their values for speakers */
 	u8		out_hp[3];	/* their values for headphones */
 	u8		dac2port_spk;
 	u8		dac2port_hp;
-	unsigned int	calib_delay_us;
+	u32		alt_dac_mapping;
+	bool		use_alt_dacmap;
+	u16		calib_delay_us[6];	/* FL,FR,C,LFE,RL,RR */
 	u8		main_cad;
 	u8		dbpro_cad;
 	u32		dbpro_ssid;
diff --git a/cards/z/z/z.c b/cards/z/z/z.c
index 5084481..02e6f68 100644
--- a/cards/z/z/z.c
+++ b/cards/z/z/z.c
@@ -6,3 +6,49 @@
 // profile. This file is the home for their differences (added as they are
 // verified); it must not contain AE-9 or AE-7 code.
 #include "creative.h"
+#include "../z.h"
+
+/* 0023/0024/0025/0028: 689-698 / 700-709 / 711-720 / 722-731;
+ * 0x0c/0x0d/0x0e/0x13 are the global block 667-684. */
+static const struct z_pincfg z_pincfg_zbase[] = {
+	{ 0x0b, 0x01017010 },	/* 3.5 mm rear Line Out front L/R */
+	{ 0x0c, 0x014510f0 },	/* S/PDIF Out 1, optical */
+	{ 0x0d, 0x014510f0 },	/* Digital Out, optical */
+	{ 0x0e, 0x01c520f0 },	/* S/PDIF In, optical */
+	{ 0x0f, 0x0221701f },	/* 3.5 mm HP Out */
+	{ 0x10, 0x01017012 },	/* 3.5 mm Center/LFE or FP HP */
+	{ 0x11, 0x01017011 },	/* 3.5 mm Rear L/R / LineMicIn2 */
+	{ 0x12, 0x01a170f0 },	/* 3.5 mm Mic In / LineIn1 */
+	{ 0x13, 0x908700f0 },	/* What U Hear */
+};
+
+/* 0027 only: no PinConfig\11020027; global block 667-684 applies. */
+static const struct z_pincfg z_pincfg_z27[] = {
+	{ 0x0b, 0x01014110 },	/* LineOut front L/R, green */
+	{ 0x0c, 0x014510f0 },	/* S/PDIF Out 1, optical */
+	{ 0x0d, 0x014510f0 },	/* Digital Out, optical */
+	{ 0x0e, 0x01c520f0 },	/* S/PDIF In, optical */
+	{ 0x0f, 0x0221401f },	/* HP Out, green */
+	{ 0x10, 0x01016011 },	/* LineOut, orange */
+	{ 0x11, 0x01013014 },	/* LineOut, blue */
+	{ 0x12, 0x01a190f0 },	/* Mic In, pink */
+	{ 0x13, 0x908700f0 },	/* What U Hear */
+};
+
+/* ALL: 760-765 / 767-772 / 774-779 / 781-786 / 789-794 (identical). */
+static const struct z_gpio z_gpio_z[Z_GPIO_NR] = {
+	[Z_GPIO_ANTIPOP]       = { 0, true, 0, false, false, 0xff },
+	[Z_GPIO_EXT_DAC_RESET] = { 5, true, 0, false, false, 1 },
+	[Z_GPIO_192KSR]        = { 1, true, 0, false, false, 1 },
+	[Z_GPIO_FP_DETECT]     = { 2, true, 1, true,  true,  0xff },
+	[Z_GPIO_HPAMP_SHDN]    = { 4, true, 1, false, true,  1 },
+	[Z_GPIO_FRONT_MUTE]    = { 7, true, 1, false, false, 0 },
+};
+
+/* ALL: FL,FR,C,LFE,RL,RR; 911/914/917/920/923; 0xc6 = 198 us. */
+#define Z_CALIB_DELAY_Z { 198, 198, 0, 0, 0, 0 }
+
+/* ALL: codec 1, 0x0c/0x0d out (physical unknown), 0x0e in. */
+static const struct z_optical z_optical_z = {
+	.cad = 1, .out_nid = 0x0c, .out_nid_alt = 0x0d, .in_nid = 0x0e,
+};
diff --git a/cards/z/z_cards.c b/cards/z/z_cards.c
index 22b381d..bb21471 100644
--- a/cards/z/z_cards.c
+++ b/cards/z/z_cards.c
@@ -8,18 +8,8 @@
 #include "creative.h"
 #include "z.h"
 
-/* Z / Zx / Z SE pin defaults (INF20:689-731, global block 667-687). */
-static const struct z_pincfg z_pincfgs[] = {
-	{ 0x0b, 0x01017010 },	/* 3.5 mm rear Line Out front L/R */
-	{ 0x0c, 0x014510f0 },	/* S/PDIF Out 1 (optical) */
-	{ 0x0d, 0x014510f0 },	/* Digital Out (optical) */
-	{ 0x0e, 0x01c520f0 },	/* S/PDIF In (optical) */
-	{ 0x0f, 0x0221701f },	/* 3.5 mm rear HP Out */
-	{ 0x10, 0x01017012 },	/* 3.5 mm Center/LFE or FP HP */
-	{ 0x11, 0x01017011 },	/* 3.5 mm Rear L/R / LineMicIn2 */
-	{ 0x12, 0x01a170f0 },	/* 3.5 mm Mic In / LineIn1 */
-	{ 0x13, 0x908700f0 },	/* What U Hear */
-};
+/* Z/Zx/Z SE data (z_pincfg_zbase, z_pincfg_z27, z_gpio_z,
+ * z_calib_delay_z, z_optical_z) lives in cards/z/z/z.c. */
 
 /* ZxR codec-1 pin defaults (INF20:733-750). */
 static const struct z_pincfg zxr_pincfgs[] = {
@@ -34,72 +24,57 @@ static const struct z_pincfg zxr_pincfgs[] = {
 	{ 0x13, 0x908700f0 },	/* What U Hear */
 };
 
-#define Z_CORE_Z_CAPS	(Z_CAP_INPUTS | Z_CAP_SURROUND | Z_CAP_SBX | \
-			 Z_CAP_EQ | Z_CAP_CV | Z_CAP_SPK_SETUP)
-#define Z_SUBFAMILY_Z_CAPS (Z_CORE_Z_CAPS | Z_CAP_MAIN_OPTICAL | \
-			    Z_CAP_ALT_DACMAP | Z_CAP_HPAMP_SHDN | Z_CAP_FP_DETECT)
+/* ZxR codec 2 (DBpro): 0x0c out, 0x0e in. */
+static const struct z_optical zxr_optical = { 2, 0x0c, 0, 0x0e };
+
 #define Z_ZXR_Z_CAPS	(Z_CORE_Z_CAPS | Z_CAP_DBPRO | Z_CAP_600OHM | \
 			 Z_CAP_I2S_DAC | Z_CAP_SURROUND_RELAY | \
 			 Z_CAP_FRONT_PANEL | Z_CAP_192KSR | Z_CAP_DIRECT)
 
+/* out_pins is the provisional in-tree table; pin 1 is 192KSR and must not
+ * be driven from output switching until the 04c §7-5 capture lands. */
+#define Z_PROFILE_ROW(_id, _pci, _ssid, _name, _drv, _pincfg, _extra_caps) \
+{									\
+	.id = _id, .pci_subsys = _pci, .codec_ssid = _ssid,		\
+	.name = _name, .driver_id = _drv,				\
+	.z_caps = Z_PROFILE_Z_CAPS | (_extra_caps),			\
+	.pincfg = _pincfg, .pincfg_count = ARRAY_SIZE(_pincfg),		\
+	.gpio = z_gpio_z, .optical = &z_optical_z,			\
+	.out_pins = { 7, 4, 1 }, .out_spk = { 0, 1, 1 },		\
+	.out_hp = { 1, 1, 0 },						\
+	.dac2port_spk = 0x18, .dac2port_hp = 0x12,			\
+	.alt_dac_mapping = Z_ALT_DAC_MAPPING, .use_alt_dacmap = true,	\
+	.calib_delay_us = Z_CALIB_DELAY_Z,			\
+	.main_cad = 1, .firmware_name = "ctefx.bin",			\
+	.dsp_ready_addr = 0x40004,					\
+	.pmr1_snsp = 0, .pmr1_pdsns = 0, .line_out_clamp = true,		\
+}
+
 const struct z_card_desc z_cards[] = {
 	/* Sound Blaster Z: three PCI/codec subsystem pairs, one board. */
-	{ .id = Z_CARD_Z, .pci_subsys = 0x0023, .codec_ssid = 0x11020023,
-	  .name = "Sound Blaster Z", .driver_id = "SB-Z",
-	  .z_caps = Z_SUBFAMILY_Z_CAPS,
-	  .pincfg = z_pincfgs, .pincfg_count = ARRAY_SIZE(z_pincfgs),
-	  .out_pins = { 7, 4, 1 }, .out_spk = { 0, 1, 1 },
-	  .out_hp = { 1, 1, 0 }, .dac2port_spk = 0x18, .dac2port_hp = 0x12,
-	  .calib_delay_us = 198, .main_cad = 1,
-	  .firmware_name = "ctefx.bin", .dsp_ready_addr = 0x40004,
-	  .pmr1_snsp = 0, .line_out_clamp = true },
-	{ .id = Z_CARD_Z, .pci_subsys = 0x0024, .codec_ssid = 0x11020024,
-	  .name = "Sound Blaster Z", .driver_id = "SB-Z",
-	  .z_caps = Z_SUBFAMILY_Z_CAPS,
-	  .pincfg = z_pincfgs, .pincfg_count = ARRAY_SIZE(z_pincfgs),
-	  .out_pins = { 7, 4, 1 }, .out_spk = { 0, 1, 1 },
-	  .out_hp = { 1, 1, 0 }, .dac2port_spk = 0x18, .dac2port_hp = 0x12,
-	  .calib_delay_us = 198, .main_cad = 1,
-	  .firmware_name = "ctefx.bin", .dsp_ready_addr = 0x40004,
-	  .pmr1_snsp = 0, .line_out_clamp = true },
-	/* 0027 has no PinConfig block and inherits the generic codec map. */
-	{ .id = Z_CARD_Z, .pci_subsys = 0x0027, .codec_ssid = 0x11020027,
-	  .name = "Sound Blaster Z", .driver_id = "SB-Z",
-	  .z_caps = Z_SUBFAMILY_Z_CAPS,
-	  .pincfg = NULL, .pincfg_count = 0,
-	  .out_pins = { 7, 4, 1 }, .out_spk = { 0, 1, 1 },
-	  .out_hp = { 1, 1, 0 }, .dac2port_spk = 0x18, .dac2port_hp = 0x12,
-	  .calib_delay_us = 198, .main_cad = 1,
-	  .firmware_name = "ctefx.bin", .dsp_ready_addr = 0x40004,
-	  .pmr1_snsp = 0, .line_out_clamp = true },
-	{ .id = Z_CARD_ZX, .pci_subsys = 0x0025, .codec_ssid = 0x11020025,
-	  .name = "Sound Blaster Zx", .driver_id = "SB-Zx",
-	  .z_caps = Z_SUBFAMILY_Z_CAPS | Z_CAP_FRONT_PANEL,
-	  .pincfg = z_pincfgs, .pincfg_count = ARRAY_SIZE(z_pincfgs),
-	  .out_pins = { 7, 4, 1 }, .out_spk = { 0, 1, 1 },
-	  .out_hp = { 1, 1, 0 }, .dac2port_spk = 0x18, .dac2port_hp = 0x12,
-	  .calib_delay_us = 198, .main_cad = 1,
-	  .firmware_name = "ctefx.bin", .dsp_ready_addr = 0x40004,
-	  .pmr1_snsp = 0, .line_out_clamp = true },
-	{ .id = Z_CARD_ZSE, .pci_subsys = 0x0028, .codec_ssid = 0x11020028,
-	  .name = "Sound Blaster Z SE", .driver_id = "SB-ZSE",
-	  .z_caps = Z_SUBFAMILY_Z_CAPS,
-	  .pincfg = z_pincfgs, .pincfg_count = ARRAY_SIZE(z_pincfgs),
-	  .out_pins = { 7, 4, 1 }, .out_spk = { 0, 1, 1 },
-	  .out_hp = { 1, 1, 0 }, .dac2port_spk = 0x18, .dac2port_hp = 0x12,
-	  .calib_delay_us = 198, .main_cad = 1,
-	  .firmware_name = "ctefx.bin", .dsp_ready_addr = 0x40004,
-	  .pmr1_snsp = 0, .line_out_clamp = true },
+	Z_PROFILE_ROW(Z_CARD_Z,   0x0023, 0x11020023, "Sound Blaster Z",
+		      "SB-Z", z_pincfg_zbase, 0),
+	Z_PROFILE_ROW(Z_CARD_Z,   0x0024, 0x11020024, "Sound Blaster Z",
+		      "SB-Z", z_pincfg_zbase, 0),
+	/* 0027 has no PinConfig block; use the inherited global block. */
+	Z_PROFILE_ROW(Z_CARD_Z,   0x0027, 0x11020027, "Sound Blaster Z",
+		      "SB-Z", z_pincfg_z27, 0),
+	Z_PROFILE_ROW(Z_CARD_ZX,  0x0025, 0x11020025, "Sound Blaster Zx",
+		      "SB-Zx", z_pincfg_zbase, Z_CAP_FRONT_PANEL),
+	Z_PROFILE_ROW(Z_CARD_ZSE, 0x0028, 0x11020028, "Sound Blaster Z SE",
+		      "SB-ZSE", z_pincfg_zbase, 0),
 	{ .id = Z_CARD_ZXR, .pci_subsys = 0x0033, .codec_ssid = 0x11020033,
 	  .name = "Sound Blaster ZxR", .driver_id = "SB-ZxR",
 	  .z_caps = Z_ZXR_Z_CAPS,
 	  .pincfg = zxr_pincfgs, .pincfg_count = ARRAY_SIZE(zxr_pincfgs),
+	  .gpio = NULL, .optical = &zxr_optical,
 	  .out_pins = { 2, 3, 5 }, .out_spk = { 1, 1, 0 },
 	  .out_hp = { 0, 1, 1 }, .dac2port_spk = 0x24, .dac2port_hp = 0x21,
-	  .calib_delay_us = 220, .main_cad = 1, .dbpro_cad = 2,
-	  .dbpro_ssid = 0x1102003f, .firmware_name = "ctefx.bin",
-	  .dsp_ready_addr = 0x40004, .direct_capable = true,
-	  .pmr1_pdsns = 1, .line_out_clamp = false },
+	  .alt_dac_mapping = Z_ALT_DAC_MAPPING, .use_alt_dacmap = false,
+	  .calib_delay_us = { 0, 0, 220, 220, 220, 220 },
+	  .main_cad = 1, .dbpro_cad = 2, .dbpro_ssid = 0x1102003f,
+	  .firmware_name = "ctefx.bin", .dsp_ready_addr = 0x40004,
+	  .direct_capable = true, .pmr1_pdsns = 1, .line_out_clamp = false },
 };
 const unsigned int z_card_count = ARRAY_SIZE(z_cards);
 
diff --git a/cards/z/z_family.c b/cards/z/z_family.c
index 46acd90..1772946 100644
--- a/cards/z/z_family.c
+++ b/cards/z/z_family.c
@@ -2,6 +2,6 @@
 // Z family core unit: the ZxR (and the Z/Zx/Z SE quirks) share this
 // translation unit. The ZxR file is card-local; the Z file holds the
 // remaining Z-family quirks. The family descriptor table is not bound yet.
+#include "z/z.c"
 #include "z_cards.c"
 #include "zxr/zxr_core.c"
-#include "z/z.c"
```

## 3. What the patch does (P0–P4 mapping)

| Step | Patch content |
|---|---|
| P0 | No content; baseline `9b484f9` builds before the patch. |
| P1 | `z.h`: adds `Z_CORE_Z_CAPS`, `Z_PROFILE_Z_CAPS`, `Z_ALT_DAC_MAPPING`; adds `struct z_gpio`/`struct z_optical`; adds `gpio`, `optical`, `alt_dac_mapping`, `use_alt_dacmap` to `z_card_desc`. `calib_delay_us` is changed in the same patch (P3) to keep one atomic type change. |
| P2 | `z/z.c`: adds `z_pincfg_zbase[]`, `z_pincfg_z27[]`, `z_gpio_z[]`, `z_optical_z`, and `Z_CALIB_DELAY_Z`. `z_family.c`: includes `z/z.c` before `z_cards.c`. `z_cards.c`: drops the old `z_pincfgs[]`/`Z_SUBFAMILY_Z_CAPS`, adds `zxr_optical`, and wires the five Z rows through `Z_PROFILE_ROW`. |
| P3 | `z.h`/`z_cards.c`: `calib_delay_us` becomes `u16[6]`; Z rows use `{198,198,0,0,0,0}`; ZxR row uses `{0,0,220,220,220,220}`. This is the only mechanical ZxR change. |
| P4 | **Deferred, not applied.** P4 was optional: move ZxR `zxr_pincfgs`/optical/GPIO into `zxr/` and add `zxr_gpio`. That would move card-only data and add a ZxR GPIO map, which is outside the requested “ZxR mechanical updates only”. The patch keeps ZxR data in `z_cards.c`; a later P4 can move it without changing this patch. |

No runtime code consumes `gpio`, `optical`, `alt_dac_mapping`,
`use_alt_dacmap` or `calib_delay_us` at `9b484f9` (`git grep` finds only
`z.h`/`z_cards.c`), so this patch is data-only.

## 4. Build-only checks performed

In `/tmp/opencode/zxr-9b-check` (a detached worktree at `9b484f9`):

```sh
git apply /tmp/04e.patch
make -j4
```

Result: exit `0`; `CC [M]` for `creative_core.o`, `cards/common/*.o`,
`cards/ae/ae_family.o`, `cards/ae/ae9/ae9_i2c.o`; `LD [M]
snd-hda-codec-creative.ko`; `MODPOST Module.symvers`; BTF skipped only
because `vmlinux` is unavailable on this host.

`git diff --check` also exits `0`; there are no whitespace errors.

## 5. ZxR regression checks

| Check | Result |
|---|---|
| `cards/z/zxr/*` changed? | **No**; `git diff --name-only` lists only the four files above. |
| `zxr_pincfgs[]` entries changed? | **No**; the patch leaves all nine ZxR dwords untouched. |
| ZxR output pins | `{2,3,5}`, `out_spk {1,1,0}`, `out_hp {0,1,1}` unchanged. |
| ZxR DAC2PORT | `0x24/0x21` unchanged. |
| ZxR DBpro | `dbpro_cad=2`, `dbpro_ssid=0x1102003f` unchanged. |
| ZxR 600 Ω/I2S/surround/PLL | No source or data change in `zxr/`. |
| ZxR `pmr1_pdsns` / clamp / direct | `1` / `false` / `true` unchanged. |
| ZxR delay | scalar `220` becomes `{0,0,220,220,220,220}`; no reader at `9b484f9`, so no behavior. |
| ZxR optical | new pointer to `zxr_optical = {2,0x0c,0,0x0e}`; no reader, no behavior. |
| ZxR `gpio` | `NULL`; no reader, no behavior. |
| Build | `make -j4` exit `0`. |

The only ZxR initializer difference is the mandated field-type change plus
new unused fields; the ZxR probe/stream paths are untouched.

## 6. First-probe checks (not run here)

These are for the first hardware probe after the patch; no hardware/QEMU was
used in this workstream.

1. `lspci -nn`, `cat /proc/asound/cardX/codec#0`, `dmesg`: codec SSID
   `11020023/24/25/27/28` selects the expected `z_cards[]` row.
2. `GET_CONFIG_DEFAULT` for `0x0b–0x13`: matches `z_pincfg_zbase` for
   `0023/0024/0025/0028` and `z_pincfg_z27` for `0027`; `0x0e=0x01c520f0`,
   `0x11=0x01017011`.
3. GPIO: read direction/data for pins 0/1/2/4/5/7; do **not** drive pin 1
   from output switching (192KSR conflict).
4. DAC2PORT `0x0d`: `0x18` speakers / `0x12` headphones.
5. Delays `0x96/0x31..0x36`: `198,198,0,0,0,0` µs.
6. Optical: loopback `0x0c` and `0x0d`; `0x0e` input; identify the physical
   TOSLINK.
7. Jack: plug/unplug HP/mic; read GPIO 2 and `GET_PIN_SENSE` on
   `0x0f/0x10/0x12`.
8. ZxR probe: 220 µs array and `{2,3,5}` output table unchanged; no new
   warnings.

## 7. Unknowns deliberately not encoded

- `0027` global pincfg vs codec defaults (array is provided; capture decides
  whether `NULL` is equivalent).
- Which of `0x0c`/`0x0d` is the physical optical out.
- Path-0 GPIO transport (`0x320` vs NID 1 verbs).
- Pin 1 `ExternalDAC_192KSR` polarity and per-rate vs per-output use.
- Direct DAC2PORT and `direct_capable` for Z.
- `ExternalDACReset`, `AntiPop`, `HPAMP_SHDN`, `FP_Detect` polarity.
- `ConfigEx`, `0x18`, `0x0f` front/rear location, DAC/ADC parts, 5.1 >48 kHz.

The patch only stores the known INF/in-tree data. It does not enable any
runtime consumer, so none of these unknowns changes current behavior.
