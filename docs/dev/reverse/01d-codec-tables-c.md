# 01d — C-ready CAD-1 codec-type tables

Workstream 1d. C-ready form of the two CAD-1 tables extracted in
[01c](01c-cthdb-codec-tables.md). No source edit, no QEMU. Values are the
0075 `ctHDb.sys` dwords; 0074/0075 are byte-identical and 2014 has the same
values at file offsets `-0x200`.

Source table hashes:

| table | sha256 |
|---|---|
| Zx 37 | `65fd7ef39d9fdbfcade90a6b97af18890ab1af78b11b8ccce8af8ec311553d91` |
| ZxR 20 | `8df1314dfa8af6f8a5cb4e25a3571789e575c123162636dc439e660d11a9d3dc` |

Each dword is already a full HDA/ICW word:
`(cad << 28) | (nid << 20) | (verb << 8) | value` with **cad = 1**.
Do **not** pass these through `creative_verb()` again. Send them verbatim to
`AZX_REG_IC` (`BAR+0x60`) via `creative_icw_send_verb()`
(`creative_core.c:436`), which performs the CA0132 IRS (`0x68`) handshake.

---

## 1. Tables

### 1.1 `z_type_verbs[]` — 37 dwords, Z / Zx / Z SE

Comments give the 0075 file offset and the decoded register/value. `shared`
means the same dword also occurs in `zxr_type_verbs[]`; `Zx-only` means it does
not.

```c
static const u32 z_type_verbs[] = {
	/* 0x04370: CAD1 nid 0x15, 0x70d = 0x09 (shared with ZxR) */
	0x11570d09,
	/* 0x04374: CAD1 nid 0x15, 0x70c = 0x23 (shared with ZxR) */
	0x11570c23,
	/* 0x04378: CAD1 nid 0x15, 0x70a = 0x01 (shared with ZxR) */
	0x11570a01,
	/* 0x0437c: CAD1 nid 0x02, 0x7a1 = 0xe4 (shared with ZxR) */
	0x1027a1e4,
	/* 0x04380: CAD1 nid 0x02, 0x7a2 = 0x05 (shared with ZxR) */
	0x1027a205,
	/* 0x04384: CAD1 nid 0x02, 0x7a3 = 0x0a (shared with ZxR) */
	0x1027a30a,
	/* 0x04388: CAD1 nid 0x03, 0x7a1 = 0xe4 (Zx-only) */
	0x1037a1e4,
	/* 0x0438c: CAD1 nid 0x03, 0x7a2 = 0x05 (Zx-only) */
	0x1037a205,
	/* 0x04390: CAD1 nid 0x03, 0x7a3 = 0x0a (Zx-only) */
	0x1037a30a,
	/* 0x04394: CAD1 nid 0x05, 0x7a1 = 0xe0 (Zx-only) */
	0x1057a1e0,
	/* 0x04398: CAD1 nid 0x05, 0x7a2 = 0x01 (Zx-only) */
	0x1057a201,
	/* 0x0439c: CAD1 nid 0x05, 0x7a3 = 0x0a (Zx-only) */
	0x1057a30a,
	/* 0x043a0: CAD1 nid 0x07, 0x7a1 = 0xe4 (shared with ZxR) */
	0x1077a1e4,
	/* 0x043a4: CAD1 nid 0x07, 0x7a2 = 0x01 (shared with ZxR) */
	0x1077a201,
	/* 0x043a8: CAD1 nid 0x07, 0x7a3 = 0x0a (shared with ZxR) */
	0x1077a30a,
	/* 0x043ac: CAD1 nid 0x09, 0x7a1 = 0xf0 (Zx-only) */
	0x1097a1f0,
	/* 0x043b0: CAD1 nid 0x09, 0x7a2 = 0x01 (Zx-only) */
	0x1097a201,
	/* 0x043b4: CAD1 nid 0x09, 0x7a3 = 0x0a (Zx-only) */
	0x1097a30a,
	/* 0x043b8: CAD1 nid 0x0c, 0x78c = 0x02 (Zx-only) */
	0x10c78c02,
	/* 0x043bc: CAD1 nid 0x0e, 0x78b = 0x04 (Zx-only) */
	0x10e78b04,
	/* 0x043c0: CAD1 nid 0x15, 0x70d = 0x40 (Zx-only) */
	0x11570d40,
	/* 0x043c4: CAD1 nid 0x15, 0x70c = 0x02 (Zx-only) */
	0x11570c02,
	/* 0x043c8: CAD1 nid 0x15, 0x70d = 0x41 (Zx-only) */
	0x11570d41,
	/* 0x043cc: CAD1 nid 0x15, 0x70c = 0x02 (Zx-only) */
	0x11570c02,
	/* 0x043d0: CAD1 nid 0x15, 0x70d = 0x45 (Zx-only) */
	0x11570d45,
	/* 0x043d4: CAD1 nid 0x15, 0x70c = 0x02 (Zx-only) */
	0x11570c02,
	/* 0x043d8: CAD1 nid 0x15, 0x503 = 0x90 (Zx-only) */
	0x11550390,
	/* 0x043dc: CAD1 nid 0x15, 0x523 = 0x93 (Zx-only) */
	0x11552393,
	/* 0x043e0: CAD1 nid 0x06, 0x218 = 0x31 (shared with ZxR) */
	0x10621831,
	/* 0x043e4: CAD1 nid 0x06, 0x73e = 0x80 (shared with ZxR) */
	0x10673e80,
	/* 0x043e8: CAD1 nid 0x15, 0x70d = 0x43 (Zx-only) */
	0x11570d43,
	/* 0x043ec: CAD1 nid 0x15, 0x70c = 0x06 (shared with ZxR) */
	0x11570c06,
	/* 0x043f0: CAD1 nid 0x06, 0x793 = 0x00 (shared with ZxR) */
	0x10679300,
	/* 0x043f4: CAD1 nid 0x15, 0x523 = 0x90 (shared with ZxR) */
	0x11552390,
	/* 0x043f8: CAD1 nid 0x06, 0x70d = 0x01 (shared with ZxR) */
	0x10670d01,
	/* 0x043fc: CAD1 nid 0x15, 0x522 = 0x90 (Zx-only) */
	0x11552290,
	/* 0x04400: CAD1 nid 0x15, 0x70a = 0x00 (shared with ZxR) */
	0x11570a00,
};
```

