// SPDX-License-Identifier: GPL-2.0-or-later
// ZxR stereo playback, ACM microphone capture and What U Hear.

#include <linux/interrupt.h>
#include <linux/sizes.h>

#define ZXR_PLAYBACK_NID	0x02
#define ZXR_CAPTURE_NID		0x07

/* CTHDA descriptors must not span a 4 KiB boundary. */
#define ZXR_PERIOD_BYTES	SZ_4K

static const struct snd_pcm_hardware zxr_pcm_hardware = {
	.info = SNDRV_PCM_INFO_MMAP | SNDRV_PCM_INFO_MMAP_VALID |
		SNDRV_PCM_INFO_INTERLEAVED,
	.formats = SNDRV_PCM_FMTBIT_S16_LE | SNDRV_PCM_FMTBIT_S32_LE,
	.subformats = SNDRV_PCM_SUBFMTBIT_MSBITS_24,
	/* Rates common to the ACM DAC and ADC; open adds their own rates. */
	.rates = SNDRV_PCM_RATE_44100 | SNDRV_PCM_RATE_48000 |
		 SNDRV_PCM_RATE_88200 | SNDRV_PCM_RATE_96000,
	.rate_min = 44100,
	.rate_max = 96000,
	.channels_min = 2,
	.channels_max = 2,
	.buffer_bytes_max = CREATIVE_PCM_BDL_MAX * ZXR_PERIOD_BYTES,
	.period_bytes_min = ZXR_PERIOD_BYTES,
	.period_bytes_max = ZXR_PERIOD_BYTES,
	.periods_min = 2,
	.periods_max = CREATIVE_PCM_BDL_MAX,
};

enum zxr_pcm_path {
	ZXR_PCM_PLAYBACK,
	ZXR_PCM_MIC,
	ZXR_PCM_WUH,
};

static enum zxr_pcm_path zxr_pcm_path(struct snd_pcm_substream *substream)
{
	if (substream->stream == SNDRV_PCM_STREAM_PLAYBACK)
		return ZXR_PCM_PLAYBACK;
	return substream->pcm->device == AE9_XCAP_WUH + 1 ?
	       ZXR_PCM_WUH : ZXR_PCM_MIC;
}

static unsigned int zxr_pcm_base(struct creative_chip *chip,
				 enum zxr_pcm_path path)
{
	if (path == ZXR_PCM_WUH)
		return ae9_xcaps[AE9_XCAP_WUH].base;
	return path == ZXR_PCM_MIC ? CREATIVE_CAP_STREAM_BASE :
	       chip->playback_stream_base;
}

static u16 *zxr_pcm_configured(struct creative_chip *chip,
			       enum zxr_pcm_path path)
{
	if (path == ZXR_PCM_WUH)
		return &chip->zxr_wuh_format;
	return path == ZXR_PCM_MIC ? &chip->cap_format : &chip->pb_format;
}

static int zxr_pcm_ready(struct creative_chip *chip)
{
	if (creative_ae9_dead(chip) || READ_ONCE(chip->unloading))
		return -ENODEV;
	if (READ_ONCE(chip->suspended) || !READ_ONCE(chip->dsp_done))
		return -EBUSY;
	return 0;
}

