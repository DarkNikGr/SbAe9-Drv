# 14 — Why the Windows ZxR firmware loads but plays silence: command diff and port plan

Role: wave-6 agent F. Read-only static analysis of the Windows ZxR package and
the Linux `zxr-v6-fwabi` tree; no driver change, no hardware, no module load.
Helper scripts and derived tables are outside the repo under
`/home/darknik/work/zxr-v2-win/extract/agentF6/`. The only repo write is this
file.

Read first: `04-firmware.md`, `07-streaming.md`, `11-firmware-selector.md`,
`13-dsp-command-map.md`, and `docs/ZXR-WINDOWS-FIRMWARE.md`.

Sources (hashes re-used from findings 11/13):

| Source | Size | SHA-256 |
| --- | ---: | --- |
| 2014 `AMD64/ctHda.sys` | 1,065,728 | `ecb66a61e5ad85f63677139dc0563ab80451f8386f11807be032e35666078db6` |
| 2014 `AMD64/CtHdaC64.DLL` | 601,600 | `cb93a99df92c24f3704e2fcfbe4c94b54730c41c7ebbc326fe90012ffccf2765` |
| 2020 `AMD64/ctHda.sys` | 1,081,168 | `6171afae64edf4af1a526820439f4dc17414fbdb53b1d8c3543baade77b99c4a` |

Address conventions: `ctHda.sys` ImageBase `0x10000`, so `RVA = VA - 0x10000`;
`CtHdaC64.DLL` ImageBase `0x400000`, so `RVA = VA - 0x400000`. File offsets are
raw file offsets. Confidence tags: **[E]** observed in the binary/disassembly,
**[D]** derived from the decode shown here, **[?]** needs a live trace/A/B.

---

## 0. One-line result

The Windows ZxR image `90ba1de2…` is the AE-9 image, and the Linux ZxR init
path was written for the different linux-firmware image `dcf71cab…`. The
explicit route commands match closely: the ZxR path uses stream `0x14` from
`0x48` to `0x91`, DSP stream `0x0c` with the same `0x40..0x53` destination
pattern, the same DAC2PORT, Direct route and clock values. What does **not**
match is the boot/stream ABI: Windows sends a **`0x18b008` hold release** and
three post-load defaults (`0x96/0x3c = 0`, `0x31/0 = 0x40000000`,
`0x32/0 = 0x40000000`); of the three, Linux sends only `0x32/0` at route init
(`0x31/0` is sent later, when What U Hear opens). The WUH RMS 0 observation
rules out an analog-output/GPIO mux fault: the DSP itself is not delivering
its processed output. The best
supported explanation is a **different DSP ABI/image state for the Windows
image**, not a different HDA stream tag or the explicit route table; a stuck
`0x96/0x3a` mute remains a cheap secondary check.

---

## 1. What Windows sends after the firmware handshake

The Windows ZxR driver is a normal SoundCore SCP client. `ctHda.sys` builds
messages with `module | 0x20<<8 | request<<17 | direction<<16 | nwords<<27`
(the same framing as Linux `zxr_scp()`), and `CtHdaC64.DLL` sends effect
parameters through `DeviceIoControl(0x77774000)` (findings 13 §1). The
routing/stream commands are not in the effect tables; they are hard-coded in
the kernel miniport. The following are the ones that matter for this failure.

### 1.1 Post-load DSP defaults (kernel DSP-load path)

`ctHda.sys`'s DSP-load function (the function that also handles the FLS
transfer and the `DspImage` registry path) calls the transfer helper at
`VA 0x12a8f`, then builds and sends three one-word SET messages before the
later registry/run steps:

| # | Command | Payload | Evidence | Confidence |
| ---: | --- | --- | --- | --- |
| 1 | `0x96/0x3c` SET | `0` (headroom 0) | `VA 0x12aae` (byte0 `0x96`, byte1 `0x20`, byte2 `0x78`, byte3 `0x08`), value `r14d = 0`; RVA `0x2aae`, file `0x1eae` | [E] |
| 2 | `0x31/0x00` SET | `0x40000000` (2.0 WUH source) | `VA 0x12b18`; byte0 `0x31`, byte2 `0`, byte3 `0x08`, value `0x40000000`; RVA `0x2b18` | [E] |
| 3 | `0x32/0x00` SET | `0x40000000` (2.0 speaker source) | `VA 0x12b49`; byte0 `0x32`; RVA `0x2b49` | [E] |

