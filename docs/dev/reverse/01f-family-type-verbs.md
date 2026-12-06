# 01f — family/card split of the codec-type init

Workstream 1f. Plan for the step after `9b484f9` (`z: send the codec-type init
tables before CORB`). Reads [01e](01e-type-verbs-integration.md) and the
current tree; **no source edits**, no QEMU.

Baseline (`9b484f9` / HEAD `a602e5f`):

- `cards/z/zxr/zxr_seq.c` contains `z_type_verbs[37]`, `zxr_type_verbs[20]`,
  `z_type_verbs_enable`, `z_send_type_verbs()` and the `type_verbs` param.
- `zxr_hda_start()` calls `z_send_type_verbs()` before `creative_corb_init()`.
- `zxr_identify()` already calls `creative_zxr_dbpro_ready()` at the end of
  `zxr_hda_start()` when the DBpro is present.

Note: the working tree also has an unrelated uncommitted line in
`cards/z/zxr/zxr_core.c` (`.z = &z_cards[5],` in `creative_board_zxr`). It is
not part of this plan and was not touched here; keep or commit it separately.

---

## 0. Decisions

1. **Family file:** create `cards/z/z_seq.c` and include it from `z_family.c`
   **before** `zxr/zxr_core.c`. It owns the 37-dword Zx table, the generic
   ICW sender, the vendor/SSID gates, and the `type_verbs` kill switch.
2. **Card file:** `cards/z/zxr/zxr_seq.c` keeps only the 20-dword ZxR table
   and gains the 248-dword DBpro table + `zxr_send_dbpro_verbs()`.
3. **API:** the family sender takes the card table as an argument:
   ```c
   int z_send_type_verbs(struct creative_chip *chip,
                         const u32 *card_verbs, size_t card_n);
   ```
   The call site passes `zxr_type_verbs`; the family function uses it only for
   SSID `0x11020033`, otherwise it uses the family 37-dword table.
4. **Order:** CAD-1 table via ICW **before** `creative_corb_init()`; DBpro
   248 table via CORB **after** the DBpro wake in
   `creative_zxr_dbpro_ready()`, which already runs inside
   `zxr_identify()` before `zxr_prepare_codec()` and the FLS load.
5. **Terminators:** keep the trailing `0x70a = 0` in the two CAD-1 tables
   and in the CAD-2 table. The CAD-1 ones run before the `0x70a = 1` at
   `zxr_seq.c:613`, so the existing prepare path re-enables CT extensions.
   The CAD-2 terminator is on codec 2 and cannot touch CAD 1.
6. **Kill switches:** keep `type_verbs` for CAD 1; add `dbpro_init` for the
   248-dword table. Both `0444`, load-time.
7. **First-Z prerequisite:** `zxr_identify()` currently rejects any main-codec
   SSID other than `0x11020033`. A Z/Zx/Z SE probe cannot reach
   `zxr_prepare_codec()` until that check accepts
   `0x11020023/24/25/27/28`; this is a separate change from the table split
   (see §6.4).

---

## 1. Target layout and ownership

| file | owns | included |
|---|---|---|
| `cards/z/z_seq.c` | `z_type_verbs[37]`, `z_send_type_verbs()`, `z_icw_send_table()`, `type_verbs` param | `z_family.c`, before `zxr_core.c` |
| `cards/z/zxr/zxr_seq.c` | `zxr_type_verbs[20]`, `zxr_dbpro_verbs[248]`, `zxr_send_dbpro_verbs()`, `dbpro_init` param | inside `zxr_core.c:575` |
| `cards/z/z.h` | shared CAD/ID constants, `z_send_type_verbs()` prototype | everywhere |
| `cards/z/zxr/zxr.h` | `dbpro_verbs_done` flag, `zxr_send_dbpro_verbs()` prototype | via `creative.h` |

### 1.1 Commit sequence

Keep the risky steps separate so each has its own rollback:

1. **No-op prep:** move `Z_MAIN_CAD`/`Z_CODEC_ID`/`Z_CODEC_SUBSYS_ZXR` to
   `z.h`, alias `ZXR_*`, add `z_seq.c` (empty except includes) to
   `z_family.c` before `zxr_core.c`. Build; no behaviour change.
