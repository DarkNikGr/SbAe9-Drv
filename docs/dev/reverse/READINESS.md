# Z-family readiness

Status: evidence dashboard, 2026-12-06. Read-only on driver source; no QEMU.

Basis: verified R3 source `4385c88` (`z: finish family ownership; naming
audit PASS 0 (R3 remainder)`, tree
`9599c60d6dfccf5b34c8398c72402d0fd740e71b`). The R3 build identity is
anchored at that commit; the **current** live module is the later C6c+C8b
build (§0.1). `HEAD` at final check is `20ed74a` (docs/tests after
`69d2b92`); the only driver-source delta after `4385c88` is the landed
C6c+C8b commit `69d2b92` (14 files, `+512 / -202`):

```sh
git diff --stat 4385c88 HEAD -- \
    cards creative_core.c creative_board_id.c Makefile config
# C6c+C8b: 14 files, +512/-202 (commit 69d2b92)
```

R3 is complete. The naming audit is **PASS, 0** at `4385c88` (9/9 family
files) and at HEAD (10/10 after `z_bringup.c` was added). A clean
`git archive` build at `4385c88` links `snd-hda-codec-creative.ko` with
srcversion `EF66362EC39D2EBEEA16A0A`, and the R3-time live module reported
the same srcversion. The live ZxR exposes **74** `scontrols` and the PCM map in
§0.2. The full hardware acceptance suite was **not** rerun on this build:
the last independent acceptance is **295 PASS / 0 FAIL / 14 SKIP** at
`1fee56e` (module srcversion `003B23E99BF496A0A37AFB9`, i.e. before the R3
remainder).

C6c+C8b are committed as `69d2b92` and were loaded on 2026-12-06: the ZxR
hardware acceptance suite passed with **296 PASS / 0 FAIL / 14 SKIP** and
**74** controls (`ae9-reload` rc 0; module srcversion `2225EF9B95AD76B3D3075A1`).
C8c, the S1 GPIO safety patch (04p), and the Z SE S1/S2 probe remain pending.
No driver source was edited for this report; no QEMU/VM was started.

This page separates **implemented/verified** from **planned/pending**.
Descriptors, plans, stubs, clean builds and read-only inventories are not
hardware support.

Legend: **[E]** observed command/build/inventory result, **[D]** derived,
**[?]** not tested here.

---

## 0. Verified state (R3 + current C6c+C8b)

### 0.1 Audit, build and live identity

| Check | Result |
|---|---|
| Naming audit at `4385c88` | **PASS**, 9/9 files clean, **0** offending lines, rc 0 [E] |
| Naming audit at HEAD | **PASS**, 10/10 files clean, **0** offending lines, rc 0 (adds `z_bringup.c`) [E] |
| C6c+C8b commit | `69d2b92`; build 0 warnings, audit PASS 0; installed via DKMS and ZxR-gated (296 PASS / 74 controls); no Z SE run [E] |
| Source built for live identity | clean `git archive 4385c88`, 295 entries, no build products [E] |
| Clean `make -j4` | rc 0; `MODPOST`; `LD [M] snd-hda-codec-creative.ko`; no warning/error [E] |
| R3 archive-built module | `9,235,032` bytes; sha256 `92dee01b…b25443`; srcversion `EF66362EC39D2EBEEA16A0A` [E] |
| R3-time live identity (03l) | srcversion `EF66362EC39D2EBEEA16A0A` — matched the archive build; installed `.ko.xz` 288,040 B / 1,810,349 B, sha256 `c95eee8b…4d3a9c` [E] |
| **Current** live module (C6c+C8b) | srcversion `2225EF9B95AD76B3D3075A1`; installed `.ko.xz` 290,584 B, sha256 `1b89e48c…e1d771`; decompressed sha256 `8252f2c1…b7ff13`; version `0.14.0-zxr` [E] |
| Current live ZxR controls | **74** `scontrols` [E] |
| Current live PCM map | 0 duplex, 1 playback, 2 capture, 3 capture, 4 playback, 5 playback, 6 capture [E] |
| Current live module parameters | `z_probe_ready=8`, `z_family=N`, `z_hw_stage=0` [E] |
| ZxR acceptance at `69d2b92` / 2225 | **296 PASS / 0 FAIL / 14 SKIP**, 74 controls, `ae9-reload` rc 0 [E] |
| Full hardware acceptance at `4385c88` / EF66 | **not run** [?] |
| Independent acceptance before R3 remainder | **295 PASS / 0 FAIL / 14 SKIP** at `1fee56e`, srcversion `003B23E9…` [E] |

