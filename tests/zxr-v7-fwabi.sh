#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# ZxR v7 Windows-firmware ABI test.
#
# Wave 7 adds the three ABI steps that findings 14 identifies as the
# difference between the Windows ZxR driver and the Linux route, all only
# when zxr_winfw=1 and zxr_winfw_abi=1 (the default with zxr_winfw=1):
#
#   1. 0x18b008 bit 3 (stream-engine hold): read, set, write, clear, write
#      (the Windows set-then-clear pulse) at DSP start and playback start,
#      and a clear at stop (ctHda.sys 0xa085 / 0xf637).
#   2. Post-load defaults 0x96/0x3c = 0 (headroom) and
#      0x31/0 = 0x40000000 (What U Hear source 2.0) after the handshake,
#      before route init. 0x32/0 stays where the Linux route already sends
#      it (0x40000000).
#   3. A forced 0x96/0x3a = 0 (unmute) without the AE-9-derived GET
#      readback, logged once.
#
# This script is READ-ONLY: it reads module parameters, /proc/asound,
# debugfs (when readable), the firmware hashes and the kernel log. It does
# not load or unload a module, open a PCM, write a mixer control or touch a
# card register. The playback/capture commands it prints are for a person
# to run by hand when doing the A/B.
#
# The test SKIPs unless the running module has zxr_winfw=1. With
# zxr_winfw_abi=0 it checks only the image+handshake part and SKIPs the
# three ABI log checks.
#
# Usage:
#   ./zxr-v7-fwabi.sh
#   ZXR_CARD_ID=ZxR ./zxr-v7-fwabi.sh
#   ./zxr-v7-fwabi.sh --help
#
# Exit status: 0 if no check failed (SKIP is not a failure), 1 otherwise.

set -u
set -o pipefail

PROG=${0##*/}
CARD_ID=${ZXR_CARD_ID:-ZxR}
MOD=snd-hda-codec-creative-ae9
PARAM_DIR=/sys/module/$MOD/parameters
WINFW_MAIN=/lib/firmware/creative-zxr/ctefx-win.bin
WINFW_OVERLAY=/lib/firmware/creative-zxr/ctefx-win-overlay.bin
WINFW_MAIN_SHA=90ba1de2e2d088c2a42bd111c970f8ee3d986a3057a83bf5b3b5f187c7287e86
WINFW_OVERLAY_SHA=ecc0740bde7ead2be16526edb9d6089ca6413c672679ceeb33b0f13b712dfe1c

PASS=0
FAIL=0
SKIP=0

usage() {
	sed -n '2,35p' "$0" | sed 's/^# \{0,1\}//'
	exit "${1:-0}"
}

case "${1:-}" in
-h|--help) usage 0 ;;
'') ;;
*) printf '%s: unknown argument: %s (see --help)\n' "$PROG" "$1" >&2; exit 2 ;;
esac

say() { printf '%s\n' "$*"; }
sec() { printf '\n== %s ==\n' "$*"; }
note() { printf '         %s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

record() {	# status name [detail]
	local status=$1 name=$2 detail=${3:-}
	case "$status" in
	PASS) PASS=$((PASS + 1)) ;;
	FAIL) FAIL=$((FAIL + 1)) ;;
	SKIP) SKIP=$((SKIP + 1)) ;;
	esac
	if [ -n "$detail" ]; then
		printf '  [%s] %s (%s)\n' "$status" "$name" "$detail"
	else
		printf '  [%s] %s\n' "$status" "$name"
	fi
}

param() {	# name
	local p=$PARAM_DIR/$1
	[ -r "$p" ] || return 1
	tr -d '\n' <"$p"
}

is_on() { [ "$1" = Y ] || [ "$1" = 1 ]; }

# Kernel log of this boot, without writing a temporary file. dmesg may be
# restricted; journalctl -k is the fallback, then the test SKIPs log checks.
read_log() {
	if have dmesg && dmesg >/dev/null 2>&1; then
		dmesg 2>/dev/null
	elif have journalctl && journalctl -k -n 5000 --no-pager >/dev/null 2>&1; then
		journalctl -k -n 5000 --no-pager 2>/dev/null
	else
		return 1
	fi
}

printf 'ZxR v7 Windows-firmware ABI test (%s)\n' "$(date '+%Y-%m-%d %H:%M:%S')"

sec "Preflight"

if [ ! -r "$PARAM_DIR/zxr_winfw" ]; then
	record SKIP "module $MOD is loaded" "no $PARAM_DIR/zxr_winfw"
	say ""
	say "verdict: SKIP (the ZxR driver module is not loaded)"
	exit 0
fi
record PASS "module $MOD is loaded"

WINFW=$(param zxr_winfw) || WINFW=
if ! is_on "$WINFW"; then
	record SKIP "zxr_winfw=1" "running value ${WINFW:-?}"
	say ""
	say "verdict: SKIP (zxr_winfw is not 1; the Windows firmware/ABI path is off)"
	exit 0
fi
record PASS "zxr_winfw=1"

