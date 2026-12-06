// SPDX-License-Identifier: GPL-2.0-or-later
// Sound Blaster AE-9 board entry. Card-local: no AE-7/ZxR code here.
// Included by cards/ae/ae_core_family.c at the end of creative_core.c.

/* the AE-9: no ops, every capability (the code as in a release build) */
const struct creative_board creative_board_ae9 = {
	.subsys = CREATIVE_SUBSYS_AE9,
	.name = "Sound Blaster AE-9",
	.caps = CREATIVE_CAP_ALL,
	.bar2_id = CREATIVE_BOARD_ID_AE9,
};


/* --- ES9038Q2M DAC filter (AE-9 only) ------------------------------- */
/*
 * "DAC Filter": the ES9038Q2M's digital filter.  Register 7 bits 7:5
 * select it; 0x80 (Apodizing Fast) is Windows' boot filter.  The seven
 * modes from the DarkNikGr driver (PR #2), with Creative's names. Each pick also sets the second DAC (SABRE9006A)
 * register 14 "FIR Rolloff" (0x49/0x0e) bit 0: 0 only for Slow Roll Off,
 * 1 (its power-on value) for the rest. Verified in a Windows capture of
 * all seven, 2026-11-07 (capture 6, section 14; notes 33/33v): per click
 * Windows reads and writes 48/07, then reads and writes 49/0e.
 */
#define DAC_FILTER_MASK			0xe0
/*
 * Item 0 is the default, then the Creative app's order. The old control
 * was Default/Fast/Slow; alsactl restores a saved name that no longer
 * exists as item 0 (seen 2026-11-08: "Default" came back as item 0), so
 * item 0 must be Windows' filter.
 */
#define DAC_FILTER_DEFAULT_INDEX	0	/* 0x80, Windows' boot filter */

static const char * const dac_filter_names[] = {
	"Apodizing Fast Roll Off",
	"Fast Roll Off",
	"Slow Roll Off",
	"Fast Roll Off - Minimum Phase",
	"Slow Roll Off - Minimum Phase",
	"Hybrid Fast Roll Off",
	"Brick Wall",
};

static const u8 dac_filter_values[] = {
	0x80, 0x00, 0x20, 0x40, 0x60, 0xc0, 0xe0,
};

#define DAC_FILTER_SLOW_BITS		0x20	/* the one with 49/0e = 0 */

static void creative_ae9_dac_filter_apply(struct creative_chip *chip)
{
	u8 cmd[2][3];

	if (!chip->corb_buf || !chip->dsp_done)
		return;
	cmd[0][0] = 0x48;
	cmd[0][1] = 0x07;
	cmd[0][2] = (chip->dac48_07 & ~DAC_FILTER_MASK) |
		    chip->dac_filter_bits;
	cmd[1][0] = 0x49;
	cmd[1][1] = 0x0e;
	cmd[1][2] = chip->dac_filter_bits == DAC_FILTER_SLOW_BITS ? 0x00 : 0x01;
	creative_dsp_ca0113_list_quiet(chip, (const u8 (*)[3])cmd, 2);
}

static int dac_filter_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui)
{
	return snd_ctl_enum_info(ui, 1, ARRAY_SIZE(dac_filter_names),
				 dac_filter_names);
}

static int dac_filter_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);

	uv->value.enumerated.item[0] = chip->dac_filter;
	return 0;
}

static int dac_filter_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	unsigned int v = uv->value.enumerated.item[0];

	if (creative_ae9_dead(chip))
		return -ENODEV;

	if (v >= ARRAY_SIZE(dac_filter_values))
		return -EINVAL;
	if (v == chip->dac_filter)
		return 0;
	chip->dac_filter = v;
	chip->dac_filter_bits = dac_filter_values[v];
	creative_ae9_dac_filter_apply(chip);
	return 1;
}

static const struct snd_kcontrol_new dac_filter_control = {
	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
	.name = "DAC Filter",
	.access = SNDRV_CTL_ELEM_ACCESS_READWRITE,
	.info = dac_filter_info,
	.get = dac_filter_get,
	.put = dac_filter_put,
};


void ae9_dac_filter_init(struct creative_chip *chip)
{
	chip->dac_filter = DAC_FILTER_DEFAULT_INDEX;
	chip->dac_filter_bits = dac_filter_values[DAC_FILTER_DEFAULT_INDEX];
}

void ae9_dac_filter_reapply(struct creative_chip *chip)
{
	creative_ae9_dac_filter_apply(chip);
}

int ae9_dac_filter_add(struct creative_chip *chip)
{
	return snd_ctl_add(chip->card, snd_ctl_new1(&dac_filter_control, chip));
}
