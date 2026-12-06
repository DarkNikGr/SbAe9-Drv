# Sound Blaster Z SE

Status: **scaffolding**. The Z SE is the 2020-new Z3-family card (Z / Zx /
Z SE); it has no ACM and adds the 33-file SpeakerEq model list and 11
microphone-EQ presets. It is not yet bound by `snd-hda-codec-creative`; do not
treat the current tree as Z SE support.

Sources: [02-command](../dev/reverse/02-command.md),
[02b controls](../dev/reverse/02b-z-controls.md),
[02c ALSA/PipeWire map](../dev/reverse/02c-z-alsa-map.md),
[02d golden controls](../dev/reverse/02d-z-controls-golden.md),
[04 hardware](../dev/reverse/04-hardware.md),
[04b pin/GPIO/DAC data](../dev/reverse/04b-z-pinmaps.md), and
[Zx](Zx.md) / [ZxR](ZxR.md).

## Identity

| Item | Value |
| --- | --- |
| PCI | `1102:0012` |
| PCI subsystem | `1102:0028` |
| HDA codec | CA0132 `1102:0011`, codec SSID `11020028`, CAD 1 |
| Creative `CodecType` | `Zx` (same group as Z, Zx) |
| `z_card_desc.id` | `Z_CARD_ZSE` |
| ALSA `card->driver` | `SB-ZSE` |
| `Card Model` item | `Sound Blaster Z SE` |
| Product / Command stub | `Product/ZSE`, `ProductName="Z SE"`, 13,808 B |
| Family | Z3: Z / Zx / Z SE; family code in `cards/z/` |

Z SE is **new in the 2020 INF** (`0028`/`11020028`); it is absent from the
2014 CD. The 2020 driver groups it with Z/Zx as `CodecType "Zx"`.

## Features

| Feature | Z SE | Notes |
| --- | --- | --- |
| CA0113 controller, CA0132 codec | yes | family-shared |
| SBX / Crystalizer / Dialog+ / SVM / X-Bass | yes | Z3/family DSP |
| 10-band EQ, Scout | yes | Z3/family |
| CrystalVoice: NR/AEC/Mic SVM/VoiceFX/Mic EQ | yes | family code; Voice Focus `[?]` |
| Speaker setup: levels/distances/polarity/bass redirect | yes | 198 µs FL/FR base |
| 5.1 analog / 192 kHz stereo | yes | Z3 target |
| Main-codec optical in/out | yes | `Z_CAP_MAIN_OPTICAL`; PCM 3/4 |
| Alternate DAC map `0xff010200` | yes | `Z_CAP_ALT_DACMAP`, `UseAltDACMapping=1` |
| ACM / front-panel bundle | **no** | no `Z_CAP_FRONT_PANEL`; header/detect only |
| 3-source input mux | yes | `SupportedMultiplexInputs=0x7`: front mic, front aux, rear line-in |
| 600 Ω relay | **no** | no `HPLoad_SelPin`; ZxR only |
| DBpro second codec | **no** | ZxR only |
| Direct Stereo / Direct 192 | **[?]** | no `Z_CAP_DIRECT` |
| `VoiceEq` mic-EQ presets | **11** | Z/Z SE only; `Preset1..10` + `PresetDM1` |
| `SpeakerEqConfigs` model list | **33 files** | Z SE only among Z; same files as AE |
| Command LED/lighting page | **no** | Command lighting is AE5/AE5Plus only |

Z SE has no ACM; it retains the Z3 front-panel/FP-detect and drive-bay
support (`SupportDriveBay=1`). The optional `Headphone Jack` is not part of
the Z SE golden map; rear-jack detect remains `[?]`.

### Z SE-only app data

`sbcommand_x/commonappdata/Creative/SBCommand/Product/ZSE/` has 97 files
(vs 64 for Z/Zx): the extra 33 are `SpeakerEqConfigs/*.cfg`.
`PresetConfig.json` is 35,894 B (hash `57b1aba0…`) and includes the 11
`VoiceEq` presets; the 25 profiles / 35 EQ presets are the generic Command
set.

- **`SpeakerEqConfigs`**: 33 model/order mappings, byte-identical to
  AE5/AE5Plus/AE7/AE9/AE9PE. Example:
  `model Creative Aurvana Air` / `order 50`. This is the headphone-model /
  SpeakerEQ selection list; it is **app data**, not an ALSA control. The
  driver only has `Speaker EQ Switch` (enable/bypass).
