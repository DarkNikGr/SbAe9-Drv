// SPDX-License-Identifier: GPL-2.0-or-later
// AE-9 post-boot head-unit/DAC replay. Card-local; included at the point in
// creative_seq_run.c where the shared helpers it uses are defined.
/* ------------------------------------------------------------------ */
/* The head unit and the DACs: the set-up after the DSP's start	  */
/* ------------------------------------------------------------------ */

/*
 * Windows' BAR2 activity after the DSP's boot handshake and before its first
 * playback (cold-boot capture vm_capture_coldboot_20261101_160959, CORB
 * writes #2480-2842): 333 steps, each a DAC command, a BAR2 write or a
 * head-unit frame. The driver checks before each step that the card is still
 * on the bus (an ASMedia-bridge card went quiet here, bugzilla 219552 round
 * 3c) and names the step it stopped at; struct creative_post counts them (and
 * checks the count at the end against CREATIVE_POST_STEPS, the number its log
 * line prints).
 */
#define CREATIVE_POST_STEPS		333

/* BAR2 registers of the set-up (docs/DECODED-SEQUENCES.md) */
#define CREATIVE_BAR2_PIN_FN		0x100	/* bits 3:0: pins 4-7 alternate function (1) or GPIO (0) */
#define CREATIVE_BAR2_CA0113_CMD	0x20c	/* the CA0113 command register (dsp.c ca0113_cmd()) */
#define CREATIVE_BAR2_GPIO_OE	0x304	/* GPIO output enable, a bit per pin */
#define CREATIVE_BAR2_I2C_CON	0x800	/* the DACs' I2C master (Synopsys DW_apb_i2c): IC_CON */
#define CREATIVE_BAR2_I2C_TAR	0x804	/* IC_TAR: the DAC's address = the CA0113 group */
#define CREATIVE_BAR2_I2C_ENABLE	0x86c	/* IC_ENABLE */
#define CREATIVE_BAR2_UART_DATA	0xc00	/* the head unit's UART (DW_apb_uart): data; divisor low */
#define CREATIVE_BAR2_UART_IER	0xc04	/* interrupt enable; divisor high */
#define CREATIVE_BAR2_UART_LSR	0xc14	/* line status: bit 0 = a byte received */
#define CREATIVE_BAR2_UART_LCR	0xc0c	/* line control: bit 7 = divisor latch */

/*
 * the head unit's first frame: up to ~1 s of tries, 100 ms apart (a card
 * without a head unit pays this once at load)
 */
#define CREATIVE_HU_FIRST_TRIES	10

struct creative_post {
	struct creative_chip *chip;
	unsigned int step;		/* steps sent */
	char type;			/* the last one: 'C' DAC command, 'W' write, 'S' frame */
	u16 off;			/* its DAC group or BAR2 offset (0 for a frame) */
	u32 val;			/* its register << 8 | value, or the value written */
	bool gone;
	unsigned int frames, noreply, cmds, writes;
};

/* the next step may go: false once the card is gone (said once, naming the step) */
static bool post_step(struct creative_post *p, char type, u16 off, u32 val)
{
	if (p->gone)
		return false;
	if (creative_gone(p->chip, "post-boot head-unit replay")) {
		p->gone = true;
		if (!p->step) {	/* "last step sent": the first one's own, as before */
			p->type = type;
			p->off = off;
			p->val = val;
		}
		dev_err(p->chip->dev,
			"post_windows: card gone before step %u of %u; last step sent: %c 0x%x = 0x%x\n",
			p->step + 1, CREATIVE_POST_STEPS, p->type, p->off, p->val);
		return false;
	}
	p->step++;
	p->type = type;
	p->off = off;
	p->val = val;
	return true;
}

/* a DAC command step */
static void post_dac(struct creative_post *p, u8 group, u8 reg, u8 val)
{
	if (!post_step(p, 'C', group, reg << 8 | val))
		return;
	hu_dac(p->chip, group, reg, val);
	p->cmds++;
}

