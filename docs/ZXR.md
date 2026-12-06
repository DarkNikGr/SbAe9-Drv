# Experimental Sound Blaster ZxR

The front RCA output, ACM headphones and ACM microphone use the stereo
duplex PCM `hw:CARD=ZxR,DEV=0`. The same PCM 0 also plays the front RCA
Direct Stereo output when `Output Select` is `Direct Stereo`. ALSA
exposes the rates reported by each converter in the ZxR Windows traces.

| Endpoint | Sample rates (kHz) | PCM format |
| --- | --- | --- |
| Headphones and front RCA | 44.1, 48, 88.2, 96, 192 (2 ch); 44.1, 48, 88.2, 96 (6 ch) | `S16_LE` or 24 valid bits in `S32_LE` |
| Direct Stereo, ACM headphones or front RCA (device 0 with `Output Select` = Direct Stereo; device 1 raw) | 44.1, 48, 88.2, 96, 192 | `S16_LE` or 24 valid bits in `S32_LE` |
| Microphone | 16, 44.1, 48, 88.2, 96 | `S16_LE` or 24 valid bits in `S32_LE` |
| What U Hear (device 2) | 48 (2 or 6 ch) | 24 valid bits in `S32_LE` |
| DBpro optical input (device 3) | 44.1, 48, 88.2, 96 | 24 valid bits in `S32_LE` |
| DBpro RCA line-in (device 6) | 44.1, 48, 88.2, 96 | 24 valid bits in `S32_LE` |
| DBpro optical playback (device 4) | 44.1, 48, 88.2, 96 | `S16_LE` or 24 valid bits in `S32_LE` |

Playback and capture negotiate independently. For 24-bit audio the
sample occupies the high 24 bits of a 32-bit word. PipeWire can resample
applications to its graph rate. During playback or capture, read
`/proc/asound/ZxR/pcm0p/sub0/hw_params` or
`/proc/asound/ZxR/pcm0c/sub0/hw_params` to see the actual ALSA stream
format. The converter rates describe the host interface. The DSP keeps
its own processing rates, including 16 kHz for the mic voice processor.
The status section below lists the combinations checked on hardware; the
rest still need end-to-end testing on the card.

The fork's module reports version `0.14.0-zxr`, so a dump is
distinguishable from upstream `0.14.0` even when the `srcversion` differs.


## Feature status (2026-12-06)

Legend: ✅ verified on hardware · 🟡 implemented, hardware validation pending · ❌ not supported by the card · ➖ not a ZxR feature.

| Feature | Status | What is done | What remains |
| --- | --- | --- | --- |
| Stereo playback (ACM headphones, front RCA) | ✅ | 44.1–192 kHz, S16/S32, real-time | — |
| Direct Stereo (PCM 0, `Output Select`) | ✅ | single sink; 44.1/48/96/192 kHz; 96↔192 without a GPIO reset; `Direct Output` switches Headphones/RCA without leaving Direct | — |
| 5.1 analog (front, rear, C/Sub) | ✅ | 6 ch real-time, CTHDA BDL fix; RL/RR and C/LFE measured | — |
| Speaker Config (2.0/2.1/4.0/4.1/5.1) | ✅ | DSP 0x80/0x04 values | — |
| Speaker Level (6 speakers) | ✅ | float dB, measured -12/0/+12 dB exactly | — |
| Speaker Distance (6 speakers) | ✅ | 100 cm = +2.937 ms, 500 cm = +14.687 ms (scale 1.000); 220 µs base for C/Sub/Rear | C/Sub/Rear jacks not looped |
| Speaker Polarity Invert (6 switches, `0x96/0x29..0x2e`) | 🟡 | per-speaker 0/1 flag, default normal; sent inside the muted speaker block after levels and before delays | one Windows SCP trace to confirm the 0.0/1.0 payload; audible polarity test |
| PMR1 `0x18b030` bit 4 (PDSNS) | 🟡 | boot read-modify-write, bit 3 (SNSP) untouched, logged at codec init | A/B power/analog behaviour against Windows |
| CenterEQ / front centre position (`0x96/0x20`) | ➖ | documented gap: command known, Above/Below value encoding not decoded | a Windows trace before exposing any enum |
| Bass Redirect + Crossover | ✅ | 80 Hz front drops 4.15 dB at XO 90; XO 60/90/200 = 1.19/4.15/16.02 dB | sub jack itself not looped |
| Bass Redirect Sub Boost (`0x96/0x1e`) | 🟡 | Windows "Subwoofer Gain" checkbox; sent only with redirect on and an LFE layout | hardware A/B of the sub level |
| Full-Range Front/Rear | ✅ | front on→off drops 4.15 dB with redirect on, 0.00 dB with redirect off; rear adds no front crosstalk | rear jack itself not looped |
| Speaker EQ (`0x96/0x1f`) | 🟡 | bypass bit only (0 = boot bypass, 1.0 = enable); the Windows speaker-type curves were not in the extracted data | no "Fine-tuned for" preset until the curves are captured |
| SBX (Surround, Crystalizer, Bass, Dialog+, Smart Volume) | ✅ | audible on headphones | — |
| EQ + 10 presets | ✅ | measured (125 Hz +12 dB) | — |
| Scout Mode | ✅ | measured through What U Hear | — |
| Headphone virtualization | ✅ | audible with SBX on | — |
| ACM 600 Ohm Gain | ✅ | GPIO 1 relay for a 600-ohm load; click is normal, no volume boost | — |
| Mic capture + InFX (NR, AEC, SVM, Voice Focus, Voice Morphing) | ✅ | SBC input effects audible | — |
| Mic EQ 8-band (`0x95/0x13`, `0x95/0x14..0x1b`) | 🟡 | on/off plus eight -12.0..+12.0 dB band gains, default off/flat; centre/width left at the firmware defaults | hardware listening test of each band and the Windows-style curve |
| Hardware Mic Monitor | ✅ | heard in the headphones | — |
| Mic Monitor Level | 🟡 | 0..100 scales the proven `0x37/0x08,0x10` full-mix/off endpoints; 100 = old behaviour | midpoint is a driver scale, not a captured Windows DSP value |
| What U Hear | ✅ | 48 kHz stereo, or 6-ch 5.1 for a software encoder | — |
| Optical Out (PCM 4) | ✅ | loopback 1 kHz | receiver test optional |
| Optical In (PCM 3) | ✅ | loopback 1 kHz at 48 kHz; 44.1/48/88.2/96 advertised from the converter | 44.1/88.2/96 kHz loopback |
| AC-3/DTS passthrough (PCM 5) | ✅ | bitstream verified over the optical loop; PCM 4 stays audio | receiver should show Dolby Digital/DTS |
| DBpro RCA Line In (PCM 6) | ✅ | 1 kHz loopback measured at 48 kHz; mute-only, no usable gain; 44.1/48/88.2/96 advertised | 44.1/88.2/96 kHz source |
| Rear RCA In mute switch (pin 0x11) | ✅ | `Rear RCA In Mute Switch` gates the pin (`0x24`/`0x00`); measured working | no gain control exists |
| ZxR debugfs `cmd`/`state` | ✅ | verb/params/r0/r2 readback verified | — |
| DBpro wake/retry | 🟡 | probe-gated PCM 3/6; prepare wakes a sleeping DBpro; `-ENODEV` when gone | suspend/resume test |
| AE-9 RCA unmute race | 🟡 | our read-back reverted; upstream fixing it write-only | upstream patch |
| Single output sink + AE-9 profile parity | ✅ | 7 profiles, 2 sinks/4 sources, creative-zxr-output port | — |
| SbAe9-SBC ZxR support | ✅ | installed, 515 tests, Direct is a mode switch | — |
| SbAe9-AudioMon ZxR support | ✅ | installed, Card selector, 131 tests | — |
| Native DSD | ❌ | PCM1794A/PCM1798 are PCM-only; DBpro optical ≤ 96 kHz | none possible |
| SB Command headphone profiles (32) | ➖ | not a ZxR Creative feature | optional custom DT990 probe (unproven) |
| LED / lighting | ➖ | no ZxR lighting control | — |

