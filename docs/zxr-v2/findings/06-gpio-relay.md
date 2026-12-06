# 06 — GPIO, relay, jack-detect and output-mode analysis (Sound Blaster ZxR)

Status: **static analysis complete, no hardware run in this wave**.
Author: agent 6 (GPIO/relay analyst). Read-only work; no mixer/module/code changes.

This report maps the Windows driver's pin/GPIO/relay behaviour for the ZxR
(subsystem `11020033`) and compares it with `creative_zxr_core.c` /
`creative_zxr_seq.c` on branch `zxr-v2`.

---

## 0. Sources and method

| Source | Identity |
|---|---|
| Windows kernel driver | `ctHda.sys`, FileVersion `6.0.102.0032-1.02.0000`, PE timestamp `2014-11-17` (`0x5469826f`) |
| SHA-256 | `ecb66a61e5ad85f63677139dc0563ab80451f8386f11807be032e35666078db6` |
| INF | `ctHda.inf`, SHA-256 `d236c99b6c092fdf936abfa03e0d76aba20b1eedae474c64d0cbf6194dbf44db` |
| Installer INI | `ctHda.ini`, SHA-256 `f9a17859b054dca1b41ca39cbf285e3e0ca01899d4acde6299fa2ecea84980e3` |
| `*.hda` files | Authenticode/PKCS#7 **catalogs for effect DLLs** (`AddMCat.exe`), **not** HDA codec tables. No pin data in them. |
| Linux driver | `/home/darknik/work/zxr-final` @ `37cfc6c` (`zxr-v2`) |

Tools: `pefile`, `capstone`, `strings` (ASCII + UTF-16LE), `grep`, `objdump`.
Helper scripts written under
`/home/darknik/work/zxr-v2-win/extract/agent6/` (`scan_hda.py`,
`dis_sys.py`, `find_verbs.py`, `find_tables.py`, `find_str_va.py`,
`xref_str.py`, `find_params.py`).

The driver is a 64-bit PE with `.text` at section VA `0x1000`, image base
`0x10000`. All `ctHda.sys+0x……` addresses below are **absolute VAs**
(image base + RVA), not file offsets.

**Scope caveat.** The Windows binary contains no symbols. Function names
such as “SetOutputMode” are descriptive labels I assigned from the observed
effects, not original names. Every claim below is tied to an address or an
INF line; where a conclusion needs inference it is marked **[inferred]**.

---

## 1. Executive summary

The Windows ZxR GPIO model is now recoverable from the INF registry data
plus the driver's registry parser and GPIO helpers. The important results:

1. **The pin map is explicit in `ctHda.inf`** (`PinConfig\11020033` and
   `CodecConfig\11020033`), not in the `.hda` files. It names the six
   physical GPIO lines the main codec uses on the ZxR:
   **pin 0 = ExternalDACReset, pin 1 = HPLoad_Sel (600 Ω), pin 2 = Front_Mute,
   pin 3 = Surround_Mute, pin 4 = ExternalDAC_192KSR_Sel, pin 5 = HP_Mute.**
   This matches the Linux constants (`ZXR_HP_GAIN_PIN 1`, commands
   `0x002/0x102`, `0x003/0x103`, `0x004/0x104`, `0x005/0x105`, `0x000/0x100`).

2. **Windows uses two GPIO paths.** Generic boards/input lines use the
   standard HDA GPIO verbs at NID 1 (`0x715/0x716/0x717`, reads
   `0xf15/0xf16/0xf17`). The ZxR's *output* lines carry a descriptor flag
   (`bits 16..23 = 1`) that routes them to a separate Creative
   GPIO-controller object; the vendor verbs `0x790/0x791/0x792`
   (reads `0xf90/0xf91/0xf92`) are the only non-standard GPIO-like verbs
   observed for that block. Linux's BAR2 `0x320` command register is the
   vendor GPIO access for the same pins. **Linux's choice of transport is
   therefore consistent, not a hack.**

3. **The 96↔192 kHz Direct clock switch in Windows still resets the external
   DAC and drives the 192K select pin.** Linux removed that pulse in commit
   `800b1e9`. This is the clearest Windows-parity regression.

4. **Windows keeps the 600 Ω load select as an independent line/property.**
   Linux forces it to low (`0x001`) on every output change, on shutdown, and
   after resume. The user's 600 Ω setting is silently lost.

5. **Windows has jack sense and an auto “mute speakers when headphones are
   plugged” policy.** Linux exposes only a manual `Output Select`; it never
   reads `AC_VERB_GET_PIN_SENSE` or enables pin unsolicited responses for
   the ZxR.

6. **Windows' speaker/HP GPIO values match Linux except the surround mute
   line:** Windows' explicit speaker branch drives `Surround_Mute = 0`
   (`0x003`); Linux always drives `0x103` (unmuted). The audible result
   needs a loopback test (rear amp hiss/pop in 2.0).

7. **Windows never binds `ctHda.sys` to the DBpro codec.** The DBpro
   (`1102003F`) is installed against Microsoft's inbox `MSHDAudio`
   (`ctHda.inf:65`). Linux's DBpro wake/retry/line-in mute work has no
   Windows counterpart; it is extra Linux robustness, not parity.

Ranked fixes are in §7.

---

## 2. Windows pin map (ZxR, codec 1)

### 2.1 Pin configuration defaults (`ctHda.inf`, lines 741–758)

```
HKR,PinConfig\11020033,Config_0B,   0x00010001,0x01047110 ;; Port G : LineOut Front L/R
HKR,PinConfig\11020033,ConfigEx_0B, 0x00010001,0x00000002
HKR,PinConfig\11020033,Config_0C,   0x00010001,0x414510f0 ;; SpdifOut1 - Disabled
HKR,PinConfig\11020033,ConfigEx_0C, 0x00010001,0x00000004
HKR,PinConfig\11020033,Config_0D,   0x00010001,0x014510f0 ;; DigitalOut
HKR,PinConfig\11020033,ConfigEx_0D, 0x00010001,0x00000006
HKR,PinConfig\11020033,Config_0E,   0x00010001,0x41c520f0 ;; SpdifIn - Disabled
HKR,PinConfig\11020033,ConfigEx_0E, 0x00010001,0x00000005
HKR,PinConfig\11020033,Config_0F,   0x00010001,0x0122711f ;; Port A -- BackPanel HP
HKR,PinConfig\11020033,ConfigEx_0F, 0x00010001,0x00000002
HKR,PinConfig\11020033,Config_10,   0x00010001,0x01017111 ;; Port D -- Center/LFE or FP Hp
HKR,PinConfig\11020033,ConfigEx_10, 0x00010001,0x00000004
HKR,PinConfig\11020033,Config_11,   0x00010001,0x01017114 ;; Port B -- LineMicIn2 / Rear L/R
HKR,PinConfig\11020033,ConfigEx_11, 0x00010001,0x00000083 ;; Not input
HKR,PinConfig\11020033,Config_12,   0x00010001,0x01a271f0 ;; Port C -- LineIn1
HKR,PinConfig\11020033,ConfigEx_12, 0x00010001,0x00000051
HKR,PinConfig\11020033,Config_13,   0x00010001,0x908700f0 ;; WUHIn
HKR,PinConfig\11020033,ConfigEx_13, 0x00010001,0x00000000
```

