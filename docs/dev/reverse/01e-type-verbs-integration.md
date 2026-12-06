# 01e — integration patch: CAD-1 codec-type init

Workstream 1e. Exact patch for the two CAD-1 tables from
[01d](01d-codec-tables-c.md), against the current `sb-refactor` tree
(`555f8df`). **No source edits were made**: the patch below was generated
against copies of `zxr_seq.c`/`zxr_core.c` and verified with
`git apply --check`; it is for the owner to apply.

Patch properties:

- `git apply --check` against `555f8df`: **clean**.
- Not compiled in this workstream (the source tree is untouched); §4.1 is the
  build step.
- One new static function + two arrays + a load-time kill switch in
  `cards/z/zxr/zxr_seq.c`.
- One call site in `zxr_hda_start()` before `creative_corb_init()`.
- No header change, no new export, no struct change.

---

## 1. Patch

```diff
--- a/cards/z/zxr/zxr_seq.c
+++ b/cards/z/zxr/zxr_seq.c
@@ -535,6 +535,222 @@
 	return err;
 }
 
+
+/*
+ * CAD-1 codec-type init from ctHDb.sys (6.0.102.0075; 0074/2014 identical).
+ * The dwords are full ICW words: (CAD1 | nid | verb | value). They are sent
+ * through creative_icw_send_verb() (BAR+0x60 / IRS 0x68) before CORB is
+ * initialised, mirroring the HDA bus filter's early codec init.
+ *
+ * Z/Zx/Z SE use the 37-dword Zx table; ZxR uses the 20-dword ZxR table.
+ * Both end with 0x70a=0; zxr_prepare_codec() re-enables CT extensions at
+ * zxr_seq.c:613, matching Windows (ctHDb early, ctHda later).
+ */
+static const u32 z_type_verbs[] = {
+	/* 0x04370: CAD1 nid 0x15, 0x70d = 0x09 (shared with ZxR) */
+	0x11570d09,
+	/* 0x04374: CAD1 nid 0x15, 0x70c = 0x23 (shared with ZxR) */
+	0x11570c23,
+	/* 0x04378: CAD1 nid 0x15, 0x70a = 0x01 (shared with ZxR) */
+	0x11570a01,
+	/* 0x0437c: CAD1 nid 0x02, 0x7a1 = 0xe4 (shared with ZxR) */
+	0x1027a1e4,
+	/* 0x04380: CAD1 nid 0x02, 0x7a2 = 0x05 (shared with ZxR) */
+	0x1027a205,
+	/* 0x04384: CAD1 nid 0x02, 0x7a3 = 0x0a (shared with ZxR) */
+	0x1027a30a,
+	/* 0x04388: CAD1 nid 0x03, 0x7a1 = 0xe4 (Zx-only) */
+	0x1037a1e4,
+	/* 0x0438c: CAD1 nid 0x03, 0x7a2 = 0x05 (Zx-only) */
+	0x1037a205,
+	/* 0x04390: CAD1 nid 0x03, 0x7a3 = 0x0a (Zx-only) */
+	0x1037a30a,
+	/* 0x04394: CAD1 nid 0x05, 0x7a1 = 0xe0 (Zx-only) */
+	0x1057a1e0,
+	/* 0x04398: CAD1 nid 0x05, 0x7a2 = 0x01 (Zx-only) */
+	0x1057a201,
+	/* 0x0439c: CAD1 nid 0x05, 0x7a3 = 0x0a (Zx-only) */
+	0x1057a30a,
+	/* 0x043a0: CAD1 nid 0x07, 0x7a1 = 0xe4 (shared with ZxR) */
+	0x1077a1e4,
+	/* 0x043a4: CAD1 nid 0x07, 0x7a2 = 0x01 (shared with ZxR) */
+	0x1077a201,
+	/* 0x043a8: CAD1 nid 0x07, 0x7a3 = 0x0a (shared with ZxR) */
+	0x1077a30a,
+	/* 0x043ac: CAD1 nid 0x09, 0x7a1 = 0xf0 (Zx-only) */
+	0x1097a1f0,
+	/* 0x043b0: CAD1 nid 0x09, 0x7a2 = 0x01 (Zx-only) */
+	0x1097a201,
+	/* 0x043b4: CAD1 nid 0x09, 0x7a3 = 0x0a (Zx-only) */
+	0x1097a30a,
+	/* 0x043b8: CAD1 nid 0x0c, 0x78c = 0x02 (Zx-only) */
+	0x10c78c02,
+	/* 0x043bc: CAD1 nid 0x0e, 0x78b = 0x04 (Zx-only) */
+	0x10e78b04,
+	/* 0x043c0: CAD1 nid 0x15, 0x70d = 0x40 (Zx-only) */
+	0x11570d40,
+	/* 0x043c4: CAD1 nid 0x15, 0x70c = 0x02 (Zx-only) */
+	0x11570c02,
+	/* 0x043c8: CAD1 nid 0x15, 0x70d = 0x41 (Zx-only) */
+	0x11570d41,
+	/* 0x043cc: CAD1 nid 0x15, 0x70c = 0x02 (Zx-only) */
+	0x11570c02,
+	/* 0x043d0: CAD1 nid 0x15, 0x70d = 0x45 (Zx-only) */
+	0x11570d45,
+	/* 0x043d4: CAD1 nid 0x15, 0x70c = 0x02 (Zx-only) */
+	0x11570c02,
+	/* 0x043d8: CAD1 nid 0x15, 0x503 = 0x90 (Zx-only) */
+	0x11550390,
+	/* 0x043dc: CAD1 nid 0x15, 0x523 = 0x93 (Zx-only) */
+	0x11552393,
+	/* 0x043e0: CAD1 nid 0x06, 0x218 = 0x31 (shared with ZxR) */
+	0x10621831,
+	/* 0x043e4: CAD1 nid 0x06, 0x73e = 0x80 (shared with ZxR) */
+	0x10673e80,
+	/* 0x043e8: CAD1 nid 0x15, 0x70d = 0x43 (Zx-only) */
+	0x11570d43,
+	/* 0x043ec: CAD1 nid 0x15, 0x70c = 0x06 (shared with ZxR) */
+	0x11570c06,
+	/* 0x043f0: CAD1 nid 0x06, 0x793 = 0x00 (shared with ZxR) */
+	0x10679300,
+	/* 0x043f4: CAD1 nid 0x15, 0x523 = 0x90 (shared with ZxR) */
+	0x11552390,
+	/* 0x043f8: CAD1 nid 0x06, 0x70d = 0x01 (shared with ZxR) */
+	0x10670d01,
+	/* 0x043fc: CAD1 nid 0x15, 0x522 = 0x90 (Zx-only) */
+	0x11552290,
+	/* 0x04400: CAD1 nid 0x15, 0x70a = 0x00 (shared with ZxR) */
+	0x11570a00,
+};
+
+static const u32 zxr_type_verbs[] = {
+	/* 0x04410: CAD1 nid 0x15, 0x70d = 0x09 (shared with Zx) */
+	0x11570d09,
+	/* 0x04414: CAD1 nid 0x15, 0x70c = 0x23 (shared with Zx) */
+	0x11570c23,
+	/* 0x04418: CAD1 nid 0x15, 0x70a = 0x01 (shared with Zx) */
+	0x11570a01,
+	/* 0x0441c: CAD1 nid 0x02, 0x7a1 = 0xe4 (shared with Zx) */
+	0x1027a1e4,
+	/* 0x04420: CAD1 nid 0x02, 0x7a2 = 0x05 (shared with Zx) */
+	0x1027a205,
+	/* 0x04424: CAD1 nid 0x02, 0x7a3 = 0x0a (shared with Zx) */
+	0x1027a30a,
+	/* 0x04428: CAD1 nid 0x06, 0x7a1 = 0xe0 (ZxR-only) */
+	0x1067a1e0,
+	/* 0x0442c: CAD1 nid 0x06, 0x7a2 = 0x05 (ZxR-only) */
+	0x1067a205,
+	/* 0x04430: CAD1 nid 0x06, 0x7a3 = 0x0a (ZxR-only) */
+	0x1067a30a,
+	/* 0x04434: CAD1 nid 0x07, 0x7a1 = 0xe4 (shared with Zx) */
+	0x1077a1e4,
+	/* 0x04438: CAD1 nid 0x07, 0x7a2 = 0x01 (shared with Zx) */
+	0x1077a201,
+	/* 0x0443c: CAD1 nid 0x07, 0x7a3 = 0x0a (shared with Zx) */
+	0x1077a30a,
+	/* 0x04440: CAD1 nid 0x06, 0x218 = 0x31 (shared with Zx) */
+	0x10621831,
+	/* 0x04444: CAD1 nid 0x06, 0x73e = 0x80 (shared with Zx) */
+	0x10673e80,
+	/* 0x04448: CAD1 nid 0x15, 0x70d = 0x44 (ZxR-only) */
+	0x11570d44,
+	/* 0x0444c: CAD1 nid 0x15, 0x70c = 0x06 (shared with Zx) */
+	0x11570c06,
+	/* 0x04450: CAD1 nid 0x06, 0x793 = 0x00 (shared with Zx) */
+	0x10679300,
+	/* 0x04454: CAD1 nid 0x15, 0x523 = 0x90 (shared with Zx) */
+	0x11552390,
+	/* 0x04458: CAD1 nid 0x06, 0x70d = 0x01 (shared with Zx) */
+	0x10670d01,
+	/* 0x0445c: CAD1 nid 0x15, 0x70a = 0x00 (shared with Zx) */
+	0x11570a00,
+};
+
+static bool z_type_verbs_enable = true;
+module_param_named(type_verbs, z_type_verbs_enable, bool, 0444);
+MODULE_PARM_DESC(type_verbs, "Send the ctHDb CAD-1 codec-type init (default 1)");
+
+static int z_send_type_verbs(struct creative_chip *chip)
+{
+	const u32 *verbs;
+	size_t n, i;
+	u32 vendor, ssid, resp;
+	int err;
+
+	BUILD_BUG_ON(ARRAY_SIZE(z_type_verbs) != 37);
+	BUILD_BUG_ON(ARRAY_SIZE(zxr_type_verbs) != 20);
+	BUILD_BUG_ON(z_type_verbs[0] >> 28 != ZXR_MAIN_CAD);
+	BUILD_BUG_ON(zxr_type_verbs[0] >> 28 != ZXR_MAIN_CAD);
+
+	if (!z_type_verbs_enable)
+		return 0;
+	if (!chip->board || chip->board->family != CREATIVE_FAMILY_Z)
+		return 0;
+	if (!(READ_ONCE(chip->codec_mask) & BIT(ZXR_MAIN_CAD)))
+		return -ENODEV;
+
+	/* Read gate: the codec must answer before it is programmed. */
+	err = creative_icw_send_verb(chip,
+			creative_verb(ZXR_MAIN_CAD, 0, AC_VERB_PARAMETERS,
+				      AC_PAR_VENDOR_ID), &vendor);
+	if (err)
+		return err;
+	if (vendor != ZXR_CODEC_ID)
+		return -ENODEV;
+
+	err = creative_icw_send_verb(chip,
+			creative_verb(ZXR_MAIN_CAD, 0, AC_VERB_PARAMETERS,
+				      AC_PAR_SUBSYSTEM_ID), &ssid);
+	if (err)
+		return err;
+	if (!ssid)
+		err = creative_icw_send_verb(chip,
+				creative_verb(ZXR_MAIN_CAD, 1,
+					      AC_VERB_GET_SUBSYSTEM_ID, 0),
+				&ssid);
+	if (err)
+		return err;
+
+	switch (ssid) {
+	case ZXR_CODEC_SUBSYS:			/* 0x11020033 */
+		verbs = zxr_type_verbs;
+		n = ARRAY_SIZE(zxr_type_verbs);
+		break;
+	case 0x11020023:			/* Z */
+	case 0x11020024:			/* Z */
+	case 0x11020025:			/* Zx */
+	case 0x11020027:			/* Z */
+	case 0x11020028:			/* Z SE */
+		verbs = z_type_verbs;
+		n = ARRAY_SIZE(z_type_verbs);
+		break;
+	default:
+		dev_warn(chip->dev,
+			 "Z: unknown codec SSID %#x, type table skipped\n",
+			 ssid);
+		return 0;
+	}
+
+	for (i = 0; i < n; i++) {
+		err = creative_icw_send_verb(chip, verbs[i], &resp);
+		if (err)
+			return err;
+	}
+
+	/* Read gate: the codec must still answer after the table. */
+	err = creative_icw_send_verb(chip,
+			creative_verb(ZXR_MAIN_CAD, 0, AC_VERB_PARAMETERS,
+				      AC_PAR_VENDOR_ID), &vendor);
+	if (err)
+		return err;
+	if (vendor != ZXR_CODEC_ID)
+		return -EIO;
+
+	dev_info(chip->dev, "Z: codec-type %s, %zu dwords\n",
+		 ssid == ZXR_CODEC_SUBSYS ? "ZxR" : "Zx", n);
+	return 0;
+}
+
 static int zxr_prepare_codec(struct creative_chip *chip)
 {
 	/*
--- a/cards/z/zxr/zxr_core.c
+++ b/cards/z/zxr/zxr_core.c
@@ -1971,6 +1971,11 @@
 	dev_info(chip->dev, "ZxR: GCAP %#06x, STATESTS %#06x, output SD base %#x\n",
 		 gcap, statests, chip->playback_stream_base);
 	pci_set_master(chip->pci);
+	err = z_send_type_verbs(chip);
+	if (err) {
+		dev_err(chip->dev, "Z: codec-type init failed (%d)\n", err);
+		return err;
+	}
 	err = creative_corb_init(chip);
 	if (err)
 		return err;
```

