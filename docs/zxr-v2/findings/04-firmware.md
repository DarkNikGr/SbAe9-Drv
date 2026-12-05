# 04 — DSP / firmware and table analysis (ZxR v2)

Role: DSP/firmware and table analyst (agent 4 of 10). Read-only on the
system and on both source trees; nothing was played, reloaded, or committed.
Helper scripts and extracted blobs live outside the repo under
`/home/darknik/work/zxr-v2-win/extract/agent4/` (no binaries are added to the
repository). The only repo write is this file.

Sources used:

* 2014 CD: `/home/darknik/work/zxr-v2-win/cd/Audio/program files/Creative/Sound Blaster Z-Series/Program/Driver/`
* 2020 package (primary, per `00-primary-source.md`):
  `/home/darknik/work/zxr-v2-win/release/SBZxRDriverInstaller_x/pf/Creative/Sound Blaster Z Series Driver/SBZZxRDriver/Driver/`
* Linux tree: `/home/darknik/work/zxr-final` (branch `zxr-v2`)
* Installed firmware: `/usr/lib/firmware/ctefx.bin`

Confidence tags: **[E]** = quoted/observed in the file, **[D]** = derived with
the arithmetic shown, **[?]** = hypothesis. Where a claim depends on Windows
code behaviour that was reverse-engineered for the AE-9 (not executed here),
it is marked **[?]** or attributed to the AE-9 comments.

---

## 0. TL;DR

1. **`ctHda.ini` is not a register or verb table.** It is Creative's Setup
   installer script (22,391 B, `[Ctversion] Ver=1.02.0032`). It contains no
   codec/DSP values; it only installs files, runs `AddMCat.exe` on the `.hda`
   catalogues, and imports localised `.reg` files. The per-board register
   tables the brief expected are in `ctHda.inf` (analysed by agent 2) **[E]**.
