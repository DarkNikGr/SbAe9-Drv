#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# ZxR Direct relay/mute/EQ host A/B harness.
#
# Purpose: compare the original ZxR driver against the 3xHelix-fixed build
# for four review findings, on the real card, without playing audio:
#
#   A. Direct (Speakers) -> Output Select Headphones: the relay must be
#      re-driven for the new output (fixed) instead of being skipped because
#      the old Direct pin looked "already correct" (original).
#   B. Direct (Headphones) -> Output Select Speakers: same, other direction.
#   C. Master Playback Switch mute while in Direct: the Direct analog pin
#      must be parked (fixed); the DAC-amp mute alone does not reach Direct
#      (original).
#   D. Speaker EQ Switch on Headphones: no 0x96/0x1f DSP write (fixed); the
#      original sends it even though the speakers block is inactive.
#
# The script is an A/B aid, not a gate. Every expectation is printed as
# PASS, FAIL or INFO, and a completed run exits 0 even when an expectation
# FAILs. A refusal (wrong build, no card, no controls) exits 3; a restore
# that cannot be confirmed exits 4.
#
# WHAT "RELAY RE-DRIVEN" MEANS HERE
# GPIO pin state cannot be read back directly through ALSA or debugfs. The
# script therefore reports the observable pin/DAC readback and, when tracefs
# is available, counts the actual z_gpio_command() relay sequence. The final
# relay-click confirmation is a manual audible check; see the companion doc.
#
# SAFETY
#   * Default is --dry-run: prints the exact command sequence; writes nothing.
#   * --run writes only Output Select, Direct Output, Master Playback
#     Switch, Master Playback Volume and Speaker EQ Switch, and restores all
#     five at exit.
#   * No PCM is opened, no audio is played, no module is loaded or unloaded,
#     no driver source is touched, and no QEMU/VM is used.
#   * --run refuses unless the loaded srcversion matches --srcversion, or
#     --allow-any-build is given explicitly (the loaded value is printed).
#   * The optional tracefs kprobes are read-only observations of two driver
#     functions and are removed at exit.
#
# Usage:
#   tests/zxr-ab-direct.sh                    # dry run (default)
#   tests/zxr-ab-direct.sh --dry-run
#   sudo tests/zxr-ab-direct.sh --run --srcversion 2225EF9B95AD76B3D3075A1
#   sudo tests/zxr-ab-direct.sh --run --allow-any-build
#   sudo tests/zxr-ab-direct.sh --run --srcversion HEX --no-trace
#   ZXR_CARD_ID=ZxR tests/zxr-ab-direct.sh --dry-run
#   tests/zxr-ab-direct.sh --help
#
# Requirements for --run: amixer, the ZxR card, and (for the strongest
# evidence) root plus debugfs/tracefs. Missing debugfs or tracefs degrades
# the affected expectation to INFO; it never aborts the run.
#
# Exit status:
#   0  run completed (dry run, or --run with restore confirmed)
#   2  usage error
#   3  refused: wrong/unknown build, card or control missing, no saved state
#   4  run completed but the original mixer state could not be restored
#
set -u
set -o pipefail
export LC_ALL=C

PROG=${0##*/}
CARD=${ZXR_CARD_ID:-ZxR}
DRIVER=snd_hda_codec_creative

DRY_RUN=1
RUN=0
EXPECT_SRC=
ALLOW_ANY=0
USE_TRACE=1
OUT_OPT=
OUT=
CARD_NUM=
CARD_SYS=
DBG=
STATE_FILE=
ROUTE_FILE=

PASS=0
FAIL=0
INFO=0
ORIG_SAVED=0
RESTORE_DONE=0
ORIG_OUT=
ORIG_DIRECT=
ORIG_MSW=
ORIG_MVOL=
ORIG_EQ=
PRE_CONTENTS_SHA=

TRACE=
TRACE_INST=
TRACE_GPIO_OK=0
TRACE_SCP_OK=0
TRACE_ACTIVE=0

# Pin widget controls from the ZxR codec (see cards/z/zxr/zxr.h).
FRONT_NID=0x0b
ACM_HP_NID=0x10
AC_PINCTL_OUT_EN=0x40
AC_PINCTL_HP_EN=0x80

usage() {
	sed -n '2,/^set -u/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'
	exit "${1:-0}"
}

while [ $# -gt 0 ]; do
	case "$1" in
	-h|--help)
		usage 0
		;;
	--dry-run)
		DRY_RUN=1
		RUN=0
		;;
	--run)
		RUN=1
		DRY_RUN=0
		;;
	--srcversion)
		[ $# -ge 2 ] || { printf '%s: --srcversion needs a value\n' "$PROG" >&2; exit 2; }
		EXPECT_SRC=$2
		shift
		;;
	--srcversion=*)
		EXPECT_SRC=${1#--srcversion=}
		;;
	--allow-any-build)
		ALLOW_ANY=1
		;;
	--no-trace)
		USE_TRACE=0
		;;
	--out)
		[ $# -ge 2 ] || { printf '%s: --out needs a directory\n' "$PROG" >&2; exit 2; }
		OUT_OPT=$2
		shift
		;;
	--out=*)
		OUT_OPT=${1#--out=}
		;;
	--card)
		[ $# -ge 2 ] || { printf '%s: --card needs a name\n' "$PROG" >&2; exit 2; }
		CARD=$2
		shift
		;;
	--card=*)
		CARD=${1#--card=}
		;;
	*)
		printf '%s: unknown argument: %s (see --help)\n' "$PROG" "$1" >&2
		exit 2
		;;
	esac
	shift
done

