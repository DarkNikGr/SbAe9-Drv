// SPDX-License-Identifier: GPL-2.0-or-later
// AE-family start-up DSB tables: the AE-9's own tail and the AE-7 reuse them
// (ae7_seq.c's CrystalVoice block). Included by creative_seq.c.
static const struct creative_dsp_set ae_tail_sbx[] = {
	{ CREATIVE_MID_FX_OUT, 0x01, 0x3f6b851f },	/* Surround level 0.92 */
	{ CREATIVE_MID_FX_OUT, 0x03, 0x3f47ae14 },	/* Dialog Plus level 0.78 */
	{ CREATIVE_MID_FX_OUT, 0x05, 0x3f3d70a4 },	/* Smart Volume level 0.74 */
	{ CREATIVE_MID_FX_OUT, 0x06, 0 },		/* Smart Volume mode: Normal */
	{ CREATIVE_MID_FX_OUT, 0x08, 0x3f6147ae },	/* Crystalizer level 0.88 */
	{ CREATIVE_MID_FX_OUT, 0x09, 0 },		/* equalizer off */
	{ CREATIVE_MID_FX_OUT, 0x0a, 0xbf7ffffd },	/* its pre-gain -1 dB */
	{ CREATIVE_MID_FX_OUT, 0x0b, 0x3fd9999b },	/* band 1 (31 Hz) 1.7 dB */
	{ CREATIVE_MID_FX_OUT, 0x0c, 0x40266667 },	/* band 2 (62 Hz) 2.6 dB */
	{ CREATIVE_MID_FX_OUT, 0x0d, 0x40066667 },	/* band 3 (125 Hz) 2.1 dB */
	{ CREATIVE_MID_FX_OUT, 0x0e, 0x402cccce },	/* band 4 (250 Hz) 2.7 dB */
	{ CREATIVE_MID_FX_OUT, 0x0f, 0x3f333336 },	/* band 5 (500 Hz) 0.7 dB */
	{ CREATIVE_MID_FX_OUT, 0x10, 0x4059999b },	/* band 6 (1 kHz) 3.4 dB */
	{ CREATIVE_MID_FX_OUT, 0x11, 0x3f991e88 },	/* band 7 (2 kHz) 1.196 dB */
	{ CREATIVE_MID_FX_OUT, 0x12, 0x40b33334 },	/* band 8 (4 kHz) 5.6 dB */
	{ CREATIVE_MID_FX_OUT, 0x13, 0x40c00001 },	/* band 9 (8 kHz) 6 dB */
	{ CREATIVE_MID_FX_OUT, 0x14, 0x40a66667 },	/* band 10 (16 kHz) 5.2 dB */
	{ CREATIVE_MID_FX_OUT, 0x15, 0 },		/* bass redirect off */
};

/*
 * Speaker tuning, every channel neutral (module 0x96): no speaker EQ, the
 * speaker EQ's bypass attenuation 0 (0x8f req 1), no center EQ, the six
 * channels' levels (0x21-0x26: front L/R, center, LFE, rear L/R) 0 dB, their
 * polarity not inverted (0x29-0x2e), their delays 0 (0x31-0x36)
 */
static const struct creative_dsp_set ae_tail_spk_tuning[] = {
	{ CREATIVE_MID_FX_OUT, 0x1f, 0 }, { CREATIVE_MID_SPK_EQ, 0x01, 0 }, { CREATIVE_MID_FX_OUT, 0x20, 0 },
	{ CREATIVE_MID_FX_OUT, 0x21, 0 }, { CREATIVE_MID_FX_OUT, 0x22, 0 }, { CREATIVE_MID_FX_OUT, 0x23, 0 },
	{ CREATIVE_MID_FX_OUT, 0x24, 0 }, { CREATIVE_MID_FX_OUT, 0x25, 0 }, { CREATIVE_MID_FX_OUT, 0x26, 0 },
	{ CREATIVE_MID_FX_OUT, 0x29, 0 }, { CREATIVE_MID_FX_OUT, 0x2a, 0 }, { CREATIVE_MID_FX_OUT, 0x2b, 0 },
	{ CREATIVE_MID_FX_OUT, 0x2c, 0 }, { CREATIVE_MID_FX_OUT, 0x2d, 0 }, { CREATIVE_MID_FX_OUT, 0x2e, 0 },
	{ CREATIVE_MID_FX_OUT, 0x31, 0 }, { CREATIVE_MID_FX_OUT, 0x32, 0 }, { CREATIVE_MID_FX_OUT, 0x33, 0 },
	{ CREATIVE_MID_FX_OUT, 0x34, 0 }, { CREATIVE_MID_FX_OUT, 0x35, 0 }, { CREATIVE_MID_FX_OUT, 0x36, 0 },
};

/*
 * CrystalVoice's settings (module 0x95, Creative's names): Voice Morphing's
 * formants 400/1400/2000 Hz, pitch, envelope and pitch variability 1.0,
 * quiver and contour depth 0, VoiceFX off, Noise Reduction strength 0, Mic
 * Smart Volume strength 0.74; the mic EQ's eight bands: gains (0, 3, -2, -4,
 * -4, -2, 5, 7 dB), centres (62 Hz-4 kHz an octave apart, then 6 kHz),
 * widths (each centre / sqrt(2), then 2000 Hz)
 */
