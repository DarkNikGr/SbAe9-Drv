# 01b — 0075 per-card settings, codec-type tables, FLS selector

Workstream 1b. Read-only static analysis of the latest package
(`master_x/tmp/ZDriver/SBZxRDriverInstaller.exe`, driver `6.0.102.0075`).
No driver source edited, no VM/QEMU run. Every line/address below comes from
the extracted 0075 files under
`/tmp/zxr_mx3/pf/Creative/Sound Blaster Z Series Driver/SBZZxRDriver/Driver/`
(extracted with `innoextract -s -d /tmp/zxr_mx3 …`; hashes in
[01-windows-packages.md](01-windows-packages.md)).

Sources:

| file | size | sha256 |
|---|---:|---|
| `ctHda.inf` | 68,838 | `ec3b57aabe9f6a58310cbeb4d8238bd7af513d14865b0fae8e768ef04a17c2f3` |
| `ctHda.ini` | 21,335 | `308e0d1970073adf950a2d3dc4a1833ef1e2d34505e7651f2661c458ca9522a6` |
| `AMD64/ctHda.sys` | 1,090,416 | `b84c19d4b793b8fa1456fa03bde77a810183bbfb760b022bf65a8efe21e49e74` |
| `AMD64/ctHDb.sys` | 53,616 | `98a9bdb1b2b4c4bfcf5beae1926a6c45492b81ef533104e4b55fbf74d10e10f6` |

Address convention: both drivers have `ImageBase = 0x10000`, so
`VA = RVA + 0x10000`. File offsets are raw file offsets in the AMD64 binaries.

---

## 0. Headline

1. **0075 is a re-signed 0074.** `ctHda.sys` and `ctHDb.sys` `.text`/`.data`
   are byte-identical to 0074; only PE metadata (`DriverVer`, version resource,
   debug directory) and the Authenticode overlay changed. The overlay is exactly
   9,248 bytes larger in both files. All 0074 kernel findings therefore apply
   verbatim to 0075.
2. **Z / Zx / Z SE share one data set**: `11020023/24/25/27/28` have identical
   `CodecConfig`, `DriverSettings` and `CodecType "Zx"` blocks. Pin maps are
   identical for `0023/0024/0025/0028`; **`0027` has no `PinConfig` block** and
   inherits the generic map.
3. **ZxR (`11020033`) is the only different card**: own pin map, 15 GPIO/ASI
   lines, I2S DAC, no alt DAC mapping, `PMR1_PDSNS`, `DoCodecRecovery=0`,
   `SupportDriveBay=0`, mux inputs 1, own calib delays, `CodecType "ZxR"`.
4. **Codec-type init tables live in `ctHDb.sys`, not `ctHda.sys`**: selector
   `0x12550`, tables at `0x16310` (Recon3D, 21 verbs), `0x16370` (`Zx`, 37
   verbs), `0x16410` (`ZxR`, 20 verbs), plus a shared 248-dword table at
   `0x16460`.
5. **Firmware images are not selected by codec type.** `ctHda.sys` has no
   `Zx`/`ZxR`/`CodecType` string; the FLS row comes from
   `DriverSettings\Context` (default 0). Row 0 is always loaded first, then
   row 1 by default.
6. **`1102003F` (ZxR DBpro) has no INF settings and no `CodecType`**: it is
   bound to Microsoft `MSHDAudio`, so the `ctHDb` type selector finds no match
   and sends no Creative codec-type verb table. Whether the shared 248-dword
   table still runs for this SSID is not established.

---

## 1. 0075 == 0074 in code and data

Section SHA-256 (vsize bytes, raw pointers respected):

| section | ctHda 0074 | ctHda 0075 | ctHDb 0074 | ctHDb 0075 |
|---|---|---|---|---|
| `.text` | `9a38be6b68bb3a6d71f1cd74dc287405f71ad34f2c5754a64559043d9a624f05` | same | `083183c5b9adff06094c1551ced7dc91ac34c0db560e7f530a153bffb27ce398` | same |
| `.data` | `b17d1fc87b278abb49ae1576b93aa241d0a74a3229ce9e29d5d91fee4d12a0c3` | same | `b5451d8b11a6c8a3a51687126bdc8f59e73ee7456216139f539a7cd023f3d98e` | same |
| `.pdata` `PAGE` `INIT` `.reloc` | — | identical | — | identical |
| `.rdata` / `.rsrc` | — | 25 / 2 bytes differ (debug/version metadata) | — | 25 / 2 |
| overlay (cert) | 18,768 B @ file `0x103600` (ctHda) | 28,016 B | 18,768 B @ `0x6400` (ctHDb) | 28,016 B |
| file size | 1,081,168 | 1,090,416 | 44,368 | 53,616 |

