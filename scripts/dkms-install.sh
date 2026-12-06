#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (c) 2026 3xHelix
# Install the AE-9/ZxR driver as a DKMS module, so every new kernel gets it
# rebuilt automatically (Fedora's kernel-install hook runs dkms autoinstall;
# the matching kernel-devel package must be installed, as dnf does).
#
#   sudo scripts/dkms-install.sh            install this source tree's version
#                                            for every installed kernel with
#                                            headers (always incl. the running
#                                            one), or only the kernels given
#   sudo scripts/dkms-install.sh --remove   take the driver out of DKMS and
#                                            remove the boot wiring this
#                                            script installed
#   scripts/dkms-install.sh --check         show and verify the install
#                                            (no changes, no root)
#   scripts/dkms-install.sh --dry-run       print every write and command
#                                            without touching the system
#
# When a Sound Blaster ZxR (PCI 1102:0012, subsystem 1102:0033) is present,
# the install also writes the boot wiring that used to be a manual step:
#   /etc/modprobe.d/ae0-zxr-override.conf  (the snd_hda_intel hand-over plus the
#                                           snd_hda_intel fallback)
#   /etc/udev/rules.d/00-zxr-override.rules
#   /etc/udev/rules.d/89-zxr-pipewire.rules
#   /usr/share/alsa-card-profile/mixer/profile-sets/creative-zxr.conf
#   /usr/share/alsa-card-profile/mixer/paths/creative-zxr-output.conf
#   /etc/dracut.conf.d/ae9-omit.conf
#   /etc/modules-load.d/creative-ae9.conf
# It also installs the optional user-space DDL bridge as
# /usr/local/bin/zxr-ddl-bridge (mode 755) and records it in the
# installed-files manifest. The bridge is never started as a service here;
# docs/INSTALL-FROM-SOURCE.md shows the opt-in systemd --user unit.
# The Sound Blaster Z family is opt-in: ae9-z-enable goes to
# /usr/local/bin and config/z/z/ is staged under /usr/share/creative-ae9/z/
# (PipeWire rule/profile active but guarded; the PCI override inactive).
# The PCI address is read with `lspci -D -d 1102:0012` only to report/find the
# card; detection is by the PCI/device IDs (no zxr= module option exists) and
# the udev rule and modprobe override match by IDs, so moving the card does
# not need a re-run. --remove deletes only files this script installed (or
# adopted) and leaves the AE-9's own files, /lib/firmware and the mixer state
# alone.
#
# One install method per machine (by hand, DKMS, or a packaged akmod/kmod):
# each puts its own copy under /lib/modules and with two it's unclear which
# one loads. So older DKMS versions are removed, a hand-copied module in
# /lib/modules/<kernel>/extra/ is deleted first, the script refuses to run
# next to a packaged build, and it warns if any other copy is left.
set -euo pipefail

NAME=snd-hda-codec-creative
SRC=$(cd "$(dirname "$0")/.." && pwd)

DRY=0
DO_CHECK=0
DO_REMOVE=0
ZXR_BDF_OPT=
KERNELS=()
ORIG_ARGS=("$@")

usage() {
	cat <<'EOF'
Usage: scripts/dkms-install.sh [--dry-run] [--check | --remove] [KERNEL...]

Install this tree's snd-hda-codec-creative as a DKMS module for the
running kernel and every kernel with headers, and when a ZxR is present its
boot wiring (modprobe option, udev rules, PipeWire profile/path, dracut
omit, early-load file).

  (no option)    install; KERNEL... limits it to those kernels
  --check        show and verify DKMS, boot wiring, the Z-family opt-in files,
                 the ZxR firmware and the optional DDL bridge (installed
                 script, ffmpeg encoders, PCM 5)
  --remove       remove the DKMS module, tools and boot wiring this script
                 installed; firmware and mixer state are left alone
  --dry-run      print the exact writes and commands; touch nothing
  --zxr-bdf BDF  use BDF instead of auto-detecting the ZxR PCI address
  -h, --help     this help

A normal install also puts zxr-ddl-bridge and the Z-family opt-in helper
ae9-z-enable in /usr/local/bin (mode 755), and stages config/z/z/ under
/usr/share/creative-ae9/z/. The bridge is not enabled as a service: it stays
manually startable with `zxr-ddl-bridge --start`, and
docs/INSTALL-FROM-SOURCE.md shows the optional systemd --user unit.
--remove deletes only the installed copies.
EOF
}

while [ $# -gt 0 ]; do
	case $1 in
	--check) DO_CHECK=1; shift ;;
	--remove) DO_REMOVE=1; shift ;;
	--dry-run|-n) DRY=1; shift ;;
	--zxr-bdf)
		[ $# -ge 2 ] || { echo "ERROR: --zxr-bdf needs a PCI address" >&2; exit 2; }
		ZXR_BDF_OPT=$2
		shift 2
		;;
	--zxr-bdf=*)
		ZXR_BDF_OPT=${1#*=}
		shift
		;;
	--help|-h) usage; exit 0 ;;
	--) shift; KERNELS+=("$@"); break ;;
	-*) echo "ERROR: unknown option: $1" >&2; usage >&2; exit 2 ;;
	*) KERNELS+=("$1"); shift ;;
	esac
done

is_dry() { [ "$DRY" = 1 ]; }

# every copy of the module for a kernel, wherever it came from
copies() { find "/lib/modules/$1" -name "$NAME.ko*" 2>/dev/null | sort; }
# packaged builds, if any: the COPR akmod/kmod RPMs (akmod-creative-ae9,
# kmod-creative-ae9-<kernel>) and the DKMS packages (creative-ae9-dkms: RPM,
# .deb/PPA, AUR). Until 0.12.7 this asked rpm for "akmod-$NAME*", which no
# package is called, so it never refused.
packaged() {
	{
		command -v rpm >/dev/null &&
			rpm -qa 'akmod-creative-ae9*' 'kmod-creative-ae9*' 'creative-ae9-dkms*'
		command -v dpkg-query >/dev/null &&
			dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' creative-ae9-dkms 2>/dev/null |
			awk '$1 ~ /^ii/ {print $2}'
		command -v pacman >/dev/null && pacman -Q creative-ae9-dkms 2>/dev/null
	} 2>/dev/null | grep . || true
}

