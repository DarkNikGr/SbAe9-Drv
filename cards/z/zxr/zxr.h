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

/* ZxR runtime state (chip->zxr). */
struct zxr_state {
	struct mutex		mutex;
	spinlock_t		start_lock; /* PCM START versus route changes */
	struct zxr_retained_dma	retained[ZXR_PCM_COUNT];
	bool			in_reset; /* confirmed GCTL reset; under mutex */
	bool			codec_valid;
	bool			streams_touched;
	bool			irq_registered;
	bool			optical_ready;
	bool			optical_touched;
	bool			optical_retry_blocked;
	bool			optical_nonaudio;
	enum zxr_output		output; /* under mutex */
	bool			output_valid; /* under start_lock */
	bool			processed_route_ready; /* under mutex */
	u8			src_clock; /* last verified clock, 0 if unknown */
	u8			playback_nid; /* tag programmed or attempted */
	bool			direct_cleanup; /* Direct pin and stream 0x14 */
	bool			direct_hp; /* Direct follows Headphones (ACM) */
	enum zxr_dsp_playback_ref dsp_playback_ref; /* under mutex */
	u8			dsp_ref_floor; /* count without our reference */
	u8			dsp_ref_bindings; /* active 0x05 and 0x0b */
	u8			volume[2]; /* HDA amp steps, under mutex */
	/* Master Playback Switch: DAC amp mute bit, independent of the stored
	 * volume. Under mutex.
	 */
	bool			muted;
	u8			speaker_cfg; /* enum zxr_speaker_cfg, under mutex */
	bool			hp_high_gain; /* under mutex */
	bool			hp_gain_valid; /* under mutex */
	/* User's 600 ohm request; survives output switches and suspend. The
	 * applied/valid pair above only says what the relay was last told. */
	bool			hp_load_requested; /* under mutex */
	struct snd_kcontrol	*hp_gain_ctl;
	/* Runtime that was live in Direct when the output changed; its
	 * >96 kHz re-prepare is refused once so the app reopens at 96 kHz. */
	struct snd_pcm_runtime	*reneg_runtime; /* under mutex */
	/* Read-only, debounced ACM headphone-jack presence (pin sense 0xf09),
	 * exposed as "Headphone Jack" and debugfs "jack". This never changes
	 * routing: Windows does not auto-mute speakers unless the control
	 * panel enables its opt-in HeadphoneMuteSpeaker policy. */
	bool			jack_present; /* under mutex */
	bool			jack_valid; /* under mutex */
	unsigned long		jack_sampled; /* jiffies, under mutex */
	u8			capture_volume[2];
	u8			mic_boost;
	bool			capture_enabled;
	bool			line_in_enabled; /* pin 0x11 mute, under mutex */
	bool			line_in_prepared; /* under mutex */
	bool			mic_needs_setup; /* under mutex */
	/* In the applied state, MASTER is the effective VIP route. */
	struct zxr_infx_state	infx_requested, infx_applied;
	bool			infx_valid;
	bool			capture_primed; /* under mutex */
	bool			capture_diag_done; /* under mutex */
	struct snd_pcm		*wuh_pcm;
	u16			wuh_format;
	bool			wuh_pin_touched; /* under mutex */
	struct zxr_outfx	*outfx; /* under mutex */
	/* Mic Monitor: the requested ALSA switch state, its 0..100 level, and
	 * the two internal mic-to-output loopbacks' applied state (0x37 req 8
	 * and 0x10). Under mutex.
	 */
	bool			monitor;
	u8			monitor_level;
	bool			monitor_active;
	struct snd_kcontrol	*monitor_ctl;
	/* DBpro presence/wake handling (core.c, pcm.c): a codec that is
	 * asleep after a reload/resume is woken before capture; a codec that
	 * connects later is adopted from STATESTS. Counters are for debugfs
	 * state only. */
	unsigned int		dbpro_wakes;
	unsigned int		dbpro_gone;
	unsigned int		dbpro_hotplug;
	bool			capture_dirty, boost_dirty;
};

struct creative_xcap;
const struct creative_xcap *creative_zxr_xcap_desc(unsigned int i);
#endif
