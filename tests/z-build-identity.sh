#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Build-identity gate for the Creative HDA driver.
#
#   tests/z-build-identity.sh [--read-only] [--build] [--dkms]
#
# Turns the manual measurements in docs/dev/reverse/01x-build-identity.md
# into a repeatable gate:
#   - git HEAD, branch, and dirty state of the driver paths;
#   - loaded module (/sys/module, lsmod) versus the installed .ko/.ko.xz
#     (version, srcversion, vermagic, Build ID);
#   - optional --dkms: the DKMS source tree vs HEAD's tracked driver files;
#   - optional --build: a clean HEAD build in a temp dir, srcversion vs the
#     installed module.
#
# The default is --read-only: no build, no module load/unload, no writes
# inside the repository, and no root. A failure exits 1; an absent loaded
# module is a SKIP with exit 77.
#
# Environment:
#   DKMS_SOURCE=<dir>             override the DKMS source tree
#   ZXR_IDENTITY_TMPDIR=<dir>     parent for temporary .ko/build files
#
# Exit: 0 PASS (including PASS-with-note), 1 FAIL, 77 SKIP.

set -u
LC_ALL=C
export LC_ALL

PROG=${0##*/}
MOD_SYS=snd_hda_codec_creative
MOD_NAME=snd-hda-codec-creative
PKG=$MOD_NAME
SYSFS=/sys/module/$MOD_SYS
KREL=$(uname -r)

PASS=0
FAIL=0
SKIP=0
NOTES=0

DO_BUILD=0
DO_DKMS=0
READ_ONLY_SET=0

pass() { echo "  [PASS] $*"; PASS=$((PASS + 1)); }
fail() { echo "  [FAIL] $*"; FAIL=$((FAIL + 1)); }
skip() { echo "  [SKIP] $*"; SKIP=$((SKIP + 1)); }
info() { echo "  $*"; }
note() { echo "  [NOTE] $*"; NOTES=$((NOTES + 1)); }

usage() {
	cat <<EOF
Usage: $PROG [--read-only] [--build] [--dkms]

  --read-only   default; never builds and never modifies the repository
  --build       clean build of HEAD in a temp dir; compare srcversion with
                the installed module (does not rebuild inside the repo)
  --dkms        compare the installed DKMS source tree with HEAD's tracked
                driver files and list mismatches
  -h, --help    show this help

Exit: 0 PASS / PASS-with-note, 1 hard mismatch, 77 SKIP (module not loaded).
EOF
}

while [ $# -gt 0 ]; do
	case $1 in
	--read-only) READ_ONLY_SET=1 ;;
	--build) DO_BUILD=1 ;;
	--dkms) DO_DKMS=1 ;;
	-h|--help) usage; exit 0 ;;
	*) echo "$PROG: unknown option: $1" >&2; usage >&2; exit 2 ;;
	esac
	shift
done

if [ "$READ_ONLY_SET" -eq 1 ] && [ "$DO_BUILD" -eq 1 ]; then
	echo "$PROG: --read-only cannot be combined with --build" >&2
	exit 2
fi

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd) || exit 2
REPO=$(git -C "$SCRIPT_DIR/.." rev-parse --show-toplevel 2>/dev/null) || {
	echo "$PROG: not inside a git checkout" >&2
	exit 2
}

TMPBASE=${ZXR_IDENTITY_TMPDIR:-/tmp/opencode}
[ -d "$TMPBASE" ] || TMPBASE=${TMPDIR:-/tmp}
KO_TMP=
BUILD_DIR=
cleanup() {
	[ -n "$KO_TMP" ] && rm -f -- "$KO_TMP"
	[ -n "$BUILD_DIR" ] && rm -rf -- "$BUILD_DIR"
}
trap cleanup EXIT INT TERM

# Keep the driver-file set in one place. It matches the paths used by 01x:
# the root C files, cards/, config/, Makefile and dkms.conf.
DRIVER_PATHS=(cards 'creative_*.c' Makefile dkms.conf config)

