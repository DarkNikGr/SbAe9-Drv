// SPDX-License-Identifier: GPL-2.0-or-later
// AE-9 head-unit output switching (speakers / headphones / RCA-out
// virtualization). Included by creative_seq_run.c.
void ae9_out_switch(struct creative_chip *chip, bool hp, bool lo_virt)
{
	if (hp && !lo_virt)
		sw_to_hp(chip);
	else if (!hp)
		sw_to_sp(chip, false, "head unit: switch to speakers");
	else
		sw_to_sp(chip, true,
			 "head unit: headphone mode on the card's RCA out (Line Out Virtualization)");
}


void ae9_out_jack(struct creative_chip *chip, bool lo)
{
	const char *what = lo ? "head unit: headphone mode to the card's RCA out" :
				"head unit: headphone mode to the headphone jack";
	struct creative_blk b;

	sw_gpio_invert(chip, !lo);
	blk_begin(&b, chip);
	blk_send(&b, WIDGET_CHIP_CTRL, VENDOR_CHIPIO_PARAM_EX_ID_SET, CREATIVE_CTL_PARAM_DAC2PORT);
	blk_send(&b, WIDGET_CHIP_CTRL, VENDOR_CHIPIO_PARAM_EX_VALUE_SET, 0xa1);
	blk_end(&b, what);
	sw_jack(chip, !lo);
	sw_thd(chip, !lo);
	sw_trim_0db(chip);
}

