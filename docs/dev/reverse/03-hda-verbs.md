# 03 — HDA/CA0132 verb sequences: Z / Zx / Z SE vs ZxR

Read-only analysis. The only file written is this one. No QEMU/VM run.
Tree: `/home/darknik/work/zxr-final` (branch `sb-refactor`).
Confidence: **[E]** observed in a file/trace, **[D]** derived from shown data,
**[?]** unknown or needs a capture.

> **The central result up front:** every capture named below is **ZxR
> hardware**, not Z/Zx/Z SE. The codec answers as `11020033` and the DBpro
> (`CAD 2`, `1102003F`) is enumerated. There is **no cold-boot or Commander
> CORB trace from a Z, Zx or Z SE** anywhere in these artifacts. Consequently
> the startup/DSP/effect blocks can be treated as Z-family *candidates*, but
> the per-board pin, GPIO, DAC-map and volume values must not be copied from
> the ZxR without the data listed in §9.

---

## 0. Evidence, limits and old→new code names

### 0.1 Artifacts used

| Artifact | Contents | Limits |
|---|---|---|
| `/home/darknik/work/zxr-v2-win/trace/boot1.jsonl` | 3,945 CORB commands, CAD 1 only; starts mid-boot (first command is the `0x18b008=0xf0` write) | no CAD 2, no pin configs, no `init_verbs`, no RIRB responses, no BAR2 GPIO |
| `/home/darknik/work/zxr-v2-win/trace/boot2.jsonl` | 14,762 commands: CAD 1 = 14,595, CAD 2 = 167. Full cold boot incl. pin configs + Commander interaction markers | same limits |
| `/home/darknik/work/zxr-v2-win/trace/markers.jsonl` | timestamp markers for each Commander action | — |
| `/home/darknik/work/zxr-v2-win/trace/cap2014.jsonl` | 10,495 commands (CAD 1 = 4,515, CAD 2 = 349, CAD 0 = 5,631). 2014 driver/panel **on the same ZxR** | not Z hardware |
| `/home/darknik/work/zxr-v2-win/trace/cap_center.jsonl` | 4,648 commands from the CenterEQ/Front-Centre attempt | **0 frames** for `0x96/0x20`; value encoding still unknown |
| `trace/VERBS.md`, `OURS.md`, `PANEL.md`, `VERIFICATION.md` | decoded reference and gap inventory (ZxR) | all ZxR-scoped |
| `docs/zxr-v2/findings/{02,04,06,13,14,18}-*.md` | INF, firmware, GPIO, DSP-map, routing, Commander verification | static analysis of Creative's ZxR package |
| `docs/zxr-v2/ddl-bridge.md` | user-space DDL bridge | no HDA verbs |

`zxrtrace.py` logs **CORB only** (`VERBS.md` §9): RIRB replies, status codes and
the BAR2 GPIO port are never in the JSONL. GPIO values therefore come from
`ctHda.sys`/INF static analysis (`findings/06-gpio-relay.md`), not from the
captures.

### 0.2 Current code (the docs cite the pre-refactor names)

| Cited in docs | Actual file in this tree |
|---|---|
| `creative_zxr_core.c` | `cards/z/zxr/zxr_core.c` |
| `creative_zxr_seq.c` | `cards/z/zxr/zxr_seq.c` |
| `creative_zxr_dsp.c` | `cards/z/zxr/zxr_dsp.c` |
| `creative_zxr_pcm.c` | `cards/z/zxr/zxr_pcm.c` |
| `creative_zxr_infx.c` / `_outfx.c` | `cards/z/zxr/zxr_infx.c` / `zxr_outfx.c` |
| `creative_ae9_*` | `cards/common/*` + `cards/ae/*` |

`cards/z/z_family.c` includes `zxr/zxr_core.c` then `z/z.c`;
`cards/z/z/z.c` is currently an 8-line stub (`#include "creative.h"` only).
`cards/common/` holds the transport (`corb.c`), ChipIO/DSP (`dsp.c`), PCM and
SPDIF paths (`pcm.c`).

---

## 1. Verb encoding and nodes (needed to read the tables)

Builder: `creative_verb(cad, nid, verb, payload)` (`cards/common/creative.h`,
used by `zxr_read()` at `cards/z/zxr/zxr_core.c:81-97`). The driver ORs an
unmasked payload, so a 16-bit payload spills its high byte into the verb field.
Decode by class (`VERBS.md` §1.3):

| class (bits 19:16) | form | payload |
|---|---|---|
| `0..6`, `D` | 4-bit verb, 16-bit payload | `cmd & 0xffff` |
| `7,8,9,A,C,E,F` | 12-bit verb, 8-bit payload | `cmd & 0xff` |

Nodes used here: CAD 1 = main CA0132; CAD 2 = ZxR DBpro only. NID `0x15` =
ChipIO, `0x16` = DSPIO/SCP mailbox, `0x02..0x06` = DACs, `0x07/0x08/0x09/0x0a`
= ADCs, `0x0b..0x13` = pins. ZxR pin roles are in `VERBS.md` §3 and
`cards/z/zxr/zxr_core.c:16-40`.

---

## 2. Captured ZxR start-up, and where it lives now

Line numbers are `boot2.jsonl` unless stated. `boot1.jsonl` is a later,
CAD 1-only capture that starts mid-boot: it has no pin config and no
`init_verbs` block.