2. **`CTHMLX*.hda` / `CTHRFX*.hda` are not microcode or verb sequences.** They
   are DER **PKCS#7 SignedData Certificate Trust Lists** (`OID
   1.3.6.1.4.1.311.10.1`) whose body is a **page-hash manifest of the
   matching DLL**. 22/23 pages of `CTHMLX64.dll` and 578/579 pages of
   `CTHRFX64.dll` match the stored SHA-1 byte-for-byte **[E/D]**. `AddMCat.exe`
   registers them at install time. Agent 01 correctly identified the container
   but described the content as "preset/parameter blobs"; the content is page
   hashes of the DLL, so the 2020 diff should be read as "the DLL changed",
   not "a preset changed".
3. **The real DSP payload lives only in `ctHda.sys`** (both x64/x86, 2014 and
   2020): **11 top-level FLS images** (`MXFL` = `0x4c46584d`, the
   `struct dsp_image_seg` format used by `extract_firmware.py`). They are
   selected by an **8-row × 9-column pointer matrix** at VA `0x109150`
   (2014) / `0x10a440` (2020) **[E/D]**. Agent 01's "12 images" includes
   nested segment chains that begin *inside* a larger image; only 11 are
   top-level loads.
4. **Windows and Linux run a different main DSP image.** Windows ships a
   655,436-byte image with SHA-256 `90ba1de2…7287e86`; the Linux ZxR path
   loads `/lib/firmware/ctefx.bin`, SHA-256 `dcf71cab…f1440c9f`, same size and
   segment layout but **~30 % of bytes differ** (69.6 % are equal), concentrated in the
   `0x80020` segment (13.9 % words equal) while the program segment at `0x0`
   is 93.8 % equal and the `0x40000` segment is 100 % equal **[E/D]**.
5. **The Linux ZxR driver never transfers the DSP boot overlay and never runs
   the MASTERCONTROL handshake.** Windows `ctHda.sys` carries the AE-9's
   432-byte overlay verbatim (`sha256 ecc0740b…`), plus four larger
   board/mode overlay sets. The main image does **not** contain the overlay's
   patch at XRAM `0xb7b10` and does not cover the `0x3f3a0` jump table, so the
   overlay is a real patch, not a duplicate **[E/D]**. The AE-9 path already
   has the transfer machinery (`creative_ae9_dsp.c`); the ZxR path
   (`creative_zxr_dsp.c`) has none.
6. **Per-board differences are in `ctHda.inf`, not `ctHda.ini`.** The ZxR
   (`SUBSYS_11020033`) has 20 `CodecConfig` + 20 `PinConfig` + 7
   `DriverSettings` values; the **DBpro (`SUBSYS_1102003F`) is bound to
   `MSHDAudio` and has no `CodecConfig`/`PinConfig` block at all**. The Z/Zx
   family uses SPDIF DAC + alt mapping; the ZxR is the only one with
   `UseI2SDAC=1` and its S/PDIF pins marked disconnected. This matches agent 2.

The highest-value parity gap is therefore **not a missing verb**; it is the
**firmware image + boot overlay + handshake** combination. A ranked plan is in
§7.

---

## 1. `ctHda.ini` — format and parsed structure

**Verdict: a Creative `Setup.ini`-style installer script, not a codec table.**
`file(1)` reports "Generic INItialization configuration"; the first lines are
`[Device10K1] / VEN_1102&DEV_0011`, `[Ctversion] GROUP=AUDIO Ver=1.02.0032`
**[E]**. All 70 sections are installer-script sections (install/uninstall,
path discovery, co-installer, strings, logging); there are no
`HKR,...` register writes and no `Verb_%d` / `InitVerbs_*` keys in it.

The only DSP-relevant fact is how the `.hda` files are consumed **[E]**:

```ini
[ExeFiles.Install.WDM.B.AMD64.6]
16425=AddMCat.exe,X,CTHRFX64.hda
16425=AddMCat.exe,X,CTHMLX64.hda
```

Representative record decode:

| Section | Key value | Meaning |
|---|---|---|
| `[Ctversion]` | `Ver=1.02.0032` | Setup script version, not a driver/firmware version |
| `[ExeFiles.Install.WDM.B.AMD64.6]` | `AddMCat.exe,X,CTHRFX64.hda` | install-time catalogue registration |
| `[AddReg.CoInst.AMD64.6]` | `HKLM,%StrCTKey%\CoInstaller,setupproc,0x00010001,1` | co-installer flag |
| `[CDelFiles.Uninstall.WDM.A.amd64.6]` | `CtHRFX64.hda`, `CtHMLX64.hda`, … | uninstall removes catalogues |

**Per-board values are not keyed here.** A grep for `11020033`, `1102003F`,
`ZxR`, `DBpro`, `GPIO`, `PinConfig` in `ctHda.ini` finds nothing; the file is
identical in structure for every board. The per-board table is
`ctHda.inf` §3 (`CodecConfig\110200xx`, `PinConfig\110200xx`,
`DriverSettings\110200xx`) and is already covered in `02-inf-registry.md`.
This resolves brief item 4: **the DBpro does not change `ctHda.ini`**, because
`ctHda.ini` carries no board data. The DBpro change is in the INF binding
(`MSHDAudio`) and in the absence of any `1102003F` registry block.

**Uncertainty:** none on the format; the only caveat is that a *later*
Creative package could move board data into the INI. In this CD/2020 package it
does not.

---

## 2. `.hda` — format and parsed structure

### 2.1 Container

`file(1)`: "DER Encoded PKCS#7 Signed Data". `openssl asn1parse` **[E]**:

```
0:d=0  SEQUENCE (6400/19869)
  OBJECT :pkcs7-signedData
  [0] -> SEQUENCE
    INTEGER 1
    SET { SEQUENCE { OBJECT sha1, NULL } }          # digestAlgorithm
    SEQUENCE
      OBJECT 1.3.6.1.4.1.311.10.1                   # szOID_CTL (Certificate Trust List)
      [0] -> SEQUENCE                               # CTL body
        SEQUENCE { OBJECT 1.3.6.1.4.1.311.12.1.1, OCTET STRING 7063...D66B }
        UTCTIME 110201093557Z                        # CTL "thisUpdate"
        SEQUENCE { OBJECT 1.3.6.1.4.1.311.12.1.2, NULL }
        SEQUENCE                                     # entries
          SEQUENCE
            OCTET STRING 36003000... (BMPString "60776E9554B910A1…6F5A")
            SET { SEQUENCE { OBJECT 1.3.6.1.4.1.311.12.2.1, ... "OSAttr"/"2:6.0" } }
            ...
            OBJECT 1.3.6.1.4.1.311.2.1.4             # SPC_INDIRECT_DATA_OBJID
            [0] -> OCTET STRING 31820258…            # <-- catalog list (see 2.2)
        [0] certificates + signerInfo (sha1WithRSA)
```

Signers (`openssl pkcs7 -print_certs`) **[E]**:

| file | subject | issuer | timestamp |
|---|---|---|---|
| `CTHMLX64.hda` | `CN=Creative SoundCor3` | `CN=CreativePE` | VeriSign TSA |
| `CTHRFX64.hda` | `CN=Digital Fx` | `CN=CreativePE` | Symantec TSA |

`CreativePE` is issued by `Microsoft Digital Media Authority 2005`, i.e. these
are Authenticode-style signed catalogues. The 40-hex string in the BMPString is
the catalogue's own identifier; it also appears as the SHA-1 message digest in
the signerInfo (`60776E95…6F5A` for MLX, `7787D4E8…8C9B` for RFX) **[E]**.

### 2.2 Body = page-hash manifest of the matching DLL

The nested `OCTET STRING` under `1.3.6.1.4.1.311.2.3.1` is **[E]**:

```
31 82 02 58   SET
 30 82 02 54  SEQUENCE
  06 0a 2b 06 01 04 01 82 37 02 03 01      OID 1.3.6.1.4.1.311.2.3.1
  31 82 02 44  SET
   04 82 02 40 OCTET STRING (576 bytes)
      00 00 00 00 | 03 1f 1e 79 8b f4 8b b8 de 2f 36 ef 57 61 07 32 1e 42 47 ca
      00 04 00 00 | 69 2e d8 be a7 6b e9 22 6b f6 20 30 eb 2f 68 de f3 ac 21 24
      00 14 00 00 | 2a 72 b1 4d f4 ff 69 60 a2 c4 ba 85 15 51 05 e1 58 f7 3f 6c
