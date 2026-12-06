// SPDX-License-Identifier: GPL-2.0-or-later
// Z-family card descriptors: PCI subsystem and codec SSID from the
// 6.0.102.0075 ctHda.inf. No binding yet; the board layer consumes this
// table once the Z-family bring-up lands.
#include <linux/kernel.h>
#include "z.h"

const struct z_card_desc z_cards[] = {
	/* Sound Blaster Z: three PCI/codec subsystem pairs, one board. */
	{ Z_CARD_Z,   0x0023, 0x11020023, "Sound Blaster Z",    "SB-Z" },
	{ Z_CARD_Z,   0x0024, 0x11020024, "Sound Blaster Z",    "SB-Z" },
	{ Z_CARD_Z,   0x0027, 0x11020027, "Sound Blaster Z",    "SB-Z" },
	{ Z_CARD_ZX,  0x0025, 0x11020025, "Sound Blaster Zx",   "SB-Zx" },
	{ Z_CARD_ZSE, 0x0028, 0x11020028, "Sound Blaster Z SE", "SB-ZSE" },
	{ Z_CARD_ZXR, 0x0033, 0x11020033, "Sound Blaster ZxR",  "SB-ZxR" },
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

const struct z_card_desc *z_card_by_codec(u32 ssid)
{
	unsigned int i;

	for (i = 0; i < ARRAY_SIZE(z_cards); i++)
		if (z_cards[i].codec_ssid == ssid)
			return &z_cards[i];
	return NULL;
}
