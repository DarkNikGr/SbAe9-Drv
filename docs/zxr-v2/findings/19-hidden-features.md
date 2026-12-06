# HIDDEN-FEATURES — what the original ZxR driver and the Sound Blaster
# Command package can do that the Commander GUI never shows

Read-only audit. The only file written by this pass is this one. No Windows
binary was executed and no hardware was touched.

Sources on this machine:

* 2020 driver package:
  `release/SBZxRDriverInstaller_x/pf/Creative/Sound Blaster Z Series Driver/SBZZxRDriver/Driver/`
  (`ctHda.sys`, `CtHdaC64.DLL`, `CtHSvc64.EXE`, `CtHdAs64.DLL`, `CTHRFX64.dll`,
  `ctDco64.dll`, `ctHda.inf`, `ctHda.ini`).
* 2014 CD package:
  `cd/Audio/program files/Creative/Sound Blaster Z-Series/`
  (`Program/Driver/...`, `Sound Blaster Z-Series Control Panel/SBZ.exe`,
  `Interop.CtSndCr.dll`, `Sound Blaster Speaker Setup/SBSpkCal.exe`).
* Sound Blaster Command 3.4.98:
  `sbcommand_x/app/...`, `sbcommand_x/commonappdata/Creative/SBCommand/Product/ZxR/...`.
* Prior RE: `trace/COMMANDER-RE.md`, `trace/PANEL.md`, `trace/VERBS.md`,
  `trace/OURS.md`; our implementation in `/home/darknik/work/zxr-final` and
  `/home/darknik/work/sbc`.

Confidence tags: **[E]** directly observed in a binary, JSON, INF or trace;
**[D]** derived from a shown decode; **[?]** still needs a live trace, a
factory tool, or an A/B on hardware; **[I]** inherited from the prior RE and
not independently re-decoded in this pass.

Status words for "implemented by us": **yes**, **partial**, **no**, **n/a**
(not a ZxR feature, or impossible on Linux).

---

## 0. One-page result

1. **There is a second private IOCTL family in `ctHda.sys` that the shipped
   application never calls.** Besides `0x77774000`, the driver accepts the
   GpdHda family `0x4000A540`, `A544`, `A548`, `A54C`, `A550`, `A554`,
   `A558`, `A55C`, `A560` and `0x4000A600`. The `A600` handler is an
   11-opcode control interface (device info, lock, miniport calls). **[E]**
2. **`0x77774000` has a hidden second protocol.** A frame whose first byte is
   `0x20..0x2f` enters `sub_132F4` (VA `0x132F4`), a request dispatcher keyed
   on `(byte2 >> 1)` with a direction bit; anything else is handed to the raw
   SCP sender at `vtable+0x2E0`. The shipped app only uses the raw SCP side.
   The `0x20..0x2f` modules are not in either static SCP table. **[E]**
3. **The driver contains a complete Malcolm/8051 debug shell and self-test**
   (`help`, `ver`, `sfr`, `dmem`, `xmem`, `cmem`, `hci`, `apb`, `hda`, `pmu`,
   `eepr`, `i2c`, `flag`, `ctrl`, `log`, `pin`, `codec`, plus
   `----- Malcolm Test -----`, checksum and address-mismatch reporting).
   No shipped caller was found; the strings sit next to the
   GpdHda/factory interface, which is the likely entry point. **[E]/[?]**
4. **The 2020 ZxR driver exposes 27 SoundCore features but many parameters
   are never bound by the Commander UI**: Reverb (36), PitchShift (2), all
   three decoders, DTS Interactive NeoPC, `SpeakerEnhancement` presets,
   MicEQ preamp/centre/width, VoiceFX formants, AEC delay/auto, MicArray
   distance, the 8-channel side pair, `LineOutConfig`, line/mic input
   configuration, S/PDIF status/bit-perfect record, device configuration,
   multiplex I/O and the driver-side preset store. **[E]**
5. **The 2014 panel is a larger UI than the 2021 Commander.** It adds EAX
   Reverb, Mic Reverb, Speaker EQ preset selection (Headphones / Built-in /
   External), Speaker Polarity Test, Speaker Calibrator, Karaoke, THX
   TruStudio Pro, hardware/THX profiles, global hotkeys, profile
   import/export/avatars, miniviews, and demo pages. A few of those are
   product-gated and cannot work on a ZxR because the 2020 driver does not
   expose the feature; EAX Reverb, speaker EQ, calibration and polarity are
   backed by real driver/APO features. **[E]/[?]**
6. **`CTHRFX64.dll` is not just an APO wrapper.** It contains the effect
   classes `CReverbEfxMod`, `CPitchShiftEfxMod`, `CDTSNeoPCEfxMod`,
   `CMatrixEncoderEfxMod`, `CStereoSurround*`, `CSpeakerEQEfxMod`,
   `CCalibratorEfxMod`, `CEncoderEfxMod`, plus test/dump modules. These are
   host-side effects that the 2021 GUI does not expose for ZxR. **[E]**
7. **The INF/registry surface has optional and test settings the GUI never
   touches**: `EnableHDAPTestMode`, `EnableDolbyDecodeTesting`,
   `LineOutConfigOverWrite`, `SpeakerMode`, `SpeakerPseudoConfigAttrib`,
   `PcHNMicGain`, `EndpointNameOverwrite`, `EndpointCategoryOverwrite`,
   `OptiVolSettings`, `PMR1_PDSNS`, recovery counters and the ZxR GPIO map.
   **[E]**
8. **The device security descriptor grants world read/write**, so any local
   user can open the audio function device and send SCP frames to the DSP,
   including the hidden `0x94` memory/firmware requests. **[E]**
9. Our Linux driver/SBC already covers the visible ZxR audio path. The real
   capabilities we do **not** implement are the host-side/hidden effects
   (Reverb/Mic Reverb, Speaker EQ curves, PitchShift, DTS NeoPC), the hidden
   routing/monitor parameters, 7.1 virtualization, automatic calibration,
   driver-side presets/contexts, hotkeys and ASIO (ASIO is n/a on Linux).
   The rest is diagnostics/telemetry we deliberately do not need.

---

## 1. Hidden driver interfaces

### 1.1 IOCTL / control-code families

`ctHda.sys` (2020) image base `0x10000`; `.text` RVA `0x1000`, file `0x400`,
so **file offset = RVA - 0xC00** in `.text`.

| Interface | Code / entry | Evidence | GUI-visible? | Ours? |
| --- | --- | --- | --- | --- |
| Primary Creative control | `DeviceIoControl(0x77774000)` | `ctHda.sys` `cmp esi,0x77774000` at file `0x18F3` (VA `0x124F3`); user side `CtHdaC64.DLL` `mov edx,0x77774000` at file `0x2A385` (VA `0x42AF85`) | ordinary SCP yes; hidden `0x20..2f` no | yes (SCP ABI) |
| Second private family, explicit | `0x4000A600` | `ctHda.sys` `mov edx,0x4000A600` at file `0x18E6` (VA `0x124E6`), then `je` to handler `sub_101C4` (VA `0x201C4`, file `0xF5C4`) | **no** | no |
| Second private family, range | `0x4000A540`..`0x4000A560` (9 codes, step 4) | `ctHda.sys` handler `sub_1BD98` (VA `0x2BD98`, file `0x1B198`); `sub edx,0x4000A540` at file `0x1B1CC`; `mov eax,0x4000A560` at file `0x1B1B7` | **no** | no |
| GpdHda status strings | n/a | `ctHda.sys` `GpdHda.sys : IOCTL_GPDPALLOCATE_DMA_BUFFER` at file `0xE93D8`; `GPDHDA : STATUS_*` at `0xE9460`..`0xE9558` | no | no |
| KS-property DSP-memory handlers | `0x94/0x05`, `0x94/0x0B`, `0x94/0x0D`, `0x94/0x0F`, `0x94/0xBE` | `ctHda.sys` PAGE; see §1.5 | no | no |

The 2014 `ctHda.sys` has the same two families (`0x77774000` at file
`0x1759`; `0x4000A600` and `A5xx` handlers present). The 2020
`CtHdaC64.DLL` contains **only** `0x77774000`; no shipped DLL/EXE in either
package contains `0x4000A600` or `0x4000A5xx` (byte scan; see §6.2). **[E]**

The device security descriptor is `SDDL_DEVOBJ_SYS_ALL_ADM_RWX_WORLD_RWX_RES_RWX`
(`ctHda.inf` 2020 line 223):
`D:P(A;;GA;;;SY)(A;;GRGWGX;;;BA)(A;;GRGWGX;;;WD)(A;;GRGWGX;;;RC)`.
That is generic read/write to `WD` (Everyone) and `RC` (Restricted Code). Any
local process that can open the function device can issue the private IOCTLs
and the SCP transport. **[E]**

### 1.2 What `0x77774000` actually carries

The handler first checks `input[0]` (`ctHda.sys` VA `0x12562`, file `0x1962`):

* `input[0]` in `0x20..0x2F` → `sub_132F4` (VA `0x132F4`, file `0x26F4`):
  a hidden request dispatcher. It takes `module=input[0]`,
  `source=input[1]`, `dir=input[2]&1`, `request=input[2]>>1` and switches on
  the request. Observed cases are `0x11`..`0x17`, `0x1D` and `0x34`
  (VA `0x1334C`..`0x13786`); some paths call helpers at `0x16200`,
  `0x21C8C`, `0x21894`, `0x241E4`, `0x24534`. This is not the ordinary
  effect SCP path and is not used by the shipped app. **[E]**
* otherwise → the miniport's `SendScp` method at `vtable+0x2E0`, i.e. the
  ordinary SCP frame `module / 0x20 / (request<<1)|dir / nwords<<3 / data`.
  If the driver has a debug state, it also calls `sub_2BB44` (a debug/print
  helper) first. **[E]**

`CtHdaC64!0x42AF2B` computes the frame size as
`((input[3] >> 3) * 4) + 4`, rejects > `0x2000` bytes, and calls the IOCTL;
on success it copies the same number of bytes back. **[E]** (file `0x2A32B`).

The `0x20..0x2f` first-byte values are a third namespace, separate from the
effect tables (`0x95`/`0x96`), the source/routing modules
(`0x31`/`0x32`/`0x37`), and the firmware/test modules (`0x80`/`0x94`). No
shipped app/panel/DLL was found that sends them. **[E]**

### 1.3 `0x4000A600`: the 11-opcode control interface

Handler `sub_101C4` (VA `0x201C4`, file `0xF5C4`) reads `uint32 opcode =
input[0]` and switches 0..10. The map below is decoded from the branch
targets and the miniport vtable calls; the *names* are inferred and marked
[?] where they are not proven.

