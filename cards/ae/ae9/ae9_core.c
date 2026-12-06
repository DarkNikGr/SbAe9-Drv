// SPDX-License-Identifier: GPL-2.0-or-later
// Sound Blaster AE-9 board entry. Card-local: no AE-7/ZxR code here.
// Included by cards/ae/ae_core_family.c at the end of creative_core.c.

/* the AE-9: no ops, every capability (the code as in a release build) */
const struct creative_board creative_board_ae9 = {
	.subsys = CREATIVE_SUBSYS_AE9,
	.name = "Sound Blaster AE-9",
	.caps = CREATIVE_CAP_ALL,
	.bar2_id = CREATIVE_BOARD_ID_AE9,
};


/* --- ES9038Q2M DAC filter (AE-9 only) ------------------------------- */
/*
 * "DAC Filter": the ES9038Q2M's digital filter.  Register 7 bits 7:5
 * select it; 0x80 (Apodizing Fast) is Windows' boot filter.  The seven
 * modes from the DarkNikGr driver (PR #2), with Creative's names. Each pick also sets the second DAC (SABRE9006A)
 * register 14 "FIR Rolloff" (0x49/0x0e) bit 0: 0 only for Slow Roll Off,
 * 1 (its power-on value) for the rest. Verified in a Windows capture of
 * all seven, 2026-11-07 (capture 6, section 14; notes 33/33v): per click
 * Windows reads and writes 48/07, then reads and writes 49/0e.
 */
#define DAC_FILTER_MASK			0xe0
/*
 * Item 0 is the default, then the Creative app's order. The old control
 * was Default/Fast/Slow; alsactl restores a saved name that no longer
 * exists as item 0 (seen 2026-11-08: "Default" came back as item 0), so
 * item 0 must be Windows' filter.
 */
#define DAC_FILTER_DEFAULT_INDEX	0	/* 0x80, Windows' boot filter */

static const char * const dac_filter_names[] = {
	"Apodizing Fast Roll Off",
	"Fast Roll Off",
	"Slow Roll Off",
	"Fast Roll Off - Minimum Phase",
	"Slow Roll Off - Minimum Phase",
	"Hybrid Fast Roll Off",
	"Brick Wall",
};

static const u8 dac_filter_values[] = {
	0x80, 0x00, 0x20, 0x40, 0x60, 0xc0, 0xe0,
};

#define DAC_FILTER_SLOW_BITS		0x20	/* the one with 49/0e = 0 */

static void creative_ae9_dac_filter_apply(struct creative_chip *chip)
{
	u8 cmd[2][3];

	if (!chip->corb_buf || !chip->dsp_done)
		return;
	cmd[0][0] = 0x48;
	cmd[0][1] = 0x07;
	cmd[0][2] = (chip->dac48_07 & ~DAC_FILTER_MASK) |
		    chip->dac_filter_bits;
	cmd[1][0] = 0x49;
	cmd[1][1] = 0x0e;
	cmd[1][2] = chip->dac_filter_bits == DAC_FILTER_SLOW_BITS ? 0x00 : 0x01;
	creative_dsp_ca0113_list_quiet(chip, (const u8 (*)[3])cmd, 2);
}

static int dac_filter_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui)
{
	return snd_ctl_enum_info(ui, 1, ARRAY_SIZE(dac_filter_names),
				 dac_filter_names);
}

static int dac_filter_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);

	uv->value.enumerated.item[0] = chip->dac_filter;
	return 0;
}

static int dac_filter_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	unsigned int v = uv->value.enumerated.item[0];

	if (creative_ae9_dead(chip))
		return -ENODEV;

	if (v >= ARRAY_SIZE(dac_filter_values))
		return -EINVAL;
	if (v == chip->dac_filter)
		return 0;
	chip->dac_filter = v;
	chip->dac_filter_bits = dac_filter_values[v];
	creative_ae9_dac_filter_apply(chip);
	return 1;
}

static const struct snd_kcontrol_new dac_filter_control = {
	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
	.name = "DAC Filter",
	.access = SNDRV_CTL_ELEM_ACCESS_READWRITE,
	.info = dac_filter_info,
	.get = dac_filter_get,
	.put = dac_filter_put,
};


void ae9_dac_filter_init(struct creative_chip *chip)
{
	chip->dac_filter = DAC_FILTER_DEFAULT_INDEX;
	chip->dac_filter_bits = dac_filter_values[DAC_FILTER_DEFAULT_INDEX];
}

void ae9_dac_filter_reapply(struct creative_chip *chip)
{
	creative_ae9_dac_filter_apply(chip);
}

int ae9_dac_filter_add(struct creative_chip *chip)
{
	return snd_ctl_add(chip->card, snd_ctl_new1(&dac_filter_control, chip));
}

/* --- AE-9 head unit, microphone and health ------------------------- */
#define HU_AE9_HOLD_MS	4600

#define HU_SBX_LONG_MS	5000

#define HU_PLUG_SETTLE_MS	1500	/* plug must hold still this long */

#define HU_AMP_SETTLE_MS	1000	/* amp bit must disagree this long (2+ full polls) */

#define HU_AMP_TRIES		3	/* jack frame resends before giving up */

#define HU_VOL_RESENDS		3	/* volume lists the DACs refused: resends */

#define HU_FAST_MS		40U

#define HU_ATT_DEFAULT	0x48	/* Windows' boot volume, -36.0 dB */

#define HU_SP_TICKS	10	/* Windows shows "-SP-" ~5 s, then the volume */

#define HU_REATTACH_TRIES	3

static bool hu_auto_switch;
module_param(hu_auto_switch, bool, 0444);
MODULE_PARM_DESC(hu_auto_switch, "Start with \"Head Unit Auto Switch\" on: plugging into the head unit's 3.5 mm headphone jack switches to headphones, unplugging back to speakers (default off: plugs only log)");

static bool mic_boost_30;
module_param(mic_boost_30, bool, 0444);
MODULE_PARM_DESC(mic_boost_30, "Mic Gain: also offer +30 dB (the amp's top step; Windows stops at +20 dB; for quiet mics, normal speech clips) (0 = no, default; 1 = yes)");

static const DECLARE_TLV_DB_SCALE(hu_vol_tlv, -12700, 50, 0);

static const struct snd_kcontrol_new hu_controls[] = {
	{
		.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
		.name = "Head Unit Playback Volume",
		.access = SNDRV_CTL_ELEM_ACCESS_READWRITE |
			  SNDRV_CTL_ELEM_ACCESS_TLV_READ,
		.info = hu_vol_info,
		.get = hu_vol_get,
		.put = hu_vol_put,
		.tlv.p = hu_vol_tlv,
	},
	{
		.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
		.name = "Head Unit Playback Switch",
		.info = snd_ctl_boolean_mono_info,
		.get = hu_mute_get,
		.put = hu_mute_put,
	},
};


static const DECLARE_TLV_DB_SCALE(mic_boost_tlv, 0, 1000, 0);

const struct snd_kcontrol_new mic_boost_control = {
	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
	.name = "Mic Gain Capture Volume",
	.access = SNDRV_CTL_ELEM_ACCESS_READWRITE | SNDRV_CTL_ELEM_ACCESS_TLV_READ,
	.info = mic_boost_info,
	.get = mic_boost_get,
	.put = mic_boost_put,
	.tlv.p = mic_boost_tlv,
};


static const DECLARE_TLV_DB_SCALE(mic_level_tlv, -9000, 100, 1);

const struct snd_kcontrol_new mic_level_control = {
	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
	.name = "Capture Volume",
	.access = SNDRV_CTL_ELEM_ACCESS_READWRITE | SNDRV_CTL_ELEM_ACCESS_TLV_READ,
	.info = mic_level_info,
	.get = mic_level_get,
	.put = mic_level_put,
	.tlv.p = mic_level_tlv,
};


