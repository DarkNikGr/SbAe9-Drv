# Z-family readiness

Status: evidence dashboard, 2026-12-06. Read-only on driver source; no QEMU.
Basis: `sb-refactor` at `81057cf` (`install/packaging: add the Z-family
ae9-z-enable helper`).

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
| C6a seq prefix | `eeeb096` | `z_seq.c` prefix |
| C6b1 seq helpers | `9303988` | stream/SCP/monitor/InFX helpers |
| C7a core verbs/volume | `1399292` | `z_core.c` verbs + master volume/switch |
| C8a opt-in/select | `4622b3a` | `z_family`, Z SE board selection |
| C5 PCM split | `0c554f0` | `z_pcm.c`, `struct z_pcm_profile`, `z_pcm_init_base` |
| z_probe_ready | `2810bf4` | bitmask parameter; ZxR bit 8 set by probe |
| z-enable guard | `fe412d2` + 05q | `z_probe_ready` required |
| z-enable install | `81057cf` | `ae9-z-enable` packaging helper |
| Z SE skeleton | `da45c0f` + C8a | `zse_pcm_init` uses C5; bringup/controls stubs |

Still missing: **C6b2/C6c** (rest of `zxr_seq.c`), **C7b** (rest of
`zxr_core.c`), **C8b/C8c** (real Z SE bring-up/controls + probe hardening).
The Z SE probe selects the board, reaches `zse_bringup()`, and fails with
`-EOPNOTSUPP`; no ALSA card is created.

## 2. Per-card matrix

| Card | PCI / codec | State | Evidence | Blocking item |
| --- | --- | --- | --- | --- |
| **ZxR** | `0012:0033` / `11020033` (+ DBpro `003F`) | **implemented, regression baseline** | build passes; `z_probe_ready=8`; `z-family-smoke.sh` PASS (74 controls, 48 kHz, 4 capture devices); full acceptance 288 PASS at `9b484f9`, not rerun after C3/C4/C5/C6/C7 | rerun full acceptance |
| **Z SE** | `0012:0028` / `11020028` | **probe skeleton, PCM base ready** | C8a select; C5 `zse_pcm_init` calls `z_pcm_init_base`; `zse_bringup`/`zse_controls_add` stubs `-EOPNOTSUPP`; `z_probe_ready` bit 4 clear; no card | C6b2/C6c, C7b, C8b/C8c |
| **Z** | `0012:0023/0024/0027` / `11020023/24/27` | **refused, pending** | descriptors only; `z_pci_match` accepts ZxR + Z SE | C5–C8, Z open, per-subsystem board |
| **Zx** | `0012:0025` / `11020025` | **refused, pending** | descriptors only; no ACM code | C5–C8, Z/Zx open, ACM/FP mapping |

Current `z_probe_ready` on this host is **8** (ZxR): `z=no zx=no zse=no`.
That is expected; it proves the signal is live, not that Z SE is ready.

## 3. Feature matrix

| Area | ZxR | Z | Zx | Z SE |
| --- | --- | --- | --- | --- |
| Identity/descriptor | done | done | done | done |
| Board/ops | ZxR path + `zxr_ops` | no ops | no ops | `zse_ops` stubs |
| Root selection | ZxR | refused | refused | `z_family` + `0028` select; stub fails |
| Bring-up | implemented | blocked | blocked | stub |
| PCM 0 | implemented | blocked | blocked | `z_pcm_init_base` available; untested |
| PCM 2/3/4 | implemented (ZxR map) | blocked | blocked | not wired |
| Master volume/switch | implemented (C7a) | code exists, not wired | code exists, not wired | control stub |
| Full mixer | implemented (74 observed) | blocked | blocked | blocked |
| InFX/OutFX | `z_fx.c` | code, not wired | code, not wired | code, not wired |
| Capture/WUH | implemented | blocked | blocked | blocked |
| Optical/DDL | implemented (DBpro) | pending | pending | pending |
| Suspend/reload | implemented for ZxR | blocked | blocked | blocked |
| Config/udev | ZxR active | dormant | dormant | dormant; z-enable refuses |
| Probe test | smoke PASS | SKIP | SKIP | SKIP |

## 4. Next commits to the first Z SE probe

Each ends with `make -j4` and the ZxR acceptance gate (see §5).

1. **C6b2/C6c — finish sequence extraction + identify/prepare**
   - Move the remaining family functions from `zxr_seq.c` to `z_seq.c`
     (prepare_codec, capture/mic, route init/processed route, playback
     route/refs).
   - Leave ZxR output router, Direct, DBpro line-in and PMR1 card-only.
   - Add `z_identify_codec(chip, ssid, tag)` and
     `z_prepare_codec_min(chip)` for Z SE.
   - Gate: ZxR bring-up/routes/capture; full acceptance.
2. **C7b — finish core + master controls**
   - Move the remaining family core from `zxr_core.c` to `z_core.c` (jack,
     bind/unbind, output state, debugfs, monitor, capture controls).
   - Add `z_master_controls_add(chip)` only Master Volume/Switch.
   - Gate: 74 ZxR scontrols unchanged; full acceptance.
