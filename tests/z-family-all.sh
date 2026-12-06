#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Z-family test runner.
#
#   tests/z-family-all.sh [--no-hw] [CARD]
#
# Runs the Z-family tests in a fixed order and prints one compact summary.
# A test that exits 77 is reported as SKIP; any other non-zero exit is a
# FAIL. SKIP is not a failure: the runner exits 1 only if a test fails.
#
# Options:
#   --no-hw    Do not execute the hardware tests (smoke, controls, config,
#              probe); report them as SKIP instead. The source-only and
#              fake-root tests still run.
#   -h, --help Print usage.
#
# CARD is the optional ALSA card id/index and is forwarded only to the
# hardware tests that accept it. The environment is inherited by every test
# (Z_MODEL, Z_PROBE_STAGE, Z_FAMILY_TESTS, Z_ORDER, ...).
#
# No driver build, no module load and no QEMU/VM: the runner only invokes
# the existing test scripts. The hardware scripts themselves are read-only
# except z-family-smoke.sh, which plays 1 s of silence, and
# z-family-config.sh, which switches the PipeWire profile and restores it.
#
# Exit: 0 every test PASS or SKIP, 1 any FAIL, 2 usage error.

set -u
LC_ALL=C
export LC_ALL

HERE=$(cd "$(dirname "$0")" && pwd)
RUNNER=${0##*/}

NO_HW=0
CARD=
PASS=0
FAIL=0
SKIP=0
FAILED=()

usage() {
	cat <<EOF
usage: $RUNNER [--no-hw] [CARD]

Run the Z-family tests in order and print a PASS/FAIL/SKIP summary.

  --no-hw   skip the hardware tests without running them
  CARD      ALSA card id/index for z-family-smoke/controls/config/probe

Exit 77 from a test is SKIP. The runner exits 1 on any FAIL.
EOF
}

while [ $# -gt 0 ]; do
	case "$1" in
	--no-hw)
		NO_HW=1
		;;
	-h|--help)
		usage
		exit 0
		;;
	--)
		shift
		break
		;;
	-*)
		printf '%s: unknown option: %s\n' "$RUNNER" "$1" >&2
		usage >&2
		exit 2
		;;
	*)
		if [ -n "$CARD" ]; then
			printf '%s: only one CARD may be given\n' "$RUNNER" >&2
			exit 2
		fi
		CARD=$1
		;;
	esac
	shift
done

if [ $# -gt 0 ]; then
	if [ -n "$CARD" ] || [ $# -gt 1 ]; then
		printf '%s: only one CARD may be given\n' "$RUNNER" >&2
		exit 2
	fi
	CARD=$1
fi

LOGDIR=$(mktemp -d "${TMPDIR:-/tmp}/z-family-all.XXXXXX") || exit 1
trap 'rm -rf "$LOGDIR"' EXIT

# run_one <script> <source|hw>
run_one() {
	local name=$1 kind=$2
	local log rc result reason

	if [ "$kind" = hw ] && [ "$NO_HW" = 1 ]; then
		printf '  [SKIP] %-24s --no-hw\n' "$name"
		SKIP=$((SKIP + 1))
		return
	fi

	if [ ! -f "$HERE/$name" ]; then
		printf '  [FAIL] %-24s missing: %s\n' "$name" "$HERE/$name"
		FAIL=$((FAIL + 1))
		FAILED+=("$name")
		return
	fi

	log=$LOGDIR/${name%.sh}.log
	if [ "$kind" = hw ] && [ -n "$CARD" ]; then
		( cd "$HERE" && exec bash "$HERE/$name" "$CARD" ) >"$log" 2>&1
	else
		( cd "$HERE" && exec bash "$HERE/$name" ) >"$log" 2>&1
	fi
	rc=$?

	case "$rc" in
	0)	result=PASS; PASS=$((PASS + 1)) ;;
	77)	result=SKIP; SKIP=$((SKIP + 1)) ;;
	*)	result=FAIL; FAIL=$((FAIL + 1)); FAILED+=("$name") ;;
	esac

	printf '  [%s] %-24s exit %d\n' "$result" "$name" "$rc"

	if [ "$result" = SKIP ]; then
		reason=$(grep -m1 -E '^SKIP:|\[SKIP\]' "$log" 2>/dev/null || true)
		[ -n "$reason" ] && printf '          %s\n' "$reason"
	elif [ "$result" = FAIL ]; then
		printf '          --- %s output (last 20 lines) ---\n' "$name"
		tail -n 20 "$log" | sed 's/^/          /'
	fi
}

echo "Z-family test runner"
echo "  root: $HERE"
if [ "$NO_HW" = 1 ]; then
	echo "  mode: --no-hw (hardware tests reported as SKIP)"
else
	echo "  mode: full (hardware tests run and may SKIP)"
fi
[ -n "$CARD" ] && echo "  card: $CARD"
echo

# Source-only, then hardware, then the fake-root helper tests. The hardware
# scripts take an optional CARD and self-skip with 77 when no card is present.
run_one z-family-names.sh       source
run_one z-family-smoke.sh       hw
run_one z-family-controls.sh    hw
run_one z-family-config.sh      hw
run_one z-family-probe.sh       hw
run_one z-enable-test.sh        source
run_one z-enable-guard.sh       source
run_one z-family-probe-test.sh  source

TOTAL=$((PASS + FAIL + SKIP))
echo
printf 'Summary: %d PASS, %d FAIL, %d SKIP (%d tests)\n' \
	"$PASS" "$FAIL" "$SKIP" "$TOTAL"

if [ "$FAIL" -gt 0 ]; then
	printf 'Failed: %s\n' "${FAILED[*]}"
	echo "RESULT: FAIL"
	exit 1
fi

echo "RESULT: PASS (SKIP is not a failure)"
exit 0
