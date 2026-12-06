# 05c — Z-family contract review

Status: read-only review, 2026-12-06. No driver source changed, no QEMU/VM.
Basis: branch `sb-refactor` at `761af41` (`z: add caps, pin configs and
output data to the family descriptors`). The working tree has uncommitted
edits in `cards/z/z.h` and `cards/z/z_cards.c`; line numbers below are from
that tree.

Reviewed files:

- `cards/z/z.h` (68 lines)
- `cards/z/z_cards.c` (143 lines)
- `cards/common/creative_board.h` (167 lines)
- `creative_board_id.c` (127 lines)
- `creative_core.c` (4740 lines), Z refusal and probe paths
- cross-checks: `cards/z/z_family.c`, `cards/z/zxr/zxr_core.c`,
  `cards/common/creative.h`, `cards/common/pcm.c`,
  `docs/dev/reverse/05-z-family-plan.md`, `05b-zxr-split-map.md`,
  `04-hardware.md`

## 1. What the contract currently has

| Item | Location | State |
| --- | --- | --- |
| `enum z_card_id` | `z.h:12-18` | Z / Zx / Z SE / ZxR |
| Z capabilities `Z_CAP_*` | `z.h:20-30` | bits 0..9 |
| `struct z_pincfg` | `z.h:104-107` | nid + 32-bit config |
| `struct z_card_desc` | `z.h:113-128` | identity, caps, pin table, output GPIO, DAC2PORT, calibration delay |
| Descriptor lookup | `z_cards.c:92-119` | by PCI, by codec, `z_family_select()` codec-first then PCI |
| Descriptor data | `z_cards.c:10-89` | all four cards, including ZxR |
| Board objects | `z_cards.c:121-143` | `creative_board_z`, `_zx`, `_zse`; no ZxR board here |
| Board family/driver id | `creative_board.h:122-136` | `CREATIVE_FAMILY_AE/Z`, `driver_id` |
| Board ops | `creative_board.h:70-120` | still AE-centric; no Z hooks |
| Board kinds | `creative_board_id.c:20-29, 62-68` | Z / Zx / Z SE classified, ZxR unchanged |
| Refusal | `creative_core.c:354-362` | Z/Zx/Z SE always refused with “layer not enabled yet” |
| ZxR board | `zxr_core.c:2222-2228` | old board object, `.caps = 0`, only `.pcm_init` op |

The contract is therefore **data + classification only**. It does not
select a Z board, does not provide Z ops, and does not link a
`struct z_card_desc` to a `struct creative_board`.

## 2. Findings

### 2.1 Blocker: `Z_CAP_*` aliases the AE `CREATIVE_CAP_*` bits

`z.h:20-30` assigns `Z_CAP_*` to bits 0..9, the same bits
`creative_board.h:18-43` uses for AE capabilities. `z_cards.c:36-41`
mixes both namespaces in one `caps` value, and `creative_board.caps`
(`creative_board.h:132`) is consumed by `creative_has(chip, CREATIVE_CAP_*)`.

| Z bit | Z name | Aliases AE cap | Effect when set |
| --- | --- | --- | --- |
| BIT(0) | `Z_CAP_DBPRO` | `CREATIVE_CAP_HEAD_UNIT` | AE head-unit path appears available |
| BIT(1) | `Z_CAP_600OHM` | `CREATIVE_CAP_CODEC2` | AE codec-2 path appears available |
| BIT(2) | `Z_CAP_I2S_DAC` | `CREATIVE_CAP_AE9_DIAG` | AE-9 diagnostics appear available |
| BIT(3) | `Z_CAP_SURROUND_RELAY` | `CREATIVE_CAP_INPUTS` | AE mic/What-U-Hear controls |
| BIT(4) | `Z_CAP_MAIN_OPTICAL` | `CREATIVE_CAP_SBX` | AE SBX control block |
| BIT(5) | `Z_CAP_ALT_DACMAP` | `CREATIVE_CAP_ES9038` | AE ES9038 DAC-filter path |
| BIT(6) | `Z_CAP_HPAMP_SHDN` | `CREATIVE_CAP_DIRECT` | AE Direct Mode path |
| BIT(7) | `Z_CAP_FRONT_PANEL` | `CREATIVE_CAP_DSD` | AE native DSD path |
| BIT(8) | `Z_CAP_192KSR` | `CREATIVE_CAP_OPTICAL` | AE optical path |
| BIT(9) | `Z_CAP_FP_DETECT` | `CREATIVE_CAP_SURROUND` | AE 5.1 path |

