// SPDX-License-Identifier: GPL-2.0-or-later
// ZxR sequences adapted from Linux v7.3.3 sound/hda/codecs/ca0132.c.
// Copyright (c) 2011 Creative Technology Ltd. (original CA0132 code)
// Included by cards/z/z_family.c after z_seq.c; the family code reaches
// these helpers through the generic wrappers declared in z.h.
static int z_outfx_restore(struct creative_chip *chip, bool speakers);
static int zxr_apply_headphone_load(struct creative_chip *chip);
static void zxr_headphone_gain_notify(struct creative_chip *chip,
				      bool was_valid, bool was_high);

static void zxr_bar2_init(struct creative_chip *chip)
{
	static const struct { u16 offset; u32 value; } init[] = {
		{ 0x400, 0 }, { 0x408, 0 }, { 0x40c, 0 },
		{ 0x01c, 0x00880480 }, { 0xc0c, 0x80 },
		{ 0xc00, 0x30 }, { 0xc04, 0 }, { 0xc0c, 0 },
		{ 0xc0c, 3 }, { 0xc0c, 3 }, { 0xc0c, 3 },
		{ 0xc08, 1 }, { 0xc08, 0xf1 }, { 0xc08, 1 },
		{ 0xc08, 0xc7 }, { 0xc08, 0xc1 }, { 0xc04, 0x80 },
	};
	unsigned int i;

	for (i = 0; i < ARRAY_SIZE(init); i++)
		creative_ext_writel(chip, init[i].offset, init[i].value);
}

static const struct {
	u8 nid;
	u32 cfg;
} zxr_pin_configs[] = {
	{ 0x0b, 0x01047110 },	/* Port G: line out, RCA (front L/R) */
	{ 0x0c, 0x414510f0 },	/* S/PDIF out 1: no physical connection */
	{ 0x0d, 0x014510f0 },	/* digital out: optical */
	{ 0x0e, 0x41c520f0 },	/* S/PDIF in: no physical connection */
	{ 0x0f, 0x0122711f },	/* Port A: rear headphone */
	{ 0x10, 0x01017111 },	/* Port D: center/LFE or front-panel HP */
	{ 0x11, 0x01017114 },	/* Port B: line/mic in 2 or rear L/R */
	{ 0x12, 0x01a271f0 },	/* Port C: line in 1 */
	{ 0x13, 0x908700f0 },	/* What U Hear in */
};

static int zxr_set_pin_configs(struct creative_chip *chip)
{
	const struct z_card_desc *d = z_card(chip);
	const struct z_seq_hw *hw = z_seq_hw(chip);
	unsigned int i, byte;
	u32 cfg, got;
	int err;

	if (!d || !hw)
		return -ENODEV;
	for (i = 0; i < d->pincfg_count; i++) {
		cfg = d->pincfg[i].cfg;
		for (byte = 0; byte < 4; byte++, cfg >>= 8) {
			err = z_write(chip, d->pincfg[i].nid,
					AC_VERB_SET_CONFIG_DEFAULT_BYTES_0 + byte,
					cfg & 0xff);
			if (err)
				return err;
		}
	}

	/* Read back, as mainline's set_pincfg() does; a mismatch is a
	 * diagnostic, not a reason to abort bring-up.
	 */
	for (i = 0; i < d->pincfg_count; i++) {
		err = z_read(chip, hw->main_cad, d->pincfg[i].nid,
			       AC_VERB_GET_CONFIG_DEFAULT, 0, &got);
		if (err) {
			dev_warn(chip->dev,
				 "ZxR: pin 0x%02x config default read failed (%d)\n",
				 d->pincfg[i].nid, err);
		} else if (got != zxr_pin_configs[i].cfg) {
			dev_warn(chip->dev,
				 "ZxR: pin 0x%02x config default %#010x, expected %#010x\n",
				 d->pincfg[i].nid, got,
				 d->pincfg[i].cfg);
		}
	}
	return 0;
}

