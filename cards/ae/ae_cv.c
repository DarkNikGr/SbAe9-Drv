// SPDX-License-Identifier: GPL-2.0-or-later
// AE-family Voice Clarity / Voice Morphing (AE-9 and AE-7). Included at the
// end of creative_dsp.c in the unity build.
static u32 cv_float(int v)	/* small integer -> IEEE float bits */
{
	u32 sign = v < 0 ? 0x80000000 : 0, m = v < 0 ? -v : v, e = 0;

	if (!m)
		return 0;
	while (m >= 2 << e)
		e++;
	return sign | ((127 + e) << 23) | ((m << (23 - e)) & 0x7fffff);
}

/* The mic connections: Voice Clarity runs them at 16 kHz with module
 * 0x80 req 0 at 1.0; off puts them back at 96 kHz (Windows sends just
 * that, nothing to 0x80 or the DSP's mic streams). Caller holds
 * replay_mutex. */
/* Voice Clarity's DSP messages, paced as Windows sends them (2-3 ms
 * apart, capture 4 s8): sent back to back, a voice change (9 values) plus
 * the route-in filled the DSP's command queue (cv-morph, 2026-11-09:
 * "queue full ... kicking the DSP" on 3 of 6 voices). */
static int cv_set(struct creative_chip *chip, int mid, int req, u32 val)
{
	int ret = dspio_set_uint_param(chip, mid, req, val);

	usleep_range(2000, 3000);
	return ret;
}

/*
 * The mic 1 mode (Windows' LineMic1Config apply, CtxHda FUN_00026f44):
 * 0x80/0x00 = 1.0 "mono mic into the voice processor" with the mic
 * connections at 16 kHz, 3.0 "mono mic, no voice processor" at 96 kHz (the
 * boot value). Voice Clarity off used to leave 1.0 with 96 kHz connections:
 * the hardware mic monitor then sounded crunchy (2026-11-09 uv1i A2).
 */
static void cv_conns(struct creative_chip *chip, bool on)
{
	chipio_set_conn_rate(chip, MEM_CONNID_MICIN1, on ? SR_16_000 : SR_96_000);
	chipio_set_conn_rate(chip, MEM_CONNID_MICOUT1, on ? SR_16_000 : SR_96_000);
	cv_set(chip, 0x80, 0x00, on ? FLOAT_ONE : 0x40400000 /* 3.0 */);
}

/* Recording start/stop with Voice Clarity on: the voice processor in
 * (module 0x80 req 5 = 1.0, VIP source 1) or out. Windows does this per
 * recording and never touches the DSP's mic streams 3/4 (switching those
 * on scrambled the 8051 router: tinny DSP mode, 2026-11-05 21:14).
 * Windows' timing: in ~0.1 s after the stream is set up, before the ADC
 * is bound; out ~30 ms after it is unbound; ~2-3 ms between messages. */
