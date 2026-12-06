// SPDX-License-Identifier: GPL-2.0-or-later
// AE-family shared state and entry points: the AE-9 and AE-7 both use the
// FX engine, Voice Clarity/Morphing and the microphone amplifiers.
#ifndef __CREATIVE_AE_FAMILY_H
#define __CREATIVE_AE_FAMILY_H
#include <linux/types.h>
struct snd_kcontrol;
struct creative_chip;

struct ae_fx {		/* SBX effects, ae_fx.c */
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
struct ae_cv {		/* Voice Clarity / Voice Morphing, creative_dsp.c */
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
		 * sends 0x37/0x23 = 1.0 (ae_mic_monitor_apply) */
		bool		mon_used;
	};

void ae_mic_boost_apply(struct creative_chip *chip);
void ae_mic_level_apply(struct creative_chip *chip);
void ae_mic_monitor_apply(struct creative_chip *chip);
void ae_cv_apply(struct creative_chip *chip);
void ae_cv_route(struct creative_chip *chip, bool on);
void ae_cv_down(struct creative_chip *chip);
int ae_cv_controls_add(struct creative_chip *chip);
void ae_health_notify(struct creative_chip *chip);
void ae_att_swap(struct creative_chip *chip, unsigned int hp);
void ae_post_fw(struct creative_chip *chip);
void ae_controls_add(struct creative_chip *chip);

#endif