Apply/check:

```sh
git apply --check /tmp/01e.patch
git apply /tmp/01e.patch
```

---

## 2. Placement and unity-build visibility

### 2.1 Why the function lives in `zxr_seq.c`

`cards/z/z_family.c` includes, in order:

```c
#include "z_cards.c"
#include "zxr/zxr_core.c"	/* includes zxr_seq.c at zxr_core.c:575 */
#include "z/z.c"
```

`zxr_seq.c` is included at `zxr_core.c:575`, before `zxr_hda_start()` at
`zxr_core.c:1939`. A `static` function defined there is therefore visible to
the caller with **no forward declaration**. The macros the function uses are
also defined before the include:

- `ZXR_MAIN_CAD` (1), `ZXR_CODEC_ID` (0x11020011) and `ZXR_CODEC_SUBSYS`
  (0x11020033) at `zxr_core.c:13-15`;
- `AC_PAR_VENDOR_ID`, `AC_PAR_SUBSYSTEM_ID` and `AC_VERB_GET_SUBSYSTEM_ID`
  from `<sound/hda_verbs.h>` (`zxr_core.c:8`);
- `creative_icw_send_verb()` is an extern declaration in `creative.h:694`,
  defined in `creative_core.c:436`;
- `module_param_named()` is available because `creative_core.c` includes
  `<linux/module.h>` before including `cards/z/z_family.c`.

