# 05h — type-verbs review and C3 InFX extraction

Status: read-only review/plan, 2026-12-06. No driver source changed, no
QEMU/VM. Basis: `sb-refactor` at `9b484f9` (`z: send the codec-type init
tables before CORB (Zx 37 / ZxR 20)`), after C1b `934b06c` and C2
`d095ec4`.

## 0. What was checked

- `05g-next-extraction.md` C3 section and C1b/C2 review.
- `git show 9b484f9 -- cards/z/zxr/zxr_core.c cards/z/zxr/zxr_seq.c`.
- `cards/z/zxr/zxr_infx.c` (full file), `zxr_core.c` include order,
  `cards/z/z.h`, `cards/z/zxr/zxr.h`, `cards/common/creative.h`.
- `grep -rn 'fx_f32\|creative_int_f32\|creative_voicefx_presets'`.
- `ctags -x --c-kinds=f cards/z/zxr/zxr_infx.c`.
- Build check: `make -j4` passes at `9b484f9`.

## 1. Type-verbs integration review

Commit `9b484f9` applies the 1e patch in two places:

| Change | Location | Verdict |
| --- | --- | --- |
| 37-dword `z_type_verbs[]` | `zxr_seq.c:549-624` | matches 01e; Z/Zx/Z SE |
| 20-dword `zxr_type_verbs[]` | `zxr_seq.c:626-667` | matches 01e; ZxR |
| `type_verbs` module param | `zxr_seq.c:669-671` | matches 01e; default on |
| `z_send_type_verbs()` | `zxr_seq.c:673-752` | matches 01e; vendor/SSID gates |
| call after STATESTS, before CORB | `zxr_core.c:1974-1978` | matches the required order |
| no header change | — | fine: included before `zxr_hda_start()` |

The sequence is correct for the current ZxR: `codec_mask` is set from
STATESTS at `zxr_core.c:1969`, `pci_set_master()` runs at `:1973`, the
table runs at `:1974`, then `creative_corb_init()` at `:1979`. The Zx/ZxR
selection is by codec SSID (`zxr_seq.c:716-734`), not by board pointer.

### 1.1 Mismatches / risks

1. **Type-verbs is family code in a card file.** `z_send_type_verbs()`,
   both tables, and the `type_verbs` parameter now live in
   `cards/z/zxr/zxr_seq.c`. C6 must move them to `cards/z/z_seq.c` and
   keep the call in the C8 `z_hda_start()`. C3 does not touch them.
2. **Card constants.** The function uses `ZXR_MAIN_CAD`,
   `ZXR_CODEC_ID`, `ZXR_CODEC_SUBSYS` from `zxr_core.c:13-15` and the
   `GENMASK`/`BIT` helpers. When C7/C8 split the core, these should come
   from `z_card_desc`/`z.h`, not from a card file. For C3 they remain
   visible because `zxr_seq.c` is included before `zxr_hda_start()`.
3. **No `z.h` prototype.** `z_send_type_verbs()` is static and defined
   before its only caller in the same unity build. If C6 splits
   `z_seq.c` from `z_core.c`, keep the include order or add a family
   prototype; do not expose it from `creative.h`.
4. **Log tag is generic.** `Z: codec-type ZxR, 20 dwords` is correct for
   both cards; no per-card name needed.
5. **Line-number drift.** The +216 lines in `zxr_seq.c` shift the C6
   ranges in 05g; the C3 ranges in `zxr_infx.c` are unchanged.

No C3 mismatch: InFX is independent of the type tables.

## 2. C3 — move `zxr_infx.c` to `cards/z/z_fx.c`

Prerequisite from 05g: C2b (remove the 15 duplicate card fields from
`z_state`; add `.z = &z_cards[5]` to `creative_board_zxr`) should land
first or in the same series, because the ZxR `fx` profile and card tag need
a non-NULL `z_card(chip)`.

### 2.1 Exact source groups

Source: `cards/z/zxr/zxr_infx.c`, 440 lines. Move the whole file; the
ranges below are the logical groups for review, not a partial move.