# The ZxR is 1102:0012 with subsystem 1102:0033. Enumerate with lspci as the
# docs say, then read the subsystem from sysfs (lspci's text can be localized
# and older versions do not print numeric subsystem IDs). Fall back to sysfs
# alone when lspci is missing.
detect_zxr_bdf() {
	local bdf d
	if command -v lspci >/dev/null 2>&1; then
		for bdf in $(lspci -D -d 1102:0012 2>/dev/null | awk '{print $1}' || true); do
			[ "$(cat "/sys/bus/pci/devices/$bdf/subsystem_vendor" 2>/dev/null || true)" = 0x1102 ] || continue
			[ "$(cat "/sys/bus/pci/devices/$bdf/subsystem_device" 2>/dev/null || true)" = 0x0033 ] || continue
			printf '%s\n' "$bdf"
			return 0
		done
	fi
	for d in /sys/bus/pci/devices/*; do
		[ "$(cat "$d/vendor" 2>/dev/null || true)" = 0x1102 ] || continue
		[ "$(cat "$d/device" 2>/dev/null || true)" = 0x0012 ] || continue
		[ "$(cat "$d/subsystem_device" 2>/dev/null || true)" = 0x0033 ] || continue
		printf '%s\n' "${d##*/}"
		return 0
	done
	return 0
}

valid_bdf() {
	printf '%s\n' "$1" | grep -Eq '^[0-9a-fA-F]{4}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2}\.[0-7]$'
}

if [ -n "$ZXR_BDF_OPT" ]; then
	if ! valid_bdf "$ZXR_BDF_OPT"; then
		echo "ERROR: invalid PCI address: $ZXR_BDF_OPT (want 0000:bb:dd.f)" >&2
		exit 2
	fi
	ZXR_BDF_OPT=$(printf '%s' "$ZXR_BDF_OPT" | tr 'A-F' 'a-f')
fi

# The ZxR uses the in-tree CA0132 image ctefx.bin. Fedora ships it as
# ctefx.bin.xz and Arch as ctefx.bin.zst; the kernel searches the
# kernel-versioned directories first, then /lib/firmware/updates and
# /lib/firmware. The AE-9 image creative-ae9/ctefx-desktop.bin is the same
# 655436-byte size but a different image; never alias it.
FW=/lib/firmware/ctefx.bin
FW_SIZE=655436
find_fw() {
	local d f kver
	local -a dirs

	kver=$(uname -r 2>/dev/null) || kver=
	if [ -n "$kver" ]; then
		dirs=("/lib/firmware/updates/$kver" /lib/firmware/updates
			"/lib/firmware/$kver" /lib/firmware)
	else
		dirs=(/lib/firmware/updates /lib/firmware)
	fi
	for d in "${dirs[@]}"; do
		for f in "$d/ctefx.bin" "$d/ctefx.bin.xz" "$d/ctefx.bin.zst"; do
			if [ -f "$f" ]; then
				FW=$f
				return 0
			fi
		done
	done
	return 1
}
fw_read() {
	case $FW in
	*.xz) xz -dc -- "$FW" ;;
	*.zst) zstd -dcq -- "$FW" ;;
	*) cat -- "$FW" ;;
	esac
}
fw_state() {
	local size hash
	find_fw || { echo "missing"; return 1; }
	case $FW in
	*.xz)
		command -v xz >/dev/null 2>&1 ||
			{ echo "compressed $FW but xz is not installed; cannot verify"; return 1; }
		;;
	*.zst)
		command -v zstd >/dev/null 2>&1 ||
			{ echo "compressed $FW but zstd is not installed; cannot verify"; return 1; }
		;;
	esac
	if ! size=$(fw_read | wc -c); then
		echo "cannot read $FW"
		return 1
	fi
	size=$(printf '%s' "$size" | tr -d '[:space:]')
	[ -n "$size" ] || size=0
	[ "$size" = "$FW_SIZE" ] || { echo "wrong size ($size, expected $FW_SIZE)"; return 1; }
	if command -v sha256sum >/dev/null 2>&1; then
		hash=$(fw_read | sha256sum 2>/dev/null | awk '{print $1}' || true)
		[ -n "$hash" ] || { echo "ok ($size bytes; sha256sum failed)"; return 0; }
		case $hash in
		90ba1de2*) echo "AE-9 image ($hash), not the ZxR image"; return 1 ;;
		dcf71cab*) echo "ok ($hash)"; return 0 ;;
		*) echo "ok (unrecognized image $hash; known-good ZxR is dcf71cab...)"; return 0 ;;
		esac
	fi
	echo "ok ($size bytes; sha256sum unavailable)"
	return 0
}

# Installed paths. CONFIG_FILES are the glue; ML is the early load.
MODPROBE=/etc/modprobe.d/ae0-zxr-override.conf
ZXR_UDEV=/etc/udev/rules.d/00-zxr-override.rules
ZXR_PW_RULE=/etc/udev/rules.d/89-zxr-pipewire.rules
PROFILE_SET=/usr/share/alsa-card-profile/mixer/profile-sets/creative-zxr.conf
PROFILE_PATH=/usr/share/alsa-card-profile/mixer/paths/creative-zxr-output.conf
Z_PW_RULE=/etc/udev/rules.d/89-z-pipewire.rules
Z_PROFILE_SET=/usr/share/alsa-card-profile/mixer/profile-sets/creative-z.conf
Z_PROFILE_PATH=/usr/share/alsa-card-profile/mixer/paths/creative-z-output.conf
Z_SHARE=/usr/share/creative-ae9/z
DRACUT=/etc/dracut.conf.d/ae9-omit.conf
DRACUT_PKG=/usr/lib/dracut/dracut.conf.d/ae9-omit.conf
ML=/etc/modules-load.d/creative-ae9.conf
MLSRC=$SRC/config/ae/ae9/ae9-modules-load.conf
MANIFEST=/var/lib/creative-ae9/installed-files
BIN=/usr/local/bin
Z_ENABLE=$BIN/ae9-z-enable
DDL_SRC=$SRC/scripts/z/zxr/zxr-ddl-bridge.sh
DDL_BRIDGE=$BIN/zxr-ddl-bridge
CONFIG_FILES=("$MODPROBE" "$ZXR_UDEV" "$ZXR_PW_RULE" "$PROFILE_SET" "$PROFILE_PATH" "$Z_PW_RULE" "$Z_PROFILE_SET" "$Z_PROFILE_PATH" "$Z_SHARE/00-z-override.rules" "$Z_SHARE/89-z-pipewire.rules" "$Z_SHARE/creative-z.conf" "$Z_SHARE/creative-z-output.conf" "$Z_SHARE/README.md" "$DRACUT")
MANAGED=("${CONFIG_FILES[@]}" "$ML" "$DDL_BRIDGE")

TOUCHED=()
INSTALL_DONE=0
CHANGED_INITRAMFS=0

