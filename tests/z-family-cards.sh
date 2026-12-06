#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Z-family card-table invariants (01aa-card-invariants.md).
#
#   tests/z-family-cards.sh
#
# Source-only check: no build, module load, hardware, QEMU or audio.
#
# It statically parses the advertised PCI ids (creative_board_id.c), the
# family descriptor rows (cards/z/z_cards.c and the ZxR row macro in
# cards/z/zxr/zxr.h), enum z_card_id (cards/z/z.h) and the z_probe_ready
# contract (creative_core.c). Every violation names file:line.
#
# Interpretation notes:
#   - "z_ops" in invariant 6 is the row's z_caps expression. The descriptor
#     has no member named z_ops; .seq_ops is a separate, ZxR-only hook owned
#     by invariant 3.
#   - Invariant 3 requires the ZxR row to carry .seq_ops and forbids any
#     other row (including the shared Z_PROFILE_ROW macro) from doing so.
#
# Exit: 0 PASS, 1 FAIL.

set -u
LC_ALL=C
export LC_ALL

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
cd "$ROOT" || exit 1

CARDS=cards/z/z_cards.c
ZH=cards/z/z.h
ZXRH=cards/z/zxr/zxr.h
BID=creative_board_id.c
CORE=creative_core.c

for f in "$CARDS" "$ZH" "$ZXRH" "$BID" "$CORE"; do
	if [ ! -f "$f" ]; then
		printf 'missing required source file: %s\n' "$f" >&2
		echo "RESULT: FAIL"
		exit 1
	fi
done

