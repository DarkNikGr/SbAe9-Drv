# 02b — Z-family control matrix for the Linux driver

Workstream 2b. Read-only: no driver source was edited, no QEMU/VM was run.
This file is the only output. It builds on `02-command.md`, the current
`cards/z/` tree and the target layout in `05-z-family-plan.md`.

Status: **mix of implemented and planned**.

- `ZxR` control names/ranges/defaults below are read from the current
  `cards/z/zxr/*` source. They are the reference.
- `Z`, `Zx`, `Z SE` lists are the **target** matrix. Their descriptors exist
  in `cards/z/z_cards.c`, but the current probe still routes every non-ZxR
  card through the AE paths (`creative_core.c:4091-4110`, `:4152`). Do not
  treat the current tree as Z/Zx/Z SE support.
- Where a name/range is not proven for a card it is marked **[?]**.

Confidence: **[E]** observed in source/app data; **[D]** derived from a shown
decode; **[?]** unknown/hardware-dependent.

## 0. Correction to `02-command.md` §3.4

`02-command.md` called `PresetConfig.VoiceEq` “voicing EQ / speaker voicing”.
That is **wrong**. The string `"VoiceEq"` selects `MicEqPresetService`:

- `Creative.Platform.Storage.dll`, `PresetServicePool::ChoosePresetService`
  RVA `0x8388`: string `"VoiceEq"` at `#US 0x7000131e` → `newobj
  MicEqPresetService` (`MethodDef 0x0600044b`).
- `Creative.SBConnect.UI.Framework.dll`,
  `BaseMicrophonePageViewModel::QueryFeatures` RVA `0x3bf34` also reads
  `"VoiceEq"`.

So `VoiceEq` is the **microphone EQ preset block** (8 bands, 31–4000 Hz,
`Preset1..Preset10` + `PresetDM1`), matching `etPresetMicEQ` (Flat,
Preset1..10, DM-1). It is not `VoicingEQFeature`/`resEQSpeakerVoicing`.
The rest of `02b` uses that meaning.

---

## 1. Current probe/control wiring status

| Item | Current state | Evidence |
| --- | --- | --- |
| Z descriptors | present for Z (3 IDs), Zx, Z SE, ZxR | `cards/z/z_cards.c:45-103` |
| Z binding | **not bound**; `z_family.c` includes the ZxR unit and `z/z.c` only | `cards/z/z_family.c`; `z/z.c:1-8` |
| ZxR controls | added by `zxr_add_controls()` / `zxr_add_playback_controls()` | `creative_core.c:4091`, `:4152` |
| non-ZxR path | currently `ae_controls_add()`, `creative_fx_controls_add()`, `ae_cv_controls_add()` | `creative_core.c:4093-4110` |
| PCM | ZxR has `pcm_init` op; Z path has no `z_pcm.c` yet | `creative_core.c:4078-4079`; `cards/z/zxr/zxr_pcm.c` |
| target files | `z_core.c`, `z_pcm.c`, `z_seq.c`, `z_fx.c`, `z.h`, `z_family.c`; `z/zx/`, `z/zse/` not created | `05-z-family-plan.md` §2 |

**Blocker:** the non-ZxR branch is the AE branch today. Adding Z cards without
changing `creative_core.c` would expose AE names such as `Head Unit Output`
and `DAC Filter` on a Z card. The table below is the required target.

---

## 2. ALSA mixer controls

The `#` column is a row reference, not a `numid` order or a per-card count;
the ordered list is §5. Rows marked `Z3` do not exist on ZxR and vice versa.

Legend for “Presence”:

- `all` — family-shared by ZxR, Z, Zx, Z SE.
- `ZxR` — only on ZxR (card-only).
- `Z3` — Z, Zx, Z SE only (not ZxR).
- `all*` — shared code, but a hardware sub-feature is card-dependent; see note.
- `—` — not present.

Legend for “Kind”: `M` = mixer element; `O` = output switch (mixer enum or
relay); `J` = jack/read-only presence; `P` = PCM device (see §3); `H` =
host-only/app data (no driver control).

### 2.1 Output, volume, capture and jack

| # | ALSA name | Type | Range / items | Default | Kind | Presence | Owner |
| ---: | --- | --- | --- | --- | --- | --- | --- |
| 1 | `Optical Out Playback Switch` | BOOLEAN | 0/1 | 1 | M | all* | `z_pcm.c` |
| 2 | `Optical Out Mirror Switch` | BOOLEAN | 0/1 | 0 | M | all* | `z_pcm.c` |
| 3 | `Master Playback Volume` | INTEGER, 2 ch | 0..90, 1 dB/step, TLV −90..0 dB | 54 (−36 dB) | M | all | `z_core.c` |
| 4 | `Master Playback Switch` | BOOLEAN | 0/1 (1 = unmuted) | 1 | M | all | `z_core.c` |
| 5 | `Mic Gain Capture Volume` | INTEGER, 1 ch | 0..3, 10 dB/step | 3 (+30 dB) | M | all | `z_core.c` |
| 6 | `Capture Volume` | INTEGER, 2 ch | 0..99, 1 dB/step, TLV −90..+9 dB | 93 (+3 dB) | M | all | `z_core.c` |
| 7 | `Capture Switch` | BOOLEAN | 0/1 | 1 | M | all | `z_core.c` |
| 8 | `Rear RCA In Mute Switch` | BOOLEAN | 0/1; **1 = unmuted** (name is inverted) | 1 | M | ZxR | `zxr/zxr.c` |
| 9 | `Output Select` | ENUMERATED | ZxR: `Headphones`, `Speakers`, `Direct Stereo`; Z3: `Headphones`, `Speakers` | `Headphones` | O | all | `z_core.c` |
| 10 | `Direct Output` | ENUMERATED | `Headphones`, `Speakers` | `Speakers` (inactive until Direct) | O | ZxR | `z_core.c` |
| 11 | `Headphone Jack` | BOOLEAN, RO | 0/1 (pin sense) | pin-dependent | J | ZxR proven; Z3 [?] | `zxr/zxr.c` / `z_core.c` |
| 12 | `ACM 600 Ohm Gain` | BOOLEAN | 0/1 | 0 | O | ZxR | `zxr/zxr.c` |
| 13 | `Mic Monitor Playback Switch` | BOOLEAN | 0/1 | 0 | M | all* | `z_core.c` |
| 14 | `Mic Monitor Playback Volume` | INTEGER, 1 ch | 0..100 | 100 | M | all* | `z_core.c` |
| 15 | `Input Select` (planned name) | ENUMERATED | Z3: front mic / front aux / rear line-in (3); not exposed on ZxR (1 hardware mux) | [?] | M | Z3 | `z_core.c` + `z/z.c` |

