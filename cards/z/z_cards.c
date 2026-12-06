// SPDX-License-Identifier: GPL-2.0-or-later
// Z-family card descriptors: PCI subsystem and codec SSID from the
// 6.0.102.0075 ctHda.inf, plus the pin/GPIO/output data from the 2020 INF
// and the in-tree ca0132 Z quirk. No binding yet; the board layer consumes
// this table once the Z-family bring-up lands.
#include <linux/kernel.h>
#include "creative_board.h"
#include "creative.h"
#include "z.h"

/* Z/Zx/Z SE data (z_pincfg_zbase, z_pincfg_z27, z_gpio_z,
 * z_calib_delay_z, z_optical_z) lives in cards/z/z/z.c. */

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

/* ZxR codec 2 (DBpro): 0x0c out, 0x0e in. */
static const struct z_optical zxr_optical = { 2, 0x0c, 0, 0x0e };

#define Z_ZXR_Z_CAPS	(Z_CORE_Z_CAPS | Z_CAP_DBPRO | Z_CAP_600OHM | \
			 Z_CAP_I2S_DAC | Z_CAP_SURROUND_RELAY | \
			 Z_CAP_FRONT_PANEL | Z_CAP_192KSR | Z_CAP_DIRECT)

/* out_pins is the provisional in-tree table; pin 1 is 192KSR and must not
 * be driven from output switching until the 04c §7-5 capture lands. */
#define Z_PROFILE_ROW(_id, _pci, _ssid, _name, _drv, _pincfg, _extra_caps) \
{									\
	.id = _id, .pci_subsys = _pci, .codec_ssid = _ssid,		\
	.name = _name, .driver_id = _drv,				\
	.z_caps = Z_PROFILE_Z_CAPS | (_extra_caps),			\
	.pincfg = _pincfg, .pincfg_count = ARRAY_SIZE(_pincfg),		\
	.gpio = z_gpio_z, .optical = &z_optical_z,			\
	.out_pins = { 7, 4, 1 }, .out_spk = { 0, 1, 1 },		\
	.out_hp = { 1, 1, 0 },						\
	.dac2port_spk = 0x18, .dac2port_hp = 0x12,			\
	.alt_dac_mapping = Z_ALT_DAC_MAPPING, .use_alt_dacmap = true,	\
	.calib_delay_us = Z_CALIB_DELAY_Z,			\
	.main_cad = 1, .firmware_name = "ctefx.bin",			\
	.dsp_ready_addr = 0x40004,					\
	.pmr1_snsp = 0, .pmr1_pdsns = 0, .line_out_clamp = true,		\
}


/* ZxR family sequence hardware profile (C6b2). */
static const struct z_seq_hw zxr_seq_hw = {
	.main_cad = 1, .dbpro_cad = 2,
	.pins = {
		[Z_SEQ_FRONT_PIN] = 0x0b,
		[Z_SEQ_REAR_HP_PIN] = 0x0f,
		[Z_SEQ_ACM_HP_PIN] = 0x10,
		[Z_SEQ_CENTER_LFE_PIN] = 0x10,
		[Z_SEQ_REAR_SURR_PIN] = 0x11,
		[Z_SEQ_MIC_PIN] = 0x12,
		[Z_SEQ_ADC] = 0x07,
		[Z_SEQ_WUH_PIN] = 0x13,
		[Z_SEQ_WUH_ADC] = 0x0a,
		[Z_SEQ_DAC] = 0x02,
		[Z_SEQ_DIRECT_DAC] = 0x06,
	},
	.streams = {
		[Z_SEQ_PLAYBACK_STREAM] = 0x14,
		[Z_SEQ_DIRECT_REF_STREAM] = 0x07,
		[Z_SEQ_DSP_PLAYBACK_STREAM] = 0x0c,
		[Z_SEQ_PLAYBACK_CP] = 0x48,
		[Z_SEQ_RCA_SRC_CP] = 0x91,
		[Z_SEQ_WUH_CONN] = 0x0a,
	},
	.rca_src_ctl = 0x18a020,
	.src_clock_96 = 0x43, .src_clock_192 = 0x83,
	.pmr1_pdsns = 1,
};

const struct z_card_desc z_cards[] = {
	/* Sound Blaster Z: three PCI/codec subsystem pairs, one board. */
	Z_PROFILE_ROW(Z_CARD_Z,   0x0023, 0x11020023, "Sound Blaster Z",
		      "SB-Z", z_pincfg_zbase, 0),
	Z_PROFILE_ROW(Z_CARD_Z,   0x0024, 0x11020024, "Sound Blaster Z",
		      "SB-Z", z_pincfg_zbase, 0),
	/* 0027 has no PinConfig block; use the inherited global block. */
	Z_PROFILE_ROW(Z_CARD_Z,   0x0027, 0x11020027, "Sound Blaster Z",
		      "SB-Z", z_pincfg_z27, 0),
	Z_PROFILE_ROW(Z_CARD_ZX,  0x0025, 0x11020025, "Sound Blaster Zx",
		      "SB-Zx", z_pincfg_zbase, Z_CAP_FRONT_PANEL),
	Z_PROFILE_ROW(Z_CARD_ZSE, 0x0028, 0x11020028, "Sound Blaster Z SE",
		      "SB-ZSE", z_pincfg_zbase, 0),
	{ .id = Z_CARD_ZXR, .pci_subsys = 0x0033, .codec_ssid = 0x11020033,
	  .name = "Sound Blaster ZxR", .driver_id = "SB-ZxR",
	  .z_caps = Z_ZXR_Z_CAPS,
	  .fx = &zxr_fx_profile,
	  .pcm = &zxr_pcm_profile, .seq_hw = &zxr_seq_hw,
	  .pincfg = zxr_pincfgs, .pincfg_count = ARRAY_SIZE(zxr_pincfgs),
	  .gpio = NULL, .optical = &zxr_optical,
	  .out_pins = { 2, 3, 5 }, .out_spk = { 1, 1, 0 },
	  .out_hp = { 0, 1, 1 }, .dac2port_spk = 0x24, .dac2port_hp = 0x21,
	  .alt_dac_mapping = Z_ALT_DAC_MAPPING, .use_alt_dacmap = false,
	  .calib_delay_us = { 0, 0, 220, 220, 220, 220 },
	  .main_cad = 1, .dbpro_cad = 2, .dbpro_ssid = 0x1102003f,
	  .firmware_name = "ctefx.bin", .dsp_ready_addr = 0x40004,
	  .direct_capable = true, .pmr1_pdsns = 1, .line_out_clamp = false },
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

const struct z_card_desc *z_card(const struct creative_chip *chip)
{
	return chip->board ? chip->board->z : NULL;
}

bool z_is_card(const struct creative_chip *chip, enum z_card_id id)
{
	const struct z_card_desc *d = z_card(chip);

	return d && d->id == id;
}