Headers: `0x08782096`, `0x08002031`, `0x08002032`. The same three values are
documented for the AE-9 image's Windows tail (`creative_ae9_seq.c:2067-2069`,
`:2085-2087`), where they are called "*setup_defaults*: headroom 0, What U
Hear source 2.0, speaker source 2.0". The ZxR kernel sends only these three
here; the mic/connection-point setup of the AE-9 tail is not in this window.

### 1.2 Default HDA patch

`ctHda.sys` `VA 0x20238` (RVA `0x10238`, file `0xf638`) replays 32 HDA verbs
from the table at `VA 0x109cf0` (RVA `0xf9cf0`, file `0xf80f0`) to node
`0x15` (`WIDGET_CHIP_CTRL`). The first two entries are

```
0x01570d49   0x70d = 0x49        ; 8051 address low = 0x49
0x01570c88   0x70c = 0x88        ; PLL/PMU write 0x88
```

which Linux performs as `zxr_pll(chip, 0x49, 0x88)` (`creative_zxr_seq.c:595`).
Entries 2..31 are byte-for-byte the first 30 entries of Linux
`zxr_init_verbs` (`creative_zxr_seq.c:116-132`). Linux has 13 more entries
(`0x539/0xce` … `0x6ff/0xc4`). This is a **match plus a superset**, not a
missing verb. Reproduce with `win_abi.py`.

### 1.3 DAC2PORT

There is **no SCP `0x96/0x0d`** message in either Windows binary. DAC2PORT is
ChipIO control parameter `0x0d`, set with the `0x710` one-verb form. The
Windows ZxR default patch sets it to `0x24` (speakers):

```
VA 0x19c22  mov r9d,1
VA 0x19c2b  mov r8b,0x24        ; value
VA 0x19c2e  lea edx,[r9+0xc]    ; id 0x0d
VA 0x19c32  call [rax+0x180]    ; VENDOR_CHIPIO_PARAM_SET
```

RVA `0x9c2e`, file `0x902e`. Linux uses the same id with `0x24` for speakers
and `0x21` for headphones (`creative_zxr_seq.c:1246`, `:1216`, `:1285`).
**Match [E].** The AE-9 uses `0xa1`/`0xa4` for the same parameter
(`creative_ae9_seq.h:72`), which is why the value must not be copied from the
AE-9 path.

### 1.4 Stream 7 / Direct route and clock

Windows programs the Direct reference stream and the RCA source converter
exactly as Linux does:

| Item | Windows evidence | Linux |
| --- | --- | --- |
| `STREAM_ID = 7`, `DEST_CONN = 0x91` | `VA 0x224da` calls `0x2396c(edx=7, r8d=0x91)`; RVA `0x124da` | `ZXR_DIRECT_REF_STREAM 0x07`, `ZXR_RCA_SRC_CP 0x91` (`creative_zxr_seq.c:1339,1342,1498-1499`) |
| connection point `0x91` rate | `VA 0x224c9` calls `0x23cbc(cp=0x91, rate)` | `zxr_rate(chip, 0x91, ...)` (`:1497`) |
| SRC control `0x18a020` | `VA 0x22506` / `0x22b63` write `0x43` (96 k), `0x83` (192 k), `0x03` (48 k) | `ZXR_SRC_CLOCK_96/192`, `zxr_write_src_clock` (`:1344-1345,1468-1477,1500`) |
| ASI control | `VA 0x21cbe`: param `0x17 = 3`; `VA 0x21c92`: verb `0x725 = 0x82`; `VA 0x21cf2..0x21d33`: `0x18902c = 0` then `3` | `zxr_set_clocks()` (`:224-240`) |

**Match [E] for the values; [D] for the register ordering.** This is why the
Direct path is not the first suspect.

### 1.5 Processed playback route — **matches** (important negative result)

`ctHda.sys` parses four board flags at `VA 0x220d4`:

| flag | offset | ZxR INF |
| --- | --- | --- |
| `UseAltDACMapping` | `[ctx+0xc]` | `0` (`ctHda.inf:851`) |
| `UseSPDIFDAC` | `[ctx+0x10]` | `1` (`:849`) |
| `UseI2SDAC` | `[ctx+0x14]` | `1` (`:850`) |
| `SPDIFDAC_Stereo192K` | `[ctx+0x18]` | absent → `0` (no `11020033` value in `ctHda.inf`) |

The dispatcher at `VA 0x2327c` (RVA `0x1327c`) does:

```
VA 0x23290  cmp [rcx+0x10],0       ; UseSPDIFDAC = 1
VA 0x23297  je  0x232ab
VA 0x23299  cmp [rcx+0x18],0       ; SPDIFDAC_Stereo192K = 0
VA 0x2329d  je  0x232a6            ; -> 0x22c10
VA 0x2329f  call 0x22ab0            ; S/PDIF DAC path (other INF value)
VA 0x232a6  call 0x22c10            ; I2S/processed path
VA 0x232ab  cmp [rbx+0xc],0         ; UseAltDACMapping = 0
VA 0x232af  je  0x232bb             ; ZxR: skip 0x22864
VA 0x232b6  call 0x22864            ; Z/Zx AltDACMapping path
```

For `11020033` (`UseSPDIFDAC=1`, `SPDIFDAC_Stereo192K=0`) the dispatcher
takes **`0x22c10`**; `UseAltDACMapping=0` then skips `0x22864`. That is the
branch that matches Linux:

```
VA 0x22c84  r13d = 0x0c                ; DSP output stream
VA 0x22c89  r8b  = 6
VA 0x22c8f  call 0x23a0c               ; STREAM_ID 0x0c, CHANNELS 6
VA 0x22c9d  call 0x23b34               ; STREAM_ID 0x0c, CONTROL 1 = on
VA 0x22ccb  write 0x18a020 = 0x43      ; RCA SRC clock 96 k
VA 0x22cea  dword [rsp+0x20] = 2
VA 0x22cf2  call 0x23a9c               ; STREAM_ID 0x14, SOURCE 0x48, DEST 0x91
VA 0x22d07  call 0x23cbc               ; conn point 0x48 = 96 k
VA 0x22d18  call 0x23cbc               ; conn point 0x91 = 96 k
VA 0x22d28  call 0x23a0c               ; STREAM_ID 0x14, CHANNELS 2
VA 0x22d35  call 0x23b34               ; STREAM_ID 0x14, CONTROL 1 = on
```

Its route-word walk (`VA 0x22d58..0x22f52`) produces the
`0x40/0x41/0x50/0x51/0x42/0x43/0x52/0x53` destination pattern that Linux
`zxr_processed_route()` hard-codes in `dsp[]`
(`creative_zxr_seq.c:1599-1602`). The `0x22864` `AltDACMapping` function
would produce `E2/E3/E0/E1/E4/E5` from the built-in default `[1,0,2,0xff]`,
or `E0/E1/E4/E5/E2/E3` from the INF's `0xff010200`, but it is the **Z/Zx**
path and is skipped on ZxR.

Note: `07-streaming.md` §3.3 cites `SPDIFDAC_Stereo192K=1` at INF 849, but
the 2014 and 2020 `ctHda.inf` line 849 for `11020033` is `UseSPDIFDAC`; no
`SPDIFDAC_Stereo192K` value exists for this board. The parser's default is 0.
If a future package ever sets it, the dispatcher would take `0x22ab0` (S/PDIF
branch) instead; the 2014/2020 INF does not. Confidence **[E]** for the code
and flags; **[D]** that the static Linux table matches the ZxR walk.

### 1.6 Stream-engine hold bit `0x18b008`

`ctHda.sys` reads/writes chip register `0x18b008` at playback transitions:

```
VA 0x1a085  read 0x18b008
            OR 0x08
            write
            AND ~0x08
            write                 ; set-then-clear pulse, bit 3
VA 0x1f637  read 0x18b008
            AND ~0x08
            write                 ; clear bit 3 at stop
```

RVA `0xa085` / `0xf637`, file `0x9485` / `0xea37`. The AE-9 notes call this
"a hold bit" and the AE-9 tail writes `0x18b008 = 0xf0` at every stream start
(`creative_ae9_seq.c:1296-1308`, `:2203-2205`; `creative_ae9_seq_run.c:450`).
`grep -rn 0x18b008 creative_zxr*.c` finds **nothing**: the ZxR Linux path never
writes this register.

