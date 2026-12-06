# 01 — Windows driver packages for the Z family

Workstream 1. Read-only on driver sources and on the Windows artifacts under
`/home/darknik/work/zxr-v2-win`. No VM/QEMU run. Every version below was read
from the file itself (PE `VS_FIXEDFILEINFO`, INF `DriverVer`, INI `Ver=`), not
from marketing pages.

Tools used: `7z`, `innoextract`, `isoinfo`, `cabextract`, `strings`,
`python3 + pefile 2024.8.26`, plus the existing FLS extractor
`extract/agent4/extract_fls.py`.

---

## 1. Package inventory

| # | Package | Path | Build/date | Driver payload | Latest? |
|---|---|---|---|---|---|
| P1 | 2014 full install CD (ISO) | `release/SBZxR_INSTALL.iso` (269,993,984 B) | disc 2014-12-01; `Disk.id` `SBZR-CDS2D-W3-13 R4` | `6.0.102.0032`, INF 2014-11-17 | no |
| P1b | same CD, raw image | `release/SBZxR_INSTALL.bin` + `.cue` | MODE1/2352, 310,071,216 B | same | no |
| P1c | same CD, extracted tree | `cd/` | 551 files | same | no |
| P2 | CD install database | `cd/Audio/Sound Blaster ZxR.msi` | InstallShield 2008 Premier 14, 2014-12-01; `Setup.ini` ProductVersion `1.00.28` | references P1 driver files | no |
| P3 | ZxR driver installer v1.0.0.1 | `release/SBZxRDriverInstaller.exe` (4,855,592 B) | Inno stub 2016-04-06; payload 2020-10-30 | `6.0.102.0074` | no |
| P3b | same installer inside VM ISO | `vm/drivers.iso` → `/SBZXRDRI.EXE;1` | identical bytes to P3 | `6.0.102.0074` | no |
| P4 | ZxR driver installer v1.0.0.2 | `master_x/tmp/ZDriver/SBZxRDriverInstaller.exe` (4,901,824 B) | Inno stub 2016-04-06; payload 2020-12-01 | `6.0.102.0075` | **yes (kernel)** |
| P5 | Sound Blaster Command full | `master_x/tmp/SBCommand/CreativeSBCommandSetupFull_3.4.98.00.exe` (122,391,296 B) | 3.4.98.0, 2020-03-14 | **no driver files** | latest UI in captures |
| P6 | Creative Add-Ons | `master_x/tmp/AddOn/AddOnMasterInstaller_1.0.03.00.exe` (18,022,432 B) | 1.0.3.0, 2020-03-14 | no driver; ALchemy + HOAL only (80 files) | — |
| P7 | unpacked `[0]` blob | `master/[0]` (146,212,152 B) | `master/.rsrc/1033/version.txt` = 3.4.98.0 | unusable as-is (Inno `[0]` data dump) | — |

Hashes:

| file | sha256 |
|---|---|
| `release/SBZxRDriverInstaller.exe` | `4b3f2e57906cd88d1e601f3f8c42dd7fc55c3c2f0eb04e86d7329e453370349e` |
| `master_x/tmp/ZDriver/SBZxRDriverInstaller.exe` | `e5655fcce983b8180d114618a9d67501758bcdf9d6991f3bdd421718d06ce49d` |
| `master_x/tmp/SBCommand/CreativeSBCommandSetupFull_3.4.98.00.exe` | `b7c4cd355f4b52a706ac44f10adb28978f358887bbf6ed36ddaa8fe978f9b90f` |
| `master_x/tmp/AddOn/AddOnMasterInstaller_1.0.03.00.exe` | `352050ba902d83c33866384342cc02a98a095c34c3fe1efe3c372b431fbafdec` |
| `release/SBZxR_INSTALL.iso` | `a5200e0c4117c4dfba1fc9982e5f5bb01b5f1882eb7829a53c4aeb1bacbcc5dd` |
| 2014 `AMD64/ctHda.sys` | `ecb66a61e5ad85f63677139dc0563ab80451f8386f11807be032e35666078db6` |
| 2020 0074 `AMD64/ctHda.sys` | `6171afae64edf4af1a526820439f4dc17414fbdb53b1d8c3543baade77b99c4a` |
| 2020 0075 `AMD64/ctHda.sys` | `b84c19d4b793b8fa1456fa03bde77a810183bbfb760b022bf65a8efe21e49e74` |
| 2020 0075 `ctHda.inf` | `ec3b57aabe9f6a58310cbeb4d8238bd7af513d14865b0fae8e768ef04a17c2f3` |
| 2020 0075 `ctHda.ini` | `308e0d1970073adf950a2d3dc4a1833ef1e2d34505e7651f2661c458ca9522a6` |
| 2020 0075 `AMD64/ctHDb.sys` | `98a9bdb1b2b4c4bfcf5beae1926a6c45492b81ef533104e4b55fbf74d10e10f6` |

