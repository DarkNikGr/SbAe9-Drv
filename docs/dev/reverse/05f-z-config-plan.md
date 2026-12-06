# 05f — Z / Zx / Z SE config, install and test plan

Status: read-only plan, 2026-12-06. No driver source changed, no QEMU/VM.
Basis: branch `sb-refactor` at `934b06c`; reads `05`, `05c`, `05d`, `05e`,
`02c` and the current `config/`, `scripts/`, `packaging/` and docs.

**Current delta:** the first config commit already landed as `3c6ef21`
(`config: add Z-family PipeWire profile and inactive driver override`),
with `ac21cc8` fixing PCM 3. `config/z/z/` now contains
`00-z-override.rules`, `89-z-pipewire.rules`, `creative-z.conf`,
`creative-z-output.conf` and `README.md`. There is no `config/z/zx/`,
`config/z/zse/` or `ae0-z-override.conf` yet, and no `dkms-install.sh` or
packaging reference to any of them. The sections below record the current
state and the remaining install/packaging/test/docs work.

The ZxR is the reference wiring (`config/z/zxr/`, `scripts/dkms-install.sh`,
packaging). Z/Zx/Z SE must stay **dormant** until the driver can bind them:
nothing new may be copied into `/etc` or `/usr/lib/modules-load.d/` before
the first probe, and `00-z-override.rules` must never be active by default.

## 1. Exact card IDs and names

All Z-family cards are PCI `1102:0012` and are selected by the PCI
subsystem device (and confirmed by the codec SSID). `0010` is not a Z ID
(`01-windows-packages.md` §3.3); `003F` is the DBpro codec, not a PCI
function.

| Card | PCI device | PCI subsystem | Codec SSID | udev model name | Profile set |
| --- | --- | --- | --- | --- | --- |
| Z | `0x0012` | `0x0023`, `0x0024`, `0x0027` | `11020023/24/27` | `Sound Blaster Z` | `creative-z.conf` |
| Zx | `0x0012` | `0x0025` | `11020025` | `Sound Blaster Zx` | `creative-z.conf` |
| Z SE | `0x0012` | `0x0028` | `11020028` | `Sound Blaster Z SE` | `creative-z.conf` |
| ZxR | `0x0012` | `0x0033` | `11020033` | `Sound Blaster ZxR` | `creative-zxr.conf` (existing) |

`Z_CARD_Z` is three subsystem IDs; a udev rule needs one line per ID
(udev uses fnmatch, not `|` alternation). Do not use
`ATTRS{subsystem_device}=="0x002[347]"` until the bracket form is tested;
explicit lines are clearer and match the existing ZxR style
(`config/z/zxr/00-zxr-override.rules:12`).

## 2. Target file layout

```
config/z/z/                      (current tree)
  00-z-override.rules          one file, five IDs (0023/0024/0025/0027/0028), inactive
  89-z-pipewire.rules          one file, five IDs, inert until driver owns one
  creative-z.conf              shared profile set (Z/Zx/Z SE)
  creative-z-output.conf       shared output path
  README.md                    current status/install notes
config/z/z/                      (planned, only if per-card opt-in is needed)
  ae0-z-override.conf          generated/template snd_hda_intel fallback
config/z/zx/
  00-zx-override.rules         optional per-card split (0025)
config/z/zse/
  00-zse-override.rules        optional per-card split (0028)
```

The current `00-z-override.rules` covers all five IDs; that is fine for
“enable the whole Z family” but not for enabling one card. If per-card
opt-in is required, split the file into `config/z/zx/` and `config/z/zse/`
(or let `ae9-z-enable` generate a selected-ID file). Do not duplicate the
profile set: it is shared until a card proves a different PCM/ACM map.

`89-z-pipewire.rules`, `creative-z.conf` and `creative-z-output.conf` are
shared because the first PCM map is the same for Z/Zx/Z SE (02c §2.1). A
`Zx`-specific profile is added only if the ACM changes the mapping: then
`config/z/zx/creative-zx.conf`, not a second copy of the shared file.

No new `modules-load` or `dracut` files: reuse
`config/ae/ae9/ae9-modules-load.conf` and
`config/ae/ae9/ae9-omit.conf`; they are module-wide, not card-specific.

