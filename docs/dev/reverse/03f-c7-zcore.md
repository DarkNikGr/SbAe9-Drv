# 03f — C7 core split: ZxR core to `cards/z/z_core.c`

Read-only plan + apply-checkable C7a pilot patch. No live source edits; the
pilot was applied and built in a temporary archive of `1118bff`. No QEMU/VM.

Basis: [05g-next-extraction.md](05g-next-extraction.md) C7, current
`cards/z/zxr/zxr_core.c` (2247 lines), `z_fx.c`, `z_seq.c`,
`z_family.c`, `z.h`, `zxr.h`.

Legend: **[E]** observed, **[D]** derived, **[?]** unverified.

---

## 0. Current state and why the full C7 is not one diff

C3/C4 already moved InFX/OutFX into `cards/z/z_fx.c`; C6 has only started
(`cards/z/z_seq.c` contains the 37-dword type table, not the sequences).
C5 (`z_pcm.c`) has not landed. `zxr_core.c` is still 2247 lines and still
includes `zxr_seq.c` (1742 lines) and `z_fx.c` (1620 lines) in its unity
build.

Therefore **full C7 is blocked on C5/C6**:

* `z_fx.c` calls `zxr_set_output_pin`, `zxr_setup_mic`,
  `zxr_enable_speaker_pins`, `zxr_speaker_mute`, `zxr_log_codec_power`,
  `zxr_monitor_sync`, `zxr_capture_xrun` — all still in `zxr_seq.c`/
  `zxr_core.c`;
* moving the output state machine before those helpers exist would force
  fragile forward declarations or duplicate code;
* moving debugfs state before C5/C6 leaves the card PCM/xcap hooks split.

The safe path is C7a (verbs/volume/master) now, then C7b (jack/routing/
output), C7c (debugfs/controls/monitor/capture), with C5/C6 prerequisites
where noted. C7a is the pilot diff in §4; it is apply-checkable and builds.

---

## 1. Exact C7 groups and line ranges at `1118bff`

All ranges are `cards/z/zxr/zxr_core.c`, 1-based inclusive, from
`ctags --output-format=json --fields=+ne`.

### 1.1 C7a — verbs, volume, master switch (pilot, done)

| Lines | Symbols | Destination | Notes |
|---|---|---|---|
| 81-118 | `zxr_read`, `zxr_write`, `zxr_chip_verb`, `zxr_codec_id` | `z_core.c` | family transport; `codec_id` expected SSID becomes a parameter/descriptor check |
| 258-274 | `zxr_set_dac_volume` | `z_core.c` | DAC NID becomes `d->dac_nids[]` |
| 276-305 | `zxr_set_volume`, `zxr_volume_info`, `zxr_volume_get` | `z_core.c` | ZxR hardcoded 2/3/4 becomes descriptor |
| 307-326 | `zxr_mixer_ready` | `z_core.c` | family |
| 328-360 | `zxr_volume_put` | `z_core.c` | family |
| 362-428 | `zxr_master_volume`, `zxr_master_switch_get/put`, `zxr_master_switch` | `z_core.c` | family |

C7a moves 209 lines into a 229-line `z_core.c` (the difference is the file
header, includes and temporary `ZXR_*` aliases). The pilot patch is in §4.

### 1.2 C7b — jack, validity, bind/unbind, output state machine

| Lines | Symbols | Destination | Card hook |
|---|---|---|---|
| 494-516 | `zxr_jack_sample_locked` | `z_core.c` | jack pin from `d->jack_pin` |
| 519-536 | `zxr_jack_present_locked` | `z_core.c` | same |
| 539-546 | `zxr_route_valid` | `z_core.c` | family |
| 548-556 | `zxr_output_valid` | `z_core.c` | family |
| 559-566 | `zxr_capture_xrun` | `z_core.c` | family |
| 568-579 | `zxr_capture_unprepare` | `z_core.c` | family |
| 590-612 | `creative_zxr_unbind_playback` | `z_core.c` | direct branch via `direct_pin` |
| 614-672 | `creative_zxr_bind_playback` | `z_core.c` | `direct_clock`, `direct_route`, `enable_*_pins` |
| 1062-1096 | `zxr_apply_output` | `z_core.c` | `mute_pins`, `scp`, `outfx_*`, `select_output` |
| 1098-1108 | `zxr_output_info` | `z_core.c` | family |
| 1110-1119 | `zxr_output_get` | `z_core.c` | family |
| 1121-1239 | `zxr_output_put` | `z_core.c` | Direct branch via card |
| 1326-1332 | Output Select kcontrol (`zxr_output`) | `z_core.c` | Direct only if cap |
| 1340-1374 | `zxr_jack_get` | `z_core.c` | card jack show/NID |
| 1376-1382 | `zxr_headphone_jack` | `z_core.c` | registered only with cap |

