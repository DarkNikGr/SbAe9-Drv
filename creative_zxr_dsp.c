// SPDX-License-Identifier: GPL-2.0-or-later
// ZxR firmware policy. Included by creative_ae9_dsp.c for its FLS engine.

#define ZXR_FIRMWARE		"ctefx.bin"
#define ZXR_DSP_READY_ADDR	0x40004

MODULE_FIRMWARE(ZXR_FIRMWARE);

int creative_zxr_load_firmware(struct creative_chip *chip)
{
	const struct firmware *fw;
	u32 marker = 0;
	int err, read_err;

	err = request_firmware_direct(&fw, ZXR_FIRMWARE, chip->dev);
	if (err)
		return dev_err_probe(chip->dev, err, "ZxR: %s unavailable\n",
				     ZXR_FIRMWARE);
	err = fls_image_check(chip, fw, ZXR_FIRMWARE);
	if (err)
		goto release;

	/* Linux ca0132: reset, transfer 8 words at 48 kHz, run the DSP.
	 * Require a fresh ready marker instead of the AE-series handshake.
	 */
	err = dspio_send(chip, VENDOR_DSPIO_DSP_INIT, 0);
	if (err) {
		if (err > 0)
			err = -EIO;
		goto release;
	}
	/* Partial commands and announcements belonged to the previous firmware. */
	chip->scp_rest_n = 0;
	chip->scp_unsol_done = atomic_read(&chip->scp_unsol);
	creative_dsp_chipio_addr_invalidate();
	err = creative_dsp_chipio_write(chip, ZXR_DSP_READY_ADDR, 0);
	if (err)
		goto release;
	err = creative_dsp_prepare(chip);
	if (err)
		goto release;
	err = dspxfr_image(chip, (const struct ae9_dsp_image_seg *)fw->data,
			   48000, DMA_TRANSFER_FRAME_SIZE_NWORDS);
	if (err)
		goto release;
	if (READ_ONCE(chip->card_hung)) {
		err = -EIO;
		goto release;
	}
	err = dsp_set_run_state(chip);
	if (err)
		goto release;
	err = read_poll_timeout(creative_dsp_chipio_read, read_err,
				!read_err && marker == 1, 20000, 2000000, false,
				chip, ZXR_DSP_READY_ADDR, &marker);
	if (!err)
		dev_info(chip->dev, "ZxR: DSP ready (%s, 0x40004 = 1)\n",
			 ZXR_FIRMWARE);
release:
	release_firmware(fw);
	if (err)
		dev_err(chip->dev, "ZxR: DSP initialisation failed (%d, marker %#x)\n",
			err, marker);
	return err;
}
