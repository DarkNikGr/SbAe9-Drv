#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# ZxR v2..v6 acceptance runner.
#
# One entry point for the wave-3..6 acceptance scripts.  It runs, in order:
#
#   1. bash -n / python ast syntax checks for every test script
#   2. the offline 6ch What U Hear -> S/PDIF AC-3/DTS encoder test
#   3. the v2 codec-defaults test (read-only)
#   4. the v3 6-channel What U Hear test
#   5. the v3 latency / period-range test
#   6. the v4 read-only headphone-jack test
#   7. the v4 Windows-panel controls test
#   8. the v4 Direct-exit renegotiation test
#   9. the main zxr-testsuite.sh suite
#  10. the v6 Mic EQ control test (optional; SKIP if the script is absent)
#  11. the v6 polarity / CenterEQ / PMR1 control test (optional; SKIP if absent)
#
# The two v6 steps are appended after the main suite so the existing ten
# rows (nine steps plus post-run safety) keep their numbers.  Each optional
# step SKIPs with a clear detail when its script has not merged yet.
#
# Every step records PASS / FAIL / SKIP plus a one-line summary.  A SKIP is
# not a failure: PCM busy, no headphones, no debugfs, no DBpro and a missing
# hardware rig must not make the whole run red.  Only an actual [FAIL] or a
# cleanup/safety failure returns exit status 1.
#
# This runner never reloads the module (no --with-reload) and never writes
# the udev restore rule.  If --release-pipewire is requested it stops the
# same user units as zxr-testsuite.sh, restores exactly those units at exit,
# and verifies that PipeWire/WirePlumber are active again.  It also checks
# that /usr/lib/udev/rules.d/90-alsa-restore.rules (and the /lib copy) are
# still in place and that no ".zxr-testsuite.saved" backup was left behind.
#
# The card is addressed only by its ALSA id "ZxR"; the AE-9 is never touched.
#
# Usage:
#   ./tests/zxr-acceptance.sh --read-only
#       safe mode: syntax, offline encode, read-only control checks, and the
#       main suite in --dry-run mode.  No PCM writes, no audio, no mixer
#       writes.
#   ./tests/zxr-acceptance.sh --with-hardware --release-pipewire --keep
#       full hardware acceptance; stops the desktop audio stack for the
#       duration and keeps every step log.
#   ./tests/zxr-acceptance.sh
#       full sequence without stopping PipeWire; PCM tests self-SKIP when a
#       PCM is busy.
#   ./tests/zxr-acceptance.sh --list
#       print the step plan and whether the optional v6 scripts are present.
#
# Options:
#   --read-only       no PCM/audio/mixer writes (safe anywhere)
#   --with-hardware   full sequence and declare a hardware rig
#                     (exports ZXR_LOOPBACK=all for rig-aware scripts)
#   --release-pipewire
#                     stop the active user audio units for the run and
#                     restore them at exit (also passed to the main suite)
#   --keep            keep the runner's per-step logs and the main suite's
#                     generated WAVs
#   --list            list every step and exit without running anything
#   -h, --help        show this help
#
# Optional SBC/AudioMon unit suites are added as one extra step only when
# ZXR_SBC_DIR and/or ZXR_AUDIOMON_DIR points at a checkout with tests/.
#
# Exit status: 0 when no step FAILed (SKIPs are ignored), 1 otherwise.

set -uo pipefail

readonly PROG=${0##*/}
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd) || exit 2

READ_ONLY=0
WITH_HARDWARE=0
RELEASE_PW=0
KEEP=0
LIST=0
HAVE_CARD=0
FAILED=0

# The same units, in the same order, that zxr-testsuite.sh uses.
readonly PW_UNITS=(
  pulseaudio.socket pulseaudio.service
  pipewire-pulse.socket pipewire-pulse.service
  wireplumber.service pipewire.socket pipewire.service
)
readonly UDEV_CANDIDATES=(
  /usr/lib/udev/rules.d/90-alsa-restore.rules
  /lib/udev/rules.d/90-alsa-restore.rules
)

declare -a PW_BASELINE=()
declare -a PW_STOPPED=()
declare -a UDEV_BASELINE=()
PW_RELEASED=0

declare -a S_NAME=() S_STATUS=() S_PASS=() S_FAIL=() S_SKIP=() S_DETAIL=()
STEP_NO=0
LOG_DIR=
SUMMARY_DONE=0
INITIALIZED=0

