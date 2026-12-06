# 02 — Sound Blaster Command: products, controls and presets

Workstream 2. Read-only audit of the extracted Sound Blaster Command tree.
No driver source was modified; no VM/QEMU was run. The only file written is
this one.

Sources:

- Command tree: `/home/darknik/work/zxr-v2-win/sbcommand_x/`
  (`app/`, `commonappdata/Creative/SBCommand/Product/`).
- Installer: `/home/darknik/work/zxr-v2-win/master_x/tmp/SBCommand/CreativeSBCommandSetupFull_3.4.98.00.exe`.
- Package inventory: `/home/darknik/work/zxr-final/docs/dev/reverse/01-windows-packages.md`
  (P5) and `/home/darknik/work/zxr-v2-win/release/SBZxRDriverInstaller_x/`.
- Prior ZxR decode, used only for the driver-side feature/SCP mapping:
  `/home/darknik/work/zxr-v2-win/trace/COMMANDER-RE.md` §§2–5.
- `sbc` comparison only: `/home/darknik/work/sbc/sbcommand/` (ZxR-only today).

Confidence: **[E]** directly observed in a file; **[D]** derived from a
shown decode; **[?]** not established by these artifacts.

---

## 0. Result

1. The extracted Command is **3.4.98.00**, built 2020-03-14, files stamped
   2021-01-19. Its version matches the only 3.4.98 installer in the artifact
   set, the **standalone full installer**
   `CreativeSBCommandSetupFull_3.4.98.00.exe`; it is not from the ZxR driver
   package. `release/SBZxRDriverInstaller_x` contains 51 driver/support files
   and **no** Command binary. The 2014 CD carries the old Control Panel
   (`SBZ.exe`), not Command. **[E]**
2. For the four Z products, Command ships **one shared UI**: every
   `Product/{Z,Zx,ZSE,ZxR}/Creative.SBConnect2.*.dll` is a 13,808-byte stub
   over the same 6,926,832-byte `Lang/Creative.SBConnect2.AE9.dll`. The stubs
   contain only `get_IsSBXTitleShow()` and a `.ctor` that sets
   `ProductName`; the four IL bodies differ only in the product-name string
   (`"Z"`, `"Zx"`, `"Z SE"`, `"ZxR"`). **[E]**
3. Therefore Command does **not** contain per-card Z layouts. Per-card
   differences come from (a) the driver/hardware the app discovers, and
   (b) the per-product data files. **[E]/[D]**
4. The **25 profiles** and **35 EQ presets** are generic: all 225 profile
   files and all 315 EQ files match across the nine extracted product
   folders after normalising only the `Product` stamp (plus `CreatorName`
   for AE5/AE5Plus). The earlier audit's “eight products” result is
   confirmed and extends to AE9PE. **[E]**
5. The **`PresetConfig.json`** is not wholly generic: Z and Z SE (and all AE
   products) carry an 11-preset `VoiceEq` block; Zx and ZxR do not. **[E]**
6. **Z SE alone** among the Z products carries the 33-file
   `SpeakerEqConfigs/` model list (same files as AE5/AE5Plus/AE7/AE9/AE9PE).
   **[E]**
7. Command 3.4.98 has a Lighting page, but `AE9ViewModel::IsLightingSupported`
   returns true only when the device name is `"AE5"` or `"AE5Plus"`. No Z
   product gets the Command LED/lighting page; board LED control is not in
   this build. **[E]**
8. The ZxR-only hardware/feature values in this package are: 600 Ω
   `HPLoad_SelPin`, HP/surround mute pins, I²S DAC/ASI pins, and the DBpro
   codec (`1102003f`). Z/Zx/Z SE share the `CodecType="Zx"` block, the
   3-source input multiplexer, drive-bay support, the 198 µs front delay base
   and the −1 dB line-out clamp. **[E]**

---

## 1. Version, build and origin

### 1.1 Application build

| Item | Value | Evidence |
| --- | --- | --- |
| App | `Creative.SBCommand.exe`, 196,096 B, sha256 `d9ce67ea9145db73f2555098161766c226bac29c1e420faa0d71da346a33695b` | `stat`, `sha256sum` |
| FileVersion / ProductVersion | `3.4.98.0` / `3.4.98.0` | PE version resource, `strings -el` |
| Assembly Version | `3.4.98.0` | PE version resource |
| File stamp | `2021-01-19 13:47:24 +0200` | `stat` |
| Framework libs | `Creative.SBConnect.UI.Framework.dll` 3.4.98.0; `Creative.Platform.Devices.dll` / `Profiles.dll` 2.4.67.0, product string `2.4.67.0-prerelease21Y01M12D-10h08m51s` | PE version resources |
| Runtime | .NET Framework 4.5; probing `Package;Platform;Lang` | `app/Creative.SBCommand.exe.config` |
| Languages | `["en-US","de-DE","es-ES","fr-FR","it-IT","zh-CN","zh-TW","ja-JP","ko-KR","pl-PL","ru-RU"]` | `app/Lang/SupportedLanguages.json` |
| `app/config.cfg`, `app/ExternalBetaConfig.cfg` | 0 bytes | `stat` |

The full installer:

| Item | Value | Evidence |
| --- | --- | --- |
| File | `master_x/tmp/SBCommand/CreativeSBCommandSetupFull_3.4.98.00.exe` | `ls` |
| Size / sha256 | 122,391,296 B / `b7c4cd355f4b52a706ac44f10adb28978f358887bbf6ed36ddaa8fe978f9b90f` | `sha256sum`; also `docs/dev/reverse/01-windows-packages.md` §1 P5 |
| Build date | 2020-03-14 (PE); extracted files mtime 2021-01-19 | 01 §1; `stat` |
| Driver payload | none (01 P5) | 01 §1 |

`SBCDProducts.json` advertises the same release:

```json
"DeviceName":"Sound Blaster Command",
"DeviceAssemblyName": "CreativeSBCommandSetup_3.4.98.00.exe",
"DeviceAssemblyVersion": "3.4.98.00",
"Hash":"c85b5e67087dcd60d1d394dabfefbc2f",
"UpdateURL": "http://files.creative.com/creative/bin/apps/swureleases/win/sbcommand/release/CreativeSBCommandSetup_3.4.98.00.exe"
```

`LastUpdated` is the literal `"2118-01-01T00:00:00.000+00:00"`; the `Hash`
field is a 32-hex value, quoted as-is (type not asserted here). **[E]**

