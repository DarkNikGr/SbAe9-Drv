# 05ae — Z-family completion matrix (definition of done)

Status: planning/evidence map, 2026-12-06. **Read-only document: no driver
source is changed here, no QEMU/VM, no module load, no audio.** This file
records the plan; it does not promote any card or edit a support claim.

Basis:

- Committed driver source: `4385c88` (R3 remainder), unchanged through HEAD
  `0a735e4`. `tests/z-family-names.sh` is **PASS, 0** (9/9 files). A clean
  archive build links `srcversion EF66362EC39D2EBEEA16A0A`; the live loaded
  module has the same srcversion and the live ZxR exposes **74** `scontrols`
  and PCM 0–6.
- Last independent full ZxR acceptance: **295 PASS / 0 FAIL / 14 SKIP** at
  `1fee56e`, srcversion `003B23E9…`. It is **not** an acceptance run of the
  `EF66…` build.
- The shared worktree was moving while this was written. It carries
  uncommitted `02r` C6c+C8b work (`cards/z/z_bringup.c`, `zse.c` wired,
  `zxr_seq_ops`, card hooks). `C8c`, `04o` and the Z SE `seq_hw` row are not
  present. Such cells are marked **wt** and are not committed evidence.
- Where docs and live source disagree, this matrix records both; it does not
  rewrite the card docs.

Legend: **done** = implemented and evidenced; **scaffold** = structures/
stubs exist, path not connected; **absent** = no implementation; **HW** =
software path exists but only physical hardware can close it; **wt** =
uncommitted working-tree work; **target** = documented goal, not code.

---

## 1. Per-card state

| Field | ZxR | Z SE | Z | Zx |
| --- | --- | --- | --- | --- |
| **id** | `Z_CARD_ZXR` (3) | `Z_CARD_ZSE` (2) | `Z_CARD_Z` (0) | `Z_CARD_ZX` (1) |
| **codec SSID** | `11020033` (+ DBpro `1102003F`) | `11020028` | `11020023/24/27` | `11020025` |
| **descriptor row** | done: `Z_CARD_ROW_ZXR`, `z_cards[5]` | done: `z_cards[4]` | done: three rows `z_cards[0..2]`; board selection bug: `creative_board_z.z = &z_cards[0]` | done: `z_cards[3]`, `Z_CAP_FRONT_PANEL` |
| **ops** | done: `zxr_ops` (no generic `bringup`/`shutdown` hook) | scaffold (HEAD: stubs return `-EOPNOTSUPP`; wt: C8b wires identify/bringup/PCM0/Master/shutdown) | absent: `creative_board_z.ops == NULL`; IDs refused by `z_pci_match` | absent: `creative_board_zx.ops == NULL`; ID refused |
| **seq_ops** | wt: `zxr_seq_ops` (8 hooks); committed HEAD has none | absent (not required for S1; C6c wires ZxR first) | absent | absent |
| **profile** | done: `zxr_pcm_profile` + `zxr_fx_profile` | scaffold: family `z_pcm_default` only (`pcm0_capture=false`); no card PCM/FX profile | scaffold: family `z_pcm_default` only; no card profile | scaffold: family `z_pcm_default` only; no card profile |
| **controls** | done: **74** live `scontrols` | scaffold: HEAD `zse_controls_add` = `-EOPNOTSUPP`; wt = Master Volume/Switch only; target 82 | absent/unwired; target 82 (3-source `Input Select` still `[?]`) | absent/unwired; target 82 + optional `Headphone Jack` only after ACM detect |
| **PCM map** | done: 0 duplex, 1p, 2c, 3c, 4p, 5p, 6c; DBpro 3/4/5/6 conditional on presence | scaffold: `z_pcm_init_base` wired, unreachable; target 0p only at S1/S2, +2c/3c/4p at S3/S4; no `pcm0c` in this plan | absent; target 0p, 2c, 3c, 4p; no PCM 1/6 | absent; target same as Z + ACM; no PCM 1/6 |
| **docs** | `docs/cards/ZxR.md` experimental regression baseline; 293/74 claim is stale vs 295 at `1fee56e` | `docs/cards/ZSE.md` scaffolding; still says stub, stale against wt C8b | `docs/cards/Z.md` scaffolding | `docs/cards/Zx.md` scaffolding |
| **tests** | smoke PASS (74); `zxr-acceptance` 295 at `1fee56e`, not rerun on EF66; controls/config/probe deliberately exclude ZxR | scripts exist but SKIP without card; S1 fake-root being extended; no card observed; bit 4 never seen | scripts exist but SKIP; no per-ID fixtures; no card | scripts exist but SKIP; no ACM/jack fixtures; no card |
| **`z_probe_ready` bit** | 8 (observed live) | 4 (never observed; clear today) | 1 (clear) | 2 (clear) |

