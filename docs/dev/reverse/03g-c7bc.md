# 03g — C7b/C7c: jack/output/debugfs/monitor/capture into `cards/z/z_core.c`

Apply-checkable C7b/C7c patch. No live source edits, no QEMU/VM. The patch
was applied and built in temporary archives of `1399292`; the patch in §5 is
the exact diff that passed both checks.

Basis: [03f-c7-zcore.md](03f-c7-zcore.md), [05g-next-extraction.md](05g-next-extraction.md)
C7, and the tree at `1399292` (`z: move verbs and volume/master into
cards/z/z_core.c (C7a)`), whose source is identical to `b4d3e31` (only
`docs/dev/reverse/STATUS.md` differs).

Legend: **[E]** observed (build/grep), **[D]** derived, **[?]** unverified
(hardware).

---

## 0. Result

| Item | Result |
|---|---|
| `cards/z/z_core.c` before | 229 lines (C7a: verbs, volume, master switch) |
| `cards/z/z_core.c` after | **1434 lines** |
| `cards/z/zxr/zxr_core.c` before | 2038 lines |
| `cards/z/zxr/zxr_core.c` after | **912 lines** |
| Patch | 2429 lines; `+1208 / -1145` |
| `git apply --check` on clean `1399292` | **rc 0** [E] |
| clean build (`make M=... modules`) | **rc 0**, `snd-hda-codec-creative.ko` 9,152,472 bytes [E] |
| `make W=1` | **rc 0**; only the pre-existing `ae9_core.c:593` format-truncation warning [E] |
| QEMU/hardware | not run by this workstream |

This is the C7b+C7c slice promised by 03f, kept mechanical: it moves whole
contiguous blocks in source order and adds forward declarations instead of
finishing the C5/C6 hook/descriptor refactor. Behavior and control
registration order are unchanged.

---

## 1. Exact move table (all ranges 1-based inclusive, `cards/z/zxr/zxr_core.c` at `1399292`)

### 1.1 C7b — jack, validity, bind/unbind, output state machine

| Lines | Symbols | Notes |
|---|---|---|
| 279-370 | `zxr_jack_sample_locked`, `zxr_jack_present_locked`, `zxr_route_valid`, `zxr_output_valid`, `zxr_capture_xrun`, `zxr_capture_unprepare` (+ comments) | family; jack pin still `ZXR_JACK_PIN` |
| 381-463 | `creative_zxr_unbind_playback`, `creative_zxr_bind_playback` | family; Direct branch via `zxr_direct_pin` and card route helpers |
| 853-1030 | `zxr_apply_output`, `zxr_output_info`, `zxr_output_get`, `zxr_output_put` | output state machine; Direct branch is card-hook driven |
| 1117-1123 | `zxr_output` (`Output Select`) kcontrol | family control; Direct enum still card-capable |
| 1125-1173 | `zxr_jack_get`, `zxr_headphone_jack` (`Headphone Jack`) | family read-only control |

### 1.2 C7c — debugfs, monitor, capture controls

| Lines | Symbols | Notes |
|---|---|---|
| 465-500 | `zxr_playback_stream_format_show` + `DEFINE_SHOW_ATTRIBUTE` | family debugfs |
| 502-625 | `zxr_dbg_read_verb`, `zxr_dbg_cmd_write`, `zxr_dbg_cmd_read`, `zxr_dbg_cmd_fops` | read-only verb/BAR debugfs |
| 627-665 | `zxr_dbg_node`, `zxr_dbg_sd` | codec/stream dump helpers |
| 667-779 | `zxr_dbg_state_show` + `DEFINE_SHOW_ATTRIBUTE` | includes DBpro lines for now (§7) |
| 781-836 | `zxr_dbg_jack_show` + `DEFINE_SHOW_ATTRIBUTE` | jack debugfs moved with jack |
| 838-851 | `zxr_debugfs_init` | all four fops are now in `z_core.c` |
| 1175-1311 | `zxr_monitor_get/put`, `zxr_monitor_control`, `zxr_monitor_level_info/get/put/control` | DSP monitor switch/level |
| 1450-1612 | `zxr_mic_boost_info/get/put`, `zxr_capture_volume_info/get`, `zxr_capture_update`, `zxr_capture_volume_put`, `zxr_capture_switch_get/put` | mic/capture controls |
| 1668-1702 | `zxr_capture_tlv`, `zxr_capture_controls[]` | includes the line-in entry; getter/putter stay card (§2) |

Moved text is inserted at the end of `z_core.c` in the same order, after the
C7a transport/volume/master block. Two `DEFINE_SHOW_ATTRIBUTE` regions and
the `zxr_capture_tlv` line were deliberately included so the moved blocks stay
self-contained.

### 1.3 What stays card-only in `zxr_core.c`

| Retained lines (pre-move) | Group | Why card |
|---|---|---|
| 1-75 | header, `MODULE_INFO`, card macros | ZxR identity/pins |
| 76-79 | `zxr_direct_pin` | Direct Stereo card route |
| 88-218 | `zxr_dbpro_present`, `creative_zxr_dbpro_ready`, `zxr_identify` | DBpro/identity |
| 221-277 | `zxr_gpio_command`, `zxr_set_headphone_gain`, `zxr_acm_headphones_active`, `zxr_apply_headphone_load`, `zxr_headphone_gain_notify` | GPIO / 600 Ω relay |
| 372-379 | forward decls + `#include "../z_seq.c"`, `zxr_fx.c`, `../z_fx.c` | card sequence/FX units |
| 1032-1115 | `zxr_direct_output_names/info/get/put`, `zxr_direct_output` (`Direct Output`) | Direct Stereo control |
| 1313-1344 | `zxr_add_playback_controls` | registers Direct Output + speaker tuning + family controls |
| 1346-1448 | `zxr_headphone_gain_get/put`, `zxr_headphone_gain` (`ACM 600 Ohm Gain`) | 600 Ω relay control |
| 1614-1666 | `zxr_line_in_mute_get/put` | DBpro RCA line-in mute |
| 1704-2038 | `zxr_add_controls`, `creative_zxr_hold_reset`, `zxr_hda_start`, `zxr_bringup`, `zxr_shutdown`, `zxr_ops`, `creative_board_zxr` | card bring-up/ops + 600 Ω/line-in registration |

`zxr_add_playback_controls` and `zxr_add_controls` stay in the card file on
purpose: they mix family controls (moved) with Direct Output, 600 Ω and the
line-in switch (card-only). Their registration order is unchanged, so mixer
IDs cannot move.

---

## 2. Family API, fields, include/call order, prototypes

### 2.1 What the patch uses now

The patch is a textual move, not a new descriptor ABI:

* `z_core.c` includes `<linux/bitfield.h>`, `<linux/debugfs.h>`,
  `<linux/fs.h>`, `<linux/jiffies.h>`, `<linux/string.h>`,
  `<linux/uaccess.h>`, `<sound/hda_verbs.h>`, `"ca0132_regs.h"` and
  `"creative.h"`.
* It keeps the C7a `ZXR_*` aliases and duplicates the card pin/jack macros
  with **identical replacement lists** (`ZXR_FRONT_PIN`, `ZXR_REAR_HP_PIN`,
  `ZXR_ACM_HP_PIN`, `ZXR_CENTER_LFE_PIN`, `ZXR_REAR_SURR_PIN`,
  `ZXR_MIC_PIN`, `ZXR_DIRECT_DAC`, `ZXR_DECODE_LOOP`, `ZXR_ADC`,
  `ZXR_WUH_PIN`, `ZXR_PIN_SENSE_PRESENT`, `ZXR_JACK_*`,
  `ZXR_HEADPHONE_PIN_ON`, `ZXR_CAPTURE_ZERO_DB/MAX`, `ZXR_MIC_BOOST_MAX`).
  Identical redefinition in the same translation unit is legal and GCC does
  not warn.
* `ZXR_DBPRO_CAD`, `ZXR_XCAP_*` and `ZXR_WUH_ADC` still come from
  `cards/z/zxr/zxr.h` (pulled in by `creative.h`); debugfs `state` continues
  to print DBpro lines (§7).
* Family runtime state is `struct z_state` (`chip->z`): output, validity,
  jack cache, capture, monitor, volume. ZxR-only state still uses
  `struct zxr_state` (`chip->zxr`): `direct_hp`, `direct_cleanup`,
  optical/DBpro counters, line-in prepared/enabled, HP gain. The moved file
  has **19 `chip->zxr` references** (9 distinct fields), all in the output,
  debugfs and line-in-adjacent paths. That is a C9 cleanup, not C7.
* `z_core.c` is included **before** `zxr_core.c`; `zxr_core.c` still includes
  `z_seq.c`/`zxr_fx.c`/`z_fx.c` after the card helpers. Therefore the moved
  code forward-declares the helpers it calls that are defined later.

### 2.2 Forward declarations added at the top of `z_core.c`

```c
static u8 zxr_direct_pin(struct creative_chip *chip);
static int zxr_set_output_pin(struct creative_chip *chip, u8 nid, u16 mode);
static int zxr_scp(struct creative_chip *chip, u8 module, u8 request, u32 value);
static int zxr_monitor_apply(struct creative_chip *chip, bool requested);
static void zxr_monitor_sync(struct creative_chip *chip);
static int zxr_mute_pins(struct creative_chip *chip);
static int zxr_stop_playback_route(struct creative_chip *chip);
static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on);
static int zxr_restore_processed_route(struct creative_chip *chip);
static int zxr_setup_output(struct creative_chip *chip, bool speakers);
static int zxr_select_acm_hp(struct creative_chip *chip);
static int zxr_select_rca(struct creative_chip *chip);
static int zxr_enable_acm_hp_pins(struct creative_chip *chip);
static int zxr_enable_rca_pins(struct creative_chip *chip);
static int zxr_direct_clock(struct creative_chip *chip, bool high_rate);
static int zxr_direct_route(struct creative_chip *chip, unsigned int rate);
static int zxr_wake_node(struct creative_chip *chip, u8 nid, bool *stayed_asleep);
static bool zxr_power_is_d0(u32 state);
static int zxr_set_mic_boost(struct creative_chip *chip, u8 boost);
static int zxr_set_capture(struct creative_chip *chip, const u8 volume[2],
			   bool enabled);
static int zxr_outfx_bypass(struct creative_chip *chip);
static int zxr_outfx_send_xbass(struct creative_chip *chip);
static void zxr_outfx_xbass_swap(struct creative_chip *chip,
				 enum zxr_output from, enum zxr_output to);
static int zxr_headphone_config(struct creative_chip *chip);
static int zxr_line_in_mute_get(struct snd_kcontrol *kc,
				struct snd_ctl_elem_value *value);
static int zxr_line_in_mute_put(struct snd_kcontrol *kc,
				struct snd_ctl_elem_value *value);
```

The last two let the moved `zxr_capture_controls[]` keep the card-only
`Rear RCA In Mute Switch` entry without moving `zxr_line_in_mute_*`.

### 2.3 Target descriptor/hook shape (not in this patch)

The 03f proposal still applies. The mechanical patch should be followed by:

```c
struct z_core_hooks {
	int  (*identify)(struct creative_chip *chip);
	int  (*dbpro_ready)(struct creative_chip *chip);
	u8   (*direct_pin)(struct creative_chip *chip);
	int  (*select_output)(struct creative_chip *chip, bool speakers);
	void (*state_append)(struct seq_file *m, struct creative_chip *chip);
	void (*jack_show)(struct seq_file *m, struct creative_chip *chip);
	int  (*line_in_apply)(struct creative_chip *chip, bool enabled);
};
```

and descriptor fields `dac_nids[3]`, `jack_pin`, `mic_pin`, `adc_nid`,
`wuh_pin`, `capture_zero_db`, `capture_max`, `mic_boost_max`,
`volume_max/default`, `line_in_pin/adc`, `dbpro_cad`, `direct_capable`.
Until then, §2.2 is the contract and the duplicated `ZXR_*` names remain.

### 2.4 Include and call order

```c
/* cards/z/z_family.c (unchanged by this patch) */
#include "z/z.c"
#include "z_cards.c"
#include "zse/zse.c"
#include "z_core.c"        /* C7a transport/volume + C7b/C7c moved code */
#include "zxr/zxr_core.c"  /* card hooks; includes z_seq.c, z_fx.c, zxr_fx.c */
#include "z/z_route.c"
```

Inside `z_core.c`:

```text
includes/macros/prototypes
  -> C7a: zxr_read/write/chip_verb/codec_id, DAC/volume, master switch
  -> C7b: jack sample/present, route/output validity, capture xrun,
          bind/unbind, debugfs, output apply/info/get/put, Output Select,
          Headphone Jack
  -> C7c: monitor switch/level, mic boost, capture volume/switch, capture
          control array
```

`z_seq.c`/`z_fx.c` still see the C7a helpers because they are included by
`zxr_core.c` after `z_core.c`. Conversely, `z_core.c` sees their helpers only
through the §2.2 prototypes.

---

## 3. Patch

Extract and apply with:

```sh
awk '/^```diff$/{f=1;next} f&&/^```$/{exit} f' \
    docs/dev/reverse/03g-c7bc.md > /tmp/03g-c7bc.patch
git -C <clean 1399292 tree> apply --check /tmp/03g-c7bc.patch
```