| # | Captured block (exact wire values) | Trace lines | Driver location | Status |
|---:|---|---|---|---|
| 1 | `0x18b0a4` read → write `0xc2` (`0x115300c2`/`0x11540000`) | `boot2:36-52`; not in boot1 | `zxr_prepare_codec()` `cards/z/zxr/zxr_seq.c:563` | **MATCH** |
| 2 | Codec reset `0x2017ff00` (CAD 2, twice) and `0x1017ff00` (CAD 1, twice); GPIO-discover node word read `0x101f9300` (0xf93), then `0x10179300` (0x793=0), `0x10179453` (0x794=0x53), `0x10179000` (0x790=0) | resets `boot2:14,16` (CAD 2) and `:54,56` (CAD 1); node word `:15-18`, `:386-390` | CAD 1 reset in `zxr_prepare_codec()` `zxr_seq.c:571-572`; **no CAD 2 reset**; **no node word**. Mainline `ca0132_gpio_init()` sends 0x793/0x794/0x790 (0x23); the shared cold path has them in `cards/common/seq.c:1587` | CAD 1 reset **MATCH**; CAD 2 reset **MISSING**; node word **MISSING** |
| 3 | `init_verbs0` then `init_verbs1`: `0x70d f0`, `0x70e fe`, `0x707 75 d3 09 53 d4 ef 75 d3 09 02 37 78`, `0x53c ce`, `0x575 c9`, `0x53d ce`, `0x5b7 c9`, `0x70d e8`, `0x70e fe`, `0x707 02 68 62`, `0x53a ce`, `0x546 c9`, `0x53b ce`, `0x5e8 c9`, `0x70d 20`, `0x70e 19`, `0x707 00`, `0x539 ce`, `0x546 c9`, `0x70d b7`, `0x70e 09`, `0x707 10`, `0x70d af`, `0x70e 09`, `0x707 01 05`, `0x70d 73`, `0x70e 09`, `0x707 14` | `boot2:199-292`, `:313`; boot1 has only the final `0x1156ffc4` at `:20` | `zxr_init_verbs()` `zxr_seq.c:114-142` | **MATCH** values |
| 4 | `0x18b008` read, then `0xf8`, then `0xf0` (stream-hold bit 3 pulse) | `boot2:294-300` | **none in the ZxR path**; only AE cold paths (`cards/common/seq.c:1306-1308`, `seq_run.c:450`) | **MISSING** |
| 5 | `0x11670880` (verb `0x708`, unknown) then `0x11670300` `DSP_INIT` | `boot2:299-300`; `boot1:6-7` | `zxr_dsp_start_main()` `cards/z/zxr/zxr_dsp.c:25` sends `DSP_INIT` only | `DSP_INIT` **MATCH**, `0x708` **MISSING/unknown** |
| 6 | `0x11571002` (id 2 = 0), `0x11571000` (id 0 = 0), `0x11571001` (id 1 = 0), `0x115710c8` (id 8 = 6), `0x115710ca` (id 10 = 6) | `boot2:304-310`; `boot1:8-14` | `zxr_prepare_codec()` `zxr_seq.c:598-604` | **MATCH** |
| 7 | `0x11570f94` (flag 20 on), `0x11570f15` (flag 21 off); later `0x11570f89`, `f88`, `f86`, `f87`, `f8b` (flags 9,8,6,7,11 on) | `boot2:306-312`; `boot1:211-215` | `zxr_prepare_codec()` flags[] `zxr_seq.c:548-554` | **MATCH** values (order differs: capture 9,8,6,7,11) |
| 8 | `0x18b030` PMR1 read: `0x1150b030`, `0x11510018`, `0x11570200`, `0x115f0100`, `0x115f0300` | `boot2:315-319`; `boot1:15-19` | `zxr_pmr1()` `zxr_seq.c:519-536` reads then sets bit 4 | read **MATCH**; the bit-4 **write is [D]** from `findings/13` §3.6, **not present in boot1/boot2** |
| 9 | `0x1156ffc4` = PMU `0x600` index 4, value `0x3ff` | `boot2:313`; `boot1:20` | last entry of `zxr_init_verbs()` `zxr_seq.c:131` | **MATCH** value |
| 10 | `0x189000/4/8/c = 0x1f100` (four writes) | `boot2:395-411`; `boot1:99-111` | `zxr_set_clocks()` `zxr_seq.c:215-221` writes only `0x189000` and `0x18900c` | **PARTIAL** (0x189004/8 missing) |
| 11 | `0x70d 92`/`0x70e fa`/`0x707 22` (= `0xfa92`←0x22), `0x70d 51`/`0x70c 98`, `0x725 82`, `0x710 77` (ASI id 23 = 3), `0x18902c = 0` then `3`, PLL `0x43=08`, `0x40=0c`, `0x41=0b`, `0x42=07`, `0x45=0d` | `boot2:388-430`; `boot1:96,99-123` | `zxr_set_clocks()` `zxr_seq.c:224-240` | **MATCH** values |
| 12 | Pin-config bytes `0x71c..0x71f` for NIDs `0x0b..0x13` (ZxR values below) | `boot2:84-171` (CAD 1); DBpro `:149-264` | `zxr_set_pin_configs()` `zxr_seq.c:167-202` | **MATCH** for ZxR; **wrong table for Z/Zx** |
| 13 | `0x18b098 = 0x0c`, `0x18b09c = 0xcc` | `boot2:3242`, `:3246`; `boot1:2954`, `:2958` | `zxr_setup_mic()` `zxr_seq.c:1128-1129` | **MATCH** |
| 14 | Processed-route words `0x1f8c0`, `0x1f9c1`, `0x1fac6`, `0x1fbc7` and `0x140c2`, `0x141c3`, `0x150c4`, `0x151c5`, `0x142c8`, `0x143c9`, `0x152ca`, `0x153cb`, apply `0x19042c = 1` | `boot1:2680-2846`; `boot2:2968-3134` | `zxr_processed_route()` `zxr_seq.c:1617-1633` (`dac[]`/`dsp[]`) | **MATCH** byte-for-byte |

