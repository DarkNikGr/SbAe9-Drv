# 01c — ctHDb codec-type tables vs the Linux Z driver

Workstream 1c. Read-only static analysis of the 0075/0074 `ctHDb.sys`
(`6.0.102.0075`, sha256 `98a9bdb1b2b4c4bfcf5beae1926a6c45492b81ef533104e4b55fbf74d10e10f6`)
against the `sb-refactor` driver tree. No source edits, no QEMU.

Source paths:

```
/tmp/zxr_mx3/pf/Creative/Sound Blaster Z Series Driver/SBZZxRDriver/Driver/AMD64/ctHDb.sys   (0075)
release/.../AMD64/ctHDb.sys                                                                  (0074, same .text/.data)
cd/Audio/program files/Creative/Sound Blaster Z-Series/Program/Driver/AMD64/ctHDb.sys        (2014, 6.0.102.0032)
```

Address convention: ImageBase `0x10000`, so `VA = RVA + 0x10000`; file offsets are
raw offsets in the AMD64 binary. Both `ctHDb` builds have the same table VAs;
2014 file offsets are `-0x200` (`.data` raw is `0x3e00` instead of `0x4000`).

---

## 0. Result in one page

1. `ctHDb` sends **two** init streams at codec start:
   - a **codec-type table on CAD 1** (the main CA0132), selected by the registry
     value `CodecType_<SSID>`: `Recon3D` 21 dwords, `Zx` 37 dwords, `ZxR` 20 dwords;
   - a **248-dword table on CAD 2** (the DBpro second codec), sent when a
     second SSID field matches `1102xxxx`.
   The top nibble of every dword is the HDA codec address: 1 = main codec,
   2 = DBpro. This matches the Linux constants `ZXR_MAIN_CAD 1` and
   `ZXR_DBPRO_CAD 2` (`cards/z/zxr/zxr_core.c:13`, `cards/z/zxr/zxr.h`).
2. **The Zx table is the Z / Zx / Z SE bring-up table** (all five SSIDs
   `11020023/24/25/27/28` map to `"Zx"`). The ZxR (`11020033`) uses the
   20-dword ZxR table. Recon3D is a strict prefix of the Zx table and is not a
   Z-family card.
3. **The Linux driver has almost none of this.** The only exact overlap is
   `0x70a = 1` (`zxr_seq.c:613`); `zxr_pll()` gives the `0x70d`/`0x70c`
   *mechanism* but not these values. `0x7a1/0x7a2/0x7a3`, `0x218`, `0x73e`,
   `0x503`, `0x522`, `0x523`, `0x78c`, `0x78b` do not appear anywhere in
   `cards/`. There is **no CAD-2 init at all** — `creative_zxr_dbpro_ready()`
   only wakes nodes.
4. **2014 `6.0.102.0032` has the same four tables, byte-for-byte.** Only the
   file offsets move by `-0x200` (`0x4110/0x4170/0x4210/0x4260`). `ctHda`'s
   32-dword default patch is also identical.
5. The FLS selector is independent: `ctHDb` chooses HDA verbs, `ctHda` chooses
   the firmware row from `DriverSettings\Context` (row 0 always, then row 1 by
   default). A Z/Zx/Z SE bring-up needs the **Zx 37-dword table + FLS row 0
   (655,436 B) + row 1 (432 B)**; no DBpro table.

---

## 1. Selector logic at `0x12550`

`ctHDb.sys` `VA 0x12550` (RVA `0x2550`, file `0x1950`):

```text
1258a  lea  rdx, "CodecType_%08X"        ; VA 0x14490 (UTF-16)
12594  swprintf(buf, "CodecType_%08X", ssid)
125b5  call 0x13a74                      ; registry read into 0xA0-byte buffer
125c4  r13 = 0x16840                     ; descriptor array
125cb  loop i = 0..2                     ; stride 0xB0
125de    compare UTF-16 name at [entry+0]
125e9    until mismatch or NUL
12602  on match:
12624    table = [entry+0xa0]
1262c    count = [entry+0xa8]
12631    for each dword: call 0x11ee4
12658  then "InitVerbs_%08X" (VA 0x144b0), read and send extra dwords
```

Descriptor array (each entry 0xB0 bytes; name at `+0x00`, table VA at `+0xa0`,
count at `+0xa8`):

| entry | VA | file | name | table VA | count |
|---|---|---|---:|---:|---:|
| 0 | `0x16840` | `0x4840` | `Recon3D` | `0x16310` | 21 |
| 1 | `0x168f0` | `0x48f0` | `Zx` | `0x16370` | 37 |
| 2 | `0x169a0` | `0x49a0` | `ZxR` | `0x16410` | 20 |

The selector is called from `0x124cb`, where `(ssid & 0xffff0000) == 0x11020000`
is tested (`0x124b8-0x124c6`). The same routine then tests a second SSID at
`[rsp+0xa0]` and, on the same prefix match, sends the 248-dword table from
`0x16460` (`0x124d0-0x12503`, `lea rbx,[rip+0x3f7c]`, count `0xf8`).