### 1.2 `zxr_type_verbs[]` — 20 dwords, ZxR

```c
static const u32 zxr_type_verbs[] = {
	/* 0x04410: CAD1 nid 0x15, 0x70d = 0x09 (shared with Zx) */
	0x11570d09,
	/* 0x04414: CAD1 nid 0x15, 0x70c = 0x23 (shared with Zx) */
	0x11570c23,
	/* 0x04418: CAD1 nid 0x15, 0x70a = 0x01 (shared with Zx) */
	0x11570a01,
	/* 0x0441c: CAD1 nid 0x02, 0x7a1 = 0xe4 (shared with Zx) */
	0x1027a1e4,
	/* 0x04420: CAD1 nid 0x02, 0x7a2 = 0x05 (shared with Zx) */
	0x1027a205,
	/* 0x04424: CAD1 nid 0x02, 0x7a3 = 0x0a (shared with Zx) */
	0x1027a30a,
	/* 0x04428: CAD1 nid 0x06, 0x7a1 = 0xe0 (ZxR-only) */
	0x1067a1e0,
	/* 0x0442c: CAD1 nid 0x06, 0x7a2 = 0x05 (ZxR-only) */
	0x1067a205,
	/* 0x04430: CAD1 nid 0x06, 0x7a3 = 0x0a (ZxR-only) */
	0x1067a30a,
	/* 0x04434: CAD1 nid 0x07, 0x7a1 = 0xe4 (shared with Zx) */
	0x1077a1e4,
	/* 0x04438: CAD1 nid 0x07, 0x7a2 = 0x01 (shared with Zx) */
	0x1077a201,
	/* 0x0443c: CAD1 nid 0x07, 0x7a3 = 0x0a (shared with Zx) */
	0x1077a30a,
	/* 0x04440: CAD1 nid 0x06, 0x218 = 0x31 (shared with Zx) */
	0x10621831,
	/* 0x04444: CAD1 nid 0x06, 0x73e = 0x80 (shared with Zx) */
	0x10673e80,
	/* 0x04448: CAD1 nid 0x15, 0x70d = 0x44 (ZxR-only) */
	0x11570d44,
	/* 0x0444c: CAD1 nid 0x15, 0x70c = 0x06 (shared with Zx) */
	0x11570c06,
	/* 0x04450: CAD1 nid 0x06, 0x793 = 0x00 (shared with Zx) */
	0x10679300,
	/* 0x04454: CAD1 nid 0x15, 0x523 = 0x90 (shared with Zx) */
	0x11552390,
	/* 0x04458: CAD1 nid 0x06, 0x70d = 0x01 (shared with Zx) */
	0x10670d01,
	/* 0x0445c: CAD1 nid 0x15, 0x70a = 0x00 (shared with Zx) */
	0x11570a00,
};
```