**Origin conclusion:** `sbcommand_x` is an extracted UI tree at version
3.4.98.00; the artifact set contains exactly one matching installer, the
standalone full installer above. It is not bundled with the ZxR driver
package and is not the 2014 Control Panel. “Latest” below means latest among
the captured artifacts; no newer build is present. **[E]**

### 1.2 Product definitions

All nine extracted product folders use the same pattern: a small product
stub plus a `Lang/Creative.SBConnect2.AE9.dll` copy, except AE9 where the
full assembly is the product DLL; every folder also has 25 profiles, 35 EQ
presets, and optional per-product data.

| Product | Stub / assembly | Stub size | `ProductName` string | Files | `PresetConfig` | `VoiceEq` | `SpeakerEqConfigs` | Lighting profiles |
| --- | --- | ---: | --- | ---: | --- | --- | --- | --- |
| Z | `Creative.SBConnect2.Z.dll` | 13,808 | `"Z"` | 64 | 35,894 B, hash `57b1aba0…` | 11 presets | no | no |
| Zx | `Creative.SBConnect2.Zx.dll` | 13,808 | `"Zx"` | 64 | 24,496 B, hash `38c88981…` | **no** | no | no |
| Z SE | `Creative.SBConnect2.ZSE.dll` | 13,808 | `"Z SE"` | 97 | 35,894 B, hash `57b1aba0…` | 11 presets | **33 files** | no |
| ZxR | `Creative.SBConnect2.ZxR.dll` | 13,808 | `"ZxR"` | 64 | 24,496 B, hash `38c88981…` | **no** | no | no |
| AE5 | `Creative.SBConnect2.AE5.dll` | 14,320 | `"AE-5"` | 105 | 35,894 B, hash `57b1aba0…` | 11 presets | 33 files | 8 JSON |
| AE5Plus | `Creative.SBConnect2.AE5Plus.dll` | 14,320 | `"AE-5 Plus"` | 105 | 35,894 B, hash `57b1aba0…` | 11 presets | 33 files | 8 JSON |
| AE7 | `Creative.SBConnect2.AE7.dll` | 13,808 | `"AE-7"` | 97 | 35,894 B, hash `57b1aba0…` | 11 presets | 33 files | no |
| AE9 | full `Creative.SBConnect2.AE9.dll` | 6,926,832 | `"AE-9"` (UI title string) | 96 | 35,894 B, hash `57b1aba0…` | 11 presets | 33 files | no |
| AE9PE | `Creative.SBConnect2.AE9PE.dll` | 13,808 | `"AE-9PE"` | 97 | 35,894 B, hash `57b1aba0…` | 11 presets | 33 files | no |

`PresetConfig` hashes are sha256 prefixes from `sha256sum */PresetConfig.json`;
the full Z/Z SE/AE value is
`57b1aba0e5856d580dc73979f62abe333b96676b45594d451e6b1f57b971ced1`,
the Zx/ZxR value is
`38c8898160a9f7e7cf8415b790c84ec76c8ed7d77ad0c667a0fc6d829f7790a3`.
Files counts are `find <product> -type f | wc -l`. **[E]**

SBCD product entries and hashes:

| DeviceName | Assembly | AssemblyVersion | Hash (quoted) | ViewModel |
| --- | --- | --- | --- | --- |
| Z | `Creative.SBConnect2.Z` | `3.4.98.00` | `f30b274198b7fe815bb382a9bba1c10f` | `Creative.SBConnect2.Z.ViewModels.ZViewModel` |
| Zx | `Creative.SBConnect2.Zx` | `3.4.98.00` | `8d8358ef85f756f0771812f5361d41c5` | `Creative.SBConnect2.Zx.ViewModels.ZxViewModel` |
| ZSE | `Creative.SBConnect2.ZSE` | `3.4.98.00` | `cbae7abc4d1cad027c6ad013eaf490f2` | `Creative.SBConnect2.ZSE.ViewModels.ZSEViewModel` |
| ZxR | `Creative.SBConnect2.ZxR` | `3.4.98.00` | `ee09733f4487e0d25ff071868331159d` | `Creative.SBConnect2.ZxR.ViewModels.ZxRViewModel` |
| AE5 | `Creative.SBConnect2.AE5` | `3.4.98.00` | `41ca144838f5eaacc1b4eb37110aefc6` | `Creative.SBConnect2.AE5.ViewModels.AE5ViewModel` |
| AE5Plus | `Creative.SBConnect2.AE5Plus` | `3.4.98.00` | `d89ef2249f8ddbd95e304b5bfa08fbb6` | `Creative.SBConnect2.AE5Plus.ViewModels.AE5PlusViewModel` |
| AE7 | `Creative.SBConnect2.AE7` | `3.4.98.00` | `9987dba98102c3edfac7097a07e6cc96` | `Creative.SBConnect2.AE7.ViewModels.AE7ViewModel` |
| AE9 | `Creative.SBConnect2.AE9` | `3.4.98.00` | `c67376e6fc853fe5090c0c065e5e4223` | `Creative.SBConnect2.AE9.ViewModels.AE9ViewModel` |
| AE9PE | `Creative.SBConnect2.AE9PE` | `3.4.98.00` | `d29738926f44f000e5d5d575b22c2158` | `Creative.SBConnect2.AE9PE.ViewModels.AE9PEViewModel` |

Source: `commonappdata/Creative/SBCommand/Product/SBCDProducts.json`. **[E]**

### 1.3 The four Z stubs are the same code

All four Z stubs contain exactly one type and two methods. Example
`ZViewModel` (the other three have the same two IL bodies; only the
assembly/type names and the product-name string differ):

```text
TYPE Creative.SBConnect2.Z.ViewModels ZViewModel
 METHOD get_IsSBXTitleShow RVA 0x2050
    1 ldc.i4.1
    2 ret
 METHOD .ctor RVA 0x2053
    1 ldarg.0
    2 ldarg.1
    3 call <AE9ViewModel::.ctor>
    8 ldarg.0
    9 ldstr "Z"                    ; "Zx", "Z SE", "ZxR" in the other stubs
   14 callvirt <ProductViewModel::set_ProductName>
   19 ret
```

The `#US` heap strings are `"Z"`, `"Zx"`, `"Z SE"`, `"ZxR"`. The product
stub file hashes therefore differ (assembly/type names also differ):

| Stub | sha256 |
| --- | --- |
| `Z/Creative.SBConnect2.Z.dll` | `39112b5bdbca76c3a1def76e5f5c6a8626d0b36a5f3731221c13e8688f3e5b25` |
| `Zx/Creative.SBConnect2.Zx.dll` | `65a76075f5377c7305328a107916fc886830512f672efcb0ca99521033c1c07e` |
| `ZSE/Creative.SBConnect2.ZSE.dll` | `883a337bd0218b837efe622ca468d9178b83cd0cccc21a6f4ed7e5f90cabde66` |
| `ZxR/Creative.SBConnect2.ZxR.dll` | `9d437c66483a82c8f9239252fb594f6e35e50532a4daf8ade8ee1c6b9dbb7ba6` |

