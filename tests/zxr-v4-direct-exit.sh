#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# ZxR v4 Direct-exit renegotiation test.
#
# Windows restarts the audio engine when the output format changes. The v4
# ZxR driver matches that for the Direct->processed switch: if a PCM is
# still running above 96 kHz, `Output Select` forces it to XRUN, tears the
# Direct DAC/route down, switches the 192->96 kHz clock and completes the
# output switch. The app then reopens at 96 kHz on the new output. The old
# wave-1 contract returned `-EBUSY` and kept Direct selected.
#
# This script checks:
#   * the card, driver and the `Output Select` / `Direct Output` enums;
#   * PCM 0 (processed, 192 kHz playback) and PCM 1 (Direct-only) exist;
#   * PCM 0 advertises 96 kHz and 192 kHz.
# Then, only when PCM 0 is closed and no process holds it, it runs two live
# rounds while audio plays at 192 kHz in Direct Stereo:
#   * same-output leave: Direct Output = X, switch to X;
#   * cross-output leave: Direct Output = Y, switch to X.
# In each round it asserts that the switch returns success (not EBUSY), that
# the 192 kHz stream is stopped (XRUN/closed), and that a fresh 96 kHz
# playback reaches RUNNING and exits cleanly on the selected output.
#
# SAFETY: the read-only checks never write a control. The live rounds write
# only `Output Select` and `Direct Output` (the two controls under test) and
# restore both at exit, including the remembered Direct pin. They never
# reload a module, change a module parameter, touch another card, or write
# any other mixer value. If PCM 0 is busy (PipeWire, PulseAudio, a player),
# the live rounds are SKIPped, not failed.
#
# Usage:
#   ./tests/zxr-v4-direct-exit.sh
#   ZXR_CARD_ID=ZxR ./tests/zxr-v4-direct-exit.sh
#   ./tests/zxr-v4-direct-exit.sh --read-only
#   ./tests/zxr-v4-direct-exit.sh --help
#
# Exit status: 0 if every check PASSed or SKIPped, 1 if any check FAILed.

set -u
set -o pipefail

PROG=${0##*/}
CARD_ID=${ZXR_CARD_ID:-ZxR}
DRIVER=snd-hda-codec-creative
READ_ONLY=0

PASS=0
FAIL=0
SKIP=0
CARD_NUM=
TMP=
APLAY_PID=
ORIG_OUT=
ORIG_DIRECT=
ORIG_SAVED=0

usage() {
	sed -n '2,/^set -u/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'
	exit "${1:-0}"
}

case "${1:-}" in
-h|--help) usage 0 ;;
--read-only) READ_ONLY=1 ;;
'') ;;
*) printf '%s: unknown argument: %s (see --help)\n' "$PROG" "$1" >&2; exit 2 ;;
esac

TMP=$(mktemp -d "${TMPDIR:-/tmp}/zxr-v4-direct-exit.XXXXXX") || {
	printf '%s: cannot create a temporary directory\n' "$PROG" >&2
	exit 2
}
CARD_SYS=

