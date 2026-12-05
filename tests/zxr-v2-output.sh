#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# ZxR v2 output/relay contract test (read-only).
#
# This checks the control-level half of the wave-2 output/relay work:
#
#   * "ACM 600 Ohm Gain" is the user's 600 ohm *request*, not the last
#     relay write. Reading it must always return a boolean, including after
#     a Speakers selection or a protection-forced low, and it must not read
#     as an error/blank ("silently become 0").
#   * The control is a BOOLEAN, read-write, with one value.
#   * Reading it has no side effects and it stays stable while the other
#     output controls are read.
#   * "Output Select", "Direct Output" and "Speaker Config" expose the
#     expected items, so the persistence is exercised against a valid
#     output control set.
#
# SAFETY: this script performs *reads only* (amixer scontrols/contents/cget).
# It never writes a mixer value, never opens a PCM, never reloads a module
# and never touches the AE-9. The card is addressed only by its ALSA id.
#
# The actual Speakers<->Headphones relay ordering and the 600 ohm round trip
# need writes and audio; tests/zxr-testsuite.sh (owned elsewhere) and a
# hardware loopback cover those. This script is the safe preflight/contract
# check that can run at any time.
#
# Usage:
#   ./zxr-v2-output.sh                 check the card id "ZxR"
#   ZXR_CARD_ID=ZxR ./zxr-v2-output.sh
#   ./zxr-v2-output.sh --help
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
	sed -n '2,33p' "$0" | sed 's/^# \{0,1\}//'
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

# Read-only amixer access, always by ALSA card id (never by card number).
amixer_read() { amixer -c "$CARD_ID" "$@" 2>/dev/null; }
ctl_cget() { amixer_read cget "name=$1"; }
ctl_get() { amixer_read get "$1"; }
ctl_exists() { ctl_cget "$1" >/dev/null 2>&1; }

# cget prints the raw control form (": values=...", "; Item #N '...'"),
# while get prints the human-readable form ("Mono: Playback [on]",
# "Item0: '...'"). Prefer cget and fall back to get so other amixer
# versions keep working.
ctl_read() {
	local out
	out=$(ctl_cget "$1")
	[ -n "$out" ] || out=$(ctl_get "$1")
	printf '%s\n' "$out"
}

# Contents block for a full control name: the numid line and the two
# property/value lines that follow it.
ctl_contents() {
	amixer_read contents | grep -F -A2 "name='$1'" 2>/dev/null
}

# BOOLEAN: raw form ": values=on|off", simple form "Mono: Playback [on]".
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

# Zero-based enum item list, one per line: raw "; Item #N '...'" lines,
# simple "Items: '...' ..." fallback.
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

# Selected enum item: raw ": values=N" mapped through the item list,
# simple "Item0: '...'" fallback.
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
	say "verdict: FAIL (card '$CARD_ID' is not available, so the contract cannot be checked)"
	exit 1
fi
record PASS "card '$CARD_ID' present"

# ---------------------------------------------------------------------------
# Required controls
# ---------------------------------------------------------------------------
sec "Required output controls"

for ctl in 'Output Select' 'Direct Output' 'Speaker Config' 'ACM 600 Ohm Gain'; do
	if ctl_exists "$ctl"; then
		record PASS "$ctl present"
	else
		record FAIL "$ctl present" "cget failed"
	fi
done

# ---------------------------------------------------------------------------
# ACM 600 Ohm Gain: a persistent BOOLEAN request
# ---------------------------------------------------------------------------
sec "ACM 600 Ohm Gain persistence contract"

acm_block=$(ctl_contents 'ACM 600 Ohm Gain')

if printf '%s\n' "$acm_block" | grep -q 'type=BOOLEAN'; then
	record PASS "type is BOOLEAN"
else
	record FAIL "type is BOOLEAN" "contents: ${acm_block:-<empty>}"
fi

if printf '%s\n' "$acm_block" | grep -q 'access=rw'; then
	record PASS "access is read-write"
else
	record FAIL "access is read-write" "contents: ${acm_block:-<empty>}"
fi

acm_first=$(switch_value 'ACM 600 Ohm Gain')
case "$acm_first" in
on|off) record PASS "value is a boolean" "$acm_first" ;;
*)     record FAIL "value is a boolean" "got '${acm_first:-<unreadable>}'" ;;
esac

