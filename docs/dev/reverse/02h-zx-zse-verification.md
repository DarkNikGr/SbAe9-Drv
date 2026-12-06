# 02h — Zx / Z SE doc verification

Read-only verification of [Zx.md](../../cards/Zx.md) and
[ZSE.md](../../cards/ZSE.md) against [02](02-command.md),
[02c](02c-z-alsa-map.md), [04](04-hardware.md) and
[04b](04b-z-pinmaps.md). Only those two card docs were corrected; this file
is the evidence log. No driver source edits, no QEMU/VM.

## 0. Result

Identity, PCI/codec IDs, 82-control count and the PCM 0/2/3/4/5 device map
were already correct. The shared config/udev implementation had landed since
02c, so five refinements were needed:

1. `Input Select` now names the three sources explicitly: front mic, front
   aux, rear line-in (02c §1.3).
2. `Headphone Jack` wording was softened from “forbidden on Z/Z SE” to
   “not in the golden map; add only if jack detect is confirmed”. Neither
   card doc now claims a flat prohibition that 02c does not support.
3. PCM 0's 192 kHz/6-ch limits are marked as target `[?]`, not measured.
4. The actual `config/z/z/creative-z.conf` has only the **2-channel**
   `what_u_hear` mapping; `what_u_hear_51` is absent. The docs now say that,
   not that 51 is already mapped conditionally.
5. The actual `config/z/z/89-z-pipewire.rules` uses the shared range
   `ATTRS{subsystem_device}=="0x002[34578]"` and does **not** set
   `ID_MODEL_FROM_DATABASE`. The docs now show the shared rule and explain
   that 0025/0028 are covered by the range; the model comes from `Card Model`
   / hwdb.

## 1. Identity cross-check

| Claim | Zx | Z SE | Evidence |
| --- | --- | --- | --- |
| PCI | `1102:0012` / `0025` | `1102:0012` / `0028` | 04 §2.1; 04b §2 |
| Codec | `11020025`, CAD 1 | `11020028`, CAD 1 | 04 §2.1; 04b §2 |
| `CodecType` | `Zx` | `Zx` | 02 §4.2 (`11020023/24/25/27/28`) |
| `z_card_desc.id` | `Z_CARD_ZX` | `Z_CARD_ZSE` | `cards/z/z_cards.c`; 04b §2 |
| ALSA driver | `SB-Zx` | `SB-ZSE` | 02c §1.1; `z_cards.c` |
| `Card Model` | `Sound Blaster Zx` | `Sound Blaster Z SE` | 02c §1.1 |
| Command stub | `ProductName="Zx"` | `ProductName="Z SE"` | 02 §1.2/§1.3 |
| Product files | 64 | 97 (33 SpeakerEq) | 02 §1.2 |
| `PresetConfig` | 24,496 B, `38c88981…`, no `VoiceEq` | 35,894 B, `57b1aba0…`, 11 `VoiceEq` | 02 §1.2/§3.4 |

## 2. ACM / front panel / input mux

| Claim | Zx | Z SE | Evidence |
| --- | --- | --- | --- |
| ACM / front-panel bundle | yes, ACM product bundle | no ACM; header/FP-detect only | 04 §3 “Front panel / ACM”; 04b §10 cap table |
| `Z_CAP_FRONT_PANEL` | yes | no | 04b §10; `z_cards.c` caps (`Z_SUBFAMILY_Z_CAPS` plus `Z_CAP_FRONT_PANEL` for Zx) |
| `SupportDriveBay` | `1` | `1` | 02 §4.2; 04 §3 |
| 3-source input mux | yes | yes | 02 §4.2 (`SupportedMultiplexInputs=0x7`); 02c §1.3 |
| Exact sources | front mic / front aux / rear line-in | same | 02c §1.3 |
| `Input Select` control | planned | planned | 02c §1.3/§2.1; no current source |
| `Headphone Jack` | optional if ACM jack confirmed | not in golden; only if rear-jack detect confirmed | 02c §1.2/§1.4/§1.5 |

The ACM is a product bundle, not a separate PCI/codec ID. 04 says the Zx
ships an ACM and the Z SE has only a front-panel header; 04b says the five
Z3 GPIO blocks are identical, so ACM differences are not a GPIO-map
difference. Exact ACM jack/button wiring remains a unit-inspection item,
which is why `Headphone Jack` is optional rather than required.

## 3. Controls / app data

| Claim | Zx | Z SE | Evidence |
| --- | --- | --- | --- |
| Golden `scontrols` | 82 + optional `Headphone Jack` (83) | 82 | 02c §1.2/§1.4; 02d §1.1/§1.2 |
| `Output Select` | Headphones/Speakers | Headphones/Speakers | 02c §1.3 |
| `Direct Stereo` | not in golden; hardware `[?]` | same | 02c §1.4; 04b §10 (`Z_CAP_DIRECT` ZxR only) |
| 600 Ω / DBpro / RCA | absent | absent | 02 §4.2; 04b §4/§8 |
| `VoiceEq` mic presets | none | 11 (`Preset1..10`, `PresetDM1`) | 02 §1.2/§3.4; 02b §3.4 |
| `SpeakerEqConfigs` | none | 33 files, same as AE | 02 §1.2/§3.5; 02b §3.5 |
| `Speaker EQ Switch` | present in 82 | present in 82 | 02d §1.1 |
| LED page | none | none | 02 §2.4 |

The app-data split is 2+2, not 3+1: Z + Z SE have `VoiceEq`; Zx + ZxR do not.
Only Z SE among Z has the 33-file `SpeakerEqConfigs`. The 25 profiles and
35 EQ presets are generic Command data; the card-specific exception is
`VoiceEq` (Z/Z SE) and `SpeakerEqConfigs` (Z SE).

