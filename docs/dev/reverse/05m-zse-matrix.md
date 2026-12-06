# 05m — final Z SE probe/test matrix

Status: read-only test plan, 2026-12-06. No driver source changed, no
QEMU/VM.

Basis: `sb-refactor` at `7f782ec`. C5 (`0c554f0`), C6a/b1/b2, C7a/b/c
and C8a are applied; C8b (`04i`/`04k`) and C8c (`05s`) are not. The Z SE
bring-up is still the `-EOPNOTSUPP` skeleton (5l), so S1+ cannot run from
this tree until C8b/C8c land.

Dependency note: `04g-c8-bringup.md` now exists. The current matrix also
uses `04h-c5-pcm-patch.md`, `04i-c8b.md`, `04k-c6c-c8b-combined.md` and
`04l-s1-pcm0p.md` (the S1 playback-only correction), together with
`04c`/`04d`/`04e`/`04f`, `02c-z-alsa-map.md`,
`02d-z-controls-golden.md` and `05k`/`05l`.

## 0. State of the tree

| Area | Current | Matrix meaning |
| --- | --- | --- |
| Z SE board | `cards/z/zse/zse.c`, ops stubs `-EOPNOTSUPP` (5l) | S0 is the current state |
| `zse_ops` | `identify`, `bringup`, `shutdown`, `pcm_init`, `add_controls` | no root path calls them until C8b |
| root | C8a selects Z SE under `z_family`; bring-up is still the stub (`:4050`) | S0 refuses, or reaches `-EOPNOTSUPP` |
| C5 PCM | applied (`cards/z/z_pcm.c`); Z default `pcm0_capture=false` | PCM 0 is playback-only |
| C6 seq | C6a/b1/b2 applied | sequence helpers available |
| C7 core | C7a/b/c applied | Master controls available; full map later |
| C8 ops/root | C8a applied; C8b/C8c not | opt-in exists; functional Z SE probe not available |

**S0 is the only stage runnable today.** S1+ require C8b/C8c plus the
04i/04k probe; do not mark them PASS from the skeleton.

## 1. Ordered ladder

### S0 — no-binding / refusal baseline (today)

```sh
lspci -D -d 1102:0012
lsmod | grep snd_hda_codec_creative
cat /proc/asound/cards
```

Expected:

- No `[SE]`/`SB-ZSE` card. The Z SE may be on `snd_hda_intel` + `ca0132`
  (in-tree) or unbound, depending on the kernel; both are acceptable.
- `zse_ops` is never called; no `Z SE:` log.
- If a Z SE is override-bound, one line:
  `Sound Blaster Z SE detected (PCI 1102:0012, subsystem 1102:0028):
  the Z-family layer is not enabled yet; leaving it to the in-tree
  ca0132 driver`
  followed by `-ENODEV`, no card.

PASS: above. FAIL: card claimed by our module, AE controls appear, or
kernel WARN. SKIP: no Z SE present.

### S1 — opt-in override, PCM 0 playback + Master only

Preconditions: C8b/C8c applied (04i/04k, 05s); `z_family` and
`z_hw_stage=2` exist; Z SE ops call the family helpers; no id_table entry;
`config/z/z/00-z-override.rules` inactive. C5's Z default profile is
playback-only (`pcm0_capture=false`), so S1 must show `pcm0p` and **no**
`pcm0c`.

`z-enable` additionally requires the `z_probe_ready` Z SE bit
`BIT(Z_CARD_ZSE)` = 4 (05q). C8c clears bit 4 at the start of a Z SE probe
and sets it only after bring-up, PCM 0, the Master controls and
`snd_card_register()` succeed; for the first probe use the manual override
below, not the helper.

```sh
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative z_family=1 z_hw_stage=2
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
echo snd-hda-codec-creative | sudo tee /sys/bus/pci/devices/$BDF/driver_override
echo $BDF | sudo tee /sys/bus/pci/drivers_probe
dmesg | tail -60
```

Expected dmesg contract (exact S1 lines from 04i/04k §6.2):