# ---------------------------------------------------------------------------
# UI and small helpers
# ---------------------------------------------------------------------------
if [ -t 1 ]; then
  C_RED=$'\033[0;31m'
  C_GREEN=$'\033[0;32m'
  C_YELLOW=$'\033[0;33m'
  C_BOLD=$'\033[1m'
  C_RESET=$'\033[0m'
else
  C_RED= C_GREEN= C_YELLOW= C_BOLD= C_RESET=
fi

say()  { printf '%s\n' "$*"; }
sec()  { printf '\n%s== %s ==%s\n' "$C_BOLD" "$*" "$C_RESET"; }
note() { printf '  %snote%s: %s\n' "$C_YELLOW" "$C_RESET" "$*"; }
warn() { printf '  %swarning%s: %s\n' "$C_YELLOW" "$C_RESET" "$*"; }
err()  { printf '  %serror%s: %s\n' "$C_RED" "$C_RESET" "$*" >&2; }
have() { command -v "$1" >/dev/null 2>&1; }

usage() {
  sed -n '2,/^set -uo pipefail$/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'
  exit "${1:-0}"
}

contains() { # needle list...
  local needle=$1 x
  shift
  for x in "$@"; do
    [ "$x" = "$needle" ] && return 0
  done
  return 1
}

count_mark() { # log mark
  local n
  n=$(grep -cF "[$2]" "$1" 2>/dev/null) || true
  printf '%s\n' "${n:-0}"
}

add_row() { # name status pass fail skip detail
  S_NAME+=("$1")
  S_STATUS+=("$2")
  S_PASS+=("$3")
  S_FAIL+=("$4")
  S_SKIP+=("$5")
  S_DETAIL+=("${6:-}")
}

slug() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' |
    tr -cs 'a-z0-9' '_' | sed 's/^_//; s/_$//'
}

# ---------------------------------------------------------------------------
# PipeWire / udev safety
# ---------------------------------------------------------------------------
is_active() { # unit
  systemctl --user is-active --quiet "$1" >/dev/null 2>&1
}

snapshot_pipewire() {
  local u
  have systemctl || return 0
  for u in "${PW_UNITS[@]}"; do
    if is_active "$u"; then
      PW_BASELINE+=("$u")
    fi
  done
}

release_pipewire() {
  local u stopped=0

  have systemctl || return 1
  PW_STOPPED=()
  for u in "${PW_UNITS[@]}"; do
    is_active "$u" || continue
    systemctl --user stop "$u" >/dev/null 2>&1 || true
    if ! is_active "$u"; then
      PW_STOPPED+=("$u")
      stopped=1
    fi
  done
  if [ "$stopped" -eq 0 ]; then
    return 1
  fi
  PW_RELEASED=1
  sleep 1
  return 0
}