Decoding the HDA config-default dwords (default device in bits 24–27):

| NID | Windows default | Decoded role | Linux use |
|---|---|---|---|
| `0x0b` | `0x01047110` | jack, rear, **line out**, RCA, assoc 1 | `ZXR_FRONT_PIN`: front RCA, EAPD + `OUT_EN` |
| `0x0c` | `0x414510f0` | fixed, **no physical connection** (S/PDIF out 1 disabled) | unused |
| `0x0d` | `0x014510f0` | jack, **digital out** | unused on ZxR |
| `0x0e` | `0x41c520f0` | fixed, **no physical connection** (S/PDIF in disabled) | unused on codec 1 |
| `0x0f` | `0x0122711f` | jack, rear, **HP out**, 1/8" | `ZXR_REAR_HP_PIN`: muted only, never enabled |
| `0x10` | `0x01017111` | jack, rear, **speaker / Center-LFE**, 1/8" (used as FP HP) | `ZXR_ACM_HP_PIN` / `ZXR_CENTER_LFE_PIN` |
| `0x11` | `0x01017114` | jack, rear, **speaker / Rear L/R**, 1/8" (`Ex=0x83` “Not input”) | `ZXR_REAR_SURR_PIN`, `OUT_EN` for ≥4.0 |
| `0x12` | `0x01a271f0` | jack, rear, **mic in**, 1/8" | `ZXR_MIC_PIN`, `IN_EN`+`VREF_80` |
| `0x13` | `0x908700f0` | fixed, rear, other analog, **WUH loopback** (INF “WUHIn”) | `ZXR_WUH_PIN` |

Notes:

* `0x0b` is the front RCA pair. `0x10` is the ACM (front-panel) HP jack, and
  is also the Center/LFE output in 5.1 — exactly the dual use in Linux.
* `0x11` is the rear L/R output on the main codec; `Ex=0x83` means “force
  output, do not expose as input”. Linux uses it as `REAR_SURR_PIN`.
* `0x12` decodes as **mic in**, despite the INF comment “LineIn1”. Linux's
  `ZXR_MIC_PIN` use is correct.
* `0x0f` (Port A, “BackPanel HP”) is configured but Linux only ever mutes it.
  Its physical destination on the ZxR/DBpro is **[uncertain]**; see §9.
* `0x14`/`0x15` are **not configured** for the ZxR: there are no
  `Config_14/Config_15` INF entries, and the Linux ZxR pin list stops at
  `0x13`. They are not part of the ZxR analog pin map.

### 2.2 GPIO line assignments (`ctHda.inf`, lines 816–830)

```
HKR,CodecConfig\11020033,ExternalDACReset_Pin,      0x00010000
HKR,CodecConfig\11020033,HPLoad_SelPin,             0x00010001
HKR,CodecConfig\11020033,Front_MutePin,             0x02010002
HKR,CodecConfig\11020033,Surround_MutePin,          0x02010003
HKR,CodecConfig\11020033,ExternalDAC_192KSR_SelPin, 0x00010004
HKR,CodecConfig\11020033,HP_MutePin,                0x02010005
HKR,CodecConfig\11020033,FPHPCenterLFE_SelPin,      0xFFFFFFFF
HKR,CodecConfig\11020033,RearLineMicFPMic_SelPin,   0xFFFFFFFF
HKR,CodecConfig\11020033,FPMicFPAux_SelPin,         0xFFFFFFFF
HKR,CodecConfig\11020033,FPHPCenterLFE_SelPin,      0xFFFFFFFF
```

Value format, recovered from the parser at `ctHda.sys+0x20958` **[semantics
of bits 16–25 inferred from `SetGpio`/`GetGpio`]**:

```
bits  7..0   GPIO bit / physical pin number (0xff = unused)
bits 23..16  path flag; nonzero = alternate/vendor GPIO path (ZxR outputs = 1)
bit  24      input flag (0 = output, 1 = input)      -> descriptor +0x04
bit  25      invert GetGpio result                   -> descriptor +0x08
```

The parser stores a 20-byte descriptor per line at
`codec+0x18 + index*20`; `SetGpio(index, value)` is
`ctHda.sys+0x21020`, `GetGpio` is `+0x21228`. The descriptor order
(store offsets from `0x209bd` onward) is:

| idx | Name | ZxR value | Pin |
|---|---|---|---|
| 0 | `FP_DetectPin` | `0xFFFFFFFF` | — |
| 1 | `FPHPSideLR_SelPin` | `0xFFFFFFFF` | — |
| 2 | `FPHPSideLR_MutePin` | `0xFFFFFFFF` | — |
| 3 | `RearLineMicFPMic_SelPin` | `0xFFFFFFFF` | — |
| 4 | `FPHPCenterLFE_SelPin` | `0xFFFFFFFF` | — |
| 5 | `FPHPCenterLFE_MutePin` | `0xFFFFFFFF` | — |
| 6 | (no name xref found; not read by this parser) | — | — |
| 7 | `FPMicFPAux_SelPin` | `0xFFFFFFFF` | — |
| 8 | `ExternalDACReset_Pin` | `0x00010000` | **0** |
| 9 | `ExternalDAC_192KSR_SelPin` | `0x00010004` | **4** |
| 10 | `AntiPop_MutePin` | `0xFFFFFFFF` | — |
| 11 | `Front_MutePin` | `0x02010002` | **2** |
| 12 | `HP_MutePin` | `0x02010005` | **5** |
| 13 | `Surround_MutePin` | `0x02010003` | **3** |
| 14 | `HPLoad_SelPin` | `0x00010001` | **1** |
| 15 | `HPAMP_SHDNPin` | `0xFFFFFFFF` | — |

So the ZxR uses only GPIO bits 0–5, and `SetOutputMode` only touches
indices `0x0b` (Front), `0x0c` (HP), `0x0d` (Surround), `0x0f` (HPAMP,
unused). This is a direct match for the Linux GPIO commands.

