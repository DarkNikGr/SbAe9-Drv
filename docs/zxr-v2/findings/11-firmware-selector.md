# 11 — Firmware selector: which FLS images and overlays the Windows ZxR driver loads

Role: wave-3 agent F. Read-only static analysis of the four `ctHda.sys` builds;
no hardware was touched, no driver was installed or reloaded, and no default
was changed. Helper scripts and extracted blobs live outside the repo under
`/home/darknik/work/zxr-v2-win/extract/agentF/`. The only repo write is this
file.

Sources (hashes verified in this session):

| build | size | sha256 |
|---|---:|---|
| 2014 CD, x64 (`cd/.../AMD64/ctHda.sys`) | 1,065,728 | `ecb66a61e5ad85f63677139dc0563ab80451f8386f11807be032e35666078db6` |
| 2020 package, x64 (`release/.../AMD64/ctHda.sys`) | 1,081,168 | `6171afae64edf4af1a526820439f4dc17414fbdb53b1d8c3543baade77b99c4a` |
| 2014 CD, x86 (`cd/.../I386/ctHda.sys`) | 1,028,864 | `62e5126a25440f2e5847e249ed0d230cf49be3607e19021ccbf8a8517948af59` |
| 2020 package, x86 (`release/.../I386/ctHda.sys`) | 1,043,792 | `1152a8812f7d93d341af325963f5cc6673d1c94d9ba1d8bc58e4fbd18a4dd4d9` |

Read first: `04-firmware.md`, `01-package.md`, `03-kernel-pe.md`. This file
corrects one load-bearing hypothesis in 04 (§3.3) and settles the load path.

---

## 0. One-line conclusion

**The Windows ZxR driver always loads row 0 = the 655,436-byte image
`90ba1de2…7287e86` (byte-identical to the AE-9 image and to
`/lib/firmware/ctefx-desktop.bin`), then, with the stock
`DriverSettings\Context = 0`, row 1 = the 432-byte overlay `ecc0740b…`
(byte-identical to the AE-9 overlay and to
`/lib/firmware/ctefx-ae9-overlay.bin`). It never loads the Linux
`ctefx.bin` (`dcf71cab…`) and never sends the 392- or 352-byte overlays on
the default path. No board ID or `CodecType` string selects the row.**

The overlay transfer uses the MASTERCONTROL `0x0c` 3→4→5 state machine and
`0x0b = row`, plus a DSP DMA channel allocate/free via `0x0a`. It does **not**
send the AE-9 arm requests `0x3a/0x3b` and does **not** poll the AE-9 health
word at `0x3f3b4`.

---

## 1. Method and address conventions

* PE parsing and section mapping: `pe.py`; `.pdata` function boundaries:
  `pdata.py`; disassembly: `objdump -d` and capstone (`xref.py`).
* FLS records are `struct dsp_image_seg` (`MXFL` = `0x4c46584d`, then
  `{magic, chip_addr, count, data[count]}`, terminator `count = 0`), the same
  format used by `extract_firmware.py` / `extract_overlay.py`.
* VAs below are image VAs (`ImageBase = 0x10000`, so `VA = RVA + 0x10000`).
  File offsets are raw file offsets. `0x109150` and `0x10a440` are VAs; their
  RVAs are `0xf9150` / `0xfa440`.
* All four drivers have `ImageBase = 0x10000`; the x86 builds are PE32 with
  4-byte pointers, the x64 builds PE32+ with 8-byte pointers.

Reproduce with `analyze.sh` (Appendix A). It prints the matrix, the resolved
images and hashes, the code references, the `Context`/`DspImage`/`LoadImage`
references and the `0x3a/0x3b` scan.

---

## 2. The selector matrix

Each top-level FLS image has one pointer slot. The slots form an **8-row ×
9-column pointer matrix** in `.data`. Rows 0–5 are populated (only columns
0–2), rows 6–7 are NULL, and columns 3–8 are NULL in every populated row.

| build | table VA | table RVA | file offset | pointer size | index math |
|---|---:|---:|---:|---:|---|
| 2014 x64 | `0x109150` | `0xf9150` | `0xf7550` | 8 | `lea (%rdi,%rdi,8)` → `[table + row*9*8]` |
| 2020 x64 | `0x10a440` | `0xfa440` | `0xf8840` | 8 | same |
| 2014 x86 | `0xf59c8` | `0xe59c8` | `0xe39c8` | 4 | `imul $9` → `[table + row*9*4]` |
| 2020 x86 | `0xf6a18` | `0xe6a18` | `0xe4818` | 4 | same |

### 2.1 Instruction windows (2014 x64, loader `0x2575c`)