restore_pipewire() {
  local i u

  [ ${#PW_STOPPED[@]} -eq 0 ] && { PW_RELEASED=0; return 0; }
  for (( i=${#PW_STOPPED[@]}-1; i>=0; i-- )); do
    u="${PW_STOPPED[$i]}"
    systemctl --user start "$u" >/dev/null 2>&1 || true
  done
  sleep 1
  PW_RELEASED=0
  PW_STOPPED=()
  return 0
}

# Restore a stale udev restore rule if an earlier interrupted run left the
# original moved aside.  Returns nonzero only when the rule is still gone.
verify_udev() {
  local c t saved rc=0

  for c in "${UDEV_CANDIDATES[@]}"; do
    t=$(readlink -f "$c" 2>/dev/null) || t=$c
    [ -n "$t" ] || t=$c
    saved="${t}.zxr-testsuite.saved"
    if [ -e "$saved" ] && [ ! -e "$t" ]; then
      warn "udev rule $t is missing; restoring it from $saved"
      if sudo -n mv -- "$saved" "$t" >/dev/null 2>&1; then
        sudo -n udevadm control --reload >/dev/null 2>&1 || true
        note "restored $t"
      else
        err "could not restore $t from $saved (run: sudo mv '$saved' '$t')"
        rc=1
      fi
    elif [ -e "$saved" ]; then
      warn "stale udev backup remains: $saved (original is in place)"
    fi
  done

  for t in "${UDEV_BASELINE[@]}"; do
    if [ ! -e "$t" ]; then
      err "udev restore rule disappeared: $t"
      rc=1
    fi
  done
  return "$rc"
}

# Verify that the run did not leave the audio stack down.  In --release-pipewire
# mode the stopped units are expected to be down during the run; everything
# else in the baseline must stay active.
safety_check() {
  local u issues=0

  if [ ${#PW_BASELINE[@]} -gt 0 ] && have systemctl; then
    for u in "${PW_BASELINE[@]}"; do
      if is_active "$u"; then
        continue
      fi
      if [ "$PW_RELEASED" -eq 1 ] && contains "$u" ${PW_STOPPED[@]+"${PW_STOPPED[@]}"}; then
        continue
      fi
      warn "user audio unit $u is not active; restarting it"
      systemctl --user start "$u" >/dev/null 2>&1 || true
      if ! is_active "$u"; then
        err "could not restart $u"
        issues=$((issues + 1))
      fi
    done
  fi

  if ! verify_udev; then
    issues=$((issues + 1))
  fi
  [ "$issues" -eq 0 ]
}

snapshot_udev() {
  local c t seen
  for c in "${UDEV_CANDIDATES[@]}"; do
    [ -e "$c" ] || continue
    t=$(readlink -f "$c" 2>/dev/null) || t=$c
    [ -n "$t" ] || t=$c
    contains "$t" ${UDEV_BASELINE[@]+"${UDEV_BASELINE[@]}"} && continue
    UDEV_BASELINE+=("$t")
  done
}

card_present() {
  [ -r /proc/asound/cards ] || return 1
  grep -qE '^[[:space:]]*[0-9]+[[:space:]]*\[ZxR[[:space:]]*\]' \
    /proc/asound/cards 2>/dev/null
}

# ---------------------------------------------------------------------------
# Step execution
# ---------------------------------------------------------------------------
skip_step() { # name reason
  STEP_NO=$((STEP_NO + 1))
  add_row "$1" SKIP 0 0 0 "$2"
  printf '\n%s==> [%02d] %s%s\n' "$C_BOLD" "$STEP_NO" "$1" "$C_RESET"
  printf '  [SKIP] %s\n' "$2"
}

run_step() { # name command [args...]
  local name=$1
  shift
  STEP_NO=$((STEP_NO + 1))

  local log
  log=$(printf '%s/%02d-%s.log' "$LOG_DIR" "$STEP_NO" "$(slug "$name")")
  printf '\n%s==> [%02d] %s%s\n' "$C_BOLD" "$STEP_NO" "$name" "$C_RESET"
  printf '  command:'
  printf ' %q' "$@"
  printf '\n  log: %s\n\n' "$log"

  "$@" 2>&1 | tee "$log"
  local rc=${PIPESTATUS[0]}
  local pass fail skip status detail

  pass=$(count_mark "$log" PASS)
  fail=$(count_mark "$log" FAIL)
  skip=$(count_mark "$log" SKIP)

  if [ "$rc" -ne 0 ] || [ "$fail" -gt 0 ]; then
    status=FAIL
    FAILED=1
  elif [ "$pass" -eq 0 ]; then
    # Everything was skipped (or the script produced no checks at all).
    status=SKIP
  else
    status=PASS
  fi

  detail="rc=$rc; $pass pass, $fail fail, $skip skip"
  add_row "$name" "$status" "$pass" "$fail" "$skip" "$detail"
  printf '\n  %s[%s]%s %s (%s)\n' \
    "$(status_color "$status")" "$status" "$C_RESET" "$name" "$detail"

  safety_check || { FAILED=1; err "post-step safety check failed"; }
  return 0
}

status_color() {
  case "$1" in
    PASS) printf '%s' "$C_GREEN" ;;
    FAIL) printf '%s' "$C_RED" ;;
    SKIP) printf '%s' "$C_YELLOW" ;;
    *)    printf '%s' '' ;;
  esac
}

# ---------------------------------------------------------------------------
# Individual steps
# ---------------------------------------------------------------------------
syntax_body() {
  local f out n=0

  shopt -s nullglob
  for f in "$SCRIPT_DIR"/*.sh; do
    n=$((n + 1))
    if out=$(bash -n "$f" 2>&1); then
      printf '  [PASS] bash -n %s\n' "${f##*/}"
    else
      printf '  [FAIL] bash -n %s\n' "${f##*/}"
      printf '%s\n' "$out" | sed 's/^/         /'
    fi
  done

  if have python3; then
    for f in "$SCRIPT_DIR"/*.py; do
      n=$((n + 1))
      if out=$(python3 -c \
          'import ast,sys; ast.parse(open(sys.argv[1], encoding="utf-8").read(), sys.argv[1])' \
          "$f" 2>&1); then
        printf '  [PASS] python syntax %s\n' "${f##*/}"
      else
        printf '  [FAIL] python syntax %s\n' "${f##*/}"
        printf '%s\n' "$out" | sed 's/^/         /'
      fi
    done
  else
    for f in "$SCRIPT_DIR"/*.py; do
      printf '  [SKIP] python3 missing: %s\n' "${f##*/}"
    done
  fi
  shopt -u nullglob

  printf '  checked %d script(s)\n' "$n"
}