```diff
diff --git a/cards/z/z_core.c b/cards/z/z_core.c
index dc8755a..04d0f4f 100644
--- a/cards/z/z_core.c
+++ b/cards/z/z_core.c
@@ -1,10 +1,17 @@
 // SPDX-License-Identifier: GPL-2.0-or-later
-// Z-family core: verbs, volume and the master switch.
+// Z-family core: verbs, volume/master, jack/validity, bind/unbind, the
+// output state machine, debugfs and the monitor/capture controls.
 //
-// C7a pilot slice from cards/z/zxr/zxr_core.c at 1118bff. Card-only
-// identity/DBpro/600-ohm/Direct/RCA code stays in zxr_core.c.
+// C7a-C7c slices from cards/z/zxr/zxr_core.c at 1399292. Card-only
+// identity/DBpro/600-ohm/Direct/RCA/line-in code stays in zxr_core.c.
 
+#include <linux/bitfield.h>
+#include <linux/debugfs.h>
+#include <linux/fs.h>
+#include <linux/jiffies.h>
 #include <linux/kernel.h>
+#include <linux/string.h>
+#include <linux/uaccess.h>
 #include <sound/hda_verbs.h>
 #include "ca0132_regs.h"
 #include "creative.h"
@@ -17,6 +24,64 @@
 #define ZXR_VOLUME_MAX		0x5a
 #define ZXR_VOLUME_DEFAULT	(ZXR_VOLUME_MAX - 36)
 
+/* Card pin macros duplicated while the family/card split is mechanical. */
+#define ZXR_FRONT_PIN		0x0b
+#define ZXR_REAR_HP_PIN		0x0f
+#define ZXR_ACM_HP_PIN		0x10
+#define ZXR_CENTER_LFE_PIN	0x10
+#define ZXR_REAR_SURR_PIN	0x11
+#define ZXR_MIC_PIN		0x12
+#define ZXR_DIRECT_DAC		0x06
+#define ZXR_DECODE_LOOP		0x0c
+#define ZXR_ADC			0x07
+#define ZXR_WUH_PIN		0x13
+#define ZXR_PIN_SENSE_PRESENT	BIT(31)
+#define ZXR_JACK_PIN		ZXR_ACM_HP_PIN
+#define ZXR_JACK_SAMPLES	3
+#define ZXR_JACK_SAMPLE_US	10000
+#define ZXR_JACK_SAMPLE_US_MAX	12000
+#define ZXR_JACK_CACHE_MS	250
+#define ZXR_HEADPHONE_PIN_ON	(AC_PINCTL_OUT_EN | AC_PINCTL_HP_EN)
+#define ZXR_CAPTURE_ZERO_DB	0x5a
+#define ZXR_CAPTURE_MAX		0x63
+#define ZXR_MIC_BOOST_MAX	3
+
+/*
+ * Forward declarations for helpers that still live in the card file or in
+ * the sequence/FX units included later by zxr_core.c. C7b/C7c keeps the
+ * move mechanical; a later hooks-table split removes these.
+ */
+static u8 zxr_direct_pin(struct creative_chip *chip);
+static int zxr_set_output_pin(struct creative_chip *chip, u8 nid, u16 mode);
+static int zxr_scp(struct creative_chip *chip, u8 module, u8 request, u32 value);
+static int zxr_monitor_apply(struct creative_chip *chip, bool requested);
+static void zxr_monitor_sync(struct creative_chip *chip);
+static int zxr_mute_pins(struct creative_chip *chip);
+static int zxr_stop_playback_route(struct creative_chip *chip);
+static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on);
+static int zxr_restore_processed_route(struct creative_chip *chip);
+static int zxr_setup_output(struct creative_chip *chip, bool speakers);
+static int zxr_select_acm_hp(struct creative_chip *chip);
+static int zxr_select_rca(struct creative_chip *chip);
+static int zxr_enable_acm_hp_pins(struct creative_chip *chip);
+static int zxr_enable_rca_pins(struct creative_chip *chip);
+static int zxr_direct_clock(struct creative_chip *chip, bool high_rate);
+static int zxr_direct_route(struct creative_chip *chip, unsigned int rate);
+static int zxr_wake_node(struct creative_chip *chip, u8 nid, bool *stayed_asleep);
+static bool zxr_power_is_d0(u32 state);
+static int zxr_set_mic_boost(struct creative_chip *chip, u8 boost);
+static int zxr_set_capture(struct creative_chip *chip, const u8 volume[2],
+			   bool enabled);
+static int zxr_outfx_bypass(struct creative_chip *chip);
+static int zxr_outfx_send_xbass(struct creative_chip *chip);
+static void zxr_outfx_xbass_swap(struct creative_chip *chip,
+				 enum zxr_output from, enum zxr_output to);
+static int zxr_headphone_config(struct creative_chip *chip);
+static int zxr_line_in_mute_get(struct snd_kcontrol *kc,
+				struct snd_ctl_elem_value *value);
+static int zxr_line_in_mute_put(struct snd_kcontrol *kc,
+				struct snd_ctl_elem_value *value);
+
 static int zxr_read(struct creative_chip *chip, u8 cad, u8 nid, u16 verb,
 		    u16 value, u32 *response)
 {
@@ -227,3 +292,1143 @@ static const struct snd_kcontrol_new zxr_master_switch = {
 	.get = zxr_master_switch_get,
 	.put = zxr_master_switch_put,
 };
+
+/*
+ * Read one pin's presence with a small majority-vote debounce. HDA pin
+ * sense is GET_PIN_SENSE (0xf09); bit 31 is presence detect, the low bits
+ * are the measured impedance. Callers hold zxr_mutex and have already
+ * checked that the codec is responsive.
+ */
+static int zxr_jack_sample_locked(struct creative_chip *chip, u8 nid,
+				  u32 *sense_out, bool *present)
+{
+	unsigned int i, present_samples = 0;
+	u32 sense = 0;
+	int err;
+
+	for (i = 0; i < ZXR_JACK_SAMPLES; i++) {
+		err = zxr_read(chip, ZXR_MAIN_CAD, nid,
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
+static int zxr_jack_present_locked(struct creative_chip *chip, bool *present)
+{
+	int err;
+
+	if (chip->z.jack_valid &&
+	    time_before(jiffies, chip->z.jack_sampled +
+				 msecs_to_jiffies(ZXR_JACK_CACHE_MS))) {
+		*present = chip->z.jack_present;
+		return 0;
+	}
+	err = zxr_jack_sample_locked(chip, ZXR_JACK_PIN, NULL, present);
+	if (err)
+		return err;
+	chip->z.jack_present = *present;
+	chip->z.jack_valid = true;
+	chip->z.jack_sampled = jiffies;
+	return 0;
+}
+
+/* The PCM trigger runs in atomic context. Never hold this lock across HDA I/O. */
+static void zxr_route_valid(struct creative_chip *chip, bool valid)
+{
+	unsigned long flags;
+
+	spin_lock_irqsave(&chip->z.start_lock, flags);
+	chip->z.infx_valid = valid;
+	spin_unlock_irqrestore(&chip->z.start_lock, flags);
+}
+
+static void zxr_output_valid(struct creative_chip *chip, bool valid)
+{
+	unsigned long flags;
+
+	lockdep_assert_held(&chip->z.mutex);
+	spin_lock_irqsave(&chip->z.start_lock, flags);
+	chip->z.output_valid = valid;
+	spin_unlock_irqrestore(&chip->z.start_lock, flags);
+}
+
+/* Capture close and hw_free serialize with mixer updates on zxr_mutex. */
+static void zxr_capture_xrun(struct creative_chip *chip)
+{
+	struct snd_pcm_substream *substream = READ_ONCE(chip->capture_substream);
+
+	lockdep_assert_held(&chip->z.mutex);
+	if (substream)
+		snd_pcm_stop_xrun(substream);
+}
+
+static void zxr_capture_unprepare(struct creative_chip *chip)
+{
+	unsigned long flags;
+	bool prepared;
+
+	spin_lock_irqsave(&chip->z.start_lock, flags);
+	prepared = chip->cap_format != 0;
+	WRITE_ONCE(chip->cap_format, 0);
+	spin_unlock_irqrestore(&chip->z.start_lock, flags);
+	if (prepared)
+		zxr_capture_xrun(chip);
+}
+
+int creative_zxr_unbind_playback(struct creative_chip *chip)
+{
+	int detach = 0, mute = 0, stop = 0;
+
+	lockdep_assert_held(&chip->z.mutex);
+	if (chip->zxr.direct_cleanup)
+		mute = zxr_set_output_pin(chip, zxr_direct_pin(chip), 0);
+	if (chip->z.playback_nid) {
+		detach = zxr_write(chip, chip->z.playback_nid,
+				   AC_VERB_SET_CHANNEL_STREAMID, 0);
+		if (!detach)
+			chip->z.playback_nid = 0;
+	}
+	if (chip->zxr.direct_cleanup) {
+		stop = zxr_stop_playback_route(chip);
+		chip->zxr.direct_cleanup = mute || stop;
+	}
+	if (mute || detach || stop)
+		dev_warn_ratelimited(chip->dev,
+				     "ZxR: unbind failed mute %d detach %d stop %d\n",
+				     mute, detach, stop);
+	return mute ?: detach ?: stop;
+}
+
+int creative_zxr_bind_playback(struct creative_chip *chip, u16 format,
+			       u8 tag, unsigned int rate)
+{
+	bool direct = chip->z.output == ZXR_DIRECT;
+	u8 nid = direct ? ZXR_DIRECT_DAC : ZXR_DAC;
+	u32 binding;
+	int err;
+
+	lockdep_assert_held(&chip->z.mutex);
+	/* Keep RCA off until the Direct clock, tag and routes are ready. */
+	if (chip->z.playback_nid && chip->z.playback_nid != nid) {
+		err = creative_zxr_unbind_playback(chip);
+		if (err)
+			return err;
+	}
+	if (direct)
+		chip->zxr.direct_cleanup = true;
+	err = direct ? zxr_set_output_pin(chip, zxr_direct_pin(chip), 0) : 0;
+	if (direct)
+		err = err ?: zxr_wake_node(chip, nid, NULL);
+	/* The converter's SDnFMT carries the host channel count. Leave DSP
+	 * stream 0x14 at two channels: on the ZxR it is the DAC0 front L/R
+	 * stream (upstream sbz_connect_streams() always programs 2). The
+	 * firmware feeds the host's 6 channels to the DSP through stream
+	 * 0x05, and the processed DSP output (stream 0x0c) is already six.
+	 */
+	err = err ?: zxr_write(chip, nid, AC_VERB_SET_STREAM_FORMAT, format);
+	if (direct) {
+		err = err ?: zxr_write(chip, nid, AC_VERB_SET_DIGI_CONVERT_1, 0x15);
+		err = err ?: zxr_write(chip, nid, AC_VERB_SET_DIGI_CONVERT_2, 0x12);
+		err = err ?: zxr_write(chip, nid, AC_VERB_SET_DIGI_CONVERT_3, 0x80);
+		/* Windows clears the CA0132 decode-loop flag for this PCM. */
+		err = err ?: zxr_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET, ZXR_DECODE_LOOP);
+		err = err ?: zxr_stop_playback_route(chip);
+		err = err ?: zxr_direct_clock(chip, rate == 192000);
+	}
+	if (!err) {
+		/* A timeout can leave the tag programmed. Keep the NID for cleanup. */
+		chip->z.playback_nid = nid;
+		err = zxr_write(chip, nid, AC_VERB_SET_CHANNEL_STREAMID, tag << 4);
+	}
+	if (direct) {
+		err = err ?: zxr_read(chip, ZXR_MAIN_CAD, nid, AC_VERB_GET_CONV, 0, &binding);
+		if (!err && binding != (u32)tag << 4)
+			err = -EIO;
+		err = err ?: zxr_direct_route(chip, rate);
+		err = err ?: (chip->zxr.direct_hp ?
+			      zxr_enable_acm_hp_pins(chip) :
+			      zxr_enable_rca_pins(chip));
+		if (err) {
+			int detach = creative_zxr_unbind_playback(chip);
+
+			dev_warn_ratelimited(chip->dev,
+					     "ZxR: Direct prepare failed (%d), cleanup %d\n",
+					     err, detach);
+		}
+	}
+	return err;
+}
+
+static int zxr_playback_stream_format_show(struct seq_file *m, void *unused)
+{
+	struct creative_chip *chip = m->private;
+	u32 response;
+	u16 format;
+	u8 nid;
+	int err;
+
+	/* Keep the format and converter binding stable across the codec read. */
+	mutex_lock(&chip->z.mutex);
+	err = zxr_mixer_ready(chip);
+	if (err)
+		goto unlock;
+	if (!chip->corb_buf || pci_dev_is_disconnected(chip->pci)) {
+		err = -ENODEV;
+		goto unlock;
+	}
+	format = READ_ONCE(chip->pb_format);
+	nid = chip->z.playback_nid;
+	if (!format || !nid) {
+		err = -ENODATA;
+		goto unlock;
+	}
+	err = zxr_read(chip, ZXR_MAIN_CAD, nid, AC_VERB_GET_STREAM_FORMAT, 0,
+		       &response);
+	if (err)
+		goto unlock;
+
+	seq_printf(m, "codec=0x%02x\nnid=0x%02x\n", ZXR_MAIN_CAD, nid);
+	seq_printf(m, "prepared_format=0x%04x\nconverter_format=0x%04x\n",
+		   format, response);
+unlock:
+	mutex_unlock(&chip->z.mutex);
+	return err;
+}
+DEFINE_SHOW_ATTRIBUTE(zxr_playback_stream_format);
+
+/*
+ * debugfs "cmd": send a read-only HDA verb and keep the response for the
+ * next read of the file. Unlike the AE-9's cmd there are no register or
+ * verb writes here: only GET verbs/parameters and BAR reads are accepted,
+ * so a mistyped command cannot disturb audio. CAD is limited to the ZxR's
+ * two codecs, NID to 0..0xff, and the verb must be a 4-bit GET
+ * (stream format / amp gain) or a 12-bit GET/parameter.
+ *
+ *   echo 'verb 112f0900' > cmd     one raw verb (hex, CAD/NID included)
+ *   echo 'r 1 0x12 0xf09 0' > cmd  CAD NID verb [payload]
+ *   echo 'params 2 0x08 0x0a' > cmd  AC_VERB_PARAMETERS shorthand
+ *   echo 'r0 0x40' > cmd / 'r2 0x8fc' > cmd  one BAR0/BAR2 register read
+ *   cat cmd
+ */
+static bool zxr_dbg_read_verb(u32 v)
+{
+	u16 verb = (v >> 8) & 0xfff;
+
+	/* 4-bit GET_STREAM_FORMAT (0) and GET_AMP_GAIN_MUTE (1) */
+	if (verb == 0x000 || verb == 0x001)
+		return true;
+	/* 0xa00..0xdff: GET stream format, amp, proc coefficient/index */
+	if (verb >= 0xa00 && verb <= 0xdff)
+		return true;
+	/* 0xf00..0xfff: parameters and all GET_* verbs */
+	return verb >= 0xf00;
+}
+
+static ssize_t zxr_dbg_cmd_write(struct file *f, const char __user *ubuf,
+				 size_t len, loff_t *ppos)
+{
+	struct creative_chip *chip = file_inode(f)->i_private;
+	char buf[128];
+	u32 v = 0, resp = 0;
+	unsigned int cad, nid, vid, payload = 0;
+	int n, ret;
+
+	if (!chip)
+		return -ENODEV;
+	if (!len || len >= sizeof(buf))
+		return -EINVAL;
+	if (copy_from_user(buf, ubuf, len))
+		return -EFAULT;
+	buf[len] = '\0';
+
+	if (!strncmp(buf, "verb ", 5)) {
+		if (kstrtou32(strim(buf + 5), 16, &v))
+			return -EINVAL;
+		cad = (v >> 28) & 0xf;
+		nid = (v >> 20) & 0xff;
+		if ((cad != ZXR_MAIN_CAD && cad != ZXR_DBPRO_CAD) ||
+		    !zxr_dbg_read_verb(v))
+			return -EINVAL;
+	} else if (!strncmp(buf, "r ", 2)) {
+		n = sscanf(buf + 2, "%x %x %x %x", &cad, &nid, &vid, &payload);
+		if (n < 3 || cad < ZXR_MAIN_CAD || cad > ZXR_DBPRO_CAD ||
+		    nid > 0xff || vid > 0xfff ||
+		    (vid <= 0xf ? payload > 0xffff : payload > 0xff))
+			return -EINVAL;
+		v = creative_verb(cad, nid, vid, payload);
+		if (!zxr_dbg_read_verb(v))
+			return -EINVAL;
+	} else if (!strncmp(buf, "params ", 7)) {
+		n = sscanf(buf + 7, "%x %x %x", &cad, &nid, &payload);
+		if (n != 3 || cad < ZXR_MAIN_CAD || cad > ZXR_DBPRO_CAD ||
+		    nid > 0xff || payload > 0xff)
+			return -EINVAL;
+		v = creative_verb(cad, nid, AC_VERB_PARAMETERS, payload);
+	} else if (!strncmp(buf, "r0 ", 3) || !strncmp(buf, "r2 ", 3)) {
+		bool bar2 = buf[1] == '2';
+		unsigned int off;
+
+		if (sscanf(buf + 3, "%x", &off) != 1 || off >= 0x4000)
+			return -EINVAL;
+		mutex_lock(&chip->z.mutex);
+		if (READ_ONCE(chip->suspended) || READ_ONCE(chip->unloading) ||
+		    pci_dev_is_disconnected(chip->pci) || creative_dead(chip)) {
+			mutex_unlock(&chip->z.mutex);
+			return -ENODEV;
+		}
+		if (bar2 && !chip->ext_regs) {
+			mutex_unlock(&chip->z.mutex);
+			return -ENODEV;
+		}
+		resp = bar2 ? creative_ext_readl(chip, off) :
+			      creative_hda_readl(chip, off);
+		scnprintf(chip->dbg_result, sizeof(chip->dbg_result),
+			  "r%c 0x%x = 0x%x\n", bar2 ? '2' : '0', off, resp);
+		mutex_unlock(&chip->z.mutex);
+		return len;
+	} else {
+		return -EINVAL;
+	}
+
+	mutex_lock(&chip->z.mutex);
+	if (!chip->corb_buf || READ_ONCE(chip->suspended) ||
+	    READ_ONCE(chip->unloading) || pci_dev_is_disconnected(chip->pci) ||
+	    creative_dead(chip)) {
+		mutex_unlock(&chip->z.mutex);
+		return -ENODEV;
+	}
+	ret = creative_corb_send_verb_sync(chip, v, &resp);
+	scnprintf(chip->dbg_result, sizeof(chip->dbg_result),
+		  "verb 0x%08x -> ret=%d response=0x%08x\n", v, ret, resp);
+	mutex_unlock(&chip->z.mutex);
+	return len;
+}
+
+static ssize_t zxr_dbg_cmd_read(struct file *f, char __user *ubuf,
+				size_t len, loff_t *ppos)
+{
+	struct creative_chip *chip = file_inode(f)->i_private;
+
+	if (!chip)
+		return -ENODEV;
+	return simple_read_from_buffer(ubuf, len, ppos,
+				       chip->dbg_result, strlen(chip->dbg_result));
+}
+
+static const struct file_operations zxr_dbg_cmd_fops = {
+	.owner = THIS_MODULE,
+	.write = zxr_dbg_cmd_write,
+	.read  = zxr_dbg_cmd_read,
+};
+
+/* One pin or converter as the codec reports it; false when it does not
+ * answer (a sleeping/absent DBpro: skip that codec's remaining nodes). */
+static bool zxr_dbg_node(struct seq_file *m, struct creative_chip *chip,
+			 unsigned int cad, u8 nid, const char *label)
+{
+	u32 power = 0, ctl = 0, fmt = 0, conv = 0, sense = 0;
+	int ep, ec, ef, ev, es;
+
+	ep = zxr_read(chip, cad, nid, AC_VERB_GET_POWER_STATE, 0, &power);
+	if (ep) {
+		seq_printf(m, "  cad%u nid 0x%02x %-14s no response (%d)\n",
+			   cad, nid, label, ep);
+		return false;
+	}
+	ec = zxr_read(chip, cad, nid, AC_VERB_GET_PIN_WIDGET_CONTROL, 0, &ctl);
+	ef = zxr_read(chip, cad, nid, AC_VERB_GET_STREAM_FORMAT, 0, &fmt);
+	ev = zxr_read(chip, cad, nid, AC_VERB_GET_CONV, 0, &conv);
+	es = zxr_read(chip, cad, nid, AC_VERB_GET_PIN_SENSE, 0, &sense);
+	seq_printf(m, "  cad%u nid 0x%02x %-14s pwr 0x%02x%s ctl 0x%08x%s fmt 0x%04x%s conv 0x%08x%s sense 0x%08x%s\n",
+		   cad, nid, label, power & 0xf, zxr_power_is_d0(power) ? " D0" : "",
+		   ctl, ec ? "?" : "", fmt, ef ? "?" : "", conv, ev ? "?" : "",
+		   sense, es ? "?" : "");
+	return true;
+}
+
+static void zxr_dbg_sd(struct seq_file *m, struct creative_chip *chip,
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
+static int zxr_dbg_state_show(struct seq_file *m, void *unused)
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
+		{ ZXR_WUH_ADC, "WUH ADC 0x0a" },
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
+	seq_printf(m, "driver %s, ZxR\n", CREATIVE_DRV_VERSION);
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
+		   chip->z.output == ZXR_DIRECT ? "Direct Stereo" :
+		   chip->z.output == ZXR_SPEAKERS ? "Speakers" : "Headphones",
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
+	zxr_dbg_sd(m, chip, chip->playback_stream_base, "playback");
+	zxr_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE, "mic capture");
+	zxr_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE + 0x20 * CREATIVE_WUH_STREAM_IDX,
+		   "What U Hear");
+	zxr_dbg_sd(m, chip, CREATIVE_OPT_STREAM_BASE, "optical out");
+	if (CREATIVE_CAP_STREAM_BASE + 0x20 < chip->playback_stream_base)
+		zxr_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE + 0x20,
+			   "optical in");
+	if (CREATIVE_CAP_STREAM_BASE + 0x60 < chip->playback_stream_base)
+		zxr_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE + 0x60, "line in");
+
+	if (READ_ONCE(chip->suspended) || chip->card_gone || chip->card_hung ||
+	    !chip->corb_buf) {
+		seq_puts(m, "codec state: not readable now (suspended, gone or not up)\n");
+		goto out;
+	}
+
+	seq_puts(m, "codec 1:\n");
+	for (i = 0; i < ARRAY_SIZE(main_pins); i++)
+		if (!zxr_dbg_node(m, chip, ZXR_MAIN_CAD, main_pins[i].nid,
+				  main_pins[i].name))
+			goto out;
+	for (i = 0; i < ARRAY_SIZE(main_adcs); i++)
+		if (!zxr_dbg_node(m, chip, ZXR_MAIN_CAD, main_adcs[i].nid,
+				  main_adcs[i].name))
+			goto out;
+
+	seq_puts(m, "codec 2 (DBpro):\n");
+	dbpro_ok = READ_ONCE(chip->codec_mask) & BIT(ZXR_DBPRO_CAD);
+	if (dbpro_ok)
+		for (i = 0; i < ARRAY_SIZE(dbpro_pins) && dbpro_ok; i++)
+			dbpro_ok = zxr_dbg_node(m, chip, ZXR_DBPRO_CAD,
+						dbpro_pins[i].nid,
+						dbpro_pins[i].name);
+	for (i = 0; i < ARRAY_SIZE(dbpro_adcs) && dbpro_ok; i++)
+		dbpro_ok = zxr_dbg_node(m, chip, ZXR_DBPRO_CAD,
+					dbpro_adcs[i].nid,
+					dbpro_adcs[i].name);
+	if (!dbpro_ok)
+		seq_puts(m, "  absent, asleep or not identified\n");
+out:
+	mutex_unlock(&chip->z.mutex);
+	return 0;
+}
+DEFINE_SHOW_ATTRIBUTE(zxr_dbg_state);
+
+/*
+ * debugfs "jack": debounced pin-sense presence for the two HP-configured
+ * pins. Read-only, like "state"; it updates the same cache the ALSA control
+ * uses but never touches routing, relays or DAC2PORT.
+ */
+static int zxr_dbg_jack_show(struct seq_file *m, void *unused)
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
+		err = zxr_jack_sample_locked(chip, pins[i].nid, &sense,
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
+DEFINE_SHOW_ATTRIBUTE(zxr_dbg_jack);
+
+static void zxr_debugfs_init(struct creative_chip *chip)
+{
+	chip->dbg_dir = debugfs_create_dir(pci_name(chip->pci), NULL);
+	if (IS_ERR(chip->dbg_dir))
+		return;
+	debugfs_create_file("playback_stream_format", 0400, chip->dbg_dir, chip,
+			    &zxr_playback_stream_format_fops);
+	debugfs_create_file("cmd", 0600, chip->dbg_dir, chip,
+			    &zxr_dbg_cmd_fops);
+	debugfs_create_file("state", 0400, chip->dbg_dir, chip,
+			    &zxr_dbg_state_fops);
+	debugfs_create_file("jack", 0400, chip->dbg_dir, chip,
+			    &zxr_dbg_jack_fops);
+}
+
+static int zxr_apply_output(struct creative_chip *chip, enum zxr_output output)
+{
+	int err;
+
+	err = zxr_mute_pins(chip);
+	err = err ?: zxr_scp(chip, 0x96, 0x3a, 0x3f800000);
+	if (output == ZXR_DIRECT) {
+		err = err ?: zxr_outfx_bypass(chip);
+		if (!err) {
+			/* A timed-out stop may already have removed the route. */
+			chip->z.processed_route_ready = false;
+			err = zxr_stop_playback_route(chip);
+		}
+		err = err ?: zxr_set_dsp_playback_ref(chip, false);
+		/*
+		 * Entering Direct from the same output leaves the relay, DAC2PORT
+		 * and headphone gain exactly as the processed path set them. Do
+		 * not re-drive that GPIO (or reset 600 Ohm); only a Direct entry
+		 * from the other output needs the relay switch.
+		 */
+		if ((chip->zxr.direct_hp && chip->z.output == ZXR_HEADPHONES) ||
+		    (!chip->zxr.direct_hp && chip->z.output == ZXR_SPEAKERS))
+			return err;
+		/* Unmute during prepare, once the new converter is ready. */
+		return err ?: (chip->zxr.direct_hp ?
+			       zxr_select_acm_hp(chip) : zxr_select_rca(chip));
+	}
+	if (!chip->z.processed_route_ready)
+		err = err ?: zxr_restore_processed_route(chip);
+	/* Headphones: 0 plain, 1.0 when SBX drives the virtualizer. */
+	if (output == ZXR_HEADPHONES)
+		err = err ?: zxr_headphone_config(chip);
+	err = err ?: zxr_outfx_send_xbass(chip);
+	return err ?: zxr_setup_output(chip, output == ZXR_SPEAKERS);
+}
+
+static int zxr_output_info(struct snd_kcontrol *kc,
+			   struct snd_ctl_elem_info *info)
+{
+	static const char * const names[] = {
+		[ZXR_HEADPHONES] = "Headphones",
+		[ZXR_SPEAKERS] = "Speakers",
+		[ZXR_DIRECT] = "Direct Stereo",
+	};
+
+	return snd_ctl_enum_info(info, 1, ARRAY_SIZE(names), names);
+}
+
+static int zxr_output_get(struct snd_kcontrol *kc,
+			  struct snd_ctl_elem_value *value)
+{
+	struct creative_chip *chip = snd_kcontrol_chip(kc);
+
+	mutex_lock(&chip->z.mutex);
+	value->value.enumerated.item[0] = chip->z.output;
+	mutex_unlock(&chip->z.mutex);
+	return 0;
+}
+
+static int zxr_output_put(struct snd_kcontrol *kc,
+			  struct snd_ctl_elem_value *value)
+{
+	struct creative_chip *chip = snd_kcontrol_chip(kc);
+	unsigned int output = value->value.enumerated.item[0];
+	struct snd_pcm_runtime *runtime;
+	enum zxr_output previous;
+	bool previous_direct_hp;
+	bool change_dac;
+	bool renegotiate;
+	int err, recovery, retries = 0;
+
+	if (output > ZXR_DIRECT)
+		return -EINVAL;
+retry:
+	mutex_lock(&chip->z.mutex);
+	previous = chip->z.output;
+	previous_direct_hp = chip->zxr.direct_hp;
+	change_dac = (previous == ZXR_DIRECT) != (output == ZXR_DIRECT);
+	err = zxr_mixer_ready(chip);
+	if (err || (chip->z.output_valid && output == previous))
+		goto out;
+
+	runtime = chip->playback_substream ? chip->playback_substream->runtime : NULL;
+	/* ALSA publishes PREPARED after our prepare callback returns. Never
+	 * wait for its transaction lock while holding the driver's mutex.
+	 */
+	if (change_dac && runtime && !mutex_trylock(&runtime->buffer_mutex)) {
+		mutex_unlock(&chip->z.mutex);
+		if (++retries == 20)
+			return -EBUSY;
+		usleep_range(1000, 2000);
+		goto retry;
+	}
+	/*
+	 * Leaving Direct changes the DAC (0x06 -> 0x02) and the DSP route, so
+	 * a held stream has to be stopped either way. Above 96 kHz it is also
+	 * a format change: the processed path runs at 96 kHz. Match Windows,
+	 * which restarts the audio engine when the output format changes:
+	 * creative_zxr_stop_playback() xruns the stream and
+	 * creative_zxr_unbind_playback() tears the Direct route down before
+	 * zxr_restore_processed_route() switches the 192->96 kHz clock, so the
+	 * teardown cannot race the clock change. The app then reopens at
+	 * 96 kHz on the newly selected output. A stream that hw_free left at
+	 * OPEN keeps a stale rate; there is nothing to stop, let it through.
+	 * hw_params cannot change runtime->rate while buffer_mutex is held.
+	 */
+	renegotiate = previous == ZXR_DIRECT && output != ZXR_DIRECT && runtime &&
+		      runtime->state != SNDRV_PCM_STATE_OPEN &&
+		      runtime->rate > 96000;
+	if (renegotiate) {
+		/* The app may try to recover the stopped stream; refuse its
+		 * 192 kHz re-prepare once so it closes/reopens at 96 kHz. */
+		chip->z.reneg_runtime = runtime;
+		dev_info_ratelimited(chip->dev,
+				     "ZxR: leaving Direct with a %u Hz stream on PCM %u; stopping it for the %s, reopen at 96 kHz\n",
+				     runtime->rate,
+				     chip->playback_substream->pcm->device,
+				     output == ZXR_HEADPHONES ? "headphones" :
+				     output == ZXR_SPEAKERS ? "speakers" : "new output");
+	}
+	if (change_dac || !chip->z.output_valid) {
+		zxr_output_valid(chip, false);
+		err = creative_zxr_stop_playback(chip, change_dac);
+		if (change_dac && runtime)
+			mutex_unlock(&runtime->buffer_mutex);
+		if (!err && change_dac)
+			err = creative_zxr_unbind_playback(chip);
+		if (err) {
+			zxr_mute_pins(chip);
+			goto out;
+		}
+	}
+	/* Direct follows the Headphones/Speakers choice made before it. Keep
+	 * the old pin selection until creative_zxr_unbind_playback() above has
+	 * muted the pin that actually carried the previous Direct stream.
+	 */
+	if (output != ZXR_DIRECT)
+		chip->zxr.direct_hp = output == ZXR_HEADPHONES;
+	else if (previous != ZXR_DIRECT)
+		chip->zxr.direct_hp = previous == ZXR_HEADPHONES;
+	/* Both processed outputs use the same DAC and DMA stream. */
+	zxr_outfx_xbass_swap(chip, previous, output);
+	err = zxr_apply_output(chip, output);
+	if (err) {
+		dev_warn_ratelimited(chip->dev,
+				     "ZxR: output switch to %s failed (%d); trying %s\n",
+				     output == ZXR_HEADPHONES ? "Headphones" :
+				     output == ZXR_SPEAKERS ? "Speakers" : "Direct",
+				     err,
+				     previous == ZXR_HEADPHONES ? "Headphones" :
+				     previous == ZXR_SPEAKERS ? "Speakers" : "Direct");
+		chip->zxr.direct_hp = previous_direct_hp;
+		recovery = zxr_apply_output(chip, previous);
+		if (recovery) {
+			int stop_err, mute_err;
+
+			zxr_output_valid(chip, false);
+			zxr_monitor_apply(chip, false);
+			stop_err = creative_zxr_stop_playback(chip, false);
+			mute_err = zxr_mute_pins(chip);
+			dev_warn_ratelimited(chip->dev,
+					     "ZxR: output recovery failed (%d), DMA stop %d, output mute %d\n",
+					     recovery, stop_err, mute_err);
+		} else {
+			zxr_output_valid(chip, true);
+		}
+		goto out;
+	}
+	chip->z.output = output;
+	/* A Direct Stereo selection mutes the monitor loopbacks; returning to
+	 * a DSP output enables them again if the switch is still on. */
+	zxr_monitor_sync(chip);
+	zxr_output_valid(chip, true);
+	err = 1;
+out:
+	mutex_unlock(&chip->z.mutex);
+	return err;
+}
+
+static const struct snd_kcontrol_new zxr_output = {
+	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
+	.name = "Output Select",
+	.info = zxr_output_info,
+	.get = zxr_output_get,
+	.put = zxr_output_put,
+};
+
+/*
+ * Read-only headphone-jack presence. This is the Windows default behaviour:
+ * report the pin-sense state without changing Output Select, DAC2PORT or any
+ * relay. Windows' auto-mute is an opt-in control-panel policy
+ * (HeadphoneMuteSpeaker), not something the INF enables.
+ */
+static int zxr_jack_get(struct snd_kcontrol *kc,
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
+	err = zxr_mixer_ready(chip);
+	if (!err) {
+		err = zxr_jack_present_locked(chip, &present);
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
+	.get = zxr_jack_get,
+};
+
+/*
+ * The AE-9's hardware mic monitor, same control name and semantics: the DSP
+ * mixes the captured mic into what the selected output plays, with no host
+ * round trip. On the ZxR the path is the two internal loopback words above.
+ * The switch is independent of a capture client and stays selected across
+ * capture close and suspend; the DSP route itself is turned off in Direct
+ * Stereo (which bypasses the DSP) and at shutdown.
+ */
+static int zxr_monitor_get(struct snd_kcontrol *kc,
+			   struct snd_ctl_elem_value *value)
+{
+	struct creative_chip *chip = snd_kcontrol_chip(kc);
+
+	mutex_lock(&chip->z.mutex);
+	value->value.integer.value[0] = chip->z.monitor;
+	mutex_unlock(&chip->z.mutex);
+	return 0;
+}
+
+static int zxr_monitor_put(struct snd_kcontrol *kc,
+			   struct snd_ctl_elem_value *value)
+{
+	struct creative_chip *chip = snd_kcontrol_chip(kc);
+	bool on = !!value->value.integer.value[0];
+	int err;
+
+	mutex_lock(&chip->z.mutex);
+	err = zxr_mixer_ready(chip);
+	if (err)
+		goto out;
+	if (on == chip->z.monitor) {
+		err = 0;
+		goto out;
+	}
+	if (on && chip->z.mic_needs_setup) {
+		/* The monitor needs the mic path even with no recording open;
+		 * try the same wake-up a capture prepare would. */
+		err = creative_zxr_recover_capture(chip);
+		if (err)
+			goto out;
+	}
+	err = zxr_monitor_apply(chip, on);
+	if (!err) {
+		chip->z.monitor = on;
+		err = 1;
+		dev_info(chip->dev, "ZxR: Mic Monitor %s%s\n", on ? "on" : "off",
+			 on && chip->z.output == ZXR_DIRECT ?
+			 " (stored; Direct Stereo has no DSP monitor)" : "");
+	}
+out:
+	mutex_unlock(&chip->z.mutex);
+	return err;
+}
+
+static const struct snd_kcontrol_new zxr_monitor_control = {
+	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
+	.name = "Mic Monitor Playback Switch",
+	.info = snd_ctl_boolean_mono_info,
+	.get = zxr_monitor_get,
+	.put = zxr_monitor_put,
+};
+
+/*
+ * Windows' "Mic Monitoring Volume" next to the switch. The DSP loopback
+ * words only have the proven 0 = full mix and 1.0 = off endpoints, so this
+ * is a driver-side linear scale of the loopback value (see
+ * zxr_monitor_value()): 100 is the full mix and keeps the current hardware
+ * write exactly, 0 is the same value as the switch off. The Windows slider
+ * itself is an endpoint monitor volume, not a DSP parameter, so a level
+ * change here is only sent while the ALSA switch is on.
+ */
+static int zxr_monitor_level_info(struct snd_kcontrol *kc,
+				  struct snd_ctl_elem_info *ui)
+{
+	ui->type = SNDRV_CTL_ELEM_TYPE_INTEGER;
+	ui->count = 1;
+	ui->value.integer.min = 0;
+	ui->value.integer.max = 100;
+	ui->value.integer.step = 1;
+	return 0;
+}
+
+static int zxr_monitor_level_get(struct snd_kcontrol *kc,
+				 struct snd_ctl_elem_value *value)
+{
+	struct creative_chip *chip = snd_kcontrol_chip(kc);
+
+	mutex_lock(&chip->z.mutex);
+	value->value.integer.value[0] = chip->z.monitor_level;
+	mutex_unlock(&chip->z.mutex);
+	return 0;
+}
+
+static int zxr_monitor_level_put(struct snd_kcontrol *kc,
+				 struct snd_ctl_elem_value *value)
+{
+	struct creative_chip *chip = snd_kcontrol_chip(kc);
+	long level = value->value.integer.value[0];
+	u8 old;
+	int err;
+
+	if (level < 0 || level > 100)
+		return -EINVAL;
+	mutex_lock(&chip->z.mutex);
+	err = zxr_mixer_ready(chip);
+	if (err)
+		goto out;
+	if (chip->z.monitor_level == level) {
+		err = 0;
+		goto out;
+	}
+	old = chip->z.monitor_level;
+	chip->z.monitor_level = level;
+	if (chip->z.monitor) {
+		err = zxr_monitor_apply(chip, true);
+		if (err) {
+			chip->z.monitor_level = old;
+			/* Re-apply the previous level; a failure there switches
+			 * the monitor off and notifies its control.
+			 */
+			zxr_monitor_sync(chip);
+			goto out;
+		}
+	}
+	err = 1;
+out:
+	mutex_unlock(&chip->z.mutex);
+	return err;
+}
+
+static const struct snd_kcontrol_new zxr_monitor_level_control = {
+	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
+	.name = "Mic Monitor Playback Volume",
+	.info = zxr_monitor_level_info,
+	.get = zxr_monitor_level_get,
+	.put = zxr_monitor_level_put,
+};
+
+static int zxr_mic_boost_info(struct snd_kcontrol *kc,
+			      struct snd_ctl_elem_info *info)
+{
+	info->type = SNDRV_CTL_ELEM_TYPE_INTEGER;
+	info->count = 1;
+	info->value.integer.min = 0;
+	info->value.integer.max = ZXR_MIC_BOOST_MAX;
+	return 0;
+}
+
+static int zxr_mic_boost_get(struct snd_kcontrol *kc,
+			     struct snd_ctl_elem_value *value)
+{
+	struct creative_chip *chip = snd_kcontrol_chip(kc);
+	int err;
+
+	mutex_lock(&chip->z.mutex);
+	value->value.integer.value[0] = chip->z.mic_boost;
+	err = chip->z.boost_dirty && !chip->z.mic_needs_setup ? -EIO : 0;
+	mutex_unlock(&chip->z.mutex);
+	return err;
+}
+
+static int zxr_mic_boost_put(struct snd_kcontrol *kc,
+			     struct snd_ctl_elem_value *value)
+{
+	struct creative_chip *chip = snd_kcontrol_chip(kc);
+	long boost = value->value.integer.value[0];
+	int err;
+
+	if (boost < 0 || boost > ZXR_MIC_BOOST_MAX)
+		return -EINVAL;
+
+	mutex_lock(&chip->z.mutex);
+	err = zxr_mixer_ready(chip);
+	if (err)
+		goto out;
+	if (chip->z.mic_needs_setup) {
+		err = boost != chip->z.mic_boost;
+		chip->z.mic_boost = boost;
+		goto out;
+	}
+	if (!chip->z.boost_dirty && boost == chip->z.mic_boost)
+		goto out;
+	err = zxr_set_mic_boost(chip, boost);
+	if (err) {
+		chip->z.boost_dirty = !!zxr_set_mic_boost(chip, chip->z.mic_boost);
+		if (chip->z.boost_dirty)
+			zxr_capture_unprepare(chip);
+		goto out;
+	}
+	chip->z.boost_dirty = false;
+	chip->z.mic_boost = boost;
+	err = 1;
+out:
+	mutex_unlock(&chip->z.mutex);
+	return err;
+}
+
+static int zxr_capture_volume_info(struct snd_kcontrol *kc,
+				   struct snd_ctl_elem_info *info)
+{
+	info->type = SNDRV_CTL_ELEM_TYPE_INTEGER;
+	info->count = 2;
+	info->value.integer.min = 0;
+	info->value.integer.max = ZXR_CAPTURE_MAX;
+	return 0;
+}
+
+static int zxr_capture_volume_get(struct snd_kcontrol *kc,
+				  struct snd_ctl_elem_value *value)
+{
+	struct creative_chip *chip = snd_kcontrol_chip(kc);
+	int err;
+
+	mutex_lock(&chip->z.mutex);
+	value->value.integer.value[0] = chip->z.capture_volume[0];
+	value->value.integer.value[1] = chip->z.capture_volume[1];
+	err = chip->z.capture_dirty && !chip->z.mic_needs_setup ? -EIO : 0;
+	mutex_unlock(&chip->z.mutex);
+	return err;
+}
+
+/* Call with zxr_mutex held and try to restore settings after a failed write. */
+static int zxr_capture_update(struct creative_chip *chip, const u8 volume[2],
+			       bool enabled)
+{
+	int err = zxr_mixer_ready(chip);
+
+	if (err)
+		return err;
+	if ((!chip->z.capture_dirty || chip->z.mic_needs_setup) &&
+	    !memcmp(chip->z.capture_volume, volume,
+		    sizeof(chip->z.capture_volume)) &&
+	    chip->z.capture_enabled == enabled)
+		return 0;
+
+	if (!chip->z.mic_needs_setup) {
+		err = zxr_set_capture(chip, volume, enabled);
+		if (err) {
+			chip->z.capture_dirty = !!zxr_set_capture(chip,
+				chip->z.capture_volume, chip->z.capture_enabled);
+			if (chip->z.capture_dirty)
+				zxr_capture_unprepare(chip);
+			return err;
+		}
+		chip->z.capture_dirty = false;
+	}
+	chip->z.capture_volume[0] = volume[0];
+	chip->z.capture_volume[1] = volume[1];
+	chip->z.capture_enabled = enabled;
+	return 1;
+}
+
+static int zxr_capture_volume_put(struct snd_kcontrol *kc,
+				  struct snd_ctl_elem_value *value)
+{
+	struct creative_chip *chip = snd_kcontrol_chip(kc);
+	long left = value->value.integer.value[0];
+	long right = value->value.integer.value[1];
+	u8 volume[2];
+	int err;
+
+	if (left < 0 || left > ZXR_CAPTURE_MAX ||
+	    right < 0 || right > ZXR_CAPTURE_MAX)
+		return -EINVAL;
+	volume[0] = left;
+	volume[1] = right;
+
+	mutex_lock(&chip->z.mutex);
+	err = zxr_capture_update(chip, volume, chip->z.capture_enabled);
+	mutex_unlock(&chip->z.mutex);
+	return err;
+}
+
+static int zxr_capture_switch_get(struct snd_kcontrol *kc,
+				  struct snd_ctl_elem_value *value)
+{
+	struct creative_chip *chip = snd_kcontrol_chip(kc);
+	int err;
+
+	mutex_lock(&chip->z.mutex);
+	value->value.integer.value[0] = chip->z.capture_enabled;
+	err = chip->z.capture_dirty && !chip->z.mic_needs_setup ? -EIO : 0;
+	mutex_unlock(&chip->z.mutex);
+	return err;
+}
+
+static int zxr_capture_switch_put(struct snd_kcontrol *kc,
+				  struct snd_ctl_elem_value *value)
+{
+	struct creative_chip *chip = snd_kcontrol_chip(kc);
+	long enabled = value->value.integer.value[0];
+	int err;
+
+	if (enabled != 0 && enabled != 1)
+		return -EINVAL;
+
+	mutex_lock(&chip->z.mutex);
+	err = zxr_capture_update(chip, chip->z.capture_volume, enabled);
+	mutex_unlock(&chip->z.mutex);
+	return err;
+}
+
+static const DECLARE_TLV_DB_SCALE(zxr_capture_tlv, -9000, 100, 0);
+
+static const struct snd_kcontrol_new zxr_capture_controls[] = {
+	{
+		.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
+		.name = "Mic Gain Capture Volume",
+		.access = SNDRV_CTL_ELEM_ACCESS_READWRITE |
+			  SNDRV_CTL_ELEM_ACCESS_TLV_READ,
+		.info = zxr_mic_boost_info,
+		.get = zxr_mic_boost_get,
+		.put = zxr_mic_boost_put,
+		.tlv.p = mic_boost_tlv,
+	}, {
+		.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
+		.name = "Capture Volume",
+		.access = SNDRV_CTL_ELEM_ACCESS_READWRITE |
+			  SNDRV_CTL_ELEM_ACCESS_TLV_READ,
+		.info = zxr_capture_volume_info,
+		.get = zxr_capture_volume_get,
+		.put = zxr_capture_volume_put,
+		.tlv.p = zxr_capture_tlv,
+	}, {
+		.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
+		.name = "Capture Switch",
+		.info = snd_ctl_boolean_mono_info,
+		.get = zxr_capture_switch_get,
+		.put = zxr_capture_switch_put,
+	}, {
+		.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
+		.name = "Rear RCA In Mute Switch",
+		.info = snd_ctl_boolean_mono_info,
+		.get = zxr_line_in_mute_get,
+		.put = zxr_line_in_mute_put,
+	},
+};
diff --git a/cards/z/zxr/zxr_core.c b/cards/z/zxr/zxr_core.c
index 9b4c3c2..7c96637 100644
--- a/cards/z/zxr/zxr_core.c
+++ b/cards/z/zxr/zxr_core.c
@@ -78,7 +78,6 @@ static u8 zxr_direct_pin(struct creative_chip *chip)
 	return chip->zxr.direct_hp ? ZXR_ACM_HP_PIN : ZXR_FRONT_PIN;
 }
 
-
 /*
  * Is the DBpro on the HDA link? STATESTS keeps a bit for every codec the
  * controller has seen, and is set when one connects after boot. The bit is
@@ -217,7 +216,6 @@ static int zxr_identify(struct creative_chip *chip)
 	return 0;
 }
 
-
 static int zxr_gpio_command(struct creative_chip *chip, u16 command)
 {
 	u16 reply;
@@ -276,99 +274,6 @@ static void zxr_headphone_gain_notify(struct creative_chip *chip,
 			       &chip->zxr.hp_gain_ctl->id);
 }
 
-/*
- * Read one pin's presence with a small majority-vote debounce. HDA pin
- * sense is GET_PIN_SENSE (0xf09); bit 31 is presence detect, the low bits
- * are the measured impedance. Callers hold zxr_mutex and have already
- * checked that the codec is responsive.
- */
-static int zxr_jack_sample_locked(struct creative_chip *chip, u8 nid,
-				  u32 *sense_out, bool *present)
-{
-	unsigned int i, present_samples = 0;
-	u32 sense = 0;
-	int err;
-
-	for (i = 0; i < ZXR_JACK_SAMPLES; i++) {
-		err = zxr_read(chip, ZXR_MAIN_CAD, nid,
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
-static int zxr_jack_present_locked(struct creative_chip *chip, bool *present)
-{
-	int err;
-
-	if (chip->z.jack_valid &&
-	    time_before(jiffies, chip->z.jack_sampled +
-				 msecs_to_jiffies(ZXR_JACK_CACHE_MS))) {
-		*present = chip->z.jack_present;
-		return 0;
-	}
-	err = zxr_jack_sample_locked(chip, ZXR_JACK_PIN, NULL, present);
-	if (err)
-		return err;
-	chip->z.jack_present = *present;
-	chip->z.jack_valid = true;
-	chip->z.jack_sampled = jiffies;
-	return 0;
-}
-
-/* The PCM trigger runs in atomic context. Never hold this lock across HDA I/O. */
-static void zxr_route_valid(struct creative_chip *chip, bool valid)
-{
-	unsigned long flags;
-
-	spin_lock_irqsave(&chip->z.start_lock, flags);
-	chip->z.infx_valid = valid;
-	spin_unlock_irqrestore(&chip->z.start_lock, flags);
-}
-
-static void zxr_output_valid(struct creative_chip *chip, bool valid)
-{
-	unsigned long flags;
-
-	lockdep_assert_held(&chip->z.mutex);
-	spin_lock_irqsave(&chip->z.start_lock, flags);
-	chip->z.output_valid = valid;
-	spin_unlock_irqrestore(&chip->z.start_lock, flags);
-}
-
-/* Capture close and hw_free serialize with mixer updates on zxr_mutex. */
-static void zxr_capture_xrun(struct creative_chip *chip)
-{
-	struct snd_pcm_substream *substream = READ_ONCE(chip->capture_substream);
-
-	lockdep_assert_held(&chip->z.mutex);
-	if (substream)
-		snd_pcm_stop_xrun(substream);
-}
-
-static void zxr_capture_unprepare(struct creative_chip *chip)
-{
-	unsigned long flags;
-	bool prepared;
-
-	spin_lock_irqsave(&chip->z.start_lock, flags);
-	prepared = chip->cap_format != 0;
-	WRITE_ONCE(chip->cap_format, 0);
-	spin_unlock_irqrestore(&chip->z.start_lock, flags);
-	if (prepared)
-		zxr_capture_xrun(chip);
-}
-
 static int zxr_apply_infx(struct creative_chip *chip,
 			  const struct zxr_infx_state *requested, u8 binding);
 static int zxr_outfx_restore(struct creative_chip *chip, bool speakers);
@@ -378,657 +283,6 @@ static int zxr_headphone_config(struct creative_chip *chip);
 #include "zxr_fx.c"
 #include "../z_fx.c"
 
-int creative_zxr_unbind_playback(struct creative_chip *chip)
-{
-	int detach = 0, mute = 0, stop = 0;
-
-	lockdep_assert_held(&chip->z.mutex);
-	if (chip->zxr.direct_cleanup)
-		mute = zxr_set_output_pin(chip, zxr_direct_pin(chip), 0);
-	if (chip->z.playback_nid) {
-		detach = zxr_write(chip, chip->z.playback_nid,
-				   AC_VERB_SET_CHANNEL_STREAMID, 0);
-		if (!detach)
-			chip->z.playback_nid = 0;
-	}
-	if (chip->zxr.direct_cleanup) {
-		stop = zxr_stop_playback_route(chip);
-		chip->zxr.direct_cleanup = mute || stop;
-	}
-	if (mute || detach || stop)
-		dev_warn_ratelimited(chip->dev,
-				     "ZxR: unbind failed mute %d detach %d stop %d\n",
-				     mute, detach, stop);
-	return mute ?: detach ?: stop;
-}
-
-int creative_zxr_bind_playback(struct creative_chip *chip, u16 format,
-			       u8 tag, unsigned int rate)
-{
-	bool direct = chip->z.output == ZXR_DIRECT;
-	u8 nid = direct ? ZXR_DIRECT_DAC : ZXR_DAC;
-	u32 binding;
-	int err;
-
-	lockdep_assert_held(&chip->z.mutex);
-	/* Keep RCA off until the Direct clock, tag and routes are ready. */
-	if (chip->z.playback_nid && chip->z.playback_nid != nid) {
-		err = creative_zxr_unbind_playback(chip);
-		if (err)
-			return err;
-	}
-	if (direct)
-		chip->zxr.direct_cleanup = true;
-	err = direct ? zxr_set_output_pin(chip, zxr_direct_pin(chip), 0) : 0;
-	if (direct)
-		err = err ?: zxr_wake_node(chip, nid, NULL);
-	/* The converter's SDnFMT carries the host channel count. Leave DSP
-	 * stream 0x14 at two channels: on the ZxR it is the DAC0 front L/R
-	 * stream (upstream sbz_connect_streams() always programs 2). The
-	 * firmware feeds the host's 6 channels to the DSP through stream
-	 * 0x05, and the processed DSP output (stream 0x0c) is already six.
-	 */
-	err = err ?: zxr_write(chip, nid, AC_VERB_SET_STREAM_FORMAT, format);
-	if (direct) {
-		err = err ?: zxr_write(chip, nid, AC_VERB_SET_DIGI_CONVERT_1, 0x15);
-		err = err ?: zxr_write(chip, nid, AC_VERB_SET_DIGI_CONVERT_2, 0x12);
-		err = err ?: zxr_write(chip, nid, AC_VERB_SET_DIGI_CONVERT_3, 0x80);
-		/* Windows clears the CA0132 decode-loop flag for this PCM. */
-		err = err ?: zxr_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET, ZXR_DECODE_LOOP);
-		err = err ?: zxr_stop_playback_route(chip);
-		err = err ?: zxr_direct_clock(chip, rate == 192000);
-	}
-	if (!err) {
-		/* A timeout can leave the tag programmed. Keep the NID for cleanup. */
-		chip->z.playback_nid = nid;
-		err = zxr_write(chip, nid, AC_VERB_SET_CHANNEL_STREAMID, tag << 4);
-	}
-	if (direct) {
-		err = err ?: zxr_read(chip, ZXR_MAIN_CAD, nid, AC_VERB_GET_CONV, 0, &binding);
-		if (!err && binding != (u32)tag << 4)
-			err = -EIO;
-		err = err ?: zxr_direct_route(chip, rate);
-		err = err ?: (chip->zxr.direct_hp ?
-			      zxr_enable_acm_hp_pins(chip) :
-			      zxr_enable_rca_pins(chip));
-		if (err) {
-			int detach = creative_zxr_unbind_playback(chip);
-
-			dev_warn_ratelimited(chip->dev,
-					     "ZxR: Direct prepare failed (%d), cleanup %d\n",
-					     err, detach);
-		}
-	}
-	return err;
-}
-
-static int zxr_playback_stream_format_show(struct seq_file *m, void *unused)
-{
-	struct creative_chip *chip = m->private;
-	u32 response;
-	u16 format;
-	u8 nid;
-	int err;
-
-	/* Keep the format and converter binding stable across the codec read. */
-	mutex_lock(&chip->z.mutex);
-	err = zxr_mixer_ready(chip);
-	if (err)
-		goto unlock;
-	if (!chip->corb_buf || pci_dev_is_disconnected(chip->pci)) {
-		err = -ENODEV;
-		goto unlock;
-	}
-	format = READ_ONCE(chip->pb_format);
-	nid = chip->z.playback_nid;
-	if (!format || !nid) {
-		err = -ENODATA;
-		goto unlock;
-	}
-	err = zxr_read(chip, ZXR_MAIN_CAD, nid, AC_VERB_GET_STREAM_FORMAT, 0,
-		       &response);
-	if (err)
-		goto unlock;
-
-	seq_printf(m, "codec=0x%02x\nnid=0x%02x\n", ZXR_MAIN_CAD, nid);
-	seq_printf(m, "prepared_format=0x%04x\nconverter_format=0x%04x\n",
-		   format, response);
-unlock:
-	mutex_unlock(&chip->z.mutex);
-	return err;
-}
-DEFINE_SHOW_ATTRIBUTE(zxr_playback_stream_format);
-
-/*
- * debugfs "cmd": send a read-only HDA verb and keep the response for the
- * next read of the file. Unlike the AE-9's cmd there are no register or
- * verb writes here: only GET verbs/parameters and BAR reads are accepted,
- * so a mistyped command cannot disturb audio. CAD is limited to the ZxR's
- * two codecs, NID to 0..0xff, and the verb must be a 4-bit GET
- * (stream format / amp gain) or a 12-bit GET/parameter.
- *
- *   echo 'verb 112f0900' > cmd     one raw verb (hex, CAD/NID included)
- *   echo 'r 1 0x12 0xf09 0' > cmd  CAD NID verb [payload]
- *   echo 'params 2 0x08 0x0a' > cmd  AC_VERB_PARAMETERS shorthand
- *   echo 'r0 0x40' > cmd / 'r2 0x8fc' > cmd  one BAR0/BAR2 register read
- *   cat cmd
- */
-static bool zxr_dbg_read_verb(u32 v)
-{
-	u16 verb = (v >> 8) & 0xfff;
-
-	/* 4-bit GET_STREAM_FORMAT (0) and GET_AMP_GAIN_MUTE (1) */
-	if (verb == 0x000 || verb == 0x001)
-		return true;
-	/* 0xa00..0xdff: GET stream format, amp, proc coefficient/index */
-	if (verb >= 0xa00 && verb <= 0xdff)
-		return true;
-	/* 0xf00..0xfff: parameters and all GET_* verbs */
-	return verb >= 0xf00;
-}
-
-static ssize_t zxr_dbg_cmd_write(struct file *f, const char __user *ubuf,
-				 size_t len, loff_t *ppos)
-{
-	struct creative_chip *chip = file_inode(f)->i_private;
-	char buf[128];
-	u32 v = 0, resp = 0;
-	unsigned int cad, nid, vid, payload = 0;
-	int n, ret;
-
-	if (!chip)
-		return -ENODEV;
-	if (!len || len >= sizeof(buf))
-		return -EINVAL;
-	if (copy_from_user(buf, ubuf, len))
-		return -EFAULT;
-	buf[len] = '\0';
-
-	if (!strncmp(buf, "verb ", 5)) {
-		if (kstrtou32(strim(buf + 5), 16, &v))
-			return -EINVAL;
-		cad = (v >> 28) & 0xf;
-		nid = (v >> 20) & 0xff;
-		if ((cad != ZXR_MAIN_CAD && cad != ZXR_DBPRO_CAD) ||
-		    !zxr_dbg_read_verb(v))
-			return -EINVAL;
-	} else if (!strncmp(buf, "r ", 2)) {
-		n = sscanf(buf + 2, "%x %x %x %x", &cad, &nid, &vid, &payload);
-		if (n < 3 || cad < ZXR_MAIN_CAD || cad > ZXR_DBPRO_CAD ||
-		    nid > 0xff || vid > 0xfff ||
-		    (vid <= 0xf ? payload > 0xffff : payload > 0xff))
-			return -EINVAL;
-		v = creative_verb(cad, nid, vid, payload);
-		if (!zxr_dbg_read_verb(v))
-			return -EINVAL;
-	} else if (!strncmp(buf, "params ", 7)) {
-		n = sscanf(buf + 7, "%x %x %x", &cad, &nid, &payload);
-		if (n != 3 || cad < ZXR_MAIN_CAD || cad > ZXR_DBPRO_CAD ||
-		    nid > 0xff || payload > 0xff)
-			return -EINVAL;
-		v = creative_verb(cad, nid, AC_VERB_PARAMETERS, payload);
-	} else if (!strncmp(buf, "r0 ", 3) || !strncmp(buf, "r2 ", 3)) {
-		bool bar2 = buf[1] == '2';
-		unsigned int off;
-
-		if (sscanf(buf + 3, "%x", &off) != 1 || off >= 0x4000)
-			return -EINVAL;
-		mutex_lock(&chip->z.mutex);
-		if (READ_ONCE(chip->suspended) || READ_ONCE(chip->unloading) ||
-		    pci_dev_is_disconnected(chip->pci) || creative_dead(chip)) {
-			mutex_unlock(&chip->z.mutex);
-			return -ENODEV;
-		}
-		if (bar2 && !chip->ext_regs) {
-			mutex_unlock(&chip->z.mutex);
-			return -ENODEV;
-		}
-		resp = bar2 ? creative_ext_readl(chip, off) :
-			      creative_hda_readl(chip, off);
-		scnprintf(chip->dbg_result, sizeof(chip->dbg_result),
-			  "r%c 0x%x = 0x%x\n", bar2 ? '2' : '0', off, resp);
-		mutex_unlock(&chip->z.mutex);
-		return len;
-	} else {
-		return -EINVAL;
-	}
-
-	mutex_lock(&chip->z.mutex);
-	if (!chip->corb_buf || READ_ONCE(chip->suspended) ||
-	    READ_ONCE(chip->unloading) || pci_dev_is_disconnected(chip->pci) ||
-	    creative_dead(chip)) {
-		mutex_unlock(&chip->z.mutex);
-		return -ENODEV;
-	}
-	ret = creative_corb_send_verb_sync(chip, v, &resp);
-	scnprintf(chip->dbg_result, sizeof(chip->dbg_result),
-		  "verb 0x%08x -> ret=%d response=0x%08x\n", v, ret, resp);
-	mutex_unlock(&chip->z.mutex);
-	return len;
-}
-
-static ssize_t zxr_dbg_cmd_read(struct file *f, char __user *ubuf,
-				size_t len, loff_t *ppos)
-{
-	struct creative_chip *chip = file_inode(f)->i_private;
-
-	if (!chip)
-		return -ENODEV;
-	return simple_read_from_buffer(ubuf, len, ppos,
-				       chip->dbg_result, strlen(chip->dbg_result));
-}
-
-static const struct file_operations zxr_dbg_cmd_fops = {
-	.owner = THIS_MODULE,
-	.write = zxr_dbg_cmd_write,
-	.read  = zxr_dbg_cmd_read,
-};
-
-/* One pin or converter as the codec reports it; false when it does not
- * answer (a sleeping/absent DBpro: skip that codec's remaining nodes). */
-static bool zxr_dbg_node(struct seq_file *m, struct creative_chip *chip,
-			 unsigned int cad, u8 nid, const char *label)
-{
-	u32 power = 0, ctl = 0, fmt = 0, conv = 0, sense = 0;
-	int ep, ec, ef, ev, es;
-
-	ep = zxr_read(chip, cad, nid, AC_VERB_GET_POWER_STATE, 0, &power);
-	if (ep) {
-		seq_printf(m, "  cad%u nid 0x%02x %-14s no response (%d)\n",
-			   cad, nid, label, ep);
-		return false;
-	}
-	ec = zxr_read(chip, cad, nid, AC_VERB_GET_PIN_WIDGET_CONTROL, 0, &ctl);
-	ef = zxr_read(chip, cad, nid, AC_VERB_GET_STREAM_FORMAT, 0, &fmt);
-	ev = zxr_read(chip, cad, nid, AC_VERB_GET_CONV, 0, &conv);
-	es = zxr_read(chip, cad, nid, AC_VERB_GET_PIN_SENSE, 0, &sense);
-	seq_printf(m, "  cad%u nid 0x%02x %-14s pwr 0x%02x%s ctl 0x%08x%s fmt 0x%04x%s conv 0x%08x%s sense 0x%08x%s\n",
-		   cad, nid, label, power & 0xf, zxr_power_is_d0(power) ? " D0" : "",
-		   ctl, ec ? "?" : "", fmt, ef ? "?" : "", conv, ev ? "?" : "",
-		   sense, es ? "?" : "");
-	return true;
-}
-
-static void zxr_dbg_sd(struct seq_file *m, struct creative_chip *chip,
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
-static int zxr_dbg_state_show(struct seq_file *m, void *unused)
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
-		{ ZXR_WUH_ADC, "WUH ADC 0x0a" },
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
-	seq_printf(m, "driver %s, ZxR\n", CREATIVE_DRV_VERSION);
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
-		   chip->z.output == ZXR_DIRECT ? "Direct Stereo" :
-		   chip->z.output == ZXR_SPEAKERS ? "Speakers" : "Headphones",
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
-	zxr_dbg_sd(m, chip, chip->playback_stream_base, "playback");
-	zxr_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE, "mic capture");
-	zxr_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE + 0x20 * CREATIVE_WUH_STREAM_IDX,
-		   "What U Hear");
-	zxr_dbg_sd(m, chip, CREATIVE_OPT_STREAM_BASE, "optical out");
-	if (CREATIVE_CAP_STREAM_BASE + 0x20 < chip->playback_stream_base)
-		zxr_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE + 0x20,
-			   "optical in");
-	if (CREATIVE_CAP_STREAM_BASE + 0x60 < chip->playback_stream_base)
-		zxr_dbg_sd(m, chip, CREATIVE_CAP_STREAM_BASE + 0x60, "line in");
-
-	if (READ_ONCE(chip->suspended) || chip->card_gone || chip->card_hung ||
-	    !chip->corb_buf) {
-		seq_puts(m, "codec state: not readable now (suspended, gone or not up)\n");
-		goto out;
-	}
-
-	seq_puts(m, "codec 1:\n");
-	for (i = 0; i < ARRAY_SIZE(main_pins); i++)
-		if (!zxr_dbg_node(m, chip, ZXR_MAIN_CAD, main_pins[i].nid,
-				  main_pins[i].name))
-			goto out;
-	for (i = 0; i < ARRAY_SIZE(main_adcs); i++)
-		if (!zxr_dbg_node(m, chip, ZXR_MAIN_CAD, main_adcs[i].nid,
-				  main_adcs[i].name))
-			goto out;
-
-	seq_puts(m, "codec 2 (DBpro):\n");
-	dbpro_ok = READ_ONCE(chip->codec_mask) & BIT(ZXR_DBPRO_CAD);
-	if (dbpro_ok)
-		for (i = 0; i < ARRAY_SIZE(dbpro_pins) && dbpro_ok; i++)
-			dbpro_ok = zxr_dbg_node(m, chip, ZXR_DBPRO_CAD,
-						dbpro_pins[i].nid,
-						dbpro_pins[i].name);
-	for (i = 0; i < ARRAY_SIZE(dbpro_adcs) && dbpro_ok; i++)
-		dbpro_ok = zxr_dbg_node(m, chip, ZXR_DBPRO_CAD,
-					dbpro_adcs[i].nid,
-					dbpro_adcs[i].name);
-	if (!dbpro_ok)
-		seq_puts(m, "  absent, asleep or not identified\n");
-out:
-	mutex_unlock(&chip->z.mutex);
-	return 0;
-}
-DEFINE_SHOW_ATTRIBUTE(zxr_dbg_state);
-
-/*
- * debugfs "jack": debounced pin-sense presence for the two HP-configured
- * pins. Read-only, like "state"; it updates the same cache the ALSA control
- * uses but never touches routing, relays or DAC2PORT.
- */
-static int zxr_dbg_jack_show(struct seq_file *m, void *unused)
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
-		err = zxr_jack_sample_locked(chip, pins[i].nid, &sense,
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
-DEFINE_SHOW_ATTRIBUTE(zxr_dbg_jack);
-
-static void zxr_debugfs_init(struct creative_chip *chip)
-{
-	chip->dbg_dir = debugfs_create_dir(pci_name(chip->pci), NULL);
-	if (IS_ERR(chip->dbg_dir))
-		return;
-	debugfs_create_file("playback_stream_format", 0400, chip->dbg_dir, chip,
-			    &zxr_playback_stream_format_fops);
-	debugfs_create_file("cmd", 0600, chip->dbg_dir, chip,
-			    &zxr_dbg_cmd_fops);
-	debugfs_create_file("state", 0400, chip->dbg_dir, chip,
-			    &zxr_dbg_state_fops);
-	debugfs_create_file("jack", 0400, chip->dbg_dir, chip,
-			    &zxr_dbg_jack_fops);
-}
-
-static int zxr_apply_output(struct creative_chip *chip, enum zxr_output output)
-{
-	int err;
-
-	err = zxr_mute_pins(chip);
-	err = err ?: zxr_scp(chip, 0x96, 0x3a, 0x3f800000);
-	if (output == ZXR_DIRECT) {
-		err = err ?: zxr_outfx_bypass(chip);
-		if (!err) {
-			/* A timed-out stop may already have removed the route. */
-			chip->z.processed_route_ready = false;
-			err = zxr_stop_playback_route(chip);
-		}
-		err = err ?: zxr_set_dsp_playback_ref(chip, false);
-		/*
-		 * Entering Direct from the same output leaves the relay, DAC2PORT
-		 * and headphone gain exactly as the processed path set them. Do
-		 * not re-drive that GPIO (or reset 600 Ohm); only a Direct entry
-		 * from the other output needs the relay switch.
-		 */
-		if ((chip->zxr.direct_hp && chip->z.output == ZXR_HEADPHONES) ||
-		    (!chip->zxr.direct_hp && chip->z.output == ZXR_SPEAKERS))
-			return err;
-		/* Unmute during prepare, once the new converter is ready. */
-		return err ?: (chip->zxr.direct_hp ?
-			       zxr_select_acm_hp(chip) : zxr_select_rca(chip));
-	}
-	if (!chip->z.processed_route_ready)
-		err = err ?: zxr_restore_processed_route(chip);
-	/* Headphones: 0 plain, 1.0 when SBX drives the virtualizer. */
-	if (output == ZXR_HEADPHONES)
-		err = err ?: zxr_headphone_config(chip);
-	err = err ?: zxr_outfx_send_xbass(chip);
-	return err ?: zxr_setup_output(chip, output == ZXR_SPEAKERS);
-}
-
-static int zxr_output_info(struct snd_kcontrol *kc,
-			   struct snd_ctl_elem_info *info)
-{
-	static const char * const names[] = {
-		[ZXR_HEADPHONES] = "Headphones",
-		[ZXR_SPEAKERS] = "Speakers",
-		[ZXR_DIRECT] = "Direct Stereo",
-	};
-
-	return snd_ctl_enum_info(info, 1, ARRAY_SIZE(names), names);
-}
-
-static int zxr_output_get(struct snd_kcontrol *kc,
-			  struct snd_ctl_elem_value *value)
-{
-	struct creative_chip *chip = snd_kcontrol_chip(kc);
-
-	mutex_lock(&chip->z.mutex);
-	value->value.enumerated.item[0] = chip->z.output;
-	mutex_unlock(&chip->z.mutex);
-	return 0;
-}
-
-static int zxr_output_put(struct snd_kcontrol *kc,
-			  struct snd_ctl_elem_value *value)
-{
-	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	unsigned int output = value->value.enumerated.item[0];
-	struct snd_pcm_runtime *runtime;
-	enum zxr_output previous;
-	bool previous_direct_hp;
-	bool change_dac;
-	bool renegotiate;
-	int err, recovery, retries = 0;
-
-	if (output > ZXR_DIRECT)
-		return -EINVAL;
-retry:
-	mutex_lock(&chip->z.mutex);
-	previous = chip->z.output;
-	previous_direct_hp = chip->zxr.direct_hp;
-	change_dac = (previous == ZXR_DIRECT) != (output == ZXR_DIRECT);
-	err = zxr_mixer_ready(chip);
-	if (err || (chip->z.output_valid && output == previous))
-		goto out;
-
-	runtime = chip->playback_substream ? chip->playback_substream->runtime : NULL;
-	/* ALSA publishes PREPARED after our prepare callback returns. Never
-	 * wait for its transaction lock while holding the driver's mutex.
-	 */
-	if (change_dac && runtime && !mutex_trylock(&runtime->buffer_mutex)) {
-		mutex_unlock(&chip->z.mutex);
-		if (++retries == 20)
-			return -EBUSY;
-		usleep_range(1000, 2000);
-		goto retry;
-	}
-	/*
-	 * Leaving Direct changes the DAC (0x06 -> 0x02) and the DSP route, so
-	 * a held stream has to be stopped either way. Above 96 kHz it is also
-	 * a format change: the processed path runs at 96 kHz. Match Windows,
-	 * which restarts the audio engine when the output format changes:
-	 * creative_zxr_stop_playback() xruns the stream and
-	 * creative_zxr_unbind_playback() tears the Direct route down before
-	 * zxr_restore_processed_route() switches the 192->96 kHz clock, so the
-	 * teardown cannot race the clock change. The app then reopens at
-	 * 96 kHz on the newly selected output. A stream that hw_free left at
-	 * OPEN keeps a stale rate; there is nothing to stop, let it through.
-	 * hw_params cannot change runtime->rate while buffer_mutex is held.
-	 */
-	renegotiate = previous == ZXR_DIRECT && output != ZXR_DIRECT && runtime &&
-		      runtime->state != SNDRV_PCM_STATE_OPEN &&
-		      runtime->rate > 96000;
-	if (renegotiate) {
-		/* The app may try to recover the stopped stream; refuse its
-		 * 192 kHz re-prepare once so it closes/reopens at 96 kHz. */
-		chip->z.reneg_runtime = runtime;
-		dev_info_ratelimited(chip->dev,
-				     "ZxR: leaving Direct with a %u Hz stream on PCM %u; stopping it for the %s, reopen at 96 kHz\n",
-				     runtime->rate,
-				     chip->playback_substream->pcm->device,
-				     output == ZXR_HEADPHONES ? "headphones" :
-				     output == ZXR_SPEAKERS ? "speakers" : "new output");
-	}
-	if (change_dac || !chip->z.output_valid) {
-		zxr_output_valid(chip, false);
-		err = creative_zxr_stop_playback(chip, change_dac);
-		if (change_dac && runtime)
-			mutex_unlock(&runtime->buffer_mutex);
-		if (!err && change_dac)
-			err = creative_zxr_unbind_playback(chip);
-		if (err) {
-			zxr_mute_pins(chip);
-			goto out;
-		}
-	}
-	/* Direct follows the Headphones/Speakers choice made before it. Keep
-	 * the old pin selection until creative_zxr_unbind_playback() above has
-	 * muted the pin that actually carried the previous Direct stream.
-	 */
-	if (output != ZXR_DIRECT)
-		chip->zxr.direct_hp = output == ZXR_HEADPHONES;
-	else if (previous != ZXR_DIRECT)
-		chip->zxr.direct_hp = previous == ZXR_HEADPHONES;
-	/* Both processed outputs use the same DAC and DMA stream. */
-	zxr_outfx_xbass_swap(chip, previous, output);
-	err = zxr_apply_output(chip, output);
-	if (err) {
-		dev_warn_ratelimited(chip->dev,
-				     "ZxR: output switch to %s failed (%d); trying %s\n",
-				     output == ZXR_HEADPHONES ? "Headphones" :
-				     output == ZXR_SPEAKERS ? "Speakers" : "Direct",
-				     err,
-				     previous == ZXR_HEADPHONES ? "Headphones" :
-				     previous == ZXR_SPEAKERS ? "Speakers" : "Direct");
-		chip->zxr.direct_hp = previous_direct_hp;
-		recovery = zxr_apply_output(chip, previous);
-		if (recovery) {
-			int stop_err, mute_err;
-
-			zxr_output_valid(chip, false);
-			zxr_monitor_apply(chip, false);
-			stop_err = creative_zxr_stop_playback(chip, false);
-			mute_err = zxr_mute_pins(chip);
-			dev_warn_ratelimited(chip->dev,
-					     "ZxR: output recovery failed (%d), DMA stop %d, output mute %d\n",
-					     recovery, stop_err, mute_err);
-		} else {
-			zxr_output_valid(chip, true);
-		}
-		goto out;
-	}
-	chip->z.output = output;
-	/* A Direct Stereo selection mutes the monitor loopbacks; returning to
-	 * a DSP output enables them again if the switch is still on. */
-	zxr_monitor_sync(chip);
-	zxr_output_valid(chip, true);
-	err = 1;
-out:
-	mutex_unlock(&chip->z.mutex);
-	return err;
-}
-
 /* Direct Stereo's own output, independent of the Output Select value. */
 static const char * const zxr_direct_output_names[] = { "Headphones", "Speakers" };
 
@@ -1114,202 +368,6 @@ static const struct snd_kcontrol_new zxr_direct_output = {
 	.put = zxr_direct_output_put,
 };
 
-static const struct snd_kcontrol_new zxr_output = {
-	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
-	.name = "Output Select",
-	.info = zxr_output_info,
-	.get = zxr_output_get,
-	.put = zxr_output_put,
-};
-
-/*
- * Read-only headphone-jack presence. This is the Windows default behaviour:
- * report the pin-sense state without changing Output Select, DAC2PORT or any
- * relay. Windows' auto-mute is an opt-in control-panel policy
- * (HeadphoneMuteSpeaker), not something the INF enables.
- */
-static int zxr_jack_get(struct snd_kcontrol *kc,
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
-	err = zxr_mixer_ready(chip);
-	if (!err) {
-		err = zxr_jack_present_locked(chip, &present);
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
-	.get = zxr_jack_get,
-};
-
-/*
- * The AE-9's hardware mic monitor, same control name and semantics: the DSP
- * mixes the captured mic into what the selected output plays, with no host
- * round trip. On the ZxR the path is the two internal loopback words above.
- * The switch is independent of a capture client and stays selected across
- * capture close and suspend; the DSP route itself is turned off in Direct
- * Stereo (which bypasses the DSP) and at shutdown.
- */
-static int zxr_monitor_get(struct snd_kcontrol *kc,
-			   struct snd_ctl_elem_value *value)
-{
-	struct creative_chip *chip = snd_kcontrol_chip(kc);
-
-	mutex_lock(&chip->z.mutex);
-	value->value.integer.value[0] = chip->z.monitor;
-	mutex_unlock(&chip->z.mutex);
-	return 0;
-}
-
-static int zxr_monitor_put(struct snd_kcontrol *kc,
-			   struct snd_ctl_elem_value *value)
-{
-	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	bool on = !!value->value.integer.value[0];
-	int err;
-
-	mutex_lock(&chip->z.mutex);
-	err = zxr_mixer_ready(chip);
-	if (err)
-		goto out;
-	if (on == chip->z.monitor) {
-		err = 0;
-		goto out;
-	}
-	if (on && chip->z.mic_needs_setup) {
-		/* The monitor needs the mic path even with no recording open;
-		 * try the same wake-up a capture prepare would. */
-		err = creative_zxr_recover_capture(chip);
-		if (err)
-			goto out;
-	}
-	err = zxr_monitor_apply(chip, on);
-	if (!err) {
-		chip->z.monitor = on;
-		err = 1;
-		dev_info(chip->dev, "ZxR: Mic Monitor %s%s\n", on ? "on" : "off",
-			 on && chip->z.output == ZXR_DIRECT ?
-			 " (stored; Direct Stereo has no DSP monitor)" : "");
-	}
-out:
-	mutex_unlock(&chip->z.mutex);
-	return err;
-}
-
-static const struct snd_kcontrol_new zxr_monitor_control = {
-	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
-	.name = "Mic Monitor Playback Switch",
-	.info = snd_ctl_boolean_mono_info,
-	.get = zxr_monitor_get,
-	.put = zxr_monitor_put,
-};
-
-/*
- * Windows' "Mic Monitoring Volume" next to the switch. The DSP loopback
- * words only have the proven 0 = full mix and 1.0 = off endpoints, so this
- * is a driver-side linear scale of the loopback value (see
- * zxr_monitor_value()): 100 is the full mix and keeps the current hardware
- * write exactly, 0 is the same value as the switch off. The Windows slider
- * itself is an endpoint monitor volume, not a DSP parameter, so a level
- * change here is only sent while the ALSA switch is on.
- */
-static int zxr_monitor_level_info(struct snd_kcontrol *kc,
-				  struct snd_ctl_elem_info *ui)
-{
-	ui->type = SNDRV_CTL_ELEM_TYPE_INTEGER;
-	ui->count = 1;
-	ui->value.integer.min = 0;
-	ui->value.integer.max = 100;
-	ui->value.integer.step = 1;
-	return 0;
-}
-
-static int zxr_monitor_level_get(struct snd_kcontrol *kc,
-				 struct snd_ctl_elem_value *value)
-{
-	struct creative_chip *chip = snd_kcontrol_chip(kc);
-
-	mutex_lock(&chip->z.mutex);
-	value->value.integer.value[0] = chip->z.monitor_level;
-	mutex_unlock(&chip->z.mutex);
-	return 0;
-}
-
-static int zxr_monitor_level_put(struct snd_kcontrol *kc,
-				 struct snd_ctl_elem_value *value)
-{
-	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	long level = value->value.integer.value[0];
-	u8 old;
-	int err;
-
-	if (level < 0 || level > 100)
-		return -EINVAL;
-	mutex_lock(&chip->z.mutex);
-	err = zxr_mixer_ready(chip);
-	if (err)
-		goto out;
-	if (chip->z.monitor_level == level) {
-		err = 0;
-		goto out;
-	}
-	old = chip->z.monitor_level;
-	chip->z.monitor_level = level;
-	if (chip->z.monitor) {
-		err = zxr_monitor_apply(chip, true);
-		if (err) {
-			chip->z.monitor_level = old;
-			/* Re-apply the previous level; a failure there switches
-			 * the monitor off and notifies its control.
-			 */
-			zxr_monitor_sync(chip);
-			goto out;
-		}
-	}
-	err = 1;
-out:
-	mutex_unlock(&chip->z.mutex);
-	return err;
-}
-
-static const struct snd_kcontrol_new zxr_monitor_level_control = {
-	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
-	.name = "Mic Monitor Playback Volume",
-	.info = zxr_monitor_level_info,
-	.get = zxr_monitor_level_get,
-	.put = zxr_monitor_level_put,
-};
-
 static int zxr_add_playback_controls(struct creative_chip *chip)
 {
 	struct snd_kcontrol *kc;
@@ -1447,170 +505,6 @@ static const struct snd_kcontrol_new zxr_headphone_gain = {
 	.put = zxr_headphone_gain_put,
 };
 
-static int zxr_mic_boost_info(struct snd_kcontrol *kc,
-			      struct snd_ctl_elem_info *info)
-{
-	info->type = SNDRV_CTL_ELEM_TYPE_INTEGER;
-	info->count = 1;
-	info->value.integer.min = 0;
-	info->value.integer.max = ZXR_MIC_BOOST_MAX;
-	return 0;
-}
-
-static int zxr_mic_boost_get(struct snd_kcontrol *kc,
-			     struct snd_ctl_elem_value *value)
-{
-	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	int err;
-
-	mutex_lock(&chip->z.mutex);
-	value->value.integer.value[0] = chip->z.mic_boost;
-	err = chip->z.boost_dirty && !chip->z.mic_needs_setup ? -EIO : 0;
-	mutex_unlock(&chip->z.mutex);
-	return err;
-}
-
-static int zxr_mic_boost_put(struct snd_kcontrol *kc,
-			     struct snd_ctl_elem_value *value)
-{
-	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	long boost = value->value.integer.value[0];
-	int err;
-
-	if (boost < 0 || boost > ZXR_MIC_BOOST_MAX)
-		return -EINVAL;
-
-	mutex_lock(&chip->z.mutex);
-	err = zxr_mixer_ready(chip);
-	if (err)
-		goto out;
-	if (chip->z.mic_needs_setup) {
-		err = boost != chip->z.mic_boost;
-		chip->z.mic_boost = boost;
-		goto out;
-	}
-	if (!chip->z.boost_dirty && boost == chip->z.mic_boost)
-		goto out;
-	err = zxr_set_mic_boost(chip, boost);
-	if (err) {
-		chip->z.boost_dirty = !!zxr_set_mic_boost(chip, chip->z.mic_boost);
-		if (chip->z.boost_dirty)
-			zxr_capture_unprepare(chip);
-		goto out;
-	}
-	chip->z.boost_dirty = false;
-	chip->z.mic_boost = boost;
-	err = 1;
-out:
-	mutex_unlock(&chip->z.mutex);
-	return err;
-}
-
-static int zxr_capture_volume_info(struct snd_kcontrol *kc,
-				   struct snd_ctl_elem_info *info)
-{
-	info->type = SNDRV_CTL_ELEM_TYPE_INTEGER;
-	info->count = 2;
-	info->value.integer.min = 0;
-	info->value.integer.max = ZXR_CAPTURE_MAX;
-	return 0;
-}
-
-static int zxr_capture_volume_get(struct snd_kcontrol *kc,
-				  struct snd_ctl_elem_value *value)
-{
-	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	int err;
-
-	mutex_lock(&chip->z.mutex);
-	value->value.integer.value[0] = chip->z.capture_volume[0];
-	value->value.integer.value[1] = chip->z.capture_volume[1];
-	err = chip->z.capture_dirty && !chip->z.mic_needs_setup ? -EIO : 0;
-	mutex_unlock(&chip->z.mutex);
-	return err;
-}
-
-/* Call with zxr_mutex held and try to restore settings after a failed write. */
-static int zxr_capture_update(struct creative_chip *chip, const u8 volume[2],
-			       bool enabled)
-{
-	int err = zxr_mixer_ready(chip);
-
-	if (err)
-		return err;
-	if ((!chip->z.capture_dirty || chip->z.mic_needs_setup) &&
-	    !memcmp(chip->z.capture_volume, volume,
-		    sizeof(chip->z.capture_volume)) &&
-	    chip->z.capture_enabled == enabled)
-		return 0;
-
-	if (!chip->z.mic_needs_setup) {
-		err = zxr_set_capture(chip, volume, enabled);
-		if (err) {
-			chip->z.capture_dirty = !!zxr_set_capture(chip,
-				chip->z.capture_volume, chip->z.capture_enabled);
-			if (chip->z.capture_dirty)
-				zxr_capture_unprepare(chip);
-			return err;
-		}
-		chip->z.capture_dirty = false;
-	}
-	chip->z.capture_volume[0] = volume[0];
-	chip->z.capture_volume[1] = volume[1];
-	chip->z.capture_enabled = enabled;
-	return 1;
-}
-
-static int zxr_capture_volume_put(struct snd_kcontrol *kc,
-				  struct snd_ctl_elem_value *value)
-{
-	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	long left = value->value.integer.value[0];
-	long right = value->value.integer.value[1];
-	u8 volume[2];
-	int err;
-
-	if (left < 0 || left > ZXR_CAPTURE_MAX ||
-	    right < 0 || right > ZXR_CAPTURE_MAX)
-		return -EINVAL;
-	volume[0] = left;
-	volume[1] = right;
-
-	mutex_lock(&chip->z.mutex);
-	err = zxr_capture_update(chip, volume, chip->z.capture_enabled);
-	mutex_unlock(&chip->z.mutex);
-	return err;
-}
-
-static int zxr_capture_switch_get(struct snd_kcontrol *kc,
-				  struct snd_ctl_elem_value *value)
-{
-	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	int err;
-
-	mutex_lock(&chip->z.mutex);
-	value->value.integer.value[0] = chip->z.capture_enabled;
-	err = chip->z.capture_dirty && !chip->z.mic_needs_setup ? -EIO : 0;
-	mutex_unlock(&chip->z.mutex);
-	return err;
-}
-
-static int zxr_capture_switch_put(struct snd_kcontrol *kc,
-				  struct snd_ctl_elem_value *value)
-{
-	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	long enabled = value->value.integer.value[0];
-	int err;
-
-	if (enabled != 0 && enabled != 1)
-		return -EINVAL;
-
-	mutex_lock(&chip->z.mutex);
-	err = zxr_capture_update(chip, chip->z.capture_volume, enabled);
-	mutex_unlock(&chip->z.mutex);
-	return err;
-}
-
 /*
  * "Rear RCA In Mute Switch": DBpro RCA line-in (PCM 6) only.
  *
@@ -1665,42 +559,6 @@ out:
 	return err;
 }
 
-static const DECLARE_TLV_DB_SCALE(zxr_capture_tlv, -9000, 100, 0);
-
-static const struct snd_kcontrol_new zxr_capture_controls[] = {
-	{
-		.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
-		.name = "Mic Gain Capture Volume",
-		.access = SNDRV_CTL_ELEM_ACCESS_READWRITE |
-			  SNDRV_CTL_ELEM_ACCESS_TLV_READ,
-		.info = zxr_mic_boost_info,
-		.get = zxr_mic_boost_get,
-		.put = zxr_mic_boost_put,
-		.tlv.p = mic_boost_tlv,
-	}, {
-		.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
-		.name = "Capture Volume",
-		.access = SNDRV_CTL_ELEM_ACCESS_READWRITE |
-			  SNDRV_CTL_ELEM_ACCESS_TLV_READ,
-		.info = zxr_capture_volume_info,
-		.get = zxr_capture_volume_get,
-		.put = zxr_capture_volume_put,
-		.tlv.p = zxr_capture_tlv,
-	}, {
-		.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
-		.name = "Capture Switch",
-		.info = snd_ctl_boolean_mono_info,
-		.get = zxr_capture_switch_get,
-		.put = zxr_capture_switch_put,
-	}, {
-		.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
-		.name = "Rear RCA In Mute Switch",
-		.info = snd_ctl_boolean_mono_info,
-		.get = zxr_line_in_mute_get,
-		.put = zxr_line_in_mute_put,
-	},
-};
-
 static int zxr_add_controls(struct creative_chip *chip)
 {
 	struct snd_kcontrol *gain;
```

