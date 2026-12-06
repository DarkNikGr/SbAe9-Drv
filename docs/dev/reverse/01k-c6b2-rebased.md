# 01k — C6b2 rebased over C5 (81057cf)

Workstream 1k. Rebase of the 01j C6b2 patch after C5 added the PCM profile
(`z_pcm_profile`, `struct z_card_desc.pcm`, `.pcm = &zxr_pcm_profile`). The
01j patch was generated against pre-C5 `z.h`/`z_cards.c` and conflicts there;
`z_seq.c`/`zxr_seq.c` were unchanged by C5. The source was built at `81057cf`;
current HEAD (`0731001`) is docs-only over it and the patch applies there too.

**No source edits**, no QEMU.

Rebase result:

- `git apply --check /tmp/c6b2-rebased.patch` against `81057cf`: **clean**.
- Applied in a detached `git worktree` at `81057cf`; `make ... modules -j4`:
  **exit 0, 0 warnings**.
- C5 is preserved: `struct z_card_desc.pcm` remains, the ZxR row keeps
  `.pcm = &zxr_pcm_profile`, and the Z/Zx/Z SE rows are untouched. The new
  `seq_hw` sits next to `pcm`.

---

## 1. Rebase points

| file | C5 change | C6b2 rebase |
|---|---|---|
| `z.h` | `struct z_pcm_profile`; `const struct z_pcm_profile *pcm` after `fx` | keep `pcm`; add `seq_hw`/`seq_ops` after it; API structs before `struct z_card_desc` |
| `z_cards.c` | ZxR `.pcm = &zxr_pcm_profile`; Z rows via `Z_PROFILE_ROW` | keep the row; add `.seq_hw = &zxr_seq_hw` next to `.pcm`; add `zxr_seq_hw` before `z_cards[]` |
| `z_seq.c` | unchanged since 1399292 | apply the 01j move as-is |
| `zxr_seq.c` | unchanged since 1399292 | apply the 01j move as-is |

No descriptor row was rewritten and no PCM field was dropped.

---

## 2. Patch