Notes:

- `Optical Out *` exist on ZxR only when the DBpro/optical path is available
  (`creative_spdif_add_controls()`, `cards/common/pcm.c:882-892`,
  `cards/z/zxr/zxr_pcm.c:1039`). For Z/Zx/Z SE they are the planned
  main-codec S/PDIF equivalent. Defaults are the `spdif_out=true`,
  `optical_mirror=false` globals (`cards/common/pcm.c:708`, `:717`).
- `Rear RCA In Mute Switch` is DBpro PCM 6 only; 1 means the pin is enabled
  (unmuted), despite the name (`zxr_core.c:1810-1866`).
- `Output Select` Direct Stereo is only added on `CREATIVE_CAP_DIRECT`
  (ZxR). Z/Zx/Z SE hardware Direct is [?].
- `Input Select` is not in the current source; it is required by the
  Z/Zx/Z SE 3-source mux (`SupportedMultiplexInputs=0x7`, 02 §4.2). Do not
  call it `Multipurpose Input Select`; that is the AE name.
- `Headphone Jack` is the ZxR ACM pin 0xf9 sense. Z/Zx/Z SE jack detection
  is not proven; `Z_CAP_FP_DETECT` is front-panel detect, not HP jack. If Zx
  is confirmed, its ACM jack belongs in `cards/z/zx/zx.c`, not `z_core.c`.
- `Mic Monitor` is `CREATIVE_CAP_MIC_MON` on AE, but `Z_COMMON_CAPS` does not
  set it. The ZxR loopback is proven; Z/Zx/Z SE loopback hardware is [?].
- `ACM 600 Ohm Gain` is the ZxR GPIO 1 relay, not a gain stage. Z/Zx/Z SE
  do not have `Z_CAP_600OHM` in `z_cards.c`.

### 2.2 CrystalVoice / InFX (microphone)

Added in this order, after the capture group (`zxr_infx_controls[]`,
`cards/z/zxr/zxr_infx.c:408-431`).

| # | ALSA name | Type | Range / items | Default | Kind | Presence | Owner |
| ---: | --- | --- | --- | --- | --- | --- | --- |
| 16 | `Enable InFX Capture Switch` | BOOLEAN | 0/1 | 0 | M | all | `z_fx.c` |
| 17 | `Noise Reduction Capture Switch` | BOOLEAN | 0/1 | 1 | M | all | `z_fx.c` |
| 18 | `Noise Reduction Capture Volume` | INTEGER | 0..100 | 50 | M | all | `z_fx.c` |
| 19 | `Acoustic Echo Cancellation Capture Switch` | BOOLEAN | 0/1 | 1 | M | all | `z_fx.c` |
| 20 | `Mic Smart Volume Capture Switch` | BOOLEAN | 0/1 | 0 | M | all | `z_fx.c` |
| 21 | `Mic Smart Volume Capture Volume` | INTEGER | 0..100 | 74 | M | all | `z_fx.c` |
| 22 | `Voice Focus Capture Switch` | BOOLEAN | 0/1 | 0 | M | all* | `z_fx.c` |
| 23 | `Voice Focus Capture Volume` | INTEGER | 20..180 (degrees) | 30 | M | all* | `z_fx.c` |
| 24 | `Voice Morphing Capture Switch` | BOOLEAN | 0/1 | 0 | M | all | `z_fx.c` |
| 25 | `Voice Morphing Preset Capture Enum` | ENUMERATED | 18 items: `Neutral`, `Male`, `Female`, `Kid`, `Elderly`, `Deep Voice`, `From Up North`, `Unstable`, `Emo`, `Elf`, `Dwarf`, `Demon`, `Infiltrator`, `Brute`, `Orc`, `Marine`, `Chipmunk`, `Robot` | 0 (`Neutral`) | M | all | `z_fx.c` |
| 26 | `Mic EQ Capture Switch` | BOOLEAN | 0/1 | 0 | M | all | `z_fx.c` |
| 27 | `Mic EQ Band 0 Capture Volume` | INTEGER | −120..120, step 1 (0.1 dB), TLV −12..+12 dB | 0 | M | all | `z_fx.c` |
| 28 | `Mic EQ Band 1 Capture Volume` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 29 | `Mic EQ Band 2 Capture Volume` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 30 | `Mic EQ Band 3 Capture Volume` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 31 | `Mic EQ Band 4 Capture Volume` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 32 | `Mic EQ Band 5 Capture Volume` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 33 | `Mic EQ Band 6 Capture Volume` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 34 | `Mic EQ Band 7 Capture Volume` | INTEGER | same | 0 | M | all | `z_fx.c` |

`Voice Focus` is the mic-array/beam control. The code is family-shared, but
whether Z/Zx/Z SE boards have a mic array is **[?]**; the 2020 INF does not
settle it. `Mic EQ` is family-shared; only Z/Z SE carry Command `VoiceEq`
presets (11), Zx/ZxR carry none (see §4).

### 2.3 SBX, EQ, Scout and speaker-config effects

Added before `Output Select` (`zxr_outfx_params[]`,
`cards/z/zxr/zxr_outfx.c:109-193`; ranges `:227-241`). All are family-shared.

