# 01h — C6 sequence split (zxr_seq.c → family z_seq.c)

Workstream 1h. C6 plan/patch against `1118bff`, after C3 (InFX), C4 (OutFX),
1g (type-verb sender) and the Z SE skeleton. Reads `05g` C6, `05j`, and the
current tree. **No source edits**, no QEMU.

C6 is split into:

- **C6a (apply-checkable here):** move the dependency-free family sequence
  prefix into `cards/z/z_seq.c`, change the include point, leave the rest in
  `cards/z/zxr/zxr_seq.c`. Builds clean; no behavior change.
- **C6b/C6c (plan):** power/wake/capture/SCP/routes/InFX and
  `prepare_codec` need the family pin/stream/hook API because the code still
  uses ZxR pin/stream constants and calls the card output/Direct/DBpro/PMR1
  helpers. 05g's raw line ranges are stale; §1 uses current lines.

`git apply --check /tmp/c6a.patch` against `1118bff`: **clean**.
Built in a `/tmp` copy with `make ... modules -j4`: **exit 0, 0 warnings**.

---

## 1. C6 map at `1118bff`

Line ranges are current `cards/z/zxr/zxr_seq.c` (1,742 lines), function start
to next function start. "C6a" = moved by the patch in §4.

### 1.1 Family candidates

| lines | group | target | notes |
|---|---|---|---|
| 6-21 | `zxr_bar2_init` | **C6a** | dependency-free |
| 22-27 | `zxr_chip_status` | **C6a** | uses `Z_MAIN_CAD` |
| 28-46 | `zxr_param` | **C6a** | |
| 47-53 | `zxr_rate` | **C6a** | |
| 54-65 | `zxr_8051_write` | **C6a** | |
| 66-70 | `zxr_pll` | **C6a** | |
| 71-83 | `zxr_set_output_pin` | **C6a** | generic pin writer |
| 114-151 | `zxr_init_verbs` | **C6a** | same verbs for all Z |
| 204-243 | `zxr_set_clocks` | **C6a** | PLL/clock block |
| 167-203 | `zxr_set_pin_configs` | C6b | needs card `zxr_pin_configs[]` (152-166) as an argument |
| 244-249 | `zxr_read_power` | C6b | |
| 250-254 | `zxr_power_is_d0` | C6b | |
| 255-287 | `zxr_log_codec_power` | C6b | uses card mic pin/ADC constants today |
| 293-401 | `creative_zxr_prepare_capture` | C6b | needs mic/ADC pins from descriptor |
| 402-469 | `zxr_wake_codec_node` | C6b | generic CAD walk; DBpro delay/policy becomes a card hook |
| 481-487 | `zxr_wake_mic` | C6b | mic/ADC pins from descriptor |
| 488-498 | `zxr_require_group_d0` | C6b | |
| 499-518 | `zxr_wake_codec` | C6b | |
| 598-680 | `zxr_prepare_codec` | C6c | calls card PMR1/mute/pin-config hooks |
| 681-687 | `zxr_stream` | C6b | |
| 688-717 | `zxr_scp` | C6b | |
| 718-791 | monitor value/write/apply/sync | C6b | remove the `creative_is_zxr()` guard at 785 |
| 792-827 | `zxr_effect_scp`, `zxr_speaker_mute` | C6b | |
| 828-861 | What U Hear prepare/release | C6b | WUH pin/ADC/conn from descriptor |
| 862-1065 | remap/DMA/diag/log/start-streams | C6b | stream IDs from descriptor |
| 1055-1097 | mic boost/capture | C6b | mic pin/ADC from descriptor |
| 1166-1276 | mic direct/setup/recover, InFX enable | C6b | |
| 1431-1473 | idle queue/refs, stop playback route | C6b | stream IDs from descriptor |
| 1536-1550 | `zxr_playback_route` | C6b | |
| 1677-1742 | processed route/restore, `zxr_route_init` | C6b | `route_init` calls card output/Direct hooks |

### 1.2 Card-only (stays in `zxr_seq.c`)

