#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# HISTORICAL: one-shot initramfs-tools addon for an experimental boot.
# The early-probe helper and the `zxr` module parameter it relied on were
# removed in the refactor (see docs/dev/reverse/05aa-removed-flags.md).
# The script is kept as a record; it refuses to build an addon now.
set -euo pipefail

if (( $# != 5 )); then
	echo "Usage: $0 KERNEL BASE_INITRD ZXR_MODULE CTEFX_BIN OUTPUT_CPIO" >&2
	exit 2
fi
kernel=$1
base=$(realpath -e -- "$2")
module=$(realpath -e -- "$3")
firmware=$(realpath -e -- "$4")
output=$(realpath -m -- "$5")
scripts=$(dirname -- "$(realpath -- "$0")")
probe="$scripts/zxr-early-probe.sh"
driver=snd-hda-codec-creative

if [[ ! -x $probe ]]; then
	echo "zxr-initramfs-addon: historical addon; zxr-early-probe.sh and" >&2
	echo "the 'zxr' module parameter are not in this tree. Use the" >&2
	echo "persistent udev/modprobe recipe in docs/ZXR.md instead." >&2
	exit 1
fi

[[ $(modinfo -F vermagic "$module") == "$kernel "* ]]
[[ $(modinfo -F depends "$module") == snd,snd-pcm,snd-hda-core ]]
module_firmware=$(modinfo -F firmware "$module")
module_params=$(modinfo -F parm "$module")
grep -qx 'ctefx.bin' <<< "$module_firmware"
grep -q '^zxr:' <<< "$module_params"
[[ -s "$firmware" && ! -e "$output" ]]

scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
mkdir "$scratch/base"
TMPDIR="$scratch" unmkinitramfs "$base" "$scratch/base"
order="$scratch/base/main/scripts/init-top/ORDER"
grep -q '^/scripts/init-top/udev ' "$order"
[[ $(readlink "$scratch/base/main/lib") == usr/lib ]]

overlay="$scratch/overlay"
install -d -m 0755 "$overlay/zxr-acm" "$overlay/scripts/init-top" \
	"$overlay/usr/lib/firmware"
{
	printf '/zxr-acm/probe || true\n'
	cat "$order"
} > "$overlay/scripts/init-top/ORDER"
install -m 0755 "$probe" "$overlay/zxr-acm/probe"
tree="$overlay/zxr-acm"
modules="$tree/lib/modules/$kernel"
install -d "$modules"
install -m 0644 "$module" "$modules/$driver.ko"
# Use kmod to interpret the host's enabled/parked AE options at early probe.
modprobe -c | awk '
	{ name = $2; gsub(/-/, "_", name) }
	name ~ /^(snd_hda_codec_creative|soundcore|snd|snd_timer|snd_pcm|snd_hda_core)$/ {
		if ($1 == "blacklist" || ($1 == "install" &&
		    (name == "snd_hda_codec_creative" || $3 ~ /(^|\/)(true|false)$/))) {
			print "Early probe conflicts with local kmod policy for " $2 > "/dev/stderr"
			exit 1
		}
		if ($1 == "options") print
	}' > "$tree/options.conf"
# A companion AE card can probe as soon as kmod registers the PCI driver.
for image in ctefx-desktop.bin ctefx-ae9-overlay.bin; do
	for prefix in creative-ae9/ ""; do
		path="/lib/firmware/$prefix$image"
		if [[ -f $path ]]; then
			install -Dm 0644 "$path" "$overlay/usr/lib/firmware/$prefix$image"
		fi
	done
done
install -m 0644 "$firmware" "$overlay/usr/lib/firmware/ctefx.bin"

for name in soundcore snd snd-timer snd-pcm snd-hda-core; do
	file=$(modinfo -k "$kernel" -F filename "$name")
	[[ $file == /lib/modules/"$kernel"/kernel/*/"$name.ko" ]]
	install -m 0644 "$file" "$modules/$name.ko"
done
for metadata in modules.order modules.builtin modules.builtin.modinfo; do
	touch "$modules/$metadata"
done
depmod -b "$tree" "$kernel"

(
	cd "$overlay"
	find scripts/init-top/ORDER usr/lib/firmware zxr-acm -print0 |
		LC_ALL=C sort -z | cpio --null --quiet -o -H newc --owner=0:0
) > "$scratch/addon.cpio"
# noclobber also protects an output created while the archive was being built.
(set -o noclobber; cat "$scratch/addon.cpio" > "$output")
