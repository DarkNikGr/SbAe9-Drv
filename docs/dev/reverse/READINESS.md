# Z-family readiness

Status: evidence dashboard, 2026-12-06. Read-only on driver source; no QEMU.
Basis: source tree `b358a62` (`z: rename family zxr_* functions/types to
z_* (R2)`). C7b/C7c are committed in `5b840f3`. The audit at this basis is
**FAIL, 688** offending lines. After this report's basis, R1 landed as
`71e446d` (audit **183**) and docs as `e5da74a`; the R3 data move (`03i`)
and C6c+C8b (`02n`) remain proposals. No driver source was edited for this
report.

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
| C8a opt-in/select | `4622b3a` | `z_family`, Z SE board selection |
| z_probe_ready | `2810bf4` | bitmask parameter; last observed host value 8 (ZxR only) |
| z-enable guard | `fe412d2` + 05q | requires the selected card's `z_probe_ready` bit |
| z-enable install | `81057cf` | `ae9-z-enable` packaging helper |
| Z SE skeleton | `da45c0f` + C8a | `zse_pcm_init` uses C5; bring-up/controls are stubs |
| C6c | not in `b358a62` | remaining `prepare_codec`/`route_init`/pin-config hooks and Z SE `seq_hw` data |
| C8b | not in `b358a62` | real Z SE bring-up/PCM0/Master controls |
| C8c | not in `b358a62` | probe hardening, refusal paths, S1/S2 |
| R1/R3/R5 naming | R1 `71e446d`; R3/R5 pending | R2 basis 688; R1 183; R2+R3 data move 572; PASS needs R3+R5 (see RENAMES.md) |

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

R2 (`b358a62`) is a pure rename: 200 identifiers / 939 lines, no
statement, value, mixer-name or ABI change. The source-only audit still
reports **FAIL, 688** lines; R2's commit message records 74 controls and
293 acceptance PASS, but that acceptance run was not repeated for this
report. R2 does not change any card's readiness.

## 2. Per-card matrix

| Card | PCI / codec | State | Evidence | Blocking item |
| --- | --- | --- | --- | --- |
| **ZxR** | `0012:0033` / `11020033` (+ DBpro `003F`) | **implemented, regression baseline** | R2 commit message records 74 controls/293 acceptance PASS; source audit at `b358a62` is FAIL 688; last independently recorded full acceptance 288 PASS at `9b484f9`, not rerun after C3–C6b2/R2 | rerun full acceptance at `b358a62`; R1/R3/R5 audit debt |
| **Z SE** | `0012:0028` / `11020028` | **scaffolding; PCM0 base wired, no probe** | C8a selects it; C5 `zse_pcm_init` calls `z_pcm_init_base`; C6b2 family helpers exist but Z SE `seq_hw` is NULL; `zse_identify`/`zse_bringup`/`zse_controls_add`/`zse_shutdown` are stubs; bit 4 clear; no card | C6c, C8b, C8c; then S1 |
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
| Master volume/switch | implemented (C7a) | code exists, not wired | code exists, not wired | control stub; C8b (`z_master_controls_add`) |
| Full mixer | implemented (74 observed) | blocked | blocked | blocked |
| Capture/WUH | implemented | blocked | blocked | helpers present; card path not wired |
| InFX/OutFX | `z_fx.c` | code, not wired | code, not wired | code, not wired |
| Optical/DDL | implemented (DBpro) | pending | pending | pending |
| Suspend/reload | implemented for ZxR | blocked | blocked | blocked |
| Config/udev | ZxR active | dormant | dormant | dormant; z-enable refuses |
| Probe test | smoke PASS (last recorded) | SKIP | SKIP | SKIP |

## 4. Next commits

R1 is now committed as `71e446d` (post-basis, audit 183), so the remaining
rename work is R3 and R5. The card patch `04k` predates R2 and fails
`git apply --check` on a clean `b358a62` archive; the rebased `03i` (R3
data move) and `02n` (C6c+C8b) apply in temporary worktrees. `02n` also
records a clean build and static gates; none was runtime-tested. No driver
source was changed by this report and no QEMU/VM was used.

### 4.1 Rename / audit

1. **R1 — family `ZXR_*` → `Z_*` (applied `71e446d`, post-basis)**.
   152 distinct family names / 523 audit lines on `b358a62` in `z.h`,
   `z_core.c`, `z_fx.c`, `z_pcm.c`, `z_seq.c` and `z/z_route.c`;
   card-only `ZXR_*` and the `zxr/` call sites stay or follow the rename.
   Audit after R1: **183** (181 token + 2 include). Gate: `make -j4`; no
   behavior change; ZxR regression gate.
