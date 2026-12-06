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

const struct z_fx_profile zxr_fx_profile = {
	.infx_defaults = &zxr_infx_defaults,
	.infx = true,
	.mic_eq = true,
};