---

## 4. Verification performed

All commands ran in temp trees; the live checkout was not touched.

```sh
# build tree: clean 1399292 + patch
rm -rf /tmp/opencode/03g-c7bc
mkdir -p /tmp/opencode/03g-c7bc
git -C /home/darknik/work/zxr-final archive 1399292 | \
    tar -x -C /tmp/opencode/03g-c7bc
cd /tmp/opencode/03g-c7bc
git init -q && git add -A && git commit -qm base
# ... move blocks, add prototypes/macros ...
git diff > /tmp/opencode/03g-c7bc.patch

# independent apply check
rm -rf /tmp/opencode/03g-check
mkdir -p /tmp/opencode/03g-check
git -C /home/darknik/work/zxr-final archive 1399292 | \
    tar -x -C /tmp/opencode/03g-check
cd /tmp/opencode/03g-check
git init -q && git add -A && git commit -qm base
git apply --check /tmp/opencode/03g-c7bc.patch   # rc 0
git apply /tmp/opencode/03g-c7bc.patch
make -s -C /lib/modules/$(uname -r)/build M=$PWD modules   # rc 0
make -s -C /lib/modules/$(uname -r)/build M=$PWD W=1 modules # rc 0
```

Observed:

| Check | Result |
|---|---|
| `git apply --check` | rc 0 |
| module build | rc 0 |
| `snd-hda-codec-creative.ko` | 9,152,472 bytes |
| `W=1` warnings | only `cards/ae/ae9/ae9_core.c:593` pre-existing `-Wformat-truncation` |
| new warnings/errors | none |

