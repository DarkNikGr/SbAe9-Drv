# ZxR v2 — Windows-parity work

Branch `zxr-v2` (based on `zxr-final`). Goal: ZxR behaves like the Windows
driver/control panel for every feature the hardware actually has, with
evidence for each claim.

Windows sources are **not** committed to this repository. They live in
`/home/darknik/work/zxr-v2-win/` with a manifest of hashes. Only findings,
offsets, command sequences and test evidence go here.

## Workflow

1. **Analysis wave** — 10 agents, one mission each (see `TASKS.md`). Each
   writes `findings/NN-<topic>.md` with commands and raw evidence.
2. **Gap matrix** — `findings/08-gap-matrix.md` turns findings into ranked,
   testable gaps against the Linux driver/SBC/AudioMon.
3. **Fix wave** — code changes on `zxr-v2`, one commit per gap, with the
   matching test extended first.
4. **Verify** — `tests/zxr-testsuite.sh`, SBC/AudioMon suites, then hardware
   checks. A gap only closes with a passing test or captured hardware output.
5. Repeat 1–4 until the matrix has no open items.

## Rules

- One writer per file per wave; agents write only their own findings file.
- Every finding needs a path + offset/string/command, not a guess.
- No Windows binary in git; no decompiled code copied into the driver.
  Reimplement behavior from observed register/command effects.
- `main` stays at upstream; everything lands on `zxr-v2`.

## Layout

```
docs/zxr-v2/
  README.md          this file
  TASKS.md           wave board and 10 roles
  findings/          one report per agent
  findings/08-gap-matrix.md    wave-1 ranked gaps (superseded)
  findings/15-final-parity.md  current definitive parity status and
                               definition of done
```
