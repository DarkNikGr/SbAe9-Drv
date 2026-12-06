# 04 — Hardware / PCI / codec map (Z, Zx, ZxR, Z SE)

Status: static analysis, no hardware run. Scope: identify every Z-series PCI
and codec ID, the converters/jacks/GPIO/LED/amp/optical/DBpro wiring, and
separate **family-shared** hardware from **card-only** hardware using the
grouping rule in [README.md](README.md).

## 0. Sources and confidence

| Tag | Source |
|---|---|
| `INF20` | `/home/darknik/work/zxr-v2-win/release/SBZxRDriverInstaller_x/pf/Creative/Sound Blaster Z Series Driver/SBZZxRDriver/Driver/ctHda.inf` (2020, `DriverVer=10/30/2020, 6.0.102.0074`) |
| `INF14` | `/home/darknik/work/zxr-v2-win/cd/Audio/program files/Creative/Sound Blaster Z-Series/Program/Driver/ctHda.inf` (2014, `6.0.102.0032`) |
| `MANUAL` | `/home/darknik/work/zxr-v2-win/extract/agent5/manual.txt` (text of the ZxR CD manual) |
| `CA617` | upstream `sound/hda/codecs/ca0132.c`, Linux `v6.17`, fetched from `https://git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux.git/plain/sound/hda/codecs/ca0132.c?h=v6.17`. **No in-tree source exists on this host**: `find /usr/src /home/darknik/work -name patch_ca0132.c` returned nothing. |
| `ZXR.md` | `/home/darknik/work/zxr-final/docs/ZXR.md` |
| `06-gpio` | `/home/darknik/work/zxr-final/docs/zxr-v2/findings/06-gpio-relay.md` |
| `02-inf` | `/home/darknik/work/zxr-final/docs/zxr-v2/findings/02-inf-registry.md` |
| `14-routing` | `/home/darknik/work/zxr-final/docs/zxr-v2/findings/14-win-firmware-routing.md` |
| `16-dbpro` | `/home/darknik/work/zxr-final/docs/zxr-v2/findings/16-dbpro-rates.md` |
| `04-firmware` | `/home/darknik/work/zxr-final/docs/zxr-v2/findings/04-firmware.md` |
| `18-commander` | `/home/darknik/work/zxr-final/docs/zxr-v2/findings/18-commander-verification.md` |
| `ddl-bridge` | `/home/darknik/work/zxr-final/docs/zxr-v2/ddl-bridge.md` |
| `07-streaming` | `/home/darknik/work/zxr-final/docs/zxr-v2/findings/07-streaming.md` |

`[E]` = value quoted from a file; `[D]` = decode/inference shown; `[?]` = still
unknown. All line numbers are for the file named immediately before them.

## 1. Result

All four cards are **one PCI function** `1102:0012`: the CA0113 HDA
controller with BAR0 (HDA) and BAR2 (vendor region), plus **one CA0132 HDA
codec** (`1102:0011`). The card is selected by the **codec subsystem ID**, not
the PCI subsystem ID. The ZxR adds a **second CA0132** for the optional DBpro
(`1102003F`, codec address 2).

Family-shared (shared with the ZxR, so `cards/z/`): PCI function, CA0113
controller/BAR2, CA0132 codec, DSP OS image, DAC/ADC converter widgets, What
U Hear, 5.1/192 kHz, DSP FX, and the DDL/DTS software encoding path.
Not family-shared: the ZxR DBpro/600 Ω/I2S DACs/relay GPIO; the Z/Zx/Z SE
subfamily alternate DAC map + main-codec optical + different GPIO map; and
the ACM/front-panel wiring on Zx/ZxR. Details in §3.

## 2. PCI and codec identity

### 2.1 PCI IDs

`INF20` lines 44–50 (x86) and 63–69 (x64) bind the controller; lines 53–59
and 72–78 bind the codec. The INF uses four different descriptions:
`Sound Blaster Z`, `Sound Blaster Zx`, `Sound Blaster Z SE`, `Sound Blaster
ZxR`, plus the codec-only `Sound Blaster ZxR DBpro`.

