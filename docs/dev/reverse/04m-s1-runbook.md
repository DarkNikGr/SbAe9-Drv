# 04m — Z SE S1 first-probe runbook

Status: copy-paste runbook, 2026-12-06. Read-only document; no driver
source changed, no QEMU/VM.

Basis: `docs/dev/reverse/05m-zse-matrix.md` §1/S1, `04l-s1-pcm0p.md`,
`05s-c8c.md`, `04i-c8b.md` §4-6, `05l-zse-skeleton.md`, and
`tests/z-family-probe.sh`.

This is the exact S1 sequence for one Sound Blaster Z SE
(`1102:0012`, subsystem `1102:0028`): load the module with
`z_family=1 z_hw_stage=2`, bind it with `driver_override`, verify
playback-only PCM 0 and the two Master controls, confirm
`z_probe_ready` bit 4, then roll back completely.

**Stop condition:** S1 requires C8b/C8c (functional `zse_bringup()` /
`zse_controls_add()`, the Z SE `z_probe_ready` bit, and the exact dmesg
markers). At `7f782ec` only S0 is runnable; `05m` says S1+ must not be
marked PASS from the skeleton. If the preflight in §1 does not show the
three module parameters below, stop after recording the S0 refusal. Do
not use a source edit or QEMU to fake S1.

Legend:

- `[HW]` requires the physical Z SE in the machine.
- `[SW]` host-only/read-only; can be checked without the card.
- `[OPT]` optional, not a pass gate.
- A SKIP is not a PASS.

## 0. Contract

| Item | S1 value |
| --- | --- |
| PCI | `1102:0012`, subsystem `1102:0028` |
| Load | `z_family=1 z_hw_stage=2` |
| Binding | manual `driver_override` only; no id_table entry |
| Card driver | `SB-ZSE` |
| Card shortname | `Sound Blaster Z SE` |
| PCM 0 | `pcm0p` present, `pcm0c` **absent** |
| Mixer | `Master Playback Volume`, `Master Playback Switch`, read-only `Card Model` |
| `z_probe_ready` | `4` (or `12` if ZxR bit 8 is also set); `value & 4` nonzero |
| Persistent files | none; `00-z-override.rules` inactive |

Do not run `sudo scripts/z/z-enable --card zse` for the first probe. It is
persistent and must only be used after S1 (and S2) pass.
`z-enable --status` is read-only and is used below.

## 1. Preflight

### 1.1 Driver support `[SW]`

```sh
modinfo -F parm snd-hda-codec-creative |
	grep -E '^(z_family|z_hw_stage|z_probe_ready):'
```

Expected, three lines (descriptions abbreviated):

```text
z_family:...
z_hw_stage:...
z_probe_ready:...
```

If `z_probe_ready` is missing, C8b/C8c are not in this build. Stop; only
the S0 refusal is testable.

### 1.2 Firmware `[SW]`

```sh
test -r /lib/firmware/ctefx.bin &&
	ls -l /lib/firmware/ctefx.bin
```

Expected: the file exists and is readable. If it is missing, S1 fails at
`Z SE: ... ctefx.bin unavailable`; fix firmware first, do not bypass.

### 1.3 No persistent opt-in `[SW]`

```sh
ls -l /etc/udev/rules.d/00-z-override.rules \
      /etc/modprobe.d/ae0-z-override.conf \
      /etc/udev/rules.d/89-z-pipewire.rules 2>/dev/null || true
```

Expected: no such files for the first probe. If S4 was intentionally
enabled earlier, run `sudo scripts/z/z-enable --disable` first and reboot,
or the automatic probe may bind the card before the manual sequence.

### 1.4 Find the Z SE BDF `[HW]`

Use sysfs rather than parsing `lspci`; this matches `z-enable`'s card
scan and returns exactly one BDF:

```sh
BDF=$(for d in /sys/bus/pci/devices/*; do
	[ "$(cat "$d/vendor" 2>/dev/null)" = 0x1102 ] || continue
	[ "$(cat "$d/device" 2>/dev/null)" = 0x0012 ] || continue
	[ "$(cat "$d/subsystem_device" 2>/dev/null)" = 0x0028 ] || continue
	printf '%s\n' "${d##*/}"
	break
done)
echo "BDF=$BDF"
```

Expected: `BDF=0000:xx:xx.x`. If empty, no Z SE is present: record SKIP,
do not continue. `lspci -D -d 1102:0012` may be used as a human-readable
cross-check, but the sysfs value above is the one to pass to the override.

```sh
readlink /sys/bus/pci/devices/$BDF/driver || echo "none"
cat /sys/bus/pci/devices/$BDF/driver_override 2>/dev/null || true
```

Before the probe the driver may be `snd_hda_intel` or none; the override
must be empty. A Z SE that the in-tree quirk table does not know may have
no driver at all; that is acceptable.

### 1.5 Clean dmesg `[SW]`/`[OPT]` (recommended)

The checker greps the whole ring buffer for fail strings, so old warnings
can make S1 FAIL. Either reboot before S1 or, if permitted:

```sh
sudo dmesg -C
```

Do this immediately before the probe in §2. If clearing dmesg is not
allowed, note the dmesg baseline and ignore only lines older than the
probe start; the checker itself does not filter by time.

## 2. Execute the probe `[HW]`

Unloading `snd-hda-codec-creative` also unbinds every other Creative card
that this module owns (for example a ZxR or AE card) until rollback. Do
this on the Z SE test host, not on a machine whose other Creative audio
must stay up.

Do §1.5, then:

```sh
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative z_family=1 z_hw_stage=2

cat /sys/module/snd_hda_codec_creative/parameters/z_family
cat /sys/module/snd_hda_codec_creative/parameters/z_hw_stage
cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready
```

Expected: `1`, `2`, and `0` before the probe. `z_hw_stage=2` is required
for a usable S1; stage 0/1 leaves the path inert and `prepare` returns
`-EIO`.

Set the override, then trigger the probe:

```sh
printf '%s\n' snd-hda-codec-creative |
	sudo tee /sys/bus/pci/devices/$BDF/driver_override
cat /sys/bus/pci/devices/$BDF/driver_override

printf '%s\n' "$BDF" | sudo tee /sys/bus/pci/drivers_probe
sleep 1
```

Expected: `driver_override` reads back `snd-hda-codec-creative`, and the
device is now bound to our module:

```sh
readlink /sys/bus/pci/devices/$BDF/driver
```

Expected suffix: `/snd-hda-codec-creative`.

Capture the log before anything else:

```sh
dmesg | tail -80
dmesg | grep -E 'Sound Blaster Z SE|Z SE:|Z:|IRQ|WARNING|BUG|Call Trace' |
	tail -80
dmesg > /tmp/zse-s1-dmesg.txt
```

If `dmesg` is restricted, use `sudo dmesg`. Keep
`/tmp/zse-s1-dmesg.txt` as the S1 evidence.

## 3. Expected success `[HW]`

### 3.1 Required dmesg lines

The literal parts must match; `<...>` is a placeholder. The checker's
regex for the GCAP line is:
`Z SE: GCAP 0x[0-9a-fA-F]+, STATESTS 0x[0-9a-fA-F]+, output SD base 0x[0-9a-fA-F]+`.
The IRQ regex is `IRQ [0-9]+ registered`.

```text
Sound Blaster Z SE detected: first-probe opt-in enabled
Z SE: GCAP 0x<hex>, STATESTS 0x<hex>, output SD base 0x<hex>
Z: codec-type Zx, 37 dwords
Z SE: main codec confirmed (SSID 0x11020028)
Z SE: DSP ready (ctefx.bin, 0x40004 = 1)
Z SE: PCM 0 path ready (stage 2)
IRQ <n> registered
Z SE: first-probe card registered (no debugfs yet)
```

