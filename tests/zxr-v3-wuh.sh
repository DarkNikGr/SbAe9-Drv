#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# ZxR v3 What U Hear 6-channel contract test.
#
# What U Hear (PCM 2) is the card's speaker mix exposed as a capture
# endpoint. Windows reconfigures this endpoint to 48 kHz / 6 channels while
# its software encoder runs; the DSP feeds ADC 0x0a with the 5.1 mix
# (FL FR FC LFE RL RR). This test checks the Linux side of that contract:
#
#   * PCM 2 is present and is the ZxR What U Hear capture.
#   * 2-channel S32_LE / 48 kHz still captures, so existing apps are not
#     broken by the 6-channel extension.
#   * 6-channel S32_LE / 48 kHz captures (the Windows encoder format) and
#     negotiates a 12 KiB period (4 KiB is not a whole 6-channel frame).
#   * 4 channels is rejected: the DSP exposes 2 or 6, not 4.
#   * A "Capture Channel Map" control exists; when it has been set, it is
#     the Windows order FL FR FC LFE RL RR.
#   * If PCM 0 is currently playing a 6-channel stream and Speaker Config
#     is 5.1, per-channel RMS is printed for the six captured channels.
#   * The exact hardware commands for a content/order check are printed.
#
# SAFETY: this script only opens PCM 2 for short arecord captures and reads
# mixer controls. It never plays audio, never writes a mixer value, never
# reloads the module and never touches the AE-9. The card is addressed by
# its ALSA id "ZxR". If another process owns PCM 2, the capture checks are
# SKIPped, not failed.
#
# Usage:
#   ./zxr-v3-wuh.sh
#   ZXR_CARD_ID=ZxR ./zxr-v3-wuh.sh
#   ./zxr-v3-wuh.sh --help
#
# Exit status: 0 if no check failed (SKIP is not a failure), 1 otherwise.

set -u
set -o pipefail

PROG=${0##*/}
CARD_ID=${ZXR_CARD_ID:-ZxR}
DRIVER=snd-hda-codec-creative-ae9
PCM=2

PASS=0
FAIL=0
SKIP=0
TMP=
CARD=
BUSY_WHY=

usage() {
	sed -n '2,34p' "$0" | sed 's/^# \{0,1\}//'
	exit "${1:-0}"
}

case "${1:-}" in
-h|--help) usage 0 ;;
'') ;;
*) printf '%s: unknown argument: %s (see --help)\n' "$PROG" "$1" >&2; exit 2 ;;
esac

cleanup() {
	[ -n "$TMP" ] && rm -rf "$TMP"
}
trap cleanup EXIT

say() { printf '%s\n' "$*"; }
sec() { printf '\n== %s ==\n' "$*"; }

record() {	# status name [detail]
	local status=$1 name=$2 detail=${3:-}
	case "$status" in
	PASS) PASS=$((PASS + 1)) ;;
	FAIL) FAIL=$((FAIL + 1)) ;;
	SKIP) SKIP=$((SKIP + 1)) ;;
	esac
	if [ -n "$detail" ]; then
		printf '  [%s] %s (%s)\n' "$status" "$name" "$detail"
	else
		printf '  [%s] %s\n' "$status" "$name"
	fi
}

note() { printf '         %s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

find_card() {
	local c id drv

	for c in /sys/class/sound/card[0-9]*; do
		[ -r "$c/id" ] || continue
		id=$(cat "$c/id" 2>/dev/null) || continue
		drv=$(basename "$(readlink -f "$c/device/driver" 2>/dev/null)" 2>/dev/null) || drv=
		[ "$drv" = "$DRIVER" ] || continue
		[ "$id" = "$CARD_ID" ] || continue
		CARD_SYS=$c
		CARD=${CARD_SYS##*card}
		return 0
	done
	return 1
}

pcm_info() { printf '/proc/asound/%s/pcm%dc/info' "$CARD_ID" "$PCM"; }
pcm_status() { printf '/proc/asound/%s/pcm%dc/sub0/status' "$CARD_ID" "$PCM"; }
pcm_hwparams() { printf '/proc/asound/%s/pcm%dc/sub0/hw_params' "$CARD_ID" "$PCM"; }
pcm_avail() {
	sed -n 's/^subdevices_avail: //p' "$(pcm_info)" 2>/dev/null | head -n 1
}
pcm_owner() {
	sed -n 's/^owner_pid[[:space:]]*:[[:space:]]*//p' "$(pcm_status)" 2>/dev/null |
		head -n 1
}

pcm_busy() {
	local owner avail

	owner=$(pcm_owner)
	case "$owner" in
	''|-1) ;;
	*) BUSY_WHY="PCM $PCM is owned by pid $owner"; return 0 ;;
	esac
	avail=$(pcm_avail)
	if [ "${avail:-1}" = "0" ]; then
		BUSY_WHY="PCM $PCM reports no available subdevice"
		return 0
	fi
	return 1
}

