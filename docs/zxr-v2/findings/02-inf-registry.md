# 02 — INF and registry analysis (ZxR / DBpro)

Role: INF/registry analyst (wave 1). Read-only analysis; nothing on the system was
changed and no driver/mixer state was touched.

## 0. Sources and conventions

Primary source (**2020 package, driver 6.0.102.0074**), abbreviated below as `INF2020`,
`INI2020`, `LANG2020`:

```
/home/darknik/work/zxr-v2-win/release/SBZxRDriverInstaller_x/pf/Creative/
  Sound Blaster Z Series Driver/SBZZxRDriver/
    Driver/ctHda.inf                 68,838 B, 1347 lines, CRLF, ANSI
    Driver/ctHda.ini                 21,335 B,  696 lines
    Driver/Lang/cthda*.reg           13 files, UTF-16LE + BOM, CRLF
    Driver/cthda.cat, cthda32.cat, cthda64.cat
    Driver/AMD64/{ctHda.sys,ctHDb.sys,CtHdaC64.DLL,CtHdAs64.DLL,CTHMLX64.*,CTHRFX64.*,CtHSvc64.EXE}
    Driver/I386/{ctHda.sys,ctHDb.sys,CtHdaCtl.DLL,CtHdAsio.DLL,CtHdaSvc.EXE,CTHMLX32.*,CTHRFX32.*}
    Setup.exe, Setup.ini, install.bat ("setup.exe /s /W /L:ENG"), Support/AMD64/setup.exe
```

Secondary source (2014 CD, 6.0.102.0032), abbreviated `INF2014`, used **only** for delta:

```
/home/darknik/work/zxr-v2-win/cd/Audio/program files/Creative/
  Sound Blaster Z-Series/Program/Driver/ctHda.inf
```

This file follows `00-primary-source.md` (the source-of-truth for "2020 is primary");
the hash/version inventory is not repeated here. Line numbers in this report are for
`INF2020` unless prefixed with `INF2014:`.
All `AddReg` type codes are read as standard setupapi flags
(`0x00010001`=REG_DWORD, `0x00010000`=REG_MULTI_SZ, `0x0001`=REG_BINARY,
`0x00000010`=FLG_ADDREG_KEYONLY, `0x00000000`/no flag=REG_SZ).

Confidence tags: **[E]** = line quoted from the file; **[D]** = derived/decoded
(arithmetic or decode shown); **[?]** = hypothesis, stated as such.

Method: `diff -u INF2014 INF2020`, `diff -u INI2014 INI2020`,
`iconv -f UTF-16LE` on every `Lang/*.reg`, a scripted decode of the
`PKEY_AudioEngine_*Format` binary blobs, and a byte scan of every 2020 binary for
ASCII **and** UTF-16LE occurrences of each registry value name to see *which*
component consumes a knob (`strings -el` alone is unreliable — the 2014 scan first
looked empty for that reason).

---

## 1. Headline results

1. **The ZxR (SUBSYS_0033) registry payload is byte-identical between 2014 and 2020.**
   `grep -c 11020033` = 52 in both files and `diff -u` produces no hunk that touches
   a `11020033` line. Everything below therefore describes both driver versions;
   only the *global* keys changed in 2020 (§3.6), and those also apply to ZxR.
2. **The ZxR DBpro codec (SUBSYS_003F) is bound to Microsoft's generic HDAudio
   driver, not Creative's**: `INF2020:59` / `:78`
   `%Creative.SoundBlasterZxRDB.SoundCore3DDesc% = MSHDAudio, HDAUDIO\FUNC_01&VEN_1102&DEV_0011&SUBSYS_1102003F`.
   There is **no** `CodecConfig\1102003F`, no `PinConfig\1102003F`, no
   `DriverSettings\1102003F` block anywhere in the INF **[E]**. Two different codecs
   of one ZxR are therefore driven by two different drivers on Windows.
3. The ZxR's own DAC/pin topology is described almost entirely by **registry**, not
   by the INF's device sections: 20 `CodecConfig\11020033` values, 20 `PinConfig\11020033`
   values, 7 `DriverSettings\11020033` values, 2 `CtHdaCtl\11020033` values.
4. Every one of those names is present as a **UTF-16 string inside `ctHda.sys`**
   (verified per-name), i.e. they are consumed by the kernel driver, not dead.
   Two exceptions are meaningful (§7.1).
5. `Lang/*.reg` contain **no behaviour**, only 17 `MediaCategories` display names
   (§5). This is a negative result with a complete check behind it.

---

## 2. Install / binding flow

### 2.1 Device selection

| Line | INF |
|---|---|
| 14–16 | `CatalogFile=cthda.cat` / `CatalogFile.NTX86=cthda32.cat` / `CatalogFile.NTAMD64=cthda64.cat` **[E]** (2014 had only `cthda.cat`+`cthda64.cat`) |
| 17 | `DriverVer=10/30/2020, 6.0.102.0074` **[E]** |
| 33–35 | `[Manufacturer] %MfgName% = Creative, NTX86, NTAMD64` **[E]** (2014: `NTAMD64` only) |
| 42/61 | `[Creative.NTX86]` / `[Creative.NTAMD64]` — two copies of the same model list **[E]** |
| 50/69 | ZxR controller: `PCI\VEN_1102&DEV_0012&SUBSYS_00331102 = HDABusFilter` **[E]** |
| 58/77 | ZxR codec: `SoundCore3D.{NTX86,NTAMD64}, HDAUDIO\FUNC_01&VEN_1102&DEV_0011&SUBSYS_11020033` **[E]** |
| 59/78 | ZxR DBpro codec: `MSHDAudio, ...SUBSYS_1102003F` **[E]** |
| 49/68 | new 2020 model `SUBSYS_00281102` + `11020028` = "Sound Blaster Z SE" (`:1194`) — Z-family, not ZxR |

Model → driver matrix (2020):

| Board | PCI SUBSYS | Codec SSID | INF section |
|---|---|---|---|
| Sound Blaster Z | 0023/0024/0027/0028/0010 | 11020023/24/27/28 | `SoundCore3D` |
| Sound Blaster Zx | 0025 | 11020025 | `SoundCore3D` |
| **ZxR** | **0033** | **11020033** | **`SoundCore3D`** |
| **ZxR DBpro** | — | **1102003F** | **`MSHDAudio`** |
| Recon3D (2014 only) | F012/0013…0018/0010 | 11020013…18 | `SoundCore3D` — **removed in 2020** |