### 2.2 What would break if it went into `cards/z/z/z.c`

`z/z.c` is included **after** `zxr_core.c` in `z_family.c`, so a static
`z_send_type_verbs()` defined there is not visible at `zxr_hda_start()`
(implicit-declaration error in C99, or a static declaration conflict). If the
family split later moves the sender to `cards/z/z_seq.c`, do one of:

1. include the family file **before** `zxr/zxr_core.c` in `z_family.c`, or
2. add `int z_send_type_verbs(struct creative_chip *chip);` to `cards/z/z.h`
   and make the definition non-static, or
3. keep the sender in `zxr_core.c` and pass it a `const u32 *` table selected
   by family code.

This patch deliberately keeps it in `zxr_seq.c` for a minimal, compilable
change. The 37-entry table is family-shared, so a later cleanup should move
it to `cards/z/z_seq.c` together with the 01d sender, using option 1/2 above.

---

## 3. Table selection and the trailing `0x70a = 0`

### 3.1 Selection

The function reads the codec vendor/SSID over ICW, then:

| SSID | table | entries |
|---|---|---:|
| `0x11020033` (ZxR) | `zxr_type_verbs` | 20 |
| `0x11020023/24/25/27/28` (Z / Zx / Z SE) | `z_type_verbs` | 37 |
| anything else | none; `dev_warn`, return 0 | — |

