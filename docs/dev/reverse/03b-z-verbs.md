# 03b — Z / Zx / Z SE verb and init tables from the 2014 CD + 2020 INF

Read-only extraction. No driver source edits, no QEMU/VM. The only file written
is this one. Tree: `/home/darknik/work/zxr-final` (branch `sb-refactor`).

Confidence: **[E]** quoted from a file/decode, **[D]** derived from shown data,
**[?]** unknown.

> **What is new here.** The per-board codec init table is not in `ctHda.sys`;
> it is in the **bus-filter driver `ctHDb.sys`**. Z / Zx / Z SE (codec SSIDs
> `11020023/24/25/27/28`) all select the same **37-entry "Zx" table**, which is
> absent from our driver. The ZxR selects a different 20-entry table, and the
> DBpro/CAD-2 248-entry table is skipped on a Z because there is no codec 2.
> The Z processed route is a 12-word table (`E0..E5, E8..EB`), not the ZxR
> 8-word table.

---

## 0. Sources, versions, and the `CA617` reference

| Tag | Path / identity |
|---|---|
| `INF14` | `/home/darknik/work/zxr-v2-win/cd/Audio/program files/Creative/Sound Blaster Z-Series/Program/Driver/ctHda.inf` — `DriverVer=11/17/2014, 6.0.102.0032` (`:16`), `ctHda.ini` `Ver=1.02.0032` (`:6`) |
| `INF74` | `/home/darknik/work/zxr-v2-win/release/SBZxRDriverInstaller_x/pf/Creative/Sound Blaster Z Series Driver/SBZZxRDriver/Driver/ctHda.inf` — `DriverVer=10/30/2020, 6.0.102.0074` (`:17`), `ctHda.ini` `Ver=1.02.0074` |
| `INF75` | `/tmp/opencode/zxr0075/pf/Creative/Sound Blaster Z Series Driver/SBZZxRDriver/Driver/ctHda.inf` — extracted with `innoextract -s -e` from `master_x/tmp/ZDriver/SBZxRDriverInstaller.exe`; sha256 `ec3b57aa…c2f3`; `DriverVer=12/01/2020, 6.0.102.0075`; `ctHda.ini` sha256 `308e0d19…2a6`, `Ver=1.02.0075` |
| `HDB14` | `…/cd/Audio/program files/…/Program/Driver/AMD64/ctHDb.sys` — sha256 `8f5982f8…738b` |
| `HDB74` | `…/release/SBZxRDriverInstaller_x/…/Driver/AMD64/ctHDb.sys` — sha256 `9f5a35fd…e091` |
| `HDB75` | `/tmp/opencode/zxr0075/…/Driver/AMD64/ctHDb.sys` — sha256 `98a9bdb1…e10f6` |
| `HDA14` | `…/cd/Audio/program files/…/Program/Driver/AMD64/ctHda.sys` — sha256 `ecb66a61…78db6` |
| `HDA74` | `…/release/SBZxRDriverInstaller_x/…/Driver/AMD64/ctHda.sys` |
| `HDA75` | `/tmp/opencode/zxr0075/…/Driver/AMD64/ctHda.sys` |
| `CA617` | upstream `sound/hda/codecs/ca0132.c`, Linux v6.17, local copy `/tmp/opencode/ca0132_617.c`. No in-tree source exists on this host. |

**0074 vs 0075:** `diff -u INF74 INF75` changes only `DriverVer`; `diff -u
INI74 INI75` changes only `Ver=`. The 0075 INF/INI have no hardware changes.
The 37-entry and 20-entry codec tables in `HDB14`, `HDB74`, `HDB75` are
**byte-identical** (verified by SHA-256 of the 21/37/20 dwords at the offsets in
§2). All line numbers below are valid for 0074 and 0075; 2014 line numbers are
given separately where they differ.

**2014 vs 2020 Z values:** every Z/Zx `PinConfig`, `CodecConfig` and
`DriverSettings` key present in both INFs has the **same value** (152 common
keys, 0 diffs). 2020 adds the Z SE (`11020028`) block, 29 extra keys.

**`CA617`** is the upstream reference used by
[04b-z-pinmaps.md](04b-z-pinmaps.md); it is not the Windows driver. Windows
behaviour below is taken from `ctHDb.sys`/`ctHda.sys` and the INF; `CA617` is
used only to corroborate sequences that the Windows binaries do not spell out
in a table.

---

## 1. Identity and how Windows selects the Z table

### 1.1 PCI/codec identity

| Card | PCI SSID (`INF75`) | Codec SSID | `CodecType` string | 2014? | 2020? |
|---|---|---|---|---|---|
| Z | `0023` (`:45`), `0024` (`:46`), `0027` (`:48`) | `11020023/24/27` (`:53/:54/:56`) | `Zx` (`:109-112`) | yes | yes |
| Zx | `0025` (`:47`) | `11020025` (`:55`) | `Zx` (`:111`) | yes | yes |
| Z SE | `0028` (`:49`) | `11020028` (`:57`) | `Zx` (`:113`) | **no** | yes |
| ZxR | `0033` (`:50`) | `11020033` (`:58`) | `ZxR` (`:114`) | yes | yes |
| ZxR DBpro | — (codec only) | `1102003F` (`:59`) | — | yes | yes |

`0010` is **not** a Z identity: 2014 binds it to Recon3D (`INF14:41`,
codec `11020010` at `INF14:83`), 2020 labels the controller "Sound Blaster Z"
but has no `11020010` codec binding. Select by codec SSID, not PCI SSID.

### 1.2 `ctHDb.sys` per-board table selection

`F_InitCodec` = `HDB14` RVA `0x1ff0` (file `0x13f0`), table runner =
`0x24b0` (file `0x18b0`). The code:

1. Reads `STATESTS & 0x7fff` (`HDB14` `0x2115-0x2134`).
2. If codec 1 is present, sends `0x101f2000` (GET subsystem ID) and, **only
   for SSID `0x11020010` (Recon3D)**, writes the four ID bytes back via
   `0x720/0x721/0x722/0x723` (`0x21a4-0x2287`). Z and ZxR skip the write-back.
3. If codec 2 is present, repeats with `0x201f2000` (`0x2290-0x2287`).
4. For codec 1, if its SSID high half is `0x11020000`, calls `0x24b0`, which
   reads `HKLM\SYSTEM\CurrentControlSet\Control\cthdb\CodecConfig\
   CodecType_%08X` and matches the 3-entry descriptor array at RVA `0x6840`
   (`Recon3D`, `Zx`, `ZxR`) (`0x24b0-0x25b8`).
5. Applies the selected table's dwords as 4-byte HDA commands.
6. If **codec 2** is Creative (`SSID & 0xffff0000 == 0x11020000`), applies the
   fixed **248-entry CAD-2 table** at RVA `0x6460` (`0x2436-0x2467`). On a Z
   there is no codec 2, so this is skipped. On a ZxR this is the DBpro/CAD-2
   block (Windows normally binds the DBpro to `MSHDAudio`, but the bus filter
   still enumerates it).

Table metadata:

| Descriptor | Name (UTF-16) | Table RVA | Count | `HDB14` file | `HDB74/75` file |
|---|---|---:|---:|---:|---:|
| 0 | `Recon3D` | `0x6310` | 21 | `0x4110` | `0x4310` |
| 1 | `Zx` | `0x6370` | **37** | `0x4170` | `0x4370` |
| 2 | `ZxR` | `0x6410` | 20 | `0x4210` | `0x4410` |
| — | CAD-2 common | `0x6460` | 248 | `0x4260` | `0x4460` |

`CodecType_11020023/24/25/27/28 = "Zx"` (`INF75:109-113`), so **Z, Zx and
Z SE all use the 37-entry table**. This table is **not present in any CORB
capture**: `boot1/boot2/cap2014` contain only one of its entries
(`0x11570a01` at `boot2:60`) — the bus filter programmed it before the trace
attached, or it runs on a path the tracer did not see. Static extraction is
therefore the only source.

