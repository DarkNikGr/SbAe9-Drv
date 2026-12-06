# 05ad — S2/S3/S4 probe coverage

Status: test/document update, 2026-12-06. Read-only: no driver source
changed, no QEMU/VM, no module load and no audio playback. Only these files
were edited:

- `tests/z-family-probe.sh`
- `tests/z-family-probe-test.sh`
- `docs/dev/reverse/05ad-s2-s4-probe.md` (this file)

Basis: `HEAD 158a160`. The stage ladder and acceptance rules come from
`05m-zse-matrix.md`, `04l-s1-pcm0p.md`, `04m-s1-runbook.md` and
`FINAL-GATE.md`. The probe is still a read-only checker: it never writes a
mixer value, plays/records audio, reloads a module or suspends the host.

## 1. Stage selection

`Z_PROBE_STAGE=S1|S2|S3|S4`; the default is now **S1** (previously S2). S1
keeps the exact first-probe contract:

- `pcm0p` present; `pcm0c` absent;
- `z_probe_ready & 4` nonzero;
- exactly `Master Playback Volume` and `Master Playback Switch`, plus
  `Card Model` when that amixer build lists card-interface controls;
- the eight exact Z SE dmesg lines and no WARN/BUG/bring-up failure;
- PCM 1/6 absent, PCM 2/3/4 absent (absence reported as SKIP at S1/S2).

S1 still refuses a ZxR and an unidentifiable card with exit 77. The Card
Model value is now checked against the selected card description (or an
explicit `Z_MODEL`) so a Z/Zx/Z SE card gets the matching string and a
mismatched `Card Model` still fails.

| Stage | PCM contract | Mixer contract | Extra evidence |
| --- | --- | --- | --- |
| S1 | `pcm0p` only, no `pcm0c`, no 1/6 | exact minimal whitelist | eight dmesg lines, bit 4 |
| S2 | same as S1 | same as S1, no new control | dmesg reload + PM markers; bit 4 retained |
| S3 | `pcm2c`/`pcm3c`/`pcm4p` required; `pcm2p`/`pcm5p` optional; no `pcm0c`, 1/6, or opposite-direction files | Master + both optical controls; ZxR/AE names forbidden | bit 4 and dmesg as S1; runtime audio is a SKIP |
| S4 | same as S3 | full 81-control Z3 surface + optional `Input Select`; ZxR/AE names forbidden | bit 4 and dmesg as S1 |

## 2. S2 — reload / suspend without doing either

The checker cannot reload a module or suspend the host. S2 therefore
validates the **state after** the operator's manual S2 run:

- the S1 PCM/control/bit-4 contract is still true;
- dmesg contains at least two `Z SE: first-probe card registered` lines
  (one S1 probe plus one reload probe) — a single registration is reported
  as SKIP, not PASS, because the reload loop was not observed;
- dmesg contains both `PM: suspend entry` and `PM: suspend exit` — absent
  PM evidence is a SKIP, not PASS (VM/remote or suspend not run);
- `z_probe_ready` still has bit 4 after that state is reached.

S2 still uses the S1 exact control whitelist, so any new control at S2 is a
FAIL. Any PCM 2/3/4 (either direction) appearing at S2 is also a FAIL.

## 3. S3 — playback and capture PCM map

The C5 Z/Zx/Z SE profile maps PCM 2 to What U Hear **capture**, PCM 3 to
optical-in capture and PCM 4 to optical-out playback. It does not require a
PCM 2 playback endpoint. The checker therefore encodes:

| PCM file | S3/S4 expectation |
| --- | --- |
| `pcm0p` | required |
| `pcm0c` | forbidden |
| `pcm1p` / `pcm1c` | forbidden |
| `pcm2c` | required (What U Hear) |
| `pcm2p` | optional: accepted if a card profile exposes it, otherwise SKIP |
| `pcm3c` | required (optical in) |
| `pcm3p` | forbidden (opposite direction) |
| `pcm4p` | required (optical out) |
| `pcm4c` | forbidden (opposite direction) |
| `pcm5p` | optional passthrough |
| `pcm5c` | forbidden (opposite direction) |
| `pcm6c` / `pcm6p` | forbidden (DBpro only) |

This covers the requested playback PCM 2/4/5 and capture PCM 2/3 surface:
PCM 4 playback and PCM 2/3 capture are required, PCM 5 playback is optional,
and PCM 2 playback is profile-optional because the current Z3 profile uses
PCM 2 for capture. Both `Optical Out Playback Switch` and
`Optical Out Mirror Switch` are required at S3.

A read-only checker cannot prove that WUH/optical capture or optical
playback actually moves samples or locks a receiver. That runtime check is
printed as a SKIP with the reason `hardware-dependent`.

## 4. S4 — full Z-family surface

S4 requires the full 81 non-optional controls from the Z3 golden map in
`02d-z-controls-golden.md` (`82` controls minus the planned `Input Select`).
`Input Select` is accepted when present and SKIPped when absent. Any other
control outside the golden map is a FAIL.