| lines | group | reason |
|---|---|---|
| 84-103 | `zxr_mute_pins` | ZxR pin set; move to C6b only if descriptor pins replace the constants |
| 104-113 | `zxr_force_amps_off` | ZxR GPIO commands |
| 152-166 | `zxr_pin_configs[]` | ZxR table |
| 470-474 | `zxr_wake_node` | main-CAD wrapper |
| 475-480 | `creative_zxr_wake_dbpro_node` | CAD-2 wrapper |
| 519-591 | `zxr_pmr1` | ZxR PDSNS/0x18b030 |
| 541-597 | `zxr_type_verbs[]`, DBpro stub | card codec tables |
| 1098-1165 | DBpro line-in | CAD-2/pin 0x11 |
| 1277-1430 | headphone/RCA/speaker output router | ZxR relay/pin policy |
| 1474-1535 | `zxr_set_dsp_playback_ref` | task boundary: DSP ref stays card-only |
| 1562-1676 | Direct clock/copy/route | ZxR Direct/RCA |

`zxr_prepare_codec` (598-680) is family in C6c but currently calls
`zxr_pmr1`, `zxr_mute_pins`, `zxr_set_pin_configs`, `zxr_wake_mic`,
`zxr_init_verbs`, `zxr_set_clocks`; those become `z_seq_ops` hooks plus the
family helpers.

---

## 2. Family API and fields

The full C6b/C6c split needs one family hardware profile and one ops table.
Put them in `cards/z/z.h` and point each `struct z_card_desc` at them.

```c
enum z_seq_pin {
	Z_SEQ_FRONT_PIN, Z_SEQ_REAR_HP_PIN, Z_SEQ_ACM_HP_PIN,
	Z_SEQ_CENTER_LFE_PIN, Z_SEQ_REAR_SURR_PIN,
	Z_SEQ_MIC_PIN, Z_SEQ_ADC, Z_SEQ_WUH_PIN, Z_SEQ_WUH_ADC,
	Z_SEQ_DAC, Z_SEQ_DIRECT_DAC, Z_SEQ_PIN_COUNT
};

enum z_seq_stream {
	Z_SEQ_PLAYBACK_STREAM, Z_SEQ_DIRECT_REF_STREAM,
	Z_SEQ_DSP_PLAYBACK_STREAM, Z_SEQ_PLAYBACK_CP,
	Z_SEQ_RCA_SRC_CP, Z_SEQ_WUH_CONN, Z_SEQ_COUNT
};

struct z_seq_hw {
	u8 main_cad;
	u8 dbpro_cad;
	u8 pins[Z_SEQ_PIN_COUNT];
	u8 streams[Z_SEQ_COUNT];
	u32 rca_src_ctl;		/* 0x18a020 */
	u8 src_clock_96, src_clock_192;	/* 0x43 / 0x83 */
	u8 pmr1_snsp, pmr1_pdsns;
};

struct z_seq_ops {
	int (*pmr1)(struct creative_chip *chip);
	int (*mute_pins)(struct creative_chip *chip);
	int (*set_pin_configs)(struct creative_chip *chip);
	int (*setup_output)(struct creative_chip *chip, bool speakers);
	int (*direct_route)(struct creative_chip *chip, unsigned int rate);
	int (*set_dsp_ref)(struct creative_chip *chip, bool on);
	int (*dbpro_prepare)(struct creative_chip *chip);
	int (*line_in_prepare)(struct creative_chip *chip);
	void (*line_in_restore)(struct creative_chip *chip);
};
```

`struct z_card_desc` gains `const struct z_seq_hw *seq_hw;` and
`const struct z_seq_ops *seq_ops;`. `z_card(chip)` already exists; family
helpers use it and return `-EOPNOTSUPP` when a hook is NULL.

State:
- family (`struct z_state`): output, volume, capture/mic flags, monitor,
  InFX requested/applied, WUH state, route flags, `src_clock`.
- card (`struct zxr_state`): `hp_gain_*`, `line_in_*`, `direct_*`,
  DBpro counters, `dsp_playback_ref`/`dsp_ref_*` (task keeps DSP ref card).