---

## 3. Windows GPIO transport

### 3.1 Standard HDA GPIO verbs (generic path)

`SetGpio` / `GetGpio` implement a read-modify-write of one bit using the
standard HDA GPIO verbs at **NID 1** (AFG):

```
+0x21107  verb 0xf17  GET_GPIO_DIRECTION   (nid 1)
+0x2115d  verb 0x717  SET_GPIO_DIRECTION   (nid 1)
+0x2117b  verb 0xf16  GET_GPIO_MASK        (nid 1)
+0x211ad  verb 0x716  SET_GPIO_MASK        (nid 1)
+0x211cc  verb 0xf15  GET_GPIO_DATA        (nid 1)
+0x21208  verb 0x715  SET_GPIO_DATA        (nid 1)
```

This is the descriptor `+0x0c == 0` path. Inputs such as `FP_DetectPin` on
other boards use it. The older HDA aliases `0x700/0x800/0x900/0xa00/0xb00/
0xc00` do not appear in the driver; it uses the modern `0x715+` set.

Pin-widget verbs are separate and are sent to the pin NIDs by the generic
pin object, e.g. `+0x19369` `0x707` `SET_PIN_WIDGET_CONTROL`, `+0x18ee4`
`0x70c` `SET_EAPD_BTLENABLE`, `+0x19442` `0xf09` `GET_PIN_SENSE`. These are
not GPIO verbs.

### 3.2 Creative vendor GPIO block (ZxR output path)

When the descriptor's `+0x0c` field is nonzero (all ZxR output lines),
`SetGpio` calls `ctHda.sys+0x16f1c`, which uses a codec GPIO-controller
object at `[codec+0x2f0]` (methods at vtable
`+0x18/+0x20/+0x28/+0x30/+0x88/+0x90`).
The vendor block is accessed with Creative verbs `0x790/0x791/0x792`
(reads `0xf90/0xf91/0xf92`), e.g.:

```
+0x20fd3  verb 0x790, nid 1, 32-bit mask   (GPIO init)
+0x16468  verb 0x791 / +0x1643d read 0xf91 (byte 1)
+0x164d8  verb 0x792 / +0x164ad read 0xf92 (byte 2)
```

**[inferred]** This is most likely the Creative vendor GPIO block; the
vendor verbs `0x790/0x791/0x792` are the only non-standard GPIO-like verbs
observed, and the ZxR descriptor flag selects this path for every output
line. The exact data/mask/direction assignment of the three verbs is not
proven. Linux's BAR2 `0x320` is the documented vendor GPIO access in a
command-register form (`creative_ae9_core.c:3009`: “pin in the low nibble,
bit 8 = value”). The pin numbers and values line up with the INF, so the
Linux transport reaches the same physical pins.

> **Conclusion:** on the ZxR the Windows driver does **not** use
> `AC_VERB_SET_GPIO_DATA 0x715` for the relay/mute lines; it takes the
> alternate controller path. Linux's `creative_ext_writew(chip, 0x320, …)`
> is the corresponding vendor access, and the values in
> `creative_zxr_seq.c` are the same physical pins.

---

## 4. Reconstructed Windows sequences

### 4.1 Output mode (headphones vs speakers)

`SetOutputMode(mode)` at `ctHda.sys+0x1ded8` (dispatch at `+0x1def8`).
It is reached from:

* the “SpeakerMode” property setter (`+0x16244` → `+0x1ded8`, `+0x163cc`);
* the jack/auto-switch path (`UpdateOutputMode` `+0x1e2ec` → `+0x1ded8`,
  `+0x1e37f`).

The GPIO writes (indices from §2.2):

**Mode 0 — headphones (`+0x1e0ab`):**

```
DAC2PORT (param 0x0d) = 0x21 if HeadphoneAlwaysDual != 0, else 0x24
SET GPIO 0x0c (HP_Mute, pin 5)        = 1   -> HP amp unmuted
SET GPIO 0x0d (Surround_Mute, pin 3)  = 1   -> surround amp unmuted
SET GPIO 0x0b (Front_Mute, pin 2)     = 0   -> front amp muted
SET GPIO 0x0f (HPAMP_SHDN, unused)    = 0
then per-pin widget-control/EAPD loop
```

**Mode 3 — speakers, only when `HeadphoneAlwaysDual == 0` (`+0x1dfbd`):**

```
DAC2PORT = 0x24 (or 2 when SpeakerMode == 2)
SET GPIO 0x0c (HP_Mute)      = 0   -> HP amp muted first
SET GPIO 0x0d (Surround_Mute)= 0   -> surround amp muted
SET GPIO 0x0f (HPAMP_SHDN)   = 0
SET GPIO 0x0b (Front_Mute)   = 1   -> front amp unmuted last
then per-pin loop
```

**Modes 1/2 (`+0x1df35`):** set `DAC2PORT = 0x24`, **do not touch GPIO**,
then the per-pin loop. This is how Windows avoids re-clicking the relay on
some transitions.

`DAC2PORT` is set through the driver's control-parameter method
(vtable `+0x180`); `+0x19c32` is the explicit `param 0x0d = 0x24` write.

**Important uncertainty:** `ctHda.inf:761` sets
`CodecConfig,HeadphoneAlwaysDual = 1` for **all** boards, and the per-ZxR
section does not override it. With `HeadphoneAlwaysDual == 1`, the mode-3
branch above takes the “no GPIO” path, so the speaker GPIO set may only be
performed through the per-pin loop or through mode 0/1. I have not proven
which path runs on a default ZxR install. The HP branch (mode 0) is
unaffected: it always drives the three lines.

`SetOutputMode` does **not** mute the DSP first. Linux does
(`zxr_apply_output` → `zxr_mute_pins` + `0x96/0x3a = 1.0`).

### 4.2 Mute ordering

| Transition | Windows order | Linux order |
|---|---|---|
| → HP | HP amp on (`0x105`), surround on (`0x103`), front off (`0x002`) | front off (`0x002`), surround on (`0x103`), HP on (`0x105`) |
| → Speakers | HP off (`0x005`), surround off (`0x003`), front on (`0x102`), DAC2PORT `0x24` | front on (`0x102`), surround on (`0x103`), HP off (`0x005`), DAC2PORT `0x24` |

Linux's HP order is safer than Windows. Linux's **speaker** order is the
reverse of Windows: it un-mutes the front RCA amp before muting the HP amp,
and only then sets DAC2PORT. Both pin widgets are still muted at that
moment (`zxr_mute_pins` runs first), so the risk is an amp-level click, not
double audio — but Windows does it in the safer order.