manifest_has() {
	[ -r "$MANIFEST" ] || return 1
	grep -Fqx -- "$1" "$MANIFEST" 2>/dev/null
}
# our files all start with the SPDX line; a hand-installed copy of ours is
# safe to update, a file without it is the user's and is left alone
looks_like_ours() {
	[ -f "$1" ] || return 1
	grep -q 'SPDX-License-Identifier: GPL-2.0-or-later' "$1"
}

install_copy() {
	local src=$1 dst=$2 mode=${3:-644}
	if is_dry; then
		if [ -e "$dst" ] && cmp -s "$src" "$dst"; then
			printf '  = %s (already up to date)\n' "$dst"
		else
			printf '  install -Dm%s %s %s\n' "$mode" "$src" "$dst"
			case $dst in
			"$DRACUT") CHANGED_INITRAMFS=1 ;;
			esac
		fi
		return 0
	fi
	if [ -e "$dst" ] && cmp -s "$src" "$dst"; then
		printf '  = %s (already up to date)\n' "$dst"
		return 0
	fi
	if [ -e "$dst" ]; then
		if ! manifest_has "$dst" && ! looks_like_ours "$dst"; then
			printf '  ! %s exists and is not this script'"'"'s; left as it is\n' "$dst" >&2
			return 0
		fi
		cp -p "$dst" "$dst.zxr-install.bak"
	fi
	TOUCHED+=("$dst")
	install -Dm"$mode" "$src" "$dst"
	case $dst in
	"$DRACUT") CHANGED_INITRAMFS=1 ;;
	esac
	printf '  + %s\n' "$dst"
}

install_content() {
	local dst=$1 mode=$2 tmp
	tmp=$(mktemp)
	cat > "$tmp"
	if is_dry; then
		printf '  write %s (mode %s):\n' "$dst" "$mode"
		sed 's/^/    /' "$tmp"
		rm -f "$tmp"
		return 0
	fi
	install_copy "$tmp" "$dst" "$mode"
	rm -f "$tmp"
}

remove_file() {
	local dst=$1
	if is_dry; then
		if [ -e "$dst" ]; then printf '  rm -f %s\n' "$dst"; fi
		case $dst in
		"$DRACUT") CHANGED_INITRAMFS=1 ;;
		esac
		return 0
	fi
	if [ -e "$dst" ]; then
		rm -f "$dst" && printf '  - %s\n' "$dst"
		case $dst in
		"$DRACUT") CHANGED_INITRAMFS=1 ;;
		esac
	fi
}

rollback() {
	local rc=$? f
	if is_dry || [ "$INSTALL_DONE" = 1 ]; then
		return "$rc"
	fi
	if [ "${#TOUCHED[@]}" -gt 0 ]; then
		echo "ERROR: install failed; rolling back files written in this run" >&2
		for f in "${TOUCHED[@]}"; do
			if [ -e "$f.zxr-install.bak" ]; then
				mv -f "$f.zxr-install.bak" "$f"
				echo "  restored $f" >&2
			else
				rm -f "$f"
				echo "  removed $f" >&2
			fi
		done
	fi
	return "$rc"
}

# --- --check -------------------------------------------------------------
# The DDL bridge is optional user space: never open a PCM here, just report
# whether the installed script is current, whether ffmpeg can encode both
# formats, and whether the passthrough PCM is free. None of these change the
# driver's exit status: the bridge is opt-in.
ddl_check() {
	local card=${ZXR_CARD_ID:-ZxR} state mode missing= encs fmts
	local ac3=0 dca=0 spdif=0

	echo
	echo "DDL bridge (user space, no driver change):"
	if [ ! -e "$DDL_BRIDGE" ]; then
		echo "  WARN script installed: no ($DDL_BRIDGE; run without --check to install)"
	elif [ ! -x "$DDL_BRIDGE" ]; then
		echo "  WARN script installed: $DDL_BRIDGE is not executable (run without --check)"
	elif ! cmp -s "$DDL_SRC" "$DDL_BRIDGE"; then
		echo "  WARN script installed: $DDL_BRIDGE differs from this tree (run without --check to update)"
	elif manifest_has "$DDL_BRIDGE"; then
		mode=$(stat -c %a "$DDL_BRIDGE" 2>/dev/null || echo '?')
		echo "  OK   script installed: $DDL_BRIDGE (current, mode $mode, in manifest)"
	elif [ -e "$MANIFEST" ] && [ ! -r "$MANIFEST" ]; then
		mode=$(stat -c %a "$DDL_BRIDGE" 2>/dev/null || echo '?')
		echo "  WARN script installed: $DDL_BRIDGE (current, mode $mode; $MANIFEST is not readable without root)"
	else
		mode=$(stat -c %a "$DDL_BRIDGE" 2>/dev/null || echo '?')
		echo "  WARN script installed: $DDL_BRIDGE (current, mode $mode, but not in $MANIFEST)"
	fi

	if command -v ffmpeg >/dev/null 2>&1; then
		encs=$(ffmpeg -hide_banner -encoders 2>/dev/null || true)
		fmts=$(ffmpeg -hide_banner -formats 2>/dev/null || true)
		printf '%s\n' "$encs" | awk '$2 == "ac3" {f=1} END {exit f ? 0 : 1}' && ac3=1
		printf '%s\n' "$encs" | awk '$2 == "dca" {f=1} END {exit f ? 0 : 1}' && dca=1
		printf '%s\n' "$fmts" | awk '$2 == "spdif" {f=1} END {exit f ? 0 : 1}' && spdif=1
		[ "$ac3" = 1 ]   || missing="$missing ac3"
		[ "$dca" = 1 ]   || missing="$missing dca"
		[ "$spdif" = 1 ] || missing="$missing spdif"
		if [ -z "$missing" ]; then
			echo "  OK   ffmpeg encoders: ac3, dca (DTS), spdif muxer present"
		else
			echo "  WARN ffmpeg encoders: missing$missing (the bridge needs all three)"
		fi
	else
		echo "  WARN ffmpeg encoders: ffmpeg not found (the bridge needs ac3, dca and the spdif muxer)"
	fi

	if [ -r "/proc/asound/$card/pcm5p/sub0/status" ]; then
		state=$(sed -n '1{s/^state: //;p;}' "/proc/asound/$card/pcm5p/sub0/status" 2>/dev/null || true)
		case $state in
		closed)
			echo "  OK   PCM 5 free ($card pcm5p closed; read-only /proc/asound)"
			;;
		'')
			echo "  WARN PCM 5 state unknown ($card pcm5p has no readable state)"
			;;
		*)
			echo "  WARN PCM 5 busy ($card pcm5p state $state; stop the stream or suspend the optical sink)"
			;;
		esac
	elif [ -d "/proc/asound/$card/pcm5p" ]; then
		echo "  WARN PCM 5 state unknown ($card pcm5p has no sub0/status)"
	else
		echo "  WARN PCM 5 not found (card '$card' or pcm5p absent; not opened)"
	fi
}