# ---------------------------------------------------------------------------
# Output helpers
# ---------------------------------------------------------------------------
say() { printf '%s\n' "$*"; }
sec() { printf '\n== %s ==\n' "$*"; }
note() { printf '  %s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

record() {	# status name [detail]
	local status=$1 name=$2 detail=${3:-}

	case "$status" in
	PASS) PASS=$((PASS + 1)) ;;
	FAIL) FAIL=$((FAIL + 1)) ;;
	INFO) INFO=$((INFO + 1)) ;;
	esac
	if [ -n "$detail" ]; then
		printf '  [%s] %s (%s)\n' "$status" "$name" "$detail"
	else
		printf '  [%s] %s\n' "$status" "$name"
	fi
}

fatal() {	# message [exit]
	printf '%s: %s\n' "$PROG" "$1" >&2
	exit "${2:-3}"
}

show_cmd() {
	printf '    $'
	printf ' %q' "$@"
	printf '\n'
}

do_cmd() {
	if [ "$DRY_RUN" = 1 ]; then
		show_cmd "$@"
		return 0
	fi
	"$@"
}

# ---------------------------------------------------------------------------
# Mixer wrappers
# ---------------------------------------------------------------------------
mixer_cget() {	# control name -> cget text
	if [ "$DRY_RUN" = 1 ]; then
		show_cmd amixer -c "$CARD" cget name="$1"
		printf '<%s readback>\n' "$1"
		return 0
	fi
	amixer -c "$CARD" cget name="$1" 2>/dev/null
}

mixer_sget() {	# control name -> sget text
	if [ "$DRY_RUN" = 1 ]; then
		show_cmd amixer -c "$CARD" sget "$1"
		printf '<%s readback>\n' "$1"
		return 0
	fi
	amixer -c "$CARD" sget "$1" 2>/dev/null
}

mixer_cset_enum() {	# name value
	if [ "$DRY_RUN" = 1 ]; then
		show_cmd amixer -c "$CARD" cset name="$1" "$2"
		return 0
	fi
	amixer -c "$CARD" cset name="$1" "$2" >/dev/null 2>>"$OUT/cset.err"
}

mixer_cset_bool() {	# name on|off
	if [ "$DRY_RUN" = 1 ]; then
		show_cmd amixer -c "$CARD" cset name="$1" "$2"
		return 0
	fi
	amixer -c "$CARD" cset name="$1" "$2" >/dev/null 2>>"$OUT/cset.err"
}

mixer_cset_vol() {	# raw value, e.g. 90,90
	if [ "$DRY_RUN" = 1 ]; then
		show_cmd amixer -c "$CARD" cset name="Master Playback Volume" -- "$1"
		return 0
	fi
	amixer -c "$CARD" cset name="Master Playback Volume" -- "$1" \
		>/dev/null 2>>"$OUT/cset.err"
}

get_enum() {	# control name -> Item0 text
	mixer_sget "$1" | sed -n "s/^  Item0: '\(.*\)'$/\1/p" | head -n 1
}

get_values() {	# control name -> raw values line
	mixer_cget "$1" | sed -n 's/^  : values=//p' | head -n 1
}

get_bool() {	# control name -> on|off
	get_values "$1" | sed 's/,.*$//'
}

get_master_volume() {
	get_values 'Master Playback Volume'
}

cset_enum_check() {	# label name value
	if ! mixer_cset_enum "$2" "$3"; then
		record FAIL "$1" "amixer cset '$2' '$3' failed"
		return 1
	fi
	return 0
}

cset_bool_check() {	# label name on|off
	if ! mixer_cset_bool "$2" "$3"; then
		record FAIL "$1" "amixer cset '$2' '$3' failed"
		return 1
	fi
	return 0
}

