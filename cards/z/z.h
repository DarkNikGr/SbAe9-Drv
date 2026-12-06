/* SPDX-License-Identifier: GPL-2.0-or-later
 * Z-family contract: the ZxR, Z, Zx and Z SE descriptors and the lookup
 * helpers the family layer will use. Card-only code lives in
 * cards/z/zxr/, cards/z/z/, cards/z/zx/ and cards/z/zse/.
 */
#ifndef __CREATIVE_Z_H
#define __CREATIVE_Z_H

#include <linux/bits.h>
#include <linux/types.h>

enum z_card_id {
	Z_CARD_Z,
	Z_CARD_ZX,
	Z_CARD_ZSE,
	Z_CARD_ZXR,
};

/* Z-family capabilities; generic caps stay in creative_board.h. */
#define Z_CAP_DBPRO		BIT(0)	/* second codec, PCM 3/5/6, wake */
#define Z_CAP_600OHM		BIT(1)	/* GPIO 1 load relay */
#define Z_CAP_I2S_DAC		BIT(2)	/* PCM1794A/PCM1798 path */
#define Z_CAP_SURROUND_RELAY	BIT(3)	/* GPIO 2/3/5 relay set */
#define Z_CAP_MAIN_OPTICAL	BIT(4)	/* main-codec 0x0c/0x0d/0x0e */
#define Z_CAP_ALT_DACMAP	BIT(5)	/* 0xff010200 route */
#define Z_CAP_HPAMP_SHDN	BIT(6)	/* GPIO 4 headphone-amp shutdown */
#define Z_CAP_FRONT_PANEL	BIT(7)	/* ACM/front-panel header */
#define Z_CAP_192KSR		BIT(8)	/* external-DAC 192 kHz select */
#define Z_CAP_FP_DETECT		BIT(9)	/* GPIO 2 front-panel detect */

struct z_pincfg {
	u8	nid;
	u32	cfg;
};

/*
 * One PCI/codec variant. Z has three PCI subsystems/codec SSIDs and shares
 * one board; Zx, Z SE and ZxR each have one.
 */
struct z_card_desc {
	enum z_card_id	id;
	u16		pci_subsys;	/* PCI subsystem device */
	u32		codec_ssid;	/* HDAUDIO codec subsystem id */
	const char	*name;		/* card shortname */
	const char	*driver_id;	/* card->driver, e.g. SB-ZxR */
	u32		caps;		/* Z_CAP_* plus generic CREATIVE_CAP_* */
	const struct z_pincfg *pincfg;
	unsigned int	pincfg_count;
	u8		out_pins[3];	/* output-switch GPIO pins */
	u8		out_spk[3];	/* their values for speakers */
	u8		out_hp[3];	/* their values for headphones */
	u8		dac2port_spk;
	u8		dac2port_hp;
	unsigned int	calib_delay_us;
};

extern const struct z_card_desc z_cards[];
extern const unsigned int z_card_count;

const struct z_card_desc *z_card_by_pci(u16 subsys);
const struct z_card_desc *z_card_by_codec(u32 ssid);
const struct z_card_desc *z_family_select(u16 pci_subsys, u32 codec_ssid);

extern const struct creative_board creative_board_z;
extern const struct creative_board creative_board_zx;
extern const struct creative_board creative_board_zse;

#endif /* __CREATIVE_Z_H */
