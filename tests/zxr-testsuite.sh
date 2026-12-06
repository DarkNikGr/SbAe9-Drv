#!/usr/bin/env bash
# =============================================================================
#  zxr-testsuite.sh - self-contained test suite for the Sound Blaster ZxR
#                    (out-of-tree driver snd-hda-codec-creative)
#
#  What it does
#    1. Preflight: locates the card by id ("ZxR") and verifies that the PCI
#       driver really is snd-hda-codec-creative.  Lists /proc/asound/cards.
#    2. Generates its own 2 s test WAVs with python3 (44.1/48/88.2/96/192 kHz,
#       S16_LE and S32_LE, stereo, low amplitude) in a temp directory.
#    3. Playback: dev0 at every generated rate/format, dev1 (Direct Stereo)
#       at 44.1/48/96/192 kHz.  A 2 s file that returns in < 1.5 s means the
#       DMA is not really running -> FAIL.
#    4. Direct clock switch: Output Select = Direct Stereo, then dev0 at
#       96 -> 192 -> 96 kHz.  Each 2 s WAV must return in about 2 s with no
#       aplay error (the old GPIO reset pulse made this fail).  Output Select
#       is restored afterwards.
#    5. Mixer: reads every control, checks the expected ZxR controls, toggles
#       SBX / EQ / EQ presets / Output Select / ACM 600 Ohm Gain, all six
#       Speaker Level and Speaker Distance controls, Speaker Config, Bass
#       Redirect + Crossover, Full-Range, Line In Mute, Scout Mode and Mic
#       Monitor, and restores every value it changes.  It also asserts that
#       the inert "Line In Capture Volume" is gone.
#    6. Capture: 1 s at 48 kHz from dev0 (mic) and dev2 (What U Hear) to
#       /dev/null.  A capture that cannot start is SKIP, not FAIL; a silent
#       signal is not a failure.
#    7. Line-in self-loop: play a tone on dev0 into the DBpro RCA input and
#       capture dev6 while toggling Line In Mute.  A missing self-loop is
#       SKIP, not FAIL.
#    8. Optical: dev4 at 48 kHz if present.  A PCM that cannot start is SKIP
#       (the error is printed).
#    9. Safety: only ever addresses the card by its ALSA id "ZxR", never by
#       card number, so the AE-9 (card "AE9") is never touched.  Master is
#       never set above 30% and is restored (capped at 30%) on exit.
#
#  Usage
#      ./zxr-testsuite.sh              full run
#      ./zxr-testsuite.sh --dry-run    preflight + WAV generation only
#      ./zxr-testsuite.sh --keep       keep the generated WAVs
#      ./zxr-testsuite.sh --verbose    echo the audio tools' output
#      ./zxr-testsuite.sh --control-only
#                                      skip every PCM test, run the read-only
#                                      control/debugfs contract only
#      ./zxr-testsuite.sh --release-pipewire
#                                      stop the user audio stack (PipeWire/
#                                      WirePlumber/PulseAudio) for the audio
#                                      tests, restart it afterwards
#      ./zxr-testsuite.sh --with-reload
#                                      reload the module to test fresh defaults
#                                      (needs --release-pipewire and sudo -n)
#      ./zxr-testsuite.sh --strict-parity
#                                      turn a missing wave-2/Windows-parity
#                                      expectation into FAIL instead of SKIP
#
#  Exit status: 0 if no test FAILed (SKIPs are not failures), 1 otherwise.
#
#  Only the audio tests need the PCM devices.  When another process
#  (normally PipeWire) holds a PCM, the audio tests SKIP with the owner PID
#  and a hint instead of failing.  --release-pipewire turns those SKIPs into
#  real runs.  Control tests run either way.
#
#  The read-only debugfs assertions and the fresh-default reload need
#  passwordless sudo; they SKIP without it.  No sudo is required otherwise.
#  The user must be able to open the ZxR control/PCM devices (normally
#  membership in the "audio" group).
# =============================================================================

set -uo pipefail

# ---------------------------------------------------------------------------
# Fixed configuration
# ---------------------------------------------------------------------------
readonly SCRIPT_NAME="${0##*/}"
# Hard-coded on purpose: the suite must never be pointed at the AE-9.
readonly CARD_ID="ZxR"
readonly EXPECTED_DRIVER="snd-hda-codec-creative"
readonly EXPECTED_MODULE="snd_hda_codec_creative"

# Master is 0..90 in 1 dB steps; index 27 is 30 %, index 54 is -36 dB.
readonly MASTER_MAX_INDEX=27       # 30 %
readonly MASTER_SAFE_INDEX=18      # 20 % == -72 dB
readonly MASTER_MIN_DB=-36

readonly PLAY_RATES=(44100 48000 88200 96000 192000)
readonly PLAY_FORMATS=(S16_LE S32_LE)
readonly DIRECT_RATES=(44100 48000 96000 192000)
readonly DIRECT_CLOCK_RATES=(96000 192000 96000)

readonly LINE_IN_PCM=6          # ZxR DBpro RCA line-in (48 kHz S32_LE)
readonly LINE_IN_MUTE_CTL='Rear RCA In Mute'
readonly LINE_IN_MUTE_FULL='Rear RCA In Mute Switch'

readonly EXPECTED_CONTROLS=(
  'Master'
  'Speaker Config'
  'Speaker Level Front L'
  'Speaker Level Front R'
  'Speaker Level Center'
  'Speaker Level Sub'
  'Speaker Level Rear L'
  'Speaker Level Rear R'
  'Speaker Distance Front L'
  'Speaker Distance Front R'
  'Speaker Distance Center'
  'Speaker Distance Sub'
  'Speaker Distance Rear L'
  'Speaker Distance Rear R'
  'Bass Redirect'
  'Bass Redirect Crossover'
  'Full-Range Front Speakers'
  'Full-Range Rear Speakers'
  'Rear RCA In Mute'
  'Output Select'
  'Direct Output'
  'SBX'
  'EQ'
  'EQ Preset'
  'FX Surround'
  'FX Crystalizer'
  'FX Bass'
  'FX Dialog Plus'
  'FX Smart Volume'
  'ACM 600 Ohm Gain'
  'Enable InFX'
  'Noise Reduction'
  'Mic Smart Volume'
  'Voice Focus'
  'Voice Morphing'
  'Scout Mode'
  'Mic Monitor'
  'Capture'
  'Mic Gain'
)

readonly EQ_BANDS=(
  'EQ 31Hz' 'EQ 62Hz' 'EQ 125Hz' 'EQ 250Hz' 'EQ 500Hz'
  'EQ 1kHz' 'EQ 2kHz' 'EQ 4kHz' 'EQ 8kHz' 'EQ 16kHz'
  'EQ Pre-gain'
)

# ---------------------------------------------------------------------------
# Globals
# ---------------------------------------------------------------------------
DRY_RUN=0
KEEP_TEMP=0
VERBOSE=0
RELEASE_PW=0
CONTROL_ONLY=0
WITH_RELOAD=0
STRICT_PARITY=0

CARD_NUM=""
CARD_SHORT=""
CARD_DESC=""
CARD_OK=0
HAVE_WAVS=0
HAVE_EXTRA_WAVS=0
TEMP_DIR=""

PLAY_RC=0
PLAY_MS=0
PLAY_LOG=""

# PCM gate state.  AUDIO_OK is only meaningful after audio_gate(); the
# control tests do not depend on it.
AUDIO_OK=0
AUDIO_BUSY_REASON=""
AUDIO_SKIP_WHY=""
SUDO_OK=-1
DBG_DIR=""
PW_STOPPED=0
declare -a PW_STOPPED_UNITS=()
# The reload window must also silence the udev restore rule; the path is
# resolved at run time and remembered so cleanup can put the exact file back.
UDEV_RULE_ORIG=""
UDEV_RULE_SAVED=""
UDEV_RULE_MOVED=0
UDEV_RULE_ERROR=""

declare -a R_NAME=() R_STATUS=() R_DETAIL=()
declare -a SAVED_ORDER=()
declare -A SAVED_VALS=()
declare -a READ_CONTROLS=()

# ---------------------------------------------------------------------------
# Small UI helpers
# ---------------------------------------------------------------------------
if [ -t 1 ]; then
  C_RED=$'\033[0;31m'
  C_GREEN=$'\033[0;32m'
  C_YELLOW=$'\033[0;33m'
  C_BOLD=$'\033[1m'
  C_DIM=$'\033[2m'
  C_RESET=$'\033[0m'
else
  C_RED="" C_GREEN="" C_YELLOW="" C_BOLD="" C_DIM="" C_RESET=""
fi

section() {
  printf '\n%s== %s ==%s\n' "$C_BOLD" "$1" "$C_RESET"
}

# record NAME STATUS [DETAIL]
record() {
  local name="$1" status="$2" detail="${3:-}"
  local color=""
  detail="${detail//$'\n'/ }"
  case "$status" in
    PASS) color="$C_GREEN" ;;
    FAIL) color="$C_RED" ;;
    SKIP) color="$C_YELLOW" ;;
    *)    color="" ;;
  esac
  R_NAME+=("$name")
  R_STATUS+=("$status")
  R_DETAIL+=("$detail")
  printf '  %s[%s]%s %s' "$color" "$status" "$C_RESET" "$name"
  if [ -n "$detail" ]; then
    printf ' %s(%s)%s' "$C_DIM" "$detail" "$C_RESET"
  fi
  printf '\n'
}

log_tail() {
  local f="$1"
  if [ -r "$f" ]; then
    tail -n 1 "$f" 2>/dev/null | tr '\n' ' ' | cut -c1-180
  else
    printf 'no output'
  fi
}

usage() {
  cat <<EOF
$SCRIPT_NAME - Sound Blaster ZxR (snd-hda-codec-creative) test suite

Usage: $SCRIPT_NAME [options]

Options:
  --dry-run   run only the parts that do not need the audio device
              (preflight and WAV generation)
  --keep      keep the generated WAVs and logs (prints the temp directory)
  --verbose   also print the audio tools' captured output
  --control-only
              skip every PCM test and run only the control/debugfs contract
  --release-pipewire
              stop the user audio stack (PipeWire, WirePlumber, PulseAudio)
              for the duration of the audio tests and restart it afterwards.
              Audio from other applications stops while the suite runs.
  --with-reload
              reload the driver module to check the fresh defaults.  Needs
              passwordless sudo and --release-pipewire; it also unbinds the
              AE-9 (same module) for a few seconds.  The udev
              /usr/lib/udev/rules.d/90-alsa-restore.rules is moved aside for
              the reload window and restored on exit (including on failure).
  --strict-parity
              a missing wave-2/Windows-parity expectation FAILs instead of
              SKIPping (default is a SKIP so a pre-fix tree stays green)
  -h, --help  show this help

The suite addresses the card only as "$CARD_ID" and never as a card number,
so the Sound Blaster AE-9 ("AE9") is never touched.

Master is never set above 30%.  If it started above 30%, the final restore
is capped at 30% rather than putting it back above the safety limit.

If another process holds a PCM (PipeWire is the usual one), every audio
test records SKIP with the owner PID and a "--release-pipewire" hint
instead of FAILing.  Control tests still run.
EOF
}

parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --dry-run) DRY_RUN=1 ;;
      --keep)    KEEP_TEMP=1 ;;
      --verbose) VERBOSE=1 ;;
      --control-only)     CONTROL_ONLY=1 ;;
      --release-pipewire) RELEASE_PW=1 ;;
      --with-reload)      WITH_RELOAD=1 ;;
      --strict-parity)    STRICT_PARITY=1 ;;
      -h|--help) usage; exit 0 ;;
      *) printf 'Unknown option: %s\n\n' "$1" >&2; usage >&2; exit 2 ;;
    esac
    shift
  done
}

# ---------------------------------------------------------------------------
# Mixer plumbing (all access is by ALSA card id, never card number)
# ---------------------------------------------------------------------------
amixer_get() { amixer -c "$CARD_ID" get "$1" 2>/dev/null; }
amixer_set() { amixer -c "$CARD_ID" set "$1" "$2" >/dev/null 2>&1; }
# For values that start with '-' (Speaker Level, for example) amixer needs
# the value after '--', otherwise it is parsed as an option.
amixer_set_arg() { amixer -c "$CARD_ID" set "$1" -- "$2" >/dev/null 2>&1; }

# Look a control up by its full ALSA name (the name amixer contents shows).
amixer_has_full() {
  amixer -c "$CARD_ID" cget name="$1" >/dev/null 2>&1
}

get_switch() {
  local v
  v=$(amixer_get "$1" | grep -oE '\[(on|off)\]' | tail -n 1 | tr -d '[]')
  [ -n "$v" ] || v=$(ctl_cget_bool "$1")
  printf '%s\n' "$v"
}

set_switch() { amixer_set "$1" "$2"; }

get_enum() {
  local v
  v=$(amixer_get "$1" | sed -n "s/^  Item0: '\(.*\)'$/\1/p" | head -n 1)
  [ -n "$v" ] || v=$(ctl_cget_enum "$1")
  printf '%s\n' "$v"
}

get_enum_items() {
  local items
  items=$(amixer_get "$1" | sed -n 's/^  Items: //p' \
    | grep -oE "'[^']*'" | tr -d "'")
  [ -n "$items" ] || items=$(ctl_cget_raw "$1" \
    | sed -n "s/^  ; Item #[0-9][0-9]* '\(.*\)'\$/\1/p")
  printf '%s\n' "$items"
}

set_enum() { amixer_set "$1" "$2"; }

# ---------------------------------------------------------------------------
# cget-based readers (exact control-value formats)
#
#   BOOLEAN:  ": values=on" / ": values=off"
#   INTEGER:  ": values=93,93" (one value per channel)
#   ENUM:     ": values=0" plus "; Item #0 'Headphones'"
#
# The `amixer get` parsers above rely on "[on]" / "Items:" / "Item0:";
# the new tests use these so they follow the documented cget format and a
# removed/renamed simple control cannot silently return an empty string.
# ---------------------------------------------------------------------------
ctl_cget_raw() { amixer -c "$CARD_ID" cget name="$1" 2>/dev/null; }

ctl_cget_values() {
  ctl_cget_raw "$1" | sed -n 's/^  : values=//p' | head -n 1
}

ctl_cget_int() {
  ctl_cget_values "$1" \
    | sed -n 's/^\(-\{0,1\}[0-9][0-9]*\)\(,.*\)\{0,1\}$/\1/p'
}

ctl_cget_bool() {
  ctl_cget_values "$1" | sed -n 's/^\(on\|off\).*$/\1/p'
}

