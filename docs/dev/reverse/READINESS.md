# Z-family readiness

Status: evidence dashboard, 2026-12-06. Read-only on driver source; no QEMU.
Basis: `sb-refactor` at `f9cca61` (`docs: add the Z SE probe matrix and
status`). Later uncommitted C6/C7 work in the working tree is **not**
counted here until it lands and passes the gates.

This page is the single readiness view for the Z family. It separates
**implemented/verified** from **planned/pending** and names the exact next
step for each card. Do not treat descriptors, plans or build-only stubs as
support.

## 1. Per-card matrix

| Card | PCI / codec | State | Current evidence | Blocking item |
| --- | --- | --- | --- | --- |
| **ZxR** | `0012:0033` / `11020033` (+ DBpro `003F`) | **implemented, regression baseline** | build passes; `z-family-smoke.sh` PASS on the installed ZxR (74 controls, 48 kHz playback, 4 capture devices); full ZxR acceptance last recorded 288 PASS at `9b484f9` | no code blocker; rerun full acceptance after C3/C4 before release |
| **Z SE** | `0012:0028` / `11020028` | **build-only skeleton** | `cards/z/zse/zse.c` compiles; all ops return `-EOPNOTSUPP`; `tests/z-family-probe.sh` SKIP (no Z SE card) | C5–C8 + root opt-in + S1–S4 |
| **Z** | `0012:0023/0024/0027` / `11020023/24/27` | **pending** | descriptor/board data only; no bind | C5–C8; fix `creative_board_z` descriptor per subsystem; per-ID tests |
| **Zx** | `0012:0025` / `11020025` | **pending** | descriptor/board data only; no bind | C5–C8; ACM/front-panel/jack mapping; profile variant |

“Implemented” means code is present and has run on that card. “Pending”
means the family engine is partially there but the card is still refused.
“Blocked” means a missing prerequisite (C5–C8/root opt-in) or unverified
hardware behavior.

Current commits relevant to this matrix: `934b06c` (C1b state), `d095ec4`
(C2 firmware), `9b484f9` (type-verbs), `584bd57` (type-verbs to
`z_seq.c`), `4fddf9b` (route/BAR2/GPIO hooks), `e9139c0` (C3 InFX),
`077d3bc` (C4 OutFX), `da45c0f` (Z SE build-only skeleton), `f9cca61`
(this documentation state).

| Card | Commits affecting it | Still missing |
| --- | --- | --- |
| ZxR | C1b, C2, type-verbs, route, C3, C4 | C5–C8 regression/full acceptance |
| Z SE | descriptor `3e234be`/`04c`; skeleton `da45c0f` | C5–C8, probe patch, S1–S4 |
| Z | descriptor/data `3e234be`/`04c` | C5–C8, per-subsystem board selection |
| Zx | descriptor/data `3e234be`/`04c` | C5–C8, ACM/FP mapping |

## 2. Feature matrix

| Area | ZxR | Z | Zx | Z SE |
| --- | --- | --- | --- | --- |
| PCI/codec descriptor | done | done | done | done |
| Board object/ops | old ZxR path + `zxr_ops` | `creative_board_z` no ops | `creative_board_zx` no ops | `zse_ops` stubs |
| Probe/bring-up | implemented | blocked | blocked | skeleton only |
| PCM 0 | implemented | blocked | blocked | stub |
| PCM 2/3/4 | implemented (DBpro 3/4/6; WUH 2) | blocked | blocked | stub |
| Master volume/switch | implemented | blocked | blocked | stub |
| Full mixer (82 controls) | implemented (74 scontrols observed; output select etc.) | blocked | blocked | blocked |
| Output select/relay | implemented (ZxR) | pending | pending | pending |
| InFX/OutFX | implemented | family code exists, not wired | family code exists, not wired | family code exists, not wired |
| Capture/mic/WUH | implemented | blocked | blocked | blocked |
| Optical/DDL | implemented (DBpro) | pending (main codec) | pending (main codec) | pending (main codec) |
| Suspend/reload | implemented for ZxR | blocked | blocked | blocked |
| Config/udev/profile | ZxR active wiring | dormant source files | dormant source files | dormant source files |
| Probe test | ZxR smoke PASS | probe SKIP | probe SKIP | probe SKIP |

