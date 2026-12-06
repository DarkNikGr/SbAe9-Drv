/* SPDX-License-Identifier: GPL-2.0-or-later */
/* Copyright (c) 2026 3xHelix */
/*
 * Creative Sound Blaster AE-9 driver: the board layer (since 0.13.0 in
 * every build). chip->board is the card's board: the AE-9, or the AE-7
 * (experimental, only with the option ae7=1; creative_ae7_core.c).
 *
 * The AE-7's sequences are in creative_ae7_*.c, #included at the end of
 * the AE-9 file whose senders they use (seq.c, seq_run.c, pcm.c, fx.c,
 * core.c), so no AE-9 function becomes non-static. The AE-9 board has no
 * ops and every capability: on an AE-9 every hook falls through to the
 * AE-9 code (docs/dev/AE7.md has the per-function compare with 0.12.17).
 */
#ifndef __CREATIVE_AE9_BOARD_H
#define __CREATIVE_AE9_BOARD_H

/* What a board has (creative_has()): each gates AE-9 code an AE-7 must not reach */
#define CREATIVE_CAP_HEAD_UNIT	BIT(0)	/* the head unit on BAR2's UART, its controls and polls */
#define CREATIVE_CAP_CODEC2		BIT(1)	/* codec 2 (optical in/out, the head unit's rear RCA in) */
#define CREATIVE_CAP_AE9_DIAG	BIT(2)	/* the AE-9's own start-up reads (0x800000, 0x801c) */
#define CREATIVE_CAP_INPUTS		BIT(3)	/* recording: mic, What U Hear, their controls */
#define CREATIVE_CAP_SBX		BIT(4)	/* SBX and its controls (CrystalVoice: CREATIVE_CAP_CV) */
#define CREATIVE_CAP_ES9038		BIT(5)	/* the ES9038Q2M's filters (DAC Filter, 7 items) */
/* stubs for the AE-7's later phases (docs/dev/AE7.md): nothing checks them yet */
#define CREATIVE_CAP_DIRECT		BIT(6)	/* Direct Mode and its rates */
#define CREATIVE_CAP_DSD		BIT(7)	/* native DSD64 */
#define CREATIVE_CAP_OPTICAL		BIT(8)	/* optical out */
#define CREATIVE_CAP_SURROUND	BIT(9)	/* 5.1: the Rear and C/Sub outputs */
/* kit 10: CREATIVE_CAP_SBX alone no longer brings CrystalVoice */
#define CREATIVE_CAP_CV		BIT(10)	/* CrystalVoice (Voice Clarity, Voice Morphing, Mic EQ), its controls */
#define CREATIVE_CAP_SPK_SETUP	BIT(11)	/* Bass Redirect and the speakers' levels / distances */
#define CREATIVE_CAP_AE9_MIC		BIT(12)	/* the AE-9's mic amp: Mic Gain's +30 dB step (mic_boost_30) */
/* kit 11: CrystalVoice on the AE-7 without the AE-9's DSP mic monitor (0x80/0x0d, uncaptured there) */
#define CREATIVE_CAP_MIC_MON		BIT(13)	/* the mic monitor (DSP 0x80/0x0d), its controls */
/* 0.13.0: Headphone Virtualization off on the headphones (the AE-9's speaker
 * block there); without it the switch stays on (the AE-7: Windows' headphone
 * block only, fx.c hp_virt_put()) */
#define CREATIVE_CAP_HP_VIRT_OFF	BIT(14)
/*
 * the EQ without SBX: in the path with Direct Mode off, SBX on or off (the
 * AE-9's DSP, measured 2026-11-30; the AE-7's 2026-12-02, s3boun3t, ASMedia)
 */