```diff
--- a/cards/z/z.h
+++ b/cards/z/z.h
@@ -17,6 +17,11 @@
 #define Z_MAIN_CAD		1
 #define Z_CODEC_ID		0x11020011
 #define Z_CODEC_SUBSYS_ZXR	0x11020033
+#define Z_ROUTE_WORDS		256
+#define Z_SR_16			0x04
+#define Z_SR_48			0x09
+#define Z_SR_96			0x0b
+#define Z_CAPTURE_ZERO_DB	0x5a
 
 struct snd_kcontrol;
 struct snd_pcm;
@@ -284,6 +289,43 @@
 	u8	in_nid;		/* 0x0e */
 };
 
+
+enum z_seq_pin {
+	Z_SEQ_FRONT_PIN, Z_SEQ_REAR_HP_PIN, Z_SEQ_ACM_HP_PIN,
+	Z_SEQ_CENTER_LFE_PIN, Z_SEQ_REAR_SURR_PIN,
+	Z_SEQ_MIC_PIN, Z_SEQ_ADC, Z_SEQ_WUH_PIN, Z_SEQ_WUH_ADC,
+	Z_SEQ_DAC, Z_SEQ_DIRECT_DAC, Z_SEQ_PIN_COUNT
+};
+
+enum z_seq_stream {
+	Z_SEQ_PLAYBACK_STREAM, Z_SEQ_DIRECT_REF_STREAM,
+	Z_SEQ_DSP_PLAYBACK_STREAM, Z_SEQ_PLAYBACK_CP,
+	Z_SEQ_RCA_SRC_CP, Z_SEQ_WUH_CONN, Z_SEQ_COUNT
+};
+
+struct z_seq_hw {
+	u8	main_cad, dbpro_cad;
+	u8	pins[Z_SEQ_PIN_COUNT];
+	u8	streams[Z_SEQ_COUNT];
+	u32	rca_src_ctl;
+	u8	src_clock_96, src_clock_192;
+	u8	pmr1_snsp, pmr1_pdsns;
+};
+
+struct creative_chip;
+
+struct z_seq_ops {
+	int (*pmr1)(struct creative_chip *chip);
+	int (*mute_pins)(struct creative_chip *chip);
+	int (*set_pin_configs)(struct creative_chip *chip);
+	int (*setup_output)(struct creative_chip *chip, bool speakers);
+	int (*direct_route)(struct creative_chip *chip, unsigned int rate);
+	int (*set_dsp_ref)(struct creative_chip *chip, bool on);
+	int (*dbpro_prepare)(struct creative_chip *chip);
+	int (*line_in_prepare)(struct creative_chip *chip);
+	void (*line_in_restore)(struct creative_chip *chip);
+};
+
 /*
  * One PCI/codec variant. Z has three PCI subsystems/codec SSIDs and shares
  * one board; Zx, Z SE and ZxR each have one.
@@ -297,6 +339,8 @@
 	u32		z_caps;		/* Z_CAP_* only; never CREATIVE_CAP_* */
 	const struct z_fx_profile *fx;	/* card-only InFX/FX profile, NULL = none */
 	const struct z_pcm_profile *pcm;	/* NULL = Z/Zx/Z SE default */
+	const struct z_seq_hw *seq_hw;	/* family pin/stream profile */
+	const struct z_seq_ops *seq_ops;	/* card-only sequence hooks */
 	const struct z_pincfg *pincfg;
 	unsigned int	pincfg_count;
 	const struct z_gpio *gpio;
@@ -333,6 +377,29 @@
 
 const struct z_card_desc *z_family_select(u16 pci_subsys, u32 codec_ssid);
 const struct z_card_desc *z_card(const struct creative_chip *chip);
+
+static inline const struct z_seq_hw *
+z_seq_hw(const struct creative_chip *chip)
+{
+	const struct z_card_desc *d = z_card(chip);
+
+	return d ? d->seq_hw : NULL;
+}
+
+static inline u8 z_pin_hw(const struct creative_chip *chip, enum z_seq_pin pin)
+{
+	const struct z_seq_hw *hw = z_seq_hw(chip);
+
+	return hw ? hw->pins[pin] : 0xff;
+}
+
+static inline u8 z_stream_hw(const struct creative_chip *chip,
+			     enum z_seq_stream stream)
+{
+	const struct z_seq_hw *hw = z_seq_hw(chip);
+
+	return hw ? hw->streams[stream] : 0xff;
+}
 int z_pcm_init_base(struct creative_chip *chip);
 const struct z_pcm_profile *z_pcm_profile(const struct creative_chip *chip);
 const struct creative_xcap *z_pcm_xcap_desc(const struct creative_chip *chip,
--- a/cards/z/z_cards.c
+++ b/cards/z/z_cards.c
@@ -50,6 +50,36 @@
 	.pmr1_snsp = 0, .pmr1_pdsns = 0, .line_out_clamp = true,		\
 }
 
+
+/* ZxR family sequence hardware profile (C6b2). */
+static const struct z_seq_hw zxr_seq_hw = {
+	.main_cad = 1, .dbpro_cad = 2,
+	.pins = {
+		[Z_SEQ_FRONT_PIN] = 0x0b,
+		[Z_SEQ_REAR_HP_PIN] = 0x0f,
+		[Z_SEQ_ACM_HP_PIN] = 0x10,
+		[Z_SEQ_CENTER_LFE_PIN] = 0x10,
+		[Z_SEQ_REAR_SURR_PIN] = 0x11,
+		[Z_SEQ_MIC_PIN] = 0x12,
+		[Z_SEQ_ADC] = 0x07,
+		[Z_SEQ_WUH_PIN] = 0x13,
+		[Z_SEQ_WUH_ADC] = 0x0a,
+		[Z_SEQ_DAC] = 0x02,
+		[Z_SEQ_DIRECT_DAC] = 0x06,
+	},
+	.streams = {
+		[Z_SEQ_PLAYBACK_STREAM] = 0x14,
+		[Z_SEQ_DIRECT_REF_STREAM] = 0x07,
+		[Z_SEQ_DSP_PLAYBACK_STREAM] = 0x0c,
+		[Z_SEQ_PLAYBACK_CP] = 0x48,
+		[Z_SEQ_RCA_SRC_CP] = 0x91,
+		[Z_SEQ_WUH_CONN] = 0x0a,
+	},
+	.rca_src_ctl = 0x18a020,
+	.src_clock_96 = 0x43, .src_clock_192 = 0x83,
+	.pmr1_pdsns = 1,
+};
+
 const struct z_card_desc z_cards[] = {
 	/* Sound Blaster Z: three PCI/codec subsystem pairs, one board. */
 	Z_PROFILE_ROW(Z_CARD_Z,   0x0023, 0x11020023, "Sound Blaster Z",
@@ -67,7 +97,7 @@
 	  .name = "Sound Blaster ZxR", .driver_id = "SB-ZxR",
 	  .z_caps = Z_ZXR_Z_CAPS,
 	  .fx = &zxr_fx_profile,
-	  .pcm = &zxr_pcm_profile,
+	  .pcm = &zxr_pcm_profile, .seq_hw = &zxr_seq_hw,
 	  .pincfg = zxr_pincfgs, .pincfg_count = ARRAY_SIZE(zxr_pincfgs),
 	  .gpio = NULL, .optical = &zxr_optical,
 	  .out_pins = { 2, 3, 5 }, .out_spk = { 1, 1, 0 },
--- a/cards/z/z_seq.c
+++ b/cards/z/z_seq.c
@@ -550,4 +550,670 @@
 	return err ?: zxr_stream(chip, 0x04, true);
 }
 
+static int zxr_read_power(struct creative_chip *chip, u8 nid, u32 *state)
+{
+	return zxr_read(chip, Z_MAIN_CAD, nid, AC_VERB_GET_POWER_STATE, 0,
+			state);
+}
+
+static bool zxr_power_is_d0(u32 state)
+{
+	return !(state & (AC_PWRST_SETTING | AC_PWRST_ACTUAL | AC_PWRST_ERROR));
+}
+
+static bool zxr_diag_chipio_read(struct creative_chip *chip, const char *stage,
+				 u32 addr, u32 *value);
+static void zxr_log_stream_routes(struct creative_chip *chip, const char *stage,
+				  u8 stream);
+
+static int zxr_log_codec_power(struct creative_chip *chip, const char *stage,
+			       bool require_d0)
+{
+	const u8 nids[] = { 0x01, z_pin_hw(chip, Z_SEQ_MIC_PIN), z_pin_hw(chip, Z_SEQ_ADC) };
+	unsigned int i;
+	u32 state;
+	int err, ret = 0;
+
+	for (i = 0; i < ARRAY_SIZE(nids); i++) {
+		err = zxr_read_power(chip, nids[i], &state);
+		if (err) {
+			dev_warn_ratelimited(chip->dev,
+					     "ZxR mic diag %s power nid=%#04x: read failed (%d)\n",
+					     stage, nids[i], err);
+			ret = ret ?: err;
+			continue;
+		}
+		if (require_d0 && !zxr_power_is_d0(state)) {
+			dev_warn_ratelimited(chip->dev,
+					     "ZxR mic diag %s power nid=%#04x: D0 not confirmed (raw=0x%08x)\n",
+					     stage, nids[i], state);
+			ret = ret ?: -EIO;
+		} else if (!require_d0 || !chip->z.capture_diag_done) {
+			dev_info(chip->dev,
+				 "ZxR mic diag %s power nid=%#04x raw=0x%08x requested=D%u actual=D%u\n",
+				 stage, nids[i], state,
+				 FIELD_GET(AC_PWRST_SETTING, state),
+				 FIELD_GET(AC_PWRST_ACTUAL, state));
+		}
+	}
+	return ret;
+}
+
+static int zxr_set_capture(struct creative_chip *chip, const u8 volume[2],
+			   bool enabled);
+static int zxr_set_mic_boost(struct creative_chip *chip, u8 boost);
+static void zxr_monitor_sync(struct creative_chip *chip);
+
+int creative_zxr_prepare_capture(struct creative_chip *chip, u8 binding)
+{
+	const struct {
+		const char *name;
+		u8 nid;
+		u16 verb;
+		u16 param;
+	} reads[] = {
+		{ "pin_ctl", z_pin_hw(chip, Z_SEQ_MIC_PIN), AC_VERB_GET_PIN_WIDGET_CONTROL, 0 },
+		{ "amp_left", z_pin_hw(chip, Z_SEQ_MIC_PIN), AC_VERB_GET_AMP_GAIN_MUTE,
+		  AC_AMP_GET_INPUT | AC_AMP_GET_LEFT },
+		{ "amp_right", z_pin_hw(chip, Z_SEQ_MIC_PIN), AC_VERB_GET_AMP_GAIN_MUTE,
+		  AC_AMP_GET_INPUT | AC_AMP_GET_RIGHT },
+		{ "amp_left", z_pin_hw(chip, Z_SEQ_ADC), AC_VERB_GET_AMP_GAIN_MUTE,
+		  AC_AMP_GET_INPUT | AC_AMP_GET_LEFT },
+		{ "amp_right", z_pin_hw(chip, Z_SEQ_ADC), AC_VERB_GET_AMP_GAIN_MUTE,
+		  AC_AMP_GET_INPUT | AC_AMP_GET_RIGHT },
+		{ "format", z_pin_hw(chip, Z_SEQ_ADC), AC_VERB_GET_STREAM_FORMAT, 0 },
+		{ "binding", z_pin_hw(chip, Z_SEQ_ADC), AC_VERB_GET_CONV, 0 },
+	};
+	static const u32 input_regs[] = { 0x18b098, 0x18b09c };
+	unsigned int i;
+	u32 value;
+	u16 format;
+	u8 ctl;
+	int err;
+
+	lockdep_assert_held(&chip->z.mutex);
+	err = zxr_log_codec_power(chip, "capture-prepare", true);
+	if (!err && chip->z.boost_dirty) {
+		err = zxr_set_mic_boost(chip, chip->z.mic_boost);
+		chip->z.boost_dirty = !!err;
+	}
+	if (!err && chip->z.capture_primed && chip->z.capture_dirty) {
+		err = zxr_set_capture(chip, chip->z.capture_volume,
+				      chip->z.capture_enabled);
+		chip->z.capture_dirty = !!err;
+	}
+	err = err ?: zxr_apply_infx(chip, &chip->z.infx_requested, binding);
+	if (err)
+		return err;
+	/* InFX can rebuild the mic route: re-assert the monitor loopbacks. */
+	zxr_monitor_sync(chip);
+
+	/* Replay the ADC mute transition once, after the final route is bound. */
+	if (!chip->z.capture_primed) {
+		err = zxr_set_capture(chip, chip->z.capture_volume, false);
+		if (!err && chip->z.capture_enabled)
+			err = zxr_set_capture(chip, chip->z.capture_volume, true);
+		chip->z.capture_dirty = !!err;
+		if (err) {
+			dev_warn_ratelimited(chip->dev,
+					     "ZxR: initial capture mute sequence failed (%d)\n",
+					     err);
+			return err;
+		}
+		chip->z.capture_primed = true;
+		dev_info(chip->dev, "ZxR: initial capture ADC %s\n",
+			 chip->z.capture_enabled ? "muted then unmuted" :
+			 "kept muted");
+	}
+	if (chip->z.capture_diag_done)
+		return 0;
+	chip->z.capture_diag_done = true;
+
+	dev_info(chip->dev,
+		 "ZxR mic diag capture-prepare controls boost=%u capture=%#04x/%#04x enabled=%u infx=%u\n",
+		 chip->z.mic_boost, chip->z.capture_volume[0],
+		 chip->z.capture_volume[1], chip->z.capture_enabled,
+		 chip->z.infx_applied.value[ZXR_INFX_MASTER]);
+	ctl = creative_hda_readb(chip,
+				CREATIVE_CAP_STREAM_BASE + AZX_REG_SD_CTL + 2);
+	format = creative_hda_readw(chip,
+				    CREATIVE_CAP_STREAM_BASE + AZX_REG_SD_FORMAT);
+	if (ctl == U8_MAX || format == U16_MAX)
+		dev_warn(chip->dev, "ZxR mic diag capture-prepare SD0 unreadable\n");
+	else
+		dev_info(chip->dev,
+			 "ZxR mic diag capture-prepare SD0 tag=%u format=%#06x\n",
+			 ctl >> 4, format);
+
+	for (i = 0; i < ARRAY_SIZE(reads); i++) {
+		err = zxr_read(chip, Z_MAIN_CAD, reads[i].nid, reads[i].verb,
+			       reads[i].param, &value);
+		if (err) {
+			dev_warn(chip->dev,
+				 "ZxR mic diag capture-prepare %s nid=%#04x: read failed (%d)\n",
+				 reads[i].name, reads[i].nid, err);
+			return 0;
+		}
+		dev_info(chip->dev,
+			 "ZxR mic diag capture-prepare %s nid=%#04x raw=0x%08x\n",
+			 reads[i].name, reads[i].nid, value);
+	}
+	for (i = 0; i < ARRAY_SIZE(input_regs); i++) {
+		err = creative_dsp_chipio_read(chip, input_regs[i], &value);
+		if (err || value == U32_MAX) {
+			dev_warn(chip->dev,
+				 "ZxR mic diag capture-prepare ChipIO %#x: read failed (%d)\n",
+				 input_regs[i], err ?: -EIO);
+			return 0;
+		}
+		dev_info(chip->dev,
+			 "ZxR mic diag capture-prepare ChipIO %#x raw=0x%08x\n",
+			 input_regs[i], value);
+	}
+	return 0;
+}
+
+static int zxr_wake_codec_node(struct creative_chip *chip, u8 cad, u8 nid,
+			       ktime_t deadline, bool *stayed_asleep)
+{
+	const struct z_seq_hw *hw = z_seq_hw(chip);
+	u8 dbpro_cad = hw ? hw->dbpro_cad : 0xff;
+	unsigned int interval = cad == dbpro_cad ? 10000 : 1000;
+	bool dbpro = cad == dbpro_cad;
+	s64 timeout = 50000;
+	u32 state = 0;
+	int err, io_err;
+
+	err = zxr_read(chip, cad, nid, AC_VERB_GET_POWER_STATE, 0, &state);
+	if (err && !dbpro)
+		return dev_err_probe(chip->dev, err,
+				     "ZxR: power read failed for cad=%u nid=%#04x\n",
+				     cad, nid);
+	if (!err && zxr_power_is_d0(state))
+		return 0;
+	if (deadline && ktime_compare(ktime_get(), deadline) >= 0)
+		goto timeout;
+
+	if (err || FIELD_GET(AC_PWRST_SETTING, state) != AC_PWRST_D0) {
+		if (!err)
+			dev_info(chip->dev,
+				 "ZxR: request D0 cad=%u nid=%#04x raw=0x%08x\n",
+				 cad, nid, state);
+		else
+			dev_dbg(chip->dev,
+				"ZxR: DBpro power read failed at nid=%#04x (%d); trying D0 anyway\n",
+				nid, err);
+		io_err = zxr_read(chip, cad, nid, AC_VERB_SET_POWER_STATE,
+				  AC_PWRST_D0, &state);
+		/*
+		 * A DBpro that went to sleep can miss both the state read and
+		 * the acknowledgement of the wake write (the write may still
+		 * have landed). Poll below instead of giving up here. Every
+		 * other codec keeps the old fail-fast behaviour.
+		 */
+		if (io_err && !dbpro)
+			return dev_err_probe(chip->dev, io_err,
+					     "ZxR: D0 request failed for cad=%u nid=%#04x\n",
+					     cad, nid);
+	}
+
+	if (deadline) {
+		timeout = ktime_us_delta(deadline, ktime_get());
+		if (timeout <= 0)
+			goto timeout;
+	}
+	err = read_poll_timeout(zxr_read, io_err,
+				io_err || zxr_power_is_d0(state),
+				interval, timeout, false, chip, cad, nid,
+				AC_VERB_GET_POWER_STATE, 0, &state);
+	if (err || io_err) {
+		/* Distinguish an answering widget from a transport timeout. */
+		if (stayed_asleep && err && !io_err)
+			*stayed_asleep = true;
+		return dev_err_probe(chip->dev, err ?: io_err,
+				     "ZxR: D0 not confirmed for cad=%u nid=%#04x (raw=0x%08x)\n",
+				     cad, nid, state);
+	}
+	return 0;
+
+timeout:
+	if (stayed_asleep)
+		*stayed_asleep = true;
+	return dev_err_probe(chip->dev, -ETIMEDOUT,
+			     "ZxR: DBpro D0 deadline reached at nid=%#04x\n", nid);
+}
+
+static int zxr_wake_mic(struct creative_chip *chip, bool *stayed_asleep)
+{
+	const struct z_seq_hw *hw = z_seq_hw(chip);
+	int err;
+
+	if (!hw)
+		return -EOPNOTSUPP;
+	err = zxr_wake_codec_node(chip, hw->main_cad,
+				  z_pin_hw(chip, Z_SEQ_MIC_PIN), 0, stayed_asleep);
+
+	return err ?: zxr_wake_codec_node(chip, hw->main_cad,
+					 z_pin_hw(chip, Z_SEQ_ADC), 0, stayed_asleep);
+}
+
+static int zxr_require_group_d0(struct creative_chip *chip)
+{
+	u32 state;
+	int err = zxr_read_power(chip, 1, &state);
+
+	if (err || !zxr_power_is_d0(state))
+		return dev_err_probe(chip->dev, err ?: -EIO,
+				     "ZxR: audio function group not in D0\n");
+	return 0;
+}
+
+static int zxr_wake_codec(struct creative_chip *chip)
+{
+	int err;
+
+	zxr_log_codec_power(chip, "before-d0", false);
+	err = zxr_write(chip, 1, AC_VERB_SET_POWER_STATE, AC_PWRST_D0);
+	if (err)
+		return err;
+
+	return 0;
+}
+
+/*
+ * PMR1 / PDSNS. Windows' boot path (ctHda!0x9e88) reads chip register
+ * 0x18b030 and, because the ZxR INF sets PMR1_PDSNS=1 (and leaves
+ * PMR1_SNSP unset), sets bit 4 and writes it back without touching bit 3
+ * (13-dsp-command-map.md 3.6). Preserve every other bit and do not copy the
+ * AE-9's 0x27, which is that board's warm-state value. This is a ZxR-only
+ * helper: the AE-7/AE-9 path keeps its own cold-chipio sequence.
+ */
+int creative_zxr_prepare_wuh(struct creative_chip *chip)
+{
+	const struct z_seq_hw *hw = z_seq_hw(chip);
+	int err;
+
+	lockdep_assert_held(&chip->z.mutex);
+	if (!hw)
+		return -EOPNOTSUPP;
+	/* Windows wakes the internal input pin before its converter. */
+	err = zxr_wake_codec_node(chip, hw->main_cad,
+				  z_pin_hw(chip, Z_SEQ_WUH_PIN), 0, NULL);
+	err = err ?: zxr_wake_codec_node(chip, hw->main_cad,
+					 z_pin_hw(chip, Z_SEQ_WUH_ADC), 0, NULL);
+	if (err)
+		return err;
+
+	chip->z.wuh_pin_touched = true;
+	err = zxr_write(chip, z_pin_hw(chip, Z_SEQ_WUH_PIN), AC_VERB_SET_PIN_WIDGET_CONTROL,
+			AC_PINCTL_IN_EN);
+	/* The ZxR Windows trace and ca0132 select source 2.0 at 48 kHz. */
+	err = err ?: zxr_rate(chip, z_stream_hw(chip, Z_SEQ_WUH_CONN), Z_SR_48);
+	return err ?: zxr_scp(chip, 0x31, 0x00, 0x40000000);
+}
+
+static void zxr_release_wuh(struct creative_chip *chip)
+{
+	int detach, pin_off;
+
+	lockdep_assert_held(&chip->z.mutex);
+	if (!chip->z.wuh_pin_touched)
+		return;
+
+	detach = zxr_write(chip, z_pin_hw(chip, Z_SEQ_WUH_ADC), AC_VERB_SET_CHANNEL_STREAMID, 0);
+	pin_off = zxr_write(chip, z_pin_hw(chip, Z_SEQ_WUH_PIN), AC_VERB_SET_PIN_WIDGET_CONTROL, 0);
+	if (detach || pin_off)
+		dev_warn(chip->dev, "ZxR: What U Hear shutdown incomplete (%d)\n",
+			 detach ?: pin_off);
+}
+
+static void zxr_log_mic_state(struct creative_chip *chip, const char *stage)
+{
+	u32 word, aar, wfr, channels = 0;
+	unsigned int i;
+
+	if (chip->card)
+		return;
+	if (zxr_diag_chipio_read(chip, stage, DSPDMAC_CHNLSTART_INST_OFFSET, &word)) {
+		channels = word & DSPDMAC_CHNLSTART_EN_MASK;
+		dev_info(chip->dev, "ZxR diag %s dma start=0x%08x enabled=0x%03x\n",
+			 stage, word, channels);
+	}
+	if (zxr_diag_chipio_read(chip, stage, DSPDMAC_ACTIVE_INST_OFFSET, &word)) {
+		aar = FIELD_GET(DSPDMAC_ACTIVE_AAR_MASK, word);
+		wfr = FIELD_GET(DSPDMAC_ACTIVE_WFR_MASK, word);
+		channels |= aar | wfr;
+		dev_info(chip->dev, "ZxR diag %s dma active=0x%08x aar=0x%03x wfr=0x%03x\n",
+			 stage, word, aar, wfr);
+	}
+	for (i = 0; i < DSPDMAC_AUD_CHSEL_CHANNEL_COUNT; i++) {
+		if ((channels & BIT(i)) &&
+		    zxr_diag_chipio_read(chip, stage, DSPDMAC_AUDCHSEL_INST_OFFSET(i), &word))
+			dev_info(chip->dev, "ZxR diag %s dma channel=%u audchsel=0x%08x\n",
+				 stage, i, word);
+	}
+
+	zxr_log_stream_routes(chip, stage, 0x03);
+	zxr_log_stream_routes(chip, stage, 0x04);
+}
+
+static int zxr_set_mic_boost(struct creative_chip *chip, u8 boost)
+{
+	int err;
+
+	/* Match the two input amp writes from the ZxR Windows driver. */
+	err = zxr_write(chip, z_pin_hw(chip, Z_SEQ_MIC_PIN), AC_VERB_SET_AMP_GAIN_MUTE,
+			AC_AMP_SET_INPUT | AC_AMP_SET_LEFT | boost);
+	return err ?: zxr_write(chip, z_pin_hw(chip, Z_SEQ_MIC_PIN), AC_VERB_SET_AMP_GAIN_MUTE,
+				AC_AMP_SET_INPUT | AC_AMP_SET_RIGHT | boost);
+}
+
+static int zxr_set_capture(struct creative_chip *chip, const u8 volume[2],
+			   bool enabled)
+{
+	const u16 adc = AC_AMP_SET_INPUT | (enabled ? 0 : AC_AMP_MUTE);
+	u32 left = creative_int_f32((int)volume[0] - Z_CAPTURE_ZERO_DB);
+	u32 right = creative_int_f32((int)volume[1] - Z_CAPTURE_ZERO_DB);
+	int err;
+
+	/* Windows clears fractional gain before programming each channel. */
+	err = zxr_write(chip, z_pin_hw(chip, Z_SEQ_ADC), 0x797, 0);
+	err = err ?: zxr_write(chip, z_pin_hw(chip, Z_SEQ_ADC), AC_VERB_SET_AMP_GAIN_MUTE,
+			       adc | AC_AMP_SET_LEFT | volume[0]);
+	err = err ?: zxr_write(chip, z_pin_hw(chip, Z_SEQ_ADC), 0x798, 0);
+	err = err ?: zxr_write(chip, z_pin_hw(chip, Z_SEQ_ADC), AC_VERB_SET_AMP_GAIN_MUTE,
+			       adc | AC_AMP_SET_RIGHT | volume[1]);
+	err = err ?: zxr_scp(chip, 0x37, 0x01, 0); /* DSP unmute */
+	err = err ?: zxr_scp(chip, 0x37, 0x02, left);
+	return err ?: zxr_scp(chip, 0x37, 0x03, right);
+}
+
+/*
+ * DBpro RCA line-in mute: pin 0x11's input enable.
+ *
+ * There is no usable capture gain on this path. ADC 0x08's input-amp
+ * register (caps 0x00031700: offset 0, 23 steps of 0.75 dB) reads back
+ * exactly what is written but is not in the RCA audio path: the captured
+ * level is bit-identical at every step. Pin 0x11 has no amp (caps 0x0)
+ * and the converter's only connection is [0x11], so there is no other
+ * gain element to program. The real control is the pin input enable:
+ * 0x24 = unmuted, 0x00 = muted. Exposing an inert volume slider would be
+ * misleading, so only "Rear RCA In Mute Switch" is exposed.
+ */
+static int zxr_set_mic1_direct(struct creative_chip *chip)
+{
+	int err;
+
+	err = zxr_rate(chip, 0x03, Z_SR_96); /* MICIN1 */
+	err = err ?: zxr_rate(chip, 0x0c, Z_SR_96); /* MICOUT1 */
+	return err ?: zxr_scp(chip, 0x80, 0x00, 0x40400000);
+}
+
+static int zxr_setup_mic(struct creative_chip *chip)
+{
+	const u16 inputs = AC_AMP_SET_INPUT | AC_AMP_SET_LEFT | AC_AMP_SET_RIGHT;
+	int err;
+
+	/* Initialize the direct rear-mic path. */
+	err = zxr_stream(chip, 0x03, false);
+	err = err ?: zxr_stream(chip, 0x04, false);
+	err = err ?: zxr_param(chip, CONTROL_PARAM_VIP_SOURCE, 0);
+	err = err ?: zxr_scp(chip, 0x80, 0x05, 0);
+	err = err ?: zxr_set_mic1_direct(chip);
+	err = err ?: zxr_stream(chip, 0x03, true);
+	err = err ?: zxr_stream(chip, 0x04, true);
+	err = err ?: creative_dsp_chipio_write(chip, 0x18b098, 0x0c);
+	err = err ?: creative_dsp_chipio_write(chip, 0x18b09c, 0xcc);
+	err = err ?: zxr_write(chip, z_pin_hw(chip, Z_SEQ_MIC_PIN), AC_VERB_SET_PIN_WIDGET_CONTROL,
+			       AC_PINCTL_IN_EN | AC_PINCTL_VREF_80);
+	if (err)
+		return err;
+	err = zxr_write(chip, z_pin_hw(chip, Z_SEQ_MIC_PIN), AC_VERB_SET_AMP_GAIN_MUTE, inputs);
+	err = err ?: zxr_set_mic_boost(chip, chip->z.mic_boost);
+	chip->z.boost_dirty = !!err;
+	if (err)
+		return err;
+	err = zxr_set_capture(chip, chip->z.capture_volume,
+			      chip->z.capture_enabled);
+	chip->z.capture_dirty = !!err;
+	return err;
+}
+
+int creative_zxr_recover_capture(struct creative_chip *chip)
+{
+	int err;
+
+	lockdep_assert_held(&chip->z.mutex);
+	if (!chip->z.mic_needs_setup)
+		return 0;
+
+	err = zxr_require_group_d0(chip);
+	err = err ?: zxr_wake_mic(chip, NULL);
+	err = err ?: zxr_setup_mic(chip);
+	if (err)
+		return err;
+
+	chip->z.mic_needs_setup = false;
+	zxr_route_valid(chip, true);
+	dev_info(chip->dev, "ZxR: mic woke and direct capture route restored\n");
+	return 0;
+}
+
+/* Keep the Windows status read at each voice processor transition. */
+struct zxr_route_entry {
+	u8 slot;
+	u32 value;
+};
+
+static int zxr_remap(struct creative_chip *chip, u8 stream,
+		     const struct zxr_route_entry *map, unsigned int count)
+{
+	DECLARE_BITMAP(slots, Z_ROUTE_WORDS);
+	int head, slot, err;
+	unsigned int i;
+
+	/* The 8051 can allocate the routes after it starts the stream.
+	 * The Linux table addresses words relative to the first slot.
+	 * Check that those words belong to this stream before writing.
+	 */
+	err = read_poll_timeout(creative_8051_xram_byte, head, head != 0xff,
+				25000, 500000, false, chip, 0x1578 + stream);
+	if (err || head < 0)
+		return err ?: head;
+
+	bitmap_zero(slots, Z_ROUTE_WORDS);
+	slot = head;
+	for (i = 0; i < 12 && slot != 0xff; i++) {
+		if (slot < 0)
+			return slot;
+		if (test_and_set_bit(slot, slots))
+			return -EIO;
+		slot = creative_8051_xram_byte(chip, 0x1478 + slot);
+	}
+	for (i = 0; i < count; i++) {
+		unsigned int target = head + map[i].slot;
+
+		if (target >= Z_ROUTE_WORDS || !test_bit(target, slots))
+			return -EIO;
+	}
+	for (i = 0; i < count; i++) {
+		err = creative_dsp_chipio_write(chip,
+				0x190000 + 4 * (head + map[i].slot), map[i].value);
+		if (err)
+			return err;
+	}
+	return creative_dsp_chipio_write(chip, 0x19042c, 1);
+}
+
+static int zxr_disable_dsp_dma(struct creative_chip *chip)
+{
+	u32 active;
+	unsigned int i;
+	int err;
+
+	err = creative_dsp_chipio_read(chip, DSPDMAC_CHNLSTART_INST_OFFSET, &active);
+	if (err || active == U32_MAX)
+		return err ?: -EIO;
+	for (i = 0; i < DSPDMAC_DMA_CFG_CHANNEL_COUNT; i++) {
+		if (!(active & BIT(i)))
+			continue;
+		err = zxr_scp(chip, 0x80, 10, i);
+		if (err)
+			return err;
+	}
+	return 0;
+}
+
+static bool zxr_diag_chipio_read(struct creative_chip *chip, const char *stage,
+				 u32 addr, u32 *value)
+{
+	int err = creative_dsp_chipio_read(chip, addr, value);
+
+	/* The transport can also report a failed data read as all ones. */
+	if (!err && *value == U32_MAX) {
+		creative_dsp_chipio_addr_invalidate();
+		err = -EIO;
+	}
+	if (err)
+		dev_warn(chip->dev, "ZxR diag %s ChipIO addr=0x%06x error=%d\n",
+			 stage, addr, err);
+	return !err;
+}
+
+static void zxr_log_stream_routes(struct creative_chip *chip, const char *stage,
+				  u8 stream)
+{
+	DECLARE_BITMAP(seen, Z_ROUTE_WORDS);
+	unsigned int i;
+	u32 word;
+	int slot, refs;
+
+	slot = creative_8051_xram_byte(chip, 0x1578 + stream);
+	if (slot < 0) {
+		dev_warn(chip->dev, "ZxR diag %s stream=0x%02x head error=%d\n",
+			 stage, stream, slot);
+		return;
+	}
+	refs = creative_8051_xram_byte(chip, CREATIVE_XRAM_STREAM_REFS(stream));
+	dev_info(chip->dev, "ZxR diag %s stream=0x%02x head=0x%02x xram_refs=%d\n",
+		 stage, stream, slot, refs);
+	bitmap_zero(seen, Z_ROUTE_WORDS);
+	for (i = 0; i < 12 && slot != 0xff; i++) {
+		if (test_and_set_bit(slot, seen)) {
+			dev_warn(chip->dev,
+				 "ZxR diag %s stream=0x%02x repeated slot=0x%02x\n",
+				 stage, stream, slot);
+			return;
+		}
+		if (!zxr_diag_chipio_read(chip, stage, 0x190000 + 4 * slot, &word))
+			return;
+		dev_info(chip->dev,
+			 "ZxR diag %s stream=0x%02x slot=0x%02x word=0x%08x "
+			 "src=0x%02x dst=0x%02x state=%u\n",
+			 stage, stream, slot, word, word & 0xff, (word >> 8) & 0xff,
+			 (word >> 16) & 3);
+		slot = creative_8051_xram_byte(chip, 0x1478 + slot);
+		if (slot < 0) {
+			dev_warn(chip->dev,
+				 "ZxR diag %s stream=0x%02x next slot error=%d\n",
+				 stage, stream, slot);
+			return;
+		}
+	}
+	if (slot != 0xff)
+		dev_warn(chip->dev, "ZxR diag %s stream=0x%02x list exceeded 12 slots\n",
+			 stage, stream);
+}
+
+static int zxr_check_idle_queue(struct creative_chip *chip)
+{
+	int depth;
+
+	lockdep_assert_held(&chip->replay_mutex);
+	depth = creative_8051_queue_depth(chip);
+	return depth > 0 ? -ETIMEDOUT : depth;
+}
+
+static int zxr_idle_stream_refs(struct creative_chip *chip, u16 address)
+{
+	int refs;
+
+	/* A timed-out START may still be queued with the count at zero. */
+	refs = creative_8051_wait_idle_q(chip, "ZxR playback reference", true);
+	if (refs)
+		return refs;
+	mutex_lock(&chip->replay_mutex);
+	refs = zxr_check_idle_queue(chip);
+	if (!refs)
+		refs = creative_8051_xram_byte_locked(chip, address);
+	mutex_unlock(&chip->replay_mutex);
+	return refs;
+}
+
+static int zxr_stop_playback_route(struct creative_chip *chip)
+{
+	const struct z_seq_hw *hw = z_seq_hw(chip);
+
+	if (!hw)
+		return -EOPNOTSUPP;
+
+	const u16 address = CREATIVE_XRAM_STREAM_REFS(hw->streams[Z_SEQ_PLAYBACK_STREAM]);
+	int refs, err;
+
+	refs = zxr_idle_stream_refs(chip, address);
+	if (refs <= 0)
+		return refs;
+	if (refs != 1)
+		return -EBUSY;
+	err = zxr_stream(chip, hw->streams[Z_SEQ_PLAYBACK_STREAM], false);
+	if (err)
+		return err;
+	err = read_poll_timeout(creative_8051_xram_byte, refs, refs <= 0,
+				1000, 100000, false, chip, address);
+	return err ?: refs;
+}
+
+static int zxr_playback_route(struct creative_chip *chip, u8 dest, u8 rate)
+{
+	const struct z_seq_hw *hw = z_seq_hw(chip);
+
+	if (!hw)
+		return -EOPNOTSUPP;
+
+	int err;
+
+	err = zxr_param(chip, CONTROL_PARAM_STREAM_ID, hw->streams[Z_SEQ_PLAYBACK_STREAM]);
+	err = err ?: zxr_param(chip, CONTROL_PARAM_STREAM_SOURCE_CONN, hw->streams[Z_SEQ_PLAYBACK_CP]);
+	err = err ?: zxr_param(chip, CONTROL_PARAM_STREAM_DEST_CONN, dest);
+	err = err ?: zxr_rate(chip, hw->streams[Z_SEQ_PLAYBACK_CP], rate);
+	if (dest == hw->streams[Z_SEQ_RCA_SRC_CP])
+		err = err ?: zxr_rate(chip, dest, Z_SR_96);
+	err = err ?: zxr_param(chip, CONTROL_PARAM_STREAM_ID, hw->streams[Z_SEQ_PLAYBACK_STREAM]);
+	err = err ?: zxr_param(chip, CONTROL_PARAM_STREAMS_CHANNELS, 2);
+	return err ?: zxr_stream(chip, hw->streams[Z_SEQ_PLAYBACK_STREAM], true);
+}
+
+static int zxr_processed_route(struct creative_chip *chip)
+{
+	const struct z_seq_hw *hw = z_seq_hw(chip);
+
+	if (!hw)
+		return -EOPNOTSUPP;
+
+	static const struct zxr_route_entry dac[] = {
+		{ 0, 0x1f8c0 }, { 1, 0x1f9c1 }, { 2, 0x1fac6 }, { 3, 0x1fbc7 },
+	};
+	static const struct zxr_route_entry dsp[] = {
+		{ 2, 0x140c2 }, { 3, 0x141c3 }, { 4, 0x150c4 }, { 5, 0x151c5 },
+		{ 8, 0x142c8 }, { 9, 0x143c9 }, { 10, 0x152ca }, { 11, 0x153cb },
+	};
+	int err;
+
+	err = zxr_playback_route(chip, hw->streams[Z_SEQ_RCA_SRC_CP], Z_SR_96);
+	err = err ?: zxr_remap(chip, hw->streams[Z_SEQ_PLAYBACK_STREAM], dac, ARRAY_SIZE(dac));
+	err = err ?: zxr_remap(chip, hw->streams[Z_SEQ_DSP_PLAYBACK_STREAM], dsp, ARRAY_SIZE(dsp));
+	chip->z.processed_route_ready = !err;
+	return err;
+}
+
 #include "zxr/zxr_seq.c"
--- a/cards/z/zxr/zxr_seq.c
+++ b/cards/z/zxr/zxr_seq.c
@@ -84,232 +84,6 @@
 	return 0;
 }
 
-static int zxr_read_power(struct creative_chip *chip, u8 nid, u32 *state)
-{
-	return zxr_read(chip, ZXR_MAIN_CAD, nid, AC_VERB_GET_POWER_STATE, 0,
-			state);
-}
-
-static bool zxr_power_is_d0(u32 state)
-{
-	return !(state & (AC_PWRST_SETTING | AC_PWRST_ACTUAL | AC_PWRST_ERROR));
-}
-
-static int zxr_log_codec_power(struct creative_chip *chip, const char *stage,
-			       bool require_d0)
-{
-	static const u8 nids[] = { 0x01, ZXR_MIC_PIN, ZXR_ADC };
-	unsigned int i;
-	u32 state;
-	int err, ret = 0;
-
-	for (i = 0; i < ARRAY_SIZE(nids); i++) {
-		err = zxr_read_power(chip, nids[i], &state);
-		if (err) {
-			dev_warn_ratelimited(chip->dev,
-					     "ZxR mic diag %s power nid=%#04x: read failed (%d)\n",
-					     stage, nids[i], err);
-			ret = ret ?: err;
-			continue;
-		}
-		if (require_d0 && !zxr_power_is_d0(state)) {
-			dev_warn_ratelimited(chip->dev,
-					     "ZxR mic diag %s power nid=%#04x: D0 not confirmed (raw=0x%08x)\n",
-					     stage, nids[i], state);
-			ret = ret ?: -EIO;
-		} else if (!require_d0 || !chip->z.capture_diag_done) {
-			dev_info(chip->dev,
-				 "ZxR mic diag %s power nid=%#04x raw=0x%08x requested=D%u actual=D%u\n",
-				 stage, nids[i], state,
-				 FIELD_GET(AC_PWRST_SETTING, state),
-				 FIELD_GET(AC_PWRST_ACTUAL, state));
-		}
-	}
-	return ret;
-}
-
-static int zxr_set_capture(struct creative_chip *chip, const u8 volume[2],
-			   bool enabled);
-static int zxr_set_mic_boost(struct creative_chip *chip, u8 boost);
-static void zxr_monitor_sync(struct creative_chip *chip);
-
-int creative_zxr_prepare_capture(struct creative_chip *chip, u8 binding)
-{
-	static const struct {
-		const char *name;
-		u8 nid;
-		u16 verb;
-		u16 param;
-	} reads[] = {
-		{ "pin_ctl", ZXR_MIC_PIN, AC_VERB_GET_PIN_WIDGET_CONTROL, 0 },
-		{ "amp_left", ZXR_MIC_PIN, AC_VERB_GET_AMP_GAIN_MUTE,
-		  AC_AMP_GET_INPUT | AC_AMP_GET_LEFT },
-		{ "amp_right", ZXR_MIC_PIN, AC_VERB_GET_AMP_GAIN_MUTE,
-		  AC_AMP_GET_INPUT | AC_AMP_GET_RIGHT },
-		{ "amp_left", ZXR_ADC, AC_VERB_GET_AMP_GAIN_MUTE,
-		  AC_AMP_GET_INPUT | AC_AMP_GET_LEFT },
-		{ "amp_right", ZXR_ADC, AC_VERB_GET_AMP_GAIN_MUTE,
-		  AC_AMP_GET_INPUT | AC_AMP_GET_RIGHT },
-		{ "format", ZXR_ADC, AC_VERB_GET_STREAM_FORMAT, 0 },
-		{ "binding", ZXR_ADC, AC_VERB_GET_CONV, 0 },
-	};
-	static const u32 input_regs[] = { 0x18b098, 0x18b09c };
-	unsigned int i;
-	u32 value;
-	u16 format;
-	u8 ctl;
-	int err;
-
-	lockdep_assert_held(&chip->z.mutex);
-	err = zxr_log_codec_power(chip, "capture-prepare", true);
-	if (!err && chip->z.boost_dirty) {
-		err = zxr_set_mic_boost(chip, chip->z.mic_boost);
-		chip->z.boost_dirty = !!err;
-	}
-	if (!err && chip->z.capture_primed && chip->z.capture_dirty) {
-		err = zxr_set_capture(chip, chip->z.capture_volume,
-				      chip->z.capture_enabled);
-		chip->z.capture_dirty = !!err;
-	}
-	err = err ?: zxr_apply_infx(chip, &chip->z.infx_requested, binding);
-	if (err)
-		return err;
-	/* InFX can rebuild the mic route: re-assert the monitor loopbacks. */
-	zxr_monitor_sync(chip);
-
-	/* Replay the ADC mute transition once, after the final route is bound. */
-	if (!chip->z.capture_primed) {
-		err = zxr_set_capture(chip, chip->z.capture_volume, false);
-		if (!err && chip->z.capture_enabled)
-			err = zxr_set_capture(chip, chip->z.capture_volume, true);
-		chip->z.capture_dirty = !!err;
-		if (err) {
-			dev_warn_ratelimited(chip->dev,
-					     "ZxR: initial capture mute sequence failed (%d)\n",
-					     err);
-			return err;
-		}
-		chip->z.capture_primed = true;
-		dev_info(chip->dev, "ZxR: initial capture ADC %s\n",
-			 chip->z.capture_enabled ? "muted then unmuted" :
-			 "kept muted");
-	}
-	if (chip->z.capture_diag_done)
-		return 0;
-	chip->z.capture_diag_done = true;
-
-	dev_info(chip->dev,
-		 "ZxR mic diag capture-prepare controls boost=%u capture=%#04x/%#04x enabled=%u infx=%u\n",
-		 chip->z.mic_boost, chip->z.capture_volume[0],
-		 chip->z.capture_volume[1], chip->z.capture_enabled,
-		 chip->z.infx_applied.value[ZXR_INFX_MASTER]);
-	ctl = creative_hda_readb(chip,
-				CREATIVE_CAP_STREAM_BASE + AZX_REG_SD_CTL + 2);
-	format = creative_hda_readw(chip,
-				    CREATIVE_CAP_STREAM_BASE + AZX_REG_SD_FORMAT);
-	if (ctl == U8_MAX || format == U16_MAX)
-		dev_warn(chip->dev, "ZxR mic diag capture-prepare SD0 unreadable\n");
-	else
-		dev_info(chip->dev,
-			 "ZxR mic diag capture-prepare SD0 tag=%u format=%#06x\n",
-			 ctl >> 4, format);
-
-	for (i = 0; i < ARRAY_SIZE(reads); i++) {
-		err = zxr_read(chip, ZXR_MAIN_CAD, reads[i].nid, reads[i].verb,
-			       reads[i].param, &value);
-		if (err) {
-			dev_warn(chip->dev,
-				 "ZxR mic diag capture-prepare %s nid=%#04x: read failed (%d)\n",
-				 reads[i].name, reads[i].nid, err);
-			return 0;
-		}
-		dev_info(chip->dev,
-			 "ZxR mic diag capture-prepare %s nid=%#04x raw=0x%08x\n",
-			 reads[i].name, reads[i].nid, value);
-	}
-	for (i = 0; i < ARRAY_SIZE(input_regs); i++) {
-		err = creative_dsp_chipio_read(chip, input_regs[i], &value);
-		if (err || value == U32_MAX) {
-			dev_warn(chip->dev,
-				 "ZxR mic diag capture-prepare ChipIO %#x: read failed (%d)\n",
-				 input_regs[i], err ?: -EIO);
-			return 0;
-		}
-		dev_info(chip->dev,
-			 "ZxR mic diag capture-prepare ChipIO %#x raw=0x%08x\n",
-			 input_regs[i], value);
-	}
-	return 0;
-}
-
-static int zxr_wake_codec_node(struct creative_chip *chip, u8 cad, u8 nid,
-			       ktime_t deadline, bool *stayed_asleep)
-{
-	unsigned int interval = cad == ZXR_DBPRO_CAD ? 10000 : 1000;
-	bool dbpro = cad == ZXR_DBPRO_CAD;
-	s64 timeout = 50000;
-	u32 state = 0;
-	int err, io_err;
-
-	err = zxr_read(chip, cad, nid, AC_VERB_GET_POWER_STATE, 0, &state);
-	if (err && !dbpro)
-		return dev_err_probe(chip->dev, err,
-				     "ZxR: power read failed for cad=%u nid=%#04x\n",
-				     cad, nid);
-	if (!err && zxr_power_is_d0(state))
-		return 0;
-	if (deadline && ktime_compare(ktime_get(), deadline) >= 0)
-		goto timeout;
-
-	if (err || FIELD_GET(AC_PWRST_SETTING, state) != AC_PWRST_D0) {
-		if (!err)
-			dev_info(chip->dev,
-				 "ZxR: request D0 cad=%u nid=%#04x raw=0x%08x\n",
-				 cad, nid, state);
-		else
-			dev_dbg(chip->dev,
-				"ZxR: DBpro power read failed at nid=%#04x (%d); trying D0 anyway\n",
-				nid, err);
-		io_err = zxr_read(chip, cad, nid, AC_VERB_SET_POWER_STATE,
-				  AC_PWRST_D0, &state);
-		/*
-		 * A DBpro that went to sleep can miss both the state read and
-		 * the acknowledgement of the wake write (the write may still
-		 * have landed). Poll below instead of giving up here. Every
-		 * other codec keeps the old fail-fast behaviour.
-		 */
-		if (io_err && !dbpro)
-			return dev_err_probe(chip->dev, io_err,
-					     "ZxR: D0 request failed for cad=%u nid=%#04x\n",
-					     cad, nid);
-	}
-
-	if (deadline) {
-		timeout = ktime_us_delta(deadline, ktime_get());
-		if (timeout <= 0)
-			goto timeout;
-	}
-	err = read_poll_timeout(zxr_read, io_err,
-				io_err || zxr_power_is_d0(state),
-				interval, timeout, false, chip, cad, nid,
-				AC_VERB_GET_POWER_STATE, 0, &state);
-	if (err || io_err) {
-		/* Distinguish an answering widget from a transport timeout. */
-		if (stayed_asleep && err && !io_err)
-			*stayed_asleep = true;
-		return dev_err_probe(chip->dev, err ?: io_err,
-				     "ZxR: D0 not confirmed for cad=%u nid=%#04x (raw=0x%08x)\n",
-				     cad, nid, state);
-	}
-	return 0;
-
-timeout:
-	if (stayed_asleep)
-		*stayed_asleep = true;
-	return dev_err_probe(chip->dev, -ETIMEDOUT,
-			     "ZxR: DBpro D0 deadline reached at nid=%#04x\n", nid);
-}
-
 static int zxr_wake_node(struct creative_chip *chip, u8 nid, bool *stayed_asleep)
 {
 	return zxr_wake_codec_node(chip, ZXR_MAIN_CAD, nid, 0, stayed_asleep);
@@ -321,44 +95,6 @@
 	return zxr_wake_codec_node(chip, ZXR_DBPRO_CAD, nid, deadline, stayed_asleep);
 }
 
-static int zxr_wake_mic(struct creative_chip *chip, bool *stayed_asleep)
-{
-	int err = zxr_wake_node(chip, ZXR_MIC_PIN, stayed_asleep);
-
-	return err ?: zxr_wake_node(chip, ZXR_ADC, stayed_asleep);
-}
-
-static int zxr_require_group_d0(struct creative_chip *chip)
-{
-	u32 state;
-	int err = zxr_read_power(chip, 1, &state);
-
-	if (err || !zxr_power_is_d0(state))
-		return dev_err_probe(chip->dev, err ?: -EIO,
-				     "ZxR: audio function group not in D0\n");
-	return 0;
-}
-
-static int zxr_wake_codec(struct creative_chip *chip)
-{
-	int err;
-
-	zxr_log_codec_power(chip, "before-d0", false);
-	err = zxr_write(chip, 1, AC_VERB_SET_POWER_STATE, AC_PWRST_D0);
-	if (err)
-		return err;
-
-	return 0;
-}
-
-/*
- * PMR1 / PDSNS. Windows' boot path (ctHda!0x9e88) reads chip register
- * 0x18b030 and, because the ZxR INF sets PMR1_PDSNS=1 (and leaves
- * PMR1_SNSP unset), sets bit 4 and writes it back without touching bit 3
- * (13-dsp-command-map.md 3.6). Preserve every other bit and do not copy the
- * AE-9's 0x27, which is that board's warm-state value. This is a ZxR-only
- * helper: the AE-7/AE-9 path keeps its own cold-chipio sequence.
- */
 static int zxr_pmr1(struct creative_chip *chip)
 {
 	u32 reg, new;
@@ -521,195 +257,6 @@
 	return err ?: zxr_set_clocks(chip);
 }
 
-int creative_zxr_prepare_wuh(struct creative_chip *chip)
-{
-	int err;
-
-	lockdep_assert_held(&chip->z.mutex);
-	/* Windows wakes the internal input pin before its converter. */
-	err = zxr_wake_node(chip, ZXR_WUH_PIN, NULL);
-	err = err ?: zxr_wake_node(chip, ZXR_WUH_ADC, NULL);
-	if (err)
-		return err;
-
-	chip->z.wuh_pin_touched = true;
-	err = zxr_write(chip, ZXR_WUH_PIN, AC_VERB_SET_PIN_WIDGET_CONTROL,
-			AC_PINCTL_IN_EN);
-	/* The ZxR Windows trace and ca0132 select source 2.0 at 48 kHz. */
-	err = err ?: zxr_rate(chip, ZXR_WUH_CONN, ZXR_SR_48);
-	return err ?: zxr_scp(chip, 0x31, 0x00, 0x40000000);
-}
-
-static void zxr_release_wuh(struct creative_chip *chip)
-{
-	int detach, pin_off;
-
-	lockdep_assert_held(&chip->z.mutex);
-	if (!chip->z.wuh_pin_touched)
-		return;
-
-	detach = zxr_write(chip, ZXR_WUH_ADC, AC_VERB_SET_CHANNEL_STREAMID, 0);
-	pin_off = zxr_write(chip, ZXR_WUH_PIN, AC_VERB_SET_PIN_WIDGET_CONTROL, 0);
-	if (detach || pin_off)
-		dev_warn(chip->dev, "ZxR: What U Hear shutdown incomplete (%d)\n",
-			 detach ?: pin_off);
-}
-
-struct zxr_route_entry {
-	u8 slot;
-	u32 value;
-};
-
-static int zxr_remap(struct creative_chip *chip, u8 stream,
-		     const struct zxr_route_entry *map, unsigned int count)
-{
-	DECLARE_BITMAP(slots, ZXR_ROUTE_WORDS);
-	int head, slot, err;
-	unsigned int i;
-
-	/* The 8051 can allocate the routes after it starts the stream.
-	 * The Linux table addresses words relative to the first slot.
-	 * Check that those words belong to this stream before writing.
-	 */
-	err = read_poll_timeout(creative_8051_xram_byte, head, head != 0xff,
-				25000, 500000, false, chip, 0x1578 + stream);
-	if (err || head < 0)
-		return err ?: head;
-
-	bitmap_zero(slots, ZXR_ROUTE_WORDS);
-	slot = head;
-	for (i = 0; i < 12 && slot != 0xff; i++) {
-		if (slot < 0)
-			return slot;
-		if (test_and_set_bit(slot, slots))
-			return -EIO;
-		slot = creative_8051_xram_byte(chip, 0x1478 + slot);
-	}
-	for (i = 0; i < count; i++) {
-		unsigned int target = head + map[i].slot;
-
-		if (target >= ZXR_ROUTE_WORDS || !test_bit(target, slots))
-			return -EIO;
-	}
-	for (i = 0; i < count; i++) {
-		err = creative_dsp_chipio_write(chip,
-				0x190000 + 4 * (head + map[i].slot), map[i].value);
-		if (err)
-			return err;
-	}
-	return creative_dsp_chipio_write(chip, 0x19042c, 1);
-}
-
-static int zxr_disable_dsp_dma(struct creative_chip *chip)
-{
-	u32 active;
-	unsigned int i;
-	int err;
-
-	err = creative_dsp_chipio_read(chip, DSPDMAC_CHNLSTART_INST_OFFSET, &active);
-	if (err || active == U32_MAX)
-		return err ?: -EIO;
-	for (i = 0; i < DSPDMAC_DMA_CFG_CHANNEL_COUNT; i++) {
-		if (!(active & BIT(i)))
-			continue;
-		err = zxr_scp(chip, 0x80, 10, i);
-		if (err)
-			return err;
-	}
-	return 0;
-}
-
-static bool zxr_diag_chipio_read(struct creative_chip *chip, const char *stage,
-				 u32 addr, u32 *value)
-{
-	int err = creative_dsp_chipio_read(chip, addr, value);
-
-	/* The transport can also report a failed data read as all ones. */
-	if (!err && *value == U32_MAX) {
-		creative_dsp_chipio_addr_invalidate();
-		err = -EIO;
-	}
-	if (err)
-		dev_warn(chip->dev, "ZxR diag %s ChipIO addr=0x%06x error=%d\n",
-			 stage, addr, err);
-	return !err;
-}
-
-static void zxr_log_stream_routes(struct creative_chip *chip, const char *stage,
-				  u8 stream)
-{
-	DECLARE_BITMAP(seen, ZXR_ROUTE_WORDS);
-	unsigned int i;
-	u32 word;
-	int slot, refs;
-
-	slot = creative_8051_xram_byte(chip, 0x1578 + stream);
-	if (slot < 0) {
-		dev_warn(chip->dev, "ZxR diag %s stream=0x%02x head error=%d\n",
-			 stage, stream, slot);
-		return;
-	}
-	refs = creative_8051_xram_byte(chip, CREATIVE_XRAM_STREAM_REFS(stream));
-	dev_info(chip->dev, "ZxR diag %s stream=0x%02x head=0x%02x xram_refs=%d\n",
-		 stage, stream, slot, refs);
-	bitmap_zero(seen, ZXR_ROUTE_WORDS);
-	for (i = 0; i < 12 && slot != 0xff; i++) {
-		if (test_and_set_bit(slot, seen)) {
-			dev_warn(chip->dev,
-				 "ZxR diag %s stream=0x%02x repeated slot=0x%02x\n",
-				 stage, stream, slot);
-			return;
-		}
-		if (!zxr_diag_chipio_read(chip, stage, 0x190000 + 4 * slot, &word))
-			return;
-		dev_info(chip->dev,
-			 "ZxR diag %s stream=0x%02x slot=0x%02x word=0x%08x "
-			 "src=0x%02x dst=0x%02x state=%u\n",
-			 stage, stream, slot, word, word & 0xff, (word >> 8) & 0xff,
-			 (word >> 16) & 3);
-		slot = creative_8051_xram_byte(chip, 0x1478 + slot);
-		if (slot < 0) {
-			dev_warn(chip->dev,
-				 "ZxR diag %s stream=0x%02x next slot error=%d\n",
-				 stage, stream, slot);
-			return;
-		}
-	}
-	if (slot != 0xff)
-		dev_warn(chip->dev, "ZxR diag %s stream=0x%02x list exceeded 12 slots\n",
-			 stage, stream);
-}
-
-static void zxr_log_mic_state(struct creative_chip *chip, const char *stage)
-{
-	u32 word, aar, wfr, channels = 0;
-	unsigned int i;
-
-	if (chip->card)
-		return;
-	if (zxr_diag_chipio_read(chip, stage, DSPDMAC_CHNLSTART_INST_OFFSET, &word)) {
-		channels = word & DSPDMAC_CHNLSTART_EN_MASK;
-		dev_info(chip->dev, "ZxR diag %s dma start=0x%08x enabled=0x%03x\n",
-			 stage, word, channels);
-	}
-	if (zxr_diag_chipio_read(chip, stage, DSPDMAC_ACTIVE_INST_OFFSET, &word)) {
-		aar = FIELD_GET(DSPDMAC_ACTIVE_AAR_MASK, word);
-		wfr = FIELD_GET(DSPDMAC_ACTIVE_WFR_MASK, word);
-		channels |= aar | wfr;
-		dev_info(chip->dev, "ZxR diag %s dma active=0x%08x aar=0x%03x wfr=0x%03x\n",
-			 stage, word, aar, wfr);
-	}
-	for (i = 0; i < DSPDMAC_AUD_CHSEL_CHANNEL_COUNT; i++) {
-		if ((channels & BIT(i)) &&
-		    zxr_diag_chipio_read(chip, stage, DSPDMAC_AUDCHSEL_INST_OFFSET(i), &word))
-			dev_info(chip->dev, "ZxR diag %s dma channel=%u audchsel=0x%08x\n",
-				 stage, i, word);
-	}
-
-	zxr_log_stream_routes(chip, stage, 0x03);
-	zxr_log_stream_routes(chip, stage, 0x04);
-}
-
 static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on);
 
 static int zxr_start_dsp_streams(struct creative_chip *chip)
@@ -748,49 +295,6 @@
 	return 0;
 }
 
-static int zxr_set_mic_boost(struct creative_chip *chip, u8 boost)
-{
-	int err;
-
-	/* Match the two input amp writes from the ZxR Windows driver. */
-	err = zxr_write(chip, ZXR_MIC_PIN, AC_VERB_SET_AMP_GAIN_MUTE,
-			AC_AMP_SET_INPUT | AC_AMP_SET_LEFT | boost);
-	return err ?: zxr_write(chip, ZXR_MIC_PIN, AC_VERB_SET_AMP_GAIN_MUTE,
-				AC_AMP_SET_INPUT | AC_AMP_SET_RIGHT | boost);
-}
-
-static int zxr_set_capture(struct creative_chip *chip, const u8 volume[2],
-			   bool enabled)
-{
-	const u16 adc = AC_AMP_SET_INPUT | (enabled ? 0 : AC_AMP_MUTE);
-	u32 left = creative_int_f32((int)volume[0] - ZXR_CAPTURE_ZERO_DB);
-	u32 right = creative_int_f32((int)volume[1] - ZXR_CAPTURE_ZERO_DB);
-	int err;
-
-	/* Windows clears fractional gain before programming each channel. */
-	err = zxr_write(chip, ZXR_ADC, 0x797, 0);
-	err = err ?: zxr_write(chip, ZXR_ADC, AC_VERB_SET_AMP_GAIN_MUTE,
-			       adc | AC_AMP_SET_LEFT | volume[0]);
-	err = err ?: zxr_write(chip, ZXR_ADC, 0x798, 0);
-	err = err ?: zxr_write(chip, ZXR_ADC, AC_VERB_SET_AMP_GAIN_MUTE,
-			       adc | AC_AMP_SET_RIGHT | volume[1]);
-	err = err ?: zxr_scp(chip, 0x37, 0x01, 0); /* DSP unmute */
-	err = err ?: zxr_scp(chip, 0x37, 0x02, left);
-	return err ?: zxr_scp(chip, 0x37, 0x03, right);
-}
-
-/*
- * DBpro RCA line-in mute: pin 0x11's input enable.
- *
- * There is no usable capture gain on this path. ADC 0x08's input-amp
- * register (caps 0x00031700: offset 0, 23 steps of 0.75 dB) reads back
- * exactly what is written but is not in the RCA audio path: the captured
- * level is bit-identical at every step. Pin 0x11 has no amp (caps 0x0)
- * and the converter's only connection is [0x11], so there is no other
- * gain element to program. The real control is the pin input enable:
- * 0x24 = unmuted, 0x00 = muted. Exposing an inert volume slider would be
- * misleading, so only "Rear RCA In Mute Switch" is exposed.
- */
 static int zxr_line_in_set_pin(struct creative_chip *chip, bool enabled)
 {
 	u32 resp;
@@ -859,66 +363,6 @@
 	mutex_unlock(&chip->z.mutex);
 }
 
-static int zxr_set_mic1_direct(struct creative_chip *chip)
-{
-	int err;
-
-	err = zxr_rate(chip, 0x03, ZXR_SR_96); /* MICIN1 */
-	err = err ?: zxr_rate(chip, 0x0c, ZXR_SR_96); /* MICOUT1 */
-	return err ?: zxr_scp(chip, 0x80, 0x00, 0x40400000);
-}
-
-static int zxr_setup_mic(struct creative_chip *chip)
-{
-	const u16 inputs = AC_AMP_SET_INPUT | AC_AMP_SET_LEFT | AC_AMP_SET_RIGHT;
-	int err;
-
-	/* Initialize the direct rear-mic path. */
-	err = zxr_stream(chip, 0x03, false);
-	err = err ?: zxr_stream(chip, 0x04, false);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_VIP_SOURCE, 0);
-	err = err ?: zxr_scp(chip, 0x80, 0x05, 0);
-	err = err ?: zxr_set_mic1_direct(chip);
-	err = err ?: zxr_stream(chip, 0x03, true);
-	err = err ?: zxr_stream(chip, 0x04, true);
-	err = err ?: creative_dsp_chipio_write(chip, 0x18b098, 0x0c);
-	err = err ?: creative_dsp_chipio_write(chip, 0x18b09c, 0xcc);
-	err = err ?: zxr_write(chip, ZXR_MIC_PIN, AC_VERB_SET_PIN_WIDGET_CONTROL,
-			       AC_PINCTL_IN_EN | AC_PINCTL_VREF_80);
-	if (err)
-		return err;
-	err = zxr_write(chip, ZXR_MIC_PIN, AC_VERB_SET_AMP_GAIN_MUTE, inputs);
-	err = err ?: zxr_set_mic_boost(chip, chip->z.mic_boost);
-	chip->z.boost_dirty = !!err;
-	if (err)
-		return err;
-	err = zxr_set_capture(chip, chip->z.capture_volume,
-			      chip->z.capture_enabled);
-	chip->z.capture_dirty = !!err;
-	return err;
-}
-
-int creative_zxr_recover_capture(struct creative_chip *chip)
-{
-	int err;
-
-	lockdep_assert_held(&chip->z.mutex);
-	if (!chip->z.mic_needs_setup)
-		return 0;
-
-	err = zxr_require_group_d0(chip);
-	err = err ?: zxr_wake_mic(chip, NULL);
-	err = err ?: zxr_setup_mic(chip);
-	if (err)
-		return err;
-
-	chip->z.mic_needs_setup = false;
-	zxr_route_valid(chip, true);
-	dev_info(chip->dev, "ZxR: mic woke and direct capture route restored\n");
-	return 0;
-}
-
-/* Keep the Windows status read at each voice processor transition. */
 static int zxr_setup_headphones(struct creative_chip *chip)
 {
 	bool was_valid = chip->zxr.hp_gain_valid;
@@ -1073,49 +517,6 @@
 #define ZXR_SRC_CLOCK_192	0x83
 #define ZXR_DIRECT_MAX_PAIRS	16
 
-static int zxr_check_idle_queue(struct creative_chip *chip)
-{
-	int depth;
-
-	lockdep_assert_held(&chip->replay_mutex);
-	depth = creative_8051_queue_depth(chip);
-	return depth > 0 ? -ETIMEDOUT : depth;
-}
-
-static int zxr_idle_stream_refs(struct creative_chip *chip, u16 address)
-{
-	int refs;
-
-	/* A timed-out START may still be queued with the count at zero. */
-	refs = creative_8051_wait_idle_q(chip, "ZxR playback reference", true);
-	if (refs)
-		return refs;
-	mutex_lock(&chip->replay_mutex);
-	refs = zxr_check_idle_queue(chip);
-	if (!refs)
-		refs = creative_8051_xram_byte_locked(chip, address);
-	mutex_unlock(&chip->replay_mutex);
-	return refs;
-}
-
-static int zxr_stop_playback_route(struct creative_chip *chip)
-{
-	const u16 address = CREATIVE_XRAM_STREAM_REFS(ZXR_PLAYBACK_STREAM);
-	int refs, err;
-
-	refs = zxr_idle_stream_refs(chip, address);
-	if (refs <= 0)
-		return refs;
-	if (refs != 1)
-		return -EBUSY;
-	err = zxr_stream(chip, ZXR_PLAYBACK_STREAM, false);
-	if (err)
-		return err;
-	err = read_poll_timeout(creative_8051_xram_byte, refs, refs <= 0,
-				1000, 100000, false, chip, address);
-	return err ?: refs;
-}
-
 static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on)
 {
 	enum zxr_dsp_playback_ref target = on ? ZXR_DSP_REF_OWNED : ZXR_DSP_REF_ABSENT;
@@ -1178,21 +579,6 @@
 	return command_err ?: err ?: -EIO;
 }
 
-static int zxr_playback_route(struct creative_chip *chip, u8 dest, u8 rate)
-{
-	int err;
-
-	err = zxr_param(chip, CONTROL_PARAM_STREAM_ID, ZXR_PLAYBACK_STREAM);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_STREAM_SOURCE_CONN, ZXR_PLAYBACK_CP);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_STREAM_DEST_CONN, dest);
-	err = err ?: zxr_rate(chip, ZXR_PLAYBACK_CP, rate);
-	if (dest == ZXR_RCA_SRC_CP)
-		err = err ?: zxr_rate(chip, dest, ZXR_SR_96);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_STREAM_ID, ZXR_PLAYBACK_STREAM);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_STREAMS_CHANNELS, 2);
-	return err ?: zxr_stream(chip, ZXR_PLAYBACK_STREAM, true);
-}
-
 static int zxr_write_src_clock(struct creative_chip *chip, u8 target)
 {
 	unsigned int unsteady = 0;
@@ -1319,24 +705,6 @@
 	return err ?: zxr_direct_copy_routes(chip, pairs, rate == 192000);
 }
 
-static int zxr_processed_route(struct creative_chip *chip)
-{
-	static const struct zxr_route_entry dac[] = {
-		{ 0, 0x1f8c0 }, { 1, 0x1f9c1 }, { 2, 0x1fac6 }, { 3, 0x1fbc7 },
-	};
-	static const struct zxr_route_entry dsp[] = {
-		{ 2, 0x140c2 }, { 3, 0x141c3 }, { 4, 0x150c4 }, { 5, 0x151c5 },
-		{ 8, 0x142c8 }, { 9, 0x143c9 }, { 10, 0x152ca }, { 11, 0x153cb },
-	};
-	int err;
-
-	err = zxr_playback_route(chip, ZXR_RCA_SRC_CP, ZXR_SR_96);
-	err = err ?: zxr_remap(chip, ZXR_PLAYBACK_STREAM, dac, ARRAY_SIZE(dac));
-	err = err ?: zxr_remap(chip, ZXR_DSP_PLAYBACK_STREAM, dsp, ARRAY_SIZE(dsp));
-	chip->z.processed_route_ready = !err;
-	return err;
-}
-
 static int zxr_restore_processed_route(struct creative_chip *chip)
 {
 	int err;
```

