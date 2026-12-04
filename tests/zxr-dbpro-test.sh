#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# ZxR DBpro capture test: preflight, debugfs DBpro counters, a PCM 6
# prepare/open attempt, and the driver log around it.
#
# The DBpro capture PCMs (PCM 3 optical-in, PCM 6 line-in) are registered
# only when the DBpro was present at probe (STATESTS bit 2). If it was
# absent at probe they are not registered at all; if it was present but
# asleep they exist and prepare calls creative_zxr_dbpro_ready(), which
# wakes it or returns -ENODEV. That is the behaviour this script measures.
#
# This script NEVER invokes sudo.  Commands that need root (reading the
# 0400 debugfs "state" file, rtcwake, modprobe) are printed for you to run.
# It is meant to be run as the desktop user.
#
#   ./zxr-dbpro-test.sh                     one-shot check (PCM 6)
#   ./zxr-dbpro-test.sh --both              PCM 6 and PCM 3
#   ./zxr-dbpro-test.sh --expect absent     success only if prepare says -ENODEV
#   ./zxr-dbpro-test.sh --release-pipewire  stop the user PipeWire units for
#                                           the test and start them again
#   ./zxr-dbpro-test.sh --phase before      snapshot + print the suspend plan
#   ./zxr-dbpro-test.sh --phase after       wait for the resume log, compare,
#                                           then run the PCM 6 check
#   ./zxr-dbpro-test.sh --dry-run           print what would happen; touch no
#                                           PCM and stop no service
#
# The debugfs "state" file is mode 0400 (root only).  The script captures it
# when it can (root, or a readable --state-file).  Otherwise it prints the
# exact "sudo cat ..." command; run that, then pass the file back with
# --state-file (and --state-file-after for the after snapshot).  Without it,
# the rest of the test still runs and the log comparison is skipped.
#
# Exit status: 0 test ran and matched --expect; 1 environment/test failure
# or a mismatch; 2 usage error.  --dry-run always exits 0.

set -u
set -o pipefail

PROG=${0##*/}
DRIVER=snd-hda-codec-creative-ae9
MOD_SYS=/sys/module/snd_hda_codec_creative_ae9
DBG_ROOT=/sys/kernel/debug
SESSION=${ZXR_DBPRO_SESSION:-/tmp/zxr-dbpro-test}

DRY=0
BOTH=0
RELEASE_PW=0
SECS=1
PHASE=single
EXPECT=any
PLAN=suspend
WAIT_CARD=0
WAIT_RESUME=45
STATE_FILE=
STATE_FILE_AFTER=
LOGDIR=

CARD=
CARD_ID=
CARD_SYS=
BDF=
DBGSTATE=
DBG_MOUNTED=0
MOD_LOADED=0
MOD_ZXR=
START_EPOCH=$(date +%s)
DMESG_SINCE=$START_EPOCH
MARK_EPOCH=
RUN_DIR=
PCM6_AVAIL_BEFORE=
PCM6_OWNER_BEFORE=
PCM_OWNER=
PCM6_STATE=blocked
PCM3_STATE=skipped
PW_STOPPED=()
PW_STARTED=0
RESULT_TEXT=

usage() {
	sed -n '2,34p' "$0" | sed 's/^# \{0,1\}//'
	exit "${1:-2}"
}

while [ $# -gt 0 ]; do
	case "$1" in
	--dry-run) DRY=1 ;;
	--both) BOTH=1 ;;
	--release-pipewire) RELEASE_PW=1 ;;
	--seconds)
		[ $# -ge 2 ] || usage
		SECS=$2; shift
		case "$SECS" in ''|*[!0-9]*|0) echo "$PROG: --seconds needs a positive integer" >&2; exit 2 ;; esac
		;;
	--phase)
		[ $# -ge 2 ] || usage
		PHASE=$2; shift
		case "$PHASE" in single|before|after) ;; *) echo "$PROG: --phase single|before|after" >&2; exit 2 ;; esac
		;;
	--expect)
		[ $# -ge 2 ] || usage
		EXPECT=$2; shift
		case "$EXPECT" in any|present|absent) ;; *) echo "$PROG: --expect any|present|absent" >&2; exit 2 ;; esac
		;;
	--plan)
		[ $# -ge 2 ] || usage
		PLAN=$2; shift
		case "$PLAN" in suspend|reload|absence) ;; *) echo "$PROG: --plan suspend|reload|absence" >&2; exit 2 ;; esac
		;;
	--wait-card)
		[ $# -ge 2 ] || usage
		WAIT_CARD=$2; shift
		case "$WAIT_CARD" in ''|*[!0-9]*) echo "$PROG: --wait-card needs seconds" >&2; exit 2 ;; esac
		;;
	--wait-resume)
		[ $# -ge 2 ] || usage
		WAIT_RESUME=$2; shift
		case "$WAIT_RESUME" in ''|*[!0-9]*) echo "$PROG: --wait-resume needs seconds" >&2; exit 2 ;; esac
		;;
	--state-file)
		[ $# -ge 2 ] || usage
		STATE_FILE=$2; shift
		;;
	--state-file-after)
		[ $# -ge 2 ] || usage
		STATE_FILE_AFTER=$2; shift
		;;
	--log-dir)
		[ $# -ge 2 ] || usage
		LOGDIR=$2; shift
		;;
	-h|--help) usage 0 ;;
	*) echo "$PROG: unknown option: $1 (see --help)" >&2; exit 2 ;;
	esac
	shift
