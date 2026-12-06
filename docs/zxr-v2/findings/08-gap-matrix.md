# 08 — Linux parity gap matrix (ZxR v2, wave 1)

> **Superseded 2026-12-06 (wave 7).** This wave-1 matrix is kept for its
> evidence trail and stable IDs. The current, definitive status is
> [`15-final-parity.md`](15-final-parity.md); do not add new gaps here, and
> use the §7 supersession map there for the state of each P1/P2 ID.

Owner: Linux parity analyst (agent 8). Read-only on hardware, driver, SBC and
AudioMon. Only this file was written. The live card was inspected with
`amixer -c ZxR scontrols/contents/cget`, `/proc/asound/ZxR/*` and `lspci`
(no control, module, stream or repo was changed).

Primary Windows source: **2020 package, driver 6.0.102.0074**
(`/home/darknik/work/zxr-v2-win/release/.../SBZZxRDriver/`), per
`00-primary-source.md`. The 2014 CD (`6.0.102.0032`) remains authoritative
only for the control panel, APOs and DDL/DTS packs, because the 2020 installer
is driver-only (`01-package.md` §0). Linux source: `/home/darknik/work/zxr-final`
(branch `zxr-v2`, module `0.14.0-zxr`, `zxr_revision 22`); SBC:
`/home/darknik/work/sbc/sbcommand`; AudioMon: `/home/darknik/work/audiomon/audiomon`.

Confidence tags used below: **[E]** quoted from a file/binary, **[D]** derived
(arithmetic/decode shown in the cited report), **[?]** hypothesis or needs a
hardware/Windows trace. "Support" is the wave-1 report(s) that established the
evidence. `05` had not appeared when this file was written; `06` and `09`
were reconciled at the end (see §8). Rows that still depend on `05` are
flagged there.

---

## 0. Executive summary

**At parity and should not be churned:** stereo 44.1–192 kHz, 5.1 analog on
PCM 0 (Windows channel order, 24-in-32), Direct Stereo on PCM 0 plus raw PCM 1,
SBX's five effects, the 10-band EQ and presets, Scout Mode, CrystalVoice
(NR/AEC/SVM/Focus/Morph), hardware mic monitor, What U Hear 48 kHz stereo,
DBpro optical out / in / passthrough, the mute on the DBpro RCA input, speaker
levels/distances and the 220 µs base delay, and the Windows APO-vs-Direct split.
See §6 for the full list.

**No confirmed P0 (audio-loss/crash) gap was found in wave 1.** The only
candidate — the card bracket 6.3 mm headphone pin `0x0f` — is now
**unverified**: `06-gpio-relay.md` §9.2 finds no obvious jack on the ZxR and
cannot prove the `HeadphoneAlwaysDual` path. Do not drive it until a
Windows/hardware trace (open question §8.3). That is a useful negative result:
do not churn the output routing on a guess.

**Top confirmed gaps (P1):**

1. **P1 — no 5.1 live Dolby Digital Live / DTS Connect.** Windows encodes
   5.1 from a 6-channel What U Hear; Linux encodes 2.0 from the stereo What U
   Hear. The Windows encoders are user-mode APOs, so this is reproducible
   with free encoders, but the Dolby/DTS names are licensed.
2. **P1 — What U Hear is stereo-only.** Windows reconfigures it to 6 ch at
   48 kHz for the encoder; Linux exposes 2 ch at 48 kHz.
3. **P1 — bass management default is inverted.** Windows declares only the
   LFE full-range (`FullRangeSpeaker=0x8`), so front/rear/center are
   redirected; Linux defaults both full-range switches on, so they are not.
4. **P1 — capture defaults are ~6 dB off in both directions.** Windows:
   mic +3 dB with +30 dB boost; Linux source: +9 dB with +10 dB boost (live
   state often masks this because userspace restored +30 dB).
5. **P1 — leaving Direct with an open >96 kHz stream used to return
   `-EBUSY`.** Fixed in v4: the driver stops the stream (XRUN) and
   completes the switch, matching Windows' endpoint renegotiation; the app
   reopens at 96 kHz. `tests/zxr-v4-direct-exit.sh` covers it.
6. **P1 — the ZxR runs a generic DSP image and skips the Windows ZxR boot
   overlay/handshake.** 30 % of the image differs; the `0x80020` data segment
   is only 14 % equal. Effects may differ; verification is needed before any
   replay.
7. **P1 — Direct 96↔192 kHz does not use the Windows external-DAC reset
   (pin 0) or 192K select (pin 4).** `06-gpio-relay.md` reconstructs a 1 ms
   init pulse and 2/10 ms Direct pulses. Linux 192 k works today, so this is
   a robustness/parity gap, not a reproduced failure.

**Cannot be reproduced:** DSD on ZxR (hardware), the 32 headphone profiles
(not a ZxR feature), LED/lighting (no hardware), hardware EAX/THX/Karaoke
(not ZxR), ASIO (Windows API; Linux uses ALSA/JACK), and the licensed
Dolby/DTS branding/certification. See §7.

**Out of scope here but P0 for a clean install:** `10-install-model.md` shows
DKMS does not install the binding udev/modprobe rules, PipeWire profile or
firmware check. That can leave the card on `snd_hda_intel` with no audio after
a clean reboot. Fix that before trusting any parity test (§8, item 10).

---

## 1. Linux inventory (authoritative current state)

### 1.1 ALSA controls (`card 2 = ZxR`, `amixer -c ZxR`, read-only)

`amixer scontrols` abbreviates names; the full names are in `contents`. The
card has 67 elements: 63 `MIXER`, 3 `PCM` (`Playback Channel Map`,
`IEC958 Playback Con Mask`, `IEC958 Playback Default`) and `Card Model`
(this matches `09-test-plan.md` §1).

