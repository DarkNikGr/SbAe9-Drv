#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Guard test for scripts/z/z-enable.
#
#   tests/z-enable-guard.sh
#
# Fake-root only: no root, no udev, no module load, no hardware. It checks
# that z-enable refuses until the installed module exposes a z_probe_ready
# bit for the selected card.
#
# Exit: 0 PASS, 1 FAIL.

set -u
LC_ALL=C
export LC_ALL

HERE=$(cd "$(dirname "$0")" && pwd)
ZEN=${Z_ENABLE:-$HERE/../scripts/z/z-enable}
PASS=0
FAIL=0

pass() { PASS=$((PASS + 1)); printf '  [PASS] %s\n' "$*"; }
fail() { FAIL=$((FAIL + 1)); printf '  [FAIL] %s\n' "$*"; }

[ -x "$ZEN" ] || { echo "missing/executable: $ZEN" >&2; exit 1; }

mkroot() {
	local r
	r=$(mktemp -d)
	mkdir -p "$r/sys/module/snd_hda_codec_creative/parameters"
	printf 'Y\n' > "$r/sys/module/snd_hda_codec_creative/parameters/z_family"
	printf '%s\n' "$r"
}

run_dry() {
	Z_ENABLE_ROOT="$1" "$ZEN" --card "$2" --dry-run 2>&1
}
run_status() {
	Z_ENABLE_ROOT="$1" "$ZEN" --status 2>&1
}

echo "z-enable probe-ready guard"

# 1. z_family present, z_probe_ready absent -> refusal.
R=$(mkroot)
out=$(run_dry "$R" zse)
if printf '%s\n' "$out" | grep -q 'no successful probe'; then
	pass "absent z_probe_ready refuses (dry-run)"
else
	fail "absent z_probe_ready did not refuse"
	printf '%s\n' "$out" | sed 's/^/    /'
fi
out=$(run_status "$R")
if printf '%s\n' "$out" | grep -q 'z_probe_ready: not exposed'; then
	pass "status says z_probe_ready is not exposed"
else
	fail "status did not report missing z_probe_ready"
fi
if printf '%s\n' "$out" | grep -q 'Z SE probe-ready: no'; then
	pass "status says Z SE is not probe-ready"
else
	fail "status did not say Z SE is not probe-ready"
fi
rm -rf "$R"

# 2. z_probe_ready=0 -> refusal.
R=$(mkroot)
printf '0\n' > "$R/sys/module/snd_hda_codec_creative/parameters/z_probe_ready"
out=$(run_dry "$R" zse)
if printf '%s\n' "$out" | grep -q 'no successful probe'; then
	pass "zero z_probe_ready refuses (dry-run)"
else
	fail "zero z_probe_ready did not refuse"
fi
# Real (non-dry) refusal must not write the generated rule.
Z_ENABLE_ROOT="$R" "$ZEN" --card zse >/dev/null 2>&1
rc=$?
if [ "$rc" -eq 1 ] && [ ! -e "$R/etc/udev/rules.d/00-z-override.rules" ]; then
	pass "real enable refuses with no files written"
else
	fail "real enable with zero z_probe_ready rc=$rc or wrote files"
fi
rm -rf "$R"

# 3. Z SE bit (BIT(2)=4) -> dry-run proceeds (no probe refusal).
R=$(mkroot)
printf '4\n' > "$R/sys/module/snd_hda_codec_creative/parameters/z_probe_ready"
out=$(run_dry "$R" zse)
if printf '%s\n' "$out" | grep -q 'no successful probe'; then
	fail "Z SE-ready bit still refused"
else
	pass "Z SE-ready bit allows dry-run"
fi
if printf '%s\n' "$out" | grep -q 'would write /etc/udev/rules.d/00-z-override.rules'; then
	pass "Z SE-ready dry-run would write the override"
else
	fail "Z SE-ready dry-run did not plan the override"
fi
rm -rf "$R"

# 4. Bit 0 (Z) must not enable Z SE.
R=$(mkroot)
printf '1\n' > "$R/sys/module/snd_hda_codec_creative/parameters/z_probe_ready"
out=$(run_dry "$R" zse)
if printf '%s\n' "$out" | grep -q 'no successful probe'; then
	pass "Z-only bit refuses Z SE"
else
	fail "Z-only bit did not refuse Z SE"
fi
rm -rf "$R"

# 5. Z SE bit must not enable Z.
R=$(mkroot)
printf '4\n' > "$R/sys/module/snd_hda_codec_creative/parameters/z_probe_ready"
out=$(run_dry "$R" z)
if printf '%s\n' "$out" | grep -q 'no successful probe'; then
	pass "Z SE-only bit refuses Z"
else
	fail "Z SE-only bit did not refuse Z"
fi
rm -rf "$R"

echo
printf 'Checks: %d PASS, %d FAIL\n' "$PASS" "$FAIL"
if [ "$FAIL" -gt 0 ]; then
	echo "RESULT: FAIL"
	exit 1
fi
echo "RESULT: PASS"
exit 0
