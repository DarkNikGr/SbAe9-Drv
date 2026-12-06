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
# This is the S1-S4 gate from docs/dev/reverse/05m-zse-matrix.md:
#   - module/opt-in/override state, z_probe_ready bit 4 and exact dmesg;
#   - /proc/asound PCM map: pcm0p only at S1/S2 (pcm0c absent); PCM
#     2c/3c/4p at S3/S4, 1/6 absent, 2p/5p profile-optional at S3/S4;
#   - minimal S1/S2 amixer controls, S3 optical controls and the full Z3
#     control surface at S4, with forbidden AE/ZxR names.
#
# It never writes to the card, never plays audio and never reloads a module.
#
# Environment:
#   Z_PROBE_STAGE=S1|S2|S3|S4   default S1
#       S1: pcm0p only, no pcm0c, bit 4, Master Volume/Switch + Card
#           Model, and the exact minimal control whitelist.
#       S2: the same S1 contract after the operator's reload and
#           suspend/resume cycles. The read-only checker also looks for
#           reload and PM evidence in dmesg; missing evidence is a SKIP.
#       S3: S1 plus PCM 2c/3c/4p; PCM 2p/5p are profile-optional, PCM
#           1/6 and pcm0c are always forbidden.
#       S4: the full Z/Zx/Z SE 82-control surface (Input Select optional)
#           plus the S3 PCM map; ZxR-only and AE-only names are rejected.
#           The optional Zx Headphone Jack is accepted on Zx only.
#   Z_MODEL=Z|Zx|ZSE            override model detection for diagnostics.
#   Z_REQUIRE_OPTIN=0           do not fail a bound card whose opt-in
#                               evidence is missing (diagnostic only).
#   Z_PROBE_ROOT=<dir>          test-only fake root for /proc and /sys;
#                               amixer/dmesg/lsmod still come from PATH.
#                               Used by tests/z-family-probe-test.sh.
#
# Exit: 0 PASS, 1 FAIL, 77 SKIP (no Z-family card / not our driver).

set -u
LC_ALL=C
export LC_ALL

PROG=${0##*/}
STAGE=${Z_PROBE_STAGE:-S1}
REQUIRE_OPTIN=${Z_REQUIRE_OPTIN:-1}
MOD=snd_hda_codec_creative
MODULE=snd-hda-codec-creative

# Test-only fake root. Empty means the real system; the checks below only
# ever read from $PROC/$SYS, so a fake tree cannot escape to the host.
ROOT=${Z_PROBE_ROOT:-}
if [ -n "$ROOT" ]; then
	case $ROOT in
	/*) ;;
	*) echo "$PROG: Z_PROBE_ROOT must be an absolute path" >&2; exit 2 ;;
	esac
	if [ "$ROOT" = / ] || [ ! -d "$ROOT" ]; then
		echo "$PROG: Z_PROBE_ROOT: not a test directory: $ROOT" >&2
		exit 2
	fi
fi
PROC=$ROOT/proc
SYS=$ROOT/sys

PASS=0
FAIL=0
SKIP=0
CARD=
CARD_NUM=
CARD_ID=
CARD_DESC=
MODEL=
EXPECT_MODEL_STR=
BDF=
DMESG=
DMESG_OK=0
ZPR=
ZPR_BIT4=0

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
	done < "$PROC/asound/cards"
	return 1
}

if [ $# -ge 1 ] && [ -n "$1" ]; then
	CARD=$1
	# A number is matched as the first field; an id in brackets.
	if printf '%s' "$CARD" | grep -qE '^[0-9]+$'; then
		CARD_NUM=$CARD
		line=$(awk -v n="$CARD" '$1 == n {print; exit}' "$PROC/asound/cards")
		if [ -n "$line" ]; then
			CARD_ID=$(printf '%s\n' "$line" | sed -n 's/.*\[\([^]]*\)\].*/\1/p' | sed 's/[[:space:]]*$//')
			CARD_DESC=${line#* - }
			CARD=$CARD_ID
		fi
	else
		line=$(awk -v id="$CARD" 'match($0, "\\[" id "[ ]*\\]") {print; exit}' "$PROC/asound/cards")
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

if [ -z "${CARD:-}" ] || ! [ -r "$PROC/asound/$CARD" ]; then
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
classify_model() {
	case "$1" in
	*"Sound Blaster ZxR"*|*ZxR*) printf '%s\n' ZXR ;;
	*"Sound Blaster Z SE"*|*"Z SE"*|*ZSE*) printf '%s\n' ZSE ;;
	*"Sound Blaster Zx"*|*" Zx"*|*Zx*) printf '%s\n' ZX ;;
	*"Sound Blaster Z"*|Z) printf '%s\n' Z ;;
	*) printf '%s\n' UNKNOWN ;;
	esac
}

