# Z-family readiness

Status: evidence dashboard, 2026-12-06. Read-only on driver source; no QEMU.
Basis: source tree `6fb1b2b` (`z: move ZxR data to cards/z/zxr/zxr_data.c
(R3 data)`); docs `ed0967a` and later docs/test-only commits. C7b/C7c are
committed in `5b840f3`, R1 in
`71e446d`, R3 data in `6fb1b2b`. The audit at this basis is **FAIL, 165**
offending lines (163 token + 2 include), down from 183 after R1. The R3
function/helper move, the include-order move and R5 remain. C6c+C8b is still
a proposal (`02o`) against `71e446d`, not this basis, and needs a rebase over
R3 data. No driver source was edited for this report; no QEMU/VM.

This page separates **implemented/verified** from **planned/pending**.
Descriptors, plans, stubs and clean builds are not support.

## 1. Current state

| Area | Commit/state | Status |
| --- | --- | --- |
| Z family data/caps | `3e234be`, `6d60386` | descriptors/board data |
| C1b state split | `934b06c` | family/card state split |
| C2 firmware | `d095ec4` | `z_dsp.c` |
| Type verbs | `9b484f9`, `584bd57` | 37/20 dword tables in `z_seq.c` |
| Route/BAR2/GPIO | `4fddf9b` | `cards/z/z/z_route.c` |
| C3 InFX | `e9139c0` | `z_fx.c` |
| C4 OutFX | `077d3bc` | `z_fx.c` |
| C5 PCM split | `0c554f0` | `z_pcm.c`, `struct z_pcm_profile`, `z_pcm_init_base` |
| C6a seq prefix | `eeeb096` | `z_seq.c` prefix |
| C6b1 seq helpers | `9303988` | stream/SCP/monitor/InFX helpers |
| C6b2 capture/routes | `2d64fe7` | capture/mic/WUH and route helpers in `z_seq.c`; `struct z_seq_hw`/`z_seq_ops` added; only the ZxR row has `seq_hw` |
| C7a core verbs/volume | `1399292` | `z_core.c` verbs + master volume/switch |
| C7b/C7c jack/controls | `5b840f3` | jack/validity/bind/unbind/output state, debugfs/monitor/capture controls in `z_core.c` |
| R2 rename | `b358a62` | family `zxr_*` functions/types → `z_*`; audit 688 |
| R1 rename | `71e446d` | family `ZXR_*` macros/enums → `Z_*`; audit 183 |
| R3 data move | `6fb1b2b` | ZxR pincfg/optical/seq_hw/PCM/InFX/OutFX/EQ/scout/speaker data → `cards/z/zxr/zxr_data.c`; audit 165 |
| C8a opt-in/select | `4622b3a` | `z_family`, Z SE board selection |
| z_probe_ready | `2810bf4` | bitmask parameter; last observed host value 8 (ZxR only) |
| z-enable guard | `fe412d2` + 05q | requires the selected card's `z_probe_ready` bit |
| z-enable install | `81057cf` | `ae9-z-enable` packaging helper |
| Z SE skeleton | `da45c0f` + C8a | `zse_pcm_init` uses C5; bring-up/controls are stubs |
| R3 remainder | not committed | card-only helpers/macros, descriptor row, `z.h` externs and the two direct includes |
| R5 | not committed | `creative_zxr_*` family API rename or audit exemption |
| C6c | proposal `02o` only | remaining `prepare_codec`/`route_init`/pin-config hooks and Z SE `seq_hw` data; based on `71e446d`, needs R3 rebase |
| C8b | proposal `02o` only | real Z SE bring-up/PCM0/Master controls; based on `71e446d`, needs R3 rebase |
| C8c | not in `02o` | probe hardening, refusal paths, S1/S2 |

