# 04c — C-ready Z/Zx/Z SE profile data (`cards/z/z/z.c`)

Status: static data extraction, no source edits, no QEMU. This is the
implementation form of [04b-z-pinmaps.md](04b-z-pinmaps.md) for the three
non-ZxR Z cards. It uses the 0075 INF and the current `cards/z/z.h`.

## 0. Sources and scope tags

| Tag | Path |
|---|---|
| `INF75` | `/tmp/opencode/zxr0075/pf/Creative/Sound Blaster Z Series Driver/SBZZxRDriver/Driver/ctHda.inf` (0075; sha256 `ec3b57…`; `INF74→INF75` only changes `DriverVer`) |
| `CA617` | upstream `sound/hda/codecs/ca0132.c` v6.17, local copy `/tmp/opencode/ca0132_617.c` |
| `ZH` | `/home/darknik/work/zxr-final/cards/z/z.h` (snapshot 2026-12-06 20:35) |
| `ZC` | `/home/darknik/work/zxr-final/cards/z/z_cards.c` (snapshot 2026-12-06 20:32) |
| `ZZ` | `/home/darknik/work/zxr-final/cards/z/z/z.c` (currently only `#include "creative.h"`) |

Scope tags used in every table:

- `ALL` — all three cards Z, Zx, Z SE use this value.
- `Z` — the Sound Blaster Z family rows `0023/0024/0027`.
- `Z27` — only `0027`.
- `ZX` — only `0025`.
- `ZSE` — only `0028`.
- `F` — shared with the ZxR too (family-shared, not Z-profile-specific).
- `?` — not proven; capture required (listed in §7).

`line` means `INF75` line from `nl -ba`. A text INF has no binary offsets.

## 1. `z_pincfg` arrays

### 1.1 Shared array for `0023/0024/0025/0028`

All four cards use the same 9 effective values. `0x0c/0x0d/0x0e/0x13` come
from the global `[PinConfig.AddReg]` block (`INF75:667–684`); the other five
are the per-card overrides (`0023:689–698`, `0024:700–709`, `0025:711–720`,
`0028:722–731`). Scope `ALL`.

```c
/* cards/z/z/z.c — Z/Zx/Z SE pin defaults.
 * 0023: INF75:689-698; 0024: 700-709; 0025: 711-720; 0028: 722-731.
 * 0x0c/0x0d/0x0e/0x13 are the global block INF75:667-684. */
static const struct z_pincfg z_pincfg_zbase[] = {
	{ 0x0b, 0x01017010 },	/* 3.5 mm rear Line Out front L/R (689) */
	{ 0x0c, 0x014510f0 },	/* S/PDIF Out 1, optical (669) */
	{ 0x0d, 0x014510f0 },	/* Digital Out, optical (671) */
	{ 0x0e, 0x01c520f0 },	/* S/PDIF In, optical (673) */
	{ 0x0f, 0x0221701f },	/* 3.5 mm HP Out (691) */
	{ 0x10, 0x01017012 },	/* 3.5 mm Center/LFE or FP HP (693) */
	{ 0x11, 0x01017011 },	/* 3.5 mm Rear L/R / LineMicIn2 (695) */
	{ 0x12, 0x01a170f0 },	/* 3.5 mm Mic In / LineIn1 (697) */
	{ 0x13, 0x908700f0 },	/* What U Hear (683) */
};
```

### 1.2 `0027` — inherited/generic block

`0027` has **no** `PinConfig\11020027` block in 0075 or 2014
(`grep -c 'PinConfig\11020027' INF75` → `0`; `INF14` → `0`). The global
block (`INF75:667–684`) is therefore the Windows value. Scope `Z27`
(0027 only).

```c
/* 0027 only: no PinConfig\11020027; the global block applies (667-684). */
static const struct z_pincfg z_pincfg_z27[] = {
	{ 0x0b, 0x01014110 },	/* LineOut front L/R, green (667) */
	{ 0x0c, 0x014510f0 },	/* S/PDIF Out 1, optical (669) */
	{ 0x0d, 0x014510f0 },	/* Digital Out, optical (671) */
	{ 0x0e, 0x01c520f0 },	/* S/PDIF In, optical (673) */
	{ 0x0f, 0x0221401f },	/* HP Out, green (675) */
	{ 0x10, 0x01016011 },	/* LineOut, orange (677) */
	{ 0x11, 0x01013014 },	/* LineOut, blue (679) */
	{ 0x12, 0x01a190f0 },	/* Mic In, pink (681) */
	{ 0x13, 0x908700f0 },	/* What U Hear (683) */
};
```

