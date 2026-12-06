#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# ZxR v8 DBpro capture-rate test (O8).
#
# The DBpro capture converters are not 48 kHz-only:
#   PCM 3 optical in, codec 2 ADC 0x09
#   PCM 6 rear RCA in, codec 2 ADC 0x08
# The ZxR hardware read of ADC 0x08 AC_PAR_PCM is 0x000a05e4:
# 16/44.1/48/88.2/96/192 kHz.  The AE-9's codec-2 ADC 0x09 reads
# 0x000a05f0: the same set plus 32 kHz.  The driver therefore advertises
# 44.1/48/88.2/96 kHz on both inputs (48 kHz remains the Windows
# endpoint default; the DBpro optical link is specified to 96 kHz).
#
# This test:
#   1. dumps the ALSA hw-param range/format for PCM 3 and PCM 6;
#   2. opens each rate with a guarded arecord and checks that the stream
#      really moves;
#   3. SKIPs when the PCM is held by another app, the DBpro is absent, or
#      the captured data is all zero (no source connected).
#
# It never stops PipeWire, reloads a module or writes a mixer control.
# If the PCM is busy, stop the user audio stack yourself, e.g.
#   systemctl --user stop wireplumber pipewire pipewire-pulse
# and run the script again.
#
# Usage:
#   ./zxr-v8-dbpro-rates.sh
#   ZXR_CARD_ID=ZxR ./zxr-v8-dbpro-rates.sh
#   ./zxr-v8-dbpro-rates.sh --seconds 2
#   ./zxr-v8-dbpro-rates.sh --dump-only     # hw params only, no arecord
#   ./zxr-v8-dbpro-rates.sh --help
#
# Exit status: 0 if no check failed (SKIP is not a failure), 1 otherwise.

set -u
set -o pipefail

PROG=${0##*/}
CARD_ID=${ZXR_CARD_ID:-ZxR}
SECS=1
DUMP_ONLY=0
RATES=(44100 48000 88200 96000)

PASS=0
FAIL=0
SKIP=0
TMPDIR_RUN=
DBG_DIR=

usage() {
	sed -n '2,34p' "$0" | sed 's/^# \{0,1\}//'
	exit "${1:-0}"
}

case "${1:-}" in
-h|--help)
	usage 0
	;;
'')
	;;
--seconds)
	[ $# -ge 2 ] || usage 2
	SECS=$2
	shift
	case "$SECS" in
	''|*[!0-9]*|0)
		printf '%s: --seconds needs a positive integer\n' "$PROG" >&2
		exit 2
		;;
	esac
	;;
--dump-only)
	DUMP_ONLY=1
	;;
*)
	printf '%s: unknown argument: %s (see --help)\n' "$PROG" "$1" >&2
	exit 2
	;;
esac

say() { printf '%s\n' "$*"; }
sec() { printf '\n== %s ==\n' "$*"; }
note() { printf '         %s\n' "$*"; }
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
	[ -n "$TMPDIR_RUN" ] && rm -rf "$TMPDIR_RUN"
}
trap cleanup EXIT

pcm_status() {	# device
	printf '/proc/asound/%s/pcm%sc/sub0/status' "$CARD_ID" "$1"
}

pcm_state() {	# device
	local f

	f=$(pcm_status "$1")
	[ -r "$f" ] || return 1
	sed -n '1{s/^state: *//;p;}' "$f" | head -n 1
}

# A DBpro capture PCM is usable only when nothing else holds it.  A
# non-closed state is a clean SKIP, not a driver failure.
check_idle() {	# device label
	local dev=$1 label=$2 state

	state=$(pcm_state "$dev") || {
		record SKIP "$label present" "no /proc status; DBpro absent?"
		return 1
	}
	if [ "$state" != closed ]; then
		record SKIP "$label idle" "state $state (another app or PipeWire holds it)"
		return 1
	fi
	record PASS "$label idle" "state closed"
	return 0
}

dump_hw() {	# device label
	local dev=$1 label=$2 out rate_line fmt_line subfmt_line

	out=$(timeout --foreground 10 arecord --dump-hw-params \
		-D "hw:$CARD_ID,$dev" -f S32_LE -c 2 -r 48000 -d 1 \
		/dev/null 2>&1)
	if [ $? -ne 0 ]; then
		if printf '%s\n' "$out" | grep -qi 'busy\|resource'; then
			record SKIP "$label hw params" "device busy"
		else
			record FAIL "$label hw params" \
				"$(printf '%s\n' "$out" | tr '\n' ' ' | cut -c1-160)"
		fi
		return 1
	fi
	printf '%s\n' "$out" | sed 's/^/         /'
	rate_line=$(printf '%s\n' "$out" | sed -n 's/^RATE: *//p' | head -n 1)
	fmt_line=$(printf '%s\n' "$out" | sed -n 's/^FORMAT: *//p' | head -n 1)
	subfmt_line=$(printf '%s\n' "$out" | sed -n 's/^SUBFORMAT: *//p' | head -n 1)

	if printf '%s\n' "$fmt_line" | grep -q 'S32_LE' &&
	   { printf '%s\n' "$subfmt_line" | grep -q 'MSBITS_24' ||
	     printf '%s\n' "$subfmt_line" | grep -q 'STD'; }; then
		record PASS "$label format" \
			"S32_LE, subformat ${subfmt_line:-?} (24 valid bits)"
	else
		record FAIL "$label format" \
			"format ${fmt_line:-?} subformat ${subfmt_line:-?}"
	fi

	# The rate mask is not printed by dump-hw-params; the range tells us
	# the mask reached 44.1..96. Each discrete rate is opened below.
	if printf '%s\n' "$rate_line" | tr -d ' ' | grep -q '\[4410096000\]'; then
		record PASS "$label rate range" "[44100 96000]"
	else
		record FAIL "$label rate range" "got ${rate_line:-?}, want [44100 96000]"
	fi
	return 0
}

