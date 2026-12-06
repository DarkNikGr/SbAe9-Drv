# 03c — C-ready Z / Zx / Z SE route and profile for `cards/z/z/z.c`

Read-only design document. No driver source was edited; no QEMU/VM.
Target tree: `/home/darknik/work/zxr-final` (`sb-refactor`).
Basis: [03b-z-verbs.md](03b-z-verbs.md), [04b-z-pinmaps.md](04b-z-pinmaps.md),
[05f-z-config-plan.md](05f-z-config-plan.md), and the current
`cards/z/z.h`, `cards/z/z_cards.c`, `cards/z/z_family.c`,
`cards/z/zxr/zxr_core.c`, `cards/z/zxr/zxr_seq.c`.

Legend: **[E]** observed/quoted, **[D]** derived, **[?]** unverified and
must be treated as a stub until a Z capture/A/B exists. Every value in §9 is
marked.

---

## 0. Where the code goes, and what already exists

`cards/z/z_family.c` includes, in this order:

```c
#include "z_cards.c"          /* descriptors, z_pincfgs[], z_card()/z_is_card() */
#include "zxr/zxr_core.c"     /* includes zxr_seq.c, zxr_infx.c, zxr_outfx.c */
#include "z/z.c"              /* this document's code */
```

Therefore `z/z.c` can call the current static helpers `zxr_read`,
`zxr_write`, `zxr_param`, `zxr_remap`, `zxr_playback_route`,
`zxr_gpio_command`, and the types `struct zxr_route_entry`,
`struct zxr_speaker_state`. It must define only `z_*` symbols to avoid
collisions.

Current `z/z.c` is a 12-line stub (`#include "creative.h"` only).
`z_cards.c` already contains the Z pin table, output pins, DAC2PORT values,
PMR1 bits and the 198 µs field; `z/z.c` consumes them through
`z_card(chip)`.

**Naming note:** the ZxR helpers carry the `zxr_` prefix. The planned rename
(`05b-zxr-split-map.md`) is `zxr_read→z_read`, `zxr_write→z_write`,
`zxr_param→z_param`, `zxr_remap→z_remap`, `zxr_playback_route→z_route_playback`,
`zxr_gpio_command→z_gpio_vendor`. The code below uses the **current** names so
it compiles today; apply the rename mechanically when the split lands.

---

## 1. Data tables

### 1.1 Z processed route

Stream `0x14` (playback reference) is unchanged from ZxR. Stream `0x0c`
(DSP output) is the **Z 12-word table**, with destinations
`E0,E1,E4,E5,E2,E3,E8,E9,EC,ED,EA,EB`:

```c
/* stream 0x14: same 4 words as ZxR; dst/src in the comment. */
static const struct zxr_route_entry z_route_14[] = {
	{ 0, 0x0001f8c0 },	/* dst f8 src c0 */
	{ 1, 0x0001f9c1 },	/* dst f9 src c1 */
	{ 2, 0x0001fac6 },	/* dst fa src c6 */
	{ 3, 0x0001fbc7 },	/* dst fb src c7 */
};

/*
 * stream 0x0c: Z / Zx / Z SE only (CA617 stream_remap_data[1]).
 * Destinations: E0 E1 E4 E5 E2 E3 E8 E9 EC ED EA EB.
 * Source bytes C0..CB. Do not use the ZxR 8-word table here.
 */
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
```

These are the static `CA617:803-823` values and the exact output of the
Windows `AltDACMapping` algorithm (`0xff010200` → map `{0,2,1}`; see
03b §7). **[E]** values, **[?]** on Z hardware until the route words are
read back.

### 1.2 The 37-entry `Zx` init table, split for the optical block

The full table is 03b §2. Split into pre/optical/post so the optical verbs
can also be sent by a named function without duplication:

```c
/* HDB14 RVA 0x6370 / file 0x4170; HDB74/75 file 0x4370.
 * Entries 0..17. */
static const u32 z_init_pre[] = {
	0x11570d09, 0x11570c23, 0x11570a01,
	0x1027a1e4, 0x1027a205, 0x1027a30a,
	0x1037a1e4, 0x1037a205, 0x1037a30a,
	0x1057a1e0, 0x1057a201, 0x1057a30a,
	0x1077a1e4, 0x1077a201, 0x1077a30a,
	0x1097a1f0, 0x1097a201, 0x1097a30a,
};

/* Entries 18..19: main-codec S/PDIF out/in. */
static const u32 z_optical_verbs[] = {
	0x10c78c02,		/* NID 0x0c, verb 0x78c, payload 2 */
	0x10e78b04,		/* NID 0x0e, verb 0x78b, payload 4 */
};

/* Entries 20..36. */
static const u32 z_init_post[] = {
	0x11570d40, 0x11570c02,
	0x11570d41, 0x11570c02,
	0x11570d45, 0x11570c02,
	0x11550390, 0x11552393,
	0x10621831, 0x10673e80,
	0x11570d43, 0x11570c06,
	0x10679300, 0x11552390,
	0x10670d01, 0x11552290,
	0x11570a00,
};
```

