#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Fake-root test for scripts/z/z-enable.
#
#   tests/z-enable-test.sh
#
# It never touches /etc, /usr/share, /sys, udev or the running driver. Every
# z-enable call uses Z_ENABLE_ROOT=<temporary directory>; udevadm is skipped
# by the helper itself in that mode. The test covers the no-z_family and
# no-z_probe_ready refusals, --dry-run, enable, --status, --disable
# (including a wrong --card guard) and the unknown modprobe install-line
# refusal.
#
# Exit: 0 PASS, 1 FAIL.

set -u
LC_ALL=C
export LC_ALL

HERE=$(cd "$(dirname "$0")" && pwd)
ENABLE=$HERE/../scripts/z/z-enable
SRC=$HERE/../config/z/z
TMP=$(mktemp -d "${TMPDIR:-/tmp}/z-enable-test.XXXXXX") || exit 1
R=$TMP/root
PASS=0
FAIL=0
OUT=
RC=0

trap 'rm -rf "$TMP"' EXIT

pass() { PASS=$((PASS + 1)); printf '  [PASS] %s\n' "$*"; }
fail() { FAIL=$((FAIL + 1)); printf '  [FAIL] %s\n' "$*"; }
check() { if "$@"; then pass "$*"; else fail "$*"; fi; }

# run_z <expected rc> <description> <args...>
run_z() {
	local want=$1 desc=$2
	shift 2
	OUT=$(Z_ENABLE_ROOT="$R" "$ENABLE" "$@" 2>&1)
	RC=$?
	if [ "$RC" = "$want" ]; then
		pass "$desc (exit $RC)"
	else
		fail "$desc (exit $RC, wanted $want)"
		printf '%s\n' "$OUT" | sed 's/^/        /'
	fi
}

has() {
	printf '%s\n' "$OUT" | grep -Fq -- "$1"
}

exists() { [ -e "$R$1" ]; }
missing() { [ ! -e "$R$1" ]; }

make_root() {
	rm -rf "$R"
	mkdir -p "$R/etc" "$R/sys/module/snd_hda_codec_creative/parameters" \
		"$R/usr/share/creative-ae9/z"
	local f
	for f in 00-z-override.rules 89-z-pipewire.rules creative-z.conf \
		 creative-z-output.conf README.md; do
		cp "$SRC/$f" "$R/usr/share/creative-ae9/z/$f"
	done
}
add_support() {
	printf '1\n' > "$R/sys/module/snd_hda_codec_creative/parameters/z_family"
}
add_probe_ready() {
	printf '%s\n' "${1:-4}" > "$R/sys/module/snd_hda_codec_creative/parameters/z_probe_ready"
}
drop_support() {
	rm -f "$R/sys/module/snd_hda_codec_creative/parameters/z_family" \
		"$R/sys/module/snd_hda_codec_creative/parameters/z_probe_ready"
}

if [ ! -x "$ENABLE" ] || [ ! -f "$SRC/creative-z.conf" ]; then
	echo "FAIL: source files missing ($ENABLE, $SRC)"
	exit 1
fi

echo "z-enable fake-root test"

# 1. No z_family option: enable must refuse before writing anything.
make_root
drop_support
run_z 1 "no z_family: enable refuses" --card zse
has "does not advertise" && pass "refusal names the missing z_family option" ||
	fail "refusal does not mention z_family"
check missing /etc/udev/rules.d/00-z-override.rules
check missing /etc/modprobe.d/ae0-z-override.conf

# 2. With z_family but no successful probe, a dry run is safe: it previews
#    nothing and changes nothing.
add_support
run_z 0 "z_family without probe-ready: dry-run succeeds" --card zse --dry-run
has "no successful probe" && pass "dry-run reports the missing probe" ||
	fail "dry-run does not report the missing probe"
check missing /etc/udev/rules.d/00-z-override.rules
check missing /etc/modprobe.d/ae0-z-override.conf
check missing /var/lib/creative-ae9/z-enable.files

# 3. Status is read-only and reports support/probe state.
run_z 0 "status succeeds" --status
has "z_family support: yes" && pass "status reports z_family support" ||
	fail "status does not report z_family support"
