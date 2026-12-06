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
static void creative_ae9_hu_miss_show(struct seq_file *m, struct creative_chip *chip);
static void creative_ae9_dac_i2c_show(struct seq_file *m, struct creative_chip *chip);
static void creative_ae9_acm_work(struct work_struct *work);
static void creative_ae9_hb_work(struct work_struct *work);
static void creative_ae9_hu_controls_add(struct creative_chip *chip);
static void creative_ae9_hu_att_swap(struct creative_chip *chip, unsigned int hp);
static void creative_ae9_mic_boost_apply(struct creative_chip *chip);
static int hu_vol_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui);
static int hu_vol_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
static int hu_vol_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
static int hu_mute_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
static int hu_mute_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
static int mic_boost_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui);
static int mic_boost_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
static int mic_boost_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
static int mic_level_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui);
static int mic_level_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
static int mic_level_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
static int hu_out_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui);
static int hu_out_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
static int hu_out_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
static int hu_disp_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
static int hu_disp_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
static int hu_plug_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
static int hu_phantom_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
static int hu_auto_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
static int hu_auto_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv);
extern const struct snd_kcontrol_new mic_boost_control;
extern const struct snd_kcontrol_new mic_level_control;
#endif