| PCI device | PCI SSID | INF model (`INF20`) | Codec SSID | CAD | 2014 | 2020 | In-tree `CA617` |
|---|---|---|---|---|---|---|---|
| `1102:0012` | `0010` | Sound Blaster Z (`:44`, `:63`) | **ambiguous**: `11020010` was Recon3D in 2014 (`INF14:83`); `INF20` has no `11020010` codec binding, so a 2020 Z on `0010` must present `11020023/24/27` `[D]` | 1 | Recon3D (`INF14:41`) | Z (`:44`) | `QUIRK_SBZ` (`:1300`), then codec decides |
| `1102:0012` | `0023` | Sound Blaster Z (`:45`) | `11020023` (`:53`) | 1 | yes (`INF14:48`) | yes | `QUIRK_SBZ` (`:1301`) |
| `1102:0012` | `0024` | Sound Blaster Z (`:46`) | `11020024` (`:54`) | 1 | yes (`INF14:49`) | yes | **not listed** |
| `1102:0012` | `0025` | Sound Blaster Zx (`:47`) | `11020025` (`:55`) | 1 | yes (`INF14:50`) | yes | **not listed** |
| `1102:0012` | `0027` | Sound Blaster Z (`:48`) | `11020027` (`:56`) | 1 | yes (`INF14:51`) | yes | `QUIRK_SBZ` (`:1302`) |
| `1102:0012` | `0028` | Sound Blaster Z SE (`:49`, `:1194`) | `11020028` (`:57`) | 1 | **absent** | yes | **not listed** |
| `1102:0012` | `0033` | Sound Blaster ZxR (`:50`, `:1200`) | `11020033` (`:58`) | 1 | yes (`INF14:52`) | yes | `QUIRK_SBZ` (`:1303`) → codec `11020033` → `QUIRK_ZXR` (`:9949–9953`) |
| — (codec only) | — | Sound Blaster ZxR DBpro (`:59`, `:1201`) | `1102003F` | **2** | yes (`INF14:65`) | yes | `QUIRK_ZXR_DBPRO` (`:9955`) |

Not Z-family, listed only to keep the table honest: Recon3D `0013…0018` (`INF14:54–59`) and
`F012` (`INF14:40`; removed from the 2020 model list), AE-5 `0051`,
AE-5 Plus `0191` (`INF20`), AE-3 `0061` (`creative_board_id.c:48`).

`0010` cannot identify a board by itself: 2014 calls it Recon3D, 2020 calls
it Sound Blaster Z, and `creative_board_id.c:59` already classifies it as Z.
The codec SSID is the discriminator, exactly as upstream `sbz_detect_quirk()`
does (`CA617:9949`).

### 2.2 Controller, codec and bridge

| Item | Value | Evidence |
|---|---|---|
| PCI function | `1102:0012` | `INF20:44–50`, `creative_board_id.c:38–68` |
| PCI function role | **CA0113** HDA controller: BAR0 = HDA, BAR2 = vendor MMIO | `CA617:3641–3645`: “The ca0113 acts as the HDA bus for the pci-e based cards, and has a second mmio region, region2” |
| HDA codec | **CA0132**, `1102:0011`, one function per card | `INF20:53–59`; `CA617:9704–9706` (`spec->dacs[0..2] = 0x2/0x3/0x4`) |
| Main codec address | CAD **1** | `zxr_core.c:13` `ZXR_MAIN_CAD 1` |
| Second codec | **CA0132** DBpro, `1102003F`, CAD **2** | `INF20:59`; `zxr.h:23` `ZXR_DBPRO_CAD 2`; `zxr_core.c:14–16` |
| GPIO block | CA0113 BAR2 `+0x320`: low nibble pin, bit 8 value | `CA617:3655–3665`; `zxr_core.c:40–42` |
| I2C/SPI/DSD block | CA0113 BAR2: `0x800` I2C `IC_CON`, `0x804` `IC_TAR`, `0x86c` enable, `0x20c` command | `cards/ae/ae9/ae9_post.c:22–28`; `cards/common/creative.h:542–545`; `CA617:3675–3690` |
| Host-side bridge | optional ASMedia ASM1083/1085 on the slot; driver detects `bus->self` vendor `0x1b21`, device `0x1080` | `creative_core.c:3956–3968` |
| Other bridge | none identified. The CA0132 is not a bridge; the card's PCIe endpoint is the CA0113 | this section |

## 3. Family-shared vs card-only

`F` = shared with the ZxR (family, README rule); `Z3` = shared only by
Z/Zx/Z SE (goes in `cards/z/z/z.c`, not the family core); `C` = card-specific
(one card, or a product bundle, not shared by all four); `—` = absent;
`?` = unknown.

