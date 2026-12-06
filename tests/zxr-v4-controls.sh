#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# ZxR v4 Windows-panel controls contract test.
#
# This test covers the three controls added in wave 4 from the Windows
# control-panel evidence:
#
#   * Mic Monitor Playback Volume (0..100, default 100)
#       Windows BAML "Mic Monitoring Volume" / sldrMicMonitoring. The DSP's
#       0x37/0x08 and 0x37/0x10 loopbacks are proven at 0 (full mix) and
#       1.0 (off); the level scales that value and the existing switch still
#       gates it.
#   * Bass Redirect Sub Boost Switch (off/on, default off)
#       Windows Bass Management "Subwoofer Gain" checkbox
#       (eParamBassManagement_SubwooferBoost); 0x96/0x1e = 0 / 1.0. It is
#       applied only when bass redirection is on and the layout has an LFE.
#   * Speaker EQ Switch (off/on, default off)
#       The proven 0x96/0x1f bypass bit (0 = bypass). The Windows
#       "Fine-tuned for" curves are not in the extracted data, so there is
#       deliberately no preset selector.
#
# It also asserts that the non-proven controls were NOT invented: there is
# no Speaker EQ preset/curve control, and the Mic EQ frequency/width groups
# (0x95/0x1c..0x2b, only deduced and without documented ranges) are absent.
# The Mic EQ switch and gains themselves were added in wave 6 from the
# recovered command map; tests/zxr-v6-miceq.sh covers them. Those remain
# documented in docs/zxr-v2/findings/12-v4-controls.md and 13-dsp-command-map.md.
#
# SAFETY: only mixer reads and writes. No PCM is opened, no module is
# reloaded, no register is touched, and every value is restored on exit
# (including after a failure). Toggling Speaker EQ or the sub boost can
# briefly change the output; the mic monitor is left in its original state.
#
# Usage:
#   ./zxr-v4-controls.sh
#   ZXR_CARD_ID=ZxR ./zxr-v4-controls.sh
#   ZXR_EXPECT_FRESH_DEFAULTS=1 ./zxr-v4-controls.sh   # after a fresh bind
#   ./zxr-v4-controls.sh --help
#
# Exit status: 0 if no check failed (SKIP is not a failure), 1 otherwise.

set -u
set -o pipefail

PROG=${0##*/}
CARD_ID=${ZXR_CARD_ID:-ZxR}
EXPECT_FRESH=${ZXR_EXPECT_FRESH_DEFAULTS:-0}

PASS=0
FAIL=0
SKIP=0

declare -a SAVED_NAMES=()
declare -A SAVED_VALUES=()

usage() {
	sed -n '2,42p' "$0" | sed 's/^# \{0,1\}//'
	exit "${1:-0}"
}

case "${1:-}" in
-h|--help) usage 0 ;;
'') ;;
*) printf '%s: unknown argument: %s (see --help)\n' "$PROG" "$1" >&2; exit 2 ;;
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

raw() { amixer -c "$CARD_ID" cget name="$1" 2>/dev/null; }
values() { raw "$1" | sed -n 's/^  : values=//p' | head -n 1; }
int_value() {
	values "$1" | sed -n 's/^\(-\{0,1\}[0-9][0-9]*\)\(,.*\)\{0,1\}$/\1/p'
}
bool_value() { values "$1" | sed -n 's/^\(on\|off\).*$/\1/p'; }
range_min() { raw "$1" | sed -n 's/.*,min=\(-\{0,1\}[0-9][0-9]*\),max=.*/\1/p' | head -n 1; }
range_max() { raw "$1" | sed -n 's/.*,min=.*,max=\(-\{0,1\}[0-9][0-9]*\),step=.*/\1/p' | head -n 1; }
has_ctl() { raw "$1" >/dev/null 2>&1; }

save_ctl() {	# name value
	local name=$1 value=$2
	[ -n "$value" ] || return 1
	[ -n "${SAVED_VALUES[$name]+x}" ] && return 0
	SAVED_NAMES+=("$name")
	SAVED_VALUES["$name"]=$value
}

restore_all() {
	local name
	for name in "${SAVED_NAMES[@]}"; do
		amixer -c "$CARD_ID" cset name="$name" \
			"${SAVED_VALUES[$name]}" >/dev/null 2>&1 ||
			amixer -c "$CARD_ID" sset "$name" \
			"${SAVED_VALUES[$name]}" >/dev/null 2>&1 ||
			true
	done
}
trap restore_all EXIT

