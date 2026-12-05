# 01 — Package cartography (ZxR Windows payload)

Status: **done (wave 1)** · Role: package cartographer · Read-only on hardware/repos.

Primary source is now the **2020 driver package** (`SBZxRDriverInstaller.exe`,
`6.0.102.0074`, DriverVer 10/30/2020). The 2014 CD (`6.0.102.0032`) is kept as
the reference for the *user-mode* stack, because the 2020 installer ships the driver
tree only: no control panel, no DDL/DTS installers, no extras (the APO modules
themselves are present). Where the two disagree, treat the 2020 binary as
authoritative for kernel and APO behaviour and the CD as authoritative for the
control panel/DDL/DTS.

---

## 0. Headline facts

1. **The CD is a 2014-era full install disc** (archive.org item `sbzxrinstall`);
   the 2020 download is a **driver-tree-only Inno Setup 5.5.7 package** (kernel,
   services, control interface, ASIO and both APO modules — but no control panel,
   DDL/DTS or extras). The 2020 package does not supersede the CD's user-mode
   UI/encoder payload.
2. **The DSP firmware did not change.** Both `ctHda.sys` builds embed the same
   eight top-level FLS images (twelve `MXFL` chains, four nested). The
   655,436-byte primary image at `0x20260` (CD, x64) / `0x21320` (2020, x64) has
   SHA-256 `90ba1de2…7287e86` — byte-identical to the
   AE-9 image the Linux driver already extracts (`extract_firmware.py`).
3. **The ZxR INF defaults did not change.** All 52 `11020033` (ZxR) lines in
   `ctHda.inf` are identical between 2014 and 2020; the 2020 INF adds the Z SE
   (`11020028`), a 32-bit install path, and drops Recon3D IDs.
4. The 2020 APO/control-interface user-mode DLLs *did* change materially
   (`CTHRFX64` 1.2.34→1.2.97, `CTHMLX64` 1.0.6→2.0.7, `CtHdaC64` +5 %), and the
   signed `.hda` preset blobs changed. Those are the deltas agents 3/5/7 must
   re-read; the INF/INI and firmware claims from the CD still hold.
5. The CD MSI is an **InstallShield database that references files on the CD**,
   not a container: `Media` has one row (`DISK1`, `LastSequence 208`, empty
   `Cabinet`) and a 208-row `File` table. It contains no driver/APO payload.

---

## 1. Scope, rules, environment

In scope: everything on the CD that a Linux reimplementation could learn from
(driver binaries, INF/INI/HDA, APOs, services, control panel, DDL/DTS/ALchemy
installers, MSI/cabs, docs), plus the 2020 official package as a delta.

Out of scope / not done: no Windows binary executed, no decompilation copied,
no mixer/module/audio changes, no repo edits outside this file.

Tools: `python3` + `pefile 2024.8.26`, `7z 26.06`, `cabextract`, `strings`,
`openssl`. Two tools were fetched into `/tmp` only (no system install):
`unshield 1.4.2` (Debian .deb unpacked in `/tmp/unsh`) for InstallShield
`ISc(` cabs, and `msiinfo`/`libmsi` (Fedora RPMs unpacked in `/tmp/msit`) for
MSI tables.

Extraction roots (outside the repo, per rules):

```
/home/darknik/work/zxr-v2-win/extract/msi      MSI streams (7z)
/home/darknik/work/zxr-v2-win/extract/cabs     MSCF cabs (7z)        82 MB
/home/darknik/work/zxr-v2-win/extract/iscabs   InstallShield cabs   49 MB
```

Key commands (reproducible):

```sh
# PE inventory + hashes
python3 /tmp/pe_scan.py                # pefile walk of cd/, JSON to /tmp/pe_inventory.json
# MSI
7z x -oextract/msi "cd/Audio/Sound Blaster ZxR.msi"
LD_LIBRARY_PATH=/tmp/msit/usr/lib64 /tmp/msit/usr/bin/msiinfo export "$MSI" File
# cabs
bash /tmp/extract_cabs.sh              # 7z for MSCF
LD_LIBRARY_PATH=/tmp/unsh/usr/lib/x86_64-linux-gnu \
  /tmp/unsh/usr/bin/unshield -d OUT x cab/Data1.cab
# firmware walk (MXFL = 0x4c46584d, struct dsp_image_seg as in extract_firmware.py)
python3 - <<'PY' ... PY
```

---

## 2. Provenance and integrity

| item | value |
|---|---|
| CD image | `release/SBZxR_INSTALL.iso`, 269,993,984 B, sha256 `a5200e0c4117c4dfba1fc9982e5f5bb01b5f1882eb7829a53c4aeb1bacbcc5dd` |
| CD image (raw) | `release/SBZxR_INSTALL.bin` + `.cue`, 310,071,216 B (MODE1/2352) |
| archive.org item | `sbzxrinstall` (upload 2020-02-13; disc dated 2013, content built 2014-12-01) |
| extracted CD | `zxr-v2-win/cd/`, 551 files, 268,342,660 B |
| 2020 installer | `release/SBZxRDriverInstaller.exe`, 4,855,592 B, sha256 `4b3f2e57906cd88d1e601f3f8c42dd7fc55c3c2f0eb04e86d7329e453370349e` (Authenticode present, 8,688 B) |
| 2020 payload | `release/SBZxRDriverInstaller_x/`, 51 files, 10,525,367 B |
| manifest | `manifest.sha256`: 12 CD artifacts + 10 release artifacts |

The ISO hash was added to `manifest.sha256` by the acquisition agent and has
not been re-derived from the raw `.bin` here (the `.bin` was not parsed; the ISO
is the mounted/extracted tree used throughout). **Uncertainty:** if provenance
of the ISO matters, verify the `.bin`→ISO conversion separately.

PE `TimeDateStamp` is UTC and reliable; on-disc mtimes are +02:00 (ISO local
time), e.g. `ctHda.sys` mtime 07:21 vs PE stamp 05:06 UTC. Use PE stamps.

---

## 3. CD inventory

### 3.1 Layout

```
Audio/
  0x0404.ini … 0x0804.ini     per-locale installer strings (2007)
  *.mst                       13 MST transforms (2014-12-01)
  setup.exe, Setup.ini        CD launcher + InstallShield bootstrap
  Sound Blaster ZxR.msi       6,073,856 B install database
  program files/Creative/
    Shared Files/CTAudSvc.exe
    Sound Blaster Z-Series/
      Program/Driver/         kernel + INF/INI/HDA/cats (+ AMD64, I386, Lang)
      Sound Blaster Z-Series Control Panel/
      Sound Blaster Speaker Setup/
      Sound Blaster ZxR Documentation/
  extras/Audio/{ALchemy,AutoUpd,DDL,DTSCon,Diagnose,Register,Setup}/…
  extras/CTShared/{CTRedist/{CADI,HOAL},LaunchEx/PIDInst,MSRedist,Shared,WinDir,WinSys}
FCC/ License/ Manual/ Notices/ Warranty/   docs and legal
```

`Audio/setup.exe` is 355,784 B, v1.00.28 (2007) — an InstallShield launcher for
the MSI. `Audio/*.mst` are 14 locale transforms (1028…2052).

### 3.2 Driver binaries on the CD (version 6.0.102.0032)

| file | size | FileVersion | description | sha256 |
|---|---:|---|---|---|
| `AMD64/AddMCat.exe` | 42496 | 1.0.0.1 | Installation of Catalog File | `af42407ec1fc1bc5b4fb88a4919cb8e4baca17a77ae0f22a40065ea382a14f0d` |
| `AMD64/CTHMLX64.dll` | 72704 | 1.0.6.0 | Creative APO Shell Module | `ad33355fd543ad317e7960976f6d27637c083bed8c8547d45b292d38a67b5580` |
| `AMD64/CTHRFX64.dll` | 2353432 | 1.2.34.0 | Creative Audio Processing Object Module | `bd9f88b2b85cf7b470d8ff9b1cd399ba3ad8e150577fafa0b224da47a087fc76` |
| `AMD64/CtHSvc64.EXE` | 121344 | 6.0.102.0032-1.02.0000 | Sound Blaster Audio Service | `18103c3a3500a1061f2a92d99f8dcfa34b453e9bb211de3fd88bb433a8c981af` |
| `AMD64/CtHdAs64.DLL` | 176128 | 6.0.102.0032-1.02.0000 | Creative SBZ Series ASIO Interface | `b6957a500ec64fd99541d1cf8b130c093c64db77224c2630e3e7a130965ad33f` |
| `AMD64/CtHdaC64.DLL` | 601600 | 6.0.102.0032-1.02.0000 | Sound Blaster Audio Control Interface | `cb93a99df92c24f3704e2fcfbe4c94b54730c41c7ebbc326fe90012ffccf2765` |
| `AMD64/ctDco64.dll` | 235520 | 0, 5, 9, 63 | CtDvInst | `71594654f83a0c2f61e5e9b7325bc5f9a7ef6cc7d00bccea297971ab5fc7bf9b` |
| `AMD64/ctHDb.sys` | 34048 | 6.0.102.0032-1.02.0000 | Sound Blaster Audio Controller Driver | `8f5982f8a59cd68a28c1b9e68dca37be16a936250bd0fc3fb3d195a8ba73738b` |
| `AMD64/ctHda.sys` | 1065728 | 6.0.102.0032-1.02.0000 | Sound Blaster Audio Driver | `ecb66a61e5ad85f63677139dc0563ab80451f8386f11807be032e35666078db6` |
| `I386/AddMCat.exe` | 42496 | 1.0.0.1 | Installation of Catalog File | `af42407ec1fc1bc5b4fb88a4919cb8e4baca17a77ae0f22a40065ea382a14f0d` |
| `I386/CTHMLX32.dll` | 62464 | 1.0.6.0 | Creative APO Shell Module | `af5d0195d3409f4a6dfffc791c6a97ade939aa95ac0890a569cb60c733fb2416` |
| `I386/CTHRFX32.dll` | 1957144 | 1.2.34.0 | Creative Audio Processing Object Module | `d4b077c3d7adecc0dbc3706b7a5c75d6fe3b27b79a2f5cf5dc5ec1917a6a8ca6` |
| `I386/CtEpDef32.exe` | 22528 | 1, 0, 0, 5 |  | `2fbc7de57cd3dbb5e0a23c054698ca86bb081251c94b81825d20ab39f30b4285` |
| `I386/CtHdAsio.DLL` | 164864 | 6.0.102.0032-1.02.0000 | Creative SBZ Series ASIO Interface | `9591263435be6820e828866be64cff0ffb977c788f27e031067c178132d21098` |
| `I386/CtHdaCtl.DLL` | 496640 | 6.0.102.0032-1.02.0000 | Sound Blaster Audio Control Interface | `9330e8b933703c93c0e7567c69dddd86c196ea8cd016f862018a346ad7422b09` |
| `I386/CtHdaSvc.EXE` | 114176 | 6.0.102.0032-1.02.0000 | Sound Blaster Audio Service | `6de0adb044a96cb787d2b9535107951149f7f45c87327901f6f7612df756f49d` |
| `I386/ctDco32.dll` | 196608 | 0, 5, 0, 63 | CtDvInst | `227ac9ebef22799ccad389119c123bff490bd49dadc1e8565b6210ad5e72d8c1` |
| `I386/ctHDb.sys` | 31488 | 6.0.102.0032-1.02.0000 | Sound Blaster Audio Controller Driver | `5e07bbce9f3659fff542543c983bbb97c2f5b646db54313bb144534f57c212ff` |
| `I386/ctHda.sys` | 1028864 | 6.0.102.0032-1.02.0000 | Sound Blaster Audio Driver | `62e5126a25440f2e5847e249ed0d230cf49be3607e19021ccbf8a8517948af59` |

