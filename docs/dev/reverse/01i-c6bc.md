# 01i — C6b/C6c: remaining sequence split

Workstream 1i. Follow-up to [01h](01h-c6-zseq.md). Baseline: `279c109`
**plus the applied C6a working-tree change** from 01h (the source tree has
that change uncommitted; it was not made by this workstream). C6b1 stacks on
C6a. **No source edits**, no QEMU.

C6b1 is apply-checkable and built here: it moves the pin-free SCP/monitor and
InFX-enable groups into `cards/z/z_seq.c`, which also removes the last
`creative_is_zxr()` from `zxr_seq.c`. C6b2/C6c remain a plan because
capture/mic/WUH/routes and `prepare_codec` still use ZxR pin/stream constants
and call the card output/Direct/DBpro/PMR1 helpers; they need the
`z_seq_hw`/`z_seq_ops` API first.

`git apply --check /tmp/c6b1.patch` on the current C6a working tree:
**clean**. It requires C6a: against a clean `279c109` the `z_seq.c` hunk does
not apply (the `zxr_seq.c` hunks offset by 157 lines).
Built in a `/tmp` copy (`patch -p1` + `make ... modules -j4`): **exit 0,
0 warnings**.

---

## 1. C6b1 patch (apply-checkable)

Prerequisite: apply 01h C6a first. Moves from `zxr_seq.c` into `z_seq.c`, before the final
`#include "zxr/zxr_seq.c"`:

| current lines | group |
|---|---|
| 524-530 | `zxr_stream` |
| 531-558 | `zxr_scp` |
| 559-625 | monitor value/write/apply/sync, `creative_zxr_monitor_sync` |
| 635-644 | `zxr_effect_scp` |
| 645-670 | `zxr_speaker_mute` |
| 1069-1119 | `zxr_read_infx_status`, `zxr_enable_infx` |

The only `creative_is_zxr()` (in `creative_zxr_monitor_sync`) becomes the
family gate `chip->board->family == CREATIVE_FAMILY_Z`. `ZXR_MONITOR_OFF`
becomes `Z_MONITOR_OFF`; the two `ZXR_SR_16` values in InFX enable become
`0x04` with a comment. The remaining `ZXR_DIRECT` is the family enum from
`z.h` (naming only).