Environment: Linux `7.3.6-200.fc44.x86_64`, gcc `16.2.1 20261029`,
GNU Make `4.4.1`. Live inventory timestamp: `2026-12-06 21:38:24 UTC`
(`23:38:24 EET`). The live card is card 3, ALSA id `ZxR`, driver `SB-ZxR`.

The module identity proof is **srcversion**, not the `.ko` file hash. For
the R3 verification ([03l](03l-r3-verified.md) §2–§3), the archive build and
the then-live installed module both reported
`EF66362EC39D2EBEEA16A0A`; their bytes differed because the package `.ko`
has debug info removed and is compressed. That proved the `4385c88` source.

The **current** module is a different build: C6c+C8b `69d2b92`, srcversion
`2225EF9B95AD76B3D3075A1`, installed via DKMS, and accepted by the ZxR
suite at 296 PASS / 0 FAIL / 14 SKIP ([PROGRESS](PROGRESS-2026-12-06.md)
§3). Do not use EF66 to describe the current live module; EF66 is the R3
build identity, 2225 is the current one. Both carry vermagic
`7.3.6-200.fc44.x86_64 SMP preempt mod_unload`.

### 0.2 Live PCM map

Inventory from `/proc/asound/card3` [E]:

| PCM | Direction | Live ID |
| ---: | --- | --- |
| 0 | playback + capture | `ZxR ACM` |
| 1 | playback | `ZxR Direct Stereo` |
| 2 | capture | `ZxR What U Hear` |
| 3 | capture | `Sound Blaster ZxR DBpro Optical In` |
| 4 | playback | `Sound Blaster ZxR DBpro Optical Out` |
| 5 | playback | `Sound Blaster ZxR DBpro Optical Passthrough` |
| 6 | capture | `Sound Blaster ZxR DBpro Rear RCA In` |

`aplay -l` reports devices 0, 1, 4, 5 for card 3; `arecord -l` reports
devices 0, 2, 3, 6. `pcm0p`/`pcm0c` are one duplex PCM. The full ordered
list of the 74 `scontrols` is in [03l](03l-r3-verified.md) §4; the count and
order are the live module's, not a planning estimate.

---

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
| C7b/C7c jack/controls | `5b840f3` | jack/validity/bind/unbind/output state, debugfs/monitor/capture controls |
| R2 rename | `b358a62` | family `zxr_*` functions/types → `z_*`; audit 688 |
| R1 rename | `71e446d` | family `ZXR_*` macros/enums → `Z_*`; audit 183 |
| R3 data move | `6fb1b2b` | ZxR tables/profiles/defaults → `cards/z/zxr/zxr_data.c`; audit 165 |
| C8a opt-in/select | `4622b3a` | `z_family`, Z SE board selection |
| z_probe_ready | `2810bf4` | bitmask parameter; live value 8 (ZxR only) |
| z-enable guard | `fe412d2` + 05q | requires the selected card's `z_probe_ready` bit |
| z-enable install | `81057cf` | `ae9-z-enable` packaging helper |
| Z SE skeleton | `da45c0f` + C8a | `zse_pcm_init` uses C5; bring-up/controls were stubs until C8b wired them in `69d2b92` |
| R5 rename | `642498d` + `5f73811` | family-facing `creative_zxr_*` API → `z_*`; audit 136 |
| **R3 remainder** | **`4385c88`** | **card helpers/data moved, two direct includes removed, `z_family.c` owns include order; audit PASS 0** |
| C6c | `69d2b92` | family sequence hooks and Z SE first-probe path committed; build 0 warnings, audit PASS 0 (10 files); ZxR gate passed, no Z SE hardware |
| C8b | `69d2b92` | Z SE bring-up/PCM0 playback/Master controls committed; Z SE card still untested |
| C8c | not in `69d2b92` | probe hardening, pre-probe bit-4 clear, S1/S2 gate |

