#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Fake-root tests for tests/z-family-probe.sh (the S1-S4 gate checker).
#
#   tests/z-family-probe-test.sh
#
# No root, no hardware, no module load, no audio and no writes outside a
# temporary tree. Z_PROBE_ROOT points the checker at a fake /proc + /sys;
# amixer, dmesg and lsmod are small stubs earlier on PATH.
#
# It exercises the exact S1 contract from docs/dev/reverse/04l-s1-pcm0p.md:
#   - pcm0p required, pcm0c forbidden (at every stage);
#   - PCM 1/6 absent, PCM 2/3/4 absent/SKIP at S1/S2 and required at S3;
#   - z_probe_ready bit 4 (4 and 12 pass, 0/1/8 fail);
#   - all eight dmesg lines and the no-WARN/BUG rule;
#   - the exact Master + Card Model control whitelist and forbidden names.
#
# Exit: 0 PASS, 1 FAIL.

set -u
LC_ALL=C
export LC_ALL

HERE=$(cd "$(dirname "$0")" && pwd)
PROBE=$HERE/z-family-probe.sh
TMP=$(mktemp -d "${TMPDIR:-/tmp}/z-family-probe-test.XXXXXX") || exit 1
R=$TMP/root
BIN=$TMP/bin
F=$R/fixtures
PASS=0
FAIL=0
OUT=
RC=0
RUN_STAGE=S1
RUN_REQUIRE_OPTIN=1
RUN_MODEL=

trap 'rm -rf "$TMP"' EXIT

pass() { PASS=$((PASS + 1)); printf '  [PASS] %s\n' "$*"; }
fail() { FAIL=$((FAIL + 1)); printf '  [FAIL] %s\n' "$*"; }

has() { printf '%s\n' "$OUT" | grep -Fq -- "$1"; }
hasnt() { ! has "$1"; }

expect_has() { # <text> <description>
	if has "$1"; then
		pass "$2"
	else
		fail "$2 (missing: $1)"
		printf '%s\n' "$OUT" | sed 's/^/        /'
	fi
}

expect_not() { # <text> <description>
	if hasnt "$1"; then
		pass "$2"
	else
		fail "$2 (unexpected: $1)"
		printf '%s\n' "$OUT" | sed 's/^/        /'
	fi
}

# run_probe <expected exit> <description> [args...]
run_probe() {
	local want=$1 desc=$2
	shift 2
	OUT=$(Z_PROBE_ROOT="$R" PATH="$BIN:${PATH:-/usr/bin:/bin}" \
		Z_PROBE_TEST_LSMOD="$F/lsmod" \
		Z_PROBE_TEST_DMESG="$F/dmesg" \
		Z_PROBE_TEST_AMIXER_CARD_MODEL="$F/card_model" \
		Z_PROBE_TEST_AMIXER_SCONTROLS="$F/scontrols" \
		Z_PROBE_STAGE="$RUN_STAGE" \
		Z_REQUIRE_OPTIN="$RUN_REQUIRE_OPTIN" \
		Z_MODEL="$RUN_MODEL" \
		"$PROBE" "$@" 2>&1)
	RC=$?
	if [ "$RC" = "$want" ]; then
		pass "$desc (exit $RC)"
	else
		fail "$desc (exit $RC, wanted $want)"
		printf '%s\n' "$OUT" | sed 's/^/        /'
	fi
}

make_stubs() {
	mkdir -p "$BIN"

	cat > "$BIN/lsmod" <<'EOF'
#!/bin/bash
[ -r "${Z_PROBE_TEST_LSMOD:-}" ] || exit 0
cat "$Z_PROBE_TEST_LSMOD"
EOF

	cat > "$BIN/dmesg" <<'EOF'
#!/bin/bash
[ -r "${Z_PROBE_TEST_DMESG:-}" ] || exit 1
cat "$Z_PROBE_TEST_DMESG"
EOF

	cat > "$BIN/amixer" <<'EOF'
#!/bin/bash
args=" $* "
case $args in
*" scontrols "*)
	[ -r "${Z_PROBE_TEST_AMIXER_SCONTROLS:-}" ] || exit 1
	cat "$Z_PROBE_TEST_AMIXER_SCONTROLS"
	exit 0
	;;