Notes:
- `ctHda.sys` is the audio function driver; `ctHDb.sys` the HDA bus filter.
- `CtHdaC64.DLL`/`CtHdaCtl.DLL` = control interface; `CtHdAs64.DLL`/`CtHdAsio.DLL`
  = ASIO; `CtHSvc64.EXE`/`CtHdaSvc.EXE` = audio service.
- `CTHRFX64.dll` = APO module (`CTAPO.DLL`), `CTHMLX*.dll` = APO shell.
- FileVersion strings are reported verbatim; the driver uses the non-standard
  `6.0.102.0032-1.02.0000` format.

`ctHda.inf` = 69,897 B, DriverVer `11/17/2014, 6.0.102.0032`; `ctHda.ini` =
22,391 B, `Ver=1.02.0032`. Catalogs: `cthda.cat` 36,502 B,
`cthda64.cat` 46,992 B (no 32-bit catalog).

### 3.3 User-mode stack on the CD (2014 build)

| file | size | FileVersion | description | sha256 |
|---|---:|---|---|---|
| `SBZ.exe` | 877056 | 2.15.4.0 | Sound Blaster Control Panel | `b007846ca450f3b5e18a10656357e991cbc385c1b883185caf977005bf3e21ce` |
| `SBTRed.dll` | 3813888 | 2.15.0.0 | Sound Blaster Control Panel | `d17b603a24de53c7af1d22babcb17d42f4178cbef6bb0b0aee0aaf2192f79d4c` |
| `CTAudEp.dll` | 555008 | 3.93.0.0 | Audio Endpoint Selection | `78cc28da5d5d2a45671725023a98d5defa73da3af2c998e8a224489813c70bd2` |
| `CTGetPdt.dll` | 66560 | 1.0.31.0 | CTGetPdt Dynamic Link Library | `fba00e5703f1d6a00542d6c4c0875e7181515eb60378f6e3bd0357b9c8fde494` |
| `CTMFPlay.dll` | 81920 | 1.0.1.0 | Creative Media Playback Engine | `4ca6655286122ee126b1b947a959354e54bbf248f3fff625b841db98969061ce` |
| `CTMFSess.dll` | 95744 | 1.1.3.0 | CTMFSess Dynamic Link Library | `30531e6ca4fcb849c10223ce0baa5e1d8186a97dcb2b7e0e6a0e599705650d45` |
| `CTLoadRs.dll` | 238080 | 2.0.7.0 | CTLoadRs Dynamic Link Library | `de3be43b4c164b8fd622d4691350f721f72cd34b8957776fd35ba6cd8a39030d` |
| `HKDetect.dll` | 251904 | 1.0.6.0 | HKDetect.dll | `e2bfe6b6d53e2d9c43351d756a1ca614b4d1d683c329556c6b9b286437ad0e49` |
| `HookWndU.dll` | 825856 | 1.90.61.0 | Creative Dialog Skin Engine | `2e0bb3e047c4d32a65f662866e86985f5dba5367edae3f415dd7486984b2064f` |
| `HWAboutU.DLL` | 236544 | 1.0.25.0 | Creative Dialog Skin Engine About Box | `33e22acd4849ce42634da10ea1f9740cd42468886e5618df2a213f009a8d418a` |
| `Interop.CtSndCr.dll` | 45056 | 1.0.0.48 |   | `4740a890d7dca3e3705d593bb6ae4c41e50807663a61c27473156828d3243c10` |
| `CTSUAppu.exe` | 439008 | 1.0.19.0 | Creative Software AutoUpdate Manager | `dce08ff7b1358bd155d9d9b5b1d47647e1173095ae20a8f50e8d1f1f78a16559` |
| `CTSUUtil.dll` | 270336 | 1, 0, 2, 0 | Creative Software Update Utility | `a3059a06f81dfbfdc5fe51d73ae11cf7e6bf650bcc3d9312d2421d0adab38442` |
| `en-US/SBZ.resources.dll` | 1089536 | 2.15.4.0 | Sound Blaster Control Panel | `25e4ded04ed85c35da18acd553fd7d915f4fc02adc0a0f2238961fa24ef109eb` |
| `Speaker Setup/SBSpkCal.exe` | 585800 | 4.0.7.0 | Sound Blaster Speaker Setup | `0ba5b281cf166b4ffa38ee08184b2916231cfdc84eb8581d4efa49c3167f26c2` |
| `Speaker Setup/CTAudEp.dll` | 536064 | 3.84.0.0 | Audio Endpoint Selection | `677bc51fbb11ebb89ac12f9a0afa367663cc157649df98306c173bcca68f480c` |
| `Speaker Setup/CTLoadRs.dll` | 238080 | 2.0.7.0 | CTLoadRs Dynamic Link Library | `de3be43b4c164b8fd622d4691350f721f72cd34b8957776fd35ba6cd8a39030d` |
| `Speaker Setup/HookWndU.dll` | 401408 | 1.89.0.0 | Creative Dialog Skin Engine | `ca3715d722e975e41db23faea73323aa5f8c80123ab1304275141891f3d2fab5` |
| `Speaker Setup/HWAboutU.DLL` | 236544 | 1.0.25.0 | Creative Dialog Skin Engine About Box | `33e22acd4849ce42634da10ea1f9740cd42468886e5618df2a213f009a8d418a` |
| `Shared Files/CTAudSvc.exe` | 423424 | 3.81.2.0 | Creative Audio Service | `68995f291422f2c5a2c9c4c673272754e3ac49ed53d6197675eb9e19028163c5` |

The control panel is .NET/C++ (SBZ.exe + SBTRed.dll); `SBZ.resources.dll` are
per-language resource assemblies (2.15.4.0). `Sound Blaster Speaker Setup` adds
`SBSpkCal.exe` 585,800 B (4.0.7.0) with tone/noise `.wav` files. `CTAudSvc.exe`
(Shared Files) is the audio service host.

### 3.4 Extras / installers on the CD

Each extra is an InstallShield 5/6 package (`setup.exe` + `setup.ibt` + `*.cab`),
installed by the MSI's custom actions. Payload that matters:

| payload | size | FileVersion | role | sha256 |
|---|---:|---|---|---|
| `CTDDLEnc.dll` | 170176 | 3.1.5.0 | Dolby Digital Live encoder APO | `2c279e2932e8bc4b7633988d04da91e51600cb944f624d18390864d574ecb7ba` |
| `CTDTSIEn.dll` | 276160 | 3.2.0.0 | DTS Interactive encoder APO | `c3f5e6626708978156ccd4ce41e840d76d073efcae0a07fedfdfa5f404064bb4` |
| `CTDDLSvc.dll` | 293888 | 2.80.012 | DDL install/service helper | `c9f68350322ed8d0dce4fbb589ac7a295deaa2dd9b97f8b063932196efad3880` |
| `CTDTSSvc.dll` | 293888 | 2.80.012 | DTS install/service helper | `ab611295408ecf589c8c9062e69bac32d9c6f863bae7ecab91d743d665b36b31` |
| `CTOPT399.dll (x64)` | 88576 | 3.0.7.0 | DDL option/licensing | `68fa11c3ac4efa98d1a961f979114903d345201e2e4442dd4c188d69506c2f9d` |
| `CTOPT399.dll (x86)` | 79360 | 3.0.7.0 | DDL option/licensing | `21d826a9585fc3125e6cadea3d92674a1a8c85c4c4eb6b435c12160b6f95a1ce` |
| `CTOPT352.dll (x64)` | 183808 | 3.0.9.0 | DTS option/licensing | `66106a336d93935a9f48da6b1278b96ba93d4645bf33e6be7d2d9ddd80f2a4c5` |
| `CTChkAud.dll (x64)` | 49664 | 3.0.0.0 | audio check helper | `b7be8c4bc775c681ec087903801a7f846d05c912312b01da78813c8f29fa8395` |
| `ALchemy.exe` | 453248 | 1.4.1.0 | DirectSound->OpenAL wrapper | `2a33dbbbfca1adf943bcc7ce29cc5201c38fa4bf1d7b39182ebb378e922a161e` |
| `dsound.dll` | 1253376 | 2, 4, 2, 1 | ALchemy proxy DSound | `f30a22433fc571368c5f4d9d6171cced25c4143f1eda970b9a6b7055da4c5666` |

`DDL/SharedFiles/CTDDLEnc.dll` and `DTSCon/SharedFiles/CTDTSIEn.dll` are the
Dolby Digital Live and DTS Interactive encoder APOs — the only CD artifacts that
implement the licensed bitstream encoders. `CTOPT399.dll`/`CTOPT352.dll` and
`CTChkAud.dll` are option/licensing helpers. ALchemy is a DirectSound→OpenAL
wrapper (legacy games), not a driver feature.

### 3.5 Docs

13 × `Manual.pdf` (~4.3 MB each; English sha256
`678b6b0c3078a4bd22f3c2503a78df2b02a55daf84275164743c48b06dbc3827`), licence
texts in 22 languages, FCC/SB1500 + SB1510 DoC PDFs, warranty PDFs. Useful only
for jack/feature wording; no technical tables.

---

## 4. Installer database (`Sound Blaster ZxR.msi`)

SHA-256 `aeb2c998c8f24dccfd0f106ef085f914346ef6c0ac10d2b4120d2099bb3bce7b`,
6,073,856 B. Summary: InstallShield 2008 Premier 14, created 2014-12-01.

- `Media`: one row — `DiskId 1`, `LastSequence 208`, `Cabinet` empty,
  `VolumeLabel DISK1`. **No embedded cabinet**; files are taken from the CD.
- `File`: 208 rows (source names such as `ctHda.sys`, `ctHda.inf`, `SBZ.exe`,
  `CTDDLEnc.dll`, manuals). Attributes 8192 = uncompressed source files.
- `Feature`: `Drivers`, `AudioCP`, `Extras`, `SpkCal`, `UserGuide`.
- 45 custom actions. Load-bearing ones:
  `Check_HardwareID`, `Copy_Drivers`, `Install_Driver` (InfDefaultInstall),
  `Uninstall_Driver`, `SetupPerformRegSvr`, `Install_DDL`, `Install_DTS`,
  `Install_Extra`, `Uninstall_Extra`, `CTAudSvc_Service_{Start,Stop_Only,Uninstall}`.
- `Install_DDL`/`Install_DTS` run only when `AudioCP` is selected and `Extras`
  is not: DDL/DTS are installed **as part of the control-panel feature**.
- Install order is guarded by `&Feature=3` / `REINSTALL >< "Feature"` conditions;
  see `InstallExecuteSequence` for the exact matrix.

Implication for Linux: the MSI encodes *which* Windows component owns each
feature (driver vs control panel vs extras) — useful for parity grouping, but it
is install-only noise for the driver itself.

---

## 5. Cab extraction

116 `.cab` files on the CD.

| class | count | result |
|---|---|---|
| MSCF cabs (7z) | 96 | OK → `extract/cabs/<pkg>/` |
| InstallShield `ISc(` `Data1.cab` | 10 | OK via `unshield` → `extract/iscabs/<pkg>/` |
| `Data2.cab` (ISc, media 2) | 10 | not opened (empty/1-file media; `unshield` reads `Data1.cab`) |

Per-package index: `extract/cab_index.txt`, `extract/iscab_index.txt`.
The `Data1.hdr` file lists confirm the payload names before extraction
(e.g. DDL → `CTDDLEnc.dll`, DTSCon → `CTDTSIEn.dll`). Extraction added 520
files from MSCF cabs and 380 from ISc cabs; the MSI yielded 67 streams.

What the cabs add beyond the CD tree: the actual DDL/DTS/ALchemy/Diagnose
program files (the CD tree only holds their setup stubs), per-language
`_IsUser.dll`, InstallShield engine DLLs, and the `CTRedist` preset `.dat` blobs.
No firmware-like payload was found in any cab (all high-entropy blobs are
installer graphics/bitmaps or signed preset containers).

---

## 6. Firmware and data blobs

### 6.1 Embedded FLS DSP images

