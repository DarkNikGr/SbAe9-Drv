/* SPDX-License-Identifier: GPL-2.0-or-later
 * Z-family contract: the ZxR, Z, Zx and Z SE descriptors and the lookup
 * helpers the family layer will use. Card-only code lives in
 * cards/z/zxr/, cards/z/z/, cards/z/zx/ and cards/z/zse/.
 */
#ifndef __CREATIVE_Z_H
#define __CREATIVE_Z_H

#include <linux/bits.h>
#include <linux/mutex.h>
#include <linux/sizes.h>
#include <linux/spinlock.h>
#include <linux/types.h>
#include <sound/memalloc.h>

struct creative_chip;

#define Z_MAIN_CAD		1
#define Z_MAIN_DAC		0x02	/* main front DAC widget */
#define Z_CODEC_ID		0x11020011
#define Z_CODEC_SUBSYS_ZXR	0x11020033
#define Z_ROUTE_WORDS		256
#define Z_SR_16			0x04
#define Z_SR_48			0x09
#define Z_SR_96			0x0b
#define Z_CAPTURE_ZERO_DB	0x5a
#define Z_CAPTURE_TAG		2
#define Z_PCM_BDL_ENTRY_BYTES	SZ_4K
#define Z_WUH_ADC		0x0a

struct snd_kcontrol;
struct snd_pcm;
struct snd_pcm_runtime;
struct snd_pcm_ops;
struct creative_xcap;
struct z_outfx;
struct z_outfx_param;

/* PCM device map and limits. A card descriptor may point at its own row;
 * a NULL descriptor uses the Z/Zx/Z SE default (PCM 0/2/3/4, no Direct). */
struct z_pcm_profile {
	u8 direct_pcm;		/* 0xff = absent */
	u8 optical_in_pcm;
	u8 optical_out_pcm;
	u8 passthrough_pcm;	/* 0xff = absent */
	u8 wuh_pcm;		/* 0xff = absent */
	u8 pcm0_channels;	/* 2 or 6 */
	unsigned int rate_max;	/* stereo playback max */
	unsigned int rate_max_6ch;
	u32 rates;		/* common SNDRV_PCM_RATE_* bits */
	bool pcm0_capture;	/* PCM 0 has the capture direction */
	bool main_optical;	/* codec 1 optical, not DBpro */
	bool wuh_6ch;		/* What U Hear exposes 5.1 */
	const char *tag;	/* dmesg prefix, e.g. "ZxR" */
	const char *pcm0_name;	/* NULL = use the card shortname */
	const char *wuh_name;
	const struct creative_xcap *(*xcap_desc)(unsigned int i);
	unsigned int (*xcap_idx_for_device)(const struct creative_chip *chip,
					    unsigned int device);
	/* Card-only optical transport hooks; NULL uses the family default. */
	bool (*optical_available)(struct creative_chip *chip);
	int (*optical_setup)(struct creative_chip *chip);
	void (*optical_error)(struct creative_chip *chip, int err);
};

enum z_card_id {
	Z_CARD_Z,
	Z_CARD_ZX,
	Z_CARD_ZSE,
	Z_CARD_ZXR,
};

