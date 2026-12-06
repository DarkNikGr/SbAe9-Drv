// SPDX-License-Identifier: GPL-2.0-or-later
// AE-family microphone amplifier apply (AE-9 and AE-7). Included by
// cards/ae/ae_core_family.c in the unity build.
void ae_mic_boost_apply(struct creative_chip *chip)
{
	u32 resp;

	if (!chip->corb_buf)
		return;
	creative_corb_send_verb_sync(chip, 0x11236000 | chip->mic_boost, &resp);
	creative_corb_send_verb_sync(chip, 0x11235000 | chip->mic_boost, &resp);
}


void ae_mic_level_apply(struct creative_chip *chip)
{
	int db = (int)chip->mic_level - 90;
	u32 amp = chip->mic_level ? chip->mic_level : 0x80;
	u32 resp, f = creative_int_f32(chip->mic_level ? db : -90), zero = 0;

	if (!chip->corb_buf || !chip->dsp_done)
		return;
	mutex_lock(&chip->replay_mutex);
	creative_corb_send_verb_sync(chip, 0x10779700, &resp);
	creative_corb_send_verb_sync(chip, 0x10736000 | amp, &resp);
	creative_corb_send_verb_sync(chip, 0x10779800, &resp);
	creative_corb_send_verb_sync(chip, 0x10735000 | amp, &resp);
	creative_dsp_scp_send(chip, (1 << 17) | (0x20 << 8) | 0x37, &zero, 1);
	creative_dsp_scp_send(chip, (2 << 17) | (0x20 << 8) | 0x37, &f, 1);
	creative_dsp_scp_send(chip, (3 << 17) | (0x20 << 8) | 0x37, &f, 1);
	creative_dsp_chipio_addr_invalidate();
	mutex_unlock(&chip->replay_mutex);
}