```

The payload is a flat array of **24-byte records**: `u32 file_offset` +
`20-byte SHA-1`. Sizes: MLX = 576 B = **24 records**, RFX = 13,920 B = **580
records** **[D]**. The first offsets are `0, 0x400, 0x1400, 0x2400, …`: the
first page is 1 KiB, every later page is 4 KiB, and the last record points at
EOF with an all-zero hash (terminator).

**Proof that these are page hashes of the sibling DLL** (script
`extract/agent4/` — recompute with zero-padding of the last page) **[D]**:

| catalogue | target | pages | raw SHA-1 match | zero-pad to 4 KiB |
|---|---|---|---:|---:|
| `CTHMLX64.hda` | `AMD64/CTHMLX64.dll` (72,704 B) | 23 | 15 | **22 / 23** |
| `CTHRFX64.hda` | `AMD64/CTHRFX64.dll` (2,353,432 B) | 579 | 568 | **578 / 579** |
| `CTHMLX32.hda` | `I386/CTHMLX32.dll` (62,464 B) | 20 | 13 | 19 / 20 |
| `CTHRFX32.hda` | `I386/CTHRFX32.dll` (1,957,144 B) | 482 | 472 | 481 / 482 |

The single miss in each 64-bit file is entry 0 (the PE header page); it is not
a plain SHA-1 of the first 1 KiB even with the PE `CheckSum` or the security
directory zeroed, so the first page uses a PE-header-specific hash variant.
This does not change the identification: **≥ 99.8 % of the pages match**.

**Consequence / correction for agent 01:** the `.hda` inner content is a
**DLL page-hash catalogue**, not a preset/parameter blob. `AddMCat.exe` is the
consumer; the DSP never reads it. The 2020 `.hda` "content changed" because the
2020 DLL changed (and was re-signed SHA-256), not because a DSP preset changed.
Do not spend agent 5 time diffing it as a preset.

**Uncertainty:** the exact Windows trust store `AddMCat` writes is not proven
here (the tool was not disassembled). What is proven is the content semantics
(offsets + SHA-1 page hashes of the DLL).

---

## 3. The real DSP payload: FLS images in `ctHda.sys`

### 3.1 FLS record format

`MXFL` little-endian (`4d 58 46 4c`), then repeated:

```c
struct dsp_image_seg { u32 magic; u32 chip_addr; u32 count; u32 data[count]; };
/* terminator: magic = MXFL, chip_addr = 0xefbeadde, count = 0 */
```

This is exactly the format `extract_firmware.py` / `extract_overlay.py` use
(`FLS_MAGIC 0x4c46584d`, `FLS_CHIP_ADDR_MAGIC 0xffffff01`) **[E]**.

### 3.2 All 11 top-level images (2020 offsets; 2014 in column 2)

| # | 2020 off | 2014 off | size | segments (`chip_addr`+`count`) | entropy | sha-256 (first 16) |
|---:|---:|---:|---:|---|---:|---|
| 1 | `0x021320` | `0x020260` | 655436 | `ffffff01`+12, `80020`+65528, `0`+61440, `40000`+36864 | 2.98 | `90ba1de2e2d088c2` |
| 2 | `0x0c1370` | `0x0c02b0` | **432** | `b7b10`+78, `3f3a0`+21 | 3.70 | `ecc0740bde7ead2b` |
| 3 | `0x0c1520` | `0x0c0460` | 30684 | `b7b10`+7618, `3f3a0`+44 | 5.32 | `1537faa212f929c2` |
| 4 | `0x0c8d00` | `0x0c7c40` | 6896 | `0`+1718 | 3.69 | `6d29ddb5b5f2c062` |
| 5 | `0x0ca7f0` | `0x0c9730` | 2584 | `40000`+640 | 7.16 | `6de1f2074b3ca22d` |
| 6 | `0x0cb210` | `0x0ca150` | **392** | `b7b10`+78, `3f3a0`+11 | 3.83 | `a03cd150835d1e10` |
| 7 | `0x0cb3a0` | `0x0ca2e0` | 60024 | `0`+15000 | 2.32 | `1d369f6135fcecae` |
| 8 | `0x0d9e20` | `0x0d8d60` | 16024 | `40000`+4000 | 2.33 | `529b03717f2ec4b0` |
| 9 | `0x0ddcc0` | `0x0dcc00` | **352** | `b7b10`+78, `3f3a0`+1 | 3.89 | `947203ff12ad75cc` |
| 10 | `0x0dde20` | `0x0dcd60` | 34784 | `b7b10`+8432, `3f3a0`+255 | 5.51 | `dc4af47be51cee3b` |
| 11 | `0x0e6600` | `0x0e5540` | 1048 | `0`+256 | 2.73 | `47acee627b235e7e` |

All 11 are byte-identical between 2014 and 2020 (agent 01's result, re-checked
here on the 2014 set; 2020 offsets above are from `pe_xref.py`) **[E/D]**.
The x86 driver has the same 11 images at lower offsets.

**Why agent 01 counted 12:** a scan for `MXFL` also finds *segment headers that
live inside a larger image*. E.g. `0x02029c` is the second segment header of
image 1 (12 bytes header + 12 words = 60 bytes after `0x20260`), so a naive
"start a new image here" walk yields a 655,376-byte suffix chain. Likewise
`0x060288`, `0x09c294`, `0x0e512c` are nested. **Only the 11 top-level images
above are load candidates.** The 432/392/352-byte overlays that agent 01's
table omitted are real top-level images.

### 3.3 The selector: 8 × 9 pointer matrix

Each image has exactly one 8-byte pointer in `.data`; the pointers form a
72-entry matrix (8 rows × 9 columns) **[E]**:

* 2014: table VA `0x109150`, file `0xf7550`
* 2020: table VA `0x10a440`, file `0xf8840`

Rows 0–5 are populated; 6–7 are NULL. 2020 values (2014 is identical):

| row | col0 | col1 | col2 | other cols |
|---:|---|---|---|---|
| 0 | img1 (655436, main OS) | – | – | – |
| 1 | img2 (432 overlay) | – | – | – |
| 2 | img3 (30684 overlay) | img4 (6896 @0) | img5 (2584 @0x40000) | – |
| 3 | img6 (392 overlay) | img7 (60024 @0) | img8 (16024 @0x40000) | – |
| 4 | img9 (352 overlay) | – | – | – |
| 5 | img10 (34784 overlay) | img11 (1048 @0) | – | – |
| 6–7 | NULL | | | |

**Loader code.** In 2014, the loader is at VA `0x2575c`; it is called with a
row index and walks all 9 columns, loading `[row][0]` then `[row][1..8]`
(disassembly at `0x257ba`: `lea rcx,[table]`, `rax = index*9`, read
`[rcx+rax*8]`; at `0x258ba` it loops `col = 1..8`). The 2020 equivalent loads
the table base at VA `0x10a440` (`lea rcx,[rip+0xe4407]` at `0x26032`). The
row index is not a constant: callers pass a **codec-type** dword read from the
device config (`0x136bd`, `0x137ef`, `0x142bd`). The wrapper at `0x14364`
remaps a small enum before the call **[E/D]**:

```
edx == 0 -> row 1        edx == 1 -> row 2        edx == 2 -> row 5
otherwise (edx & 0xf0000000) != 0 -> row = edx & 0xffff   (else E_INVALIDARG)
```

There is a separate one-argument wrapper at `0x259d2` that calls the loader
with `row 0` (the main OS). So the boot is: **row 0 (main OS) always, then one
board row selected by the codec type**.

**Row → board mapping is not fully resolved.** The INF registers three
`CodecType` strings in `11020013–18` = `Recon3D`, `11020023/24/25/27` = `Zx`,
`11020033` = `ZxR` (agent 2). `ctHDb.sys` carries a small UTF-16 table with
exactly those three names (`Recon3D` @0x4840, `Zx` @0x48f0, `ZxR` @0x49a0) and
two 32-bit tags (`0x00016310`/`0x00016370`, `0x15`/`0x25`) **[E]**. The natural
reading of the `0x14364` enum and the INF order is:

* codec type 0 = Recon3D → **row 1** (432-byte overlay only)
* codec type 1 = Zx → **row 2** (30684 + 6896 + 2584)
* codec type 2 = ZxR → **row 5** (34784 + 1048)

**[?] This is a hypothesis, not proven.** The competing reading is that row 3
(392 + 60024 + 16024, the most feature-complete set) is ZxR and row 5 is a
different SKU. A Windows capture of the SCP/DMA traffic at driver start, or
reading `HKLM\...\CtHda\...\CodecId_*` on a real install, would settle it in
minutes. Do not replay a specific row on hardware until that is done.

### 3.4 Overlay identity and check word

Every overlay shares the same first 78-word patch at XRAM `0xb7b10`
(312/312 bytes equal across img2/img3/img6/img9/img10) **[D]**. They differ in
the `0x3f3a0` jump table. Word 5 of that table (address `0x3f3b4`) is the
"DSP health" word the AE-9 driver polls **[E]**:

| image | `0x3f3a0` words | `0x3f3b4` |
|---|---:|---|
| img2 (432) | 21 | `0x04000086` ← AE-9 check constant |
| img3 (30684) | 44 | `0x02001197` |
| img6 (392) | 11 | `0x02001198` |
| img9 (352) | 1 | absent |
| img10 (34784) | 255 | `0x0400008e` |

`extract_overlay.py` pins the 432-byte image and the AE-9 driver hard-codes
`OVL_CHECK_WANT 0x04000086` (`creative_ae9_dsp.c:2082`). **Only img2 satisfies
that constant.** If the ZxR row is img3/img6/img10, the AE-9 check must be
changed to the matching value; otherwise a successful transfer would be
reported as "not landed" and re-sent.

### 3.5 The overlay is a real patch, not a duplicate

Image 1's `0x80020` segment covers `0xb7b10` (since `0x80020 + 65528*4 =
0xc0040`). At `0xb7b10` the main image contains zeros/small counters, while
img2 writes a full 78-word patch; `0x3f3a0` is not covered by any segment of
image 1 at all **[D]**. Short excerpt (`0xb7b10`, first 8 words):

```
main image : 00000000 00000007 00006201 00035800 ...
overlay    : 01800001 8c7ec001 01800001 1a8dc001 ...
```

So the overlay installs the `0x3f3a0` jump table and patches `0xb7b10`. A
driver that skips it runs with a different DSP entry/jump state.

---

## 4. Linux vs Windows: firmware and operations

### 4.1 Main DSP image: different build

| | Linux ZxR (current) | Windows ZxR |
|---|---|---|
| file / source | `/lib/firmware/ctefx.bin` (`MODULE_FIRMWARE`, `creative_zxr_dsp.c:4-7`) | `ctHda.sys` image 1 (`0x021320`) |
| size | 655,436 | 655,436 |
| sha-256 | `dcf71cabbdf7f0febbb091fe3ee88d772b64cc6fb515e1ecc780d514f1440c9f` | `90ba1de2e2d088c2a42bd111c970f8ee3d986a3057a83bf5b3b5f187c7287e86` |
| segment layout | identical (`ffffff01/12, 80020/65528, 0/61440, 40000/36864`) | identical |
| loader | `creative_zxr_load_firmware()` (`creative_zxr_dsp.c:9`) | same FLS format |

Per-segment comparison (Windows vs installed `ctefx.bin`) **[D]**:

| segment | words | equal words | comment |
|---|---:|---:|---|
| `0xffffff01` | 12 | 100 % | identical header/metadata |
| `0x80020` | 65,528 | **13.9 %** | board/mode data area; genuinely different |
| `0x0` | 61,440 | **93.8 %** | program core, mostly shared; first difference at file `0x4d` is a `0x3000` address-field shift (`0xdd4200` vs `0xdd1200`) |
| `0x40000` | 36,864 | **100 %** | identical |

**[?]** the two files are the same DSP OS family, but the
`0x80020` data section is a different build/tuning. The installed
`ctefx.bin` is the generic linux-firmware image (also used by other
`ca0132` boards); the Windows ZxR image is the image the AE-9 extraction
script already pins (`extract_firmware.py: KNOWN_SHA256`). The Linux ZxR path
is therefore **not running the Windows ZxR firmware**. Whether the difference
is audible depends on what `0x80020` holds; it is large enough (65 K words) to
warrant a controlled A/B test rather than assuming equivalence.

Note also `creative_zxr_dsp.c` waits on a **different** ready marker than the
AE-9 path: it writes `0x40004 = 0` and polls for `1` (`ZXR_DSP_READY_ADDR`,
`creative_zxr_dsp.c:5,36,55`), while the AE-9 path runs the MASTERCONTROL
0x0c state machine. Windows' ZxR main image is the image the AE-9 extraction
script pins, so this is a
behavioural divergence, not just a file-name difference.

### 4.2 Boot overlay and handshake: missing on ZxR

The AE-9 path transfers the 432-byte overlay between boot states 3 and 4
(`creative_dsp_boot_handshake()` in `creative_ae9_dsp.c:2103`, call at
`:2132`, transfer at `:1467`), using:

* `GET MASTERCONTROL 0x0a` (alloc DMA channel)
* port alloc/config (`VENDOR_CHIPIO_PORT_ALLOC_*`)
* `GET MASTERCONTROL 0x3a` / `0x3b` (arm DSP DMA)
* stream descriptor 3, then free the channel and `SET 0x0b = 1`
* `dsp_overlay_landed()` reads `0x3f3b4` and expects `0x04000086`

The ZxR path (`creative_zxr_load_firmware()`, called from
`creative_zxr_core.c:1664`) does only: `DSP_INIT` (0), write `0x40004 = 0`,
`creative_dsp_prepare`, `dspxfr_image`, `dsp_set_run_state`, poll
`0x40004 == 1`. It **never allocates a port, never sends 0x3a/0x3b, never
transfers an overlay**.

This is the single most concrete DSP-parity gap found.

### 4.3 Missing / extra / differently-ordered operations

Legend: **MATCH** = Linux does the equivalent; **PARTIAL** = related but not
the same value/order; **MISSING** = no Linux equivalent found; **UNKNOWN** =
Windows value not recoverable from the tables alone. `core.c` =
`creative_zxr_core.c`, `seq.c` = `creative_zxr_seq.c`.

| Area | Linux ZxR (file:line) | Windows evidence | Status |
|---|---|---|---|
| Main DSP image | `ctefx.bin` (`creative_zxr_dsp.c:4`), sha `dcf71cab…` | image 1, sha `90ba1de2…` | **DIFFERENT** |
| DSP start | `DSP_INIT` + `0x40004` marker (`creative_zxr_dsp.c:26-57`) | image 1 = the image the AE-9 extraction pins; AE-9 uses MASTERCONTROL handshake | **DIFFERENT** |
| Boot handshake 0x0c=3/4/5/0 | none | `creative_ae9_dsp.c:2103` (from Windows capture) | **MISSING** |
| DMA chan alloc 0x0a / 0x0b=1 | none | idem | **MISSING** |
| Boot overlay | none | FLS row 1/2/3/5; img2 = AE-9 overlay | **MISSING** |
| Overlay check `0x3f3b4` | none | `0x04000086` (AE-9), variants per row | **MISSING** |
| Speaker-EQ / Y image `0x40000` | SCP params only (`creative_zxr_outfx.c`, module 0x96) | img5 (640 w), img8 (4000 w) | **PARTIAL/UNKNOWN** |
| Board program `0x0` | main image only | img4 (1718 w), img7 (15000 w), img11 (256 w) | **MISSING** |
| Pin config defaults (`SET_CONFIG_DEFAULT_BYTES`) | never written | `PinConfig\11020033` 20 values (agent 2 §3.4) | **MISSING** |
| GPIO front mute | `0x102` (`creative_zxr_seq.c:1126`) | `Front_MutePin 0x02010002` | **MATCH** |
| GPIO surround mute | `0x103` (`:1127`) | `Surround_MutePin 0x02010003` | **MATCH** |
| GPIO HP mute | `0x105` / `0x005` (`:1105,1128,1158`) | `HP_MutePin 0x02010005` | **MATCH** |
| GPIO HP load / 600 Ω | `0x002` on relay path (`:1157`) + `HP_GAIN_PIN 1` (`core.c:41`) | `HPLoad_SelPin 0x00010001` | **PARTIAL** (uses pin 1 kcontrol + pin 2 relay) |
| GPIO 192 kHz range select | `0x004` (`:1511`) | `ExternalDAC_192KSR_SelPin 0x00010004` | **MATCH** |
| GPIO external DAC reset | reset implied by `0x002` pulse (`:1157`) | `ExternalDACReset_Pin 0x00010000` | **PARTIAL/AMBIGUOUS** |
| EAPD | set on pin 0x0b (`:1138`), cleared (`:96`) | no EAPD key; pin defaults | **MATCH/UNKNOWN** |
| Converter format / stream id | `SET_STREAM_FORMAT` + `0x797/0x798` (`core.c:477`, `seq.c:895-905`) | INF `UseI2SDAC=1`, no verb table | **UNKNOWN** |
| Sample rate / clock | `zxr_rate()` 16/48/96/192; PLL 0x40-0x45/0x49/0x51; ASI 3 (`seq.c:130-168`) | INF `UseI2SDAC`, `ExternalDAC_192KSR_SelPin` | **PARTIAL/UNKNOWN** |
| Effects modules | SCP 0x96 (speaker), 0x8f, 0x37 (monitor), 0x95 (CrystalVoice), 0x80 | Control-panel APO nodes; not in INF | **UNKNOWN** (values captured for ZxR; no Windows verb table to diff) |
| DBpro line-in | pin 0x11 input enable (`seq.c:922`) | DBpro = `MSHDAudio`, no Creative config | **MATCH by design** |

**Why the "verbs" side is weak:** the Windows driver does not ship a verb
table in text form. `ctHda.ini` is an installer; `.hda` are DLL catalogues;
the INF carries only board *configuration*, not the verb sequence. The verb
sequence itself is compiled into `ctHda.sys`. The AE-9 Linux comments are the
best available record of Windows' SCP/verb order (they were derived from a USB
capture), and they are consistent with the FLS table. A full verb-level diff
would need either a Windows capture on a ZxR or a decompilation of
`ctHda.sys`; this report proves the *table* differences and flags the
code-level ones.

---

## 5. Per-board differences

`ctHda.ini` has none (§1). The board data is in `ctHda.inf` and in the FLS
row. Summary (details in `02-inf-registry.md` §3, which this report
cross-checks) **[E]**:

* **ZxR (`11020033`)**: `UseI2SDAC=1`, `UseSPDIFDAC=1`,
  `UseAltDACMapping=0`; I2S pin map (`AsiBClk 0`, `AsiSync 1`, `AsiSDO0 2`,
  `AsiMClk 3`, `AsiSDO1 5`); relay pins 2/3/5; `ExternalDACReset 0`,
  `HPLoad 1`, `192KSR 4`; `PinConfig` marks S/PDIF 0x0c/0x0e disconnected
  (`0x414510f0`, `0x41c520f0`); `CalibDelay CSubLR/RearLR = 0xdc` (220 µs);
  `SupportDriveBay=0`, `DoCodecRecovery=0`.
* **Z / Zx (`11020023/24/25/27`)**: `UseSPDIFDAC=1`,
  `UseAltDACMapping=1`, `AltDACMapping=0xff010200`; 1/8" jacks, no RCA;
  `Front_MutePin 7`, `HPAMP_SHDNPin 4`, `ExternalDACReset 5`,
  `192KSR 1`; `CalibDelay FrontLR = 0xc6` (198 µs); `SupportDriveBay=1`.
* **Recon3D (`11020013–18`)**: only `FP_DetectPin` and
  `FPHPCenterLFE_MutePin`; no DAC mapping block.
* **DBpro (`1102003F`)**: bound to `MSHDAudio`; **no** `CodecConfig`,
  `PinConfig` or `DriverSettings` block. It is a second HDA codec on the
  link, handled by Microsoft's class driver on Windows, and in Linux by the
  `ZXR_DBPRO_CAD` path (pin 0x11, `creative_zxr_seq.c:922`). Any attempt to
  apply the ZxR's pin/GPIO block to the DBpro would be wrong.

The FLS matrix (§3.3) is the other per-board axis: the main OS (row 0) is
shared, and the board row supplies the jump table/program/EQ. That is
consistent with the INF split: one shared DSP OS, board-specific data.

---

## 6. Blob fingerprints

### 6.1 FLS images

See §3.2 for offsets/sizes/segs/entropy/sha. Full SHA-256:

```
90ba1de2e2d088c2a42bd111c970f8ee3d986a3057a83bf5b3b5f187c7287e86  img1  main OS
ecc0740bde7ead2be16526edb9d6089ca6413c672679ceeb33b0f13b712dfe1c  img2  432 overlay (= AE-9)
1537faa212f929c24003c067fac288a2989b73db885c144d2a034cfd9cbf97f3  img3  30684 overlay+jt
6d29ddb5b5f2c062204e7a9358b36b67a1aca626e1ea6fc08e844a224fa5391a  img4  6896 @0
6de1f2074b3ca22d83b0b8ef91f930d71e29c53cb5ac574ec226b5888e9f7120  img5  2584 @0x40000
a03cd150835d1e104674644e87fa2a5450609b953b34a7e1ed0532d972cfae8a  img6  392 overlay+jt
1d369f6135fcecae80f1f84d47702bbbc1f47d0fd3d274cdc79cda1d1cdc51af  img7  60024 @0
529b03717f2ec4b0e737fa179926a36dd9f93849f04ccb945758e33c7eb44d9a  img8  16024 @0x40000
947203ff12ad75ccbd6a6d91b0d873af72f4d3a0016f5308b67d839fd1df041f  img9  352 overlay+jt
dc4af47be51cee3b61fa014a9b5b0637bd5caf69b2222bbf4ccdc899cadbcd9a  img10 34784 overlay+jt
47acee627b235e7eee2f93d4122c61d39a0909479cd1dc7fc7db078806c19958  img11 1048 @0
```

### 6.2 Other artifacts

| file | size | sha-256 | note |
|---|---:|---|---|
| `AMD64/ctHda.sys` (2014) | 1,065,728 | `ecb66a61…` | 11 FLS images, table at `0x109150` |
| `AMD64/ctHda.sys` (2020) | 1,081,168 | `6171afae…` | same 11 images, table at `0x10a440` |
| `ctHda.inf` (2014) | 69,897 | `d236c99b…` | per-board config (agent 2) |
| `ctHda.inf` (2020) | 68,838 | `fd0b27bc…` | per-board config (agent 2) |
| `ctHda.ini` (2014) | 22,391 | `f9a17859…` | installer script |
| `CTHMLX64.hda` | 6,404 | `8503e821…` | 23-page hash CTL of `CTHMLX64.dll` |
| `CTHRFX64.hda` | 19,873 | `a83cece2…` | 579-page hash CTL of `CTHRFX64.dll` |
| `AMD64/CTHMLX64.dll` | 72,704 | `ad33355f…` | no `MXFL` |
| `AMD64/CTHRFX64.dll` | 2,353,432 | `bd9f88b2…` | no `MXFL`; APO, not DSP firmware |
| `SBTRed.dll` | 3,813,888 | — | control panel; no `MXFL`; preset UI strings only |
| `SBZ.exe` | 877,056 | — | 21 "SpeakerEQ"/200 "Preset" UI strings, no `MXFL` |
| `AMD64/ctDco64.dll` | 235,520 | — | two `0xdeadbeef` are table sentinels at `0x25a0`, not FLS |
| `/usr/lib/firmware/ctefx.bin` | 655,436 | `dcf71cab…` | Linux ZxR main image (generic) |

Only `ctHda.sys` (x64 and x86) contains `MXFL`/`0xdeadbeef` FLS chains in the
whole 2014 tree and the 2020 driver package. **No DSP microcode exists in
`CTHRFX64.dll`, `CTHMLX64.dll`, `SBTRed.dll`, `SBZ.exe`, `ctDco64.dll`, or the
cabs** (agent 01's high-entropy scan agrees; my own `MXFL`/`0xdeadbeef` scan of
`Program/Driver` + control panel found only `ctHda.sys` and `ctDco64.dll`'s
table sentinels).

### 6.3 Repo comparison

The Linux repo carries **no embedded FLS arrays**. `creative_zxr_dsp.c` only
names the external file (`MODULE_FIRMWARE("ctefx.bin")`); the AE-9 code names
`ctefx-desktop.bin` (655,436, pinned `90ba1de2…`) and
`ctefx-ae9-overlay.bin` (432, pinned `ecc0740b…`). A grep for
`MXFL|4c46584d|655436|432|ecc0740b|90ba1de2|dcf71cab|ctefx` in the repo finds
only those constants/comments/docs. So the *right* Windows blobs are already
known to the tree, just not used by the ZxR path.

---

## 7. Recommendations (ranked)

**R1 — Stop treating `ctHda.ini`/`.hda` as DSP sources.** They are an
installer script and DLL page-hash catalogues. If any tooling (or a future
agent) tries to parse them as verbs/microcode, it will produce noise. Point it
at `ctHda.sys` FLS images. No code change; documentation/expectation fix.
Files: `docs/zxr-v2/findings/01-package.md` §6.2.

**R2 — Add a ZxR overlay + handshake path, gated and health-checked.**
This is the highest parity value. Reuse the AE-9 machinery
(`creative_ae9_dsp.c:1467 dsp_overlay_xfer_once`, `:2103
creative_dsp_boot_handshake`) from the ZxR bring-up
(`creative_zxr_core.c:1664` / `creative_zxr_dsp.c:9`), but:
* make the check word per-image, not the AE-9 constant `0x04000086`
  (`creative_ae9_dsp.c:2082`);
* gate the whole path behind a module parameter (default off until a Windows
  capture confirms the ZxR row);
* abort cleanly if `0x3f3b4` does not read the expected value or if any
  playback stream is live.
Risk: **high** — a wrong row/overlay can arm a DSP DMA channel and leave the
card silent until power-off (the AE-9 comments record exactly this class of
failure). Do not enable by default on a live card.

**R3 — Determine the ZxR row before replaying.** The 8×9 matrix (§3.3) gives
five populated rows; the enum mapping `0→1, 1→2, 2→5` plus the INF order
suggests **row 5** (img10 34784 + img11 1048, check `0x0400008e`), but row 3
(img6 392 + img7 60024 + img8 16024) is the feature-complete alternative.
Settle it with (a) a Windows boot capture of `GET 0x0a/0x3a/0x3b` and the
`0x3f3b4` read, or (b) reading the `CodecId_*` value on a real install, or
(c) a controlled test on one card with health checks. Until then, R2 must be
opt-in and non-default. Files: `ctHda.sys` loader VA `0x2575c` (2014) /
table `0x109150`; 2020 table `0x10a440`.

**R4 — A/B the main image.** Try image 1 (`90ba1de2…`, already pinned in
`extract_firmware.py`) as an alternative to `/lib/firmware/ctefx.bin`
(`dcf71cab…`) on the ZxR. The two are the same OS family with a different
`0x80020` data section and a `0x3000` address shift in the program's first
descriptors (§4.1). Risk: **medium** — a different data section can change
tone/limiting; keep the current image as the fallback and compare with a
loopback/capture, not by ear alone. Files: `creative_zxr_dsp.c:4`.

**R5 — Add the missing pin-config defaults (if a routing defect is seen).**
Windows writes 20 `PinConfig\11020033` values; Linux never issues
`SET_CONFIG_DEFAULT_BYTES`. Agent 2 already documented the decode. This is
mostly cosmetic (location/device-type reporting) if Linux's own mixer drives
routing, so rank it below R2–R4. Files: `creative_zxr_seq.c:441-510`
(`zxr_prepare_codec`), INF `PinConfig\11020033`.

**R6 — Treat the `0x40000` EQ images as candidates, not as the AE-9 HPEQ.**
img5 (640 words) and img8 (4000 words) do not match the AE-9 uploader's
strict 1024-word/`0x40000` check (`creative_ae9_dsp.c:1765`), so they cannot
be fed to `creative_dsp_hpeq_upload()` unchanged. If ZxR speaker-EQ parity is
wanted, a variable-length `0x40000` transfer (the overlay path already handles
arbitrary segments) is the safer base. Risk: **medium**. Do this only after
R2/R3.

**R7 — Keep the current generic-firmware behaviour as the default.** The
existing `ctefx.bin` + `0x40004` path is the known-good configuration. None of
R2–R6 should become default without a hardware capture.

---

## 8. Uncertainty and open questions

1. **Row → board mapping** (§3.3) is inferred from the enum remap and the INF
   order, not observed. This is the main blocker for a safe overlay replay.
2. **Row 1 vs row 5 for ZxR**: row 1 (432, check `0x04000086`) is
   AE-9-identical; row 5 (34784, check `0x0400008e`) is the enum-2 default.
   A Windows capture or a registry read resolves it.
3. **What `0x80020` holds** (main-image difference) is not decoded. The
   `0x3000` address shift at file `0x4d` suggests a relocated build, but
   `0x80020` is only 13.9 % word-equal, so it is not a pure relocation.
4. **Exact Windows verb order** for converter format, stream/clock and the
   effects modules is compiled into `ctHda.sys`, not present in any table.
   The AE-9 comments are the best proxy; a ZxR capture is still needed for a
   verb-level diff.
5. **`.hda` first-page hash** (entry 0) does not match a plain SHA-1 even with
   PE `CheckSum`/security-directory zeroed; the remaining 22/23 and 578/579
   pages prove the format. The exact first-page recipe is not needed.
6. **`AddMCat` trust store**: the consumer of the `.hda` is not disassembled;
   the content semantics are proven, the store is not.

---

## Appendix A — helper scripts (outside the repo)

`/home/darknik/work/zxr-v2-win/extract/agent4/`:

* `fls_scan.py <file>...` — list `MXFL` images, segments, entropy, sha.
* `extract_fls.py <file> <outdir>` — dump each top-level image.
* `pe_xref.py <pe>` — sections, image RVAs, pointer/RVA references.
* `cs_xref.py <pe> <VA>...` — capstone RIP-relative/imm xrefs.
* `fls/` — the 11 extracted images (not in the repo).

## Appendix B — short hex excerpts

`.hda` catalog record (first 24 bytes, MLX64) **[E]**:

```
00 00 00 00 | 03 1f 1e 79 8b f4 8b b8 de 2f 36 ef 57 61 07 32 1e 42 47 ca
```

Main image vs overlay at `0xb7b10` (first 8 words) **[E]**:

```
main : 00000000 00000007 00006201 00035800 00000000 00000007 00006201 00035800
ovl  : 01800001 8c7ec001 01800001 1a8dc001 01800001 e38cc001 01800001 5e9fc001
```

Overlay jump table at `0x3f3a0` (first 6 words) **[E]**:

```
img2/AE-9 : 00800082 00000000 00000000 00000000 00000000 04000086
img6      : 00800042 00000000 00000000 00000000 00000000 02001198
img10     : 00800042 00000000 00000000 00000000 00000000 0400008e
```