| Group | Controls (full ALSA names) | Range / items | Current / default |
|---|---|---|---|
| Routing / volume | `Master Playback Volume` | 0..90, 1 dB steps, TLV -90..0 dB | live 67 (-23 dB); source default 54 (-36 dB) |
| Routing | `Output Select` | Headphones, Speakers, Direct Stereo | live Headphones; source default Headphones |
| Routing | `Direct Output` | Headphones, Speakers | live Speakers; only meaningful in Direct |
| Routing | `Speaker Config` | 2.0, 2.1, 4.0, 4.1, 5.1 | live 5.1; source default 2.0 |
| Speaker tuning | `Speaker Level {Front L, Front R, Center, Sub, Rear L, Rear R} Volume` | -12..+12 dB, 1 dB | 0 dB |
| Speaker tuning | `Speaker Distance {Front L, Front R, Center, Sub, Rear L, Rear R}` | 0..500 cm, 1 cm | 0 cm (220 µs base on C/Sub/Rear) |
| Speaker tuning | `Bass Redirect Switch` | off/on | off |
| Speaker tuning | `Bass Redirect Crossover` | 10..1000 Hz, 10 Hz | 90 Hz |
| Speaker tuning | `Full-Range Front Speakers`, `Full-Range Rear Speakers` | off/on | **on / on** (source and live) |
| SBX | `SBX Switch` | off/on | on |
| SBX | `FX Surround Switch`, `FX Surround Volume` | 0..100 | on, 67 |
| SBX | `FX Crystalizer Switch`, `FX Crystalizer Volume` | 0..100 | on, 65 |
| SBX | `FX Dialog Plus Switch`, `FX Dialog Plus Volume` | 0..100 | off, 50 |
| SBX | `FX Smart Volume Switch`, `FX Smart Volume Volume`, `FX Smart Volume Mode` | 0..100; Normal/Loud/Night | on, 74, Normal |
| SBX | `FX Bass Switch`, `FX Bass Volume`, `FX Bass Crossover (10 Hz)` | 0..100; 1..100 (10..1000 Hz) | off, 50, 8 (80 Hz) |
| EQ | `EQ Switch` | off/on | off |
| EQ | `EQ Pre-gain Volume`, `EQ 31Hz..16kHz Volume` (10 bands) | -12..+12 dB, 0.1 dB | 0 dB |
| EQ | `EQ Preset` | Flat, Acoustic, Classical, Country, Dance, Jazz, New Age, Pop, Rock, Vocal, Custom | Flat |
| Scout | `Scout Mode` | off/on | off |
| Capture | `Capture Volume` | 0..99, 1 dB, -90..+9 dB | live 99 (+9); source default 99 |
| Capture | `Capture Switch` | off/on | on |
| Capture | `Mic Gain Capture Volume` | 0..3 = 0/+10/+20/+30 dB | live 3 (+30); **source default 1 (+10)** |
| Capture | `Mic Monitor Playback Switch` | off/on | off |
| InFX | `Enable InFX Capture Switch` | off/on | on |
| InFX | `Noise Reduction Capture Switch/Volume` | 0..100 | on, 10 |
| InFX | `Acoustic Echo Cancellation Capture Switch` | off/on | live on; source default off |
| InFX | `Mic Smart Volume Capture Switch/Volume` | 0..100 | off, 74 |
| InFX | `Voice Focus Capture Switch/Volume` | 20..180 | off, 20 |
| InFX | `Voice Morphing Capture Switch`, `Voice Morphing Preset Capture Enum` | 18 presets | off, Neutral |
| DBpro | `Rear RCA In Mute Switch` (full name; `scontrols` truncates to `Rear RCA In Mute`) | off/on | on — **on means pin enabled/unmuted** (see P2-08) |
| PCM | `IEC958 Playback Default` (device 4) | AES0..3 | AES0=0x04 (audio) |
| PCM | `Playback Channel Map` | FL,FR or FL,FR,FC,LFE,RL,RR | fixed |

There is **no `Master Playback Switch`**, no What U Hear volume/mute, no
line-in volume, and no `Line Out Virtualization` / `Headphone Virtualization`
control on the ZxR. The ZxR's virtualization is the SBX master/headphone
config.

### 1.2 PCM devices, rates and formats (`/proc/asound/ZxR` + driver)

| Device | Name | Direction | Channels | Rates | Format |
|---:|---|---|---:|---|---|
| 0 | ZxR ACM | playback / capture | 2; play also 2 or 6 | 44.1/48/88.2/96/192 (stereo); 44.1/48/88.2/96 (6 ch) | S16_LE or 24 valid bits in S32_LE |
| 1 | ZxR Direct Stereo | playback | 2 | 44.1/48/88.2/96/192 | S16_LE / S32_LE 24-bit |
| 2 | ZxR What U Hear | capture | 2 | 48 | S32_LE (24 valid bits) |
| 3 | Sound Blaster ZxR DBpro Optical In | capture | 2 | **48 only** | S32_LE (24 valid bits) |
| 4 | Sound Blaster ZxR DBpro Optical Out | playback | 2 | 44.1/48/88.2/96 | S16_LE / S32_LE 24-bit |
| 5 | Sound Blaster ZxR DBpro Optical Passthrough | playback | 2 | used at 48 | S16_LE, IEC 61937, non-audio per stream |
| 6 | Sound Blaster ZxR DBpro Rear RCA In | capture | 2 | **48 only** | S32_LE (24 valid bits) |

`pcm0c` was open at 44.1 kHz S32_LE during this scan. The docs' table
(`docs/ZXR.md` lines 9–24) matches the driver except that the fixed 48 kHz
DBpro inputs are a deliberate current limit, not proven hardware capability
(see P2-07).

### 1.3 Driver behaviours (from docs + code)

- **Direct Stereo.** `Output Select=Direct Stereo` binds converter `0x06` to
  the pin chosen before Direct: ACM `0x10` (DAC2PORT `0x21`) or front RCA
  `0x0b` (`0x24`). A Direct stream must be stereo; a 6-ch prepare fails
  `-EINVAL`. `Direct Output` switches the pin without leaving Direct. Entering
  Direct from the same output does not re-drive the relay or reset 600 Ω;
  leaving Direct back to the same output does not either. `docs/ZXR.md`
  "Direct Stereo"; `creative_zxr_core.c:840-872`, `creative_zxr_seq.c:1150-1167`.
- **5.1 follow.** A 6-ch PCM 0 stream sets `Speaker Config=5.1` after 1.5 s;
  a 2-ch stream sets `2.1`; `4.0`/`4.1` stay; Direct does not change it.
  `creative_zxr_pcm.c:715-722`, docs "5.1 speakers".
- **600 Ω.** GPIO pin 1 is a **load relay**, not a gain stage. The switch
  requires Headphones; the driver mutes the ACM pin, toggles the relay and
  returns it to low load after resume or an output change. No volume
  interlock. `creative_zxr_core.c:352-361`, `creative_zxr_seq.c:1104-1117`,
  docs "ACM 600 Ohm Gain".
- **DBpro gating.** PCM 3/6 are registered only when the DBpro was present at
  probe (`STATESTS` bit 2); prepare wakes a sleeping DBpro and returns
  `-ENODEV` when gone. A DBpro first connected after probe needs a reload; a
  sleeping one does not. `creative_zxr_pcm.c:855-895`, docs "DBpro optical and
  RCA input".
- **DBpro RCA input is mute-only.** ADC `0x08`'s input amp accepts 0..23
  (0.75 dB steps) and reads back but is not in the captured path; pin `0x11`
  has no amp. `Rear RCA In Mute Switch` gates pin `0x11` (`0x24` unmuted,
  `0x00` muted). `creative_zxr_core.c:1438-1524`,
  `creative_ae9_pcm.c:3255-3272`.
- **Leaving Direct with an open stream (v4).** `Output Select` no longer
  returns `-EBUSY`. The driver stops the stream (XRUN), tears down the
  Direct DAC/route and switches the 192→96 kHz clock before completing the
  Headphones/Speakers switch; the app reopens at 96 kHz. The wave-1
  snapshot returned `-EBUSY` and stayed Direct. `creative_zxr_core.c`
  `zxr_output_put`, docs "Direct Stereo".