Stays card: `zxr_direct_pin` 76-79, `zxr_gpio_command`/600 Ω 430-486,
Direct Output control 1242-1324.

### 1.3 C7c — debugfs, monitor, capture controls

| Lines | Symbols | Destination | Card hook |
|---|---|---|---|
| 674-708 | `zxr_playback_stream_format_show` | `z_core.c` | family, CAD/NID from descriptor |
| 725-834 | debugfs cmd (`rxr_dbg_read_verb`, write/read/fops) | `z_core.c` | CAD range from card |
| 838-874 | `zxr_dbg_node`, `zxr_dbg_sd` | `z_core.c` | family |
| 882-987 | `zxr_dbg_state_show` | `z_core.c` + card append | card `state_show` adds pins/DBpro |
| 1047-1060 | `zxr_debugfs_init` | `z_core.c` | family |
| 1392-1444 | monitor switch | `z_core.c` | card monitor cap |
| 1455-1520 | monitor level | `z_core.c` | family scale |
| 1522-1553 | `zxr_add_playback_controls` | `z_core.c` | 600 Ω/Direct only with caps |
| 1659-1716 | mic boost info/get/put | `z_core.c` | `mic_boost_max` from descriptor |
| 1718-1821 | capture volume/update/switch | `z_core.c` | `capture_zero_db/max` from descriptor |
| 1879-1935 | capture control table/add | `z_core.c` | card line-in control conditional |

Stays card: debugfs jack 995-1044, 600 Ω control 1555-1657, DBpro line-in
mute 1838-1875.

### 1.4 Stays ZxR-only (not C7)

| Lines | Symbols |
|---|---|
| 76-79 | `zxr_direct_pin` |
| 126-144 | `zxr_dbpro_present` |
| 154-218 | `creative_zxr_dbpro_ready` |
| 220-256 | `zxr_identify` |
| 430-441 | `zxr_gpio_command` |
| 443-486 | 600 Ω relay/apply/notify, ACM HP active |
| 995-1044 | `zxr_dbg_jack_show` (ACM/rear pins) |
| 1242-1324 | Direct Output control |
| 1555-1657 | 600 Ω control |
| 1838-1875 | DBpro line-in mute |
| 1937-2247 | hold_reset, hda_start, bringup, shutdown, ops/board — **C8**, not C7 |

### 1.5 Macro/forward-declaration split

Top of `zxr_core.c` 13-67 is a mix:

* generic aliases used by family code: `ZXR_MAIN_CAD`, `ZXR_CODEC_ID`,
  `ZXR_VOLUME_MAX/DEFAULT`, capture range, `ZXR_MIC_BOOST_MAX`;
* card-only: `ZXR_ACM_HP_PIN`, `ZXR_REAR_HP_PIN`, `ZXR_FRONT_PIN`,
  `ZXR_DAC/ACM_PIN_DAC/REAR_DAC/DIRECT_DAC`, `ZXR_ADC`, `ZXR_WUH_PIN`,
  `ZXR_JACK_PIN`, `ZXR_GPIO_CTL/HP_GAIN_PIN`, DBpro pin/CAD;
* forward declarations at 570-574 for InFX/outfx/headphone config.

C7 target: move generic aliases/fields to `z.h` or `z_core.c`; keep card
macros in `zxr_core.c` (or `zxr.h`). C7a temporarily duplicates the
identical `ZXR_*` macros in both files so the pure move builds; C7b cleanup
removes the duplicates.

---

## 2. Family API and fields

### 2.1 Descriptor fields needed by `z_core.c`

Add to `struct z_card_desc` (only fields not already present):

```c
u8	dac_nids[3];		/* front, center/HP, rear; ZxR 2/3/4 */
u8	jack_pin;		/* ZxR 0x10 (ACM HP); Z/Zx/Z SE 0x0f [?] */
u8	mic_pin;		/* 0x12 */
u8	adc_nid;		/* 0x07 */
u8	wuh_pin;		/* 0x13 */
u8	capture_zero_db;	/* 0x5a */
u8	capture_max;		/* 0x63 */
u8	mic_boost_max;		/* 3 = +30 dB */
u8	volume_max;		/* 0x5a */
u8	volume_default;		/* 0x36 */
const struct z_core_hooks *core;	/* card callbacks, NULL = none */
```

Existing `main_cad`, `pincfg`, `gpio`, `optical`, `out_pins`,
`dac2port_*`, `calib_delay_us`, `pmr1_*` stay as 4e/C3 defined them.

### 2.2 `struct z_core_hooks` (recommended target)

Use a card-owned hook table instead of `zxr_*` prototypes in family code:

```c
struct z_core_hooks {
	int  (*identify)(struct creative_chip *chip);
	int  (*dbpro_ready)(struct creative_chip *chip);
	u8   (*direct_pin)(struct creative_chip *chip);
	int  (*gpio_command)(struct creative_chip *chip, u16 cmd);
	int  (*headphone_gain_set)(struct creative_chip *chip, bool high);
	bool (*acm_headphones_active)(struct creative_chip *chip);
	int  (*headphone_load_apply)(struct creative_chip *chip);
	void (*headphone_gain_notify)(struct creative_chip *chip,
				      bool was_valid, bool was_high);
	int  (*select_output)(struct creative_chip *chip, bool speakers);
	void (*state_append)(struct seq_file *m, struct creative_chip *chip);
	void (*jack_show)(struct seq_file *m, struct creative_chip *chip);
	int  (*line_in_apply)(struct creative_chip *chip, bool enabled);
};
```

`z_core.c` calls `z_card(chip)->core->...`; card `zxr_core.c` provides
`const struct z_core_hooks zxr_core_hooks`. The C7a pilot uses the simpler
"static prototypes above the include" form because it only moves transport/
volume; C7b/c should switch to the hook table before the card/family split
gets wider.

### 2.3 Call order after C7 (target)

```c
/* cards/z/z_family.c */
#include "z/z.c"          /* 4e data */
#include "z_cards.c"      /* descriptors */
#include "zse/zse.c"      /* Z SE skeleton */
#include "z_core.c"       /* family core; includes z_seq.c and z_fx.c */
#include "zxr/zxr_core.c" /* card hooks, identity, DBpro, Direct/600/RCA */
#include "z/z_route.c"    /* Z route/BAR2/GPIO/PMR1 hooks (C3e) */
```

C7a currently inserts `z_core.c` before `zxr_core.c` without moving
`z_seq.c`/`z_fx.c`; that is correct for the pilot because only
transport/volume moved. Full C7 moves the includes:

```c
/* z_core.c */
#include "z_seq.c"       /* C6 prerequisite */
#include "z_fx.c"        /* C3/C4 already there */
```

and `zxr_core.c` drops its `#include "zxr_seq.c"`/`"z_fx.c"` once C6 is
done. Until then, C7b/c must not include `z_fx.c` from `z_core.c`.

### 2.4 Family/card call map

| Family caller | Card hook |
|---|---|
| `zxr_apply_output` | `select_output`, `mute_pins`, `set_dsp_playback_ref` |
| `creative_zxr_bind/unbind_playback` | `direct_pin`, `direct_clock`, `direct_route`, `enable_*_pins` |
| `zxr_output_put` | Direct state/cap |
| `zxr_jack_get` | `jack_pin` / `jack_show` |
| `zxr_dbg_state_show` | `state_append` |
| `zxr_add_playback_controls` | 600 Ω/Direct control only with caps |
| `zxr_add_controls` | card line-in control, 600 Ω |
| `zxr_identify` caller | `identify` + `dbpro_ready` |

C7 must not add root binding; ZxR remains the only bound card.

---

## 3. C7a pilot patch

The pilot is deliberately small and behavior-preserving:

* new `cards/z/z_core.c` with `zxr_read/write/chip_verb/codec_id`,
  `zxr_set_dac_volume`, `zxr_set_volume`, volume/master controls and
  `zxr_mixer_ready`;
* `z_family.c` includes `z_core.c` before `zxr_core.c`;
* 209 lines deleted from `zxr_core.c` (81-118, 258-428);
* temporary identical `ZXR_*` macros in both files; C7b removes them.

Build/apply results at `1118bff`:

```text
git apply --check   rc=0
make modules        rc=0   (snd-hda-codec-creative.ko ~9.15 MB)
make W=1            rc=0   (only the pre-existing AE-9 format-truncation warning)
```