/* BAR2 write steps: 8, 16, 32 bits */
static void post_write8(struct creative_post *p, u16 off, u8 val)
{
	if (!post_step(p, 'W', off, val))
		return;
	creative_ext_writeb(p->chip, off, val);
	p->writes++;
}

static void post_write32(struct creative_post *p, u16 off, u32 val)
{
	if (!post_step(p, 'W', off, val))
		return;
	creative_ext_writel(p->chip, off, val);
	p->writes++;
}

/* a GPIO step (16 bits, as hu_gpio()) */
static void post_gpio(struct creative_post *p, u8 pin, bool on)
{
	u16 val = (on ? 0x100 : 0) | pin;

	if (!post_step(p, 'W', CREATIVE_BAR2_GPIO, val))
		return;
	creative_ext_writew(p->chip, CREATIVE_BAR2_GPIO, val);
	p->writes++;
}

/*
 * Bytes waiting in the head-unit UART before its first frame (with the
 * board-D0 step the head unit is powered seconds earlier, as in Windows):
 * read them out (0xc14 bit 0 = a byte received, 0xc00 the byte), so that
 * the first reply is the head unit's answer. Returns the count.
 */
static unsigned int hu_drain(struct creative_chip *chip)
{
	unsigned int n = 0;

	while (n < 64 && (creative_ext_readl(chip, CREATIVE_BAR2_UART_LSR) & 0x01)) {
		creative_ext_readl(chip, CREATIVE_BAR2_UART_DATA);
		n++;
	}
	return n;
}

/*
 * A head-unit frame step. Before the first: the UART read out. The first
 * frame (the head unit's identify) waits until the head unit answers, before
 * its set-up frames: without the board-D0 step the first 10 frames, the
 * attach frame 03 03 05 03 03 among them, went unanswered on one card (0.12.4
 * on 2026-11-10, a 0.12.5 cold boot on 2026-11-12): register 5 stayed 00 and
 * the XLR mic silent until the attach frame was resent. With the step the
 * head unit answered at the first try; this is the fallback. A frame without
 * a reply is remembered (its number and command, the first 8: debugfs
 * "state"). Returns whether the step went.
 */
static bool post_frame(struct creative_post *p, const struct creative_hu_frame *f)
{
	struct creative_chip *chip = p->chip;
	int n;

	if (!post_step(p, 'S', 0, 0))
		return false;
	if (!p->frames) {
		unsigned int stale = hu_drain(chip);

		if (stale)
			dev_info(chip->dev, "post_windows: %u byte%s waiting from the head unit, read out\n",
				 stale, stale == 1 ? "" : "s");
	}
	n = hu_frame(chip, f);
	if (!p->frames && n < 0) {
		unsigned int tries = 1;

		while (n < 0 && tries < CREATIVE_HU_FIRST_TRIES) {
			msleep(100);
			n = hu_frame(chip, f);
			tries++;
		}
		dev_info(chip->dev, "post_windows: head unit %s its first frame after %u tries\n",
			 n < 0 ? "did not answer" : "answered", tries);
	}
	if (n < 0) {
		if (p->noreply < ARRAY_SIZE(chip->hu_noreply_idx)) {
			chip->hu_noreply_idx[p->noreply] = p->frames + 1;
			chip->hu_noreply_head[p->noreply] = f->d[1] << 8 | f->d[2];
		}
		p->noreply++;
	}
	p->frames++;
	return true;
}

/*
 * The head unit's frames of Windows' set-up and poll (meanings: its UART
 * protocol, decoded in docs/DECODED-SEQUENCES.md; Windows' names from CtxHda)
 */
static const struct creative_hu_frame hu_identify = { 4, { 0xf0, 0x81, 0x00, 0xf7 } };

