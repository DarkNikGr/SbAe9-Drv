# 01g — family/card type-verb split patch

Workstream 1g. Apply-checkable patch for the step planned in
[01f](01f-family-type-verbs.md), against the `e9139c0` source tree (current
HEAD `9a27ec8` adds docs only). **No source edits were made**: the patch was
generated against `/tmp` copies of the six files and checked with
`git apply --check`.

Patch properties:

- Files: 1 new (`cards/z/z_seq.c`), 5 modified.
- `git apply --check /tmp/01g.patch` against the current tree: **clean**.
- CAD-1 behavior unchanged: same 37/20 tables, same pre-CORB point, same
  `Z: codec-type ...` log.
- DBpro 248 is **not** in this patch. It belongs to C8 (`05g` §C8 owns
  bring-up/board ops); the patch adds the precise stub/hook only (§3).
- `type_verbs` is kept, now defined in the family file.
- Build-checked in a `/tmp` copy: `make ... modules` exit 0, **0 warnings**
  (Fedora 7.3.6 headers); the source tree itself was untouched.

---

## 1. Patch

```diff
--- /dev/null
+++ b/cards/z/z_seq.c
@@ -0,0 +1,193 @@
+// SPDX-License-Identifier: GPL-2.0-or-later
+// Z/Zx/Z SE family-shared codec-type init (CAD 1).
+//
+// ctHDb.sys selects a CAD-1 verb table from CodecType_<SSID>: "Zx" for
+// Z/Zx/Z SE, "ZxR" for the ZxR. The 37-dword Zx table is family data; the
+// 20-dword ZxR table stays card-local in cards/z/zxr/zxr_seq.c and is passed
+// in by the caller.
+//
+// The dwords are full ICW words: (CAD1 | nid | verb | value). They are sent
+// through creative_icw_send_verb() (BAR+0x60 / IRS 0x68) before CORB is
+// initialised, mirroring the Windows bus filter's early codec init.
+#include <linux/moduleparam.h>
+#include <sound/hda_verbs.h>
+#include "creative.h"
+#include "z.h"
+
+/*
+ * Ends with 0x70a=0; zxr_prepare_codec() re-enables CT extensions at
+ * zxr_seq.c:613, matching the Windows ctHDb/ctHda split.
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
+static bool z_type_verbs_enable = true;
+module_param_named(type_verbs, z_type_verbs_enable, bool, 0444);
+MODULE_PARM_DESC(type_verbs, "Send the ctHDb CAD-1 codec-type init (default 1)");
+
+static int z_icw_send_table(struct creative_chip *chip, u8 cad,
+			    const u32 *verbs, size_t n)
+{
+	u32 vendor, resp;
+	size_t i;
+	int err;
+
+	for (i = 0; i < n; i++) {
+		err = creative_icw_send_verb(chip, verbs[i], &resp);
+		if (err)
+			return err;
+	}
+
+	/* Post-table read gate: the codec must still answer. */
+	err = creative_icw_send_verb(chip,
+			creative_verb(cad, 0, AC_VERB_PARAMETERS,
+				      AC_PAR_VENDOR_ID), &vendor);
+	if (err)
+		return err;
+	return vendor == Z_CODEC_ID ? 0 : -EIO;
+}
+
+int z_send_type_verbs(struct creative_chip *chip,
+		      const u32 *card_verbs, size_t card_n)
+{
+	const u32 *verbs;
+	size_t n;
+	u32 vendor, ssid;
+	int err;
+
+	BUILD_BUG_ON(ARRAY_SIZE(z_type_verbs) != 37);
+
+	if (!z_type_verbs_enable)
+		return 0;
+	if (!chip->board || chip->board->family != CREATIVE_FAMILY_Z)
+		return 0;
+	if (!(READ_ONCE(chip->codec_mask) & BIT(Z_MAIN_CAD)))
+		return -ENODEV;
+
+	/* Read gate: the codec must answer before it is programmed. */
+	err = creative_icw_send_verb(chip,
+			creative_verb(Z_MAIN_CAD, 0, AC_VERB_PARAMETERS,
+				      AC_PAR_VENDOR_ID), &vendor);
+	if (err)
+		return err;
+	if (vendor != Z_CODEC_ID)
+		return -ENODEV;
+
+	err = creative_icw_send_verb(chip,
+			creative_verb(Z_MAIN_CAD, 0, AC_VERB_PARAMETERS,
+				      AC_PAR_SUBSYSTEM_ID), &ssid);
+	if (err)
+		return err;
+	if (!ssid)
+		err = creative_icw_send_verb(chip,
+				creative_verb(Z_MAIN_CAD, 1,
+					      AC_VERB_GET_SUBSYSTEM_ID, 0),
+				&ssid);
+	if (err)
+		return err;
+
+	switch (ssid) {
+	case Z_CODEC_SUBSYS_ZXR:
+		if (!card_verbs || card_n != 20 ||
+		    (card_verbs[0] >> 28) != Z_MAIN_CAD)
+			return -EINVAL;
+		verbs = card_verbs;
+		n = card_n;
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
+	err = z_icw_send_table(chip, Z_MAIN_CAD, verbs, n);
+	if (err)
+		return err;
+
+	dev_info(chip->dev, "Z: codec-type %s, %zu dwords\n",
+		 ssid == Z_CODEC_SUBSYS_ZXR ? "ZxR" : "Zx", n);
+	return 0;
+}
--- a/cards/z/z_family.c
+++ b/cards/z/z_family.c
@@ -4,4 +4,5 @@
 // remaining Z-family quirks. The family descriptor table is not bound yet.
 #include "z/z.c"
 #include "z_cards.c"
+#include "z_seq.c"
 #include "zxr/zxr_core.c"
--- a/cards/z/z.h
+++ b/cards/z/z.h
@@ -12,6 +12,12 @@
 #include <linux/types.h>
 #include <sound/memalloc.h>
 
+struct creative_chip;
+
+#define Z_MAIN_CAD		1
+#define Z_CODEC_ID		0x11020011
+#define Z_CODEC_SUBSYS_ZXR	0x11020033
+
 struct snd_kcontrol;
 struct snd_pcm;
 struct snd_pcm_runtime;
@@ -292,6 +298,8 @@
 const struct z_card_desc *z_family_select(u16 pci_subsys, u32 codec_ssid);
 const struct z_card_desc *z_card(const struct creative_chip *chip);
 int z_load_firmware(struct creative_chip *chip);
+int z_send_type_verbs(struct creative_chip *chip,
+		      const u32 *card_verbs, size_t card_n);
 bool z_is_card(const struct creative_chip *chip, enum z_card_id id);
 
 static inline bool z_has_cap(const struct creative_chip *chip, u32 cap)
--- a/cards/z/zxr/zxr.h
+++ b/cards/z/zxr/zxr.h
@@ -44,4 +44,5 @@
 
 struct creative_xcap;
 const struct creative_xcap *creative_zxr_xcap_desc(unsigned int i);
+int zxr_send_dbpro_verbs(struct creative_chip *chip);
 #endif
--- a/cards/z/zxr/zxr_core.c
+++ b/cards/z/zxr/zxr_core.c
@@ -10,9 +10,9 @@
 
 MODULE_INFO(zxr_revision, "22");
 
-#define ZXR_MAIN_CAD		1
-#define ZXR_CODEC_ID		0x11020011
-#define ZXR_CODEC_SUBSYS	0x11020033
+#define ZXR_MAIN_CAD		Z_MAIN_CAD
+#define ZXR_CODEC_ID		Z_CODEC_ID
+#define ZXR_CODEC_SUBSYS	Z_CODEC_SUBSYS_ZXR
 #define ZXR_DBPRO_SUBSYS	0x1102003f
 #define ZXR_FRONT_PIN		0x0b
 #define ZXR_REAR_HP_PIN		0x0f
@@ -202,6 +202,17 @@
 		dev_info(chip->dev,
 			 "ZxR: DBpro confirmed (SSID %#010x)\n", ssid);
 	}
+
+	/*
+	 * C8: the 248-dword CAD-2 codec init belongs here (01c Appendix A).
+	 * The stub is a no-op until C8 adds the table and its gates.
+	 */
+	err = zxr_send_dbpro_verbs(chip);
+	if (err) {
+		dev_warn_ratelimited(chip->dev,
+				     "ZxR: DBpro codec init failed (%d)\n", err);
+		return err;
+	}
 	WRITE_ONCE(chip->zxr.dbpro_wakes, chip->zxr.dbpro_wakes + 1);
 	return 0;
 }
@@ -1973,7 +1984,8 @@
 	dev_info(chip->dev, "ZxR: GCAP %#06x, STATESTS %#06x, output SD base %#x\n",
 		 gcap, statests, chip->playback_stream_base);
 	pci_set_master(chip->pci);
-	err = z_send_type_verbs(chip);
+	err = z_send_type_verbs(chip, zxr_type_verbs,
+				ARRAY_SIZE(zxr_type_verbs));
 	if (err) {
 		dev_err(chip->dev, "Z: codec-type init failed (%d)\n", err);
 		return err;
--- a/cards/z/zxr/zxr_seq.c
+++ b/cards/z/zxr/zxr_seq.c
@@ -536,93 +536,8 @@
 }
 
 
-/*
- * CAD-1 codec-type init from ctHDb.sys (6.0.102.0075; 0074/2014 identical).
- * The dwords are full ICW words: (CAD1 | nid | verb | value). They are sent
- * through creative_icw_send_verb() (BAR+0x60 / IRS 0x68) before CORB is
- * initialised, mirroring the HDA bus filter's early codec init.
- *
- * Z/Zx/Z SE use the 37-dword Zx table; ZxR uses the 20-dword ZxR table.
- * Both end with 0x70a=0; zxr_prepare_codec() re-enables CT extensions at
- * zxr_seq.c:613, matching Windows (ctHDb early, ctHda later).
- */
-static const u32 z_type_verbs[] = {
-	/* 0x04370: CAD1 nid 0x15, 0x70d = 0x09 (shared with ZxR) */
-	0x11570d09,
-	/* 0x04374: CAD1 nid 0x15, 0x70c = 0x23 (shared with ZxR) */
-	0x11570c23,
-	/* 0x04378: CAD1 nid 0x15, 0x70a = 0x01 (shared with ZxR) */
-	0x11570a01,
-	/* 0x0437c: CAD1 nid 0x02, 0x7a1 = 0xe4 (shared with ZxR) */
-	0x1027a1e4,
-	/* 0x04380: CAD1 nid 0x02, 0x7a2 = 0x05 (shared with ZxR) */
-	0x1027a205,
-	/* 0x04384: CAD1 nid 0x02, 0x7a3 = 0x0a (shared with ZxR) */
-	0x1027a30a,
-	/* 0x04388: CAD1 nid 0x03, 0x7a1 = 0xe4 (Zx-only) */
-	0x1037a1e4,
-	/* 0x0438c: CAD1 nid 0x03, 0x7a2 = 0x05 (Zx-only) */
-	0x1037a205,
-	/* 0x04390: CAD1 nid 0x03, 0x7a3 = 0x0a (Zx-only) */
-	0x1037a30a,
-	/* 0x04394: CAD1 nid 0x05, 0x7a1 = 0xe0 (Zx-only) */
-	0x1057a1e0,
-	/* 0x04398: CAD1 nid 0x05, 0x7a2 = 0x01 (Zx-only) */
-	0x1057a201,
-	/* 0x0439c: CAD1 nid 0x05, 0x7a3 = 0x0a (Zx-only) */
-	0x1057a30a,
-	/* 0x043a0: CAD1 nid 0x07, 0x7a1 = 0xe4 (shared with ZxR) */
-	0x1077a1e4,
-	/* 0x043a4: CAD1 nid 0x07, 0x7a2 = 0x01 (shared with ZxR) */
-	0x1077a201,
-	/* 0x043a8: CAD1 nid 0x07, 0x7a3 = 0x0a (shared with ZxR) */
-	0x1077a30a,
-	/* 0x043ac: CAD1 nid 0x09, 0x7a1 = 0xf0 (Zx-only) */
-	0x1097a1f0,
-	/* 0x043b0: CAD1 nid 0x09, 0x7a2 = 0x01 (Zx-only) */
-	0x1097a201,
-	/* 0x043b4: CAD1 nid 0x09, 0x7a3 = 0x0a (Zx-only) */
-	0x1097a30a,
-	/* 0x043b8: CAD1 nid 0x0c, 0x78c = 0x02 (Zx-only) */
-	0x10c78c02,
-	/* 0x043bc: CAD1 nid 0x0e, 0x78b = 0x04 (Zx-only) */
-	0x10e78b04,
-	/* 0x043c0: CAD1 nid 0x15, 0x70d = 0x40 (Zx-only) */
-	0x11570d40,
-	/* 0x043c4: CAD1 nid 0x15, 0x70c = 0x02 (Zx-only) */
-	0x11570c02,
-	/* 0x043c8: CAD1 nid 0x15, 0x70d = 0x41 (Zx-only) */
-	0x11570d41,
-	/* 0x043cc: CAD1 nid 0x15, 0x70c = 0x02 (Zx-only) */
-	0x11570c02,
-	/* 0x043d0: CAD1 nid 0x15, 0x70d = 0x45 (Zx-only) */
-	0x11570d45,
-	/* 0x043d4: CAD1 nid 0x15, 0x70c = 0x02 (Zx-only) */
-	0x11570c02,
-	/* 0x043d8: CAD1 nid 0x15, 0x503 = 0x90 (Zx-only) */
-	0x11550390,
-	/* 0x043dc: CAD1 nid 0x15, 0x523 = 0x93 (Zx-only) */
-	0x11552393,
-	/* 0x043e0: CAD1 nid 0x06, 0x218 = 0x31 (shared with ZxR) */
-	0x10621831,
-	/* 0x043e4: CAD1 nid 0x06, 0x73e = 0x80 (shared with ZxR) */
-	0x10673e80,
-	/* 0x043e8: CAD1 nid 0x15, 0x70d = 0x43 (Zx-only) */
-	0x11570d43,
-	/* 0x043ec: CAD1 nid 0x15, 0x70c = 0x06 (shared with ZxR) */
-	0x11570c06,
-	/* 0x043f0: CAD1 nid 0x06, 0x793 = 0x00 (shared with ZxR) */
-	0x10679300,
-	/* 0x043f4: CAD1 nid 0x15, 0x523 = 0x90 (shared with ZxR) */
-	0x11552390,
-	/* 0x043f8: CAD1 nid 0x06, 0x70d = 0x01 (shared with ZxR) */
-	0x10670d01,
-	/* 0x043fc: CAD1 nid 0x15, 0x522 = 0x90 (Zx-only) */
-	0x11552290,
-	/* 0x04400: CAD1 nid 0x15, 0x70a = 0x00 (shared with ZxR) */
-	0x11570a00,
-};
 
+/* ZxR card-only CAD-1 codec-type table (ctHDb CodecType "ZxR"). */
 static const u32 zxr_type_verbs[] = {
 	/* 0x04410: CAD1 nid 0x15, 0x70d = 0x09 (shared with Zx) */
 	0x11570d09,
@@ -666,88 +581,17 @@
 	0x11570a00,
 };
 
-static bool z_type_verbs_enable = true;
-module_param_named(type_verbs, z_type_verbs_enable, bool, 0444);
-MODULE_PARM_DESC(type_verbs, "Send the ctHDb CAD-1 codec-type init (default 1)");
+static_assert(ARRAY_SIZE(zxr_type_verbs) == 20);
 
-static int z_send_type_verbs(struct creative_chip *chip)
+/*
+ * C8 hook: the 248-dword CAD-2 (DBpro) init from ctHDb.sys belongs here
+ * (01c Appendix A). This stub keeps the bring-up call site in place; C8
+ * fills the table, the codec_ok_mask/CAD-2 read gates and the
+ * dbpro_verbs_done flag.
+ */
+int zxr_send_dbpro_verbs(struct creative_chip *chip)
 {
-	const u32 *verbs;
-	size_t n, i;
-	u32 vendor, ssid, resp;
-	int err;
-
-	BUILD_BUG_ON(ARRAY_SIZE(z_type_verbs) != 37);
-	BUILD_BUG_ON(ARRAY_SIZE(zxr_type_verbs) != 20);
-	BUILD_BUG_ON(z_type_verbs[0] >> 28 != ZXR_MAIN_CAD);
-	BUILD_BUG_ON(zxr_type_verbs[0] >> 28 != ZXR_MAIN_CAD);
-
-	if (!z_type_verbs_enable)
-		return 0;
-	if (!chip->board || chip->board->family != CREATIVE_FAMILY_Z)
-		return 0;
-	if (!(READ_ONCE(chip->codec_mask) & BIT(ZXR_MAIN_CAD)))
-		return -ENODEV;
-
-	/* Read gate: the codec must answer before it is programmed. */
-	err = creative_icw_send_verb(chip,
-			creative_verb(ZXR_MAIN_CAD, 0, AC_VERB_PARAMETERS,
-				      AC_PAR_VENDOR_ID), &vendor);
-	if (err)
-		return err;
-	if (vendor != ZXR_CODEC_ID)
-		return -ENODEV;
-
-	err = creative_icw_send_verb(chip,
-			creative_verb(ZXR_MAIN_CAD, 0, AC_VERB_PARAMETERS,
-				      AC_PAR_SUBSYSTEM_ID), &ssid);
-	if (err)
-		return err;
-	if (!ssid)
-		err = creative_icw_send_verb(chip,
-				creative_verb(ZXR_MAIN_CAD, 1,
-					      AC_VERB_GET_SUBSYSTEM_ID, 0),
-				&ssid);
-	if (err)
-		return err;
-
-	switch (ssid) {
-	case ZXR_CODEC_SUBSYS:			/* 0x11020033 */
-		verbs = zxr_type_verbs;
-		n = ARRAY_SIZE(zxr_type_verbs);
-		break;
-	case 0x11020023:			/* Z */
-	case 0x11020024:			/* Z */
-	case 0x11020025:			/* Zx */
-	case 0x11020027:			/* Z */
-	case 0x11020028:			/* Z SE */
-		verbs = z_type_verbs;
-		n = ARRAY_SIZE(z_type_verbs);
-		break;
-	default:
-		dev_warn(chip->dev,
-			 "Z: unknown codec SSID %#x, type table skipped\n",
-			 ssid);
-		return 0;
-	}
-
-	for (i = 0; i < n; i++) {
-		err = creative_icw_send_verb(chip, verbs[i], &resp);
-		if (err)
-			return err;
-	}
-
-	/* Read gate: the codec must still answer after the table. */
-	err = creative_icw_send_verb(chip,
-			creative_verb(ZXR_MAIN_CAD, 0, AC_VERB_PARAMETERS,
-				      AC_PAR_VENDOR_ID), &vendor);
-	if (err)
-		return err;
-	if (vendor != ZXR_CODEC_ID)
-		return -EIO;
-
-	dev_info(chip->dev, "Z: codec-type %s, %zu dwords\n",
-		 ssid == ZXR_CODEC_SUBSYS ? "ZxR" : "Zx", n);
+	(void)chip;
 	return 0;
 }
 
```

