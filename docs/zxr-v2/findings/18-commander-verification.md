# Commander → driver/SBC verification (ZxR, Windows 10 VM)

Method: every control was exercised in the real Sound Blaster Command
3.4.98.00 running in the Windows 10 VM with the ZxR passed through
(`vfio-pci,x-no-mmap=on`). The driver's HDA CORB command stream was captured
from QEMU (`trace/zxrtrace.py`, JSONL) and decoded (`trace/zxrdecode.py`).
Each UI action is delimited by markers in `trace/markers.jsonl`; the command
delta for one action is reproduced with `trace/analyze.py <start> <end>`.

Evidence files:
- `trace/boot2.jsonl` — full cold boot, 4k+ verbs from CORBWP=0 (firmware
  image + complete DSP init).
- `trace/markers.jsonl` — one pair per UI action.
- `trace/PANEL.md`, `trace/OURS.md`, `trace/VERBS.md` — static inventories.

Legend: **MATCH** = our driver writes the same command with the same
semantics; **PARTIAL** = some values/paths differ; **MISSING** = no write;
**HOST** = not a DSP command (endpoint/ALSA/software); **LICENSED** = cannot
be reproduced.

## 1. Playback

| Commander control | Windows command(s) captured | Driver | SBC | Status |
|---|---|---|---|---|
| Output Speakers | `0x80/04=8`, `0x96/15=1`, `0x17=80`, `0x18=0`, `0x19=0.1`, 8-ch block `0x21..0x38` | `zxr_speaker_config`, `zxr_speaker_tuning` | Output Select | MATCH (8-ch block added) |
| Output Headphones | `0x80/04=0`, `0x96/17=80`, `0x18=1`, `0x19=0.5`, `0x96/15=0`, 8-ch block | `zxr_headphone_config/tuning` | Output Select | MATCH (headphone block added) |
| Direct Mode on | mute `0x3a=1`, `0x80/04=1`, `0x96/00=0`, `02=0`, `04=0`, `07=0`, `0x95/00=0`,`04=0`,`0a=0`, `0x47/00=0` | Direct route | Direct Output | MATCH |
| Direct Mode off | full effect re-apply + `0x80/04=8` | `zxr_outfx_apply` | Direct Output | MATCH |
| Audio Quality (Speakers/Headphones/Digital) | **0 SCP frames** (HDA stream format only) | ALSA rates | Audio Quality | MATCH (host) |
| Speaker Configuration Stereo/2.1/4.0/4.1/5.1 | `0x80/04 = 1/2/5/6/8` | `zxr_spk_cfgs[]` | Speaker Setup | MATCH |
| Speaker Type Desktop | `0x96/16 = 120` | `spk.xover` | Speaker Setup | MATCH |
| Speaker Type Bookshelf/Tower/Custom | `0x96/16 = 80` | `spk.xover` | Speaker Setup | MATCH (Bookshelf/Tower/Desktop plus Custom with a free crossover) |
| Full-Range Front | `0x96/1a=0,1b=1,1c=1` | `full_range[0]` | Speaker Setup | MATCH |
| Full-Range Surround | `0x96/1a=0,1b=0,1c=0` | `full_range[1]` | Speaker Setup | MATCH |
| Bass Redirection | `0x96/15 = 1/0` | `bass_redirect` | Speaker Setup | MATCH |
| Subwoofer Gain | `0x96/1e = 1/0` | `sub_boost` | Speaker Setup | MATCH |
| Test button / Set Default | host playback / endpoint | — | — | HOST |
| Digital: play stereo mix | **0 SCP frames** (endpoint property) | `Optical Out Mirror Switch` (+ Playback) now on the ZxR | Digital toggle | MATCH (verified: `optical out: following the main stream`) |

## 2. SBX / Equalizer / Scout

