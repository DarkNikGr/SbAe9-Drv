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
void ae_dac_i2c_show(struct seq_file *m, struct creative_chip *chip);
void ae9_acm_work(struct work_struct *work);
void ae9_hb_work(struct work_struct *work);
void ae9_hu_controls_add(struct creative_chip *chip);
void ae_att_swap(struct creative_chip *chip, unsigned int hp);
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



#define CREATIVE_HU_POLL_FRAMES	15	/* Windows' head-unit poll: ae9_hu_poll[] */

/* sized by its initializer, checked in seq_run.c */
extern const struct creative_hu_frame *const ae9_hu_poll[];

int ae9_hu_setup_again(struct creative_chip *chip, bool light, bool jack_on,
				bool display);

bool ae9_lo_virt_on(struct creative_chip *chip);
void ae9_out_switch(struct creative_chip *chip, bool hp, bool lo_virt);

void ae9_out_jack(struct creative_chip *chip, bool lo);

void ae9_post_dsp_setup(struct creative_chip *chip);

void ae9_tail_run(struct creative_chip *chip, struct ae_tail *t);

void ae9_hu_reroute_request(struct creative_chip *chip);

void ae9_hu_hold(struct creative_chip *chip);
void creative_hu_frame_note(struct creative_chip *chip, int ret, u8 cmd, u8 why,
				u32 a, u32 b);
int ae9_i2c_dsp_init(struct creative_chip *chip);
int ae9_spi_frame_win(struct creative_chip *chip, const u8 *tx,
		      int tx_len, u8 *resp, int resp_len);
void ae9_uart_wait_idle(struct creative_chip *chip, bool rx_ok);
int ae9_i2c_raw_tx(struct creative_chip *chip, u8 reg,
		   const u8 *data, u8 len);

#endif
