# 10 — Install/update/boot model (Windows → Linux)

Owner: install-model analyst (agent 10). Read-only analysis: no mixer
control, module load/unload, audio playback or repository change was made
for this report. Only this file was written.

## Evidence key

| Key | Path |
|---|---|
| **W20** (primary per `00-primary-source.md`) | `/home/darknik/work/zxr-v2-win/release/SBZxRDriverInstaller_x/pf/Creative/Sound Blaster Z Series Driver/SBZZxRDriver/` — driver **6.0.102.0074**, DriverVer 10/30/2020 |
| **W14** (secondary; the CD named in the mission) | `/home/darknik/work/zxr-v2-win/cd/Audio/` — driver **6.0.102.0032**, DriverVer 11/17/2014 |
| **L** | `/home/darknik/work/zxr-final` (branch `zxr-v2`) |
| **MSI** | `Audio/Sound Blaster ZxR.msi` on W14; streams extracted with `7z x` |
| **Live** | Fedora 44, kernel 7.3.6-200, ZxR at `0000:2c:00.0` (`1102:0012/1102:0033`), AE-9 at `0000:30:00.0` (`1102:0010/1102:0071`) |

The 2020 package is **driver-only** (Inno Setup 5.5.7). The 2014 CD is the
full product (InstallShield MSI + control panel + extras). The driver
install path is the same in both; version and catalog deltas are called out
where they matter. Line numbers below are exact for the 2020 tree unless
marked W14.

---

## 0. Executive summary

1. **Windows uses two kernel drivers plus a user-mode service**, not one
   codec driver: `cthdb.sys` is a *lower filter* on Microsoft `hdaudbus`,
   `cthda.sys` is the function driver on the HDAUDIO codec, and
   `CtHdaSvc.exe` is an auto-start Win32 service that waits for audio
   endpoints and syncs speaker calibration. Linux has one driver bound to
   the PCI function (`snd-hda-codec-creative`).
2. **Windows installs the INF, then the service, then waits and reboots**
   (`ctHda.ini` `[Install.Post]`: `CtHdaSvc.Exe -i`, `Wait,10,second`,
   reboot). The INF install itself only creates the kernel services
   (`cthda`, `cthdb` demand-start) and the user service (auto-start).
3. **Firmware is part of the driver, not a separate updater.** `cthda.sys`
   owns `DspImage`/`DspLoaded`/`DSPVersion`; replacing the driver and
   rebooting is the firmware update. There is no `ctefx.bin`-style
   userspace firmware file in the Windows package.
4. **Our DKMS installer installs only the module, tools and
   `modules-load.d`.** It does **not** install the udev override,
   `modprobe.d` fallback, dracut omit, PipeWire rule/profile, or firmware.
   `docs/INSTALL-FROM-SOURCE.md` still tells the user to copy those by hand
   (lines 112–117, 156–157). A DKMS-only install can therefore boot with
   `snd_hda_intel` owning the card.
5. **The experimental ZxR has no persistent install recipe in the repo.**
   The repo only has the one-shot initramfs addon and `zxr_acm=<BDF>`
   cmdline (`docs/ZXR.md` 751–769). The live machine works because of two
   **local, uncommitted** files: `/etc/modprobe.d/ae0-zxr-override.conf`
   (`zxr=0000:2c:00.0`) and `/etc/udev/rules.d/00-zxr-override.rules`
   (driver_override + `drivers_probe`). Those are the model to upstream.
6. **The biggest Linux race is the same one Windows solves with retries:**
   the card appears only after a slow bring-up (firmware + DSP + routes),
   while udev, `alsa-state` and PipeWire act on "card" events. Windows
   tolerates late endpoints (`CtHdaSvc` polls); Linux registers the card
   only when ready (good) but has no wait/order for state/profile users.
7. **Uninstall is the mirror of install, not done:** `dkms-install.sh
   --remove` removes DKMS, tools and `modules-load.d` only. It leaves
   udev/modprobe/dracut/PipeWire files pointing at a missing driver, and it
   only deletes the hand copy in `extra/`, not `updates/` (line 185).
8. **Firmware source/path mismatch:** the ZxR driver requests
   `/lib/firmware/ctefx.bin` (`creative_zxr_dsp.c:4`) — the in-tree CA0132
   image; on this machine 655436 bytes, SHA-256 `dcf71cab…`.
   `ae9-get-firmware` installs the AE-9's
   `creative-ae9/ctefx-desktop.bin` (655436 bytes, SHA-256 `90ba1de2…`).
   Same size class, **different image**: the ZxR needs `ctefx.bin`; do not
   alias the AE-9 image.

---

## 1. Windows install model

### 1.1 Package generations

| Item | W14 (CD) | W20 (primary) |
|---|---|---|
| Outer installer | `Audio/setup.exe` (InstallShield) → MSI | `SBZxRDriverInstaller.exe` (Inno 5.5.7) |
| Driver package | `Audio/program files/.../Program/Driver/` | `.../SBZZxRDriver/Driver/` |
| Driver INF | `ctHda.inf`, DriverVer **11/17/2014, 6.0.102.0032** | `ctHda.inf`, DriverVer **10/30/2020, 6.0.102.0074** |
| Catalogs | `cthda.cat` (x86), `cthda64.cat` (x64) | `cthda.cat` (base), `cthda32.cat`, `cthda64.cat` |
| Product software | MSI 1.00.28 + control panel + DDL/DTS/ALchemy extras | none (driver only) |
| Silent install | `install.bat` → `setup.exe /s /W /L:ENG` | same `install.bat` |
| Uninstall | `uninstall.bat` → `setup.exe /u` | same |

W20 `Driver/ctHda.inf`:

```
14: CatalogFile=cthda.cat
15: CatalogFile.NTX86=cthda32.cat
16: CatalogFile.NTAMD64=cthda64.cat
17: DriverVer=10/30/2020, 6.0.102.0074
```

W14 `ctHda.inf` had only `CatalogFile.NTX86=cthda.cat` /
`CatalogFile.NTAMD64=cthda64.cat` (lines 14–15) and
`DriverVer=11/17/2014, 6.0.102.0032` (line 16). W20 also adds
`SUBSYS_0028` (Z SE) and explicit `.NTX86`/`.NTAMD64` model decorations;
the **ZxR pin configuration is byte-for-byte identical** (checked by diff;
see `00-primary-source.md`).

### 1.2 Device/driver stack (what "the driver" means on Windows)

Text view of the binding model:

```
PCI 1102:0012 (CA0132 controller, subsystem e.g. 1102:0033)
 ├─ Microsoft hdaudbus  (function driver on the PCI function)
 │    └─ LOWER FILTER: cthdb.sys  ("HDABusFilter")
 │         - demand-start kernel service, INF AddService=cthdb
 │         - the INF's [SetupCodec.AddReg] writes CodecType_<ssid> to
 │           HKLM\SYSTEM\CurrentControlSet\Control\CtHdb; cthdb reads it
 │           (strings: F_InitCodec, CodecType_%08X, Control\CtHdb)
 │
 └─ HDAUDIO codec FUNC_01 VEN_1102 DEV_0011 SUBSYS_11020033
      └─ cthda.sys   ("SoundCore3D")
           - demand-start kernel service
           - owns DSP firmware, pins/GPIO, APO/endpoint registration

 HDAUDIO codec SUBSYS_1102003F (DBpro)
      └─ MSHDAudio  -> Microsoft hdaudio.inf (NOT cthda)

 User mode:
      CtHdaSvc.exe  (SERVICE_WIN32_OWN_PROCESS, AUTO_START)
           - waits/retries for MM endpoints, speaker sync
```