Outside the PE headers (build timestamp/checksum), only 25 `.rdata` bytes
(debug/PDB metadata) and 2 `.rsrc` bytes (version resource) differ.
**Do not re-analyse 0075 expecting behavioural deltas; use 0074 addresses.**

---

## 2. Exact INF settings

### 2.1 How the INF applies them

`[SoundCore3D.NTAMD64]` (0075 `ctHda.inf:202-208`) pulls in:

```inf
AddReg=SoundCore3D.AddReg, PinConfig.AddReg, CodecConfig.AddReg, DriverSettings.AddReg, CoInst.AddReg.amd64
```

- `PinConfig.AddReg` / `CodecConfig.AddReg` / `DriverSettings.AddReg` use `HKR`
  (the per-device driver key created by PnP). Values without an SSID subkey are
  generic defaults; `HKR,PinConfig\110200xx,…` writes a per-codec-SSID override
  under the same key. The driver reads the SSID subkey and falls back to the
  generic value for pins it does not find.
- `[SetupCodec.AddReg]` (lines 107-117) writes the codec type under an explicit
  machine key:
  `HKLM\SYSTEM\CurrentControlSet\Control\cthdb\CodecConfig\CodecType_<SSID>`
  (`%CtHdbKey% = SYSTEM\CurrentControlSet\Control\cthdb`, line 1273).
- Calib values go to `HKLM\Software\Creative Tech\CtHdaCtl\<SSID>`
  (`%CtHdaCtlInfo%`, line 1271).

### 2.2 Generic `[PinConfig.AddReg]` (lines 666-684)

These apply to every codec and are inherited by any SSID without an override:

| pin | `Config_x` | `ConfigEx_x` | comment |
|---|---|---|---|
| 0B | `0x01014110` | `0x00000002` | Port G LineOut front |
| 0C | `0x014510f0` | `0x00000004` | SpdifOut1 |
| 0D | `0x014510f0` | `0x00000006` | DigitalOut |
| 0E | `0x01c520f0` | `0x00000005` | SpdifIn |
| 0F | `0x0221401f` | `0x00000002` | Port A back-panel HP |
| 10 | `0x01016011` | `0x00000014` | Port D center/LFE or FP HP |
| 11 | `0x01013014` | `0x00000083` | Port B line/mic2 or rear LR |
| 12 | `0x01a190f0` | `0x00000051` | Port C LineIn1 |
| 13 | `0x908700f0` | `0x00000000` | WUHIn |

(A leftover `PinConfig\11020016` block at lines 686-687 is dead config: `0016`
is no longer a supported codec in 2020.)

### 2.3 Effective pin map per card

`Config` / `ConfigEx`, after inheritance:

| pin | Z `0023/0024/0025/0028` | Z `0027` (generic) | ZxR `0033` |
|---|---|---|---|
| 0B | `01017010` / `02` | `01014110` / `02` | `01047110` / `02` |
| 0C | `014510f0` / `04` *(inherited)* | `014510f0` / `04` | `414510f0` / `04` (disabled) |
| 0D | `014510f0` / `06` *(inh.)* | `014510f0` / `06` | `014510f0` / `06` |
| 0E | `01c520f0` / `05` *(inh.)* | `01c520f0` / `05` | `41c520f0` / `05` (disabled) |
| 0F | `0221701f` / `02` | `0221401f` / `02` | `0122711f` / `02` |
| 10 | `01017012` / `14` | `01016011` / `14` | `01017111` / `04` |
| 11 | `01017011` / `83` | `01013014` / `83` | `01017114` / `83` |
| 12 | `01a170f0` / `51` | `01a190f0` / `51` | `01a271f0` / `51` |
| 13 | `908700f0` / `00` *(inh.)* | `908700f0` / `00` | `908700f0` / `00` |

Raw overrides: `0023` = lines 689-698, `0024` = 700-709, `0025` = 711-720,
`0028` = 722-731 (all ten lines identical except the SSID key); `0033` =
733-750 (18 lines); `0027` = none.

### 2.4 `[CodecConfig.AddReg]` — global block (lines 752-756)

```inf
HKR,CodecConfig,HeadphoneAlwaysDual, 0x00010001,0x00000001
HKR,CodecConfig,PortA10KOhmLoad,     0x00010001,0x00000001
HKR,CodecConfig,LineOutMaxVolume,    0x00010001,0x00000000
HKR,CodecConfig,LineOutExMaxVolume,  0x00010001,0x00000000
```

### 2.5 GPIO / ASI lines

`0023` (lines 760-765); the `0024`/`0025`/`0027`/`0028` blocks
(767-772, 774-779, 781-786, 789-794) are identical with only the SSID key
changed:

```inf
HKR,CodecConfig\11020023,AntiPop_MutePin,            0x00010001,0x00000000
HKR,CodecConfig\11020023,ExternalDACReset_Pin,       0x00010001,0x00000005
HKR,CodecConfig\11020023,ExternalDAC_192KSR_SelPin,  0x00010001,0x00000001
HKR,CodecConfig\11020023,FP_DetectPin,               0x00010001,0x03010002
HKR,CodecConfig\11020023,Front_MutePin,              0x00010001,0x00010007
HKR,CodecConfig\11020023,HPAMP_SHDNPin,              0x00010001,0x02010004
```

`0033` (lines 797-811):

```inf
HKR,CodecConfig\11020033,AsiBClkPin,                 0x00010001,0x00000000
HKR,CodecConfig\11020033,AsiSyncPin,                 0x00010001,0x00000001
HKR,CodecConfig\11020033,AsiSDO0Pin,                 0x00010001,0x00000002
HKR,CodecConfig\11020033,AsiMClkPin,                 0x00010001,0x00000003
HKR,CodecConfig\11020033,AsiSDO1Pin,                 0x00010001,0x00000005
HKR,CodecConfig\11020033,ExternalDACReset_Pin,       0x00010001,0x00010000
HKR,CodecConfig\11020033,HPLoad_SelPin,              0x00010001,0x00010001
HKR,CodecConfig\11020033,Front_MutePin,              0x00010001,0x02010002
HKR,CodecConfig\11020033,Surround_MutePin,           0x00010001,0x02010003
HKR,CodecConfig\11020033,ExternalDAC_192KSR_SelPin,  0x00010001,0x00010004
HKR,CodecConfig\11020033,HP_MutePin,                 0x00010001,0x02010005
HKR,CodecConfig\11020033,FPHPCenterLFE_SelPin,       0x00010001,0xFFFFFFFF
HKR,CodecConfig\11020033,RearLineMicFPMic_SelPin,    0x00010001,0xFFFFFFFF
HKR,CodecConfig\11020033,FPHPCenterLFE_SelPin,       0x00010001,0xFFFFFFFF ; duplicate
HKR,CodecConfig\11020033,FPMicFPAux_SelPin,          0x00010001,0xFFFFFFFF
```

Value format (from the parser in `ctHda.sys`, see findings 06): bits 7..0 = pin,
bits 23..16 = path flag (nonzero = vendor GPIO path), bit 24 = input, bit 25 =
invert. Decoded consequences:

| line | Z family | ZxR |
|---|---|---|
| ExternalDAC reset | pin 5, standard path | pin 0, vendor path |
| 192 kHz select | pin 1, standard path | pin 4, vendor path |
| front mute | pin 7, vendor path | pin 2, vendor path |
| HP amp shutdown | pin 4, vendor path | not set (parser default unused) |
| surround mute / HP mute | — | pin 3 / pin 5, vendor path |
| FP detect | pin 2, vendor path, input+invert | not set |
| 600 Ω load select | — | pin 1, vendor path |

The ZxR uses only GPIO bits 0-5, all on the vendor path. The Z uses a mix:
reset/192K/anti-pop are standard-path bits, mute/HP-amp are vendor-path bits.

### 2.6 DAC mapping, volume clamps, PMR1

| setting | Z `23/24/25/27/28` | ZxR `33` |
|---|---|---|
| `UseSPDIFDAC` | 1 | 1 |
| `UseI2SDAC` | absent (0) | **1** |
| `UseAltDACMapping` | 1 | **0** |
| `AltDACMapping` | `0xff010200` | `0xff010200` (unused when the gate is 0) |
| `LineOutEx2..5_MaxVolume` | `0xFFFFFF9C` (-1 dB) ×4 | absent |
| `PMR1_SNSP` / `PMR1_PDSNS` | `PMR1_SNSP = 0` | `PMR1_PDSNS = 1` |
| `AltMiniportName_LineOut` | `LineOutEx` | `LineOutEx` |

Lines: DAC 814-837, clamps 840-863, alt name 866-871, PMR1 873-879.

### 2.7 `[DriverSettings.AddReg]`

Global (lines 882-887):

| key | value |
|---|---|
| `SupportedMultiplexInputs` | 7 |
| `SupportedMultiplexOutputs` | 3 |
| `SupportDriveBay` | 1 |
| `MultichannelBasicRatesOnly` | 1 |
| `LineOutConfigOverWrite` | 1 |
| `SpeakerMode` | 1 |

Per card (lines 890-932):

| key | Z `23/24/25/27/28` | ZxR `33` |
|---|---|---|
| `DoCodecRecovery` | absent | **0** (explicit) |
| `SupportDriveBay` | inherited 1 | **0** |
| `SupportedMultiplexOutputs` | inherited 3 | 3 |
| `SupportedMultiplexInputs` | inherited 7 | **1** |
| `MultichannelBasicRatesOnly` | 2 | 2 |
| `SpeakerConfigAttrib` | `0x4B` | `0x4B` |
| `PcHMicGain` | `0x0C` | `0x0C` |