---

## 2. Placement and the trailing `0x70a = 0`

### 2.1 Send before `creative_corb_init()`

`ctHDb` is a lower filter of `hdaudbus` and uses the **immediate command**
path (`ICW` `BAR+0x60`, `IRS` `BAR+0x68`), not CORB. The Linux equivalent is
`creative_icw_send_verb()`, which writes `AZX_REG_IC` (`0x60`) and drives
`AZX_REG_IRS` (`0x68`) exactly like `ctHDb!0x11ee4`.

The ICW path is only available **before** `creative_corb_init()`: that
function performs the ICS handoff from ICR to the RIRB ring. In the current
tree `creative_corb_init()` is called from `zxr_hda_start()` at
`cards/z/zxr/zxr_core.c:1974`, after `creative_hw_reset()`, GCTL/UNSOL and
STATESTS. The correct insertion is therefore:

```c
/* zxr_hda_start(), after STATESTS/pci_set_master(), before corb_init() */
err = z_send_type_verbs(chip);
if (err)
	return err;
err = creative_corb_init(chip);		/* zxr_core.c:1974 */
```

Bring-up order in the current tree: `zxr_hda_start()` (2042) →
`zxr_prepare_codec()` (2047, `zxr_seq.c:538`) → `creative_zxr_load_firmware()`
(2058). The type table is therefore before the existing `0x70a = 1` enable at
`zxr_seq.c:613`, which is what Windows does (`ctHDb` before `ctHda`).

### 2.2 Keep the terminator at this placement

Both tables end with `0x11570a00` (`nid 0x15`, `0x70a = 0`), after including
`0x70a = 1` at index 2. At the pre-CORB placement the sequence is:

```text
type table: ... 0x70a = 1 ... 0x70a = 0
later:      zxr_prepare_codec(): 0x70a = 1  (zxr_seq.c:613)
```

so **send all 37 / all 20 dwords, including the final `0x70a = 0`**. It
disables the extensions at the end of the early init and the existing prepare
path re-enables them; that matches the Windows split.

Do **not** drop the terminator unless the send is moved after line 613. If it
is moved into `zxr_prepare_codec()` *after* the existing `0x70a = 1`, skip the
last element (`n - 1`) or re-send `0x70a = 1` afterwards; otherwise the table
would leave the CT extensions off just before the FLS load.

### 2.3 If CORB is used instead

If a future change sends the tables through `zxr_read()`/CORB instead of
`creative_icw_send_verb()`, the tables are still valid (CORB packs the same
32-bit verb), but the placement must be at the top of
`zxr_prepare_codec()` before line 613, and the terminator decision above
applies. The Windows path is ICW, so the pre-CORB placement is the exact one.

---

## 3. Shared vs card-only dwords

### 3.1 The 16 dwords shared by Zx and ZxR

```text
ZxR shared with Zx (16):
  zxr[ 0] = 0x11570d09  (zx index 0)
  zxr[ 1] = 0x11570c23  (zx index 1)
  zxr[ 2] = 0x11570a01  (zx index 2)
  zxr[ 3] = 0x1027a1e4  (zx index 3)
  zxr[ 4] = 0x1027a205  (zx index 4)
  zxr[ 5] = 0x1027a30a  (zx index 5)
  zxr[ 9] = 0x1077a1e4  (zx index 12)
  zxr[10] = 0x1077a201  (zx index 13)
  zxr[11] = 0x1077a30a  (zx index 14)
  zxr[12] = 0x10621831  (zx index 28)
  zxr[13] = 0x10673e80  (zx index 29)
  zxr[15] = 0x11570c06  (zx index 31)
  zxr[16] = 0x10679300  (zx index 32)
  zxr[17] = 0x11552390  (zx index 33)
  zxr[18] = 0x10670d01  (zx index 34)
  zxr[19] = 0x11570a00  (zx index 36)
```