void ae_cv_route(struct creative_chip *chip, bool on)
{
	if (!chip->dsp_done)
		return;
	mutex_lock(&chip->replay_mutex);
	u32 st = 0;

	if (on) {
		cv_conns(chip, true);
		if (cv_set(chip, 0x80, 0x05, FLOAT_ONE) < 0)
			dev_warn(chip->dev, "Voice Clarity: the DSP didn't take the voice processor switch; this recording may be the plain mic\n");
		scp_get_u32(chip, MASTERCONTROL, 0x3d, &st);	/* Windows' status read */
		chipio_set_control_param(chip, CONTROL_PARAM_VIP_SOURCE, 1);
		/* the DSP now sets the voice processor up and takes no
		 * messages for a while: hold the next one (dspio_scp) */
		if (CREATIVE_VC_QUIET_MS)
			chip->scp_quiet_until = jiffies + msecs_to_jiffies(CREATIVE_VC_QUIET_MS);
	} else {
		/* Windows' recording stop (cap4 s8): VIP 0, 0x80/05 0, the
		 * status read, then the mic connections set to 16 kHz again and
		 * 0x80/00 back to 1.0. Without the last two a second route-in
		 * recorded the plain mic on the left and noise on the right
		 * (cv-order 2026-11-08, takes 5/6) */
		chipio_set_control_param(chip, CONTROL_PARAM_VIP_SOURCE, 0);
		cv_set(chip, 0x80, 0x05, FLOAT_ZERO);
		scp_get_u32(chip, MASTERCONTROL, 0x3d, &st);
		/* then the mic mode as it stands now (Windows' route-out,
		 * FUN_00016704: the source's config with the current master
		 * state): Voice Clarity still on = 16 kHz + 1.0 (a recording
		 * stop), off = 96 kHz + 3.0, here while the ADC is unbound.
		 * Setting 96 kHz only after the rebind left a running
		 * recording on the 16 kHz path (Kaiba, 0.12.3, 2026-11-09) */
		cv_conns(chip, CREATIVE_CV_WANT(chip));
	}
	creative_dsp_chipio_addr_invalidate();
	mutex_unlock(&chip->replay_mutex);
	chip->cv.route_on = on;
	dev_info(chip->dev, "Voice Clarity: voice processor %s the recording (0x80/0x3d = 0x%x)\n",
		 on ? "in" : "out of", st);
	/* Windows binds the ADC 51-66 ms after the route-in (FUN_00016704's
	 * 50 ms wait; 18 route-ins at a recording start, 4 captures): the callers
	 * bind right after this */
	if (on)
		msleep(60);
}

/* Teardown (sleep, reboot, unload): the voice processor out of the mic
 * path, ~30 ms after the ADC unbind as at a recording stop, and the mic
 * connections back to 96 kHz (Voice Clarity off), so nothing of it is
 * left in the DSP or the router for the next start. */
void ae_cv_down(struct creative_chip *chip)
{
	bool conns = CREATIVE_CV_WANT(chip) || chip->cv.route_on;

	if (!chip->dsp_done)
		return;
	if (chip->cv.route_on) {
		msleep(30);
		ae_cv_route(chip, false);
	}
	if (conns) {
		mutex_lock(&chip->replay_mutex);
		cv_conns(chip, false);
		creative_dsp_chipio_addr_invalidate();
		mutex_unlock(&chip->replay_mutex);
	}
}

/* Send the whole Voice Clarity state, in Windows' order: the master
 * (module 0x95 req 4 and module 0x47 req 0), Voice Morphing, each effect
 * (off unless the master is on), Mic EQ, then the mic connections. */
