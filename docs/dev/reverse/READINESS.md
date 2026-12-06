# Z-family readiness

Status: evidence dashboard, 2026-12-06. Read-only on driver source; no QEMU.
Basis: `sb-refactor` at `1399292` (`z: move verbs and volume/master into
cards/z/z_core.c (C7a)`).

This page separates **implemented/verified** from **planned/pending**. A
descriptor, a plan, a stub or a clean build is not support.

## 1. Current state

| Area | Commit | State |
| --- | --- | --- |
| Z family contract/caps/data | `3e234be`, `6d60386` | descriptor/board data present |
| C1b state split | `934b06c` | `z_state` + card `zxr_state` |
| C2 firmware | `d095ec4` | `z_dsp.c`; builds/works on ZxR |
| Type verbs | `9b484f9`, `584bd57` | 37/20-dword tables in `z_seq.c` |
| Route/BAR2/GPIO hooks | `4fddf9b` | `cards/z/z/z_route.c` |
| C3 InFX | `e9139c0` | `cards/z/z_fx.c` |
| C4 OutFX | `077d3bc` | OutFX in `z_fx.c` |
| C6a seq prefix | `eeeb096` | verbs/param/PLL/init prefix in `z_seq.c` |
| C6b1 seq helpers | `9303988` | stream/SCP/monitor/InFX helpers in `z_seq.c` |
| C7a core verbs/volume | `1399292` | `cards/z/z_core.c` verbs + master volume/switch |
| C8a opt-in/select | `4622b3a` | `z_family`, Z SE board selection, codec path |
| z-enable helper | `fe412d2` + 05q | opt-in helper; requires `z_probe_ready`; refuses current build |
| Z SE skeleton | `da45c0f` (updated C8a) | ops stubs return `-EOPNOTSUPP` |
| Probe test | `279c109` (`5n`) | `tests/z-family-probe.sh` |

Still missing: **C5** (`z_pcm.c`), **C6c** (rest of `zxr_seq.c`), **C7b**
(rest of `zxr_core.c`), **C8b/C8c** (real Z SE ops/PCM/controls and probe
hardening). The current Z SE override path selects the board, reaches
`zse_bringup()`, and fails with `-EOPNOTSUPP`; no ALSA card is created.

## 2. Per-card matrix

| Card | PCI / codec | State | Evidence | Blocking item |
| --- | --- | --- | --- | --- |
| **ZxR** | `0012:0033` / `11020033` (+ DBpro `003F`) | **implemented, regression baseline** | build passes; `z-family-smoke.sh` PASS (74 controls, 48 kHz playback, 4 capture devices); full acceptance 288 PASS recorded at `9b484f9`, not rerun after C3/C4/C6/C7 | no code blocker; rerun full acceptance |
| **Z SE** | `0012:0028` / `11020028` | **probe entry only, skeleton** | `z_family=1` + override reaches `zse_bringup`; stub logs “bring-up not implemented” and returns `-EOPNOTSUPP`; no card/PCM; probe test SKIP without hardware | C5, C6c, C7b, C8b/c |
| **Z** | `0012:0023/0024/0027` / `11020023/24/27` | **refused, pending** | descriptors/board data only; `z_pci_match` accepts only ZxR and Z SE | C5–C8, Z open, per-subsystem descriptor/board, tests |
| **Zx** | `0012:0025` / `11020025` | **refused, pending** | descriptors/board data only; no ACM code | C5–C8, Z/Zx open, ACM/front-panel, tests |

Z SE has no DBpro, 600 Ω, Direct (until proven) or ACM. Z has no ACM/DBpro.
Zx adds the ACM/front-panel bundle. ZxR retains DBpro/I2S/600 Ω/Direct.

## 3. Feature matrix

