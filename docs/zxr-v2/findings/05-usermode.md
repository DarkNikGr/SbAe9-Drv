# 05 — User-mode control panel and APO analysis (Sound Blaster ZxR)

Role: control-panel / APO analyst, wave 1. Read-only: no mixer write, no module
reload, no audio played, no repository change. This file is the only output.

Sources (all on the analysis machine, nothing from them is committed):

| Source | Version / size | Use |
| --- | --- | --- |
| `cd/Audio/program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/SBZ.exe` | 877,056 B, 2014-11-24, managed x86 (.NET, CLR 2/4), assembly `SBZ` 2.15.4.0 | control panel; UI strings are compiled BAML in the satellite |
| `.../Sound Blaster Z-Series Control Panel/en-US/SBZ.resources.dll` | 1,089,536 B; embedded `SBZ.g.en-US.resources` 1,072,146 B, 88 BAML resources | user-visible text, page inventory |
| `.../SBTRed.dll` | 3,813,888 B, managed, one resource | skins only (`skins/...png`); no logic |
| `.../Interop.CtSndCr.dll` | 45,056 B, managed COM interop | `ISoundCore` API and every feature/param ID |
| `.../CTAudEp.dll` | 555,008 B, native | Windows endpoint/format/property API (exports not catalogued here) |
| `Driver/AMD64/CtHdaC64.DLL` | 601,600 B (2014) / 2020 rebuild differs | `CtHdaMgr` COM server, ISoundCore implementation, embedded XML defaults/presets |
| `Driver/AMD64/CTHRFX64.dll` | 2,353,432 B | render APO (effect nodes and the hardware path) |
| `Driver/AMD64/CTHMLX64.dll` | 72,704 B | second APO (MLFX) used on LineOutEx only |
| `Driver/AMD64/ctHda.sys` | 1,065,728 B (2014) / 2020 rebuild differs | device interface, IOCTL 0x77774000, device registry values |
| `Driver/CTHRFX64.hda`, `CTHMLX64.hda` | 19,873 / 6,404 B | **signed catalogs, not effect tables** (§6.3) |
| `cd/Manual/English/Manual.pdf` | 10 pages | the authoritative ZxR user-feature list (§2) |

Primary Windows source for this wave is the 2020 driver package, but the 2020
package contains **no control panel** (only the driver). The ZxR control panel
is the 2014 CD `SBZ.exe` 2.15.04. I checked the two driver builds where it
matters: the embedded `SoundCorePresets` and `SoundCoreFeatDefSettings` XML,
the ISoundCore interface GUID and the `0x77774000` IOCTL are identical in the
2014 and 2020 `CtHdaC64.DLL` (§4.1, §10); only RVAs/addresses differ. Report
version-specific offsets as 2014 and note the 2020 equivalent where useful.

Confidence tags used below: **[E]** directly observed in a file/string,
**[D]** derived (decode/arithmetic shown), **[?]** hypothesis or product-gating
that needs a check. I did not decompile managed IL line by line; the method and
string table were recovered with `dnfile`, and the embedded resources were
parsed with the scripts under `extract/agent5/` (reproduce in §10.4).

---

## 1. Executive summary

1. **The control panel is a thin client over one COM object and one IOCTL.**
   `SBZ.exe` → `Interop.CtSndCr` → COM `CtHdaMgr` CLSID
   `{7BFF1F7F-1D65-49A0-AE26-7903C41BC5B3}` in `CtHdaC64.DLL` →
   `DeviceIoControl(0x77774000)` on the device interface
   `{C37ACB87-D563-4aa0-B761-996E7864AF79}` (the `\GPDHDA` interface that
   agent 03 decoded) → `ctHda.sys`. The hardware/driver features are an
   `ISoundCore::SetParamValue(featureId, paramId, value)` on that path; endpoint
   selection/format alone goes through `CTAudEp`. **[E]**
2. **The same `CtHdaMgr`/ISoundCore path is the only hardware-feature path.**
   For device communication `CtHdaC64.DLL` uses only `DeviceIoControl`,
   `CreateFileW`, SetupAPI and the registry; it has no KS or HDA-verb code of
   its own. The 2014 and 2020 builds both contain the single
   `mov edx,0x77774000` / `DeviceIoControl` site and the same interface GUID.
   **[E]**
3. **The APO is a second client of the same hardware.** `CTHRFX64.dll` is the
   render APO (`LFX/SFX` CLSID `{5744DC59-…}`); it imports `CreateFileW` +
   `DeviceIoControl` and opens a KS filter, using `IOCTL_KS_PROPERTY`
   (`0x2f0003`) plus Creative private property sets. It also contains full
   software effect-node implementations (`CGraphicEQEfxMod`, `CCrystalizer`,
   `CSpeakerEQEfxMod`, `CCalibratorEfxMod`, THX nodes …). For the ZxR the
   **card's DSP is the effect engine** (our driver sends the same `0x96`
   messages and the effects are audible); the APO's role is parameter
   transport/format conversion, not a second audible effect chain. **[E]/[D]**
4. **The `.hda` files are not DSP parameter tables.** `AddMCat.exe` (the tool
   `ctHda.ini` runs on them) imports `CryptCATAdminAddCatalog`; the files are
   PKCS#7 SignedData with the same shape as `cthda.cat`. All effect parameter
   data lives in `CtHdaC64.DLL` (embedded XML) and in the APO/driver, not in
   `.hda`. **[E]**
5. **The ZxR's top-level feature set is the manual's:** SBX Pro Studio (5
   effects), CrystalVoice (FX, Smart Volume, NR, AEC, Focus), Scout Mode,
   Speakers/Headphones (incl. 300/600 Ω and Stereo Direct), Cinematic (No
   Encoder / DDL / DTS Connect), Mixer, Equalizer, Advanced (play stereo mix
   to digital out), Profiles/avatars, Options/autostart. The CD binary also
   contains THX, EAX, Karaoke, 7.1, ANC, Bluetooth, battery and High-Power-Amp
   pages; those are **product-gated for other boards**, not ZxR features. **[E]**
   (manual, §2). Calibration/polarity/speaker-EQ sub-pages are not itemised in
   the manual; §4 treats them separately as likely/verify.
6. **The embedded defaults are not our defaults.** `CtHdaC64.DLL`'s
   `SoundCoreFeatDefSettings` says line-out/headphone volume **−3.3 dB**, mic
   capture **+3.0 dB**, mic boost **+30 dB**, digital out 0.0 dB; the INF
   `VolumeSettings` independently says mic +3 dB / boost +30 dB. Linux starts
   the ZxR at **−36 dB master**, **+9 dB capture**, **+10 dB boost**
   (`creative_zxr_core.c:39,44-45,1611-1615`). **[E]/[D]**
7. **The EQ presets match Windows exactly, and the VoiceFX values match to
   rounding.** The ten ZxR curves in `creative_zxr_outfx.c:154-166` are the ten
   curves in `CtHdaC64.DLL` `SoundCorePresets` (rounded to 0.1 dB); the 18
   VoiceFX presets in `creative_ae9_dsp.c:3693-3712` are the same values with
   small rounding (e.g. pitch 0.65 → 0.66, formant 383.54 → 383.0) and
   different display names. **[E]**
8. **The biggest audible gaps are DSP features with no Linux control:** the
   speaker EQ / “Fine-tuned for” profile (headphones / built-in / external),
   Bass Management's subwoofer gain (`0x96/0x1e`), per-speaker polarity
   invert / centre-channel position, microphone 8-band EQ and the microphone
   monitoring level. Several of these are already reachable from the ZxR DSP;
   they need a capability test before adding controls. **[D]/[?]**
9. **The biggest UI-only gaps are cheap:** CrystalVoice level sliders
   (NR / Mic Smart Volume / Focus wedge angle), Full-Range Front/Rear, Windows'
   stock SBX/profile set, Scout hotkeys, profile export/import/avatars, and the
   “retain high gain” option. The driver already has the controls for the
   first two. **[E]**
10. **Windows restores a lot at launch.** The panel reads HKCU
    `SOFTWARE\Creative Tech\…\Settings\<page>`, the last profile and the
    Windows endpoint format (`LastSpeakerConfig/SamplesPerSec/BitsPerSample`,
    `LastWUH*`), re-binds the active playback endpoint on device/default
    changes, and writes the `Run` key unless `DoNotRunAtStartup`. Linux relies
    on ALSA state + SBC's optional restore (`restore_on_start` default false).
    This is a behavioural difference, not a DSP limitation. **[E]**

---

## 2. What the ZxR software really exposes

The manual is the cleanest product gate. Its software section lists, for
“Sound Blaster Z-Series Control Panel”:

* **SBX Pro Studio Settings** — on/off + level for Surround, Crystalizer,
  Bass, Smart Volume, Dialog Plus; an audio-test demo.
* **CrystalVoice Settings** — select recording device; on/off for CrystalVoice
  FX, Smart Volume, Noise Reduction, Acoustic Echo Cancellation, Focus; Test.
* **Scout Mode** — on/off and configurable hotkeys.
* **Speakers/Headphones Settings** — Speakers/Headphones mode; physical
  speaker/headphone configuration; headphone gain Normal (32/300 Ω) or High
  (600 Ω); “Always set to high gain when in headphones configuration”; test.
  “Stereo Direct is an option for direct playback to stereo speaker channel
  sampled at 192 kHz”, bypassing SBX, DTS Connect, Dolby Digital Live, EQ and
  “Listen to this device”.
* **Cinematic Settings** — No Encoder / Dolby Digital Live / DTS Connect.
* **Mixer Settings** — playback and recording volume for the inputs/outputs,
  mute, per-input/output settings.
* **Equalizer Settings** — enable, preset, 10 sliders, save custom preset.
* **Advanced Features** — “Play stereo mix to digital output” (effects-downmix
  stereo PCM on S/PDIF); requires Speaker as playback device.
* **Profiles** — activate/save/delete, export/import, per-profile avatar.
* **General Options** — automatic update check, start with Windows, restore
  defaults, choose playback device, language, manual update, About.