The R3 remainder moved the remaining ZxR helpers and macros into
`cards/z/zxr/`, removed `#include "zxr/zxr_pcm.c"` and
`#include "zxr/zxr_seq.c"` from the family files, and made `z_family.c` the
single owner of the unity-build order. It added generic hooks used by the
family engine:

- `z_set_volume`, `z_select_direct_output`;
- `struct z_pcm_profile` optical/xcap hooks;
- `struct z_outfx_tables` and `z_outfx_tables()`;
- `z_pin_hw(chip, Z_SEQ_*)`, descriptor `capture_max`/`mic_boost_max`, and
  `z_card(chip)->dbpro_cad`.

The audit moved **136 → PASS 0** at `4385c88` (9 files). It remains
**PASS, 0** at HEAD after `z_bringup.c` made it 10 files. The clean build and
live srcversion match described in §0.1 are the build-identity evidence; no
behavior change is claimed from source inspection alone.

C6b2 is applied: family helpers exist and only the ZxR descriptor has
`seq_hw`. The Z/Zx/Z SE rows still have `.seq_hw == NULL`, so family helpers
cannot bring those cards through capture/route paths yet. C6c+C8b landed as
`69d2b92`: `zse_bringup()` now calls `z_bringup_minimal()`,
`zse_controls_add()` calls `z_master_controls_add()`, and the common probe
writes `z_probe_ready`. That commit builds and audits clean, but it has not
been loaded or run on a Z SE card. C8c is **not** in `69d2b92`; bit 4 is
still set-only, not cleared at probe start. The live `z_probe_ready` value
**8** is the ZxR bit: `z=no zx=no zse=no`.

R2 (`b358a62`) is a pure rename: 200 identifiers / 939 lines, no statement,
value, mixer-name or ABI change. R1 (`71e446d`) is likewise a pure rename
(550 family macro/enum occurrences). R5 (`642498d` + `5f73811`) is naming
only. None of R1/R2/R5 changes a card's readiness by itself.

The last independent full acceptance is **295 PASS / 0 FAIL / 14 SKIP** at
`1fee56e` ([01w](01w-zxr-regression.md)), with the then-loaded module
srcversion `003B23E99BF496A0A37AFB9`. That run is **not** a run of the
`EF66362E…` build. The `4385c88` commit message records 74 controls and 295
acceptance PASS; the 74-control part is independently re-observed live at
`EF66362E…` in [03l](03l-r3-verified.md), but the full 295-check suite was
not rerun there. Do not describe the 295 PASS result as belonging to
`EF66362E…` without a new run.

---

## 2. Per-card matrix

| Card | PCI / codec | State | Evidence | Blocking item |
| --- | --- | --- | --- | --- |
| **ZxR** | `0012:0033` / `11020033` (+ DBpro `003F`) | **implemented, regression baseline** | Audit **PASS 0** at `4385c88` and HEAD; clean archive build rc 0; R3 live module `EF66362E…` matched; current live module `2225EF9B…` (C6c+C8b); live **74** controls and PCM map 0–6; **296 PASS** at `69d2b92`, earlier **295 PASS** at `1fee56e` | rerun full acceptance on the R3 `EF66362E…` build; S1 is Z SE work, not a ZxR blocker |
| **Z SE** | `0012:0028` / `11020028` | **bring-up committed; no hardware probe** | C8a selects it; C5 `zse_pcm_init` calls `z_pcm_init_base`; C6c+C8b (`69d2b92`) wire `zse_bringup`/`zse_controls_add` to `z_bringup_minimal`/`z_master_controls_add`; Z SE `seq_hw` is still NULL; bit 4 set-only; no card run | C8c pre-probe clear, 04p GPIO safe ladder, then S1/S2 hardware |
| **Z** | `0012:0023/0024/0027` / `11020023/24/27` | **refused, pending** | descriptors only; `z_pci_match` accepts ZxR and (with `z_family`) Z SE only; no board ops; no `seq_hw` | after Z SE S1–S4: open 0023/24/27, board ops, family data, S1–S4 |
| **Zx** | `0012:0025` / `11020025` | **refused, pending** | descriptors only; no `cards/z/zx/` ACM code; no `seq_hw`; bit 2 clear | after Z SE S1–S4: open 0025, ACM/FP quirks, S1–S4 |