---

## 2. The Z / Zx / Z SE 37-entry init table

Source: `HDB14` RVA `0x6370` / file `0x4170`, `HDB74/75` file `0x4370`;
37 dwords = 148 bytes. All three files byte-identical.

```tsv
idx	wire	cad	nid	verb	payload
0	0x11570d09	1	0x15	0x70d	0x09
1	0x11570c23	1	0x15	0x70c	0x23
2	0x11570a01	1	0x15	0x70a	0x01
3	0x1027a1e4	1	0x02	0x7a1	0xe4
4	0x1027a205	1	0x02	0x7a2	0x05
5	0x1027a30a	1	0x02	0x7a3	0x0a
6	0x1037a1e4	1	0x03	0x7a1	0xe4
7	0x1037a205	1	0x03	0x7a2	0x05
8	0x1037a30a	1	0x03	0x7a3	0x0a
9	0x1057a1e0	1	0x05	0x7a1	0xe0
10	0x1057a201	1	0x05	0x7a2	0x01
11	0x1057a30a	1	0x05	0x7a3	0x0a
12	0x1077a1e4	1	0x07	0x7a1	0xe4
13	0x1077a201	1	0x07	0x7a2	0x01
14	0x1077a30a	1	0x07	0x7a3	0x0a
15	0x1097a1f0	1	0x09	0x7a1	0xf0
16	0x1097a201	1	0x09	0x7a2	0x01
17	0x1097a30a	1	0x09	0x7a3	0x0a
18	0x10c78c02	1	0x0c	0x78c	0x02
19	0x10e78b04	1	0x0e	0x78b	0x04
20	0x11570d40	1	0x15	0x70d	0x40
21	0x11570c02	1	0x15	0x70c	0x02
22	0x11570d41	1	0x15	0x70d	0x41
23	0x11570c02	1	0x15	0x70c	0x02
24	0x11570d45	1	0x15	0x70d	0x45
25	0x11570c02	1	0x15	0x70c	0x02
26	0x11550390	1	0x15	0x503	0x90
27	0x11552393	1	0x15	0x523	0x93
28	0x10621831	1	0x06	0x218	0x31
29	0x10673e80	1	0x06	0x73e	0x80
30	0x11570d43	1	0x15	0x70d	0x43
31	0x11570c06	1	0x15	0x70c	0x06
32	0x10679300	1	0x06	0x793	0x00
33	0x11552390	1	0x15	0x523	0x90
34	0x10670d01	1	0x06	0x70d	0x01
35	0x11552290	1	0x15	0x522	0x90
36	0x11570a00	1	0x15	0x70a	0x00
```

### 2.1 Block grouping and what is known

| Entries | Verbs | Meaning | Confidence |
|---|---|---|---|
| 0-2 | `0x70d 09`, `0x70c 23`, `0x70a 01` | ChipIO PLL/extension unlock prefix (same prefix as the CAD-2 table entries 0-2) | **[E]** values; semantics **[?]** |
| 3-17 | `0x7a1/0x7a2/0x7a3` on NIDs `0x02,0x03,0x05,0x07,0x09` | Per-converter init for five converters (Z has 2/3/5/7/9; ZxR uses 2/6/7) | **[E]** values; semantics **[?]** |
| 18-19 | `0x78c=2` on NID `0x0c`, `0x78b=4` on NID `0x0e` | Main-codec S/PDIF out/in setup (0x0c/0x0e are the optical pins) | **[D]** likely S/PDIF config |
| 20-25 | `0x70d 40/41/45` each with `0x70c 02` | PLL PMU writes | **[E]** values; semantics **[?]** |
| 26-27 | `0x503=0x90`, `0x523=0x93` | Vendor ChipIO writes not in `ca0132_regs.h` | **[?]** |
| 28-29 | NID `0x06`: `0x218=0x31`, `0x73e=0x80` | Converter/DIGI setup | **[?]** |
| 30-35 | `0x70d 43`/`0x70c 06`, NID6 `0x793=0`, `0x523=0x90`, NID6 `0x70d=1`, `0x522=0x90` | PLL/clock/extension tail | **[?]** |
| 36 | `0x70a=0` | Close the extension window opened at entry 2 | **[D]** |

### 2.2 ZxR 20-entry table (for comparison)

Source: `HDB14` RVA `0x6410` / file `0x4210`, `HDB74/75` file `0x4410`.

```tsv
idx	wire
0	0x11570d09
1	0x11570c23
2	0x11570a01
3	0x1027a1e4
4	0x1027a205
5	0x1027a30a
6	0x1067a1e0
7	0x1067a205
8	0x1067a30a
9	0x1077a1e4
10	0x1077a201
11	0x1077a30a
12	0x10621831
13	0x10673e80
14	0x11570d44
15	0x11570c06
16	0x10679300
17	0x11552390
18	0x10670d01
19	0x11570a00
```

**Exact deltas Z vs ZxR:**

* Z has converter NIDs `0x03`, `0x05`, `0x09`; ZxR does not.
* ZxR has NID `0x06`; Z uses `0x06` only for entries 28/29/32/34, not the
  `0x7a1/0x7a2/0x7a3` group.
* Z adds `0x78c=2` on `0x0c` and `0x78b=4` on `0x0e` (main-codec S/PDIF).
* Z adds PLL `0x40/0x41/0x45 = 0x02` (ZxR uses `0x44=0x06`).
* Z adds `0x503=0x90`, `0x523=0x93`, and a second `0x523=0x90`; ZxR has one
  `0x523=0x90` only.
* Z adds `0x522=0x90`.
* Z ends with `0x70a=0` like ZxR.

Our current driver has **none** of these 37 entries; `zxr_init_verbs()`
(`cards/z/zxr/zxr_seq.c:114-142`) is the separate 0x70d/0x70e/0x707 chip-init
block from `ctHda.sys`, not the bus-filter table.

---

## 3. Z BAR2 init and pre-DSP block

The Windows CORB trace does not contain BAR2 writes (`zxrtrace.py` logs CORB
only), so this block is from `CA617` (mainline), corroborated by
[04b-z-pinmaps.md](04b-z-pinmaps.md) §6.3. It is card data: Z and ZxR differ.

### 3.1 BAR2 init (`CA617:9247-9324`, `ca0132_mmio_init_sbz`)

The address list is shared; the values are per card. Z / Zx / Z SE table:

```text
0x400 = 0x00000000
0x408 = 0x00000000
0x40c = 0x00000000
0x01c = 0x00820680      (ZxR: 0x00880480)
0xc0c = 0x00000083      (ZxR: 0x00000080)
0xc00 = 0x00000030
0xc04 = 0x00000000
0xc0c = 0x00000003      (ZxR: 0x00000000)
0xc0c = 0x00000003
0xc0c = 0x00000003
0xc0c = 0x00000003
0xc08 = 0x000000c1      (ZxR: 0x00000001)
0xc08 = 0x000000f1
0xc08 = 0x00000001
0xc08 = 0x000000c7
0xc08 = 0x000000c1
0xc04 = 0x00000080
```

The current `zxr_bar2_init()` (`cards/z/zxr/zxr_seq.c:6-20`) is the **ZxR**
table (`0x01c=0x00880480`, `0xc0c=0x80`, `0xc0c=0`, `0xc08=1`,
`0xc08=0xf1`, …). A Z bring-up must use the table above.

### 3.2 Z pre-DSP CORB block (`CA617:9169-9180`, `sbz_pre_dsp_setup`)

```text
BAR2 0x01c = 0x00820680        (twice; MMIO, not CORB)
0x1150b0a4 + 0x11510018 + 0x115300c2 + 0x11540000   -> 0x18b0a4 = 0xc2
0x11170744                    -> NID 0x11 SET_PIN_WIDGET_CONTROL = 0x44
```