### 2.2 Two-stage bind: bus filter, then function driver

`ctHDb.sys` is a *lower filter* on the HDA bus controller, not on the codec:

```
82: [HDABusFilter.NT]        Include=hdaudbus.inf / Needs=HDAudio_Device.NT
90: [HDABusFilter.NT.HW]     AddReg=HDABusFilter.AddReg,SetupCodec.AddReg
94: HKR,,"LowerFilters",0x00010000,"cthdb"
96: [HDABusFilter.NT.Services] AddService=cthdb,,CTHDAudio_Service_Inst
100: [CTHDAudio_Service_Inst] ServiceType=1 StartType=3 ServiceBinary=%12%\cthdb.sys
```

`SetupCodec.AddReg` (107–117) runs in the **bus-filter HW pass**, i.e. before the
codec function driver is started, and writes:

```
109–114: HKLM,%CtHdbKey%\CodecConfig,CodecType_1102002x,,"Zx"      (strings)
114:     HKLM,%CtHdbKey%\CodecConfig,CodecType_11020033,,"ZxR"
117:     HKLM,%CtHdaKey%,,0x00000010,          ; KEYONLY: creates the key, no value
```

So `HKLM\SYSTEM\CurrentControlSet\Control\cthdb\CodecConfig` exists with a
subsys→board-name table **before** any codec driver runs, and
`...\Control\cthda` is force-created. `ctHDb.sys` itself contains the UTF-16 string
`CodecConfig` twice (byte scan) — it reads that table.

The function-driver pass (`SoundCore3D.NTAMD64`, `INF2020:202`) is:

```
205 CopyFiles=SysFiles.CopyList.amd64,DLL.CopyList.amd64,DLL.CopyList.thunk,EXE.CopyList.amd64,
            APO.CopyList.amd64,CoInst.CopyList.amd64,LangFile.CopyList.amd64
206 AddReg=SoundCore3D.AddReg, PinConfig.AddReg, CodecConfig.AddReg, DriverSettings.AddReg, CoInst.AddReg.amd64
207 AddProperty=SoundCore3D.AddProperty          ; DeviceVendorWebSite = http://www.creative.com
208 RegisterDlls=SoundCore3D.NTAMD64.RegisterDlls
198 (x86 twin, identical payload)
```

`RegisterDlls` (`1099–1105`) registers `CTHMLX64.dll`, `CTHRFX64.dll`,
`CtHdAs64.dll` under devinst `11` (= `%SystemRoot%\system32`) and
`CtHdaCtl.dll`, `CtHdAsio.dll` under `16425` (= SysWOW64) — i.e. the 32-bit control
panel/ASIO live in SysWOW64 while 64-bit APOs live in system32.

### 2.3 Services

```
612/616  AddService = cthda, 0x00000002, CTHda_Service_Install     ; 2 = SPSVCINST_ASSOCSERVICE
620      cthda.sys   SERVICE_KERNEL_DRIVER, StartType=3 (DEMAND)
627      CtHdaSvc_Service_Install   : %10%\system32\CtHdaSvc.exe   (x86 pass)
634      CtHdaSvcWow_Service_Install: %10%\sysWow64\CtHdaSvc.exe   (amd64 pass!) 
641      CtHSvc64_Service_Install  : %10%\system32\CtHSvc64.exe    (defined, never referenced)
```

**[E]** On amd64 the auto-start service Creative registers is the **WOW64** copy
(`CtHdaSvc.exe` in `sysWow64`), even though `EXE.CopyList.amd64` copies
`CtHSvc64.EXE` to system32 and `DLL.CopyList.amd64` copies `CtHdaC64.dll`.
`CtHSvc64_Service_Install` is dead in both INF versions (no `AddService` references it).
`StartType=3` for the function driver, `2` (AUTO_START) for the user-mode service:
the service outlives the device and is what applies panel policy at boot.
Install-model fallout is agent 10's; recorded here because it explains why the
service, not the driver, owns `MSSpeakerSync` (§7.1).

### 2.4 Power, security, legacy WDM glue

```
660 HKR,,SetupPreferredAudioDevices,3,01,00,00,00
661 HKR,,DisableSetupDiChangeState,1,00,00,00,00   ; (comment: set 01 to disable restart-on-policy-change)
662 HKR,PowerSettings,ConservationIdleTime,1,00,00,00,00
663 HKR,PowerSettings,PerformanceIdleTime,1,00,00,00,00
664 HKR,PowerSettings,IdlePowerState,1,00,00,00,00
649 HKR,,AssociatedFilters,,"wdmaud,swmidi,redbook"
650–659 HKR,Drivers\{wave,midi,mixer,aux}\wdmaud.drv  (Driver + Description)
219–224 HKR,,DeviceType,0x10001,0x0000001D   ; FILE_DEVICE_SOUND
       HKR,,Security,,"D:P(A;;GA;;;SY)(A;;GRGWGX;;BA)(A;;GRGWGX;;WD)(A;;GRGWGX;;RC)"
```

All three `PowerSettings` values are **zero** — the ZxR device is declared
"never idle-suspend", the Windows analogue of the Linux driver's own D0 discipline.
`DeviceType`/`Security` are per-device, not per-board, so nothing Linux-visible.

---

## 3. Registry knob tables

### 3.1 Global `CodecConfig` (all SoundCore3D boards), `INF2020:752–756`

| Value | Type | Default | Line | Meaning | Linux status |
|---|---|---|---|---|---|
| `HeadphoneAlwaysDual` | DWORD | 1 | 753 | Read by `ctHda.sys` **[E]**. Keeps the headphone output path alive/dual rather than exclusive **[?]** | **MISSING as a knob.** `Output Select` (`creative_zxr_core.c:zxr_output_put`, `zxr_apply_output`) is exclusive: it mutes all pins then enables the selected one |
| `PortA10KOhmLoad` | DWORD | 1 | 754 | Enables the 10 kΩ sense/load path on port A. Matches `CONTROL_FLAG_PORT_A_10KOHM_LOAD` (20) | **MATCH** — `creative_zxr_seq.c:448` sets `0x80 | CONTROL_FLAG_PORT_A_10KOHM_LOAD` in `zxr_prepare_codec()` |
| `LineOutMaxVolume` | DWORD | 0 (0 mB) | 755 | Line-out volume clamp | **no consumer found in the package** (§7.1); Linux caps Master at 0 dB anyway (`ZXR_VOLUME_MAX 0x5a`, `creative_zxr_core.c:38`) |
| `LineOutExMaxVolume` | DWORD | 0 (0 mB) | 756 | "LineOutEx" endpoint clamp | same |