Calib (`HKLM\Software\Creative Tech\CtHdaCtl\<SSID>`, lines 910-936):

| card | value |
|---|---|
| Z `23/24/25/27/28` | `MSSpeakerSync=0`, `CalibDelay\FrontLR=0xC6` (198 µs) |
| ZxR `33` | `MSSpeakerSync=0`, `CalibDelay\CSubLR=0xDC`, `CalibDelay\RearLR=0xDC` (220 µs) |

Default volumes (lines 940-957) are global, not per card: LineIn1 -1024
(`0xfffffc00`), Mic1/FPMic1 boost `0x001e0000`, volume `0x00030000`.

### 2.8 `1102003F` (ZxR DBpro)

Only two references in the whole INF:
`ctHda.inf:59` / `:78` map it to **`MSHDAudio`** (Microsoft `hdaudio.inf`).
There is **no** `PinConfig\1102003F`, `CodecConfig\1102003F`,
`DriverSettings\1102003F`, `CodecType_1102003F` or calib block. The Creative
codec driver is not installed for this SSID.

### 2.9 Family-shared vs card-only

| layer | shared | card-only |
|---|---|---|
| generic pin defaults 0B-13 | all SSIDs | — |
| pin overrides | `0023/0024/0025/0028` identical | `0027` none; `0033` own |
| global CodecConfig (dual HP, 10 kΩ, max volume) | all | — |
| GPIO/ASI | `23/24/25/27/28` identical | `0033` own |
| DAC map / clamps / PMR1 | `23/24/25/27/28` identical | `0033` own |
| DriverSettings | `23/24/25/27/28` identical | `0033` own |
| calib | `23/24/25/27/28` identical | `0033` own |
| `CodecType` | `23/24/25/27/28` = `"Zx"` | `33` = `"ZxR"` |

For Linux this means: one Z-group data table keyed by
`{0023,0024,0025,0028}`, one Z-0027 variant (Z data + generic pins), one ZxR
table. Do not assume `0027` shares the `0023` pin map.

---

## 3. CodecType → `ctHDb.sys` verb tables

### 3.1 Registry key and selector

`ctHda.inf:109-114`:

```text
HKLM\SYSTEM\CurrentControlSet\Control\cthdb\CodecConfig\CodecType_11020023 = "Zx"
                                                          ..._11020024 = "Zx"
                                                          ..._11020025 = "Zx"
                                                          ..._11020027 = "Zx"
                                                          ..._11020028 = "Zx"
                                                          ..._11020033 = "ZxR"
```

`ctHDb.sys` selector `VA 0x12550` (RVA `0x2550`, file `0x1950`):

1. `swprintf(buf, "CodecType_%08X", ssid)` — format string at `VA 0x14490`
   (RVA `0x4490`); reference `0x1258a`.
2. Read the registry string (`call 0x13a74`, refs `0x125b5`/`0x1268a`).
3. Loop `i = 0..2` over a descriptor array at `VA 0x16840`, stride **0xB0**,
   comparing the inline UTF-16 name with the registry value
   (`0x125cb-0x125fe`). Descriptor layout: name at `+0x00`, table pointer at
   `+0xa0`, dword count at `+0xa8`.
4. On a match, send every dword of the table with `call 0x11ee4`
   (`0x12624-0x12656`).
5. Then build `"InitVerbs_%08X"` (string `VA 0x144b0`) and send any dwords found
   under that per-device registry value (`0x12658-0x12701`). No INF writes it;
   it is an OEM/user extension.

`0x11ee4` is the immediate-command sender: it writes the table dword **verbatim**
to HDA `BAR+0x60` (Immediate Command Output) at `0x11f6c` and triggers
`BAR+0x68` bits 1/0 (`0x11f58-0x11f8f`). Therefore bits 31:28 of each table
dword are the HDA codec-address field (0 in `ctHda`'s default patch, 1 in the
type tables, 2 in the shared table).

The selector is called from `0x124cb`, inside an init routine that tests
`(ssid & 0xffff0000) == 0x11020000` (`0x124b8-0x124c6`).

### 3.2 Descriptor array

| entry | VA | file | name | table VA | count |
|---|---|---|---:|---:|---:|
| 0 | `0x16840` | `0x4840` | `Recon3D` | `0x16310` | 21 |
| 1 | `0x168f0` | `0x48f0` | `Zx` | `0x16370` | 37 |
| 2 | `0x169a0` | `0x49a0` | `ZxR` | `0x16410` | 20 |

### 3.3 `Recon3D` table — VA `0x16310`, file `0x4310`, 21 dwords

```text
0x11570d09 0x11570c23 0x11570a01 0x1027a1e4 0x1027a205 0x1027a30a
0x1037a1e4 0x1037a205 0x1037a30a 0x1057a1e0 0x1057a201 0x1057a30a
0x1077a1e4 0x1077a201 0x1077a30a 0x1097a1f0 0x1097a201 0x1097a30a
0x10c78c02 0x10e78b04 0x11570a00
```

