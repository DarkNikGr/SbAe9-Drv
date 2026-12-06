# 01ae — SBC encoder/DDL fix review (zxr-final branch)

Status: **read-only critical review; no source edited, nothing committed or
pushed.** Reviewed `a7ab72f`, `af55b57`, `7073e66`, `e9de54e`, `87de558`,
`5e66416` in `/home/darknik/work/sbc` (branch `zxr-final`). The full suite
passes: `python3 -m unittest discover -s tests -q` → **625 tests, OK**. The
bugs below are outside what the suite exercises.

Two throwaway probes (not added to the tree) drove the real page/ctl paths
against `tests/support.py` fakes; their results are quoted inline.

## Verdicts

| # | Fix | Verdict |
|---|-----|---------|
| 18 | ZxR-only 5.1 auto-switch, restore on stop | **BUG** — restore is bypassed on several stop paths, races, and can be silently dropped |
| 19 | Refuse switch in Direct Stereo | **PASS** |
| 20 | Mic/bass/crossover only on ZxR profiles | **PASS** (minor detection caveat) |
| 21 | Phantom label row | **PASS** (one empty row left behind) |
| 22 | ctl toggle uses shown_output / last_output | **PASS** |
| 23 | DDL via QProcess, timeouts, PATH-only | **CONCERN** — timeout is reported as "available", stale status can overwrite an action, QProcess paths untested |

## 18 — encoder profile switch/restore: BUG

What is right: `missing()` is checked before any write (`pages.py:4192-4199`);
the switch is ZxR-only (`pages.py:4206`, `ctl.py:387`); ctl pauses before the
rebuild (`ctl.py:393`); the page goes through `set_stream_layout`
(`pages.py:4212`); `profile_to_restore` refuses to restore when the card is no
longer on the chosen profile (`encoder.py:224-233`).

### 18a (must-fix) — stop via Playback > Digital never restores

The restore lives only in `EncoderPage._restore_encoder_profile`
(`pages.py:4221-4228`) and in the ctl `encoder off` branch (`ctl.py:396-401`).
Playback > Digital calls `encoder.set_optical()` (`pages.py:1603-1609`), which
calls `set_mode("off")` directly (`encoder.py:264-277`). That path stops the
service, leaves the card on 5.1 and leaves `encoder_profile` saved forever.
The same is true of `ctl optical own|mirror` (`ctl.py:379-380`). Probe:

```
after set_optical("own"): active=False
profile=output:analog-surround-51+input:analog-stereo
pair=['output:analog-stereo+input:analog-stereo',
      'output:analog-surround-51+input:analog-stereo']
```

Because `EncoderPage._pick("off")` returns early when the stored mode is no
longer an encoder (`pages.py:4187-4188`), the Encoder page cannot clean this
up afterwards either.

### 18b (must-fix) — start/stop race with the applier leaves 5.1 behind

`remember_profile()` is written *before* the asynchronous `set_stream_layout`
(`pages.py:4207-4212`), and `encoder.set_mode()` runs immediately after
(`pages.py:4215`). If the applier is busy, the switch is queued; the encoder
starts on the old profile (2.0), and a stop before the queue drains calls
`profile_to_restore()` against the still-stereo card, gets `None`,
`forget_profile()` discards the pair, and then the queued change still runs.
Probe (applier held busy with a dummy change):

```
busy start: profile=...analog-stereo+input:analog-stereo active=True
busy stop:  profile=...analog-stereo+input:analog-stereo pair=None
after settle: profile=...analog-surround-51+input:analog-stereo active=False pair=None
```

Same shape if the user picks AC-3 and No Encoder quickly without an applier
change queued: restore is submitted through the applier and can run *after* a
new encoder start, dropping the already-running encoder back to stereo.
Suggestion: make the switch carry (and return) its target; remember only when
the switch actually ran; do not `forget_profile()` until the restore has
settled; or serialize start/stop through one state machine rather than two
tickets.

### 18c (must-fix) — remembered target ≠ profile actually switched to

The page remembers `encoder.surround_profile()`'s target, always
`SURROUND_DUPLEX` (`encoder.py:212`), but switches with
`set_stream_layout()` → `pipewire.layout_profile()` (`window.py:295-317`,
`pipewire.py:307-321`), which drops the input when the current profile has no
`input:analog-stereo`. `test_profile_sync.py:22-24` already asserts that
`layout_profile(..., True)` can return `output:analog-surround-51`. Probe:

```
remembered after= output:analog-surround-51+input:analog-stereo
layout switches to= output:analog-surround-51
restore candidate: None
```

So `profile_to_restore` can never match, the pair is forgotten on stop, and
the card stays on 5.1. ctl does not have this bug because it remembers and
switches the same name (`ctl.py:390-394`). Use `set_card_profile(target)` for
the page too, or switch to `encoder.surround_profile()`'s name.

### 18d (concern) — persisted pair is never reconciled at startup

`encoder_profile` is persisted (`config.py:75,94`) but nothing validates it
when the app starts. After an app crash/kill while the encoder ran, a later
manual stop via the Encoder page can restore a profile chosen days ago
(`encoder.py:224-233`), even if the user has since deliberately moved the card.
A manual change *away* from the switched profile drops the pair; a later
manual change *back* re-arms it. Add a startup check (card id, profile still
present, timestamp/age) or restore at startup when the encoder is no longer
running.

### 18e (concern) — AE-9 behavior regression

The ZxR-only scope is what finding 18 asked for, but it is a real AE-9
change: with the card on a stereo profile, choosing AC-3/DTS now starts the
encoder on 2.0 instead of switching to the 5.1 duplex profile first (previous
`ensure_surround_source()` behavior). The page offers the manual "Switch the
card to 5.1" button, but its explanation at `pages.py:4124-4126` says "the
ZxR's What U Hear is 6-channel there" even on an AE-9 (`encoder_51` is true
there). `encoder.ensure_surround_source()` (`encoder.py:139-160`) is now dead
code that still auto-switches both cards; remove it so it cannot be reused by
mistake.

## 19 — Direct Stereo: PASS

`surround_profile(..., direct=True)` returns `None` first (`encoder.py:205`);
the page passes `direct=C.direct_on(self.card)` (`pages.py:4207`) and the ctl
guard checks `not C.direct_on(card)` (`ctl.py:388`); the status explains 2.0
(`pages.py:4290-4292`) and hides the switch row (`pages.py:4305`). Tests cover
both page and ctl (`tests/test_zxr.py:736-753`) and assert the behaviours
(no profile change, encoder active, 2.0, button hidden), not internals.

Minor: `PlaybackPage`'s 5.1 Stream control and `_to_surround()` still have no
Direct guard of their own; they rely on `surround_profile`/`layout_profile`
callers. Not a regression from this batch, but the invariant is not enforced
in `Context.set_stream_layout`.

## 20 — mic/bass/crossover ZxR-only: PASS

`snapshot()` gates mic, speaker and X-Bass on `is_zxr()`
(`card.py:811-869`) and `apply()` gates the writes the same way
(`card.py:889-931`). `profiles.matches()` skips keys the snapshot does not
carry (`profiles.py:286-299`), so existing AE-9 profiles with old `mic` /
`speaker` keys do not suddenly read as modified. Tests are behavioural
(`tests/test_voice_clarity.py:74-110`).

Caveat: the gate is the global `model()` (`card.py:1245-1247`), not the card
object. If detection falls back to "ae9" (no board found) while a ZxR is
managed, a ZxR profile silently saves without its mic/bass state and applies
without restoring it. Consider passing the card/model or treating unknown
detection as "leave alone" rather than "AE-9".

## 21 — Phantom label: PASS

`pages.py:3373` moves the label to the button's grid row 9, and the new
geometry test (`tests/test_head_unit.py:225-230`) compares the two centres
behaviourally rather than the row constant. Row 8 is now unused; harmless, but
the grid numbering would read better as 8.

## 22 — ctl output toggle: PASS