The Z SE and Z/Zx rows are deliberately refused/bounded. Do not treat a
descriptor, a build pass, the `z_family` option, or the ZxR live inventory as
support for them.

---

## 3. Feature matrix

| Area | ZxR | Z | Zx | Z SE |
| --- | --- | --- | --- | --- |
| Identity/descriptor | done | done | done | done |
| Board/ops | ZxR path + `zxr_ops` | no ops | no ops | `zse_ops` implemented (C6c+C8b) |
| Root selection | ZxR | refused | refused | `z_family` + `0028` select; bring-up committed, untested |
| Family `seq_hw` data | present in `zxr_data.c` | absent | absent | absent; S1 path does not use it |
| Bring-up | implemented | blocked | blocked | implemented (C6c+C8b), untested |
| PCM 0 | implemented | blocked | blocked | `z_pcm_init_base` wired; untested |
| PCM 2/3/4 | implemented (ZxR map) | blocked | blocked | not wired |
| Master volume/switch | implemented (C7a) | code exists, not wired | code exists, not wired | implemented (C8b), untested |
| Full mixer | implemented; **74 live** | blocked | blocked | S1 minimal only |
| Capture/WUH | implemented | blocked | blocked | helpers present; not wired at S1 |
| InFX/OutFX | `z_fx.c` + `zxr_data.c` | code, not wired | code, not wired | code, not wired |
| Optical/DDL | implemented (DBpro) | pending | pending | pending |
| Suspend/reload | implemented for ZxR | blocked | blocked | blocked |
| Config/udev | ZxR active | dormant | dormant | dormant; z-enable refuses |
| Probe test | smoke PASS (last recorded) | SKIP | SKIP | SKIP |
| Naming audit | **PASS 0** | — | — | — |

---

## 4. Remaining work

### 4.1 Rename / audit

**No rename work remains.** R2 (`b358a62`), R1 (`71e446d`), R3 data
(`6fb1b2b`), R5 (`642498d`), and the R3 remainder (`4385c88`) are applied.
`tests/z-family-names.sh` is **PASS, 0** at `4385c88` (9 files) and at HEAD
(10 files after `z_bringup.c`); the audit test itself is unchanged, and the
C6c+C8b source still passes it. R4's gate is satisfied. Do not re-open the
136/165 audit numbers as current; they are history.

### 4.2 C6c+C8b landed; C8c and S1 remain

The original combined C6c+C8b patch (`02q`) was based on `1fee56e` (R5 + R3
**data**) and fails `git apply --check` on the R3 remainder with six rejects
([FINAL-GATE](FINAL-GATE.md) §1.2). The re-resolved candidate
([02r](02r-final-combined.md)) fixed that and landed as **`69d2b92`**
(`z: add the Z SE first-probe bring-up and master controls (C6c+C8b)`):
14 files, `+512 / -202`, build 0 warnings, audit **PASS 0** (10 files).
The committed tree now has `cards/z/z_bringup.c`, the Z SE
`zse_identify`/`zse_bringup`/`zse_shutdown`/`zse_controls_add` ops wired to
the family helpers, and the common-probe `z_probe_ready` write.

That commit passed the **ZxR** gate: installed via DKMS (`ae9-reload` rc 0),
296 PASS / 0 FAIL / 14 SKIP, 74 controls, current srcversion
`2225EF9B95AD76B3D3075A1` ([PROGRESS](PROGRESS-2026-12-06.md) §3). It did
**not** probe a Z SE card, so it is not S1 evidence. C8c, the 04p GPIO
safe ladder, and the Z SE S1/S2 hardware run remain.