`ARRAY_SIZE(z_init_pre) + ARRAY_SIZE(z_optical_verbs) +
ARRAY_SIZE(z_init_post) == 37`. The values are **[E]** from `ctHDb.sys`;
their runtime effect on a Z is **[?]**.

### 1.3 Pin table (already in `z_cards.c`; keep one copy)

`z_cards.c:12-22` already has `z_pincfgs[]`:

```c
static const struct z_pincfg z_pincfgs[] = {
	{ 0x0b, 0x01017010 },	/* 3.5 mm rear Line Out front L/R */
	{ 0x0c, 0x014510f0 },	/* S/PDIF Out 1 */
	{ 0x0d, 0x014510f0 },	/* Digital Out */
	{ 0x0e, 0x01c520f0 },	/* S/PDIF In */
	{ 0x0f, 0x0221701f },	/* 3.5 mm back-panel HP */
	{ 0x10, 0x01017012 },	/* 3.5 mm C/LFE or FP HP */
	{ 0x11, 0x01017011 },	/* 3.5 mm Rear L/R / LineMicIn2 */
	{ 0x12, 0x01a170f0 },	/* 3.5 mm Mic / LineIn1 */
	{ 0x13, 0x908700f0 },	/* What U Hear */
};
```

Do **not** duplicate this array in `z/z.c`; the writer in §2.4 consumes
`z_card(chip)->pincfg`.

`0027` currently has `.pincfg = NULL`. The INF has no
`PinConfig\11020027` block, so if the global fallback is wanted, add to
`z_cards.c` and point the `0027` row at it:

```c
/* Global [PinConfig.AddReg], INF14:686-703 / INF75:667-684.
 * [D]: ctHda may leave codec defaults; confirm with GET_CONFIG_DEFAULT. */
static const struct z_pincfg z_pincfg_z27[] = {
	{ 0x0b, 0x01014110 }, { 0x0c, 0x014510f0 },
	{ 0x0d, 0x014510f0 }, { 0x0e, 0x01c520f0 },
	{ 0x0f, 0x0221401f }, { 0x10, 0x01016011 },
	{ 0x11, 0x01013014 }, { 0x12, 0x01a190f0 },
	{ 0x13, 0x908700f0 },
};
```

### 1.4 GPIO, DAC2PORT, delay, mic, optical values

| Item | Z value | Source | Status |
|---|---|---|---|
| Output pins | 7 / 4 / 1 | `z_cards.c:52`, `CA617:1418` | **[E]** in-tree, **[?]** Z hw |
| Speakers levels | 7=0, 4=1, 1=1 | `CA617:1420` | **[D]** |
| Headphones levels | 7=1, 4=1, 1=0 | `CA617:1428` | **[D]** |
| DAC2PORT speakers | `0x0d=0x18` | `CA617:1416` | **[D]** |
| DAC2PORT headphones | `0x0d=0x12` | `CA617:1424` | **[D]** |
| PMR1 | clear bits 3 and 4 | INF75:874-877/879; HDA14 `0xa213` | **[D]** |
| Mic `0x18b098` | `0x0c` | CA617:5164 | **[D]** |
| Mic `0x18b09c` | `0x0c` (ZxR: `0xcc`) | CA617:5165 | **[D]** |
| Calib delay | `{198,198,0,0,0,0}` µs | INF75:911-923; CA617:7753 | **[E]** INF, **[?]** kernel |
| Optical codec | `0x0c←0x78c=2`, `0x0e←0x78b=4` | 03b §9 | **[E]** static, **[?]** hw |
| Clamp | −1 dB INF key | INF75:840-863 | **do not implement** (no consumer, 03b §10.2) |

---

## 2. C-ready `cards/z/z/z.c`

The code below is written for the current tree. All functions are
`__maybe_unused` until the integration in §4 wires them; remove the
annotation as each one is called.