`0x11ee4` writes each table dword **verbatim** to `BAR+0x60` (HDA Immediate
Command Output) at `0x11f6c`, setting `BAR+0x68` bit 1 before and bit 0 after
(`0x11f58-0x11f8f`). Therefore:

- CAD 1 (`0x1xxxxxxx`) = main codec, matching `ZXR_MAIN_CAD`;
- CAD 2 (`0x2xxxxxxx`) = second codec, matching `ZXR_DBPRO_CAD`.

`InitVerbs_<SSID>` is a per-device registry extension; no INF writes it.

`ctHDb` is a **lower filter of `hdaudbus`** (`ctHda.inf [HDABusFilter.AddReg]`,
`LowerFilters=cthdb`), so in the Windows stack it runs at bus/codec start,
before the `ctHda` function driver's codec init and FLS load (the exact
interleaving is inferred; see §6). In Linux the equivalent insertion point is
the top of `zxr_prepare_codec()` (`cards/z/zxr/zxr_seq.c:538`), before
`zxr_init_verbs()` (`:617`) and before `creative_zxr_load_firmware()`
(`cards/z/zxr/zxr_core.c:2058`).

---

## 2. Per-entry mapping

Reference code:

- `zxr_init_verbs()` — `cards/z/zxr/zxr_seq.c:114`, **43** node-`0x15`/CAD-1
  entries (largely the ctHda default-patch tail plus extras).
- `zxr_pll()` — `cards/z/zxr/zxr_seq.c:66` (8051 address + PLL/PMU write);
  called with `0x49/0x88` at `:616` and with the clock registers at `:225/:237`.
- `0x70a = 1` — `cards/z/zxr/zxr_seq.c:613`;
  `0x70a = 0` — `cards/z/zxr/zxr_core.c:2202` (shutdown only).
- No Z-family file sends `0x7a1/0x7a2/0x7a3`, `0x218`, `0x73e`, `0x503`,
  `0x522`, `0x523`, `0x78c` or `0x78b`. `0x793` exists only as the AE-9
  constant `CREATIVE_VERB_SET_NODE_WORD_LO` (`cards/common/creative_seq.h:34`)
  and has no Z caller.
- The tree has no `z_seq.c`/`z_core.c` yet; the existing names are
  `cards/z/z/z.c` (Z/Zx/Z SE card file, currently empty), `cards/z/z_cards.c`
  (descriptors) and `cards/z/zxr/zxr_{seq,core}.c`.

Status legend: **present** = same CAD/node/verb/value is already sent;
**helper** = the verb mechanism exists but this value/sequence does not;
**missing** = no Z-family code sends it.

Across the 78 CAD-1 entries (21+37+20): **3 present** (`0x70a=1` once per
table), **3 shutdown-only** (`0x70a=0` at the end of each table), **16 helper**
(`0x70d`/`0x70c` values), and **56 fully missing**.

#### Recon3D table (`VA 0x16310`, file `0x4310`)

| i | file | dword | cad/node/verb/val | status | target |
|---:|---|---|---|---|---|
| 0 | `0x04310` | `0x11570d09` | 1/`0x15`/`0x70d`/`0x09` | helper exists (`zxr_pll`); this value missing | n/a (Recon3D) |
| 1 | `0x04314` | `0x11570c23` | 1/`0x15`/`0x70c`/`0x23` | helper exists (`zxr_pll`); this value missing | n/a (Recon3D) |
| 2 | `0x04318` | `0x11570a01` | 1/`0x15`/`0x70a`/`0x01` | present (`zxr_seq.c:613`) | existing |
| 3 | `0x0431c` | `0x1027a1e4` | 1/`0x02`/`0x7a1`/`0xe4` | missing | n/a (Recon3D) |
| 4 | `0x04320` | `0x1027a205` | 1/`0x02`/`0x7a2`/`0x05` | missing | n/a (Recon3D) |
| 5 | `0x04324` | `0x1027a30a` | 1/`0x02`/`0x7a3`/`0x0a` | missing | n/a (Recon3D) |
| 6 | `0x04328` | `0x1037a1e4` | 1/`0x03`/`0x7a1`/`0xe4` | missing | n/a (Recon3D) |
| 7 | `0x0432c` | `0x1037a205` | 1/`0x03`/`0x7a2`/`0x05` | missing | n/a (Recon3D) |
| 8 | `0x04330` | `0x1037a30a` | 1/`0x03`/`0x7a3`/`0x0a` | missing | n/a (Recon3D) |
| 9 | `0x04334` | `0x1057a1e0` | 1/`0x05`/`0x7a1`/`0xe0` | missing | n/a (Recon3D) |
| 10 | `0x04338` | `0x1057a201` | 1/`0x05`/`0x7a2`/`0x01` | missing | n/a (Recon3D) |
| 11 | `0x0433c` | `0x1057a30a` | 1/`0x05`/`0x7a3`/`0x0a` | missing | n/a (Recon3D) |
| 12 | `0x04340` | `0x1077a1e4` | 1/`0x07`/`0x7a1`/`0xe4` | missing | n/a (Recon3D) |
| 13 | `0x04344` | `0x1077a201` | 1/`0x07`/`0x7a2`/`0x01` | missing | n/a (Recon3D) |
| 14 | `0x04348` | `0x1077a30a` | 1/`0x07`/`0x7a3`/`0x0a` | missing | n/a (Recon3D) |
| 15 | `0x0434c` | `0x1097a1f0` | 1/`0x09`/`0x7a1`/`0xf0` | missing | n/a (Recon3D) |
| 16 | `0x04350` | `0x1097a201` | 1/`0x09`/`0x7a2`/`0x01` | missing | n/a (Recon3D) |
| 17 | `0x04354` | `0x1097a30a` | 1/`0x09`/`0x7a3`/`0x0a` | missing | n/a (Recon3D) |
| 18 | `0x04358` | `0x10c78c02` | 1/`0x0c`/`0x78c`/`0x02` | missing | n/a (Recon3D) |
| 19 | `0x0435c` | `0x10e78b04` | 1/`0x0e`/`0x78b`/`0x04` | missing | n/a (Recon3D) |
| 20 | `0x04360` | `0x11570a00` | 1/`0x15`/`0x70a`/`0x00` | verb at shutdown only (`zxr_core.c:2202`); table sends it at end | n/a (Recon3D) |