static int zxr_pcm_open(struct snd_pcm_substream *substream)
{
	struct creative_chip *chip = snd_pcm_substream_chip(substream);
	struct snd_pcm_runtime *runtime = substream->runtime;
	struct snd_pcm_hardware *hw = &runtime->hw;
	enum zxr_pcm_path path = zxr_pcm_path(substream);
	int err;

	err = zxr_pcm_ready(chip);
	if (err)
		return err;
	*hw = zxr_pcm_hardware;
	if (path != ZXR_PCM_PLAYBACK) {
		hw->periods_max = CREATIVE_CAP_BDL_MAX;
		hw->buffer_bytes_max = CREATIVE_CAP_BDL_MAX * ZXR_PERIOD_BYTES;
	}
	switch (path) {
	case ZXR_PCM_PLAYBACK: /* DAC 0x02: PCM capability 0x000a05e0 */
		hw->rates |= SNDRV_PCM_RATE_192000;
		hw->rate_max = 192000;
		break;
	case ZXR_PCM_MIC: /* ADC 0x07: PCM capability 0x000a01e4 */
		hw->rates |= SNDRV_PCM_RATE_16000;
		hw->rate_min = 16000;
		break;
	case ZXR_PCM_WUH:
		hw->formats = SNDRV_PCM_FMTBIT_S32_LE;
		hw->rates = SNDRV_PCM_RATE_48000;
		hw->rate_min = 48000;
		hw->rate_max = 48000;
		break;
	}
	err = snd_pcm_hw_constraint_msbits(runtime, 0, 32, 24);
	if (err)
		return err;
	err = snd_pcm_hw_constraint_integer(runtime, SNDRV_PCM_HW_PARAM_PERIODS);
	if (err)
		return err;
	if (path == ZXR_PCM_WUH) {
		WRITE_ONCE(chip->xcap[AE9_XCAP_WUH].substream, substream);
	} else if (path == ZXR_PCM_MIC) {
		mutex_lock(&chip->zxr_mutex);
		WRITE_ONCE(chip->capture_substream, substream);
		mutex_unlock(&chip->zxr_mutex);
	} else {
		WRITE_ONCE(chip->playback_substream, substream);
	}
	return 0;
}

static int zxr_pcm_close(struct snd_pcm_substream *substream)
{
	struct creative_chip *chip = snd_pcm_substream_chip(substream);
	enum zxr_pcm_path path = zxr_pcm_path(substream);

	if (path == ZXR_PCM_WUH) {
		WRITE_ONCE(chip->xcap[AE9_XCAP_WUH].substream, NULL);
		/* Wait for an IRQ that still holds the previous substream. */
		if (chip->zxr_irq_registered)
			synchronize_irq(chip->pci->irq);
	} else if (path == ZXR_PCM_MIC) {
		mutex_lock(&chip->zxr_mutex);
		WRITE_ONCE(chip->capture_substream, NULL);
		mutex_unlock(&chip->zxr_mutex);
	} else {
		WRITE_ONCE(chip->playback_substream, NULL);
	}
	return 0;
}

static int zxr_converter(struct creative_chip *chip, enum zxr_pcm_path path,
			 u16 verb, u16 value)
{
	u8 nid = path == ZXR_PCM_MIC ? ZXR_CAPTURE_NID : ZXR_PLAYBACK_NID;
	u32 reply;
	int err;

	if (path == ZXR_PCM_WUH)
		nid = ZXR_WUH_ADC;
	err = creative_ae9_corb_send_verb_sync(chip,
			creative_ae9_verb(1, nid, verb, value), &reply);
	return err ?: (reply == U32_MAX ? -EIO : 0);
}

static int zxr_pcm_fence(struct creative_chip *chip, unsigned int base)
{
	if (!chip->pci->is_busmaster || READ_ONCE(chip->card_gone) ||
	    ae9_sd_wait_stopped(chip, base, "ZxR PCM"))
		return 0;
	pci_clear_master(chip->pci);
	WRITE_ONCE(chip->card_hung, true);
	dev_err(chip->dev, "ZxR: SD %#x did not stop; bus mastering disabled\n",
		base);
	return -EIO;
}

static void zxr_pcm_free_bdl(struct creative_chip *chip, enum zxr_pcm_path path)
{
	if (path == ZXR_PCM_WUH) {
		creative_ae9_xcap_bdl_free(chip, AE9_XCAP_WUH);
	} else if (path == ZXR_PCM_MIC) {
		creative_ae9_cap_bdl_free(chip);
	} else if (chip->playback_bdl_raw) {
		dma_free_coherent(chip->dev, chip->playback_bdl_size,
				  chip->playback_bdl_raw, chip->playback_bdl_dma);
		chip->playback_bdl_raw = NULL;
		chip->playback_bdl = NULL;
	}
}