```asm
; pick [row][0]
257b3  lea    (%rdi,%rdi,8),%rax        ; rax = row*9
257b7  mov    %rdi,%r12
257ba  lea    0xe398f(%rip),%rcx        # 0x109150  (global matrix)
257c1  mov    0x18(%rbx,%rax,8),%rdx    ; per-instance override [ctx+0x18+idx*8]
257c6  test   %rdx,%rdx
257c9  jne    257cf
257cb  mov    (%rcx,%rax,8),%rdx        ; global [row*9 + 0]
...
; columns 1..8
258ba  cmp    $0x9,%rdi                 ; col < 9
258be  ja     259ac
258c4  lea    (%r12,%r12,8),%rcx        ; row*9
258c8  lea    (%rcx,%rdi,1),%rax        ; row*9 + col
258cc  mov    0x18(%rbx,%rax,8),%rsi    ; override
258da  lea    0xe386f(%rip),%rcx        # 0x109150
258e1  mov    (%rcx,%rax,8),%rsi        ; global
```

The 2020 x64 loader (`0x25fd4`) is instruction-for-instruction the same; only
the displacement and the table VA change (`0x26032: lea 0xe4407(%rip),%rcx
# 0x10a440`, `0x26152` for the column loop). The function sizes are identical:
2014 `0x1575c–0x159c6` = 618 bytes; 2020 `0x15fd4–0x1623e` = 618 bytes.

The x86 accessor (2014 `0x21998`, 2020 `0x21e80`) is the same logic:

```asm
; 2020 x86, 0x21e80
21e85  mov    0x8(%ebp),%eax
21e88  cmp    $0x7,%eax                ; row <= 7
21e8b  ja     invalid
21e8d  mov    0xc(%ebp),%edx
21e90  cmp    $0x9,%edx                ; col <= 9
21e93  ja     invalid
21e95  imul   $0x9,%eax,%eax
21e98  add    %edx,%eax                ; index = row*9 + col
21e9a  mov    0x10(%ecx,%eax,4),%ecx   ; per-instance override
...
21ea7  mov    0xf6a18(,%eax,4),%eax    ; global matrix
```

There is a **per-instance override array** at `ctx+0x18` (x64) / `ctx+0x10`
(x86). It is read before the global matrix. No writer for it was found in
these four builds, so on a stock install the global matrix is authoritative.
This is a caveat, not a finding.

### 2.2 Row contents (2020 x64 pointer VAs; 2014/2020 x86 in Appendix C)

| row | col0 | col1 | col2 |
|---:|---|---|---|
| 0 | img1 `0x32520` 655,436 `90ba1de2…` | – | – |
| 1 | img2 `0xd2570` 432 `ecc0740b…` | – | – |
| 2 | img3 `0xd2720` 30,684 `1537faa2…` | img4 `0xd9f00` 6,896 @`0x0` | img5 `0xdb9f0` 2,584 @`0x40000` |
| 3 | img6 `0xdc410` 392 `a03cd150…` | img7 `0xdc5a0` 60,024 @`0x0` | img8 `0xeb020` 16,024 @`0x40000` |
| 4 | img9 `0xeeec0` 352 `947203ff…` | – | – |
| 5 | img10 `0xef020` 34,784 `dc4af47b…` | img11 `0xf7800` 1,048 @`0x0` | – |

All 11 images are byte-identical across the 2014/2020 and x64/x86 builds
(Appendix C). The main image is also byte-identical to
`/lib/firmware/ctefx-desktop.bin`; the 432-byte overlay is byte-identical to
`/lib/firmware/ctefx-ae9-overlay.bin`. No image matches the Linux
`ctefx.bin` (`dcf71cab…`).

---

## 3. Which row? `DriverSettings\Context`, not a board/`CodecType` enum

This is the part that corrects 04 §3.3. 04 read the three call sites of the
mapping function as a "codec-type dword read from the device config" and
hypothesised that the ZxR (`11020033`) uses row 5. That is not what the code
does.

### 3.1 The DSP-load path reads a DWORD `Context`, default 0

2014 x64, in the DSP image-load function (`0x125fc`):

```asm
1278d  lea    0x1a27c(%rip),%rdx        # 0x2ca10  "Context"
127a3  mov    %r14d,0x58(%rsp)          ; r14 = 0  -> default 0
127a8  call   0x2ada0                   ; read DriverSettings\Context (4 bytes)
...
127c3  mov    0x58(%rsp),%edx           ; edx = value that was read
127c7  mov    %r15d,%r8d                ; r15 = 1  (force)
127cd  call   0x1424c                   ; "set context / load row"
```

2020 x64 is the same (`0x12888` lea to `0x2d770` "Context"; `0x1289a` stores
`r12d` = 0 as the default; `0x128c3` calls `0x14448`). The surrounding
function is the one that also writes `DspImage\DspLoaded` and retries the load
three times, i.e. the real boot/resume DSP load, not a UI helper.

The 2014 x86 path is identical: `0x1431b` sets the `Context` default to 0,
`0x1432e` calls the registry read, `0x14349` calls `0x13964`; the 2020 x86
path is `0x147bf` (default 0), `0x147d2` (read), `0x147f3` (call `0x13e76`).

**`Context` is not written by either INF.** A case-insensitive grep of both
`ctHda.inf` files finds no `Context` value at all. The INF's `CodecType_…`
strings are a different mechanism (§3.4). Therefore the value is absent on a
stock install and the driver uses 0.

