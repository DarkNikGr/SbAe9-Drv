# Sound Blaster Zx

Status: **scaffolding**. The Zx is a Z3-family card (Z / Zx / Z SE) with its
own PCI/codec identity and an ACM (Audio Control Module) product bundle. It is
not yet bound by `snd-hda-codec-creative`; do not treat the current tree as Zx
support.

Sources: [02-command](../dev/reverse/02-command.md),
[02b controls](../dev/reverse/02b-z-controls.md),
[02c ALSA/PipeWire map](../dev/reverse/02c-z-alsa-map.md),
[02d golden controls](../dev/reverse/02d-z-controls-golden.md),
[04 hardware](../dev/reverse/04-hardware.md),
[04b pin/GPIO/DAC data](../dev/reverse/04b-z-pinmaps.md), and
[ZxR](ZxR.md).

## Identity

| Item | Value |
| --- | --- |
| PCI | `1102:0012` |
| PCI subsystem | `1102:0025` |
| HDA codec | CA0132 `1102:0011`, codec SSID `11020025`, CAD 1 |
| Creative `CodecType` | `Zx` (same group as Z, Z SE) |
| `z_card_desc.id` | `Z_CARD_ZX` |
| ALSA `card->driver` | `SB-Zx` |
| `Card Model` item | `Sound Blaster Zx` |
| Product / Command stub | `Product/Zx`, `ProductName="Zx"`, 13,808 B |
| Family | Z3: Z / Zx / Z SE; family code in `cards/z/` |

The 2020 INF (`ctHda.inf`) lists `0025`/`11020025`; the 2014 CD lists the
same pair. The ZxR is the separate `0033`/`11020033` card with the DBpro.

## Features / ACM

`yes` below is the capability recorded in Creative's Windows INF/SBCommand
data, not a claim that this tree implements it. Only the ZxR has a wired
family path today.

| Feature | Zx | Notes |
| --- | --- | --- |
| CA0113 controller, CA0132 codec | yes | family-shared |
| DSP OS / SBX / Crystalizer / Dialog+ / SVM | yes | Z3/family DSP |
| X-Bass, 10-band EQ, Scout | yes | Z3/family |
| CrystalVoice: NR/AEC/Mic SVM/VoiceFX/Mic EQ | yes | family code; Voice Focus hardware `[?]` |
| Speaker setup: levels/distances/polarity/bass redirect | yes | 198 µs FL/FR base |
| 5.1 analog / 192 kHz stereo | yes | Z3 target |
| Main-codec optical in/out | yes | `Z_CAP_MAIN_OPTICAL`; PCM 3/4 |
| Alternate DAC map `0xff010200` | yes | `Z_CAP_ALT_DACMAP`, `UseAltDACMapping=1` |
| ACM / front-panel bundle | yes | `Z_CAP_FRONT_PANEL`, `SupportDriveBay=1` |
| 3-source input mux | yes | `SupportedMultiplexInputs=0x7`: front mic, front aux, rear line-in |
| 600 Ω relay | **no** | no `HPLoad_SelPin`; ZxR only |
| DBpro second codec | **no** | ZxR only |
| Direct Stereo / Direct 192 | **[?]** | no `Z_CAP_DIRECT`; UI exists but hardware unproven |
| Command `VoiceEq` mic presets | **no** | only Z / Z SE `PresetConfig.json` |
| `SpeakerEqConfigs` model list | **no** | only Z SE |
| Command LED/lighting page | **no** | Command lighting is AE5/AE5Plus only |

Product data: `Product/Zx` has 64 files; `PresetConfig.json` is 24,496 B
(hash `38c88981…`) and has **no** `VoiceEq`; there is no `SpeakerEqConfigs`
directory. The 25 profiles / 35 EQ presets are the generic Command set.

The ACM is a product bundle, not a PCI/codec ID. `Z_CAP_FRONT_PANEL` in
`cards/z/z_cards.c` records it. The exact ACM jack/button wiring is still a
unit-inspection item; the optional `Headphone Jack` control is only valid on
Zx if ACM jack detect is confirmed.