`0x18b0a4=0xc2` and the pin word are captured in the ZxR trace
(`boot2:52`, `boot2:464`); the BAR2 value is Z-specific and not captured.

### 3.3 Z GPIO setup (`CA617:3779-3790`, `ca0132_gpio_setup`, QUIRK_SBZ)

```text
0x10171707   NID 1 SET_GPIO_DIRECTION = 0x07   (pins 0,1,2)
0x10171607   NID 1 SET_GPIO_MASK      = 0x07
0x10171504   NID 1 SET_GPIO_DATA      = 0x04
0x10171506   NID 1 SET_GPIO_DATA      = 0x06
```

This is the standard-HDA path for Z path-0 pins 0/1/2. It must not be replaced
by the ZxR BAR2 `0x320` writes. The exact semantics of the two data values
(pin2 high; pin1 then high) are **[D]** out of `CA617`; no Z capture exists.

### 3.4 Z pin-control default (`CA617:8900-8910`)

```text
0x11170740   NID 0x11 SET_PIN_WIDGET_CONTROL = 0x40   (OUT_EN)
0x10b70700   NID 0x0b = 0
0x10c70700   NID 0x0c = 0
0x10e70700   NID 0x0e = 0
0x11270700   NID 0x12 = 0
0x11370700   NID 0x13 = 0
```

The Z output switch does **not** toggle individual pin-widget controls; it
uses GPIO + DAC2PORT (see §5.3). This is the opposite of the current ZxR
driver, which enables/disables pins on every output change.

---

## 4. Pin configs per card

Source: `INF14:686-703` (global), `708-739` (Z/Zx), `741-758` (ZxR);
`INF75:667-684`, `689-731`, `733-750`. `ConfigEx` values are driver-private
and have no HDA verb; they are listed only for completeness.

### 4.1 Z base: `0023`, `0024`, `0025`, `0028`

All four use the same 5 overrides; `0x0c/0x0d/0x0e/0x13` are not in the
per-card block, so the INF's global `[PinConfig.AddReg]` is the only declared
value for them. **Whether the driver falls back to that global key is [D]:**
the pin-config reader builds `PinConfig\<SSID>\Config_<NID>` (`HDA14`
`0x20430-0x20619`, format `%s\%08X` + `Config_%02X` at file offsets `0x1bbd0`,
`0x1c710`), and on a failed read it fetches the codec's current value rather
than obviously trying `PinConfig\Config_<NID>`. Treat the global values as the
intended defaults, but confirm with `GET_CONFIG_DEFAULT` (0xf1c..0xf1f) on a
real Z before relying on them.

| NID | Value | 2014 line | 2020 line | Wire commands (`0x71c..0x71f`) |
|---|---|---|---|---|
| `0x0b` | `0x01017010` | `708` | `689` | `0x10b71c10 0x10b71d70 0x10b71e01 0x10b71f01` |
| `0x0f` | `0x0221701f` | `710` | `691` | `0x10f71c1f 0x10f71d70 0x10f71e21 0x10f71f02` |
| `0x10` | `0x01017012` | `712` | `693` | `0x11071c12 0x11071d70 0x11071e01 0x11071f01` |
| `0x11` | `0x01017011` | `714` | `695` | `0x11171c11 0x11171d70 0x11171e01 0x11171f01` |
| `0x12` | `0x01a170f0` | `716` | `697` | `0x11271cf0 0x11271d70 0x11271ea1 0x11271f01` |
| `0x0c` | `0x014510f0` | `688` | `669` | `0x10c71cf0 0x10c71d10 0x10c71e45 0x10c71f01` |
| `0x0d` | `0x014510f0` | `690` | `671` | `0x10d71cf0 0x10d71d10 0x10d71e45 0x10d71f01` |
| `0x0e` | `0x01c520f0` | `692` | `673` | `0x10e71cf0 0x10e71d20 0x10e71ec5 0x10e71f01` |
| `0x13` | `0x908700f0` | `702` | `683` | `0x11371cf0 0x11371d00 0x11371e87 0x11371f90` |

Decode (kernel `AC_DEFCFG_*` layout):

| NID | Z role | conn | loc | dev | ctype | assoc/seq |
|---|---|---|---|---|---|---|
| `0x0b` | Front L/R line out | jack | rear | LineOut | 1/8" | 1/0 |
| `0x0c` | S/PDIF out 1 | jack | rear | SPDIFOut | optical | f/0 |
| `0x0d` | Digital out | jack | rear | SPDIFOut | optical | f/0 |
| `0x0e` | S/PDIF in | jack | rear | SPDIFIn | optical | f/0 |
| `0x0f` | Back-panel HP | jack | front | HPOut | 1/8" | 1/f |
| `0x10` | C/LFE or front HP | jack | rear | LineOut | 1/8" | 1/2 |
| `0x11` | Rear L/R / line-mic | jack | rear | LineOut | 1/8" | 1/1 |
| `0x12` | Mic / line in | jack | rear | MicIn | 1/8" | f/0 |
| `0x13` | What U Hear | fixed | 0x10 | 8 | other | f/0 |