void ae_cv_apply(struct creative_chip *chip)
{
	struct ae_cv *cv = &chip->cv;
	bool routed_in = false;
	unsigned int i;

	if (!chip->dsp_done)
		return;
	CREATIVE_CALL(chip, fx_lock, chip, true);	/* a board's lock before replay_mutex */
	mutex_lock(&chip->replay_mutex);
	/* Windows' order for every change (cap4 s8): Voice Morphing, Noise
	 * Reduction + 0x47/0x00, Echo Cancellation, Smart Volume, Mic EQ */
	/* the multi-value presets only when they change: resending all 17
	 * at every switch filled the DSP's command queue (cv-talk take 3,
	 * 2026-11-08); Windows sends them only on a preset change */
	/* a preset that didn't fully go out is sent again next time (-1) */
	if (cv->on && cv->voicefx) {
		if (cv->sent_voicefx != (int)cv->voicefx) {
			int err = 0;

			for (i = 0; i < 9; i++)
				err |= cv_set(chip, CV_MID, CV_VOICEFX_REQ + i,
					      cv_voicefx[cv->voicefx].vals[i]);
			cv->sent_voicefx = err ? -1 : (int)cv->voicefx;
		}
	} else {
		cv->sent_voicefx = cv_set(chip, CV_MID, CV_VOICEFX_REQ,
					  FLOAT_ZERO) ? -1 : 0;
	}
	cv_set(chip, CV_MID, CV_NR_REQ,
			     cv->on && cv->fx[1] ? FLOAT_ONE : FLOAT_ZERO);
	cv_set(chip, 0x47, 0x00,
			     cv->on && cv->fx[1] ? FLOAT_ONE : FLOAT_ZERO);
	cv_set(chip, CV_MID, CV_AEC_REQ,
			     cv->on && cv->fx[0] ? FLOAT_ONE : FLOAT_ZERO);
	cv_set(chip, CV_MID, CV_SVM_REQ,
			     cv->on && cv->fx[2] ? FLOAT_ONE : FLOAT_ZERO);
	cv_set(chip, CV_MID, CV_MICEQ_ON_REQ,
			     cv->on && cv->miceq ? FLOAT_ONE : FLOAT_ZERO);
	if (cv->on && cv->sent_miceq != (int)cv->miceq) {
		int err = 0;

		for (i = 0; i < 8; i++)
			err |= cv_set(chip, CV_MID, CV_MICEQ_REQ + i,
				      cv_float(cv_miceq[cv->miceq].db[i]));
		cv->sent_miceq = err ? -1 : (int)cv->miceq;
	}
	creative_dsp_chipio_addr_invalidate();
	mutex_unlock(&chip->replay_mutex);
	/*
	 * A recording already running: switch the voice processor too, and
	 * set the mic connections after it. Going out, cv_route(false) leaves
	 * them at 16 kHz (Windows' recording stop), so the 96 kHz of "no
	 * effect" must come last, or every later plain recording ran through
	 * 16 kHz connections (unicorn mic report, 2026-11-08). Going in only
	 * on a 48 kHz stream (Windows records 0x31 with it), with the ADC
	 * bound again after the route, as at a recording start.
	 */
	/* not for the AE-7's Line-In recording: ADC 0x08 (cap_adc), no voice
	 * processor, and ADC 0x07 must stay unbound under it */
	if (chip->capture_substream && chip->cap_start_sent && !chip->cap_adc) {
		struct snd_pcm_runtime *rt = chip->capture_substream->runtime;

		bool in = CREATIVE_CV_WANT(chip) && !cv->route_on && rt && rt->rate == 48000;
		bool out = !CREATIVE_CV_WANT(chip) && cv->route_on;

		/* never with the ADC bound: unbind, switch, bind again */
		if (in || out) {
			u32 resp;

			creative_corb_send_verb_sync(chip, 0x10770600, &resp);
			msleep(20);	/* Windows: ~20 ms after the unbind */
			ae_cv_route(chip, in);	/* in: + Windows' 60 ms */
			creative_corb_send_verb_sync(chip, 0x10770600 |
							 (CREATIVE_CAP_STREAM_TAG << 4), &resp);
			routed_in = in;
		}
	}
	/* the route-in has just set the connections and 0x80/0x00 for Voice
	 * Clarity: sending them again would be the DSP message Windows never
	 * sends right after a route-in (dspio_scp would hold it 1 s) */
	if (!routed_in) {
		mutex_lock(&chip->replay_mutex);
		cv_conns(chip, CREATIVE_CV_WANT(chip) || cv->route_on);
		creative_dsp_chipio_addr_invalidate();
		mutex_unlock(&chip->replay_mutex);
	}
	dev_info(chip->dev, "Voice Clarity %s (Acoustic Echo Cancellation %d, Noise Reduction %d, Smart Volume %d; Mic EQ %s; Voice Morphing %s)\n",
		 cv->on ? "on" : "off", cv->fx[0], cv->fx[1], cv->fx[2],
		 cv_miceq[cv->miceq].name, cv_voicefx[cv->voicefx].name);
	CREATIVE_CALL(chip, fx_lock, chip, false);
}

/* private_value: 0 master, 1-3 effects, 4 Voice Morphing, 5 Mic EQ */
static int cv_info(struct snd_kcontrol *kc, struct snd_ctl_elem_info *ui)
{
	if (kc->private_value == 5) {
		static const char *names[ARRAY_SIZE(cv_miceq)];
		unsigned int i;

		for (i = 0; i < ARRAY_SIZE(cv_miceq); i++)
			names[i] = cv_miceq[i].name;
		return snd_ctl_enum_info(ui, 1, ARRAY_SIZE(cv_miceq), names);
	}
	if (kc->private_value == 4) {
		static const char *names[ARRAY_SIZE(cv_voicefx)];
		unsigned int i;

		for (i = 0; i < ARRAY_SIZE(cv_voicefx); i++)
			names[i] = cv_voicefx[i].name;
		return snd_ctl_enum_info(ui, 1, ARRAY_SIZE(cv_voicefx), names);
	}
	return snd_ctl_boolean_mono_info(kc, ui);
}