### 2.1 `00-z-override.rules` (inactive)

The current file (`config/z/z/00-z-override.rules`) uses the bracket form
`ATTRS{subsystem_device}=="0x002[34578]"`, which matches 0023/0024/0025/
0027/0028. That is valid fnmatch and is already in the tree; keep it for
the family-wide file. If per-card opt-in is wanted, generate a single-ID
file from the template instead of copying the whole bracket rule.

Content outline, current family-wide form:

```udev
# SPDX...
# Sound Blaster Z family: hand the card to snd-hda-codec-creative.
# INACTIVE: shipped under /usr/share/creative-ae9/z/, not /etc/udev/rules.d/.
ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x1102", ATTR{device}=="0x0012", ATTR{subsystem_device}=="0x002[34578]", ATTR{driver_override}="snd-hda-codec-creative", RUN+="/bin/sh -c 'echo $kernel > /sys/bus/pci/drivers_probe'"
```

For the optional per-card files use explicit IDs:
`config/z/zx/00-zx-override.rules` with `0x0025`,
`config/z/zse/00-zse-override.rules` with `0x0028`, and a Z file with
`0x0023/0x0024/0x0027`.

### 2.2 `89-z-pipewire.rules` (inert until our driver owns the card)

Existing ZxR rule: `config/z/zxr/89-zxr-pipewire.rules:11`. Current Z rule
uses the bracket subsystem match and no `ID_MODEL_FROM_DATABASE`:

```udev
SUBSYSTEM=="sound", ACTION=="add|change", KERNEL=="card*", ATTRS{vendor}=="0x1102", ATTRS{device}=="0x0012", ATTRS{subsystem_vendor}=="0x1102", ATTRS{subsystem_device}=="0x002[34578]", DRIVERS=="snd-hda-codec-creative", ENV{ACP_PROFILE_SET}="creative-z.conf"
```

`ID_MODEL_FROM_DATABASE` is optional; add one line per exact subsystem if a
specific model string is needed for SBC/PipeWire display. The `DRIVERS==`
guard is the safety property: with the in-tree `snd_hda_intel` + `ca0132`
driver, the rule does not match and the card keeps its stock profile. The
rule can be installed active **after** the PCM map is verified; before that
it is dormant.

### 2.3 `creative-z.conf` (shared profile set)

`02c-z-alsa-map.md` §2.1 now proposes the Z3 device map: PCM **0**
(analog duplex), **2** (What U Hear), **3** (main-codec optical in), **4**
(main-codec optical out), optional **5** (passthrough); no PCM 1 (Direct)
and no PCM 6 (DBpro RCA). That is still a target, not a hardware
measurement.

**Current state:** `config/z/z/creative-z.conf` already implements the full
02c map, including `what_u_hear_51`. That 6-channel mapping is **ahead of
the driver**: current `z.h` has no `Z_CAP_WUH_6CH`, and 02c marks 6-Ch WUH
conditional. Remove or disable the `what_u_hear_51` mapping until the 6-ch
capability exists; otherwise a 5.1 profile can advertise a capture mode the
driver cannot open. The v1/v2 split below is the safe target if the first
probe does not register all PCMs at once.

**v1 — first probe only (safe with no optical/WUH PCM):**

```ini
[General]
auto-profiles = no

[Mapping analog-stereo]
device-strings = hw:%f,0
channel-map = left,right
paths-output = creative-z-output
paths-input = analog-input
priority = 15

[Mapping analog-surround-51]
device-strings = hw:%f,0
channel-map = front-left,front-right,front-center,lfe,rear-left,rear-right
paths-output = creative-z-output
priority = 7
direction = output

[Profile output:analog-stereo+input:analog-stereo]
description = Analog Stereo Duplex
output-mappings = analog-stereo
input-mappings = analog-stereo
priority = 6565

[Profile basic:output:analog-stereo+input:analog-stereo]
description = Analog Stereo Duplex (mic only)
output-mappings = analog-stereo
input-mappings = analog-stereo
priority = 6560

[Profile output:analog-surround-51+input:analog-stereo]
description = Analog Surround 5.1 Output + Analog Stereo Input
output-mappings = analog-surround-51
input-mappings = analog-stereo
priority = 1365

[Profile basic:output:analog-surround-51+input:analog-stereo]
description = Analog Surround 5.1 Output + Analog Stereo Input (mic only)
output-mappings = analog-surround-51
input-mappings = analog-stereo
priority = 1360
```