Consequences with the current data:

- `Z_COMMON_CAPS` (`z_cards.c:36-41`) already makes a Z board look like it
  has `CREATIVE_CAP_ES9038` (via ALT_DACMAP) and `CREATIVE_CAP_DIRECT`
  (via HPAMP_SHDN), even though `04-hardware.md` says Z/Zx/Z SE have
  neither the ES9038 filter nor Direct.
- The ZxR descriptor (`z_cards.c:80-88`) sets DBPRO, 600OHM, I2S_DAC,
  FRONT_PANEL and SURROUND_RELAY, so it appears to have
  `HEAD_UNIT`, `CODEC2`, `AE9_DIAG` and `DSD`.
- `creative_core.c:4098-4110` gates AE controls on these bits:
  `INPUTS` adds the AE mic controls, `ES9038` calls `dac_filter_add`,
  `SBX` calls `creative_fx_controls_add`, `CV` calls
  `ae_cv_controls_add`, and `creative_fx_init()` runs unconditionally.
  A Z board with these aliased bits would execute AE control code.
- `creative_board_z.caps` and the ZxR descriptor disagree with the real
  ZxR board (`zxr_core.c:2222-2228`, `.caps = 0`), so behavior depends on
  which object is used.

**Required fix before any Z probe:** put Z caps in a separate field
(`z_caps`) or at bits >= 16; never mix `Z_CAP_*` and `CREATIVE_CAP_*` in
one `caps` word. `04-hardware.md` §10.2 already proposes
`CREATIVE_CAP_Z_*` with `BIT(n)` and says “do not reuse the AE bits
blindly”.

### 2.2 Per-card caps data is wrong for ZxR and incomplete for Z/Z SE

Expected split from `04-hardware.md` §10.3:

| Cap | Z | Zx | Z SE | ZxR | Current |
| --- | --- | --- | --- | --- | --- |
| `DBPRO` | no | no | no | yes | only ZxR, correct |
| `600OHM` | no | no | no | yes | only ZxR, correct |
| `I2S_DAC` | no | no | no | yes | only ZxR, correct |
| `SURROUND_RELAY` | no | no | no | yes | only ZxR, correct |
| `MAIN_OPTICAL` | yes | yes | yes | no | ZxR gets it via `Z_COMMON_CAPS` — wrong |
| `ALT_DACMAP` | yes | yes | yes | no | ZxR gets it — wrong |
| `HPAMP_SHDN` | yes | yes | yes | no | ZxR gets it — wrong |
| `FP_DETECT` | yes | yes | yes | no (pin sense only) | ZxR gets it — wrong |
| `FRONT_PANEL` | header `[?]` | ACM yes | header `[?]` | ACM yes | only Zx/ZxR; Z/Z SE missing `[?]` |
| `192KSR` | `[?]` | `[?]` | `[?]` | yes | all cards; verify Z/Zx/Z SE |

`Z_COMMON_CAPS` is applied to ZxR (`z_cards.c:82`), which is the source of
the first four wrong rows. It is a Z/Zx/Z SE cap set, not a family-wide
set; rename it (`Z_SUBFAMILY_CAPS`) and build ZxR caps independently.

`Z_CAP_DBPRO`’s comment (`z.h:21`) says “PCM 3/5/6”; the ZxR DBpro has
PCM 3 (optical in), 4/5 (optical out/passthrough) and 6 (RCA in)
(`05-z-family-plan.md` §4, `zxr_pcm.c:1189-1202`). The comment is wrong;
it should say 3/4/5/6 or just “second codec”.