2. **R3 — move ZxR-only data/functions to `cards/z/zxr/`**
   (`03i-r3-move.md`). The version rebased over R2 applies to `b358a62`
   but audits at **572** without R1; since R1 is now `71e446d`, `03i`
   needs a second rebase. The forecast of **29** assumes R1 first, the 80
   lowercase + 72 card-only uppercase lines cleared, the card helpers
   reached through ops, and the include-order move; `03i` records a
   `pcm.o` statics blocker for that include move. Gate: build; ZxR 74
   scontrols and PCM map unchanged.
3. **R4 — audit gate**. `tests/z-family-names.sh` is **not** PASS at 29;
   do not call the family files renamed until R5 (or an explicit
   exemption) lands.
4. **R5 — `creative_zxr_*` family API**. 11 functions / 29 lines,
   prototypes in `cards/common/creative.h`, callers in
   `cards/common/pcm.c`, `cards/ae/ae_fx.c`, `creative_core.c` and
   `cards/z/zxr/*`. Rename (e.g. `creative_z_*`) or add a documented
   audit exception. Naming only.

### 4.2 Card bring-up (C6c → C8b → C8c → S1)

C7b/C7c are already committed as `5b840f3`; they are not next.

1. **C6c — finish the family sequence API and add Z SE `seq_hw`**
   (bundled with C8b in `02n`).
   - Move `zxr_set_pin_configs`, `zxr_prepare_codec`, `zxr_route_init` and
     `zxr_restore_processed_route` to `z_seq.c`; replace card calls with
     `seq_ops` (`set_pin_configs`, `pmr1`, `mute_pins`, `setup_output`,
     `direct_route`, `set_dsp_ref`) plus new `direct_clock`,
     `start_streams` and `gpio_command` hooks.
   - Keep the ZxR pin table, PMR1, DBpro, line-in, output router, Direct,
     DSP-ref and card tables in `zxr_seq.c`.
   - Add the Z SE `seq_hw` row (pins/streams/RCA/clock values from 04b/04c).
     Without it, family paths see `NULL` and return `-EOPNOTSUPP`/skip.
   - Rebase over R1/R2/R3 and use the renamed `z_*` names. The rebased
     `02n` keeps the R2 names, but adds **21** audit lines (709 at
     R2+C6c/C8b) in `z_bringup.c` (+9), `z_seq.c` (+8), `z_cards.c`
     (+6, `zxr_seq_ops`) and `z_core.c` (−2); R3 must account for the new
     `z_bringup.c`.
   - Gate: ZxR bring-up/routes/capture; full acceptance; dmesg order
     unchanged (`before-reset`, `after-reset`, `after-mic-d0`, PMR1, DSP
     ready). No Z SE card is expected here.

2. **C8b — real Z SE bring-up/PCM0/Master** (same `02n` patch).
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
     §6.5), so the old 05m pcm0p+pcm0c requirement must be corrected.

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

First S1/S2 sequence (manual, not via `z-enable`):

