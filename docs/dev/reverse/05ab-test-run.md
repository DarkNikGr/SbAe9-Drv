# 05ab — Z-family test run (`--no-hw` and name audit)

Status: run complete, 2026-12-06, HEAD `a0381ea` (`docs: update workstream
1 status`). Test execution only: no driver source was edited, nothing was
built, no module was loaded or reloaded, and no QEMU/VM or full hardware
acceptance was run.

The tree moved from `cf2b8a0` to `a0381ea` during the session; those are
documentation commits only. Both commands below were re-run on `a0381ea`
and the outputs are the ones quoted here.

## 1. Commands and results

```sh
cd /home/darknik/work/zxr-final
./tests/z-family-all.sh --no-hw      # exit 0
./tests/z-family-names.sh            # exit 0
```

`z-family-all.sh --no-hw`:

```text
Z-family test runner
  root: /home/darknik/work/zxr-final/tests
  mode: --no-hw (hardware tests reported as SKIP)

  [PASS] z-family-names.sh        exit 0
  [SKIP] z-family-smoke.sh        --no-hw
  [SKIP] z-family-controls.sh     --no-hw
  [SKIP] z-family-config.sh       --no-hw
  [SKIP] z-family-probe.sh        --no-hw
  [PASS] z-enable-test.sh         exit 0
  [PASS] z-enable-guard.sh        exit 0
  [PASS] z-family-probe-test.sh   exit 0

Summary: 4 PASS, 0 FAIL, 4 SKIP (8 tests)
RESULT: PASS (SKIP is not a failure)
```

| # | Test | Kind | Result |
| ---: | --- | --- | --- |
| 1 | `z-family-names.sh` | source | **PASS** |
| 2 | `z-family-smoke.sh` | hardware | SKIP (`--no-hw`) |
| 3 | `z-family-controls.sh` | hardware | SKIP (`--no-hw`) |
| 4 | `z-family-config.sh` | hardware | SKIP (`--no-hw`) |
| 5 | `z-family-probe.sh` | hardware | SKIP (`--no-hw`) |
| 6 | `z-enable-test.sh` | fake root | **PASS** |
| 7 | `z-enable-guard.sh` | fake root | **PASS** |
| 8 | `z-family-probe-test.sh` | fake root | **PASS** |

Counts: **4 PASS, 0 FAIL, 4 SKIP, 8 total**. Runner exit `0`; there is no
`Failed:` line because no test failed.

`z-family-names.sh` run directly (same result as inside the runner):

```text
Z-family name audit
  [PASS] cards/z/z_cards.c: no family zxr tokens or direct zxr include
  [PASS] cards/z/z_core.c: no family zxr tokens or direct zxr include
  [PASS] cards/z/z_dsp.c: no family zxr tokens or direct zxr include
  [PASS] cards/z/z_family.c: no family zxr tokens or direct zxr include
  [PASS] cards/z/z_fx.c: no family zxr tokens or direct zxr include
  [PASS] cards/z/z_pcm.c: no family zxr tokens or direct zxr include
  [PASS] cards/z/z_seq.c: no family zxr tokens or direct zxr include
  [PASS] cards/z/z.h: no family zxr tokens or direct zxr include
  [PASS] cards/z/z/z_route.c: no family zxr tokens or direct zxr include

Files checked: 9; all clean
RESULT: PASS
```

Nine family files checked, **0 offending lines**, zero failures.

## 2. Environment

| Item | Value |
| --- | --- |
| Host kernel | `7.3.6-200.fc44.x86_64` |
| Driver module | `snd_hda_codec_creative` loaded |
| ALSA cards | 0 NVidia, 1 Generic, 2 AE-9, 3 **ZxR** |
| Card exercised by this run | none (`--no-hw`) |
| Tree state | HEAD `a0381ea`; `docs/dev/reverse/01w-zxr-regression.md` already modified by another workstream (left untouched) |

A real ZxR is present on this host, but the gate deliberately used
`--no-hw`, so no hardware script was executed by the runner. One ad-hoc
`tests/z-family-smoke.sh` invocation (no runner, no acceptance claim) saw
the ZxR and passed; see §5.

## 3. FAIL investigation

None. There were no FAIL results to investigate, and the direct
`z-family-names.sh` run also failed nothing.

The "names should now pass 0" target is met literally: the script counted
`0` offending lines across `cards/z/z_*.c`, `cards/z/z.h` and
`cards/z/z/z_*.c`. The audit strips `//` and `/* */` comments (so
historical mentions of `ZXR_*` in comments do not count) and ignores
`chip->zxr.` card state; it still rejects `creative_zxr_*` in family files.
The R5 rename (`docs/dev/reverse/04n-r5-creative-zxr.md`,
`05u-name-audit.md`) is therefore holding in the current tree.