### 1.7 Output mute and GPIO

`CtHdaC64.DLL` is the only writer of the output mute; the kernel never sends
it. The helper at `VA 0x422670` (RVA `0x22670`) sends one float:

| Command | Value | Evidence |
| --- | --- | --- |
| `0x96/0x3a` | `1.0` = mute | `VA 0x4242a3`; `xmm3` loaded from `0x416f6c` |
| `0x96/0x3a` | `0` = unmute | `VA 0x424940`; `xorps xmm3,xmm3` |

The wrapper is `VA 0x429190` (RVA `0x29190`). Linux uses the same values
(`creative_zxr_seq.c:721-745`, `:1226`).

The GPIO output-mux commands are the INF `CodecConfig\11020033` values
(analysed in `06-gpio-relay.md`); Linux matches them:

| Function | INF value (pin) | Linux |
| --- | --- | --- |
| Front amp mute | `0x02010002` (pin 2) | `zxr_gpio_command(0x102)` (`seq.c:1212`, `:1248`) |
| Surround amp mute | `0x02010003` (pin 3) | `0x103` (`seq.c:1213`, `:1247`) |
| HP amp mute | `0x02010005` (pin 5) | `0x105` (`seq.c:1215`, `:1245`) |
| HP load / 600 Ω | `0x00010001` (pin 1) | `ZXR_HP_GAIN_PIN 1` (`core.c:41`, `seq.c:1214`) |
| External DAC 192 k range | `0x00010004` (pin 4) | `0x104`/`0x004` (`seq.c:1501`) |

The register is `ZXR_GPIO_CTL 0x320` and echoes the command
(`core.c:351-362`). The ZxR Windows user-mode does **not** read the mute
back; the `0x96/0x3a` GET used by Linux (`creative_dsp_out_mute_get()`,
`creative_ae9_dsp.c:1365-1378`) is documented from the AE-9 driver (CtxHda),
not from this ZxR binary.

---

## 2. The Linux ZxR init/route sequence

For reference, the current sequence (`creative_zxr_seq.c` / `core.c`):

| Stage | Linux | Line |
| --- | --- | --- |
| DSP load | `DSP_INIT`, `0x40004 = 0`, `dspxfr_image`, run, poll `0x40004 == 1` | `creative_zxr_dsp.c:44-83` |
| Windows experiment | main `90ba1de2` + 432 overlay, `0x0c` 3/4/5, `0x0b=1`, `0x0a` alloc/free | `creative_zxr_dsp.c:183-268` |
| route init | mute `0x96/0x3a = 1.0`; mic1; rates `0x05/0x0e`; `0x80/0x01 = 0`; start streams `0x0c/0x03/0x04`; SRC clock `0x43`; GPIO `0x004`; processed route; `0x32/0 = 0x40000000`; `0x80/0x04 = 0`; monitor off; mic setup | `:1622-1659` |
| processed route | stream `0x14` → cp `0x48` → dest `0x91`, cp `0x91` 96 k, 2 ch, on; static `dac[]` / `dsp[]` remap | `:1453-1466`, `:1594-1610` |
| Direct route | stream `0x07` → cp `0x91`; cp `0x91` rate; SRC `0x18a020`; copy stream routes | `:1479-1505`, `:1560-1592` |
| bind playback | converter `0x02` format, `SET_CHANNEL_STREAMID = 1<<4` | `core.c:535-592` |
| output | DAC2PORT `0x0d = 0x21` / `0x24`; GPIO relays; `0x96/0x3a` unmute | `:1196-1335` |

The key point: Linux sends `0x32/0` (match), sends `0x96/0x3a` mute/unmute
(match), matches DAC2PORT and the Direct route, but **does not send
`0x96/0x3c`, does not send `0x31/0` at boot, does not touch `0x18b008`, and
uses hard-coded route destinations**.

---

## 3. Command diff table

Legend: MATCH = same command/value; DIFF = same command, different value;
MISSING = Windows sends, Linux does not; EXTRA = Linux sends, Windows does
not in this path.