static const struct snd_kcontrol_new hu_out_control = {
	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
	.name = "Head Unit Output",
	.info = hu_out_info,
	.get = hu_out_get,
	.put = hu_out_put,
};


static const struct snd_kcontrol_new hu_disp_control = {
	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
	.name = "Head Unit Display",
	.info = snd_ctl_boolean_mono_info,
	.get = hu_disp_get,
	.put = hu_disp_put,
};


static const struct snd_kcontrol_new hu_plug_controls[3] = {
	{ .iface = SNDRV_CTL_ELEM_IFACE_MIXER, .name = "Head Unit 3.5mm Phones Plugged",
	  .access = SNDRV_CTL_ELEM_ACCESS_READ | SNDRV_CTL_ELEM_ACCESS_VOLATILE,
	  .info = snd_ctl_boolean_mono_info, .get = hu_plug_get, .private_value = 0x20 },
	{ .iface = SNDRV_CTL_ELEM_IFACE_MIXER, .name = "Head Unit 3.5mm Mic Plugged",
	  .access = SNDRV_CTL_ELEM_ACCESS_READ | SNDRV_CTL_ELEM_ACCESS_VOLATILE,
	  .info = snd_ctl_boolean_mono_info, .get = hu_plug_get, .private_value = 0x10 },
	{ .iface = SNDRV_CTL_ELEM_IFACE_MIXER, .name = "Head Unit Phantom Power",
	  .access = SNDRV_CTL_ELEM_ACCESS_READWRITE | SNDRV_CTL_ELEM_ACCESS_VOLATILE,
	  .info = snd_ctl_boolean_mono_info, .get = hu_plug_get, .put = hu_phantom_put,
	  .private_value = 0x01 },
};


static const struct snd_kcontrol_new hu_auto_control = {
	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
	.name = "Head Unit Auto Switch",
	.info = snd_ctl_boolean_mono_info,
	.get = hu_auto_get,
	.put = hu_auto_put,
};


void creative_ae9_hu_ae9_hold(struct creative_chip *chip)
{
	chip->hu_ae9_hold = true;
	chip->hu_ae9_until = jiffies + msecs_to_jiffies(HU_AE9_HOLD_MS);
}


void creative_ae9_hu_frame_note(struct creative_chip *chip, int ret, u8 cmd, u8 why,
				u32 a, u32 b)
{
	unsigned int k;

	chip->hu_frames++;
	if (ret >= 0)
		return;
	if (why < ARRAY_SIZE(chip->hu_misses))
		chip->hu_misses[why]++;
	k = chip->hu_miss_pos++ % ARRAY_SIZE(chip->hu_miss_ring);
	chip->hu_miss_ring[k].at = jiffies ?: 1;
	chip->hu_miss_ring[k].cmd = cmd;
	chip->hu_miss_ring[k].why = why;
	chip->hu_miss_ring[k].a = a;
	chip->hu_miss_ring[k].b = b;
}


static void creative_ae9_hu_miss_show(struct seq_file *m, struct creative_chip *chip)
{
	static const char *const why[] = { "transmit FIFO full", "no reply", "no f0", "short" };
	unsigned int i, n = min_t(unsigned int, chip->hu_miss_pos, ARRAY_SIZE(chip->hu_miss_ring));

	seq_printf(m, "head unit frames: %llu sent, unanswered: %u no reply, %u no f0, %u short, %u transmit FIFO full\n",
		   chip->hu_frames, chip->hu_misses[CREATIVE_HU_MISS_NONE], chip->hu_misses[CREATIVE_HU_MISS_NOF0],
		   chip->hu_misses[CREATIVE_HU_MISS_SHORT], chip->hu_misses[CREATIVE_HU_MISS_TXFULL]);
	for (i = 0; i < n; i++) {
		unsigned int k = (chip->hu_miss_pos - 1 - i) % ARRAY_SIZE(chip->hu_miss_ring);
		u32 a = chip->hu_miss_ring[k].a, b = chip->hu_miss_ring[k].b;

		if (chip->hu_miss_ring[k].why == CREATIVE_HU_MISS_TXFULL)
			seq_printf(m, "  %lu s ago: frame %02x, %s after %u bytes, status 0x%02x\n",
				   (jiffies - chip->hu_miss_ring[k].at) / HZ, chip->hu_miss_ring[k].cmd,
				   why[0], a, b & 0xff);
		else
			seq_printf(m, "  %lu s ago: frame %02x, %s: %u bytes kept, %u skipped (first %02x), echo after f7 %02x, status %02x%s\n",
				   (jiffies - chip->hu_miss_ring[k].at) / HZ, chip->hu_miss_ring[k].cmd,
				   why[min_t(u8, chip->hu_miss_ring[k].why, 3)], a & 0xff, (a >> 8) & 0xff,
				   (a >> 16) & 0xff, a >> 24, b & 0xff,
				   b >> 8 ? ", line error" : "");
	}
}


static void creative_ae9_dac_i2c_show(struct seq_file *m, struct creative_chip *chip)
{
	const struct ae9_dac_i2c *s = &chip->dac_i2c;

	seq_printf(m, "DAC I2C: 0x48 %u/%u not acknowledged, 0x49 %u/%u, 0x30 %u/%u, other %u/%u; after the bring-up %u; retried %u (got through %u); unfinished %u; card off the bus %u; reads not acknowledged %u",
		   s->nack[0], s->cmds[0], s->nack[1], s->cmds[1], s->nack[2], s->cmds[2],
		   s->nack[3], s->cmds[3], s->late, s->retried, s->recovered, s->unfinished,
		   s->gone, s->read_bad);
	if (s->last_at && s->last_rd)
		seq_printf(m, "; last NACK read %02x/%02x %lu s ago",
			   s->last_grp, s->last_reg, (jiffies - s->last_at) / HZ);
	else if (s->last_at)
		seq_printf(m, "; last NACK write %02x/%02x = 0x%02x %lu s ago",
			   s->last_grp, s->last_reg, s->last_val, (jiffies - s->last_at) / HZ);
	if (s->last_at && s->last_src)
		seq_printf(m, ", 0x880 = 0x%x", s->last_src);
	if (s->abrt_src)
		seq_puts(m, "; dacabrt on");
	seq_putc(m, '\n');
}


static void creative_ae9_acm_work(struct work_struct *work)
{
	struct creative_chip *chip =
		container_of(work, struct creative_chip, acm_work.work);

	if (READ_ONCE(chip->unloading))
		return;

	/*
	 * The head unit sets itself up from its own MCU firmware; Windows
	 * sends it no I2C init (both MMIO captures), and ours disrupted it.
	 * Windows' post-boot replay (creative_ae9_post_dsp_setup) did the
	 * rest, so only the heartbeat runs here, without the GPIO4 toggle.
	 */
	dev_info(chip->dev, "ACM work: post_windows, heartbeat only (no GPIO4 toggle)\n");
	if (acm_heartbeat_ms) {
		queue_delayed_work(chip->wq, &chip->hb_work,
				      msecs_to_jiffies(acm_heartbeat_ms));
	}
}