**v2 — after PCM 2/3/4 exist (02c §3.2):**

Add these mappings and include them in the duplex/surround profiles:

| Mapping | Direction | Device | Priority |
| --- | --- | --- | ---: |
| `optical_out` | output | `hw:%f,4` | 1 |
| `optical_in` | input | `hw:%f,3` | 1 |
| `what_u_hear` | input | `hw:%f,2` | 2 |

The resulting profile names/priorities match the ZxR set (02c §3.2):
`output:analog-stereo+input:analog-stereo` (6565),
`output:analog-surround-51+input:analog-stereo` (765),
`output:analog-stereo` (6500), `output:analog-surround-51` (700),
`input:analog-stereo` (65), and the two `basic:` twins (6560/760).

Do **not** copy the ZxR `line_in` mapping: Z/Zx/Z SE have no DBpro RCA
input (PCM 6). Add `what_u_hear_51` only if 6-channel WUH is confirmed
(`Z_CAP_WUH_6CH` is not in current `z.h`); otherwise keep `what_u_hear`
2-channel. PCM 5 passthrough is optional until the main-codec S/PDIF
passthrough is proven.

`config/z/zxr/creative-zxr-direct.conf` is ZxR-only (Direct). Do not add a
Z direct path: `04-hardware.md` §10.3 lists Direct as ZxR-only.

### 2.4 `creative-z-output.conf`

Copy the shape of `config/z/zxr/creative-zxr-output.conf`: map only
`[Element Master]` and deliberately omit `[Element Output Select]`, so
ACP does not rewrite the driver's output selection. If the Z driver has no
`Output Select` at all, the same path still gives Master volume/mute; it is
harmless. Keep `priority = 9900` only if the card's output path should win
over generic `analog-output`; otherwise mark it `[?]` until PCM/control
tests pass.

### 2.5 `ae0-z-override.conf` (inactive, combined fallback)

The ZxR file (`scripts/dkms-install.sh:577-594`) writes a single
`install snd_hda_intel ...` line. modprobe uses the first matching
`install` line, so **two files must never both be active**. Content outline
for the opt-in file:

The generated file must put the shell command on one logical line, as
`scripts/dkms-install.sh:589-594` does; the layout below is only the
outline.

```modprobe
# SPDX...
# Fallback for 00-z-override.rules: mark the enabled Z/Zx/Z SE components
# before snd_hda_intel loads.  Inactive by default.
install snd_hda_intel for d in /sys/bus/pci/devices/*; do
  [ "$(cat $d/vendor)" = 0x1102 ] || continue
  dev=$(cat $d/device); sub=$(cat $d/subsystem_device)
  if [ "$dev" = 0x0012 ] && { [ "$sub" = 0x0023 ] || [ "$sub" = 0x0024 ] || [ "$sub" = 0x0027 ] || [ "$sub" = 0x0025 ] || [ "$sub" = 0x0028 ]; }; then
    echo snd-hda-codec-creative > $d/driver_override
  fi
done 2>/dev/null; exec /sbin/modprobe --ignore-install snd_hda_intel $CMDLINE_OPTS
```

This is a **superset template**: `ae9-z-enable --card zx` must generate
the active `/etc/modprobe.d/ae0-z-override.conf` with only `0x0025`, not
copy all five IDs, or it would hand Z/Z SE cards to an unbuilt driver too.
`--card all` may use the full set. If a ZxR is also present, the generated
file must include `0x0033` as well, or the existing
`ae0-zxr-override.conf` and this file race. The long-term fix is one
generated `ae0-creative-override.conf`; the safe first config commit does
not install either Z file, so the ZxR path is untouched.

## 3. Active vs inactive