z_check() {
	local f parm
	echo
	echo "Z-family opt-in:"
	if [ -x "$Z_ENABLE" ]; then
		if cmp -s "$SRC/scripts/z/z-enable" "$Z_ENABLE"; then
			echo "  OK   helper: $Z_ENABLE (current)"
		else
			echo "  WARN helper: $Z_ENABLE differs from this tree (run without --check to update)"
		fi
	else
		echo "  WARN helper: not installed ($Z_ENABLE; run without --check)"
	fi
	for f in "$Z_SHARE/00-z-override.rules" "$Z_SHARE/89-z-pipewire.rules" \
		 "$Z_SHARE/creative-z.conf" "$Z_SHARE/creative-z-output.conf"; do
		if [ -f "$f" ]; then echo "  OK   staged: $f"
		else echo "  WARN staged: missing $f"; fi
	done
	for f in "$Z_PW_RULE" "$Z_PROFILE_SET" "$Z_PROFILE_PATH"; do
		if [ -f "$f" ]; then echo "  OK   active: $f"
		else echo "  WARN active: missing $f"; fi
	done
	if [ -e /etc/udev/rules.d/00-z-override.rules ] ||
	   [ -e /etc/modprobe.d/ae0-z-override.conf ]; then
		echo "  WARN opt-in: active (ae9-z-enable --disable turns it off)"
	else
		echo "  OK   opt-in: inactive (default)"
	fi
	if command -v modinfo >/dev/null 2>&1; then
		parm=$(modinfo -F parm "$NAME" 2>/dev/null | grep '^z_family:' || true)
		if [ -n "$parm" ]; then
			echo "  OK   driver: $parm"
		else
			echo "  WARN driver: no z_family option (ae9-z-enable refuses)"
		fi
		parm=$(modinfo -F parm "$NAME" 2>/dev/null | grep '^z_probe_ready:' || true)
		if [ -n "$parm" ]; then
			echo "  OK   driver: $parm"
			if [ -r /sys/module/snd_hda_codec_creative/parameters/z_probe_ready ]; then
				echo "       running value: $(cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready)"
			fi
		else
			echo "  WARN driver: no z_probe_ready option (real enable refuses)"
		fi
	fi
	return 0
}

if [ "$DO_CHECK" = 1 ]; then
	rc=0
	k=$(uname -r)
	echo "kernel $k:"
	echo "  DKMS:     $( (command -v dkms >/dev/null && dkms status -m "$NAME" 2>/dev/null) | grep . || echo none)"
	echo "  packages: $(packaged | tr '\n' ' ' | grep . || echo none)"
	echo "  copies:"
	copies "$k" | sed 's/^/    /' | grep . || echo "    none (the driver isn't installed for this kernel)"
	echo "  modprobe loads: $(modinfo -k "$k" -n "$NAME" 2>/dev/null || echo nothing)"
	mlfile=$(ls /etc/modules-load.d/creative-ae9.conf /usr/lib/modules-load.d/creative-ae9.conf 2>/dev/null | head -n1 || true)
	[ -n "$mlfile" ] || mlfile="none (udev only: the DSP's first start can fail on cold boots)"
	echo "  early load at boot: $mlfile"
	[ "$(copies "$k" | wc -l)" -le 1 ] || echo "  WARNING: more than one copy; keep one install method and remove the others" >&2

	echo
	echo "boot wiring:"
	if command -v dracut >/dev/null 2>&1; then
		dracut_ok=0
		for f in "$DRACUT" "$DRACUT_PKG"; do
			if [ -f "$f" ] && grep -Fq 'omit_drivers' "$f" &&
				grep -Fq "$NAME" "$f"; then
				echo "  OK   $f"
				dracut_ok=1
				break
			fi
		done
		if [ "$dracut_ok" = 0 ]; then
			echo "  FAIL $DRACUT: missing omit_drivers for $NAME"
			rc=1
		fi
	else
		echo "  OK   dracut not installed; no omit config needed"
	fi
	if [ -n "$mlfile" ] && [ -f "$mlfile" ] && grep -qxF "$NAME" "$mlfile"; then
		echo "  OK   $mlfile"
	elif [ "$mlfile" = "none (udev only: the DSP's first start can fail on cold boots)" ]; then
		echo "  FAIL $ML: missing early-load file"
		rc=1
	elif [ -f "$mlfile" ] && ! grep -qxF "$NAME" "$mlfile"; then
		echo "  FAIL $mlfile: does not load $NAME"
		rc=1
	fi

	ddl_check
	z_check

	if [ -n "$ZXR_BDF_OPT" ]; then
		bdf=$ZXR_BDF_OPT
	elif bdf=$(detect_zxr_bdf) && [ -n "$bdf" ]; then
		:
	else
		bdf=
	fi
	if [ -z "$bdf" ]; then
		echo
		echo "ZxR: no 1102:0012 device with subsystem 1102:0033 found; ZxR wiring and firmware not checked"
		[ "$rc" = 0 ] && echo "OK" || echo "incomplete"
		exit "$rc"
	fi
	echo
	echo "ZxR: $bdf (1102:0012/1102:0033)"
	find_fw || true
	if state=$(fw_state); then
		echo "  OK   firmware: $FW ($state)"
	else
		echo "  FAIL firmware: $FW: $state"
		rc=1
	fi

	if [ -f "$MODPROBE" ]; then
		# Assert the IDs on the first install line modprobe will use, not
		# just anywhere in the file (the comments already mention them).
		inst=$(awk '$1 == "install" && $2 == "snd_hda_intel" { print; exit }' "$MODPROBE") || inst=
		if [ -n "$inst" ] &&
			printf '%s\n' "$inst" | grep -Fq '0x0012' &&
			printf '%s\n' "$inst" | grep -Fq '0x0033' &&
			printf '%s\n' "$inst" | grep -Fq '0x0071' &&
			printf '%s\n' "$inst" | grep -Fq '0x0081'; then
			echo "  OK   $MODPROBE (snd_hda_intel fallback covers the ZxR, AE-7 and AE-9)"
		else
			echo "  FAIL $MODPROBE: no snd_hda_intel install fallback for 1102:0012/0033 and 1102:0010/0071/0081"
			rc=1
		fi
	else
		echo "  FAIL $MODPROBE: missing"
		rc=1
	fi

	if [ -f "$ZXR_UDEV" ] && grep -Fq 'ATTR{device}=="0x0012"' "$ZXR_UDEV" &&
		grep -Fq 'ATTR{subsystem_device}=="0x0033"' "$ZXR_UDEV" &&
		grep -Fq "ATTR{driver_override}=\"$NAME\"" "$ZXR_UDEV" &&
		grep -Fq 'drivers_probe' "$ZXR_UDEV"; then
		echo "  OK   $ZXR_UDEV"
	else
		echo "  FAIL $ZXR_UDEV: missing the 1102:0012/0033 match, driver_override or drivers_probe"
		rc=1
	fi

	if [ -f "$ZXR_PW_RULE" ] && grep -Fq 'ACP_PROFILE_SET}="creative-zxr.conf"' "$ZXR_PW_RULE"; then
		echo "  OK   $ZXR_PW_RULE"
	else
		echo "  FAIL $ZXR_PW_RULE: missing ACP_PROFILE_SET}=\"creative-zxr.conf\""
		rc=1
	fi

	for f in "$PROFILE_SET" "$PROFILE_PATH"; do
		if [ -f "$f" ]; then
			echo "  OK   $f"
			case $f in
			"$PROFILE_SET") src=$SRC/config/z/zxr/creative-zxr.conf ;;
			"$PROFILE_PATH") src=$SRC/config/z/zxr/creative-zxr-output.conf ;;
			esac
			if [ -n "${src:-}" ] && ! cmp -s "$src" "$f"; then
				echo "  WARN $f differs from this tree (re-run without --check to update)"
			fi
		else
			echo "  FAIL $f: missing"
			rc=1
		fi
	done

	if command -v lspci >/dev/null 2>&1 &&
		lspci -D -nnk -s "$bdf" 2>/dev/null | grep -Fq "Kernel driver in use: $NAME"; then
		echo "  OK   $bdf is bound to $NAME"
	else
		echo "  WARN $bdf is not bound to $NAME right now"
	fi

	echo
	[ "$rc" = 0 ] && echo "ZxR install: OK" || echo "ZxR install: incomplete"
	exit "$rc"