These are ZxR indices `0-5, 9-13, 15-19`; the Zx index is shown in
parentheses.

### 3.2 The 4 ZxR-only dwords

```text
zxr[ 6] = 0x1067a1e0   nid 0x06, 0x7a1 = 0xe0
zxr[ 7] = 0x1067a205   nid 0x06, 0x7a2 = 0x05
zxr[ 8] = 0x1067a30a   nid 0x06, 0x7a3 = 0x0a
zxr[14] = 0x11570d44   nid 0x15, 0x70d = 0x44
```

### 3.3 The 21 Zx-only dwords

```text
z[ 6] = 0x1037a1e4   nid 0x03, 0x7a1 = 0xe4
z[ 7] = 0x1037a205   nid 0x03, 0x7a2 = 0x05
z[ 8] = 0x1037a30a   nid 0x03, 0x7a3 = 0x0a
z[ 9] = 0x1057a1e0   nid 0x05, 0x7a1 = 0xe0
z[10] = 0x1057a201   nid 0x05, 0x7a2 = 0x01
z[11] = 0x1057a30a   nid 0x05, 0x7a3 = 0x0a
z[15] = 0x1097a1f0   nid 0x09, 0x7a1 = 0xf0
z[16] = 0x1097a201   nid 0x09, 0x7a2 = 0x01
z[17] = 0x1097a30a   nid 0x09, 0x7a3 = 0x0a
z[18] = 0x10c78c02   nid 0x0c, 0x78c = 0x02
z[19] = 0x10e78b04   nid 0x0e, 0x78b = 0x04
z[20] = 0x11570d40   nid 0x15, 0x70d = 0x40
z[21] = 0x11570c02   nid 0x15, 0x70c = 0x02
z[22] = 0x11570d41   nid 0x15, 0x70d = 0x41
z[23] = 0x11570c02   nid 0x15, 0x70c = 0x02
z[24] = 0x11570d45   nid 0x15, 0x70d = 0x45
z[25] = 0x11570c02   nid 0x15, 0x70c = 0x02
z[26] = 0x11550390   nid 0x15, 0x503 = 0x90
z[27] = 0x11552393   nid 0x15, 0x523 = 0x93
z[30] = 0x11570d43   nid 0x15, 0x70d = 0x43
z[35] = 0x11552290   nid 0x15, 0x522 = 0x90
```

Recon3D (21 dwords) is a strict prefix of the Zx table plus the same
terminator; it adds no unique dword and is not a Z card.

---

## 4. Sender with build and read gates

There is no Kconfig symbol for this out-of-tree module (it is a unity build;
`Makefile` compiles `creative_core.c` and includes `cards/z/z_family.c`). The
"build gate" is therefore compile-time: the `BUILD_BUG_ON`s pin the captured
sizes and the CAD-1 encoding. If the module is ever split into Kconfig
options, wrap the call in `#if IS_ENABLED(CONFIG_SND_HDA_CODEC_CREATIVE_Z)`.

