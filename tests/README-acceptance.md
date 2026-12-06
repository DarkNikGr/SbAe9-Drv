# ZxR acceptance runner

`tests/zxr-acceptance.sh` is the single entry point for the wave-2/3/4
acceptance scripts. It runs the existing tests in a fixed order, records
`PASS` / `FAIL` / `SKIP` for every step, and prints one summary at the end.
A hardware check that skips (PCM busy, no headphones, no debugfs, no DBpro,
no card) is **not** a failure; only a real `[FAIL]` or a cleanup problem
returns exit status 1. The underlying test design is in
`docs/zxr-v2/findings/09-test-plan.md`.

## Commands

Run these from the repository root.

```bash
# Safe: syntax checks, offline AC-3/DTS encode, read-only control checks,
# and the main suite in --dry-run mode.  No PCM writes, no audio, no mixer
# writes; safe while a desktop session is using the card.
./tests/zxr-acceptance.sh --read-only

# Full hardware acceptance.  Stops PipeWire/WirePlumber for the run,
# restores them at exit, and keeps all step logs.
./tests/zxr-acceptance.sh --with-hardware --release-pipewire --keep

# Full sequence without stopping the desktop audio stack.  PCM steps
# self-SKIP when PipeWire holds a PCM.
./tests/zxr-acceptance.sh

# Just the help and the supported modes.
./tests/zxr-acceptance.sh --help
```

`--with-hardware` runs the same sequence as the default mode and exports
`ZXR_LOOPBACK=all` for scripts that use a declared hardware rig. It does
**not** imply `--release-pipewire`; stop the desktop audio stack explicitly
when you want the PCM tests to run rather than skip.

## What runs, in order

| # | Step | Script | Read-only mode |
|---:|---|---|---|
| 1 | Syntax checks | `bash -n` on every `tests/*.sh`, `ast.parse` on every `tests/*.py` | runs |
| 2 | DDL offline encode | `zxr-ddl-encode.py` (FFmpeg, no card) | runs |
| 3 | Codec defaults | `zxr-v2-codec.sh` (amixer/debugfs reads) | runs |
| 4 | WUH 6-channel | `zxr-v3-wuh.sh` | SKIP |
| 5 | Latency / periods | `zxr-v3-latency.sh` | SKIP |
| 6 | Jack presence | `zxr-v4-jack.sh` (read-only) | runs |
| 7 | Panel controls | `zxr-v4-controls.sh` (mixer writes, restored) | SKIP |
| 8 | Direct exit | `zxr-v4-direct-exit.sh` (`--read-only` in safe mode) | runs |
| 9 | Main suite | `zxr-testsuite.sh` (`--dry-run` in safe mode) | runs |

The runner does not pass `--with-reload` or `--strict-parity`; those remain
explicit main-suite options. If the `ZxR` card is absent, steps 3-8 are
recorded as SKIP so the offline checks can still run in CI.

## Safety and cleanup

- With `--release-pipewire`, the runner stops the same user units as
  `zxr-testsuite.sh` (`pulseaudio`, `pipewire-pulse`, `wireplumber`,
  `pipewire` sockets/services), restores exactly those units on exit
  (including `INT`/`TERM`), and verifies they are active again.
- Without `--release-pipewire`, the runner never stops the audio stack.
- The runner never reloads the module. It checks that
  `/usr/lib/udev/rules.d/90-alsa-restore.rules` (and the `/lib` copy) are
  still present and that no `.zxr-testsuite.saved` backup was left behind.
  If an earlier interrupted run left the rule moved aside, it tries to
  restore it with `sudo -n mv` and reports a failure if it cannot.
- `--read-only` rejects `--release-pipewire` and `--with-hardware` (they
  contradict the no-audio/no-writes contract).
- Per-step logs live in `/tmp/zxr-acceptance.*`. `--keep` retains them; a
  failed run also retains them for diagnosis. `--keep` is passed to the
  offline encoder and the main suite, which retain their generated WAVs.

## Reading the result

The final table has one row per step plus `post-run safety`. The summary
counts both steps and individual checks:

```text
Steps:  7 PASS, 0 FAIL, 3 SKIP  (10 steps)
Checks: 74 PASS, 0 FAIL, 5 SKIP
RESULT: PASS (SKIP is not a failure)
```

Exit status is 0 when every step passed or skipped, 1 on any `FAIL`.
A skipped hardware step is deliberately not propagated as a failure.