static int z_prepare_codec(struct creative_chip *chip)
{
	/*
	 * Port D's 10 kOhm load is sent off explicitly: ctHda.inf sets only
	 * the global PortA10KOhmLoad=1 and never PortD10KOhmLoad, so the
	 * Windows ZxR runs with port A enabled and port D disabled
	 * (ctHda!0x9e88). PMR1 0x18b030 is programmed after the codec reset
	 * by zxr_pmr1(), from the decoded Windows read-modify-write (bit 4
	 * PDSNS=1, bit 3 SNSP untouched); a failure there is logged but does
	 * not abort the codec bring-up.
	 */
	static const u8 flags[] = {
		0x80 | CONTROL_FLAG_DSP_96KHZ, 0x80 | CONTROL_FLAG_DAC_96KHZ,
		0x80 | CONTROL_FLAG_ADC_B_96KHZ, 0x80 | CONTROL_FLAG_ADC_C_96KHZ,
		0x80 | CONTROL_FLAG_SRC_RATE_96KHZ, CONTROL_FLAG_IDLE_ENABLE,
		CONTROL_FLAG_SPDIF2OUT, CONTROL_FLAG_PORT_D_10KOHM_LOAD,
		0x80 | CONTROL_FLAG_PORT_A_10KOHM_LOAD,
	};
	const struct z_seq_hw *hw = z_seq_hw(chip);
	const struct z_seq_ops *ops = z_card(chip) ? z_card(chip)->seq_ops : NULL;
	bool mic_asleep = false;
	unsigned int i;
	int err;

	if (!hw || !ops)
		return -EOPNOTSUPP;
	err = z_wake_codec(chip);
	err = err ?: ops->mute_pins(chip);
	err = err ?: z_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET,
				   CONTROL_FLAG_IDLE_ENABLE);
	err = err ?: creative_dsp_chipio_write(chip, 0x18b0a4, 0xc2);
	if (err)
		return err;

	/* ca0132_init_chip() resets the main AFG twice. Require the analog
	 * pins disabled again after reset.
	 */
	z_log_codec_power(chip, "before-reset", false);
	err = z_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
	err = err ?: z_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
	err = err ?: z_write(chip, 1, AC_VERB_SET_POWER_STATE, AC_PWRST_D0);
	if (!err)
		z_log_codec_power(chip, "after-reset", false);
	err = err ?: ops->mute_pins(chip);
	if (!err && ops->pmr1) {
		int pmr_err = ops->pmr1(chip);

		/* One failed read must not take the whole codec down. */
		if (pmr_err)
			dev_warn(chip->dev,
				 "ZxR: PMR1 PDSNS not applied (%d); continuing\n",
				 pmr_err);
	}
	err = err ?: zxr_set_pin_configs(chip);
	/*
	 * Mic nodes that were already in D3 can remain asleep after the
	 * group reset. Wake the pin before its converter.
	 */
	err = err ?: z_wake_mic(chip, &mic_asleep);
	if (mic_asleep) {
		err = z_require_group_d0(chip);
		if (!err) {
			chip->z.mic_needs_setup = true;
			dev_warn(chip->dev,
				 "ZxR: mic still asleep; will retry on capture prepare\n");
		}
	}
	if (err)
		return err;
	if (!mic_asleep)
		z_log_codec_power(chip, "after-mic-d0", false);

	zxr_bar2_init(chip);
	err = z_rate(chip, z_stream_hw(chip, Z_SEQ_WUH_CONN), Z_SR_48);
	err = err ?: z_rate(chip, 0x0b, Z_SR_48);
	err = err ?: z_param(chip, CONTROL_PARAM_SPDIF1_SOURCE, 0);
	err = err ?: z_param(chip, 0, 0);
	err = err ?: z_param(chip, CONTROL_PARAM_VIP_SOURCE, 0);
	err = err ?: z_param(chip, CONTROL_PARAM_PORTA_160OHM_GAIN, 6);
	err = err ?: z_param(chip, CONTROL_PARAM_PORTD_160OHM_GAIN, 6);
	if (err)
		return err;
	for (i = 0; i < ARRAY_SIZE(flags); i++) {
		err = z_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET, flags[i]);
		if (err)
			return err;
	}

	err = z_chip_verb(chip, VENDOR_CHIPIO_CT_EXTENSIONS_ENABLE, 1);
	err = err ?: z_write(chip, z_pin_hw(chip, Z_SEQ_DAC), 0x797, 0);
	err = err ?: z_write(chip, z_pin_hw(chip, Z_SEQ_DAC), 0x798, 0);
	err = err ?: z_pll(chip, 0x49, 0x88);
	err = err ?: z_init_verbs(chip);
	return err ?: z_set_clocks(chip);
}

static int zxr_write_src_clock(struct creative_chip *chip, u8 target)
{
	const struct z_seq_hw *hw = z_seq_hw(chip);
	unsigned int unsteady = 0;
	u32 active;
	int err;

	if (!hw)
		return -EOPNOTSUPP;

	err = creative_dsp_chipio_write(chip, hw->rca_src_ctl, target);
	err = err ?: creative_chipio_read_pair(chip, hw->rca_src_ctl, &active, &unsteady);
	return err ?: (active == target ? 0 : -EIO);
}