```c
#define Z_TYPE_VERB_COUNT	37
#define ZXR_TYPE_VERB_COUNT	20

static int z_send_type_verbs(struct creative_chip *chip)
{
	const u32 *verbs;
	size_t n, i;
	u32 vendor, ssid, resp;
	int err;

	BUILD_BUG_ON(ARRAY_SIZE(z_type_verbs) != Z_TYPE_VERB_COUNT);
	BUILD_BUG_ON(ARRAY_SIZE(zxr_type_verbs) != ZXR_TYPE_VERB_COUNT);
	BUILD_BUG_ON(z_type_verbs[0] >> 28 != ZXR_MAIN_CAD);
	BUILD_BUG_ON(zxr_type_verbs[0] >> 28 != ZXR_MAIN_CAD);

	/* card/build gate: only the Z family has these tables */
	if (!chip->board || chip->board->family != CREATIVE_FAMILY_Z)
		return 0;
	if (!(READ_ONCE(chip->codec_mask) & BIT(ZXR_MAIN_CAD)))
		return -ENODEV;

	/* read gate: same preposition ctHDb does before it sends */
	err = creative_icw_send_verb(chip,
			creative_verb(ZXR_MAIN_CAD, 0, AC_VERB_PARAMETERS,
				      AC_PAR_VENDOR_ID), &vendor);
	if (err)
		return err;
	if (vendor != 0x11020011)		/* 1102:0011 */
		return -ENODEV;

	err = creative_icw_send_verb(chip,
			creative_verb(ZXR_MAIN_CAD, 0, AC_VERB_PARAMETERS,
				      AC_PAR_SUBSYSTEM_ID), &ssid);
	if (err)
		return err;
	if (!ssid)
		err = creative_icw_send_verb(chip,
				creative_verb(ZXR_MAIN_CAD, 1,
					      AC_VERB_GET_SUBSYSTEM_ID, 0), &ssid);
	if (err)
		return err;

	switch (ssid) {
	case 0x11020033:			/* ZxR */
		verbs = zxr_type_verbs;
		n = ARRAY_SIZE(zxr_type_verbs);
		break;
	case 0x11020023:			/* Z */
	case 0x11020024:			/* Z */
	case 0x11020025:			/* Zx */
	case 0x11020027:			/* Z */
	case 0x11020028:			/* Z SE */
		verbs = z_type_verbs;
		n = ARRAY_SIZE(z_type_verbs);
		break;
	default:
		return 0;			/* not a Z-family codec */
	}

	for (i = 0; i < n; i++) {
		/* dword is already (CAD1 | nid | verb | value) */
		err = creative_icw_send_verb(chip, verbs[i], &resp);
		if (err)
			return err;
	}

	/* read gate: the codec must still answer after the table */
	err = creative_icw_send_verb(chip,
			creative_verb(ZXR_MAIN_CAD, 0, AC_VERB_PARAMETERS,
				      AC_PAR_VENDOR_ID), &vendor);
	if (err)
		return err;
	return vendor == 0x11020011 ? 0 : -EIO;
}
```

Call site (`zxr_hda_start()`, before `creative_corb_init()`):

```c
	err = z_send_type_verbs(chip);
	if (err)
		return err;
	err = creative_corb_init(chip);
	if (err)
		return err;
```

`creative_icw_send_verb()` returns 0 on a completed command; a timeout is an
error. `resp` is the codec response (often 0 for a SET); only the read gates
use it. Do not use `zxr_chip_verb()` here: it forces CAD 1 / node `0x15` and
goes through CORB, which is not initialized yet and cannot address the other
nodes in the tables.

`ZXR_MAIN_CAD` is defined in `cards/z/zxr/zxr_core.c` (value `1`); a Z-family
file that does not include that unit should use `1` directly or move the
constant to `cards/z/z.h`.

---

## 5. Verification and 2014 delta

- Both arrays were regenerated from the 0075 `ctHDb.sys` and checked
  dword-by-dword against the binary; the Zx array has 37 entries, ZxR 20.
- 0075 and 0074 have identical `.text`/`.data`; the tables are the same.
- 2014 `6.0.102.0032` has the same values at file offsets `-0x200`:
  Zx `0x4170`, ZxR `0x4210` (0075: `0x4370`, `0x4410`).
- The tables target CAD 1. The DBpro 248-dword table (CAD 2) is separate and
  is not part of these arrays; see 01c §4.

---

## 6. Unknowns

- The vendor verbs `0x7a1/0x7a2/0x7a3`, `0x78c/0x78b`, `0x503/0x522/0x523`,
  `0x218`, `0x73e`, `0x793` are not decoded. The tables are sent as raw
  dwords, not as named register writes.
- The trailing `0x70a = 0` may be a terminator rather than a real disable; the
  pre-CORB placement makes either interpretation harmless because line 613
  re-enables afterwards.
- The exact Windows interleaving between `ctHDb` (bus filter) and `ctHda`
  (function driver) is inferred from the driver stack, not traced here.
