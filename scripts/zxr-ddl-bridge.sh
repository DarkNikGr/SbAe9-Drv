#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (c) 2026 3xHelix
#
# zxr-ddl-bridge.sh -- user-space 6-channel What U Hear -> S/PDIF AC-3/DTS.
#
# This is the Linux user-space equivalent of the *signal path* Windows uses
# for Dolby Digital Live / DTS Connect, not a copy of Creative's feature:
#
#   Windows: 6-ch What U Hear (48 kHz, FL FR FC LFE RL RR)
#              -> licensed CTDDLEnc.dll / CTDTSIEn.dll (CPU encoder)
#              -> S/PDIF endpoint as IEC 61937.
#   Here:    hw:ZxR,2 (6 ch S32_LE 48 kHz)
#              -> FFmpeg/libavcodec `ac3` or `dca` encoder (CPU, already on
#                 the system; no codec is bundled with this script)
#              -> IEC 61937 via FFmpeg's `spdif` muxer
#              -> hw:ZxR,5 (the ZxR's non-audio/passthrough PCM).
#
# It is *not* Creative Dolby Digital Live and *not* DTS Connect.  It is not
# licensed, certified or endorsed by Dolby Laboratories or DTS, Inc., and it
# makes no Dolby/DTS certification claim.  "Dolby", "Dolby Digital", "DTS"
# and "DTS Connect" are trademarks of their owners; they are named only to
# describe the bitstream format/compatibility.
#
# The ZxR's PCM 4 and PCM 5 share one DMA descriptor and converter, so only
# one of them can be open at a time.  PCM 5 is used because the driver marks
# its stream non-audio automatically (docs/ZXR.md, "DBpro optical playback");
# PCM 4 stays a normal PCM stream.
#
# Usage:
#   zxr-ddl-bridge.sh check [options]
#   zxr-ddl-bridge.sh start [options]
#   zxr-ddl-bridge.sh stop
#   zxr-ddl-bridge.sh status
#   zxr-ddl-bridge.sh foreground [options]   # used by --start
#   zxr-ddl-bridge.sh dry-run [options]      # print the exact commands
#   zxr-ddl-bridge.sh --help
#
# Options:
#   --card ID             ALSA card id (default: ZxR; env ZXR_CARD_ID)
#   --capture-dev DEV     capture PCM (default: hw:$CARD,2)
#   --playback-dev DEV    playback PCM (default: hw:$CARD,5)
#   --codec ac3|dts       AC-3 (default) or DTS
#   --bitrate RATE        e.g. 640k / 1411k (default: 640k AC-3, 1411k DTS)
#   --period FRAMES       capture period in frames (default: 128 = 3072 B)
#   --buffer FRAMES       capture ring in frames (default: 512 = 12 KiB)
#   --out-period FRAMES   playback period in frames (default: 512 = 2048 B)
#   --out-buffer FRAMES   playback ring in frames (default: 2048 = 8 KiB)
#   --pidfile PATH        override the pid file
#   --logfile PATH        override the log file
#   --verbose             more FFmpeg/arecord/aplay output
#
# All period/buffer sizes are in *frames*, matching aplay/arecord
# --period-size/--buffer-size.  The capture side is 6 ch x S32 (24 bytes per
# frame); the playback side is the S/PDIF carrier, 2 ch x S16 (4 bytes per
# frame).  The merged ZxR driver advertises 256 B..4096 B periods in 128-byte
# steps; the defaults below fit and keep the capture side at 2.67 ms/period.
#
# `check` is read-only: it reads /proc/asound/<card>/pcm* and never opens a
# PCM.  `start` refuses to run when one of the two PCMs is already busy.
set -u