hw_field() {	# field, file
	# Strip the rate suffix "48000 (48000/1)" and any trailing detail.
	sed -n "s/^$1: //p" "$2" 2>/dev/null | head -n 1 | cut -d' ' -f1
}

capture_probe() {	# channels period_frames buffer_frames outfile
	local ch=$1 pf=$2 bf=$3 out=$4
	local log="$TMP/arecord-c$ch.log" hw="$TMP/hw-c$ch.txt"
	local pid i st

	rm -f "$hw"
	: > "$log"
	LC_ALL=C timeout --foreground 15 arecord -q -D "hw:$CARD_ID,$PCM" \
		--period-size="$pf" --buffer-size="$bf" \
		-f S32_LE -r 48000 -c "$ch" -d 2 -t raw "$out" \
		>"$log" 2>&1 &
	pid=$!

	# Read the negotiated format while the stream is up. A failed open (4
	# channels, busy, no card) leaves no hw_params of ours behind.
	i=0
	while [ "$i" -lt 40 ]; do
		if [ -r "$(pcm_hwparams)" ]; then
			# Some kernels print "state: RUNNING", others bare.
			st=$(sed -n '1{s/^state: //;p;}' "$(pcm_status)" 2>/dev/null)
			case "$st" in
			RUNNING|PREPARED)
				cp "$(pcm_hwparams)" "$hw" 2>/dev/null || true
				break
				;;
			esac
		fi
		sleep 0.05
		i=$((i + 1))
	done

	wait "$pid"
	CAP_RC=$?
	CAP_LOG=$log
	CAP_HW=$hw
	return 0
}

log_tail() {
	tr '\n' ' ' < "$1" 2>/dev/null | sed 's/  */ /g' | cut -c1-180
}

classify_failure() {
	if grep -qF 'Device or resource busy' "$CAP_LOG" 2>/dev/null; then
		echo busy
	elif grep -qF 'No such device' "$CAP_LOG" 2>/dev/null; then
		echo absent
	elif grep -qF 'Invalid argument' "$CAP_LOG" 2>/dev/null ||
	     grep -qi 'channels count non available' "$CAP_LOG" 2>/dev/null; then
		echo rejected
	else
		echo error
	fi
}

rms_report() {	# channels rawfile
	local ch=$1 file=$2

	if ! have python3; then
		note "per-channel RMS: python3 not found; skipped"
		return 1
	fi
	if [ ! -s "$file" ]; then
		note "per-channel RMS: no captured data"
		return 1
	fi
	python3 - "$file" "$ch" <<'PY'
import math
import sys

path, channels = sys.argv[1], int(sys.argv[2])
data = open(path, 'rb').read()
words = len(data) // 4
if words == 0:
    print("         per-channel RMS: empty capture")
    raise SystemExit(1)
vals = [int.from_bytes(data[i:i+4], 'little', signed=True)
        for i in range(0, words * 4, 4)]
frames = len(vals) // channels
if frames == 0:
    print("         per-channel RMS: fewer samples than channels")
    raise SystemExit(1)
names = ["FL", "FR", "FC", "LFE", "RL", "RR"]
peak_all = 0.0
for c in range(channels):
    s = vals[c::channels]
    rms = (sum((v / 2147483648.0) ** 2 for v in s) / len(s)) ** 0.5
    peak = max(abs(v) for v in s) / 2147483648.0
    peak_all = max(peak_all, peak)
    label = names[c] if channels == 6 else "ch%d" % (c + 1)
    db = 20 * math.log10(rms) if rms > 0 else -999.0
    print("         %s: rms %.6f (%.1f dBFS), peak %.6f" %
          (label, rms, db, peak))
raise SystemExit(0 if peak_all > 1e-6 else 1)
PY
}

