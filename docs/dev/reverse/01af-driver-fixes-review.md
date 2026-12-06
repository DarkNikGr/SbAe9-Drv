# ZxR review findings 1-9: read-only cross-branch verification

Date: 2026-12-07
Scope: SbAe9-Drv ZxR review fixes, both layouts.
- `sb-refactor`: `cc28a09 3f1cae4 7c4c3e2 86dbdb4 51cb4d9 77886ac 4ba1ec6 9015941 c98564c`,
  merged at `2580b55`; test follow-up `bd4043a` (driver unchanged).
- `zxr-final` / `fix/zk-zxr`: `7411392 33f79d1 e9729f3 4dcf624 f42a7f5 7c9e5a8 e6d7fe1 e21a902 6df0969`.
Method: `git show` of every commit, full-file reads of both implementations, `bash -n` on the
touched test scripts, and an out-of-tree `make` of the reviewed code states (`bd4043a`
drivers, built via `f6a7367`; and `6df0969`) with the running kernel headers. Both builds are clean (no `warning:`/`error:`). No module load, QEMU,
register access or audio was used, so hardware-only claims stay as code-review findings.

## Verdict summary

| # | Finding | sb-refactor | zxr-final | Parity |
|---|---------|-------------|-----------|--------|
| 1/3 | Direct relay re-drive vs `output_valid` | PASS | PASS | Equivalent; one dead argument differs |
| 2 | Master switch mutes Direct | PASS | **BUG** | zxr-final misses two processed paths and breaks one leave-Direct case |
| 4 | Speaker EQ only on Speakers | PASS | PASS | Equivalent |
| 5 | Boot defaults non-fatal / Port D / Full-Range | PASS (ZxR), CONCERN (Z SE PMR1) | PASS | zxr-final has no Z SE path |
| 6 | `reneg_runtime` lifetime | **CONCERN/BUG** | PASS | sb clears too early |
| 7 | Direct Output store outside Direct | PASS | CONCERN | Different error policy |
| 8 | DMA channel bound / `0x18b008` non-fatal | n/a | CONCERN | Path does not exist in sb |
| 9 | Registration order / jack / error chain | PASS | **BUG/CONCERN** | Three fixes missing in zxr-final |

No AE-9/AE-7 regression found. The sb commits only touch `cards/z` and build cleanly; the
zxr-final commits add ZxR-only fields to `creative_ae9.h` but no AE code changes.

## Finding 1/3: previous output validity and relay ordering

**sb-refactor: PASS.** `z_apply_output()` takes `previous_valid`
(`cards/z/z_core.c:437`) and only takes the same-relay shortcut when the old output was
actually valid (`:459-464`). `direct_hp` is kept across the call and updated for a non-Direct
target only after success (`:585-586`, `:615-617`), so leaving Direct in `zxr_setup_headphones()
/zxr_setup_speakers()` compares against the pin the Direct stream really used
(`cards/z/zxr/zxr_seq.c:467`, `:586`). Bring-up forces the relay (`zxr_core.c:724`).

**zxr-final: PASS.** Same logic in `creative_zxr_core.c:1191-1230`, `:1337-1338`,
`:1367-1369`, bring-up at `:2231`; the seq comparison is `creative_zxr_seq.c:1387`, `:1514`.

Parity nit: recovery calls `z_apply_output(chip, previous, previous_valid)` in sb
(`z_core.c:599`) but `zxr_apply_output(chip, previous, false)` in zxr-final
(`creative_zxr_core.c:1351`). This is harmless today: the flag is only consumed in the
`output == DIRECT` branch, and on recovery `chip->z.output == previous == DIRECT`, so the
same-relay test is false either way. It becomes a trap if `chip->z.output` is ever assigned
before recovery.

Shared CONCERN (both branches): a failed `Direct Output` change does not clear
`output_valid`. `zxr_direct_output_put()` mutes both pins, restores `was_hp`, and tries a
recovery, but if that recovery also fails it only logs (`z_core.c:321-334`,
`creative_zxr_core.c:1445-1458`). A later Direct exit then trusts `output_valid` and may skip
the relay. This needs three consecutive verb failures, so it is low risk, not a release blocker.

## Finding 2: Master Playback Switch must mute Direct