| # | ALSA name | Type | Range / items | Default | Kind | Presence | Owner |
| ---: | --- | --- | --- | --- | --- | --- | --- |
| 35 | `FX Surround Switch` | BOOLEAN | 0/1 | 1 | M | all | `z_fx.c` |
| 36 | `FX Surround Volume` | INTEGER | 0..100 | 67 | M | all | `z_fx.c` |
| 37 | `FX Dialog Plus Switch` | BOOLEAN | 0/1 | 0 | M | all | `z_fx.c` |
| 38 | `FX Dialog Plus Volume` | INTEGER | 0..100 | 50 | M | all | `z_fx.c` |
| 39 | `FX Smart Volume Switch` | BOOLEAN | 0/1 | 1 | M | all | `z_fx.c` |
| 40 | `FX Smart Volume Volume` | INTEGER | 0..100 | 74 | M | all | `z_fx.c` |
| 41 | `FX Smart Volume Mode` | ENUMERATED | `Normal`, `Loud`, `Night` | `Normal` | M | all | `z_fx.c` |
| 42 | `FX Crystalizer Switch` | BOOLEAN | 0/1 | 1 | M | all | `z_fx.c` |
| 43 | `FX Crystalizer Volume` | INTEGER | 0..100 | 65 | M | all | `z_fx.c` |
| 44 | `EQ Switch` | BOOLEAN | 0/1 | 0 | M | all | `z_fx.c` |
| 45 | `EQ Pre-gain Volume` | INTEGER | −120..120, step 1 (0.1 dB), TLV −12..+12 dB | 0 | M | all | `z_fx.c` |
| 46 | `EQ 31Hz Volume` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 47 | `EQ 62Hz Volume` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 48 | `EQ 125Hz Volume` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 49 | `EQ 250Hz Volume` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 50 | `EQ 500Hz Volume` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 51 | `EQ 1kHz Volume` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 52 | `EQ 2kHz Volume` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 53 | `EQ 4kHz Volume` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 54 | `EQ 8kHz Volume` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 55 | `EQ 16kHz Volume` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 56 | `FX Bass Crossover (10 Hz)` | INTEGER | 1..100 = 10..1000 Hz, step 1 (10 Hz) | 8 = 80 Hz | M | all | `z_fx.c` |
| 57 | `FX Bass Switch` | BOOLEAN | 0/1 | 1 | M | all | `z_fx.c` |
| 58 | `FX Bass Volume` | INTEGER | 0..100 | 10 | M | all | `z_fx.c` |
| 59 | `SBX Switch` | BOOLEAN | 0/1 | 0 | M | all | `z_fx.c` |
| 60 | `EQ Preset` | ENUMERATED | `Flat`, `Acoustic`, `Classical`, `Country`, `Dance`, `Jazz`, `New Age`, `Pop`, `Rock`, `Vocal`, `Custom` | 0 (`Flat`) | M | all | `z_fx.c` |
| 61 | `Speaker Config` | ENUMERATED | `2.0`, `2.1`, `4.0`, `4.1`, `5.1` | 0 (`2.0`) | O | all | `z_fx.c` |
| 62 | `Scout Mode` | BOOLEAN | 0/1 | 0 | M | all | `z_fx.c` |

The driver `EQ Preset` list is **not** the 35 Command presets. The driver has
10 fixed CA0132 curves + `Custom` (`zxr_eq_curves[]`,
`cards/z/zxr/zxr_outfx.c:207-220`). Command's 35 JSON presets are app data;
the app writes band values/`Custom`, or maps its own preset to the nearest
driver preset. Do not claim a 35-item ALSA enum.

### 2.4 Speaker setup

Added after `Mic Monitor` (`zxr_add_speaker_controls()`,
`cards/z/zxr/zxr_outfx.c:1051-1078`). All family-shared; the base delay and
the remaining SPDIF/EQ data are card-specific.

| # | ALSA name | Type | Range / items | Default | Kind | Presence | Owner |
| ---: | --- | --- | --- | --- | --- | --- | --- |
| 63 | `Speaker Level Front L Volume` | INTEGER | −12..+12 dB, 1 dB step, TLV | 0 | M | all | `z_fx.c` |
| 64 | `Speaker Level Front R Volume` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 65 | `Speaker Level Center Volume` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 66 | `Speaker Level Sub Volume` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 67 | `Speaker Level Rear L Volume` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 68 | `Speaker Level Rear R Volume` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 69 | `Speaker Distance Front L` | INTEGER | 0..500 cm, step 1 | 0 (above base) | M | all | `z_fx.c` |
| 70 | `Speaker Distance Front R` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 71 | `Speaker Distance Center` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 72 | `Speaker Distance Sub` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 73 | `Speaker Distance Rear L` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 74 | `Speaker Distance Rear R` | INTEGER | same | 0 | M | all | `z_fx.c` |
| 75 | `Bass Redirect Switch` | BOOLEAN | 0/1 | 0 | M | all | `z_fx.c` |
| 76 | `Bass Redirect Crossover` | INTEGER | 10..1000 Hz, step 10 | 80 Hz | M | all | `z_fx.c` |
| 77 | `Full-Range Front Speakers` | BOOLEAN | 0/1 | 0 | M | all | `z_fx.c` |
| 78 | `Full-Range Rear Speakers` | BOOLEAN | 0/1 | 0 | M | all | `z_fx.c` |
| 79 | `Bass Redirect Sub Boost Switch` | BOOLEAN | 0/1 | 0 | M | all | `z_fx.c` |
| 80 | `Speaker EQ Switch` | BOOLEAN | 0/1 | 0 | M | all | `z_fx.c` |
| 81 | `Speaker Polarity Invert Front L Switch` | BOOLEAN | 0/1 | 0 | M | all | `z_fx.c` |
| 82 | `Speaker Polarity Invert Front R Switch` | BOOLEAN | 0/1 | 0 | M | all | `z_fx.c` |
| 83 | `Speaker Polarity Invert Center Switch` | BOOLEAN | 0/1 | 0 | M | all | `z_fx.c` |
| 84 | `Speaker Polarity Invert Sub Switch` | BOOLEAN | 0/1 | 0 | M | all | `z_fx.c` |
| 85 | `Speaker Polarity Invert Rear L Switch` | BOOLEAN | 0/1 | 0 | M | all | `z_fx.c` |
| 86 | `Speaker Polarity Invert Rear R Switch` | BOOLEAN | 0/1 | 0 | M | all | `z_fx.c` |

Speaker distance is **relative** to the firmware base: ZxR = 220 µs on
C/Sub/Rear (`ZXR_SPK_DELAY_US`, `zxr_outfx.c:49`); Z/Zx/Z SE =
198 µs front (`ctHda.inf:911-923`). Do not send “0 cm” as “no delay” on
ZxR.

### 2.5 Optical IEC958 and card model

| Name | Type / iface | Range | Default | Kind | Presence | Owner |
| --- | --- | --- | --- | --- | --- | --- |
| `IEC958 Playback Default` | IEC958, iface PCM, device 4 | AES0–3 | AES0 `CON_NOT_COPYRIGHT` | P | ZxR; Z3 planned optical | `z_pcm.c` / `cards/common/pcm.c` |
| `IEC958 Playback Con Mask` | IEC958, iface PCM, device 4, RO | AES0 bits | — | P | ZxR; Z3 planned optical | `z_pcm.c` / `cards/common/pcm.c` |
| `Card Model` | ENUMERATED, iface CARD, 1 item, RO | item = `Sound Blaster Z`, `Zx`, `Z SE`, `ZxR` | 0 | CARD/RO | all | `creative_core.c:3280-3290` |