static void creative_ae9_hu_apply_volume(struct creative_chip *chip)
{
	static const u8 regs[6][2] = {
		{ 0x48, 0x0f }, { 0x48, 0x10 }, { 0x49, 0x04 },
		{ 0x49, 0x05 }, { 0x49, 0x02 }, { 0x49, 0x03 },
	};
	u8 att = chip->hu_mute ? 0xff : chip->hu_att;
	u8 cmds[6][3];
	int i;

	for (i = 0; i < 6; i++) {
		cmds[i][0] = regs[i][0];
		cmds[i][1] = regs[i][1];
		cmds[i][2] = att;
	}
	if (!creative_dsp_ca0113_list_quiet(chip, cmds, 6))
		chip->hu_vol_fails = 0;
	else if (chip->hu_vol_fails <= HU_VOL_RESENDS && ++chip->hu_vol_fails > HU_VOL_RESENDS)
		dev_warn(chip->dev, "head unit: the DACs did not acknowledge volume att 0x%02x (I2C NACK), %u resends; left until a volume change gets through\n",
			 att, HU_VOL_RESENDS);
	/* mute changes always; each volume step only with debug=1 */
	if (chip->hu_mute != chip->hu_mute_logged) {
		chip->hu_mute_logged = chip->hu_mute;
		dev_info(chip->dev, "head unit: %s\n", chip->hu_mute ? "muted" : "unmuted");
	}
	creative_dbg(chip, "head unit: volume att 0x%02x (%s)\n", att,
		 chip->hu_mute ? "muted" : "on");
}


static void creative_ae9_hu_vol_resend(struct creative_chip *chip)
{
	if (!chip->hu_vol_fails || chip->hu_vol_fails > HU_VOL_RESENDS || creative_ae9_dead(chip))
		return;
	creative_dbg(chip, "head unit: volume not acknowledged by the DACs: sent again (%u of %u)\n",
		chip->hu_vol_fails, HU_VOL_RESENDS);
	creative_ae9_hu_apply_volume(chip);
}


static void creative_ae9_hu_amp_track(struct creative_chip *chip, u8 st)
{
	bool want = chip->hu_output && !chip->lo_virt_phys;

	if (!chip->hu_status_valid || chip->hu_unattached || chip->hu_reattach_try ||
	    !!(st & 0x40) == want) {
		chip->hu_amp_since = 0;
		if (chip->hu_status_valid && !!(st & 0x40) == want)
			chip->hu_amp_try = 0;
		return;
	}
	if (!chip->hu_amp_since) {
		chip->hu_amp_since = jiffies | 1;	/* 0 = agrees */
		chip->hu_amp_tick = chip->hu_ticks;
		return;
	}
	/* 1 s, and two full polls since whose marker checks read attached */
	if (time_before(jiffies, chip->hu_amp_since + msecs_to_jiffies(HU_AMP_SETTLE_MS)) ||
	    (int)(chip->hu_att_tick - chip->hu_amp_tick) < 2)
		return;
	chip->hu_amp_since = 0;			/* a new 1 s after a resend */
	if (chip->hu_amp_try < HU_AMP_TRIES) {
		chip->hu_amp_fix = true;
	} else if (chip->hu_amp_try == HU_AMP_TRIES) {
		chip->hu_amp_try++;		/* said once */
		dev_warn(chip->dev, "head unit: headphone amp still reads %s after %u jack frame resends; leaving it until it agrees again\n",
			 want ? "off" : "on", HU_AMP_TRIES);
	}
}


static void creative_ae9_hu_amp_hold(struct creative_chip *chip)
{
	chip->hu_amp_since = 0;
	chip->hu_amp_fix = false;
	chip->hu_amp_try = HU_AMP_TRIES + 1;	/* as after the warning, without it */
}


static void creative_ae9_hu_amp_fix(struct creative_chip *chip)
{
	bool want = chip->hu_output && !chip->lo_virt_phys;
	u8 f[7] = { 0xf0, 0x03, 0x03, 0x02, want ? 0x40 : 0x00, 0x40, 0xf7 }, resp[24];

	chip->hu_amp_fix = false;
	chip->hu_amp_try++;
	creative_spi_frame_win(chip, f, sizeof(f), resp, sizeof(resp));
	dev_info(chip->dev, "head unit: headphone amp read %s for over %u ms on %s: jack frame sent again (%u of %u)\n",
		 want ? "off" : "on", HU_AMP_SETTLE_MS,
		 want ? "headphones" : chip->hu_output ?
		 "headphones on the card's RCA out" : "speakers",
		 chip->hu_amp_try, HU_AMP_TRIES);
}


static int creative_ae9_hu_parse(struct creative_chip *chip, const u8 *r,
				 int n, int *press_ms)
{
	if (r[1] == 0xc2 && n >= 6 && r[4])
		return r[3] ? -r[4] : r[4];
	if (r[1] == 0x83 && n >= 6 && r[3] == 0x02) {
		bool down = !(r[4] & 0x80);

		if (creative_debug >= 2 && (!chip->hu_status_valid ||
				 r[4] != (chip->hu_status | (chip->hu_btn_down ? 0 : 0x80))))
			dev_info(chip->dev, "hu_debug: 83 02 status 0x%02x\n", r[4]);
		u8 st = r[4] & 0x7f;
		u8 chg = chip->hu_status_valid ? st ^ chip->hu_status : 0x31;

		if (chg & 0x20)
			dev_info(chip->dev, "head unit: 3.5 mm headphone plug %s\n",
				 (st & 0x20) ? "out" : "in");
		if (chg & 0x10)
			dev_info(chip->dev, "head unit: 3.5 mm mic plug %s\n",
				 (st & 0x10) ? "out" : "in");
		/* headphone plug change: the auto switch (when on) acts on it
		 * once it has held still. Not on the first read at bring-up. */
		if ((chg & 0x20) && chip->hu_status_valid) {
			chip->hu_plug_pending = true;
			chip->hu_plug_at = jiffies;
		}
		/* tell the plug controls' readers */
		if ((chg & 0x20) && chip->hu_plug_ctl[0])
			snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE,
				       &chip->hu_plug_ctl[0]->id);
		if ((chg & 0x10) && chip->hu_plug_ctl[1])
			snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE,
				       &chip->hu_plug_ctl[1]->id);
		/* bit 0 clears while phantom power is on: the head unit's own
		 * button, no host command (WINDOWS-CAPTURE-ANALYSIS §29) */
		if (chg & 0x01) {
			dev_info(chip->dev, "head unit: phantom power %s\n",
				 (st & 0x01) ? "off" : "on");
			if (chip->hu_plug_ctl[2])
				snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE,
					       &chip->hu_plug_ctl[2]->id);
		}
		/* bit 6 (headphone amp) follows every output switch: not logged */
		if (chg & ~0x7b)
			dev_info(chip->dev, "head unit: status 0x%02x (other bits changed: 0x%02x)\n",
				 r[4], chg & ~0x7b);
		/* bit 3 = SBX button, 1 while held (b5 -> bd, found live
		 * 2026-11-04): act on the press */
		/* SBX acts on the press report (b1 01 01, below), on release,
		 * as Windows: a 5 s hold switches the display instead */
		if (chip->hu_status_valid && (chg & 0x08) && (st & 0x08))
			creative_dbg(chip, "head unit: SBX button down\n");
		creative_ae9_hu_amp_track(chip, st);
		chip->hu_status = st;
		chip->hu_status_valid = true;

		if (chip->hu_bit7_stuck) {
			/* presses come from the b1 reports (below) until bit 7
			 * reads "not held" again; that isn't a release */
			if (!down) {
				chip->hu_bit7_stuck = false;
				chip->hu_btn_down = false;
				dev_info(chip->dev, "head unit: knob press bit back to normal\n");
			}
		} else {
			if (down && !chip->hu_btn_down) {
				chip->hu_btn_since = jiffies;
			} else if (!down && chip->hu_btn_down) {
				*press_ms = jiffies_to_msecs(jiffies - chip->hu_btn_since);
				chip->hu_btn_seen = jiffies;
			}
			chip->hu_btn_down = down;
		}
	}
	/* The b1 02 reply (full poll only) also reports presses, with the
	 * duration capped at 3000 ms; a long hold is reported at 3 s while
	 * still held. Use it only for a short press the fast poll missed:
	 * not while held, not right after a press the fast poll timed. */
	/*
	 * On headphones with the SBX light on, bit 7 can stick at "held"
	 * after a knob press (2026-11-04: 0x77 for 22 s while the b1 reports
	 * kept coming, 104/109/183 ms presses; it came back at the next SBX
	 * press, or on speakers). b1 reports a press when it ends, and the
	 * full poll reads 83 02 before b1, so a real release is always seen
	 * first: a b1 report while bit 7 still says held means it's stuck.
	 * Then take presses from b1 until bit 7 reads "not held" again. b1
	 * caps at 3000 ms and fires at 3 s while still held: a 3000 report
	 * means "held 3 s", the knob-light hold, acted on right then.
	 */
	if (r[1] == 0xb1 && n >= 8 && r[3] == 0x02 && r[4] == 0x01) {
		unsigned int ms = r[5] | (r[6] << 8);

		if (!chip->hu_bit7_stuck && chip->hu_btn_down && ms < 3000 &&
		    jiffies_to_msecs(jiffies - chip->hu_btn_since) + 100 >= ms) {
			chip->hu_bit7_stuck = true;
			dev_info(chip->dev, "head unit: knob press bit stuck at held; using the press reports\n");
		}
		if (chip->hu_bit7_stuck) {
			*press_ms = ms;
		} else if (!chip->hu_btn_down && ms < 1000 &&
			   time_after(jiffies, chip->hu_btn_seen + msecs_to_jiffies(1500))) {
			*press_ms = ms;
		}
	}
	/*
	 * Item 01 is SBX: Windows lights its LED with f0 22 02 01 <on> f7
	 * (capture 6, at each SBX toggle; item 02 is the knob's button and
	 * light). The button itself is bit 3 of the 83 01 02 status byte
	 * (above); the b1 reply for item 01 also reports each press, as for
	 * the knob: f0 b1 04 01 01 <ms lo> <ms hi> f7 (seen 2026-11-04, not
	 * needed). Item 03's b1 reply is logged, to learn what it is.
	 */
	if (r[1] == 0xb1 && n >= 8 && r[3] == 0x01 && r[4] == 0x01) {
		unsigned int ms = r[5] | (r[6] << 8);

		if (ms >= HU_SBX_LONG_MS)
			chip->hu_display_to = !chip->hu_display;
		else
			chip->hu_sbx_press = true;
		creative_dbg(chip, "head unit: SBX button %u ms\n", ms);
	}
	if (creative_debug >= 2 && r[1] == 0xb1 && n >= 8 && r[4])
		dev_info(chip->dev, "hu_debug: b1 item %u press %u ms\n",
			 r[3], r[5] | (r[6] << 8));
	if (r[1] == 0xb1 && n >= 8 && r[3] == 0x03 && r[4])
		dev_info(chip->dev, "head unit: b1 item 3 reports a press (%u ms, reply %*ph)\n",
			 r[5] | (r[6] << 8), min(n, 9), r);
	/* 83 01 07 reply (f0 83 02 07 <byte> f7, 0x0a in every capture) */
	if (r[1] == 0x83 && n >= 6 && r[3] == 0x07) {
		if (chip->hu_st07_valid && r[4] != chip->hu_st07)
			dev_info(chip->dev, "head unit: 83 07 status 0x%02x -> 0x%02x\n",
				 chip->hu_st07, r[4]);
		chip->hu_st07 = r[4];
		chip->hu_st07_valid = true;
	}
	return 0;
}