static __le32 *zxr_pcm_bdl(struct creative_chip *chip, enum zxr_pcm_path path,
			    dma_addr_t *dma)
{
	if (path == ZXR_PCM_WUH) {
		*dma = ALIGN(chip->xcap[AE9_XCAP_WUH].bdl_dma, 128);
		return chip->xcap[AE9_XCAP_WUH].bdl;
	}
	if (path == ZXR_PCM_MIC) {
		*dma = ALIGN(chip->cap_bdl_dma, 128);
		return chip->cap_bdl;
	}
	*dma = chip->playback_bdl_dma;
	return chip->playback_bdl;
}

static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
			     struct snd_pcm_hw_params *params)
{
	struct creative_chip *chip = snd_pcm_substream_chip(substream);
	struct snd_pcm_runtime *runtime = substream->runtime;
	enum zxr_pcm_path path = zxr_pcm_path(substream);
	unsigned int base = zxr_pcm_base(chip, path);
	int err;

	mutex_lock(&chip->zxr_mutex);
	err = zxr_pcm_ready(chip);
	err = err ?: zxr_pcm_fence(chip, base);
	if (err)
		goto out;
	if (path == ZXR_PCM_WUH)
		err = creative_ae9_xcap_hw_params(substream, params);
	else if (path == ZXR_PCM_MIC)
		err = creative_ae9_cap_hw_params(substream, params);
	else
		err = creative_ae9_pcm_hw_params(substream, params);
	if (!err && (!IS_ALIGNED(runtime->dma_addr, ZXR_PERIOD_BYTES) ||
		     runtime->dma_buffer_p->bytes <
		     ae9_dma_size(chip, params_buffer_bytes(params)))) {
		zxr_pcm_free_bdl(chip, path);
		snd_pcm_lib_free_pages(substream);
		err = -ENOMEM;
	}
out:
	mutex_unlock(&chip->zxr_mutex);
	return err;
}

static int zxr_pcm_hw_free(struct snd_pcm_substream *substream)
{
	struct creative_chip *chip = snd_pcm_substream_chip(substream);
	enum zxr_pcm_path path = zxr_pcm_path(substream);
	unsigned int base = zxr_pcm_base(chip, path);
	u16 *configured = zxr_pcm_configured(chip, path);
	dma_addr_t bdl_dma;
	int err = 0;

	mutex_lock(&chip->zxr_mutex);
	if (zxr_pcm_bdl(chip, path, &bdl_dma)) {
		err = zxr_pcm_fence(chip, base);
		if (!err && !zxr_pcm_ready(chip) &&
		    (path != ZXR_PCM_MIC || !chip->zxr_mic_needs_setup))
			err = zxr_converter(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0);
		zxr_pcm_free_bdl(chip, path);
	}
	WRITE_ONCE(*configured, 0);
	snd_pcm_lib_free_pages(substream);
	mutex_unlock(&chip->zxr_mutex);
	return err;
}

