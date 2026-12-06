# Z-family readiness

Status: evidence dashboard, 2026-12-06. Read-only on driver source; no QEMU.
Basis: source tree `2d64fe7` (`z: move capture/routes/seq helpers into
z_seq.c (C6b2)`); the current report HEAD `9424d73` is docs-only over it.
This report evaluates that committed basis. Uncommitted C7b/C7c/C8b edits
from other workstreams are not included; re-run the gates after they commit.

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
| C8a opt-in/select | `4622b3a` | `z_family`, Z SE board selection |
| z_probe_ready | `2810bf4` | bitmask parameter; current host value 8 (ZxR only) |
| z-enable guard | `fe412d2` + 05q | requires the selected card's `z_probe_ready` bit |
| z-enable install | `81057cf` | `ae9-z-enable` packaging helper |
| Z SE skeleton | `da45c0f` + C8a | `zse_pcm_init` uses C5; bring-up/controls are stubs |
| C6c | not in `2d64fe7` | remaining `prepare_codec`/`route_init`/pin-config hooks and Z SE `seq_hw` data |
| C7b | not in `2d64fe7` | jack/validity/bind/unbind/output state from `zxr_core.c` |
| C7c | not in `2d64fe7` | debugfs/monitor/capture controls; `z_master_controls_add` |
| C8b | not in `2d64fe7` | real Z SE bring-up/PCM0/Master controls |
| C8c | not in `2d64fe7` | probe hardening, refusal paths, S1/S2 |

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
Current `z_probe_ready` on this host is **8** (ZxR): `z=no zx=no zse=no`.
That proves the signal is live, not that Z SE is ready.

## 2. Per-card matrix

| Card | PCI / codec | State | Evidence | Blocking item |
| --- | --- | --- | --- | --- |
| **ZxR** | `0012:0033` / `11020033` (+ DBpro `003F`) | **implemented, regression baseline** | build passes; `z_probe_ready=8`; `z-family-smoke.sh` PASS (74 controls, 48 kHz, 4 capture devices); full acceptance 288 PASS at `9b484f9`, not rerun after C3/C4/C5/C6/C6b2 | rerun full acceptance |
| **Z SE** | `0012:0028` / `11020028` | **scaffolding; PCM0 base wired, no probe** | C8a selects it; C5 `zse_pcm_init` calls `z_pcm_init_base`; C6b2 moved family helpers but Z SE `seq_hw` is NULL; `zse_identify`/`zse_bringup`/`zse_controls_add`/`zse_shutdown` are stubs; bit 4 clear; no card | C6c, C7b/C7c, C8b, C8c |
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
| Family `seq_hw` data | present (C6b2) | absent | absent | absent; C6c/C8b required |
| Bring-up | implemented | blocked | blocked | stub |
| PCM 0 | implemented | blocked | blocked | `z_pcm_init_base` wired; untested |
| PCM 2/3/4 | implemented (ZxR map) | blocked | blocked | not wired |
| Master volume/switch | implemented (C7a) | code exists, not wired | code exists, not wired | control stub; C7b/C7c pending |
| Full mixer | implemented (74 observed) | blocked | blocked | blocked |
| Capture/WUH | implemented | blocked | blocked | helpers present; card path not wired |
| InFX/OutFX | `z_fx.c` | code, not wired | code, not wired | code, not wired |
| Optical/DDL | implemented (DBpro) | pending | pending | pending |
| Suspend/reload | implemented for ZxR | blocked | blocked | blocked |
| Config/udev | ZxR active | dormant | dormant | dormant; z-enable refuses |
| Probe test | smoke PASS | SKIP | SKIP | SKIP |

## 4. Next commits to the first Z SE S1/S2 probe

Each ends with `make -j4` and the ZxR regression gate (see §6). These are
planned commits; none was applied by this report.