done

say() { printf '%s\n' "$*"; }
sec() { printf '\n== %s ==\n' "$*"; }
warn() { printf '%s: warning: %s\n' "$PROG" "$*" >&2; }
die() { printf '%s: %s\n' "$PROG" "$*" >&2; exit 2; }
have() { command -v "$1" >/dev/null 2>&1; }

note() {	# important findings, also kept in summary.txt
	if [ -n "${SUMMARY:-}" ]; then
		printf '%s\n' "$*" | tee -a "$SUMMARY"
	else
		printf '%s\n' "$*"
	fi
}

is_num() {
	case "$1" in ''|*[!0-9]*) return 1 ;; *) return 0 ;; esac
}

# ----------------------------------------------------------------------
# find the ZxR card and the PCI device behind it
# ----------------------------------------------------------------------
find_card() {
	local c id drv exact="" any=""
	CARD= CARD_ID= CARD_SYS=
	for c in /sys/class/sound/card[0-9]*; do
		[ -r "$c/id" ] || continue
		id=$(cat "$c/id" 2>/dev/null) || continue
		drv=$(basename "$(readlink -f "$c/device/driver" 2>/dev/null)" 2>/dev/null) || drv=
		[ "$drv" = "$DRIVER" ] || continue
		case "$id" in
		*[Zz][Xx][Rr]*) any=$c ;;
		esac
		[ "$id" = "ZxR" ] && exact=$c
	done
	CARD_SYS=${exact:-$any}
	[ -n "$CARD_SYS" ] || return 1
	CARD=${CARD_SYS##*card}
	CARD_ID=$(cat "$CARD_SYS/id" 2>/dev/null) || CARD_ID=
	BDF=$(basename "$(readlink -f "$CARD_SYS/device" 2>/dev/null)" 2>/dev/null) || BDF=
	DBGSTATE="$DBG_ROOT/$BDF/state"
	return 0
}

pcm_info() {
	printf '/proc/asound/card%s/pcm%sc/info' "$CARD" "$1"
}
pcm_status() {
	printf '/proc/asound/card%s/pcm%sc/sub0/status' "$CARD" "$1"
}
pcm_present() { [ -r "$(pcm_info "$1")" ]; }
pcm_name() { sed -n 's/^name: //p' "$(pcm_info "$1")" 2>/dev/null | head -n1; }
pcm_avail() { sed -n 's/^subdevices_avail: //p' "$(pcm_info "$1")" 2>/dev/null | head -n1; }

pcm_owner() {	# prints the owner PID, or nothing
	local st
	st=$(pcm_status "$1")
	[ -r "$st" ] && sed -n 's/^owner_pid[[:space:]]*:[[:space:]]*//p' "$st" 2>/dev/null | head -n1
}

pcm_busy() {
	local owner avail
	owner=$(pcm_owner "$1")
	case "$owner" in ''|-1) ;; *) PCM_OWNER=$owner; return 0 ;; esac
	avail=$(pcm_avail "$1")
	[ "${avail:-1}" = "0" ]
}

pcm_holder_text() {
	local n=$1
	if have fuser; then
		fuser -v "/dev/snd/pcmC${CARD}D${n}c" 2>&1 | grep -v '^ *USER' || true
	fi
}

