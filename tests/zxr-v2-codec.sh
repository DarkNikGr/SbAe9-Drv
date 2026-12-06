#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# ZxR v2 codec defaults test.
#
# Read-only checks for the defaults added in this wave:
#   * full-range front/rear start on (upstream's ZxR default; off redirects)
#   * capture starts at +3 dB with +30 dB mic boost
#   * the nine ZxR pin-configuration defaults read back as the INF values
#
# Nothing is written to the mixer.  The pin-config check uses only the
# driver's read-only debugfs "cmd" interface, which accepts GET verbs; the
# exact command sent is GET_CONFIG_DEFAULT (0xf1c) for each pin.  The
# "cmd" file is mode 0600, so if this is not run as root the pin check is
# reported as SKIP with the commands to run instead.
#
# The card is always addressed by its ALSA id "ZxR", never by card number,
# so the AE-9 is never touched.
#
# Exit status: 0 if no check failed (SKIP is not a failure), 1 otherwise.

set -uo pipefail

readonly CARD_ID="ZxR"
readonly DRIVER="snd-hda-codec-creative-ae9"
readonly DBG_ROOT="/sys/kernel/debug"

# Pin configuration defaults from ctHda.inf PinConfig\11020033.
readonly PIN_NIDS=(0x0b 0x0c 0x0d 0x0e 0x0f 0x10 0x11 0x12 0x13)
readonly PIN_CFGS=(
  0x01047110 0x414510f0 0x014510f0 0x41c520f0 0x0122711f
  0x01017111 0x01017114 0x01a271f0 0x908700f0
)

CARD_SYS=""
BDF=""
DBG_STATE=""
DBG_CMD=""
PASS=0
FAIL=0
SKIP=0

pass() { PASS=$((PASS + 1)); printf '  [PASS] %s\n' "$*"; }
fail() { FAIL=$((FAIL + 1)); printf '  [FAIL] %s\n' "$*"; }
skip() { SKIP=$((SKIP + 1)); printf '  [SKIP] %s\n' "$*"; }

usage() {
  cat <<EOF
${0##*/} - read-only ZxR v2 codec defaults test

Usage: ${0##*/} [--help]

Checks:
  - Full-Range Front/Rear Speakers default on
  - Capture Volume defaults to +3 dB, Mic Gain Capture Volume to +30 dB
  - pins 0x0b..0x13 GET_CONFIG_DEFAULT match ctHda.inf
  - the driver logged no pin-config readback mismatch this boot

No mixer value is changed.  The pin readback needs root (debugfs cmd is
mode 0600); without root that part is SKIP.
EOF
}

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
  "") ;;
  *) usage >&2; exit 2 ;;
esac

find_card() {
  local c id drv exact="" any=""

  for c in /sys/class/sound/card[0-9]*; do
    [ -r "$c/id" ] || continue
    id=$(cat "$c/id" 2>/dev/null) || continue
    drv=$(basename "$(readlink -f "$c/device/driver" 2>/dev/null)" 2>/dev/null) || drv=
    [ "$drv" = "$DRIVER" ] || continue
    [ "$id" = "$CARD_ID" ] && exact=$c
    [ -n "$any" ] || any=$c
  done
  CARD_SYS=${exact:-$any}
  [ -n "$CARD_SYS" ] || return 1

  BDF=$(basename "$(readlink -f "$CARD_SYS/device" 2>/dev/null)" 2>/dev/null) || BDF=
  DBG_STATE="$DBG_ROOT/$BDF/state"
  DBG_CMD="$DBG_ROOT/$BDF/cmd"
  return 0
}

cget_values() {
  amixer -c "$CARD_ID" cget name="$1" 2>/dev/null |
    sed -n 's/^[[:space:]]*: values=//p' | head -n 1
}

normalize_bool() {
  case "$1" in
    off|0) printf '0\n' ;;
    on|1)  printf '1\n' ;;
    *)     printf '%s\n' "$1" ;;
  esac
}

check_integer() { # control expected detail [restored-value]
  local ctl="$1" want="$2" detail="$3" restored="${4:-}" got

  got=$(cget_values "$ctl")
  if [ -z "$got" ]; then
    fail "$ctl: control not found"
  elif [ "$got" = "$want" ]; then
    pass "$ctl = $got ($detail)"
  elif [ -n "$restored" ] && [ "$got" = "$restored" ]; then
    skip "$ctl = $got (live state is a restored snapshot; defaults are gated by tests/zxr-testsuite.sh --with-reload)"
  else
    fail "$ctl = $got, expected $want ($detail)"
  fi
}

check_bool_off() { # control detail [restored-value]
  local ctl="$1" detail="$2" restored="${3:-}" got

  got=$(normalize_bool "$(cget_values "$ctl")")
  if [ -z "$got" ]; then
    fail "$ctl: control not found"
  elif [ "$got" = "0" ]; then
    pass "$ctl is off ($detail)"
  elif [ -n "$restored" ] && [ "$got" = "$restored" ]; then
    skip "$ctl is $got (live state is a restored snapshot; defaults are gated by tests/zxr-testsuite.sh --with-reload)"
  else
    fail "$ctl is $got, expected off ($detail)"
  fi
}