`git diff --stat` for the patch:

```text
 cards/z/z_core.c       | 1211 +++++++++++++++++++++++++++++++++++++++++++++++-
 cards/z/zxr/zxr_core.c | 1142 ---------------------------------------------
 2 files changed, 1208 insertions(+), 1145 deletions(-)
```

The large insertion count is the same code with a new header, imports,
macro block and prototype block. No function body was edited; the only
non-move edits are the file header/imports/prototypes and blank-line
normalization where blocks were removed.

---

## 5. ZxR acceptance gate

Not run here (no QEMU/hardware). Because the move is behavior-preserving, the
gate is the existing full ZxR gate, not a new Z test.

### 5.1 Commands

```sh
make -j4
tests/zxr-acceptance.sh --read-only
amixer -c ZxR scontrols > /tmp/after.scontrols
diff -u /tmp/before.scontrols /tmp/after.scontrols      # must be empty
tests/zxr-acceptance.sh --with-hardware --release-pipewire
(cd ../sbc && python3 -m unittest discover -s tests -q)
(cd ../audiomon && python3 -m unittest discover -s tests -q)
```

### 5.2 Baseline / expected result

| Suite | Expected |
|---|---|
| `tests/zxr-acceptance.sh` | 287 PASS / 0 FAIL / 14 SKIP |
| strict suite | 79 PASS / 0 FAIL / 3 SKIP |
| SBC | 612 tests OK |
| AudioMon | 149 tests OK |

