# 05g — C1b/C2 review and C3–C8 extraction plan

Status: read-only review/plan, 2026-12-06. No driver source changed, no
QEMU/VM. Build check: `make -j4` passes at `d095ec4`; hardware acceptance
was not run by this workstream.

Basis: `sb-refactor` at `d095ec4` (`z: move the firmware policy to
cards/z/z_dsp.c (C2)`), after `934b06c` (C1b).

## 0. What was checked

- `05e-c1b-split.md` field tables and C1b/C2 instructions.
- `git show 934b06c` and `git show d095ec4`.
- Current `cards/z/z.h`, `cards/z/zxr/zxr.h`,
  `cards/z/zxr/zxr_core.c`/`zxr_pcm.c`/`zxr_seq.c`/`zxr_outfx.c`/
  `zxr_infx.c`, `cards/z/z_dsp.c`, `cards/common/creative.h`,
  `cards/common/dsp.c`, `cards/common/pcm.c`, `creative_core.c`.
- Access inventory:
  `grep -Rno "chip->[z]x\?[rz]\.[A-Za-z0-9_]*"` and `ctags -x
  --c-kinds=f` on the ZxR files.

## 1. C1b verification

### 1.1 What matches 05e

| Item | Result | Evidence |
| --- | --- | --- |
| `struct zxr_state` exists in the card header | **pass** | `cards/z/zxr/zxr.h:27-43` |
| 15 card fields are in `struct zxr_state` | **pass** | `zxr.h:28-42` |
| `struct z_state` has the family fields | **pass for the 41 active fields** | `z.h:119-194` |
| chip has separate `z` and `zxr` fields | **pass** | `creative.h:571-572`; union removed |
| family accesses use `chip->z` | **pass** | 431 accesses; inventory §2 |
| card accesses use `chip->zxr` | **pass** | 96 accesses; inventory §2 |
| build | **pass** | `make -j4` at `d095ec4` |

### 1.2 C1b mismatch: the 15 card fields were not removed from `z_state`

`934b06c` changed `zxr.h`, `creative.h` and all call sites, but **did not
touch `cards/z/z.h`** (`git show --stat 934b06c` lists no `z.h`). As a
result `struct z_state` still contains the card-only fields:

| Duplicate field group | Still in `z.h` | Also in `zxr.h` |
| --- | --- | --- |
| DBpro optical | 127-130 | 28-31 |
| Direct | 136-137 | 32-33 |
| 600 Ω | 147-152 | 34-37 |
| line-in | 166-167 | 38-39 |
| DBpro counters | 190-192 | 40-42 |

The access split is correct (no `chip->z.<card>` uses were found), so this
is dead state rather than a behavior bug. It does mean C1b is not the
“41-field `z_state`” promised by 05e; it is still 56 fields, and
`z.h:118` still says “chip->zxr is the temporary alias”.

**C2b cleanup (do before C3):** delete `z.h:127-130,136-137,147-152,
166-167,190-192` (and their comments), change the `z.h:118` comment to
remove the alias wording, build, and run the ZxR gate. No call-site change
is needed; `grep -rn 'chip->z\.\(optical_ready\|direct_hp\|hp_gain\|line_in\|dbpro\)'`
must be empty first.

### 1.3 Other C1b observations

- `struct z_state` still contains the `dbpro_*` counter comment
  (`z.h:186-189`), which belongs with the card fields in `zxr.h`.
- The `reneg_runtime` field stays family (`z.h:155`), as planned for the
  output state machine.
- `z.h` forward declarations are now before the `z_card()` prototypes
  (`z.h:234-241`), and `z_has_cap()` is present (`z.h:243-248`), so C1a’s
  self-containment gap is fixed.

## 2. C2 verification

### 2.1 What matches

- `zxr_dsp.c` is gone; `cards/z/z_dsp.c` exists and is included by
  `cards/common/dsp.c:3031`.