`release/SBZxRDriverInstaller.exe` and the `SBZXRDRI.EXE` extracted from
`vm/drivers.iso` are byte-identical (same sha256).

Extraction roots used here (all outside the repo):

```sh
innoextract -s -d /tmp/zxr_mx3 master_x/tmp/ZDriver/SBZxRDriverInstaller.exe
innoextract --list master_x/tmp/SBCommand/CreativeSBCommandSetupFull_3.4.98.00.exe
innoextract --list master_x/tmp/AddOn/AddOnMasterInstaller_1.0.03.00.exe
isoinfo -i release/SBZxR_INSTALL.iso -f
isoinfo -i vm/drivers.iso -x '/SBZXRDRI.EXE;1' > /tmp/zxr_dviso/SBZXRDRI.EXE
python3 extract/agent4/extract_fls.py <ctHda.sys> /tmp/fls75
```

**Latest driver found: `6.0.102.0075`, DriverVer `12/01/2020`, installer
`1.0.0.2`, in `master_x/tmp/ZDriver/SBZxRDriverInstaller.exe`.** P3/P3b carry
`6.0.102.0074`; P1 carries `6.0.102.0032`. Online availability of a newer build
was not checked (web search unavailable in this session); "latest" here means
latest among the captured artifacts.

---

## 2. Driver file versions per package

| file | P1 2014 CD | P3 0074 | P4 0075 |
|---|---|---|---|
| `AMD64/ctHda.sys` | 1,065,728 B / `6.0.102.0032` / PE 2014-11-17 05:06:55Z | 1,081,168 B / `6.0.102.0074` / PE 2020-10-30 09:42:05Z | 1,090,416 B / `6.0.102.0075` / PE 2020-12-01 07:37:00Z |
| `I386/ctHda.sys` | 1,028,864 B / `6.0.102.0032` | 1,043,792 B / `6.0.102.0074` | 1,053,040 B / `6.0.102.0075` |
| `AMD64/ctHDb.sys` | 34,048 B / `.0032` | 44,368 B / `.0074` | 53,616 B / `.0075` |
| `ctHda.inf` | 69,897 B / `11/17/2014, 6.0.102.0032` | 68,838 B / `10/30/2020, 6.0.102.0074` | 68,838 B / `12/01/2020, 6.0.102.0075` |
| `ctHda.ini` (install/coinstaller INI, `Ver=`) | 22,391 B / `1.02.0032` | 21,335 B / `1.02.0074` | 21,335 B / `1.02.0075` |
| catalogs | `cthda.cat` 36,502; `cthda64.cat` 46,992 | `cthda.cat` 22,201; `cthda32.cat` 85,594; `cthda64.cat` 85,602 | same names/sizes as 0074 |

Notes:

- There is **no `.inx`** in any Z driver package. `ctHda.ini` is the
  install/co-installer configuration (`[INFInstall.*]`, `[ExeFiles.*]`,
  `[Mapper]`), not an INX.
- Between 0074 and 0075 the INF and INI differ **only** in `DriverVer`/`Ver`:

  ```text
  diff ctHda.inf(0074) ctHda.inf(0075)   -> 2 changed lines (DriverVer)
  diff ctHda.ini(0074) ctHda.ini(0075)   -> 2 changed lines (Ver=)
  ```

  All device IDs, pin configs, GPIO, DAC maps and driver settings are identical.
- The 2014 INF has `[Manufacturer] … = Creative, NTAMD64` only (no
  `[Creative.NTX86]`), although 32-bit binaries exist under `I386/`.
  2020 INFs add the full `.NTX86` install path.

User-mode binaries in the same trees:

| file | 2014 | 0074 | 0075 |
|---|---|---|---|
| `AMD64/CtHdaC64.DLL` | `6.0.102.0032` | `6.0.102.0074` | `6.0.102.0075` (651,216 B) |
| `AMD64/CtHSvc64.EXE` | `6.0.102.0032` | `6.0.102.0074` | `6.0.102.0075` (140,240 B) |
| `AMD64/CtHdAs64.DLL` | `6.0.102.0032` | `6.0.102.0074` | `6.0.102.0075` |
| `AMD64/CTHRFX64.dll` (APO) | `1.2.34.0` | `1.2.97.0` | `1.2.97.0` |
| `AMD64/CTHMLX64.dll` (APO shell) | `1.0.6.0` | `2.0.7.0` | `2.0.7.0` |
| `AMD64/ctDco64.dll` (co-installer) | `0.5.9.63` | `0.5.9.65` | `0.5.9.65` |

---

## 3. INF device IDs, exact lines, and card mapping

Sources:

- 2014: `cd/Audio/program files/Creative/Sound Blaster Z-Series/Program/Driver/ctHda.inf`
  (`[Creative.NTAMD64]` lines 67–95; no `[Creative.NTX86]`).
- 2020: `…/SBZZxRDriver/Driver/ctHda.inf` (`[Creative.NTX86]` lines 42–59,
  `[Creative.NTAMD64]` lines 61–78).

### 3.1 PCI controller (HDA bus) — `PCI\VEN_1102&DEV_0012&SUBSYS_xx`

| SUBSYS | 2014 label | 2020 label | Card |
|---|---|---|---|
| `00101102` | `Creative.Recon3D.HDBDesc` | `Creative.SoundBlasterZ.HDBDesc` | **conflict** — see note |
| `00231102` | `SoundBlasterZ.HDBDesc` | `SoundBlasterZ.HDBDesc` | Z |
| `00241102` | `SoundBlasterZ.HDBDesc` | `SoundBlasterZ.HDBDesc` | Z |
| `00251102` | `SoundBlasterZx.HDBDesc` | `SoundBlasterZx.HDBDesc` | Zx |
| `00271102` | `SoundBlasterZ.HDBDesc` | `SoundBlasterZ.HDBDesc` | Z |
| `00281102` | — | `SoundBlasterZ.HDBDesc` | Z SE (new in 2020) |
| `00331102` | `SoundBlasterZxR.HDBDesc` | `SoundBlasterZxR.HDBDesc` | ZxR |
| `F0121102`, `0013…00181102` | `Recon3D` | — (dropped) | Recon3D |

### 3.2 HDA codec — `HDAUDIO\FUNC_01&VEN_1102&DEV_0011&SUBSYS_1102xx`

This is the ID Linux binds to the codec (`snd-hda-codec-creative`), not the PCI
controller ID.

| codec SUBSYS | 2014 | 2020 | INF string | Card |
|---|---|---|---|---|
| `11020023` | `SoundCore3D` | `SoundCore3D.NT*` | `Creative.SoundBlasterZ.SoundCore3DDesc` | Z |
| `11020024` | `SoundCore3D` | `SoundCore3D.NT*` | `Creative.SoundBlasterZ.SoundCore3DDesc` | Z |
| `11020025` | `SoundCore3D` | `SoundCore3D.NT*` | `Creative.SoundBlasterZx.SoundCore3DDesc` | Zx |
| `11020027` | `SoundCore3D` | `SoundCore3D.NT*` | `Creative.SoundBlasterZ.SoundCore3DDesc` | Z |
| `11020028` | — | `SoundCore3D.NT*` | `Creative.SoundBlasterZWE.SoundCore3DDesc` = "Sound Blaster Z SE" | Z SE (new in 2020) |
| `11020033` | `SoundCore3D` | `SoundCore3D.NT*` | `Creative.SoundBlasterZxR.SoundCore3DDesc` | ZxR |
| `1102003F` | `MSHDAudio` | `MSHDAudio` | `Creative.SoundBlasterZxRDB.SoundCore3DDesc` | ZxR DBpro |
| `11020010`, `11020013`–`11020018`, `1102F012` | `Recon3D` | — (dropped) | Recon3D |

