# 01r — Z-family test runner

Status: runner added, 2026-12-06. `tests/z-family-all.sh` runs the eight
Z-family tests in a fixed order and prints one compact `PASS` / `FAIL` /
`SKIP` summary. It does not build the driver, load a module or use QEMU/VM;
it only invokes the existing scripts.

## Run

```sh
# Run everything; hardware tests self-skip when no card is present
./tests/z-family-all.sh

# Source-only and fake-root tests; hardware tests are reported as SKIP
./tests/z-family-all.sh --no-hw

# Force a specific ALSA card for the hardware tests
./tests/z-family-all.sh 1
./tests/z-family-all.sh --no-hw Zx
```

`CARD` is an ALSA card index or id and is forwarded only to the hardware
tests that accept it. Unknown options and more than one `CARD` exit `2`.

| Option / argument | Meaning |
| --- | --- |
| `--no-hw` | Do not execute the hardware tests; report them as `SKIP` |
| `CARD` | Optional card id/index passed to smoke/controls/config/probe |
| `-h`, `--help` | Print usage and exit `0` |

## What runs, in order

| # | Script | Kind | Needs a card | Short description |
| ---: | --- | --- | --- | --- |
| 1 | `z-family-names.sh` | source | no | Rejects `zxr_`/`ZXR_` names and direct ZxR includes in `cards/z/` family files |
| 2 | `z-family-smoke.sh` | hardware | yes | Module loaded, mixer controls, 1 s of silence playback, capture devices |
| 3 | `z-family-controls.sh` | hardware | yes | Read-only golden-control check against `02d-z-controls-golden.md` |
| 4 | `z-family-config.sh` | hardware | yes | udev/ACP profile set, `spa-acp-tool`, `pactl`, 5.1 profile switch and restore |
| 5 | `z-family-probe.sh` | hardware | yes | Z SE first-probe gate S1-S4; PCM map, bit 4, dmesg, minimal controls |
| 6 | `z-enable-test.sh` | fake root | no | Full enable/disable/status flow of `scripts/z/z-enable` under `Z_ENABLE_ROOT` |
| 7 | `z-enable-guard.sh` | fake root | no | `z_probe_ready` bit guards for `z-enable` |
| 8 | `z-family-probe-test.sh` | fake root | no | Fake-root tests for `z-family-probe.sh` (PASS/FAIL/SKIP fixtures) |

The source and fake-root tests are hardware-free and safe in CI. The
hardware tests only read the card, except `z-family-smoke.sh` (plays 1 s of
silence) and `z-family-config.sh` (temporarily switches the active PipeWire
profile to 5.1 and restores the original).

## Result mapping

The runner uses each script's exit status:

| Test exit | Runner result |
| ---: | --- |
| `0` | `PASS` |
| `77` | `SKIP` |
| anything else | `FAIL` |

`SKIP` is not a failure. The runner exits `1` only when at least one test
fails; a run with only `PASS` and `SKIP` exits `0`. Usage errors exit `2`.
A missing test script is recorded as `FAIL`, not `SKIP`.

Sample summary:

```text
  [PASS] z-family-names.sh        exit 0
  [PASS] z-family-smoke.sh        exit 0
  [SKIP] z-family-controls.sh     exit 77
          SKIP: no Z-family card detected (expected=0 actual=0 ...)
  [SKIP] z-family-config.sh       exit 77
          SKIP: no Z-family card detected (...)
  [SKIP] z-family-probe.sh        exit 77
          SKIP: no Z/Zx/Z SE card in /proc/asound/cards (ZxR ignored)
  ...
  [PASS] z-family-probe-test.sh   exit 0

Summary: 5 PASS, 0 FAIL, 3 SKIP (8 tests)
RESULT: PASS (SKIP is not a failure)
```

On a failure the runner prints the test name, its exit status and the last
20 lines of that test's captured output. On a skip it prints the test's
first `SKIP:` / `[SKIP]` line as the reason. Per-test output is captured
under a `mktemp -d` directory that is removed on exit.

### `z-family-smoke.sh` no-card behavior

