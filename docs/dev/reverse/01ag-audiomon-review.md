# 01ag — AudioMon ZxR ONE-SIDED hold review

Status: **read-only critical review; no source edited, nothing committed.**
Reviewed `94114ef` ("ZxR: keep every ONE-SIDED hold on 6-channel What U Hear")
in `/home/darknik/work/audiomon`, branch `zxr-final` (parent `921f721`).
The worktree was clean before the review.

Probes used:

- `python3 -m unittest discover -s tests` → **158 tests, OK (74.7 s)**.
- A scratch copy in `/tmp` with `monitor.py` from `94114ef^` (details below).
- Read-only hardware check of the live ZxR (card 3, driver `0.14.0-zxr`,
  revision 22): `amixer -c ZxR controls` and `amixer -c ZxR events` each list
  90 names; all 27 `ZXR_WATCH` names occur in both.

## Verdicts

| # | Fix | Verdict |
|---|-----|---------|
| 24 | 6-channel WUH no longer skips the non-front-pair holds | **PASS** — ordering preserved, fix is complete, tick regression covered |
| 25 | Drop AE-9-only `Voice Morphing Capture Enum` from `ZXR_WATCH` | **CONCERN** — runtime behaviour is right and AE-9-safe, but the rationale/comment is factually wrong and the new test does not test what its name claims |

No runtime **BUG** was found in either change.

## 24 — hold ordering

### Old vs new sequence

`monitor.py:554-580` (`_onesided_held`) called from `tick()` at `:535` and
passed to the detector at `:551-552`. The sequence is:

| Check | Old (`94114ef^`) | New (`94114ef`) |
|-------|------------------|-----------------|
| PipeWire restart | first | first, unchanged |
| `both_why` / `settling onesided` | second | second, unchanged |
| multichannel, no ZxR-6ch exemption | return hold | return hold, unchanged |
| **multichannel, ZxR 6-ch WUH** | **`held = ""` and every later check skipped** | **exemption only; falls through** |
| sink not `running` | not reached on ZxR 6-ch | reached / holds |
| WUH unwired or in `WIRE_GRACE` | not reached | reached / holds |
| SILENT | not reached | reached / holds |
| GATED | not reached | reached / holds |
| Mic Monitor on | not reached | reached / holds |
| otherwise | `""` | `""` |

For every non-exempt case the order is byte-for-byte equivalent to the old
`elif` chain: `pw_held` → settling → multichannel → stopped → unwired →
SILENT → GATED → Mic Monitor. Only the ZxR-6ch path changes, and the commit
message describes that change exactly.

### Detector semantics

`OneSidedDetector.update(now, mon, wuh, judge, held_why="")` still receives
`judge=not held` and the same reason string (`onesided.py:227-235`). The
string is only used for the end line (`:310-313`), so changing which holds
reach it cannot change detection rules. Semantics are preserved.

### Wrongly true / wrongly false?

No path found.

- Newly **true** on ZxR 6-ch: stopped sink, unwired tap, SILENT, GATED and
  Mic Monitor. Each is a genuine "cannot compare the front pair" state, so
  holding is correct.
- Newly **false**: none. Everything before the multichannel check kept its
  precedence, so PipeWire restarts and settling still suppress a verdict.
- `gated.active` is dead code on the ZxR (`gated_faults` is False and
  `gated.update()` is never called), so that new branch is harmless.
- The exemption also bypasses `fixed["monitor"].channels > 2`. That is safe
  here: both fixed taps order ports through `core.CHANNEL_ORDER`
  (`pipewire.py:137-140`), so monitor channels 0/1 remain FL/FR, the same
  pair the 6-channel WUH puts first. The detector only reads `[:, :2]`.
- Minor robustness note, not a bug: the exemption hardcodes `card.key ==
  "zxr"` + `wuh.channels >= 6`. The card model already carries
  `features["whu_channel_map"] == ("FL","FR","FC","LFE","RL","RR")`; deriving
  "first two are FL/FR" from that map would keep the rule honest if another
  z-family card ever gains a 6-channel WUH.

### Do the tests assert behaviour?

Mostly, but with gaps.

- **Confirmed**: the tick test fails on the old code. I copied the tree to
  `/tmp/opencode/audiomon-old`, restored `94114ef^:audiomon/monitor.py`, and
  ran only `test_tick_passes_the_stopped_hold_to_one_sided`: it fails at
  `self.assertFalse(judge)` with `AssertionError: True is not false`. That is
  the regression the commit claims to fix.
