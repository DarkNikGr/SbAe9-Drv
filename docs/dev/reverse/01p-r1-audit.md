# 01p — audit of the remaining 183 Z-family name hits

Source-only audit of `HEAD` **71e446d** (`z: rename remaining family ZXR_* macros
to Z_* (R1)`). No driver source edits, no build, no module load, no QEMU or
hardware.

This note inventories the 183 offending lines reported by
`tests/z-family-names.sh` and gives the R3 move/routing list needed to clear
them. It is an audit, not a patch.

## 0. Basis and command

Measured from a clean archive of `HEAD`:

```sh
rm -rf /tmp/opencode/zxr-head-01p
mkdir -p /tmp/opencode/zxr-head-01p
git -C /home/darknik/work/zxr-final archive HEAD | tar -x -C /tmp/opencode/zxr-head-01p
cd /tmp/opencode/zxr-head-01p
tests/z-family-names.sh ; echo "exit=$?"
```

At audit time the live worktree carried an uncommitted R3 data-move
(`zxr_data.c`, `zxr_fx.c` deletion, `z_cards.c`/`z_fx.c` table removals).
That worktree is **not** the 183 basis; it measures 165. This audit uses the
committed `71e446d` tree, which is the 183 state named in the task.

Observed:

```text
Z-family name audit
Files checked: 9; clean: 3; offending lines: 183
RESULT: FAIL
```

`183` = **181 token lines + 2 direct-include lines**. The three clean files are
`cards/z/z_dsp.c`, `cards/z/z_family.c` and `cards/z/z/z_route.c`.

## 1. Per-file totals

| File | token | include | total | card-only upper | card-only lower | unresolved |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `cards/z/z.h` | 2 | 0 | 2 | 0 | 2 | 0 |
| `cards/z/z_cards.c` | 9 | 0 | 9 | 2 | 7 | 0 |
| `cards/z/z_core.c` | 91 | 0 | 91 | 61 | 22 | 8 |
| `cards/z/z_fx.c` | 50 | 0 | 50 | 6 | 40 | 4 |
| `cards/z/z_pcm.c` | 24 | 1 | 25 | 3 | 8 | 13 |
| `cards/z/z_seq.c` | 5 | 1 | 6 | 0 | 1 | 4 |
| **total** | **181** | **2** | **183** | **72** | **80** | **29** |

The three line classes are disjoint:

- **card-only upper** — 28 distinct `ZXR_*`/`Z_ZXR_*` names, 72 lines. R3 data
  or card macros.
- **card-only lower** — 29 distinct `zxr_*` names, 80 lines. R3 tables,
  profiles, helpers or card control metadata.
- **unresolved family name** — 11 distinct `creative_zxr_*` API names, 29
  lines. These are *not* card-only data; R3 cannot move them. They need the
  R5 rename decision or an explicit audit exemption.

Moving a `#define` is not enough: the scanner flags every use site in the six
family files. Every card-only line below must therefore either move with its
function/table into `cards/z/zxr/`, or the family use site must be replaced by
a profile/ops accessor so the literal `zxr_*` spelling disappears.

## 2. Per-file token inventory

Occurrence counts are token occurrences; the audit counts each source line
once, so a line carrying two tokens appears under both. Line numbers are
`HEAD` 71e446d.

### 2.1 `cards/z/z.h` — 2 token lines

| Token | Class | Occurrences | Lines |
| --- | --- | ---: | --- |
| `zxr_fx_profile` | card-only lower | 1 | 372 |
| `zxr_pcm_profile` | card-only lower | 1 | 373 |

Both are extern declarations. The objects already live in the card folder
(`zxr_fx.c:27`, `zxr_pcm.c:288`); only the family externs/uses remain.

### 2.2 `cards/z/z_cards.c` — 9 token lines

| Token | Class | Occurrences | Lines |
| --- | --- | ---: | --- |
| `Z_ZXR_Z_CAPS` | card-only upper | 2 | 30, 98 |
| `zxr_fx_profile` | card-only lower | 1 | 99 |
| `zxr_optical` | card-only lower | 2 | 28, 102 |
| `zxr_pcm_profile` | card-only lower | 1 | 100 |
| `zxr_pincfgs` | card-only lower | 3 | 15, 101 |
| `zxr_seq_hw` | card-only lower | 2 | 55, 100 |

Lines 96–109 are the ZxR descriptor row. Lines 15–28 and 30–78 are the ZxR
tables/macros themselves. The row is the only reason `z_cards.c` still spells
`zxr_*` after the tables move.

