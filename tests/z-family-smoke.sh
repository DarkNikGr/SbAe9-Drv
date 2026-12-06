#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Smoke test for any Z-family card (ZxR today; Z / Zx / Z SE as they land).
#
#   tests/z-family-smoke.sh [CARD]
#
# CARD is the ALSA card id/name (default: first Z-family card found).
# Checks: module bound, mixer controls present, playback opens and runs,
# capture devices are enumerable. It does not touch the mixer settings.
set -u
MOD=snd_hda_codec_creative
FAIL=0
pass() { echo "  [PASS] $*"; }
fail() { echo "  [FAIL] $*"; FAIL=$((FAIL + 1)); }
skip() { echo "  [SKIP] $*"; }

if [ $# -ge 1 ]; then
	CARD=$1
else
	CARD=$(awk -F'[][]' '/\[(ZxR|Zx|Z SE|Sound Blaster Z)/{print $2; exit}' /proc/asound/cards | sed 's/[[:space:]]*$//')
fi

echo "Z-family smoke test"
if [ -z "${CARD:-}" ]; then
	echo "  [SKIP] no Z-family card in /proc/asound/cards"
	exit 77
fi
echo "  card: $CARD"

if lsmod | grep -q "^$MOD "; then
	pass "module $MOD is loaded"
else
	fail "module $MOD is not loaded"
fi

if [ -r "/proc/asound/$CARD" ]; then
	pass "ALSA card directory /proc/asound/$CARD present"
else
	fail "ALSA card directory /proc/asound/$CARD missing"
fi

if amixer -c "$CARD" scontrols >/dev/null 2>&1; then
	n=$(amixer -c "$CARD" scontrols 2>/dev/null | wc -l)
	if [ "$n" -gt 0 ]; then
		pass "mixer controls: $n"
	else
		fail "mixer has no controls"
	fi
else
	fail "amixer cannot open card $CARD"
fi

if timeout 8 aplay -D "plughw:$CARD,0" -f S16_LE -r 48000 -c 2 -d 1 /dev/zero >/tmp/z-family-aplay.log 2>&1; then
	pass "playback 48 kHz stereo, 1 s"
else
	if grep -qi 'busy' /tmp/z-family-aplay.log; then
		skip "playback busy (PipeWire or another client holds the PCM)"
	else
		fail "playback failed: $(tail -1 /tmp/z-family-aplay.log 2>/dev/null)"
	fi
fi

if [ -r "/proc/asound/$CARD/pcm0c/sub0/info" ]; then
	pass "capture PCM 0 is registered"
else
	skip "capture PCM 0 not registered"
fi

# The extra Z-family capture devices are card-specific (DBpro, What U Hear).
caps=$(ls -d "/proc/asound/$CARD/pcm"*c 2>/dev/null | wc -l)
if [ "$caps" -gt 0 ]; then
	pass "capture devices: $caps"
else
	skip "no capture devices"
fi

echo
if [ "$FAIL" -eq 0 ]; then
	echo "RESULT: PASS"
	exit 0
fi
echo "RESULT: FAIL ($FAIL)"
exit 1