`Card Model` is added last in the probe and is also visible on ZxR
(`creative_core.c:4147`). It is one item, not the control’s card-name enum.
The ZxR string is `"Sound Blaster ZxR"`; Z is `"Sound Blaster Z"`; etc.
Because it is `SNDRV_CTL_ELEM_IFACE_CARD`, it is not one of the 85 mixer
elements; some `amixer` versions omit iface-CARD items from `scontrols` and
all show it in `amixer contents` (listed separately in §5.1).

---

## 3. PCM devices

### 3.1 ZxR (current source)

| PCM | Name | Direction | Channels / formats / rates | Notes |
| ---: | --- | --- | --- | --- |
| 0 | `ZxR ACM` | playback + capture | 2 or 6 ch playback; 2 ch capture; S16/S32, 24 msbits; 44.1/48/88.2/96 kHz; playback also 192 kHz; 6 ch ≤ 96 kHz | processed DSP output; also mic capture |
| 1 | `ZxR Direct Stereo` | playback | 2 ch; S16/S32; 44.1–192 kHz | DSP bypass; only with `CREATIVE_CAP_DIRECT` |
| 2 | `ZxR What U Hear` | capture | 2 or 6 ch; S32; 48 kHz only | `CREATIVE_XCAP_WUH` |
| 3 | `Sound Blaster ZxR DBpro Optical In` | capture | 2 ch; 44.1–96 kHz | DBpro codec 2 ADC 0x09 / pin 0x0e |
| 4 | `Sound Blaster ZxR DBpro Optical Out` | playback | 2 ch; 44.1–96 kHz | DBpro optical; IEC958 controls |
| 5 | `Sound Blaster ZxR DBpro Optical Passthrough` | playback | 2 ch; S16 only; 44.1–96 kHz | marks stream non-audio (AC-3/DTS) |
| 6 | `Sound Blaster ZxR DBpro Rear RCA In` | capture | 2 ch; 44.1–96 kHz | DBpro ADC 0x08 / pin 0x11 |

Source: `zxr_pcm.c:914-1074`; xcap descriptors `:1190-1202`; warnings for
DBpro absence `:979-999`; PCM 3/6 are not registered when the DBpro is absent
at probe. SBC expects PCM 3 = optical in and PCM 6 = rear RCA on the ZxR
(`sbc/sbcommand/zxr.py` `_ZXR_INPUT_DEVICES`).

### 3.2 Z / Zx / Z SE (target, planned)

The family framework is `z_pcm.c`; the main-codec optical descriptors belong
in `z/z_pcm.c` (05 plan §2). Proposed numbering keeps the shared map:

| PCM | Name (proposed) | Direction | Notes |
| ---: | --- | --- | --- |
| 0 | `Sound Blaster Z` / `... Zx` / `... Z SE` | playback + capture | analog playback + mic; 2/6 ch, 44.1–192 kHz [?] |
| 1 | — | — | Direct Stereo reserved for ZxR only; absent on Z3 until hardware proves Direct |
| 2 | `... What U Hear` | capture | 48 kHz, 2/6 ch, S32 |
| 3 | `... Optical In` | capture | main-codec S/PDIF in (pins 0x0c/0x0d/0x0e) |
| 4 | `... Optical Out` | playback | main-codec S/PDIF out; IEC958 |
| 5 | `... Optical Passthrough` | playback | main-codec passthrough; **[?]** whether Z3 supports a separate passthrough stream |
| 6 | — | — | DBpro rear RCA only; absent |

For Z/Zx/Z SE the `Optical Out` path is the CA0132 main codec, not DBpro
(`Z_CAP_MAIN_OPTICAL` in `z_cards.c`; `UseSPDIFDAC=1`, `UseAltDACMapping=1`).
The exact PCM numbers/names for Z3 are **[D]/[?]** until `z/z_pcm.c` exists.
Do not use `AE-9 Analog`/`AE-7 Analog` names on any Z card.

---

## 4. Profiles, EQ and preset sets

### 4.1 Command profile set (25, generic app data)

Path: `sbcommand_x/commonappdata/Creative/SBCommand/Product/{Z,Zx,ZSE,ZxR}/Profiles/*.json`,
25 files, identical after the `Product` normalisation (02 §3.1/§3.3).

```text
AdventureAndAction, ApexLegend, ArenaOfValor, BaseProfile, Battlefield1,
CallOfDuty, Cinema, Concert, CounterStrike, Dota2, Fortnite, FPS, Gaming,
LeagueOfLegends, MetalGearSolidVThePhantomPain, Night, Overwatch,
PlayerUnknown, ProjectCars, Racing, RealTimeStrategy, RocketLeague, RPG,
Stadium, TheWitcher3WildHunt
```

Each profile has `Settings[2]` for Type 0 (headphone) and 1 (speakers), and
only seven blocks: `Surround`, `Crystalizer`, `Bass`, `SVM`, `DialogPlus`,
`Scout`, `SBXMaster`. `BaseProfile` Type 4 default: all effects enabled
except Scout; levels 0; `Bass.XOver=80`; `SubWooferGain=false`; SVM mode 0.
`02-command.md:322-336` has the exact JSON.

### 4.2 Command EQ set (35, generic app data)

Path: `.../Product/{Z,Zx,ZSE,ZxR}/Presets/EQ/*.json`, 35 files, identical
after `Product` normalisation (02 §3.2/§3.3).

```text
Acoustic, AdventureAndAction, ApexLegend, ArenaOfValor, Battlefield1,
CallofDutyInfiniteWarfare, Cinema, Classical, Concert, CounterStrike,
Country, Dance, Dota2, Flat, Fortnite, FPS, Gaming, HipHop, Jazz,
LeagueOfLegends, MetalGearSolidVThePhantomPain, Night, Overwatch,
PlayerUnknown, Pop, ProjectCars, Racing, RealTimeStrategy, RnB,
RocketLeague, Rock, RPG, Stadium, TheWitcher3WildHunt, Vocal
```

Each has `Settings[2]` for Speaker and Headphone, 10 bands at 31, 62, 125,
250, 500, 1k, 2k, 4k, 8k, 16k Hz, `PreAmp=0.0`. This is **not** the driver
`EQ Preset` enum in §2.3; it is app data.

### 4.3 `PresetConfig.json` (not generic)

Path: `.../Product/{Z,Zx,ZSE,ZxR}/PresetConfig.json`.

