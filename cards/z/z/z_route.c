// SPDX-License-Identifier: GPL-2.0-or-later
// Sound Blaster Z / Zx / Z SE: route, GPIO, power and optical hooks.
//
// Included after zxr_core.c (which provides the zxr_* helpers and
// struct zxr_route_entry). The card data lives in z/z.c and z_cards.c.
// Values are verified in docs/dev/reverse/03b-z-verbs.md and
// 03d-z-route-patch.md; every "UNVERIFIED" line needs a hardware capture.

#include <linux/kernel.h>
#include <linux/moduleparam.h>
#include "creative.h"

/*
 * Bring-up stage gate. 0 = identify only (no codec writes); 1 = pins,
 * power and BAR2; 2 = route and output; 3 = full audio.
 * Default 0: the code is inert until a hardware session moves it.
 */
int z_hw_stage;
module_param(z_hw_stage, int, 0444);
MODULE_PARM_DESC(z_hw_stage,
		 "Z bring-up stage: 0 identify, 1 pins/power, 2 route/IO, 3 full");

/*
 * Pin 1 is ExternalDAC_192KSR_Sel in the INF but is toggled per output by
 * the in-tree table. Keep it out of output switching until a Z capture
 * proves the polarity/meaning (04e data note, 03d §1.9).
 */
bool z_pin1_verified;
module_param(z_pin1_verified, bool, 0444);
MODULE_PARM_DESC(z_pin1_verified,
		 "allow output switching to drive GPIO pin 1 (default 0)");

static inline bool z_stage(int n)
{
	return z_hw_stage >= n;
}

/* ---- route words (03b §7.2; CA617 stream_remap_data[1]) ------------- */

static const struct zxr_route_entry z_route_14[] = {
	{ 0, 0x0001f8c0 },	/* dst f8 src c0 */
	{ 1, 0x0001f9c1 },	/* dst f9 src c1 */
	{ 2, 0x0001fac6 },	/* dst fa src c6 */
	{ 3, 0x0001fbc7 },	/* dst fb src c7 */
};

static const struct zxr_route_entry z_route_0c[] = {
	{ 0,  0x0001e0c0 },	/* dst e0 src c0 */
	{ 1,  0x0001e1c1 },	/* dst e1 src c1 */
	{ 2,  0x0001e4c2 },	/* dst e4 src c2 */
	{ 3,  0x0001e5c3 },	/* dst e5 src c3 */
	{ 4,  0x0001e2c4 },	/* dst e2 src c4 */
	{ 5,  0x0001e3c5 },	/* dst e3 src c5 */
	{ 6,  0x0001e8c6 },	/* dst e8 src c6 */
	{ 7,  0x0001e9c7 },	/* dst e9 src c7 */
	{ 8,  0x0001ecc8 },	/* dst ec src c8 */
	{ 9,  0x0001edc9 },	/* dst ed src c9 */
	{ 10, 0x0001eaca },	/* dst ea src ca */
	{ 11, 0x0001ebcb },	/* dst eb src cb */
};

/* ---- helpers ------------------------------------------------------- */

static int __maybe_unused z_send_verbs(struct creative_chip *chip,
				       const u32 *verbs, unsigned int count)
{
	u32 resp;
	unsigned int i;
	int err;

	for (i = 0; i < count; i++) {
		err = creative_corb_send_verb_sync(chip, verbs[i], &resp);
		if (err)
			return err;
		if (resp == U32_MAX)
			return -EIO;
	}
	return 0;
}

/*
 * The 37-entry type table in zxr_seq.c already sends the 0x78c/0x78b
 * optical entries. This is the fallback when type_verbs=0.
 */
int __maybe_unused z_optical_codec(struct creative_chip *chip)
{
	const struct z_card_desc *d = z_card(chip);
	u32 verbs[2];
	unsigned int n = 0;

	if (z_type_verbs_enable)
		return 0;
	if (!d || !d->optical)
		return 0;
	if (!z_stage(2)) {
		dev_info(chip->dev, "Z: optical codec verbs skipped at stage %d\n",
			 z_hw_stage);
		return 0;
	}
	verbs[n++] = creative_verb(d->optical->cad, d->optical->out_nid,
				   0x78c, 2);
	if (d->optical->in_nid)
		verbs[n++] = creative_verb(d->optical->cad, d->optical->in_nid,
					   0x78b, 4);
	return z_send_verbs(chip, verbs, n);
}