| Lines | Group | Notes |
| --- | --- | --- |
| 1-3 | SPDX + file comment | change “ZxR CrystalVoice” to family wording |
| 4-16 | CV/MicEQ request constants | module 0x95, AEC/NR/SVM/Focus/Morph/MicEQ |
| 17-26 | MicEQ range comment/limits | -120..+120 tenths dB |
| 28-36 | `zxr_infx_defaults` | ZxR default; move to card profile (see 2.3) |
| 38-41 | `zxr_voice_switch` | SCP wrapper |
| 43-47 | `zxr_voice_changed` | state compare |
| 49-55 | `zxr_voice_param_changed` | switch + parameter compare |
| 57-81 | `zxr_voice_morph` | three-band VoiceFX setup |
| 95-117 | `zxr_miceq_apply` | eight bands + enable |
| 119-168 | `zxr_program_voice` | fixed three-band block + all CV requests |
| 170-174 | `zxr_infx_reroute` | Master/Focus reroute decision |
| 177-199 | `zxr_switch_infx` | ADC detach/rebind |
| 201-253 | `zxr_apply_infx` | public apply/rollback |
| 255-282 | `zxr_infx_range` | control ranges |
| 284-309 | `zxr_infx_info` | enum/boolean/integer info |
| 311-325 | `zxr_infx_get` | state read |
| 327-381 | `zxr_infx_put` | request + apply |
| 383-406 | `ZXR_INFX_CTL` / `ZXR_INFX_DB_CTL` | control macros |
| 408-436 | `zxr_infx_controls[]` | 19 controls |
| 438-440 | undefs | keep with the macros |

### 2.2 Include change

`cards/z/zxr/zxr_core.c:576` currently:

```c
#include "zxr_infx.c"
```

becomes:

```c
#include "../z_fx.c"
```

The card file is still in the `creative_core.c` translation unit, included
after `zxr_seq.c` (`zxr_core.c:575`), so all static dependencies remain
visible:

- `zxr_read`/`zxr_write`/`zxr_effect_scp`/`zxr_rate`/`zxr_param`;
- `zxr_enable_infx`, `zxr_setup_mic`, `zxr_monitor_sync`,
  `zxr_route_valid`, `zxr_log_codec_power`, `zxr_capture_xrun`;
- `zxr_mixer_ready`, `zxr_capture_tag`/`ZXR_CAPTURE_TAG`.

Do not change the include at `zxr_core.c:577` (`zxr_outfx.c`) in C3; C4
appends OutFX to the same `z_fx.c` and removes that include.

### 2.3 Card-only availability and defaults

Do not put ZxR defaults directly in the family file. Propose:

```c
/* z.h */
struct z_fx_profile {
        const struct zxr_infx_state *infx_defaults;
        u32 infx_controls;      /* Z_FX_INFX_* bits */
        bool mic_eq;
};

/* struct z_card_desc */
const struct z_fx_profile *fx;
```

- `cards/z/zxr/zxr_fx.c` (new card data file, included from
  `cards/z/zxr/zxr_core.c` before `z_fx.c`, or declared in `zxr.h`)
  holds `zxr_infx_defaults` and the ZxR profile:
  `infx_controls = all 19`, `mic_eq = true`, defaults
  NR/AEC=1, NR level 50, SVM level 74, Focus width 30.
- Z/Zx/Z SE descriptors initially have `.fx = NULL`; `z_fx.c` then exposes
  no InFX controls and `zxr_apply_infx()` returns 0. `Z_CAP_CV` is set in
  `Z_CORE_Z_CAPS` (`z_cards.c:36-37`) but that is a capability, not proof
  that the firmware accepts the ZxR request map.
- When a Z card is measured, add a `cards/z/z/z_fx.c` profile rather than
  reusing the ZxR defaults blindly.

Family helpers:

```c
const struct z_fx_profile *z_fx_profile(const struct creative_chip *chip);
bool z_fx_infx_available(const struct creative_chip *chip);
const struct zxr_infx_state *z_fx_infx_defaults(const struct creative_chip *chip);
void z_fx_add_infx_controls(struct creative_chip *chip);
int z_fx_apply_infx(struct creative_chip *chip,
                    const struct zxr_infx_state *requested, u8 binding);
```

`z_fx_infx_available()` is `z_has_cap(chip, Z_CAP_CV) && profile &&
profile->infx_controls`. `z_fx_add_infx_controls()` is a no-op when it is
false. `zxr_add_controls()` (`zxr_core.c:1902-1923`) must call the family
helper instead of unconditionally looping over `zxr_infx_controls`.

### 2.4 Naming and log

The functions can keep the `zxr_` prefix in C3 to avoid a second rename
churn; the file/ownership is what changes. Replace hard-coded log tags:

- `zxr_apply_infx()` currently prints `"ZxR: InFX ..."`,
  `"ZxR: Noise Reduction ..."`, `"ZxR: Mic EQ ..."` (`zxr_infx.c:232-250`).
  Use `z_card_tag(chip)` (or `z_card(chip)->name`) so a Z card logs its own
  name.
- The control names stay unchanged: `Enable InFX Capture Switch`,
  `Noise Reduction Capture Switch/Volume`, `Acoustic Echo Cancellation
  Capture Switch`, `Mic Smart Volume Capture Switch/Volume`, `Voice Focus
  Capture Switch/Volume`, `Voice Morphing Capture Switch/Preset Capture
  Enum`, `Mic EQ Capture Switch`, `Mic EQ Band 0..7 Capture Volume`.

### 2.5 Dependencies that must not leak