| Block | Z | Zx | Z SE | ZxR | Meaning |
| --- | --- | --- | --- | --- | --- |
| `VoiceFx` | 18 | 18 | 18 | 18 | voice-morph presets, `95/0a..12` |
| `Eax3` | 7 | 7 | 7 | 7 | EAX3 app data; 2020 ZxR driver has no EAX3 |
| `VoiceEq` | 11 | 0 | 11 | 0 | **microphone EQ** presets, §0 |

Line numbers in the shipped JSON: `VoiceFx` at line 3, `Eax3` at 763,
`VoiceEq` at 1054 (Z/Z SE only). The 18 VoiceFx names are `Neutral`, `Male`,
`Female`, `Kid`, `Elderly`, `DeepVoice`, `FromUpNorth`, `Unstable`, `Emo`,
`Elf`, `Dwarf`, `Demon`, `Infiltrator`, `Brute`, `Orc`, `Marine`,
`Chipmunk`, `Robot`. The 11 `VoiceEq` IDs are `Preset1..Preset10` plus
`PresetDM1`, 8 bands at 31, 62, 125, 250, 500, 1000, 2000, 4000 Hz.

### 4.4 Z SE `SpeakerEqConfigs`

Path: `.../Product/ZSE/SpeakerEqConfigs/*.cfg`, 33 files. Only Z SE among
Z has this directory; the files are byte-identical to AE5/AE5Plus/AE7/AE9/AE9PE
(02 §3.5). Contents are model/order mappings, e.g.:

```text
model Creative Aurvana Air
order 50
```

This is an app-side headphone-model/SpeakerEQ list, not an ALSA control and
not a 10-band curve. The driver currently exposes only
`Speaker EQ Switch`; no model-select ALSA control exists.

### 4.5 SBX / Scout / CrystalVoice / Mic EQ / speaker setup availability

| Feature | Z | Zx | Z SE | ZxR | Evidence |
| --- | --- | --- | --- | --- | --- |
| SBX (Surround, Crystalizer, Dialog+, SVM, X-Bass) | yes | yes | yes | yes | `Z_COMMON_CAPS` has `CREATIVE_CAP_SBX`; controls §2.3 |
| Scout | yes | yes | yes | yes | `Z_COMMON_CAPS` / `Scout Mode` |
| CrystalVoice block (`CV`) | yes | yes | yes | yes | `CREATIVE_CAP_CV` |
| Voice Focus / mic array | [?] | [?] | [?] | yes | code shared; hardware array not proven on Z3 |
| Mic EQ (8 bands) | yes | yes | yes | yes | code shared; §2.2 |
| Mic EQ presets (`VoiceEq`) | 11 | 0 | 11 | 0 | §4.3 |
| Speaker setup (level/distance/polarity/bass redirect) | yes | yes | yes | yes | `CREATIVE_CAP_SPK_SETUP` |
| Mic monitor (DSP loopback) | [?] | [?] | [?] | yes | ZxR proven; `Z_COMMON_CAPS` has no `CREATIVE_CAP_MIC_MON` |
| Speaker EQ model list | no | no | 33 files | no | §4.4; app-side |
| Direct Stereo | [?] | [?] | [?] | yes | `CREATIVE_CAP_DIRECT` only ZxR |
| 600 Ω relay | no | no | no | yes | `Z_CAP_600OHM` only ZxR |
| DBpro optical/RCA | no | no | no | yes | `Z_CAP_DBPRO` only ZxR |
| Input mux (3 sources) | yes | yes | yes | 1 source | INF `SupportedMultiplexInputs`; `Input Select` needed |
| LED/lighting | no | no | no | no | Command `IsLightingSupported` only AE5/AE5Plus; no ALSA LED |

### 4.6 Card-only vs family-shared

| Item | Family-shared (all four) | Card-only |
| --- | --- | --- |
| Master volume/switch, capture, InFX, OutFX, speaker setup, Scout, SBX, Mic EQ, Output Select | yes | — |
| Mic monitor | all* (ZxR proven; Z3 loopback [?]) | — |
| `Direct Output` | — | ZxR (`CAP_DIRECT`) |
| `ACM 600 Ohm Gain` | — | ZxR (`Z_CAP_600OHM`, GPIO 1) |
| `Headphone Jack` | — | ZxR proven; Z3 [?] |
| `Rear RCA In Mute Switch` | — | ZxR (DBpro RCA PCM 6) |
| `Input Select` | — | Z/Zx/Z SE (3 mux); ZxR has 1 |
| `Speaker EQ` model list | — | Z SE (33 app files) |
| `VoiceEq` mic-EQ presets | — | Z/Z SE (11 app presets) |
| Direct Stereo / PCM 1 | — | ZxR |
| DBpro PCM 3/6 | — | ZxR |
| Optical PCM 3/4/5 | family (main-codec vs DBpro path) | ZxR path DBpro; Z3 path main codec |
| `Speaker Distance` base | family control | ZxR 220 µs; Z3 198 µs |
| Line-out max clamp | — | Z/Zx/Z SE −1 dB (`LineOutEx*_MaxVolume`); ZxR none |
| 600 Ω, DBpro, I²S/ASI | — | ZxR (`zxr.c`, `zxr_pcm.c`) |

### 4.7 Host-only / app-only

| Item | Why not an ALSA mixer control | Where it belongs |
| --- | --- | --- |
| Encoder / DDL / DTS | Windows endpoint/`IEncoderLibrary`; driver only carries presence IDs and the non-audio stream | `sbc` encoder/DDL bridge; PCM 5 only |
| Mixer faders | WASAPI/endpoint volume; no SoundCore/SCP level | host app |
| Command profiles (25) | app JSON; commits effect values through the mixer | generic app data |
| Command EQ presets (35) | app JSON; driver has only 10 curves + `Custom` | generic app data |
| `VoiceEq` mic-EQ presets (11) | app JSON; no driver preset selector | Z/Z SE app data |
| `SpeakerEqConfigs` model list (33) | app JSON/ini; driver has only the enable/bypass bit | Z SE app data |
| LED/lighting | Command’s HID path is AE5/AE5Plus only; no Z control in 3.4.98 | hardware/out of scope |
| `Headphone Gain` (AE enum) | AE host/DAC trim, not a Z control | AE only |

---

## 5. Golden `amixer scontrols` lists

`amixer scontrols` prints the mixer elements in `numid` order. The order
below is the order the current probe adds them: optical controls first (PCM
init), then the core/ZxR block, the effect block, output/monitor, speaker
tuning, then `Headphone Jack` and `Master Playback Switch` last. `Card Model`
is added between the core and effect blocks but is iface CARD, so it is listed
separately.