ABI=$(param zxr_winfw_abi) || ABI=unknown
case "$ABI" in
Y|1) record PASS "zxr_winfw_abi is on" "Windows ABI steps enabled" ;;
N|0) record SKIP "zxr_winfw_abi is on" "0: image and handshake only" ;;
*) record SKIP "zxr_winfw_abi parameter" "not readable; older module?" ;;
esac

LOG=$(read_log) || LOG=
if [ -n "$LOG" ]; then
	record PASS "kernel log readable"
else
	record SKIP "kernel log readable" \
		"dmesg and journalctl -k unavailable (run as root for the log checks)"
fi

# The card only matters for the manual steps and the read-only state view.
card_seen=0
if [ -r /proc/asound/cards ] && grep -qw "$CARD_ID" /proc/asound/cards; then
	card_seen=1
	record PASS "card '$CARD_ID' present"
else
	record SKIP "card '$CARD_ID' present" \
		"no '$CARD_ID' in /proc/asound/cards; set ZXR_CARD_ID"
fi

sec "Firmware pair"

for f in "$WINFW_MAIN" "$WINFW_OVERLAY"; do
	if [ -r "$f" ]; then
		record PASS "$(basename "$f") present"
	else
		record SKIP "$(basename "$f") present" "not installed"
	fi
done
if [ -r "$WINFW_MAIN" ] && [ -r "$WINFW_OVERLAY" ] && have sha256sum; then
	main_sha=$(sha256sum "$WINFW_MAIN" 2>/dev/null | awk '{print $1}')
	ovl_sha=$(sha256sum "$WINFW_OVERLAY" 2>/dev/null | awk '{print $1}')
	if [ "$main_sha" = "$WINFW_MAIN_SHA" ]; then
		record PASS "main image hash" "90ba1de2...7287e86"
	else
		record FAIL "main image hash" "got ${main_sha:-?}"
	fi
	if [ "$ovl_sha" = "$WINFW_OVERLAY_SHA" ]; then
		record PASS "overlay hash" "ecc0740b...712dfe1c"
	else
		record FAIL "overlay hash" "got ${ovl_sha:-?}"
	fi
fi

sec "Windows image load and handshake"

if [ -z "$LOG" ]; then
	record SKIP "Windows image load logged" "kernel log unavailable"
	record SKIP "handshake completed" "kernel log unavailable"
else
	if printf '%s\n' "$LOG" | grep -q 'ZxR: Windows firmware experiment: loading'; then
		record PASS "Windows image load logged"
	else
		record FAIL "Windows image load logged" \
			"no 'Windows firmware experiment: loading' line"
	fi
	if printf '%s\n' "$LOG" | grep -q 'ZxR: DSP ready (Windows'; then
		record PASS "handshake completed" "DSP ready after 0x0c 3/4/5"
	else
		record FAIL "handshake completed" \
			"no 'DSP ready (Windows ...)' line"
	fi
	if printf '%s\n' "$LOG" | grep -q \
		'ZxR: Windows firmware experiment failed'; then
		record FAIL "no fallback to ctefx.bin" \
			"the experiment failed and fell back (check the log)"
	else
		record PASS "no fallback to ctefx.bin"
	fi
fi

sec "Windows ABI steps"

if ! is_on "$ABI"; then
	record SKIP "0x18b008 hold pulse" "zxr_winfw_abi=0"
	record SKIP "post-load defaults" "zxr_winfw_abi=0"
	record SKIP "forced 0x96/0x3a unmute" "zxr_winfw_abi=0"
elif [ -z "$LOG" ]; then
	record SKIP "0x18b008 hold pulse" "kernel log unavailable"
	record SKIP "post-load defaults" "kernel log unavailable"
	record SKIP "forced 0x96/0x3a unmute" "kernel log unavailable"