Z SE has no DBpro, no 600 Ω, no Direct (until proven), and no ACM bundle.
Z has no ACM/DBpro; Zx adds the ACM/front-panel bundle. ZxR keeps its DBpro,
I2S DAC, 600 Ω relay and Direct path.

## 3. Exact remaining steps

### 3.1 Shared prerequisites (C5–C8)

These unlock all Z/Zx/Z SE cards. Each step ends with `make -j4` and the
ZxR acceptance gate (see §4).

1. **C5 — PCM family file**
   - Target: new `cards/z/z_pcm.c`; family ranges from
     `cards/z/zxr/zxr_pcm.c:9-81,87-173,175-341,343-419,424-564,581-893,
     895-934,1044-1078` (05j).
   - Add `struct z_pcm_profile` in `z.h`, `z_card_desc.pcm`, `z_pcm_init_base()`.
   - Keep DBpro/optical in `zxr_pcm.c`; `common/pcm.c:3923` includes
     `z_pcm.c`, which includes `zxr/zxr_pcm.c` at the end.
   - Gate: ZxR PCM map unchanged; full acceptance.
2. **C6 — sequence family file**
   - Target: `cards/z/z_seq.c`; move type-verbs, identify/prepare,
     pin-config applier and route helpers from `zxr_seq.c`; card output
     router/Direct/DBpro line-in/PMR1 remain card.
   - Gate: ZxR bring-up and routes unchanged.
3. **C7 — core family file**
   - Target: `cards/z/z_core.c`; move verb/volume/jack/debugfs/output
     state machine and minimal `z_master_controls_add()`; 600 Ω/Direct/
     DBpro/line-in remain card.
   - Gate: 74 observed ZxR scontrols unchanged; full acceptance.
4. **C8 — bring-up and board ops**
   - Target: family `z_bringup_minimal`/identify helpers and root ops
     dispatch; `z_family` module parameter (default 0); Z SE board ops;
     root selection before the AE-9 fallback; conditional
     `pci_set_master`.
   - Gate: ZxR acceptance; Z SE S0 refusal still works when off.

### 3.2 Z SE

1. Replace `cards/z/zse/zse.c` stubs with:
   - `zse_identify` → read vendor `0x11020011`, SSID `0x11020028`;
   - `zse_bringup` → reset → STATESTS → `pci_set_master` → type verbs →
     CORB → identify → `z_load_firmware` → Z SE pin config → stop;
   - `zse_pcm_init` → `z_pcm_init_base()` (PCM 0 only);
   - `zse_controls_add` → `z_master_controls_add()` only;
   - `zse_shutdown` → family shutdown, no ZxR routes.
2. Add `z_family` opt-in and root selection for `0028` only; no id_table
   entry; codec mismatch returns `-ENODEV` before `snd_card_new`.
3. Run S1–S2 (05m): override probe, PCM 0 48 kHz, Master volume/mute,
   10 reloads, suspend/resume.
4. Add PCM 2/3/4 and run S3; then activate `creative-z.conf` +
   `89-z-pipewire.rules` (S4). Keep `00-z`/`ae0-z` inactive.
5. Only after S1–S4 pass: mark Z SE experimental/opt-in in
   `docs/cards/ZSE.md`.

### 3.3 Z

1. After Z SE passes, reuse the family path, but fix
   `creative_board_z`: it points at `z_cards[0]` (0023) only; 0024/0027
   need their own descriptor/board selection (05d §2.2).
2. Test each subsystem ID separately with the S1–S4 ladder. 0027 uses the
   inherited pin map; no ACM/DBpro.
3. Confirm 5.1/192, optical 3/4 and WUH before enabling all three IDs.

### 3.4 Zx