/* Z-family capabilities; generic caps stay in creative_board.h. */
#define Z_CAP_DBPRO		BIT(0)	/* second codec, PCM 3/4/5/6, wake */
#define Z_CAP_600OHM		BIT(1)	/* GPIO 1 load relay */
#define Z_CAP_I2S_DAC		BIT(2)	/* PCM1794A/PCM1798 path */
#define Z_CAP_SURROUND_RELAY	BIT(3)	/* GPIO 2/3/5 relay set */
#define Z_CAP_MAIN_OPTICAL	BIT(4)	/* main-codec 0x0c/0x0d/0x0e */
#define Z_CAP_ALT_DACMAP	BIT(5)	/* 0xff010200 route */
#define Z_CAP_HPAMP_SHDN	BIT(6)	/* GPIO 4 headphone-amp shutdown */
#define Z_CAP_FRONT_PANEL	BIT(7)	/* ACM/front-panel header */
#define Z_CAP_192KSR		BIT(8)	/* external-DAC 192 kHz select */
#define Z_CAP_FP_DETECT		BIT(9)	/* GPIO 2 front-panel detect */
#define Z_CAP_INPUTS		BIT(10)	/* mic / What U Hear */
#define Z_CAP_SURROUND		BIT(11)	/* 5.1 outputs */
#define Z_CAP_SBX		BIT(12)	/* SBX effects */
#define Z_CAP_EQ		BIT(13)	/* equalizer */
#define Z_CAP_CV		BIT(14)	/* CrystalVoice / InFX */
#define Z_CAP_SPK_SETUP		BIT(15)	/* speaker levels/distances */
#define Z_CAP_DIRECT		BIT(16)	/* Direct output */

#define Z_CORE_Z_CAPS	(Z_CAP_INPUTS | Z_CAP_SURROUND | Z_CAP_SBX | \
			 Z_CAP_EQ | Z_CAP_CV | Z_CAP_SPK_SETUP)

/* All Z/Zx/Z SE common bits; 0025 adds Z_CAP_FRONT_PANEL in its row. */
#define Z_PROFILE_Z_CAPS (Z_CORE_Z_CAPS | Z_CAP_MAIN_OPTICAL | \
			  Z_CAP_ALT_DACMAP | Z_CAP_HPAMP_SHDN | \
			  Z_CAP_FP_DETECT | Z_CAP_192KSR)

#define Z_ALT_DAC_MAPPING 0xff010200u

/* Family-shared ZxR/Z/Zx/Z SE types (names keep the ZxR prefix until the
 * family rename step). */
enum z_output {
	Z_OUTPUT_HEADPHONES,
	Z_OUTPUT_SPEAKERS,
	Z_OUTPUT_DIRECT,
};

/* DSP 0x80/0x04 speaker layout; 2.0 keeps the old stereo 1.0/8.0 toggle. */
enum z_speaker_cfg {
	Z_SPK_2_0,
	Z_SPK_2_1,
	Z_SPK_4_0,
	Z_SPK_4_1,
	Z_SPK_5_1,
	Z_SPK_COUNT,
};

enum z_dsp_playback_ref {
	Z_DSP_REF_ABSENT,
	Z_DSP_REF_OWNED,
	Z_DSP_REF_UNKNOWN,
};

enum z_pcm_path {
	Z_PCM_PLAYBACK,
	Z_PCM_MIC,
	Z_PCM_WUH,
	Z_PCM_OPTICAL,
	Z_PCM_COUNT,
};

struct z_retained_dma {
	struct snd_dma_buffer audio;
	void *bdl;
	dma_addr_t addr;
	size_t size;
};

enum z_infx_control {
	Z_INFX_MASTER,
	Z_INFX_NR,
	Z_INFX_NR_LEVEL,
	Z_INFX_AEC,
	Z_INFX_SVM,
	Z_INFX_SVM_LEVEL,
	Z_INFX_FOCUS,
	Z_INFX_FOCUS_WIDTH,
	Z_INFX_MORPH,
	Z_INFX_MORPH_PRESET,
	/*
	 * Mic EQ: enable at VIP 0x95/0x13 and eight band gains at
	 * 0x95/0x14..0x1b (float dB). The state is signed because the gains
	 * are negative below flat; see zxr_data.c.
	 */
	Z_INFX_MICEQ,
	Z_INFX_MICEQ_BAND0,
	Z_INFX_MICEQ_BAND1,
	Z_INFX_MICEQ_BAND2,
	Z_INFX_MICEQ_BAND3,
	Z_INFX_MICEQ_BAND4,
	Z_INFX_MICEQ_BAND5,
	Z_INFX_MICEQ_BAND6,
	Z_INFX_MICEQ_BAND7,
	Z_INFX_COUNT,
};