# ---------------------------------------------------------------------------
# Card, debugfs and module identity
# ---------------------------------------------------------------------------
find_card() {
	local c id

	for c in /sys/class/sound/card[0-9]*; do
		[ -r "$c/id" ] || continue
		id=$(cat "$c/id" 2>/dev/null) || continue
		if [ "$id" = "$CARD" ]; then
			CARD_NUM=${c##*card}
			CARD_SYS=$c
			return 0
		fi
	done
	return 1
}

resolve_debugfs() {
	local dev

	[ -n "$CARD_SYS" ] || return 1
	[ -d /sys/kernel/debug ] || return 1
	dev=$(readlink -f "$CARD_SYS/device" 2>/dev/null) || return 1
	DBG="/sys/kernel/debug/${dev##*/}"
	[ -r "$DBG/state" ] || return 1
	STATE_FILE="$DBG/state"
	[ -r "$DBG/route" ] && ROUTE_FILE="$DBG/route"
	return 0
}

loaded_srcversion() {
	local v=

	[ -r /sys/module/$DRIVER/srcversion ] &&
		v=$(cat /sys/module/$DRIVER/srcversion 2>/dev/null)
	if [ -z "$v" ] && have modinfo; then
		v=$(modinfo -F srcversion "$DRIVER" 2>/dev/null | head -n 1)
	fi
	printf '%s\n' "$v"
}

# ---------------------------------------------------------------------------
# Debugfs state parsing
# ---------------------------------------------------------------------------
state_output() {	# state file -> Headphones|Speakers|Direct Stereo
	[ -r "$1" ] || return 0
	sed -n 's/.*output \(Headphones\|Speakers\|Direct Stereo\).*/\1/p' "$1" |
		head -n 1
}

expect_state_output() {	# name wanted state-file
	local name=$1 want=$2 file=$3

	if [ ! -r "$file" ]; then
		record INFO "$name" 'debugfs state not readable'
		return
	fi
	expect_eq "$name" "$want" "$(state_output "$file")"
}

pin_ctl() {	# state file nid -> 0x.... or empty
	[ -r "$1" ] || return 0
	sed -n "s/.* nid $2 .* ctl \(0x[0-9a-fA-F]*\).*/\1/p" "$1" |
		head -n 1
}

pin_read_failed() {	# state file nid
	[ -r "$1" ] || return 1
	grep -q "nid $2 .* ctl 0x[0-9a-fA-F]*[?]" "$1"
}

expect_pin_mode() {	# name state-file nid mask want
	local name=$1 file=$2 nid=$3 mask=$4 want=$5 ctl val

	# Callers pass arithmetic expansions, but accept literal 0x... too.
	mask=$((mask))
	want=$((want))
	if [ ! -r "$file" ]; then
		record INFO "$name" 'debugfs state not readable'
		return
	fi
	if pin_read_failed "$file" "$nid"; then
		record INFO "$name" "debugfs pin read failed"
		return
	fi
	ctl=$(pin_ctl "$file" "$nid")
	if [ -z "$ctl" ]; then
		record INFO "$name" "debugfs pin not present"
		return
	fi
	val=$((ctl & mask))
	if [ "$val" -eq "$want" ]; then
		record PASS "$name" "ctl $ctl"
	else
		record FAIL "$name" "ctl $ctl, wanted mask 0x$(printf '%x' "$mask") = 0x$(printf '%x' "$want")"
	fi
}

expect_eq() {	# name wanted got
	local name=$1 want=$2 got=$3

	if [ "$got" = "$want" ]; then
		record PASS "$name" "$got"
	else
		record FAIL "$name" "wanted '$want', got '${got:-<empty>}'"
	fi
}

# ---------------------------------------------------------------------------
# Snapshot capture
# ---------------------------------------------------------------------------
dbg_counters() {	# file
	[ -r "$1" ] || return 0
	grep -E '^(state|codecs|optical|DBpro):' "$1" || true
}

capture() {	# label
	local label=$1 f="$OUT/$1" ctl csha state_sha route_sha

	if [ "$DRY_RUN" = 1 ]; then
		printf '    $ amixer -c %q contents > %q\n' "$CARD" "$f.contents"
		printf '    $ sha256sum %q\n' "$f.contents"
		printf '    $ amixer -c %q cget name=... (the five controls) > %q\n' \
			"$CARD" "$f.cget"
		printf '    $ cat %q > %q  (when readable)\n' "$STATE_FILE" "$f.state"
		printf '    $ cat %q > %q  (when present)\n' "$ROUTE_FILE" "$f.route"
		note "capture $label: contents + cget + debugfs state/route digests"
		return 0
	fi

	amixer -c "$CARD" contents >"$f.contents" 2>&1 || \
		record FAIL "capture $label: amixer contents" "command failed"
	csha=$(sha256sum "$f.contents" 2>/dev/null | awk '{print $1}')
	{
		for ctl in 'Direct Output' 'Output Select' 'Master Playback Switch' \
			   'Master Playback Volume' 'Speaker EQ Switch'; do
			printf '### %s\n' "$ctl"
			amixer -c "$CARD" cget name="$ctl" 2>&1
			case "$ctl" in
			'Direct Output'|'Output Select')
				amixer -c "$CARD" sget "$ctl" 2>&1
				;;
			esac
		done
	} >"$f.cget" 2>&1

	printf '  capture %-12s contents sha256=%s\n' "$label" "${csha:-<none>}"
	if [ -n "$STATE_FILE" ] && [ -r "$STATE_FILE" ]; then
		cat "$STATE_FILE" >"$f.state" 2>&1
		state_sha=$(sha256sum "$f.state" 2>/dev/null | awk '{print $1}')
		printf '  capture %-12s state    sha256=%s\n' "$label" "${state_sha:-<none>}"
		dbg_counters "$f.state" | sed 's/^/    /'
	fi
	if [ -n "$ROUTE_FILE" ] && [ -r "$ROUTE_FILE" ]; then
		cat "$ROUTE_FILE" >"$f.route" 2>&1
		route_sha=$(sha256sum "$f.route" 2>/dev/null | awk '{print $1}')
		printf '  capture %-12s route    sha256=%s\n' "$label" "${route_sha:-<none>}"
	fi
}