**sb-refactor: PASS.** The decision is centralised in `z_direct_mute_sync()`
(`cards/z/zxr/zxr_core.c:236-246`), called from the Master put (`z_core.c:194-203`), Direct
bind (`zxr_core.c:1004`), Direct Output put (`:299-328`) and the mute-aware ACM wrapper
(`:249-254`) used by the 600 ohm paths (`:438-471`). Processed setup never calls it, so
leaving Direct cannot park the new output. The wrapper keeps the Direct pin parked while the
600 ohm relay changes and respects the switch when reopening.

**zxr-final: BUG.** Two processed paths still drive the Direct pin directly and ignore the
Master switch, and one ordering is reversed:

1. **600 ohm gain reopens a muted Direct pin.** `zxr_headphone_gain_put()` is active in
   Direct on the ACM pin and writes `ZXR_HEADPHONE_PIN_ON` directly on the no-op-low path
   (`creative_zxr_core.c:1738`), after a gain change (`:1759`) and after recovery (`:1770`).
   With Master off in Direct, any 600 ohm write unmutes the Direct stream, defeating the
   new switch. When Master is on, the early `zxr_set_volume()` at `:1753` now also reopens
   the pin *before* the relay changes, because `zxr_set_volume()` calls
   `zxr_set_direct_mute()` (`:370`, `:387`).
2. **Leaving Direct to Speakers while muted leaves the front RCA pin off.**
   `zxr_enable_rca_pins()` parks the front pin when
   `zxr_output == ZXR_DIRECT && zxr_muted` (`creative_zxr_seq.c:1448`). During
   `zxr_output_put()` -> `zxr_apply_output()` the output field still says DIRECT
   (assigned only at `creative_zxr_core.c:1367`) and `output_valid` is already false
   (`:1318-1319`). `zxr_setup_speakers()` therefore calls the guarded enable
   (`creative_zxr_seq.c:1524`) and writes FRONT pin 0. After success the output becomes
   SPEAKERS; unmuting Master then calls `zxr_set_direct_mute()`, which returns 0 outside
   Direct (`creative_zxr_core.c:337`), so nothing reopens the front pin. On 5.1 the
   center/rear pins are still opened by `zxr_enable_speaker_pins()` (`:1494-1508`), so the
   result is partial output after unmute until another output/speaker-config change.

The left/right Direct paths themselves are correct: `zxr_select_acm_hp()`/`zxr_select_rca()`
do not unmute, `zxr_enable_acm_hp_pins()` is guarded (`creative_zxr_seq.c:1484-1490`), and
bind re-checks the pin (`creative_zxr_core.c:785-786`). The centralisation in
`zxr_set_volume()` is the root cause of both regressions: it gives every volume/600 ohm
write a Direct-pin side effect and makes the guard depend on the not-yet-updated output.

Minor parity difference: sb parks the Direct pin even when `output_valid` is false
(`z_direct_mute_sync` checks `muted` first), zxr-final returns early (`:337-340`). This is
only an after-failure cleanup difference.

## Finding 4: Speaker EQ gate

**Both PASS.** The DSP request is gated on `speakers` in sb (`cards/z/z_fx.c:934-941`) and
zxr-final (`creative_zxr_outfx.c:620-627`). The headphone transition no longer writes
`0x96/0x1f` in either branch (`cards/z/zxr/zxr_seq.c:462-494` after commit `7c4c3e2`;
`creative_zxr_seq.c:1382-1416`). The only remaining `0x1f` writes are the Speakers block
(`cards/z/zxr/zxr_seq.c:591`, `creative_zxr_seq.c:1519`) and a live speaker-EQ control change.
A headphone-side `Speaker EQ Switch` change stores the value and is replayed on the next
Speakers switch, which matches the documented Windows behaviour.

## Finding 5: non-fatal boot defaults, Port D, Full-Range

**sb-refactor: PASS for ZxR, CONCERN for Z SE.**
- ZxR PMR1 is logged and ignored (`cards/z/zxr/zxr_seq.c:124-134`).
- Port D 10 kOhm load is explicitly off in both flag lists: ZxR
  (`cards/z/zxr/zxr_seq.c:98`) and the shared Z SE minimal bring-up
  (`cards/z/z_bringup.c:97`).
- Polarity failures are warnings (`cards/z/z_fx.c:740-747`), matching the crossover/sub-boost
  policy; the surrounding comment still says "Every other request must succeed"
  (`z_fx.c:709-711`), which is now stale.
- Full-Range Front/Rear default 1/1 (`z_fx.c:579-580`), encoding 0.0 to `0x96/0x1a..0x1c`
  when the LFE layout is active (`:782-786`).