| Control | Windows command(s) | Driver | SBC | Status |
|---|---|---|---|---|
| SBX master off/on | mute `0x3a`; `0x96/00=1`,`02=0`,`04=0`,`07=1`; `0x96/15`; full re-apply | FX master + apply | SBX switch | MATCH |
| Profile tiles / dropdown | full re-apply of every effect parameter | profiles | SBX Profile | MATCH (values are app profiles) |
| Surround knob | `0x96/00` (switch), `0x96/01` (amount) | params 0x00/0x01 | Surround | MATCH |
| Crystalizer knob | `0x96/07`, `0x96/08` | 0x07/0x08 | Crystalizer | MATCH |
| Bass knob | `0x96/17`, `0x18`, `0x19` | 0x17/0x18/0x19, per-output state swapped on the output change | Bass | MATCH (speakers off/10 and headphones on/50 kept separately) |
| Smart Volume knob | `0x96/04`, `05`, `06` | 0x04/0x05/0x06 | Smart Vol | MATCH |
| Dialog+ knob | `0x96/02`, `03` | 0x02/0x03 | Dialog+ | MATCH |
| EQ master | `0x96/09 = 1/0` | 0x09 gate | Equalizer | MATCH |
| EQ preset (genre/game) | `0x96/0a..14` float dB | preset enum + bands | EQ Preset | MATCH — all 35 Commander presets, game data included (`commander_data.EQ_PRESETS`: Battlefield1, Fortnite, LeagueOfLegends, FPS, …), per output |
| EQ 10 bands | `0x96/0b..14` | same | bands | MATCH |
| EQ Bass / Treble sliders | not captured yet | bands 0x0b/0x14 likely | Bass/Treble | UNVERIFIED |
| Scout Mode | `0x96/04=1`, `06=0`, `0x96/0b..14` = Scout curve (no `0x05`) | `zxr_eq_scout` | Scout | MATCH (0x05=90 removed) |
| Scout hotkey | host-side | — | — | MATCH — `ctl scout toggle`, Scout page key capture; media-keys custom keybinding on GNOME (verified) and a window shortcut elsewhere |

## 3. Recording / CrystalVoice

| Control | Windows command(s) | Driver | SBC | Status |
|---|---|---|---|---|
| Mic volume | `0x37/01`, `02`, `03` | `zxr_set_capture()` (same 0x37 block + ADC amp) | Capture | MATCH |
| Mic boost | **0 SCP** (HDA amp) | amp | Capture | MATCH (host) |
| Listen to this device | **0 SCP** (loopback stream, `0x18b008`) | `Mic Monitor` switch + level, PipeWire Listen | Monitor | MATCH |
| Voice Clarity master | software gate (0 SCP) | infx master | Voice Clarity | MATCH |
| Noise Reduction on | `0x95/04=1`, `0x47/00=1`, `0x95/0a=0` | exact | Noise Reduction | MATCH |
| NR level | `0x95/05 = 0.4` | 0x95/05 | slider | MATCH |
| Acoustic Echo Cancellation | `0x95/00 = 1` | 0x95/00 | AEC | MATCH |
| Smart Volume | `0x95/2c = 1` | 0x95/2c | Smart Volume | MATCH |
| Focus | `0x95/06/07/08` (slider value not moved in capture) | exact | Focus | MATCH (payload unverified) |
| Voice Morph | `0x95/0a = 1` + preset | 0x95/0a + presets | Voice Morph | MATCH |
| Recording Audio Quality | **0 SCP** | ALSA | — | HOST |

## 4. Mixer

| Control | Windows command(s) | Driver | SBC | Status |
|---|---|---|---|---|
| Speakers | `0x32/02=0`, `0x32/03=-5.4`, `0x32/04=-5.4` (float dB) | DAC amp by default; `zxr_dsp_volume=1` sends the 0x32 block | Master | MATCH — A/B verified: both paths apply the same dB (DAC amp 0x3c at -30 dB; DSP 0x32 -30 dB with DAC amps at 0x5a) |
| Digital (S/PDIF) out | **0 SCP** | ALSA endpoint | Mixer volume row | MATCH (PipeWire optical-out sink) |
| Microphone | `0x37/01/02/03` | `zxr_set_capture()` sends the same 0x37 block + ADC amp | Capture | MATCH |
| Digital (S/PDIF) in | **0 SCP** | ALSA endpoint | Mixer volume row | MATCH (PipeWire optical-in source) |
| What U Hear | **0 SCP** | ALSA endpoint | Mixer volume row | MATCH (PipeWire What U Hear source) |

