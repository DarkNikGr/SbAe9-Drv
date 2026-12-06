#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Read-only golden-control checker for the Z / Zx / Z SE family.
#
#   tests/z-family-controls.sh [CARD]
#
# CARD is an ALSA card index or id. Without it, the first Z-family card is
# auto-detected. The test is skipped unless either Z_FAMILY_TESTS=1 or the
# selected card identifies itself as a Z-family card.
#
# The golden map is docs/dev/reverse/02d-z-controls-golden.md. The checker
# never writes to the card: only amixer scontrols/sget/cget/contents.
#
# Exit: 0 PASS, 1 FAIL, 77 SKIP.
#
# Optional environment:
#   Z_FAMILY_TESTS=1       force the check even if model detection fails
#   Z_MODEL=Z|Zx|ZSE       override the detected model
#   Z_INPUT_SELECT=1       require the planned Input Select control
#   Z_ORDER=0              skip the numid/order diff
#   Z_GOLDEN_DOC=PATH      alternate 02d path
#
# No QEMU, no driver writes, no mixer writes.

set -u
LC_ALL=C
export LC_ALL

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
GOLDEN_DOC=${Z_GOLDEN_DOC:-$SCRIPT_DIR/../docs/dev/reverse/02d-z-controls-golden.md}
Z_FAMILY_TESTS=${Z_FAMILY_TESTS:-0}
Z_MODEL=${Z_MODEL:-}
Z_INPUT_SELECT=${Z_INPUT_SELECT:-0}
Z_ORDER=${Z_ORDER:-1}

CARD=${1:-}
TMP=
FAIL=0

cleanup() {
	[ -n "$TMP" ] && rm -rf "$TMP"
}
trap cleanup EXIT

skip() {
	echo "SKIP: $* (expected=0 actual=0 missing=0 extra=0 forbidden=0 get=0/0 type=0/0)"
	exit 77
}

fail() {
	echo "FAIL: $* (expected=0 actual=0 missing=0 extra=0 forbidden=0 get=0/0 type=0/0 card_model=unknown order=skipped)"
	exit 1
}

command -v amixer >/dev/null 2>&1 || skip "amixer not installed"
[ -r "$GOLDEN_DOC" ] || fail "golden document not readable: $GOLDEN_DOC"

# Return "Sound Blaster ..." for the card's iface-CARD Card Model control.
card_model_item() {
	local c=$1 out
	out=$(amixer -c "$c" cget 'Card Model' 2>/dev/null || true)
	if [ -n "$out" ]; then
		printf '%s\n' "$out" |
			sed -n "s/.*Item[ #]*0[: ]*'\([^']*\)'.*/\1/p" |
			head -1
		return 0
	fi
	out=$(amixer -c "$c" contents 2>/dev/null |
		awk '/name=.Card Model./{f=1;next} f&&/Item[ #]*0/{print;exit}')
	printf '%s\n' "$out" |
		sed -n "s/.*Item[ #]*0[: ]*'\([^']*\)'.*/\1/p" |
		head -1
}

# Map a model string from Card Model / /proc to Z, Zx, ZSE, ZxR, or empty.
model_from_string() {
	local s=$1
	case "$s" in
	*"Sound Blaster ZxR"*|*ZxR*)	echo ZxR ;;
	*"Sound Blaster Z SE"*|*"Z SE"*|*ZSE*)	echo ZSE ;;
	*"Sound Blaster Zx"*|*Zx*)	echo Zx ;;
	*"Sound Blaster Z"*|*Z)	echo Z ;;
	*)	echo "" ;;
	esac
}

card_model() {
	local c=$1 idx id line item
	item=$(card_model_item "$c")
	if [ -n "$item" ]; then
		model_from_string "$item"
		return 0
	fi

	idx=$(amixer -c "$c" info 2>/dev/null |
		sed -n 's/^Card hw:\([0-9][0-9]*\).*/\1/p' | head -1)
	[ -n "$idx" ] || idx=$c

	if [ -r "/proc/asound/card$idx/id" ]; then
		id=$(cat "/proc/asound/card$idx/id" 2>/dev/null || true)
		case "$id" in
		ZxR)	echo ZxR; return 0 ;;
		Zx)	echo Zx; return 0 ;;
		ZSE|Z_SE|"Z SE") echo ZSE; return 0 ;;
		Z)	echo Z; return 0 ;;
		esac
	fi

	line=$(awk -v n="$idx" '$1 == n {print; exit}' /proc/asound/cards 2>/dev/null || true)
	model_from_string "$line"
}