static int zxr_route_init(struct creative_chip *chip, int *clock_err)
{
	const struct z_seq_hw *hw = z_seq_hw(chip);
	const struct z_seq_ops *ops = z_card(chip) ? z_card(chip)->seq_ops : NULL;
	int err;

	if (!hw || !ops)
		return -EOPNOTSUPP;
	/* Keep the analog outputs off while programming the DSP and relays. */
	err = ops->mute_pins(chip);
	err = err ?: z_scp(chip, 0x96, 0x3a, 0x3f800000);
	/* Match ca0132's mic setup before the first DSP stream allocation. */
	err = err ?: z_set_mic1_direct(chip);
	err = err ?: z_rate(chip, 0x05, Z_SR_96); /* MICIN2 */
	err = err ?: z_rate(chip, 0x0e, Z_SR_96); /* MICOUT2 */
	err = err ?: z_scp(chip, 0x80, 0x01, 0);
	if (!err)
		z_log_mic_state(chip, "before-start");
	err = err ?: ops->start_streams(chip);
	if (err)
		return err;
	z_log_mic_state(chip, "after-start");
	*clock_err = zxr_write_src_clock(chip, hw->src_clock_96);
	*clock_err = *clock_err ?: ops->gpio_command(chip, 0x004);
	if (*clock_err == -ENODEV || creative_dead(chip))
		return -ENODEV;
	if (!*clock_err) {
		chip->z.src_clock = hw->src_clock_96;
		err = z_processed_route(chip);
	}
	err = err ?: z_scp(chip, 0x32, 0, 0x40000000);
	err = err ?: z_scp(chip, 0x80, 4, 0);
	/* Disable the two internal mic-to-output loopback paths. */
	err = err ?: z_monitor_write(chip, false);
	chip->z.monitor_active = false;
	if (!err && !chip->z.mic_needs_setup) {
		err = z_setup_mic(chip);
		if (!err)
			z_log_mic_state(chip, "after-mic");
	}
	return err;
}

int z_mute_pins(struct creative_chip *chip)
{
	static const u8 pins[] = { ZXR_ACM_HP_PIN, ZXR_REAR_HP_PIN,
				   ZXR_FRONT_PIN, ZXR_REAR_SURR_PIN };
	unsigned int i;
	int err;

	for (i = 0; i < ARRAY_SIZE(pins); i++) {
		err = z_set_output_pin(chip, pins[i], 0);
		if (err)
			return err;
	}
	return z_write(chip, ZXR_FRONT_PIN, AC_VERB_SET_EAPD_BTLENABLE, 0);
}

/*
 * Best-effort safety stop after a failed output switch: mute all three GPIO
 * amp lines and the two analog output pins. The caller returns the original
 * error, so the upper layer repeats its own mute.
 */
static void zxr_force_amps_off(struct creative_chip *chip)
{
	z_gpio_command(chip, 0x002); /* front amp off */
	z_gpio_command(chip, 0x003); /* surround amp off */
	z_gpio_command(chip, 0x005); /* HP amp off */
	z_set_output_pin(chip, ZXR_FRONT_PIN, 0);
	z_set_output_pin(chip, ZXR_ACM_HP_PIN, 0);
}

static int z_wake_node(struct creative_chip *chip, u8 nid, bool *stayed_asleep)
{
	return z_wake_codec_node(chip, ZXR_MAIN_CAD, nid, 0, stayed_asleep);
}

int z_wake_dbpro_node(struct creative_chip *chip, u8 nid,
				ktime_t deadline, bool *stayed_asleep)
{
	return z_wake_codec_node(chip, ZXR_DBPRO_CAD, nid, deadline, stayed_asleep);
}

int zxr_pmr1(struct creative_chip *chip)
{
	u32 reg, new;
	int err;

	err = creative_dsp_chipio_read(chip, 0x18b030, &reg);
	if (err)
		return err;
	/* A failed data read is reported as all ones by the transport. */
	if (reg == U32_MAX)
		return -EIO;
	new = reg | BIT(4);
	err = creative_dsp_chipio_write(chip, 0x18b030, new);
	if (!err)
		dev_info(chip->dev, "ZxR: PMR1 0x18b030 %#x -> %#x (PDSNS)\n",
			 reg, new);
	return err;
}