model_name() {
	case "$1" in
	Z) printf '%s\n' "Sound Blaster Z" ;;
	ZX) printf '%s\n' "Sound Blaster Zx" ;;
	ZSE) printf '%s\n' "Sound Blaster Z SE" ;;
	*) printf '%s\n' "$1" ;;
	esac
}

model_from_ctl=$(card_model_item "$CARD")
desc_model=$(classify_model "$CARD_DESC")
ctl_model=$(classify_model "$model_from_ctl")
if [ -n "${Z_MODEL:-}" ]; then
	MODEL=$(classify_model "$Z_MODEL")
elif [ "$ctl_model" != UNKNOWN ]; then
	MODEL=$ctl_model
else
	MODEL=$desc_model
fi

# The Card Model value must agree with the selected card, not just with the
# model string that amixer happened to return. Prefer an explicit Z_MODEL,
# then the /proc description, and only then the Card Model-derived model.
if [ -n "${Z_MODEL:-}" ]; then
	EXPECT_MODEL_STR=$(model_name "$(classify_model "$Z_MODEL")")
elif [ "$desc_model" != UNKNOWN ]; then
	EXPECT_MODEL_STR=$(model_name "$desc_model")
else
	EXPECT_MODEL_STR=$(model_name "$MODEL")
fi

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

DEVPATH=$(readlink -f "$SYS/class/sound/card${CARD_NUM:-X}/device" 2>/dev/null || true)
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
for p in "$SYS/module/${MOD}/parameters/z_family" \
	 "$SYS/module/snd_hda_codec_creative/parameters/z_family"; do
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

ZPR=
for p in "$SYS/module/${MOD}/parameters/z_probe_ready" \
	 "$SYS/module/snd_hda_codec_creative/parameters/z_probe_ready"; do
	[ -r "$p" ] || continue
	ZPR=$(cat "$p")
	break
done
case "$ZPR" in
"")
	fail "z_probe_ready parameter is not exposed (C8b/C8c missing)"
	;;
*[!0-9]*)
	fail "z_probe_ready has unexpected value '$ZPR'"
	;;
*)
	if [ $((ZPR & 4)) -ne 0 ]; then
		ZPR_BIT4=1
		pass "z_probe_ready has the Z SE bit 4 (value $ZPR)"
	else
		fail "z_probe_ready value $ZPR lacks the Z SE bit 4"
	fi
	;;
esac

# --- dmesg ---------------------------------------------------------------