W20 `ctHda.inf` model entries and sections:

```
39:[Creative]
50:  ... HDABusFilter, PCI\VEN_1102&DEV_0012&SUBSYS_00331102      ; ZxR
58:  ... SoundCore3D.NTX86, HDAUDIO\...\SUBSYS_11020033
59:  ... MSHDAudio,        HDAUDIO\...\SUBSYS_1102003F           ; DBpro
82:[HDABusFilter.NT]   Include=hdaudbus.inf / Needs=HDAudio_Device.NT
96:[HDABusFilter.NT.Services] AddService=cthdb,,...
121:[MSHDAudio]         Include=hdaudio.inf / Needs=HdAudModel
194/202:[SoundCore3D.NTX86]/[.NTAMD64]
229:[SoundCore3D.NTAMD64.CoInstallers]
616:[SoundCore3D.NTAMD64.Services]
```

Services (W20 lines 616–646):

```
[SoundCore3D.NTAMD64.Services]
AddService = cthda, 0x00000002, CTHda_Service_Install
AddService = CtHdaSvc,, CTHdaSvcWow_Service_Install

[CTHda_Service_Install]   ServiceType=1 (kernel), StartType=3 (demand)
                          ServiceBinary=%10%\system32\drivers\cthda.sys
[CTHdaSvcWow_Service_Install] ServiceType=0x10 (own process),
                          StartType=2 (auto), Binary=%10%\sysWow64\CtHdaSvc.exe
[CtHSvc64_Service_Install]  defined, StartType=2, Binary=%10%\system32\CtHSvc64.exe
```

Important: on AMD64 the INF installs the **32-bit** `CtHdaSvc.exe` from
SysWOW64; `CtHSvc64.exe` is copied to system32 but **no AddService line
references `[CtHSvc64_Service_Install]`** in either W14 or W20. `ctHda.ini`
also runs `CtHdaSvc.Exe -i` (not `CtHSvc64`). Treat the 64-bit service
section as legacy/staged; flag as uncertainty (§8).

### 1.3 INF install actions (order inside one device install)

`[SoundCore3D.NTAMD64]` (W20 202–210) performs, in INF order:

1. `Include=ks.inf,wdmaudio.inf` / `Needs=KS.Registration,WDMAUDIO.Registration`
2. `CopyFiles=` system/dll/thunk/exe/APO/coinstaller/lang lists
3. `AddReg=SoundCore3D.AddReg, PinConfig.AddReg, CodecConfig.AddReg,
   DriverSettings.AddReg, CoInst.AddReg.amd64`
4. `AddProperty=...`
5. `RegisterDlls=SoundCore3D.NTAMD64.RegisterDlls` (CtHdaCtl/APO/ASIO)

`[SoundCore3D.AddReg]` (W20 648+) sets the KS driver name, WDM subclasses,
`SetupPreferredAudioDevices=3`, `DisableSetupDiChangeState=1`, and clears
`PowerSettings` idle timers (`ConservationIdleTime`,
`PerformanceIdleTime`, `IdlePowerState` = 0). The per-subsystem blocks set
pin config (`PinConfig\11020033`), GPIO (`CodecConfig\11020033`), driver
settings (`DoCodecRecovery=0`, `SupportDriveBay=0`,
`MultichannelBasicRatesOnly=2`, `SpeakerConfigAttrib=0x4B`), volume
defaults, and APO/FX CLSIDs.

Coinstaller (`[SoundCore3D.NTAMD64.CoInstallers]`, W20 229–240):

```
HKR,,CoInstallers32,0x00010000,"CtDco64.dll,CtDevCoInstProc"
HKLM,...\Control\Creative Tech\Coinstaller,ctDco64,,ctHda.ini
```

`ctDco64.dll` implements `DIF_FINISHINSTALL_ACTION` and spawns
`... ,RCAudioDriverSetup /task:Install /nproc:bmar /dev:<instance>` (strings
in the DLL; the helper appears to be the DLL's own exported routine, run through a
separate process with an "Is other similar setup program running?" mutex).
That finish-install step is where catalog/registration work lands.

Catalogs/signing:
- `cthda.cat` / `cthda64.cat` are WHQL catalogs: strings show
  `Microsoft Windows Hardware Compatibility Publisher`,
  `Microsoft Root Certificate Authority`, timestamp PCA.
- `CTHRFX*.hda` / `CTHMLX*.hda` are **Creative-signed PKCS#7 APO
  catalogs**, installed with `AddMCat.exe` (`CryptCATAdminAddCatalog`).
  `AddCat.exe` is a sibling catalog tool under `Support/`.
- `[SignatureAttributes]` marks the two `.sys` as `DRM` and the APOs as
  `PETrust`.

### 1.4 `ctHda.ini` — the definitive driver install/uninstall flow

W20 `Driver/ctHda.ini` (W14 differences are only version numbers and line
offsets). This is executed by `Support\AMD64\setup.exe` (driver setup tool
1.1.9.74), which is what `install.bat` / the MSI custom action run.

**Install per device** (`[driverPackage.Install]`, lines ~285):

```
[AudioDriver.Install.Pre]     (W20 line 294)
  DelFiles/DelReg stale copies
  AddFiles  (INF, .sys, DLLs, .hda, lang .reg)
  AddReg / DelReg
  ExecFiles:
     REGSVR32 /S CtHdaCtl.dll
     AddMCat.exe CTHRFX64.hda, CTHMLX64.hda      ; APO catalogs
     (x86: same for 32-bit)
  Add.Resource.B

[AudioDriver.Install.Main]    (W20 line 318)
  AddReg CoInst setupproc=1
  Driver.Install.Methods -> SetupApi.Install -> Driver.Install.6:
     UpdateDeviceDriver,<hwId>,<CU>\cthda.inf,1,<silent>
  AddReg SetupStatus / ReadReg / Check.Install.Status
  DelReg CoInst

[AudioDriver.Install.Post]    (W20 line 330)
  AddFiles/AddReg (A)
  ExecFiles WDM.A:
     REGSVR32 /S CtHdaCtl.dll
     CtHdaSvc.Exe -i                 ; <-- service install AFTER INF
  AddReg RunOnce
  ExecFiles W2KWDM.FI:
     AddMCat.exe CTHRFX64.hda, CTHMLX64.hda
     CtEpDef32.exe ...
  AddReg SetupInfo
  System.Wait 10 seconds             ; [System.Wait], W20 line 627
  (then restart/reboot prompt)
```

`Setup_Count`/`totalDev` make Pre/Main run per device and Post/Reboot run
only after all devices (`[Install.Post]` condition
`%Setup_Count%==%totalDev%`). `[Driver.WaitNoInstallEvent]` exists
(`WaitPendingInstallEvent ... 10000`) but is not on the main path.

**Uninstall** (`[driverPackage.Remove]`):

```
[AudioDriver.Remove.Pre]      (W20 line 363)
  DelReg
  CtHdaSvc.EXE -u             ; service removed first
  REGSVR32 /S /U CtHdaCtl.dll (and ASIO on x64)
  extras uninstall
[AudioDriver.Remove.Main]     (W20 line 373)
  AddReg CoInst
  RemoveDevice MEDIA + MEDIA_SYSTEM for <hwId> (ctHda.ini lines 547-553)
  delete pre-install files
[AudioDriver.Remove.Post]     (W20 line 388)
  delete regs, extras, files
  DelReg CDelReg.Clean:
     HKLM\SYSTEM\CurrentControlSet\Control\CtHda
     HKLM\SYSTEM\CurrentControlSet\Control\CtHdb
  reboot prompt
```

What uninstall **does not** delete (W20 `[CDelReg.Clean]`, line 125):