| # | Area | Windows | Linux ZxR | Verdict | Conf. |
| ---: | --- | --- | --- | --- | --- |
| 1 | DSP headroom | `0x96/0x3c = 0` after main image (`ctHda 0x2aae`) | never | **MISSING** | [E] |
| 2 | WUH source | `0x31/0 = 0x40000000` after main image (`0x2b18`) | only in `creative_zxr_prepare_wuh()` (`seq.c:763`) | **MISSING at boot / timing** | [E] |
| 3 | Speaker source | `0x32/0 = 0x40000000` (`0x2b49`) | `seq.c:1648` | MATCH | [E] |
| 4 | Default HDA patch | 32 verbs at `0x109cf0`; entries 2..31 = Linux 1..30; first two = `0x70d/0x49`, `0x70c/0x88` | `zxr_init_verbs` (`seq.c:114-142`) + `zxr_pll(0x49,0x88)` (`:595`) | MATCH (Linux superset) | [E] |
| 5 | DAC2PORT | param `0x0d = 0x24` (`0x19c2e`) | `0x24` speakers / `0x21` headphones (`seq.c:1216,1246`) | MATCH | [E] |
| 6 | Processed stream 0x14 | source `0x48`, **dest `0x91`**, 2 ch, on (`0x22c84-0x22d35`) | source `0x48`, **dest `0x91`**, 2 ch, on (`seq.c:1594-1605`) | MATCH | [E]/[D] |
| 7 | DSP stream 0x0c routes | 6 ch on, dest pattern `0x40,0x41,0x50,0x51,0x42,0x43,0x52,0x53` (`0x22c84-0x22f52`) | same static pattern (`seq.c:1599-1608`) | MATCH | [E]/[D] |
| 8 | Direct stream 0x07 | `0x91`, cp `0x91`, SRC `0x43/0x83/0x03` | same (`seq.c:1497-1501,1560-1591`) | MATCH | [E] |
| 9 | Chip register `0x18b008` | bit 3 set/clear pulse at start, clear at stop (`0xa085`,`0xf637`) | never | **MISSING** | [E] |
| 10 | Output mute | `0x96/0x3a = 1.0/0` user-mode (`CtHdaC64 0x22698/0x24940`) | `1.0/0` (`seq.c:721-745,1226`) | MATCH | [E] |
| 11 | Mute readback | ZxR user-mode only writes; no GET | `creative_dsp_out_mute_get()` verifies (`seq.c:733`) | **POSSIBLE DIFF** | [?] |
| 12 | GPIO mux | `0x102/0x103/0x105`, `0x104/0x004` (INF) | same (`seq.c:1212-1248,1501`) | MATCH | [E]/[D] |
| 13 | SRC/clock | ASI `0x17=3`, `0x725=0x82`, `0x18902c=0/3` (`0x21cbe..`) | same (`seq.c:224-240`) | MATCH | [E] |
| 14 | HDA stream tag | tag 1 (`creative_ae9_seq.c:2212`) | tag 1 (`core.c:574`) | MATCH | [D] |
| 15 | Speaker config `0x80/4` | AE-9 tail: 8.0 (5.1/Direct) | 1/2/5/6/8 by layout, 0 at route init (`outfx.c:253-261`) | PARTIAL | [D] |

### 3.1 Things that are not the difference

* **No `0x96/0x0d` SCP command exists** in the Windows ZxR binaries. The
  mission's "DAC2PORT (`0x96/0x0d`)" is the ChipIO parameter `0x0d`, not an
  SCP module/request. [E]
* **The HDA stream tag is not different**: both the Windows AE-9 tail and
  Linux program converter `0x02` with tag 1. [D]
* **The Direct path matches**: stream 7, cp 0x91, and the SRC clock values are
  the same. [E]
* **The processed path matches**: the ZxR selector takes `0x22c10`, whose
  stream 0x14/0x48/0x91 route and `0x40..0x53` DSP destinations are the same
  as Linux. The `AltDACMapping` / `E2..` path at `0x22864` is gated by
  `UseAltDACMapping`, which is `0` for `11020033`; it is the Z/Zx path. [E]/[D]
* **The output mute values match**: both use `0x96/0x3a = 1.0` mute / `0`
  unmute. [E]

### 3.2 The two strongest remaining differences

1. **`0x18b008` hold release.** Windows pulses bit 3 at a playback/output
   transition and clears it at stop; Linux never writes the register. If the
   Windows image leaves the DSP stream engine held after boot, this alone
   explains "handshake OK, card registers, no audio, WUH RMS 0".
