#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# ZxR v8 Master Playback Switch contract test.
#
# Wave 8 adds the Windows panel's Master Playback switch (P2-15) as a
# read-write ALSA BOOLEAN control:
#
#   * Master Playback Switch (on = unmuted, off = muted)
#       Mutes both Master channels with the DAC amp mute bit in the same
#       SET_AMP_GAIN_MUTE path that Master Playback Volume uses. It is not a
#       DSP request and it does not change the stored volume, so unmuting or
#       an output change re-sends the same level.
#
#   * Master Playback Volume is unchanged: 0..90 (0x5a, 0 dB at 90 with
#       -90..0 dB in 1 dB steps) and still the same control.
#
#   * The new switch is registered after every existing control, so no
#       existing mixer numid moves.
#
# Direct Stereo has no hardware volume (converter 0x06), so Master Playback
# Volume keeps that scope. The switch is different: review finding 2 made it
# park the Direct analog pin too, so Master off also silences Direct.
#
# SAFETY: only mixer reads and writes. No PCM is opened, no module is
# reloaded, no register is touched, and every value is saved and restored on
# exit (including after a failure). Do not run it while critical audio is
# playing: toggling the switch can briefly mute the output.
#
# Usage:
#   ./zxr-v8-master.sh
#   ZXR_CARD_ID=ZxR ./zxr-v8-master.sh
#   ZXR_EXPECT_FRESH_DEFAULTS=1 ./zxr-v8-master.sh   # after a fresh bind
#   ./zxr-v8-master.sh --help
#
# Exit status: 0 if no check failed (SKIP is not a failure), 1 otherwise.

set -u
set -o pipefail

