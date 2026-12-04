#!/usr/bin/env bash
#
# zxr-micmon-test.sh - hardware Mic Monitor test for the Sound Blaster ZxR
#
# The ZxR driver ("snd-hda-codec-creative-ae9") implements the Windows-style
# "Mic Monitor Playback Switch": the DSP mixes the mic into the selected DSP
# output with no host round trip.  This script checks the feature build, runs
# an objective on/off comparison through the available capture paths, and
# keeps a manual listening checklist for the parts only ears can judge.
#
# No sudo is needed or wanted.  Nothing here reloads a module or writes to
# PCI config space.  The "preflight" command reads ALSA controls (amixer) and
# the kernel log; it never opens a PCM device.  The "test" command does
# open PCM capture devices and, unless --no-warmup is given, plays one second
# of silence on the ZxR playback PCM to make sure DSP mode is set up.
#
# Exit codes:
#   0  success / monitor signal found
#   1  failure (setup, recording or the on/off comparison failed)
#   2  feature build is not loaded ("Mic Monitor Playback Switch" missing)
#   3  inconclusive: no usable monitor-capture path, manual ears needed
#
set -u -o pipefail
export LC_ALL=C

PROG=${0##*/}
CARD=${ZXR_CARD:-ZxR}
AE9_CARD=${AE9_CARD:-AE9}
MON_CTL='Mic Monitor Playback Switch'
OUT_CTL='Output Select'

CMD=preflight
SECS=8
TONE=1000
MONITOR=auto
OUTPUT=keep
WARMUP=1
ASSUME_YES=0
OUTDIR=
card_num=
TEST_ACTIVE=0
CAP_CHANGED=0
OUT_CHANGED=0
orig_mon=
orig_cap=
orig_out=
rec_pids=()

usage() {
	cat <<EOF
Usage: $PROG [preflight|test|analyze|compare] [options]

Commands:
  preflight, --dry-run, -n   Check card, driver, controls, capture paths.
                             Never opens a PCM.  This is the default.
  test                       Run the Mic Monitor on/off recording test.
  analyze [opts] FILE...     Print duration, RMS, peak and tone level.
  compare [opts] --baseline OFF.wav --monitor ON.wav
                             Compare monitor-off and monitor-on captures.
  metric FILE rms|peak|tone  Print one analyzer number for scripting.

Test options:
  --seconds N        Seconds per recording segment (default: $SECS)
  --monitor MODE     auto, zxr-wuh, ae9-rca, both, none (default: auto)
                       zxr-wuh  ZxR PCM 2 "What U Hear" (hw:$CARD,2)
                       ae9-rca  AE-9 rear RCA input (hw:$AE9_CARD,3),
                                for a cable from the ZxR front RCA output
  --output MODE      keep, headphones, speakers (default: keep)
                       A DSP output is required; Direct Stereo can store the
                       monitor switch but has no DSP monitor.  Use "speakers"
                       with the AE-9 RCA loop.
  --dir DIR          Artifact directory (default: \$TMPDIR/zxr-micmon-TIME)
  --tone HZ          Tone frequency for the analyzer (default: $TONE)
  --no-warmup        Do not play one second of silence to initialise DSP mode
  --yes, -y          Do not ask before starting an audible-monitor test

Analyzer options:
  --tone HZ          Tone frequency for Goertzel detection (default: 1000)
  --min-delta DB     Pass if monitor-on RMS is this much above off (default 10)
  --min-on DBFS      Also require monitor-on RMS above this (default -60)
  --json             JSON output

Examples:
  $PROG preflight
  $PROG test --output speakers --monitor ae9-rca --seconds 8
  $PROG test --output headphones --monitor zxr-wuh --seconds 8
  $PROG analyze --tone 1000 /tmp/opencode/zxr-micmon-*/on-*.wav
  $PROG compare --baseline off.wav --monitor on.wav --min-delta 10
EOF
}

die() {
	printf 'ERROR: %s\n' "$*" >&2
	exit 1
}

warn() {
	printf 'WARNING: %s\n' "$*" >&2
}

need_cmd() {
	command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

have_ctl() {
	amixer -c "$CARD" cget name="$1" >/dev/null 2>&1
}

ctl_values() {
	amixer -c "$CARD" cget name="$1" 2>/dev/null |
		sed -n 's/^[[:space:]]*: values=//p' | head -n 1
}

ctl_bool() {
	ctl_values "$1"
}

output_index() {
	ctl_values "$OUT_CTL"
}

output_name() {
	case "$(output_index)" in
	0) printf 'Headphones' ;;
	1) printf 'Speakers' ;;
	2) printf 'Direct Stereo' ;;
	*) printf 'unknown' ;;
	esac
}