All eight are required. The `Z: codec-type Zx, 37 dwords` line is
required for S1; do not set `type_verbs=0`. The `PCM 0 path ready (stage 2)`
line confirms `z_hw_stage=2`.

Board-dependent and optional, not failures:

```text
Z: PMR1 0x18b030 ... -> ...
Z: pin 0x.. config 0x..., expected 0x...
DMA: 32-bit mask, ...
BAR0 (HDA) at ...
BAR2 (ext) at ...
Z: output pin 1 is 192KSR; skipped ...
```

Any `WARNING`, `BUG`, `Call Trace`, `timeout`, or any string in §4 is a
FAIL. Do not continue to S2 after a refusal.

### 3.2 `/proc/asound` — playback only

Do not hardcode the card id:

```sh
CARD=$(awk -F'[][]' '/Sound Blaster Z SE|SB-ZSE/{print $2; exit}' \
	/proc/asound/cards | sed 's/[[:space:]]*$//')
echo "CARD=$CARD"
cat /proc/asound/cards
cat /proc/asound/$CARD/pcm0p/info
ls /proc/asound/$CARD | grep -E '^pcm'
```

Expected card entry (the id is usually `SE`, but use `$CARD`):

```text
 0 [SE             ]: SB-ZSE - Sound Blaster Z SE
                      Sound Blaster Z SE
```

Expected PCM map:

| Entry | S1 | Rule |
| --- | --- | --- |
| `pcm0p` | present | playback; required |
| `pcm0c` | **absent** | C5 Z default `pcm0_capture=false` |
| `pcm1p` | absent | no Direct |
| `pcm2c` | absent | S1/S2 absence is an expected SKIP |
| `pcm3c` | absent | S1/S2 absence is an expected SKIP |
| `pcm4p` | absent | S1/S2 absence is an expected SKIP |
| `pcm5p` | absent/optional | optional |
| `pcm6c` | absent | no DBpro |

`ls /proc/asound/$CARD | grep -E '^pcm'` must print exactly `pcm0p`. If
`pcm0c` is present, FAIL. If PCM 2/3/4 are present at S1, FAIL: this is
not the minimal S1 card. `pcm0p/info` must say `stream: PLAYBACK`.

### 3.3 `amixer` — minimal controls

```sh
amixer -c "$CARD" scontrols
amixer -c "$CARD" cget name='Card Model'
amixer -c "$CARD" cget name='Master Playback Volume'
amixer -c "$CARD" cget name='Master Playback Switch'
```

Expected `scontrols` (exactly these two simple mixer controls):

```text
Simple mixer control 'Master Playback Volume',0
Simple mixer control 'Master Playback Switch',0
```

`Card Model` is a card-interface enum control, so most `amixer` builds
do not list it in `scontrols`. If your build does list it, it is allowed;
the only allowed extra name is `Card Model`. Any other control is a FAIL.

Expected values:

- `Card Model`: `Sound Blaster Z SE` (the item text may print as
  `Item #0 'Sound Blaster Z SE'` or `Item0: 'Sound Blaster Z SE'`,
  depending on the amixer version; the value must be exact).
- `Master Playback Volume`: limits `Playback 0 - 90`; default
  `54 [60%] [-36.00dB]`; left/right both present.
- `Master Playback Switch`: `[on]` by default.

Forbidden at S1: `Output Select`, `Headphone Jack`, `Speaker Config`,
`Speaker Level/Distance/Polarity`, `Enable InFX`, any `FX ...`, any
`Optical ...`, `ACM 600 Ohm Gain`, `Direct Output`, `Head Unit ...`,
`DAC Filter`, `Line Out Virtualization`, `PCM Bit Depth`, and
`Capture Bit Depth`. There is no capture control: the Z family
`pcm_init` returns before the AE bit-depth block.