```sh
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative z_family=1
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
echo snd-hda-codec-creative | sudo tee /sys/bus/pci/devices/$BDF/driver_override
echo $BDF | sudo tee /sys/bus/pci/drivers_probe
# verify dmesg/PCM0 playback/Master and read z_probe_ready; bit 4 must be set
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
| Name audit | `tests/z-family-names.sh` | **FAIL**: 688 offending lines (686 token + 2 include), 9 files/2 clean at `b358a62` |
| Name audit after R1 | `tests/z-family-names.sh` at `71e446d` | **FAIL**: 183 offending lines (181 token + 2 include), 9 files/3 clean |
| Name audit after R3 | forecast | 29 token lines (`creative_zxr_*` only); PASS needs R5/exemption |
| Patch apply-check | `git apply --check` on a `b358a62` archive | `01n` and `04k` **fail** (pre-R2); rebased `01o`, `03i` and `02n` apply (temp trees) |
| C6c+C8b build | `make -j4` in a `02n` temp tree | rc 0, no error/warning; static gates only, module not loaded |
| C6c+C8b audit | `tests/z-family-names.sh` on `02n` tree | FAIL 709 (688 + 21); expected R1/R3 backlog |
| Build | `make -j4` | not rerun for this report; no build result is claimed for `b358a62` |
| z_probe_ready | `/sys/module/snd_hda_codec_creative/parameters/z_probe_ready` | last observed `8` (ZxR); `z=no zx=no zse=no`; not re-read |
| Smoke | `tests/z-family-smoke.sh` | last recorded PASS on ZxR: 74 controls, 48 kHz playback, 4 capture devices |
| Probe test | `tests/z-family-probe.sh` | SKIP 77: no Z/Zx/Z SE card; ZxR ignored |
| Controls checker | `tests/z-family-controls.sh` | SKIP 77: no Z/Zx/Z SE card |
| Config checker | `tests/z-family-config.sh` | SKIP 77: no Z/Zx/Z SE card |
| z-enable status | `scripts/z/z-enable --status` | last observed `z_family=yes`; `z_probe_ready: value 8`; Z SE no |
| z-enable guard test | `tests/z-enable-guard.sh` | PASS 9/0 (fake root) |
| z-enable helper test | `tests/z-enable-test.sh` | PASS 44/0 |
| Script syntax | `bash -n scripts/z/z-enable tests/z-enable-*.sh tests/z-family-probe.sh` | PASS |
| ZxR acceptance | `tests/zxr-acceptance.sh` | not rerun after R2; R2 message records 293 PASS; last independently recorded 288 PASS at `9b484f9` |
| Z SE S1/S2 | `05m` ladder | not run; no Z SE hardware; `zse_bringup` still `-EOPNOTSUPP` |

All audit/apply-check rows are source-only: no build, module load, hardware
or QEMU. Rows marked "last observed/recorded" are carried forward, not
re-measured at `b358a62`. R1 landed after this basis as `71e446d`; a run
there reports **183**. The 688 row is the requested `b358a62` (R2) basis.
Numbers are per named commit; uncommitted R3 work in the shared checkout is
not included.

Gates:

```sh
make -j4
tests/zxr-acceptance.sh --with-hardware --release-pipewire
cd ../sbc && python3 -m unittest discover -s tests -q
cd ../audiomon && python3 -m unittest discover -s tests -q
```

Expected baseline: 288 PASS / 0 FAIL, SBC 612, AudioMon 149 (or the current
documented count); R2's commit message records 293 PASS, which is not
reproduced here. Unverified: full ZxR acceptance at `b358a62`; Z SE S1–S4;
Z/Zx card runs; optical pin, PCM 5, 6-ch WUH, Direct, rear jack, LED. A SKIP
is not a PASS for promotion.

## 7. Docs status

- `docs/cards/ZSE.md`: **scaffolding**. Verified: `zse.c` exists; C8a
  selects it; C5 `zse_pcm_init` calls `z_pcm_init_base`; C6b2 family
  helpers exist but Z SE `seq_hw` is NULL; bring-up/controls are stubs;
  `z_probe_ready` bit 4 is clear; no card/PCM. Do not claim PCM0, Master
  controls or mixer support yet.
- `docs/cards/Z.md`/`Zx.md`: **scaffolding/pending**. Descriptors only;
  C8a accepts only ZxR and Z SE (with `z_family`); Z/Zx refused; no
  `seq_hw`, no runtime evidence.
- `docs/cards/ZxR.md`: keep supported/experimental. R2 is a rename-only
  commit with no behavior change; only a full acceptance run at `b358a62`
  upgrades the evidence.
- `docs/dev/reverse/RENAMES.md`: R2 applied; audit 688. R1 expected 183,
  R3 expected 29, R5 or an exemption required for PASS. Do not describe
  the family files as renamed yet.
- `scripts/z/z-enable`: requires `z_probe_ready`; last observed ZxR value
  8 does not authorize Z SE; do not bypass. The fake-root guard test is
  `tests/z-enable-guard.sh`.

## 8. Sources

- Commits: `71e446d` (R1, post-basis), `e5da74a` (docs), `b358a62` (R2),
  `5b840f3` (C7b/C7c), `2d64fe7` (C6b2), `3cde4f2` (audit test),
  `0c554f0`, `2810bf4`, `1399292`, `4622b3a`, `fe412d2`, `9303988`,
  `eeeb096`, `81057cf`.
- Root/code: `creative_core.c` (`z_family`, `z_probe_ready`),
  `cards/z/z_pcm.c`, `z_core.c`, `z_seq.c`, `z_cards.c`, `z_fx.c`,
  `z_dsp.c`, `zse/zse.c`, `zxr/*`; `cards/common/creative_board.h`.
- Tests: `tests/z-family-names.sh`, `tests/z-family-{probe,smoke,controls,config}.sh`,
  `tests/z-enable-guard.sh`, `tests/z-enable-test.sh`,
  `tests/zxr-acceptance.sh`.
- Plans/notes: `01n-r1-rebased.md`, `01o-r1-remaining.md`,
  `02m-r2-rename.md`, `02n-c6c-c8b-over-r2.md`, `03i-r3-move.md`,
  `04k-c6c-c8b-combined.md`, `04l-s1-pcm0p.md`, `04g-c8-bringup.md`,
  `05m-zse-matrix.md`, `05q-z-enable-guard.md`, `05s-c8c.md`.