set_output_name() {
	local name=$1
	amixer -c "$CARD" cset name="$OUT_CTL" "$name" >/dev/null 2>&1
}

card_number_from_link() {
	local path
	path=$(readlink -f "$1" 2>/dev/null) || return 1
	path=${path##*/card}
	[ -n "$path" ] && printf '%s\n' "$path"
}

pcm_exists() {
	local card=$1 dev=$2
	[ -d "/proc/asound/card${card}/${dev}" ]
}

pcm_id() {
	local card=$1 dev=$2
	sed -n 's/^id: //p' "/proc/asound/card${card}/${dev}/info" 2>/dev/null |
		head -n 1
}

kernel_log() {
	if command -v journalctl >/dev/null 2>&1; then
		journalctl -k -b --no-pager 2>/dev/null
	else
		dmesg 2>/dev/null
	fi
}

find_ae9_card() {
	local n
	if [ -d "/proc/asound/$AE9_CARD" ]; then
		card_number_from_link "/proc/asound/$AE9_CARD"
		return
	fi
	# Fall back to the [AE9] short name in /proc/asound/cards.
	n=$(awk '/\[AE9\]/{print $1; exit}' /proc/asound/cards 2>/dev/null)
	[ -n "$n" ] && printf '%s\n' "$n"
}

print_capture_controls() {
	local name value
	printf '\nCapture controls (amixer -c %s):\n' "$CARD"
	printf '  %-46s %s\n' 'Mic Gain Capture Volume' \
		"$(ctl_values 'Mic Gain Capture Volume')"
	printf '  %-46s %s\n' 'Capture Volume' "$(ctl_values 'Capture Volume')"
	printf '  %-46s %s\n' 'Capture Switch' "$(ctl_values 'Capture Switch')"
	amixer -c "$CARD" contents 2>/dev/null |
		sed -n "s/^numid=[0-9]*,iface=MIXER,name='\([^']*Capture[^']*\)'$/\1/p" |
		while IFS= read -r name; do
			case "$name" in
			'Mic Gain Capture Volume'|'Capture Volume'|'Capture Switch') continue ;;
			esac
			value=$(ctl_values "$name")
			printf '  %-46s %s\n' "$name" "$value"
		done
}