The 0027 block differs from `zbase` only in color and sequence; the
functional fields (`conn`, `loc`, `dev`, `ctype`) are identical for
`0x0b/0x0f/0x10/0x11/0x12`. If the probe capture shows the codec defaults
already equal the global block, `pincfg = NULL` is acceptable; otherwise the
array above is the exact parity choice. `[D]` + `?` capture §7-1.

### 1.3 Mapping to `z_cards[]`

| Row | `pincfg` | `pincfg_count` | Scope |
|---|---|---|---|
| `0023` | `z_pincfg_zbase` | 9 | `ALL` |
| `0024` | `z_pincfg_zbase` | 9 | `ALL` |
| `0025` | `z_pincfg_zbase` | 9 | `ALL` |
| `0028` | `z_pincfg_zbase` | 9 | `ALL` |
| `0027` | `z_pincfg_z27` | 9 | `Z27` |

If a per-card symbol is preferred over one shared array, alias without
duplicating the data:

```c
#define z_pincfg_z23 z_pincfg_zbase
#define z_pincfg_z24 z_pincfg_zbase
#define z_pincfg_z25 z_pincfg_zbase
#define z_pincfg_z28 z_pincfg_zbase
```

`0x18` is **not** in any 0075 Z `PinConfig` block; in-tree adds
`{0x18, 0x50d000f0}` (`CA617:1219`). Do not add it to these arrays unless a
codec-default read proves it is required. `[?]`

### 1.4 Optional `ConfigEx`

`ConfigEx_<NID>` is Windows-driver-private; there is no standard HDA verb.
Values for Z-base and `0027` are identical:

| NID | `cfg_ex` | `0023` line | `0027` line |
|---|---|---|---|
| `0x0b` | `0x00000002` | `690` | `668` |
| `0x0c` | `0x00000004` | `670` | `670` |
| `0x0d` | `0x00000006` | `672` | `672` |
| `0x0e` | `0x00000005` | `674` | `674` |
| `0x0f` | `0x00000002` | `692` | `676` |
| `0x10` | `0x00000014` | `694` | `678` |
| `0x11` | `0x00000083` | `696` | `680` |
| `0x12` | `0x00000051` | `698` | `682` |
| `0x13` | `0x00000000` | `684` | `684` |

Per-card `ConfigEx` line map for the overridden `0x0b/0x0f/0x10/0x11/0x12`
(the values are identical to the table above):

| Card | Lines |
|---|---|
| `0023` | `690/692/694/696/698` |
| `0024` | `701/703/705/707/709` |
| `0025` | `712/714/716/718/720` |
| `0028` | `723/725/727/729/731` |
| `0027` | `668/676/678/680/682` |
| global `0x0c/0x0d/0x0e/0x13` | `670/672/674/684` |

Do not add `cfg_ex` to `struct z_pincfg` for Linux until a consumer is
proven. The current field is `{ u8 nid; u32 cfg; }` (`ZH:196–199`). Scope
`ALL`/`Z27`; semantics `?` (§7-10).

## 2. GPIO map

### 2.1 Proposed `struct z_gpio` (z.h)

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
	bool	vendor;		/* INF path: 0 = NID 1 verbs, 1 = BAR2 0x320 */
	bool	input;
	bool	invert;		/* INF bit 25 */
	u8	on_value;	/* enabled/unmuted/run/192k; 0xff unknown */
};
```

`on_value` is the **logical value for the on/enabled state**, not the value
that asserts a pin named `*_MUTE`. This makes `Front_MutePin` (`0` = unmuted
on Z) and the other pins explicit without a per-pin inversion rule.

### 2.2 Z / Zx / Z SE array

All five Z-group GPIO blocks are byte-identical (`0023:760–765`,
`0024:767–772`, `0025:774–779`, `0027:781–786`, `0028:789–794`). Scope
`ALL`.

```c
/* cards/z/z/z.c — Z/Zx/Z SE, INF75:760-765 / 767-772 / 774-779 /
 * 781-786 / 789-794 (identical). */