print_state_hint() {	# tag, destination
	local tag=$1 dst=$2 opt=--state-file
	[ "$tag" = after ] && opt=--state-file-after
	if [ -n "$DBGSTATE" ]; then
		if [ "$(id -u)" = 0 ]; then
			say "  cat $DBGSTATE > $dst"
		else
			say "  sudo cat $DBGSTATE > $dst"
			say "  # then: $PROG $opt $dst"
			say "  # if your umask makes it unreadable: sudo chmod 0644 $dst"
		fi
	else
		say "  # PCI address unknown; cannot name the debugfs state file"
	fi
	if [ "$DBG_MOUNTED" != 1 ]; then
		say "  # debugfs is not mounted: sudo mount -t debugfs none $DBG_ROOT"
	fi
	say "  # state is 0400: only root (or a readable --state-file) can read it."
}

# ----------------------------------------------------------------------
# state snapshots
# ----------------------------------------------------------------------
state_summary() {
	local f=$1
	grep -E '^(codecs|DBpro):' "$f" 2>/dev/null | sed 's/^/  /'
}

state_counters() {
	sed -n 's/^DBpro: wakes \([0-9][0-9]*\), gone\/failed \([0-9][0-9]*\), hotplug \([0-9][0-9]*\).*/\1 \2 \3/p' "$1" 2>/dev/null | head -n1
}

state_codecs() {
	sed -n 's/^codecs: STATESTS \([^,]*\), mask \([^,]*\), identified \([^,]*\).*/\1 \2 \3/p' "$1" 2>/dev/null | head -n1
}

get_state() {	# tag, optional source file
	local tag=$1 src=${2:-$DBGSTATE} dst
	dst="$SESSION/state-$tag.txt"
	if [ -n "$src" ] && [ -r "$src" ]; then
		if cat "$src" > "$dst" 2>/dev/null; then
			note "state-$tag: captured ($(wc -l < "$dst") lines) from $src"
			state_summary "$dst" | tee -a "${SUMMARY:-/dev/null}"
			return 0
		fi
	fi
	if [ "$DRY" = 1 ]; then
		note "state-$tag: dry-run; would read ${src:-<no state path>}"
		print_state_hint "$tag" "$dst"
		return 1
	fi
	note "state-$tag: NOT captured (debugfs state is root-only or absent)"
	print_state_hint "$tag" "$dst"
	return 1
}

compare_state() {
	local b="$SESSION/state-before.txt" a="$SESSION/state-after.txt"
	local bw bg bh aw ag ah bss bm bi ass am ai
	local dw dg dh

	if [ ! -r "$b" ] || [ ! -r "$a" ]; then
		note "state comparison: skipped (need both readable snapshots)"
		return 0
	fi

	bw= bg= bh=; aw= ag= ah=
	read -r bw bg bh <<<"$(state_counters "$b")"
	read -r aw ag ah <<<"$(state_counters "$a")"
	if ! is_num "$bw" || ! is_num "$aw"; then
		note "state comparison: DBpro counter line missing or unparsable"
		return 0
	fi

	note "DBpro counters: wakes $bw -> $aw, gone/failed $bg -> $ag, hotplug $bh -> $ah"
	dw=$((aw - bw)); dg=$((ag - bg)); dh=$((ah - bh))

	if [ "$aw" -lt "$bw" ] || [ "$ag" -lt "$bg" ] || [ "$ah" -lt "$bh" ]; then
		note "  counters went backwards: the driver was reloaded/re-probed (expected for the module-reload test)"
	else
		[ "$dw" -ne 0 ] && note "  wakes: +$dw successful DBpro wake/identify path(s) (probe, resume or capture prepare)"
		[ "$dg" -ne 0 ] && note "  gone/failed: +$dg failed DBpro check(s) (absence, unplug or a failed wake/ID)"
		[ "$dh" -ne 0 ] && note "  hotplug: +$dh STATESTS bit adopted for a DBpro that appeared after probe"
	fi

	bss= bm= bi=; ass= am= ai=
	read -r bss bm bi <<<"$(state_codecs "$b")"
	read -r ass am ai <<<"$(state_codecs "$a")"
	[ -n "${bss:-}" ] && [ -n "${ass:-}" ] &&
		note "codecs: STATESTS $bss -> $ass, mask $bm -> $am, identified $bi -> $ai"
}