Windows routes both sliders through the DSP. Capture already matches
(`0x37/01..03` plus the ADC amp). For playback, the new `zxr_dsp_volume=1`
option sends `0x32/02..04` and keeps every DAC amp at 0 dB, reproducing the
Windows path; the default remains the DAC-amp path until the hardware A/B
(the ZxR is in VFIO during this session).

## 5. Encoder / Settings

| Control | Windows mechanism | Driver/SBC | Status |
|---|---|---|---|
| Dolby Digital Live | software encoder endpoint (HDA stream verbs, 0 SCP) | `zxr-ddl-bridge` AC-3 | MATCH (alternative path) |
| DTS Connect / Neo:PC / Cinema / Music / width | APO software encoder | DTS entry + Neo:PC upmix (`surround`), mode/width | MATCH for the upmix; the DTS bitstream is ffmpeg's experimental encoder (licensed DTS encoder not reproducible) |
| Settings: reset to factory | app + DSP block | `profiles.FACTORY` (captured values) | Settings reset | MATCH |
| Settings: driver update, language, startup | app / OS | — | HOST / app |
| 600 Ω headphone gain | driver property / GPIO | `ACM 600 Ohm Gain` | MATCH |
| Global hotkeys | app | GNOME extension (Direct/Output/SBX) + Scout media-keys binding; KDE desktop actions | Shortcuts | MATCH |
| Profile add/duplicate/match output/rename/delete/export/import/avatar | app data | profile menu: save as, duplicate, match output, rename, delete, JSON export/import, custom image | MATCH (Creative's bundled photos are not in the package; any image can be picked) |

## 6. Fixes applied in this session

`creative_zxr_outfx.c`:
1. Speaker tuning stays at **six channels** (`0x96/21..26`, `29..2e`,
   `31..36`), exactly what Windows writes on the speaker path; the **eight
   channel** block (`0x96/27,28`, `2f,30`, `37,38`) is only written by the
   headphone path, as captured.
2. Added `0x96/1d = 1.0` to every 5.1 speaker block (Windows sends it).
3. New `zxr_headphone_tuning()`: the headphone route sends the interleaved
   8-channel block and `0x96/15 = 0`, like the Windows headphone transition.
   The speaker path was left at 6 channels after re-checking the captures.
4. Scout Mode no longer forces `0x96/05 = 90`; Windows leaves the Smart
   Volume level at the user value (it writes only `04=1`, `06=0`).

`sbcommand/card.py`:
5. Added the **Bookshelf** speaker type (80 Hz crossover), as in the
   Windows Speakers Configuration.

`creative_zxr_outfx.c` / `creative_zxr_infx.c` defaults (factory reset,
captured with Settings -> Device -> Reset to factory default):

7. Bass crossover default 90 -> 80 Hz (`0x96/16 = 80`).
8. Noise Reduction default on at 0.5 (`0x95/04=1`, `0x95/05=0.5`).
9. Acoustic Echo Cancellation default on (`0x95/00=1`).
10. Voice Focus width default 20 -> 30 degrees (`0x95/08=30`).
    Crystalizer stays 65: the factory reset sends `0x96/08=0.65`; the 0.30
    seen in the cold-boot trace is the *Gaming profile*, which the panel
    applies on top of the factory defaults.

`creative_zxr_core.c` / `creative_zxr_seq.c`:
6. New `zxr_dsp_volume` module option: routes Master through
   `0x32/02..04` (float dB) like Windows, with the DAC amps at unity.
   Default off for the existing path. The hardware A/B is now done (§6.11):
   both paths attenuate by the same dB, so the default stays the DAC path
   (Direct Stereo is bit-perfect and bypasses the DSP).

Verification: module builds clean (`make`, rc=0); SBC 593 tests OK;
AudioMon 149 tests OK; `zxr-final` working tree contains the change.

## 6.1 Factory defaults vs Gaming profile

The cold-boot capture is **Gaming profile applied on top of factory
defaults**, not the factory state. The reset capture (`reset_ok_start` ->
`reset_ok_end`, 1,800 verbs) gives the true defaults:

| Parameter | Factory | Gaming profile (boot trace) |
|---|---|---|
| `0x96/00` Surround | 1 | 1 |
| `0x96/01` Surround level | 0.667 | 0.667 |
| `0x96/04` Smart Volume | 0 | 1 |
| `0x96/07` Crystalizer | 1 | 1 |
| `0x96/08` Crystalizer level | **0.65** | **0.30** |
| `0x96/15` Bass redirection | 0 | 1 |
| `0x96/16` Crossover | 80 | 80 |
| `0x96/1a..1d` | 1,1,1,1 | 1,1,1,1 |
| `0x95/00` AEC | 1 | 1 |
| `0x95/04` Noise Reduction | 1 | 1 |
| `0x95/05` NR level | 0.5 | 0.5 |
| `0x95/08` Focus width | 30 | 30 |
| `0x95/2c` Voice Smart Volume | 0 | 0 |

## 6.2 Rate / bit-depth options per status (live capture)

The Audio Quality list is the Windows endpoint format list; it changes with
the processing mode, not with the DAC. Captured with the dropdown open in
each state:

| Status | Options | Max |
|---|---|---|
| DSP mode (Direct off), Speakers or Headphones | 16-bit 44.1/48/88.2/96 kHz and 24-bit 44.1/48/88.2/96 kHz | **96 kHz** |
| Direct mode (Direct on), Speakers or Headphones | the same **plus 16-bit 192 kHz and 24-bit 192 kHz** | **192 kHz** |
| Digital (S/PDIF out, DBpro) | 16-bit 44.1/48/88.2/96 kHz and 24-bit 44.1/48/88.2/96 kHz | **96 kHz** |

Evidence: `rates_dsp_sp.png`, `rates_direct2.png` (Speakers, Direct adds
16/192 and 24/192), `rates_hp_dsp2.png` (Headphones, no 192),
`rates_digital_w.png` (Digital, 16/44,16/48,16/88,16/96,24/44,24/48,24/88,
24/96). Channel counts: DSP Speakers 6ch (5.1), Headphones 2ch, Direct 2ch,
Digital 2ch.

## 6.3 Full request coverage (Windows captures vs our driver)

Captured Windows SCP requests (`boot2.jsonl`, every marker window):

| Module | Requests |
|---|---|
| `0x96` | `00..1e`, `20`, `21..38`, `3a`, `3c` |
| `0x95` | `00`, `04..08`, `0a..12`, `2c`, `2d` |
| `0x80` | `00`, `01`, `04`, `05`, `0a..0c`, `3a`, `3b`, `3d` |
| `0x47` | `00` |
| `0x31` | `00` |
| `0x32` | `00`, `02..04` |
| `0x37` | `01..03`, `08`, `10` |
| `0x30` | `09`, `10`, `11`, `18`, `19`, `20` (one burst, unmapped) |

Our driver now covers:

* `0x96/00..1e`, `0x96/20` (default 0), `0x96/21..26/29..2e/31..36`,
  `0x96/27,28/2f,30/37,38` (headphone only), `0x96/3a`,
  `0x96/3c` (winfw opt-in);
* `0x95/00,04..08,0a,0b..12` (added), `0x95/13,14..1b` (Mic EQ, only when
  enabled), `0x95/2c,2d`;
* `0x80/00,01,04,05,3d` and `0x80/10`; `0x47/00`;
* `0x31/00` (winfw opt-in); `0x32/00,02..04` (volume opt-in);
* `0x37/01..03,08,10`.

Still different:

1. `0x80/0a..0c`, `0x80/3a`, `0x80/3b` — Windows' early DSP/DMA program
   upload. Our driver uses its own DMA setup (ChipIO `0x190000` window,
   `0x80/10`); audio is verified on the default path. Not added: the payloads
   are stream-program data, not feature settings.
2. `0x30/09,10,11,18,19,20` — one unmapped burst in the boot trace, absent
   from both static tables and the reset. Documented, not guessed.
3. `0x96/20` Above/Below **value encoding** is still unknown; only the
   default `0` is now written.

## 6.4 Cleanup: no writes Windows does not make

Removed from earlier attempts after re-checking the captures:

* the **8-channel speaker block** (Windows speakers are 6 channels; only the
  headphone transition is 8);
* the initial `0x96/1f = 0` write (Windows does not write it at boot);
* the forced `0x96/05 = 90` in Scout Mode;
* `0x96/16`/`0x96/1e` are no longer gated on bass redirect being on — the
  factory reset sends both with `0x15 = 0`.

Remaining non-default behaviour is opt-in and off by default:
`zxr_winfw` (Windows firmware ABI) and `zxr_dsp_volume` (0x32 master path).

## 6.5 Board identification (no config needed)

Creative's 2014 and 2020 `ctHda.inf` map the whole Z-family PCI subsystem
set (`0x0010`, `0x0023`, `0x0024`, `0x0025`, `0x0027`, `0x0028`, `0x0033`)
to the same Sound Blaster Z driver.  The board is decided by the **codec**
subsystem ID, exactly as the in-tree `ca0132.c` does it:

```
SND_PCI_QUIRK(0x1102, 0x0010, "Sound Blaster Z", QUIRK_SBZ)
SND_PCI_QUIRK(0x1102, 0x0033, "Sound Blaster ZxR", QUIRK_SBZ)
...
sbz_detect_quirk(): 0x11020033 -> ZxR, 0x1102003f -> DBpro, else Z
```

`0x0010` is reused by several boards (pci.ids lists it for an Audigy Fx;
the 2014 INF calls it Recon3D, the 2020 INF Sound Blaster Z), so it cannot
identify a ZxR by itself.  The driver now claims the Z family and lets
`zxr_identify()` confirm the codec (`0x11020033` + `0x1102003f`); `zxr=BDF`
is only an optional slot restriction, so no per-slot configuration is
needed for the ZxR.

## 6.6 Commander preset/profile import

The Commander package ships **35 ten-band EQ presets** with separate
Speaker/Headphone curves and **25 SBX profiles** (24 menu entries plus
`BaseProfile`).  Both are byte-identical in the ZxR, AE5, AE5Plus, AE7,
AE9, AE9PE, Z, ZSE and Zx packages (verified with a per-file comparison);
only the USB G6/X3 packages differ.  They are imported into the SBC
(`sbcommand/commander_data.py`, generated from `trace/COMMANDER-RE.md`):
the EQ picker applies the actual curve via `set_eq_db`, profiles carry
`fx`/`fx_hp`, and `card.apply()` selects the headphone set on that output.
SBC tests: 594 OK.

## 6.7 Per-output X-Bass (implemented)

Windows keeps separate X-Bass values per output in the same block:

| Output | 0x96/17 crossover | 0x96/18 switch | 0x96/19 strength |
|---|---|---|---|
| Speakers | 80 Hz | 0 | 0.1 |
| Headphones | 80 Hz | 1 | 0.5 |

Implemented: the driver keeps both sets and swaps them on the output
transition; the ALSA `FX Bass ...` controls always address the current
output.  Verified on the card with a clean ALSA state:
fresh **Headphones = on/50**, **Speakers = off/10**, and a custom headphone
value survives a round trip through Speakers.  (A stale
`/var/lib/alsa/asound.state` restored by udev can override the defaults;
that is user state, not the driver.)

## 6.8 New-Commander functions completed after the first pass

* Digital -> **Play stereo mix to digital output**: the ZxR now exposes
  `Optical Out Playback Switch` / `Optical Out Mirror Switch`; the mirror
  binds the DBpro S/PDIF converter to the main stream (verified in dmesg).
* Encoder -> **DTS Connect**: Neo:PC checkbox, Cinema/Music, Wide/Narrow;
  the encoder upmixes stereo with ffmpeg's `surround` filter before the
  DTS encoder.
* Settings -> **Reset to factory default**: `profiles.FACTORY` applies the
  exact captured reset block (Surround 67, Crystalizer 65, Bass off/10,
  SVM off/74, Dialog off/50; AEC on, NR on/50, Focus 30, Morph 0; bass
  redirect off, 80 Hz, sub boost off; EQ off).
* Scout hotkey: `ctl scout toggle` plus the Scout page's key capture and
  GNOME media-keys binding (verified); fixes the ZxR control name (`Scout
  Mode`, not the AE-9's `Scout Mode Switch`).

## 6.9 New-Commander Mixer completed after the first pass

The Windows Mixer's five volume rows are now all present. The SBC had
Speakers and Microphone; the new rows are

* **Digital Audio (S/PDIF)** playback: the optical-out PipeWire sink;
* **Digital Audio (S/PDIF)** recording: the optical-in source;
* **What U Hear**: the card's loopback capture source.

Each row follows the node, is disabled when the card/profile does not
expose it, and uses the desktop's cubic volume scale. Evidence: 2021
Commander screenshot (`vm/cap_mixer.png`, five rows) and 607 SBC tests OK.

## 6.10 Scope: 2014-only controls (not in the 2021 Commander)

**Explicit written user exclusion (2026-12-06):** the user selected and
excluded **all** of: Reverb `0x30000001`, PitchShift `0x30000002`, Speaker
EQ curves, CenterEQ (Front Center Position), MicEQ centre/width and the
licensed DTS bitstream, with the instruction "don't do anything since you
didn't find them normally". They are not to be implemented with guessed
units/ranges; the new driver's existing analogues stay. Only the 2021
driver/Commander is the reference for everything else.

The 2021 Commander/ZxR package does not expose Reverb, PitchShift,
Speaker EQ curves or the CenterEQ "Front Center Channel Position"; the
ZxR package ships no `SpeakerEqConfigs`, and the captures contain no
`0x30` (Reverb/PitchShift), no `0x8f/01` and no `0x96/20` writes. The
MicEQ centre/width groups (`0x95/1c..2b`) are never written either. These
are 2014-only or driver-internal values whose units/ranges are unknown;
they are deliberately not exposed rather than guessed (see `14-miceq.md`
§4 and `19-hidden-features.md`). Only the 2021 Commander is the reference.

## 6.11 Hardware A/B: Master volume, DAC amp vs DSP 0x32

Measured on the ZxR with `zxr_volume_debug=1` (reads the DAC amps back with
`GET_AMP_GAIN_MUTE`) and Master set to 60/90 (= -30/0 dB). What U Hear is
tapped before the DSP/DAC gain, so the loopback cannot show the final level;
the register readback is the measurement.

| Master | `zxr_dsp_volume` | DSP 0x32 sent | DAC NID 0x02/03/04 | Total |
| --- | --- | --- | --- | --- |
| 60,60 (-30 dB) | 0 (DAC path) | none | `0x3c/0x3c` = -30 dB | -30 dB |
| 60,60 (-30 dB) | 1 (DSP path) | `/03=-30 /04=-30` | `0x5a/0x5a` = 0 dB | -30 dB |
| 90,90 (0 dB) | 0 | none | `0x5a/0x5a` = 0 dB | 0 dB |
| 90,90 (0 dB) | 1 | `/03=0 /04=0` | `0x5a/0x5a` = 0 dB | 0 dB |

Raw dmesg (`/tmp/opencode/ab_dsp_volume2.log`):

```text
ZxR volume after: mode=dac raw=60,60 muted=0 dsp_db=-30,-30
ZxR volume after: nid 02 amp L=0x3c R=0x3c
ZxR volume after: nid 03 amp L=0x3c R=0x3c
ZxR volume after: nid 04 amp L=0x3c R=0x3c
ZxR volume dsp 0x32: /02=0 /03=-30 dB /04=-30 dB (sent)
ZxR volume after: mode=dsp raw=60,60 muted=0 dsp_db=-30,-30
ZxR volume after: nid 02 amp L=0x5a R=0x5a
ZxR volume after: nid 03 amp L=0x5a R=0x5a
ZxR volume after: nid 04 amp L=0x5a R=0x5a
```

So the Windows path and the DAC path are equivalent at the same slider
position. `zxr_volume_debug` (default off) keeps the readback available for
future diagnostics. The default remains the DAC path because Direct Stereo
is a DSP bypass; the option remains opt-in.

## 6.12 Profile avatars

The 2021 Commander shows a picture on each profile card. The extracted
Windows package contains no profile images (`find app -iname '*.png'` finds
only `icon_SoundBlaster2.ico`; the profile JSONs have no `Image`/`Avatar`
field), so the exact Creative photos cannot be shipped. The SBC now offers
the same function Linux-side: **SBX Profile -> ⋯ -> Choose avatar…** stores
an image per profile (built-in or user) in `settings["avatars"]` and draws
it aspect-filled on the card; **Clear avatar** returns to the palette art.
It survives restarts and profile switching, and a missing file falls back
to the art. The same menu has **Duplicate…**, which copies a built-in or
user profile (and its avatar) under a new user name, and **Match output…**,
which copies the current output's SBX settings to the other output of a
user profile. Both match the 2021 IL: `BaseSBXPageViewModel::
MatchOutputProcessing` reads `selectedHPProfile.Settings[1]` and writes it
to `selectedSPProfile.Settings[0]` (and the reverse for speakers), then
saves the profile. 612 SBC tests OK (`test_avatars.py`).

## 6.13 Licensed DTS bitstream - explicitly blocked

The **DTS Connect** controls (Neo:PC, Cinema/Music, Wide/Narrow) are
implemented and the upmix is verified (`ffmpeg surround=chl_out=5.1`). The
actual DTS bitstream, however, needs a licensed DTS encoder. Creative's
encoder is a closed APO/software component; ffmpeg only has the
experimental `dca` encoder (not a licensed, bit-exact DTS Interactive
stream) and no legal redistributable encoder exists. This is recorded as
**BLOCKED/LICENSED**, not as a missing driver function: the driver and UI
do everything the card does, and the AC-3 path (`zxr-ddl-bridge`) remains
the open alternative.

## 6.14 2014 panel capture on the ZxR (2026-12-06)

To check the 2014-only list directly, the ZxR Windows VM was booted with
the **2021 driver 6.0.102.78** (2022-01-17) and the portable 2014
`SBZ.exe` panel was run from the extracted CD (no 2014 driver installed).
The ZxR panel's pages are PRO STUDIO, SBX PRO STUDIO, CRYSTALVOICE,
SCOUT MODE, SPEAKERS/HEADPHONES, CINEMATIC, MIXER, EQUALIZER and ADVANCED
FEATURES.

Captured UI evidence (`vm/cap_2014panel.png`):

* CRYSTALVOICE: FX / Smart Volume / Noise Reduction / AEC / Focus only -
  **no Mic EQ dialog, no centre/width**.
* SPEAKERS/HEADPHONES: 5.1 configuration, speaker diagram/test, bass
  management - **no Speaker EQ preset, no CenterEQ radio**.
* ADVANCED FEATURES: only **Play stereo mix to digital output** (already
  implemented).
* SCOUT MODE: a **Hot Key Configuration** dialog with separate "Turn on
  Scout Mode" / "Turn off Scout Mode" tasks and "Enable All Hot Keys"
  unchecked by default. The SBC's default-off single toggle binding
  covers the same function; `ctl scout 0|1|toggle` supports separate keys.
* No Reverb or PitchShift page exists for the ZxR even in 2014.

Page navigation produced no SCP frames for module `0x30` (Reverb/
PitchShift), `0x8f` (Speaker EQ), `0x96/20` (CenterEQ) or `0x95/1c..2b`
(Mic EQ centre/width). Combined with the 2021 bindings and the ZxR
package's missing `SpeakerEqConfigs`, these controls are not exposed for
this card by either app; adding guessed units would be worse than leaving
the firmware defaults in place. The 2014 panel's useful extras that *are*
exposed (EQ preamp, Play stereo mix, Scout hotkeys) are already covered.

## 7. Remaining gaps (evidence-backed)

1. **Master volume** — closed: the DAC-amp and DSP `0x32` paths were
   A/B-verified as equivalent (§6.11); the default stays the DAC path
   because Direct bypasses the DSP.
2. **Speaker EQ curves** — the ZxR package has no `SpeakerEqConfigs`; only
   the `0x96/1f` enable bit exists (already exposed). The curve data is not
   shipped for this card, so there is nothing to import.
3. **CenterEQ / Front Center Channel Position** — 2014 panel only; the
   2021 Commander does not bind it, and `0x96/20 = 0` is the only value seen.
4. **Mic EQ centre/width, preamp and presets** — `0x95/1c..2b`/preamp are
   not exposed by the 2021 Commander for the ZxR; the gain group
   (`0x95/14..1b`) is implemented and tested.
5. **Licensed DTS bitstream** — explicitly **blocked** (§6.13): the
   controls/upmix are implemented; a licensed encoder is not available and
   ffmpeg's experimental `dca` is only a fallback.
6. **2014-only pages** — Reverb/PitchShift, guided calibration and the
   polarity wizard have no 2021 Commander UI and no ZxR feature binding.
   Module `0x30` is never written by the 2021 driver on this card.