### 3.2 The 0/1/2 → 1/2/5 remap

2014 x64 `0x14364` (2020 x64 `0x14560`; the first 0x28 bytes of both functions
are byte-identical):

```asm
1438e  test   %edx,%edx
14392  je     143b9                 ; 0 -> row 1
14394  sub    $0x1,%eax
14397  je     143b2                 ; 1 -> row 2
14399  cmp    $0x1,%eax
1439c  je     143ab                 ; 2 -> row 5
1439e  test   $0xf0000000,%edx
143a4  je     14384                 ; otherwise E_INVALIDARG (0xc0000001)
143a6  movzwl %dx,%ebp              ; high nibble set -> row = edx & 0xffff
...
143ab  mov    $0x5,%ebp
143b2  mov    $0x2,%ebp
143b9  mov    $0x1,%ebp
143ee  mov    %ebp,%edx             ; pass the *row* to the loader
143f0  call   0x2575c
```

x86 builds are the same bytes (2014 `0x12426`, 2020 `0x1254a`; first 0x20
bytes identical):

```asm
12430  mov    %edx,%ecx
12432  sub    %eax,%ecx
12434  je     ... -> 1
12436  dec    %ecx
12437  je     ... -> 2
12439  dec    %ecx
1243a  je     ... -> 5
1243c  test   $0xf0000000,%edx
12442  je     invalid
12447  and    $0xffff,%edx
```

So the values accepted from user mode are only **0, 1, 2**, or a raw row
number encoded in the low 16 bits with a non-zero high nibble. 3 and 4 are
not reachable by the named contexts.

### 3.3 The `LoadImage` gate and the `Context` write-back

`0x1424c` (2020 x64 `0x14448`) first checks the `DspImage\LoadImage` DWORD
(default 1 if absent) and only then calls the remap/load function:

```asm
1427f  lea    0x1872a(%rip),%rdx        # 0x2c9b0  "LoadImage"
14286  lea    0x18703(%rip),%rcx        # 0x2c990  "DspImage"
14291  movl   $0x1,0x50(%rsp)           ; default 1
1429e  call   0x2ada0                   ; read DspImage\LoadImage
142a3  cmpl   $0x0,0x50(%rsp)
142a8  jne    142b5                    ; != 0 -> load the row
; == 0 -> only record the context and return (no row load)
142b5  mov    %ebx,%edx
142ba  mov    %rdi,%rcx
142bd  call   0x14364                  ; remap + load
```

After a successful load the remap function writes the low 16 bits of the
context back to `DriverSettings\Context`:

```asm
14413  lea    0x2dc(%rsi),%rdx
1441d  mov    $0x4,%r8d
14423  mov    %ecx,(%rdx)              ; ctx+0x2dc = (u16)context
14433  lea    0x185d6(%rip),%rdx        # 0x2ca10  "Context"
...
14444  call   0x2aed8                  ; write DriverSettings\Context
```

So a fresh install converges to `Context = 0`, and every later cold boot
reads 0 again and loads row 1.

Note: the same `DspImage\LoadImage` value is also read earlier in the DSP-load
function (`0x12684` 2014 / `0x12823` 2020) with default 1; if it is 0 the
driver skips the whole DSP load and writes `DspLoaded = 0`. On a stock install
the value is absent, so the load runs. This is a user-mode "DSP off" switch,
not a board selector.

### 3.4 Why `CodecType_11020033 = "ZxR"` is not this enum

`ctHda.inf` writes `CodecConfig\CodecType_11020033 = "ZxR"` for `ctHDb.sys`
(the HDA bus filter). `03-kernel-pe.md` §5.1 shows `ctHDb!0x24b0` scanning a
three-entry descriptor array (`Recon3D`, `Zx`, `ZxR`) and replaying the
matching **HDA verb table** (20 dwords for ZxR at file `0x4210`). That is the
codec/verb axis.

`ctHda.sys` itself contains **no** `ZxR`, `Recon3D`, `CodecType` or
`11020033` string in any of the four builds (byte scan, both ASCII and
UTF-16). It cannot key the FLS row on the board. The FLS row is keyed only on
the user-mode `Context` index.

**Consequence:** the "row 5 = ZxR" hypothesis in 04 §3.3 is not supported.
The ZxR's default row is **1**, and the board identity does not select a row
at all.

Row/board summary:

| board (INF subsys) | INF `CodecType_…` | consumed by | ctHda FLS row on a stock install |
|---|---|---|---|
| ZxR `11020033` | `"ZxR"` | `ctHDb!0x24b0` HDA verb table | board not consulted; `Context=0` → **row 1** |
| Z / Zx `11020023/24/25/27` | `"Zx"` | `ctHDb!0x24b0` HDA verb table | same shared binary; `Context=0` → row 1 |
| Recon3D `11020013–18` | `"Recon3D"` | `ctHDb!0x24b0` HDA verb table | same shared binary; `Context=0` → row 1 |

All boards bind the same `ctHda.sys`; only user mode can move `Context` to 1
or 2 (rows 2/5). The board-specific data is the `ctHDb` verb table and the
`ctHda.inf` `CodecConfig`/`PinConfig` registry block, not the FLS row.

