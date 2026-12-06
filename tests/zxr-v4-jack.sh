#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# ZxR v4 read-only jack-presence test.
#
# Windows evidence (ctHda.sys / ctHda.inf, see docs/zxr-v2/findings/
# 06-gpio-relay.md section 11) says:
#
#   * ctHda.inf sets CodecConfig\HeadphoneAlwaysDual=1 but does NOT set
#     DriverSettings\HeadphoneMuteSpeaker.
#   * The driver initialises HeadphoneMuteSpeaker to 0 and only calls its
#     UpdateOutputMode() jack handler when that value is non-zero. The
#     control panel exposes the opt-in HPJackMuteSpeaker policy.
#
# Therefore the Windows default neither auto-mutes nor auto-switches on a
# headphone plug: it reports presence and leaves routing to the user. This
# test checks the Linux equivalent is read-only and has no routing side
# effects.
#
#   * "Headphone Jack" is a read-only BOOLEAN control backed by the ACM
#     pin-sense verb (0xf09) with a 3-sample majority debounce.
#   * Reading it does not change "Output Select", "Direct Output",
#     "Speaker Config" or "ACM 600 Ohm Gain".
#   * debugfs "jack" reports the debounced ACM and rear-HP pin sense and,
#     when both are readable, agrees with the ALSA control.
#
# SAFETY: reads only (amixer scontrols/contents/cget and reading a debugfs
# file). It never writes a mixer value, never opens a PCM, never reloads a
# module and never touches the AE-9.
#
# Usage:
#   ./zxr-v4-jack.sh                 check the card id "ZxR"
#   ZXR_CARD_ID=ZxR ./zxr-v4-jack.sh
#   ./zxr-v4-jack.sh --help
#
# Exit status: 0 if every check PASSed or SKIPped, 1 if any check FAILed.

set -u
set -o pipefail

PROG=${0##*/}
CARD_ID=${ZXR_CARD_ID:-ZxR}

PASS=0
FAIL=0
SKIP=0

usage() {
	sed -n '2,39p' "$0" | sed 's/^# \{0,1\}//'
	exit "${1:-0}"
}

case "${1:-}" in
-h|--help) usage 0 ;;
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

amixer_read() { amixer -c "$CARD_ID" "$@" 2>/dev/null; }
ctl_cget() { amixer_read cget "name=$1"; }
ctl_get() { amixer_read get "$1"; }
ctl_exists() { ctl_cget "$1" >/dev/null 2>&1; }

ctl_read() {
	local out
	out=$(ctl_cget "$1")
	[ -n "$out" ] || out=$(ctl_get "$1")
	printf '%s\n' "$out"
}

ctl_contents() {
	amixer_read contents | grep -F -A2 "name='$1'" 2>/dev/null
}

# Raw ": values=on|off" or simple "Mono: Playback [on]".
switch_value() {
	local out val
	out=$(ctl_read "$1")
	val=$(printf '%s\n' "$out" |
		sed -n 's/^[[:space:]]*: values=\(on\|off\)[[:space:]]*$/\1/p' |
		tail -n 1)
	if [ -z "$val" ]; then
		val=$(printf '%s\n' "$out" |
			grep -oE '\[(on|off)\]' | tail -n 1 | tr -d '[]')
	fi
	printf '%s\n' "$val"
}

# Zero-based enum item list, one per line.
enum_items() {
	local out items
	out=$(ctl_read "$1")
	items=$(printf '%s\n' "$out" |
		sed -n "s/^[[:space:]]*; Item #[0-9][0-9]* '\(.*\)'[[:space:]]*$/\1/p")
	if [ -z "$items" ]; then
		items=$(printf '%s\n' "$out" |
			sed -n 's/^[[:space:]]*Items: //p' |
			grep -oE "'[^']*'" | tr -d "'")
	fi
	printf '%s\n' "$items"
}