- `HKLM\Software\Creative Tech\CtHdaCtl\<subsys>\MSSpeakerSync` and
  `...\CalibDelay\*` (INF sets these; the service writes `MSSpeakerSync`).
- `%PUBLIC%\Creative\...` / `CtHdaPreset.xml`, `EndpointPreset.xml`
  (control-panel/APO user data; strings in `CtHdaC64.DLL`:
  `%s\Creative\%s`, `CtHdaPreset.xml`, `EndpointPreset.xml`).
- the driver package in the Windows DriverStore (unless explicitly removed).

So Windows deliberately keeps user settings and removes wiring/files.

### 1.5 MSI and extras (W14 product only)

`Audio/Setup.ini`: `Product=Sound Blaster Z-Series`,
`PackageName=Sound Blaster ZxR.msi`, `ProductVersion=1.00.28`,
`ProductCode={A15CAB30-128B-4CB3-8C9F-091A69028167}`,
`OnUpgrade=1`. `Audio/setup.exe` is the InstallShield launcher.

MSI features (from `_StringData`): `Drivers`, `AudioCP`, `Extras`,
`SpkCal`, `UserGuide`; components include `SB_PCIE_Drivers`,
`SB_CTAudSvc_Shared`, `SB_PCIe_SBRecon.exe`, `SB_PCIe_Win7bin`,
`SB_PCIe_Win8bin`, `SB_PCIe_Extras`, `SB_Speaker_Calibrator`, and the
localized user guides.

Custom actions/conditions recovered from `_StringData` (the MSI's binary
sequence table was not decoded, so the exact row order/condition pairing is
likely but not proven — §8):

```
CTAudSvc_Service_Start        (&AudioCP=3 OR REINSTALL >< "AudioCP")
CTAudSvc_Service_Stop_Only    (&AudioCP=2 AND !AudioCP=3)
CTAudSvc_Service_Uninstall
Check_HardwareID              (&Drivers=3 AND IS_MAJOR_UPGRADE)
Copy_Drivers                  (major upgrade)
SetupPerformRegSvr            (&Drivers=3 OR REINSTALL >< "Drivers")
Install_Driver                (&Drivers=2 AND !Drivers=3
                               AND NOT UPGRADINGPRODUCTCODE)
Uninstall_Driver
Install_DDL / Install_DTS / Install_Extra   (&Extras feature state)
Uninstall_Extra
... ISFOUNDNEWERPRODUCTVERSION, ISPreventDowngrade
```

Exit actions include `agent.exe "/au[ProductCode] /EndOfInstall"` (Creative
AutoUpdate) and an optional reboot. Launch condition text:
`[ProductName] requires that your computer is running Windows 7 or later`.
`ISPreventDowngrade` + `ISFOUNDNEWERPRODUCTVERSION` implement no-downgrade.
MSI registry writes include `SOFTWARE\Creative Tech\Software Installed\
<name>\<lang>`, `...\Installation\Creative Audio Service`, App Paths and a
`Run` entry for the control panel.

Extras are separate InstallShield packages under `Audio/extras/Audio/`,
each with its own `setup.ini`/`Version.ini`:

| Extra | Version.ini ID / version | Registration |
|---|---|---|
| ALchemy | `CREATIVE_ALCHEMY` 1.45.01 | own uninstall entry; per-game DirectSound wrapper |
| DDL pack | `CREATIVE_DDL_PACK` 3.03.06 | Dolby Digital Live feature pack |
| DTS Connect | `CREATIVE_DTSCONNECT_PACK` 1.05.00 | DTS feature pack |
| AutoUpdate | `CTSOFTWAREUPDATE2` 1.41.07 | update agent |
| Diagnostics | `DIAGNOSTICS_4_5` 5.11.31 | diagnostics |
| Registration | `ONLINE_REGISTRATION` 2.10.20 | optional online registration |

They register themselves, not the driver; the MSI only launches DDL/DTS/
Extras from `MALCOLM_EXTRA_*_DIR` and the driver path is
`MALCOLM_DRIVER_INSTALLDIR`.

### 1.6 Windows update model

- **Driver version is the INF `DriverVer`** (W20 6.0.102.0074, W14
  6.0.102.0032). The Windows DriverStore ranks packages by that plus
  signature; `pnputil`/SetupAPI picks the newest. The 2020 package is the
  updater: it replaces the driver and calls the same `ctHda.ini` install,
  which ends in `System.Wait` + reboot.
- **Firmware update = driver update + reboot.** `cthda.sys` strings include
  `DspImage`, `DspLoaded`, `LoadImage`, `DSPLoadFail`, `DSPVersion`,
  `DSPRecoveryCount`, `AutoStart`; the image is driver-managed (no separate
  firmware file or utility in the Windows package).
- **Settings are registry/XML-persisted**, not in the driver package:
  `Control\CtHda\DriverSettings|VolumeSettings|CodecConfig|PinConfig`,
  `Software\Creative Tech\CtHdaCtl\<subsys>`, and public/APO XML presets.
  A reinstall reuses them; uninstall leaves them.
- **No-downgrade and major-upgrade handling**: MSI `ISPreventDowngrade`,
  `ISFOUNDNEWERPRODUCTVERSION`; `Check_HardwareID` + `Copy_Drivers` on
  `IS_MAJOR_UPGRADE`.
- **Uninstall leaves stale state on purpose** (user settings, DriverStore).
  The only cleanup is `Control\CtHda`/`CtHdb` and the files/services.

---

## 2. Windows boot/init sequence and ordering constraints

```
t0  power on
 │
 ├─ PCI enumeration: 1102:0012 appears
 │    └─ hdaudbus loads (MS), cthdb.sys attached as LOWER FILTER
 │         [INF HDABusFilter.NT; cthdb demand-start]
 │
 ├─ hdaudbus enumerates codec FUNC_01 1102:0011/11020033
 │    └─ cthda.sys starts (PnP, demand-start)
 │         ├─ codec reset / pin+GPIO setup
 │         ├─ DSP image load ("DspImage"/"LoadImage" -> DspLoaded)
 │         ├─ register KS endpoints/interfaces (Speaker, LineOut,
 │         │   LineOutEx, DirectOut, DigitalOut/2, Mic, LineIn,
 │         │   DigitalIn, WUHIn, Aux)
 │         └─ APOs / SoundCore control registered
 │
 ├─ SCM starts CtHdaSvc (AUTO_START), independent of cthda
 │    ├─ CMmEndpoint::Init() waits/polls: count/sleep/retry,
 │    │   "Endpoint found/matched", "mismatch retry"
 │    ├─ MSSpeakerSync / CtHdaCtl settings applied
 │    └─ control panel / default-device code can proceed
 │
 └─ DBpro codec (1102003F): MSHDAudio (MS hdaudio.inf), independent
```

Ordering constraints the stack relies on:

| # | Constraint | Evidence |
|---|---|---|
| W1 | `cthdb` lower filter must be installed/started **before** `hdaudbus` completes the controller start, so the codec type/config is in place. | INF `[HDABusFilter.NT] Include=hdaudbus.inf`, `LowerFilters=cthdb`; `cthdb` strings `F_InitCodec`, `CodecType_%08X`, `Control\CtHdb` |
| W2 | Codec identity/config (`CodecType_11020033=ZxR`, pin/GPIO) before `cthda` start. | `SetupCodec.AddReg` (W20 line 114), `CodecConfig.AddReg` |
| W3 | DSP firmware before usable endpoints. | `cthda` `DspImage/LoadImage/DspLoaded/DSPVersion`; endpoint interfaces registered by same driver start |
| W4 | Endpoints before the service/control panel uses them. | `CtHdaSvc` `CTHDASVC_EndptWait/EndptRetry/CTHDASVC_Delay`, `CMmEndpoint::Init() ... sleep(ms) ... retry` |
| W5 | INF device start before service install; service install in **Post** after all devices. | `ctHda.ini` `[AudioDriver.Install.Post]` runs `CtHdaSvc.Exe -i`; `Setup_Count==totalDev` |
| W6 | Catalog/APO registration before APOs load. | `AddMCat.exe CTHRFX64.hda`, `AddCat.exe`; `.hda` PKCS#7 catalogs |
| W7 | Reboot after install for firmware/driver reload. | `System.Wait 10s`, `AudioDriver.Reboot`, `Prompt_Reboot` |
| W8 | Power/resume: driver reloads firmware and re-inits endpoints on D0; no idle power-down. | `SupportD3Cold`, `PowerSettings ... = 0`; `CodecRecover_*`, `I2SRecovery_*` counters |

Retry/backoff visible in strings (values not extracted; only names):

- `cthda.sys`: `DSPRecoveryCount`, `CodecRecover_MaxRetryCount`,
  `CodecRecover_SuccessfulRecoveryCount`, `CodecRecover_FailedRecoveryCount`,
  `I2SRecovery_CodecRecover_Count/MaxRetryCount/SuccessCount`,
  `I2SRecovery_DACPatch_Count/SuccessCount`, `RampFailCount`,
  `EndpointPostDestroyDelay`.
- `CtHdaSvc.exe`: `CTHDASVC_EndptWait`, `CTHDASVC_EndptRetry`,
  `CTHDASVC_Delay`, `CMmEndpoint::Init() Endpoint count 0x%x sleep(ms)
  0x%x retry 0x%x`, `CEndpointMonitor::Setup E_ABORT/sleep/wake`.
- INF note: ZxR sets `DoCodecRecovery=0` (W20 line 926), so the generic
  codec-recovery loop is deliberately off for this board; the service's
  endpoint retry is the visible recovery mechanism.
- `ctHda.ini` `[Driver.WaitNoInstallEvent]` uses
  `WaitPendingInstallEvent ... 10000` (10 s) where invoked.

---

## 3. Linux install/boot reality

### 3.1 What installs what

| Artifact | Installed by | Repo reference | In `dkms-install.sh`? |
|---|---|---|---|
| module (`snd-hda-codec-creative.ko`) | DKMS | `dkms.conf`, `scripts/dkms-install.sh` 149–204 | yes |
| tools / extractors | `dkms-install.sh` 69–84, 200–201 | same | yes |
| `/etc/modules-load.d/creative-ae9.conf` | `dkms-install.sh` 99–113, 202 | `config/ae/ae9/ae9-modules-load.conf` | yes (no options) |
| `/etc/udev/rules.d/00-ae9-override.rules` | **manual** | `config/ae/ae9/00-ae9-override.rules` line 3 | **no** |
| `/etc/modprobe.d/ae9-override.conf` | **manual** | `config/ae/ae9/ae9-override.conf` line 6 | **no** |
| `/etc/dracut.conf.d/ae9-omit.conf` | **manual** | `config/ae/ae9/ae9-omit.conf` line 3 | **no** |
| PipeWire rule + profile | **manual** | `config/z/zxr/89-zxr-pipewire.rules` line 11, `config/z/zxr/creative-zxr.conf`, `config/z/zxr/creative-zxr-output.conf` | **no** |
| safe-volume config | packages / manual | `config/ae/ae9/50-ae9-safe-volume.conf`, `51-ae9-safe-volume.lua` | **no** |
| ZxR persistent wiring | **not in repo** | live `/etc/modprobe.d/ae0-zxr-override.conf` line 8, `/etc/udev/rules.d/00-zxr-override.rules` line 11 | **no** |
| ZxR firmware `ctefx.bin` | manual/linux-firmware | `creative_zxr_dsp.c:4`; `docs/ZXR.md` 754–759 | **no** |
| ZxR one-shot initramfs addon | **manual, per boot** | `scripts/z/zxr/zxr-initramfs-addon.sh`, `scripts/z/zxr/zxr-early-probe.sh` | **no** |

Manual instructions: `docs/INSTALL-FROM-SOURCE.md` 105–125 (copy four
files + `dracut -f`) and 156–157 (PipeWire profile/rule). The script's own
`--check` knows about `modprobe` and early load (lines 50–53) but not the
rest.

### 3.2 Linux boot/init sequence (current)

```
systemd-modules-load
 └─ modprobe snd-hda-codec-creative
      (options from /etc/modprobe.d: zxr=<BDF> for ZxR; none by default)
      └─ pci_register_driver -> probe
           ├─ zxr_pci_match + ae9_board_lookup
           │    (needs driver_override and zxr=<this BDF>)
           ├─ BAR map, HDA reset, codec probe (main + DBpro)
           ├─ DSP firmware: request_firmware_direct("ctefx.bin")
           ├─ routes / output / DSP ready marker (0x40004 = 1)
           └─ snd_card_new(...) -> card id "ZxR" / "AE9"
                └─ udev "sound" add/change
                     ├─ 89-zxr-pipewire.rules sets ACP_PROFILE_SET
                     ├─ PipeWire/WirePlumber reads profile once
                     └─ alsa-state restores state.ZxR (distro-dependent)

ae9-reload: stop PipeWire/WirePlumber/alsa-state -> modprobe -r ->
            modprobe -> wait up to 90 s for card -> start them again
```

Key code facts:

- Probe does the full bring-up **before** `snd_card_new`:
  `creative_ae9_core.c:5579` `zxr_bringup(chip)`, then `:5586` refuses to
  register if the DSP did not start, then `:5594` `snd_card_new(...)`.
  So userspace never sees a half-initialised card — unlike Windows, which
  exposes endpoints asynchronously and lets the service retry.
- ZxR bring-up order (`creative_zxr_core.c:1605–1710`): HDA/codec probe →
  prepare codec → enable DSP widget → `creative_zxr_load_firmware`
  (`:1664`) → route init → output apply → `dsp_done=1`.
- Firmware is a **direct** request, no userspace fallback:
  `creative_zxr_dsp.c:14` `request_firmware_direct(&fw, "ctefx.bin", ...)`.
  It must be on rootfs (or in the initramfs for the one-shot early addon).
- Resume runs the same bring-up from a work item, not inline:
  `creative_ae9_core.c:6124` `zxr_bringup(chip)`; suspend shuts the ZxR
  down (`zxr_shutdown`). The comment at `:6071–6073` says firmware load is
  about 10 s and must not hold system resume.
- Retry budget: the AE-series probe/resume path retries `AE9_RESUME_TRIES`
  (3) with `AE9_RESUME_DELAY_MS` (2000) (`creative_ae9_core.c:131–132`).
  The ZxR path calls `zxr_bringup()` once on resume and returns
  (`creative_ae9_core.c:6124–6132`); recovery is a reload or PSU cold boot.
  `ae9-reload` waits `WAIT=90` and notes "a bring-up with retries can take
  ~70" (`scripts/ae/ae9/ae9-reload.sh:36`).
- Router/8051 work queue: `ae9_8051_queue_depth` and a ~100 ms wait
  (`creative_ae9_core.c:1647–1684`); if still busy the driver logs and a
  route can fail, leaving outputs muted until retry/reload.

### 3.3 Live machine evidence (read-only)