Extract from this document and check:

```sh
sed -n '/^```diff$/,/^```$/p' 01g-family-type-verbs-patch.md | \
	sed '1d;$d' > /tmp/01g.patch
git apply --check /tmp/01g.patch
```

Reported result in this workstream: **clean** (no output, exit 0). The same
patch built cleanly in `/tmp/zxr-01g-build` (copy + `patch -p1`, then
`make -C /lib/modules/$(uname -r)/build M=$PWD modules -j4`): exit 0, no
warnings, `modinfo` lists `type_verbs` and no `dbpro_init` (C8).

---

## 2. What the patch does

### 2.1 New `cards/z/z_seq.c`

- Owns the 37-dword `z_type_verbs[]` (Z/Zx/Z SE).
- Owns `z_send_type_verbs(chip, card_verbs, card_n)`:
  - `type_verbs` gate, family gate, CAD-1 bit, vendor `1102:0011`, SSID read
    (`AC_PAR_SUBSYSTEM_ID` with the nid-1 fallback);
  - SSID `0x11020033` uses the passed card table (20 entries, first dword CAD
    1 checked at runtime);
  - SSIDs `0x11020023/24/25/27/28` use the family table;
  - sends via `z_icw_send_table()` (`creative_icw_send_verb()`, BAR+0x60) and
    does the post-table vendor read gate;
  - logs `Z: codec-type %s, %zu dwords`.