```c
// SPDX-License-Identifier: GPL-2.0-or-later
// Sound Blaster Z / Zx / Z SE: card data and board hooks.
//
// The ZxR is the captured/reference board. Z/Zx/Z SE use the same CA0132
// but select the 37-entry ctHDb "Zx" init table, the alt DAC map, the Z
// pin/GPIO set and the main-codec optical pins. Values are from
// docs/dev/reverse/03b-z-verbs.md; every "UNVERIFIED" line needs a hardware
// capture before it can be trusted.

#include <linux/kernel.h>
#include <linux/moduleparam.h>
#include "creative.h"

/*
 * Bring-up stage gate. 0 = identify only (no codec writes); 1 = pins,
 * power and BAR2; 2 = init table, route and output; 3 = full audio.
 * Default 0: the code is inert until a hardware session moves it.
 */
static int z_hw_stage;
module_param(z_hw_stage, int, 0444);
MODULE_PARM_DESC(z_hw_stage,
		 "Z bring-up stage: 0 identify, 1 pins/power, 2 route/IO, 3 full");

static inline bool z_stage(int n)
{
	return z_hw_stage >= n;
}

/* ---- stream 0x14 / 0x0c route words (03b §7.2) ---------------------- */

static const struct zxr_route_entry z_route_14[] = {
	{ 0, 0x0001f8c0 }, { 1, 0x0001f9c1 },
	{ 2, 0x0001fac6 }, { 3, 0x0001fbc7 },
};

static const struct zxr_route_entry z_route_0c[] = {
	{ 0,  0x0001e0c0 }, { 1,  0x0001e1c1 },
	{ 2,  0x0001e4c2 }, { 3,  0x0001e5c3 },
	{ 4,  0x0001e2c4 }, { 5,  0x0001e3c5 },
	{ 6,  0x0001e8c6 }, { 7,  0x0001e9c7 },
	{ 8,  0x0001ecc8 }, { 9,  0x0001edc9 },
	{ 10, 0x0001eaca }, { 11, 0x0001ebcb },
};

/* ---- 37-entry ctHDb "Zx" table, split around the optical entries ---- */

static const u32 z_init_pre[] = {
	0x11570d09, 0x11570c23, 0x11570a01,
	0x1027a1e4, 0x1027a205, 0x1027a30a,
	0x1037a1e4, 0x1037a205, 0x1037a30a,
	0x1057a1e0, 0x1057a201, 0x1057a30a,
	0x1077a1e4, 0x1077a201, 0x1077a30a,
	0x1097a1f0, 0x1097a201, 0x1097a30a,
};

static const u32 z_optical_verbs[] = {
	0x10c78c02,	/* NID 0x0c, 0x78c = 2, main S/PDIF out */
	0x10e78b04,	/* NID 0x0e, 0x78b = 4, main S/PDIF in  */
};

static const u32 z_init_post[] = {
	0x11570d40, 0x11570c02,
	0x11570d41, 0x11570c02,
	0x11570d45, 0x11570c02,
	0x11550390, 0x11552393,
	0x10621831, 0x10673e80,
	0x11570d43, 0x11570c06,
	0x10679300, 0x11552390,
	0x10670d01, 0x11552290,
	0x11570a00,
};

/* ---- GPIO descriptor (INF75:760-794; CA617:3779-3790) -------------- */

enum z_gpio_id {
	Z_GPIO_ANTIPOP,
	Z_GPIO_EXT_DAC_RESET,
	Z_GPIO_192KSR,
	Z_GPIO_FP_DETECT,
	Z_GPIO_HPAMP_SHDN,
	Z_GPIO_FRONT_MUTE,
	Z_GPIO_COUNT,
};

struct z_gpio_line {
	u8	pin;
	bool	vendor;		/* true: BAR2 0x320; false: NID-1 verbs */
	bool	input;
	bool	invert;
};

static const struct z_gpio_line z_gpio_z[Z_GPIO_COUNT] = {
	[Z_GPIO_ANTIPOP]	= { 0, false, false, false },
	[Z_GPIO_EXT_DAC_RESET]	= { 5, false, false, false },
	[Z_GPIO_192KSR]		= { 1, false, false, false },
	[Z_GPIO_FP_DETECT]	= { 2, true,  true,  true  },
	[Z_GPIO_HPAMP_SHDN]	= { 4, true,  false, true  },
	[Z_GPIO_FRONT_MUTE]	= { 7, true,  false, false },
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
 * Entries 18..19 are the main-codec optical setup, kept as a named block.
 * z_send_init_table() calls this between pre and post; do not call it a
 * second time after the full table has run.
 */
static int __maybe_unused z_optical_codec(struct creative_chip *chip)
{
	if (!z_stage(2)) {
		dev_info(chip->dev, "Z: optical codec verbs skipped at stage %d\n",
			 z_hw_stage);
		return 0;
	}
	return z_send_verbs(chip, z_optical_verbs,
			    ARRAY_SIZE(z_optical_verbs));
}

static int __maybe_unused z_send_init_table(struct creative_chip *chip)
{
	int err;

	if (!z_stage(2)) {
		dev_info(chip->dev,
			 "Z: 37-entry ctHDb table skipped at stage %d\n",
			 z_hw_stage);
		return 0;
	}
	err = z_send_verbs(chip, z_init_pre, ARRAY_SIZE(z_init_pre));
	if (err)
		return err;
	err = z_optical_codec(chip);
	if (err)
		return err;
	return z_send_verbs(chip, z_init_post, ARRAY_SIZE(z_init_post));
}

/* Z BAR2 init: CA617 ca0113_mmio_init_data_sbz, 03b §3.1. */
static void __maybe_unused z_bar2_init(struct creative_chip *chip)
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
static int __maybe_unused z_pre_dsp(struct creative_chip *chip)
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
static int __maybe_unused z_set_pin_configs(struct creative_chip *chip)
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
	/* Diagnostic readback; mismatch is not fatal. */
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

/* PMR1: Z has SNSP=0 and no PDSNS, so both bits 3 and 4 are cleared. */
static int __maybe_unused z_pmr1(struct creative_chip *chip)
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
static int __maybe_unused z_gpio_std_set(struct creative_chip *chip,
					 u8 pin, bool value)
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

static int __maybe_unused z_gpio_write(struct creative_chip *chip,
				       enum z_gpio_id id, bool value)
{
	const struct z_gpio_line *line;
	bool phys;

	if (WARN_ON_ONCE(id >= Z_GPIO_COUNT))
		return -EINVAL;
	line = &z_gpio_z[id];
	if (WARN_ON_ONCE(line->input))
		return -EINVAL;
	phys = line->invert ? !value : value;
	if (line->vendor)
		return zxr_gpio_command(chip,
				line->pin | (phys ? BIT(8) : 0));
	return z_gpio_std_set(chip, line->pin, phys);
}

/*
 * Z GPIO bring-up (CA617:3779-3790): pins 0..2 output, data 0x04 then
 * 0x06. This is the standard-HDA path, not the ZxR BAR2 map.
 */
static int __maybe_unused z_gpio_init(struct creative_chip *chip)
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
static int __maybe_unused z_set_mic_regs(struct creative_chip *chip)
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
 * GPIO is written first, DAC2PORT last. All three GPIO writes use BAR2
 * 0x320 in the in-tree reference; pin 1 is 192KSR in the INF, so this is
 * one of the UNVERIFIED points (see §5).
 */
static int __maybe_unused z_select_output(struct creative_chip *chip,
					  bool speakers)
{
	const struct z_card_desc *d = z_card(chip);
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
	for (i = 0; i < ARRAY_SIZE(d->out_pins); i++) {
		err = zxr_gpio_command(chip,
				d->out_pins[i] | (vals[i] ? BIT(8) : 0));
		if (err)
			return err;
	}
	return zxr_param(chip, 0x0d,
			 speakers ? d->dac2port_spk : d->dac2port_hp);
}

/* Z processed route: stream 0x14 + 12-word stream 0x0c. */
static int __maybe_unused z_route_init(struct creative_chip *chip)
{
	unsigned int i;
	int err;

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

/*
 * Z speaker distance base: 198 us on the front pair, 0 on C/LFE/Rear.
 * The current outfx helper applies 220 us to i >= 2; this is the Z shape.
 */
static const u16 z_calib_delay_us[6] = { 198, 198, 0, 0, 0, 0 };

static u32 __maybe_unused z_spk_delay_val(
		const struct zxr_speaker_state *spk, unsigned int i)
{
	s32 base = ZXR_SOUND_CM_S * z_calib_delay_us[i] / 100;

	return fx_f32(spk->distance[i] * 10000 + base,
		      ZXR_SOUND_CM_S * 10000U);
}

static void __maybe_unused z_check_tables(void)
{
	BUILD_BUG_ON(ARRAY_SIZE(z_init_pre) +
		     ARRAY_SIZE(z_optical_verbs) +
		     ARRAY_SIZE(z_init_post) != 37);
	BUILD_BUG_ON(ARRAY_SIZE(z_route_0c) != 12);
	BUILD_BUG_ON(ARRAY_SIZE(z_route_14) != 4);
	BUILD_BUG_ON(ARRAY_SIZE(z_calib_delay_us) != 6);
}
```