```
# config actually present
/etc/modprobe.d/ae0-zxr-override.conf:8: options snd-hda-codec-creative zxr=0000:2c:00.0
/etc/udev/rules.d/00-zxr-override.rules:11: ACTION=="add", ... ATTR{driver_override}="...", RUN+="... drivers_probe"
/etc/udev/rules.d/89-zxr-pipewire.rules:11: ... ACP_PROFILE_SET="creative-zxr.conf"
/etc/modules-load.d/creative-ae9.conf: snd-hda-codec-creative   # no options
/lib/firmware/ctefx.bin (655436 bytes, sha256 dcf71cab…)
  # distinct from the AE-9 image: /lib/firmware/creative-ae9/ctefx-desktop.bin
  # is 655436 bytes, sha256 90ba1de2… (ae9-get-firmware.sh SHA_DESKTOP)

# boot timing (this boot)
[ 8.606] ZxR: GCAP/STATESTS, main codec confirmed, DBpro confirmed
[ 9.332] ZxR: DSP ready (ctefx.bin, 0x40004 = 1)
[ 9.644] ZxR: ACM PCMs registered
# card ids: 2 ZxR (driver snd-hda-codec-creative), 3 AE9
# PCMs: pcm0c/0p, 1p, 2c, 3c, 4p, 5p, 6c
```

This is the working recipe the repo should encode (with the BDF detected,
not hard-coded). Note the module option is **not** in `modules-load.d`; it
is in `modprobe.d`, which is correct because `modules-load` cannot pass
options.

---

## 4. Linux race/failure table

Severity: **H** = boot/install broken, **M** = degraded/confusing,
**L** = cosmetic.

| # | Race / failure | Trigger | Symptom | Evidence | Mitigation |
|---|---|---|---|---|---|
| R1 | `snd_hda_intel` claims the card before udev override | module/udev ordering; no override rule installed | card bound to `snd_hda_intel`/`ca0132`; our module sees nothing | `config/ae/ae9/00-ae9-override.rules` line 3 only AE-9; `ae9-override.conf` line 6 only `0010/0071` | install override + fallback for all IDs; add `drivers_probe` |
| R2 | module loads early **without** `zxr=<BDF>` | `modules-load.d` has no options; repo has no `modprobe.d` ZxR file | `"this slot was not selected for ZxR support"`, no card | `creative_ae9_core.c:343–346`; live `ae0-zxr-override.conf:8` | write `options ... zxr=<BDF>` at install/detection |
| R3 | udev sets `driver_override` after the driver is registered, with no re-probe | boot race described in the live rule's comment | device never offered to the driver; no card | live `00-zxr-override.rules:8–11` comment + `RUN+= drivers_probe` | include `drivers_probe` in the shipped rule |
| R4 | PCI BDF changes (slot move) | `zxr=` is a literal BDF | no bind; generic driver may take it | `creative_ae9_core.c:344` (`strcmp(zxr, pci_name(pdev))`) | detect BDF at install; document re-run; never hardcode |
| R5 | one-shot `zxr-early-probe.sh` clears override on exit | reload/rebind after addon boot | module reload does not rebind; `snd_hda_intel` may take it | `scripts/z/zxr/zxr-early-probe.sh:57–78` (`trap clear_override EXIT`) | persistent udev rule + `modprobe.d` (not one-shot) |
| R6 | firmware absent / wrong path | `request_firmware_direct` no fallback; `/lib/firmware/ctefx.bin` missing | `"ZxR: ctefx.bin unavailable"`, no card | `creative_zxr_dsp.c:4,14`; `ae9-get-firmware.sh:22` installs the AE-9 image under `creative-ae9/` | install/verify `ctefx.bin`; keep AE-9 image separate |
| R7 | DSP busy / queue full / DBpro asleep | cold boot, resume, DBpro not awake | no card ("DSP did not start ... not registering"), or PCM 3/6 missing | `creative_ae9_core.c:1647–1684, 5586`; `creative_zxr_pcm.c:878,911,924` | early load; retries; `zxr_d0_wait` diagnostic; power-cycle if wedged |
| R8 | `alsa-state` restores before card ready | one-shot `alsactl restore` on Debian/Ubuntu; slow probe | state skipped or default volume/flat EQ | `ae9-reload.sh:35`; Fedora unit uses `rdaemon`, one-shot distros do not | wait for card id or use a udev `RUN+= alsactl restore`; document |
| R9 | PipeWire reads generic profile before rule/profile exist | first boot after install, or rule installed late | stereo fallback only / no 5.1, no DBpro sources | `config/z/zxr/89-zxr-pipewire.rules:11` comment; `docs/ZXR.md` 730–738 | install before first boot; restart PipeWire after install |
| R10 | card number changes | PCI order/slot move | anything using `cardN` or `hw:2` breaks | tests deliberately use id (`tests/zxr-testsuite.sh:55`) | always use ALSA id / `%f`; never hardcode number |
| R11 | stale module copy shadows DKMS | hand copy in `updates/`, old DKMS version | old code loads; confusing version | `dkms-install.sh:27` finds all; `:185` deletes only `extra/` | delete `updates/` too; compare `modinfo` |
| R12 | `--remove` leaves config pointing at a missing module | DKMS-only uninstall | udev override/bind attempt to nonexistent driver; card has no driver | `dkms-install.sh:125–144` (only DKMS/tools/modules-load) | full uninstall or delegate to `restore-stock-audio.sh` |
| R13 | two install methods | DKMS + package + hand copy | unclear which `.ko` loads | `dkms-install.sh:60–65`, `:159–164` | keep the guard; extend to config files |
| R14 | DBpro hotplug after probe | DBpro absent/asleep at boot | PCM 3/6 not registered; profile mappings missing | `creative_zxr_pcm.c:878` | document; re-probe/reload with DBpro present |
| R15 | update while PipeWire/alsa hold the card | `dkms-install.sh` re-run / `modprobe -r` | unload fails; old module stays until reboot | `ae9-reload.sh:188–193` handles this; `dkms-install.sh` does not | tell user to use `ae9-reload` or reboot |

Additional failure seen in the driver: ZxR bring-up can leave playback
muted while capture continues (`creative_zxr_core.c:1680–1700`); the
message says reselect the output. That is not an install bug but it means
"card present" does not imply "audio ready".

---

## 5. Update/uninstall gaps (Windows vs Linux)

| Concern | Windows | Linux today | Gap / what to mirror |
|---|---|---|---|
| Version source | INF `DriverVer`; MSI `ProductVersion` | `creative_ae9.h` `CREATIVE_AE9_DRV_VERSION` (`0.14.0-zxr`) via `dkms-install.sh:146` | fine; show it in install output and `--check` |
| Old versions | DriverStore ranks; MSI `ISPreventDowngrade`; major-upgrade `Copy_Drivers` | `dkms-install.sh` drops every registered version (`:151`), but not `updates/` copies | delete all copies (`extra` + `updates` + hand), then `depmod` |
| Firmware update | driver + reboot; `DspImage` | `ctefx.bin` independent; module update does not refresh it | document "update firmware + module, then reboot"; verify SHA; keep AE-9/AE-ZxR images separate |
| Settings | kept (registry/XML) | kept (`/var/lib/alsa/asound.state`, WirePlumber) | keep user settings; do **not** delete them |
| Config cleanup | uninstall removes services/files/2 reg keys | `--remove` leaves udev/modprobe/dracut/PipeWire | full uninstall with "only if ours" checks |
| Obsolete paths | n/a | `creative-zxr-direct.conf` was removed from the profile (`CHANGELOG.md:91–95`) but may still exist on disk | delete stale profile/rule names on update |
| Driver package | DriverStore may keep old package | `/usr/src/<name>-*`, `/var/lib/dkms/<name>/*` | already cleaned (`dkms-install.sh:122,152`) |
| Reboot | required after install/update | install says "Reboot to load it" (`:204`) | add "power-cycle if DSP wedged" (ae9-reload:238–240) |
| Service | `CtHdaSvc -u` on uninstall | no service; PipeWire/alsa hold the card | stop/restart handled by `ae9-reload`, not by install/uninstall |

