#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Z-family first-probe checker (Z SE first; Z/Zx once measured).
#
#   tests/z-family-probe.sh [CARD]
#
# CARD is an optional ALSA card id or number. Without it the first Z/Zx/Z SE
# card is used; a ZxR is deliberately ignored.
#
# This is the S0-S2 gate from docs/dev/reverse/05m-zse-matrix.md:
#   - module/opt-in/override state and expected dmesg lines;
#   - /proc/asound PCM map (0/2/3/4, 1/6 absent, 5 optional);
#   - minimal amixer controls and forbidden AE/ZxR names.
#
# It never writes to the card, never plays audio and never reloads a module.
#
# Environment:
#   Z_PROBE_STAGE=S1|S2|S3|S4   default S2
#       S1/S2: PCM 0 and Master controls only; PCM 2/3/4 absent = SKIP.
#       S3/S4: PCM 2c/3c/4p required; PCM 5 optional = SKIP.
#   Z_MODEL=Z|Zx|ZSE            override model detection for diagnostics.
#   Z_REQUIRE_OPTIN=0           do not fail a bound card whose opt-in
#                               evidence is missing (diagnostic only).
#
# Exit: 0 PASS, 1 FAIL, 77 SKIP (no Z-family card / not our driver).

set -u
LC_ALL=C
export LC_ALL

PROG=${0##*/}
STAGE=${Z_PROBE_STAGE:-S2}
REQUIRE_OPTIN=${Z_REQUIRE_OPTIN:-1}
MOD=snd_hda_codec_creative
MODULE=snd-hda-codec-creative

PASS=0
FAIL=0
SKIP=0
CARD=
CARD_NUM=
CARD_ID=
CARD_DESC=
MODEL=
BDF=
DMESG=

pass() { PASS=$((PASS + 1)); printf '  [PASS] %s\n' "$*"; }
fail() { FAIL=$((FAIL + 1)); printf '  [FAIL] %s\n' "$*"; }
skip() { SKIP=$((SKIP + 1)); printf '  [SKIP] %s\n' "$*"; }
note() { printf '  [INFO] %s\n' "$*"; }

case "$STAGE" in
S1|S2|S3|S4) ;;
*) echo "$PROG: Z_PROBE_STAGE must be S1, S2, S3 or S4" >&2; exit 2 ;;
esac

# --- card selection -------------------------------------------------------

card_from_line() {
	local line=$1
	local n id desc

	n=$(printf '%s\n' "$line" | awk '{print $1}')
	id=$(printf '%s\n' "$line" | sed -n 's/.*\[\([^]]*\)\].*/\1/p' | sed 's/[[:space:]]*$//')
	desc=${line#* - }
	CARD_NUM=$n
	CARD_ID=$id
	CARD_DESC=$desc
	CARD=$id
}

find_card() {
	local line n id desc

	while IFS= read -r line; do
		case "$line" in
		*"Sound Blaster ZxR"*|*"SB-ZxR"*|*"ZxR"*) continue ;;
		*"Sound Blaster Z"*|*"SB-ZSE"*|*"SB-Zx"*|*"SB-Z "*) ;;
		*) continue ;;
		esac
		card_from_line "$line"
		return 0
	done < /proc/asound/cards
	return 1
}