run_ddl() {
  local -a args=()
  [ "$KEEP" -eq 1 ] && args+=(--keep)
  python3 "$SCRIPT_DIR/zxr-ddl-encode.py" ${args[@]+"${args[@]}"}
}

run_main_suite() {
  local -a args=()
  if [ "$READ_ONLY" -eq 1 ]; then
    args+=(--dry-run)
  elif [ "$RELEASE_PW" -eq 1 ]; then
    args+=(--release-pipewire)
  fi
  [ "$KEEP" -eq 1 ] && args+=(--keep)
  bash "$SCRIPT_DIR/zxr-testsuite.sh" ${args[@]+"${args[@]}"}
}

run_direct_exit() {
  if [ "$READ_ONLY" -eq 1 ]; then
    bash "$SCRIPT_DIR/zxr-v4-direct-exit.sh" --read-only
  else
    bash "$SCRIPT_DIR/zxr-v4-direct-exit.sh"
  fi
}

# Optional wave-6 steps.  The scripts are owned by v6-miceq and v6-pol; this
# runner only knows how to invoke them.  Until those branches merge, the
# step is a deliberate SKIP with the merge hint, never a failure.
run_v6_step() { # name script missing_detail
  local name=$1 script=$2 missing=$3

  if [ ! -f "$script" ]; then
    skip_step "$name" "$missing"
  elif [ "$HAVE_CARD" -eq 0 ]; then
    skip_step "$name" 'card ZxR is not present'
  elif [ "$READ_ONLY" -eq 1 ]; then
    skip_step "$name" 'read-only mode (the wave-6 test writes mixer values)'
  else
    run_step "$name" bash "$script"
  fi
}

run_v6_steps() {
  run_v6_step 'Mic EQ (v6)' "$SCRIPT_DIR/zxr-v6-miceq.sh" \
    'tests/zxr-v6-miceq.sh not present (merge v6-miceq first)'
  run_v6_step 'polarity/centre (v6)' "$SCRIPT_DIR/zxr-v6-pol.sh" \
    'tests/zxr-v6-pol.sh not present (merge v6-pol first)'
}

# The SBC and AudioMon projects live in their own repositories.  They are
# opt-in: one extra step is appended only when a checkout is named in the
# environment, so the driver run stays self-contained otherwise.
run_unittest_suite() { # label directory
  local label=$1 dir=$2 out rc ran

  if [ ! -d "$dir/tests" ]; then
    printf '  [SKIP] %s suite (%s/tests is not present)\n' "$label" "$dir"
    return 0
  fi
  if ! have python3; then
    printf '  [SKIP] %s suite (python3 is not installed)\n' "$label"
    return 0
  fi

  out=$(cd "$dir" && python3 -m unittest discover -s tests 2>&1)
  rc=$?
  printf '%s\n' "$out" | tail -n 6
  ran=$(printf '%s\n' "$out" |
    sed -n 's/^Ran \([0-9][0-9]*\) tests\{0,1\} in .*/\1/p' | tail -n 1)

  if [ "$rc" -ne 0 ]; then
    printf '  [FAIL] %s suite (%s tests)\n' "$label" "${ran:-?}"
    return 1
  fi
  case "$ran" in
    ''|0)
      printf '  [SKIP] %s suite (no tests discovered)\n' "$label"
      ;;
    *)
      printf '  [PASS] %s suite (%s tests)\n' "$label" "$ran"
      ;;
  esac
  return 0
}