- CONCERN: the shared Z SE path still treats PMR1 as fatal (`cards/z/z_bringup.c:110`,
  `err = err ?: z_pmr1(chip)`), although it uses the same untraced `0x18b030`
  read-modify-write via `cards/z/z/z_route.c:194-219`. If finding 5 covers the whole Z
  family, this is an incomplete fix; if it was scoped to the ZxR sequence it is acceptable.

**zxr-final: PASS.** PMR1 non-fatal (`creative_zxr_seq.c:652-660`), Port D flag
(`:617-621`), polarity soft (`creative_zxr_outfx.c:427-437`), Full-Range 1/1
(`:261-262`). There is no Z SE path on this branch.

## Finding 6: `reneg_runtime` must not hide a refusal

**sb-refactor: CONCERN/BUG.** `z_pcm_hw_params()` clears the marker unconditionally at
entry, before any validation (`cards/z/z_pcm.c:679-682`). A failing/rejected hw_params
(bad period, retained BDL `-EBUSY`, 6-channel Direct `-EINVAL`) therefore consumes the
one-shot Direct-exit refusal, and a later 192 kHz prepare on the processed output is
accepted. That is exactly the "hide a real refusal" case. `hw_free` (`:750-753`) and
successful `prepare` (`:930-932`) are fine.

**zxr-final: PASS.** `zxr_pcm_hw_params()` clears only after the whole setup succeeded
(`creative_zxr_pcm.c:648-650`); hw_free (`:690-691`) and prepare (`:836-838`) match the
intent. This is the better placement and should be copied to sb.

## Finding 7: Direct Output stored outside Direct

**sb-refactor: PASS.** Both a mixer-not-ready write and an out-of-Direct/invalid write store
`direct_hp` and return 0 (`cards/z/zxr/zxr_core.c:289-306`); the getter reads the same field
(`:266-275`); entering Direct re-derives the pin from the previous output
(`z_core.c:585-586`). This keeps an `alsactl` restore silent and still lets the next Direct
entry decide the relay.

**zxr-final: CONCERN.** The store is there (`creative_zxr_core.c:1413-1424`) but the policy
differs: a not-ready mixer still returns the error (`:1415-1416`), and `Direct + !output_valid`
returns `-EBUSY` (`:1426-1428`) instead of storing. The latter is defensible per the commit
message, but the former re-introduces a restore failure in the exact boot state finding 7
was meant to fix. Getter and "enter Direct follows previous output" are consistent with sb.

## Finding 8: winfw DMA bound and `0x18b008`

**sb-refactor: n/a.** The opt-in winfw path is not in the refactored tree (confirmed by
grep for `0x18b008`/`dspxfr_image_chan`).

**zxr-final: CONCERN.** The channel is bounds-checked before `dspxfr_image_chan()`
(`creative_zxr_dsp.c:185-190`), and a failed hold-register update no longer fails unbind
(`creative_zxr_core.c:717-729`). However, the out-of-range return happens before the
`MASTERCONTROL 0x0a` free at `:200-204`, leaking the DMA channel the DSP just allocated.
If an out-of-range answer means the DSP is already confused, skipping the free may be
deliberate, but it should be a comment or a best-effort free rather than a silent leak.
The `0x18b008` change is correct and only affects `zxr_winfw=1`.

## Finding 9: registration order, jack work, error preservation

**sb-refactor: PASS.**
- Direct Output is registered after the pre-existing controls and Headphone Jack, before
  Master (`cards/z/zxr/zxr_core.c:369-389`), and the Mic Monitor error is chained with
  `err = err ?: z_add_speaker_controls(chip)` (`:366`).
- The jack getter returns a cache and schedules a delayed work (`:1100-1126`); the work
  takes the mutex only per verb read (`:1064-1069`), copies `kc`/`card`, unlocks, and only
  then notifies (`:1080-1090`). The work is cancelled before shutdown takes the mutex
  (`:797-801`).

**zxr-final: BUG/CONCERN.**
1. **Error preservation missing.** After the monitor switch and level are added,
   `err = zxr_add_speaker_controls(chip)` (`creative_zxr_core.c:1671`) overwrites an earlier
   add failure. sb fixed exactly this; the zxr-final commit did not.
2. **Notify under `zxr_mutex`.** `zxr_jack_work()` calls `snd_ctl_notify()` at `:636` while
   holding `zxr_mutex` (lock at `:626`, unlock at `:645`). A mixer read holds
   `controls_rwsem` and then takes `zxr_mutex`; notify takes `controls_rwsem` while holding
   `zxr_mutex`, the classic inversion. The debugfs jack path has the same pattern
   (`:1160`). sb explicitly avoids it by copying the control/card and notifying after the
   unlock. Should be fixed.