PROG=${0##*/}
CARD_ID=${ZXR_CARD_ID:-ZxR}
CODEC=ac3
BITRATE=
CAPTURE_DEV=
PLAYBACK_DEV=
CAP_PERIOD=128
CAP_BUFFER=512
OUT_PERIOD=512
OUT_BUFFER=2048
PIDFILE=
LOGFILE=
STATEFILE=
VERBOSE=0
USE_SETSID=0

ACTION=

say()  { printf '%s\n' "$*"; }
warn() { printf '%s: %s\n' "$PROG" "$*" >&2; }
die()  { warn "$*"; exit 1; }

have() { command -v "$1" >/dev/null 2>&1; }

usage() {
	# Print the comment block after the shebang, without the leading "# ".
	sed -n '/^# zxr-ddl-bridge\.sh/,/^set -u$/p' "$0" |
		sed '$d' | sed 's/^# \{0,1\}//'
}

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
default_runtime_dir() {
	if [ -n "${ZXR_DDL_RUNTIME_DIR:-}" ]; then
		printf '%s\n' "$ZXR_DDL_RUNTIME_DIR"
	elif [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -d "$XDG_RUNTIME_DIR" ]; then
		printf '%s/zxr-ddl-bridge\n' "$XDG_RUNTIME_DIR"
	elif [ "$(id -u)" -eq 0 ]; then
		printf '/run/zxr-ddl-bridge\n'
	else
		printf '/tmp/zxr-ddl-bridge-%s\n' "$(id -u)"
	fi
}

set_paths() {
	local dir

	dir=$(default_runtime_dir)
	[ -n "$PIDFILE" ]   || PIDFILE="$dir/zxr-ddl-bridge.pid"
	[ -n "$LOGFILE" ]   || LOGFILE="$dir/zxr-ddl-bridge.log"
	STATEFILE=${PIDFILE%.pid}.state
}

# The fallback runtime directory is under /tmp, where another user could
# plant a symlink or a directory of theirs. Create it private, or refuse.
# Only a directory this run created is chmodded: an existing one is already
# ours by the ownership check, and its mode is not ours to change.
ensure_runtime_dir() {
	local dir=$1 owner created=0

	[ -n "$dir" ] || die "cannot determine a runtime directory"
	[ -L "$dir" ] && die "runtime directory $dir is a symlink; refusing"
	if [ ! -e "$dir" ]; then
		(umask 077; mkdir -p -- "$dir") || die "cannot create $dir"
		created=1
	fi
	[ -L "$dir" ] && die "runtime directory $dir became a symlink; refusing"
	[ -d "$dir" ] || die "runtime path $dir is not a directory"
	owner=$(stat -c %u -- "$dir" 2>/dev/null) ||
		die "cannot stat runtime directory $dir"
	[ "$owner" = "$(id -u)" ] ||
		die "runtime directory $dir is owned by uid $owner, not $(id -u)"
	if [ "$created" = 1 ]; then
		chmod 700 "$dir" 2>/dev/null ||
			die "cannot make $dir private"
	fi
}

# An overridden --pidfile/--logfile can live in a shared directory (/tmp,
# /var/log): create it private when missing, but never chmod one that is
# already there, so e.g. --logfile /tmp/x.log does not make /tmp 0700.
ensure_parent_dir() {
	local file=$1 dir

	dir=$(dirname -- "$file")
	[ -n "$dir" ] || die "cannot determine the directory of $file"
	[ -L "$dir" ] && die "directory $dir is a symlink; refusing"
	if [ ! -e "$dir" ]; then
		(umask 077; mkdir -p -- "$dir") || die "cannot create $dir"
	fi
	[ -L "$dir" ] && die "directory $dir became a symlink; refusing"
	[ -d "$dir" ] || die "path $dir is not a directory"
	[ -w "$dir" ] || die "directory $dir is not writable"
}

# ---------------------------------------------------------------------------
# Card / PCM inspection -- read-only, no PCM is opened
# ---------------------------------------------------------------------------
card_present() {
	[ -d "/proc/asound/$CARD_ID" ]
}

pcm_node() {	# DEVICE capture|playback -> pcm node name, or empty
	local dev=$1 dir=$2 card num

	case "$dev" in
	hw:*,[0-9]*) ;;
	*) return 1 ;;
	esac
	card=${dev#hw:}
	card=${card%%,*}
	num=${dev##*,}
	num=${num%%[!0-9]*}
	[ -n "$num" ] || return 1
	# Only the default $CARD_ID is inspected; a custom card is checked by
	# the caller, but the node still lives under /proc/asound/<card>.
	if [ "$card" = "$CARD_ID" ]; then
		printf 'pcm%s%s\n' "$num" "$([ "$dir" = capture ] && echo c || echo p)"
	else
		return 1
	fi
}

pcm_state() {	# pcm node -> "closed", "RUNNING", ... or "missing"
	local node=$1

	[ -d "/proc/asound/$CARD_ID/$node" ] || { printf 'missing\n'; return; }
	sed -n '1{s/^state: //;p;}' \
		"/proc/asound/$CARD_ID/$node/sub0/status" 2>/dev/null ||
		printf 'unknown\n'
}

pcm_busy() {	# pcm node -> 0 when it exists and is not closed
	local st

	st=$(pcm_state "$1")
	[ "$st" != closed ] && [ "$st" != missing ]
}

node_label() {	# node -> human label
	case "$1" in
	pcm2c) printf 'PCM 2 capture (What U Hear, 6 ch)' ;;
	pcm5p) printf 'PCM 5 playback (S/PDIF passthrough)' ;;
	*)     printf '%s' "$1" ;;
	esac
}

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
normalize_bitrate() {
	local b=$1

	b=${b%k}
	b=${b%K}
	case "$b" in
	''|*[!0-9]*) die "invalid --bitrate '$1' (use e.g. 640k or 1411k)" ;;
	esac
	case "$CODEC" in
	ac3)
		if [ "$b" -lt 96 ] || [ "$b" -gt 640 ]; then
			die "AC-3 bitrate must be 96..640 kbit/s (got ${b}k)"
		fi
		;;
	dts)
		if [ "$b" -lt 192 ] || [ "$b" -gt 1411 ]; then
			# >1411k needs a DTS period that no longer has room for
			# the IEC 61937 preamble; FFmpeg then emits a bare DTS
			# frame.  Refuse rather than produce a questionable
			# bitstream.
			die "DTS bitrate must be 192..1411 kbit/s (got ${b}k)"
		fi
		;;
	esac
	printf '%s\n' "$b"
}