### 5.1 ZxR (85 `scontrols` + `Card Model`, current source)

Conditional: the two `Optical Out *` mixer elements and the PCM 3/4/5/6
devices exist only when the DBpro/optical path is available;
`Headphone Jack`/`Direct Output` exist with the ZxR ACM/Direct caps.

```text
Simple mixer control 'Optical Out Playback Switch',0
Simple mixer control 'Optical Out Mirror Switch',0
Simple mixer control 'Master Playback Volume',0
Simple mixer control 'Mic Gain Capture Volume',0
Simple mixer control 'Capture Volume',0
Simple mixer control 'Capture Switch',0
Simple mixer control 'Rear RCA In Mute Switch',0
Simple mixer control 'Enable InFX Capture Switch',0
Simple mixer control 'Noise Reduction Capture Switch',0
Simple mixer control 'Noise Reduction Capture Volume',0
Simple mixer control 'Acoustic Echo Cancellation Capture Switch',0
Simple mixer control 'Mic Smart Volume Capture Switch',0
Simple mixer control 'Mic Smart Volume Capture Volume',0
Simple mixer control 'Voice Focus Capture Switch',0
Simple mixer control 'Voice Focus Capture Volume',0
Simple mixer control 'Voice Morphing Capture Switch',0
Simple mixer control 'Voice Morphing Preset Capture Enum',0
Simple mixer control 'Mic EQ Capture Switch',0
Simple mixer control 'Mic EQ Band 0 Capture Volume',0
Simple mixer control 'Mic EQ Band 1 Capture Volume',0
Simple mixer control 'Mic EQ Band 2 Capture Volume',0
Simple mixer control 'Mic EQ Band 3 Capture Volume',0
Simple mixer control 'Mic EQ Band 4 Capture Volume',0
Simple mixer control 'Mic EQ Band 5 Capture Volume',0
Simple mixer control 'Mic EQ Band 6 Capture Volume',0
Simple mixer control 'Mic EQ Band 7 Capture Volume',0
Simple mixer control 'ACM 600 Ohm Gain',0
Simple mixer control 'FX Surround Switch',0
Simple mixer control 'FX Surround Volume',0
Simple mixer control 'FX Dialog Plus Switch',0
Simple mixer control 'FX Dialog Plus Volume',0
Simple mixer control 'FX Smart Volume Switch',0
Simple mixer control 'FX Smart Volume Volume',0
Simple mixer control 'FX Smart Volume Mode',0
Simple mixer control 'FX Crystalizer Switch',0
Simple mixer control 'FX Crystalizer Volume',0
Simple mixer control 'EQ Switch',0
Simple mixer control 'EQ Pre-gain Volume',0
Simple mixer control 'EQ 31Hz Volume',0
Simple mixer control 'EQ 62Hz Volume',0
Simple mixer control 'EQ 125Hz Volume',0
Simple mixer control 'EQ 250Hz Volume',0
Simple mixer control 'EQ 500Hz Volume',0
Simple mixer control 'EQ 1kHz Volume',0
Simple mixer control 'EQ 2kHz Volume',0
Simple mixer control 'EQ 4kHz Volume',0
Simple mixer control 'EQ 8kHz Volume',0
Simple mixer control 'EQ 16kHz Volume',0
Simple mixer control 'FX Bass Crossover (10 Hz)',0
Simple mixer control 'FX Bass Switch',0
Simple mixer control 'FX Bass Volume',0
Simple mixer control 'SBX Switch',0
Simple mixer control 'EQ Preset',0
Simple mixer control 'Speaker Config',0
Simple mixer control 'Scout Mode',0
Simple mixer control 'Output Select',0
Simple mixer control 'Direct Output',0
Simple mixer control 'Mic Monitor Playback Switch',0
Simple mixer control 'Mic Monitor Playback Volume',0
Simple mixer control 'Speaker Level Front L Volume',0
Simple mixer control 'Speaker Level Front R Volume',0
Simple mixer control 'Speaker Level Center Volume',0
Simple mixer control 'Speaker Level Sub Volume',0
Simple mixer control 'Speaker Level Rear L Volume',0
Simple mixer control 'Speaker Level Rear R Volume',0
Simple mixer control 'Speaker Distance Front L',0
Simple mixer control 'Speaker Distance Front R',0
Simple mixer control 'Speaker Distance Center',0
Simple mixer control 'Speaker Distance Sub',0
Simple mixer control 'Speaker Distance Rear L',0
Simple mixer control 'Speaker Distance Rear R',0
Simple mixer control 'Bass Redirect Switch',0
Simple mixer control 'Bass Redirect Crossover',0
Simple mixer control 'Full-Range Front Speakers',0
Simple mixer control 'Full-Range Rear Speakers',0
Simple mixer control 'Bass Redirect Sub Boost Switch',0
Simple mixer control 'Speaker EQ Switch',0
Simple mixer control 'Speaker Polarity Invert Front L Switch',0
Simple mixer control 'Speaker Polarity Invert Front R Switch',0
Simple mixer control 'Speaker Polarity Invert Center Switch',0
Simple mixer control 'Speaker Polarity Invert Sub Switch',0
Simple mixer control 'Speaker Polarity Invert Rear L Switch',0
Simple mixer control 'Speaker Polarity Invert Rear R Switch',0
Simple mixer control 'Headphone Jack',0
Simple mixer control 'Master Playback Switch',0
```

`amixer contents` additionally shows the iface-CARD `Card Model` (one item,
`Sound Blaster ZxR`) and the iface-PCM `IEC958 Playback Default` /
`IEC958 Playback Con Mask` on PCM device 4. These are separate from the 85
mixer elements above.

### 5.2 Z / Zx / Z SE (82 `scontrols` target + `Card Model`)

Use the ZxR block with these changes:

1. Remove `Rear RCA In Mute Switch` (DBpro only).
2. Remove `ACM 600 Ohm Gain` (no `Z_CAP_600OHM`).
3. Remove `Direct Output` (no `CREATIVE_CAP_DIRECT`).
4. Remove `Headphone Jack` for Z/Z SE; for Zx it is **[?]** (ACM jack may
   add it).
5. `Output Select` has two items (`Headphones`, `Speakers`), not Direct.
6. Add one `Input Select` (planned name) in the output/capture group; it is
   Z/Zx/Z SE only (3-source mux).