```diff
diff --git a/cards/z/z_core.c b/cards/z/z_core.c
new file mode 100644
index 0000000..dc8755a
--- /dev/null
+++ b/cards/z/z_core.c
@@ -0,0 +1,229 @@
+// SPDX-License-Identifier: GPL-2.0-or-later
+// Z-family core: verbs, volume and the master switch.
+//
+// C7a pilot slice from cards/z/zxr/zxr_core.c at 1118bff. Card-only
+// identity/DBpro/600-ohm/Direct/RCA code stays in zxr_core.c.
+
+#include <linux/kernel.h>
+#include <sound/hda_verbs.h>
+#include "ca0132_regs.h"
+#include "creative.h"
+
+#define ZXR_MAIN_CAD		Z_MAIN_CAD
+#define ZXR_CODEC_ID		Z_CODEC_ID
+#define ZXR_DAC			0x02
+#define ZXR_ACM_PIN_DAC		0x03
+#define ZXR_REAR_DAC		0x04
+#define ZXR_VOLUME_MAX		0x5a
+#define ZXR_VOLUME_DEFAULT	(ZXR_VOLUME_MAX - 36)
+
+static int zxr_read(struct creative_chip *chip, u8 cad, u8 nid, u16 verb,
+		    u16 value, u32 *response)
+{
+	int err = creative_corb_send_verb_sync(chip,
+				creative_verb(cad, nid, verb, value), response);
+
+	if (err)
+		return err;
+	return *response == U32_MAX ? -EIO : 0;
+}
+
+static int zxr_write(struct creative_chip *chip, u8 nid, u16 verb, u16 val)
+{
+	u32 response;
+
+	return zxr_read(chip, ZXR_MAIN_CAD, nid, verb, val, &response);
+}
+
+static int zxr_chip_verb(struct creative_chip *chip, u16 verb, u8 val)
+{
+	return zxr_write(chip, WIDGET_CHIP_CTRL, verb, val);
+}
+
+static int zxr_codec_id(struct creative_chip *chip, u8 cad, u32 *ssid)
+{
+	u32 vendor;
+	int err;
+
+	err = zxr_read(chip, cad, 0, AC_VERB_PARAMETERS, AC_PAR_VENDOR_ID,
+		       &vendor);
+	if (err || vendor != ZXR_CODEC_ID)
+		return err ?: -ENODEV;
+	err = zxr_read(chip, cad, 0, AC_VERB_PARAMETERS, AC_PAR_SUBSYSTEM_ID,
+		       ssid);
+	if (!err && *ssid)
+		return 0;
+	return zxr_read(chip, cad, 1, AC_VERB_GET_SUBSYSTEM_ID, 0, ssid);
+}
+
+static int zxr_set_dac_volume(struct creative_chip *chip, u8 nid,
+			      const u8 volume[2])
+{
+	u8 mute = chip->z.muted ? AC_AMP_MUTE : 0;
+	int err;
+
+	/*
+	 * Master Playback Switch is the DAC amp mute bit on the two channels,
+	 * not a DSP request: the gain word keeps the stored Master volume so
+	 * unmuting restores the same level without a volume round-trip.
+	 */
+	err = zxr_write(chip, nid, AC_VERB_SET_AMP_GAIN_MUTE,
+			AC_AMP_SET_OUTPUT | AC_AMP_SET_LEFT | mute | volume[0]);
+	return err ?: zxr_write(chip, nid, AC_VERB_SET_AMP_GAIN_MUTE,
+				AC_AMP_SET_OUTPUT | AC_AMP_SET_RIGHT | mute |
+				volume[1]);
+}
+
+static int zxr_set_volume(struct creative_chip *chip, const u8 volume[2])
+{
+	int err;
+
+	/* Front and Center/Sub were already programmed by the stereo path. */
+	err = zxr_set_dac_volume(chip, ZXR_DAC, volume);
+	err = err ?: zxr_set_dac_volume(chip, ZXR_ACM_PIN_DAC, volume);
+	if (err)
+		return err;
+	/* Rear is new with 5.1. A missing/ asleep converter must not break
+	 * the stereo and headphone paths that do not use it.
+	 */
+	err = zxr_set_dac_volume(chip, ZXR_REAR_DAC, volume);
+	if (err)
+		dev_warn_ratelimited(chip->dev,
+				     "ZxR: rear DAC volume not applied (%d)\n", err);
+	return 0;
+}
+
+static const DECLARE_TLV_DB_SCALE(zxr_volume_tlv, -9000, 100, 0);
+
+static int zxr_volume_info(struct snd_kcontrol *kc,
+			   struct snd_ctl_elem_info *info)
+{
+	info->type = SNDRV_CTL_ELEM_TYPE_INTEGER;
+	info->count = 2;
+	info->value.integer.min = 0;
+	info->value.integer.max = ZXR_VOLUME_MAX;
+	return 0;
+}
+
+static int zxr_volume_get(struct snd_kcontrol *kc,
+			  struct snd_ctl_elem_value *value)
+{
+	struct creative_chip *chip = snd_kcontrol_chip(kc);
+
+	mutex_lock(&chip->z.mutex);
+	value->value.integer.value[0] = chip->z.volume[0];
+	value->value.integer.value[1] = chip->z.volume[1];
+	mutex_unlock(&chip->z.mutex);
+	return 0;
+}
+
+static int zxr_mixer_ready(struct creative_chip *chip)
+{
+	if (creative_dead(chip) || READ_ONCE(chip->unloading))
+		return -ENODEV;
+	if (READ_ONCE(chip->suspended) || !READ_ONCE(chip->dsp_done))
+		return -EBUSY;
+	return 0;
+}
+
+static int zxr_volume_put(struct snd_kcontrol *kc,
+			  struct snd_ctl_elem_value *value)
+{
+	struct creative_chip *chip = snd_kcontrol_chip(kc);
+	long left = value->value.integer.value[0];
+	long right = value->value.integer.value[1];
+	u8 volume[2];
+	bool changed;
+	int err;
+
+	if (left < 0 || left > ZXR_VOLUME_MAX ||
+	    right < 0 || right > ZXR_VOLUME_MAX)
+		return -EINVAL;
+	volume[0] = left;
+	volume[1] = right;
+
+	mutex_lock(&chip->z.mutex);
+	err = zxr_mixer_ready(chip);
+	if (err)
+		goto out;
+	changed = memcmp(chip->z.volume, volume, sizeof(volume)) != 0;
+	err = zxr_set_volume(chip, volume);
+	if (err) {
+		/* A failed verb may have left only part of the new level set. */
+		zxr_set_volume(chip, chip->z.volume);
+	} else {
+		memcpy(chip->z.volume, volume, sizeof(volume));
+		err = changed;
+	}
+out:
+	mutex_unlock(&chip->z.mutex);
+	return err;
+}
+
+static const struct snd_kcontrol_new zxr_master_volume = {
+	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
+	.name = "Master Playback Volume",
+	.access = SNDRV_CTL_ELEM_ACCESS_READWRITE | SNDRV_CTL_ELEM_ACCESS_TLV_READ,
+	.info = zxr_volume_info,
+	.get = zxr_volume_get,
+	.put = zxr_volume_put,
+	.tlv.p = zxr_volume_tlv,
+};
+
+/*
+ * Windows has a Master Playback switch next to the volume (the panel's
+ * Mixer page). It is the DAC amp mute, the same SET_AMP_GAIN_MUTE path the
+ * volume uses, not a DSP mute (0x96/0x3a has separate speaker-tune
+ * semantics). The stored volume is never changed, so a route change or a
+ * resume can re-send it and unmuting returns to the same level.
+ */
+static int zxr_master_switch_get(struct snd_kcontrol *kc,
+				 struct snd_ctl_elem_value *value)
+{
+	struct creative_chip *chip = snd_kcontrol_chip(kc);
+
+	mutex_lock(&chip->z.mutex);
+	/* ALSA Playback Switch: 1 = on (unmuted), 0 = off (muted). */
+	value->value.integer.value[0] = !chip->z.muted;
+	mutex_unlock(&chip->z.mutex);
+	return 0;
+}
+
+static int zxr_master_switch_put(struct snd_kcontrol *kc,
+				 struct snd_ctl_elem_value *value)
+{
+	struct creative_chip *chip = snd_kcontrol_chip(kc);
+	bool on = !!value->value.integer.value[0];
+	bool was_muted;
+	bool changed;
+	int err;
+
+	mutex_lock(&chip->z.mutex);
+	err = zxr_mixer_ready(chip);
+	if (err)
+		goto out;
+	was_muted = chip->z.muted;
+	changed = was_muted != !on;
+	chip->z.muted = !on;
+	err = zxr_set_volume(chip, chip->z.volume);
+	if (err) {
+		/* A partial write can leave one DAC muted: put the old state
+		 * back before reporting the failure.
+		 */
+		chip->z.muted = was_muted;
+		zxr_set_volume(chip, chip->z.volume);
+	} else {
+		err = changed;
+	}
+out:
+	mutex_unlock(&chip->z.mutex);
+	return err;
+}
+
+static const struct snd_kcontrol_new zxr_master_switch = {
+	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
+	.name = "Master Playback Switch",
+	.info = snd_ctl_boolean_mono_info,
+	.get = zxr_master_switch_get,
+	.put = zxr_master_switch_put,
+};
diff --git a/cards/z/z_family.c b/cards/z/z_family.c
index 28059e7..bfd9a8b 100644
--- a/cards/z/z_family.c
+++ b/cards/z/z_family.c
@@ -6,5 +6,6 @@
 #include "z_cards.c"
 #include "zse/zse.c"
 #include "z_seq.c"
+#include "z_core.c"
 #include "zxr/zxr_core.c"
 #include "z/z_route.c"
diff --git a/cards/z/zxr/zxr_core.c b/cards/z/zxr/zxr_core.c
index e7f0d2d..42e819c 100644
--- a/cards/z/zxr/zxr_core.c
+++ b/cards/z/zxr/zxr_core.c
@@ -78,44 +78,6 @@ static u8 zxr_direct_pin(struct creative_chip *chip)
 	return chip->zxr.direct_hp ? ZXR_ACM_HP_PIN : ZXR_FRONT_PIN;
 }
 
-static int zxr_read(struct creative_chip *chip, u8 cad, u8 nid, u16 verb,
-		    u16 value, u32 *response)
-{
-	int err = creative_corb_send_verb_sync(chip,
-				creative_verb(cad, nid, verb, value), response);
-
-	if (err)
-		return err;
-	return *response == U32_MAX ? -EIO : 0;
-}
-
-static int zxr_write(struct creative_chip *chip, u8 nid, u16 verb, u16 val)
-{
-	u32 response;
-
-	return zxr_read(chip, ZXR_MAIN_CAD, nid, verb, val, &response);
-}
-
-static int zxr_chip_verb(struct creative_chip *chip, u16 verb, u8 val)
-{
-	return zxr_write(chip, WIDGET_CHIP_CTRL, verb, val);
-}
-
-static int zxr_codec_id(struct creative_chip *chip, u8 cad, u32 *ssid)
-{
-	u32 vendor;
-	int err;
-
-	err = zxr_read(chip, cad, 0, AC_VERB_PARAMETERS, AC_PAR_VENDOR_ID,
-		       &vendor);
-	if (err || vendor != ZXR_CODEC_ID)
-		return err ?: -ENODEV;
-	err = zxr_read(chip, cad, 0, AC_VERB_PARAMETERS, AC_PAR_SUBSYSTEM_ID,
-		       ssid);
-	if (!err && *ssid)
-		return 0;
-	return zxr_read(chip, cad, 1, AC_VERB_GET_SUBSYSTEM_ID, 0, ssid);
-}
 
 /*
  * Is the DBpro on the HDA link? STATESTS keeps a bit for every codec the
@@ -255,177 +217,6 @@ static int zxr_identify(struct creative_chip *chip)
 	return 0;
 }
 
-static int zxr_set_dac_volume(struct creative_chip *chip, u8 nid,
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
-	err = zxr_write(chip, nid, AC_VERB_SET_AMP_GAIN_MUTE,
-			AC_AMP_SET_OUTPUT | AC_AMP_SET_LEFT | mute | volume[0]);
-	return err ?: zxr_write(chip, nid, AC_VERB_SET_AMP_GAIN_MUTE,
-				AC_AMP_SET_OUTPUT | AC_AMP_SET_RIGHT | mute |
-				volume[1]);
-}
-
-static int zxr_set_volume(struct creative_chip *chip, const u8 volume[2])
-{
-	int err;
-
-	/* Front and Center/Sub were already programmed by the stereo path. */
-	err = zxr_set_dac_volume(chip, ZXR_DAC, volume);
-	err = err ?: zxr_set_dac_volume(chip, ZXR_ACM_PIN_DAC, volume);
-	if (err)
-		return err;
-	/* Rear is new with 5.1. A missing/ asleep converter must not break
-	 * the stereo and headphone paths that do not use it.
-	 */
-	err = zxr_set_dac_volume(chip, ZXR_REAR_DAC, volume);
-	if (err)
-		dev_warn_ratelimited(chip->dev,
-				     "ZxR: rear DAC volume not applied (%d)\n", err);
-	return 0;
-}
-
-static const DECLARE_TLV_DB_SCALE(zxr_volume_tlv, -9000, 100, 0);
-
-static int zxr_volume_info(struct snd_kcontrol *kc,
-			   struct snd_ctl_elem_info *info)
-{
-	info->type = SNDRV_CTL_ELEM_TYPE_INTEGER;
-	info->count = 2;
-	info->value.integer.min = 0;
-	info->value.integer.max = ZXR_VOLUME_MAX;
-	return 0;
-}
-
-static int zxr_volume_get(struct snd_kcontrol *kc,
-			  struct snd_ctl_elem_value *value)
-{
-	struct creative_chip *chip = snd_kcontrol_chip(kc);
-
-	mutex_lock(&chip->z.mutex);
-	value->value.integer.value[0] = chip->z.volume[0];
-	value->value.integer.value[1] = chip->z.volume[1];
-	mutex_unlock(&chip->z.mutex);
-	return 0;
-}
-
-static int zxr_mixer_ready(struct creative_chip *chip)
-{
-	if (creative_dead(chip) || READ_ONCE(chip->unloading))
-		return -ENODEV;
-	if (READ_ONCE(chip->suspended) || !READ_ONCE(chip->dsp_done))
-		return -EBUSY;
-	return 0;
-}
-
-static int zxr_volume_put(struct snd_kcontrol *kc,
-			  struct snd_ctl_elem_value *value)
-{
-	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	long left = value->value.integer.value[0];
-	long right = value->value.integer.value[1];
-	u8 volume[2];
-	bool changed;
-	int err;
-
-	if (left < 0 || left > ZXR_VOLUME_MAX ||
-	    right < 0 || right > ZXR_VOLUME_MAX)
-		return -EINVAL;
-	volume[0] = left;
-	volume[1] = right;
-
-	mutex_lock(&chip->z.mutex);
-	err = zxr_mixer_ready(chip);
-	if (err)
-		goto out;
-	changed = memcmp(chip->z.volume, volume, sizeof(volume)) != 0;
-	err = zxr_set_volume(chip, volume);
-	if (err) {
-		/* A failed verb may have left only part of the new level set. */
-		zxr_set_volume(chip, chip->z.volume);
-	} else {
-		memcpy(chip->z.volume, volume, sizeof(volume));
-		err = changed;
-	}
-out:
-	mutex_unlock(&chip->z.mutex);
-	return err;
-}
-
-static const struct snd_kcontrol_new zxr_master_volume = {
-	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
-	.name = "Master Playback Volume",
-	.access = SNDRV_CTL_ELEM_ACCESS_READWRITE | SNDRV_CTL_ELEM_ACCESS_TLV_READ,
-	.info = zxr_volume_info,
-	.get = zxr_volume_get,
-	.put = zxr_volume_put,
-	.tlv.p = zxr_volume_tlv,
-};
-
-/*
- * Windows has a Master Playback switch next to the volume (the panel's
- * Mixer page). It is the DAC amp mute, the same SET_AMP_GAIN_MUTE path the
- * volume uses, not a DSP mute (0x96/0x3a has separate speaker-tune
- * semantics). The stored volume is never changed, so a route change or a
- * resume can re-send it and unmuting returns to the same level.
- */
-static int zxr_master_switch_get(struct snd_kcontrol *kc,
-				 struct snd_ctl_elem_value *value)
-{
-	struct creative_chip *chip = snd_kcontrol_chip(kc);
-
-	mutex_lock(&chip->z.mutex);
-	/* ALSA Playback Switch: 1 = on (unmuted), 0 = off (muted). */
-	value->value.integer.value[0] = !chip->z.muted;
-	mutex_unlock(&chip->z.mutex);
-	return 0;
-}
-
-static int zxr_master_switch_put(struct snd_kcontrol *kc,
-				 struct snd_ctl_elem_value *value)
-{
-	struct creative_chip *chip = snd_kcontrol_chip(kc);
-	bool on = !!value->value.integer.value[0];
-	bool was_muted;
-	bool changed;
-	int err;
-
-	mutex_lock(&chip->z.mutex);
-	err = zxr_mixer_ready(chip);
-	if (err)
-		goto out;
-	was_muted = chip->z.muted;
-	changed = was_muted != !on;
-	chip->z.muted = !on;
-	err = zxr_set_volume(chip, chip->z.volume);
-	if (err) {
-		/* A partial write can leave one DAC muted: put the old state
-		 * back before reporting the failure.
-		 */
-		chip->z.muted = was_muted;
-		zxr_set_volume(chip, chip->z.volume);
-	} else {
-		err = changed;
-	}
-out:
-	mutex_unlock(&chip->z.mutex);
-	return err;
-}
-
-static const struct snd_kcontrol_new zxr_master_switch = {
-	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
-	.name = "Master Playback Switch",
-	.info = snd_ctl_boolean_mono_info,
-	.get = zxr_master_switch_get,
-	.put = zxr_master_switch_put,
-};
 
 static int zxr_gpio_command(struct creative_chip *chip, u16 command)
 {
```