### 2.3 Board object and descriptor are duplicated, not linked

`z_cards.c` stores `name`, `driver_id`, `caps`, pins and output data in
`struct z_card_desc`, then repeats `name`, `driver_id`, `caps` in
`creative_board_z/_zx/_zse` (`z_cards.c:121-143`). There is no pointer
from `creative_board` to `z_card_desc`, so family code cannot find the
descriptor from `chip->board` without a second lookup.

Problems:

- Z has three PCI/codec pairs (`0023/0024/0027`) but one board object with
  `.subsys = 0x0023` (`z_cards.c:121-127`). `0024` and `0027` would carry
  the wrong `.subsys` if this board is used.
- ZxR is in `z_cards[]` (`z_cards.c:80-88`) but its board object is still
  `creative_board_zxr` in `zxr_core.c:2222-2228`, with `.caps = 0` and
  `.subsys = 0x0033`. The descriptor and board disagree.
- `creative_board` has no `bar2_id` for the Z boards. `creative_bar2_alive()`
  compares `id[2] >> 16` against `board->bar2_id`
  (`creative_core.c:3508-3540`); a zero value makes the check warn/misreport (it does not fail), so there is no real board-ID verification.
- `z_family_select()` (`z_cards.c:102-109`) is never called. `grep` finds
  only the definition and prototype (`z.h:135`).
- `z.h:137-139` declares only `creative_board_z`, `_zx`, `_zse`; the ZxR
  board stays in `zxr_core.c:2222-2228`. A uniform family table needs all
  four boards, or a board lookup that returns the card-owned ZxR board too.
- `z_card_by_pci()` cannot select ZxR’s optional DBpro and cannot tell a
  Z from a ZxR before the codec is read; that is expected, but the PCI
  fallback in `z_family_select()` is unsafe as a final decision (see 2.6).

**Required model:** one `creative_board` per `z_card_desc` variant, or a
single Z board with `const struct z_card_desc *z` (or `family_data`) in
`struct creative_board`; `.subsys` must not be the only card identity.
`04-hardware.md` §10.1 already says “classify as a Z-family candidate, map
BARs, then read the codec SSID and select the board”.

### 2.4 Ownership: ZxR data lives in the family file

`z_cards.c` is in the family directory, but it contains:

- ZxR pin defaults `zxr_pincfgs[]` (`z_cards.c:23-34`);
- the ZxR descriptor with ZxR caps/output data (`z_cards.c:80-88`);
- the ZxR board identity (name/driver id) again.

`04-hardware.md` §10.4 assigns ZxR data to `cards/z/zxr/` and Z data to
`cards/z/z/z.c`. The ZxR pin table also already exists as
`zxr_pin_configs[]` in `zxr_seq.c:155-165`, so there are two sources of
truth for the same INF block. Move ZxR data to `cards/z/zxr/` and make
`z_cards.c` a family table of descriptors that point to card-owned data
(or have each card register its descriptor).

The 05 target tree (`05-z-family-plan.md` §2) also expects
`cards/z/z/`, `cards/z/zx/` and `cards/z/zse/`; none exist yet. All
descriptors are in the family `z_cards.c`, and `z_family.c:5-7` includes
only `z_cards.c`, `zxr/zxr_core.c` and `z/z.c` — no Zx/Z SE include.

`z_cards.c` is also included by `z_family.c:5`, not compiled as its own
object. If it is ever added to the Makefile, its non-static
`creative_board_z/_zx/_zse` symbols would duplicate the includes.

### 2.5 Include and state ownership

- `z.h` uses `struct creative_board` in its externs (`z.h:137-139`) but does
  not include `creative_board.h` or forward-declare the struct. The extern
  declarations compile as incomplete types, but any consumer that needs the
  board fields or compares against `creative_board_zxr` cannot use `z.h`
  alone; it currently relies on `z_cards.c:7-8` including
  `creative_board.h` first.
