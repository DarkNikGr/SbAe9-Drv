// SPDX-License-Identifier: GPL-2.0-or-later
// AE-9-only entry points used by the generic engine.
#ifndef __CREATIVE_AE9_CARD_H
#define __CREATIVE_AE9_CARD_H
struct creative_chip;
void ae9_dac_filter_init(struct creative_chip *chip);
void ae9_dac_filter_reapply(struct creative_chip *chip);
int ae9_dac_filter_add(struct creative_chip *chip);
#endif
