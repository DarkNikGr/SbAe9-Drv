# 02c — Z / Zx / Z SE ALSA + PipeWire map

Workstream 2c. Read-only: no source edits, no QEMU/VM. This is the only file
written. It follows `02-command.md`, `02b-z-controls.md`, the current
`config/z/zxr/` wiring and `05-z-family-plan.md`.

Status: the ZxR ALSA/PipeWire map is **implemented**; the Z/Zx/Z SE map is
**target**, because the current probe still refuses non-ZxR Z boards and routes
them through the AE path (`creative_core.c:4091-4110`, `:4152`;
`creative_board_id.c:63-67` marks Z/Zx/Z SE “not implemented yet”).

---

## 0. One-page result

- **ALSA:** Z/Zx/Z SE share one **82-element `scontrols`** map plus the
  iface-CARD `Card Model`. Zx may add `Headphone Jack` (83) if its ACM jack is
  confirmed. ZxR has 85 `scontrols`; the Z-side removals are
  `Direct Output`, `ACM 600 Ohm Gain`, `Rear RCA In Mute Switch` and
  `Headphone Jack` (the last may return on Zx). Both optical mixer controls
  remain in the Z target. ZxR’s 85 assumes the DBpro/optical path is present;
  without it, two optical controls and PCM 3/4/5/6 are absent.
- **PCM:** Z/Zx/Z SE use PCM **0** (analog duplex), **2** (What U Hear),
  **3** (main-codec optical in), **4** (main-codec optical out) and maybe
  **5** (main-codec optical passthrough). They have **no PCM 1 Direct Stereo
  and no PCM 6 DBpro RCA**. ZxR has all of 0–6, with DBpro names and line-in.
- **PipeWire:** one shared profile set `creative-z.conf` and one shared
  output path `creative-z-output.conf` can serve Z, Zx and Z SE. Per-card
  differences live in the udev rule (`subsystem_device` and
  `ID_MODEL_FROM_DATABASE`), not in the profile set.
- **Do not activate** `00-z-override.rules` until the driver id table / Z
  probe accepts Z/Zx/Z SE. It would steal the card from `snd_hda_intel` and
  the current probe would refuse it (`CREATIVE_BOARD_Z` etc.), leaving the
  card unbound. `89-z-pipewire.rules` is guarded by
  `DRIVERS=="snd-hda-codec-creative"` and is harmless before that, but ship it
  with the same opt-in.
- The existing `creative-zxr.conf`, `creative-zxr-output.conf`,
  `creative-zxr-direct.conf` and `zxr-ddl-bridge.service` must not be reused
  as Z files.

---

## 1. Golden ALSA `scontrols` map

### 1.1 Card identity / ALSA id

| Card | PCI | Subsystem | Codec SSID | ALSA `card->driver` | `Card Model` item |
| --- | --- | --- | --- | --- | --- |
| Z | `1102:0012` | `1102:0023`, `1102:0024`, `1102:0027` | `11020023/24/27` | `SB-Z` (target; current board descriptors use this in `z_cards.c`) | `Sound Blaster Z` |
| Zx | `1102:0012` | `1102:0025` | `11020025` | `SB-Zx` | `Sound Blaster Zx` |
| Z SE | `1102:0012` | `1102:0028` | `11020028` | `SB-ZSE` | `Sound Blaster Z SE` |
| ZxR (contrast) | `1102:0012` | `1102:0033` | `11020033` | `SB-ZxR` | `Sound Blaster ZxR` |

The PCI IDs are in `creative_board_id.c:63-68`; the codec names are at
`:86-91`; the Z descriptors/caps are in `cards/z/z_cards.c:36-103`.

### 1.2 Ordered Z / Zx / Z SE list (82 `scontrols`)

This is the exact order from 02b §5.2. Z and Z SE use it verbatim. Zx uses it
plus `Headphone Jack` before `Master Playback Switch` if ACM jack detect is
confirmed.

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