- **`VoiceEq`**: 11 microphone-EQ presets in `PresetConfig.json` (line 1054
  in the Z/Z SE file), 8 bands at 31, 62, 125, 250, 500, 1000, 2000,
  4000 Hz. This is the microphone EQ block, not speaker voicing; the
  `PresetServicePool` mapping is `"VoiceEq"` → `MicEqPresetService`.
  Zx/ZxR have no `VoiceEq` block.
- 25 profiles / 35 EQ presets are generic Command data (identical across
  Z/Zx/Z SE after the `Product` stamp).

## Controls

Golden map: [02d §1.1](../dev/reverse/02d-z-controls-golden.md). Z SE uses
the 82-line block verbatim; no optional `Headphone Jack` in the golden map.

| Group | Count / names |
| --- | --- |
| Optical | 2: `Optical Out Playback Switch`, `Optical Out Mirror Switch` |
| Core / capture | `Master Playback Volume`, `Master Playback Switch`, `Mic Gain Capture Volume`, `Capture Volume`, `Capture Switch`, `Input Select` (planned) |
| InFX | 19: `Enable InFX` … `Mic EQ Band 7` |
| OutFX | 28: `FX Surround` … `Scout Mode` |
| Output / monitor | `Output Select`, `Mic Monitor Playback Switch`, `Mic Monitor Playback Volume` |
| Speaker setup | 24: 6 levels, 6 distances, redirect, crossover, full-range, sub boost, Speaker EQ, 6 polarity switches |
| Total | **82 `scontrols`** |

`Output Select` has `Headphones` and `Speakers` only. `Direct Stereo` is
ZxR-only until Direct is proven. `Input Select` is the Z3 3-source extension
and is not in the current source. `Speaker EQ Switch` is the only SpeakerEQ
ALSA control; the 33-file model list is app-side.

### Forbidden on Z SE

Do **not** expose these AE-only names:

`Head Unit Output`, `Head Unit Playback Volume`, `Head Unit Playback Switch`,
`Head Unit Display`, `Head Unit Auto Switch`,
`Head Unit 3.5mm Phones Plugged`, `Head Unit 3.5mm Mic Plugged`,
`Head Unit Phantom Power`, `DAC Filter`, `Direct Mode Switch`,
`Headphone Gain`, `Headphone Virtualization Switch`,
`Line Out Virtualization Switch`, `Multipurpose Input Select`,
`Mic Monitor Used Since Power-up`.

Do **not** expose these ZxR-only controls/PCMs:

`Direct Output`, `ACM 600 Ohm Gain`, `Rear RCA In Mute Switch`,
`Direct Stereo` (`Output Select` item), `ZxR ACM`, `ZxR Direct Stereo`,
`Sound Blaster ZxR DBpro Optical In/Out/Passthrough`,
`Sound Blaster ZxR DBpro Rear RCA In`, `line_in`, `rear_rca`, `hw:%f,6`,
`hw:%f,1`. `ACM 600 Ohm Gain` is the ZxR GPIO 1 relay, not a Z SE control.

`Headphone Jack` is not in the Z SE golden map; add it only if rear-jack
detect is confirmed.

## PCM map

| PCM | Name (target) | Direction | Notes |
| ---: | --- | --- | --- |
| 0 | `Sound Blaster Z SE` | playback + capture | 2/6 ch; 44.1/48/88.2/96; 192 kHz for 2 ch and 6-ch ≤96 kHz are targets `[?]`; mic capture |
| 1 | — | — | Direct Stereo reserved for ZxR |
| 2 | `Sound Blaster Z SE What U Hear` | capture | 48 kHz, S32; the current `creative-z.conf` maps only the 2-ch `what_u_hear`; a 6-ch `what_u_hear_51` is not present until 6-ch WUH is proven |
| 3 | `Sound Blaster Z SE Optical In` | capture | main-codec S/PDIF, 44.1–96 kHz |
| 4 | `Sound Blaster Z SE Optical Out` | playback | main-codec S/PDIF, 44.1–96 kHz, IEC958 |
| 5 | `Sound Blaster Z SE Optical Passthrough` | playback | optional, S16, 44.1–96 kHz `[?]`; not mapped in current `creative-z.conf` |
| 6 | — | — | DBpro RCA only; absent |

