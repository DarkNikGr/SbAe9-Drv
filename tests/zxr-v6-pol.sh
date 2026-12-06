#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# ZxR v6 polarity / PMR1 contract test.
#
# This test covers the controls and the boot write added in wave 6:
#
#   * Six per-speaker polarity invert switches, 0x96/0x29..0x2e:
#       Speaker Polarity Invert Front L/R, Center, Sub, Rear L/R Switch
#     The request positions come from the Windows playback table; the payload
#     (0.0 normal / 1.0 inverted) is a derived decode with one live SCP trace
#     still outstanding, so every control defaults to normal (off).
#
#   * PMR1 0x18b030 bit 4 (PDSNS) is set once at codec init by a
#     read-modify-write; bit 3 (SNSP) is left alone because the ZxR INF sets
#     PMR1_PDSNS=1. This is a boot register write, not a mixer control, so the
#     test checks the driver log line and asserts that no module parameter or
#     guessed mixer control was added.
#
#   * CenterEQ 0x96/0x20 is deliberately NOT exposed: the command is known but
#     the Above/Below value encoding is not. There must be no guessed enum.
#
# SAFETY: only mixer reads/writes and read-only log/sysfs checks. No PCM is
# opened, no module is reloaded, no register is written. Every mixer value is
# restored on exit (including after a failure). Toggling polarity can invert a
# speaker for a moment; do not run it while a critical recording is playing.
#
# Usage:
#   ./zxr-v6-pol.sh
#   ZXR_CARD_ID=ZxR ./zxr-v6-pol.sh
#   ZXR_EXPECT_FRESH_DEFAULTS=1 ./zxr-v6-pol.sh   # after a fresh bind
#   ./zxr-v6-pol.sh --help
#
# Exit status: 0 if no check failed (SKIP is not a failure), 1 otherwise.

set -u
set -o pipefail