fi

# --- root and prerequisites ---------------------------------------------
if ! is_dry && [ "$(id -u)" != 0 ]; then
	exec sudo "$0" "${ORIG_ARGS[@]}"
fi
if ! command -v dkms >/dev/null; then
	if is_dry; then
		echo "note: dkms isn't installed; a real install would stop here (sudo dnf install dkms)" >&2
	else
		echo "dkms isn't installed (sudo dnf install dkms)" >&2
		exit 1
	fi
fi
if [ "$DO_REMOVE" != 1 ] && [ -n "$(packaged)" ]; then
	echo "ERROR: a packaged build of the driver is installed:" >&2
	packaged | sed 's/^/  /' >&2
	echo "Use one install method: remove the package first (sudo dnf remove ...), or keep it and skip DKMS." >&2
	exit 1
fi

# The command-line tools the packages put in /usr/bin (SbAe9-SBC looks for
# ae9-hp-profile on the PATH); a source install puts them in /usr/local/bin.
TOOLS=(ae/ae9/ae9-get-firmware.sh ae/ae9/ae9-full-dump.sh
       ae/ae9/ae9-dsp-snapshot.sh ae/ae9/ae9-read-stress.sh
       ae/ae9/ae9-optical-passthrough ae/ae9/ae9-hp-profile
       ae/ae9/ae9-reload.sh ae/ae7/ae7-enable z/z-enable)
# the Sound Blaster AE-7's opt-in pair (experimental), where ae9-ae7-enable
# in /usr/local/bin finds it (the packages: /usr/share/creative-ae9/ae7)
AE7SHARE=/usr/local/share/creative-ae9/ae7
# the firmware extractors, where ae9-get-firmware in /usr/local/bin finds them
EXTRACTORS=(extract_firmware.py extract_overlay.py extract_hpeq.py)
SHARE=/usr/local/share/creative-ae9
# The source tools are installed under the package's names. z-enable becomes
# ae9-z-enable (the package name), not plain z-enable.
tool_dest() {
	case $1 in
	z/z-enable) echo ae9-z-enable ;;
	*) echo "${1##*/}" | sed 's/\.sh$//' ;;
	esac
}
tools_install() {
	local t
	if is_dry; then
		for t in "${TOOLS[@]}"; do echo "  install -Dm755 $SRC/scripts/$t $BIN/$(tool_dest "$t")"; done
		for t in "${EXTRACTORS[@]}"; do echo "  install -Dm644 $SRC/$t $SHARE/$t"; done
		echo "  install -Dm644 $SRC/config/ae/ae7/00-ae7-override.rules $AE7SHARE/00-ae7-override.rules"
		echo "  install -Dm644 $SRC/config/ae/ae7/ae7-override.conf $AE7SHARE/ae7-override.conf"
		return 0
	fi
	for t in "${TOOLS[@]}"; do install -Dm755 "$SRC/scripts/$t" "$BIN/$(tool_dest "$t")"; done
	for t in "${EXTRACTORS[@]}"; do install -Dm644 "$SRC/$t" "$SHARE/$t"; done
	install -Dm644 "$SRC/config/ae/ae7/00-ae7-override.rules" "$AE7SHARE/00-ae7-override.rules"
	install -Dm644 "$SRC/config/ae/ae7/ae7-override.conf" "$AE7SHARE/ae7-override.conf"
}
tools_remove() {
	local t
	if is_dry; then
		for t in "${TOOLS[@]}"; do echo "  rm -f $BIN/$(tool_dest "$t")"; done
		for t in "${EXTRACTORS[@]}"; do echo "  rm -f $SHARE/$t"; done
		echo "  rm -f $AE7SHARE/00-ae7-override.rules $AE7SHARE/ae7-override.conf"
		echo "  rmdir $AE7SHARE $SHARE (if empty)"
		return 0
	fi
	for t in "${TOOLS[@]}"; do rm -f "$BIN/$(tool_dest "$t")"; done
	for t in "${EXTRACTORS[@]}"; do rm -f "$SHARE/$t"; done
	rm -f "$AE7SHARE/00-ae7-override.rules" "$AE7SHARE/ae7-override.conf"
	rmdir "$AE7SHARE" "$SHARE" 2>/dev/null || true
}