#define CREATIVE_CAP_EQ_ALONE	BIT(15)
#define CREATIVE_CAP_ALL		(CREATIVE_CAP_HEAD_UNIT | CREATIVE_CAP_CODEC2 | CREATIVE_CAP_AE9_DIAG | \
				 CREATIVE_CAP_INPUTS | CREATIVE_CAP_SBX | CREATIVE_CAP_ES9038 | \
				 CREATIVE_CAP_DIRECT | CREATIVE_CAP_DSD | CREATIVE_CAP_OPTICAL | CREATIVE_CAP_SURROUND | \
				 CREATIVE_CAP_CV | CREATIVE_CAP_SPK_SETUP | CREATIVE_CAP_AE9_MIC | CREATIVE_CAP_MIC_MON | \
				 CREATIVE_CAP_HP_VIRT_OFF | CREATIVE_CAP_EQ_ALONE)
/*
 * The AE-7 board's (creative_board_ae7; tools/tablesc's glue the same): SBX and
 * recording / What U Hear (kit 10), CrystalVoice (kit 11), the speaker
 * setup and optical out (kit 12, W7: the AE-9's messages; optical on codec
 * 1), the EQ with SBX off (s3boun3t, 2026-12-02); not the AE-9's mic
 * monitor (CREATIVE_CAP_MIC_MON) or the rest
 */
#define AE7_BOARD_CAPS		(CREATIVE_CAP_SBX | CREATIVE_CAP_INPUTS | CREATIVE_CAP_CV | CREATIVE_CAP_SPK_SETUP | \
				 CREATIVE_CAP_OPTICAL | CREATIVE_CAP_EQ_ALONE)

struct creative_chip;
struct z_card_desc;
struct seq_file;
struct snd_kcontrol;

#define CREATIVE_SUBSYS_AE7	0x0081
#define AE7_PLUGS		4	/* the AE-7's jacks that sense a plug (struct ae7_state) */

/*
 * A board's ops: NULL (the table or a member) = the AE-9 code. Each hook
 * site names the AE-9 function it stands in for.
 */
struct creative_board_ops {
	/* hw_bringup(), first: the board's ID checks; < 0 stops the bring-up */
	int (*bringup_check)(struct creative_chip *chip, bool *bus_reset);
	/* hw_bringup(), after the codec detect: < 0 stops the bring-up */
	int (*codecs_check)(struct creative_chip *chip);
	void (*bar2_init)(struct creative_chip *chip);		/* creative_bar2_init_windows() */
	void (*predownload)(struct creative_chip *chip);	/* creative_predownload() */
	void (*post_fw)(struct creative_chip *chip);		/* ae9_post_fw() */
	void (*power_down)(struct creative_chip *chip, bool cold); /* creative_power_down() */
	void (*streams_down)(struct creative_chip *chip);	/* creative_streams_down() */
	void (*quiesce)(struct creative_chip *chip);		/* suspend: before the rings go */
	void (*tick)(struct creative_chip *chip);		/* ae9_hb_work() */
	void (*controls_add)(struct creative_chip *chip);	/* ae9_hu_controls_add() */
	/* Z/Zx/Z SE first-probe dispatch (C5-C8); stubs return -EOPNOTSUPP */
	int (*identify)(struct creative_chip *chip);
	int (*bringup)(struct creative_chip *chip);
	int (*shutdown)(struct creative_chip *chip);
	int (*add_controls)(struct creative_chip *chip);
	int (*pcm_init)(struct creative_chip *chip);		/* creative_pcm_init() */
	void (*resumed)(struct creative_chip *chip);		/* resume_work(), after the bring-up */
	void (*state_show)(struct seq_file *m, struct creative_chip *chip); /* debugfs state */
	/*
	 * Kit 10's output side (fx.c's SBX on a board; core.c's probe):
	 * fx_out_block: fx_apply_all_locked() after its opening mute, in place
	 * of the AE-9's speaker / headphone block (replay_mutex held), then the
	 * effects; fx_out_done: its end, after the closing unmute
	 * (fx_unmute_verify()); fx_lock: fx_apply_all() and fx_apply_spk()
	 * around their replay_mutex, kit 11 also ae_cv_apply()
	 * (true: take, false: release; a board lock ordered before
	 * replay_mutex); probe_done: creative_probe() before
	 * snd_card_register(), after fx_init() and the controls.
	 */
	void (*fx_out_block)(struct creative_chip *chip);
	void (*fx_out_done)(struct creative_chip *chip);
	void (*fx_lock)(struct creative_chip *chip, bool lock);
	void (*probe_done)(struct creative_chip *chip);
	/* AE-9 ACM/UART link (cards/ae/ae9/ae9_i2c.c) */
	int (*i2c_init)(struct creative_chip *chip);
	int (*i2c_raw_tx)(struct creative_chip *chip, u8 reg, const u8 *data, u8 len);
	/* AE-9/AE-family diagnostics and hardware hooks */
	void (*health_notify)(struct creative_chip *chip);
	void (*hu_frame_note)(struct creative_chip *chip, int ret, u8 cmd, u8 why, u32 a, u32 b);
	void (*hu_amp_hold)(struct creative_chip *chip);
	void (*dac_i2c_show)(struct seq_file *m, struct creative_chip *chip);
	void (*hu_miss_show)(struct seq_file *m, struct creative_chip *chip);
	void (*dac_filter_init)(struct creative_chip *chip);
	int  (*dac_filter_add)(struct creative_chip *chip);
	void (*dac_filter_reapply)(struct creative_chip *chip);
	/* kit 10, the input side */
	/* rirb_unsol() (corb.c), corb_mutex held: one unsolicited RIRB entry */
	void (*unsol)(struct creative_chip *chip, u32 res, u32 fl);
	/* the IRQ handler (hard IRQ): a RIRB response interrupt, after its status is cleared */
	void (*rirb_irq)(struct creative_chip *chip);
	/* creative_cancel_timed_works(): the board's own works, after the AE-9's */
	void (*cancel_works)(struct creative_chip *chip);
};