static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
{
	struct creative_chip *chip = snd_pcm_substream_chip(substream);
	struct snd_pcm_runtime *runtime = substream->runtime;
	enum zxr_pcm_path path = zxr_pcm_path(substream);
	unsigned int base = zxr_pcm_base(chip, path);
	unsigned int tag = path == ZXR_PCM_MIC ? ZXR_CAPTURE_TAG :
			   chip->playback_stream_tag;
	unsigned int max_periods = path == ZXR_PCM_PLAYBACK ?
				   CREATIVE_PCM_BDL_MAX : CREATIVE_CAP_BDL_MAX;
	unsigned int bytes = snd_pcm_lib_buffer_bytes(substream);
	u16 *configured = zxr_pcm_configured(chip, path);
	u16 format = creative_ae9_stream_format(runtime->channels,
			runtime->format == SNDRV_PCM_FORMAT_S16_LE ? 16 : 24,
			runtime->rate);
	dma_addr_t bdl_dma;
	__le32 *bdl;
	unsigned int i;
	int err;

	mutex_lock(&chip->zxr_mutex);
	WRITE_ONCE(*configured, 0);
	err = zxr_pcm_ready(chip);
	err = err ?: zxr_pcm_fence(chip, base);
	if (err)
		goto out;

	bdl = zxr_pcm_bdl(chip, path, &bdl_dma);
	if (!bdl || runtime->periods < 2 || runtime->periods > max_periods ||
	    bytes != ZXR_PERIOD_BYTES * runtime->periods ||
	    snd_pcm_lib_period_bytes(substream) != ZXR_PERIOD_BYTES) {
		err = -EINVAL;
		goto out;
	}

	if (path == ZXR_PCM_WUH)
		tag = ae9_xcaps[AE9_XCAP_WUH].tag;
	if (path == ZXR_PCM_MIC) {
		err = creative_zxr_recover_capture(chip);
		if (err)
			goto out;
	}
	creative_ae9_stream_reset(chip, base);
	for (i = 0; i < runtime->periods; i++) {
		dma_addr_t addr = runtime->dma_addr + i * ZXR_PERIOD_BYTES;

		*bdl++ = cpu_to_le32(lower_32_bits(addr));
		*bdl++ = cpu_to_le32(upper_32_bits(addr));
		*bdl++ = cpu_to_le32(ZXR_PERIOD_BYTES);
		*bdl++ = cpu_to_le32(1);
	}
	/* Publish the BDL before handing its address to the controller. */
	wmb();
	creative_hda_writel(chip, base + AZX_REG_SD_CTL, tag << 20);
	creative_hda_writeb(chip, base + AZX_REG_SD_STS, SD_INT_MASK);
	creative_hda_writel(chip, base + AZX_REG_SD_CBL, bytes);
	creative_hda_writew(chip, base + AZX_REG_SD_LVI, runtime->periods - 1);
	creative_hda_writew(chip, base + AZX_REG_SD_FORMAT, format);
	creative_hda_writel(chip, base + AZX_REG_SD_BDLPL, lower_32_bits(bdl_dma));
	creative_hda_writel(chip, base + AZX_REG_SD_BDLPU, upper_32_bits(bdl_dma));
	if (path == ZXR_PCM_WUH)
		err = creative_zxr_prepare_wuh(chip);
	err = err ?: zxr_converter(chip, path, AC_VERB_SET_STREAM_FORMAT, format);
	err = err ?: zxr_converter(chip, path, AC_VERB_SET_CHANNEL_STREAMID,
				    tag << 4);
	if (!err && path == ZXR_PCM_MIC) {
		err = creative_zxr_prepare_capture(chip, tag << 4);
		if (err && zxr_converter(chip, path,
					 AC_VERB_SET_CHANNEL_STREAMID, 0))
			dev_warn_ratelimited(chip->dev,
					     "ZxR: capture ADC detach failed\n");
	}
	if (err && path == ZXR_PCM_WUH &&
	    zxr_converter(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0))
		dev_warn_ratelimited(chip->dev, "ZxR: What U Hear ADC detach failed\n");
	if (!err)
		WRITE_ONCE(*configured, format);
out:
	mutex_unlock(&chip->zxr_mutex);
	return err;
}

static int zxr_pcm_trigger(struct snd_pcm_substream *substream, int cmd)
{
	struct creative_chip *chip = snd_pcm_substream_chip(substream);
	enum zxr_pcm_path path = zxr_pcm_path(substream);
	unsigned int base = zxr_pcm_base(chip, path);
	u16 *configured = zxr_pcm_configured(chip, path);
	unsigned long flags;
	int err;

	switch (cmd) {
	case SNDRV_PCM_TRIGGER_START:
		err = zxr_pcm_ready(chip);
		if (err)
			return err;
		if (!READ_ONCE(*configured))
			return path == ZXR_PCM_PLAYBACK ? -EIO : -EPIPE;
		if (path == ZXR_PCM_MIC) {
			spin_lock_irqsave(&chip->zxr_start_lock, flags);
			if (chip->zxr_infx_valid)
				creative_ae9_stream_start(chip, base);
			else
				err = -EPIPE;
			spin_unlock_irqrestore(&chip->zxr_start_lock, flags);
			return err;
		}
		creative_ae9_stream_start(chip, base);
		return 0;
	case SNDRV_PCM_TRIGGER_STOP:
	case SNDRV_PCM_TRIGGER_SUSPEND:
		if (!READ_ONCE(chip->suspended) && !READ_ONCE(chip->card_gone))
			creative_ae9_stream_stop(chip, base);
		return 0;
	default:
		return -EINVAL;
	}
}