# Return the descriptor of the first ELF note in a raw note file as hex.
# Used for /sys/module/*/notes/.note.gnu.build-id (36-byte note).
note_desc_hex() {
	local file=$1 hex namesz descsz type off
	# The note header is in native endianness; let od decode it.
	read -r namesz descsz type < <(od -An -tu4 -N12 "$file" 2>/dev/null) || return 1
	[ -n "${namesz:-}" ] && [ -n "${descsz:-}" ] || return 1
	[ "$descsz" -gt 0 ] || return 1
	hex=$(od -An -tx1 -v "$file" 2>/dev/null | tr -d ' \n') || return 1
	off=$((12 + ((namesz + 3) / 4) * 4))
	[ "${#hex}" -ge $((off * 2 + descsz * 2)) ] || return 1
	printf '%s\n' "${hex:$((off * 2)):$((descsz * 2))}"
}

# Decompress one installed module into $KO_TMP. Returns 1 for an unknown
# suffix or a missing decompressor.
extract_ko() {
	local src=$1 dest=$2
	case $src in
	*.ko) cp -- "$src" "$dest" ;;
	*.ko.xz)
		command -v xz >/dev/null 2>&1 || return 1
		xz -dc -- "$src" >"$dest" || return 1
		;;
	*.ko.zst)
		command -v zstd >/dev/null 2>&1 || return 1
		zstd -dc -- "$src" >"$dest" || return 1
		;;
	*) return 1 ;;
	esac
}