- `z_load_firmware()` is declared in `z.h:241` and called by
  `zxr_bringup()` (`zxr_core.c:2058`).
- The firmware name/ready marker now come from `z_card(chip)` with
  `ctefx.bin`/`0x40004` fallbacks (`z_dsp.c:16-35`).
- `creative_zxr_load_firmware()` was removed from `creative.h` and the
  old `zxr_dsp.c` include is gone.

### 2.2 C2 mismatches and gaps

| 05e C2 plan | Actual C2 | Effect |
| --- | --- | --- |
| move to `cards/z/z_core.c` | new `cards/z/z_dsp.c` | not the target layout; extra family file |
| export three generic DSP helpers | still uses the static `dspio_send`, `dspxfr_image`, `dsp_set_run_state`, `fls_image_check` because `dsp.c` includes `z_dsp.c` | no generic API; keeps the unity-build approach |
| firmware name/marker from descriptor | `z_card(chip)` is used, but `creative_board_zxr` has no `.z` | **ZxR gets NULL descriptor** |

The last row is the important one: `creative_board_zxr`
(`cards/z/zxr/zxr_core.c:2222-2228`) still has no `.z`, so on the only
working card `z_card()` returns NULL. `z_fw_name()`/`z_fw_ready()` fall
back to `ctefx.bin`/`0x40004` (correct), but `z_fw_tag()` returns
`"Z-family"` instead of `"ZxR"` (`z_dsp.c:30-35`). C2 is therefore
behaviorally safe but its descriptor path is unexercised and the ZxR log
tag regresses.

**C2b fix:** add `.z = &z_cards[5]` to `creative_board_zxr`, or a
card-owned descriptor, before C3. That also makes `z_has_cap()` usable on
ZxR.

### 2.3 C2 decision for C3–C8

Keep the `z_dsp.c`/`dsp.c` unity-build approach. It is safer than exporting
four private FLS helpers and does not need `z_core.c` to own firmware. The
rest of the extraction plan below follows the family files but adds
`z_dsp.c` as the firmware home.

## 3. C3–C8 extraction plan

Each group ends with `make -j4` and a ZxR acceptance gate. “Gate A” is
`tests/zxr-acceptance.sh --read-only` plus the `amixer -c ZxR scontrols`
diff; “Gate B” is
`tests/zxr-acceptance.sh --with-hardware --release-pipewire` plus the
SBC/AudioMon suites. Z is still refused during all six groups; no new card
binds.

### C3 — InFX to `cards/z/z_fx.c`

Source: `cards/z/zxr/zxr_infx.c` (440 lines).

| Lines | Group | Destination |
| --- | --- | --- |
| 4-16 | CV/MicEQ request constants | `z_fx.c` |
| 25-26 | MicEQ gain limits | `z_fx.c` |
| 28-36 | `zxr_infx_defaults` | `z_fx.c` (card profile can override later) |
| 38-81 | voice switch/changed/param/morph | `z_fx.c` |
| 95-117 | `zxr_miceq_apply` | `z_fx.c` |
| 119-168 | `zxr_program_voice` | `z_fx.c` |
| 170-199 | reroute/switch | `z_fx.c` |
| 201-253 | `zxr_apply_infx` | `z_fx.c` |
| 255-381 | range/info/get/put | `z_fx.c` |
| 383-436 | control macros/table | `z_fx.c` |

Include change: `cards/z/zxr/zxr_core.c:576` `#include "zxr_infx.c"` →
`#include "../z_fx.c"`. The file is still in the core TU, so `zxr_read`,
`zxr_scp`, `chip->z` and the card state remain visible. No generic export
is needed in this step.

Card split: keep `zxr_infx_defaults` as the generic default; add a
`z_card_desc` bit/table only when a Z card proves a different default.
Gate B (mic/InFX controls are the main risk).

### C4 — OutFX to the same `z_fx.c`

Source: `cards/z/zxr/zxr_outfx.c` (1080 lines).