| Hardware item | Z | Zx | Z SE | ZxR | Scope | Evidence |
|---|---|---|---|---|---|---|
| PCI `1102:0012`, CA0113, BAR0/BAR2 | ✅ | ✅ | ✅ | ✅ | **F** | §2.2 |
| HDA codec CA0132 `1102:0011` | ✅ | ✅ | ✅ | ✅ | **F** | `INF20:53–59` |
| DSP OS (`ctefx.bin`) | ✅ | ✅ | ✅ | ✅ | **F** | `04-firmware:283–293` (one main OS, per-board overlay) |
| DAC widgets `0x02/0x03/0x04` | ✅ | ✅ | ✅ | ✅ | **F** | `CA617:9704–9706`; `zxr_core.c:23–26` |
| ADC widgets `0x07/0x0a` | ✅ | ✅ | ✅ | ✅ | **F** | `CA617:9775–9785`, `9805–9810` |
| What U Hear pin `0x13` | ✅ | ✅ | ✅ | ✅ | **F** | `INF20:749`; `zxr_core.c:29–30` |
| Pins `0x0b/0x0f/0x10/0x11/0x12` | ✅ | ✅ | ✅ | ✅ | **F widget / C pincfg** | `INF20:689–750`; §4 |
| 5.1 analog, 192 kHz stereo | ✅ | ✅ | ✅ | ✅ | **F** | `ZXR.md:8–16`; `INF20:971–973` |
| DSP FX (SBX/EQ/Scout/CV/speaker cfg) | ✅ | ✅ | ✅ | ✅ | **F** | `ZXR.md:55–70` |
| DDL/DTS encode | ✅ | ✅ | ✅ | ✅ | **F software** | `07-streaming.md:61–64`, `446–449` |
| GPIO *transport* (`0x320`/verbs) | ✅ | ✅ | ✅ | ✅ | **F** | `CA617:3641–3665` |
| **GPIO pin map** | `{0,1,2,4,5,7}` | same | same | `{0,1,2,3,4,5}` | **C** | `INF20:760–811`; §5 |
| **Alternate DAC map** (`0xff010200`) | ✅ | ✅ | ✅ | — | **Z3** | `INF20:814–837`; `14-routing.md:130–180` |
| **Main-codec optical** | ✅ | ✅ | ✅ | — | **Z3** | `INF20:667–685`; §6 |
| External DAC reset / 192K select | ✅ pins 5/1 | same | same | pins 0/4 | **C** | `INF20:761–811` |
| **600 Ω load relay** | — | — | — | ✅ GPIO 1 | **C (ZxR)** | `INF20:803`; `06-gpio:400–430` |
| HP amp shutdown (`HPAMP_SHDN`) | ✅ GPIO 4 | same | same | — | **Z3** | `INF20:765`, `772`, `779`, `786`, `794` |
| Surround mute relay | — | — | — | ✅ GPIO 3 | **C (ZxR)** | `INF20:805`; `06-gpio:250–300` |
| **DBpro second codec** | — | — | — | ✅ `003F` CAD2 | **C (ZxR)** | `INF20:59`; `zxr.h:19–28` |
| Front panel / ACM | header | ACM (bundle) | header | ACM (external; `SupportDriveBay=0`) | **C** | `INF20:882–932` (`SupportDriveBay=1` Z, `0` ZxR); `MANUAL:190–221` |
| Jack sense | `FP_Detect` pin 2 | same | same | pin-sense only | **C** | `INF20:763`; `06-gpio:410–430` |
| LED control | ? | ? | ? | none | **?** | `ZXR.md:74`; no LED key in `INF20`; `CA617:3651` |
| DSD | ? (no path found) | ? | ? | ❌ PCM-only DACs | **C/—** | `ZXR.md:221–226` |
| Calib delay | 198 µs | 198 µs | 198 µs | 220 µs (C/Sub, Rear) | **C data** | `INF20:911–936`; `CA617:7753–7761` |

The ACM is a product bundle, not a PCI/codec ID. `INF20` only exposes
`SupportDriveBay` (`1` for Z/Zx/Z SE, `0` for ZxR); “Zx ships an ACM” is
product knowledge and needs a unit inspection to confirm which header pins it uses.

The important split is therefore **three layers**, not two:

1. `cards/z/` family: CA0132/CA0113 engine, common PCM/DSP/FX, 5.1, WUH,
   shared pin widgets.
2. `cards/z/z/z.c`: the Z/Zx/Z SE hardware profile (alt DAC map, GPIO map,
   main-codec optical, 198 µs, front-panel/ACM).
3. `cards/z/zxr/`: the ZxR hardware profile (DBpro, 600 Ω, I2S DACs,
   surround relay, 192KSR, 220 µs, PLL).

## 4. Converters (DAC/ADC)

| | Z (`0023/24/27`) | Zx (`0025`) | Z SE (`0028`) | ZxR (`0033`) |
|---|---|---|---|---|
| Codec SSID | `11020023/24/27` | `11020025` | `11020028` | `11020033` + `1102003F` |
| DAC path flags | `UseSPDIFDAC=1`; `UseI2SDAC` absent; `UseAltDACMapping=1`; `AltDACMapping=0xff010200` | same | same | `UseSPDIFDAC=1`; `UseI2SDAC=1`; `UseAltDACMapping=0`; `AltDACMapping=0xff010200` |
| DAC part | **unknown**; external DAC implied by `ExternalDACReset_Pin` / `ExternalDAC_192KSR_SelPin`, but the part and input (I2S vs internal S/PDIF DAC) are not named `[D]` | same | same | **TI PCM1794A** front L/R + **TI PCM1798** rear/center/sub (`ZXR.md:221–222`) |
| DAC2PORT (Windows/Linux output switch) | speakers `0x18`, headphones `0x12` (`CA617:1411–1430`) | same | same | speakers `0x24`, headphones `0x21` (`CA617:1433–1453`) |
| ADC nodes | `0x07` rear mic/line-in, `0x08` front mic if no DSP, `0x0a` WUH (`CA617:9775–9785`) | same | same | `0x07` mic, `0x08` **not connected**, `0x0a` WUH (`CA617:9800–9810`); DBpro `0x08` RCA aux in, `0x09` optical in (`CA617:9815–9822`) |
| ADC part | CA0132 internal converter (no external ADC named) `[D]` | same | same | main = CA0132 internal; DBpro = CA0132 codec-2 internal pair (`16-dbpro:22–33`) |
| ADC rate evidence | unknown | unknown | unknown | DBpro `0x08` = `0x000a05e4` (16/44.1/48/88.2/96/192, 16/24) (`16-dbpro:33–52`); `0x09` not captured (`16-dbpro:53–60`) |
| Max 5.1 rate | not measured; INF sets `MultichannelBasicRatesOnly=2` (`INF20:890`) | not measured (`INF20:898`) | not measured (`INF20:906`) | 96 kHz measured (`ZXR.md:8`; `INF20:930`) |