### 2.1 ZxR pin-config block (captured and in the driver)

`boot2:84-171` writes these, byte 0→3, with `0x71c..0x71f`:

| NID | Value | Meaning (ZxR) | Driver |
|---|---|---|---|
| `0x0b` | `0x01047110` | Front RCA line out (Port G) | `zxr_pin_configs[]` `zxr_seq.c:156` |
| `0x0c` | `0x414510f0` | S/PDIF out 1, **no physical connection** | `:157` |
| `0x0d` | `0x014510f0` | Digital/optical out | `:158` |
| `0x0e` | `0x41c520f0` | S/PDIF in, **no physical connection** | `:159` |
| `0x0f` | `0x0122711f` | Rear-panel HP (Port A) | `:160` |
| `0x10` | `0x01017111` | C/LFE or ACM HP (Port D) | `:161` |
| `0x11` | `0x01017114` | Line/mic in 2 or rear L/R (Port B) | `:162` |
| `0x12` | `0x01a271f0` | Line in 1 / mic (Port C) | `:163` |
| `0x13` | `0x908700f0` | What U Hear (internal) | `:164` |

Z / Zx / Z SE use a **different** table — see §7.

---

## 3. Captured routing/output transitions

Reproduce with `python3 /home/darknik/work/zxr-v2-win/trace/analyze.py <start> <end>`
(markers in `markers.jsonl`; trace `boot2.jsonl`).

| Action | Captured SCP block (module/request = payload) | Driver |
|---|---|---|
| **Headphones** (`out_headphones_start`→`_end`, 367 cmds) | mute `0x96/3a=1.0`; 8-channel block `0x96/21..26`, `29..2e`, `31..36`, `27,28`, `2f,30`, `37,38` = 0 / 0.00022; `0x80/04=0`; `0x96/19=0.5`, `17=80`, `18=1`, `15=0`; unmute `0x96/3a=0`; then effects re-apply | `zxr_setup_headphones()` `zxr_seq.c:1217-1250`; `zxr_headphone_config()` `zxr_outfx.c:347`; `zxr_headphone_tuning()` `zxr_outfx.c:479` |
| **Speakers** (`out_speakers_start`→`_end`, 439 cmds) | mute `0x96/3a=1.0`; 6-channel block `0x96/21..26`, `29..2e`, `31..36`; `0x80/04=8`; `0x96/18=0`, `15=1`; `0x96/1a/1b/1c=1.0`; `0x96/3a=0` (twice, verified) | `zxr_setup_speakers()` `zxr_seq.c:1339-1354`; `zxr_speaker_tuning()` `zxr_outfx.c:395` |
| **Direct on** (`direct_on_start`→`_end`, 317 cmds) | mute `0x96/3a=1`; `0x80/04=1`; `0x96/00=0`, `02=0`, `04=0`, `07=0`; `0x95/00=0`, `04=0`, `0a=0`; `0x47/00=0`; `0x80/05=0`; `0x80/00=3`; `0x80/3d` read; mute `0x96/3a=1` | `zxr_direct_route()` `zxr_seq.c:1583-1615`; `zxr_outfx_apply()` `zxr_outfx.c:589` |
| **Direct off** (`direct_off_start`→`_end`, 763 cmds) | unmute/mute `0x96/3a`; full effect + 8-ch block re-apply; `0x80/04=8` | `zxr_restore_processed_route()` `zxr_seq.c:1635-1643` |

Direct stream routing itself is not a simple SCP write: it is stream
`0x07` → connection point `0x91`, copy of the reference route words from the
`0x07` list to the `0x14` list, and `0x19042c = 1`
(`zxr_direct_copy_routes()` `zxr_seq.c:1530-1581`). The direct clock is
`0x18a020 = 0x43` (96 k) / `0x83` (192 k) plus GPIO `0x004`/`0x104`
(`zxr_direct_clock()` `zxr_seq.c:1502-1528`).

---

## 4. Volume

Windows' Master slider is an **endpoint** control that lands on the DAC amps,
not a DSP message (`PANEL.md` §1.1; `VERIFICATION.md` §4, §6.11). The capture
shows the resulting converter amp writes:

| Captured (boot1) | Driver |
|---|---|
| `0x1023a0da`, `0x1023a056`, `0x102390da`, `0x10239056` (NID 2) at `boot1:3125-3197` | `zxr_set_dac_volume(chip, ZXR_DAC=0x02, vol)` `zxr_core.c:247-263` |
| same pattern NID 3 at `boot1:3248-3260` | `ZXR_ACM_PIN_DAC=0x03` |
| same pattern NID 4 at `boot1:3274-3278` | `ZXR_REAR_DAC=0x04` |

`zxr_set_volume()` (`zxr_core.c:265-282`) writes output-amp left/right words
via `AC_VERB_SET_AMP_GAIN_MUTE`; `Master Playback Switch` is the mute bit in
the same amp word (`zxr_core.c:368-417`), **not** `0x96/0x3a`.

Capture volume is different: clear fine volume `0x797=0`, `0x798=0`, ADC amp
left/right, then `0x37/01=0`, `0x37/02`, `0x37/03`
(`zxr_set_capture()` `zxr_seq.c:1006-1024`; `zxr_set_mic_boost()`
`zxr_seq.c:995-1004`).

**Stale-doc warning:** `VERIFICATION.md` §4/§6.11 describes an opt-in
`zxr_dsp_volume` option that sends `0x32/02..04`. That option is **not in the
current tree** (`grep -n zxr_dsp_volume cards/z` → no hits). The only
module-`0x32` write left is `zxr_scp(chip, 0x32, 0, 0x40000000)` (request 0 =
0.5) at `zxr_seq.c:1671`; it is not a master-volume path. The current driver
is DAC-amp-only.

---

## 5. GPIO (not in the CORB capture)

The ZxR's output lines go through the vendor GPIO controller at **BAR2
`0x320`**, written by `zxr_gpio_command()` (`zxr_core.c:419-430`); the same
register echoes the command for verification. Because `zxrtrace.py` logs only
CORB, **no GPIO command appears in boot1/boot2/cap2014**. The sequences below
are from `findings/06-gpio-relay.md` §1-§4 and the INF
`CodecConfig\11020033` (`docs/zxr-v2/findings/02-inf-registry.md` §3.2).

ZxR command encoding: pin number in bits 3:0, level in bit 8
(`ZXR_GPIO_CMD_MASK` `zxr_core.c:42`). `0x1xx` = drive high, `0x0xx` = low.

| Function | ZxR pin / opcodes | Driver |
|---|---|---|
| Front RCA output (active-low mute) | pin 2: `0x102` = on / `0x002` = muted | `zxr_select_rca()` `zxr_seq.c:1268-1271` |
| Surround output (active-low mute) | pin 3: `0x103` = on / `0x003` = muted | same; `zxr_force_amps_off()` `:104-111` |
| HP amp (active-low mute) | pin 5: `0x105` = on / `0x005` = off | `zxr_setup_headphones()` `:1233-1237` |
| 600 Ω load select | pin 1: `0x101` high / `0x001` low | `zxr_set_headphone_gain()` `zxr_core.c:432-443` |
| External DAC 192 kHz range | pin 4: `0x104` / `0x004` | `zxr_direct_clock()` `zxr_seq.c:1524`; `zxr_route_init()` `:1664` |
| External DAC reset | pin 0: `0x100` / `0x000` | deliberately **not** pulsed (comment `zxr_seq.c:1509-1515`) |

Output sequences actually written:

* Headphones: `0x002`, `0x103`, [600 Ω request], `0x105`, DAC2PORT `0x0d=0x21`.
* Speakers: `0x005`, DAC2PORT `0x0d=0x24`, `0x103`, `0x102`.

(`zxr_setup_headphones()` `zxr_seq.c:1217-1250`; `zxr_select_rca()`
`:1252-1275`; `zxr_select_acm_hp()` `:1293-1313`.)

**These pin numbers are ZxR-only.** The Z/Zx INF assigns different pins and
removes two lines (§7.2). Applying the current code to a Z would drive the
wrong physical pins.

---

## 6. DDL / Dolby Digital Live

There is **no HDA or SCP verb sequence for DDL** in any capture. Windows
encodes in user mode and feeds an S/PDIF endpoint (`PANEL.md` §1.4;
`VERIFICATION.md` §5; `docs/zxr-v2/ddl-bridge.md`). The captured DSP writes
around Cinematic are ordinary effect changes (`0x96/00`, `0x96/15`, etc.),
not an encoder command.

Current Linux equivalent:

| Piece | Location |
|---|---|
| 6-channel What U Hear tap (48 kHz, FL FR FC LFE RL RR) | `creative_zxr_prepare_wuh()` `zxr_seq.c:768-785`; `zxr_pcm.c:226-232`, `:769-770` |
| S/PDIF passthrough PCM marked non-audio | `zxr_pcm.c:795` (`optical_nonaudio`) and `cards/common/pcm.c:744-794` (`creative_spdif_out_apply_locked`, sets `CREATIVE_SPDIF_DIG1_NONAUDIO`) |
| Encoder + IEC 61937 framing | `scripts/z/zxr/zxr-ddl-bridge.sh`; docs `docs/zxr-v2/ddl-bridge.md` |

This path is **ZxR/DBpro-shaped** (PCM 5 on the DBpro). A Z has an S/PDIF DAC
on the main codec and no DBpro; whether a non-audio passthrough endpoint is
possible there is **unknown** and needs a Z capture.

---

## 7. Z-family generic vs ZxR-only vs card data