- `cards/common/creative.h:30` still includes `cards/z/zxr/zxr.h`; it does
  not include `z.h`. The family contract is therefore not visible to the
  generic chip structure, and common still owns `struct zxr_state` and the
  `creative_zxr_*` prototypes (`creative.h:567`, `creative.h:571-591`).
- `struct z_state` does not exist yet; `struct zxr_state` remains
  `zxr.h:33-110`, contrary to `05b-zxr-split-map.md` §1.
- `CREATIVE_XCAP_WUH` and `CREATIVE_WUH_STREAM_IDX` remain in
  `zxr.h:16-17` while `cards/common/pcm.c` uses them; they must move to
  `creative.h` (05b §1).

### 2.6 `z_family_select()` fallback is unsafe

`z_cards.c:102-109` returns the codec match, else the PCI match. If the
codec read fails or returns an unknown/zero SSID, a PCI `0023/0024/0027`
card is still classified as Z. That would drive Z pins/DAC map on a card
whose codec was not confirmed. Codec SSID must be authoritative for the
final decision; PCI may be a pre-probe hint only. Return `NULL` (or an
explicit “needs codec” result) when the codec is unknown.

### 2.7 Names and data vs the plan/04

- 05b §9/§12 and `04-hardware.md` §10.2 use `CREATIVE_CAP_Z_*`; current
  code uses `Z_CAP_*` at low bits. Pick one naming scheme; if the short
  names stay, put them in a separate `z_caps` field.
- 05b §9 requires `main_cad`, vendor id, DBpro cad/SSID, pin roles,
  `dacs[]`, rates, PCM device numbers, xcap descriptors, FX profile,
  firmware name/marker and hooks. Current `struct z_card_desc` has none of
  these except output pins/DAC2PORT/calibration.
- 05b §9 expects `struct z_state`; current state is still `zxr_state`.
- 04 §10.3 expects `pincfg[]` per card; current ZxR pincfg is in family
  `z_cards.c`, Z pincfg in the same file (should be `cards/z/z/`).
- `04-hardware.md` §10.3 says `FRONT_PANEL` is Zx/ZxR (ACM/FP header), but
  §3 line 115 says Z/Z SE also have a front-panel header. The cap’s
  meaning is ambiguous; mark Z/Z SE `FRONT_PANEL` as `[?]` until the
  hardware workstream distinguishes “header present” from “ACM bundle”.
- `04-hardware.md` §10.1 lists `0010` as a Z candidate; `01-windows-
  packages.md` §3.3 says it is legacy Recon3D. Current
  `creative_board_id.c:62` keeps it `OTHER`, which matches 01 and is the
  safer choice. Document the 04/01 conflict.

## 3. Mismatches with 05 / 05b, in one table

| 05 / 05b expectation | Current contract | Severity |
| --- | --- | --- |
| `cards/z/z.h` family state, caps, descriptor API | identity, caps, pincfg, output data only | high |
| `struct z_state`; `zxr_state` split | still `struct zxr_state` in `zxr.h` | high |
| Z caps separate from AE `CREATIVE_CAP_*` | Z bits 0..9 alias AE bits | blocker |
| `creative_board` has a descriptor/family link | no link; name/caps duplicated | high |
| one board per card, ops table | Z boards have no ops; ZxR board is separate/old | high |
| Z pins in `cards/z/z/`, ZxR pins in `cards/z/zxr/` | both in `z_cards.c` | medium |
| `creative.h` includes `z.h` | includes `zxr.h` | high |
| WUH constants in `creative.h` | in `zxr.h` | medium |
| `z_family_select()` used by probe | never called | high |
| probe opt-in for Z | Z always refused | expected, but no hook |
| `CREATIVE_CAP_Z_*` names (04/05b) | `Z_CAP_*` names | low/medium |
| `FRONT_PANEL` only Zx/ZxR (04 §10.3) | only Zx/ZxR | matches, but §3 says Z/Z SE header `[?]` |
| Direct only ZxR | `CREATIVE_CAP_DIRECT` only in ZxR descriptor, but aliased via HPAMP on others | blocker/data |