2. **Post-load DSP defaults and image state.** Windows sends
   `0x96/0x3c = 0` and `0x31/0 = 0x40000000` in the DSP-load path;
   Linux sends `0x31/0` only when WUH opens and never `0x96/0x3c`. The main
   image is the AE-9 `90ba1de2` build, whose `0x80020` data segment is only
   13.9 % word-equal to the Linux `ctefx.bin`; the explicit route commands
   match, so the remaining ABI risk is the image's internal router/default
   state and the three boot defaults, not the route table.

The `0x96/0x3c` (headroom) and `0x31/0` (WUH source) are real differences but
are less likely to produce complete silence by themselves; `0x31/0` is sent
when the WUH capture opens, so it is present during the playback+WUH test.
The `0x80020` data-section difference is the main "same commands, different
firmware" risk. [D]

---

## 4. Why WUH RMS 0, and why not the alternatives

What U Hear is a DSP-internal capture endpoint. If the analog output mux,
GPIO relay, or DAC pin were wrong, the WUH capture would still show the DSP's
processed signal. The measurement is **RMS 0**, so the DSP is not producing
the processed output (or is held/muted before the capture tap). [D]

| Hypothesis | Fit to WUH 0 | Assessment | Conf. |
| --- | --- | --- | --- |
| Explicit route / DAC destination | exact if wrong | **not the difference**: ZxR `0x22c10` matches Linux (0x91, 0x40..0x53) | [E]/[D] |
| `0x18b008` hold not released | exact: stream engine held | **best fit**; difference #9 | [D] |
| Image data/router state (`0x80020` 13.9 % equal) | exact: no DSP output | **best fit alongside #9**; same route commands, different build | [D] |
| `0x96/0x3a` mute stuck | exact: output muted | possible; Linux sends the same unmute, but its GET readback is AE-9-derived; check early because it is cheap | [?] |
| Different HDA stream tag | would break the PCM, not the DSP capture only | unlikely; tag matches | [D] |
| GPIO/analog output mux | WUH would still be non-zero | ruled out by the observation | [D] |
| Firmware image is "wrong" | it is the AE-9 image, but the Windows ZxR driver uses it successfully with its own init | not the whole story; the image's boot/default state is the issue | [D] |

The firmware pair itself is the one Windows uses (`90ba1de2…` + `ecc0740b…`,
`11-firmware-selector.md`), and the handshake completed (`0x0c` 3/4/5,
`0x3f3b4 = 0x04000086`). So this is not a failed download. It is a
**post-download programming mismatch**: Linux runs the `ctefx.bin` boot/stream
recipe (no `0x18b008` hold release, no `0x96/0x3c`/`0x31/0` at boot) against
the AE-9 image, whose `0x80020` data section is a different build.

---

## 5. Opt-in experiment plan (future implementation; not done here)

Keep `zxr_winfw = 0` as the default and keep `ctefx.bin` as the known-good
path. The experiment reuses `zxr_winfw = 1` and adds one more opt-in mode,
for example `zxr_winfw_abi` (`0` = today's behaviour, `1` = Windows
boot/stream defaults, `2` = image/router diagnostic A/B). One card, no
playback/recording stream during load, power switch reachable.

### 5.1 Stage 0 — read-only baseline (no new writes)

With `zxr_winfw=1`:

1. Log after the handshake and after the first playback start:
   * `0x18b008` (before/after `zxr_bind_playback`),
   * `0x19042c`, `0x1578+stream` and `0x1478+slot` chains for streams
     `0x14`, `0x0c`, `0x07`,
   * every route word at `0x190000+4*slot` (src/dst/state),
   * DSP DMA start/active (`DSPDMAC_*`), stream active bits,
   * `0x96/0x3a` GET, `0x96/0x3c`, `0x31/0`, `0x32/0`, param `0x0d`,
   * `0x18a020`.
2. Play 1 kHz stereo on the default output; capture What U Hear 1 s; record
   RMS. Compare with the `ctefx.bin` baseline (`RMS ≈ 167,833,105` in the
   wave-4 run).
3. Dump `amixer -c <card> contents`, `cat /sys/kernel/debug/<pci>/state`,
   `playback_stream_format`, `dmesg`.