`zxr_param(0x0d, 0x18/0x12)` takes the EX path because the value is `>= 8`
(03b §5.3); no explicit `0x717/0x718` code is needed.

---

## 3. `z.h` additions

Add the prototypes before `#endif` in `cards/z/z.h` (so `zxr_core.c`,
included before `z/z.c`, can call them):

```c
struct zxr_speaker_state;
struct creative_chip;

int z_send_init_table(struct creative_chip *chip);
void z_bar2_init(struct creative_chip *chip);
int z_pre_dsp(struct creative_chip *chip);
int z_set_pin_configs(struct creative_chip *chip);
int z_pmr1(struct creative_chip *chip);
int z_gpio_init(struct creative_chip *chip);
int z_set_mic_regs(struct creative_chip *chip);
int z_select_output(struct creative_chip *chip, bool speakers);
int z_route_init(struct creative_chip *chip);
u32 z_spk_delay_val(const struct zxr_speaker_state *spk, unsigned int i);
void z_check_tables(void);
```

The current `struct z_card_desc` has a scalar `calib_delay_us`. Change it to
a six-channel array, because Z and ZxR use opposite channel patterns:

```c
	u16		calib_delay_us[6];	/* FL,FR,C,LFE,RL,RR */
```

`z_cards.c` changes (C-ready):

```c
/* Z/Zx/Z SE */
.calib_delay_us = { 198, 198, 0, 0, 0, 0 },
.line_out_clamp = false,	/* INF key has no consumer; 03b §10.2 */
/* ZxR */
.calib_delay_us = { 0, 0, 220, 220, 220, 220 },
```

Do not leave `line_out_clamp = true` for Z: 03b §10.2 proves no Windows
binary reads `LineOutEx*_MaxVolume`; it is not a driver clamp.

For `0027`, point the row at `z_pincfg_z27` if the global fallback is
accepted; otherwise keep `NULL` and rely on codec defaults, but record the
**[D]** status.

---

## 4. Exact call order vs the ZxR captured path

Current ZxR path (`cards/z/zxr/zxr_core.c:1985` `zxr_bringup`):

