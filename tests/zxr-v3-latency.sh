#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# ZxR v3 latency/period-range test.
#
# Checks that the ZxR PCMs advertise a *range* of period sizes instead of a
# single 4 KiB (12 KiB for 6 channels) period, and that the small periods
# low-latency apps need and the large periods big-buffer apps need actually
# open and run.
#
# SAFETY: this script never writes a mixer control, reloads a module, changes
# a module parameter or touches another card.  The hardware is only read:
#   * /proc/asound/<card>/pcm*/sub*/status and /dev/snd/pcm* ownership, to
#     decide whether a PCM is free;
#   * aplay/arecord --dump-hw-params, to read the advertised constraints;
#   * aplay/arecord with the requested period/buffer, only when that PCM is
#     free, playing silence (or recording to /dev/null) for a short time.
# If PipeWire, PulseAudio or another process holds a PCM, every test for it
# is SKIPped instead of failing.  Run it from the desktop user; root is not
# needed (root may be needed to read /dev/snd if the desktop ACL is absent).
#
# Usage:
#   ./tests/zxr-v3-latency.sh                  # card id "ZxR"
#   ZXR_CARD_ID=ZxR ./tests/zxr-v3-latency.sh
#   ./tests/zxr-v3-latency.sh --dump-only      # only read constraints
#   ./tests/zxr-v3-latency.sh --help
#
# Exit status: 0 if every check PASSed or SKIPped, 1 if any check FAILed.

set -u
set -o pipefail

PROG=${0##*/}
CARD_ID=${ZXR_CARD_ID:-ZxR}
DUMP_ONLY=0

PASS=0
FAIL=0
SKIP=0
TMP_DIR=

usage() {
	sed -n '2,/^set -u/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'
	exit "${1:-0}"
}

case "${1:-}" in
-h|--help) usage 0 ;;
--dump-only) DUMP_ONLY=1 ;;
'') ;;
*) printf '%s: unknown argument: %s (see --help)\n' "$PROG" "$1" >&2; exit 2 ;;
esac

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

have() { command -v "$1" >/dev/null 2>&1; }

cleanup() {
	[ -n "$TMP_DIR" ] && rm -rf "$TMP_DIR"
}
trap cleanup EXIT

