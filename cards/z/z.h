/* SPDX-License-Identifier: GPL-2.0-or-later
 * Z-family contract: the ZxR, Z, Zx and Z SE descriptors and the lookup
 * helpers the family layer will use. Card-only code lives in
 * cards/z/zxr/, cards/z/z/, cards/z/zx/ and cards/z/zse/.
 */
#ifndef __CREATIVE_Z_H
#define __CREATIVE_Z_H

#include <linux/types.h>

enum z_card_id {
	Z_CARD_Z,
	Z_CARD_ZX,
	Z_CARD_ZSE,
	Z_CARD_ZXR,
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
};

extern const struct z_card_desc z_cards[];
extern const unsigned int z_card_count;

const struct z_card_desc *z_card_by_pci(u16 subsys);
const struct z_card_desc *z_card_by_codec(u32 ssid);

#endif /* __CREATIVE_Z_H */