- No new `chip->zxr` in family code.

Naming: C6a leaves the moved helpers named `zxr_*` to keep the diff
mechanical; C7 renames them to `z_*` when the transport helpers move to
`z_core.c`. The only ZXR constant removed by C6a is `ZXR_MAIN_CAD`
(replaced by `Z_MAIN_CAD`).

---

## 3. Call order

C6 must not change the current `zxr_bringup()` order; C8 later moves
`zxr_hda_start()`/`zxr_bringup()` to `z_core.c`.

| # | current call | C6 owner |
|---:|---|---|
| 1 | `zxr_hda_start`: CAD-1 type table, `creative_corb_init`, identify/DBpro | C8 (unchanged) |
| 2 | `zxr_prepare_codec`: wake/mute, reset, PMR1, pin configs, mic wake, BAR2, flags, init verbs, clocks | C6c family; card `pmr1`/`mute`/pin hooks |
| 3 | DSP widget unsolicited, `z_load_firmware` | C8 (unchanged) |
| 4 | `zxr_route_init`: mute, SCP defaults, mic direct, start streams, clock, processed route, monitor off | C6b family; card Direct/output hooks |
| 5 | `zxr_setup_output` / Direct | card (C6) |
| 6 | `zxr_set_pin_configs` reapply after FLS | C6b family with card table |

C6a only changes where the prefix is compiled (inside `zxr_core.c` after the
transport helpers), not the call order.

---

## 4. C6a patch (apply-checkable)

Moves lines 6-83, 114-151 and 204-243 into `z_seq.c`, changes
`z_family.c`/`zxr_core.c` so `z_seq.c` is included from `zxr_core.c:586`
(after `zxr_read`/`zxr_write`/`zxr_chip_verb`), and appends
`#include "zxr/zxr_seq.c"` to `z_seq.c`. The rest of `zxr_seq.c` stays put.