R3 data is applied as `6fb1b2b`. It moved the ZxR tables/profiles/defaults
and the Rear RCA line-in control into `cards/z/zxr/zxr_data.c`, deleted
`zxr_fx.c`, and left the descriptor pointer/ops entries in `z_cards.c`. The
audit moved **183 → 165**: `z_cards.c` 9 → 6, `z_core.c` 91 → 89,
`z_fx.c` 50 → 37; `z_pcm.c`, `z_seq.c`, `z.h` and both direct includes are
unchanged. It is a data/ownership move, not a behavior change.

The remaining 165 are **72 card-only uppercase + 62 card-only lowercase +
29 `creative_zxr_*` + 2 includes**. R3's function half must clear the 134
card-only token lines and the includes; R5 clears the 29 family-API lines.
Until both land the audit is FAIL, and a clean build is not support.

C6b2 is applied: it moved the capture/mic/WUH and route group into
`cards/z/z_seq.c`, added `struct z_seq_hw`/`struct z_seq_ops`, and filled
`seq_hw` for the ZxR only. The Z/Zx/Z SE descriptor rows still have
`.seq_hw == NULL`; family helpers that need pin/stream data therefore
cannot bring those cards up. `seq_ops` is declared but not consumed yet;
C6c is the commit that wires the remaining `prepare_codec`/`route_init`
hooks.

C8b/C8c are not in the committed basis. The Z SE probe selects
`creative_board_zse`, reaches `zse_bringup()`, and fails with
`-EOPNOTSUPP`; no ALSA card is created.
`z_probe_ready` was last observed as **8** (ZxR): `z=no zx=no zse=no`.
That proves the signal is live, not that Z SE is ready. It was not re-read
for this report (no hardware run).

R2 (`b358a62`) is a pure rename: 200 identifiers / 939 lines, no statement,
value, mixer-name or ABI change. R1 (`71e446d`) is likewise a pure rename
(550 family macro/enum occurrences). The R3 data commit message records
**74 controls and 293 acceptance PASS**; the same run is reported to have
**PipeWire sinks OK**. That run was not repeated for this report and all
three results are **unverified**; the last independently recorded full
acceptance is 288 PASS at `9b484f9`. None of R2/R1/R3 changes any card's
readiness by itself.

## 2. Per-card matrix

| Card | PCI / codec | State | Evidence | Blocking item |
| --- | --- | --- | --- | --- |
| **ZxR** | `0012:0033` / `11020033` (+ DBpro `003F`) | **implemented, regression baseline** | R3 data commit message records 74 controls/293 acceptance PASS; the reported run has sinks OK, but all are **unverified** here; source audit at `6fb1b2b` is FAIL 165; last independently recorded full acceptance 288 PASS at `9b484f9`, not rerun after C3–C7/R2/R1/R3 | rerun full acceptance at `6fb1b2b`; R3 remainder + R5 audit debt |
| **Z SE** | `0012:0028` / `11020028` | **scaffolding; PCM0 base wired, no probe** | C8a selects it; C5 `zse_pcm_init` calls `z_pcm_init_base`; C6b2 family helpers exist but Z SE `seq_hw` is NULL; `zse_identify`/`zse_bringup`/`zse_controls_add`/`zse_shutdown` are stubs; bit 4 clear; no card | C6c+C8b rebased over R3, C8c; then S1 |
| **Z** | `0012:0023/0024/0027` / `11020023/24/27` | **refused, pending** | descriptors only; `z_pci_match` accepts ZxR and (with `z_family`) Z SE only; no board ops; no `seq_hw` | after Z SE S1–S4: open 0023/24/27, board ops, family data, S1–S4 |
| **Zx** | `0012:0025` / `11020025` | **refused, pending** | descriptors only; no `cards/z/zx/` ACM code; no `seq_hw`; bit 2 clear | after Z SE S1–S4: open 0025, ACM/FP quirks, S1–S4 |

The Z SE and Z/Zx rows are deliberately refused/bounded. Do not treat a
descriptor, a build pass, or the `z_family` option as support.

## 3. Feature matrix

