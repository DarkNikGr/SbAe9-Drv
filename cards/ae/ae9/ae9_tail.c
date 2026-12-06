// SPDX-License-Identifier: GPL-2.0-or-later
// AE-9 start-up tail: Windows' DSP messages after the boot handshake.
// Included by creative_seq.c.
void ae9_tail_run(struct creative_chip *chip, struct ae_tail *t)
{
	struct creative_tl tl = { .c.chip = chip, .t = t };

	*t = (struct ae_tail){
		.retry = kcalloc(CREATIVE_TAIL_RETRY_MAX, sizeof(*t->retry), GFP_KERNEL),
	};
	tail_dsp_settings(&tl);
	tail_engine_start(&tl.c);
	tail_engine_streams(&tl.c);
	tail_engine_i2s(&tl.c);
	tail_engine_routes(&tl.c);
	tail_mic_channel(&tl, false);	/* entries 192-221 */
	tail_mic_channel(&tl, true);	/* entries 222-251 */
	tail_stream_start(&tl);
	tail_stream_levels(&tl);
	tail_stream_stop(&tl);
	tail_effects(&tl);
	tail_user_volume_sbx(&tl);
	tail_user_to_hp(&tl);
	tail_user_to_sp(&tl);
	creative_dsp_chipio_addr_invalidate();
	t->verbs = tl.c.verbs;
	t->verb_err = tl.c.errs;
}