| Lines | Group | Destination |
| --- | --- | --- |
| 6-17 | `zxr_outfx_type`, `zxr_outfx_param` | `z_fx.c` |
| 22-75 | EQ/SBX/speaker request constants | `z_fx.c` |
| 77-109 | speaker/outfx state and `struct zxr_outfx` | `z_fx.c` (z.h keeps only the forward declaration) |
| 111-240 | params, Scout, SV, speaker names/configs, EQ curves/ranges | `z_fx.c` |
| 242-355 | init, EQ preset, on/off, X-Bass, speaker/headphone config | `z_fx.c` |
| 358-541 | LFE/delay/tuning/scout/switch helpers | `z_fx.c` |
| 544-688 | apply/bypass/restore/config | `z_fx.c` |
| 696-1017 | work handler, info/get/put, speaker locked put | `z_fx.c` |
| 1019-1080 | add controls | `z_fx.c` |

Include change: remove `cards/z/zxr/zxr_core.c:577`
`#include "zxr_outfx.c"`; C3 already includes `z_fx.c`. Move the
`zxr_outfx` prototypes (currently declared before the includes at
`zxr_core.c:570-574`) with the functions.

Card hooks: `zxr_spk_delay_val` (`:368-374`) uses
`z_card(chip)->calib_delay_us` instead of the 220 µs constant; ZxR
descriptor stays 220, Z/Zx/Z SE 198. `zxr_outfx_init` takes its default
output/speaker layout from the descriptor when that data exists.

Gate B (SBX/EQ/speaker controls).

### C5 — PCM engine to `cards/z/z_pcm.c`

Source: `cards/z/zxr/zxr_pcm.c`; new family file `cards/z/z_pcm.c`; card
remainder `cards/z/zxr/zxr_pcm.c`.

Family ranges:

| Lines | Group |
| --- | --- |
| 9-81 | capture/direct/optical device constants, chmaps, `zxr_pcm_hardware` |
| 87-173 | path/base/configured/ready/format, rate/channel rules |
| 175-341 | open/close |
| 343-419 | stop SD, stop playback, ADC verb, fence |
| 424-564 | retain/release/free BDL, BDL fill/entries/max |
| 581-893 | hw_params/hw_free/prepare/trigger/pointer/ops |
| 895-934 | What U Hear PCM |
| 1044-1081 | `creative_zxr_pcm_init`: family PCM 0 base and card add hook |

Card ranges (stay `zxr_pcm.c`):

| Lines | Group |
| --- | --- |
| 936-1042 | DBpro optical availability, DBpro input/capture init, optical PCM 4/5 |
| 1083-1208 | DBpro optical clear/error/setup/shutdown, `zxr_xcaps`, xcap desc |

Include change: `cards/common/pcm.c:3923` changes from
`cards/z/zxr/zxr_pcm.c` to `cards/z/z_pcm.c`; `z_pcm.c` ends with
`#include "zxr/zxr_pcm.c"` so card functions keep the generic statics.

Split `creative_zxr_pcm_init`: family creates PCM 0 and calls a card
`pcm_add`/`pcm_init` hook; ZxR adds PCM 4/5 and DBpro PCM 3/6; Z adds PCM
2/3/4 later. Do not create Z optical PCMs in this step.

Gate B (playback/capture/DBpro).

### C6 — Sequences to `cards/z/z_seq.c`

Source: `cards/z/zxr/zxr_seq.c`; new family file `cards/z/z_seq.c`; card
remainder same file.

Family ranges:

| Lines | Group |
| --- | --- |
| 6-97 | BAR2 init, chip status, param/rate/8051/PLL, output pin, mute pins |
| 114-142 | init verbs |
| 167-202 | pin-config applier (table stays card) |
| 204-468 | clocks, power, capture prepare, wake node/mic, require D0, wake codec |
| 470-473 | wake node |
| 481-518 | wake mic / group D0 / wake codec |
| 538-619 | `zxr_prepare_codec` |
| 621-1024 | stream/SCP, monitor, speaker mute, WUH prepare/release, routes, DSP ref, mic boost/capture |
| 1106-1215 | mic direct/setup, capture recovery, InFX enable |
| 1361-1412 | stream constants, idle queue/refs, playback route stop |
| 1476-1500 | playback route |
| 1617-1643 | processed route/restore |
| 1645-1682 | route init |