```diff
--- a/cards/z/z_seq.c
+++ b/cards/z/z_seq.c
@@ -352,4 +352,202 @@
 	return 0;
 }
 
+static int zxr_stream(struct creative_chip *chip, u8 id, bool on)
+{
+	int err = zxr_param(chip, CONTROL_PARAM_STREAM_ID, id);
+
+	return err ?: zxr_param(chip, CONTROL_PARAM_STREAM_CONTROL, on);
+}
+
+static int zxr_scp(struct creative_chip *chip, u8 module, u8 request, u32 value)
+{
+	u32 hdr = module | (0x20 << 8) | (request << 17) | BIT(27);
+
+	return creative_dsp_scp_send(chip, hdr, &value, 1);
+}
+
+/*
+ * Mic monitoring. Module 0x37 requests 8 and 0x10 are the DSP's two internal
+ * input-to-output loopbacks. They are off at 1.0 (upstream's
+ * sbz_setup_defaults() writes both to FLOAT_ONE, "Sets internal input
+ * loopback to off, used to have a switch to enable input loopback, but turned
+ * out to be way too buggy"), so writing 0 mixes the captured mic into the
+ * DSP output with no host round trip. The selected output's pin alone decides
+ * whether that reaches the ACM headphones or the front RCA speakers: the
+ * other pin is muted by zxr_mute_pins() on every output change.
+ *
+ * Windows has a "Mic Monitoring Volume" slider next to the switch (BAML
+ * sldrMicMonitoring / "Mic Monitoring Volume"). It is not a DSP parameter:
+ * the panel drives the Windows endpoint monitor control
+ * (CSCTSetMasterVolumeForTheOutputVolumeOfAudioInputEndpoint). Only the 0 /
+ * 1.0 endpoints of the DSP loopback are proven, so the ALSA level scales the
+ * proven full-mix value linearly: 100% keeps 0 (the current behaviour),
+ * 0% sends 1.0 (off), and the switch still decides whether a value is sent.
+ *
+ * Keep both requests together: they are the two loopback paths of the same
+ * switch, and a half-applied pair is muted again on any error.
+ */
+#define Z_MONITOR_OFF	0x3f800000	/* FLOAT_ONE: loopback off */
+
+static u32 zxr_monitor_value(const struct creative_chip *chip)
+{
+	if (chip->z.monitor_level >= 100)
+		return 0;
+	return fx_f32(100 - chip->z.monitor_level, 100);
+}
+
+static int zxr_monitor_write(struct creative_chip *chip, bool active)
+{
+	u32 value = active ? zxr_monitor_value(chip) : Z_MONITOR_OFF;
+	int err;
+
+	err = zxr_scp(chip, 0x37, 0x08, value);
+	return err ?: zxr_scp(chip, 0x37, 0x10, value);
+}
+
+/* Under zxr_mutex. Direct Stereo bypasses the DSP, so it never monitors. */
+static int zxr_monitor_apply(struct creative_chip *chip, bool requested)
+{
+	bool active;
+	int err;
+
+	lockdep_assert_held(&chip->z.mutex);
+	if (!READ_ONCE(chip->dsp_done))
+		return -EBUSY;
+	active = requested && chip->z.output != ZXR_DIRECT;
+	err = zxr_monitor_write(chip, active);
+	if (err) {
+		/* Do not leave one of the pair on after a failed set. */
+		zxr_monitor_write(chip, false);
+		chip->z.monitor_active = false;
+		return err;
+	}
+	chip->z.monitor_active = active;
+	return 0;
+}
+
+/*
+ * Push the requested switch state into the DSP, and keep the ALSA control
+ * honest if a transport error makes that impossible. Called after capture
+ * start/stop, output changes and resume: each may rebuild the mic or output
+ * route around the loopback words.
+ */
+static void zxr_monitor_sync(struct creative_chip *chip)
+{
+	int err;
+
+	lockdep_assert_held(&chip->z.mutex);
+	if (!READ_ONCE(chip->dsp_done) ||
+	    (!chip->z.monitor && !chip->z.monitor_active))
+		return;
+	err = zxr_monitor_apply(chip, chip->z.monitor);
+	if (!err)
+		return;
+	dev_warn_ratelimited(chip->dev,
+			     "ZxR: mic monitor update failed (%d); switch off\n",
+			     err);
+	chip->z.monitor = false;
+	chip->z.monitor_active = false;
+	if (chip->z.monitor_ctl)
+		snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE,
+			       &chip->z.monitor_ctl->id);
+}
+
+/* For the ZxR PCM close path, which does not hold zxr_mutex. */
+void creative_zxr_monitor_sync(struct creative_chip *chip)
+{
+	if (!chip->board || chip->board->family != CREATIVE_FAMILY_Z)
+		return;
+	mutex_lock(&chip->z.mutex);
+	zxr_monitor_sync(chip);
+	mutex_unlock(&chip->z.mutex);
+}
+
+static int zxr_effect_scp(struct creative_chip *chip, u8 module, u8 request,
+			  u32 value)
+{
+	int err = zxr_scp(chip, module, request, value);
+
+	/* Space the effects writes as Windows does to avoid filling the queue. */
+	usleep_range(2000, 3000);
+	return err;
+}
+
+static int zxr_speaker_mute(struct creative_chip *chip, bool muted)
+{
+	u32 target = muted ? 0x3f800000 : 0;
+	u32 mute = U32_MAX;
+	int attempt, err;
+
+	lockdep_assert_held(&chip->z.mutex);
+	/* Verify the DSP applied the requested state before changing the layout. */
+	for (attempt = 0; attempt < 3; attempt++) {
+		if (attempt)
+			usleep_range(10000, 11000);
+		err = zxr_effect_scp(chip, 0x96, 0x3a, target);
+		err = err ?: creative_dsp_out_mute_get(chip, &mute);
+		if (err)
+			goto failed;
+		if (mute == target)
+			return 0;
+	}
+	err = -EIO;
+failed:
+	dev_warn_ratelimited(chip->dev,
+			     "ZxR: RCA DSP mute %#x not confirmed (%d, read %#x)\n",
+			     target, err, mute);
+	return err;
+}
+
+static void zxr_read_infx_status(struct creative_chip *chip, u32 value)
+{
+	const u32 status_get = 0x80 | (0x20 << 8) | BIT(16) |
+			       (0x3d << 17) | BIT(27);
+	unsigned int announcements = atomic_read(&chip->scp_unsol);
+	unsigned long start = jiffies;
+	int err;
+
+	err = creative_dsp_scp_send(chip, status_get, &value, 1);
+	if (err) {
+		dev_warn_ratelimited(chip->dev,
+				     "ZxR: InFX status 0x80/0x3d read failed (%d)\n",
+				     err);
+		return;
+	}
+	dev_info_ratelimited(chip->dev,
+			     "ZxR: InFX status 0x80/0x3d read in %u ms (%u DSP announcements)\n",
+			     jiffies_to_msecs(jiffies - start),
+			     atomic_read(&chip->scp_unsol) - announcements);
+}
+
+static int zxr_enable_infx(struct creative_chip *chip, bool focus, bool restart)
+{
+	const u32 enabled = 0x3f800000;
+	int err;
+
+	/* Focus selects the two-channel voice route observed on the ZxR. */
+	err = zxr_stream(chip, 0x03, false);
+	err = err ?: zxr_stream(chip, 0x04, false);
+	if (restart) {
+		/* Windows stops the voice processor when changing the mic mode. */
+		err = err ?: zxr_param(chip, CONTROL_PARAM_VIP_SOURCE, 0);
+		err = err ?: zxr_scp(chip, 0x80, 0x05, 0);
+		if (!err)
+			zxr_read_infx_status(chip, 0);
+	}
+	err = err ?: zxr_rate(chip, 0x03, 0x04); /* MICIN1, SR 16 kHz */
+	err = err ?: zxr_rate(chip, 0x0c, 0x04); /* MICOUT1, SR 16 kHz */
+	err = err ?: zxr_scp(chip, 0x80, 0x00, focus ? 0x40000000 : enabled);
+	err = err ?: zxr_scp(chip, 0x80, 0x05, enabled);
+	if (!err)
+		zxr_read_infx_status(chip, enabled);
+	err = err ?: zxr_param(chip, CONTROL_PARAM_VIP_SOURCE, 1);
+	if (err)
+		return err;
+
+	msleep(60);
+	err = zxr_stream(chip, 0x03, true);
+	return err ?: zxr_stream(chip, 0x04, true);
+}
+
 #include "zxr/zxr_seq.c"
--- a/cards/z/zxr/zxr_seq.c
+++ b/cards/z/zxr/zxr_seq.c
@@ -521,153 +521,6 @@
 	return err ?: zxr_set_clocks(chip);
 }
 
-static int zxr_stream(struct creative_chip *chip, u8 id, bool on)
-{
-	int err = zxr_param(chip, CONTROL_PARAM_STREAM_ID, id);
-
-	return err ?: zxr_param(chip, CONTROL_PARAM_STREAM_CONTROL, on);
-}
-
-static int zxr_scp(struct creative_chip *chip, u8 module, u8 request, u32 value)
-{
-	u32 hdr = module | (0x20 << 8) | (request << 17) | BIT(27);
-
-	return creative_dsp_scp_send(chip, hdr, &value, 1);
-}
-
-/*
- * Mic monitoring. Module 0x37 requests 8 and 0x10 are the DSP's two internal
- * input-to-output loopbacks. They are off at 1.0 (upstream's
- * sbz_setup_defaults() writes both to FLOAT_ONE, "Sets internal input
- * loopback to off, used to have a switch to enable input loopback, but turned
- * out to be way too buggy"), so writing 0 mixes the captured mic into the
- * DSP output with no host round trip. The selected output's pin alone decides
- * whether that reaches the ACM headphones or the front RCA speakers: the
- * other pin is muted by zxr_mute_pins() on every output change.
- *
- * Windows has a "Mic Monitoring Volume" slider next to the switch (BAML
- * sldrMicMonitoring / "Mic Monitoring Volume"). It is not a DSP parameter:
- * the panel drives the Windows endpoint monitor control
- * (CSCTSetMasterVolumeForTheOutputVolumeOfAudioInputEndpoint). Only the 0 /
- * 1.0 endpoints of the DSP loopback are proven, so the ALSA level scales the
- * proven full-mix value linearly: 100% keeps 0 (the current behaviour),
- * 0% sends 1.0 (off), and the switch still decides whether a value is sent.
- *
- * Keep both requests together: they are the two loopback paths of the same
- * switch, and a half-applied pair is muted again on any error.
- */
-#define ZXR_MONITOR_OFF	0x3f800000	/* FLOAT_ONE: loopback off */
-
-static u32 zxr_monitor_value(const struct creative_chip *chip)
-{
-	if (chip->z.monitor_level >= 100)
-		return 0;
-	return fx_f32(100 - chip->z.monitor_level, 100);
-}
-
-static int zxr_monitor_write(struct creative_chip *chip, bool active)
-{
-	u32 value = active ? zxr_monitor_value(chip) : ZXR_MONITOR_OFF;
-	int err;
-
-	err = zxr_scp(chip, 0x37, 0x08, value);
-	return err ?: zxr_scp(chip, 0x37, 0x10, value);
-}
-
-/* Under zxr_mutex. Direct Stereo bypasses the DSP, so it never monitors. */
-static int zxr_monitor_apply(struct creative_chip *chip, bool requested)
-{
-	bool active;
-	int err;
-
-	lockdep_assert_held(&chip->z.mutex);
-	if (!READ_ONCE(chip->dsp_done))
-		return -EBUSY;
-	active = requested && chip->z.output != ZXR_DIRECT;
-	err = zxr_monitor_write(chip, active);
-	if (err) {
-		/* Do not leave one of the pair on after a failed set. */
-		zxr_monitor_write(chip, false);
-		chip->z.monitor_active = false;
-		return err;
-	}
-	chip->z.monitor_active = active;
-	return 0;
-}
-
-/*
- * Push the requested switch state into the DSP, and keep the ALSA control
- * honest if a transport error makes that impossible. Called after capture
- * start/stop, output changes and resume: each may rebuild the mic or output
- * route around the loopback words.
- */
-static void zxr_monitor_sync(struct creative_chip *chip)
-{
-	int err;
-
-	lockdep_assert_held(&chip->z.mutex);
-	if (!READ_ONCE(chip->dsp_done) ||
-	    (!chip->z.monitor && !chip->z.monitor_active))
-		return;
-	err = zxr_monitor_apply(chip, chip->z.monitor);
-	if (!err)
-		return;
-	dev_warn_ratelimited(chip->dev,
-			     "ZxR: mic monitor update failed (%d); switch off\n",
-			     err);
-	chip->z.monitor = false;
-	chip->z.monitor_active = false;
-	if (chip->z.monitor_ctl)
-		snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE,
-			       &chip->z.monitor_ctl->id);
-}
-
-/* For the ZxR PCM close path, which does not hold zxr_mutex. */
-void creative_zxr_monitor_sync(struct creative_chip *chip)
-{
-	if (!creative_is_zxr(chip))
-		return;
-	mutex_lock(&chip->z.mutex);
-	zxr_monitor_sync(chip);
-	mutex_unlock(&chip->z.mutex);
-}
-
-static int zxr_effect_scp(struct creative_chip *chip, u8 module, u8 request,
-			  u32 value)
-{
-	int err = zxr_scp(chip, module, request, value);
-
-	/* Space the effects writes as Windows does to avoid filling the queue. */
-	usleep_range(2000, 3000);
-	return err;
-}
-
-static int zxr_speaker_mute(struct creative_chip *chip, bool muted)
-{
-	u32 target = muted ? 0x3f800000 : 0;
-	u32 mute = U32_MAX;
-	int attempt, err;
-
-	lockdep_assert_held(&chip->z.mutex);
-	/* Verify the DSP applied the requested state before changing the layout. */
-	for (attempt = 0; attempt < 3; attempt++) {
-		if (attempt)
-			usleep_range(10000, 11000);
-		err = zxr_effect_scp(chip, 0x96, 0x3a, target);
-		err = err ?: creative_dsp_out_mute_get(chip, &mute);
-		if (err)
-			goto failed;
-		if (mute == target)
-			return 0;
-	}
-	err = -EIO;
-failed:
-	dev_warn_ratelimited(chip->dev,
-			     "ZxR: RCA DSP mute %#x not confirmed (%d, read %#x)\n",
-			     target, err, mute);
-	return err;
-}
-
 int creative_zxr_prepare_wuh(struct creative_chip *chip)
 {
 	int err;
@@ -1066,57 +919,6 @@
 }
 
 /* Keep the Windows status read at each voice processor transition. */
-static void zxr_read_infx_status(struct creative_chip *chip, u32 value)
-{
-	const u32 status_get = 0x80 | (0x20 << 8) | BIT(16) |
-			       (0x3d << 17) | BIT(27);
-	unsigned int announcements = atomic_read(&chip->scp_unsol);
-	unsigned long start = jiffies;
-	int err;
-
-	err = creative_dsp_scp_send(chip, status_get, &value, 1);
-	if (err) {
-		dev_warn_ratelimited(chip->dev,
-				     "ZxR: InFX status 0x80/0x3d read failed (%d)\n",
-				     err);
-		return;
-	}
-	dev_info_ratelimited(chip->dev,
-			     "ZxR: InFX status 0x80/0x3d read in %u ms (%u DSP announcements)\n",
-			     jiffies_to_msecs(jiffies - start),
-			     atomic_read(&chip->scp_unsol) - announcements);
-}
-
-static int zxr_enable_infx(struct creative_chip *chip, bool focus, bool restart)
-{
-	const u32 enabled = 0x3f800000;
-	int err;
-
-	/* Focus selects the two-channel voice route observed on the ZxR. */
-	err = zxr_stream(chip, 0x03, false);
-	err = err ?: zxr_stream(chip, 0x04, false);
-	if (restart) {
-		/* Windows stops the voice processor when changing the mic mode. */
-		err = err ?: zxr_param(chip, CONTROL_PARAM_VIP_SOURCE, 0);
-		err = err ?: zxr_scp(chip, 0x80, 0x05, 0);
-		if (!err)
-			zxr_read_infx_status(chip, 0);
-	}
-	err = err ?: zxr_rate(chip, 0x03, ZXR_SR_16); /* MICIN1 */
-	err = err ?: zxr_rate(chip, 0x0c, ZXR_SR_16); /* MICOUT1 */
-	err = err ?: zxr_scp(chip, 0x80, 0x00, focus ? 0x40000000 : enabled);
-	err = err ?: zxr_scp(chip, 0x80, 0x05, enabled);
-	if (!err)
-		zxr_read_infx_status(chip, enabled);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_VIP_SOURCE, 1);
-	if (err)
-		return err;
-
-	msleep(60);
-	err = zxr_stream(chip, 0x03, true);
-	return err ?: zxr_stream(chip, 0x04, true);
-}
-
 static int zxr_setup_headphones(struct creative_chip *chip)
 {
 	bool was_valid = chip->zxr.hp_gain_valid;
```