# ---------------------------------------------------------------------------
# Optional tracefs probes
#
# Two kprobes observe driver functions for the steps where ALSA/debugfs
# cannot show the difference:
#   zxr_ab_gpio  z_gpio_command(chip, cmd)              -> relay sequence
#   zxr_ab_scp   creative_dsp_scp_send(chip, hdr, ...)  -> DSP module/request
#
# They are best-effort: any failure leaves the corresponding expectation at
# INFO with a manual-check note.
# ---------------------------------------------------------------------------
trace_setup() {
	[ "$USE_TRACE" = 1 ] || {
		note "tracefs probes disabled by --no-trace"
		return 0
	}
	if [ "$DRY_RUN" = 1 ]; then
		printf '    $ echo 0 > /sys/kernel/tracing/tracing_on\n'
		printf '    $ echo %q >> /sys/kernel/tracing/kprobe_events\n' \
			'p:zxr_ab_gpio z_gpio_command cmd=%si:x16'
		printf '    $ echo %q >> /sys/kernel/tracing/kprobe_events\n' \
			'p:zxr_ab_scp creative_dsp_scp_send hdr=%si:x32'
		printf '    $ mkdir -p /sys/kernel/tracing/instances/zxr_ab\n'
		printf '    $ echo 1 > /sys/kernel/tracing/instances/zxr_ab/events/kprobes/zxr_ab_gpio/enable\n'
		printf '    $ echo 1 > /sys/kernel/tracing/instances/zxr_ab/events/kprobes/zxr_ab_scp/enable\n'
		note "trace: would count relay GPIO commands and 0x96/0x1f DSP writes"
		return 0
	fi

	if [ "$(id -u)" -ne 0 ]; then
		note "tracefs unavailable (not root); relay/EQ write evidence will be INFO"
		return 0
	fi
	TRACE=
	for t in /sys/kernel/tracing /sys/kernel/debug/tracing; do
		if [ -w "$t/kprobe_events" ]; then
			TRACE=$t
			break
		fi
	done
	[ -n "$TRACE" ] || {
		note "tracefs unavailable; relay/EQ write evidence will be INFO"
		return 0
	}

	# Remove stale probes from an interrupted run, then add ours.
	echo '-:zxr_ab_gpio' >>"$TRACE/kprobe_events" 2>/dev/null || true
	echo '-:zxr_ab_scp' >>"$TRACE/kprobe_events" 2>/dev/null || true
	if echo 'p:zxr_ab_gpio z_gpio_command cmd=%si:x16' \
		>>"$TRACE/kprobe_events" 2>/dev/null; then
		TRACE_GPIO_OK=1
	fi
	if echo 'p:zxr_ab_scp creative_dsp_scp_send hdr=%si:x32' \
		>>"$TRACE/kprobe_events" 2>/dev/null; then
		TRACE_SCP_OK=1
	fi
	if [ "$TRACE_GPIO_OK" = 0 ] && [ "$TRACE_SCP_OK" = 0 ]; then
		note "tracefs probes could not be armed; write evidence will be INFO"
		return 0
	fi

	TRACE_INST="$TRACE/instances/zxr_ab"
	rm -rf "$TRACE_INST" 2>/dev/null || true
	mkdir -p "$TRACE_INST" 2>/dev/null || {
		note "tracefs instance unavailable; write evidence will be INFO"
		TRACE_INST=
		return 0
	}
	echo 0 >"$TRACE_INST/tracing_on" 2>/dev/null || true
	if [ "$TRACE_GPIO_OK" = 1 ]; then
		echo 1 >"$TRACE_INST/events/kprobes/zxr_ab_gpio/enable" 2>/dev/null ||
			TRACE_GPIO_OK=0
	fi
	if [ "$TRACE_SCP_OK" = 1 ]; then
		echo 1 >"$TRACE_INST/events/kprobes/zxr_ab_scp/enable" 2>/dev/null ||
			TRACE_SCP_OK=0
	fi
	[ "$TRACE_GPIO_OK" = 1 ] || [ "$TRACE_SCP_OK" = 1 ] || {
		note "tracefs event enable failed; write evidence will be INFO"
		return 0
	}
	note "tracefs probes armed (gpio=$TRACE_GPIO_OK scp=$TRACE_SCP_OK)"
}

trace_begin() {
	TRACE_ACTIVE=0
	[ "$USE_TRACE" = 1 ] || return 1
	if [ "$DRY_RUN" = 1 ]; then
		printf '    $ : > /sys/kernel/tracing/instances/zxr_ab/trace\n'
		printf '    $ echo 1 > /sys/kernel/tracing/instances/zxr_ab/tracing_on\n'
		TRACE_ACTIVE=1
		return 0
	fi
	[ -n "${TRACE_INST:-}" ] || return 1
	[ -d "$TRACE_INST" ] || return 1
	echo 0 >"$TRACE_INST/tracing_on" 2>/dev/null || return 1
	: >"$TRACE_INST/trace" 2>/dev/null || return 1
	echo 1 >"$TRACE_INST/tracing_on" 2>/dev/null || return 1
	TRACE_ACTIVE=1
	return 0
}

trace_end() {	# label
	local label=$1 rc=0

	[ "$USE_TRACE" = 1 ] || return 1
	if [ "$DRY_RUN" = 1 ]; then
		printf '    $ echo 0 > /sys/kernel/tracing/instances/zxr_ab/tracing_on\n'
		printf '    $ cp /sys/kernel/tracing/instances/zxr_ab/trace %q\n' \
			"$OUT/$label.trace"
		return 0
	fi
	rm -f "$OUT/$label.trace"
	if [ "$TRACE_ACTIVE" != 1 ] || [ -z "${TRACE_INST:-}" ] ||
	   [ ! -d "$TRACE_INST" ]; then
		TRACE_ACTIVE=0
		return 1
	fi
	TRACE_ACTIVE=0
	echo 0 >"$TRACE_INST/tracing_on" 2>/dev/null || true
	cp "$TRACE_INST/trace" "$OUT/$label.trace" 2>/dev/null || rc=1
	return "$rc"
}

trace_cleanup() {
	if [ -n "${TRACE_INST:-}" ] && [ -d "$TRACE_INST" ]; then
		echo 0 >"$TRACE_INST/tracing_on" 2>/dev/null || true
		rm -rf "$TRACE_INST" 2>/dev/null || true
	fi
	TRACE_INST=
	if [ -n "${TRACE:-}" ] && [ -w "$TRACE/kprobe_events" ]; then
		echo '-:zxr_ab_gpio' >>"$TRACE/kprobe_events" 2>/dev/null || true
		echo '-:zxr_ab_scp' >>"$TRACE/kprobe_events" 2>/dev/null || true
	fi
}

trace_gpio_has() {	# trace file command
	local f=$1 want=$2 v

	want=$((want))
	[ -r "$f" ] || return 1
	while IFS= read -r v; do
		[ -n "$v" ] || continue
		[ $((v)) -eq "$want" ] && return 0
	done < <(grep -o 'cmd=0x[0-9a-fA-F]*' "$f" | cut -d= -f2)
	return 1
}

trace_scp_eq_writes() {	# trace file -> count of 0x96/0x1f SET headers
	local f=$1 n=0 v

	[ -r "$f" ] || { printf '0\n'; return; }
	while IFS= read -r v; do
		[ -n "$v" ] || continue
		v=$((v))
		if [ $((v & 0xff)) -eq $((0x96)) ] &&
		   [ $(((v >> 17) & 0x7f)) -eq $((0x1f)) ]; then
			n=$((n + 1))
		fi
	done < <(grep -o 'hdr=0x[0-9a-fA-F]*' "$f" | cut -d= -f2)
	printf '%d\n' "$n"
}