The BAML page inventory confirms the broader app and the gated pages:
`speakerheadphonepage`, `speakercalibratorpage`, `speakerpolaritytestpage`,
`equalizerpage`, `miceqdialog`, `miclineinpage`, `crystalvoicedemopage`,
`scoutmodepage`, `cinematicpage`, `mixerpage`, `profilepage`, `hotkeydialog`,
`advancefeaturespage`, `jacksetuppage`, plus `thxtrustudiopropage`,
`eaxreverbpage`, `karaokepage`, `apolloeightpage` (Apollo8/18/28 = Z / Zx /
ZxR family, exact mapping not proven), `hwprofilepage`, `productpage`.

The five shipped profile files are the ZxR-compatible stock profiles:
`Adventure and Action`, `Driving Simulation`, `Fatal1ty`, `First Person
Shooter`, `Real Time Strategy` (each `version 2.0`), §5.1. They contain
`surround`, `crystalizer`, `bass`, `svm`, `dlgplus`, `voicefx`, `vip_svm`,
`noise_reduction`, `aec`, `voice_fcs`, `swf_mgt` and `graphic_eq` — i.e. the
same set the ZxR manual names, and no speaker/mic/reverb blocks. Windows
refuses a profile that is “not compatible with the current selected device”.

---

## 3. Control path (user mode → DSP)

```
SBZ.exe (WPF, managed)
  │  Interop.CtSndCr.dll  (managed COM interop, ISoundCore)
  │    BindHardware / EnumContexts / SetContext / EnumFeatures
  │    GetParamInfo / GetParamValue / SetParamValue[Ex]
  ▼
CtHdaMgr COM  CLSID {7BFF1F7F-1D65-49A0-AE26-7903C41BC5B3}
  (CtHdaC64.dll, HKCR "CtHdaCtl.CtHdaMgr.1")
  │  DeviceIoControl(h, 0x77774000, in, out)
  ▼
\GPDHDA device interface {C37ACB87-D563-4aa0-B761-996E7864AF79}
  (ctHda.sys; agent 03: IoRegisterDeviceInterface "GPDHDA",
   IOCTL 0x77774000 -> ctHda!0x31f0 settings blob/registry)
  │
  ├─ device registry values (SpeakerConfigAttrib, LineMic*Config,
  │  SpdifOutSource, MultiplexInput/Output, DirectOut, HPLoad_SelPin …)
  └─ SoundCore DSP messages (0x80/0x8f/0x95/0x96 …)
       Windows: via ctHDb's immediate-command mailbox (agent 03);
       Linux: via CORB/RIRB and the DSP window (creative_zxr_dsp.c)
```

**Evidence [E]:** `CtHdaC64.DLL` imports `DeviceIoControl`, `CreateFileW`,
`SetupDiGetClassDevsW`, `SetupDiGetDeviceInterfaceDetailW`, `Reg*`; the only
`DeviceIoControl` site is `mov edx,0x77774000` (2014 VA `0x429458`, 2020 VA
`0x42af94`); the `CLSIDFromStringW` argument is the wide string at RVA
`0xC790` (2020 `0xC880`): `{C37ACB87-D563-4aa0-B761-996E7864AF79}`; the COM
registration string is `ForceRemove {7BFF1F7F-1D65-49A0-AE26-7903C41BC5B3} =
s 'CtHdaMgr Class'` (also written by the INF as `CTPKEY_SOUNDCORECTL_CLSID`,
`{C949C6AA-132B-4511-BB1B-35261A2A6333},0`). `ISoundCore` and the parameter
enums are in `Interop.CtSndCr.dll` (assembly `Interop.CTSndCr`). The panel
itself issues **no HDA verbs**: the raw-verb IOCTL `0x4000a600` sub 5 that
agent 03 found is on the same `\GPDHDA` interface but is not used by
`CtHdaC64.DLL` (only the `0x77774000` settings-blob site exists in its code).

**Endpoint/master/format path [E]:** `CTAudEp.dll` exports the endpoint API the
panel uses for non-DSP settings: `CTGet/SetMasterVolume`, `CTGet/SetMute`,
`CTGet/SetSpeakersConfiguration`,
`CTGet/SetWindowsAudioEngineDeviceFormatOfAudioOutputEndpoint`,
`CTGetAudioEndpointPropertyFromPropertyStore` /
`CTSetAudioEndpointPropertyToPropertyStore`, `CTOpenMonitoringControl` /
`CTStartMonitorAudioInputEndpoint`, `CTGetAvailableAudioEncoders`, and the
jack/endpoint enumerators. This is why speaker config changes both the DSP
(`SetParamValue`) and the Windows endpoint format; on Linux the equivalent is
SBC changing the PipeWire profile plus the ALSA `Speaker Config` control.

The APO opens a different surface but reaches the same driver:

* INF `RenderAPO.AddReg`: `PKEY_EFFECTNODEINFO_RENDER`
  (`{F1056047-B091-4d85-A5C0-B13D4D8BAC57},0`) = CLSID
  `{75DF7488-D900-41d4-A328-8F7819EB5EC9}`, `FX\0` PreMix = StreamEffect =
  `{5744DC59-B983-4575-8236-42096876B1B9}` (CTHRFX), LFX+SFX streaming modes =
  `AUDIO_SIGNALPROCESSINGMODE_DEFAULT`.
* INF `RenderAPOEx.AddReg` (LineOutEx only): PreMix/StreamEffect =
  `{A34C5889-8A8C-439c-BB42-69FC81EE0BED}` (CTHMLX) and `ChainClsid` =
  CTHRFX → CTHMLX in front of CTHRFX.
* INF `SoundCoreControl.AddReg`: `EP\0\{C949C6AA-…},0` =
  `{7BFF1F7F-…}` and `PKEY_CTGUID` (`{F5376650-918F-4cf4-91FB-D123CF4E1350},1`)
  = `{AC6D33B1-0629-4d06-A0D6-73D896269347}`. DirectOut instead gets
  `…,1 = 1` (“redirect to the panel”).
* INF `CaptureAPO.AddReg` is `;;dummy`; the real CTCFX registration
  (`{3D128EC7-D394-428c-A673-658840527F5F}` / `{E41DDB3A-…}`) is unreferenced.
  **Windows runs no capture APO on this board**, matching agent 02.

**ISoundCore semantics [E]:** `BindHardware`, `EnumContexts` (`Standard`,
`Entertainment`, `Karaoke`, `THX2`), `EnumFeatures`, `GetParamInfo`
(min/max/step/default), then `Get/SetParamValue(featureId, paramId)`. Feature
IDs are bit fields: high byte 0x01 system, 0x10 effects, 0x20 VIP/CrystalVoice,
0x30 reverb/pitch, 0x40 decoder, 0x50 encoder, 0x60 master, 0x70 device,
0x80 surround type. This is why the XML `FeatureId` values look like
`268435472` (= `0x10000010`, Graphic EQ), `536870913` (= `0x20000001`,
VoiceFX), `805306369` (= `0x30000001`, mic reverb).

**Driver-side operation [E]/[D]:** agent 03 decoded `ctHda!0x31f0`: input
`[0]` in `0x20..0x2f`, registry get/set of `DriverSettings` values including
`DspImage`, `LoadImage`, `THXMasterControl`, `HeadphoneMuteSpeaker`; output
size `((in[3] >> 3) * 4) + 4`. The same interface also exposes
`0x4000a600`, including sub-command 5 = raw HDA verb injection (agent 03).
The exact serialisation of each `SetParamValue` into that blob is not fully
symbol-resolved; the audible DSP messages are the ones in §6.

---

## 4. Feature matrix