### 3.5 What the user-mode can do

The `\GPDHDA` IOCTL `0x77774000` settings blob has two handlers that reach
the same remap function:

* id `0x20` (`0x13781`): "activate context" — compares the low 16 bits of
  `input[0]` with `ctx+0x2dc`, and if different, loads the row.
* id `0x22` (`0x136a7`): "load row" — `edx = input[0]`, then `call 0x14364`.

`CtHdaC64.DLL` is the only consumer (one `DeviceIoControl` site,
`0x77774000`; see `05-usermode.md` §3). The ISoundCore contexts are
`eContext_Standard = 1`, `Entertainment = 2`, `Karaoke = 4`, `THX2 = 8`
(`Interop.CtSndCr` metadata). Because the driver rejects 4 and 8, the
user-mode must translate the flags to 0/1/2; the AE-9 evidence (the AE-9
Windows driver loads the same 432-byte row-1 overlay, and the AE-9 Linux
capture reproduces the row-1 handshake) shows that Standard maps to **0**,
not 1. A Windows trace or `reg query` of `DriverSettings\Context` is still the
only way to observe what the ZxR panel actually persists (see §7).

---

## 4. What is loaded, in what order

### 4.1 Boot sequence

1. On x64, the miniport DSP load (`0x10e8dc` 2014 / `0x10f8dc` 2020) calls
   the row-0 wrapper (`0x259cc` / `0x26244`) at `0x10ea88` / `0x10fa88`. The
   wrapper calls the loader with `edx = 0`, i.e. **row 0 only**. The loader
   uploads img1 and returns (`test edi,edi; je end`), so there is no `0x0c`
   state machine for the main image. (The x86 build has the same row helper
   at `0x1058ea` / `0x1068f2`; its PAGE caller was not traced to the same
   instruction-level precision, but the x86 selector/`Context` path is proven
   in §3 and the image set is identical.)
2. The same DSP-load function reads `DriverSettings\Context` (default 0) and
   calls `0x1424c` / `0x14448`.
3. With `Context = 0` the remap yields row 1. The loader:
   * sends MASTERCONTROL `0x0c = 3`, waits for `0x0c == 3` (2 s timeout);
   * uploads the 432-byte image: segment `0xb7b10` (78 words) first, then
     segment `0x3f3a0` (21 words);
   * sends MASTERCONTROL `0x0b = 1` (the row index);
   * sends `0x0c = 4`, waits for 4;
   * loops columns 1..8 (all NULL for row 1) and skips them;
   * sends `0x0c = 5`, waits for 5.
4. Every `dspxfr_image` call (main and overlay) goes through the transfer
   engine (`0x259ec` 2014 / `0x26264` 2020), which allocates a DSP DMA
   channel with `GET MASTERCONTROL 0x0a` and frees it with `SET 0x0a =
   channel` at the end. It is the same engine for both images.

The main image is therefore uploaded first, then the 432-byte patch is
applied. The patch is **not** in the main image: at `0xb7b10` the main image
and overlay share 0 of 78 words, and `0x3f3a0` is not covered by any main
segment at all. `img2` also writes the AE-9 check word `0x04000086` at
`0x3f3b4`.

### 4.2 `90ba1de2` vs `dcf71cab`

The Windows main image is `90ba1de2…`; the installed Linux firmware
`/lib/firmware/ctefx.bin` is `dcf71cab…`. Same size and segment layout, but
30.4 % of bytes differ. Per segment (recomputed with `compare_main.py`):

| segment | Windows `90ba1de2` | Linux `dcf71cab` | equal words |
|---|---|---:|---:|
| `0xffffff01` | 12 | 12 | 12/12 (100 %) |
| `0x80020` | 65,528 | 65,528 | 9,117/65,528 (13.9 %) |
| `0x0` | 61,440 | 61,440 | 57,641/61,440 (93.8 %) |
| `0x40000` | 36,864 | 36,864 | 36,848/36,864 (99.96 %) |

**The Windows ZxR driver never loads `dcf71cab`.** `ctefx.bin` is a
linux-firmware build; it is not embedded in any of the four drivers.

### 4.3 The 392- and 352-byte overlays are dead on the default path

Row 3 contains img6 (392) and row 4 contains img9 (352). Neither is reachable
via `Context` 0/1/2. No caller in any of the four builds passes 3 or 4 as a
context, and the user-mode's named contexts map to 0/1/2. They would only be
sent if user mode deliberately used the raw-row encoding
(`Context = 0x…0003` / `0x…0004`). **They are not part of the ZxR's default
payload.**

`Context = 1` sends the 30,684-byte row 2 (img3 + img4 + img5);
`Context = 2` sends the 34,784-byte row 5 (img10 + img11). Those are the only
non-default rows with a named context.

---

## 5. MASTERCONTROL / handshake: what the ZxR does and does not do

### 5.1 It does run the `0x0c` state machine

`0x251d0` is a MASTERCONTROL send (module `0x80`, request `0x0c`):