**ZxR deltas:** `0x0b=0x01047110` (RCA), `0x0c=0x414510f0` and
`0x0e=0x41c520f0` (**no physical connection**), `0x0f=0x0122711f` (1/4"),
`0x10=0x01017111`, `0x11=0x01017114`, `0x12=0x01a271f0`, `0x13=0x908700f0`.
The current `zxr_pin_configs[]` is exactly this ZxR set; it must not be used
for Z.

### 4.2 Z `0027`: global fallback

`0027` has no per-card `PinConfig` block (`grep 'PinConfig\11020027' INF14
INF75` → 0). The INF therefore declares only the global `[PinConfig.AddReg]`
values (`INF14:686-703`, `INF75:667-684`). Whether the SSID-keyed ctHda
reader uses this key or leaves the codec defaults is the same **[D]** caveat
as §4.1; [04b](04b-z-pinmaps.md) treats it as effective.

| NID | Value |
|---|---|
| `0x0b` | `0x01014110` |
| `0x0c` | `0x014510f0` |
| `0x0d` | `0x014510f0` |
| `0x0e` | `0x01c520f0` |
| `0x0f` | `0x0221401f` |
| `0x10` | `0x01016011` |
| `0x11` | `0x01013014` |
| `0x12` | `0x01a190f0` |
| `0x13` | `0x908700f0` |

Functional fields (`conn/loc/dev/ctype`) are the same as the Z base for every
analog pin; only color and sequence differ (`0x10` seq 1 vs 2; `0x11` seq 4
vs 1). Treat it as a routing alias of Z, but write the global dwords for
parity **[D]**, after confirming the fallback.

### 4.3 `CA617` reference

`CA617:1207-1219` `sbz_pincfgs[]` is the in-tree Z table; it differs from the
INF at `0x0e` (`0x01c510f0` vs `0x01c520f0`) and `0x11` (`0x01017014` vs
`0x01017011`), and adds an `0x18=0x50d000f0` pin not in the INF. The current
tree has no Z table at all (`cards/z/zxr/zxr_seq.c:152-165` is ZxR only).

---

## 5. GPIO: Z table, transport, and output sequence

### 5.1 Z descriptor values (`INF14:787-792`, `INF75:760-794`)

All five Z-group codec SSIDs have byte-identical 6-entry blocks. Decode from
`findings/06-gpio-relay.md` §2.2: low byte = pin; bits `23:16` = path
(`0` = NID-1 standard HDA GPIO, `1` = BAR2 `0x320`); bit 24 = input; bit 25 =
invert.

| Index | Function | Raw | Pin | Path | Dir | Inv | Logical `on` | Scope |
|---:|---|---|---:|---:|---|---|---|---|
| 0 | `FP_DetectPin` | `0x03010002` | 2 | 1 | in | 1 | plug polarity **[?]** | Z3 |
| 8 | `ExternalDACReset_Pin` | `0x00000005` | 5 | 0 | out | 0 | `0`=reset, `1`=run **[D]** | Z3 |
| 9 | `ExternalDAC_192KSR_SelPin` | `0x00000001` | 1 | 0 | out | 0 | `1`=192 kHz **[D]** | Z3 |
| 10 | `AntiPop_MutePin` | `0x00000000` | 0 | 0 | out | 0 | **[?]** | Z3 |
| 11 | `Front_MutePin` | `0x00010007` | 7 | 1 | out | 0 | `1`=mute **[E]** | Z3 |
| 15 | `HPAMP_SHDNPin` | `0x02010004` | 4 | 1 | out | 1 | `1`=amp enabled **[D]** | Z3 |

ZxR (`INF14:797-811`, `INF75:797-811`) instead uses path-1 pins 0/1/2/3/4/5
for ext reset / 600 Ω / front mute / surround mute / 192KSR / HP mute, and
has no FP-detect/anti-pop. The current driver's BAR2 `0x320` map
(`zxr_core.c:419-430`) is the ZxR one.

### 5.2 Transport split

| Pins | Transport | Verbs |
|---|---|---|
| Z path-0 pins 0,1,5 | standard HDA at NID 1 | `0x717 SET_GPIO_DIRECTION`, `0x716 SET_GPIO_MASK`, `0x715 SET_GPIO_DATA`; reads `0xf17/0xf16/0xf15` |
| Z path-1 pins 2,4,7 | CA0113 BAR2 `0x320` | `value = pin | (level << 8)`; read back echoes the command |
| ZxR all output pins | BAR2 `0x320` | same |

`CA617:3779-3790` gives the Z standard-path bring-up (§3.3). Current
`zxr_gpio_command()` only implements the BAR2 half; a Z needs both. The
in-tree/mainline code sometimes writes path-0 pins 0/1 through BAR2 as well
(`CA617:8893-8896`, `sbz_region2_exit`), so the INF path flag and the in-tree
transport disagree; treat the transport as **[D]** until a Z BAR2 trace is
captured.

### 5.3 Z output switch (exact, from `CA617:1411-1431`)

`quirk_out_set_data[QUIRK_SBZ]`:

| Output | DAC2PORT `0x0d` | GPIO writes (pin=level, in order 7,4,1) |
|---|---|---|
| Speakers | `0x18` | pin7=0, pin4=1, pin1=1 |
| Headphones | `0x12` | pin7=1, pin4=1, pin1=0 |

Wire form (`ca0113_mmio_gpio_set` writes `pin | level<<8` directly, no
inversion):

```text
Speakers:   0x0007, 0x0104, 0x0101, then DAC2PORT 0x0d=0x18
Headphones: 0x0107, 0x0104, 0x0001, then DAC2PORT 0x0d=0x12
```

DAC2PORT `0x0d` is written with the EX path (`0x717=0x0d`,
`0x718=<value>`), because the value is `>= 8` (`CA617:4719`, `1795-1813`).

The ZxR values are different: DAC2PORT `0x24`/`0x21`, GPIO pins 2/3/5 with
speakers `1,1,0` and headphones `0,1,1` (`CA617:1433-1453`). The current
`zxr_setup_headphones()`/`zxr_select_rca()` use the ZxR set.

**Conflict to resolve:** pin 1 is named `ExternalDAC_192KSR_SelPin` in the
INF, yet the in-tree Z output switch toggles it per output. Either the name
is wrong for Z or the in-tree table is wrong. Do not treat the table as final
until pin 1 is scoped at 96/192 kHz ([04b](04b-z-pinmaps.md) §11 item 5).

---

## 6. PMR1 `0x18b030`

Windows `ctHda.sys` common chip init `0x9e88` (`HDA14` file `0x9288`;
`HDA74/75` RVA `0xa62c`, file `0x9a2c`) does:

1. `0x18b008` read → write `0xf8` → write `0xf0` (stream-hold bit 3 pulse).
2. Read registry `PMR1_PDSNS`; if nonzero, set bit 4 (`0x10`) of `0x18b030`
   and leave bit 3 alone.
3. Else read `PMR1_SNSP`; clear bit 4; if SNSP nonzero set bit 3 (`0x08`),
   otherwise clear bit 3; write `0x18b030`.
4. `chipio_set_control_param(4, 0x3ff)` → `0x1156ffc4` (PMU index 4).

For **Z / Zx / Z SE**: `PMR1_SNSP=0` and no `PMR1_PDSNS` key, so both bits 3
and 4 end up **clear** (read-modify-write preserving the other bits). For
**ZxR**: `PMR1_PDSNS=1`, so bit 4 is **set** and bit 3 is untouched.

Evidence: `INF14:882-884` / `INF75:874-877` (SNSP=0) and `INF14:886` /
`INF75:879` (PDSNS=1); `HDA14` `0xa213-0xa2a0`; `HDA74/75` RVA
`0xa9b7-0xaa44`. Current `zxr_pmr1()` (`cards/z/zxr/zxr_seq.c:519-536`)
always sets bit 4 and is therefore ZxR-only.

The captured ZxR boot only **reads** `0x18b030` (`boot2:315-319`); the write
is static-analysis-only. The Z write is therefore **[D]** until captured.

---

## 7. `AltDACMapping` and the Z processed route

### 7.1 Windows algorithm

`ctHda.sys` dispatcher `HDA14` RVA `0x1327c` reads
`UseAltDACMapping` (`[ctx+0xc]`) and calls the Z/Zx function at RVA `0x12864`
(VA `0x22864`, file `0x11c64`) when it is 1. `HDA74/75` function RVA
`0x130dc`, file `0x124dc`; caller RVA `0x13b2e`, file `0x12f2e`.

The function (`HDA14` `0x12864-0x12aa6`):

1. Sets stream `0x0c` to 6 channels and control on.
2. Reads the reference stream's port list: head byte at XRAM `0x1584`,
   next pointers at `0x1478+slot` (same shape as `zxr_remap()`).
3. For 6 ports, reads the route word at `0x190000 + 4*slot`, masks
   `0xffff00ff`, and writes destination `E0/E1/E4/E5/E2/E3` from the map
   array. The map array is the built-in `{1,0,2,0xff}`, overwritten by
   `AltDACMapping` (`0xff010200` → bytes `{0,2,1,0xff}`).
4. If DSP parameter 9 is nonzero, repeats for the next 6 ports with
   destination `E8/E9/EC/ED/EA/EB`.
5. Writes `0x19042c = 1`.

Destination arithmetic: pair `map[i/2]`, position `i&1`, then
`((i&1) + 2*map[i/2]) << 8` minus `0x2000` (first bank) or `0x1800` (second
bank), masked to `0xff00`. For `{0,2,1}` this produces exactly
`E0,E1,E4,E5,E2,E3` and `E8,E9,EC,ED,EA,EB`.

### 7.2 Static Z route table (`CA617:803-823`, `stream_remap_data[1]`)

`CA617` has the result as a static table. It matches the algorithm exactly:

| Stream | Count | Words |
|---|---:|---|
| `0x14` (playback) | 4 | `0x1f8c0, 0x1f9c1, 0x1fac6, 0x1fbc7` |
| `0x0c` (DSP, Z) | 12 | `0x1e0c0, 0x1e1c1, 0x1e4c2, 0x1e5c3, 0x1e2c4, 0x1e3c5, 0x1e8c6, 0x1e9c7, 0x1ecc8, 0x1edc9, 0x1eaca, 0x1ebcb` |
| `0x0c` (DSP, ZxR) | 8 | `0x140c2, 0x141c3, 0x150c4, 0x151c5, 0x142c8, 0x143c9, 0x152ca, 0x153cb` |

The Z 12-word destinations are `E0,E1,E4,E5,E2,E3,E8,E9,EC,ED,EA,EB`.
The ZxR 8-word destinations are `40,41,50,51,42,43,52,53`.

**Current driver:** `zxr_processed_route()` (`cards/z/zxr/zxr_seq.c:1617-1633`)
hard-codes the ZxR 4-word `dac[]` and 8-word `dsp[]`. The 4-word `dac[]` is
shared; the 8-word `dsp[]` must become the 12-word Z table (or the generic
remap algorithm) for Z/Zx/Z SE. The bar to apply is `0x19042c = 1`.

### 7.3 `UseAltDACMapping` flags

`INF14:829-837`, `INF75:814-837`:

| Card | `UseSPDIFDAC` | `UseI2SDAC` | `UseAltDACMapping` | `AltDACMapping` |
|---|---|---|---|---|
| Z/Zx/Z SE | 1 | absent | **1** | `0xff010200` |
| ZxR | 1 | **1** | 0 | `0xff010200` (unused) |

The value is a route-table selection, not a register write.

---

## 8. Clocks: `0x1890xx`, `0x725`, ASI — correction to 03/04b

`HDA14` `0x9e88` calls function `0x11600` at RVA `0xa304`; `0x11600` is
common chip init, not the ZxR route. It writes:

```text
0x189000 = 0x0001f100
0x189004 = 0x0001f100
0x189008 = 0x0001f100
0x18900c = 0x0001f100
0x794     = 0x17
0xfa92    = 0x22
0x51      = 0x98          (PLL)
0x725     = 0x82
0x710 0x77 (= ASI id 23, value 3)
0x18902c = 0x00000000 then 0x00000003
0x43=0x08, 0x40=0x0c, 0x41=0x0b, 0x42=0x07, 0x45=0x0d
```

`0x11600` reads the `Asi*Pin` registry keys (`HDA14` `0x21b62-0x21c0d`;
strings `AsiMClkPin/AsiBClkPin/AsiSyncPin/AsiSDO0Pin/AsiSDO1Pin`) to build
one PLL byte, and drives GPIO index 8 (external-DAC reset) low before the
clock writes. Z has no `Asi*Pin` keys, so the PLL byte differs, but the
four `0x1890xx` writes and the `0x725`/ASI/`0x18902c` sequence are in the
common path.

**Correction:** [03-hda-verbs.md](03-hda-verbs.md) §7.2/§8 and
[04b-z-pinmaps.md](04b-z-pinmaps.md) §6.3 call this block ZxR-only. That is
true of mainline `CA617` (`zxr_pre_dsp_setup` is `QUIRK_ZXR` only,
`CA617:9209-9240`), but **not** of the Windows driver: Windows runs it for
every board. For Windows parity, Z/Zx/Z SE must run the four `0x1890xx`
writes and the `0x725`/ASI/`0x18902c` sequence too; only the ASI-derived
PLL byte is board-dependent. This is a Windows-vs-mainline divergence, not a
Z/ZxR split. Mark the exact Z PLL byte **[?]** until a Z BAR2 trace exists.

Current `zxr_set_clocks()` (`cards/z/zxr/zxr_seq.c:204-242`) writes only
`0x189000` and `0x18900c`, not `0x189004/0x189008` — a gap on all boards.

---

## 9. Main-codec optical `0x0c/0x0d/0x0e`

Z/Zx/Z SE do **not** disable the main-codec S/PDIF pins; the ZxR does.

| Item | Z / Zx / Z SE | ZxR |
|---|---|---|
| Pin `0x0c` | `0x014510f0` (jack, S/PDIF out) | `0x414510f0` (**no physical connection**) |
| Pin `0x0d` | `0x014510f0` (jack, digital out) | `0x014510f0` (jack, digital out) |
| Pin `0x0e` | `0x01c520f0` (jack, S/PDIF in) | `0x41c520f0` (**no physical connection**) |
| Init table | `0x10c78c02` (NID `0x0c`, verb `0x78c`, payload 2), `0x10e78b04` (NID `0x0e`, verb `0x78b`, payload 4) | **not present** |
| Driver | no Z optical PCM/pin path; `cards/common/pcm.c:744-794` is the generic S/PDIF formatter | DBpro PCM 3/5/6 |

The two Zx init verbs `0x78c`/`0x78b` are the only static optical setup in
the codec table; their exact semantics are **[D]** likely S/PDIF format. The
INF does not say which of `0x0c`/`0x0d` is the physical TOSLINK — represent
both and identify by loopback before wiring a PCM ([04b](04b-z-pinmaps.md)
§7, §11 item 2).

The current driver never sends `0x78c`/`0x78b` and has no main-codec optical
PCM. That is a Z-specific missing block.

---

## 10. 198 µs delay and the −1 dB clamp

### 10.1 198 µs = user-mode calibration value, not a verb

`CalibDelay\FrontLR = 0x000000c6` (198 µs) for `0023/24/25/27/28`
(`INF14:914-923`, `INF75:910-923`). It is read only by the user-mode
`CtHdaC64.DLL` / `CtHdaCtl.DLL` (`grep -a` finds the string there, not in
`ctHda.sys`). `CA617:7753-7756` has the equivalent
`sbz_default_delay_values = {0x394f9e38, 0x394f9e38, 0, 0, 0, 0}`
(= 198 µs on FL/FR only). Current `ZXR_SPK_DELAY_US 220` and
`zxr_spk_delay_val()` (`cards/z/zxr/zxr_outfx.c:49`, `:368-370`) apply the
ZxR 220 µs base to C/Sub/Rear and 0 to front — the inverse channel pattern.
A Z port needs `{198,198,0,0,0,0}` µs and a per-channel array, not one
constant.

### 10.2 −1 dB clamp = dead INF key

`LineOutEx2..5_MaxVolume = 0xFFFFFF9C` (−100 mB = −1 dB) exists for
`0023/24/25/27/28` (`INF14:855-868`, `INF75:840-863`). **No binary in the
2014 or 2020 package reads it**: a byte scan for the UTF-16/ASCII strings in
`ctHda.sys`, `CtHdaC64.dll`, `CtHdaCtl.dll`, `CtHdaSvc.exe`, `SBZ.exe` finds
no consumer. It is an installer-only value, **not a verb** and not a driver
requirement.

**Correction:** [03-hda-verbs.md](03-hda-verbs.md) §7.3/§8 lists the −1 dB
clamp as "MISSING". That is wrong: there is nothing to implement. Keep
`ZXR_VOLUME_MAX = 0x5a` (0 dB) unless a Windows trace shows an actual clamp
applied.

---

## 11. Family-shared vs Z-only vs ZxR-only

| Block | Shared (`cards/z/`) | Z/Zx/Z SE only (`cards/z/z/z.c`) | ZxR only (`cards/z/zxr/`) |
|---|---|---|---|
| CORB/RIRB, ChipIO/DSPIO, SCP | yes | — | — |
| ctHDb type table | mechanism | **37-entry Zx table** | 20-entry ZxR table |
| CAD-2 248-entry table | — | — | yes (skipped on Z) |
| Chip init verbs `0x70d/0x70e/0x707` + `0x6ff c4` | yes | — | — |
| `0x793/0x794/0x790` node word | yes | — | — |
| `0x18b008` hold pulse | yes | — | — |
| PMR1 `0x18b030` mechanism | yes | **clear bits 3+4** | set bit 4 |
| `0x18b0a4=0xc2` | yes | — | — |
| BAR2 init table | addresses | **Z values** | ZxR values |
| Pin configs | writer | **Z table + 0027 global** | ZxR table |
| GPIO descriptor map | writer | **pins 0/1/2/4/5/7** | pins 0/1/2/3/4/5 |
| GPIO transport split | both | **path0: 0,1,5; path1: 2,4,7** | all path1 |
| Output switch | DAC2PORT mechanism | **0x18/0x12 + pins 7,4,1** | 0x24/0x21 + pins 2,3,5 |
| I²S DAC / ASI pin map | — | — | yes |
| `0x1890xx` / `0x725` / ASI | **Windows common** | same (PLL byte may differ) | same |
| `0x18b098/0x18b09c` | mechanism | **0x0c / 0x0c** | 0x0c / 0xcc |
| Processed route stream `0x0c` | engine | **12 words** | 8 words |
| Main-codec optical `0x0c/0x0d/0x0e` | — | **yes** | disabled on codec 1 |
| DBpro PCM 3/5/6 | — | — | yes |
| 600 Ω / surround relay | — | — | yes |
| Calib delay | DSP request | **198 µs FL/FR** | 220 µs C/Sub/Rear |
| −1 dB clamp | — | INF-only, no consumer | — |

---

## 12. Master machine-readable table

Columns: `block, scope, source, offset_or_line, cad, nid, verb, payload, wire,
in_tree`. `scope`: `F` = family-shared, `Z3` = Z/Zx/Z SE only, `ZR` = ZxR only,
`C` = card data. `in_tree` names the current CA0132/creative location, or
`none`.

```tsv
block	scope	source	offset_or_line	cad	nid	verb	payload	wire	in_tree
identity_Z	Z3	INF75	45,53	-	-	-	-	-	creative_board_id.c:47
identity_Zx	Z3	INF75	47,55	-	-	-	-	-	none
identity_ZSE	Z3	INF75	49,57	-	-	-	-	-	none
identity_ZxR	ZR	INF75	50,58	-	-	-	-	-	zxr_core.c:209
type_table_select	F	HDB14	0x24b0	-	-	-	-	-	none
type_table_Zx	Z3	HDB14/Zx	0x6370/0x4170	1	-	-	-	-	none
type_table_ZxR	ZR	HDB14/ZxR	0x6410/0x4210	1	-	-	-	-	none
type_table_CAD2	ZR	HDB14	0x6460/0x4260	2	-	-	-	-	none
pin_0b_Z	Z3	INF75	689	1	0x0b	0x71c	0x10	0x10b71c10	zxr_set_pin_configs
pin_0b_Z	Z3	INF75	689	1	0x0b	0x71d	0x70	0x10b71d70	zxr_set_pin_configs
pin_0b_Z	Z3	INF75	689	1	0x0b	0x71e	0x01	0x10b71e01	zxr_set_pin_configs
pin_0b_Z	Z3	INF75	689	1	0x0b	0x71f	0x01	0x10b71f01	zxr_set_pin_configs
pin_0f_Z	Z3	INF75	691	1	0x0f	0x71c	0x1f	0x10f71c1f	zxr_set_pin_configs
pin_0f_Z	Z3	INF75	691	1	0x0f	0x71d	0x70	0x10f71d70	zxr_set_pin_configs
pin_0f_Z	Z3	INF75	691	1	0x0f	0x71e	0x21	0x10f71e21	zxr_set_pin_configs
pin_0f_Z	Z3	INF75	691	1	0x0f	0x71f	0x02	0x10f71f02	zxr_set_pin_configs
pin_10_Z	Z3	INF75	693	1	0x10	0x71c	0x12	0x11071c12	zxr_set_pin_configs
pin_10_Z	Z3	INF75	693	1	0x10	0x71d	0x70	0x11071d70	zxr_set_pin_configs
pin_10_Z	Z3	INF75	693	1	0x10	0x71e	0x01	0x11071e01	zxr_set_pin_configs
pin_10_Z	Z3	INF75	693	1	0x10	0x71f	0x01	0x11071f01	zxr_set_pin_configs
pin_11_Z	Z3	INF75	695	1	0x11	0x71c	0x11	0x11171c11	zxr_set_pin_configs
pin_11_Z	Z3	INF75	695	1	0x11	0x71d	0x70	0x11171d70	zxr_set_pin_configs
pin_11_Z	Z3	INF75	695	1	0x11	0x71e	0x01	0x11171e01	zxr_set_pin_configs
pin_11_Z	Z3	INF75	695	1	0x11	0x71f	0x01	0x11171f01	zxr_set_pin_configs
pin_12_Z	Z3	INF75	697	1	0x12	0x71c	0xf0	0x11271cf0	zxr_set_pin_configs
pin_12_Z	Z3	INF75	697	1	0x12	0x71d	0x70	0x11271d70	zxr_set_pin_configs
pin_12_Z	Z3	INF75	697	1	0x12	0x71e	0xa1	0x11271ea1	zxr_set_pin_configs
pin_12_Z	Z3	INF75	697	1	0x12	0x71f	0x01	0x11271f01	zxr_set_pin_configs
pin_0c_Z	Z3	INF75	669	1	0x0c	0x71c	0xf0	0x10c71cf0	none
pin_0c_Z	Z3	INF75	669	1	0x0c	0x71d	0x10	0x10c71d10	none
pin_0c_Z	Z3	INF75	669	1	0x0c	0x71e	0x45	0x10c71e45	none
pin_0c_Z	Z3	INF75	669	1	0x0c	0x71f	0x01	0x10c71f01	none
pin_0d_Z	Z3	INF75	671	1	0x0d	0x71c	0xf0	0x10d71cf0	none
pin_0d_Z	Z3	INF75	671	1	0x0d	0x71d	0x10	0x10d71d10	none
pin_0d_Z	Z3	INF75	671	1	0x0d	0x71e	0x45	0x10d71e45	none
pin_0d_Z	Z3	INF75	671	1	0x0d	0x71f	0x01	0x10d71f01	none
pin_0e_Z	Z3	INF75	673	1	0x0e	0x71c	0xf0	0x10e71cf0	none
pin_0e_Z	Z3	INF75	673	1	0x0e	0x71d	0x20	0x10e71d20	none
pin_0e_Z	Z3	INF75	673	1	0x0e	0x71e	0xc5	0x10e71ec5	none
pin_0e_Z	Z3	INF75	673	1	0x0e	0x71f	0x01	0x10e71f01	none
pin_13_Z	Z3	INF75	683	1	0x13	0x71c	0xf0	0x11371cf0	none
pin_13_Z	Z3	INF75	683	1	0x13	0x71d	0x00	0x11371d00	none
pin_13_Z	Z3	INF75	683	1	0x13	0x71e	0x87	0x11371e87	none
pin_13_Z	Z3	INF75	683	1	0x13	0x71f	0x90	0x11371f90	none
gpio_init_Z	Z3	CA617	3779-3790	1	1	0x717	0x07	0x10171707	zxr_gpio_command
gpio_init_Z	Z3	CA617	3779-3790	1	1	0x716	0x07	0x10171607	zxr_gpio_command
gpio_init_Z	Z3	CA617	3779-3790	1	1	0x715	0x04	0x10171504	zxr_gpio_command
gpio_init_Z	Z3	CA617	3779-3790	1	1	0x715	0x06	0x10171506	zxr_gpio_command
gpio_pin_7	Z3	INF75	764	-	-	-	-	0x0107/0x0007	zxr_gpio_command
gpio_pin_4	Z3	INF75	765	-	-	-	-	0x0104/0x0004	zxr_gpio_command
gpio_pin_1	Z3	INF75	762	-	-	-	-	0x0101/0x0001	zxr_gpio_command
gpio_pin_5	Z3	INF75	761	-	-	-	-	0x0105/0x0005	zxr_gpio_command
gpio_pin_0	Z3	INF75	760	-	-	-	-	0x0100/0x0000	zxr_gpio_command
out_spk_Z	Z3	CA617	1416-1422	-	-	0x717/0x718	0x0d=0x18	0x1017170d 0x10171818	zxr_param
out_spk_gpio7	Z3	CA617	1420	-	-	-	-	0x0007	zxr_gpio_command
out_spk_gpio4	Z3	CA617	1420	-	-	-	-	0x0104	zxr_gpio_command
out_spk_gpio1	Z3	CA617	1420	-	-	-	-	0x0101	zxr_gpio_command
out_hp_Z	Z3	CA617	1424-1430	-	-	0x717/0x718	0x0d=0x12	0x1017170d 0x10171812	zxr_param
out_hp_gpio7	Z3	CA617	1428	-	-	-	-	0x0107	zxr_gpio_command
out_hp_gpio4	Z3	CA617	1428	-	-	-	-	0x0104	zxr_gpio_command
out_hp_gpio1	Z3	CA617	1428	-	-	-	-	0x0001	zxr_gpio_command
pmr1_clear34	Z3	INF75/HDA14	874-877/0xa213	1	0x15	-	-	RMW 0x18b030 clear 0x18	zxr_pmr1
pmr1_set4	ZR	INF75/HDA14	879/0xa213	1	0x15	-	-	RMW 0x18b030 set 0x10	zxr_pmr1
hold_18b008	F	HDA14	0xa082-0xa0c5	1	0x15	0x000/0x100/0x300/0x400	0xf8 then 0xf0	0x115300f8 0x11540000; 0x115300f0 0x11540000	none
clocks_189000	F	HDA14	0x11c12	1	0x15	0x000/0x100/0x300/0x400	0x1f100	0x11509000/04/08/0c + 0x11510018 + 0x1153f100 + 0x11540001	zxr_set_clocks
clocks_725	F	HDA14	0x11c92	1	0x15	0x725	0x82	0x11572582	zxr_set_clocks
clocks_asi	F	HDA14	0x11cca	1	0x15	0x710	0x77	0x11571077	zxr_set_clocks
mic_098_Z	Z3	CA617	5164	1	0x15	0x000/0x100/0x300/0x400	0x0000000c	0x1150b098 0x11510018 0x1153000c 0x11540000	zxr_setup_mic
mic_09c_Z	Z3	CA617	5165	1	0x15	0x000/0x100/0x300/0x400	0x0000000c	0x1150b09c 0x11510018 0x1153000c 0x11540000	zxr_setup_mic
mic_09c_ZxR	ZR	CA617	5169	1	0x15	0x000/0x100/0x300/0x400	0x000000cc	0x1150b09c 0x11510018 0x115300cc 0x11540000	zxr_setup_mic
route_14	F	CA617	803-808	-	-	-	-	0x1f8c0/0x1f9c1/0x1fac6/0x1fbc7	zxr_processed_route
route_0c_Z	Z3	CA617	809-816	-	-	-	-	0x1e0c0..0x1ebcb (12)	none
route_0c_ZxR	ZR	CA617	817-822	-	-	-	-	0x140c2..0x153cb (8)	zxr_processed_route
delay_Z	Z3	INF75	911	-	-	-	-	{198,198,0,0,0,0}us	zxr_spk_delay_val
delay_ZxR	ZR	INF75	935-936	-	-	-	-	{0,0,220,220,220,220}us	zxr_spk_delay_val
clamp_Z	Z3	INF75	840-863	-	-	-	-	none (no consumer)	none
```

Note: the master table repeats the core Z pin/GPIO rows only; the full
37-entry init table is §2, the full 20-entry ZxR table is §2.2, and the full
pin/GPIO matrices are §4/§5. `in_tree` is the **current** tree, not the
target `cards/z/` split.

---

## 13. Mapping to `cards/z/` and the first verb blocks to port

### 13.1 Target files (per `docs/dev/reverse/README.md`)

| File | Z content |
|---|---|
| `cards/z/z.h` | `struct z_card_desc` fields for codec IDs, `z_init_table`, `z_pincfg`, `z_gpio`, `z_route`, `z_optical`, `pmr1_clear/set`, `calib_delay_us[6]`, `dac2port_spk/hp` |
| `cards/z/z_seq.c` | generic `z_init_table_send()`, `z_pincfg_apply()`, `z_pmr1_apply()`, `z_gpio_standard_set()`, `z_gpio_vendor_set()`, `z_route_remap()`, `z_clock_init()` |
| `cards/z/z_core.c` | board lookup, output switch, volume/pin policy |
| `cards/z/z_fx.c` | shared `0x96/0x95/0x80/0x37` effects (from `zxr_outfx.c`/`zxr_infx.c`) |
| `cards/z/z/z.c` | Z/Zx/Z SE tables: 37-entry init, pin configs, GPIO map, 12-word route, 198 µs, main optical, PMR1 clear |
| `cards/z/zxr/zxr_seq.c` | ZxR 20-entry table, ZxR pin/GPIO, 248 CAD-2 table, DBpro, I²S, 600 Ω, 220 µs |

### 13.2 Order of the first blocks

This is the Windows order (bus filter before function driver; function driver
before DSP load), with the current tree's function names:

1. **Accept the card**: codec SSIDs `11020023/24/25/27/28`; select the Z
   descriptor. `11020010` stays unsupported.
2. **Send the 37-entry `Zx` table** (§2), after the codec is awake/reset and
   before the chip init verbs. Exact order relative to `zxr_init_verbs` is
   **[D]** because the capture lacks the table.
3. **BAR2 init Z values** (§3.1).
4. **Z pre-DSP**: `0x01c=0x00820680` twice, `0x18b0a4=0xc2`, pin `0x11=0x44`
   (§3.2).
5. **Chip init verbs** `0x70d/0x70e/0x707` + `0x6ff c4` (shared; current
   `zxr_init_verbs()` is correct for this block).
6. **Hold pulse**: `0x18b008` read → `0xf8` → `0xf0` (before `DSP_INIT`
   in the ZxR capture, `boot2:294-300`).
7. **DSP init**: `0x11670880`, `0x11670300 DSP_INIT`, then the parameter/flag
   block (`0x71002/00/01/c8/ca`, `0x70f94/15`, …) and `DSP load`
   (`ctefx.bin`, `0x40004=1`; shared).
8. **PMR1**: `0x18b030` read/write clear bits 3+4;
   `chipio_set_control_param(4, 0x3ff)` (§6). The capture reads PMR1 after the
   parameter block; the write time is **[D]**.
9. **GPIO setup**: `0x717=0x07`, `0x716=0x07`, `0x715=0x04`,
   `0x715=0x06` (§3.3).
10. **Pin defaults**: NID `0x11=0x40`; `0x0b/0x0c/0x0e/0x12/0x13=0` (§3.4).
11. **Stream/route**: `0x18a020=0x43`; stream `0x14` src `0x48` dst `0x91`,
    rates 96, 2ch, on; stream `0x0c` 6ch + streams `0x0c/0x03/0x04` on;
    apply the 4-word `0x14` table and the 12-word `0x0c` table; `0x19042c=1`
    (§7).
12. **Defaults**: `0x37/08=1`, `0x37/10=1`, `0x96/3c=0`, `0x31/00=2`,
    WUH 48k, `0x32/00=2`, mic `0x18b098/9c=0x0c/0x0c`, effects, speaker
    tuning `{198,198,0,0,0,0}` µs.
13. **Output switch**: DAC2PORT `0x18`/`0x12` + GPIO 7/4/1 as §5.3.

### 13.3 Remaining unknowns

| # | Unknown | Why |
|---|---|---|
| 1 | Exact placement/order of the 37-entry table vs chip init | Not in the CORB captures |
| 2 | Meaning of `0x7a1/0x7a2/0x7a3`, `0x78c/0x78b`, `0x503/0x522/0x523`, `0x218/0x73e` | Not in `ca0132_regs.h` or CA617 |
| 3 | Z GPIO path for pins 0/1/5: NID-1 verbs vs BAR2 `0x320` | INF path=0, but in-tree sometimes uses BAR2 |
| 4 | Pin 1: 192KSR vs per-output toggle | INF name vs in-tree output table |
| 5 | Z FP_Detect pin 2 polarity and which jack | No Z capture |
| 6 | Z ext-DAC reset pin 5 timing, anti-pop pin 0, HPAMP pin 4 level | No Z capture |
| 7 | Z PMR1 write value (bits 3/4) | Only static decode; capture reads but does not write |
| 8 | Z PLL byte built from absent `Asi*Pin` keys | Windows code path known, values not |
| 9 | Physical optical out: `0x0c` or `0x0d` | INF configures both; no loopback |
| 10 | Whether ctHda falls back to the global `PinConfig` key for `0027` and for `0x0c/0x0d/0x0e/0x13` | Reader builds `PinConfig\<SSID>\Config_<NID>`; fallback not proven |
| 11 | Z Direct DAC2PORT value (if any) | In-tree table has only speakers/headphones |
| 12 | Whether the 37-entry table is also needed on ZxR | ZxR table exists but not captured; likely yes |
| 13 | Z 5.1 pin/relay details | No Z capture; only pin configs |

---

## 14. Exact deltas a Z bring-up must apply vs the ZxR captured path

| # | 03 ZxR captured / current driver | Z / Zx / Z SE must use |
|---:|---|---|
| 1 | No per-board `ctHDb` table; only `zxr_init_verbs` (0x70d/0x70e/0x707) | Add the **37-entry Zx table** (§2) |
| 2 | BAR2 `0x01c=0x00880480`, `0xc0c=0x80`, `0x40c=0`, `0xc08=1` | `0x01c=0x00820680`, `0xc0c=0x83`, `0x40c=0`, `0xc08=0xc1` (§3.1) |
| 3 | No `0x793/0x794/0x790` | Send `0x793=0`, `0x794=0x53`, `0x790=0` (Windows capture) or `0x23` (mainline); pick from a Z trace |
| 4 | No `0x18b008` pulse | `read`, `0xf8`, `0xf0` (§6) |
| 5 | PMR1 sets bit 4 (PDSNS) | Clear **bits 3 and 4** (SNSP=0, PDSNS absent) (§6) |
| 6 | Pin table is ZxR: `0x0b=0x01047110`, `0x0c=0x414510f0`, `0x0e=0x41c520f0`, `0x0f=0x0122711f`, `0x10=0x01017111`, `0x11=0x01017114`, `0x12=0x01a271f0` | Z: `0x01017010`, `0x014510f0`, `0x01c520f0`, `0x0221701f`, `0x01017012`, `0x01017011`, `0x01a170f0`; `0027` uses the global block (§4) |
| 7 | GPIO BAR2 pins 0/1/2/3/4/5, 600 Ω, surround mute, HP mute 5 | Z: standard pins 0/1/5 + vendor pins 2/4/7; no 600 Ω, no surround mute, HPAMP pin 4 (§5) |
| 8 | Output: DAC2PORT 0x24/0x21; pins 2/3/5 = `1,1,0` / `0,1,1` | Z: DAC2PORT **0x18/0x12**; pins 7/4/1 = `0,1,1` / `1,1,0` (§5.3) |
| 9 | Processed route `dsp[]` 8 words `40/41/50/51/42/43/52/53` | Z 12 words `E0/E1/E4/E5/E2/E3/E8/E9/EC/ED/EA/EB` (§7) |
| 10 | `0x18b098/9c = 0x0c/0xcc` | Z: `0x0c/0x0c` (§11) |
| 11 | Clock block treated as ZxR-only | Windows runs it on Z too; keep `0x189000/4/8/c=0x1f100`, `0x725=0x82`, ASI=3, `0x18902c=0/3`; PLL byte may differ (§8) |
| 12 | 220 µs C/Sub/Rear | 198 µs FL/FR, 0 elsewhere (§10.1) |
| 13 | 600 Ω `ACM 600 Ohm Gain` exposed | Z has no `HPLoad_SelPin`; remove/disable |
| 14 | DBpro PCMs + 248 CAD-2 table | Z has no codec 2; no DBpro, no 248 table |
| 15 | Main-codec optical not used | Z uses `0x0c/0x0d/0x0e`; add `0x78c=2`/`0x78b=4` and the optical PCM path (§9) |
| 16 | `0x189004/0x189008` never written | Write all four `0x1890xx` values (gap on every board) |
| 17 | `0x708` before `DSP_INIT` missing | Add `0x11670880` before `0x11670300` (family gap) |

The current driver's `zxr_identify()` (`cards/z/zxr/zxr_core.c:209-224`)
still rejects every non-`11020033` codec, so none of the above can run until
the identity gate is widened.

---

## 15. Corrections to the earlier workstream documents

1. **[03](03-hda-verbs.md) §7.2/§8 and [04b](04b-z-pinmaps.md) §6.3:** the
   `0x1890xx`/`0x725`/ASI block is **not ZxR-only in Windows**. `ctHda.sys`
   `0x9e88` (common) calls `0x11600` at RVA `0xa304`; `0x11600` writes the
   four `0x1890xx` values unconditionally and reads the `Asi*Pin` keys only
   to build one PLL byte. Mainline restricts the analogous sequence to
   `QUIRK_ZXR`, which is where the earlier "ZxR-only" label came from.
2. **[03](03-hda-verbs.md) §7.3/§8:** the −1 dB `LineOutEx*_MaxVolume` clamp
   has **no consumer** in either package; it is not a missing verb. Do not
   implement a clamp without a trace.
3. **[03](03-hda-verbs.md) §7.2:** the 198 µs value is a user-mode
   `CalibDelay\FrontLR` key, not a DSP verb; the kernel never reads it. Only
   `CtHdaC64.DLL`/`CtHdaCtl.DLL` do.
4. **[03](03-hda-verbs.md) §2:** the per-board init table was missing from
   the analysis because it lives in `ctHDb.sys`, not `ctHda.sys`; it is also
   absent from every CORB capture.
5. **[03](03-hda-verbs.md) §7.3:** the Z/Zx `0x0e` pin is `0x01c520f0`, not
   the in-tree `0x01c510f0`; `0x11` is `0x01017011`, not `0x01017014`.
6. **04b's "ZxR-only 0x189000/0x18900c"** row is correct for mainline but
   should be marked "Windows common" for parity.

---

## 16. Reproducible extraction commands

```sh
# 2014 / 0074 / 0075 identity
grep -n 'DriverVer' ctHda.inf; grep -n '^Ver=' ctHda.ini

# Z-family blocks
grep -n '1102002[3-8]' ctHda.inf
grep -n 'PMR1_SNSP\|PMR1_PDSNS\|AltDACMapping\|LineOutEx[2-5]_MaxVolume' ctHda.inf

# Per-board type tables (RVA -> file offset: .data RVA-0x6000+raw)
python3 - <<'PY'
import pefile,struct
p='.../AMD64/ctHDb.sys'; pe=pefile.PE(p); base=pe.OPTIONAL_HEADER.ImageBase
def rd(rva,n): return pe.__data__[pe.get_offset_from_rva(rva):pe.get_offset_from_rva(rva)+n]
for name,rva,count in [('Recon3D',0x6310,21),('Zx',0x6370,37),('ZxR',0x6410,20)]:
    print(name,hex(rva),hex(pe.get_offset_from_rva(rva)))
    for v in struct.unpack('<%dI'%count,rd(rva,count*4)):
        print(' %08x cad%d nid%02x verb%03x pay%02x'%(v,(v>>28)&15,(v>>20)&255,(v>>8)&0xfff,v&255))
PY

# Z route table / alt function / PMR1 (capstone over HDA14)
# function RVA 0x12864 -> VA 0x22864, file 0x11c64
# PMR1/0x18b008 RVA 0x9e88 -> VA 0x19e88, file 0x9288
# clock function RVA 0x11600 -> VA 0x21600, file 0x10a00
```