*" cget Card Model "*)
	[ -r "${Z_PROBE_TEST_AMIXER_CARD_MODEL:-}" ] || exit 1
	cat "$Z_PROBE_TEST_AMIXER_CARD_MODEL"
	exit 0
	;;
*" contents "*)
	exit 0
	;;
esac
exit 0
EOF

	chmod +x "$BIN/lsmod" "$BIN/dmesg" "$BIN/amixer"
}

# make_fixture builds a complete, passing S1 fake tree. Each test starts
# here and mutates exactly one thing.
make_fixture() {
	rm -rf "$R"
	mkdir -p "$F" \
		"$R/proc/asound/SE" \
		"$R/sys/module/snd_hda_codec_creative/parameters" \
		"$R/sys/class/sound/card0" \
		"$R/sys/devices/pci0000:00/0000:00:1f.3" \
		"$R/sys/bus/pci/drivers/snd-hda-codec-creative"

	cat > "$R/proc/asound/cards" <<'EOF'
 0 [SE             ]: SB-ZSE - Sound Blaster Z SE
                      Sound Blaster Z SE
EOF

	# S1/S2: playback-only PCM 0.
	: > "$R/proc/asound/SE/pcm0p"

	# Fake PCI binding. readlink -f resolves these inside the fake root.
	ln -s "$R/sys/devices/pci0000:00/0000:00:1f.3" \
		"$R/sys/class/sound/card0/device"
	ln -s "$R/sys/bus/pci/drivers/snd-hda-codec-creative" \
		"$R/sys/devices/pci0000:00/0000:00:1f.3/driver"
	printf 'snd-hda-codec-creative\n' \
		> "$R/sys/devices/pci0000:00/0000:00:1f.3/driver_override"
	printf '0x0028\n' \
		> "$R/sys/devices/pci0000:00/0000:00:1f.3/subsystem_device"

	printf 'Y\n' > "$R/sys/module/snd_hda_codec_creative/parameters/z_family"
	printf '4\n' > "$R/sys/module/snd_hda_codec_creative/parameters/z_probe_ready"
	printf '1\n' > "$R/sys/module/snd_hda_codec_creative/parameters/type_verbs"

	printf 'Module                  Size  Used by\nsnd_hda_codec_creative 163840  1\n' \
		> "$F/lsmod"

	cat > "$F/dmesg" <<'EOF'
[    0.000001] Sound Blaster Z SE detected: first-probe opt-in enabled
[    0.000002] Z: PMR1 0x18b030 0x000000 -> 0x000000
[    0.000003] Z SE: GCAP 0x1234, STATESTS 0x0001, output SD base 0xdeadbeef
[    0.000004] Z: codec-type Zx, 37 dwords
[    0.000005] Z SE: main codec confirmed (SSID 0x11020028)
[    0.000006] Z SE: DSP ready (ctefx.bin, 0x40004 = 1)
[    0.000007] Z SE: PCM 0 path ready (stage 2)
[    0.000008] IRQ 42 registered
[    0.000009] Z SE: first-probe card registered (no debugfs yet)
EOF

	cat > "$F/card_model" <<'EOF'
numid=1,iface=CARD,name='Card Model'
  ; type=ENUMERATED,access=rw------,values=1,items=1
  ; Item #0 'Sound Blaster Z SE'
  : values=0
EOF

	cat > "$F/scontrols" <<'EOF'
Simple mixer control 'Master Playback Volume',0
Simple mixer control 'Master Playback Switch',0
EOF

	RUN_STAGE=S1
	RUN_REQUIRE_OPTIN=1
	RUN_MODEL=
}

make_stubs

if [ ! -r "$PROBE" ]; then
	echo "FAIL: missing probe: $PROBE" >&2
	exit 1
fi

echo "z-family-probe fake-root test"

# --- PASS: the complete S1 contract ---------------------------------------