/* ZxR card-only CAD-1 codec-type table (ctHDb CodecType "ZxR"). */
static const u32 zxr_type_verbs[] = {
	/* 0x04410: CAD1 nid 0x15, 0x70d = 0x09 (shared with Zx) */
	0x11570d09,
	/* 0x04414: CAD1 nid 0x15, 0x70c = 0x23 (shared with Zx) */
	0x11570c23,
	/* 0x04418: CAD1 nid 0x15, 0x70a = 0x01 (shared with Zx) */
	0x11570a01,
	/* 0x0441c: CAD1 nid 0x02, 0x7a1 = 0xe4 (shared with Zx) */
	0x1027a1e4,
	/* 0x04420: CAD1 nid 0x02, 0x7a2 = 0x05 (shared with Zx) */
	0x1027a205,
	/* 0x04424: CAD1 nid 0x02, 0x7a3 = 0x0a (shared with Zx) */
	0x1027a30a,
	/* 0x04428: CAD1 nid 0x06, 0x7a1 = 0xe0 (ZxR-only) */
	0x1067a1e0,
	/* 0x0442c: CAD1 nid 0x06, 0x7a2 = 0x05 (ZxR-only) */
	0x1067a205,
	/* 0x04430: CAD1 nid 0x06, 0x7a3 = 0x0a (ZxR-only) */
	0x1067a30a,
	/* 0x04434: CAD1 nid 0x07, 0x7a1 = 0xe4 (shared with Zx) */
	0x1077a1e4,
	/* 0x04438: CAD1 nid 0x07, 0x7a2 = 0x01 (shared with Zx) */
	0x1077a201,
	/* 0x0443c: CAD1 nid 0x07, 0x7a3 = 0x0a (shared with Zx) */
	0x1077a30a,
	/* 0x04440: CAD1 nid 0x06, 0x218 = 0x31 (shared with Zx) */
	0x10621831,
	/* 0x04444: CAD1 nid 0x06, 0x73e = 0x80 (shared with Zx) */
	0x10673e80,
	/* 0x04448: CAD1 nid 0x15, 0x70d = 0x44 (ZxR-only) */
	0x11570d44,
	/* 0x0444c: CAD1 nid 0x15, 0x70c = 0x06 (shared with Zx) */
	0x11570c06,
	/* 0x04450: CAD1 nid 0x06, 0x793 = 0x00 (shared with Zx) */
	0x10679300,
	/* 0x04454: CAD1 nid 0x15, 0x523 = 0x90 (shared with Zx) */
	0x11552390,
	/* 0x04458: CAD1 nid 0x06, 0x70d = 0x01 (shared with Zx) */
	0x10670d01,
	/* 0x0445c: CAD1 nid 0x15, 0x70a = 0x00 (shared with Zx) */
	0x11570a00,
};

static_assert(ARRAY_SIZE(zxr_type_verbs) == 20);

/*
 * C8 hook: the 248-dword CAD-2 (DBpro) init from ctHDb.sys belongs here
 * (01c Appendix A). This stub keeps the bring-up call site in place; C8
 * fills the table, the codec_ok_mask/CAD-2 read gates and the
 * dbpro_verbs_done flag.
 */
int zxr_send_dbpro_verbs(struct creative_chip *chip)
{
	(void)chip;
	return 0;
}

int z_set_dsp_playback_ref(struct creative_chip *chip, bool on);

int zxr_start_dsp_streams(struct creative_chip *chip)
{
	static const u8 streams[] = { 0x0c, 0x03, 0x04 };
	unsigned int i;
	int err;
	u32 on;

	for (i = 0; i < ARRAY_SIZE(streams); i++) {
		err = z_param(chip, CONTROL_PARAM_STREAM_ID, streams[i]);
		err = err ?: z_read(chip, ZXR_MAIN_CAD, WIDGET_CHIP_CTRL,
				      VENDOR_CHIPIO_PARAM_GET,
				      CONTROL_PARAM_STREAM_CONTROL, &on);
		if (err)
			return err;
		if (on) {
			err = z_param(chip, CONTROL_PARAM_STREAM_CONTROL, 0);
			if (err)
				return err;
		}
	}
	err = z_disable_dsp_dma(chip);
	err = err ?: z_param(chip, CONTROL_PARAM_STREAM_ID, streams[0]);
	err = err ?: z_param(chip, CONTROL_PARAM_STREAMS_CHANNELS, 6);
	if (err)
		return err;
	/* Keep the firmware DMA allocation order used by ca0132. */
	for (i = 0; i < ARRAY_SIZE(streams); i++) {
		err = i ? z_stream(chip, streams[i], true) :
			  z_set_dsp_playback_ref(chip, true);
		if (err)
			return err;
		msleep(75);
	}
	return 0;
}