- **Pin 0.** The old 96↔192 GPIO reset pulse (pins 5/2/3 low, pin 0 low then
  high) was removed; only the converter rate and clock source switch remain.
  `creative_zxr_seq.c:1352-1375`, docs "Direct Stereo". The Windows INF calls
  pin 0 `ExternalDACReset`, so the removal rationale in the docs ("a live
  board line") is not the Windows meaning (see P1-11 and §8).
- **Pin configs.** The ZxR path never writes `SET_CONFIG_DEFAULT`
  (`0x71C..0x71F`); it only writes pin widget control. `03-kernel-pe.md`
  §5.3/§6.2.
- **Master volume applies to the front, Center/Sub and rear DACs**
  (`0x02`, `0x03`, `0x04`); Direct converter `0x06` has no hardware volume.
  `creative_zxr_core.c:243-260`, docs "Direct Stereo".
- **5.1 BDL.** A 12 KiB ALSA period is split into three 4 KiB BDL entries;
  IOC only on the last; `SD_LVI = entries - 1`; stream `0x14` stays stereo and
  the processed output is `0x0c`. `creative_zxr_pcm.c` and docs "5.1
  speakers".

### 1.4 SBC and AudioMon feature coverage

SBC (`sbcommand`) has pages for SBX/EQ, Speaker Config and speaker tuning
(levels, distances, bass redirect, crossover), Playback/Output/Direct,
Digital/Optical, Encoder (AC-3/DTS 2.0), Scout, Mixer, Recording (mic, InFX,
mic monitor, other inputs), and Settings. The ZxR model is registered at
runtime in `sbcommand/zxr.py`; features: `single_output=True`,
`direct_select=True`, `encoder=True` (`encoder_pcm=5`, `encoder_51=False`),
`line_in=True`, `optical_in=True`, `optical_out=True` (96 kHz max),
`mic_rates=16/44.1/48/88.2/96`, `whu_rates=(48,)`, `speaker_setup=True`,
`scout=True`, `master_switch=False`, `fixed_bits="24-bit"`.

AudioMon (`audiomon`) meters six ZxR taps: main output, optical out, What U
Hear, mic, optical in, line in. It displays rates/formats, driver health,
silence, gated and one-sided detection. ZxR-specific taps and input/output
mapping are in `audiomon/zxr.py`.

Known SBC/AudioMon gaps are rows P1-04, P1-10, P2-09..P2-13.

---

## 2. Windows-side independent scan (what the Linux inventory does not cover)

I scanned the 2014 CD's `ctHda.inf`, `SBZ.exe`, `en-US/SBZ.resources.dll`,
`SBTRed.dll`, `CtHdaC64.DLL`, the manual, and the 2020 driver tree. New or
not-yet-covered items:

| Feature / behaviour | Windows evidence | Linux status |
|---|---|---|
| 5.1 Dolby Digital Live / DTS Connect | Manual lines 1225–1238, 1735–1755; `CTDDLEnc.dll` 3.1.5.0 / `CTDTSIEn.dll` 3.2.0.0 (01 §3.4); 07 §4.2: 6-ch What U Hear → AC-3/DTS | 2.0 only (SBC) |
| 6-channel What U Hear for encoding | 07 §4.2: force What U Hear to 6 ch, 48 k/24; endpoint format table 07 §2.2 | 2 ch only |
| Full-range / bass-management default | `ctHda.inf:973` `FullRangeSpeaker=0x8` (only LFE); `SBZ.resources.dll` "Full-Range Speakers:" @0x7c218 | both full-range on |
| Speaker calibration / polarity test | `SBZ.resources.dll` "Speaker Calibration" @0x6bba9, "Invert speaker polarity" @0x7de5f, "Click Start to begin test."; `SBSpkCal.exe` 4.0.7.0 | manual levels/distances only |
| 600 Ω wording / always-high | `SBZ.resources.dll` "Normal Gain (32/300 ohm headphones)" @0x7c577, "High Gain (600 ohm headphones)" @0x7c643, "Always set to high gain when in headphones configuration" @0x7c889, "Are you sure you want to set to high gain?" @0x692f5 | boolean `ACM 600 Ohm Gain`, no always-high |
| Master mute | Every Windows endpoint topology has `eParamID Id='Mute' Type='Bool'`; `VolumeSettings ... Mute_0=0` (`ctHda.inf:944,947`); DDL/DTS also mute endpoints | no `Master Playback Switch` |
| Scout / profile hotkeys | `SBZ.resources.dll` "Configure Hot Keys..." @0x75985, "Enable All Hot Keys" @0x76b1d | no global hotkeys |
| Profiles include mic settings | CD `Profile/*.xml` include `noise_reduction`, `aec`, `voice_fcs`, `vip_svm`, alongside SBX/EQ | SBC profiles store SBX/EQ only |
| DTS Neo:PC / DRC | `SBZ.resources.dll` "DTS Neo:PC" @0xed21, "Dynamic Range Control"; encoder params 702/703 (07 §4.2) | not in SBC encoder |
| SPDIF-In/Out Direct, bit-matched recording | `SBZ.resources.dll` strings; 07 §3.1 says up to 24-bit/96 k. **The ZxR manual's Advanced page documents only "Play stereo mix to digital output"**, so ZxR applicability is [?] | optical PCM 3 48 k; no direct control |
| HeadphoneAlwaysDual | `ctHda.inf:753` = 1; 02 §3.1/03 §6.7 suggest a dual HP path; **06 §9.2** says the `0x0f` jack and the default mode-3 path are unproven | pin `0x0f` never enabled; do not change until traced |
| 176.4 kHz / low ASIO latency | 07 §2.3 kernel gate has 176400; ASIO 2–100 ms, 64/128/256 frames | no 176.4; fixed 4/12 KiB periods |
| EAX / THX / Karaoke / CMSS3D / 7.1 / headphone profiles | Present in the shared control panel strings, **not in the ZxR manual or ZxR endpoint set** | correctly absent |
| DDL/DTS licensing | `CTOPT399.dll`/`CTOPT352.dll`, licensing services (01 §3.4) | no equivalent; free encoders only |

The Windows control panel is a .NET/C++ app; the usable UI text is in the
BAML resources of `en-US/SBZ.resources.dll` (offsets above are file offsets).
The 2020 driver tree has no control panel or DDL/DTS (01 §0).

---

## 3. Gap matrix — P0 (audio loss / crash)

**No confirmed P0 gap.** The one candidate was the card bracket 6.3 mm
headphone pin `0x0f`, which Linux never enables. It looked like a complete
output loss from the INF (`:741` `BackPanel HP`, `:753`
`HeadphoneAlwaysDual=1`), but `06-gpio-relay.md` §9.2 finds **no obvious jack**
for `0x0f` on the ZxR and cannot prove which `SetOutputMode` path a default
install uses; `02-inf-registry.md` §3.1/§7.1 also leaves the "dual" semantics
open. Driving `0x0f` is therefore **not** a safe wave-1 fix. Keep it as an open
question (§8.3, item 1) and only act after a Windows trace or a hardware
loopback on the bracket jack. If that trace proves it is a real second HP
output, this row becomes P0 retroactively.

This negative result matters: no other complete-output loss or crash was
found. The rest of the matrix is parity/polish, not rescue work.

---

## 4. Gap matrix — P1 (parity)

| ID | Feature / behaviour | Windows evidence (short) | Linux current state | Gap type | Audible impact | Diff | Pri | Owner | One-line test | Support |
|---|---|---|---|---|---|---|---|---|---|---|
| **P1-01** | 5.1 live Dolby Digital Live / DTS Connect over one optical cable. | Manual 1225–1238, 1735–1755; `CTDDLEnc.dll`/`CTDTSIEn.dll` APOs (01 §3.4); 07 §4.2 (6-ch WUH → 5.1). | SBC encodes **2.0** AC-3/DTS from the stereo What U Hear (`encoder.py` header, `pages.py:789-790`, `zxr.py encoder_51=False`); 5.1 only as a pre-encoded file on PCM 5. | missing | No 5.1 surround over one cable; stereo or pre-encoded files only. | M | **P1** | SBC (encoder) | Play a 6-ch FL/FR/FC/LFE/RL/RR file, encoder AC-3, capture PCM 3; `ffmpeg -i` must show 6 channels, receiver shows Dolby. | 01,07 |
| **P1-02** | What U Hear captures 6 channels at 48 k for the encoder. | 07 §4.2: force WUH to 6 ch, 48 k/24; 07 §2.2 endpoint table. | `zxr_wuh_pcm_init()` creates a 2-ch 48 k S32 capture; stream `0x14` is the front pair (`pcm.c:832-858, 211-216`). | missing | Cannot capture/monitor the full 5.1 mix; forces P1-01 to 2.0. | M/H | **P1** | driver (+ SBC monitor tap as fallback) | `arecord -D hw:ZxR,2 -c 6 -r 48000` and verify six distinct channels (or encode 5.1). | 07 |
| **P1-03** | Bass-management default: only LFE full-range, fronts/rears redirected. | `ctHda.inf:973` `FullRangeSpeaker=0x8` (only LFE); 02 A2; 07 §2.2. | `zxr_outfx_init()` sets `full_range[0]=1`, `[1]=1` (`outfx.c:197-203`); live controls on/on; requests `0x1a..0x1c` send 0 for full-range. | default (wrong) | 5.1 bass stays in the mains; the sub gets no redirected bass on a fresh config; Windows sends it to the sub. | S | **P1** | driver | Fresh bind, 5.1, 60 Hz front-only file; measure sub vs front with `Full-Range Front/Rear` on/off; compare defaults. | 02,07 |
| **P1-04** | SBC exposes `Full-Range Front/Rear Speakers`. | `SBZ.resources.dll` "Full-Range Speakers:" @0x7c218; manual "Bass Management"; driver controls exist. | `SpeakerSetup` has bass redirect, crossover, levels, distances, but **no full-range widgets** (`pages.py:2117-2350`; grep finds no `Full-Range`). | UI | Users cannot fix/inspect P1-03 from SBC; only alsamixer. | S | **P1** | SBC | SBC → Playback → Speaker Setup shows both checkboxes, writes and reflects the driver controls. | independent,02 |
| **P1-05** | Capture defaults: mic +3 dB, boost +30 dB, line-in 0 dB. | `ctHda.inf:945-950`: `Mic1Topo_Boost=+30.0`, `Mic1Topo_Volume=+3.0`, `LineIn1Topo_Volume≈0.0`; 02 A3. | source: `capture=99` (+9 dB), `mic_boost=1` (+10 dB) (`core.c:1611-1615`); live is +9/+30 because userspace restored it. Line-in ADC is fixed 0 dB (`ae9_pcm.c:3268-3272`), so line-in itself matches. | default | Fresh probe mic is 6 dB hot (clipping risk) and boost 20 dB low vs Windows; saved state hides it. | S | **P1** | driver | Fresh bind with no userspace restore: `Capture Volume` = +3 dB, `Mic Gain` = +30 dB; loopback level vs Windows. | 02 |
| **P1-06** | Leaving Direct with an open >96 kHz stream. | 07 §3.5: panel saves/restores endpoint format, forces 48/24, or reports exclusive use; audio engine restart. | **Fixed in v4:** `Output Select` stops the stream (XRUN), tears Direct down and completes the switch; the app reopens at 96 kHz (`core.c` `zxr_output_put`). The wave-1 driver returned `-EBUSY` and stayed Direct. | ordering | Fixed: the switch succeeds while the app is playing; the app sees XRUN and reopens at 96 kHz. | M | **P1** | driver | Play 192 k in Direct, set Output Select Speakers; the switch must succeed and a 96 k replay must run. `tests/zxr-v4-direct-exit.sh`. | 07 |
| **P1-07** | ZxR runs the Windows ZxR DSP image + boot overlay/handshake. | 04 §4.1: Windows image 1 SHA `90ba1de2…`; 04 §4.2: overlay transfer and MASTERCONTROL 0x0c handshake; row 5 vs 3 unresolved. | loads `/lib/firmware/ctefx.bin` SHA `dcf71cab…` (generic), no overlay, different ready marker (`creative_zxr_dsp.c`); 04 §4.1. | wrong/missing | Unknown; 30 % of the image differs, `0x80020` only 14 % equal. Possible SBX/EQ/Scout/limiting differences. | H | **P1** | driver/firmware | A/B generic vs `90ba1de2` + correct overlay on one card, loopback SBX/EQ/Scout and read `0x3f3b4`; gate with a module param, default off. | 04 |
| **P1-08** | Low-latency streaming (64/128/256-frame buffers). | 07 §5.1: ASIO 2–100 ms, 64/128/256 frames; KS 4–96 k. | fixed 4 KiB / 12 KiB periods, `period_bytes_min == max`, min 2 periods = 10.7–42.7 ms; no 64/128/256 (`pcm.c:23-24, 44-58`). | missing | DAW/JACK latency 10–40 ms vs 2–10 ms; small buffers rejected. | H | **P1** | driver | `aplay -D hw:ZxR,0 --period-size=128 --buffer-size=512` and `jackd -d alsa -p 128`; measure xruns/latency. | 07 |
| **P1-09** | Fresh default output and speaker layout. | Windows Speaker endpoint DeviceFormat is 6 ch/48 k (`ctHda.inf:969-973`, 07 §2.2); panel lists Speakers/Headphones; 2020 `SpeakerMode=1` (`ctHda.inf:887`). Fresh Windows is most likely Speakers 5.1. | `zxr_output` zero-initialises to Headphones; `zxr_speaker_cfg = ZXR_SPK_2_0` (`outfx.c:197-203`); docs: "a fresh driver probe starts on headphones." | default | Speakers are silent until the user switches; 5.1 plays as stereo until a 6-ch stream. | S | **P1** (verify) | driver | Fresh bind with state cleared; compare `Output Select`/`Speaker Config` with a fresh Windows install's endpoint/registry. Change only if Windows is confirmed Speakers/5.1. | 02,07 |
| **P1-10** | SBC "Other Input" exposes the ZxR's DBpro inputs. | Windows Mixer exposes Line-In/Aux; 07 §2.2; ZxR PipeWire profile maps `line_in`, `optical_in`. | `InputSection` uses AE-9 names/devices: `rear_rca` is hidden because ZxR's `aux_in=False` (though `line_in=True`); optical uses the AE-9 label/device 1 even though ZxR optical in is PCM 3 (`pages.py:2707, 2920-2933`). | UI | Cannot select/monitor DBpro rear RCA from SBC; optical name/device wrong; no line-in meter. | S | **P1** | SBC | ZxR + DBpro: Recording → Other Input shows "DBpro Optical In" (PCM 3) and "DBpro Rear RCA In" (PCM 6), both with meters/Set Default. | independent |
| **P1-11** | Direct 96↔192 kHz external-DAC reset (pin 0) and 192K select (pin 4). | `ctHda.inf:802` pin 0 `ExternalDACReset`, `:806` pin 4 `192KSR_Sel`; `06` §4.4: 1 ms init pulse, 2/10 ms Direct pulses; pin 4 `0x104` at 192, `0x004` otherwise. | pin 0 never driven; pin 4 only `0x004` once (`seq.c:1511`); `zxr_direct_clock()` changes rate/clock only (`seq.c:1352-1375`). | missing/ordering | 192 k works today; possible marginal lock/robustness, not reproduced. | M | **P1** | driver | A/B 192 k repeatedly with pin 0/4 driven as Windows does (2/10 ms), loopback and suspend/resume; keep the current path as fallback. | 06 |
| **P1-12** | 6-channel 88.2/96 kHz advertised vs Windows 5.1 cap. | `ctHda.inf:930` `MultichannelBasicRatesOnly=2`; 6-ch endpoint 48 k (`:969-973`); 07 §2.3 says Windows 5.1 is probably 44.1/48 only. | 6 ch 44.1/48/88.2/96 via the rate/channel rules (`pcm.c:125-153`); only 48 k measured. | wrong/unverified | If 88.2/96 6-ch is broken: wrong speed/noise; if it works, Linux is a harmless superset. | S/M | **P1** (verify) | driver | `speaker-test -D hw:ZxR,0 -c 6 -r 88200` and `-r 96000`, per-channel loopback; if broken, restrict 6 ch to 44.1/48. | 02,07 |

---

## 5. Gap matrix — P2 (polish / correctness / UI)

| ID | Feature / behaviour | Windows evidence (short) | Linux current state | Gap type | Audible impact | Diff | Pri | Owner | One-line test | Support |
|---|---|---|---|---|---|---|---|---|---|---|
| **P2-01** | Write the ZxR `PinConfig` defaults (`0x71C..0x71F`). | `ctHda.inf:733-750` `Config_0B..13`; `ctHda!0x80dc`; 03 §5.3. | no `SET_CONFIG_DEFAULT` in `creative_zxr_*.c`; only pin widget control (`seq.c:71-97`). | missing | Mostly jack/location reporting; possible HDA core topology oddities, not measured as audible. | S/M | **P2** | driver | Read `GET_CONFIG_DEFAULT` for `0x0b..0x13` after bind; compare to INF. | 02,03 |
| **P2-02** | Program PMR1 `0x18b030` bits 3/4 from `PMR1_PDSNS/SNSP`. | `ctHda.inf:879` `PMR1_PDSNS=1`; `ctHda!0x9e88`; 03 §6.5. | never writes `0x18b030`; AE-9 path does (`creative_ae9_seq.c:1333`). | missing | Unknown power/analog difference; plausible but unmeasured. | S | **P2** | driver | Read `0x18b030` after bind; compare with Windows boot capture. | 03 |
| **P2-03** | Port D 10 kΩ flag should be off on ZxR. | INF sets `PortA10KOhmLoad=1` (`:754`), never `PortD`; 03 §6.4. | `zxr_prepare_codec()` always sets flags 20 **and** 21 (`seq.c:447-448`). | wrong | Output load/impedance on Port D; low severity. | S | **P2** | driver | Read the chipio flags after bind; compare with INF; A/B Port D output level/load. | 03 |
| **P2-05** | ctHDb extra init verbs absent from `zxr_init_verbs`. | 03 §7 #5: `0x70f 0x02`, PLL `0x49/0x88`, `0x71a/0x71b`, `0x7a1/2/3`, `0x717/0x718`, `0x725 0x83`, 248-entry table. | `zxr_init_verbs()` stops at the 27-entry common prefix (`seq.c:100-128`). | missing | Unknown; may be DBpro/cad-2 only; no measured defect. | M | **P2** | driver | Capture Windows boot verbs (or compare the 248-entry table) and A/B one board; do not replay blindly. | 03 |
| **P2-06** | Save/restore the default GPIO assignment/data across resume. | `ctHda!0x7004/0x71c4` `DefaultGpioAssignment/InOut/Data`; 03 §5.4/§6.3. | no persistence; resume re-derives output state. | missing | Resume relay/pin state may differ for a moment; no measured audio loss. | M | **P2** | driver | Suspend/resume in each output, including Direct and 600 Ω; compare pin states/audio. | 03 |
| **P2-07** | DBpro input rates: 44.1/88.2/96/192, not just 48. | Manual specs "recording up to 96 kHz", "S/PDIF 24-bit/96 kHz"; 07 §2.4 says SPDIF-In Direct up to 96 k. | PCM 3/6 are hard-coded 48 k (`creative_ae9_pcm.c:2997-3005`); the AE-9's same ADC `0x08` supports 44.1–192 (`:2977-2990`). | missing | Cannot record 96 k TOSLINK/line-in; 48 k still works. | S/M | **P2** | driver | `arecord -D hw:ZxR,3 -r 96000` and `-r 44100` with a matching source; extend the rate mask if the converter accepts. | 07,manual |
| **P2-08** | DBpro line-in mute control is inverted and misnamed. | Windows `LineIn1Topo_Mute=0` (unmuted default); `ctHda` topology `Mute` bool semantics. | `Rear RCA In Mute Switch` value **on = unmuted** (`core.c:1611-1615`, `seq.c:926-939`); `off` mutes. Name says Mute. | UI/wrong | A user who sets "off" to unmute silences the input; SBC does not expose it. | S | **P2** | driver | `amixer cset name='Rear RCA In Mute Switch' off` must mute, `on` unmute (or rename to `Rear RCA In Enable`). | independent |
| **P2-09** | Speaker calibration wizard + polarity test. | `SBZ.resources.dll` "Speaker Calibration" @0x6bba9, "Invert speaker polarity" @0x7de5f, "Click Start to begin test."; `SBSpkCal.exe`. | manual levels/distances and test tones; no guided measurement or polarity invert (`pages.py:2117-2350`). | UI | Users calibrate by hand; no automatic distance/level measurement or polarity check. | M | **P2** | SBC | Add a guided level/distance/polarity page using the existing test tones and mic meter. | independent |
| **P2-10** | Scout Mode / profile global hotkeys. | "Configure Hot Keys..." @0x75985, "Enable All Hot Keys" @0x76b1d. | no global hotkeys; Scout is a toggle page (`pages.py:3289-3342`). | UI | No keyboard toggle for Scout/profiles. | S/M | **P2** | SBC | Bind a hotkey to `Scout Mode` and verify it toggles while another app is focused. | independent |
| **P2-11** | Profiles store CrystalVoice/mic settings. | CD `Profile/*.xml` include `noise_reduction`, `aec`, `voice_fcs`, `vip_svm`; SBC profiles store only SBX/EQ (`profiles.py`, `card.snapshot/apply`). | profile save/apply ignores NR/AEC/SVM/Focus/Morph. | missing | Applying a profile does not restore the mic chain. | S | **P2** | SBC | Save a profile with NR on/AEC off, change them, reapply; the mic controls must restore. | independent |
| **P2-12** | AudioMon ZxR DSP/Direct detection uses AE-9 names. | ZxR has `Output Select` (Headphones/Speakers/Direct Stereo), no `Direct Mode Switch`; AudioMon docs say so. | `monitor.py:509,618,754` and `driverstate.py:228` test `Direct Mode Switch`/`Head Unit Output`; for ZxR these are absent, so DSP/headphone-mode rules never apply and Output Select changes do not settle. | wrong | One-sided/gated diagnostics may miss or mislabel ZxR DSP/headphone cases; not audio loss. | S | **P2** | AudioMon | On ZxR, switch Output Select Headphones↔Speakers↔Direct while playing; verify the log settles and one-sided uses the headphone/SBX rules. | independent |
| **P2-13** | SBC/AudioMon model data consistency. | n/a (internal). | SBC `zxr.py` has `encoder=True`; AudioMon `zxr.py` has `encoder=False`; SBC `pages.py:553` comment says "ZxR has no speaker setup controls" but `speaker_setup=True` (the code does show the tab). | UI/documentation | None today; the flag is unused in AudioMon, but it will mislead the next fix. | S | **P2** | SBC/AudioMon | Unit test: both ZxR models expose the same feature map and the stale comment is gone. | independent |
| **P2-14** | DTS Neo:PC upmix and DRC in the encoder. | "DTS Neo:PC" @0xed21, "Dynamic Range Control"; params 702/703 (07 §4.2). | SBC's ffmpeg DTS mode has no Neo:PC upmix or DRC option (`encoder.py`). | missing | Stereo→5.1 upmix and loudness-range control are absent; 5.1 encode itself is P1-01. | M | **P2** | SBC | Encode a stereo source with DTS + Neo:PC; capture PCM 3 and verify 5.1 output; add `-drc_scale` for AC-3. | 07 |
| **P2-15** | Master hardware mute. | Every Windows endpoint topology has `eParamID Id='Mute' Type='Bool'`; `ctHda.inf:944,947` `..._Mute_0=0`. | no `Master Playback Switch`; `amixer sset Master mute` fails; software mute/volume 0 is the workaround. | missing | Desktop mute may be software-only; some apps cannot mute at the card. | S | **P2** | driver | Add `Master Playback Switch` over DAC `0x02/0x03/0x04` mute; `amixer -c ZxR sset Master mute` and measure silence. | 02,independent |
| **P2-16** | 600 Ω "always high" and Windows labels. | `SBZ.resources.dll` @0x7c577/@0x7c643/@0x7c889; manual 1702–1714; `06` §4.3: Windows property handler does not reset HPLoad on an output switch, but a generic path may force it low. | `ACM 600 Ohm Gain` is a bool; driver forces low load in `zxr_select_rca()`/`zxr_select_acm_hp()` and after resume (`seq.c:1104-1106, 1156-1159`); SBC labels "Low (0 dB)"/"600 Ohm", no always-high. | default/UI | High-load relay resets to low after an output change/resume; user must re-toggle. Labels differ. | S/M | **P2** | driver+SBC | Set 600 Ω, switch Speakers→Headphones, suspend/resume; if Windows keeps it, add an "always high" policy and match the labels. | 06,02 |
| **P2-17** | HP jack sense: mute speakers when ACM headphones are plugged. | `06` §4.5: Windows reads `GET_PIN_SENSE 0xf09` on the HP pin and calls `UpdateOutputMode`; `HeadphoneMuteSpeaker` selects headphones when present. | no `GET_PIN_SENSE` / unsol on pins `0x0b/0x0f/0x10`; only debugfs reads (`core.c:690`); output is manual. | missing | Plugging ACM headphones does not auto-switch/mute speakers; the user must select Headphones. | M | **P2** | driver | Plug/unplug the ACM HP jack; verify the driver sends a jack event and switches (or leaves) speakers per the Windows policy. | 06 |
| **P2-18** | Relay/amp ordering and write read-back on output changes. | `06` §4.2/§5 #18: Windows → Speakers mutes HP (`0x005`) before front on (`0x102`) and checks every `SetGpio`; `06` §P4 adds that Windows mutes the surround amp in 2.0, while Linux leaves `0x103` unmuted (pins still off). | Linux order is `0x102`, `0x103`, `0x005`, DAC2PORT; HP path has no status check; surround amp unmuted in 2.0. | ordering/wrong | Amp-level click/noise risk; no measured double audio. | S | **P2** | driver | Loopback/ear on Speakers↔Headphones 100×; look for clicks; add read-back to the HP path, reorder HP-off before front-on, mute `0x103` in 2.0. | 06 |

IDs are stable once published. `P2-04` was re-keyed to `P1-11` when
`06-gpio-relay.md` upgraded the pin 0/4 reset from "verify" to a concrete P1
parity gap; the rest of the P2 sequence is unchanged.

---

## 6. Already at parity / do not churn

| Feature | Why it is at parity | Evidence |
|---|---|---|
| Stereo playback on PCM 0 | 44.1/48/88.2/96/192, S16 or 24-in-32, verified | docs "Feature status"; tests 43/43 |
| 5.1 analog on PCM 0 | 6 ch, Windows order FL FR FC LFE RL RR, BDL fix, 48 k measured | docs "5.1 speakers"; CHANGELOG |
| Direct Stereo | PCM 0 mode + raw PCM 1; converter `0x06`; bypasses DSP; 44.1–192; 96↔192 without GPIO reset | docs "Direct Stereo"; core/seq |
| Direct Output pin switching | Headphones/Speakers inside Direct; same-output does not re-drive relay/600 Ω | docs; `core.c:840-872` |
| 600 Ω relay function | GPIO 1, load relay, not a gain boost; click normal | docs; `core.c:352-361` |
| SBX 5 effects + master | Surround, Crystalizer, Bass, Smart Volume, Dialog Plus; defaults 67/65/50/74/50; SVM modes | `outfx.c`; live controls |
| EQ 10 bands + pre-gain + presets | 0.1 dB, -12..+12, 10 curves + Custom | `outfx.c`; docs |
| Scout Mode | SVM 90 + EQ curve, restores previous state | `outfx.c:355-380` |
| CrystalVoice | NR/AEC/SVM/Focus/Morph 18 presets; mic monitor | `infx.c`; docs |
| Speaker levels/distances | -12..+12 dB, 0..500 cm, 220 µs base matches `CalibDelay` 0xDC | docs; `ctHda.inf:935-936` |
| Bass redirect/crossover | 90 Hz default, 10–1000 Hz, only with LFE layouts | `outfx.c`; docs |
| What U Hear 48 k stereo | PCM 2, 24-in-32 | docs; `pcm.c` |
| DBpro optical out/in/passthrough | PCM 4/5/3, non-audio per PCM 5, IEC 61937 verified | docs "DBpro optical" |
| DBpro RCA line-in mute | Pin `0x11` 0x24/0x00, measured (name/polarity is P2-08) | docs; `core.c:1438-1524` |
| Windows endpoint packing | 24-in-32, 48 k defaults, 5.1 48 k, Direct 192 k | 02 §3.8; 07 §2.2 |
| Windows APO vs Direct | processed path has APO; Direct has none; Linux matches | 02 §3.9 |
| Windows line-out max 0 dB, no -1 dB clamp | ZxR has no `LineOutEx*_MaxVolume`; Linux Master max 0 dB | 02 §3.3 |
| DBpro Windows uses MSHDAudio | Linux drives it more richly; not a deficit | 02 §7.2; 07 §2.1 |
| DSD / headphone profiles / LED / EAX / Karaoke / THX | Not ZxR hardware/features | docs "DSD and headphone profiles" |
| Master safe start at -36 dB | Intentional safety, not Windows parity; keep | `core.c:39`, docs |

---

## 7. Not reproducible / out of scope (and why)

| Item | Why |
|---|---|
| Dolby Digital Live / DTS Connect **branding/certification** | The encoders are licensed Windows APOs (`CTOPT399`/`CTOPT352`). Linux can produce AC-3/DTS bitstreams with free encoders, but must not claim Dolby/DTS certification. |
| ASIO | Windows-only COM/KS API (`CtHdAs64.DLL`, 2–100 ms). Linux uses ALSA/JACK; no ASIO equivalent is expected. |
| Creative ALchemy / EAX in DirectSound3D games | Windows user-mode DirectSound→OpenAL wrapper; not a card/DSP feature. |
| DSD | ZxR DACs are PCM-only (PCM1794A/PCM1798); no DSD path. |
| 32 Sound Blaster Command headphone profiles | Not a ZxR feature; the Z-Series panel has only the global 10-band EQ. |
| LED / lighting | No ZxR lighting control. |
| THX TruStudio Pro / CMSS3D / Karaoke / 7.1 | Shared control-panel pages for other products; not in the ZxR manual or endpoint set. |
| Windows `MSSpeakerSync` / `CtHdaSvc` endpoint sync | Windows multi-endpoint architecture; Linux has one card/clock. |
| Windows `\GPDHDA` raw-verb/DSP-load IOCTL | By design not exposed; debugfs `cmd`/`state` cover read-only diagnostics. |
| `SpeakerMode`, `LineOutConfigOverWrite` (2020-only) | Read by `ctHda.sys` but effect unknown; no action until a trace. |
| `LineOutMaxVolume`, `LineOutEx*_MaxVolume` | Dead keys in both packages; do not implement. |
| `Mic2`, `FPMic1`, `LineOutEx`, codec-0 `DigitalOut` endpoints | Generic INF interfaces; whether the ZxR exposes them is not proven. Verify per-card endpoint enumeration before adding devices (02 B1/B2/B3). |

---

## 8. Reconciliation with 01–07, 09, 10 and contradictions for wave 2

### 8.1 How the matrix maps to the reports

| Report | Used for |
|---|---|
| 00 | GPIO/pin map, 2020 baseline, pin 0/4 semantics |
| 01 | 2020 driver-only; CD control panel + DDL/DTS APOs; firmware/artefact hashes |
| 02 | INF/registry values, capture defaults, FullRange, pin configs, DBpro MSHDAudio |
| 03 | PE evidence: pin-config writer, PMR1, Port D 10 kΩ, GPIO, HeadphoneAlwaysDual |
| 04 | DSP image, overlay/handshake, row mapping, risk |
| 06 | GPIO/relay sequences, pin 0/4 reset, jack sense, `HeadphoneAlwaysDual` uncertainty |
| 07 | Endpoint formats, rates, Direct exit, DDL/DTS path, WUH 6 ch, ASIO/latency |
| 09 | Test design/coverage; G-16/G-17/G-20 test hygiene, not audio gaps |
| 10 | Install/boot gaps (cross-ref only) |
| 05 | Not present at write time; reconcile when it lands |

### 8.2 Contradictions / corrections found while building the matrix

1. **`LineIn1Topo` does not share `Capture Volume`.** 02 §3.7 says the line-in
   "shares the same Capture Volume (+9 dB)". The code sets the line-in ADC
   `0x08` to fixed 0 dB (`creative_ae9_pcm.c:3268-3272`), independent of the
   mic `Capture Volume`. So the line-in level is already at Windows' 0 dB
   default; the only line-in issue is the mute control's inverted name
   (P2-08). Do not add a line-in volume control on 02's wording.
2. **`PcHMicGain=12` is not necessarily +6 dB.** 02 §3.5/§C3 leaves the scale
   open (0.5 dB vs 1 dB vs raw PGA). Do not numerically align the 10 dB-step
   `Mic Gain` control. The `Mic1Topo_Boost=+30` evidence is the usable one.
3. **Pin 0 is the external DAC reset, not an unknown "live board line".**
   `03` and `00` decode `ExternalDACReset_Pin=0x00010000`; the docs' removal
   rationale is wrong. The card works without the pulse, so do not re-add it
   without a Windows capture; see P1-11.
4. **`FullRangeSpeaker=0x8` is an endpoint/APO input, not a proven DSP
   request.** 02 A2 and 07 §2.2 agree on the declaration; the audible effect
   is medium confidence. Keep P1-03 as "default wrong, verify with a sub
   loopback".
5. **Windows `HeadphoneAlwaysDual=1` versus Linux exclusivity.** 02 §3.1
   interprets it as "keep the headphone path alive/dual"; 03 §6.7 as
   "front + ACM HP simultaneously". **06 §9.2 then finds no obvious `0x0f`
   jack on the ZxR and leaves the mode-3 path unproven.** This is why the
   earlier P0 candidate was withdrawn: the evidence supports a *possible*
   second HP output, not a confirmed one. Find the physical jack and a
   Windows trace before changing routing.
6. **What U Hear is stereo on Linux but 6 ch on Windows only when the encoder
   starts.** 07 §4.2 shows Windows reconfigures the endpoint; docs/ZXR.md's
   "WUH is stereo" describes Linux. Both are true; P1-02 is the driver
   capability, P1-01 the encoder.
7. **Windows `SPDIF-In Direct` up to 96 k is not documented for ZxR.** 07
   §2.4/§3.1 cites the generic control panel; the ZxR manual's Advanced page
   only documents "Play stereo mix to digital output". Treat the 96 k optical
   input as a hardware/rate question (P2-07), not a proven ZxR UI feature.
8. **`02` B1/B2/B3 may be generic INF interfaces.** `Speaker/LineOut/
   LineOutEx/DigitalOut/Mic2/FPMic1/Aux` are registered globally; the ZxR
   pin map disables codec-0 S/PDIF and has no jack mux. Do not add devices
   from the INF alone; verify the per-card endpoint enumeration first.
9. **`04` row mapping is unresolved.** Row 5 (img10+img11, check
   `0x0400008e`) is the hypothesis; row 3 (img6+img7+img8) is the
   feature-complete alternative. P1-07 must stay opt-in until a Windows
   capture or `CodecId_*` read settles it.
10. **Install gaps are outside this matrix but P0 for a clean install.**
    `10` R1–R3/R6/R9: the DKMS install does not ship the binding udev rule,
    `modprobe.d` `zxr=<BDF>`, PipeWire profile/rule, or a firmware check; a
    clean boot can leave the card on `snd_hda_intel`. Fix that before using
    parity tests as acceptance.
11. **SBC/AudioMon model drift.** SBC `zxr.py` `encoder=True`; AudioMon
    `zxr.py` `encoder=False` (unused today). SBC `pages.py:553` still says
    "The ZxR has no speaker setup controls", but `speaker_setup=True` and the
    driver has the controls. Clean up in P2-13.
12. **Default output/layout is unverified.** P1-09 is deliberately marked
    "verify"; do not change the Headphones default on the strength of the
    Windows endpoint format alone. A Windows first-boot registry/endpoint
    read is needed.
13. **`09`'s provisional gaps are mostly test coverage, not new audio
    defects.** G-01..G-15 (untested Direct/5.1/capture/concurrency/suspend) are
    folded into the test wave; G-16 (stale "43/43"), G-17 (stale
    `zxr-linegain-test.py` requiring the removed `Line In Capture Volume`) and
    G-20 (suite not robust while PipeWire holds the PCM) are documentation/test
    hygiene. Do not re-key them as feature gaps here.

### 8.3 Open questions for wave 2

1. Does the ZxR bracket 6.3 mm jack (`0x0f`) physically exist, and does
   Windows drive it at the same time as the ACM jack? 06 §9.2 says there is no
   obvious jack for `0x0f`; find it first. If a trace proves it is a real
   second HP output, reopen as **P0**. (Owner: 06/hardware.)
2. Which Windows DSP row is ZxR (row 5 vs 3)? Capture `GET MASTERCONTROL
   0x0a/0x3a/0x3b` and read `0x3f3b4` on a Windows boot. (04.)
3. Does Windows refresh the DSP image/overlay on every boot or only on driver
   install? (00/04.)
4. What is the fresh Windows `Output Select`/`Speaker Config` and Master
   volume? Read `HKCU\Software\Creative Tech\...` and the endpoint format
   after a clean install. (P1-09.)
5. Does `HeadphoneAlwaysDual=1` also keep the line-out active, or only the two
   HP pins? (02/03/06; see the withdrawn P0 candidate.)
6. Are the DBpro ADC 0x08/0x09 capable of 44.1/88.2/96/192, and does Windows
   expose them? Try `arecord` at each rate; 07 says the AE-9's same ADC does.
   (P2-07.)
7. Does the ZxR Advanced page actually show `SPDIF-In Direct`/`SPDIF-Out
   Direct`/`bit-matched recording`, or only "Play stereo mix"? (07/manual.)
8. Is 6-ch 88.2/96 correct on Linux, or should it be restricted to 44.1/48
   like Windows' `MultichannelBasicRatesOnly=2`? (P1-12.)
9. Does `PcHMicGain=12` mean +6 dB, +12 dB, or a PGA step? (02 C3.)
10. Which 05 findings change P1-11/P1-07/P2-01? Reconcile when 05 lands; 06
    and 09 are already folded in above.

---

## 9. Proposed fix-wave order (for the wave board)

| Wave | Items | Rationale |
|---|---|---|
| **Wave 2A — cheap P1 defaults** | P1-03, P1-05, P1-09 (after verify), P2-03, P2-08, P2-16 | Small driver/UI changes; no P0 rescue work is needed. |
| **Wave 2B — P1 streaming/encoder** | P1-01, P1-02, P1-06, P1-08, P1-12 | Larger; P1-01 can start as a userspace 6-ch monitor tap while P1-02 is designed. |
| **Wave 2C — UI/independent** | P1-04, P1-10, P2-09..P2-13, P2-17 | Independent of the encoder work; can run in parallel with 2B. |
| **Wave 3 — DSP/GPIO deep parity** | P1-07, P1-11, P2-01/02/05/06, P2-18 | High risk; only with a Windows capture and a module-param gate. |

Each item's test should be added to `tests/zxr-testsuite.sh` (driver),
`sbae9-sbc` tests (SBC) or `audiomon` tests (AudioMon) before the fix, per
`docs/zxr-v2/README.md`.

---

## 10. Evidence appendix (commands and offsets)

Read-only commands used for the Linux inventory:

```sh
amixer -c ZxR scontrols
amixer -c ZxR contents
amixer -c ZxR cget name='ACM 600 Ohm Gain'
amixer -c ZxR cget name='Output Select'
amixer -c ZxR cget name='Speaker Config'
amixer -c ZxR cget name='Direct Output'
amixer -c ZxR cget name='Capture Volume'
amixer -c ZxR cget name='Mic Gain Capture Volume'
amixer -c ZxR cget name='Full-Range Front Speakers'
amixer -c ZxR cget name='Full-Range Rear Speakers'
amixer -c ZxR cget name='Rear RCA In Mute Switch'
cat /proc/asound/ZxR/pcm*/info
cat /proc/asound/ZxR/pcm0c/sub0/hw_params
lspci -nnk -d 1102:0012
modinfo -F version snd_hda_codec_creative_ae9
```

Windows evidence offsets (file offsets in
`cd/Audio/program files/Creative/Sound Blaster Z-Series/Sound Blaster
Z-Series Control Panel/en-US/SBZ.resources.dll`):

| String | Offset |
|---|---:|
| `No Encoder` | 0x0e811 |
| `Dolby Digital Live` | 0x0e91e |
| `DTS Connect` | 0x0eadb |
| `DTS Neo:PC` | 0x0ed21 |
| `Play stereo mix to digital output` | 0x09f70 |
| `Speaker Calibration` | 0x6bba9 |
| `Crossover Frequency` | 0x65d1b |
| `Configure Hot Keys...` | 0x75985 |
| `Enable All Hot Keys` | 0x76b1d |
| `Full-Range Speakers:` | 0x7c218 |
| `Normal Gain (32/300 ohm headphones)` | 0x7c577 |
| `High Gain (600 ohm headphones)` | 0x7c643 |
| `Always set to high gain when in headphones configuration` | 0x7c889 |
| `Invert speaker polarity` | 0x7de5f |
| `Are you sure you want to set to high gain?` | 0x692f5 |

INF lines are for the 2020 `ctHda.inf` (1347 lines); manual line numbers are
for the English `Manual.pdf` text extraction (2194 lines). 03/04/07 line
references are in their own reports.