```diff
--- a/cards/z/z_seq.c
+++ b/cards/z/z_seq.c
@@ -6,6 +6,9 @@
 // 20-dword ZxR table stays card-local in cards/z/zxr/zxr_seq.c and is passed
 // in by the caller.
 //
+// C6a also holds the dependency-free family sequence prefix (BAR2/param/PLL,
+// init verbs, clocks); the rest of the ZxR sequence stays in zxr_seq.c.
+//
 // The dwords are full ICW words: (CAD1 | nid | verb | value). They are sent
 // through creative_icw_send_verb() (BAR+0x60 / IRS 0x68) before CORB is
 // initialised, mirroring the Windows bus filter's early codec init.
@@ -14,6 +17,163 @@
 #include "creative.h"
 #include "z.h"
 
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
+
+static int zxr_chip_status(struct creative_chip *chip, u32 *status)
+{
+	return zxr_read(chip, Z_MAIN_CAD, WIDGET_CHIP_CTRL,
+			VENDOR_CHIPIO_STATUS, 0, status);
+}
+
+static int zxr_param(struct creative_chip *chip, u8 id, u8 val)
+{
+	u32 status;
+	int err, io_err;
+
+	if (id < 32 && val < 8)
+		return zxr_chip_verb(chip, VENDOR_CHIPIO_PARAM_SET,
+				     (val << 5) | id);
+
+	err = read_poll_timeout(zxr_chip_status, io_err, io_err || !status,
+				1000, 100000, false, chip, &status);
+	if (err || io_err)
+		return err ?: io_err;
+	err = zxr_chip_verb(chip, VENDOR_CHIPIO_PARAM_EX_ID_SET, id);
+	if (err)
+		return err;
+	return zxr_chip_verb(chip, VENDOR_CHIPIO_PARAM_EX_VALUE_SET, val);
+}
+
+static int zxr_rate(struct creative_chip *chip, u8 connection, u8 rate)
+{
+	int err = zxr_param(chip, CONTROL_PARAM_CONN_POINT_ID, connection);
+
+	return err ?: zxr_param(chip, CONTROL_PARAM_CONN_POINT_SR, rate);
+}
+
+static int zxr_8051_write(struct creative_chip *chip, u16 addr,
+			  u16 write_verb, u8 value)
+{
+	int err;
+
+	err = zxr_chip_verb(chip, VENDOR_CHIPIO_8051_ADDRESS_LOW, addr & 0xff);
+	if (!err)
+		err = zxr_chip_verb(chip, VENDOR_CHIPIO_8051_ADDRESS_HIGH,
+				    addr >> 8);
+	return err ?: zxr_chip_verb(chip, write_verb, value);
+}
+
+static int zxr_pll(struct creative_chip *chip, u8 reg, u8 val)
+{
+	return zxr_8051_write(chip, reg, VENDOR_CHIPIO_PLL_PMU_WRITE, val);
+}
+
+static int zxr_set_output_pin(struct creative_chip *chip, u8 nid, u16 mode)
+{
+	u32 ctl;
+	int err;
+
+	err = zxr_write(chip, nid, AC_VERB_SET_PIN_WIDGET_CONTROL, mode);
+	err = err ?: zxr_read(chip, Z_MAIN_CAD, nid,
+			      AC_VERB_GET_PIN_WIDGET_CONTROL, 0, &ctl);
+	if (err)
+		return err;
+	return (ctl & (AC_PINCTL_OUT_EN | AC_PINCTL_HP_EN)) == mode ? 0 : -EIO;
+}
+
+/* ca0132_init_verbs0/1 as used by QUIRK_ZXR, before the firmware. */
+static int zxr_init_verbs(struct creative_chip *chip)
+{
+	static const struct { u16 verb; u8 value; } init[] = {
+		{ 0x70d, 0xf0 }, { 0x70e, 0xfe }, { 0x707, 0x75 },
+		{ 0x707, 0xd3 }, { 0x707, 0x09 }, { 0x707, 0x53 },
+		{ 0x707, 0xd4 }, { 0x707, 0xef }, { 0x707, 0x75 },
+		{ 0x707, 0xd3 }, { 0x707, 0x09 }, { 0x707, 0x02 },
+		{ 0x707, 0x37 }, { 0x707, 0x78 }, { 0x53c, 0xce },
+		{ 0x575, 0xc9 }, { 0x53d, 0xce }, { 0x5b7, 0xc9 },
+		{ 0x70d, 0xe8 }, { 0x70e, 0xfe }, { 0x707, 0x02 },
+		{ 0x707, 0x68 }, { 0x707, 0x62 }, { 0x53a, 0xce },
+		{ 0x546, 0xc9 }, { 0x53b, 0xce }, { 0x5e8, 0xc9 },
+		{ 0x70d, 0x20 }, { 0x70e, 0x19 }, { 0x707, 0x00 },
+		{ 0x539, 0xce }, { 0x546, 0xc9 }, { 0x70d, 0xb7 },
+		{ 0x70e, 0x09 }, { 0x707, 0x10 }, { 0x70d, 0xaf },
+		{ 0x70e, 0x09 }, { 0x707, 0x01 }, { 0x707, 0x05 },
+		{ 0x70d, 0x73 }, { 0x70e, 0x09 }, { 0x707, 0x14 },
+		{ 0x6ff, 0xc4 },
+	};
+	unsigned int i;
+	int err;
+
+	for (i = 0; i < ARRAY_SIZE(init); i++) {
+		err = zxr_chip_verb(chip, init[i].verb, init[i].value);
+		if (err)
+			return err;
+	}
+	return 0;
+}
+
+/*
+ * ZxR pin configuration defaults from ctHda.inf [PinConfig.AddReg],
+ * PinConfig\11020033 (byte-for-byte identical in the 2014 and 2020
+ * packages). Windows applies these through ctHda!0x80dc (HDA verbs
+ * 0x71c..0x71f) for every node; Linux used to leave the codec/BIOS
+ * defaults, so pins 0x0c/0x0e (which the ZxR marks "no physical
+ * connection") kept jack-detect-capable defaults.
+ */
+static int zxr_set_clocks(struct creative_chip *chip)
+{
+	static const struct { u8 reg, value; } pll[] = {
+		{ 0x43, 0x08 }, { 0x40, 0x0c }, { 0x41, 0x0b },
+		{ 0x42, 0x07 }, { 0x45, 0x0d },
+		/* chipio_enable_clocks() just before loading the DSP. */
+		{ 0x00, 0xff }, { 0x05, 0x0b }, { 0x06, 0xff },
+	};
+	unsigned int i;
+	int err;
+
+	err = creative_dsp_chipio_write(chip, 0x189000, 0x1f100);
+	if (err)
+		return err;
+	msleep(50);
+	err = creative_dsp_chipio_write(chip, 0x18900c, 0x1f100);
+	if (err)
+		return err;
+	msleep(50);
+	/* Keep the ASI routing set by the driver (zxr_pre_dsp_setup). */
+	err = zxr_8051_write(chip, 0xfa92, VENDOR_CHIPIO_8051_DATA_WRITE, 0x22);
+	err = err ?: zxr_pll(chip, 0x51, 0x98);
+	err = err ?: zxr_chip_verb(chip, 0x725, 0x82);
+	err = err ?: zxr_param(chip, CONTROL_PARAM_ASI, 3);
+	err = err ?: creative_dsp_chipio_write(chip, 0x18902c, 0);
+	if (err)
+		return err;
+	msleep(50);
+	err = creative_dsp_chipio_write(chip, 0x18902c, 3);
+	if (err)
+		return err;
+	msleep(50);
+	for (i = 0; i < ARRAY_SIZE(pll); i++) {
+		err = zxr_pll(chip, pll[i].reg, pll[i].value);
+		if (err)
+			return err;
+	}
+	return 0;
+}
+
 /*
  * Ends with 0x70a=0; zxr_prepare_codec() re-enables CT extensions at
  * zxr_seq.c:613, matching the Windows ctHDb/ctHda split.
@@ -191,3 +351,5 @@
 		 ssid == Z_CODEC_SUBSYS_ZXR ? "ZxR" : "Zx", n);
 	return 0;
 }
+
+#include "zxr/zxr_seq.c"
--- a/cards/z/z_family.c
+++ b/cards/z/z_family.c
@@ -5,6 +5,5 @@
 #include "z/z.c"
 #include "z_cards.c"
 #include "zse/zse.c"
-#include "z_seq.c"
 #include "zxr/zxr_core.c"
 #include "z/z_route.c"
--- a/cards/z/zxr/zxr_core.c
+++ b/cards/z/zxr/zxr_core.c
@@ -583,7 +583,7 @@
 static int zxr_outfx_restore(struct creative_chip *chip, bool speakers);
 static int zxr_headphone_config(struct creative_chip *chip);
 
-#include "zxr_seq.c"
+#include "../z_seq.c"
 #include "zxr_fx.c"
 #include "../z_fx.c"
 
--- a/cards/z/zxr/zxr_seq.c
+++ b/cards/z/zxr/zxr_seq.c
@@ -3,84 +3,6 @@
 // Copyright (c) 2011 Creative Technology Ltd. (original CA0132 code)
 // Included by creative_zxr_core.c for its CORB verb helpers.
 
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
-
-static int zxr_chip_status(struct creative_chip *chip, u32 *status)
-{
-	return zxr_read(chip, ZXR_MAIN_CAD, WIDGET_CHIP_CTRL,
-			VENDOR_CHIPIO_STATUS, 0, status);
-}
-
-static int zxr_param(struct creative_chip *chip, u8 id, u8 val)
-{
-	u32 status;
-	int err, io_err;
-
-	if (id < 32 && val < 8)
-		return zxr_chip_verb(chip, VENDOR_CHIPIO_PARAM_SET,
-				     (val << 5) | id);
-
-	err = read_poll_timeout(zxr_chip_status, io_err, io_err || !status,
-				1000, 100000, false, chip, &status);
-	if (err || io_err)
-		return err ?: io_err;
-	err = zxr_chip_verb(chip, VENDOR_CHIPIO_PARAM_EX_ID_SET, id);
-	if (err)
-		return err;
-	return zxr_chip_verb(chip, VENDOR_CHIPIO_PARAM_EX_VALUE_SET, val);
-}
-
-static int zxr_rate(struct creative_chip *chip, u8 connection, u8 rate)
-{
-	int err = zxr_param(chip, CONTROL_PARAM_CONN_POINT_ID, connection);
-
-	return err ?: zxr_param(chip, CONTROL_PARAM_CONN_POINT_SR, rate);
-}
-
-static int zxr_8051_write(struct creative_chip *chip, u16 addr,
-			  u16 write_verb, u8 value)
-{
-	int err;
-
-	err = zxr_chip_verb(chip, VENDOR_CHIPIO_8051_ADDRESS_LOW, addr & 0xff);
-	if (!err)
-		err = zxr_chip_verb(chip, VENDOR_CHIPIO_8051_ADDRESS_HIGH,
-				    addr >> 8);
-	return err ?: zxr_chip_verb(chip, write_verb, value);
-}
-
-static int zxr_pll(struct creative_chip *chip, u8 reg, u8 val)
-{
-	return zxr_8051_write(chip, reg, VENDOR_CHIPIO_PLL_PMU_WRITE, val);
-}
-
-static int zxr_set_output_pin(struct creative_chip *chip, u8 nid, u16 mode)
-{
-	u32 ctl;
-	int err;
-
-	err = zxr_write(chip, nid, AC_VERB_SET_PIN_WIDGET_CONTROL, mode);
-	err = err ?: zxr_read(chip, ZXR_MAIN_CAD, nid,
-			      AC_VERB_GET_PIN_WIDGET_CONTROL, 0, &ctl);
-	if (err)
-		return err;
-	return (ctl & (AC_PINCTL_OUT_EN | AC_PINCTL_HP_EN)) == mode ? 0 : -EIO;
-}
-
 static int zxr_mute_pins(struct creative_chip *chip)
 {
 	static const u8 pins[] = { ZXR_ACM_HP_PIN, ZXR_REAR_HP_PIN,
@@ -110,45 +32,6 @@
 	zxr_set_output_pin(chip, ZXR_ACM_HP_PIN, 0);
 }
 
-/* ca0132_init_verbs0/1 as used by QUIRK_ZXR, before the firmware. */
-static int zxr_init_verbs(struct creative_chip *chip)
-{
-	static const struct { u16 verb; u8 value; } init[] = {
-		{ 0x70d, 0xf0 }, { 0x70e, 0xfe }, { 0x707, 0x75 },
-		{ 0x707, 0xd3 }, { 0x707, 0x09 }, { 0x707, 0x53 },
-		{ 0x707, 0xd4 }, { 0x707, 0xef }, { 0x707, 0x75 },
-		{ 0x707, 0xd3 }, { 0x707, 0x09 }, { 0x707, 0x02 },
-		{ 0x707, 0x37 }, { 0x707, 0x78 }, { 0x53c, 0xce },
-		{ 0x575, 0xc9 }, { 0x53d, 0xce }, { 0x5b7, 0xc9 },
-		{ 0x70d, 0xe8 }, { 0x70e, 0xfe }, { 0x707, 0x02 },
-		{ 0x707, 0x68 }, { 0x707, 0x62 }, { 0x53a, 0xce },
-		{ 0x546, 0xc9 }, { 0x53b, 0xce }, { 0x5e8, 0xc9 },
-		{ 0x70d, 0x20 }, { 0x70e, 0x19 }, { 0x707, 0x00 },
-		{ 0x539, 0xce }, { 0x546, 0xc9 }, { 0x70d, 0xb7 },
-		{ 0x70e, 0x09 }, { 0x707, 0x10 }, { 0x70d, 0xaf },
-		{ 0x70e, 0x09 }, { 0x707, 0x01 }, { 0x707, 0x05 },
-		{ 0x70d, 0x73 }, { 0x70e, 0x09 }, { 0x707, 0x14 },
-		{ 0x6ff, 0xc4 },
-	};
-	unsigned int i;
-	int err;
-
-	for (i = 0; i < ARRAY_SIZE(init); i++) {
-		err = zxr_chip_verb(chip, init[i].verb, init[i].value);
-		if (err)
-			return err;
-	}
-	return 0;
-}
-
-/*
- * ZxR pin configuration defaults from ctHda.inf [PinConfig.AddReg],
- * PinConfig\11020033 (byte-for-byte identical in the 2014 and 2020
- * packages). Windows applies these through ctHda!0x80dc (HDA verbs
- * 0x71c..0x71f) for every node; Linux used to leave the codec/BIOS
- * defaults, so pins 0x0c/0x0e (which the ZxR marks "no physical
- * connection") kept jack-detect-capable defaults.
- */
 static const struct {
 	u8 nid;
 	u32 cfg;
@@ -200,46 +83,6 @@
 	}
 	return 0;
 }
-
-static int zxr_set_clocks(struct creative_chip *chip)
-{
-	static const struct { u8 reg, value; } pll[] = {
-		{ 0x43, 0x08 }, { 0x40, 0x0c }, { 0x41, 0x0b },
-		{ 0x42, 0x07 }, { 0x45, 0x0d },
-		/* chipio_enable_clocks() just before loading the DSP. */
-		{ 0x00, 0xff }, { 0x05, 0x0b }, { 0x06, 0xff },
-	};
-	unsigned int i;
-	int err;
-
-	err = creative_dsp_chipio_write(chip, 0x189000, 0x1f100);
-	if (err)
-		return err;
-	msleep(50);
-	err = creative_dsp_chipio_write(chip, 0x18900c, 0x1f100);
-	if (err)
-		return err;
-	msleep(50);
-	/* Keep the ASI routing set by the driver (zxr_pre_dsp_setup). */
-	err = zxr_8051_write(chip, 0xfa92, VENDOR_CHIPIO_8051_DATA_WRITE, 0x22);
-	err = err ?: zxr_pll(chip, 0x51, 0x98);
-	err = err ?: zxr_chip_verb(chip, 0x725, 0x82);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_ASI, 3);
-	err = err ?: creative_dsp_chipio_write(chip, 0x18902c, 0);
-	if (err)
-		return err;
-	msleep(50);
-	err = creative_dsp_chipio_write(chip, 0x18902c, 3);
-	if (err)
-		return err;
-	msleep(50);
-	for (i = 0; i < ARRAY_SIZE(pll); i++) {
-		err = zxr_pll(chip, pll[i].reg, pll[i].value);
-		if (err)
-			return err;
-	}
-	return 0;
-}
 
 static int zxr_read_power(struct creative_chip *chip, u8 nid, u32 *state)
 {
```

