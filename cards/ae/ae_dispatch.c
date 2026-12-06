// SPDX-License-Identifier: GPL-2.0-or-later
// AE-family dispatch: post-firmware and controls (AE-7 op, else AE-9).
// SPDX-License-Identifier: GPL-2.0-or-later
// AE-family post-firmware dispatch: the AE-7's own start (post_fw op), else
// the AE-9's. Included right after ae9_bringup.c in creative_core.c.
void ae_post_fw(struct creative_chip *chip)
{
	CREATIVE_HOOK(chip, post_fw, chip);
	ae9_post_fw(chip);
}

// SPDX-License-Identifier: GPL-2.0-or-later
// AE-family control dispatch: the AE-7's controls (controls_add op), else
// the AE-9's head-unit controls.
void ae_controls_add(struct creative_chip *chip)
{
	CREATIVE_HOOK(chip, controls_add, chip);
	ae9_hu_controls_add(chip);
}
