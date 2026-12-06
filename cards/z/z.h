/* SPDX-License-Identifier: GPL-2.0-or-later
 * Z-family contract: the ZxR, Z, Zx and Z SE descriptors and the lookup
 * helpers the family layer will use. Card-only code lives in
 * cards/z/zxr/, cards/z/z/, cards/z/zx/ and cards/z/zse/.
 */
#ifndef __CREATIVE_Z_H
#define __CREATIVE_Z_H

#include <linux/bits.h>
#include <linux/types.h>
#include <sound/memalloc.h>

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

/* Family-shared ZxR/Z/Zx/Z SE types (names keep the ZxR prefix until the
 * family rename step). */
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


struct z_pincfg {
	u8	nid;
	u32	cfg;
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
	const struct z_pincfg *pincfg;
	unsigned int	pincfg_count;
	u8		out_pins[3];	/* output-switch GPIO pins */
	u8		out_spk[3];	/* their values for speakers */
	u8		out_hp[3];	/* their values for headphones */
	u8		dac2port_spk;
	u8		dac2port_hp;
	unsigned int	calib_delay_us;
	u8		main_cad;
	u8		dbpro_cad;
	u32		dbpro_ssid;
	const char	*firmware_name;
	u32		dsp_ready_addr;
	bool		direct_capable;
	u8		pmr1_snsp;
	u8		pmr1_pdsns;
	bool		line_out_clamp;
};

extern const struct z_card_desc z_cards[];
extern const unsigned int z_card_count;

const struct z_card_desc *z_card_by_pci(u16 subsys);
const struct z_card_desc *z_card_by_codec(u32 ssid);
const struct z_card_desc *z_family_select(u16 pci_subsys, u32 codec_ssid);
const struct z_card_desc *z_card(const struct creative_chip *chip);
bool z_is_card(const struct creative_chip *chip, enum z_card_id id);

struct creative_board;
struct creative_chip;
extern const struct creative_board creative_board_z;
extern const struct creative_board creative_board_zx;
extern const struct creative_board creative_board_zse;

#endif /* __CREATIVE_Z_H */