| Opcode | Action in `sub_101C4` | Evidence | Meaning |
| ---: | --- | --- | --- |
| 0 | returns `0xC0000001` | VA `0x202C5` | invalid / not supported |
| 1 | `lock add dword [dev+0xD8], 1` | VA `0x202B8` | acquire/reference |
| 2 | `lock add dword [dev+0xD8], -1` | VA `0x202AB` | release/dereference |
| 3 | fills output `+8` (byte), `+9` (byte), `+0xC`, `+0x10`, `+0x14`, `+0x18`, `+0x19` from miniport vtable `+0x40/+0x48/+0x38/+0x28/+0x20/+0x148/+0x158` | VA `0x20243`..`0x202A6` | device/capability info [?] |
| 4 | `miniport->vtbl[0x2A0](input+8)`; stores qword at out+8 | VA `0x20229` | pointer/size query [?] |
| 5 | `miniport->vtbl[0x60](byte input+8, dword input+0xC, dword input+0x10, ptr input+8)` | VA `0x202CF` | vendor/ChipIO command [?] |
| 6 | `sub_1B944(ptr)` then `miniport->vtbl[0x2B8]` | VA `0x20340` | DSP/control call [?] |
| 7 | `miniport->vtbl[0x2C8]` | VA `0x2032E` | control call [?] |
| 8 | `miniport->vtbl[0x2D0]` | VA `0x2031C` | control call [?] |
| 9 | `miniport->vtbl[0x10](ptr)` | VA `0x2030C` | object/close call [?] |
| 10 | `sub_1B944(ptr)` then `miniport->vtbl[0x2B8]` | VA `0x20369` | as 6 with different input [?] |

No shipped binary calls this code. It is the natural place for a factory or
diagnostic tool to reach the DSP without going through SoundCore. **[E]/[?]**

### 1.4 `0x4000A540`..`0x4000A560`: GpdHda property/verb family

Handler `sub_1BD98` (VA `0x2BD98`, file `0x1B198`) dispatches a contiguous
block of nine codes at 4-byte intervals. The branches call a GpdHda-style
object's vtable at `+0x20` (enumerate properties), `+0x28` (read), `+0x30`
(write), `+0x38` (get/set), `+0x40` (+ allocation), `+0x48`, `+0x50`,
`+0x58`. Output sizes include `0x24`, `0x34 + 0x10*N`, `0x44`, `0x14`,
`0x1C`.

| Code | Branch | Observed shape | Guess |
| --- | --- | --- | --- |
| `0x4000A540` | VA `0x2C1A1` | enumerate; output `0x34 + 0x10*N`; copies N×`0x10` records | property list / capability array [?] |
| `0x4000A544` | VA `0x2C139` | read via `+0x28`; output `0x24` | read property [?] |
| `0x4000A548` | VA `0x2C0D2` | write via `+0x30`; input byte; output `0x24` | write property [?] |
| `0x4000A54C` | VA `0x2C073` | get via `+0x38`; output `0x24` | get/set property [?] |
| `0x4000A550` | VA `0x2BF30` | `+0x40`; allocates two `0x10` objects; writes `0x44` | DMA buffer alloc / stream setup [?] |
| `0x4000A554` | VA `0x2BEB7` | frees two pointers, calls `+0x48` | free / teardown [?] |
| `0x4000A558` | VA `0x2BE68` | `+0x50`; output `0x14` | status/query [?] |
| `0x4000A55C` | VA `0x2BE11` | `+0x58`; input dword, output `0x1C` | command [?] |
| `0x4000A560` | VA `0x2C222` | `+0x20` + allocation path | enumerate/alloc [?] |

The `GPDHDA : STATUS_*` and `IOCTL_GPDPALLOCATE_DMA_BUFFER` strings show this
is the GpdHda helper layer, not a Creative-specific audio API. It is not used
by the app, the panel, the ASIO DLL or the service. **[E]**

### 1.5 SCP modules and requests the GUI never sends

Frame: byte 0 module, byte 1 source (`0x20` host, `0x00` kernel), byte 2
`(request<<1)|direction`, byte 3 `nwords<<3`, then IEEE-754/uint32 words.
Evidence for the framing is in `ctHda.sys` (e.g. `0x96/0x3C` at file
`0x1F79`: `mov byte [rsp+0x31],0x20`, `mov byte [rsp+0x30],0x96`,
`or cl,0x78` = request `0x3C`) and in `CtHdaC64`'s two static tables
(file `0x7CA90`, 56 × `0x1C`, and file `0x7D0B0`, 42 × `0x1C`; see
`COMMANDER-RE §3.2/§3.3`). **[E]/[I]**

| Module / request | Payload | Where sent | GUI-visible? | Ours? |
| --- | --- | --- | --- | --- |
| `0x20`..`0x2F` / `0x11`..`0x17`, `0x1D`, `0x34` | variable; request-specific handlers | hidden branch of `0x77774000`, `sub_132F4` (VA `0x132F4`, file `0x26F4`) | no | no |
| `0x96/0x3C` | float 0 | post-load DSP headroom; `ctHda.sys` file `0x1F79` (VA `0x12B79`) | no | yes |
| `0x31/0x00` | float `0x40000000` (2.0) | What U Hear source; file `0x1FB7` (VA `0x12BB7`) | no | yes |
| `0x32/0x00` | float `0x40000000` | speaker source; file `0x1FED` (VA `0x12BED`) | no | yes |
| `0x32/0x02`, `0x32/0x04` | float dB trims (0 / −3.3 / −3.3) | per-DAC speaker trims; `ctHda.sys` VA `0x1EE3C`/`0x1EE89` (file `0xE23C`/`0xE289`) | no | partial |
| `0x32/0x06` | float ratio | ADC/gain path; `ctHda.sys` VA `0x1EDEE` (file `0xE1EE`) | no | partial |
| `0x37/0x01..0x03` | int/float | ADC capture path setup; `ctHda.sys` VA `0x1EF74` etc. | no | partial (capture path) |
| `0x37/0x08`, `0x37/0x10` | float 0 = full mix, 1.0 = off | mic monitor loopback; `ctHda.sys` VA `0x1EF7B` (file `0xE37B`) and `0x240EE`/`0x24182` | yes via Monitor | yes |
| `0x37/0x23` | float 0 | DSP route rebuild companion; `COMMANDER-RE`/trace | no | yes (observed) |
| `0x80/0x00`, `0x80/0x01` | 0/1, float | DSP route/effect init; `ctHda.sys` VA `0x23E87`, `0x24086` | no | partial |
| `0x80/0x05`, `0x80/0x3D` | float `1.0` | speaker/output route; `ctHda.sys` VA `0x15B42`/`0x15B95` | no | partial |
| `0x80/0x0A`..`0x0D` | DMA channel / state / 1.0 | firmware image load and route rebuild; `COMMANDER-RE §4.2`, `zxr-final` firmware notes | no | yes (our FLS engine) |
| `0x94/0x00` | dword 2 | DSP memory/port setup; `ctHda.sys` VA `0x2B42A` (file `0x1A82A`) | no | no |
| `0x94/0x05` | up to 64 B + header | DSP memory write (HDA test mode); VA `0x11145A` (file `0xFE664`) | no | no |
| `0x94/0x0B` | 64 B | DSP memory/firmware write; VA `0x110F92` (file `0xFE192`) | no | no |
| `0x94/0x0D` | 32 B | DSP memory/firmware write; VA `0x1110A8` (file `0xFE2A8`) | no | no |
| `0x94/0x0F` | 16 B read | DSP memory read; VA `0x111191` (file `0xFE391`) | no | no |
| `0x94/0xBE` | 1 word = 1 | enter/commit test mode; VA `0x11143B` (file `0xFE63B`) | no | no |
| `0x96/0x3A` | float 0/1.0 | output mute around speaker/effect batches; user-side `CtHdaC64` (see `PANEL.md` §2.1) | no | yes |
| `0x96/0x27`, `0x28`, `0x2F`, `0x30`, `0x37`, `0x38` | float | side L/R level/polarity/delay in the 8-ch headphone block; trace `boot2.jsonl`/`PANEL.md` §2.1 | no | no (6-ch only) |
| `0x95/0x1C`..`0x23`, `0x24`..`0x2B` | float Hz/width | MicEQ centre/width; static table, `PANEL.md` §2.2 | no | no |
| `0x47/0x00` | float 0/1 | Noise Reduction companion; `creative_zxr_infx.c:148` (ours) | no | yes |
| `0x8F/0x01` | float | Speaker EQ bypass attenuation; table entry 36; `ctHda.sys`/`CtHdaC64` | no (only 0) | partial (boot 0) |
| `0x30/0x09`, `0x10`, `0x11`, `0x18`, `0x19`, `0x20` | `1` + `−200` pairs | unknown transition burst; `CtHdaC64` file `0x458A3` etc., `PANEL.md` §2.3 | no | no |

Notes:

* The three `0x96/0x17`+`0x96/0x19` triplets in the 56-entry table are the
  inter-speaker / headphone / stereo X-Bass variants; the GUI stores one
  global value. We implement one global pair. **[E]/[I]**
* The 56-entry table contains `0x8F/0x01` at index 36 and `0x96/0x20`
  (CenterEQ) at index 37; the 2021 GUI does not expose CenterEQ. **[E]**
* `0x94` is the firmware/memory path used by the driver's own
  `EnableHDAPTestMode` property and by the 2014/2020 boot code. It is **not**
  in either static table and is not the same as the `0x80/0x0A..0D`
  handshake our driver implements. The request *meanings* in the table are
  inferred from the handler sizes and the test-mode gate; the byte-level
  `0x94` protocol is not decoded. **[E]/[?]**

### 1.6 ChipIO / HDA verbs / BAR2 / PMU / PLL / ASI

**None of the register/GPIO/debug interfaces in §1.6-1.8 is exposed by the
Commander GUI.** They are driver-internal or factory/diagnostic.

`ctHda.sys` immediate scan (`.text`, all `imm32` operands) gives the
following register/verb set. Addresses are BAR2/ChipIO offsets as used by
`creative_ext_write*`; verbs are HDA codec verbs on widget `0x15`/`0x16`.
Evidence: instruction VAs below (2020 `ctHda.sys`).