if DMESG=$(dmesg 2>/dev/null); then
	DMESG_OK=1
	dm_lit() { printf '%s\n' "$DMESG" | grep -qF -- "$1"; }
	dm_re() { printf '%s\n' "$DMESG" | grep -qE -- "$1"; }

	if dm_lit 'Sound Blaster Z SE detected: first-probe opt-in enabled'; then
		pass "dmesg: Z SE first-probe opt-in"
	else
		if [ "$REQUIRE_OPTIN" = 1 ]; then
			fail "dmesg has no 'Sound Blaster Z SE detected: first-probe opt-in enabled'"
		else
			skip "dmesg opt-in line not found (diagnostic mode)"
		fi
	fi
	if dm_re 'Z SE: GCAP 0x[0-9a-fA-F]+, STATESTS 0x[0-9a-fA-F]+, output SD base 0x[0-9a-fA-F]+'; then
		pass "dmesg: Z SE GCAP/STATESTS/output SD base"
	else
		fail "dmesg: missing 'Z SE: GCAP 0x..., STATESTS 0x..., output SD base 0x...'"
	fi
	if dm_lit 'Z: codec-type Zx, 37 dwords'; then
		pass "dmesg: 37-dword Zx codec-type table"
	else
		TV=$(cat "$SYS/module/${MOD}/parameters/type_verbs" 2>/dev/null || true)
		if [ "$TV" = 0 ]; then
			skip "type_verbs=0 (table disabled)"
		else
			fail "dmesg: missing 'Z: codec-type Zx, 37 dwords'"
		fi
	fi
	if dm_lit 'Z SE: main codec confirmed (SSID 0x11020028)'; then
		pass "dmesg: Z SE main codec confirmed"
	else
		fail "dmesg: missing 'Z SE: main codec confirmed (SSID 0x11020028)'"
	fi
	if dm_lit 'Z SE: DSP ready (ctefx.bin, 0x40004 = 1)'; then
		pass "dmesg: Z SE DSP ready"
	else
		fail "dmesg: missing 'Z SE: DSP ready (ctefx.bin, 0x40004 = 1)'"
	fi
	if dm_lit 'Z SE: PCM 0 path ready (stage 2)'; then
		pass "dmesg: Z SE PCM 0 path ready (stage 2)"
	else
		fail "dmesg: missing 'Z SE: PCM 0 path ready (stage 2)' (need z_hw_stage=2)"
	fi
	if dm_re 'IRQ [0-9]+ registered'; then
		pass "dmesg: IRQ registered"
	else
		fail "dmesg: missing 'IRQ N registered'"
	fi
	if dm_lit 'Z SE: first-probe card registered (no debugfs yet)'; then
		pass "dmesg: Z SE first-probe card registered"
	else
		fail "dmesg: missing 'Z SE: first-probe card registered (no debugfs yet)'"
	fi
	if dm_re 'WARNING:|BUG:|Call Trace|DSP initialisation failed|did not start|Z SE: main codec rejected|HDA/codec probe failed|Z SE: codec setup failed|Z SE: output switch failed|codec SSID .* not supported'; then
		fail "dmesg contains a warning/BUG/bring-up failure"
	else
		pass "dmesg: no WARN/BUG/bring-up failure in the tail"
	fi
else
	skip "dmesg is not readable; expected-line checks skipped"
fi

# --- S2 reload / suspend evidence ----------------------------------------

if [ "$STAGE" = S2 ]; then
	if [ "$DMESG_OK" = 1 ]; then
		reloads=$(printf '%s\n' "$DMESG" |
			grep -cF 'Z SE: first-probe card registered' || true)
		if [ "$reloads" -ge 2 ]; then
			pass "S2: module reload observed ($reloads probe registrations)"
		elif [ "$reloads" -eq 1 ]; then
			skip "S2: no module reload observed (1 probe registration); run the S2 reload loop"
		else
			fail "S2: no probe registration observed in dmesg"
		fi
		if printf '%s\n' "$DMESG" | grep -qE 'PM: suspend entry' &&
		   printf '%s\n' "$DMESG" | grep -qE 'PM: suspend exit'; then
			pass "S2: suspend/resume observed"
		else
			skip "S2: no suspend/resume evidence (VM/remote or suspend not run)"
		fi
	else
		skip "S2: dmesg unavailable; reload/suspend evidence not checked"
	fi
	if [ "$ZPR_BIT4" = 1 ]; then
		pass "S2: z_probe_ready still has bit 4 (value $ZPR)"
	fi
fi

# --- PCM map -------------------------------------------------------------

pcm_exists() { [ -e "$PROC/asound/$CARD/$1" ]; }

if pcm_exists pcm0p; then
	pass "PCM 0 playback registered (pcm0p)"
else
	fail "PCM 0 playback missing (pcm0p)"
fi
if pcm_exists pcm0c; then
	fail "PCM 0 capture (pcm0c) present; C5's Z default profile is playback-only"
else
	pass "PCM 0 capture (pcm0c) absent"
fi

if pcm_exists pcm1p || pcm_exists pcm1c; then
	fail "PCM 1 (Direct) is present but must be absent on Z SE"
