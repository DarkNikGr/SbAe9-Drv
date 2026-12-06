#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Read-only-ish Z-family PipeWire/ACP configuration checker.
#
#   tests/z-family-config.sh [CARD]
#
# CARD is an ALSA card index or id. Without it, the first Z/Zx/Z SE card is
# auto-detected. The test SKIPs unless a Z-family card is present.
#
# It verifies:
#   - udev ACP_PROFILE_SET=creative-z.conf and the model name;
#   - /usr/share/alsa-card-profile/.../creative-z.conf and
#     .../paths/creative-z-output.conf exist and contain the Z map;
#   - spa-acp-tool's profile set/count/names and PCM device strings;
#   - pactl's card profile set and required profiles;
#   - pactl can switch to the 5.1 profile and back, with the expected
#     sinks/sources and without AE/ZxR-only devices.
#
# Exit: 0 PASS, 1 FAIL, 77 SKIP.
#
# Environment:
#   Z_MODEL=Z|Zx|ZSE       override the detected model (diagnostics only)
#   Z_PROFILE_FILE=...     alternate installed profile set path
#   Z_PATH_FILE=...        alternate installed output path path
#   Z_PROFILE_NAME=...     alternate ACP profile-set name (default creative-z.conf)
#   Z_KEEP_PROFILE=1       do not restore the original active profile on failure
#
# The test temporarily changes the card's active profile to the 5.1 profile
# and restores the original on exit. It never writes driver/ALSA controls.
# No QEMU.

set -u
LC_ALL=C
export LC_ALL

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
PROFILE_NAME=${Z_PROFILE_NAME:-creative-z.conf}
PROFILE_FILE=${Z_PROFILE_FILE:-/usr/share/alsa-card-profile/mixer/profile-sets/$PROFILE_NAME}
PATH_FILE=${Z_PATH_FILE:-/usr/share/alsa-card-profile/mixer/paths/creative-z-output.conf}
Z_MODEL=${Z_MODEL:-}
Z_KEEP_PROFILE=${Z_KEEP_PROFILE:-0}

CARD=${1:-}
IDX=
MODEL=
PACTL_CARD=
ORIG_PROFILE=
RESTORED=0
TMP=
FAIL=0

# Counters for the final summary.
N_PROFILES=0
N_REQUIRED=7
N_PROFILE_MISSING=0
N_PROFILE_EXTRA=0
N_SINKS=0
N_SOURCES=0
N_FORBIDDEN=0
FILE_STATE=not-checked
UDEV_STATE=not-checked
PACTL_STATE=not-checked
SWITCH_STATE=not-checked

cleanup() {
	[ -n "$TMP" ] && rm -rf "$TMP"
}

restore_profile() {
	[ "$Z_KEEP_PROFILE" = 1 ] && return 0
	[ "$RESTORED" = 1 ] && return 0
	[ -n "$PACTL_CARD" ] && [ -n "$ORIG_PROFILE" ] || return 0
	pactl set-card-profile "$PACTL_CARD" "$ORIG_PROFILE" >/dev/null 2>&1 || {
		echo "WARN: could not restore card profile '$ORIG_PROFILE'" >&2
		return 0
	}
	RESTORED=1
}

trap 'restore_profile; cleanup' EXIT

skip() {
	echo "SKIP: $* (profiles=0/$N_REQUIRED missing=0 extra=0 sinks=0 sources=0 forbidden=0 files=not-checked udev=not-checked pactl=not-checked switch=not-checked)"
	exit 77
}

fail() {
	echo "FAIL: $* (profiles=0/$N_REQUIRED missing=0 extra=0 sinks=0 sources=0 forbidden=0 files=not-checked udev=not-checked pactl=not-checked switch=not-checked)"
	exit 1
}

need_tools() {
	local t
	for t in amixer udevadm spa-acp-tool pactl; do
		command -v "$t" >/dev/null 2>&1 ||
			skip "$t not installed"
	done
}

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

