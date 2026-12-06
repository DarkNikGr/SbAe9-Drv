// SPDX-License-Identifier: GPL-2.0-or-later
// Sound Blaster Z / Zx / Z SE: shared Z-family quirks.
//
// The ZxR is the captured/reference board; the other Z-family cards use the
// same CA0132 codec and the ZxR engine with a different jack/capability
// profile. This file is the home for their differences (added as they are
// verified); it must not contain AE-9 or AE-7 code.
#include "creative.h"
