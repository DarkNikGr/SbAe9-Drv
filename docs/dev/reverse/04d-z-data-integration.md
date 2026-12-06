# 04d — Z/Zx/Z SE data integration (`cards/z/z/z.c` / `z.h`)

Status: integration plan, no source edits, no QEMU. This is the buildable form
of [04c-z-data-tables.md](04c-z-data-tables.md): exact structs, arrays,
`z_card_desc` wiring, patch order and first-probe checks.

References are the current working tree at 2026-12-06 ~20:50; `z.h` and
`z_cards.c` are being edited by the family workstream, so field names are
stable and line numbers are a snapshot.

## 1. Target shape

```text
cards/z/z/z.c       Z/Zx/Z SE data: pincfg zbase/z27, gpio, delays, optical
cards/z/z.h         struct z_gpio/z_optical, Z_CORE_Z_CAPS/Z_PROFILE_Z_CAPS,
                    new z_card_desc fields
cards/z/z_cards.c   z_cards[] rows point at the z/z.c arrays; ZxR stays here
cards/z/z_family.c  include z/z.c before z_cards.c
cards/z/zxr/        ZxR-only pincfg/DBpro/600R/I2S/PLL (unchanged)
```

`z/z.c` owns only **Z/Zx/Z SE** data. ZxR pincfg, DBpro, 600 Ω, I2S DAC,
surround relay, 220 µs and PLL stay card-only in `z_cards.c`/`zxr/`.

## 2. `z.h` changes

### 2.1 New types (after `struct z_pincfg`, `ZH:196–199`)

```c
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

/* Optional only; no HDA verb, keep out of the first patch. */
struct z_pincfg_ex {
	u8	nid;
	u32	cfg_ex;
};
```

`path` replaces the `vendor` name used in 04c; it is the INF path flag. The
`on_value` convention is “logical value for the on/enabled state”, so
`Front_MutePin` has `0` (unmuted) and ZxR mute pins have `1` (unmuted).

### 2.2 Caps macros (move out of `z_cards.c:37–40`)

```c
#define Z_CORE_Z_CAPS	(Z_CAP_INPUTS | Z_CAP_SURROUND | Z_CAP_SBX | \
			 Z_CAP_EQ | Z_CAP_CV | Z_CAP_SPK_SETUP)

/* All Z/Zx/Z SE common bits. 0025 adds Z_CAP_FRONT_PANEL in its row. */
#define Z_PROFILE_Z_CAPS (Z_CORE_Z_CAPS | Z_CAP_MAIN_OPTICAL | \
			  Z_CAP_ALT_DACMAP | Z_CAP_HPAMP_SHDN | \
			  Z_CAP_FP_DETECT | Z_CAP_192KSR)

#define Z_ALT_DAC_MAPPING 0xff010200u
```

`Z_ZXR_Z_CAPS` stays in `z_cards.c` (ZxR-only data). The current
`Z_SUBFAMILY_Z_CAPS` is removed/replaced by `Z_PROFILE_Z_CAPS`.

### 2.3 `struct z_card_desc` fields (`ZH:205–229`)

Add after `pincfg_count`:

```c
	const struct z_gpio *gpio;
	const struct z_optical *optical;	/* pointer: static z_cards[] cannot
						 * copy a struct value */
```

Add after `dac2port_hp`:

```c
	u32	alt_dac_mapping;
	bool	use_alt_dacmap;
```

`optical` is a **pointer**, not the value struct drafted in 04c: a static
`z_cards[]` initializer cannot copy another struct object, but it can store
the address of a `static const` one. Runtime code uses `d->optical->cad`.

Replace the scalar delay:

```c
-	unsigned int	calib_delay_us;
+	u16		calib_delay_us[6];	/* FL,FR,C,LFE,RL,RR */
```

Do **not** add `pincfg_ex`, `dac2port_direct`, `pcm_count` until a consumer
or capture exists. `direct_capable`/`pmr1_*`/`line_out_clamp` stay as-is.

## 3. `cards/z/z/z.c`

This file must include `z.h` and be included before `z_cards.c`.