1. **C6c — family sequence API (landed in `69d2b92`)**.
   - `zxr_set_pin_configs`, `zxr_prepare_codec`, `zxr_route_init` and
     `zxr_restore_processed_route` are on the family sequence path, with
     `seq_ops` hooks (`set_pin_configs`, `pmr1`, `mute_pins`,
     `setup_output`, `direct_route`, `set_dsp_ref`) plus `direct_clock`,
     `start_streams` and `gpio_command`.
   - The ZxR pin table, PMR1, DBpro, line-in, output router, Direct,
     DSP-ref and card tables stay in `zxr_seq.c`/`zxr_data.c`.
   - Residual: the Z SE descriptor still has no `seq_hw` row. S1 does not
     use it, but S3/S4 capture/route work will need the pins/streams/RCA/
     clock data from 04b/04c.
   - Gate: ZxR bring-up/routes/capture and full acceptance passed after
     `69d2b92` (296 PASS / 74 controls, `ae9-reload` rc 0). The dmesg
     sequence was not separately re-quoted for this note; the documented
     order remains `before-reset`, `after-reset`, `after-mic-d0`, PMR1, DSP
     ready. No Z SE card is expected here.

2. **C8b — real Z SE bring-up/PCM0/Master (landed in `69d2b92`)**.
   - Uses the family helpers `z_identify_codec`, `z_hda_start`,
     `z_bringup_minimal`, `z_master_controls_add` and `z_shutdown`;
     `zse_identify`/`zse_bringup`/`zse_controls_add`/`zse_shutdown` are
     thin wrappers. `zse_pcm_init` keeps `z_pcm_init_base` (PCM 0 only).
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
     §6.5).

3. **C8c — probe hardening and S1/S2**.
   - Clear the Z SE `z_probe_ready` bit before a probe. Refuse before
     `snd_card_new` for wrong subsystem, invalid BAR0/BAR2, no codec
     answer, wrong vendor/SSID, firmware failure or PCM/control failure;
     never fall back to AE.
   - Add the marker/refusal contract from 05s; keep the `z-enable` guard
     and `tests/z-enable-guard.sh` unchanged.
   - Gate: S1 + S2 (10 reloads, 5 suspend/resume), probe script PASS,
     `z-enable --status` shows Z SE ready only after S1, and ZxR
     acceptance stays green.

4. **S1 GPIO safety** ([04o](04o-s1-gpio-risk.md)).
   - The current S1 path calls `z_select_output()` and, at
     `z_hw_stage >= 2`, drives Z SE pins 7 and 4 through BAR2; pin 1 is
     skipped only while `z_pin1_verified=0`. Those writes are not
     hardware-verified.
   - 04o adds `z_out_gpio` (default 0 = read-only GPIO dump; 2 = audible
     minimum: line-out widget 0x0b + pin 7 + DAC2PORT, pin 4 and pin 1
     untouched). It is **not** in `69d2b92`. The rebased Patch A
     ([04p](04p-gpio-patch-a.md)) is apply/build-checked on the R3 base but
     is not committed; Patch B depends on `z_bringup.c`, which now exists.
   - Choose explicitly before probing: safe probe (`z_out_gpio=0`,
     playback expected to SKIP), risk-accepted audible probe
     (`z_out_gpio=2`), or no 04o (pins 7/4 driven unconditionally; do not
     probe without a risk decision). Never set `z_pin1_verified=1` in S1.
   - Use `04m` as the authoritative runbook, first probe on a freshly
     loaded module (`z_probe_ready=0`), `modprobe -r` between attempts,
     and never use bit 4 alone as proof of C8c/S2. No Z SE card is
     available here, so S1/S2 are **SKIP, not PASS**.

---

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

---

## 6. Evidence log