PROG=${0##*/}
CARD_ID=${ZXR_CARD_ID:-ZxR}
MODULE=${ZXR_MODULE:-snd_hda_codec_creative_ae9}
EXPECT_FRESH=${ZXR_EXPECT_FRESH_DEFAULTS:-0}

PASS=0
FAIL=0
SKIP=0

readonly POLARITY_CONTROLS=(
	"Speaker Polarity Invert Front L Switch"
	"Speaker Polarity Invert Front R Switch"
	"Speaker Polarity Invert Center Switch"
	"Speaker Polarity Invert Sub Switch"
	"Speaker Polarity Invert Rear L Switch"
	"Speaker Polarity Invert Rear R Switch"
)

# Names a guessed CenterEQ control could plausibly use. None may exist.
readonly CENTER_CONTROLS=(
	"Front Center Position"
	"Front Center Channel Position"
	"Center Position"
	"Center EQ"
)

declare -a SAVED_NAMES=()
declare -A SAVED_VALUES=()

usage() {
	sed -n '2,34p' "$0" | sed 's/^# \{0,1\}//'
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
bool_value() { values "$1" | sed -n 's/^\(on\|off\).*$/\1/p'; }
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

set_bool() { amixer -c "$CARD_ID" cset name="$1" "$2" >/dev/null 2>&1; }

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

# The driver logs one "ZxR: PMR1 0x18b030 <old> -> <new> (PDSNS)" line per
# codec init. dmesg may be restricted; journalctl -k is the fallback.
pmr1_log_line() {
	local line=""

	if have dmesg; then
		line=$(dmesg 2>/dev/null |
			grep 'ZxR: PMR1 0x18b030' | tail -n 1)
	fi
	if [ -z "$line" ] && have journalctl; then
		line=$(journalctl -k -b 2>/dev/null |
			grep 'ZxR: PMR1 0x18b030' | tail -n 1)
	fi
	printf '%s\n' "$line"
}

printf 'ZxR v6 polarity / PMR1 test (%s)\n' "$(date '+%Y-%m-%d %H:%M:%S')"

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

sec "Per-speaker polarity invert"

for ctl in "${POLARITY_CONTROLS[@]}"; do
	check_bool "$ctl"
	check_bool_default "$ctl" off
done

for ctl in "${POLARITY_CONTROLS[@]}"; do
	cycle_bool "$ctl"
done

# The switch is stored on every output and only sent on Speakers, inside the
# muted speaker block, together with the levels, bass redirect and delays.
# There is no DSP read-back for 0x96/0x29..0x2e, so the live write is not
# asserted here; the hardware notes below describe the audible polarity check.
if has_ctl "Speaker Config"; then
	record PASS "Speaker Config still present" \
		"polarity block is sent with the speaker tuning"
else
	record FAIL "Speaker Config still present"
fi

sec "CenterEQ deliberately not exposed (unproven encoding)"

for ctl in "${CENTER_CONTROLS[@]}"; do
	if has_ctl "$ctl"; then
		record FAIL "$ctl absent" \
			"a CenterEQ enum appeared without a value mapping"
	else
		record PASS "$ctl absent" "documented gap; no guessed 0x96/0x20 value"
	fi
done

sec "PMR1 0x18b030 bit 4 (PDSNS)"

line=$(pmr1_log_line)
if [ -z "$line" ]; then
	record SKIP "PMR1 boot log line" \
		"not in the ring buffer; rebind the v6 module and rerun"
else
	note "$line"
	new=$(printf '%s\n' "$line" |
		sed -n 's/.*PMR1 0x18b030 .* -> \(0x[0-9a-fA-F][0-9a-fA-F]*\).*/\1/p')
	if [ -z "$new" ]; then
		record FAIL "PMR1 log line parsed" "$line"
	elif [ $((new & 16)) -ne 0 ]; then
		record PASS "PMR1 bit 4 set" "$new"
	else
		record FAIL "PMR1 bit 4 set" "read-back $new has PDSNS clear"
	fi
fi

params="/sys/module/$MODULE/parameters"
if [ -d "$params" ]; then
	if [ -e "$params/pmr1" ] || [ -e "$params/pmr1_pdsns" ]; then
		record FAIL "PMR1 is not a module parameter" \
			"a pmr1 option appeared in $params"
	else
		record PASS "PMR1 is not a module parameter" "boot write only"
	fi
else
	record SKIP "PMR1 is not a module parameter" \
		"$params is unavailable"
fi

sec "Hardware run notes"

say "  # Fresh bind: the codec init must log one line like"
say "  #   ZxR: PMR1 0x18b030 0x20 -> 0x30 (PDSNS)"
say "  # The second value must have bit 4 (0x10) set; bit 3 (0x08) is not"
say "  # programmed because the ZxR INF sets PMR1_PDSNS=1."
say "  sudo dmesg | grep 'ZxR: PMR1 0x18b030'"
say ""
say "  # Polarity is only sent on Speakers, inside the 0x96/0x3a mute, after"
say "  # the six level writes and before the six delay writes:"
say "  amixer -c $CARD_ID cset name='Output Select' Speakers"
say "  amixer -c $CARD_ID cset name='Speaker Config' 5.1"
say "  amixer -c $CARD_ID cset name='Speaker Polarity Invert Front L Switch' on"
say "  # Then play a polarity test tone and confirm the front-left cone moves"
say "  # inward on the first pulse. A live Windows SCP trace is still the"
say "  # missing proof for the 0.0/1.0 payload; do not treat the mixer"
say "  # round-trip above as proof of the DSP value."
say ""
say "  # CenterEQ: no control and no 0x96/0x20 write. A trace of the Windows"
say "  # Above Screen / Below Screen selection must decode the value first."

say ""
say "---------------------------------------------"
say "checks: $((PASS + FAIL + SKIP))  PASS: $PASS  FAIL: $FAIL  SKIP: $SKIP"
if [ "$FAIL" -eq 0 ]; then
	say "verdict: PASS (no check failed)"
	exit 0
fi
say "verdict: FAIL"
exit 1