| Area | ZxR | Z | Zx | Z SE |
| --- | --- | --- | --- | --- |
| Identity/descriptor | done | done | done | done |
| Board/ops | ZxR path + `zxr_ops` | no ops | no ops | `zse_ops` stubs |
| Root selection | ZxR | refused | refused | `z_family` + `0028` select; stub fails |
| Family `seq_hw` data | present in `zxr_data.c` (R3 data) | absent | absent | absent; C6c/C8b required |
| Bring-up | implemented | blocked | blocked | stub |
| PCM 0 | implemented | blocked | blocked | `z_pcm_init_base` wired; untested |
| PCM 2/3/4 | implemented (ZxR map) | blocked | blocked | not wired |
| Master volume/switch | implemented (C7a) | code exists, not wired | code exists, not wired | control stub; C8b (`z_master_controls_add`) |
| Full mixer | implemented (74 reported; unverified) | blocked | blocked | blocked |
| Capture/WUH | implemented | blocked | blocked | helpers present; card path not wired |
| InFX/OutFX | `z_fx.c` + `zxr_data.c` | code, not wired | code, not wired | code, not wired |
| Optical/DDL | implemented (DBpro) | pending | pending | pending |
| Suspend/reload | implemented for ZxR | blocked | blocked | blocked |
| Config/udev | ZxR active | dormant | dormant | dormant; z-enable refuses |
| Probe test | smoke PASS (last recorded) | SKIP | SKIP | SKIP |

## 4. Next commits

R3 data is committed as `6fb1b2b` (audit 165). The next rename commits are
the **R3 remainder** and **R5**; only then can `tests/z-family-names.sh`
PASS. C6c+C8b (`02o`) is apply/build-checked over `71e446d`, **not** over R3
data, and must be rebased. No driver source was changed by this report and no
QEMU/VM was used.

### 4.1 Rename / audit

1. **R1 — family `ZXR_*` → `Z_*` (applied `71e446d`)**.
   152 distinct family names / 523 audit lines on `b358a62` in `z.h`,
   `z_core.c`, `z_fx.c`, `z_pcm.c`, `z_seq.c` and `z/z_route.c`;
   card-only `ZXR_*` and the `zxr/` call sites stay or follow the rename.
   Audit after R1: **183** (181 token + 2 include). Gate: `make -j4`; no
   behavior change; ZxR regression gate.
2. **R3 data — ZxR data to `cards/z/zxr/` (applied `6fb1b2b`)**.
   Moved `zxr_pincfgs`, `zxr_optical`, `zxr_seq_hw`, the PCM/InFX/OutFX
   profiles, EQ/scout/speaker tables and the Rear RCA control to
   `zxr_data.c`; deleted `zxr_fx.c`; the descriptor keeps its pointer/ops
   entries. Audit **183 → 165**. Gate: build; ZxR 74 controls and PCM map
   unchanged (reported, not rerun here).
3. **R3 remainder (next rename commit, e.g. `03j`)**.
   Clear the 134 card-only token lines and the 2 includes left at `6fb1b2b`:

   | File | card-only upper | card-only lower | `creative_zxr_*` | include | total |
   | --- | ---: | ---: | ---: | ---: | ---: |
   | `cards/z/z.h` | 0 | 2 | 0 | 0 | 2 |
   | `cards/z/z_cards.c` | 2 | 4 | 0 | 0 | 6 |
   | `cards/z/z_core.c` | 61 | 20 | 8 | 0 | 89 |
   | `cards/z/z_fx.c` | 6 | 27 | 4 | 0 | 37 |
   | `cards/z/z_pcm.c` | 3 | 8 | 13 | 1 | 25 |
   | `cards/z/z_seq.c` | 0 | 1 | 4 | 1 | 6 |
   | **total** | **72** | **62** | **29** | **2** | **165** |

   - `z_core.c`: move `zxr_direct_*`, `zxr_select_acm_hp`/`rca`,
     `zxr_enable_acm_hp_pins`/`rca_pins`, `zxr_line_in_mute_get/put` and
     `zxr_headphone_jack`, plus the pin/DAC/jack/capture `ZXR_*` macros,
     `ZXR_DBPRO_CAD` and the xcap indices to `cards/z/zxr/`; reach them
     through `seq_ops`/profile hooks.
   - `z_fx.c`: move the OutFX params/ranges, EQ curves/scout/names, SVM
     modes, speaker names/configs and `zxr_spk_delay_val` to
     `zxr_data.c`/`zxr_fx.c` and consume them through the card profile.
   - `z_pcm.c`: move `zxr_optical_available/setup/error_locked` and the
     xcap/line-in indices to the card folder.
   - `z_seq.c`: move `zxr_bar2_init` to the card sequence file.
   - `z_cards.c`: `Z_ZXR_Z_CAPS` and the five descriptor pointers still
     spell card names; use card-owned aliases or a card hook rather than
     moving the family table.
   - `z.h`: the `zxr_fx_profile`/`zxr_pcm_profile` externs move to
     `zxr.h`.
   - Includes: move `#include "zxr/zxr_pcm.c"` and `"zxr/zxr_seq.c"` to
     `z_family.c` only after the `pcm.o` statics/common-PCM rearrangement
     noted in `03i`; otherwise the two include hits remain.
   - Gate: `make -j4`; ZxR 74 controls and PCM map unchanged; audit forecast
     **29** (the `creative_zxr_*` lines only).