static int zxr_line_in_set_pin(struct creative_chip *chip, bool enabled)
{
	u32 resp;

	return creative_corb_send_verb_sync(chip,
			creative_verb(ZXR_DBPRO_CAD, ZXR_LINE_IN_PIN,
				AC_VERB_SET_PIN_WIDGET_CONTROL,
				enabled ? ZXR_LINE_IN_PIN_ON : 0), &resp);
}

static int zxr_line_in_write(struct creative_chip *chip, bool enabled)
{
	int err = zxr_line_in_set_pin(chip, enabled);

	if (err)
		dev_warn_ratelimited(chip->dev,
				     "ZxR: line-in mute %s failed (%d)\n",
				     enabled ? "unmute" : "mute", err);
	else
		dev_info_ratelimited(chip->dev,
			"ZxR line-in: pin 0x11 %s (%#x); no accessible gain\n",
			enabled ? "unmuted" : "muted",
			enabled ? ZXR_LINE_IN_PIN_ON : 0);
	return err;
}

static int zxr_line_in_apply_locked(struct creative_chip *chip)
{
	lockdep_assert_held(&chip->z.mutex);
	if (!(chip->codec_ok_mask & BIT(ZXR_DBPRO_CAD)))
		return 0;
	return zxr_line_in_write(chip, chip->zxr.line_in_enabled);
}

int z_line_in_prepare(struct creative_chip *chip)
{
	int err;

	mutex_lock(&chip->z.mutex);
	err = zxr_line_in_apply_locked(chip);
	chip->zxr.line_in_prepared = !err;
	mutex_unlock(&chip->z.mutex);
	return err;
}

static void zxr_line_in_restore_locked(struct creative_chip *chip)
{
	int err = 0;

	lockdep_assert_held(&chip->z.mutex);
	if (chip->zxr.line_in_prepared &&
	    (chip->codec_ok_mask & BIT(ZXR_DBPRO_CAD)) &&
	    !creative_dead(chip))
		err = zxr_line_in_write(chip, false);
	if (err)
		dev_warn_ratelimited(chip->dev,
				     "ZxR: line-in mute restore failed (%d)\n",
				     err);
	chip->zxr.line_in_prepared = false;
}

void z_line_in_restore(struct creative_chip *chip)
{
	mutex_lock(&chip->z.mutex);
	zxr_line_in_restore_locked(chip);
	mutex_unlock(&chip->z.mutex);
}

static int zxr_setup_headphones(struct creative_chip *chip)
{
	bool was_valid = chip->zxr.hp_gain_valid;
	bool was_high = chip->zxr.hp_high_gain;
	/* Direct left the ACM relay, DAC2PORT and 600 Ohm exactly as they are. */
	bool same_relay = chip->z.output == Z_OUTPUT_DIRECT && chip->zxr.direct_hp;
	int err = 0;

	if (!same_relay) {
		/*
		 * Windows HP relay: front off, surround on, HP amp on. The
		 * 600 ohm load is a user property (06-gpio-relay.md 4.3), so
		 * re-apply the request instead of forcing it low. Do it while
		 * the ACM amp is still muted; on any failure mute the amp and
		 * the pin rather than leaving an unknown load live.
		 */
		err = z_gpio_command(chip, 0x002);
		err = err ?: z_gpio_command(chip, 0x103);
		err = err ?: zxr_apply_headphone_load(chip);
		err = err ?: z_gpio_command(chip, 0x105);
		err = err ?: z_param(chip, 0x0d, 0x21); /* DAC2PORT: headphones */
		if (err)
			zxr_force_amps_off(chip);
		zxr_headphone_gain_notify(chip, was_valid, was_high);
	}
	err = err ?: z_scp(chip, 0x8f, 0x01, 0); /* EQ bypass attenuation */
	err = err ?: z_set_volume(chip, chip->z.volume);
	err = err ?: z_outfx_restore(chip, false);
	err = err ?: z_set_output_pin(chip, ZXR_ACM_HP_PIN, ZXR_HEADPHONE_PIN_ON);
	if (err)
		return err;
	return z_scp(chip, 0x96, 0x3a, 0); /* release DSP mute last */
}