### 4.3 600 Ω / HPLoad (GPIO 1)

Windows has an independent line. `HPLoad_SelPin` is descriptor index 14,
physical pin 1 (`ctHda.inf:822`). It is written directly by a property
handler:

```
+0x13848  read requested value (0/1)
+0x13856  r8d = requested
+0x13859  edx = 14 (HPLoad index)
+0x1385d  rcx = codec+8
+0x13866  SetGpio(14, value)
```

It is not part of `SetOutputMode`; output switches do not reset it. A
separate generic output/effects path (`+0x12c44`) does force index 14 to 0
when it reconfigures the analog output, so the exact persistence rule needs
a live trace **[uncertain]**. The property handler itself does **not** mute
the HP pin `0x10` around the relay change; Linux does
(`zxr_headphone_gain_put()` mutes the pin, changes pin 1, reopens the pin).
Linux's extra mute is a hardening step, not a Windows step.

`ctHdaC64.DLL` exposes the user-facing HP/jack policy (`HPJackOptimizeHP`,
`HPJackMuteSpeaker`), so a user-mode component can re-apply the chosen
HP/load policy after resume **[inferred for HPLoad specifically]**.

### 4.4 Direct 96↔192 kHz: external DAC reset and 192K select

This is the strongest Windows-only sequence still visible in the binary.
`SetDirectRate`-style function at `ctHda.sys+0x22410` (second variant
`+0x2260c`, `+0x22a..`):

```
+0x22465  clamp rate: <=96 kHz -> 96000, 192 kHz -> 192000
+0x2246b  if rate == stored rate, skip the reset
+0x22474  SetOutputType(5, 1)          ; front-line toggle (index 0x0b)
+0x22496  delay 2 ms                   ; -20000 (100 ns units)
+0x224a8  SetGpio(8, 0)                ; idx8 -> GPIO0 ExternalDACReset = 0
+0x224c9  program RCA-SRC connection rate (0x91)
+0x22522  write clock register 0x18a020  (0x83 = 192k, 0x43 = 96k)
+0x2252e  SetGpio(9, rate == 192000)   ; idx9 -> GPIO4 192KSR = 0/1
+0x22545  delay 2 ms
+0x22554  SetGpio(8, 1)                ; release reset
+0x22571  delay 10 ms
+0x22580  SetOutputType(5, 0)
```

The same pattern appears at `+0x22b8b/0x22b94` and `+0x23034/0x23039`.
The init path also pulses pin 8: `+0x21c05 SetGpio(8,0)` before the
`0x189000/0x18900c = 0x1f100` writes, then `+0x21e15 SetGpio(8, r13d)`
after a 1 ms delay (`r14 = -10000` at `+0x21ca5`).

The DAC-reset part is exactly what Linux commit `800b1e9` removed. Windows
toggles only the front line via `SetOutputType(5)` on the ZxR; the old Linux
code muted HP/surround too as a conservative superset:

```
old Linux: 0x005 / 0x002 / 0x003   (mute all three amps)
Windows:   SetOutputType(5)        (on ZxR only Front_Mute/0x0b is configured)
~2 ms
0x000                   (external DAC reset low)
rate + clock (0x18a020)
0x104 if 192 kHz else 0x004 (192K select)
~2 ms
0x100                   (reset high)
~10 ms
restore amp mutes
```

Linux now sends none of `0x000/0x100/0x104/0x004` at rate change; it only
sets `0x004` once in `zxr_route_init` (`creative_zxr_seq.c:1511`).

### 4.5 Jack sense / “mute speakers when HP plugged”

Windows reads pin sense (`AC_VERB_GET_PIN_SENSE 0xf09`; helper at
`+0x19442`) for the pin objects and feeds a state machine
(`+0x1d770`). On a headphone-pin change it calls `UpdateOutputMode`
(`+0x1e2ec` → `+0x1ded8`). The policy properties come from the control
panel:

* `HeadphoneMuteSpeaker` (`+0x134c2` writes it into `codec+0x2c0`);
* `HeadphoneAlwaysDual` (`+0x1c8c3` → `codec+0x2bc`);
* `SpeakerMode` (`+0x173bc`; default 1).

When `HeadphoneMuteSpeaker != 0`, `UpdateOutputMode` selects mode 0
(headphones) if the HP jack is present, otherwise the stored speaker mode.
No GPIO-based jack detect is used on the ZxR (`FP_DetectPin = 0xFFFFFFFF`);
detection is purely pin-sense. **[inferred]** the sensed HP is pin `0x10`
(the ACM); `0x0f` is the other HP-configured pin. The driver's generic jack
object at `+0x1d770` triggers on pin type 0.

I did not find a fixed debounce constant for the HP pin. There is a 100 ms
delay in an unrelated pin-0x0f power/amp sequence (`+0x1bc0e`), not a jack
poll. Debounce interval is **[uncertain]**.

Linux has **no** ZxR jack detect at all: no `AC_VERB_GET_PIN_SENSE`, no
`AC_VERB_SET_UNSOLICITED_ENABLE` on pins 0x0b/0x0f/0x10. The only unsol
enable is on the DSP widget (`creative_zxr_core.c:1659`). The pin-sense
reads in `creative_zxr_core.c:690` are debugfs-only.

### 4.6 DBpro

`ctHda.inf:65`:

```
%Creative.SoundBlasterZxRDB.SoundCore3DDesc% = MSHDAudio,
    HDAUDIO\FUNC_01&VEN_1102&DEV_0011&SUBSYS_1102003F
```

The DBpro codec is owned by Microsoft's inbox `hdaudio.sys`, not by
`ctHda.sys`. The Creative driver never parses `CodecConfig\1102003F`, never
wakes codec 2, and has no DBpro pin/relay logic. Its endpoints are generic
S/PDIF-out, S/PDIF-in and Aux-in (`MSHDAudio.Interface.*`,
`ctHda.inf:140–230`). Therefore Linux's `zxr_dbpro_present()` /
`dbpro_ready()` / `line_in` handling has **no Windows counterpart to
compare against**; it is Linux-specific robustness.

### 4.7 Power/resume

Windows powers the codec down/up with the HDA power state and re-runs the
codec init on D0. The init path pulses `ExternalDACReset` (descriptor index
8 → GPIO 0) low for ~1 ms (`+0x21c05` → `+0x21e15`) and writes
`0x189000..0x18900c = 0x1f100`. `HPLoad` is a separate property, so it is
not lost when the output mode is re-applied. The exact D0 caller that
re-applies `SpeakerMode`/`HPLoad` and the INF pin defaults was not located
in static analysis **[inferred]**; the properties and parser are present.