1. **C6c — finish the family sequence API and add Z SE `seq_hw`**
   - Move `zxr_set_pin_configs`, `zxr_prepare_codec`, `zxr_route_init` and
     `zxr_restore_processed_route` to `z_seq.c`; replace card calls with
     `seq_ops` (`set_pin_configs`, `pmr1`, `mute_pins`, `setup_output`,
     `direct_route`, `set_dsp_ref`) plus the GPIO hook for
     `zxr_gpio_command`.
   - Keep the ZxR pin table, PMR1, DBpro, line-in, output router, Direct,
     DSP-ref and card tables in `zxr_seq.c`.
   - Add the Z SE `seq_hw` row (pins/streams/RCA/clock values from 04b/04c).
     Without it, the family paths see `NULL` and return
     `-EOPNOTSUPP`/skip.
   - Gate: ZxR bring-up/routes/capture; full acceptance; dmesg order
     unchanged (`before-reset`, `after-reset`, `after-mic-d0`, PMR1, DSP
     ready). No Z SE card is expected here.

2. **C7b — jack, validity and output state**
   - Move jack sampling/presence, route/output validity, capture xrun and
     unbind/prepare, and the output state machine/`Output Select`/
     `Headphone Jack` controls from `zxr_core.c` to `z_core.c`.
   - Keep ZxR-only Direct, 600 Ω, ACM and DBpro code card-local.
   - Gate: 74 ZxR scontrols unchanged; full acceptance.

3. **C7c — debugfs, monitor and capture controls**
   - Move the family debugfs hooks, monitor switch/level, mic boost and
     capture volume/switch, and capture controls to `z_core.c`.
   - Add `z_master_controls_add(chip)` for only `Master Playback Volume`
     and `Master Playback Switch`; keep card-only entries in
     `zxr_add_playback_controls()`/`zxr_add_controls()`.
   - Gate: ZxR debugfs/monitor/capture unchanged; full acceptance.

4. **C8b — real Z SE bring-up/PCM0/Master**
   - Add/consume the family helpers `z_identify_codec`, `z_hda_start`,
     `z_bringup_minimal` and `z_shutdown`; replace `zse_identify`,
     `zse_bringup`, `zse_controls_add` and `zse_shutdown`. Keep
     `zse_pcm_init` (`z_pcm_init_base`, PCM 0 only).
   - Bring-up order: reset → STATESTS → `pci_set_master` → type verbs →
     CORB → identify codec vendor `11020011`/SSID `11020028` →
     `z_load_firmware` → Z SE pin config → stop.
   - Controls: Master Volume/Switch only. No DBpro, optical, capture,
     Direct or FX.
   - `z_probe_ready` is already set generically after
     `snd_card_register()`; C8b must guarantee PCM0 and Master controls
     succeeded before that point. C8c adds the pre-probe clear.
   - Gate: S1 (05m) on a Z SE card: codec `11020028`, `SB-ZSE`, PCM0
     playback/capture at 48 kHz, Master volume/mute readback, no AE/ZxR
     controls, `z_probe_ready` bit 4 set, no WARN/BUG.

5. **C8c — probe hardening and S1/S2**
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

First S1/S2 sequence (manual, not via `z-enable`):

```sh
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative z_family=1
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
echo snd-hda-codec-creative | sudo tee /sys/bus/pci/devices/$BDF/driver_override
echo $BDF | sudo tee /sys/bus/pci/drivers_probe
# verify dmesg/PCM0/Master and read z_probe_ready; bit 4 must be set
cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready
```