```c
/* SPDX-License-Identifier: GPL-2.0-or-later */
/* cards/z/z/z.c — Z / Zx / Z SE profile data (0075 INF).
 * ALL = Z/Zx/Z SE; Z27 = 0027 only; ? = capture needed (04c §7). */
#include "creative.h"
#include "z.h"

/* 0023/0024/0025/0028: 689-698 / 700-709 / 711-720 / 722-731;
 * 0x0c/0x0d/0x0e/0x13 are the global block 667-684. */
static const struct z_pincfg z_pincfg_zbase[] = {
	{ 0x0b, 0x01017010 },	/* 3.5 mm rear Line Out front L/R */
	{ 0x0c, 0x014510f0 },	/* S/PDIF Out 1, optical */
	{ 0x0d, 0x014510f0 },	/* Digital Out, optical */
	{ 0x0e, 0x01c520f0 },	/* S/PDIF In, optical */
	{ 0x0f, 0x0221701f },	/* 3.5 mm HP Out */
	{ 0x10, 0x01017012 },	/* 3.5 mm Center/LFE or FP HP */
	{ 0x11, 0x01017011 },	/* 3.5 mm Rear L/R / LineMicIn2 */
	{ 0x12, 0x01a170f0 },	/* 3.5 mm Mic In / LineIn1 */
	{ 0x13, 0x908700f0 },	/* What U Hear */
};

/* 0027 only: no PinConfig\11020027; global block 667-684 applies. */
static const struct z_pincfg z_pincfg_z27[] = {
	{ 0x0b, 0x01014110 }, { 0x0c, 0x014510f0 }, { 0x0d, 0x014510f0 },
	{ 0x0e, 0x01c520f0 }, { 0x0f, 0x0221401f }, { 0x10, 0x01016011 },
	{ 0x11, 0x01013014 }, { 0x12, 0x01a190f0 }, { 0x13, 0x908700f0 },
};

/* ALL: 760-765 / 767-772 / 774-779 / 781-786 / 789-794 (identical). */
static const struct z_gpio z_gpio_z[Z_GPIO_NR] = {
	[Z_GPIO_ANTIPOP]       = { 0, true, 0, false, false, 0xff },
	[Z_GPIO_EXT_DAC_RESET] = { 5, true, 0, false, false, 1 },
	[Z_GPIO_192KSR]        = { 1, true, 0, false, false, 1 },
	[Z_GPIO_FP_DETECT]     = { 2, true, 1, true,  true,  0xff },
	[Z_GPIO_HPAMP_SHDN]    = { 4, true, 1, false, true,  1 },
	[Z_GPIO_FRONT_MUTE]    = { 7, true, 1, false, false, 0 },
};

/* ALL: FL,FR,C,LFE,RL,RR; 0023:911, 0024:914, 0025:917,
 * 0027:920, 0028:923; 0xc6 = 198 us. */
static const u16 z_calib_delay_z[6] = { 198, 198, 0, 0, 0, 0 };

/* ALL: codec 1, 0x0c/0x0d out (physical unknown), 0x0e in. */
static const struct z_optical z_optical_z = {
	.cad = 1, .out_nid = 0x0c, .out_nid_alt = 0x0d, .in_nid = 0x0e,
};
```

No `ConfigEx` array in the first pass. `0x18` is not in the INF Z block;
do not add it until a codec-default read proves it is required.

## 4. `cards/z/z_cards.c` changes

### 4.1 Remove/replace

- Remove `z_pincfgs[]` (`ZC:12–22`); its content moves to `z/z.c` as
  `z_pincfg_zbase[]`.
- Remove `Z_CORE_Z_CAPS`/`Z_SUBFAMILY_Z_CAPS` (`ZC:37–40`); they move to
  `z.h` as `Z_CORE_Z_CAPS`/`Z_PROFILE_Z_CAPS`.
- Keep `zxr_pincfgs[]` (`ZC:25–35`) and `Z_ZXR_Z_CAPS` (`ZC:41–43`) here.
- Keep `z_card_by_*`, `creative_board_z/zx/zse`, and the table order
  (`ZC:106–159`) unchanged.

### 4.2 Z rows

Use one macro to keep the five Z rows identical except identity/pincfg.
`out_pins {7,4,1}` is the provisional in-tree table; pin 1 is `192KSR` and must
not be driven from output switching until 04c §7-5.