Linux `zxr_shutdown()` (`core.c:1724–1808`) mutes the pins, drives the HP
load low, mutes line-in, stops the streams and puts the codec in D3.
`zxr_bringup()` (`core.c:1605–1722`) re-applies `Output Select` / Direct
(`1675–1678`) but calls `zxr_setup_headphones()`/`zxr_select_rca()`, which
force the HP load low, and does not pulse pin 8 or re-apply the INF pin
config. Relay state (`zxr_output`, `zxr_direct_hp`) is kept in memory and
restored; the 600 Ω request is not.

---

## 5. Linux-vs-Windows diff table

Legend: ✅ match, ⚠️ difference needing test/decision, ❌ wrong/regressed,
ℹ️ intentional Linux extension.

| # | Item | Windows (evidence) | Linux (`zxr-v2`) | Verdict |
|---|---|---|---|---|
| 1 | Front amp mute (pin 2) | mode 0 = 0, mode 3 = 1 | HP `0x002`, spk `0x102` (`seq.c:1104,1126`) | ✅ |
| 2 | HP amp mute (pin 5) | mode 0 = 1, mode 3 = 0 | HP `0x105`, spk `0x005` (`seq.c:1106,1128`) | ✅ |
| 3 | Surround amp mute (pin 3) | mode 3 = 0 (`0x003`) | spk `0x103` (`seq.c:1127`) | ⚠️ |
| 4 | 600 Ω / HPLoad (pin 1) | independent property; not reset by mode changes | always `0x001` in `zxr_setup_headphones`/`zxr_select_rca`/`zxr_select_acm_hp`, and at shutdown | ❌ |
| 5 | DAC2PORT param `0x0d` | HP `0x21`, speakers `0x24`, mode2 `2`; set before GPIO | HP `0x21`, spk `0x24`; set after GPIO (`seq.c:1109,1131,1162`) | ⚠️ order |
| 6 | ExternalDACReset (pin 0) | init pulse 1 ms; Direct 96/192 pulse 2/10 ms (`+0x21c05`,`+0x224a8`) | never (removed in `800b1e9`; only `0x004` at init) | ❌ |
| 7 | ExternalDAC 192K select (pin 4) | `0x104` at 192 kHz, `0x004` otherwise (`+0x2252e`) | only `0x004` once (`seq.c:1511`) | ❌ |
| 8 | HP amp muting on speaker switch | HP mute first, front unmute last | front unmute first, HP mute last | ⚠️ |
| 9 | Relay re-drive on transitions | modes 1/2 leave GPIO alone | always re-drives on every output change except Direct same-output | ⚠️ (extra clicks) |
| 10 | Pin widget control / EAPD | generic per-pin loop from INF config | explicit `0x0b/0x0f/0x10/0x11` controls, EAPD on 0x0b (`seq.c:84–97,1134–1141,1165–1187`) | ✅ mostly |
| 11 | Pin config defaults | INF overrides 0x0b/0x0f/0x10/0x11/0x12/0x13 | none (relies on BIOS/EEPROM) | ⚠️ |
| 12 | HP jack sense / auto-mute | pin sense + `HeadphoneMuteSpeaker` | none | ❌ feature gap |
| 13 | Pin unsolicited responses | used for jack/pin objects | only DSP widget unsol | ❌ feature gap |
| 14 | GPIO transport | standard 0x715–0x717 for inputs, vendor 0x790–0x792 for outputs | vendor BAR2 `0x320` command register | ✅ likely same hardware |
| 15 | Direct output pin | “DirectOut” endpoint is front speakers only (`PhysicalSpeaker=0x3`, name “Sound Blaster Speakers”) | HP/RCA `Direct Output` extension `core.c:1007–1082` | ℹ️ |
| 16 | DBpro | inbox `MSHDAudio`, no Creative logic | wake/retry/line-in mute | ℹ️ extra |
| 17 | Delays around relay/DAC | 1 ms init, 2 ms + 10 ms Direct | none (old code had 10/15 ms) | ❌ with #6 |
| 18 | Error handling of relay writes | every `SetGpio` checks status | HP path uses raw `creative_ext_writew` (no readback) `seq.c:1104–1106`; RCA path uses `zxr_gpio_command` | ⚠️ |

---

## 6. Evidence excerpts

### 6.1 Windows INF: ZxR GPIO and pins

```
ctHda.inf:821  HKR,CodecConfig\11020033,ExternalDACReset_Pin, 0x00010001,0x00010000
ctHda.inf:822  HKR,CodecConfig\11020033,HPLoad_SelPin, 0x00010001,0x00010001
ctHda.inf:823  HKR,CodecConfig\11020033,Front_MutePin, 0x00010001,0x02010002
ctHda.inf:824  HKR,CodecConfig\11020033,Surround_MutePin, 0x00010001,0x02010003
ctHda.inf:825  HKR,CodecConfig\11020033,ExternalDAC_192KSR_SelPin, 0x00010001,0x00010004
ctHda.inf:826  HKR,CodecConfig\11020033,HP_MutePin, 0x00010001,0x02010005
```

### 6.2 Windows SetGpio: standard verbs at NID 1

```
00021107  mov  dl, 1
          mov  r8d, 0xf17
          call [rax+0x60]      ; GET_GPIO_DIRECTION
0002115d  mov  r8d, 0x717
          call [rax+0x60]      ; SET_GPIO_DIRECTION
0002117b  mov  r8d, 0xf16      ; GET_GPIO_MASK
000211ad  mov  r8d, 0x716      ; SET_GPIO_MASK
000211cc  mov  r8d, 0xf15      ; GET_GPIO_DATA
00021208  mov  r8d, 0x715      ; SET_GPIO_DATA
```

### 6.3 Windows output-mode GPIO writes

```
0001e0e4  SetGpio(0x0c, 1)     ; HP_Mute
0001e0f5  SetGpio(0x0d, 1)     ; Surround_Mute
0001e109  SetGpio(0x0b, 0)     ; Front_Mute
0001e11d  SetGpio(0x0f, 0)     ; HPAMP_SHDN (unused on ZxR)

0001dffc  SetGpio(0x0c, 0)     ; HP_Mute
0001e00c  SetGpio(0x0d, 0)     ; Surround_Mute
0001e020  SetGpio(0x0f, 0)
0001e035  SetGpio(0x0b, 1)     ; Front_Mute
```