if [ $# -ge 1 ] && [ -n "$1" ]; then
	CARD=$1
	# A number is matched as the first field; an id in brackets.
	if printf '%s' "$CARD" | grep -qE '^[0-9]+$'; then
		CARD_NUM=$CARD
		line=$(awk -v n="$CARD" '$1 == n {print; exit}' /proc/asound/cards)
		if [ -n "$line" ]; then
			CARD_ID=$(printf '%s\n' "$line" | sed -n 's/.*\[\([^]]*\)\].*/\1/p' | sed 's/[[:space:]]*$//')
			CARD_DESC=${line#* - }
			CARD=$CARD_ID
		fi
	else
		line=$(awk -v id="$CARD" 'match($0, "\\[" id "[ ]*\\]") {print; exit}' /proc/asound/cards)
		if [ -n "$line" ]; then
			card_from_line "$line"
		fi
	fi
else
	find_card || {
		printf '%s\n' "Z-family first-probe checker"
		skip "no Z/Zx/Z SE card in /proc/asound/cards (ZxR ignored)"
		printf '\nChecks: %d PASS, %d FAIL, %d SKIP\n' "$PASS" "$FAIL" "$SKIP"
		printf 'RESULT: SKIP\n'
		exit 77
	}
fi

if [ -z "${CARD:-}" ] || ! [ -r "/proc/asound/$CARD" ]; then
	printf '%s\n' "Z-family first-probe checker"
	skip "card '$CARD' is not readable in /proc/asound"
	printf '\nChecks: %d PASS, %d FAIL, %d SKIP\n' "$PASS" "$FAIL" "$SKIP"
	printf 'RESULT: SKIP\n'
	exit 77
fi

# Prefer the Card Model control; fall back to the /proc description.
card_model_item() {
	local c=$1 out
	out=$(amixer -c "$c" cget 'Card Model' 2>/dev/null || true)
	if [ -n "$out" ]; then
		printf '%s\n' "$out" |
			sed -n "s/.*Item[ #]*0[: ]*'\([^']*\)'.*/\1/p" |
			head -1
		return 0
	fi
	amixer -c "$c" contents 2>/dev/null |
		awk '/name=.Card Model./{f=1;next} f&&/Item[ #]*0/{print;exit}' |
		sed -n "s/.*Item[ #]*0[: ]*'\([^']*\)'.*/\1/p" |
		head -1
}
model_from_ctl=$(card_model_item "$CARD")
MODEL=${Z_MODEL:-${model_from_ctl:-$CARD_DESC}}

case "$MODEL" in
*"Sound Blaster ZxR"*|*ZxR*) MODEL=ZXR ;;
*"Sound Blaster Z SE"*|*"Z SE"*|*ZSE*) MODEL=ZSE ;;
*"Sound Blaster Zx"*|*" Zx"*|*Zx*) MODEL=ZX ;;
*"Sound Blaster Z"*|Z) MODEL=Z ;;
*) MODEL=UNKNOWN ;;
esac

if [ "$MODEL" = ZXR ]; then
	printf '%s\n' "Z-family first-probe checker"
	skip "card '$CARD' is a ZxR; this checker is for Z/Zx/Z SE"
	printf '\nChecks: %d PASS, %d FAIL, %d SKIP\n' "$PASS" "$FAIL" "$SKIP"
	printf 'RESULT: SKIP\n'
	exit 77
fi
if [ "$MODEL" = UNKNOWN ]; then
	printf '%s\n' "Z-family first-probe checker"
	skip "cannot identify '$CARD' as Z/Zx/Z SE (model: $MODEL)"
	printf '\nChecks: %d PASS, %d FAIL, %d SKIP\n' "$PASS" "$FAIL" "$SKIP"
	printf 'RESULT: SKIP\n'
	exit 77
fi

printf '%s\n' "Z-family first-probe checker"
printf '  card: %s (%s, %s)\n' "$CARD" "${CARD_ID:-?}" "$MODEL"
printf '  stage: %s\n' "$STAGE"
note "read-only: no mixer/audio writes"

# --- module / opt-in / override ------------------------------------------

if lsmod | grep -q "^${MOD} "; then
	pass "module $MOD is loaded"
else
	skip "module $MOD is not loaded (probe not attempted)"
	printf '\nChecks: %d PASS, %d FAIL, %d SKIP\n' "$PASS" "$FAIL" "$SKIP"
	printf 'RESULT: SKIP\n'
	exit 77
fi

DEVPATH=$(readlink -f "/sys/class/sound/card${CARD_NUM:-X}/device" 2>/dev/null || true)
if [ -n "$DEVPATH" ] && [ -d "$DEVPATH" ]; then
	BDF=$(basename "$DEVPATH")
	DRIVER=$(basename "$(readlink -f "$DEVPATH/driver" 2>/dev/null)" 2>/dev/null || true)
	OVERRIDE=$(cat "$DEVPATH/driver_override" 2>/dev/null || true)
	SUB=$(cat "$DEVPATH/subsystem_device" 2>/dev/null || true)
	note "PCI $BDF subsystem $SUB driver ${DRIVER:-none} override ${OVERRIDE:-none}"
	if [ "$DRIVER" = "$MODULE" ]; then
		pass "card is bound to $MODULE"
	else
		skip "card is not bound to $MODULE (driver: ${DRIVER:-none})"
		printf '\nChecks: %d PASS, %d FAIL, %d SKIP\n' "$PASS" "$FAIL" "$SKIP"
		printf 'RESULT: SKIP\n'
		exit 77
	fi
	if [ "$OVERRIDE" = "$MODULE" ]; then
		pass "driver_override is $MODULE"
	else
		if [ "$REQUIRE_OPTIN" = 1 ]; then
			fail "driver_override is '${OVERRIDE:-none}', expected $MODULE"
		else
			skip "driver_override is '${OVERRIDE:-none}' (diagnostic mode)"
		fi
	fi