Both `ctHda.sys` builds contain `MXFL` (`0x4c46584d`) segment chains in the
`struct dsp_image_seg` format used by `extract_firmware.py`. A naive walk yields
twelve chains ≥1 KB, but **four are nested re-walks**: they start at a later
segment header of the preceding chain and cover the same bytes with a smaller
size. There are **eight top-level chains**, and all eight are byte-identical
between the 2014 and 2020 drivers (only file offsets differ). Count firmware by
top-level rows, not by raw `MXFL` hits.

| # | 2014 offset | 2020 offset | size | segs | top-level | sha256 |
|---|---|---|---:|---:|---|---|
| 1 | `0x020260` | `0x021320` | 655436 | 5 | yes | `90ba1de2e2d088c2a42bd111c970f8ee3d986a3057a83bf5b3b5f187c7287e86` |
| 2 | `0x02029c` | `0x02135c` | 655376 | 4 | nested | `5254d31dfee18a039c1a66e3f16aad285ec534b70c0fcf65e12e2bfc367777e1` |
| 3 | `0x060288` | `0x061348` | 393252 | 3 | nested | `d2994d0e928a7dd427a516ae5208ab785698152e7718cd7bb733a4887edcf300` |
| 4 | `0x09c294` | `0x09d354` | 147480 | 2 | nested | `8a5ea51f85195d92e383913ec40fb36171483bda3605df389cefab1debce1e7c` |
| 5 | `0x0c0460` | `0x0c1520` | 30684 | 3 | yes | `1537faa212f929c24003c067fac288a2989b73db885c144d2a034cfd9cbf97f3` |
| 6 | `0x0c7c40` | `0x0c8d00` | 6896 | 2 | yes | `6d29ddb5b5f2c062204e7a9358b36b67a1aca626e1ea6fc08e844a224fa5391a` |
| 7 | `0x0c9730` | `0x0ca7f0` | 2584 | 2 | yes | `6de1f2074b3ca22d83b0b8ef91f930d71e29c53cb5ac574ec226b5888e9f7120` |
| 8 | `0x0ca2e0` | `0x0cb3a0` | 60024 | 2 | yes | `1d369f6135fcecae80f1f84d47702bbbc1f47d0fd3d274cdc79cda1d1cdc51af` |
| 9 | `0x0d8d60` | `0x0d9e20` | 16024 | 2 | yes | `529b03717f2ec4b0e737fa179926a36dd9f93849f04ccb945758e33c7eb44d9a` |
| 10 | `0x0dcd60` | `0x0dde20` | 34784 | 3 | yes | `dc4af47be51cee3b61fa014a9b5b0637bd5caf69b2222bbf4ccdc899cadbcd9a` |
| 11 | `0x0e512c` | `0x0e61ec` | 1044 | 2 | nested | `7291d68cf4df17c07ce4c2a8bff71b49f3136f573575b818bf31a602cd293ff5` |
| 12 | `0x0e5540` | `0x0e6600` | 1048 | 2 | yes | `47acee627b235e7eee2f93d4122c61d39a0909479cd1dc7fc7db078806c19958` |

Offsets are file offsets in the x64 `ctHda.sys`. The 655,436-byte image is the
main DSP OS image and matches the AE-9 driver's tested image hash exactly
(`90ba1de2e2d088c2a42bd111c970f8ee3d986a3057a83bf5b3b5f187c7287e86`). The
x86 driver has the same images at lower offsets (`0x192f0` for the primary in
the 2014 x86 build).

The primary chain is five segments: header at `0x20260`
(chip `0xffffff01`, count 12), then segments at `0x2029c` (chip `0x80020`,
65,528 words), `0x60288` (chip `0x0`, 61,440 words), `0x9c294` (chip `0x40000`,
36,864 words) and the `0xefbeadde` terminator. Rows 2–4 above are simply this
same chain re-walked from its 2nd/3rd/4th segment; they are **not** separate
firmware and must not be loaded twice. Row 11 is likewise nested in row 10.

**Uncertainty:** which of the eight top-level chains the driver downloads for
the ZxR (vs other SKUs) is decided by code in `ctHda.sys`, not by the presence
of the blob. Agent 4 must map the selector. The 655,436-byte image being the
AE-9 firmware is strong evidence that SoundCore3D DSP code is shared, but ZxR
board data may live in a smaller image.

### 6.2 `.hda` files are signed containers, not verb tables

`CTHMLX*.hda` and `CTHRFX*.hda` are DER PKCS#7 `SignedData` blobs
(`OID 1.3.6.1.4.1.311.10.1`, SIP), not raw register tables:

| file | 2014 size | encapsulated content | signer/digest | 2020 size | content |
|---|---|---|---|---|---|
| CTHMLX64.hda | 6,404 | 1,133 B | Digital Fx / SHA-1 | 9,190 | 3,173 B |
| CTHMLX32.hda | 6,332 | — | Digital Fx / SHA-1 | 8,758 | — |
| CTHRFX64.hda | 19,873 | 14,477 B | Digital Fx / SHA-1 | 21,237 | 13,229 B |
| CTHRFX32.hda | 17,545 | — | Digital Fx / SHA-1 | 19,701 | — |

The 2020 files are re-signed with `CN=Creative Technology Ltd-PE-Prod-Sha2`
(SHA-256) and their inner content changed. These are preset/parameter blobs
consumed by the APO/control interface, so **agent 5 must diff the 2020 inner
content**, not the 2014 one. The signing wrapper explains why sizes differ
without implying proportional data growth (MLX grew, RFX shrank).

### 6.3 High-entropy scan

Scanned `cd/` + `extract/` for files 2 KB–20 MB with entropy > 7.55 bit/B,
excluding known PE/archive/media types: 28 hits, all benign —
`Demo.wmv`, `.bff` installer bitmaps (ALchemy, Speaker Cal, AutoUpdate), and
`setup.ibt`/`setup.skn` (InstallShield bitmaps). No hidden firmware in cabs,
`.dat` files, or the control panel. `.dat` files found are INI-style text
(`SBZ.dat`, `SwInfo.dat`) or CADI preset blobs (`ctphme.dat`, `P0005U01.dat`),
not microcode.

---

## 7. 2020 package delta (PRIMARY)

### 7.1 Acquisition

- `SBZxRDriverInstaller.exe`, 4,855,592 B, sha256
  `4b3f2e57906cd88d1e601f3f8c42dd7fc55c3c2f0eb04e86d7329e453370349e`.
- Inno Setup 5.5.7 payload (`Inno Setup Setup Data (5.5.7)`); the PE itself is a
  2016-04-06 stub, FileVersion `1.0.00.01`, description "Sound Blaster ZxR
  Driver Setup", Authenticode 8,688 B.
- Extracted payload is only
  `pf/Creative/Sound Blaster Z Series Driver/SBZZxRDriver/` — 51 files.
  **No control panel, no APO installer, no DDL/DTS, no extras, no MSI.**
- 2020 `ctHda.inf` DriverVer `10/30/2020, 6.0.102.0074`; PE stamps 2020-10-30.

### 7.2 Version/file comparison

| artifact | 2014 CD | 2020 package | delta |
|---|---|---|---|
| ctHda.sys (x64) | 1,065,728 / 6.0.102.0032 | 1,081,168 / 6.0.102.0074 | +1.5 % |
| ctHda.sys (x86) | 1,028,864 / 6.0.102.0032 | 1,043,792 / 6.0.102.0074 | +1.5 % |
| ctHDb.sys (x64) | 34,048 / 6.0.102.0032 | 44,368 / 6.0.102.0074 | +30 % |
| ctHDb.sys (x86) | 31,488 / 6.0.102.0032 | 41,808 / 6.0.102.0074 | +33 % |
| CtHdaC64.DLL | 601,600 / 6.0.102.0032 | 630,184 / 6.0.102.0074 | +5 % |
| CtHdaCtl.DLL | 496,640 / 6.0.102.0032 | 521,120 / 6.0.102.0074 | +5 % |
| CtHdAs64.DLL | 176,128 / 6.0.102.0032 | 181,152 / 6.0.102.0074 | +3 % |
| CtHdAsio.DLL | 164,864 / 6.0.102.0032 | 170,920 / 6.0.102.0074 | +4 % |
| CtHSvc64.EXE | 121,344 / 6.0.102.0032 | 130,984 / 6.0.102.0074 | +8 % |
| CtHdaSvc.EXE | 114,176 / 6.0.102.0032 | 123,816 / 6.0.102.0074 | +8 % |
| CTHRFX64.dll | 2,353,432 / 1.2.34.0 | 2,174,928 / 1.2.97.0 | -8 %, new APO |
| CTHRFX32.dll | 1,957,144 / 1.2.34.0 | 1,912,528 / 1.2.97.0 | -2 % |
| CTHMLX64.dll | 72,704 / 1.0.6.0 | 443,480 / 2.0.7.0 | 6x |
| CTHMLX32.dll | 62,464 / 1.0.6.0 | 373,200 / 2.0.7.0 | 6x |
| ctDco64.dll | 235,520 / `0, 5, 9, 63` | 245,160 / `0, 5, 9, 65` | +4 % |
| ctDco32.dll | 196,608 / `0, 5, 0, 63` | 206,248 / `0, 5, 0, 65` | +5 % |
| ctHda.inf | 69,897 / 2014-11-17 | 68,838 / 2020-10-30 | ZxR lines identical |
| ctHda.ini | 22,391 / Ver 1.02.0032 | 21,335 / Ver 1.02.0074 | ZxR defaults identical |
| CTHMLX64.hda | 6,404 | 9,190 | +2,786 (content 1,133→3,173) |
| CTHMLX32.hda | 6,332 | 8,758 | +2,426 |
| CTHRFX64.hda | 19,873 | 21,237 | +1,364 (content 14,477→13,229) |
| CTHRFX32.hda | 17,545 | 19,701 | +2,156 |
| cthda.cat | 36,502 | 22,201 | re-signed |
| cthda32.cat | — | 85,594 | new (32-bit catalog) |
| cthda64.cat | 46,992 | 85,602 | re-signed |
| AddMCat.exe (x64) | 42,496 / 1.0.0.1 | 51,112 / 1.0.0.1 | bigger |
| Setup.exe (root) | 32,256 / 2010-11-10 | 42,384 / 2007-03-16 | different tool |

Both `ctHda.sys` variants grew ~1.5 %, `ctHDb.sys` ~30 %, and the control
interface ~5 %. The user-mode APO stack changed most (see 7.4).

### 7.3 Firmware: unchanged

All eight top-level FLS images (and all twelve raw chains) are byte-identical
to the 2014 CD (section 6.1), including
the 655,436-byte AE-9 image. **The 2020 "fixes" are not firmware fixes.**
This also means the existing `extract_firmware.py` hash pin remains valid for
both packages, and any firmware finding from wave 1 applies unchanged.

### 7.4 INF/INI delta (exact)

`ctHda.inf` — 144 changed lines, but ZxR is untouched:

- `DriverVer` 2014-11-17/6.0.102.0032 → 2020-10-30/6.0.102.0074.
- Adds `[Creative.NTX86]`, `CatalogFile.NTX86=cthda32.cat`, and `.NTX86`/
  `.NTAMD64` model targets (the CD had a single arch-neutral `SoundCore3D`
  install section; 2020 splits per-arch). `SoundCore3D.NT*` sections already
  existed, so this is a 32-bit install-path fix, not a new codec model.
- **Adds the Z SE / ZWE**: `SUBSYS_11020028` (33 lines) plus
  `CodecType_11020028,,"Zx"`, `[Creative.NTX86]` entries and
  `Creative.SoundBlasterZWE.SoundCore3DDesc = "Sound Blaster Z SE"`.
- **Removes Recon3D IDs**: `PCI …00101102` relabelled to SoundBlasterZ,
  `00131102`–`00181102`, `1102F012`, `11020010`, `11020013`–`11020018` dropped
  from models/codec config.
