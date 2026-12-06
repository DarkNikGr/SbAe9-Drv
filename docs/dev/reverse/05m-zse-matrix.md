# 05m — final Z SE probe/test matrix

Status: read-only test plan, 2026-12-06. No driver source changed, no
QEMU/VM.

Basis: `sb-refactor` at `1118bff`. C3, C4, type-verbs and the Z SE
build-only skeleton (5l) are applied; C5–C8 are not. The probe patch
described in 05k has not been applied.

Dependency note: **`docs/dev/reverse/04g-*.md` does not exist** in the
current tree. The matrix uses `04c-z-data-tables.md`, `04d-z-data-
integration.md`, `04e-z-data-patch.md`, `04f-c4-outfx-patch.md`,
`02c-z-alsa-map.md`, `02d-z-controls-golden.md` and `05k`/`05l` instead.
If 04g lands later, re-check the PCM/GPIO tables against it before S1.

## 0. State of the tree

| Area | Current | Matrix meaning |
| --- | --- | --- |
| Z SE board | `cards/z/zse/zse.c`, ops stubs `-EOPNOTSUPP` (5l) | S0 is the current state |
| `zse_ops` | `identify`, `bringup`, `shutdown`, `pcm_init`, `add_controls` | no root path calls them |
| root | `creative_board_lookup()` refuses Z/Zx/Z SE (`creative_core.c:354-362`); non-ZxR falls to AE-9 (`:3952-3957`) | override probe is refused today |
| C5 PCM | not applied | PCM 0 cannot be created for Z SE |
| C6 seq | type verbs moved to `z_seq.c`; identify/prepare helpers not yet | minimal bring-up not available |
| C7 core | master controls still ZxR path | minimal Master controls not available |
| C8 ops/root | not applied | `z_family` opt-in and Z SE dispatch not available |

**S0 is the only stage runnable today.** S1+ require C5–C8 plus the probe
patch; do not mark them PASS from the skeleton.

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

### S1 — opt-in override probe, PCM 0 + Master only

Preconditions: C5–C8 applied; `z_family` exists; Z SE ops call the family
helpers; no id_table entry; `config/z/z/00-z-override.rules` inactive.
`z-enable` additionally requires the `z_probe_ready` Z SE bit (05q), which
S1 itself sets after PCM0/Master registration; for the first probe use the
manual override below, not the helper.

```sh
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative z_family=1
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
echo snd-hda-codec-creative | sudo tee /sys/bus/pci/devices/$BDF/driver_override
echo $BDF | sudo tee /sys/bus/pci/drivers_probe
dmesg | tail -60
```

Expected dmesg contract:

| Line | Required? |
| --- | --- |
| `Sound Blaster Z SE detected: first-probe opt-in enabled` | required |
| `Z: codec-type Zx, 37 dwords` | required |
| `Z SE: main codec confirmed (SSID 0x11020028)` or equivalent tag | required |
| `Z-family: DSP ready (ctefx.bin, 0x40004 = 1)` | required (current `z_dsp.c:103` tag is `Z-family` for non-ZxR; a later `Z SE:` tag is acceptable) |
| card registration/`SB-ZSE` line | required |
| any `WARNING`, `BUG`, `timeout`, `codec SSID ... not supported` | fail |

Check the card:

```sh
CARD=$(awk -F'[][]' '/Sound Blaster Z SE|SB-ZSE/{print $2; exit}' /proc/asound/cards)
cat /proc/asound/cards
cat /proc/asound/$CARD/pcm0p/info
cat /proc/asound/$CARD/pcm0c/info
amixer -c "$CARD" scontrols
```

Expected:

- `/proc/asound/cards`: one card, `driver` `SB-ZSE`, `shortname`
  `Sound Blaster Z SE`, likely id `SE` (do not hardcode; use `$CARD`).
- `pcm0p` and `pcm0c` exist; no `pcm1p` (Direct), no `pcm2c/3c/4p/5p/6c`
  yet.
- `amixer scontrols` contains exactly the required `Master Playback
  Volume`, `Master Playback Switch`, plus the read-only `Card Model`;
  generic `PCM Bit Depth`/`Capture Bit Depth` are allowed if the family
  base adds them.
- `Card Model` = `Sound Blaster Z SE`.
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

PASS: PCM 0 opens and runs at 48 kHz, volume/mute read back, no AE
controls, no WARN. FAIL: any forbidden control, AE names, xrun/hang,
DSP/firmware timeout. SKIP: PCM busy (PipeWire), no audible rig for the
volume step; the control readback is not skipped.

### S2 — reload / suspend / resume

```sh
for i in $(seq 1 10); do
  sudo modprobe -r snd-hda-codec-creative
  sudo modprobe snd-hda-codec-creative z_family=1
  # driver_override persists on the PCI device
  sleep 2
  grep -q 'Sound Blaster Z SE' /proc/asound/cards || exit 1
done
sudo systemctl suspend
# resume, then:
cat /proc/asound/cards
aplay -D "plughw:$CARD,0" -f S16_LE -r 48000 -c 2 -d 1 /dev/zero
```

