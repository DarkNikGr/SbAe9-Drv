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

## Audit (current tree, `2d64fe7` + C7b/c worktree)

| File | `zxr_`/`ZXR_` refs | Main content |
| --- | ---: | --- |
| `cards/z/z.h` | 58 | family types/macros still prefixed zxr |
| `cards/z/z_core.c` | 314 | family core, moved names still zxr |
| `cards/z/z_seq.c` | 181 | family sequences, moved names still zxr |
| `cards/z/z_fx.c` | 574 | family FX, `ZXR_FX_*`/`ZXR_EQ_*` etc. |
| `cards/z/z_pcm.c` | 201 | family PCM, `ZXR_PCM_*` paths |
| `cards/z/z_cards.c` | 7 | ZxR data pointers in the family table |
| `cards/z/z/z.c` | 0 | Z data clean |
| `cards/z/z/z_route.c` | 28 | Z route code using zxr names |
| `cards/z/zse/zse.c` | 0 | clean |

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
- The descriptor `.z` pointer and `z_card()` API.

## Implementation order

1. **R1 (safe rename):** `ZXR_*` family macros/enums → `Z_*`; build + ZxR
   gate after each file.
2. **R2 (functions):** family functions `zxr_*` → `z_*`; keep card-only.
3. **R3 (move data):** `zxr_pincfgs`/optical/seq_hw/pcm/fx profiles to
   `zxr/zxr_data.c`; descriptor pointers updated.
4. **R4 (final audit):** `grep -E '\b(zxr_|ZXR_)' cards/z/z*` returns only
   `chip->zxr.` and comments; build + acceptance.

Each step is its own commit; no behavior change.
