// SPDX-License-Identifier: GPL-2.0-or-later
// Z/Zx/Z SE family-shared codec-type init (CAD 1).
//
// ctHDb.sys selects a CAD-1 verb table from CodecType_<SSID>: "Zx" for
// Z/Zx/Z SE, "ZxR" for the ZxR. The 37-dword Zx table is family data; the
// 20-dword ZxR table stays card-local in cards/z/zxr/zxr_seq.c and is passed
// in by the caller.
//
// C6a also holds the dependency-free family sequence prefix (BAR2/param/PLL,
// init verbs, clocks); the rest of the ZxR sequence stays in zxr_seq.c.
//
// The dwords are full ICW words: (CAD1 | nid | verb | value). They are sent
// through creative_icw_send_verb() (BAR+0x60 / IRS 0x68) before CORB is
// initialised, mirroring the Windows bus filter's early codec init.
#include <linux/moduleparam.h>
#include <sound/hda_verbs.h>
#include "creative.h"
#include "z.h"

static void zxr_bar2_init(struct creative_chip *chip)
{
	static const struct { u16 offset; u32 value; } init[] = {
		{ 0x400, 0 }, { 0x408, 0 }, { 0x40c, 0 },
		{ 0x01c, 0x00880480 }, { 0xc0c, 0x80 },
		{ 0xc00, 0x30 }, { 0xc04, 0 }, { 0xc0c, 0 },
		{ 0xc0c, 3 }, { 0xc0c, 3 }, { 0xc0c, 3 },
		{ 0xc08, 1 }, { 0xc08, 0xf1 }, { 0xc08, 1 },
		{ 0xc08, 0xc7 }, { 0xc08, 0xc1 }, { 0xc04, 0x80 },
	};
	unsigned int i;

	for (i = 0; i < ARRAY_SIZE(init); i++)
		creative_ext_writel(chip, init[i].offset, init[i].value);
}

static int zxr_chip_status(struct creative_chip *chip, u32 *status)
{
	return zxr_read(chip, Z_MAIN_CAD, WIDGET_CHIP_CTRL,
			VENDOR_CHIPIO_STATUS, 0, status);
}

static int zxr_param(struct creative_chip *chip, u8 id, u8 val)
{
	u32 status;
	int err, io_err;

	if (id < 32 && val < 8)
		return zxr_chip_verb(chip, VENDOR_CHIPIO_PARAM_SET,
				     (val << 5) | id);

	err = read_poll_timeout(zxr_chip_status, io_err, io_err || !status,
				1000, 100000, false, chip, &status);
	if (err || io_err)
		return err ?: io_err;
	err = zxr_chip_verb(chip, VENDOR_CHIPIO_PARAM_EX_ID_SET, id);
	if (err)
		return err;
	return zxr_chip_verb(chip, VENDOR_CHIPIO_PARAM_EX_VALUE_SET, val);
}

static int zxr_rate(struct creative_chip *chip, u8 connection, u8 rate)
{
	int err = zxr_param(chip, CONTROL_PARAM_CONN_POINT_ID, connection);

	return err ?: zxr_param(chip, CONTROL_PARAM_CONN_POINT_SR, rate);
}

static int zxr_8051_write(struct creative_chip *chip, u16 addr,
			  u16 write_verb, u8 value)
{
	int err;

	err = zxr_chip_verb(chip, VENDOR_CHIPIO_8051_ADDRESS_LOW, addr & 0xff);
	if (!err)
		err = zxr_chip_verb(chip, VENDOR_CHIPIO_8051_ADDRESS_HIGH,
				    addr >> 8);
	return err ?: zxr_chip_verb(chip, write_verb, value);
}

static int zxr_pll(struct creative_chip *chip, u8 reg, u8 val)
{
	return zxr_8051_write(chip, reg, VENDOR_CHIPIO_PLL_PMU_WRITE, val);
}

static int zxr_set_output_pin(struct creative_chip *chip, u8 nid, u16 mode)
{
	u32 ctl;
	int err;

	err = zxr_write(chip, nid, AC_VERB_SET_PIN_WIDGET_CONTROL, mode);
	err = err ?: zxr_read(chip, Z_MAIN_CAD, nid,
			      AC_VERB_GET_PIN_WIDGET_CONTROL, 0, &ctl);
	if (err)
		return err;
	return (ctl & (AC_PINCTL_OUT_EN | AC_PINCTL_HP_EN)) == mode ? 0 : -EIO;
}