# Returns 0 (ok), 1 (wrong card/driver/setup), or 2 (feature control missing).
preflight() {
	local id driver driver_link pci modver
	local mon out out_idx out_name cap_sw cap_vol gain
	local zxr_wuh ae9_num ae9_rca ctl jack_log jack_ctl_found

	printf '== ZxR Mic Monitor preflight ==\n'

	need_cmd amixer
	need_cmd arecord
	need_cmd python3

	if [ ! -d "/proc/asound/$CARD" ]; then
		printf 'FAIL: ALSA card id "%s" not found in /proc/asound.\n' "$CARD"
		printf '      Cards present:\n'
		sed 's/^/        /' /proc/asound/cards 2>/dev/null
		return 1
	fi

	card_num=$(card_number_from_link "/proc/asound/$CARD")
	id=$(cat "/proc/asound/$CARD/id" 2>/dev/null)
	[ -n "$card_num" ] || { printf 'FAIL: cannot read card number.\n'; return 1; }
	[ "$id" = "$CARD" ] || {
		printf 'FAIL: card id is "%s", expected "%s".\n' "$id" "$CARD"
		return 1
	}
	printf 'PASS: card id "%s" (card %s)\n' "$id" "$card_num"

	driver_link="/sys/class/sound/card${card_num}/device/driver"
	driver=$(basename "$(readlink -f "$driver_link" 2>/dev/null)" 2>/dev/null)
	pci=$(basename "$(readlink -f "/sys/class/sound/card${card_num}/device" 2>/dev/null)" 2>/dev/null)
	if [ "$driver" != 'snd-hda-codec-creative-ae9' ]; then
		printf 'FAIL: driver is "%s", expected "snd-hda-codec-creative-ae9".\n' "${driver:-unknown}"
		return 1
	fi
	printf 'PASS: driver %s at %s\n' "$driver" "${pci:-unknown PCI address}"

	if command -v modinfo >/dev/null 2>&1; then
		modver=$(modinfo -F version snd-hda-codec-creative-ae9 2>/dev/null |
			head -n 1)
		[ -n "$modver" ] && printf '      module version: %s\n' "$modver"
	fi

	if ! have_ctl "$MON_CTL"; then
		printf 'FAIL: "%s" is missing.\n' "$MON_CTL"
		printf '      The ZxR feature build is not loaded (or this is not the\n'
		printf '      ZxR driver).  Load the build with Mic Monitor support and\n'
		printf '      rerun.  Exiting 2.\n'
		return 2
	fi
	printf 'PASS: "%s" present, current value: %s\n' "$MON_CTL" \
		"$(ctl_values "$MON_CTL")"

	if ! have_ctl "$OUT_CTL"; then
		printf 'FAIL: "%s" is missing; cannot verify the DSP route.\n' "$OUT_CTL"
		return 1
	fi
	out_idx=$(output_index)
	out_name=$(output_name)
	printf '      Output Select: %s (index %s)\n' "$out_name" "${out_idx:-?}"
	if [ "$out_name" = 'Direct Stereo' ]; then
		printf 'WARN: Direct Stereo bypasses the DSP.  The monitor switch can be\n'
		printf '      stored on but is silent.  The test needs --output headphones\n'
		printf '      or --output speakers (or select one before running).\n'
	fi

	mon=$(ctl_values "$MON_CTL")
	if [ "$mon" = 'on' ]; then
		printf '      Monitor is currently ON; the test will take an OFF baseline\n'
		printf '      first and restore ON when it finishes.\n'
	fi

	print_capture_controls
	cap_sw=$(ctl_values 'Capture Switch')
	cap_vol=$(ctl_values 'Capture Volume')
	gain=$(ctl_values 'Mic Gain Capture Volume')
	if [ "$cap_sw" != 'on' ]; then
		printf 'WARN: Capture Switch is %s; the test will enable it and restore it.\n' \
			"${cap_sw:-unknown}"
	fi
	case "$cap_vol" in
	0,*|*,0) printf 'WARN: Capture Volume contains 0 (-90 dB); speech may be inaudible.\n' ;;
	esac
	printf '      Mic Gain index %s, Capture Volume %s\n' \
		"${gain:-?}" "${cap_vol:-?}"

	printf '\nMicrophone jacks:\n'
	ctl=
	jack_ctl_found=0
	for ctl in 'Head Unit 3.5mm Mic Plugged' 'Head Unit Mic Plugged' \
		'Mic Plugged' '3.5mm Mic Plugged' 'Front Mic Plugged'; do
		if have_ctl "$ctl"; then
			printf '  %-36s %s\n' "$ctl" "$(ctl_values "$ctl")"
			jack_ctl_found=1
		fi
	done
	if [ "$jack_ctl_found" -eq 0 ]; then
		printf '  No ZxR mic-jack presence control is exposed.  The ZxR driver\n'
		printf '  has no jack-detect control for the ACM mic (unlike the AE-9\n'
		printf '  head unit).  Confirm the plug physically.\n'
	fi

	jack_log=$(kernel_log |
		grep -F "${pci:-__no_pci__}" |
		grep -iE 'mic plug|3\.5 ?mm mic|head unit.*mic|jack' |
		tail -n 5)
	if [ -n "$jack_log" ]; then
		printf '  Kernel jack/plug lines for %s:\n' "${pci:-ZxR}"
		printf '%s\n' "$jack_log" | sed 's/^/    /'
	else
		printf '  No ZxR jack/plug events in the current kernel log (head-unit\n'
		printf '  plug lines belong to the AE-9, not the ZxR).\n'
	fi
	printf '  3.5 mm mic presence: not detectable in software on this driver;\n'
	printf '  confirm the 3.5 mm plug is seated in the ACM/head-unit mic jack.\n'

	printf '\nMonitor capture paths:\n'
	zxr_wuh=0
	if pcm_exists "$card_num" pcm2c; then
		zxr_wuh=1
		printf '  ZxR PCM 2 capture: %s (hw:%s,2)\n' \
			"$(pcm_id "$card_num" pcm2c)" "$CARD"
	else
		printf '  ZxR PCM 2 capture: absent\n'
	fi
	ae9_num=$(find_ae9_card)
	ae9_rca=0
	if [ -n "$ae9_num" ] && pcm_exists "$ae9_num" pcm3c; then
		ae9_rca=1
		printf '  AE-9 PCM 3 capture: %s (hw:%s,3)\n' \
			"$(pcm_id "$ae9_num" pcm3c)" "$AE9_CARD"
	else
		printf '  AE-9 PCM 3 capture: absent\n'
	fi
	if [ "$zxr_wuh" = 0 ] && [ "$ae9_rca" = 0 ]; then
		printf 'WARN: no objective monitor-capture path.  The test can still\n'
		printf '      record the mic, but the monitor check becomes manual.\n'
	fi
	if [ "$out_name" != 'Speakers' ] && [ "$ae9_rca" = 1 ]; then
		printf 'NOTE: the AE-9 RCA loop only hears the ZxR front RCA output.\n'
		printf '      Use --output speakers for that path; headphones need the\n'
		printf '      WUH path or a headphone-to-line adapter.\n'
	fi

	printf '\nPCM busy state:\n'
	local d st
	for d in pcm0c pcm2c; do
		if [ -r "/proc/asound/card${card_num}/${d}/sub0/status" ]; then
			st=$(head -n 1 \
				"/proc/asound/card${card_num}/${d}/sub0/status" 2>/dev/null)
			printf '  %-8s %s\n' "$d" "${st:-unknown}"
			case "$st" in
			closed) ;;
			*) printf '          (in use now; test may fail to open)\n' ;;
			esac
		fi
	done

	printf '\nPreflight OK: card, driver, monitor control and capture controls found.\n'
	printf 'Run "%s test ..." when ready; use the manual checklist in\n' "$PROG"
	printf 'zxr-micmon-test.md for the listening tests.\n'
	return 0
}