Notes:

- The `0x02/0x03/0x04` values are **CA0132 DAC widget NIDs**, not chip part
  numbers. On the ZxR they feed the external I2S DACs; the Windows
  `UseI2SDAC=1` / `UseAltDACMapping=0` pair selects that path (`14-routing:130–180`).
- On Z/Zx/Z SE the `AltDACMapping=0xff010200` path emits DSP destinations
  `E0…E5`; `UseI2SDAC` is absent. This is a Z3 route difference, not a ZxR
  one (`14-routing:280–300`).
- The ZxR manual claims “127dB signal-to-noise ratio (SNR)” for the external
  DACs (`MANUAL:983–984`); the ZxR DBpro claims “123dB” ADCs
  (`MANUAL:138–139`).
- **No DAC/ADC part number for Z, Zx or Z SE exists in the artifacts.** Do
  not copy the ZxR's PCM1794A/PCM1798 claim to them.

## 5. GPIO map

Decode from `06-gpio:140–210` and `02-inf:189–214`: low byte = physical pin,
byte 1 = path flag (`1` = CA0113 vendor block), byte 2 = `0x02` inverted /
`0x03` jack-detect, `0xFFFFFFFF` = not fitted.

| Function | Z / Zx / Z SE (`INF20`) | ZxR (`INF20`) |
|---|---|---|
| `AntiPop_MutePin` | `0x00000000` → pin **0** | not fitted (`0xFFFFFFFF` in `06-gpio:180`) |
| `ExternalDACReset_Pin` | `0x00000005` → pin **5** | `0x00010000` → pin **0** |
| `ExternalDAC_192KSR_SelPin` | `0x00000001` → pin **1** | `0x00010004` → pin **4** |
| `FP_DetectPin` | `0x03010002` → pin **2**, input/jack-detect | not fitted |
| `HPAMP_SHDNPin` | `0x02010004` → pin **4**, inverted | not fitted |
| `Front_MutePin` | `0x00010007` → pin **7** | `0x02010002` → pin **2**, inverted |
| `Surround_MutePin` | not fitted | `0x02010003` → pin **3**, inverted |
| `HP_MutePin` | not fitted | `0x02010005` → pin **5**, inverted |
| `HPLoad_SelPin` | not fitted | `0x00010001` → pin **1** |
| `FPHPCenterLFE_SelPin` | not fitted | not fitted |
| `RearLineMicFPMic_SelPin` | not fitted | not fitted |
| `FPMicFPAux_SelPin` | not fitted | not fitted |

Z/Zx/Z SE values: `INF20:760–794`; ZxR values: `INF20:797–811`.

In-tree corroboration (`CA617`):

- Z (`QUIRK_SBZ`) output switch writes pins **{7, 4, 1}**:
  speakers `{0,1,1}`, headphones `{1,1,0}` (`CA617:1411–1430`).
- ZxR (`QUIRK_ZXR`) writes pins **{2, 3, 5}**:
  speakers `{1,1,0}`, headphones `{0,1,1}` (`CA617:1433–1453`).
- Shutdown/exit writes pins **0, 1, 4, 5, 7** on both profiles
  (`CA617:8883–8898`, `8950–8965`).

**Open point:** on Z the INF flags pins 0/1/5 as path 0 (standard HDA GPIO
verbs) and pins 2/4/7 as path 1 (CA0113 vendor block). In-tree writes *all*
of them through BAR2 `0x320` (`CA617:3655–3665`). Whether BAR2 reaches the
path-0 pins on a Z is unproven; see §9, experiment 3.

## 6. Connectors and pin widgets

Config-default decode follows `02-inf:235–257`. Z/Zx/Z SE values are the
per-card `PinConfig` overrides (`INF20:689–731`); `0x0c/0x0d/0x0e` and
`0x13` come from the global default block (`INF20:667–687`). ZxR values are
`INF20:733–750`.

