// SPDX-License-Identifier: GPL-2.0-or-later
// ZxR-only InFX/CrystalVoice profile and defaults.
//
// The family implementation is cards/z/z_fx.c. A card without a profile
// (Z/Zx/Z SE until measured) exposes no InFX controls and applies no
// requests. The ZxR keeps the existing 19 controls and defaults.

static const struct zxr_infx_state zxr_infx_defaults = {
	.value = {
		[ZXR_INFX_NR] = 1,
		[ZXR_INFX_AEC] = 1,
		[ZXR_INFX_NR_LEVEL] = 50,
		[ZXR_INFX_SVM_LEVEL] = 74,
		[ZXR_INFX_FOCUS_WIDTH] = 30,
	},
};

/* ZxR OutFX defaults for 0x96 values 0x00..0x1a; zero means unset/default.
 * The per-output X-Bass and speaker layout live in the profile fields below.
 */
static const s16 zxr_outfx_defaults[0x1b] = {
	[0x00] = 1, [0x01] = 67, [0x03] = 50,
	[0x04] = 1, [0x05] = 74, [0x07] = 1, [0x08] = 65,
	[0x17] = 8, [0x18] = 1, [0x19] = 10,
};

const struct z_fx_profile zxr_fx_profile = {
	.infx_defaults = &zxr_infx_defaults,
	.infx = true,
	.mic_eq = true,
	.outfx = true,
	.outfx_defaults = zxr_outfx_defaults,
	.outfx_default_count = ARRAY_SIZE(zxr_outfx_defaults),
	.outfx_spk_cfg = ZXR_SPK_2_0,
	.outfx_xover = 80,
	.outfx_xbass_spk = { 8, 0, 10 },
	.outfx_xbass_hp = { 8, 1, 50 },
};