### 6.4 Windows Direct 192 kHz reset

```
000224a8  edx = 8; r8d = 0; call SetGpio   ; external DAC reset low
000224c9  call 0x23cbc (RCA SRC rate)
00022522  call [rax+0x208] (0x18a020 = 0x83/0x43)
0002252e  edx = 9; r8d = (rate == 192000); call SetGpio
00022545  delay 2 ms
00022554  edx = 8; r8d = 1; call SetGpio   ; release reset
00022571  delay 10 ms
```

### 6.5 Linux current direct clock (no reset)

```
creative_zxr_seq.c:1352
    /* Only the clock/rate switch ... */
    err = zxr_rate(chip, ZXR_RCA_SRC_CP, high_rate ? ZXR_SR_192 : ZXR_SR_96);
    ...
    err = err ?: zxr_write_src_clock(chip, target);
```

### 6.6 Linux speaker relay order

```
creative_zxr_seq.c:1126
    err = zxr_gpio_command(chip, 0x102);   /* front amp on first */
    err = err ?: zxr_gpio_command(chip, 0x103); /* surround on */
    err = err ?: zxr_gpio_command(chip, 0x005); /* HP off last */
    ...
    return err ?: zxr_param(chip, 0x0d, 0x24);  /* DAC2PORT last */
```

---

## 7. Ranked gaps and exact proposed changes (no code modified)

Ranking is by audible/functional risk on a ZxR with the `zxr-v2` driver.
If P1 is proven benign on all units (the current 96↔192 measurement was
clean), P2 becomes the top user-visible item.

### P1 — Direct 96↔192 kHz: restore Windows' external-DAC reset and 192K select

**Risk:** high parity regression; possible pop, DAC lock/noise at 192 kHz,
and no reset of the external DAC at init/resume. Windows does it; old Linux
did it; commit `800b1e9` removed it on the assumption that no capture
backed it. The static Windows evidence now backs the pulse.

**Where:** `creative_zxr_seq.c:1352 zxr_direct_clock()`; also
`zxr_route_init()` (`seq.c:1510–1517`) and `zxr_set_clocks()`
(`seq.c:130–168`) for the init/resume pulse.

**Proposed behaviour** (gate on `active != target || chip->zxr_src_clock !=
target` so a same-rate bind does not click):

```c
/* before the rate/clock change (0x005/0x003 are conservative extras;
 * Windows' SetOutputType(5) only toggles the front line on ZxR) */
zxr_gpio_command(chip, 0x005);   /* HP amp off */
zxr_gpio_command(chip, 0x002);   /* front amp off */
zxr_gpio_command(chip, 0x003);   /* surround amp off */
usleep_range(2000, 3000);        /* Windows 2 ms */
zxr_gpio_command(chip, 0x000);   /* external DAC reset assert */

/* existing rate + clock register writes */

zxr_write_src_clock(chip, target);
zxr_gpio_command(chip, high_rate ? 0x104 : 0x004); /* 192K select */
usleep_range(2000, 3000);
zxr_gpio_command(chip, 0x100);   /* release reset */
usleep_range(10000, 11000);      /* Windows 10 ms */
/* restore the amp lines for the output carrying Direct, not always RCA */
if (chip->zxr_direct_hp) {
        zxr_gpio_command(chip, 0x103);
        zxr_gpio_command(chip, 0x105);
} else {
        zxr_gpio_command(chip, chip->zxr_speaker_cfg >= ZXR_SPK_4_0 ?
                              0x103 : 0x003);
        zxr_gpio_command(chip, 0x102);
}
```

For init/resume, add the same `0x000 … 0x100` pulse around the
`0x189000/0x18900c = 0x1f100` writes in `zxr_set_clocks()` (Windows holds
it ~1 ms at `+0x21c05` → `+0x21e15`). Do **not** add it to the normal
processed-output path.

**Verification:** loopback at 96→192→96 on the front RCA and ACM; check for
click/pop and that 192 kHz still locks. The current code measured fine on
one unit, so this must be gated and A/B tested.

### P2 — 600 Ω setting is not persistent

**Risk:** user selects 600 Ω, switches output or suspends, and the driver
silently returns the relay to low load. Windows keeps HPLoad as an
independent property and does not reset it in `SetOutputMode`.

**Where:** `creative_zxr_core.c:1195–1263` (`zxr_headphone_gain_put`),
`creative_zxr_seq.c:1095–1117` (`zxr_setup_headphones`),
`:1119–1132` (`zxr_select_rca`), `:1150–1163` (`zxr_select_acm_hp`),
`creative_zxr_core.c:1758–1772` (shutdown).

**Proposed:** stop forcing `false` on every setup. Keep
`chip->zxr_hp_high_gain` as the requested state and re-apply it when
`hp_gain_valid` is true:

```c
err = zxr_set_headphone_gain(chip, chip->zxr_hp_high_gain);
```

Only force low on an explicit user “off”, on a failed relay readback, or
when the HP pin is being muted for a protection sequence. On resume, either
re-apply the saved value or leave the userspace mixer restore to do it; do
not overwrite it in `zxr_bringup()`. If 600 Ω must stay mutually exclusive
with Speakers, keep the control unavailable there but preserve the value for
the return to Headphones.

### P3 — Speaker switch ordering (Windows mutes HP first)

**Risk:** amp-level click / brief overlap when switching HP → Speakers,
especially when leaving Direct. Windows' order is HP off → front on;
Linux is front on → HP off, and DAC2PORT last.

**Where:** `creative_zxr_seq.c:1119–1132 zxr_select_rca()`.

**Proposed order:**

```c
u8 cfg = chip->zxr_speaker_cfg;
err = zxr_gpio_command(chip, 0x005);            /* HP amp off first */
err = err ?: zxr_param(chip, 0x0d, 0x24);       /* DAC2PORT before amps */
err = err ?: zxr_gpio_command(chip, cfg >= ZXR_SPK_4_0 ? 0x103 : 0x003);
err = err ?: zxr_gpio_command(chip, 0x102);     /* front amp on last */
err = err ?: zxr_set_headphone_gain(chip, false);
```

For HP, keep the current front-off-before-HP-on order (safer than
Windows), but move `zxr_param(0x0d, 0x21)` before `0x105` if the relay is
audible. Also replace the three raw `creative_ext_writew()` calls in
`zxr_setup_headphones()` (`seq.c:1104–1106`) with `zxr_gpio_command()` so a
failed relay write is detected like Windows' `SetGpio` status check.

### P4 — Surround mute line differs