## 4. The next extraction commit

### C0 — prerequisite contract fix (do this first, no function bodies)

Do not start the function split until the caps namespace is safe; otherwise
every moved function inherits a `caps` word that aliases AE capabilities.

1. `z.h:20-30`: keep `Z_CAP_*` as short names but move them to a separate
   `u32 z_caps` field in `struct z_card_desc` (or move them to bits >= 16).
   Do not put them in `creative_board.caps`.
2. `z_cards.c:36-41`: split `Z_COMMON_CAPS` into generic caps (for the
   eventual Z code) and Z caps; rename to `Z_SUBFAMILY_Z_CAPS` so it is not
   applied to ZxR.
3. `z_cards.c:80-88`: build ZxR caps independently; remove
   `MAIN_OPTICAL`, `ALT_DACMAP`, `HPAMP_SHDN`, `FP_DETECT` from ZxR.
4. Add `const struct z_card_desc *z` (or `const void *family_data`) to
   `struct creative_board` (`creative_board.h:127-136`); point each board
   at its descriptor.
5. Make `z.h` self-contained: `#include "creative_board.h"` or forward
   `struct creative_board`; add `struct creative_chip` forward.
6. Fix `.subsys` identity: either one board per descriptor variant, or
   stop using `.subsys` for Z selection and use `z->id`/codec.
7. Set `.bar2_id` for Z boards or add a “skip BAR2 ID check” quirk; do not
   leave zero.
8. Gate: `make -j4`, `modinfo`, ZxR acceptance unchanged. No card is
   bindable yet.

### C1 — next extraction commit: state/type split, no function bodies

This is 05b step 1. The type move is already in the working tree
(`z.h:34-99`, `zxr.h` now 112 lines), so this commit completes the state
split and removes the remaining card types from common. It has no function
bodies and is the prerequisite for all later function moves.

Move / verify:

| Source | Destination | Lines |
| --- | --- | --- |
| `z.h:34-99` `enum zxr_output`, `enum zxr_speaker_cfg`, `enum zxr_dsp_playback_ref`, `enum zxr_pcm_path`, `struct zxr_retained_dma`, `enum zxr_infx_control`, `struct zxr_infx_state` | already in `z.h`; verify `zxr.h` no longer defines them | 34-99 |
| `zxr.h:33-110` `struct zxr_state` | split: family fields to new `struct z_state` in `z.h`; card fields stay in `cards/z/zxr/zxr.h` as `struct zxr_state` | 33-110 |
| `zxr.h:16-17` `CREATIVE_XCAP_WUH`, `CREATIVE_WUH_STREAM_IDX` | `cards/common/creative.h` | 16-17 |

Add prototypes/ops:

- `z.h`: `struct z_state`; `const struct z_card_desc *z_card(const struct
  creative_chip *);` and `bool z_is_card(const struct creative_chip *,
  enum z_card_id);` for temporary card checks during the split.
- `creative.h`: `#include "cards/z/z.h"` instead of `zxr.h`; replace
  `struct zxr_state zxr` with `struct z_state z`; remove the
  `creative_zxr_*` prototypes from `creative.h:571-591` (move them to
  `z.h`/card header).
- `cards/z/zxr/zxr.h`: keep `struct zxr_state` with DBpro, optical, 600 Ω,
  Direct and line-in fields listed in 05b §1.
- `creative_board`: `const struct z_card_desc *z` from C0.
- No new board ops in this commit; the state split does not change
  dispatch. Add ops in C3 when bring-up moves.

State field split (exact groups, from 05b §1):