### 3.2 `CodecConfig\11020033` — GPIO / pin roles (ZxR only), `INF2020:797–811`

Decode of the DWORD **[D]**: low byte = GPIO pin number, byte 1 = command class
(`0x01` = drive), byte 2 = extra attribute (`0x02` = inverted/active-low,
`0x03` = jack-detect), byte 3 = flags; `0xFFFFFFFF` = **not fitted**. This is
confirmed by the Linux GPIO opcodes, which are literally `0x100|pin`
(`creative_zxr_seq.c:1126–1129`, `1157–1159`: `0x102`, `0x103`, `0x105`, `0x005`).

| Value | Default | Pin (decoded) | Meaning | Linux status |
|---|---|---|---|---|
| `AsiBClkPin` | 0x00000000 | 0 | I2S bit clock | **PARTIAL** — `zxr_param(chip, CONTROL_PARAM_ASI, 3)`, `creative_zxr_seq.c:153`; pin muxing left to firmware |
| `AsiSyncPin` | 0x00000001 | 1 | I2S frame sync | PARTIAL (as above) |
| `AsiSDO0Pin` | 0x00000002 | 2 | I2S data out 0 | PARTIAL |
| `AsiMClkPin` | 0x00000003 | 3 | I2S master clock | PARTIAL |
| `AsiSDO1Pin` | 0x00000005 | 5 | I2S data out 1 (second DAC pair) | PARTIAL |
| `ExternalDACReset_Pin` | 0x00010000 | 0 | Reset for the external (I2S) DAC | no direct control; the reset pulse appears as GPIO `0x002` in `creative_zxr_seq.c:1157` |
| `HPLoad_SelPin` | 0x00010001 | 1 | 600 Ω / high-load relay select | **MATCH** — `ZXR_HP_GAIN_PIN 1` + `zxr_set_headphone_gain()` → kcontrol `ACM 600 Ohm Gain` (`creative_zxr_core.c:41,352,1267`) |
| `Front_MutePin` | 0x02010002 | 2 (inverted) | Front RCA mute | GPIO `0x102` in `zxr_select_rca()`/`zxr_enable_*`, `creative_zxr_seq.c:1126` |
| `Surround_MutePin` | 0x02010003 | 3 (inverted) | Rear/center pair mute (relay) | GPIO `0x103`, same functions |
| `ExternalDAC_192KSR_SelPin` | 0x00010004 | 4 | 192 kHz sample-rate range select on the external DAC | **no Linux control.** Linux switches Direct 96↔192 by clocking (`zxr_direct_clock()`), not via this pin |
| `HP_MutePin` | 0x02010005 | 5 (inverted) | Headphone amp mute | GPIO `0x105` / `0x005`, `creative_zxr_seq.c:1104–1106,1156–1159` |
| `FPHPCenterLFE_SelPin` | 0xFFFFFFFF | — | front-panel HP vs center/LFE mux | **not fitted** — mux is done in the DSP/firmware |
| `RearLineMicFPMic_SelPin` | 0xFFFFFFFF | — | rear line/mic vs FP mic mux | not fitted |
| `FPHPCenterLFE_SelPin` (2nd copy) | 0xFFFFFFFF | — | **duplicate line** `811`; harmless, same value | — |
| `FPMicFPAux_SelPin` | 0xFFFFFFFF | — | FP mic vs FP aux mux | not fitted |

The four `0xFFFFFFFF` entries are the important structural statement: **the ZxR has
no jack-driven analog mux**; every jack choice is done by DSP connection/`DAC2PORT`
and by the relay pins 2/3/5. That agrees with the Linux design (no pin-sense based
routing; `Output Select` + `Direct Output` drive relay + `0x0d` param).

### 3.3 `CodecConfig\11020033` — DAC mapping, clamps, misc, `INF2020:834–879`

| Value | Default | Line | Meaning | Linux status |
|---|---|---|---|---|
| `UseSPDIFDAC` | 1 | 834 | Use the S/PDIF DAC for one output pair | **PARTIAL** — `CONTROL_FLAG_SPDIF2OUT` is set (`creative_zxr_seq.c:447`) and `zxr_param(CONTROL_PARAM_SPDIF1_SOURCE, 0)` (`:493`) |
| `UseI2SDAC` | 1 | 835 | ZxR-only: external I2S DAC in use (no such entry for Z/Zx) | PARTIAL (ASI param 3) |
| `UseAltDACMapping` | 0 | 836 | ZxR does **not** use the alternate DAC map (Z = 1) | consistent: Linux uses DAC 0x02/0x03/0x04/0x06 directly (`creative_zxr_core.c:23–26`) |
| `AltDACMapping` | 0xff010200 | 837 | alternate map (unused on ZxR) | n/a |
| `AltMiniportName_LineOut` | "LineOutEx" | 871 | renames the second line-out miniport | **MISSING (naming)** — Linux has one processed PCM (`pcm0p`) |
| `PMR1_PDSNS` | 1 | 879 | PM register 1 "PD sense" override, read by `ctHda.sys` **[E]** | **no Linux equivalent**; unknown effect **[?]** |

`LineOutEx2..5_MaxVolume = 0xFFFFFF9C` (-1 dB) exists for **0023/0024/0025/0027/0028
only** (`:850–868`); **there is no clamp entry for 0033** **[E]**. So the -1 dB
clamp is a Z/Zx property, not a ZxR one — do not copy it to the ZxR path.

### 3.4 `PinConfig` — ZxR overrides, `INF2020:733–750`