make_silence_wav() {
	local path=$1
	python3 - "$path" <<'PY'
import sys, wave, struct
path = sys.argv[1]
rate, secs, ch, width = 48000, 1, 2, 4
frames = b'\0' * (rate * secs * ch * width)
with wave.open(path, 'wb') as w:
    w.setnchannels(ch)
    w.setsampwidth(width)
    w.setframerate(rate)
    w.writeframes(frames)
PY
}

warmup_dsp() {
	local wav=$1 rc
	[ "$WARMUP" -eq 1 ] || return 0
	if [ "$(output_name)" = 'Direct Stereo' ]; then
		return 0
	fi
	printf 'Warming up DSP mode with 1 s of silence on hw:%s,0 ...\n' "$CARD"
	make_silence_wav "$wav" || return 0
	if command -v aplay >/dev/null 2>&1; then
		aplay -q -D "hw:$CARD,0" "$wav" >/dev/null 2>&1
		rc=$?
		if [ "$rc" -ne 0 ]; then
			warn "warm-up playback failed (rc=$rc); the monitor may stay silent until some playback runs once"
		fi
	else
		warn "aplay not found; skipping the DSP warm-up"
	fi
	rm -f "$wav"
}

add_source() {
	SRC_LABELS+=("$1")
	SRC_DEVS+=("$2")
}

record_segment() {
	local tag=$1 dir=$2 label dev file n idx rc=0
	local -a pids=()

	printf '\n--- %s: get ready, recording starts in 3 seconds ---\n' "$tag"
	for n in 3 2 1; do
		printf '%s... ' "$n"
		sleep 1
	done
	printf '\n'

	arecord -q -D "hw:$CARD,0" -f S32_LE -r 48000 -c 2 -d "$SECS" \
		"$dir/${tag}-mic.wav" &
	pids+=("$!")
	rec_pids+=("$!")
	for idx in "${!SRC_LABELS[@]}"; do
		label=${SRC_LABELS[$idx]}
		dev=${SRC_DEVS[$idx]}
		file="$dir/${tag}-${label}.wav"
		arecord -q -D "$dev" -f S32_LE -r 48000 -c 2 -d "$SECS" "$file" &
		pids+=("$!")
		rec_pids+=("$!")
	done

	printf '>>> SPEAK NOW (or hum) for %s second(s); keep the level steady.\n' "$SECS"
	for n in ${pids[@]+"${pids[@]}"}; do
		wait "$n" || rc=1
	done
	rec_pids=()
	if [ "$rc" -ne 0 ]; then
		warn "one or more captures in '$tag' failed"
		return 1
	fi
	printf '%s\n' "--- $tag done ---"
	return 0
}