- family `z_state`: `mutex`, `start_lock`, `retained[]`, `in_reset`,
  `codec_valid`, `streams_touched`, `irq_registered`, `output`,
  `output_valid`, `processed_route_ready`, `src_clock`, `playback_nid`,
  `dsp_playback_ref`, `dsp_ref_floor`, `dsp_ref_bindings`, `volume[2]`,
  `muted`, `speaker_cfg`, `reneg_runtime`, `jack_present`, `jack_valid`,
  `jack_sampled`, `capture_volume[2]`, `mic_boost`, `capture_enabled`,
  `mic_needs_setup`, `infx_requested/applied`, `infx_valid`,
  `capture_primed`, `capture_diag_done`, `wuh_pcm`, `wuh_format`,
  `wuh_pin_touched`, `outfx`, `monitor`, `monitor_level`,
  `monitor_active`, `monitor_ctl`, `capture_dirty`, `boost_dirty`.
- card `zxr_state`: `dbpro_wakes`, `dbpro_gone`, `dbpro_hotplug`,
  `optical_ready`, `optical_touched`, `optical_retry_blocked`,
  `optical_nonaudio`, `hp_high_gain`, `hp_gain_valid`,
  `hp_load_requested`, `hp_gain_ctl`, `direct_cleanup`, `direct_hp`,
  `line_in_enabled`, `line_in_prepared`.

Gate: `make -j4`; `tests/zxr-acceptance.sh --with-hardware
--release-pipewire`; SBC/AudioMon suites. No behavior change, so a failure
means an unintended state-field move.

### C2 — first function-body move: firmware policy

After C1, move the smallest independent block, `zxr_dsp.c`, to
`z_core.c`:

| Source | Destination | Lines |
| --- | --- | --- |
| `zxr_dsp.c:11-12` `ZXR_FIRMWARE`, `ZXR_DSP_READY_ADDR` | `struct z_card_desc` fields `firmware_name`, `dsp_ready_addr` | 11-12 |
| `zxr_dsp.c:20-48` `zxr_dsp_start_main` | `z_core.c` `z_dsp_start()` | 20-48 |
| `zxr_dsp.c:51-59` `zxr_dsp_wait_ready` | `z_core.c` `z_dsp_wait_ready()` | 51-59 |
| `zxr_dsp.c:62-89` `zxr_dsp_load_default` | `z_core.c` `z_dsp_load()` | 62-89 |
| `zxr_dsp.c:91-94` `creative_zxr_load_firmware` | remove; call `z_dsp_load()` from `zxr_bringup` | 91-94 |

Prototypes/exports:

- `cards/common/dsp.c`: export `creative_dsp_dspio_send()`,
  `creative_dsp_fls_transfer()`, `creative_dsp_run_state()`, and
  `creative_dsp_image_check()` (or one `creative_dsp_load_named()`), with
  prototypes in `creative.h`/a small `creative_dsp.h`.
- `z.h`: `int z_dsp_load(struct creative_chip *);`
- `struct z_card_desc`: `const char *firmware_name; u32 dsp_ready_addr;`
- ZxR descriptor: `"ctefx.bin"`, `0x40004`; Z/Zx/Z SE values `[?]` from
  01 §7.4 until A/B’d.

Gate: `make -j4`; full ZxR acceptance; `dmesg` must still show
`ZxR: DSP ready (ctefx.bin, 0x40004 = 1)`.

Then follow 05b §8: infx (C3), outfx (C4), PCM (C5), seq (C6), core (C7),
bring-up/board ops (C8).

## 5. Opt-in probe checklist for one card

Pick **Z SE (`0028`)** first if it is available: one PCI/codec ID, the Z
pin/DAC map, no ACM bundle and no DBpro. If only a Z (`0023/0024/0027`) is
available, use the same sequence with the Z descriptor.

Minimal safe sequence:

1. **Keep the module `id_table` unchanged.** Do not add `0028`/`0023`/
   `0024`/`0027` yet; bind only through `driver_override`/`new_id`. This
   preserves the in-tree `snd_hda_intel` + `ca0132` fallback when the
   override is removed.
2. **Add one opt-in parameter.** `z_family` (bool, default 0, 0444) or a
   BDF list; refuse every Z candidate when it is off. Keep the ZxR `0033`
   path as it is.