All four load the same `Lang/Creative.SBConnect2.AE9.dll`
(sha256 `33c29720536b3166d2175a66cdc3768a7c9bd37984cc582c87cfe08d38187af4`)
and all report FileVersion `3.4.98.0`. **[E]**

Consequence: there is no Z-specific XAML page, feature list or branch in the
Command product payloads. The AE9 assembly's literals contain `"AE5"`,
`"AE5Plus"`, `"AE9PE"`, `"AE-9"`, etc., but no `"Z"`, `"Zx"`, `"ZxR"` or
`"Z SE"` product-name literals. Card differences are data/driver driven.
**[E]**

---

## 2. Command UI and what reaches the driver

### 2.1 Pages in the shared UI

`AE9ViewModel::.ctor` creates the page view models and stores their icons and
title resource keys. The resource-key names below are from
`app/Lang/de-DE/StringResourceLibrary.resources.dll` (keys are identical in
all languages).

| Page (resource key) | Created VM / evidence | Reaches driver? |
| --- | --- | --- |
| Playback (`resPlaybackTitle`, `ImageSBCAudio`) | `AudioPageViewModel`, `SpeakerConfigViewModel` | yes, output/speaker config |
| SBX / Acoustic Engine (`resSBXProfile`, `resStrAcousticEngine`) | `SBXPageViewModel`, `AcousticEnginePageViewModel` | yes, effect SCP |
| EQ (`resEQ`, `resEQTitle`) | `EqPageViewModel` | yes, graphic EQ |
| Mixer (`resMixerLowerCase`, `resMixerTitle`) | `MixerPageViewModel` | mostly host; S/PDIF source select |
| Voice / Recording (`resStrRecording`, `resRecordTitle`) | `MicrophonePageViewModel`, `VoiceSettingsPageViewModel` | yes, VIP SCP |
| Scout (`resScoutMode`, `resScoutModeUpperCase`) | `ScoutModePageViewModel` | yes, master/scout + effect state |
| Encoder (`resEncoder`, `ImageSBCEncoder`) | encoder page | host-side encoder; driver presence only |
| Settings (`resSettings`, `resDeviceSettings`) | `DeviceSettingsPageViewModel`, `AppDeviceSettingsPageViewModel` | firmware/version/reset |
| Login (`resLogin`, `resLoginTitle`) | `LoginPageViewModel` | no |
| Lighting (`resLighting`, `resLightingUpperCase`) | `LEDLightingViewModel` | HID, but **not on Z** (see §2.3) |

The page VM construction is visible in `AE9ViewModel::.ctor` (RVA `0x26d4`)
with the `ldstr` page-title/image keys at `0x700002ed`, `0x7000030f`,
`0x7000032f`, `0x70000349`, `0x7000035f`, `0x70000383`, `0x70000395`,
`0x700003ad`, `0x700003c9`, `0x70000543`. **[E]**

### 2.2 Controls that reach the driver

Driver-side names/commands below are the prior decode in
`trace/COMMANDER-RE.md` §§3.2–3.6, 5. The app-side keys were re-checked in
`Creative.Platform.Devices.dll` strings and the product UI resource keys.