static void creative_ae9_hu_label(struct creative_chip *chip)
{
	u8 resp[24], label[13] = { 0xf0, 0x11, 0x09 };
	char text[9] = "";
	unsigned long flags;

	spin_lock_irqsave(&chip->lock, flags);	/* debugfs "hutext" writes it */
	strscpy(text, chip->hu_text, sizeof(text));
	spin_unlock_irqrestore(&chip->lock, flags);
	if (!text[0] && !chip->hu_display)
		return;			/* off: Windows sends no text either */
	if (!text[0] && chip->hu_ae9_hold) {
		/* Windows sends no text while "AE-9" is held (its text
		 * setter refuses too); then the output name, 10 polls */
		if (time_before(jiffies, chip->hu_ae9_until))
			return;
		chip->hu_ae9_hold = false;
		chip->hu_name_until = chip->hu_ticks + HU_SP_TICKS;
	}
	if (!text[0]) {			/* no "hutext" test text held */
		if (chip->hu_ticks < chip->hu_name_until)
			strscpy(text, chip->hu_output ? "-HP-" : "-SP-",
				sizeof(text));
		else if (chip->hu_mute)
			strscpy(text, "MUTE", sizeof(text));
		else
			snprintf(text, sizeof(text), "%s%u.%u",
				 chip->hu_att ? "-" : "",
				 chip->hu_att / 2, (chip->hu_att & 1) * 5);
	}
	memcpy(label + 3, text, strlen(text));
	label[12] = 0xf7;
	creative_spi_frame_win(chip, label, sizeof(label), resp, sizeof(resp));
}


static void creative_ae9_hu_route(struct creative_chip *chip, bool hp)
{
	chip->hu_amp_since = 0;		/* a fresh jack frame: the amp check starts over */
	chip->hu_amp_fix = false;
	chip->lo_virt_phys = hp && ae9_lo_virt_on(chip);
	creative_ae9_out_switch(chip, hp, chip->lo_virt_phys);
}


static void creative_ae9_hu_jack(struct creative_chip *chip, bool lo)
{
	chip->hu_amp_since = 0;		/* a fresh jack frame: the amp check starts over */
	chip->hu_amp_fix = false;
	chip->lo_virt_phys = lo;
	creative_ae9_out_jack(chip, lo);
}


static unsigned int *creative_ae9_hu_att_slot(struct creative_chip *chip)
{
	int to = chip->hu_switch_to;	/* caller holds chip->lock */

	if (to >= 0 && (unsigned int)to != chip->hu_att_for)
		return &chip->hu_att_out[to];
	return &chip->hu_att;
}


static void creative_ae9_hu_att_swap(struct creative_chip *chip, unsigned int hp)
{
	if (hp == chip->hu_att_for)
		return;
	chip->hu_att_out[chip->hu_att_for] = chip->hu_att;
	chip->hu_att = chip->hu_att_out[hp];
	chip->hu_att_for = hp;
}


static void creative_ae9_hu_switch(struct creative_chip *chip, unsigned int hp)
{
	unsigned long flags;
	u8 resp[24];

	hp = !!hp;
	if (hp == chip->hu_output)
		return;
	/* the volume first (hu_update already did it for a pending switch;
	 * the knob's switch comes here directly) */
	spin_lock_irqsave(&chip->lock, flags);
	creative_ae9_hu_att_swap(chip, hp);
	spin_unlock_irqrestore(&chip->lock, flags);
	/* native DSD (pcm_dsd): stopped and off first; the app's restart
	 * brings it up again on the new output, once the switch is done (its
	 * prepare waits on dsd_switching: it used to start DSD on the old
	 * output while the route below changed under it) */
	WRITE_ONCE(chip->dsd_switching, true);
	creative_dsd_abort(chip, "output switch");
	creative_ae9_hu_route(chip, hp);
	chip->hu_output = hp;
	creative_fx_output_changed(chip);	/* headphone profile back on */
	chip->hu_name_until = chip->hu_ticks + HU_SP_TICKS;
	creative_ae9_hu_label(chip);
	creative_ae9_hu_apply_volume(chip);
	creative_spi_frame_win(chip, (const u8[]){ 0xf0, 0x21, 0x03, 0x02, 0x00, 0x00, 0xf7 },
			       7, resp, sizeof(resp));
	creative_spi_frame_win(chip, (const u8[]){ 0xf0, 0x22, 0x02, 0x01, 0x01, 0xf7 },
			       6, resp, sizeof(resp));
	msleep(600);
	creative_spi_frame_win(chip, (const u8[]){ 0xf0, 0x22, 0x02, 0x01, 0x00, 0xf7 },
			       6, resp, sizeof(resp));
	chip->hu_sbx_led = -1;		/* left off: heartbeat resends it */
	if (chip->hu_vol_ctl)
		snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE, &chip->hu_vol_ctl->id);
	if (chip->hu_out_ctl)
		snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE, &chip->hu_out_ctl->id);
	dev_info(chip->dev, "head unit: output %s, volume att 0x%02x\n",
		 hp ? "headphones" : "speakers", chip->hu_att);
	WRITE_ONCE(chip->dsd_switching, false);
	wake_up_all(&chip->dsd_wq);
}