## 4. PCM map / config cross-check

02c target mappings versus the actual `config/z/z/creative-z.conf` (02c §3.2/§3.3):

| Mapping | PCM | Zx | Z SE | Note |
| --- | --- | --- | --- | --- |
| `analog-stereo` | `hw:%f,0` | yes | yes | `paths-output=creative-z-output`, `paths-input=analog-input` |
| `analog-surround-51` | `hw:%f,0` | yes | yes | 6 ch FL FR FC LFE RL RR |
| `optical_in` | `hw:%f,3` | yes | yes | main codec |
| `optical_out` | `hw:%f,4` | yes | yes | main codec |
| `what_u_hear` | `hw:%f,2` | yes | yes | 2 ch, present in the actual file |
| `what_u_hear_51` | `hw:%f,2` | no | no | not in current file; add only after 6-ch WUH is proven (02c target was conditional) |
| `line_in` / `rear_rca` | `hw:%f,6` | no | no | DBpro only; forbidden |

PCM 1 (Direct) and PCM 6 (DBpro RCA) are absent on both. PCM 5
(`... Optical Passthrough`) is optional and unverified. Both docs mark
PCM 0's 192 kHz/6-ch limits as target `[?]`. The current `creative-z.conf`
does not map PCM 5.

Udev cross-check against the actual `config/z/z/89-z-pipewire.rules`:

| Card | `ATTRS{subsystem_device}` | `ID_MODEL_FROM_DATABASE` | `ACP_PROFILE_SET` |
| --- | --- | --- | --- |
| Zx | covered by `0x002[34578]` | not set by the rule | `creative-z.conf` |
| Z SE | covered by `0x002[34578]` | not set by the rule | `creative-z.conf` |

The rule matches Z `0023/0024/0027`, Zx `0025` and Z SE `0028` in one line.
The docs were corrected from a per-card `ID_MODEL_FROM_DATABASE` snippet to
the shared range; the model name comes from `Card Model`/hwdb.

The `creative-z-output.conf` implementation is correct: only
`[Element Master]`, no `[Element Output Select]`, so ACP does not rewrite the
driver/SBC output selection.

`config/z/z/{89-z-pipewire.rules,creative-z.conf,creative-z-output.conf}`
are **present**. `00-z-override.rules` is present but **inactive** (shipped
under `/usr/share/creative-ae9/z/` until the driver binds); the docs say so.

## 5. Corrections applied

| File | Correction |
| --- | --- |
| `docs/cards/Zx.md` | `Input Select` sources; `Headphone Jack` optional/confirmed only; PCM 0 192/6-ch `[?]`; current config maps only 2-ch `what_u_hear`; shared udev range/no model; `config/z/z` present. |
| `docs/cards/ZSE.md` | same; `Headphone Jack` moved out of the ZxR-only list and “not in golden, only if rear-jack detect confirmed”; “newest” changed to “2020-new”. |

The AE-only and ZxR-only forbidden lists remain explicit in both docs.

## 6. Remaining unknowns

1. Zx ACM jack/button wiring and whether `Headphone Jack` exists.
2. Z SE rear headphone-jack detect and optional `Headphone Jack`.
3. `Input Select` exact ALSA name, item order and implementation.
4. Direct Stereo / Direct 192 on Zx/Z SE (`Z_CAP_DIRECT` is ZxR-only).
5. Voice Focus / mic-array support on Zx/Z SE.
6. Physical main-codec optical out pin (`0x0c` vs `0x0d`).
7. GPIO pin 1 `ExternalDAC_192KSR_SelPin` vs the in-tree output switch
   toggling pin 1 per output change (04b §4.4).
8. DAC/ADC part number and DAC input (I2S vs internal S/PDIF) for Z3.
9. PCM 5 main-codec passthrough and actual 6-ch What U Hear availability.
10. Z SE `SpeakerEqConfigs` selection mechanism (app vs ALSA model enum).
11. Exact UI/page binding of the 11 `VoiceEq` presets (data and service
    mapping are known; page binding is derived).
12. LED control and Command page gating once the driver binds.
13. Actual PCM 0 192 kHz / 6-ch rate limits; currently target only.
14. `config/z/z/creative-z.conf` currently maps 2-ch What U Hear only;
    `what_u_hear_51` and its profile wiring are not present until 6-ch WUH is
    proven. The config test checks the actual 2-ch mapping and the shared
    range.

## 7. Evidence index

| Topic | Path / section |
| --- | --- |
| Product identity / stubs / counts | `02-command.md` §1.2–1.3 |
| `VoiceEq` / `SpeakerEqConfigs` | `02-command.md` §3.4–3.5; `02b-z-controls.md` §3.4–3.5 |
| Z3 vs ZxR INF split / mux | `02-command.md` §4.2–4.3 |
| ALSA 82 map / PCM map | `02c-z-alsa-map.md` §1.1–2.1 |
| Profile set / output path / udev target | `02c-z-alsa-map.md` §3.1–4.4 |
| Actual config/udev | `config/z/z/89-z-pipewire.rules`, `creative-z.conf`, `creative-z-output.conf`, `00-z-override.rules`, `README.md` |
| PCI/codec / ACM / GPIO / optical | `04-hardware.md` §2, §3, §5–§7 |
| Pin/GPIO/DAC/caps | `04b-z-pinmaps.md` §2–§8, §10 |
| Golden control order | `02d-z-controls-golden.md` §1.1–1.2 |
| Current descriptors | `cards/z/z_cards.c`; `cards/z/z.h` |

Back to [card index](../../cards/README.md) ·
[Zx](../../cards/Zx.md) · [Z SE](../../cards/ZSE.md)