card_model_from_udev() {
	local idx=$1 props m id
	props=$(udevadm info --query=property --path="/sys/class/sound/card$idx" 2>/dev/null || true)
	m=$(printf '%s\n' "$props" | sed -n 's/^ID_MODEL_FROM_DATABASE=//p' | head -1)
	if [ -n "$m" ]; then
		model_from_string "$m"
		return 0
	fi
	if [ -r "/proc/asound/card$idx/id" ]; then
		id=$(cat "/proc/asound/card$idx/id" 2>/dev/null || true)
		model_from_string "$id"
		return 0
	fi
	echo ""
}

card_index_from_arg() {
	local c=$1 idx
	idx=$(amixer -c "$c" info 2>/dev/null |
		sed -n 's/^Card hw:\([0-9][0-9]*\).*/\1/p' | head -1)
	[ -n "$idx" ] || idx=$c
	echo "$idx"
}

detect_card() {
	local p idx m
	for p in /sys/class/sound/card[0-9]*; do
		[ -e "$p" ] || continue
		idx=${p##*card}
		m=$(card_model_from_udev "$idx" 2>/dev/null || true)
		case "$m" in
		Z|Zx|ZSE)	echo "$idx"; return 0 ;;
		esac
	done
	return 1
}

need_tools

if [ -z "$CARD" ]; then
	CARD=$(detect_card || true)
	[ -n "$CARD" ] || skip "no Z-family card detected"
fi

if ! amixer -c "$CARD" info >/dev/null 2>&1; then
	skip "card '$CARD' not found"
fi
IDX=$(card_index_from_arg "$CARD")
[ -e "/sys/class/sound/card$IDX" ] || skip "card '$CARD' has no sysfs node"

MODEL=${Z_MODEL:-$(card_model_from_udev "$IDX" 2>/dev/null || true)}
if [ -z "$MODEL" ]; then
	skip "card '$CARD' is not a detected Z-family card"
fi
case "$MODEL" in
Z|Zx|ZSE) ;;
ZxR)	skip "ZxR is outside the Z/Zx/Z SE profile map" ;;
*)	fail "bad model '$MODEL' (want Z, Zx or ZSE)" ;;
esac

TMP=$(mktemp -d) || fail "mktemp failed"

# ---------------------------------------------------------------------------
# 1. udev properties
# ---------------------------------------------------------------------------
PROPS=$(udevadm info --query=property --path="/sys/class/sound/card$IDX" 2>/dev/null || true)
ACP=$(printf '%s\n' "$PROPS" | sed -n 's/^ACP_PROFILE_SET=//p' | head -1)
UDEV_MODEL=$(printf '%s\n' "$PROPS" | sed -n 's/^ID_MODEL_FROM_DATABASE=//p' | head -1)
UDEV_STATE=ok
if [ "$ACP" != "$PROFILE_NAME" ]; then
	echo "UDEV: ACP_PROFILE_SET='${ACP:-missing}' want '$PROFILE_NAME'"
	UDEV_STATE=fail
	FAIL=1
fi
if [ -n "$UDEV_MODEL" ]; then
	um=$(model_from_string "$UDEV_MODEL")
	if [ "$um" != "$MODEL" ]; then
		echo "UDEV: model '$UDEV_MODEL' maps to '${um:-?}', want '$MODEL'"
		UDEV_STATE=fail
		FAIL=1
	fi
else
	echo "UDEV: ID_MODEL_FROM_DATABASE missing"
	UDEV_STATE=fail
	FAIL=1
fi

# ---------------------------------------------------------------------------
# 2. Installed profile set / output path
# ---------------------------------------------------------------------------
FILE_STATE=ok
for f in "$PROFILE_FILE" "$PATH_FILE"; do
	if [ ! -r "$f" ]; then
		echo "FILE: missing $f"
		FILE_STATE=fail
		FAIL=1
	fi
done