# The optional user-space DDL bridge. It is a plain script, not a service:
# installing a user unit from a root-run installer would target the wrong
# user manager, so the unit stays an opt-in template in config/.
ddl_install() {
	echo "DDL bridge:"
	install_copy "$DDL_SRC" "$DDL_BRIDGE" 755
}
ddl_remove() {
	if [ ! -e "$DDL_BRIDGE" ]; then
		return 0
	fi
	if manifest_has "$DDL_BRIDGE" || looks_like_ours "$DDL_BRIDGE"; then
		remove_file "$DDL_BRIDGE"
	else
		echo "  ! $DDL_BRIDGE is not this script's; left as it is"
	fi
}

# Early load at boot (systemd-modules-load), as every package does from
# /usr/lib/modules-load.d: loaded by udev alone, the DSP's first start
# failed on 11 of 26 cold boots (0.10.1). A source install missed it until
# 0.12.10 (arkhodakov, PR #3). An existing file is left alone, also one
# an older pre-refactor helper parked (.off-vfio) or masked (-> /dev/null);
# --remove deletes it only while it is still ours.
early_install() {
	if [ -e "$ML" ] || [ -L "$ML" ] || [ -e "$ML.off-vfio" ]; then
		echo "early load: $ML already there (left as it is)"
		return 0
	fi
	install_copy "$MLSRC" "$ML" 644
}
early_remove() {
	if [ -f "$ML" ] && [ ! -L "$ML" ] &&
		{ manifest_has "$ML" || cmp -s "$MLSRC" "$ML"; }; then
		remove_file "$ML"
	fi
	return 0
}

# The ZxR-specific boot wiring. Both the modprobe override and the udev
# rule match by PCI IDs, so moving the card to another slot needs no re-run.
write_zxr_modprobe() {
	install_content "$MODPROBE" 644 <<'EOF'
# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (c) 2026 3xHelix
# Sound Blaster ZxR: hand the ZxR (PCI 1102:0012, subsystem 1102:0033)
# to snd-hda-codec-creative instead of the in-tree snd_hda_intel + ca0132.
# The card is identified by its PCI subsystem and codec IDs, so no
# per-slot module option is needed. `dkms-install.sh --remove` deletes
# this file.

# Fallback for 00-zxr-override.rules: snd_hda_intel must not grab the ZxR
# before udev has handed it over. modprobe uses the first "install" line it
# reads for a module, and this file is read before ae7-override.conf and
# ae9-override.conf, so it also marks an AE-7 (subsystem 0x0081) and an
# AE-9 (0x0071), exactly as those files do.
install snd_hda_intel for d in /sys/bus/pci/devices/*; do [ "$(cat $d/vendor)" = 0x1102 ] || continue; dev=$(cat $d/device); sub=$(cat $d/subsystem_device); if { [ "$dev" = 0x0010 ] && { [ "$sub" = 0x0071 ] || [ "$sub" = 0x0081 ]; }; } || { [ "$dev" = 0x0012 ] && [ "$sub" = 0x0033 ]; }; then echo snd-hda-codec-creative > $d/driver_override; fi; done 2>/dev/null; exec /sbin/modprobe --ignore-install snd_hda_intel $CMDLINE_OPTS
EOF
}

zxr_config_install() {
	echo "ZxR boot wiring for $ZXR_BDF:"
	write_zxr_modprobe
	install_copy "$SRC/config/z/zxr/00-zxr-override.rules" "$ZXR_UDEV" 644
	install_copy "$SRC/config/z/zxr/89-zxr-pipewire.rules" "$ZXR_PW_RULE" 644
	install_copy "$SRC/config/z/zxr/creative-zxr.conf" "$PROFILE_SET" 644
	install_copy "$SRC/config/z/zxr/creative-zxr-output.conf" "$PROFILE_PATH" 644
}

z_config_install() {
	local f
	echo "Z-family config (PipeWire active; ae9-z-enable installed; override inactive):"
	install_copy "$SRC/config/z/z/89-z-pipewire.rules" "$Z_PW_RULE" 644
	install_copy "$SRC/config/z/z/creative-z.conf" "$Z_PROFILE_SET" 644
	install_copy "$SRC/config/z/z/creative-z-output.conf" "$Z_PROFILE_PATH" 644
	# The helper reads its source files from here (packages use the same
	# path). Keep the full set, not only the inactive override.
	for f in 00-z-override.rules 89-z-pipewire.rules creative-z.conf creative-z-output.conf README.md; do
		install_copy "$SRC/config/z/z/$f" "$Z_SHARE/$f" 644
	done
}

shared_config_install() {
	echo "initramfs/early-load wiring:"
	if command -v dracut >/dev/null 2>&1; then
		install_copy "$SRC/config/ae/ae9/ae9-omit.conf" "$DRACUT" 644
	else
		echo "  = $DRACUT (dracut not installed; not needed)"
	fi
	z_config_install
}

config_remove() {
	local f
	echo "boot wiring:"
	for f in "${CONFIG_FILES[@]}"; do
		[ -e "$f" ] || continue
		if [ "$f" = "$DRACUT" ]; then
			if ! command -v dracut >/dev/null 2>&1; then
				echo "  = $f (dracut not installed; left as it is)"
			elif cmp -s "$SRC/config/ae/ae9/ae9-omit.conf" "$f"; then
				remove_file "$f"
			else
				echo "  ! $f differs from this tree's copy; left as it is"
			fi
			continue
		fi
		if manifest_has "$f" || looks_like_ours "$f"; then
			remove_file "$f"
		else
			echo "  ! $f is not this script's; left as it is"
		fi
	done
}

manifest_write() {
	local f tmp
	if is_dry; then
		printf '  write %s:\n' "$MANIFEST"
		for f in "${MANAGED[@]}"; do
			[ -e "$f" ] || continue
			if manifest_has "$f" || looks_like_ours "$f"; then
				printf '    %s\n' "$f"
			fi
		done
		return 0
	fi
	install -d "${MANIFEST%/*}"
	tmp=$(mktemp "${MANIFEST}.XXXXXX")
	{
		echo "# installed by scripts/dkms-install.sh; --remove deletes these"
		for f in "${MANAGED[@]}"; do
			[ -e "$f" ] || continue
			if manifest_has "$f" || looks_like_ours "$f"; then
				echo "$f"
			fi
		done
	} | sort -u > "$tmp"
	chmod 0644 "$tmp"
	mv -f "$tmp" "$MANIFEST"
	printf '  = %s\n' "$MANIFEST"
}

manifest_remove() {
	if [ -f "$MANIFEST" ]; then
		if is_dry; then
			printf '  rm -f %s\n' "$MANIFEST"
		else
			rm -f "$MANIFEST"
			rmdir "${MANIFEST%/*}" 2>/dev/null || true
		fi
	fi
}

# The initramfs omit only takes effect after a rebuild. Pick the
# distribution's tool, as restore-stock-audio.sh does.
initramfs_cmd() {
	local k=$1
	if command -v update-initramfs >/dev/null 2>&1; then
		echo "update-initramfs -u -k $k"
	elif command -v mkinitcpio >/dev/null 2>&1; then
		echo "mkinitcpio -P"
	elif command -v dracut >/dev/null 2>&1; then
		if [ -e "/boot/initramfs-$k.img" ]; then
			echo "dracut --force /boot/initramfs-$k.img $k"
		else
			echo "dracut --force --kver $k"
		fi
	fi
}

rebuild_initramfs() {
	local cmd
	[ "$CHANGED_INITRAMFS" = 1 ] || return 0
	cmd=$(initramfs_cmd "$(uname -r)")
	if [ -z "$cmd" ]; then
		echo "warning: no dracut/update-initramfs/mkinitcpio found; rebuild the initramfs before rebooting" >&2
		return 1
	fi
	if is_dry; then
		echo "  $cmd"
		return 0
	fi
	echo "initramfs: $cmd"
	# shellcheck disable=SC2086
	$cmd || { echo "warning: $cmd failed; rebuild the initramfs before rebooting" >&2; return 1; }
}

# Clear the runtime driver_override left on a ZxR, so --remove does not leave
# the PCI function marked for a driver that is gone. Reboot also clears it.
clear_override() {
	local d
	for d in /sys/bus/pci/devices/*; do
		[ "$(cat "$d/vendor" 2>/dev/null || true)" = 0x1102 ] || continue
		[ "$(cat "$d/device" 2>/dev/null || true)" = 0x0012 ] || continue
		[ "$(cat "$d/subsystem_device" 2>/dev/null || true)" = 0x0033 ] || continue
		[ "$(cat "$d/driver_override" 2>/dev/null || true)" = "$NAME" ] || continue
		if is_dry; then
			echo "  would clear driver_override on ${d##*/}"
		elif echo > "$d/driver_override"; then
			echo "  ${d##*/}: driver_override cleared"
		fi
	done
}