| Line | Required? |
| --- | --- |
| `Sound Blaster Z SE detected: first-probe opt-in enabled` | required |
| `Z SE: GCAP 0x…, STATESTS 0x…, output SD base 0x…` | required |
| `Z: codec-type Zx, 37 dwords` | required |
| `Z SE: main codec confirmed (SSID 0x11020028)` | required |
| `Z SE: DSP ready (ctefx.bin, 0x40004 = 1)` | required |
| `Z SE: PCM 0 path ready (stage 2)` | required; `z_hw_stage=2` |
| `IRQ … registered` | required |
| `Z SE: first-probe card registered (no debugfs yet)` | required |
| `Z: PMR1 …`, pin readback, `DMA: 32-bit mask …`, `BAR0`/`BAR2`, `Z: output pin 1 is 192KSR; skipped …` | board-dependent; not a failure |
| `WARNING`, `BUG`, `timeout`, `Z SE: main codec rejected`, `Z SE: HDA/codec probe failed`, `Z SE: codec setup failed`, `Z SE: DSP initialisation failed`, `Z SE: output switch failed`, `codec SSID … not supported` | fail |

Check the card:

```sh
CARD=$(awk -F'[][]' '/Sound Blaster Z SE|SB-ZSE/{print $2; exit}' /proc/asound/cards)
cat /proc/asound/cards
cat /proc/asound/$CARD/pcm0p/info
ls /proc/asound/$CARD | grep -E '^pcm'
amixer -c "$CARD" scontrols
amixer -c "$CARD" cget name='Card Model'
cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready
scripts/z/z-enable --status
```

Expected:

- `/proc/asound/cards`: one card, `driver` `SB-ZSE`, `shortname`
  `Sound Blaster Z SE`, likely id `SE` (do not hardcode; use `$CARD`).
- `pcm0p` exists and `pcm0c` does **not**: C5's Z default profile has
  `pcm0_capture=false`. PCM 1/2/3/4/5/6 are absent (no Direct, optical or
  DBpro yet).
- The mixer has exactly `Master Playback Volume` and `Master Playback
  Switch`, plus the read-only `Card Model`; `Card Model` =
  `Sound Blaster Z SE`. There is no `PCM Bit Depth`, `Capture Bit Depth`
  or other capture control: the family `pcm_init` returns before the AE
  block that adds the bit-depth controls.
- `z_probe_ready` is `4` (or `12` when the ZxR bit 8 is also set), i.e.
  `value & 4` is nonzero; `scripts/z/z-enable --status` shows
  `value 4 (z=no zx=no zse=yes)` (or the equivalent value line).
- Forbidden at S1: `Output Select`, `Headphone Jack`, `Speaker Config`,
  `Speaker Level/Distance/Polarity`, `Enable InFX`, any `FX ...`, any
  `Optical ...`, `ACM 600 Ohm Gain`, `Direct Output`, `Head Unit ...`,
  `DAC Filter`, `Line Out Virtualization`.

Play/volume:

```sh
aplay -D "plughw:$CARD,0" -f S16_LE -r 48000 -c 2 -d 2 /dev/zero
amixer -c "$CARD" cget name='Master Playback Volume'
amixer -c "$CARD" cset name='Master Playback Volume' 50%
amixer -c "$CARD" cset name='Master Playback Switch' off
amixer -c "$CARD" cset name='Master Playback Switch' on
tests/z-family-smoke.sh "$CARD"
```

PASS: `pcm0p` opens and runs at 48 kHz, `pcm0c` is absent, volume/mute
read back, `z_probe_ready` has bit 4, no AE controls, no WARN. FAIL: any
forbidden control, AE names, `pcm0c` present, missing bit 4, missing
required dmesg line, xrun/hang, DSP/firmware timeout. SKIP: PCM busy
(PipeWire), no audible rig for the volume step; the control readback,
`pcm0p`-only check and bit-4 check are not skipped.

### S2 — reload / suspend / resume

```sh
for i in $(seq 1 10); do
  sudo modprobe -r snd-hda-codec-creative
  sudo modprobe snd-hda-codec-creative z_family=1 z_hw_stage=2
  # driver_override persists on the PCI device
  sleep 2
  grep -q 'Sound Blaster Z SE' /proc/asound/cards || exit 1
  [ -e "/proc/asound/$CARD/pcm0p" ] || exit 1
  [ ! -e "/proc/asound/$CARD/pcm0c" ] || exit 1
  test $(( $(cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready) & 4 )) -ne 0 || exit 1
done
sudo systemctl suspend
# resume, then:
cat /proc/asound/cards
ls /proc/asound/$CARD | grep -E '^pcm'
test $(( $(cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready) & 4 )) -ne 0
aplay -D "plughw:$CARD,0" -f S16_LE -r 48000 -c 2 -d 1 /dev/zero
```