| File | Install target | State before driver binds | Reason |
| --- | --- | --- | --- |
| `config/z/z/89-z-pipewire.rules` | `/usr/lib/udev/rules.d/89-z-pipewire.rules` | **inactive** first; active after the PCM map is verified | `DRIVERS==` guard makes it safe later; wrong PCM map can still misconfigure ACP |
| `config/z/z/creative-z.conf` | `/usr/share/alsa-card-profile/mixer/profile-sets/` | **inactive** first; active with the 89 rule | profile references device numbers that must be verified |
| `config/z/z/creative-z-output.conf` | `/usr/share/alsa-card-profile/mixer/paths/` | same as profile | path is referenced by the profile |
| `config/z/z/00-z-override.rules` | `/usr/share/creative-ae9/z/z/` | **inactive, always opt-in** | actively seizes the card from ca0132 |
| `config/z/zx/00-zx-override.rules` | `/usr/share/creative-ae9/z/zx/` | inactive, opt-in | same |
| `config/z/zse/00-zse-override.rules` | `/usr/share/creative-ae9/z/zse/` | inactive, opt-in | same |
| `ae0-z-override.conf` | `/usr/share/creative-ae9/z/` | inactive, opt-in | modprobe fallback only needed with the override |
| shared `ae9-modules-load.conf` | `/usr/lib/modules-load.d/creative-ae9.conf` | already active for AE-9/ZxR | loads the module early; it does not bind a Z card without an override/id_table |
| shared `ae9-omit.conf` | `/usr/lib/dracut/dracut.conf.d/ae9-omit.conf` | already active | keeps the module out of the initramfs |

First stage: only the shared module-load/dracut files are active. All new
Z files are staged under `config/` in the source tree and under
`/usr/share/creative-ae9/z/` in packages; nothing is in `/etc` or
`/usr/lib/udev/rules.d/`. **Current tree:** `config/z/z/README.md` already
describes `89-z-pipewire.rules` and the profile as “active”, but no
`dkms-install.sh` or packaging rule installs them yet; until stage 2 lands,
they are dormant source files only.

Second stage (after the first Z probe): install the 89 rule and profile
set/path active. They are guarded by `DRIVERS=="snd-hda-codec-creative"`,
so the in-tree `ca0132` path is unaffected (Z SE fallback is `[?]`).

Third stage (opt-in): A `ae9-z-enable --card z|zx|zse` helper copies the
selected `00-...override.rules` and generates an `/etc/modprobe.d` fallback
for only the selected subsystem(s), plus `0x0033` if a ZxR file is already
active; it reloads udev and asks for a probe. `--disable` removes only files
it owns, reloads udev, unbinds our driver and lets `snd_hda_intel` bind the
card again. Unlike the AE-7, Z/Zx cards have an in-tree `ca0132` path; Z SE
(`0028`, a 2020 codec ID) is not in the older quirk tables, so its
fallback is `[?]` until tested. No “parked” rule is needed for Z/Zx; for
Z SE, `--disable` must warn if no in-tree driver binds.

## 4. scripts/dkms-install.sh and packaging

### `scripts/dkms-install.sh` (planned, not changed yet)

Reference: current vars `scripts/dkms-install.sh:182-193`, ZxR install
`:597-606`, shared install `:608-612`, remove `:614-625`.

Add:

- `ZSHARE=/usr/local/share/creative-ae9/z` (source install; package uses
  `/usr/share/creative-ae9/z`), `Z_ACTIVE_RULES=/etc/udev/rules.d/`,
  `Z_ACTIVE_MODPROBE=/etc/modprobe.d/ae0-z-override.conf`.
- `z_stage_install()`: copy all `config/z/z/`, `config/z/zx/`,
  `config/z/zse/` files into `$ZSHARE` with modes 644. Called on every
  normal install; this is inert.
- `z_config_install()`: only when `--z-card z|zx|zse` (or `--z-card all`)
  is passed. It copies the selected `00-...override.rules` to `/etc`,
  **generates** an `/etc/modprobe.d` fallback with only the selected
  subsystem(s) (plus `0x0033` when a ZxR fallback is active), runs
  `udevadm control --reload`, and records the files in the manifest. It must
  refuse if an unrelated `install snd_hda_intel` file would race; see §2.5.
- `--check`: report inactive copies, active overrides, the ZxR file, and
  whether `ae0-z-override.conf` contains the selected IDs.
- `--remove`: remove active Z files only when manifest-owned; do not remove
  `$ZSHARE` (package/remove handles it). Revert to stock with
  `udevadm control --reload`, unbind our driver, `drivers_probe`.