set_int() { amixer -c "$CARD_ID" cset name="$1" "$2" >/dev/null 2>&1; }
set_bool() { amixer -c "$CARD_ID" cset name="$1" "$2" >/dev/null 2>&1; }

check_range() {	# name min max
	local name=$1 want_min=$2 want_max=$3
	local min max

	if ! has_ctl "$name"; then
		record FAIL "$name present"
		return 1
	fi
	min=$(range_min "$name")
	max=$(range_max "$name")
	if [ "$min" = "$want_min" ] && [ "$max" = "$want_max" ]; then
		record PASS "$name range" "$min..$max"
		return 0
	fi
	record FAIL "$name range" "got ${min:-?}..${max:-?}, want $want_min..$want_max"
	return 1
}

check_bool_default() {	# name want
	local name=$1 want=$2 cur

	cur=$(bool_value "$name")
	if [ -z "$cur" ]; then
		record FAIL "$name readable"
		return 1
	fi
	if [ "$EXPECT_FRESH" != 1 ]; then
		record PASS "$name readable" "current $cur; fresh default should be $want"
		return 0
	fi
	if [ "$cur" = "$want" ]; then
		record PASS "$name fresh default" "$cur"
		return 0
	fi
	record FAIL "$name fresh default" "got $cur, want $want"
	return 1
}

check_bool() {	# name
	local name=$1

	if ! has_ctl "$name"; then
		record FAIL "$name present"
		return 1
	fi
	if raw "$name" | grep -q 'type=BOOLEAN' && [ -n "$(bool_value "$name")" ]; then
		record PASS "$name is a switch"
		return 0
	fi
	record FAIL "$name is a switch" "not a readable BOOLEAN control"
	return 1
}

check_int_default() {	# name want
	local name=$1 want=$2 cur

	cur=$(int_value "$name")
	if [ -z "$cur" ]; then
		record FAIL "$name readable"
		return 1
	fi
	if [ "$EXPECT_FRESH" != 1 ]; then
		record PASS "$name readable" "current $cur; fresh default should be $want"
		return 0
	fi
	if [ "$cur" = "$want" ]; then
		record PASS "$name fresh default" "$cur"
		return 0
	fi
	record FAIL "$name fresh default" "got $cur, want $want"
	return 1
}

cycle_int() {	# name values...
	local name=$1 cur i ok=1 detail=""
	shift

	save_ctl "$name" "$(int_value "$name")"
	for i in "$@"; do
		set_int "$name" "$i" || ok=0
		cur=$(int_value "$name")
		[ "$cur" = "$i" ] || { ok=0; detail+=" wanted $i got ${cur:-?};"; }
	done
	if [ "$ok" -eq 1 ]; then
		record PASS "$name round-trip" "$*"
		return 0
	fi
	record FAIL "$name round-trip" "$detail"
	return 1
}

cycle_bool() {	# name
	local name=$1 cur ok=1 detail=""

	save_ctl "$name" "$(bool_value "$name")"
	set_bool "$name" on || ok=0
	cur=$(bool_value "$name")
	[ "$cur" = on ] || { ok=0; detail+=" on -> ${cur:-?};"; }
	set_bool "$name" off || ok=0
	cur=$(bool_value "$name")
	[ "$cur" = off ] || { ok=0; detail+=" off -> ${cur:-?};"; }
	if [ "$ok" -eq 1 ]; then
		record PASS "$name on/off" "restored after the cycle"
		return 0
	fi
	record FAIL "$name on/off" "$detail"
	return 1
}

printf 'ZxR v4 Windows-panel controls test (%s)\n' "$(date '+%Y-%m-%d %H:%M:%S')"

sec "Preflight"

if ! have amixer; then
	record FAIL "amixer present" "alsa-utils is not installed"
	say ""
	say "verdict: FAIL (amixer is required)"
	exit 1
fi
record PASS "amixer present"

if ! amixer -c "$CARD_ID" scontrols >/dev/null 2>&1; then
	record FAIL "card '$CARD_ID' has a mixer"
	note "see: cat /proc/asound/cards; lsmod | grep creative"
	say ""
	say "verdict: FAIL (the ZxR driver is not bound or the id differs)"
	exit 1