enum_value() {
	local out item idx items
	out=$(ctl_read "$1")
	item=$(printf '%s\n' "$out" |
		sed -n "s/^[[:space:]]*Item0: '\(.*\)'[[:space:]]*$/\1/p" |
		head -n 1)
	if [ -n "$item" ]; then
		printf '%s\n' "$item"
		return 0
	fi
	idx=$(printf '%s\n' "$out" |
		sed -n 's/^[[:space:]]*: values=\([0-9][0-9]*\)[[:space:]]*$/\1/p' |
		tail -n 1)
	[ -n "$idx" ] || return 0
	items=$(enum_items "$1")
	sed -n "$((idx + 1))p" <<< "$items"
}

# Find the debugfs directory the driver created for this PCI function.
find_dbg_jack() {
	local c card_dir dev candidate
	if [ -d /sys/class/sound ]; then
		for c in /sys/class/sound/card[0-9]*; do
			[ -r "$c/id" ] || continue
			if [ "$(cat "$c/id" 2>/dev/null)" = "$CARD_ID" ]; then
				card_dir=$c
				break
			fi
		done
	fi
	if [ -n "${card_dir:-}" ]; then
		dev=$(readlink -f "$card_dir/device" 2>/dev/null)
		if [ -n "$dev" ]; then
			candidate="/sys/kernel/debug/$(basename "$dev")/jack"
			[ -r "$candidate" ] && { printf '%s\n' "$candidate"; return 0; }
		fi
	fi
	find /sys/kernel/debug -maxdepth 2 -type f -name jack 2>/dev/null |
		head -n 1
}

# ---------------------------------------------------------------------------
# Preflight
# ---------------------------------------------------------------------------
sec "Preflight"

if ! have amixer; then
	record FAIL "amixer present" "alsa-utils is not installed"
	say ""
	say "verdict: FAIL (amixer is required for this read-only test)"
	exit 1
fi
record PASS "amixer present"

if ! amixer -c "$CARD_ID" scontrols >/dev/null 2>&1; then
	record FAIL "card '$CARD_ID' present" \
		"check /proc/asound/cards, the driver binding and mixer permissions"
	say ""
	say "verdict: FAIL (card '$CARD_ID' is not available)"
	exit 1
fi
record PASS "card '$CARD_ID' present"

# ---------------------------------------------------------------------------
# Headphone Jack control shape
# ---------------------------------------------------------------------------
sec "Headphone Jack control"

jack_block=$(ctl_contents 'Headphone Jack')

if [ -n "$jack_block" ]; then
	record PASS "control present"
else
	record FAIL "control present" "amixer contents found no 'Headphone Jack'"
fi

if printf '%s\n' "$jack_block" | grep -q 'type=BOOLEAN'; then
	record PASS "type is BOOLEAN"
else
	record FAIL "type is BOOLEAN" "contents: ${jack_block:-<empty>}"
fi

jack_access=$(printf '%s\n' "$jack_block" |
	sed -n 's/.*access=\([^,]*\).*/\1/p' | head -n 1)
case "$jack_access" in
'')	record FAIL "access is read-only" "no access field" ;;
*w*)	record FAIL "access is read-only" "access=$jack_access" ;;
*)	record PASS "access is read-only" "access=$jack_access" ;;
esac

jack_first=$(switch_value 'Headphone Jack')
case "$jack_first" in
on|off) record PASS "value is a boolean" "$jack_first" ;;
*)     record FAIL "value is a boolean" "got '${jack_first:-<unreadable>}'" ;;
esac

# ---------------------------------------------------------------------------
# No routing side effects
# ---------------------------------------------------------------------------
sec "Reads do not change routing"

out_before=$(enum_value 'Output Select')
direct_before=$(enum_value 'Direct Output')
spk_before=$(enum_value 'Speaker Config')
acm_before=$(switch_value 'ACM 600 Ohm Gain')

jack_second=$(switch_value 'Headphone Jack')
jack_third=$(switch_value 'Headphone Jack')