Notes:

- `Z_PROFILE_ROW` leaves `.fx`, `.pcm`, `.seq_hw`, `.seq_ops` NULL; only the
  ZxR row supplies `fx`/`pcm`/`seq_hw` (and `seq_ops` in wt). The family
  helpers therefore return `-EOPNOTSUPP`/skip for the Z3 cards.
- `z_pci_match` accepts ZxR always and Z SE only with `z_family`; Z/Zx are
  refused before board selection. A descriptor is not a binding.
- The live 74-control/0–6 PCM inventory is ZxR evidence only. It is not
  evidence for Z, Zx or Z SE.

---

## 2. Stage gates S1–S4

A **SKIP is not a PASS**. Mandatory items below cannot be skipped; optional
signal-path items may SKIP with a recorded reason, but then the card is not
"supported" yet.

### S1 — first probe: PCM 0 playback + Master only

| Card | bit | controls | PCM | dmesg / probe |
| --- | --- | --- | --- | --- |
| **Z** (each 0023/24/27) | bit 1 (`value & 1`) | exactly `Master Playback Volume`, `Master Playback Switch`; `Card Model` allowed and must be `Sound Blaster Z`; no other `scontrols` | exactly `pcm0p`; `pcm0c` absent; PCM 1–6 absent; 48 kHz S16_LE stereo opens and runs | eight lines below with tag `Z` and the run's SSID; no WARN/BUG/timeout/refusal |
| **Zx** | bit 2 (`value & 2`) | same minimal set; `Card Model` = `Sound Blaster Zx`; no `Headphone Jack` at S1 | exactly `pcm0p`; no `pcm0c`; PCM 1–6 absent | eight lines with tag `Zx`, SSID `0x11020025` |
| **Z SE** | bit 4 (`value & 4`) | same minimal set; `Card Model` = `Sound Blaster Z SE` | exactly `pcm0p`; no `pcm0c`; PCM 1–6 absent | eight lines with tag `Z SE`, SSID `0x11020028` |
| **ZxR** | bit 8 (`value & 8`) | not on this ladder; already at S4/reference | already full map 0–6 | existing `ZxR:` lines; acceptance suite is authority |

Required S1 dmesg (Z/Zx/Z SE; substitute the exact card tag and SSID; fix the
printed strings before S1 if a tag differs):

```text
Sound Blaster <Card> detected: first-probe opt-in enabled
<Card>: GCAP 0x<hex>, STATESTS 0x<hex>, output SD base 0x<hex>
Z: codec-type Zx, 37 dwords
<Card>: main codec confirmed (SSID 0x11020023|24|25|28)
<Card>: DSP ready (ctefx.bin, 0x40004 = 1)
<Card>: PCM 0 path ready (stage 2)
IRQ <n> registered
<Card>: first-probe card registered (no debugfs yet)
```

Forbidden S1: any `WARNING`, `BUG`, `Call Trace`, `timeout`, refusal string,
`pcm0c`, PCM 1–6, AE names, ZxR-only names, `Output Select`, `Speaker
Config`, FX/optical/capture controls, `PCM Bit Depth`, `Capture Bit Depth`.

### S2 — reload / suspend / resume

| Card | pass criteria |
| --- | --- |
| **Z** (each ID) | 10 consecutive `modprobe -r` + reload cycles and 5 suspend/resume cycles; each successful probe restores the card, `pcm0p` only, Master controls + `Card Model`, and bit 1; no stale bit without a card; no WARN/BUG/timeout. |
| **Zx** | same, bit 2. |
| **Z SE** | same, bit 4. |
| **ZxR** | same class of evidence already exists (bit 8); the required action is a fresh full acceptance run on the EF66 build, not an S2 reclassification. |