Global default block (`:666–731`) covers Recon3D/Z; the ZxR block overrides it.
Decode of pin config DWORDs **[D]**: bits31:30 connectivity (`0`=jack,
`01`=no physical connection), location, default device (`0`=Line Out, `2`=HP Out,
`4`=SPDIF Out, `0xA`=Mic In), connection type (`1`=1/8", `4`=RCA, `5`=optical),
association (`1`=front pair), sequence.

| NID | Value | Line | Decoded | Linux status |
|---|---|---|---|---|
| 0x0b | 0x01047110 | 733 | jack, rear, **Line Out, RCA**, assoc front | pin enabled; type value never written (below) |
| 0x0c | **0x414510f0** | 735 | **no physical connection** (S/PDIF out 1) | **gap** — Linux never writes pin configs for ZxR |
| 0x0d | 0x014510f0 | 737 | jack, S/PDIF out, optical | same gap; 0x0d is the only digital out left enabled on codec 0 |
| 0x0e | **0x41c520f0** | 739 | **no physical connection** (S/PDIF in) | gap |
| 0x0f | 0x0122711f | 741 | jack, rear, **HP Out, 1/4"**, seq 0xF | back-panel headphone (`ZXR_REAR_HP_PIN`) |
| 0x10 | 0x01017111 | 743 | Line Out, 1/8", assoc front, **seq 1** | ACM HP / center-LFE (`ZXR_ACM_HP_PIN`) |
| 0x11 | 0x01017114, ConfigEx 0x83 | 745–746 | Line Out, 1/8", seq 4; **"Not input"** | rear surround pair |
| 0x12 | 0x01a271f0 | 747 | jack, rear, **Mic In**, 1/8" | line-in / mic |
| 0x13 | 0x908700f0 | 749 | fixed function, internal (WUH) | `ZXR_WUH_PIN 0x13` |

Contrast: Z (0023, `:703–718`) uses `0x01017010`/`0x0221701f`/`0x01017011` — 1/8"
jacks, no RCA, and no disabled S/PDIF pins. The ZxR is the **only** board whose
default pin block marks S/PDIF pins 0x0c/0x0e disconnected.

### 3.5 `DriverSettings` — capability switches, `INF2020:881–932`

Global (all boards), `:882–887`:

| Value | Default | Meaning | Linux status |
|---|---|---|---|
| `SupportedMultiplexInputs` | 7 | bitmask of muxable capture inputs on the codec | ZxR overrides to **1** (`:929`) |
| `SupportedMultiplexOutputs` | 3 | bitmask of selectable outputs (HP + line-out = 2 bits) | **MATCH** — `Output Select` has Headphones/Speakers (+Direct) |
| `SupportDriveBay` | 1 | drive-bay (front-panel) support | ZxR overrides to **0** (`:927`) |
| `MultichannelBasicRatesOnly` | 1 | restrict multichannel to "basic" rates | ZxR = **2** (`:930`) |
| `LineOutConfigOverWrite` | 1 | **new in 2020 only**; read by `ctHda.sys` **[E]** — "let the INF pin config win over the codec's own" **[?]** | no Linux equivalent |
| `SpeakerMode` | 1 | **new in 2020 only**; read by `ctHda.sys` **[E]** — endpoint/speaker-mode default **[?]** | no Linux equivalent |

ZxR block, `:926–932`:

| Value | Default | Meaning | Linux status |
|---|---|---|---|
| `DoCodecRecovery` | **0** | no codec self-recovery on ZxR | Linux *has* recovery (`creative_zxr_core.c:907,980,1137,1201,1236`); Windows says it is not needed. Not a defect; if recovery is ever suspected of causing glitches this is the line to quote |
| `SupportDriveBay` | 0 | no drive bay | n/a |
| `SupportedMultiplexOutputs` | 3 | HP + line-out | MATCH |
| `SupportedMultiplexInputs` | **1** | only one muxable input on the main codec | **differs from Linux**, which exposes 4 capture PCMs (mic, WUH, DBpro optical-in, DBpro RCA-in) — but 3 of those are on the DBpro codec, so "1" is plausible **[?]** and not a defect |
| `MultichannelBasicRatesOnly` | 2 | 5.1 limited to the basic rate(s) | Linux allows 6ch up to **96 kHz** (`ZXR_RATE_MAX_6CH`, `creative_zxr_pcm.c:25`). Windows' 5.1 endpoint format is 48 kHz. **Verify**, do not "fix" blindly |
| `SpeakerConfigAttrib` | 0x4B | allowed speaker layouts bitmask | Linux `Speaker Config` enum = 2.0/2.1/4.0/4.1/5.1 (`creative_zxr_outfx.c`), 5 items; relation of 0x4B to those 5 is unresolved **[?]** |
| `PcHMicGain` | 0x0c (12) | PC-headset mic gain, 0.5 dB steps → **+6 dB** **[?]** | closest Linux control is `Mic Gain Capture Volume` (10 dB steps, 0–30 dB) — not the same scale |

### 3.6 `HKLM\Software\Creative Tech\CtHdaCtl\11020033` — user-mode panel keys, `:934–936`

`CtHdaCtlInfo = "Software\Creative Tech\CtHdaCtl"` (`:1271`). These are under HKLM
but read by the **DLL/service**, not by the kernel driver (§7.1).

| Value | Type | Default | Meaning | Linux status |
|---|---|---|---|---|
| `MSSpeakerSync` | DWORD | 0 | "sync speaker endpoints through the Microsoft path"; read by `CtHSvc64.EXE` | **no equivalent** (no multi-endpoint sync concept) |
| `CalibDelay\CSubLR` | DWORD | 0xDC = **220 µs** | inter-DAC calibration delay, center/sub pair | **MATCH** — `ZXR_SPK_DELAY_US 220` (`creative_zxr_outfx.c:47`), applied as the base in `zxr_spk_delay_val()` (`:265`) |
| `CalibDelay\RearLR` | DWORD | 0xDC = **220 µs** | inter-DAC delay, rear pair | **MATCH** (same base, per-pair) |

For Z (0023) the same keys are `CalibDelay\FrontLR = 0xC6` (198 µs) — a different
board property. The ZxR's two 220 µs values are the registry origin of the Linux
constant; this is a **positive parity finding**, worth a comment in the driver.

### 3.7 `VolumeSettings` — initial control positions, `:940–957`

Encoding **[D]**: 16.16 fixed point, 0x10000 = 1 dB.

| Value | Raw | Decoded | Linux live value (`amixer -c ZxR cget`) |
|---|---|---|---|
| `Mic1Topo_Boost_0/1` | 0x001e0000 | **+30 dB** (max boost) | `Mic Gain Capture Volume` = 3 (+30 dB) — matches live, but source default is `1` (`creative_zxr_core.c:1615`) |
| `Mic1Topo_Volume_0/1` | 0x00030000 | **+3 dB** | `Capture Volume` = 99 = **+9 dB** (`ZXR_CAPTURE_MAX 0x63`, default at `:1613–1614`) |
| `Mic1Topo_Mute_*` | 0 | unmuted | unmuted |
| `LineIn1Topo_Volume_*` | 0xfffffc00 | **≈0 dB** | shares the same `Capture Volume` (+9 dB) |
| `FPMic1Topo_*` | as Mic1 | +30 dB / +3 dB | no separate front-panel mic control on Linux |

So on a fresh Windows install the mic is **+3 dB capture with +30 dB boost**, the
line-in **0 dB**; Linux starts the shared capture at **+9 dB** with boost **+10 dB**
(source). Different by ~6 dB in both directions.

### 3.8 Endpoint properties (`EPConfig*`, `EP_SPKConfig*`), `:959–978`

The two `PKEY_AudioEngine_*Format` blobs are `0x41 0x00 <4 bytes> 0x00000000`
followed by a clean `WAVEFORMATEXTENSIBLE`. Decoded with a script **[D]**:

| Section | Endpoint | Format |
|---|---|---|
| `EPConfig.AddReg` (962) | DigitalOut, DigitalOut2, Mic1, FPMic1, Mic2, LineIn1/2, DigitalIn, WUHIn, Aux | 2 ch, **48 kHz**, 32-bit container, **24 valid bits**, mask 0x3 PCM. Header bytes `41 00 18 74 28 00 00 00` |
| `EPConfigEx.AddReg` (967) | DirectOut | 2 ch, **192 kHz**, 24-in-32, mask 0x3. Header `41 00 e4 72 01 00 00 00` |
| `EP_SPKConfig.AddReg` (971) | Speaker / LineOut topologies | **6 ch, 48 kHz**, 24-in-32, mask **0x3F (5.1)**. DeviceFormat, not OEMFormat |
| `EP_SPKConfigEx.AddReg` (976) | DirectOut topology | 2 ch, 192 kHz, 24-in-32 |

Also:

```
960/965  PKEY_AudioEndpoint_Association      = KSNODETYPE_ANY
961/966  PKEY_AudioEndpoint_Supports_EventDriven_Mode = 1
972      PKEY_AudioEngine_PhysicalSpeaker   = 0x3F     ; all six speakers present
973      PKEY_AudioEngine_FullRangeSpeaker  = 0x8      ; ONLY the LFE is full-range
977/978  (DirectOut) PhysicalSpeaker = FullRangeSpeaker = 0x3
189      (DBpro AuxTopo) PKEY_AudioDevice_EnableEndpointByDefault = 0x201
        + PKEY_AudioEndpoint_Icon = %10%\system32\mmres.dll,3
```

The 8-byte prefix could not be identified (it varies with rate: `0x00287418` at
48 kHz, `0x000172E4` at 192 kHz) — possibly a hash/KS header **[?]**. Everything
that matters parses cleanly and agrees with Linux capability reporting:
`S16_LE|S32_LE` + `MSBITS_24` subformat (`creative_zxr_pcm.c:49–52`), 2/6 channels,
6 ch ≤ 96 kHz (`:126–153`), 192 kHz stereo only.

`FullRangeSpeaker = 0x8` is the **only** audio-behaviour claim in the whole endpoint
block that differs from Linux defaults (§6, gap A2).

### 3.9 APO / effects registration, `:983–1033`

| Section | What it does |
|---|---|
| `MSRenderAPO.AddReg` (983) | Microsoft Home Theater system effect (`FX\0`), CLSIDs `{62dc1a93…}`/`{637c490d…}` — **defined but never referenced by any interface in this INF** |
| `RenderAPO.AddReg` (992) | attached to SpeakerTopo and LineOutTopo: `PKEY_EFFECTNODEINFO_RENDER` = `{75DF7488…}`, `FX\0` PreMix = StreamEffect = `{5744DC59…}` (CTHRFX), `LFX`+`SFX` streaming modes = `DEFAULT` |
| `RenderAPOEx.AddReg` (1003) | attached to LineOutExTopo: PreMix = StreamEffect = `{A34C5889…}` (CTHMLX), plus `ChainClsid` = CTHRFX `{5744DC59…}` → CTHMLX runs **in front of** CTHRFX |
| `CaptureAPO.AddReg` (1015) | literally `;;dummy` — **capture APO is disabled**; `CaptureAPO.AddReg_` (1018) holds the real CTCFX registration but is never referenced |
| `SoundCoreControl.AddReg` (1026) | `EP\0\{C949C6AA…},0` = `{7BFF1F7F…}` + `PKEY_CTGUID` = `{AC6D33B1…}` |
| `SoundCoreControl_Redirect.AddReg` (1030) | only for DirectOut: `…,1` = 1 instead of the CLSID, i.e. "redirect to the panel" |

Consequence for Linux: on ZxR Windows the processed Speaker/LineOut path runs
CTHRFX (+CTHMLX on LineOutEx), and Direct runs **no** APO at all — the same split
the Linux driver models as the processed route with outfx/DSP vs the bypassed
Direct route. Linux has no capture APO work to mirror, because Windows disables it.

---

## 4. `ctHda.ini` — install-time behaviour

`INI2020` is the Creative installer's own script (consumed by `Support\AMD64\setup.exe`,
not by setupapi). Behavioural keys, not text:

```
5–7    [Ctversion] GROUP=AUDIO, Ver=1.02.0074
133–151 [Mapper]  device-id -> driverPackage.Install/Remove   (0033 and 003F both listed)
       ; note: 003F is mapped here for the *installer* while the INF binds it to MSHDAudio
14–18  [ExeFiles.Install.WDM.B.*]  REGSVR32 CtHdaCtl.dll; REGEDIT /s cthdaloc.reg;
                                   AddMCat.exe CTHRFX/CTHMLX *.hda
47–51  [AddReg.CoInst.*]  HKLM\...\Creative Tech\CoInstaller,setupproc=1
56–63  [AddFiles.ALL.B]   copies Lang\cthda%lang%.reg + default language to %SystemRoot%
100–126 [ExeFiles.Install.WDM.A.*] REGSVR32 CtHdaCtl.dll ; CtHdaSvc.Exe -i   (service install)
128–140 [CExeFiles.Uninstall.WDM.B.*] CtHdaSvc.EXE -u ; REGSVR32 /u ...
142–175 [CDelFiles.Uninstall.WDM.A.*] removes sys/dll/hda/exe; 12=CtHda.sys/CtHdb.sys
177–180 [CDelReg.Clean]   HKLM\...\Control\CtHda and ...\CtHdb
522–530 [LanguageType.AddReg/ReadReg] HKLM\...\CreativeInstaller\%hwId%\LangType
```

No audio/board tuning lives in the .ini — the only board-identifying content is the
`[Mapper]` table and the board-name table in the INF (§2.2).

`ctHda.ini` is also copied into `%SystemRoot%\system32` by `CoInst.CopyList` and its
path is published to `HKLM\SYSTEM\CurrentControlSet\Control\Creative Tech\Coinstaller\ctHda`
(`DvININame`), i.e. the co-installer re-reads it at every device start.