4. **R4 — audit gate**. `tests/z-family-names.sh` is **not** PASS at 165,
   and still will not be PASS at 29. Do not call the family files renamed
   until R5 (or an explicit exemption) lands.
5. **R5 — `creative_zxr_*` family API (`04n`)**. 11 functions / 29 lines,
   prototypes in `cards/common/creative.h`, callers in
   `cards/common/pcm.c`, `cards/ae/ae_fx.c`, `creative_core.c` and
   `cards/z/zxr/*`. Rename (e.g. `creative_z_*`) or add a documented
   audit exception. Naming only. This is the last 29 lines to PASS.

### 4.2 Card bring-up (C6c/C8b over R3 → C8c → S1)

C7b/C7c are already committed as `5b840f3`; they are not next.

1. **C6c — finish the family sequence API and add Z SE `seq_hw`**
   (bundled with C8b in `02o`).
   - `02o` is the combined C6c+C8b patch rebased over `71e446d` (R1+R2),
     apply/build-checked, not runtime-tested. It is **not** rebased over
     `6fb1b2b`; apply-check in the shared checkout should stop where R3
     moved `zxr_seq_hw`/`zxr_pincfgs` into `zxr_data.c`. Rebase it over R3
     data before using it.
   - Move `zxr_set_pin_configs`, `zxr_prepare_codec`, `zxr_route_init` and
     `zxr_restore_processed_route` to `z_seq.c`; replace card calls with
     `seq_ops` (`set_pin_configs`, `pmr1`, `mute_pins`, `setup_output`,
     `direct_route`, `set_dsp_ref`) plus new `direct_clock`,
     `start_streams` and `gpio_command` hooks.
   - Keep the ZxR pin table, PMR1, DBpro, line-in, output router, Direct,
     DSP-ref and card tables in `zxr_seq.c`/`zxr_data.c`.
   - Add the Z SE `seq_hw` row (pins/streams/RCA/clock values from 04b/04c).
     Without it, family paths see `NULL` and return `-EOPNOTSUPP`/skip.
   - The R2-based `02n` added 21 audit lines (709 at R2+C6c/C8b) in
     `z_bringup.c` (+9), `z_seq.c` (+8), `z_cards.c` (+6, `zxr_seq_ops`)
     and `z_core.c` (−2). The R3 rebase must re-measure: the new
     `z_bringup.c` and the Z SE `seq_hw` names are additional R3/R5
     backlog, not a clean audit.
   - Gate: ZxR bring-up/routes/capture; full acceptance; dmesg order
     unchanged (`before-reset`, `after-reset`, `after-mic-d0`, PMR1, DSP
     ready). No Z SE card is expected here.