sha256 `6281dfb2aa7d1fec28513254e5618387a5303a43a0c9755c123ca0321f877764`.

### 3.4 `Zx` table — VA `0x16370`, file `0x4370`, 37 dwords

```text
0x11570d09 0x11570c23 0x11570a01 0x1027a1e4 0x1027a205 0x1027a30a
0x1037a1e4 0x1037a205 0x1037a30a 0x1057a1e0 0x1057a201 0x1057a30a
0x1077a1e4 0x1077a201 0x1077a30a 0x1097a1f0 0x1097a201 0x1097a30a
0x10c78c02 0x10e78b04 0x11570d40 0x11570c02 0x11570d41 0x11570c02
0x11570d45 0x11570c02 0x11550390 0x11552393 0x10621831 0x10673e80
0x11570d43 0x11570c06 0x10679300 0x11552390 0x10670d01 0x11552290
0x11570a00
```

sha256 `65fd7ef39d9fdbfcade90a6b97af18890ab1af78b11b8ccce8af8ec311553d91`.

Decoded blocks: `1157 0d09/0c23/0a01` = node `0x15` PLL/PMU; `1027a1e4`,
`1027a205`, `1027a30a` = node `0x02`; same triple for `0x03`, `0x05`, `0x07`,
`0x09`; `10c78c02` = node `0x0c`; `10e78b04` = node `0x0e`; then the extra
`0x15` writes (`0x70d=0x40/0x41/0x45/0x43`, `0x70c=0x02/0x06`), `0x15 0x503=0x90`,
`0x15 0x523=0x93/0x90`, `0x15 0x522=0x90`, and node `0x06` writes
(`0x218=0x31`, `0x73e=0x80`, `0x793=0`, `0x70d=1`). `0x11570a00` turns the PLL
off (observed final `0x70a = 0`; the PLL-off interpretation is inferred).

Note `Recon3D[0..19] == Zx[0..19]` byte-for-byte; `Recon3D` is the Zx table
without the 16-verb Zx extension.

### 3.5 `ZxR` table — VA `0x16410`, file `0x4410`, 20 dwords

```text
0x11570d09 0x11570c23 0x11570a01 0x1027a1e4 0x1027a205 0x1027a30a
0x1067a1e0 0x1067a205 0x1067a30a 0x1077a1e4 0x1077a201 0x1077a30a
0x10621831 0x10673e80 0x11570d44 0x11570c06 0x10679300 0x11552390
0x10670d01 0x11570a00
```

sha256 `8df1314dfa8af6f8a5cb4e25a3571789e575c123162636dc439e660d11a9d3dc`.

`ZxR[0..5] == Zx[0..5]` (PLL + node `0x02`); it diverges at index 6, replacing
Zx's node `0x03/0x05` blocks with node `0x06`, and uses `0x70d=0x44` (not
`0x40/0x41/0x45`). No `0x503`/`0x522`/`0x523=0x93` sequence.

### 3.6 Shared post-init table — VA `0x16460`, file `0x4460`, 248 dwords

Sent by the same init routine at `0x124dd-0x12503` (`lea rbx,[rip+0x3f7c]` →
`0x16460`, loop count `0xf8`). All dwords have codec-address nibble **2**.
sha256 `a1f7a26ed3d733c2b21701124a067a77833479d27fad09cb4a03ccad02ee3b1e`;
full dump in Appendix A. It is identical in 2014 and 2020/0075 and covers nodes
`0x01,0x05,0x07-0x09,0x0b-0x13,0x15,0x17,0x18`, with 213 of 248 writes to
node `0x15`.

### 3.7 Which card gets which table

| codec SSID | INF `CodecType` | ctHDb table | shared 248 table |
|---|---|---|---|
| `11020023` | `Zx` | `0x16370` (37) | yes (same path) |
| `11020024` | `Zx` | `0x16370` | yes |
| `11020025` | `Zx` | `0x16370` | yes |
| `11020027` | `Zx` | `0x16370` | yes |
| `11020028` (Z SE) | `Zx` | `0x16370` | yes |
| `11020033` (ZxR) | `ZxR` | `0x16410` (20) | yes |
| `1102003F` (DBpro) | **none** | none (no `CodecType` value; MS `hdaudio.inf`) | not established |
| `11020013-18`, `1102F012` (Recon3D) | dropped in 2020 | — | — |

`ctHda.sys` itself contains **no** `Zx`, `ZxR`, `Recon3D` or `CodecType` string
(ASCII and UTF-16 scan). All codec-type selection is in `ctHDb.sys`.