3. **Replace `zxr_pci_match()`** (`creative_core.c:303-306`) with a
   `z_candidate()` that returns true for ZxR always, and for
   Z/Zx/Z SE only with opt-in or an explicit override. Do not let a Z
   candidate fall through to `creative_board_lookup()`’s AE default.
4. **`creative_board_lookup()`** (`creative_core.c:308-360`): replace the
   Z/Zx/Z SE refusal (`:354-362`) with the same BAR0/BAR2 checks used for
   ZxR. Return the Z layout only after the opt-in check; log the selected
   card and the opt-in.
5. **Probe board assignment** (`creative_core.c:3952-3957`): add the Z
   branch **before** the `else` that assigns `creative_board_ae9`. Use the
   descriptor-selected board, not a single `creative_board_z` with the
   wrong `.subsys`. If no board/ops exists, return `-ENODEV` before
   `snd_card_new`.
6. **Early bus-master**: `creative_core.c:3912-3913` currently sets
   `pci_set_master()` for every non-ZxR candidate. A Z bring-up that mimics
   `zxr_hda_start()` must defer it; make the condition family/board based,
   not `zxr_candidate`.
7. **Bring-up**: use a Z `bringup` op that performs reset → CORB/RIRB →
   codec vendor/SSID read → confirm the descriptor’s `codec_ssid` →
   firmware → **stop**. Do not run pin configs, output relays, effects or
   capture on the first probe commit.
8. **Refuse on mismatch**: if the codec SSID does not match the descriptor,
   log one line and return `-ENODEV` before `snd_card_new`/routing. Never
   fall back from codec to PCI at this point (fix `z_family_select()`).
9. **Minimal card**: `snd_card_new`, name/driver id from the descriptor,
   PCM 0 stereo at 48 kHz only, `Master Playback Volume` and
   `Master Playback Switch`. No SBX/EQ/CV, no optical, no capture, no
   jack/600 Ω, no Direct. Reuse the generic CORB/DSP/PCM engine, not AE
   controls.
10. **Interrupts**: request the IRQ and set `irq_registered` only after
    `snd_card_new`; use the Z `irq_streams` op for capture bits later. A
    first probe commit can run without interrupts if playback uses the
    existing period path, but the ZxR path uses IRQs; decide and document.
11. **Rollback**: `modprobe -r snd-hda-codec-creative`, remove the
    `driver_override`, `echo 0000:xx:00.0 > /sys/bus/pci/drivers/.../unbind`
    if needed; never leave a Z card claimed by a half-built driver.
12. **Test ladder**: probe/dmesg → `aplay -l`/`/proc/asound/cards` →
    `tests/z-family-smoke.sh` → 48 kHz stereo → 44.1/96/192 if advertised →
    Master volume/mute → 10 reloads → suspend/resume. Only then add
    output select, capture, optical, effects.
13. **Acceptance gate**: ZxR full acceptance must stay green; the new card
    must PASS the smoke/probe test or SKIP with a missing-hardware reason,
    never FAIL; no AE control names (`Head Unit *`, `DAC Filter`,
    `Line Out Virtualization`, `Direct Mode Switch`) may appear.

## 6. AE/Z leak analysis

### AE code into Z

| Leak | Where | Why |
| --- | --- | --- |
| Caps bit aliasing | `z.h:20-30` vs `creative_board.h:18-43` | Z bits 0..9 are AE caps; `creative_has()` cannot tell them apart |
| AE controls from generic caps | `creative_core.c:4098-4110` | `INPUTS`, `ES9038`, `SBX`, `CV` gate AE mic/DAC-filter/FX/CV code |
| AE bring-up fallback | `creative_core.c:4050-4053` | Z board has no `bringup` op, so `creative_hw_bringup_retry()` (AE) runs |
| AE PCM fallback | `cards/common/pcm.c:3843-3905` | no `pcm_init` op on Z board → `creative_pcm_init()` creates AE-9 PCM 0/1/2/3 plus optical |
| AE board assignment | `creative_core.c:3952-3957` | a non-ZxR Z candidate falls through to `creative_board_ae9` |
| AE board ops table | `creative_board.h:70-120` | all fields are AE hooks; Z must add its own or keep them NULL until a Z op exists |
| AE-only caps in Z data | `z_cards.c:36-41, 80-88` | `CAP_SBX/CV/SPK_SETUP/EQ_ALONE` and aliases activate AE paths |