This stage decides between "stuck mute", "held engine", and "wrong route"
without changing any payload.

### 5.2 Stage 1 — release the hold bit

Under `zxr_winfw=1` only, in `creative_zxr_bind_playback()` (or immediately
before the first converter bind), do the Windows `0x18b008` sequence:

```
read 0x18b008
write 0x18b008 (value | 0x08)
write 0x18b008 (value & ~0x08)
```

This is the exact Windows set-then-clear pulse (`0xa085`), not a guessed
value. Log the before/after reads. Test the 1 kHz/WUH capture. If audio
returns, this is the fix; if not, continue.

### 5.3 Stage 2 — post-load defaults and mute check

Under `zxr_winfw=1` only, after the Windows handshake and before route init,
send:

```
0x96/0x3c = 0                 (headroom)
0x31/0x00 = 0x40000000        (WUH source 2.0)
```

`0x32/0x00 = 0x40000000` is already sent by `zxr_route_init()`. Then force
`0x96/0x3a = 0` once without the GET readback (a diagnostic only) and test.
If forcing unmute fixes it, the issue is the AE-9-derived GET verification,
not the route.

### 5.4 Stage 3 — image/router state A/B

Under `zxr_winfw=1` only, after Stages 1 and 2:

* Read back the exact ZxR route words and active bits. The expected values
  are stream `0x14` dest `0x91` and DSP stream `0x0c` destinations
  `0x40,0x41,0x50,0x51,0x42,0x43,0x52,0x53` (`0x22c10` / Linux `dsp[]`). If
  they match and audio is still silent, the explicit route is not the
  problem; the remaining difference is the image's internal `0x80020`
  router/default state.
* Diagnostic only: replay the AE-9 `tail_engine_streams` sequence against
  the Windows image (`0x05` from `0x43` to `0`, `0x18` from `0x09` to
  `0xd0`, cp `0xd0` at 96 k, 6 ch, on; `creative_ae9_seq.c:2122-2132`). If
  this makes the image produce output, the image is still in its AE-9
  default mode; it is **not** a production ZxR route. If it does not, the
  image/`0x80020` state or the hold bit is the blocker.
* Do not write a destination that was not either read from the live XRAM
  chain or taken from the Windows ZxR path. Log each word before/after and
  read it back.

### 5.5 Measurements and pass criteria

* `dmesg`: load/abort, `card_hung`, SCP timeouts, "mute not confirmed",
  "routing failed", readback mismatches.
* `arecord` WUH: 1 kHz sine RMS, L/R balance, no clipping.
* Analog: ACM headphones, front RCA, rear RCA, 5.1 layout, 44.1/48/96/192.
* `debugfs state`: route words, active bits, converter format/tag.
* Ten cold boots and one suspend/resume after a pass.

### 5.6 Abort and rollback

Abort before any DSP DMA if a playback stream is live, on a readback
mismatch, `card_hung`, or a handshake timeout. Free any allocated channel.
Rollback: `zxr_winfw=0` (or unload the module), reload; the default
`ctefx.bin` path is untouched. If the card is wedged, power-cycle. Never
leave the experiment enabled by default. Do not ship the extracted blobs.

---

## 6. Top three differences to test

1. **`0x18b008` bit-3 hold release** at the playback/output transition.
   Windows pulses it (`ctHda.sys 0xa085`) and clears it at stop (`0xf637`);
   Linux never writes it. This is the cheapest, most likely "DSP runs but
   no audio" fix.
2. **Missing post-load defaults `0x96/0x3c = 0` and `0x31/0 = 0x40000000`**
   (`ctHda.sys 0x2aae`, `0x2b18`), plus the `0x96/0x3a` mute check. `0x32/0`
   already matches. Send them after the Windows handshake under the opt-in
   option only.
3. **Image/router state, not the explicit route table**: the ZxR `0x22c10`
   path matches Linux (0x14→0x48→0x91, DSP dests `0x40..0x53`). If the route
   readback matches and audio is still silent, the remaining ABI difference
   is the Windows image's `0x80020` data/router state. A/B the AE-9
   `tail_engine_streams` sequence (`0x05/0x43`, `0x18/0xd0`) as a diagnostic
   only; do not ship it as a ZxR route.