S2 dmesg: the eight S1 lines repeat after every successful reload and after
resume; any firmware timeout, WARN/BUG or missing bit is a FAIL. A
suspend/resume SKIP (VM, no permission) means S2 is **not PASS**; the
10-reload loop is never optional.

### S3 — PCM 2/3/4 (and optical controls)

| Card | PCM | controls | bit / dmesg |
| --- | --- | --- | --- |
| **Z** | `pcm0p` still present, `pcm0c` still absent; `pcm2c`, `pcm3c`, `pcm4p` present; `pcm2p` optional only if the profile exposes it; `pcm5p` optional; PCM 1/6 and opposite-direction endpoints absent | optical controls appear (`Optical Out Playback Switch`, `Optical Out Mirror Switch`); no FX/speaker map required yet | bit 1 remains; PCM/optical dmesg lines, no WARN/BUG |
| **Zx** | same as Z; ACM must not add PCM 1/6 or a second codec | same; ACM output/mic must not add ZxR names | bit 2 remains |
| **Z SE** | same; no DBpro, no Direct | same | bit 4 remains |
| **ZxR** | already full: 0 duplex, 1p, 2c, 3c, 4p, 5p, 6c when DBpro present; bit 8 | already full optical/DBpro controls | acceptance authority |

S3 dmesg: the S1 lines remain, the PCM 2/3/4 registration lines appear, and
there is no WARN/BUG/timeout. The mandatory part is the PCM map. Actual WUH
capture, optical input with a TOSLINK source, and optical output with a
receiver lock are hardware signal checks; if they SKIP, S3 is not fully
PASS.

### S4 — terminal gate: full control surface + config activation

The old S5 "full controls" check is folded into S4 here; otherwise
"supported" has no terminal definition.

| Card | controls | config | PCM / bit |
| --- | --- | --- | --- |
| **Z** (each ID) | exact 82-control golden map, names/types/order; `Input Select` is optional only while `[?]` and must not be invented; no AE/ZxR names | `creative-z.conf` + `creative-z-output.conf` installed; 89 rule active; `ACP_PROFILE_SET=creative-z.conf`; required ACP profiles, sinks and sources; 5.1 profile switch and restore; no `line_in`/`rear_rca`/PCM 6 | S3 map retained; bit 1 |
| **Zx** | 82-control map + optional `Headphone Jack` only after ACM jack detect is proven; otherwise absent | same shared Z3 profile; ACM must not introduce a ZxR-specific map | S3 map retained; bit 2 |
| **Z SE** | exact 82-control map; no optional HP | same shared Z3 profile; `SpeakerEqConfigs`/`VoiceEq` remain app data, not ALSA controls | S3 map retained; bit 4 |
| **ZxR** | 74-control ZxR map, byte-identical ordering | `creative-zxr.conf` + 89-zxr rule; existing ZxR profile switch | full 0–6 map; bit 8 |

S4 PASS also requires: `tests/z-family-controls.sh` PASS,
`tests/z-family-config.sh` PASS, no WirePlumber profile loss after the run,
no WARN/BUG, and a recorded BDF/card/srcversion/dmesg set.

---

## 3. Strict definition of "supported"

A card may be called **supported** only when every item below is true for
that exact subsystem. A descriptor, a clean build, a PASS naming audit, a
live inventory, a fake-root test, a SKIP, or a plan is **not** support.

1. **Source and ownership.** Card descriptor, board ops, `seq_hw`,
   `seq_ops`, PCM/FX profile and all control tables are card-owned; family
   files are audit-clean (`tests/z-family-names.sh` PASS 0); `make -j4`
   succeeds with no new warning; no card-only symbol is called directly from
   family code.
2. **Probe and refusal.** The exact PCI subsystem + codec SSID pair is
   accepted only through the documented opt-in (`z_family` /
   `driver_override`), never an id_table auto-bind. Wrong subsystem, wrong
   BAR, no codec answer, wrong vendor/SSID, firmware failure, PCM failure or
   control failure refuses before `snd_card_new`; no AE fallback.