| Address | Access / value | Evidence (VA) | Meaning | Ours? |
| --- | --- | --- | --- | --- |
| `0x320` | GPIO control/echo | `0x2740B`, `0x27661`, `0x11502A` | ZxR GPIO command register | yes |
| `0x300`, `0x308`, `0x310`, `0x340` | data/status windows | `0x190D2`, `0x1BF5B`, `0x2728D`; `0x10F0C6`; `0x1A0D1` | ChipIO data/status | partial |
| `0x702` | HIC post-read | `0x19787`, `0x2491E`, `0x24F8B` | vendor HIC read | yes |
| `0x703` | DSP init | `0x18EBC` | `VENDOR_DSPIO_DSP_INIT` | yes |
| `0x704` | DSPIO status | `0x24AD1` | DSP status | yes |
| `0x705`, `0x706` | ChipIO status/control | `0x189E7`, `0x18AB5`, `0x1873D` | status/control | yes |
| `0x707` | 8051 data write | `0x16CF8`..`0x19AEB` | `VENDOR_CHIPIO_8051_DATA_WRITE` | yes |
| `0x708`, `0x709` | 8051 IRAM write/read | `0x18B28`, `0x187CF` | IRAM access | yes |
| `0x70A` | CT extensions enable | `0x18F45`, `0x18FC1` | `VENDOR_CHIPIO_CT_EXTENSIONS_ENABLE` | yes |
| `0x70B` | PMU/PLL window | `0x27C9A`, `0x27CD0` | PLL/PMU | yes |
| `0x70C` | PLL/PMU write | `0x19666`, `0x1F76E`, `0x27E46`, `0x10F9BF` | `VENDOR_CHIPIO_PLL_PMU_WRITE` | yes |
| `0x70D` | 8051 address low | `0x188FE`, `0x19518`, `0x19630`, `0x199C4`, `0x19AA3` | `VENDOR_CHIPIO_8051_ADDRESS_LOW` | yes |
| `0x70E` | 8051 address high | `0x18926`, `0x199E5`, `0x19AC4`, `0x19B99` | `VENDOR_CHIPIO_8051_ADDRESS_HIGH` | yes |
| `0x70F` | flag set | `0x18E10`, `0x28CCC` | `VENDOR_CHIPIO_FLAG_SET` | yes |
| `0x710`, `0x711`, `0x712`, `0x713` | parameter/port alloc | `0x19244`, `0x26620`, `0x2666E`, `0x22B57` | ChipIO params/ports | yes |
| `0x715`, `0x716`, `0x717`, `0x718` | parameter by id/value | `0x21A74`, `0x21A00`, `0x21BF9`, `0x19293` | `PARAM_EX_ID_SET` / `VALUE_SET` | yes |
| `0x71C`..`0x71F` | pin config writes | `0x1884A`, `0x18865`, `0x18882`, `0x1889F` | HDA pin config | yes |
| `0x724`, `0x725` | ASI/clock | `0x19F1B`, `0x22506` | ASI control (verb `0x725=0x82`) | yes |
| `0x727`..`0x72D` | DSP/pin config | `0x284D7`..`0x28775` | vendor pin/DSP setup | yes/partial |
| `0x189000`, `0x189010`, `0x18902C`, `0x189030` | clock descriptors | `0x22486`, `0x224A5`, `0x22566`, `0x1C060` | I2S clock/rate descriptors | yes (AE-9/7 path) |
| `0x18A020` | `0x03`/`0x43`/`0x83` | `0x22D92`, `0x233EF`, `0x23543`, `0x2388A` | SRC clock 48/96/192 k | yes |
| `0x18B008` | bit 3 pulse/clear | `0x1A829`, `0x1FE1F`, `0x1FE37` | stream-engine hold | yes |
| `0x18B014` | bits `0x4F`/`0xB0` | `0x1C89B`, `0x1C8F9`, `0x1C9D6` | DSP output port enable/disable | no [?] |
| `0x18B030` | bits 3 (SNSP) / 4 (PDSNS) | `0x1AA3F` (else), `0x1A9EA` (PDSNS) | PMR1 power | yes (bit 4) |
| `0x18B034` | bits `0x1A`/`0xE5` | `0x1C85D`, `0x1C941`, `0x1C956` | DSP port clock/control | no [?] |
| `0x18B050` | bits `0x3F`/`0xC0` | `0x1C8B2`, `0x1C916`, `0x1C9A6` | DSP port control | no [?] |
| `0x18B060` | `0x3F` | `0x1C983` | DSP port mask | no [?] |
| `0x18B098`/`0x18B09C` | per-stream IDs | `0x1731B` | DSP stream/port mapping | no [?] |
| `0x18B0A4` | bit 1 set/clear | `0x1A774`, `0x1C4A7` | chip control | yes (AE-9 path) |
| `0x18B430` | bit `0x20` | `0x1C887`, `0x1C8D8`, `0x1C9C3` | DSP port enable | no [?] |

PMU/PLL: the driver writes register/value pairs through `0x70C`/`0x70D`
(`0x49=0x88`, `0x70D=0x49`, `0x70C=0x88` is the board PLL sequence; our
driver uses the same verbs; `creative_zxr_seq.c:684`). **[E]**

ASI: the ZxR INF maps `AsiBClkPin=0`, `AsiSyncPin=1`, `AsiSDO0Pin=2`,
`AsiMClkPin=3`, `AsiSDO1Pin=5` (`ctHda.inf` lines 797-801). These are the
I2S lines to the external DACs. The four `*_SelPin = 0xFFFFFFFF` entries
(lines 808-811) are deliberately disabled muxes; note the duplicate
`FPHPCenterLFE_SelPin` at lines 808 and 810 (an INF quirk, harmless). **[E]**

### 1.7 GPIO pins (ZxR)

| Pin | INF key / value | Command integer | Function | Ours? |
| ---: | --- | ---: | --- | --- |
| 0 | `ExternalDACReset_Pin = 0x00010000` | `0x00010000` | external DAC reset | partial |
| 1 | `HPLoad_SelPin = 0x00010001` | `0x00010001` | 600 Ω relay | yes |
| 2 | `Front_MutePin = 0x02010002` | `0x02010002` | front amp mute | yes |
| 3 | `Surround_MutePin = 0x02010003` | `0x02010003` | surround amp mute | yes |
| 4 | `ExternalDAC_192KSR_SelPin = 0x00010004` | `0x00010004` | external DAC 192 k range | yes |
| 5 | `HP_MutePin = 0x02010005` | `0x02010005` | headphone amp mute | yes |
| 0/1/2/3/5 | ASI pins | n/a | I2S BClk/Sync/SDO0/MClk/SDO1 | yes (route) |
| n/a | `FPHPCenterLFE_SelPin`, `RearLineMicFPMic_SelPin`, `FPMicFPAux_SelPin = 0xFFFFFFFF` | n/a | disabled muxes | n/a |

Evidence: `ctHda.inf` 2020 lines 796-811. Register is `ZXR_GPIO_CTL 0x320`;
the value echoes the command (our `creative_zxr_core.c:450-455`). **[E]**

### 1.8 Malcolm debug shell, self-test, factory/test modes

`ctHda.sys` contains a full ASCII/UTF-16 command table and a self-test. The
same strings are in the 2014 and 2020 builds. This is not a GUI feature.

| Item | Evidence (2020 `ctHda.sys` file offset) | Notes |
| --- | --- | --- |
| Command table | `help` at `0xEE488`, `ver` `0xEE4B5`, `sfr` `0xEE520`, `dmem` `0xEE555`, `xmem` `0xEE589`, `cmem` `0xEE5BE`, `hci` `0xEE5EC`, `apb` `0xEE634`, `hda` `0xEE669`, `pmu` `0xEE69E`, `eepr` `0xEE6D7`, `i2c` `0xEE705`, `flag` `0xEE737`, `ctrl` `0xEE769`, `log` `0xEE7A6`, `pin` `0xEE7DC`, `codec` `0xEE81A` | read/write 8051 SFR/data/xdata/code, HCI, APB, HDA, PMU/PLL, I2C EEPROM; pin-sense toggle; codec state; job-queue high-water mark |
| Help/format strings | `0xEE8B0` `Supported commands:`, `0xEE8CE` `Unknown command "%s"`, `0xEE8E5` `Malcolm f/w build: %s %s`, `0xEE900` `Malcolm h/w build: 20%02bx/...` | firmware/hardware identification |
| I2C usage | `0xEE968`..`0xEE9B0` | `i2c wr`, `i2c rd`, `i2c target`, `i2c mode` |
| Self-test | `0xF72C2` `----- Malcolm Test -----`, `0xF72E9` `*** FAIL ***`, `0xF7223` `checksum (0x%04X) should be (0x%04X)`, `0xF7249`/`0xF7267`/`0xF7286` `mismatch at address (...)` | boot-time or factory firmware verification |
| Test flag | `EnableHDAPTestMode` UTF-16 at file `0xE8F48`; read from `DriverSettings` (`DriverSettings` UTF-16 at `0xE8D90`); xref VA `0x1113F4` | when set, property path sends `0x94/0xBE=1` and `0x94/0x05` 64-byte write (`0xFE63B`, `0xFE664`) |
| Dolby test flag | `EnableDolbyDecodeTesting` at `0xE90D0`; xref VA `0x112303` | guards a Dolby decode test path [?] |
| Bugcheck import | `KeBugCheckEx` | crash path; not a feature |

The debug console cannot be reached from any shipped app/panel/DLL found in
these packages. Its presence next to the GpdHda status strings and the
`0x4000A5xx`/`0x4000A600` handlers makes the GpdHda/factory interface the
likely entry point. **[E]/[?]**

Calibration is not a separate command family: the driver exposes
`SpeakerCalibrator` level/invert/delay parameters (`0x96/0x21..0x36`) and
stores defaults under `CalibDelay`; the 2014 panel/`SBSpkCal.exe` provide the
measurement UI. There is no `0x96` "start calibration" request in either
static table. **[E]**

No registry log-level/verbosity flag was found. Windows logging is
`DbgPrint`/`OutputDebugStringA` plus the optional test flags above; there is
no equivalent of our `debug`/`verb_log`/`mmio_log` module parameters. **[E]**

### 1.9 COM/ISoundCore surface the GUI does not use

`CtHdaC64.DLL` exposes more than `Get/SetParamValue`:

| Method / event | Evidence (2020 `CtHdaC64.DLL` file offset) | GUI use | Ours? |
| --- | --- | --- | --- |
| `GetContext`, `SetContext`, `GetContextInfo`, `EnumContexts` | `0x8AB3C`, `0x8AB57`, `0x8AC28`, `0x8AAF8` | internal; contexts `Standard=1`, `Entertainment=2`, `Karaoke=4`, `THX2=8` | no |
| `RegisterEventCallback` | `0x91070` | app callbacks | no |
| `eEvent_ContextChange`, `ParamChange`, `ConfigChange`, `External`, `FeatureRequery` | `0x90F10`..`0x90F8C` | async notifications | no (we poll) |
| `EnumFeatures`, `GetParamInfo`, `GetParamValue`, `SetParamValue`, `GetParamValueEx`, `SetParamValueEx` | `0x8B54C`, `0x8FFB4`, `0x8FFE0`, `0x90014`, `0x90D96`, `0x90DCA` | normal path | yes, via ALSA |
| Preset store: `EnumPreset`, `EnumAllPresets`, `ActivePreset`, `SavePreset`, `RemovePreset` | e.g. `0xC6D8` `EnumPreset`, `0xCF18` `Reverb EnumPreset`, `0xCED0` `Reverb SavePreset` | only built-in EQ presets in 2021 | partial (EQ enum only) |
| `GetHardwareInfo` (`EndpointId`/`AdapterId`) | `eHardwareInfoType` in `Interop.CtSndCr`; string use in panel | product identify | no |
| Registry store `Software\Creative Tech\CtHdaCtl\`, `SoundCorePresets`, `EndpointPreset.xml`, `CtHdaPreset.xml`, `Defaults\VEN_...` | `0xDEE0`, `0xDF08`, `0xE000`, `0x15B40`, `0xB040`, `0xB7D8` | driver-side presets/context defaults | no |

The driver builds a 27-feature table at runtime; the feature definitions and
XML preset blob are in `CtHdaC64` (see §6.5). The COM context is a namespaced
parameter store: the same feature/param can have different defaults per
context (`Standard/Entertainment/Karaoke/THX`). The 2021 app calls
`SetContext` only from `SoundCoreRepository::RestoreDefault` (context 3 =
Standard|Entertainment), so the UI never exposes context switching. **[E]**

---

## 2. App features and parameters that exist in the model but are not on the
## ZxR GUI

### 2.1 2021 SB Command: keys that point at parameters the ZxR driver does not expose

The app's 99-entry attribute dictionary is built in
`Creative.Platform.Devices.dll` `SoundCoreDeviceConfigCenter::.ctor`
(RVA `0x19E0C`, file `0x1800C`); the feature/param enums are in
`Interop.CtSndCr.dll`. The 2020 driver's actual counts come from the 27
feature records at `CtHdaC64.DLL` file `0x7A150..0x7ACB0` (§6.5).

| App key | Target | Driver count | Result | Ours? |
| --- | --- | ---: | --- | --- |
| `CMSSModeAttributeId` | `0x10000001/2` | 2 (0..1) | absent; no Normal/Wide/UltraWide mode | no |
| `DialogAdvantageModeAttributeId` | `0x10000002/2` | 2 (0..1) | absent; no Off/Normal/Balanced/DialogFocus | no |
| `SvmPlusModeAttributeId` | `0x10000004/3` | 3 (0..2) | absent; no Plus mode | no |
| `DACFilterAttributeId`, `DACFilterEnumerable*` | `0x01000001/21,22` | 20 (0..19) | absent; no DAC filter/rolloff | n/a for ZxR |
| `RolloffFilterSelect` (enum) | `0x01000001/20` | 20 (0..19) | absent | n/a |
| `FirmwareVersionString`/`Ex` | `0x01000001/24,25` | 20 (0..19) | absent; firmware page cannot read it | no (firmware embedded) |
| `AutoSleepMode` | `0x01000001/26` | 20 (0..19) | absent | n/a |
| `BluetoothDeviceInfo` | `0x01000001/23` | 20 | absent | n/a |
| `StereoDirectParameterId` | `0x01000002/7` | 6 (0..5) | absent; Direct is `SpeakerConfig` mode | yes (via SpeakerConfig) |
| `SPDIFOutDirectParameterId` | `0x01000002/10` | 6 | absent | no (not needed) |
| `SpeakerHRTFParameterId` | `0x01000002/17` | 6 | absent | no |
| `MultiplexOutputFeatureId`/`ParameterId` | `0x01000002/18,19` | 6 | absent (the app puts them on ProcessingControl, but the driver has no such params) | no |
| `DolbyIndicatorParameterId` | `0x40000001/4` | 4 (0..3) | absent | no |
| `DDLiveFeatureId` | `0x50000003` | only `0x50000001` | absent; obsolete DDL feature only | partial (ffmpeg bridge) |
| `SBXMasterOnOff` | `0x60000001/7` | 7 (0..6) | absent; app uses `THXMasterOnOff` (2) | yes (software gate) |
| `MicBoostFeatureId` | `0x01000007` | feature absent | app falls back to endpoint/HDA amp | yes (`Mic Gain`) |
| `HWProfileControl` | `0x01000003` | feature absent | THX/HW profile page dead | n/a |
| `KaraokeControl` | `0x60000002` | feature absent | Karaoke page dead | n/a |
| `CalibrationFeatureId` | not in 99 dictionary [?] | SpeakerCalibrator present | automatic room calibration page not wired in AE9 | no (manual controls only) |
| `FirmwareFeatureId`, `FirmwareUpdateStartParameterId`, `FirmwareFactoryResetParameterId` | not in 99 dictionary [?] | no firmware feature | firmware/update tab hidden | no (not needed) |
| `SpeakerEqFeatureId`, `SpeakerEqPresetFileAttributeId` | likely `0x10000080` [?] | 5 params | driver exposes preset params, ZxR package has no curve files | partial |
| `HeadphoneGainFeatureId`, `HeadphoneGainSaveFeatureId` | [?] | 600 Ω via Malcolm 16 | key not in ZxR dictionary | yes (via `ACM 600 Ohm Gain`) |
| `DeviceEQFeatureId`, `DeviceEQParameterId` | [?] | none | headphone-profile EQ only on other products | n/a |
| `NonEssentialLEDParameterId` | `0x70000040/4` | no LED feature | no ZxR LED | n/a |
| `UAC2AttributeId` | `0x70000100/4` | no Miscellaneous feature | no ZxR UAC2 switch | n/a |

Evidence for the key strings: `us_Creative.Platform.Devices.txt` offsets
`0x11D5` (`SpeakerEqFeatureId`), `0x5306` (`StereoDirectParameterId`),
`0x53E0` (`UAC2AttributeId`), `0x5654` (`DialogAdvantageModeAttributeId`),
`0x56D0` (`SvmPlusModeAttributeId`), `0x58D7` (`CMSSModeAttributeId`),
`0x5CE1` (`MultiplexOutputParameterId`), `0x5DCF` (`DeviceEQFeatureId`),
`0x6001` (`HeadphoneGainFeatureId`), `0x6671`
(`FirmwareVersionParameterId`), `0x6719`
(`FirmwareFactoryResetParameterId`), `0x7A5E` (`DACFilterAttributeId`),
`0x7AC2` (`DolbyIndicatorParameterId`), `0x7AF6`
(`SPDIFOutDirectParameterId`), `0x7B2A` (`SpeakerHRTFParameterId`),
`0x7C10` (`DDLiveFeatureId`), `0x7C30` (`MicBoostFeatureId`),
`0x7C86` (`NonEssentialLEDParameterId`), `0x843D`
(`CalibrationFeatureId`). **[E]**

### 2.2 Driver parameters the 2021 GUI never binds

These are **present in the 2020 ZxR driver** (feature record counts from
§6.5) but have no 2021 UI. The 2014 panel sometimes had a control.

| Feature | Params present | GUI binding | Ours? |
| --- | --- | --- | --- |
| `MalcolmDeviceControl` 0x01000001 | 0 `LineOutConfig`, 1 `LineMic1Config`, 2 `LineMic2Config`, 4 `SPDIFIn_Status`, 5 `SPDIFIn_BitMatchedRecord`, 6 `HeadphoneJack_MuteSpeaker`, 7 `OptimizeHP`, 8/9 `JackInfo/Status`, 10/11 `DeviceConfiguration/Enum`, 12/13 `Enum/MultiplexInput`, 14/15 `Enum/MultiplexOutput`, 18 `EnumAssociatedDevices`, 19 `HeadphoneOutputSelect` | only output, 600 Ω, jack presence, optical source | partial |
| `ProcessingControl` 0x01000002 | 4 `VIPSourceSelect`, 5 `MasterSampleRate`; 1/2 physical/size; 3 enum | no | partial |
| `DirectMonitorControl` 0x01000005 | 0 LineIn1, 2 FPMic1, 3 FPAux1, 4 LineIn2, 5 Mic2, 6 Enum source | only mic monitor | partial |
| `EfxMasterControl` 0x60000001 | 0/1/3/4 THX/VIP feature state, 5 VIP master | Scout and SBX only | partial |
| `DecoderDolbyDigital` 0x40000001 | 0 DynamicRange, 1 ProLogic, 2 4dBGain, 3 DD-EX | no decoder page | no |
| `DecoderDTS` 0x40000002 | 0 DTS-ES | no | no |
| `DecoderDolbyTrueHD` 0x40000004 | 0 DRC enable, 1/2 level cut/boost, 3 ref dialog, 4 lossless-only | no | no |
| `EncoderDTSInteractive` 0x50000002 | 1 NeoPC enable, 2 mode, 3 gain | encoder page only on/off | no |
| `Reverb` 0x30000001 | 36 params (room, decay, reflections, reverb, echo, pan, presets) | 2014 `EAXReverbPage`; 2021 no page | no |
| `PitchShift` 0x30000002 | Enable, ShiftFactor | 2014 `ctpitchshiftctrl.xaml`; 2021 no | no |
| `SpeakerEnhancement` 0x10000080 | 2 `EnumPreset`, 3 `EnumPresetV2`, 4 `Preset` | only enable/bypass | no |
| `SpeakerCalibrator` 0x10000100 | 7/8 Side level, 15/16 Side invert, 23/24 Side delay, 0 CenterEQ; public enum also has 256 `MaxSpeakerDistance` | 6 main channels, no side/CenterEQ | partial |
| `VIP_MicEQ` 0x20000040 | 1 Preamp, 10..17 centre, 18..25 width, 256..259 presets | 8 band gains only | partial |
| `VIP_VoiceFX` 0x20000001 | 1..8 formant/pitch/envelope/quiver/contour | presets only | partial |
| `VIP_MicArray` 0x20000020 | 1 MicDistance | enable + wedge only | no |
| `VIP_AEC` 0x20000008 | 1 Acoust_DelayMs, 2 AutoDelay | enable only | no |
| `GraphicEQ` 0x10000010 | 256 Enum, 258 Active, 259 Save, 260 Remove | 10 static presets only | partial |
| `ProductInfo` 0x01000004 | 0 GUID | no | no |

### 2.3 2014 panel pages/dialogs that the 2021 Commander does not have

`SBZ.exe` is a .NET assembly (CLR data directory `0x8200`, `mscoree`
import), 368 TypeDefs. Page/dialog class names are in the `.text` string
region `0x90781..0x913AA`; XAML pack URIs and UI strings are in `#US`
(offsets below). Many pages are product-gated by the features the driver
enumerates, so some cannot appear on a ZxR even in 2014.