`Card Model` is `SNDRV_CTL_ELEM_IFACE_CARD`, not a `scontrols` mixer element;
it is an additional `amixer contents` element. `Optical Out Playback/Mirror`
are conditional on an optical output path existing.

### 1.3 Types / ranges / defaults (same as 02b)

The exact per-row table is `02b-z-controls.md` §§2.1–2.5. Summary for the
golden map:

| Group | Names | ALSA type / range | Default |
| --- | --- | --- | --- |
| Master | `Master Playback Volume` / `Switch` | INTEGER 2ch 0..90 (1 dB, TLV −90..0) / BOOLEAN | 54 (−36 dB) / 1 (unmuted) |
| Mic capture | `Mic Gain Capture Volume`, `Capture Volume`, `Capture Switch` | INTEGER 1ch 0..3 (10 dB) / INTEGER 2ch 0..99 (TLV −90..+9) / BOOLEAN | 3 (+30 dB) / 93 (+3 dB) / 1 |
| Input | `Input Select` (planned) | ENUMERATED: front mic / front aux / rear line-in | [?] |
| Output / jack | `Output Select`, `Direct Output` (ZxR), `Headphone Jack` (ZxR/?), `ACM 600 Ohm Gain` (ZxR), `Rear RCA In Mute Switch` (ZxR) | ENUM `Headphones`/`Speakers` (ZxR adds `Direct Stereo`); BOOLEAN RO; BOOLEAN; BOOLEAN | `Headphones`; `Speakers` (inactive Direct); pin; 0; 1 (unmuted) |
| Optical | `Optical Out Playback Switch`, `Optical Out Mirror Switch` | BOOLEAN / BOOLEAN | 1 / 0 |
| InFX | 19 names (`Enable InFX` … `Mic EQ Band 7`) | switches BOOLEAN; levels INTEGER 0..100; Focus 20..180; VoiceFX ENUM 18; Mic EQ −120..120 (0.1 dB, TLV −12..+12) | `02b` §2.2: InFX 0, NR 1/50, AEC 1, SVM 0/74, Focus 0/30, Morph 0/0, MicEQ 0/0 |
| OutFX | 28 names (`FX Surround` … `Scout Mode`) | switches BOOLEAN; percent 0..100; mode ENUM 3; X-Bass xover 1..100 (10 Hz); EQ dB −120..120 (0.1 dB); EQ Preset ENUM 11; Speaker Config ENUM 5 | `02b` §2.3: Surround 1/67, Dialog 0/50, SVM 1/74/0, Crystalizer 1/65, EQ 0/0, X-Bass 8/1/10, SBX 0, EQ Flat, Speaker 2.0, Scout 0 |
| Monitor | `Mic Monitor Playback Switch` / `Volume` | BOOLEAN / INTEGER 0..100 | 0 / 100 |
| Speaker setup | 24 names: level, distance, redirect, full-range, sub boost, Speaker EQ, polarity | level −12..+12 dB; distance 0..500 cm; redirect xover 10..1000 Hz step 10; switches BOOLEAN | all levels 0, distances 0, redirect off, xover 80, full-range off, sub boost off, Speaker EQ 0, polarity 0 |
| Card model | `Card Model` (iface CARD) | ENUM 1 item, RO | item per §1.1 |

`Output Select` items are `Headphones`, `Speakers` for Z/Zx/Z SE. Do **not**
add `Direct Stereo` until Direct hardware is confirmed. ZxR adds it.

### 1.4 Per-card split

| Element | Z | Zx | Z SE | Kind |
| --- | --- | --- | --- | --- |
| All 82 names above | yes | yes | yes | family-shared |
| `Headphone Jack` | [?] | [?] (ACM) | [?] | card/jack |
| `ACM 600 Ohm Gain` | — | — | — | ZxR only |
| `Direct Output` | — | — | — | ZxR only |
| `Rear RCA In Mute Switch` | — | — | — | ZxR only (DBpro PCM 6) |
| `Direct Stereo` item in `Output Select` | — | — | — | ZxR only |
| `Input Select` | 3 sources | 3 sources | 3 sources | Z3 only |