else
	if printf '%s\n' "$LOG" |
	   grep -q 'ZxR winfw-abi: DSP start .*0x18b008 pulse'; then
		record PASS "0x18b008 hold pulse at DSP start"
	else
		record FAIL "0x18b008 hold pulse at DSP start" \
			"no 'DSP start ... 0x18b008 pulse' line"
	fi
	if printf '%s\n' "$LOG" |
	   grep -q 'ZxR winfw-abi: post-load defaults after handshake'; then
		record PASS "post-load defaults logged"
	else
		record FAIL "post-load defaults logged" \
			"no 'post-load defaults after handshake' line"
	fi
	if printf '%s\n' "$LOG" |
	   grep -q '0x96/0x3c=0 (headroom)'; then
		record PASS "0x96/0x3c = 0"
	else
		record FAIL "0x96/0x3c = 0" "headroom default not logged"
	fi
	if printf '%s\n' "$LOG" |
	   grep -q '0x31/0=0x40000000 (WUH source 2.0)'; then
		record PASS "0x31/0 = 0x40000000"
	else
		record FAIL "0x31/0 = 0x40000000" "WUH source default not logged"
	fi
	# These two only appear once a playback stream has been opened and
	# stopped at least once since the module loaded.
	if printf '%s\n' "$LOG" |
	   grep -q 'ZxR winfw-abi: playback start .*0x18b008 pulse'; then
		record PASS "0x18b008 hold pulse at playback start"
	else
		record SKIP "0x18b008 hold pulse at playback start" \
			"no playback since load; see the manual steps"
	fi
	if printf '%s\n' "$LOG" |
	   grep -q 'ZxR winfw-abi: playback stop .*0x18b008 .*clear'; then
		record PASS "0x18b008 clear at playback stop"
	else
		record SKIP "0x18b008 clear at playback stop" \
			"no playback since load; see the manual steps"
	fi
	if printf '%s\n' "$LOG" |
	   grep -q 'ZxR winfw-abi: .*forced 0x96/0x3a=0'; then
		record PASS "forced 0x96/0x3a = 0 unmute"
		if printf '%s\n' "$LOG" |
		   grep -q 'forced 0x96/0x3a=0 (no GET readback, logged once)'; then
			record PASS "forced unmute has no GET readback"
		else
			record FAIL "forced unmute has no GET readback" \
				"log line does not say 'no GET readback'"
		fi
	else
		record SKIP "forced 0x96/0x3a = 0 unmute" \
			"no output unmute since load; see the manual steps"
	fi
fi

sec "Read-only state"

DBG_STATE=${ZXR_DBG_STATE:-}
if [ -z "$DBG_STATE" ] && [ -d /sys/kernel/debug ]; then
	# debugfs creates one directory per PCI device (pci_name): find the
	# "state" file whose header says ZxR instead of guessing the path.
	for f in /sys/kernel/debug/*/state; do
		[ -r "$f" ] || continue
		if grep -q 'driver .*ZxR' "$f" 2>/dev/null; then
			DBG_STATE=$f
			break
		fi
	done
fi
if [ -n "$DBG_STATE" ] && [ -r "$DBG_STATE" ]; then
	if grep -q 'driver .*ZxR' "$DBG_STATE"; then
		record PASS "debugfs state is ZxR"
		if grep -q 'state: up' "$DBG_STATE"; then
			record PASS "driver state up"
		else
			record FAIL "driver state up" "debugfs does not say 'state: up'"
		fi
	else
		record FAIL "debugfs state is ZxR" "unexpected content"
	fi
else
	record SKIP "debugfs state readable" \
		"needs root and a mounted debugfs"
fi

sec "Manual A/B (not run by this script)"

if [ "$card_seen" -eq 1 ]; then
	say "  # 1. Speakers output, 1 kHz stereo on the default playback PCM:"
	say "  speaker-test -D plughw:$CARD_ID,0 -c 2 -r 48000 -t sine -f 1000 -l 1"
	say "  #    or: aplay -D plughw:$CARD_ID,0 /path/to/1kHz-stereo.wav"
	say "  # 2. In another terminal, watch the exact ABI commands:"
	say "  dmesg -w | grep 'ZxR winfw-abi'"
	say "  # 3. Capture What U Hear (find its PCM number with 'arecord -l'):"
	say "  arecord -D plughw:$CARD_ID,<N> -f S16_LE -r 48000 -c 2 -d 5 \\"
	say "      /tmp/zxr-wuh.wav"
	say "  # 4. Compare the RMS of /tmp/zxr-wuh.wav with the ctefx.bin"
	say "  #    baseline (wave 4: RMS 167833105) and with zxr_winfw_abi=0."
else
	say "  # Card '$CARD_ID' was not found; set ZXR_CARD_ID and rerun."
fi

say ""
say "  # A/B isolation, one card, no stream running during the reload:"
say "  #   Windows ABI:       zxr_winfw=1 zxr_winfw_abi=1   (default)"
say "  #   image+handshake:   zxr_winfw=1 zxr_winfw_abi=0"
say "  #   Linux baseline:    zxr_winfw=0"
say "  sudo modprobe -r $MOD"
say "  sudo modprobe $MOD zxr_winfw=1 zxr_winfw_abi=1"
say "  # Repeat 1-4, then reload with zxr_winfw_abi=0 and compare."
say ""
say "  # Recovery if a step regresses (no hardware action by this script):"
say "  sudo modprobe -r $MOD && sudo modprobe $MOD"
say "  # or keep the experiment but disable only the ABI steps:"
say "  sudo modprobe -r $MOD && sudo modprobe $MOD zxr_winfw=1 zxr_winfw_abi=0"
say "  # If the card is wedged (card_hung, no verbs), power-cycle it; a cold"
say "  # boot returns to the default ctefx.bin path. Remove any"
say "  # /etc/modprobe.d option that sets zxr_winfw=1."

say ""
say "---------------------------------------------"
say "checks: $((PASS + FAIL + SKIP))  PASS: $PASS  FAIL: $FAIL  SKIP: $SKIP"
if [ "$FAIL" -eq 0 ]; then
	say "verdict: PASS (no check failed)"
	exit 0
fi
say "verdict: FAIL"
exit 1