resolve_config() {
	[ -n "$CAPTURE_DEV" ]  || CAPTURE_DEV="hw:$CARD_ID,2"
	[ -n "$PLAYBACK_DEV" ] || PLAYBACK_DEV="hw:$CARD_ID,5"
	if [ -z "$BITRATE" ]; then
		case "$CODEC" in
		ac3) BITRATE=640 ;;
		dts) BITRATE=1411 ;;
		esac
	fi
	BITRATE=$(normalize_bitrate "$BITRATE") || exit 1
}

validate_numbers() {
	case "$CAP_PERIOD" in ''|*[!0-9]*) die "--period must be a positive integer" ;; esac
	case "$CAP_BUFFER" in ''|*[!0-9]*) die "--buffer must be a positive integer" ;; esac
	case "$OUT_PERIOD" in ''|*[!0-9]*) die "--out-period must be a positive integer" ;; esac
	case "$OUT_BUFFER" in ''|*[!0-9]*) die "--out-buffer must be a positive integer" ;; esac

	local cap_bytes=$((CAP_PERIOD * 24)) out_bytes=$((OUT_PERIOD * 4))

	if [ "$CAP_PERIOD" -le 0 ] || [ "$OUT_PERIOD" -le 0 ]; then
		die "periods must be positive"
	fi
	if [ "$cap_bytes" -lt 256 ] || [ "$cap_bytes" -gt 4096 ] ||
	   [ $((cap_bytes % 128)) -ne 0 ]; then
		die "capture period is ${cap_bytes} B; the ZxR accepts 256..4096 B in 128-B steps (6 ch S32 = 24 B/frame)"
	fi
	if [ "$out_bytes" -lt 256 ] || [ "$out_bytes" -gt 4096 ] ||
	   [ $((out_bytes % 128)) -ne 0 ]; then
		die "playback period is ${out_bytes} B; the ZxR accepts 256..4096 B in 128-B steps (2 ch S16 = 4 B/frame)"
	fi
	if [ "$CAP_BUFFER" -lt $((2 * CAP_PERIOD)) ]; then
		die "capture buffer must be at least 2 periods"
	fi
	if [ $((CAP_BUFFER * 24)) -gt 131072 ]; then
		die "capture buffer exceeds the 128 KiB ZxR ring"
	fi
	if [ "$OUT_BUFFER" -lt $((2 * OUT_PERIOD)) ]; then
		die "playback buffer must be at least 2 periods"
	fi
	if [ $((OUT_BUFFER * 4)) -gt 131072 ]; then
		die "playback buffer exceeds the 128 KiB ZxR ring"
	fi
	# One AC-3 burst is 6144 B (1536 stereo frames); a smaller ring makes
	# aplay split every burst.  It can work, but it is a needless underrun
	# risk for a 32 ms codec frame.
	if [ "$CODEC" = ac3 ] && [ $((OUT_BUFFER * 4)) -lt 6144 ]; then
		die "AC-3 needs a playback ring of at least 6144 B (1536 frames)"
	fi
}