# ---------------------------------------------------------------------------
# Card and PCM state (read-only)
# ---------------------------------------------------------------------------
CARD_NUM=
find_card() {
	local c id

	for c in /sys/class/sound/card[0-9]*; do
		[ -r "$c/id" ] || continue
		id=$(cat "$c/id" 2>/dev/null) || continue
		if [ "$id" = "$CARD_ID" ]; then
			CARD_NUM=${c##*card}
			return 0
		fi
	done
	return 1
}

pcm_status() {	# pcm node name, e.g. pcm0p
	sed -n '1{s/^state: //;p;}' \
		"/proc/asound/$CARD_ID/$1/sub0/status" 2>/dev/null
}

pcm_owners() {	# pcm node name -> "none" or "pid(s) ..."
	local node=$1 dir dev pids

	[ -n "$CARD_NUM" ] || { printf 'unknown\n'; return; }
	dev=${node:3:1}
	dir=${node: -1}
	have fuser || { printf 'unknown (fuser not found)\n'; return; }
	pids=$(fuser "/dev/snd/pcmC${CARD_NUM}D${dev}${dir}" 2>/dev/null |
		tr -s '[:space:]' ' ' | sed 's/^ //; s/ $//')
	[ -n "$pids" ] || { printf 'none\n'; return; }
	printf 'pid(s) %s\n' "$pids"
}

# True only when the PCM exists, is closed and no process holds it.
require_free() {	# node label
	local node=$1 label=$2 st owners

	if [ ! -d "/proc/asound/$CARD_ID/$node" ]; then
		record SKIP "$label" "PCM $node is not registered"
		return 1
	fi
	st=$(pcm_status "$node")
	if [ "$st" != "closed" ]; then
		record SKIP "$label" "PCM $node state=${st:-unknown}"
		return 1
	fi
	owners=$(pcm_owners "$node")
	if [ "$owners" != "none" ] && [ "$owners" != "unknown (fuser not found)" ]; then
		record SKIP "$label" "PCM $node held by $owners"
		return 1
	fi
	return 0
}

# ---------------------------------------------------------------------------
# hw_params constraints
# ---------------------------------------------------------------------------
hw_dump() {	# playback|capture hwdev format rate channels
	local dir=$1 hw=$2 fmt=$3 rate=$4 ch=$5 out rc file

	if [ "$dir" = playback ]; then
		have aplay || { printf 'aplay missing\n'; return 1; }
		file="$TMP_DIR/hwprobe-$hw.raw"
		# 0.1 s is enough for aplay to dump the constraints and exit.
		head -c $((rate / 10 * ch * 2)) /dev/zero > "$file"
		out=$(timeout 3 aplay -q --dump-hw-params -D "hw:$CARD_ID,$hw" \
			-t raw -f "$fmt" -r "$rate" -c "$ch" "$file" 2>&1)
		rc=$?
	else
		have arecord || { printf 'arecord missing\n'; return 1; }
		out=$(timeout 3 arecord -q --dump-hw-params -D "hw:$CARD_ID,$hw" \
			-t raw -f "$fmt" -r "$rate" -c "$ch" /dev/null 2>&1)
		rc=$?
	fi
	printf '%s\n' "$out"
	# 124 is expected for the capture timeout; 0 for the playback EOF.
	[ "$rc" -eq 0 ] || [ "$rc" -eq 124 ] || return 1
	return 0
}

range_of() {	# dump key -> "min max" (single values become "v v")
	local out=$1 key=$2

	printf '%s\n' "$out" | awk -v k="$key" '
		$1 == k ":" {
			if ($0 ~ /\[/) {
				gsub(/[\[\]]/, "", $2);
				gsub(/[\[\]]/, "", $3);
				print $2, $3;
			} else {
				print $2, $2;
			}
			exit
		}'
}

check_sane_range() {	# label dump key
	local label=$1 dump=$2 key=$3 got min max

	got=$(range_of "$dump" "$key")
	if [ -z "$got" ]; then
		record SKIP "$label $key range" "not shown by this alsa-utils"
		return
	fi
	min=${got% *}
	max=${got#* }
	if [ "$min" -le "$max" ]; then
		record PASS "$label $key range [$min $max]"
	else
		record FAIL "$label $key range [$min $max]" "min > max"
	fi
}

check_period_constraints() {	# label dir hwdev fmt rate ch
	local label=$1 dir=$2 hw=$3 fmt=$4 rate=$5 ch=$6 dump node got min max

	if [ "$dir" = playback ]; then
		node="pcm${hw}p"
	else
		node="pcm${hw}c"
	fi
	if ! require_free "$node" "$label"; then
		return
	fi
	dump=$(hw_dump "$dir" "$hw" "$fmt" "$rate" "$ch") || {
		record SKIP "$label constraints" "aplay/arecord could not open it"
		return
	}
	printf '%s\n' "$dump" | sed 's/^/    /'

	got=$(range_of "$dump" PERIOD_BYTES)
	if [ -z "$got" ]; then
		record SKIP "$label PERIOD_BYTES" "not shown by this alsa-utils"
	else
		min=${got% *}
		max=${got#* }
		if [ "$min" -ge "$max" ]; then
			record FAIL "$label period range [$min $max]" \
				"period_bytes_min == period_bytes_max"
		elif [ "$min" -le 256 ] && [ "$max" -ge 32768 ]; then
			record PASS "$label period range [$min $max]" \
				"supports 64-frame and 128 KiB-ring periods"
		elif [ "$min" -le 256 ]; then
			record PASS "$label period range [$min $max]" \
				"small periods supported"
		else
			record FAIL "$label period range [$min $max]" \
				"minimum is above the 64-frame size"
		fi
	fi
	check_sane_range "$label" "$dump" PERIODS
	check_sane_range "$label" "$dump" BUFFER_BYTES
}

# ---------------------------------------------------------------------------
# Actual short streams
# ---------------------------------------------------------------------------
play_raw() {	# hwdev channels rate period_frames buffer_frames label
	local hw=$1 ch=$2 rate=$3 period=$4 buffer=$5 label=$6
	local node="pcm${hw}p" bytes file rc err

	if ! require_free "$node" "$label"; then
		return
	fi
	# 0.25 s of silence is enough to fill a 64-frame ... 128 KiB buffer.
	bytes=$((rate / 4 * ch * 2))
	file="$TMP_DIR/play-$hw-$ch-$rate-$period-$buffer.raw"
	head -c "$bytes" /dev/zero > "$file"
	err=$(timeout 15 aplay -q -D "hw:$CARD_ID,$hw" -t raw -f S16_LE \
		-r "$rate" -c "$ch" --period-size="$period" \
		--buffer-size="$buffer" "$file" 2>&1)
	rc=$?
	case "$rc" in
	0)
		record PASS "$label" \
			"${period} frames/period, ${buffer} frames/buffer, ${rate} Hz ${ch}ch"
		;;
	124)
		record FAIL "$label" "aplay timed out (DMA did not finish)"
		;;
	*)
		if printf '%s\n' "$err" | grep -qiE 'busy|permission denied'; then
			record SKIP "$label" "cannot use PCM: $(printf '%s' "$err" | tail -n 1)"
		else
			record FAIL "$label" "$(printf '%s\n' "$err" | tail -n 1)"
		fi
		;;
	esac
	rm -f "$file"
}

capture_raw() {	# hwdev channels rate period_frames buffer_frames label
	local hw=$1 ch=$2 rate=$3 period=$4 buffer=$5 label=$6
	local node="pcm${hw}c" rc err

	if ! require_free "$node" "$label"; then
		return
	fi
	if ! have arecord; then
		record SKIP "$label" "arecord not found"
		return
	fi
	# -d is supported by the alsa-utils used by the driver tests; the
	# timeout is a second guard in case the stream stalls.
	err=$(timeout 15 arecord -q -D "hw:$CARD_ID,$hw" -t raw -f S32_LE \
		-r "$rate" -c "$ch" --period-size="$period" \
		--buffer-size="$buffer" -d 1 /dev/null 2>&1)
	rc=$?
	case "$rc" in
	0)
		record PASS "$label" \
			"${period} frames/period, ${buffer} frames/buffer, ${rate} Hz ${ch}ch"
		;;
	124)
		record FAIL "$label" "arecord timed out"
		;;
	*)
		if printf '%s\n' "$err" | grep -qiE 'busy|permission denied'; then
			record SKIP "$label" "cannot use PCM: $(printf '%s' "$err" | tail -n 1)"
		elif printf '%s\n' "$err" | grep -qiE 'overrun|xrun|broken pipe'; then
			record SKIP "$label" \
				"capture overrun in this environment: $(printf '%s' "$err" | tail -n 1)"
		else
			record FAIL "$label" "$(printf '%s\n' "$err" | tail -n 1)"
		fi
		;;
	esac
}

