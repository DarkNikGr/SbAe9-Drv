# 12 — Wave 4 Windows-panel controls (agent C)

Role: add the Windows control-panel controls the ZxR driver still lacked, only
with evidence. Branch `v4-controls`, tree `/home/darknik/work/zxr-v4-controls`.
Hardware was not written, no module was reloaded and no audio was played; the
module was built locally only.

Evidence sources (not committed):

| Source | Use |
| --- | --- |
| `findings/05-usermode.md` §2, §4.2, §4.5, §6.1, §7 | panel feature list, BAML strings, DSP request map |
| `findings/02-inf-registry.md` §3.5, §3.7 | `DriverSettings`, mic defaults, endpoint properties |
| `findings/03-kernel-pe.md` §5.5, §6.5 | PMR1 `0x18b030` bit decode |
| `findings/08-gap-matrix.md` §4/§5 | ranked gap IDs |
| 2014 CD `Sound Blaster Z-Series Control Panel` BAML blob | `Mic Monitoring Volume` / `sldrMicMonitoring`, `Subwoofer Gain`, `Fine-tuned for` |
| 2014 `CtHdaC64.DLL` `SoundCorePresets` (offset `0x3670`) | EQ/VoiceFX/MicEQ/MicReverb presets — **no SpeakerEQ block** |
| 2014 `CtHdaC64.DLL` `SoundCoreFeatDefSettings` (offset `0xDFC0`) | endpoint volume/mute defaults only — no speaker-type curves |
| `creative_ae9_fx.c` `K_SUBGAIN` (`0x96/0x1e`) | the same parameter on the AE-9 |
| `creative_ae9_seq.c` `AE9_MID_SPK_EQ 0x8f`, tail `0x96/0x1f = 0` | speaker EQ bypass semantics on Windows boot |

## 1. Controls added

All three keep the existing mixer numbers; they are registered after the
existing controls (see `creative_zxr_core.c` `zxr_add_playback_controls()`).

### 1.1 `Mic Monitor Playback Volume` (0..100, default 100)

* Existing `Mic Monitor Playback Switch` is unchanged and still gates the
  path (`creative_zxr_core.c` `zxr_monitor_control`).
* DSP request: the two proven loopback words `0x37/0x08` and `0x37/0x10`
  (`05-usermode.md` §6.1; `creative_zxr_seq.c` `zxr_monitor_write()`).
  `0` is full mix, `1.0` is off. The ALSA level maps linearly:
  `value = (100 - level) / 100`, so **100 sends the old 0 exactly** and 0
  sends the same 1.0 as the switch off. `fx_f32()` builds the IEEE-754 word.
* Why a driver-side scale: the Windows slider is **not** a DSP parameter.
  `sldrMicMonitoring` / `"Mic Monitoring Volume"` is wired to the Windows
  endpoint monitor control
  (`CSCTSetMasterVolumeForTheOutputVolumeOfAudioInputEndpoint`, from the
  `SBZ.exe` IL). Only the two endpoint values of the DSP word are proven, so
  intermediate values are documented as a linear driver scale, not as a
  Windows-captured request.
* Default: 100. There is no static Windows monitor-slider default in the
  extracted data (it is runtime endpoint state); 100 preserves the current
  and proven full-mix behaviour. The switch stays off by default.
* Applied only while the switch is on. A level write with the switch off is
  stored without touching the DSP. A failed DSP write restores the previous
  level and re-syncs the switch (which can turn it off and notify).

### 1.2 `Bass Redirect Sub Boost Switch` (off/on, default off)

* Windows: Bass Management **`Subwoofer Gain`** checkbox
  (`SBZ.resources.dll` `Subwoofer Gain` @ 412825, BAML
  `ckboxSpkSwfBoost`), driver `eParamBassManagement_SubwooferBoost`
  (`05-usermode.md` §4.2/§5.1).
* DSP: `0x96/0x1e = 0` (off) / `1.0` (on), exactly the AE-9's `K_SUBGAIN`
  (`creative_ae9_fx.c:1471-1480`). Sent from `zxr_speaker_tuning()` inside
  the already-muted speaker block, and only when the layout has an LFE
  channel and `Bass Redirect Switch` is on — the same gating as the AE-9.
  A refusal is soft-logged (the DSP can refuse `0x16`/`0x1e` during
  bring-up), matching the existing crossover handling.
* Range observed in the panel: a checkbox, i.e. 0/1. No float gain range was
  found in the panel, the INF, or `SoundCorePresets`; do not invent one.
* Default off, matching the stock profiles (`swf_mgt` gain off) and
  conservative behaviour.

### 1.3 `Speaker EQ Switch` (off/on, default off) — bypass bit only

* Windows: `cboxSpeakerEQ`, `Fine-tuned for` @ 506226, driver
  `SpeakerEQ_Enable` / `SpeakerEQ_ByPassGain`
  (`05-usermode.md` §4.2/§7).