# ---------------------------------------------------------------------------
# Checks
# ---------------------------------------------------------------------------
check_all() {
	local fail=0 line

	resolve_config
	validate_numbers

	if ! card_present; then
		warn "card '$CARD_ID' is not in /proc/asound (set --card or ZXR_CARD_ID)"
		fail=1
	else
		say "check: card '$CARD_ID' present"
	fi

	local cap_node pb_node
	cap_node=$(pcm_node "$CAPTURE_DEV" capture) || cap_node=
	pb_node=$(pcm_node "$PLAYBACK_DEV" playback) || pb_node=
	if [ -n "$cap_node" ]; then
		if [ -d "/proc/asound/$CARD_ID/$cap_node" ]; then
			say "check: $CAPTURE_DEV -> $cap_node ($(node_label "$cap_node")), state $(pcm_state "$cap_node")"
		else
			warn "$CAPTURE_DEV -> $cap_node is not registered"
			fail=1
		fi
	else
		warn "capture device '$CAPTURE_DEV' does not look like hw:<card>,<device>; not checking a /proc node"
	fi
	if [ -n "$pb_node" ]; then
		if [ -d "/proc/asound/$CARD_ID/$pb_node" ]; then
			say "check: $PLAYBACK_DEV -> $pb_node ($(node_label "$pb_node")), state $(pcm_state "$pb_node")"
		else
			warn "$PLAYBACK_DEV -> $pb_node is not registered"
			fail=1
		fi
	else
		warn "playback device '$PLAYBACK_DEV' does not look like hw:<card>,<device>; not checking a /proc node"
	fi

	for tool in ffmpeg arecord aplay; do
		if have "$tool"; then
			say "check: $tool found ($(command -v "$tool"))"
		else
			warn "$tool not found"
			fail=1
		fi
	done
	have ffprobe || warn "ffprobe not found (only needed by tests, not by the bridge)"

	if have ffmpeg; then
		line=$(ffmpeg -hide_banner -encoders 2>/dev/null |
			awk '$2 == "ac3" {print; exit}')
		if [ -n "$line" ]; then
			say "check: ffmpeg ac3 encoder:${line#*ac3}"
		else
			warn "ffmpeg has no 'ac3' encoder"
			fail=1
		fi
		line=$(ffmpeg -hide_banner -encoders 2>/dev/null |
			awk '$2 == "dca" {print; exit}')
		if [ -n "$line" ]; then
			say "check: ffmpeg dca encoder:${line#*dca} (experimental; uses -strict -2)"
		else
			warn "ffmpeg has no 'dca' encoder; DTS is unavailable"
			[ "$CODEC" = dts ] && fail=1
		fi
		line=$(ffmpeg -hide_banner -formats 2>/dev/null |
			awk '$2 == "spdif" {print; exit}')
		if [ -n "$line" ]; then
			say "check: ffmpeg spdif muxer (IEC 61937) present"
		else
			warn "ffmpeg has no 'spdif' muxer"
			fail=1
		fi
		# Do not run an encode here: check must stay quick and must not
		# touch a PCM.  The offline test covers the actual bitstream.
	fi

	say "check: capture ${CAP_PERIOD} frames/period (${CAP_PERIOD}*24 = $((CAP_PERIOD * 24)) B), ${CAP_BUFFER} frames ring"
	say "check: playback ${OUT_PERIOD} frames/period (${OUT_PERIOD}*4 = $((OUT_PERIOD * 4)) B), ${OUT_BUFFER} frames ring"
	say "check: PCMs were not opened (read-only /proc/asound inspection)"
	if [ "$fail" -ne 0 ]; then
		warn "check failed"
		return 1
	fi
	return 0
}

# ---------------------------------------------------------------------------
# Pipeline
# ---------------------------------------------------------------------------
ffmpeg_args() {
	local loglevel=warning enc=ac3
	[ "$CODEC" = dts ] && enc=dca
	[ "$VERBOSE" -eq 1 ] && loglevel=info
	printf '%s\n' \
		-hide_banner -loglevel "$loglevel" -nostdin \
		-f s32le -ar 48000 -ac 6 -channel_layout 5.1 -i pipe:0 \
		-c:a "$enc"
	if [ "$CODEC" = dts ]; then
		printf '%s\n' -strict -2 -b:a "${BITRATE}k"
	else
		printf '%s\n' -b:a "${BITRATE}k"
	fi
	printf '%s\n' -flush_packets 1 -f spdif pipe:1
}