- **ZxR (`11020033`) is unchanged**: 52 lines in both INFs, diff shows only the
  model-target rename (`SoundCore3D` → `SoundCore3D.NTX86`/`.NTAMD64`). All
  `PinConfig\11020033`, `CodecConfig\11020033` (mute pins, DAC reset, HP amp
  shutdown, alt DAC mapping, -1 dB line-out trims, PMR1_SNSP, gain) and
  `DriverSettings` values are identical. The apparent 144-line churn is mostly
  added ZWE blocks, removed Recon3D blocks, and CRLF/blank-line reshuffling.

`ctHda.ini` — 18 changed lines:

- `Ver=1.02.0032` → `Ver=1.02.0074`.
- `[Mapper]` adds `SUBSYS_00281102` / `SUBSYS_11020028`, drops legacy
  `F0121102`, `0013`–`0018`, `1102F012` (same device-set change as the INF).
- No ZxR pin/volume/mixer default changed.

Catalogs: 2020 has `cthda.cat` 22,201 B + `cthda32.cat` 85,594 B +
`cthda64.cat` 85,602 B; the CD had only `cthda.cat` 36,502 B +
`cthda64.cat` 46,992 B.

### 7.5 User-mode delta (what to re-check)

| file | 2014 | 2020 | meaning |
|---|---|---|---|
| CTHRFX64.dll / 32 | 2,353,432 / 1,957,144, v1.2.34.0 | 2,174,928 / 1,912,528, v1.2.97.0 | APO DSP module — new node IDs (`EFXNODE_THX_REALITY3D_SCOUT_GRAPHICEQ`, `…_BASSMGMT`, `APOINFO_HW_SBX720`, `EFXNODE_AUDIO_POSITION`) appear in 2020 strings |
| CTHMLX64.dll / 32 | 72,704 / 62,464, v1.0.6.0 | 443,480 / 373,200, v2.0.7.0 | APO shell — 6× larger, must be re-analysed |
| CtHdaC64.DLL / CtHdaCtl.DLL | 601,600 / 496,640 | 630,184 / 521,120 | control interface — 2020 adds parameter IDs (`ParamVIP_DualMicEndFiring`, `Feature_Battery`, `Feature_SirenControl`, `Feature_KaraokeControl`, `ParamMiscellaneous_APOEnable`, `ParamSystemMicrophoneConfig`) that may be SKU-wide, not ZxR-only |
| CTHMLX64.hda / CTHRFX64.hda | see 6.2 | re-signed + new content | preset/parameter blobs |

The old control panel (`SBZ.exe` 2.15.4.0, `SBTRed.dll` 2.15.0.0) is **not** in
the 2020 package, so it remains the only Windows UI reference. If the 2020
`CTHRFX64` expects a different `.hda` schema, the 2014 UI may not match the 2020
APO; check the `.hda` content diff before assuming either.

### 7.6 Does the 2020 package invalidate wave-1 findings?

- **No** for: device IDs (ZxR `1102:0012` / `HDAUDIO 11020033`), ZxR INF
  defaults, firmware images/hashes, service names, driver file list layout,
  catalogs' role, MSI/install model.
- **Yes / needs refresh** for: any kernel-PE analysis done on the 2014
  `ctHda.sys` (agent 3), APO/UI parameter analysis (agent 5), streaming/rate
  behaviour if it lives in `CtHdaC64`/APO (agent 7), and any claim about the
  APO `.hda` preset tables.
- `ctHDb.sys` grew 30 % (34,048→44,368 x64) — agent 3/6 should diff its
  imports/strings; it is the HDA bus filter and the likely owner of jack/relay
  routing (hypothesis until agent 6 confirms).

---

## 8. Download attempts and failures (recorded precisely)

The earlier acquisition attempt left two HTML files (renamed as if binaries);
they are **not** installers and must not be used:

| artifact | size | sha256 | what it is |
|---|---|---|---|
| `release/download.bin` | 57,662 | `169e7cfa455b643ad0450ea65c8dddf436d68123e229a32359410cbc491d449e` | support.creative.com HTML product page |
| `release/softpedia.html` | 5,465 | `c00e813af17c7bc9c610f8a1c8d1d6c518f6cf53a0ec52b1518c36b6d9a2fc34` | Cloudflare "Just a moment…" challenge |

HTTP checks made in this session (no captcha bypass attempted):

| URL | status | note |
|---|---|---|
| `support.creative.com/Products/ProductDetails.aspx?…prodID=21382` | 200, 30,645 B HTML | JS-driven; no direct link in HTML |
| `files.creative.com/manualdn/Drivers/SP133272/SBZxRDriverInstaller.exe` | 403 XML (263 B) | guessed path, denied |
| `download.creative.com/SBZxRDriverInstaller.exe` | 403 XML (111 B) | guessed path, denied |
| `softpedia.com/get/Drivers/Creative/Sound-Blaster-ZxR-Driver.shtml` | 403 (5,687 B) | Cloudflare challenge |
| `archive.org/advancedsearch.php?q=SBZxR` | 200 JSON, 0 hits | metadata search |
| `web.archive.org/cdx/…files.creative.com…SBZxR…` | 200 HTML "Temporarily Offline" | CDX unavailable |
| `archive.org/advancedsearch.php?q="Sound Blaster ZxR" AND driver` | 200 JSON, 2 hits | both are the 2013 CD item, not the 2020 installer |
| `pypi.org/simple/unshield/` | 404 | package does not exist under that name |

The successful `SBZxRDriverInstaller.exe` (4,855,592 B) was obtained by the
acquisition agent and is verified here by hash and by unpacking its Inno payload;
the exact URL used is not recorded in `release/` metadata. **Uncertainty:** the
download URL/provenance for the 2020 EXE is not independently re-verified in
this report beyond the file's Authenticode presence and self-consistent version
data.

---

## 9. Ranked artifacts for the other agents

1. **`2020/Driver/AMD64/ctHda.sys`** (1,081,168) — kernel behaviour, command
   tables, GPIO/relay, firmware selector. Primary for agents 3/4/6.
2. **`2014/…/AMD64/ctHda.sys`** (1,065,728) — delta baseline; same firmware,
   different code. Use for "what did 2020 fix" diffs.
3. **`2020/…/AMD64/CTHRFX64.dll`** (2,174,928, 1.2.97) + `CTHRFX64.hda` —
   APO effect graph, EQ/SBX/Scout/DBpro. Agent 5 first.
4. **`2020/…/AMD64/CTHMLX64.dll`** (443,480, 2.0.7) + `CTHMLX64.hda` — APO
   shell/parameter plumbing; 6× larger than 2014. Agent 5.
5. **`2020/…/AMD64/CtHdaC64.DLL`** (630,184) / `CtHdaCtl.DLL` — control
   interface, IOCTL/property IDs used by the panel. Agents 5/7.
6. **`2020/…/ctHda.inf`** — authoritative device IDs + ZxR `0033` defaults;
   `ctHda.ini` for mapper. Agent 2.
7. **`2020/…/AMD64/CtHdAs64.DLL`** / `CtHdAsio.DLL` — ASIO buffer/rate model.
   Agent 7.
8. **`2020/…/AMD64/CtHSvc64.EXE`** / x86 `CtHdaSvc.EXE` — service-side
   behaviour (agent 10 for install/service model).
9. **`extract/cabs/DDL/SharedFiles/CTDDLEnc.dll`** (170,176, 3.1.5.0, from
   `CD extras/Audio/DDL/Bin.cab`) and **`extract/cabs/DTSCon/SharedFiles/CTDTSIEn.dll`**
   (276,160, 3.2.0.0, from `CD extras/Audio/DTSCon/Bin.cab`) — only artifacts
   implementing DDL/DTS bitstream encoding. Agent 7.
10. **CD `Sound Blaster Z-Series Control Panel/SBZ.exe` + `SBTRed.dll`** —
    only UI reference for defaults/presets/600 Ω/Scout. Agent 5.
11. **`2020/…/AMD64/ctHDb.sys`** (44,368) vs 2014 (34,048) — HDA bus filter,
    jack/relay ordering; candidate owner of routing. Agents 3/6.
12. **`cd/Audio/Sound Blaster ZxR.msi`** — install feature ownership map.
    Agent 10.

Lower value: `CTSUAppu`/`CTSUUtil` (auto-update), `ALchemy`, `HOAL`/`CADI`
(legacy OpenAL/DirectSound), `Diagnose`, `Register`, `CTAudEp` (UI endpoint),
`Setup.exe`/`AddCat`/`ctDco` (install plumbing).

## 10. Useful vs install-only noise

| useful for Linux parity | install-only / noise |
|---|---|
| `ctHda.sys`, `ctHDb.sys` (both versions) | `AddMCat.exe`, `AddCat.exe`, `ctDco*.dll`, `CtEpDef32.exe` |
| `CtHdaC64.dll`, `CtHdaCtl.DLL`, `CtHdAsio*.DLL` | `Setup.exe`/`setup.exe`, `.ibt`, `.skn`, `.inx`, `setup.ini` |
| `CTHRFX*.dll`, `CTHMLX*.dll`, `*.hda` | `_IsUser.dll` × 20 languages, `_IsRes.dll`, string tables |
| `ctHda.inf`, `ctHda.ini`, `.reg` language files | MSI/MST transforms, `CTSU*` auto-update |
| `CtHSvc64.EXE` / `CtHdaSvc.EXE` | VC90/VC100 runtimes, `mfc*.dll`, `msvc*.dll` |
| DDL/DTS encoders + `CTOPT*.dll` | ALchemy, HOAL, CADI, Diagnose, Register, `AutoUpd` |
| `SBZ.exe`/`SBTRed.dll` (UI defaults) | Demo.wmv, `.wav` test files, manuals, licences, FCC/warranty |
| MSI feature/custom-action map | `MSRedist` (AXDIST, WMFDist, NLSDL, ShFolder) |

---

## 11. Uncertainty / limits

1. **Firmware selection** — presence and hashes are proven; which image the ZxR
   loader downloads is not. Do not equate "12 MXFL chains present" with "12 images loaded"; four are
   nested re-walks and only eight are top-level.
2. **`.hda` semantics** — the files are signed CMS containers; I did not decode
   the inner TLV into EQ/preset fields. Sizes are exact; meanings are inferred.
3. **2020 fix attribution** — the package version and file growth are facts; the
   claims "DDL/x570 fix" and "master-volume lag fix" are not visible as literal
   strings in `ctHda.sys` (no `X570`/`DDL`/`volume` deltas). Treat them as
   behavioural hypotheses for agents 3/7 to test, not established facts.
4. **MSI row mapping** — 208 `File` rows confirmed; I did not map every row to
   `Feature`/`Directory`, so per-feature file counts are approximate.
5. **ISO provenance** — verified by archive.org item metadata + hash recorded
   in the manifest; the raw `.bin`→ISO step was not re-derived here.
6. **PE inventory completeness** — 171 PE files found by `MZ` magic under `cd/`
   (139 unique hashes, 19 duplicate groups). Resource-only DLLs (`.mui`,
   `SBZ.resources.dll`) carry versions from their build, not the product.
7. **Timestamps** — CD mtimes are ISO-local (+02:00); PE stamps are UTC. Use PE
   stamps for build chronology.

---

## Appendix A — full PE inventory (CD)

All 171 `MZ` files under `cd/`, path relative to `cd/`. Columns are taken from
`pefile` (version resource + `FILE_HEADER.TimeDateStamp`); `-` means the field
is absent. The `Audio/` prefix is stripped for width. Paths under
`extras/…` are the installer stubs on the disc; their cab payload is in §3.4.
The 2020 equivalents are listed in §7.2 and are not repeated here.