PASS: 10 reloads and 5 suspend/resume cycles; card/PCM 0 return; no
firmware timeout; no WARN. FAIL: codec missing, DSP not ready, control
loss, hang. SKIP: no suspend permission (VM/remote) — record skip.
Suspend is optional for the first probe but required before marking
“experimental” in docs.

### S3 — PCM 2/3/4

Preconditions: Z card add hook creates WUH/optical; 6-ch WUH still
disabled (`Z_CAP_WUH_6CH` absent); optical pins from the Z SE descriptor.

```sh
arecord -D "hw:$CARD,2" -f S32_LE -r 48000 -c 2 -d 2 /tmp/zse-wuh.wav
arecord -D "hw:$CARD,3" -f S32_LE -r 48000 -c 2 -d 2 /tmp/zse-optin.wav
aplay  -D "hw:$CARD,4" -f S16_LE -r 48000 -c 2 -d 2 /dev/zero
```

Expected `/proc/asound/$CARD`:

| PCM | Expected | Notes |
| --- | --- | --- |
| 0 | playback+capture | analog |
| 1 | absent | no Direct |
| 2 | capture | What U Hear, 48 kHz, 2 ch |
| 3 | capture | main-codec optical in, 44.1-96 |
| 4 | playback | main-codec optical out, 44.1-96, IEC958 |
| 5 | absent/optional | passthrough `[?]` |
| 6 | absent | no DBpro |

PASS: PCM 2 records silence/mix; PCM 3 records with a TOSLINK source at
44.1/48/88.2/96 (SKIP without source); PCM 4 plays and a receiver locks
(SKIP without receiver/loopback); no PCM 1/6. FAIL: wrong device count,
missing optical, PCM 6, xrun/hang. SKIP: no optical source/receiver,
PCM busy.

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

PASS: profile property, names, switch, sinks/sources. FAIL: wrong/missing
profile, ACP selects generic, `line_in`/PCM 6, no source. SKIP: PipeWire
not running or no Z SE card.

### S5 — full controls/FX (after C7/C4 and later)

Not part of the first probe. `tests/z-family-controls.sh Z_MODEL=ZSE`
requires the 82-control golden map; do not run it as a gate for S1-S4.
`tests/zxr-acceptance.sh` remains ZxR-only until parameterized.

## 2. Expected results summary

| Surface | S0 | S1 | S3 | S4 |
| --- | --- | --- | --- | --- |
| `/proc/asound/cards` | no `SB-ZSE` (refused) | one `SB-ZSE` | same | same |
| `pcm0p/0c` | absent | present | present | present |
| `pcm2c/3c/4p` | absent | absent | present | present |
| `pcm1p/6c` | absent | absent | absent | absent |
| amixer | none/AE in-tree | Master + Card Model | + optical controls; mic only if C7 | same |
| PipeWire | stock/in-tree | generic profile | generic or creative-z | creative-z.conf |
| dmesg | refusal line | opt-in + codec + DSP | PCM lines | same |

### Pass / fail / skip rules

- **PASS** requires every required item at that stage; optional hardware
  steps may SKIP with a reason.
- **FAIL**: our module binds but no card; wrong codec SSID accepted; AE
  controls; forbidden PCM/controls; dmesg WARN/BUG; timeout/hang; wrong
  ALSA driver (`SB-ZSE` expected); profile not `creative-z.conf` at S4.
- **SKIP**: no Z SE hardware, PCM busy, no optical source/receiver, no
  PipeWire, no suspend permission, no loopback for volume. A SKIP is not a
  PASS for promotion; record it in docs.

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
   - PCM 0 + Master Volume/Switch verified;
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

- `05k-zse-probe.md` §1-5; `05l-zse-skeleton.md` §1-6.
- Current tree `1118bff`; root refusal `creative_core.c:354-362`, board
  assignment `:3952-3957`, `pci_set_master` `:3912-3913`.
- `cards/z/zse/zse.c`; `cards/z/z_family.c`; `cards/z/z_cards.c` Z SE;
  `cards/z/z_dsp.c:103`; `cards/z/z_seq.c:190`.
- `config/z/z/89-z-pipewire.rules`, `creative-z.conf`,
  `creative-z-output.conf`, `00-z-override.rules`.
- `tests/z-family-smoke.sh`, `z-family-controls.sh`,
  `z-family-config.sh`; `tests/zxr-acceptance.sh` ZxR baseline.
- `02c-z-alsa-map.md` §2-3; `02d-z-controls-golden.md`;
  `docs/cards/ZSE.md`; `docs/cards/Zx.md`, `Z.md`, `ZxR.md`.
- Missing dependency: `04g-*.md` does not exist; use 04c/04d/04e/04f.