/* memory unlock, two parts ("Acm1", "1mcA"), and the relock */
static const struct creative_hu_frame hu_unlock1 = {
	8, { 0xf0, 0x54, 0x04, 'A', 'c', 'm', '1', 0xf7 }
};

static const struct creative_hu_frame hu_unlock2 = {
	8, { 0xf0, 0x54, 0x04, '1', 'm', 'c', 'A', 0xf7 }
};

static const struct creative_hu_frame hu_relock = {
	8, { 0xf0, 0x54, 0x04, 0x11, 0x11, 0x11, 0x11, 0xf7 }
};

/* the attach marker at 0x2000: read 4 bytes; write 0xdeadc0de (attached) */
static const struct creative_hu_frame hu_marker_read = {
	7, { 0xf0, 0xd5, 0x03, 0x00, 0x20, 0x04, 0xf7 }
};

static const struct creative_hu_frame hu_marker_write = {
	11, { 0xf0, 0x55, 0x07, 0x00, 0x20, 0x04, 0xde, 0xc0, 0xad, 0xde, 0xf7 }
};

/* attach: register 5 bits 0-1 set (Windows sends it once, when it finds the head unit) */
static const struct creative_hu_frame hu_attach = {
	7, { 0xf0, 0x03, 0x03, 0x05, 0x03, 0x03, 0xf7 }
};

/*
 * the knob's long press 3000 ms (AcmEncoderLongPressMs), its filter window
 * 100..500 (AcmEncoderFilterWinMin/Max), the SBX button's long press 5000 ms
 * (AcmSBXLongPressMs)
 */
static const struct creative_hu_frame hu_knob_long = {
	7, { 0xf0, 0x32, 0x03, 0x02, 0xb8, 0x0b, 0xf7 }
};

static const struct creative_hu_frame hu_knob_filter = {
	8, { 0xf0, 0x43, 0x04, 0x64, 0x00, 0xf4, 0x01, 0xf7 }
};

static const struct creative_hu_frame hu_sbx_long = {
	7, { 0xf0, 0x32, 0x03, 0x01, 0x88, 0x13, 0xf7 }
};

/* phantom power off; the SBX light off, the knob light on; the headphone jack off */
static const struct creative_hu_frame hu_phantom_off = {
	7, { 0xf0, 0x05, 0x03, 0x02, 0x01, 0x00, 0xf7 }
};

static const struct creative_hu_frame hu_sbx_light_off = { 6, { 0xf0, 0x22, 0x02, 0x01, 0x00, 0xf7 } };
static const struct creative_hu_frame hu_knob_light_on = { 6, { 0xf0, 0x22, 0x02, 0x02, 0x01, 0xf7 } };
static const struct creative_hu_frame hu_jack_off = { 7, { 0xf0, 0x03, 0x03, 0x02, 0x00, 0x40, 0xf7 } };

/* the display text: "AE-9", or 8 spaces (blank) */
static const struct creative_hu_frame hu_label_ae9 = {
	13, { 0xf0, 0x11, 0x09, 'A', 'E', '-', '9', 0, 0, 0, 0, 0, 0xf7 }
};

static const struct creative_hu_frame hu_label_blank = {
	13, { 0xf0, 0x11, 0x09, ' ', ' ', ' ', ' ', ' ', ' ', ' ', ' ', 0x00, 0xf7 }
};

/* the poll's queries: knob, status 2 and 7, phantom power, press reports 1-3 */
static const struct creative_hu_frame hu_knob_query = { 4, { 0xf0, 0xc2, 0x00, 0xf7 } };
static const struct creative_hu_frame hu_status2 = { 5, { 0xf0, 0x83, 0x01, 0x02, 0xf7 } };
static const struct creative_hu_frame hu_status7 = { 5, { 0xf0, 0x83, 0x01, 0x07, 0xf7 } };
static const struct creative_hu_frame hu_status85 = { 5, { 0xf0, 0x85, 0x01, 0x02, 0xf7 } };
static const struct creative_hu_frame hu_press1 = { 5, { 0xf0, 0xb1, 0x01, 0x01, 0xf7 } };
static const struct creative_hu_frame hu_press2 = { 5, { 0xf0, 0xb1, 0x01, 0x02, 0xf7 } };
static const struct creative_hu_frame hu_press3 = { 5, { 0xf0, 0xb1, 0x01, 0x03, 0xf7 } };