Expected kernel log lines are unchanged:

```text
ZxR: main codec confirmed (SSID 0x11020033)
ZxR: DSP ready (ctefx.bin, 0x40004 = 1)
ZxR: ACM headphones configured
```

or, for the other selected output:

```text
ZxR: RCA speakers configured
ZxR: RCA Direct Stereo selected
```

No new `WARNING`, `BUG`, `Oops`, timeout, or `ZxR: output switch ... failed`
lines.

### 5.3 Controls/debugfs invariants

* 83 mixer elements unchanged: 12 core, 19 InFX, 52 OutFX.
* `amixer -c ZxR scontrols` byte-identical to the pre-patch golden list.
* `Master Playback Volume` 0..90 / default 54, `Master Playback Switch`,
  `Output Select` (Headphones/Speakers/Direct Stereo), `Direct Output`
  (Headphones/Speakers), `ACM 600 Ohm Gain`, read-only `Headphone Jack` all
  still present.
* `/sys/kernel/debug/<pci>/` still has exactly `playback_stream_format`,
  `cmd`, `state`, `jack`; `state` keys and DBpro lines unchanged.
* unload/reload 10 times: no BDL/DMA leak, clean dmesg.

### 5.4 Rollback

The patch is one self-contained change:

```sh
git apply -R /tmp/03g-c7bc.patch
make -j4
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative
```