static int cv_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	unsigned long k = kc->private_value;

	if (k == 4)
		uv->value.enumerated.item[0] = chip->cv.voicefx;
	else if (k == 5)
		uv->value.enumerated.item[0] = chip->cv.miceq;
	else
		uv->value.integer.value[0] = k ? chip->cv.fx[k - 1] : chip->cv.on;
	return 0;
}

static int cv_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	struct ae_cv *cv = &chip->cv;
	unsigned long k = kc->private_value;

	if (creative_dead(chip))
		return -ENODEV;

	if (k == 4 || k == 5) {
		unsigned int v = uv->value.enumerated.item[0];
		unsigned int *p = k == 4 ? &cv->voicefx : &cv->miceq;

		if (v >= (k == 4 ? ARRAY_SIZE(cv_voicefx) : ARRAY_SIZE(cv_miceq)))
			return -EINVAL;
		if (v == *p)
			return 0;
		*p = v;
	} else {
		bool v = !!uv->value.integer.value[0];
		bool *p = k ? &cv->fx[k - 1] : &cv->on;

		if (v == *p)
			return 0;
		*p = v;
	}
	/* effect changes only act with the master on; the master always */
	if (k == 0 || cv->on)
		ae_cv_apply(chip);
	return 1;
}

/*
 * Hardware mic monitoring (Windows' "LineMic1Monitor", CtxHda.sys
 * FUN_0002733c): one DSP message, module 0x80 req 0x0d = 1.0 / 0, sent
 * only with the DSP running; 0 at every boot. Windows re-applies the
 * voice processor route after it when that is in (FUN_000161fc). The DSP
 * mixes the mic into the output with no host round trip (zero delay).
 *
 * Monitor off after use, then SCP 0x37/0x23 = 1.0 (notes 68a-c, card test
 * uv32 2026-11-12, twice): 0x80/0x0d = 0 makes the DSP send 0x37/0x23 = 0,
 * which sets the mic tap's route word (module 0x44, S44+2) to 0 = nobody
 * drains its FIFO; 0x44 then returns before its left-to-right copy and
 * Voice Clarity records left ~20 dB low, right stale, until a DSP reload.
 * 0x23 = 1.0 puts the route back to 1, as a fresh DSP has it; the 0x37
 * mute stays 1.0 (monitor silent). Windows never turns this monitor on, so
 * it has no such message to copy.
 */
void ae_mic_monitor_apply(struct creative_chip *chip)
{
	bool restored;

	if (!chip->dsp_done)
		return;
	/*
	 * The mic reaches the DSP only while ADC 0x07 is bound (2026-11-08:
	 * monitor with playback only was silent, with a recording open it
	 * played). Without a recording, bind it with Windows' record start
	 * block and no DMA; the headphone-profile wait checks running DMA,
	 * so it doesn't hold uploads back. A recording takes it over and
	 * its stop gives it back (creative_cap_hw_free).
	 *
	 * Order: on = bind the mic, let it settle, then mix it in; off = stop
	 * mixing, then release it. Mixing first played the half-started
	 * input for a moment: a split-second crunch at monitor-on
	 * (2026-11-09 uv1i A2).
	 */
	if (chip->cv.monitor && !chip->capture_substream && !chip->cv.mon_bound) {
		creative_capture_seq(chip, true);	/* level block once per DSP load */
		chip->cv.mon_bound = true;
		msleep(50);
	}
	mutex_lock(&chip->replay_mutex);
	dspio_set_uint_param(chip, 0x80, 0x0d,
			     chip->cv.monitor ? FLOAT_ONE : FLOAT_ZERO);
	creative_dsp_chipio_addr_invalidate();
	mutex_unlock(&chip->replay_mutex);
	restored = !chip->cv.monitor && chip->cv.mon_used;
	if (restored) {
		/* after the DSP's own rebuild for 0x0d (it sends 0x37/0x23 = 0);
		 * uv32 sent this seconds later, so give it a moment (uv37: route
		 * read back 1 after every off, 3 cycles) */
		msleep(50);
		mutex_lock(&chip->replay_mutex);
		dspio_set_uint_param(chip, 0x37, 0x23, FLOAT_ONE);	/* route back */
		creative_dsp_chipio_addr_invalidate();
		mutex_unlock(&chip->replay_mutex);
	}
	if (chip->cv.monitor)
		chip->cv.mon_used = true;	/* since this DSP load */
	if (!chip->cv.monitor && chip->cv.mon_bound && !chip->capture_substream) {
		creative_capture_seq(chip, false);
		chip->cv.mon_bound = false;
	}
	dev_info(chip->dev, "Mic Monitor %s%s%s\n", chip->cv.monitor ? "on" : "off",
		 chip->cv.mon_bound ? " (mic input held for it)" : "",
		 restored ? " (mic tap route restored: 0x37/0x23 = 1.0)" : "");
}