```
zxr_hda_start
  -> zxr_identify                 (core:209, accepts 11020033 only)
  -> zxr_prepare_codec            (seq:754)
       wake, mute, flag, 0x18b0a4  (seq:779)
       reset x2, D0, mute
       zxr_pmr1                   (seq:793)
       zxr_set_pin_configs        (seq:794)
       wake mic                   (seq:799)
       zxr_bar2_init              (seq:813)
       params, flags, 0x797/798, PLL 0x49
       zxr_init_verbs             (seq:833)
       zxr_set_clocks             (seq:834)
  -> z_load_firmware             (core:2063)
  -> zxr_route_init               (seq:1861)
       mute, mic1, streams, src clock, zxr_processed_route (seq:1833)
       mic setup, monitor
  -> zxr_setup_output             (seq:1572)
       zxr_setup_headphones/select_rca
```

Z / Zx / Z SE must become:

| ZxR step | Z action | Integration point |
|---|---|---|
| `zxr_identify` requires `11020033` | accept `11020023/24/25/27/28`; no DBpro | `zxr_core.c:209-245` |
| `0x18b0a4=0xc2` alone | `z_pre_dsp`: BAR2 `0x01c=0x00820680` x2, `0x18b0a4`, pin `0x11=0x44` | replace the `0x18b0a4` write at `zxr_seq.c:779` |
| `zxr_pmr1` sets bit 4 | `z_pmr1` sets bits from descriptor (Z: clear 3+4) | replace `zxr_seq.c:793` |
| `zxr_set_pin_configs` (ZxR table) | `z_set_pin_configs` (descriptor table; 0027 global) | replace `zxr_seq.c:794` |
| `zxr_bar2_init` (ZxR values) | `z_bar2_init` (Z values) | replace `zxr_seq.c:813` |
| `zxr_init_verbs` (0x70d/0x70e/0x707) | `z_send_init_table` **then** `zxr_init_verbs` | before `zxr_seq.c:833` |
| `zxr_set_clocks` writes only 0x189000/0x0c | add 0x189004/0x189008 (family gap) | `zxr_seq.c:215-221` |
| DSP load | same | `zxr_core.c:2063` |
| `zxr_processed_route` 8-word | `z_route_init` 12-word | replace `zxr_seq.c:1885` |
| `zxr_gpio_command(0x004)` in route init | `z_gpio_write(Z_GPIO_192KSR, false)`; 0x004 is HPAMP on Z | `zxr_seq.c:1884` |
| `zxr_setup_output` (ZxR pins) | `z_select_output` (DAC2PORT + GPIO 7/4/1) | replace `zxr_seq.c:1572` |
| `zxr_setup_mic` writes 0xcc | `z_set_mic_regs` writes 0x0c | branch at `zxr_seq.c:1345` |
| 220 µs C/Sub/Rear | `z_spk_delay_val` 198 µs front | `zxr_outfx.c:368-373` |
| 600 Ω / DBpro / 248-CAD2 | not present | descriptor caps already omit them |

**The `0x004` write is a trap.** In `zxr_route_init` the current code does
`zxr_gpio_command(chip, 0x004)` for the ZxR 192KSR pin 4. On Z, pin 4 is
`HPAMP_SHDN` (vendor, inverted), so that write would toggle the headphone
amp. Replace it with the standard-HDA pin-1 helper for Z:

```c
/* zxr_route_init(): replace the ZxR 192KSR write */
if (z_is_card(chip, Z_CARD_Z) || z_is_card(chip, Z_CARD_ZX) ||
    z_is_card(chip, Z_CARD_ZSE)) {
	*clock_err = zxr_write_src_clock(chip, ZXR_SRC_CLOCK_96);
	*clock_err = *clock_err ?: z_gpio_write(chip, Z_GPIO_192KSR, false);
} else {
	*clock_err = zxr_write_src_clock(chip, ZXR_SRC_CLOCK_96);
	*clock_err = *clock_err ?: zxr_gpio_command(chip, 0x004);
}
```

The polarity (0 = 96 kHz, 1 = 192 kHz) is **[D]**; do not trust it until
pin 1 is scoped.

Minimal branch shapes:

```c
/* zxr_identify(): after reading the codec SSID */
if (ssid == ZXR_CODEC_SUBSYS) {
	/* existing ZxR path, plus DBpro */
} else if (z_card_by_codec(ssid)) {
	chip->codec_ok_mask = BIT(ZXR_MAIN_CAD);
	chip->zxr.codec_valid = true;
	dev_info(chip->dev, "Z: codec confirmed (SSID %#010x)\n", ssid);
} else {
	return -ENODEV;
}
```

```c
/* zxr_prepare_codec(): after wake/reset/D0 */
if (z_is_card(chip, Z_CARD_Z) || z_is_card(chip, Z_CARD_ZX) ||
    z_is_card(chip, Z_CARD_ZSE)) {
	err = z_send_init_table(chip);
	if (err)
		return err;
	err = z_pre_dsp(chip);
	if (err)
		return err;
	err = z_pmr1(chip);
	err = err ?: z_set_pin_configs(chip);
	err = err ?: z_bar2_init(chip); /* z_bar2_init returns void */
	if (err)
		return err;
} else {
	/* existing ZxR: 0x18b0a4, zxr_pmr1, zxr_set_pin_configs, zxr_bar2_init */
}
```

