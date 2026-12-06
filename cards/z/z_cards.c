// SPDX-License-Identifier: GPL-2.0-or-later
// Z-family card descriptors: PCI subsystem and codec SSID from the
// 6.0.102.0075 ctHda.inf, plus the pin/GPIO/output data from the 2020 INF
// and the in-tree ca0132 Z quirk. No binding yet; the board layer consumes
// this table once the Z-family bring-up lands.
#include <linux/kernel.h>
#include "creative_board.h"
#include "creative.h"
#include "z.h"

/* Z / Zx / Z SE pin defaults (INF20:689-731, global block 667-687). */
static const struct z_pincfg z_pincfgs[] = {
	{ 0x0b, 0x01017010 },	/* 3.5 mm rear Line Out front L/R */
	{ 0x0c, 0x014510f0 },	/* S/PDIF Out 1 (optical) */
	{ 0x0d, 0x014510f0 },	/* Digital Out (optical) */
	{ 0x0e, 0x01c520f0 },	/* S/PDIF In (optical) */
	{ 0x0f, 0x0221701f },	/* 3.5 mm rear HP Out */
	{ 0x10, 0x01017012 },	/* 3.5 mm Center/LFE or FP HP */
	{ 0x11, 0x01017011 },	/* 3.5 mm Rear L/R / LineMicIn2 */
	{ 0x12, 0x01a170f0 },	/* 3.5 mm Mic In / LineIn1 */
	{ 0x13, 0x908700f0 },	/* What U Hear */
};

/* ZxR codec-1 pin defaults (INF20:733-750). */
static const struct z_pincfg zxr_pincfgs[] = {
	{ 0x0b, 0x01047110 },	/* RCA front L/R */
	{ 0x0c, 0x414510f0 },	/* disabled (no physical) */
	{ 0x0d, 0x014510f0 },	/* enabled, no connector identified */
	{ 0x0e, 0x41c520f0 },	/* disabled; DBpro codec 2 has optical in */
	{ 0x0f, 0x0122711f },	/* 6.3 mm rear HP */
	{ 0x10, 0x01017111 },	/* 3.5 mm ACM HP / Center-LFE */
	{ 0x11, 0x01017114 },	/* 3.5 mm Rear L/R */
	{ 0x12, 0x01a271f0 },	/* 6.3 mm Mic In */
	{ 0x13, 0x908700f0 },	/* What U Hear */
};

#define Z_CORE_Z_CAPS	(Z_CAP_INPUTS | Z_CAP_SURROUND | Z_CAP_SBX | \
			 Z_CAP_EQ | Z_CAP_CV | Z_CAP_SPK_SETUP)
#define Z_SUBFAMILY_Z_CAPS (Z_CORE_Z_CAPS | Z_CAP_MAIN_OPTICAL | \
			    Z_CAP_ALT_DACMAP | Z_CAP_HPAMP_SHDN | Z_CAP_FP_DETECT)
#define Z_ZXR_Z_CAPS	(Z_CORE_Z_CAPS | Z_CAP_DBPRO | Z_CAP_600OHM | \
			 Z_CAP_I2S_DAC | Z_CAP_SURROUND_RELAY | \
			 Z_CAP_FRONT_PANEL | Z_CAP_192KSR | Z_CAP_DIRECT)