All rows use the same control path (§3): the “Windows path” column names the
ISoundCore feature/param IDs and the DSP request; storage is the driver's
per-device key plus `HKLM\Software\Creative Tech\CtHdaCtl\` unless stated.
No ZxR feature is driven by a user-mode HDA verb.

Legend: **MATCH** = works and value semantics match Windows; **PARTIAL** =
works with a smaller/behind UI or different default; **UI** = driver has it,
app doesn't show it; **DRV** = driver capability missing; **N/A** = not a ZxR
feature (product-gated); **VERIFY** = plausible for ZxR but not proven.

### 4.1 Playback effects (SBX Pro Studio)

| Feature | Windows default / range | Windows path (evidence) | Linux status | Gap |
| --- | --- | --- | --- | --- |
| SBX master | off/on, remembers last effect set (`eParamEfxMasterControl_SBXMasterOnOff`, feature `0x60000001` param 7; `_Features`/`_FeaturesLastState` 8/9) | `SetParamValue`; DSP per-effect on/off | `SBX Switch` (software gate, writes each effect; `creative_zxr_outfx.c:26,116-117`) | PARTIAL (no single DSP master message found; audible parity likely) |
| Surround (CMSS-3D) | enable; level 0–100; stock 0.67 | `0x10000001` enable/immersion → `0x96/0x00,0x01` | `FX Surround Switch/Volume` (0–100, initial 67) | MATCH (docs: audible) |
| Crystalizer | enable; level 0–100; stock 0.65 | `0x10000008` → `0x96/0x07,0x08` | `FX Crystalizer Switch/Volume` (65) | MATCH |
| Bass (X-Bass) | enable; strength 0–100; crossover Hz per output (`InterSpk/HP/Stereo`); profile strength 0.5, XO 80 | `0x10000020` enable/strength/freq → `0x96/0x18,0x19,0x17`; per-output XBass in `SpeakerEQ_XBassFreq/Strength` | `FX Bass Switch`, `FX Bass Volume` (initial 10), `FX Bass Crossover (10 Hz)` (1–100 = 10–1000 Hz, initial 8 = 80) | PARTIAL (one global pair; Windows stores per-output XBass tuning; initial 10 % vs profile 50 %, verify) |
| Smart Volume | enable; level 0–100; mode Normal/Loud/Night (0/1/2); profile 0.74, mode 0 | `0x10000004` enable/strength/mode → `0x96/0x04,0x05,0x06` | `FX Smart Volume Switch/Volume`, `FX Smart Volume Mode` (Normal/Loud/Night, 74) | MATCH |
| Dialog Plus | enable; level 0–100; profile 0.35/0.5 | `0x10000002` → `0x96/0x02,0x03` | `FX Dialog Plus Switch/Volume` (50) | MATCH |
| EQ | enable; preamp + 10 bands; 0.1 dB steps (presets span −2.0…+6.0 dB); presets Flat/Acoustic/Classical/Country/Dance/Jazz/New Age/Pop/Rock/Vocal + Custom | `0x10000010` enable/preamp/band0-9/preset → `0x96/0x09,0x0a,0x0b-0x14`; preset enum/active/save/remove params 256-260 | `EQ Switch`, `EQ Pre-gain Volume`, `EQ 31Hz…16kHz Volume` (−120…+120, 0.1 dB), `EQ Preset` | MATCH (curves identical; Linux range ±12 dB; Windows slider limits are runtime `GetParamInfo`, not in the static files) |
| Scout Mode | on/off; hotkeys | `eParamEfxMasterControl_SCOUTModeMasterOnOff` (feature `0x60000001` param 6); CP sends a fixed EQ + Smart Volume (docs: Windows behaviour) | `Scout Mode` (saves/restores SV and EQ; `creative_zxr_outfx.c:120-123,1220-1242`) | MATCH (verified on hardware) |

### 4.2 Speakers / headphones / calibration

| Feature | Windows default / range | Windows path (evidence) | Linux status | Gap |
| --- | --- | --- | --- | --- |
| Output mode | Speakers or Headphones; **Stereo Direct** is a configuration option at 192 kHz | `eParamProcessingControl_SpeakerConfig` + `DirectMode`/`StereoDirectMode` (214/215 per agent 07); DirectOut endpoint default 192 k | `Output Select` = Headphones/Speakers/Direct Stereo; `Direct Output` = Headphones/Speakers while Direct | MATCH (agent 07: direct/stereo-direct params) |
| Speaker configuration | Headphones; Stereo (2.0/2.1); Quadraphonic; Surround; 5.1 Surround; optional Center/Sub/Side/Rear; Side vs Rear pair | `SpeakerConfig`, `PhysicalSpeakerConfig`, `SizeSpeakerConfig`, enum; DSP `0x80/0x04` | `Speaker Config` 2.0/2.1/4.0/4.1/5.1; `zxr_spk_cfgs = 1,2,5,6,8` | PARTIAL (no Side/Rear choice, no per-optional-speaker toggles — the latter are implied by the config) |
| Speaker levels | −12…+12 dB per speaker; default 0 | `eParamSpeakerCalibrator_*_Level` → `0x96/0x21…0x26` | `Speaker Level Front L/R, Center, Sub, Rear L/R Volume` (−12…+12 dB) | MATCH (verified −12/0/+12) |
| Speaker distances | per speaker, UI in m/ft; base delay from registry `CalibDelay\CSubLR/RearLR = 220 µs` | `*_Delay` → `0x96/0x31…0x36` | `Speaker Distance …` (0–500 cm; 220 µs base for C/Sub/Rear) | MATCH (agent 02/our docs); max distance/unverified beyond 500 cm |
| Polarity invert | per-speaker “Invert speaker polarity” in the polarity test page | `eParamSpeakerCalibrator_*_Invert` (params 9–16); DSP request not observed | **none** | **DRV** (mapping unknown; may be sign of level) |
| Front centre position | Above Screen / Below Screen | speaker-calibrator UI; the only related driver param is `SpeakerCalibrator_CenterEQ` (0) — mapping not identified | **none** | UI+DRV (mapping unknown) |
| Bass redirect | enable; crossover (profile 80 Hz, upstream default 90 Hz); “Subwoofer Gain” checkbox | `BassManagement_Enable/CrossOverFreq_Hz/SubwooferBoost` → `0x96/0x15,0x16,0x1e` | `Bass Redirect Switch`, `Bass Redirect Crossover` (10–1000 Hz, 10 Hz steps, default 90) | PARTIAL (no sub gain; see below) |
| Subwoofer gain/boost | checkbox (on/off) | `BassManagement_SubwooferBoost` → `0x96/0x1e` | **none** (`creative_zxr_outfx.c` has no 0x1e) | **DRV** (AE-9 code already sends 0x1e; likely works on ZxR; verify) |
| Full-range speakers | checkboxes Front L/R and “Surround speakers”; endpoint `FullRangeSpeaker` = 0x8 (only LFE) on the ZxR | DSP `0x96/0x1a/0x1b/0x1c`; INF endpoint property | driver has `Full-Range Front Speakers` / `Full-Range Rear Speakers`, defaults 1/1; **SBC exposes neither** | **UI** (+ default mismatch vs INF 0x8, agent 02 A2) |
| Speaker size | Tower/Desktop sets 80/120 Hz crossover | `SizeSpeakerConfig`, `SpeakerConfigAttrib` | SBC computes crossover from Tower/Desktop/Custom | MATCH (UI only) |
| Speaker EQ / “Fine-tuned for” | Headphones / Built-in Speakers / External Speakers (Apollo-Eight speaker type); `SpeakerEQ Enable`, `BypassAttenuation` | driver `SpeakerEQ_X/Y`, `SpeakerEQ_Enable`, `SpeakerEQ_ByPassGain`; `eParamSpeakerEnhancement_EnumPreset/EnumPresetV2/Preset`; DSP `0x8f/0x01`, `0x96/0x1f` | **none**: ZxR always sends `0x96/0x1f = 0` (bypass) at boot (`creative_zxr_seq.c:1112,1197`) | **DRV** (likely the biggest base-sound difference; verify ZxR firmware has the curves) |
| Speaker/enclosure EQ (THX `SpeakerEQ`) | n/a for ZxR (THX page product-gated) | — | — | N/A |
| Bass redirect after filter | — | — | SBC warns if config has no sub | MATCH |

### 4.3 Headphones

| Feature | Windows default / range | Windows path | Linux status | Gap |
| --- | --- | --- | --- | --- |
| Headphone gain | Normal (32/300 Ω) ↔ High (600 Ω); high-gain warning; default Normal | `eParamMalcolmDeviceControl_HeadphoneLoadSelect` (0/1) + GPIO `HPLoad_SelPin` (`ctHda.inf:822`) | `ACM 600 Ohm Gain` boolean (GPIO pin 1) | MATCH in effect; wording differs (“Low (0 dB)/600 Ohm” vs “Normal Gain (32/300 ohm)/High Gain (600 ohm)”) |
| Retain high gain | “Always set to high gain when in headphones configuration” (`RetainHeadphoneLoadSetting`; CtHdaC64 string `RetainHPLoadSetting`) | param 17, persisted through the normal ISoundCore param store | **none**; Linux forces low-load on output change/resume (docs) | **DRV+UI** (persist flag) |
| High Power Amplifier | checkbox, product-specific (50 W+50 W for 4 Ω passive speakers; upgraded adapter warning) | `eParamProcessingControl_HighPowerAmplifier` (param 11); `HPAMP_SHDNPin` for 0023/24/25/27, **not 0033** | **none** | **N/A for ZxR** (manual does not list it; INF has no ZxR HPAMP pin). Do not implement without evidence. |
| Headphone virtualization | SBX Surround provides it; no separate ZxR switch | SBX Surround (0x96/0x00) | SBC AE-9-style `Headphone Virtualization Switch` hidden; SBX Surround works | MATCH via SBX |

### 4.4 Direct, S/PDIF, rates

| Feature | Windows default | Windows path | Linux status | Gap |
| --- | --- | --- | --- | --- |
| Direct Mode | off by default; bypasses DSP, effects, EQ, DDL/DTS, listen | `eParamProcessingControl_DirectMode` (214, per agent 07) | `Output Select` = Direct Stereo; Direct Output picks HP/RCA | MATCH |
| Stereo Direct | 192 kHz stereo, bypasses everything | `eParamProcessingControl_StereoDirectMode` (215), speaker config mask `0x08003003` | Direct Stereo rates 44.1–192 k, 2 ch; PCM 0/1 | MATCH (44.1/48/88.2/96/192; parser) |
| S/PDIF-In Direct | 24-bit/96 kHz bit-perfect input; disables other inputs | `SPDIFInPassThrough` (param 9) + `SpdifInPin`/`SpdifRxBiasEnable` | optical in PCM 3 always bit-perfect; no pass-through-to-output control or input disable | **N/A/VERIFY** for ZxR (manual's Advanced page only lists “play stereo mix to digital output”; the BAML checkbox is product-gated) |
| S/PDIF-Out Direct | 24-bit/96 kHz bit-perfect output | `SPDIFOutPassThrough` (param 10), `SpdifOutSource` | PCM 4 optical out is bit-perfect, ≤96 kHz; PCM 5 marks non-audio | MATCH (manual's “play stereo mix to digital output” = SBC optical mirror/FX loop) |
| Sample rate | Windows endpoint default 48 k (DirectOut 192 k); S/PDIF “44.1/48/96 from Microsoft Control Panel” | INF endpoint formats; `MasterSampleRate` param 5 (not a ZxR UI page) | per-stream ALSA rates; no global card control | MATCH by design (Linux negotiates per stream) |
| Play stereo mix to digital out | Advanced checkbox; requires Speaker output | CP sets S/PDIF source + downmix | SBC optical mirror/FX loop; `PipeWire` encoder | MATCH |
| EAX / ALchemy | ALchemy is a separate host app; no ZxR EAX page | — | none | N/A (host software, not card) |

### 4.5 Microphone / CrystalVoice

| Feature | Windows default / range | Windows path | Linux status | Gap |
| --- | --- | --- | --- | --- |
| Mic master | on, volume +3.0 dB, boost +30 dB (INF + CtHdaC64 defaults) | `SystemMicrophoneConfig`/`DeviceMicrophoneControl`; HDA amp | `Capture Volume` (0–99 = −90…+9 dB, default 99 = +9), `Mic Gain Capture Volume` (0–3 = 0/+10/+20/+30 dB, default 1) | **Default mismatch** (−6 dB capture, −20 dB boost); also driver start values |
| Mic monitoring | on/off + level slider (`sldrMicMonitoring`); loopback in DSP | `DirectMonitorControl`/monitor API; DSP `0x37/0x08,0x10` | `Mic Monitor Playback Switch` on/off; loopback value 0 (full) | **DRV** (level), UI (no slider) |
| Noise Reduction | on/off + strength (`sldrMicNoiseReduct`); profile enable only | `VIP_NoiseReduction_Enable/Strength[/V2]` → `0x95/0x04` (+`0x47/0x00`) and `0x95/0x05` | `Noise Reduction Capture Switch`, `Noise Reduction Capture Volume` (0–100, default 10) | **UI** (level hidden in SBC VoiceClarity) |
| AEC | off; on/off | `VIP_AEC_Enable` → `0x95/0x00` | `Acoustic Echo Cancellation Capture Switch` | MATCH |
| Mic Smart Volume | profile 0.74; stock default not in static files | `VIP_MicSmartVolume_Enable/Strength` → `0x95/0x2c/0x2d` | `Mic Smart Volume Capture Switch/Volume` (74) | **UI** (level hidden) |
| Voice Focus | on/off + wedge angle slider (`sldrMicVFWedgeAngle`); profile level 30 | `VIP_MicArray_Enable/MicDistance/WedgeAngle/SourceAngle` → `0x95/0x06-0x09` | `Voice Focus Capture Switch`, `Voice Focus Capture Volume` (20–180°, default 20; degrees) | **UI** (width hidden) + verify mapping (Linux uses 0x07=0.05, 0x08=width) |
| VoiceFX / Morphing | 18 presets (Neutral, Female2Male, Male2Female, ScrappyKid, Elderly, Orc, Elf, Dwarf, AlienBrute, AlienInfiltrator, Robot, Marine, Emo, Unstable, FromUpNorth, DeepVoice, Munchkin, Demon) | `VIP_VoiceFX` params → `0x95/0x0a-0x12`; presets in XML | `Voice Morphing Capture Switch`, `Voice Morphing Preset Capture Enum`; 18 presets with **the same values**, different labels | MATCH functionally; UI names differ (P3) |
| Mic EQ (8 band) | enable, preamp, 8 bands; presets Flat/Preset 1–10/DM-1 (`MicEQDialog`, `sldrMicEQ1..8`) | `VIP_MicEQ` params 0–9 + center/width 10–25 → `0x95/0x13,0x14-0x1b` | **none** on ZxR driver (AE-9 code has `cv_miceq`); SBC hides (`VC_MICEQ` control absent) | **DRV+UI** (probable ZxR capability; needs DSP test) |
| Mic array / beamforming | ACM has a built-in beamforming microphone (manual); `MicDistance/WedgeAngle/SourceAngle` | `VIP_MicArray` params 1–3; `MicBeamPlus` module requests | Voice Focus partially uses 0x06-0x08; no distance/angle UI | **UI/VERIFY** |
| Mic type | Vocal Mic / Instrument Mic; `MicrophoneConfigType` | `SystemMicrophoneConfig_Mic1Type/Mic2Type`; `MicrophoneConfigType_Vocal=1, Instrument=2` | none | **N/A/VERIFY** (shared/multipurpose jack likely for other boards) |
| Mic reverb | present in driver defaults (one `NoEffects` preset, 30 params); not in ZxR manual | `VIP_Reverb`/`Reverb` feature `0x30000001` | none | N/A/VERIFY (likely product-gated, Karaoke page) |
| Mic silencer / ANC | product-gated (ANC requires a headset) | `VIP_Silencer`, `ANC` | none | N/A |

### 4.6 Encoders, mixer, DBpro, profiles, startup

| Feature | Windows default | Windows path | Linux status | Gap |
| --- | --- | --- | --- | --- |
| DDL / DTS Connect | No Encoder; optional packs (extras CD) | `DDLive`/`DTSInteractive` params; software encoder packs (`CTDDLEnc.dll`, `CTDTSIEn.dll` per agent 07), fed by 6-ch WUH | SBC/`PipeWire` software AC-3/DTS 2.0 on PCM 5 | **PARTIAL** (no 5.1: WUH is 2 ch; no Neo:PC/DRC/ProLogic options) |
| DTS Neo:PC | off; Cinema/Music; level | `DTSInteractive_NeoPC*` params | none | **UI/DRV** (product-gated?) |
| Mixer | playback/record sliders per endpoint/input, mute, per-input settings, mic listen/monitoring | `CTAudEp` endpoint volumes + `DirectMonitorControl`; `MultiplexInput/Output` | SBC Mixer: master, per-channel speaker sliders, mic volume/boost/listen; no per-input (line-in) level/monitor | **PARTIAL/UI** |
| Input mux / mic-vs-line | “Configure the multipurpose input device as Microphone / Line-In” (shared jacks on some boards) | `LineMic1Config/LineMic2Config`, `MultiplexInput/Output` | ZxR has fixed mic + line-in (no mux; `input_select: False`) | **N/A/VERIFY** (the BAML is generic; ZxR INF declares one muxable input) |
| DBpro inputs | DBpro codec bound to **MSHDAudio**, not CtHda; standard Windows endpoints | MSHDAudio | Linux binds it as PCM 3 (optical in), 4 (optical out), 6 (RCA in); mute control | **Linux advantage**, not a gap (agent 02) |
| Profiles | save/load/delete, export/import, avatars, categories (Movie/Music/Gaming/Communication/Karaoke), 5 stock game profiles + SBX profiles | `eParamEffectsProfile_*` (NumProfile/Info/Save/Load/Active/EffectsDetail/AvatarID/Restore/LoadComplete); HKCU files/registry | SBC profiles (JSON) with 5 built-ins; no export/import/avatar/category; no Windows stock set | **UI** (functional parity for effects; metadata missing) |
| Scout hotkeys | configurable global hotkeys (HotKey page) | `HotKeyMgr`/`HotKeyDialog`; default turn on/off Scout | none (SBC has CLI shortcuts only) | **UI** |
| Autostart / restore | Start with Windows (`Run` key, `DoNotRunAtStartup`), tray behaviour; restore endpoint format + last profile | `CheckDoNotRunAtStartupFromRegistry`, `MAOERestoreSpeakerConfig`, `LastSpeaker*`, `RestoreSpeakerConfig`, `RestoreWUHFormat` | SBC autostart (XDG), `restore_on_start` default false, optional rate restore | **PARTIAL/UI** |
| Software update | automatic check on | `CheckSoftwareUpdate`/`LastAutoUpdate` (CTSWUpdateLibrary) | none | N/A (no Creative update service) |
| About / language | yes | — | About; no language switch (not needed) | N/A |

---

## 5. Presets and embedded defaults

### 5.1 Graphic EQ presets — Windows XML vs Linux

`CtHdaC64.DLL` offset `0x3670` (2014; `0x3670` in 2020 too) contains
`<SoundCorePresets>` with ten EQ presets. Values are pre-gain then 31 Hz…
16 kHz in dB (0.1 dB resolution). The Linux ZxR table
(`creative_zxr_outfx.c:154-166`, tenths of a dB) is **identical after
rounding**:

| Preset | Windows (dB) | Linux (tenths) |
| --- | --- | --- |
| Flat | 0,0,0,0,0,0,0,0,0,0,0 | 0… |
| Acoustic | 0, 0, 1.1, 2.0, 0, 0, 0, 0, 2.0, 2.0, 2.0 | 0,0,11,20,0,0,0,0,20,20,20 |
| Classical | 0, 0, 6.0, 6.0, 3.1, 0, 0, 0, 0, 3.1, 3.1 | 0,0,60,60,31,0,0,0,0,31,31 |
| Country | 0, −1.2, 0, 1.3, 1.3, 1.1, 0, 0, 2.0, 3.1, 4.0 | 0,−12,0,13,13,11,0,0,20,31,40 |
| Dance | 0, −1.2, 2.0, 3.1, 4.2, −1.2, −1.2, 0, 0, 4.0, 4.0 | 0,−12,20,31,42,−12,−12,0,0,40,40 |
| Jazz | 0, 0, 0, 1.1, 4.0, 4.0, 4.0, 0, 1.1, 3.1, 3.1 | 0,0,0,11,40,40,40,0,11,31,31 |
| New Age | 0, 0, 2.0, 2.0, 0, 0, 0, 1.1, 2.0, 2.0, 2.0 | 0,0,20,20,0,0,0,11,20,20,20 |
| Pop | 0, −1.6, 0, 2.0, 2.0, 0, −1.2, −1.2, 0, 3.1, 6.0 | 0,−16,0,20,20,0,−12,−12,0,31,60 |
| Rock | 0, −1.2, −1.2, 1.1, 2.0, −1.2, −1.2, 0, 0, 4.0, 4.0 | 0,−12,−12,11,20,−12,−12,0,0,40,40 |
| Vocal | 0, −2.0, −1.2, −1.2, 0, 3.1, 4.0, 3.1, 0, 0, 1.1 | 0,−20,−12,−12,0,31,40,31,0,0,11 |
| Custom | not in XML | no curve (label only) | |

The same XML has the preamp parameter 1 and band params 2…11 for
`FeatureId 268435472` (= `0x10000010`, Graphic EQ). **Gap: none** — this is a
positive parity result. The CP's slider limits are not in static data; the
Linux control is ±12 dB in 0.1 dB.

### 5.2 VoiceFX presets

`FeatureId 536870913` (`0x20000001`), params 1–8 (formant 1–3, pitch,
envelope, pitch variation, quiver, contour), 18 presets. Linux
`creative_ae9_dsp.c:3693-3712` carries the same numbers with small rounding (a
leading 0/1.0 “on” value precedes the eight in the Linux table). Example:

| Windows name | formant1/2/3 | pitch | envelope | pitchvar | quiver | contour |
| --- | --- | --- | --- | --- | --- | --- |
| Neutral | 400, 1400, 2000 | 1.0 | 1.0 | 1.0 | 0 | 0 |
| Female2Male | 400, 1400, 2000 | 0.60 | 1.05 | 1.0 | 0 | 0 |
| Male2Female | 400, 1400, 2220 | 2.37 | 0.92 | 1.0 | 0 | 0 |
| ScrappyKid | 400, 1400, 2000 | 3.0 | 0.66 | 1.0 | 0 | 0 |
| AlienBrute | 383.54, 1428.5, 2550 | 0.65 | 1.311 | 1.0 | 0.03 | 0 |
| Robot | 400, 1400, 2000 | 1.39409 | 1.0 | −0.00824 | 0 | 0 |
| DeepVoice | 339.54, 1362.5, 2046 | 0.429 | 1.201 | 1.0 | 0 | 0 |

Linux labels are “Male”, “Female”, “Kid”, “Chipmunk”, “Infiltrator”, “Brute”,
“Orc”, “Munchkin” … instead of “Female2Male”, “Male2Female”, “ScrappyKid”,
“Munchkin”, “AlienInfiltrator”, “AlienBrute”, “Orc”. **[E]** Values match
within rounding; display names differ.

### 5.3 Mic EQ and mic reverb presets (generic, ZxR use unproven)

* `FeatureId 536870976` (`0x20000040`, VIP_MicEQ) has only **Flat** in the XML
  (8 gains, params 1,4,7,…22 — the 8 bands). The CP also offers Preset 1–10
  and DM-1; Linux's AE-9 table has them (`creative_ae9_dsp.c:3729-3742`), the
  ZxR driver does not.
* `FeatureId 805306369` (`0x30000001`, Reverb) has one `NoEffects` preset with
  30 parameters. The CP has a Karaoke/Mic Reverb page, but the ZxR manual does
  not list reverb. Treat as product-gated until a ZxR probe.

### 5.4 Stock ZxR profiles (data-only, not code)

Files in `.../Sound Blaster Z-Series Control Panel/Profile/*.xml`, version 2.0.
Values are the app's 0…1 levels and dB EQ bands:

| Profile | Surround | Crystalizer | Bass | SVM | Dialog+ | VoiceFX | Mic SVM | NR | AEC | Voice Focus | SWF mgmt | EQ bands (31…16 k) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Adventure and Action | on 0.55 | on 0.40 | off 0.5 / 80 | off 0.74 m0 | off 0.5 | off p1 | on 0.74 | on | off | off 30 | off 80 / gain off | 4,4,0,−2,2,2,1,2,4,2 |
| Driving Simulation | on 0.20 | off 0.65 | off 0.5 / 80 | off 0.74 m0 | on 0.35 | off p1 | on 0.74 | on | off | off 30 | off 80 | 4,4,2,−1,2,2,1,2,4,2 |
| Fatal1ty | on 0.10 | on 0.38 | off 0.5 / 80 | on 0.80 m0 | off 0.5 | off p1 | on 0.74 | on | off | off 30 | off 80 | 4,4,−2,0,0,0,2,2,4,2 |
| First Person Shooter | on 0.30 | off 0.65 | off 0.5 / 80 | on 0.60 m0 | off 0.5 | off p1 | on 0.74 | on | off | off 30 | off 80 | 6,0,−3,−3,0,0,0,3,3,0 |
| Real Time Strategy | on 0.32 | on 0.50 | off 0.5 / 80 | off 0.74 m0 | on 0.35 | off p1 | on 0.74 | on | off | off 30 | off 80 | 0,2,−3,−3,−2,−2,−2,2,3,0 |

SBC's built-ins are a different, invented set (`profiles.py:70-86`: Default,
Gaming, Movie, Music, Night) — functionally equivalent but not Creative's
stock profiles and without the per-profile Mic SVM/NR/Voice Focus/AEC blocks.

The CP's own “SBX profile” name list (for the software profile categories) is
in `SBZ.exe` #US: `DynamicBoost, VolumeEqualizer, VolumeAmplifier,
ClearDialog, WarmSound, VocalPurity, BoomingBass, AdaptiveVolume,
PositionalAudio, CinematicAction, StadiumSurround, ClearComms, VoiceCall,
NoiseElimination, SpeechToText, VoiceMorph`, plus `Default`, `SBX_ON`,
`SBX_OFF`; categories/subcategories are in the `etProfile*` enums (§10.2).
These are not the same as the five XML game profiles. **SXFI is not a ZxR
feature** (no SXFI strings, endpoints or controls in the ZxR files); these SBX
profiles are the closest equivalent.

---

## 6. What the DSP actually receives, and the APO

### 6.1 Effect parameter blocks

The Windows feature/param IDs map to the SoundCore DSP messages that the Linux
driver already sends. The mapping is documented in the Linux source from
Windows captures; I print it here as the parity contract:

| Windows feature / param | DSP module/request | Linux evidence |
| --- | --- | --- |
| CMSS3D enable/immersion | `0x96/0x00`, `0x96/0x01` | `creative_ae9_fx.c:58-62` |
| Dialog Plus enable/strength | `0x96/0x02`, `0x96/0x03` | same |
| Smart Volume enable/strength/mode | `0x96/0x04`, `0x05`, `0x06` | same |
| Crystalizer enable/level | `0x96/0x07`, `0x08` | same |
| Graphic EQ enable/preamp/bands | `0x96/0x09`, `0x0a`, `0x0b…0x14` | same |
| XBass enable/strength/freq | `0x96/0x18`, `0x19`, `0x17` | same; ZxR `creative_zxr_outfx.c:113-115` |
| Bass management enable/xover/sub boost | `0x96/0x15`, `0x16`, `0x1e` | AE-9 `creative_ae9_fx.c:484-521`; **ZxR lacks 0x1e** |
| Speaker config | `0x80/0x04` | `creative_zxr_outfx.c:145-150` |
| Speaker levels | `0x96/0x21…0x26` (float dB) | `creative_zxr_outfx.c:304` |
| Speaker delays | `0x96/0x31…0x36` (seconds) | `creative_zxr_outfx.c:310` |
| Speaker EQ bypass / use | `0x8f/0x01`, `0x96/0x1f` | `creative_ae9_seq.c:1760`, `creative_zxr_seq.c:1112` |
| Full-range front/rear | `0x96/0x1a`, `0x1b`, `0x1c` | `creative_zxr_outfx.c:333-335` |
| Output mute (batch) | `0x96/0x3a` | `creative_zxr_seq.c:631,1116` |
| AEC / NR / NR level | `0x95/0x00`, `0x04` (+`0x47/0x00`), `0x05` | `creative_zxr_infx.c:3-10,93-109` |
| Mic SVM / level | `0x95/0x2c`, `0x2d` | same |
| Voice Focus / width | `0x95/0x06`, `0x07`, `0x08` | same |
| VoiceFX | `0x95/0x0a` switch + `0x0b…0x12` values | same; presets `creative_ae9_dsp.c:3693` |
| Mic EQ | `0x95/0x13` on + `0x14…0x1b` gains | AE-9 `creative_ae9_dsp.c:3682-3689`; **not in ZxR** |
| Mic monitor | `0x37/0x08`, `0x37/0x10` (0 = mix, 1.0 = off) | `creative_zxr_seq.c:529-549` |
| ADC capture volume | HDA amp + `0x37/0x01/0x02/0x03` | `creative_zxr_seq.c:888-901` |

So our `0x96/0x95/0x80/0x8f/0x37` commands match Windows' observed messages
for the features we implement. The uncovered DSP blocks are exactly the gaps:
`0x96/0x1e` (sub gain), `0x95/0x13/0x14…` (mic EQ), speaker EQ enable/curve,
polarity/centre, and a monitor level.

### 6.2 The APO effect-node inventory

`CTHRFX64.dll` registers an APO container with these `EFXNODE_*` classes
(strings in `.rdata`): `PASSTHRU`, `SWAP`, `CRYSTALIZER`, `BASSBOOST`, `BASSMGT`,
`EQ`, `CMSS1`, `CMSS3`, `REVERB`, `PITCHSHIFT`, `SVM`, `TESTMIX`,
`STEREO_SURROUND_FIXED`, `THX_CRYSTALIZER`, `THX_GRAPHICEQ`, `THX_BASSMGMT`,
`THX_SPEAKEREQ`, `THX_SPEAKER_CALIBRATOR`, `THX_CALIBRATOR`, `THX_LIMITER`,
`THX_BANDSPLIT`, `THX_BANDCOMBINE`, `THX_MATRIXENCODER`, `THX_MICBEAM`,
`THX_MICBEAMPLUS`, `THX_NOISEREDUCTION`, `THX_PARAMETRICEQ`, `THX_SCOUT_*`
(GRAPHICEQ/REVERB/CMSS3D), `THX_GAMEEQ`, `THX_SVM`, `THX_TESTMIX`,
`THX_PASSTHRU`, `ENCODER_DDLIVE`, `ENCODER_DTS`. The C++ classes
(`CGraphicEQEfxMod`, `CCrystalizer`, `CSpeakerEQEfxMod`, `CCalibratorEfxMod`,
`CBandSplitEfxMod`, `CBandCombineEfxMod`, `CMatrixEncoderEfxMod`, `CLimiterEfxMod`)
are the software implementations used for host-based products; the hardware
APOINFO tables (`APOINFO_HW_THX2_APOLLO_8`, `APOINFO_HW_MALCOLM`,
`APOINFO_HW_THX2_APOLLO_18/28`, …) select per board. On the ZxR the DSP runs
the graph; our Linux captures are the proof of the audible result. **[E]/[D]**

The proprietary APO effect type enum exposed to the CP is
`CTPROPRIETARYAPOOUTPUTEFFECTTYPE`: `PASSTHRU=0, SWAP=1, CRYSTALIZER=2, CMSS1=3,
CMSS3=4, REVERB=5, BASSMGT=6, BASSBOOST=7, EQ=8, THXSPKCAL=9, TESTMIX=10, SVM=11,
PITCHSHIFT=12, THX_PASSTHRU=13, THX_TESTMIX=14, THX_MATRIXENCODER=15,
THX_CMSS3D=16, THX_SPEAKEREQ=17, THX_CRYSTALIZER=18, THX_GRAPHICEQ=19,
THX_LIMITER=20, THX_BASSMGMT=21, THX_BANDSPLIT=22, THX_BANDCOMBINE=23,
THX_CALIBRATOR=24`. This is the closest thing to an “APO property block”
taxonomy; the values themselves are the ISoundCore params above.

### 6.3 The `.hda` files are catalogs — negative result

`ctHda.ini` lines 14-18 run `AddMCat.exe CTHRFX64.hda` / `CTHMLX64.hda`.
`AddMCat.exe` imports `CryptCATAdminAddCatalog` (not any effect/DSP API).
`openssl asn1parse` shows `pkcs7-signedData` with `SPC_INDIVIDUAL_SP_KEY_PURPOSE`
(1.3.6.1.4.1.311.12.2.1) — the same shape as `cthda.cat`. They carry the
signed file hashes for the APO DLLs, not DSP parameter tables. **Do not mine
them for effect data.** **[E]**

### 6.4 Effects Linux only emulates in software (or not at all)

* **DDL / DTS Connect** — Windows: software encoder COM packs fed by a 6-ch
  What U Hear (agent 07); Linux: PipeWire/ffmpeg encode to PCM 5, 2.0 only.
* **Scout Mode** — no dedicated DSP mode; both Windows and Linux encode it as
  a fixed EQ + Smart Volume curve. Not “emulation”, just the same composition.
* **Speaker EQ / speaker type** — not implemented (DSP bypassed).
* **Mic EQ** — not implemented on ZxR.
* **Subwoofer gain** — not implemented.
* **Polarity invert / centre position** — not implemented.
* **High-power amp, ANC, Bluetooth, battery, LED, jack retask** — not ZxR.
* **EAX/ALchemy** — host-side reverb for DirectSound3D; not a card effect.

---

## 7. Hidden / advanced options and product gating

These are in the binary but are not in the ZxR manual. They matter because a
blind “parity” implementation would add controls the hardware does not have.

| Option | Evidence | ZxR? | Recommendation |
| --- | --- | --- | --- |
| High Power Amplifier (50 W+50 W, 4 Ω passive speakers, upgraded adapter) | BAML `Enable High Power Amplifier`, text at 437,309/437,382; `eParamProcessingControl_HighPowerAmplifier`; `HPAMP_SHDNPin` only for `11020023/24/25/27`, **not `11020033`** | **No** | Do not add; likely belongs to another product (X7-class). |
| SPDIF-In Direct / SPDIF-Out Direct | BAML checkboxes + info text 436,552/436,706/436,942; params 9/10 | **Unlikely**; manual’s Advanced page only has “play stereo mix to digital output”; ZxR INF marks S/PDIF pins 0x0c/0x0e “no physical connection” | Treat as gated; our optical in/out already works bit-perfect. |
| iPhone / Phone headset modes | enums `etHeadphoneExMode` Normal/Iphone/Phone; BAML options | **No** on ZxR (dedicated jacks, no 4-pole detect) | Do not add. |
| Jack retask “Configure Headphones/Microphone Jack as…” | BAML `lblAdvHpMicSwitch`; `LineMic1Config/2`; INF has four `0xFFFFFFFF` mux pins for ZxR | **No** (no analog mux) | Do not add. |
| ANC / Incoming-call NR | `eFeature_Effects_LineNoiseReduction = 0x10001000`, `ANC = 0x10002000`; BAML `Active Noise Cancellation`, `Incoming Call NR` | **No** (USB headset products) | Do not add. |
| Bluetooth auto-connect, battery, Xena2, LED, siren | ISoundCore feature flags 0x70000001+; BAML | **No** | Do not add. |
| 7.1 / Side pair / Pseudo-7.1 | enums `eLineOutConfig_MultiChannel_Pseudo71`, 7.1 strings; `Speaker_EQ`/pseudo config | **No** (ZxR 5.1 max; manual) | Do not add. |
| THX TruStudio Pro / EAX / Karaoke / pitch shift | BAML pages, enums, `THXMasterControl` registry values | **No** on ZxR (SBX instead) | Do not add; product-gated. |
| Hardware profile (THX) | `HWProfilePage`, `AdvSaveHWProfileTHX` | **No** | Do not add. |
| Speaker EQ “Fine-tuned for” | BAML `cboxSpeakerEQ`, `ApolloEightSpeakerType` = Headphones/BuiltIn/External; driver `SpeakerEQ_Enable` | **Likely yes** (Apollo8 family) but unproven | Verify by enabling 0x96/0x1f with a curve; then expose. |
| Mic EQ 8-band | BAML `MicEQDialog`, `sldrMicEQ1..8`; XML presets | **Likely yes** (ACM mic + DSP 0x95/0x13/0x14) but unproven | Test a DSP write; expose if audible. |
| Subwoofer gain | BAML checkbox `ckboxSpkSwfBoost`/`Subwoofer Gain`; `SubwooferBoost` param; AE-9 DSP 0x96/0x1e | **Likely yes** (Bass Management on ZxR) | Add control+0x1e after a hardware test. |
| Speaker polarity invert / centre position | BAML `speakerpolaritytestpage`, `Front Center Channel Position`; params 9–16 | **Likely yes** (page is in the generic app) but no DSP request observed | Needs a capture; do not invent a request. |
| Retain high gain | BAML `ckboxRetainHpHighGain`; `RetainHeadphoneLoadSetting` (string `RetainHPLoadSetting`) | **Yes** (manual) | Add a persist flag; Linux currently always resets low. |
| Mic monitor level | BAML `sldrMicMonitoring` | **Yes** (manual’s Mixer “Monitoring”) | Add a level control (0x37 requests take a float). |
| Mic type Vocal/Instrument | BAML `Vocal Mic`/`Instrument Mic`; `MicrophoneConfigType` | **Unclear**; shared/multipurpose jack is for other boards | Test on ZxR; likely no. |
| Dual-headphone / line-out config (`StereoDualHP`) | `etLineOutConfig` = MultiChannel / **StereoDualHP** / Pseudo71; `LineOutConfig` param 0 | **Unclear**; ZxR has two ACM headphone jacks (6.3/3.5 mm) and two codec HP pins (0x0f rear, 0x10 ACM), but the manual only documents Speakers/Headphones | Verify whether Windows exposes a dual-HP mode; do not add before a test. |
| Headphone-jack auto-mute / “OptimizeHP” | `HeadphoneJack_MuteSpeaker` (6), `HeadphoneJack_OptimizeHP` (7); INF `HeadphoneAlwaysDual=1` (meaning not decoded) | **Unclear**; ZxR has no jack-driven analog mux (agent 02) and the manual uses manual Output Select | Likely informational; do not add an auto-switch without jack-sense evidence. |
| Beam “MicDistance/WedgeAngle/SourceAngle” | `VIP_MicArray` params; ACM beamforming mic (manual) | **Partly yes** (Focus wedge) | Expose the existing Focus width; distance/source-angle only after a probe. |

The **ACM itself is not detected** by the panel; there is no “ACM present”
state. The 600 Ω control is a relay (`HPLoad_SelPin` GPIO 1), not a gain stage.
The two ACM mic jacks’ “6.3 mm takes priority” is in the ACM hardware/manual,
not a driver control.

---

## 8. Startup, Direct Mode and profile switching

### 8.1 What the panel does at launch (from strings/method names)

1. Enumerates the audio endpoint(s) and binds the active playback endpoint:
   `Get New Endpoint ID`, `Same Endpoints`, `Force Init Device`,
   `Initialize New Device`, `HandleAudLibDeviceNotifyCallback`,
   `Active playback endpoint changed to …`, `Default Device Changed`,
   `Device Added/Removed`.
2. Calls ISoundCore `BindHardware`, `EnumContexts/SetContext` (Standard by
   default), `EnumFeatures` (`MalFeatureList`, `MalPlaybackFeatureList`,
   …), `GetFeatureInfo`/`GetParamInfo` to build the pages. Missing features
   are simply not shown (this is the product gate for THX/EAX/Karaoke/…).
3. Reads user settings from HKCU `SOFTWARE\Creative Tech\…\Settings\<page>`
   (page names are in `SBZ.exe` #US: `THXTruStudioPro, MicLineIn, ScoutMode,
   SpeakerHeadphone, Cinematic, Mixer, Equalizer, Karaoke, JackSetup, EAXReverb,
   AdvanceFeatures, SBUpgradePage, SBGamingPage, Profile`), plus the last
   profile.
4. Reads factory defaults/current state through `CtHdaMgr` (registry
   `Software\Creative Tech\CtHdaCtl\Defaults\VEN_…&DEV_…&SUBSYS_…` and the
   per-device `CtHdaCtl\<subsys>` key) and the `SoundCorePresets`/
   `SoundCoreFeatDefSettings` blobs. `restoreEnabled_Default` and
   `HardwareId` are among the values.
5. Captures/restores the **Windows endpoint format**: `MAOERestoreSpeakerConfig`,
   `MAOELastSpeakerConfig`, `MAOELastSpeakerSamplesPerSec`,
   `MAOELastSpeakerBitsPerSample`, `RestoreSpeakerConfig`,
   `RestoreWUHFormat`, `LastWUH*`. So Windows may change the endpoint to 6 ch
   when the user picks 5.1 and back to 2 ch when the speaker config changes —
   the same coupling SBC/PipeWire profiles implement.
6. Starts the tray, registers callbacks and the Scout hotkeys; writes the
   `HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Run` value unless
   `DoNotRunAtStartup`; `DoNotRunAtSystemTrayWhenClose` controls close-to-tray;
   auto-update `CheckSoftwareUpdate`/`LastAutoUpdate`.
7. On `Default Device Changed`/`Device Added/Removed` it re-binds and re-reads;
   “Force Init Device” resets the device state.

**Linux comparison:** driver state is not persistent across a fresh boot except
ALSA's saved state; SBC stores its profile/UI state in
`~/.config/sbae9-sbc/`, has an XDG autostart, and `restore_on_start` is false by
default (`config.py:60-61`). The driver does not auto-change the PipeWire
profile when the Speaker Config changes; SBC does it deliberately.
There is no Linux equivalent of the Windows “last endpoint format” restore,
which is fine because Linux negotiates formats per stream, but it explains why
Windows “remembers” speaker config/sample rate and a fresh Linux boot may not.

### 8.2 Direct Mode

* Windows: `DirectMode`/`StereoDirectMode` are DSP/processing parameters
  (agent 07: 214/215), not a KS pin. Direct Out is a separate endpoint with no
  APO in the INF; Direct Mode bypasses the DSP (SBX, EQ, DDL/DTS, listen).
  When Direct is on, the effects/speaker/EQ pages are disabled and the CP
  shows a hint; the settings remain stored.
* Windows “Stereo Direct” is a speaker configuration (192 kHz stereo) and
  excludes the same feature list (manual). Its mask is `0x08003003` (agent 07).
* Linux: `Output Select` = Headphones / Speakers / Direct Stereo plus
  `Direct Output` (HP/RCA) while Direct; the DSP path is bypassed in Direct and
  the driver mutes/restores pins. SBC shows the same “Direct Mode off needed”
  banners and does not clear stored effect values. **This is the behaviour to
  match; it already does.** The only difference is Windows’ separate
  SPDIF-In/Out Direct checkboxes (gated, §7) and the retain-high-gain flag.

### 8.3 Profile switch

Windows loads a profile through `eParamEffectsProfile_ProfileLoad`, then
`SetParamValue` for each saved effect; the Linux driver’s Windows captures
show the order **output mute → speaker config → speaker block → effect
on/offs → values → EQ → unmute** (comments at `creative_ae9_fx.c:29-35` and
`creative_zxr_seq.c:631`). The ZxR driver does the same batch (“SBX on”
writes before unmute). Profiles do not change Output/Direct/HP gain/speaker
config in the shipped XMLs. Windows marks the profile dirty and autosaves
(`IsDirty`, `IsAutoSave`); SBC has no autosave, only explicit Save.

---

## 9. Ranked gaps (SBC / AudioMon / driver)

P0 = highest impact (audible now, or cheap and high-confidence); P1 = clear
parity, modest risk; P2 = UI/polish or needs a hardware probe. “Class” is
UI-only, driver-only, both, or verify (do not implement yet); an item whose
Class contains “verify” must be tested before implementation, whatever its P.

| P | # | Gap | Class | Evidence | Recommendation / files |
| --- | --- | --- | --- | --- | --- |
| P1 | 1 | Windows mic defaults +3 dB capture / +30 dB boost; Linux +9/+10 | driver | `CtHdaC64` XML `mic1topo`; INF `VolumeSettings`; `creative_zxr_core.c:39,44-45,1611-1615` | Decide safety vs parity; at minimum document. If matching, set capture 0x5d (+3) and boost 3 at probe; keep the low-volume warning. |
| P0 | 2 | Speaker EQ / “Fine-tuned for” never enabled; base sound differs from Windows | driver | BAML `cboxSpeakerEQ`, `ApolloEightSpeakerType`; `SpeakerEQ_Enable`; `0x96/0x1f=0` at `creative_zxr_seq.c:1112,1197` | Probe `0x96/0x1f=1` + a known curve; if the ZxR firmware has the images, add a `Speaker EQ` enum and per-type curves. |
| P0 | 3 | CrystalVoice levels missing in SBC | UI | Driver controls `Noise Reduction Capture Volume`, `Mic Smart Volume Capture Volume`, `Voice Focus Capture Volume` (`creative_zxr_infx.c:311-321`); SBC `VoiceClarity` only switches (`pages.py:2350-2530`) | Add three sliders; wire to the existing controls. Also fix Focus width label (wedge angle). |
| P1 | 4 | Subwoofer gain (Bass Management) unsupported | driver+UI | BAML `Subwoofer Gain` checkbox; `BassManagement_SubwooferBoost`; AE-9 `0x96/0x1e`; ZxR `creative_zxr_outfx.c` has no 0x1e | Add `Bass Redirect Sub Boost Switch` + `0x96/0x1e` after a ZxR test; expose in `SpeakerSetup` next to the sub-boost checkbox already coded (`pages.py:2256-2265`). |
| P1 | 5 | Full-Range Front/Rear controls exist but SBC doesn't show them | UI | `creative_zxr_outfx.c:135-136`; no SBC use of the names | Add two switches to `SpeakerSetup`; they are DSP-only (Direct off). |
| P1 | 6 | Mic EQ 8-band / presets absent on ZxR | driver+UI | BAML `MicEQDialog`, `sldrMicEQ1..8`; XML MicEQ; AE-9 `cv_miceq`; no ZxR control | Test `0x95/0x13` + 8 gains on ZxR; add if audible. |
| P2 | 7 | Polarity invert / centre-channel position unsupported | driver+UI | BAML `speakerpolaritytestpage`, `Invert speaker polarity`, `Front Center Channel Position`; `SpeakerCalibrator_*_Invert` | Capture the Windows DSP writes for invert/centre first; add controls only with a proven request. |
| P1 | 8 | Mic monitoring level missing | driver+UI | BAML `sldrMicMonitoring`; Linux `Mic Monitor Playback Switch` boolean only (`creative_zxr_core.c:1156`) | Test a float monitor gain on `0x37/0x08,0x10`; expose a level next to Listen. |
| P2 | 9 | “Retain high gain” not implemented | driver+UI | BAML `Always set to high gain…`; `RetainHeadphoneLoadSetting` (string `RetainHPLoadSetting`); Linux resets low on output change | Add a boolean control/`retain` flag; honour on output switch/resume. |
| P2 | 10 | Windows stock profiles + export/import/avatar/categories missing | UI | `Profile/*.xml`; `etProfile*`; `ExportToDeviceDialog`; SBC `profiles.py:70-86` | Ship the five XML profiles as built-ins; add export/import (JSON/XML) and avatars later. |
| P2 | 11 | Scout hotkeys missing | UI | BAML `HotKeyDialog`, manual “configure hotkeys”; SBC only CLI | Add global shortcuts for Scout on/off (and maybe SBX/Output), matching Windows defaults. |
| P1 | 12 | DDL/DTS 5.1 / Neo:PC / DRC / ProLogic missing | userspace+driver | Manual Cinematic; agent 07 (encoders are software, fed by 6-ch WUH); SBC encoder page | Known: WUH is 2 ch; either add 6-ch WUH (driver) or document 2.0; add no Neo:PC/DRC without a Creative encoder. |
| P2 | 13 | Endpoint `FullRangeSpeaker=0x8` vs Linux full-range 1/1 | driver | INF 972-973; agent 02 A2 | Align the ZxR default with Windows unless intentionally different; this is a default/audible difference. |
| P2 | 14 | Master default −36 dB vs Windows −3.3 dB; no master mute | driver+UI | `SoundCoreFeatDefSettings` lineout; `ZXR_VOLUME_DEFAULT` | Keep the safety default or match Windows on first install; add mute via endpoint/PipeWire (no ALSA master switch exists). |
| P2 | 15 | Wording: “Low (0 dB)/600 Ohm” vs “Normal Gain (32/300 ohm)/High Gain (600 ohm)”; VoiceFX names; distance units | UI | `card.py`/`zxr.py`; BAML 505,123/505,327; XML presets | Cosmetic; low risk. |
| P2 | 16 | Speaker config lacks Side/Rear and optional-speaker semantics; no centre position | UI+verify | BAML `Optional Speakers` / `Side/Rear L/R`; `SpeakerPseudoConfigAttrib` | ZxR has rear jacks; side likely gated. Add only if the ZxR hardware/curves support it. |

**Positive parity results (do not “fix”):** EQ curves (exact), VoiceFX values
(to rounding), Scout composition, 220 µs calibration base, Direct/Stereo Direct
routing, optical mirror/stereo-mix behaviour, headphone 600 Ω relay semantics.

**AudioMon:** AudioMon is a meter/monitor, not a control panel, so it has no
Windows control to match. It already maps the ZxR's six taps (output, optical
out, What U Hear, mic, optical in, DBpro RCA in) and watches `Output Select`
(`audiomon/monitor.py:104-129`, `driverstate.py:40-42,234`). The only things to
keep in sync if the driver grows controls are (a) the `Output Select` value
names (Headphones / Speakers / Direct Stereo) and (b) the mic-monitor state, if
a monitor level is added. One small inconsistency, unrelated to Windows: SBC
sets `"encoder": True` for the ZxR (`sbcommand/zxr.py:38`) while AudioMon sets
`"encoder": False` (`audiomon/zxr.py:49`); both are right for their own UI
(SBC has an Encoder page; AudioMon doesn't meter an encoder), but the flags
should be documented or renamed before another model reads them.

---

## 10. Evidence index and reproduction

### 10.1 Binary facts

| Item | Value |
| --- | --- |
| `SBZ.exe` | PE32 managed, mscoree, assembly `SBZ`, version string `SBZ, Version=2.15.4.0` in BAML; 877,056 B; timestamp 2014-11-24 |
| `SBTRed.dll` | managed, one resource `SBTRed.g.resources`, 3,813,888 B, contents are skin PNGs only |
| `SBZ.resources.dll` (en-US) | 1,089,536 B; `SBZ.g.en-US.resources` 1,072,146 B; 88 resources; names table at 528, names at 884 (reproducible) |
| `Interop.CtSndCr.dll` | managed interop; `ISoundCore` + all `_etParam*` enums; 45,056 B |
| `CtHdaC64.DLL` | 601,600 B (2014), 2020 build 4d12c738…; XML `SoundCorePresets` at 0x3670, `SoundCoreFeatDefSettings` at 0xDFC0 (2014)/0xE160 (2020); registry root at 0xDE30/0xDEE0 |
| `CTHRFX64.dll` | 2,353,432 B; APO container; `DeviceIoControl` calls use `0x002f0003` (KS property) and `0x002d1400`/`0x2d0c10`/`0x00407480` |
| `ctHda.sys` | 1,065,728 B; interface GUID `{c37acb87-d563-4aa0-b761-996e7864af79}`; IOCTL `0x77774000`; `0x4000a600` sub 5 = raw HDA verb |
| `.hda` | PKCS#7 SignedData, catalog class; AddMCat imports `CryptCATAdminAddCatalog` |

### 10.2 Key strings (quotes are short)

From `SBZ.g.en-US.resources` (offsets are into the extracted blob):

```
505123  Normal Gain (32/300 ohm headphones)
505327  High Gain (600 ohm headphones)
505595  Note: Setting to high gain may damage your headphones if their impedance does not match the specified level of 600 ohms.
505909  Always set to high gain when in headphones configuration
436552  Direct Mode gives you audio in its purest form, directly from the source.
436706  SPDIF-In Direct allows bit-to-bit input stream of up to 24-bit 96kHz signals without processing. When turned on, other audio input sources will be disabled.
436942  SPDIF-Out Direct allows bit-to-bit streaming of up to 24-bit 96kHz PCM data signals without processing.
437309  Enable High Power Amplifier
437382  This option increases the amplifier output power up to 50W + 50W (max, for 4 ohm passive speakers only) a...
437130  Speaker calibration allows you to adjust volume levels of individual speakers in a multi-channel setup...
489596  Front Center Channel Position:
511499  Invert speaker polarity
506226  Fine-tuned for
412825  Subwoofer Gain
434055  Start {0} when Windows starts
```

Driver defaults (`CtHdaC64.DLL` XML, 2014 offset 0xDFC0):

```
lineouttopo   Volume Level = -3.3 dB, Mute = 0
digitalouttopo Volume Level = 0.0 dB, Mute = 0
mic1topo      Volume Level = 3.0 dB, MicBoost Level = 30.0
mic2topo      Volume Level = 3.0 dB, MicBoost Level = 30.0
Karaoke / lineouttopo  Treble Level = 3 (instead of Volume Level)
```

Profile names/paths (`SBZ.exe` #US): `SOFTWARE\Creative Tech\`,
`Settings\`, `SOFTWARE\Microsoft\Windows\CurrentVersion\Run`,
`DoNotRunAtStartup`, `DoNotRunAtSystemTrayWhenClose`, `Profile`,
`SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\`,
`MAOERestoreSpeakerConfig`, `MAOELastSpeakerConfig`,
`MAOELastSpeakerSamplesPerSec`, `RestoreSpeakerConfig`, `RestoreWUHFormat`.

`ctHda.sys` wide strings (registry value names and parameter names; the
`DriverSettings`/`CodecConfig` ones live in the device key, `CalibDelay` in
`CtHdaCtl`): `SpeakerConfigAttrib`, `SpeakerPseudoConfigAttrib`,
`SupportedMultiplexInputs/Outputs`, `SupportDriveBay`,
`MultichannelBasicRatesOnly`, `PcHMicGain`, `PcHNMicGain`, `LineMic1Config`,
`LineMic2Config`, `LineMic1Monitor`, `LineMic2Monitor`, `SpdifOutSource`,
`MultiplexInput`, `MultiplexOutput`, `VIPSource`, `THXMasterControl`,
`VIPMasterControl`, `SCOUT Mode Master OnOff`, `SpeakerMode`, `HeadphoneMuteSpeaker`,
`HeadphoneAlwaysDual`, `HPLoad_SelPin`, `PortA10KOhmLoad`, `PortD10KOhmLoad`,
`DirectOut`, `CalibDelay`, `DspLoaded`, `DspImage`, `LoadImage`,
`DSPRecoveryCount`, `UseI2SDAC`, `UseSPDIFDAC`, `EnableSpdif2Out`,
`SPDIFDAC_Stereo192K`, `DefaultGpioAssignment/InOut/Data`, `HDB\%08X`.

`CtHdaC64.DLL` registry root: `Software\Creative Tech\CtHdaCtl\`, then
`Defaults\VEN_%04X&DEV_%04X&SUBSYS_%8X`, then feature blocks `GraphicEQ`,
`SpeakerEQ`, `SpeakerEQ_Enable`, `SpeakerEQ_XBassFreq`,
`SpeakerEQ_XBassStrength`, `SpeakerEQ_ByPassGain`, `MicEQ`, `VoiceFX`,
`MicReverb`, `NoHardware`, `PrivateEfxXBass`, `EncoderDTSInteractive`,
`EncoderDDLive`, `DecoderDolbyTrueHD`, `DecoderDTS`, `DecoderDolbyDigital`,
`EfxPitchShift`, `EfxReverb`, `EfxVIP_*`, `EfxSpeakerCalibrator`, plus
`SoundCorePresets`/`SoundCoreFeatDefSettings` blobs.

### 10.3 Enums that define the UI (selected values)

```
etModuleCommandPlay: CMSS3DEnable=0, CMSS3DImmersion=1, DialogPlus=2/3,
  SVM=4/5/6, Crystalizer=7/8, GraphicEQ=9, preamp=10, bands=11..20,
  BassMgt=21/22, XBass=23/24/25, GraphicEQPreset=255
etModuleCommandVIP: AEC=0..3, NoiseRed=4/5, MicBeamPlus=6..9,
  VoiceFX=10..18, SVM=44/45, VoiceFXPreset=255
etParamProcessingControl: SpeakerConfig=0, Physical=1, Size=2, Enum=3,
  VIPSource=4, MasterSampleRate=5, EnumVIP=6, DirectMode=7,
  StereoDirectMode=8, SPDIFInPassThrough=9, SPDIFOutPassThrough=10,
  HighPowerAmplifier=11
etParamMalcolmDeviceControl: LineOutConfig=0, LineMic1=1, LineMic2=2,
  SpdifOutSource=3, SPDIFInStatus=4, BitMatchedRecord=5,
  HeadphoneJack_MuteSpeaker=6, OptimizeHP=7, JackInfo=8, JackStatus=9,
  DeviceConfiguration=10, MultiplexInputs=12, MultiplexInput=13,
  MultiplexOutputs=14, MultiplexOutput=15, HeadphoneLoadSelect=16,
  RetainHeadphoneLoadSetting=17, EnumAssociatedDevices=18
etParamEfxMasterControl: THX=2, VIP=5, SCOUT=6, SBX=7
etParamEffectsProfile: Num=0, Info=1, Save=2, Load=3, Active=4, Detail=5,
  Avatar=7, Restore=8, LoadComplete=9
THX_DynamX_SVM_MODE: Normal=0, Loud=1, Night=2
Mode_DolbyDigital_DynamicRange: Full=1, Normal=2, Night=3
Mode_DolbyDigital_DolbyPrologic: Off=0, On=1, Auto=2
etEnumHeadphoneLoadSelect: 300Ohms=0, 600Ohms=1
etHeadphoneExMode: Normal=0, Iphone=1, Phone=2, NeedExpansion=15
etLineOutConfig: MultiChannel=0, StereoDualHP=1, MultiChannel_Pseudo71=2
ctSurroundType: CMSS3D=1, SimpleSurround=2
```

### 10.4 How to reproduce

Helper scripts written for this report (all under
`/home/darknik/work/zxr-v2-win/extract/agent5/`):

```
dotnet_dump.py      # types/methods of a managed assembly (dnfile)
dotnet_enums.py     # enum field constants -> integer values
extract_net_res.py  # extract embedded .resources blobs from SBZ.resources.dll
res_dump.py         # parse ResourceReader .resources -> name/value strings
cthdac_ioctl.py     # static decode of CtHdaC64's interface GUID + IOCTL
```

Reproduction:

```bash
cd /home/darknik/work/zxr-v2-win/extract/agent5
CP="/home/darknik/work/zxr-v2-win/cd/Audio/program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel"
python3 dotnet_enums.py "$CP/SBZ.exe" > sbz_enums.txt
python3 extract_net_res.py "$CP/en-US/SBZ.resources.dll" .
python3 res_dump.py SBZ.g.en-US.resources > sbz_res_en.txt
python3 cthdac_ioctl.py "$CP/../Program/Driver/AMD64/CtHdaC64.DLL"
# preset/default XML:
python3 - <<'PY'
d=open('.../CtHdaC64.DLL','rb').read()
for tag in (b'<SoundCorePresets>', b'<SoundCoreFeatDefSettings>'):
    i=d.find(tag); j=d.find(b'</'+tag[1:], i); print(i,j)
PY
```

The BAML strings were extracted with a small regex pass over
`SBZ.g.en-US.resources`; offsets in §10.2 are byte offsets in that blob. The
`.resources` name table is at offset 528 (88 int32 offsets) and the names start
at 884 (7-bit length + UTF-16LE) — enough to reproduce without the script.

### 10.5 Uncertainty

* Which product ID is the ZxR (`Apollo8/18/28`) is not proven; the ZxR is in
  the Apollo8 family but the exact mapping is from the naming and the model
  table, not a decoded selector.
* Speaker EQ (“Fine-tuned for”), Mic EQ, polarity invert, centre position and
  sub gain are all present in the **generic** app/driver but not proven on the
  ZxR hardware. They need a DSP write/read test before implementation.
* The exact encoding of `SetParamValue` into IOCTL `0x77774000` is not fully
  resolved; agent 03’s blob decoder and the DSP messages in §6.1 are the two
  confirmed ends. The middle (param ID → DSP request) is known from Linux
  captures, not from a Windows disassembly.
* Windows ranges for some sliders (EQ limits, speaker max distance, mic EQ
  centre/width) come from the driver’s `GetParamInfo` at runtime and are not in
  the static files; only the Linux/upstream ranges are stated above.
* The 2020 driver package ships no control panel; a newer Sound Blaster
  Command panel (not in our sources) could change the UI. The driver's
  `SoundCorePresets`/defaults and the IOCTL/GUID are identical in the 2020
  build, so the control path and data are stable; the UI inventory is
  2014-CD-specific.