### 7.1 Likely Z-family generic (shared by ZxR, Z, Zx, Z SE)

| Block | Evidence | Confidence |
|---|---|---|
| CORB/RIRB transport, 32-bit verb encoding, ChipIO `0x15`, DSPIO `0x16` | same CA0132; `VERBS.md` §1; `cards/common/corb.c`, `dsp.c` | **generic** |
| Codec reset/D0, `0x18b0a4=0xc2`, `0x797/0x798=0`, PMR1 read-modify-write mechanism | `boot2:14-56`, `:315-319`; Linux `ca0132` uses the same for every desktop quirk. Note Windows also resets **CAD 2** on the ZxR; the driver currently resets CAD 1 only | **generic mechanism**, **card value differs** (§7.3) |
| `init_verbs0` + `init_verbs1` (the 0x70d/0x70e/0x707 and 0x53c/0x575/0x5b7/0x53a/0x546/0x53b/0x5e8/0x539 blocks + `0x6ff c4`) | upstream `ca0132_prepare_verbs()` uses them for **all** PCI-MMIO (desktop) cards; capture `boot2:199-292,313` | **generic** |
| `0x793=0`, `0x794=0x53` node-word discover | upstream `ca0132_gpio_init()` `QUIRK_SBZ` (Z and ZxR are both `QUIRK_SBZ` in mainline) | **generic**, driver missing |
| Firmware family: shared DSP OS, `ctefx.bin`, ready marker `0x40004=1` | `findings/04-firmware.md` §5: row 0 shared, board data per row | **generic OS**, **row unknown for Z** |
| SCP effect map `0x96/*`, `0x95/*`, `0x80/*`, `0x37/*`; `0x80/04` speaker layouts 1/2/5/6/8 | Commander packages and preset data are byte-identical across ZxR/Z/Zx/Z SE (`VERIFICATION.md` §6.6); one shared panel (`SBZ.exe`) | **likely generic [D]**, not Z-verified |
| XRAM route engine (`0x190000` words, `0x19042c=1`, stream refs) | CA0132 firmware ABI; same capture form | **generic mechanism**, **destination table card-specific** |
| Mic registers `0x18b098=0x0c`, `0x18b09c=0xcc`, `0x37/01..03`, `0x797/0x798` clears | `boot2:3242/3246`; `zxr_setup_mic()` | **likely generic [D]** |

### 7.2 ZxR-only (must not be reused for Z/Zx/Z SE)

| Feature | Why ZxR-only | Evidence |
|---|---|---|
| DBpro codec CAD 2 (`1102003F`): optical in/out, RCA line-in, RCA 5.1 | Z/Zx have one codec; Z SE too | `findings/02-inf-registry.md` §2.1; `05-usermode`/`OURS.md` |
| I²S DAC (`UseI2SDAC=1`), ASI param 3, `0x725=0x82`, `0x1890xx` clock writes | Z/Zx/Z SE set only `UseSPDIFDAC=1` and no I2S keys | 2014/2020 `ctHda.inf` lines 849-851 vs 833-843; `findings/04-firmware.md` §5 |
| GPIO map pins 0/1/2/3/4/5, 600 Ω `HPLoad_Sel`, surround mute, HP mute 5, 192KSR 4, ext-DAC reset 0 | Z/Zx use ext reset 5, 192KSR 1, front mute 7, HP-amp shutdown 4, FP detect 2, anti-pop 0, and there is **no** `HPLoad_SelPin`/`Surround_MutePin` | INF `CodecConfig\11020033` vs `\11020023/24/25/27/28` |
| PMR1 **PDSNS = 1** (bit 4) | Z/Zx/Z SE set `PMR1_SNSP = 0` instead | INF `:879` vs `:882-884` |
| RCA 5.1 jacks and 220 µs C-Sub/Rear base delay | Z has 1/8" jacks (still 5.1-capable) and only `CalibDelay\FrontLR = 0xC6` (198 µs) | INF `:935-936` vs `:914-923` |
| Pin configs that disable S/PDIF 0x0c/0x0e and use RCA 0x0b | Z pins are all 1/8" jacks and no S/PDIF-disabled entries | INF `PinConfig\11020033` vs `\11020023` |
| 192 kHz range select uses `192KSR` pin 4 and ext-DAC reset pin 0 | Z uses `192KSR` pin 1 and ext-DAC reset pin 5 | INF `CodecConfig\11020033` vs `\11020023` |

### 7.3 Z / Zx / Z SE values (same block for all five codec SSIDs)

Primary source: 2014 `ctHda.inf` (`/home/darknik/work/zxr-v2-win/cd/Audio/program files/Creative/Sound Blaster Z-Series/Program/Driver/ctHda.inf`, lines 708-717, 787-884, 914-923) and the 2020 INF (`.../release/SBZxRDriverInstaller_x/pf/Creative/Sound Blaster Z Series Driver/SBZZxRDriver/Driver/ctHda.inf`, lines 722-731, 789-877, 890-908, 922-923). `11020023/24/25/27/28` are byte-identical in these blocks; the 2020 file adds SSID `11020028` (Z SE) and even labels it `CodecType_11020028,,"Zx"`.