Apply/check/build:

```sh
git apply --check /tmp/c6b1.patch
git apply /tmp/c6b1.patch
make -C /lib/modules/$(uname -r)/build M=$PWD modules -j4
```

Results: `git apply --check` **clean**; build **exit 0, 0 warnings**.

Why this group first: `cards/z/z_fx.c` (family OutFX, C4) already calls
`zxr_effect_scp()`, `zxr_speaker_mute()` and `zxr_enable_infx()`. Moving them
to `z_seq.c` removes a family→card dependency and leaves `zxr_seq.c` with
only genuinely card-only sequence code.

Expected behavior: unchanged. Same SCP bytes, same monitor values, same InFX
enable order; only the compilation unit changes.

---

## 2. Remaining C6b2/C6c map

Current `zxr_seq.c` line ranges (`279c109`); C6b1 removes 524-670 and
1069-1119.

### 2.1 Family after C6b1

| lines | group | blocker |
|---|---|---|
| 50-86 | `zxr_set_pin_configs` | takes card `zxr_pin_configs[]` (C6b2) |
| 87-135 | power read/log | mic/ADC pin constants |
| 136-244 | `creative_zxr_prepare_capture` | mic/ADC pins, InFX, capture state |
| 245-361 | wake node/mic/D0/codec | DBpro CAD delay/policy |
| 671-704 | What U Hear prepare/release | WUH pin/ADC/conn constants |
| 705-897 | remap, DMA disable, diag logs, start streams | stream IDs/route words |
| 898-940 | mic boost/capture | mic pin/ADC |
| 1009-1047 | mic direct/setup | mic/ADC pins |
| 1048-1068 | capture recovery | capture state |
| 1283-1316 | idle queue/refs, stop route | playback stream IDs |
| 1379-1393 | playback route | stream IDs |
| 1520-1585 | processed route/restore, route init | card output/Direct hooks |