#### Zx table (`VA 0x16370`, file `0x4370`)

| i | file | dword | cad/node/verb/val | status | target |
|---:|---|---|---|---|---|
| 0 | `0x04370` | `0x11570d09` | 1/`0x15`/`0x70d`/`0x09` | helper exists (`zxr_pll`); this value missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 1 | `0x04374` | `0x11570c23` | 1/`0x15`/`0x70c`/`0x23` | helper exists (`zxr_pll`); this value missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 2 | `0x04378` | `0x11570a01` | 1/`0x15`/`0x70a`/`0x01` | present (`zxr_seq.c:613`) | existing |
| 3 | `0x0437c` | `0x1027a1e4` | 1/`0x02`/`0x7a1`/`0xe4` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 4 | `0x04380` | `0x1027a205` | 1/`0x02`/`0x7a2`/`0x05` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 5 | `0x04384` | `0x1027a30a` | 1/`0x02`/`0x7a3`/`0x0a` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 6 | `0x04388` | `0x1037a1e4` | 1/`0x03`/`0x7a1`/`0xe4` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 7 | `0x0438c` | `0x1037a205` | 1/`0x03`/`0x7a2`/`0x05` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 8 | `0x04390` | `0x1037a30a` | 1/`0x03`/`0x7a3`/`0x0a` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 9 | `0x04394` | `0x1057a1e0` | 1/`0x05`/`0x7a1`/`0xe0` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 10 | `0x04398` | `0x1057a201` | 1/`0x05`/`0x7a2`/`0x01` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 11 | `0x0439c` | `0x1057a30a` | 1/`0x05`/`0x7a3`/`0x0a` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 12 | `0x043a0` | `0x1077a1e4` | 1/`0x07`/`0x7a1`/`0xe4` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 13 | `0x043a4` | `0x1077a201` | 1/`0x07`/`0x7a2`/`0x01` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 14 | `0x043a8` | `0x1077a30a` | 1/`0x07`/`0x7a3`/`0x0a` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 15 | `0x043ac` | `0x1097a1f0` | 1/`0x09`/`0x7a1`/`0xf0` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 16 | `0x043b0` | `0x1097a201` | 1/`0x09`/`0x7a2`/`0x01` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 17 | `0x043b4` | `0x1097a30a` | 1/`0x09`/`0x7a3`/`0x0a` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 18 | `0x043b8` | `0x10c78c02` | 1/`0x0c`/`0x78c`/`0x02` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 19 | `0x043bc` | `0x10e78b04` | 1/`0x0e`/`0x78b`/`0x04` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 20 | `0x043c0` | `0x11570d40` | 1/`0x15`/`0x70d`/`0x40` | helper exists (`zxr_pll`); this value missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 21 | `0x043c4` | `0x11570c02` | 1/`0x15`/`0x70c`/`0x02` | helper exists (`zxr_pll`); this value missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 22 | `0x043c8` | `0x11570d41` | 1/`0x15`/`0x70d`/`0x41` | helper exists (`zxr_pll`); this value missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 23 | `0x043cc` | `0x11570c02` | 1/`0x15`/`0x70c`/`0x02` | helper exists (`zxr_pll`); this value missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 24 | `0x043d0` | `0x11570d45` | 1/`0x15`/`0x70d`/`0x45` | helper exists (`zxr_pll`); this value missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 25 | `0x043d4` | `0x11570c02` | 1/`0x15`/`0x70c`/`0x02` | helper exists (`zxr_pll`); this value missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 26 | `0x043d8` | `0x11550390` | 1/`0x15`/`0x503`/`0x90` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 27 | `0x043dc` | `0x11552393` | 1/`0x15`/`0x523`/`0x93` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 28 | `0x043e0` | `0x10621831` | 1/`0x06`/`0x218`/`0x31` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 29 | `0x043e4` | `0x10673e80` | 1/`0x06`/`0x73e`/`0x80` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 30 | `0x043e8` | `0x11570d43` | 1/`0x15`/`0x70d`/`0x43` | helper exists (`zxr_pll`); this value missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 31 | `0x043ec` | `0x11570c06` | 1/`0x15`/`0x70c`/`0x06` | helper exists (`zxr_pll`); this value missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 32 | `0x043f0` | `0x10679300` | 1/`0x06`/`0x793`/`0x00` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 33 | `0x043f4` | `0x11552390` | 1/`0x15`/`0x523`/`0x90` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 34 | `0x043f8` | `0x10670d01` | 1/`0x06`/`0x70d`/`0x01` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 35 | `0x043fc` | `0x11552290` | 1/`0x15`/`0x522`/`0x90` | missing | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |
| 36 | `0x04400` | `0x11570a00` | 1/`0x15`/`0x70a`/`0x00` | verb at shutdown only (`zxr_core.c:2202`); table sends it at end | `z_send_type_verbs()` (`cards/z/z_seq.c`, new) |