static void creative_ae9_hu_light(struct creative_chip *chip, unsigned int on)
{
	u8 f[6] = { 0xf0, 0x22, 0x02, 0x02, !!on, 0xf7 }, resp[24];

	chip->hu_light = !!on;
	chip->hu_light_sent = !!on;
	creative_spi_frame_win(chip, f, sizeof(f), resp, sizeof(resp));
	dev_info(chip->dev, "head unit: knob light %s\n", on ? "on" : "off");
}


static void creative_ae9_hu_display(struct creative_chip *chip, bool on)
{
	static const u8 blank[13] = { 0xf0, 0x11, 0x09, ' ', ' ', ' ', ' ',
				      ' ', ' ', ' ', ' ', 0x00, 0xf7 };
	u8 resp[24];

	chip->hu_display = on;
	chip->hu_ae9_hold = false;
	if (on)
		creative_ae9_hu_label(chip);
	else
		creative_spi_frame_win(chip, blank, sizeof(blank), resp, sizeof(resp));
	if (chip->hu_disp_ctl)
		snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE, &chip->hu_disp_ctl->id);
	dev_info(chip->dev, "head unit: display %s\n", on ? "on" : "off");
}


static void creative_ae9_hu_update(struct creative_chip *chip, int steps,
				   int press_ms)
{
	unsigned long flags;
	u8 resp[24];
	int sbx_led, to;

	if (chip->hu_sbx_press) {
		chip->hu_sbx_press = false;
		creative_fx_sbx_toggle(chip);
	}
	if (chip->hu_display_to >= 0) {
		bool on = chip->hu_display_to;

		chip->hu_display_to = -1;
		if (on != chip->hu_display)
			creative_ae9_hu_display(chip, on);
	}
	/* knob light, when it isn't what the head unit last got (after a
	 * resume): sent from here, the heartbeat, so its frames can't
	 * interleave with the poll's */
	if (chip->hu_light_sent != (int)chip->hu_light)
		creative_ae9_hu_light(chip, chip->hu_light);
	/* SBX LED: lit while the effects can run (Direct Mode off, SBX on) */
	sbx_led = !chip->fx.direct && chip->fx.sbx;
	if (sbx_led != chip->hu_sbx_led) {
		u8 f[6] = { 0xf0, 0x22, 0x02, 0x01, sbx_led, 0xf7 };
		/* the jack in use: Line Out Virtualization = speakers (00) */
		u8 mode[7] = { 0xf0, 0x03, 0x03, 0x02,
			       chip->hu_output && !chip->lo_virt_phys ? 0x40 : 0x00,
			       0x40, 0xf7 };

		/*
		 * Before each SBX light change Windows sends the output-mode
		 * frame f0 03 03 02 <00 speakers / 40 headphones> 40 f7
		 * (capture 6, ~0.4 s before each f0 22 02 01); we do the same.
		 * (It was a guess for the knob freeze, which turned out to be
		 * the stuck press bit; see hu_parse. The hu_sbx_mode option
		 * until 0.12.12.)
		 */
		creative_spi_frame_win(chip, mode, sizeof(mode), resp, sizeof(resp));
		if (creative_spi_frame_win(chip, f, sizeof(f), resp, sizeof(resp)) > 0) {
			chip->hu_sbx_led = sbx_led;
			creative_dbg(chip, "head unit: SBX light %s\n",
				 sbx_led ? "on" : "off");
		}
	}

	/* auto switch: once per plug change, after it settles; a knob or
	 * control switch made afterwards stands until the next plug change */
	if (chip->hu_plug_pending &&
	    time_after_eq(jiffies, chip->hu_plug_at + msecs_to_jiffies(HU_PLUG_SETTLE_MS))) {
		int want = !(chip->hu_status & 0x20);
		bool sw = false;

		chip->hu_plug_pending = false;
		spin_lock_irqsave(&chip->lock, flags);
		if (chip->hu_auto_hp && chip->hu_switch_to < 0 &&
		    want != (int)chip->hu_output) {
			chip->hu_switch_to = want;
			sw = true;
		}
		spin_unlock_irqrestore(&chip->lock, flags);
		if (sw)
			dev_info(chip->dev, "head unit: auto switch to %s (3.5 mm headphone plug %s)\n",
				 want ? "headphones" : "speakers", want ? "in" : "out");
	}
	/* a pending switch: taken, and the volume swapped to its output, in
	 * one go (see creative_ae9_hu_att_slot) */
	spin_lock_irqsave(&chip->lock, flags);
	to = chip->hu_switch_to;
	chip->hu_switch_to = -1;
	if (to >= 0)
		creative_ae9_hu_att_swap(chip, to);
	spin_unlock_irqrestore(&chip->lock, flags);
	if (to >= 0) {
		chip->hu_reroute = false;	/* the switch routes it */
		creative_ae9_hu_switch(chip, to);
	}
	/* Line Out Virtualization or Direct Mode changed while on headphones:
	 * route the headphone mode to the jack it now belongs on */
	if (chip->hu_reroute) {
		chip->hu_reroute = false;
		if (chip->hu_output &&
		    chip->lo_virt_phys != ae9_lo_virt_on(chip)) {
			creative_ae9_hu_jack(chip, ae9_lo_virt_on(chip));
			creative_fx_output_changed(chip);	/* Windows' pass B */
			dev_info(chip->dev, "head unit: headphones on the %s\n",
				 chip->lo_virt_phys ? "card's RCA out (Line Out Virtualization)" :
				 "headphone jack");
		}
	}
	/* the headphone amp disagreed with our jack frame (hu_amp_track) */
	if (chip->hu_amp_fix)
		creative_ae9_hu_amp_fix(chip);
	/* a knob turn or button press ends "AE-9" at once (Windows keeps
	 * it; showing the change feels better) */
	if (steps || press_ms >= 0)
		chip->hu_ae9_hold = false;
	if (press_ms >= 1500 && press_ms < 3000) {
		creative_ae9_hu_switch(chip, !chip->hu_output);
		press_ms = -1;
	} else if (press_ms >= 3000) {
		creative_ae9_hu_light(chip, !chip->hu_light);
		press_ms = -1;
	} else if (press_ms >= 1000) {
		press_ms = -1;	/* between mute and switch: ignore */
	}

	if (steps) {
		/* the knob turns the output playing now (hu_att): a switch
		 * pending at this tick already ran above */
		spin_lock_irqsave(&chip->lock, flags);
		chip->hu_att = clamp_t(int, (int)chip->hu_att - steps, 0, 254);
		spin_unlock_irqrestore(&chip->lock, flags);
		chip->hu_mute = 0;
		if (chip->hu_vol_ctl)
			snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE,
				       &chip->hu_vol_ctl->id);
	}
	if (press_ms >= 0)
		chip->hu_mute = !chip->hu_mute;
	if (steps || press_ms >= 0) {
		if (chip->hu_mute_ctl)
			snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE,
				       &chip->hu_mute_ctl->id);
		chip->hu_dirty = 1;
	}
	if (!chip->hu_dirty) {
		creative_ae9_hu_vol_resend(chip);
		return;
	}
	chip->hu_dirty = 0;
	chip->hu_name_until = 0;
	creative_ae9_hu_label(chip);
	creative_ae9_hu_apply_volume(chip);
	/* Windows sends this right after a volume change */
	creative_spi_frame_win(chip, (const u8[]){ 0xf0, 0x21, 0x03, 0x02, 0x00, 0x00, 0xf7 },
			       7, resp, sizeof(resp));
}


