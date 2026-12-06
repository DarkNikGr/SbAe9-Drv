/* SPDX-License-Identifier: GPL-2.0-or-later
 * ZxR / Z-family types and constants. Card-local: the generic engine
 * includes this header, but no other card's code lives here.
 */
#ifndef __CREATIVE_ZXR_H
#define __CREATIVE_ZXR_H
#include <linux/types.h>
#include "../z.h"
struct snd_kcontrol;
struct zxr_outfx;

#define ZXR_CAPTURE_TAG 2
#define ZXR_WUH_ADC 0x0a

/* ZxR DBpro capture: TOSLINK in on input descriptor 1 (BAR0+0xa0) and the
 * RCA line-in on input descriptor 3 (BAR0+0xe0). The latter needs a fourth
 * input descriptor: on a controller with only three it would overlap the
 * first playback descriptor, so that PCM is not registered there. */
#define ZXR_DBPRO_CAD		2
#define ZXR_XCAP_OPTICAL_IN	3
#define ZXR_XCAP_LINE_IN	4
#define ZXR_OPTICAL_IN_PCM	3
#define ZXR_LINE_IN_PCM		6
#define CREATIVE_XCAP_SLOTS		(ZXR_XCAP_LINE_IN + 1)

struct creative_xcap;

/* ZxR runtime state (chip->zxr). */


struct creative_xcap;
const struct creative_xcap *creative_zxr_xcap_desc(unsigned int i);
#endif