#### ZxR table (`VA 0x16410`, file `0x4410`)

| i | file | dword | cad/node/verb/val | status | target |
|---:|---|---|---|---|---|
| 0 | `0x04410` | `0x11570d09` | 1/`0x15`/`0x70d`/`0x09` | helper exists (`zxr_pll`); this value missing | `zxr_send_type_verbs()` (`cards/z/zxr/zxr_seq.c`, new) |
| 1 | `0x04414` | `0x11570c23` | 1/`0x15`/`0x70c`/`0x23` | helper exists (`zxr_pll`); this value missing | `zxr_send_type_verbs()` (`cards/z/zxr/zxr_seq.c`, new) |
| 2 | `0x04418` | `0x11570a01` | 1/`0x15`/`0x70a`/`0x01` | present (`zxr_seq.c:613`) | existing |
| 3 | `0x0441c` | `0x1027a1e4` | 1/`0x02`/`0x7a1`/`0xe4` | missing | `zxr_send_type_verbs()` (`cards/z/zxr/zxr_seq.c`, new) |
| 4 | `0x04420` | `0x1027a205` | 1/`0x02`/`0x7a2`/`0x05` | missing | `zxr_send_type_verbs()` (`cards/z/zxr/zxr_seq.c`, new) |
| 5 | `0x04424` | `0x1027a30a` | 1/`0x02`/`0x7a3`/`0x0a` | missing | `zxr_send_type_verbs()` (`cards/z/zxr/zxr_seq.c`, new) |
| 6 | `0x04428` | `0x1067a1e0` | 1/`0x06`/`0x7a1`/`0xe0` | missing | `zxr_send_type_verbs()` (`cards/z/zxr/zxr_seq.c`, new) |
| 7 | `0x0442c` | `0x1067a205` | 1/`0x06`/`0x7a2`/`0x05` | missing | `zxr_send_type_verbs()` (`cards/z/zxr/zxr_seq.c`, new) |
| 8 | `0x04430` | `0x1067a30a` | 1/`0x06`/`0x7a3`/`0x0a` | missing | `zxr_send_type_verbs()` (`cards/z/zxr/zxr_seq.c`, new) |
| 9 | `0x04434` | `0x1077a1e4` | 1/`0x07`/`0x7a1`/`0xe4` | missing | `zxr_send_type_verbs()` (`cards/z/zxr/zxr_seq.c`, new) |
| 10 | `0x04438` | `0x1077a201` | 1/`0x07`/`0x7a2`/`0x01` | missing | `zxr_send_type_verbs()` (`cards/z/zxr/zxr_seq.c`, new) |
| 11 | `0x0443c` | `0x1077a30a` | 1/`0x07`/`0x7a3`/`0x0a` | missing | `zxr_send_type_verbs()` (`cards/z/zxr/zxr_seq.c`, new) |
| 12 | `0x04440` | `0x10621831` | 1/`0x06`/`0x218`/`0x31` | missing | `zxr_send_type_verbs()` (`cards/z/zxr/zxr_seq.c`, new) |
| 13 | `0x04444` | `0x10673e80` | 1/`0x06`/`0x73e`/`0x80` | missing | `zxr_send_type_verbs()` (`cards/z/zxr/zxr_seq.c`, new) |
| 14 | `0x04448` | `0x11570d44` | 1/`0x15`/`0x70d`/`0x44` | helper exists (`zxr_pll`); this value missing | `zxr_send_type_verbs()` (`cards/z/zxr/zxr_seq.c`, new) |
| 15 | `0x0444c` | `0x11570c06` | 1/`0x15`/`0x70c`/`0x06` | helper exists (`zxr_pll`); this value missing | `zxr_send_type_verbs()` (`cards/z/zxr/zxr_seq.c`, new) |
| 16 | `0x04450` | `0x10679300` | 1/`0x06`/`0x793`/`0x00` | missing | `zxr_send_type_verbs()` (`cards/z/zxr/zxr_seq.c`, new) |
| 17 | `0x04454` | `0x11552390` | 1/`0x15`/`0x523`/`0x90` | missing | `zxr_send_type_verbs()` (`cards/z/zxr/zxr_seq.c`, new) |
| 18 | `0x04458` | `0x10670d01` | 1/`0x06`/`0x70d`/`0x01` | missing | `zxr_send_type_verbs()` (`cards/z/zxr/zxr_seq.c`, new) |
| 19 | `0x0445c` | `0x11570a00` | 1/`0x15`/`0x70a`/`0x00` | verb at shutdown only (`zxr_core.c:2202`); table sends it at end | `zxr_send_type_verbs()` (`cards/z/zxr/zxr_seq.c`, new) |