registered() {
	dkms status -m "$NAME" 2>/dev/null |
		sed -n "s#^$NAME/\([^,: ]*\).*#\1#p" | sort -u || true
}

# Take a version out of DKMS and /usr/src. dkms remove can return non-zero
# even after removing it (2026-11-04: the module was gone but the script
# stopped there, leaving no driver), so don't let that stop the install.
drop() {
	if is_dry; then
		echo "  would: dkms remove -m $NAME -v $1 --all"
		echo "  would: rm -rf /var/lib/dkms/$NAME/$1"
		return 0
	fi
	dkms remove -m "$NAME" -v "$1" --all || echo "note: dkms remove $1 returned $?, carrying on" >&2
	rm -rf "/usr/src/$NAME-$1" "/var/lib/dkms/$NAME/$1"
}

# --- --remove ------------------------------------------------------------
if [ "$DO_REMOVE" = 1 ]; then
	# The Z-family opt-in is opt-in user state, like the AE-7's. Turn it off
	# before the helper and the staged files go; otherwise the generated
	# /etc files would name a driver that is no longer installed.
	if [ -e /etc/udev/rules.d/00-z-override.rules ] ||
	   [ -e /etc/modprobe.d/ae0-z-override.conf ]; then
		if is_dry; then
			echo "  would: ae9-z-enable --disable"
		else
			bash "$SRC/scripts/z/z-enable" --disable ||
				echo "warning: ae9-z-enable --disable failed: the Z opt-in files in /etc are left as they are; see docs/cards/Z.md" >&2
		fi
	fi
	config_remove
	# the AE-7 opt-in on: turn it off, as the packages' removal does (an
	# AE-7 not behind a Tsi381 bridge, or not visible right now, is parked;
	# a Tsi381 one goes back to the in-tree driver). This tree's copy of
	# ae9-ae7-enable. If it fails, the opt-in files stay: they name a driver
	# that's gone, so the AE-7 is left with no driver rather than handed to
	# snd_hda_intel.
	if [ -e /etc/modprobe.d/ae7-override.conf ] || [ -e /etc/udev/rules.d/00-ae7-override.rules ]; then
		if is_dry; then
			echo "  would: ae9-ae7-enable --disable"
		else
			bash "$SRC/scripts/ae/ae7/ae7-enable" --disable ||
				echo "warning: ae9-ae7-enable --disable failed: the AE-7's files in /etc are left as they are (the card stays without a driver); see docs/AE7.md" >&2
		fi
	fi
	tools_remove
	ddl_remove
	early_remove
	manifest_remove
	clear_override
	for v in $(registered); do drop "$v"; done
	for d in /usr/src/"$NAME"-*; do
		if [ -d "$d" ]; then
			if is_dry; then
				echo "  would: rm -rf $d"
			else
				rm -rf "$d"
			fi
		fi
	done
	if is_dry; then
		echo "  depmod -a $(uname -r)"
	else
		depmod -a "$(uname -r)" || echo "warning: depmod -a failed" >&2
	fi
	rebuild_initramfs || true
	if is_dry; then
		echo "dry-run: would remove $NAME from DKMS, the tools in $BIN (including"
		echo "zxr-ddl-bridge and ae9-z-enable), and the boot wiring this script installed; nothing was changed"
	else
		echo "removed from DKMS, $BIN (including zxr-ddl-bridge and ae9-z-enable), and the boot wiring"
		echo "this script installed; /lib/firmware/ctefx.bin and the saved mixer"
		echo "state are left alone"
		left=$(copies "$(uname -r)")
		[ -z "$left" ] || { echo "still installed for $(uname -r) (not by DKMS):"; echo "$left" | sed 's/^/  /'; }
	fi
	exit 0
fi

# --- install -------------------------------------------------------------
VER=$(sed -n 's/^#define CREATIVE_DRV_VERSION[[:space:]]*"\(.*\)"/\1/p' "$SRC/cards/common/creative.h")
[ -n "$VER" ] || { echo "no CREATIVE_DRV_VERSION in cards/common/creative.h" >&2; exit 1; }

if [ -n "$ZXR_BDF_OPT" ]; then
	ZXR_BDF=$ZXR_BDF_OPT
else
	ZXR_BDF=$(detect_zxr_bdf)
fi

