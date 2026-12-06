# Z-family naming and ownership cleanup

The Z-family naming cleanup is complete: the family files no longer carry
card-only `zxr_`/`ZXR_` tokens, and `tests/z-family-names.sh` is **PASS, 0**
at `4385c88` and at HEAD. This document records the rules, the ownership map and
the historical audit movement. C6c+C8b have landed and passed the ZxR gate;
the remaining work is C8c and hardware S1, not renaming.

## Rules

1. `cards/z/z_*.c`, `cards/z/z.h`, `cards/z/z/z_*.c`: no `zxr_`/`ZXR_`
   symbols, except `chip->zxr.*` (ZxR state).
2. Family concepts use `z_*` / `Z_*`.
3. ZxR-only tables/values go to `cards/z/zxr/` and stay `zxr_*`/`ZXR_*`.
4. ZxR-only functions are reached through the card profile/ops, not by a
   family file calling a `zxr_*` symbol.
5. Keep `chip->zxr.*` for the 15 ZxR-only state fields; it is card state,
   not a family API.

## Audit state

Run from the repo root:

```sh
tests/z-family-names.sh ; echo "exit=$?"
```

This is source-only: no build, module load, hardware or QEMU. The audit
counts offending *lines* (`token` and `include`), not occurrences.

### HEAD `20ed74a` / R3 source `4385c88` — PASS 0 (current)

The R3 remainder landed as `4385c88` (`z: finish family ownership; naming
audit PASS 0 (R3 remainder)`), tree
`9599c60d6dfccf5b34c8398c72402d0fd740e71b`. At that commit the audit is
9/9 clean. HEAD adds C6c+C8b (`69d2b92`, 14 files, `+512 / -202`), including
`cards/z/z_bringup.c`; the audit remains **PASS, 0**, now 10/10 files.
Observed at HEAD:

```text
Files checked: 10; all clean
RESULT: PASS
exit=0
```

That is ten family files checked, ten clean, **0 offending lines**. `69d2b92`
is source, not a rename change; it builds with 0 warnings and passed the
ZxR hardware gate (296 PASS / 74 controls, `ae9-reload` rc 0). The R3 build
identity at `4385c88` is `EF66362EC39D2EBEEA16A0A`; the current live module
is the C6c+C8b build `2225EF9B95AD76B3D3075A1`.

The R3 tree was verified from a clean `git archive` export of `4385c88`:
clean `make -j4` rc 0, `snd-hda-codec-creative.ko` `9,235,032` bytes,
srcversion `EF66362EC39D2EBEEA16A0A`. The R3-time live module reported the
same srcversion, and the live ZxR exposes **74** `scontrols` with PCM map
0 duplex, 1 Direct playback, 2 WUH capture, 3 optical-in capture, 4
optical-out playback, 5 passthrough playback, 6 rear-RCA capture
(`03l-r3-verified.md` §5). The full hardware acceptance was not rerun
on that build; see [READINESS.md](READINESS.md) §0 and §6 for the
scope boundary. R5 had already landed as `642498d`; the R3 remainder is what
took the audit **136 → PASS 0**, not a new rename pass.

### `b0b9ac7` — before R1/R2 (history)

At `b0b9ac7` the audit reports **FAIL**:

```text
Files checked: 9; clean: 2; offending lines: 1364
RESULT: FAIL
```

That is 1,362 token lines plus 2 direct-include lines. Per file:

| File | `zxr_`/`ZXR_` token lines | direct includes | total |
| --- | ---: | ---: | ---: |
| `cards/z/z_fx.c` | 570 | 0 | 570 |
| `cards/z/z_core.c` | 314 | 0 | 314 |
| `cards/z/z_pcm.c` | 212 | 1 | 213 |
| `cards/z/z_seq.c` | 176 | 1 | 177 |
| `cards/z/z.h` | 56 | 0 | 56 |
| `cards/z/z/z_route.c` | 25 | 0 | 25 |
| `cards/z/z_cards.c` | 9 | 0 | 9 |
| **total** | **1,362** | **2** | **1,364** |

`cards/z/z_dsp.c` and `cards/z/z_family.c` are clean. The two direct
includes are:

```text
cards/z/z_pcm.c:1059:#include "zxr/zxr_pcm.c"
cards/z/z_seq.c:1219:#include "zxr/zxr_seq.c"
```