Z/Zx/Z SE do not have the 600 Ω relay, DBpro, or a proven Direct path. The
Zx ACM can add `Headphone Jack`; it is not a family element until confirmed.
`Input Select` is required by the 3-source mux (`SupportedMultiplexInputs=0x7`,
02 §4.2), but its exact name/implementation is planned, not in the current
source.

### 1.5 ZxR names that must not leak

Do not put these in a Z/Zx/Z SE ALSA map or profile path:

- `Direct Output`, `Direct Stereo` item, PCM 1 `ZxR Direct Stereo`,
  `creative-zxr-direct.conf`.
- `ACM 600 Ohm Gain` (ZxR GPIO 1 relay).
- `Headphone Jack` unless a Zx ACM is confirmed; never on Z/Z SE by default.
- `Rear RCA In Mute Switch`, PCM 6 `Sound Blaster ZxR DBpro Rear RCA In`,
  `line_in` mapping.
- `ZxR ACM`, `ZxR What U Hear`, `Sound Blaster ZxR DBpro Optical In/Out`,
  `Sound Blaster ZxR DBpro Optical Passthrough` names.
- `creative-zxr-output` path and `creative-zxr.conf` ACP set.
- `zxr-ddl-bridge` / PCM 5 as a ZxR-only optical path.
- `ACM`-specific output switching; Z uses `Output Select` only.

`Optical Out Playback/Mirror` and `IEC958` are not ZxR-only; the Z3 versions
use the main codec instead of DBpro.

---

## 2. PCM device map

### 2.1 Z / Zx / Z SE target