```c
#define Z_PROFILE_ROW(_id, _pci, _ssid, _name, _drv, _pincfg, _extra_caps) \
{									\
	.id = _id, .pci_subsys = _pci, .codec_ssid = _ssid,		\
	.name = _name, .driver_id = _drv,				\
	.z_caps = Z_PROFILE_Z_CAPS | (_extra_caps),			\
	.pincfg = _pincfg, .pincfg_count = ARRAY_SIZE(_pincfg),		\
	.gpio = z_gpio_z, .optical = &z_optical_z,			\
	.out_pins = { 7, 4, 1 }, .out_spk = { 0, 1, 1 },		\
	.out_hp = { 1, 1, 0 },						\
	.dac2port_spk = 0x18, .dac2port_hp = 0x12,			\
	.alt_dac_mapping = Z_ALT_DAC_MAPPING, .use_alt_dacmap = true,	\
	.calib_delay_us = { 198, 198, 0, 0, 0, 0 },			\
	.main_cad = 1, .firmware_name = "ctefx.bin",			\
	.dsp_ready_addr = 0x40004,					\
	.pmr1_snsp = 0, .pmr1_pdsns = 0, .line_out_clamp = true,		\
}
```

Rows:

**P2 note:** while `calib_delay_us` is still the scalar field, use
`.calib_delay_us = 198` in `Z_PROFILE_ROW`; the array line
`.calib_delay_us = { 198,198,0,0,0,0 }` is the post-P3 form.


```c
Z_PROFILE_ROW(Z_CARD_Z,   0x0023, 0x11020023, "Sound Blaster Z",    "SB-Z",
	      z_pincfg_zbase, 0),
Z_PROFILE_ROW(Z_CARD_Z,   0x0024, 0x11020024, "Sound Blaster Z",    "SB-Z",
	      z_pincfg_zbase, 0),
Z_PROFILE_ROW(Z_CARD_Z,   0x0027, 0x11020027, "Sound Blaster Z",    "SB-Z",
	      z_pincfg_z27, 0),
Z_PROFILE_ROW(Z_CARD_ZX,  0x0025, 0x11020025, "Sound Blaster Zx",   "SB-Zx",
	      z_pincfg_zbase, Z_CAP_FRONT_PANEL),
Z_PROFILE_ROW(Z_CARD_ZSE, 0x0028, 0x11020028, "Sound Blaster Z SE", "SB-ZSE",
	      z_pincfg_zbase, 0),
```

`Z_CAP_FRONT_PANEL` is only on `0025` (ACM bundle). If the cap is redefined as
a drive-bay header, it moves to all three Z rows; see 04c §6.

**Keep the row order:** `z_cards[0]=0023`, `[1]=0024`, `[2]=0027`,
`[3]=0025`, `[4]=0028`, `[5]=0033`. `creative_board_z/zx/zse` hard-code
`.z = &z_cards[0/3/4]` (`ZC:137/146/155`); reordering the rows silently
changes the board default. The `Z_PROFILE_ROW` invocations must stay in the
same order as the current table.

### 4.3 ZxR row (mechanical only)

The ZxR row must be updated for the new field types, but its data stays
card-only:

```c
.calib_delay_us = { 0, 0, 220, 220, 220, 220 },	/* mandatory type change */
.optical = &zxr_optical,			/* DBpro codec 2 */
.alt_dac_mapping = Z_ALT_DAC_MAPPING, .use_alt_dacmap = false,
.gpio = NULL,					/* ZxR map not moved yet */
```

with `zxr_optical` defined next to `zxr_pincfgs`:

```c
static const struct z_optical zxr_optical = { 2, 0x0c, 0, 0x0e };
```

Keep `zxr_pincfgs`, `out_pins {2,3,5}`, `dac2port 0x24/0x21`,
`dbpro_*`, `pmr1_pdsns=1`, `line_out_clamp=false`, `direct_capable=true`.
The `gpio = NULL` is safe only while no code dereferences it; add a helper
that returns NULL for ZxR until its map lands.

### 4.4 What stays card-only

| Data | Where | Why |
|---|---|---|
| `zxr_pincfgs`, ZxR GPIO/optical | `z_cards.c` / `zxr/` | ZxR only; do not move into `z/z.c` |
| DBpro `003F`, CAD 2, PCM 3/5/6 | `zxr/` / `z_cards.c` | ZxR only |
| 600 Ω `HPLoad`, I2S DACs, surround relay, 220 µs, PLL | `zxr/` | ZxR only |
| `Z_CAP_FRONT_PANEL` | `0025` row | Zx ACM bundle; not Z/Z SE |
| `z_pincfg_z27` | `z/z.c` | Z variant only (0027); not Zx/Z SE |
| `Z_CAP_DIRECT` / `direct_capable` | ZxR only until captured | Z Direct unproven |