### Z code into common

| Leak | Where | Why |
| --- | --- | --- |
| `zxr.h` included by common | `creative.h:30` | common chip structure owns ZxR state/prototypes |
| `creative_is_zxr()` in common | `creative.h:593` | a card pointer test in the generic header |
| `creative_zxr_*` prototypes | `creative.h:571-591` | card API in the generic header |
| `ZXR_*` constants used by `pcm.c` | `cards/common/pcm.c:3032-3043, 3182, 3220` | generic PCM knows ZxR slots/DBpro |
| WUH constants in `zxr.h` | `zxr.h:16-17` | generic PCM uses them |
| Z-specific state in common | `creative.h` `struct zxr_state zxr` | if not split, common carries DBpro/ACM fields |

### Z data into common

- `z_cards.c` is family-owned, but `creative_board_z/_zx/_zse` are defined
  there and would need to be referenced from common selection; keep the
  selection in `cards/z/z_family.c` or a board lookup op, not in
  `cards/common/`.
- `z_family_select()` returns a descriptor but no board; if common calls
  it, common would need `cards/z/z.h` (acceptable only via a forward
  `struct z_card_desc` and an opaque pointer).

## 7. Unknowns / gates

- `Z_CAP_192KSR` on Z/Zx/Z SE: 04 §10.3 says “both, different pin”, but
  the Z GPIO map in 04 §5 does not prove the 192 kHz function. Treat as
  `[?]` until measured.
- `Z_CAP_FRONT_PANEL` on Z/Z SE: 04 §3 says header present, 04 §10.3 lists
  only Zx/ZxR. The cap’s meaning (header vs ACM bundle) must be defined.
- Z/Zx/Z SE `pincfgs`, output GPIO values and DAC2PORT come from INF20 and
  the in-tree `QUIRK_SBZ`, but no Z hardware capture exists
  (`03-hda-verbs.md` §0). They are descriptor data, not verified behavior.
- ZxR firmware name/marker for Z/Zx/Z SE: 01 §7.4 shows a per-card image
  selector; 04 §1 calls the DSP image family-shared. A/B required.
- `0010` PCI subsystem: 01 says legacy Recon3D, 04 says possible Z
  candidate. Current code keeps `OTHER`; keep it that way.
- Z/Zx/Z SE 6-channel What U Hear, Direct endpoint, ACM detection and
  optical pin (`0x0c` vs `0x0d`) are still `[?]`; do not set caps for
  them until the card-specific test exists.

## 8. Sources

- `cards/z/z.h:12-141`, `cards/z/z_cards.c:10-143`,
  `cards/z/z_family.c:5-7`.
- `cards/common/creative_board.h:18-48, 70-136, 154-165`.
- `creative_board_id.c:20-29, 58-68, 92-127`.
- `creative_core.c:303-306, 308-362, 3896-3957, 4050-4110, 4248-4271`.
- `cards/common/creative.h:27-30, 567-593`.
- `cards/common/pcm.c:3838-3905`.
- `cards/z/zxr/zxr_core.c:2218-2228`,
  `cards/z/zxr/zxr_seq.c:155-202`.
- `docs/dev/reverse/05-z-family-plan.md` §§2-5, 8-10;
  `05b-zxr-split-map.md` §§1, 8-12;
  `04-hardware.md` §§1, 3, 5-6, 9-10;
  `03-hda-verbs.md` §0;
  `01-windows-packages.md` §3.3, §7.4.