2. **Move CAD-1 family table:** move `z_type_verbs[]`/`z_send_type_verbs()` and
   the `type_verbs` param to `z_seq.c`; call with
   `zxr_type_verbs, ARRAY_SIZE(zxr_type_verbs)`. Expected ZxR log unchanged:
   `Z: codec-type ZxR, 20 dwords`.
3. **DBpro 248:** add `zxr_dbpro_verbs[]`, `zxr_send_dbpro_verbs()`, the
   `dbpro_init` param and the call in `creative_zxr_dbpro_ready()`; reset the
   flag in bringup/hotplug. Expected new log:
   `ZxR: DBpro codec init, 248 dwords`.
4. **First-Z gate:** generalize `zxr_identify()` to accept the Z SSIDs, then
   run the first Z probe. This is independent of steps 1-3 and can be reverted
   alone.

---

## 2. `cards/z/z_seq.c` (new family file)

### 2.1 Shared constants move to `z.h`

`z_seq.c` is included **before** `zxr_core.c`, so it cannot use the
`ZXR_MAIN_CAD`/`ZXR_CODEC_ID`/`ZXR_CODEC_SUBSYS` macros defined at
`zxr_core.c:13-15`. Move them to `z.h` and alias in `zxr_core.c`:

```c
/* z.h */
struct creative_chip;			/* prototype only */

#define Z_MAIN_CAD		1
#define Z_CODEC_ID		0x11020011
#define Z_CODEC_SUBSYS_ZXR	0x11020033

int z_send_type_verbs(struct creative_chip *chip,
		      const u32 *card_verbs, size_t card_n);
```

```c
/* zxr_core.c, replacing the three literals */
#define ZXR_MAIN_CAD		Z_MAIN_CAD
#define ZXR_CODEC_ID		Z_CODEC_ID
#define ZXR_CODEC_SUBSYS	Z_CODEC_SUBSYS_ZXR
```

This keeps every existing `ZXR_*` use in the ZxR code unchanged.

`z_seq.c` is compiled **before** `zxr_core.c`, so it cannot rely on that file's
later includes. Put these at the top of `z_seq.c`:

```c
#include <linux/moduleparam.h>
#include <sound/hda_verbs.h>
#include "creative.h"
#include "z.h"
```

`creative.h` is already included by `creative_core.c` before `z_family.c`, but
the explicit include keeps `z_seq.c` correct if it is ever built as its own
translation unit. Without `<sound/hda_verbs.h>`, `AC_PAR_*` and
`AC_VERB_*` are undefined in this position.

### 2.2 Family table and sender

Move `z_type_verbs[]` verbatim (37 entries, 01d §1.1) and the `type_verbs`
param into `z_seq.c`. Keep the array `static`; no header declaration.