# Prefer modinfo's path; fall back to the usual extra/ and updates/ trees.
find_installed() {
	local f
	if command -v modinfo >/dev/null 2>&1; then
		f=$(modinfo -F filename "$MOD_SYS" 2>/dev/null) || f=
		case $f in
		/*.ko|/*.ko.xz|/*.ko.zst)
			[ -f "$f" ] && { printf '%s\n' "$f"; return 0; }
			;;
		esac
	fi
	for f in \
		"/lib/modules/$KREL/extra/$MOD_NAME.ko" \
		"/lib/modules/$KREL/extra/$MOD_NAME.ko.xz" \
		"/lib/modules/$KREL/extra/$MOD_NAME.ko.zst" \
		"/lib/modules/$KREL/updates/$MOD_NAME.ko" \
		"/lib/modules/$KREL/updates/$MOD_NAME.ko.xz" \
		"/lib/modules/$KREL/updates/$MOD_NAME.ko.zst"; do
		[ -f "$f" ] && { printf '%s\n' "$f"; return 0; }
	done
	return 1
}

echo "Build identity gate"
echo "  repo:   $REPO"
head=$(git -C "$REPO" rev-parse HEAD 2>/dev/null) || head=
branch=$(git -C "$REPO" rev-parse --abbrev-ref HEAD 2>/dev/null) || branch=
describe=$(git -C "$REPO" describe --tags --always --dirty 2>/dev/null) || describe=
echo "  HEAD:   ${head:-unknown}"
echo "  branch: ${branch:-unknown}"
[ -n "$describe" ] && echo "  describe: $describe"

dirty=$(git -C "$REPO" status --porcelain -- "${DRIVER_PATHS[@]}" 2>/dev/null) || dirty=
echo
if [ -z "$dirty" ]; then
	pass "driver paths clean"
else
	n=$(printf '%s\n' "$dirty" | sed '/^$/d' | wc -l | tr -d ' ')
	echo "  dirty driver paths ($n):"
	printf '%s\n' "$dirty" | sed '/^$/d; s/^/    /'
	skip "driver paths dirty ($n entries); the gate compares HEAD, not the working tree"
fi

# ---------------------------------------------------------------------------
# Loaded module
# ---------------------------------------------------------------------------
echo
loaded=0
if [ -d "$SYSFS" ]; then
	loaded=1
fi
if command -v lsmod >/dev/null 2>&1 && lsmod 2>/dev/null | awk '{print $1}' | grep -qx "$MOD_SYS"; then
	loaded=1
fi
if [ "$loaded" -eq 0 ]; then
	skip "loaded module $MOD_SYS not present (/sys/module/$MOD_SYS or lsmod)"
	echo
	echo "Summary: PASS=$PASS FAIL=$FAIL SKIP=$SKIP"
	echo "RESULT: SKIP (module not loaded)"
	echo "EXIT=77"
	exit 77
fi
pass "loaded module $MOD_SYS present"

if ! command -v modinfo >/dev/null 2>&1; then
	skip "modinfo not installed; cannot inspect module metadata"
	echo
	echo "Summary: PASS=$PASS FAIL=$FAIL SKIP=$SKIP"
	echo "RESULT: SKIP (modinfo unavailable)"
	echo "EXIT=77"
	exit 77
fi

installed=$(find_installed) || installed=
if [ -z "$installed" ]; then
	fail "installed module $MOD_NAME not found (modinfo -F filename, /lib/modules/$KREL)"
	echo
	echo "Summary: PASS=$PASS FAIL=$FAIL SKIP=$SKIP"
	echo "RESULT: FAIL (installed artifact missing)"
	echo "EXIT=1"
	exit 1
fi
pass "installed module: $installed"
if command -v lsmod >/dev/null 2>&1; then
	lsmod_line=$(lsmod 2>/dev/null | awk -v m="$MOD_SYS" '$1 == m {print; exit}')
	[ -n "$lsmod_line" ] && info "lsmod: $lsmod_line"
fi

# The loaded .note.Linux carries the UTS release, not the full vermagic.
# The full string is only available from the on-disk artifact.
loaded_version=$(cat "$SYSFS/version" 2>/dev/null | tr -d '\n') || loaded_version=
loaded_src=$(cat "$SYSFS/srcversion" 2>/dev/null | tr -d '\n') || loaded_src=
loaded_bid=$(note_desc_hex "$SYSFS/notes/.note.gnu.build-id" 2>/dev/null) || loaded_bid=
loaded_release=$(strings "$SYSFS/notes/.note.Linux" 2>/dev/null | tail -n 1) || loaded_release=

# modinfo keys off the .ko suffix, so keep it on the decompressed copy.
KO_TMP=$(mktemp "$TMPBASE/zxr-identity-ko.XXXXXX") || {
	fail "cannot create temporary file in $TMPBASE"
	echo
	echo "Summary: PASS=$PASS FAIL=$FAIL SKIP=$SKIP"
	echo "RESULT: FAIL (temporary file)"
	echo "EXIT=1"
	exit 1
}
mv -- "$KO_TMP" "$KO_TMP.ko" || {
	fail "cannot rename temporary file in $TMPBASE"
	echo
	echo "Summary: PASS=$PASS FAIL=$FAIL SKIP=$SKIP"
	echo "RESULT: FAIL (temporary file)"
	echo "EXIT=1"
	exit 1
}
KO_TMP=$KO_TMP.ko
if ! extract_ko "$installed" "$KO_TMP"; then
	skip "cannot decompress $installed; metadata checks skipped"
	echo
	echo "Summary: PASS=$PASS FAIL=$FAIL SKIP=$SKIP"
	echo "RESULT: SKIP (cannot decompress installed module)"
	echo "EXIT=77"
	exit 77
fi

ko_version=$(modinfo -F version "$KO_TMP" 2>/dev/null | tr -d '\n') || ko_version=
ko_src=$(modinfo -F srcversion "$KO_TMP" 2>/dev/null | tr -d '\n') || ko_src=
ko_vermagic=$(modinfo -F vermagic "$KO_TMP" 2>/dev/null | sed 's/[[:space:]]*$//') || ko_vermagic=
ko_bid=$(readelf -n "$KO_TMP" 2>/dev/null | sed -n 's/^[[:space:]]*Build ID: \([0-9a-fA-F]*\).*/\1/p' | head -n 1) || ko_bid=
ko_bid=$(printf '%s' "$ko_bid" | tr 'A-F' 'a-f')

# ---------------------------------------------------------------------------
# Loaded versus installed
# ---------------------------------------------------------------------------
echo
if [ -z "$loaded_version" ] || [ -z "$ko_version" ]; then
	skip "version: loaded='${loaded_version:-missing}' installed='${ko_version:-missing}'"
elif [ "$loaded_version" = "$ko_version" ]; then
	pass "version: $loaded_version"
else
	fail "version: loaded '$loaded_version' != installed '$ko_version'"
fi

src_match=0
if [ -z "$loaded_src" ] || [ -z "$ko_src" ]; then
	skip "srcversion: loaded='${loaded_src:-missing}' installed='${ko_src:-missing}'"
elif [ "$loaded_src" = "$ko_src" ]; then
	pass "srcversion: $loaded_src"
	src_match=1
else
	fail "srcversion: loaded '$loaded_src' != installed '$ko_src'"
fi

if [ -z "$ko_vermagic" ]; then
	skip "vermagic: installed module has no vermagic"
elif [ -z "$loaded_release" ]; then
	skip "vermagic: loaded .note.Linux unavailable (installed '$ko_vermagic')"
else
	ko_release=${ko_vermagic%% *}
	if [ "$ko_release" != "$loaded_release" ]; then
		fail "vermagic: installed '$ko_vermagic' vs loaded release '$loaded_release'"
	elif [ "$loaded_release" != "$KREL" ]; then
		fail "vermagic: loaded release '$loaded_release' != running kernel '$KREL'"
	else
		pass "vermagic: $ko_vermagic (loaded release $loaded_release)"
		info "full loaded vermagic is not exported by the kernel; release is from .note.Linux"
	fi
fi

if [ -z "$loaded_bid" ] || [ -z "$ko_bid" ]; then
	skip "Build ID: loaded='${loaded_bid:-missing}' installed='${ko_bid:-missing}'"
elif [ "$loaded_bid" = "$ko_bid" ]; then
	pass "Build ID: $loaded_bid"
elif [ "$src_match" -eq 1 ]; then
	pass "Build ID: loaded $loaded_bid != installed $ko_bid (srcversion matches)"
	note "Build ID is a build/link identity, not a source identity; PASS-with-note"
elif [ "$FAIL" -gt 0 ]; then
	fail "Build ID: loaded '$loaded_bid' != installed '$ko_bid' (with other mismatches)"
else
	fail "Build ID: loaded '$loaded_bid' != installed '$ko_bid' and srcversion does not match"
fi

# ---------------------------------------------------------------------------
# Optional DKMS source check
# ---------------------------------------------------------------------------
if [ "$DO_DKMS" -eq 1 ]; then
	echo
	version=${loaded_version:-${ko_version:-}}
	dkms_src=${DKMS_SOURCE:-}
	if [ -z "$dkms_src" ] && [ -n "$version" ]; then
		for cand in \
			"/var/lib/dkms/$PKG/$version/source" \
			"/usr/src/$PKG-$version"; do
			if [ -d "$cand" ]; then
				dkms_src=$(readlink -f "$cand" 2>/dev/null) || dkms_src=$cand
				break
			fi
		done
	fi
	if [ -z "$dkms_src" ] || [ ! -d "$dkms_src" ]; then
		skip "DKMS source tree not found${version:+ for version $version} (set DKMS_SOURCE=...)"
	else
		info "DKMS source: $dkms_src"
		checked=0
		mismatched=0
		missing=0
		unreadable=0
		while IFS= read -r f; do
			[ -n "$f" ] || continue
			checked=$((checked + 1))
			dst=$dkms_src/$f
			if [ ! -e "$dst" ]; then
				echo "    missing: $f"
				missing=$((missing + 1))
				mismatched=$((mismatched + 1))
				continue
			fi
			if [ ! -r "$dst" ]; then
				echo "    unreadable: $f"
				unreadable=$((unreadable + 1))
				mismatched=$((mismatched + 1))
				continue
			fi
			want=$(git -C "$REPO" show "HEAD:$f" 2>/dev/null | sha256sum | awk '{print $1}')
			got=$(sha256sum "$dst" 2>/dev/null | awk '{print $1}')
			if [ "$want" != "$got" ]; then
				echo "    differs: $f"
				mismatched=$((mismatched + 1))
			fi
		done < <(git -C "$REPO" ls-tree -r HEAD --name-only 2>/dev/null |
			grep -E '(^|/)(Makefile|.*\.(c|h))$')
		if [ "$mismatched" -eq 0 ]; then
			pass "DKMS source: $checked/$checked tracked .c/.h/Makefile files match HEAD"
		else
			fail "DKMS source: $mismatched of $checked tracked files differ from HEAD ($missing missing, $unreadable unreadable)"
		fi

		# dkms.conf is expected to differ only by the installer's
		# PACKAGE_VERSION substitution (see 01x §3.3).
		if [ -f "$dkms_src/dkms.conf" ]; then
			norm='s/^PACKAGE_VERSION=.*/PACKAGE_VERSION="<version>"/'
			want=$(git -C "$REPO" show HEAD:dkms.conf 2>/dev/null | sed "$norm")
			got=$(sed "$norm" "$dkms_src/dkms.conf" 2>/dev/null)
			if [ "$want" = "$got" ]; then
				pass "dkms.conf: matches HEAD after PACKAGE_VERSION substitution"
			else
				fail "dkms.conf: differs from HEAD beyond PACKAGE_VERSION"
			fi
		else
			skip "dkms.conf: not present in DKMS source"
		fi
	fi
fi

# ---------------------------------------------------------------------------
# Optional clean build check
# ---------------------------------------------------------------------------
if [ "$DO_BUILD" -eq 1 ]; then
	echo
	if [ ! -d "/lib/modules/$KREL/build" ]; then
		skip "clean build: /lib/modules/$KREL/build missing"
	elif ! command -v make >/dev/null 2>&1 || ! command -v tar >/dev/null 2>&1; then
		skip "clean build: make/tar not available"
	else
		BUILD_DIR=$(mktemp -d "$TMPBASE/zxr-identity-build.XXXXXX") || BUILD_DIR=
		if [ -z "$BUILD_DIR" ]; then
			fail "clean build: cannot create temporary directory in $TMPBASE"
		elif ! git -C "$REPO" archive --format=tar HEAD >"$BUILD_DIR/head.tar"; then
			fail "clean build: git archive HEAD failed"
		elif ! tar -x -f "$BUILD_DIR/head.tar" -C "$BUILD_DIR"; then
			fail "clean build: tar extraction failed"
		else
			rm -f -- "$BUILD_DIR/head.tar"
			build_log=$BUILD_DIR/build.log
			if make -C "$BUILD_DIR" KDIR="/lib/modules/$KREL/build" >"$build_log" 2>&1; then
				built=$BUILD_DIR/$MOD_NAME.ko
				if [ ! -f "$built" ]; then
					fail "clean build: $MOD_NAME.ko not produced"
				else
					pass "clean build: HEAD built in $BUILD_DIR"
					built_src=$(modinfo -F srcversion "$built" 2>/dev/null | tr -d '\n') || built_src=
					built_bid=$(readelf -n "$built" 2>/dev/null | sed -n 's/^[[:space:]]*Build ID: \([0-9a-fA-F]*\).*/\1/p' | head -n 1) || built_bid=
					if [ -z "$built_src" ] || [ -z "$ko_src" ]; then
						skip "clean build srcversion: built='${built_src:-missing}' installed='${ko_src:-missing}'"
					elif [ "$built_src" = "$ko_src" ]; then
						pass "clean build srcversion: $built_src (matches installed)"
						if [ -n "$built_bid" ] && [ -n "$ko_bid" ] && [ "$built_bid" != "$ko_bid" ]; then
							note "clean-build Build ID $built_bid differs from installed $ko_bid (expected; srcversion matches)"
						fi
					else
						fail "clean build srcversion: built '$built_src' != installed '$ko_src'"
					fi
				fi
			else
				fail "clean build: make failed (last lines from build.log)"
				tail -n 15 "$build_log" 2>/dev/null | sed 's/^/    /'
			fi
		fi
	fi
fi

echo
echo "Summary: PASS=$PASS FAIL=$FAIL SKIP=$SKIP NOTE=$NOTES"
if [ "$FAIL" -ne 0 ]; then
	echo "RESULT: FAIL ($FAIL)"
	echo "EXIT=1"
	exit 1
fi
if [ "$NOTES" -ne 0 ]; then
	echo "RESULT: PASS (with $NOTES note(s))"
else
	echo "RESULT: PASS"
fi
echo "EXIT=0"
exit 0