or revert the commit carrying it. No firmware, mixer format or persistent
state changes; Z/Zx/Z SE binding is still refused by the root, so rollback
only affects the ZxR.

---

## 6. Remaining AE fallback / leaks (not fixed by C7b/C7c)

Measured at `1399292` with `git grep -o` (occurrences, not matching lines):

| Leak | Count | Location |
|---|---:|---|
| `creative_is_zxr()` in `cards/common` | 32 | corb/dsp/pcm/creative.h paths |
| `creative_is_zxr()` in `creative_core.c` | 15 | board/probe paths |
| `ZXR_*` names in `cards/common` | 9 | mostly `ZXR_XCAP_*`/PCM names |
| `chip->zxr` in `cards/common` | 1 | `cards/common/pcm.c:750` (`optical_nonaudio`) |
| `creative.h` includes `zxr.h` | 1 | `cards/common/creative.h:30` |
| `struct zxr_state` embedded | 1 | `cards/common/creative.h:572` |
| `chip->zxr` in moved `z_core.c` | 19 (9 fields) | `direct_hp`, `direct_cleanup`, optical, DBpro, line-in, HP gain |
| `ZXR_*` in `z_core.c` | 111 (35 distinct) | macros/aliases above + `ZXR_DBPRO_CAD`/`ZXR_XCAP_*` |
| `ZXR_*` in `z_fx.c` | 465 | FX constants, C9 rename |