| UI control (resource keys) | App feature / parameter | Driver path (SoundCore → SCP) | Values / notes |
| --- | --- | --- | --- |
| Playback output, HP vs speakers (`resDeviceChoiceHeadphones`, `resDeviceChoiceSpeakers`, `resHeadphoneOutputHPODef`, `resHeadphoneOutputHPOLineout`) | `HeadphoneOutputFeatureId` / `HeadphoneOutputAttributeId`; speaker mode | `MalcolmDeviceControl 0x01000001` param 19; `ProcessingControl 0x01000002` param 0 | HP output 0 = Default, 1 = Lineout. Actual DAC/relay choice is the speaker-config mode. |
| Direct Mode (`resDirect`, `resDirectHP`, `resDirctModeOn`, `resDisabledInfoInDirect`) | `StereoDirectFeatureId`; `SpeakerConfigViewModel` | `ProcessingControl 0x01000002` param 0, Dword mask | Direct = `SpeakerMode` 3 (external), 5 (headphone), 6 (Direct192 external). Mask = `mode \| ch \| (ch << 12)`. Stereo Direct: `0x10003003`, `0x90003003`, `0x08003003`. |
| Speaker config 2.0/2.1/4.0/4.1/5.1/7.1 (`resSpeakerConfig21`, `resSpeakerConfig40`, `resSpeakerConfig41`, `resSpeakerConfig51`, `resSpeakerConfig71`) | `SpeakerConfigFeatureId` / `SpeakerConfigAttributeId` | `0x01000002` params 0–3 | param 0 mask (5.1 = `0x0003F03F`), param 1 physical mask, param 2 full-range mask, param 3 enumeration. `7.1` is a UI value; ZxR 5.1 decode says SLSR is not used. |
| Bass redirection / crossover (`resSpeakerConfigBassRedirectionOn`, `resSpeakerConfigXOverFreqValue`, `resBass`) | `BassMgmtXBassEnableAttributeId`, `BassMgmtCrossOverFreqEffectParameterId`, `BassMgmtSubwooferGainId` | `BassManagement 0x10000040` → `96/15`, `96/16`, `96/1e`; X-Bass `0x10000020/2` → `96/17` | Two crossovers exist: X-Bass `96/17` and bass-management `96/16`. Subwoofer gain is `96/1e`. |
| Speaker calibration levels / distance / polarity (`resCalibrationTitle`, `resCalibrationLevel`, `resCalibrationDistance`) | `SpeakerCalibrator` | `0x10000100` → `96/20` (centre EQ), `96/21..26` levels, `96/29..2e` invert, `96/31..36` delays | Levels ±12 dB; delays 0–500 cm; base delay per INF (see §4). CentreEQ Above/Below encoding remains [?]. |
| SBX master (`resSBX`) | `MasterOnOffFeatureId` / `SBXMaster` profile block | `EfxMasterControl 0x60000001` param 2 (2020 ZxR) | No dedicated DSP master message; app saves/restores effect enables. |
| Surround / CMSS-3D (`resStrCMSSModeNormal`, `resStrCMSSModeWide`, `resStrCMSSModeUltraWide`) | `CMSSSurroundFeatureId`, `CmssSurroundEffectParameterId` | `0x10000001` → `96/00` enable, `96/01` level | Level 0..1 (UI 0..100 %). |
| Crystalizer (`resCrystalizerEX`) | `CrystalizerFeatureId`, `CrystalizerLevelEffectParameterId` | `0x10000008` → `96/07`, `96/08` | enable + level. |
| Dialog Plus (`resDialogPEX`, `resStrDlgPlusModeOff`, `resStrDlgPlusModeNormal`, `resStrDlgPlusModeBalanced`, `resStrDlgPlusModeDialogFocus`) | `DialogAdvantageFeatureId`, `DialogAdvantageModeAttributeId` | `0x10000002` → `96/02`, `96/03` | mode 0 Off / 1 Normal / 2 Balanced / 3 DialogFocus. |
| Smart Volume (`resSmartVolLoud`, `resSmartVolNight`) | `SVMFeatureId`, `SvmModeId` | `0x10000004` → `96/04` enable, `96/05` level, `96/06` mode | mode 0 Normal, 1 Loud, 2 Night. |
| X-Bass (`resBassEX`) | `XBassXFi23FeatureId`, `XBassStrengthEffectParameterId`, `XBassCrossOverFrequencyEffectParameterId` | `0x10000020` → `96/18` enable, `96/19` strength, `96/17` frequency | strength 0..1; frequency 10–1000 Hz (UI). |
| Graphic EQ (`resEQ`, `resEQTitle`) | `GraphicEqFeatureId`, `GraphicEqBandLevelEffectParameterId` | `0x10000010` → `96/09` enable, `96/0a` preamp, `96/0b..14` 10 bands | bands 31, 62, 125, 250, 500, 1k, 2k, 4k, 8k, 16k Hz; ranges in §3.4. |
| Voicing EQ (`resEQSpeakerVoicing`, `resStrEQVoicingNeutral`, `resStrEQVoicingWarm`, `resStrEQVoicingEnergetic`, `resStrEQVoicingSuperwide`) | `VoicingEqFeatureId`, `VoicingEqAttributeId` | app/preset path; exact SCP mapping not decoded in this pass | `VoiceEq` data: 11 presets in Z/Z SE, none in Zx/ZxR (§3.4). |
| Speaker EQ / headphone model (`resHPModel`, `resHeadphoneSelection`, `resHeadphoneConfigTitle`) | `SpeakerEqFeatureId`; `SpeakerEqPresetFileAttributeId`, `HpSpeakerEqPresetFileAttributeId` | `0x10000080` → `96/1f` enable, `8f/01` bypass attenuation | ZxR has the enable/bypass bit but no model list (no `SpeakerEqConfigs`). Z SE has the 33-file list. |
| Scout (`resScoutMode`, `resScout2Title`) | `ScoutFeatureId`; `Scout` profile block | `EfxMasterControl 0x60000001` param 6; no dedicated DSP command | Enables Scout and saves/restores Smart Volume + EQ. |
| Mic noise reduction / AEC (`resNoiseReductionTitle`, `resEchoCancellationTitle`) | `NoiseReductionFeatureId`, `AECFeatureId` | `0x20000004` → `95/04`, `95/05`; `0x20000008` → `95/00` | NR enable/strength; AEC enable. |
| Mic Smart Volume (`resMicSmartVolumeTitle`) | `MicSVMFeatureId` | `0x20000010` → `95/2c`, `95/2d` | enable + strength. |
| Voice Focus (`resMicFocusTitle`) | `VoiceFocusFeatureId`, `VoiceFocusWedgeAngleParameterId` | `0x20000020` → `95/06`, `95/07`, `95/08` | enable, distance, wedge angle; no `95/09`. |
| Voice morphing / VoiceFX (`resStrDescVoiceMorph`, `etPresetVoiceFX`) | `VoiceFxFeatureId`, `PitchShift*` keys | `0x20000001` → `95/0a` enable, `95/0b..12` 8 formant/pitch values | 18 presets in `PresetConfig.json` (Neutral … Robot). |
| Mic EQ (`resMicEQ`, `resMicEQTitle`) | `MicEqFeatureId`, `MicEqBandLevelEffectParameterId` | `0x20000040` → `95/13` enable, `95/14..1b` band levels, `95/1c..23` centre, `95/24..2b` width | Command exposes the 8 band gains; centre/width have no app key in this package. |
| Optical / S/PDIF source (`resOptical`, `resSPDIF`) | `SPDIFSourceSelectFeatureId` | `MalcolmDeviceControl 0x01000001` param 3 | Source select; endpoint/rate is host-side. |
| Input source / multiplexer (`resMultiplexInputTitle`, `resMultiplexInputFrontAux`, `resMultiplexInputFrontMic`, `resMultiplexInputRearLineIn`, `resMultiplexInputMic`, `resMultiplexInputLineIn`) | `EnumerateMultiplexInputAttributeId`, `MultiplexInputAttributeId` | `MalcolmDeviceControl 0x01000001` params 12/13 | Z/Zx/Z SE enumerate 3 inputs (`SupportedMultiplexInputs=0x7`); ZxR enumerates 1 (`0x1`). |
| Headphone load / 600 Ω (`resHeadphoneLoado16`, `resHeadphoneLoado32`, `resHeadphoneLoado150`, `resHeadphoneLoado330`, `resHeadphoneLoado600`, `resHPLoadRetainSetting`) | `HeadphoneLoadFeatureId` / `HeadphoneLoadAttributeId`; `HeadphoneLoadRetainAttributeId` | `MalcolmDeviceControl 0x01000001` params 16/17 | 0 = 300 Ω, 1 = 600 Ω in the 2020 ZxR decode; retain = "always high gain". Only ZxR has the `HPLoad_SelPin` (GPIO 1) in the INF. |
| Headphone gain (`resHPGain`, `resHpGainHigh`, `resHpGainNormal`) | `HeadphoneGainFeatureId`; `HeadphoneGainSaveFeatureId` | Host property (bit `0x40`), not a SoundCore/SCP command in this decode | Do not confuse with 600 Ω: 600 Ω is `Malcolm /16`; “gain” is a host/endpoint property. |
| Mic monitor / What U Hear | endpoint monitor | `0x37/08`, `0x37/10` (kernel), level is host endpoint | No SoundCore level param on ZxR. |

The SCP frame and feature IDs are the ones in `trace/COMMANDER-RE.md` §3.1;
the 2020 playback table has 56 entries and the VIP table 42, both identical
to the 2014 table. **[E]/[D]**

### 2.3 Host-side / not-driver controls