static const struct z_gpio z_gpio_z[Z_GPIO_NR] = {
	[Z_GPIO_ANTIPOP]       = { 0, true, false, false, false, 0xff },
	[Z_GPIO_EXT_DAC_RESET] = { 5, true, false, false, false, 1 },
	[Z_GPIO_192KSR]        = { 1, true, false, false, false, 1 },
	[Z_GPIO_FP_DETECT]     = { 2, true, true,  true,  true,  0xff },
	[Z_GPIO_HPAMP_SHDN]    = { 4, true, true,  false, true,  1 },
	[Z_GPIO_FRONT_MUTE]    = { 7, true, true,  false, false, 0 },
};
```

### 2.3 Value/level table

| Function | Raw (all rows) | Lines | Pin | Path | Dir | Inv | Level (logical) | Scope | Confidence |
|---|---|---|---|---|---|---|---|---|---|
| `AntiPop_MutePin` | `0x00000000` | `760/767/774/781/789` | 0 | 0 | out | 0 | `?` | `ALL` | `?` |
| `ExternalDACReset_Pin` | `0x00000005` | `761/768/775/782/790` | 5 | 0 | out | 0 | `0`=reset, `1`=run | `ALL` | `[D]` |
| `ExternalDAC_192KSR_SelPin` | `0x00000001` | `762/769/776/783/791` | 1 | 0 | out | 0 | `1`=192 kHz, `0`=96 kHz | `ALL` | `[D]`/`?` |
| `FP_DetectPin` | `0x03010002` | `763/770/777/784/792` | 2 | 1 | **in** | 1 | `?` (plug polarity) | `ALL` | `?` |
| `Front_MutePin` | `0x00010007` | `764/771/778/785/793` | 7 | 1 | out | 0 | `1`=mute, `0`=unmute | `ALL` | `[E]` |
| `HPAMP_SHDNPin` | `0x02010004` | `765/772/779/786/794` | 4 | 1 | out | 1 | `1`=amp enabled, `0`=shutdown | `ALL` | `[D]` |

`[E]` for Front_Mute: `CA617:1411–1430` writes speakers `pin7=0`,
headphones `pin7=1`, i.e. `1` mutes the front amp. `[D]` for reset/192K
comes from the analogous ZxR Windows sequence (`06-gpio-relay.md:4.4`), not
from a Z capture. The pin-1 value is additionally in conflict with the
in-tree output switch; see §2.4.

### 2.4 Transport and pin-1 warning

- Path-0 pins (`0,1,5`) should use NID 1 GPIO verbs:
  `SET_GPIO_DATA 0x715`, `SET_GPIO_DIRECTION 0x717`, `SET_GPIO_MASK 0x716`;
  reads `0xf15/0xf16/0xf17` (`06-gpio-relay.md:220–245`).
- Path-1 pins (`2,4,7`) use CA0113 `BAR2+0x320`: low byte pin, bit 8 value
  (`CA617:3655–3665`).
- In-tree writes **all** Z pins through `0x320` (`CA617:3655–3665`); this is
  unproven on a Z for path-0 pins. `[?]`
- In-tree `QUIRK_SBZ` output switch uses `out_pins {7,4,1}`,
  `speakers {0,1,1}`, `headphones {1,1,0}` (`CA617:1411–1430`). Pin 1 is
  `ExternalDAC_192KSR_Sel`, not an output-select pin in the INF. **Do not
  drive pin 1 from the output-switch table until §7-5 is captured.** The
  safe data model keeps pin 1 out of `out_pins`; use a three-pin table that
  is explicitly conditional, or keep `{7,4,1}` only as a documented
  in-tree compatibility value.

## 3. Delays, DAC2PORT, AltDACMapping, PMR1, optical, clamp

### 3.1 Per-channel calibration delay

`CalibDelay\FrontLR = 0x000000c6` = 198 µs for every Z-group card:
`0023:911`, `0024:914`, `0025:917`, `0027:920`, `0028:923`. The six DSP
values are `SPEAKER_TUNING_FRONT_LEFT_DELAY=0x31` …
`REAR_RIGHT_DELAY=0x36` (`CA617:658–663`, `7806–7809`), in
**FL, FR, C, LFE, RL, RR** order. Scope `ALL`.

```c
/* cards/z/z/z.c — 198 us on the front pair, 0 elsewhere. */
static const u16 z_calib_delay_z[6] = { 198, 198, 0, 0, 0, 0 };
```

In-tree float form: `sbz_default_delay_values[0..1] = 0x394f9e38`
(0.000198 s), rest `0` (`CA617:7753–7756`). `MSSpeakerSync=0`
(`INF75:910/913/916/919/922`) is a service policy, not hardware.

### 3.2 DAC2PORT

| Field | Value | Scope | Evidence |
|---|---|---|---|
| `dac2port_spk` | `0x18` | `ALL` | `CA617:1411–1430` (in-tree) |
| `dac2port_hp` | `0x12` | `ALL` | same |
| Direct DAC2PORT | **unknown** | `?` | not in-tree; §7-4 |

Encoding: `chipio_set_control_param(codec, 0x0d, value)`; values `>= 8` take
the EX path NID `0x15`, `0x717`=`0x0d`, `0x718`=value
(`CA617:1795–1813`, `865–880`). These are in-tree values, not INF values.

### 3.3 AltDACMapping / UseAltDACMapping / UseSPDIFDAC

`INF75:814–832` for all Z-group rows: `UseSPDIFDAC=1`,
`UseAltDACMapping=1`, `AltDACMapping=0xff010200`; `UseI2SDAC` absent.
Scope `ALL`.

```c
#define Z_ALT_DAC_MAPPING 0xff010200u
/* .use_alt_dacmap = true; .alt_dac_mapping = Z_ALT_DAC_MAPPING */
```

The Windows branch `0x22864` maps this to DSP destinations
`E0/E1/E4/E5/E2/E3` (`14-routing:130–180`, `280–300`). This is a route-table
selection, not a register; there is no single verb. `[D]`

### 3.4 PMR1

| Field | Value | Scope | Evidence |
|---|---|---|---|
| `pmr1_snsp` | `0` | `ALL` | `INF75:873–877` |
| `pmr1_pdsns` | `0` (no key) | `ALL` | `PMR1_PDSNS` exists only for `0033` (`INF75:879`) |

Current `z_cards.c` already sets `pmr1_snsp=0` for Z rows; `pmr1_pdsns`
defaults to 0. No change beyond keeping it explicit.

### 3.5 Optical path

All Z-group cards expose optical S/PDIF on codec 1:

| Field | Value | Scope | Evidence |
|---|---|---|---|
| `optical.cad` | `1` | `ALL` | `main_cad=1`; `INF75:669/671/673` |
| `optical.out_nid` | `0x0c` | `ALL` | `SpdifOut1` (`INF75:669`) |
| `optical.out_nid_alt` | `0x0d` | `ALL` | `DigitalOut` (`INF75:671`) |
| `optical.in_nid` | `0x0e` | `ALL` | `SpdifIn` (`INF75:673`) |
| Digital out converter | `0x05` | `F` | `CA617:9784–9786` |
| Digital in converter | `0x09` | `F` | same |

Which of `0x0c`/`0x0d` is the physical TOSLINK is **unknown**; both are
configured as optical S/PDIF out. `[?]` §7-2.

```c
/* cards/z/z/z.c */
static const struct z_optical z_optical_z = {
	.cad = 1, .out_nid = 0x0c, .out_nid_alt = 0x0d, .in_nid = 0x0e,
};
```

### 3.6 Volume clamp

| Key | Value | Scope | Evidence |
|---|---|---|---|
| `LineOutMaxVolume` | `0x00000000` (0 mB) | `F` | `INF75:755` |
| `LineOutExMaxVolume` | `0x00000000` (0 mB) | `F` | `INF75:756` |
| `LineOutEx2..5_MaxVolume` | `0xFFFFFF9C` (comment `-1dB`) | `ALL` | `INF75:840–863` |

`0023–0028` have the per-channel `-1 dB` clamp; `0033` has **no**
`LineOutEx*_MaxVolume` entry. Current `z_cards.c` expresses this as
`line_out_clamp = true/false`. If the exact value is needed, add
`u32 line_out_clamp_raw` and store `0xFFFFFF9C`; otherwise keep the bool.
Scope `ALL`; the raw unit is the Windows driver's raw value, not decoded.

## 4. Intended `z.h` additions and `z_card_desc` plug-in

### 4.1 Proposed additions

`ZH:196–199` currently has only `struct z_pincfg { u8 nid; u32 cfg; }`.
`ZH:205–229` has the descriptor. The Z profile needs:

```c
/* cards/z/z.h */
struct z_optical {
	u8	cad;		/* 1 for Z/Zx/Z SE */
	u8	out_nid;	/* 0x0c */
	u8	out_nid_alt;	/* 0x0d, 0 if none */
	u8	in_nid;		/* 0x0e */
};