Open AE fallback risks are unchanged from 03f:

1. `creative_has()` treats `chip->board == NULL` as the AE branch.
2. Z boards have `.caps = 0`, but `creative_has_op()` is false while `ops`
   is NULL/stub; bring-up/controls/PCM AE fallbacks can still run if a Z
   board is selected before C8 provides ops.
3. `creative_board_z/zx` have no `.ops`; `_zse` stubs return `-EOPNOTSUPP`.
   Root selection still refuses Z/Zx/Z SE.
4. `creative_probe()` assigns `creative_board_ae9` to any non-ZxR, non-AE7
   candidate; C8 must assign a Z board before the refusal is removed.
5. `zxr_ops` still only has `.pcm_init`; C8 owns bringup/controls/debugfs
   hooks.
6. `z_core.c` still reads `chip->zxr` for Direct/DBpro/line-in state; the
   family `struct z_state` already has some duplicate fields. C9 must pick
   one home (`chip->z`), remove `struct zxr_state` from `creative.h`, and
   drop the `zxr.h` include.
7. debugfs `state` still prints DBpro pins/counters and `xcap[]` directly;
   a `state_append` card hook is the target.

C7b/C7c safe properties:

* no change to `creative_core.c`, `cards/common`, board objects, firmware
  or the root Z refusal;
