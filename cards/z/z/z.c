// SPDX-License-Identifier: GPL-2.0-or-later
// Sound Blaster Z / Zx / Z SE: shared Z-family quirks.
//
// The ZxR is the captured/reference board; the other Z-family cards use the
// same CA0132 codec and the ZxR engine with a different jack/capability
// profile. This file is the home for their differences (added as they are
// verified); it must not contain AE-9 or AE-7 code.
#include "creative.h"
#include "../z.h"

/* 0023/0024/0025/0028: 689-698 / 700-709 / 711-720 / 722-731;
 * 0x0c/0x0d/0x0e/0x13 are the global block 667-684. */
static const struct z_pincfg z_pincfg_zbase[] = {
	{ 0x0b, 0x01017010 },	/* 3.5 mm rear Line Out front L/R */
	{ 0x0c, 0x014510f0 },	/* S/PDIF Out 1, optical */
	{ 0x0d, 0x014510f0 },	/* Digital Out, optical */
	{ 0x0e, 0x01c520f0 },	/* S/PDIF In, optical */
	{ 0x0f, 0x0221701f },	/* 3.5 mm HP Out */
	{ 0x10, 0x01017012 },	/* 3.5 mm Center/LFE or FP HP */
	{ 0x11, 0x01017011 },	/* 3.5 mm Rear L/R / LineMicIn2 */
	{ 0x12, 0x01a170f0 },	/* 3.5 mm Mic In / LineIn1 */
	{ 0x13, 0x908700f0 },	/* What U Hear */
};

/* 0027 only: no PinConfig\11020027; global block 667-684 applies. */
static const struct z_pincfg z_pincfg_z27[] = {
	{ 0x0b, 0x01014110 },	/* LineOut front L/R, green */
	{ 0x0c, 0x014510f0 },	/* S/PDIF Out 1, optical */
	{ 0x0d, 0x014510f0 },	/* Digital Out, optical */
	{ 0x0e, 0x01c520f0 },	/* S/PDIF In, optical */
	{ 0x0f, 0x0221401f },	/* HP Out, green */
	{ 0x10, 0x01016011 },	/* LineOut, orange */
	{ 0x11, 0x01013014 },	/* LineOut, blue */
	{ 0x12, 0x01a190f0 },	/* Mic In, pink */
	{ 0x13, 0x908700f0 },	/* What U Hear */
};

/* ALL: 760-765 / 767-772 / 774-779 / 781-786 / 789-794 (identical). */
static const struct z_gpio z_gpio_z[Z_GPIO_NR] = {
	[Z_GPIO_ANTIPOP]       = { 0, true, 0, false, false, 0xff },
	[Z_GPIO_EXT_DAC_RESET] = { 5, true, 0, false, false, 1 },
	[Z_GPIO_192KSR]        = { 1, true, 0, false, false, 1 },
	[Z_GPIO_FP_DETECT]     = { 2, true, 1, true,  true,  0xff },
	[Z_GPIO_HPAMP_SHDN]    = { 4, true, 1, false, true,  1 },
	[Z_GPIO_FRONT_MUTE]    = { 7, true, 1, false, false, 0 },
};

/* ALL: FL,FR,C,LFE,RL,RR; 911/914/917/920/923; 0xc6 = 198 us. */
#define Z_CALIB_DELAY_Z { 198, 198, 0, 0, 0, 0 }

/* ALL: codec 1, 0x0c/0x0d out (physical unknown), 0x0e in. */
static const struct z_optical z_optical_z = {
	.cad = 1, .out_nid = 0x0c, .out_nid_alt = 0x0d, .in_nid = 0x0e,
};