# The request must survive reading the output choice. Read the output
# controls, then read the ACM control again.
out_sel=$(enum_value 'Output Select')
direct_sel=$(enum_value 'Direct Output')
spk_cfg=$(enum_value 'Speaker Config')

acm_second=$(switch_value 'ACM 600 Ohm Gain')
if [ -n "$acm_first" ] && [ "$acm_first" = "$acm_second" ]; then
	record PASS "value stable across reads" "still $acm_second"
else
	record FAIL "value stable across reads" \
		"first '${acm_first:-<unreadable>}', then '${acm_second:-<unreadable>}'"
fi

# This is the key persistence assertion that a read-only test can make:
# the control must remain readable outside Headphones. Before the wave-2
# change a switch to Speakers could leave the relay state invalid, and the
# getter returned -EIO (the value looked like it had vanished).
case "${out_sel:-unknown}" in
Headphones)
	if [ -n "$acm_second" ]; then
		record PASS "readable on Headphones output" "ACM=$acm_second"
	else
		record FAIL "readable on Headphones output" "cget failed"
	fi
	;;
Speakers|'Direct Stereo')
	if [ -n "$acm_second" ]; then
		record PASS "readable on $out_sel output" \
			"request preserved as $acm_second"
	else
		record FAIL "readable on $out_sel output" \
			"cget failed; the 600 ohm request must not disappear"
	fi
	;;
*)
	record FAIL "Output Select readable" \
		"got '${out_sel:-<empty>}' (ACM=${acm_second:-<empty>})"
	;;
esac

# A Direct Stereo selection routed to the ACM pin still carries the same
# 600 ohm request; the getter must not depend on the output enum alone.
case "${out_sel:-}" in
'Direct Stereo')
	case "${direct_sel:-}" in
	Headphones)
		if [ -n "$acm_second" ]; then
			record PASS "readable with Direct Output=Headphones" "$acm_second"
		else
			record FAIL "readable with Direct Output=Headphones" "cget failed"
		fi
		;;
	Speakers) record SKIP "readable with Direct Output=Headphones" "Direct is on RCA speakers" ;;
	*) record FAIL "Direct Output readable" "got '${direct_sel:-<empty>}'" ;;
	esac
	;;
*)
	record SKIP "readable with Direct Output=Headphones" "Output Select is $out_sel"
	;;
esac

# ---------------------------------------------------------------------------
# Output control shape (context for the persistence above)
# ---------------------------------------------------------------------------
sec "Output control shape"

if [ -n "$out_sel" ] && printf '%s\n' "$out_sel" | grep -qxE 'Headphones|Speakers|Direct Stereo'; then
	record PASS "Output Select value" "$out_sel"
else
	record FAIL "Output Select value" "got '${out_sel:-<empty>}'"
fi

out_items=$(enum_items 'Output Select')
if printf '%s\n' "$out_items" | grep -qx 'Headphones' &&
   printf '%s\n' "$out_items" | grep -qx 'Speakers' &&
   printf '%s\n' "$out_items" | grep -qx 'Direct Stereo'; then
	record PASS "Output Select items" "Headphones, Speakers, Direct Stereo"
else
	record FAIL "Output Select items" "items: ${out_items:-<empty>}"
fi

if [ -n "$direct_sel" ] && printf '%s\n' "$direct_sel" | grep -qxE 'Headphones|Speakers'; then
	record PASS "Direct Output value" "$direct_sel"
else
	record FAIL "Direct Output value" "got '${direct_sel:-<empty>}'"
fi

if [ -n "$spk_cfg" ] && printf '%s\n' "$spk_cfg" | grep -qxE '2\.0|2\.1|4\.0|4\.1|5\.1'; then
	record PASS "Speaker Config value" "$spk_cfg"
else
	record FAIL "Speaker Config value" "got '${spk_cfg:-<empty>}'"
fi

# ---------------------------------------------------------------------------
# Verdict
# ---------------------------------------------------------------------------
say ""
say "---------------------------------------------"
say "checks: $((PASS + FAIL + SKIP))  PASS: $PASS  FAIL: $FAIL  SKIP: $SKIP"
if [ "$FAIL" -eq 0 ]; then
	say "verdict: PASS (read-only control contract holds)"
	exit 0
fi
say "verdict: FAIL"
exit 1