7. Keep both `Optical Out *` controls for the main-codec S/PDIF path.
8. PCM 1 (`Direct Stereo`) and PCM 6 (DBpro RCA) are absent from §3.2.

The resulting common ordered block (82 `scontrols`) is:

```text
Optical Out Playback Switch
Optical Out Mirror Switch
Master Playback Volume
Mic Gain Capture Volume
Capture Volume
Capture Switch
Input Select
Enable InFX Capture Switch
Noise Reduction Capture Switch
Noise Reduction Capture Volume
Acoustic Echo Cancellation Capture Switch
Mic Smart Volume Capture Switch
Mic Smart Volume Capture Volume
Voice Focus Capture Switch
Voice Focus Capture Volume
Voice Morphing Capture Switch
Voice Morphing Preset Capture Enum
Mic EQ Capture Switch
Mic EQ Band 0 Capture Volume
Mic EQ Band 1 Capture Volume
Mic EQ Band 2 Capture Volume
Mic EQ Band 3 Capture Volume
Mic EQ Band 4 Capture Volume
Mic EQ Band 5 Capture Volume
Mic EQ Band 6 Capture Volume
Mic EQ Band 7 Capture Volume
FX Surround Switch
FX Surround Volume
FX Dialog Plus Switch
FX Dialog Plus Volume
FX Smart Volume Switch
FX Smart Volume Volume
FX Smart Volume Mode
FX Crystalizer Switch
FX Crystalizer Volume
EQ Switch
EQ Pre-gain Volume
EQ 31Hz Volume
EQ 62Hz Volume
EQ 125Hz Volume
EQ 250Hz Volume
EQ 500Hz Volume
EQ 1kHz Volume
EQ 2kHz Volume
EQ 4kHz Volume
EQ 8kHz Volume
EQ 16kHz Volume
FX Bass Crossover (10 Hz)
FX Bass Switch
FX Bass Volume
SBX Switch
EQ Preset
Speaker Config
Scout Mode
Output Select
Mic Monitor Playback Switch
Mic Monitor Playback Volume
Speaker Level Front L Volume
Speaker Level Front R Volume
Speaker Level Center Volume
Speaker Level Sub Volume
Speaker Level Rear L Volume
Speaker Level Rear R Volume
Speaker Distance Front L
Speaker Distance Front R
Speaker Distance Center
Speaker Distance Sub
Speaker Distance Rear L
Speaker Distance Rear R
Bass Redirect Switch
Bass Redirect Crossover
Full-Range Front Speakers
Full-Range Rear Speakers
Bass Redirect Sub Boost Switch
Speaker EQ Switch
Speaker Polarity Invert Front L Switch
Speaker Polarity Invert Front R Switch
Speaker Polarity Invert Center Switch
Speaker Polarity Invert Sub Switch
Speaker Polarity Invert Rear L Switch
Speaker Polarity Invert Rear R Switch
Master Playback Switch
```

Z and Z SE use this block exactly. For Zx, add `Headphone Jack` before
`Master Playback Switch` if the ACM jack is confirmed. `Card Model` is outside
this block (iface CARD) on every card.

### 5.3 App names/aliases (SBC)

SBC uses these aliases for the ZxR (`sbc/sbcommand/card.py:191-210`):

| SBC constant | ZxR name |
| --- | --- |
| `OUTPUT` (`Head Unit Output` on AE) | `Output Select` |
| `MASTER` (`Master Playback Volume`) | `Master` (prefix) |
| `SCOUT` (`Scout Mode Switch`) | `Scout Mode` |
| `HP_GAIN` | `ACM 600 Ohm Gain` |
| `VC` | `Enable InFX Capture Switch` |
| `VC_MORPH` | `Voice Morphing Preset Capture Enum` |
| `VC_MORPH_SW` | `Voice Morphing Capture Switch` |
| `ZXR_DIRECT_OUTPUT` | `Direct Output` |

For Z/Zx/Z SE use the same `Output Select` alias, not `Head Unit Output`.
The app identifies the ZxR capture PCMs by number (3 = optical in, 6 = rear
RCA); Z3 must define its own map in `z/z_pcm.c`/companion.

---

## 6. Names that must not appear on a Z card

These are AE-only in the current tree (`cards/ae/*`) and must be absent from
`amixer scontrols` on Z/Zx/Z SE/ZxR:

| Name | Why / AE source |
| --- | --- |
| `Head Unit Output` | AE head-unit output; Z uses `Output Select` |
| `Head Unit Playback Volume` | AE head unit |
| `Head Unit Playback Switch` | AE head unit |
| `Head Unit Display` | AE head unit |
| `Head Unit Auto Switch` | AE head unit |
| `Head Unit 3.5mm Phones Plugged` | AE head unit jack |
| `Head Unit 3.5mm Mic Plugged` | AE head unit jack |
| `Head Unit Phantom Power` | AE XLR phantom |
| `DAC Filter` | AE-9 ES9038/ES9018 filter |
| `Direct Mode Switch` | AE-7/AE-9 direct switch; ZxR Direct is an `Output Select` value + `Direct Output` |
| `Headphone Gain` | AE enum gain; ZxR uses boolean `ACM 600 Ohm Gain` |
| `Headphone Virtualization Switch` | AE only |
| `Line Out Virtualization Switch` | AE-9 RCA-out virtualization |
| `Multipurpose Input Select` | AE input selector; Z3 uses planned `Input Select` |
| `Mic Monitor Used Since Power-up` | AE telemetry, not a ZxR control |
| Card Model item `Sound Blaster AE-9` / `Sound Blaster AE-7` | Z `Card Model` item must be the Z board name |
| PCM names `AE-9 Analog`, `AE-7 Analog`, `AE-9 What U Hear`, `AE-7 What U Hear` | AE PCM namespace |

Also do not expose AE capability flags on Z: `CREATIVE_CAP_HEAD_UNIT`,
`CREATIVE_CAP_CODEC2`, `CREATIVE_CAP_ES9038`, `CREATIVE_CAP_AE9_DIAG`,
`CREATIVE_CAP_AE9_MIC`, `CREATIVE_CAP_MIC_MON`, `CREATIVE_CAP_DIRECT` (except
ZxR), or AE DSD/384 kHz paths.

`Master Playback Volume`, `Master Playback Switch`, `Capture Volume`,
`Mic Gain Capture Volume`, `Mic Monitor Playback Switch`, `Output Select`,
`Speaker Config`, `EQ Switch`, etc. are shared names and **should** appear on
Z where the feature exists.

---