enum creative_family {
	CREATIVE_FAMILY_AE,
	CREATIVE_FAMILY_Z,
};

struct creative_board {
	u16 subsys;
	const char *name;		/* card shortname; ALSA makes the id from its last word */
	const char *driver_id;		/* stable ALSA driver id, e.g. SB-ZxR */
	enum creative_family family;
	const struct z_card_desc *z;	/* Z-family descriptor, NULL for AE */
	u32 caps;			/* CREATIVE_CAP_* */
	u16 bar2_id;			/* BAR2+0x4's high half (core.c creative_bar2_alive(),
					 * the AE-7's bringup_check): 0x7172 AE-9, 0x0081 AE-7 */
	const struct creative_board_ops *ops;
};

extern const struct creative_board creative_board_ae9, creative_board_ae7;
/*
 * creative_ae7_core.c: the AE-7's level it sets at the bring-up
 * (AE7_MODE_*, creative_ae7.h)
 */
extern int ae9_ae7_mode;

/*
 * The AE-7's own state (creative_ae7_*.c). The volume and output live in
 * the AE-9's fields (hu_att, hu_mute, hu_output, hu_att_out[]); since kit 11
 * hu_att_out[] is each output's level and hu_att "Master Playback Volume"
 * (creative_ae7_want_att(), creative_ae7_core.c's ae7_vol_put()).
 */


/* a chip without a board (tools/tablesc's AE-9 tests) is an AE-9 */
#define creative_has_op(chip, op)	((chip)->board && (chip)->board->ops && (chip)->board->ops->op)
#define CREATIVE_HOOK(chip, op, ...) do {						\
		if (unlikely(creative_has_op(chip, op))) {				\
			(chip)->board->ops->op(__VA_ARGS__);			\
			return;							\
		}								\
	} while (0)
#define CREATIVE_CALL(chip, op, ...) do {						\
		if (unlikely(creative_has_op(chip, op)))				\
			(chip)->board->ops->op(__VA_ARGS__);			\
	} while (0)
#define creative_has(chip, cap)	(!(chip)->board || ((chip)->board->caps & (cap)) != 0)

#endif /* __CREATIVE_AE9_BOARD_H */