```c
static const u32 z_type_verbs[] = { /* 01d §1.1, 37 entries */ };

static bool z_type_verbs_enable = true;
module_param_named(type_verbs, z_type_verbs_enable, bool, 0444);
MODULE_PARM_DESC(type_verbs, "Send the ctHDb CAD-1 codec-type init (default 1)");

static int z_icw_send_table(struct creative_chip *chip, u8 cad,
			    const u32 *verbs, size_t n)
{
	u32 vendor, resp;
	size_t i;
	int err;

	if (!(READ_ONCE(chip->codec_mask) & BIT(cad)))
		return -ENODEV;

	err = creative_icw_send_verb(chip,
			creative_verb(cad, 0, AC_VERB_PARAMETERS,
				      AC_PAR_VENDOR_ID), &vendor);
	if (err)
		return err;
	if (vendor != Z_CODEC_ID)
		return -ENODEV;

	for (i = 0; i < n; i++) {
		err = creative_icw_send_verb(chip, verbs[i], &resp);
		if (err)
			return err;
	}

	/* post-table read gate */
	err = creative_icw_send_verb(chip,
			creative_verb(cad, 0, AC_VERB_PARAMETERS,
				      AC_PAR_VENDOR_ID), &vendor);
	if (err)
		return err;
	return vendor == Z_CODEC_ID ? 0 : -EIO;
}

int z_send_type_verbs(struct creative_chip *chip,
		      const u32 *card_verbs, size_t card_n)
{
	const u32 *verbs;
	size_t n;
	u32 ssid;
	int err;

	BUILD_BUG_ON(ARRAY_SIZE(z_type_verbs) != 37);
	BUILD_BUG_ON(z_type_verbs[0] >> 28 != Z_MAIN_CAD);

	if (!z_type_verbs_enable)
		return 0;
	if (!chip->board || chip->board->family != CREATIVE_FAMILY_Z)
		return 0;
	if (!(READ_ONCE(chip->codec_mask) & BIT(Z_MAIN_CAD)))
		return -ENODEV;

	err = creative_icw_send_verb(chip,
			creative_verb(Z_MAIN_CAD, 0, AC_VERB_PARAMETERS,
				      AC_PAR_SUBSYSTEM_ID), &ssid);
	if (err)
		return err;
	if (!ssid)
		err = creative_icw_send_verb(chip,
				creative_verb(Z_MAIN_CAD, 1,
					      AC_VERB_GET_SUBSYSTEM_ID, 0),
				&ssid);
	if (err)
		return err;

	switch (ssid) {
	case Z_CODEC_SUBSYS_ZXR:
		if (!card_verbs || card_n != 20)
			return -EINVAL;	/* ZxR table missing */
		verbs = card_verbs;
		n = card_n;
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
		dev_warn(chip->dev,
			 "Z: unknown codec SSID %#x, type table skipped\n",
			 ssid);
		return 0;
	}

	err = z_icw_send_table(chip, Z_MAIN_CAD, verbs, n);
	if (err)
		return err;

	dev_info(chip->dev, "Z: codec-type %s, %zu dwords\n",
		 ssid == Z_CODEC_SUBSYS_ZXR ? "ZxR" : "Zx", n);
	return 0;
}
```

This keeps the family file free of any ZxR table reference: the card passes
its own table.

---

## 3. Card layer (`cards/z/zxr/`)

### 3.1 Keep `zxr_type_verbs[]` in `zxr_seq.c`

Move only `z_type_verbs[]`/`z_send_type_verbs()` out. `zxr_type_verbs[20]`
stays exactly as in 01d §1.2 (card-only), plus:

```c
BUILD_BUG_ON(ARRAY_SIZE(zxr_type_verbs) != 20);
BUILD_BUG_ON(zxr_type_verbs[0] >> 28 != ZXR_MAIN_CAD);
```

The call site in `zxr_core.c` can reference it because `zxr_seq.c` is included
at `zxr_core.c:575`, before `zxr_hda_start()` at 1939.

### 3.2 DBpro 248 table and sender

Add the 248-dword table from 01c Appendix A (CAD 2; sha256
`a1f7a26ed3d733c2b21701124a067a77833479d27fad09cb4a03ccad02ee3b1e`) to
`zxr_seq.c`:

```c
static const u32 zxr_dbpro_verbs[248] = { /* 01c Appendix A */ };

static bool zxr_dbpro_init_enable = true;
module_param_named(dbpro_init, zxr_dbpro_init_enable, bool, 0444);
MODULE_PARM_DESC(dbpro_init, "Send the ctHDb DBpro CAD-2 codec init (default 1)");

int zxr_send_dbpro_verbs(struct creative_chip *chip)
{
	unsigned int i;
	u32 resp, v;
	int err;

	BUILD_BUG_ON(ARRAY_SIZE(zxr_dbpro_verbs) != 248);
	BUILD_BUG_ON(zxr_dbpro_verbs[0] >> 28 != ZXR_DBPRO_CAD);

	if (!zxr_dbpro_init_enable)
		return 0;
	if (!(READ_ONCE(chip->codec_ok_mask) & BIT(ZXR_DBPRO_CAD)))
		return -ENODEV;

	for (i = 0; i < ARRAY_SIZE(zxr_dbpro_verbs); i++) {
		v = zxr_dbpro_verbs[i];
		err = zxr_read(chip, (v >> 28) & 0xf, (v >> 20) & 0xff,
			       (v >> 8) & 0xfff, v & 0xff, &resp);
		if (err)
			return err;
	}

	dev_info(chip->dev, "ZxR: DBpro codec init, 248 dwords\n");
	return 0;
}
```

`zxr_read()` is defined at `zxr_core.c:81`, before the `zxr_seq.c` include at
575, so the call is visible. It uses CORB, which is valid at this point (see
§4). Do **not** use the ICW helper here: the DBpro may be in D3 until
`creative_zxr_dbpro_ready()` wakes it, and that wake uses CORB.

