// SPDX-License-Identifier: GPL-2.0-or-later
// Z/Zx/Z SE family-shared codec-type init (CAD 1).
//
// ctHDb.sys selects a CAD-1 verb table from CodecType_<SSID>: "Zx" for
// Z/Zx/Z SE, "ZxR" for the ZxR. The 37-dword Zx table is family data; the
// 20-dword ZxR table stays card-local in cards/z/zxr/zxr_seq.c and is passed
// in by the caller.
//
// The dwords are full ICW words: (CAD1 | nid | verb | value). They are sent
// through creative_icw_send_verb() (BAR+0x60 / IRS 0x68) before CORB is
// initialised, mirroring the Windows bus filter's early codec init.
#include <linux/moduleparam.h>
#include <sound/hda_verbs.h>
#include "creative.h"
#include "z.h"

/*
 * Ends with 0x70a=0; zxr_prepare_codec() re-enables CT extensions at
 * zxr_seq.c:613, matching the Windows ctHDb/ctHda split.
 */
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

static bool z_type_verbs_enable = true;
module_param_named(type_verbs, z_type_verbs_enable, bool, 0444);
MODULE_PARM_DESC(type_verbs, "Send the ctHDb CAD-1 codec-type init (default 1)");

static int z_icw_send_table(struct creative_chip *chip, u8 cad,
			    const u32 *verbs, size_t n)
{
	u32 vendor, resp;
	size_t i;
	int err;

	for (i = 0; i < n; i++) {
		err = creative_icw_send_verb(chip, verbs[i], &resp);
		if (err)
			return err;
	}

	/* Post-table read gate: the codec must still answer. */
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
	u32 vendor, ssid;
	int err;

	BUILD_BUG_ON(ARRAY_SIZE(z_type_verbs) != 37);

	if (!z_type_verbs_enable)
		return 0;
	if (!chip->board || chip->board->family != CREATIVE_FAMILY_Z)
		return 0;
	if (!(READ_ONCE(chip->codec_mask) & BIT(Z_MAIN_CAD)))
		return -ENODEV;

	/* Read gate: the codec must answer before it is programmed. */
	err = creative_icw_send_verb(chip,
			creative_verb(Z_MAIN_CAD, 0, AC_VERB_PARAMETERS,
				      AC_PAR_VENDOR_ID), &vendor);
	if (err)
		return err;
	if (vendor != Z_CODEC_ID)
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
		if (!card_verbs || card_n != 20 ||
		    (card_verbs[0] >> 28) != Z_MAIN_CAD)
			return -EINVAL;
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