`z_bar2_init` is `void`; either make it `int` in the final code or call it
outside the `?:` chain. The reference code above keeps the ZxR shape; adapt
one line.

```c
/* zxr_bringup(): after zxr_hda_start(), before zxr_prepare_codec() */
if (z_is_card(chip, Z_CARD_Z) || z_is_card(chip, Z_CARD_ZX) ||
    z_is_card(chip, Z_CARD_ZSE)) {
	if (z_hw_stage == 0) {
		dev_info(chip->dev, "Z: identify-only stage, stopping\n");
		goto out;
	}
}
```

```c
/* zxr_route_init(): replace zxr_processed_route(chip) */
if (z_is_card(chip, Z_CARD_Z) || z_is_card(chip, Z_CARD_ZX) ||
    z_is_card(chip, Z_CARD_ZSE))
	err = z_route_init(chip);
else
	err = zxr_processed_route(chip);
```

```c
/* zxr_setup_output(): replace the ZxR output engine */
if (z_is_card(chip, Z_CARD_Z) || z_is_card(chip, Z_CARD_ZX) ||
    z_is_card(chip, Z_CARD_ZSE))
	return z_select_output(chip, speakers);
return zxr_setup_output(chip, speakers);
```

The stage-0 early return must happen **before** `zxr_prepare_codec`/firmware
so the first probe performs no codec writes.

---

## 5. What to stub until a hardware capture

`z_hw_stage` is the switch. Default 0; the module is build-only until a
hardware session moves it.

| Stage | Enables | Safe? |
|---:|---|---|
| 0 | Identify, descriptor select, read-only verbs, logs | yes; no writes |
| 1 | `z_pre_dsp`, `z_bar2_init`, pin configs, PMR1 write, GPIO init, mic regs | medium: codec/pins move |
| 2 | 37-entry table, optical verbs, route, output switch | high: unknown verbs/route |
| 3 | DSP playback, 5.1, capture, optical PCM, suspend/resume | high |

Individual stubs and why:

| Function | Stage 0/1 behaviour | Reason |
|---|---|---|
| `z_send_init_table` | log only, return 0 | 37 unknown verbs; a bad write can hang the DSP |
| `z_optical_codec` | log only | same table, NIDs 0x0c/0x0e |
| `z_route_init` | log the 12 words, no writes | route slots/heads are runtime; wrong write can silence |
| `z_select_output` | log pins/DAC2PORT, no writes | pin 1 192KSR conflict; GPIO polarity unproven |
| `z_gpio_init` | log only | ext DAC reset/anti-pop could affect boot |
| `z_pmr1` | read + log old/new, no write | PMR1 may affect power/analog |
| `z_bar2_init` | log only | BAR2 0x01c/0xc0c values are CA617, not Z-captured |
| `z_set_pin_configs` | log only | reading back is safe; writing global pins is [D] |
| `z_set_mic_regs` | log only | 0x18b09c polarity is [D] |
| `z_spk_delay_val` | not called until speakers | value is 198 µs [E] INF but kernel use [D] |
| `z_optical_pins` (not shown) | return 0 | which of 0x0c/0x0d is TOSLINK is [?] |

A separate `z_optical_pins()` helper is intentionally **not** included:
pin-widget enable for `0x0c/0x0d/0x0e` is unverified. If added later, gate it
at stage 2 and read back `GET_PIN_WIDGET_CONTROL`.

---

## 6. Build-only integration

1. Paste §2 into `cards/z/z/z.c`. Add §3 prototypes to `cards/z/z.h`.
2. Do **not** enable the card yet: `creative_core.c:354-362` still refuses
   Z/Zx/Z SE. The code compiles but never probes.
3. Build:

```sh
make -C /lib/modules/$(uname -r)/build M=$PWD modules
make -C /lib/modules/$(uname -r)/build M=$PWD W=1 modules
# optional: make C=1 ... (sparse) and scripts/checkpatch.pl
```

4. Build checks:
   - no `defined but not used` warnings (the `__maybe_unused` annotations
     cover the pre-integration state);
   - `BUILD_BUG_ON` sizes in `z_check_tables()` hold;
   - `modinfo snd-hda-codec-creative.ko | grep z_hw_stage` shows the
     parameter;
   - loading the module on a machine without a Z card produces no probe
     and no writes.
5. Do not add a fake PCI ID or force-bind in the build-only step. The first
   probe uses the dormant udev override from `config/z/z/00-z-override.rules`
   only after the core gate is deliberately opened.

Current gate to open for the first probe (C-ready sketch, **not** part of
`z/z.c`):

```c
/* creative_core.c: module parameter, default 0 */
static bool z_enable;
module_param(z_enable, bool, 0444);
MODULE_PARM_DESC(z_enable, "enable the Z/Zx/Z SE family layer (default off)");

/* in creative_board_lookup(), CREATIVE_BOARD_Z/ZX/ZSE case */
if (!z_enable) {
	dev_info(... "Z-family layer not enabled; leaving to in-tree ca0132");
	return NULL;
}
return &creative_layout;
```