if [ -r "$PROFILE_FILE" ]; then
	grep -q '^\[General\]' "$PROFILE_FILE" ||
		{ echo "FILE: $PROFILE_FILE has no [General]"; FILE_STATE=fail; FAIL=1; }
	grep -q 'auto-profiles[[:space:]]*=[[:space:]]*no' "$PROFILE_FILE" ||
		{ echo "FILE: $PROFILE_FILE does not set auto-profiles=no"; FILE_STATE=fail; FAIL=1; }
	grep -q 'paths-output[[:space:]]*=[[:space:]]*creative-z-output' "$PROFILE_FILE" ||
		{ echo "FILE: $PROFILE_FILE lacks paths-output=creative-z-output"; FILE_STATE=fail; FAIL=1; }
	grep -q 'paths-input[[:space:]]*=[[:space:]]*analog-input' "$PROFILE_FILE" ||
		{ echo "FILE: $PROFILE_FILE lacks paths-input=analog-input"; FILE_STATE=fail; FAIL=1; }
	for m in analog-stereo analog-surround-51 optical_out optical_in what_u_hear; do
		grep -q "\[Mapping $m\]" "$PROFILE_FILE" ||
			{ echo "FILE: $PROFILE_FILE lacks [Mapping $m]"; FILE_STATE=fail; FAIL=1; }
	done
	for bad in 'line_in' 'rear_rca' 'hw:%f,6' 'hw:%f,1' 'creative-zxr' 'DBpro' 'ZxR' 'Direct Stereo'; do
		if grep -q -- "$bad" "$PROFILE_FILE"; then
			echo "FILE: $PROFILE_FILE contains forbidden '$bad'"
			FILE_STATE=fail
			N_FORBIDDEN=$((N_FORBIDDEN + 1))
			FAIL=1
		fi
	done
fi

if [ -r "$PATH_FILE" ]; then
	grep -q '^\[Element Master\]' "$PATH_FILE" ||
		{ echo "FILE: $PATH_FILE lacks [Element Master]"; FILE_STATE=fail; FAIL=1; }
	if grep -q '^\[Element Output Select\]' "$PATH_FILE"; then
		echo "FILE: $PATH_FILE must not map Output Select"
		FILE_STATE=fail
		N_FORBIDDEN=$((N_FORBIDDEN + 1))
		FAIL=1
	fi
fi

# ---------------------------------------------------------------------------
# 3. spa-acp-tool profile set: count, names, device strings
# ---------------------------------------------------------------------------
SPA_OUT=$(spa-acp-tool -c "$IDX" -p "device.profile-set=$PROFILE_NAME" list-verbose 2>&1) ||
	fail "spa-acp-tool failed for card $IDX/profile $PROFILE_NAME"
printf '%s\n' "$SPA_OUT" > "$TMP/spa.out"

N_PROFILES=$(printf '%s\n' "$SPA_OUT" |
	sed -n 's/^card [0-9][0-9]*: profiles:\([0-9][0-9]*\).*/\1/p' | head -1)
[ -n "$N_PROFILES" ] ||
	fail "spa-acp-tool did not report a profile count"

printf '%s\n' "$SPA_OUT" |
	sed -n 's/^[[:space:]]*\*\{0,1\}[[:space:]]*profile [0-9][0-9]*: name:"\([^"]*\)".*/\1/p' > "$TMP/spa.names"

REQUIRED=(
	"output:analog-stereo+input:analog-stereo"
	"output:analog-surround-51+input:analog-stereo"
	"output:analog-stereo"
	"output:analog-surround-51"
	"input:analog-stereo"
	"basic:output:analog-stereo+input:analog-stereo"
	"basic:output:analog-surround-51+input:analog-stereo"
)

for p in "${REQUIRED[@]}"; do
	if ! grep -Fxq "$p" "$TMP/spa.names"; then
		echo "SPA: missing profile '$p'"
		N_PROFILE_MISSING=$((N_PROFILE_MISSING + 1))
		FAIL=1
	fi
done

n_names=$(grep -c . "$TMP/spa.names" || true)
if [ "$N_PROFILES" -ne "$n_names" ]; then
	echo "SPA: count $N_PROFILES != names $n_names"
	FAIL=1
fi
if [ "$N_PROFILES" -lt 8 ] || [ "$N_PROFILES" -gt 9 ]; then
	echo "SPA: unexpected profile count $N_PROFILES (want 8 or 9: off + 7 + optional pro-audio)"
	FAIL=1
fi