# ---------------------------------------------------------------------------
# Mixer state restore
# ---------------------------------------------------------------------------
restore_original() {
	local ok=0 got

	[ "$DRY_RUN" = 0 ] || return 0
	[ "$ORIG_SAVED" = 1 ] || return 0
	[ "$RESTORE_DONE" = 1 ] && return 0
	RESTORE_DONE=1

	sec "Restore original mixer state"
	# Enter Direct once so Direct Output is writable on the original driver
	# too; then return to the saved output. The same sequence works when the
	# saved output already is Direct Stereo.
	mixer_cset_enum 'Output Select' 'Direct Stereo' ||
		record FAIL 'restore: enter Direct' 'cset failed'
	mixer_cset_enum 'Direct Output' "$ORIG_DIRECT" ||
		record FAIL 'restore: Direct Output' 'cset failed'
	mixer_cset_enum 'Output Select' "$ORIG_OUT" ||
		record FAIL 'restore: Output Select' 'cset failed'
	# Leaving Direct makes the driver point Direct Output at the new output.
	# The original driver refuses this put outside Direct (-EBUSY), which is
	# harmless because its saved pair is always consistent; the fixed driver
	# stores it, preserving a Direct pin that differed from Output Select.
	amixer -c "$CARD" cset name='Direct Output' "$ORIG_DIRECT" \
		>/dev/null 2>&1 || true
	mixer_cset_vol "$ORIG_MVOL" ||
		record FAIL 'restore: Master Playback Volume' 'cset failed'
	mixer_cset_bool 'Master Playback Switch' "$ORIG_MSW" ||
		record FAIL 'restore: Master Playback Switch' 'cset failed'
	mixer_cset_bool 'Speaker EQ Switch' "$ORIG_EQ" ||
		record FAIL 'restore: Speaker EQ Switch' 'cset failed'

	got=$(get_enum 'Output Select')
	[ "$got" = "$ORIG_OUT" ] || { record FAIL 'restore: Output Select readback' "got '${got:-<empty>}'"; ok=1; }
	got=$(get_enum 'Direct Output')
	[ "$got" = "$ORIG_DIRECT" ] || { record FAIL 'restore: Direct Output readback' "got '${got:-<empty>}'"; ok=1; }
	got=$(get_master_volume)
	[ "$got" = "$ORIG_MVOL" ] || { record FAIL 'restore: Master Playback Volume readback' "got '${got:-<empty>}'"; ok=1; }
	got=$(get_bool 'Master Playback Switch')
	[ "$got" = "$ORIG_MSW" ] || { record FAIL 'restore: Master Playback Switch readback' "got '${got:-<empty>}'"; ok=1; }
	got=$(get_bool 'Speaker EQ Switch')
	[ "$got" = "$ORIG_EQ" ] || { record FAIL 'restore: Speaker EQ Switch readback' "got '${got:-<empty>}'"; ok=1; }

	capture restore
	if [ "$ok" = 0 ]; then
		record PASS 'restore: five controls match the saved state' "$OUT/restore.contents"
	else
		record FAIL 'restore: five controls differ from the saved state' 'check the artifacts'
	fi
	return "$ok"
}

cleanup() {
	local rc=${1:-$?}

	trap - EXIT INT TERM
	trace_cleanup
	if [ "$DRY_RUN" = 0 ] && [ "$ORIG_SAVED" = 1 ] && [ "$RESTORE_DONE" = 0 ]; then
		restore_original || rc=4
	fi
	exit "$rc"
}
trap 'cleanup 130' INT
trap 'cleanup 143' TERM
trap cleanup EXIT

# ---------------------------------------------------------------------------
# Steps
# ---------------------------------------------------------------------------
step_a() {
	local trace_rc=1

	sec "Step A - Direct (Speakers) -> Output Select Headphones"
	note "fixed: leaving Direct re-drives the headphone relay; original: skips it"

	cset_enum_check 'A setup: Output Select=Speakers' 'Output Select' 'Speakers' || true
	cset_enum_check 'A setup: enter Direct Stereo' 'Output Select' 'Direct Stereo' || true
	cset_enum_check 'A setup: Direct Output=Speakers' 'Direct Output' 'Speakers' || true

	capture A-before
	if [ "$DRY_RUN" = 0 ]; then
		expect_eq 'A before: Output Select is Direct Stereo' 'Direct Stereo' "$(get_enum 'Output Select')"
		expect_eq 'A before: Direct Output is Speakers' 'Speakers' "$(get_enum 'Direct Output')"
	fi

	trace_begin || true
	cset_enum_check 'A action: Output Select=Headphones' 'Output Select' 'Headphones' || true
	trace_end A-gpio && trace_rc=0
	capture A-after

	[ "$DRY_RUN" = 1 ] && {
		note 'expect: Output Select=Headphones; Direct Output=Headphones (follows the new output)'
		note 'expect: state output Headphones; ACM HP pin OUT_EN|HP_EN; front pin off'
		note 'expect fixed: z_gpio_command 0x002,0x103,0x105 present; original: none'
		note 'manual: listen for the headphone relay click'
		return 0
	}

	expect_eq 'A Output Select readback' 'Headphones' "$(get_enum 'Output Select')"
	expect_eq 'A Direct Output readback' 'Headphones' "$(get_enum 'Direct Output')"
	expect_state_output 'A debugfs output' 'Headphones' "$OUT/A-after.state"
	expect_pin_mode 'A ACM HP pin active' "$OUT/A-after.state" "$ACM_HP_NID" \
		$((AC_PINCTL_OUT_EN | AC_PINCTL_HP_EN)) $((AC_PINCTL_OUT_EN | AC_PINCTL_HP_EN))
	expect_pin_mode 'A front pin off' "$OUT/A-after.state" "$FRONT_NID" \
		$((AC_PINCTL_OUT_EN)) 0
	expect_eq 'A Master Playback Switch unchanged' "$ORIG_MSW" "$(get_bool 'Master Playback Switch')"
	expect_eq 'A Master Playback Volume unchanged' "$ORIG_MVOL" "$(get_master_volume)"

	if [ "$TRACE_GPIO_OK" = 1 ] && [ "$trace_rc" = 0 ] &&
	   [ -r "$OUT/A-gpio.trace" ]; then
		if trace_gpio_has "$OUT/A-gpio.trace" 0x002 &&
		   trace_gpio_has "$OUT/A-gpio.trace" 0x105; then
			record PASS 'A relay re-driven on Direct->Headphones' 'z_gpio_command 0x002,0x103,0x105'
		else
			record FAIL 'A relay re-driven on Direct->Headphones' \
				'no 0x002/0x105 GPIO sequence; original driver skipped the relay'
		fi
	else
		record INFO 'A relay re-driven on Direct->Headphones' \
			'not observable (no tracefs); confirm the audible relay click manually'
	fi
}