- `write_zxr_modprobe()` (`:577`) must not be edited in the first config
  commit. When Z opt-in lands, consolidate both into one fallback file or
  refuse Z+ZxR opt-in until the combined file is generated.

### Packaging

Current references:

- RPM: `packaging/creative-ae9.spec:50-58`, `%files :105-110`;
  `packaging/creative-ae9-dkms.spec:61-72`, `%files :124-131`.
- DEB: `packaging/deb/build-deb.sh:39-50`, postinst/prerm `:156-196`.
- kmod spec only documents the config; no new files there.

Add to RPM/DEB:

- Active after stage 2: `89-z-pipewire.rules` to `%{_udevrulesdir}` or
  `/usr/lib/udev/rules.d/`; `creative-z.conf` and `creative-z-output.conf`
  to `/usr/share/alsa-card-profile/mixer/{profile-sets,paths}/`.
- Inactive always: `00-z-override.rules`, `00-zx-override.rules`,
  `00-zse-override.rules`, `ae0-z-override.conf` under
  `/usr/share/creative-ae9/z/{z,zx,zse}/`.
- `%post`/postinst: `udevadm control --reload` only; never copy an
  override into `/etc`.
- `%files`: list the staged files. `%preun`/prerm must remove only active
  override/config files if the helper/manifest owns them; leave user files
  alone.
- Do not add `0023/24/25/27/28` to the module `id_table` in packaging
  commits; binding is still opt-in.

## 5. Test and config validation

### Syntax and inertness (can run on any machine)

```sh
udevadm verify config/z/z/00-z-override.rules \
              config/z/z/89-z-pipewire.rules \
              config/z/zx/00-zx-override.rules \
              config/z/zse/00-zse-override.rules

git grep -n 'config/z/z' -- scripts packaging Makefile   # must be empty in commit 1
git grep -n '00-z\|ae0-z' -- scripts packaging            # must be empty in commit 1
```

If `udevadm verify` is unavailable on the distro, use `udevadm test` on a
staged copy after stage 2:

```sh
sudo install -Dm644 config/z/z/00-z-override.rules /run/udev/rules.d/00-z-override.rules
sudo udevadm control --reload
sudo udevadm test --action=add /sys/bus/pci/devices/0000:xx:00.0
rm /run/udev/rules.d/00-z-override.rules
```

`/run/udev/rules.d` is temporary; do not use it to leave an opt-in active.

### Driver/udev state (after opt-in)

```sh
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0023|0024|0025|0027|0028/ {print $1; exit}')
cat /sys/bus/pci/devices/$BDF/driver_override
readlink /sys/bus/pci/devices/$BDF/driver
udevadm info --query=property --path=/sys/class/sound/cardN \
  | grep -E 'ACP_PROFILE_SET|ID_MODEL_FROM_DATABASE'
```

Expected: `driver_override` is `snd-hda-codec-creative`, the driver symlink
is our module, and `ACP_PROFILE_SET=creative-z.conf` only when the 89 rule
is active.

### PipeWire/PulseAudio

```sh
pactl list cards short
pactl list cards | grep -E 'Name:|Active Profile:|analog-stereo|analog-surround-51'
pactl set-card-profile <card-name> output:analog-stereo+input:analog-stereo
pactl list sinks short
pactl list sources short
```

Check the profile names from §2.3. No `optical_out`/`what_u_hear` mapping
should appear until the PCM map is verified.

### Mixer/golden controls and smoke

```sh
CARD=$(awk -F'[][]' '/\[(ZxR|Zx|Z SE|Sound Blaster Z)/{print $2; exit}' /proc/asound/cards)
amixer -c "$CARD" scontrols > /tmp/z-controls.after
diff -u tests/golden/z-controls.txt /tmp/z-controls.after
tests/z-family-smoke.sh "$CARD"
tests/zxr-acceptance.sh --read-only
```

`tests/z-family-smoke.sh` already auto-detects the card (`tests/z-family-smoke.sh:22-26`)
and checks module, mixer, playback and capture; `tests/zxr-acceptance.sh`
currently hardcodes `ZxR` (`tests/zxr-acceptance.sh:36,284,419`), so it is
ZxR-only until parameterized. Add `tests/z-family-config.sh` for:

- no active `00-z*`/`ae0-z*` when disabled;
- exactly one `install snd_hda_intel` file when enabled;
- expected `ACP_PROFILE_SET` per subsystem;
- profile set path exists;
- `amixer` control list matches the card golden file;
- disabling restores the in-tree driver (readlink).

### Dracut/modules-load

```sh
modprobe -c | grep -E 'snd-hda-codec-creative|snd_hda_intel'
lsinitrd /boot/initramfs-$(uname -r).img | grep snd-hda-codec-creative || true
systemctl status systemd-modules-load
```

The omit file must keep `snd-hda-codec-creative` out of the initramfs; the
shared modules-load file may load it early but must not bind a Z card
without the override.

## 6. Docs updates

### `docs/cards/Z.md`

Replace the “scaffolding” paragraph (`Z.md:27-30`) with:

- exact PCI/codec IDs (table already at `Z.md:13-25`);
- “Enable a Z / Zx / Z SE” section with the inactive paths, the
  `ae9-z-enable --card ...` command and `--disable`;
- config table: udev rule, profile set/path, no DBpro, shared modules-load
  and dracut;
- status table: keep `pending` until the card passes probe/PCM; add a
  “config” row.
- Link `tests/z-family-smoke.sh` and `tests/z-family-config.sh`.

### `docs/cards/ZxR.md`

Add a “Config / install” section next to the existing feature list:

- 0033/DBpro paths, `creative-zxr.conf`, `creative-zxr-output.conf`,
  `89-zxr-pipewire.rules`, `ae0-zxr-override.conf`;
- note the Z family shares `cards/z/`, but Z/Zx/Z SE use
  `creative-z.conf` and their own opt-in files;
- update the code list (`ZxR.md:32-35`) after the file split (05b/commit 3) to `zxr_core.c`,
  `zxr_pcm.c`, `zxr_seq.c`, `zxr_fx.c`/`zxr_infx.c`/`zxr_outfx.c` as
  appropriate; `struct zxr_state` now lives in `zxr.h`.

### `docs/INSTALL-FROM-SOURCE.md`

Add a section after the ZxR wiring (`:142-169`):

- “Z / Zx / Z SE (opt-in)”;
- stage 1: source/packaging installs only dormant files under
  `/usr/share/creative-ae9/z/`; nothing in `/etc`;
- stage 2: enable the profile/89 rule only after probe/PCM;
- stage 3: `sudo ae9-z-enable --card z|zx|zse`; list exactly what it
  copies and removes;
- rollback: `--disable`, `udevadm control --reload`, unbind/reprobe; the
  in-tree `ca0132` is the fallback;
- warning: one `install snd_hda_intel` file at a time; do not enable Z on a
  machine with `ae0-zxr-override.conf` until the combined fallback exists.

### `docs/OPTIONS.md`

Add a “Sound Blaster Z / Zx / Z SE (opt-in)” section near the ZxR options
(`:104`):

- `z_family` (0): 0 = leave a Z card to the in-tree `ca0132`; 1 = allow
  the driver to bind a card already handed over by
  `ae9-z-enable`/driver_override. It does not hand the card over by itself.
- Note `zxr` has no per-slot option; ZxR remains `0033`.
- Unknown: if implementation chooses `z_cards=z,zx,zse` instead of a bool,
  document that exact name; do not invent both.

### `docs/cards/README.md` and `README.md`

Update the status table (`docs/cards/README.md:6-11`, `README.md:20-21`)
only when a card actually passes: “Z/Zx/Z SE: opt-in, pending” before,
“experimental” after hardware acceptance. Add config links.

## 7. Safe first config commit

**Already landed:** `3c6ef21` (`config: add Z-family PipeWire profile and
inactive driver override`), with `ac21cc8` fixing PCM 3. It added
`config/z/z/{00-z-override.rules,89-z-pipewire.rules,creative-z.conf,
creative-z-output.conf,README.md}` and did **not** touch `scripts/`,
`packaging/`, `Makefile`, `dkms.conf` or `config/z/zxr/`. That is the
correct safe first commit: repo-only files, no `/etc` writes, no id_table
entry, in-tree `ca0132` untouched.

**Next safe commit:** `install: stage Z-family files without activating
them`

Why it cannot break the in-tree fallback:

- The files are never referenced by `scripts/dkms-install.sh` or packaging,
  so they are not installed into `/etc`, `/usr/lib/udev/rules.d/` or
  `/usr/share/alsa-card-profile/`.
- `make -j4` does not read `config/` (only the module source tree).
- No PCI ID is added to the module `id_table`; in-tree `snd_hda_intel` +
  `ca0132` keeps binding Z cards exactly as before.
- The shared modules-load/dracut files are already installed for AE-9/ZxR;
  loading the module early does not bind a Z card without an override.

Validation for commit 1:

```sh
make -j4
scripts/dkms-install.sh --check
git grep -n 'config/z/z' -- scripts packaging Makefile || true
ls /etc/udev/rules.d/00-z* /etc/modprobe.d/ae0-z* 2>/dev/null || true
udevadm verify config/z/z/*.rules config/z/zx/*.rules config/z/zse/*.rules
```

Expected: `git grep` and the `/etc` `ls` produce nothing; `--check` output
is the same as before; `udevadm verify` passes.

Later commits, each separately revertible:

2. `packaging: stage inactive Z-family files` — copy to
   `/usr/share/creative-ae9/z/`, no active paths.
3. `install: add ae9-z-enable opt-in` — helper and manifest wiring; no
   automatic enable.
4. `config: activate Z profile/89 rule after probe` — only after the first
   card passes probe/PCM; `DRIVERS==` guard remains.
5. `packaging: activate Z profile/89 rule` — same files in RPM/DEB.
6. `docs: mark Z/Zx/Z SE experimental` — only after hardware acceptance.

## 8. Unknowns

- Z/Zx/Z SE PCM device numbers 2/3/4 are proposed by `02c-z-alsa-map.md`
  §2.1 but not measured on hardware. v1 must not reference them; v2 only
  after the driver registers them.
- Current `creative-z.conf` already has `what_u_hear_51` but `z.h` has no
  `Z_CAP_WUH_6CH`; remove that mapping until 6-channel WUH is proved.
- Whether Z/Zx/Z SE expose `Output Select`/Direct is `[?]`
  (`04-hardware.md` §10.3). Do not add `creative-z-direct.conf`; the
  ZxR `creative-zxr-direct.conf` is not copied.
- Zx ACM mapping may need a separate profile; start shared, split only if
  `pactl`/mixer tests show a difference.
- `z_family` option name is a proposal; C0/C1 do not implement it yet.
- The combined `ae0-z-override.conf` vs `ae0-zxr-override.conf` race is
  unresolved; do not enable both until one generated file exists.
- The ZxR test runner is card-`ZxR`-hardcoded; parameterize before
  claiming Z acceptance counts.

## 9. Sources

- ZxR reference: `config/z/zxr/00-zxr-override.rules:12`,
  `89-zxr-pipewire.rules:11`, `creative-zxr.conf:14-106`,
  `creative-zxr-output.conf:10-19`, `creative-zxr-direct.conf:1-14`.
- Install script: `scripts/dkms-install.sh:22-28,182-193,540-612`.
- Packaging: `packaging/creative-ae9.spec:50-58,105-110`;
  `packaging/creative-ae9-dkms.spec:61-72,124-131`;
  `packaging/deb/build-deb.sh:39-50,156-196`.
- Docs: `docs/cards/Z.md:13-52`, `docs/cards/ZxR.md:30-36`,
  `docs/INSTALL-FROM-SOURCE.md:66-94,142-169,200-215`,
  `docs/OPTIONS.md:104-120`, `docs/cards/README.md:6-11`.
- Tests: `tests/z-family-smoke.sh:22-99`,
  `tests/zxr-acceptance.sh:36,284,419`, `tests/README-acceptance.md:46-70`.
- Current Z config: `config/z/z/README.md`, `00-z-override.rules`,
  `89-z-pipewire.rules`, `creative-z.conf`, `creative-z-output.conf`;
  commits `3c6ef21`, `ac21cc8`.
- Z3 device/profile target: `02c-z-alsa-map.md` §§2-3.
- Plan context: `05-z-family-plan.md` §§2-9, `05c-contract-review.md`
  §§2-6, `05d-c0-c1.md` §§2-5, `05e-c1b-split.md` §§4-6.