* control registration order is identical (the add functions did not move);
* Direct/600 Ω/DBpro/line-in code remains card-local;
* ZxR remains the only bound card.

---

## 7. Risks / follow-ups

| Item | Risk | Mitigation |
|---|---|---|
| `z_fx.c`/`z_seq.c` still included inside `zxr_core.c` | moved code depends on forward declarations | land C5/C6, then include them from `z_core.c` and drop the prototypes |
| duplicated `ZXR_*` macros in one TU | future macro edits drift | identical lists now; C9 removes the card names |
| `chip->zxr` in `z_core.c` | family file still knows ZxR state | move to `chip->z`, drop `struct zxr_state` |
| debugfs `state` DBpro block | family file prints card data | add `state_append` hook |
| `zxr_line_in_mute_get/put` prototypes in family | card function referenced from family control array | make the line-in entry conditional or hook-driven |
| no hardware run | runtime regressions unproven | run §5 gate before merge |

---

## 8. Reproduce

```sh
cd /home/darknik/work/zxr-final
git archive 1399292 | tar -x -C /tmp/opencode/03g-check
cd /tmp/opencode/03g-check
git init -q && git add -A && git commit -qm base
awk '/^```diff$/{f=1;next} f&&/^```$/{exit} f' \
    /home/darknik/work/zxr-final/docs/dev/reverse/03g-c7bc.md > /tmp/03g-c7bc.patch
git apply --check /tmp/03g-c7bc.patch
git apply /tmp/03g-c7bc.patch
make -s -C /lib/modules/$(uname -r)/build M=$PWD modules
```
