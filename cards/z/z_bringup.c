// SPDX-License-Identifier: GPL-2.0-or-later
// Z-family first-probe bring-up and minimal controls.
//
// Included after z_route.c, so it can use the C7a transports/controls in
// z_core.c, the C6 sequence in z_seq.c/zxr_seq.c, and the Z route helpers.
// The Z SE path deliberately stops after PCM 0: no Direct, capture, DBpro,
// optical, InFX/OutFX, Output Select, speaker setup or 600 ohm.

#include <linux/bitfield.h>
#include <linux/delay.h>
#include <sound/hda_verbs.h>
#include "ca0132_regs.h"
#include "creative.h"

/* The 37-dword Zx table is selected when card_verbs is NULL. */
int z_hda_start(struct creative_chip *chip)
{
	u16 gcap = creative_hda_readw(chip, AZX_REG_GCAP);
	unsigned int inputs = FIELD_GET(AZX_GCAP_ISS, gcap);
	u16 statests;
	int err;

	if (gcap == U16_MAX || !FIELD_GET(AZX_GCAP_OSS, gcap) || !inputs)
		return -ENODEV;
	chip->playback_stream_base = 0x80 + 0x20 * inputs;
	chip->playback_stream_tag = 1;

	creative_hda_writel(chip, AZX_REG_INTCTL, 0);
	err = z_hold_reset(chip);
	if (err)
		return err;
	chip->z.in_reset = false;
	err = creative_hw_reset(chip);
	if (err)
		return err;

	/* Accept DSP reply announcements before starting the CORB and RIRB. */
	creative_hda_writel(chip, AZX_REG_GCTL, AZX_GCTL_RESET | AZX_GCTL_UNSOL);
	chip->unsol_parked = false;
	msleep(CREATIVE_CODEC_PROBE_DELAY_MS);
	statests = creative_hda_readw(chip, AZX_REG_STATESTS);
	if (statests == U16_MAX)
		return -ENODEV;
	chip->codec_mask = statests & 0x0f;
	creative_hda_writew(chip, AZX_REG_STATESTS, chip->codec_mask);
	dev_info(chip->dev,
		 "Z SE: GCAP %#06x, STATESTS %#06x, output SD base %#x\n",
		 gcap, statests, chip->playback_stream_base);
	pci_set_master(chip->pci);

	err = z_send_type_verbs(chip, NULL, 0);
	if (err) {
		dev_err(chip->dev, "Z SE: codec-type init failed (%d)\n", err);
		return err;
	}
	return creative_corb_init(chip);
}

int z_identify_codec(struct creative_chip *chip, u32 ssid, const char *tag)
{
	u32 got = 0;
	int err;

	err = z_codec_id(chip, Z_MAIN_CAD, &got);
	if (err || got != ssid) {
		const char *name = creative_codec_name(got);

		if (name)
			dev_err(chip->dev,
				"%s: detected %s (codec SSID %#010x): not supported by this driver yet\n",
				tag, name, got);
		else
			dev_err(chip->dev, "%s: main codec rejected (SSID %#010x)\n",
				tag, got);
		return err ?: -ENODEV;
	}
	chip->codec_ok_mask = BIT(Z_MAIN_CAD);
	chip->z.codec_valid = true;
	dev_info(chip->dev, "%s: main codec confirmed (SSID %#010x)\n",
		 tag, got);
	return 0;
}

/*
 * The Z Windows sequence is the common codec init with the Z route helpers
 * substituted for the ZxR BAR2/pin/mic blocks. The ZxR codec flags are used
 * verbatim because the 0075 INF sets the same global PortA10KOhmLoad=1 and
 * no PortD key. The Z PLL byte remains unmeasured: z_set_clocks() writes
 * the ZxR byte, so a hardware trace may still replace it.
 */
static int z_prepare_codec_minimal(struct creative_chip *chip)
{
	static const u8 flags[] = {
		0x80 | CONTROL_FLAG_DSP_96KHZ, 0x80 | CONTROL_FLAG_DAC_96KHZ,
		0x80 | CONTROL_FLAG_ADC_B_96KHZ, 0x80 | CONTROL_FLAG_ADC_C_96KHZ,
		0x80 | CONTROL_FLAG_SRC_RATE_96KHZ, CONTROL_FLAG_IDLE_ENABLE,
		CONTROL_FLAG_SPDIF2OUT, CONTROL_FLAG_PORT_D_10KOHM_LOAD,
		0x80 | CONTROL_FLAG_PORT_A_10KOHM_LOAD,
	};
	unsigned int i;
	int err;

	err = z_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET,
			    CONTROL_FLAG_IDLE_ENABLE);
	err = err ?: z_pre_dsp(chip);
	/* NID 1 is the audio function group; Z_MAIN_CAD is the codec address. */
	err = err ?: z_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
	err = err ?: z_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
	err = err ?: z_write(chip, 1, AC_VERB_SET_POWER_STATE, AC_PWRST_D0);
	err = err ?: z_pmr1(chip);
	err = err ?: z_set_pin_configs(chip);
	z_bar2_init(chip);
	for (i = 0; i < ARRAY_SIZE(flags); i++) {
		err = err ?: z_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET,
					   flags[i]);
	}
	err = err ?: z_chip_verb(chip, VENDOR_CHIPIO_CT_EXTENSIONS_ENABLE, 1);
	err = err ?: z_write(chip, Z_MAIN_DAC, 0x797, 0);
	err = err ?: z_write(chip, Z_MAIN_DAC, 0x798, 0);
	err = err ?: z_pll(chip, 0x49, 0x88);
	err = err ?: z_init_verbs(chip);
	/* 03b §8: Windows writes all four 0x1890xx words, not just 0/0xc. */
	err = err ?: creative_dsp_chipio_write(chip, 0x189004, 0x1f100);
	err = err ?: creative_dsp_chipio_write(chip, 0x189008, 0x1f100);
	return err ?: z_set_clocks(chip);
}