static const struct creative_dsp_set ae_tail_crystalvoice[] = {
	{ CREATIVE_MID_FX_IN, 0x0b, 0x43c80000 },	/* formant 1: 400 Hz */
	{ CREATIVE_MID_FX_IN, 0x0c, 0x44af0000 },	/* formant 2: 1400 Hz */
	{ CREATIVE_MID_FX_IN, 0x0d, 0x44fa0000 },	/* formant 3: 2000 Hz */
	{ CREATIVE_MID_FX_IN, 0x0e, CREATIVE_F_ONE },	/* pitch */
	{ CREATIVE_MID_FX_IN, 0x0f, CREATIVE_F_ONE },	/* envelope */
	{ CREATIVE_MID_FX_IN, 0x10, CREATIVE_F_ONE },	/* pitch variability */
	{ CREATIVE_MID_FX_IN, 0x11, 0 },		/* quiver depth */
	{ CREATIVE_MID_FX_IN, 0x12, 0 },		/* contour depth */
	{ CREATIVE_MID_FX_IN, 0x0a, 0 },		/* VoiceFX off */
	{ CREATIVE_MID_FX_IN, 0x05, 0 },		/* Noise Reduction strength */
	{ CREATIVE_MID_FX_IN, 0x2d, 0x3f3d70a4 },	/* Mic Smart Volume strength 0.74 */
	{ CREATIVE_MID_FX_IN, 0x14, 0 },		/* mic EQ band 1 gain (dB) */
	{ CREATIVE_MID_FX_IN, 0x15, CREATIVE_F_THREE },	/* band 2 */
	{ CREATIVE_MID_FX_IN, 0x16, 0xc0000000 },	/* band 3: -2 */
	{ CREATIVE_MID_FX_IN, 0x17, 0xc0800000 },	/* band 4: -4 */
	{ CREATIVE_MID_FX_IN, 0x18, 0xc0800000 },	/* band 5: -4 */
	{ CREATIVE_MID_FX_IN, 0x19, 0xc0000000 },	/* band 6: -2 */
	{ CREATIVE_MID_FX_IN, 0x1a, 0x40a00000 },	/* band 7: 5 */
	{ CREATIVE_MID_FX_IN, 0x1b, 0x40e00000 },	/* band 8: 7 */
	{ CREATIVE_MID_FX_IN, 0x1c, 0x42780000 },	/* band 1 centre: 62 Hz */
	{ CREATIVE_MID_FX_IN, 0x1d, 0x42fa0000 },	/* 125 Hz */
	{ CREATIVE_MID_FX_IN, 0x1e, 0x437a0000 },	/* 250 Hz */
	{ CREATIVE_MID_FX_IN, 0x1f, 0x43fa0000 },	/* 500 Hz */
	{ CREATIVE_MID_FX_IN, 0x20, 0x447a0000 },	/* 1000 Hz */
	{ CREATIVE_MID_FX_IN, 0x21, 0x44fa0000 },	/* 2000 Hz */
	{ CREATIVE_MID_FX_IN, 0x22, 0x457a0000 },	/* 4000 Hz */
	{ CREATIVE_MID_FX_IN, 0x23, 0x45bb8000 },	/* 6000 Hz */
	{ CREATIVE_MID_FX_IN, 0x24, 0x42300000 },	/* band 1 width: 44 Hz */
	{ CREATIVE_MID_FX_IN, 0x25, 0x42b00000 },	/* 88 Hz */
	{ CREATIVE_MID_FX_IN, 0x26, 0x43300000 },	/* 176 Hz */
	{ CREATIVE_MID_FX_IN, 0x27, 0x43b08000 },	/* 353 Hz */
	{ CREATIVE_MID_FX_IN, 0x28, 0x4430c000 },	/* 707 Hz */
	{ CREATIVE_MID_FX_IN, 0x29, 0x44b0c000 },	/* 1414 Hz */
	{ CREATIVE_MID_FX_IN, 0x2a, 0x4530c000 },	/* 2828 Hz */
	{ CREATIVE_MID_FX_IN, 0x2b, 0x44fa0000 },	/* 2000 Hz */
};

/*
 * CrystalVoice's switches off: VoiceFX, Noise Reduction, Voice Clarity's
 * chain (module 0x47), Echo Cancellation, Mic Smart Volume, the mic EQ
 */
static const struct creative_dsp_set ae_tail_crystalvoice_off[] = {
	{ CREATIVE_MID_FX_IN, 0x0a, 0 }, { CREATIVE_MID_FX_IN, 0x04, 0 }, { 0x47, 0x00, 0 },
	{ CREATIVE_MID_FX_IN, 0x00, 0 }, { CREATIVE_MID_FX_IN, 0x2c, 0 }, { CREATIVE_MID_FX_IN, 0x13, 0 },
};

/* SBX's switches: Surround, Dialog Plus off, Smart Volume off, Crystalizer */
static void tl_sbx_switches(struct creative_tl *tl, bool surround, bool crystalizer)
{
	tl_set(tl, CREATIVE_MID_FX_OUT, 0x00, surround ? CREATIVE_F_ONE : 0);
	tl_set(tl, CREATIVE_MID_FX_OUT, 0x02, 0);
	tl_set(tl, CREATIVE_MID_FX_OUT, 0x04, 0);
	tl_set(tl, CREATIVE_MID_FX_OUT, 0x07, crystalizer ? CREATIVE_F_ONE : 0);
}

/*
 * The speaker set-up twice, each with the speakers small (entries 416-543),
 * then the effects' settings (Windows' saved values, sent at its start:
 * entries 544-952): connection point 0x03 selected (a rate read, not in the
 * table); SBX's settings; the bass redirect crossover 80 Hz (0x96 req 0x16:
 * dropped); the speakers small; the subwoofer gain (0x96 req 0x1e = 0:
 * dropped); speaker tuning; CrystalVoice's settings; the speaker set-up; the
 * effects' switches off: SBX's, CrystalVoice's
 */