struct z_infx_state {
	s16 value[Z_INFX_COUNT];
};

/*
 * Card-only FX capability/defaults. ZxR has the measured InFX map; a card
 * with .fx == NULL exposes no InFX controls and applies no requests.
 */
struct z_fx_profile {
	const struct z_infx_state *infx_defaults;
	bool infx;
	bool mic_eq;
	/*
	 * OutFX profile/defaults. NULL/outfx=false means no OutFX controls and
	 * no effect requests; Z/Zx/Z SE stay here until measured. The ZxR
	 * profile lives in cards/z/zxr/zxr_fx.c.
	 */
	bool outfx;
	const s16 *outfx_defaults;
	unsigned int outfx_default_count;
	u8 outfx_spk_cfg;
	s16 outfx_xover;
	s16 outfx_xbass_spk[3];
	s16 outfx_xbass_hp[3];
};

/*
 * OutFX schema consumed by the family engine. The ZxR owns the tables; a
 * card with .fx == NULL never reaches these accessors.
 */
#define Z_EQ_VALUES 11

struct z_outfx_range {
	s16 min, max, step;
};

struct z_outfx_tables {
	const struct z_outfx_param *params;
	unsigned int param_count;
	const s16 (*eq_curves)[Z_EQ_VALUES];
	unsigned int eq_curve_count;
	const char *const *eq_names;
	unsigned int eq_name_count;
	const s16 *eq_scout;
	const char *const *sv_modes;
	unsigned int sv_mode_count;
	const char *const *spk_names;
	const u32 *spk_cfgs;
	unsigned int spk_count;
	const struct z_outfx_range *ranges;
};

const struct z_outfx_tables *z_outfx_tables(const struct creative_chip *chip);