`CodecType_<subsys>` in `[SetupCodec.AddReg]` (bus-filter key
`HKLM\SYSTEM\CurrentControlSet\Control\cthdb\CodecConfig`):

```text
2020: CodecType_11020023/24/25/27/28 = "Zx"    CodecType_11020033 = "ZxR"
2014: same, minus 11020028; plus 0013–0018 = "Recon3D"
```

So the driver internally groups Z, Zx **and Z SE** as codec type `"Zx"`; only
`0033` is `"ZxR"`. `003F` has no `CodecType` entry and is installed by
`MSHDAudio` (Microsoft `hdaudio.inf`), i.e. no Creative codec driver.

### 3.3 ID coverage per package

| Card | 2014 CD (0032) | 2020 (0074/0075) | SBCommand 3.4.98 | AE-9/AE-7 |
|---|---|---|---|---|
| Z | yes (`0023/0024/0027`, codec `0023/0024/0027`) | yes | yes (`Product/Z`) | no |
| Zx | yes (`0025`) | yes | yes (`Product/Zx`) | no |
| ZxR | yes (`0033`, DBpro `003F`) | yes | yes (`Product/ZxR`) | no |
| Z SE | **no** | yes (`0028`, codec `0028`) | yes (`Product/ZSE`) | no |
| AE-5/AE-7/AE-9 | no | no | yes (`Product/AE5, AE7, AE9, AE9PE`) | separate packages |

**AE cards are not supported by any Z driver package.** The Z INF contains no
AE-5/AE-7/AE-9 PCI or codec IDs.

Note on `00101102`: the PCI subsystem appears in both INFs but with different
labels (Recon3D in 2014, SoundBlasterZ in 2020). Neither 2020 INF nor the 2020
`[Mapper]` pairs it with codec `11020010`, and codec `11020010` is only in the
2014 Recon3D list. Treat this PCI-only entry as **legacy/unresolved**, not as a
Z card ID.

---

## 4. User-mode companions

### 4.1 2014 CD (`cd/`)

| Component | Path | Version |
|---|---|---|
| Control panel | `cd/Audio/program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/SBZ.exe` | 2.15.4.0 |
| Panel resources | same dir, `SBTRed.dll`, `en-US/SBZ.resources.dll` | 2.15.0.0 / 2.15.4.0 |
| Speaker calibration | `…/Sound Blaster Speaker Setup/SBSpkCal.exe` + `.rsc/.wav` | 4.0.7.0 |
| Audio service | `cd/Audio/program files/Creative/Shared Files/CTAudSvc.exe` | 3.81.2.0 |
| Driver service | `…/Program/Driver/AMD64/CtHSvc64.EXE` | 6.0.102.0032 |
| Control interface | `…/Driver/AMD64/CtHdaC64.DLL` | 6.0.102.0032 |
| ASIO | `…/Driver/AMD64/CtHdAs64.DLL` | 6.0.102.0032 |
| Render APO | `…/Driver/AMD64/CTHRFX64.dll` + `CTHRFX64.hda` | 1.2.34.0 |
| APO shell | `…/Driver/AMD64/CTHMLX64.dll` + `CTHMLX64.hda` | 1.0.6.0 |
| DDL encoder | `cd/Audio/extras/Audio/DDL/` → `extract/cabs/DDL/SharedFiles/CTDDLEnc.dll` | 3.1.5.0 |
| DTS encoder | `cd/Audio/extras/Audio/DTSCon/` → `extract/cabs/DTSCon/SharedFiles/CTDTSIEn.dll` | 3.2.0.0 |
| ALchemy / legacy | `cd/Audio/extras/Audio/ALchemy/`, `extras/CTShared/…` | — |

The 2014 CD is the only captured package with the control panel, DDL/DTS
encoders and speaker calibration.

### 4.2 2020 driver packages (`P3`, `P4`)

Extracted to
`…/pf/Creative/Sound Blaster Z Series Driver/SBZZxRDriver/Driver/`.
They contain **only** the driver tree: `ctHda.sys`, `ctHDb.sys`, INF/INI,
catalogs, `CtHdaC64.DLL`/`CtHdaCtl.DLL`, `CtHdAs64.DLL`/`CtHdAsio.DLL`,
`CtHSvc64.EXE`/`CtHdaSvc.EXE`, `CTHRFX*.dll/.hda`, `CTHMLX*.dll/.hda`,
co-installer, `AddMCat`/`AddCat`. No control panel, no DDL/DTS, no extras, no
MSI.