else
	pass "PCM 1 (Direct) absent"
fi
if pcm_exists pcm6c || pcm_exists pcm6p; then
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
	# PCM 2 is a capture device in the C5 Z profile; a playback endpoint
	# is only accepted when a card profile actually exposes one.
	pcm_exists pcm2p && pass "PCM 2 playback present (profile-allowed)" ||
		skip "PCM 2 playback absent (profile maps PCM 2 to capture)"
	pcm_exists pcm5p && skip "PCM 5 passthrough present (optional)" ||
		skip "PCM 5 passthrough absent (optional)"
	for p in pcm3p pcm4c pcm5c; do
		if pcm_exists "$p"; then
			fail "$p present but the Z3 profile maps that PCM in the other direction"
		else
			skip "$p absent (opposite direction; expected)"
		fi
	done
else
	for p in pcm2c pcm3p pcm4p; do
		if pcm_exists "$p"; then
			fail "$p present at $STAGE; S1/S2 expect PCM 2/3/4 absent"
		else
			skip "$p absent at $STAGE (S3)"
		fi
	done
	for p in pcm2p pcm3c pcm4c pcm5c; do
		if pcm_exists "$p"; then
			fail "$p present at $STAGE; S1/S2 expect PCM 2/3/4 absent"
		else
			skip "$p absent at $STAGE (S3)"
		fi
	done
	pcm_exists pcm5p && skip "PCM 5 present (optional)" ||
		skip "PCM 5 absent (optional)"
fi

if [ "$STAGE" = S3 ] || [ "$STAGE" = S4 ]; then
	skip "PCM 2/3 capture and PCM 4/5 playback runtime not exercised (hardware-dependent)"
fi

# --- amixer controls -----------------------------------------------------