enum z_gpio_fn { /* as in §2.1 */ };
struct z_gpio { /* as in §2.1 */ };

/* Optional, only if a ConfigEx consumer appears. */
struct z_pincfg_ex {
	u8	nid;
	u32	cfg_ex;
};

#define Z_CORE_Z_CAPS	(Z_CAP_INPUTS | Z_CAP_SURROUND | Z_CAP_SBX | \
			 Z_CAP_EQ | Z_CAP_CV | Z_CAP_SPK_SETUP)
#define Z_PROFILE_Z_CAPS (Z_CORE_Z_CAPS | Z_CAP_MAIN_OPTICAL | \
			  Z_CAP_ALT_DACMAP | Z_CAP_HPAMP_SHDN | \
			  Z_CAP_FP_DETECT | Z_CAP_192KSR)
```

Add these fields to `struct z_card_desc`:

| Field | Type | Z-profile value | Why |
|---|---|---|---|
| `gpio` | `const struct z_gpio *` | `z_gpio_z` | full pin/path/dir/invert/level map |
| `optical` | `struct z_optical` | `{1,0x0c,0x0d,0x0e}` | codec 1 optical path |
| `alt_dac_mapping` | `u32` | `0xff010200` | exact INF value |
| `use_alt_dacmap` | `bool` | `true` | selects the Z3 route |
| `calib_delay_us` | `u16[6]` | `{198,198,0,0,0,0}` | per-channel, replaces scalar |
| `pincfg_ex` | `const struct z_pincfg_ex *` | optional | Windows-only, no verb |
| `dac2port_direct` | `u8` | unknown | do not add until captured |
| `pcm_count` | `u8` | unknown | optical PCM count |

Keep `dac2port_spk/hp`, `out_pins/out_spk/out_hp`, `pmr1_snsp/pdsns`,
`line_out_clamp`, `main_cad`, `firmware_name`, `dsp_ready_addr`,
`direct_capable` as they are (`ZH:211–228`). `direct_capable` remains
`false`/unset for Z until §7-4 is captured.

### 4.2 `z_card_desc` rows

The initializer below uses the §4.1 field changes (`gpio`, `optical`,
`calib_delay_us[6]`). With the current `z.h` scalar
`unsigned int calib_delay_us`, use `.calib_delay_us = 198` and omit
`.gpio`/`.optical`/`.alt_dac_mapping` until those fields exist.

Use `Z_PROFILE_Z_CAPS` for `0023/0024/0025/0028`; `0027` uses the same caps
with `z_pincfg_z27`. `0025` adds `Z_CAP_FRONT_PANEL` for the ACM bundle;
`0023/0024/0027/0028` do not. Scope: `ALL` except the `ZX` ACM bit.

```c
/* 0023 / 0024 / 0025 / 0028 shape; 0025 adds Z_CAP_FRONT_PANEL. */
{
	.id = Z_CARD_Z, .pci_subsys = 0x0023, .codec_ssid = 0x11020023,
	.name = "Sound Blaster Z", .driver_id = "SB-Z",
	.z_caps = Z_PROFILE_Z_CAPS,		/* | Z_CAP_FRONT_PANEL for 0025 */
	.pincfg = z_pincfg_zbase, .pincfg_count = ARRAY_SIZE(z_pincfg_zbase),
	.gpio = z_gpio_z,
	/* provisional in-tree table; pin 1 is 192KSR, do not drive it
	 * from output switching until §7-5. */
	.out_pins = { 7, 4, 1 }, .out_spk = { 0, 1, 1 },
	.out_hp = { 1, 1, 0 },
	.dac2port_spk = 0x18, .dac2port_hp = 0x12,
	.calib_delay_us = { 198, 198, 0, 0, 0, 0 },
	.optical = { 1, 0x0c, 0x0d, 0x0e },
	.alt_dac_mapping = 0xff010200, .use_alt_dacmap = true,
	.main_cad = 1, .firmware_name = "ctefx.bin",
	.dsp_ready_addr = 0x40004,
	.pmr1_snsp = 0, .pmr1_pdsns = 0,
	.line_out_clamp = true,
},
```

`0027` is the same row with `.pci_subsys=0x0027`, `.codec_ssid=0x11020027`,
and `.pincfg=z_pincfg_z27`. `0025` is the same with `.id=Z_CARD_ZX`,
`.pci_subsys=0x0025`, `.codec_ssid=0x11020025`, `.driver_id="SB-Zx"`, and
`.z_caps = Z_PROFILE_Z_CAPS | Z_CAP_FRONT_PANEL`. `0028` is the same with
`.id=Z_CARD_ZSE`, `.pci_subsys=0x0028`, `.codec_ssid=0x11020028`,
`.driver_id="SB-ZSE"`.

### 4.3 Include order

`cards/z/z_family.c` currently includes:

```c
#include "z_cards.c"
#include "zxr/zxr_core.c"
#include "z/z.c"
```

If the arrays move to `cards/z/z/z.c`, `z_cards.c` must see them before its
rows. Either:

1. move `z/z.c` first:
   ```c
   #include "z/z.c"          /* arrays/profile data first */
   #include "z_cards.c"      /* rows reference them */
   #include "zxr/zxr_core.c"
   ```
   and add `#include "z.h"` to `z/z.c`; or