1. Z path plus `Z_CAP_FRONT_PANEL`: ACM output/mic, `Output Select`
   Headphones/Speakers, optional `Headphone Jack`, front-panel detect.
2. No 600 Ω, no DBpro, no Direct until proven.
3. Add a Zx profile only if the ACM changes `creative-z.conf` mappings;
   otherwise share Z.
4. Test with the ACM attached; S1–S4 plus jack/knob.

### 3.5 ZxR

- Keep the existing path as the regression baseline.
- C3/C4 moved InFX/OutFX; rerun full acceptance after C5–C8.
- Do not move ZxR DBpro/600 Ω/Direct/line-in into family code until a Z
  card needs the same behavior and it is proven.

## 4. Gates and evidence

### Current evidence (this tree, `f9cca61`)

| Check | Command | Result |
| --- | --- | --- |
| Build | `make -j4` | PASS (clean module link) |
| Probe test | `tests/z-family-probe.sh` | SKIP 77: no Z/Zx/Z SE card; ZxR ignored |
| Smoke | `tests/z-family-smoke.sh` | PASS on installed ZxR: 74 controls, 48 kHz stereo, capture PCM 0, 4 capture devices |
| Controls checker | `tests/z-family-controls.sh` | SKIP 77: no Z/Zx/Z SE card |
| Config checker | `tests/z-family-config.sh` | SKIP 77: no Z/Zx/Z SE card |
| ZxR acceptance | `tests/zxr-acceptance.sh` | **not rerun here**; last recorded 288 PASS at `9b484f9` |
| Z SE skeleton | build-only | compiles; no root path; ops `-EOPNOTSUPP` |

### Gate for each extraction

```sh
make -j4
tests/zxr-acceptance.sh --with-hardware --release-pipewire
cd ../sbc && python3 -m unittest discover -s tests -q
cd ../audiomon && python3 -m unittest discover -s tests -q
```

Expected baseline: 288 PASS / 0 FAIL, SBC 612, AudioMon 149 (or the
current documented count). A new Z card must PASS its own S1–S4 matrix
before promotion.

### Unverified

- Full ZxR acceptance after C3/C4/C5–C8 (288 is historical).
- Z SE S1–S4: no card/hardware run; PCM map and controls are targets.
- Z/Zx: no card runs; descriptor selection and ACM/FP mapping unverified.
- Optical pin `0x0c` vs `0x0d`, PCM 5, 6-ch WUH, Direct, rear jack, LED.
- `04g-*.md` is absent; the data source remains 04c/04d/04e/04f.

## 5. Docs updates

`docs/cards/ZSE.md`:
- Status stays **scaffolding** until S1–S2; it now notes the build-only
  `cards/z/zse/zse.c` skeleton (ops stubs, not bound).
- Code/status rows mark `cards/z/zse/` and `zse.c` as **present,
  build-only**; probe/PCM/FX still pending.
- Add a link to this page.

`docs/cards/Z.md` / `Zx.md`: keep “scaffolding”; no code is verified for
those cards. Update only after their S1–S4 runs.

`docs/cards/ZxR.md`: keep supported/experimental status; update only if a
full acceptance run changes the evidence.

## 6. Sources

- `05m-zse-matrix.md` S0–S4 and expected results; `05n-probe-test.md`
  script usage.
- `05g-next-extraction.md` C5–C8; `05j-c5-pcm.md` C5; `05k-zse-probe.md`
  probe; `05l-zse-skeleton.md` build-only board.
- Current code: `cards/z/zse/zse.c`, `cards/z/z_family.c`,
  `cards/z/z_cards.c`, `cards/z/z.h`, `cards/z/z_fx.c`,
  `cards/z/z_seq.c`, `cards/z/z_dsp.c`, `cards/z/zxr/*`.
- Root: `creative_core.c:354-362,3896-3970`; board ops
  `cards/common/creative_board.h:70-140`.
- Config: `config/z/z/*`; tests: `tests/z-family-{smoke,probe,controls,
  config}.sh`; acceptance `tests/zxr-acceptance.sh`.