int z_bringup_minimal(struct creative_chip *chip)
{
	int err, vol_err;

	mutex_lock(&chip->z.mutex);
	if (!chip->card) {
		chip->z.volume[0] = Z_VOLUME_DEFAULT;
		chip->z.volume[1] = Z_VOLUME_DEFAULT;
		chip->z.muted = false;
	}
	chip->z.codec_valid = false;
	chip->z.streams_touched = false;
	chip->z.output_valid = false;
	chip->z.output = Z_OUTPUT_SPEAKERS;
	chip->z.playback_nid = 0;
	chip->z.processed_route_ready = false;
	chip->z.src_clock = 0;
	chip->z.wuh_pin_touched = false;
	chip->z.dsp_playback_ref = Z_DSP_REF_ABSENT;
	chip->z.mic_needs_setup = false;
	chip->card_hung = false;
	chip->card_gone = false;
	chip->corb_to_run = 0;
	chip->codec_ok_mask = 0;
	WRITE_ONCE(chip->pb_format, 0);
	WRITE_ONCE(chip->cap_format, 0);
	WRITE_ONCE(chip->z.wuh_format, 0);
	WRITE_ONCE(chip->dsp_done, 0);
	creative_dsp_chipio_addr_invalidate();

	err = z_hda_start(chip);
	if (err) {
		dev_err(chip->dev, "Z SE: HDA/codec probe failed (%d)\n", err);
		goto out;
	}
	err = z_identify_codec(chip, 0x11020028, "Z SE");
	if (err)
		goto out;
	err = z_prepare_codec_minimal(chip);
	if (err) {
		dev_err(chip->dev, "Z SE: codec setup failed (%d)\n", err);
		goto out;
	}
	err = z_load_firmware(chip);
	if (err)
		goto out;

	err = z_select_output(chip, true);
	if (err) {
		dev_err(chip->dev, "Z SE: output switch failed (%d)\n", err);
		goto out;
	}
	if (z_hw_stage >= 2) {
		chip->z.output = Z_OUTPUT_SPEAKERS;
		chip->z.output_valid = true;
	} else {
		dev_warn(chip->dev,
			 "Z SE: z_hw_stage=%d, output route not applied; PCM 0 prepare will fail\n",
			 z_hw_stage);
	}
	vol_err = z_set_volume(chip, chip->z.volume);
	if (vol_err)
		dev_warn(chip->dev, "Z SE: master volume default not applied (%d)\n",
			 vol_err);
	WRITE_ONCE(chip->dsp_done, 1);
	WRITE_ONCE(chip->suspended, false);
	dev_info(chip->dev, "Z SE: PCM 0 path ready (stage %d)\n", z_hw_stage);
out:
	mutex_unlock(&chip->z.mutex);
	return err;
}

int z_master_controls_add(struct creative_chip *chip)
{
	int err;

	err = snd_ctl_add(chip->card,
			  snd_ctl_new1(&z_master_volume, chip));
	if (err < 0)
		return err;
	return snd_ctl_add(chip->card,
			   snd_ctl_new1(&z_master_switch, chip));
}

int z_shutdown(struct creative_chip *chip)
{
	unsigned int i;
	int err = 0;

	if (chip->card) {
		for (i = 0; i < chip->npcms; i++)
			snd_pcm_suspend_all(chip->pcms[i]);
	}
	mutex_lock(&chip->z.mutex);
	WRITE_ONCE(chip->dsp_done, 0);
	chip->z.output_valid = false;
	chip->z.codec_valid = false;
	creative_irq_hands_off(chip);
	if (chip->corb_buf)
		creative_corb_free(chip);
	err = z_hold_reset(chip);
	pci_clear_master(chip->pci);
	dev_info(chip->dev, "Z SE: shutdown, bus mastering disabled%s\n",
		 err ? " (controller reset timed out)" : "");
	mutex_unlock(&chip->z.mutex);
	return err;
}