3. **Debounce still under the mutex.** `zxr_jack_sample_locked()` is called at `:631` with
   `zxr_mutex` held and sleeps 10-12 ms between samples (`:596-606`), so every 250 ms poll
   blocks all mixer operations for ~20 ms. That is the latency the finding wanted removed;
   sb locks per read.
4. **Registration order diverges.** Direct Output is still added immediately after Output
   Select (`:1658-1659`), so the Mic Monitor/speaker numids move. zxr-final documents this
   in `CHANGELOG.md` rather than fixing it; sb's no-move claim is true only for its own
   baseline. Either align with sb or keep the documented divergence explicitly.
5. Polling and notification themselves are present and cancelled correctly
   (`:2124-2130`, `:2276`, `:2379`); the getter no longer debounces.

## Tests and documentation that encode the new behaviour

- sb-refactor `bd4043a` updates the full-range expectation, the Master/Direct contract, the
  Direct Output outside-Direct invariant and the relay wording. These match the code.
- zxr-final leaves `tests/zxr-v8-master.sh:21-23` and `:338-340` saying "Direct bypasses the
  hardware Master volume ... the switch does not stop a Direct stream". With finding 2
  implemented that instruction is wrong and would hide the exact bug in finding 2.
  Must-fix.
- zxr-final leaves stale comments in `tests/zxr-testsuite.sh:451-452` ("Direct Output only
  inside Direct") and `:2580`; the functional assertions at `:2246-2258` were updated.
  `zxr-v4-direct-exit.sh:257` has the same stale wording. Cosmetic, but they contradict the
  new contract.
- zxr-final `docs/ZXR.md:465-469` and `CHANGELOG.md:142-143` still say only a cross-output
  Direct move re-drives the relay, omitting the invalid-previous-output entry that
  `e9729f3` added. Documentation gap.
- The A/B harness `tests/zxr-ab-direct.sh` (commit `67f43ce`, after the reviewed fixes) is a
  useful aid and its expectations for findings 2/3/4 match the sb code, but it does not
  cover the "leave Direct to Speakers while Master is muted" case that exposes the
  zxr-final bug.

## Must-fix list

1. **zxr-final, finding 2:** remove the Direct-pin side effect from `zxr_set_volume()`;
   keep the master/Direct-Output/bind sync points. Make the processed speaker path open the
   front RCA pin regardless of the stale `zxr_output` field (or set the output before the
   setup and keep a separate old-output variable), and route both 600 ohm pin reopens
   through a mute-aware helper. Reproduce with: Direct -> Speakers, Master off, Master on;
   the front RCA must come back, and a 600 ohm toggle in Direct must not unmute a muted
   output.
2. **sb-refactor, finding 6:** clear `reneg_runtime` only after a successful `hw_params`
   (`cards/z/z_pcm.c:679-682`), matching `creative_zxr_pcm.c:648-650`.
3. **zxr-final, finding 9:** chain the speaker-control error (`creative_zxr_core.c:1671`),
   notify the jack after dropping `zxr_mutex` (`:636`, `:1160`), and sample per verb instead
   of across the debounce (`:626-645`).
4. **zxr-final, tests:** replace the stale "Direct bypasses the switch" text in
   `tests/zxr-v8-master.sh`; update the `zxr-testsuite.sh` and `zxr-v4-direct-exit.sh`
   comments.
5. **zxr-final, findings 3/7 docs:** record the invalid-previous-output relay re-drive in
   `docs/ZXR.md`/`CHANGELOG.md`, and decide explicitly whether the Direct Output
   registration order and mixer-not-ready `-EBUSY` are accepted divergences.

## Should-fix / low risk

- zxr-final finding 8: free or explicitly justify the `0x0a` DMA channel on the
  out-of-range answer (`creative_zxr_dsp.c:185-190`).
- sb-refactor finding 5: make the Z SE minimal PMR1 non-fatal if the finding is family-wide
  (`cards/z/z_bringup.c:110`).
- Both: clear `output_valid` when a Direct Output change rolls back and its own recovery
  fails, so a later Direct exit cannot trust a half-programmed relay.
- sb-refactor: refresh the stale "Every other request must succeed" comment
  (`cards/z/z_fx.c:709-711`).