**Risk:** medium/low. Linux always unmutes the surround amp (`0x103`) even
for 2.0; Windows' explicit speaker branch drives `Surround_Mute = 0`
(`0x003`). On a 2.0 setup this can leave the rear/DBpro amp enabled
(hiss/pop), and it is a direct value mismatch.

**Where:** `creative_zxr_seq.c:1127`.

**Proposed:** drive pin 3 according to the speaker layout:
`0x003` for 2.0 (mute), `0x103` for ≥4.0 (unmute). `zxr_setup_speakers()`
knows `chip->zxr_speaker_cfg`; pass it into `zxr_select_rca()`.

**Caveat:** because `HeadphoneAlwaysDual = 1` may make Windows skip the
mode-3 GPIO rewrite (§4.1), confirm on hardware whether Windows really
mutes pin 3 in 2.0. If not, this is a Linux-only improvement.

### P5 — ZxR jack detect / auto speaker mute

**Risk:** functional UX gap. Windows mutes speakers when the ACM HP jack is
plugged (pin-sense + `HeadphoneMuteSpeaker`); Linux requires a manual
`Output Select` change and can play to a muted/absent load.

**Where:** no implementation in `creative_zxr_*.c`. The debugfs pin-sense
read is `creative_zxr_core.c:690`.

**Proposed (larger item):**
* enable `AC_VERB_SET_UNSOLICITED_ENABLE 0x708` on the ACM HP pin `0x10`
  (and optionally `0x0f`) during `zxr_prepare_codec()`;
* on unsolicited response or a 100–200 ms delayed-work poll, read
  `AC_VERB_GET_PIN_SENSE 0xf09`;
* require two stable reads (debounce) before acting;
* add a “HP Jack Auto Switch” control, default **off** to preserve the
  current manual behaviour; when on, reuse the existing
  `zxr_output_put()` transition (HP ↔ Speakers) so relay/DAC2PORT/mute
  ordering stays in one place.

Do not attempt this in the same change as P1–P4; it needs its own test.

### P6 — Board pin-config defaults are not applied

**Risk:** low/medium. Windows overrides pin defaults for 0x0b/0x0f/0x10/
0x11/0x12/0x13 (`ctHda.inf:741–758`). Linux relies on the codec's
BIOS/EEPROM defaults. If those differ, jack capabilities, default devices
and the `0x11` “Not input” flag can differ.

**Where:** codec init (`zxr_prepare_codec`, `seq.c:441`); there is no
`PinConfig` equivalent in the ZxR driver.

**Proposed:** first read the current config defaults via
`AC_VERB_GET_CONFIG_DEFAULT 0xf1c` and compare with the INF values; only
override if they differ. The INF values are the authoritative ZxR target.
This is a test/verify item before any code change.

### P7 — DirectOut is speakers-only in Windows (documentation/decision)

**Risk:** informational. Windows' Direct endpoint is “Sound Blaster
Speakers”, physical speakers mask `0x3` (`ctHda.inf:1241–1242`,
`EP_SPKConfigEx`: `PKEY_AudioEngine_PhysicalSpeaker = 0x3`), and the Direct
rate path mutes/sets the front amp, not the ACM HP. Linux's
`Direct Output = Headphones` (`core.c:1007–1082`, commit `1884390`) is a
Linux extension.

**Decision:** keep it if it is useful, but document that it is **not**
Windows parity. If strict parity is the goal, default Direct to Speakers
and/or hide the Headphones option.

### P8 — DBpro: do not “match Windows” by deleting Linux support

Windows uses the inbox `MSHDAudio` for `1102003F`. Linux's DBpro wake,
identity retry, line-in mute and optical watch are extra; they solve
problems the Creative driver never had to solve. No change recommended for
parity; keep them.

---

## 8. Direct answers to the mission questions

* **HDA verb 0x7xx GPIO data/mask/direction:** Windows uses `0x715/0x716/
  0x717` (read `0xf15/0xf16/0xf17`) at NID 1 only for the generic/input
  path. ZxR output lines use the Creative vendor block `0x790/0x791/0x792`
  (read `0xf90/0xf91/0xf92`). It does **not** use the legacy `0x700` set.
* **Vendor verbs 0x7fxx / CA0132-specific:** `0x707/0xf07`, `0x70d/0x70e`,
  `0x70c`, `0x710/0xf10`, `0x717/0x718` seen **at the chip-control node
  `0x15`** are the CA0132 ChipIO/8051/PLL/param verbs, not pin verbs. The
  same `0x707` at a pin NID is ordinary `SET_PIN_WIDGET_CONTROL`. The vendor
  GPIO block is `0x790–0x792`.
* **Unsolicited responses:** Windows uses pin unsolicited responses for
  jack objects (`0x708`). Linux ZxR only enables the DSP widget's unsol.
* **Pin sense:** Windows reads `0xf09` for jack state; Linux ZxR only reads
  it in debugfs.
* **Pin widget control `0x707` / EAPD `0x70c`:** Windows runs a generic
  per-pin widget-control/EAPD loop from the INF pin config; Linux sets
  `0x707` explicitly on `0x0b/0x0f/0x10/0x11` and EAPD only on `0x0b`.
  Functionally close; the per-pin values for 5.1/7.1 were not fully
  reconstructed.
* **Relay state across mode changes:** Windows re-drives the three mute
  lines only in the HP branch and the conditional speaker branch; modes 1/2
  leave them alone. Linux always re-drives. Windows' HPLoad is independent.
* **Restore after suspend:** Linux re-applies `Output Select`/Direct pin in
  `zxr_bringup()` (`core.c:1675–1678`) but forces HPLoad low and does not
  reset the external DAC; Windows re-runs its codec init (pin 8 pulse) and
  keeps HPLoad as a property.

---

## 9. Uncertainty / open items

1. **`HeadphoneAlwaysDual = 1`** (INF generic default) makes the mode-3
   speaker branch skip its GPIO writes. The exact path used on a default
   ZxR install is unproven; a live Windows trace of HP↔Speakers on pin
   3/2/5 would settle P3/P4.
2. **`0x0f` (Port A “BackPanel HP”)** has no obvious jack on the ZxR card;
   Linux only mutes it. Whether it is the DBpro HP, a dummy, or a second
   ACM line is unknown.
3. **Vendor GPIO verb assignment** (`0x790/0x791/0x792` = data/mask/
   direction) is inferred from context, not proven. The pin numbers match
   the INF and Linux, so the practical mapping is solid.
4. **HPLoad policy**: the property handler sets it directly, but a generic
   output path (`+0x12c44`) can force it low. Whether Windows preserves
   600 Ω across an HP→Speakers→HP round trip needs a live trace.