| Item | Z / Zx / Z SE | ZxR |
|---|---|---|
| Pin `0x0b` | `0x01017010` | `0x01047110` |
| Pin `0x0f` | `0x0221701f` | `0x0122711f` |
| Pin `0x10` | `0x01017012` (ConfigEx `0x14`) | `0x01017111` |
| Pin `0x11` | `0x01017011` (ConfigEx `0x83`, "Not input") | `0x01017114` |
| Pin `0x12` | `0x01a170f0` | `0x01a271f0` |
| Pin `0x0c/0x0d/0x0e/0x13` | no per-board override (global block) | `0x414510f0`, `0x014510f0`, `0x41c520f0`, `0x908700f0` |
| `UseSPDIFDAC` / `UseI2SDAC` / `UseAltDACMapping` | `1` / absent / **`1`** | `1` / `1` / `0` |
| `AltDACMapping` | `0xff010200` | `0xff010200` (unused) |
| DAC route destinations | alt map `E0/E1/E4/E5/E2/E3` **[D]** | `0x40/41/50/51/42/43/52/53` |
| `Front_MutePin` | `0x00010007` (pin 7) | `0x02010002` (pin 2, inverted) |
| `Surround_MutePin` | **absent** | `0x02010003` (pin 3, inverted) |
| `HP_MutePin` | **absent** | `0x02010005` (pin 5, inverted) |
| `HPAMP_SHDNPin` | `0x02010004` (pin 4, inverted) | **absent** |
| `HPLoad_SelPin` (600 Ω) | **absent** | `0x00010001` (pin 1) |
| `ExternalDACReset_Pin` | `0x00000005` (pin 5) | `0x00010000` (pin 0) |
| `ExternalDAC_192KSR_SelPin` | `0x00000001` (pin 1) | `0x00010004` (pin 4) |
| `FP_DetectPin` / `AntiPop_MutePin` | `0x03010002` / `0x00000000` | **absent** / **absent** |
| PMR1 | `SNSP = 0` | `PDSNS = 1` |
| Line-out clamp | `LineOutEx2..5_MaxVolume = 0xFFFFFF9C` (**−1 dB**) | none |
| Calibration delay | `FrontLR = 0xC6` (**198 µs**) | `CSubLR`/`RearLR = 0xDC` (**220 µs**) |
| `MultichannelBasicRatesOnly` / `SpeakerConfigAttrib` / `PcHMicGain` | `2` / `0x4B` / `12` | `2` / `0x4B` / `12` |
| Drive bay | `SupportDriveBay=1` | `SupportDriveBay=0` |

Note the **opcode collisions**: on a Z, `0x101` is 192KSR and `0x001` is
AntiPop, while on a ZxR `0x101`/`0x001` are the 600 Ω relay; `0x105` is HP amp
shutdown on a Z but HP mute on a ZxR. A single hard-coded GPIO table cannot
serve both.

The alt route words are **[D]**, decoded from `ctHda.sys` VA `0x22864` and the
INF value `0xff010200` in `docs/zxr-v2/findings/14-win-firmware-routing.md`
lines 171-173, 292-293 and 519-522. They have **not** been seen in a capture.

---

## 8. MISSING / PARTIAL for the Z series (Commander verification + code audit)

The Commander verification artifacts (`trace/VERIFICATION.md`,
`docs/zxr-v2/findings/18-commander-verification.md`) are **entirely ZxR**.
They cannot certify a single Z/Zx/Z SE behaviour. Against the current code:

| Item | Evidence | Status |
|---|---|---|
| Probe/identify Z, Zx, Z SE | `creative_board_id.c:47-72` classifies them as `CREATIVE_BOARD_ZXR`, but `zxr_identify()` **requires codec SSID `11020033`** and returns `-ENODEV` for anything else (`zxr_core.c:209-224`) | **MISSING** — the card binds as a candidate and is then rejected with "not supported by this driver yet" |
| Z/Zx/Z SE board data (pin config, GPIO, DAC map, delay, clamp) | `cards/z/z/z.c` is an 8-line stub; all tables are in `zxr_seq.c` | **MISSING** |
| Z pin configs `0x01017010` / `0x0221701f` / `0x01017012` / `0x01017011` / `0x01a170f0` | 2014 INF 708-717; 2020 INF 722-731 | **MISSING** |
| Z GPIO map (front mute 7, HP-amp shutdown 4, 192KSR 1, ext reset 5, FP detect 2, anti-pop 0) | 2014 INF 787-794 | **MISSING**; current code would drive ZxR pins 0/2/3/4/5 |
| Alt DAC map `0xff010200` → `E0/E1/E4/E5/E2/E3` | `findings/14` 171-173 (`ctHda.sys` `0x22864`) | **MISSING**, needs capture |
| PMR1 SNSP (Z/Zx) instead of PDSNS (ZxR) | INF 882-884 vs 879; `zxr_pmr1()` `zxr_seq.c:519-536` always sets bit 4 | **WRONG for Z** |
| −1 dB output clamp (LineOutEx2..5) | INF 855-868 | **MISSING**; `ZXR_VOLUME_MAX` `zxr_core.c:38` is 0 dB |
| 198 µs front delay | INF 914-923; `ZXR_SPK_DELAY_US 220` `zxr_outfx.c:49` | **MISSING** |
| 600 Ω `ACM 600 Ohm Gain` | exposed unconditionally; Z has no `HPLoad_SelPin` | **WRONG control for Z** |
| I²S/ASI clock block (`0x725`, `0x1890xx`, ASI 3) | run unconditionally in `zxr_set_clocks()` | **ZxR-only**, should be optional |
| DBpro Pcms and line-in | guarded by `zxr_dbpro_present()` / `codec_ok_mask` (`zxr_core.c:154-245`) | **OK** (degrades when absent) |
| 5.1 pin/route on Z | no Z capture; current `ZXR_CENTER_LFE_PIN 0x10` / `ZXR_REAR_SURR_PIN 0x11` come from ZxR | **UNKNOWN** |
| Zx ACM pod (headphones/mic) behaviour | no Zx capture; Zx uses the same Z pin block but different physical jacks | **UNKNOWN** |
| Effect/DSP map (`0x96`, `0x95`, `0x80`, `0x37`) | shared panel/preset data; no Z trace | **PRESUMED generic [D]** |
| `0x18b008` stream-hold pulse | in capture `boot2:294-300`; no ZxR driver write | **MISSING in ZxR path** (applies to family) |
| `0x708` before `DSP_INIT` | `boot2:299`; not in `zxr_dsp_start_main()` | **MISSING/unknown** |
| GPIO node-word `0x793/0x794/0x790` | `boot2:15-18`, `:387-390`; not in ZxR path | **MISSING** (mainline sends it) |
| CenterEQ `0x96/0x20` encoding | `cap_center.jsonl` has **0** `0x96/20` frames; `VERIFICATION.md` §6.14 agrees | **UNKNOWN**, currently only default `0` (`zxr_outfx.c:470`) |
| Speaker-EQ curves, Mic EQ centre/width, DTS Neo:PC/DRC, `0x80/0a..0c/3a/3b`, `0x30` burst | `VERIFICATION.md` §6.3, §6.10, §7; `OURS.md` §5 | **MISSING/partial on ZxR already**, even less known on Z |