---

## 4. Build + ZxR acceptance gate

C7a is behavior-preserving, so the gate is the full ZxR gate, not a new
Z test. Run it from a clean `1118bff` + C7a:

```sh
make -j4
tests/zxr-acceptance.sh --read-only
amixer -c ZxR scontrols > /tmp/after.scontrols
diff -u /tmp/before.scontrols /tmp/after.scontrols   # must be empty
tests/zxr-acceptance.sh --with-hardware --release-pipewire
cd ../sbc && python3 -m unittest discover -s tests -q
cd ../audiomon && python3 -m unittest discover -s tests -q
```

### 4.1 Expected logs

Unchanged from the pre-C7 baseline:

```text
ZxR: main codec confirmed (SSID 0x11020033)
ZxR: DSP ready (ctefx.bin, 0x40004 = 1)
ZxR: ACM headphones configured, microphone configured
```

(or `RCA speakers configured` / `RCA Direct Stereo selected`, depending on
the output). No new `WARNING`, `BUG`, `Oops`, or `timeout` lines.

### 4.2 Expected controls/debugfs

* 83 mixer elements: 12 core, 19 InFX, 52 OutFX (28 effect/global +
  24 speaker tuning). `amixer -c ZxR scontrols` byte-identical to the
  pre-C7 golden list.