### 2.3 `cards/z/z_core.c` — 91 token lines

#### Card-only upper — 26 names, 61 lines

| Token | Occurrences | Lines |
| --- | ---: | --- |
| `ZXR_ACM_HP_PIN` | 4 | 28, 37, 688, 800 |
| `ZXR_ACM_PIN_DAC` | 2 | 20, 146 |
| `ZXR_ADC` | 2 | 34, 693 |
| `ZXR_CAPTURE_MAX` | 4 | 44, 1316, 1374, 1375 |
| `ZXR_CAPTURE_ZERO_DB` | 1 | 43 |
| `ZXR_CENTER_LFE_PIN` | 1 | 29 |
| `ZXR_DAC` | 3 | 19, 145, 415 |
| `ZXR_DBPRO_CAD` | 6 | 558, 563, 572, 770, 773, 777 |
| `ZXR_DECODE_LOOP` | 2 | 33, 443 |
| `ZXR_DIRECT_DAC` | 2 | 32, 415 |
| `ZXR_FRONT_PIN` | 2 | 26, 686 |
| `ZXR_HEADPHONE_PIN_ON` | 1 | 42 |
| `ZXR_JACK_CACHE_MS` | 3 | 41, 331, 818 |
| `ZXR_JACK_PIN` | 3 | 37, 335, 830 |
| `ZXR_JACK_SAMPLES` | 5 | 38, 307, 314, 320, 817 |
| `ZXR_JACK_SAMPLE_US` | 3 | 39, 315, 817 |
| `ZXR_JACK_SAMPLE_US_MAX` | 2 | 40, 316 |
| `ZXR_MIC_BOOST_MAX` | 3 | 45, 1257, 1281 |
| `ZXR_MIC_PIN` | 2 | 31, 690 |
| `ZXR_PIN_SENSE_PRESENT` | 2 | 36, 312 |
| `ZXR_REAR_DAC` | 2 | 21, 152 |
| `ZXR_REAR_HP_PIN` | 3 | 27, 687, 801 |
| `ZXR_REAR_SURR_PIN` | 2 | 30, 689 |
| `ZXR_WUH_PIN` | 2 | 35, 691 |
| `ZXR_XCAP_LINE_IN` | 1 | 739 |
| `ZXR_XCAP_OPTICAL_IN` | 1 | 738 |

`ZXR_DBPRO_CAD`, `ZXR_XCAP_*` are already defined in `cards/z/zxr/zxr.h`
(lines 19–21); the hits here are use sites. `ZXR_HEADPHONE_PIN_ON` and
`ZXR_CAPTURE_ZERO_DB` are only definitions in the family file.

#### Card-only lower — 11 names, 22 lines

| Token | Occurrences | Lines |
| --- | ---: | --- |
| `zxr_direct_available` | 3 | 865, 917, 947 |
| `zxr_direct_clock` | 2 | 66, 445 |
| `zxr_direct_pin` | 3 | 52, 393, 428 |
| `zxr_direct_route` | 2 | 67, 456 |
| `zxr_enable_acm_hp_pins` | 2 | 64, 458 |
| `zxr_enable_rca_pins` | 2 | 65, 459 |
| `zxr_headphone_jack` | 1 | 1105 |
| `zxr_line_in_mute_get` | 2 | 78, 1446 |
| `zxr_line_in_mute_put` | 2 | 80, 1447 |
| `zxr_select_acm_hp` | 2 | 62, 897 |
| `zxr_select_rca` | 2 | 63, 897 |

Most definitions already exist in the card files: `zxr_direct_pin`
(`zxr_core.c:76`), the ACM/RCA/Direct helpers (`zxr_seq.c:401`, `426`, `442`,
`464`, `593`, `674`), `zxr_line_in_mute_*` (`zxr_core.c:524`, `535`). The
family lines are forward declarations and call sites, except
`zxr_direct_available` (family definition at 865–870) and the
`zxr_headphone_jack` control object (1105–1112).

#### Unresolved family names — 4 names, 8 lines

| Token | Occurrences | Lines |
| --- | ---: | --- |
| `creative_zxr_bind_playback` | 1 | 411 |
| `creative_zxr_recover_capture` | 1 | 1150 |
| `creative_zxr_stop_playback` | 2 | 998, 1034 |
| `creative_zxr_unbind_playback` | 4 | 387, 422, 461, 1002 |

### 2.4 `cards/z/z_fx.c` — 50 token lines