2. keep the arrays `static` in `z_cards.c` and only put functions/quirks in
   `z/z.c`.

Because `struct z_pincfg`/`struct z_gpio` are not declared in `creative.h`,
`z/z.c` must include `z.h` (or the family include order must place `z.h`
first). This is the only build-order requirement.

## 5. Complete `cards/z/z/z.c` data block

This is the intended data content, assuming the §4.1 `z.h` additions and
the §4.3 include order. It compiles as part of the unity build.

```c
/* SPDX-License-Identifier: GPL-2.0-or-later */
/* cards/z/z/z.c — Z / Zx / Z SE profile data (INF75).
 * Scope: ALL below means all three cards; Z = 0023/0024/0027 only;
 * ? = capture needed (§7). */
#include "z.h"

/* Shared by 0023/0024/0025/0028 (ALL). */
static const struct z_pincfg z_pincfg_zbase[] = {
	{ 0x0b, 0x01017010 }, { 0x0c, 0x014510f0 }, { 0x0d, 0x014510f0 },
	{ 0x0e, 0x01c520f0 }, { 0x0f, 0x0221701f }, { 0x10, 0x01017012 },
	{ 0x11, 0x01017011 }, { 0x12, 0x01a170f0 }, { 0x13, 0x908700f0 },
};

/* 0027 only (Z): global [PinConfig.AddReg] values (INF75:667-684). */
static const struct z_pincfg z_pincfg_z27[] = {
	{ 0x0b, 0x01014110 }, { 0x0c, 0x014510f0 }, { 0x0d, 0x014510f0 },
	{ 0x0e, 0x01c520f0 }, { 0x0f, 0x0221401f }, { 0x10, 0x01016011 },
	{ 0x11, 0x01013014 }, { 0x12, 0x01a190f0 }, { 0x13, 0x908700f0 },
};

/* ALL: INF75:760-765 / 767-772 / 774-779 / 781-786 / 789-794. */
static const struct z_gpio z_gpio_z[Z_GPIO_NR] = {
	[Z_GPIO_ANTIPOP]       = { 0, true, false, false, false, 0xff },
	[Z_GPIO_EXT_DAC_RESET] = { 5, true, false, false, false, 1 },
	[Z_GPIO_192KSR]        = { 1, true, false, false, false, 1 },
	[Z_GPIO_FP_DETECT]     = { 2, true, true,  true,  true,  0xff },
	[Z_GPIO_HPAMP_SHDN]    = { 4, true, true,  false, true,  1 },
	[Z_GPIO_FRONT_MUTE]    = { 7, true, true,  false, false, 0 },
};

/* ALL: FL,FR,C,LFE,RL,RR; INF75:911/914/917/920/923. */
static const u16 z_calib_delay_z[6] = { 198, 198, 0, 0, 0, 0 };

/* ALL: codec 1; 0x0c/0x0d out (physical unknown), 0x0e in. */
static const struct z_optical z_optical_z = {
	.cad = 1, .out_nid = 0x0c, .out_nid_alt = 0x0d, .in_nid = 0x0e,
};
```