- Owns `z_icw_send_table()`.
- Owns the `type_verbs` module parameter.

### 2.2 `cards/z/zxr/zxr_seq.c`

- Keeps only `zxr_type_verbs[20]` (card-only) with a `static_assert` on the
  size (20 entries); the family sender checks the first dword's CAD at runtime.
- Removes the family table, the old `z_send_type_verbs()` and the
  `type_verbs` parameter.
- Adds the C8 stub:
  ```c
  int zxr_send_dbpro_verbs(struct creative_chip *chip)
  {
  	(void)chip;
  	return 0;
  }
  ```
  with a comment pointing at 01c Appendix A and the C8 gates.

### 2.3 `cards/z/z_family.c`

```c
#include "z/z.c"
#include "z_cards.c"
#include "z_seq.c"
#include "zxr/zxr_core.c"
```

`z_seq.c` is before `zxr_core.c`, so the family sender is defined before
`zxr_hda_start()`.

### 2.4 `cards/z/z.h` and `cards/z/zxr/zxr.h`

- `z.h`: `struct creative_chip;`, `Z_MAIN_CAD` (1), `Z_CODEC_ID`
  (0x11020011), `Z_CODEC_SUBSYS_ZXR` (0x11020033), and the
  `z_send_type_verbs()` prototype.