# ----------------------------------------------------------------------
# PCM 6 / PCM 3 prepare test
# ----------------------------------------------------------------------
classify_capture() {	# rc, logfile
	local rc=$1 log=$2
	if [ "$rc" -eq 0 ]; then
		echo present
	elif grep -qF 'prepare error: No such device' "$log"; then
		echo absent
	elif grep -qF 'audio open error: No such device' "$log"; then
		echo card-gone
	elif grep -qF 'Device or resource busy' "$log"; then
		echo busy
	elif grep -qF 'audio open error: No such file or directory' "$log"; then
		echo no-pcm
	elif [ "$rc" -eq 124 ]; then
		echo timeout
	else
		echo error
	fi
}

capture_pcm() {	# device number; sets PCM_STATE / PCM_LOG
	local n=$1 dev log
	dev="hw:$CARD,$n"
	log="$RUN_DIR/capture-pcm$n.txt"
	local rc

	PCM_LOG=$log
	if [ "$DRY" = 1 ]; then
		say "would run: LC_ALL=C timeout --foreground 15 arecord -D $dev -f S32_LE -c 2 -r 48000 -d $SECS -t raw /dev/null"
		PCM_STATE=dry-run
		return 0
	fi

	if ! have arecord; then
		PCM_STATE=no-arecord
		note "PCM $n: arecord not found; cannot test prepare"
		return 0
	fi

	: > "$log"
	if have timeout; then
		LC_ALL=C timeout --foreground 15 \
			arecord -D "$dev" -f S32_LE -c 2 -r 48000 -d "$SECS" \
			-t raw /dev/null >>"$log" 2>&1
	else
		LC_ALL=C \
			arecord -D "$dev" -f S32_LE -c 2 -r 48000 -d "$SECS" \
			-t raw /dev/null >>"$log" 2>&1
	fi
	rc=$?
	PCM_STATE=$(classify_capture "$rc" "$log")

	case "$PCM_STATE" in
	present)
		note "PCM $n ($dev): open+prepare+capture succeeded -> DBpro present and ready"
		;;
	absent)
		note "PCM $n ($dev): open succeeded, prepare returned -ENODEV (No such device) -> DBpro absent or not ready"
		;;
	busy)
		note "PCM $n ($dev): busy (-EBUSY); another process still holds it"
		;;
	no-pcm)
		note "PCM $n ($dev): no such PCM device (not registered on this controller)"
		;;
	card-gone)
		note "PCM $n ($dev): card/PCM disappeared at open (-ENODEV at open)"
		;;
	timeout)
		note "PCM $n ($dev): timed out; capture did not finish"
		;;
	*)
		note "PCM $n ($dev): unexpected result (arecord rc=$rc)"
		;;
	esac
	sed -n '1,12p' "$log" | sed 's/^/  /' | tee -a "${SUMMARY:-/dev/null}"
}