---

## 3. Table relationships, family vs card-only

### 3.1 Recon3D is a strict subset of Zx

`Recon3D[0..19] == Zx[0..19]` byte-for-byte, and `Recon3D[20]` is the same
`0x11570a00` as `Zx[36]`. Recon3D has **no unique dword**. It is not a Z card;
the table only matters as evidence that `Zx` grew out of it.

### 3.2 ZxR vs Zx

Of the 20 ZxR dwords, **16 occur verbatim in the Zx table** (ZxR indices
0-5, 9-13, 15-19). The four ZxR-only dwords are:

```text
0x1067a1e0  node 0x06  verb 0x7a1  val 0xe0
0x1067a205  node 0x06  verb 0x7a2  val 0x05
0x1067a30a  node 0x06  verb 0x7a3  val 0x0a
0x11570d44  node 0x15  verb 0x70d  val 0x44
```

The Zx table has 21 dwords not in ZxR: the node `0x03`, `0x05` and `0x09`
`7a1/7a2/7a3` triples (9), `0x78c/0x78b` (2), the `0x70d=0x40/0x41/0x45`
+ `0x70c=0x02` groups (6), `0x70d=0x43` (1), `0x503=0x90` (1),
`0x523=0x93` (1), and `0x522=0x90` (1). **ZxR is not a superset of Zx and
vice versa; keep both tables.**

### 3.3 Family-shared vs card-only

| group | dwords | used by | Linux target |
|---|---:|---|---|
| Zx table | 37 | Z, Zx, Z SE (`0023/24/25/27/28`) | `cards/z/z_seq.c` — new `z_send_type_verbs()` |
| ZxR table | 20 | ZxR (`0033`) | `cards/z/zxr/zxr_seq.c` — new `zxr_send_type_verbs()` |
| Recon3D table | 21 | Recon3D, not Z | none (n/a) |
| DBpro table | 248 | ZxR with DBpro (`003F`, codec 2) | `cards/z/zxr/zxr_seq.c` — new `zxr_dbpro_init()` |

The Zx table is the family-shared Z/Zx/Z SE payload. The ZxR table and the
248-dword DBpro table are card-only (ZxR). No table is shared with AE.

### 3.4 2014 `6.0.102.0032` delta

All four tables are **byte-identical** in 2014 and 2020/0075 (same VAs; only
the file offsets shift because `.data` raw moved `0x3e00 -> 0x4000`):

| table | 2014 file | 2020/0075 file | equal |
|---|---:|---:|---|
| Recon3D 21 | `0x4110` | `0x4310` | yes |
| Zx 37 | `0x4170` | `0x4370` | yes |
| ZxR 20 | `0x4210` | `0x4410` | yes |
| DBpro 248 | `0x4260` | `0x4460` | yes |

`ctHda`'s 32-dword default patch is also identical 2014 vs 0075. There is no
2014-specific codec-type delta to preserve.

---

## 4. The 248-dword table is the DBpro (CAD 2) init

`VA 0x16460` (RVA `0x6460`, file `0x4460`, 992 B), sha256
`a1f7a26ed3d733c2b21701124a067a77833479d27fad09cb4a03ccad02ee3b1e`.
All 248 dwords have CAD 2. Node histogram:
`0x15:213, 0x0c:5, 0x0e:5, 0x11:4, 0x05:3, 0x07:3, 0x08:3, 0x09:3,
0x0d:1, 0x0f:1, 0x10:1, 0x12:1, 0x13:1, 0x17:1, 0x18:1`.

Overlap with main-codec sequences (comparing the low 28 bits, i.e. ignoring
CAD): 55/248 match an entry in `zxr_init_verbs`, 52/248 match the ctHda
default patch, 8/20 ZxR-table dwords occur here. **No full dword matches,
because every entry is CAD 2.** Linux currently has no CAD-2 init: the DBpro
functions only wake nodes and configure capture (`creative_zxr_dbpro_ready()`,
`zxr_line_in_apply_locked()`), but never send this block.

This corrects 01b's "shared post-init" wording: the second-SSID trigger and the
CAD-2 encoding identify the table as the **DBpro codec init**, not a block sent
to every Z card. A Z / Zx / Z SE system has no second `1102xxxx` codec, so it
never sends the 248 dwords.

Target: `zxr_dbpro_init()` in `cards/z/zxr/zxr_seq.c`, called once when
`codec_ok_mask & BIT(ZXR_DBPRO_CAD)`. The safest existing call sites are
`creative_zxr_dbpro_ready()` after the CAD-2 wake, or `zxr_prepare_codec()`
after `zxr_hda_start()` confirmed codec 2; the Windows order (bus init, before
`ctHda`) suggests doing it before the main FLS load. The table ends with
`0x70a = 0`; see §5.4.

Per-entry dump (index, file offset, dword):