make_fixture
run_probe 0 "complete S1 fixture passes"
expect_has "RESULT: PASS" "S1 result is PASS"
expect_not "RESULT: FAIL" "S1 result has no FAIL"
expect_has "[PASS] PCM 0 playback registered (pcm0p)" "pcm0p is required"
expect_has "[PASS] PCM 0 capture (pcm0c) absent" "pcm0c is forbidden"
expect_has "[PASS] PCM 1 (Direct) absent" "PCM 1 is absent"
expect_has "[PASS] PCM 6 (DBpro RCA) absent" "PCM 6 is absent"
expect_has "[SKIP] pcm2c absent at S1" "PCM 2 absence is a SKIP at S1"
expect_has "[SKIP] pcm3c absent at S1" "PCM 3 absence is a SKIP at S1"
expect_has "[SKIP] pcm4p absent at S1" "PCM 4 absence is a SKIP at S1"
expect_has "[PASS] z_probe_ready has the Z SE bit 4 (value 4)" "bit 4 is accepted"
expect_has "[PASS] dmesg: Z SE first-probe opt-in" "dmesg opt-in line is required"
expect_has "[PASS] dmesg: Z SE GCAP/STATESTS/output SD base" "dmesg GCAP line is required"
expect_has "[PASS] dmesg: 37-dword Zx codec-type table" "dmesg 37-dword line is required"
expect_has "[PASS] dmesg: Z SE main codec confirmed" "dmesg codec SSID line is required"
expect_has "[PASS] dmesg: Z SE DSP ready" "dmesg DSP line is required"
expect_has "[PASS] dmesg: Z SE PCM 0 path ready (stage 2)" "dmesg PCM 0 line is required"
expect_has "[PASS] dmesg: IRQ registered" "dmesg IRQ line is required"
expect_has "[PASS] dmesg: Z SE first-probe card registered" "dmesg registration line is required"
expect_has "[PASS] control: Master Playback Volume" "Master Playback Volume is required"
expect_has "[PASS] control: Master Playback Switch" "Master Playback Switch is required"
expect_has "[PASS] Card Model is Sound Blaster Z SE" "Card Model is the exact value"

make_fixture
printf '12\n' > "$R/sys/module/snd_hda_codec_creative/parameters/z_probe_ready"
run_probe 0 "z_probe_ready=12 (ZxR bit also set) passes"
expect_has "[PASS] z_probe_ready has the Z SE bit 4 (value 12)" "value 12 still has bit 4"

make_fixture
RUN_STAGE=S2
run_probe 0 "S2 uses the same playback-only map"

make_fixture
printf "Simple mixer control 'Card Model',0\n" >> "$F/scontrols"
run_probe 0 "Card Model listed in scontrols is allowed"

make_fixture
run_probe 0 "numeric card argument passes" 0

make_fixture
run_probe 0 "card id argument passes" SE

# --- SKIP: no card, wrong model, unloaded module --------------------------

make_fixture
: > "$R/proc/asound/cards"
run_probe 77 "empty card list skips"
expect_has "[SKIP] no Z/Zx/Z SE card in /proc/asound/cards (ZxR ignored)" \
	"no-card SKIP names the empty list"
expect_has "RESULT: SKIP" "no-card result is SKIP"

make_fixture
cat > "$R/proc/asound/cards" <<'EOF'
 0 [ZXR            ]: SB-ZxR - Sound Blaster ZxR
                      Sound Blaster ZxR
EOF
run_probe 77 "a ZxR is ignored"
expect_has "[SKIP] no Z/Zx/Z SE card in /proc/asound/cards (ZxR ignored)" \
	"ZxR-only card list skips"

make_fixture
RUN_MODEL=ZxR
run_probe 77 "an explicitly selected ZxR skips"
expect_has "[SKIP] card 'SE' is a ZxR; this checker is for Z/Zx/Z SE" \
	"ZxR model SKIP is explicit"

make_fixture
printf 'Module                  Size  Used by\n' > "$F/lsmod"
run_probe 77 "an unloaded module skips"
expect_has "[SKIP] module snd_hda_codec_creative is not loaded (probe not attempted)" \
	"unloaded module SKIP is explicit"

# --- FAIL: PCM map --------------------------------------------------------

make_fixture
rm -f "$R/proc/asound/SE/pcm0p"
run_probe 1 "missing pcm0p fails"
expect_has "[FAIL] PCM 0 playback missing (pcm0p)" "missing pcm0p is a FAIL"

make_fixture
: > "$R/proc/asound/SE/pcm0c"
run_probe 1 "pcm0c present fails"
expect_has "[FAIL] PCM 0 capture (pcm0c) present" "pcm0c is forbidden at S1"

make_fixture
: > "$R/proc/asound/SE/pcm1p"
run_probe 1 "PCM 1 present fails"
expect_has "[FAIL] PCM 1 (Direct) is present" "PCM 1 must be absent"

