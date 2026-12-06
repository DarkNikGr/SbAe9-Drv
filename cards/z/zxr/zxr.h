/* SPDX-License-Identifier: GPL-2.0-or-later
 * ZxR / Z-family types and constants. Card-local: the generic engine
 * includes this header, but no other card's code lives here.
 */
#ifndef __CREATIVE_ZXR_H
#define __CREATIVE_ZXR_H
#include <linux/types.h>
#include <linux/workqueue.h>
#include "../z.h"
struct snd_kcontrol;
struct z_outfx;

#define ZXR_CAPTURE_TAG 2
#define ZXR_WUH_ADC 0x0a

#define Z_ZXR_Z_CAPS	(Z_CORE_Z_CAPS | Z_CAP_DBPRO | Z_CAP_600OHM | \
			 Z_CAP_I2S_DAC | Z_CAP_SURROUND_RELAY | \
			 Z_CAP_FRONT_PANEL | Z_CAP_192KSR | Z_CAP_DIRECT)

/*
 * The ZxR descriptor row lives here, with the card data it points at. The
 * family table includes it through this macro so cards/z/z_cards.c does not
 * spell any card-only symbol; the macro name itself stays family-neutral.
 */
#define Z_CARD_ROW_ZXR {						\
	.id = Z_CARD_ZXR, .pci_subsys = 0x0033, .codec_ssid = 0x11020033, \
	.name = "Sound Blaster ZxR", .driver_id = "SB-ZxR",		\
	.z_caps = Z_ZXR_Z_CAPS,						\
	.fx = &zxr_fx_profile,						\
	.pcm = &zxr_pcm_profile, .seq_hw = &zxr_seq_hw,			\
	.seq_ops = &zxr_seq_ops,					\
	.pincfg = zxr_pincfgs, .pincfg_count = ARRAY_SIZE(zxr_pincfgs),	\
	.gpio = NULL, .optical = &zxr_optical,				\
	.out_pins = { 2, 3, 5 }, .out_spk = { 1, 1, 0 },		\
	.out_hp = { 0, 1, 1 }, .dac2port_spk = 0x24, .dac2port_hp = 0x21, \
	.alt_dac_mapping = Z_ALT_DAC_MAPPING, .use_alt_dacmap = false,	\
	.calib_delay_us = { 0, 0, 220, 220, 220, 220 },			\
	.main_cad = 1, .dbpro_cad = 2, .dbpro_ssid = 0x1102003f,	\
	.firmware_name = "ctefx.bin", .dsp_ready_addr = 0x40004,	\
	.direct_capable = true, .pmr1_pdsns = 1, .line_out_clamp = false, \
	.capture_max = 0x63, .mic_boost_max = 3,			\
}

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

#define ZXR_MAIN_CAD		Z_MAIN_CAD
#define ZXR_CODEC_ID		Z_CODEC_ID
#define ZXR_CODEC_SUBSYS	Z_CODEC_SUBSYS_ZXR
#define ZXR_DBPRO_SUBSYS	0x1102003f
#define ZXR_FRONT_PIN		0x0b
#define ZXR_REAR_HP_PIN		0x0f
#define ZXR_ACM_HP_PIN		0x10
#define ZXR_CENTER_LFE_PIN	0x10	/* same widget as the ACM headphone pin */
#define ZXR_REAR_SURR_PIN	0x11
#define ZXR_MIC_PIN		0x12
#define ZXR_DAC			0x02
#define ZXR_ACM_PIN_DAC		0x03	/* ZxR center/LFE DAC */
#define ZXR_REAR_DAC		0x04	/* ZxR rear surround DAC */
#define ZXR_DIRECT_DAC		0x06
#define ZXR_DECODE_LOOP		0x0c
#define ZXR_ADC			0x07
#define ZXR_WUH_PIN		0x13
#define ZXR_WUH_CONN		0x0a
#define ZXR_SR_16		0x04
#define ZXR_SR_44_1		0x08
#define ZXR_SR_48		0x09
#define ZXR_SR_88_2		0x0a
#define ZXR_SR_96		0x0b
#define ZXR_SR_192		0x0e
#define ZXR_ROUTE_WORDS		256
#define ZXR_VOLUME_MAX		0x5a /* 0 dB, 1 dB per step */
#define ZXR_VOLUME_DEFAULT	(ZXR_VOLUME_MAX - 36)
#define ZXR_GPIO_CTL		0x320
#define ZXR_HP_GAIN_PIN		1
#define ZXR_GPIO_CMD_MASK	(GENMASK(3, 0) | BIT(8))
/*
 * Pin-sense bit 31 is the HDA presence-detect bit. The ACM jack is sampled
 * three times 10 ms apart and the majority is reported, so a single noisy
 * read cannot flip the read-only "Headphone Jack" control. Results are
 * cached for 250 ms because a control getter must not sleep on every poll.
 */
#define ZXR_PIN_SENSE_PRESENT	BIT(31)
#define ZXR_JACK_PIN		ZXR_ACM_HP_PIN
#define ZXR_JACK_SAMPLES	3
#define ZXR_JACK_SAMPLE_US	10000
#define ZXR_JACK_SAMPLE_US_MAX	12000
#define ZXR_JACK_CACHE_MS	250
#define ZXR_HEADPHONE_PIN_ON	(AC_PINCTL_OUT_EN | AC_PINCTL_HP_EN)
#define ZXR_CAPTURE_ZERO_DB	0x5a
#define ZXR_CAPTURE_MAX		0x63 /* +9 dB */
#define ZXR_LINE_IN_ADC		0x08 /* DBpro RCA line-in converter */
#define ZXR_LINE_IN_PIN		0x11 /* DBpro RCA line-in pin (codec 2) */
/*
 * ADC 0x08's input-amp register (caps 0x00031700: offset 0, 23 steps of
 * 0.75 dB) reads back exactly what is written but is not in the RCA audio
 * path: the captured level is identical at every step. Pin 0x11 has no
 * amp, so only its input enable is a real control (the mute switch).
 */
#define ZXR_LINE_IN_PIN_ON	(AC_PINCTL_IN_EN | AC_PINCTL_VREF_80)
#define ZXR_MIC_BOOST_MAX	3 /* +30 dB */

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
	struct snd_kcontrol *jack_ctl;
	struct delayed_work jack_work;
	bool		jack_work_init;
	bool		line_in_enabled;
	bool		line_in_prepared;
	unsigned int	dbpro_wakes;
	unsigned int	dbpro_gone;
	unsigned int	dbpro_hotplug;
};

struct creative_xcap;
const struct creative_xcap *z_xcap_desc(unsigned int i);
int zxr_send_dbpro_verbs(struct creative_chip *chip);
int zxr_pmr1(struct creative_chip *chip);
int z_mute_pins(struct creative_chip *chip);
int z_setup_output(struct creative_chip *chip, bool speakers);
int zxr_direct_route(struct creative_chip *chip, unsigned int rate);
int zxr_direct_clock(struct creative_chip *chip, bool high_rate);
int z_set_dsp_playback_ref(struct creative_chip *chip, bool on);
int zxr_start_dsp_streams(struct creative_chip *chip);
int z_gpio_command(struct creative_chip *chip, u16 command);
#endif