static int mic_monitor_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);

	uv->value.integer.value[0] = chip->cv.monitor;
	return 0;
}

static int mic_monitor_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	struct creative_chip *chip = snd_kcontrol_chip(kc);
	bool on = !!uv->value.integer.value[0];

	if (creative_dead(chip))
		return -ENODEV;

	if (on == chip->cv.monitor)
		return 0;
	chip->cv.monitor = on;
	ae_mic_monitor_apply(chip);
	return 1;
}

/*
 * Read-only, 0.12.3: "the monitor has been on since the DSP load, so Voice
 * Clarity records wrong with it off". Since 0.12.7 the monitor-off path
 * puts the DSP back (ae_mic_monitor_apply), so that never holds:
 * always 0. Kept so SbAe9-SBC (which shows a "power off" note while it
 * reads 1) and scripts reading it keep working.
 */
static int mic_monitor_used_get(struct snd_kcontrol *kc, struct snd_ctl_elem_value *uv)
{
	uv->value.integer.value[0] = 0;
	return 0;
}

static const struct snd_kcontrol_new mic_monitor_used_control = {
	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
	.name = "Mic Monitor Used Since Power-up",
	.access = SNDRV_CTL_ELEM_ACCESS_READ | SNDRV_CTL_ELEM_ACCESS_VOLATILE,
	.info = snd_ctl_boolean_mono_info,
	.get = mic_monitor_used_get,
};

static const struct snd_kcontrol_new mic_monitor_control = {
	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
	.name = "Mic Monitor Playback Switch",
	.access = SNDRV_CTL_ELEM_ACCESS_READWRITE,
	.info = snd_ctl_boolean_mono_info,
	.get = mic_monitor_get,
	.put = mic_monitor_put,
};

int ae_cv_controls_add(struct creative_chip *chip)
{
	if (creative_has(chip, CREATIVE_CAP_MIC_MON))	/* the DSP's mic monitor: the AE-9's */
		snd_ctl_add(chip->card, snd_ctl_new1(&mic_monitor_control, chip));
	if (creative_has(chip, CREATIVE_CAP_MIC_MON)) {
		struct snd_kcontrol *kc = snd_ctl_new1(&mic_monitor_used_control, chip);

		if (kc)
			snd_ctl_add(chip->card, kc);	/* frees kc on error */
	}
	/* Creative's names (Sound Blaster Command > Recording) */
	static const char * const names[6] = {
		"Voice Clarity Capture Switch",
		"Acoustic Echo Cancellation Capture Switch",
		"Noise Reduction Capture Switch",
		"Mic Smart Volume Capture Switch",	/* "Smart Volume" there */
		"Voice Morphing Capture Enum",
		"Mic EQ Capture Enum",
	};
	struct snd_kcontrol_new kn = {
		.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
		.access = SNDRV_CTL_ELEM_ACCESS_READWRITE,
		.info = cv_info, .get = cv_get, .put = cv_put,
	};
	unsigned int i;
	int err;

	for (i = 0; i < ARRAY_SIZE(names); i++) {
		kn.name = names[i];
		kn.private_value = i;
		err = snd_ctl_add(chip->card, snd_ctl_new1(&kn, chip));
		if (err < 0)
			return err;
	}
	return 0;
}