make_fixture
: > "$R/proc/asound/SE/pcm6c"
run_probe 1 "PCM 6 present fails"
expect_has "[FAIL] PCM 6 (DBpro RCA) is present" "PCM 6 must be absent"

make_fixture
: > "$R/proc/asound/SE/pcm2c"
run_probe 1 "PCM 2 present at S1 fails"
expect_has "[FAIL] pcm2c present at S1" "PCM 2 must be absent at S1"

make_fixture
: > "$R/proc/asound/SE/pcm2c"
: > "$R/proc/asound/SE/pcm3c"
: > "$R/proc/asound/SE/pcm4p"
RUN_STAGE=S3
run_probe 0 "S3 accepts PCM 2/3/4"
expect_has "[PASS] PCM 2 (What U Hear) registered" "S3 PCM 2 is required"
expect_has "[PASS] PCM 3 (optical in) registered" "S3 PCM 3 is required"
expect_has "[PASS] PCM 4 (optical out) registered" "S3 PCM 4 is required"

make_fixture
: > "$R/proc/asound/SE/pcm2c"
: > "$R/proc/asound/SE/pcm3c"
: > "$R/proc/asound/SE/pcm4p"
: > "$R/proc/asound/SE/pcm0c"
RUN_STAGE=S3
run_probe 1 "S3 still forbids pcm0c"
expect_has "[FAIL] PCM 0 capture (pcm0c) present" "pcm0c is forbidden at S3 too"

# --- FAIL: z_probe_ready bit 4 and opt-in state ---------------------------

make_fixture
printf '0\n' > "$R/sys/module/snd_hda_codec_creative/parameters/z_probe_ready"
run_probe 1 "z_probe_ready=0 fails"
expect_has "[FAIL] z_probe_ready value 0 lacks the Z SE bit 4" "bit 4 clear is a FAIL"

make_fixture
printf '1\n' > "$R/sys/module/snd_hda_codec_creative/parameters/z_probe_ready"
run_probe 1 "z_probe_ready=1 (Z only) fails for Z SE"
expect_has "[FAIL] z_probe_ready value 1 lacks the Z SE bit 4" "Z-only bit is not Z SE"

make_fixture
printf '8\n' > "$R/sys/module/snd_hda_codec_creative/parameters/z_probe_ready"
run_probe 1 "z_probe_ready=8 (ZxR only) fails"
expect_has "[FAIL] z_probe_ready value 8 lacks the Z SE bit 4" "ZxR-only bit is not Z SE"

make_fixture
rm -f "$R/sys/module/snd_hda_codec_creative/parameters/z_probe_ready"
run_probe 1 "absent z_probe_ready fails"
expect_has "[FAIL] z_probe_ready parameter is not exposed" "absent parameter is a FAIL"

make_fixture
printf 'abc\n' > "$R/sys/module/snd_hda_codec_creative/parameters/z_probe_ready"
run_probe 1 "non-numeric z_probe_ready fails"
expect_has "[FAIL] z_probe_ready has unexpected value 'abc'" "non-numeric value is a FAIL"

make_fixture
printf '0\n' > "$R/sys/module/snd_hda_codec_creative/parameters/z_family"
run_probe 1 "z_family=0 fails"
expect_has "[FAIL] z_family opt-in is 0 but the card is bound" "z_family=0 is a FAIL"

make_fixture
rm -f "$R/sys/module/snd_hda_codec_creative/parameters/z_family"
run_probe 0 "absent z_family is a SKIP, not a FAIL"
expect_has "[SKIP] no z_family module parameter" "absent z_family is a SKIP"

make_fixture
printf 'snd_hda_intel\n' \
	> "$R/sys/devices/pci0000:00/0000:00:1f.3/driver_override"
run_probe 1 "wrong driver_override fails"
expect_has "[FAIL] driver_override is 'snd_hda_intel', expected snd-hda-codec-creative" \
	"wrong override is a FAIL"

make_fixture
printf 'snd_hda_intel\n' \
	> "$R/sys/devices/pci0000:00/0000:00:1f.3/driver_override"
RUN_REQUIRE_OPTIN=0
run_probe 0 "Z_REQUIRE_OPTIN=0 downgrades a missing override to SKIP"
expect_has "[SKIP] driver_override is 'snd_hda_intel' (diagnostic mode)" \
	"diagnostic mode skips the override check"