/* ca0132_init_verbs0/1 as used by QUIRK_ZXR, before the firmware. */
static int zxr_init_verbs(struct creative_chip *chip)
{
	static const struct { u16 verb; u8 value; } init[] = {
		{ 0x70d, 0xf0 }, { 0x70e, 0xfe }, { 0x707, 0x75 },
		{ 0x707, 0xd3 }, { 0x707, 0x09 }, { 0x707, 0x53 },
		{ 0x707, 0xd4 }, { 0x707, 0xef }, { 0x707, 0x75 },
		{ 0x707, 0xd3 }, { 0x707, 0x09 }, { 0x707, 0x02 },
		{ 0x707, 0x37 }, { 0x707, 0x78 }, { 0x53c, 0xce },
		{ 0x575, 0xc9 }, { 0x53d, 0xce }, { 0x5b7, 0xc9 },
		{ 0x70d, 0xe8 }, { 0x70e, 0xfe }, { 0x707, 0x02 },
		{ 0x707, 0x68 }, { 0x707, 0x62 }, { 0x53a, 0xce },
		{ 0x546, 0xc9 }, { 0x53b, 0xce }, { 0x5e8, 0xc9 },
		{ 0x70d, 0x20 }, { 0x70e, 0x19 }, { 0x707, 0x00 },
		{ 0x539, 0xce }, { 0x546, 0xc9 }, { 0x70d, 0xb7 },
		{ 0x70e, 0x09 }, { 0x707, 0x10 }, { 0x70d, 0xaf },
		{ 0x70e, 0x09 }, { 0x707, 0x01 }, { 0x707, 0x05 },
		{ 0x70d, 0x73 }, { 0x70e, 0x09 }, { 0x707, 0x14 },
		{ 0x6ff, 0xc4 },
	};
	unsigned int i;
	int err;

	for (i = 0; i < ARRAY_SIZE(init); i++) {
		err = zxr_chip_verb(chip, init[i].verb, init[i].value);
		if (err)
			return err;
	}
	return 0;
}

/*
 * ZxR pin configuration defaults from ctHda.inf [PinConfig.AddReg],
 * PinConfig\11020033 (byte-for-byte identical in the 2014 and 2020
 * packages). Windows applies these through ctHda!0x80dc (HDA verbs
 * 0x71c..0x71f) for every node; Linux used to leave the codec/BIOS
 * defaults, so pins 0x0c/0x0e (which the ZxR marks "no physical
 * connection") kept jack-detect-capable defaults.
 */
static int zxr_set_clocks(struct creative_chip *chip)
{
	static const struct { u8 reg, value; } pll[] = {
		{ 0x43, 0x08 }, { 0x40, 0x0c }, { 0x41, 0x0b },
		{ 0x42, 0x07 }, { 0x45, 0x0d },
		/* chipio_enable_clocks() just before loading the DSP. */
		{ 0x00, 0xff }, { 0x05, 0x0b }, { 0x06, 0xff },
	};
	unsigned int i;
	int err;

	err = creative_dsp_chipio_write(chip, 0x189000, 0x1f100);
	if (err)
		return err;
	msleep(50);
	err = creative_dsp_chipio_write(chip, 0x18900c, 0x1f100);
	if (err)
		return err;
	msleep(50);
	/* Keep the ASI routing set by the driver (zxr_pre_dsp_setup). */
	err = zxr_8051_write(chip, 0xfa92, VENDOR_CHIPIO_8051_DATA_WRITE, 0x22);
	err = err ?: zxr_pll(chip, 0x51, 0x98);
	err = err ?: zxr_chip_verb(chip, 0x725, 0x82);
	err = err ?: zxr_param(chip, CONTROL_PARAM_ASI, 3);
	err = err ?: creative_dsp_chipio_write(chip, 0x18902c, 0);
	if (err)
		return err;
	msleep(50);
	err = creative_dsp_chipio_write(chip, 0x18902c, 3);
	if (err)
		return err;
	msleep(50);
	for (i = 0; i < ARRAY_SIZE(pll); i++) {
		err = zxr_pll(chip, pll[i].reg, pll[i].value);
		if (err)
			return err;
	}
	return 0;
}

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