- `zxr.h`: `zxr_send_dbpro_verbs()` prototype (the stub is defined after
  `creative_zxr_dbpro_ready()`, which calls it).

### 2.5 `cards/z/zxr/zxr_core.c`

- `ZXR_MAIN_CAD`/`ZXR_CODEC_ID`/`ZXR_CODEC_SUBSYS` become aliases of the new
  `Z_*` constants; all existing ZxR code is unchanged.
- The call site stays after `pci_set_master()` and before
  `creative_corb_init()`:
  ```c
  err = z_send_type_verbs(chip, zxr_type_verbs,
  			ARRAY_SIZE(zxr_type_verbs));
  ```
- Adds the C8 hook in `creative_zxr_dbpro_ready()`, after the DBpro is
  confirmed and `codec_ok_mask` bit 2 is set, before `dbpro_wakes++`:
  ```c
  err = zxr_send_dbpro_verbs(chip);
  if (err) {
  	dev_warn_ratelimited(chip->dev,
  			     "ZxR: DBpro codec init failed (%d)\n", err);
  	return err;
  }
  ```
  With the stub this is a no-op; C8 replaces the stub with the 248-dword
  table and its gates.

---

## 3. Why the DBpro 248 table is a C8 stub

`05g` assigns C8 "Bring-up and board ops" and moves
`creative_zxr_dbpro_ready()`/`zxr_bringup()`/`zxr_hda_start()` into the family
core. The 248-dword CAD-2 table is part of that bring-up:

- it needs the CAD-2 wake (`creative_zxr_dbpro_ready()`), which C8 moves;
- it needs `dbpro_verbs_done`, reset on bring-up/hotplug, which C8 owns;
- it is 248 dwords and would dominate a mechanical family/card split.

This patch therefore adds only the precise hook: the function name, prototype,
and call site. C8 fills the body from 01c Appendix A (sha256
`a1f7a26ed3d733c2b21701124a067a77833479d27fad09cb4a03ccad02ee3b1e`), adds
the `dbpro_init` switch, `codec_ok_mask` bit 2 gate, per-verb CORB error and
`dbpro_verbs_done`, and the `ZxR: DBpro codec init, 248 dwords` log.

The stub returns 0, so this patch changes no DBpro behavior.

---

## 4. Build + ZxR acceptance gate

### 4.1 Build

```sh
git apply --check /tmp/01g.patch && git apply /tmp/01g.patch
make -C /lib/modules/$(uname -r)/build M=$PWD modules
```

Verified in the /tmp copy: exit 0, **0 warnings**;
`modinfo snd-hda-codec-creative.ko` lists
`type_verbs:Send the ctHDb CAD-1 codec-type init (default 1)`. No `dbpro_init`
parameter yet (C8).

### 4.2 ZxR acceptance