Scanned set: `cards/z/z_*.c`, `cards/z/z.h`, `cards/z/z/z_*.c` (9 files).
`cards/z/z/z.c` and `cards/z/zse/zse.c` do not match `z_*.c` and are not
scanned; both are clean (0 hits) at every revision below.

### `b358a62` — R2 applied (report basis)

R2 landed as `b358a62` (`z: rename family zxr_* functions/types to z_*`).
At `b358a62` the audit reports **FAIL**, exit 1:

```text
Files checked: 9; clean: 2; offending lines: 688
RESULT: FAIL
```

That is **686 token lines + 2 include lines**. Per file:

| File | token lines | includes | total | lines with `ZXR_*` | lines with lowercase `zxr_` |
| --- | ---: | ---: | ---: | ---: | ---: |
| `cards/z/z_fx.c` | 381 | 0 | 381 | 349 | 44 |
| `cards/z/z_core.c` | 132 | 0 | 132 | 103 | 30 |
| `cards/z/z_pcm.c` | 109 | 1 | 110 | 89 | 21 |
| `cards/z/z.h` | 41 | 0 | 41 | 39 | 2 |
| `cards/z/z_cards.c` | 9 | 0 | 9 | 2 | 7 |
| `cards/z/z/z_route.c` | 7 | 0 | 7 | 7 | 0 |
| `cards/z/z_seq.c` | 7 | 1 | 8 | 2 | 5 |
| **total** | **686** | **2** | **688** | **591** | **109** |

The two include lines are still:

```text
cards/z/z_pcm.c:1059:#include "zxr/zxr_pcm.c"
cards/z/z_seq.c:1219:#include "zxr/zxr_seq.c"
```

`cards/z/z_dsp.c` and `cards/z/z_family.c` are clean. `z/z_route.c` is
also clean of lowercase names; its 7 lines are family `ZXR_*` macros (R1).

Classification of the 686 token lines (line categories are disjoint after
R1, but overlap before it):

- **523** lines carry at least one family `ZXR_*` name that R1 renames.
  Eighteen of those also carry a card-only name and therefore survive R1.
- After R1: **181** token lines = 72 card-only uppercase + 80 card-only
  lowercase + 29 `creative_zxr_*`. The three groups do not overlap.
- R3 data (`6fb1b2b`) moves 18 lowercase/data lines and leaves **165**
  offending lines: 72 card-only uppercase + 62 card-only lowercase + 29
  `creative_zxr_*` + 2 includes.
- R5 (`642498d`) removes the 29 `creative_zxr_*` family API lines and
  leaves **136** (134 token + 2 include).
- The R3 remainder (`4385c88`) clears the remaining 136: **PASS, 0**,
  9/9 files clean.

## Accepted exceptions

The audit passes a family file only when every hit falls into one of these:

- `chip->zxr.*`: ZxR card state (the 15 fields of `struct zxr_state` in
  `cards/z/zxr/zxr.h`). The scanner removes `chip->zxr.` before matching
  `zxr_`/`ZXR_`, and still reports any other hit on the same line.
- Comments: `//` and `/* ... */` are stripped first, so prose such as
  "`ZXR_*` stays card-local" is not a hit. Tokens inside strings are not
  exempt.
- `cards/z/zxr/`: card code is not scanned and keeps `zxr_*`/`ZXR_*`.
- Include order: `cards/z/z_family.c` is the unity-build include-order file
  and may include card `.c` files directly (`allow_include=1`). It currently
  carries `#include "zxr/zxr_core.c"`. The other family files may not.

`creative_zxr_*` is **not** exempt by prefix. R5 renamed the family-facing
API to `z_*`; the two remaining identifiers (`creative_zxr_pcm_init`,
`creative_zxr_optical_shutdown`) are card-local in `cards/z/zxr/` and
`cards/common/creative.h`, outside the scanned set. A `creative_zxr_`
token in a family file still fails.

`#include` paths are checked separately; an allowed include is not also
counted as a token hit.

## A. Family-shared symbols to rename