static void creative_ae9_hb_fast(struct creative_chip *chip)
{
	static const u8 q_knob[] = { 0xf0, 0xc2, 0x00, 0xf7 };
	static const u8 q_btn[] = { 0xf0, 0x83, 0x01, 0x02, 0xf7 };
	int steps = 0, press_ms = -1, n;
	u8 resp[24];

	creative_ext_writew(chip, 0x320, 0x105);
	n = creative_spi_frame_win(chip, q_knob, sizeof(q_knob), resp, sizeof(resp));
	if (n > 0)
		steps += creative_ae9_hu_parse(chip, resp, min_t(int, n, sizeof(resp)), &press_ms);
	n = creative_spi_frame_win(chip, q_btn, sizeof(q_btn), resp, sizeof(resp));
	if (n > 0 && !chip->hu_unattached && !chip->hu_quiet)
		steps += creative_ae9_hu_parse(chip, resp, min_t(int, n, sizeof(resp)), &press_ms);
	creative_ae9_hu_update(chip, steps, press_ms);
}


static void creative_ae9_hu_reattach(struct creative_chip *chip)
{
	u8 resp[24];
	int lost;

	if (chip->hu_reattach_try >= HU_REATTACH_TRIES)
		return;		/* said so once; until the next bring-up */
	if (++chip->hu_reattach_try == HU_REATTACH_TRIES) {
		dev_warn(chip->dev, "head unit: still not set up after %u tries; leaving it until the next reload or sleep/wake\n",
			 HU_REATTACH_TRIES - 1);
		return;
	}
	/* the frames (creative_ae9_seq_run.c), "AE-9" and its hold only with the display on */
	lost = creative_ae9_hu_setup_again(chip, chip->hu_light,
					   chip->hu_output && !chip->lo_virt_phys,
					   chip->hu_display);
	creative_ae9_hu_apply_volume(chip);
	creative_spi_frame_win(chip, (const u8[]){ 0xf0, 0x21, 0x03, 0x02, 0x00, 0x00, 0xf7 },
			       7, resp, sizeof(resp));
	chip->hu_sbx_led = -1;		/* the poll sends it again */
	chip->hu_light_sent = chip->hu_light;
	chip->hu_phantom_req = -1;
	chip->hu_status_valid = false;	/* the next status read is the new base */
	chip->hu_amp_since = 0;		/* and the set-up sent the jack frame */
	chip->hu_amp_fix = false;
	chip->hu_reattaches++;
	dev_info(chip->dev, "head unit: powered up again (marker 0xaaaaaaaa): setup sent again (%s, volume att 0x%02x%s, phantom power off%s)\n",
		 chip->hu_output ? (chip->lo_virt_phys ? "headphones on the RCA out" : "headphones") : "speakers",
		 chip->hu_att, chip->hu_mute ? ", muted" : "",
		 lost ? ", some frames unanswered" : "");
}


static int creative_ae9_hu_marker(const u8 *r, int n)
{
	static const u8 head[6] = { 0xf0, 0xd5, 0x07, 0x00, 0x20, 0x04 };

	if (n != 11 || memcmp(r, head, 6) || r[10] != 0xf7)
		return -1;			/* not a clean reply: no verdict */
	return r[6] == 0xaa && r[7] == 0xaa && r[8] == 0xaa && r[9] == 0xaa;
}


static void creative_ae9_hb_windows(struct creative_chip *chip)
{
	int i, n, fails = 0, steps = 0, press_ms = -1;
	u8 resp[24];

	creative_ext_writew(chip, 0x320, 0x105);	/* GPIO pin 5 on: the head unit's power */
	/* Windows' poll frames (creative_ae9_seq_run.c, shared with the start-up's polls) */
	for (i = 0; i < CREATIVE_HU_POLL_FRAMES; i++) {
		const struct ae9_hu_frame *f = creative_ae9_hu_poll[i];

		n = creative_spi_frame_win(chip, f->d, f->len, resp, sizeof(resp));
		if (n < 0) {
			fails++;
			continue;
		}
		n = min_t(int, n, sizeof(resp));
		if (f->d[1] == 0xd5) {
			int aa = creative_ae9_hu_marker(resp, n);

			if (aa >= 0)
				chip->hu_quiet = false;	/* answering again */

			if (aa == 0) {
				chip->hu_reattach_try = 0;	/* attached */
				chip->hu_att_tick = chip->hu_ticks + 1;
			}
			/* given up: read the status as usual */
			if (aa >= 0)
				chip->hu_unattached = aa &&
					chip->hu_reattach_try < HU_REATTACH_TRIES;
			continue;
		}
		/*
		 * Its status bits while unattached aren't the jacks'; nor after it
		 * went quiet, until a marker answers: a head unit just powered up
		 * (re-power, hupause) can answer status 2 alone with 0x80, which
		 * reads as "mic plug in, phantom power on" (rc1 soak, journal
		 * entry 10). Windows: no 0x80 in 90117 status reads (36 captures).
		 * A lone marker miss (~1% of Windows' marker reads) changes nothing.
		 */
		if ((chip->hu_unattached || chip->hu_quiet) && resp[1] == 0x83)
			continue;
		steps += creative_ae9_hu_parse(chip, resp, n, &press_ms);
	}
	/*
	 * A dark head unit (unplugged, powering up) misses most frames of
	 * every poll, twice a second: say so once, and once when it answers
	 * again, instead of a line per poll (~50 lines for a 25 s unplug).
	 * A few misses in an answering poll (~1%, host load) keep their line.
	 */
	if (fails > CREATIVE_HU_POLL_FRAMES / 2) {
		if (!chip->hu_dark_polls++)
			dev_info(chip->dev, "head unit: not answering (%d/%zu poll frames); waiting for it\n",
				 fails, (size_t)CREATIVE_HU_POLL_FRAMES);
		chip->hu_quiet = true;		/* dark or powering up */
	} else {
		if (chip->hu_dark_polls)
			dev_info(chip->dev, "head unit: answering again after %u poll(s) without\n",
				 chip->hu_dark_polls);
		chip->hu_dark_polls = 0;
		if (fails)
			dev_info_ratelimited(chip->dev, "head unit: %d/%zu poll frames unanswered\n",
					     fails, (size_t)CREATIVE_HU_POLL_FRAMES);
	}
	if (chip->hu_unattached) {
		creative_ae9_hu_reattach(chip);
		chip->hu_unattached = false;	/* the next read says */
	}
	creative_ae9_hu_update(chip, steps, press_ms);
	creative_ae9_hu_label(chip);
	chip->hu_ticks++;
}


static int hu_vol_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui)
{
	ui->type = SNDRV_CTL_ELEM_TYPE_INTEGER;
	ui->count = 1;
	ui->value.integer.min = 0;
	ui->value.integer.max = 254;
	return 0;
}


static int hu_vol_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	unsigned long flags;

	spin_lock_irqsave(&chip->lock, flags);
	uv->value.integer.value[0] = 254 - *creative_ae9_hu_att_slot(chip);
	spin_unlock_irqrestore(&chip->lock, flags);
	return 0;
}