The Windows model is "remove wiring, keep user state". Our uninstall should
copy that: remove udev/modprobe/dracut/modules-load/PipeWire files **only
when they are our exact copies**, clear `driver_override`, run `depmod`,
rebuild the initramfs, and keep `asound.state`/WirePlumber/firmware.

---

## 6. Ranked recommendations

Ranked by risk of leaving the card unusable vs. effort. Each is low-risk
and testable. No code was changed for this report.

### R1 (H) — Make the ZxR binding persistent, not one-shot

**Change.** Ship and install a ZxR udev rule (ID match, no BDF) plus a
`modprobe.d` option generated from the detected BDF:

- new `config/z/zxr/00-zxr-override.rules` based on the live rule:
  `ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x1102",
  ATTR{device}=="0x0012", ATTR{subsystem_device}=="0x0033",
  ATTR{driver_override}="snd-hda-codec-creative",
  RUN+="/bin/sh -c 'echo $kernel > /sys/bus/pci/drivers_probe'"`
  (live file line 11).
- `dkms-install.sh --zxr-bdf 0000:xx:xx.x` (or auto-detect with
  `lspci -D -d 1102:0012`) writes
  `/etc/modprobe.d/50-zxr.conf`:
  `options snd-hda-codec-creative zxr=<BDF>` (live file line 8).
- Extend the `snd_hda_intel` fallback (currently
  `config/ae/ae9/ae9-override.conf:6`, only `0010/0071`) to also mark
  `0012/0033` (and, if AE-7 is opted in, `0010/0081`), or merge the live
  `ae0-zxr-override.conf:14` into one file so only one `install` line is
  read.

For the rarer ZxR variant reporting PCI subsystem `0x0010` (shared with
non-ZxR Z boards), generate a **BDF-specific** rule only after confirming
the HDA codec SSID `0x11020033`; never ship a blanket `0x0010` override,
or a Sound Blaster Z would be force-probed and then refused by
`ae9_board_lookup()`.

**Why.** Without this, ZxR works only through the manual initramfs addon
or hand-written `/etc` files; a `modprobe -r`/reboot without the addon
loses the card.

**Verify.**
```sh
modprobe -c | grep -E 'zxr=|creative-ae9'
cat /sys/bus/pci/devices/<BDF>/driver_override
udevadm test /sys/bus/pci/devices/<BDF>        # rule match (no RUN in test)
lspci -nnk -d 1102:0012                        # driver in use
cat /sys/module/snd_hda_codec_creative/parameters/zxr
```

### R2 (H) — Make `dkms-install.sh` install the whole boot wiring

**Change.** After `early_install` (`scripts/dkms-install.sh:202`), install
idempotently (skip if an identical file exists, never overwrite a user
edit):

- `config/ae/ae9/00-ae9-override.rules` → `/etc/udev/rules.d/`
- `config/ae/ae9/ae9-override.conf` → `/etc/modprobe.d/`
- `config/ae/ae9/ae9-omit.conf` → `/etc/dracut.conf.d/`
- `config/z/zxr/89-zxr-pipewire.rules` (or an AE-9/ZxR-neutral rule) →
  `/etc/udev/rules.d/`
- `config/z/zxr/creative-zxr.conf` + `config/z/zxr/creative-zxr-output.conf` →
  `/usr/share/alsa-card-profile/mixer/profile-sets/`
- optional safe-volume config (packages already do this)
- run the distro initramfs tool (`dracut -f` / `update-initramfs` /
  `mkinitcpio -P`) or print the exact command.

Add `--no-config` for users who manage files themselves, and record an
installed-file manifest (e.g. `/usr/local/share/creative-ae9/install-files`)
so `--remove` can be exact.

**Why.** `docs/INSTALL-FROM-SOURCE.md` 112–117/156–157 makes this a manual
step; a DKMS-only install can boot with `snd_hda_intel` owning the card.
This is the single biggest parity gap with the Windows INF+INI installer.

**Verify.**
```sh
sudo scripts/dkms-install.sh
ls -l /etc/udev/rules.d/00-ae9-override.rules /etc/modprobe.d/ae9-override.conf \
      /etc/dracut.conf.d/ae9-omit.conf \
      /usr/share/alsa-card-profile/mixer/profile-sets/creative-zxr.conf
scripts/dkms-install.sh --check
```

### R3 (H) — Install/verify the correct ZxR firmware (separate from AE-9)

**Change.** Treat `/lib/firmware/ctefx.bin` as a distinct ZxR prerequisite:

- `dkms-install.sh` (or its `--check` and the docs) must test
  `modinfo -F firmware` + `test -s /lib/firmware/ctefx.bin` and fail with a
  clear message that the ZxR uses the in-tree CA0132 image, not the AE-9
  `ctefx-desktop.bin`.
- Do **not** add a fallback from `ctefx.bin` to
  `creative-ae9/ctefx-desktop.bin`: on this machine both are 655436 bytes
  but differ (`dcf71cab…` vs `90ba1de2…`). Loading the AE-9 image is the
  wrong DSP firmware, not a path fix.
- Keep `ae9-get-firmware.sh` AE-9-only; add a doc/`--check` note that
  `ctefx.bin` comes from the distribution's linux-firmware (the same file
  the in-tree `snd-hda-codec-ca0132` requests).
- `zxr-initramfs-addon.sh` already takes the correct file as an argument;
  add a preflight check that `CTEFX_BIN` is not the AE-9 image.
- Update `docs/INSTALL-FROM-SOURCE.md:27–29` and `docs/ZXR.md:754–759`.

**Why.** A normal source install following the AE-9 docs puts the image at
`/lib/firmware/creative-ae9/ctefx-desktop.bin`; the ZxR driver requests
`/lib/firmware/ctefx.bin` and fails with `-ENOENT`, so no card. The two
files are not interchangeable.

**Verify.**
```sh
modinfo -F firmware snd-hda-codec-creative       # ctefx.bin
ls -l /lib/firmware/ctefx.bin
sha256sum /lib/firmware/ctefx.bin                    # this machine: dcf71cab…
cmp -s /lib/firmware/ctefx.bin /lib/firmware/creative-ae9/ctefx-desktop.bin \
  && echo SAME || echo DIFFERENT
journalctl -k -b | grep 'ZxR: DSP ready'
```

### R4 (H) — Make uninstall complete and conditional

**Change.** In `dkms-install.sh --remove` (lines 125–144) also:

- remove the files installed by R2 only if they are byte-identical to the
  shipped copies (same pattern as `early_remove`, lines 108–112);
- delete `updates/$NAME.ko*` in addition to `extra/` (line 185 is the
  install-time delete; add the same in remove);
- clear `driver_override` for the ZxR/AE-9 if it equals our driver;
- `depmod -a`, rebuild the initramfs, and print the result;
- keep `/lib/firmware/ctefx.bin` (shared with the in-tree `ca0132`) and
  user state.

**Why.** Today `--remove` leaves udev/modprobe/dracut/PipeWire pointing at a
missing driver, and `docs/INSTALL-FROM-SOURCE.md:170` relies on a separate
`restore-stock-audio.sh`. A user who only runs `--remove` gets a card with
no driver and no obvious cause.

**Verify.**
```sh
sudo scripts/dkms-install.sh --remove
ls -l /etc/udev/rules.d /etc/modprobe.d /etc/dracut.conf.d \
      /usr/share/alsa-card-profile/mixer/profile-sets | grep -Ei 'ae9|zxr' || echo clean
find /lib/modules/$(uname -r) -name 'snd-hda-codec-creative.ko*'
cat /sys/bus/pci/devices/<BDF>/driver_override
```