| Current | Target | Notes |
| --- | --- | --- |
| `enum zxr_output`, `ZXR_HEADPHONES/SPEAKERS/DIRECT` | `enum z_output`, `Z_OUTPUT_*` | family output state |
| `enum zxr_speaker_cfg`, `ZXR_SPK_*` | `enum z_speaker_cfg`, `Z_SPK_*` | family speaker config |
| `enum zxr_pcm_path`, `ZXR_PCM_*` | `enum z_pcm_path`, `Z_PCM_*` | family PCM paths |
| `enum zxr_dsp_playback_ref` | `enum z_dsp_playback_ref` | family DSP ref |
| `enum zxr_infx_control`, `ZXR_INFX_*` | `enum z_infx_control`, `Z_INFX_*` | family InFX |
| `struct zxr_infx_state` | `struct z_infx_state` | family InFX state |
| `struct zxr_retained_dma` | `struct z_retained_dma` | family PCM DMA |
| `struct zxr_outfx` | `struct z_outfx` | family OutFX state |
| `zxr_read/write/chip_verb/scp/stream/effect_scp/...` | `z_*` | family transport/sequence helpers |
| `zxr_pcm_*`, `zxr_outfx_*`, `zxr_infx_*`, `zxr_eq_*` (family functions) | `z_*` | family engine |
| `ZXR_MAIN_CAD`, `ZXR_WUH_ADC`, `ZXR_CAPTURE_TAG` | `Z_MAIN_CAD`, `Z_WUH_ADC`, `Z_CAPTURE_TAG` | family constants |

Do not rename identifiers that are already card-only (DBpro, 600 ohm,
Direct, line-in, ZxR pincfg/optical/profile data).

## B. ZxR-only data/functions to move to `cards/z/zxr/`

| Current location | Symbol/data | Destination |
| --- | --- | --- |
| `z_cards.c` | `zxr_pincfgs[]`, `zxr_optical`, `zxr_seq_hw`, `zxr_pcm_profile`, `zxr_fx_profile`, `ZXR_Z_CAPS` | `zxr/zxr_data.c` |
| `z_fx.c` | `zxr_outfx_params[]`, `zxr_outfx_ranges[]`, `zxr_eq_curves[]`, `zxr_eq_scout[]`, `zxr_eq_names[]`, `zxr_sv_modes[]`, `zxr_spk_names[]`, `zxr_spk_cfgs[]`, `zxr_spk_delay_val()`, `creative_zxr_spk_follow()` | `zxr/zxr_data.c`/`zxr_fx.c` |
| `z_core.c` | `zxr_direct_*`, ACM/RCA/600-ohm/line-in helpers, `zxr_headphone_jack`, and the card pin/DAC/jack/capture `ZXR_*` macros | `zxr/zxr_core.c`/`zxr/zxr.h` |
| `z_pcm.c` | `zxr_optical_available/setup/error_locked`; the card xcap/line-in `ZXR_*` indices | `zxr/zxr_pcm.c`/`zxr/zxr.h` |
| `z_seq.c` | `zxr_bar2_init` (ZxR BAR2 table) | `zxr/zxr_seq.c` |
| `z.h` | `zxr_pcm_profile`/`zxr_fx_profile` externs and ZxR-only non-family macros | `zxr/zxr.h` |

The family files keep only the descriptor pointer/ops hooks; the data lives
in the card folder. This ownership map is now applied: the data half is
`6fb1b2b`, and the function/helper/descriptor/include remainder is
`4385c88`. `z_cards.c` now carries only `Z_CARD_ROW_ZXR,`; the row fields
and the card macros live in `cards/z/zxr/zxr.h`.

## C. Keep as-is

- `chip->zxr.*` (15 ZxR-only state fields).
- `zxr_*`/`ZXR_*` inside `cards/z/zxr/` (card code).
- Comments that mention `zxr_*`/`ZXR_*`.
- The direct card include in `cards/z/z_family.c` (include-order file).
- The descriptor `.z` pointer and `z_card()` API.
- `creative_zxr_pcm_init`/`creative_zxr_optical_shutdown` (card-local,
  unscanned); the family-facing `creative_zxr_*` API was R5's rename.

## Implementation order