pipeline_text() {
	local cap=(arecord -q -D "$CAPTURE_DEV" -t raw -f S32_LE -c 6 -r 48000
		--period-size="$CAP_PERIOD" --buffer-size="$CAP_BUFFER" -)
	local play=(aplay -q -D "$PLAYBACK_DEV" -t raw -f S16_LE -c 2 -r 48000
		--period-size="$OUT_PERIOD" --buffer-size="$OUT_BUFFER" -)
	local enc=(ffmpeg $(ffmpeg_args))

	printf 'capture:  %s\n' "${cap[*]}"
	printf 'encoder:  %s\n' "${enc[*]}"
	printf 'playback: %s\n' "${play[*]}"
}

run_foreground() {
	local rc

	resolve_config
	validate_numbers

	if ! card_present; then
		die "card '$CARD_ID' is not in /proc/asound"
	fi

	say "$(date '+%F %T') zxr-ddl-bridge: ${CODEC} ${BITRATE}k, $CAPTURE_DEV -> $PLAYBACK_DEV"
	say "$(date '+%F %T') zxr-ddl-bridge: not Creative DDL/DTS Connect; using ffmpeg $CODEC + spdif"

	# shellcheck disable=SC2317
	stop_children() {
		pkill -TERM -P "$$" 2>/dev/null || true
		sleep 0.2
		pkill -KILL -P "$$" 2>/dev/null || true
	}
	trap 'stop_children' EXIT
	trap 'exit 130' INT
	trap 'exit 143' TERM

	set -o pipefail
	arecord -q -D "$CAPTURE_DEV" -t raw -f S32_LE -c 6 -r 48000 \
		--period-size="$CAP_PERIOD" --buffer-size="$CAP_BUFFER" - |
		ffmpeg $(ffmpeg_args) |
		aplay -q -D "$PLAYBACK_DEV" -t raw -f S16_LE -c 2 -r 48000 \
			--period-size="$OUT_PERIOD" --buffer-size="$OUT_BUFFER" -
	rc=$?
	if [ "$rc" -ne 0 ]; then
		warn "pipeline exited with status $rc"
	fi
	return "$rc"
}

# ---------------------------------------------------------------------------
# Daemon control
# ---------------------------------------------------------------------------
read_pid() {
	[ -r "$PIDFILE" ] || return 1
	local pid
	pid=$(sed -n '1p' "$PIDFILE" 2>/dev/null)
	case "$pid" in ''|*[!0-9]*) return 1 ;; esac
	printf '%s\n' "$pid"
}

# A pid from the file is only ours if it is still the foreground bridge.
is_bridge_pid() {
	local pid=$1 arg saw_script=0 saw_foreground=0
	local -a args

	[ "$pid" -gt 1 ] || return 1
	[ -r "/proc/$pid/cmdline" ] || return 1
	mapfile -d '' -t args < "/proc/$pid/cmdline" 2>/dev/null || return 1
	for arg in "${args[@]}"; do
		case ${arg##*/} in
		"$PROG"|zxr-ddl-bridge|zxr-ddl-bridge.sh) saw_script=1 ;;
		esac
		[ "$arg" = foreground ] && saw_foreground=1
	done
	[ "$saw_script" = 1 ] && [ "$saw_foreground" = 1 ]
}

is_running() {
	local pid
	pid=$(read_pid) || return 1
	is_bridge_pid "$pid"
}