### R5 (M) — Remove stale module copies from every search path

**Change.** In the install loop (`dkms-install.sh:185`) delete
`/lib/modules/$k/{extra,updates,weak-updates}/$NAME.ko*`, and in the
post-install warning (lines 205–210) tell the user the exact files. Do the
same in `--check` (lines 48–54).

**Why.** `updates/` has higher load priority than `extra/` in the usual
depmod search; a stale copy there silently wins.

**Verify.**
```sh
find /lib/modules/$(uname -r) -name 'snd-hda-codec-creative.ko*'
modinfo -n snd-hda-codec-creative
dkms status -m snd-hda-codec-creative
```

### R6 (M) — Close the state/profile start-up race

**Change.** Document and, where safe, automate:

- `alsa-state`: on distros whose unit is one-shot (`alsactl restore`),
  add a drop-in `After=`/`Wants=` the card, or a udev rule
  `ACTION=="add", SUBSYSTEM=="sound", KERNEL=="card*", ... RUN+="/usr/bin/alsactl restore -c ..."`
  (do not overwrite a user's mixer; restoring saved state is the point).
  On Fedora the unit already uses `rdaemon` (`alsa-state.service`
  `ExecStart=... rdaemon`), so note the difference rather than changing it.
- PipeWire: install the rule/profile before first boot (R2), and after
  install run `systemctl --user restart pipewire pipewire-pulse wireplumber`;
  `docs/ZXR.md:735–738` already says to restart after profile changes.
- Keep `ae9-reload` as the supported way to update while the desktop holds
  the card (`scripts/ae/ae9/ae9-reload.sh:34–36,188–193`).

**Why.** The card appears 1–10 s (or up to ~70 s) into boot; udev/PipeWire/
alsa-state normally act earlier.

**Verify.**
```sh
systemctl cat alsa-state.service | grep -E 'ExecStart|After|Before'
grep -c '^state.ZxR' /var/lib/alsa/asound.state     # 1
pactl list cards short | grep -i zxr
journalctl -k -b | grep -E 'ZxR|creative-ae9'
```

### R7 (M) — Clean obsolete profile/rule paths on update

**Change.** On install/update, remove or rename known-obsolete files:
`creative-zxr-direct.conf` (`CHANGELOG.md:91–95`), `10-creative-ae9.rules`,
`creative_ae9.conf`, `creative-ae9-opts.conf`,
`snd-hda-intel-ae9-exclude.conf`, `creative-ae9.conf` in dracut, and the
`.off-vfio` copies already handled by `restore-stock-audio.sh` (FILES list).
Do it only when the file is ours, and print what was removed.

**Why.** A stale profile path can be picked by ACP/ALSA and reintroduce the
old "Output Select rewritten to Speakers" behaviour.

**Verify.**
```sh
find /etc /usr/share/alsa-card-profile -name 'creative-zxr-direct.conf' \
     -o -name '10-creative-ae9.rules' -o -name 'creative_ae9.conf'
```

### R8 (M) — Add an install/upgrade test

**Change.** New `tests/zxr-install-test.sh` (dry-run by default) that
asserts:

1. module present for the running kernel and `dkms status` has one version;
2. `modinfo -F firmware` is `ctefx.bin` and the file exists;
3. `/etc/modules-load.d/creative-ae9.conf` exists and does **not** contain
   `options` (options belong in `modprobe.d`);
4. `modprobe -c` shows `zxr=<BDF>` matching `lspci -D -d 1102:0012`;
5. udev rule has `driver_override` and `drivers_probe`;
6. PipeWire profile/rule exist and `ACP_PROFILE_SET` matches;
7. no stale copies in `updates/`/`extra/`;
8. `--remove` (in a VM/container) leaves no `ae9|zxr` files and clears
   `driver_override`.

Use the existing id-based safety model
(`tests/zxr-testsuite.sh:55`, preflight `:385–440`), not card numbers.

**Verify.**
```sh
tests/zxr-install-test.sh --dry-run
tests/zxr-testsuite.sh --dry-run
```

### R9 (L) — Version/reboot messaging and docs

**Change.** Print the module version (`creative_ae9.h:65`) and
"reboot required" in `dkms-install.sh` output (already at `:203–204`);
add "if the DSP stays busy, power-cycle 15–30 s" (ae9-reload:238–240).
In `docs/INSTALL-FROM-SOURCE.md` 105–125, mark the manual copies as
fallback now that R2 automates them. In `docs/ZXR.md` 730–769, replace
"boot addon and desktop files are separate artifacts" with the persistent
recipe (R1) and keep the one-shot cmdline addon as the experimental
fallback.

**Why.** Users currently learn the ordering from a mix of docs, local
files and trial/error; the Windows installer encodes it.

**Verify.** Read the rendered docs; run `scripts/dkms-install.sh --check`
and confirm it prints the new state (config inventory, BDF match, firmware).

---

## 7. Must remain user-specific (never hard-coded)

| Value | Why | Where it must live |
|---|---|---|
| PCI BDF (`0000:2c:00.0` on this machine) | `zxr=` is an exact string compare; slot moves break it | `/etc/modprobe.d/zxr.conf` generated at install, or kernel cmdline `zxr_acm=` for the one-shot addon |
| PCI subsystem `0x0010` vs `0x0033` | two ZxR variants; `0x0010` is shared with Z series (codec SSID `0x11020033` is the real discriminator) | udev rule matches only `0x0033`; `0x0010` needs a BDF-specific `zxr=` opt-in (module verifies codec SSID) or the early addon — never a blanket `0x0010` override |
| ALSA card id (`ZxR`, `AE9`, `AE7`) | card number changes with PCI order | scripts/tests must use the id; `hw:%f` in profiles; no `cardN` |
| Card number | same | never in shipped config or tests |
| Firmware destination | Fedora Atomic uses `/etc/firmware` + `firmware_class.path=` | `AE9_FW_DEST`/`/etc/firmware` logic in `ae9-get-firmware.sh:16–37` |
| Profile scope | system vs `~/.config/alsa-card-profile` | install default system-wide; document user override |
| AE-7 opt-in/park | user choice; ASMedia bridge can hang the PC | `ae9-ae7-enable`, `ae7-park.*` (keep) |
| `zxr_d0_wait` | diagnostic only, per machine | `modprobe.d` or cmdline, never default |

The repo must not ship `0000:2c:00.0` or `card 2`; detect at install time
and write the user-specific file. The udev rule can be generic (ID match);
only the `zxr=` option is per-machine.

---

## 8. Uncertainty / not verified

1. **MSI sequence order.** The MSI binary tables were not decoded; the
   action names/conditions above come from `!_StringData`. The driver
   install flow from `ctHda.ini` is definitive; the exact MSI row order and
   condition pairing are likely but not proven.
2. **`CtHSvc64.exe` role.** Both INFs define
   `[CtHSvc64_Service_Install]` but no `AddService` references it; the
   installed service is the 32-bit `SysWOW64\CtHdaSvc.exe`. Why the 64-bit
   binary is staged is unknown (legacy/dead, or used by a path not visible
   in INF/INI/MSI strings).
3. **`RCAudioDriverSetup` helper.** `ctDco64.dll` strings show
   `... ,RCAudioDriverSetup /task:Install /nproc:bmar /dev:<id>` and a
   "similar setup program running" mutex; the exact process/export could
   not be proven from strings alone.
4. **Windows boot ordering** (firmware before KS endpoint registration) is
   inferred from the WDM/KS model and the service's endpoint retry; the
   driver's `StartDevice`/interface registration was not disassembled.
5. **Retry constants** in `cthda.sys`/`CtHdaSvc` (sleep ms, retry counts)
   were not extracted; only the named strings/counters are evidence.
6. **2014 CD on modern Windows.** The MSI is Windows 7-era; the 2020
   driver-only package is the primary. The install model is the same, but
   DriverStore/OS behavior on Win10/11 was not tested.
7. **DBpro codec on Microsoft `hdaudio.inf`** is what the INF says
   (`SUBSYS_1102003F -> MSHDAudio`); runtime enumeration on Windows was not
   observed. Linux handles codec 2 in the same driver.
8. **Live timing** shows DSP ready at ~9.3 s and card at ~9.6 s on this
   machine; the "~70 s with retries" figure is from
   `scripts/ae/ae9/ae9-reload.sh:36`, not measured here. Debian/Ubuntu one-shot
   `alsa-state` behavior was not tested.
9. **ZxR `ctefx.bin` provenance.** `/lib/firmware/ctefx.bin` on this
   machine (655436 bytes, SHA-256 `dcf71cab…`) is the image the in-tree
   `ca0132` driver requests, but its package/distribution origin was not
   verified here. The AE-9 `ctefx-desktop.bin` (`90ba1de2…`) is a different
   image; only the byte difference was checked, not the behavioral
   difference of loading the wrong one.

---

## 9. Evidence excerpts (short)

Windows INF, W20 (`Driver/ctHda.inf`):

```
14: CatalogFile=cthda.cat
15: CatalogFile.NTX86=cthda32.cat
16: CatalogFile.NTAMD64=cthda64.cat
17: DriverVer=10/30/2020, 6.0.102.0074

616:[SoundCore3D.NTAMD64.Services]
617: AddService = cthda, 0x00000002, CTHda_Service_Install
618: AddService = CtHdaSvc,, CTHdaSvcWow_Service_Install
...
634:[CTHdaSvcWow_Service_Install]
635: DisplayName   = %Creative.CTHdaSvcDesc%
636: ServiceType   = 0x10
637: StartType     = 2       ; SERVICE_AUTO_START
639: ServiceBinary = %10%\sysWow64\CtHdaSvc.exe
```

Windows INI, W20 (`Driver/ctHda.ini`):

```
76:[ExeFiles.Install.WDM.A.AMD64.6]
77: 16425=REGSVR32.EXE,X,/S CtHdaCtl.dll
78: 16425=CtHdaSvc.Exe,X,-i

330:[AudioDriver.Install.Post]
...
  ExecFiles ... ExeFiles.Install.WDM.A...
  ExecFiles ... ExeFiles.Install.W2KWDM.FI...
  SystemCalls=0,0,System.Wait
627:[System.Wait]
629: Wait,10,second

125:[CDelReg.Clean]
126: HKLM,%ControlRegKey%\%CtHda%,,0,
127: HKLM,%ControlRegKey%\CtHdb,,0,
```

Windows service strings (W20 `CtHSvc64.EXE`):

```
CTHDASVC_EndptWait
CTHDASVC_EndptRetry
CMmEndpoint::Init() Endpoint count 0x%x sleep(ms) 0x%x retry 0x%x
CEndpointMonitor::Setup E_ABORT(%x)
CEndpointMonitor::Setup sleep(%x)
MSSpeakerSync
```

Windows driver strings (W20 `ctHda.sys`):

```
DspLoaded
DspImage
LoadImage
DSPLoadFail
DSPRecoveryCount
CodecRecover_MaxRetryCount
I2SRecovery_CodecRecover_Count
EndpointPostDestroyDelay
SupportD3Cold
```

MSI `_StringData` (W14 `Sound Blaster ZxR.msi`):

```
...&Drivers=3 OR REINSTALL >< "Drivers"SetupPerformRegSvr...Install_Driver...
...&Drivers=2 AND !Drivers=3 AND NOT UPGRADINGPRODUCTCODE...
...ISFOUNDNEWERPRODUCTVERSIONISPreventDowngrade...
...[ISUpdateServiceFolder]agent.exe "/au[ProductCode] /EndOfInstall"...
...Sound Blaster Z-Series Drivers...
```

Linux ZxR firmware (`L/creative_zxr_dsp.c`):

```
4: #define ZXR_FIRMWARE "ctefx.bin"
7: MODULE_FIRMWARE(ZXR_FIRMWARE);
14: err = request_firmware_direct(&fw, ZXR_FIRMWARE, chip->dev);
```

Linux probe-before-card (`L/creative_ae9_core.c`):

```
5579: ret = zxr_bringup(chip);
5586: dev_err(... "DSP did not start after %u attempt(s);
       not registering the card (reload the driver or power-cycle)\n", ...)
5594: ret = snd_card_new(...);
```

Linux install script (`L/scripts/dkms-install.sh`):

```
99:  ML=/etc/modules-load.d/creative-ae9.conf
106: install -Dm644 "$MLSRC" "$ML"
185: rm -f "/lib/modules/$k/extra/$NAME.ko"   # the hand-copied one
202: early_install
204: echo "new kernels get it built automatically. Reboot to load it."
```

Live machine (read-only), the persistent recipe the repo lacks:

```
/etc/modprobe.d/ae0-zxr-override.conf:8:
  options snd-hda-codec-creative zxr=0000:2c:00.0
/etc/udev/rules.d/00-zxr-override.rules:11:
  ACTION=="add", SUBSYSTEM=="pci", ... ATTR{driver_override}="...",
  RUN+="/bin/sh -c 'echo $kernel > /sys/bus/pci/drivers_probe'"
```

---

## 10. Source references used

- W20: `Driver/ctHda.inf` (9, 14–17, 39, 50, 58–59, 82–105, 121–131,
  194–240, 616–646, 648–668, 797–879, 926–936);
  `Driver/ctHda.ini` (68–129, 294–410, 524–553, 627–633, 670–671).
- W14: same files under
  `Audio/program files/Creative/Sound Blaster Z-Series/Program/Driver/`
  (INF 9, 14–16, 38–65, 99–122, 140–150, 213–260, 635–665;
  INI 68–129, 306–410, 553–562, 639).
- MSI: `Audio/Sound Blaster ZxR.msi` (`!_StringData`, `!CustomAction`,
  `!InstallExecuteSequence`, `!Feature`, `!Property`, `!Upgrade`).
- W14 extras: `Audio/extras/Audio/*/setup.ini`, `Version.ini`.
- L: `scripts/dkms-install.sh`, `scripts/ae/ae9/ae9-reload.sh`,
  `scripts/z/zxr/zxr-early-probe.sh`, `scripts/z/zxr/zxr-initramfs-addon.sh`,
  `scripts/ae/ae9/ae9-get-firmware.sh`, `scripts/restore-stock-audio.sh`,
  `config/*`, `docs/INSTALL-FROM-SOURCE.md`, `docs/ZXR.md`,
  `docs/zxr-v2/00-primary-source.md`, `CHANGELOG.md`,
  `creative_ae9_core.c`, `creative_zxr_core.c`, `creative_zxr_dsp.c`,
  `creative_zxr_pcm.c`, `tests/zxr-testsuite.sh`.
- Live: `/proc/asound/cards`, `/sys/class/sound/*`, `/sys/module/...`,
  `/etc/modprobe.d/ae0-zxr-override.conf`,
  `/etc/udev/rules.d/00-zxr-override.rules`,
  `/etc/udev/rules.d/89-zxr-pipewire.rules`,
  `/etc/modules-load.d/creative-ae9.conf`, `/var/lib/alsa/asound.state`,
  `journalctl -k -b`.