#### Card-only upper — 3 names, 6 lines

| Token | Occurrences | Lines |
| --- | ---: | --- |
| `ZXR_ACM_HP_PIN` | 1 | 1525 |
| `ZXR_ADC` | 3 | 244, 255, 418 |
| `ZXR_FRONT_PIN` | 3 | 1395, 1467, 1525 |

#### Card-only lower — 9 names, 40 lines

| Token | Occurrences | Lines |
| --- | ---: | --- |
| `zxr_eq_curves` | 9 | 713, 729, 739, 792, 793, 794, 1481, 1482, 1483 |
| `zxr_eq_names` | 4 | 725, 729, 1278 |
| `zxr_eq_scout` | 3 | 699, 1057, 1058 |
| `zxr_outfx_params` | 9 | 616, 762, 1094, 1158, 1273, 1329, 1409, 1557 |
| `zxr_outfx_ranges` | 7 | 733, 1285, 1286, 1287, 1288, 1419 |
| `zxr_spk_cfgs` | 3 | 706, 708, 858 |
| `zxr_spk_delay_val` | 2 | 887, 957 |
| `zxr_spk_names` | 4 | 705, 707, 1263, 1280 |
| `zxr_sv_modes` | 4 | 703, 736, 1276 |

#### Unresolved family names — 2 names, 4 lines

| Token | Occurrences | Lines |
| --- | ---: | --- |
| `creative_zxr_spk_follow` | 1 | 1228 |
| `creative_zxr_stop_playback` | 3 | 1394, 1466, 1529 |

### 2.5 `cards/z/z_pcm.c` — 24 token lines + 1 include

#### Card-only upper — 3 names, 3 lines

| Token | Occurrences | Lines |
| --- | ---: | --- |
| `ZXR_LINE_IN_PCM` | 1 | 56 |
| `ZXR_XCAP_LINE_IN` | 1 | 57 |
| `ZXR_XCAP_OPTICAL_IN` | 1 | 55 |

All three are already defined in `cards/z/zxr/zxr.h:19–23`; the hits are the
family xcap mapping function at 47–59.

#### Card-only lower — 3 names, 8 lines

| Token | Occurrences | Lines |
| --- | ---: | --- |
| `zxr_optical_available` | 3 | 131, 347, 675 |
| `zxr_optical_error_locked` | 3 | 133, 751, 874 |
| `zxr_optical_setup` | 2 | 132, 791 |

Definitions already exist in `cards/z/zxr/zxr_pcm.c:10`, `181`, `191`; the
family lines are declarations and calls.

#### Unresolved family names — 10 names, 13 lines

| Token | Occurrences | Lines |
| --- | ---: | --- |
| `creative_zxr_bdl_fill` | 3 | 605, 638, 850 |
| `creative_zxr_bind_playback` | 1 | 877 |
| `creative_zxr_hold_reset` | 1 | 486 |
| `creative_zxr_monitor_sync` | 1 | 396 |
| `creative_zxr_prepare_capture` | 1 | 886 |
| `creative_zxr_prepare_wuh` | 1 | 880 |
| `creative_zxr_recover_capture` | 1 | 845 |
| `creative_zxr_release_dma` | 1 | 543 |
| `creative_zxr_stop_playback` | 1 | 425 |
| `creative_zxr_unbind_playback` | 2 | 400, 756 |

### 2.6 `cards/z/z_seq.c` — 5 token lines + 1 include

| Token | Class | Occurrences | Lines |
| --- | --- | ---: | --- |
| `zxr_bar2_init` | card-only lower | 1 | 20 |
| `creative_zxr_monitor_sync` | unresolved | 1 | 457 |
| `creative_zxr_prepare_capture` | unresolved | 1 | 607 |
| `creative_zxr_prepare_wuh` | unresolved | 1 | 831 |
| `creative_zxr_recover_capture` | unresolved | 1 | 982 |

## 3. R3 move list

Destination layout under `cards/z/zxr/`:

| Destination | Owns |
| --- | --- |
| `zxr_data.c` | ZxR pin/optical/sequence data, PCM/FX profiles, OutFX tables/defaults, descriptor row |
| `zxr.h` | ZxR-only macros and profile accessors/externs |
| `zxr_core.c` | ZxR Direct/ACM/RCA/line-in/jack/debugfs/capture helpers and controls |
| `zxr_pcm.c` | ZxR PCM profile, xcap mapping and optical helpers (definitions already here) |
| `zxr_fx.c` | ZxR speaker-delay helper and ZxR OutFX consumer bodies |
| `zxr_seq.c` | Existing ZxR sequence code; BAR2 table/helper |