```asm
251f2  mov    $0x80,%edx              ; module = MASTERCONTROL
251f7  lea    0xc(%r9),%r8d           ; request = 0x0c
251fb  mov    %rax,0x20(%rsp)         ; &value
25200  call   0x24d28                 ; SCP send
```

`0x255b8` polls `GET 0x0c` until it equals the requested state; the message
header is built inline with byte2 = `0x19` = `(0x0c << 1) | GET`:

```asm
25621  movb   $0x80,0x10b4c0         ; module 0x80
25628  mov    0x10b4c0,%r8d
25640  or     $0x190000,%r8d         ; (0x0c << 1) | GET
256ee  cmp    %esi,0x30(%rsp)        ; wait until reply == state
```

The `0x0b = row` write is in the loader (value = the row index, size 4):

```asm
25858  mov    %edi,0x78(%rsp)         ; edi = row (1)
2585c  mov    $0x4,%edi               ; size 4
25869  lea    0x7c(%rdi),%edx         ; module = 0x80
2586c  lea    0x7(%rdi),%r8d          ; request = 0x0b
2587c  call   0x24d28                 ; SET MASTERCONTROL 0x0b = row
```

The 2020 x64 loader is the same window at `0x260d0–0x260f4` (call target
`0x255a0`).

### 5.2 It allocates/frees a DSP DMA channel (`0x0a`)

The transfer engine's inline message for the channel allocation is `GET 0x0a`
(byte2 = `0x15` = `(0x0a << 1) | GET`):

```asm
25ba1  movb   $0x80,0x10b4c0
25bc0  or     $0x150000,%r8d         ; (0x0a << 1) | GET
```

At the end it frees the channel with `SET MASTERCONTROL 0x0a = channel`
(2014 `0x26116`, 2020 `0x26991`):

```asm
260e5  xor    %r9d,%r9d              ; op = SET
260f5  lea    0xa(%r9),%r8d           ; request = 0x0a
260f9  mov    $0x80,%edx              ; module = MASTERCONTROL
26109  mov    %r12d,0xa0(%rsp)        ; value = channel
26116  call   0x24d28
```

### 5.3 It does **not** send `0x3a`/`0x3b` and does **not** poll `0x3f3b4`

A scan of `.text` in all four builds finds **no** occurrence of the SCP
header constants for `0x3a`/`0x3b` (`0x750000`, `0x770000`, `0x740000`,
`0x760000`), and **no** occurrence of the address `0x3f3b4`:

| constant | 2014 x64 | 2020 x64 | 2014 x86 | 2020 x86 |
|---|---|---|---|---|
| `GET 0x3a` (`0x750000`) | – | – | – | – |
| `SET 0x3a` (`0x740000`) | – | – | – | – |
| `GET 0x3b` (`0x770000`) | – | – | – | – |
| `SET 0x3b` (`0x760000`) | – | – | – | – |
| `0x3f3b4` | – | – | – | – |
| `GET 0x0a` (`0x150000`) | `0x25bc3` | `0x2643b` | `0x213ee` | `0x218d6` |
| `GET 0x0c` (`0x190000`) | `0x25643` etc. | `0x25ebb` etc. | `0x2165e` etc. | `0x21b46` etc. |

The only `0x24d28` call sites are the `0x0c` setter, the `0x0b` setter and
the final `0x0a` free; `0x3a/0x3b` are never sent. There is also no final
`0x0c = 0` (the loader ends at 5).

**So the ZxR runs the MASTERCONTROL `0x0c`/`0x0b` core handshake, but not
the AE-9-specific DMA-arm extension (`0x3a/0x3b`) and not the AE-9 overlay
health check.** Reusing `creative_dsp_boot_handshake()` unchanged for a ZxR
test would send three verbs and poll one address that Windows does not.

---

## 6. Consistency: x64/x86 and 2014/2020

| item | x64 2014 | x64 2020 | x86 2014 | x86 2020 |
|---|---|---|---|---|
| matrix | `0x109150` | `0x10a440` | `0xf59c8` | `0xf6a18` |
| row accessor | (inline) | (inline) | `0x21998` | `0x21e80` |
| row loader | `0x1575c` (618 B) | `0x15fd4` (618 B) | `0x225de` | `0x22ace` |
| remap enum | `0x14364` (252 B) | `0x14560` (252 B) | `0x12426` | `0x1254a` |
| set-context / `LoadImage` | `0x1424c` (148 B) | `0x14448` (148 B) | `0x13964` | `0x13e76` |
| row helper | `0x259cc` (row 0) | `0x26244` (row 0) | `0x1058ea` (flag=1) | `0x1068f2` (flag=1) |
| transfer engine | `0x259ec` (1951 B) | `0x26264` (1954 B) | (same shape) | (same shape) |
| `Context` read (default 0) | `0x1278d/0x127a3` | `0x12888/0x1289a` | `0x1431b/0x1432e` | `0x147bf/0x147d2` |

Evidence of identity:

* The first 0x28 bytes of the x64 remap function are byte-identical between
  2014 (`0x14364`) and 2020 (`0x14560`); the first 0x20 bytes of the x86
  remap are byte-identical between `0x12426` and `0x1254a`.
* The 2014/2020 x64 row-loader first 0x30 bytes are byte-identical; the x86
  row-loader first 0x30 bytes differ only in one rel32 call target, and the
  x86 set-context differs only in the `ctx+0x2a0` field offset and the string
  VAs.
* All 11 images have the same SHA-256 in all four builds (Appendix C).
* The matrix layout, row population and pointer order are identical; only
  the pointer values move with the image offsets.

The x64 row-0 wrapper is a dedicated function (`0x259cc` / `0x26244`) that
calls the loader with `edx = 0`. The x86 builds expose the flag=1 row-load
helper (`0x1058ea` / `0x1068f2`) used by the `Context` path; the x86 PAGE
caller that loads row 0 at boot was not traced to the same instruction-level
precision. That does not affect the selector result: the x86 matrix,
`Context` read and 0/1/2→1/2/5 remap are proven above, and the image set is
identical.

The only material change between 2014 and 2020 in this area is code
relocation/string offsets. The 2020 "fixes" did not change the selector or
the firmware.

---

## 7. Confidence and what is not proven

**Proven [E/D]:**

1. The main OS image is row 0 = `90ba1de2…` in all four builds. It is not
   `dcf71cab…`.
2. Row 1 = the 432-byte overlay `ecc0740b…` is the default overlay, loaded
   after the main image, with segments `0xb7b10` then `0x3f3a0`.
3. The row selector is `DriverSettings\Context` (default 0), not the board
   ID / `CodecType` string.
4. The enum maps 0→1, 1→2, 2→5; 392 (row 3) and 352 (row 4) are not on any
   named-context path.
5. The ZxR handshake is the `0x0c` 3/4/5 + `0x0b = row` core with a
   `0x0a` DMA-channel allocate/free; `0x3a/0x3b` and `0x3f3b4` are absent.

**Not proven without a Windows boot trace / live registry read [?:]**

1. The *persisted* value of `DriverSettings\Context` on a real ZxR install
   after the control panel has run. Static analysis proves the default is 0
   and that 0 persists after the first load; it cannot prove the panel never
   writes 1 or 2. (The AE-9 evidence points to Standard = 0 = row 1.)
2. The exact serialization of `ISoundCore.SetContext` into the `0x77774000`
   blob (flag vs index). The driver's rejection of 4/8 forces an index, but
   the flag→index mapping is inferred from AE-9 behaviour.
3. Whether the per-instance override array is ever populated (no writer
   found in these builds; a different driver build could).
4. Whether Windows re-runs the overlay load on every D3→D0 resume (the load
   function is a vtable callback, but the power-state schedule was not
   traced).

If any of these matter for a production decision, capture on a Windows ZxR:
`reg query "HKLM\SYSTEM\CurrentControlSet\Control\Class\{…}\<instance>" /s`
for `Context` / `DspImage\*`, and an SCP trace of the boot (`0x0c`, `0x0b`,
`0x0a`) to see whether a non-zero context is ever selected.

---

## 8. Risk-assessed plan for an opt-in Linux test

**Do not change the default firmware.** `ctefx.bin` (`dcf71cab…`) with the
current `0x40004` ready-marker path stays the default. The test below is a
separate, explicitly enabled path on one card.

### 8.1 What to test

Use the exact Windows pair:

* main: `90ba1de2e2d088c2a42bd111c970f8ee3d986a3057a83bf5b3b5f187c7287e86`
  (655,436 B) — already present as `/lib/firmware/ctefx-desktop.bin`;
* overlay: `ecc0740bde7ead2be16526edb9d6089ca6413c672679ceeb33b0f13b712dfe1c`
  (432 B) — already present as `/lib/firmware/ctefx-ae9-overlay.bin`.

For provenance, extract them from the user's own `ctHda.sys`
(`extract_for_test.py`, Appendix A) into
`/lib/firmware/ctefx-zxr-win.bin` and `/lib/firmware/ctefx-zxr-overlay.bin`,
then compare the hashes. Do not ship the blobs in the repo.

### 8.2 Module parameter and file names

A future patch would add something like:

```c
static bool zxr_win_fw;          /* default false */
module_param(zxr_win_fw, bool, 0444);
MODULE_PARM_DESC(zxr_win_fw, "ZxR: load the Windows ctHda.sys main image + 432-byte overlay (default: off)");
#define ZXR_WIN_MAIN    "ctefx-zxr-win.bin"      /* 655436, 90ba1de2 */
#define ZXR_WIN_OVERLAY "ctefx-zxr-overlay.bin"  /* 432, ecc0740b */
```

`zxr_win_fw=0` must keep the current `creative_zxr_load_firmware()` path
byte-for-byte. The opt-in path should reuse the FLS engine
(`dspxfr_image`) and add the ZxR-specific sequence below; it must *not* call
`creative_dsp_boot_handshake()` unchanged.

### 8.3 Expected sequence (from the Windows code)