**Delta 2014→2020:** `Ver` 1.02.0032→1.02.0074; every Recon3D line removed from
`[Mapper]`; `00281102`/`11020028` added; everything else identical (`diff` = 2 hunks).

---

## 5. `Lang/*.reg` — no behaviour (checked exhaustively)

13 files: brz, chs, cht, dut, eng, frn, ger, ita, jpn, kor, pol, rus, spn.
All are UTF-16LE with BOM. After `iconv -f UTF-16LE -t UTF-8`:

* every file has exactly **17 keys**, and the 17 key paths are **identical across all
  13 files** (md5 of the sorted `[...]` list is the same for all);
* every value line matches `^"Name"=`; **no other value name exists in any file**
  (checked with a filter that prints anything not starting with `"Name"=` → empty);
* `cthdaeng.reg` is **byte-identical to the 2014 file**.

Keys are two groups of `HKLM\System\CurrentControlSet\Control\MediaCategories\{...}`:

* pin names, `{03985850..0398585D-E371-4a03-855A-96921FA7F8B8}`:
  Speaker/Headphone, Headphone, SPDIF-Out, Line-In, Line-In 2, Microphone,
  Microphone 2, Digital-In, What U Hear, Auxiliary, Microphone Array,
  Digital Output, HDMI In, Headset (Mic);
* node names, `{95C1EF70..72-3E6D-4f32-B468-2681F1120D20}`: Volume, Mute,
  Microphone Boost.

These are the strings KSPROPERTY displays use; they carry no routing, GPIO, rate or
gain information. **Conclusion: nothing board-behavioural to port from `Lang/`.**
The one install-relevant detail is naming only: `CtHdaLoc.reg` in
`[LangFile.CopyList]` (`:1087/:1090`) is the *destination* name for the selected
`CtHda%LANG%.reg` (the file `CtHdaLoc.reg` itself does not exist in the package —
it is a rename, not a missing file).

---

## 6. INF/registry vs Linux driver — full comparison

Card present during analysis (`/proc/asound/cards`: `2 [ZxR] … at 0xf7504000`),
so every "Linux live" claim below is from `amixer -c ZxR` (read-only `cget`/`scontrols`).

### 6.1 Windows endpoints vs Linux PCM devices

| Windows interface (INF) | Endpoint name | Linux |
|---|---|---|
| SpeakerWave/SpeakerTopo | "Sound Blaster Speakers" (5.1/48) | `pcm0p` "ZxR ACM" (2/6 ch) |
| LineOutWave/LineOutTopo | "Sound Blaster Speaker/Headphone" | same `pcm0p`; **no second endpoint** |
| LineOutExWave/LineOutExTopo | same name, `AltMiniportName_LineOut=LineOutEx` | **missing** |
| DirectOutWave/DirectOutTopo | "Sound Blaster Speakers" (192 kHz, no APO) | `pcm1p` "ZxR Direct Stereo" **[MATCH]** |
| DigitalOutWave/DigitalOutTopo | "Sound Blaster SPDIF-Out" (codec 0, pin 0x0d) | **missing** |
| DigitalOut2Wave/DigitalOut2Topo | "Sound Blaster Digital-Out" | `pcm4p`/`pcm5p` "DBpro Optical Out"/"Passthrough" |
| Mic1Wave/Mic1Topo | "Sound Blaster Microphone" | `pcm0c` "ZxR ACM" |
| FPMic1Wave/FPMic1Topo | "Sound Blaster FPMicrophone" | **missing as its own device** |
| Mic2Wave/Mic2Topo | "Sound Blaster Microphone 2" | **missing** |
| LineIn1Wave/LineIn1Topo | "Sound Blaster Line-In" | `pcm6c` "DBpro Rear RCA In" |
| LineIn2Wave/LineIn2Topo | "Sound Blaster Line-In 2" | **missing** |
| DigitalInWave/DigitalInTopo | "Sound Blaster Digital-In" | `pcm3c` "DBpro Optical In" |
| WUHInWave/WUHInTopo | "Sound Blaster What U Hear" | `pcm2c` "ZxR What U Hear" **[MATCH]** |
| AuxWave/AuxTopo (DBpro) | "Sound Blaster Auxiliary" | **missing** |

Linux: 7 PCM devices. Windows main codec: 14 interfaces (6 render: Speaker, LineOut,
LineOutEx, DirectOut, DigitalOut, DigitalOut2; 8 capture: Mic1, FPMic1, Mic2, LineIn1,
LineIn2, DigitalIn, WUHIn, Aux) plus the DBpro's 3 on MSHDAudio.

### 6.2 Knob-by-knob status summary

* **Matched, with INF evidence:** `PortA10KOhmLoad`→flag 20; `HPLoad_SelPin`→GPIO1/
  `ACM 600 Ohm Gain`; `Front/Surround/HP_MutePin`→GPIO 2/3/5; `ExternalDACReset_Pin`
  →GPIO 0 pulse; `CalibDelay CSubLR/RearLR`=220 µs→`ZXR_SPK_DELAY_US`; 24-in-32 +
  48 kHz 5.1 + 192 kHz stereo capability; Direct = bypassed APO path; no capture APO.
* **Registry-only on the Windows side, no Linux control:** `ExternalDAC_192KSR_SelPin`,
  `PcHMicGain`, `SpeakerMode`, `LineOutConfigOverWrite`, `HeadphoneAlwaysDual`,
  `PMR1_PDSNS`, `MSSpeakerSync`, `MultichannelBasicRatesOnly`, `SpeakerConfigAttrib`,
  `AltMiniportName_LineOut`, the `Asi*Pin` mux.
* **Windows writes it, nobody in the package reads it:** `LineOutMaxVolume`,
  `LineOutExMaxVolume`, `LineOutEx2..5_MaxVolume` (§7.1).

---

## 7. Uncertainties and dead-key analysis

### 7.1 Which component reads what (byte scan, 2020 AMD64 set)

ASCII **and** UTF-16LE scans of `ctHda.sys`, `ctHDb.sys`, `CtHdaC64.DLL`,
`CtHdAs64.DLL`, `CtHSvc64.EXE`:

| Name appears in | Names |
|---|---|
| `ctHda.sys` (UTF-16) | all `CodecConfig` pin keys, `UseSPDIFDAC`, `UseI2SDAC`, `UseAltDACMapping`, `AltDACMapping`, `AltMiniportName_LineOut`, `PMR1_SNSP`, `PMR1_PDSNS`, `DoCodecRecovery`, `SupportDriveBay`, `SupportedMultiplex*`, `MultichannelBasicRatesOnly`, `SpeakerConfigAttrib`, `PcHMicGain`, `VolumeSettings`, `PinConfig`, `DriverSettings`, `SpeakerMode`, `LineOutConfigOverWrite` |
| `ctHDb.sys` (UTF-16) | `CodecConfig` (×2) — the `CodecType_*` table only |
| `CtHSvc64.EXE` | `MSSpeakerSync` |
| `CtHdaC64.DLL` / `CtHdaCtl.DLL` (ASCII) | `CalibDelay`, `CSubLR`, `RearLR`, `FrontLR` |
| **nothing** | `LineOutMaxVolume`, `LineOutExMaxVolume`, `LineOutEx2_MaxVolume` |

`VolumeSettings` sub-names (`Mic1Topo_Volume_0` …) do not appear as literals — they
are assembled at run time from `Mic1Topo_` + `Volume_` + index, which is why the
literal check fails for them; that is expected, not evidence of a dead key.

**Therefore: `LineOutMaxVolume`/`LineOutExMaxVolume` are write-only in this package
(2014 and 2020, x86 and x64).** Either a later component (Sound Blaster Command /
SBC, not on this media) consumes them, or they are dead. Do not implement a Linux
equivalent on their authority alone.

Other uncertainties, stated plainly:

* `SpeakerMode` and `LineOutConfigOverWrite` are *new global keys in 2020 only* and
  are read by `ctHda.sys`, but their effect is not observable from the INF. Needs
  agent 3 (PE) or a Windows trace. This is the single most likely place where a
  2020-dated Windows install behaves differently on a ZxR than a 2014 one.
* `HeadphoneAlwaysDual` semantics (`dual` = both pins driven? dual = HP pin
  configured as HP+line-out?) is unknown; only the fact that `ctHda.sys` reads it.
* `PcHMicGain = 12` scale (0.5 dB → +6 dB, 1 dB → +12 dB, or a raw PGA step) is
  unknown. If it is a raw step, the Linux 10 dB-step boost control is not the same
  thing at all.
* `SpeakerConfigAttrib = 0x4B` — bits 0,1,3,6. Cannot be mapped to the 5 Linux
  layouts without the DLL's decoder.
* `PMR1_PDSNS`/`PMR1_SNSP` are power-management-register sense overrides; effect
  unknown, possibly only relevant to codec self-refresh.
* `SupportedMultiplexInputs = 1` for ZxR plausibly means "one muxable input on this
  codec" (the rest are on the DBpro codec), but the bit meaning is unproven.

### 7.2 The DBpro question

Windows treats the DBpro codec as a **plain Microsoft HD-Audio codec**: only
SPDIF-Out, SPDIF-In and Aux endpoints are decorated by `[MSHDAudio.Interfaces]`
(`:133–151`), with `EPConfig` (5.1/48) applied to its topologies. No Creative
`CodecConfig`, no pin config, no APO, no `CtHdaSvc` involvement. Linux drives both
codecs from one driver with richer behaviour (optical in/out, passthrough,
rear RCA in). **Windows-parity is therefore not a goal for the DBpro** — Linux is
already ahead of the Windows driver there. Flag to agent 8 so this is not scored as
a Linux deficit.

---

## 8. Ranked gaps (audio correctness > missing feature > naming)

Ordered, each with the evidence and the exact Linux place to change. "Test" is the
minimum evidence that closes it.

### A. Audio correctness

**A1 — Pin-config defaults are never written for the ZxR (S/PDIF pins 0x0c/0x0e
should be "no physical connection").**
Evidence: `INF2020:735` `Config_0C=0x414510f0 ;; SpdifOut1 - Disabled`,
`:739` `Config_0E=0x41c520f0 ;;SpdifIn - Disabled`, `:737` `Config_0D=0x014510f0`
(the only enabled digital out on codec 0). Nothing else — no other board in the INF
disables them. Linux: `creative_zxr_seq.c` contains **no pin-config verbs at all**
(`grep CONFIG_DEFAULT` → nothing), while the AE-9 write path does exactly this from
the same kind of table (`creative_ae9_seq.c:1231–1234` `cold_pin_cfg(c,0x0c,0x414510f0)`,
`cold_pin_cfg(c,0x0d,0x414510f0)`). Consequence on Linux: pin widgets 0x0c/0x0e keep
whatever the codec/firmware defaults are (jack present, jack-detect capable), so the
HDA core may report jack state and channel-map topology for pins that have no jack,
and 0x0d's "optical" vs the board's actual connector is unmodelled.
Fix: add a `zxr_pin_configs[]` table + `cold_pin_cfg`-style write in
`zxr_prepare_codec()`/`zxr_init_verbs()`, using the six `11020033` values.
Test: read back `AC_VERB_GET_CONFIG_DEFAULT` for 0x0b–0x13 after bind and compare to
the INF values; extended `tests/zxr-testsuite.sh` assertion.

**A2 — Bass management default is inverted relative to the Windows endpoint.**
Evidence: `INF2020:973` `PKEY_AudioEngine_FullRangeSpeaker,0x00010001,0x8` for the
Speaker/LineOut topology (971: 6 ch/48 kHz) — i.e. **only the LFE** is declared
full-range, so front/rear/center get bass-redirected. Linux defaults the opposite:
`creative_zxr_outfx.c:201–202` `full_range[0]=1; full_range[1]=1`, and the live card
confirms `Full-Range Front Speakers = on`, `Full-Range Rear Speakers = on`,
`Bass Redirect Crossover = 90`. So out of the box a 5.1 set gets no redirect on
Linux and redirect on Windows. Confidence: the property is the standard bass-management
input for the Creative APO, and the APO is registered on exactly that topology
(`:448`), so **high** for "Windows declares fronts small", medium for "the APO acts
on it".
Fix: default `full_range` to 0/0 (or gate on speaker config) in `zxr_outfx_init()`;
keep the control so users can override.
Test: amixer default readback + a 5.1 capture of the sub channel with a 60 Hz tone.