## Controls

Golden map: [02d §1.1](../dev/reverse/02d-z-controls-golden.md) plus the
optional Zx line in §1.2. The counts below are the **target** map; this tree
does not bind a Zx and registers none of them.

| Group | Count / names (target) |
| --- | --- |
| Optical | 2: `Optical Out Playback Switch`, `Optical Out Mirror Switch` |
| Core / capture | `Master Playback Volume`, `Master Playback Switch`, `Mic Gain Capture Volume`, `Capture Volume`, `Capture Switch`, `Input Select` (planned) |
| InFX | 19: `Enable InFX` … `Mic EQ Band 7` |
| OutFX | 28: `FX Surround` … `Scout Mode` |
| Output / monitor | `Output Select`, `Mic Monitor Playback Switch`, `Mic Monitor Playback Volume` |
| Speaker setup | 24: 6 levels, 6 distances, redirect, crossover, full-range, sub boost, Speaker EQ, 6 polarity switches |
| Total | **82 `scontrols`** |
| Optional | `Headphone Jack` = 83 if ACM jack detect is confirmed |

`Output Select` has only `Headphones` and `Speakers`; `Direct Stereo` is
ZxR-only until Direct is proven. `Input Select` is the Z3 3-source extension
and is not in the current source yet. Full ordered list and types/defaults are
in 02d; the config test is
[tests/z-family-controls.sh](../../tests/z-family-controls.sh).

### Forbidden on Zx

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
`hw:%f,1`.

`Headphone Jack` is optional on Zx only; it is not in the Z/Z SE golden map
and is only valid there if rear-jack detect is confirmed.
`ACM 600 Ohm Gain` is the ZxR GPIO 1 relay, not the Zx ACM bundle.

## PCM map

Target map only; the Zx probe is refused, so none of these PCMs is registered
by this tree.

| PCM | Name (target) | Direction | Notes |
| ---: | --- | --- | --- |
| 0 | `Sound Blaster Zx` | playback + capture | 2/6 ch; 44.1/48/88.2/96; 192 kHz for 2 ch and 6-ch ≤96 kHz are targets `[?]`; ACM/mic capture |
| 1 | — | — | Direct Stereo reserved for ZxR |
| 2 | `Sound Blaster Zx What U Hear` | capture | 48 kHz, S32; the current `creative-z.conf` maps only the 2-ch `what_u_hear`; a 6-ch `what_u_hear_51` is not present until 6-ch WUH is proven |
| 3 | `Sound Blaster Zx Optical In` | capture | main-codec S/PDIF, 44.1–96 kHz |
| 4 | `Sound Blaster Zx Optical Out` | playback | main-codec S/PDIF, 44.1–96 kHz, IEC958 |
| 5 | `Sound Blaster Zx Optical Passthrough` | playback | optional, S16, 44.1–96 kHz `[?]`; not mapped in current `creative-z.conf` |
| 6 | — | — | DBpro RCA only; absent |

No `ZxR ACM`, no DBpro PCM 3/4/5/6 naming, and no PCM 1. See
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

The shared range covers Zx `0x0025` (and Z `0023/0024/0027`, Z SE `0x0028`).
It does **not** set `ID_MODEL_FROM_DATABASE`; the model name comes from the
`Card Model` control/hwdb. The corresponding PCI override is
`config/z/z/00-z-override.rules` (present, but **inactive**): it uses the
same range and `ATTR{driver_override}="snd-hda-codec-creative"` plus
`drivers_probe`. Do not install it until the driver id table/`z_family`
opt-in accepts Zx, or the card will be detached from `snd_hda_intel` and
refused by the current probe.

`creative-z.conf` is shared with Z/Z SE; it has no `line_in`/`rear_rca`
mapping and uses main-codec optical PCM 3/4. `creative-z-output.conf` maps only
`Master Playback Volume/Switch`; it must not map `Output Select` (ACP would
rewrite it). See [02c §3](../dev/reverse/02c-z-alsa-map.md).