Apply/check/build in a clean worktree:

```sh
cd /home/darknik/work/zxr-final
git worktree add --detach /tmp/zxr-c6b2-wt 81057cf
cd /tmp/zxr-c6b2-wt
git apply --check /tmp/c6b2-rebased.patch
git apply /tmp/c6b2-rebased.patch
make -C /lib/modules/$(uname -r)/build M=$PWD modules -j4
```

Reported: apply-check **clean**; build **exit 0, 0 warnings**.

---

## 3. What the patch does

Same functional split as 01j:

- Adds `struct z_seq_hw` (main/DBpro CAD, pins, streams, RCA control,
  clocks), `struct z_seq_ops`, `seq_hw`/`seq_ops` in `z_card_desc`, and the
  `z_seq_hw()`/`z_pin_hw()`/`z_stream_hw()` accessors.
- Fills `zxr_seq_hw` in `z_cards.c` with the ZxR pins/streams and links it
  from the existing ZxR row, beside `.pcm`.
- Moves capture/mic/WUH/power and the route group into `z_seq.c`:
  `prepare_capture`, power/log, wake, WUH, mic boost/capture, mic
  direct/setup/recover, remap/DMA/diag/stream logs, idle/refs, stop,
  playback and processed routes.
- Replaces `ZXR_*` pin/stream constants with `z_pin_hw()`/`z_stream_hw()`/
  `seq_hw`; rate/zero-dB constants become `Z_SR_*`/`Z_CAPTURE_ZERO_DB`.