# Ordered Z/Zx/Z SE golden scontrols map (02c/02d), including the planned
# Input Select. The 82-name list is split below so S4 can distinguish a
# missing required control from the optional planned one.
full_z_controls() {
	cat <<'EOF'
Optical Out Playback Switch
Optical Out Mirror Switch
Master Playback Volume
Mic Gain Capture Volume
Capture Volume
Capture Switch
Input Select
Enable InFX Capture Switch
Noise Reduction Capture Switch
Noise Reduction Capture Volume
Acoustic Echo Cancellation Capture Switch
Mic Smart Volume Capture Switch
Mic Smart Volume Capture Volume
Voice Focus Capture Switch
Voice Focus Capture Volume
Voice Morphing Capture Switch
Voice Morphing Preset Capture Enum
Mic EQ Capture Switch
Mic EQ Band 0 Capture Volume
Mic EQ Band 1 Capture Volume
Mic EQ Band 2 Capture Volume
Mic EQ Band 3 Capture Volume
Mic EQ Band 4 Capture Volume
Mic EQ Band 5 Capture Volume
Mic EQ Band 6 Capture Volume
Mic EQ Band 7 Capture Volume
FX Surround Switch
FX Surround Volume
FX Dialog Plus Switch
FX Dialog Plus Volume
FX Smart Volume Switch
FX Smart Volume Volume
FX Smart Volume Mode
FX Crystalizer Switch
FX Crystalizer Volume
EQ Switch
EQ Pre-gain Volume
EQ 31Hz Volume
EQ 62Hz Volume
EQ 125Hz Volume
EQ 250Hz Volume
EQ 500Hz Volume
EQ 1kHz Volume
EQ 2kHz Volume
EQ 4kHz Volume
EQ 8kHz Volume
EQ 16kHz Volume
FX Bass Crossover (10 Hz)
FX Bass Switch
FX Bass Volume
SBX Switch
EQ Preset
Speaker Config
Scout Mode
Output Select
Mic Monitor Playback Switch
Mic Monitor Playback Volume
Speaker Level Front L Volume
Speaker Level Front R Volume
Speaker Level Center Volume
Speaker Level Sub Volume
Speaker Level Rear L Volume
Speaker Level Rear R Volume
Speaker Distance Front L
Speaker Distance Front R
Speaker Distance Center
Speaker Distance Sub
Speaker Distance Rear L
Speaker Distance Rear R
Bass Redirect Switch
Bass Redirect Crossover
Full-Range Front Speakers
Full-Range Rear Speakers
Bass Redirect Sub Boost Switch
Speaker EQ Switch
Speaker Polarity Invert Front L Switch
Speaker Polarity Invert Front R Switch
Speaker Polarity Invert Center Switch
Speaker Polarity Invert Sub Switch
Speaker Polarity Invert Rear L Switch
Speaker Polarity Invert Rear R Switch
Master Playback Switch
EOF
}
FULL_Z_CONTROLS=$(full_z_controls)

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
	if [ "$val" = "$EXPECT_MODEL_STR" ]; then
		pass "Card Model is $EXPECT_MODEL_STR"
	else
		fail "Card Model is '${val:-?}', expected ${EXPECT_MODEL_STR:-?}"
	fi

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
	if has_prefix "Head Unit "; then
		fail "AE-only Head Unit control exposed"
	fi
	for c in "DBpro " "ZxR "; do
		if has_prefix "$c"; then
			fail "AE/ZxR control prefix exposed: $c"
			break
		fi
	done

	# ZxR-only names (never on Z/Zx/Z SE)
	for c in "Direct Output" "ACM 600 Ohm Gain" "Rear RCA In Mute Switch"; do
		has_ctl "$c" && fail "ZxR-only control exposed: $c"
	done

	# AE/generic bit-depth controls are never part of the Z family map.
	for c in "PCM Bit Depth" "Capture Bit Depth"; do
		has_ctl "$c" && fail "AE/generic bit-depth control exposed: $c"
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
		# Exact S1/S2 set: the two Master controls, plus Card Model when
		# this amixer build lists card-interface controls. The Z family
		# pcm_init returns before the AE bit-depth/capture controls.
		while IFS= read -r c; do
			case "$c" in
			''|"Master Playback Volume"|"Master Playback Switch"|"Card Model") ;;
			*) fail "unexpected $STAGE control: $c" ;;
			esac
		done <<< "$CTL_NAMES"
	elif [ "$STAGE" = S3 ]; then
		# S3 adds the main-codec optical path, so both optical mixer
		# controls are required. Mic/FX controls are still C7/later work.
		for c in "Optical Out Playback Switch" "Optical Out Mirror Switch"; do
			has_ctl "$c" && pass "control: $c" || fail "missing control: $c"
		done
		if has_ctl "Headphone Jack"; then
			if [ "$MODEL" = ZX ]; then
				skip "optional Zx Headphone Jack present"
			else
				fail "Zx-only control exposed on $MODEL: Headphone Jack"
			fi
		fi
	else
		# S4: the complete Z/Zx/Z SE control surface. Input Select is
		# planned but not implemented in this tree, so it is optional.
		if has_ctl "Input Select"; then
			pass "S4: optional Input Select present"
		else
			skip "S4: optional Input Select absent (planned)"
		fi
		total=0
		present=0
		missing=0
		while IFS= read -r c; do
			[ -n "$c" ] || continue
			[ "$c" = "Input Select" ] && continue
			total=$((total + 1))
			if has_ctl "$c"; then
				present=$((present + 1))
			else
				fail "S4 missing full-surface control: $c"
				missing=$((missing + 1))
			fi
		done <<< "$FULL_Z_CONTROLS"
		if [ "$missing" -eq 0 ]; then
			pass "S4 full Z-family surface: $present/$total required controls present"
		fi
		if has_ctl "Headphone Jack"; then
			if [ "$MODEL" = ZX ]; then
				skip "optional Zx Headphone Jack present"
			else
				fail "Zx-only control exposed on $MODEL: Headphone Jack"
			fi
		fi
		while IFS= read -r c; do
			case "$c" in
			''|"Card Model"|"Input Select"|"Headphone Jack") continue ;;
			esac
			if ! printf '%s\n' "$FULL_Z_CONTROLS" | grep -Fqx -- "$c"; then
				fail "unexpected S4 control: $c"
			fi
		done <<< "$CTL_NAMES"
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