R2 landed first as `b358a62`; R1 then landed as `71e446d`, taking the audit
from 688 to 183. The R3 data half landed as `6fb1b2b`, taking it to **165**.
R5 then landed as `642498d` (+ `5f73811` for common/AE call sites), taking it
to **136**. The R3 **remainder** (function/helper move, descriptor row and
include-order) landed as `4385c88`, taking it to **PASS, 0**. Each step was
its own commit; none was a behavior change. The rename stream is complete;
the remaining Z-family work is card bring-up (C6c/C8b/C8c) and hardware S1,
not naming.

### R1 — family `ZXR_*` macros/enums/types → `Z_*` (applied after this basis as `71e446d`)

Driver files:

```text
cards/z/z.h
cards/z/z_core.c
cards/z/z_seq.c
cards/z/z_pcm.c
cards/z/z_fx.c
cards/z/z/z_route.c
```

Call sites (not scanned, must still build):

```text
cards/z/zxr/zxr.h
cards/z/zxr/zxr_core.c
cards/z/zxr/zxr_fx.c
cards/z/zxr/zxr_pcm.c
cards/z/zxr/zxr_seq.c
```

Work list on the current `b358a62` tree:

| File | distinct family `ZXR_*` names | token lines carrying one |
| --- | ---: | ---: |
| `cards/z/z_fx.c` | 85 | 344 |
| `cards/z/z_core.c` | 8 | 45 |
| `cards/z/z_pcm.c` | 17 | 86 |
| `cards/z/z.h` | 37 | 39 |
| `cards/z/z/z_route.c` | 3 | 7 |
| `cards/z/z_seq.c` | 2 | 2 |
| `cards/z/z_cards.c` | 0 | 0 |
| **total** | **152** | **523** |

Audit after R1 (observed at `71e446d`): **FAIL, 183 offending lines** =
181 token + 2 include:

| File | token | include | total |
| --- | ---: | ---: | ---: |
| `cards/z/z_core.c` | 91 | 0 | 91 |
| `cards/z/z_fx.c` | 50 | 0 | 50 |
| `cards/z/z_pcm.c` | 24 | 1 | 25 |
| `cards/z/z_cards.c` | 9 | 0 | 9 |
| `cards/z/z_seq.c` | 5 | 1 | 6 |
| `cards/z/z.h` | 2 | 0 | 2 |
| **total** | **181** | **2** | **183** |

Family `ZXR_*` names are gone, but 72 card-only `ZXR_*` lines, 80
card-only lowercase lines (R3) and the two direct includes remain.
`z_dsp.c`, `z_family.c` and `z/z_route.c` are clean.

Card-only uppercase that R1 keeps and R3 must move (28 distinct names,
72 lines):

```text
z_core.c  ZXR_DAC ZXR_ACM_PIN_DAC ZXR_REAR_DAC ZXR_FRONT_PIN
          ZXR_REAR_HP_PIN ZXR_ACM_HP_PIN ZXR_CENTER_LFE_PIN
          ZXR_REAR_SURR_PIN ZXR_MIC_PIN ZXR_DIRECT_DAC ZXR_DECODE_LOOP
          ZXR_ADC ZXR_WUH_PIN ZXR_PIN_SENSE_PRESENT ZXR_JACK_PIN
          ZXR_JACK_SAMPLES ZXR_JACK_SAMPLE_US ZXR_JACK_SAMPLE_US_MAX
          ZXR_JACK_CACHE_MS ZXR_HEADPHONE_PIN_ON ZXR_CAPTURE_ZERO_DB
          ZXR_CAPTURE_MAX ZXR_MIC_BOOST_MAX ZXR_DBPRO_CAD
          ZXR_XCAP_OPTICAL_IN ZXR_XCAP_LINE_IN
z_fx.c    ZXR_ADC ZXR_FRONT_PIN ZXR_ACM_HP_PIN
z_pcm.c   ZXR_XCAP_OPTICAL_IN ZXR_LINE_IN_PCM ZXR_XCAP_LINE_IN
z_cards.c ZXR_Z_CAPS
```

The pre-R2 R1 patch (`01n-r1-rebased.md`) does not apply to `b358a62`: on
a clean archive, `git apply --check` fails for all 11 files it touches.
`01o-r1-remaining.md` was the remaining R1 rebased over R2; it reports
`git apply --check` exit 0 on `b358a62` and measures **183** offending
lines (181 token + 2 include), matching the forecast above. It landed after
this basis as `71e446d`; a run at that commit reports 183.