- Leaves card-only: `mute_pins`, `force_amps_off`, pin table/`set_pin_configs`,
  PMR1, type/DBpro tables, `prepare_codec`, line-in, output router, DSP ref,
  Direct, `restore_processed_route`, `route_init`, `start_dsp_streams`.

C6c (not in this patch) still moves `set_pin_configs`, `prepare_codec`,
`restore_processed_route` and `route_init` onto `seq_ops`; see 01j §5.

---

## 4. ZxR acceptance gate

After applying the patch:

```sh
tests/zxr-acceptance.sh
tests/zxr-testsuite.sh
tests/zxr-dbpro-test.sh --both
tests/zxr-v3-wuh.sh
tests/zxr-v6-miceq.sh
```

Expected logs unchanged:

```text
Z: codec-type ZxR, 20 dwords
ZxR: main codec confirmed (SSID 0x11020033)
ZxR: DSP ready (ctefx.bin, 0x40004 = 1)
```

No new warnings/timeouts; `type_verbs=0` still suppresses the table. The
C5 PCM profile is unaffected: ZxR keeps `.pcm = &zxr_pcm_profile`; Z/Zx/Z SE
keep their default PCM path.

### Rollback

- In the worktree: `git apply -R /tmp/c6b2-rebased.patch`, or delete the
  worktree (`git worktree remove --force /tmp/zxr-c6b2-wt`).