fi
record PASS "card '$CARD_ID' has a mixer"

sec "Controls added in wave 4"

check_range "Mic Monitor Playback Volume" 0 100
check_int_default "Mic Monitor Playback Volume" 100
check_bool "Bass Redirect Sub Boost Switch"
check_bool_default "Bass Redirect Sub Boost Switch" off
check_bool "Speaker EQ Switch"
check_bool_default "Speaker EQ Switch" off

if has_ctl "Mic Monitor Playback Switch"; then
	record PASS "existing Mic Monitor Playback Switch still present"
else
	record FAIL "existing Mic Monitor Playback Switch still present"
fi

sec "Mic monitor level"

# The switch gates every value: keep the monitor off while the level is
# cycled so this section never adds the mic to the output.
save_ctl "Mic Monitor Playback Switch" "$(bool_value "Mic Monitor Playback Switch")"
set_bool "Mic Monitor Playback Switch" off
sleep 0.1
cycle_int "Mic Monitor Playback Volume" 0 50 100 37
set_int "Mic Monitor Playback Volume" 100
set_bool "Mic Monitor Playback Switch" \
	"${SAVED_VALUES["Mic Monitor Playback Switch"]:-off}"

sec "Subwoofer gain"

# 0x96/0x1e is only sent for a speaker route with bass redirection on and an
# LFE layout. The stored control is valid on every route; the readback check
# below therefore works everywhere, and the DSP write is exercised by the
# hardware run notes at the end.
cycle_bool "Bass Redirect Sub Boost Switch"

sec "Speaker EQ enable/bypass"

# 0x96/0x1f = 0 is the boot bypass. The switch adds the proven enable value
# 1.0; no speaker-type curve is written because none was extracted.
cycle_bool "Speaker EQ Switch"

sec "Deliberately not added (unproven)"

# Mic EQ: the switch and the eight band gains now exist (wave 6, recovered
# 0x95/0x13 and 0x95/0x14..0x1b). Only the unproven centre-frequency and
# width groups remain absent; their DSP commands are deduced ([D]) and have
# no documented ranges, so no guessed write exists. The v6 test covers the
# implemented controls.
if has_ctl "Mic EQ Band 0 Center Frequency" || has_ctl "Mic EQ Band 0 Width"; then
	record FAIL "Mic EQ frequency/width absent" \
		"a control appeared without a proven command/range"
else
	record PASS "Mic EQ frequency/width absent" \
		"documented gap; firmware defaults left in place"
fi

# Speaker EQ curves: the extracted SoundCorePresets XML has no SpeakerEQ
# block, so only the bypass bit is exposed.
if has_ctl "Speaker EQ Preset" || has_ctl "Fine-tuned for"; then
	record FAIL "Speaker EQ preset absent" \
		"a curve selector appeared without extracted curves"
else
	record PASS "Speaker EQ preset absent" "documented gap; bypass bit only"
fi

sec "Hardware run notes"

say "  # Stored values (fresh bind): Mic Monitor Volume 100, Sub Boost off,"
say "  # Speaker EQ off.  A DSP-side check of 0x96/0x1e needs Speakers +"
say "  # Bass Redirect on + 2.1/4.1/5.1:"
say "  amixer -c $CARD_ID cset name='Speaker Config' 5.1"
say "  amixer -c $CARD_ID sset 'Bass Redirect Switch' on"
say "  amixer -c $CARD_ID sset 'Bass Redirect Sub Boost Switch' on"
say "  # then a 40-80 Hz tone and compare the sub level with the switch off."
say ""
say "  # Speaker EQ has no curve selector; toggling it on its own may be"
say "  # inaudible or apply the firmware default.  Do not treat that as proof"
say "  # of the Windows 'Fine-tuned for' presets."
say ""
say "  # Mic Monitor level: the DSP loopback is proven at 0 (full) and 1.0"
say "  # (off); intermediate values are a linear driver scale.  Check with a"
say "  # mic connected and the monitor switch on."

say ""
say "---------------------------------------------"
say "checks: $((PASS + FAIL + SKIP))  PASS: $PASS  FAIL: $FAIL  SKIP: $SKIP"
if [ "$FAIL" -eq 0 ]; then
	say "verdict: PASS (no check failed)"
	exit 0
fi
say "verdict: FAIL"
exit 1