PASS: 10 reloads and 5 suspend/resume cycles; the card, `pcm0p` (and no
`pcm0c`) and `z_probe_ready` bit 4 return after each successful probe; no
firmware timeout; no WARN. FAIL: codec missing, DSP not ready, bit 4
cleared after a successful probe, control loss, hang. SKIP: no suspend
permission or no suspend-capable machine (VM/remote) — record the skip;
the reload loop and bit-4 check are not skippable. Suspend is optional for
the first probe but required before marking “experimental” in docs.

### S3 — PCM 2/3/4

Preconditions: Z card add hook creates WUH/optical; 6-ch WUH still
disabled (`Z_CAP_WUH_6CH` absent); optical pins from the Z SE descriptor.
PCM 0 remains playback-only (`pcm0p`, no `pcm0c`); S3 does not add
capture to PCM 0.

```sh
arecord -D "hw:$CARD,2" -f S32_LE -r 48000 -c 2 -d 2 /tmp/zse-wuh.wav
arecord -D "hw:$CARD,3" -f S32_LE -r 48000 -c 2 -d 2 /tmp/zse-optin.wav
aplay  -D "hw:$CARD,4" -f S16_LE -r 48000 -c 2 -d 2 /dev/zero
```

Expected `/proc/asound/$CARD`:

| PCM | Expected | Notes |
| --- | --- | --- |
| 0 | playback | analog, `pcm0p` only (no `pcm0c`) |
| 1 | absent | no Direct |
| 2 | capture | What U Hear, 48 kHz, 2 ch |
| 3 | capture | main-codec optical in, 44.1-96 |
| 4 | playback | main-codec optical out, 44.1-96, IEC958 |
| 5 | absent/optional | passthrough `[?]` |
| 6 | absent | no DBpro |

PASS: `pcm0p` still present and `pcm0c` still absent; PCM 2 records
silence/mix; PCM 3 records with a TOSLINK source at 44.1/48/88.2/96
(SKIP without source); PCM 4 plays and a receiver locks (SKIP without
receiver/loopback); no PCM 1/6. FAIL: wrong device count, `pcm0c`
appearing, missing optical, PCM 6, xrun/hang. SKIP: no optical
source/receiver, PCM busy; hardware-dependent optical records/playback
may SKIP with a reason, the PCM-map check may not.

### S4 — config activation (only after S3)

Keep the `00-z-override.rules` manual. Activate only the guarded profile
and 89 rule, as in 05f stage 2:

```sh
sudo install -Dm644 config/z/z/creative-z.conf \
  /usr/share/alsa-card-profile/mixer/profile-sets/creative-z.conf
sudo install -Dm644 config/z/z/creative-z-output.conf \
  /usr/share/alsa-card-profile/mixer/paths/creative-z-output.conf
sudo install -Dm644 config/z/z/89-z-pipewire.rules \
  /etc/udev/rules.d/89-z-pipewire.rules
sudo udevadm control --reload
sudo udevadm trigger --subsystem-match=sound --action=change
systemctl --user restart pipewire pipewire-pulse wireplumber
```

Expected PipeWire:

- `udevadm info --query=property --path=/sys/class/sound/cardN` has
  `ACP_PROFILE_SET=creative-z.conf` and `ID_MODEL_FROM_DATABASE` absent or
  `Sound Blaster Z SE`.
- `pactl list cards short` shows one `alsa_card.pci-...` for `SB-ZSE`.
- `pactl list cards` shows:
  - `output:analog-stereo+input:analog-stereo` priority 6565;
  - `output:analog-surround-51+input:analog-stereo` priority 765;
  - output-only/input-only and `basic:` twins;
  - no `line_in`, `rear_rca`, `direct-stereo`, `hw:%f,6`.
- `pactl set-card-profile <name> output:analog-stereo+input:analog-stereo`
  succeeds and creates one sink and the expected source(s);
  `output:analog-surround-51+input:analog-stereo` succeeds and creates a
  6-channel sink.
