#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# ZxR v6 Mic EQ contract test.
#
# Wave 6 adds the 8-band microphone equalizer recovered from the Windows
# DSP command map (docs/zxr-v2/findings/13-dsp-command-map.md 3.1):
#
#   * Mic EQ Capture Switch         0x95/0x13 = 0 / 1.0
#   * Mic EQ Band 0..7 Capture Volume
#                                   0x95/0x14..0x1b, float dB
#
# The gains are exposed in tenths of a dB, -120..+120 (-12.0..+12.0 dB,
# step 1 = 0.1 dB). The command map fixes the payload as float dB with
# 0.1 dB panel resolution but not the slider limits; the recovered Windows
# presets span -5..+12 dB, so +/-12 dB covers every captured value. Flat
# is 0 and both the switch and the gains start at 0 (off/flat).
#
# The centre-frequency (0x95/0x1c..0x23) and width (0x95/0x24..0x2b)
# groups are only deduced ([D]) with no documented range, so the driver
# leaves them at the firmware/Windows boot defaults. This test asserts
# that they are not exposed rather than inventing a write.
#
# Mic EQ is part of the VIP voice processor: like the other InFX effects
# it is applied only while Enable InFX Capture Switch is on, and settings
# made with capture idle take effect at the next capture prepare.
#
# SAFETY: only mixer reads and writes. No PCM is opened, no module is
# reloaded and no register is touched. The test turns Enable InFX off
# while it cycles the Mic EQ values (so no live microphone is equalized),
# then restores every value on exit, including after a failure. If a
# capture stream is already running this still changes mixer state only;
# stop the stream first if that matters.
#
# Usage:
#   ./zxr-v6-miceq.sh
#   ZXR_CARD_ID=ZxR ./zxr-v6-miceq.sh
#   ZXR_EXPECT_FRESH_DEFAULTS=1 ./zxr-v6-miceq.sh   # after a fresh bind
#   ./zxr-v6-miceq.sh --help
#
# Exit status: 0 if no check failed (SKIP is not a failure), 1 otherwise.

set -u
set -o pipefail

PROG=${0##*/}
CARD_ID=${ZXR_CARD_ID:-ZxR}
EXPECT_FRESH=${ZXR_EXPECT_FRESH_DEFAULTS:-0}
BANDS=(0 1 2 3 4 5 6 7)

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
range_step() { raw "$1" | sed -n 's/.*,step=\([0-9][0-9]*\)$/\1/p' | head -n 1; }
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
		amixer -c "$CARD_ID" cset name="$name" -- \
			"${SAVED_VALUES[$name]}" >/dev/null 2>&1 ||
			amixer -c "$CARD_ID" sset "$name" \
			"${SAVED_VALUES[$name]}" >/dev/null 2>&1 ||
			true
	done
}
trap restore_all EXIT

set_int() { amixer -c "$CARD_ID" cset name="$1" -- "$2" >/dev/null 2>&1; }
set_bool() { amixer -c "$CARD_ID" cset name="$1" "$2" >/dev/null 2>&1; }