cleanup() {
	local rc=$?
	trap - EXIT INT TERM
	if [ "${TEST_ACTIVE:-0}" -eq 1 ]; then
		if [ "${CAP_CHANGED:-0}" -eq 1 ] && [ -n "${orig_cap:-}" ]; then
			amixer -c "$CARD" cset name='Capture Switch' "$orig_cap" \
				>/dev/null 2>&1 &&
				printf 'Restored Capture Switch to %s.\n' "$orig_cap"
		fi
		if [ "${OUT_CHANGED:-0}" -eq 1 ] && [ -n "${orig_out:-}" ]; then
			set_output_name "$orig_out" &&
				printf 'Restored Output Select to %s.\n' "$orig_out"
		fi
		if [ -n "${orig_mon:-}" ]; then
			amixer -c "$CARD" cset name="$MON_CTL" "$orig_mon" \
				>/dev/null 2>&1 &&
				printf 'Restored %s to %s.\n' "$MON_CTL" "$orig_mon"
		fi
	fi
	if [ ${#rec_pids[@]} -gt 0 ]; then
		kill "${rec_pids[@]}" 2>/dev/null
	fi
	exit "$rc"
}

run_test() {
	local dir stamp off_mic on_mic mic_rms monitor_found=0 target_out answer
	local src off on cmp_out cmp_rc verdict
	SRC_LABELS=()
	SRC_DEVS=()

	need_cmd arecord
	need_cmd python3

	orig_mon=$(ctl_values "$MON_CTL")
	orig_cap=$(ctl_values 'Capture Switch')
	orig_out=$(output_name)
	[ -n "$orig_mon" ] || die "cannot read $MON_CTL"
	[ -n "$orig_cap" ] || die "cannot read Capture Switch"
	case "$orig_out" in
	Headphones|Speakers|'Direct Stereo') ;;
	*) die "cannot read a valid $OUT_CTL value (got '$orig_out')" ;;
	esac

	case "$OUTPUT" in
	keep) target_out=$orig_out ;;
	headphones) target_out='Headphones' ;;
	speakers) target_out='Speakers' ;;
	*) die "invalid --output '$OUTPUT' (keep, headphones or speakers)" ;;
	esac
	if [ "$target_out" = 'Direct Stereo' ]; then
		die "Output Select is Direct Stereo; monitor needs a DSP output. Rerun with --output headphones or --output speakers."
	fi

	if [ "$ASSUME_YES" -ne 1 ]; then
		printf '\nMic Monitor will play your voice on %s. Use headphones or turn\n' \
			"$target_out"
		printf 'the speakers/knob down; speakers can feed back. Continue? [y/N] '
		read -r answer
		case "$answer" in
		y|Y|yes|YES) ;;
		*) die "cancelled" ;;
		esac
	fi

	# From here on, restore state even if a later step fails or is interrupted.
	TEST_ACTIVE=1
	trap cleanup EXIT INT TERM

	if [ "$OUTPUT" != 'keep' ]; then
		set_output_name "$target_out" || die "cannot select $target_out"
		OUT_CHANGED=1
		[ "$(output_name)" = "$target_out" ] ||
			die "$OUT_CTL did not change to $target_out"
	fi

	case "$MONITOR" in
	auto)
		if pcm_exists "$card_num" pcm2c; then
			add_source zxr-wuh "hw:$CARD,2"
		fi
		# The AE-9 RCA loop carries the front RCA output only.
		if [ "$(output_name)" = 'Speakers' ] && [ -n "$(find_ae9_card)" ] &&
			pcm_exists "$(find_ae9_card)" pcm3c; then
			add_source ae9-rca "hw:$AE9_CARD,3"
		fi
		;;
	zxr-wuh)
		pcm_exists "$card_num" pcm2c ||
			die "ZxR PCM 2 is absent; cannot capture What U Hear"
		add_source zxr-wuh "hw:$CARD,2"
		;;
	ae9-rca)
		[ -n "$(find_ae9_card)" ] && pcm_exists "$(find_ae9_card)" pcm3c ||
			die "AE-9 PCM 3 is absent; cannot capture the RCA loop"
		add_source ae9-rca "hw:$AE9_CARD,3"
		;;
	both)
		pcm_exists "$card_num" pcm2c && add_source zxr-wuh "hw:$CARD,2"
		[ -n "$(find_ae9_card)" ] && pcm_exists "$(find_ae9_card)" pcm3c &&
			add_source ae9-rca "hw:$AE9_CARD,3"
		[ ${#SRC_LABELS[@]} -gt 0 ] || die "neither monitor capture path exists"
		;;
	none) ;;
	*) die "invalid --monitor '$MONITOR' (auto, zxr-wuh, ae9-rca, both, none)" ;;
	esac

	case "$MONITOR" in
	ae9-rca|both)
		if [ "$(output_name)" != 'Speakers' ]; then
			warn "AE-9 RCA loop selected while output is $(output_name); it only hears the ZxR front RCA output (use --output speakers)"
		fi
		;;
	esac

	if [ ${#SRC_LABELS[@]} -eq 0 ]; then
		warn "no monitor capture source selected; only the mic will be recorded"
	fi

	stamp=$(date +%Y%m%d-%H%M%S)
	if [ -n "$OUTDIR" ]; then
		dir=$OUTDIR
	else
		dir=${TMPDIR:-/tmp/opencode}/zxr-micmon-$stamp
	fi
	mkdir -p "$dir" || die "cannot create $dir"

	if [ "$orig_cap" != 'on' ]; then
		amixer -c "$CARD" cset name='Capture Switch' on >/dev/null 2>&1 ||
			die "cannot enable Capture Switch"
		CAP_CHANGED=1
	fi

	printf '\nArtifacts: %s\n' "$dir"
	printf 'Monitor sources:'
	if [ ${#SRC_LABELS[@]} -gt 0 ]; then
		printf ' %s' "${SRC_LABELS[@]}"
	else
		printf ' none'
	fi
	printf '\nMicrophone: hw:%s,0 (PCM 0 capture)\n' "$CARD"
	printf 'Output: %s\n' "$(output_name)"

	warmup_dsp "$dir/warmup.wav"

	# Baseline must be monitor-off, even if the user had it on.
	if [ "$orig_mon" = 'on' ]; then
		amixer -c "$CARD" cset name="$MON_CTL" off >/dev/null 2>&1 ||
			die "cannot turn monitor off for the baseline"
	fi
	[ "$(ctl_values "$MON_CTL")" = 'off' ] ||
		die "monitor did not turn off"

	record_segment off "$dir" || die "baseline recording failed"
	off_mic="$dir/off-mic.wav"

	amixer -c "$CARD" cset name="$MON_CTL" on >/dev/null 2>&1 ||
		die "cannot enable $MON_CTL"
	[ "$(ctl_values "$MON_CTL")" = 'on' ] ||
		die "monitor did not turn on (driver refused the switch)"
	printf '\nMic Monitor is ON (DSP route %s).\n' "$(output_name)"

	record_segment on "$dir" || die "monitor-on recording failed"
	on_mic="$dir/on-mic.wav"

	# Leave the loopback off while analysing; cleanup restores the original.
	amixer -c "$CARD" cset name="$MON_CTL" off >/dev/null 2>&1
	printf 'Mic Monitor turned off for analysis.\n'

	printf '\n== Capture analysis ==\n'
	if [ -s "$off_mic" ] && [ -s "$on_mic" ]; then
		analyzer analyze --tone "$TONE" "$off_mic" "$on_mic"
		mic_rms=$(analyzer metric "$off_mic" rms 2>/dev/null)
		if [ -n "$mic_rms" ] && awk -v r="$mic_rms" \
			'BEGIN{exit !(r > -55)}'; then
			printf 'PASS: speech reached ZxR PCM 0 (off-baseline RMS %s dBFS).\n' \
				"$mic_rms"
		else
			warn "ZxR mic baseline is very low ($mic_rms dBFS); check the mic plug, Capture Switch, Mic Gain and Capture Volume"
		fi
	fi

	if [ ${#SRC_LABELS[@]} -eq 0 ]; then
		printf '\nINCONCLUSIVE: no monitor capture path was recorded.\n'
		printf 'Use the manual checklist; verify by ear.\n'
		return 3
	fi

	for src in "${SRC_LABELS[@]}"; do
		off="$dir/off-$src.wav"
		on="$dir/on-$src.wav"
		[ -s "$off" ] && [ -s "$on" ] || continue
		printf '\n-- %s: monitor OFF vs ON --\n' "$src"
		cmp_out=$(analyzer compare --baseline "$off" --monitor "$on" \
			--tone "$TONE" --min-delta 10 --min-on -60 2>&1)
		cmp_rc=$?
		printf '%s\n' "$cmp_out" | sed 's/^/  /'
		verdict=$(printf '%s\n' "$cmp_out" |
			sed -n 's/^verdict: //p' | head -n 1)
		case "$verdict" in
		PASS) monitor_found=1 ;;
		esac
		if [ "$cmp_rc" -eq 0 ]; then
			printf '  PASS: %s carries the monitor signal.\n' "$src"
		elif [ "$cmp_rc" -eq 1 ]; then
			printf '  FAIL: no convincing monitor signal on %s.\n' "$src"
		else
			printf '  INCONCLUSIVE: analyzer could not compare %s.\n' "$src"
		fi
	done

	printf '\n== Automated result ==\n'
	if [ "$monitor_found" -eq 1 ]; then
		printf 'PASS: at least one capture path shows the Mic Monitor signal.\n'
		printf 'Now do the listening checks in zxr-micmon-test.md.\n'
		return 0
	fi
	printf 'FAIL: no capture path showed a >=10 dB monitor-on/off rise.\n'
	printf 'Check the route, cable, output selection and volume; then repeat\n'
	printf 'the listening checklist even if the electrical path is silent.\n'
	return 1
}

# ---------------------------------------------------------------------------
# Python analyzer (stdlib only): WAV RMS/peak and Goertzel tone presence.
# ---------------------------------------------------------------------------
analyzer() {
	python3 - "$@" <<'PY'
import array
import json
import math
import os
import struct
import sys
import wave


def die(msg):
    print('analyze: ' + msg, file=sys.stderr)
    raise SystemExit(2)


def read_wav(path):
    try:
        with wave.open(path, 'rb') as w:
            nch = w.getnchannels()
            sw = w.getsampwidth()
            rate = w.getframerate()
            nframes = w.getnframes()
            comptype = w.getcomptype()
            data = w.readframes(nframes)
    except Exception as exc:
        die('%s: %s' % (path, exc))
    if comptype != 'NONE':
        die('%s: compressed WAV is not supported' % path)
    if nch < 1 or sw not in (2, 3, 4):
        die('%s: unsupported WAV (%d channels, %d-byte samples)' %
            (path, nch, sw))
    if not data:
        return nch, sw, rate, nframes, []

    fs = {2: 32768.0, 3: 8388608.0, 4: 2147483648.0}[sw]
    if sw == 3:
        samples = []
        for i in range(0, len(data) - 2, 3):
            v = data[i] | (data[i + 1] << 8) | (data[i + 2] << 16)
            if v & 0x800000:
                v -= 0x1000000
            samples.append(v)
    elif sw == 2:
        a = array.array('h')
        a.frombytes(data[:len(data) - (len(data) % 2)])
        if sys.byteorder == 'big':
            a.byteswap()
        samples = a
    else:
        a = array.array('i')
        if a.itemsize != 4:
            die('this Python has no 4-byte array type')
        a.frombytes(data[:len(data) - (len(data) % 4)])
        if sys.byteorder == 'big':
            a.byteswap()
        samples = a
    return nch, sw, rate, nframes, (samples, fs)


def db(value):
    if value <= 0.0 or not math.isfinite(value):
        return float('-inf')
    return 20.0 * math.log10(value)


def fmt_db(value):
    if math.isinf(value):
        return 'inf' if value > 0 else '-inf'
    return '%.2f' % value


def analyse(path, tone_hz):
    nch, sw, rate, nframes, payload = read_wav(path)
    if not payload:
        return {
            'file': path, 'seconds': 0.0, 'rate': rate, 'channels': nch,
            'rms_dbfs': float('-inf'), 'peak_dbfs': float('-inf'),
            'tone_hz': tone_hz, 'tone_dbfs': float('-inf'),
            'tone_rel_db': float('-inf'),
        }
    samples, fs = payload
    count = len(samples)
    if nframes and nframes * nch < count:
        count = nframes * nch
    if count <= 0:
        die('%s: no samples' % path)

    coeff = 2.0 * math.cos(2.0 * math.pi * tone_hz / rate)
    s1 = [0.0] * nch
    s2 = [0.0] * nch
    total = 0.0
    peak = 0.0
    frames = count // nch
    for i in range(frames * nch):
        x = samples[i] / fs
        ch = i % nch
        total += x * x
        ax = abs(x)
        if ax > peak:
            peak = ax
        # Goertzel recurrence, one per channel.
        s0 = x + coeff * s1[ch] - s2[ch]
        s2[ch] = s1[ch]
        s1[ch] = s0

    rms = math.sqrt(total / max(count, 1))
    tone_power = 0.0
    if frames > 0:
        for ch in range(nch):
            p = (s1[ch] * s1[ch] + s2[ch] * s2[ch] -
                 coeff * s1[ch] * s2[ch])
            if p > tone_power:
                tone_power = p
        tone_rms = math.sqrt(2.0 * tone_power) / frames
    else:
        tone_rms = 0.0
    rms_db = db(rms)
    tone_db = db(tone_rms)
    return {
        'file': path,
        'seconds': frames / float(rate) if rate else 0.0,
        'rate': rate,
        'channels': nch,
        'rms_dbfs': rms_db,
        'peak_dbfs': db(peak),
        'tone_hz': tone_hz,
        'tone_dbfs': tone_db,
        'tone_rel_db': tone_db - rms_db
        if math.isfinite(tone_db) and math.isfinite(rms_db) else float('-inf'),
    }


def print_row(r):
    print('%s: %.2f s, %d Hz, %d ch, rms %s dBFS, peak %s dBFS, '
          'tone@%g Hz %s dBFS (%s dB rel rms)' %
          (r['file'], r['seconds'], r['rate'], r['channels'],
           fmt_db(r['rms_dbfs']), fmt_db(r['peak_dbfs']),
           r['tone_hz'], fmt_db(r['tone_dbfs']),
           fmt_db(r['tone_rel_db'])))


def parse(argv):
    mode = argv[0] if argv else 'analyze'
    if mode not in ('analyze', 'compare', 'metric'):
        die('unknown analyzer mode: %s' % mode)
    args = argv[1:]
    opts = {'tone': 1000.0, 'json': False, 'min_delta': 10.0,
            'min_on': -60.0, 'baseline': None, 'monitor': None}
    files = []
    i = 0
    while i < len(args):
        a = args[i]
        if a == '--tone':
            i += 1
            try:
                opts['tone'] = float(args[i])
            except (IndexError, ValueError):
                die('--tone needs a number')
        elif a == '--json':
            opts['json'] = True
        elif a == '--min-delta':
            i += 1
            try:
                opts['min_delta'] = float(args[i])
            except (IndexError, ValueError):
                die('--min-delta needs a number')
        elif a == '--min-on':
            i += 1
            try:
                opts['min_on'] = float(args[i])
            except (IndexError, ValueError):
                die('--min-on needs a number')
        elif a == '--baseline':
            i += 1
            if i >= len(args):
                die('--baseline needs a file')
            opts['baseline'] = args[i]
        elif a == '--monitor':
            i += 1
            if i >= len(args):
                die('--monitor needs a file')
            opts['monitor'] = args[i]
        elif a.startswith('-'):
            die('unknown option: %s' % a)
        else:
            files.append(a)
        i += 1
    return mode, opts, files


def main():
    mode, opts, files = parse(sys.argv[1:])
    if mode == 'analyze':
        if not files:
            die('analyze needs one or more WAV files')
        rows = [analyse(f, opts['tone']) for f in files]
        if opts['json']:
            print(json.dumps(rows, indent=2))
        else:
            for r in rows:
                print_row(r)
        return 0

    if mode == 'metric':
        if len(files) != 2 or files[1] not in ('rms', 'peak', 'tone'):
            die('metric needs FILE rms|peak|tone')
        r = analyse(files[0], opts['tone'])
        key = {'rms': 'rms_dbfs', 'peak': 'peak_dbfs',
               'tone': 'tone_dbfs'}[files[1]]
        print(fmt_db(r[key]))
        return 0

    # compare
    baseline = opts['baseline'] or (files[0] if len(files) > 0 else None)
    monitor = opts['monitor'] or (files[1] if len(files) > 1 else None)
    if not baseline or not monitor:
        die('compare needs --baseline OFF.wav --monitor ON.wav')
    off = analyse(baseline, opts['tone'])
    on = analyse(monitor, opts['tone'])
    if math.isinf(on['rms_dbfs']):
        delta = float('-inf')
    elif math.isinf(off['rms_dbfs']):
        delta = float('inf')
    else:
        delta = on['rms_dbfs'] - off['rms_dbfs']
    passed = (on['rms_dbfs'] >= opts['min_on'] and delta >= opts['min_delta'])
    result = {
        'baseline': baseline,
        'monitor': monitor,
        'baseline_rms_dbfs': off['rms_dbfs'],
        'monitor_rms_dbfs': on['rms_dbfs'],
        'delta_db': delta,
        'monitor_peak_dbfs': on['peak_dbfs'],
        'tone_hz': opts['tone'],
        'tone_dbfs': on['tone_dbfs'],
        'min_delta_db': opts['min_delta'],
        'min_on_dbfs': opts['min_on'],
        'verdict': 'PASS' if passed else 'FAIL',
    }
    if opts['json']:
        print(json.dumps(result, indent=2))
    else:
        print('baseline: %s' % baseline)
        print('monitor: %s' % monitor)
        print('baseline_rms_dbfs: %s' % fmt_db(off['rms_dbfs']))
        print('monitor_rms_dbfs: %s' % fmt_db(on['rms_dbfs']))
        print('delta_db: %s' % fmt_db(delta))
        print('monitor_peak_dbfs: %s' % fmt_db(on['peak_dbfs']))
        print('tone@%g_dbfs: %s' % (opts['tone'], fmt_db(on['tone_dbfs'])))
        print('verdict: %s' % result['verdict'])
    return 0 if passed else 1


raise SystemExit(main())
PY
}

# ---------------------------------------------------------------------------
# Argument parsing
# ---------------------------------------------------------------------------
if [ $# -gt 0 ]; then
	case "$1" in
	preflight|dry-run|--dry-run|-n) CMD=preflight; shift ;;
	test) CMD=test; shift ;;
	analyze) CMD=analyze; shift; analyzer analyze "$@"; exit $? ;;
	compare) CMD=compare; shift; analyzer compare "$@"; exit $? ;;
	metric) CMD=metric; shift; analyzer metric "$@"; exit $? ;;
	help|-h|--help) usage; exit 0 ;;
	*) die "unknown command '$1' (try --help)" ;;
	esac
fi

while [ $# -gt 0 ]; do
	case "$1" in
	--seconds) SECS=$2; shift 2 ;;
	--tone) TONE=$2; shift 2 ;;
	--monitor) MONITOR=$2; shift 2 ;;
	--output) OUTPUT=$2; shift 2 ;;
	--dir) OUTDIR=$2; shift 2 ;;
	--no-warmup) WARMUP=0; shift ;;
	--yes|-y) ASSUME_YES=1; shift ;;
	--min-delta|--min-on|--json|-*) die "analyzer option '$1' only applies to analyze/compare" ;;
	*) die "unexpected argument '$1' (try --help)" ;;
	esac
done

case "$SECS" in
''|*[!0-9]*) die "--seconds must be a positive integer" ;;
esac
[ "$SECS" -gt 0 ] || die "--seconds must be positive"

case "$CMD" in
preflight)
	preflight
	exit $?
	;;
test)
	preflight
	rc=$?
	[ "$rc" -eq 0 ] || exit "$rc"
	run_test
	exit $?
	;;
esac