out_after=$(enum_value 'Output Select')
direct_after=$(enum_value 'Direct Output')
spk_after=$(enum_value 'Speaker Config')
acm_after=$(switch_value 'ACM 600 Ohm Gain')

if [ -n "$jack_first" ] && [ "$jack_first" = "$jack_second" ] &&
   [ "$jack_second" = "$jack_third" ]; then
	record PASS "value stable across reads" "still $jack_third"
else
	record FAIL "value stable across reads" \
		"$jack_first -> $jack_second -> $jack_third"
fi

if [ "$out_before" = "$out_after" ]; then
	record PASS "Output Select unchanged" "$out_after"
else
	record FAIL "Output Select unchanged" \
		"'${out_before:-<empty>}' -> '${out_after:-<empty>}'"
fi

if [ "$direct_before" = "$direct_after" ]; then
	record PASS "Direct Output unchanged" "$direct_after"
else
	record FAIL "Direct Output unchanged" \
		"'${direct_before:-<empty>}' -> '${direct_after:-<empty>}'"
fi

if [ "$spk_before" = "$spk_after" ]; then
	record PASS "Speaker Config unchanged" "$spk_after"
else
	record FAIL "Speaker Config unchanged" \
		"'${spk_before:-<empty>}' -> '${spk_after:-<empty>}'"
fi

if [ "$acm_before" = "$acm_after" ]; then
	record PASS "ACM 600 Ohm Gain unchanged" "$acm_after"
else
	record FAIL "ACM 600 Ohm Gain unchanged" \
		"'${acm_before:-<empty>}' -> '${acm_after:-<empty>}'"
fi

# ---------------------------------------------------------------------------
# debugfs cross-check
# ---------------------------------------------------------------------------
sec "debugfs jack"

dbg_jack=$(find_dbg_jack)
if [ -z "${dbg_jack:-}" ]; then
	record SKIP "debugfs jack file readable" \
		"debugfs is not mounted or this user cannot read it"
else
	record PASS "debugfs jack file readable" "$dbg_jack"
	jack_state=$(cat "$dbg_jack" 2>/dev/null)

	if printf '%s\n' "$jack_state" | grep -q 'ACM headphone'; then
		record PASS "reports ACM headphone pin sense"
	else
		record FAIL "reports ACM headphone pin sense" \
			"output: ${jack_state:-<empty>}"
	fi

	if printf '%s\n' "$jack_state" | grep -q 'rear headphone'; then
		record PASS "reports rear headphone pin sense"
	else
		record FAIL "reports rear headphone pin sense" \
			"output: ${jack_state:-<empty>}"
	fi

	if printf '%s\n' "$jack_state" |
	   grep -qE 'ACM headphone .*present: (yes|no)'; then
		acm_present=$(printf '%s\n' "$jack_state" |
			sed -n 's/^ACM headphone .*present: \(yes\|no\)$/\1/p' |
			head -n 1)
		case "$acm_present:$jack_third" in
		yes:on|no:off)
			record PASS "ALSA control agrees with debugfs" \
				"debugfs=$acm_present, ALSA=$jack_third"
			;;
		*)
			record FAIL "ALSA control agrees with debugfs" \
				"debugfs=${acm_present:-<empty>}, ALSA=${jack_third:-<empty>}"
			;;
		esac
	else
		record SKIP "ALSA control agrees with debugfs" \
			"ACM pin-sense line was not readable"
	fi
fi

# ---------------------------------------------------------------------------
# Verdict
# ---------------------------------------------------------------------------
say ""
say "---------------------------------------------"
say "checks: $((PASS + FAIL + SKIP))  PASS: $PASS  FAIL: $FAIL  SKIP: $SKIP"
if [ "$FAIL" -eq 0 ]; then
	say "verdict: PASS (read-only jack presence, routing unchanged)"
	exit 0
fi
say "verdict: FAIL"
exit 1
