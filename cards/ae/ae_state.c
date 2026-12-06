// SPDX-License-Identifier: GPL-2.0-or-later
// AE-family output-volume slots and Driver Health notify (AE-9 and AE-7).
// SPDX-License-Identifier: GPL-2.0-or-later
// AE-family output-volume slots (AE-9 and AE-7): the live attenuation and
// the two outputs' stored levels. Included by cards/ae/ae_core_family.c.
void ae_att_swap(struct creative_chip *chip, unsigned int hp)
{
	if (hp == chip->hu_att_for)
		return;
	chip->hu_att_out[chip->hu_att_for] = chip->hu_att;
	chip->hu_att = chip->hu_att_out[hp];
	chip->hu_att_for = hp;
}



// SPDX-License-Identifier: GPL-2.0-or-later
// AE-family "Driver Health" notification (AE-9 and AE-7). Included by
// cards/ae/ae_core_family.c in the unity build.
void ae_health_notify(struct creative_chip *chip)
{
	if (chip->health_ctl && chip->card && !chip->unloading)
		snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE, &chip->health_ctl->id);
}