Run the existing ZxR gate:

```sh
tests/zxr-acceptance.sh
tests/zxr-testsuite.sh
tests/zxr-dbpro-test.sh --both
```

Expected log is the same as before the split:

```text
Z: codec-type ZxR, 20 dwords
```

Same table, same order (after `pci_set_master`, before `creative_corb_init`).
No new DBpro line: the stub is silent. Absent: `ICW ready timeout`,
`ICW response timeout`, `Z: codec-type init failed`.

`type_verbs=0` must still suppress the line and leave audio working (the
parameter moved files, not semantics).

### 4.3 Not in this gate

A Z/Zx/Z SE first probe is **not** part of this gate:
`zxr_identify()` still rejects any main SSID other than `0x11020033`. The
family table and dispatcher are ready, but the first Z probe needs the
separate identify gate from 01f §6.4.

### 4.4 Rollback

```sh
git apply -R /tmp/01g.patch
# or: git revert <commit>
```

No state/struct change and no new module parameter, so rollback is the two
file moves plus the include/prototype lines. At runtime, `type_verbs=0`
disables the CAD-1 table without rebuilding.

---

## 5. Include order and static visibility

- `z_seq.c` is included before `zxr_core.c`; its `z_send_type_verbs()` is
  non-static with a `z.h` prototype, so the call at `zxr_core.c:1984` works
  regardless of order. `z_type_verbs[]` stays `static` in `z_seq.c`.