The Direct 96↔192 kHz clock switch no longer sends the old GPIO reset
pulse (pins 5/2/3, then pin 0 low/high); see
[RCA Direct Stereo](#rca-direct-stereo). Direct 96↔192 kHz was measured
working without it.

### Pending hardware checks

- Speaker Distance and the front Bass Redirect/Full-Range path are
  measured through the front RCA loop. The C/Sub and Rear jacks are not
  looped, so measure the sub output and the 220 µs C/Sub/Rear base delay
  there if a cable is available.
- DBpro absent at probe, and suspend/resume with the DBpro present.
- AC-3/DTS: a receiver on the optical output should report Dolby Digital / DTS 5.1.


### Status and verified playback (2026-12-04/05)

The paths below were checked on a Sound Blaster ZxR (`1102:0012`,
subsystem `1102:0033`):

- Processed PCM `hw:CARD=ZxR,DEV=0` plays at 44.1, 48, 88.2, 96 and
  192 kHz in `S16_LE` and in 24 valid bits of `S32_LE`. Six-channel
  playback now works too; see [5.1 speakers](#51-speakers-and-speaker-config-verified).
- Direct Stereo uses the same PCM 0 when `Output Select` is
  `Direct Stereo`; the output can stay on one PipeWire sink. It plays at
  44.1, 48, 96 and 192 kHz. The 88.2 kHz rate is advertised from the
  converter data but was not part of this run. `hw:CARD=ZxR,DEV=1`
  remains as a raw-ALSA alternative, not a requirement.
- Left/right separation measured about -90 dB crosstalk through the
  AE-9 rear RCA input (`hw:AE9,3`).
- The EQ works: the 125 Hz band set to +12 dB measured +12 dB in the
  loopback.
- `Speaker Level` front L/R is verified at -12/0/+12 dB: the measured
  relative levels were -12.00/0.00/+12.00 dB. See
  [5.1 speakers and Speaker Config](#51-speakers-and-speaker-config-verified).
- The optical input works in a loopback from the DBpro optical output;
  see [DBpro optical and RCA input](#dbpro-optical-and-rca-input-feature-branch).
- AC-3 and DTS passthrough on PCM 5 was verified through the same optical
  loopback; PCM 4's IEC958 default stayed audio. See
  [DBpro optical playback](#dbpro-optical-playback).
- The AE-9 RCA race that briefly made the analog loopback silent was
  reported upstream; the read-back workaround tried here was reverted
  because upstream fixes it without extra DAC reads. See
  [AE-9 RCA output](#ae-9-rca-output-head-unit-output).
- The repeatable suite in `tests/` passed 43/43 before the latest
  additions (Direct 96↔192 kHz and the line-in mute); the scripts are
  committed in the repository. See [Testing](#testing).
- The PipeWire ACP profile is deterministic: the udev rule matches both
  `ACTION=="add"` and `ACTION=="change"`, sets
  `ID_MODEL_FROM_DATABASE` to "Sound Blaster ZxR", and exposes the
  Analog Stereo ports.

The microphone, What U Hear and the remaining six-channel rates in the
table have not all had the same end-to-end check.

### If playback fails with EIO after about 0.4 s

Older ZxR builds could open a playback stream and then fail every
`write()` or `drain()` with `-EIO` after roughly 0.38 s, about one
buffer. The cause was in `zxr_pcm_open()`: it returned the positive
result of `snd_pcm_hw_constraint_integer()` or the 24-bit `msbits`
helper before `chip->playback_substream` was set. Those helpers return
a positive value when they change the interval, 0 when it is already
satisfied, and a negative value only on error. Because the substream
was never recorded, the interrupt handler did not call
`snd_pcm_period_elapsed()` and ALSA timed out. Current builds treat only
negative results as errors and return 0 from open. Use a build that
includes that fix; changing the mixer or reloading the old module does
not work around it. The six-channel BDL failure below is a different
bug.

The headphone relay starts in low gain. The hardware Master Playback Volume
starts at -36 dB on a fresh probe and can reach 0 dB. Start with the ACM
knob low when testing because the desktop can restore a saved volume. The
microphone uses analog bias. On a fresh probe, both channels start with
+10 dB pin boost, following the ZxR Windows trace. The ADC and DSP
capture level start at +9 dB, matching the saved native Linux mixer level.
DBPro identity is reported when it responds.

`Master Playback Switch` is Windows' Master mute. Off sets the DAC amp mute
bit on both channels of the same front, Center/Sub and rear converters
(`0x02`, `0x03`, `0x04`) that `Master Playback Volume` drives; it is not a
DSP command and it does not change the stored volume. The switch is
re-applied on output changes and after suspend/resume. Direct Stereo has no
hardware Master volume (converter `0x06`), but the switch also parks the
selected Direct analog pin, so Master off silences a Direct stream too
(review finding 2).

Choose Headphones or Speakers in the desktop sound settings when the
ZxR PipeWire profile is installed, or use `Output Select` in alsamixer.
Speakers routes playback to the front RCA connectors. A fresh driver
probe starts on headphones. Switching between the two processed outputs
briefly mutes playback while the existing PCM stream keeps running.
If the switch and restoration of the previous route both fail, the
driver stops playback. The selected output is reapplied on resume.
If the playback clock cannot be verified at startup or resume, the driver
keeps the outputs muted and continues microphone setup. Once the codec
confirms the mute, select the desired output again with the ALSA
`Output Select` control in alsamixer to retry playback.

`ACM 600 Ohm Gain` closes GPIO pin 1's relay, which switches the ACM
headphone amplifier to handle a 600-ohm load. Upstream describes pin 1 as
a relay, not a gain stage: a click is normal and the level may barely
change. The control records the requested load and the driver applies it
while the ACM headphones are selected (processed Headphones or a Direct
stream on the ACM pin); the request survives Speakers↔Headphones switches
and suspend/resume. The relay is parked low at shutdown and re-applied on
bring-up, and reading the control outside Headphones still returns the
saved request. The driver briefly mutes the headphone pin while the relay
changes. There is no volume interlock: set the level you want first. SBC
selects Headphones automatically when you pick `600 Ohm (ACM)`.

### Playback SBX and equalizer

Select the ZxR in alsamixer and press F5. `SBX` enables the selected
Surround, Dialog Plus, Smart Volume, Crystalizer and Bass effects on the
stereo playback stream on headphones or front RCA. Each has a switch and
a level. Smart Volume has Normal, Loud and Night modes. Each step on
`FX Bass Crossover (10 Hz)`
adds 10 Hz (1 to 100 on the control, 10 to 1000 Hz). Playback Smart
Volume and Mic Smart Volume are separate.

`EQ` independently enables the pre-gain and ten bands from 31 Hz to
16 kHz, adjustable from -12 to +12 dB in 0.1 dB steps. `EQ Preset`
offers the ten curves from the native Linux Z-series driver. It shows
`Custom` when the bands differ from every preset. SBX and EQ start off
and EQ starts flat. Set Master low before comparing effects that increase
levels. Settings edited while an effect is off take effect when it is
enabled. The driver restores the saved effects before releasing the DSP
output mute on resume. If restoration fails, it tries to bypass all
six effects and logs the error. The controls show the saved settings.
Writing a setting again retries after a transport error. If the RCA
effects cannot be recovered, the driver stops playback and tries to mute
the RCA pin. Select Speakers again to retry the route. DSP effect writes
are sent without an individual acknowledgment.

Scout Mode was measured through What U Hear, and the SBX effects
(including headphone virtualization) are audible on the headphones. The
audible response of each effect at every host rate has not been mapped
exhaustively.
Sound Blaster Command headphone profiles are not a ZxR feature; see
[DSD and headphone profiles](#dsd-and-headphone-profiles).

### DSD and headphone profiles

DSD is **not supported** on the ZxR and is closed as not applicable. The
front L/R DACs are TI PCM1794A and the rear/center/sub DACs are PCM1798;
both are PCM-only (TI lists DSD only for the PCM1792A/DSD1792A/DSD1794A
family). The ZxR has no DSD decoder, DSD pin or DAC control path, and the
DBpro optical link tops out at 96 kHz. The AE-9's DSD64 path is an ES9038
plus CA0113 feature, not a CA0132-family feature. Do not add
`DSD_U32_BE` to the ZxR PCMs.

The 32 Sound Blaster Command headphone profiles are **not a ZxR feature**
either. Creative's ZxR software is the Z-Series Control Panel: its
Speakers/Headphones page has only output selection, speaker/headphone
configuration, Normal/High gain and "set high gain by default", with no
per-model headphone list. The ZxR equalizer is one global 10-band EQ, and
Sound Blaster Command exposes no `Headphone Profile` control for the ZxR.
The DSP may share the AE-9's Y-memory EQ primitive (the `ctspeq.bin`
clue), so a custom DT990/DT880 profile probe is technically plausible,
but the AE-9 upload protocol (`0x80/0x3c`, `0x80/0x3a/0x3b`, `0x96/0x1f`)
is unproven on the ZxR and needs a live probe before any control or
claim. A host-side FIR fallback is a userspace option, not a card feature.

### 5.1 speakers and Speaker Config (verified)

**Status on 2026-12-05: works on the card.** The earlier six-channel
`-EIO` failure and the one-third-speed stereo regression are fixed. The
previous "experimental, not working" note is resolved.

The 12 KiB ALSA period for six channels used to be emitted as one BDL entry.
CTHDA controllers require every BDL entry to stay inside a 4 KiB page, so
the stream stopped at the first page boundary and `write()` or `drain()`
returned `-EIO`; stereo had also picked 12 KiB periods and played at one
third of the rate. The driver now splits every period at page boundaries,
raises the interrupt (IOC) only on the entry that ends the period, and
programs `SD_LVI` with the entry count minus one. Stream `0x14` also stays
at two channels: it is DAC0 front L/R, the host channel count is carried by
`SDnFMT`, and the processed six-channel output is stream `0x0c`. Writing six
channels to `0x14` was wrong, but it was not the cause of the `-EIO`.

The processed PCM `hw:CARD=ZxR,DEV=0` accepts six channels in the Windows
order `FL FR FC LFE RL RR` up to 96 kHz. Stereo keeps the 192 kHz option,
and Direct Stereo stays stereo. Periods are no longer fixed: the PCMs offer
256 bytes (64 S16 stereo frames) up to 4 KiB per period, 2..32 periods and
a 128 KiB ring, in 128-byte steps. That covers 64/128/256-frame DAW buffers,
low-latency 6-channel playback and large rings; the 6-channel 12/24-byte
frames no longer need a 12 KiB period, and periods above one page stay out
so a page-split period cannot overflow the BDL.
`Speaker Config` selects the DSP layout `2.0`, `2.1`, `4.0`, `4.1` or
`5.1`. It changes DSP request `0x80/0x04` (`1`, `2`, `5`, `6`, `8`). On
speakers, `2.0`/`2.1` open the front RCA pair; `2.1` and larger also open
the Center/Sub jack (`0x10`), and `4.0` and larger also open the Rear jack
(`0x11`). Headphones keep `0x10` as the ACM headphone pin. Master volume
is applied to the front, Center/Sub and rear DACs (`0x02`, `0x03`, `0x04`).
`2.0` keeps the previous stereo behavior; Direct Stereo ignores the
speaker layout. While a PCM 0 stream is running, `Speaker Config`
follows it: six channels sets `5.1` (from `2.0`/`2.1`), two channels sets
`2.1` (from `5.1`). `4.0`/`4.1` stay as chosen, and Direct Stereo does
not change it.

Measured on the card on 2026-12-04/05:

- A rear-only six-channel file plays in 3.0 s; stereo returned to 2.05 s
  for a 2 s file (before the fix it played at one third of the rate).
- Front pair: left 440 Hz = 3.62M, right 880 Hz = 3.59M.
- Rear pair: left 440 Hz = 9.21M, right 880 Hz = 9.23M.
- Center/Sub: 1 kHz center = left 8.52M; 60 Hz LFE = right 8.35M;
  crosstalk about -70 dB.

The numbers are loopback analysis magnitudes for the driven channel, not
absolute levels; compare each with the opposite channel and with the
other pair. The per-channel checks used the AE-9 rear RCA input
(`hw:AE9,3`), one ZxR output pair at a time.

Bass redirection, crossover, per-speaker level/distance/polarity and
full-range speaker controls are implemented for the Speakers output. They
use the same DSP module `0x96` requests as upstream `patch_ca0132` for the
ZxR (`QUIRK_ZXR`):

| Control | Request | Value |
| --- | --- | --- |
| `Speaker Level Front L/R, Center, Sub, Rear L/R Volume` | `0x21`..`0x26` | dB as IEEE-754 float, -12..+12 |
| `Speaker Distance Front L/R, Center, Sub, Rear L/R` | `0x31`..`0x36` | seconds as float, 0..500 cm |
| `Speaker Polarity Invert Front L/R, Center, Sub, Rear L/R Switch` | `0x29`..`0x2e` | 1.0 inverted, 0 normal; Speakers only, inside the mute |
| `Bass Redirect Switch` | `0x15` | 1.0 on, 0 off |
| `Bass Redirect Crossover` | `0x16` | Hz as float, 10..1000 |
| `Bass Redirect Sub Boost Switch` | `0x1e` | 1.0 on, 0 off; only with redirect on and an LFE layout |
| `Full-Range Front Speakers` | `0x1a` | 0.0 full range, 1.0 redirect |
| `Full-Range Rear Speakers` | `0x1b`/`0x1c` | 0.0 full range, 1.0 redirect |
| `Speaker EQ Switch` | `0x1f` | 0 bypass (boot), 1.0 enable; `0x8f/0x01` stays 0 |

`Speaker Level` is -12..+12 dB in 1 dB steps and **verified on the card**
at `5c8acb8`. The ZxR DSP wants the **dB number as an IEEE-754 float**,
the CA0132 convention (`float_vol_db_lookup`), not a linear gain:
`0x21`..`0x26` receive -12.0..+12.0 directly. A linear `10^(dB/20)`
mapping is wrong; it made +12 dB only about +3 dB and -12 dB about 0 dB.
Keep the ALSA control's dB TLV and send the dB number.

Measured through the ZxR front RCA loop into the DBpro line-in, Speakers
5.1, Master -18 dB, 1 kHz front-only six-channel file:

| Setting | FL level | Relative |
| --- | ---: | ---: |
| -12 dB | -51.76 dBFS | -12.00 dB |
| 0 dB | -39.76 dBFS | 0.00 dB |
| +12 dB | -27.76 dBFS | +12.00 dB |

Use `--` before a negative value: `amixer -c ZxR sset 'Speaker Level
Front L' -- -12dB`. Without it, `amixer` reads `-12dB` as an option and
leaves the previous value set. The DSP command queue can fill if a level
is swept too fast; the write then fails and the mixer can keep the
requested value. Stop the sweep and reload the driver to clear the queue
before retrying.

`Speaker Distance` is 0..500 cm in 1 cm steps, sent as
`distance / 34.029` ms plus the upstream base delay. Upstream's ZxR
default (`zxr_default_delay_values`) is 220 us on Center, Sub and both
Rear channels, so 0 cm is sent as that base delay for those four and as
0 us for the front pair.

`Bass Redirect Crossover` defaults to 90 Hz (upstream's ZxR default).
`Bass Redirect Switch` is forced off in 2.0 and 4.0, which have no LFE
channel. It only moves bass from pairs whose `Full-Range ... Speakers`
switch is off: upstream stores 0.0 for full range and 1.0 for redirect,
and the center/LFE pair follows the rear pair. Both full-range switches
default on, as upstream; turn them off to send that pair's bass to the
sub. In 2.0 and 4.0 the full-range requests are not sent at all
(upstream returns early there), so the switches only affect layouts with
an LFE channel.

`Bass Redirect Sub Boost Switch` is Windows' Bass Management "Subwoofer
Gain" checkbox (`0x96/0x1e` 0/1.0). It is stored on every route but only
written together with the redirect block, so it needs Speakers, an LFE
layout and `Bass Redirect Switch` on to reach the DSP. It defaults off.
As upstream notes, X-Bass (`FX Bass`) should be off while bass redirection
is in use.

`Speaker EQ Switch` exposes only the proven `0x96/0x1f` bypass bit: off
(the boot state) sends 0, on sends 1.0. `0x8f/0x01` stays 0. The Windows
"Fine-tuned for" Headphones/Built-in/External curves were not present in
the extracted Windows data, so there is deliberately no preset control;
enabling the switch may be inaudible or apply a firmware default.

The six `Speaker Polarity Invert ... Switch` controls invert one speaker
each through `0x96/0x29`..`0x2e` in the order Front L, Front R, Center,
Sub, Rear L, Rear R. The request positions are proven by the Windows
playback table, the SpeakerCalibrator parameter IDs (inverts 9..14) and
the panel's own parameter names. The payload, 0.0 normal / 1.0 inverted,
is a derived decode and still needs one Windows SCP trace; the
evidence-backed default is therefore normal (off). The six values are
stored on every output and sent with the speaker block only on Speakers,
after the levels and before the delays, inside the `0x96/0x3a` mute.

CenterEQ (`0x96/0x20`, the Windows "Front Center Channel Position"
Above/Below setting) is **not** exposed. The command is known, but the
value encoding is not decoded, so there is no guessed enum and the driver
never writes `0x96/0x20`.

At codec init the driver also reads PMR1 `0x18b030` and sets bit 4
(PDSNS), preserving every other bit; bit 3 (SNSP) is left alone because
the ZxR INF sets `PMR1_PDSNS=1` and not `PMR1_SNSP`. This matches the
decoded Windows boot read-modify-write and does not copy the AE-9's
`0x27`. The transition is logged once as
`ZxR: PMR1 0x18b030 <old> -> <new> (PDSNS)`.

The speaker-tuning controls (levels, distances, polarity, redirect,
crossover, full-range, sub boost) keep their values on every output, but
only the Speakers output sends them to the DSP, inside the `0x96/0x3a`
mute, and unmutes last. Headphones and Direct Stereo get no speaker-tuning writes;
switching back to Speakers sends the saved block. `Speaker EQ Switch`
does reach both processed outputs. A `Speaker Config`
change re-sends the block too. The 5.1 route itself (page-split BDL,
stream `0x14` at two channels, pins `0x0b`/`0x10`/`0x11`, DACs
`0x02`/`0x03`/`0x04`) is untouched.

The distance, Bass Redirect, crossover and Full-Range controls were
measured on 2026-12-04 through the front RCA loop into the DBpro RCA
input. At 48 kHz with a 1 ms click train, Front L distance 100 cm and
500 cm delayed the left channel by +2.937 ms and +14.687 ms (expected
2.939/14.693 ms, scale 1.000), and the reversed 0/100 cm case gave
-2.938 ms. At 80 Hz, Bass Redirect on with crossover 90 Hz dropped the
front path 4.15 dB; crossover 60/90/200 Hz gave 1.19/4.15/16.02 dB. With
redirect on, turning Full-Range Front off dropped the front 4.15 dB;
with redirect off it changed by 0.00 dB. Toggling Full-Range Rear did
not change the front path. The C/Sub and Rear jacks were not looped, so
the sub output and the 220 µs Center/Sub/Rear base delay are not
measured. On the card, verify the remaining jacks with low volumes
first:

- `Bass Redirect Switch` with the Sub jack on Center/Sub (`0x10`) and
  `Full-Range Front/Rear Speakers` off: low-frequency content moves from
  the front RCA pair and Rear jack to the sub; turning it off returns it.
- `Bass Redirect Crossover` sweeps: the frequency where bass leaves the
  main pair should follow the slider.
- Each `Speaker Level` slider changes only that jack: front RCA L/R,
  Center and Sub on Center/Sub, Rear L/R on the Rear jack. Front L/R is
  verified at -12/0/+12 dB; Center, Sub and Rear still need the same
  per-jack check.
- Each `Speaker Distance` changes arrival time in the expected direction
  (measure with a loopback or a microphone); the front pair starts at
  0 us and the other four at the 220 us upstream base.
- `Full-Range` on/off changes bass routing on the front or rear pair.
- No pop, click, stuck mute or DMA stop on any change, including live
  changes during a six-channel stream and after suspend/resume.

The channel-to-jack map has now been checked: FL/FR on the front RCA
pair, FC/LFE on Center/Sub, and RL/RR on the Rear jack.
`speaker-test -D hw:ZxR,0 -c 6` remains the quick repeatable check. The
measurements above are from the 48 kHz six-channel run; 44.1, 88.2 and
96 kHz still need the same per-channel run.

### Direct Stereo

Direct Stereo no longer needs a second PCM. Select `Direct Stereo` with
the ALSA `Output Select` control (alsamixer) and keep playing on
`hw:CARD=ZxR,DEV=0`; the driver binds the Direct converter `0x06`
instead of the processed DAC `0x02`. The desktop can therefore keep one
ZxR sink and let the SBC GUI change `Output Select` underneath it. A
Direct stream must be stereo: a 6-channel prepare on PCM 0 fails with
`-EINVAL` without touching the running route. The output change itself
requires the playback stream to prepare again, so a running PCM 0 stream
is stopped (XRUN) and restarts on the new route. Explicitly ALSA-linked
streams can also be stopped by the transition.

Direct Stereo has no separate PipeWire output: the `analog-stereo`
profile stays on PCM 0 and `Output Select` changes the route underneath
it. Stop playback before changing `Output Select`. Start at a low speaker
volume for the first test. The analog-stereo profile uses the hardware
Master volume and offers the Headphones and Speakers ports; the Direct
converter has no hardware volume, so a raw Direct stream needs a software
level. `Master Playback Switch` mutes the processed outputs' DACs, and it
also parks the Direct analog pin, so it silences Direct as well (review
finding 2); only the hardware volume itself does not reach the Direct
converter.

Direct Stereo uses converter `0x06` and bypasses SBX and EQ. Their
controls retain the requested settings for the next processed playback.
Returning to Speakers restores the saved SBX and EQ settings
independently, including an EQ preset with SBX off. The analog-stereo
profile includes the microphone. The profile with What U Hear also
includes loopback when PCM 2 is available. The loopback signal during
Direct playback needs hardware validation.

**Direct follows the selected output.** Direct Stereo is a mode, not a
third output. Selecting it from Headphones routes converter `0x06` to the
ACM headphone relay (GPIO 2/3/5 low/high/high, DAC2PORT `0x21`, pin
`0x10` with `OUT_EN|HP_EN`); selecting it from Speakers keeps the front
RCA (DAC2PORT `0x24`, pin `0x0b`). The choice is made at the transition
and kept until the next one, so leaving Direct returns to the same
Headphones or Speakers route. Entering Direct from the same working output
does not re-drive the relay, DAC2PORT or 600 Ohm state; leaving it back to
the same output does not touch them either. A cross-output Direct move, or
a Direct entry after the previous output did not come up, re-drives them
(review finding 3). Measured on the card: Headphones→Direct
left pin `0x10` at `0xc0` and pin `0x0b` at `0x00`, with the tone heard
on the ACM; Speakers→Direct left pin `0x0b` at `0x40` and pin `0x10` at
`0x00`, and the front RCA loop measured 1 kHz at 73.7M. A Direct stream
is line level and the hardware Master may not apply to converter `0x06`,
so turn the ACM knob down before the first test.

While Direct is selected, `Direct Output` chooses its analog pin:
`Headphones` (ACM relay, pin `0x10`) or `Speakers` (front RCA, pin `0x0b`).
It changes the relay and pin without touching `Output Select` or the Direct
DMA stream, so the SBC's Speakers/Headphones radios stay usable inside
Direct. Leaving Direct still returns to the output selected before it.
Outside Direct the enum is stored so an `alsactl` restore succeeds, but it
does not drive a pin; the next Direct entry re-decides the pin from the
output selected before Direct (review finding 7).

Leaving Direct stops any stream the app still holds, whatever its rate.
Above 96 kHz the Direct route is torn down and the stream is left in XRUN
before the 192→96 kHz clock change, so an app can recover by reopening (or
renegotiating) at 96 kHz and playback continues on the selected processed
output. `Output Select` reports the new output as soon as the switch
completes. If the switch itself fails, the driver mutes and restores the
previous output and relay. This matches Windows, which restarts the audio
engine when the endpoint format changes; there is no separate module
parameter and no `-EBUSY` refusal.

The Direct 96↔192 kHz clock switch no longer sends a GPIO reset pulse.
An earlier `zxr_direct_clock()` drove GPIO pins 5, 2 and 3 low and pin 0
low then high around the change. No capture backs that sequence, and pin
0 is a live board line, so the driver could toggle an undocumented output
with unknown side effects. The converter rate and clock source are still
written, and the INF's 192KSR range-select pin 4 is driven (`0x104` at
192 kHz, `0x004` at 96 kHz); that pin write is taken from the INF and has
not been A/B'd on the card. Without the reset pulse, a Direct 96↔192 kHz
run measured 2038 ms with a 1 kHz loopback magnitude of about 70M, so the
reset was not needed.

For raw ALSA use, `hw:CARD=ZxR,DEV=1` remains a Direct-only interface:
select `Direct Stereo` with `Output Select` and open device 1. The raw
Direct PCM is at line level. Reduce the analog speaker volume or use a
software volume control before playing. Only one playback PCM can open
at a time because they share the DMA descriptor. Use Speakers or
Headphones with PCM 0. Select the matching output before preparing a raw
stream. An inactive PCM 1 accepts format probing for PipeWire and
rejects playback until Direct Stereo is selected and prepared.

To check the HDA format while analog audio is playing, read the diagnostic
file for the card's PCI address (replace `0000:06:00.0` as needed):

```sh
sudo cat /sys/kernel/debug/0000:06:00.0/playback_stream_format
```

`prepared_format` is the format chosen by the driver. `converter_format`
is the reply to `GET_STREAM_FORMAT` from the converter bound to playback
(`nid=0x06` in Direct Stereo, `nid=0x02` in other analog modes). For
stereo 24-bit audio at 96 kHz, expect `0x0831` for both. The file requires
debugfs and returns `ENODATA` when no analog stream is prepared.

### Debugging pins, ADCs and verbs (read-only)

The same directory has a read-only `state` file and a `cmd` file that only
sends read verbs or reads a BAR register. Neither can write a codec or a
register, so they are safe to use while audio plays:

```sh
D=/sys/kernel/debug/0000:06:00.0
sudo cat $D/state
echo 'params 2 0x08 0x0a'  | sudo tee $D/cmd   # ADC 0x08 supported rates
sudo cat $D/cmd
echo 'r 2 0x08 0xf05 0'    | sudo tee $D/cmd   # ADC power state
echo 'r 2 0x0e 0xf09 0'    | sudo tee $D/cmd   # optical-in pin sense
echo 'verb 20ef0900'       | sudo tee $D/cmd   # same read, raw verb
echo 'r0 0x40'             | sudo tee $D/cmd   # BAR0 register read
echo 'r2 0x8fc'            | sudo tee $D/cmd   # BAR2 register read
```

`cmd` accepts `verb <hex32>` (one raw HDA verb with CAD and NID included;
`20ef0900` is CAD 2, NID `0x0e`, verb `0xf09`, payload 0),
`r <cad> <nid> <verb> [payload]`, `params <cad> <nid> <param>`, and
`r0 <off>` / `r2 <off>` for a BAR0/BAR2 register read. CAD is limited
to 1 (the CA0132) and 2 (the DBpro), NID to `0x00`..`0xff`, and the verb to
a GET/parameter: a write verb (`SET_*`, vendor write) is rejected with
`EINVAL`. The response is kept for the next read of `cmd`.

`state` prints the driver's codec masks and output/stream settings, the HDA
stream descriptors (playback, mic, What U Hear, optical out, optical/line
in when their descriptors exist), and for each codec pin/converter its
power state, pin control, stream format, converter binding and pin sense.
An absent or sleeping DBpro is reported once as `no response`, and the
`DBpro:` line shows the wake/gone/hotplug counters. The first lines give
the quick summary, for example:

```text
state: codec mask 0x6, output speakers, pb fmt 0x0831 nid 0x02, ...
DBpro: wakes 1, gone/failed 0, hotplug 0, optical-in ok, line-in ok
```

It needs debugfs and root; the `cmd` file is mode 0600, `state` 0400.

### DBpro optical playback

The DBpro output is exposed as `hw:ZxR,4` when the daughterboard and its
playback descriptor are detected. The driver wakes and configures the
optical path when a stream is prepared. Select
**Analog Stereo Duplex + Optical Out** in the desktop sound settings
to expose the **Optical Out** sink alongside the analog output.
The profile with microphone only is also available if PCM 2 is absent.

The receiver sets the listening level. The optical PCM sends stereo
audio directly and supports Dolby Digital (AC-3) and DTS passthrough.
The passthrough path was verified on the card with the DBpro optical
loopback: PCM 4 played a 1 kHz PCM tone; PCM 5 carried the AC-3 and DTS
files and the optical input (PCM 3) captured a non-silent, full-scale
IEC 61937 stream with silent gaps. PCM 4's `IEC958 Playback Default`
stayed audio (`AES0=0x04`, non-audio bit clear) before and after both
runs, and PCM 4 played a normal tone again afterwards. The loopback
proves the bitstream reaches the optical output; the receiver's
Dolby/DTS indicator still needs a separate check.

To send a compatible track to an optical receiver:

```sh
ae9-optical-passthrough movie.mkv hw:ZxR,4
```

The tool temporarily suspends the optical sink and opens `hw:ZxR,5` for
the encoded stream. PCM 4 and PCM 5 share one DMA descriptor and can only
be opened one at a time. The driver selects non-audio for PCM 5 without
changing the IEC958 default for PCM 4. Use the script and kernel module
from the same revision. An application using PCM 4 directly with the
IEC958 control must still set the stream type before preparing the stream.

Sound Blaster Command's Encoder page is card-aware since the ZxR SBC
patch: it captures What U Hear (PCM 2, stereo) and sends AC-3/DTS **2.0**
to PCM 5, leaving PCM 4's IEC958 state alone. It is not a 5.1 encoder:
SBC still uses the stereo What U Hear mapping, so 5.1 is supported there
only as a pre-encoded AC-3/DTS file passed through on PCM 5. The driver
also exposes the 6-channel What U Hear above for other encoders. True
Dolby Digital Live/DTS Connect inside the ZxR DSP is not implemented and
is not feasible from the public CA0132 information. The SBC Digital tab's
Passthrough indicator reads PCM 4 and can stay Off during a real PCM 5
stream; use the Encoder page or the passthrough script as the status.

For a 5.1 software encode from the six-channel What U Hear, use
`zxr-ddl-bridge` (installed by `dkms-install.sh` as
`/usr/local/bin/zxr-ddl-bridge`; the source tree copy is
`scripts/z/zxr/zxr-ddl-bridge.sh`). It captures PCM 2 (6 ch S32 48 kHz, Windows order
FL FR FC LFE RL RR), encodes with the system FFmpeg AC-3 or DTS encoder, and
writes the IEC 61937 bitstream to PCM 5. It is a user-space bridge, not
Creative's licensed Dolby Digital Live/DTS Connect, and has no Dolby/DTS
certification; it bundles no codec. See
[`docs/zxr-v2/ddl-bridge.md`](zxr-v2/ddl-bridge.md) for the signal path,
licensing note, latency numbers and live test.

### DBpro optical and RCA input

The DBpro's two recording inputs are implemented as separate capture-only
PCMs on the ZxR. ALSA registers them as **ZxR Optical
In** (`hw:CARD=ZxR,DEV=3`) and **Sound Blaster ZxR DBpro Rear RCA In**
(`hw:CARD=ZxR,DEV=6`):

| Input | Cable / connector | ALSA device | Converter |
| --- | --- | --- | --- |
| Optical In | TOSLINK in on the DBpro | `hw:CARD=ZxR,DEV=3` | codec 2 ADC `0x09`, pin `0x0e` |
| Line In | RCA L/R line-in on the DBpro | `hw:CARD=ZxR,DEV=6` | codec 2 ADC `0x08`, pin `0x11` |

Both are stereo, 24 valid bits in an `S32_LE` container, and accept
44.1, 48, 88.2 and 96 kHz. The converter is not a 48 kHz-only part: the
ZxR DBpro's ADC `0x08` rate list (`AC_PAR_PCM`, param `0x0a`) reads
`0x000a05e4`, which decodes to 16/44.1/48/88.2/96/192 kHz and 16/24-bit.
The AE-9's codec-2 ADC `0x09` reads `0x000a05f0` (the same set plus
32 kHz), and the DBpro uses the same CA0132 ADC pair. The DBpro optical
link is specified to 96 kHz, so 192 kHz is deliberately not advertised.
48 kHz remains the Windows endpoint default (`ctHda.inf` `EPConfig`);
apps that do not request another rate are unchanged. A stream prepare
confirms the DBpro, wakes its function group and the converter, selects
the input pin, enables that pin, and writes the ALSA rate into the HDA
stream format and the converter's `SET_STREAM_FORMAT`. There is no DSP
resampler or clock change on this codec-2 capture path. The PCMs
themselves are registered only when the board was present at probe
(`STATESTS` bit 2;
a merely asleep DBpro still sets it). That gate matters: registering them
unconditionally let WirePlumber probe PCM 3/6 on a ZxR without a DBpro,
open them, fail `prepare` with `-ENODEV`, and then send two commands to
the absent codec on close, each a ~100 ms timeout that can eventually
mark the card as not answering. If the DBpro was asleep after
probe/resume it is woken and re-identified. If it is gone, prepare
returns `-ENODEV` (and `state` reports `no response`) rather than hanging
on the codec address. A DBpro that is first connected after the driver
probed a card without one needs a reload to register PCM 3/6; a DBpro
that was present but asleep does not. The `DBpro:` wake/gone/hotplug
counters in `state` record what happened. The DBpro RCA input has **no usable capture
gain**. ADC 0x08's input-amp register accepts 0..23 (`AC_PAR_AMP_IN_CAP`
`0x00031700`: offset 0, 23 steps of 0.75 dB) and `GET_AMP` reads back
exactly what is written, but the captured level is bit-identical at every
step: the amp is not in the RCA audio path. Pin `0x11` has no amp
(widget caps `0x400589`, amp caps `0x0`) and the converter's only
connection is `[0x11]`, so there is no other gain element to program.
The one real control is `Rear RCA In Mute Switch`, which gates pin `0x11`'s
input enable (`SET_PIN_WIDGET_CONTROL` `0x24` unmuted, `0x00` muted).
It was measured working on the card. There is deliberately no volume
control: the earlier `Line In Capture Volume` was removed after hardware
proved it inert. The control is mute-only, with no gain.
`amixer -c ZxR scontrols` abbreviates this single switch to
`Rear RCA In Mute`; `amixer contents` and
`amixer cget name='Rear RCA In Mute Switch'` show the full name. It does not
affect the optical input (ADC `0x09`) or the main card's microphone
(ADC `0x07`). The RCA input is the pair on the DBpro, not the main card's
microphone jack. The line-in needs input descriptor 3 (`BAR0+0xe0`), so
the
controller must report four input descriptors; with only three, `hw:ZxR,6`
is not registered and the optical input still uses descriptor 1
(`BAR0+0xa0`). Optical input with no TOSLINK signal records silence and
restarts when a signal arrives, as the AE-9 optical input does.

The optical input was verified on 2026-12-05 with a TOSLINK loopback from
the DBpro optical output (`hw:ZxR,4`) to its optical input
(`hw:ZxR,3`): a 1 kHz tone measured magnitude 140M with peak 0.195 on both
channels. The DBpro RCA line-in captured the front RCA loop
(`hw:ZxR,0` → `hw:ZxR,6`) at -23.4 dBFS, and `Rear RCA In Mute Switch`
dropped and restored it; connecting an external line-level source is
still the best final check.

To validate the line input and the remaining cases:

- Repeat the optical loopback at 44.1, 48, 88.2 and 96 kHz (drive
  `hw:ZxR,4` at the same rate): check stereo, pitch, left/right identity
  and dropouts, and that capture returns silence and recovers when the
  source stops and starts. `tests/zxr-v8-dbpro-rates.sh` automates the
  rate and busy/source guards.
- Connect a line-level source to the DBpro RCA L/R input and record
  `hw:ZxR,6` at 44.1, 48, 88.2 and 96 kHz; check left/right identity,
  level and clipping.
- With the DBpro absent at probe, PCM 3/6 are not registered and the log
  says so; the other ZxR PCMs keep working. A DBpro that is present but
  asleep still gets its PCMs and is woken at prepare.
- On a controller with only three input descriptors, device 6 must be
  omitted with a log line, while device 3 still works.
- Run the microphone, What U Hear, optical/line capture and playback
  together, or confirm a clean `-EBUSY` when the controller has too few
  streams.
- Close and reopen each capture device, then repeat after suspend/resume.

### Microphone

`Mic Gain Capture Volume` adjusts both input pin channels together in
10 dB steps up to +30 dB. `Capture Volume` adjusts the ADC and DSP together in 1 dB
steps from -90 to +9 dB. `Capture Switch` mutes both ADC channels.
The driver reapplies these settings after resume. PipeWire may use
`Capture Volume` for its input slider.

If the codec's audio function group reaches D0 while a microphone widget
remains asleep, the driver starts the headphones and registers the PCMs.
It retries the microphone setup at capture preparation. If the mic is
still unavailable, the headphone-only PipeWire profile remains available.

Select the ZxR in alsamixer and open the capture controls (F4), or show
all controls with F5. `Enable InFX` selects the voice processor. Each
optional effect starts off, so the master alone gives an InFX baseline.

| Control | Setting |
| --- | --- |
| Noise Reduction | Switch and level from 0 to 100, default 10 |
| Acoustic Echo Cancellation | Switch, experimental on the ZxR |
| Mic Smart Volume | Switch and level from 0 to 100, default 74 |
| Voice Focus | Switch and width from 20 to 180 degrees, default 20 |
| Voice Morphing | Independent switch and voice preset, default Neutral |
| Mic EQ | Switch and eight bands, -12.0 to +12.0 dB in 0.1 dB steps, default off/flat |

Voice Morphing can select the voice route with `Enable InFX` off. Its
18 presets are selected through `Voice Morphing Preset` and use the
driver's existing Sound Blaster Command data. The
Neutral coefficients match the ZxR Windows capture. Voice Focus selects
the two-channel voice route observed on the ZxR, with the same host PCM
format. The
[ZxR Sound Blaster Command recording screen](https://support.creative.com/kb/ShowArticle.aspx?sid=200404)
shows these five effect groups.

The 8-band `Mic EQ` uses the Windows command map recovered in wave 5:
`0x95/0x13` enables it and `0x95/0x14..0x1b` carry the eight band gains as
float dB. It is part of the voice processor, so it applies only with
`Enable InFX` on and, like the other effects, takes effect at the next
capture prepare. The command map does not carry the slider limits; the
recovered Windows preset curves span -5 to +12 dB, so the control covers
-12.0 to +12.0 dB in 0.1 dB steps (the same scale as the playback EQ).
The centre-frequency (`0x95/0x1c..0x23`) and width (`0x95/0x24..0x2b`)
groups are only deduced and have no documented range, so the driver
leaves them at the firmware defaults and writes no guessed value.

Settings chosen while capture is idle take effect at the next capture
prepare. A prepared capture applies changes immediately. Route changes
detach and reattach the ADC, including a Focus switch. Noise Reduction
and its level can be compared live with the route left in place. Suspend
preserves the settings and the next capture prepare applies them again.
The mixer shows the requested settings. A saved switch can still show
on if the DSP could not apply the setting during capture prepare.
After a failed route change, repeat the setting or reopen capture. A new
capture cannot start with an unconfirmed route.

For a Noise Reduction comparison, keep `Enable InFX` on and the other
effects off. Compare Noise Reduction off and on at a fixed mic boost and
capture volume. Check echo cancellation separately. The native CA0132
driver hides it on PCI MMIO cards and the ZxR setting needs hardware
validation.

A hardware `Mic Monitor Playback Switch` is implemented on the ZxR,
off by default like the AE-9. It mixes the captured
microphone into the selected Headphones or Speakers output inside the
DSP, with no capture client and no host round trip. It uses the ZxR's two
internal mic-to-output loopbacks (`0x37` requests `0x08` and `0x10`),
cleared to 0 to enable and set to 1.0 to disable. Direct Stereo bypasses
the DSP, so the switch can stay stored on while the monitor is silent
until a processed output is selected again. The switch was heard working
on the headphones. `Mic Monitor Playback Volume` (0..100, default 100)
scales that loopback word: 100 sends the proven 0 (full mix), 0 sends the
same 1.0 as the switch off, and intermediate values are a linear driver
scale because the Windows "Mic Monitoring Volume" slider is an endpoint
volume, not a DSP request. The switch still gates every value. The full matrix below has not been run end to end:

- both microphone jacks (ACM 3.5 mm/1/4" and rear 1/4") into both
  outputs (ACM headphones and front RCA Speakers);
- with no capture client, and again with `arecord` running, including
  after the capture closes;
- output changes Headphones -> Speakers -> Direct Stereo -> Headphones;
- InFX and Noise Reduction while monitoring, suspend/resume, feedback at
  normal levels, and clicks or a stuck route when toggling.

Until that is validated, for a live mic return on PipeWire, run
`wpctl status -n` to find the ZxR microphone source and headphone
sink. Substitute their node names in the command below. These example
names use a ZxR at PCI address `06:00.0`. Start with the headphone knob
low. Stop the return with Ctrl-C.

```sh
pw-loopback -C alsa_input.pci-0000_06_00.0.stereo-fallback \
            -P alsa_output.pci-0000_06_00.0.stereo-fallback \
            --capture-props='node.dont-fallback=true' \
            --playback-props='node.dont-fallback=true'
```

PipeWire carries the microphone signal to the selected output for as
long as the command runs. Use the microphone source here, since feeding
What U Hear into the same output creates a feedback loop.

## What U Hear

What U Hear is the main codec's speaker mix exposed as a separate ALSA
capture device, `hw:CARD=ZxR,DEV=2`. It records at 48 kHz with 24
significant bits in an `S32_LE` container and accepts two channel counts:

* **2 channels** (the stereo profiles): the existing stereo loopback,
  `arecord -D hw:ZxR,2 -c 2 -r 48000 -f S32_LE`.
* **6 channels** (5.1): the DSP's six-channel speaker mix in Windows'
  order **FL FR FC LFE RL RR**, the format Windows reconfigures this
  endpoint to for its software encoder. The 5.1 output profile exposes it
  as "What U Hear 5.1"; `arecord -D hw:ZxR,2 -c 6 -r 48000 -f S32_LE`
  works in any profile. Six channels use the same 256 B..4 KiB period range
  as stereo; the BDL page split handles the 12/24-byte frames.

The 6-channel tap is the DSP's real speaker mix, not a software upmix:
Windows runs no capture APO on this board (the INF's `CaptureAPO.AddReg`
is a dummy), and the same What U Hear ADC/connection (`0x0a`) records six
level-exact channels on the shared AE-9 path. The full 5.1 content is
present when `Speaker Config` is `5.1` (a running 6-channel PCM 0 stream
selects it after about 1.5 s); with a 2.0/2.1 layout the rear/centre
channels carry whatever the DSP's surround processing produces. The
"Capture Channel Map" control carries the Windows order when PipeWire or
`alsactl` sets it. The PCM has its own input descriptor, DMA buffer and
converter; the ACM playback and microphone endpoints remain on device 0.

For desktop exposure, run `sudo scripts/dkms-install.sh` with the ZxR
installed. It detects the card (PCI `1102:0012`, subsystem `1102:0033`;
the PCI address is only reported) and installs the persistent boot wiring:
`/etc/modprobe.d/ae0-zxr-override.conf` (the `snd_hda_intel` hand-over and the
`snd_hda_intel` fallback), `/etc/udev/rules.d/00-zxr-override.rules`,
`/etc/udev/rules.d/89-zxr-pipewire.rules`, the profile set and path
(`config/z/zxr/creative-zxr.conf`, `config/z/zxr/creative-zxr-output.conf`) and the
dracut omit. `--dry-run` prints the exact writes, `--check` verifies them
and the firmware (exiting non-zero if one is missing or wrong), and
`--remove` removes only what it installed; the
persistent recipe replaces the manual copies. The manual fallback is to
stage `config/z/zxr/creative-zxr.conf` in
`/usr/share/alsa-card-profile/mixer/profile-sets/`,
`config/z/zxr/creative-zxr-output.conf` in
`/usr/share/alsa-card-profile/mixer/paths/`, and
`config/z/zxr/89-zxr-pipewire.rules` in `/etc/udev/rules.d/` before booting the
ZxR kit. The script is the supported path for the override and modprobe
files; for a hand copy, take their exact content from `--dry-run`. The
profile uses the ZxR-specific `creative-zxr-output` path,
which maps Master but deliberately leaves `Output Select` to the driver
and SbAe9-SBC. The generic `analog-output` path contains an `Output
Select` element with a Speakers option, and ACP would rewrite the ZxR's
control to Speakers on every profile switch (moving a Direct/Headphones
stream to the front RCA). The old `creative-zxr-direct.conf` path is gone. The rule matches the
standalone driver only. PipeWire exposes one **Analog Output** port;
choose Headphones or Speakers with `Output Select` (the SBC output
selector), not with the port.
On the desktop the DBpro endpoints are **Sound Blaster ZxR DBpro Optical
In**, **Sound Blaster ZxR DBpro Optical Out** and **Sound Blaster ZxR
DBpro Rear RCA In** (the profile description is prefixed with the card
name).
The **Analog Stereo Duplex + What U Hear** profile exposes the mic and
the loopback as separate sources, and the mic-only duplex profile is
available as a fallback. The persistent recipe above is the supported
path; the one-shot early addon is **historical** and no longer works (see
[Historical: early initramfs addon](#historical-early-initramfs-addon)).

If the udev rule is already installed, the profile and its mixer paths
can also be installed in the corresponding
`~/.config/alsa-card-profile/mixer/` subdirectories. Restart the user
WirePlumber service to apply the updated files in an active session.
After installing or changing the profile set itself, restart PipeWire as
well (`systemctl --user restart pipewire pipewire-pulse wireplumber`);
WirePlumber alone keeps the card's old profile list until the card is
re-created. With the profile loaded, the ZxR exposes the 5.1 output and
`hw:ZxR,0` opens six channels for it.

For WirePlumber 0.5, install `config/ae/ae9/50-ae9-safe-volume.conf` in
`/etc/wireplumber/wireplumber.conf.d/` when setting up the ZxR from source.
It starts new output routes at -36 dB. WirePlumber 0.4 uses
`config/ae/ae9/51-ae9-safe-volume.lua` in `/etc/wireplumber/main.lua.d/` for the
same default on all new output routes. WirePlumber can still restore a
previously saved volume.

After the first successful start, save the mixer state with
`sudo alsactl store` (the installer prints this step too). The persistent
wiring needs `/lib/firmware/ctefx.bin`, the
ZxR image (655436 bytes, SHA-256 `dcf71cab…`). It is not the AE-9's
`/lib/firmware/creative-ae9/ctefx-desktop.bin` (`90ba1de2…`): the two have
the same size but different contents. `dkms-install.sh --check` fails if
`ctefx.bin` is missing, the wrong size, or the AE-9 image.

### Historical: early initramfs addon

Earlier versions described a one-shot initramfs-tools addon built by
`scripts/z/zxr/zxr-initramfs-addon.sh`. It prepended an early ZxR probe
ahead of udev in the init-top order and was opted in with
`zxr_acm=<PCI address>` on the kernel command line. Its helper
(`scripts/zxr-early-probe.sh`, later moved under `scripts/z/zxr/`) and the
`zxr` module parameter it used were removed in the refactor, together with
`zxr_d0_wait`. The addon script is kept as a record and now refuses to
build; do not add `zxr_acm=` to the command line. Use the persistent
udev/modprobe recipe above instead.

The module accepts PCI device `1102:0012` with subsystem
`1102:0010` or `1102:0033`, and requires the main HDA codec
subsystem ID `0x11020033` before programming ZxR-specific registers.
An AE-9 and an enabled AE-7 can bind independently.

Verify the driver at the chosen PCI address with `lspci -nnk`, then
check the boot log for the ZxR codec, DSP ready marker and PCM
registration. PipeWire should expose a playback and capture endpoint.
At low volume, verify left and right independently on the ACM, verify
the microphone level with speech, and check simultaneous playback and
capture. Boot the ordinary entry again to return to the native driver.

## Testing

`tests/zxr-testsuite.sh` is the repeatable check used on this machine;
the other scripts in `tests/` cover the 5.1 channels, speaker tuning,
loopback measurements, line-in mute and mic monitor. They address the
card only by the ALSA id `ZxR`, never by card number, so an AE-9 in the
same machine is not touched. It generates
its own WAVs and checks playback on device 0 at 44.1, 48, 88.2, 96 and
192 kHz in `S16_LE` and `S32_LE`, Direct Stereo on device 0 with
`Output Select` = Direct Stereo (and on the raw device 1) at 44.1, 48,
96 and 192 kHz, the mixer controls, microphone and What U Hear capture,
and optical playback when present. It never raises Master above 30% and
restores the controls it changes. The full run on 2026-12-04 passed
43/43; the suite was then extended with the Direct 96↔192 kHz switch and
the line-in mute. `--dry-run`, `--keep` and `--verbose` are available.
`tests/zxr-v8-master.sh` checks the Master Playback switch contract, that
it was registered after the existing mixer IDs, and that muting leaves the
stored volume unchanged; it restores both controls on exit. The Direct
mute needs a Direct stream and a listening check, so the script records it
as SKIP with that reason (review finding 2).

Objective loopback measurements use the ZxR front RCA output into the
AE-9 rear RCA input, `hw:AE9,3`. Play a tone or sweep on a ZxR PCM,
record the AE-9 input, and compare the channels and levels. This is how
the about -90 dB left/right crosstalk, the 125 Hz +12 dB EQ result and
the 5.1 channel measurements were taken. Start with the ZxR and AE-9
levels low.

### AE-9 RCA output (Head Unit Output)

The AE-9's bracket RCA output (the `Head Unit Output` Speakers path) is
one analog loopback source, for example into the ZxR DBpro RCA input. It
is gated by ES9038 DAC register `48/1d` bit 7: `0x40` unmuted, `0x80`
muted about 41 dB. `Head Unit Output` is asynchronous, so a Direct Mode
stream that starts during a Speakers/Headphones switch can still write
the RCA mute for the old output.

This fork briefly verified the unmute with an extra `48/1d` read-back
(commit `4a87933`). That was reverted: Windows never reads `48/1d`, and
the upstream maintainer is fixing the race write-only (the DAC list
always sends the current output's value, with a capped resend when a
write is refused). Until that lands, treat a silent AE-9 RCA after a
switch as this known race, not as a broken ZxR input: toggle the output
to `Headphones` and back to `Speakers`, then retry the loopback.

`tests/zxr-loopback.py` automates a ZxR output into an AE-9
capture and reports Goertzel magnitudes. Its default capture is the AE-9
ACM microphone input (`hw:AE9,0`); the rear RCA input (`hw:AE9,3`) gives
a line-level stereo capture for the speaker outputs. Use the same TOSLINK
cable for the DBpro optical loopback, `hw:ZxR,4` out to `hw:ZxR,3` in.
