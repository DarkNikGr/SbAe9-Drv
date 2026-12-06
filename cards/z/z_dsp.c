// SPDX-License-Identifier: GPL-2.0-or-later
// Z-family firmware policy. Included by cards/common/dsp.c for its FLS engine.
//
// The ZxR runs the linux-firmware ctefx.bin image, reset, transfer 8 words
// at 48 kHz and run the DSP, then wait for the 0x40004 ready marker (the
// same path the in-tree ca0132 driver uses). The former Windows-firmware
// experiment (ctHda.sys image + 432-byte overlay + MASTERCONTROL 0x0c
// handshake) was opt-in and has been removed: it added no capability over
// ctefx.bin and needed non-redistributable files.

#define Z_FIRMWARE_DEFAULT	"ctefx.bin"
#define Z_DSP_READY_DEFAULT	0x40004

MODULE_FIRMWARE(Z_FIRMWARE_DEFAULT);

static const char *z_fw_name(struct creative_chip *chip)
{
	const struct z_card_desc *d = z_card(chip);

	return d && d->firmware_name ? d->firmware_name : Z_FIRMWARE_DEFAULT;
}

static u32 z_fw_ready(struct creative_chip *chip)
{
	const struct z_card_desc *d = z_card(chip);

	return d && d->dsp_ready_addr ? d->dsp_ready_addr : Z_DSP_READY_DEFAULT;
}

static const char *z_fw_tag(struct creative_chip *chip)
{
	const struct z_card_desc *d = z_card(chip);

	if (d && d->id == Z_CARD_ZXR)
		return "ZxR";
	if (d && d->id == Z_CARD_ZSE)
		return "Z SE";
	return "Z-family";
}

/*
 * Start the image: reset, clear the ready marker, transfer the FLS image
 * with the shared engine, then run the DSP.
 */
static int z_dsp_start(struct creative_chip *chip,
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
	err = creative_dsp_chipio_write(chip, z_fw_ready(chip), 0);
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
static int z_dsp_wait_ready(struct creative_chip *chip, u32 *marker)
{
	int read_err;

	*marker = 0;
	return read_poll_timeout(creative_dsp_chipio_read, read_err,
				 !read_err && *marker == 1, 20000, 2000000,
				 false, chip, z_fw_ready(chip), marker);
}

/* ctefx.bin plus the 0x40004 ready marker. */
static int z_dsp_load(struct creative_chip *chip)
{
	const struct firmware *fw;
	u32 marker = 0;
	int err;

	err = request_firmware_direct(&fw, z_fw_name(chip), chip->dev);
	if (err)
		return dev_err_probe(chip->dev, err, "%s: %s unavailable\n",
				     z_fw_tag(chip),
				     z_fw_name(chip));
	err = fls_image_check(chip, fw, z_fw_name(chip));
	if (err)
		goto release;

	err = z_dsp_start(chip, fw);
	if (err)
		goto release;
	err = z_dsp_wait_ready(chip, &marker);
	if (!err)
		dev_info(chip->dev, "%s: DSP ready (%s, 0x%x = 1)\n",
			 z_fw_tag(chip), z_fw_name(chip), z_fw_ready(chip));
release:
	release_firmware(fw);
	if (err)
		dev_err(chip->dev, "%s: DSP initialisation failed (%d, marker %#x)\n",
			z_fw_tag(chip),
			err, marker);
	return err;
}

int z_load_firmware(struct creative_chip *chip)
{
	return z_dsp_load(chip);
}