step_b() {
	local trace_rc=1

	sec "Step B - Direct (Headphones) -> Output Select Speakers"
	note "fixed: leaving Direct re-drives the speaker relay; original: skips it"

	cset_enum_check 'B setup: Output Select=Headphones' 'Output Select' 'Headphones' || true
	cset_enum_check 'B setup: enter Direct Stereo' 'Output Select' 'Direct Stereo' || true
	cset_enum_check 'B setup: Direct Output=Headphones' 'Direct Output' 'Headphones' || true

	capture B-before
	if [ "$DRY_RUN" = 0 ]; then
		expect_eq 'B before: Output Select is Direct Stereo' 'Direct Stereo' "$(get_enum 'Output Select')"
		expect_eq 'B before: Direct Output is Headphones' 'Headphones' "$(get_enum 'Direct Output')"
	fi

	trace_begin || true
	cset_enum_check 'B action: Output Select=Speakers' 'Output Select' 'Speakers' || true
	trace_end B-gpio && trace_rc=0
	capture B-after

	[ "$DRY_RUN" = 1 ] && {
		note 'expect: Output Select=Speakers; Direct Output=Speakers (follows the new output)'
		note 'expect: state output Speakers; front pin OUT_EN; ACM HP pin off'
		note 'expect fixed: z_gpio_command 0x005,0x103,0x102 present; original: none'
		note 'manual: listen for the speaker relay click'
		return 0
	}

	expect_eq 'B Output Select readback' 'Speakers' "$(get_enum 'Output Select')"
	expect_eq 'B Direct Output readback' 'Speakers' "$(get_enum 'Direct Output')"
	expect_state_output 'B debugfs output' 'Speakers' "$OUT/B-after.state"
	expect_pin_mode 'B front pin active' "$OUT/B-after.state" "$FRONT_NID" \
		$((AC_PINCTL_OUT_EN)) $((AC_PINCTL_OUT_EN))
	expect_pin_mode 'B ACM HP pin off' "$OUT/B-after.state" "$ACM_HP_NID" \
		$((AC_PINCTL_OUT_EN | AC_PINCTL_HP_EN)) 0
	expect_eq 'B Master Playback Switch unchanged' "$ORIG_MSW" "$(get_bool 'Master Playback Switch')"
	expect_eq 'B Master Playback Volume unchanged' "$ORIG_MVOL" "$(get_master_volume)"

	if [ "$TRACE_GPIO_OK" = 1 ] && [ "$trace_rc" = 0 ] &&
	   [ -r "$OUT/B-gpio.trace" ]; then
		if trace_gpio_has "$OUT/B-gpio.trace" 0x005 &&
		   trace_gpio_has "$OUT/B-gpio.trace" 0x102; then
			record PASS 'B relay re-driven on Direct->Speakers' 'z_gpio_command 0x005,0x103,0x102'
		else
			record FAIL 'B relay re-driven on Direct->Speakers' \
				'no 0x005/0x102 GPIO sequence; original driver skipped the relay'
		fi
	else
		record INFO 'B relay re-driven on Direct->Speakers' \
			'not observable (no tracefs); confirm the audible relay click manually'
	fi
}

step_c() {
	sec "Step C - Master mute while in Direct (Headphones)"
	note "fixed: parks the Direct analog pin; original: only the DAC amp mute, wrong path"

	cset_enum_check 'C setup: Output Select=Headphones' 'Output Select' 'Headphones' || true
	cset_enum_check 'C setup: enter Direct Stereo' 'Output Select' 'Direct Stereo' || true
	cset_enum_check 'C setup: Direct Output=Headphones' 'Direct Output' 'Headphones' || true
	cset_bool_check 'C setup: unmute Master Playback Switch' 'Master Playback Switch' 'on' || true

	capture C-before
	if [ "$DRY_RUN" = 0 ]; then
		expect_eq 'C before: Output Select is Direct Stereo' 'Direct Stereo' "$(get_enum 'Output Select')"
		expect_eq 'C before: Master Playback Switch is on' 'on' "$(get_bool 'Master Playback Switch')"
	fi

	cset_bool_check 'C action: mute Master Playback Switch' 'Master Playback Switch' 'off' || true
	capture C-after

	[ "$DRY_RUN" = 1 ] && {
		note 'expect: Master Playback Switch=off; state output Direct Stereo'
		note 'expect fixed: ACM HP pin ctl loses OUT_EN/HP_EN; original: pin stays active'
		note 'expect: Master Playback Volume readback unchanged'
		note 'then unmute again so the pin should be reopened'
		cset_bool_check 'C action: unmute Master Playback Switch' 'Master Playback Switch' 'on' || true
		capture C-unmuted
		return 0
	}

	expect_eq 'C Master Playback Switch readback' 'off' "$(get_bool 'Master Playback Switch')"
	expect_state_output 'C debugfs output' 'Direct Stereo' "$OUT/C-after.state"
	expect_pin_mode 'C Direct pin muted' "$OUT/C-after.state" "$ACM_HP_NID" \
		$((AC_PINCTL_OUT_EN | AC_PINCTL_HP_EN)) 0
	expect_eq 'C Master Playback Volume unchanged' "$ORIG_MVOL" "$(get_master_volume)"

	cset_bool_check 'C action: unmute Master Playback Switch' 'Master Playback Switch' 'on' || true
	capture C-unmuted
	expect_eq 'C Master Playback Switch after unmute' 'on' "$(get_bool 'Master Playback Switch')"
	expect_pin_mode 'C Direct pin reopened' "$OUT/C-unmuted.state" "$ACM_HP_NID" \
		$((AC_PINCTL_OUT_EN | AC_PINCTL_HP_EN)) $((AC_PINCTL_OUT_EN | AC_PINCTL_HP_EN))
}