- If applied to the main tree: revert the commit or `git apply -R`; no state
  layout changes, and C5's `pcm` fields stay intact because the patch only
  adds alongside them.

---

## 5. Remaining leaks

After this patch:

| area | `creative_is_zxr` | `ZXR_` | `chip->zxr` |
|---|---:|---:|---:|
| `zxr_seq.c` | **0** | 67 | 10 |
| `z_seq.c` | **0** | 2 (`ZXR_DIRECT`, `ZXR_INFX_MASTER` enums) | 0 |
| `cards/common` | 32 | 11 | 1 |
| root `creative_core.c` | 15 | 6 | 1 |

The two `ZXR_` names in `z_seq.c` are family-owned enums in `z.h`; C7/C9
rename them. All remaining `ZXR_`/`chip->zxr` in `zxr_seq.c` are card-only
(output router, Direct, DSP ref, PMR1, DBpro, pin table). C6c must not add
new ones to `z_seq.c`.

---

## 6. Unknowns

- Only the patch in this document was applied to a temp worktree; the source
  tree was not edited.
- Z/Zx/Z SE rows still have `seq_hw == NULL`; their pin/stream data must come
  from 04c before a first Z probe.
- `seq_ops` is defined but unused until C6c; `prepare_codec`/`route_init`
  remain card-only.
- No QEMU or hardware run was performed.