/* Family Z state (chip->z; chip->zxr is the temporary alias). */
struct z_state {
	struct mutex		mutex;
	spinlock_t		start_lock; /* PCM START versus route changes */
	struct z_retained_dma	retained[Z_PCM_COUNT];
	bool			in_reset; /* confirmed GCTL reset; under mutex */
	bool			codec_valid;
	bool			streams_touched;
	bool			irq_registered;
	bool			optical_ready;
	bool			optical_touched;
	bool			optical_retry_blocked;
	bool			optical_nonaudio;
	enum z_output		output; /* under mutex */
	bool			output_valid; /* under start_lock */
	bool			processed_route_ready; /* under mutex */
	u8			src_clock; /* last verified clock, 0 if unknown */
	u8			playback_nid; /* tag programmed or attempted */
	bool			direct_cleanup; /* Direct pin and stream 0x14 */
	bool			direct_hp; /* Direct follows Headphones (ACM) */
	enum z_dsp_playback_ref dsp_playback_ref; /* under mutex */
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
	struct z_infx_state	infx_requested, infx_applied;
	bool			infx_valid;
	bool			capture_primed; /* under mutex */
	bool			capture_diag_done; /* under mutex */
	struct snd_pcm		*wuh_pcm;
	u16			wuh_format;
	bool			wuh_pin_touched; /* under mutex */
	struct z_outfx	*outfx; /* under mutex */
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

struct z_pincfg {
	u8	nid;
	u32	cfg;
};

enum z_gpio_fn {
	Z_GPIO_ANTIPOP,
	Z_GPIO_EXT_DAC_RESET,
	Z_GPIO_192KSR,
	Z_GPIO_FP_DETECT,
	Z_GPIO_HPAMP_SHDN,
	Z_GPIO_FRONT_MUTE,
	Z_GPIO_NR,
};

struct z_gpio {
	u8	pin;		/* 0..7 */
	bool	valid;
	u8	path;		/* 0 = NID 1 GPIO verbs, 1 = CA0113 BAR2 0x320 */
	bool	input;		/* false = output */
	bool	invert;		/* INF bit 25 */
	u8	on_value;	/* enabled/unmuted/run/192k; 0xff unknown */
};

struct z_optical {
	u8	cad;		/* 1 for Z/Zx/Z SE */
	u8	out_nid;	/* 0x0c */
	u8	out_nid_alt;	/* 0x0d, 0 if none */
	u8	in_nid;		/* 0x0e */
};


enum z_seq_pin {
	Z_SEQ_FRONT_PIN, Z_SEQ_REAR_HP_PIN, Z_SEQ_ACM_HP_PIN,
	Z_SEQ_CENTER_LFE_PIN, Z_SEQ_REAR_SURR_PIN,
	Z_SEQ_MIC_PIN, Z_SEQ_ADC, Z_SEQ_WUH_PIN, Z_SEQ_WUH_ADC,
	Z_SEQ_DAC, Z_SEQ_DIRECT_DAC, Z_SEQ_PIN_COUNT
};

enum z_seq_stream {
	Z_SEQ_PLAYBACK_STREAM, Z_SEQ_DIRECT_REF_STREAM,
	Z_SEQ_DSP_PLAYBACK_STREAM, Z_SEQ_PLAYBACK_CP,
	Z_SEQ_RCA_SRC_CP, Z_SEQ_WUH_CONN, Z_SEQ_COUNT
};

struct z_seq_hw {
	u8	main_cad, dbpro_cad;
	u8	pins[Z_SEQ_PIN_COUNT];
	u8	streams[Z_SEQ_COUNT];
	u32	rca_src_ctl;
	u8	src_clock_96, src_clock_192;
	u8	pmr1_snsp, pmr1_pdsns;
};

struct creative_chip;

struct z_seq_ops {
	int (*pmr1)(struct creative_chip *chip);
	int (*mute_pins)(struct creative_chip *chip);
	int (*set_pin_configs)(struct creative_chip *chip);
	int (*setup_output)(struct creative_chip *chip, bool speakers);
	int (*direct_route)(struct creative_chip *chip, unsigned int rate);
	int (*set_dsp_ref)(struct creative_chip *chip, bool on);
	int (*direct_clock)(struct creative_chip *chip, bool high_rate);
	int (*start_streams)(struct creative_chip *chip);
	int (*gpio_command)(struct creative_chip *chip, u16 command);
	int (*dbpro_prepare)(struct creative_chip *chip);
	int (*line_in_prepare)(struct creative_chip *chip);
	void (*line_in_restore)(struct creative_chip *chip);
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
	u32		z_caps;		/* Z_CAP_* only; never CREATIVE_CAP_* */
	const struct z_fx_profile *fx;	/* card-only InFX/FX profile, NULL = none */
	const struct z_pcm_profile *pcm;	/* NULL = Z/Zx/Z SE default */
	const struct z_seq_hw *seq_hw;	/* family pin/stream profile */
	const struct z_seq_ops *seq_ops;	/* card-only sequence hooks */
	const struct z_pincfg *pincfg;
	unsigned int	pincfg_count;
	const struct z_gpio *gpio;
	const struct z_optical *optical;	/* pointer: static z_cards[] cannot
						 * copy a struct value */
	u8		out_pins[3];	/* output-switch GPIO pins */
	u8		out_spk[3];	/* their values for speakers */
	u8		out_hp[3];	/* their values for headphones */
	u8		dac2port_spk;
	u8		dac2port_hp;
	u32		alt_dac_mapping;
	bool		use_alt_dacmap;
	u16		calib_delay_us[6];	/* FL,FR,C,LFE,RL,RR */
	u8		main_cad;
	u8		dbpro_cad;
	u32		dbpro_ssid;
	const char	*firmware_name;
	u32		dsp_ready_addr;
	bool		direct_capable;
	u8		pmr1_snsp;
	u8		pmr1_pdsns;
	bool		line_out_clamp;
	u8		capture_max;	/* capture-volume steps, 0 = family default */
	u8		mic_boost_max;	/* mic-boost steps, 0 = family default */
};

extern const struct z_card_desc z_cards[];
extern const unsigned int z_card_count;

const struct z_card_desc *z_card_by_pci(u16 subsys);
const struct z_card_desc *z_card_by_codec(u32 ssid);
struct creative_board;
struct creative_chip;

const struct z_card_desc *z_family_select(u16 pci_subsys, u32 codec_ssid);
const struct z_card_desc *z_card(const struct creative_chip *chip);

static inline const struct z_seq_hw *
z_seq_hw(const struct creative_chip *chip)
{
	const struct z_card_desc *d = z_card(chip);

	return d ? d->seq_hw : NULL;
}

static inline u8 z_pin_hw(const struct creative_chip *chip, enum z_seq_pin pin)
{
	const struct z_seq_hw *hw = z_seq_hw(chip);

	return hw ? hw->pins[pin] : 0xff;
}

static inline u8 z_stream_hw(const struct creative_chip *chip,
			     enum z_seq_stream stream)
{
	const struct z_seq_hw *hw = z_seq_hw(chip);

