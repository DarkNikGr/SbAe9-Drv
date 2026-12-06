// SPDX-License-Identifier: GPL-2.0-or-later
// ZxR firmware policy. Included by creative_dsp.c for its FLS engine.
//
// The ZxR runs the linux-firmware ctefx.bin image, reset, transfer 8 words
// at 48 kHz and run the DSP, then wait for the 0x40004 ready marker (the
// same path the in-tree ca0132 driver uses). The former Windows-firmware
// experiment (ctHda.sys image + 432-byte overlay + MASTERCONTROL 0x0c
// handshake) was opt-in and has been removed: it added no capability over
// ctefx.bin and needed non-redistributable files.

#define ZXR_FIRMWARE		"ctefx.bin"
#define ZXR_DSP_READY_ADDR	0x40004

MODULE_FIRMWARE(ZXR_FIRMWARE);

/*
 * Start the image: reset, clear the ready marker, transfer the FLS image
 * with the shared engine, then run the DSP.
 */
static int zxr_dsp_start_main(struct creative_chip *chip,
			      const struct firmware *fw)
{
	int err;

	err = dspio_send(chip, VENDOR_DSPIO_DSP_INIT, 0);
	if (err) {
		if (err > 0)
			err = -EIO;
		return err;
	}
	/* Partial commands and announcements belonged to the previous firmware. */
	chip->scp_rest_n = 0;
	chip->scp_unsol_done = atomic_read(&chip->scp_unsol);
	creative_dsp_chipio_addr_invalidate();
	err = creative_dsp_chipio_write(chip, ZXR_DSP_READY_ADDR, 0);
	if (err)
		return err;
	err = creative_dsp_prepare(chip);
	if (err)
		return err;
	err = dspxfr_image(chip, (const struct creative_dsp_image_seg *)fw->data,
			   48000, DMA_TRANSFER_FRAME_SIZE_NWORDS);
	if (err)
		return err;
	if (READ_ONCE(chip->card_hung))
		return -EIO;
	return dsp_set_run_state(chip);
}

/* Poll 0x40004 == 1, the marker the current ZxR path also waits for. */
static int zxr_dsp_wait_ready(struct creative_chip *chip, u32 *marker)
{
	int read_err;

	*marker = 0;
	return read_poll_timeout(creative_dsp_chipio_read, read_err,
				 !read_err && *marker == 1, 20000, 2000000,
				 false, chip, ZXR_DSP_READY_ADDR, marker);
}

/* ctefx.bin plus the 0x40004 ready marker. */
static int zxr_dsp_load_default(struct creative_chip *chip)
{
	const struct firmware *fw;
	u32 marker = 0;
	int err;

	err = request_firmware_direct(&fw, ZXR_FIRMWARE, chip->dev);
	if (err)
		return dev_err_probe(chip->dev, err, "ZxR: %s unavailable\n",
				     ZXR_FIRMWARE);
	err = fls_image_check(chip, fw, ZXR_FIRMWARE);
	if (err)
		goto release;

	err = zxr_dsp_start_main(chip, fw);
	if (err)
		goto release;
	err = zxr_dsp_wait_ready(chip, &marker);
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

int creative_zxr_load_firmware(struct creative_chip *chip)
{
	return zxr_dsp_load_default(chip);
}