3. **Bit discipline.** `z_probe_ready` starts clear for that card, is set
   only after `snd_card_register()`, and is never written from userspace.
   A failed probe leaves it clear; a stale bit without a card is a FAIL.
4. **S1–S4 PASS on hardware**, for every subsystem (`Z` has three), with
   mandatory items not SKIPped. QEMU/VM is not evidence.
5. **Controls.** Exact golden count, names, types, defaults, order and
   get/set readback; every forbidden AE/ZxR name absent. Z/Zx/Z SE: 82
   (plus optional Zx HP only if measured); ZxR: 74.
6. **PCM.** Exact device set/directions/rates/channels; the card's claimed
   playback, capture, WUH, optical and passthrough paths measured. Z3 S1–S4
   is playback-only on PCM 0; any doc claim of `pcm0c` needs its own measured
   gate.
7. **S2 stability.** 10 reloads + 5 resumes restore card, PCM, controls and
   bit each time; no WARN/BUG/timeout/firmware hang.
8. **Config.** Installed profile set + 89 rule + `ACP_PROFILE_SET`; required
   ACP/PipeWire profiles, sinks and sources; profile switch and restore;
   WirePlumber survives the run without losing output profiles.
9. **Claimed features.** FX/InFX/OutFX, EQ/Scout, speaker setup, capture,
   optical/DDL, suspend, DBpro/Direct/600 Ω/ACM are supported only where
   implemented **and** measured. Any remaining `[?]` removes that feature
   from the claim.
10. **Regression.** ZxR smoke/acceptance and the SBC/AudioMon suites pass on
    the same source tree; the card's own test scripts PASS, not SKIP.
11. **Docs.** Evidence is recorded (commit, srcversion, BDF, card id, dmesg,
    test output), and the card doc's status is changed only after 1–10.
    "Supported" is never inferred from "experimental" or from another card.

**Experimental, opt-in** is weaker: S1+S2 PASS, explicit hand-over, a
documented limit list, and no claim beyond the measured controls/PCM. It is
not "supported".

---

## 4. Software-complete and the work plan

**Software-complete (SW-C)** means every source/test/doc task that does not
need the physical card is merged and green; all remaining items are hardware
runs/measurements. SW-C is **not** experimental and **not** supported. A
SW-C card may still carry documented `[?]` defaults; those defaults can only
be replaced by hardware capture.

### 4.1 Shared prerequisites (all cards)

| # | Work | Exit gate |
| --- | --- | --- |
| P0 | Stabilise the tree: commit or park the uncommitted `02r` work; re-run `tests/z-family-names.sh`; record HEAD/srcversion; do not stack patches on a dirty tree. | audit PASS 0; source identity recorded |
| P1 | Land C6c+C8b over R3 remainder. Complete the missing Z SE `seq_hw` row; keep `zxr_seq_ops` card-owned; remove stale "skeleton" comments. | build rc 0; audit 0; ZxR static gate 12/12; fake-root S1 |
| P2 | Land `04o` A+B (`z_out_gpio` safe ladder) and C8c (pre-probe bit clear, refusal/marker contract) as separate commits. | build rc 0; audit 0; fake-root S1/S2; refusal tests |
| P3 | Extend fake-root fixtures to S1–S4 for each model/subsystem: exact dmesg, control whitelist, PCM map, bit, refusal, stale-bit. | `z-family-probe-test.sh` PASS; `z-family-all.sh --no-hw` PASS |
| P4 | Keep the ZxR regression path unchanged by P1–P3; source/read-only acceptance and audit stay green. | no ZxR control/PCM/dmesg delta |

Do not hand-merge `02q`; use a re-resolved artifact. Do not add an id_table
entry to force a bind.

### 4.2 Per-card order to SW-C

**Z SE** (do this first; it is the reference Z3 bring-up)

1. Add the Z SE `seq_hw` row (pins/streams/RCA/clock values from 04b/04c),
   or prove the minimal path does not read it; no family helper may see NULL
   on a reachable S1 path.