Apply/check/build:

```sh
git apply --check /tmp/c6a.patch
git apply /tmp/c6a.patch
make -C /lib/modules/$(uname -r)/build M=$PWD modules -j4
```

Results in this workstream: `git apply --check` **clean**; build in
`/tmp/zxr-c6a-patch2` **exit 0, 0 warnings**.

Expected logs/behavior: unchanged. The ZxR gate is §5.1.

Rollback: `git apply -R /tmp/c6a.patch` or revert the commit. C6a moves code
and the include point only; no state/API change, so a revert cannot leave a
half-migrated descriptor.

---

## 5. C6b/C6c plan and gates

### 5.1 C6a gate (must pass before C6b)

```sh
tests/zxr-acceptance.sh
tests/zxr-testsuite.sh
tests/zxr-dbpro-test.sh --both
```

Expected unchanged:

```text
Z: codec-type ZxR, 20 dwords
ZxR: main codec confirmed (SSID 0x11020033)
ZxR: DSP ready (ctefx.bin, 0x40004 = 1)
```

No new warnings; no `ICW`/CORB timeout; `type_verbs=0` still suppresses the
table. A Z/Zx/Z SE probe is still out (C8 identify gate).

### 5.2 C6b — power/capture/SCP/routes

1. Add `z_seq_hw`/`z_seq_ops` and fill the ZxR row; Z/Zx/Z SE rows reuse the
   family values with their own pins from `z_cards.c`.