## 7. Exact app data paths and lines

| Data | Path | Count / line |
| --- | --- | --- |
| Profiles | `sbcommand_x/commonappdata/Creative/SBCommand/Product/{Z,Zx,ZSE,ZxR}/Profiles/*.json` | 25 each; list §4.1 |
| EQ presets | `.../Product/{Z,Zx,ZSE,ZxR}/Presets/EQ/*.json` | 35 each; list §4.2 |
| `PresetConfig` | `.../Product/{Z,Zx,ZSE,ZxR}/PresetConfig.json` | `VoiceFx` line 3, `Eax3` line 763, `VoiceEq` line 1054 only Z/Z SE |
| Speaker EQ model list | `.../Product/ZSE/SpeakerEqConfigs/*.cfg` | 33 files, Z SE only |
| Product definitions | `.../Product/SBCDProducts.json` | Z/Zx/ZSE/ZxR entries; 02 §1.2 |
| Command UI pages | `sbcommand_x/app/Lang/de-DE/StringResourceLibrary.resources.dll` | keys in 02 §2.1 |
| `VoiceEq` service mapping | `Creative.Platform.Storage.dll` `PresetServicePool::ChoosePresetService` RVA `0x8388` | `"VoiceEq"` → `MicEqPresetService` |
| `VoiceEq` page use | `Creative.SBConnect.UI.Framework.dll` `BaseMicrophonePageViewModel::QueryFeatures` RVA `0x3bf34` | reads `"VoiceEq"` |

Current source line index:

| Item | Lines |
| --- | --- |
| ZxR core controls / order | `cards/z/zxr/zxr_core.c:1511-1539`, `:1902-1925` |
| Master volume/switch | `zxr_core.c:289-416` |
| Output Select / Direct Output | `zxr_core.c:1087-1320` |
| Headphone Jack | `zxr_core.c:1365-1375` |
| Mic Monitor | `zxr_core.c:1427-1539` |
| ACM 600 Ohm | `zxr_core.c:1640-1650` |
| Capture controls | `zxr_core.c:1868-1900` |
| InFX defaults/controls | `zxr_infx.c:29-37`, `:408-431` |
| OutFX params/ranges/curves | `zxr_outfx.c:109-193`, `:207-241` |
| Speaker tuning | `zxr_outfx.c:1051-1078` |
| PCM names/order | `zxr_pcm.c:914-1074`; xcaps `:1190-1202` |
| Card Model | `creative_core.c:3280-3290`, `:4147` |
| Current ZxR/AE gating | `creative_core.c:4091-4110`, `:4152` |
| Z descriptors/caps | `cards/z/z_cards.c:36-43`, `:45-103`; `z.h:21-30` |

---

## 8. Unknowns

1. **Direct Stereo / Direct 192 on Z/Zx/Z SE.** `CREATIVE_CAP_DIRECT` is
   set only for ZxR in `z_cards.c`. Command shows Direct in the shared UI,
   but the Linux implementation must not expose `Direct Output`/PCM 1 until
   hardware is proven. **[?]**
2. **600 Ω on Z/Zx.** No `HPLoad` pin in the 2020 INF for `11020023/24/25/27/28`;
   only ZxR has `Z_CAP_600OHM`. Zx may have an ACM but no 600 Ω relay. **[?]**
3. **Headphone-jack detect on Z/Zx/Z SE.** ZxR ACM pin 0xf09 is proven;
   Z/Zx/Z SE jack pin/sense is not. `Z_CAP_FP_DETECT` is front-panel detect,
   not HP jack. **[?]**
4. **Voice Focus / mic array on Z/Zx/Z SE.** The controls are family code;
   hardware beamforming/mic-array support is not in the Command data. **[?]**
5. **`Input Select` name/implementation.** Required by the 3-source mux
   (`SupportedMultiplexInputs=0x7`) but not present in the current source or
   Command name table. Do not reuse `Multipurpose Input Select`. **[?]**
6. **Z3 optical PCM 5 / passthrough.** Main-codec S/PDIF may or may not
   support a separate passthrough stream; `z/z_pcm.c` must decide. **[?]**
7. **Z3 PCM names/numbers.** Proposed in §3.2; the current source only has
   the ZxR names. **[D]/[?]**
8. **Z SE Speaker EQ model selector.** The 33 model files are app data; no
   ALSA selector exists. Whether the driver should expose a model enum or
   the companion should pick a curve is open. **[?]**
9. **LED.** Command 3.4.98 has no Z lighting page (`IsLightingSupported`
   only AE5/AE5Plus); board LED protocol is outside this workstream. **[?]**
10. **Runtime Command page gating** on Z/Zx/Z SE. The shared UI has no Z
    branches; actual page visibility depends on driver capabilities. **[?]**

---

## Appendix A — Quick card matrix

| Item | Z | Zx | Z SE | ZxR |
| --- | --- | --- | --- | --- |
| `scontrols` mixer elements | 82 target | 82/83 target * | 82 target | 85 current |
| + `Card Model` (iface CARD) | 1 | 1 | 1 | 1 |
| Direct Stereo / PCM 1 | — / [?] | — / [?] | — / [?] | yes |
| 600 Ω `ACM 600 Ohm Gain` | — | — | — | yes |
| `Headphone Jack` | [?] | [?] | [?] | yes |
| `Rear RCA In Mute` | — | — | — | yes |
| `Input Select` | 3 sources | 3 sources | 3 sources | 1 mux |
| DBpro PCM 3/6 | — | — | — | yes |
| Optical out | main codec | main codec | main codec | DBpro |
| Speaker setup | yes (198 µs) | yes (198 µs) | yes (198 µs) | yes (220 µs) |
| VoiceEq mic-EQ presets | 11 | 0 | 11 | 0 |
| SpeakerEq model list | — | — | 33 files | — |
| Command LED page | no | no | no | no |

\* Zx may gain `Headphone Jack` if its ACM jack detect is confirmed, giving
83 `scontrols` + `Card Model`.

## Appendix B — Why the ZxR count is 85 `scontrols`, not 83

The earlier ZxR inventory (`trace/OURS.md` §1) said “83 mixer elements”.
The 83 are the `zxr_add_controls()` + `zxr_add_playback_controls()` elements.
The current probe also adds two
optical mixer controls in `creative_zxr_pcm_init()`, giving 85 `scontrols`.
`Card Model` is iface CARD, so it is an additional `amixer contents` element,
not a `scontrols` element. The 83-count remains valid for the ZxR
effect/capture/playback block only.