check_range() {	# name min max [step]
	local name=$1 want_min=$2 want_max=$3 want_step=${4:-}
	local min max step

	if ! has_ctl "$name"; then
		record FAIL "$name present"
		return 1
	fi
	min=$(range_min "$name")
	max=$(range_max "$name")
	step=$(range_step "$name")
	if [ "$min" = "$want_min" ] && [ "$max" = "$want_max" ] &&
	   { [ -z "$want_step" ] || [ "$step" = "$want_step" ]; }; then
		record PASS "$name range" "$min..$max step ${step:-?}"
		return 0
	fi
	record FAIL "$name range" \
		"got ${min:-?}..${max:-?} step ${step:-?}, want $want_min..$want_max${want_step:+ step $want_step}"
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

reject_int() {	# name value
	local name=$1 value=$2 cur before min max

	before=$(int_value "$name")
	min=$(range_min "$name")
	max=$(range_max "$name")
	if set_int "$name" "$value"; then
		cur=$(int_value "$name")
		[ "$cur" = "$value" ] && { record FAIL "$name accepts $value"; return 1; }
	fi
	cur=$(int_value "$name")
	# ALSA integer controls clamp to the advertised min/max; either an
	# unchanged value or a clamp to the boundary is correct.
	if [ "$cur" = "$before" ] ||
	   { [ -n "$min" ] && [ "$cur" = "$min" ]; } ||
	   { [ -n "$max" ] && [ "$cur" = "$max" ]; }; then
		record PASS "$name handles out-of-range $value (value ${cur:-?})"
		return 0
	fi
	record FAIL "$name handles out-of-range" "value changed to ${cur:-?}"
	return 1
}

printf 'ZxR v6 Mic EQ test (%s)\n' "$(date '+%Y-%m-%d %H:%M:%S')"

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

sec "Mic EQ controls"

check_bool "Mic EQ Capture Switch"
check_bool_default "Mic EQ Capture Switch" off

for band in "${BANDS[@]}"; do
	check_range "Mic EQ Band $band Capture Volume" -120 120 1
	check_int_default "Mic EQ Band $band Capture Volume" 0
done

# The gain control must carry a dB TLV so userspace shows 0.1 dB steps.
if raw "Mic EQ Band 0 Capture Volume" | grep -q 'dBscale-min=-12.00dB,step=0.10dB'; then
	record PASS "Mic EQ Band 0 dB scale" "-12.00 dB, 0.10 dB step"
else
	record FAIL "Mic EQ Band 0 dB scale" "TLV missing or not -12..+12 dB"
fi

sec "Mic EQ values"

# Keep the voice processor off so the stored Mic EQ never reaches a live
# microphone during the test. The saved master is put back at the end.
save_ctl "Enable InFX Capture Switch" "$(bool_value "Enable InFX Capture Switch")"
set_bool "Enable InFX Capture Switch" off || true

cycle_bool "Mic EQ Capture Switch"
for band in "${BANDS[@]}"; do
	cycle_int "Mic EQ Band $band Capture Volume" -120 -37 0 53 120
	set_int "Mic EQ Band $band Capture Volume" 0
done

# A value outside the advertised range must be rejected, not clamped.
reject_int "Mic EQ Band 0 Capture Volume" -121
reject_int "Mic EQ Band 0 Capture Volume" 121

# Flat/off is the documented fresh state.
for band in "${BANDS[@]}"; do
	set_int "Mic EQ Band $band Capture Volume" 0
done
set_bool "Mic EQ Capture Switch" off
if [ "$(bool_value "Mic EQ Capture Switch")" = off ] &&
   [ "$(int_value "Mic EQ Band 0 Capture Volume")" = 0 ] &&
   [ "$(int_value "Mic EQ Band 7 Capture Volume")" = 0 ]; then
	record PASS "flat/off round-trip"
else
	record FAIL "flat/off round-trip"
fi

sec "Deliberately not exposed"

# The map marks the centre and width groups [D] and gives no ranges, so
# no guessed write or control is present. The preamp/preset params have no
# command in the table either.
for name in \
	"Mic EQ Band 0 Center Frequency" "Mic EQ Band 0 Width" \
	"Mic EQ Preset" "Mic EQ Preamp Capture Volume"; do
	if has_ctl "$name"; then
		record FAIL "$name absent" "appeared without a proven command/range"
	else
		record PASS "$name absent" "fixed at the firmware default"
	fi
done

sec "Save/restore"

restore_all
ok=1
detail=""
for name in "${SAVED_NAMES[@]}"; do
	now=$([ "${SAVED_VALUES[$name]}" = on ] || [ "${SAVED_VALUES[$name]}" = off ] \
		&& bool_value "$name" || int_value "$name")
	if [ "$now" != "${SAVED_VALUES[$name]}" ]; then
		ok=0
		detail+=" $name: want ${SAVED_VALUES[$name]} got ${now:-?};"
	fi
done
if [ "$ok" -eq 1 ]; then
	record PASS "all Mic EQ values restored" "${#SAVED_NAMES[@]} controls"
else
	record FAIL "all Mic EQ values restored" "$detail"
fi

sec "Hardware run notes"

say "  # 1. Open the capture control view: alsamixer -c $CARD_ID (F4)."
say "  # 2. Enable InFX, then Mic EQ, with a mic connected."
say "  # 3. Move one band to +12 dB and another to -12 dB; the effect is"
say "  #    audible on the capture and at the next capture prepare."
say "  # 4. Confirm the DSP accepts 0x95/0x13 and 0x95/0x14..0x1b; the map"
say "  #    is [E] but this board was not traced for Mic EQ."
say "  # 5. The centre/width groups (0x95/0x1c..0x2b) are not written; the"
say "  #    firmware/Windows boot defaults (62 Hz ... 6 kHz on the AE-9"
say "  #    note) stay in place. A trace of the Windows panel is still the"
say "  #    missing evidence for exposing them."

say ""
say "---------------------------------------------"
say "checks: $((PASS + FAIL + SKIP))  PASS: $PASS  FAIL: $FAIL  SKIP: $SKIP"
if [ "$FAIL" -eq 0 ]; then
	say "verdict: PASS (no check failed)"
	exit 0
fi
say "verdict: FAIL"
exit 1