# --- FAIL: dmesg contract -------------------------------------------------

make_fixture
grep -vF 'PCM 0 path ready' "$F/dmesg" > "$F/dmesg.new"
mv "$F/dmesg.new" "$F/dmesg"
run_probe 1 "a missing required dmesg line fails"
expect_has "[FAIL] dmesg: missing 'Z SE: PCM 0 path ready (stage 2)'" \
	"missing PCM 0 dmesg line is a FAIL"

make_fixture
grep -vF 'Z: codec-type Zx, 37 dwords' "$F/dmesg" > "$F/dmesg.new"
mv "$F/dmesg.new" "$F/dmesg"
run_probe 1 "a missing 37-dword line fails"
expect_has "[FAIL] dmesg: missing 'Z: codec-type Zx, 37 dwords'" \
	"missing 37-dword line is a FAIL"

make_fixture
printf '[    0.000010] WARNING: fake bring-up warning\n' >> "$F/dmesg"
run_probe 1 "a WARNING in dmesg fails"
expect_has "[FAIL] dmesg contains a warning/BUG/bring-up failure" "WARN/BUG is a FAIL"

make_fixture
rm -f "$F/dmesg"
run_probe 0 "unreadable dmesg is a SKIP, not a FAIL"
expect_has "[SKIP] dmesg is not readable; expected-line checks skipped" \
	"unreadable dmesg skips its checks"

# --- FAIL: exact mixer contract -------------------------------------------

make_fixture
grep -vF "Master Playback Volume" "$F/scontrols" > "$F/scontrols.new"
mv "$F/scontrols.new" "$F/scontrols"
run_probe 1 "a missing Master Playback Volume fails"
expect_has "[FAIL] missing control: Master Playback Volume" "missing Master volume is a FAIL"

make_fixture
printf "Simple mixer control 'Output Select',0\n" >> "$F/scontrols"
run_probe 1 "Output Select at S1 fails"
expect_has "[FAIL] control beyond minimal S1: Output Select" "Output Select is forbidden"

make_fixture
printf "Simple mixer control 'Line In',0\n" >> "$F/scontrols"
run_probe 1 "an arbitrary extra control fails"
expect_has "[FAIL] unexpected S1 control: Line In" "exact whitelist is enforced"

make_fixture
printf "Simple mixer control 'Head Unit Output',0\n" >> "$F/scontrols"
run_probe 1 "an AE-only control fails"
expect_has "[FAIL] AE-only control exposed: Head Unit Output" "AE-only control is forbidden"

make_fixture
printf "Simple mixer control 'PCM Bit Depth',0\n" >> "$F/scontrols"
run_probe 1 "a bit-depth control fails"
expect_has "[FAIL] AE/generic bit-depth control exposed: PCM Bit Depth" \
	"PCM Bit Depth is forbidden"

make_fixture
cat > "$F/card_model" <<'EOF'
numid=1,iface=CARD,name='Card Model'
  ; type=ENUMERATED,access=rw------,values=1,items=1
  ; Item #0 'Sound Blaster Z'
  : values=0
EOF
run_probe 1 "a wrong Card Model fails"
expect_has "[FAIL] Card Model is 'Sound Blaster Z', expected Sound Blaster Z SE" \
	"Card Model must be the exact Z SE string"

# --- input validation -----------------------------------------------------

make_fixture
RUN_STAGE=S9
run_probe 2 "an invalid stage exits 2"
expect_has "Z_PROBE_STAGE must be S1, S2, S3 or S4" "invalid stage message is explicit"

OUT=$(Z_PROBE_ROOT=/nonexistent/root "$PROBE" 2>&1)
RC=$?
if [ "$RC" = 2 ]; then
	pass "a missing Z_PROBE_ROOT exits 2"
else
	fail "a missing Z_PROBE_ROOT exits $RC, wanted 2"
fi
expect_has "Z_PROBE_ROOT: not a test directory" "missing fake root message is explicit"

# --- summary --------------------------------------------------------------

printf '\nChecks: %d PASS, %d FAIL\n' "$PASS" "$FAIL"
if [ "$FAIL" -gt 0 ]; then
	printf 'RESULT: FAIL\n'
	exit 1
fi
printf 'RESULT: PASS\n'
exit 0