### 2.2 C6c (after C6b2)

| lines | group | blocker |
|---|---|---|
| 441-523 | `zxr_prepare_codec` | calls card PMR1/mute/pin hooks |

### 2.3 Card-only (stays)

| lines | group |
|---|---|
| 6-49 | `zxr_mute_pins`, `zxr_force_amps_off` |
| 362-440 | `zxr_pmr1`, `zxr_send_dbpro_verbs` |
| 941-1008 | DBpro line-in |
| 1120-1263 | headphone/RCA/speaker output router |
| 1317-1378 | `zxr_set_dsp_playback_ref` (task keeps DSP ref card) |
| 1405-1519 | Direct clock/copy/route |

---

## 3. Family API for C6b2/C6c

Add to `cards/z/z.h` and fill the ZxR row; Z/Zx/Z SE rows follow their
descriptors.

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
	u8 main_cad, dbpro_cad;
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
`const struct z_seq_ops *seq_ops;`. Family code uses `z_card(chip)` and
returns `-EOPNOTSUPP` for a missing hook.

Card-only state stays in `struct zxr_state`: `hp_gain_*`, `line_in_*`,
`direct_*`, DBpro counters, `dsp_playback_ref`/`dsp_ref_*` (task boundary).
Family state stays in `struct z_state` as today.