ZxR-only names (`Direct Output`, `ACM 600 Ohm Gain`, `Rear RCA In Mute
Switch`) are rejected on Z/Zx/Z SE at every stage. `Headphone Jack` is
accepted only on Zx; it fails on Z and Z SE. AE-only names and `Head Unit`,
`DBpro` and `ZxR` prefixes remain forbidden.

S4 checks the full **ALSA** surface and the S3 PCM map. It does not claim the
PipeWire `creative-z.conf` activation; that remains
`tests/z-family-config.sh`, as described in `05m-zse-matrix.md` S4.

## 5. Fake-root coverage

`tests/z-family-probe-test.sh` still needs no root, hardware, module load,
audio or PipeWire. It uses the same `Z_PROBE_ROOT` tree and stubs.

New coverage beyond the S1 cases:

- **S1 default**: an unset/empty `Z_PROBE_STAGE` runs S1.
- **S2 PASS**: same playback-only map; dmesg with one extra probe
  registration plus `PM: suspend entry` / `PM: suspend exit`; bit 4 set.
- **S2 SKIP**: no reload evidence and no suspend evidence are SKIPs, not
  PASSes.
- **S2 FAIL**: a new control (`Output Select`), a new PCM (`pcm2c`), or a
  cleared bit 4 fails.
- **S3 PASS**: `pcm2c`/`pcm3c`/`pcm4p` plus both optical controls;
  profile-optional `pcm2p` and optional `pcm5p` are also accepted.
- **S3 FAIL**: missing PCM 2 capture, PCM 3 capture or PCM 4 playback;
  `pcm0c` present; `pcm4c` in the wrong direction; missing optical
  control; ZxR-only `Direct Output`.
- **S4 PASS**: the 81 required golden controls, optional `Input Select`,
  and the S3 PCM map.
- **S4 FAIL**: a missing full-surface control, `Direct Output`,
  `ACM 600 Ohm Gain`, `Headphone Jack` on Z SE, an unknown extra control,
  an AE-only control, or missing PCM 2 capture.

The full S4 fixture is generated from the golden block in
`02d-z-controls-golden.md`, so the test fails if the document and the probe
list diverge.

## 6. Verification

```text
$ bash -n tests/z-family-probe.sh
$ bash -n tests/z-family-probe-test.sh
# both rc 0

$ tests/z-family-probe-test.sh
...
Checks: 153 PASS, 0 FAIL
RESULT: PASS
# exit 0

$ tests/z-family-probe.sh
Z-family first-probe checker
  [SKIP] no Z/Zx/Z SE card in /proc/asound/cards (ZxR ignored)

Checks: 0 PASS, 0 FAIL, 1 SKIP
RESULT: SKIP
# exit 77
```

The host has a ZxR and an AE-9 but no Z/Zx/Z SE card. The default checker
deliberately ignores the ZxR, so the real run is SKIP 77. `Z_PROBE_STAGE=S2`
and `Z_PROBE_STAGE=S4` produce the same 0 PASS / 0 FAIL / 1 SKIP result on
this host. No hardware S2/S3/S4 run was possible; the fake-root test
validates the stage logic only.

### SKIP rationale

| SKIP | Why |
| --- | --- |
| no Z/Zx/Z SE card | real host has only a ZxR (ignored) and an AE-9 |
| S2 no module reload | the manual reload loop was not observed in dmesg |
| S2 no suspend/resume | no `PM: suspend entry`/`exit` evidence (VM/remote or not run) |
| S3 PCM 2 playback absent | current C5 profile maps PCM 2 to capture |
| S3 PCM 5 absent/present | passthrough is optional and unverified |
| S3 opposite-direction PCM absent | `pcm3p`/`pcm4c`/`pcm5c` are not part of the Z3 map |
| S3 runtime audio | read-only checker does not play or record audio |
| S4 `Input Select` absent | planned control, not implemented in this tree |
| Zx `Headphone Jack` | optional only on Zx; not required for S4 |

A SKIP is not a PASS. The S1 `pcm0p`-only map, Master/`Card Model`
readback, bit 4 and the exact dmesg contract are still non-skippable.

## 7. Sources

- `docs/dev/reverse/05m-zse-matrix.md` S1-S4, summary and pass/skip rules.
- `docs/dev/reverse/04l-s1-pcm0p.md` §3-4 (exact S1 and S2-S4 matrices).
- `docs/dev/reverse/04m-s1-runbook.md` §3 (checker invocation and contract).
- `docs/dev/reverse/FINAL-GATE.md` §3, §6 (S1 evidence and S2 reload/resume).
- `docs/dev/reverse/02c-z-alsa-map.md` §1-2 (82 controls and PCM map).
- `docs/dev/reverse/02d-z-controls-golden.md` (golden Z3 control block).
- `tests/z-family-probe.sh`, `tests/z-family-probe-test.sh`.