The vendor gate is `0x11020011` (`1102:0011`); `AC_PAR_SUBSYSTEM_ID` is read
first, with the `AC_VERB_GET_SUBSYSTEM_ID` (nid 1) fallback that
`zxr_codec_id()` already uses. A failed or suspicious read returns before any
write (the "read gate").

### 3.2 Keep all 37/20 dwords

The patch sends the entire table, including the final `0x70a = 0`. That is safe
because the call is **before** `zxr_prepare_codec()`:

```text
zxr_hda_start():      z_send_type_verbs()   ... 0x70a = 1 ... 0x70a = 0
zxr_prepare_codec():  zxr_seq.c:613         0x70a = 1
```

So the early table ends with extensions disabled, then the existing prepare
path re-enables them, exactly the Windows split (`ctHDb` bus filter early,
`ctHda` function driver later). **Do not drop the terminator at this
placement.**

If the call is ever moved into `zxr_prepare_codec()` *after* line 613, either
send `n - 1` entries (drop the final `0x70a = 0`) or re-send `0x70a = 1`
afterwards; otherwise the extensions stay off going into the FLS load.

The `type_verbs=0` module parameter skips the table entirely; line 613 still
runs, so disabling this feature cannot disable CT extensions.

---

## 4. Build, test, rollback

### 4.1 Build