### 3.1 `z_cards.c` → `zxr_data.c` (and accessor)

| Source (`HEAD`) | Symbol/object | Destination | Action |
| --- | --- | --- | --- |
| `z_cards.c:15–25` | `zxr_pincfgs[]` | `zxr_data.c` | move array |
| `z_cards.c:28` | `zxr_optical` | `zxr_data.c` | move object |
| `z_cards.c:55–78` | `zxr_seq_hw` | `zxr_data.c` | move object |
| `z_cards.c:30–32` | `Z_ZXR_Z_CAPS` | `zxr_data.c` | move macro with the ZxR row |
| `z_cards.c:96–109` | ZxR descriptor row | `zxr_data.c` | move row; `z_cards.c` must reach it by accessor/pointer, not by spelling `zxr_*` |

Moving the tables alone is not sufficient for a zero-token audit: the
descriptor row at 96–109 still names every object. R3 must move the ZxR row
too and expose it to the family table, for example as
`const struct z_card_desc zxr_card_desc` plus a `z_card_zxr()` accessor (or an
array-of-pointers card table). `Z_ZXR_Z_CAPS` cannot stay in `z_cards.c`
because line 98 would still be a hit.

### 3.2 `z.h` externs → `zxr.h`

| Source | Symbol | Destination | Action |
| --- | --- | --- | --- |
| `z.h:372` | `zxr_fx_profile` extern | `zxr/zxr.h` | move extern (definition already `zxr_fx.c:27`) |
| `z.h:373` | `zxr_pcm_profile` extern | `zxr/zxr.h` | move extern (definition already `zxr_pcm.c:288`) |
| `z_cards.c:99–100` | uses of both profiles | `zxr_data.c` row | disappears with the row move |

### 3.3 `z_fx.c` → `zxr_data.c` / `zxr_fx.c`

Data objects:

| Source | Symbol | Destination |
| --- | --- | --- |
| `z_fx.c:616–696` | `zxr_outfx_params[]` | `zxr_data.c` |
| `z_fx.c:699–701` | `zxr_eq_scout[]` | `zxr_data.c` |
| `z_fx.c:703` | `zxr_sv_modes[]` | `zxr_data.c` |
| `z_fx.c:705` | `zxr_spk_names[]` | `zxr_data.c` |
| `z_fx.c:706` | `zxr_spk_cfgs[]` | `zxr_data.c` |
| `z_fx.c:707–708` | speaker `static_assert`s | `zxr_data.c` with the arrays |
| `z_fx.c:713–724` | `zxr_eq_curves[][]` | `zxr_data.c` |
| `z_fx.c:725–728` | `zxr_eq_names[]` | `zxr_data.c` |
| `z_fx.c:729` | EQ `static_assert` | `zxr_data.c` with the arrays |
| `z_fx.c:731–745` | `zxr_outfx_ranges[]` | `zxr_data.c` |

Card functions:

| Source | Symbol | Destination | Action |
| --- | --- | --- | --- |
| `z_fx.c:887–901` | `zxr_spk_delay_val()` | `zxr_fx.c` | move function; call at 957 through card op |
| `z_fx.c:1228–1269` | `creative_zxr_spk_follow()` | `zxr_fx.c` | move body; name remains unresolved (R5) |

The family OutFX engine still reads the moved data by name at
`z_fx.c:762, 792–794, 858, 1094, 1158, 1273, 1276, 1278, 1280, 1285–1288,
1329, 1409, 1419, 1481–1483, 1557`. Moving only the tables leaves those lines
as hits. R3 must either add pointers/counts to `struct z_fx_profile` and read
`p->...`, or move the consuming OutFX functions to `zxr_fx.c`. The data-only
03i patch takes the first half only and therefore cannot reach zero.

### 3.4 `z_core.c` → `zxr.h` / `zxr_core.c`

Card macros (definitions at `z_core.c:19–45`):