5. **Jack debounce**: no fixed interval found in static code. Windows may
   rely on the pin-sense hardware's own debounce or on a timer set
   elsewhere.
6. **Windows 5.1/7.1 pin loop**: the per-pin enable/EAPD values for
   Center/LFE and Rear were not fully decoded; only the GPIO mute lines and
   DAC2PORT are reported here.
7. **`.hda` files**: confirmed PKCS#7 catalogs for effect DLLs; they carry
   no codec/pin data. Any per-board pin data is in `ctHda.inf` only.

---

## 10. Files/addresses index

| Item | Location |
|---|---|
| ZxR pin config | `ctHda.inf:741–758` |
| ZxR GPIO assignment | `ctHda.inf:816–830` |
| Generic `HeadphoneAlwaysDual` | `ctHda.inf:761` |
| DBpro → MSHDAudio | `ctHda.inf:65`, `140–230` |
| DirectOut names/physical mask | `ctHda.inf:1241–1242`, `975–982` |
| Windows GPIO descriptor parser | `ctHda.sys+0x20958` |
| Windows `SetGpio` / `GetGpio` | `+0x21020` / `+0x21228` |
| Standard HDA GPIO verbs | `+0x21107…+0x21208` |
| Vendor GPIO verbs | `+0x16414`, `+0x16484`, `+0x20fd3` |
| `SetOutputMode` | `+0x1ded8` |
| `UpdateOutputMode` | `+0x1e2ec` |
| Jack state machine | `+0x1d770` |
| Direct rate/reset | `+0x22410`, `+0x2260c`, `+0x22a..`, `+0x230..` |
| Init external-DAC reset | `+0x21c05` … `+0x21e15` |
| HPLoad setter | `+0x13859` |
| Linux GPIO control | `creative_zxr_core.c:40–42,339–363` |
| Linux HP sequence | `creative_zxr_seq.c:1095–1117` |
| Linux RCA sequence | `creative_zxr_seq.c:1119–1132` |
| Linux Direct HP sequence | `creative_zxr_seq.c:1150–1163` |
| Linux Direct clock | `creative_zxr_seq.c:1352–1375` |
| Linux pin4 init | `creative_zxr_seq.c:1510–1517` |
| Linux mute pins | `creative_zxr_seq.c:84–97` |
| Linux speaker pins | `creative_zxr_seq.c:1172–1187` |
| Linux apply/restore | `creative_zxr_core.c:840–873,898–1005,1675–1678,1758–1772` |

---

## 11. Wave-4 resolution — `HeadphoneAlwaysDual` and jack auto-switch

Status: static analysis resolved from the 2020 package; no Windows run.
This closes open item 1 in §9 and supersedes the “Windows auto-mutes”
wording in §1 item 5 for a **default** install.

### 11.1 What the INF actually sets

* `CodecConfig,HeadphoneAlwaysDual=1` is a global default
  (`ctHda.inf:753`); the ZxR section does not override it.
* `DriverSettings,HeadphoneMuteSpeaker` is **not written by the INF** at
  all. It is a control-panel policy, exposed by `CtHdaC64.DLL` as
  `HPJackMuteSpeaker` (and `HPJackOptimizeHP`, `JackStatus`, `JackInfo`).
* `DriverSettings,SpeakerMode=1` (`ctHda.inf:887`) is also separate.

### 11.2 Driver path (2020 `ctHda.sys`, RVA; absolute = RVA + 0x10000)

* `ctHda!0xc7a8` initialises the policy fields:
  - reads `HeadphoneMuteSpeaker` into `[codec+0x2c0]` (the local result is
    zeroed first, so an absent registry value becomes 0);
  - stores `HeadphoneAlwaysDual` in `[codec+0x2bc]`;
  - stores `SpeakerMode` in `[codec+0x294]`.
* The per-pin jack callback `ctHda!0xff28` reads pin sense, updates the
  present-pin mask `[codec+0x29c]`, and only then, at RVA `0x10078`, does:

  ```
  010078  cmp dword ptr [codec+0x18], 0        ; ZxR board type
  01007c  jne 01008f
  01007e  cmp dword ptr [codec+0x2c0], 0       ; HeadphoneMuteSpeaker
  010085  je  01008f
  010087  call ctHda!0xe984                    ; UpdateOutputMode -> SetOutputMode
  ```

* `HeadphoneAlwaysDual` is consulted inside SetOutputMode
  (`ctHda!0xe570`) only to choose the DAC2PORT/parameter `0x0d` mapping
  (`0x2bc` tests at RVAs `0xe5ad` and `0xe743`). It does not itself react
  to pin sense, and it does not create an automatic output switch.
* The relay branch still drives the selected/unselected amp lines, so
  “dual” is a DAC/mixer mapping, not “both amplifiers always live”.

### 11.3 Default Windows behaviour

On a default ZxR install (INF values only):

1. headphone presence is **reported** from pin sense (`0xf09`);
2. speakers are **not** auto-muted and the output is **not** auto-switched
   on plug/unplug, because `HeadphoneMuteSpeaker` is absent (= 0) and the
   only jack-triggered `UpdateOutputMode` call is gated on it;
3. `Output Select` / the control-panel speaker-headphone choice remains in
   charge;
4. “Mute speakers when headphones are connected” is the **opt-in**
   control-panel policy (`HPJackMuteSpeaker`), not the INF default.

This matches the manual, which tells the user to select the speaker or
headphone option in the Sound Blaster Z-Series Control Panel.

**Confidence:** high for “no auto-mute / no auto-switch by default” — the
INF omits `HeadphoneMuteSpeaker` and the sole jack-driven switch is gated
on it. Medium for the exact DSP/DAC2PORT meaning of “dual”; a Windows trace
of HP plug/unplug would settle the latter but cannot make the default
auto-mute, since the call site is provably skipped when the policy is 0.

### 11.4 Linux consequence (`v4-jack`)

Do **not** add an auto-mute. Keep the manual `Output Select`. Expose
read-only presence only:

* ALSA `Headphone Jack`, a read-only BOOLEAN backed by the ACM pin `0x10`
  `GET_PIN_SENSE` (`0xf09`), sampled three times 10 ms apart with a
  majority vote and cached for 250 ms;
* debugfs `jack`, showing the debounced ACM (`0x10`) and rear-HP (`0x0f`)
  pin sense and the raw response.

Neither path changes `Output Select`, DAC2PORT, any relay GPIO (including
the 600 Ω line) or the Direct path.