- `tests/z-family-config.sh "$CARD"` PASS; `spa-acp-tool` profile count
  matches the profile set; no AE/ZxR names.
- The card still exposes `pcm0p` only; S4 does not add `pcm0c`.

PASS: profile property, names, switch, sinks/sources. FAIL: wrong/missing
profile, ACP selects generic, `line_in`/PCM 6, `pcm0c`, no source. SKIP:
PipeWire not running, no Z SE card, or no profile tools; actual
sink/source playback/record needs wired hardware and may SKIP with a
reason. The property/profile-name checks are not hardware-dependent and
are not skipped.

### S5 — full controls/FX (after C7/C4 and later)

Not part of the first probe. `tests/z-family-controls.sh Z_MODEL=ZSE`
requires the 82-control golden map; do not run it as a gate for S1-S4.
`tests/zxr-acceptance.sh` remains ZxR-only until parameterized.

## 2. Expected results summary

| Surface | S0 | S1 | S2 | S3 | S4 |
| --- | --- | --- | --- | --- | --- |
| `/proc/asound/cards` | no `SB-ZSE` (refused) | one `SB-ZSE` | same after each reload | same | same |
| `pcm0p` | absent | present | present | present | present |
| `pcm0c` | absent | absent | absent | absent | absent |
| `pcm2c/3c/4p` | absent | absent | absent | present | present |
| `pcm1p/6c` | absent | absent | absent | absent | absent |
| amixer | none/AE in-tree | two Master + `Card Model` | same | + optical controls; mic only if C7 | same |
| `z_probe_ready` | 0/none | bit 4 set | bit 4 after each probe | bit 4 | bit 4 |
| PipeWire | stock/in-tree | generic profile | generic profile | generic or creative-z | creative-z.conf |
| dmesg | refusal line | exact S1 lines | same each probe | PCM lines | same |

### Pass / fail / skip rules

- **PASS** requires every required item at that stage; optional hardware
  steps may SKIP with a reason.
- **FAIL**: our module binds but no card; wrong codec SSID accepted; AE
  controls; forbidden PCM/controls; `pcm0c` present at S1-S4; missing
  `z_probe_ready` bit 4 after a successful S1/S2 probe; missing required
  S1 dmesg line; dmesg WARN/BUG; timeout/hang; wrong ALSA driver
  (`SB-ZSE` expected); profile not `creative-z.conf` at S4.
- **SKIP**: no Z SE hardware, PCM busy, no optical source/receiver, no
  suspend permission/capable machine, no PipeWire, no loopback for
  volume. These hardware-dependent steps are not PASS; `pcm0p`-only,
  the Master/`Card Model` readback and bit 4 are not skippable. Record
  every SKIP in docs.

## 3. Rollback and residue

```sh
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
sudo modprobe -r snd-hda-codec-creative
sudo sh -c "echo '' > /sys/bus/pci/devices/$BDF/driver_override"
sudo sh -c "echo $BDF > /sys/bus/pci/drivers_probe"
```

Verify:

```sh
readlink /sys/bus/pci/devices/$BDF/driver          # snd_hda_intel or none
cat /proc/asound/cards                              # no SB-ZSE card
lsmod | grep snd_hda_codec_creative                 # unloaded
modprobe -c | grep -E 'z_family|snd-hda-codec-creative'
ls /etc/udev/rules.d/00-z* /etc/modprobe.d/ae0-z* 2>/dev/null
ls /usr/share/alsa-card-profile/mixer/profile-sets/creative-z.conf 2>/dev/null
```

Residue rules:

- `driver_override` is empty; `driver` is `snd_hda_intel` (or no driver
  for a Z SE unsupported by the in-tree quirk table).
- No active `00-z-override.rules`, `ae0-z-override.conf`, or
  `89-z-pipewire.rules` unless S4 was explicitly enabled; remove S4 files
  if rolling back the whole probe.
- Remove `creative-z.conf`/`creative-z-output.conf` from the installed
  profile paths if they were installed only for the test; udev reload and
  restart PipeWire afterwards.
- `modprobe -c` has no `z_family=1` left in `/etc/modprobe.d`; it was a
  command-line option only.
- `/lib/firmware/ctefx.bin` and mixer state are untouched.