| NID | Z / Zx / Z SE | ZxR codec 1 | ZxR codec 2 (DBpro) |
|---|---|---|---|
| `0x0b` | `0x01017010` — 3.5 mm rear **Line Out** front L/R | `0x01047110` — **RCA** front L/R | — |
| `0x0c` | `0x014510f0` — **S/PDIF Out 1** (optical) | `0x414510f0` — **disabled** (no physical) | optical **out** (driver PCM 4/5) `[D]` |
| `0x0d` | `0x014510f0` — **Digital Out** (optical) | `0x014510f0` — enabled, **no connector on the main board** `[?]` | — |
| `0x0e` | `0x01c520f0` — **S/PDIF In** (optical) | `0x41c520f0` — **disabled** | optical **in** (driver PCM 3) `[D]` |
| `0x0f` | `0x0221701f` — 3.5 mm rear **HP Out** | `0x0122711f` — **6.3 mm (1/4")** rear HP | — |
| `0x10` | `0x01017012` — 3.5 mm **Center/LFE or FP HP** | `0x01017111` — 3.5 mm **ACM HP / Center-LFE** | — |
| `0x11` | `0x01017011` — 3.5 mm **Rear L/R** / LineMicIn2 | `0x01017114` — 3.5 mm **Rear L/R** | **RCA aux in** (driver PCM 6) `[D]` |
| `0x12` | `0x01a170f0` — 3.5 mm **Mic In / LineIn1** | `0x01a271f0` — **6.3 mm Mic In** | — |
| `0x13` | `0x908700f0` — **What U Hear** fixed/internal | same | — |

Physical connectors (ZxR, `MANUAL`):

- Main board SB1510 (`MANUAL:89`): 6.3 mm mic (`:112–115`), 6.3 mm HP
  (`:117–120`), RCA Line Out 1/2 front L/R (`:123–126`), 3.5 mm Rear L/R
  (`:129–131`), 3.5 mm Center/Sub (`:126–129`), DBpro connector (`:132`).
- DBpro (`MANUAL:137–176`): RCA Aux-In 1/2 (L/R) (`:161–166`), Optical
  S/PDIF Out (`:167–170`), Optical S/PDIF In (`:171–175`), main-board
  connector. **The manual’s DBpro section lists no analog 5.1 outputs**; the 5.1 outputs are
  on the main board. (This corrects the shorthand in
  `docs/cards/ZxR.md:12–14`.)
- ACM (`MANUAL:190–221`): 6.3 mm and 3.5 mm mic and HP jacks, volume knob,
  beamforming mic. The ACM HP is pin `0x10` in the driver
  (`zxr_core.c:19`); the ACM mic shares the `0x12`/ADC `0x07` path — there
  is no separate ACM-mic ADC in-tree (`CA617:9805`).

Z/Zx/Z SE connectors are only known from the pin defaults: one 3.5 mm
front/rear output pair, one 3.5 mm rear/center pair, one 3.5 mm mic/line
input, one 3.5 mm HP, and optical S/PDIF on `0x0c/0x0d/0x0e`. The exact
physical labels and which of `0x0c`/`0x0d` is the TOSLINK are **unknown**
(§9).

## 7. Headphone amp, optical/DDL, LED, DBpro

### 7.1 Headphone amp

| | Z / Zx / Z SE | ZxR |
|---|---|---|
| Control | `HPAMP_SHDNPin` GPIO **4** (inverted), no load select | `HPLoad_SelPin` GPIO **1** (600 Ω relay) + `HP_MutePin` GPIO **5**; `ExternalDAC_192KSR` GPIO 4 |
| Spec | **unknown**; no software gain/load control | “80mW into 600 ohm headphone amplifier” (`MANUAL:983–984`); “ACM 600 Ohm Gain” relay (`ZXR.md:55`, `06-gpio:400–430`) |
| In-tree | `has_headphone_gain = false`; pins 7/4/1 (`CA617:1411–1430`) | `has_headphone_gain = true`; pins 2/3/5 (`CA617:1433–1453`) |
| 600 Ω | **no** | **yes** |

### 7.2 Optical / DDL / DTS

| | Z / Zx / Z SE | ZxR |
|---|---|---|
| Optical out | main codec `0x0c`/`0x0d` per `INF20:667–685`; which is the physical jack is **unknown** | DBpro codec 2 `0x0c` (driver PCM 4 audio / PCM 5 passthrough, `zxr_pcm.c:1187–1196`); main codec `0x0c` disabled by `INF20:735` |
| Optical in | main codec `0x0e` | DBpro codec 2 `0x0e` (driver PCM 3, `zxr_pcm.c:1189–1194`) |
| Main codec `0x0d` | digital out enabled | enabled by `INF20:737` but **no connector identified**; do not add a PCM without a loopback (`02-inf:587–593`) |
| DDL / DTS Connect | **software encoders** `CTDDLEnc.dll` / `CTDTSIEn.dll`, not a DSP/hardware block (`07-streaming.md:61–64`, `390–449`) | same; Windows uses a software encoder endpoint, 0 SCP frames (`18-commander:94`) |
| Passthrough | IEC 61937 on the optical out | PCM 5 (`zxr_pcm.c:1189–1196`; `ddl-bridge:22–40`) |

### 7.3 LED

| Card | Finding |
|---|---|
| Z / Zx / Z SE | No LED key in `INF20`; no LED code in the in-tree Z quirk; on-card LED presence and control are **unknown**; no LED is modelled. |
| ZxR | “LED / lighting — no ZxR lighting control” (`ZXR.md:74`). No LED key in `INF20`. |
| Note | The AE-5 uses CA0113 GPIO 2/3 for LED colour (`CA617:3650–3653`). On Z, GPIO 2 is `FP_Detect` and GPIO 3 is not fitted, so the AE-5 LED recipe must not be copied. |

### 7.4 DBpro

| Item | Value | Evidence |
|---|---|---|
| Presence | optional daughter board on the ZxR only | `docs/cards/ZxR.md:3–4`; `zxr_core.c:124–190` |
| Codec | second CA0132, `1102003F`, CAD 2 | `INF20:59`; `zxr.h:23`; `zxr_core.c:14–16` |
| Windows binding | Microsoft `MSHDAudio`, **not** Creative `SoundCore3D`; no `CodecConfig/PinConfig/DriverSettings\1102003F` | `INF20:59`; `02-inf:55–60` |
| Connectors | RCA aux in L/R, optical out, optical in | `MANUAL:137–176` |
| ADC spec | “professional grade 123dB analog-to-digital converters” | `MANUAL:138–139`, `1095` |
| ADC / pins | `0x08` RCA in on pin `0x11`; `0x09` optical in on pin `0x0e`; digital out `0x05` | `CA617:9815–9822`; `zxr_pcm.c:1189–1205` |
| Rates | 44.1/48/88.2/96 kHz; 192 kHz not advertised (optical link ≤96 kHz) | `16-dbpro:7–20`, `33–60` |
| Hotplug/wake | probe-gated PCMs; STATESTS adoption; capture wakes a sleeping codec | `zxr_core.c:118–190`; `zxr.h:169–176` |

## 8. What the in-tree ca0132 driver already knows

The comparison file is `CA617` (Linux v6.17). It is **not** present on this
host; do not cite a local `/usr/src` path.

| In-tree item | What it does | Z | Zx | Z SE | ZxR |
|---|---|---|---|---|---|
| PCI quirk IDs | `0010/0023/0027` → `QUIRK_SBZ`; `0033` → `QUIRK_SBZ` then codec detect (`CA617:1300–1303`) | ✅ | ❌ | ❌ | ✅ |
| Codec detect | `11020033` → `QUIRK_ZXR`; `1102003F` → `QUIRK_ZXR_DBPRO`; else `QUIRK_SBZ` (`CA617:9949–9960`) | ✅ (default) | ❌ never reached | ❌ never reached | ✅ |
| Pin configs | `sbz_pincfgs[]` (`CA617:1207–1220`), `zxr_pincfgs[]` (`CA617:1222–1234`) | ✅ | ❌ | ❌ | ✅ |
| Output switch | DAC2PORT + GPIO sets per quirk (`CA617:1411–1453`) | ✅ | ❌ | ❌ | ✅ |
| Headphone gain | ZxR-only control (`CA617:1433`, `6911`) | — | — | — | ✅ |
| Calib delay | 198 µs Z (`CA617:7753–7756`), 220 µs ZxR (`CA617:7758–7761`) | ✅ | ❌ | ❌ | ✅ |
| CA0113 MMIO init | SBZ vs ZXR tables (`CA617:9247–9324`) | ✅ | ❌ | ❌ | ✅ |
| ZxR surround PLL | `zxr_pre_dsp_setup()` for the alternative surround DACs (`CA617:9209–9245`) | — | — | — | ✅ |
| DBpro | `QUIRK_ZXR_DBPRO`: ADC `0x08`, pin `0x11`, dig `0x05/0x09` (`CA617:9815–9822`) | — | — | — | ✅ |
| Input enum | Z has the rear/front mic enum; ZxR does not (`CA617:7156–7175`) | ✅ | ❌ | ❌ | — |
| Z/Zx/Z SE alt DAC map | **not implemented**; Windows-only `0x22864` path (`14-routing:130–180`, `280–300`) | ❌ | ❌ | ❌ | — |

So the in-tree driver already supplies the **ZxR** pin/GPIO/DAC2PORT model and
a **Z** model for `0023/0027`, but:

- it has **no PCI entries for `0024`, `0025`, `0028`**, so those cards fall
  through to `QUIRK_NONE` and the generic mixer/pin defaults;
- it has no Z-family board abstraction; the Z and ZxR differences are a
  `switch (quirk)`;
- it does not implement the Z/Zx/Z SE alternate DAC mapping, the Z
  `FP_Detect` jack path, the Z `HPAMP_SHDN`/`AntiPop`/external-DAC-reset
  pins, or the Z optical endpoints on the main codec.

## 9. Unknown hardware facts and the experiment that closes each

| # | Unknown | Why it matters | Capture / experiment |
|---|---|---|---|
| 1 | Z/Zx/Z SE DAC and ADC part numbers; whether the DAC is fed by I2S or the internal S/PDIF DAC | determines `route_init`, 192 kHz support, and whether `ExternalDACReset`/`192KSR` must be driven | board photos/teardown; `lspci -nnvv`; `cat /proc/asound/cardX/codec#*`; scope the `Asi*`/S/PDIF pins while playing 44.1/192 kHz |
| 2 | Z/Zx/Z SE optical mapping: `0x0c` vs `0x0d` out, `0x0e` in | needed for the optical PCM devices and pin widgets | play 1 kHz on each candidate PCM/pin, optical loopback; read `AC_VERB_GET_PIN_SENSE`; physical inspection |
| 3 | Z path-0 GPIO pins (0/1/5): BAR2 `0x320` vs HDA `0x715` | in-tree writes all via BAR2; Windows routes path-0 via NID 1 verbs | write pin 0/1/5 both ways and measure DAC reset / 192K relay / anti-pop; read back `0x320` and `0xf15` |
| 4 | Z `FP_Detect` pin 2 polarity and which jack it senses | jack-detect policy | plug/unplug HP/mic, read GPIO 2 and `GET_PIN_SENSE` on `0x0f/0x10/0x12` |
| 5 | Z `HPAMP_SHDN` pin 4 polarity/effect | headphone amp on/off | toggle pin 4 with output muted, measure HP jack; A/B in-tree `{7,4,1}` sets |
| 6 | Z `ExternalDAC_192KSR` pin 1: is it toggled at 192 kHz? | 192 kHz stability | play 44.1 vs 192 kHz, read/scope pin 1; A/B with pin forced |
| 7 | ZxR `ExternalDAC_192KSR` pin 4: Windows toggles it, Linux never does | 192 kHz margin; `02-inf:576–583` | Windows SCP/GPIO trace or scope pin 4 during a 96↔192 switch |
| 8 | ZxR main-codec `0x0d`: any physical connector? | whether a codec-1 S/PDIF PCM is missing | optical/coax loopback on the main board; continuity |
| 9 | ZxR DBpro optical ADC `0x09` rate list | 44.1/88.2/96 capture claim | write `params 2 0x09 0x0a` to the debugfs `cmd` file; loopback at each rate (`16-dbpro:53–60`) |
| 10 | `0010` vs Recon3D, and the real codec SSID of `0024/0025/0028` | board selection must not trust PCI SSID | `lspci -nn`, `cat /proc/asound/cardX/codec#0` on each card; compare `AC_PAR_SUBSYSTEM_ID` |
| 11 | Z/Zx/Z SE 5.1 above 48 kHz (`MultichannelBasicRatesOnly=2`) | rate policy; ZxR is 96 kHz today | 6-ch `aplay` at 48/96 kHz per card; `hw_params` + loopback |
| 12 | Zx/Z SE ACM/front-panel wiring and mic mux | separate FP mic/HP controls | plug tests on `0x10`/`0x11`/`0x12`, read pin sense; check whether the ACM is detected |
| 13 | LED control on Z/Zx/Z SE | cosmetic; avoid copying AE-5 GPIO2/3 | write GPIO 0–7 one at a time with audio muted, watch the LED |

## 10. What this means for our driver

### 10.1 Board IDs

`creative_board_id.c` currently maps **all** Z-family PCI IDs to
`CREATIVE_BOARD_ZXR` (`:59–65`). That makes every Z/Zx/Z SE probe enter
`zxr_identify()` and fail with “detected … not supported by this driver yet”
(`zxr_core.c:209–230`). Split the kind:

| Kind | PCI SSID | Codec SSID that confirms it | Notes |
|---|---|---|---|
| `CREATIVE_BOARD_ZXR` | `0033` | `11020033` (+ optional `1102003F` at CAD 2) | keep existing |
| `CREATIVE_BOARD_Z` | `0010`, `0023`, `0024`, `0027` | `11020023/24/27`; `11020010` = Recon3D, not Z | codec decides; do not trust `0010` |
| `CREATIVE_BOARD_ZX` | `0025` | `11020025` | |
| `CREATIVE_BOARD_ZSE` | `0028` | `11020028` | 2020-only |

Keep the existing two-stage flow: classify as a Z-family candidate, map
BAR0/BAR2 with the same layout (`creative_core.c:308–335`), then read the
codec SSID and select the board. Do **not** add `003F` to the PCI table; it
is a codec, not a PCI function.

### 10.2 Caps

Add Z caps (do not reuse the AE `CREATIVE_CAP_*` bits blindly). Suggested
minimum, each tied to a table above:

```c
#define CREATIVE_CAP_Z_DBPRO          BIT(n) /* ZxR: codec 2, PCM 3/5/6, wake */
#define CREATIVE_CAP_Z_600OHM         BIT(n) /* ZxR: GPIO 1 load relay */
#define CREATIVE_CAP_Z_I2S_DAC        BIT(n) /* ZxR: PCM1794A/PCM1798 path */
#define CREATIVE_CAP_Z_SURROUND_RELAY BIT(n) /* ZxR: GPIO 2/3/5 */
#define CREATIVE_CAP_Z_MAIN_OPTICAL   BIT(n) /* Z/Zx/ZSE: codec-1 0x0c/0x0d/0x0e */
#define CREATIVE_CAP_Z_ALT_DACMAP     BIT(n) /* Z/Zx/ZSE: 0xff010200 route */
#define CREATIVE_CAP_Z_HPAMP_SHDN     BIT(n) /* Z/Zx/ZSE: GPIO 4 */
#define CREATIVE_CAP_Z_FRONT_PANEL    BIT(n) /* Zx/ZxR: ACM/FP header */
#define CREATIVE_CAP_Z_192KSR         BIT(n) /* both, different pin */
#define CREATIVE_CAP_Z_FP_DETECT      BIT(n) /* Z/Zx/ZSE: GPIO 2 */
```

The caps should drive the output/PCM/control paths; they are the replacement
for the current `creative_is_zxr()` pointer test (`cards/common/creative.h:593`).

### 10.3 Ops and per-card data

The common `struct creative_board_ops` (`cards/common/creative_board.h:70–120`)
is AE-centric. Add the Z hooks in `cards/z/z.h` and keep the common struct for
the hooks the generic core actually calls. Per board provide:

| Op/data | Z | Zx | Z SE | ZxR |
|---|---|---|---|---|
| `identify` (codec SSID) | `11020023/24/27` | `11020025` | `11020028` | `11020033` + `1102003F` |
| `pincfg[]` | `sbz_pincfgs` (`CA617:1207`) | same | same | `zxr_pincfgs` (`CA617:1222`) |
| `gpio_map` | pins 0/1/2/4/5/7 | same | same | pins 0/1/2/3/4/5 |
| `out_set` (DAC2PORT + pins) | `0x18/0x12`, `{7,4,1}` | same | same | `0x24/0x21`, `{2,3,5}` |
| `hp_gain` | false | false | false | true (relay) |
| `calib_delay_us` | 198 | 198 | 198 | 220 (C/Sub, Rear) |
| `route_init` | alt DAC map `0xff010200` | same | same | I2S path, 192KSR |
| `pcm_init` | no DBpro; main-codec optical in/out (device count to verify) | same | same | 7 devices (DBpro) |
| `controls_add` | input enum, jack detect | + ACM | input enum, jack detect | no input enum, 600 Ω, DBpro |

### 10.4 Files

| File | Contents |
|---|---|
| `cards/z/z.h` | family caps, Z board structs, pin/GPIO/out-set types, shared prototypes |
| `cards/z/z_family.c` | unity-build include order and family detect/dispatch |
| `cards/z/z_core.c` | shared output/jack/controls |
| `cards/z/z_pcm.c` | shared processed/Direct/WUH/optical PCM descriptors |
| `cards/z/z_seq.c` | shared start-up and route sequences |
| `cards/z/z_fx.c` | shared DSP FX (SBX/EQ/Scout/speaker config) |
| `cards/z/z/z.c` | **Z/Zx/Z SE only**: `0xff010200` route, GPIO `{0,1,2,4,5,7}`, main-codec optical, 198 µs, `sbz_pincfgs`, FP input |
| `cards/z/zxr/zxr_*.c` | **ZxR only**: DBpro, 600 Ω, PCM1794A/PCM1798, surround relay, 192KSR, 220 µs, PLL |
| `cards/z/zx/zx.c` | Zx only: ACM/front-panel quirks, if any code is needed |
| `cards/z/zse/zse.c` | Z SE only: ID/bundle quirks, if any code is needed |

`docs/dev/REFACTOR-PLAN.md:61–66` currently lists only `cards/z/z/` for the
Z/Zx/Z SE quirks. That is enough if Zx and Z SE need no code; create
`cards/z/zx/` and `cards/z/zse/` only when a real difference appears. Keep
Z-only data out of `cards/common/` (README rule).

### 10.5 Tests

- Fixture-test the codec-SSID decision for `11020010/23/24/25/27/28/33/3F`
  without hardware (the current `creative_codec_names[]` is already a
  fixture table, `creative_board_id.c:71–100`).
- Reuse `tests/z-family-smoke.sh` (named in `docs/cards/Z.md`) for probe.
- Add a table test that every Z board's pincfg/GPIO/out-set matches the INF
  values in §5–§6, and a hardware test that reads back the pins before
  trusting `0x320` for the Z path-0 pins.
