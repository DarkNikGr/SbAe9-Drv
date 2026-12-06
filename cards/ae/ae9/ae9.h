// SPDX-License-Identifier: GPL-2.0-or-later
// AE-9-only entry points used by the generic engine.
#ifndef __CREATIVE_AE9_CARD_H
#define __CREATIVE_AE9_CARD_H
struct creative_chip;
void ae9_dac_filter_init(struct creative_chip *chip);
void ae9_dac_filter_reapply(struct creative_chip *chip);
int ae9_dac_filter_add(struct creative_chip *chip);

/* --- AE-9 head unit / microphone: callbacks and controls --------------- */
struct seq_file;
struct work_struct;
struct snd_kcontrol_new;
#define HU_SP_TICKS 10
void ae9_hu_miss_show(struct seq_file *m, struct creative_chip *chip);
void ae9_dac_i2c_show(struct seq_file *m, struct creative_chip *chip);
void ae9_acm_work(struct work_struct *work);
void ae9_hb_work(struct work_struct *work);
void ae9_hu_controls_add(struct creative_chip *chip);
void ae9_hu_att_swap(struct creative_chip *chip, unsigned int hp);
int hu_vol_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui);
int hu_vol_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
int hu_vol_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
int hu_mute_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
int hu_mute_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
int mic_boost_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui);
int mic_boost_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
int mic_boost_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
int mic_level_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui);
int mic_level_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
int mic_level_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
int hu_out_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui);
int hu_out_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
int hu_out_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
int hu_disp_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
int hu_disp_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
int hu_plug_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
int hu_phantom_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
int hu_auto_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
int hu_auto_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
extern const struct snd_kcontrol_new mic_boost_control;
extern const struct snd_kcontrol_new mic_level_control;
struct ae9_dac_i2c {
		u32		cmds[4], nack[4]; /* [0] 0x48, [1] 0x49, [2] 0x30 (AE-7), [3] other */
		u32		late;		/* write commands NACKed after the bring-up (dsp_done): 0 when healthy */
		u32		retried, recovered; /* NACKed writes sent again, and got through then */
		u32		unfinished;	/* 0x860 bit 0 clear: no STOP yet at the status read */
		u32		gone;		/* status read all-ones: card off the bus, not a NACK */
		u32		read_bad;	/* register reads NACKed in either phase */
		bool		expect;		/* AE-7 pre-clock window: count, no retry, no warning */
		bool		abrt_src;	/* debugfs "dacabrt 1": also read 0x880 (TX_ABRT_SOURCE) */
		bool		d07_bad;	/* last 48/07 write not acknowledged: dac48_07 unsure */
		bool		last_rd;	/* the last NACK was a read (no value) */
		u8		last_grp, last_reg, last_val;
		u32		last_src;	/* its 0x880, with abrt_src */
		unsigned long	last_at;	/* jiffies | 1 of the last NACK, 0 = none yet */
	};
struct ae_tail_msg {
	u32 hdr, val;
};

struct ae_tail {
	unsigned int msgs, msg_err, msg_skipped, msg_dropped, verbs, verb_err;
	unsigned int consec_err;		/* DSP messages failed in a row */
	unsigned int nretry;
	struct ae_tail_msg *retry;		/* CREATIVE_TAIL_RETRY_MAX, or NULL: none kept */
};

/* a head-unit frame: f0 <command> <length> <length bytes> f7 (i2c.c; creative_seq_run.c) */
struct ae9_hu_frame {
	u8 len;
	u8 d[13];
};


#define CREATIVE_HU_POLL_FRAMES	15	/* Windows' head-unit poll: ae9_hu_poll[] */

/* sized by its initializer, checked in seq_run.c */
extern const struct ae9_hu_frame *const ae9_hu_poll[];

int ae9_hu_setup_again(struct creative_chip *chip, bool light, bool jack_on,
				bool display);

bool ae9_lo_virt_on(struct creative_chip *chip);
#endif