Rollback to stock audio: `scripts/restore-stock-audio.sh` removes the
driver and boot wiring; it also removes AE-7/test files. Do not remove
`/lib/firmware`.

## 4. After Z SE passes: Z and Zx

Z SE is the first Z3 card; do not generalize from it without per-card
runs.

### Z (`0023/0024/0027`)

- Three PCI/codec pairs; the current `creative_board_z` points only at
  `z_cards[0]`. Fix descriptor selection per subsystem before claiming Z
  (05d §2.2). `0027` has no PinConfig block and uses the inherited map.
- Same PCM 0/2/3/4 target; no ACM, no DBpro, no Direct.
- Run S1-S4 per subsystem ID; compare the 82-control golden map only
  after C7/FX.
- `0023/0024/0027` must not be enabled by a family-wide override until
  each has a run; a single `z_family=1` may accept all three only after
  tests.

### Zx (`0025`)

- Z board + ACM/front-panel bundle; `Z_CAP_FRONT_PANEL` present.
- Need ACM output/mic/jack mapping, `Output Select` (Headphones/Speakers)
  and any front-panel detect; no 600 Ω, no DBpro, no Direct unless proven.
- The shared `creative-z.conf` may need a Zx-specific variant if the ACM
  changes the input/output mapping.
- Run S1-S4; the `Headphone Jack` control is optional until detect is
  confirmed.

### ZxR

- Must remain the regression baseline throughout; `tests/zxr-
  acceptance.sh` must stay green (288 PASS at `9b484f9`).
- Do not enable Z/Zx/Z SE by id_table until per-card runs pass; keep
  `driver_override`/`z_family` opt-in.

## 5. `docs/cards/ZSE.md` status/unknowns

Current status says **scaffolding**, which is correct until S1-S3 pass.
No edit is needed now. Proposed updates:

1. After S1-S2 pass: change status to **experimental, opt-in**, add a
   “First probe” row:
   - PCI `0028`, codec `11020028`, driver `SB-ZSE`;
   - `pcm0p` + Master Volume/Switch verified (no `pcm0c`);
   - `zse.c` skeleton/ops wired; no id_table, `z_family=1`.
2. After S3: add PCM 2/3/4 verified rows and mark PCM 5/6 absent/`[?]`.
3. After S4: add the config activation result (`creative-z.conf`, 89
   rule active; `ACP_PROFILE_SET`), and only then remove “scaffolding”.
4. Unknowns table: update items 3 (`Input Select`), 4 (Direct), 5 (rear
   jack), 7 (optical `0x0c` vs `0x0d`), 10 (PCM 5/6-ch WUH), 12 (Command
   gating) with measured results. Keep items 1/2/6/8/9/11 as `[?]` until
   data.
5. Do not claim the 82-control map or InFX/OutFX from S1-S4; those need
   C7/C4 and the golden test.

## 6. Sources

- `05k-zse-probe.md` §1-5; `05l-zse-skeleton.md` §1-6; `04l-s1-pcm0p.md`.
- Current tree `7f782ec`; C5 `0c554f0`; root selection
  `creative_core.c` (`z_family`, Z SE branch), `pci_set_master` and board
  assignment.
- `04h-c5-pcm-patch.md` (C5 Z default `pcm0_capture=false`);
  `04i-c8b.md` §4-6 and `04k-c6c-c8b-combined.md` §6 (exact S1 dmesg and
  controls); `04j-c6c-c8b.md` §6.3.
- `cards/z/zse/zse.c`; `cards/z/z_family.c`; `cards/z/z_cards.c` Z SE;
  `cards/z/z_pcm.c` (`z_pcm_default`, `z_pcm_init_base`); `cards/z/z_dsp.c`.
- `config/z/z/89-z-pipewire.rules`, `creative-z.conf`,
  `creative-z-output.conf`, `00-z-override.rules`.
- `tests/z-family-probe.sh`, `z-family-smoke.sh`, `z-family-controls.sh`,
  `z-family-config.sh`; `tests/zxr-acceptance.sh` ZxR baseline.
- `02c-z-alsa-map.md` §2-3; `02d-z-controls-golden.md`;
  `docs/cards/ZSE.md`; `docs/cards/Zx.md`, `Z.md`, `ZxR.md`.
