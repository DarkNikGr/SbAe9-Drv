/* SPDX-License-Identifier: GPL-2.0-or-later
 * AE-7 runtime state (chip->ae7). Separate from ae7.h so the generic chip
 * structure can embed it without ae7.h's card-only prototypes.
 */
#ifndef __CREATIVE_AE7_STATE_H
#define __CREATIVE_AE7_STATE_H
#include <linux/types.h>
struct snd_kcontrol;

struct ae7_state {
	u32 bar2_rev;		/* BAR2+0x8 (BAR2+0x4 is chip->bar2_id[2]) */
	u8 thd_row;		/* (BAR2+0x8 >> 2) & 7: Windows' DAC revision row */
	u8 gain;		/* "Headphone Gain": 0 Low, 1 Normal, 2 High */
	u8 filter;		/* "DAC Filter": 0 Fast, 1 Slow, 2 Minimum Phase */
	u8 out;			/* "Head Unit Output": 0 speakers, 1 headphones */
	bool inited;		/* defaults set (first bring-up) */
	bool levels_set;	/* the converters' first level since the bring-up was sent */
	u8 conv_amp, conv_fine;	/* the Rear/C-Sub converters' level (0x03/0x04, the last
				 * volume's; unmuted form) */
	bool conv_mute;		/* that level is muted (master switch, -90 dB) */
	bool conv_on;		/* the converters unmuted now (the gate opened them, speakers) */
	bool unmuted;		/* the DAC unmuted after the gate (48/07 bits 1:0 clear) */
	bool amp_hold;		/* the headphone amp held off: the DAC's mute not confirmed
				 * (creative_ae7_amp_on()) */
	u8 ch;			/* playback channels: 2 (levels 2, 4) or 6 (level 3); level 4 also 6 in DSP mode */
	u8 dsp_ch;		/* the last DSP-mode stream's count since the DSP path was built
				 * (0: none; level 4 rebuilds it at a change: core.c) */
	u8 lane_port[12];	/* stream 0x0c's lanes c0..cb -> CA0132 DAC ports (the remap's;
				 * Windows' ae7_lane_win, or ae7_lanes=) */
	unsigned int lanes_gen;	/* the ae7_lanes= write lane_port holds */
	int pins_state;		/* pins 0x0b/0x0f/0x10 as Windows tracks them: 0 speaker set,
				 * 1 headphone set, -1 unknown (written at the next select) */
	int out_sent;		/* output last selected: 0 speakers, 1 headphones, -1 none */
	int gain_sent;		/* gain whose trim the DAC holds (headphones), -1 none */
	int filter_sent;	/* filter last written, -1 none */
	u8 input;		/* "Multipurpose Input Select": AE7_IN_MIC, AE7_IN_LINE (W5/W6) */
	int input_sent;		/* the mode the card holds (the start-up's: Mic), -1 unknown */
	int att_sent;		/* attenuation last acknowledged, 0xff mute, -1 none */
	bool att_new;		/* "Master Playback Volume" written (hu_att), not yet taken into
				 * hu_att_out[] (chip->lock; creative_ae7_want_att()) */
	unsigned long att_at;	/* jiffies: that write */
	unsigned int gate_fails;	/* unmute gate refusals in a row */
	unsigned int vol_fails;		/* volume lists refused in a row */
	u8 remapped;		/* stream 0x0c's slots remapped at the last walk (of
				 * AE7_REMAP_SLOTS; the gate wants all of them) */
	u8 remap_head;		/* that walk's first slot (0xff: the list wasn't there) */
	u16 remap_ms;		/* how long the walk waited for the list after the start */
	unsigned int remap_walks;	/* walks since load (the start-ups' and the heartbeat's) */
	unsigned int selects, gate_blocks;	/* since load (debugfs state) */
	/*
	 * Phase 2: the playback path (level 4 switches it; DSP mode otherwise).
	 * The DAC is muted (checked) before every path or rate switch; the
	 * gate (creative_ae7_unmute()) wants path_ok, and in Direct Mode the
	 * DAC locked to its input. path_mutex: the heartbeat (its gate, its
	 * filter and output writes to 48/07) and a stream's start on its path
	 * one at a time, so no unmute or 48/07 write lands inside a switch.
	 */
	struct mutex path_mutex;
	bool direct_want;	/* "Direct Mode Switch" */
	bool direct;		/* the path in effect: stream 0x05 straight to the DAC (Direct) */
	bool start_direct;	/* the path the started stream asked for (the heartbeat's restart) */
	bool path_ok;		/* the last path set-up acknowledged and read back */
	bool bound;		/* converter 0x02 bound to the playback stream */
	bool s14;		/* stream 0x14 started (Windows' stage 3; its stage 0 stops it) */
	bool stay_logged;	/* "stays in Direct Mode" said for this stream */
	u8 asi_class;		/* ChipIO 0x725 as last written (0x81 from the start-up) */
	u8 walked, walk_want;	/* stream 0x05's slots set at the last Direct start, of walk_want */
	u32 path_rate;		/* the rate the card's clocks hold: 96000 (DSP path) or Direct's */
	bool spdif_reclock;	/* the S/PDIF transmitter didn't enable: the next 44.1 kHz-family
				 * set-up re-clocks the I2S to 48 kHz first (the AE-9's fix) */
	bool spdif_hold;	/* Direct Mode at 44.1/88.2 kHz: the S/PDIF transmitter feeds the
				 * DAC, optical out's converter 0x05 stays unbound (pcm.c) */
	int dac01, dac0a, dac0b, dac40;	/* the last read-backs (-1: not read) */
	int pin43, i2s_clk, i2s_rate, tx_ctl;	/* the CA0132's: PLL/PMU 0x43, 0x189000,
						 * 0x189024, 0x18a020 (-1: not read) */
	unsigned int path_switches, path_fails;	/* since load */
	/* the DAC's lock in Direct Mode (creative_ae7_unmute()) */
	unsigned long lock_from;	/* jiffies: the last Direct start's path confirmed */
	bool lock_wait;		/* this start's lock bit read 0: polled alone until it is 1 */
	unsigned int lock_ms;	/* the last wait for the lock, from lock_from (0: none) */
	unsigned int lock_waits, lock_late;	/* since load: waits, waits past AE7_LOCK_WAIT_MS */
	struct snd_kcontrol *gain_ctl, *out_ctl, *filter_ctl, *direct_ctl, *input_ctl;
	/* kit 10: SBX and the DSP's output block (creative_ae7_fx.c) */
	bool fx_armed;		/* the probe's fx state is in (probe_done): brackets may run */
	bool fx_pending;	/* the heartbeat sends a bracket (a bring-up, an output switch) */
	bool cal_pending;	/* the next speaker block sends the speakers' levels and delays */
	bool block_sent;	/* the output block sent since the last bring-up or output switch */
	bool sub_1a1d;		/* the block's config has a sub: 1a-1d after the bracket's unmute */
	const char *block_kind;	/* the last block's (debugfs) */
	unsigned int blocks;	/* output blocks since load */
	/*
	 * Kit 10: the card's jacks that sense a plug (creative_ae7_core.c,
	 * ae7_jacks[]): their pins read after a jack's unsolicited response,
	 * reported by read-only controls. plug_work scans the RIRB (after a
	 * response interrupt, the only news an idle card gives) and reads the
	 * pending pins; plug_armed from the start-up's end to the next cancel
	 * (cancel_works: suspend, shutdown, unload).
	 */
	struct delayed_work plug_work;
	atomic_t plug_pending;	/* jacks (bit i = ae7_jacks[i]) whose pin to read */
	bool plug_armed;
	u8 plugs;		/* plugged at the last read (bit per jack) */
	u8 plugs_read;		/* read at least once since load (bit per jack) */
	unsigned int plug_events, plug_reads;	/* since load: jack events, sense reads */
	u32 plug_last;		/* the last jack event's response word */
	struct snd_kcontrol *plug_ctl[AE7_PLUGS];
};

#endif