### R2 — family `zxr_*` functions/types → `z_*` (applied `b358a62`)

Driver files (same six):

```text
cards/z/z.h
cards/z/z_core.c
cards/z/z_seq.c
cards/z/z_pcm.c
cards/z/z_fx.c
cards/z/z/z_route.c
```

Call sites:

```text
cards/z/zxr/zxr.h
cards/z/zxr/zxr_core.c
cards/z/zxr/zxr_fx.c
cards/z/zxr/zxr_pcm.c
cards/z/zxr/zxr_seq.c
creative_core.c        # z_debugfs_init forward declaration/call
```

Keep card-only names: `chip->zxr.*`, `zxr_direct_*`, `zxr_line_in_*`, the
600-ohm/ACM/RCA helpers, `zxr_optical_*`, `zxr_bar2_init`,
`zxr_spk_delay_val`, `zxr_headphone_jack`, and the ZxR profile/data tables
listed in §B. `creative_zxr_*` is a separate naming pass (R5).

Applied result (`b358a62`): 200 identifiers / 939 lines renamed in 12
files; the audit moved from 1,364 to **688** offending lines (686 token +
2 include). Family `zxr_*` functions/types are gone; `z/z_route.c` joined
`z_dsp.c`/`z_family.c` as clean. The remaining 688 are R1 uppercase
(523 lines carry a family `ZXR_*`), R3 card-only data (152 lines after
R1), and 29 `creative_zxr_*` lines. `02m-r2-rename.md` is the pre-image
proposal; the commit is the authority.

### `6fb1b2b` — R3 data applied