```
000 0x04460 0x21570d09 | 001 0x04464 0x21570c23 | 002 0x04468 0x21570a01 | 003 0x0446c 0x21570df0
004 0x04470 0x21570efe | 005 0x04474 0x21570775 | 006 0x04478 0x215707d3 | 007 0x0447c 0x21570709
008 0x04480 0x21570753 | 009 0x04484 0x215707d4 | 010 0x04488 0x215707ef | 011 0x0448c 0x21570775
012 0x04490 0x215707d3 | 013 0x04494 0x21570709 | 014 0x04498 0x21570702 | 015 0x0449c 0x21570737
016 0x044a0 0x21570778 | 017 0x044a4 0x21553cce | 018 0x044a8 0x215575c9 | 019 0x044ac 0x21553dce
020 0x044b0 0x2155b7c9 | 021 0x044b4 0x21570de8 | 022 0x044b8 0x21570efe | 023 0x044bc 0x21570702
024 0x044c0 0x21570768 | 025 0x044c4 0x21570762 | 026 0x044c8 0x21553ace | 027 0x044cc 0x215546c9
028 0x044d0 0x21553bce | 029 0x044d4 0x2155e8c9 | 030 0x044d8 0x21570f02 | 031 0x044dc 0x21570d49
032 0x044e0 0x21570c88 | 033 0x044e4 0x21570d20 | 034 0x044e8 0x21570e19 | 035 0x044ec 0x21570700
036 0x044f0 0x21571a05 | 037 0x044f4 0x21571b29 | 038 0x044f8 0x21571a04 | 039 0x044fc 0x21571b29
040 0x04500 0x2057a1e0 | 041 0x04504 0x2057a201 | 042 0x04508 0x2057a30a | 043 0x0450c 0x2077a1e4
044 0x04510 0x2077a201 | 045 0x04514 0x2077a30a | 046 0x04518 0x2087a1e4 | 047 0x0451c 0x2087a201
048 0x04520 0x2087a30a | 049 0x04524 0x2097a1f0 | 050 0x04528 0x2097a201 | 051 0x0452c 0x2097a30a
052 0x04530 0x21570df2 | 053 0x04534 0x21570e17 | 054 0x04538 0x21570799 | 055 0x0453c 0x21570d37
056 0x04540 0x21570e0a | 057 0x04544 0x21570789 | 058 0x04548 0x21570d00 | 059 0x0454c 0x21570ef0
060 0x04550 0x21570702 | 061 0x04554 0x215707f6 | 062 0x04558 0x21570700 | 063 0x0455c 0x215707bf
064 0x04560 0x21570707 | 065 0x04564 0x215707fa | 066 0x04568 0x21570775 | 067 0x0456c 0x215707d3
068 0x04570 0x21570752 | 069 0x04574 0x215707bb | 070 0x04578 0x21570700 | 071 0x0457c 0x21570704
072 0x04580 0x21570753 | 073 0x04584 0x215707d4 | 074 0x04588 0x215707f7 | 075 0x0458c 0x21570722
076 0x04590 0x21570743 | 077 0x04594 0x215707d4 | 078 0x04598 0x21570708 | 079 0x0459c 0x21570722
080 0x045a0 0x21570790 | 081 0x045a4 0x21570707 | 082 0x045a8 0x2157073e | 083 0x045ac 0x215707e0
084 0x045b0 0x215707b4 | 085 0x045b4 0x21570700 | 086 0x045b8 0x21570702 | 087 0x045bc 0x215707c3
088 0x045c0 0x21570722 | 089 0x045c4 0x215707d3 | 090 0x045c8 0x21570722 | 091 0x045cc 0x21570712
092 0x045d0 0x215707f6 | 093 0x045d4 0x21570755 | 094 0x045d8 0x21570711 | 095 0x045dc 0x21570714
096 0x045e0 0x21570740 | 097 0x045e4 0x21570701 | 098 0x045e8 0x21570722 | 099 0x045ec 0x21570774
100 0x045f0 0x21570702 | 101 0x045f4 0x21570742 | 102 0x045f8 0x2157077d | 103 0x045fc 0x21570780
104 0x04600 0x21570703 | 105 0x04604 0x21570712 | 106 0x04608 0x215707f6 | 107 0x0460c 0x21570755
108 0x04610 0x2157077d | 109 0x04614 0x21570718 | 110 0x04618 0x2157077e | 111 0x0461c 0x215707a1
112 0x04620 0x2157077f | 113 0x04624 0x21570704 | 114 0x04628 0x21570712 | 115 0x0462c 0x2157077c
116 0x04630 0x21570794 | 117 0x04634 0x215707ef | 118 0x04638 0x215707d2 | 119 0x0463c 0x2157070f
120 0x04640 0x21570754 | 121 0x04644 0x21570701 | 122 0x04648 0x21570760 | 123 0x0464c 0x21570702
124 0x04650 0x215707c2 | 125 0x04654 0x2157070f | 126 0x04658 0x21570711 | 127 0x0465c 0x21570714
128 0x04660 0x21570750 | 129 0x04664 0x2157072c | 130 0x04668 0x21570790 | 131 0x0466c 0x21570715
132 0x04670 0x21570779 | 133 0x04674 0x215707e0 | 134 0x04678 0x21570775 | 135 0x0467c 0x215707f0
136 0x04680 0x21570704 | 137 0x04684 0x215707a4 | 138 0x04688 0x215707ff | 139 0x0468c 0x215707ae
140 0x04690 0x215707f0 | 141 0x04694 0x2157077d | 142 0x04698 0x21570719 | 143 0x0469c 0x21570711
144 0x046a0 0x2157075d | 145 0x046a4 0x215707ef | 146 0x046a8 0x21570724 | 147 0x046ac 0x21570704
148 0x046b0 0x215707ff | 149 0x046b4 0x215707ee | 150 0x046b8 0x21570734 | 151 0x046bc 0x21570700
152 0x046c0 0x215707fe | 153 0x046c4 0x21570712 | 154 0x046c8 0x2157077b | 155 0x046cc 0x21570782
156 0x046d0 0x215707e4 | 157 0x046d4 0x21570742 | 158 0x046d8 0x215707b4 | 159 0x046dc 0x21570742
160 0x046e0 0x215707b5 | 161 0x046e4 0x21570743 | 162 0x046e8 0x215707b6 | 163 0x046ec 0x21570702
164 0x046f0 0x21570720 | 165 0x046f4 0x2157070f | 166 0x046f8 0x21570703 | 167 0x046fc 0x21570753
168 0x04700 0x215707b6 | 169 0x04704 0x215707fd | 170 0x04708 0x21570742 | 171 0x0470c 0x215707b7
172 0x04710 0x215707f5 | 173 0x04714 0x215707bc | 174 0x04718 0x21570722 | 175 0x0471c 0x21570702
176 0x04720 0x215707f6 | 177 0x04724 0x21570722 | 178 0x04728 0x215707bd | 179 0x0472c 0x21570701
180 0x04730 0x215707fa | 181 0x04734 0x21570722 | 182 0x04738 0x21570d1e | 183 0x0473c 0x21570ef7
184 0x04740 0x215707f0 | 185 0x04744 0x2157072d | 186 0x04748 0x21570d24 | 187 0x0474c 0x21570ef7
188 0x04750 0x215707f0 | 189 0x04754 0x2157071f | 190 0x04758 0x21570d82 | 191 0x0475c 0x21570ef9
192 0x04760 0x215707f0 | 193 0x04764 0x21570703 | 194 0x04768 0x21570d66 | 195 0x0476c 0x21570efa
196 0x04770 0x215707f0 | 197 0x04774 0x21570776 | 198 0x04778 0x20c78c01 | 199 0x0477c 0x20e78b02
200 0x04780 0x20179453 | 201 0x04784 0x21779400 | 202 0x04788 0x21570a00 | 203 0x0478c 0x21570d40
204 0x04790 0x21570c0c | 205 0x04794 0x21570d43 | 206 0x04798 0x21570c0b | 207 0x0479c 0x21570d51
208 0x047a0 0x21570cb8 | 209 0x047a4 0x21570d44 | 210 0x047a8 0x21570c08 | 211 0x047ac 0x21570d45
212 0x047b0 0x21570c00 | 213 0x047b4 0x21570d52 | 214 0x047b8 0x21570c0d | 215 0x047bc 0x21572583
216 0x047c0 0x21509010 | 217 0x047c4 0x21510018 | 218 0x047c8 0x21531100 | 219 0x047cc 0x21540002
220 0x047d0 0x21571718 | 221 0x047d4 0x21571812 | 222 0x047d8 0x21571719 | 223 0x047dc 0x215718c4
224 0x047e0 0x21571717 | 225 0x047e4 0x21571810 | 226 0x047e8 0x21570d92 | 227 0x047ec 0x21570efa
228 0x047f0 0x21570722 | 229 0x047f4 0x20b71f41 | 230 0x047f8 0x20c71cf0 | 231 0x047fc 0x20c71d21
232 0x04800 0x20c71e45 | 233 0x04804 0x20c71f01 | 234 0x04808 0x20d71f41 | 235 0x0480c 0x20e71cf0
236 0x04810 0x20e71d11 | 237 0x04814 0x20e71ec5 | 238 0x04818 0x20e71f01 | 239 0x0481c 0x20f71f41
240 0x04820 0x21071f42 | 241 0x04824 0x21171cf0 | 242 0x04828 0x21171d71 | 243 0x0482c 0x21171e94
244 0x04830 0x21171f01 | 245 0x04834 0x21271f41 | 246 0x04838 0x21371f50 | 247 0x0483c 0x21871f50

```