The first probe also needs `zxr_identify()` to accept the Z SSIDs (§4); do
not open the gate before that branch exists.

---

## 7. First-probe test plan

Prerequisites: one Z/Zx/Z SE card, the module built from this tree, no
PipeWire holding the card, and the dormant udev override available. Stop
the desktop audio stack for the PCM stages.

### 7.1 Stage 0 — identify only (no writes)

```sh
sudo modprobe -r snd_hda_codec_creative
sudo modprobe snd_hda_codec_creative z_enable=1 z_hw_stage=0
# bind one card using the existing dormant override / driver_override
dmesg | grep -E 'Sound Blaster Z|Z-family|Z: codec|z_hw_stage'
cat /proc/asound/cards
```

Expected (values marked):

| Check | Expected | Status |
|---|---|---|
| Codec SSID | `0x11020023/24/25/27/28` for the fitted card | **[E]** INF |
| `codec_ok_mask` | only CAD 1; no CAD 2 | **[D]** |
| `z_hw_stage` in `modinfo` | 0 | **[E]** code |
| No codec writes | only read verbs; no `0x18b0a4`/reset/BAR2 | **design** |
| No DBpro PCM 3/5/6 | Z has one codec | **[E]** INF |

If the card is not detected, stop: the identity/descriptor path is wrong.
Do not raise the stage.

### 7.2 Stage 1 — pins, power, BAR2 (no DSP/route)

```sh
sudo modprobe -r snd_hda_codec_creative
sudo modprobe snd_hda_codec_creative z_enable=1 z_hw_stage=1
dmesg | grep -E 'Z: (BAR2|PMR1|pin|GPIO|mic|pre-DSP)'
```

Expected and checks:

| Check | Expected | Status |
|---|---|---|
| BAR2 `0x01c` readback | `0x00820680` | **[D]** CA617 |
| BAR2 `0xc0c` readback | `0x83` | **[D]** CA617 |
| BAR2 `0xc08` readback | `0xc1,f1,01,c7,c1` sequence | **[D]** CA617 |
| PMR1 `0x18b030` | bits 3/4 clear | **[D]** |
| Pin 0x0b/0x0f/0x10/0x11/0x12 readback | values in §1.3 | **[E]** INF; fallback **[D]** |
| GPIO 0/1/2 | direction/mask `0x07`, data `04` then `06` | **[D]** CA617 |
| Mic `0x18b098/9c` | `0x0c/0x0c` | **[D]** CA617 |
| Codec still answers | next `GET_PARAMETER` succeeds | **gate** |

A hang or all-ones response after a write means that block is wrong; power
cycle and return to stage 0.

### 7.3 Stage 2 — init table, route, output (no full audio yet)

```sh
sudo modprobe -r snd_hda_codec_creative
sudo modprobe snd_hda_codec_creative z_enable=1 z_hw_stage=2
dmesg | grep -E 'Z: (route|output|optical|init|table)'
```

Expected:

| Check | Expected | Status |
|---|---|---|
| 37-entry table | returns 0, codec alive | **[?]** |
| Route `0x0c` 12 words | `1e0c0…1ebcb`, destinations E0/E1/E4/E5/E2/E3/E8/E9/EC/ED/EA/EB | **[D]** |
| Route `0x14` 4 words | `1f8c0/1f9c1/1fac6/1fbc7` | **[E]** shared |
| `0x19042c` | `1` after remap | **[E]** ABI |
| Speaker output | GPIO `0x007/0x104/0x101`, DAC2PORT `0x18` | **[D]** |
| Headphone output | GPIO `0x107/0x104/0x001`, DAC2PORT `0x12` | **[D]** |
| Optical verbs | `0x10c78c02`, `0x10e78b04` | **[E]** static |

Do not play audio at stage 2 until the route words read back as expected.
If the DSP hangs, the 37-entry table is the first suspect.

### 7.4 Stage 3 — full audio

```sh
sudo modprobe -r snd_hda_codec_creative
sudo modprobe snd_hda_codec_creative z_enable=1 z_hw_stage=3
./tests/z-family-smoke.sh
./tests/z-family-controls.sh
```

Checks, all marked:

| Test | Expected | Status |
|---|---|---|
| Stereo playback 48 kHz | audible, no xrun | **[?]** |
| 5.1 playback | FL/FR/C/LFE/RL/RR on the Z jacks | **[?]** |
| Mic capture | PCM 0, +30 dB boost, no DC | **[?]** |
| What U Hear | PCM 2, 48 kHz stereo | **[D]** PCM map |
| Main-codec optical out | 0x0c or 0x0d, loopback | **[?]** |
| Main-codec optical in | 0x0e, loopback | **[?]** |
| 198 µs front delay | `0x96/31..36` with FL/FR base | **[D]** |
| No `ACM 600 Ohm Gain` | control absent | **[E]** caps |
| No DBpro PCM 3/5/6 | absent | **[E]** caps |
| Direct | no `Z_CAP_DIRECT` until proven | **[D]** |
| Suspend/resume | route and output restored | **[?]** |