`z-family-smoke.sh` exits `77` (`SKIP`) when it finds no Z-family card, after
printing `[SKIP] no Z-family card in /proc/asound/cards`. The runner therefore
reports it as `SKIP` with that line as the reason, like the other hardware
scripts. Exit `0` now means the script actually reached `RESULT: PASS`; exit
`1` means at least one check failed.

On a card-less machine a full run looks like:

```text
  [PASS] z-family-names.sh        exit 0
  [SKIP] z-family-smoke.sh        exit 77
            [SKIP] no Z-family card in /proc/asound/cards
  [SKIP] z-family-controls.sh     exit 77
          SKIP: no Z-family card detected (...)
  [SKIP] z-family-config.sh       exit 77
          SKIP: no Z-family card detected (...)
  [SKIP] z-family-probe.sh        exit 77
          SKIP: no Z/Zx/Z SE card in /proc/asound/cards (ZxR ignored)
  ...

Summary: 4 PASS, 0 FAIL, 4 SKIP (8 tests)
RESULT: PASS (SKIP is not a failure)
```

Before 2026-12-06 the no-card path printed `[SKIP]` but exited `0`, so the
runner counted it as `PASS`; that caveat is fixed. The runner itself needed
no change: it already maps exit `77` to `SKIP`.

## `--no-hw`

`--no-hw` prevents the four hardware scripts from being executed at all;
they are counted as `SKIP` with the reason `--no-hw`. Tests 1, 6, 7 and 8
still run, so the audit and the fake-root coverage remain available on a
machine without a card, without root, and without PipeWire.

An explicit `CARD` has no effect in `--no-hw` mode because the card tests
are not run.

## Environment

The runner inherits the caller's environment and each test sees it
unchanged. Relevant variables are documented with the individual tests:

- `z-family-controls.sh`: `Z_FAMILY_TESTS`, `Z_MODEL`, `Z_INPUT_SELECT`,
  `Z_ORDER`, `Z_GOLDEN_DOC` (`02e-z-controls-test.md`).
- `z-family-config.sh`: `Z_MODEL`, `Z_PROFILE_FILE`, `Z_PATH_FILE`,
  `Z_PROFILE_NAME`, `Z_KEEP_PROFILE` (`02f-z-config-test.md`).
- `z-family-probe.sh`: `Z_PROBE_STAGE` (default `S2`), `Z_MODEL`,
  `Z_REQUIRE_OPTIN`, `Z_PROBE_ROOT` (`05n-probe-test.md`,
  `01q-z-probe-fake-root.md`).
- `z-enable-*`: `Z_ENABLE` selects an alternate `z-enable` for the guard
  test.

`Z_PROBE_STAGE` is inherited by the hardware probe. Set it explicitly when
the card is at a known stage, for example:

```sh
Z_PROBE_STAGE=S1 ./tests/z-family-all.sh 0
```

Do not export `Z_PROBE_ROOT` for a real-hardware run: it redirects the probe
checker to a fake `/proc` and `/sys` tree.

## Safety

- No driver source is changed, nothing is compiled, no module is loaded or
  reloaded, and no QEMU/VM is used.
- Tests 1, 6, 7 and 8 are source-only or use `mktemp -d` fake roots.
- Tests 3 and 5 are read-only on the card.
- Test 2 opens the PCM and plays 1 s of silence; test 4 changes and restores
  the PipeWire card profile.
- Tests 2–5 exit `77` (`SKIP`) when no usable card is found; exit `0` always
  means the test ran to completion.
- A ZxR card is skipped by the controls/config/probe checks by design.

`tests/z-family-all.sh` is executable and `bash -n` clean.

## Sources

- `tests/z-family-all.sh` — this runner.
- `tests/z-family-names.sh`, `tests/z-family-smoke.sh`,
  `tests/z-family-controls.sh`, `tests/z-family-config.sh`,
  `tests/z-family-probe.sh`.
- `tests/z-enable-test.sh`, `tests/z-enable-guard.sh`,
  `tests/z-family-probe-test.sh`.
- `docs/dev/reverse/02e-z-controls-test.md`,
  `docs/dev/reverse/02f-z-config-test.md`,
  `docs/dev/reverse/01q-z-probe-fake-root.md`.