# ----------------------------------------------------------------------
# optional: stop the user's PipeWire for the duration of the test
# ----------------------------------------------------------------------
release_pipewire() {
	local u
	PW_STOPPED=()
	[ "$RELEASE_PW" = 1 ] || return 0
	if ! have systemctl; then
		warn "--release-pipewire: systemctl not found"
		return 0
	fi
	for u in pipewire.socket pipewire-pulse.socket pipewire.service pipewire-pulse.service wireplumber.service; do
		systemctl --user is-active --quiet "$u" 2>/dev/null && PW_STOPPED+=("$u")
	done
	if [ ${#PW_STOPPED[@]} -eq 0 ]; then
		say "PipeWire user units are not active; nothing to stop"
		return 0
	fi
	if [ "$DRY" = 1 ]; then
		say "would run: systemctl --user stop ${PW_STOPPED[*]}"
		PW_STOPPED=()
		return 0
	fi
	say "Stopping the user audio stack for the test: ${PW_STOPPED[*]}"
	if systemctl --user stop "${PW_STOPPED[@]}" 2>/dev/null; then
		PW_STARTED=1
	else
		warn "could not stop PipeWire; leaving it alone"
		PW_STOPPED=()
		return 0
	fi
	# Give WirePlumber/PipeWire a moment to close the capture streams.
	local i
	for i in 1 2 3 4 5; do
		pcm_busy 6 || break
		pcm_busy 3 || break
		sleep 1
	done
}

restore_pipewire() {
	[ ${#PW_STOPPED[@]} -gt 0 ] || return 0
	if [ "$DRY" = 1 ]; then
		return 0
	fi
	say "Restarting the user audio stack: ${PW_STOPPED[*]}"
	if ! systemctl --user start "${PW_STOPPED[@]}" 2>/dev/null; then
		warn "could not restart: ${PW_STOPPED[*]}"
		say "  run: systemctl --user start ${PW_STOPPED[*]}"
	fi
	PW_STOPPED=()
}

# ----------------------------------------------------------------------
# kernel log, without root (journalctl) or with dmesg if permitted
# ----------------------------------------------------------------------
record_logs() {
	local win="$RUN_DIR/kernel-window.txt"
	local filt="$RUN_DIR/kernel-zxr-window.txt"
	local boot="$RUN_DIR/kernel-zxr-boot.txt"
	local got=0

	if have journalctl; then
		if journalctl -k --since "@$DMESG_SINCE" --no-pager > "$win" 2>/dev/null; then
			got=1
		fi
		journalctl -k -b --no-pager 2>/dev/null |
			grep -Ei 'ZxR|DBpro|STATESTS|creative[-_]ae9|codec 2' > "$boot" 2>/dev/null || true
	fi
	if [ "$got" = 0 ] && have dmesg; then
		if dmesg > "$win" 2>/dev/null; then
			got=1
		fi
	fi

	if [ "$got" = 1 ]; then
		grep -Ei 'ZxR|DBpro|STATESTS|creative[-_]ae9|codec 2|ENODEV|No such device' \
			"$win" > "$filt" 2>/dev/null || true
		note "kernel log: $(wc -l < "$win") lines since the test started, $([ -s "$filt" ] && wc -l < "$filt" || echo 0) ZxR/DBpro lines"
		if [ -s "$filt" ]; then
			sed -n '1,60p' "$filt" | sed 's/^/  /' | tee -a "${SUMMARY:-/dev/null}"
		else
			note "  no new ZxR/DBpro line in the window (the driver is silent when an absent DBpro fails prepare; the state counters move instead)"
		fi
	else
		note "kernel log: not readable as this user (dmesg restricted and no journal access)"
		say "  run: journalctl -k --since '@$DMESG_SINCE' --no-pager | grep -Ei 'ZxR|DBpro|STATESTS'"
		say "  or:  sudo dmesg | grep -Ei 'ZxR|DBpro|STATESTS'"
	fi
}

# ----------------------------------------------------------------------
# wait helpers for the after-suspend/reload phase
# ----------------------------------------------------------------------
wait_for_resume_log() {
	[ "$PHASE" = after ] || return 0
	[ "$WAIT_RESUME" -gt 0 ] || return 0
	[ "$DRY" = 1 ] && return 0
	local end=$((SECONDS + WAIT_RESUME)) since=${MARK_EPOCH:-$START_EPOCH}
	say "Waiting up to ${WAIT_RESUME}s for the ZxR resume/reload log..."
	if ! have journalctl; then
		sleep 5
		return 0
	fi
	while [ "$SECONDS" -lt "$end" ]; do
		if journalctl -k --since "@$since" --no-pager 2>/dev/null |
			grep -qE 'ZxR: (.*(configured|playback unavailable)|HDA/codec probe failed|resume failure)'; then
			say "  resume/reload bring-up line seen"
			return 0
		fi
		sleep 2
	done
	warn "no resume/reload bring-up line within ${WAIT_RESUME}s; continuing with the checks"
}

# ----------------------------------------------------------------------
# the manual half: exact commands for the user (never executed here)
# ----------------------------------------------------------------------
print_plan() {
	local param=${MOD_ZXR:-$BDF}
	[ -n "$param" ] && param="zxr=$param"

	sec "Manual next step ($PLAN)"
	case "$PLAN" in
	suspend)
		cat <<EOF
Suspend and resume (these commands use sudo/polkit; this script does not):
  sudo rtcwake -m mem -s 5
  # or suspend from the desktop menu / power button

After the machine wakes, wait for the driver to finish the resume bring-up
(the DSP load can take 10-25 s), then run:
  $0 --phase after --expect present
EOF
		;;
	reload)
		cat <<EOF
Reload the driver (the ZxR needs its PCI address in the zxr= parameter):
  systemctl --user stop pipewire.socket pipewire-pulse.socket pipewire.service pipewire-pulse.service wireplumber.service
  sudo modprobe -r snd-hda-codec-creative-ae9
  sudo modprobe snd-hda-codec-creative-ae9 $param
  systemctl --user start pipewire.socket pipewire-pulse.socket pipewire.service pipewire-pulse.service wireplumber.service
  # if modprobe -r says the module is in use, stop the apps/services that hold
  # the card first; 'ae9-reload --check' lists them (no sudo).

Then run:
  $0 --phase after --expect present --wait-card 90
EOF
		;;
	absence)
		cat <<EOF
Physical DBpro absence.  The DBpro is codec 2 on the card's HDA link;
STATESTS is hardware, so there is no software way to hide it.  Only unplug
it if the cable/connector is accessible and you accept the risk:

  * Absent-at-boot (safest):
      power off, unplug the DBpro cable from the ZxR, boot.
      ./zxr-dbpro-test.sh --expect absent
      # expect: PCM 3/6 NOT registered, and
      #         'DBpro not present at probe; PCM 3/6 not registered'

  * Late hotplug after a probe with the DBpro present (or after reloading
    with it connected; only if the connector is hot-plug safe):
      plug the DBpro in while the system runs, then
      ./zxr-dbpro-test.sh --expect present
      # expect: 'DBpro connected (STATESTS ...)' + 'DBpro confirmed (SSID 0x1102003f)',
      #         hotplug +1 and wakes +1 in state

  * Live unplug (informative, riskiest):
      unplug while running, then
      ./zxr-dbpro-test.sh --expect absent
      # expect: wake timeout, 'DBpro did not wake', gone/failed +1, prepare -ENODEV.
      # The STATESTS bit is sticky, so replugging may not print 'connected';
      # wake+identify is what recovers it.

If the DBpro cable is inside the case, behind the card, or not safely
hot-pluggable, stop here and mark the physical-absence/hotplug check
'not run'.  Suspend/resume and module reload still exercise wake/identify,
but they cannot exercise STATESTS adoption of a newly appeared codec.
EOF
		;;
	esac
}

# ----------------------------------------------------------------------
# preflight
# ----------------------------------------------------------------------
preflight() {
	sec "Preflight"
	if ! find_card; then
		if [ "$DRY" = 1 ]; then
			warn "no ZxR card registered under the $DRIVER driver (dry-run continues)"
			return 1
		fi
		if [ "$WAIT_CARD" -gt 0 ]; then
			local end=$((SECONDS + WAIT_CARD))
			while [ "$SECONDS" -lt "$end" ]; do
				find_card && break
				sleep 1
			done
		fi
		if [ -z "$CARD_SYS" ]; then
			warn "no ZxR card registered under the $DRIVER driver"
			say "  check: cat /proc/asound/cards; lsmod | grep creative"
			say "  if the driver is reloading, retry with --wait-card 90"
			return 1
		fi
	fi

	MOD_LOADED=0
	[ -d "$MOD_SYS" ] && MOD_LOADED=1
	MOD_ZXR=$(cat "$MOD_SYS/parameters/zxr" 2>/dev/null) || MOD_ZXR=
	DBG_MOUNTED=0
	[ -d "$DBG_ROOT" ] && grep -q " $DBG_ROOT " /proc/mounts && DBG_MOUNTED=1

	note "card: $CARD_ID (card $CARD), PCI $BDF"
	note "driver: $DRIVER, module $([ "$MOD_LOADED" = 1 ] && echo loaded || echo 'NOT loaded'), zxr=${MOD_ZXR:-<unset>}"
	note "debugfs: $([ "$DBG_MOUNTED" = 1 ] && echo mounted || echo 'NOT mounted') at $DBG_ROOT"

	if [ -n "$BDF" ] && [ -r "/sys/bus/pci/devices/$BDF/vendor" ]; then
		local v d s
		v=$(cat "/sys/bus/pci/devices/$BDF/vendor")
		d=$(cat "/sys/bus/pci/devices/$BDF/device")
		s=$(cat "/sys/bus/pci/devices/$BDF/subsystem_device")
		note "PCI IDs: $v:$d subsystem $s (ZxR is 0x1102:0x0012, subsystem 0x0010/0x0033)"
	fi

	if pcm_present 3; then
		note "PCM 3: present, '$(pcm_name 3)', subdevices_avail $(pcm_avail 3)"
		PCM3_STATE=present
	else
		note "PCM 3: NOT registered (optical-in descriptor unavailable?)"
		PCM3_STATE=no-pcm
	fi
	if pcm_present 6; then
		PCM6_AVAIL_BEFORE=$(pcm_avail 6)
		PCM6_OWNER_BEFORE=$(pcm_owner 6)
		note "PCM 6: present, '$(pcm_name 6)', subdevices_avail ${PCM6_AVAIL_BEFORE:-?}"
		if pcm_busy 6; then
			note "PCM 6: currently held by PID ${PCM6_OWNER_BEFORE:-$PCM_OWNER} (PipeWire keeps both DBpro inputs open by default)"
			pcm_holder_text 6 | sed 's/^/  /' | tee -a "${SUMMARY:-/dev/null}"
		fi
	else
		note "PCM 6: NOT registered"
		say "  explanation: line-in needs the 4th input descriptor; with only 3 GCAP"
		say "  input descriptors the driver logs 'no free input descriptor for DBpro line in'."
		say "  The optical input (PCM 3) still uses descriptor 1."
		PCM6_STATE=no-pcm
	fi

	if [ -r "$DBGSTATE" ]; then
		note "debugfs state: readable at $DBGSTATE"
	else
		note "debugfs state: not readable as uid $(id -u) (mode 0400, root only)"
		note "  path: $DBGSTATE"
	fi

	if ! have arecord; then
		warn "arecord not found; install alsa-utils to test prepare"
		return 1
	fi
	return 0
}

# ----------------------------------------------------------------------
# cleanup / restore
# ----------------------------------------------------------------------
restore_environment() {
	restore_pipewire
	if [ "$DRY" = 0 ] && [ -n "$CARD" ] && pcm_present 6; then
		local a i
		a=$(pcm_avail 6)
		if [ -n "${PCM6_AVAIL_BEFORE:-}" ] && [ -n "${a:-}" ] && [ "$a" != "$PCM6_AVAIL_BEFORE" ]; then
			for i in 1 2 3 4 5; do
				sleep 1
				a=$(pcm_avail 6)
				[ "$a" = "$PCM6_AVAIL_BEFORE" ] && break
			done
		fi
		note "restore: PCM 6 subdevices_avail now ${a:-?} (before test ${PCM6_AVAIL_BEFORE:-?})"
		if [ -n "${PCM6_AVAIL_BEFORE:-}" ] && [ -n "${a:-}" ] && [ "$a" != "$PCM6_AVAIL_BEFORE" ]; then
			say "  note: an audio server may still be re-opening the device; it usually settles in a second."
			say "  if it stays wrong: systemctl --user restart wireplumber.service pipewire.service"
		fi
	fi
	note "restore: no ALSA mixer/control writes were made; a successful PCM 6 close mutes DBpro pin 0x11 by design (the next prepare unmutes it)"
}

on_exit() {
	local rc=$?
	trap - EXIT INT TERM
	if [ -n "${RUN_DIR:-}" ] && [ -d "$RUN_DIR" ]; then
		restore_environment 2>/dev/null || true
		printf '\nlogs: %s\n' "$RUN_DIR"
	fi
	exit "$rc"
}

on_signal() {
	# Leave the EXIT trap in place so the audio stack is restored.
	exit 130
}

trap on_exit EXIT
trap on_signal INT TERM

# ----------------------------------------------------------------------
# main
# ----------------------------------------------------------------------
[ "$PHASE" = after ] && [ "$WAIT_CARD" = 0 ] && WAIT_CARD=30

BASE=${LOGDIR:-$SESSION}
mkdir -p "$BASE" 2>/dev/null || die "cannot create $BASE"
RUN_DIR="$BASE/run-$(date +%Y%m%d-%H%M%S)-$$"
mkdir -p "$RUN_DIR" 2>/dev/null || die "cannot create $RUN_DIR"
SUMMARY="$RUN_DIR/summary.txt"
: > "$SUMMARY"

note "ZxR DBpro capture test $(date '+%Y-%m-%d %H:%M:%S') (driver revision from tree, no sudo)"
note "mode: dry-run=$DRY phase=$PHASE expect=$EXPECT both=$BOTH release-pipewire=$RELEASE_PW"

if [ "$PHASE" = after ] && [ -r "$SESSION/mark-epoch" ]; then
	MARK_EPOCH=$(cat "$SESSION/mark-epoch" 2>/dev/null) || MARK_EPOCH=
	is_num "${MARK_EPOCH:-}" || MARK_EPOCH=
	[ -n "${MARK_EPOCH:-}" ] && DMESG_SINCE=$MARK_EPOCH
fi

if [ "$PHASE" = after ]; then
	wait_for_resume_log
fi

PREFLIGHT_OK=0
preflight && PREFLIGHT_OK=1

if [ "$PHASE" = before ]; then
	if [ -n "$STATE_FILE" ]; then
		get_state before "$STATE_FILE"
	else
		get_state before
	fi
	date +%s > "$SESSION/mark-epoch" 2>/dev/null || true
	print_plan
	note "before-phase finished; counters and the card were not changed"
	if [ "$PREFLIGHT_OK" != 1 ] && [ "$DRY" = 0 ]; then
		exit 1
	fi
	exit 0
fi

if [ "$PREFLIGHT_OK" != 1 ] && [ "$DRY" = 0 ]; then
	note "preflight failed; no PCM test attempted"
	exit 1
fi

# Stop our own audio server only after preflight has described the state.
if [ "$RELEASE_PW" = 1 ]; then
	release_pipewire
fi

# --- state before -----------------------------------------------------
if [ -n "$STATE_FILE" ]; then
	get_state before "$STATE_FILE"
elif [ -n "$BDF" ]; then
	get_state before
fi

# --- PCM 6 (and optionally PCM 3) ------------------------------------
if [ "$DRY" = 1 ]; then
	note "PCM 6: dry-run only; no device is opened"
	PCM6_STATE=dry-run
	[ "$BOTH" = 1 ] && PCM3_STATE=dry-run
elif ! pcm_present 6; then
	note "PCM 6: skipped (not registered)"
	PCM6_STATE=no-pcm
else
	capture_pcm 6
	PCM6_STATE=${PCM_STATE:-error}
	if [ "$PCM6_STATE" = busy ] && [ "$RELEASE_PW" = 0 ]; then
		say "  PCM 6 is held by PID ${PCM6_OWNER_BEFORE:-${PCM_OWNER:-unknown}}; no prepare was reached."
		say "  free it without sudo, then rerun:"
		say "    systemctl --user stop pipewire.socket pipewire-pulse.socket pipewire.service pipewire-pulse.service wireplumber.service"
		say "    $0 --expect ${EXPECT}${BOTH:+ --both}"
		say "    systemctl --user start pipewire.socket pipewire-pulse.socket pipewire.service pipewire-pulse.service wireplumber.service"
		say "  or let this script do it: $0 --release-pipewire --expect ${EXPECT}"
	fi
fi

if [ "$BOTH" = 1 ]; then
	if [ "$DRY" = 1 ]; then
		note "PCM 3: dry-run only; no device is opened"
	elif ! pcm_present 3; then
		note "PCM 3: skipped (not registered)"
		PCM3_STATE=no-pcm
	else
		capture_pcm 3
		PCM3_STATE=${PCM_STATE:-error}
	fi
fi

# --- state after ------------------------------------------------------
if [ -n "$STATE_FILE_AFTER" ]; then
	get_state after "$STATE_FILE_AFTER"
elif [ -n "$BDF" ]; then
	get_state after
fi

compare_state

# --- log --------------------------------------------------------------
record_logs

# --- verdict ----------------------------------------------------------
sec "Result"
case "$PCM6_STATE" in
present) note "PCM 6: DBpro was present and prepare succeeded";;
absent) note "PCM 6: DBpro was absent/not ready; prepare returned -ENODEV as designed";;
busy) note "PCM 6: not tested (-EBUSY); release the capture stream first";;
no-pcm) note "PCM 6: not registered (DBpro absent at probe or no free descriptor)";;
dry-run) note "PCM 6: dry-run, not tested";;
*) note "PCM 6: result $PCM6_STATE";;
esac
[ "$BOTH" = 1 ] && note "PCM 3: $PCM3_STATE"

RESULT_TEXT="unverified"
case "$PCM6_STATE" in
present) RESULT_TEXT=present;;
absent|no-pcm) RESULT_TEXT=absent;;
esac

if [ "$DRY" = 1 ]; then
	note "verdict: dry-run complete (no hardware touched)"
	note "next: run without --dry-run; if PCM 6 is busy, add --release-pipewire"
	exit 0
fi
if [ "$EXPECT" = any ]; then
	case "$PCM6_STATE" in
	present|absent) exit 0 ;;
	*) exit 1 ;;
	esac
fi
if [ "$RESULT_TEXT" = "$EXPECT" ]; then
	note "verdict: PASS (observed $RESULT_TEXT, expected $EXPECT)"
	exit 0
fi
note "verdict: FAIL (observed $RESULT_TEXT, expected $EXPECT)"
exit 1