static int zxr_select_rca(struct creative_chip *chip)
{
	int err;

	/*
	 * Windows speaker order: mute the ACM HP amp first, set DAC2PORT,
	 * then unmute the front RCA amp last (06-gpio-relay.md 4.2).
	 *
	 * Surround stays 0x103: the report's 0x003 speaker value is ambiguous
	 * on a default ZxR because ctHda.inf sets HeadphoneAlwaysDual=1, which
	 * may skip the mode-3 GPIO branch entirely (06-gpio-relay.md 4.1 and
	 * 9.1). Do not change it without a Windows trace.
	 *
	 * Do not touch the 600 ohm relay: it is an independent user property
	 * (06-gpio-relay.md 4.3) and must survive a Speakers selection.
	 */
	err = z_gpio_command(chip, 0x005);        /* HP amp off first */
	err = err ?: z_param(chip, 0x0d, 0x24);   /* DAC2PORT: speakers */
	err = err ?: z_gpio_command(chip, 0x103); /* surround on */
	err = err ?: z_gpio_command(chip, 0x102); /* front on last */
	if (err)
		zxr_force_amps_off(chip);
	return err;
}

static int zxr_enable_rca_pins(struct creative_chip *chip)
{
	int err;

	err = z_write(chip, ZXR_FRONT_PIN, AC_VERB_SET_EAPD_BTLENABLE,
			AC_EAPDBTL_EAPD);
	return err ?: z_set_output_pin(chip, ZXR_FRONT_PIN, AC_PINCTL_OUT_EN);
}

/*
 * Experimental Direct-on-ACM-headphones selection. This mirrors the relay
 * and DAC2PORT part of zxr_setup_headphones() but deliberately leaves the DSP
 * muted: Direct bypasses the DSP, so only the converter's stream and the
 * analog pin/relay may carry audio. The pin itself stays muted until the
 * Direct route has been verified, then zxr_enable_acm_hp_pins() opens it.
 */
static int zxr_select_acm_hp(struct creative_chip *chip)
{
	bool was_valid = chip->zxr.hp_gain_valid;
	bool was_high = chip->zxr.hp_high_gain;
	int err;

	/*
	 * Windows ZxR headphone relay: GPIO 2 low, 3 high, 5 high. Keep the
	 * user's 600 ohm request (06-gpio-relay.md 4.3) and apply it while the
	 * ACM amp is still muted; on failure mute the amp and the pin.
	 */
	err = z_gpio_command(chip, 0x002);
	err = err ?: z_gpio_command(chip, 0x103);
	err = err ?: zxr_apply_headphone_load(chip);
	err = err ?: z_gpio_command(chip, 0x105);
	err = err ?: z_param(chip, 0x0d, 0x21); /* DAC2PORT: headphones */
	if (err)
		zxr_force_amps_off(chip);
	zxr_headphone_gain_notify(chip, was_valid, was_high);
	return err;
}

static int zxr_enable_acm_hp_pins(struct creative_chip *chip)
{
	return z_set_output_pin(chip, ZXR_ACM_HP_PIN, ZXR_HEADPHONE_PIN_ON);
}

/* Center/LFE and rear surround are only opened for layouts that use them;
 * 2.0 keeps the previous front-RCA-only pin state. */
static int z_enable_speaker_pins(struct creative_chip *chip)
{
	u8 cfg = chip->z.speaker_cfg;
	int err;

	err = zxr_enable_rca_pins(chip);
	if (cfg == Z_SPK_2_0)
		err = err ?: z_set_output_pin(chip, ZXR_CENTER_LFE_PIN, 0);
	else
		err = err ?: z_set_output_pin(chip, ZXR_CENTER_LFE_PIN,
						AC_PINCTL_OUT_EN);
	if (cfg < Z_SPK_4_0)
		return err ?: z_set_output_pin(chip, ZXR_REAR_SURR_PIN, 0);
	return err ?: z_set_output_pin(chip, ZXR_REAR_SURR_PIN,
					 AC_PINCTL_OUT_EN);
}

static int zxr_setup_speakers(struct creative_chip *chip)
{
	/* Direct from the RCA side already has the speaker relay and DAC2PORT. */
	bool same_relay = chip->z.output == Z_OUTPUT_DIRECT && !chip->zxr.direct_hp;
	int err = 0;

	if (!same_relay)
		err = zxr_select_rca(chip);
	err = err ?: z_scp(chip, 0x96, 0x1f, 0); /* bypass speaker EQ */
	err = err ?: z_set_volume(chip, chip->z.volume);
	/* The outfx restore sends the speaker block too (levels, delays, bass
	 * redirect, full range), still inside the output mute. */
	err = err ?: z_outfx_restore(chip, true);
	err = err ?: z_enable_speaker_pins(chip);
	return err ?: z_speaker_mute(chip, false);
}

int z_setup_output(struct creative_chip *chip, bool speakers)
{
	return speakers ? zxr_setup_speakers(chip) : zxr_setup_headphones(chip);
}

