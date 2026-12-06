// SPDX-License-Identifier: GPL-2.0-or-later
// AE-9 bring-up after the firmware: the start-up tail, the post-boot
// head-unit/DAC replay and the health summary. Included by creative_core.c.
static void ae9_post_fw(struct creative_chip *chip)
{
	struct ae_tail tail;
	unsigned int dbg = 0;
	int ret;

	CREATIVE_HOOK(chip, post_fw, chip);
	/*
	 * No DBGCNTL writes here: the verb log shows dspload_image() already
	 * starts the DSP exactly as Windows does (read 0xfff83cf0, write
	 * 0xfff83c00, write 0xfff83c0f). Writing 0xfff83c00 again on the
	 * running DSP clears its run bits. While it runs, DBGCNTL reads back
	 * values like 0x004d0000; Windows never reads it at that point.
	 */
	creative_dsp_chipio_read(chip, 0x100e30, &dbg);
	dev_info(chip->dev, "fw_split: DBGCNTL (running) 0x%08x\n", dbg);

	if (chip->hs_done) {
		dev_info(chip->dev, "fw_split: boot handshake already run (hs_immediate)\n");
	} else {
		ret = creative_dsp_boot_handshake(chip);
		dev_info(chip->dev, "fw_split: boot handshake %s (%d)\n",
			 ret ? "INCOMPLETE" : "complete", ret);
	}

	/* the tail enables stream 0x18 once (tail_engine_streams()): a
	 * card that was running still holds references from the earlier run,
	 * which would swallow that enable (no connection, DSP mode and even
	 * Direct Mode silent: Kaiba 0.12.4). Release them first, so the tail
	 * connects from 0 as on a cold card (which reads 0 here). The same for
	 * 0x0c (the tail enables it blindly, as Windows) and the streams that
	 * hold 0x0c references (0x05, 0x0b): every count here is left over
	 * (the init table's params 2/0/1 = 0 already released the 8051's own,
	 * and nothing is bound yet), so this load starts at 0x0c = 1 */
	creative_streams_drain_locked(chip, "before the start-up tail, left by an earlier run");

	ae9_tail_run(chip, &tail);
	creative_dsp_chipio_read(chip, 0x100e30, &dbg);
	dev_info(chip->dev,
		 "fw_split: tail replay done: %u SCP msgs (%u failed, %u skipped, %u dropped), %u verbs (%u failed); DBGCNTL 0x%08x\n",
		 tail.msgs, tail.msg_err, tail.msg_skipped, tail.msg_dropped, tail.verbs,
		 tail.verb_err, dbg);
	creative_dsp_health(chip, dbg);
	creative_dsp_alive_log(chip, "boot");
	ae_tail_resend(chip, &tail);

	/*
	 * Windows' Direct Mode start-up: its init connects stream 0x18 (DSP out
	 * -> DACs), then, with Direct Mode the saved setting, reads its count
	 * and stops it (FUN_00032ee8 -> FUN_00039a48(0) -> FUN_00034250; capture
	 * 6 seq 5184-5196, 19 of 19 Direct-mode boots). Our tail is Windows'
	 * DSP-mode boot path and every start-up of ours begins direct (DSP mode
	 * switches in with the first stream), so do the same; DSP mode on
	 * connects it again. Then the DAC-port allocator: an allocation left on
	 * connection point 0xd1 (stream 0x18's ROM default: a refused select at
	 * an earlier first load connected it there; the router busy poll stops that)
	 * holds DAC groups 1-3 until a power-off and makes the 8051's own
	 * DSP-mode routing fail. Only stream 0x18 can hold 0xd1, so with its
	 * count at 0 the 8051's own port free (0x713 0xd1: ROM E4A6 -> 656D ->
	 * 6FFF) releases it (uv87: cfg 0x19 -> 0x18, groups 0x0e -> 0x00, and
	 * the 8051 routed DSP mode itself after). Logged at every load.
	 */
	if (chip->corb_buf && !chip->dsp_active) {
		int d0, d1, g, d1a, ga, refs, k;
		u32 r;

		/* the tail's last 8051 jobs first, then the "before" bytes */
		creative_8051_wait_idle(chip, "after the start-up tail");
		d0 = creative_8051_xram_byte(chip, 0x1058);
		d1 = creative_8051_xram_byte(chip, 0x1059);
		g = creative_8051_xram_byte(chip, 0x1107);
		creative_stream18_drain(chip, "start-up in Direct Mode, as Windows");
		refs = creative_8051_xram_byte(chip, CREATIVE_XRAM_STREAM18_REFS);
		d1a = creative_8051_xram_byte(chip, 0x1059);
		ga = creative_8051_xram_byte(chip, 0x1107);
		/* cp 0xc1 shares the config byte: only with nothing on 0xc0-0xcf */
		if (refs == 0 && d1a > 0 && (d1a & 3) &&
		    creative_8051_xram_byte(chip, 0x1106) == 0) {
			int before = d1a, gb = ga;

			for (k = 0; k < 4 && d1a > 0 && (d1a & 3); k++) {
				creative_8051_wait_idle(chip, "before the 0xd1 port free");
				creative_corb_send_verb_sync(chip, 0x115713d1, &r);
				d1a = creative_8051_xram_byte(chip, 0x1059);
			}
			ga = creative_8051_xram_byte(chip, 0x1107);
			if (d1a >= 0 && !(d1a & 3))
				dev_info(chip->dev, "router: freed a DAC allocation left on connection point 0xd1 (an earlier first load): cfg 0x%02x -> 0x%02x, DAC groups 0x%02x -> 0x%02x\n",
					 before, d1a, gb & 0xff, ga & 0xff);
			else
				dev_warn(chip->dev, "router: could not free the DAC allocation on connection point 0xd1 (cfg %d): DSP mode routes it itself (stream 0x18); a power-off clears it\n",
					 d1a);
		}
		/* -1 = a read failed; counters add up since the driver loaded */
		dev_info(chip->dev, "router: after the start-up tail: 0xd0 cfg %d, 0xd1 cfg %d, DAC groups %d; stream 0x18 drained to %d, now 0xd1 cfg %d, DAC groups %d (router chip param verbs since load: %u waited for it to be idle, %u refused and resent, %u lost)\n",
			 d0, d1, g, refs, d1a, ga, chip->r51_waited, chip->r51_refused, chip->r51_lost);
	}

	/* Windows' post-boot BAR2 activity: CA0113 commands, head-unit SPI
	 * frames (incl. the "-SP-" speaker label), GPIO writes */
	ae9_post_dsp_setup(chip);
	/* the replay switched phantom power off (f0 05 03 02 01 00); hold
	 * "on" requests off for a while, see hu_phantom_put */
	chip->hu_phantom_req = -1;
	chip->hu_phantom_hold = jiffies + CREATIVE_PHANTOM_HOLD_S * HZ;
	chip->rt_ff_logged = false;
	chip->rt_direct_swept = false;
}

