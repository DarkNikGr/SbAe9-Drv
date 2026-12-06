# Z-family naming and ownership cleanup

The Z family files still carry many `zxr_`/`ZXR_` names that are either
family-wide concepts or ZxR-only data. This is the cleanup map.

## Rules

1. `cards/z/z_*.c`, `cards/z/z.h`, `cards/z/z/z_*.c`: no `zxr_`/`ZXR_`
   symbols, except `chip->zxr.*` (ZxR state).
2. Family concepts use `z_*` / `Z_*`.
3. ZxR-only tables/values go to `cards/z/zxr/` and stay `zxr_*`/`ZXR_*`.
4. ZxR-only functions are reached through the card profile/ops, not by a
   family file calling a `zxr_*` symbol.
5. Keep `chip->zxr.*` for the 15 ZxR-only state fields; it is card state,
   not a family API.

## Audit baseline (`b0b9ac7`)

Run from the repo root:

```sh
tests/z-family-names.sh ; echo "exit=$?"
```

This is source-only: no build, module load, hardware or QEMU. At `b0b9ac7`
the audit reports **FAIL**:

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
scanned; both are currently clean (0 hits).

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
| `z_cards.c` | `zxr_pincfgs[]`, `zxr_optical`, `zxr_seq_hw`, `zxr_pcm_profile`, `zxr_fx_profile` | `zxr/zxr_data.c` |
| `z_fx.c` | ZxR-only EQ/scout/outfx defaults, 220 us profile, speaker layout | `zxr/zxr_fx.c` |
| `z_seq.c`/`z_core.c` | `zxr_direct_*`, DBpro/600 ohm/line-in helpers | `zxr/zxr_core.c`/`zxr_seq.c` |
| `z.h` | ZxR-only enums/macros that are not family-wide | `zxr/zxr.h` |

The family files keep only the descriptor pointer/ops hooks; the data lives
in the card folder.

## C. Keep as-is

- `chip->zxr.*` (15 ZxR-only state fields).
- `zxr_*`/`ZXR_*` inside `cards/z/zxr/` (card code).
- Comments that mention `zxr_*`/`ZXR_*`.
- The direct card include in `cards/z/z_family.c` (include-order file).
- The descriptor `.z` pointer and `z_card()` API.

## Implementation order

Each step is its own commit; no behavior change. The audit is expected to
**FAIL** after R1 and R2; only the completed R3 run is expected to pass.

### R1 — family `ZXR_*` macros/enums/types → `Z_*`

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

Expected audit: **FAIL**. Family `ZXR_*` names are gone, but family
`zxr_*` functions/tables (R2), card-only `ZXR_*` values (R3) and the two
direct includes remain. `z_dsp.c` and `z_family.c` stay clean. On the
rebased R1 tree this was 876 offending lines (874 token + 2 include):
`z_core.c` 277, `z_fx.c` 270, `z_seq.c` 175, `z_pcm.c` 118, `z/z_route.c`
23, `z_cards.c` 9, `z.h` 4.

### R2 — family `zxr_*` functions/types → `z_*`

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
listed in §B. `creative_zxr_*` is a separate naming pass.

Expected audit: **FAIL**. Only card-only `ZXR_*` values, the §B data
tables/helpers and the two direct includes remain. `z/z_route.c` joins
`z_dsp.c`/`z_family.c` as clean. Combined R1+R2 measures 183 offending
lines (181 token + 2 include): `z_core.c` 91, `z_fx.c` 50, `z_pcm.c` 25,
`z_cards.c` 9, `z_seq.c` 6, `z.h` 2.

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
those 2 `[FAIL] include` lines and the audit still fails.

Expected audit: **PASS**,

```text
Files checked: 9; all clean
RESULT: PASS
```

exit 0.

### R4 — final gate

Build, ZxR acceptance and the audit above. A clean `tests/z-family-names.sh`
(9/9 files) is required before the family files are called renamed.

## How to run

```sh
cd /home/darknik/work/zxr-final
tests/z-family-names.sh ; echo "exit=$?"
```

- Exit 0: `RESULT: PASS` — every family file clean.
- Exit 1: `RESULT: FAIL` — one `[FAIL] token|include file:line:text`
  per offending line. The list can be fed directly to the R1/R2/R3
  workstreams; `token` and `include` are the two hit kinds.

Current tree at `b0b9ac7`: **FAIL**, exit 1, 1,364 offending lines. This is
expected until R3 lands; do not treat an intermediate R1/R2 result as a
regression.