| PCM | Name | Z | Zx | Z SE | Direction / format |
| ---: | --- | --- | --- | --- | --- |
| 0 | `Sound Blaster Z` / `Sound Blaster Zx` / `Sound Blaster Z SE` | yes | yes | yes | playback + capture; 2 or 6 ch; S16/S32, 24 msbits; 44.1/48/88.2/96 kHz, playback 192 kHz for 2 ch; 6 ch ≤ 96 kHz |
| 1 | — | — | — | — | Direct Stereo reserved for ZxR; absent |
| 2 | `... What U Hear` | yes | yes | yes | capture; 48 kHz; S32; 2 ch, 6 ch only if a 6-ch WUH cap is added (plan's `Z_CAP_WUH_6CH`; not in current `z.h`) |
| 3 | `... Optical In` | yes | yes | yes | capture; 2 ch; 44.1–96 kHz; main-codec S/PDIF |
| 4 | `... Optical Out` | yes | yes | yes | playback; 2 ch; 44.1–96 kHz; main-codec S/PDIF; IEC958 |
| 5 | `... Optical Passthrough` | [?] | [?] | [?] | playback; S16; 44.1–96 kHz; only if main-codec passthrough is supported |
| 6 | — | — | — | — | DBpro RCA; absent |

Names are proposed (`[D]`) because the current source only has the ZxR names.
The exact PCM 0 name should be `card->shortname` (`Sound Blaster Z`, etc.),
not `ZxR ACM`. PCM 0 and 2 are the only always-needed Z3 devices; 3/4 are the
main-codec optical path; 5 is conditional.

### 2.2 ZxR current (contrast / do not leak)

| PCM | Name | Direction | Notes |
| ---: | --- | --- | --- |
| 0 | `ZxR ACM` | playback + capture | analog; 2/6 ch |
| 1 | `ZxR Direct Stereo` | playback | `CREATIVE_CAP_DIRECT`; 2 ch 44.1–192 kHz |
| 2 | `ZxR What U Hear` | capture | 48 kHz, S32, 2/6 ch |
| 3 | `Sound Blaster ZxR DBpro Optical In` | capture | DBpro codec 2 |
| 4 | `Sound Blaster ZxR DBpro Optical Out` | playback | DBpro optical |
| 5 | `Sound Blaster ZxR DBpro Optical Passthrough` | playback | S16, non-audio |
| 6 | `Sound Blaster ZxR DBpro Rear RCA In` | capture | DBpro RCA |

Source: `cards/z/zxr/zxr_pcm.c:914-1074`, xcaps `:1190-1202`.

**Z3 must not expose PCM 1 or 6, DBpro names, DBpro PCM 3/4/5, or the
`line_in` mapping.** PCM 3/4 remain valid for Z3 but are main-codec S/PDIF,
not DBpro.

### 2.3 ALSA / profile device strings

| Mapping | `device-strings` | Channel map |
| --- | --- | --- |
| analog stereo playback/capture | `hw:%f,0` | `left,right` |
| 5.1 playback | `hw:%f,0` | `front-left,front-right,front-center,lfe,rear-left,rear-right` |
| What U Hear | `hw:%f,2` | `left,right` (2 ch) or 5.1 map if 6 ch |
| Optical In | `hw:%f,3` | `left,right` |
| Optical Out | `hw:%f,4` | `left,right` |
| Optical passthrough (optional) | `hw:%f,5` | `left,right`; S16/non-audio |

No `hw:%f,1` (Direct) and no `hw:%f,6` (DBpro RCA) in the Z3 profile set.

---

## 3. PipeWire profile set

### 3.1 Udev match

One rule file, one line per subsystem ID. `ACTION=="add|change"` is needed
because a module reload/bind only emits `add`, and the boot `change` pass can
lose the race against PipeWire (the ZxR rule documents this).

| Card | `ATTRS{subsystem_device}` | `ID_MODEL_FROM_DATABASE` | `ACP_PROFILE_SET` |
| --- | --- | --- | --- |
| Z | `0x0023`, `0x0024`, `0x0027` | `Sound Blaster Z` | `creative-z.conf` |
| Zx | `0x0025` | `Sound Blaster Zx` | `creative-z.conf` |
| Z SE | `0x0028` | `Sound Blaster Z SE` | `creative-z.conf` |
| ZxR (existing) | `0x0033` | `Sound Blaster ZxR` | `creative-zxr.conf` |

Common match keys:

```udev
SUBSYSTEM=="sound", ACTION=="add|change", KERNEL=="card*"
ATTRS{vendor}=="0x1102", ATTRS{device}=="0x0012"
ATTRS{subsystem_vendor}=="0x1102"
DRIVERS=="snd-hda-codec-creative"
```

The `DRIVERS` guard keeps the rule off a Z card that `snd_hda_intel` +
in-tree `ca0132` still owns. `ENV{ACP_PROFILE_SET}` must be set before
PipeWire first emits the card as an ACP device; hence `add|change` and the
early rule number.

### 3.2 ACP profile set

Install as:

```text
/usr/share/alsa-card-profile/mixer/profile-sets/creative-z.conf
```

`ENV{ACP_PROFILE_SET}="creative-z.conf"` is the ACP profile-set name. The
same file serves Z/Zx/Z SE. Required `[General]`:

```ini
[General]
auto-profiles = no
```

Required mappings (relative to `creative-zxr.conf`):

| Mapping | Direction | Device | Priority | Notes |
| --- | --- | --- | ---: | --- |
| `analog-stereo` | duplex | `hw:%f,0` | 15 | `left,right`; `paths-output=creative-z-output`, `paths-input=analog-input` |
| `analog-surround-51` | output | `hw:%f,0` | 7 | 5.1 FL FR FC LFE RL RR |
| `optical_out` | output | `hw:%f,4` | 1 | main-codec S/PDIF |
| `optical_in` | input | `hw:%f,3` | 1 | main-codec S/PDIF |
| `what_u_hear` | input | `hw:%f,2` | 2 | 2 ch |
| `what_u_hear_51` | input | `hw:%f,2` | 2 | only if 6-ch WUH is confirmed |
| `line_in` | — | — | — | **must not be present**; no DBpro PCM 6 |

Required profiles (same names/priorities as the ZxR set, so node names and
SBC/desktop expectations stay stable):

| Profile | Output mappings | Input mappings | Priority |
| --- | --- | --- | ---: |
| `output:analog-stereo+input:analog-stereo` | `analog-stereo optical_out` | `analog-stereo what_u_hear optical_in` | 6565 |
| `output:analog-surround-51+input:analog-stereo` | `analog-surround-51 optical_out` | `analog-stereo what_u_hear_51 optical_in` | 765 |
| `output:analog-stereo` | `analog-stereo optical_out` | — | 6500 |
| `output:analog-surround-51` | `analog-surround-51 optical_out` | — | 700 |
| `input:analog-stereo` | — | `analog-stereo what_u_hear optical_in` | 65 |
| `basic:output:analog-stereo+input:analog-stereo` | `analog-stereo` | `analog-stereo` | 6560 |
| `basic:output:analog-surround-51+input:analog-stereo` | `analog-surround-51` | `analog-stereo` | 760 |

Differences from `creative-zxr.conf`:

1. No `line_in` mapping; Z/Zx/Z SE have no DBpro RCA/PCM 6.
2. Optical mappings point at main-codec `hw:%f,3`/`hw:%f,4`, not DBpro.
3. No `creative-zxr-direct.conf` / Direct path; Direct is not a Z3 profile.
4. No `ZxR ACM`/`DBpro` descriptions or names.
5. `what_u_hear_51` is conditional on 6-ch WUH; if absent, use
   `what_u_hear` only and keep the surround profile's input mapping 2 ch.
6. Same profile names/priorities and same `paths-input=analog-input`.
7. Zx front-panel input does not add a PipeWire mapping: `Input Select`
   chooses the source on the same PCM 0 capture.

### 3.3 Output path

Install as:

```text
/usr/share/alsa-card-profile/mixer/paths/creative-z-output.conf
```

Content is the ZxR path without any `Output Select` element:

```ini
[General]
type = analog
description = Analog Output
priority = 9900

[Element Master]
switch = mute
volume = merge
override-map.1 = all
override-map.2 = all-left,all-right
```

Do **not** add `[Element Output Select]`: ACP would rewrite it on every
profile switch and move a Direct/Headphones stream to the front output. The
driver/SBC owns `Output Select`.

---

## 4. `config/z/z/` file plan

### 4.1 Source files

```text
config/z/z/
    00-z-override.rules       # inactive template: five PCI subsystem IDs
    89-z-pipewire.rules       # inactive template: five sound-card matches
    creative-z.conf           # shared ACP profile set (Z/Zx/Z SE)
    creative-z-output.conf    # shared output path (Master only)
```

`00-z-override.rules` is the opt-in hand-over. One rule per subsystem ID:

```udev
ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x1102", ATTR{device}=="0x0012", ATTR{subsystem_vendor}=="0x1102", ATTR{subsystem_device}=="0x0023", ATTR{driver_override}="snd-hda-codec-creative", RUN+="/bin/sh -c 'echo $kernel > /sys/bus/pci/drivers_probe'"
```

Repeat for `0x0024`, `0x0027` (Z), `0x0025` (Zx), `0x0028` (Z SE). Use
`ATTR` (PCI device attributes), not `ATTRS`, and keep the `drivers_probe`
RUN for the boot race. Do not include `0x0033` (ZxR already has its own
rule) or `0x0010` (Z legacy/OEM, not claimed).

`89-z-pipewire.rules` has one line per ID with the guard and model name:

```udev
SUBSYSTEM=="sound", ACTION=="add|change", KERNEL=="card*", ATTRS{vendor}=="0x1102", ATTRS{device}=="0x0012", ATTRS{subsystem_vendor}=="0x1102", ATTRS{subsystem_device}=="0x0023", DRIVERS=="snd-hda-codec-creative", ENV{ID_MODEL_FROM_DATABASE}="Sound Blaster Z", ENV{ACP_PROFILE_SET}="creative-z.conf"
```

Repeat for `0x0024`/`0x0027` (Z, same model), `0x0025` (Zx), `0x0028`
(Z SE). Use `ATTRS` (sound-card ancestor attributes), as the ZxR rule does.

### 4.2 Install destinations

| Source | Destination | Mode | Active? |
| --- | --- | --- | --- |
| `00-z-override.rules` | `/etc/udev/rules.d/00-z-override.rules` | 644 | **only after** driver Z support / `z-enable` |
| `89-z-pipewire.rules` | `/etc/udev/rules.d/89-z-pipewire.rules` | 644 | opt-in with the override; guarded by `DRIVERS` |
| `creative-z.conf` | `/usr/share/alsa-card-profile/mixer/profile-sets/creative-z.conf` | 644 | file may exist; used only when `ACP_PROFILE_SET` is set |
| `creative-z-output.conf` | `/usr/share/alsa-card-profile/mixer/paths/creative-z-output.conf` | 644 | file may exist; used by `creative-z.conf` |

Package/source-install location for the inactive templates:
`/usr/share/creative-ae9/z/` (packages) or
`/usr/local/share/creative-ae9/z/` (source), following the AE-7 opt-in
pattern (`ae7-enable`). A future `z-enable` should copy the two rules to
`/etc/udev/rules.d/`, the two profile files to their destinations, and load
the module with `z_family=1` (or add the Z PCI IDs to the id table), then
run `udevadm control --reload-rules` / `udevadm trigger`.

### 4.3 Shared vs per-card

| Item | Shared by Z/Zx/Z SE | Per-card |
| --- | --- | --- |
| `creative-z.conf` | yes | no |
| `creative-z-output.conf` | yes | no |
| Mapping/profile names/priorities | yes | no |
| `Input Select` / 3-source mux | yes (ALSA control) | no PipeWire mapping change |
| `89-z-pipewire.rules` content | common template | `subsystem_device` + `ID_MODEL_FROM_DATABASE` per line |
| `00-z-override.rules` content | common template | `subsystem_device` per line |
| Zx ACM `Headphone Jack` | no | Zx only, and only if confirmed |
| Z SE SpeakerEq model list | no | Z SE app data; no PipeWire change |
| Z/Z SE `VoiceEq` mic presets | no | app data; no PipeWire change |

### 4.4 Differences from `creative-zxr.conf`

| Feature | `creative-zxr.conf` | `creative-z.conf` |
| --- | --- | --- |
| ACP name | `creative-zxr.conf` | `creative-z.conf` |
| Output path | `creative-zxr-output` | `creative-z-output` |
| PCM 0 name | `ZxR ACM` | `Sound Blaster Z`/`Zx`/`Z SE` |
| PCM 1 Direct | present | absent |
| PCM 3 optical in | DBpro | main codec |
| PCM 4 optical out | DBpro | main codec |
| PCM 5 passthrough | DBpro | main codec only if supported |
| PCM 6 RCA | DBpro | absent |
| `line_in` mapping | yes | no |
| `what_u_hear_51` | yes | conditional on 6-ch WUH |
| Direct profile | `creative-zxr-direct.conf` | none |
| `ACM 600 Ohm` | yes (ALSA) | no |
| DDL bridge PCM 5 | ZxR bridge | not part of this profile set |

---

## 5. What must stay inactive

1. **`00-z-override.rules`** must not be installed to
   `/etc/udev/rules.d/` until the driver id table / `z_family` opt-in accepts
   `0023/0024/0025/0027/0028`. The current `creative_pci_tbl[]` only has
   `0012:0033` (ZxR) and `0010:0071/0081`; a Z override would detach
   `snd_hda_intel` and the probe would refuse `CREATIVE_BOARD_Z`/`ZX`/`ZSE`,
   leaving the card unbound (`creative_board_id.c:63-67`,
   `creative_core.c:267-280`).
2. **`89-z-pipewire.rules`** is guarded by
   `DRIVERS=="snd-hda-codec-creative"`, so it cannot match a Z card still on
   `snd_hda_intel`; it is safe to ship, but ship it with the same opt-in as
   the override so a half-enabled state is impossible.
3. **`creative-z.conf` / `creative-z-output.conf`** can be installed (they are
   inert without `ACP_PROFILE_SET`), but do not advertise them as active
   until the driver binds.
4. **ALSA/PCM features not implemented** must not be exposed in an active map:
   `Input Select`, `Headphone Jack` (Z/Z SE), `ACM 600 Ohm Gain`,
   `Direct Output`/PCM 1, PCM 6/`line_in`, PCM 5 passthrough, 6-ch WUH if
   the final cap set does not add it (the plan's `Z_CAP_WUH_6CH` is not in
   current `z.h`).
5. **`creative-zxr-direct.conf`** must never be installed for Z; there is no
   Direct profile.
6. **`zxr-ddl-bridge.service`** must not be installed for Z. A Z3 DDL bridge
   on main-codec PCM 5 is not in this plan; keep it opt-in and separate if it
   is ever added.
7. The **ZxR profile set and output path** remain active only for `0033`;
   never set `ACP_PROFILE_SET="creative-z.conf"` on ZxR or vice versa.

---

## 6. Unknowns

1. **Zx `Headphone Jack`** and **Z/Z SE jack detect**: no proven pin; omit
   until workstream 4.
2. **Direct / PCM 1** on Z/Zx/Z SE: not implemented; no `CREATIVE_CAP_DIRECT`.
3. **600 Ω / `ACM 600 Ohm Gain`** on Z/Zx/Z SE: no `Z_CAP_600OHM`; do not
   expose.
4. **`Input Select`** exact name and ALSA enum order: planned; not in current
   source.
5. **6-ch What U Hear** on Z/Zx/Z SE: plan's `Z_CAP_WUH_6CH` is not in current
   `z.h`; not verified. The profile's `what_u_hear_51` is conditional.
6. **PCM 5 optical passthrough** on main-codec Z3: unverified.
7. **Z3 PCM 0** 192 kHz / 6-ch rate limits: target, not measured.
8. **Z SE SpeakerEq model selection** is app data; no ALSA/PipeWire control.
9. **Profile node names** for Z/Zx/Z SE: proposed from `card->shortname`; the
   app mostly uses PCM numbers, not names.
10. **Runtime ACP emission race**: the ZxR rule's `add|change` pattern is
    required; a `change`-only rule can miss a module reload. Keep `add|change`.

---

## Appendix — Source anchors

| Item | Evidence |
| --- | --- |
| Z/Zx/Z SE PCI IDs | `creative_board_id.c:63-68` |
| Z descriptors/caps | `cards/z/z_cards.c:36-103`; `cards/z/z.h:21-30` |
| ZxR ALSA map | `02b-z-controls.md` §§1–5; `cards/z/zxr/zxr_core.c`, `:1511`, `:1902` |
| ZxR PCM names | `cards/z/zxr/zxr_pcm.c:914-1074`, `:1190-1202` |
| ZxR profile set | `config/z/zxr/creative-zxr.conf` |
| ZxR output path | `config/z/zxr/creative-zxr-output.conf` |
| ZxR udev | `config/z/zxr/89-zxr-pipewire.rules` |
| ZxR override | `config/z/zxr/00-zxr-override.rules` |
| AE-7 opt-in pattern | `scripts/ae/ae7/ae7-enable`; `scripts/dkms-install.sh:503-536` |
| Current Z refusal | `creative_board_id.c:63-67`; `creative_core.c:267-280` |
| Existing install paths | `scripts/dkms-install.sh:24-26`, `:183-185` |
