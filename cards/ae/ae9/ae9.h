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
void creative_ae9_hu_miss_show(struct seq_file *m, struct creative_chip *chip);
void creative_ae9_dac_i2c_show(struct seq_file *m, struct creative_chip *chip);
void creative_ae9_acm_work(struct work_struct *work);
void creative_ae9_hb_work(struct work_struct *work);
void creative_ae9_hu_controls_add(struct creative_chip *chip);
void creative_ae9_hu_att_swap(struct creative_chip *chip, unsigned int hp);
void creative_ae9_mic_boost_apply(struct creative_chip *chip);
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
struct creative_ae9_fx {		/* SBX effects, creative_ae9_fx.c */
		bool		direct;		/* Windows' Direct Mode (default on) */
		bool		sbx;		/* the SBX button; acts with Direct Mode off */
		bool		on[5];		/* Surround, Dialog+, Smart Vol, Crystalizer, Bass */
		u8		level[5];	/* 0..100 */
		u8		sv_mode;	/* Smart Volume: Normal, Loud, Night */
		bool		eq_on;
		s16		eq[11];		/* 0.1 dB: pre-gain, 31 Hz .. 16 kHz */
		u8		eq_preset;
		u8		spk;		/* index into spk_cfgs (fx.c) */
		/* speaker setup (Direct Mode off) */
		bool		bass_redirect;
		bool		hp_virt;	/* "Headphone Virtualization": DSP headphone mode (config 0) */
		u8		xover;		/* bass redirect crossover, Hz */
		s8		sub_gain;	/* dB */
		s8		spk_level[6];	/* dB: FL FR C LFE RL RR */
		u16		spk_dist[6];	/* cm of delay */
		bool		spk_stale;	/* a level or distance stored, not sent (fx_live_spk() false): the AE-7's next speaker block sends them */
		u8		hp_profile;	/* headphone profile (fx.c), 0 = off */
		u8		hp_loaded;	/* profile the DSP holds, 0 = none */
		unsigned int	hp_loaded_gen;	/* its custom slot's version then */
		bool		eq_dsp;		/* the EQ (0x09) last sent on; stays over a bring-up (a spare "off" at most) */
		bool		hp_on;		/* "use speaker EQ" (0x1f) last sent on */
		bool		hp_blocked;	/* an upload failed after the DSP's DMA was
						 * armed: no more until the next bring-up */
		bool		scout;
		bool		dead;		/* DSP stopped answering */
		unsigned int	fails;
		bool		saved_sv_on, saved_eq_on;	/* before Scout Mode */
		u8		saved_sv_level, saved_sv_mode;
		s16		saved_eq[11];
		struct snd_kcontrol *kc[48];
		unsigned int	nkc;
	};
struct creative_ae9_cv {		/* Voice Clarity / Voice Morphing, creative_ae9_dsp.c */
		bool		on;		/* "Voice Clarity": mic through the voice processor */
		bool		fx[3];		/* Acoustic Echo Cancellation, Noise Reduction, Smart Volume */
		unsigned int	voicefx;	/* Voice Morphing preset, 0 = Neutral (off) */
		unsigned int	miceq;		/* Mic EQ preset, 0 = Flat */
		bool		route_on;	/* mic route as last set: voice processor (16 kHz) */
		int		sent_voicefx;	/* last sent to the DSP, -1 = resend */
		int		sent_miceq;
		bool		monitor;	/* "Mic Monitor": the DSP mixes the mic into the output */
		bool		mon_bound;	/* ADC 0x07 bound for the monitor, no recording */
		/* the monitor has been on since this DSP load: its off then also
		 * sends 0x37/0x23 = 1.0 (creative_ae9_mic_monitor_apply) */
		bool		mon_used;
	};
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
struct ae9_tail_msg {
	u32 hdr, val;
};

struct ae9_tail {
	unsigned int msgs, msg_err, msg_skipped, msg_dropped, verbs, verb_err;
	unsigned int consec_err;		/* DSP messages failed in a row */
	unsigned int nretry;
	struct ae9_tail_msg *retry;		/* CREATIVE_TAIL_RETRY_MAX, or NULL: none kept */
};

/* a head-unit frame: f0 <command> <length> <length bytes> f7 (i2c.c; creative_ae9_seq_run.c) */
struct ae9_hu_frame {
	u8 len;
	u8 d[13];
};


#define CREATIVE_HU_POLL_FRAMES	15	/* Windows' head-unit poll: creative_ae9_hu_poll[] */

/* sized by its initializer, checked in seq_run.c */
extern const struct ae9_hu_frame *const creative_ae9_hu_poll[];

int creative_ae9_hu_setup_again(struct creative_chip *chip, bool light, bool jack_on,
				bool display);

#endif
