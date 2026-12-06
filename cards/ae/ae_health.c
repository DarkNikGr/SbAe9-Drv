// SPDX-License-Identifier: GPL-2.0-or-later
// AE-family "Driver Health" notification (AE-9 and AE-7). Included by
// cards/ae/ae_core_family.c in the unity build.
void ae_health_notify(struct creative_chip *chip)
{
	if (chip->health_ctl && chip->card && !chip->unloading)
		snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE, &chip->health_ctl->id);
}