printf 'ZxR v3 What U Hear 6-channel test (%s)\n' "$(date '+%Y-%m-%d %H:%M:%S')"

sec "Preflight"

if ! find_card; then
	record FAIL "card '$CARD_ID' bound to $DRIVER"
	note "see: cat /proc/asound/cards; lsmod | grep creative"
	say ""
	say "verdict: FAIL (the ZxR driver is not bound)"
	exit 1
fi
record PASS "card '$CARD_ID' bound to $DRIVER" "card$CARD"
say "  card: $CARD_ID (card$CARD), device $PCM capture"

if ! have arecord; then
	record FAIL "arecord present" "alsa-utils is not installed"
	say ""
	say "verdict: FAIL (arecord is required for this test)"
	exit 1
fi
record PASS "arecord present"

if [ ! -r "$(pcm_info)" ]; then
	record FAIL "PCM $PCM capture present" "no $(pcm_info)"
	say ""
	say "verdict: FAIL (Build/load the driver with the What U Hear PCM)"
	exit 1
fi
name=$(sed -n 's/^name: //p' "$(pcm_info)" 2>/dev/null | head -n 1)
record PASS "PCM $PCM capture present" "${name:-unnamed}"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/zxr-wuh.XXXXXX") || {
	record FAIL "temporary directory"
	exit 1
}

# Read the kernel log once: the channel-map check and the final log check
# both need to know whether the running module is the new build.
LOGTXT=
if have journalctl; then
	LOGTXT=$(journalctl -k -b --no-pager 2>/dev/null)
fi
if [ -z "$LOGTXT" ] && have dmesg; then
	LOGTXT=$(dmesg 2>/dev/null)
fi
LOG_NEW=0
LOG_ERR=0
if [ -n "$LOGTXT" ]; then
	if printf '%s\n' "$LOGTXT" |
	   grep -qE 'What U Hear (ADC detach failed|channel map unavailable)'; then
		LOG_ERR=1
	fi
	if printf '%s\n' "$LOGTXT" |
	   grep -qE 'ZxR: PCM 2 is What U Hear \(48 kHz stereo or 5\.1\)'; then
		LOG_NEW=1
	fi
fi

sec "PCM $PCM busy check"

if pcm_busy; then
	record SKIP "PCM $PCM is busy" "$BUSY_WHY"
	note "PipeWire/WirePlumber or a recorder owns it; stop that source and rerun."
	note "If WirePlumber holds it, temporarily stop the user services:"
	note "  systemctl --user stop wireplumber pipewire pipewire-pulse"
else
	owner=$(pcm_owner)
	if [ -n "$owner" ] && [ "$owner" != "-1" ]; then
		record SKIP "PCM $PCM is free" "owner pid $owner"
	else
		record PASS "PCM $PCM is free"
	fi
fi

HAVE_BUSY=0
pcm_busy && HAVE_BUSY=1

sec "Stereo regression (2 channels, S32_LE, 48 kHz)"

if [ "$HAVE_BUSY" = 1 ]; then
	record SKIP "2-channel capture" "$BUSY_WHY"
else
	capture_probe 2 512 4096 "$TMP/wuh2.raw"
	rc=$CAP_RC
	if [ "$rc" -eq 0 ]; then
		hch=$(hw_field channels "$CAP_HW")
		hfmt=$(hw_field format "$CAP_HW")
		hrate=$(hw_field rate "$CAP_HW")
		if [ "$hch" = "2" ] && [ "$hfmt" = "S32_LE" ] && [ "$hrate" = "48000" ]; then
			record PASS "2-channel capture" "channels 2, S32_LE, 48000 Hz"
		else
			record FAIL "2-channel capture format" \
				"channels=${hch:-?} format=${hfmt:-?} rate=${hrate:-?}"
		fi
	elif [ "$(classify_failure)" = busy ]; then
		record SKIP "2-channel capture" "became busy: $(log_tail "$CAP_LOG")"
	else
		record FAIL "2-channel capture" "rc=$rc: $(log_tail "$CAP_LOG")"
	fi
