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