```text
ZXR_DAC ZXR_ACM_PIN_DAC ZXR_REAR_DAC ZXR_FRONT_PIN ZXR_REAR_HP_PIN
ZXR_ACM_HP_PIN ZXR_CENTER_LFE_PIN ZXR_REAR_SURR_PIN ZXR_MIC_PIN
ZXR_DIRECT_DAC ZXR_DECODE_LOOP ZXR_ADC ZXR_WUH_PIN ZXR_PIN_SENSE_PRESENT
ZXR_JACK_PIN ZXR_JACK_SAMPLES ZXR_JACK_SAMPLE_US ZXR_JACK_SAMPLE_US_MAX
ZXR_JACK_CACHE_MS ZXR_HEADPHONE_PIN_ON ZXR_CAPTURE_ZERO_DB ZXR_CAPTURE_MAX
ZXR_MIC_BOOST_MAX
```

Move them to `zxr/zxr.h` and deduplicate against the card copies already in
`zxr_core.c:13–67`. `ZXR_DBPRO_CAD`, `ZXR_XCAP_OPTICAL_IN`, `ZXR_XCAP_LINE_IN`
are already in `zxr.h:19–21`. A macro move alone does not clear the use sites;
the functions/controls below must move or use accessors.

| Source (`HEAD`) | Symbol/region | Destination | Action |
| --- | --- | --- | --- |
| `z_core.c:52` | `zxr_direct_pin` decl | `zxr_core.c` | delete family decl; definition already `zxr_core.c:76` |
| `z_core.c:62–67` | ACM/RCA/Direct helper decls | `zxr_core.c`/`zxr_seq.c` | delete family decls; definitions already `zxr_seq.c:401, 426, 442, 464, 593, 674` |
| `z_core.c:78–81` | `zxr_line_in_mute_get/put` decls | `zxr_core.c` | delete decls; definitions already `zxr_core.c:524, 535` |
| `z_core.c:140–157` | `z_set_volume()` (DAC NIDs) | `zxr_core.c` | move helper or make DAC list profile data |
| `z_core.c:300–342` | jack sample/present helpers | `zxr_core.c` | move helpers |
| `z_core.c:387–469` | `creative_zxr_unbind/bind_playback()` bodies | `zxr_core.c` (optional) | public API names stay unresolved (R5); their direct `zxr_*` helper calls must go through card ops |
| `z_core.c:679–785` | `z_dbg_state_show()` | `zxr_core.c` | move card-specific debugfs state dump |
| `z_core.c:793–843` | `z_dbg_jack_show()` | `zxr_core.c` | move card-specific jack dump |
| `z_core.c:865–870` | `zxr_direct_available()` definition | `zxr_core.c` | move definition; uses at 917/947 via op/profile |
| `z_core.c:1105–1112` | `zxr_headphone_jack` control | `zxr_core.c` | move control object (already referenced at `zxr_core.c:394`) |
| `z_core.c:1251–1384` | mic boost/capture control helpers | `zxr_core.c` | move card limit/control helpers or add profile limits |
| `z_core.c:1443–1448` | Rear RCA In Mute control entry | `zxr_core.c` | move entry; callbacks already card-local (`zxr_core.c:524, 535`) |

### 3.5 `z_pcm.c` → `zxr.h` / `zxr_pcm.c`

| Source (`HEAD`) | Symbol/region | Destination | Action |
| --- | --- | --- | --- |
| `z_pcm.c:47–59` | `z_pcm_xcap_idx_for_device()` xcap mapping | `zxr_pcm.c` | move card mapping or add xcap-index callback to the PCM profile |
| `z_pcm.c:131–133` | optical helper decls | `zxr_pcm.c` | delete family decls; definitions already `zxr_pcm.c:10, 181, 191` |
| `z_pcm.c:347, 675, 751, 791, 874` | optical helper calls | `zxr_pcm.c` via card ops | replace direct calls; no family `zxr_*` spelling |
| `z_pcm.c:1059` | `#include "zxr/zxr_pcm.c"` | `z_family.c` include order | remove (see §4) |

The `ZXR_XCAP_*`/`ZXR_LINE_IN_PCM` macros already live in `zxr.h:19–23`;
once the mapping at 47–59 is card-owned, the three family hits disappear.

### 3.6 `z_seq.c` → `zxr_core.c` / `zxr_seq.c`

| Source (`HEAD`) | Symbol | Destination | Action |
| --- | --- | --- | --- |
| `z_seq.c:20–34` | `zxr_bar2_init()` | `zxr_core.c` (or `zxr_seq.c`) | move definition; card `zxr_seq.c:236` already calls it |
| `z_seq.c:1219` | `#include "zxr/zxr_seq.c"` | `z_family.c` include order | remove (see §4) |

## 4. The two direct includes to remove

Exactly these two audit hits:

```text
cards/z/z_pcm.c:1059:#include "zxr/zxr_pcm.c"
cards/z/z_seq.c:1219:#include "zxr/zxr_seq.c"
```

R3 must remove both lines and let `cards/z/z_family.c` own the card include
order. Ordering constraints:

- `zxr_seq.c` currently relies on definitions from `z_seq.c` (which
  `zxr_core.c` includes at line 282). After removing the include from
  `z_seq.c`, add `zxr_seq.c` after the family sequence code in
  `z_family.c`/`zxr_core.c` and add the needed forward declarations for
  `zxr_bar2_init`.
- `zxr_pcm.c` is currently in `pcm.o` because `cards/common/pcm.c` includes
  `z_pcm.c`. It uses static `cards/common/pcm.c` helpers
  (`creative_xcap_*`, `creative_pcm_*`). Moving the include to `z_family.c`
  would move it into `creative_core.o` and lose those statics. R3 must first
  expose those helpers (or add card accessors) before the include can move.
  Removing the line without that rearrangement will not build.

## 5. Unresolved family names (the 29 lines)

These are **not** card-only data and must not be moved into `zxr_data.c` as if
they were. They are public `creative_zxr_*` API used by family code and by
`cards/common/pcm.c` / `cards/ae/ae_fx.c`. R3's data/function move cannot
remove them.

| Symbol | Definition | Other Z-family call/use sites |
| --- | --- | --- |
| `creative_zxr_unbind_playback` | `z_core.c:387` | `z_core.c:422, 461, 1002`; `z_pcm.c:400, 756` |
| `creative_zxr_bind_playback` | `z_core.c:411` | `z_pcm.c:877` |
| `creative_zxr_stop_playback` | `z_pcm.c:425` | `z_core.c:998, 1034`; `z_fx.c:1394, 1466, 1529` |
| `creative_zxr_recover_capture` | `z_seq.c:982` | `z_core.c:1150`; `z_pcm.c:845` |
| `creative_zxr_bdl_fill` | `z_pcm.c:605` | `z_pcm.c:638, 850`; also `cards/common/pcm.c:3183, 3355` |
| `creative_zxr_prepare_wuh` | `z_seq.c:831` | `z_pcm.c:880` |
| `creative_zxr_prepare_capture` | `z_seq.c:607` | `z_pcm.c:886` |
| `creative_zxr_monitor_sync` | `z_seq.c:457` | `z_pcm.c:396` |
| `creative_zxr_spk_follow` | `z_fx.c:1228` | `cards/ae/ae_fx.c:1565` |
| `creative_zxr_release_dma` | `z_pcm.c:543` | `cards/z/zxr/zxr_core.c:598` |
| `creative_zxr_hold_reset` | `cards/z/zxr/zxr_core.c:588` | `z_pcm.c:486` |

Declarations are in `cards/common/creative.h:577–593, 799`. To close these 29
lines, either:

1. rename the 11 functions (and all callers/declarations) to the family spelling
   (`creative_z_*`), or
2. add an explicit `creative_zxr_` exemption to `tests/z-family-names.sh` with
   the same rationale as `chip->zxr.*`.

Until one of those lands, the audit cannot report PASS.

## 6. Expected result after R3

R3 has three separate outputs; do not conflate them:

| State | token | include | total | audit |
| --- | ---: | ---: | ---: | --- |
| `HEAD` 71e446d (R1 applied) | 181 | 2 | 183 | FAIL |
| R3 data-only (the 03i scope) | 163 | 2 | 165 | FAIL |
| R3 card-only move + both includes removed | 29 | 0 | 29 | FAIL |
| R3 gate incl. unresolved-name closure (rename or exemption) | 0 | 0 | 0 | **PASS** |

The requested **0 tokens + 0 includes** is the last row. It is reached only when
the R3 gate includes the R5 decision for the 29 `creative_zxr_*` lines; the
card-only move alone cannot reach zero. After the full gate:

```text
Files checked: 9; all clean
RESULT: PASS
```

That is 9/9 clean, 0 `[FAIL] token`, 0 `[FAIL] include`. The `cards/z/zxr/`
folder still contains `zxr_*`/`ZXR_*` names, but it is card code and is not
scanned.

If R3 is declared complete on the move-only checkpoint, the correct expected
result is **29 token lines, 0 include lines, FAIL** — not zero.

## 7. Constraints

- No driver source edits were made for this audit; it is documentation only.
- No build, module load, hardware or QEMU was used.
- All line numbers are from the clean `71e446d` archive, not from the
  uncommitted worktree.