---

## 4. Call order / include order

C6b1 does not change call order:
`zxr_hda_start` (type table, CORB, identify/DBpro) → `zxr_prepare_codec` →
FLS → `zxr_route_init` → `zxr_setup_output`/Direct → pin reapply.

C6b2 must preserve the same order while replacing card calls with hooks:

| current call | C6b2/C6c |
|---|---|
| `zxr_set_pin_configs` | family + `seq_ops->set_pin_configs` or descriptor table |
| `zxr_wake_mic`, `zxr_require_group_d0` | family + `seq_hw` mic/ADC pins |
| `zxr_prepare_wuh/release_wuh` | family + WUH pin/ADC/conn |
| `zxr_playback_route`, `zxr_idle_stream_refs` | family + stream IDs |
| `zxr_route_init` | family; calls `seq_ops->setup_output`/`direct_route` |
| `zxr_prepare_codec` (C6c) | family; `seq_ops->pmr1`/`mute_pins`/`set_pin_configs` |

Include order is unchanged from C6a: `z_seq.c` is included at
`zxr_core.c:586`, ends with `#include "zxr/zxr_seq.c"`; `z_family.c` includes
`z/z.c`, `z_cards.c`, `zse/zse.c`, `zxr/zxr_core.c`, `z/z_route.c`.
`z_fx.c` (hosted by `creative_core.c`) sees the C6b1 functions because they
are defined before the `zxr_seq.c` include.