| Check | Command / source | Result |
| --- | --- | --- |
| Name audit | `tests/z-family-names.sh` at `4385c88` / HEAD | **PASS**, 9/9 at `4385c88`, 10/10 at HEAD, **0** offending lines, rc 0 [E] |
| Clean archive build | `git archive 4385c88`; `make -j4` | rc 0; `9,235,032` B; sha256 `92dee01b…`; srcversion `EF66362E…` [E] |
| R3 live identity | `/sys/module/.../srcversion` at 03l | `EF66362EC39D2EBEEA16A0A`, matched archive build [E] |
| Current live module | `/sys/module/.../srcversion` | `2225EF9B95AD76B3D3075A1` (C6c+C8b) [E] |
| Current installed module | `.ko.xz` 290,584 B; sha256 `1b89e48c…`; decompressed sha256 `8252f2c1…` | version `0.14.0-zxr`; vermagic matches [E] |
| Live controls | `amixer -c ZxR scontrols \| wc -l` | **74** [E] |
| Live PCM map | `/proc/asound/card3/pcm*/info` | PCM 0 duplex; 1,4,5 playback; 2,3,6 capture [E] |
| Live parameters | `/sys/module/.../parameters` | `z_probe_ready=8`, `z_family=N`, `z_hw_stage=0` [E] |
| ZxR acceptance at `69d2b92` | `tests/zxr-acceptance.sh --with-hardware --release-pipewire` | **296 PASS / 0 FAIL / 14 SKIP**, 74 controls, `ae9-reload` rc 0; srcversion `2225EF9B…` [E] |
| Independent acceptance | `tests/zxr-acceptance.sh` at `1fee56e` | **295 PASS / 0 FAIL / 14 SKIP**, rc 0; module srcversion `003B23E9…` [E] |
| Acceptance at R3 EF66 | `tests/zxr-acceptance.sh --with-hardware` | **not rerun** at `4385c88` / `EF66362E…` [?] |
| Software test runner | `tests/z-family-all.sh --no-hw` at `a0381ea` | 4 PASS, 0 FAIL, 4 SKIP [E] |
| Smoke no-card | `tests/z-family-smoke.sh` at `158a160` | now exits 77 (SKIP) when no Z-family card [E] |
| C6c+C8b commit | `69d2b92` | committed; build 0 warnings; audit PASS 0 (10 files); installed via DKMS; ZxR 296 PASS / 74 controls; no Z SE run [E] |
| C6c+C8b static candidate | `02r`, `.ko` `9,299,576` B, srcversion `2225EF9B…` | applied/built on `541ddd8`; static ZxR 12/12 and Z SE contract 17/17; superseded by `69d2b92` [E] |
| S1 GPIO safe ladder | `04p` Patch A (`z_out_gpio`, default 0) | rebased/apply/build-checked on `4385c88`; **not committed** [E] |
| S2–S4 probe coverage | `05ad`, `tests/z-family-probe*.sh` | S1 default and S2/S3/S4 checks added; no hardware run [E/?] |
| Z SE S1/S2 | `04m` runbook | not run; no Z SE hardware; bring-up committed but bit 4 unverified [?] |
| ZxR smoke | `tests/z-family-smoke.sh` | last recorded PASS: 74 controls, 48 kHz playback, 4 capture devices [E] |
| Probe test | `tests/z-family-probe.sh` | SKIP 77: no Z/Zx/Z SE card; ZxR ignored |
| Controls checker | `tests/z-family-controls.sh` | SKIP 77: no Z/Zx/Z SE card |
| Config checker | `tests/z-family-config.sh` | SKIP 77: no Z/Zx/Z SE card |
| z-enable status | `scripts/z/z-enable --status` | last observed `z_family=yes`; `z_probe_ready: value 8`; Z SE no |
| z-enable guard test | `tests/z-enable-guard.sh` | PASS 9/0 (fake root) |
| z-enable helper test | `tests/z-enable-test.sh` | PASS 44/0 |
| Script syntax | `bash -n scripts/z/z-enable tests/z-enable-*.sh tests/z-family-probe.sh` | PASS |

All audit/build/apply-check rows are source-only unless they name a live
sysfs/proc read. The 74-control and PCM-map rows are read-only live
inventory; they did not write a mixer value. The 296 PASS row is the
C6c+C8b `2225EF9B…` build; the 295 PASS row is the independent `1fee56e`
run. Neither is an acceptance run of `EF66362E…`. A SKIP is not a PASS for
promotion.

Gates:

```sh
make -j4
tests/zxr-acceptance.sh --with-hardware --release-pipewire
cd ../sbc && python3 -m unittest discover -s tests -q
cd ../audiomon && python3 -m unittest discover -s tests -q
```