ctl_cget_enum() {
  local raw idx
  raw=$(ctl_cget_raw "$1") || return 1
  [ -n "$raw" ] || return 1
  idx=$(printf '%s\n' "$raw" \
    | sed -n 's/^  : values=\([0-9][0-9]*\).*$/\1/p' | head -n 1)
  [ -n "$idx" ] || return 1
  printf '%s\n' "$raw" \
    | sed -n "s/^  ; Item #$idx '\(.*\)'\$/\1/p" | head -n 1
}

get_mono_volume() {
  local v
  v=$(amixer_get "$1" \
    | sed -n 's/^  Mono: \(-\{0,1\}[0-9][0-9]*\) .*/\1/p' | head -n 1)
  [ -n "$v" ] || v=$(ctl_cget_int "$1")
  printf '%s\n' "$v"
}

master_line() { amixer_get 'Master' | grep -m 1 'Front Left:'; }

get_master_index() {
  local v
  v=$(master_line | sed -n 's/.*Playback \([0-9][0-9]*\) \[.*/\1/p')
  [ -n "$v" ] || v=$(ctl_cget_int 'Master Playback Volume')
  printf '%s\n' "$v"
}

get_master_percent() {
  master_line | sed -n 's/.*\[\([0-9][0-9]*\)%\].*/\1/p'
}

get_master_db() {
  master_line | sed -n 's/.*\[\([-0-9.]*\)dB\].*/\1/p'
}

set_master_index() {
  local idx="$1"
  [ -n "$idx" ] || return 1
  [ "$idx" -le "$MASTER_MAX_INDEX" ] || return 1
  amixer_set 'Master' "$idx"
}

set_master_percent() {
  local pct="$1"
  [ -n "$pct" ] || return 1
  [ "$pct" -le 30 ] || return 1
  amixer_set 'Master' "${pct}%"
}

# Save the value a control must be returned to.  The first save wins, so the
# original value is kept even if a control is changed several times.
save_ctrl() {
  local ctrl="$1" val="$2"
  [ -n "$val" ] || return 1
  if [ -z "${SAVED_VALS[$ctrl]+x}" ]; then
    SAVED_VALS["$ctrl"]="$val"
    SAVED_ORDER+=("$ctrl")
  fi
}

# Master may never be left above 30 %, even if that is what it was.
save_master() {
  local idx
  idx=$(get_master_index)
  [ -n "$idx" ] || return 1
  if [ "$idx" -gt "$MASTER_MAX_INDEX" ]; then
    idx="$MASTER_MAX_INDEX"
  fi
  save_ctrl 'Master' "$idx"
}

read_ctrl_token() {
  local ctrl="$1" v
  case "$ctrl" in
    Master) printf '%s\n' "$(get_master_index)" ;;
    'Output Select'|'EQ Preset') get_enum "$ctrl" ;;
    'SBX'|'EQ'|'ACM 600 Ohm Gain') get_switch "$ctrl" ;;
    'EQ '*) get_mono_volume "$ctrl" ;;
    *)
      v=$(get_enum "$ctrl");    [ -n "$v" ] && { printf '%s\n' "$v"; return; }
      v=$(get_switch "$ctrl");  [ -n "$v" ] && { printf '%s\n' "$v"; return; }
      get_mono_volume "$ctrl"
      ;;
  esac
}

# Restore in dependency order:
#   EQ Preset first, then the EQ band gains it rewrites, then the EQ switch,
#   then every other saved control in reverse save order.
restore_all() {
  local ctrl i
  [ ${#SAVED_ORDER[@]} -eq 0 ] && return 0

  # Routing first: "ACM 600 Ohm Gain" is only driven on the ACM headphones,
  # and "Direct Output" only drives the relay inside Direct, so the dependent
  # controls must be restored after the output that makes them valid.
  if [ -n "${SAVED_VALS['Output Select']+x}" ]; then
    amixer_set 'Output Select' "${SAVED_VALS['Output Select']}" || true
  fi
  if [ -n "${SAVED_VALS['Direct Output']+x}" ]; then
    amixer_set 'Direct Output' "${SAVED_VALS['Direct Output']}" || true
  fi

  if [ -n "${SAVED_VALS['EQ Preset']+x}" ]; then
    amixer_set 'EQ Preset' "${SAVED_VALS['EQ Preset']}" || true
  fi

  for ctrl in "${SAVED_ORDER[@]}"; do
    case "$ctrl" in
      'EQ Preset') continue ;;
      'EQ '*)       amixer_set "$ctrl" "${SAVED_VALS[$ctrl]}" || true ;;
    esac
  done

  if [ -n "${SAVED_VALS['EQ']+x}" ]; then
    amixer_set 'EQ' "${SAVED_VALS['EQ']}" || true
  fi

  for (( i=${#SAVED_ORDER[@]}-1; i>=0; i-- )); do
    ctrl="${SAVED_ORDER[$i]}"
    case "$ctrl" in
      'EQ Preset'|'EQ '*) continue ;;
      'EQ')               continue ;;
      'Output Select'|'Direct Output') continue ;;
    esac
    amixer_set "$ctrl" "${SAVED_VALS[$ctrl]}" || true
  done
}

# ---------------------------------------------------------------------------
# PCM gate, user audio stack and diagnostics helpers
# ---------------------------------------------------------------------------
have_cmd() { command -v "$1" >/dev/null 2>&1; }

pace() { sleep "${ZXR_TEST_PACE:-0.05}"; }

# passwordless sudo, queried once
sudo_ok() {
  if [ "$SUDO_OK" -lt 0 ]; then
    if have_cmd sudo && sudo -n true >/dev/null 2>&1; then
      SUDO_OK=1
    else
      SUDO_OK=0
    fi
  fi
  [ "$SUDO_OK" -eq 1 ]
}

# "pcm0p" -> the state line of its first substream, or "missing"
pcm_state() {
  local dev="$1"
  local file="/proc/asound/$CARD_ID/$dev/sub0/status"
  [ -r "$file" ] || { printf 'missing\n'; return 1; }
  # Some kernels print "state: RUNNING", others just "closed".
  sed -n '1{s/^state: //;p;}' "$file"
}

pcm_hw_rate() {
  local dev="$1"
  local file="/proc/asound/$CARD_ID/$dev/sub0/hw_params"
  [ -r "$file" ] || return 1
  sed -n 's/^rate: \([0-9][0-9]*\).*/\1/p' "$file" | head -n 1
}

# PIDs holding a ZxR PCM, with the process name, for SKIP details.
pcm_owners() {
  local pids names
  have_cmd fuser || { printf 'unknown (fuser not found)'; return; }
  pids=$(fuser /dev/snd/pcmC"${CARD_NUM}"D*p /dev/snd/pcmC"${CARD_NUM}"D*c \
          2>/dev/null | tr -s '[:space:]' '\n' | sed '/^$/d' | sort -u \
          | tr '\n' ' ' | sed 's/ $//')
  [ -n "$pids" ] || { printf 'none'; return; }
  names=$(ps -o comm= -p "$(printf '%s' "$pids" | tr ' ' ',')" 2>/dev/null \
            | sort -u | tr '\n' ',' | sed 's/,$//')
  printf 'pid(s) %s%s' "$pids" "${names:+ ($names)}"
}

# True when every ZxR PCM that exists is closed and no process holds one.
audio_available() {
  local dev st owners
  AUDIO_BUSY_REASON=""
  for dev in pcm0p pcm0c pcm1p pcm2c pcm3c pcm4p pcm5p pcm6c; do
    [ -d "/proc/asound/$CARD_ID/$dev" ] || continue
    st=$(pcm_state "$dev")
    if [ "$st" != 'closed' ]; then
      AUDIO_BUSY_REASON="$dev state=$st"
      return 1
    fi
  done
  owners=$(pcm_owners)
  if [ "$owners" != 'none' ]; then
    AUDIO_BUSY_REASON="owner: $owners"
    return 1
  fi
  return 0
}