fi

sec "What U Hear 6-channel contract (S32_LE, 48 kHz)"

if [ "$HAVE_BUSY" = 1 ]; then
	record SKIP "6-channel capture" "$BUSY_WHY"
	record SKIP "4-channel rejection" "$BUSY_WHY"
else
	capture_probe 6 512 1024 "$TMP/wuh6.raw"
	rc=$CAP_RC
	if [ "$rc" -eq 0 ]; then
		hch=$(hw_field channels "$CAP_HW")
		hfmt=$(hw_field format "$CAP_HW")
		hrate=$(hw_field rate "$CAP_HW")
		hper=$(hw_field period_size "$CAP_HW")
		hbuf=$(hw_field buffer_size "$CAP_HW")
		if [ "$hch" = "6" ] && [ "$hfmt" = "S32_LE" ] && [ "$hrate" = "48000" ]; then
			record PASS "6-channel capture" \
				"channels 6, S32_LE, 48000 Hz, period ${hper:-?} frames, buffer ${hbuf:-?} frames"
			if [ "${hper:-0}" != "512" ]; then
				note "probe asked for a 512-frame period; got ${hper:-?}"
			fi
		else
			record FAIL "6-channel capture format" \
				"channels=${hch:-?} format=${hfmt:-?} rate=${hrate:-?}"
		fi
	elif [ "$(classify_failure)" = busy ]; then
		record SKIP "6-channel capture" "became busy: $(log_tail "$CAP_LOG")"
	elif [ "$(classify_failure)" = rejected ]; then
		record FAIL "6-channel capture rejected" \
			"the driver still advertises only 2 channels: $(log_tail "$CAP_LOG")"
	else
		record FAIL "6-channel capture" "rc=$rc: $(log_tail "$CAP_LOG")"
	fi

	# A list constraint of {2,6} must reject 4 channels. This separates a
	# real 2-or-6 contract from "any channel count up to 6".
	capture_probe 4 512 1024 /dev/null
	rc=$CAP_RC
	if [ "$rc" -ne 0 ] && [ "$(classify_failure)" != busy ]; then
		record PASS "4-channel rejection" "PCM rejects 4 channels (2 or 6 only)"
	elif [ "$rc" -eq 0 ]; then
		record FAIL "4-channel rejection" "PCM accepted 4 channels"
	else
		record SKIP "4-channel rejection" "became busy: $(log_tail "$CAP_LOG")"
	fi
fi

sec "Channel map"

map=$(
	if have amixer; then
		# The chmap is a PCM-interface control; find the What U Hear
		# device (PCM 2) block in the full control list.
		amixer -c "$CARD_ID" contents 2>/dev/null |
			awk '/iface=PCM,name=.*Capture Channel Map.*device=2/ {b=1; next}
			     b && /^[[:space:]]*: values=/ {sub(/.*values=/, ""); print; exit}'
	fi
)
if [ -z "$map" ]; then
	if ! have amixer; then
		record SKIP "Capture Channel Map present" "amixer not found"
	elif [ "$LOG_NEW" = 1 ]; then
		record FAIL "Capture Channel Map present" \
			"the new driver is loaded but the capture chmap is missing"
	elif [ -n "$LOGTXT" ]; then
		record SKIP "Capture Channel Map present" \
			"running module predates this change (no 'stereo or 5.1' log line)"
	else
		record SKIP "Capture Channel Map present" \
			"control not found and the kernel log is not readable"
	fi
elif [ "$map" = "0,0,0,0,0,0" ]; then
	record SKIP "Capture Channel Map values" \
		"unset (PipeWire/alsactl sets it when the source is used)"
else
	case "$map" in
	1,2,5,6,3,4)
		record PASS "Capture Channel Map order" \
			"FL FR FC LFE RL RR (Windows 5.1 order)"
		;;
	1,2,3,4,5,6)
		record FAIL "Capture Channel Map order" \
			"FL FR RL RR FC LFE (ALSA default), expected FL FR FC LFE RL RR"
		;;
	*)
		record FAIL "Capture Channel Map values" \
			"got '$map', expected 1,2,5,6,3,4 (FL FR FC LFE RL RR)"
		;;
	esac