On a per-verb error the plan returns it, so the DBpro capture path fails
cleanly rather than running with a half-initialised codec. If hardware shows
the table is optional, downgrade the caller to `dev_warn` and leave
`dbpro_verbs_done` false so a later wake retries.

### 3.3 State flag and prototype

Add to `struct zxr_state` (`zxr.h`):

```c
bool		dbpro_verbs_done;	/* 248-dword CAD-2 init sent */
```

Add to `zxr.h`:

```c
int zxr_send_dbpro_verbs(struct creative_chip *chip);
```

`creative_zxr_dbpro_ready()` is at `zxr_core.c:154`, before the
`zxr_seq.c` include, so the prototype is required.

Reset `dbpro_verbs_done = false`:
- in `zxr_bringup()` next to `chip->codec_ok_mask = 0;` (line 2033);
- in `zxr_dbpro_present()` when a newly connected codec is detected
  (the `dbpro_hotplug` branch, around line 140);
- on the `dbpro_gone` paths (lines 166/178/195) so a later successful wake
  re-sends the table after a codec reset.

Set it true only after `zxr_send_dbpro_verbs()` returns 0.

---

## 4. Exact call sites and order

### 4.1 CAD-1 family/card table — before CORB

`zxr_hda_start()` (current call at `zxr_core.c:1975`):

```c
	pci_set_master(chip->pci);
	err = z_send_type_verbs(chip, zxr_type_verbs,
				ARRAY_SIZE(zxr_type_verbs));
	if (err) {
		dev_err(chip->dev, "Z: codec-type init failed (%d)\n", err);
		return err;
	}
	err = creative_corb_init(chip);
```

For Z/Zx/Z SE the function ignores the `zxr_type_verbs` argument and uses the
family 37-dword table; for ZxR it uses the passed 20-dword table. This is the
same pre-CORB ICW point as 01e, so `0x70a = 0` is still followed by
`zxr_prepare_codec()`'s `0x70a = 1`.

### 4.2 DBpro 248 table — inside `creative_zxr_dbpro_ready()`

`zxr_identify()` already calls `creative_zxr_dbpro_ready()` at the end of
`zxr_hda_start()` (lines 236-242), after `creative_corb_init()` and after the
main codec is confirmed. Add the send there, after the DBpro SSID is confirmed
and `codec_ok_mask` bit 2 is set:

```c
	if (!(READ_ONCE(chip->codec_ok_mask) & BIT(ZXR_DBPRO_CAD))) {
		... existing wake/ID loop ...
		WRITE_ONCE(chip->codec_ok_mask,
			   READ_ONCE(chip->codec_ok_mask) |
			   BIT(ZXR_DBPRO_CAD));
	}

	if (!chip->zxr.dbpro_verbs_done) {
		err = zxr_send_dbpro_verbs(chip);
		if (err) {
			dev_warn_ratelimited(chip->dev,
					     "ZxR: DBpro codec init failed (%d)\n",
					     err);
			return err;
		}
		chip->zxr.dbpro_verbs_done = true;
	}

	WRITE_ONCE(chip->zxr.dbpro_wakes, chip->zxr.dbpro_wakes + 1);
	return 0;
```

`creative_zxr_dbpro_ready()` is also called from the capture path, so a DBpro
that was asleep/absent at boot or hotplugged later gets the table on the first
successful wake. The flag prevents 248 verbs on every capture prepare.

### 4.3 Full order

| # | where | bus | action | gate |
|---:|---|---|---|---|
| 1 | `zxr_hda_start` | ICW CAD 1 | `z_send_type_verbs(chip, zxr_type_verbs, 20)` | family, `type_verbs`, codec bit 1, vendor `1102:0011`, SSID |
| 2 | `zxr_hda_start` | CORB | `creative_corb_init()` | — |
| 3 | `zxr_identify` | CORB CAD 1 | main SSID `11020033` (ZxR; Z variants after §6.4) | — |
| 4 | `zxr_identify` | CORB CAD 2 | `creative_zxr_dbpro_ready()` wake + SSID `1102003f` | `codec_mask` bit 2 |
| 5 | `zxr_identify`→dbpro_ready | CORB CAD 2 | `zxr_send_dbpro_verbs()` 248 dwords | `codec_ok_mask` bit 2, `dbpro_init`, `!dbpro_verbs_done` |
| 6 | `zxr_prepare_codec` | CORB CAD 1 | `0x70a=1`, PLL, `zxr_init_verbs`, clocks | — |
| 7 | `z_load_firmware` | — | FLS row 0/Context row | — |