```sh
git apply --check /tmp/01e.patch && git apply /tmp/01e.patch
make -C /lib/modules/$(uname -r)/build M=$PWD modules
```

Expected: no new warnings; `modinfo snd-hda-codec-creative.ko` unchanged
except the new `type_verbs` parameter (visible under `parm:`).

### 4.2 Read-only checks (no codec writes)

The debugfs `cmd` file is deliberately read-only (GET/parameter verbs and BAR
reads only; see `zxr_core.c:700-770`). Before and after loading the patched
module:

```sh
D=/sys/kernel/debug/0000:06:00.0	# PCI name; use your slot
echo 'params 1 0 0x00' | sudo tee $D/cmd; sudo cat $D/cmd	# vendor
echo 'params 1 0 0x02' | sudo tee $D/cmd; sudo cat $D/cmd	# SSID
sudo cat $D/state
```

Expected vendor `0x11020011`; SSID `0x11020033` (ZxR) or
`0x1102002x` (Z family). These are the same reads the new gate performs, so a
mismatch here predicts a skipped table.

Read-only table verification is offline: re-extract the dwords from
`ctHDb.sys` and `diff` them against the arrays in the applied patch (the 01d
checker does this).

### 4.3 Hardware test

No QEMU was run here. On the real card:

1. Load with the default `type_verbs=1`; confirm
   `Z: codec-type Zx, 37 dwords` / `ZxR, 20 dwords` and no ICW timeout.
2. Play 48 kHz and 96 kHz stereo, 5.1, and Direct; capture mic/WUH; do a
   suspend/resume and a module reload. Compare `state` and the existing
   acceptance scripts (`tests/zxr-acceptance.sh`, `tests/z-family-smoke.sh`).
3. A/B with `type_verbs=0` (no table) and `type_verbs=1`; listen for init
   pops/noise and check sample-rate lock and channel mapping.
4. Stress: 20 reloads and 10 suspend/resume cycles with the table enabled.

### 4.4 Rollback

- Immediate, no rebuild:
  ```sh
  sudo modprobe -r snd_hda_codec_creative
  sudo modprobe snd_hda_codec_creative type_verbs=0
  ```
  `type_verbs` is `0444` (load-time only), so it cannot be toggled after bind;
  reload the module to change it.
- Permanent: `git apply -R /tmp/01e.patch` (or revert the commit), rebuild and
  reload.
- Boot failure: blacklist `snd_hda_codec_creative` and boot the previous
  kernel/module; the two hunks are independent of the rest of the tree.

### 4.5 Expected dmesg

Success:

```text
ZxR: GCAP 0x... STATESTS 0x... output SD base 0x...
Z: codec-type ZxR, 20 dwords
```

or `Z: codec-type Zx, 37 dwords` for Z/Zx/Z SE. A missing `Z:` line means the
function returned 0 early (module param off, non-Z board, or unknown SSID).

Failures:

```text
ICW ready timeout (verb=0x..., IRS=0x...)
Z: codec-type init failed (-110)
```

```text
Z: unknown codec SSID 0x..., type table skipped
```

The first pair means the codec did not accept the ICW handshake; the second
means the vendor/SSID gate did not match and no writes were sent. An
`ICW response timeout` is the same failure at the response stage. If the card
is otherwise healthy and only the table times out, re-test with
`type_verbs=0` to confirm the rest of bring-up is unaffected.

---

## 5. Risks and unknowns

- The ICW-before-CORB order matches the Windows bus-filter/function-driver
  split, but has not been run on hardware in this workstream. The first boot
  should use the A/B plan above.
- The vendor verbs in the tables (`0x7a1/0x7a2/0x7a3`, `0x78c/0x78b`,
  `0x503/0x522/0x523`, `0x218`, `0x73e`, `0x793`) are not decoded; a codec
  that accepts them may still change analog behaviour. The `type_verbs`
  switch is the rollback.
- The function fails bring-up on an ICW error. If hardware shows a benign
  timeout on one specific board, change the caller to `dev_warn` + continue
  rather than fail, but only after the A/B test proves audio is unaffected.
- `AC_PAR_SUBSYSTEM_ID` may return 0 on some codecs; the nid-1
  `AC_VERB_GET_SUBSYSTEM_ID` fallback is included. If both fail, the function
  returns the ICW error and bring-up stops.
- The 37-entry table is placed in `zxr_seq.c` for visibility, not because it
  is ZxR-only. Move it to `cards/z/z_seq.c` when the family split lands
  (§2.2), with the include-order/prototype change.