/* Z BAR2 init: CA617 ca0113_mmio_init_data_sbz, 03b §3.1. */
void __maybe_unused z_bar2_init(struct creative_chip *chip)
{
	static const struct { u16 offset; u32 value; } init[] = {
		{ 0x400, 0x00000000 }, { 0x408, 0x00000000 },
		{ 0x40c, 0x00000000 },
		{ 0x01c, 0x00820680 },	/* ZxR: 0x00880480 */
		{ 0xc0c, 0x00000083 },	/* ZxR: 0x00000080 */
		{ 0xc00, 0x00000030 }, { 0xc04, 0x00000000 },
		{ 0xc0c, 0x00000003 },	/* ZxR: 0x00000000 */
		{ 0xc0c, 0x00000003 }, { 0xc0c, 0x00000003 },
		{ 0xc0c, 0x00000003 },
		{ 0xc08, 0x000000c1 },	/* ZxR: 0x00000001 */
		{ 0xc08, 0x000000f1 }, { 0xc08, 0x00000001 },
		{ 0xc08, 0x000000c7 }, { 0xc08, 0x000000c1 },
		{ 0xc04, 0x00000080 },
	};
	unsigned int i;

	if (!z_stage(1)) {
		dev_info(chip->dev, "Z: BAR2 init skipped at stage %d\n",
			 z_hw_stage);
		return;
	}
	for (i = 0; i < ARRAY_SIZE(init); i++)
		creative_ext_writel(chip, init[i].offset, init[i].value);
}

/* Z pre-DSP: BAR2 0x01c twice, 0x18b0a4, pin 0x11 = 0x44 (CA617:9169). */
int __maybe_unused z_pre_dsp(struct creative_chip *chip)
{
	int err;

	if (!z_stage(1)) {
		dev_info(chip->dev, "Z: pre-DSP skipped at stage %d\n",
			 z_hw_stage);
		return 0;
	}
	creative_ext_writel(chip, 0x01c, 0x00820680);
	creative_ext_writel(chip, 0x01c, 0x00820680);
	err = creative_dsp_chipio_write(chip, 0x18b0a4, 0x000000c2);
	if (err)
		return err;
	return zxr_write(chip, 0x11, AC_VERB_SET_PIN_WIDGET_CONTROL, 0x44);
}

/* Pin config writer: consumes z_card(chip)->pincfg (z_cards.c). */
int __maybe_unused z_set_pin_configs(struct creative_chip *chip)
{
	const struct z_card_desc *d = z_card(chip);
	unsigned int i, byte;
	u32 cfg, got;
	int err;

	if (!d || !d->pincfg)
		return 0;
	if (!z_stage(1)) {
		dev_info(chip->dev, "Z: pin configs skipped at stage %d\n",
			 z_hw_stage);
		return 0;
	}
	for (i = 0; i < d->pincfg_count; i++) {
		cfg = d->pincfg[i].cfg;
		for (byte = 0; byte < 4; byte++, cfg >>= 8) {
			err = zxr_write(chip, d->pincfg[i].nid,
					AC_VERB_SET_CONFIG_DEFAULT_BYTES_0 + byte,
					cfg & 0xff);
			if (err)
				return err;
		}
	}
	for (i = 0; i < d->pincfg_count; i++) {
		err = zxr_read(chip, ZXR_MAIN_CAD, d->pincfg[i].nid,
			       AC_VERB_GET_CONFIG_DEFAULT, 0, &got);
		if (err)
			dev_warn(chip->dev, "Z: pin 0x%02x read failed (%d)\n",
				 d->pincfg[i].nid, err);
		else if (got != d->pincfg[i].cfg)
			dev_warn(chip->dev,
				 "Z: pin 0x%02x config %#010x, expected %#010x\n",
				 d->pincfg[i].nid, got, d->pincfg[i].cfg);
	}
	return 0;
}