say() { printf '%s\n' "$*"; }
sec() { printf '\n== %s ==\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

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

cleanup() {
	local rc=$?

	if [ -n "$APLAY_PID" ]; then
		kill "$APLAY_PID" >/dev/null 2>&1 || true
		wait "$APLAY_PID" 2>/dev/null || true
	fi
	if [ "$ORIG_SAVED" -eq 1 ] && [ -n "$CARD_NUM" ]; then
		restore_controls
	fi
	[ -n "$TMP" ] && rm -rf "$TMP"
	return "$rc"
}
trap cleanup EXIT

# ---------------------------------------------------------------------------
# Card, controls and PCM state
# ---------------------------------------------------------------------------
find_card() {
	local c id

	for c in /sys/class/sound/card[0-9]*; do
		[ -r "$c/id" ] || continue
		id=$(cat "$c/id" 2>/dev/null) || continue
		if [ "$id" = "$CARD_ID" ]; then
			CARD_NUM=${c##*card}
			CARD_SYS=$c
			return 0
		fi
	done
	return 1
}

card_driver() {
	basename "$(readlink -f "$CARD_SYS/device/driver" 2>/dev/null)" \
		2>/dev/null
}

ctl_get_enum() {	# control name -> first Item0 value
	amixer -c "$CARD_ID" sget "$1" 2>/dev/null |
		sed -n "s/^  Item0: '\(.*\)'$/\1/p" | head -n 1
}

ctl_items() {	# control name -> one item per line
	amixer -c "$CARD_ID" sget "$1" 2>/dev/null |
		sed -n 's/^  Items: //p' | head -n 1 |
		grep -o "'[^']*'" | tr -d "'"
}

ctl_set_enum() {	# control name value; echoes amixer failure text
	amixer -c "$CARD_ID" cset name="$1" "$2" 2>&1
}

pcm_state() {	# pcm node name, e.g. pcm0p
	sed -n '1{s/^state: //;p;}' \
		"/proc/asound/$CARD_ID/$1/sub0/status" 2>/dev/null
}

pcm_hw_rate() {
	sed -n 's/^rate: \([0-9][0-9]*\).*/\1/p' \
		"/proc/asound/$CARD_ID/$1/sub0/hw_params" 2>/dev/null | head -n 1
}

pcm_owners() {	# pcm node name -> "none", "unknown", or "pid(s) ..."
	local node=$1 dir dev pids

	[ -n "$CARD_NUM" ] || { printf 'unknown\n'; return; }
	dir=${node: -1}
	dev=${node:3:1}
	have fuser || { printf 'unknown\n'; return; }
	pids=$(fuser "/dev/snd/pcmC${CARD_NUM}D${dev}${dir}" 2>/dev/null |
		tr -s '[:space:]' ' ' | sed 's/^ //; s/ $//')
	[ -n "$pids" ] || { printf 'none\n'; return; }
	printf 'pid(s) %s\n' "$pids"
}

DBG_DIR=
dbg_resolve() {
	local dev

	[ -n "$CARD_SYS" ] || return 1
	[ -d /sys/kernel/debug ] || return 1
	dev=$(readlink -f "$CARD_SYS/device" 2>/dev/null) || return 1
	DBG_DIR="/sys/kernel/debug/${dev##*/}"
	[ -r "$DBG_DIR/state" ] || return 1
	return 0
}

dbg_state_output() {
	printf '%s\n' "$1" | grep -m 1 '^state:' |
		sed -n 's/.*output \(Headphones\|Speakers\|Direct Stereo\).*/\1/p'
}

dbg_state_nid() {
	printf '%s\n' "$1" | grep -m 1 '^state:' |
		sed -n 's/.*nid \(0x[0-9a-fA-F]*\).*/\1/p'
}

dbg_pin_ctl() {	# state text nid
	printf '%s\n' "$1" | grep -E "cad1 nid $2 " |
		sed -n 's/.* ctl \([^ ]*\).*/\1/p' | head -n 1
}

pcm0_free() {
	local st owners

	[ -d "/proc/asound/$CARD_ID/pcm0p" ] || \
		{ PCM_WHY='PCM 0 is not registered'; return 1; }
	st=$(pcm_state pcm0p)
	[ "$st" = 'closed' ] || \
		{ PCM_WHY="PCM 0 state=$st"; return 1; }
	owners=$(pcm_owners pcm0p)
	if [ "$owners" != 'none' ] && [ "$owners" != 'unknown' ]; then
		PCM_WHY="PCM 0 held by $owners"
		return 1
	fi
	return 0
}

wait_running() {	# pcm node rate timeout-tenths
	local node=$1 want=$2 tries=$3 st rate i

	for i in $(seq 1 "$tries"); do
		st=$(pcm_state "$node")
		rate=$(pcm_hw_rate "$node")
		if [ "$st" = 'RUNNING' ] && [ "$rate" = "$want" ]; then
			return 0
		fi
		sleep 0.1
	done
	return 1
}

wait_stopped() {	# pcm node timeout-tenths
	local node=$1 tries=$2 st i

	for i in $(seq 1 "$tries"); do
		st=$(pcm_state "$node")
		case "$st" in
		XRUN|closed|SETUP|PREPARED) return 0 ;;
		esac
		sleep 0.1
	done
	return 1
}

wait_pid_gone() {	# pid timeout-tenths
	local pid=$1 tries=$2 i

	for i in $(seq 1 "$tries"); do
		kill -0 "$pid" >/dev/null 2>&1 || return 0
		sleep 0.1
	done
	return 1
}

# ---------------------------------------------------------------------------
# Control restore (best effort, also used by the EXIT trap)
# ---------------------------------------------------------------------------
restore_controls() {
	[ -n "$ORIG_OUT" ] || return 0
	# Re-enter Direct once so a remembered Direct Output pin can be restored;
	# then return to the original output. Outside Direct the write is stored
	# but does not drive the relay (review finding 7), so the round-trip is
	# still the only way to restore the pin the driver will use next.
	ctl_set_enum 'Output Select' 'Direct Stereo' >/dev/null 2>&1 || true
	if [ -n "$ORIG_DIRECT" ]; then
		ctl_set_enum 'Direct Output' "$ORIG_DIRECT" >/dev/null 2>&1 || true
	fi
	ctl_set_enum 'Output Select' "$ORIG_OUT" >/dev/null 2>&1 || true
}

# ---------------------------------------------------------------------------
# Test WAV generation
# ---------------------------------------------------------------------------
make_wav() {	# path rate seconds
	python3 - "$1" "$2" "$3" <<'PY'
import array
import math
import os
import sys
import wave

path, rate, seconds = sys.argv[1], int(sys.argv[2]), float(sys.argv[3])
frames = int(rate * seconds)
# 24 valid bits in a 32-bit container: put the value in the top 24 bits.
max24 = (1 << 23) - 1
amp = max24 // 20
fade = min(400, frames // 10)
step = 2.0 * math.pi * 440.0 / rate
samples = array.array('i')
for i in range(frames):
    if i < fade:
        env = i / fade
    elif i >= frames - fade:
        env = (frames - 1 - i) / fade
    else:
        env = 1.0
    v = int(amp * env * math.sin(step * i)) << 8
    samples.append(v)
    samples.append(v)
if sys.byteorder == 'big':
    samples.byteswap()
with wave.open(path, 'wb') as w:
    w.setnchannels(2)
    w.setsampwidth(4)
    w.setframerate(rate)
    w.writeframes(samples.tobytes())
assert os.path.getsize(path) > 44, path
PY
}

# ---------------------------------------------------------------------------
# Live round
# ---------------------------------------------------------------------------
# round NAME DIRECT_PIN TARGET
run_round() {
	local name=$1 direct_pin=$2 target=$3
	local aplay_log="$TMP/aplay-$name.log"
	local ctl_log cur st rc stopped switch_ok
	local text out_name nid front acm want_front want_acm

	sec "$name"
	if ! ctl_set_enum 'Output Select' 'Direct Stereo' >/dev/null 2>&1; then
		record FAIL "$name: select Direct Stereo" 'cset failed'
		return 1
	fi
	cur=$(ctl_get_enum 'Output Select')
	[ "$cur" = 'Direct Stereo' ] || {
		record FAIL "$name: select Direct Stereo" "Output Select='$cur'"
		return 1
	}
	record PASS "$name: select Direct Stereo"

	if ! ctl_set_enum 'Direct Output' "$direct_pin" >/dev/null 2>&1; then
		record FAIL "$name: Direct Output=$direct_pin" 'cset failed'
		return 1
	fi
	cur=$(ctl_get_enum 'Direct Output')
	[ "$cur" = "$direct_pin" ] || {
		record FAIL "$name: Direct Output=$direct_pin" \
			"Direct Output='$cur'"
		return 1
	}
	record PASS "$name: Direct Output=$direct_pin"

	APLAY_PID=
	aplay -q -D "hw:$CARD_ID,0" --period-size=1024 --buffer-size=16384 \
		"$TMP/192k.wav" >"$aplay_log" 2>&1 &
	APLAY_PID=$!
	if ! wait_running pcm0p 192000 40; then
		st=$(pcm_state pcm0p)
		rc=$(pcm_hw_rate pcm0p)
		record FAIL "$name: 192k stream runs in Direct" \
			"state=${st:-?}, rate=${rc:-?}"
		kill "$APLAY_PID" >/dev/null 2>&1 || true
		wait "$APLAY_PID" 2>/dev/null || true
		APLAY_PID=
		return 1
	fi
	if [ "$(ctl_get_enum 'Output Select')" != 'Direct Stereo' ]; then
		record FAIL "$name: Direct before the switch" \
			"Output Select='$(ctl_get_enum 'Output Select')'"
	fi
	record PASS "$name: 192k stream RUNNING in Direct"

	# This is the change under test. The old contract returned -EBUSY and
	# left Output Select at Direct Stereo.
	ctl_log=$(ctl_set_enum 'Output Select' "$target")
	rc=$?
	cur=$(ctl_get_enum 'Output Select')
	if [ "$rc" -eq 0 ] && [ "$cur" = "$target" ]; then
		switch_ok=1
		record PASS "$name: switch to $target while 192k is open" \
			"no EBUSY"
	else
		switch_ok=0
		record FAIL "$name: switch to $target while 192k is open" \
			"rc=$rc, Output Select='${cur:-?}', ${ctl_log:-no error text}"
	fi

	if wait_stopped pcm0p 40; then
		stopped=1
	else
		stopped=0
	fi
	# aplay must notice the forced XRUN and close; give it a moment even if
	# the proc state went to XRUN before the process exited.
	if [ -n "$APLAY_PID" ]; then
		if wait_pid_gone "$APLAY_PID" 40; then
			wait "$APLAY_PID" 2>/dev/null
			rc=$?
		else
			kill "$APLAY_PID" >/dev/null 2>&1 || true
			wait "$APLAY_PID" 2>/dev/null || true
			rc=124
			stopped=0
		fi
		APLAY_PID=
	else
		rc=0
	fi
	if [ "$stopped" -eq 1 ]; then
		record PASS "$name: held 192k stream stopped (XRUN/closed)" \
			"aplay rc=$rc"
	else
		record FAIL "$name: held 192k stream stopped (XRUN/closed)" \
			"aplay rc=$rc; the stream kept running"
	fi

	if [ "$switch_ok" -ne 1 ]; then
		record SKIP "$name: reopen at 96k on the new output" \
			'the switch itself failed'
		return 1
	fi

	# The recovery the driver promises: reopen at 96 kHz on the new output
	# and play a fresh stream to completion.
	aplay -q -D "hw:$CARD_ID,0" --period-size=1024 --buffer-size=8192 \
		"$TMP/96k.wav" >"$TMP/aplay-$name-96k.log" 2>&1 &
	APLAY_PID=$!
	if wait_running pcm0p 96000 40; then
		record PASS "$name: reopen at 96k reaches RUNNING"
	else
		st=$(pcm_state pcm0p)
		rc=$(pcm_hw_rate pcm0p)
		record FAIL "$name: reopen at 96k reaches RUNNING" \
			"state=${st:-?}, rate=${rc:-?}"
	fi
	# When debugfs is readable, cross-check the control against the real
	# processed DAC and relay pins: Output Select must describe the relay
	# that actually carries the stream.
	if [ "$target" = 'Headphones' ]; then
		want_front=0x0
		want_acm=0xc0
	else
		want_front=0x40
		want_acm=0x0
	fi
	if dbg_resolve && text=$(cat "$DBG_DIR/state" 2>/dev/null) &&
	   [ -n "$text" ]; then
		out_name=$(dbg_state_output "$text")
		nid=$(dbg_state_nid "$text")
		front=$(dbg_pin_ctl "$text" 0x0b)
		acm=$(dbg_pin_ctl "$text" 0x10)
		if [ "$out_name" = "$target" ] && [ "$nid" = '0x02' ] &&
		   [ "$front" = "$want_front" ] && [ "$acm" = "$want_acm" ]; then
			record PASS "$name: relay/DAC matches '$target'" \
				"nid=$nid, front=$front, ACM=$acm"
		else
			record FAIL "$name: relay/DAC matches '$target'" \
				"output=$out_name nid=$nid front=$front ACM=$acm (want front=$want_front ACM=$want_acm)"
		fi
	else
		record SKIP "$name: relay/DAC matches '$target'" \
			'debugfs state is root-only'
	fi
	cur=$(ctl_get_enum 'Output Select')
	if [ "$cur" = "$target" ]; then
		record PASS "$name: Output Select stays '$target' after recovery"
	else
		record FAIL "$name: Output Select stays '$target' after recovery" \
			"Output Select='${cur:-?}'"
	fi
	if wait "$APLAY_PID"; then
		record PASS "$name: 96k playback completes" 'aplay rc=0'
	else
		rc=$?
		record FAIL "$name: 96k playback completes" "aplay rc=$rc"
	fi
	APLAY_PID=
	return 0
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
find_card || {
	record FAIL "card '$CARD_ID' present" 'no matching /sys/class/sound/card*'
	say ''
	say "ZxR v4 Direct-exit test: $PASS passed, $FAIL failed, $SKIP skipped"
	exit 1
}
record PASS "card '$CARD_ID' present" "card $CARD_NUM"

drv=$(card_driver)
if [ "$drv" = "$DRIVER" ]; then
	record PASS "driver is $DRIVER"
else
	record FAIL "driver is $DRIVER" "found '${drv:-?}'"
fi

sec 'Control surface (read-only)'
if ! amixer -c "$CARD_ID" scontrols >/dev/null 2>&1; then
	record FAIL 'amixer can read the card controls'
else
	record PASS 'amixer can read the card controls'
fi

out_items=$(ctl_items 'Output Select')
if [ -n "$out_items" ]; then
	missing=
	for want in Headphones Speakers 'Direct Stereo'; do
		printf '%s\n' "$out_items" | grep -Fxq "$want" ||
			missing+=" $want"
	done
	if [ -z "$missing" ]; then
		record PASS 'Output Select has Headphones/Speakers/Direct Stereo'
	else
		record FAIL 'Output Select has Headphones/Speakers/Direct Stereo' \
			"missing:$missing (items: $(printf '%s' "$out_items" | tr '\n' ' '))"
	fi
else
	record FAIL 'Output Select exists' 'no enum items'
fi

direct_items=$(ctl_items 'Direct Output')
if [ -n "$direct_items" ]; then
	if printf '%s\n' "$direct_items" | grep -Fxq Headphones &&
	   printf '%s\n' "$direct_items" | grep -Fxq Speakers; then
		record PASS 'Direct Output has Headphones/Speakers'
	else
		record FAIL 'Direct Output has Headphones/Speakers' \
			"items: $(printf '%s' "$direct_items" | tr '\n' ' ')"
	fi
else
	record FAIL 'Direct Output exists' 'no enum items'
fi

[ -d "/proc/asound/$CARD_ID/pcm0p" ] &&
	record PASS 'PCM 0 (processed playback) registered' ||
	record FAIL 'PCM 0 (processed playback) registered'
[ -d "/proc/asound/$CARD_ID/pcm1p" ] &&
	record PASS 'PCM 1 (Direct-only playback) registered' ||
	record FAIL 'PCM 1 (Direct-only playback) registered'

if pcm0_free; then
	if have aplay; then
		head -c 8192 /dev/zero >"$TMP/hwprobe.raw" 2>/dev/null || true
		dump=$(timeout 5 aplay -q --dump-hw-params -D "hw:$CARD_ID,0" \
			-t raw -f S32_LE -r 96000 -c 2 "$TMP/hwprobe.raw" 2>&1)
		rates=$(printf '%s\n' "$dump" | sed -n 's/^RATE: \(.*\)$/\1/p' |
			head -n 1)
		if [ -z "$rates" ]; then
			record SKIP 'PCM 0 advertises 96k and 192k' \
				'RATE not shown by this alsa-utils'
		else
			rmin=$(printf '%s\n' "$rates" |
				sed -n 's/.*\[\([0-9][0-9]*\) [0-9][0-9]*\].*/\1/p')
			rmax=$(printf '%s\n' "$rates" |
				sed -n 's/.*\[[0-9][0-9]* \([0-9][0-9]*\)\].*/\1/p')
			if [ -z "$rmin" ]; then
				rmin=$rates
				rmax=$rates
			fi
			case "$rmin$rmax" in
			''|*[!0-9]*)
				record SKIP 'PCM 0 advertises 96k and 192k' \
					"unparsed RATE: $rates"
				;;
			*)
				if [ "$rmin" -le 96000 ] &&
				   [ "$rmax" -ge 96000 ] &&
				   [ "$rmin" -le 192000 ] &&
				   [ "$rmax" -ge 192000 ]; then
					record PASS 'PCM 0 advertises 96k and 192k' \
						"RATE: $rates"
				else
					record FAIL 'PCM 0 advertises 96k and 192k' \
						"RATE: $rates (need 96000 and 192000)"
				fi
				;;
			esac
		fi
	else
		record SKIP 'PCM 0 advertises 96k and 192k' 'aplay missing'
	fi
else
	record SKIP 'PCM 0 advertises 96k and 192k' "$PCM_WHY"
fi

if [ "$READ_ONLY" -eq 1 ]; then
	record SKIP 'live Direct-exit rounds' '--read-only'
else
	sec 'Live Direct-exit rounds'
	PCM_WHY=
	if ! pcm0_free; then
		record SKIP 'live Direct-exit rounds' \
			"$PCM_WHY; stop the user audio stack or close the player"
	else
		for tool in aplay amixer python3; do
			if ! have "$tool"; then
				record SKIP 'live Direct-exit rounds' "$tool missing"
				LIVE_TOOLS_OK=0
				break
			fi
			LIVE_TOOLS_OK=1
		done
		if [ "${LIVE_TOOLS_OK:-0}" -eq 1 ]; then
			ORIG_OUT=$(ctl_get_enum 'Output Select')
			ORIG_DIRECT=$(ctl_get_enum 'Direct Output')
			if [ -z "$ORIG_OUT" ]; then
				record SKIP 'live Direct-exit rounds' \
					'cannot read Output Select'
			else
				ORIG_SAVED=1
				make_wav "$TMP/192k.wav" 192000 6 &&
					make_wav "$TMP/96k.wav" 96000 2 &&
					record PASS 'test WAVs generated' \
						"$TMP/192k.wav, $TMP/96k.wav" ||
					record FAIL 'test WAVs generated' \
						'python3 wave write failed'
				if [ "${ORIG_DIRECT:-}" = 'Headphones' ]; then
					first_direct=Headphones
					first_target=Headphones
					second_direct=Speakers
					second_target=Headphones
				else
					first_direct=Speakers
					first_target=Speakers
					second_direct=Headphones
					second_target=Speakers
				fi
				run_round 'same-output' "$first_direct" "$first_target"
				run_round 'cross-output' "$second_direct" "$second_target"
			fi
		fi
	fi
fi

sec 'Hardware validation command'
say "  # PCM 0 must be free (stop PipeWire/PulseAudio first); run as the desktop user"
say "  amixer -c $CARD_ID cset name='Output Select' 'Direct Stereo'"
say "  amixer -c $CARD_ID cset name='Direct Output' Speakers"
say "  speaker-test -D hw:$CARD_ID,0 -c 2 -r 192000 -t sine &"
say "  sleep 1   # wait until /proc/asound/$CARD_ID/pcm0p/sub0/status is RUNNING"
say "  amixer -c $CARD_ID cset name='Output Select' Speakers   # must succeed, not EBUSY"
say "  wait %1   # the 192k stream must stop (XRUN), not keep playing"
say "  speaker-test -D hw:$CARD_ID,0 -c 2 -r 96000 -t sine -l 1"
say "  dmesg | tail   # \"ZxR: leaving Direct with a 192000 Hz stream on PCM 0\""

say ''
say "ZxR v4 Direct-exit test: $PASS passed, $FAIL failed, $SKIP skipped"
[ "$FAIL" -eq 0 ]