`dac2port_spk=0x18`, `dac2port_hp=0x12`, `alt_dac_mapping=0xff010200`,
`use_alt_dacmap=true`, `pmr1_snsp=0`, `pmr1_pdsns=0`, and
`line_out_clamp=true` are row fields, not arrays; they are set in the
`z_card_desc` initializer in §4.2.

## 6. Scope matrix: family-shared vs Z-only vs unknown

| Value | `0023` | `0024` | `0025` | `0027` | `0028` | Scope | Status |
|---|---|---|---|---|---|---|---|
| `z_pincfg_zbase` | yes | yes | yes | — | yes | `ALL` | known `[E]` |
| `z_pincfg_z27` | — | — | — | yes | — | `Z27` | known `[E]`; codec-default equality `?` |
| GPIO array | yes | yes | yes | yes | yes | `ALL` | raw known `[E]`; levels partly `?` |
| 198/198/0/0/0/0 | yes | yes | yes | yes | yes | `ALL` | `[E]` |
| `dac2port 0x18/0x12` | yes | yes | yes | yes | yes | `ALL` | in-tree `[E]` |
| AltDAC `0xff010200` | yes | yes | yes | yes | yes | `ALL` | `[E]` |
| `pmr1_snsp=0`, `pmr1_pdsns=0` | yes | yes | yes | yes | yes | `ALL` | `[E]` |
| optical `{1,0x0c,0x0d,0x0e}` | yes | yes | yes | yes | yes | `ALL` | `[E]` config; physical `?` |
| `line_out_clamp=true` | yes | yes | yes | yes | yes | `ALL` | `[E]` |
| `Z_CAP_FRONT_PANEL` | — | — | yes | — | — | `ZX` | product/ACM; header semantics `?` |
| `Z_CAP_192KSR` | yes | yes | yes | yes | yes | `ALL` | `[E]` pin; usage `?` |
| `Z_CAP_MAIN_OPTICAL` | yes | yes | yes | yes | yes | `ALL` | `[E]` |
| `Z_CAP_ALT_DACMAP` | yes | yes | yes | yes | yes | `ALL` | `[E]` |
| `Z_CAP_HPAMP_SHDN` | yes | yes | yes | yes | yes | `ALL` | `[E]` pin; polarity `[D]` |
| `Z_CAP_FP_DETECT` | yes | yes | yes | yes | yes | `ALL` | `[E]` pin; polarity `?` |
| `main_cad=1`, `ctefx.bin`, `0x40004` | yes | yes | yes | yes | yes | `F` | family-shared |
| `direct_capable` / `Z_CAP_DIRECT` | ? | ? | ? | ? | ? | `?` | not proven for Z; §7-4 |