* `Master Playback Volume` range 0..90, default 54; `Master Playback
  Switch` on; `Output Select` 3 items; `Direct Output` 2 items;
  `ACM 600 Ohm Gain` present; `Headphone Jack` read-only.
* existing debugfs state unchanged (codec, pins, route, DBpro, jack);
  no missing/extra keys.
* no BDL/DMA leak: unload/reload 10 times, `lspci -vv`/dmesg clean.

### 4.3 Acceptance baseline

Use the current documented baseline:

* `tests/zxr-acceptance.sh`: **287 PASS / 0 FAIL / 14 SKIP**;
* strict suite: **79 PASS / 0 FAIL / 3 SKIP**;
* SBC: **612 tests OK**; AudioMon: **149 tests OK**.

A failure in C7a means the pure move changed a symbol/order; revert it, do
not chase it inside C7b.

### 4.4 Rollback

C7a is one self-contained commit:

```sh
git revert <c7a-commit>
make -j4 && sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative
```

No persistent state, firmware, or mixer format changes. The Z path is still
refused, so rollback only affects the ZxR.

---

## 5. Remaining AE fallback / leaks (not fixed by C7)

At `1118bff`, measured with `grep -RIn`:

| Area | Count | Notes |
|---|---:|---|
| `creative_is_zxr()` in `cards/common` | 32 | corb/dsp/pcm/creative.h |
| `creative_is_zxr()` in root | 18 | `creative_core.c` board/probe paths |
| `ZXR_*` symbols in `cards/common` | 9 | mostly `ZXR_XCAP_*`/PCM names |
| `chip->zxr` in `cards/common` | 1 | `pcm.c:750` `optical_nonaudio` |
| `creative.h` includes `zxr.h` | 1 | `creative.h:30`; embeds `struct zxr_state` at `:577` |