| path (from `cd/`) | size | arch | PE timestamp (UTC) | FileVersion | ProductVersion | FileDescription | OriginalFilename | sha256 |
|---|---:|---|---|---|---|---|---|---|
| `extras/Audio/ALchemy/setup.exe` | 116880 | x86 | 2003-11-10 23:16:45 | 9.01.429 | 9.01 | Setup.exe | Setup.exe | `c500187ab0bafe03622c8fc4754915ed4cd36f643e691baf21c172c233660cc8` |
| `extras/Audio/AutoUpd/setup.exe` | 116880 | x86 | 2003-11-10 23:16:45 | 9.01.429 | 9.01 | Setup.exe | Setup.exe | `c500187ab0bafe03622c8fc4754915ed4cd36f643e691baf21c172c233660cc8` |
| `extras/Audio/DDL/CTCabEx.DLL` | 286720 | x86 | 2004-03-25 02:54:08 | 1.0.1.0 | 1.0.1.0 | CTCabEx DLL | CTCabEx.dll | `98f09feacdc59f4c9b3b8be70ecc199e75ef995029b64d1aad0803faf013a5d9` |
| `extras/Audio/DDL/setup.exe` | 116880 | x86 | 2003-11-10 23:16:45 | 9.01.429 | 9.01 | Setup.exe | Setup.exe | `c500187ab0bafe03622c8fc4754915ed4cd36f643e691baf21c172c233660cc8` |
| `extras/Audio/Diagnose/setup.exe` | 116880 | x86 | 2003-11-10 23:16:45 | 9.01.429 | 9.01 | Setup.exe | Setup.exe | `c500187ab0bafe03622c8fc4754915ed4cd36f643e691baf21c172c233660cc8` |
| `extras/Audio/DTSCon/CTCabEx.DLL` | 286720 | x86 | 2004-03-25 02:54:08 | 1.0.1.0 | 1.0.1.0 | CTCabEx DLL | CTCabEx.dll | `98f09feacdc59f4c9b3b8be70ecc199e75ef995029b64d1aad0803faf013a5d9` |
| `extras/Audio/DTSCon/setup.exe` | 116880 | x86 | 2003-11-10 23:16:45 | 9.01.429 | 9.01 | Setup.exe | Setup.exe | `c500187ab0bafe03622c8fc4754915ed4cd36f643e691baf21c172c233660cc8` |
| `extras/Audio/Register/ORSetup.exe` | 45056 | x86 | 2005-06-09 01:04:46 | 1, 0, 0, 2 | 1, 0, 0, 1 | Online Registration Setup Utility | ORSetup.exe | `94cf3e4b6f14b5af5cc88f98a122b8ccc6e298d5f3addc9f11e7563762080e92` |
| `extras/Audio/Register/setup.exe` | 116880 | x86 | 2003-11-10 23:16:45 | 9.01.429 | 9.01 | Setup.exe | Setup.exe | `c500187ab0bafe03622c8fc4754915ed4cd36f643e691baf21c172c233660cc8` |
| `extras/Audio/Setup/_IsUser.dll` | 176128 | x86 | 2012-09-13 03:57:17 | 2, 1, 70, 0 | 2, 1, 70, 0 | _IsUser | _IsUser.dll | `06cf694bf6b5ee8cb6af8d9e6b7da9dbf7e13ac66dd8659ac97f08d8c79b93d8` |
| `extras/Audio/Setup/_Setup1.dll` | 45056 | x86 | 2001-10-25 05:22:16 | 5.50.134.0 | 5 , 50 | 32-bit Setup Launcher Resource Extension | Setup1.dll | `3728b02e9b0654b207da281762947ed222a1d4d934dbbf9180caaa018b6a627f` |
| `extras/Audio/Setup/CTCabEx.DLL` | 286720 | x86 | 2004-03-25 02:54:08 | 1.0.1.0 | 1.0.1.0 | CTCabEx DLL | CTCabEx.dll | `98f09feacdc59f4c9b3b8be70ecc199e75ef995029b64d1aad0803faf013a5d9` |
| `extras/Audio/Setup/setup.exe` | 116880 | x86 | 2003-11-10 23:16:45 | 9.01.429 | 9.01 | Setup.exe | Setup.exe | `c500187ab0bafe03622c8fc4754915ed4cd36f643e691baf21c172c233660cc8` |
| `extras/CTShared/CTRedist/CADI/CTCabEx.DLL` | 286720 | x86 | 2004-03-25 02:54:08 | 1.0.1.0 | 1.0.1.0 | CTCabEx DLL | CTCabEx.dll | `98f09feacdc59f4c9b3b8be70ecc199e75ef995029b64d1aad0803faf013a5d9` |
| `extras/CTShared/CTRedist/CADI/setup.exe` | 116880 | x86 | 2003-11-10 23:16:45 | 9.01.429 | 9.01 | Setup.exe | Setup.exe | `c500187ab0bafe03622c8fc4754915ed4cd36f643e691baf21c172c233660cc8` |
| `extras/CTShared/CTRedist/HOAL/CTCabEx.DLL` | 286720 | x86 | 2004-03-25 02:54:08 | 1.0.1.0 | 1.0.1.0 | CTCabEx DLL | CTCabEx.dll | `98f09feacdc59f4c9b3b8be70ecc199e75ef995029b64d1aad0803faf013a5d9` |
| `extras/CTShared/CTRedist/HOAL/oalinst.exe` | 809560 | x86 | 2009-11-18 19:20:07 | 2, 1, 0, 0 | 2, 1, 0, 0 | OpenAL Installer | oalinst.exe | `4c5f0233694184b2c59ce37373e2458aae8ec0164e9c6d8615cd63ebd1449a9f` |
| `extras/CTShared/CTRedist/HOAL/setup.exe` | 116880 | x86 | 2003-11-10 23:16:45 | 9.01.429 | 9.01 | Setup.exe | Setup.exe | `c500187ab0bafe03622c8fc4754915ed4cd36f643e691baf21c172c233660cc8` |
| `extras/CTShared/LaunchEx/PIDInst/setup.exe` | 116880 | x86 | 2003-11-10 23:16:45 | 9.01.429 | 9.01 | Setup.exe | Setup.exe | `c500187ab0bafe03622c8fc4754915ed4cd36f643e691baf21c172c233660cc8` |
| `extras/CTShared/MSRedist/AXDIST.EXE` | 803680 | x86 | 1996-09-30 17:14:31 | 4.71.0030.1 | 4.71.0030.1 | Win32 Cabinet Self-Extractor | WEXTRACT.EXE | `c1e64632d21d75eb14eb17aa745d335f2b406b3a884870ce9d6a554cd69d26e7` |
| `extras/CTShared/MSRedist/ShFolder.Exe` | 117288 | x86 | 1999-12-03 14:07:59 | 5.50.4027.300 | 5.50.4027.300 | Win32 Cabinet Self-Extractor | WEXTRACT.EXE | `6cfa43d7bda513d2a427276f3ce4c28e5c220bcbdd348dd8074ae6f8cabcd940` |
| `extras/CTShared/MSRedist/WMFDist.exe` | 4085904 | x86 | 2001-08-18 01:42:57 | 9.00.00.2980 | 9.00.00.2980 | Windows Media Component Setup Application | wmfdist.exe | `fd0754a2ef3567859db0bf3c75f18ec50aaeae6a7561aff9e7f6c7775a945ed7` |
| `extras/CTShared/Shared/CTRegSvr.exe` | 24576 | x86 | 2002-08-12 02:01:16 | 1.0.3.0 | 1.0.0.0 | CTRegSvr | CTRegSvr.exe | `731ff1d2f8efa24a8e1b9fbcb383edf0f86bcb88058206f2e23e960aad56ba66` |
| `extras/CTShared/Shared/CTSched.exe` | 53341 | x86 | 2006-11-17 09:42:46 | 1.0.7.0 | 1.0.0.0 | Creative Scheduler | CTSched.exe | `e93b8e90743ec71e74a976cff1828eb581cfcdb1f6018ae390d6610e10da881d` |
| `extras/CTShared/Shared/PdtIdMgr.pid` | 69632 | x86 | 2002-08-21 05:01:49 | 1.0.4.0 | 1.0.0.0 | PdtIdMgr | PdtIdMgr.pid | `bc6c663bdcc2f39c502a2a90c5e6ee1458efa49c23567b76aa9b78ee3e008c18` |
| `extras/CTShared/WinDir/CTRegRun.exe` | 53248 | x86 | 2006-10-06 06:17:34 | 1.0.2.0 | 2.00.00 | Registration Scheduler Program | CTRegRun.EXE | `05630a6053652d7528572a662fd9c422eb0cad2d91508cf85748afe6802c027c` |
| `extras/CTShared/WinSys/mfc42.dll` | 995383 | x86 | 1999-10-27 21:35:22 | 6.00.8665.0 | 6.0.400 | MFCDLL Shared Library - Retail Version | MFC42.DLL | `ec63a85030c60716acdcf060abfaa95a6a3528631622fa60e7d17fbea2f751f9` |
| `extras/CTShared/WinSys/mfc42u.dll` | 995384 | x86 | 1999-10-27 21:21:36 | 6.00.8665.0 | 6.0.400 | MFCDLL Shared Library - Retail Version | MFC42.DLL | `5b3b68bb88be968a0c7c24887b437fac6d9081671b8d8376482168383ca30b8b` |
| `extras/CTShared/WinSys/MSCOMCT2.OCX` | 647872 | x86 | 2000-03-14 17:39:28 | 6.00.8804 | 6.00.8804 | Microsoft Common Controls 2 ActiveX Control DLL | COMCT232.OCX | `2b7a1f905486736eda8b51add1bc2590c2a6d9d5a9ab7565335d989f39c0eb8e` |
| `extras/CTShared/WinSys/msvcp60.dll` | 401462 | x86 | 2000-08-29 10:19:12 | 6.00.8972.0 | 6.00.8972.0 | Microsoft (R) C++ Runtime Library | MSVCP60.DLL | `f1fd0f1a54f196b19a6f21044092c89c02353dad173c236d80f6474cb8a7ea7f` |
| `extras/CTShared/WinSys/msvcrt.dll` | 278581 | x86 | 2000-03-07 22:22:10 | 6.00.8797.0 | 6.00.8797.0 | Microsoft (R) C Runtime Library | MSVCRT.DLL | `887eb5ce93edb7192ca3e9220f07f9ca0f94db02af5862ebcbdfcb852db99fd1` |
| `program files/Creative/Shared Files/CTAudSvc.exe` | 423424 | x86 | 2012-10-08 09:53:18 | 3.81.2.0 | 1.0.0.0 | Creative Audio Service | CTAudSvc.exe | `68995f291422f2c5a2c9c4c673272754e3ac49ed53d6197675eb9e19028163c5` |
| `program files/Creative/Sound Blaster Z-Series/Program/Driver/AMD64/AddMCat.exe` | 42496 | x86 | 2006-12-05 05:53:34 | 1.0.0.1 | 1.0.0.1 | Installation of Catalog File | AddCat.exe | `af42407ec1fc1bc5b4fb88a4919cb8e4baca17a77ae0f22a40065ea382a14f0d` |
| `program files/Creative/Sound Blaster Z-Series/Program/Driver/AMD64/ctDco64.dll` | 235520 | x64 | 2010-09-15 03:37:23 | 0, 5, 9, 63 | 0, 5, 9, 63 | CtDvInst | CtDvInst.dll | `71594654f83a0c2f61e5e9b7325bc5f9a7ef6cc7d00bccea297971ab5fc7bf9b` |
| `program files/Creative/Sound Blaster Z-Series/Program/Driver/AMD64/ctHda.sys` | 1065728 | x64 | 2014-11-17 05:06:55 | 6.0.102.0032-1.02.0000 | 1.02.00.0000 | Sound Blaster Audio Driver | CtHda.sys | `ecb66a61e5ad85f63677139dc0563ab80451f8386f11807be032e35666078db6` |
| `program files/Creative/Sound Blaster Z-Series/Program/Driver/AMD64/CtHdaC64.DLL` | 601600 | x64 | 2014-11-17 05:06:57 | 6.0.102.0032-1.02.0000 | 1.02.00.0000 | Sound Blaster Audio Control Interface | CtHdaCtl.dll | `cb93a99df92c24f3704e2fcfbe4c94b54730c41c7ebbc326fe90012ffccf2765` |
| `program files/Creative/Sound Blaster Z-Series/Program/Driver/AMD64/CtHdAs64.DLL` | 176128 | x64 | 2014-11-17 05:06:28 | 6.0.102.0032-1.02.0000 | 1.02.00.0000 | Creative SBZ Series ASIO Interface | CtHdAsio.dll | `b6957a500ec64fd99541d1cf8b130c093c64db77224c2630e3e7a130965ad33f` |
| `program files/Creative/Sound Blaster Z-Series/Program/Driver/AMD64/ctHDb.sys` | 34048 | x64 | 2014-11-17 05:07:14 | 6.0.102.0032-1.02.0000 | 1.02.00.0000 | Sound Blaster Audio Controller Driver | CtHdb.sys | `8f5982f8a59cd68a28c1b9e68dca37be16a936250bd0fc3fb3d195a8ba73738b` |
| `program files/Creative/Sound Blaster Z-Series/Program/Driver/AMD64/CTHMLX64.dll` | 72704 | x64 | 2011-02-01 09:35:35 | 1.0.6.0 | 1.0.6.0 | Creative APO Shell Module | CTMLFXxx.DLL | `ad33355fd543ad317e7960976f6d27637c083bed8c8547d45b292d38a67b5580` |
| `program files/Creative/Sound Blaster Z-Series/Program/Driver/AMD64/CTHRFX64.dll` | 2353432 | x64 | 2014-03-07 02:54:32 | 1.2.34.0 | 1.2.34.0 | Creative Audio Processing Object Module | CTAPO.DLL | `bd9f88b2b85cf7b470d8ff9b1cd399ba3ad8e150577fafa0b224da47a087fc76` |
| `program files/Creative/Sound Blaster Z-Series/Program/Driver/AMD64/CtHSvc64.EXE` | 121344 | x64 | 2014-11-17 05:07:23 | 6.0.102.0032-1.02.0000 | 1.02.00.0000 | Sound Blaster Audio Service | CtHdaSvc.exe | `18103c3a3500a1061f2a92d99f8dcfa34b453e9bb211de3fd88bb433a8c981af` |
| `program files/Creative/Sound Blaster Z-Series/Program/Driver/I386/AddMCat.exe` | 42496 | x86 | 2006-12-05 05:53:34 | 1.0.0.1 | 1.0.0.1 | Installation of Catalog File | AddCat.exe | `af42407ec1fc1bc5b4fb88a4919cb8e4baca17a77ae0f22a40065ea382a14f0d` |
| `program files/Creative/Sound Blaster Z-Series/Program/Driver/I386/ctDco32.dll` | 196608 | x86 | 2010-09-15 03:32:15 | 0, 5, 0, 63 | 0, 5, 0, 63 | CtDvInst | CtDvInst.dll | `227ac9ebef22799ccad389119c123bff490bd49dadc1e8565b6210ad5e72d8c1` |
| `program files/Creative/Sound Blaster Z-Series/Program/Driver/I386/CtEpDef32.exe` | 22528 | x86 | 2012-02-07 02:26:44 | 1, 0, 0, 5 | 1, 0, 0, 5 | - | - | `2fbc7de57cd3dbb5e0a23c054698ca86bb081251c94b81825d20ab39f30b4285` |
| `program files/Creative/Sound Blaster Z-Series/Program/Driver/I386/ctHda.sys` | 1028864 | x86 | 2014-11-17 05:02:30 | 6.0.102.0032-1.02.0000 | 1.02.00.0000 | Sound Blaster Audio Driver | CtHda.sys | `62e5126a25440f2e5847e249ed0d230cf49be3607e19021ccbf8a8517948af59` |
| `program files/Creative/Sound Blaster Z-Series/Program/Driver/I386/CtHdaCtl.DLL` | 496640 | x86 | 2014-11-17 05:02:09 | 6.0.102.0032-1.02.0000 | 1.02.00.0000 | Sound Blaster Audio Control Interface | CtHdaCtl.dll | `9330e8b933703c93c0e7567c69dddd86c196ea8cd016f862018a346ad7422b09` |
| `program files/Creative/Sound Blaster Z-Series/Program/Driver/I386/CtHdAsio.DLL` | 164864 | x86 | 2014-11-17 05:02:02 | 6.0.102.0032-1.02.0000 | 1.02.00.0000 | Creative SBZ Series ASIO Interface | CtHdAsio.dll | `9591263435be6820e828866be64cff0ffb977c788f27e031067c178132d21098` |
| `program files/Creative/Sound Blaster Z-Series/Program/Driver/I386/CtHdaSvc.EXE` | 114176 | x86 | 2014-11-17 05:02:36 | 6.0.102.0032-1.02.0000 | 1.02.00.0000 | Sound Blaster Audio Service | CtHdaSvc.exe | `6de0adb044a96cb787d2b9535107951149f7f45c87327901f6f7612df756f49d` |
| `program files/Creative/Sound Blaster Z-Series/Program/Driver/I386/ctHDb.sys` | 31488 | x86 | 2014-11-17 05:02:42 | 6.0.102.0032-1.02.0000 | 1.02.00.0000 | Sound Blaster Audio Controller Driver | CtHdb.sys | `5e07bbce9f3659fff542543c983bbb97c2f5b646db54313bb144534f57c212ff` |
| `program files/Creative/Sound Blaster Z-Series/Program/Driver/I386/CTHMLX32.dll` | 62464 | x86 | 2011-02-01 09:34:58 | 1.0.6.0 | 1.0.6.0 | Creative APO Shell Module | CTMLFXxx.DLL | `af5d0195d3409f4a6dfffc791c6a97ade939aa95ac0890a569cb60c733fb2416` |
| `program files/Creative/Sound Blaster Z-Series/Program/Driver/I386/CTHRFX32.dll` | 1957144 | x86 | 2014-03-07 02:49:38 | 1.2.34.0 | 1.2.34.0 | Creative Audio Processing Object Module | CTAPO.DLL | `d4b077c3d7adecc0dbc3706b7a5c75d6fe3b27b79a2f5cf5dc5ec1917a6a8ca6` |
| `program files/Creative/Sound Blaster Z-Series/Program/Setup.exe` | 32256 | x86 | 2007-03-16 11:19:49 | 1.00.0.1 built by: WinDDK | 1.00.0.1 | Creative Device Driver Setup Program | setup.exe | `32e9d9cff098e833c8535334fea45b3e1a7a8b582e03841ee65aef45b4d98c15` |
| `program files/Creative/Sound Blaster Z-Series/Program/Support/AMD64/AddCat.exe` | 42496 | x86 | 2006-12-05 05:53:34 | 1.0.0.1 | 1.0.0.1 | Installation of Catalog File | AddCat.exe | `af42407ec1fc1bc5b4fb88a4919cb8e4baca17a77ae0f22a40065ea382a14f0d` |
| `program files/Creative/Sound Blaster Z-Series/Program/Support/AMD64/setup.exe` | 279040 | x64 | 2009-08-21 01:01:49 | 1, 1, 9, 74 | 1, 1, 9, 74 | Driver Setup Tool | setup.exe | `9d552cb420b6f96819775a17c8d020c7e9ddac54c070651e786bf4af762211b5` |
| `program files/Creative/Sound Blaster Z-Series/Program/Support/I386/AddCat.exe` | 42496 | x86 | 2006-12-05 05:53:34 | 1.0.0.1 | 1.0.0.1 | Installation of Catalog File | AddCat.exe | `af42407ec1fc1bc5b4fb88a4919cb8e4baca17a77ae0f22a40065ea382a14f0d` |
| `program files/Creative/Sound Blaster Z-Series/Program/Support/I386/setup.exe` | 254976 | x86 | 2009-08-21 01:00:30 | 1, 1, 0, 74 | 1, 1, 0, 74 | Driver Setup Tool | setup.exe | `342478a7646fbdcbfe6f98e74ec00b115cf3fcd7d9684800de2eb96eee66c4d4` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/CTAudEp.dll` | 536064 | x86 | 2013-04-08 01:16:24 | 3.84.0.0 | 1.0.0.0 | Audio Endpoint Selection | CTAudEp.dll | `677bc51fbb11ebb89ac12f9a0afa367663cc157649df98306c173bcca68f480c` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/CTAudEp.rsc` | 3584 | x86 | 2011-08-05 05:18:23 | 3.1.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl | `351d2e760995b41e9ec8c8f55c4dd7f23d37c9b934e9342515ab4cb2f2f5d694` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/CTLdRsR.rsc` | 3072 | x86 | 2009-05-26 10:59:39 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc | `8e2438085ab0ac1e3c6ff3f89288165b71418a22d5e85e86c069618dbb1be07b` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/CTLoadRs.dll` | 238080 | x86 | 2011-09-16 10:04:31 | 2.0.7.0 | 1.0.0.0 | CTLoadRs Dynamic Link Library | CTLoadRs.dll | `de3be43b4c164b8fd622d4691350f721f72cd34b8957776fd35ba6cd8a39030d` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/de-DE/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.1.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `43f178bf7297d001aadbe2a2e392a206bc4a0a461131887804cb6eaa40072ef5` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/de-DE/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `9fa9b4ec143a50b23497fd14b630e7ff38c3257fbff531a79bf5895281909d20` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/de-DE/SBSpkCal.rsc.mui` | 51200 | x86 | 2003-04-08 09:10:36 | 4.0.5.1 | 4.0.0.0 | SB Speaker Setups Resource | SBSpkCal.rsc.mui | `ceb76b31df736547b106d988ffaa57f6353e415f51c81b60c099dfb53d4ec2be` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/en-US/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.1.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `29d90aa826d8623fdd7d276b7e30278a1ba7f428a595c9023789020909bea7a5` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/en-US/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `d085384b34b7eff0a19987b81b083997e5d1530ebe91653b8da815cca0d9a14a` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/en-US/SBSpkCal.rsc.mui` | 49152 | x86 | 2003-04-08 09:10:36 | 4.0.5.0 | 4.0.0.0 | SB Speaker Setups Resource | SBSpkCal.rsc.mui | `8bf7d9f79e85eb31589e124aa6e780cddaf3eadc11f0b816529933bd1c43b768` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/es-ES/CTAudEp.rsc.mui` | 4096 | x86 | 2003-04-08 09:10:36 | 3.1.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `040707dbfd52ad4797f622866a14079b6915a9fbbdff13b0f23be1bcc3829c08` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/es-ES/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `a81062d53579573750cf7a3dba55520e03ca8d8c6d086e08ca034c78fb2f9d1a` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/es-ES/SBSpkCal.rsc.mui` | 51200 | x86 | 2003-04-08 09:10:36 | 4.0.5.0 | 4.0.0.0 | SB Speaker Setups Resource | SBSpkCal.rsc.mui | `7beb6e434633679ff252430e8450ea494ebfdead4b3ac8913b4b830a7f3acc0f` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/fr-FR/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.1.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `5901f062abf764522f6048471f89d47f1c3529b07b5b0e65519a86b3286b75e8` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/fr-FR/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `222dbb8db9b652206c7a34e18a3dd6a7e015d90a7e7ff1b048954ea17560a812` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/fr-FR/SBSpkCal.rsc.mui` | 51200 | x86 | 2003-04-08 09:10:36 | 4.0.5.0 | 4.0.0.0 | SB Speaker Setups Resource | SBSpkCal.rsc.mui | `914b6b60a3fdec47430b9660ec87ec4e8306b45bdab647652034eb67f763c538` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/HookWndU.dll` | 401408 | x86 | 2008-12-01 09:15:05 | 1.89.0.0 | 1.0.0.0 | Creative Dialog Skin Engine | HookWnd.DLL | `ca3715d722e975e41db23faea73323aa5f8c80123ab1304275141891f3d2fab5` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/HWAboutU.DLL` | 236544 | x86 | 2012-03-28 01:29:30 | 1.0.25.0 | 1.0.0.0 | Creative Dialog Skin Engine About Box | HWAbout.DLL | `33e22acd4849ce42634da10ea1f9740cd42468886e5618df2a213f009a8d418a` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/it-IT/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.1.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `1417f469926f67075fcc12945a26383d070284494aeab6cc3da7017bc5024b9c` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/it-IT/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `bddde0632901ddd233c1e3a107a7cbc30756ce6cf7b6baec4d78af3917d108f8` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/it-IT/SBSpkCal.rsc.mui` | 51200 | x86 | 2003-04-08 09:10:36 | 4.0.5.0 | 4.0.0.0 | SB Speaker Setups Resource | SBSpkCal.rsc.mui | `03a9cd9280731eef0bfb8ac2f093a48166edfdd3197c2ed72020c55144885bf5` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/ja-JP/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.1.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `24a82b5264cd44cd42cff580008ff93b583d0cbc828454c36c28bde1fe6f887d` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/ja-JP/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.1 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `22661820cd2c7f8541b4651cddbd34680a6ca2d9cbaeae96e8988d4690ef1abf` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/ja-JP/SBSpkCal.rsc.mui` | 49152 | x86 | 2003-04-08 09:10:36 | 4.0.5.0 | 4.0.0.0 | SB Speaker Setups Resource | SBSpkCal.rsc.mui | `be5740614ee9a18f19fcfcce01c9fffa49a835c776a25e7a3b9fac72e21e3197` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/ko-KR/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.1.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `4926b8ec646d27172185860fe19860f7ed2abf40fe63c72f13e737159930fa1c` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/ko-KR/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `75d9fc161a3c00595d365d159152f167870445aee4a4e6970fd2cef8a5a330db` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/ko-KR/SBSpkCal.rsc.mui` | 49152 | x86 | 2003-04-08 09:10:36 | 4.0.5.0 | 4.0.0.0 | SB Speaker Setups Resource | SBSpkCal.rsc.mui | `2b5c61f5f4c787541a7f1c86d9cb08a846f847ef944146979eb8b21b143a68e1` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/mfc42u.dll` | 1160704 | x86 | 2009-04-11 06:23:33 | 6.06.8063.0 | 6.06.400 | MFCDLL Shared Library - Retail Version | MFC42.DLL | `3da55a5345dcaf04fd85e837ea67e216236495fd3c70ee7fefce64648783ea92` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/msvcp60.dll` | 406528 | x86 | 2009-04-11 06:24:29 | 7.0.6002.18005 (lh_sp2rtm.090410-1830) | 7.0.6002.18005 | Windows NT C++ Runtime Library DLL | msvcp60.dll | `d16930a8512af0e7b0e5b52f9d84b65e0e79ebb08093a14ad658fd284fbe5cb7` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/msvcrt.dll` | 679936 | x86 | 2009-04-11 06:24:30 | 7.0.6002.18005 (lh_sp2rtm.090410-1830) | 7.0.6002.18005 | Windows NT CRT DLL | msvcrt.dll | `7f7b0f02709bf4ca8dfe3ac076dba24e004f3ae3dab753e747bb5fabc2b2c68e` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/nl-NL/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.1.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `a472ad90ae43e59254575605d1bd7fea872ccbb21aea91acdc0b6a7824e360ec` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/nl-NL/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `823b12e36b482f1bc9c449731b5b8f8db36796bdce505a96a1d72aec84d4bfcc` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/nl-NL/SBSpkCal.rsc.mui` | 50688 | x86 | 2003-04-08 09:10:36 | 4.0.5.0 | 4.0.0.0 | SB Speaker Setups Resource | SBSpkCal.rsc.mui | `5058d8e3a32880e4d6d89db6516f8bd7a9014f46e1f0e5856d059c0b2714cbe4` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/pl-PL/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.1.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `d3543c90a0219847007490250e775bb60ae07af1fa412bd6dd9bf8bad72686ca` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/pl-PL/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `14071111ae458a8f0fe4c91cd955dab4f3420c36bd65fcf25a8af251c7aac2b4` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/pl-PL/SBSpkCal.rsc.mui` | 50176 | x86 | 2003-04-08 09:10:36 | 4.0.5.0 | 4.0.0.0 | SB Speaker Setups Resource | SBSpkCal.rsc.mui | `48e4054b03c8e6d0dd7aabdff0d5241fba84c7133921a632a104e1f32b8e4206` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/pt-BR/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.1.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `d1a7022cda81e0abcce0922916073d5704725c7f701eed19a1538bdd1544232c` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/pt-BR/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `18faf7c938cecc736304a11fa895fdc683ac95fc80fc6b0922220144b3161889` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/pt-BR/SBSpkCal.rsc.mui` | 50688 | x86 | 2003-04-08 09:10:36 | 4.0.5.0 | 4.0.0.0 | SB Speaker Setups Resource | SBSpkCal.rsc.mui | `29ac97dda12d692c6d505da7f16f585be903e485669c74249337eecb539921c4` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/ru-RU/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.1.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `159c84202edf26314f6801561c2e46e98c093e65676b8f00304241d5353294a0` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/ru-RU/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `08080b3fa01855097e460888187d586a38ed4be9c46cff66875a99a4647b0522` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/ru-RU/SBSpkCal.rsc.mui` | 50688 | x86 | 2003-04-08 09:10:36 | 4.0.5.0 | 4.0.0.0 | SB Speaker Setups Resource | SBSpkCal.rsc.mui | `4f46b0c10acebf287d90b8ab05477cc7731954b5315c7d42e629a12a4d3cd18e` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/SBSpkCal.exe` | 585800 | x86 | 2013-04-08 06:13:55 | 4.0.7.0 | 4.0.0.0 | Sound Blaster Speaker Setup | SBSpkCal.exe | `0ba5b281cf166b4ffa38ee08184b2916231cfdc84eb8581d4efa49c3167f26c2` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/SBSpkCal.rsc` | 147456 | x86 | 2012-09-06 09:41:26 | 4.0.5.0 | 4.0.0.0 | SB Speaker Setups Resource | SBSpkCal.rsc | `27128ac7a03db1a541c2bcc051464e9e9bda1075ea359a5ca316db2c8514baf8` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/zh-CN/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.1.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `558950ab416c59e6c4be03b9dd4d3a514076fcb5e4a142ab1f2fc671ce9c5ba7` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/zh-CN/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `a01015bc433a1782e2be75450ab83658231836f68179bb042e1e856d9e1f5514` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/zh-CN/SBSpkCal.rsc.mui` | 49152 | x86 | 2003-04-08 09:10:36 | 4.0.5.0 | 4.0.0.0 | SB Speaker Setups Resource | SBSpkCal.rsc.mui | `a8d05c23a062cc5b711b4fab4adabad853c5b81c4024eabaa7d0a77da1f43ec8` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/zh-TW/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.1.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `b58021ec9c3ca38de31584e4eba49d8df2f16d29f2516a1fad244f80c0485c90` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/zh-TW/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `3d2fb386af8e8cd91302ebf61124312638c08c082ff21fe28951696cf280357d` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Speaker Setup/zh-TW/SBSpkCal.rsc.mui` | 49152 | x86 | 2003-04-08 09:10:36 | 4.0.5.0 | 4.0.0.0 | SB Speaker Setups Resource | SBSpkCal.rsc.mui | `3e7654a3543e80ef5207c435271e8e6c9d390ccb1c8a4f790f81c0cec12b6ff8` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/4Win8/CTMFPlay.dll` | 98816 | x86 | 2012-10-18 03:20:12 | 1.0.1.0 | 1.0.0.0 | Creative Media Playback Engine | CTMFPlay.dll | `5e433005f58e083313bb6cd86f1061b64f195f59cb385398f5cad573911c24c7` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/4Win8/mfc100u.dll` | 4422992 | x86 | 2011-02-19 02:23:50 | 10.00.40219.01 | 10.00.40219.01 | MFCDLL Shared Library - Retail Version | MFC100U.DLL | `24bb6838defd491df5460a88bed2d70b903a2156c49fb63e214e2c77251eca71` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/4Win8/msvcp100.dll` | 421200 | x86 | 2011-02-19 00:18:09 | 10.00.40219.1 | 10.00.40219.1 | MicrosoftÂ® C Runtime Library | msvcp100.dll | `d769fafa2b3232de9fa7153212ba287f68e745257f1c00fafb511e7a02de7adf` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/4Win8/msvcr100.dll` | 773968 | x86 | 2011-02-19 00:17:38 | 10.00.40219.1 | 10.00.40219.1 | MicrosoftÂ® C Runtime Library | msvcr100_clr0400.dll | `60c06e0fa4449314da3a0a87c1a9d9577df99226f943637e06f61188e5862efa` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/CTAudEp.dll` | 555008 | x86 | 2014-07-03 10:22:30 | 3.93.0.0 | 1.0.0.0 | Audio Endpoint Selection | CTAudEp.dll | `78cc28da5d5d2a45671725023a98d5defa73da3af2c998e8a224489813c70bd2` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/CTAudEp.rsc` | 3072 | x86 | 2013-03-06 06:45:16 | 3.2.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl | `ff3fdb6a50e4a68bb459b4e0c7ae0ad50fd543f0fd70f1d59e8dd23d328cc406` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/CTGetPdt.dll` | 66560 | x86 | 2014-07-02 15:11:06 | 1.0.31.0 | 1.0.0.0 | CTGetPdt Dynamic Link Library | CTGetPdt.dll | `fba00e5703f1d6a00542d6c4c0875e7181515eb60378f6e3bd0357b9c8fde494` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/CTLdRsR.rsc` | 3072 | x86 | 2009-05-26 10:59:39 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc | `8e2438085ab0ac1e3c6ff3f89288165b71418a22d5e85e86c069618dbb1be07b` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/CTLoadRs.dll` | 238080 | x86 | 2011-09-16 10:04:31 | 2.0.7.0 | 1.0.0.0 | CTLoadRs Dynamic Link Library | CTLoadRs.dll | `de3be43b4c164b8fd622d4691350f721f72cd34b8957776fd35ba6cd8a39030d` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/CTMFPlay.dll` | 81920 | x86 | 2012-10-18 03:17:02 | 1.0.1.0 | 1.0.0.0 | Creative Media Playback Engine | CTMFPlay.dll | `4ca6655286122ee126b1b947a959354e54bbf248f3fff625b841db98969061ce` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/CTMFSess.dll` | 95744 | x86 | 2013-02-01 14:38:37 | 1.1.3.0 | 1.0.0.0 | CTMFSess Dynamic Link Library | CTMFSess.dll | `30531e6ca4fcb849c10223ce0baa5e1d8186a97dcb2b7e0e6a0e599705650d45` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/CTSUAppu.exe` | 439008 | x86 | 2008-12-11 03:08:01 | 1.0.19.0 | 1.0.0.0 | Creative Software AutoUpdate Manager | Creative Software AutoUpdate | `dce08ff7b1358bd155d9d9b5b1d47647e1173095ae20a8f50e8d1f1f78a16559` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/CTSUSDKu.dll` | 65536 | x86 | 2008-03-19 08:18:30 | 2.1.2.0 | 2.0.0.0 | CTSUSDK | CTSUSDK | `24c1e1925abdffd189d3932acf2fb0cedc0ee553975311d682f2dc6537058957` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/CTSUUtil.dll` | 270336 | x86 | 2011-05-23 06:46:22 | 1, 0, 2, 0 | 1, 0, 0, 0 | Creative Software Update Utility | CTSUUtil.dll | `a3059a06f81dfbfdc5fe51d73ae11cf7e6bf650bcc3d9312d2421d0adab38442` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/de-DE/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.2.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `4681acc8b4556300ba759e57598334740264b613b184c973f68549a7c76dfa33` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/de-DE/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `9fa9b4ec143a50b23497fd14b630e7ff38c3257fbff531a79bf5895281909d20` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/de-DE/SBZ.resources.dll` | 1069056 | x86 | 2014-12-01 07:19:22 | 2.15.4.0 | 2.15.4.0 | Sound Blaster Control Panel | SBZ.resources.dll | `e13e4429ad27d7a38dd324738b0f8992e8f78606c417ca95a6a6e5158c5ec53b` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/en-US/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.2.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `bfd2d566852955baea7b38ec676d834fb877fc33b5e4edb81d0ab5e244cd3c7a` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/en-US/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `d085384b34b7eff0a19987b81b083997e5d1530ebe91653b8da815cca0d9a14a` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/en-US/SBZ.resources.dll` | 1089536 | x86 | 2014-11-24 09:53:21 | 2.15.4.0 | 2.15.4.0 | Sound Blaster Control Panel | SBZ.resources.dll | `25e4ded04ed85c35da18acd553fd7d915f4fc02adc0a0f2238961fa24ef109eb` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/es-ES/CTAudEp.rsc.mui` | 4096 | x86 | 2003-04-08 09:10:36 | 3.2.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `583f424c93268e7de69ea68ea96bc564eecc49062b9a5eaedc2af93cb0d02d44` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/es-ES/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `a81062d53579573750cf7a3dba55520e03ca8d8c6d086e08ca034c78fb2f9d1a` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/es-ES/SBZ.resources.dll` | 1069056 | x86 | 2014-12-01 07:19:25 | 2.15.4.0 | 2.15.4.0 | Sound Blaster Control Panel | SBZ.resources.dll | `6d855066a6261ca82bd88a4ad54914d077132d2e45fcd8177b297831dd0741b7` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/fr-FR/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.2.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `05592669f36786373ecfbd65fe8a197ba4992fac02148882d62033151671ef7b` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/fr-FR/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `222dbb8db9b652206c7a34e18a3dd6a7e015d90a7e7ff1b048954ea17560a812` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/fr-FR/SBZ.resources.dll` | 1069056 | x86 | 2014-12-01 07:19:28 | 2.15.4.0 | 2.15.4.0 | Sound Blaster Control Panel | SBZ.resources.dll | `5848c412c8c03a8cd4cce63e65c1eae5ab6413e4c8a4ba2a1b723c0be445b2b8` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/HKDetect.dll` | 251904 | x86 | 2013-02-27 04:29:21 | 1.0.6.0 | 1.0.6.0 | HKDetect.dll | HKDetect.dll | `e2bfe6b6d53e2d9c43351d756a1ca614b4d1d683c329556c6b9b286437ad0e49` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/HookWndU.dll` | 825856 | x86 | 2012-01-12 07:43:57 | 1.90.61.0 | 1.0.0.0 | Creative Dialog Skin Engine | HookWnd.DLL | `2e0bb3e047c4d32a65f662866e86985f5dba5367edae3f415dd7486984b2064f` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/HWAboutU.DLL` | 236544 | x86 | 2012-03-28 01:29:30 | 1.0.25.0 | 1.0.0.0 | Creative Dialog Skin Engine About Box | HWAbout.DLL | `33e22acd4849ce42634da10ea1f9740cd42468886e5618df2a213f009a8d418a` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/Interop.CtSndCr.dll` | 45056 | x86 | 2014-08-13 03:16:34 | 1.0.0.48 | 1.0.0.48 | | Interop.CTSndCr.dll | `4740a890d7dca3e3705d593bb6ae4c41e50807663a61c27473156828d3243c10` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/it-IT/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.2.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `82bad9d9696f0d04333a335a4d44ebaae6c5690b28718d17e70c4fc0b3e1e401` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/it-IT/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `bddde0632901ddd233c1e3a107a7cbc30756ce6cf7b6baec4d78af3917d108f8` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/it-IT/SBZ.resources.dll` | 1069056 | x86 | 2014-12-01 07:19:47 | 2.15.4.0 | 2.15.4.0 | Sound Blaster Control Panel | SBZ.resources.dll | `a4b04f99d875c24531b28f65315c210b21917546e555e3021598abaea584573b` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/ja-JP/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.2.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `de9523371e7d58856bc86836dfc27b60829d12fa55b2c790b033fbbbcd68bf02` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/ja-JP/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.1 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `22661820cd2c7f8541b4651cddbd34680a6ca2d9cbaeae96e8988d4690ef1abf` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/ja-JP/SBZ.resources.dll` | 1077248 | x86 | 2014-12-01 07:19:31 | 2.15.4.0 | 2.15.4.0 | Sound Blaster Control Panel | SBZ.resources.dll | `bb646ed4431edd098ddd4fa5a4d84c4e50c853b311494db24372fa199e6f4423` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/ko-KR/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.2.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `1841dbc9609af0e9bd8d9208425cecda40e712547a4d088fa4744f2efd7a511b` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/ko-KR/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `75d9fc161a3c00595d365d159152f167870445aee4a4e6970fd2cef8a5a330db` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/ko-KR/SBZ.resources.dll` | 1069056 | x86 | 2014-12-01 07:19:34 | 2.15.4.0 | 2.15.4.0 | Sound Blaster Control Panel | SBZ.resources.dll | `be5eb4c2286ca3c8fa7c250bc72b4d8bef24799e25daed38417b588d62bb2473` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/MalLgcy.dll` | 230400 | x86 | 2013-10-16 12:50:03 | 1.0.23.0 | 1.0.23.0 | Malcolm Legacy | MalLgcy.dll | `5309faaa0b807052a820943004d12ab281663d2f3f6d8e08b14264570bbf166c` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/mfc90u.dll` | 1162744 | x86 | 2007-11-07 06:50:18 | 9.00.21022.08 | 9.00.21022.08 | MFCDLL Shared Library - Retail Version | MFC90U.DLL | `e30aabb518361fbeaf8068ffc786845ee84abbf1f71ae7d2733a11286531595a` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/msvcm90.dll` | 224768 | x86 | 2007-11-07 04:23:55 | 9.00.21022.8 | 9.00.21022.8 | MicrosoftÂ® C Runtime Library | MSVCM90.DLL | `b371af3ce6cb5d0b411919a188d5274df74d5ee49f6dd7b1ccb5a31466121a18` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/msvcp90.dll` | 568832 | x86 | 2007-11-07 04:23:48 | 9.00.21022.8 | 9.00.21022.8 | MicrosoftÂ® C++ Runtime Library | MSVCP90.DLL | `4f7ed27b532888ce72b96e52952073eab2354160d1156924489054b7fa9b0b1a` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/msvcr90.dll` | 655872 | x86 | 2007-11-07 04:23:42 | 9.00.21022.8 | 9.00.21022.8 | MicrosoftÂ® C Runtime Library | MSVCR90.DLL | `ed0170d3de86da33e02bfa1605eec8ff6010583481b1c530843867c1939d2185` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/nl-NL/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.2.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `295d39ae2e24d6949a14e47855ce76958e54815123af5b770b2cefaf1d10835b` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/nl-NL/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `823b12e36b482f1bc9c449731b5b8f8db36796bdce505a96a1d72aec84d4bfcc` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/nl-NL/SBZ.resources.dll` | 1064960 | x86 | 2014-12-01 07:19:49 | 2.15.4.0 | 2.15.4.0 | Sound Blaster Control Panel | SBZ.resources.dll | `ad44b7b105dcf161cac98f91d33819fa74e10ad46504a550dde08677e430ea91` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/pl-PL/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.2.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `9d0cc65b36582e47a754568ea37f8e2e8688fbf85a8b6f0ef13b7274fec9f89e` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/pl-PL/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `14071111ae458a8f0fe4c91cd955dab4f3420c36bd65fcf25a8af251c7aac2b4` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/pl-PL/SBZ.resources.dll` | 1069056 | x86 | 2014-12-01 07:19:39 | 2.15.4.0 | 2.15.4.0 | Sound Blaster Control Panel | SBZ.resources.dll | `8ec41ad15fea4394541572167e5fadff960e2e2d00dc796f97ceebb34803595b` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/pt-BR/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.2.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `7dab0edc75198ffd8760e3d475123b8448a7dbb02d944b60da0776ef9225ae2c` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/pt-BR/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `18faf7c938cecc736304a11fa895fdc683ac95fc80fc6b0922220144b3161889` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/pt-BR/SBZ.resources.dll` | 1069056 | x86 | 2014-12-01 07:19:52 | 2.15.4.0 | 2.15.4.0 | Sound Blaster Control Panel | SBZ.resources.dll | `ee43850974e9c401237fde7c471107965d62f066f9c6776a8eaec8361d62d76d` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/ru-RU/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.2.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `e75adc37241c4e951d9d6fea19ff36493711892af62c72dc7c53d27b4cba26fd` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/ru-RU/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `08080b3fa01855097e460888187d586a38ed4be9c46cff66875a99a4647b0522` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/ru-RU/SBZ.resources.dll` | 1085440 | x86 | 2014-12-01 07:19:42 | 2.15.4.0 | 2.15.4.0 | Sound Blaster Control Panel | SBZ.resources.dll | `3ef08090c03b5d0f34ec7c916bf27499add36adccc53e183592e3cca7eae8599` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/SBTRed.dll` | 3813888 | x86 | 2014-11-24 09:53:06 | 2.15.0.0 | 2.15.0.0 | Sound Blaster Control Panel | SBTRed.dll | `d17b603a24de53c7af1d22babcb17d42f4178cbef6bb0b0aee0aaf2192f79d4c` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/SBZ.exe` | 877056 | x86 | 2014-11-24 09:53:17 | 2.15.4.0 | 2.15.4.0 | Sound Blaster Control Panel | SBZ.exe | `b007846ca450f3b5e18a10656357e991cbc385c1b883185caf977005bf3e21ce` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/zh-CN/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.2.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `7d3b0f934c4f9cb575dc140e9c59fe6027a3079dd14801113f492433e63a5302` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/zh-CN/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `a01015bc433a1782e2be75450ab83658231836f68179bb042e1e856d9e1f5514` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/zh-CN/SBZ.resources.dll` | 1060864 | x86 | 2014-12-01 07:19:37 | 2.15.4.0 | 2.15.4.0 | Sound Blaster Control Panel | SBZ.resources.dll | `75aee6efd24a42c78ad909e0494054b00cca2808f1c6c09bf282ddca9edc295f` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/zh-TW/CTAudEp.rsc.mui` | 3584 | x86 | 2003-04-08 09:10:36 | 3.2.0.0 | 1.0.0.0 | CTAudEp Resource Library | CTAudEp.crl.mui | `fc0da721869dece7ec44205271235470f64d7f109f9c1fc8350e3d9df75db425` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/zh-TW/CTLdRsR.rsc.mui` | 2560 | x86 | 2003-04-08 09:10:36 | 1.0.0.0 | 1.0.0.0 | CTLdRsR Resource Library | CTLdRsR.rsc.mui | `3d2fb386af8e8cd91302ebf61124312638c08c082ff21fe28951696cf280357d` |
| `program files/Creative/Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/zh-TW/SBZ.resources.dll` | 1060864 | x86 | 2014-12-01 07:32:48 | 2.15.4.0 | 2.15.4.0 | Sound Blaster Control Panel | SBZ.resources.dll | `0cdf6ae99e4a7eb4866950b95ea975682ae4a2427843fd3adc06ad4fd7644b38` |
| `setup.exe` | 355784 | x86 | 2007-09-10 16:45:13 | 1.00.28 | 1.00.28 | Sound Blaster Z-Series | Setup.exe | `1fda7ca4df0b061a87de8f8c894cbaff437a718b4f0dbc0760e42c6330bfcf4d` |