#define ZXR_PLAYBACK_STREAM	0x14
#define ZXR_DIRECT_REF_STREAM	0x07
#define ZXR_DSP_PLAYBACK_STREAM	0x0c
#define ZXR_PLAYBACK_CP		0x48
#define ZXR_RCA_SRC_CP		0x91
#define ZXR_RCA_SRC_CTL		0x18a020
#define ZXR_SRC_CLOCK_96	0x43
#define ZXR_SRC_CLOCK_192	0x83
#define ZXR_DIRECT_MAX_PAIRS	16

int z_set_dsp_playback_ref(struct creative_chip *chip, bool on)
{
	enum z_dsp_playback_ref target = on ? Z_DSP_REF_OWNED : Z_DSP_REF_ABSENT;
	int refs, host, wuh, expected, actual, err, command_err;
	u8 bindings;

	lockdep_assert_held(&chip->z.mutex);
	if (chip->z.dsp_playback_ref == target)
		return 0;
	/* Binds of DAC 0x02 and What U Hear can each contribute one ref.
	 * zxr_mutex excludes new binds once their firmware work is idle.
	 */
	refs = z_idle_stream_refs(chip, CREATIVE_XRAM_STREAM0C_REFS);
	if (refs < 0 || refs >= U8_MAX)
		return refs < 0 ? refs : -EIO;
	host = creative_8051_xram_byte(chip, CREATIVE_XRAM_STREAM_REFS(0x05));
	wuh = creative_8051_xram_byte(chip, CREATIVE_XRAM_STREAM_REFS(0x0b));
	if (host < 0 || wuh < 0 || host == U8_MAX || wuh == U8_MAX ||
	    refs < !!host + !!wuh)
		return -EIO;
	bindings = (host ? BIT(0) : 0) | (wuh ? BIT(1) : 0);
	if (chip->z.dsp_playback_ref == Z_DSP_REF_UNKNOWN) {
		if (bindings != chip->z.dsp_ref_bindings)
			return -EAGAIN;
		if (refs == chip->z.dsp_ref_floor)
			chip->z.dsp_playback_ref = Z_DSP_REF_ABSENT;
		else if (refs == chip->z.dsp_ref_floor + 1)
			chip->z.dsp_playback_ref = Z_DSP_REF_OWNED;
		else
			return -EIO;
		if (chip->z.dsp_playback_ref == target)
			return 0;
	}
	if ((on && refs >= U8_MAX - 1) || (!on && refs <= !!host + !!wuh))
		return -EIO;
	if (on && !refs) {
		err = z_param(chip, CONTROL_PARAM_STREAM_ID, ZXR_DSP_PLAYBACK_STREAM);
		err = err ?: z_param(chip, CONTROL_PARAM_STREAMS_CHANNELS, 6);
		if (err)
			return err;
	}
	/* What U Hear can hold a separate firmware reference to this stream. */
	expected = refs + (on ? 1 : -1);
	chip->z.dsp_ref_floor = on ? refs : expected;
	chip->z.dsp_ref_bindings = bindings;
	command_err = z_stream(chip, ZXR_DSP_PLAYBACK_STREAM, on);
	err = read_poll_timeout(creative_8051_xram_byte, actual,
				actual == expected || creative_dead(chip), 1000, 100000,
				false, chip, CREATIVE_XRAM_STREAM0C_REFS);
	if (!err && command_err && actual == expected)
		actual = z_idle_stream_refs(chip, CREATIVE_XRAM_STREAM0C_REFS);
	if (!err && actual == expected && !creative_dead(chip)) {
		chip->z.dsp_playback_ref = target;
		return 0;
	}
	chip->z.dsp_playback_ref = Z_DSP_REF_UNKNOWN;
	dev_warn_ratelimited(chip->dev,
			     "ZxR: cannot verify DSP playback references (%d -> %d, expected %d)\n",
			     refs, actual, expected);
	return command_err ?: err ?: -EIO;
}