These belong to **C9**, not C7. C7 must not pretend the family is generic
while these remain.

AE fallback risks still open:

1. `creative_has()` returns true when `chip->board == NULL`
   (`creative_board.h`), so any path before board selection takes the AE
   branch.
2. Z boards have `.caps = 0`, which is correct, but `creative_has_op()`
   is false while `ops` is NULL/stub. `creative_hw_bringup_retry()`,
   `ae_controls_add()` and the PCM init AE fallback can run if a Z board is
   selected before C8 provides ops.
3. `creative_board_z`/`_zx` have no `.ops`; `_zse` has stubs returning
   `-EOPNOTSUPP`. Root selection still refuses Z/Zx/Z SE, so this is latent.
4. `creative_probe()` assigns `creative_board_ae9` for any non-ZxR,
   non-AE7 candidate; Z is refused before that today, but C8 must not
   remove the refusal before assigning a Z board.
5. `zxr_ops` still has only `.pcm_init`; C7 does not add bringup/
   controls/debugfs hooks. C8 owns that.
6. `zxr_core.c` still names ZxR in logs and binds `creative_board_zxr`
   with `.z = &z_cards[5]`; C7a does not change the board object.

C7a safe properties:

* it does not touch `creative_core.c`, `cards/common`, or the board objects;
* it moves only family transport/volume/master code;
* Z is still refused by the root;
* the ZxR controls and debugfs state are unchanged.