---

## 9. Data needed for Z and Zx (and Z SE)

Current captures are **all ZxR** (§0.1). To write a Z-family port without
guessing, capture at least:

1. **One cold boot per board model** on real hardware:
   Z (`11020023`/`24`/`27` variants; `11020010` is ambiguous and needs
   checking), Zx (`11020025`), Z SE (`11020028`). The Z SE is 2020-only; if no
   card is available, treat it as Z from the INF but mark it unverified.
   Log CORB from `CORBWP=0` through first playback/capture, and **also add RIRB
   logging**: the current tracer cannot show `0xF01`/`0xF03`/`0xF12` replies
   or router refusals (`VERBS.md` §9).
2. **The same capture matrix as the ZxR work**: output Headphones / Speakers /
   Direct, 5.1 layout, sample-rate change, mic capture, What U Hear, and (Zx)
   the ACM pod.
3. **Specific blocks to confirm**, because the INF only gives defaults:
   * pin-config writes `0x71c..0x71f` for `0x0b/0x0f/0x10/0x11/0x12`;
   * the `0x793/0x794/0x790` node word and whether Z uses `0x790=0x23` like
     mainline or `0x00` like the ZxR capture;
   * PMR1 `0x18b030` read and the actual write value (SNSP/bit 3 vs PDSNS/bit 4);
   * the alt DAC route: destination words `E0/E1/E4/E5/E2/E3`, stream IDs and
     `0x19042c` apply;
   * whether `0x1890xx`, `0x725=0x82`, ASI 3 are present at all (I²S-only?);
   * GPIO/BAR2 `0x320` writes for front mute 7, HP-amp shutdown 4, 192KSR 1,
     external-DAC reset 5, anti-pop 0, FP detect 2. **A CORB-only tracer will
     not see these**; either add a BAR2 write logger or trust the INF/static
     decode and verify audibly;
   * volume slider sweep (DAC amps and whether `0x32/02..04` is used on Z);
   * 5.1 output pins/relays and the 198 µs front delay;
   * Zx ACM headphone/mic detection and routing.
4. **A BAR2/GPIO trace** for both boards is the only way to settle the pin map
   without a hardware A/B; the ZxR map is already static-analysis-only.

### 9.1 2014 Z-Series CD / trace data that *does* exist

| Data | Path | What it gives |
|---|---|---|
| 2014 CD image | `/home/darknik/work/zxr-v2-win/release/SBZxR_INSTALL.iso` (+ `.bin`/`.cue`) | the 2014 "Sound Blaster Z-Series" package |
| Extracted CD | `/home/darknik/work/zxr-v2-win/cd/` | `ctHda.inf`, `ctHda.sys`, shared `SBZ.exe` panel, manuals |
| 2014 INF | `cd/Audio/program files/Creative/Sound Blaster Z-Series/Program/Driver/ctHda.inf` | exact Z/Zx/ZxR pin, CodecConfig, DriverSettings, delay and clamp values (§7.3) |
| 2014 driver | same dir `AMD64/ctHda.sys`, `I386/ctHda.sys` | `UseAltDACMapping`/`AltDACMapping` branch at VA `0x22864`, FLS 8×9 firmware matrix |
| 2014 panel capture | `trace/cap2014.jsonl`, `trace/cap_center.jsonl` | **ZxR only** (CAD 2 enumerated); proves the 2014 panel's ZxR behaviour, not Z |
| 2020 package | `release/SBZxRDriverInstaller_x/.../ctHda.inf` | adds Z SE `11020028`; Z/Zx blocks unchanged |