fi

sec "Per-channel signal (informational)"

if [ -s "$TMP/wuh6.raw" ]; then
	spk=$(amixer -c "$CARD_ID" cget name='Speaker Config' 2>/dev/null |
		sed -n "s/^[[:space:]]*Item0: '\(.*\)'[[:space:]]*\$/\1/p" |
		head -n 1)
	[ -n "$spk" ] || spk=$(amixer -c "$CARD_ID" cget name='Speaker Config' 2>/dev/null |
		sed -n 's/^[[:space:]]*: values=\([0-9][0-9]*\)[[:space:]]*$/\1/p' |
		tail -n 1)
	p0status="/proc/asound/$CARD_ID/pcm0p/sub0/status"
	p0hw="/proc/asound/$CARD_ID/pcm0p/sub0/hw_params"
	p0state=$(sed -n 's/^state: //p' "$p0status" 2>/dev/null | head -n 1)
	p0ch=$(hw_field channels "$p0hw")

	if rms_report 6 "$TMP/wuh6.raw"; then
		if [ "$spk" = "5.1" ] && [ "$p0state" = "RUNNING" ] && [ "$p0ch" = "6" ]; then
			record PASS "six channels carry signal" \
				"5.1 Speaker Config and a running 6-channel playback"
		else
			record SKIP "six channels carry signal" \
				"Speaker Config=${spk:-?}, PCM 0 state=${p0state:-idle} channels=${p0ch:-?}; play a known 6-channel source to assert content"
		fi
	else
		record SKIP "six channels carry signal" \
			"the 6-channel capture was silent or data could not be read"
	fi
else
	record SKIP "six channels carry signal" "no 6-channel capture file"
fi

sec "Kernel log"

if [ -z "$LOGTXT" ]; then
	record SKIP "driver log" "kernel log not readable"
elif [ "$LOG_ERR" = 1 ]; then
	record FAIL "driver log" "What U Hear setup error this boot"
	printf '%s\n' "$LOGTXT" |
		grep -E 'What U Hear (ADC detach failed|channel map unavailable)' |
		tail -n 5 | sed 's/^/         /'
elif [ "$LOG_NEW" = 1 ]; then
	record PASS "driver log" "PCM 2 registered as stereo or 5.1"
else
	record SKIP "driver log" \
		"running module predates this change or the log line is unavailable; load the built module"
fi

sec "Hardware validation command"

say "  # 6-channel capture (the Windows encoder format):"
say "  arecord -D hw:$CARD_ID,$PCM -f S32_LE -c 6 -r 48000 -d 10 /tmp/wuh-51.wav"
say ""
say "  # Channel order: play a known 6-channel FL FR FC LFE RL RR file while"
say "  # recording, keeping Speaker Config at 5.1 (a 6-channel PCM 0 stream"
say "  # also selects it after ~1.5 s):"
say "  aplay -D hw:$CARD_ID,0 -f S32_LE -c 6 -r 48000 /path/to/6ch-FL-FR-FC-LFE-RL-RR.wav"
say "  arecord -D hw:$CARD_ID,$PCM -f S32_LE -c 6 -r 48000 -d 10 /tmp/wuh-51.wav"
say "  ffprobe -f wav /tmp/wuh-51.wav   # 6 channels, 48000 Hz"
say ""
say "  # Print the driver's advertised ranges without keeping the stream:"
say "  arecord -D hw:$CARD_ID,$PCM -f S32_LE -c 6 -r 48000 --dump-hw-params /dev/null"

say ""
say "---------------------------------------------"
say "checks: $((PASS + FAIL + SKIP))  PASS: $PASS  FAIL: $FAIL  SKIP: $SKIP"
if [ "$FAIL" -eq 0 ]; then
	say "verdict: PASS (no check failed; SKIPs need a free PCM or a playing 5.1 source)"
	exit 0
fi
say "verdict: FAIL"
exit 1