No `ZxR ACM`, no DBpro PCM 3/4/5/6 naming, no PCM 1. See
[02c §2](../dev/reverse/02c-z-alsa-map.md).

## Config

Shared Z3 profile set is present in `config/z/z/` (install paths in 02c §4):

```text
/usr/share/alsa-card-profile/mixer/profile-sets/creative-z.conf
/usr/share/alsa-card-profile/mixer/paths/creative-z-output.conf
```

Shared udev sound-card match in `config/z/z/89-z-pipewire.rules`:

```udev
SUBSYSTEM=="sound", ACTION=="add|change", KERNEL=="card*",
ATTRS{vendor}=="0x1102", ATTRS{device}=="0x0012",
ATTRS{subsystem_vendor}=="0x1102",
ATTRS{subsystem_device}=="0x002[34578]",
DRIVERS=="snd-hda-codec-creative",
ENV{ACP_PROFILE_SET}="creative-z.conf"
```

The shared range covers Z SE `0x0028` (and Z `0023/0024/0027`, Zx `0x0025`).
It does **not** set `ID_MODEL_FROM_DATABASE`; the model comes from the
`Card Model` control/hwdb. The PCI override is
`config/z/z/00-z-override.rules` (present, but **inactive**): it uses the
same range and `ATTR{driver_override}="snd-hda-codec-creative"` plus
`drivers_probe`. Do not install it until the driver id table/`z_family`
opt-in accepts Z SE, otherwise the card is detached from `snd_hda_intel` and
refused by the current probe.

The shared `creative-z.conf`/`creative-z-output.conf` must not contain
`line_in`, `rear_rca`, PCM 6 or `ZxR`/`DBpro` names. The output path maps
only Master, not `Output Select`. See [02c §3](../dev/reverse/02c-z-alsa-map.md).

Tests: [z-family-config.sh](../../tests/z-family-config.sh) and
[z-family-controls.sh](../../tests/z-family-controls.sh); both skip until a
bound Z-family card is present.

## Code / status

| Item | Current state |
| --- | --- |
| `z_cards.c` descriptor | present: `Z_CARD_ZSE`, `0x0028`, `11020028`, `SB-ZSE`, `Z_SUBFAMILY_Z_CAPS` |
| `cards/z/z/z.c` | shared Z3 quirks |
| `cards/z/zse/zse.c` | **planned**; model/SpeakerEq quirks |
| `cards/z/zse/` | **not created** |
| Probe/bring-up | not bound; current non-ZxR path is the AE path |
| PCM/FX/capture | family code not yet wired for Z SE |
| Tests | smoke/controls/config scripts exist; Z SE card not available here |

The descriptor is in `cards/z/z_cards.c`; the family include order is
`cards/z/z_family.c`. The current probe still uses `creative_is_zxr()` and
routes non-ZxR cards through `ae_controls_add()`/AE FX, so Z SE is **not**
supported despite the descriptor.

## Unknowns

1. How the 33 `SpeakerEqConfigs` model list is selected (app-side vs an ALSA
   model enum); no driver selector exists.
2. Exact UI/page binding of the 11 `VoiceEq` mic presets (`[D]/[?]`).
3. `Input Select` exact ALSA name/items (planned; 3-source mux).
4. Direct Stereo / Direct 192 on Z SE (`[?]`; no `Z_CAP_DIRECT`).
5. Rear headphone-jack detect and optional `Headphone Jack` (`[?]`).
6. Voice Focus / mic-array support on Z SE (`[?]`).
7. Which main-codec pin is the physical optical out: `0x0c` vs `0x0d`.
8. GPIO pin 1 (`ExternalDAC_192KSR_SelPin`) vs the in-tree output switch
   toggling pin 1 per output change.
9. DAC/ADC part number and DAC input (I2S vs internal S/PDIF) for Z3.
10. PCM 5 main-codec passthrough and 6-ch What U Hear availability.
11. LED control: no Command page; hardware protocol unknown.
12. Actual Command page gating on Z SE once the driver binds.

Back to [card index](README.md) · [Zx](Zx.md) · [ZxR](ZxR.md) · [Z](Z.md)