else
	skip "cannot resolve PCI device from /sys/class/sound/card${CARD_NUM:-X}/device"
fi

ZOPT=
for p in /sys/module/${MOD}/parameters/z_family \
	 /sys/module/snd_hda_codec_creative/parameters/z_family; do
	[ -r "$p" ] || continue
	ZOPT=$(cat "$p")
	break
done
case "$ZOPT" in
Y|y|1) pass "z_family opt-in is enabled" ;;
N|n|0) fail "z_family opt-in is 0 but the card is bound" ;;
"") skip "no z_family module parameter (probe may be an older/skeleton build)" ;;
*) fail "z_family has unexpected value '$ZOPT'" ;;
esac

# --- dmesg ---------------------------------------------------------------

if DMESG=$(dmesg 2>/dev/null); then
	if printf '%s\n' "$DMESG" | grep -qE 'first-probe opt-in enabled|z_family=1'; then
		pass "dmesg shows the Z first-probe opt-in"
	else
		if [ "$REQUIRE_OPTIN" = 1 ]; then
			fail "dmesg has no first-probe/opt-in line"
		else
			skip "dmesg opt-in line not found (diagnostic mode)"
		fi
	fi
	if printf '%s\n' "$DMESG" | grep -q 'Z: codec-type Zx, 37 dwords'; then
		pass "dmesg: 37-dword Zx codec-type table"
	else
		TV=$(cat "/sys/module/${MOD}/parameters/type_verbs" 2>/dev/null || true)
		if [ "$TV" = 0 ]; then
			skip "type_verbs=0 (table disabled)"
		else
			fail "dmesg: missing 'Z: codec-type Zx, 37 dwords'"
		fi
	fi
	if printf '%s\n' "$DMESG" | grep -qE 'main codec confirmed|SSID 0x11020028'; then
		pass "dmesg: Z SE main codec confirmed"
	else
		fail "dmesg: missing Z SE codec confirmation (11020028)"
	fi
	if printf '%s\n' "$DMESG" | grep -qE 'DSP ready \(ctefx\.bin|DSP ready'; then
		pass "dmesg: DSP ready"
	else
		fail "dmesg: missing DSP ready"
	fi
	if printf '%s\n' "$DMESG" | grep -qE 'SB-ZSE|Sound Blaster Z SE'; then
		pass "dmesg: card registration/model"
	else
		fail "dmesg: no SB-ZSE/Sound Blaster Z SE line"
	fi
	if printf '%s\n' "$DMESG" | grep -qE 'WARNING:|BUG:|Call Trace|DSP initialisation failed|did not start'; then
		fail "dmesg contains a warning/BUG/bring-up failure"
	else
		pass "dmesg: no WARN/BUG/bring-up failure in the tail"
	fi
else
	skip "dmesg is not readable; expected-line checks skipped"
fi

# --- PCM map -------------------------------------------------------------

pcm_exists() { [ -e "/proc/asound/$CARD/$1" ]; }

if pcm_exists pcm0p && pcm_exists pcm0c; then
	pass "PCM 0 playback+capture registered"
else
	fail "PCM 0 playback/capture missing"
fi

if pcm_exists pcm1p; then
	fail "PCM 1 (Direct) is present but must be absent on Z SE"
else
	pass "PCM 1 (Direct) absent"
fi
if pcm_exists pcm6c; then
	fail "PCM 6 (DBpro RCA) is present but must be absent on Z SE"
else
	pass "PCM 6 (DBpro RCA) absent"
fi