2. Move 167-203, 244-518, 681-1065, 1166-1276, 1431-1473, 1536-1550 and
   1677-1742 into `z_seq.c`; replace `ZXR_*` pin/stream constants with
   `z_card(chip)->seq_hw->...`.
3. Replace the `creative_is_zxr()` guard at 785 with a capability check
   (`z_has_cap(chip, ...)`) or drop it if the monitor is family-wide.
4. Card hooks: `mute_pins`, `setup_output`, `direct_route`, `set_dsp_ref`,
   `dbpro_prepare`, `line_in_prepare/restore`, `set_pin_configs`.
5. Keep `zxr_set_dsp_playback_ref` (1474-1535), output router
   (1277-1430), Direct (1562-1676), DBpro line-in (1098-1165), PMR1
   (519-591) in the card file.
6. Gate: C6a gate + capture/mic/WUH/optical tests
   (`tests/zxr-v3-wuh.sh`, `tests/zxr-v4-controls.sh`,
   `tests/zxr-dbpro-test.sh --both`, `tests/zxr-v6-miceq.sh`).

### 5.3 C6c — prepare codec and route init

1. Move `zxr_prepare_codec` (598-680) and `zxr_route_init` (1705-1742) to
   `z_seq.c` after C6b hooks exist.
2. Replace `zxr_pmr1`, `zxr_mute_pins`, `zxr_set_pin_configs` with
   `seq_ops` calls; keep the exact order (wake, mute, reset, PMR1, pins,
   mic, BAR2, flags, init verbs, clocks).