The current `Z_SUBFAMILY_Z_CAPS` (`ZC:39–40`) omits `Z_CAP_192KSR`; the
scope matrix above is the intended profile, so add it when the `z/z.c` data
lands. `Z_CAP_FRONT_PANEL` is shown as `ZX` only for the ACM bundle; if it is
redefined as a drive-bay header, it becomes `ALL` (Z/Zx/Z SE all have
`SupportDriveBay=1`).

There is **no evidenced Zx-only or Z SE-only hardware value** in
`PinConfig/CodecConfig/DriverSettings` other than the identity rows and the
Zx ACM bundle. The only per-variant value inside the Z card is the `0027` global pincfg fallback.
If the family table wants a separate `Z_CAP_ACM` for the Zx ACM, make it a
`ZX` bit; do not set it on Z/Z SE.

## 7. Unknowns and the capture that closes each

| # | Unknown | Scope | Capture |
|---|---|---|---|
| 1 | `0027` uses the global `PinConfig` block vs the codec's own defaults | `Z27` | `GET_CONFIG_DEFAULT` (`0xf1c..0xf1f`/debugfs `params`) for `0x0b–0x13`; compare with `0023` |
| 2 | Which of `0x0c`/`0x0d` is the physical optical out | `ALL` | play 1 kHz on each candidate, optical loopback; `GET_PIN_SENSE`; physical inspection |
| 3 | Path-0 GPIO pins 0/1/5: BAR2 `0x320` vs NID 1 `0x715` | `ALL` | write both ways, measure DAC reset / 192K / anti-pop, read back `0x320` and `0xf15` |
| 4 | Direct DAC2PORT and `direct_capable` | `ALL` | Windows trace/read ChipIO `0x0d` in Direct at 44.1/192; verify the Z Direct endpoint |
| 5 | `ExternalDAC_192KSR` pin 1: polarity and whether it is per-rate or per-output | `ALL` | scope pin 1 at 44.1/96/192; A/B with pin forced; compare with the in-tree `{7,4,1}` |
| 6 | `ExternalDACReset` pin 5 polarity/timing | `ALL` | scope pin 5 at boot/rate change; A/B 0/1 |
| 7 | `AntiPop_MutePin` pin 0 polarity/effect | `ALL` | toggle pin 0 at mute/unmute; measure pop |
| 8 | `HPAMP_SHDN` pin 4: does 0 shut the amp down? | `ALL` | toggle 0/1 with output muted; measure HP jack |
| 9 | `FP_Detect` pin 2 polarity and which jack it senses | `ALL` | plug/unplug HP/mic; read GPIO 2 and `GET_PIN_SENSE` on `0x0f/0x10/0x12` |
| 10 | `ConfigEx` semantics | `ALL`/`Z27` | Windows `ctHda.sys` registry trace; no HDA verb |
| 11 | DAC/ADC part numbers and DAC input (I2S vs internal S/PDIF) | `ALL` | board photos/teardown; `AC_PAR_*`; scope `Asi*`/S/PDIF |
| 12 | `0x0f` location says `2` (front) while INF says BackPanel HP | `ALL` | `GET_CONFIG_DEFAULT` + physical jack; decide whether to rewrite `0x0f` |
| 13 | `Z_CAP_FRONT_PANEL` means ACM bundle or drive-bay header | `ZX`/`ALL` | product/unit inspection; `SupportDriveBay=1` is the header, ACM is a bundle |
| 14 | `0x18` N/A pin in in-tree Z table | `ALL` | `GET_CONFIG_DEFAULT` on `0x18`; not in INF |
| 15 | Z/Zx/Z SE 5.1 above 48 kHz (`MultichannelBasicRatesOnly=2`) | `ALL` | 6-ch `aplay` at 48/96 kHz; `hw_params` + loopback |