---

## 5. Gates and rollback

### 5.1 C6b1 gate

```sh
tests/zxr-acceptance.sh
tests/zxr-testsuite.sh
tests/zxr-dbpro-test.sh --both
tests/zxr-v3-wuh.sh
tests/zxr-v6-miceq.sh
```

Expected unchanged: `Z: codec-type ZxR, 20 dwords`,
`ZxR: main codec confirmed (SSID 0x11020033)`,
`ZxR: DSP ready (ctefx.bin, 0x40004 = 1)`; no new warnings/timeouts;
`type_verbs=0` still suppresses the table.

### 5.2 C6b2/C6c gates

- C6b2: full ZxR suite + capture/mic/WUH/optical + suspend/resume.
- C6c: full suite + 10 reloads; compare dmesg order for
  `before-reset`/`after-reset`/`after-mic-d0` and PMR1.

### 5.3 Rollback

C6b1: `git apply -R /tmp/c6b1.patch` (then 01h C6a if returning to clean
`279c109`) or revert the commit; C6b1 moves code only, no state/API change.
C6b2/C6c: one commit each; revert C6c before C6b2 because C6c consumes the
C6b2 hooks. `type_verbs` remains available throughout.

---

## 6. Leaks after C6a/C6b1

At `279c109` before C6b1, and after applying C6b1:

| area | `creative_is_zxr` | `ZXR_` | `chip->zxr` |
|---|---:|---:|---:|
| `zxr_seq.c` before | 1 | 122 | 10 |
| `zxr_seq.c` after C6b1 | **0** | 117 | 10 |
| `z_seq.c` after C6b1 | 0 | **1** (`ZXR_DIRECT` enum) | 0 |
| `cards/common` | 32 | 11 | 1 |
| root `creative_core.c` | 18 | 6 | 1 |

C6b1 is the only change that removes a `creative_is_zxr()` from the Z
sequence. C6b2 must replace the remaining moved `ZXR_*` pin/stream constants
with `seq_hw`; C6c must replace `ZXR_DAC`/WUH/rate constants in
`prepare_codec`. The card-only output router, Direct, DSP ref, PMR1 and DBpro
keep their `ZXR_*`/`chip->zxr` deliberately.

---

## 7. Unknowns

- C6b1 is applied/checked/built only in `/tmp`; the source tree was not
  edited.
- C6b2/C6c hooks and field names are a design, not compiled code. The exact
  Z/Zx/Z SE pin/stream values must come from `z_cards.c`/04c, not from the
  ZxR table.
- The `ZXR_DIRECT` enum is family-owned but still named `ZXR_`; C7/C9 rename.
- No QEMU or hardware run was performed.