2. Finish C8c: clear bit 4 before probe; refuse wrong SSID/BAR/firmware/PCM/
   controls before `snd_card_new`; exact refusal markers; no AE fallback.
3. Add S1/S2 fake-root fixtures: `pcm0p` only, no `pcm0c`/PCM 1–6, Master +
   `Card Model`, bit 4, eight exact dmesg lines, no WARN.
4. Static guards: forbidden AE/ZxR controls absent, no optical/FX/capture
   registration, `zse_controls_add` adds only Master. Record SW-C in the
   workstream notes; do **not** call Z SE supported.

**Z** (after Z SE S1–S4)

1. Fix selection: `creative_board_z` currently points only at `z_cards[0]`;
   select the descriptor by subsystem/SSID so 0023/24/27 each reach their row.
2. Add Z board ops (identify all three SSIDs, minimal bring-up, PCM 0,
   Master controls, shutdown) using the family helpers; open the three IDs
   in `z_pci_match` only under `z_family`; keep no id_table entry.
3. Add Z `seq_hw` (shared `z_pincfg_zbase`; 0027 uses `z_pincfg_z27`), a Z
   PCM profile/name, and the 82-control map; leave 3-source `Input Select`
   optional/`[?]` until measured.
4. Add fake-root fixtures for each of 0023/0024/0027 and the S1–S4 map;
   parameterise controls/config tests by `Z_MODEL=Z`.
5. Result: SW-C for three Z subsystems; each still needs its own hardware
   S1–S4.

**Zx** (after Z SE S1–S4)

1. Create `cards/z/zx/` for ACM/front-panel/jack quirks; add Zx board ops;
   open 0025 under `z_family`; preserve `Z_CAP_FRONT_PANEL`.
2. Add Zx `seq_hw`, PCM profile/name and the 82-control map; add
   `Headphone Jack` only after ACM jack detect is proven, never by default.
3. Add fake-root fixtures for Zx, including a negative test that HP is
   absent unless the ACM probe says otherwise.
4. Result: SW-C Zx; hardware S1–S4 decides support.

**ZxR** (regression baseline; SW-C once P4 is green)

1. Preserve the 74-control/0–6 PCM surface through P1–P3; fix the duplicated
   pin-readback comparison while touching the helper; re-run source/read-only
   acceptance.
2. The only remaining item is a fresh full hardware acceptance on the EF66
   build. Do not reclassify ZxR on the old 295-PASS run.

### 4.3 Hardware-only steps (cannot be closed in software)

- Z SE: safe probe (`z_out_gpio=0`), routing mode 1, audible mode 2, HP mode
  3; S1 card/PCM/Master/bit-4; S2 10 reloads + 5 resumes; S3 WUH/optical
  capture and optical playback; S4 PipeWire profile switch/restore.
- Z: the same S1–S4 sequence **per subsystem** (0023, 0024, 0027), including
  0027 pin-config readback and per-ID card model.
- Zx: the same S1–S4 sequence plus ACM jack/button/HP-detect measurement and
  front-panel output/mic routing.
- ZxR: fresh full acceptance on EF66; DBpro hotplug, optical source/receiver,
  Direct, DDL, 6-channel WUH and rear-jack checks as claimed.
- Cross-card measurements: GPIO pin 1/192KSR semantics, pin 7/4 transport,
  DAC2PORT values, Z PLL byte, DAC/ADC part numbers, post-reset pin 0x11,
  Master DAC NIDs, CORB/IRQ behaviour, and the actual optical pin (0x0c vs
  0x0d).
- WirePlumber/session-manager restore check after the card has been
  exercised; a restart of WirePlumber is not a substitute for a stable
  profile.

---

## 5. Known non-goals and hazards

### Non-goals

- No "supported" claim from a descriptor, build, audit, live inventory,
  fake-root test, plan or SKIP.
- No id_table entry, automatic bind, blacklist or forced unbind; opt-in
  stays `z_family` + `driver_override`.
- No Z/Zx/Z SE promotion before their own S1–S4; no generalising Z SE to Z
  or Zx.