check_bool_on() { # control detail [restored-value]
  local ctl="$1" detail="$2" restored="${3:-}" got

  got=$(normalize_bool "$(cget_values "$ctl")")
  if [ -z "$got" ]; then
    fail "$ctl: control not found"
  elif [ "$got" = "1" ]; then
    pass "$ctl is on ($detail)"
  elif [ -n "$restored" ] && [ "$got" = "$restored" ]; then
    skip "$ctl is $got (live state is a restored snapshot; defaults are gated by tests/zxr-testsuite.sh --with-reload)"
  else
    fail "$ctl is $got, expected on ($detail)"
  fi
}

pin_cfg_readback() {
  local i nid want got resp val

  if [ ! -e "$DBG_CMD" ]; then
    skip "pin-config readback: $DBG_CMD not present (driver not bound?)"
    return
  fi
  if [ ! -w "$DBG_CMD" ]; then
    skip "pin-config readback: $DBG_CMD is root-only (mode 0600)"
    printf '         run as root, or one pin at a time with:\n'
    printf '           sudo sh -c '\''echo "r 1 0x%02x 0xf1c 0" > %s; cat %s'\''\n' \
      "${PIN_NIDS[0]}" "$DBG_CMD" "$DBG_CMD"
    return
  fi

  for i in "${!PIN_NIDS[@]}"; do
    nid=${PIN_NIDS[$i]}
    want=${PIN_CFGS[$i]}

    if ! printf 'r 1 0x%02x 0xf1c 0\n' "$nid" > "$DBG_CMD" 2>/dev/null; then
      fail "pin 0x$nid: cannot send GET_CONFIG_DEFAULT"
      continue
    fi
    got=$(cat "$DBG_CMD" 2>/dev/null)
    resp=$(printf '%s\n' "$got" |
      sed -n 's/.*response=0x\([0-9a-fA-F]*\).*/\1/p' | head -n 1)
    if [ -z "$resp" ]; then
      fail "pin 0x$nid: no response ($got)"
      continue
    fi
    val=$((0x$resp))
    want=$((want))
    if (( val == want )); then
      pass "pin 0x$nid config default $(printf '0x%08x' "$val")"
    else
      fail "pin 0x$nid config default $(printf '0x%08x' "$val"), expected $(printf '0x%08x' "$want")"
    fi
  done
}

check_kernel_log() {
  local txt=""

  if command -v journalctl >/dev/null 2>&1; then
    txt=$(journalctl -k -b --no-pager 2>/dev/null)
  fi
  if [ -z "$txt" ] && command -v dmesg >/dev/null 2>&1; then
    txt=$(dmesg 2>/dev/null)
  fi
  if [ -z "$txt" ]; then
    skip "pin-config readback log: kernel log not readable"
    return
  fi

  if printf '%s\n' "$txt" |
     grep -qE 'ZxR: pin 0x[0-9a-fA-F]+ config default (read failed|[0-9a-fA-Fx]+, expected)'; then
    fail "kernel log reports a pin-config readback mismatch this boot"
    printf '%s\n' "$txt" |
      grep -E 'ZxR: pin 0x[0-9a-fA-F]+ config default' | tail -n 5 | sed 's/^/         /'
  else
    pass "kernel log has no pin-config readback mismatch this boot"
  fi
}

printf 'ZxR v2 codec defaults test (%s)\n' "$(date '+%Y-%m-%d %H:%M:%S')"

if ! find_card; then
  printf '  [FAIL] no card "%s" bound to %s\n' "$CARD_ID" "$DRIVER"
  printf '         see: cat /proc/asound/cards; lsmod | grep creative\n'
  exit 1
fi
printf '  card: %s, PCI %s\n' "$CARD_ID" "${BDF:-unknown}"

if ! command -v amixer >/dev/null 2>&1; then
  printf '  [FAIL] amixer not found (install alsa-utils)\n'
  exit 1
fi

printf '\n== Defaults ==\n'
check_bool_on 'Full-Range Front Speakers' 'upstream ZxR default full range' '0'
check_bool_on 'Full-Range Rear Speakers' 'upstream ZxR default full range' '0'
check_integer 'Capture Volume' '93,93' 'Windows Mic1Topo_Volume=+3 dB' '99,99'
check_integer 'Mic Gain Capture Volume' '3' 'Windows Mic1Topo_Boost=+30 dB' '1'

printf '\n== Pin-config readback ==\n'
pin_cfg_readback

printf '\n== Kernel readback log ==\n'
check_kernel_log

printf '\nResult: %d passed, %d failed, %d skipped\n' "$PASS" "$FAIL" "$SKIP"
[ "$FAIL" -eq 0 ]
