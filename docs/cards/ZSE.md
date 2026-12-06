# Sound Blaster Z SE

Status: **scaffolding**. The Z SE is the 2020-new Z3-family card (Z / Zx /
Z SE); it has no ACM and adds the 33-file SpeakerEq model list and 11
microphone-EQ presets. A probe skeleton `cards/z/zse/zse.c` exists
(`zse_bringup` returns `-EOPNOTSUPP`); it is not supported by
`snd-hda-codec-creative`; do not treat the current tree as Z SE support.
Readiness: [READINESS.md](../dev/reverse/READINESS.md).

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

`yes` below is the capability recorded in Creative's Windows INF/SBCommand
data, not a claim that this tree implements it. The Z SE probe ends at the
`zse_bringup()` stub.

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
  target mixer has only `Speaker EQ Switch` (enable/bypass).
- **`VoiceEq`**: 11 microphone-EQ presets in `PresetConfig.json` (line 1054
  in the Z/Z SE file), 8 bands at 31, 62, 125, 250, 500, 1000, 2000,
  4000 Hz. This is the microphone EQ block, not speaker voicing; the
  `PresetServicePool` mapping is `"VoiceEq"` → `MicEqPresetService`.
  Zx/ZxR have no `VoiceEq` block.
- 25 profiles / 35 EQ presets are generic Command data (identical across
  Z/Zx/Z SE after the `Product` stamp).

## Controls

Golden map: [02d §1.1](../dev/reverse/02d-z-controls-golden.md). The target
is the 82-line block verbatim; no optional `Headphone Jack` in the golden
map. These are not registered in this tree: `zse_controls_add()` is a stub.

| Group | Count / names (target) |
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
ALSA control in the target map; the 33-file model list is app-side.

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

Target map only; the Z SE `zse_bringup()` stub fails, so no ALSA card or PCM
is registered in this tree.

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
`drivers_probe`. Do not install it until the Z SE S1 probe sets
`z_probe_ready` bit 4; `z_family` already selects the Z SE board, but the
bring-up is incomplete, so a premature override would detach the card from
`snd_hda_intel` without a working card.

The shared `creative-z.conf`/`creative-z-output.conf` must not contain
`line_in`, `rear_rca`, PCM 6 or `ZxR`/`DBpro` names. The output path maps
only Master, not `Output Select`. See [02c §3](../dev/reverse/02c-z-alsa-map.md).

Tests: [z-family-config.sh](../../tests/z-family-config.sh) and
[z-family-controls.sh](../../tests/z-family-controls.sh); both skip until a
bound Z-family card is present.

## Opt-in hand-over (probe path, not support)

The module advertises `z_family` (C8a), but the Z SE probe is not complete:
with `z_family=1` and a `0028` driver_override, the probe selects
`creative_board_zse` and reaches `zse_bringup()`, which still returns
`-EOPNOTSUPP`. No ALSA card/PCM is created. `z-enable` also requires
`z_probe_ready`; the parameter exists, but bit 4 is clear because the
bring-up stub never reaches registration, so real enable refuses. Do
**not** add a bypass.
`scripts/dkms-install.sh` installs the helper as `ae9-z-enable` in
`/usr/local/bin`; the source path below works from a checkout.

```sh
scripts/z/z-enable --status          # z_family=yes; Z SE probe-ready: no
scripts/z/z-enable --card zse --dry-run  # reports refusal
# enable only after the probe sets z_probe_ready and S1/S2 pass:
# sudo scripts/z/z-enable --card zse
```

`--card zse` writes only subsystem `0x0028` into the generated
`/etc/udev/rules.d/00-z-override.rules` and
`/etc/modprobe.d/ae0-z-override.conf` (which also sets
`options snd-hda-codec-creative z_family=1`). It also installs the shared
`89-z-pipewire.rules`, `creative-z.conf` and `creative-z-output.conf` if they
are missing. No Z SE-only profile is installed: `SpeakerEqConfigs` and
`VoiceEq` are Command app data, not PipeWire mappings.

Rollback:

```sh
sudo scripts/z/z-enable --disable
sudo reboot
```

`--disable` removes the generated hand-over; shared package/dkms files stay
when they were already installed. It does not touch the running card.
Enable refuses without `z_family` support, with the selected card's
`z_probe_ready` bit clear, when another unrelated `install snd_hda_intel`
line would win, or when an AE-9/AE-7 is present (one Creative card per PC).
An AE-9/AE-7 fallback for an absent card is ignored; a ZxR fallback is
compatible because the generated line also marks `0x0033`.

Z SE is a 2020 codec ID: an older in-tree `ca0132` may not bind `0x0028`
after rollback, so the card can be left without a driver on an old kernel.
The helper does not work around that by blacklisting or force-unbinding.

After reboot, check the driver/override, `ACP_PROFILE_SET` and the profile:

```sh
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
cat /sys/bus/pci/devices/$BDF/driver_override
readlink /sys/bus/pci/devices/$BDF/driver
udevadm info --query=property --path=/sys/class/sound/cardN | grep ACP_PROFILE_SET
pactl list cards short
pactl list cards | grep -E 'Name:|Active Profile:|analog-stereo|analog-surround-51'
tests/z-family-config.sh
tests/z-family-controls.sh
tests/z-family-smoke.sh
```

Full opt-in notes, the file table and rollback: [Z.md](Z.md#opt-in-hand-over-after-z-support-lands)
and [INSTALL-FROM-SOURCE](../INSTALL-FROM-SOURCE.md#sound-blaster-z-zx-and-z-se-opt-in).

## Code / status

| Item | Current state |
| --- | --- |
| `z_cards.c` descriptor | present: `Z_CARD_ZSE`, `0x0028`, `11020028`, `SB-ZSE`, `Z_PROFILE_Z_CAPS` |
| `cards/z/z/z.c` | shared Z3 quirks |
| Family implementation | `z_core.c`, `z_seq.c`, `z_fx.c` and `z_pcm.c` hold the R2/R3 family code; ZxR-only data is in `zxr/zxr_data.c`; there is no `zxr_outfx.c`/`zxr_infx.c` |
| `cards/z/zse/zse.c` | **present, probe skeleton**: C8a selects it; C5 `zse_pcm_init` → `z_pcm_init_base`; `zse_bringup`/`zse_controls_add` are `-EOPNOTSUPP`; no card |
| `cards/z/zse/` | created; no ACM/SpeakerEq quirks yet |
| Family sequence data | C6b2 moved capture/route helpers to `cards/z/z_seq.c`, but the Z SE row still has `.seq_hw == NULL`; C6c/C8b must add Z SE pins/streams before the family paths can run |
| Probe/bring-up | `z_family=1` + override selects `creative_board_zse`; PCM 0 base is wired but untested; bring-up/controls are C8b/C8c pending |
| PCM/FX/capture | PCM 0 base wired, not exercised; PCM 2/3/4, capture and FX not wired |
| Tests | smoke/controls/config scripts exist; probe script SKIPs without a Z SE card; no Z SE card available here |

The descriptor is in `cards/z/z_cards.c`; the family include order is
`cards/z/z_family.c`. C8a added the `z_family` opt-in and the Z SE board
selection; Z/Zx are still refused. Z SE is **not** supported until
`zse_bringup`/PCM/controls land and S1–S4 pass.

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