	return hw ? hw->streams[stream] : 0xff;
}

int z_pcm_init_base(struct creative_chip *chip);
extern const struct snd_pcm_ops z_pcm_ops;
void z_pcm_format(struct creative_chip *chip, enum z_pcm_path path, u16 format);
void z_wuh_pcm_init(struct creative_chip *chip);
const struct z_pcm_profile *z_pcm_profile(const struct creative_chip *chip);
int z_hda_start(struct creative_chip *chip);
int z_identify_codec(struct creative_chip *chip, u32 ssid, const char *tag);
int z_bringup_minimal(struct creative_chip *chip);
int z_master_controls_add(struct creative_chip *chip);
int z_shutdown(struct creative_chip *chip);
const struct creative_xcap *z_pcm_xcap_desc(const struct creative_chip *chip,
					    unsigned int i);
unsigned int z_pcm_xcap_idx_for_device(const struct creative_chip *chip,
				       unsigned int device);
int z_load_firmware(struct creative_chip *chip);
int z_send_type_verbs(struct creative_chip *chip,
		      const u32 *card_verbs, size_t card_n);
bool z_is_card(const struct creative_chip *chip, enum z_card_id id);

/* Card hooks implemented in cards/z/zxr/ (one per bound Z-family board). */
int z_set_volume(struct creative_chip *chip, const u8 volume[2]);
int z_select_direct_output(struct creative_chip *chip, bool hp);
int z_direct_mute_sync(struct creative_chip *chip);

static inline bool z_has_cap(const struct creative_chip *chip, u32 cap)
{
	const struct z_card_desc *d = z_card(chip);

	return d && (d->z_caps & cap);
}

extern const struct creative_board creative_board_z;
extern const struct creative_board creative_board_zx;
extern const struct creative_board creative_board_zse;

/* Z route/GPIO/power hooks, implemented in cards/z/z/z_route.c. */
struct z_speaker_state;
extern int z_hw_stage;
extern bool z_pin1_verified;

int z_optical_codec(struct creative_chip *chip);
void z_bar2_init(struct creative_chip *chip);
int z_pre_dsp(struct creative_chip *chip);
int z_set_pin_configs(struct creative_chip *chip);
int z_pmr1(struct creative_chip *chip);
int z_gpio_write(struct creative_chip *chip, enum z_gpio_fn id, bool value);
int z_gpio_init(struct creative_chip *chip);
int z_set_mic_regs(struct creative_chip *chip);
int z_select_output(struct creative_chip *chip, bool speakers);
int z_route_init(struct creative_chip *chip);
u32 z_spk_delay_val(struct creative_chip *chip,
		    const struct z_speaker_state *spk, unsigned int i);

#endif /* __CREATIVE_Z_H */