1. `VENDOR_DSPIO_DSP_INIT` (as today), `0x40004 = 0`.
2. `dspxfr_image(main)` — img1 `90ba1de2`.
3. `SET MASTERCONTROL 0x0c = 3`, poll `GET 0x0c == 3` (2 s).
4. `dspxfr_image(overlay)` — segment `0xb7b10` (78 words), then `0x3f3a0`
   (21 words); the engine allocates/frees a DSP DMA channel with
   `GET/SET MASTERCONTROL 0x0a`.
5. `SET MASTERCONTROL 0x0b = 1` (row 1).
6. `SET 0x0c = 4`, poll 4; `SET 0x0c = 5`, poll 5.
7. No `0x3a/0x3b`; no `0x0c = 0`; no `0x3f3b4` gate.

### 8.4 Measurements

* `dmesg`: load/abort messages, `card_hung`, timeouts, SCP errors.
* ChipIO readback after step 6: `0xb7b10` (first 8 words should be
  `01008001 01c07e8c 01008001 01c08d1a …`) and `0x3f3a0` (first 6 words
  `00800082 00000000 00000000 00000000 00000000 04000086`).
* `0x3f3b4` readback is **informational** (Windows ZxR does not poll it); do
  not use it as a pass/fail gate.
* Audio: loopback/capture at 44.1/48/96/192 kHz, SBX/EQ/Scout toggles,
  headphone/speaker relay paths, suspend/resume, ten cold boots.
* Regression: compare against the current `ctefx.bin` run on the same card
  and the same captures.

### 8.5 Abort / rollback

Abort before any DMA if a playback stream is live; abort on any readback
mismatch, `card_hung`, or `0x0c` poll timeout. On abort, free the channel and
do not retry with a different row. Rollback is `rmmod` / unload the module
(the default `ctefx.bin` path is untouched) and, if the DSP is wedged, a
power cycle. Never free a buffer while the transfer stream still shows RUN
(the AE-9 code records this exact failure class).

### 8.6 Risk table

| step | risk | why | mitigation |
|---|---|---|---|
| load `90ba1de2` main | medium | different `0x80020` data section (13.9 % equal) | keep `ctefx.bin` fallback; A/B by capture |
| apply 432 overlay | medium-high | real code/jump-table patch; wrong row can arm DMA and silence the card | gate off by default; single card; no streams; readback; power-cycle recovery |
| `0x0c` 3/4/5 | medium | DSP state machine; timeout leaves a half-booted DSP | 2 s poll, abort, no retry loop |
| `0x0a` alloc/free | medium | DMA channel ownership | free on every error path; check RUN before free |
| reuse AE-9 `0x3a/0x3b` | **do not** | Windows ZxR never sends them | implement the ZxR sequence, not `creative_dsp_boot_handshake()` |

**Recommendation:** the main-image A/B (`90ba1de2` vs `dcf71cab`) is the
lower-risk half and can be tested first with the existing ready-marker path.
The overlay is the higher-value, higher-risk half and needs the opt-in
parameter, the ZxR-specific sequence, the readback checks and a power-cycle
recovery plan. Keep both off by default until a Windows trace or a controlled
single-card run confirms the persisted `Context` is 0.

---

## Appendix A — helper scripts (outside the repo)

`/home/darknik/work/zxr-v2-win/extract/agentF/`:

* `pe.py` — PE32/PE32+ reader, RVA↔file offset, image base.
* `dump_table.py <pe> <table_va>` — dump the 8×9 matrix, resolve each pointer
  to file offset/RVA/size/segments/SHA-256.
* `find_table.py <pe>` — locate the matrix generically (row0[0] and row1[0]
  nine pointers apart); works on x86 and x64.
* `pdata.py <pe> <va>...` — x64 `.pdata` function boundaries.
* `xref.py <pe> callers|datarefs <va>...` — capstone call/RIP-relative xrefs.
* `extract_imgs.py <pe> [outdir]` — dump all top-level FLS images with
  hashes/segments.
* `verify_overlay.py <pe> <img#>...` — compare an overlay's segments against
  the main image, print `0x3f3b4`.
* `compare_main.py <a.bin> <b.bin>` — per-segment word equality.
* `extract_for_test.py <ctHda.sys> <main.bin> <overlay.bin>` — self-contained
  extractor for the user's own driver; verifies the two known hashes.
* `imgs2014/`, `imgs2020/` — extracted blobs (not in git).

`analyze.sh` is the exact command sequence used for the tables above.

## Appendix B — key disassembly windows (2014 x64 unless noted)