- The `Z_*` constants live in `z.h` because `z_seq.c` is compiled before
  `zxr_core.c`, where the old `ZXR_*` macros were defined. `zxr_core.c` aliases
  them, so no ZxR call site changes.
- `z_seq.c` includes `<sound/hda_verbs.h>` and `<linux/moduleparam.h>` itself;
  it cannot rely on `zxr_core.c`'s later includes for `AC_*` or the module
  parameter macro.
- `zxr_type_verbs[]` is `static` in `zxr_seq.c` (included at
  `zxr_core.c:575`), before `zxr_hda_start()` (1939), so the call site can
  reference it. If the call site ever moves earlier, add a getter.
- `zxr_send_dbpro_verbs()` is defined in `zxr_seq.c` after
  `creative_zxr_dbpro_ready()` (154), so the prototype in `zxr.h` is required.
- `z.h` needs `struct creative_chip;` for the prototype; it is added.

---

## 6. Unknowns

- The patch is apply-checked and built in a /tmp copy, not in the source tree;
  hardware is still required for the ZxR acceptance gate (§4.2).
- The DBpro body is deliberately absent; C8's table and gates are not
  exercised here.
- `zxr_identify()` still refuses Z/Zx/Z SE, so the first Z probe remains a
  separate change (01f §6.4).
- The 248-dword table's verbs are undecoded; C8's `dbpro_init` switch is the
  rollback for that step.