---

## 5. Codec type vs FLS: what Z / Zx / Z SE must load

### 5.1 They are independent selectors

- **Codec type** comes from `HKLM\SYSTEM\CurrentControlSet\Control\cthdb\CodecConfig\CodecType_<SSID>`
  (`ctHda.inf:109-114`) and selects the CAD-1 HDA verb table in `ctHDb`.
- **Firmware row** comes from `DriverSettings\Context` in `ctHda`, not from the
  codec type. `ctHda` contains no `Zx`/`ZxR`/`CodecType` string.

So a Z card gets the same `Zx` verbs regardless of which FLS row a user
context selects.

### 5.2 FLS rows (from 01b / findings 11)

`ctHda.sys` matrix `VA 0x10a440` (file `0xf8840`):

- row 0 = `img0`, 655,436 B, `90ba1de2…` — always loaded first;
- row 1 = `img1`, 432 B, `ecc0740b…` — loaded by default (`Context = 0`);
- row 2 = `img2+img3+img4` (30,684 + 6,896 + 2,584) — `Context = 1`;
- row 5 = `img9+img10` (34,784 + 1,048) — `Context = 2`;
- rows 3/4 only via the raw-row encoding.

`Context` remap at `0x14560`: 0→1, 1→2, 2→5; the field is at `ctx+0x2e4`
in 0074/0075 (2014: `ctx+0x2dc`).

