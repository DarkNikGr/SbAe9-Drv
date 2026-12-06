// SPDX-License-Identifier: GPL-2.0-or-later
// AE-family start-up-tail resend helper (AE-9 and AE-7). Included by
// creative_seq.c.
void ae_tail_resend(struct creative_chip *chip, struct ae_tail *t)
{
	unsigned int k, ok = 0;

	if (t->nretry) {
		for (k = 0; k < t->nretry; k++)
			if (creative_dsp_scp_send(chip, t->retry[k].hdr, &t->retry[k].val, 1) == 0)
				ok++;
		dev_info(chip->dev, "fw_split: resent %u failed tail SCP msgs, %u went through\n",
			 t->nretry, ok);
	}
	kfree(t->retry);
	t->retry = NULL;
}