| Area | ZxR | Z | Zx | Z SE |
| --- | --- | --- | --- | --- |
| Identity/descriptor | done | done | done | done |
| Board object/ops | old ZxR path + `zxr_ops` | no ops | no ops | `zse_ops` stubs |
| Root selection | ZxR path | refused | refused | `z_family` + `0028` select; stub fails |
| Bring-up | implemented | blocked | blocked | stub |
| PCM 0 | implemented | blocked | blocked | stub |
| PCM 2/3/4 | implemented (ZxR map) | blocked | blocked | stub |
| Master volume/switch | implemented (C7a) | code present, not wired | code present, not wired | stub |
| Full mixer | implemented (74 observed) | blocked | blocked | blocked |
| InFX/OutFX | moved to `z_fx.c` | code present, not wired | code present, not wired | code present, not wired |
| Capture/WUH | implemented | blocked | blocked | blocked |
| Optical/DDL | implemented (DBpro) | pending (main) | pending (main) | pending (main) |
| Suspend/reload | implemented for ZxR | blocked | blocked | blocked |
| Config/udev | ZxR active wiring | source dormant | source dormant | source dormant; z-enable refuses until `z_probe_ready` |
| Probe test | smoke PASS | probe SKIP | probe SKIP | probe SKIP |

## 4. Exact remaining steps

### 4.1 Next five commits to the first Z SE probe

Each ends with `make -j4` and a gate; the ZxR gate is
`tests/zxr-acceptance.sh --with-hardware --release-pipewire` plus SBC/
AudioMon.

1. **C5 — PCM family file**
   - Create `cards/z/z_pcm.c`; move `zxr_pcm.c:9-81,87-173,175-341,
     343-419,424-564,581-893,895-934,1044-1078` (05j).
   - Add `struct z_pcm_profile` + `z_card_desc.pcm`; Z default PCM 0/2/3/4;
     ZxR profile 1/2/3/4/5/6.
   - Keep DBpro/optical in `zxr_pcm.c`; `common/pcm.c:3923` includes
     `z_pcm.c`, which includes `zxr/zxr_pcm.c`.
   - Gate: ZxR PCM map unchanged; full acceptance.
2. **C6c — finish sequence extraction + identify/prepare**
   - Move remaining family functions from `zxr_seq.c` (prepare_codec,
     capture/mic, route init/processed route, playback route/refs) to
     `z_seq.c`; leave output router, Direct, DBpro line-in, PMR1 in card.
   - Add `z_identify_codec(chip, ssid, tag)` and
     `z_prepare_codec_min(chip)` using the descriptor pins/PMR1.
   - Gate: ZxR bring-up, routes, capture; full acceptance.
3. **C7b — finish core + master controls**
   - Move remaining family core functions from `zxr_core.c` (jack,
     bind/unbind, output state machine, debugfs, monitor, capture
     controls) to `z_core.c`; leave Direct/600 Ω/DBpro/identify in card.
   - Add `z_master_controls_add(chip)` (Master Volume/Switch only).
   - Gate: 74 ZxR scontrols unchanged; full acceptance.
4. **C8b — real Z SE bring-up/PCM0/controls**
   - Replace `zse_*` stubs:
     `zse_identify` (vendor `0x11020011`, SSID `0x11020028`),
     `zse_bringup` (reset → STATESTS → `pci_set_master` → type verbs →
     CORB → identify → `z_load_firmware` → Z SE pin config → stop),
     `zse_pcm_init` → `z_pcm_init_base` (PCM 0 only),
     `zse_controls_add` → `z_master_controls_add`.
   - Add `z_probe_ready` and set the Z SE bit after `snd_card_register()`
     succeeds (05q one-line proposal).
   - No DBpro/optical/capture/Direct/FX.
   - Gate: S1 (05m) with a Z SE card: override + `z_family=1`, codec
     `11020028`, PCM 0 48 kHz, Master volume/mute, no AE controls, and
     `z_probe_ready & 4 != 0`.
5. **C8c — probe hardening and opt-in safety**
   - Codec-SSID mismatch returns `-ENODEV` before `snd_card_new`; no AE
     fallback; IRQ/debugfs policy for the minimal card; keep the
     `z_probe_ready` guard (05q) and its fake-root test.
   - Gate: S1 + S2 (10 reloads/suspend), ZxR acceptance, probe script
     PASS; then docs can move Z SE from scaffolding to experimental.

### 4.2 Z SE after the probe

1. S3: add PCM 2/3/4 (WUH, main-codec optical in/out); verify 48 kHz WUH,
   2 ch (6-ch WUH remains `[?]`).
2. S4: activate `creative-z.conf` + `89-z-pipewire.rules`; keep `00-z`/
   `ae0-z` opt-in.
3. Only after S1–S4, mark Z SE experimental/opt-in in
   `docs/cards/ZSE.md`.

### 4.3 Z