| Control | Why it is not a driver control | Evidence |
| --- | --- | --- |
| Encoder / DDL / DTS (`resEncoder`, `resDDL`, `resDolby`, `resDTS*`, `resNoEncoder`) | `AggregatedEncoderFeature` uses `IEncoderLibrary` + Windows endpoint format (6 ch / 48 kHz / 24-bit); driver only exposes presence IDs. App DDL key `0x50000003` is absent on 2020 ZxR; `EncoderDDLive 0x50000001` and `EncoderDTSInteractive 0x50000002` are records. | `COMMANDER-RE` §3.7, §5.12 |
| Mixer faders | WASAPI/endpoint volume and mute; only the S/PDIF source select is a Malcolm param. | `COMMANDER-RE` §3.8 |
| What U Hear | Windows capture endpoint (`WUHInWave`/`WUHInTopo`); DSP source `0x31/00 = 0x40000000`. | `COMMANDER-RE` §3.8, §5.13 |
| LED / lighting | `LEDLightingViewModel` + HID (`CTHID`/`CTLEDMgr`), not SoundCore; `AE9ViewModel::IsLightingSupported` accepts only device names `"AE5"`/`"AE5Plus"`. | `AE9ViewModel` RVA `0x3848`, strings `0x70000741`/`0x70000749`; `Product/*/Profiles/Lighting` only AE5/AE5Plus |
| Profiles | 25 JSON files stored under the product folder; commits effect values through the same SoundCore features. | `Product/*/Profiles/*.json`; `COMMANDER-RE` §2.1 |

### 2.4 Per-product feature matrix

“Common” means the shared AE9 UI and the same Z-family effect/mic feature
tables. “Unknown” is a real unknown, not a “no”.

| Feature | Z | Zx | Z SE | ZxR | Evidence |
| --- | --- | --- | --- | --- | --- |
| 25 profiles, 35 EQ presets | yes | yes | yes | yes | §3; all normalized files identical |
| SBX / Surround / Crystalizer / Dialog+ / SVM / X-Bass | yes | yes | yes | yes | shared UI; 2020 effect table |
| Graphic EQ (10-band) | yes | yes | yes | yes | shared UI; `0x10000010` |
| Scout | yes | yes | yes | yes | shared UI; `0x60000001/6` |
| Speaker config / 5.1 / bass management | yes | yes | yes | yes | shared UI; INF defines the 5.1 pins for all Z codecs |
| Direct Mode control | UI yes; hardware unknown | UI yes; hardware unknown | UI yes; hardware unknown | yes (modes 3/5/6) | `get_IsDirectModeAvailable` returns constant 1; ZxR speaker-mask decode |
| Speaker calibration (levels/delay/polarity) | yes | yes | yes | yes | shared UI; `0x10000100`; base delay differs (§4) |
| Mic NR / AEC / SVM / Voice Focus / VoiceFX | yes | yes | yes | yes | shared UI; VIP table |
| VoiceEq (voicing EQ) presets | **11** | **none** | **11** | **none** | `PresetConfig.json` |
| Speaker EQ / headphone model list | no | no | **yes, 33 files** | no | `Product/ZSE/SpeakerEqConfigs/` |
| 600 Ω headphone load | no `HPLoad` pin | no `HPLoad` pin | no `HPLoad` pin | **yes** | INF `HPLoad_SelPin` only `11020033` |
| Input multiplexer (3 sources) | yes | yes | yes | no (1 source) | INF `SupportedMultiplexInputs` |
| Drive-bay/front-panel support | yes | yes | yes | no | INF `SupportDriveBay` |
| DBpro daughterboard | no | no | no | yes | codec `1102003f` / `MSHDAudio` |
| Optical S/PDIF | main codec S/PDIF pins | main codec S/PDIF pins | main codec S/PDIF pins | DBpro optical + main `DigitalOut` | INF pin blocks |
| Encoder / DDL / DTS | host-side | host-side | host-side | host-side | `COMMANDER-RE` §3.7 |
| Command LED/lighting page | no | no | no | no | `IsLightingSupported` only AE5/AE5Plus |
| Direct 192 | unknown | unknown | unknown | mode 6 exists | `SpeakerModeDirect192External`; INF `UseI2SDAC` only ZxR |

The “no HPLoad pin” rows mean **the 2020 INF does not define the ZxR
600 Ω relay for those codecs**; it is not proof that a board has no other
relay. That remains [?] until workstream 4 inspects the boards.

---

## 3. Profile and EQ data: generic app data

### 3.1 The 25 profiles

Each product has 25 profile JSON files:

```text
AdventureAndAction, ApexLegend, ArenaOfValor, BaseProfile, Battlefield1,
CallOfDuty, Cinema, Concert, CounterStrike, Dota2, Fortnite, FPS, Gaming,
LeagueOfLegends, MetalGearSolidVThePhantomPain, Night, Overwatch,
PlayerUnknown, ProjectCars, Racing, RealTimeStrategy, RocketLeague, RPG,
Stadium, TheWitcher3WildHunt
```

All 25 files have the same structure:

```text
Version, Type, Id, Name, DescriptionShort, DescriptionLong, ImageSmall,
ImageLarge, Product, CreatorName, CreatorProfession, Order, Settings[2]
```

Each `Settings` entry contains only seven feature blocks:
`Surround`, `Crystalizer`, `Bass`, `SVM`, `DialogPlus`, `Scout`, `SBXMaster`.
There is no GraphicEQ, MicEQ, VoiceFx or EAX3 data in the profiles. **[E]**

`BaseProfile.json` (identical in all nine products) is:

```json
"Type": 4, "Id": "BaseProfile", "Order": 0,
"Settings": [
  { "Type": 0, "Surround": {"Enable": true, "Level": 0},
    "Crystalizer": {"Enable": true, "Level": 0},
    "Bass": {"Enable": true, "Level": 0, "XOver": 80, "SubWooferGain": false},
    "SVM": {"Enable": true, "Level": 0, "Mode": 0},
    "DialogPlus": {"Enable": true, "Level": 0},
    "Scout": {"Enable": false},
    "SBXMaster": {"Enable": true} },
  { "Type": 1, ...same... }
]
```

`Type` 0 = headphone, 1 = speakers, 4 = base profile
(`etProfileTypeID`: Playback 0, Record 1, Device 4, Unknown −1). **[E]**

### 3.2 The 35 EQ presets

Each product has 35 `Presets/EQ/*.json` files:

```text
Acoustic, AdventureAndAction, ApexLegend, ArenaOfValor, Battlefield1,
CallofDutyInfiniteWarfare, Cinema, Classical, Concert, CounterStrike,
Country, Dance, Dota2, Flat, Fortnite, FPS, Gaming, HipHop, Jazz,
LeagueOfLegends, MetalGearSolidVThePhantomPain, Night, Overwatch,
PlayerUnknown, Pop, ProjectCars, Racing, RealTimeStrategy, RnB,
RocketLeague, Rock, RPG, Stadium, TheWitcher3WildHunt, Vocal
```

Schema (`Presets/EQ/Flat.json`):

```text
Version "1.0.0.0", Product "<product>", Id, Name, Type 0, Order,
Settings[2] = { Type "Speaker"|"Headphone", Unit "dB", PreAmp 0.0,
  Bands[10] = { Frequency 31,62,125,250,500,1000,2000,4000,8000,16000,
                Value dB } }
```

`Flat` is all-zero, Order 50. The shipped band values span roughly
−5.0 … +4.5 dB. The app UI range is −12.0 … +12.0 dB (0.1 dB step) per the
prior decode; the JSON only carries values. **[E]/[D]**

### 3.3 Cross-product comparison

Method: for each product and each file, replace the `"Product"` value with a
constant (and, for AE5/AE5Plus, `"CreatorName"`), hash, then compare the
25/35 hashes across the nine product folders.

| Data | Files per product | Total files compared | Normalized mismatches | Result |
| --- | ---: | ---: | ---: | --- |
| Profiles | 25 | 225 | 0 | identical across Z, Zx, Z SE, ZxR, AE5, AE5Plus, AE7, AE9, AE9PE |
| EQ presets | 35 | 315 | 0 | identical across the same nine |

Raw files are **not** byte-identical because each file carries its product
stamp: `"Product": "Z"`, `"Zx"`, `"ZSE"`, `"ZxR"`, `"AE5"`, etc. AE5 and
AE5Plus additionally use creator names `Michael`, `Carol`, `Clifford`,
`Lionel`, `BlasterX Pro-Gaming Team` in some profiles; the four Z products
use `"The Sound Blaster Team"` everywhere. Both differences are metadata only
— the `Settings` content matches. **[E]**

This confirms the earlier audit (`docs/dev/REFACTOR-PLAN.md:167` lists
ZxR/AE9/AE7/Z/ZSE/Zx/AE5/AE5Plus as byte-identical) and extends it to the
ninth folder, AE9PE. The 25 profiles and 35 EQ presets are **generic Command
app data**, not card data. They should not be duplicated per card. **[E]**

### 3.4 `PresetConfig.json` is the non-generic one

`PresetConfig.json` has three blocks in most products:

| Block | Z | Zx | Z SE | ZxR | All AE |
| --- | --- | --- | --- | --- | --- |
| `VoiceFx` | 18 | 18 | 18 | 18 | 18 |
| `Eax3` | 7 | 7 | 7 | 7 | 7 |
| `VoiceEq` | **11** | **0** | **11** | **0** | **11** |

The 18 `VoiceFx` presets are Neutral, Male, Female, Kid, Elderly, DeepVoice,
FromUpNorth, Unstable, Emo, Elf, Dwarf, Demon, Infiltrator, Brute, Orc,
Marine, Chipmunk, Robot. The 7 `Eax3` presets are Neutral, FPS, RPG, Racing,
RecordingStudio, Cinema, GrandHall. The 11 `VoiceEq` IDs are
`Preset1..Preset10` plus `PresetDM1`; each has 8 bands at 31, 62, 125, 250,
500, 1000, 2000, 4000 Hz. **[E]**

`VoiceEq` is the voicing-EQ data (`Creative.Platform.Devices.Features.VoicingEQFeature`,
`VoicingEQPresetPropKey`; UI key `resEQSpeakerVoicing`), not the microphone
EQ. The exact page binding is **[D]**, but the data split is certain. Z and
Z SE (and all AE) are in the `57b1aba0…` `PresetConfig` group; Zx and ZxR
are in the `38c88981…` group. **[E]**

The `Eax3` block is present in all products, but the 2020 ZxR driver has no
EAX3 feature (`0x10000800` absent), so it is unused there. Whether Z/Zx/Z SE
expose EAX3 is [?]. **[D]/[?]**

### 3.5 `SpeakerEqConfigs`

Only Z SE among the Z cards has `SpeakerEqConfigs/`; it has 33 files, byte
identical to AE5/AE5Plus/AE7/AE9/AE9PE. Z, Zx and ZxR have no such directory.
Each file is a tiny model/order mapping, e.g.:

```text
model Creative Aurvana Air
order 50
```

Names include `AKGM220`, `ATHM50`, `CTAVNA`, `H7`, `HD280Pro`, `HPNONE`,
`SXFIAIR`, `WALNUT`, etc. This is the headphone-model / SpeakerEQ selection
data, not a 10-band EQ curve. The ZxR driver still exposes the SpeakerEQ
enable/bypass bit, but the Command package installs no model list for ZxR.
**[E]**

---

## 4. Z/Zx/Z SE versus ZxR

### 4.1 Data-level split

The product files do **not** split 3+1; they split two ways:

| Split | Products | Difference |
| --- | --- | --- |
| `PresetConfig` group `57b1aba0…` | Z, Z SE, all AE | 11 `VoiceEq` presets |
| `PresetConfig` group `38c88981…` | Zx, ZxR | no `VoiceEq` |
| `SpeakerEqConfigs` | Z SE only (of Z); all AE | 33 model files |
| Lighting profiles | AE5/AE5Plus only | 8 JSON files |

So “Z/Zx/Z SE-only” is only correct for the driver `CodecType="Zx"` block,
not for all Command data. In Command data:
Z + Z SE have `VoiceEq`; Zx + ZxR do not. Z SE alone has `SpeakerEqConfigs`.
**[E]**

### 4.2 INF values that separate `Zx` from `ZxR`

The 2020 INF (`release/SBZxRDriverInstaller_x/.../Driver/ctHda.inf`) groups
codecs `11020023/24/25/27/28` as `CodecType "Zx"` and `11020033` as
`CodecType "ZxR"` (lines 109–114). The exact value differences:

| INF value | Z, Zx, Z SE (`11020023/24/25/27/28`) | ZxR (`11020033`) | Consequence |
| --- | --- | --- | --- |
| `Front_MutePin` | `0x00010007` | `0x02010002` | different front amp mute |
| `HPAMP_SHDNPin` | `0x02010004` | — | Z/Zx/Z SE HP-amp shutdown pin |
| `HP_MutePin` | — | `0x02010005` | ZxR dedicated HP mute |
| `Surround_MutePin` | — | `0x02010003` | ZxR surround mute |
| `HPLoad_SelPin` | — | `0x00010001` | **600 Ω relay only on ZxR** |
| `ExternalDACReset_Pin` | `0x00000005` | `0x00010000` | different external DAC reset |
| `ExternalDAC_192KSR_SelPin` | `0x00000001` | `0x00010004` | different 192 kHz range select |
| `UseSPDIFDAC` / `UseI2SDAC` | `1` / — | `1` / `1` | Z uses S/PDIF DAC; ZxR also I²S |
| `UseAltDACMapping` | `1` | `0` | different DAC map |
| `AltDACMapping` | `0xff010200` | `0xff010200` (same value, mapping disabled) | — |
| `PMR1_SNSP` / `PMR1_PDSNS` | `SNSP=0` | `PDSNS=1` | different PM/register policy |
| `LineOutEx*_MaxVolume` | `0xFFFFFF9C` (−1 dB) on `LineOutEx2..5` (Z SE has 2..5; Z/Zx only 2) | not defined | Z/Zx/Z SE line-out clamp |
| `CalibDelay` | `FrontLR=0x000000c6` (198 µs) only | `CSubLR=0x000000dc`, `RearLR=0x000000dc` (220 µs); no `FrontLR` entry | different keys/channels and base values |
| `SupportDriveBay` | default `1` | override `0` | Z/Zx/Z SE drive-bay/front-panel support |
| `SupportedMultiplexInputs` | default `0x7` (3 inputs) | override `0x1` (1 input) | Z/Zx/Z SE input-source selector; ZxR has one mux |
| `SupportedMultiplexOutputs` | `0x3` | `0x3` | same |
| `SpeakerConfigAttrib` | `0x4B` | `0x4B` | same |
| `PcHMicGain` | `0x0C` | `0x0C` | same |
| `MultichannelBasicRatesOnly` | `0x2` | `0x2` | same |

Line references: `ctHda.inf` 761–837, 840–863, 873–879, 882–936. **[E]**

### 4.3 What the Command UI does with those values

| Command control | Z / Zx / Z SE | ZxR | Confidence |
| --- | --- | --- | --- |
| 600 Ω headphone load (`resHeadphoneLoado600`) | UI may exist; INF has no `HPLoad` pin, so no proven target | `Malcolm /16` → GPIO 1 relay | **[E]** for INF/param; [?] for Z/Zx |
| Input source selector (`resMultiplexInputTitle`) | 3-source mux (`0x7`) | 1-source mux (`0x1`); DBpro line-in is a separate endpoint | **[E]** |
| Drive-bay/front-panel | supported (`SupportDriveBay=1`) | not supported (`0`) | **[E]** |
| Speaker calibration base delay | 198 µs front pair | 220 µs C/Sub/Rear | **[E]** |
| Speaker EQ / headphone model | Z SE only | no model list | **[E]** |
| VoiceEq / speaker voicing | Z + Z SE | none | **[E]** data; **[D]** page binding |
| Direct Mode | UI constant “available”; card support unproven | modes 3/5/6 decoded | **[D]/[?]** |
| Direct 192 | unknown | mode 6 exists; `UseI2SDAC=1` | **[D]/[?]** |
| DBpro optical/RCA | no | yes (`1102003f`, MSHDAudio) | **[E]** |
| Command LED page | no (all Z) | no | **[E]** |

The ZxR-only **functional** control in Command is therefore the 600 Ω
headphone-load path (plus the DBpro endpoints and the HP/surround relay
behavior). The Z/Zx/Z SE-only functional controls are the 3-source input
multiplexer and drive-bay/front-panel path. The Z SE-only data is the
`SpeakerEqConfigs` model list; the Z/Z SE data is `VoiceEq`.

---

## 5. What this means for our driver

### 5.1 Control set each card must expose

Shared Z-family (all four cards): output select, Direct Mode/Direct output,
speaker config and bass management, speaker calibration, SBX/Surround/
Crystalizer/Dialog+/SVM/X-Bass, 10-band EQ, Scout, mic NR/AEC/SVM/Voice
Focus/VoiceFX/MicEQ, S/PDIF source, mic monitor, and the 25-profile/35-EQ
defaults.

| Card | Must expose (driver/ALSA or companion) | Card-only additions | Not required / unknown |
| --- | --- | --- | --- |
| ZxR | full Z-family set; 600 Ω load; HP/surround relay; DBpro optical/RCA; I²S/Direct-192 if the 192 path is used | `HPLoad_SelPin`, `HP_MutePin`, `Surround_MutePin`, ASI pins, codec `1102003f` | VoiceEq presets; SpeakerEq model list |
| Z | full Z-family set; 3-source input mux; drive-bay/front-panel; 198 µs base; −1 dB line-out clamp | SPDIF-DAC/alt DAC map; `Front_MutePin 0x00010007`; `HPAMP_SHDN 0x02010004` | 600 Ω target [?]; SpeakerEq model list; Direct 192 [?] |
| Zx | same as Z; add ACM quirks when workstream 4 confirms them | same `Zx` codec block; ACM jack/knob [?] | VoiceEq presets; SpeakerEq model list; 600 Ω [?] |
| Z SE | same as Z; add the 33-model SpeakerEq list; VoiceEq 11 | `11020028` pin block (same shape as Zx); SpeakerEq data | 600 Ω [?]; LED behavior outside Command [?] |

Do **not** copy the ZxR 600 Ω relay or DBpro code into `cards/z/`; those are
card-only. Do **not** put Z effects in `cards/common/`; they are shared with
the ZxR and belong in `cards/z/` per the README grouping rule. The current
tree contains `cards/z/zxr/` and `cards/z/z/z.c` but no `cards/z/zx/` or
`cards/z/zse/` yet, so those card directories are still to be created.

### 5.2 Where the data belongs

| Data | Placement | Why |
| --- | --- | --- |
| 25 profiles, 35 EQ presets, 18 VoiceFX, 7 EAX3, BaseProfile defaults | generic app data (one copy) | identical across all nine products after `Product` normalization; no card semantics |
| `VoiceEq` 11 presets | Z and Z SE card data, not generic | present only in Z/Z SE `PresetConfig`; absent Zx/ZxR |
| 33 `SpeakerEqConfigs` model files | Z SE card data | only Z SE among Z; same files as AE |
| SBX/EQ/Scout/speaker-calibration/mic feature mapping | `cards/z/` family code | shared by ZxR, Z, Zx, Z SE |
| Output state machine, Direct, speaker-config masks, profile commit | `cards/z/` family code | same UI/features; per-card values come from descriptor |
| Pin/GPIO/DAC map, 600 Ω, HP/surround mute, ACM, DBpro, 198/220 µs base, −1 dB clamp | `cards/z/<card>/` | card-specific INF/hardware values |
| Lighting/HID | not a Z Command feature in 3.4.98 | `IsLightingSupported` excludes all Z; do not add a Z LED UI from this build |