static int hu_vol_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	unsigned int att = 254 - clamp_t(long, uv->value.integer.value[0], 0, 254);
	unsigned int *slot;
	unsigned long flags;
	int changed = 0;

	if (creative_ae9_dead(chip))
		return -ENODEV;

	spin_lock_irqsave(&chip->lock, flags);
	slot = creative_ae9_hu_att_slot(chip);
	if (*slot != att) {
		*slot = att;
		/* the live volume: the heartbeat sends it; a pending
		 * output's: its switch does, nothing goes out now */
		if (slot == &chip->hu_att)
			chip->hu_dirty = 1;
		changed = 1;
	}
	spin_unlock_irqrestore(&chip->lock, flags);
	return changed;
}


static int hu_mute_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);

	uv->value.integer.value[0] = !chip->hu_mute;
	return 0;
}


static int hu_mute_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	unsigned int mute = !uv->value.integer.value[0];

	if (creative_ae9_dead(chip))
		return -ENODEV;

	if (mute == chip->hu_mute)
		return 0;
	chip->hu_mute = mute;
	chip->hu_dirty = 1;
	return 1;
}


static unsigned int mic_boost_max(struct creative_chip *chip)
{
	return mic_boost_30 && creative_has(chip, CREATIVE_CAP_AE9_MIC) ? 3 : 2;
}


static int mic_boost_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui)
{
	ui->type = SNDRV_CTL_ELEM_TYPE_INTEGER;
	ui->count = 1;
	ui->value.integer.min = 0;
	ui->value.integer.max = mic_boost_max(snd_kcontrol_chip(kc));
	return 0;
}


static int mic_boost_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);

	uv->value.integer.value[0] = chip->mic_boost;
	return 0;
}


static int mic_boost_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	unsigned int v = clamp_t(long, uv->value.integer.value[0], 0, mic_boost_max(chip));

	if (creative_ae9_dead(chip))
		return -ENODEV;

	if (v == chip->mic_boost)
		return 0;
	chip->mic_boost = v;
	creative_ae9_mic_boost_apply(chip);
	return 1;
}


static void creative_ae9_mic_boost_apply(struct creative_chip *chip)
{
	u32 resp;

	if (!chip->corb_buf)
		return;
	creative_corb_send_verb_sync(chip, 0x11236000 | chip->mic_boost, &resp);
	creative_corb_send_verb_sync(chip, 0x11235000 | chip->mic_boost, &resp);
}


void creative_ae9_mic_level_apply(struct creative_chip *chip)
{
	int db = (int)chip->mic_level - 90;
	u32 amp = chip->mic_level ? chip->mic_level : 0x80;
	u32 resp, f = creative_int_f32(chip->mic_level ? db : -90), zero = 0;

	if (!chip->corb_buf || !chip->dsp_done)
		return;
	mutex_lock(&chip->replay_mutex);
	creative_corb_send_verb_sync(chip, 0x10779700, &resp);
	creative_corb_send_verb_sync(chip, 0x10736000 | amp, &resp);
	creative_corb_send_verb_sync(chip, 0x10779800, &resp);
	creative_corb_send_verb_sync(chip, 0x10735000 | amp, &resp);
	creative_dsp_scp_send(chip, (1 << 17) | (0x20 << 8) | 0x37, &zero, 1);
	creative_dsp_scp_send(chip, (2 << 17) | (0x20 << 8) | 0x37, &f, 1);
	creative_dsp_scp_send(chip, (3 << 17) | (0x20 << 8) | 0x37, &f, 1);
	creative_dsp_chipio_addr_invalidate();
	mutex_unlock(&chip->replay_mutex);
}


static int mic_level_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui)
{
	ui->type = SNDRV_CTL_ELEM_TYPE_INTEGER;
	ui->count = 1;
	ui->value.integer.min = 0;
	ui->value.integer.max = 99;
	return 0;
}


static int mic_level_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);

	uv->value.integer.value[0] = chip->mic_level;
	return 0;
}


static int mic_level_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	unsigned int v = clamp_t(long, uv->value.integer.value[0], 0, 99);

	if (creative_ae9_dead(chip))
		return -ENODEV;

	if (v == chip->mic_level)
		return 0;
	chip->mic_level = v;
	creative_ae9_mic_level_apply(chip);
	return 1;
}


static int hu_out_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui)
{
	static const char * const names[] = { "Speakers", "Headphones" };

	return snd_ctl_enum_info(ui, 1, 2, names);
}


static int hu_out_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);

	unsigned long flags;

	spin_lock_irqsave(&chip->lock, flags);
	uv->value.enumerated.item[0] = chip->hu_switch_to >= 0 ?
				       chip->hu_switch_to : chip->hu_att_for;
	spin_unlock_irqrestore(&chip->lock, flags);
	return 0;
}


static int hu_out_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	unsigned int v = uv->value.enumerated.item[0], cur;
	unsigned long flags;

	if (creative_ae9_dead(chip))
		return -ENODEV;

	if (v > 1)
		return -EINVAL;
	spin_lock_irqsave(&chip->lock, flags);
	cur = chip->hu_switch_to >= 0 ? chip->hu_switch_to : chip->hu_att_for;
	if (v != cur)
		/* the heartbeat does the switch; back to the live output
		 * before it did = no switch */
		chip->hu_switch_to = v == chip->hu_att_for ? -1 : v;
	spin_unlock_irqrestore(&chip->lock, flags);
	if (v == cur)
		return 0;
	/* the volume control now reads the picked output's level */
	if (chip->hu_vol_ctl)
		snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE, &chip->hu_vol_ctl->id);
	return 1;
}


void creative_ae9_health_notify(struct creative_chip *chip)
{
	if (chip->health_ctl && chip->card && !chip->unloading)
		snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE, &chip->health_ctl->id);
}


static int hu_disp_get_cur(struct creative_chip *chip)
{
	return chip->hu_display_to >= 0 ? chip->hu_display_to : chip->hu_display;
}


static int hu_disp_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);

	uv->value.integer.value[0] = hu_disp_get_cur(chip);
	return 0;
}


static int hu_disp_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	int on = !!uv->value.integer.value[0];

	if (creative_ae9_dead(chip))
		return -ENODEV;

	if (on == hu_disp_get_cur(chip))
		return 0;
	chip->hu_display_to = on;	/* the heartbeat applies it */
	return 1;
}


void creative_ae9_hu_reroute_request(struct creative_chip *chip)
{
	chip->hu_reroute = true;
}


static int hu_plug_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);

	uv->value.integer.value[0] = chip->hu_status_valid &&
				     !(chip->hu_status & kc->private_value);
	return 0;
}


static int hu_phantom_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	int on = !!uv->value.integer.value[0];
	unsigned long flags;

	if (creative_ae9_dead(chip))
		return -ENODEV;

	/*
	 * No status read yet (just loaded, or the head unit was just set up
	 * again): phantom power is off, our own set-up sent it off, and
	 * the control reads off. "Off" is then no change (alsactl restore
	 * at boot failed on the -EAGAIN this returned until 0.12.14);
	 * "on" is refused like during the hold below, never queued for
	 * later.
	 */
	if (!chip->hu_status_valid) {
		if (!on)
			return 0;
		dev_info(chip->dev, "head unit: phantom power on refused, head unit status not read yet\n");
		return -EBUSY;
	}
	if (on == !(chip->hu_status & 0x01))
		return 0;
	if (on && time_before(jiffies, chip->hu_phantom_hold)) {
		dev_info(chip->dev, "head unit: phantom power on refused, too soon after start-up (%u s)\n",
			 CREATIVE_PHANTOM_HOLD_S);
		return -EBUSY;
	}
	spin_lock_irqsave(&chip->lock, flags);
	chip->hu_phantom_req = on;
	spin_unlock_irqrestore(&chip->lock, flags);
	dev_info(chip->dev, "head unit: phantom power %s requested\n", on ? "on" : "off");
	return 1;
}