- The other seven tests in `OneSidedHoldsOnZxR` call the new private
  `_onesided_held()` directly. Against old code they would error with
  `AttributeError`, not demonstrate the old bug end-to-end. They are useful
  unit tests of the extracted decision, not independent regressions.
- `test_six_channels_are_judged_while_playing` asserts the same outcome the
  old code already produced (old `held` defaulted to `""`); against the old
  module it errors on the missing helper rather than passing, so it is not a
  regression guard for #24.
- Only the *stopped* reason is exercised through `tick()`. SILENT, GATED,
  unwired and Mic Monitor are tested only through the helper, and the
  judged (`held == ""`) tick path is not exercised. Since there is a single
  call site this is low risk, but one table-driven tick test over the reasons
  (plus one `judge=True` case) would close it.
- `test_silent_and_gated_still_hold` sets `gated.active = True` manually.
  GATED cannot occur on a ZxR, so that assertion tests a helper branch that
  production never reaches on this card. Harmless, but the class docstring
  ("as they do on the AE-9") overstates it.

## 25 — `ZXR_WATCH` and Voice Morphing

### AE-9 impact: none

`watch_for()` returns `WATCH` for every non-ZxR card (`driverstate.py:68-70`),
and `WATCH` still contains `Voice Morphing Capture Enum` (`:34`). The new
test asserts that at `tests/test_zxr.py:349`. The per-card split already is
the conditional mechanism, so removing the name from `ZXR_WATCH` cannot
change AE-9 or AE-7 logging. There is no reason to add a second runtime
condition.

### Is the removal sufficient?

Yes for the current driver. Read-only `amixer -c ZxR events` shows all 27
remaining `ZXR_WATCH` names in the initial `add` burst, and none is missing:

```text
watched never in events: []
has "Voice Morphing Capture Enum": False
zxr morphing names: Voice Morphing Capture Switch, Voice Morphing Preset Capture Enum
```

So the premise is right: the watched AE-9 name never arrives, `first_state`
cannot reach `first_expected`, and the `Driver state:` line waits out the
1 s timeout (`monitor.py:684`). Removing it fixes that.

But the commit comment is wrong: **the ZxR does have Voice Morphing.** It
exposes `Voice Morphing Capture Switch` and `Voice Morphing Preset Capture
Enum` (confirmed by the live card and by `cards/z/z_fx.c:479-483`); Voice
Focus is an additional beam-forming control, not a replacement. Since the
AE-9's morphing preset is watched for dropout context, the ZxR's two real
morphing controls are the natural replacement, not a deletion. They were
never watched before this commit (the AE-9 name never matched), so nothing
regresses by leaving them out — but the comment should not claim they do
not exist.

### Test quality

`test_watch_list_fills_the_first_state_without_the_timeout` does not test the
timeout. `FakeControls.poll()` returns every key of `DRIVER_STATE`
(`tests/support.py:62-77`) regardless of the watcher's `watch` set, and that
fixture has 25 AE-9 names while `first_expected` is 27. The fake ZxR window
therefore still waits out the 1 s timeout; the test only asserts list
membership and the tautology `first_expected == len(watch)`. It would not
notice a different nonexistent watch entry, and its name/comment claim more
than it checks. Make the fake watch-aware (yield only the card's controls)
and assert the `Driver state:` line/value fill, or rename the test to say it
checks the list.

## Must-fix

1. **Correct the `ZXR_WATCH` comment (`driverstate.py:58`).** The ZxR has
   Voice Morphing under its own names. Either add `Voice Morphing Capture
   Switch` and `Voice Morphing Preset Capture Enum` (recommended; both are
   present on the live card, and the AE-9 watches its equivalent) with
   `SHORT` entries, or state explicitly that they are deliberately omitted.
2. **Fix or rename the first-state test.** As written it cannot observe the
   timeout it claims to test because `FakeControls` ignores the watch set.
3. **Should-fix, not blocking:** add a tick-level case for one non-stopped
   hold and for the judged path; derive the front-pair exemption from
   `whu_channel_map` if practical.

Bottom line: #24 is a correct and complete fix of the reported hold bug, with
good ordering and a regression test that fails on the old code. #25's runtime
removal is correct and AE-9-safe, but its comment and its new test need the
corrections above before the commit's rationale can be trusted.