| 2014 page / dialog | Evidence | Driver feature needed | On ZxR? | Ours? |
| --- | --- | --- | --- | --- |
| `THXTruStudioProPage` | class `0x90BCE`; `#US 0x275D` XAML; `#US 0x392F` title | CMSS/Dialog/SVM/Crystalizer/XBass (present) | yes (branding only) | partial (SBX effects) |
| `THXDemoPage` | class `0x90781`; `#US 0x7AC` XAML; WMA `0x5B7`/`0x5F3` | CMSS etc. | yes (demo content) | no (not needed) |
| `EAXReverbPage` | class `0x90EA3`; `#US 0x4B89` XAML; `#US 0x39F1` title | `Reverb` 0x30000001 (present) | yes [?] | no |
| `MicReverb` controls | `SBZ.exe` method strings `0xA4B5A` `MicReverbSavePreset`, `0xA4DD1` `MicReverbRoomLevel`, `0xA4E04` `MicReverbDecayTime` | `Reverb` (present) / `MicReverb` 0x30000004 (absent) | partial [?] | no |
| `EAX3` page/presets (`Amphitheater`, `JazzClub`, `OperaHall`, …) | `SBZ.exe` `0x9160E` `etPresetEAX3`, `0x9AAD8` `InitializeEAX3`, `0x9AAFB` `SelectEAXPresets` | `EAX3` 0x10000800 (absent) | no | n/a |
| `KaraokePage` | class `0x9134A`; `#US 0xAB1D` XAML; `#US 0xAA3D` "Received Karaoke Master Volume" | `KaraokeControl` 0x60000002 (absent) | no | n/a |
| `HWProfilePage`, `HWProfileInfoDialog*`, `ResetHWProfileDialog` | classes `0x90BE2`, `0x90F0D`; `#US 0x280B`, `0x4363`, `0x5BBE` | `HWProfileControl` 0x01000003 (absent) | no | n/a |
| `SpeakerCalibratorPage` | class `0x913AA`; `#US 0xAFBD` XAML; `#US 0xAF37` info | `SpeakerCalibrator` (present) | yes | partial (6 ch manual) |
| `SpeakerPolarityTestPage` | class `0x9137C`; `#US 0xAE0D` XAML; `#US 0xAC89` etc. | SpeakerCalibrator inverts (present) | yes | partial (switches, no wizard) |
| `SpeakerConfigMultiPage` (7.1 virtual/EX, stereo direct 192) | `#US 0x3B63` `resStrStereoDirect192kHz`; `#US 0x3B0D` `resStr71VirtualSurround`; `#US 0xD06D` XAML | `SpeakerConfig` + APO `CStereoSurround*` | partial [?] | partial (5.1 only) |
| `AdvanceFeaturesPage` (Direct info, S/PDIF in/out direct, high-power amp) | class `0x90EB1`; `#US 0x4D53` XAML; `#US 0xA42B` DirectMode, `0xA491` SPDIFIn, `0xA5D5` HighPowerAmp | Malcolm 9/10 + Processing 9/10/11; high-power pin absent on ZxR | partial (Direct info only) | partial |
| `JackSetupPage` / `RetaskDialog` | classes `0x90E80`, `0x90980`; `#US 0x4961` XAML; `#US 0x3E65` `DoNotShowJackConfigDlg` | `LineMic*Config`, `Multiplex*`, `JackInfo` (present) but no ZxR mux | no/partial [?] | no |
| `MicLineInPage` (ANC, mic config source/type) | `#US 0xCF9F` XAML; `#US 0xCE7F` ANC strings; `#US 0xB8D1` config source | `ANC` 0x1000B000 / `MicrophoneConfig` 0x01000006 (absent) | partial [?] | partial |
| `MicEQDialog` | class `0x90B68`; `#US 0x2505` XAML | `VIP_MicEQ` (present) | yes | partial (8 bands) |
| `HotKeyDialog` + `CTHotkey` library | class `0x90DFA`; `#US 0x4487` XAML; `CTInitHotkey` `0x9783F` | app-level, no driver feature | yes | no |
| `ExportToDeviceDialog`, profile import/export, avatars | classes `0x90E8E`, `0x`; `#US 0x8722` XAML; `AllowImportExportProfile` | app data only | yes | partial (JSON profiles) |
| `Miniview*`, `THXEffectWindow`, `ProfilePage`, `MixerPage`, `EqualizerPage` | type list above; XAML `0xA83F`, `0xBF87`, etc. | app UI | yes | partial |
| `NewUpdateDialog`, auto-update, web-page dialog | class `0x90E51`; `#US 0x8530` XAML; `CheckSoftwareUpdate` `0xBB6C4` | app update | yes | n/a |
| `CrystalVoiceDemoPage`, `SBUpgradeDemoPage`, `SBGamingDemoPage` | classes `0x90D13`, `0x90B45`, `0x90B57` | demo content | yes | no (not needed) |
| `ApolloEightPage` | class `0x90E14` | other product (`ApolloEight`) | no | n/a |

Evidence for the 2014 UI strings: `us_SBZ.txt` offsets above; class-name
strings in `SBZ.exe` at the listed file offsets. **[E]**

### 2.4 Hidden APO effect modules in `CTHRFX64.dll`

`CTHRFX64.dll` is registered as the render APO for the ZxR endpoints
(`ctHda.inf` lines 992-1013; CLSID `CTRFX_PREMIX_CLSID`
`{5744DC59-B983-4575-8236-42096876B1B9}`, `CTRFX_POSTMIX_CLSID`
`{F875396E-0155-489c-AFF0-AD31DBE848CA}`, `CTHMLX_PREMIX_CLSID`
`{A34C5889-8A8C-439c-BB42-69FC81EE0BED}`). Its COM classes are the host-side
effects; the 2021 GUI only drives a subset (SBX/EQ through the driver; the
APO is still in the chain).

| Class / node | Evidence (file offset) | Feature | Ours? |
| --- | --- | --- | --- |
| `CReverbEfxMod`, `EFXNODE_REVERB` | `0x1DF620`, `0x1DF658`; node `0x20264B` | room/EAX reverb | no |
| `CPitchShiftEfxMod`, `EFXNODE_PITCHSHIFT` | `0x1DF958`, `0x1DF998` | pitch shift | no |
| `CDTSNeoPCEfxMod`, `EFXNODE_CMSS_DTSNeoPC` | `0x1DF6E0`, `0x1DF720` | DTS NeoPC upmix | no |
| `CMatrixEncoderEfxMod`, `EFXNODE_THX_MATRIXENCODER` | `0x1DFA88`, `0x1DFAC8` | DDL/DTS matrix encode | no (ffmpeg bridge) |
| `CSpeakerEQEfxMod`, `EFXNODE_THX_SPEAKEREQ` | `0x1DFB58`, `0x1DFB98` | speaker EQ curves | no |
| `CCalibratorEfxMod`, `EFXNODE_THX_CALIBRATOR` | `0x1DFEB0`, `0x1DFEF0` | speaker calibration | partial (manual) |
| `CStereoSurround3EfxMod`/`2`/`EfxMod`, `EFXNODE_STEREO_SURROUND_FIXED` | `0x1E0340`, `0x1E1A90`, `0x1E1AC0` | virtual surround | partial (SBX Surround) |
| `C5D1SideTo5D1RearEfxMod`, `C5D1RearTo5D1SideEfxMod` | `0x1E03C0`, `0x1E0440` | 5.1 side/rear swap | no |
| `CAudioPositionEfxMod` | `0x1E0808` | audio position | no |
| `CMultiBandEQEfxMod`, `CParametricEQEfxMod`, `CGraphicEQEfxMod` | `0x1DF5B0`, `0x1DFC98`, `0x1DF...` | extra EQ types | partial (graphic EQ) |
| `CBassBoost`, `CBassBoostMixer*` | `0x1E1D70`, `0x1E17D0` | small-speaker bass boost | no |
| `CEncoderEfxMod`, `EFXNODE_ENCODER_DDLIVE`, `EFXNODE_ENCODER_DTS` | `0x1E...`; nodes `0x2029EC`, `0x202A10` | DDL/DTS encoder | partial (ffmpeg) |
| `CTestmixEfxMod`, `CDataDumpEfxMod` | `0x1DF748`, `0x1E06D8` | test mix / audio dump | no |
| `CNoiseReductionEfxMod`, `CAECEfxMod`, `CVoiceFXEfxMod`, `CSVMEfxMod` | class list | mic effects | yes (driver DSP) |
| `CMicBeamEfxMod`, `CMicBeamPlusEfxMod` | class list | mic array | partial (Voice Focus) |
| `CLimiterEfxMod`, `CDCOffsetRemovalEfxMod`, `CFixedSrEfxMod`, `CAsrcEfxMod`, `CGossetSmithSRCEfxMod` | class list | utility blocks | n/a |

Evidence: `CTHRFX64.dll` strings at the listed offsets; class list from
`strings` (`C*EfxMod`) and `EFXNODE_*`. **[E]**

Data-dump/test evidence: `Dump_%d_Mod%d[%dCh][0x%x][%dHz]` at
`0x16F4F0`, `%c:\DumpData\%s.raw` at `0x174830`,
`%c:\DumpData\%s.wav` at `0x174AF0`, `APOINFO_HW_TEST` at `0x201878`,
`EFXNODE_TESTMIX` at `0x2026DB`, `EFXNODE_THX_TESTMIX` at `0x202750`.
**[E]**

### 2.5 Separate drivers/apps in the package, hidden from Commander