The driver never reads these JSON files. If our companion ships them, the
25/35 presets need one shared copy, not one per card; the `VoiceEq` and
`SpeakerEqConfigs` blocks are the only product-data exceptions found here.
**[D]**

### 5.3 Consequences for `sbc` / the Linux app

`sbc` today registers only the ZxR (`/home/darknik/work/sbc/sbcommand/zxr.py`)
and uses the ZxR control names. The Z-family control set above is the same
shape, so the companion app can stay one UI; the card table must gate:
600 Ω (ZxR only proven), input mux (Z/Zx/Z SE 3 sources, ZxR 1), DBpro
(ZxR), SpeakerEq model list (Z SE), and VoiceEq data (Z/Z SE). Do not add a
per-card duplicate of the 25/35 presets. **[D]**

---

## 6. Unknowns (do not guess)

1. **Actual runtime page gating on Z/Zx/Z SE.** The Z stubs only set
   `ProductName`; no Z-specific branch exists in the AE9 assembly, but the
   app also gates on discovered driver features. Which exact pages appear on
   each card needs a Windows run or a capability dump; not run here. **[?]**
2. **600 Ω on Z/Zx/Z SE.** The INF has no `HPLoad_SelPin` for
   `11020023/24/25/27/28`; whether the driver still exposes Malcolm param 16
   and whether a board has another relay is unknown. **[?]**
3. **Direct/192 on Z/Zx/Z SE.** The UI returns “available” unconditionally;
   `UseI2SDAC`/ASI pins are ZxR-only in the INF. Hardware support is
   unproven. **[?]**
4. **Encoder/DDL per card.** Encoder selection is host-side; the driver
   feature IDs are presence records. Which Z cards actually expose DDL/DTS
   in Windows is not established by Command data. **[?]**
5. **`VoiceEq` UI binding and SCP mapping.** The data is clearly Z/Z SE only;
   the exact page (`resEQSpeakerVoicing`) binding is derived, and the
   `VoicingEqFeatureId` → SCP request was not decoded in this pass. **[D]/[?]**
6. **`SpeakerEqConfigs` UI binding.** The files are Z SE only; the exact
   “Headphone Selection” flow is derived. **[D]/[?]**
7. **Z LED behavior.** Command 3.4.98 does not expose it for any Z product;
   the board LED protocol/old panel behavior is outside this workstream.
   **[E] for Command; [?] for hardware**
8. **`Eax3` on Z/Zx/Z SE.** The JSON block is present in all products; the
   2020 ZxR driver lacks EAX3. No Z UI binding was proven. **[?]**

---

## Appendix A — Reproduction

All commands are read-only. Product paths are relative to
`/home/darknik/work/zxr-v2-win/sbcommand_x/`; the installer path is absolute.

```sh
# versions / hashes
strings -el app/Creative.SBCommand.exe | grep -E 'FileVersion|ProductVersion|3\.4\.98'
sha256sum app/Creative.SBCommand.exe \
  /home/darknik/work/zxr-v2-win/master_x/tmp/SBCommand/CreativeSBCommandSetupFull_3.4.98.00.exe
sha256sum commonappdata/Creative/SBCommand/Product/*/Creative.SBConnect2.*.dll
sha256sum commonappdata/Creative/SBCommand/Product/*/Lang/Creative.SBConnect2.AE9.dll

# product data comparison (profiles/EQ)
cd commonappdata/Creative/SBCommand/Product
for p in Z Zx ZSE ZxR AE5 AE5Plus AE7 AE9 AE9PE; do
  for f in "$p"/Profiles/*.json; do
    sed -E 's/"Product": *"[^"]*"/"Product": "X"/; s/"CreatorName": *"[^"]*"/"CreatorName": "X"/' "$f" | sha256sum
  done
done | sort | uniq -c

for f in Z/Presets/EQ/*.json; do
  b=$(basename "$f")
  for p in Z Zx ZSE ZxR AE5 AE5Plus AE7 AE9 AE9PE; do
    sed -E 's/"Product": *"[^"]*"/"Product": "X"/' "$p/Presets/EQ/$b" | sha256sum
  done
done | sort | uniq -c
```

Managed stub inspection used `python3 + dnfile 0.18.0 + dncil`; the
`get_IsSBXTitleShow`/`.ctor` IL bodies and the `#US` strings were read
directly (see §1.3). The AE9 page/feature strings were read with
`strings -el .../Product/ZxR/Lang/Creative.SBConnect2.AE9.dll` and
`.../app/Lang/de-DE/StringResourceLibrary.resources.dll`.

Driver values quoted in §4.2 are from:

```text
/home/darknik/work/zxr-v2-win/release/SBZxRDriverInstaller_x/pf/Creative/
  Sound Blaster Z Series Driver/SBZZxRDriver/Driver/ctHda.inf
```

Line numbers are given in §4.2. The SCP/feature mapping is from
`/home/darknik/work/zxr-v2-win/trace/COMMANDER-RE.md` §§3.2–3.6, verified
against the 2020 driver tables; this workstream did not re-decode the driver.

## Appendix B — Quick comparison table

| Item | Z | Zx | Z SE | ZxR |
| --- | --- | --- | --- | --- |
| Command product stub | 13,808 B | 13,808 B | 13,808 B | 13,808 B |
| Shared UI assembly | AE9 (6.9 MB) | AE9 | AE9 | AE9 |
| Profiles / EQ | 25 / 35 | 25 / 35 | 25 / 35 | 25 / 35 |
| `PresetConfig` | `57b1…` | `38c8…` | `57b1…` | `38c8…` |
| `VoiceEq` | 11 | — | 11 | — |
| `SpeakerEqConfigs` | — | — | 33 | — |
| Lighting profiles | — | — | — | — |
| 600 Ω `HPLoad` pin | — | — | — | GPIO 1 |
| Input mux | 3 | 3 | 3 | 1 |
| Drive bay | yes | yes | yes | no |
| DBpro | no | no | no | yes |
| Command LED page | no | no | no | no |
| Family grouping for driver | `cards/z/` + `cards/z/z/` | `cards/z/` + `cards/z/zx/` | `cards/z/` + `cards/z/zse/` | `cards/z/` + `cards/z/zxr/` |