# Preflight before any write: a ZxR without the right firmware would install
# a driver that cannot start its DSP.
if [ -n "$ZXR_BDF" ]; then
	find_fw || true
	if state=$(fw_state); then
		echo "ZxR: $ZXR_BDF, firmware $FW: $state"
		case $state in
		*unrecognized*) echo "warning: $FW is not the known-good ZxR image (dcf71cab...)" >&2 ;;
		esac
	else
		echo "ERROR: $FW: $state" >&2
		echo "The ZxR needs the 655436-byte in-tree CA0132 image, not the AE-9 ctefx-desktop.bin." >&2
		echo "Install it from linux-firmware (or see docs/ZXR.md) and run this again; nothing was changed." >&2
		exit 1
	fi
else
	echo "ZxR: no 1102:0012/1102:0033 card found; skipping the ZxR boot wiring"
	echo "     (plug the card in and re-run, or pass --zxr-bdf)"
fi

if ! is_dry; then
	trap rollback EXIT
fi

# Drop every registered version (including this one, so a re-run picks up
# changed source), then copy the source to /usr/src.
for v in $(registered); do drop "$v"; done
for d in /usr/src/"$NAME"-*; do
	if [ -d "$d" ]; then
		if is_dry; then
			echo "  would: rm -rf $d"
		else
			rm -rf "$d"
		fi
	fi
done	# leftovers

DEST=/usr/src/$NAME-$VER
# Include the experimental board sources pulled in by the common objects.
sources=("$SRC"/Makefile "$SRC"/creative*.c)
if is_dry; then
	echo "  mkdir -p $DEST"
	printf '  cp %s %s/\n' "${sources[*]}" "$DEST"
	echo "  cp -r $SRC/cards $DEST/"
	printf '  sed PACKAGE_VERSION=%s %s/dkms.conf > %s/dkms.conf\n' "$VER" "$SRC" "$DEST"
	echo "  dkms add -m $NAME -v $VER"
else
	mkdir -p "$DEST"
	cp "${sources[@]}" "$DEST"/
	cp -r "$SRC/cards" "$DEST/"
	sed "s/^PACKAGE_VERSION=.*/PACKAGE_VERSION=\"$VER\"/" "$SRC/dkms.conf" > "$DEST/dkms.conf"
	dkms add -m "$NAME" -v "$VER"
fi

# Every installed kernel with headers, not just the running one: the old
# version was just removed from all of them, and after a kernel update
# without a reboot (running kernel's headers gone) building only for
# `uname -r` left no driver for the next boot (Kaiba, 2026-11-08).
if [ ${#KERNELS[@]} -gt 0 ]; then
	kernels=("${KERNELS[@]}")
else
	kernels=("$(uname -r)")
	for d in /lib/modules/*/; do
		k=$(basename "$d")
		[ "$k" = "$(uname -r)" ] || [ ! -e "$d/build" ] || kernels+=("$k")
	done
fi
built=0
for k in "${kernels[@]}"; do
	if [ ! -d "/lib/modules/$k/build" ]; then
		echo "skipping $k: no kernel headers (install that kernel's headers / kernel-devel)" >&2
		continue
	fi
	if is_dry; then
		echo "  rm -f /lib/modules/$k/extra/$NAME.ko"
		echo "  dkms build -m $NAME -v $VER -k $k"
		echo "  dkms install -m $NAME -v $VER -k $k --force"
		built=$((built + 1))
		continue
	fi
	rm -f "/lib/modules/$k/extra/$NAME.ko"	# the hand-copied one
	# the module's old AE-9 name must not shadow the generic one
	rm -f "/lib/modules/$k/updates/$NAME-ae9.ko" \
	      "/lib/modules/$k/updates/$NAME-ae9.ko.xz" \
	      "/lib/modules/$k/updates/$NAME-ae9.ko.zst" \
	      "/lib/modules/$k/extra/$NAME-ae9.ko" \
	      "/lib/modules/$k/extra/$NAME-ae9.ko.xz" \
	      "/lib/modules/$k/extra/$NAME-ae9.ko.zst"
	# one failed kernel doesn't stop the others
	if dkms build -m "$NAME" -v "$VER" -k "$k" && dkms install -m "$NAME" -v "$VER" -k "$k" --force; then
		built=$((built + 1))
	else
		echo "WARNING: the build for $k failed; the other kernels go on" >&2
	fi
done
if is_dry; then
	echo "  dkms status -m $NAME"
else
	dkms status -m "$NAME"
fi
[ "$built" -gt 0 ] || { echo "ERROR: built for no kernel; don't reboot until this is fixed" >&2; exit 1; }
# the running kernel may have lost its headers to an update: then the
# kernel you boot next is what matters
if ! is_dry && ! modinfo -k "$(uname -r)" -n "$NAME" >/dev/null 2>&1; then
	echo "note: not installed for the running kernel $(uname -r) (no headers?); built for: ${kernels[*]}" >&2
fi
tools_install
ddl_install
echo "tools: $(for t in "${TOOLS[@]}"; do printf '%s ' "$(tool_dest "$t")"; done)in $BIN"
echo "opt-in files: $AE7SHARE (AE-7), $Z_SHARE (Z/Zx/Z SE)"
echo "DDL bridge: $DDL_BRIDGE (manual start: zxr-ddl-bridge --start; not a service)"
early_install
if [ -n "$ZXR_BDF" ]; then
	zxr_config_install
fi
shared_config_install
manifest_write
rebuild_initramfs || true

if ! is_dry; then
	INSTALL_DONE=1
	for f in "${TOUCHED[@]}"; do rm -f "$f.zxr-install.bak"; done
fi

if is_dry; then
	echo "dry-run: would install $NAME $VER in DKMS, built for $built kernel(s); nothing was changed"
	if [ -n "$ZXR_BDF" ]; then
		echo "dry-run: would install the ZxR boot wiring for $ZXR_BDF"
	fi
	echo
	echo "next (after a real install):"
else
	echo "done: $NAME $VER is in DKMS, built for $built kernel(s);"
	echo "new kernels get it built automatically."
	if [ -n "$ZXR_BDF" ]; then
		echo "ZxR: $ZXR_BDF boot wiring installed"
	fi
	echo
	echo "next:"
fi
echo "  sudo ae9-reload        # or reboot; new kernels load it automatically"
echo "  sudo alsactl store     # after the card is up: save the mixer state"
for k in "${kernels[@]}"; do
	if [ "$(copies "$k" | wc -l)" -gt 1 ]; then
		echo "WARNING: more than one copy of the module for $k:" >&2
		copies "$k" | sed 's/^/  /' >&2
		echo "Only the DKMS one (above) should stay; delete the others and run: sudo depmod -a $k" >&2
	fi
done