# Stop the user audio stack.  Only units that are actually active are
# recorded, and restore_pipewire() starts exactly those again.
release_pipewire() {
  local u
  PW_STOPPED_UNITS=()
  have_cmd systemctl || return 1
  for u in pulseaudio.socket pulseaudio.service \
           pipewire-pulse.socket pipewire-pulse.service \
           wireplumber.service pipewire.socket pipewire.service; do
    if systemctl --user is-active --quiet "$u" >/dev/null 2>&1; then
      systemctl --user stop "$u" >/dev/null 2>&1 || true
      if ! systemctl --user is-active --quiet "$u" >/dev/null 2>&1; then
        PW_STOPPED_UNITS+=("$u")
      fi
    fi
  done
  if [ ${#PW_STOPPED_UNITS[@]} -eq 0 ]; then
    return 1
  fi
  PW_STOPPED=1
  sleep 1
  return 0
}

restore_pipewire() {
  local i u
  [ ${#PW_STOPPED_UNITS[@]} -eq 0 ] && { PW_STOPPED=0; return 0; }
  for (( i=${#PW_STOPPED_UNITS[@]}-1; i>=0; i-- )); do
    u="${PW_STOPPED_UNITS[$i]}"
    systemctl --user start "$u" >/dev/null 2>&1 || true
  done
  PW_STOPPED_UNITS=()
  PW_STOPPED=0
  sleep 1
}

# Record one SKIP per name for an audio group that cannot run.
audio_skip_group() {
  local name
  for name in "$@"; do
    record "$name" SKIP "${AUDIO_SKIP_WHY:-PCM busy (see the PCM gate)}"
  done
}

# The PCM gate.  Run after preflight and before the first audio test.
audio_gate() {
  section 'PCM gate'
  AUDIO_OK=0
  AUDIO_SKIP_WHY=""

  if [ "$CONTROL_ONLY" -eq 1 ]; then
    AUDIO_SKIP_WHY='control-only mode (--control-only)'
    record 'PCMs free for audio tests' SKIP "$AUDIO_SKIP_WHY"
    return
  fi

  if audio_available; then
    AUDIO_OK=1
    record 'PCMs free for audio tests' PASS
    return 0
  fi

  local why="$AUDIO_BUSY_REASON"
  if [ "$RELEASE_PW" -eq 1 ]; then
    printf '  %snote%s: stopping the user audio stack for the audio tests\n' \
      "$C_YELLOW" "$C_RESET"
    if release_pipewire; then
      if audio_available; then
        AUDIO_OK=1
        record 'PCMs free for audio tests' PASS \
          "released ${PW_STOPPED_UNITS[*]}"
        return
      fi
      why="$AUDIO_BUSY_REASON"
    else
      why="no active user audio unit could be stopped; $why"
    fi
  fi

  AUDIO_SKIP_WHY="PCM busy ($why); rerun with --release-pipewire"
  record 'PCMs free for audio tests' SKIP "$AUDIO_SKIP_WHY"
}

# A wave-2/Windows expectation.  PASS when met; SKIP (pre-fix) by default;
# FAIL under --strict-parity.  This keeps a pre-merge tree green while
# --strict-parity is the acceptance gate after the driver merge.
record_wave2() {
  local name="$1" ok="$2" detail="$3"
  if [ "$ok" -eq 1 ]; then
    record "$name" PASS "$detail"
  elif [ "$STRICT_PARITY" -eq 1 ]; then
    record "$name" FAIL "wave-2 contract not met: $detail"
  else
    record "$name" SKIP "pre-wave-2/parity: $detail (use --strict-parity to gate)"
  fi
}

# Resolve the per-card debugfs directory: /sys/kernel/debug/<PCI BDF>.
dbg_dir_resolve() {
  local dev
  DBG_DIR=""
  [ -d /sys/kernel/debug ] || return 1
  dev=$(readlink -f "/sys/class/sound/card$CARD_NUM/device" 2>/dev/null) \
    || return 1
  [ -n "$dev" ] || return 1
  DBG_DIR="/sys/kernel/debug/${dev##*/}"
  if [ -d "$DBG_DIR" ] 2>/dev/null; then
    return 0
  fi
  # debugfs itself is 0700 root; with passwordless sudo the per-card
  # directory is still usable through the dbg_* helpers.
  if sudo_ok && sudo -n test -d "$DBG_DIR" >/dev/null 2>&1; then
    return 0
  fi
  DBG_DIR=""
  return 1
}

# Read a debugfs file, directly when the mode allows it, else with sudo -n.
dbg_cat() {
  local file="$1"
  [ -n "$DBG_DIR" ] || return 1
  if [ -r "$DBG_DIR/$file" ]; then
    cat "$DBG_DIR/$file" 2>/dev/null && return 0
  fi
  sudo_ok || return 1
  sudo -n cat "$DBG_DIR/$file" 2>/dev/null
}

# Send a read-only HDA verb through debugfs "cmd" and print its response.
# usage: dbg_verb <cad> <nid> <verb> [payload]
dbg_verb() {
  local cad="$1" nid="$2" verb="$3" payload="${4:-0}"
  [ -n "$DBG_DIR" ] || return 1
  sudo_ok || return 1
  printf 'r %s 0x%02x 0x%03x %s\n' "$cad" "$nid" "$verb" "$payload" \
    | sudo -n tee "$DBG_DIR/cmd" >/dev/null 2>&1 || return 1
  sudo -n cat "$DBG_DIR/cmd" 2>/dev/null
}

# Read one BAR register through debugfs "cmd" (bar is 0 or 2).
dbg_bar() {
  local bar="$1" off="$2"
  [ -n "$DBG_DIR" ] || return 1
  sudo_ok || return 1
  printf 'r%s 0x%x\n' "$bar" "$off" \
    | sudo -n tee "$DBG_DIR/cmd" >/dev/null 2>&1 || return 1
  sudo -n cat "$DBG_DIR/cmd" 2>/dev/null
}

# Parse "response=0x...." from dbg_verb output.
dbg_response_hex() {
  sed -n 's/.*response=0x\([0-9a-fA-F]*\).*/0x\1/p' | head -n 1
}

# --- parsers for debugfs "state" (T-G3 style) ------------------------------
state_line() {
  printf '%s\n' "$1" | grep -m 1 '^state:'
}
state_output_name() {
  state_line "$1" | sed -n 's/.*output \(Headphones\|Speakers\|Direct Stereo\).*/\1/p'
}
state_pb_format() {
  state_line "$1" | sed -n 's/.*pb fmt \(0x[0-9a-fA-F]*\).*/\1/p'
}
state_pb_nid() {
  state_line "$1" | sed -n 's/.*nid \(0x[0-9a-fA-F]*\).*/\1/p'
}
# Pin widget control for one codec-1 nid, e.g. "0x0b".
state_pin_ctl() {
  local text="$1" nid="$2"
  printf '%s\n' "$text" | grep -E "cad1 nid $nid " \
    | sed -n 's/.* ctl \([^ ]*\).*/\1/p' | head -n 1
}
# Numeric compare of two 0x... strings; false on empty input.
hex_eq() {
  [ -n "$1" ] && [ -n "$2" ] || return 1
  [ $(( $1 )) -eq $(( $2 )) ]
}

# ---------------------------------------------------------------------------
# udev HF restore rule (fresh-default reload window)
# ---------------------------------------------------------------------------
# /usr/lib/udev/rules.d/90-alsa-restore.rules runs `alsactl restore` on the
# card change event from the module reload, which replays the old saved
# state even after alsa-state.service is stopped.  Move the rule aside for
# the reload window, reload udev, then put it back (also from cleanup).
udev_restore_rule_path() {
  local c resolved
  for c in /usr/lib/udev/rules.d/90-alsa-restore.rules \
           /lib/udev/rules.d/90-alsa-restore.rules; do
    [ -e "$c" ] || continue
    resolved=$(readlink -f "$c" 2>/dev/null) || resolved="$c"
    printf '%s\n' "$resolved"
    return 0
  done
  return 1
}

udev_move_rule_aside() {
  local rule saved c
  UDEV_RULE_ERROR=""
  have_cmd udevadm || {
    UDEV_RULE_ERROR='udevadm not found'
    return 1
  }
  # A crashed earlier run can leave only the ".saved" file; say so clearly.
  for c in /usr/lib/udev/rules.d/90-alsa-restore.rules \
           /lib/udev/rules.d/90-alsa-restore.rules; do
    if [ ! -e "$c" ] && [ -e "${c}.zxr-testsuite.saved" ]; then
      UDEV_RULE_ERROR="stale moved rule at ${c}.zxr-testsuite.saved; restore it to $c first"
      return 1
    fi
  done
  rule=$(udev_restore_rule_path) || {
    UDEV_RULE_ERROR='90-alsa-restore.rules not found'
    return 1
  }
  saved="${rule}.zxr-testsuite.saved"
  if [ -e "$saved" ]; then
    UDEV_RULE_ERROR="stale backup exists: $saved (restore it first)"
    return 1
  fi
  # Mark it first: if an interrupt lands between mv and the next command,
  # cleanup still knows to put the rule back (or to warn if mv did not run).
  UDEV_RULE_ORIG="$rule"
  UDEV_RULE_SAVED="$saved"
  UDEV_RULE_MOVED=1
  if ! sudo -n mv -- "$rule" "$saved" >/dev/null 2>&1; then
    UDEV_RULE_MOVED=0
    UDEV_RULE_ERROR="cannot move $rule aside"
    return 1
  fi
  if ! sudo -n udevadm control --reload >/dev/null 2>&1; then
    UDEV_RULE_ERROR='udevadm control --reload failed'
    restore_udev_rule || true
    return 1
  fi
  return 0
}

restore_udev_rule() {
  [ "$UDEV_RULE_MOVED" -eq 1 ] || return 0
  # If the move never completed, the original is still in place: nothing
  # to restore and no warning.
  if [ ! -e "$UDEV_RULE_SAVED" ] && [ -e "$UDEV_RULE_ORIG" ]; then
    UDEV_RULE_MOVED=0
    return 0
  fi
  if sudo -n mv -- "$UDEV_RULE_SAVED" "$UDEV_RULE_ORIG" >/dev/null 2>&1
  then
    sudo -n udevadm control --reload >/dev/null 2>&1 || true
    UDEV_RULE_MOVED=0
    return 0
  fi
  printf '  %swarning%s: could not restore %s from %s\n' \
    "$C_RED" "$C_RESET" "$UDEV_RULE_ORIG" "$UDEV_RULE_SAVED" >&2
  return 1
}

# ---------------------------------------------------------------------------
# Preflight
# ---------------------------------------------------------------------------
# Print "<card-number>\t<short driver> - <description>" for a card id, or
# nothing when the id is not present in /proc/asound/cards.
parse_card_line() {
  local id="$1"
  awk -v id="$id" '
    function trim(s) { sub(/^[[:space:]]+/, "", s); sub(/[[:space:]]+$/, "", s); return s }
    {
      line = $0
      if (line ~ /^[[:space:]]*[0-9]+[[:space:]]*\[/) {
        n = line
        sub(/^[[:space:]]*/, "", n)
        num = n; sub(/[^0-9].*/, "", num)
        rest = n; sub(/^[0-9]+[[:space:]]*\[/, "", rest)
        cid = rest; sub(/\].*/, "", cid); cid = trim(cid)
        if (cid == id) {
          after = rest
          sub(/^[^]]*\][[:space:]]*:[[:space:]]*/, "", after)
          print num "\t" after
          exit
        }
      }
    }
  ' /proc/asound/cards
}

preflight() {
  section 'Preflight'
  local critical_ok=1
  local cards=/proc/asound/cards
  local parsed card_rest card_id_sys drv_link drv_name
  local ae9_num missing pcm_missing d tool

  if [ -r "$cards" ]; then
    record "ALSA /proc/asound/cards readable" PASS
    printf '  /proc/asound/cards:\n'
    sed 's/^/    /' "$cards"
  else
    record "ALSA /proc/asound/cards readable" FAIL "$cards is missing"
    return 1
  fi

  parsed=$(parse_card_line "$CARD_ID")
  if [ -z "$parsed" ]; then
    record "card '$CARD_ID' present" FAIL "not found in /proc/asound/cards"
    return 1
  fi
  IFS=$'\t' read -r CARD_NUM card_rest <<< "$parsed"
  CARD_SHORT="${card_rest%% - *}"
  CARD_DESC="${card_rest#* - }"
  record "card '$CARD_ID' present" PASS \
    "card $CARD_NUM: ${CARD_SHORT:-?} - ${CARD_DESC:-?}"

  card_id_sys=$(cat "/sys/class/sound/card$CARD_NUM/id" 2>/dev/null || true)
  if [ "$card_id_sys" = "$CARD_ID" ]; then
    record "card id matches '$CARD_ID'" PASS \
      "/sys/class/sound/card$CARD_NUM/id=$card_id_sys"
  else
    record "card id matches '$CARD_ID'" FAIL \
      "/sys/class/sound/card$CARD_NUM/id=${card_id_sys:-unreadable}"
    critical_ok=0
  fi

  # Driver: the PCI driver is exposed as snd-hda-codec-creative.  Accept
  # the module spelling (underscores) as a fallback, and accept the loaded
  # module as a last resort for kernels that do not export the symlink.
  drv_link=$(readlink -f "/sys/class/sound/card$CARD_NUM/device/driver" 2>/dev/null || true)
  drv_name="${drv_link##*/}"
  local norm_drv="${drv_name//-/_}"
  local norm_exp="${EXPECTED_DRIVER//-/_}"
  if [ "$norm_drv" = "$norm_exp" ]; then
    record "driver is $EXPECTED_DRIVER" PASS "sysfs driver: $drv_name"
  elif [ -d "/sys/module/$EXPECTED_MODULE" ] && \
       [ "$(cat "/sys/module/$EXPECTED_MODULE/refcnt" 2>/dev/null || echo 0)" -gt 0 ]; then
    record "driver is $EXPECTED_DRIVER" PASS \
      "module loaded; sysfs driver: ${drv_name:-none}"
  else
    record "driver is $EXPECTED_DRIVER" FAIL \
      "sysfs driver: ${drv_name:-unknown}"
    critical_ok=0
  fi

  if [ -d "/sys/module/$EXPECTED_MODULE" ]; then
    record "module $EXPECTED_MODULE loaded" PASS \
      "refcnt=$(cat "/sys/module/$EXPECTED_MODULE/refcnt" 2>/dev/null || echo '?')"
  else
    record "module $EXPECTED_MODULE loaded" SKIP "not present in /sys/module"
  fi

  # AE-9 isolation.  Record its number but never address it.
  ae9_num=$(parse_card_line 'AE9' | cut -f1)
  if [ -z "$ae9_num" ]; then
    record "AE-9 isolation" SKIP "no card with id 'AE9' present"
  elif [ "$ae9_num" = "$CARD_NUM" ]; then
    record "AE-9 isolation" FAIL "resolved card $CARD_NUM is the AE-9!"
    critical_ok=0
  else
    record "AE-9 isolation" PASS \
      "AE-9 is card $ae9_num; this suite only uses '$CARD_ID' (card $CARD_NUM)"
  fi

  missing=""
  for tool in amixer aplay arecord python3; do
    command -v "$tool" >/dev/null 2>&1 || missing+="$tool "
  done
  if [ -z "$missing" ]; then
    record "required tools present" PASS "amixer aplay arecord python3"
  else
    record "required tools present" FAIL "missing: $missing"
  fi

  if amixer -c "$CARD_ID" scontrols >/dev/null 2>&1; then
    record "mixer access (amixer -c $CARD_ID)" PASS
  else
    record "mixer access (amixer -c $CARD_ID)" FAIL "cannot open the card's controls"
    critical_ok=0
  fi

  pcm_missing=""
  for d in pcm0p pcm0c pcm1p pcm2c; do
    [ -d "/proc/asound/$CARD_ID/$d" ] || pcm_missing+="$d "
  done
  if [ -z "$pcm_missing" ]; then
    record "required PCM devices present" PASS "pcm0p pcm0c pcm1p pcm2c"
  else
    record "required PCM devices present" FAIL "missing: $pcm_missing"
    critical_ok=0
  fi

  if [ -d "/proc/asound/$CARD_ID/pcm4p" ]; then
    record "optical PCM (pcm4p) present" PASS
  else
    record "optical PCM (pcm4p) present" SKIP "pcm4p not present"
  fi

  if [ -d "/proc/asound/$CARD_ID/pcm${LINE_IN_PCM}c" ]; then
    record "line-in PCM (pcm${LINE_IN_PCM}c) present" PASS
  else
    record "line-in PCM (pcm${LINE_IN_PCM}c) present" SKIP \
      "pcm${LINE_IN_PCM}c not present; the line-in self-loop test will SKIP"
  fi

  return $(( critical_ok == 1 ? 0 : 1 ))
}

# ---------------------------------------------------------------------------
# WAV generation
# ---------------------------------------------------------------------------
wav_path() { printf '%s/zxr_%s_%s.wav' "$TEMP_DIR" "$1" "$2"; }

generate_wavs() {
  section 'Test WAV generation'
  local log="$TEMP_DIR/wavgen.log"
  local rate fmt wav count=0 missing=0 bytes=0

  if ! command -v python3 >/dev/null 2>&1; then
    record 'generate test WAVs' FAIL 'python3 not found'
    HAVE_WAVS=0
    return 1
  fi

  if python3 - "$TEMP_DIR" >"$log" 2>&1 <<'PY'
import array
import math
import os
import sys
import wave

outdir = sys.argv[1]
rates = (44100, 48000, 88200, 96000, 192000)
formats = (("S16_LE", 2, 32767), ("S32_LE", 4, 2147483647))
freq = 440.0
seconds = 2

def write_wav(path, rate, width, maxv):
    frames = rate * seconds
    if width == 2:
        samples = array.array('h')
    else:
        samples = array.array('i')
        if samples.itemsize != 4:
            raise RuntimeError("array('i') is not 32 bit")
    amp = int(maxv * 0.05)          # low amplitude: about -26 dBFS
    fade = min(200, frames // 10)   # short fade in/out, no clicks
    two_pi_f_over_rate = 2.0 * math.pi * freq / rate
    for i in range(frames):
        if i < fade:
            env = i / fade
        elif i >= frames - fade:
            env = (frames - 1 - i) / fade
        else:
            env = 1.0
        v = int(amp * env * math.sin(two_pi_f_over_rate * i))
        samples.append(v)
        samples.append(v)
    if sys.byteorder == 'big':
        samples.byteswap()
    with wave.open(path, 'wb') as w:
        w.setnchannels(2)
        w.setsampwidth(width)
        w.setframerate(rate)
        w.writeframes(samples.tobytes())
    # Re-open and verify the header and length.
    with wave.open(path, 'rb') as r:
        assert r.getnchannels() == 2, path
        assert r.getsampwidth() == width, path
        assert r.getframerate() == rate, path
        assert r.getnframes() == frames, path
        assert os.path.getsize(path) > 44, path
    return frames

for rate in rates:
    for fmt, width, maxv in formats:
        path = os.path.join(outdir, "zxr_%d_%s.wav" % (rate, fmt))
        frames = write_wav(path, rate, width, maxv)
        print("OK %s %d frames %d bytes" % (path, frames, os.path.getsize(path)))
print("generated %d files" % (len(rates) * len(formats)))
PY
  then
    :
  else
    record 'generate test WAVs' FAIL "python3 failed: $(log_tail "$log")"
    HAVE_WAVS=0
    return 1
  fi

  for rate in "${PLAY_RATES[@]}"; do
    for fmt in "${PLAY_FORMATS[@]}"; do
      wav=$(wav_path "$rate" "$fmt")
      if [ -s "$wav" ]; then
        count=$((count + 1))
        bytes=$((bytes + $(stat -c %s "$wav" 2>/dev/null || echo 0)))
      else
        missing=$((missing + 1))
      fi
    done
  done

  if [ "$missing" -eq 0 ] && [ "$count" -eq 10 ]; then
    HAVE_WAVS=1
    record 'generate test WAVs' PASS \
      "$count files, $((bytes / 1024 / 1024)) MiB in $TEMP_DIR"
    if [ "$VERBOSE" -eq 1 ]; then
      sed 's/^/    /' "$log"
    fi
    return 0
  fi

  HAVE_WAVS=0
  record 'generate test WAVs' FAIL "$missing of 10 files missing or empty"
  return 1
}

# Long files for the tests that read debugfs while a stream is running.
# Kept separate from generate_wavs so the "10 files" contract above stays.
generate_extra_wavs() {
  section 'Extra WAV generation'
  local log="$TEMP_DIR/wavextra.log"
  local wav ok=1

  if [ "$HAVE_WAVS" -ne 1 ]; then
    record 'generate long/readback WAVs' SKIP 'base WAVs unavailable'
    HAVE_EXTRA_WAVS=0
    return 1
  fi

  if python3 - "$TEMP_DIR" >"$log" 2>&1 <<'PY'
import array
import math
import os
import sys
import wave

outdir = sys.argv[1]
freq = 440.0

def write(path, rate, width, seconds):
    frames = rate * seconds
    maxv = 32767 if width == 2 else 2147483647
    samples = array.array('h' if width == 2 else 'i')
    amp = int(maxv * 0.05)
    fade = min(200, frames // 10)
    step = 2.0 * math.pi * freq / rate
    for i in range(frames):
        if i < fade:
            env = i / fade
        elif i >= frames - fade:
            env = (frames - 1 - i) / fade
        else:
            env = 1.0
        v = int(amp * env * math.sin(step * i))
        samples.append(v)
        samples.append(v)
    if sys.byteorder == 'big':
        samples.byteswap()
    with wave.open(path, 'wb') as w:
        w.setnchannels(2)
        w.setsampwidth(width)
        w.setframerate(rate)
        w.writeframes(samples.tobytes())
    with wave.open(path, 'rb') as r:
        assert r.getnchannels() == 2
        assert r.getsampwidth() == width
        assert r.getframerate() == rate
        assert r.getnframes() == frames

write(os.path.join(outdir, "zxr_long_48000_S16_LE.wav"), 48000, 2, 8)
write(os.path.join(outdir, "zxr_long_192000_S32_LE.wav"), 192000, 4, 8)
print("generated long 48k/192k files")
PY
  then
    :
  else
    record 'generate long/readback WAVs' FAIL "python3 failed: $(log_tail "$log")"
    HAVE_EXTRA_WAVS=0
    return 1
  fi

  for wav in "$TEMP_DIR/zxr_long_48000_S16_LE.wav" \
             "$TEMP_DIR/zxr_long_192000_S32_LE.wav"; do
    [ -s "$wav" ] || ok=0
  done

  if [ "$ok" -eq 1 ]; then
    HAVE_EXTRA_WAVS=1
    record 'generate long/readback WAVs' PASS \
      '2 files (8 s, 48 kHz S16 and 192 kHz S32) in the temp directory'
    return 0
  fi

  HAVE_EXTRA_WAVS=0
  record 'generate long/readback WAVs' FAIL 'long WAV file missing or empty'
  return 1
}

# ---------------------------------------------------------------------------
# Playback
# ---------------------------------------------------------------------------
play_wav() {
  local dev="$1" wav="$2" limit="${3:-20}"
  local start end rc ms
  local log="$TEMP_DIR/aplay-dev$dev.log"

  start=$(date +%s%N)
  # Keep period/buffer inside the ZxR's advertised ranges (period 512..1024,
  # buffer 1024..32768 frames); this also avoids aplay's larger defaults.
  timeout "$limit" aplay -q -D "hw:$CARD_ID,$dev" \
    --period-size=1024 --buffer-size=16384 "$wav" >"$log" 2>&1
  rc=$?
  end=$(date +%s%N)
  ms=$(( (end - start) / 1000000 ))

  PLAY_RC=$rc
  PLAY_MS=$ms
  PLAY_LOG=$log
}

play_one() {
  local dev="$1" rate="$2" fmt="$3" label="$4"
  local wav name
  wav=$(wav_path "$rate" "$fmt")
  name="playback $label dev$dev ${rate} Hz $fmt"

  if [ "$HAVE_WAVS" -ne 1 ]; then
    record "$name" SKIP 'no test WAV available'
    return
  fi
  if ! command -v aplay >/dev/null 2>&1; then
    record "$name" SKIP 'aplay not found'
    return
  fi
  if [ ! -s "$wav" ]; then
    record "$name" SKIP "missing $wav"
    return
  fi

  play_wav "$dev" "$wav" 20

  if [ "$PLAY_RC" -ne 0 ]; then
    if [ "$PLAY_RC" -eq 124 ]; then
      record "$name" FAIL 'aplay timed out after 20 s'
    else
      record "$name" FAIL "aplay rc=$PLAY_RC: $(log_tail "$PLAY_LOG")"
    fi
    return
  fi

  if [ "$PLAY_MS" -lt 1500 ]; then
    record "$name" FAIL \
      "returned in ${PLAY_MS} ms (<1500 ms: DMA not running?)"
    return
  fi

  if [ "$VERBOSE" -eq 1 ]; then
    record "$name" PASS "${PLAY_MS} ms"
    sed 's/^/    /' "$PLAY_LOG"
  else
    record "$name" PASS "${PLAY_MS} ms"
  fi
}

playback_dev0_tests() {
  section 'Playback - dev0 (ZxR ACM, playback+capture)'
  local rate fmt
  if [ "$AUDIO_OK" -ne 1 ]; then
    for rate in "${PLAY_RATES[@]}"; do
      for fmt in "${PLAY_FORMATS[@]}"; do
        record "playback ZxR ACM dev0 ${rate} Hz $fmt" SKIP \
          "${AUDIO_SKIP_WHY:-PCM busy}"
      done
    done
    return
  fi
  for rate in "${PLAY_RATES[@]}"; do
    for fmt in "${PLAY_FORMATS[@]}"; do
      play_one 0 "$rate" "$fmt" 'ZxR ACM'
    done
  done
}

playback_dev1_tests() {
  section 'Playback - dev1 (ZxR Direct Stereo)'
  local orig cur rate fmt

  if [ "$AUDIO_OK" -ne 1 ]; then
    for rate in "${DIRECT_RATES[@]}"; do
      for fmt in "${PLAY_FORMATS[@]}"; do
        record "playback ZxR Direct Stereo dev1 ${rate} Hz $fmt" SKIP \
          "${AUDIO_SKIP_WHY:-PCM busy}"
      done
    done
    return
  fi

  if [ "$HAVE_WAVS" -ne 1 ]; then
    for rate in "${DIRECT_RATES[@]}"; do
      for fmt in "${PLAY_FORMATS[@]}"; do
        record "playback ZxR Direct Stereo dev1 ${rate} Hz $fmt" SKIP \
          'no test WAV available'
      done
    done
    return
  fi

  orig=$(get_enum 'Output Select')
  if [ -z "$orig" ]; then
    record 'playback dev1: select Direct Stereo' FAIL 'cannot read Output Select'
    for rate in "${DIRECT_RATES[@]}"; do
      for fmt in "${PLAY_FORMATS[@]}"; do
        record "playback ZxR Direct Stereo dev1 ${rate} Hz $fmt" SKIP \
          'Output Select unavailable'
      done
    done
    return
  fi
  save_ctrl 'Output Select' "$orig"

  set_enum 'Output Select' 'Direct Stereo'
  cur=$(get_enum 'Output Select')
  if [ "$cur" != 'Direct Stereo' ]; then
    record 'playback dev1: select Direct Stereo' FAIL \
      "Output Select is '$cur'"
    for rate in "${DIRECT_RATES[@]}"; do
      for fmt in "${PLAY_FORMATS[@]}"; do
        record "playback ZxR Direct Stereo dev1 ${rate} Hz $fmt" SKIP \
          'Output Select is not Direct Stereo'
      done
    done
    set_enum 'Output Select' "$orig"
    cur=$(get_enum 'Output Select')
    if [ "$cur" = "$orig" ]; then
      record "playback dev1: restore Output Select '$orig'" PASS
    else
      record "playback dev1: restore Output Select '$orig'" FAIL \
        "Output Select is '$cur'"
    fi
    return
  fi
  record 'playback dev1: select Direct Stereo' PASS

  for rate in "${DIRECT_RATES[@]}"; do
    for fmt in "${PLAY_FORMATS[@]}"; do
      play_one 1 "$rate" "$fmt" 'ZxR Direct Stereo'
    done
  done

  # Requirement: restore "Speakers" afterwards.  Normally $orig is Speakers;
  # if the user had another output selected, restoring the original is safer.
  set_enum 'Output Select' "$orig"
  cur=$(get_enum 'Output Select')
  if [ "$cur" = "$orig" ]; then
    record "playback dev1: restore Output Select '$orig'" PASS
  else
    record "playback dev1: restore Output Select '$orig'" FAIL \
      "Output Select is '$cur'"
  fi
}

# ---------------------------------------------------------------------------
# Direct Stereo 96 <-> 192 kHz clock switch
# ---------------------------------------------------------------------------
direct_clock_step() {
  local rate="$1" label="$2" wav name
  wav=$(wav_path "$rate" S32_LE)
  name="clock switch Direct Stereo ${rate} Hz $label (dev0)"

  if [ "$HAVE_WAVS" -ne 1 ] || [ ! -s "$wav" ]; then
    record "$name" SKIP 'no test WAV available'
    return
  fi

  play_wav 0 "$wav" 20

  if [ "$PLAY_RC" -ne 0 ]; then
    if [ "$PLAY_RC" -eq 124 ]; then
      record "$name" FAIL 'aplay timed out after 20 s'
    else
      record "$name" FAIL "aplay rc=$PLAY_RC: $(log_tail "$PLAY_LOG")"
    fi
    return
  fi

  # The file is 2 s long.  A short return means the stream did not run;
  # a very long one means the 96<->192 clock change stalled.
  if [ "$PLAY_MS" -lt 1500 ]; then
    record "$name" FAIL \
      "returned in ${PLAY_MS} ms (<1500 ms: DMA not running?)"
    return
  fi
  if [ "$PLAY_MS" -gt 6000 ]; then
    record "$name" FAIL \
      "returned in ${PLAY_MS} ms (>6000 ms: clock switch stalled?)"
    return
  fi

  record "$name" PASS "${PLAY_MS} ms, rc=0 (expected about 2000 ms)"
}

direct_clock_switch_test() {
  section 'Clock switch - Direct Stereo 96<->192 kHz (dev0)'
  local orig cur rate label i=0

  if [ "$AUDIO_OK" -ne 1 ]; then
    for rate in "${DIRECT_CLOCK_RATES[@]}"; do
      record "clock switch Direct Stereo ${rate} Hz (dev0)" SKIP \
        "${AUDIO_SKIP_WHY:-PCM busy}"
    done
    return
  fi

  orig=$(get_enum 'Output Select')
  if [ -z "$orig" ]; then
    for rate in "${DIRECT_CLOCK_RATES[@]}"; do
      record "clock switch Direct Stereo ${rate} Hz (dev0)" SKIP \
        'cannot read Output Select'
    done
    return
  fi
  save_ctrl 'Output Select' "$orig"

  set_enum 'Output Select' 'Direct Stereo'
  cur=$(get_enum 'Output Select')
  if [ "$cur" != 'Direct Stereo' ]; then
    record 'clock switch: select Direct Stereo' FAIL \
      "Output Select is '$cur'"
    for rate in "${DIRECT_CLOCK_RATES[@]}"; do
      record "clock switch Direct Stereo ${rate} Hz (dev0)" SKIP \
        'Output Select is not Direct Stereo'
    done
    set_enum 'Output Select' "$orig"
    return
  fi
  record 'clock switch: select Direct Stereo' PASS

  for rate in "${DIRECT_CLOCK_RATES[@]}"; do
    i=$((i + 1))
    if [ "$i" -eq 1 ]; then
      label='(96 kHz first)'
    elif [ "$i" -eq 2 ]; then
      label='(96 -> 192 kHz)'
    else
      label='(192 -> 96 kHz)'
    fi
    direct_clock_step "$rate" "$label"
  done

  set_enum 'Output Select' "$orig"
  cur=$(get_enum 'Output Select')
  if [ "$cur" = "$orig" ]; then
    record "clock switch: restore Output Select '$orig'" PASS
  else
    record "clock switch: restore Output Select '$orig'" FAIL \
      "Output Select is '$cur'"
  fi
}

# ---------------------------------------------------------------------------
# Mixer
# ---------------------------------------------------------------------------
read_all_controls_test() {
  local names name count=0 failures=0 failed=""
  names=$(amixer -c "$CARD_ID" scontrols 2>/dev/null \
    | sed -n "s/^Simple mixer control '\(.*\)',[0-9][0-9]*$/\1/p")

  if [ -z "$names" ]; then
    record 'mixer: read every control' FAIL 'amixer scontrols returned nothing'
    return
  fi

  while IFS= read -r name; do
    [ -z "$name" ] && continue
    if amixer_get "$name" >/dev/null 2>&1; then
      count=$((count + 1))
      READ_CONTROLS+=("$name")
    else
      failures=$((failures + 1))
      failed+="$name; "
    fi
  done <<< "$names"

  if [ "$failures" -eq 0 ]; then
    record 'mixer: read every control' PASS "$count controls readable"
  else
    record 'mixer: read every control' FAIL \
      "$failures unreadable: $failed"
  fi
}

expected_controls_test() {
  local ctrl r found missing=""
  for ctrl in "${EXPECTED_CONTROLS[@]}"; do
    found=0
    for r in "${READ_CONTROLS[@]}"; do
      if [ "$r" = "$ctrl" ]; then
        found=1
        break
      fi
    done
    [ "$found" -eq 0 ] && missing+="$ctrl; "
  done

  if [ -z "$missing" ]; then
    record 'mixer: expected ZxR controls present' PASS \
      "${#EXPECTED_CONTROLS[@]} controls found"
  else
    record 'mixer: expected ZxR controls present' FAIL \
      "missing: $missing"
  fi
}

switch_cycle_test() {
  local ctrl="$1" label="${2:-$1}" orig cur ok=1 detail=""

  orig=$(get_switch "$ctrl")
  if [ -z "$orig" ]; then
    record "mixer: $label on/off/restore" FAIL 'cannot read current state'
    return
  fi
  save_ctrl "$ctrl" "$orig"

  set_switch "$ctrl" on
  cur=$(get_switch "$ctrl")
  [ "$cur" = 'on' ] || { ok=0; detail+="set on gave '$cur'; "; }

  set_switch "$ctrl" off
  cur=$(get_switch "$ctrl")
  [ "$cur" = 'off' ] || { ok=0; detail+="set off gave '$cur'; "; }

  set_switch "$ctrl" "$orig"
  cur=$(get_switch "$ctrl")
  [ "$cur" = "$orig" ] || { ok=0; detail+="restore gave '$cur'; "; }

  if [ "$ok" -eq 1 ]; then
    record "mixer: $label on/off/restore" PASS "verified on+off; was $orig"
  else
    record "mixer: $label on/off/restore" FAIL "$detail"
  fi
}

eq_preset_test() {
  local orig items item cur ok=1 detail="" n=0 b eqsw
  orig=$(get_enum 'EQ Preset')
  items=$(get_enum_items 'EQ Preset')
  if [ -z "$orig" ] || [ -z "$items" ]; then
    record 'mixer: EQ presets + restore' FAIL 'cannot read EQ Preset'
    return
  fi
  eqsw=$(get_switch 'EQ')

  # Save bands first, then the preset, so restore order is preset -> bands.
  for b in "${EQ_BANDS[@]}"; do
    cur=$(get_mono_volume "$b")
    [ -n "$cur" ] && save_ctrl "$b" "$cur"
  done
  save_ctrl 'EQ Preset' "$orig"
  [ -n "$eqsw" ] && save_ctrl 'EQ' "$eqsw"

  while IFS= read -r item; do
    [ -z "$item" ] && continue
    n=$((n + 1))

    # "Custom" is not a curve the driver stores: it is the state shown when
    # the bands match no named curve, and selecting it must leave the bands
    # alone (cards/z/zxr/zxr_outfx.c).  Verify that, not the read-back name.
    if [ "$item" = 'Custom' ]; then
      local before31 after31
      before31=$(get_mono_volume 'EQ 31Hz')
      set_enum 'EQ Preset' "$item"
      after31=$(get_mono_volume 'EQ 31Hz')
      if [ -z "$before31" ] || [ "$before31" != "$after31" ]; then
        ok=0
        detail+="Custom changed EQ 31Hz '$before31'->'$after31'; "
      fi
      continue
    fi

    set_enum 'EQ Preset' "$item"
    cur=$(get_enum 'EQ Preset')
    if [ "$cur" != "$item" ]; then
      ok=0
      detail+="'$item'->'$cur'; "
    fi
  done <<< "$items"

  # Restore: preset first (it rewrites the bands), then the band gains,
  # then the EQ switch.
  set_enum 'EQ Preset' "$orig"
  for b in "${EQ_BANDS[@]}"; do
    if [ -n "${SAVED_VALS[$b]+x}" ]; then
      amixer_set "$b" "${SAVED_VALS[$b]}"
    fi
  done
  [ -n "$eqsw" ] && set_switch 'EQ' "$eqsw"

  cur=$(get_enum 'EQ Preset')
  [ "$cur" = "$orig" ] || { ok=0; detail+="restore preset->'$cur'; "; }
  for b in "${EQ_BANDS[@]}"; do
    if [ -n "${SAVED_VALS[$b]+x}" ]; then
      cur=$(get_mono_volume "$b")
      [ "$cur" = "${SAVED_VALS[$b]}" ] || {
        ok=0
        detail+="restore $b->'$cur'; "
      }
    fi
  done

  if [ "$ok" -eq 1 ]; then
    record 'mixer: EQ presets + restore' PASS \
      "cycled $n presets; restored '$orig' and EQ bands"
  else
    record 'mixer: EQ presets + restore' FAIL "$detail"
  fi
}

output_select_test() {
  local orig cur v ok=1 detail="" tested=""

  orig=$(get_enum 'Output Select')
  if [ -z "$orig" ]; then
    record 'mixer: Output Select switching + restore' FAIL 'cannot read'
    return
  fi
  save_ctrl 'Output Select' "$orig"

  for v in 'Headphones' 'Speakers' 'Direct Stereo'; do
    set_enum 'Output Select' "$v"
    cur=$(get_enum 'Output Select')
    if [ "$cur" = "$v" ]; then
      tested+="$v "
    else
      ok=0
      detail+="$v->'$cur'; "
    fi
  done

  set_enum 'Output Select' "$orig"
  cur=$(get_enum 'Output Select')
  [ "$cur" = "$orig" ] || { ok=0; detail+="restore->'$cur'; "; }

  if [ "$ok" -eq 1 ]; then
    record 'mixer: Output Select switching + restore' PASS \
      "tested $tested; restored '$orig'"
  else
    record 'mixer: Output Select switching + restore' FAIL "$detail"
  fi
}

acm_gain_test() {
  local acm_orig master_orig out_orig restore_master db cur ok=1 detail=""

  acm_orig=$(get_switch 'ACM 600 Ohm Gain')
  master_orig=$(get_master_index)
  out_orig=$(get_enum 'Output Select')
  if [ -z "$acm_orig" ] || [ -z "$master_orig" ]; then
    record 'mixer: ACM 600 Ohm Gain off/on/off' FAIL \
      'cannot read ACM 600 Ohm Gain or Master'
    return
  fi

  restore_master="$master_orig"
  [ "$restore_master" -gt "$MASTER_MAX_INDEX" ] && restore_master="$MASTER_MAX_INDEX"
  save_ctrl 'ACM 600 Ohm Gain' "$acm_orig"
  save_ctrl 'Master' "$restore_master"
  save_ctrl 'Output Select' "$out_orig"

  # Requirement: Master at -36 dB or lower before exercising the 600 ohm gain.
  if ! set_master_percent 20; then
    record 'mixer: ACM 600 Ohm Gain off/on/off' FAIL 'cannot set Master to 20%'
    return
  fi
  db=$(get_master_db)
  if [ -z "$db" ] || ! awk -v d="$db" 'BEGIN { exit !((d + 0) <= -36) }'; then
    set_master_index "$restore_master"
    record 'mixer: ACM 600 Ohm Gain off/on/off' FAIL \
      "Master is ${db:-unknown} dB (need <= -36 dB)"
    return
  fi

  # The ZxR only takes the 600 Ohm relay with the Headphones output selected.
  if [ "$out_orig" != 'Headphones' ] && ! set_enum 'Output Select' 'Headphones'; then
    set_master_index "$restore_master"
    record 'mixer: ACM 600 Ohm Gain off/on/off' FAIL \
      'cannot select Headphones for the 600 Ohm test'
    return
  fi

  set_switch 'ACM 600 Ohm Gain' off
  cur=$(get_switch 'ACM 600 Ohm Gain')
  [ "$cur" = 'off' ] || { ok=0; detail+="off->'$cur'; "; }

  set_switch 'ACM 600 Ohm Gain' on
  cur=$(get_switch 'ACM 600 Ohm Gain')
  [ "$cur" = 'on' ] || { ok=0; detail+="on->'$cur'; "; }

  set_switch 'ACM 600 Ohm Gain' off
  cur=$(get_switch 'ACM 600 Ohm Gain')
  [ "$cur" = 'off' ] || { ok=0; detail+="off again->'$cur'; "; }

  set_switch 'ACM 600 Ohm Gain' "$acm_orig"
  cur=$(get_switch 'ACM 600 Ohm Gain')
  [ "$cur" = "$acm_orig" ] || { ok=0; detail+="restore ACM->'$cur'; "; }

  set_master_index "$restore_master"
  cur=$(get_master_index)
  [ "$cur" = "$restore_master" ] || { ok=0; detail+="restore Master->'$cur'; "; }

  [ -n "$out_orig" ] && set_enum 'Output Select' "$out_orig"

  if [ "$ok" -eq 1 ]; then
    record 'mixer: ACM 600 Ohm Gain off/on/off' PASS \
      "Master ${db} dB; verified off/on/off; ACM=$acm_orig, Master index $restore_master"
  else
    record 'mixer: ACM 600 Ohm Gain off/on/off' FAIL "$detail"
  fi
}

speaker_config_test() {
  local orig cur item items ok=1 detail="" tested="" n=0

  orig=$(get_enum 'Speaker Config')
  items=$(get_enum_items 'Speaker Config')
  if [ -z "$orig" ] || [ -z "$items" ]; then
    record 'mixer: Speaker Config 2.0..5.1 + restore' FAIL \
      'cannot read Speaker Config'
    return
  fi
  save_ctrl 'Speaker Config' "$orig"

  while IFS= read -r item; do
    [ -z "$item" ] && continue
    n=$((n + 1))
    set_enum 'Speaker Config' "$item"
    cur=$(get_enum 'Speaker Config')
    if [ "$cur" = "$item" ]; then
      tested+="$item "
    else
      ok=0
      detail+="$item->'$cur'; "
    fi
  done <<< "$items"

  set_enum 'Speaker Config' "$orig"
  cur=$(get_enum 'Speaker Config')
  [ "$cur" = "$orig" ] || { ok=0; detail+="restore->'$cur'; "; }

  if [ "$ok" -eq 1 ]; then
    record 'mixer: Speaker Config 2.0..5.1 + restore' PASS \
      "cycled $n layouts: $tested; restored '$orig'"
  else
    record 'mixer: Speaker Config 2.0..5.1 + restore' FAIL "$detail"
  fi
}

# Cycle a mono integer control through the given values and restore it.
mono_value_cycle_test() {
  local ctrl="$1" label="$2" orig cur v ok=1 detail="" tested=""
  shift 2

  orig=$(get_mono_volume "$ctrl")
  if [ -z "$orig" ]; then
    record "mixer: $label" FAIL 'cannot read current value'
    return
  fi
  save_ctrl "$ctrl" "$orig"

  for v in "$@"; do
    amixer_set_arg "$ctrl" "$v"
    # The ZxR DSP command queue can fill during a fast sweep.
    sleep 0.05
    cur=$(get_mono_volume "$ctrl")
    if [ "$cur" = "$v" ]; then
      tested+="$v "
    else
      ok=0
      detail+="$v->'$cur'; "
    fi
  done

  amixer_set_arg "$ctrl" "$orig"
  cur=$(get_mono_volume "$ctrl")
  [ "$cur" = "$orig" ] || { ok=0; detail+="restore->'$cur'; "; }

  if [ "$ok" -eq 1 ]; then
    record "mixer: $label" PASS "tested $tested; restored $orig"
  else
    record "mixer: $label" FAIL "$detail"
  fi
}

line_in_control_test() {
  local have_mute=0 have_volume=0

  amixer_has_full "$LINE_IN_MUTE_FULL" && have_mute=1
  amixer_has_full 'Line In Capture Volume' && have_volume=1

  if [ "$have_mute" -eq 0 ]; then
    record 'mixer: Rear RCA In Mute Switch present, inert volume absent' FAIL \
      "$LINE_IN_MUTE_FULL is missing"
  elif [ "$have_volume" -eq 1 ]; then
    record 'mixer: Rear RCA In Mute Switch present, inert volume absent' FAIL \
      'Line In Capture Volume is still exposed (71e1ef3 removed it)'
  else
    record 'mixer: Rear RCA In Mute Switch present, inert volume absent' PASS \
      "$LINE_IN_MUTE_FULL present; no Line In Capture Volume"
  fi
}

mic_monitor_used_test() {
  local full='Mic Monitor Used Since Power-up' val
  val=$(amixer -c "$CARD_ID" cget name="$full" 2>/dev/null \
    | sed -n 's/^  : values=//p' | head -n 1)

  if [ -z "$val" ]; then
    # The read-only "used since power-up" flag is an AE-9 control.  The ZxR
    # exposes Mic Monitor itself, but not this companion flag.
    record 'mixer: Mic Monitor used (read-only)' SKIP \
      "$full not exposed on the ZxR (AE-9-only control)"
  elif [ "$val" = '0' ] || [ "$val" = '1' ]; then
    record 'mixer: Mic Monitor used (read-only)' PASS \
      "$full reads $val"
  else
    record 'mixer: Mic Monitor used (read-only)' FAIL \
      "$full reads '$val' (not 0/1)"
  fi
}

restore_changed_test() {
  local i ctrl want got ok=1 detail=""
  restore_all

  for (( i=0; i<${#SAVED_ORDER[@]}; i++ )); do
    ctrl="${SAVED_ORDER[$i]}"
    want="${SAVED_VALS[$ctrl]}"
    got=$(read_ctrl_token "$ctrl")
    if [ "$got" != "$want" ]; then
      ok=0
      detail+="$ctrl='$got' (want '$want'); "
    fi
  done

  if [ "$ok" -eq 1 ]; then
    record 'mixer: restore all changed controls' PASS \
      "${#SAVED_ORDER[@]} controls restored"
  else
    record 'mixer: restore all changed controls' FAIL "$detail"
  fi
}

mixer_tests() {
  section 'Mixer controls'
  local ch

  read_all_controls_test
  expected_controls_test
  switch_cycle_test 'SBX'
  switch_cycle_test 'EQ'
  eq_preset_test
  output_select_test

  speaker_config_test
  for ch in 'Front L' 'Front R' 'Center' 'Sub' 'Rear L' 'Rear R'; do
    mono_value_cycle_test "Speaker Level $ch" \
      "Speaker Level $ch -12/0/+12 dB" -12 0 12
  done
  for ch in 'Front L' 'Front R' 'Center' 'Sub' 'Rear L' 'Rear R'; do
    mono_value_cycle_test "Speaker Distance $ch" \
      "Speaker Distance $ch 0/250/500 cm" 0 250 500
  done
  switch_cycle_test 'Bass Redirect' 'Bass Redirect Switch'
  mono_value_cycle_test 'Bass Redirect Crossover' \
    'Bass Redirect Crossover 10..1000 Hz' 10 90 1000
  switch_cycle_test 'Full-Range Front Speakers'
  switch_cycle_test 'Full-Range Rear Speakers'
  line_in_control_test
  switch_cycle_test "$LINE_IN_MUTE_CTL" "$LINE_IN_MUTE_FULL"
  switch_cycle_test 'Scout Mode'
  switch_cycle_test 'Mic Monitor' 'Mic Monitor Playback Switch'
  mic_monitor_used_test

  acm_gain_test
  restore_changed_test
}

# ---------------------------------------------------------------------------
# Capture
# ---------------------------------------------------------------------------
capture_one() {
  local dev="$1" fmt="$2" label="$3"
  local name log start end rc ms
  name="capture $label dev$dev 48000 Hz $fmt"
  log="$TEMP_DIR/arecord-dev$dev.log"

  if [ ! -d "/proc/asound/$CARD_ID/pcm${dev}c" ]; then
    record "$name" SKIP "pcm${dev}c not present"
    return
  fi
  if ! command -v arecord >/dev/null 2>&1; then
    record "$name" SKIP 'arecord not found'
    return
  fi

  start=$(date +%s%N)
  # 512-frame periods and a 4096-frame buffer fit both capture PCMs
  # (dev0 period 512..1024/buffer 1024..8192; dev2 period 512/buffer <=4096).
  timeout 12 arecord -q -D "hw:$CARD_ID,$dev" \
    --period-size=512 --buffer-size=4096 \
    -f "$fmt" -r 48000 -c 2 -d 1 /dev/null >"$log" 2>&1
  rc=$?
  end=$(date +%s%N)
  ms=$(( (end - start) / 1000000 ))

  if [ "$rc" -eq 0 ]; then
    record "$name" PASS \
      "1 s recorded to /dev/null (${ms} ms); signal not checked (no signal is not a failure)"
  elif [ "$rc" -eq 124 ]; then
    record "$name" SKIP 'arecord timed out after 12 s'
  else
    record "$name" SKIP "arecord rc=$rc: $(log_tail "$log")"
  fi
}

capture_tests() {
  section 'Capture'
  if [ "$AUDIO_OK" -ne 1 ]; then
    audio_skip_group \
      'capture ZxR ACM mic dev0 48000 Hz S16_LE' \
      'capture ZxR What U Hear dev2 48000 Hz S32_LE'
    return
  fi
  # dev0 accepts S16_LE and S32_LE at 48 kHz; dev2 (What U Hear) is S32_LE only.
  capture_one 0 'S16_LE' 'ZxR ACM mic'
  capture_one 2 'S32_LE' 'ZxR What U Hear'
}

# ---------------------------------------------------------------------------
# Line-in self-loop (DBpro RCA out -> DBpro RCA in)
# ---------------------------------------------------------------------------
linein_make_tone() {
  local path="$1"
  python3 - "$path" <<'PY'
import array
import math
import sys
import wave

path = sys.argv[1]
rate = 48000
seconds = 6
freq = 440.0
amp = 0.9
frames = rate * seconds
samples = array.array('h')
step = 2.0 * math.pi * freq / rate
fade = 200
for i in range(frames):
    if i < fade:
        env = i / fade
    elif i >= frames - fade:
        env = (frames - 1 - i) / fade
    else:
        env = 1.0
    v = int(32767 * amp * env * math.sin(step * i))
    samples.append(v)
    samples.append(v)
if sys.byteorder == 'big':
    samples.byteswap()
with wave.open(path, 'wb') as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(rate)
    w.writeframes(samples.tobytes())
PY
}

# Print "<RMS dBFS> <tone/noise ratio>" for the left channel of a WAV.
linein_wav_report() {
  python3 - "$1" <<'PY'
import math
import struct
import sys
import wave

with wave.open(sys.argv[1], 'rb') as w:
    channels = w.getnchannels()
    width = w.getsampwidth()
    rate = w.getframerate()
    raw = w.readframes(w.getnframes())
if width == 4:
    vals = struct.unpack("<%di" % (len(raw) // 4), raw)
    scale = 2147483648.0
elif width == 2:
    vals = struct.unpack("<%dh" % (len(raw) // 2), raw)
    scale = 32768.0
else:
    print("-999 0")
    raise SystemExit
x = [v / scale for v in vals[0::channels]]
if not x:
    print("-999 0")
    raise SystemExit
rms = math.sqrt(sum(v * v for v in x) / len(x))
db = 20.0 * math.log10(rms) if rms > 0 else -999.0

def goertzel(freq):
    n = len(x)
    k = int(0.5 + n * freq / rate)
    w = 2.0 * math.pi * k / n
    c = 2.0 * math.cos(w)
    s1 = s2 = 0.0
    for v in x:
        s0 = v + c * s1 - s2
        s2 = s1
        s1 = s0
    p = s1 * s1 + s2 * s2 - c * s1 * s2
    return math.sqrt(max(0.0, p)) / n

tone = goertzel(440.0)
noise = (goertzel(400.0) + goertzel(480.0)) / 2.0
ratio = tone / noise if noise > 0 else 0.0
print("%.1f %.3f" % (db, ratio))
PY
}

line_in_loop_test() {
  local name='line-in self-loop: Rear RCA In Mute drops and restores the tone'
  local tone="$TEMP_DIR/linein_tone.wav"
  local cap_on="$TEMP_DIR/linein_on.wav"
  local cap_off="$TEMP_DIR/linein_off.wav"
  local cap_back="$TEMP_DIR/linein_back.wav"
  local log_on="$TEMP_DIR/linein_on.log"
  local log_off="$TEMP_DIR/linein_off.log"
  local log_back="$TEMP_DIR/linein_back.log"
  local orig_out orig_cfg orig_master restore_master orig_mute cur
  local orig_lvl_l orig_lvl_r
  local pid rc_on rc_off rc_back play_rc
  local db_on ratio_on db_off db_back drop back_diff

  section 'Line-in self-loop (DBpro RCA in, dev6)'

  if [ "$AUDIO_OK" -ne 1 ]; then
    record "$name" SKIP "${AUDIO_SKIP_WHY:-PCM busy}"
    return
  fi
  if [ ! -d "/proc/asound/$CARD_ID/pcm${LINE_IN_PCM}c" ]; then
    record "$name" SKIP "pcm${LINE_IN_PCM}c not present"
    return
  fi
  if ! command -v aplay >/dev/null 2>&1 || \
     ! command -v arecord >/dev/null 2>&1; then
    record "$name" SKIP 'aplay/arecord not found'
    return
  fi
  if ! linein_make_tone "$tone"; then
    record "$name" SKIP 'could not generate the line-in tone'
    return
  fi

  orig_out=$(get_enum 'Output Select')
  orig_cfg=$(get_enum 'Speaker Config')
  orig_master=$(get_master_index)
  orig_mute=$(get_switch "$LINE_IN_MUTE_CTL")
  orig_lvl_l=$(get_mono_volume 'Speaker Level Front L')
  orig_lvl_r=$(get_mono_volume 'Speaker Level Front R')
  if [ -z "$orig_out" ] || [ -z "$orig_cfg" ] || [ -z "$orig_master" ] || \
     [ -z "$orig_mute" ]; then
    record "$name" FAIL 'cannot read Output Select / Speaker Config / Master / Rear RCA In Mute'
    return
  fi

  restore_master="$orig_master"
  [ "$restore_master" -gt "$MASTER_MAX_INDEX" ] && \
    restore_master="$MASTER_MAX_INDEX"
  save_ctrl 'Output Select' "$orig_out"
  save_ctrl 'Speaker Config' "$orig_cfg"
  save_ctrl 'Master' "$restore_master"
  save_ctrl "$LINE_IN_MUTE_CTL" "$orig_mute"

  # The RCA output must be the Speakers route and 2.0, otherwise the loop
  # is silent or 5.1 front-only and looks like a dead input.
  set_enum 'Output Select' 'Speakers'
  cur=$(get_enum 'Output Select')
  if [ "$cur" != 'Speakers' ]; then
    record "$name" FAIL "cannot select Speakers output (got '$cur')"
    set_enum 'Output Select' "$orig_out"
    return
  fi
  set_enum 'Speaker Config' '2.0'
  cur=$(get_enum 'Speaker Config')
  if [ "$cur" != '2.0' ]; then
    record "$name" FAIL "cannot select Speaker Config 2.0 (got '$cur')"
    set_enum 'Speaker Config' "$orig_cfg"
    set_enum 'Output Select' "$orig_out"
    return
  fi

  # Front L/R +12 dB helps the loop signal while Master stays at 30%.
  if [ -n "$orig_lvl_l" ] && [ -n "$orig_lvl_r" ]; then
    save_ctrl 'Speaker Level Front L' "$orig_lvl_l"
    save_ctrl 'Speaker Level Front R' "$orig_lvl_r"
    amixer_set_arg 'Speaker Level Front L' 12
    amixer_set_arg 'Speaker Level Front R' 12
  fi

  # 30% is the suite's safety maximum; a full-scale tone is still needed
  # because the safety cap is about -63 dB on the Master scale.
  if ! set_master_index "$MASTER_MAX_INDEX"; then
    record "$name" FAIL 'cannot set Master to the 30% safety maximum'
    [ -n "$orig_lvl_l" ] && amixer_set_arg 'Speaker Level Front L' "$orig_lvl_l"
    [ -n "$orig_lvl_r" ] && amixer_set_arg 'Speaker Level Front R' "$orig_lvl_r"
    set_enum 'Speaker Config' "$orig_cfg"
    set_enum 'Output Select' "$orig_out"
    return
  fi
  set_switch "$LINE_IN_MUTE_CTL" on      # on = unmuted

  aplay -q -D "hw:$CARD_ID,0" \
    --period-size=1024 --buffer-size=16384 "$tone" >/dev/null 2>&1 &
  pid=$!
  sleep 0.6

  timeout 12 arecord -q -D "hw:$CARD_ID,$LINE_IN_PCM" \
    -f S32_LE -c 2 -r 48000 -d 1 "$cap_on" >"$log_on" 2>&1
  rc_on=$?

  set_switch "$LINE_IN_MUTE_CTL" off     # off = muted by pin 0x11
  sleep 0.2
  timeout 12 arecord -q -D "hw:$CARD_ID,$LINE_IN_PCM" \
    -f S32_LE -c 2 -r 48000 -d 1 "$cap_off" >"$log_off" 2>&1
  rc_off=$?

  set_switch "$LINE_IN_MUTE_CTL" on      # unmute again
  sleep 0.2
  timeout 12 arecord -q -D "hw:$CARD_ID,$LINE_IN_PCM" \
    -f S32_LE -c 2 -r 48000 -d 1 "$cap_back" >"$log_back" 2>&1
  rc_back=$?

  if kill -0 "$pid" 2>/dev/null; then
    play_rc=0
    kill "$pid" 2>/dev/null
    wait "$pid" 2>/dev/null || true
  else
    wait "$pid" 2>/dev/null
    play_rc=$?
  fi

  set_switch "$LINE_IN_MUTE_CTL" "$orig_mute"
  set_master_index "$restore_master"
  [ -n "$orig_lvl_l" ] && amixer_set_arg 'Speaker Level Front L' "$orig_lvl_l"
  [ -n "$orig_lvl_r" ] && amixer_set_arg 'Speaker Level Front R' "$orig_lvl_r"
  set_enum 'Speaker Config' "$orig_cfg"
  set_enum 'Output Select' "$orig_out"

  if [ "$rc_on" -ne 0 ] || [ "$rc_off" -ne 0 ] || [ "$rc_back" -ne 0 ]; then
    record "$name" SKIP \
      "capture hw:$CARD_ID,$LINE_IN_PCM cannot start (on rc=$rc_on, muted rc=$rc_off, back rc=$rc_back): $(log_tail "$log_on")"
    return
  fi
  if [ "$play_rc" -ne 0 ]; then
    record "$name" SKIP "tone playback on dev0 failed (rc=$play_rc)"
    return
  fi
  if [ ! -s "$cap_on" ] || [ ! -s "$cap_off" ] || [ ! -s "$cap_back" ]; then
    record "$name" SKIP 'capture produced no WAV data'
    return
  fi

  read -r db_on ratio_on <<< "$(linein_wav_report "$cap_on")"
  read -r db_off _ <<< "$(linein_wav_report "$cap_off")"
  read -r db_back _ <<< "$(linein_wav_report "$cap_back")"

  # No 440 Hz tone at the input means there is no physical loopback cable.
  if ! awk -v r="$ratio_on" -v d="$db_on" \
       'BEGIN { exit !((r + 0) >= 4.0 && (d + 0) > -90.0) }'; then
    record "$name" SKIP \
      "no line-in self-loop signal (unmuted ${db_on} dBFS, tone/noise ${ratio_on}); connect front RCA out -> DBpro RCA in"
    return
  fi

  drop=$(awk -v a="$db_on" -v b="$db_off" 'BEGIN { printf "%.1f", a - b }')
  back_diff=$(awk -v a="$db_on" -v b="$db_back" \
    'BEGIN { d = a - b; if (d < 0) d = -d; printf "%.1f", d }')

  if awk -v d="$drop" 'BEGIN { exit !((d + 0) >= 20.0) }' && \
     awk -v d="$back_diff" 'BEGIN { exit !((d + 0) <= 6.0) }'; then
    record "$name" PASS \
      "unmuted ${db_on} dBFS, muted ${db_off} dBFS (drop ${drop} dB), back ${db_back} dBFS (${back_diff} dB from unmuted)"
  else
    record "$name" FAIL \
      "unmuted ${db_on} dBFS, muted ${db_off} dBFS (drop ${drop} dB), back ${db_back} dBFS (${back_diff} dB); expected >=20 dB drop and return within 6 dB"
  fi
}

# ---------------------------------------------------------------------------
# Optical
# ---------------------------------------------------------------------------
optical_test() {
  section 'Optical'
  local name='optical dev4 48000 Hz S16_LE'
  local wav

  if [ "$AUDIO_OK" -ne 1 ]; then
    record "$name" SKIP "${AUDIO_SKIP_WHY:-PCM busy}"
    return
  fi
  if [ ! -d "/proc/asound/$CARD_ID/pcm4p" ]; then
    record "$name" SKIP 'pcm4p not present'
    return
  fi
  if [ "$HAVE_WAVS" -ne 1 ]; then
    record "$name" SKIP 'no test WAV available'
    return
  fi

  wav=$(wav_path 48000 S16_LE)
  if [ ! -s "$wav" ]; then
    record "$name" SKIP "missing $wav"
    return
  fi

  play_wav 4 "$wav" 20

  if [ "$PLAY_RC" -ne 0 ]; then
    if [ "$PLAY_RC" -eq 124 ]; then
      record "$name" FAIL 'aplay timed out after 20 s'
    else
      # No optical sink / PCM cannot start: report the error, do not fail.
      record "$name" SKIP \
        "PCM cannot start (rc=$PLAY_RC): $(log_tail "$PLAY_LOG")"
    fi
    return
  fi

  if [ "$PLAY_MS" -lt 1500 ]; then
    record "$name" FAIL \
      "returned in ${PLAY_MS} ms (<1500 ms: DMA not running?)"
    return
  fi

  record "$name" PASS "${PLAY_MS} ms"
}

# ---------------------------------------------------------------------------
# Wave-2 tests: 600 ohm retention, pin invariants, Direct 192k, pin config
# ---------------------------------------------------------------------------
# Control-level invariant test: the guards that the wave-2 mute-ordering
# work must not break.  The ordering itself is not visible from the mixer
# (only the last value is), so this asserts the state-machine preconditions:
# 600 ohm only on Headphones, Direct Output stored outside Direct but only
# driving the relay inside it (review finding 7), same-value Direct writes
# accepted, and Output Select unchanged by a Direct Output change.
output_control_ordering_test() {
  local name='output: control-level ordering invariants (guards/no-op)'
  local orig_out orig_gain orig_master restore_master
  local cur before after dout ok=1 detail=""

  orig_out=$(ctl_cget_enum 'Output Select')
  orig_gain=$(ctl_cget_bool 'ACM 600 Ohm Gain')
  orig_master=$(ctl_cget_int 'Master Playback Volume')
  if [ -z "$orig_out" ] || [ -z "$orig_gain" ] || [ -z "$orig_master" ]; then
    record "$name" FAIL 'cannot read Output Select / ACM 600 Ohm Gain / Master'
    return
  fi
  restore_master="$orig_master"
  [ "$restore_master" -gt "$MASTER_MAX_INDEX" ] && \
    restore_master="$MASTER_MAX_INDEX"
  save_ctrl 'Output Select' "$orig_out"
  save_ctrl 'ACM 600 Ohm Gain' "$orig_gain"
  save_ctrl 'Master' "$restore_master"
  set_master_percent 20 || true

  set_enum 'Output Select' 'Speakers'
  if [ "$(ctl_cget_enum 'Output Select')" != 'Speakers' ]; then
    ok=0; detail+='cannot select Speakers; '
  else
    cur=$(ctl_cget_bool 'ACM 600 Ohm Gain')
    if amixer -c "$CARD_ID" cset name='ACM 600 Ohm Gain' on >/dev/null 2>&1
    then
      # A wave-2 "retain the requested load" implementation may accept and
      # store the request while Speakers is selected.  That is allowed; only
      # a rejected write that changes the value is a bug.
      after=$(ctl_cget_bool 'ACM 600 Ohm Gain')
      detail+="Speakers accepts the 600 ohm request (reads '$after'); "
    else
      after=$(ctl_cget_bool 'ACM 600 Ohm Gain')
      [ "$after" = "$cur" ] || {
        ok=0; detail+="rejected 600 ohm write changed '$cur'->'$after'; "
      }
    fi

    before=$(ctl_cget_enum 'Direct Output')
    # Review finding 7: alsactl restores this enum before Direct is
    # selected. The write must succeed and store the selection without
    # moving Output Select or touching the relay.
    if amixer -c "$CARD_ID" cset name='Direct Output' Headphones \
         >/dev/null 2>&1; then
      after=$(ctl_cget_enum 'Direct Output')
      [ "$after" = 'Headphones' ] || {
        ok=0
        detail+="accepted Direct Output outside Direct reads '$after' not 'Headphones'; "
      }
      [ "$(ctl_cget_enum 'Output Select')" = 'Speakers' ] || {
        ok=0
        detail+='Direct Output outside Direct changed Output Select; '
      }
      detail+="Direct Output accepted outside Direct and stored ('$after'); "
    else
      after=$(ctl_cget_enum 'Direct Output')
      ok=0
      detail+="Direct Output rejected outside Direct ('$before'->'$after'; finding 7 wants it accepted for alsactl restore); "
    fi
  fi

  set_enum 'Output Select' 'Direct Stereo'
  if [ "$(ctl_cget_enum 'Output Select')" != 'Direct Stereo' ]; then
    ok=0; detail+='cannot enter Direct Stereo; '
  else
    dout=$(ctl_cget_enum 'Direct Output')
    [ "$dout" = 'Speakers' ] || {
      ok=0; detail+="Direct from Speakers remembers '$dout'; "
    }
    if ! amixer -c "$CARD_ID" cset name='Direct Output' Speakers \
         >/dev/null 2>&1; then
      ok=0; detail+='Direct Output Speakers rejected inside Direct; '
    fi
    if ! amixer -c "$CARD_ID" cset name='Direct Output' Speakers \
         >/dev/null 2>&1; then
      ok=0; detail+='same-value Direct Output rejected; '
    fi
    [ "$(ctl_cget_enum 'Direct Output')" = 'Speakers' ] || {
      ok=0; detail+='same-value Direct Output changed; '
    }
    if ! amixer -c "$CARD_ID" cset name='Direct Output' Headphones \
         >/dev/null 2>&1; then
      ok=0; detail+='Direct Output Headphones rejected inside Direct; '
    fi
    [ "$(ctl_cget_enum 'Direct Output')" = 'Headphones' ] || {
      ok=0; detail+='Direct Output Headphones not read back; '
    }
    [ "$(ctl_cget_enum 'Output Select')" = 'Direct Stereo' ] || {
      ok=0; detail+='Direct Output changed Output Select; '
    }
  fi

  set_enum 'Output Select' "$orig_out"
  set_switch 'ACM 600 Ohm Gain' "$orig_gain"
  set_master_index "$restore_master"

  [ -z "$detail" ] && detail='guards hold; same-value Direct writes are no-ops'
  record "$name" "$([ "$ok" -eq 1 ] && printf PASS || printf FAIL)" "$detail"
}

six_hundred_ohm_persistence_test() {
  local name='output: 600 ohm requested load survives a Speakers round-trip'
  local orig_out orig_gain orig_master restore_master
  local on_speakers back_on back_off ok=1 detail=""

  orig_out=$(ctl_cget_enum 'Output Select')
  orig_gain=$(ctl_cget_bool 'ACM 600 Ohm Gain')
  orig_master=$(ctl_cget_int 'Master Playback Volume')
  if [ -z "$orig_out" ] || [ -z "$orig_gain" ] || [ -z "$orig_master" ]; then
    record "$name" FAIL \
      'cannot read Output Select / ACM 600 Ohm Gain / Master'
    return
  fi
  restore_master="$orig_master"
  [ "$restore_master" -gt "$MASTER_MAX_INDEX" ] && \
    restore_master="$MASTER_MAX_INDEX"
  save_ctrl 'Output Select' "$orig_out"
  save_ctrl 'ACM 600 Ohm Gain' "$orig_gain"
  save_ctrl 'Master' "$restore_master"

  if ! set_master_percent 20; then
    record "$name" FAIL 'cannot set Master to 20%'
    return
  fi

  # The relay is only writable on Headphones.  Start there and force the
  # requested load low, then high, so the round-trip is unambiguous.
  if ! set_enum 'Output Select' 'Headphones' || \
     [ "$(ctl_cget_enum 'Output Select')" != 'Headphones' ]; then
    record "$name" FAIL 'cannot select Headphones'
    set_master_index "$restore_master"
    return
  fi
  set_switch 'ACM 600 Ohm Gain' off
  set_switch 'ACM 600 Ohm Gain' on
  if [ "$(ctl_cget_bool 'ACM 600 Ohm Gain')" != 'on' ]; then
    record "$name" FAIL 'ACM 600 Ohm Gain did not turn on in Headphones'
    set_master_index "$restore_master"
    return
  fi

  if ! set_enum 'Output Select' 'Speakers' || \
     [ "$(ctl_cget_enum 'Output Select')" != 'Speakers' ]; then
    ok=0
    detail+='Speakers switch failed; '
  else
    pace
    on_speakers=$(ctl_cget_bool 'ACM 600 Ohm Gain')
    if ! set_enum 'Output Select' 'Headphones' || \
       [ "$(ctl_cget_enum 'Output Select')" != 'Headphones' ]; then
      ok=0
      detail+='Headphones return failed; '
    else
      pace
      back_on=$(ctl_cget_bool 'ACM 600 Ohm Gain')
      [ "$back_on" = 'on' ] || {
        ok=0
        detail+="load lost after round-trip (Headphones reads '$back_on'); "
      }
    fi
  fi

  # The requested-off state must also survive the round-trip (no stale on).
  if [ "$ok" -eq 1 ]; then
    set_switch 'ACM 600 Ohm Gain' off
    set_enum 'Output Select' 'Speakers'
    pace
    set_enum 'Output Select' 'Headphones'
    pace
    back_off=$(ctl_cget_bool 'ACM 600 Ohm Gain')
    [ "$back_off" = 'off' ] || {
      ok=0
      detail+="off request revived to '$back_off'; "
    }
  fi

  set_enum 'Output Select' "$orig_out"
  set_switch 'ACM 600 Ohm Gain' "$orig_gain"
  set_master_index "$restore_master"

  if [ -z "$detail" ]; then
    detail="on Speakers='${on_speakers:-?}', back on Headphones='${back_on:-?}', off stays '${back_off:-?}'"
  fi
  record_wave2 "$name" "$ok" "$detail"
}

# Read the debugfs state for Headphones / Speakers 2.0 / Speakers 5.1 and
# assert the final pin controls.  Ordering itself is not observable from
# "state" (it shows only the last value); this guards the invariants that
# the wave-2 mute-ordering and surround-mute work must preserve.
output_pin_invariants_test() {
  local name='output: Headphones/Speakers pin invariants (debugfs)'
  local orig_out orig_cfg text ok=1 detail=""

  if ! dbg_dir_resolve; then
    record "$name" SKIP 'debugfs card directory not found'
    return
  fi
  if ! sudo_ok; then
    record "$name" SKIP 'debugfs state is root-only (needs passwordless sudo)'
    return
  fi

  orig_out=$(ctl_cget_enum 'Output Select')
  orig_cfg=$(ctl_cget_enum 'Speaker Config')
  if [ -z "$orig_out" ] || [ -z "$orig_cfg" ]; then
    record "$name" FAIL 'cannot read Output Select / Speaker Config'
    return
  fi
  save_ctrl 'Output Select' "$orig_out"
  save_ctrl 'Speaker Config' "$orig_cfg"

  check_state() {
    local label="$1" txt="$2" want_out="$3" want_nid="$4"
    local want_front="$5" want_acm="$6" want_rear="$7"
    local got
    got=$(state_output_name "$txt")
    [ "$got" = "$want_out" ] || {
      ok=0; detail+="$label output='$got' (want $want_out); "
    }
    if [ "$want_nid" != '-' ]; then
      hex_eq "$(state_pb_nid "$txt")" "$want_nid" || {
        ok=0
        detail+="$label nid=$(state_pb_nid "$txt") (want $want_nid); "
      }
    fi
    hex_eq "$(state_pin_ctl "$txt" 0x0b)" "$want_front" || {
      ok=0
      detail+="$label front ctl=$(state_pin_ctl "$txt" 0x0b) (want $want_front); "
    }
    hex_eq "$(state_pin_ctl "$txt" 0x10)" "$want_acm" || {
      ok=0
      detail+="$label ACM ctl=$(state_pin_ctl "$txt" 0x10) (want $want_acm); "
    }
    hex_eq "$(state_pin_ctl "$txt" 0x11)" "$want_rear" || {
      ok=0
      detail+="$label rear ctl=$(state_pin_ctl "$txt" 0x11) (want $want_rear); "
    }
  }

  set_enum 'Output Select' 'Headphones'
  pace
  text=$(dbg_cat state)
  if [ -z "$text" ]; then
    ok=0; detail+='state unreadable; '
  else
    check_state 'Headphones' "$text" 'Headphones' '-' 0x0 0xc0 0x0
  fi

  set_enum 'Output Select' 'Speakers'
  set_enum 'Speaker Config' '2.0'
  pace
  text=$(dbg_cat state)
  [ -n "$text" ] && check_state 'Speakers 2.0' "$text" \
    'Speakers' '-' 0x40 0x0 0x0 || { ok=0; detail+='state unreadable (2.0); '; }

  set_enum 'Speaker Config' '5.1'
  pace
  text=$(dbg_cat state)
  [ -n "$text" ] && check_state 'Speakers 5.1' "$text" \
    'Speakers' '-' 0x40 0x40 0x40 || { ok=0; detail+='state unreadable (5.1); '; }

  set_enum 'Speaker Config' "$orig_cfg"
  set_enum 'Output Select' "$orig_out"

  [ -z "$detail" ] && detail='front/ACM/rear pin controls match each output'
  record "$name" "$([ "$ok" -eq 1 ] && printf PASS || printf FAIL)" "$detail"
}

# Pin-config defaults 0x0b..0x13: the wave-2 driver writes the INF
# [PinConfig.AddReg] values, so GET_CONFIG_DEFAULT must report them.
pin_config_defaults_test() {
  local name='priv: pin-config defaults 0x0b..0x13 match the INF'
  local nid resp out ok=1 detail=""
  local -A want=(
    [0x0b]=0x01047110 [0x0c]=0x414510f0 [0x0d]=0x014510f0
    [0x0e]=0x41c520f0 [0x0f]=0x0122711f [0x10]=0x01017111
    [0x11]=0x01017114 [0x12]=0x01a271f0 [0x13]=0x908700f0
  )

  if ! dbg_dir_resolve; then
    record "$name" SKIP 'debugfs card directory not found'
    return
  fi
  if ! sudo_ok; then
    record "$name" SKIP 'debugfs cmd is root-only (needs passwordless sudo)'
    return
  fi

  for nid in 0x0b 0x0c 0x0d 0x0e 0x0f 0x10 0x11 0x12 0x13; do
    out=$(dbg_verb 1 "$nid" 0xf1c 0)
    resp=$(printf '%s\n' "$out" | dbg_response_hex)
    if [ -z "$resp" ]; then
      ok=0
      detail+="$nid no-response; "
    elif ! hex_eq "$resp" "${want[$nid]}"; then
      ok=0
      detail+="$nid=$resp (want ${want[$nid]}); "
    fi
  done

  [ -z "$detail" ] && detail='all 9 pins report the INF values'
  record_wave2 "$name" "$ok" "$detail"
}

# Direct 192 kHz: the converter must be 0x06 and both the prepared and the
# converter stream format must be 0x1831 (48k*4, 24 valid bits in S32, 2ch).
# The GPIO read-back is recorded as evidence for the wave-2 pin-4/192K work.
direct_192k_debugfs_test() {
  local name='stream: Direct 192 kHz pin/clock readback (debugfs)'
  local orig_out wav st rate text psf gpio
  local out_name nid pb_fmt prep conv front acm
  local pid play_rc ok=1 detail="" orig_direct=""

  if [ "$AUDIO_OK" -ne 1 ]; then
    record "$name" SKIP "${AUDIO_SKIP_WHY:-PCM busy}"
    return
  fi
  if [ "$HAVE_EXTRA_WAVS" -ne 1 ]; then
    record "$name" SKIP 'long 192 kHz WAV unavailable'
    return
  fi
  if ! dbg_dir_resolve; then
    record "$name" SKIP 'debugfs card directory not found'
    return
  fi
  if ! sudo_ok; then
    record "$name" SKIP 'debugfs reads are root-only (needs passwordless sudo)'
    return
  fi

  wav="$TEMP_DIR/zxr_long_192000_S32_LE.wav"
  [ -s "$wav" ] || { record "$name" SKIP "missing $wav"; return; }

  orig_out=$(ctl_cget_enum 'Output Select')
  if [ -z "$orig_out" ]; then
    record "$name" FAIL 'cannot read Output Select'
    return
  fi
  save_ctrl 'Output Select' "$orig_out"
  set_enum 'Output Select' 'Direct Stereo'
  if [ "$(ctl_cget_enum 'Output Select')" != 'Direct Stereo' ]; then
    record "$name" FAIL 'cannot select Direct Stereo'
    set_enum 'Output Select' "$orig_out"
    return
  fi

  # The test checks the RCA Direct path; the remembered Direct Output may be
  # Headphones, which correctly drives ACM (0xc0) and not the front pin.
  orig_direct=$(ctl_cget_enum 'Direct Output')
  if [ -n "$orig_direct" ]; then
    save_ctrl 'Direct Output' "$orig_direct"
    set_enum 'Direct Output' 'Speakers' >/dev/null 2>&1 || true
  fi

  # Pre-warm sudo so the reads fit inside the 8 s stream.
  sudo -n true >/dev/null 2>&1 || true
  LC_ALL=C timeout 25 aplay -q -D "hw:$CARD_ID,0" \
    --period-size=1024 --buffer-size=16384 "$wav" \
    >"$TEMP_DIR/aplay-192k.log" 2>&1 &
  pid=$!

  for _ in $(seq 1 30); do
    st=$(pcm_state pcm0p)
    rate=$(pcm_hw_rate pcm0p)
    [ "$st" = 'RUNNING' ] && [ "$rate" = '192000' ] && break
    sleep 0.1
  done

  text=""
  psf=""
  gpio=""
  if [ "$st" = 'RUNNING' ] && [ "$rate" = '192000' ]; then
    text=$(dbg_cat state)
    psf=$(dbg_cat playback_stream_format)
    gpio=$(dbg_bar 2 0x320)
  fi

  wait "$pid" 2>/dev/null
  play_rc=$?
  # Restore the Direct Output selection: outside Direct the write is stored
  # (review finding 7) and drives the pin only if Direct is selected again.
  if [ -n "$orig_direct" ]; then
    set_enum 'Direct Output' "$orig_direct" >/dev/null 2>&1 || true
  fi
  set_enum 'Output Select' "$orig_out"

  if [ -z "$text" ]; then
    if [ "$st" = 'RUNNING' ] && [ "$rate" = '192000' ]; then
      record "$name" SKIP 'debugfs state unreadable while the stream ran'
    else
      record "$name" FAIL \
        "stream did not reach RUNNING 192k (state=${st:-?}, rate=${rate:-?})"
    fi
    return
  fi

  out_name=$(state_output_name "$text")
  nid=$(state_pb_nid "$text")
  pb_fmt=$(state_pb_format "$text")
  prep=$(printf '%s\n' "$psf" | sed -n 's/^prepared_format=//p' | head -n 1)
  conv=$(printf '%s\n' "$psf" | sed -n 's/^converter_format=//p' | head -n 1)
  front=$(state_pin_ctl "$text" 0x0b)
  acm=$(state_pin_ctl "$text" 0x10)

  [ "$out_name" = 'Direct Stereo' ] || { ok=0; detail+="output='$out_name'; "; }
  hex_eq "$nid" 0x06 || { ok=0; detail+="state nid='$nid'; "; }
  hex_eq "$pb_fmt" 0x1831 || { ok=0; detail+="state pb fmt='$pb_fmt'; "; }
  hex_eq "$prep" 0x1831 || { ok=0; detail+="prepared_format='$prep'; "; }
  hex_eq "$conv" 0x1831 || { ok=0; detail+="converter_format='$conv'; "; }
  hex_eq "$front" 0x40 || { ok=0; detail+="front ctl='$front'; "; }
  hex_eq "$acm" 0x0 || { ok=0; detail+="ACM ctl='$acm'; "; }

  gpio_detail="${gpio:-gpio-read-unavailable}"
  if [ "$ok" -eq 1 ]; then
    record "$name" PASS \
      "nid 0x06, prepared=converter=0x1831, front/ACM pins muted correctly, $gpio_detail, aplay rc=$play_rc"
  else
    record "$name" FAIL \
      "nid=$nid fmt=$pb_fmt prepared=$prep converter=$conv front=$front ACM=$acm ($detail); $gpio_detail"
  fi
}

# ---------------------------------------------------------------------------
# Fresh defaults (module reload with alsa-state stopped)
# ---------------------------------------------------------------------------
fresh_defaults_test() {
  # Review finding 5: the firmware/upstream full-range default is on/on.
  # The earlier off/off default sent 1.0 (redirect) to 0x96/0x1a..0x1c on
  # every speaker block, which a fresh 2.1 layout must not do.
  local n_bass='default: bass management (Full-Range on/on)'
  local n_cap='default: capture (+3 dB, mic +30 dB, capture on)'
  local n_lay='default: output/layout (Headphones, 2.0)'
  local state_file="$TEMP_DIR/zxr-pre-reload.state"
  local as_active=0 released_here=0 card_back=0 i
  local full_front full_rear cap_vol mic_gain cap_sw out_sel spk_cfg master
  local bass_ok cap_ok lay_ok detail

  section 'Fresh defaults (module reload)'

  if [ "$WITH_RELOAD" -ne 1 ]; then
    detail='needs --with-reload'
    record "$n_bass" SKIP "$detail"
    record "$n_cap" SKIP "$detail"
    record "$n_lay" SKIP "$detail"
    return
  fi
  if [ "$RELEASE_PW" -ne 1 ]; then
    detail='needs --release-pipewire (module unload needs the PCMs free)'
    record "$n_bass" SKIP "$detail"
    record "$n_cap" SKIP "$detail"
    record "$n_lay" SKIP "$detail"
    return
  fi
  if ! sudo_ok; then
    detail='needs passwordless sudo'
    record "$n_bass" SKIP "$detail"
    record "$n_cap" SKIP "$detail"
    record "$n_lay" SKIP "$detail"
    return
  fi
  if ! have_cmd alsactl; then
    detail='alsactl not found; cannot save/restore the mixer'
    record "$n_bass" SKIP "$detail"
    record "$n_cap" SKIP "$detail"
    record "$n_lay" SKIP "$detail"
    return
  fi

  # Snapshot only the ZxR card (never touch the AE-9).
  alsactl -f "$state_file" store "$CARD_ID" >/dev/null 2>&1 || \
    alsactl -f "$state_file" store >/dev/null 2>&1 || true

  restore_fresh() {
    # Put the udev restore rule back first: otherwise a later card change
    # event could replay the old saved state over our restore.
    restore_udev_rule || true
    if [ "$as_active" -eq 1 ]; then
      sudo -n systemctl start alsa-state >/dev/null 2>&1 || true
    fi
    if [ "$released_here" -eq 1 ]; then
      restore_pipewire
    fi
    # Snapshot last: alsa-state/PipeWire may apply their own saved state on
    # start, and the pre-test values must win.
    if [ -s "$state_file" ]; then
      alsactl -f "$state_file" restore "$CARD_ID" >/dev/null 2>&1 || true
    fi
  }

  # Neutralise the udev restore rule for the reload window.  Moving the
  # file (rather than editing it) is reversible and keeps its contents.
  if ! udev_move_rule_aside; then
    detail="cannot neutralise the udev restore rule: $UDEV_RULE_ERROR"
    record "$n_bass" SKIP "$detail"
    record "$n_cap" SKIP "$detail"
    record "$n_lay" SKIP "$detail"
    restore_fresh
    return
  fi
  printf '  note: moved %s aside for the reload window\n' "$UDEV_RULE_ORIG"

  if systemctl is-active --quiet alsa-state >/dev/null 2>&1; then
    as_active=1
    sudo -n systemctl stop alsa-state >/dev/null 2>&1 || as_active=0
  fi
  if [ "$PW_STOPPED" -eq 0 ]; then
    release_pipewire && released_here=1
  fi
  sleep 0.5
  if ! audio_available; then
    detail="PCMs still busy: $AUDIO_BUSY_REASON"
    record "$n_bass" SKIP "$detail"
    record "$n_cap" SKIP "$detail"
    record "$n_lay" SKIP "$detail"
    restore_fresh
    return
  fi

  if ! sudo -n modprobe -r "$EXPECTED_MODULE" >/dev/null 2>&1; then
    detail='modprobe -r failed (module busy)'
    record "$n_bass" SKIP "$detail"
    record "$n_cap" SKIP "$detail"
    record "$n_lay" SKIP "$detail"
    restore_fresh
    return
  fi
  if ! sudo -n modprobe "$EXPECTED_MODULE" >/dev/null 2>&1; then
    detail='modprobe failed after unload'
    record "$n_bass" SKIP "$detail"
    record "$n_cap" SKIP "$detail"
    record "$n_lay" SKIP "$detail"
    restore_fresh
    return
  fi
  # Let udev finish the (now rule-less) change event before reading controls.
  sudo -n udevadm settle --timeout=5 >/dev/null 2>&1 || true

  for i in $(seq 1 90); do
    if [ -d "/proc/asound/$CARD_ID/pcm0p" ]; then
      card_back=1
      break
    fi
    sleep 1
  done
  if [ "$card_back" -ne 1 ]; then
    detail='card did not return within 90 s'
    record "$n_bass" SKIP "$detail"
    record "$n_cap" SKIP "$detail"
    record "$n_lay" SKIP "$detail"
    restore_fresh
    return
  fi
  sleep 1

  full_front=$(ctl_cget_bool 'Full-Range Front Speakers')
  full_rear=$(ctl_cget_bool 'Full-Range Rear Speakers')
  cap_vol=$(ctl_cget_int 'Capture Volume')
  mic_gain=$(ctl_cget_int 'Mic Gain Capture Volume')
  cap_sw=$(ctl_cget_bool 'Capture Switch')
  out_sel=$(ctl_cget_enum 'Output Select')
  spk_cfg=$(ctl_cget_enum 'Speaker Config')
  master=$(ctl_cget_int 'Master Playback Volume')

  bass_ok=0
  [ "$full_front" = 'on' ] && [ "$full_rear" = 'on' ] && bass_ok=1
  record_wave2 "$n_bass" "$bass_ok" \
    "Full-Range front='${full_front:-?}' rear='${full_rear:-?}' (firmware/upstream default on; review finding 5)"

  cap_ok=0
  [ "$cap_vol" = '93' ] && [ "$mic_gain" = '3' ] && \
    [ "$cap_sw" = 'on' ] && cap_ok=1
  record_wave2 "$n_cap" "$cap_ok" \
    "Capture='${cap_vol:-?}' Mic Gain='${mic_gain:-?}' switch='${cap_sw:-?}' (Windows +3 dB and +30 dB)"

  lay_ok=0
  [ "$out_sel" = 'Headphones' ] && [ "$spk_cfg" = '2.0' ] && \
    [ "$master" = '54' ] && lay_ok=1
  if [ "$lay_ok" -eq 1 ]; then
    record "$n_lay" PASS \
      "Headphones, 2.0, Master index 54; moved aside $UDEV_RULE_ORIG for the reload"
  else
    record "$n_lay" FAIL \
      "Output Select='${out_sel:-?}' Speaker Config='${spk_cfg:-?}' Master=${master:-?}"
  fi

  restore_fresh
}

wave2_control_tests() {
  section 'Output control (wave 2)'
  output_control_ordering_test
  six_hundred_ohm_persistence_test
}

wave2_debugfs_tests() {
  section 'Debugfs contracts (wave 2)'
  output_pin_invariants_test
  pin_config_defaults_test
  direct_192k_debugfs_test
}

# ---------------------------------------------------------------------------
# Master safety
# ---------------------------------------------------------------------------
ensure_master_safe() {
  section 'Safety'
  local pct
  pct=$(get_master_percent)
  if [ -z "$pct" ]; then
    record 'Master safety cap (<= 30%)' SKIP 'cannot read Master'
    return
  fi

  if [ "$pct" -gt 30 ]; then
    save_master
    if set_master_percent 20; then
      record 'Master safety cap (<= 30%)' PASS \
        "lowered from ${pct}% to 20%; original was above 30%, final restore is capped at 30%"
    else
      record 'Master safety cap (<= 30%)' FAIL \
        "could not lower Master from ${pct}%"
    fi
  else
    record 'Master safety cap (<= 30%)' PASS "Master at ${pct}%"
  fi
}

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
summary() {
  section 'Summary'
  local i pass=0 fail=0 skip=0 d color

  printf '  %-6s %-58s %s\n' 'STAT' 'TEST' 'DETAIL'
  printf '  %-6s %-58s %s\n' '------' '----------------------------------------------------------' '------'

  for i in "${!R_NAME[@]}"; do
    case "${R_STATUS[$i]}" in
      PASS) pass=$((pass + 1)); color="$C_GREEN" ;;
      FAIL) fail=$((fail + 1)); color="$C_RED" ;;
      SKIP) skip=$((skip + 1)); color="$C_YELLOW" ;;
      *)    color="" ;;
    esac
    d="${R_DETAIL[$i]}"
    if [ ${#d} -gt 100 ]; then
      d="${d:0:97}..."
    fi
    printf '  %s%-6s%s %-58s %s\n' \
      "$color" "${R_STATUS[$i]}" "$C_RESET" "${R_NAME[$i]}" "$d"
  done

  printf '\n  Totals: %d PASS, %d FAIL, %d SKIP  (%d tests)\n' \
    "$pass" "$fail" "$skip" "${#R_NAME[@]}"

  if [ "$fail" -gt 0 ]; then
    printf '  %sRESULT: FAIL%s (exit 1)\n' "$C_RED" "$C_RESET"
    return 1
  fi
  printf '  %sRESULT: PASS%s\n' "$C_GREEN" "$C_RESET"
  return 0
}

# ---------------------------------------------------------------------------
# Cleanup
# ---------------------------------------------------------------------------
cleanup() {
  local rc=$?
  trap - EXIT INT TERM

  # If the run was interrupted after moving the udev restore rule aside,
  # put it back before anything else.  Idempotent.
  if [ "$UDEV_RULE_MOVED" -eq 1 ]; then
    restore_udev_rule || true
  fi

  # Bring the user audio stack back before touching the mixer, so the final
  # restore is the last writer.  Idempotent.
  if [ "$PW_STOPPED" -eq 1 ]; then
    restore_pipewire
  fi

  # Restore any mixer value that may still be changed.  Idempotent.
  if [ "$CARD_OK" -eq 1 ] && [ "$DRY_RUN" -eq 0 ] && [ -n "$CARD_NUM" ]; then
    restore_all
  fi

  if [ -n "$TEMP_DIR" ] && [ -d "$TEMP_DIR" ]; then
    if [ "$KEEP_TEMP" -eq 1 ]; then
      printf '\nTemp files kept in: %s\n' "$TEMP_DIR"
    else
      rm -rf -- "$TEMP_DIR"
    fi
  fi
  exit "$rc"
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
main() {
  parse_args "$@"

  printf '%s\n' '============================================================'
  printf ' Sound Blaster ZxR test suite (%s)\n' "$SCRIPT_NAME"
  printf ' driver: %s\n' "$EXPECTED_DRIVER"
  printf ' card id: %s\n' "$CARD_ID"
  printf ' date: %s\n' "$(date -Is 2>/dev/null || date)"
  if [ "$DRY_RUN" -eq 1 ]; then
    printf ' mode: dry run (no audio device needed)\n'
  elif [ "$CONTROL_ONLY" -eq 1 ]; then
    printf ' mode: control-only (every PCM test is skipped)\n'
  fi
  printf '%s\n' '============================================================'

  TEMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/zxr-testsuite.XXXXXX") || {
    printf 'Cannot create a temporary directory\n' >&2
    exit 1
  }
  trap cleanup EXIT INT TERM

  if ! preflight; then
    record 'audio tests' SKIP 'preflight failed'
    summary
    exit $?
  fi
  CARD_OK=1

  generate_wavs || true
  generate_extra_wavs || true

  if [ "$DRY_RUN" -eq 1 ]; then
    section 'Dry run'
    printf '  Skipping playback, direct clock switch, mixer, capture, line-in and optical tests (--dry-run).\n'
  else
    ensure_master_safe
    audio_gate
    wave2_control_tests
    playback_dev0_tests
    playback_dev1_tests
    direct_clock_switch_test
    mixer_tests
    capture_tests
    line_in_loop_test
    optical_test
    wave2_debugfs_tests
    fresh_defaults_test
    restore_all
  fi

  summary
  exit $?
}

# Allow the functions above to be sourced by test harnesses without running
# the whole suite.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  main "$@"
fi