If only one can be tested, test #1 first, then #2; #3 is the readback/A-B
step that decides whether the image itself is usable.

---

## Appendix A — address map

| Item | VA | RVA | File off |
| --- | ---: | ---: | ---: |
| `0x96/0x3c = 0` | `0x12aae` | `0x2aae` | `0x1eae` |
| `0x31/0 = 0x40000000` | `0x12b18` | `0x2b18` | `0x1f18` |
| `0x32/0 = 0x40000000` | `0x12b49` | `0x2b49` | `0x1f49` |
| DAC2PORT `0x0d = 0x24` | `0x19c2e` | `0x9c2e` | `0x902e` |
| Default patch table | `0x109cf0` | `0xf9cf0` | `0xf80f0` |
| `DoDefaultPatch` | `0x20238` | `0x10238` | `0xf638` |
| route dispatcher | `0x2327c` | `0x1327c` | `0x1267c` |
| `UseAltDACMapping` gate | `0x232ab` | `0x132ab` | `0x126ab` |
| S/PDIF branch (`SPDIFDAC_Stereo192K=1`) | `0x22ab0` | `0x12ab0` | `0x11eb0` |
| ZxR processed route (`SPDIF=0`) | `0x22c10` | `0x12c10` | `0x12010` |
| ZxR route walk / apply | `0x22d58..0x22f6d` | `0x12d58..0x12f6d` | `0x12158..` |
| Z/Zx `AltDACMapping` path | `0x22864` | `0x12864` | `0x11c64` |
| Z/Zx route words | `0x2287c..0x22a6b` | `0x1287c..0x12a6b` | `0x11c7c..` |
| Direct stream 7 | `0x224da` | `0x124da` | `0x118da` |
| SRC control `0x18a020` | `0x22506` | `0x12506` | `0x11906` |
| ASI/clock block | `0x21cbe` | `0x11cbe` | `0x110be` |
| `0x18b008` pulse | `0x1a085` | `0xa085` | `0x9485` |
| `0x18b008` stop | `0x1f637` | `0xf637` | `0xea37` |
| `0x96/0x3a` helper | `CtHdaC64 0x422670` | `0x22670` | `0x21a70` |
| `0x96/0x3a` mute/unmute | `CtHdaC64 0x4242a3/0x424940` | `0x242a3/0x24940` | `0x236a3/0x23d40` |
| one-float wrapper | `CtHdaC64 0x429190` | `0x29190` | `0x28590` |

2020 `ctHda.sys`: same code shifted (findings 11 Appendix B); the command
tables and the `0x18b008`/route logic are unchanged.

## Appendix B — helper scripts

Under `/home/darknik/work/zxr-v2-win/extract/agentF6/`:

* `win_abi.py` — prints the post-load SCP commands, the default patch table
  and its Linux prefix match, the DAC2PORT write, the direct route, the
  ZxR `0x22c10` processed route, the `UseAltDACMapping` gate, the Z/Zx
  `AltDACMapping` destinations, and the `0x18b008` writes.
* `scp_headers.py` — scans `.text` for one-word SCP header immediates; most
  ZxR messages are byte-built, so this is a negative-result aid, not the
  primary source.
* `README.md` — sources, conventions, reproduction.

## Appendix C — negative results

* No SCP `0x96/0x0d` in `ctHda.sys` or `CtHdaC64.DLL`. DAC2PORT is ChipIO
  parameter `0x0d`.
* `ctHda.sys` never sends `0x96/0x3a`; the output mute is user-mode only.
* The ZxR Linux tree contains no `0x18b008` write.
* The Windows ZxR default patch table is a prefix of Linux `zxr_init_verbs`,
  not a missing-verb problem.
* The Windows ZxR Direct route matches Linux (stream 7, cp 0x91, SRC
  `0x43/0x83/0x03`).
* The Windows ZxR processed route matches Linux: `0x22c10` uses stream
  `0x14`/`0x48`/`0x91` and the `0x40..0x53` DSP destinations. The
  `AltDACMapping` `E2..` path at `0x22864` is gated by
  `UseAltDACMapping=1` and is the Z/Zx path, not ZxR.
* `11020033` sets `AltDACMapping=0xff010200` in the INF, but
  `UseAltDACMapping=0`; the flag gates the route function, so the value is
  not used on the ZxR.