Use `tests/z-family-smoke.sh` for the basic PCM/mixer check and
`tests/z-family-controls.sh` for the read-only golden control set. Do not add
Z golden controls before stage 3 passes.

### 7.5 Rollback

```sh
sudo modprobe -r snd_hda_codec_creative
sudo modprobe snd_hda_codec_creative z_enable=0 z_hw_stage=0
# remove/disable config/z/z/00-z-override.rules if it was copied to /etc
```

A failed stage must not leave the card bound to this driver: the in-tree
`snd_hda_intel`/`ca0132` path is the fallback.

---

## 8. Unverified values (do not present as measured)

| Value | Source | Status |
|---|---|---|
| 37-entry `Zx` table | `ctHDb.sys` static | **[E]** bytes, **[?]** Z effect |
| BAR2 `0x01c=0x00820680`, `0xc0c=0x83`, `0xc08=0xc1` | CA617 + INF | **[D]**; not in CORB capture |
| PMR1 clear bits 3+4 | INF + HDA14 `0x9e88` | **[D]**; Z write not captured |
| Pin values `0x01017010/…/0x01a170f0` | INF14/75 | **[E]** declared; **0027/global fallback [D]** |
| GPIO pins 0/1/5 standard path | INF path flag + CA617 | **[D]** |
| GPIO pins 2/4/7 vendor path | INF path flag | **[D]** |
| Front mute 7=1 means mute | CA617 SBZ output table | **[E]** in-tree, **[?]** hw |
| HPAMP 4=1 means enabled | CA617 output table | **[D]** |
| 192KSR pin 1 polarity | INF name + CA617 | **[D]** |
| FP detect pin 2 polarity/jack | INF only | **[?]** |
| Ext DAC reset pin 5 timing | INF + CA617 | **[D]** |
| Anti-pop pin 0 | INF only | **[?]** |
| DAC2PORT `0x18/0x12` | CA617 | **[D]** |
| `0x18b09c=0x0c` | CA617 | **[D]** |
| 198 µs FL/FR | INF + CA617 | **[E]** INF, **[?]** kernel |
| `0x78c=2`, `0x78b=4` | `ctHDb` static | **[E]** bytes, **[?]** hw |
| Optical physical pin 0x0c vs 0x0d | INF configures both | **[?]** |
| −1 dB clamp | INF only, no consumer | **not a driver value** |
| 12-word route | CA617 + ctHda algorithm | **[D]**; no Z capture |
| 4-word stream 0x14 | shared with ZxR | **[E]** |
| `0x80/0x04` layout values | shared 0x80 ABI | **[E]** |

---

## 9. Deltas vs the ZxR captured path (one screen)

| ZxR captured/current | Z / Zx / Z SE |
|---|---|
| 20-entry `ZxR` table, not sent by Linux | 37-entry `Zx` table; send it |
| `zxr_bar2_init`: `0x01c=0x00880480`, `0xc0c=0x80`, `0xc0c=0`, `0xc08=1` | `0x01c=0x00820680`, `0xc0c=0x83`, `0xc0c=3…`, `0xc08=0xc1…` |
| `zxr_pmr1` sets bit 4 | clear bits 3+4 |
| ZxR pin table (`0x0b=0x01047110`, `0x0c/0x0e` disabled) | Z table (`0x0b=0x01017010`, `0x0c/0x0d/0x0e` enabled) |
| GPIO 2/3/5 relays, 600 Ω pin 1, HP mute 5 | GPIO 7/4/1; no 600 Ω, no surround relay |
| DAC2PORT 0x24/0x21 | 0x18/0x12 |
| `dsp[]` 8 words `40/41/50/51/42/43/52/53` | 12 words `E0/E1/E4/E5/E2/E3/E8/E9/EC/ED/EA/EB` |
| `0x18b098/9c = 0x0c/0xcc` | `0x0c/0x0c` |
| 220 µs C/Sub/Rear | 198 µs FL/FR |
| DBpro PCM 3/5/6 + 248 CAD2 table | none |
| No main-codec optical PCM | `0x0c/0x0d/0x0e` + `0x78c/0x78b` |
| Direct + 600 Ω + surround relay caps | absent until proven |

---

## 10. Reproducible references

```sh
# current stub / include order
sed -n '1,30p' cards/z/z/z.c
sed -n '1,10p' cards/z/z_family.c
grep -n 'z_pincfgs\|z_cards\[\]\|calib_delay_us\|line_out_clamp' cards/z/z_cards.c
grep -n 'zxr_prepare_codec\|zxr_pmr1\|zxr_set_pin_configs\|zxr_bar2_init' \
     cards/z/zxr/zxr_seq.c
grep -n 'zxr_processed_route\|zxr_route_init\|zxr_setup_output' \
     cards/z/zxr/zxr_seq.c

# values: 03b
sed -n '108,212p' docs/dev/reverse/03b-z-verbs.md   # 37-entry table
sed -n '213,287p' docs/dev/reverse/03b-z-verbs.md   # BAR2 + pre-DSP + GPIO
sed -n '467,524p' docs/dev/reverse/03b-z-verbs.md  # route
sed -n '588,618p' docs/dev/reverse/03b-z-verbs.md  # delay/clamp
```