| Component | Evidence | What it adds | Ours? |
| --- | --- | --- | --- |
| `CtHdAs64.dll` ASIO driver | `Creative SBZ Series ASIO Device` `0x2B60`; `FIDD_ASIOCP_MALCOLM` `0x2C27`; channels `WUH Center/Sub`, `WUH Rear L/R`, `WUH Front L/R`, `Spdif In/Out`, `Line In`, `Mic`, `Front/Rear/Center/Sub` (`0x2C48`..`0x2D80`); `Latency`/`BitDepth`/`SampleRate`/`Internal Clock` `0x2D80..0x2DA8`; registry `Software\Creative Tech\CtHdAsio\` `0x3DD8` | native low-latency ASIO 2.x, all inputs/outputs, control panel | n/a on Linux (ALSA/JACK/PipeWire) |
| `SBSpkCal.exe` speaker setup | `SOFTWARE\Creative Tech\Sound Blaster Speaker Setup\Speaker Map` UTF-16 `0x74508`; `CREATIVE_SB_SPEAKER_CALIBRATOR` `0x74BF4`; `Speaker Setup Console` `0x74E34`; uses `CTAudEp.dll` and `WaveFile\tone.wav`, `noise.wav`, `lfenoise.wav`, `toneswp.wav` | guided speaker level/delay measurement, saved speaker map | partial (manual, no auto measurement) |
| `CtHSvc64.EXE` | `CMmEndpoint::Init()`, `MSSpeakerSync`, endpoint retry/sleep; `ctHda.ini` `-i/-u/-b` | background endpoint monitor/sync | no (not needed) |
| `CtHdaCtl` COM | `CtHdaMgr Class` `0x87989`; `ISoundCore` | programmatic control of every feature/param | no (ALSA is our API) |

The ASIO DLL and the speaker-setup app are installed/run outside the
Commander UI, so the GUI never shows them. **[E]**

---

## 3. Registry / INF / .reg settings

### 3.1 `DriverSettings` (2020 `ctHda.inf` 881-936; ZxR at 926-936)

| Value | Default | Where | What it changes | Ours? |
| --- | --- | --- | --- | --- |
| `SupportedMultiplexInputs` | `7` global, `1` ZxR | 882, 929 | number of selectable inputs | partial |
| `SupportedMultiplexOutputs` | `3` global/ZxR | 883, 928 | number of selectable outputs | partial |
| `SupportDriveBay` | `1` global, `0` ZxR | 884, 927 | drive-bay endpoint | yes (absent) |
| `MultichannelBasicRatesOnly` | `1` global, `2` ZxR | 885, 930 | restrict multichannel rates | yes |
| `LineOutConfigOverWrite` | `1` | 886 | force `LineOutConfig` (ignore the device value) | hardcoded |
| `SpeakerMode` | `1` | 887 | boot speaker/headphone mode | hardcoded |
| `SpeakerConfigAttrib` | `0x4B` | 891 etc. | supported speaker-config bitmask | yes (5 layouts) |
| `SpeakerPseudoConfigAttrib` | (driver string only) | `ctHda.sys` UTF-16 `0x1C970` | pseudo/7.1 config attribute | no |
| `PcHMicGain` | `0x0C` (12) | 892 etc. | front-panel mic gain default | partial |
| `PcHNMicGain` | (driver string only) | `ctHda.sys` UTF-16 `0x1CAE0` | headphone-mic gain | partial |
| `DoCodecRecovery` | `0` | 926 | enable/disable codec recovery | different |
| `CodecRecover_*`, `I2SRecovery_*` | runtime counters | `ctHda.sys` UTF-16 `0x1D0F0..0x1D280` | recovery telemetry | n/a |
| `MSSpeakerSync` | `0` | `%CtHdaCtlInfo%` 934 | Windows speaker sync | n/a |
| `CalibDelay\FrontLR` | `0xC6` (198 µs) | 911 etc. | default delay | yes |
| `CalibDelay\CSubLR`, `RearLR` | `0xDC` (220 µs) | 935-936 | ZxR base delays | yes |

The driver's UTF-16 string table confirms the parser reads
`SpeakerConfigAttrib`, `SpeakerPseudoConfigAttrib`,
`SupportedMultiplexInputs/Outputs`, `SupportDriveBay`,
`MultichannelBasicRatesOnly`, `PcHMicGain`, `PcHNMicGain`,
`SpdifOutSource`, `LineOutConfig`, `LineOutConfigOverWrite`, `SpeakerMode`,
`HeadphoneMuteSpeaker`, `EnableSpdif2Out`, `UseSpdifInPin`,
`SpdifRxBiasEnable`, `DMicEnable` (`ctHda.sys` `0x1C920..0x1D920`). **[E]**

### 3.2 `CodecConfig` and ZxR GPIO map (2020 `ctHda.inf` 752-879)

Global:

* `HeadphoneAlwaysDual=1`, `PortA10KOhmLoad=1`, `LineOutMaxVolume=0`,
  `LineOutExMaxVolume=0` (753-756).
* ZxR `UseSPDIFDAC=1`, `UseI2SDAC=1`, `UseAltDACMapping=0`,
  `AltDACMapping=0xff010200` (834-837).
* ZxR GPIO map at 797-811 (see §1.7).
* ZxR `PMR1_PDSNS=1` (879); other boards `PMR1_SNSP=0` (873-877).
* `AltMiniportName_LineOut=LineOutEx` (871).
* `LineOutEx2..5_MaxVolume=-1 dB` (840-863) for the non-ZxR boards.
* `AntiPop_MutePin=0`, `ExternalDACReset_Pin=0x00010000`,
  `FP_DetectPin` absent for ZxR, `FPHPCenterLFE_SelPin=0xFFFFFFFF` etc.

The 2014 INF has the same ZxR block but also Recon3D `11020013..18`
entries (126-136, 768-786) that the 2020 INF drops. **[E]**

### 3.3 `PinConfig` (2020 lines 666-750; ZxR 733-750)

ZxR pin config values:

* `Config_0B=0x01047110` front L/R; `Config_0C=0x414510f0` S/PDIF out
  disabled; `Config_0D=0x014510f0` digital out; `Config_0E=0x41c520f0`
  S/PDIF in disabled; `Config_0F=0x0122711f` rear-panel HP;
  `Config_10=0x01017111` center/LFE or front HP; `Config_11=0x01017114`
  line/mic 2 / rear L/R; `Config_12=0x01a271f0` line in 1;
  `Config_13=0x908700f0` What U Hear.
* `ConfigEx` values 2/4/6/5/2/4/0x83/0x51/0 are the association/sequence
  bytes.

This is the HDA pin default table; the GUI never exposes it. Our driver
configures the same pins through its init sequence. **[E]**

### 3.4 Power, volume and endpoint properties

| Setting | Value | Evidence | Meaning | Ours? |
| --- | --- | --- | --- | --- |
| `PowerSettings\ConservationIdleTime` | `0` | INF 662 | no conservation idle | n/a |
| `PowerSettings\PerformanceIdleTime` | `0` | 663 | no performance idle | n/a |
| `PowerSettings\IdlePowerState` | `0` | 664 | D0 only | different |
| `VolumeSettings\LineIn1Topo_Mute_*` | 0 | 940-943 | line-in unmuted | yes |
| `VolumeSettings\LineIn1Topo_Volume_*` | `0xFFFFFC00` | 942-943 | signed `-1024`; unit [?] | yes |
| `VolumeSettings\Mic1Topo_Boost_*` | `0x001E0000` (30 dB) | 945-946 | mic boost | yes |
| `VolumeSettings\Mic1Topo_Volume_*` | `0x00030000` (3 dB) | 949-950 | mic capture | yes |
| `EP\0 PKEY_AudioEngine_OEMFormat` | WAVEFORMATEXTENSIBLE bytes | 962/967/971/976 | endpoint default formats | partial |
| `EP\0 PKEY_AudioEngine_PhysicalSpeaker` | `0x3F` / `0x3` | 972/977 | speaker mask | yes |
| `EP\0 PKEY_AudioEngine_FullRangeSpeaker` | `0x8` / `0x3` | 973/978 | full-range mask | partial |
| `EP\0 CTPKEY_SOUNDCORECTL_REDIRECT` | `1` | 1032 | DirectOut endpoint redirect | yes (explicit Direct Output) |
| `FX\0` APO CLSIDs/processing modes | see 992-1013 | 992-1013 | host APO chain | no |

The `Security` line 223 is also part of this surface.

### 3.5 Optional test/debug values not in the INF

These are read from `DriverSettings` if a tool/user creates them; they are
not installed by default.

| Value | Type | Evidence | Effect | Ours? |
| --- | --- | --- | --- | --- |
| `EnableHDAPTestMode` | DWORD | `ctHda.sys` UTF-16 `0xE8F48`; read at VA `0x1113F4` | enables the `0x94/0xBE` + `0x94/0x05` property path | no |
| `EnableDolbyDecodeTesting` | DWORD | `0xE90D0`; read at VA `0x112303` | enables Dolby decode test path [?] | no |
| `EndpointNameOverwrite` | string | `0xE9008`; use at `0x2B1A1` | rename endpoint | no |
| `EndpointCategoryOverwrite` | DWORD/string | `0xE9038`; use at `0x2B233` | endpoint category | no |
| `EndpointPostDestroyDelay` | DWORD | driver string | delay after endpoint destroy | no |
| `OptiVolSettings` | blob | UTF-16 `0x1DCE0`; use at `0x2996A`/`0x299AE` | per-endpoint optical volume | no |
| `EnableSpdif2Out` / `SpdifOutSource` / `UseSpdifInPin` / `SpdifRxBiasEnable` | DWORD | UTF-16 `0x1D500`/`0x1CC50`/`0x1D880`/`0x1D8A0` | optical routing/bias | partial |
| `DspLoaded`, `LoadImage`, `DSPRecoveryCount` | state | UTF-16 `0x1CB10`/`0x1CB50`/`0x1CD00` | firmware load state/recovery | partial |
| `EnableDolbyDecodeTesting` | DWORD | above | test | no |

### 3.6 COM/preset registry

* `HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Creative Tech\CtHdaCtl\`
  (driver) and `Software\Creative Tech\CtHdaCtl\` (user) — `CtHdaC64`
  `0xDF08`/`0xDEE0`.
* `SoundCorePresets` / `CtHdaPreset.xml` / `EndpointPreset.xml` — `0xE000`,
  `0xB040`, `0x15B40`.
* `Defaults\VEN_%04X&DEV_%04X&SUBSYS_%8X` — `0xB7D8`.
* `%08x\CalibDelay` — `0xB980`.
* Context defaults: `SoundCoreFeatDefSettings` contains four `eContextID`
  blocks (`Standard`, `Entertainment`, `Karaoke`, `THX`) with per-endpoint
  mute/volume/balance/mic-boost defaults (`CtHdaC64` file `0xE160`; XML
  `SoundCoreFeatDefSettings` at `0xE160`, ends `0x15B1A`). The same
  feature/param can therefore have different stored values per context.
  **[E]**
* 2014 `SOFTWARE\Creative Tech\Sound Blaster Speaker Setup\Speaker Map` —
  `SBSpkCal.exe` UTF-16 `0x74508`; `SBSpkCal` also uses
  `CREATIVE_SB_SPEAKER_CALIBRATOR` (`0x74BF4`).
* 2014 ASIO: `Software\Creative Tech\CtHdAsio\` — `CtHdAs64.dll` `0x3DD8`.
* `CtHdaSvc` service settings under the same key; `ctHda.ini` lines 73-90
  install/uninstall `CtHdaSvc` and `CtHdAs*`.
* `Lang/cthdaeng.reg` is only localized `MediaCategories` names
  (`Speaker/Headphone`, `Headphone`, `SPDIF-Out`, `Line-In`, `Line-In 2`,
  `Microphone`, `Microphone 2`, `Digital-In`, `What U Hear`, `Auxiliary`,
  `Microphone Array`, `Digital Output`, `HDMI In`, `Headset (Mic)`) and
  node names (`Volume`, `Mute`, `Microphone Boost`). It contains no audio
  routing or DSP setting. **[E]**

---

## 4. Driver-side paths that run without a GUI command

| Path | Evidence | What happens | Ours? |
| --- | --- | --- | --- |
| Boot DSP load | `LoadImage`/`DspLoaded` strings; `CtHdaC64` firmware blob; `0x80/0x0A..0D` handshake; `0x94` path | download firmware, handshake, verify checksum, log `DSPRecoveryCount` | yes (ctefx.bin; Windows pair opt-in) |
| Boot post-load defaults | `0x96/0x3C=0`, `0x31/0=0x40000000`, `0x32/0=0x40000000`, speaker block, `0x8F/0x01=0` | sets DSP headroom/sources/route | yes |
| Boot PMR1 | `0x18B030` bit 4 PDSNS read-modify-write; `0x18B008` hold bit | power/stream engine state | yes (bit 4) |
| Cold-boot SCP burst | `trace/boot_scp.txt`: 168 frames / 332 words, `src=0x00` for `0x80/0x0A..0C`, `src=0x20` for effects | full DSP initialization | yes (our sequence) |
| Jack detection | `GET_PIN_SENSE 0xF09` on ACM HP; `HeadphoneAlwaysDual=1`; `HeadphoneJack_MuteSpeaker=0` | reports presence; default does not auto-switch | yes (read-only) |
| Runtime output change | GPIO 2/3/5, pin 1/4, DAC2PORT `0x0D=0x24/0x21`, `0x80/0x04` | relay/DAC routing | yes |
| D0/D3 and adapter power | `PcRegisterAdapterPowerManagement`, `PcRequestNewPowerState`, `PowerSettings` | suspend/resume, codec power | yes |
| Codec recovery | `DoCodecRecovery=0` for ZxR; `CodecRecover_*` counters | retry codec if enabled | different |
| Optical/DBpro | `SpdifOutSource`, `EnableSpdif2Out`, `UseSpdifInPin`, `SpdifRxBiasEnable`, `SpdifOut*Pin`; DBpro probe/retry | optical in/out, rear RCA in | yes |
| Hotkeys | 2014 `CTHotkey` library (`CTInitHotkey` `0x9783F`, `HotKeyDialog`); no driver path | global Scout toggle | no |
| Telemetry | `Creative.Platform.Analytics.dll` (`GoogleAnalyticsTracker`, `SendEvent` `0x166D`, `TrackerId` `0xF53`) | app usage telemetry | no (not needed) |
| Crash/dump | `CTHRFX64` `Dump_%d...`/`DumpData`/`CDataDumpEfxMod`; `ctHda.sys` `KeBugCheckEx` | APO audio dump, bugcheck | no (not needed) |
| Firmware update | no firmware-update UI in 2020/2014 packages; `CtHdaC64` only loads embedded image; 2021 `FirmwareFeatureId` absent on ZxR; `SBCDProducts.json` gives ZxR only an app `UpdateURL`, no `Firmware` block (unlike G6) | no user flashing | n/a (embedded) |
| Context/preset events | `SetContext`, `eEvent_ContextChange`, `RegisterEventCallback`; `SoundCorePresets` | app-level context/preset notifications | no |
| Service | `CtHSvc64.EXE` `CMmEndpoint`, `MSSpeakerSync`, endpoint retry; `ctHda.ini` `-i/-u/-b` | background endpoint monitor | no (not needed) |

---

## 5. Prioritised "worth adding"

### (a) Real audio/feature capability we lack

1. **Reverb / EAX Reverb / Mic Reverb.** Driver has `Reverb` (36 params);
   the 2014 panel has `EAXReverbPage` and Mic Reverb controls; CTHRFX has
   `CReverbEfxMod`. The 2021 GUI has no page. Our driver/SBC has no reverb.
   Best implemented in userspace (PipeWire filter or SBC/DSP) because the
   XRAM/DSP effect is not in the 56/42 tables.
2. **Speaker EQ curves ("Fine-tuned for Headphones / Built-in / External").**
   Driver has `SpeakerEnhancement` params 2/3/4; 2014 panel has
   `cboxSpeakerEQ` and `SetCurrentSpeakerEQ`; CTHRFX has
   `CSpeakerEQEfxMod`/`EFXNODE_THX_SPEAKEREQ`. The ZxR package has no
   `SpeakerEqConfigs` directory and our driver only has the bypass bit.
   The curves are the missing data, not the control.
3. **Speaker calibration wizard and automatic room calibration.** 2014
   `SpeakerCalibratorPage` and `SBSpkCal.exe`; the 2021 Framework has
   `CalibrationPageViewModel` but AE9 never instantiates it. Our driver has
   manual 6-channel level/distance/polarity; no guided/auto measurement.
4. **Side pair (7.1) speaker level/invert/delay and CenterEQ.** Driver
   `SpeakerCalibrator` has params 7/8, 15/16, 23/24 and CenterEQ 0; we only
   expose 6 channels and no CenterEQ. `0x96/0x20` is decoded but the
   Above/Below encoding is still unknown (`PANEL.md` O2).
5. **CMSS mode, Dialog+ mode, SmartVolume Plus mode.** Driver lacks the
   params; only enable/level/mode as described. This is a real difference in
   the effect's behavior, not just UI.
6. **VoiceFX advanced parameters and standalone PitchShift.** Driver has
   the eight formant/pitch/envelope/quiver/contour params and `PitchShift`
   enable/shift; 2021 GUI only offers presets. Our SBC only has presets.
7. **MicEQ preamp, centre frequencies, widths and driver presets.** Driver
   has 30 params; we expose enable + 8 gains. The centre/width values are
   currently firmware defaults.
8. **MicDistance, AEC acoustical delay/auto-delay, and direct-monitor of
   line-in/front mic/aux.** Driver has these; we only expose wedge angle,
   AEC enable and mic monitor.
9. **`LineOutConfig` modes (MultiChannel / StereoDualHP / Pseudo71) and
   line/mic input configuration.** Driver has `LineOutConfig` param 0 and
   `LineMic1/2Config`; the INF forces the default. This could enable
   simultaneous speakers+headphones or a pseudo-7.1 layout. Our driver has
   only the three output modes.
10. **7.1 virtual / stereo-surround fixed / 5.1 side↔rear swap.** APO
    `CStereoSurround*`, `C5D1*`; 2014 `SpeakerConfigMultiPage`. Our SBC
    has SBX Surround and 5.1 but no explicit 7.1 virtual modes.
11. **DTS NeoPC / encoder NeoPC modes.** Driver `EncoderDTSInteractive`
    params 1-3; APO `CDTSNeoPCEfxMod`. Our encoder is a plain ffmpeg
    AC-3/DTS bridge, no NeoPC upmix.
12. **Driver-side preset save/remove and contexts.** `GraphicEQ`/`Reverb`/
    `VoiceFX`/`MicEQ` preset params 256-260 and `SetContext`; our SBC uses
    app JSON, not the driver store. Lower priority, but it is what makes the
    2014 panel's preset list work.
13. **Global hotkeys (Scout toggle).** 2014 `CTHotkey`; our SBC has none.
    App-level, easy to add.
14. **Profile import/export/avatars and miniview.** 2014 app data; our SBC
    has JSON profiles but not import/export/avatar. Cosmetic.
15. **Automatic speaker calibration / `SBSpkCal.exe`.** The standalone
    tool is shipped on the CD and uses CTAudEp + WAV tones; whether it can
    drive a ZxR is unproven. If it can, it is a ready-made measurement
    workflow. **[?]**

### (b) Diagnostics / telemetry we deliberately do not need

* Malcolm debug shell (`help/ver/sfr/dmem/xmem/cmem/hci/apb/hda/pmu/eepr/
  i2c/flag/ctrl/log/pin/codec`), self-test/checksum, register dumps.
* `EnableHDAPTestMode`, `EnableDolbyDecodeTesting`, `0x94` memory access,
  `0x4000A600`/`0x4000A5xx` factory interfaces.
* CTHRFX `CTestmixEfxMod`, `CDataDumpEfxMod`, `DumpData\*.wav/raw`,
  `APOINFO_HW_TEST`, `EFXNODE_TESTMIX`.
* Google Analytics (`SendEvent`, `TrackerId`), cloud/SXFI/login, product
  registration, app auto-update.
* `CtHSvc64` endpoint monitor, `MSSpeakerSync`, endpoint overwrite/rename.
* Crash/bugcheck path, APO dump, recovery counters.

These are useful for reverse engineering and field diagnostics, but they are
not end-user audio features.

### Negative results (do not re-spend time)

* No `DeviceIoControl` code other than `0x77774000` in either
  `CtHdaC64.DLL`; the GpdHda codes exist only in `ctHda.sys`.
* No SCP module/request beyond the 56 playback and 42 VIP table entries for
  the normal effects; the extra entries are the driver-only modules listed
  in §1.5.
* The 2020 driver table has no `EAX3`, `EAXEnvironment`, `SimpleSurround`,
  `HWProfileControl`, `KaraokeControl`, `MicReverb`, `Mic2Reverb`,
  `VIP_Silencer`, `EffectsProfile`, `DeviceControlPermission`, dual-mic,
  ANC or MicrophoneConfig feature. Those pages/settings are dormant on ZxR.
* No user-accessible firmware update/flash path was found; the firmware is
  embedded in `ctHda.sys`/`CtHdaC64` and loaded by the driver. The 2021
  `SBCDProducts.json` has no `Firmware` block for ZxR.
* No service-mode page, factory page or "secret" tab was found in the 2021
  AE9/Framework assemblies. The test/diagnostic surfaces are the driver
  console, the GpdHda IOCTLs, the APO test/dump modules and the 2014 panel.
* No ZxR LED/lighting feature: the driver has no `LEDControl`/lighting
  feature and the package has no ZxR LED device.
* No separate "start calibration" SCP request; calibration is parameter
  storage plus the app/tool measurement loop.
* No registry log-level/verbosity value; Windows logging is DbgPrint.

---

## 6. Reproduction commands

All commands are read-only. Helper scripts can live under `/tmp/opencode`.
`python3` has `pefile 2024.8.26`, `dnfile 0.18.0`, `dncil`, `capstone 5.0.7`.

### 6.1 PE mapping helpers

2020 `ctHda.sys`: image base `0x10000`, `.text` RVA `0x1000` / file `0x400`,
so **file = RVA − 0xC00** in `.text`; **VA = RVA + 0x10000**.

2020 `CtHdaC64.DLL` / `CTHRFX64.dll`: image base `0x400000`, `.text` RVA
`0x1000` / file `0x400`, so **file = VA − 0x400000 − 0xC00**.

`ctHda.sys` PAGE: RVA `0xFF000` / file `0xFC200`.

### 6.2 IOCTL scan

```bash
python3 - <<'PY'
import struct, glob, os
for f in glob.glob('/home/darknik/work/zxr-v2-win/release/SBZxRDriverInstaller_x/'
                   'pf/Creative/Sound Blaster Z Series Driver/SBZZxRDriver/Driver/AMD64/*'):
    if os.path.isdir(f): continue
    d=open(f,'rb').read()
    for v in (0x77774000,0x4000a600,0x4000a540,0x4000a560):
        b=struct.pack('<I',v); i=d.find(b)
        if i>=0: print(os.path.basename(f),hex(v),hex(i))