R3's **data half** landed as `6fb1b2b` (`z: move ZxR data to
cards/z/zxr/zxr_data.c (R3 data)`). It moves the ZxR pincfg/optical/seq_hw,
PCM/InFX/OutFX profiles, EQ/scout/speaker tables and the Rear RCA control
into `cards/z/zxr/zxr_data.c`; `zxr_fx.c` is deleted. The family descriptor
keeps its pointer/ops entries, so the trigger-array/callback behaviour is
unchanged. The commit message records 74 controls, 293 acceptance PASS and
PipeWire sinks OK; that run was not independently reproduced at that commit.
A later independent run at `1fee56e` measured **295 PASS / 0 FAIL / 14 SKIP**
(module srcversion `003B23E9…`, before the R3 remainder); the full suite was
not rerun on the `EF66362E…` R3-remainder build. See
[READINESS.md](READINESS.md) §0.

The audit moves **183 → 165**: `z_cards.c` 9 → 6, `z_core.c` 91 → 89,
`z_fx.c` 50 → 37; `z_pcm.c`, `z_seq.c`, `z.h` and the two direct includes
are unchanged. Breakdown at `6fb1b2b`:

```text
Files checked: 9; clean: 3; offending lines: 165
RESULT: FAIL
```

| File | card-only upper | card-only lower | `creative_zxr_*` | include | total |
| --- | ---: | ---: | ---: | ---: | ---: |
| `cards/z/z.h` | 0 | 2 | 0 | 0 | 2 |
| `cards/z/z_cards.c` | 2 | 4 | 0 | 0 | 6 |
| `cards/z/z_core.c` | 61 | 20 | 8 | 0 | 89 |
| `cards/z/z_fx.c` | 6 | 27 | 4 | 0 | 37 |
| `cards/z/z_pcm.c` | 3 | 8 | 13 | 1 | 25 |
| `cards/z/z_seq.c` | 0 | 1 | 4 | 1 | 6 |
| **total** | **72** | **62** | **29** | **2** | **165** |

At `6fb1b2b`, the remaining card-only lines were the R3 **function half**:
the Direct/ACM/RCA/line-in/headphone-jack helpers and pin/DAC/jack/capture
macros in `z_core.c`; the OutFX/EQ/scout/speaker data and
`zxr_spk_delay_val` in `z_fx.c`; the optical helpers and xcap/line-in
indices in `z_pcm.c`; `zxr_bar2_init` in `z_seq.c`; `Z_ZXR_Z_CAPS` and the
descriptor pointers in `z_cards.c`; the profile externs in `z.h`; and the
two `zxr_pcm.c`/`zxr_seq.c` includes. The 29 `creative_zxr_*` lines are
R5, not R3.

### R3 — move ZxR-only data/functions to `cards/z/zxr/`

Family files:

```text
cards/z/z_cards.c
cards/z/z_core.c
cards/z/z_fx.c
cards/z/z_pcm.c
cards/z/z_seq.c
cards/z/z.h
cards/z/z_family.c
```

Card files (move/create):

```text
cards/z/zxr/zxr_data.c
cards/z/zxr/zxr_fx.c
cards/z/zxr/zxr_core.c
cards/z/zxr/zxr_pcm.c
cards/z/zxr/zxr_seq.c
cards/z/zxr/zxr.h
```

Descriptor pointers/ops are updated in the same step. R3 must also remove
the two direct includes from `z_pcm.c`/`z_seq.c` and let `z_family.c` carry
the card include order; moving the data without moving the includes leaves
those 2 `[FAIL] include` lines.

Work list after R1 (152 token lines):

| File | lowercase card symbols | distinct | card-only `ZXR_*` lines | lowercase lines |
| --- | --- | ---: | ---: | ---: |
| `cards/z/z_fx.c` | `zxr_outfx_params`, `zxr_outfx_ranges`, `zxr_eq_curves`, `zxr_eq_scout`, `zxr_eq_names`, `zxr_sv_modes`, `zxr_spk_names`, `zxr_spk_cfgs`, `zxr_spk_delay_val` | 9 | 6 | 40 |
| `cards/z/z_core.c` | `zxr_direct_pin`, `zxr_direct_available`, `zxr_direct_clock`, `zxr_direct_route`, `zxr_select_acm_hp`, `zxr_select_rca`, `zxr_enable_acm_hp_pins`, `zxr_enable_rca_pins`, `zxr_line_in_mute_get/put`, `zxr_headphone_jack` | 11 | 61 | 22 |
| `cards/z/z_pcm.c` | `zxr_optical_available`, `zxr_optical_setup`, `zxr_optical_error_locked` | 3 | 3 | 8 |
| `cards/z/z_cards.c` | `zxr_pincfgs`, `zxr_optical`, `zxr_seq_hw`, `zxr_fx_profile`, `zxr_pcm_profile` | 5 | 2 | 7 |
| `cards/z/z_seq.c` | `zxr_bar2_init` | 1 | 0 | 1 |
| `cards/z/z.h` | `zxr_pcm_profile`, `zxr_fx_profile` externs | 2 | 0 | 2 |
| **total** | | **31** | **72** | **80** |

Historical forecast for R3 without R5: **FAIL, 29 offending lines** (token
only; no includes). R5 removed these lines before the remainder landed:

| File | remaining `creative_zxr_*` lines |
| --- | ---: |
| `cards/z/z_pcm.c` | 13 |
| `cards/z/z_core.c` | 8 |
| `cards/z/z_fx.c` | 4 |
| `cards/z/z_seq.c` | 4 |
| **total** | **29** |

R3 data alone could not reach `PASS`. The 29 lines were the family API
`creative_zxr_unbind_playback`, `creative_zxr_bind_playback`,
`creative_zxr_stop_playback`, `creative_zxr_recover_capture`,
`creative_zxr_bdl_fill`, `creative_zxr_prepare_wuh`,
`creative_zxr_prepare_capture`, `creative_zxr_monitor_sync`,
`creative_zxr_spk_follow`, `creative_zxr_release_dma`,
`creative_zxr_hold_reset`; R3 moves data but does not rename this API.

The data half of this list is applied as `6fb1b2b`; the table above is the
pre-move state. The function half landed as `4385c88`: the family code now
reaches the card helpers (`zxr_direct_*`, ACM/RCA, line-in, optical, BAR2)
through generic hooks (`z_set_volume`, `z_select_direct_output`,
`z_pin_hw`, the PCM optical/xcap hooks and `z_outfx_tables`), and
`zxr_bar2_init` moved to `zxr_seq.c`.

The R3 data commit left **165** (163 token + 2 include), not 29; the
pre-R1 `03i` measurement of **572** is history. The include-order move was
completed by the R3 remainder: `z_family.c` is now the single owner of the
unity-build order, both direct includes are gone, and the common-PCM
helpers (`creative_pcm_track`, `creative_spdif_verb`,
`creative_spdif_out_verb`, `creative_opt_iec958_new`) plus
`struct creative_xcap` were exported through `cards/common/creative.h`.
The forecast of 29 was superseded by the actual remainder result:
**PASS, 0** at `4385c88`. The 165/136 numbers are the data-half/R5
intermediate states, not the current audit.

### R4 — final gate

Build, ZxR acceptance and the audit. A clean `tests/z-family-names.sh`
(9/9 files at `4385c88`; 10/10 after `z_bringup.c`) required the R3
function/include remainder: R5 (`642498d`) left **136** (134 token + 2
include), and the R3 remainder (`4385c88`) cleared it to **PASS, 0**.
That PASS is observed at `4385c88` and at HEAD, not a forecast. The clean archive build at `4385c88` is rc 0 with
srcversion `EF66362EC39D2EBEEA16A0A`, and the R3-time live module matched
that srcversion. The current live module is the C6c+C8b build
`2225EF9B…`, which passed the ZxR gate at 296 PASS / 74 controls. R5 is
naming-only and does not replace R3; a full acceptance run on the R3
`EF66362E…` build itself is still outstanding.

### R5 — `creative_zxr_*` family API naming (`04n-r5-creative-zxr.md`)

There are 18 live `creative_zxr_*` identifiers plus two stale file-name
comments. R5 renames the 16 family-facing functions to `z_*` across
`cards/common/creative.h`, `cards/common/pcm.c`, `cards/ae/ae_fx.c`,
`creative_core.c`, the family `cards/z/` files and `cards/z/zxr/*`. The
two card-only functions stay in `cards/z/zxr/`: `creative_zxr_pcm_init`
(the `.pcm_init` ops hook) and `creative_zxr_optical_shutdown` (called only
from `zxr_core.c`). The public monitor wrapper becomes
`z_monitor_sync_pcm`, because `z_monitor_sync` is already the static helper
in `z_seq.c`.

The 29 audited lines come from 11 of the 16 family functions; the other
five (`dbpro_ready`, `wake_dbpro_node`, `line_in_prepare/restore`,
`xcap_desc`) are called only from `cards/common/pcm.c`, so they are
renamed for API consistency but do not change the audit count. The two
stale comments (`creative_zxr_core.c`, `creative_zxr_infx.c`) are fixed to
`zxr_core.c`/`zxr_data.c`; comments are not hits. No prefix exemption is
added to `tests/z-family-names.sh`: a `creative_zxr_` hit in a family file
is still a failure.

R5 landed as `642498d`. At that commit the audit was **FAIL, 136** = 134
token + 2 include; `PASS` still needed the full R3 remainder. This was a
naming-only pass; no card behavior changes. See
`01s-audit-after-r5.md` for the measured per-file split. The R3 remainder
(`4385c88`) subsequently took the audit to **PASS, 0**; the 136 is
historical, not the current state.

## How to run

```sh
cd /home/darknik/work/zxr-final
tests/z-family-names.sh ; echo "exit=$?"
```

- Exit 0: `RESULT: PASS` — every family file clean.
- Exit 1: `RESULT: FAIL` — one `[FAIL] token|include file:line:text`
  per offending line. The list can be fed directly to the R1/R3/R5
  workstreams; `token` and `include` are the two hit kinds.

At commit `b358a62` (R2 applied): **FAIL**, exit 1, **688**
offending lines (686 token + 2 include). Observed intermediate results:
**183** after R1 (`71e446d`, 181 token + 2 include), **165** after the
R3 data move (`6fb1b2b`, 163 token + 2 include), **136** after R5
(`642498d`, 134 token + 2 include), and **PASS, 0** after the R3
remainder (`4385c88`, 9/9 files clean, rc 0). Those intermediate results
are history, not regressions.

The current source basis is HEAD `69d2b92` (later HEAD commits are
docs/tests-only): R3 remainder `4385c88` plus C6c+C8b. The naming audit is **PASS, 0**
(10/10 files) and no rename commit is outstanding. C6c+C8b build clean and
passed the ZxR gate (296 PASS / 74 controls); no Z SE hardware S1 has run.
C8c and S1 remain. See [READINESS.md](READINESS.md) §4.