run_external_suites() {
  local rc=0

  if [ -n "${ZXR_SBC_DIR:-}" ]; then
    run_unittest_suite SBC "$ZXR_SBC_DIR" || rc=1
  fi
  if [ -n "${ZXR_AUDIOMON_DIR:-}" ]; then
    run_unittest_suite AudioMon "$ZXR_AUDIOMON_DIR" || rc=1
  fi
  return "$rc"
}

maybe_run_external_suites() {
  if [ -n "${ZXR_SBC_DIR:-}" ] || [ -n "${ZXR_AUDIOMON_DIR:-}" ]; then
    run_step 'SBC/AudioMon suites' run_external_suites
  fi
}

# --list: print the fixed plan without creating logs or touching the card.
list_steps() {
  local miceq=absent pol=absent

  [ -f "$SCRIPT_DIR/zxr-v6-miceq.sh" ] && miceq=present
  [ -f "$SCRIPT_DIR/zxr-v6-pol.sh" ] && pol=present

  printf '%s\n' '============================================================'
  printf ' Sound Blaster ZxR acceptance step plan\n'
  printf '%s\n\n' '============================================================'
  printf '  %-3s %-30s %s\n' '#' 'STEP' 'SCRIPT / NOTE'
  printf '  %-3s %-30s %s\n' '---' '------------------------------' \
    '----------------------------------------'
  printf '  %-3s %-30s %s\n' '1' 'syntax checks' \
    'bash -n tests/*.sh; ast.parse tests/*.py'
  printf '  %-3s %-30s %s\n' '2' 'DDL offline encode' \
    'zxr-ddl-encode.py (needs python3)'
  printf '  %-3s %-30s %s\n' '3' 'codec defaults' \
    'zxr-v2-codec.sh (card ZxR)'
  printf '  %-3s %-30s %s\n' '4' 'WUH 6ch' \
    'zxr-v3-wuh.sh (card; SKIP in --read-only)'
  printf '  %-3s %-30s %s\n' '5' 'latency/periods' \
    'zxr-v3-latency.sh (card; SKIP in --read-only)'
  printf '  %-3s %-30s %s\n' '6' 'jack presence' \
    'zxr-v4-jack.sh (card; read-only reads)'
  printf '  %-3s %-30s %s\n' '7' 'panel controls' \
    'zxr-v4-controls.sh (card; SKIP in --read-only)'
  printf '  %-3s %-30s %s\n' '8' 'Direct exit' \
    'zxr-v4-direct-exit.sh (card; --read-only in safe mode)'
  printf '  %-3s %-30s %s\n' '9' 'main suite' \
    'zxr-testsuite.sh (--dry-run in safe mode)'
  printf '  %-3s %-30s %s\n' '10' 'Mic EQ (v6)' \
    "zxr-v6-miceq.sh ($miceq; card; SKIP in --read-only)"
  printf '  %-3s %-30s %s\n' '11' 'polarity/centre (v6)' \
    "zxr-v6-pol.sh ($pol; card; SKIP in --read-only)"
  if [ -n "${ZXR_SBC_DIR:-}" ] || [ -n "${ZXR_AUDIOMON_DIR:-}" ]; then
    printf '  %-3s %-30s %s\n' '12' 'SBC/AudioMon suites' \
      'enabled by ZXR_SBC_DIR / ZXR_AUDIOMON_DIR'
  else
    printf '  %-3s %-30s %s\n' '--' 'SBC/AudioMon suites' \
      'not configured (set ZXR_SBC_DIR / ZXR_AUDIOMON_DIR)'
  fi
  printf '  %-3s %-30s %s\n' 'end' 'post-run safety' \
    'PipeWire/WirePlumber units + udev restore rule'
  printf '\n  Missing optional scripts are recorded as SKIP, never FAIL.\n'
  printf '  Merge wave-6 scripts in order: v6-miceq, v6-pol, then v6-tests.\n'
}

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
print_summary() {
  local i pass=0 fail=0 skip=0 tpass=0 tfail=0 tskip=0

  [ "$SUMMARY_DONE" -eq 1 ] && return 0
  SUMMARY_DONE=1

  sec "Acceptance summary"
  printf '  %-6s %-30s %5s %5s %5s  %s\n' \
    'STATUS' 'STEP' 'PASS' 'FAIL' 'SKIP' 'DETAIL'
  printf '  %-6s %-30s %5s %5s %5s  %s\n' \
    '------' '------------------------------' '-----' '-----' '-----' '------'

  for i in "${!S_NAME[@]}"; do
    case "${S_STATUS[$i]}" in
      PASS) pass=$((pass + 1)) ;;
      FAIL) fail=$((fail + 1)) ;;
      SKIP) skip=$((skip + 1)) ;;
    esac
    tpass=$((tpass + S_PASS[i]))
    tfail=$((tfail + S_FAIL[i]))
    tskip=$((tskip + S_SKIP[i]))
    printf '  %s%-6s%s %-30s %5d %5d %5d  %s\n' \
      "$(status_color "${S_STATUS[$i]}")" "${S_STATUS[$i]}" "$C_RESET" \
      "${S_NAME[$i]}" "${S_PASS[$i]}" "${S_FAIL[$i]}" "${S_SKIP[$i]}" \
      "${S_DETAIL[$i]}"
  done

  printf '\n  Steps:  %d PASS, %d FAIL, %d SKIP  (%d steps)\n' \
    "$pass" "$fail" "$skip" "${#S_NAME[@]}"
  printf '  Checks: %d PASS, %d FAIL, %d SKIP\n' \
    "$tpass" "$tfail" "$tskip"

  if [ "$fail" -gt 0 ] || [ "$tfail" -gt 0 ] || [ "$FAILED" -ne 0 ]; then
    printf '  %sRESULT: FAIL%s (exit 1)\n' "$C_RED" "$C_RESET"
  else
    printf '  %sRESULT: PASS%s (SKIP is not a failure)\n' \
      "$C_GREEN" "$C_RESET"
  fi
}