There is **no 2014 (or later) Z/Zx hardware trace**. The 2014 CD is a ZxR
install disc that happens to contain the shared Z-Series INF and panel.

---

## 10. What this means for our driver

### 10.1 Files to create / split (per `docs/dev/reverse/README.md`)

The current tree still has one ZxR translation unit included by
`cards/z/z_family.c`. The sequence split should be:

| File | Contents |
|---|---|
| `cards/z/z_seq.c` | family-generic sequences: `zxr_read/write/chip_verb`, `zxr_param`, `zxr_rate`, `zxr_8051_write`, `zxr_pll`, `zxr_init_verbs`, pin-config **writer** (table is board data), `0x18b0a4`, `0x18b008` hold, `zxr_scp`, XRAM/remap, stream start, `zxr_processed_route` |
| `cards/z/z_core.c` | identification, board-ops dispatch, volume/GPIO/output abstractions, `struct creative_board` glue |
| `cards/z/z_fx.c` | the `0x96`/`0x95`/`0x80`/`0x37` effect and speaker-tuning code now in `zxr_outfx.c`/`zxr_infx.c` |
| `cards/z/z.h` | board data/ops: codec SSID(s), pin-config table, GPIO map, alt DAC map, PMR1 bit, delay, volume clamp, caps (DBpro / I²S / 600 Ω / 5.1 / RCA) |
| `cards/z/z/z.c` | Z / Zx / Z SE tables and quirks (§7.3) |
| `cards/z/zxr/zxr_seq.c` | keep ZxR-only: DBpro, I²S clocks, ZxR pin table, relay map, 220 µs, RCA 5.1 |

`cards/z/z_family.c` should include the family files first and the card file
last, as it does today.

### 10.2 Functions to reuse unchanged

* `creative_corb_send_verb_sync()` / `creative_verb()` — `cards/common/corb.c`,
  `cards/common/creative.h`.
* `creative_dsp_chipio_read/write()`, `creative_dsp_scp_send()` and the SCP
  reply machinery — `cards/common/dsp.c`.
* `creative_spdif_out_apply_locked()` — `cards/common/pcm.c:744-794` (needed
  only where the board exposes S/PDIF out).
* `zxr_bar2_init()`, `zxr_set_output_pin()`, `zxr_mute_pins()`,
  `zxr_remap()`, `zxr_start_dsp_streams()`, `zxr_direct_copy_routes()` — these
  are mechanism, not ZxR policy; move them to `z_seq.c` with the board tables
  passed in.
* `creative_zxr_load_firmware()` — `zxr_dsp.c`; the row-0 firmware/`0x40004`
  path is the known-good family default.

### 10.3 First verb blocks to port (in order)

1. **Board acceptance.** Change `zxr_identify()` (`zxr_core.c:209`) to accept
   `11020023/24/25/27/28` in addition to `11020033`, and select a board-ops
   record. Do not guess `11020010`; log it as unsupported until a capture
   exists.
2. **Z pin-config block** (`0x71c..0x71f`, CAD 1):
   * `0x0b`: `0x10b71c10`, `0x10b71d70`, `0x10b71e01`, `0x10b71f01` →
     `0x01017010`
   * `0x0f`: `0x1f`, `0x71`, `0x21`, `0x02` → `0x0221701f`
   * `0x10`: `0x12`, `0x70`, `0x01`, `0x01` → `0x01017012`
   * `0x11`: `0x11`, `0x70`, `0x01`, `0x01` → `0x01017011`
   * `0x12`: `0xf0`, `0x70`, `0xa1`, `0x01` → `0x01a170f0`
   (byte order as in `boot2:84-171`; `0x71c` = byte 0.)
3. **PMR1**: for Z/Zx/Z SE, apply `PMR1_SNSP = 0` (bit 3 clear) instead of the
   ZxR `PDSNS = 1` (bit 4 set). The INF value is [E]; the exact read-modify-write
   is [D] and should be confirmed in the new trace.
4. **GPIO map as data**, not code: front mute 7, HP-amp shutdown 4, 192KSR 1,
   external-DAC reset 5, FP detect 2, anti-pop 0. Until a BAR2 trace exists,
   do not enable Z output switching: the current `0x102/0x103/0x105/0x004`
   writes would hit unrelated pins.
5. **Alt DAC route**: replace the ZxR `dsp[]` destinations with
   `E0/E1/E4/E5/E2/E3` and confirm the exact stream IDs/word order. Do this
   only from a Z capture; the decode is [D].
6. **Card values**: 198 µs front delay, −1 dB `LineOutEx2..5` clamp, no 600 Ω
   control, no DBpro PCMs, no I²S clock block. These are small data changes
   once the ops record exists.
7. **Family blocks that should be added even on ZxR**: the `0x18b008` hold
   pulse (`read`, `0xf8`, `f0`), the `0x708` before `DSP_INIT`, the
   `0x793/0x794/0x790` node word, and the missing `0x189004/0x189008 = 0x1f100`
   writes. All four are observed Windows behaviour and currently absent.

Do not port the ZxR pin/GPIO/route tables to Z as a "family default": the INF
proves they are different, and the current code would be wrong on real Z
hardware.
