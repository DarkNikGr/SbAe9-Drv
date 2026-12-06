#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Z-family naming audit (RENAMES.md rules 1-4).
#
#   tests/z-family-names.sh
#
# Source-only check: no build, module load, hardware or QEMU.
#
# Family files are cards/z/z_*.c, cards/z/z.h and cards/z/z/z_*.c. They
# must not carry zxr_/ZXR_ names outside comments. chip->zxr.* is the
# allowed ZxR card state. cards/z/zxr/ is card code and is not scanned.
# R5 renamed the family-facing creative_zxr_* API to z_*; the two remaining
# creative_zxr_* names (pcm_init, optical_shutdown) are card-local and live
# outside the scanned set. There is no creative_zxr_ prefix exemption: a
# creative_zxr_ token in a family file is still a failure.
# Direct includes of zxr internals are rejected in family files; the
# unity-build include order file cards/z/z_family.c is the one exception
# (05b-zxr-split-map.md).
#
# Exit: 0 PASS, 1 FAIL.

set -u
LC_ALL=C
export LC_ALL

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
cd "$ROOT" || exit 1

PASS=0
FAIL=0
FILES=0
FAMILY_FILES=()

for f in cards/z/z_*.c cards/z/z.h cards/z/z/z_*.c; do
	[ -f "$f" ] || continue
	FAMILY_FILES+=("$f")
done

if [ "${#FAMILY_FILES[@]}" -eq 0 ]; then
	echo "no family files found under cards/z/" >&2
	exit 1
fi

pass() { PASS=$((PASS + 1)); printf '  [PASS] %s\n' "$*"; }
fail() { FAIL=$((FAIL + 1)); printf '  [FAIL] %s\n' "$*"; }

# Print one "kind<TAB>file:line: text" record per offending line. The awk
# state machine removes // and /* */ comments while preserving strings,
# so a comment such as "ZXR_* stays card-local" is not a hit.
audit_file() {
	local f=$1
	local allow_include=0
	local hits kind hit

	[ "$f" = cards/z/z_family.c ] && allow_include=1

	hits=$(awk -v file="$f" -v allow_include="$allow_include" '
	BEGIN { in_block = 0 }
	{
		line = $0
		out = ""
		i = 1
		in_str = 0
		in_chr = 0
		esc = 0
		n = length(line)

		while (i <= n) {
			c = substr(line, i, 1)
			d = (i < n) ? substr(line, i + 1, 1) : ""

			if (in_block) {
				if (c == "*" && d == "/") {
					in_block = 0
					i += 2
					continue
				}
				i++
				continue
			}
			if (in_str) {
				out = out c
				if (esc)
					esc = 0
				else if (c == "\\")
					esc = 1
				else if (c == "\"")
					in_str = 0
				i++
				continue
			}
			if (in_chr) {
				out = out c
				if (esc)
					esc = 0
				else if (c == "\\")
					esc = 1
				else if (c == "\047")
					in_chr = 0
				i++
				continue
			}

			if (c == "/" && d == "*") {
				in_block = 1
				i += 2
				continue
			}
			if (c == "/" && d == "/")
				break
			if (c == "\"") {
				in_str = 1
				out = out c
				i++
				continue
			}
			if (c == "\047") {
				in_chr = 1
				out = out c
				i++
				continue
			}
			out = out c
			i++
		}

		# An include path is not a symbol. Check it separately so an
		# allowed include in z_family.c is not also a token hit.
		if (out ~ /^[[:space:]]*#[[:space:]]*include[[:space:]]*["<]/) {
			if (!allow_include &&
			    out ~ /^[[:space:]]*#[[:space:]]*include[[:space:]]*["<][^">]*zxr[^">]*[">]/)
				print "include\t" file ":" NR ":" line
			next
		}

		# chip->zxr.* is ZxR card state, not a family symbol. Remove
		# it before looking for zxr_/ZXR_ tokens, so a line that also
		# has a real family-name hit still reports it. Do not strip
		# creative_zxr_*: the family API is z_* after R5, so a hit
		# here is card code that leaked into a family file.
		gsub(/chip->zxr\./, "", out)

		if (out ~ /(zxr_|ZXR_)/)
			print "token\t" file ":" NR ":" line
	}
	' "$f")

	if [ -z "$hits" ]; then
		pass "$f: no family zxr tokens or direct zxr include"
		return
	fi

	while IFS=$'\t' read -r kind hit; do
		[ -n "$hit" ] || continue
		fail "$kind $hit"
	done <<< "$hits"
}

echo "Z-family name audit"
for f in "${FAMILY_FILES[@]}"; do
	FILES=$((FILES + 1))
	audit_file "$f"
done

echo
if [ "$FAIL" -eq 0 ]; then
	printf 'Files checked: %d; all clean\n' "$FILES"
	echo "RESULT: PASS"
	exit 0
fi

printf 'Files checked: %d; clean: %d; offending lines: %d\n' \
	"$FILES" "$PASS" "$FAIL"
echo "RESULT: FAIL"
exit 1