/*
 * Windows' head-unit poll (the cold capture: one every ~500 ms): identify;
 * the attach marker read between the unlock and the relock; the knob,
 * status 2, 2, 7, phantom power, status 2, 7; the press reports of items
 * 1-3. The set-up after the DSP's start sends it 15 times (post_poll()),
 * the heartbeat every 500 ms (core.c ae9_hb_windows(), which reads
 * the replies: knob, buttons, plugs, the marker). Windows always got the
 * same replies with the knob untouched, so a reply that changes is an event.
 */
const struct creative_hu_frame *const ae9_hu_poll[] = {
	&hu_identify,
	&hu_unlock1, &hu_unlock2, &hu_marker_read, &hu_relock,
	&hu_knob_query, &hu_status2, &hu_status2, &hu_status7, &hu_status85,
	&hu_status2, &hu_status7,
	&hu_press1, &hu_press2, &hu_press3,
};

/* every user loops to the count: a frame left out would be a NULL one */
static_assert(ARRAY_SIZE(ae9_hu_poll) == CREATIVE_HU_POLL_FRAMES);

/* the poll's frames 1-4: the marker read with its unlock and relock */
#define CREATIVE_HU_POLL_MARKER	1
#define CREATIVE_HU_POLL_MARKER_N	4

/*
 * Steps 1-37 (#2480-): the front DAC's speaker THD table, the master trim
 * at 0 dB, DAC 48/1d = 0x80; GPIO pin 3 on (twice), every GPIO pin an
 * output (four times), pins 4-7 to GPIO with the output enable again (four
 * times); the DACs' I2C master (Synopsys DW_apb_i2c) off, master mode,
 * on, master mode, target 0x48, the CA0113 command register idle-set;
 * GPIO pin 5 on (the head unit's power); both DACs muted; pin 2 off, DAC
 * 48/1d = 0x40, pin 3 on, pin 1 off
 */
static void post_gpio_i2c(struct creative_post *p)
{
	unsigned int i;

	post_dac(p, CREATIVE_DAC_FRONT, ES9038_THD_BYPASS, 0x00);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_THD_C2, 0x00);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_THD_C2 + 1, 0x00);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_THD_C3, 0x00);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_THD_C3 + 1, 0x00);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_MASTER_TRIM, 0xff);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_MASTER_TRIM + 1, 0xff);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_MASTER_TRIM + 2, 0xff);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_MASTER_TRIM + 3, 0x7f);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_GPIO_INVERT, 0x80);
	post_gpio(p, 3, true);
	post_gpio(p, 3, true);
	for (i = 0; i < 4; i++)
		post_write8(p, CREATIVE_BAR2_GPIO_OE, 0xff);
	for (i = 0; i < 4; i++) {
		post_write8(p, CREATIVE_BAR2_PIN_FN, 0x00);
		post_write8(p, CREATIVE_BAR2_GPIO_OE, 0xff);
	}
	post_write32(p, CREATIVE_BAR2_I2C_ENABLE, 0);
	post_write32(p, CREATIVE_BAR2_I2C_CON, 0x6b);
	post_write32(p, CREATIVE_BAR2_I2C_ENABLE, 1);
	post_write32(p, CREATIVE_BAR2_I2C_CON, 0x6b);
	post_write32(p, CREATIVE_BAR2_I2C_TAR, CREATIVE_DAC_FRONT);
	post_write32(p, CREATIVE_BAR2_CA0113_CMD, 0x00800005);
	post_gpio(p, 5, true);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_FILTER_MUTE, 0x81);
	post_dac(p, CREATIVE_DAC_REAR, SABRE9006_MODE_CTL, 0x07);
	post_gpio(p, 2, false);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_GPIO_INVERT, 0x40);
	post_gpio(p, 3, true);
	post_gpio(p, 1, false);
}