Re-check on a later HEAD:

```sh
./tests/z-family-names.sh; echo "exit=$?"
```

Any regression prints one `[FAIL] token|include file:line: text` line per
offending line and exits `1`, which the runner would surface as a FAIL with
the last 20 lines of output.

## 4. Smoke test with no card

`tests/z-family-smoke.sh` does not use exit `77` for a missing card. Its
auto-detect path is:

```sh
CARD=$(awk -F'[][]' '/\[(ZxR|Zx|Z SE|Sound Blaster Z)/{print $2; exit}' /proc/asound/cards ...)
...
if [ -z "${CARD:-}" ]; then
	echo "  [SKIP] no Z-family card in /proc/asound/cards"
	exit 0
fi
```

So it prints `[SKIP]` but exits `0`. The runner maps exit `0` to `PASS`,
which means a full (non-`--no-hw`) run on a card-less machine reports the
smoke test as **PASS**, not SKIP. This is the known caveat already
documented in `01r-test-runner.md`.

Observed on this host by pointing a temporary copy at an empty cards file
(the script itself was not modified):

```text
Z-family smoke test
  [SKIP] no Z-family card in /proc/asound/cards
NOCARD_EXIT=0
```

Consequences:

- Use `--no-hw` when the intent is an explicit SKIP (as done here:
  `[SKIP] z-family-smoke.sh --no-hw`).
- When reading a full-run summary on hardware-less CI, treat a smoke PASS
  as "not applicable" unless its own output shows the card name and the
  per-check `[PASS]` lines.
- A future cleanup could make the no-card branch `exit 77` to match the
  other hardware scripts; that is not done here (test scripts are out of
  scope for this run).

## 5. Hardware SKIPs

Under `--no-hw` the runner never executes the four hardware scripts; they
are counted as SKIP with the reason `--no-hw`. The scripts also self-skip
on their own when run directly without a usable card, by design:

| Script | No usable card / wrong card | Exit |
| --- | --- | --- |
| `z-family-smoke.sh` | `[SKIP] no Z-family card in /proc/asound/cards` | `0` |
| `z-family-controls.sh` | `SKIP: no Z-family card detected ...` | `77` |
| `z-family-config.sh` | `SKIP: ...`; ZxR: `ZxR is outside the Z/Zx/Z SE profile map` | `77` |
| `z-family-probe.sh` | `SKIP: no Z/Zx/Z SE card in /proc/asound/cards (ZxR ignored)` | `77` |

The ZxR is intentionally ignored by controls/config/probe: those checkers
target the Z / Zx / Z SE family golden maps. A ZxR-only machine therefore
legitimately shows SKIP for tests 3–5 even without `--no-hw`.

Direct observation, not part of the gate: `tests/z-family-smoke.sh`
without arguments selected card `ZxR` and reported module loaded, 74 mixer
controls, 1 s of 48 kHz stereo playback, PCM 0 capture registered and 4
capture devices, `RESULT: PASS`. `tests/z-family-controls.sh` with no
argument exited `77` with `SKIP: no Z-family card detected` — the intended
ZxR exclusion. These were single read-only/1 s-silence invocations; no
profile switch, no probe stage, no full hardware acceptance was performed.

## 6. Scope and not-run list

Not run, as instructed:

- No driver source edit, no `make`, no `.ko` rebuild.
- No `modprobe`/`modprobe -r`, no module reload.
- No QEMU or VM.
- No `z-family-config.sh` (it changes and restores the PipeWire profile).
- No `z-family-probe.sh` hardware gate, no S1–S4 acceptance, no
  `zxr-acceptance.sh`/`zxr-testsuite.sh`.
- No mixer writes; `amixer` use was `cget`/read-only via the smoke and
  controls paths only.

The only machine-visible side effect is the smoke test's 1 s of silence to
`plughw:ZxR,0` in the ad-hoc run.

## Sources

- `tests/z-family-all.sh` — runner and result mapping.
- `tests/z-family-names.sh` — name audit, 9 files, 0 offending lines.
- `tests/z-family-smoke.sh:25-26` — no-card `[SKIP]` + `exit 0`.
- `tests/z-family-config.sh:168`, `tests/z-family-probe.sh:130` — ZxR
  exclusion / no-card `exit 77`.
- `docs/dev/reverse/01r-test-runner.md` — runner reference and the smoke
  exit-0 caveat.
- `docs/dev/reverse/05u-name-audit.md`, `04n-r5-creative-zxr.md` — naming
  rules this run re-verifies.
