# 05n — Z-family probe test note

Status: test script added, 2026-12-06. No driver source changed, no QEMU.

File: `tests/z-family-probe.sh` (mode 755).

## Run

```sh
# auto-detect the first Z/Zx/Z SE card; ZxR is ignored
tests/z-family-probe.sh

# a specific ALSA id or number
tests/z-family-probe.sh ZSE
tests/z-family-probe.sh 2

# stage S3/S4 adds the PCM 2/3/4 checks
Z_PROBE_STAGE=S3 tests/z-family-probe.sh ZSE

# diagnostic mode: do not fail a bound card with missing opt-in evidence
Z_REQUIRE_OPTIN=0 tests/z-family-probe.sh ZSE
```

Exit status: `0` PASS, `1` FAIL, `77` SKIP (no Z/Zx/Z SE card, card on
the in-tree driver, or module not loaded).

## What it checks

- Module loaded and card bound to `snd-hda-codec-creative`.
- `driver_override` and `z_family` opt-in state.
- Dmesg: first-probe/opt-in line, `Z: codec-type Zx, 37 dwords`, Z SE
  codec `11020028` confirmation, DSP ready, card registration, and no
  WARN/BUG/bring-up failure.
- `/proc/asound`: PCM 0 playback+capture; PCM 1/6 absent; PCM 2/3/4
  required at stage S3/S4, skipped at S1/S2; PCM 5 optional.
- `amixer`: required `Master Playback Volume`, `Master Playback Switch`,
  `Card Model = Sound Blaster Z SE`; forbidden AE and ZxR control names;
  no InFX/FX/Speaker/Optical/Output Select at S1/S2.
- Prints one `[PASS]`/`[FAIL]`/`[SKIP]` per check and a final
  `Checks: N PASS, N FAIL, N SKIP` / `RESULT:` line.

The script is read-only: no mixer writes, no audio playback, no module
reload, no udev/config changes.

## z-enable guard

`tests/z-enable-guard.sh` is the fake-root test for the opt-in helper. It
checks that `z-enable` refuses until `z_probe_ready` has the selected card's
bit set (05q). Current result: 9 PASS / 0 FAIL. It never loads modules,
touches `/etc`, runs udev or accesses hardware.

## Current result

On this host, no Z/Zx/Z SE card is present, so:

```text
Z-family first-probe checker
  [SKIP] no Z/Zx/Z SE card in /proc/asound/cards (ZxR ignored)

Checks: 0 PASS, 0 FAIL, 1 SKIP
RESULT: SKIP
```

`bash -n tests/z-family-probe.sh` passes. The script skips a ZxR and a
card owned by the in-tree `snd_hda_intel`/`ca0132`, so it is safe to run
before the Z SE probe exists.

## Stage mapping

| Stage | Use |
| --- | --- |
| S1 | opt-in override, first card, PCM 0/Master |
| S2 | S1 plus reload/suspend checks run manually; default |
| S3 | PCM 2/3/4 required, optical optional |
| S4 | S3 plus the `creative-z.conf`/89-rule activation; the profile check is `tests/z-family-config.sh` |

The full S0–S4 ladder, expected results and rollback are in
`05m-zse-matrix.md`. `04g-*.md` is still absent; the matrix uses 04c/04d/
04e/04f.