/* PMR1: Z has SNSP=0 and no PDSNS, so bits 3 and 4 end up clear. */
int __maybe_unused z_pmr1(struct creative_chip *chip)
{
	const struct z_card_desc *d = z_card(chip);
	u32 reg, new;
	int err;

	err = creative_dsp_chipio_read(chip, 0x18b030, &reg);
	if (err)
		return err;
	if (reg == U32_MAX)
		return -EIO;
	new = reg & ~(BIT(3) | BIT(4));
	if (d && d->pmr1_snsp)
		new |= BIT(3);
	if (d && d->pmr1_pdsns)
		new |= BIT(4);
	if (!z_stage(1)) {
		dev_info(chip->dev,
			 "Z: PMR1 0x18b030 %#x would become %#x (stage %d)\n",
			 reg, new, z_hw_stage);
		return 0;
	}
	err = creative_dsp_chipio_write(chip, 0x18b030, new);
	if (!err)
		dev_info(chip->dev, "Z: PMR1 0x18b030 %#x -> %#x\n", reg, new);
	return err;
}

/* Standard NID-1 GPIO read-modify-write (path-0 pins 0/1/5). */
static int z_gpio_std_set(struct creative_chip *chip, u8 pin, bool value)
{
	u32 dir, mask, data;
	int err;

	err = zxr_read(chip, ZXR_MAIN_CAD, 1,
		       AC_VERB_GET_GPIO_DIRECTION, 0, &dir);
	err = err ?: zxr_read(chip, ZXR_MAIN_CAD, 1,
			      AC_VERB_GET_GPIO_MASK, 0, &mask);
	err = err ?: zxr_read(chip, ZXR_MAIN_CAD, 1,
			      AC_VERB_GET_GPIO_DATA, 0, &data);
	if (err)
		return err;

	dir |= BIT(pin);
	mask |= BIT(pin);
	if (value)
		data |= BIT(pin);
	else
		data &= ~BIT(pin);

	err = zxr_write(chip, 1, AC_VERB_SET_GPIO_DIRECTION, dir);
	err = err ?: zxr_write(chip, 1, AC_VERB_SET_GPIO_MASK, mask);
	return err ?: zxr_write(chip, 1, AC_VERB_SET_GPIO_DATA, data);
}

int z_gpio_write(struct creative_chip *chip, enum z_gpio_fn id, bool value)
{
	const struct z_card_desc *d = z_card(chip);
	const struct z_gpio *line;
	bool phys;

	if (!d || !d->gpio || id >= Z_GPIO_NR)
		return -EINVAL;
	line = &d->gpio[id];
	if (!line->valid || line->input)
		return -EINVAL;
	phys = line->invert ? !value : value;
	if (line->path)
		return zxr_gpio_command(chip,
				line->pin | (phys ? BIT(8) : 0));
	return z_gpio_std_set(chip, line->pin, phys);
}

/*
 * Z GPIO bring-up (CA617:3779-3790): pins 0..2 output, data 0x04 then
 * 0x06. This is the standard-HDA path, not the ZxR BAR2 map.
 */
int __maybe_unused z_gpio_init(struct creative_chip *chip)
{
	int err;

	if (!z_stage(1)) {
		dev_info(chip->dev, "Z: GPIO init skipped at stage %d\n",
			 z_hw_stage);
		return 0;
	}
	err = zxr_write(chip, 1, AC_VERB_SET_GPIO_DIRECTION, 0x07);
	err = err ?: zxr_write(chip, 1, AC_VERB_SET_GPIO_MASK, 0x07);
	err = err ?: zxr_write(chip, 1, AC_VERB_SET_GPIO_DATA, 0x04);
	return err ?: zxr_write(chip, 1, AC_VERB_SET_GPIO_DATA, 0x06);
}