/*
 * Steps 38-65: the DACs' set-up. The front DAC (ES9038Q2M): 32-bit I2S
 * input, sync 0x02, S/PDIF input DATA2, automute off, de-emphasis/volume
 * ramp 0x40, both GPIOs forced-high outputs, 48/1d = 0x40, sync 0x06 (init
 * lock speed), DPLL bandwidth 0x5f, master trim 0 dB, soft start 0x8a,
 * muted with the start-up filter (0x81), volume 0 dB both, sync 0x02. The
 * rear DAC (SABRE9006A): master trim ff ff 00 70 (-1.16 dB), channels 0, 1,
 * 6, 7 at -127.5 dB (not wired to a jack, uv53), volume config 0x7f, muted.
 */
static void post_dac_setup(struct creative_post *p)
{
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_INPUT_SELECT, 0xc0);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_SYNC_CONFIG, 0x02);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_SPDIF_SELECT, 0x20);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_AUTOMUTE_TIME, 0x00);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_DEEMPH_RAMP, 0x40);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_GPIO_CONFIG, 0xff);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_GPIO_INVERT, 0x40);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_SYNC_CONFIG, 0x06);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_DPLL, 0x5f);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_MASTER_TRIM, 0xff);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_MASTER_TRIM + 1, 0xff);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_MASTER_TRIM + 2, 0xff);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_MASTER_TRIM + 3, 0x7f);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_SOFT_START, 0x8a);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_FILTER_MUTE, 0x81);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_VOLUME_L, 0x00);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_VOLUME_R, 0x00);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_SYNC_CONFIG, 0x02);
	post_dac(p, CREATIVE_DAC_REAR, SABRE9006_MASTER_TRIM, 0xff);
	post_dac(p, CREATIVE_DAC_REAR, SABRE9006_MASTER_TRIM + 1, 0xff);
	post_dac(p, CREATIVE_DAC_REAR, SABRE9006_MASTER_TRIM + 2, 0x00);
	post_dac(p, CREATIVE_DAC_REAR, SABRE9006_MASTER_TRIM + 3, 0x70);
	post_dac(p, CREATIVE_DAC_REAR, SABRE9006_VOLUME(0), 0xff);
	post_dac(p, CREATIVE_DAC_REAR, SABRE9006_VOLUME(1), 0xff);
	post_dac(p, CREATIVE_DAC_REAR, SABRE9006_VOLUME(6), 0xff);
	post_dac(p, CREATIVE_DAC_REAR, SABRE9006_VOLUME(7), 0xff);
	post_dac(p, CREATIVE_DAC_REAR, SABRE9006_VOLUME_CONFIG, 0x7f);
	post_dac(p, CREATIVE_DAC_REAR, SABRE9006_MODE_CTL, 0x07);
}

/*
 * Steps 66-70: the head unit's UART (Synopsys DW_apb_uart, 16550 layout):
 * the divisor latch on, divisor 0x000d (24 MHz / (16 x 13) = 115384 baud),
 * 8 data bits, no parity, 1 stop; GPIO pin 5 on
 */
static void post_uart(struct creative_post *p)
{
	/* not busy before the latch goes on, as Windows' set-baud (i2c.c; 0.12.13) */
	if (!p->gone)
		creative_uart_wait_idle(p->chip, true);
	post_write32(p, CREATIVE_BAR2_UART_LCR, 0x83);
	post_write32(p, CREATIVE_BAR2_UART_DATA, 0x0d);
	post_write32(p, CREATIVE_BAR2_UART_IER, 0x00);
	post_write32(p, CREATIVE_BAR2_UART_LCR, 0x03);
	post_gpio(p, 5, true);
}