const struct z_card_desc z_cards[] = {
	/* Sound Blaster Z: three PCI/codec subsystem pairs, one board. */
	{ .id = Z_CARD_Z, .pci_subsys = 0x0023, .codec_ssid = 0x11020023,
	  .name = "Sound Blaster Z", .driver_id = "SB-Z",
	  .z_caps = Z_SUBFAMILY_Z_CAPS,
	  .pincfg = z_pincfgs, .pincfg_count = ARRAY_SIZE(z_pincfgs),
	  .out_pins = { 7, 4, 1 }, .out_spk = { 0, 1, 1 },
	  .out_hp = { 1, 1, 0 }, .dac2port_spk = 0x18, .dac2port_hp = 0x12,
	  .calib_delay_us = 198, .main_cad = 1,
	  .firmware_name = "ctefx.bin", .dsp_ready_addr = 0x40004,
	  .pmr1_snsp = 0, .line_out_clamp = true },
	{ .id = Z_CARD_Z, .pci_subsys = 0x0024, .codec_ssid = 0x11020024,
	  .name = "Sound Blaster Z", .driver_id = "SB-Z",
	  .z_caps = Z_SUBFAMILY_Z_CAPS,
	  .pincfg = z_pincfgs, .pincfg_count = ARRAY_SIZE(z_pincfgs),
	  .out_pins = { 7, 4, 1 }, .out_spk = { 0, 1, 1 },
	  .out_hp = { 1, 1, 0 }, .dac2port_spk = 0x18, .dac2port_hp = 0x12,
	  .calib_delay_us = 198, .main_cad = 1,
	  .firmware_name = "ctefx.bin", .dsp_ready_addr = 0x40004,
	  .pmr1_snsp = 0, .line_out_clamp = true },
	/* 0027 has no PinConfig block and inherits the generic codec map. */
	{ .id = Z_CARD_Z, .pci_subsys = 0x0027, .codec_ssid = 0x11020027,
	  .name = "Sound Blaster Z", .driver_id = "SB-Z",
	  .z_caps = Z_SUBFAMILY_Z_CAPS,
	  .pincfg = NULL, .pincfg_count = 0,
	  .out_pins = { 7, 4, 1 }, .out_spk = { 0, 1, 1 },
	  .out_hp = { 1, 1, 0 }, .dac2port_spk = 0x18, .dac2port_hp = 0x12,
	  .calib_delay_us = 198, .main_cad = 1,
	  .firmware_name = "ctefx.bin", .dsp_ready_addr = 0x40004,
	  .pmr1_snsp = 0, .line_out_clamp = true },
	{ .id = Z_CARD_ZX, .pci_subsys = 0x0025, .codec_ssid = 0x11020025,
	  .name = "Sound Blaster Zx", .driver_id = "SB-Zx",
	  .z_caps = Z_SUBFAMILY_Z_CAPS | Z_CAP_FRONT_PANEL,
	  .pincfg = z_pincfgs, .pincfg_count = ARRAY_SIZE(z_pincfgs),
	  .out_pins = { 7, 4, 1 }, .out_spk = { 0, 1, 1 },
	  .out_hp = { 1, 1, 0 }, .dac2port_spk = 0x18, .dac2port_hp = 0x12,
	  .calib_delay_us = 198, .main_cad = 1,
	  .firmware_name = "ctefx.bin", .dsp_ready_addr = 0x40004,
	  .pmr1_snsp = 0, .line_out_clamp = true },
	{ .id = Z_CARD_ZSE, .pci_subsys = 0x0028, .codec_ssid = 0x11020028,
	  .name = "Sound Blaster Z SE", .driver_id = "SB-ZSE",
	  .z_caps = Z_SUBFAMILY_Z_CAPS,
	  .pincfg = z_pincfgs, .pincfg_count = ARRAY_SIZE(z_pincfgs),
	  .out_pins = { 7, 4, 1 }, .out_spk = { 0, 1, 1 },
	  .out_hp = { 1, 1, 0 }, .dac2port_spk = 0x18, .dac2port_hp = 0x12,
	  .calib_delay_us = 198, .main_cad = 1,
	  .firmware_name = "ctefx.bin", .dsp_ready_addr = 0x40004,
	  .pmr1_snsp = 0, .line_out_clamp = true },
	{ .id = Z_CARD_ZXR, .pci_subsys = 0x0033, .codec_ssid = 0x11020033,
	  .name = "Sound Blaster ZxR", .driver_id = "SB-ZxR",
	  .z_caps = Z_ZXR_Z_CAPS,
	  .pincfg = zxr_pincfgs, .pincfg_count = ARRAY_SIZE(zxr_pincfgs),
	  .out_pins = { 2, 3, 5 }, .out_spk = { 1, 1, 0 },
	  .out_hp = { 0, 1, 1 }, .dac2port_spk = 0x24, .dac2port_hp = 0x21,
	  .calib_delay_us = 220, .main_cad = 1, .dbpro_cad = 2,
	  .dbpro_ssid = 0x1102003f, .firmware_name = "ctefx.bin",
	  .dsp_ready_addr = 0x40004, .direct_capable = true,
	  .pmr1_pdsns = 1, .line_out_clamp = false },
};
const unsigned int z_card_count = ARRAY_SIZE(z_cards);

const struct z_card_desc *z_card_by_pci(u16 subsys)
{
	unsigned int i;

	for (i = 0; i < ARRAY_SIZE(z_cards); i++)
		if (z_cards[i].pci_subsys == subsys)
			return &z_cards[i];
	return NULL;
}

const struct z_card_desc *z_family_select(u16 pci_subsys, u32 codec_ssid)
{
	(void)pci_subsys;	/* PCI is only a pre-probe hint */
	return z_card_by_codec(codec_ssid);
}

const struct z_card_desc *z_card_by_codec(u32 ssid)
{
	unsigned int i;

	for (i = 0; i < ARRAY_SIZE(z_cards); i++)
		if (z_cards[i].codec_ssid == ssid)
			return &z_cards[i];
	return NULL;
}

const struct creative_board creative_board_z = {
	.subsys = 0,		/* the descriptor decides the variant */
	.name = "Sound Blaster Z",
	.driver_id = "SB-Z",
	.family = CREATIVE_FAMILY_Z,
	.z = &z_cards[0],
	.caps = 0,
};

const struct creative_board creative_board_zx = {
	.subsys = 0,
	.name = "Sound Blaster Zx",
	.driver_id = "SB-Zx",
	.family = CREATIVE_FAMILY_Z,
	.z = &z_cards[3],
	.caps = 0,
};

const struct creative_board creative_board_zse = {
	.subsys = 0,
	.name = "Sound Blaster Z SE",
	.driver_id = "SB-ZSE",
	.family = CREATIVE_FAMILY_Z,
	.z = &z_cards[4],
	.caps = 0,
};

const struct z_card_desc *z_card(const struct creative_chip *chip)
{
	return chip->board ? chip->board->z : NULL;
}

bool z_is_card(const struct creative_chip *chip, enum z_card_id id)
{
	const struct z_card_desc *d = z_card(chip);

	return d && d->id == id;
}