has "Z SE probe-ready: no" && pass "status reports Z SE not probe-ready" ||
	fail "status does not report the missing Z SE probe"
has "active opt-in: not recorded" && pass "status reports no active opt-in" ||
	fail "status reports an opt-in before enable"
check missing /etc/udev/rules.d/00-z-override.rules

# 4. A real probe bit (BIT(2) = Z SE) allows enable; check every file.
add_probe_ready 4
run_z 0 "enable Z SE succeeds" --card zse
check exists /etc/udev/rules.d/00-z-override.rules
check exists /etc/modprobe.d/ae0-z-override.conf
check exists /etc/udev/rules.d/89-z-pipewire.rules
check exists /usr/share/alsa-card-profile/mixer/profile-sets/creative-z.conf
check exists /usr/share/alsa-card-profile/mixer/paths/creative-z-output.conf
check exists /var/lib/creative-ae9/z-enable.files
if grep -Fq 'ATTR{subsystem_device}=="0x0028"' "$R/etc/udev/rules.d/00-z-override.rules" &&
   ! grep -Fq 'ATTR{subsystem_device}=="0x0025"' "$R/etc/udev/rules.d/00-z-override.rules"; then
	pass "override contains only the selected Z SE subsystem"
else
	fail "override contains the wrong subsystem set"
fi
if grep -Fq 'options snd-hda-codec-creative z_family=1' \
	"$R/etc/modprobe.d/ae0-z-override.conf"; then
	pass "fallback sets z_family=1"
else
	fail "fallback does not set z_family=1"
fi
if grep -Fq '# z-enable card=zse' "$R/var/lib/creative-ae9/z-enable.files"; then
	pass "manifest records card=zse"
else
	fail "manifest does not record card=zse"
fi

# 5. Status sees the active opt-in.
run_z 0 "status after enable succeeds" --status
has "active opt-in: zse" && pass "status reports active opt-in zse" ||
	fail "status does not report active opt-in zse"
has "z_family=1 configured: yes" && pass "status reports z_family=1" ||
	fail "status does not report z_family=1"
has "Z SE probe-ready: no" && fail "status still reports Z SE not probe-ready" ||
	pass "status sees the Z SE probe bit"

# 6. A wrong --card on disable must not remove the Z SE opt-in.
run_z 1 "disable with the wrong card refuses" --disable --card z
check exists /etc/udev/rules.d/00-z-override.rules
check exists /var/lib/creative-ae9/z-enable.files

# 7. A dry-run disable also changes nothing.
run_z 0 "disable --dry-run succeeds" --disable --dry-run
has "would remove" && pass "disable --dry-run prints the removals" ||
	fail "disable --dry-run prints no removals"
check exists /etc/udev/rules.d/00-z-override.rules

# 8. The matching disable removes the helper-owned files.
run_z 0 "disable Z SE succeeds" --card zse --disable
check missing /etc/udev/rules.d/00-z-override.rules
check missing /etc/modprobe.d/ae0-z-override.conf
check missing /etc/udev/rules.d/89-z-pipewire.rules
check missing /usr/share/alsa-card-profile/mixer/profile-sets/creative-z.conf
check missing /usr/share/alsa-card-profile/mixer/paths/creative-z-output.conf
check missing /var/lib/creative-ae9/z-enable.files

# 9. An unknown install snd_hda_intel line blocks enable.
make_root
add_support
add_probe_ready 4
mkdir -p "$R/etc/modprobe.d"
printf 'install snd_hda_intel true\n' > "$R/etc/modprobe.d/50-unknown.conf"
run_z 1 "unknown install line refuses" --card zse
has "50-unknown.conf" && pass "refusal names the conflicting file" ||
	fail "refusal does not name the conflicting file"
check missing /etc/udev/rules.d/00-z-override.rules

echo
echo "Checks: $PASS PASS, $FAIL FAIL"
if [ "$FAIL" -eq 0 ]; then
	echo "RESULT: PASS"
	exit 0
fi
echo "RESULT: FAIL"
exit 1