1. After Z SE passes: add Z to `z_pci_match`/lookup (0023/0024/0027) and
   fix `creative_board_z` selecting only `z_cards[0]`; 0024/0027 need
   their own descriptor/board.
2. Run S1–S4 per subsystem; 0027 uses inherited pin map. No ACM/DBpro.
3. Verify 5.1/192, optical 3/4, WUH before enabling all three IDs.

### 4.4 Zx

1. Z path plus ACM: `Output Select` Headphones/Speakers, ACM mic/HP,
   optional `Headphone Jack`, front-panel detect.
2. Add Zx profile only if ACM changes mappings; otherwise share Z.
3. No 600 Ω/DBpro/Direct until proven. Run S1–S4 with ACM attached.

### 4.5 ZxR

- Keep as regression baseline; rerun full acceptance after C5–C8.
- Do not move DBpro/600 Ω/Direct/line-in into family without a Z need and
  hardware proof.

## 5. Evidence log (this tree)

| Check | Command | Result |
| --- | --- | --- |
| Build | `make -j4` | PASS; module `0.14.0-zxr` built |
| Probe test | `tests/z-family-probe.sh` | SKIP 77: no Z/Zx/Z SE card; ZxR ignored |
| Smoke | `tests/z-family-smoke.sh` | PASS on installed ZxR: 74 controls, 48 kHz playback, capture PCM 0, 4 capture devices |
| Controls checker | `tests/z-family-controls.sh` | SKIP 77: no Z/Zx/Z SE card |
| Config checker | `tests/z-family-config.sh` | SKIP 77: no Z/Zx/Z SE card |
| Opt-in status | `scripts/z/z-enable --status` | `z_family support: yes`; `z_probe_ready: not exposed`; Z SE probe-ready: no; no active opt-in |
| Opt-in dry-run | `scripts/z/z-enable --card zse --dry-run` | refuses: `z_probe_ready` bit absent (and an AE-9 fallback would win here) |
| Guard test | `tests/z-enable-guard.sh` | PASS: 9 checks, 0 fail (fake root) |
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
documented count). A Z card must PASS its S1–S4 matrix before promotion.

Unverified: full ZxR acceptance after C3/C4/C6/C7; Z SE S1–S4; Z/Zx card
runs; optical pin, PCM 5, 6-ch WUH, Direct, rear jack, LED; `04g` absent
(use 04c/04d/04e/04f).

## 6. Docs status updates

- `docs/cards/ZSE.md`: still **scaffolding**. Verified additions:
  `cards/z/zse/zse.c` exists; C8a root opt-in selects `0028`; overridden
  probe reaches `zse_bringup` and returns `-EOPNOTSUPP`; no card/PCM.
  Do not say “driver still refuses 0x0028” (it now selects it with
  `z_family=1`); do not claim support.
- `docs/cards/Z.md` / `Zx.md`: still **scaffolding/pending**; C8a accepts
  only `0028`, so Z/Zx remain refused. No feature claims.
- `docs/cards/ZxR.md`: keep supported/experimental; update only after a
  full acceptance run.
- `scripts/z/z-enable`: now requires `z_probe_ready` (05q); current build
  has no parameter, so real enable refuses and dry-run reports refusal.
  `--status` is safe. The guard test is `tests/z-enable-guard.sh`
  (9 PASS). Do not add a bypass; C8b sets the bit only after PCM0 +
  Master controls register.

## 7. Sources

- Commits: `1399292`, `4622b3a`, `fe412d2`, `9303988`, `eeeb096`,
  `279c109`, `e9139c0`, `077d3bc`, `da45c0f`, `9b484f9`, `934b06c`,
  `d095ec4`.
- Root: `creative_core.c:81-88,316-390,3910-3990,4040-4220`.
- Code: `cards/z/z_core.c`, `z_seq.c`, `z_fx.c`, `z_dsp.c`,
  `zse/zse.c`, `zxr/*`; `cards/common/creative_board.h`.
- Tests: `tests/z-family-{probe,smoke,controls,config}.sh`; ZxR
  acceptance.
- Plans: `05m-zse-matrix.md`, `05n-probe-test.md`,
  `05j-c5-pcm.md`, `05g-next-extraction.md`, `05k-zse-probe.md`,
  `05l-zse-skeleton.md`.