## 8. Implementation checklist for `cards/z/z/z.c`

1. Add the §5 arrays and `z_optical_z`.
2. Move `Z_CORE_Z_CAPS`/`Z_PROFILE_Z_CAPS` to `z.h` or define
   `Z_PROFILE_Z_CAPS` in `z/z.c` before `z_cards.c` sees it.
3. Add `struct z_gpio`/`struct z_optical` and the new `z_card_desc` fields
   from §4.1 to `z.h`.
4. Reorder `z_family.c` (`z/z.c` before `z_cards.c`) or keep the arrays in
   `z_cards.c`; do not reference static arrays before their definition.
5. Point the `0023/0024/0025/0028` rows at `z_pincfg_zbase` and the `0027`
   row at `z_pincfg_z27`.
6. Add `Z_CAP_192KSR` to `Z_PROFILE_Z_CAPS`; keep `Z_CAP_FRONT_PANEL` only
   on `0025` until the ACM/header question is settled.
7. Leave `direct_capable`/`Z_CAP_DIRECT` unset for Z until §7-4; leave
   `dac2port_direct` absent until then.
8. Keep the in-tree `out_pins {7,4,1}` only as a documented provisional
   value; do not drive pin 1 from the output switch until §7-5.

This is the whole Z/Zx/Z SE data profile; every value above is either
quoted from `INF75`, taken from the in-tree `CA617` reference, or explicitly
marked `?`.