detect_card() {
	local p idx m
	for p in /sys/class/sound/card[0-9]*; do
		[ -e "$p" ] || continue
		idx=${p##*card}
		m=$(card_model "$idx" 2>/dev/null || true)
		case "$m" in
		Z|Zx|ZSE)	echo "$idx"; return 0 ;;
		esac
	done
	return 1
}

if [ -z "$CARD" ]; then
	CARD=$(detect_card || true)
	[ -n "$CARD" ] || skip "no Z-family card detected"
fi

# If the card id/index is invalid, amixer fails; treat that as a skip unless
# the caller forced a test with Z_FAMILY_TESTS=1.
if ! amixer -c "$CARD" info >/dev/null 2>&1; then
	[ "$Z_FAMILY_TESTS" = 1 ] && fail "card '$CARD' not found"
	skip "card '$CARD' not found"
fi

MODEL=${Z_MODEL:-$(card_model "$CARD" 2>/dev/null || true)}
if [ -z "$MODEL" ]; then
	if [ "$Z_FAMILY_TESTS" = 1 ]; then
		fail "cannot determine Z model for card '$CARD'; set Z_MODEL=Z|Zx|ZSE"
	fi
	skip "card '$CARD' is not a detected Z-family card"
fi
case "$MODEL" in
Z|Zx|ZSE) ;;
ZxR)	skip "ZxR is outside the 82-control Z/Zx/Z SE map" ;;
*)	fail "bad model '$MODEL' (want Z, Zx or ZSE)" ;;
esac

[ "$Z_INPUT_SELECT" = 1 ] || Z_INPUT_SELECT=0
[ "$Z_ORDER" = 1 ] || Z_ORDER=0

TMP=$(mktemp -d) || fail "mktemp failed"

# 1. Actual scontrols names, in numid order.
amixer -c "$CARD" scontrols 2>/dev/null |
	sed -n "s/^Simple mixer control '\(.*\)',[0-9][0-9]*$/\1/p" > "$TMP/actual.all"
[ -s "$TMP/actual.all" ] || fail "amixer returned no scontrols for card '$CARD'"

# Card Model is iface CARD; it may or may not appear in scontrols. Keep it out
# of the mixer-set comparison and check it separately.
grep -vxF 'Card Model' "$TMP/actual.all" > "$TMP/actual"

# 2. Golden block from 02d.
awk '/^<!-- BEGIN GOLDEN Z3 -->/{f=1;next}
     /^<!-- END GOLDEN Z3 -->/{f=0}
     f' "$GOLDEN_DOC" |
	sed -n '/^```text$/,/^```$/p' | sed '1d;$d' > "$TMP/expected.raw"
[ -s "$TMP/expected.raw" ] || fail "no golden block in $GOLDEN_DOC"

cp "$TMP/expected.raw" "$TMP/expected.check"
if [ "$Z_INPUT_SELECT" = 0 ]; then
	grep -v '^Input Select|' "$TMP/expected.check" > "$TMP/e" || true
	mv "$TMP/e" "$TMP/expected.check"
	grep -vxF 'Input Select' "$TMP/actual" > "$TMP/a" || true
	mv "$TMP/a" "$TMP/actual"
fi

# Zx may have the optional ACM Headphone Jack; it is not required. Z/Z SE
# must not have it, so only remove it from the Zx comparison set.
HP_PRESENT=0
if grep -Fxq 'Headphone Jack' "$TMP/actual"; then
	HP_PRESENT=1
	if [ "$MODEL" = Zx ]; then
		grep -vxF 'Headphone Jack' "$TMP/actual" > "$TMP/a" || true
		mv "$TMP/a" "$TMP/actual"
	fi
fi

cut -d'|' -f1 "$TMP/expected.check" > "$TMP/expected.names"
cp "$TMP/actual" "$TMP/actual.names"

# 3. Set comparison (missing/extra).
missing=$(comm -23 <(sort -u "$TMP/expected.names") <(sort -u "$TMP/actual.names") || true)
extra=$(comm -13 <(sort -u "$TMP/expected.names") <(sort -u "$TMP/actual.names") || true)
missing_n=$(printf '%s\n' "$missing" | grep -c . || true)
extra_n=$(printf '%s\n' "$extra" | grep -c . || true)
if [ "$missing_n" -gt 0 ]; then
	echo "MISSING controls:"
	printf '%s\n' "$missing"
	FAIL=1
fi
if [ "$extra_n" -gt 0 ]; then
	echo "EXTRA controls:"
	printf '%s\n' "$extra"
	FAIL=1
fi