2. **C8b — real Z SE bring-up/PCM0/Master** (same `02o`/rebase).
   - Add/consume the family helpers `z_identify_codec`, `z_hda_start`,
     `z_bringup_minimal`, `z_master_controls_add` and `z_shutdown`;
     replace `zse_identify`, `zse_bringup`, `zse_controls_add` and
     `zse_shutdown`. Keep `zse_pcm_init` (`z_pcm_init_base`, PCM 0 only).
   - Bring-up order: reset → STATESTS → `pci_set_master` → type verbs →
     CORB → identify codec vendor `11020011`/SSID `11020028` →
     `z_load_firmware` → Z SE pin config → stop.
   - Controls: Master Volume/Switch only. No DBpro, optical, capture,
     Direct or FX.
   - `z_probe_ready` is set generically after `snd_card_register()`;
     C8b must guarantee PCM0 and Master controls succeeded before that.
     C8c adds the pre-probe clear.
   - Gate: S1 (05m) on a Z SE card: codec `11020028`, `SB-ZSE`, PCM0
     **playback** at 48 kHz, Master volume/mute readback, no AE/ZxR
     controls, `z_probe_ready` bit 4 set, no WARN/BUG. `pcm0c` is SKIP,
     not PASS: the Z default profile has `pcm0_capture = false` (02n
     §6.5), so the old 05m pcm0p+pcm0c requirement is corrected.

3. **C8c — probe hardening and S1/S2**.
   - Clear the Z SE `z_probe_ready` bit before a probe. Refuse before
     `snd_card_new` for wrong subsystem, invalid BAR0/BAR2, no codec
     answer, wrong vendor/SSID, firmware failure or PCM/control failure;
     never fall back to AE.
   - Add the marker/refusal contract from 05s; keep the `z-enable` guard
     and `tests/z-enable-guard.sh` unchanged.
   - Gate: S1 + S2 (10 reloads, 5 suspend/resume), probe script PASS,
     `z-enable --status` shows Z SE ready only after S1, and ZxR
     acceptance stays green. Z SE may then move from scaffolding to
     opt-in experimental; S3/S4 still follow.

First S1/S2 sequence (manual, not via `z-enable`; only after C8b/C8c add
`z_hw_stage` and the real bring-up — `04m` is the authoritative runbook):

```sh
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative z_family=1 z_hw_stage=2
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
echo snd-hda-codec-creative | sudo tee /sys/bus/pci/devices/$BDF/driver_override
echo $BDF | sudo tee /sys/bus/pci/drivers_probe
# verify dmesg/PCM0 playback/Master and read z_probe_ready; bit 4 must be set
cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready
```

At `6fb1b2b` the skeleton has no `z_hw_stage`; this sequence is not runnable
and must not be used to fake S1. Only after S1 and bit 4 are verified may
`sudo scripts/z/z-enable --card zse` install the persistent hand-over. S2
repeats reload and suspend/resume and must restore PCM0, Master controls and
bit 4. Without hardware these stages are SKIP, not PASS.

## 5. Remaining work for Z and Zx

**Z (`0023/0024/0027`)** — after Z SE S1–S4:

1. Open the three Z subsystems in `z_pci_match` and board selection; add
   Z board ops using the same family bring-up as Z SE, without ACM/DBpro.
2. Fill the Z `seq_hw` data and keep the per-subsystem pin tables (`0027`
   has no PinConfig block and uses `z_pincfg_z27`).
3. Identify codec SSIDs `11020023/24/27`, add the Z3 controls (82-control
   golden map; 3-source `Input Select` remains `[?]`), and run S1–S4 per
   subsystem.
4. Set `z_probe_ready` bit 1 only after a Z card's PCM0/Master
   registration; until then `z-enable --card z` refuses.

**Zx (`0025`)** — after Z SE S1–S4:

1. Open `0025`; add `cards/z/zx/` for ACM/front-panel/jack quirks and the
   `Z_CAP_FRONT_PANEL` mapping.
2. Fill Zx `seq_hw`; identify `11020025`; add the 82-control map plus
   optional `Headphone Jack` only when ACM jack detect is proven.