### 3.4 `z_probe_ready` — bit 4

```sh
cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready
test $(( $(cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready) & 4 )) -ne 0 &&
	echo "bit 4 set"
scripts/z/z-enable --status
```

Expected value: `4`, or `12` when a ZxR bit 8 is also set in the same
module load. In both cases `value & 4` is nonzero.

Expected `z-enable --status` line (indentation from the script):

```text
  snd-hda-codec-creative z_probe_ready: value 4 (z=no zx=no zse=yes)
```

For value `12` the same `(z=no zx=no zse=yes)` suffix is expected on a
`value 12` line (the status line does not print the ZxR bit). There must
be **no** `Z SE probe-ready: no` line. `--status` is read-only; do not
run the persistent enable here.

If the guard still refuses, the exact status lines are:

```text
    Z SE probe-ready: no (C8b/C8c pending; run the S1 manual probe first)
```

or, when the parameter does not exist:

```text
    Z SE probe-ready: no (parameter absent; driver build predates C8b/C8c)
```

and, after the module is unloaded:

```text
  snd-hda-codec-creative z_probe_ready: not exposed
```

If bit 4 is clear after a successful card registration, FAIL: C8c's
set-after-registration condition is not met. If the probe refused, bit 4
stays clear by design; that is the refusal contract in §4.

### 3.5 Playback and volume `[HW]`

```sh
aplay -D "plughw:$CARD,0" -f S16_LE -r 48000 -c 2 -d 2 /dev/zero
amixer -c "$CARD" cget name='Master Playback Volume'
amixer -c "$CARD" cset name='Master Playback Volume' 50%
amixer -c "$CARD" cset name='Master Playback Switch' off
amixer -c "$CARD" cset name='Master Playback Switch' on
```

Expected: `aplay` exits 0 at 48 kHz stereo without xrun or hang; volume
reads back and changes; mute/unmute reads back. Audible output is a
wired-hardware SKIP if no output is connected, but the control readback
and `pcm0p` open are not optional. Do not test `pcm0c`.

### 3.6 Gate

```sh
Z_PROBE_STAGE=S1 tests/z-family-probe.sh "$CARD"
```

Expected: `RESULT: PASS`. The checker prints SKIP for the absent PCM
2/3/4/5 entries; those are expected at S1 and do not prevent PASS. It
also rechecks the module, opt-in, override, bit 4, the exact dmesg lines,
the PCM map and the minimal mixer whitelist. It is read-only: it does
not play audio, write mixer state or reload a module.

## 4. Exact refusal strings