PY
```

Expected: `ctHda.sys` `0x4000a600` at `0x174b`/`0x18e7` and `0x77774000`
at `0x18f5`; `CtHdaC64.DLL` only `0x77774000` at `0x2a386`.

### 6.3 Disassemble the `0x4000A600` handler

```bash
python3 - <<'PY'
import pefile
from capstone import *
f=('/home/darknik/work/zxr-v2-win/release/SBZxRDriverInstaller_x/pf/Creative/'
   'Sound Blaster Z Series Driver/SBZZxRDriver/Driver/AMD64/ctHda.sys')
pe=pefile.PE(f); ib=pe.OPTIONAL_HEADER.ImageBase
s=[x for x in pe.sections if x.Name.startswith(b'.text')][0]
d=s.get_data(); md=Cs(CS_ARCH_X86,CS_MODE_64)
for i in md.disasm(d[0xF1C4:0xF1C4+0x200], ib+0x101C4):
    print('%08x %-20s %s %s'%(i.address,i.bytes.hex(),i.mnemonic,i.op_str))
PY
```

### 6.4 Disassemble the `0x94` frames

```bash
python3 - <<'PY'
import pefile
from capstone import *
f=('/home/darknik/work/zxr-v2-win/release/SBZxRDriverInstaller_x/pf/Creative/'
   'Sound Blaster Z Series Driver/SBZZxRDriver/Driver/AMD64/ctHda.sys')
