// SPDX-License-Identifier: GPL-2.0-or-later
// Sound Blaster Z SE (PCI 1102:0012 / subsystem 0028, codec 11020028).
//
// Build-only skeleton. The probe is not wired into root selection and no
// PCI id_table entry is added. The stubs keep the first-probe contract in
// one place and return -EOPNOTSUPP until C5-C8 provide the family helpers.

#include <linux/errno.h>

#include "../../common/creative_board.h"
#include "../z.h"

static int zse_identify(struct creative_chip *chip)
{
	return -EOPNOTSUPP;
}

static int zse_bringup(struct creative_chip *chip)
{
	dev_err(chip->dev,
		"Z SE: bring-up not implemented yet (C5-C8 pending)\n");
	return -EOPNOTSUPP;
}

static int zse_pcm_init(struct creative_chip *chip)
{
	return z_pcm_init_base(chip);	/* PCM 0 only, Z default profile */
}

static int zse_controls_add(struct creative_chip *chip)
{
	return -EOPNOTSUPP;
}

static int zse_shutdown(struct creative_chip *chip)
{
	return -EOPNOTSUPP;
}

static const struct creative_board_ops zse_ops = {
	.identify = zse_identify,
	.bringup = zse_bringup,
	.shutdown = zse_shutdown,
	.pcm_init = zse_pcm_init,
	.add_controls = zse_controls_add,
};

const struct creative_board creative_board_zse = {
	.subsys = 0,
	.name = "Sound Blaster Z SE",
	.driver_id = "SB-ZSE",
	.family = CREATIVE_FAMILY_Z,
	.z = &z_cards[4],
	.caps = 0,
	.ops = &zse_ops,
};