# ---------------------------------------------------------------------------
# Cleanup / final safety
# ---------------------------------------------------------------------------
finish() {
  local rc=$?
  trap - EXIT INT TERM

  # --help / bad arguments exit before the run starts; do not print a
  # summary or run cleanup checks in that case.
  if [ "$INITIALIZED" -ne 1 ]; then
    exit "$rc"
  fi

  sec "Final safety"
  restore_pipewire
  if safety_check; then
    add_row 'post-run safety' PASS 0 0 0 \
      'PipeWire/WirePlumber units active; udev restore rule in place'
  else
    add_row 'post-run safety' FAIL 0 0 0 \
      'PipeWire or the udev restore rule needs attention'
    FAILED=1
  fi

  print_summary

  if [ "$KEEP" -eq 1 ] || [ "$FAILED" -ne 0 ]; then
    printf '\n  Logs kept in: %s\n' "$LOG_DIR"
  elif [ -n "$LOG_DIR" ] && [ -d "$LOG_DIR" ]; then
    rm -rf -- "$LOG_DIR"
  fi

  if [ "$FAILED" -ne 0 ]; then
    exit 1
  fi
  exit "$rc"
}

trap finish EXIT
trap 'exit 130' INT TERM

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
main() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --read-only)      READ_ONLY=1 ;;
      --with-hardware)  WITH_HARDWARE=1 ;;
      --release-pipewire) RELEASE_PW=1 ;;
      --keep)           KEEP=1 ;;
      --list)           LIST=1 ;;
      -h|--help)        usage 0 ;;
      *) printf '%s: unknown option: %s (see --help)\n' "$PROG" "$1" >&2
         exit 2 ;;
    esac
    shift
  done

  if [ "$READ_ONLY" -eq 1 ] && [ "$WITH_HARDWARE" -eq 1 ]; then
    printf '%s: --read-only and --with-hardware are mutually exclusive\n' \
      "$PROG" >&2
    exit 2
  fi
  if [ "$READ_ONLY" -eq 1 ] && [ "$RELEASE_PW" -eq 1 ]; then
    printf '%s: --release-pipewire cannot be combined with --read-only\n' \
      "$PROG" >&2
    exit 2
  fi
  if [ "$WITH_HARDWARE" -eq 1 ]; then
    export ZXR_LOOPBACK="${ZXR_LOOPBACK:-all}"
  fi

  if [ "$LIST" -eq 1 ]; then
    list_steps
    exit 0
  fi

  LOG_DIR=$(mktemp -d "${TMPDIR:-/tmp}/zxr-acceptance.XXXXXX") || {
    printf '%s: cannot create a temporary directory\n' "$PROG" >&2
    exit 2
  }
  INITIALIZED=1

  snapshot_pipewire
  snapshot_udev

  card_present && HAVE_CARD=1

  printf '%s\n' '============================================================'
  printf ' Sound Blaster ZxR acceptance runner (%s)\n' "$PROG"
  printf ' date: %s\n' "$(date -Is 2>/dev/null || date)"
  if [ "$READ_ONLY" -eq 1 ]; then
    printf ' mode: read-only (no PCM writes, no audio, no mixer writes)\n'
  elif [ "$WITH_HARDWARE" -eq 1 ]; then
    printf ' mode: full + hardware rig (ZXR_LOOPBACK=all)\n'
  else
    printf ' mode: full (hardware steps self-SKIP when unavailable)\n'
  fi
  printf ' card ZxR: %s\n' "$([ "$HAVE_CARD" -eq 1 ] && echo present || echo absent)"
  printf ' release PipeWire: %s\n' "$([ "$RELEASE_PW" -eq 1 ] && echo yes || echo no)"
  printf ' keep logs: %s\n' "$([ "$KEEP" -eq 1 ] && echo yes || echo no)"
  printf ' logs: %s\n' "$LOG_DIR"
  printf '%s\n' '============================================================'

  if [ "$RELEASE_PW" -eq 1 ]; then
    printf '\n%sWARNING%s: --release-pipewire stops the desktop audio stack\n' \
      "$C_YELLOW" "$C_RESET"
    printf 'for the duration of the hardware steps; it is restored at exit.\n'
  fi
  [ "$HAVE_CARD" -eq 0 ] && \
    note "card ZxR is absent; hardware-dependent steps will be SKIPped"

  # 1. syntax
  run_step 'syntax checks' syntax_body

  # 2. offline encoder
  if have python3; then
    run_step 'DDL offline encode' run_ddl
  else
    skip_step 'DDL offline encode' 'python3 is not installed'
  fi

  if [ "$HAVE_CARD" -eq 0 ]; then
    skip_step 'codec defaults' 'card ZxR is not present'
    skip_step 'WUH 6ch' 'card ZxR is not present'
    skip_step 'latency/periods' 'card ZxR is not present'
    skip_step 'jack presence' 'card ZxR is not present'
    skip_step 'panel controls' 'card ZxR is not present'
    skip_step 'Direct exit' 'card ZxR is not present'
    run_step 'main suite' run_main_suite
    run_v6_steps
    maybe_run_external_suites
    return 0
  fi

  # 3. read-only codec defaults
  run_step 'codec defaults' bash "$SCRIPT_DIR/zxr-v2-codec.sh"

  # 4. What U Hear
  if [ "$READ_ONLY" -eq 1 ]; then
    skip_step 'WUH 6ch' 'read-only mode (no PCM capture)'
  else
    if [ "$RELEASE_PW" -eq 1 ] && [ "$PW_RELEASED" -eq 0 ]; then
      if release_pipewire; then
        note "released: ${PW_STOPPED[*]}"
      else
        warn "no active user audio unit could be stopped; PCM tests may SKIP"
      fi
    fi
    run_step 'WUH 6ch' bash "$SCRIPT_DIR/zxr-v3-wuh.sh"
  fi

  # 5. latency / period range
  if [ "$READ_ONLY" -eq 1 ]; then
    skip_step 'latency/periods' 'read-only mode (no PCM open/playback)'
  else
    run_step 'latency/periods' bash "$SCRIPT_DIR/zxr-v3-latency.sh"
  fi

  # 6. jack presence (read-only)
  run_step 'jack presence' bash "$SCRIPT_DIR/zxr-v4-jack.sh"

  # 7. panel controls (mixer writes, restored by the script)
  if [ "$READ_ONLY" -eq 1 ]; then
    skip_step 'panel controls' 'read-only mode (the controls test writes mixer values)'
  else
    run_step 'panel controls' bash "$SCRIPT_DIR/zxr-v4-controls.sh"
  fi

  # 8. Direct exit
  run_step 'Direct exit' run_direct_exit

  # 9. main suite
  run_step 'main suite' run_main_suite

  # 10/11. optional wave-6 controls (appended so the existing step numbers
  # stay stable).  They SKIP until v6-miceq and v6-pol merge their scripts.
  run_v6_steps

  # Optional SBC/AudioMon unit suites, only when their checkout is named.
  maybe_run_external_suites

  return 0
}

main "$@"