/*
 * Steps 71-91: Windows' head-unit set-up when it finds the head unit
 * (FUN_0003fe68 pushes it when the 0x2000 marker reads 0xaaaaaaaa; the
 * replay always sends it): identify; unlock, the marker read, relock; unlock,
 * the marker set to 0xdeadc0de, relock; attach; the knob's and SBX button's
 * long-press times and the knob filter; phantom power off; the SBX light
 * off, the knob light on; the headphone jack off (speakers); "AE-9" (blank
 * when the display was switched off before a sleep; else held 4.6 s, as
 * Windows); the knob LED steady; status queries 2 and 7
 */
static void post_hu_setup(struct creative_post *p)
{
	bool display = p->chip->hu_display;

	post_frame(p, &hu_identify);
	post_frame(p, &hu_unlock1);
	post_frame(p, &hu_unlock2);
	post_frame(p, &hu_marker_read);
	post_frame(p, &hu_relock);
	post_frame(p, &hu_unlock1);
	post_frame(p, &hu_unlock2);
	post_frame(p, &hu_marker_write);
	post_frame(p, &hu_relock);
	post_frame(p, &hu_attach);
	post_frame(p, &hu_knob_long);
	post_frame(p, &hu_knob_filter);
	post_frame(p, &hu_sbx_long);
	post_frame(p, &hu_phantom_off);
	post_frame(p, &hu_sbx_light_off);
	post_frame(p, &hu_knob_light_on);
	post_frame(p, &hu_jack_off);
	if (post_frame(p, display ? &hu_label_ae9 : &hu_label_blank) && display)
		ae9_hu_hold(p->chip);
	post_frame(p, &hu_blink_off);
	post_frame(p, &hu_status2);
	post_frame(p, &hu_status7);
}

/*
 * Steps 92-101: GPIO pin 4 on (the card's LED); both DACs unmuted (the
 * filter bits are dsp.c's: the user's "DAC Filter"), the six channels'
 * volume at -36 dB (0x48: the front pair, the rear DAC's 4/5 = C/Sub and
 * 2/3 = Rear, uv53); the knob LED steady
 */
static void post_unmute(struct creative_post *p)
{
	post_gpio(p, 4, true);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_FILTER_MUTE, 0x80);
	post_dac(p, CREATIVE_DAC_REAR, SABRE9006_MODE_CTL, 0x06);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_VOLUME_L, 0x48);
	post_dac(p, CREATIVE_DAC_FRONT, ES9038_VOLUME_R, 0x48);
	post_dac(p, CREATIVE_DAC_REAR, SABRE9006_VOLUME(4), 0x48);
	post_dac(p, CREATIVE_DAC_REAR, SABRE9006_VOLUME(5), 0x48);
	post_dac(p, CREATIVE_DAC_REAR, SABRE9006_VOLUME(2), 0x48);
	post_dac(p, CREATIVE_DAC_REAR, SABRE9006_VOLUME(3), 0x48);
	post_frame(p, &hu_blink_off);
}

/*
 * One of Windows' head-unit polls (ae9_hu_poll[], as the heartbeat
 * sends it): GPIO pin 5 on, then its frames; without marker, the marker read
 * and its unlock and relock left out (Windows skipped them in 2 of the 15
 * polls of this window). Windows ended its polls 9-15 with the output's name
 * ("-SP-", once its 4.6 s "AE-9" hold was over): those 7 frames are left out
 * (the driver's table already left them out; the heartbeat shows the name
 * after its own hold; sent back to back here they hid "AE-9" at once).
 */