static int zxr_stream(struct creative_chip *chip, u8 id, bool on)
{
	int err = zxr_param(chip, CONTROL_PARAM_STREAM_ID, id);

	return err ?: zxr_param(chip, CONTROL_PARAM_STREAM_CONTROL, on);
}

static int zxr_scp(struct creative_chip *chip, u8 module, u8 request, u32 value)
{
	u32 hdr = module | (0x20 << 8) | (request << 17) | BIT(27);

	return creative_dsp_scp_send(chip, hdr, &value, 1);
}

/*
 * Mic monitoring. Module 0x37 requests 8 and 0x10 are the DSP's two internal
 * input-to-output loopbacks. They are off at 1.0 (upstream's
 * sbz_setup_defaults() writes both to FLOAT_ONE, "Sets internal input
 * loopback to off, used to have a switch to enable input loopback, but turned
 * out to be way too buggy"), so writing 0 mixes the captured mic into the
 * DSP output with no host round trip. The selected output's pin alone decides
 * whether that reaches the ACM headphones or the front RCA speakers: the
 * other pin is muted by zxr_mute_pins() on every output change.
 *
 * Windows has a "Mic Monitoring Volume" slider next to the switch (BAML
 * sldrMicMonitoring / "Mic Monitoring Volume"). It is not a DSP parameter:
 * the panel drives the Windows endpoint monitor control
 * (CSCTSetMasterVolumeForTheOutputVolumeOfAudioInputEndpoint). Only the 0 /
 * 1.0 endpoints of the DSP loopback are proven, so the ALSA level scales the
 * proven full-mix value linearly: 100% keeps 0 (the current behaviour),
 * 0% sends 1.0 (off), and the switch still decides whether a value is sent.
 *
 * Keep both requests together: they are the two loopback paths of the same
 * switch, and a half-applied pair is muted again on any error.
 */
#define Z_MONITOR_OFF	0x3f800000	/* FLOAT_ONE: loopback off */

static u32 zxr_monitor_value(const struct creative_chip *chip)
{
	if (chip->z.monitor_level >= 100)
		return 0;
	return fx_f32(100 - chip->z.monitor_level, 100);
}

static int zxr_monitor_write(struct creative_chip *chip, bool active)
{
	u32 value = active ? zxr_monitor_value(chip) : Z_MONITOR_OFF;
	int err;

	err = zxr_scp(chip, 0x37, 0x08, value);
	return err ?: zxr_scp(chip, 0x37, 0x10, value);
}

/* Under zxr_mutex. Direct Stereo bypasses the DSP, so it never monitors. */
static int zxr_monitor_apply(struct creative_chip *chip, bool requested)
{
	bool active;
	int err;

	lockdep_assert_held(&chip->z.mutex);
	if (!READ_ONCE(chip->dsp_done))
		return -EBUSY;
	active = requested && chip->z.output != ZXR_DIRECT;
	err = zxr_monitor_write(chip, active);
	if (err) {
		/* Do not leave one of the pair on after a failed set. */
		zxr_monitor_write(chip, false);
		chip->z.monitor_active = false;
		return err;
	}
	chip->z.monitor_active = active;
	return 0;
}

/*
 * Push the requested switch state into the DSP, and keep the ALSA control
 * honest if a transport error makes that impossible. Called after capture
 * start/stop, output changes and resume: each may rebuild the mic or output
 * route around the loopback words.
 */
static void zxr_monitor_sync(struct creative_chip *chip)
{
	int err;

	lockdep_assert_held(&chip->z.mutex);
	if (!READ_ONCE(chip->dsp_done) ||
	    (!chip->z.monitor && !chip->z.monitor_active))
		return;
	err = zxr_monitor_apply(chip, chip->z.monitor);
	if (!err)
		return;
	dev_warn_ratelimited(chip->dev,
			     "ZxR: mic monitor update failed (%d); switch off\n",
			     err);
	chip->z.monitor = false;
	chip->z.monitor_active = false;
	if (chip->z.monitor_ctl)
		snd_ctl_notify(chip->card, SNDRV_CTL_EVENT_MASK_VALUE,
			       &chip->z.monitor_ctl->id);
}

