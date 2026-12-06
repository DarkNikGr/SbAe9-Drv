# 14 — ZxR Mic EQ (wave 6, agent Q)

Role: implement the 8-band microphone equalizer that wave 5 recovered from
the Windows DSP command map. Branch `v6-miceq`, tree
`/home/darknik/work/zxr-v6-miceq`. Hardware was not written, no module was
reloaded and no audio was played; the module was built locally only.

## 1. Commands used

From `13-dsp-command-map.md` §3.1. All values are SCP SETs to module
`0x95`, sent through the existing `zxr_effect_scp()` helper (the same
`dspio_scp()` framing the Windows payloads use).

| Control | Command | Payload |
| --- | --- | --- |
| `Mic EQ Capture Switch` | `0x95/0x13` | float `0.0` off / `1.0` on |
| `Mic EQ Band 0..7 Capture Volume` | `0x95/0x14..0x1b` | float dB (`fx_f32(tenths, 10)`) |

The eight gains are the feature parameters 1,4,7,10,13,16,19,22 of
`EfxVIP_MicEQ` (`0x20000040`): enable, then three parameters per band
(level, centre, width). The level group is contiguous at
`0x95/0x14..0x1b` and is marked `[E]` (static table + feature definition +
the AE-9 `CV_MICEQ_REQ` path).

Ordering: on enable, all eight gains are written first and `0x95/0x13 =
1.0` last, so the first processed frame does not use stale gains. A change
to one band while enabled writes just that band. Disabling writes only
`0x95/0x13 = 0.0`.

## 2. Controls, ranges and defaults

| Control | Type | Range | Default |
| --- | --- | --- | --- |
| `Mic EQ Capture Switch` | BOOLEAN | off/on | off |
| `Mic EQ Band 0 Capture Volume` … `Mic EQ Band 7 Capture Volume` | INTEGER | -120..120 (tenths of a dB, 0.1 dB step) | 0 (flat) |

The integer values are signed tenths of a dB, `-12.0..+12.0 dB`, with a
`DECLARE_TLV_DB_SCALE(..., -1200, 10, 0)` decoder so `amixer`/alsamixer
show dB. This mirrors the proven playback `EQ … Volume` controls.

Why ±12 dB: the map proves the payload is a float in dB with 0.1 dB panel
resolution but does not contain the slider limits (they come from the
driver's runtime `GetParamInfo`). The only recovered numeric range is the
Windows preset table, which spans -5..+12 dB. ±12 dB covers every captured
value and uses the existing ZxR dB convention; it is documented here as a
driver range, not as a captured Windows limit. Whole-dB values would lose
the recovered 0.1 dB resolution.

The test build/load path keeps the controls registered with the rest of the
InFX group; every `put` first calls `zxr_mixer_ready()` and returns
`-EBUSY` while the codec is suspended or the DSP is not up, and `-ENODEV`
when the card is dead/unloading. So the controls are usable only while the
card is ready, exactly like the other InFX controls.

## 3. Application and restore

Mic EQ is part of the VIP voice processor, so it follows the existing InFX
rules:

* It is applied only with `Enable InFX Capture Switch` on; the state is
  forced to off in the applied copy when the master is off, which writes
  `0x95/0x13 = 0.0` as part of the master-off path.
* With capture idle the new values are stored in
  `zxr_infx_requested` and applied by `zxr_apply_infx()` at the next
  capture prepare (`creative_zxr_seq.c`), the same as NR/SVM/Voice Focus.
* With a prepared capture the change is applied immediately through
  `zxr_apply_infx()`; a failed write restores the previous InFX state.
* Suspend/resume and output changes rebuild the mic route and re-apply the
  requested values, so the switch and gains survive a resume.
* Direct Stereo is unrelated to the capture path; Mic EQ remains a capture
  setting.

No new transport or register access was added.

## 4. Centre frequency and width

The map lists `0x95/0x1c..0x23` (centre frequency, Hz) and
`0x95/0x24..0x2b` (width, octaves/Q not decoded), but both are marked
`[D]` (deduced) and no range or default array was recovered. The AE-9 code
only records that Windows writes the centre group at boot with values from
62 Hz to 6 kHz. Therefore this wave:

* does **not** expose centre or width controls;
* does **not** write those requests, leaving the firmware/Windows boot
  defaults in place;
* documents the test that would unlock them: capture the Windows panel
  moving each centre/width slider and record the payload units.

The preamp and preset parameters (25–29) still have no command in the
table and stay host-side/absent, as wave 5 recommended.

## 5. Files changed

* `creative_ae9.h` — `ZXR_INFX_MICEQ*` controls; `zxr_infx_state` values are
  now `s16` because the gains are signed.
* `creative_zxr_infx.c` — Mic EQ apply path, ranges, dB TLV, and the nine
  new mixer controls.
* `tests/zxr-v6-miceq.sh` — new mixer contract and save/restore test.
* `tests/zxr-v4-controls.sh` — the old "Mic EQ absent" assertion now checks
  only the still-missing frequency/width controls.
* `tests/zxr-acceptance.sh` — runs the v6 test as its own step.
* `docs/ZXR.md`, `CHANGELOG.md`, this file — user-facing notes.

## 6. Test

`tests/zxr-v6-miceq.sh` checks the control types, ranges (`-120..120`,
step 1) and dB TLV, the fresh off/flat defaults, switch and per-band
round-trips, out-of-range rejection, the absence of the frequency/width and
preset/preamp controls, and restores every saved value on exit. It turns
`Enable InFX` off during the value cycles so a live microphone is not
equalized, then restores it.

Run after a fresh bind:

```sh
ZXR_EXPECT_FRESH_DEFAULTS=1 tests/zxr-v6-miceq.sh
```

## 7. Hardware listening test that remains

1. Enable InFX and Mic EQ with a microphone connected; confirm the DSP
   accepts `0x95/0x13` and `0x95/0x14..0x1b` (the map is `[E]` but this
   board was not traced for Mic EQ).
2. Move one band at a time to +12 dB and -12 dB and confirm the audible
   band matches the expected 62 Hz…6 kHz order.
3. Compare against a Windows Mic EQ preset (for example DM-1) programmed
   by hand; confirm the curve sounds the same and that Off is flat.
4. Confirm whether the Windows panel starts with Mic EQ off or Flat and
   whether it writes `0x95/0x13` at boot (open question in the map).
5. If a Windows trace of `0x95/0x1c..0x2b` is captured, add the
   centre/width controls with the observed units and limits.