3. Run S1–S4; set `z_probe_ready` bit 2 only after PCM0/Master
   registration. `z-enable --card zx` remains refused until then.

**Unknowns:** no Z, Zx or Z SE card is available here; `0027` PinConfig,
ACM jack wiring, 3-source `Input Select`, optical pin choice, PCM 5,
6-ch WUH, Direct and rear-jack detect remain `[?]`. Do not promote Z/Zx
from descriptors.

## 6. Evidence log

| Check | Command | Result |
| --- | --- | --- |
| Name audit at R2 | `tests/z-family-names.sh` at `b358a62` | **FAIL**: 688 offending lines (686 token + 2 include), 9 files/2 clean |
| Name audit after R1 | `tests/z-family-names.sh` at `71e446d` | **FAIL**: 183 offending lines (181 token + 2 include), 9 files/3 clean |
| Name audit after R3 data | `tests/z-family-names.sh` at `6fb1b2b` | **FAIL**: 165 offending lines (163 token + 2 include), 9 files/3 clean; 72 upper + 62 lower + 29 `creative_zxr_*` + 2 includes |
| Name audit after R3 remainder | forecast, no patch committed | 29 token lines (`creative_zxr_*` only); PASS needs R5/exemption |
| Patch apply-check | `git apply --check` | `01n` and `04k` **fail** (pre-R2); `01o`/`03i` apply on `e5da74a`; `02o` applies on `71e446d` but **not yet rebased over R3** |
| R3 data build | `make -j4` applied at `e5da74a` (03i) | rc 0 in the proposal's temp tree; not rerun for the `6fb1b2b` commit here |
| C6c+C8b build | `make -j4` in `02n`/`02o` temp trees | rc 0, no error/warning; static gates only, module not loaded |
| C6c+C8b audit | `tests/z-family-names.sh` on `02n` tree | FAIL 709 (688 + 21) at R2; not re-measured over R3 data |
| Build at basis | `make -j4` at `6fb1b2b` | not rerun for this report; no build result is claimed |
| z_probe_ready | `/sys/module/snd_hda_codec_creative/parameters/z_probe_ready` | last observed `8` (ZxR); `z=no zx=no zse=no`; not re-read |
| Smoke | `tests/z-family-smoke.sh` | last recorded PASS on ZxR: 74 controls, 48 kHz playback, 4 capture devices |
| Probe test | `tests/z-family-probe.sh` | SKIP 77: no Z/Zx/Z SE card; ZxR ignored |
| Controls checker | `tests/z-family-controls.sh` | SKIP 77: no Z/Zx/Z SE card |
| Config checker | `tests/z-family-config.sh` | SKIP 77: no Z/Zx/Z SE card |
| z-enable status | `scripts/z/z-enable --status` | last observed `z_family=yes`; `z_probe_ready: value 8`; Z SE no |
| z-enable guard test | `tests/z-enable-guard.sh` | PASS 9/0 (fake root) |
| z-enable helper test | `tests/z-enable-test.sh` | PASS 44/0 |
| Script syntax | `bash -n scripts/z/z-enable tests/z-enable-*.sh tests/z-family-probe.sh` | PASS |
| ZxR acceptance at R3 data | `tests/zxr-acceptance.sh` | **not rerun**; `6fb1b2b` message records **293 PASS** and **74 controls**, and the reported run has **PipeWire sinks OK** — all **unverified** here; last independently recorded 288 PASS at `9b484f9` |
| Z SE S1/S2 | `04m` runbook | not run; no Z SE hardware and no C8b/C8c in the committed tree; `zse_bringup` still `-EOPNOTSUPP` |

All audit/apply-check rows are source-only: no build, module load, hardware
or QEMU. Rows marked "last observed/recorded" are carried forward, not
re-measured at `6fb1b2b`. The 293 PASS / 74 controls result is from the
`6fb1b2b` commit message and sinks OK from the same reported run; none is
an independent run here. The 165 row is the requested basis. Numbers are per
named commit; concurrent R3-remainder/R5 work in the shared checkout is not
included.