Both codec-type tables therefore precede the main codec prepare and FLS load,
matching the Windows `ctHDb` (bus filter) → `ctHda` (function driver) split.
The CAD-2 table is later than the CAD-1 table only because waking the DBpro
needs CORB; it is still before step 6. For Z/Zx/Z SE, rows 4-5 are skipped and
row 3 must accept the family SSID (§6.4).

### 4.4 Gates and terminator summary

- CAD 1: `type_verbs`, family `CREATIVE_FAMILY_Z`, `codec_mask` bit 1, vendor
  `Z_CODEC_ID`, SSID switch, post-table vendor read.
- CAD 2: `dbpro_init`, `codec_ok_mask` bit 2, `dbpro_verbs_done`, successful
  wake/ID, per-verb CORB error.
- Keep the final `0x70a=0` in both CAD-1 tables. The CAD-2 table also ends in
  `0x70a=0`; it is a different codec, so it cannot disable the main codec's
  extensions. `zxr_prepare_codec()` re-enables CAD 1 at line 613 in either
  case.

---

## 5. Include order and static visibility

### 5.1 New `z_family.c` order

```c
#include "z_cards.c"
#include "z_seq.c"		/* family table + z_send_type_verbs */
#include "zxr/zxr_core.c"	/* includes zxr_seq.c: ZxR + DBpro tables */
#include "z/z.c"
```

`z_send_type_verbs` is non-static with a prototype in `z.h`, so the call at
`zxr_core.c:1975` works regardless of include order. `z_type_verbs` stays
`static` in `z_seq.c`.

### 5.2 What breaks without the constant move

If the family file is included before `zxr_core.c` but still uses
`ZXR_MAIN_CAD`/`ZXR_CODEC_ID`/`ZXR_CODEC_SUBSYS`, it fails: those macros are
defined at `zxr_core.c:13-15`, after the family include. Moving them to `z.h`
(and aliasing in `zxr_core.c`) is required. This is the main visibility trap of
the split.

### 5.3 Card symbols and prototypes

- `zxr_type_verbs` stays `static` in `zxr_seq.c`, included at
  `zxr_core.c:575`, before `zxr_hda_start()` at 1939: visible to the call site.
  If the call site ever moves to a file included earlier, add a getter
  (`const u32 *zxr_type_verbs_get(size_t *n)`) to `zxr.h`.
- `zxr_send_dbpro_verbs` is defined in `zxr_seq.c` (after
  `creative_zxr_dbpro_ready` at 154), so its prototype in `zxr.h` is required.
- `zxr_read` is defined at `zxr_core.c:81`, before `zxr_seq.c`, so the DBpro
  sender can use it.
- `module_param_named` in `zxr_seq.c` relies on `<linux/module.h>` from
  `creative_core.c`; `z_seq.c` includes `<linux/moduleparam.h>` explicitly
  (§2.1). If `zxr_seq.c` is ever compiled as its own translation unit, add the
  same include there.
- `z.h` needs `struct creative_chip;` (forward declaration) for the prototype;
  `u32`/`size_t` come from `<linux/types.h>` already included there.

---

## 6. Build and test plan

### 6.1 Build

After the migration (owner applies it; this file is only the plan):

```sh
make -C /lib/modules/$(uname -r)/build M=$PWD modules
```

Expect no new warnings, and `modinfo snd-hda-codec-creative.ko` to list both
`type_verbs` and `dbpro_init` under `parm:`.

### 6.2 Read-only checks

```sh
D=/sys/kernel/debug/0000:06:00.0	# PCI slot
echo 'params 1 0 0x00' | sudo tee $D/cmd; sudo cat $D/cmd	# vendor
echo 'params 1 0 0x02' | sudo tee $D/cmd; sudo cat $D/cmd	# SSID
sudo cat $D/state
```