Only after S1 and bit 4 are verified may `sudo scripts/z/z-enable --card
zse` install the persistent hand-over. S2 repeats reload and suspend/resume
and must restore PCM0, Master controls and bit 4. Without hardware these
stages are SKIP, not PASS.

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
| Build | `make -j4` | PASS at `2d64fe7`; module `0.14.0-zxr` built |
| z_probe_ready | `/sys/module/snd_hda_codec_creative/parameters/z_probe_ready` | `8` (ZxR); `z=no zx=no zse=no` |
| Smoke | `tests/z-family-smoke.sh` | PASS on ZxR: 74 controls, 48 kHz playback, 4 capture devices |
| Probe test | `tests/z-family-probe.sh` | SKIP 77: no Z/Zx/Z SE card; ZxR ignored |
| Controls checker | `tests/z-family-controls.sh` | SKIP 77: no Z/Zx/Z SE card |
| Config checker | `tests/z-family-config.sh` | SKIP 77: no Z/Zx/Z SE card |
| z-enable status | `scripts/z/z-enable --status` | `z_family=yes`; `z_probe_ready: value 8`; Z SE no |
| z-enable guard test | `tests/z-enable-guard.sh` | PASS 9/0 (fake root) |
| z-enable helper test | `tests/z-enable-test.sh` | PASS 44/0 |
| Script syntax | `bash -n scripts/z/z-enable tests/z-enable-*.sh tests/z-family-probe.sh` | PASS |
| ZxR acceptance | `tests/zxr-acceptance.sh` | not rerun after C6b2; last recorded 288 PASS at `9b484f9` |
| Z SE S1/S2 | `05m` ladder | not run; no Z SE hardware; `zse_bringup` still `-EOPNOTSUPP` |

Gates:

```sh
make -j4
tests/zxr-acceptance.sh --with-hardware --release-pipewire
cd ../sbc && python3 -m unittest discover -s tests -q
cd ../audiomon && python3 -m unittest discover -s tests -q
```

Expected baseline: 288 PASS / 0 FAIL, SBC 612, AudioMon 149 (or the current
documented count). Unverified: full ZxR acceptance after C3/C4/C5/C6/C6b2;
Z SE S1–S4; Z/Zx card runs; optical pin, PCM 5, 6-ch WUH, Direct, rear jack,
LED. A SKIP is not a PASS for promotion.

## 7. Docs status

- `docs/cards/ZSE.md`: **scaffolding**. Verified: `zse.c` exists; C8a
  selects it; C5 `zse_pcm_init` calls `z_pcm_init_base`; C6b2 family
  helpers exist but Z SE `seq_hw` is NULL; bring-up/controls are stubs;
  `z_probe_ready` bit 4 is clear; no card/PCM. Do not claim PCM0, Master
  controls or mixer support yet.
- `docs/cards/Z.md`/`Zx.md`: **scaffolding/pending**. Descriptors only;
  C8a accepts only ZxR and Z SE (with `z_family`); Z/Zx refused; no
  `seq_hw`, no runtime evidence.
- `docs/cards/ZxR.md`: keep supported/experimental; only a full acceptance
  run upgrades the evidence after C6b2.
- `scripts/z/z-enable`: requires `z_probe_ready`; current ZxR value 8 does
  not authorize Z SE; do not bypass. The fake-root guard test is
  `tests/z-enable-guard.sh`.

## 8. Sources

- Commits: `2d64fe7`, `9424d73` (docs), `0c554f0`, `2810bf4`, `1399292`,
  `4622b3a`, `fe412d2`, `9303988`, `eeeb096`, `81057cf`.
- Root/code: `creative_core.c` (`z_family`, `z_probe_ready`),
  `cards/z/z_pcm.c`, `z_core.c`, `z_seq.c`, `z_cards.c`, `z_fx.c`,
  `z_dsp.c`, `zse/zse.c`, `zxr/*`; `cards/common/creative_board.h`.
- Tests: `tests/z-family-{probe,smoke,controls,config}.sh`,
  `tests/z-enable-guard.sh`, `tests/z-enable-test.sh`,
  `tests/zxr-acceptance.sh`.
- Plans/notes: `01j-c6b2c.md`, `03h-c7bc-rebased.md`, `04g-c8-bringup.md`,
  `05m-zse-matrix.md`, `05q-z-enable-guard.md`, `05s-c8c.md`.
  `02i-*.md` is absent; the probe-ready guard rationale is in 05q.