Any of these means S1 FAIL (unless the row explicitly says "pre-S1
skeleton", in which case S1 was not run). A refusal creates no card, no
`pcm0p`/`pcm0c` and leaves bit 4 clear.

### 4.1 Kernel / probe

| Condition | Exact dmesg message (body) | Result |
| --- | --- | --- |
| `z_family=0`, override on `0028` | `Sound Blaster Z SE detected (PCI 1102:0012, subsystem 1102:0028): the Z-family layer is not enabled yet; leaving it to the in-tree ca0132 driver` | `-ENODEV`, no card |
| C8b/C8c absent (skeleton) | no `Z SE:` lines after the opt-in line; probe returns `-EOPNOTSUPP` | pre-S1 skeleton; stop |
| `z_hw_stage=0`/`1` | stage lines contain `skipped at stage 0/1`; PCM `prepare` returns `-EIO` | not a usable S1 |
| wrong subsystem (`0023/0024/0025/0027`) | existing Z-family refusal; only `0028` is opened | `-ENODEV` |
| invalid BAR0/BAR2 | `Z candidate has invalid BAR0/BAR2 resources` | no bind |
| codec vendor mismatch | `Z SE: codec vendor mismatch...` | `-ENODEV` |
| wrong SSID | `Z SE: main codec rejected (SSID 0x...)` **or** `Z SE: codec SSID mismatch: got 0x..., expected 0x11020028` **or** `Z SE: detected ... (codec SSID ...): not supported by this driver yet` | `-ENODEV`, no card |
| codec does not answer | `Z SE: main codec did not answer (<n>)` | `-ENODEV` |
| HDA/codec probe failure | `Z SE: HDA/codec probe failed (-19)` | no card |
| codec setup failure | `Z SE: codec setup failed (...)` | no card |
| firmware missing/short | `Z SE: ... ctefx.bin unavailable` | probe fails |
| DSP marker timeout | `Z SE: DSP initialisation failed (...)` | no card |
| DSP/firmware did not start | the DSP/firmware line contains `did not start` | probe fails |
| output switch failure | `Z SE: output switch failed (...)` | no card |
| pre-registration refusal (C8c) | `Z SE: probe refused: <reason>` | no card, bit 4 clear |

If the C8c generic line is not present in the build, use the specific
line above; do not treat a missing generic line as success.

### 4.2 `z-enable` guard

These are the exact guard strings if someone runs `z-enable` before S1.
They are a refusal, not an S1 step:

```text
z-enable: refusing: Sound Blaster Z SE has no successful probe in the running module.
z_probe_ready does not have the selected card's bit set. The probe must create
PCM0 and the Master controls first; see docs/dev/reverse/05m-zse-matrix.md S1.
Nothing was changed. The in-tree snd_hda_intel + ca0132 fallback still owns the card.
```

Dry run:

```text
z-enable: dry run only: Sound Blaster Z SE has no successful probe yet;
z_probe_ready bit is not set (PCM0 + Master controls not created).
the real command would refuse; run the S1 manual probe first.
```

If the build lacks `z_family`, the guard instead says:

```text
z-enable: refusing: the installed snd-hda-codec-creative does not advertise the z_family option.
Nothing was changed. The in-tree snd_hda_intel + ca0132 fallback still owns
the card. Install a driver build with Z-family support first; see
docs/cards/Z.md and docs/INSTALL-FROM-SOURCE.md.
```

## 5. Rollback and unbind `[HW]`

The manual override is not persistent, but it stays on the PCI device
until explicitly cleared. `modprobe -r` resets `z_probe_ready`; unbinding
alone does **not** clear an already-set bit, so unload the module for a
clean rollback.

```sh
BDF=$(for d in /sys/bus/pci/devices/*; do
	[ "$(cat "$d/vendor" 2>/dev/null)" = 0x1102 ] || continue
	[ "$(cat "$d/device" 2>/dev/null)" = 0x0012 ] || continue
	[ "$(cat "$d/subsystem_device" 2>/dev/null)" = 0x0028 ] || continue
	printf '%s\n' "${d##*/}"
	break
done)

sudo modprobe -r snd-hda-codec-creative
sudo sh -c "echo '' > /sys/bus/pci/devices/$BDF/driver_override"
sudo sh -c "echo $BDF > /sys/bus/pci/drivers_probe"
```

If `modprobe -r` fails because a client holds the card, stop PipeWire or
reboot; do not force-unload. An explicit unbind before unload is only
needed if you are debugging the unbind path:

```sh
sudo sh -c "echo $BDF > /sys/bus/pci/drivers/snd-hda-codec-creative/unbind"
```

If a persistent opt-in was installed (not part of S1), remove it with:

```sh
sudo scripts/z/z-enable --disable
sudo reboot
```

### 5.1 Verify no residue

```sh
echo "--- driver ---"
readlink /sys/bus/pci/devices/$BDF/driver || echo "none"
echo "--- driver_override ---"
cat /sys/bus/pci/devices/$BDF/driver_override 2>/dev/null || true
echo "--- module ---"
lsmod | grep '^snd_hda_codec_creative ' || echo "not loaded"
echo "--- cards ---"
cat /proc/asound/cards
echo "--- Z SE proc ---"
grep -F 'SB-ZSE' /proc/asound/cards || echo "no SB-ZSE card"
echo "--- module params ---"
cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready 2>/dev/null ||
	echo "module unloaded; parameter absent"
echo "--- config residue ---"
ls -l /etc/udev/rules.d/00-z-override.rules \
      /etc/modprobe.d/ae0-z-override.conf \
      /etc/udev/rules.d/89-z-pipewire.rules 2>/dev/null || true
ls -l /usr/share/alsa-card-profile/mixer/profile-sets/creative-z.conf \
      /usr/share/alsa-card-profile/mixer/paths/creative-z-output.conf 2>/dev/null || true
modprobe -c | grep -E 'z_family|snd-hda-codec-creative' || true
```

Expected after a full rollback:

- `driver` is `snd_hda_intel`, or no driver if the in-tree quirk table
  does not know `0028`. Both are acceptable.
- `driver_override` is empty (the file may print a blank line). It must
  not say `snd-hda-codec-creative`.
- `snd_hda_codec_creative` is not loaded, so
  `/sys/module/snd_hda_codec_creative/parameters/z_probe_ready` is gone.
  If the module is still loaded, the parameter must be `0`, never `4`.
- `/proc/asound/cards` has no card whose driver is `SB-ZSE`. A stock
  in-tree ca0132 card may still contain the text `Sound Blaster Z SE` in
  its longname; that is not our card. Check the driver field, not just the
  string.
- No `/proc/asound/<id>/pcm0p` belongs to `SB-ZSE`; in particular there
  is no `pcm0c` from our module.
- No generated `00-z-override.rules` or `ae0-z-override.conf`. The shared
  `89-z-pipewire.rules`, `creative-z.conf` and `creative-z-output.conf`
  may remain from a package install and are inert without the override;
  remove them only if they were installed solely for the test, then
  reload udev and restart PipeWire.
- `modprobe -c` has no `options snd-hda-codec-creative ... z_family=1`
  from `/etc/modprobe.d`; `z_family=1` was a command-line option only.
  Alias lines from `/lib/modules` are not residue.
- `/lib/firmware/ctefx.bin` and the mixer state are untouched.
- A fresh `dmesg` after the rollback has no
  `Sound Blaster Z SE detected: first-probe opt-in enabled`, no
  `Z SE: first-probe card registered`, and no `Z SE:` failure. Historical
  lines from the S1 run remain unless dmesg was cleared, so clear it
  before the rollback check or ignore entries older than the rollback.

## 6. Copy-paste checklist

`[HW]` = physical Z SE required; `[SW]` = host-only; `[OPT]` = optional.
Tick every item; any unticked FAIL item means do not proceed.

- [ ] `[SW]` Confirm C8b/C8c: `modinfo -F parm snd-hda-codec-creative`
      shows `z_family`, `z_hw_stage`, `z_probe_ready`. If not, STOP:
      only S0 is runnable.
- [ ] `[HW]` Z SE `1102:0012` subsystem `0028` is installed; the §1.4
      sysfs loop prints one `BDF=...`.
- [ ] `[SW]` `/lib/firmware/ctefx.bin` exists and is readable (required
      before the `[HW]` probe).
- [ ] `[SW]` No `00-z-override.rules`, `ae0-z-override.conf` or active
      `89-z-pipewire.rules`; no persistent S4 opt-in.
- [ ] `[SW]` `[OPT]` Clear dmesg (`sudo dmesg -C`) or reboot before the
      probe, so old WARN/BUG lines cannot fail the checker.
- [ ] `[HW]` `sudo modprobe -r snd-hda-codec-creative`, then
      `sudo modprobe snd-hda-codec-creative z_family=1 z_hw_stage=2`.
- [ ] `[HW]` Before the probe, parameters read `z_family=1`,
      `z_hw_stage=2`, `z_probe_ready=0`.
- [ ] `[HW]` Write `snd-hda-codec-creative` to
      `/sys/bus/pci/devices/$BDF/driver_override`; read it back.
- [ ] `[HW]` Trigger `printf '%s\n' "$BDF" | sudo tee /sys/bus/pci/drivers_probe`;
      `readlink -f .../$BDF/driver` ends in `/snd-hda-codec-creative`.
- [ ] `[HW]` Save dmesg to `/tmp/zse-s1-dmesg.txt` and check all eight
      required lines from §3.1; no §4 refusal string, WARN, BUG or
      timeout.
- [ ] `[HW]` `/proc/asound/cards` has one `SB-ZSE` / `Sound Blaster Z SE`
      card; use `$CARD`, not a hardcoded id.
- [ ] `[HW]` `pcm0p` exists and `pcm0c` is absent; `ls .../ | grep '^pcm'`
      prints only `pcm0p`; `pcm0p/info` is `PLAYBACK`; PCM 1/2/3/4/5/6
      are absent as in §3.2.
- [ ] `[HW]` `amixer scontrols` shows exactly `Master Playback Volume`
      and `Master Playback Switch` (plus `Card Model` only if the amixer
      build lists card-interface controls); no forbidden control.
- [ ] `[HW]` `Card Model` value is exactly `Sound Blaster Z SE`; Master
      Volume limits 0..90, default 54; Master Switch `[on]`.
- [ ] `[HW]` `z_probe_ready` is `4` or `12`; `value & 4` nonzero;
      `scripts/z/z-enable --status` shows
      `value 4 (z=no zx=no zse=yes)` or
      `value 12 (z=no zx=no zse=yes)`, and no `Z SE probe-ready: no`.
- [ ] `[HW]` `[OPT]` `aplay -D "plughw:$CARD,0" -f S16_LE -r 48000 -c 2
      -d 2 /dev/zero` exits 0; volume/mute read back. Audible output is
      an optional wired-hardware check.
- [ ] `[HW]` `Z_PROBE_STAGE=S1 tests/z-family-probe.sh "$CARD"` returns
      `RESULT: PASS`; PCM 2/3/4/5 SKIP lines are expected at S1.
- [ ] `[SW]` Record the card id, dmesg file, `z_probe_ready` value and
      checker result in the test log.
- [ ] `[HW]` Roll back: `modprobe -r`, clear `driver_override` with an
      empty write, then `echo $BDF > /sys/bus/pci/drivers_probe`.
- [ ] `[SW]` Verify no residue: stock driver or none, empty override,
      module unloaded, no `SB-ZSE` card, no `pcm0c` from `SB-ZSE` (stock
      ca0132 may expose its own capture), no parameter bit 4, no
      generated udev/modprobe files, and no `z_family=1` in `modprobe -c`.
- [ ] `[SW]` If any persistent S4 file was installed, run
      `sudo scripts/z/z-enable --disable` and reboot before declaring the
      host stock.

Result: `PASS` / `FAIL` / `SKIP` (circle one). A failure at any required
item is S1 FAIL; a hardware-dependent playback/audible step may be
recorded as SKIP, but `pcm0p`-only, the Master/`Card Model` readback, the
eight dmesg lines and `z_probe_ready` bit 4 are not skippable.

## 7. Sources

- `docs/dev/reverse/05m-zse-matrix.md` S1, summary and rollback.
- `docs/dev/reverse/04l-s1-pcm0p.md` §3 (exact S1 contract).
- `docs/dev/reverse/05s-c8c.md` §1.1-2 (markers, refusal matrix, guard).
- `docs/dev/reverse/04i-c8b.md` §4-6 (S1 dmesg, card checks, refusals).
- `docs/dev/reverse/05l-zse-skeleton.md` §4 (S0 refusal and `-EOPNOTSUPP`).
- `tests/z-family-probe.sh` (S1 gate and exact strings it enforces).
- `scripts/z/z-enable` (status and refusal strings).