The shared 248-dword table is gated by the second SSID field at `[rsp+0xa0]`
(`0x124d0-0x124db`), also tested for the `0x1102xxxx` prefix. For the five Z
codec IDs and `0033` it passes; for `003F` no `CodecType` exists, so the type
table is definitely skipped and the shared-table result is not established.

---

## 4. FLS / firmware image selector (ctHda.sys)

### 4.1 Selector matrix

`VA 0x10a440` (RVA `0xfa440`, file `0xf8840`), 8 rows × 9 pointer slots
(72 bytes/row). Populated slots:

| row | col0 | col1 | col2 |
|---:|---|---|---|
| 0 | `0x32520` img0 655,436 `90ba1de2…` | — | — |
| 1 | `0xd2570` img1 432 `ecc0740b…` | — | — |
| 2 | `0xd2720` img2 30,684 `1537faa2…` | `0xd9f00` img3 6,896 `6d29ddb5…` | `0xdb9f0` img4 2,584 `6de1f207…` |
| 3 | `0xdc410` img5 392 `a03cd150…` | `0xdc5a0` img6 60,024 `1d369f61…` | `0xeb020` img7 16,024 `529b0371…` |
| 4 | `0xeeec0` img8 352 `947203ff…` | — | — |
| 5 | `0xef020` img9 34,784 `dc4af47b…` | `0xf7800` img10 1,048 `47acee62…` | — |
| 6,7 | all NULL | | |

There are 11 distinct `MXFL` chains. Eight are "top-level" in the earlier
inventory sense (the 432/392/352-byte chains are prefixes/re-walks of larger
chains), but the selector has a separate slot for all 11 and uploads them as
multi-image rows. Each row is a list of images, not a single blob.

File offsets: `img0 0x21320`, `img1 0xc1370`, `img2 0xc1520`, `img3 0xc8d00`,
`img4 0xca7f0`, `img5 0xcb210`, `img6 0xcb3a0`, `img7 0xd9e20`, `img8 0xddcc0`,
`img9 0xdde20`, `img10 0xe6600`. All hashes are byte-identical to 2014/0074.

### 4.2 `Context` remap

`ctHda.sys` boot DSP-load function:

- `0x12888` `lea rdx,[rip+0x1aee1]` → `"Context"` (`VA 0x2d770`).
- `0x1289a` stores default `r12d` (0) at `[rsp+0x58]`.
- `0x1289f` reads `DriverSettings\Context` (registry helper `0x2bb44`).
- `0x128ad` calls `0x10f8dc` (main DSP load, **row 0** first).
- `0x128c3` calls `0x14448` (`LoadImage` gate) with `edx = Context`.

`0x14448` checks `DspImage\LoadImage` (default 1) and calls `0x14560`.
`0x14560` remaps (`0x1458a-0x145b5`):

```text
Context 0 -> row 1
Context 1 -> row 2
Context 2 -> row 5
Context with high nibble set (0xF0000000) -> row = Context & 0xffff
otherwise -> E_INVALIDARG 0xc0000001
```

The remap then calls the loader `0x25fd4` (`0x145ec`). It writes the low 16 bits
back to `DriverSettings\Context` at `ctx+0x2e4` (`0x1460f-0x1461f`).
**0074 and 0075 use `ctx+0x2e4`; the 2014 build used `ctx+0x2dc`** (finding 11's
`0x2dc` is the 2014 offset). The loader accesses the matrix at
`0x26032` and `0x26152` (`lea rcx,[rip+0xe4407]` / `+0xe42e7` → `0x10a440`),
indexed `row*9 + col`.

### 4.3 Boot order

1. Row 0 is always uploaded by the miniport DSP load: `0x10fa88 call 0x26244`,
   and the wrapper `0x26244` calls `0x25fd4` with `edx=0`. Row 0 has only
   `img0` (655,436 B), so this is the main DSP OS.
2. The same function then loads the `Context` row (default 0 → row 1 = the
   432-byte overlay `img1`).
3. The overlay path runs the MASTERCONTROL `0x0c` 3→4→5 state machine, writes
   `0x0b = row`, and sends columns 1..8 (all NULL for row 1).
4. `Context=1` additionally loads row 2 (`img2+img3+img4`); `Context=2` loads
   row 5 (`img9+img10`). Rows 3/4 (`img5+img6+img7`, `img8`) are reachable only
   with the raw-row encoding; no named context selects them.

### 4.4 No codec-type selection of images

The FLS row is chosen only by `Context`; the codec type is not consulted. The
board-specific data is the `ctHda.inf` registry block and the `ctHDb` verb
table, not the firmware row. This is the same conclusion as finding 11, now
verified against the 0075 binary (code identical to 0074).

---

## 5. `ctHda.ini` per-card content

The INI has **no per-card settings**; it is install plumbing. The only
card-related content is `[Mapper]` (lines 134-152), which lists the same
controller/codec IDs as the INF:

```ini
PCI\VEN_1102&DEV_0012&SUBSYS_00101102=driverPackage.Install,driverPackage.Remove
PCI\VEN_1102&DEV_0012&SUBSYS_00231102=...
PCI\VEN_1102&DEV_0012&SUBSYS_00241102=...
PCI\VEN_1102&DEV_0012&SUBSYS_00251102=...
PCI\VEN_1102&DEV_0012&SUBSYS_00271102=...
PCI\VEN_1102&DEV_0012&SUBSYS_00281102=...
PCI\VEN_1102&DEV_0012&SUBSYS_00331102=...

HDAUDIO\FUNC_01&VEN_1102&DEV_0011&SUBSYS_11020023=...
HDAUDIO\FUNC_01&VEN_1102&DEV_0011&SUBSYS_11020024=...
HDAUDIO\FUNC_01&VEN_1102&DEV_0011&SUBSYS_11020025=...
HDAUDIO\FUNC_01&VEN_1102&DEV_0011&SUBSYS_11020027=...
HDAUDIO\FUNC_01&VEN_1102&DEV_0011&SUBSYS_11020028=...
HDAUDIO\FUNC_01&VEN_1102&DEV_0011&SUBSYS_11020033=...
HDAUDIO\FUNC_01&VEN_1102&DEV_0011&SUBSYS_1102003F=...
HDAUDIO\FUNC_01&VEN_1102&DEV_0011&SUBSYS_1102=...
```

Other relevant sections:

- `[Device10K1]` line 2: `VEN_1102&DEV_0011` (codec match).
- `[Ctversion]` lines 4-6: `GROUP=AUDIO`, `Ver=1.02.0075`.
- `[Ctzapxx.ConfigFile]` line 161: `11=%thisFile%` (self-reference).
- `[Strings]` lines 661-696: service names/registry roots only, no card data.

0074 → 0075 INI diff is exactly the `Ver=` line. 2014 → 0075 `[Mapper]` removes
`F0121102`, `00131102`…`00181102` and adds `00281102`; all per-card settings live
in the INF, not the INI.

---

## 6. Unknowns / limits

- The hardware meaning of HDA codec addresses 1 and 2 (used by the `ctHDb`
  tables) is not established here; the dwords are written verbatim to the
  Immediate Command Output register, so the encoding is factual, not the
  SoundCore3D mapping.
- The exact trigger fields at stack `+0xa8` / `+0xa0` in the `ctHDb` init
  routine are not fully identified; both are tested for the `1102xxxx` prefix.
  The type selector is called for the first, the 248-dword table is sent for the
  second. Which codec slot each represents is unknown.
- `InitVerbs_<SSID>` is a documented-by-code extension point but no INF writes it;
  its schema (array of dwords) is inferred from the read loop.
- GPIO bit semantics (path/input/invert) are taken from finding 06's parser
  analysis, not re-derived here.
- The per-SSID → generic `PinConfig` fallback is inferred from the INF layout
  and finding 06's parser; it was not re-proven instruction-by-instruction here.
- The FLS image selector was re-located in 0075; per-row image *contents* and
  DSP behaviour are covered by findings 11/14.

---

## 7. What this means for our driver

1. **Use 0074 addresses for 0075.** There is no new kernel behaviour to chase;
   0075 is a re-sign. Spend effort on the 0074/0075 `ctHDb` tables below.
2. **Implement four codec data sets in the Z family:**
   - Z `{0023,0024,0025,0028}`: Z pin map + Z GPIO/DAC/settings.
   - Z `{0027}`: generic pin map + Z GPIO/DAC/settings (do not copy `0023` pins).
   - ZxR `{0033}`: ZxR pin/GPIO/ASI/I2S/settings + 220 µs calib.
   - `{003F}`: no Creative data (MSHDAudio path).
3. **Port the `ctHDb` verb sequences as family/card data:**
   - shared prefix/PLL block: first 6 dwords (`0x11570d09/0c23/0a01`,
     `0x1027a1e4/7a205/7a30a`) for all Z cards;
   - `Zx` 37-dword table for Z/Zx/Z SE;
   - `ZxR` 20-dword table for `0033`;
   - shared 248-dword codec-address-2 table (Appendix A) after the type table.
   The ZxR table is not a subset of the Zx table, so keep both.
4. **Do not key firmware on the card.** Default path is row 0 (`90ba1de2…`,
   655,436 B) then row 1 (432-byte overlay) with `Context=0`. Optional
   `Context` 1/2 select bigger rows; the driver should expose that only if we
   want the same optional DSP contexts.
5. **GPIO parity:** Z and ZxR use different pins for DAC reset (5 vs 0) and
   192K select (1 vs 4), and the ZxR uses the vendor path for all output lines.
   The existing per-card tables should reflect the merged pin map in §2.3.
