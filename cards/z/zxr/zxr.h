/* SPDX-License-Identifier: GPL-2.0-or-later
 * ZxR / Z-family types and constants. Card-local: the generic engine
 * includes this header, but no other card's code lives here.
 */
#ifndef __CREATIVE_ZXR_H
#define __CREATIVE_ZXR_H
#include <linux/types.h>
#include "../z.h"
struct snd_kcontrol;
struct z_outfx;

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
#define ZXR_DIRECT_PCM		1
#define ZXR_OPTICAL_PCM		4
#define ZXR_PASSTHROUGH_PCM	5
#define ZXR_RATE_MAX_6CH	96000
#define CREATIVE_XCAP_SLOTS		(ZXR_XCAP_LINE_IN + 1)

/* ZxR-only runtime state (chip->zxr); the family state is struct z_state. */
struct zxr_state {
	bool		optical_ready;
	bool		optical_touched;
	bool		optical_retry_blocked;
	bool		optical_nonaudio;
	bool		direct_cleanup;
	bool		direct_hp;
	bool		hp_high_gain;
	bool		hp_gain_valid;
	bool		hp_load_requested;
	struct snd_kcontrol *hp_gain_ctl;
	bool		line_in_enabled;
	bool		line_in_prepared;
	unsigned int	dbpro_wakes;
	unsigned int	dbpro_gone;
	unsigned int	dbpro_hotplug;
};

struct creative_xcap;
const struct creative_xcap *creative_zxr_xcap_desc(unsigned int i);
int zxr_send_dbpro_verbs(struct creative_chip *chip);
#endif
