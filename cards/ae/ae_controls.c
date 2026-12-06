// SPDX-License-Identifier: GPL-2.0-or-later
// AE-family control dispatch: the AE-7's controls (controls_add op), else
// the AE-9's head-unit controls.
void ae_controls_add(struct creative_chip *chip)
{
	CREATIVE_HOOK(chip, controls_add, chip);
	ae9_hu_controls_add(chip);
}