static int hu_auto_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);

	uv->value.integer.value[0] = chip->hu_auto_hp;
	return 0;
}


static int hu_auto_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	bool on = !!uv->value.integer.value[0];

	if (creative_ae9_dead(chip))
		return -ENODEV;

	if (on == chip->hu_auto_hp)
		return 0;
	chip->hu_auto_hp = on;
	dev_info(chip->dev, "head unit: auto switch %s\n", on ? "on" : "off");
	return 1;
}


static void creative_ae9_hu_controls_add(struct creative_chip *chip)
{
	int i;

	CREATIVE_HOOK(chip, controls_add, chip);
	chip->hu_att = HU_ATT_DEFAULT;
	chip->hu_att_out[0] = chip->hu_att_out[1] = HU_ATT_DEFAULT;
	chip->hu_output = 0;		/* the boot replay selects speakers */
	chip->hu_att_for = 0;
	chip->hu_name_until = HU_SP_TICKS;
	chip->hu_switch_to = -1;
	chip->hu_display = true;
	chip->hu_display_to = -1;
	chip->hu_light = 1;
	chip->hu_light_sent = 1;	/* the head unit starts lit */
	chip->hu_sbx_led = -1;
	snd_ctl_add(chip->card, snd_ctl_new1(&lo_virt_control, chip));
	chip->hu_out_ctl = snd_ctl_new1(&hu_out_control, chip);
	if (snd_ctl_add(chip->card, chip->hu_out_ctl) < 0)
		chip->hu_out_ctl = NULL;
	chip->answer_ctl = snd_ctl_new1(&answer_control, chip);
	if (snd_ctl_add(chip->card, chip->answer_ctl) < 0)
		chip->answer_ctl = NULL;
	chip->rt_free_true = -1;
	chip->health_ctl = snd_ctl_new1(&health_control, chip);
	if (snd_ctl_add(chip->card, chip->health_ctl) < 0)
		chip->health_ctl = NULL;
	chip->hu_disp_ctl = snd_ctl_new1(&hu_disp_control, chip);
	if (snd_ctl_add(chip->card, chip->hu_disp_ctl) < 0)
		chip->hu_disp_ctl = NULL;
	chip->hu_vol_ctl = snd_ctl_new1(&hu_controls[0], chip);
	chip->hu_mute_ctl = snd_ctl_new1(&hu_controls[1], chip);
	/* named "Master Playback Volume" / "Switch", so PipeWire/PulseAudio
	 * use them as the hardware volume and the desktop slider and the knob
	 * move together (the hu_master option until 0.12.15: 0 kept the
	 * "Head Unit Playback ..." names) */
	if (chip->hu_vol_ctl && chip->hu_mute_ctl) {
		strscpy(chip->hu_vol_ctl->id.name, "Master Playback Volume",
			sizeof(chip->hu_vol_ctl->id.name));
		strscpy(chip->hu_mute_ctl->id.name, "Master Playback Switch",
			sizeof(chip->hu_mute_ctl->id.name));
	}
	if (snd_ctl_add(chip->card, chip->hu_vol_ctl) < 0)
		chip->hu_vol_ctl = NULL;
	if (snd_ctl_add(chip->card, chip->hu_mute_ctl) < 0)
		chip->hu_mute_ctl = NULL;
	chip->hu_auto_hp = hu_auto_switch;
	chip->hu_auto_ctl = snd_ctl_new1(&hu_auto_control, chip);
	if (snd_ctl_add(chip->card, chip->hu_auto_ctl) < 0)
		chip->hu_auto_ctl = NULL;
	for (i = 0; i < ARRAY_SIZE(hu_plug_controls); i++) {
		chip->hu_plug_ctl[i] = snd_ctl_new1(&hu_plug_controls[i], chip);
		if (snd_ctl_add(chip->card, chip->hu_plug_ctl[i]) < 0)
			chip->hu_plug_ctl[i] = NULL;
	}
}


static void creative_ae9_hb_work(struct work_struct *work)
{
	struct creative_chip *chip =
		container_of(work, struct creative_chip, hb_work.work);

	if (READ_ONCE(chip->unloading))
		return;
	CREATIVE_HOOK(chip, tick, chip);
	/* "Driver Health" [7]: at most every 30 s (cheap no-op otherwise) */
	if (chip->dsp_done && (!chip->rt_free_at ||
			       time_after(jiffies, chip->rt_free_at + 30 * HZ)))
		creative_rt_true_free(chip, false);

	if (chip->dsp_done && chip->hu_paused &&
	    time_before(jiffies, chip->hu_pause_until)) {
		queue_delayed_work(chip->wq, &chip->hb_work, msecs_to_jiffies(100));
		return;
	}
	if (chip->hu_paused) {
		chip->hu_paused = false;
		chip->hu_quiet = true;		/* it may have powered off meanwhile */
		dev_info(chip->dev, "head unit: poll resumed\n");
	}
	if (chip->dsp_done) {
		if (chip->hu_dbg_len) {
			u8 tx[48], rx[16];
			unsigned long flags;
			int k, n, j, p, f, o, r = 0;
			char hex[16 * 3 + 1];

			spin_lock_irqsave(&chip->lock, flags);
			k = chip->hu_dbg_len;
			memcpy(tx, chip->hu_dbg_tx, k);
			chip->hu_dbg_len = 0;
			spin_unlock_irqrestore(&chip->lock, flags);
			/* the frames back to back, each after the previous reply */
			for (p = 0; p < k; p += f) {
				f = tx[p + 2] + 4;	/* checked when queued */
				/* a jack frame by hand (the uv33-36 method): the amp
				 * safety net leaves it until the amp agrees again */
				if (tx[p + 1] == 0x03 && f >= 5 && tx[p + 3] == 0x02)
					creative_ae9_hu_amp_hold(chip);
				n = creative_spi_frame_win(chip, tx + p, f, rx, sizeof(rx));
				hex[0] = '\0';
				for (j = 0, o = 0; j < min(n, 16); j++)
					o += scnprintf(hex + o, sizeof(hex) - o, " %02x", rx[j]);
				dev_info(chip->dev, "huframe: sent %*ph, reply%s (%d)\n",
					 f, tx + p, n > 0 ? hex : " none", n);
				r += scnprintf(chip->dbg_result + r, sizeof(chip->dbg_result) - r,
					       "huframe reply:%s (%d)\n", n > 0 ? hex : " none", n);
			}
		}
		if (chip->hu_phantom_req >= 0) {
			u8 tx[7] = { 0xf0, 0x05, 0x03, 0x02, 0x01, 0x00, 0xf7 };
			u8 rx[8];
			unsigned long flags;

			spin_lock_irqsave(&chip->lock, flags);
			tx[5] = chip->hu_phantom_req;
			chip->hu_phantom_req = -1;
			spin_unlock_irqrestore(&chip->lock, flags);
			creative_spi_frame_win(chip, tx, sizeof(tx), rx, sizeof(rx));
		}
		if (time_after_eq(jiffies, chip->hu_next_full)) {
			chip->hu_next_full = jiffies + msecs_to_jiffies(acm_heartbeat_ms);
			creative_ae9_hb_windows(chip);
		} else {
			creative_ae9_hb_fast(chip);
		}
		if (acm_heartbeat_ms)
			queue_delayed_work(chip->wq, &chip->hb_work,
					      msecs_to_jiffies(min(HU_FAST_MS, acm_heartbeat_ms)));
		return;
	}
	/* DSP not up yet: look again later */
	if (acm_heartbeat_ms)
		queue_delayed_work(chip->wq, &chip->hb_work,
				      msecs_to_jiffies(acm_heartbeat_ms));
}