/* For the ZxR PCM close path, which does not hold zxr_mutex. */
void creative_zxr_monitor_sync(struct creative_chip *chip)
{
	if (!chip->board || chip->board->family != CREATIVE_FAMILY_Z)
		return;
	mutex_lock(&chip->z.mutex);
	zxr_monitor_sync(chip);
	mutex_unlock(&chip->z.mutex);
}

static int zxr_effect_scp(struct creative_chip *chip, u8 module, u8 request,
			  u32 value)
{
	int err = zxr_scp(chip, module, request, value);

	/* Space the effects writes as Windows does to avoid filling the queue. */
	usleep_range(2000, 3000);
	return err;
}

static int zxr_speaker_mute(struct creative_chip *chip, bool muted)
{
	u32 target = muted ? 0x3f800000 : 0;
	u32 mute = U32_MAX;
	int attempt, err;

	lockdep_assert_held(&chip->z.mutex);
	/* Verify the DSP applied the requested state before changing the layout. */
	for (attempt = 0; attempt < 3; attempt++) {
		if (attempt)
			usleep_range(10000, 11000);
		err = zxr_effect_scp(chip, 0x96, 0x3a, target);
		err = err ?: creative_dsp_out_mute_get(chip, &mute);
		if (err)
			goto failed;
		if (mute == target)
			return 0;
	}
	err = -EIO;
failed:
	dev_warn_ratelimited(chip->dev,
			     "ZxR: RCA DSP mute %#x not confirmed (%d, read %#x)\n",
			     target, err, mute);
	return err;
}

static void zxr_read_infx_status(struct creative_chip *chip, u32 value)
{
	const u32 status_get = 0x80 | (0x20 << 8) | BIT(16) |
			       (0x3d << 17) | BIT(27);
	unsigned int announcements = atomic_read(&chip->scp_unsol);
	unsigned long start = jiffies;
	int err;

	err = creative_dsp_scp_send(chip, status_get, &value, 1);
	if (err) {
		dev_warn_ratelimited(chip->dev,
				     "ZxR: InFX status 0x80/0x3d read failed (%d)\n",
				     err);
		return;
	}
	dev_info_ratelimited(chip->dev,
			     "ZxR: InFX status 0x80/0x3d read in %u ms (%u DSP announcements)\n",
			     jiffies_to_msecs(jiffies - start),
			     atomic_read(&chip->scp_unsol) - announcements);
}

static int zxr_enable_infx(struct creative_chip *chip, bool focus, bool restart)
{
	const u32 enabled = 0x3f800000;
	int err;

	/* Focus selects the two-channel voice route observed on the ZxR. */
	err = zxr_stream(chip, 0x03, false);
	err = err ?: zxr_stream(chip, 0x04, false);
	if (restart) {
		/* Windows stops the voice processor when changing the mic mode. */
		err = err ?: zxr_param(chip, CONTROL_PARAM_VIP_SOURCE, 0);
		err = err ?: zxr_scp(chip, 0x80, 0x05, 0);
		if (!err)
			zxr_read_infx_status(chip, 0);
	}
	err = err ?: zxr_rate(chip, 0x03, 0x04); /* MICIN1, SR 16 kHz */
	err = err ?: zxr_rate(chip, 0x0c, 0x04); /* MICOUT1, SR 16 kHz */
	err = err ?: zxr_scp(chip, 0x80, 0x00, focus ? 0x40000000 : enabled);
	err = err ?: zxr_scp(chip, 0x80, 0x05, enabled);
	if (!err)
		zxr_read_infx_status(chip, enabled);
	err = err ?: zxr_param(chip, CONTROL_PARAM_VIP_SOURCE, 1);
	if (err)
		return err;

	msleep(60);
	err = zxr_stream(chip, 0x03, true);
	return err ?: zxr_stream(chip, 0x04, true);
}

#include "zxr/zxr_seq.c"