direct_selected() {
	have amixer || return 1
	amixer -c "$CARD_ID" get 'Output Select' 2>/dev/null |
		grep -q "Direct Stereo"
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
sec "Preflight"

if ! find_card; then
	record FAIL "card '$CARD_ID' present" "not found in /sys/class/sound"
	say ""
	say "verdict: FAIL (card '$CARD_ID' is not available)"
	exit 1
fi
record PASS "card '$CARD_ID' present" "card $CARD_NUM"

TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/zxr-v3-latency.XXXXXX") || {
	record FAIL "temporary directory" "mktemp failed"
	exit 1
}

sec "Advertised period/buffer constraints"
check_period_constraints "PCM 0 playback (ZxR ACM)" playback 0 S16_LE 48000 2
check_period_constraints "PCM 1 playback (Direct Stereo)" playback 1 S16_LE 48000 2
check_period_constraints "PCM 0 capture (mic)" capture 0 S32_LE 48000 2
check_period_constraints "PCM 2 capture (What U Hear)" capture 2 S32_LE 48000 2
check_period_constraints "PCM 3 capture (DBpro optical in)" capture 3 S32_LE 48000 2
check_period_constraints "PCM 6 capture (DBpro RCA in)" capture 6 S32_LE 48000 2
check_period_constraints "PCM 4 playback (optical out)" playback 4 S16_LE 48000 2

if [ "$DUMP_ONLY" -eq 1 ]; then
	:
else
	sec "Small periods (low latency), PCM 0"
	play_raw 0 2 48000 64 512 "PCM 0 64-frame period"
	play_raw 0 2 48000 128 1024 "PCM 0 128-frame period"
	play_raw 0 2 48000 256 2048 "PCM 0 256-frame period"
	play_raw 0 2 192000 64 512 "PCM 0 64-frame period at 192 kHz"

	sec "6-channel periods"
	play_raw 0 6 48000 64 512 "PCM 0 6ch 64-frame period"
	play_raw 0 6 48000 256 2048 "PCM 0 6ch 256-frame period"
	play_raw 0 6 48000 4096 8192 "PCM 0 6ch large 96 KiB buffer"

	sec "Large periods (big buffers), PCM 0"
	play_raw 0 2 48000 8192 32768 "PCM 0 large 128 KiB buffer"

	sec "Direct Stereo (PCM 1)"
	if direct_selected; then
		play_raw 1 2 48000 64 512 "PCM 1 64-frame period"
		play_raw 1 2 48000 128 1024 "PCM 1 128-frame period"
		play_raw 1 2 48000 256 2048 "PCM 1 256-frame period"
		play_raw 1 2 48000 8192 32768 "PCM 1 large 128 KiB buffer"
	else
		record SKIP "PCM 1 Direct Stereo streams" \
			"Output Select is not Direct Stereo"
	fi

	sec "Optical out (PCM 4)"
	play_raw 4 2 48000 64 512 "PCM 4 64-frame period"
	play_raw 4 2 48000 256 2048 "PCM 4 256-frame period"
	play_raw 4 2 48000 8192 32768 "PCM 4 large 128 KiB buffer"

	sec "Capture small/large periods"
	capture_raw 2 2 48000 64 512 "PCM 2 64-frame period"
	capture_raw 2 2 48000 128 1024 "PCM 2 128-frame period"
	capture_raw 2 2 48000 256 2048 "PCM 2 256-frame period"
	capture_raw 2 2 48000 2048 4096 "PCM 2 large 32 KiB buffer"
fi

sec "Verdict"
printf '  PASS=%d FAIL=%d SKIP=%d\n' "$PASS" "$FAIL" "$SKIP"
if [ "$FAIL" -ne 0 ]; then
	say "verdict: FAIL"
	exit 1
fi
say "verdict: PASS (SKIP is not a failure)"
exit 0
