# ZxR acceptance runner

`tests/zxr-acceptance.sh` is the single entry point for the wave-2 through
wave-6 acceptance scripts. It runs the existing tests in a fixed order,
records `PASS` / `FAIL` / `SKIP` for every step, and prints one summary at
the end. A hardware check that skips (PCM busy, no headphones, no debugfs,
no DBpro, no card) is **not** a failure; only a real `[FAIL]` or a cleanup
problem returns exit status 1. The underlying test design is in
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

# Print the step plan and whether the optional wave-6 scripts exist.
# This does not create logs or access the card.
./tests/zxr-acceptance.sh --list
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
| 10 | Mic EQ (v6, optional) | `zxr-v6-miceq.sh` | SKIP |
| 11 | Polarity / centre (v6, optional) | `zxr-v6-pol.sh` | SKIP |
| opt | SBC/AudioMon suites | `python3 -m unittest discover -s tests` in `ZXR_SBC_DIR` / `ZXR_AUDIOMON_DIR` | runs if configured |

The runner does not pass `--with-reload` or `--strict-parity`; those remain
explicit main-suite options. If the `ZxR` card is absent, steps 3-8 are
recorded as SKIP so the offline checks can still run in CI.

Steps 10 and 11 are appended after the main suite so the original nine
steps and `post-run safety` keep their positions. They are owned by the
`v6-miceq` and `v6-pol` agents. Until those branches merge, each row is a
SKIP with the exact missing file and merge hint; a missing script is never
a failure. In `--read-only` mode both rows are SKIP because the control
tests write mixer values (and restore them) in the normal modes. The
default and `--with-hardware` modes run them whenever the card is present.
`--list` shows whether each optional script is currently available.

Wave-6 merge order (the runner can land last without breaking the tree):

1. `v6-miceq` — adds `tests/zxr-v6-miceq.sh`;
2. `v6-pol` — adds `tests/zxr-v6-pol.sh`;
3. `v6-tests` — this runner update.

`v6-fwabi` (F) is read-only firmware-routing analysis and can merge at any
point; it has no acceptance step here. The SBC and AudioMon projects
(SBC wave-6 UI is `U`) are separate repositories and remain opt-in.

## Optional SBC/AudioMon suites

The SBC and AudioMon unit suites live in their own checkouts and take about
two minutes together, so the driver runner does not enable them by default.
Name one or both directories to append one extra `SBC/AudioMon suites` step:

```bash
ZXR_SBC_DIR=/path/to/sbc ZXR_AUDIOMON_DIR=/path/to/audiomon \
  ./tests/zxr-acceptance.sh --with-hardware
```

The step runs `python3 -m unittest discover -s tests` in each named
checkout, prints the tail of the unittest output, and maps the result to
one `[PASS]` or `[FAIL]` marker per suite. If neither variable is set, no
extra step is added and the existing step count is unchanged.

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
  contradict the no-audio/no-writes contract). It also SKIPs the two
  wave-6 control steps, because their scripts write mixer values.
- Per-step logs live in `/tmp/zxr-acceptance.*`. `--keep` retains them; a
  failed run also retains them for diagnosis. `--keep` is passed to the
  offline encoder and the main suite, which retain their generated WAVs.

## Reading the result

The final table has one row per step plus `post-run safety`. The summary
counts both steps and individual checks:

```text
Steps:  7 PASS, 0 FAIL, 5 SKIP  (12 steps)
Checks: 74 PASS, 0 FAIL, 5 SKIP
RESULT: PASS (SKIP is not a failure)
```

That sample is a `--read-only` run before the wave-6 branches merge: the
two extra SKIP steps are `Mic EQ (v6)` and `polarity/centre (v6)`. The
existing nine steps, `post-run safety` and the 74/0/5 check totals are
unchanged; the optional scripts add rows only when they are present.

Exit status is 0 when every step passed or skipped, 1 on any `FAIL`.
A skipped hardware step is deliberately not propagated as a failure.