Card ranges:

| Lines | Group |
| --- | --- |
| 104-111 | `zxr_force_amps_off` GPIO values |
| 155-165 | `zxr_pin_configs[]` |
| 475-479 | DBpro wake wrapper |
| 519-536 | `zxr_pmr1` |
| 1038-1104 | DBpro line-in |
| 1217-1359 | headphone/RCA/speaker output router |
| 1502-1615 | Direct clock/copy/route |

Include order: `cards/z/zxr/zxr_core.c:575` becomes
`#include "../z_seq.c"`; `z_seq.c` ends with
`#include "zxr/zxr_seq.c"` for the card functions. Prototypes for the
card router (`zxr_setup_output`, `zxr_mute_pins`, `zxr_apply_output`) stay
visible before the includes. C7 moves the whole sequence into `z_core.c`.

Gate B (codec bring-up, routes, capture, output).

### C7 — Core to `cards/z/z_core.c`

Source: `cards/z/zxr/zxr_core.c`; new family `cards/z/z_core.c`; card
remainder `cards/z/zxr/zxr_core.c`.

Family ranges:

| Lines | Group |
| --- | --- |
| 81-118 | read/write/chip verb and codec ID |
| 247-417 | DAC/master volume, mixer-ready, master switch |
| 483-568 | jack sample/present, route/output valid, capture xrun/unprepare |
| 579-661 | bind/unbind playback (direct branch via card hook) |
| 663-976 | playback format debugfs, cmd debugfs, node/SD/state debugfs |
| 1036-1049 | debugfs init |
| 1051-1228 | output state machine/apply/output control |
| 1315-1321 | Output Select kcontrol |
| 1329-1363 | headphone jack control |
| 1381-1509 | mic monitor switch/level |
| 1511-1542 | add playback controls |
| 1648-1810 | mic boost/capture controls |
| 1868-1923 | capture control table/add controls |

Card ranges:

| Lines | Group |
| --- | --- |
| 76-79 | `zxr_direct_pin` |
| 126-245 | DBpro present/ready, ZxR identify |
| 419-475 | GPIO command, 600 Ω relay/apply/notify |
| 984-1033 | debugfs jack (ACM/rear pins) |
| 1231-1313 | Direct Output control |
| 1544-1646 | 600 Ω control |
| 1827-1864 | DBpro line-in mute |

Include order after C7: `cards/z/z_family.c` includes `z_core.c`, which
includes `z_seq.c` and `z_fx.c`; then card `zxr/zxr_core.c` (or the new
`zxr/zxr.c`) provides the hooks. Keep the existing prototypes for the
card functions above the includes.

Gate B (controls/output/volume). This is the largest step; split into
C7a (verbs/volume/jack), C7b (bind/unbind/output), C7c
(debugfs/controls) if review size matters, with a build after each.

### C8 — Bring-up and board ops

Move from `zxr_core.c`:

| Lines | Symbol | Destination |
| --- | --- | --- |
| 1925-1937 | `creative_zxr_hold_reset` | `z_core.c` (family) |
| 1939-1978 | `zxr_hda_start` | `z_core.c` with card identify hook |
| 1980-2125 | `zxr_bringup` | `z_core.c` with card hooks |
| 2127-2216 | `zxr_shutdown` | `z_core.c` with card hooks |
| 2218-2220 | `zxr_ops` | card `zxr.c` |
| 2222-2228 | `creative_board_zxr` | card `zxr.c` |