- `zxr_infx.c` uses `fx_f32(next[id], 10)` at lines 112, 145, 155.
  `fx_f32()` is **AE family code** (`cards/ae/ae_fx.c:420`). C3 must not
  carry that dependency into `z_fx.c`. Add a Z-local
  `z_fx_f32(s32 num, u32 den)` with the same IEEE-754 conversion, or a
  generic `creative_f32_div()` in common. This is the only direct AE
  helper in the file.
- `creative_int_f32()` is a `static` in `creative_core.c:3145`; it is
  visible only because `z_fx.c` is included in that TU. If C7/C8 makes
  `z_fx.c` a separate object later, export it or use the same local
  helper.
- `creative_voicefx_presets()` is common (`cards/common/dsp.c:3728`) and
  safe to use.
- `ZXR_ADC`, `ZXR_MAIN_CAD`, `ZXR_CAPTURE_TAG` are card constants. C3 can
  keep them for ZxR, but the family helper should read `main_cad`,
  `mic_adc` and `capture_tag` from `z_card_desc` when those fields are
  added; otherwise a Z card with a different ADC will silently program
  ZxR’s 0x07/0x0a.

## 3. Build and ZxR acceptance gate

After C3:

```sh
make -j4
tests/zxr-acceptance.sh --with-hardware --release-pipewire
cd ../sbc && python3 -m unittest discover -s tests -q
cd ../audiomon && python3 -m unittest discover -s tests -q
```

Expected:

- Build clean, no new `WARNING`/`BUG`.
- `dmesg` still has `Z: codec-type ZxR, 20 dwords` from type-verbs and
  the usual `ZxR: DSP ready (ctefx.bin, 0x40004 = 1)`.
- `amixer -c ZxR scontrols` is byte-identical; the 19 InFX controls
  remain, in the same order.
- InFX toggles still log `ZxR: InFX enabled/disabled`,
  `ZxR: Noise Reduction ...`, `ZxR: Mic EQ ...` (now via the card tag).
- `tests/zxr-v6-miceq.sh`, `tests/zxr-v4-controls.sh`,
  `tests/zxr-testsuite.sh` pass; baseline from `9b484f9` is **288 PASS**
  (SBC 612, AudioMon 149).
- No capture xrun or route failure in the mic tests.

If the profile gating is included in C3, the ZxR profile must be attached
to `creative_board_zxr` (`.fx = &zxr_fx_profile`) so the same 19 controls
appear; a missing profile would make all InFX controls disappear and fail
the control-list diff.

### Rollback

- C3 is one commit: revert it to restore `#include "zxr_infx.c"` and the
  old `fx_f32` call. No state layout or on-disk format changes; rebuild
  and reload.
- The type-verbs commit is independent; do not revert it for a C3
  regression.
- If the card is left with an InFX route bound, reload the module or
  power-cycle; no QEMU.

## 4. AE/Z leak audit for C3

| Leak | Status before C3 | C3 action |
| --- | --- | --- |
| `fx_f32()` from `cards/ae/ae_fx.c` | ZxR InFX calls it; same TU hides the ownership | replace with `z_fx_f32`/generic; **must not move as is** |
| `creative_int_f32()` core static | ZxR InFX calls it | keep in TU for C3; export before separate object |
| `creative_voicefx_presets()` | common `dsp.c` | safe |
| AE caps on Z | `creative_board.caps = 0`; Z caps in `z_caps` | no new AE cap; use `z_has_cap(Z_CAP_CV)` |
| `zxr_add_controls()` unconditional InFX controls | ZxR path only today | gate with `z_fx_infx_available()` before a Z card can reach it |
| Hard-coded `ZxR:` logs | InFX apply | use card tag |
| Card NIDs `ZXR_ADC`/`ZXR_MAIN_CAD` | Z likely same but unproved | use descriptor fields when added; mark `[?]` |

No new AE code is introduced by the move if `fx_f32` is replaced. The
move does not add `creative_is_zxr()` or `ZXR_*` to common; those remain
the C9 cleanup (05g §5).

## 5. Sources

- Type-verbs: `git show 9b484f9`; `zxr_seq.c:549-752`,
  `zxr_core.c:1969-1979`; `01e-type-verbs-integration.md`.
- InFX: `cards/z/zxr/zxr_infx.c:1-440`; `zxr_core.c:575-577,1902-1923`;
  `z.h:85-108` (`enum zxr_infx_control`, `struct zxr_infx_state`).
- AE dependency: `cards/ae/ae_fx.c:420` (`fx_f32`);
  `creative_core.c:3145` (`creative_int_f32`);
  `cards/common/dsp.c:3728` (`creative_voicefx_presets`).
- Plan context: `05g-next-extraction.md` §3 C3, `05e-c1b-split.md`
  §2-4, `05b-zxr-split-map.md` §6.