**A3 — Capture defaults are ~6 dB off in both directions.**
Evidence: `INF2020:945–950` `Mic1Topo_Boost=0x001e0000` (+30 dB), `Mic1Topo_Volume=
0x00030000` (+3 dB), `LineIn1Topo_Volume=0xfffffc00` (≈0 dB). Linux source defaults:
`creative_zxr_core.c:1613–1615` capture = `ZXR_CAPTURE_MAX` (0x63 = +9 dB) and
`zxr_mic_boost = 1` (+10 dB); live card: `Capture Volume 99` (+9 dB),
`Mic Gain Capture Volume 3` (+30 dB) — the live boost matches Windows, the source
default does not, which itself is worth pinning down.
Fix: default capture to `ZXR_CAPTURE_ZERO_DB` + 3 (the unused constant at `:44` looks
like it was meant for this), boost to `ZXR_MIC_BOOST_MAX`; separate mic vs line-in
defaults if the controls are ever split.
Test: readback after a fresh bind (`tests/zxr-testsuite.sh` default-state block).

**A4 — `ExternalDAC_192KSR_SelPin` (GPIO 4) is not driven.**
Evidence: `INF2020:806`, pin 4, class `0x0001` = driven output. Linux drives GPIO
0/1/2/3/5 (`creative_zxr_seq.c:1104–1106,1126–1129,1157–1159`) but never 4; the
96↔192 switch is done purely by clocking (`zxr_direct_clock`). If the external DAC
needs the range-select pin for 192 kHz, 192 kHz playback may be marginal.
Confidence: **low-medium** — the card does play 192 kHz today, so it may be that the
pin only matters for the DAC's own filter range. Needs a hardware A/B (agent 6/7).
No code change proposed until measured.

### B. Missing features

**B1 — No S/PDIF output endpoint for codec-0 pin 0x0d.** Evidence:
`INF2020:489–499` DigitalOutWave/DigitalOutTopo "Sound Blaster SPDIF-Out" with
`EPConfig` (5.1/48), and `:737` leaves 0x0d enabled on the ZxR. Linux exposes
`pcm4p`/`pcm5p` only for the **DBpro** optical out. If the board's coax/optical
S/PDIF is wired to 0x0d, Linux has no PCM for it.
Test first: `amixer -c ZxR cget`/`/proc/asound/ZxR/pcm4p` plus a physical loopback;
confirm which connector is on 0x0d before adding a device.

**B2 — Missing capture endpoints: `Aux`, `Mic2`, `FPMic1` as separate devices.**
Evidence: `INF2020:513–610` (8 capture interfaces), `:147–151` (Aux on the DBpro
via MSHDAudio), `:952–957` (FPMic defaults). Linux has 4 capture PCMs.
Partly a topology difference (Windows exposes fixed endpoints per pin), partly real
(the front-panel mic pin is separate from the ACM mic). Impact: applications that
pick "Microphone 2"/"Aux" by name find nothing.

**B3 — No `LineOutEx` second render endpoint.** Evidence: `:465–475` +
`:871` `AltMiniportName_LineOut = "LineOutEx"` for 0033. Linux has one processed
render PCM. Impact: low; Windows uses it so the SBC can offer "Speakers" and
"Speaker/Headphone" separately.

### C. Naming / polish

**C1 — `SpeakerMode` / `LineOutConfigOverWrite` (2020-only, read by `ctHda.sys`)
have no Linux counterpart.** No action until their effect is known; record so a
future Windows trace is interpreted correctly.

**C2 — `MSSpeakerSync = 0` and the per-endpoint sync concept do not exist on Linux.**
Correct by architecture (one card, one clock). No action.

**C3 — `PcHMicGain = 12` vs the 10 dB-step `Mic Gain Capture Volume`.** If the
Windows value is a PGA step, Linux's control is a different quantity and should not
be "aligned" numerically.

**C4 — Dead keys `LineOutMaxVolume`, `LineOutExMaxVolume`, `LineOutEx*_MaxVolume`.**
No consumer in either package. Do not implement. (The ZxR has no `LineOutEx*_MaxVolume`
entry at all, so the -1 dB clamp belongs to Z/Zx, not ZxR.)

**C5 — Cosmetic INF defects worth knowing, not porting:** duplicate
`CodecConfig\11020033,FPHPCenterLFE_SelPin` (`:808` and `:810`); dead
`CtHSvc64_Service_Install` (`:641`); dead `[MSRrenderAPO]`/`[CaptureAPO.AddReg_]`
sections; amd64 registers the WOW64 service (§2.3).

---

## 9. Commands used (reproducible)

```
diff -u INF2014 INF2020 | less
diff -u INI2014  INI2020
for f in Lang/*.reg; do iconv -f UTF-16LE -t UTF-8 "$f"; done
grep -n '^\[' INF2020                      # section map
grep -n 11020033 INF2020                   # 52 hits, both versions
python3  # WAVEFORMATEXTENSIBLE decode of EPConfig*/EP_SPKConfig* blobs
python3  # per-name ASCII + UTF-16LE byte scan of every 2020 binary
amixer -c ZxR scontrols ; amixer -c ZxR controls
amixer -c ZxR cget name='ACM 600 Ohm Gain'          # off
amixer -c ZxR cget name='Output Select'             # Headphones (0 of 3)
amixer -c ZxR cget name='Speaker Config'            # 5.1 (item 4 of 5)
amixer -c ZxR cget name='Direct Output'             # Speakers
amixer -c ZxR cget name='Capture Volume'            # 99 (+9 dB)
amixer -c ZxR cget name='Mic Gain Capture Volume'   # 3 (+30 dB)
amixer -c ZxR cget name='Full-Range Front Speakers' # on
amixer -c ZxR cget name='Full-Range Rear Speakers'  # on
amixer -c ZxR cget name='Bass Redirect Crossover'   # 90
cat /proc/asound/ZxR/pcm*/info                       # 7 devices
```

## 10. Open questions for other roles

1. Agent 3 (PE): what do `SpeakerMode` and `LineOutConfigOverWrite` change in
   `ctHda.sys` 6.0.102.0074? They are ZxR-relevant and 2020-only.
2. Agent 3/6: is GPIO pin 4 (`ExternalDAC_192KSR_SelPin`) ever toggled, and when?
3. Agent 6: confirm relay ordering against the INF pin classes (2/3/5 inverted vs
   0/1 driven) — the Linux sequences already match the raw opcodes, so this is
   validation, not discovery.
4. Agent 7: whether 6-channel >48 kHz is legal on the ZxR DSP (Windows says 48 kHz
   endpoint, `MultichannelBasicRatesOnly=2`; Linux allows 96 kHz).
5. Agent 8: do not score the DBpro against Creative's Windows driver — Windows uses
   MSHDAudio for 003F.