### 4.3 Sound Blaster Command 3.4.98.00 (`P5`, extracted `sbcommand_x/`)

- App: `sbcommand_x/app/Creative.SBCommand.exe` 3.4.98.0.
- Per-product data (presets, profiles, EQ, product DLL):
  `sbcommand_x/commonappdata/Creative/SBCommand/Product/{Z,Zx,ZxR,ZSE}/`.
  (`ZSE` exists in this UI generation; no `AE-…` driver is bundled.)
- Platform helpers of interest:
  `CTAudEp.dll` 3.97.8.0, `CTDrvLedMgr.dll` 1.0.0.35, `CTHID.dll` 1.7.53.0,
  `Creative.Platform.Devices.dll` 2.4.67.0, `Creative.Platform.Mixer.dll` 2.4.67.0,
  `Interop.EfxNodeInfo.dll` 1.0.0.10.
- **No `.sys`/`.inf`/driver payload** in the installer (confirmed with
  `innoextract --list … | grep -E 'cthda|\.sys"'` → empty). P5 is the modern UI
  reference, not a driver source.

### 4.4 Add-Ons 1.0.03.00 (`P6`)

Only `tmp/Alchemy/` (43 files) and `tmp/HOAL/` (37 files) — legacy
DirectSound→OpenAL / OpenAL installers. Nothing driver-related.

### 4.5 Services installed by the INF

`ctHda.inf` installs `cthda` (kernel, `SERVICE_DEMAND_START`) and
`CtHdaSvc` (`SERVICE_WIN32_OWN_PROCESS`, auto-start) from
`%10%\system32\CtHdaSvc.exe` / `%10%\SysWOW64\CtHdaSvc.exe`; WOW64 uses
`CtHSvc64.exe` via `[CtHSvc64_Service_Install]`. `ctHDb.sys` is installed as a
lower filter of `hdaudbus` by `[HDABusFilter.AddReg]` (`LowerFilters=cthdb`).

---

## 5. Firmware

**There is no `ctefx.bin` (or any standalone firmware file) in any package.**
`find /home/darknik/work -iname '*ctefx*'` returns nothing, and the CD/extracted
driver trees contain no `.fw`/firmware payload.

The DSP firmware is embedded in `ctHda.sys` as `MXFL` (`0x4c46584d`) FLS segment
chains. Re-running `extract/agent4/extract_fls.py` on all three x64 builds gives
the **same eleven raw chains and the same eight top-level images**, with only
file offsets moving:

| top-level image | 2014 offset | 2020 (0074/0075) offset | size | sha256 |
|---|---|---:|---:|---|
| main DSP OS | `0x020260` | `0x021320` | 655,436 | `90ba1de2e2d088c2a42bd111c970f8ee3d986a3057a83bf5b3b5f187c7287e86` |
| — | `0x0c0460` | `0x0c1520` | 30,684 | `1537faa212f929c24003c067fac288a2989b73db885c144d2a034cfd9cbf97f3` |
| — | `0x0c7c40` | `0x0c8d00` | 6,896 | `6d29ddb5b5f2c062204e7a9358b36b67a1aca626e1ea6fc08e844a224fa5391a` |
| — | `0x0c9730` | `0x0ca7f0` | 2,584 | `6de1f2074b3ca22d83b0b8ef91f930d71e29c53cb5ac574ec226b5888e9f7120` |
| — | `0x0ca2e0` | `0x0cb3a0` | 60,024 | `1d369f6135fcecae80f1f84d47702bbbc1f47d0fd3d274cdc79cda1d1cdc51af` |
| — | `0x0d8d60` | `0x0d9e20` | 16,024 | `529b03717f2ec4b0e737fa179926a36dd9f93849f04ccb945758e33c7eb44d9a` |
| — | `0x0dcd60` | `0x0dde20` | 34,784 | `dc4af47be51cee3b61fa014a9b5b0637bd5caf69b2222bbf4ccdc899cadbcd9a` |
| — | `0x0e5540` | `0x0e6600` | 1,048 | `47acee627b235e7eee2f93d4122c61d39a0909479cd1dc7fc7db078806c19958` |