* DSP: only `0x96/0x1f` is exposed: `0` = bypass (the ZxR boot value,
  `creative_zxr_seq.c:1309`) and `1.0` = enable. `0x8f/0x01` (the bypass
  attenuation) is deliberately left at `0`, the same value Windows' cold
  boot sends (`creative_ae9_seq.c:2324`). No curve is written.
* Curves are **not extractable from the Windows data we have**:
  `SoundCorePresets` has `GraphicEQ`, `MicEQ`, `VoiceFX` and `MicReverb`
  only; `SoundCoreFeatDefSettings` is an endpoint-topology volume/mute XML.
  The `ApolloEightSpeakerType` Headphones/Built-in/External curves live in
  the APO/driver, not in these blobs, and no per-type curve table is present
  in the extracted files. Therefore there is intentionally **no**
  “Fine-tuned for” enum/preset control.
* Consequence: enabling this switch may be inaudible or may apply the
  firmware default. That is not proof of the Windows speaker-type presets
  and should be tested on hardware before claiming parity.

## 2. Deliberately not added

### 2.1 Mic EQ (`0x95/0x13` + `0x95/0x14..0x1b`)

**Wave 6 note:** the command map (finding 13) completed the evidence for
this group, so `v6-miceq` now implements `Mic EQ Capture Switch` and
`Mic EQ Band 0..7 Capture Volume`; see `14-miceq.md`. The text below is the
wave-4 decision and remains the rationale for leaving the centre/width
groups alone.

The Windows `MicEQ` preset block has only **Flat**, with 8 gains at
`FeatureId 536870976` ParamId `1,4,7,10,13,16,19,22` (i.e. the feature's
8-band layout), not a proven DSP request map. `05-usermode.md` §5.3/§6.1
says the 8-band mapping to `0x95/0x13..0x1b` is not in the ZxR and must be
probed. No control was added and no guessed `0x95` write exists. Test:
capture a Windows write of `0x95/0x13` and the eight gain requests on the
ZxR, or a hardware A/B of a known curve, before exposing it.

### 2.2 PMR1 `0x18b030`

`03-kernel-pe.md` §5.5/§6.5: Windows does a read-modify-write of bits 3/4
from `PMR1_PDSNS` / `PMR1_SNSP` (ZxR INF `PMR1_PDSNS=1`, `PMR1_SNSP`
unset), and the AE-9 path writes the register. The exact mapping of
`PDSNS`/`SNSP` to bit 3 vs bit 4 is not proven from the decoded excerpt, so
the driver still does not write a guessed value. This remains a documented
gap (gap-matrix P2-02); no code or module parameter was added.

### 2.3 Polarity invert / centre position

Still no observed DSP request; `05-usermode.md` §4.2/§7 requires a capture
first. Unchanged.

## 3. Files changed

* `creative_zxr_outfx.c` — speaker state `sub_boost`; `speaker_eq`; two new
  control IDs/entries; `0x96/0x1e` write; `0x96/0x1f` enable/bypass; get/put
  and change detection.
* `creative_zxr_core.c` — `Mic Monitor Playback Volume` info/get/put and
  registration; default 100; no existing mixer IDs moved.
* `creative_zxr_seq.c` — monitor level scaling in `zxr_monitor_write()`.
* `creative_ae9.h` — `zxr_monitor_level`.
* `tests/zxr-v4-controls.sh` — new mixer-contract test (range/default checks,
  level round-trip, sub-boost and Speaker EQ cycles, absence of the
  unproven Mic EQ/Speaker EQ preset controls, restore on exit).
* `docs/ZXR.md`, `CHANGELOG.md` — user-facing notes.

Build: `make -j$(nproc)` against `7.3.6-200.fc44.x86_64`. Module
`snd-hda-codec-creative-ae9.ko`, 8,865,040 bytes,
SHA-256 `266632754d0e6ce394cae4a329f477749a60284d0624b9b5fa69c21b5aa56460`.
`checkpatch.pl` reports 0 errors / 0 warnings.

## 4. Test / hardware notes

`tests/zxr-v4-controls.sh` reads and writes only the mixer and restores every
value on exit. On a fresh bind, run with
`ZXR_EXPECT_FRESH_DEFAULTS=1` to assert `Mic Monitor Playback Volume=100`,
sub boost off and Speaker EQ off.

Hardware checks that remain (not run in this session):

1. `Mic Monitor Playback Volume`: with a mic and headphones, set the switch
   on and compare 100/50/0. The two endpoint values 100 and 0 are proven;
   the midpoint is the documented linear driver scale.
2. `Bass Redirect Sub Boost Switch`: Speakers + 5.1, bass redirect on,
   full-range off; compare the sub with the switch off/on on a 40-80 Hz
   tone.
3. `Speaker EQ Switch`: A/B on Speakers and Headphones. Without the missing
   curves this only proves the bypass bit, not the Windows “Fine-tuned for”
   presets.