---

## 6. Risks / open items for C7b/C7c

| Item | Risk | Mitigation |
|---|---|---|
| `z_fx.c` still included inside `zxr_core.c` | C7b calls outfx helpers before they exist | land C6 first, then include z_fx from z_core |
| `zxr_set_output_pin`/`zxr_setup_mic` still in zxr_seq | output/monitor split breaks | C6 family sequence move first |
| DAC NIDs hardcoded 2/3/4 | Z/Zx may differ | add `dac_nids[3]`; verify with 03b/CA617 |
| Jack pin `0x10` ZxR vs `0x0f` Z | wrong jack state | descriptor `jack_pin`; capture |
| debugfs `state_show` mixed | duplicate/missing keys | card `state_append` hook |
| 600 Ω/Direct controls | AE/ZxR-only | cap-gated registration |
| Z refusal | C7 alone cannot bind Z | keep root refusal until C8/C9 |

---

## 7. C7b/C7c execution order

1. **C7b-1:** move jack/validity/capture xrun (494-579) + prototypes; build
   + Gate A.
2. **C7b-2:** move bind/unbind + output state machine (590-672,
   1062-1239) and card `select_output`/`direct_pin` hooks; Gate B.
3. **C7b-3:** move Output Select/jack controls (1315-1382); Gate B.
4. **C7c-1:** debugfs (674-987, 1047-1060) with card `state_append`;
   Gate A + debugfs diff.
5. **C7c-2:** monitor + playback control add (1392-1553); Gate B.
6. **C7c-3:** mic/capture controls (1659-1935); Gate B.

After each: `make -j4`, Gate A, then Gate B; `amixer`/debugfs diff; no new
warnings. C8 (bring-up/board ops) follows, then C9
(`creative_is_zxr`/`ZXR_*` removal).

---

## 8. Reproduce

```sh
# pre-C7 line map
ctags --output-format=json --fields=+ne -o - cards/z/zxr/zxr_core.c |
  python3 -c 'import sys,json
for l in sys.stdin:
 o=json.loads(l)
 if o.get("kind") in ("function","variable"):
  print(o["line"], o.get("end"), o["name"])'

# C7a pilot
git archive 1118bff | tar -x -C /tmp/opencode/03f-c7a
cd /tmp/opencode/03f-c7a
git apply /tmp/opencode/03f-c7a.patch
make -s -C /lib/modules/$(uname -r)/build M=$PWD modules
```

The C7b/c line ranges in §1 are the pre-C7a map; after applying C7a,
regenerate with ctags (209 lines were removed, so later ranges shift).