start_daemon() {
	local pid rtdir piddir logdir logline

	resolve_config
	validate_numbers
	check_all || exit 1

	if is_running; then
		die "already running (pid $(read_pid))"
	fi

	local cap_node pb_node
	cap_node=$(pcm_node "$CAPTURE_DEV" capture) || cap_node=
	pb_node=$(pcm_node "$PLAYBACK_DEV" playback) || pb_node=
	if [ -n "$cap_node" ] && pcm_busy "$cap_node"; then
		die "$cap_node is $(pcm_state "$cap_node"); stop the app/PipeWire stream first"
	fi
	if [ -n "$pb_node" ] && pcm_busy "$pb_node"; then
		die "$pb_node is $(pcm_state "$pb_node"); suspend the optical sink or stop the app first"
	fi

	rtdir=$(default_runtime_dir)
	piddir=$(dirname -- "$PIDFILE")
	logdir=$(dirname -- "$LOGFILE")
	if [ "$piddir" = "$rtdir" ] || [ "$logdir" = "$rtdir" ]; then
		ensure_runtime_dir "$rtdir"
	fi
	ensure_parent_dir "$PIDFILE"
	ensure_parent_dir "$LOGFILE"
	: > "$LOGFILE" || die "cannot write $LOGFILE"

	logline=$(date '+%F %T')
	printf '%s zxr-ddl-bridge: starting %s %sk -> %s\n' \
		"$logline" "$CODEC" "$BITRATE" "$PLAYBACK_DEV" >> "$LOGFILE"

	if have setsid; then
		USE_SETSID=1
		setsid "$0" foreground \
			--card "$CARD_ID" \
			--capture-dev "$CAPTURE_DEV" \
			--playback-dev "$PLAYBACK_DEV" \
			--codec "$CODEC" \
			--bitrate "${BITRATE}k" \
			--period "$CAP_PERIOD" --buffer "$CAP_BUFFER" \
			--out-period "$OUT_PERIOD" --out-buffer "$OUT_BUFFER" \
			>>"$LOGFILE" 2>&1 </dev/null &
	else
		nohup "$0" foreground \
			--card "$CARD_ID" \
			--capture-dev "$CAPTURE_DEV" \
			--playback-dev "$PLAYBACK_DEV" \
			--codec "$CODEC" \
			--bitrate "${BITRATE}k" \
			--period "$CAP_PERIOD" --buffer "$CAP_BUFFER" \
			--out-period "$OUT_PERIOD" --out-buffer "$OUT_BUFFER" \
			>>"$LOGFILE" 2>&1 </dev/null &
	fi
	pid=$!
	printf '%s\n' "$pid" > "$PIDFILE"
	{
		printf 'pid=%s\n' "$pid"
		printf 'codec=%s\n' "$CODEC"
		printf 'bitrate=%s\n' "$BITRATE"
		printf 'capture=%s\n' "$CAPTURE_DEV"
		printf 'playback=%s\n' "$PLAYBACK_DEV"
		printf 'setsid=%s\n' "$USE_SETSID"
		printf 'started=%s\n' "$(date '+%F %T')"
	} > "$STATEFILE"

	sleep 0.4
	if ! kill -0 "$pid" 2>/dev/null; then
		rm -f "$PIDFILE" "$STATEFILE"
		warn "bridge exited immediately; log:"
		tail -n 20 "$LOGFILE" >&2 2>/dev/null || true
		exit 1
	fi
	say "started zxr-ddl-bridge pid $pid ($CODEC ${BITRATE}k, $CAPTURE_DEV -> $PLAYBACK_DEV)"
	say "log: $LOGFILE"
}

stop_daemon() {
	local pid i child_mode=0

	if ! pid=$(read_pid); then
		say "zxr-ddl-bridge is not running (no pid file)"
		rm -f "$STATEFILE" 2>/dev/null || true
		return 0
	fi
	if [ "$pid" -le 1 ]; then
		warn "refusing to signal pid $pid"
		return 1
	fi
	if ! kill -0 "$pid" 2>/dev/null; then
		say "zxr-ddl-bridge is not running (stale pid $pid)"
		rm -f "$PIDFILE" "$STATEFILE"
		return 0
	fi
	if ! is_bridge_pid "$pid"; then
		warn "pid $pid is not the zxr-ddl-bridge; not signalling"
		rm -f "$PIDFILE" "$STATEFILE"
		return 0
	fi

	if [ -r "$STATEFILE" ]; then
		child_mode=$(sed -n 's/^setsid=//p' "$STATEFILE" | head -n 1)
		case "$child_mode" in 0|1) ;; *) child_mode=0 ;; esac
	fi
	if [ "$child_mode" -eq 1 ]; then
		# --start used setsid, so the pid is the session/process-group
		# leader and the group contains arecord, ffmpeg and aplay.
		kill -TERM -- "-$pid" 2>/dev/null || kill -TERM "$pid" 2>/dev/null
	else
		# Without setsid we must not signal an arbitrary process group:
		# kill the wrapper and its direct children only.
		pkill -TERM -P "$pid" 2>/dev/null || true
		kill -TERM "$pid" 2>/dev/null || true
	fi
	for i in $(seq 1 50); do
		kill -0 "$pid" 2>/dev/null || break
		sleep 0.1
	done
	if kill -0 "$pid" 2>/dev/null; then
		warn "pid $pid did not stop; sending SIGKILL"
		if [ "$child_mode" -eq 1 ]; then
			kill -KILL -- "-$pid" 2>/dev/null || kill -KILL "$pid" 2>/dev/null
		else
			pkill -KILL -P "$pid" 2>/dev/null || true
			kill -KILL "$pid" 2>/dev/null || true
		fi
	fi
	rm -f "$PIDFILE" "$STATEFILE"
	say "stopped zxr-ddl-bridge"
}