3. **C8b — real Z SE bring-up/PCM0/controls**
   - Replace `zse_bringup` and `zse_controls_add`; keep
     `zse_pcm_init` (`z_pcm_init_base`, PCM 0 only).
   - Bring-up: reset → STATESTS → `pci_set_master` → type verbs → CORB →
     identify `11020028` → `z_load_firmware` → Z SE pin config → stop.
   - No DBpro/optical/capture/Direct/FX.
   - Gate: S1 (05m) with a Z SE card; PCM0 48 kHz; Master volume/mute; no
     AE controls; `z_probe_ready` bit 4 set.
4. **C8c — probe hardening and S1/S2**
   - Codec-SSID mismatch returns `-ENODEV` before `snd_card_new`;
     no AE fallback; IRQ/debugfs policy; keep the `z_probe_ready` guard
     and `tests/z-enable-guard.sh`.
   - Gate: S1 + S2 (10 reloads/suspend), probe script PASS, ZxR
     acceptance; then Z SE may move from scaffolding to opt-in
     experimental.

Z SE S3/S4 (PCM 2/3/4 and config activation) follow after the first probe.

## 5. Evidence log

| Check | Command | Result |
| --- | --- | --- |
| Build | `make -j4` | PASS; module `0.14.0-zxr` built |
| z_probe_ready | `/sys/module/snd_hda_codec_creative/parameters/z_probe_ready` | `8` (ZxR); `z=no zx=no zse=no` |
| Smoke | `tests/z-family-smoke.sh` | PASS on ZxR: 74 controls, 48 kHz playback, 4 capture devices |
| Probe test | `tests/z-family-probe.sh` | SKIP 77: no Z/Zx/Z SE card; ZxR ignored |
| Controls checker | `tests/z-family-controls.sh` | SKIP 77: no Z/Zx/Z SE card |
| Config checker | `tests/z-family-config.sh` | SKIP 77: no Z/Zx/Z SE card |
| z-enable status | `scripts/z/z-enable --status` | `z_family=yes`; `z_probe_ready: value 8`; Z SE no |
| z-enable guard test | `tests/z-enable-guard.sh` | PASS 9/0 |
| z-enable helper test | `tests/z-enable-test.sh` | PASS 44/0 |
| ZxR acceptance | `tests/zxr-acceptance.sh` | not rerun; last recorded 288 PASS at `9b484f9` |
| Z SE override | code path | selects board, `zse_bringup` returns `-EOPNOTSUPP`; no card |

Gates:

```sh
make -j4
tests/zxr-acceptance.sh --with-hardware --release-pipewire
cd ../sbc && python3 -m unittest discover -s tests -q
cd ../audiomon && python3 -m unittest discover -s tests -q
```

Expected baseline: 288 PASS / 0 FAIL, SBC 612, AudioMon 149 (or current
documented count). Unverified: full ZxR acceptance after C3/C4/C5/C6/C7;
Z SE S1–S4; Z/Zx card runs; optical pin, PCM 5, 6-ch WUH, Direct, rear
jack, LED. `04g`/`02i` are absent; use 04c/04d/04e/04f and 05q.

## 6. Docs status

- `docs/cards/ZSE.md`: **scaffolding**. Verified: `zse.c` exists; C8a
  selects it; C5 `zse_pcm_init` uses `z_pcm_init_base`; bring-up/controls
  still `-EOPNOTSUPP`; `z_probe_ready` bit 4 not set; no card/PCM.
- `docs/cards/Z.md`/`Zx.md`: **scaffolding/pending**. C8a accepts only
  ZxR and Z SE; Z/Zx refused; no feature claims.
- `docs/cards/ZxR.md`: keep supported/experimental; only a full
  acceptance run upgrades the evidence.
- `scripts/z/z-enable`: now refuses until `z_probe_ready` bit is set;
  current ZxR value 8 does not authorize Z SE. Do not bypass.

## 7. Sources

- Commits: `81057cf`, `0c554f0`, `2810bf4`, `5ef87fc`, `b4d3e31`,
  `1399292`, `4622b3a`, `fe412d2`, `9303988`, `eeeb096`, `279c109`.
- Root/code: `creative_core.c` (`z_family`, `z_probe_ready`),
  `cards/z/z_pcm.c`, `z_core.c`, `z_seq.c`, `z_fx.c`, `z_dsp.c`,
  `zse/zse.c`, `zxr/*`; `cards/common/creative_board.h`.
- Tests: `tests/z-family-{probe,smoke,controls,config}.sh`,
  `tests/z-enable-guard.sh`, `tests/z-enable-test.sh`,
  `tests/zxr-acceptance.sh`.
- Plans: `READINESS.md`, `05m-zse-matrix.md`, `05n-probe-test.md`,
  `05q-z-enable-guard.md`, `05j-c5-pcm.md`, `05g-next-extraction.md`.