Nested re-walks (do not load twice): 432 B, 392 B, 352 B chains
(`ecc0740b…`, `a03cd150…`, `947203ff…`). The 655,436-byte image is the main
SoundCore3D DSP OS and is byte-identical in 2014, 0074 and 0075. **Firmware did
not change between any Z driver build captured; only kernel code did.**

---

## 6. Missing / unreadable, and what a Linux implementation needs

Missing or unusable:

- `release/download.bin` is HTML (Creative support page); `release/softpedia.html`
  is a Cloudflare challenge. Neither is an installer. The exact download URL of
  P3 was not recorded; provenance is hash + Inno payload only.
- `master/[0]` is a 146 MB dump of the Inno `[0]` data section (starts
  `7a 6c 62 1a 4d 5a`), not a mountable package. Use `master_x/tmp/…` instead.
- P5/P6 installers contain no driver; the Z driver cannot be recovered from them.
- `vm/drivers.iso` is only a wrapper for P3 (1.0.0.1), i.e. 0074, not 0075.
- `vm/autounattend.xml` only sets `HKLM\SYSTEM\Setup\LabConfig` TPM/SecureBoot/
  RAM/CPU/storage bypasses; it does not install or reference any driver package.
- Online "latest" status of 0075 is unverified (no web access this session).
- The 2014 MSI is a reference database (no embedded cab); driver payload comes
  from the CD tree at `cd/Audio/program files/…`.
- `00101102` has contradictory labels and no matching 2020 codec ID (unknown).

What to take from each package:

| package | use for Linux |
|---|---|
| P4 0075 (`ctHda.sys`, INF) | canonical kernel init/verb/GPIO/DAC/firmware-selector behaviour; authoritative device-ID list including Z SE; 0075 > 0074 > 0032 |
| P3 0074 | delta baseline for "what changed in 0075" (INF/INI identical except version) |
| P1 2014 CD | control-panel semantics/defaults, DDL/DTS encoders, speaker calibration, MSI feature ownership |
| P5 SBCommand 3.4.98 | modern per-card product config (`Product/Z,Zx,ZxR,ZSE`), HID/LED/endpoint behaviour |
| P6 Add-Ons | legacy ALchemy/HOAL only; no driver relevance |

---

## 7. What this means for our driver

1. **Target the 0075 IDs first**, because 0075 is the newest kernel build and the
   INF is ID-identical to 0074:
   - PCI: `1102:0012` with subsystems `0033` (ZxR), `0023/0024/0027` (Z),
     `0025` (Zx), `0028` (Z SE), plus `003F` DBpro (no Creative codec driver).
   - Codec: `HDAUDIO 1102:0011` with subsystem `11020033` (ZxR), `11020023/24/27`
     (Z), `11020025` (Zx), `11020028` (Z SE), `1102003F` (DBpro).
2. **Z SE is the only new card in 2020**: codec `11020028` ("ZWE"), grouped as
   `CodecType "Zx"`, with Z-style pin/GPIO/DAC map. Implement it in the Z family,
   not as a new family.
3. **ZxR `0033` remains unique**: `CodecType "ZxR"`, I2S DAC, ASI pin map,
   surround/HP mute pins, DBpro `003F` excluded. Do not fold Z/Zx/Z SE and ZxR
   init into one unconditional path.
4. **Firmware**: no external blob to ship; use the embedded FLS images from the
   driver. Start from the 655,436-byte image
   (`90ba1de2…7287e86`) and the existing extraction path; the selector in
   `ctHda.sys` decides which of the eight top-level images a given card loads
   (see findings 11/14 for the routing).
5. **Init order to target**: `cthdb` as HDA bus lower filter → `cthda` function
   driver → codec init/verbs → FLS download → DAC/GPIO routing → APO/control
   interface. The INF’s `PinConfig\11020033`, `CodecConfig\11020033` (ASI pins,
   mute pins, `UseI2SDAC`, `PMR1_PDSNS`) and `DriverSettings\11020033` are the
   exact ZxR defaults to reproduce; the `11020028` blocks give Z SE defaults.
6. **User-mode parity** comes from P1 (panel/DDL/DTS/calibration) and P5
   (`Product/{Z,Zx,ZxR,ZSE}` presets), not from the 2020 driver tree.