`main()` loads the remembered output before opening the card
(`ctl.py:361`), `toggled_arg()` asks `shown_output()` (`ctl.py:311-323`, which
reads the ZxR's live Direct Output, `card.py:1032-1038`), and `status` uses the
same function (`ctl.py:169`). Tests cover the AE-9 remembered-output case
(`tests/test_ctl.py:119-128`) and the live ZxR pin (`tests/test_zxr.py:601-607`),
both asserting the resulting control value.

One residual: on the AE-9, `change()` only writes `settings["last_output"]`
inside the `single_output()`+Direct branch (`ctl.py:229-242`); a non-Direct
`output speakers|headphones` leaves the remembered value stale until Direct
is entered via the app/ctl, which then saves the current state. That is the
existing design (remember at Direct entry), so not a regression.

## 23 — DDL bridge: CONCERN

Correct: status and actions run in QProcess off the GUI thread
(`ddl.py:89-134`, `pages.py:4092-4095`), each has a hard timeout
(`ddl.py:18-21,110`), the page never calls the blocking API, and the
hard-coded development path is gone (`ddl.py:28-30`; `test_zxr_v4_controls.py:392`
now asserts `None` without PATH). Nothing in `install.sh` installs the script,
but a packaged install places commands in a PATH directory, so PATH-only is
the right policy; the page says how to fix a missing bridge
(`pages.py:4166-4167`).

Concerns:

1. **Timeout is reported as "available / stopped".** `_status_result(-1, ...)`
   falls through to `True, False, ...` (`ddl.py:45-56`), so a hung `--status`
   re-enables the switch and labels the bridge "Stopped"/"Status unavailable"
   (`pages.py:4157-4171`). A running bridge can then be started again. Return
   unavailable (or an explicit timeout state) for `code == -1`.
2. **No `QProcess.errorOccurred` handling** (`ddl.py:104-112`). If the script
   exists but cannot exec, `finished` is never emitted; the UI sits on
   "Starting…" for 20 s (4 s for status) until the timer fires. Reasonable
   fallback, but the failure is mislabelled.
3. **Stale status can overwrite an in-flight action.** A status process
   started before the user toggles runs concurrently with the action; its
   `done` handler unconditionally sets the switch state and label
   (`pages.py:4157-4162`) while `Action` is busy. Only `setEnabled` respects
   `action.busy`. A generation counter or ignoring status while the action is
   busy is needed.
4. **Destroyed page / killed child.** `Status`/`Action` are children of the
   page (`pages.py:4092-4095`); a running QProcess is destroyed with them and
   Qt kills the child, so a bridge `--start` can be cut mid-way at app exit.
   Low impact (the bridge is designed for manual start/stop), but worth a
   closeEvent that waits/cancels.
5. **Dead blocking API remains**: `ddl.status()/start()/stop()`
   (`ddl.py:58-86`) are no longer called by the app, yet `DdlModuleTest`
   (`tests/test_zxr_v4_controls.py:349-389`) still tests them. Either delete
   them or mark them test-only; otherwise a future caller can reintroduce the
   20 s GUI stall.

## Test-quality notes (the suite hides 18b/18c and 23's process layer)

- `DdlBridgeTest` replaces `ddl.Status` and `ddl.Action` with synchronous
  fakes whose `done.emit()` fires inside `request()`/`start_bridge()`
  (`tests/test_zxr_v4_controls.py:245-278`). The real QProcess, timeout,
  `errorOccurred`, reentrancy and stale-signal ordering are never exercised.
  `test_status_is_asked_in_the_background` (`:287`) only proves the blocking
  functions are not called; it does not prove the event loop stays free.
  Add a tiny executable stub script (fast, slow, non-exec) and drive the real
  `Status`/`Action` with the event loop.
- The ZxR auto-switch fixture always starts on `STEREO` =
  `...analog-stereo+input:analog-stereo` (`tests/support.py:47-48`), where
  `layout_profile` and `surround_profile` agree. That masks 18c; add a case
  starting from `output:analog-stereo` (already supported by
  `test_profile_sync.py`).
- `test_zxr_switches_to_51_and_restores_on_stop` also asserts the persisted
  pair (`tests/test_zxr.py:711`). Fine as a supplement, but it would not fail
  if the restore path were dead; assert the resulting card profile after each
  stop path (Encoder page, Digital page, ctl `encoder off`, ctl `optical own`).
- No test covers stop-via-Playback > Digital or a queued-switch start/stop,
  the two ways 18 actually leaves the card on 5.1.

## Must-fix list

1. Centralize the restore in `set_mode("off")`/`set_optical()` (or a shared
   helper) so every stop restores, including Playback > Digital and
   `ctl optical own|mirror`; clear the pair only after a successful restore.
2. Fix the queued-switch race: remember the target only when the switch runs,
   don't forget before the restore settles, and don't start the encoder ahead
   of a queued switch.
3. Switch to the same profile name that `remember_profile()` stores
   (`set_card_profile(target)`), or have `set_stream_layout()` return its
   target; otherwise restore silently never happens on output-only profiles.
4. Reconcile the persisted `encoder_profile` at startup (card id, profile
   present, age) so a crash cannot restore a stale profile later.
5. DDL: treat `code == -1` as unavailable, handle `errorOccurred`, and ignore
   status results that predate an action.
6. Tests: real-QProcess stub tests for status/start/stop; an output-only
   profile fixture; stop-path coverage for each entry point above.