is_silent() {	# file
	od -An -v -tu1 "$1" 2>/dev/null |
		awk '{ for (i = 1; i <= NF; i++) if ($i != 0) found = 1 }
		     END { exit found ? 1 : 0 }'
}

capture_rate() {	# device label rate
	local dev=$1 label=$2 rate=$3
	local raw="$TMPDIR_RUN/pcm${dev}-${rate}.raw"
	local log="$TMPDIR_RUN/pcm${dev}-${rate}.log"
	local state rc

	state=$(pcm_state "$dev") || state=
	if [ -n "$state" ] && [ "$state" != closed ]; then
		record SKIP "$label $rate Hz" "busy (state $state)"
		return
	fi

	timeout --foreground $((SECS + 10)) arecord -q \
		-D "hw:$CARD_ID,$dev" -f S32_LE -c 2 -r "$rate" \
		-d "$SECS" -t raw "$raw" >"$log" 2>&1
	rc=$?

	if [ "$rc" -ne 0 ]; then
		if grep -qi 'busy\|resource' "$log"; then
			record SKIP "$label $rate Hz" "device busy"
		else
			record FAIL "$label $rate Hz" \
				"arecord rc $rc: $(tr '\n' ' ' < "$log" | cut -c1-140)"
		fi
		return
	fi

	if [ ! -s "$raw" ]; then
		record FAIL "$label $rate Hz" "arecord produced no data"
		return
	fi
	if is_silent "$raw"; then
		record SKIP "$label $rate Hz" \
			"captured silence (no source; $(stat -c %s "$raw") bytes)"
		return
	fi
	record PASS "$label $rate Hz" \
		"non-silent $(stat -c %s "$raw") bytes in ${SECS}s"
}

test_device() {	# device label source-example
	local dev=$1 label=$2 example=$3

	sec "$label (hw:$CARD_ID,$dev)"

	if [ ! -e "/proc/asound/$CARD_ID/pcm${dev}c" ]; then
		record SKIP "$label present" \
			"PCM $dev not registered (DBpro absent or no input descriptor)"
		return
	fi
	record PASS "$label present"

	check_idle "$dev" "$label" || return
	dump_hw "$dev" "$label" || return

	[ "$DUMP_ONLY" -eq 1 ] && return

	say "  source: $example"
	for rate in "${RATES[@]}"; do
		capture_rate "$dev" "$label" "$rate"
	done
}

printf 'ZxR v8 DBpro capture-rate test (%s)\n' "$(date '+%Y-%m-%d %H:%M:%S')"

sec "Preflight"

if ! have arecord; then
	record FAIL "arecord present" "alsa-utils is not installed"
	say ""
	say "verdict: FAIL (arecord is required)"
	exit 1
fi
record PASS "arecord present"

if [ ! -d "/proc/asound/$CARD_ID" ]; then
	record FAIL "card '$CARD_ID' present" \
		"check /proc/asound/cards and ZXR_CARD_ID"
	say ""
	say "verdict: FAIL (the ZxR driver is not bound or the id differs)"
	exit 1
fi
record PASS "card '$CARD_ID' present"

TMPDIR_RUN=$(mktemp -d "${TMPDIR:-/tmp}/zxr-dbpro-rates.XXXXXX") || {
	say "$PROG: cannot create a temporary directory" >&2
	exit 1
}

sec "Converter evidence (read-only)"

DBG_DIR=$(dirname "$(find /sys/kernel/debug -maxdepth 2 \
	-name playback_stream_format -print -quit 2>/dev/null)")
if [ -n "$DBG_DIR" ] && [ -d "$DBG_DIR" ]; then
	say "  debugfs: $DBG_DIR"
	if [ -w "$DBG_DIR/cmd" ]; then
		for nid in 0x08 0x09; do
			printf 'params 2 %s 0x0a' "$nid" > "$DBG_DIR/cmd" 2>/dev/null &&
				say "  ADC $nid AC_PAR_PCM: $(cat "$DBG_DIR/cmd")"
		done
	else
		note "run as root to read the converter rate lists:"
		note "echo 'params 2 0x08 0x0a' | sudo tee $DBG_DIR/cmd && sudo cat $DBG_DIR/cmd"
		note "echo 'params 2 0x09 0x0a' | sudo tee $DBG_DIR/cmd && sudo cat $DBG_DIR/cmd"
		note "expect 0x000a05e4 (RCA) and 0x000a05f0 (optical, AE-9 read)"
	fi
else
	note "debugfs ZxR directory not found; converter read skipped"
	note "expected AC_PAR_PCM: ADC 0x08 = 0x000a05e4, ADC 0x09 = 0x000a05f0"
fi

test_device 3 "DBpro optical in (PCM 3)" \
	"TOSLINK source, or hw:ZxR,4 output looped to the optical input"
test_device 6 "DBpro rear RCA in (PCM 6)" \
	"line-level source into the DBpro RCA L/R jacks"

sec "Summary"
say "  PASS $PASS  FAIL $FAIL  SKIP $SKIP"
if [ "$FAIL" -ne 0 ]; then
	say "verdict: FAIL"
	exit 1
fi
say "verdict: OK (SKIP means busy or no source; rerun with a source and"
say "               the audio stack released for the full rate set)"
exit 0