Tests: [z-family-config.sh](../../tests/z-family-config.sh) and
[z-family-controls.sh](../../tests/z-family-controls.sh) (both skip until a
bound Z-family card is present).

## Opt-in hand-over (after Z support lands)

The driver in this tree still refuses `0x0025`, although the module now
advertises `z_family` (C8a accepts only ZxR and Z SE). `z-enable` also
requires `z_probe_ready`; this build exposes it, but no Zx probe has set its
bit yet, so real enable refuses. **Do not enable Zx** until the probe opens
`0025` and sets that bit; keep the in-tree `snd_hda_intel` + `ca0132`
fallback. `scripts/dkms-install.sh` installs the helper as `ae9-z-enable`
in `/usr/local/bin`; the source path below works from a checkout.

```sh
scripts/z/z-enable --status
scripts/z/z-enable --card zx --dry-run   # reports refusal

# enable only after the probe accepts 0025 and sets z_probe_ready
# sudo scripts/z/z-enable --card zx
```

`--card zx` writes only subsystem `0x0025` into the generated
`/etc/udev/rules.d/00-z-override.rules` and
`/etc/modprobe.d/ae0-z-override.conf` (which also sets
`options snd-hda-codec-creative z_family=1`). It also installs the shared
`89-z-pipewire.rules`, `creative-z.conf` and `creative-z-output.conf` if they
are missing. The ACM does not change the current shared PCM/profile map, so
there is no Zx-specific profile yet.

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

After reboot, check the driver/override, `ACP_PROFILE_SET` and the profile:

```sh
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0025/ {print $1; exit}')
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
| `z_cards.c` descriptor | present: `Z_CARD_ZX`, `0x0025`, `11020025`, `SB-Zx`, `Z_PROFILE_Z_CAPS` plus `Z_CAP_FRONT_PANEL` |
| `cards/z/z/z.c` | shared Z3 quirks; no Zx-specific ACM code yet |
| Family implementation | `z_core.c`, `z_seq.c`, `z_fx.c` and `z_pcm.c` hold the R2/R3 family code; the ZxR tables/profiles are in `zxr/zxr_data.c` |
| `cards/z/zx/zx.c` | **planned**; ACM/front-panel/jack quirks |
| `cards/z/zx/` | **not created** |
| Family sequence data | absent after C6b2: the Zx row has `.seq_hw == NULL`; C6c/C8b cover Z SE first, and Zx needs its own pins/streams before family routes can run |
| Probe/bring-up | not bound; C8a opens only Z SE (`0028`), so Zx remains refused |
| PCM/FX/capture | family code not yet wired for Zx |
| Tests | smoke/controls/config scripts exist; Zx card not available here |

The current descriptor is in `cards/z/z_cards.c`; the family include order is
`cards/z/z_family.c`. The current probe accepts ZxR and (with `z_family=1`)
Z SE only; Zx is **not** supported despite the descriptor.

## Unknowns

1. ACM jack/button wiring and whether `Headphone Jack` is available (`[?]`).
2. `Input Select` exact ALSA name/items (planned; 3-source mux).
3. Direct Stereo / Direct 192 on Zx (`[?]`; no `Z_CAP_DIRECT`).
4. Voice Focus / mic-array support on Zx (`[?]`).
5. Which main-codec pin is the physical optical out: `0x0c` vs `0x0d`
   (`04b` §7).
6. GPIO pin 1 (`ExternalDAC_192KSR_SelPin`) vs the in-tree output switch
   toggling pin 1 on every output change (`04b` §4.4); capture first.
7. DAC/ADC part number and DAC input (I2S vs internal S/PDIF) for Z3.
8. PCM 5 main-codec passthrough and 6-ch What U Hear availability.
9. LED control: no Command page; hardware protocol unknown.
10. Actual Command page gating on Zx once the driver binds.

Back to [card index](README.md) · [ZxR](ZxR.md) · [Z](Z.md)