step_d() {
	local trace_rc=1

	sec "Step D - Speaker EQ Switch on Headphones"
	note "fixed: no 0x96/0x1f write on the headphones path; original: sends it"

	cset_enum_check 'D setup: Output Select=Headphones' 'Output Select' 'Headphones' || true
	cset_bool_check 'D setup: Speaker EQ Switch=off' 'Speaker EQ Switch' 'off' || true

	capture D-before
	if [ "$DRY_RUN" = 0 ]; then
		expect_eq 'D before: Output Select is Headphones' 'Headphones' "$(get_enum 'Output Select')"
		expect_eq 'D before: Speaker EQ Switch is off' 'off' "$(get_bool 'Speaker EQ Switch')"
	fi

	trace_begin || true
	cset_bool_check 'D action: Speaker EQ Switch=on' 'Speaker EQ Switch' 'on' || true
	trace_end D-scp && trace_rc=0
	capture D-after

	[ "$DRY_RUN" = 1 ] && {
		note 'expect: Speaker EQ Switch=on; Output Select stays Headphones'
		note 'expect fixed: 0 x 0x96/0x1f DSP writes; original: 1 x 0x96/0x1f'
		note 'expect: ACM HP pin state unchanged'
		return 0
	}

	expect_eq 'D Speaker EQ Switch readback' 'on' "$(get_bool 'Speaker EQ Switch')"
	expect_eq 'D Output Select unchanged' 'Headphones' "$(get_enum 'Output Select')"
	if [ -r "$OUT/D-before.state" ] && [ -r "$OUT/D-after.state" ]; then
		expect_eq 'D Direct pin state unchanged' \
			"$(pin_ctl "$OUT/D-before.state" "$ACM_HP_NID")" \
			"$(pin_ctl "$OUT/D-after.state" "$ACM_HP_NID")"
	else
		record INFO 'D Direct pin state unchanged' 'debugfs state not readable'
	fi

	if [ "$TRACE_SCP_OK" = 1 ] && [ "$trace_rc" = 0 ] &&
	   [ -r "$OUT/D-scp.trace" ]; then
		n=$(trace_scp_eq_writes "$OUT/D-scp.trace")
		if [ "$n" -eq 0 ]; then
			record PASS 'D no 0x96/0x1f write on Headphones' '0 SET headers observed'
		else
			record FAIL 'D no 0x96/0x1f write on Headphones' \
				"$n 0x96/0x1f SET header(s); original driver wrote the speakers block"
		fi
	else
		record INFO 'D no 0x96/0x1f write on Headphones' \
			'not observable (no tracefs and no debugfs SCP counter); confirm manually'
	fi
}

# ---------------------------------------------------------------------------
# Dry-run preflight
# ---------------------------------------------------------------------------
dry_preflight() {
	sec "Preflight (nothing is written in a dry run)"
	show_cmd amixer -c "$CARD" cget name='Direct Output'
	show_cmd amixer -c "$CARD" cget name='Output Select'
	show_cmd amixer -c "$CARD" cget name='Master Playback Switch'
	show_cmd amixer -c "$CARD" cget name='Master Playback Volume'
	show_cmd amixer -c "$CARD" cget name='Speaker EQ Switch'
	show_cmd cat /sys/module/$DRIVER/srcversion
	note "build gate: compare the loaded srcversion with '${EXPECT_SRC:-<none>}'"
	[ -n "$EXPECT_SRC" ] || \
		note "no --srcversion: --run would refuse unless --allow-any-build is given"
	show_cmd cat "$STATE_FILE"
	[ -n "$ROUTE_FILE" ] && show_cmd cat "$ROUTE_FILE"
	note "debugfs path is resolved from /sys/class/sound/card*/device"
	note "save the five original values; restore them in the EXIT trap"
	trace_setup
}