if [ "$STAGE" = S3 ] || [ "$STAGE" = S4 ]; then
	pcm_exists pcm2c && pass "PCM 2 (What U Hear) registered" ||
		fail "PCM 2 (What U Hear) missing"
	pcm_exists pcm3c && pass "PCM 3 (optical in) registered" ||
		fail "PCM 3 (optical in) missing"
	pcm_exists pcm4p && pass "PCM 4 (optical out) registered" ||
		fail "PCM 4 (optical out) missing"
	pcm_exists pcm5p && skip "PCM 5 passthrough present (optional)" ||
		skip "PCM 5 passthrough absent (optional)"
else
	for p in pcm2c pcm3c pcm4p; do
		if pcm_exists "$p"; then
			skip "$p present already; S3 check not required at $STAGE"
		else
			skip "$p absent at $STAGE (S3)"
		fi
	done
	pcm_exists pcm5p && skip "PCM 5 present (optional)" ||
		skip "PCM 5 absent (optional)"
fi

# --- amixer controls -----------------------------------------------------

if ! SCONTROLS=$(amixer -c "$CARD" scontrols 2>/dev/null); then
	fail "amixer cannot open card '$CARD'"
else
	CTL_NAMES=$(printf '%s\n' "$SCONTROLS" |
		sed -n "s/^Simple mixer control '\(.*\)',[0-9]*$/\1/p")

	has_ctl() { printf '%s\n' "$CTL_NAMES" | grep -Fqx -- "$1"; }
	has_prefix() { printf '%s\n' "$CTL_NAMES" | grep -Fq -- "$1"; }

	for c in "Master Playback Volume" "Master Playback Switch"; do
		has_ctl "$c" && pass "control: $c" || fail "missing control: $c"
	done

	val=$(card_model_item "$CARD")
	case "$val" in
	*"Sound Blaster Z SE"*) pass "Card Model is Sound Blaster Z SE" ;;
	*) fail "Card Model is '${val:-?}', expected Sound Blaster Z SE" ;;
	esac

	# AE-only names (never on any Z card)
	for c in \
		"Head Unit Output" "Head Unit Playback Volume" \
		"Head Unit Playback Switch" "Head Unit Display" \
		"Head Unit Auto Switch" "Head Unit 3.5mm Phones Plugged" \
		"Head Unit 3.5mm Mic Plugged" "Head Unit Phantom Power" \
		"DAC Filter" "Direct Mode Switch" "Headphone Virtualization Switch" \
		"Line Out Virtualization Switch" "Multipurpose Input Select" \
		"Mic Monitor Used Since Power-up" "Headphone Gain"; do
		if has_ctl "$c"; then
			fail "AE-only control exposed: $c"
		fi
	done
	for c in "Head Unit "; do
		if has_prefix "$c"; then
			fail "AE-only Head Unit control exposed"
			break
		fi
	done

	# ZxR-only names
	for c in "Direct Output" "ACM 600 Ohm Gain" "Rear RCA In Mute Switch"; do
		has_ctl "$c" && fail "ZxR-only control exposed: $c"
	done

	# Minimal S1/S2: no family extras.
	if [ "$STAGE" = S1 ] || [ "$STAGE" = S2 ]; then
		for c in "Output Select" "Speaker Config" "Enable InFX Capture Switch" \
			"Mic Monitor Playback Switch" "Optical Out Playback Switch" \
			"Optical Out Mirror Switch" "Scout Mode"; do
			has_ctl "$c" && fail "control beyond minimal $STAGE: $c"
		done
		for c in "FX " "Speaker Level" "Speaker Distance" \
			"Speaker Polarity" "Mic EQ"; do
			has_prefix "$c" && fail "control group beyond minimal $STAGE: $c"
		done
	else
		for c in "Optical Out Playback Switch" "Optical Out Mirror Switch"; do
			has_ctl "$c" || skip "optional optical control absent: $c"
		done
		for c in "FX " "Enable InFX" "Speaker Level" "Speaker Distance"; do
			has_prefix "$c" && skip "full FX/speaker control present (later stage): $c"
		done
	fi
fi

# --- summary -------------------------------------------------------------

printf '\nChecks: %d PASS, %d FAIL, %d SKIP\n' "$PASS" "$FAIL" "$SKIP"
if [ "$FAIL" -gt 0 ]; then
	printf 'RESULT: FAIL (%d failed)\n' "$FAIL"
	exit 1
fi
if [ "$PASS" -eq 0 ]; then
	printf 'RESULT: SKIP\n'
	exit 77
fi
printf 'RESULT: PASS\n'
exit 0