status_daemon() {
	local pid cap_node pb_node rc=3

	resolve_config
	if pid=$(read_pid) && is_bridge_pid "$pid"; then
		say "zxr-ddl-bridge: running (pid $pid)"
		rc=0
	else
		say "zxr-ddl-bridge: stopped"
	fi
	if [ -r "$STATEFILE" ]; then
		say "state:"
		sed 's/^/  /' "$STATEFILE"
	fi
	if card_present; then
		cap_node=$(pcm_node "$CAPTURE_DEV" capture) || cap_node=
		pb_node=$(pcm_node "$PLAYBACK_DEV" playback) || pb_node=
		[ -n "$cap_node" ] && say "$cap_node: $(pcm_state "$cap_node")"
		[ -n "$pb_node" ] && say "$pb_node: $(pcm_state "$pb_node")"
	else
		say "card '$CARD_ID': not present"
	fi
	return "$rc"
}

# ---------------------------------------------------------------------------
# Argument parsing
# ---------------------------------------------------------------------------
set_action() {
	[ -n "$ACTION" ] && die "only one action is allowed (already: $ACTION)"
	ACTION=$1
}

while [ $# -gt 0 ]; do
	case "$1" in
	-h|--help|help) usage; exit 0 ;;
	--version) say "zxr-ddl-bridge 1.0"; exit 0 ;;
	check|--check) set_action check ;;
	start|--start) set_action start ;;
	stop|--stop) set_action stop ;;
	status|--status) set_action status ;;
	foreground|--foreground) set_action foreground ;;
	dry-run|--dry-run) set_action dry-run ;;
	--card) [ $# -ge 2 ] || die "--card needs an id"; CARD_ID=$2; shift ;;
	--capture-dev) [ $# -ge 2 ] || die "--capture-dev needs a device"; CAPTURE_DEV=$2; shift ;;
	--playback-dev) [ $# -ge 2 ] || die "--playback-dev needs a device"; PLAYBACK_DEV=$2; shift ;;
	--codec) [ $# -ge 2 ] || die "--codec needs ac3 or dts"; CODEC=$2; shift ;;
	--bitrate) [ $# -ge 2 ] || die "--bitrate needs a value"; BITRATE=$2; shift ;;
	--period) [ $# -ge 2 ] || die "--period needs frames"; CAP_PERIOD=$2; shift ;;
	--buffer) [ $# -ge 2 ] || die "--buffer needs frames"; CAP_BUFFER=$2; shift ;;
	--out-period) [ $# -ge 2 ] || die "--out-period needs frames"; OUT_PERIOD=$2; shift ;;
	--out-buffer) [ $# -ge 2 ] || die "--out-buffer needs frames"; OUT_BUFFER=$2; shift ;;
	--pidfile) [ $# -ge 2 ] || die "--pidfile needs a path"; PIDFILE=$2; shift ;;
	--logfile) [ $# -ge 2 ] || die "--logfile needs a path"; LOGFILE=$2; shift ;;
	--verbose|-v) VERBOSE=1 ;;
	--) shift; break ;;
	*) die "unknown argument '$1' (see --help)" ;;
	esac
	shift
done

case "$CODEC" in
ac3|dts) ;;
*) die "--codec must be ac3 or dts (got '$CODEC')" ;;
esac

set_paths

[ -n "$ACTION" ] || { usage; exit 0; }

case "$ACTION" in
check)
	check_all
	;;
start)
	start_daemon
	;;
stop)
	stop_daemon
	;;
status)
	status_daemon
	;;
foreground)
	run_foreground
	;;
dry-run)
	resolve_config
	validate_numbers
	pipeline_text
	;;
esac