# ---------------------------------------------------------------------------
# Real preflight
# ---------------------------------------------------------------------------
real_preflight() {
	local loaded src ctl

	[ "$RUN" = 1 ] || fatal 'internal: real_preflight called without --run' 2
	have amixer || fatal 'amixer not found' 3

	find_card || fatal "card '$CARD' not found in /proc/asound (set ZXR_CARD_ID or --card)" 3

	for ctl in 'Direct Output' 'Output Select' 'Master Playback Switch' \
		   'Master Playback Volume' 'Speaker EQ Switch'; do
		amixer -c "$CARD" cget name="$ctl" >/dev/null 2>&1 ||
			fatal "control '$ctl' not found on card '$CARD' (not a ZxR?)" 3
	done

	loaded=$(loaded_srcversion)
	[ -n "$loaded" ] || fatal "module $DRIVER is not loaded; load the target build first" 3
	[ -r /sys/module/$DRIVER/srcversion ] ||
		fatal "module $DRIVER is not loaded (no /sys/module/$DRIVER/srcversion)" 3

	if [ -n "$EXPECT_SRC" ]; then
		src=$(printf '%s' "$loaded" | tr '[:lower:]' '[:upper:]')
		if [ "$src" != "$(printf '%s' "$EXPECT_SRC" | tr '[:lower:]' '[:upper:]')" ]; then
			say "Loaded srcversion:  $loaded"
			say "Expected srcversion: $EXPECT_SRC"
			fatal 'refusing --run: loaded module is not the expected build' 3
		fi
		record PASS 'build identity' "srcversion $loaded"
	elif [ "$ALLOW_ANY" = 1 ]; then
		record INFO 'build identity' "UNVERIFIED build, srcversion $loaded"
	else
		say "Loaded srcversion: $loaded"
		fatal 'refusing --run: pass --srcversion <value> to compare, or --allow-any-build to proceed explicitly' 3
	fi

	if resolve_debugfs; then
		record INFO 'debugfs' "$STATE_FILE${ROUTE_FILE:+, $ROUTE_FILE}"
	else
		record INFO 'debugfs' 'state/route not readable; pin readback expectations will be INFO'
	fi

	ORIG_OUT=$(get_enum 'Output Select')
	ORIG_DIRECT=$(get_enum 'Direct Output')
	ORIG_MSW=$(get_bool 'Master Playback Switch')
	ORIG_MVOL=$(get_master_volume)
	ORIG_EQ=$(get_bool 'Speaker EQ Switch')
	[ -n "$ORIG_OUT" ] && [ -n "$ORIG_DIRECT" ] && [ -n "$ORIG_MSW" ] &&
		[ -n "$ORIG_MVOL" ] && [ -n "$ORIG_EQ" ] ||
		fatal 'could not save the original mixer state; refusing to write' 3
	ORIG_SAVED=1

	record INFO 'original state' \
		"Output Select=$ORIG_OUT, Direct Output=$ORIG_DIRECT, Master=$ORIG_MSW/$ORIG_MVOL, Speaker EQ=$ORIG_EQ"

	amixer -c "$CARD" contents >"$OUT/preflight.contents" 2>&1 || true
	PRE_CONTENTS_SHA=$(sha256sum "$OUT/preflight.contents" 2>/dev/null | awk '{print $1}')
	record INFO 'original amixer contents digest' "${PRE_CONTENTS_SHA:-<none>}"

	trace_setup
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
main() {
	local base

	if [ "$DRY_RUN" = 1 ]; then
		OUT=${OUT_OPT:-${ZXR_AB_TMPDIR:-/tmp/opencode}/zxr-ab-dry-run}
		# Descriptive placeholders so the planned capture commands are
		# printed without ever touching the real paths.
		STATE_FILE='/sys/kernel/debug/PCI_NAME/state'
		ROUTE_FILE='/sys/kernel/debug/PCI_NAME/route'
		say "ZxR Direct relay/mute/EQ A/B harness (DRY RUN)"
		say "  card:       $CARD"
		say "  expected:   ${EXPECT_SRC:-<not checked in dry run>}"
		say "  artifacts:  $OUT (would be created on --run)"
		say "  trace:      $([ "$USE_TRACE" = 1 ] && echo 'best-effort kprobes' || echo 'disabled')"
		dry_preflight
		step_a
		step_b
		step_c
		step_d
		sec "Restore original mixer state (planned)"
		show_cmd amixer -c "$CARD" cset name='Output Select' 'Direct Stereo'
		show_cmd amixer -c "$CARD" cset name='Direct Output' '<saved Direct Output>'
		show_cmd amixer -c "$CARD" cset name='Output Select' '<saved Output Select>'
		show_cmd amixer -c "$CARD" cset name='Direct Output' '<saved Direct Output>' '(best effort; ignored on the original driver outside Direct)'
		show_cmd amixer -c "$CARD" cset name='Master Playback Volume' -- '<saved volume>'
		show_cmd amixer -c "$CARD" cset name='Master Playback Switch' '<saved switch>'
		show_cmd amixer -c "$CARD" cset name='Speaker EQ Switch' '<saved EQ>'
		note 'then read the five controls back and compare with the preflight snapshot'
		capture restore
		capture final
		note 'compare final.contents sha256 with preflight.contents; report PASS/INFO'
		say ''
		say "Summary: PASS=0 FAIL=0 INFO=0 (dry run)"
		say "RESULT: DRY RUN COMPLETE - 0 mixer writes, 0 tracefs writes, 0 audio"
		return 0
	fi

	base=${ZXR_AB_TMPDIR:-/tmp/opencode}
	if [ -n "$OUT_OPT" ]; then
		OUT=$OUT_OPT
		mkdir -p "$OUT" || fatal "cannot create $OUT" 3
	else
		mkdir -p "$base" 2>/dev/null || true
		OUT=$(mktemp -d "$base/zxr-ab-direct.XXXXXX") ||
			fatal 'cannot create a temporary directory' 3
	fi

	say "ZxR Direct relay/mute/EQ A/B harness"
	say "  card:      $CARD"
	say "  artifacts: $OUT"

	: >"$OUT/cset.err"
	real_preflight

	step_a
	step_b
	step_c
	step_d

	if restore_original; then
		:
	else
		RESTORE_RC=4
	fi

	capture final
	if [ -n "$PRE_CONTENTS_SHA" ]; then
		local post_sha
		post_sha=$(sha256sum "$OUT/final.contents" 2>/dev/null | awk '{print $1}')
		if [ "$post_sha" = "$PRE_CONTENTS_SHA" ]; then
			record PASS 'amixer contents digest restored' "$post_sha"
		else
			record INFO 'amixer contents digest differs from preflight' \
				"pre=$PRE_CONTENTS_SHA post=${post_sha:-<none>} (other clients may have changed controls)"
		fi
	fi

	say ''
	say "Summary: PASS=$PASS FAIL=$FAIL INFO=$INFO"
	say "Artifacts: $OUT"
	if [ "${RESTORE_RC:-0}" -ne 0 ]; then
		say 'RESULT: RUN COMPLETE, but restore could not be confirmed - check the artifacts'
		return 4
	fi
	say 'RESULT: RUN COMPLETE (expectations are reported, not enforced; this is an A/B aid)'
	return 0
}

main