- No Direct/DBpro/600 Ω/ACM controls on Z/Zx/Z SE unless separately proven;
  no ZxR-only names on Z3; no PCM 1/6 on Z3; no PCM 5 or 6-channel WUH on
  Z3; no 192 kHz 6-channel on Z3; no LED; no `SpeakerEqConfigs`/`VoiceEq`
  ALSA selector. ZxR keeps only what it already implements and measures.
- No `pcm0c` on Z3 in S1–S4; the Z default profile is playback-only. Do not
  flip `pcm0_capture` to satisfy an old test.
- No QEMU/VM as evidence; no hand-merged `02q`; no writing
  `z_probe_ready`; no `z_pin1_verified=1`; no bypass of `z-enable`.
- No support-claim edits in this task; only this plan file is written.

### Hazards

| Hazard | Why it matters | Control |
| --- | --- | --- |
| **GPIO pin 1 (192KSR)** | The INF calls pin 1 a rate-select line, but the in-tree output switch toggles it per output change; current code skips it only while `z_pin1_verified=0`, and path 0 vs BAR2 is unresolved. | Never set `z_pin1_verified=1` in S1–S4; `04o` removes pin 1 from the switch unconditionally. Treat any pin-1 write as a separate risk-accepted experiment. |
| **Pin readback bug** | `zxr_set_pin_configs()` writes `z_card(chip)->pincfg` but compares readback against the local `zxr_pin_configs[i].cfg`. Values match today; a future `zxr_data.c` edit silently desyncs the check. Reusing it for Z/Zx would report false pin diagnostics. | Fix the comparison to the same descriptor table and remove the duplicate table before Z/Zx reuse. The generic `z_set_pin_configs()` already compares `d->pincfg`. |
| **Set-only state bits** | `z_probe_ready` is OR-only (`z_probe_ready \| BIT(id)`); C8b does not clear it at probe start. A failed re-probe in the same module load can leave a stale bit. EAPD is write-only, so a successful write is not read-back proof. | Land C8c pre-probe clear; use `modprobe -r` between attempts; require bit + card, never bit alone. Never write the 0444 parameter from userspace. |
| **WirePlumber profile loss** | After the card is exercised, a restore-order race can make WirePlumber settle on an input-only profile set (all outputs missing). Restarting WirePlumber restores the saved route; it is not a driver failure. | In S4, assert `Active Profile` and expected sinks/sources after the run; restart WirePlumber once if needed, then re-check. Do not record a transient profile as PASS. |
| **Ungated output writes** | Without `04o`, `z_hw_stage=2` drives Z SE pins 7/4 through BAR2 and advertises a valid output; pin 1 is skipped only by the parameter. The Z SE GPIO map is unverified. | Default to `z_out_gpio=0` (read-only dump); use 1/2/3 only as explicit hardware steps. Pin 1 and pin 4 are never part of the safe default. |
| **Stale docs / moving tree** | `ZSE.md` still says stub while wt C8b is wired; `ZxR.md` says 293/74 while the last independent run is 295. Shared docs/tests are being edited concurrently. | Re-check `git status`, `git diff 4385c88 HEAD -- cards`, and the audit before acting. Do not cite a worktree cell as committed evidence. |

---

## 6. Compact checklist

- [ ] Tree stable; audit PASS 0; HEAD/srcversion recorded.
- [ ] C6c+C8b committed with Z SE `seq_hw`; `zxr_seq_ops` card-owned.
- [ ] `04o` A+B and C8c committed.
- [ ] S1–S4 fake-root fixtures per model/subsystem PASS.
- [ ] ZxR source/read-only acceptance and 74-control/0–6 map unchanged.
- [ ] Z SE SW-C; Z SW-C (three IDs); Zx SW-C; ZxR regression preserved.
- [ ] Hardware S1–S4 run per ID; no mandatory SKIP.
- [ ] Controls exact, PCM exact, bit exact, dmesg exact, config exact.
- [ ] ZxR fresh acceptance on EF66; SBC/AudioMon suites pass.
- [ ] Only then update card docs from scaffolding/experimental to supported.

**Do not change support claims in `docs/cards/*.md` from this file.** It
records the completion gate and the plan only.