/* Z mic registers: both 0x0c; the ZxR uses 0xcc at 0x18b09c. */
int __maybe_unused z_set_mic_regs(struct creative_chip *chip)
{
	int err;

	if (!z_stage(1)) {
		dev_info(chip->dev, "Z: mic regs skipped at stage %d\n",
			 z_hw_stage);
		return 0;
	}
	err = creative_dsp_chipio_write(chip, 0x18b098, 0x0000000c);
	return err ?: creative_dsp_chipio_write(chip, 0x18b09c, 0x0000000c);
}

/*
 * Z output switch (CA617:1411-1431):
 *   speakers:   GPIO 7=0, 4=1, 1=1; DAC2PORT 0x0d=0x18
 *   headphones: GPIO 7=1, 4=1, 1=0; DAC2PORT 0x0d=0x12
 * GPIO first, DAC2PORT last. Pin 1 is skipped unless z_pin1_verified.
 */
int z_select_output(struct creative_chip *chip, bool speakers)
{
	const struct z_card_desc *d = z_card(chip);
	const struct z_gpio *ksr;
	const u8 *vals;
	unsigned int i;
	int err;

	if (!d)
		return -ENODEV;
	if (!z_stage(2)) {
		dev_info(chip->dev,
			 "Z: output switch %s skipped at stage %d\n",
			 speakers ? "speakers" : "headphones", z_hw_stage);
		return 0;
	}
	vals = speakers ? d->out_spk : d->out_hp;
	ksr = d->gpio ? &d->gpio[Z_GPIO_192KSR] : NULL;
	for (i = 0; i < ARRAY_SIZE(d->out_pins); i++) {
		u8 pin = d->out_pins[i];

		if (ksr && ksr->valid && pin == ksr->pin && !z_pin1_verified) {
			dev_info_ratelimited(chip->dev,
				"Z: output pin %u is 192KSR; skipped (set z_pin1_verified=1 after capture)\n",
				pin);
			continue;
		}
		err = zxr_gpio_command(chip, pin | (vals[i] ? BIT(8) : 0));
		if (err)
			return err;
	}
	return zxr_param(chip, 0x0d,
			 speakers ? d->dac2port_spk : d->dac2port_hp);
}

/* Z processed route: 0x14 + 12-word 0x0c for the alt DAC map. */
int z_route_init(struct creative_chip *chip)
{
	const struct z_card_desc *d = z_card(chip);
	unsigned int i;
	int err;

	if (!d || !d->use_alt_dacmap)
		return zxr_processed_route(chip);

	if (!z_stage(2)) {
		for (i = 0; i < ARRAY_SIZE(z_route_0c); i++)
			dev_info(chip->dev,
				 "Z: route 0x0c[%2u] = %#08x (dst %#02x src %#02x)\n",
				 i, z_route_0c[i].value,
				 (z_route_0c[i].value >> 8) & 0xff,
				 z_route_0c[i].value & 0xff);
		dev_info(chip->dev, "Z: route skipped at stage %d\n",
			 z_hw_stage);
		return 0;
	}
	err = zxr_playback_route(chip, 0x91, ZXR_SR_96);
	if (err)
		return err;
	err = zxr_remap(chip, 0x14, z_route_14, ARRAY_SIZE(z_route_14));
	if (err)
		return err;
	return zxr_remap(chip, 0x0c, z_route_0c, ARRAY_SIZE(z_route_0c));
}

u32 z_spk_delay_val(struct creative_chip *chip,
		    const struct zxr_speaker_state *spk, unsigned int i)
{
	const struct z_card_desc *d = z_card(chip);
	u16 base_us = d && i < ARRAY_SIZE(d->calib_delay_us) ?
		      d->calib_delay_us[i] : 0;
	s32 base = ZXR_SOUND_CM_S * base_us / 100;

	return fx_f32(spk->distance[i] * 10000 + base,
		      ZXR_SOUND_CM_S * 10000U);
}

static void __maybe_unused z_check_tables(void)
{
	BUILD_BUG_ON(ARRAY_SIZE(z_route_0c) != 12);
	BUILD_BUG_ON(ARRAY_SIZE(z_route_14) != 4);
}