while IFS= read -r p; do
	[ -n "$p" ] || continue
	case "$p" in
	off|pro-audio) ;;
	*)	if ! printf '%s\n' "${REQUIRED[@]}" | grep -Fxq "$p"; then
			echo "SPA: unexpected profile '$p'"
			N_PROFILE_EXTRA=$((N_PROFILE_EXTRA + 1))
			FAIL=1
		fi
		;;
	esac
done < "$TMP/spa.names"

for dev in 'name:"analog-stereo"' 'name:"analog-surround-51"' \
	   'name:"optical_in"' 'name:"optical_out"' 'name:"what_u_hear"'; do
	grep -Fq "$dev" "$TMP/spa.out" ||
		{ echo "SPA: missing device $dev"; FAIL=1; }
done

for bad in 'name:"line_in"' 'name:"rear_rca"' 'hw:%f,6' 'hw:%f,1' \
	   'DBpro' 'ZxR' 'AE-9' 'AE-7' 'Direct Stereo' 'direct-stereo'; do
	if grep -Fq -- "$bad" "$TMP/spa.out"; then
		echo "SPA: forbidden token '$bad'"
		N_FORBIDDEN=$((N_FORBIDDEN + 1))
		FAIL=1
	fi
done

# ---------------------------------------------------------------------------
# 4. pactl card: identify, profile set, required profiles
# ---------------------------------------------------------------------------
pactl_card_block() {
	LC_ALL=C pactl list cards 2>/dev/null | awk -v idx="$IDX" '
		/^Card #/ {
			if (found) { print block; exit }
			inb = 1; found = 0; block = ""; next
		}
		inb { block = block $0 "\n" }
		inb && /api.alsa.card = / {
			v = $0
			sub(/.*api.alsa.card = "/, "", v)
			sub(/".*/, "", v)
			if (v == idx) found = 1
		}
		inb && /^$/ {
			if (found) { print block; exit }
		}
	'
}

pactl_field() {
	local field=$1
	pactl_card_block | sed -n "s/^[[:space:]]*$field: //p" | head -1
}

pactl_property() {
	local prop=$1
	pactl_card_block | sed -n "s/^[[:space:]]*$prop = \"\\(.*\\)\"/\\1/p" | head -1
}

pactl_profile_has() {
	local p=$1
	pactl_card_block | awk -v p="$p" 'index($0, "\t\t" p ":") == 1 { found=1 } END { exit !found }'
}

pactl_sinks() {
	pactl list short sinks 2>/dev/null |
		awk -v p="$SINK_PREFIX" 'index($2, p) == 1 { print $2 }'
}

pactl_sources() {
	pactl list short sources 2>/dev/null |
		awk -v p="$SOURCE_PREFIX" 'index($2, p) == 1 && $2 !~ /\.monitor$/ { print $2 }'
}

pactl info >/dev/null 2>&1 || skip "PipeWire/PulseAudio server not running"

PACTL_CARD=$(pactl_field Name)
[ -n "$PACTL_CARD" ] || fail "ALSA card $IDX is not exposed by pactl"
PACTL_STATE=ok

PSET=$(pactl_property device.profile-set)
if [ "$PSET" != "$PROFILE_NAME" ]; then
	echo "PACTL: device.profile-set='${PSET:-missing}' want '$PROFILE_NAME'"
	PACTL_STATE=fail
	FAIL=1
fi

for p in "${REQUIRED[@]}"; do
	if ! pactl_profile_has "$p"; then
		echo "PACTL: missing profile '$p'"
		N_PROFILE_MISSING=$((N_PROFILE_MISSING + 1))
		PACTL_STATE=fail
		FAIL=1
	fi
done

# Extra profile names that must not be on this card.
for bad in 'output:analog-surround-71' 'stereo-fallback' 'hdmi' 'creative-zxr' 'direct-stereo'; do
	if pactl_card_block | grep -Fq -- "$bad"; then
		echo "PACTL: forbidden profile/token '$bad'"
		N_FORBIDDEN=$((N_FORBIDDEN + 1))
		PACTL_STATE=fail
		FAIL=1
	fi
done

# ---------------------------------------------------------------------------
# 5. Switch to 5.1 and back; check sinks/sources and no AE/ZxR devices
# ---------------------------------------------------------------------------
SINK_PREFIX="alsa_output."
SOURCE_PREFIX="alsa_input."
BUS=$(pactl_property device.bus_path)
if [ -z "$BUS" ]; then
	BUS=${PACTL_CARD#alsa_card.}
fi
if [ -n "$BUS" ]; then
	BUS=${BUS//:/_}
	SINK_PREFIX="alsa_output.$BUS."
	SOURCE_PREFIX="alsa_input.$BUS."
else
	fail "pactl did not report device.bus_path or a card name"
fi

ORIG_PROFILE=$(pactl_field 'Active Profile')
[ -n "$ORIG_PROFILE" ] || fail "pactl did not report an active profile"
P51='output:analog-surround-51+input:analog-stereo'

if ! pactl_profile_has "$P51"; then
	echo "PACTL: 5.1 profile '$P51' missing"
	PACTL_STATE=fail
	FAIL=1
else
	if ! pactl set-card-profile "$PACTL_CARD" "$P51" >/dev/null 2>&1; then
		echo "PACTL: cannot switch to '$P51'"
		SWITCH_STATE=fail
		FAIL=1
	else
		active=$(pactl_field 'Active Profile')
		if [ "$active" != "$P51" ]; then
			echo "PACTL: active profile '$active' != '$P51'"
			SWITCH_STATE=fail
			FAIL=1
		fi
		sinks=$(pactl_sinks)
		sources=$(pactl_sources)
		N_SINKS=$(printf '%s\n' "$sinks" | grep -c . || true)
		N_SOURCES=$(printf '%s\n' "$sources" | grep -c . || true)
		for s in analog-surround-51 optical_out; do
			printf '%s\n' "$sinks" | grep -q "$s" ||
				{ echo "PACTL: missing sink '$s'"; SWITCH_STATE=fail; FAIL=1; }
		done
		for s in analog-stereo optical_in; do
			printf '%s\n' "$sources" | grep -q "$s" ||
				{ echo "PACTL: missing source '$s'"; SWITCH_STATE=fail; FAIL=1; }
		done
		printf '%s\n' "$sources" | grep -Eq 'what_u_hear(_51)?' ||
			{ echo "PACTL: missing What U Hear source"; SWITCH_STATE=fail; FAIL=1; }
		for s in rear_rca line_in dbpro direct; do
			if printf '%s\n%s\n' "$sinks" "$sources" | grep -qi "$s"; then
				echo "PACTL: forbidden device '$s'"
				N_FORBIDDEN=$((N_FORBIDDEN + 1))
				SWITCH_STATE=fail
				FAIL=1
			fi
		done
		[ "$SWITCH_STATE" = not-checked ] && SWITCH_STATE=ok

		if ! pactl set-card-profile "$PACTL_CARD" "$ORIG_PROFILE" >/dev/null 2>&1; then
			echo "PACTL: cannot restore '$ORIG_PROFILE'"
			SWITCH_STATE=fail
			FAIL=1
		else
			RESTORED=1
			active=$(pactl_field 'Active Profile')
			if [ "$active" != "$ORIG_PROFILE" ]; then
				echo "PACTL: restored active profile '$active' != '$ORIG_PROFILE'"
				SWITCH_STATE=fail
				FAIL=1
			fi
		fi
	fi
fi

# ---------------------------------------------------------------------------
# 6. Summary
# ---------------------------------------------------------------------------
if [ "$FAIL" = 0 ]; then
	echo "PASS: card=$IDX model=$MODEL profile=$PROFILE_NAME profiles=$N_PROFILES/$N_REQUIRED sinks=$N_SINKS sources=$N_SOURCES forbidden=0 files=$FILE_STATE udev=$UDEV_STATE pactl=$PACTL_STATE switch=$SWITCH_STATE"
	exit 0
fi
echo "FAIL: card=$IDX model=$MODEL profile=$PROFILE_NAME profiles=$N_PROFILES/$N_REQUIRED missing_profiles=$N_PROFILE_MISSING extra_profiles=$N_PROFILE_EXTRA sinks=$N_SINKS sources=$N_SOURCES forbidden=$N_FORBIDDEN files=$FILE_STATE udev=$UDEV_STATE pactl=$PACTL_STATE switch=$SWITCH_STATE"
exit 1