Expected: vendor `0x11020011`; SSID `0x11020033` (ZxR) or `0x1102002x`
(Z/Zx/Z SE). The DBpro is CAD 2: `params 2 0 0x00` / `0x02` should return
`0x11020011` / `0x1102003f` when it is awake (the read-only `cmd` accepts
CAD 2).

### 6.3 ZxR acceptance

Run the existing suite (owner/hardware session, not QEMU):

```sh
tests/zxr-acceptance.sh
tests/zxr-testsuite.sh
tests/zxr-dbpro-test.sh --both
tests/zxr-v8-dbpro-rates.sh
```

Expected new logs:

```text
Z: codec-type ZxR, 20 dwords
ZxR: main codec confirmed (SSID 0x11020033)
ZxR: DBpro confirmed (SSID 0x1102003f)
ZxR: DBpro codec init, 248 dwords
```

Absent: `ICW ready timeout`, `ICW response timeout`,
`DBpro codec init failed`, `DBpro did not wake`.

Test:
1. Cold boot: both tables logged before `ZxR: ...` route/output lines.
2. `type_verbs=0`: the CAD-1 `Z: codec-type ...` line disappears; the
   independent DBpro line, if present, remains. Verify audio still plays.
3. `dbpro_init=0`: the CAD-1 line remains, the DBpro line disappears; capture
   still works (the wake path is separate).
4. Suspend/resume and DBpro hotplug: `dbpro_verbs_done` resets; the 248 line
   reappears after a successful re-wake, not on every capture prepare.
5. 20 reload cycles and 10 suspend/resume cycles.

### 6.4 First Z / Zx / Z SE probe

**Prerequisite:** `zxr_identify()` (`zxr_core.c:209`) currently rejects any
main-codec SSID other than `ZXR_CODEC_SUBSYS` (0x11020033). Before a Z card can
reach `zxr_prepare_codec()`, accept `0x11020023/24/25/27/28` there (and set
`codec_valid`). Otherwise the probe ends with:

```text
ZxR: detected Sound Blaster Z (codec SSID 0x11020023): not supported by this driver yet
```

even though the CAD-1 type table was sent, because `zxr_hda_start()` sends the
table before `zxr_identify()` and then returns the identify error.

With that gate generalized, boot a Z/Zx/Z SE card with the same module:

```text
Z: codec-type Zx, 37 dwords
ZxR: main codec confirmed (SSID 0x1102002x)   [message text still says ZxR]
```

No `DBpro` lines (no codec 2). Then run the family smoke test
(`tests/z-family-smoke.sh`) and the Z acceptance/playback checks. Expect the
Z core to remain ZxR-shaped for pins/output (01b); the type table is only one
piece. A missing `Z: codec-type Zx` line means the vendor/SSID gate did not
match — check `params 1 0 0x02` first.

### 6.5 Rollback

- Load-time:
  ```sh
  sudo modprobe -r snd_hda_codec_creative
  sudo modprobe snd_hda_codec_creative type_verbs=0 dbpro_init=0
  ```
- Permanent: revert the migration commit (or apply its reverse), rebuild and
  reload. The pre-`9b484f9` state has neither table; `9b484f9` has CAD 1 only.
- Boot failure: blacklist the module and boot the previous kernel/module. The
  two tables are independent; disabling both leaves the old 0x70a=1/FLS path
  untouched.

Expected failure logs:

```text
ICW ready timeout (verb=0x..., IRS=0x...)
Z: codec-type init failed (-110)
Z: unknown codec SSID 0x..., type table skipped
ZxR: DBpro did not wake (...)
ZxR: DBpro codec init failed (...)
```

---

## 7. Unknowns

- The 248-dword DBpro table's verbs are undecoded; `dbpro_init` is the
  rollback if analog/capture behaviour regresses.
- The exact reason Windows sends the DBpro table at bus start (rather than on
  first capture) is inferred; this plan matches the order but wakes CAD 2 over
  CORB first, which Windows' bus filter may not need.
- `dbpro_verbs_done` reset on every `dbpro_gone` path is conservative; it may
  re-send 248 verbs after a transient timeout. A counter/log line will show
  whether that is frequent.
- The Z/Zx/Z SE core is still ZxR-shaped; the first Z probe may expose pin,
  GPIO, DAC or rate differences that this table does not fix (01b/04).
- No hardware or QEMU run was performed for this plan.
