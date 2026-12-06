# Installing from source

For distributions without a package, or to run a build of your own. The
packages (COPR, PPA, .deb) do all of this for you; see the
[README](../README.md#install). One install method per machine (see
[below](#one-install-method-per-machine)).

1. [Firmware](#1-firmware)
2. [Build and install the driver](#2-build-and-install-the-driver)
3. [Hand the card to this driver](#3-hand-the-card-to-this-driver)
4. [PipeWire profiles](#4-pipewire-profiles-stereo-and-51)
5. [DDL bridge (optional)](#5-ddl-bridge-optional)
6. [Testing a new build](#6-testing-a-new-build)

Reboot after setup. A full power-off (PSU off) is the safest first start.

## 1. Firmware

Same as with the packages: `sudo scripts/ae/ae9/ae9-get-firmware.sh
~/Downloads/AECMDMasterInstaller_3.4.92.00.exe` from this repository (see the
[README](../README.md#firmware)).

By hand, from `CtxHda.sys` (`AESeriesDriver/Driver/AMD64/CtxHda.sys` in
Creative's installer; a Windows install has it as
`C:\Windows\System32\drivers\CtxHda.sys`):

```sh
python3 extract_firmware.py /path/to/CtxHda.sys ctefx-desktop.bin   # main DSP image
python3 extract_overlay.py  /path/to/CtxHda.sys ctefx-ae9-overlay.bin
sudo install -Dm644 -t /lib/firmware/creative-ae9 ctefx-desktop.bin ctefx-ae9-overlay.bin
```

and the headphone profiles from an unpacked installer (`innoextract
AECMDMasterInstaller_3.4.92.00.exe`):

```sh
python3 extract_hpeq.py tmp/AE9HPEQ hp/
sudo mkdir -p /lib/firmware/creative-ae9/hp && sudo cp hp/*.bin /lib/firmware/creative-ae9/hp/
```

The scripts refuse a different image unless you pass `--force`. The AE-7
uses the same two files ([AE7.md](AE7.md#turning-it-on)).

## 2. Build and install the driver

**With DKMS** (recommended): new kernels get the driver rebuilt
automatically, nothing to redo after a kernel update.

```sh
sudo dnf install dkms kernel-devel     # once (Fedora; Debian/Ubuntu: sudo apt install dkms linux-headers-$(uname -r); Arch: sudo pacman -S dkms linux-headers)
sudo scripts/dkms-install.sh
```

Run the script again after updating the driver source (it replaces the old
version). It also:

- puts the command-line tools (`ae9-reload`, `ae9-hp-profile`,
  `ae9-full-dump`, `ae9-get-firmware`, `ae9-ae7-enable`, `ae9-z-enable`
  and the others the packages install) in `/usr/local/bin`; SbAe9-SBC's
  "Make custom profile…" needs `ae9-hp-profile`;
- puts the firmware extractors `ae9-get-firmware` uses in
  `/usr/local/share/creative-ae9/` (since 0.13.1);
- installs the optional user-space DDL bridge as
  `/usr/local/bin/zxr-ddl-bridge` (mode 755) and records it in the
  installed-files manifest; it never installs or enables a service, so the
  bridge stays manually startable ([section 5](#5-ddl-bridge-optional));
- installs `/etc/modules-load.d/creative-ae9.conf` (since 0.12.10), so the
  driver loads early at boot as with the packages (an existing file is left
  alone);
- when a Sound Blaster ZxR (PCI `1102:0012`, subsystem `1102:0033`) is
  present, detects it by those IDs (the PCI address is only reported) and
  installs the ZxR boot wiring: `/etc/modprobe.d/ae0-zxr-override.conf` (the
  automatic detection and the `snd_hda_intel` fallback),
  `/etc/udev/rules.d/00-zxr-override.rules`,
  `/etc/udev/rules.d/89-zxr-pipewire.rules`, the
  `creative-zxr.conf`/`creative-zxr-output.conf` PipeWire set and path,
  `/etc/dracut.conf.d/ae9-omit.conf`, and the early-load file. An existing
  copy that is this project's is updated; a file the user wrote is left
  alone. If a write fails, the files written in that run are rolled back;
- `--dry-run` prints every write and command without touching the system,
  `--check` verifies the module, the boot wiring, the Z-family opt-in files,
  the ZxR firmware and the optional DDL bridge (installed copy, ffmpeg
  encoders, free PCM 5, all read-only; it exits non-zero if a required
  driver piece is missing or wrong), and `--remove` removes exactly what the
  script installed.

The ZxR uses `/lib/firmware/ctefx.bin` (the in-tree CA0132 image from
linux-firmware), not the AE-9's
`/lib/firmware/creative-ae9/ctefx-desktop.bin`. Both are 655436 bytes but
they are different images. `--check` fails if `ctefx.bin` is missing, has
the wrong size, or is the AE-9 image (`90ba1de2…`); the known-good ZxR
image is `dcf71cab…`.

`sudo scripts/dkms-install.sh --remove` takes it all out of DKMS and
removes the boot wiring this script installed (the ZxR modprobe option and
rules, the shared modules-load and dracut omit, and the Z-family opt-in: it
runs `ae9-z-enable --disable`, removes the `ae9-z-enable` helper, the
active Z PipeWire rule/profile, and the staged
`/usr/share/creative-ae9/z/` files). It leaves the AE-9's own
`00-ae9-override.rules`/`ae9-override.conf` and profile alone, and does not
delete `/lib/firmware` (including `ctefx.bin`) or the saved mixer state.
With the AE-7 support on, it also turns it off as the packages' removal
does: an AE-7 with an ASMedia bridge, or one the script doesn't recognise,
is parked ([AE7.md](AE7.md#going-back)).
`dkms status` shows what's built for which kernel, and
`scripts/dkms-install.sh --check` (no root needed) shows what's installed for
the running kernel, every copy of the module, which one loads, whether it
loads early, the boot wiring, the Z-family opt-in files and the ZxR
firmware.

**By hand:**

```sh
make -C /lib/modules/$(uname -r)/build M=$(pwd) modules
sudo cp snd-hda-codec-creative.ko /lib/modules/$(uname -r)/extra/ && sudo depmod -a
```

On a clang-built kernel (XanMod, CachyOS...; `grep CONFIG_CC_IS_CLANG
/lib/modules/$(uname -r)/build/.config` prints `=y`) build with `make` in the
source folder instead of the first line: it picks the clang the kernel needs
(see [TROUBLESHOOTING.md](TROUBLESHOOTING.md#quick-fixes), "DKMS fails on a
clang-built kernel"). The kernel's own make needs `LLVM=1` added (or
`LLVM=-21` for a clang only installed as `clang-21`).

Redo both after every code change and kernel update. For the tools:
`sudo install -m755 scripts/ae/ae9/ae9-hp-profile /usr/local/bin/` (and the same for
`scripts/ae/ae9/ae9-reload.sh` as `ae9-reload`).

### One install method per machine

By hand, DKMS and a packaged build (akmod/kmod) each put their own copy of
the module under `/lib/modules`; with two of them it's unclear which one
loads, and updating one can leave the other's old copy in charge. To switch:

- by hand to DKMS: just run `sudo scripts/dkms-install.sh` (it deletes the
  hand-copied module first);
- DKMS to by hand: `sudo scripts/dkms-install.sh --remove`, then copy;
- to or from a package: remove the other method first (the DKMS script
  refuses to run next to an installed package: the Fedora `akmod-`/`kmod-`
  ones or `creative-ae9-dkms` from the .deb, PPA, AUR or COPR).

## 3. Hand the card to this driver

`snd_hda_intel` would grab the card first, and it can't be blacklisted on
most systems because it also drives GPU HDMI audio. The files in `config/`
hand this one card to our driver instead, and load it early.

For a ZxR, `dkms-install.sh` already writes the ID-matched rule/profile
files (the PCI address is only used to detect the card, so moving it to
another slot does not need a re-run). For an AE-9 (or to manage `/etc`
yourself), copy the files below; the script does the modules-load and
dracut-omit steps for both cards:

```sh
sudo cp config/ae/ae9/00-ae9-override.rules /etc/udev/rules.d/   # driver_override at device add
sudo cp config/ae/ae9/ae9-override.conf /etc/modprobe.d/         # same, if snd_hda_intel loads first
sudo cp config/ae/ae9/ae9-omit.conf /etc/dracut.conf.d/          # keep our module out of the initramfs
sudo cp config/ae/ae9/ae9-options.conf /etc/modprobe.d/          # optional: debug/tuning options (all commented out)
sudo cp config/ae/ae9/ae9-modules-load.conf /etc/modules-load.d/creative-ae9.conf  # load early at boot (dkms-install.sh does this one)
sudo dracut -f
```

For the ZxR the script writes
`/etc/modprobe.d/ae0-zxr-override.conf` with the `snd_hda_intel` hand-over and
the shared `snd_hda_intel` fallback, plus
`/etc/udev/rules.d/00-zxr-override.rules`,
`/etc/udev/rules.d/89-zxr-pipewire.rules`,
`/usr/share/alsa-card-profile/mixer/profile-sets/creative-zxr.conf` and
`.../paths/creative-zxr-output.conf`. `--dry-run` prints the exact writes.
The udev rule and the modprobe override both match by IDs (there is no
`zxr=` option), so moving the card to another slot does not need a re-run;
the detected PCI address is only reported.

- The early load matters: loaded by udev alone, the DSP's first start failed
  on 11 of 26 cold boots (0 of 150 loaded early).
- The override files find the card by its IDs, in any slot.
- The module must load from the root filesystem (after `/lib/firmware` is
  available), which is what the dracut omit is for.

### Sound Blaster Z, Zx and Z SE (opt-in)

All three are PCI `1102:0012` and are selected by subsystem ID: Z
`0023/0024/0027`, Zx `0025`, Z SE `0028`. The module advertises `z_family`
and `z_probe_ready`. `z_family` opens only the first Z SE (`0028`) probe
path; Z/Zx remain refused. `z_probe_ready` is a read-only bitmask that the
driver sets only after a real probe created PCM 0 and the Master controls
(bits: Z=1, Zx=2, Z SE=4). The helper refuses a card whose bit is clear, so
it cannot install an override before a successful S1 probe.

`scripts/dkms-install.sh` installs the helper as
`/usr/local/bin/ae9-z-enable` and stages every `config/z/z/` file under
`/usr/share/creative-ae9/z/`. It also installs the shared
`89-z-pipewire.rules`, `creative-z.conf` and `creative-z-output.conf` active
(guarded by `DRIVERS=="snd-hda-codec-creative"`, inert without the
hand-over); the override stays inactive. Packages use
`/usr/bin/ae9-z-enable` and the same staged files.

```sh
# read-only, after a source install (or sudo scripts/z/z-enable from an
# uninstalled tree)
ae9-z-enable --status
ae9-z-enable --card zse --dry-run

# enable only after the Z SE probe has set z_probe_ready bit 4 and S1/S2 pass
sudo ae9-z-enable --card zse
sudo reboot
ae9-z-enable --status
```

The Z SE bring-up is still incomplete (`zse_bringup()` returns
`-EOPNOTSUPP`), so real enable refuses until a probe sets the bit. Do not
enable Z or Zx until the probe opens their IDs and sets their
`z_probe_ready` bits. `--status` prints `z_family`, `z_probe_ready`, the
installed/staged files and the active opt-in.

The helper writes:

- `/etc/udev/rules.d/00-z-override.rules` - generated, only the selected
  subsystem(s);
- `/etc/modprobe.d/ae0-z-override.conf` - generated
  `options snd-hda-codec-creative z_family=1` and `install snd_hda_intel`
  fallback for the same IDs (it also marks the ZxR `0033` when
  `ae0-zxr-override.conf` is active);
- `/etc/udev/rules.d/89-z-pipewire.rules` plus the shared profile set and
  output path, if they are missing;
- `/var/lib/creative-ae9/z-enable.files`, the rollback manifest.

Enable refuses if `z_family` is absent, if the selected `z_probe_ready` bit
is clear, if another unrelated `install snd_hda_intel` line would win, or if
an AE-9/AE-7 is present (one Creative card per PC is supported). A packaged
AE-9/AE-7 fallback for a card that is not in the PC is ignored; a ZxR
fallback is compatible because the generated line also marks `0x0033`.
modprobe runs only the first matching install line, so do not force two
unrelated ones together.

After reboot, check the hand-over and the profile:

```sh
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /002[34578]/ {print $1; exit}')
cat /sys/bus/pci/devices/$BDF/driver_override
readlink /sys/bus/pci/devices/$BDF/driver
udevadm info --query=property --path=/sys/class/sound/cardN | grep ACP_PROFILE_SET
pactl list cards short
pactl list cards | grep -E 'Name:|Active Profile:|analog-stereo|analog-surround-51'
pactl set-card-profile <card-name> output:analog-stereo+input:analog-stereo
tests/z-family-config.sh
tests/z-family-controls.sh
tests/z-family-smoke.sh
```

Rollback:

```sh
sudo ae9-z-enable --disable      # or sudo scripts/z/z-enable --disable
sudo reboot
```

`--disable` removes the generated override and fallback, and the shared 89
rule/profile only when this helper installed them. It does not unbind the
running card or blacklist the in-tree driver; the next boot returns the card
to `snd_hda_intel` + `ca0132`. For Z SE (`0028`, a 2020 ID), an older
in-tree `ca0132` may not bind the card after rollback. The fake-root
regression test is `tests/z-enable-test.sh` (no root, no udev, no /etc
writes).

Card-specific details: [Z](cards/Z.md#opt-in-hand-over-after-z-support-lands),
[Zx](cards/Zx.md#opt-in-hand-over-after-z-support-lands),
[Z SE](cards/ZSE.md#opt-in-hand-over-probe-path-not-support).

### The Sound Blaster AE-7 (experimental)

The files above hand over the AE-9 only. An AE-7 needs two more, which the
driver ships inactive: `00-ae7-override.rules` (hands the AE-7 to this
driver) and `ae7-override.conf` (the same hand-over hook, no per-card option
fallback as `ae9-override.conf`). `ae9-ae7-enable` puts them in
`/etc/udev/rules.d/` and `/etc/modprobe.d/`:

```sh
sudo ae9-ae7-enable            # then reboot; --status shows what's installed, --disable takes them out
```

`--disable` hands an AE-7 back to the kernel's driver only behind a Tsi381
bridge. Behind an ASMedia bridge that driver hangs the PC at boot, so the
card is parked instead (no driver), as is one behind a bridge the script
doesn't recognise, by two files the script writes:
`/etc/udev/rules.d/00-ae7-park.rules` and `/etc/modprobe.d/ae7-park.conf`
([AE7.md](AE7.md#going-back)).

Everything about the AE-7 (what works, checking it, going back):
[AE7.md](AE7.md). One Creative card per PC is the supported setup in
0.13.0.

## 4. PipeWire profiles (stereo and 5.1)

Without this PipeWire only gives the card its stereo fallback profiles. The
profile set adds "Analog Stereo Duplex" (the default) and "Analog Surround
5.1 Output".

`dkms-install.sh` installs the ZxR pair
(`creative-zxr.conf` and `creative-zxr-output.conf`) and its
`89-zxr-pipewire.rules` when a ZxR is present. The manual copies below are
for an AE-9/AE-7 or when you skipped the script.

```sh
sudo cp config/ae/ae9/creative-ae9.conf /usr/share/alsa-card-profile/mixer/profile-sets/
sudo cp config/ae/ae9/89-ae9-pipewire.rules /etc/udev/rules.d/
```

For a ZxR by hand:

```sh
sudo cp config/z/zxr/creative-zxr.conf /usr/share/alsa-card-profile/mixer/profile-sets/
sudo cp config/z/zxr/creative-zxr-output.conf /usr/share/alsa-card-profile/mixer/paths/
sudo cp config/z/zxr/89-zxr-pipewire.rules /etc/udev/rules.d/
```

The AE-7 has its own pair, `creative-ae7.conf` and `89-ae7-pipewire.rules`
(stereo, 5.1 with Direct Mode off, the mic and What U Hear), copied the
same way; the rule only acts on an AE-7 this driver runs, so it's safe to
install on any PC.

The packages also start the AE-9, AE-7 and experimental ZxR outputs at
-36 dB when WirePlumber has no saved volume for them: `config/ae/ae9/50-ae9-safe-volume.conf` (WirePlumber 0.5,
into `/usr/share/wireplumber/wireplumber.conf.d/`) or
`config/ae/ae9/51-ae9-safe-volume.lua` (WirePlumber 0.4's `main.lua.d`).

`scripts/restore-stock-audio.sh` removes the driver and restores stock
`snd_hda_intel` (and removes these files too, the AE-7 and Z-family opt-ins
included; an AE-7 with an ASMedia bridge, or one the script doesn't
recognise, is parked, `--stock` hands it to the stock driver).

## 5. DDL bridge (optional)

`dkms-install.sh` also installs the user-space 6-channel What U Hear to
S/PDIF AC-3/DTS bridge as `/usr/local/bin/zxr-ddl-bridge` (mode 755) and
records it in `/var/lib/creative-ae9/installed-files`. It installs no
service and enables nothing: the bridge stays a manual command, and
`--remove` deletes only the installed copy. This is not Creative Dolby
Digital Live and not DTS Connect; see
[the bridge document](zxr-v2/ddl-bridge.md) for the signal path, the
encoders and the limitations.

```sh
zxr-ddl-bridge --check                 # read-only: script, encoders, PCM 5
zxr-ddl-bridge --dry-run --codec ac3   # print the pipeline, open nothing
zxr-ddl-bridge --start --codec ac3 --bitrate 640k
zxr-ddl-bridge --status
zxr-ddl-bridge --stop
```

`dkms-install.sh --check` reports the bridge separately from the driver:
whether the installed copy is current and in the manifest, whether ffmpeg
has the `ac3`/`dca` encoders and the `spdif` muxer, and whether PCM 5 is
free. All of it is read-only; no PCM is opened. The bridge itself refuses to
start while either PCM is busy, and never stops PipeWire or desktop audio.

### Start it at login (opt-in, no root)

`config/z/zxr/zxr-ddl-bridge.service` is a `systemd --user` unit template. The
installer does not copy or enable it: run from `sudo`, it would target the
wrong user manager. Install it in your own session:

```sh
mkdir -p ~/.config/systemd/user
cp config/z/zxr/zxr-ddl-bridge.service ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable --now zxr-ddl-bridge.service
systemctl --user status zxr-ddl-bridge.service
journalctl --user -u zxr-ddl-bridge.service -f
# stop and disable:
systemctl --user disable --now zxr-ddl-bridge.service
```

The unit runs `zxr-ddl-bridge foreground --codec ac3 --bitrate 640k`; edit
the copy for DTS (`--codec dts --bitrate 1411k`) or other options. Because it
is not started by `--start`, its pid file is not used: use
`systemctl --user status`/`stop` rather than `zxr-ddl-bridge --status`/`--stop`.

## 6. Testing a new build

The bus reset at every load (`bus_reset`, on by default) makes a module
reload behave close to a cold start, which is good for a quick check of a new
build. It can disrupt streams, though, so reboot for good measure before
trusting the results.

`ae9-reload` reloads in one go: it stops PipeWire, WirePlumber, the AE-9
helper services and alsa-state, reloads the driver, waits for the card and
starts them again; anything else still holding the card is listed
(`ae9-reload --check` only shows it). If the card's DSP won't start again, it
says so: only a power-off helps then. By hand:

```sh
systemctl --user stop pipewire.socket pipewire-pulse.socket pipewire pipewire-pulse wireplumber
sudo systemctl stop alsa-state          # alsactl holds the control device
sudo modprobe -r snd-hda-codec-creative && sudo modprobe snd-hda-codec-creative
sleep 25; speaker-test -D hw:AE9 -c 2 -r 48000 -F S32_LE -t sine -l 2
sudo systemctl start alsa-state; systemctl --user start pipewire.socket pipewire-pulse.socket wireplumber
```

Building against the oldest supported kernel matters: the code is tested on
Ubuntu 24.04's 6.8 up to 7.3. The development notes are in
[DEVELOPING.md](DEVELOPING.md).