pe=pefile.PE(f); ib=pe.OPTIONAL_HEADER.ImageBase
s=[x for x in pe.sections if x.Name.startswith(b'PAGE')][0]
d=s.get_data(); md=Cs(CS_ARCH_X86,CS_MODE_64)
for rva in (0x100f92,0x1010a8,0x101191,0x10143b,0x10145a):
    print('====',hex(ib+rva))
    for i in md.disasm(d[rva-s.VirtualAddress:rva-s.VirtualAddress+0x60],ib+rva):
        print('%08x %-20s %s %s'%(i.address,i.bytes.hex(),i.mnemonic,i.op_str))
PY
```

### 6.5 Feature table / parameter counts

```bash
python3 - <<'PY'
import pefile,struct
cases=[('/home/darknik/work/zxr-v2-win/release/SBZxRDriverInstaller_x/pf/Creative/'
        'Sound Blaster Z Series Driver/SBZZxRDriver/Driver/AMD64/CtHdaC64.DLL',0x7a150,27),
       ('/home/darknik/work/zxr-v2-win/cd/Audio/program files/Creative/'
        'Sound Blaster Z-Series/Program/Driver/AMD64/CtHdaC64.DLL',0x78150,27)]
for f,base,cnt in cases:
    pe=pefile.PE(f); ib=pe.OPTIONAL_HEADER.ImageBase; d=open(f,'rb').read()
    def va2f(va):
        for s in pe.sections:
            rva=va-ib
            if s.VirtualAddress<=rva<s.VirtualAddress+s.Misc_VirtualSize:
                return rva-s.VirtualAddress+s.PointerToRawData
    def cstr(va):
        o=va2f(va)
        if o is None: return ''
        e=d.find(b'\0',o)
        if e < 0: return ''
        return d[o:e].decode('ascii','replace')
    for i in range(cnt):
        off=base+i*0x70
        print(hex(off),hex(struct.unpack_from('<Q',d,off)[0]),
              struct.unpack_from('<I',d,off+0x18)[0],
              cstr(struct.unpack_from('<Q',d,off+8)[0]))
    if base == 0x78150:
        off=0x78d20
        print('extra',hex(off),hex(struct.unpack_from('<Q',d,off)[0]),
              struct.unpack_from('<I',d,off+0x18)[0],
              cstr(struct.unpack_from('<Q',d,off+8)[0]))
PY
```

Expected 2020: 27 records from `0x7a150` to `0x7acb0` (DeviceControl 20,
ProcessingControl 6, ProductInfo 1, Direct Monitor 7, … Reverb 36,
PitchShift 2, decoders, encoders, EfxMaster 7). 2014: the same at
`0x78150..0x78cb0` plus `PrivateEfxXBass` `0xffff0000` 6 params at
`0x78d20`; `SpeakerEnhancement` is 2 params in 2014 and 5 in 2020.

### 6.6 Strings / debug console / test flags

```bash
SYS='/home/darknik/work/zxr-v2-win/release/SBZxRDriverInstaller_x/pf/Creative/Sound Blaster Z Series Driver/SBZZxRDriver/Driver/AMD64/ctHda.sys'
strings -a -t x "$SYS" | grep -E 'Malcolm Test|checksum|Supported commands|PMU/PLL|HDA log|pin senses|8051'
strings -a -el -t x "$SYS" | grep -E 'EnableHDAPTestMode|EnableDolbyDecodeTesting|DriverSettings|EndpointName|OptiVol|PMR1|SpeakerPseudo'
```

Expected: `Malcolm Test` `0xF72C2`, `checksum` `0xF7223`, console table
`0xEE488`+, `EnableHDAPTestMode` `0xE8F48`, `EnableDolbyDecodeTesting`
`0xE90D0`.

### 6.7 Managed assemblies

```bash
cd /tmp/opencode/cmdre
python3 listtypes.py <AE9.dll> | grep -iE 'Page|Dialog|ViewModel'
python3 usdump.py <AE9.dll> us_AE9.txt
python3 disasm.py <Devices.dll> 'SoundCoreDeviceConfigCenter::.ctor'
python3 dump2.py <Interop.CtSndCr.dll> ctsndcr.txt
```

For the 2014 panel:

```bash
python3 - <<'PY'
import dnfile
f=('/home/darknik/work/zxr-v2-win/cd/Audio/program files/Creative/'
   'Sound Blaster Z-Series/Sound Blaster Z-Series Control Panel/SBZ.exe')
pe=dnfile.dnPE(f); md=pe.net.mdtables
for r in md.TypeDef.rows:
    n=str(r.TypeName)
    if any(k in n for k in ('Page','Dialog','Window','ViewModel')):
        print(n)
PY
```

`SBZ.exe` is .NET (CLR `0x8200`, `mscoree` import), 368 TypeDefs; the page
class names are in the `0x90781..0x913AA` string region and the `#US` strings
at the offsets quoted in §2.3. The `#US 0x...` values are **#US heap
offsets** printed by `usdump.py`, not file offsets.

### 6.8 INF / REG

```bash
INF='/home/darknik/work/zxr-v2-win/release/SBZxRDriverInstaller_x/pf/Creative/Sound Blaster Z Series Driver/SBZZxRDriver/Driver/ctHda.inf'
grep -nE 'DriverSettings|CodecConfig|PinConfig|PowerSettings|Security|PMR1|HPLoad|LineOutConfig|SpeakerMode' "$INF"
sed -n '881,936p' "$INF"   # DriverSettings
sed -n '796,811p' "$INF"   # ZxR GPIO
sed -n '733,750p' "$INF"   # ZxR pin config
```

### 6.9 Evidence index (quick)

| Claim | Evidence |
| --- | --- |
| `0x77774000` / `0x4000A600` | `ctHda.sys` file `0x18F3`/`0x18E6`; `CtHdaC64` `0x2A385` |
| GpdHda family | `ctHda.sys` handler `0x1B198`; status strings `0xE93D8` |
| `0x94` memory path | PAGE file `0xFE192`, `0xFE2A8`, `0xFE391`, `0xFE63B`, `0xFE664` |
| 27-feature table | `CtHdaC64` `0x7A150..0x7ACB0`; 2014 `0x78150..0x78D20` |
| Debug console/self-test | `ctHda.sys` `0xEE488`+, `0xF72C2`, `0xF7223` |
| Test flags | `0xE8F48`, `0xE90D0`; xrefs `0x1113F4`, `0x112303` |
| Security world RW | `ctHda.inf` line 223 |
| ZxR GPIO | `ctHda.inf` 796-811 |
| 2021 key mismatches | `us_Creative.Platform.Devices.txt` offsets in §2.1 |
| 2014 pages | `SBZ.exe` `0x90781..0x913AA`; `us_SBZ.txt` offsets in §2.3 |
| APO effects | `CTHRFX64.dll` offsets in §2.4 |
| ASIO | `CtHdAs64.dll` `0x2C27` `FIDD_ASIOCP_MALCOLM`, `0x3DD8` registry |
| Speaker calibration app | `SBSpkCal.exe` `0x74508`, `0x74BF4` |

---

## Appendix A — feature/param counts (2020 ZxR driver)

From `CtHdaC64.DLL` records `0x7A150..0x7ACB0`:

`DeviceControl` 20, `ProcessingControl` 6, `ProductInfo` 1, `Direct Monitor`
7, `EfxCMSS3D` 2, `EfxDialogPlus` 2, `EfxSmartVolume` 3, `EfxCrystalizer` 2,
`EfxGraphicEQ` 17, `EfxXBass` 3, `EfxBassManagement` 7,
`EfxSpeakerEnhancement` 5, `EfxSpeakerCalibrator` 25, `EfxVIP_VoiceFX` 14,
`EfxVIP_NoiseReduction` 2, `EfxVIP_AEC` 3, `EfxVIP_MicSmartVolume` 2,
`EfxVIP_MicArray` 3, `EfxVIP_MicEQ` 30, `EfxReverb` 36,
`EfxPitchShift` 2, `DecoderDolbyDigital` 4, `DecoderDTS` 1,
`DecoderDolbyTrueHD` 5, `EncoderDDLive` 1, `EncoderDTSInteractive` 4,
`EfxMasterControl` 7.

## Appendix B — 2014 vs 2020 driver differences

* `DeviceControl` 19 (2014) → 20 (2020, adds `HeadphoneOutputSelect` 19).
* `EfxSpeakerEnhancement` 2 (2014) → 5 (2020, adds `EnumPreset`,
  `EnumPresetV2`, `Preset`).
* 2014 has `PrivateEfxXBass` `0xFFFF0000` with 6 params at `0x78D20`; the
  2020 table does not.
* Both have `Reverb`, `PitchShift`, all decoders, `EncoderDDLive` obsolete
  and `EncoderDTSInteractive`.
* Neither driver table contains `EAX3`, `EAXEnvironment`, `SimpleSurround`,
  `HWProfileControl`, `KaraokeControl`, `EffectsProfile`,
  `DeviceControlPermission`, `MicReverb`, `Mic2Reverb`, `VIP_Silencer`, or
  the mic2/dual-mic features, although `Interop.CtSndCr` defines them. **[E]**

## Appendix C — status of our implementation (summary)

| Area | Ours |
| --- | --- |
| Visible playback/capture, Direct, 5.1, speaker level/distance/polarity, bass redirect, XBass, EQ, SBX, Scout, mic NR/AEC/SVM/Focus/Morph presets, MicEQ 8 bands, 600 Ω, optical/DBpro, encoder bridge | yes |
| Reverb/EAX/Mic Reverb, PitchShift, Speaker EQ curves, CMSS/Dialog/SVM modes, VoiceFX advanced, MicEQ preamp/centre/width, MicDistance/AEC delay, direct-monitor line-in, side pair/CenterEQ, LineOutConfig, 7.1 virtual, DTS NeoPC, driver presets/contexts, hotkeys, calibration wizard | no/partial |
| Debug console, HDA test mode, `0x4000A600`/`A5xx`, APO dump/testmix, analytics, cloud, service | no (not needed) |
| ASIO | n/a on Linux (ALSA/JACK/PipeWire cover the capability) |
