// SPDX-License-Identifier: GPL-2.0-or-later
// Z family core unit: the ZxR (and the Z/Zx/Z SE quirks) share this
// translation unit. The ZxR file is card-local; the Z file holds the
// remaining Z-family quirks. The family descriptor table is not bound yet.
#include "z/z.c"
#include "zxr/zxr_data.c"
#include "z_cards.c"
#include "zse/zse.c"
#include "z_core.c"
#include "z_seq.c"
#include "zxr/zxr_seq.c"
#include "z_fx.c"
#include "zxr/zxr_pcm.c"
#include "zxr/zxr_core.c"
#include "z/z_route.c"
#include "z_bringup.c"