Current ZxR baseline (`69d2b92` / `2225EF9B…`): **296 PASS / 0 FAIL / 14
SKIP**, 74 controls, PipeWire sinks OK. The earlier R3-independent baseline
was 295 PASS at `1fee56e`; a run on `EF66362E…` is still outstanding.
Unverified: full ZxR acceptance on the R3-remainder build; Z SE S1–S4;
Z/Zx card runs; optical pin, PCM 5, 6-ch WUH, Direct, rear jack, LED.

---

## 7. Docs status

- `docs/cards/ZSE.md`: **bring-up committed, no hardware**. C8a selects
  it; C5 `zse_pcm_init` calls `z_pcm_init_base`; C6c+C8b (`69d2b92`) wire
  `zse_bringup`/`zse_controls_add` to `z_bringup_minimal`/
  `z_master_controls_add`; Z SE `seq_hw` is still NULL; `z_probe_ready` bit
  4 has not been observed set; no card/PCM run. Do not claim S1, PCM0 or
  Master controls until the hardware run.
- `docs/cards/Z.md`/`Zx.md`: **scaffolding/pending**. Descriptors only;
  C8a accepts only ZxR and Z SE (with `z_family`); Z/Zx refused; no
  `seq_hw`, no runtime evidence.
- `docs/cards/ZxR.md`: supported/experimental. R3 is complete and the
  audit is PASS 0. The current live module is `2225EF9B…` (C6c+C8b) with
  74 controls, the PCM map in §0.2 and **296 PASS / 0 FAIL / 14 SKIP**;
  the R3 `EF66362E…` build has 74 controls and the same map but no
  acceptance run of its own. The code list names
  `cards/z/zxr/zxr_data.c`, `zxr_core.c`, `zxr_seq.c`, `zxr_pcm.c` and
  `zxr.h`.
- `docs/dev/reverse/RENAMES.md`: R2 688, R1 183, R3 data 165, R5 136,
  **R3 remainder PASS 0 at `4385c88`**; HEAD is PASS 0 with 10/10 files
  after `z_bringup.c`. Do not describe the family files as mid-rename.
- `scripts/z/z-enable`: requires `z_probe_ready`; live ZxR value 8 does not
  authorize Z SE; do not bypass. The fake-root guard test is
  `tests/z-enable-guard.sh`.

---

## 8. Sources

- Commits: `4385c88` (R3 remainder, verified source), `69d2b92`
  (C6c+C8b), `642498d` + `5f73811` (R5), `6fb1b2b` (R3 data), `71e446d`
  (R1), `b358a62` (R2), `5b840f3` (C7b/C7c), `2d64fe7` (C6b2),
  `3cde4f2` (audit test), `0c554f0`, `2810bf4`, `1399292`, `4622b3a`,
  `fe412d2`, `9303988`, `eeeb096`, `81057cf`. Docs/tests after the source
  commit: `c612e27`, `158a160`, `541ddd8`, `06c052f`, `0a735e4`,
  `5c03bd0` (not driver changes except `69d2b92`).
- Root/code: `creative_core.c` (`z_family`, `z_probe_ready`),
  `cards/z/z_pcm.c`, `z_core.c`, `z_seq.c`, `z_cards.c`, `z_fx.c`,
  `z_dsp.c`, `zse/zse.c`, `zxr/*`; `cards/common/creative_board.h`.
- Tests: `tests/z-family-names.sh`, `tests/z-family-{probe,smoke,controls,config}.sh`,
  `tests/z-enable-guard.sh`, `tests/z-enable-test.sh`,
  `tests/zxr-acceptance.sh`.
- Plans/notes: `01w-zxr-regression.md`, `02r-final-combined.md`,
  `02q-c6c-c8b-over-r3r5.md`, `03j-r3-remainder.md`,
  `03k-r3-over-r5.md`, `03l-r3-verified.md`, `03m-z-family-descriptors.md`,
  `04m-s1-runbook.md`, `04o-s1-gpio-risk.md`, `04p-gpio-patch-a.md`,
  `05ad-s2-s4-probe.md`, `05m-zse-matrix.md`, `05q-z-enable-guard.md`,
  `05s-c8c.md`, `FINAL-GATE.md`.