PROG=${0##*/}
CARD_ID=${ZXR_CARD_ID:-ZxR}
EXPECT_FRESH=${ZXR_EXPECT_FRESH_DEFAULTS:-0}

VOLUME_CTL="Master Playback Volume"
SWITCH_CTL="Master Playback Switch"
VOLUME_MAX=90		# ZXR_VOLUME_MAX 0x5a, 0 dB
VOLUME_DEFAULT=54	# ZXR_VOLUME_DEFAULT: -36 dB
LAST_EXISTING_CTL="Headphone Jack"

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
numid() { raw "$1" | sed -n 's/^numid=\([0-9][0-9]*\),.*/\1/p' | head -n 1; }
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

check_volume() {	# name wanted-comma-list label
	local name=$1 want=$2 label=$3 cur

	cur=$(values "$name")
	if [ "$cur" = "$want" ]; then
		record PASS "$label" "$cur"
		return 0
	fi
	record FAIL "$label" "got ${cur:-?}, want $want"
	return 1
}

printf 'ZxR v8 Master Playback Switch test (%s)\n' "$(date '+%Y-%m-%d %H:%M:%S')"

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

sec "Master playback contract"

check_bool "$SWITCH_CTL"
check_bool_default "$SWITCH_CTL" on
check_range "$VOLUME_CTL" 0 "$VOLUME_MAX"
if [ "$EXPECT_FRESH" = 1 ]; then
	check_volume "$VOLUME_CTL" "$VOLUME_DEFAULT,$VOLUME_DEFAULT" \
		"$VOLUME_CTL fresh default"
fi

sec "Mixer IDs did not move"

switch_id=$(numid "$SWITCH_CTL")
last_id=$(numid "$LAST_EXISTING_CTL")
volume_id=$(numid "$VOLUME_CTL")
max_other=$(amixer -c "$CARD_ID" controls 2>/dev/null |
	grep -v "name='$SWITCH_CTL'" |
	sed -n 's/^numid=\([0-9][0-9]*\),.*/\1/p' |
	sort -n | tail -n 1)

if [ -z "$switch_id" ] || [ -z "$last_id" ] || [ -z "$volume_id" ]; then
	record FAIL "$SWITCH_CTL numid" "could not read the control IDs"
elif [ "$switch_id" -gt "$last_id" ] && [ "$switch_id" -gt "$volume_id" ]; then
	record PASS "$SWITCH_CTL numid" \
		"$switch_id, after $LAST_EXISTING_CTL=$last_id and $VOLUME_CTL=$volume_id"
else
	record FAIL "$SWITCH_CTL numid" \
		"switch=$switch_id, last existing=$last_id, volume=$volume_id"
fi

if [ -n "$switch_id" ] && [ -n "$max_other" ] &&
   [ "$switch_id" -gt "$max_other" ]; then
	record PASS "$SWITCH_CTL registered last" \
		"numid $switch_id is above every other control"
else
	record FAIL "$SWITCH_CTL registered last" \
		"switch=${switch_id:-?}, highest other=${max_other:-?}"
fi

sec "Mute leaves the stored volume alone"

save_ctl "$VOLUME_CTL" "$(values "$VOLUME_CTL")"
save_ctl "$SWITCH_CTL" "$(bool_value "$SWITCH_CTL")"

set_bool "$SWITCH_CTL" on
set_int "$VOLUME_CTL" "60,60"
check_volume "$VOLUME_CTL" "60,60" "$VOLUME_CTL set before muting"

set_bool "$SWITCH_CTL" off
sw=$(bool_value "$SWITCH_CTL")
if [ "$sw" = off ]; then
	record PASS "$SWITCH_CTL mutes" "off"
else
	record FAIL "$SWITCH_CTL mutes" "got ${sw:-?}, want off"
fi
check_volume "$VOLUME_CTL" "60,60" "$VOLUME_CTL unchanged by mute"

# The volume must still be writable while muted and must not unmute it.
set_int "$VOLUME_CTL" "40,40"
check_volume "$VOLUME_CTL" "40,40" "$VOLUME_CTL writable while muted"
sw=$(bool_value "$SWITCH_CTL")
if [ "$sw" = off ]; then
	record PASS "$SWITCH_CTL stays muted after a volume write" "off"
else
	record FAIL "$SWITCH_CTL stays muted after a volume write" \
		"got ${sw:-?}, want off"
fi

set_bool "$SWITCH_CTL" on
sw=$(bool_value "$SWITCH_CTL")
if [ "$sw" = on ]; then
	record PASS "$SWITCH_CTL unmutes" "on"
else
	record FAIL "$SWITCH_CTL unmutes" "got ${sw:-?}, want on"
fi
check_volume "$VOLUME_CTL" "40,40" "$VOLUME_CTL unchanged by unmute"

# Repeating a state must be a no-op, not a toggle.
set_bool "$SWITCH_CTL" on
sw=$(bool_value "$SWITCH_CTL")
if [ "$sw" = on ]; then
	record PASS "$SWITCH_CTL on/on idempotent" "on"
else
	record FAIL "$SWITCH_CTL on/on idempotent" "got ${sw:-?}, want on"
fi
set_bool "$SWITCH_CTL" off
set_bool "$SWITCH_CTL" off
sw=$(bool_value "$SWITCH_CTL")
if [ "$sw" = off ]; then
	record PASS "$SWITCH_CTL off/off idempotent" "off"
else
	record FAIL "$SWITCH_CTL off/off idempotent" "got ${sw:-?}, want off"
fi

sec "Save and restore"

orig_volume=${SAVED_VALUES[$VOLUME_CTL]}
orig_switch=${SAVED_VALUES[$SWITCH_CTL]}

if [ -n "$orig_volume" ] && [ -n "$orig_switch" ]; then
	set_int "$VOLUME_CTL" "$orig_volume"
	set_bool "$SWITCH_CTL" "$orig_switch"
	check_volume "$VOLUME_CTL" "$orig_volume" "$VOLUME_CTL restored"
	sw=$(bool_value "$SWITCH_CTL")
	if [ "$sw" = "$orig_switch" ]; then
		record PASS "$SWITCH_CTL restored" "$sw"
	else
		record FAIL "$SWITCH_CTL restored" \
			"got ${sw:-?}, want $orig_switch"
	fi
else
	record FAIL "saved values available" "nothing to restore"
fi

sec "Hardware listening checks (not run here)"

# Review finding 2: the Direct analog pin is parked by this switch, so a
# Direct stream must mute too. That needs a stream on a real ZxR and a
# listening check; do not replace it with the old "Direct bypasses the
# switch" assumption.
record SKIP "Master Playback Switch mutes Direct" \
	"needs a real ZxR, Direct on each Direct Output pin and a listening check"

say "  # 1. Play a stereo tone on Headphones. Toggle Master Playback Switch"
say "  #    off: both channels must go silent; on: the same level returns."
say "  #    Setting Master Playback Volume while muted must stay silent and"
say "  #    take effect on unmute. A small click at the DAC amp mute is"
say "  #    expected; report a pop or a channel that stays muted."
say ""
say "  # 2. Repeat on Speakers (front RCA). With Speaker Config 5.1 also"
say "  #    drive Center/Sub and Rear: the DAC amp mute covers 0x02/0x03/0x04,"
say "  #    so every speaker pair must mute together."
say ""
say "  # 3. Mute, switch Headphones<->Speakers, then unmute: the switch must"
say "  #    survive the output change. Mute, suspend/resume, then unmute: the"
say "  #    card must come back muted and unmute at the saved volume."
say ""
say "  # 4. Direct Stereo has no hardware Master volume (converter 0x06),"
say "  #    but the switch now parks the Direct analog pin too (finding 2)."
say "  #    In Direct, Master off must go silent on ACM headphones and on the"
say "  #    front RCA, and on must restore the same level. Confirm this for"
say "  #    both Direct Output pins; a Direct pin that stays audible is a bug."

say ""
say "---------------------------------------------"
say "checks: $((PASS + FAIL + SKIP))  PASS: $PASS  FAIL: $FAIL  SKIP: $SKIP"
if [ "$FAIL" -eq 0 ]; then
	say "verdict: PASS (no check failed)"
	exit 0
fi
say "verdict: FAIL"
exit 1