No `cards/z/zx/` or `cards/z/zse/` file is needed for this data patch; the
only Zx/Z SE differences are the `0025` cap bit and the identity rows.

## 5. Include order and selection

### 5.1 `cards/z/z_family.c`

Current:

```c
#include "z_cards.c"
#include "zxr/zxr_core.c"
#include "z/z.c"
```

Required:

```c
#include "z/z.c"          /* arrays first */
#include "z_cards.c"      /* rows reference them */
#include "zxr/zxr_core.c"
```

`z/z.c` must include `z.h` (it already includes `creative.h`; `creative.h`
pulls `zxr.h` → `z.h`, but add the direct include for clarity). If the arrays
stay `static`, this order is mandatory. If they are made `extern` in `z.h`,
the order can stay, but the `static` form is simpler and keeps them local to
the unity build.

### 5.2 How `z_card_desc` selects the data

| Field | Z row value | Selected by |
|---|---|---|
| `pincfg` | `z_pincfg_zbase` or `z_pincfg_z27` | row pointer |
| `pincfg_count` | `ARRAY_SIZE(...)` = 9 | row |
| `gpio` | `z_gpio_z` | row pointer |
| `optical` | `&z_optical_z` (`{1,0x0c,0x0d,0x0e}`) | row pointer |
| `dac2port_spk/hp` | `0x18/0x12` | row values |
| `alt_dac_mapping` | `Z_ALT_DAC_MAPPING` | row value |
| `use_alt_dacmap` | `true` | row value |
| `calib_delay_us` | `{198,198,0,0,0,0}` | row array |
| `z_caps` | `Z_PROFILE_Z_CAPS` (+ `FRONT_PANEL` on 0025) | row |

`z_card_by_codec()` returns the row; the board (`creative_board_z/zx/zse`)
only holds a default `.z` pointer. The codec SSID is the discriminator for
`0023/0024/0027`; `z_card_by_pci(0x0010)` stays NULL, and `z_family_select()`
ignores the PCI hint (current `ZC:116–120`). This is correct.

## 6. Build-only patch order

No hardware run is required for these steps.

| Patch | Files | Change | Build check |
|---|---|---|---|
| P0 | none | Baseline: `make -j4`; note existing warnings | builds clean before edits |
| P1 | `z.h` | Add `struct z_gpio`, `struct z_optical`, `Z_ALT_DAC_MAPPING`; add `gpio`, `optical`, `alt_dac_mapping`, `use_alt_dacmap` fields. Keep scalar `calib_delay_us`; **do not move the caps macros yet** | new fields zero; no initializer change; `make -j4` |
| P2 | `z.h`, `z/z.c`, `z_family.c`, `z_cards.c` | Move `Z_CORE_Z_CAPS`/`Z_PROFILE_Z_CAPS` to `z.h`; remove `Z_CORE_Z_CAPS`/`Z_SUBFAMILY_Z_CAPS` from `z_cards.c`; add arrays in `z/z.c`; include `z/z.c` first; replace Z rows with `Z_PROFILE_ROW`; point at `z_pincfg_zbase`/`z_pincfg_z27`; set `gpio`/`optical`/alt map; add `Z_CAP_192KSR`; update ZxR mechanical fields except delay | all arrays used; no duplicate caps macros; `make -j4` |
| P3 | `z.h`, `z_cards.c` | Change `calib_delay_us` to `u16[6]`; update Z macro to `{198,198,0,0,0,0}` and ZxR row to `{0,0,220,220,220,220}` | `grep -n calib_delay_us` shows only array initializers; `make -j4` |
| P4 (optional) | `zxr/zxr_*.c`, `z_cards.c` | Move `zxr_pincfgs`/GPIO/optical into `zxr/`, add `zxr_gpio`, set `gpio` pointer; no functional change | `make -j4`; ZxR row unchanged behavior |

P2 is the only patch that must be atomic: a row cannot reference a `static`
array before its definition. If P2 is split, mark the new arrays
`__maybe_unused` and add the rows in the same build.

Static checks after P3:

```sh
grep -n "calib_delay_us" cards/z/z.h cards/z/z_cards.c
grep -n "z_pincfg_zbase\|z_pincfg_z27\|z_gpio_z\|z_optical_z" cards/z/z/z.c cards/z/z_cards.c
grep -n "Z_SUBFAMILY_Z_CAPS" cards/z/z_cards.c   # should be gone
make -j4
```

## 7. First-probe checks

These are for the first hardware probe after the build-only patches; do not
run them in this workstream.

| # | Check | Command / action | Expected |
|---|---|---|---|
| 1 | Codec identity | `lspci -nn`, `cat /proc/asound/cardX/codec#0`, `dmesg` | SSID `11020023/24/25/27/28`; row selected by codec, not PCI |
| 2 | Table selection | unit test or `z_card_by_codec(ssid)` | `0023/0024/0027` → Z row; `0025` → Zx; `0028` → Z SE |
| 3 | Pin config | read `GET_CONFIG_DEFAULT` (`0xf1c..0xf1f` or debugfs `params`) for `0x0b–0x13` | matches `z_pincfg_zbase`; `0027` matches `z_pincfg_z27` |
| 4 | In-tree regressions | compare `0x0e`, `0x11` | `0x0e=0x01c520f0`, `0x11=0x01017011`, not in-tree values |
| 5 | GPIO map | read direction/data via `0x320` and NID 1; do not write pin 1 from output switch | pin7 front mute, pin4 HPAMP, pin2 FP detect; pin1 state noted |
| 6 | DAC2PORT | select Speakers/Headphones; read ChipIO `0x0d` | `0x18` / `0x12` |
| 7 | Delays | read DSP `0x96/0x31..0x36` | `198,198,0,0,0,0` µs |
| 8 | Optical | loopback `0x0c` and `0x0d`; read `0x0e` input | identify physical out; `0x0e` receives |
| 9 | Jack | plug/unplug HP/mic; read GPIO 2 and `GET_PIN_SENSE` `0x0f/0x10/0x12` | polarity/jack mapping matches 04c §7-9 |
| 10 | Warnings | `dmesg` after probe/stream | no oops, no unexpected verb timeout |
| 11 | ZxR unaffected | probe ZxR; check 220 µs and `{2,3,5}` | ZxR remains card-only, no Z profile data |

## 8. Unknowns that must not be “fixed” by the integration

| # | Unknown | Integration rule |
|---|---|---|
| 1 | `0027` uses global block vs codec defaults | Use `z_pincfg_z27` for parity; allow `NULL` only after capture |
| 2 | `0x0c` vs `0x0d` physical optical out | Keep both in `z_optical`; do not pick one |
| 3 | Path-0 GPIO pins 0/1/5: BAR2 vs NID 1 | `z_gpio.path` records the INF value; do not assume BAR2 works |
| 4 | Pin 1 `192KSR` polarity/use | `z_gpio` has `on_value=1` but output code must not drive pin 1 until captured |
| 5 | Direct DAC2PORT / `direct_capable` | Leave `dac2port_direct` absent; `direct_capable=false` for Z |
| 6 | `ExternalDACReset` pin 5 polarity/timing | Keep `on_value=1` (run); do not pulse at boot until captured |
| 7 | `AntiPop` pin 0 polarity | `on_value=0xff`; do not drive |
| 8 | `HPAMP_SHDN` pin 4 effect | `on_value=1` (amp enabled); 0=shutdown unproven |
| 9 | `FP_Detect` pin 2 polarity | `on_value=0xff`; capture plug/unplug |
| 10 | `ConfigEx` semantics | Do not add to `z_pincfg`; no HDA verb |
| 11 | `0x18` N/A pin | Not in the INF; do not add |
| 12 | `0x0f` front/rear location | Keep raw `0x0221701f`; do not rewrite |
| 13 | `Z_CAP_FRONT_PANEL` header vs ACM | Zx row only (`Z_CAP_FRONT_PANEL`); no `zx`/`zse` file yet |
| 14 | DAC/ADC part numbers | No change to `dac_nids/adc_*`; no part strings |
| 15 | 5.1 >48 kHz | Not part of this data patch |

The integration is complete when P1–P3 build clean, `z_cards[]` points only at
`z/z.c` arrays, `Z_CAP_192KSR` is present on all Z rows, and first-probe
checks 1–10 are recorded. P4 (ZxR split) is independent and must not change
Z behavior.