static snd_pcm_uframes_t zxr_pcm_pointer(struct snd_pcm_substream *substream)
{
	struct creative_chip *chip = snd_pcm_substream_chip(substream);
	unsigned int base = zxr_pcm_base(chip, zxr_pcm_path(substream));
	unsigned int pos;

	if (creative_ae9_dead(chip))
		return SNDRV_PCM_POS_XRUN;
	pos = creative_hda_readl(chip, base + AZX_REG_SD_LPIB);
	if (pos >= snd_pcm_lib_buffer_bytes(substream))
		return 0;
	return bytes_to_frames(substream->runtime, pos);
}

static const struct snd_pcm_ops zxr_pcm_ops = {
	.open = zxr_pcm_open,
	.close = zxr_pcm_close,
	.hw_params = zxr_pcm_hw_params,
	.hw_free = zxr_pcm_hw_free,
	.prepare = zxr_pcm_prepare,
	.trigger = zxr_pcm_trigger,
	.pointer = zxr_pcm_pointer,
};

static void zxr_wuh_pcm_free(struct snd_pcm *pcm)
{
	struct creative_chip *chip = pcm->private_data;

	WRITE_ONCE(chip->zxr_wuh_pcm, NULL);
	creative_ae9_xcap_pcm_free(pcm);
}

static void zxr_wuh_pcm_init(struct creative_chip *chip)
{
	size_t buffer = ae9_dma_size(chip, CREATIVE_CAP_BDL_MAX * ZXR_PERIOD_BYTES);
	struct snd_pcm *pcm;
	int err;

	/* The first output descriptor follows all HDA input descriptors. */
	if (chip->playback_stream_base <= ae9_xcaps[AE9_XCAP_WUH].base) {
		dev_warn(chip->dev, "ZxR: no input descriptor for What U Hear\n");
		return;
	}
	err = snd_pcm_new(chip->card, "ZxR What U Hear", AE9_XCAP_WUH + 1, 0, 1, &pcm);
	if (err) {
		dev_warn(chip->dev, "ZxR: What U Hear PCM unavailable (%d)\n", err);
		return;
	}
	strscpy(pcm->name, "ZxR What U Hear", sizeof(pcm->name));
	pcm->private_data = chip;
	pcm->private_free = zxr_wuh_pcm_free;
	ae9_pcm_track(chip, pcm);
	snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_CAPTURE, &zxr_pcm_ops);
	snd_pcm_lib_preallocate_pages_for_all(pcm, SNDRV_DMA_TYPE_DEV, chip->dev,
					     buffer, buffer);
	WRITE_ONCE(chip->zxr_wuh_pcm, pcm);
	dev_info(chip->dev, "ZxR: PCM 2 is What U Hear (48 kHz stereo)\n");
}

int creative_zxr_pcm_init(struct creative_chip *chip)
{
	size_t buffer = ae9_dma_size(chip, CREATIVE_PCM_BDL_MAX * ZXR_PERIOD_BYTES);
	struct snd_pcm *pcm;
	int err;

	err = snd_pcm_new(chip->card, "ZxR ACM", 0, 1, 1, &pcm);
	if (err)
		return err;
	strscpy(pcm->name, "ZxR ACM", sizeof(pcm->name));
	pcm->private_data = chip;
	pcm->private_free = creative_ae9_pcm_free;
	ae9_pcm_track(chip, pcm);
	snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_PLAYBACK, &zxr_pcm_ops);
	snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_CAPTURE, &zxr_pcm_ops);
	snd_pcm_lib_preallocate_pages_for_all(pcm, SNDRV_DMA_TYPE_DEV, chip->dev,
					     buffer, buffer);
	chip->pcm = pcm;
	zxr_wuh_pcm_init(chip);
	return 0;
}