TMPBASE=${TMPDIR:-/tmp/opencode}
mkdir -p "$TMPBASE" || exit 1
TMP=$(mktemp -d "$TMPBASE/z-family-cards.XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT

PASS=0
FAIL=0
SEP=$'\x1f'

pass() { PASS=$((PASS + 1)); printf '  [PASS] %s\n' "$*"; }
fail() { FAIL=$((FAIL + 1)); printf '  [FAIL] %s\n' "$*"; }

trim() {
	local s=$1
	s="${s#"${s%%[![:space:]]*}"}"
	s="${s%"${s##*[![:space:]]}"}"
	printf '%s' "$s"
}

is_hex() { [[ $1 =~ ^0[xX][0-9A-Fa-f]+$ ]]; }
hex16() { printf '0x%04x' "$(( $1 ))"; }
hex32() { printf '0x%08x' "$(( $1 ))"; }

# Print a #define body (continuation lines joined by spaces) and its first
# line number. Used for the two row macros so a shared body cannot hide a
# ZxR-only field from the per-row checks.
macro_body() {
	awk -v start="$2" '
		$0 ~ start { on = 1 }
		on {
			line = $0
			cont = (line ~ /\\[ \t]*$/)
			sub(/\\[ \t]*$/, "", line)
			printf "%s ", line
			if (!cont)
				exit
		}
	' "$1"
}

macro_line() {
	grep -nE "$2" "$1" | head -n 1 | cut -d: -f1
}

# Extract one simple "key = value" field from a joined macro body. Returns
# "-" when the field is absent.
macro_field() {
	local body=$1 key=$2 v
	if [[ $body =~ $key[[:space:]]*=[[:space:]]*([^,]+) ]]; then
		v=$(trim "${BASH_REMATCH[1]}")
		printf '%s' "$v"
	else
		printf '%s' '-'
	fi
}

# ---------------------------------------------------------------- extraction

# 1. Advertised Z-family PCI ids. Only rows whose kind is Z/ZX/ZSE/ZXR are
#    advertised Z-family ids; OTHER (0x0010 legacy, Recon3D, AE) is excluded.
ADV_PCIS=()
declare -A ADV_LINE=() ADV_NAME=()
while IFS= read -r rec; do
	line=${rec%%:*}
	text=${rec#*:}
	pci=$(sed -E 's/^[^{]*\{[[:space:]]*0x[0-9A-Fa-f]+,[[:space:]]*(0x[0-9A-Fa-f]+),.*/\1/' <<< "$text")
	name=$(sed -E 's/.*"([^"]*)".*/\1/' <<< "$text")
	if ! is_hex "$pci"; then
		fail "$BID:$line: malformed advertised PCI subsystem '$pci'"
		continue
	fi
	pci=$(hex16 "$pci")
	ADV_PCIS+=("$pci")
	ADV_LINE[$pci]=$line
	ADV_NAME[$pci]=$name
done < <(grep -nE '^[[:space:]]*\{[[:space:]]*0x0012,[[:space:]]*0x[0-9A-Fa-f]+,[[:space:]]*"[^"]*",[[:space:]]*CREATIVE_BOARD_(ZXR|ZSE|ZX|Z)[[:space:]]*\},?' "$BID")

if [ "${#ADV_PCIS[@]}" -eq 0 ]; then
	fail "$BID:1: no Z-family (Z/ZX/ZSE/ZXR) PCI ids advertised"
fi

# 2. Shared Z-row macro body and the ZxR row macro body.
Z_MACRO=$(macro_body "$CARDS" '^[ \t]*#define[ \t]+Z_PROFILE_ROW')
Z_MACRO_LINE=$(macro_line "$CARDS" '^[ \t]*#define[ \t]+Z_PROFILE_ROW')
X_MACRO=$(macro_body "$ZXRH" '^[ \t]*#define[ \t]+Z_CARD_ROW_ZXR')
X_LINE=$(macro_line "$ZXRH" '^[ \t]*#define[ \t]+Z_CARD_ROW_ZXR')

if [ -z "$Z_MACRO" ] || [ -z "$Z_MACRO_LINE" ]; then
	fail "$CARDS:1: Z_PROFILE_ROW macro not found"
fi
if [ -z "$X_MACRO" ] || [ -z "$X_LINE" ]; then
	fail "$ZXRH:1: Z_CARD_ROW_ZXR row macro not found"
fi

# 3. Z_PROFILE_ROW invocations, one record per row.
awk -v out="$TMP/zrows.psv" '
	function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
	function balance(s,   t, d) {
		t = s
		gsub(/"[^"]*"/, "", t)
		sub(/\/\/.*/, "", t)
		d = gsub(/\(/, "(", t)
		d -= gsub(/\)/, ")", t)
		return d
	}
	BEGIN { OFS = sprintf("%c", 31) }
	{
		if (!acc && $0 !~ /^[ \t]*#define/ && $0 ~ /Z_PROFILE_ROW[ \t]*\(/) {
			acc = 1; start = NR; buf = ""; depth = 0
		}
		if (acc) {
			buf = buf (buf == "" ? "" : " ") $0
			depth += balance($0)
			if (depth == 0) {
				s = buf
				sub(/.*Z_PROFILE_ROW[ \t]*\(/, "", s)
				sub(/\)[ \t]*,?[ \t]*$/, "", s)
				n = split(s, a, ",")
				for (i = 1; i <= n; i++)
					a[i] = trim(a[i])
				if (n < 7) {
					printf "PARSE\t%s\t%d\t%s\n", FILENAME, start, buf > out
				} else {
					name = a[4]; gsub(/^"|"$/, "", name)
					drv = a[5];  gsub(/^"|"$/, "", drv)
					print "ZPROFILE", FILENAME, start, a[1], a[2], \
					      a[3], name, drv, \
					      "Z_PROFILE_Z_CAPS | " a[7], \
					      a[6], "z_gpio_z", "&z_optical_z", \
					      "-", "-", "-", "-", buf > out
				}
				acc = 0
			}
		}
	}
' "$CARDS"
: > "$TMP/rows.psv"
cat "$TMP/zrows.psv" >> "$TMP/rows.psv"

# 4. The ZxR row, card-owned macro in cards/z/zxr/zxr.h.
if [ -n "$X_MACRO" ]; then
	x_id=$(macro_field "$X_MACRO" '\.id')
	x_pci=$(macro_field "$X_MACRO" '\.pci_subsys')
	x_ssid=$(macro_field "$X_MACRO" '\.codec_ssid')
	x_name=$(macro_field "$X_MACRO" '\.name')
	x_name=${x_name#\"}; x_name=${x_name%\"}
	x_drv=$(macro_field "$X_MACRO" '\.driver_id')
	x_drv=${x_drv#\"}; x_drv=${x_drv%\"}
	x_caps=$(macro_field "$X_MACRO" '\.z_caps')
	x_pincfg=$(macro_field "$X_MACRO" '\.pincfg')
	x_gpio=$(macro_field "$X_MACRO" '\.gpio')
	x_optical=$(macro_field "$X_MACRO" '\.optical')
	x_fx=$(macro_field "$X_MACRO" '\.fx')
	x_pcm=$(macro_field "$X_MACRO" '\.pcm')
	x_seqhw=$(macro_field "$X_MACRO" '\.seq_hw')
	x_seqops=$(macro_field "$X_MACRO" '\.seq_ops')
	if is_hex "$x_pci"; then
		x_pci=$(hex16 "$x_pci")
	else
		fail "$ZXRH:$X_LINE: ZxR row .pci_subsys '$x_pci' is missing or malformed"
		x_pci=0x0000
	fi
	if is_hex "$x_ssid"; then
		x_ssid=$(hex32 "$x_ssid")
	else
		fail "$ZXRH:$X_LINE: ZxR row .codec_ssid '$x_ssid' is missing or malformed"
		x_ssid=0x00000000
	fi
	printf '%s\n' "ZXR$SEP$ZXRH$SEP$X_LINE$SEP$x_id$SEP$x_pci$SEP$x_ssid$SEP$x_name$SEP$x_drv$SEP$x_caps$SEP$x_pincfg$SEP$x_gpio$SEP$x_optical$SEP$x_fx$SEP$x_pcm$SEP$x_seqhw$SEP$x_seqops$SEP$x_id" >> "$TMP/rows.psv"
fi

ROWS=()
while IFS= read -r row; do
	[ -n "$row" ] && ROWS+=("$row")
done < "$TMP/rows.psv"

if [ "${#ROWS[@]}" -eq 0 ]; then
	fail "$CARDS:1: no Z-family descriptor rows found"
fi

# Reject malformed numeric fields before any check does arithmetic on them.
PARSE_BAD=0
while IFS=$SEP read -r origin file line id pci ssid name drv zcaps pincfg gpio optical fx pcm seqhw seqops raw; do
	[ -n "${origin:-}" ] || continue
	if ! is_hex "$pci"; then
		fail "$file:$line: malformed .pci_subsys '$pci'"
		PARSE_BAD=1
	fi
	if ! is_hex "$ssid"; then
		fail "$file:$line: malformed .codec_ssid '$ssid'"
		PARSE_BAD=1
	fi
done < "$TMP/rows.psv"

if [ "$PARSE_BAD" -ne 0 ]; then
	echo
	echo "RESULT: FAIL"
	exit 1
fi

# 5. enum z_card_id, in declaration order.
ENUM_NAMES=()
declare -A ENUM_VAL=() ENUM_LINE=()
while IFS=$SEP read -r name val line; do
	ENUM_NAMES+=("$name")
	ENUM_VAL[$name]=$val
	ENUM_LINE[$name]=$line
done < <(awk '
	function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
	BEGIN { OFS = sprintf("%c", 31); idx = 0 }
	/enum z_card_id[ \t]*\{/ { on = 1; enum_start = NR; next }
	on && /};/ { exit }
	on {
		line = $0
		sub(/\/\/.*/, "", line)
		sub(/\/\*.*/, "", line)
		n = split(line, a, ",")
		for (i = 1; i <= n; i++) {
			t = trim(a[i])
			if (t == "")
				continue
			if (index(t, "=") > 0) {
				split(t, b, "=")
				name = trim(b[1])
				val = trim(b[2])
				idx = val + 1
			} else {
				name = t
				val = idx
				idx++
			}
			print name, val, NR
		}
	}
' "$ZH")

ENUM_START=$(macro_line "$ZH" '^[ \t]*enum[ \t]+z_card_id')
: "${ENUM_START:=1}"

# --------------------------------------------------------------- row parsing

declare -A ROW_SEEN_PCI=() PCI_LINE=()
declare -A SSID_SEEN=() SSID_LINE=()
declare -A ADV_SEEN=()
ROW_N=0

echo "Z-family card-table invariants"
echo
echo "1. Advertised PCI ids <-> descriptor rows"
for adv in "${ADV_PCIS[@]}"; do
	ADV_SEEN[$adv]=0
done
while IFS=$SEP read -r origin file line id pci ssid name drv zcaps pincfg gpio optical fx pcm seqhw seqops raw; do
	[ -n "${origin:-}" ] || continue
	ROW_N=$((ROW_N + 1))
	pci=$(hex16 "$pci")
	ssid=$(hex32 "$ssid")

	if [ -n "${ROW_SEEN_PCI[$pci]:-}" ]; then
		fail "$file:$line: duplicate descriptor row for PCI $pci (first at ${PCI_LINE[$pci]})"
	else
		ROW_SEEN_PCI[$pci]=1
		PCI_LINE[$pci]="$file:$line"
	fi

	if [ -n "${ADV_LINE[$pci]:-}" ]; then
		ADV_SEEN[$pci]=$(( ${ADV_SEEN[$pci]:-0} + 1 ))
	else
		fail "$file:$line: descriptor PCI $pci is not an advertised Z-family id in $BID"
	fi
done <<< "$(cat "$TMP/rows.psv")"

for adv in "${ADV_PCIS[@]}"; do
	if [ "${ADV_SEEN[$adv]:-0}" -eq 0 ]; then
		fail "$BID:${ADV_LINE[$adv]}: advertised ${ADV_NAME[$adv]} PCI subsystem $adv has no descriptor row in $CARDS"
	else
		pass "advertised PCI $adv (${ADV_NAME[$adv]}) has descriptor row"
	fi
done

echo
echo "2. Codec SSIDs"
EXP_PCIS=(0x0023 0x0024 0x0027 0x0025 0x0028 0x0033)
declare -A EXP_CARD=(
	[0x0023]=Z [0x0024]=Z [0x0027]=Z
	[0x0025]=Zx [0x0028]="Z SE" [0x0033]=ZxR
)
declare -A EXP_SEEN=()
while IFS=$SEP read -r origin file line id pci ssid name drv zcaps pincfg gpio optical fx pcm seqhw seqops raw; do
	[ -n "${origin:-}" ] || continue
	pci=$(hex16 "$pci")
	ssid=$(hex32 "$ssid")

	if [ -n "${EXP_CARD[$pci]:-}" ]; then
		exp=$(hex32 $(( 0x11020000 | pci )))
		if [ "$ssid" != "$exp" ]; then
			fail "$file:$line: PCI $pci (${EXP_CARD[$pci]}) has codec SSID $ssid, expected $exp"
		else
			pass "PCI $pci (${EXP_CARD[$pci]}) -> codec SSID $ssid"
		fi
		EXP_SEEN[$ssid]=$(( ${EXP_SEEN[$ssid]:-0} + 1 ))
	else
		fail "$file:$line: PCI $pci has codec SSID $ssid but no expected Z-family id"
	fi

	if [ -n "${SSID_SEEN[$ssid]:-}" ]; then
		fail "$file:$line: duplicate codec SSID $ssid (first at ${SSID_LINE[$ssid]})"
	else
		SSID_SEEN[$ssid]=1
		SSID_LINE[$ssid]="$file:$line"
	fi

	# PCI subsystem and codec SSID must name the same variant.
	if [ $(( 0x11020000 | pci )) -ne $(( ssid )) ]; then
		fail "$file:$line: codec SSID $ssid does not match PCI $pci (expected $(hex32 $(( 0x11020000 | pci ))))"
	fi
done <<< "$(cat "$TMP/rows.psv")"

for pci in "${EXP_PCIS[@]}"; do
	exp=$(hex32 $(( 0x11020000 | pci )))
	if [ "${EXP_SEEN[$exp]:-0}" -eq 0 ]; then
		fail "$BID:${ADV_LINE[$pci]:-1}: expected codec SSID $exp for PCI $pci (${EXP_CARD[$pci]}) has no descriptor row"
	fi
done

echo
echo "3. .seq_ops ownership"
if [ -n "$X_MACRO" ]; then
	if [[ $X_MACRO =~ \.seq_ops[[:space:]]*= ]]; then
		pass "ZxR row ($ZXRH:$X_LINE) carries .seq_ops"
	else
		fail "$ZXRH:$X_LINE: ZxR row has no .seq_ops"
	fi
fi
if [[ $Z_MACRO =~ \.seq_ops[[:space:]]*= ]]; then
	fail "$CARDS:$Z_MACRO_LINE: Z_PROFILE_ROW (non-ZxR rows) defines .seq_ops"
else
	pass "Z_PROFILE_ROW ($CARDS:$Z_MACRO_LINE) defines no .seq_ops"
fi
while IFS=$SEP read -r origin file line id pci ssid name drv zcaps pincfg gpio optical fx pcm seqhw seqops raw; do
	[ -n "${origin:-}" ] || continue
	[ "$origin" = ZXR ] && continue
	if [[ $raw =~ \.seq_ops[[:space:]]*= ]]; then
		fail "$file:$line: non-ZxR row sets .seq_ops"
	fi
done <<< "$(cat "$TMP/rows.psv")"

echo
echo "4. Non-ZxR rows must not claim ZxR-only controls/profiles"
ZXR_PATTERNS=(
	'\.fx[[:space:]]*='
	'\.pcm[[:space:]]*='
	'\.seq_hw[[:space:]]*='
	'\.dbpro_cad[[:space:]]*='
	'\.dbpro_ssid[[:space:]]*='
	'\.direct_capable[[:space:]]*='
	'Z_CAP_DBPRO'
	'Z_CAP_600OHM'
	'Z_CAP_I2S_DAC'
	'Z_CAP_SURROUND_RELAY'
	'Z_CAP_DIRECT'
	'Z_ZXR_Z_CAPS'
	'zxr_fx_profile'
	'zxr_pcm_profile'
	'zxr_seq_hw'
	'zxr_seq_ops'
)
ZXR_LABELS=(
	'.fx'
	'.pcm'
	'.seq_hw'
	'.dbpro_cad'
	'.dbpro_ssid'
	'.direct_capable'
	'Z_CAP_DBPRO'
	'Z_CAP_600OHM'
	'Z_CAP_I2S_DAC'
	'Z_CAP_SURROUND_RELAY'
	'Z_CAP_DIRECT'
	'Z_ZXR_Z_CAPS'
	'zxr_fx_profile'
	'zxr_pcm_profile'
	'zxr_seq_hw'
	'zxr_seq_ops'
)
bad=0
for i in "${!ZXR_PATTERNS[@]}"; do
	pat=${ZXR_PATTERNS[$i]}
	label=${ZXR_LABELS[$i]}
	if [[ $Z_MACRO =~ $pat ]]; then
		fail "$CARDS:$Z_MACRO_LINE: Z_PROFILE_ROW (non-ZxR rows) claims ZxR-only $label"
		bad=1
	fi
done
while IFS=$SEP read -r origin file line id pci ssid name drv zcaps pincfg gpio optical fx pcm seqhw seqops raw; do
	[ -n "${origin:-}" ] || continue
	[ "$origin" = ZXR ] && continue
	for i in "${!ZXR_PATTERNS[@]}"; do
		pat=${ZXR_PATTERNS[$i]}
		label=${ZXR_LABELS[$i]}
		if [[ $raw =~ $pat ]]; then
			fail "$file:$line: non-ZxR row claims ZxR-only $label"
			bad=1
		fi
	done
done <<< "$(cat "$TMP/rows.psv")"
[ "$bad" -eq 0 ] && pass "no non-ZxR row claims a ZxR-only control/profile"

echo
echo "5. z_probe_ready bit contract"
EXP_NAMES=(Z_CARD_Z Z_CARD_ZX Z_CARD_ZSE Z_CARD_ZXR)
EXP_VALS=(0 1 2 3)
if [ "${#ENUM_NAMES[@]}" -ne 4 ]; then
	fail "$ZH:$ENUM_START: enum z_card_id has ${#ENUM_NAMES[@]} members, expected 4"
fi
for i in "${!EXP_NAMES[@]}"; do
	name=${EXP_NAMES[$i]}
	want=${EXP_VALS[$i]}
	if [ -z "${ENUM_VAL[$name]:-}" ]; then
		fail "$ZH:$ENUM_START: enum z_card_id is missing $name"
		continue
	fi
	got=${ENUM_VAL[$name]}
	if ! [[ $got =~ ^[0-9]+$ ]]; then
		fail "$ZH:${ENUM_LINE[$name]}: $name has non-numeric value '$got'"
		continue
	fi
	if [ "$got" -ne "$want" ]; then
		fail "$ZH:${ENUM_LINE[$name]}: $name = $got, expected $want (bit $(( 1 << want )))"
	fi
done
for name in "${ENUM_NAMES[@]}"; do
	case " ${EXP_NAMES[*]} " in
	*" $name "*) ;;
	*) fail "$ZH:${ENUM_LINE[$name]}: unexpected enum z_card_id member $name" ;;
	esac
done

DESC_REC=$(grep -nE '^[[:space:]]*MODULE_PARM_DESC\(z_probe_ready,' "$CORE" | head -n 1)
DESC_LINE=${DESC_REC%%:*}
: "${DESC_LINE:=1}"
DESC_TEXT=$(sed -E 's/.*\(BIT: ([^)]*)\).*/\1/' <<< "${DESC_REC#*:}")
if [ "$DESC_TEXT" != "Z=1, Zx=2, Z SE=4, ZxR=8" ]; then
	fail "$CORE:$DESC_LINE: z_probe_ready description bits are '$DESC_TEXT', expected 'Z=1, Zx=2, Z SE=4, ZxR=8'"
else
	pass "z_probe_ready description: $DESC_TEXT"
fi

WRITE_REC=$(grep -nE 'WRITE_ONCE\(z_probe_ready,' "$CORE" | head -n 1)
WRITE_LINE=${WRITE_REC%%:*}
: "${WRITE_LINE:=1}"
if grep -A1 -E 'WRITE_ONCE\(z_probe_ready,' "$CORE" | grep -q 'BIT(chip->board->z->id)'; then
	pass "probe sets z_probe_ready from BIT(chip->board->z->id) ($CORE:$WRITE_LINE)"
else
	fail "$CORE:$WRITE_LINE: z_probe_ready is not set from BIT(chip->board->z->id)"
fi

declare -A ID_SEEN=()
while IFS=$SEP read -r origin file line id pci ssid name drv zcaps pincfg gpio optical fx pcm seqhw seqops raw; do
	[ -n "${origin:-}" ] || continue
	if [ -z "${ENUM_VAL[$id]:-}" ]; then
		fail "$file:$line: descriptor id $id is not a member of enum z_card_id"
		continue
	fi
	ID_SEEN[$id]=$(( ${ID_SEEN[$id]:-0} + 1 ))
done <<< "$(cat "$TMP/rows.psv")"

for i in "${!EXP_NAMES[@]}"; do
	name=${EXP_NAMES[$i]}
	want=${EXP_VALS[$i]}
	if [ "${ID_SEEN[$name]:-0}" -eq 0 ]; then
		fail "$ZH:${ENUM_LINE[$name]:-$ENUM_START}: $name has no descriptor row, so bit $(( 1 << want )) can never be set"
	else
		pass "$name -> z_probe_ready bit $(( 1 << want )) ($(echo "${ID_SEEN[$name]} row(s)"))"
	fi
done

# ---------------------------------------------------------------- row matrix

declare -A CARD_ROWS=() CARD_SSIDS=()
echo
echo "6. Row definition and row/ops matrix"
if [ -n "$Z_MACRO" ]; then
	for field in id pci_subsys codec_ssid name driver_id z_caps pincfg optical; do
		if [[ ! $Z_MACRO =~ \.$field[[:space:]]*= ]]; then
			fail "$CARDS:$Z_MACRO_LINE: Z_PROFILE_ROW does not define .$field"
		fi
	done
fi
while IFS=$SEP read -r origin file line id pci ssid name drv zcaps pincfg gpio optical fx pcm seqhw seqops raw; do
	[ -n "${origin:-}" ] || continue
	pci=$(hex16 "$pci")
	ssid=$(hex32 "$ssid")

	if [ -z "$name" ] || [ "$name" = '""' ]; then
		fail "$file:$line: descriptor row $id has an empty name"
	fi
	if [ -z "$zcaps" ] || [ "$zcaps" = "0" ]; then
		fail "$file:$line: descriptor row $id has no z_caps"
	elif [[ $zcaps == *CREATIVE_CAP_* ]]; then
		fail "$file:$line: descriptor row $id puts CREATIVE_CAP_* in z_caps"
	fi
	if [ -z "$pincfg" ] || [ "$pincfg" = "-" ] || [ "$pincfg" = "NULL" ]; then
		fail "$file:$line: descriptor row $id has no .pincfg"
	fi
	if [ -z "$optical" ] || [ "$optical" = "-" ] || [ "$optical" = "NULL" ]; then
		fail "$file:$line: descriptor row $id has no .optical"
	fi
	if [ -z "$id" ] || [ "$id" = "-" ]; then
		fail "$file:$line: descriptor row has no .id"
	fi

	CARD_ROWS[$id]="${CARD_ROWS[$id]:-}${CARD_ROWS[$id]:+, }$pci"
	CARD_SSIDS[$id]="${CARD_SSIDS[$id]:-}${CARD_SSIDS[$id]:+, }$ssid"

	printf '  %s:%s\n' "$file" "$line"
	printf '    id=%-12s pci=%-8s ssid=%-11s name="%s" driver=%s\n' \
		"$id" "$pci" "$ssid" "$name" "$drv"
	printf '    z_caps=%s\n' "$zcaps"
	printf '    pincfg=%s gpio=%s optical=%s\n' "$pincfg" "$gpio" "$optical"
	printf '    fx=%s pcm=%s seq_hw=%s seq_ops=%s\n' "$fx" "$pcm" "$seqhw" "$seqops"
done <<< "$(cat "$TMP/rows.psv")"

# --------------------------------------------------------------- card summary

echo
echo "Per-card summary"
for name in "${ENUM_NAMES[@]}"; do
	val=${ENUM_VAL[$name]:-?}
	printf '  %-11s %-12s bit=%-2s rows=%s ssid=%s\n' \
		"$(echo "$name" | sed 's/^Z_CARD_//')" "$name" \
		"$(( 1 << val ))" \
		"${CARD_ROWS[$name]:-none}" "${CARD_SSIDS[$name]:-none}"
done

echo
printf 'Rows: %d; advertised PCI ids: %d; checks: %d passed, %d failed\n' \
	"$ROW_N" "${#ADV_PCIS[@]}" "$PASS" "$FAIL"
if [ "$FAIL" -eq 0 ]; then
	echo "RESULT: PASS"
	exit 0
fi
echo "RESULT: FAIL"
exit 1