3. `route_init` calls the card `setup_output`/`direct_route` hooks; keep the
   current ordering of mute/SCP/mic/start/clock/processed-route.
4. Gate: full ZxR suite + suspend/resume + 10 reloads.

### 5.4 Rollback

Each of C6a/C6b/C6c is one commit; revert the last group. C6b/C6c add
descriptor fields and hooks, so revert C6c before C6b. The module parameters
(`type_verbs`, later `dbpro_init`) remain usable throughout.

---

## 6. Remaining `creative_is_zxr` / ZXR leak

At `1118bff`:

| area | `creative_is_zxr` | `ZXR_` | `chip->zxr` |
|---|---:|---:|---:|
| `cards/z/zxr/zxr_seq.c` | 1 (line 785) | 124 | 10 |
| `cards/z/z_seq.c` (family) | 0 | 0 | 0 |
| `cards/common` | 32 | 11 | 1 |
| root `creative_core.c` | 18 | 6 | 1 |

C6a:
- Moves 0 `ZXR_*` into `z_seq.c`: the only `ZXR_MAIN_CAD` uses in the moved
  prefix become `Z_MAIN_CAD`.
- The moved functions still carry `zxr_*` names and call `zxr_read`/
  `zxr_write`/`zxr_chip_verb`; C7 renames/moves the transport. This is a
  naming leak, not a behavior dependency.
- `z_route.c` uses the family `z_type_verbs_enable`; C6a keeps `z_seq.c`
  before `z_route.c` (both inside `zxr_core.c`/`z_family.c` order), so the
  symbol stays visible.

C6b must remove the one `creative_is_zxr()` at 785 and replace every moved
`ZXR_*` pin/stream constant with `seq_hw`. Card-only code keeps its
`ZXR_*`/`chip->zxr`; DSP ref stays card per this task, so it remains a
deliberate `ZXR_` user until C9 if the split is revisited.

---

## 7. Unknowns

- C6b/C6c are not applied; their hooks and field names are a design, not
  compiled code. C6a is the only built patch.
- 05g's line ranges predate C3/C4/1g; §1 is the current map.
- The task keeps DSP ref card-only, while 05g's old family range included
  it; this plan follows the task.
- The card output router and Direct still call `zxr_gpio_command`; C6b must
  keep those card-only or add a GPIO hook if a Z card shares the same relay
  shape.
- No QEMU or hardware run was performed.