Add board ops needed by the root/family:
`bringup`, `shutdown`, `add_controls`, `add_playback_controls`,
`debugfs_init`, `irq_streams`, `suspend`, `resume`, `release`,
`xcap_desc`, `xcap_idx_for_device`, `spdif_cad`, `spdif_stream_idx`,
`strict_verbs`/quirks. `pcm_init`, `controls_add`, `state_show`,
`quiesce`, `probe_done`, `unsol`, `rirb_irq`, `cancel_works` already exist.

C8 also adds the `.z` pointer to `creative_board_zxr` (C2b) and the Z/Zx/Z
SE board ops tables (initially only `pcm_init` for the first probe).
Root `creative_is_zxr()` conversion is **C9**, not C8; C8 must leave the
Z path refused.

Gate B; additionally `tests/z-family-smoke.sh` must still SKIP without a
Z card.

## 4. Before the first Z SE probe

Minimum code path, in order:

1. **C2b:** remove the 15 duplicate card fields from `z_state`; add
   `.z = &z_cards[5]` to `creative_board_zxr`.
2. **C5, C6, C7, C8:** PCM engine, sequences, core volume/jack/controls,
   bring-up/board ops. C3/C4 can land after the probe only if the minimal
   bring-up does not call `zxr_apply_output`/outfx; the safest sequence is
   all C3–C8 first.
3. **Board selection:** `creative_board_zse` gets `.z = &z_cards[4]` and
   an ops table; `z_family_select()` is called after the codec SSID read;
   a Z SE candidate is accepted only with the opt-in. `creative_board_z`
   still needs the 0024/0027 descriptor issue fixed
   (`05d-c0-c1.md` §2.2), but Z SE has one ID and avoids it.
4. **Opt-in:** add `z_family` (bool, default 0) or an equivalent
   `z_cards` option; keep the module `id_table` unchanged and use
   `driver_override`/new_id for the first probe. Do not add 0028 to the
   id_table yet.
5. **Root:** `creative_board_lookup()` Z case must accept the candidate
   after the opt-in; `creative_probe()` must assign the Z SE board before
   the `else` that installs `creative_board_ae9`; `pci_set_master()` must
   not be unconditional for a Z candidate (`creative_core.c:3912-3913`).
6. **Bring-up:** reset → CORB/RIRB → codec vendor/SSID `11020028` →
   `ctefx.bin` → base clocks/pins from the Z SE descriptor → stop. No
   DBpro, no ACM, no FX, no optical, no capture.
7. **Minimal card:** PCM 0 stereo at 48 kHz, `Master Playback Volume`,
   `Master Playback Switch`; default output/pins from the descriptor.
   No `Output Select`/Direct unless the descriptor says so; no AE
   controls.
8. **Test:** `dmesg` codec/DSP lines, `aplay -l`, PCM 0 48 kHz, volume/
   mute, 10 reloads, `tests/z-family-smoke.sh`; then suspend/resume.
9. **Config:** keep all Z udev/modprobe files inactive; probe manually via
   `driver_override`. Only after this passes enable the 89/profile stage.

Opt-in sequence (manual first probe):

```sh
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative z_family=1
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
echo snd-hda-codec-creative | sudo tee /sys/bus/pci/devices/$BDF/driver_override
echo $BDF | sudo tee /sys/bus/pci/drivers_probe
dmesg | tail -40
```

Rollback: unbind our driver, remove `driver_override`, let
`snd_hda_intel`/`ca0132` bind; do not delete firmware or mixer state.
Z SE in-tree fallback is `[?]` (05f §3); warn if no in-tree driver binds.

## 5. Remaining `creative_is_zxr()` / `ZXR_*` audit

At `d095ec4`:

| Area | Count | Locations |
| --- | --- | --- |
| `creative_is_zxr()` in `cards/common` | 32 | `corb.c` 2, `dsp.c` 7, `pcm.c` 22, `creative.h` 1 |
| `creative_is_zxr()` in root | 18 | `creative_core.c` 3986, 4050, 4057, 4073, 4086, 4090, 4126, 4151, 4162, 4197, 4248, 4260, 4271, 4342, 4482, 4523, 4563, 4595 |
| `ZXR_*` in common | 11 | `pcm.c` 3010, 3032, 3033, 3044-3047, 3209, 3220, 3232, 3323 |
| `ZXR_*` in root | 6 | `creative_core.c` 43, 275 (`CREATIVE_SUBSYS_ZXR_PCI`), 4264-4269 (DBpro IRQ) |
| `chip->zxr` in common | 1 | `pcm.c:750` (`optical_nonaudio`) |
| `creative.h` card include | 1 | `creative.h:30` includes `zxr.h`; `struct zxr_state` embedded at `:572` |

C3–C8 do not remove these; C9 (root/common conversion) does. C5/C7 must
move the `ZXR_XCAP_*`/`creative_zxr_*` calls behind the `xcap_*` ops, and
C6/C7 must move the IRQ/capture bits behind `irq_streams`.

### AE-cap fallback risk

- Z board `.caps` is 0 (`z_cards.c:137,146,155`), so
  `creative_has(chip, CREATIVE_CAP_*)` is false once a Z board is
  installed. C0 removed the aliasing.
- `creative_has()` returns true when `chip->board == NULL`
  (`creative_board.h:165`); a path before board selection takes the AE
  branch.
- Z boards still have `.ops = NULL`. If selected, `creative_has_op()` is
  false and `creative_hw_bringup_retry()`, `ae_controls_add()` and
  `creative_pcm_init()`’s AE fallback run
  (`creative_core.c:4050-4053,4095-4110`; `cards/common/pcm.c:3843-3905`).
  This is the biggest remaining risk for the first probe; C8 must provide
  Z ops before `creative_board_lookup()` accepts a Z card.
- `creative_probe()` still assigns `creative_board_ae9` for any non-ZxR,
  non-AE7 candidate (`creative_core.c:3952-3957`); Z is refused before
  that today, so no runtime leak.
- C2’s `z_card(chip)` returns NULL on ZxR until `.z` is added; C3+ must
  not rely on `z_has_cap()` there.

## 6. Gates and rollback

After each C3–C8 group:

```sh
make -j4
tests/zxr-acceptance.sh --read-only
# with the card and desktop stack released:
tests/zxr-acceptance.sh --with-hardware --release-pipewire
cd ../sbc && python3 -m unittest discover -s tests -q
cd ../audiomon && python3 -m unittest discover -s tests -q
```

Checks:

- `dmesg` has no new `WARNING`/`BUG`; `ZxR: main codec confirmed`,
  `ZxR: DSP ready (...)` unchanged (after C2b the tag is `ZxR` again).
- `amixer -c ZxR scontrols` byte-identical to the pre-step golden list.
- `debugfs state` unchanged; no BDL/DMA leak.
- Baseline: 287 PASS / 0 FAIL, SBC 612, AudioMon 149 (or current
  documented baseline).

Rollback: C3–C8 are one commit per group; revert the last group. C2b is
independent. No persistent state/format changes; rebuild/reload. Keep Z
refused until C8/C9 and the first probe are green.

## 7. Sources

- C1b/C2: `git show 934b06c`, `git show d095ec4`; `z.h:118-194`,
  `zxr.h:26-43`, `creative.h:571-572`.
- Firmware: `z_dsp.c:11-117`, `dsp.c:3031`, `zxr_core.c:2058`,
  `creative_board_zxr` at `zxr_core.c:2222-2228`.
- Extraction ranges: `ctags -x --c-kinds=f` on
  `cards/z/zxr/zxr_core.c`, `zxr_pcm.c`, `zxr_seq.c`,
  `zxr_outfx.c`, `zxr_infx.c` at `d095ec4`.
- Prior plan: `05e-c1b-split.md` §§2-4, `05b-zxr-split-map.md` §§2-12,
  `05d-c0-c1.md` §§2-5, `05f-z-config-plan.md` §§3-7.