Gates:

```sh
make -j4
tests/zxr-acceptance.sh --with-hardware --release-pipewire
cd ../sbc && python3 -m unittest discover -s tests -q
cd ../audiomon && python3 -m unittest discover -s tests -q
```

Expected baseline: 293 PASS / 0 FAIL, 74 controls, PipeWire sinks OK, SBC
612, AudioMon 149 (or the current documented count). That 293/74/sinks
baseline is reported by `6fb1b2b` and is **not reproduced here**; the last
independently recorded acceptance was 288 PASS at `9b484f9`. Unverified:
full ZxR acceptance at `6fb1b2b`; Z SE S1–S4; Z/Zx card runs; optical pin,
PCM 5, 6-ch WUH, Direct, rear jack, LED. A SKIP is not a PASS for promotion.

## 7. Docs status

- `docs/cards/ZSE.md`: **scaffolding**. Verified: `zse.c` exists; C8a
  selects it; C5 `zse_pcm_init` calls `z_pcm_init_base`; C6b2 family
  helpers exist but Z SE `seq_hw` is NULL; bring-up/controls are stubs;
  `z_probe_ready` bit 4 is clear; no card/PCM. Do not claim PCM0, Master
  controls or mixer support yet.
- `docs/cards/Z.md`/`Zx.md`: **scaffolding/pending**. Descriptors only;
  C8a accepts only ZxR and Z SE (with `z_family`); Z/Zx refused; no
  `seq_hw`, no runtime evidence.
- `docs/cards/ZxR.md`: keep supported/experimental. R3 data is a
  data-ownership move only; its 74 controls/293 PASS result is from the
  commit message and sinks OK from the same reported run, all unverified.
  Only a full acceptance run at `6fb1b2b` upgrades it. The code list now
  names `cards/z/zxr/zxr_data.c` with the ZxR tables/profiles.
- `docs/dev/reverse/RENAMES.md`: R2 688, R1 183, R3 data 165. R3 remainder
  is expected to leave 29 `creative_zxr_*` lines; R5 or an exemption is
  required for PASS. Do not describe the family files as renamed yet.
- `scripts/z/z-enable`: requires `z_probe_ready`; last observed ZxR value
  8 does not authorize Z SE; do not bypass. The fake-root guard test is
  `tests/z-enable-guard.sh`.

## 8. Sources

- Commits: `6fb1b2b` (R3 data, basis), `ed0967a` (docs/tests),
  `71e446d` (R1), `e5da74a` (docs), `b358a62` (R2), `5b840f3` (C7b/C7c),
  `2d64fe7` (C6b2), `3cde4f2` (audit test), `0c554f0`, `2810bf4`,
  `1399292`, `4622b3a`, `fe412d2`, `9303988`, `eeeb096`, `81057cf`.
- Root/code: `creative_core.c` (`z_family`, `z_probe_ready`),
  `cards/z/z_pcm.c`, `z_core.c`, `z_seq.c`, `z_cards.c`, `z_fx.c`,
  `z_dsp.c`, `zse/zse.c`, `zxr/*`; `cards/common/creative_board.h`.
- Tests: `tests/z-family-names.sh`, `tests/z-family-{probe,smoke,controls,config}.sh`,
  `tests/z-enable-guard.sh`, `tests/z-enable-test.sh`,
  `tests/zxr-acceptance.sh`.
- Plans/notes: `01n-r1-rebased.md`, `01o-r1-remaining.md`,
  `01p-r1-audit.md`, `02m-r2-rename.md`, `02n-c6c-c8b-over-r2.md`,
  `02o-c6c-c8b-over-r1r2.md`, `03i-r3-move.md`,
  `04k-c6c-c8b-combined.md`, `04l-s1-pcm0p.md`, `04m-s1-runbook.md`,
  `04g-c8-bringup.md`, `05m-zse-matrix.md`, `05q-z-enable-guard.md`,
  `05s-c8c.md`.