static void post_poll(struct creative_post *p, bool marker)
{
	unsigned int i;

	post_gpio(p, 5, true);
	for (i = 0; i < CREATIVE_HU_POLL_FRAMES; i++) {
		if (!marker && i >= CREATIVE_HU_POLL_MARKER &&
		    i < CREATIVE_HU_POLL_MARKER + CREATIVE_HU_POLL_MARKER_N)
			continue;
		post_frame(p, ae9_hu_poll[i]);
	}
}

/*
 * The head unit's set-up sent again (core.c ae9_hu_reattach(): the
 * attach marker read 0xaaaaaaaa in a poll, the head unit powered up again or
 * got the stop frame, uv55), as Windows sends it then (FUN_0003fe68, only
 * when the marker reads 0xaaaaaaaa), from post_hu_setup()'s marker write on,
 * built from the current state (uv56: the start-up's "speakers" jack frame
 * left headphones without their amp): unlock, the marker set, relock;
 * attach; the long-press times and the knob filter; phantom power off; the
 * SBX light off, the knob light as it is (light); the headphone jack, on
 * only for headphones without Line Out Virtualization (jack_on); "AE-9" with
 * its 4.6 s hold only with the display on (Windows). Returns the number of
 * frames without a reply.
 */
int ae9_hu_setup_again(struct creative_chip *chip, bool light, bool jack_on,
				bool display)
{
	const struct creative_hu_frame knob_light = {
		6, { 0xf0, 0x22, 0x02, 0x02, light ? 1 : 0, 0xf7 }
	};
	const struct creative_hu_frame jack = {
		7, { 0xf0, 0x03, 0x03, 0x02, jack_on ? 0x40 : 0x00, 0x40, 0xf7 }
	};
	int lost = 0;

	lost += hu_frame(chip, &hu_unlock1) < 0;
	lost += hu_frame(chip, &hu_unlock2) < 0;
	lost += hu_frame(chip, &hu_marker_write) < 0;
	lost += hu_frame(chip, &hu_relock) < 0;
	lost += hu_frame(chip, &hu_attach) < 0;
	lost += hu_frame(chip, &hu_knob_long) < 0;
	lost += hu_frame(chip, &hu_knob_filter) < 0;
	lost += hu_frame(chip, &hu_sbx_long) < 0;
	lost += hu_frame(chip, &hu_phantom_off) < 0;
	lost += hu_frame(chip, &hu_sbx_light_off) < 0;
	lost += hu_frame(chip, &knob_light) < 0;
	lost += hu_frame(chip, &jack) < 0;
	if (display) {
		lost += hu_frame(chip, &hu_label_ae9) < 0;
		ae9_hu_hold(chip);
	}
	return lost;
}

/*
 * Windows' head unit and DAC set-up after the DSP's boot handshake, as one
 * sequence (the post-boot "replay"; Windows' post-DSP block): the GPIO and
 * the DACs' I2C master, the DACs' set-up, the head unit's UART, its set-up,
 * the DACs unmuted, then the 15 polls Windows made before its first
 * playback. Then the summary line; the frame count and the unanswered
 * frames stay for debugfs "state". From ae9_post_fw() (core.c) at
 * every bring-up that loaded the firmware; process context, sleeps (the DAC
 * commands, the head unit's replies, the first frame's retries).
 */
void ae9_post_dsp_setup(struct creative_chip *chip)
{
	struct creative_post p = { .chip = chip };
	unsigned int i;

	post_gpio_i2c(&p);
	post_dac_setup(&p);
	post_uart(&p);
	post_hu_setup(&p);
	post_unmute(&p);
	for (i = 0; i < 15; i++)
		post_poll(&p, i != 9 && i != 12);
	if (p.gone)
		return;
	WARN_ON_ONCE(p.step != CREATIVE_POST_STEPS);
	chip->hu_boot_frames = p.frames;
	chip->hu_noreply_n = p.noreply;
	dev_info(chip->dev,
		 "post_windows: %u SPI frames (%u without reply), %u CA0113 commands, %u writes\n",
		 p.frames, p.noreply, p.cmds, p.writes);
}