# 4. Forbidden names. Head Unit* is a prefix; the rest are exact.
forbidden=0
head_units=$(grep -c '^Head Unit' "$TMP/actual.all" 2>/dev/null || true)
if [ "$head_units" -gt 0 ]; then
	echo "FORBIDDEN Head Unit* controls: $head_units"
	grep '^Head Unit' "$TMP/actual.all" || true
	forbidden=$((forbidden + head_units))
	FAIL=1
fi
for n in \
	'DAC Filter' 'Direct Mode Switch' 'Headphone Gain' \
	'Line Out Virtualization Switch' 'Headphone Virtualization Switch' \
	'Multipurpose Input Select' 'Mic Monitor Used Since Power-up' \
	'Direct Output' 'ACM 600 Ohm Gain' 'Rear RCA In Mute Switch'; do
	if grep -Fxq "$n" "$TMP/actual.all"; then
		echo "FORBIDDEN control: $n"
		forbidden=$((forbidden + 1))
		FAIL=1
	fi
done
if [ "$MODEL" != Zx ] && grep -Fxq 'Headphone Jack' "$TMP/actual.all"; then
	echo "FORBIDDEN on $MODEL: Headphone Jack"
	forbidden=$((forbidden + 1))
	FAIL=1
fi

# 5. Get + type for every expected control (plus optional Zx HP if present).
cp "$TMP/expected.check" "$TMP/check.raw"
if [ "$MODEL" = Zx ] && [ "$HP_PRESENT" = 1 ]; then
	echo 'Headphone Jack|BOOL_RO|0/1|PIN|zxr/zxr.c:zxr_jack_get' >> "$TMP/check.raw"
fi
get_total=0
get_ok=0
type_ok=0
while IFS='|' read -r name type _range _def _owner; do
	[ -n "$name" ] || continue
	get_total=$((get_total + 1))
	if ! out=$(amixer -c "$CARD" sget "$name" 2>/dev/null); then
		echo "GET FAILED: $name"
		FAIL=1
		continue
	fi
	get_ok=$((get_ok + 1))
	case "$type" in
	BOOL|BOOL_RO)	want=BOOLEAN ;;
	INT1|INT2)	want=INTEGER ;;
	ENUM)		want=ENUMERATED ;;
	*)		want= ;;
	esac
	if [ -n "$want" ]; then
		got=$(printf '%s\n' "$out" |
			sed -n 's/.*; type=\([A-Z][A-Z]*\).*/\1/p' | head -1)
		if [ "$got" = "$want" ]; then
			type_ok=$((type_ok + 1))
		else
			echo "TYPE FAILED: $name got='${got:-?}' want='$want'"
			FAIL=1
		fi
	fi
done < "$TMP/check.raw"

# 6. Card Model (iface CARD, not a scontrols element).
case "$MODEL" in
Z)	want_model='Sound Blaster Z' ;;
Zx)	want_model='Sound Blaster Zx' ;;
ZSE)	want_model='Sound Blaster Z SE' ;;
esac
got_model=$(card_model_item "$CARD")
card_model_state=ok
if [ -z "$got_model" ]; then
	card_model_state=missing
	echo "CARD MODEL: missing (want '$want_model')"
	FAIL=1
elif [ "$got_model" != "$want_model" ]; then
	card_model_state="mismatch('$got_model')"
	echo "CARD MODEL: got '$got_model' want '$want_model'"
	FAIL=1
fi

# 7. Order/numid check. Card Model is excluded already; optional Zx HP is
# removed from both sides; Input Select is removed unless Z_INPUT_SELECT=1.
order_state=skipped
if [ "$Z_ORDER" = 1 ]; then
	order_state=ok
	grep -vxF 'Headphone Jack' "$TMP/expected.names" > "$TMP/expected.order" || true
	grep -vxF 'Headphone Jack' "$TMP/actual.names" > "$TMP/actual.order" || true
	if ! diff -u "$TMP/expected.order" "$TMP/actual.order" > "$TMP/order.diff"; then
		echo "ORDER/NUMID MISMATCH:"
		cat "$TMP/order.diff"
		order_state=fail
		FAIL=1
	fi
fi

expected_n=$(wc -l < "$TMP/expected.names")
actual_n=$(wc -l < "$TMP/actual.names")
if [ "$FAIL" = 0 ]; then
	echo "PASS: card=$CARD model=$MODEL expected=$expected_n actual=$actual_n missing=0 extra=0 forbidden=0 get=$get_ok/$get_total type=$type_ok/$get_total card_model=$card_model_state order=$order_state"
	exit 0
fi
echo "FAIL: card=$CARD model=$MODEL expected=$expected_n actual=$actual_n missing=$missing_n extra=$extra_n forbidden=$forbidden get=$get_ok/$get_total type=$type_ok/$get_total card_model=$card_model_state order=$order_state"
exit 1