6. **`PcHMicGain=0x0C`, `SpeakerConfigAttrib=0x4B`,
   `MultichannelBasicRatesOnly=2` are common to all five Z SSIDs**; ZxR adds
   `DoCodecRecovery=0`, `SupportDriveBay=0`, mux inputs 1, mutes, and I2S.

---

## Appendix A — full 248-dword shared ctHDb table

`VA 0x16460`, RVA `0x6460`, file `0x4460`, sha256
`a1f7a26ed3d733c2b21701124a067a77833479d27fad09cb4a03ccad02ee3b1e`.
Top nibble is 2 (codec address 2); values are written verbatim to `BAR+0x60`.

```text
0x21570d09 0x21570c23 0x21570a01 0x21570df0 0x21570efe 0x21570775 0x215707d3 0x21570709
0x21570753 0x215707d4 0x215707ef 0x21570775 0x215707d3 0x21570709 0x21570702 0x21570737
0x21570778 0x21553cce 0x215575c9 0x21553dce 0x2155b7c9 0x21570de8 0x21570efe 0x21570702
0x21570768 0x21570762 0x21553ace 0x215546c9 0x21553bce 0x2155e8c9 0x21570f02 0x21570d49
0x21570c88 0x21570d20 0x21570e19 0x21570700 0x21571a05 0x21571b29 0x21571a04 0x21571b29
0x2057a1e0 0x2057a201 0x2057a30a 0x2077a1e4 0x2077a201 0x2077a30a 0x2087a1e4 0x2087a201
0x2087a30a 0x2097a1f0 0x2097a201 0x2097a30a 0x21570df2 0x21570e17 0x21570799 0x21570d37
0x21570e0a 0x21570789 0x21570d00 0x21570ef0 0x21570702 0x215707f6 0x21570700 0x215707bf
0x21570707 0x215707fa 0x21570775 0x215707d3 0x21570752 0x215707bb 0x21570700 0x21570704
0x21570753 0x215707d4 0x215707f7 0x21570722 0x21570743 0x215707d4 0x21570708 0x21570722
0x21570790 0x21570707 0x2157073e 0x215707e0 0x215707b4 0x21570700 0x21570702 0x215707c3
0x21570722 0x215707d3 0x21570722 0x21570712 0x215707f6 0x21570755 0x21570711 0x21570714
0x21570740 0x21570701 0x21570722 0x21570774 0x21570702 0x21570742 0x2157077d 0x21570780
0x21570703 0x21570712 0x215707f6 0x21570755 0x2157077d 0x21570718 0x2157077e 0x215707a1
0x2157077f 0x21570704 0x21570712 0x2157077c 0x21570794 0x215707ef 0x215707d2 0x2157070f
0x21570754 0x21570701 0x21570760 0x21570702 0x215707c2 0x2157070f 0x21570711 0x21570714
0x21570750 0x2157072c 0x21570790 0x21570715 0x21570779 0x215707e0 0x21570775 0x215707f0
0x21570704 0x215707a4 0x215707ff 0x215707ae 0x215707f0 0x2157077d 0x21570719 0x21570711
0x2157075d 0x215707ef 0x21570724 0x21570704 0x215707ff 0x215707ee 0x21570734 0x21570700
0x215707fe 0x21570712 0x2157077b 0x21570782 0x215707e4 0x21570742 0x215707b4 0x21570742
0x215707b5 0x21570743 0x215707b6 0x21570702 0x21570720 0x2157070f 0x21570703 0x21570753
0x215707b6 0x215707fd 0x21570742 0x215707b7 0x215707f5 0x215707bc 0x21570722 0x21570702
0x215707f6 0x21570722 0x215707bd 0x21570701 0x215707fa 0x21570722 0x21570d1e 0x21570ef7
0x215707f0 0x2157072d 0x21570d24 0x21570ef7 0x215707f0 0x2157071f 0x21570d82 0x21570ef9
0x215707f0 0x21570703 0x21570d66 0x21570efa 0x215707f0 0x21570776 0x20c78c01 0x20e78b02
0x20179453 0x21779400 0x21570a00 0x21570d40 0x21570c0c 0x21570d43 0x21570c0b 0x21570d51
0x21570cb8 0x21570d44 0x21570c08 0x21570d45 0x21570c00 0x21570d52 0x21570c0d 0x21572583
0x21509010 0x21510018 0x21531100 0x21540002 0x21571718 0x21571812 0x21571719 0x215718c4
0x21571717 0x21571810 0x21570d92 0x21570efa 0x21570722 0x20b71f41 0x20c71cf0 0x20c71d21
0x20c71e45 0x20c71f01 0x20d71f41 0x20e71cf0 0x20e71d11 0x20e71ec5 0x20e71f01 0x20f71f41
0x21071f42 0x21171cf0 0x21171d71 0x21171e94 0x21171f01 0x21271f41 0x21371f50 0x21871f50
```