### 5.3 Z / Zx / Z SE bring-up

Minimum Windows-parity sequence:

1. Send the **Zx 37-dword table** to CAD 1 (node/verb/value as in §2), at the
   top of `zxr_prepare_codec()`.
2. Run the existing `zxr_prepare_codec()` body unchanged: `0x70a = 1`,
   `zxr_pll(0x49, 0x88)`, `zxr_init_verbs()`, `zxr_set_clocks()`.
3. Load **row 0** (`90ba1de2…`, 655,436 B), then **row 1** (432 B) via the
   `Context = 0` path. No row 2/5 unless the user selects that context.
4. No DBpro table (no codec 2).
5. Then the normal output/GPIO/DAC init from the INF (01b §2).

ZxR is the same except step 1 uses the **ZxR 20-dword table**, and step 4 sends
the **248-dword DBpro table** to CAD 2 if `003F`/codec 2 is present.

### 5.4 Ordering caveat: the trailing `0x70a = 0`

Every type table ends with `0x70a = 0` (CAD 1, node `0x15`), while the same
table includes `0x70a = 1` at index 2. Linux currently enables CT extensions at
`zxr_seq.c:613`, then keeps them on until shutdown (`zxr_core.c:2202`). If the
table is replayed verbatim **after** line 613 it would disable the extensions
just before the FLS load. Two safe options:

- send the type table at the very top of `zxr_prepare_codec()` (before line
  613), so the existing `0x70a = 1` re-enables them, or
- drop the final `0x70a = 0` from the Linux table (it may be a
  transaction/terminator marker rather than a real disable).

This is a behavioural unknown; do not silently replay the last dword after the
existing enable.

### 5.5 Current Linux firmware policy differs

`cards/z/zxr/zxr_dsp.c` loads `ctefx.bin` (`dcf71cab…`) and waits at
`0x40004`; the Windows package loads the embedded `90ba1de2…` image + 432-byte
overlay. The codec-type tables are independent of that choice, but a full
Windows-parity bring-up needs the row-0/row-1 FLS path (or a deliberate
decision to keep `ctefx.bin` and accept the different DSP image).

---

## 6. Unknowns

- Semantics of the vendor verbs `0x7a1/0x7a2/0x7a3`, `0x78c/0x78b`,
  `0x503/0x522/0x523`, `0x218`, `0x73e`, `0x793` are not decoded. They are
  raw dwords; do not invent names.
- The trailing `0x70a = 0` is either a real disable or a table terminator.
- Exact Windows ordering between the `ctHDb` bus-filter init and `ctHda`'s
  default patch/FLS is inferred from the filter/bus relationship, not traced.
- The 248-dword DBpro table's trigger is the second SSID field at `[rsp+0xa0]`;
  the exact codec enumeration and whether it is sent on every wake are not
  proven.
- No Windows trace of `CodecType`/`Context` values was taken here; the INF
  defaults are the only evidence.

---

## 7. What this means for our driver

1. **Add the Zx 37-dword table first.** It is the whole Z/Zx/Z SE codec-type
   gap, and it is shared by all five SSIDs. Put it in a new `cards/z/z_seq.c`
   as `z_send_type_verbs()` and call it from the family prepare path before
   `zxr_init_verbs()`/FLS.
2. **Add the ZxR 20-dword table** in `cards/z/zxr/zxr_seq.c`. It is not a
   subset of Zx; keep both.
3. **Add `zxr_dbpro_init()` with the 248 dwords** for codec 2, gated on DBpro.
   No CAD-2 init exists today; this is the largest single missing block.
4. **Use the CAD constants that already exist** (`ZXR_MAIN_CAD 1`,
   `ZXR_DBPRO_CAD 2`) and send with `creative_corb_send_verb_sync()` through a
   raw `zxr_read()`-style helper, not `zxr_chip_verb()` (which always uses
   CAD 1 / node `0x15`).
5. **Do not map these verbs onto `zxr_init_verbs()`.** The type tables are a
   separate, earlier codec init; only `0x70a = 1` overlaps exactly.
6. **Keep the 2014 offsets in mind** (`0x4110/0x4170/0x4210/0x4260`) if
   cross-checking against the CD build; the values are identical.
7. **Decide the FLS policy separately.** Codec-type tables work with either
   `ctefx.bin` or the Windows row-0/row-1 images; Windows parity for Z/Zx/Z SE
   means row 0 + row 1, not a codec-type-selected image.