int zxr_direct_clock(struct creative_chip *chip, bool high_rate)
{
	u8 target = high_rate ? ZXR_SRC_CLOCK_192 : ZXR_SRC_CLOCK_96;
	unsigned int unsteady = 0;
	u32 active;
	int err;

	/*
	 * Clock/rate switch plus the external DAC's range select. The reset
	 * pulse that an earlier revision sent here (pins 5/2/3 low, pin 0 low,
	 * then pin 0 high) is not backed by any capture and drives GPIO pin 0
	 * on a live card; the Windows INF's 192KSR_SelPin (GPIO 4) is part of
	 * the rate switch, so drive it after the clock write.
	 */
	err = creative_chipio_read_pair(chip, ZXR_RCA_SRC_CTL, &active, &unsteady);
	if (err || active == U32_MAX)
		return err ?: -EIO;
	chip->z.src_clock = 0;
	err = z_rate(chip, ZXR_RCA_SRC_CP, high_rate ? ZXR_SR_192 : ZXR_SR_96);
	err = err ?: z_param(chip, CONTROL_PARAM_STREAM_ID, ZXR_DIRECT_REF_STREAM);
	err = err ?: z_param(chip, CONTROL_PARAM_STREAM_DEST_CONN, ZXR_RCA_SRC_CP);
	err = err ?: zxr_write_src_clock(chip, target);
	err = err ?: z_gpio_command(chip, high_rate ? 0x104 : 0x004);
	if (!err)
		chip->z.src_clock = target;
	return err;
}

static int zxr_direct_copy_routes(struct creative_chip *chip, unsigned int pairs,
				  bool high_rate)
{
	struct z_route_entry entries[ZXR_DIRECT_MAX_PAIRS];
	DECLARE_BITMAP(seen, ZXR_ROUTE_WORDS);
	unsigned int n = 0, i, unsteady = 0;
	int src, dest, err;

	bitmap_zero(seen, ZXR_ROUTE_WORDS);
	err = creative_8051_wait_idle_q(chip, "ZxR Direct router", true);
	if (err)
		return err;
	mutex_lock(&chip->replay_mutex);
	err = z_check_idle_queue(chip);
	if (err)
		goto out;
	err = -EIO;
	src = creative_8051_xram_byte_locked(chip, 0x1578 + ZXR_DIRECT_REF_STREAM);
	dest = creative_8051_xram_byte_locked(chip, 0x1578 + ZXR_PLAYBACK_STREAM);
	while (src != 0xff && dest != 0xff) {
		u32 from, to;

		if (src < 0 || dest < 0 || n >= ARRAY_SIZE(entries) ||
		    test_and_set_bit(src, seen) || test_and_set_bit(dest, seen))
			goto out;
		if (creative_chipio_read_pair(chip, 0x190000 + 4 * src, &from, &unsteady) ||
		    creative_chipio_read_pair(chip, 0x190000 + 4 * dest, &to, &unsteady) ||
		    (from >> 18) || (to >> 18) || !(from & BIT(16)) || !(to & BIT(16)))
			goto out;
		entries[n++] = (struct z_route_entry){ dest, (to & ~0xffU) | (from & 0xff) };
		src = creative_8051_xram_byte_locked(chip, CREATIVE_XRAM_SLOT_NEXT + src);
		dest = creative_8051_xram_byte_locked(chip, CREATIVE_XRAM_SLOT_NEXT + dest);
	}
	/* At 192 kHz the reference list ends before the destination does. */
	if (n != pairs || src != 0xff || dest < 0 ||
	    (dest != 0xff && (!high_rate || test_bit(dest, seen))))
		goto out;
	for (i = 0; i < n; i++) {
		u32 addr = 0x190000 + 4 * entries[i].slot;
		u32 actual;

		if (creative_dsp_chipio_write(chip, addr, entries[i].value) ||
		    creative_chipio_read_pair(chip, addr, &actual, &unsteady) ||
		    actual != entries[i].value)
			goto out;
	}
	err = creative_dsp_chipio_write(chip, CREATIVE_RT_APPLY, 1);
out:
	creative_dsp_chipio_addr_invalidate();
	mutex_unlock(&chip->replay_mutex);
	return err;
}

int zxr_direct_route(struct creative_chip *chip, unsigned int rate)
{
	u8 cp_rate;
	unsigned int pairs;
	int err;

	switch (rate) {
	case 44100:
		cp_rate = ZXR_SR_44_1;
		pairs = 6;
		break;
	case 48000:
		cp_rate = ZXR_SR_48;
		pairs = 6;
		break;
	case 88200:
		cp_rate = ZXR_SR_88_2;
		pairs = 8;
		break;
	case 96000:
		cp_rate = ZXR_SR_96;
		pairs = 4;
		break;
	case 192000:
		cp_rate = ZXR_SR_192;
		pairs = 8;
		break;
	default:
		return -EINVAL;
	}
	err = z_playback_route(chip, 0, cp_rate);
	return err ?: zxr_direct_copy_routes(chip, pairs, rate == 192000);
}

/* Family hook: pick the card's Direct output pin pair. */
int z_select_direct_output(struct creative_chip *chip, bool hp)
{
	return hp ? zxr_select_acm_hp(chip) : zxr_select_rca(chip);
}
