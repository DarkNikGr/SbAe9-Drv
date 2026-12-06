/* SPDX-License-Identifier: GPL-2.0-or-later
 * ZxR / Z-family types and constants. Card-local: the generic engine
 * includes this header, but no other card's code lives here.
 */
#ifndef __CREATIVE_ZXR_H
#define __CREATIVE_ZXR_H
#include <linux/types.h>
#include <sound/memalloc.h>
struct snd_kcontrol;
struct zxr_outfx;

#define ZXR_CAPTURE_TAG 2
#define ZXR_WUH_ADC 0x0a

/* What U Hear: extra capture slot 1, HDA input descriptor 2. */
#define CREATIVE_XCAP_WUH 1
#define CREATIVE_WUH_STREAM_IDX 2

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

enum zxr_output {
	ZXR_HEADPHONES,
	ZXR_SPEAKERS,
	ZXR_DIRECT,
};

/* DSP 0x80/0x04 speaker layout; 2.0 keeps the old stereo 1.0/8.0 toggle. */
enum zxr_speaker_cfg {
	ZXR_SPK_2_0,
	ZXR_SPK_2_1,
	ZXR_SPK_4_0,
	ZXR_SPK_4_1,
	ZXR_SPK_5_1,
	ZXR_SPK_COUNT,
};

enum zxr_dsp_playback_ref {
	ZXR_DSP_REF_ABSENT,
	ZXR_DSP_REF_OWNED,
	ZXR_DSP_REF_UNKNOWN,
};

enum zxr_pcm_path {
	ZXR_PCM_PLAYBACK,
	ZXR_PCM_MIC,
	ZXR_PCM_WUH,
	ZXR_PCM_OPTICAL,
	ZXR_PCM_COUNT,
};

struct zxr_retained_dma {
	struct snd_dma_buffer audio;
	void *bdl;
	dma_addr_t addr;
	size_t size;
};

enum zxr_infx_control {
	ZXR_INFX_MASTER,
	ZXR_INFX_NR,
	ZXR_INFX_NR_LEVEL,
	ZXR_INFX_AEC,
	ZXR_INFX_SVM,
	ZXR_INFX_SVM_LEVEL,
	ZXR_INFX_FOCUS,
	ZXR_INFX_FOCUS_WIDTH,
	ZXR_INFX_MORPH,
	ZXR_INFX_MORPH_PRESET,
	/*
	 * Mic EQ: enable at VIP 0x95/0x13 and eight band gains at
	 * 0x95/0x14..0x1b (float dB). The state is signed because the gains
	 * are negative below flat; see creative_zxr_infx.c.
	 */
	ZXR_INFX_MICEQ,
	ZXR_INFX_MICEQ_BAND0,
	ZXR_INFX_MICEQ_BAND1,
	ZXR_INFX_MICEQ_BAND2,
	ZXR_INFX_MICEQ_BAND3,
	ZXR_INFX_MICEQ_BAND4,
	ZXR_INFX_MICEQ_BAND5,
	ZXR_INFX_MICEQ_BAND6,
	ZXR_INFX_MICEQ_BAND7,
	ZXR_INFX_COUNT,
};

struct zxr_infx_state {
	s16 value[ZXR_INFX_COUNT];
};

#endif