```
; matrix + index math
257b3  lea    (%rdi,%rdi,8),%rax
257ba  lea    0xe398f(%rip),%rcx        # 0x109150
257c1  mov    0x18(%rbx,%rax,8),%rdx
257cb  mov    (%rcx,%rax,8),%rdx
258c4  lea    (%r12,%r12,8),%rcx
258c8  lea    (%rcx,%rdi,1),%rax
258da  lea    0xe386f(%rip),%rcx        # 0x109150
258e1  mov    (%rcx,%rax,8),%rsi

; remap 0/1/2 -> row 1/2/5
1438e  test   %edx,%edx
14392  je     143b9
14394  sub    $0x1,%eax
14397  je     143b2
14399  cmp    $0x1,%eax
1439c  je     143ab
1439e  test   $0xf0000000,%edx
143a4  je     14384
143a6  movzwl %dx,%ebp
143ab  mov    $0x5,%ebp
143b2  mov    $0x2,%ebp
143b9  mov    $0x1,%ebp
143f0  call   0x2575c

; Context read, default 0
1278d  lea    0x1a27c(%rip),%rdx        # 0x2ca10 "Context"
127a3  mov    %r14d,0x58(%rsp)
127a8  call   0x2ada0
127c3  mov    0x58(%rsp),%edx
127cd  call   0x1424c

; LoadImage gate
1427f  lea    0x1872a(%rip),%rdx        # 0x2c9b0 "LoadImage"
14286  lea    0x18703(%rip),%rcx        # 0x2c990 "DspImage"
14291  movl   $0x1,0x50(%rsp)
1429e  call   0x2ada0
142a3  cmpl   $0x0,0x50(%rsp)
142a8  jne    142b5

; MASTERCONTROL 0x0c SET and wait
251f2  mov    $0x80,%edx
251f7  lea    0xc(%r9),%r8d
25200  call   0x24d28
25621  movb   $0x80,0x10b4c0
25640  or     $0x190000,%r8d          ; (0x0c<<1)|GET

; MASTERCONTROL 0x0b = row
25858  mov    %edi,0x78(%rsp)
25869  lea    0x7c(%rdi),%edx          ; module 0x80
2586c  lea    0x7(%rdi),%r8d           ; req 0x0b
2587c  call   0x24d28

; DMA channel GET 0x0a / SET 0x0a
25bc0  or     $0x150000,%r8d          ; (0x0a<<1)|GET
260f5  lea    0xa(%r9),%r8d           ; req 0x0a
26116  call   0x24d28                 ; SET 0x0a = channel
```

2020 x64 equivalents: loader `0x25fd4` (`0x26032`/`0x26152` table refs,
`0x260d0–0x260f4` for `0x0b`), remap `0x14560`, set-context `0x14448`,
transfer engine `0x26264`, `Context` read `0x12888/0x1289a`.

## Appendix C — image hashes and pointer VAs

All 11 images, SHA-256 (same in all four builds):

```
img1  90ba1de2e2d088c2a42bd111c970f8ee3d986a3057a83bf5b3b5f187c7287e86  655436
img2  ecc0740bde7ead2be16526edb9d6089ca6413c672679ceeb33b0f13b712dfe1c  432
img3  1537faa212f929c24003c067fac288a2989b73db885c144d2a034cfd9cbf97f3  30684
img4  6d29ddb5b5f2c062204e7a9358b36b67a1aca626e1ea6fc08e844a224fa5391a  6896
img5  6de1f2074b3ca22d83b0b8ef91f930d71e29c53cb5ac574ec226b5888e9f7120  2584
img6  a03cd150835d1e104674644e87fa2a5450609b953b34a7e1ed0532d972cfae8a  392
img7  1d369f6135fcecae80f1f84d47702bbbc1f47d0fd3d274cdc79cda1d1cdc51af  60024
img8  529b03717f2ec4b0e737fa179926a36dd9f93849f04ccb945758e33c7eb44d9a  16024
img9  947203ff12ad75ccbd6a6d91b0d873af72f4d3a0016f5308b67d839fd1df041f  352
img10 dc4af47be51cee3b61fa014a9b5b0637bd5caf69b2222bbf4ccdc899cadbcd9a  34784
img11 47acee627b235e7eee2f93d4122c61d39a0909479cd1dc7fc7db078806c19958  1048
```

Pointer VAs per build (row 0/1 then rows 2/3/5):

| build | row0[0] | row1[0] | row2 cols 0/1/2 | row3 cols 0/1/2 | row4[0] | row5 cols 0/1 |
|---|---|---|---|---|---|---|
| 2014 x64 | `0x31260` | `0xd12b0` | `0xd1460`/`0xd8c40`/`0xda730` | `0xdb150`/`0xdb2e0`/`0xe9d60` | `0xedc00` | `0xedd60`/`0xf6540` |
| 2020 x64 | `0x32520` | `0xd2570` | `0xd2720`/`0xd9f00`/`0xdb9f0` | `0xdc410`/`0xdc5a0`/`0xeb020` | `0xeeec0` | `0xef020`/`0xf7800` |
| 2014 x86 | `0x2a8f0` | `0xca940` | `0xcaaf0`/`0xd22d0`/`0xd3dc0` | `0xd47d8`/`0xd4960`/`0xe33d8` | `0xe7270` | `0xe73d0`/`0xefbb0` |
| 2020 x86 | `0x2b900` | `0xcb950` | `0xcbb00`/`0xd32e0`/`0xd4dd0` | `0xd57e8`/`0xd5970`/`0xe43e8` | `0xe8280` | `0xe83e0`/`0xf0bc0` |
