# 04l — S1 Z SE PCM 0 playback-only contract

Status: read-only correction, 2026-12-06. No driver source changed, no
QEMU/VM. This workstream edits only `05m-zse-matrix.md`, `05s-c8c.md`,
`tests/z-family-probe.sh` and this document.

Basis: `sb-refactor` at `7f782ec`. C5 is applied (`0c554f0`); C8b
(`04i`/`04k`) and C8c (`05s`) are the target for the first functional Z SE
probe. S1 was not run in this workstream.

## 1. Problem

`05m-zse-matrix.md`, `05s-c8c.md` and `tests/z-family-probe.sh` required
both `pcm0p` **and** `pcm0c` at S1/S2. That predates C5's Z default PCM
profile. The first Z SE probe is playback-only by design: creating a
capture direction just to satisfy the old test would advertise a Z SE
capture path whose mic/ADC map does not exist.

The correction is:

- S1 expects `pcm0p` and **no** `pcm0c`;
- the exact S1 dmesg, mixer and `z_probe_ready` checks are now explicit;
- S2 keeps the same playback-only map after every reload/resume;
- S3 adds PCM 2/3/4 but does not add `pcm0c`;
- S4 does not change the PCM 0 map.

## 2. C5 source of truth

`cards/z/z_pcm.c` defines the Z/Zx/Z SE default profile with
`pcm0_capture = false`:

```c
static const struct z_pcm_profile z_pcm_default = {
	.direct_pcm = 0xff,
	.optical_in_pcm = 3,
	.optical_out_pcm = 4,
	.passthrough_pcm = 0xff,
	.wuh_pcm = 2,
	.pcm0_channels = 2,
	.rate_max = 192000,
	.rate_max_6ch = 96000,
	.rates = SNDRV_PCM_RATE_44100 | SNDRV_PCM_RATE_48000 |
		 SNDRV_PCM_RATE_88200 | SNDRV_PCM_RATE_96000,
	.pcm0_capture = false,
	.main_optical = true,
	.wuh_6ch = false,
	.tag = "Z",
};
```

`z_pcm_init_base()` creates the playback substream unconditionally and the
capture substream only when the profile asks for it:

```c
err = snd_pcm_new(chip->card, name, 0, 1, p->pcm0_capture ? 1 : 0,
		  &pcm);
...
snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_PLAYBACK, &z_pcm_ops);
if (p->pcm0_capture)
	snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_CAPTURE, &z_pcm_ops);
```

`zse_pcm_init()` is `z_pcm_init_base()` (C5), so the Z SE descriptor also
gets `pcm0p` with zero capture substreams. The eventual `optical_in_pcm=3`,
`optical_out_pcm=4` and `wuh_pcm=2` fields describe the later Z map; C5
does not create PCM 2/3/4 and no Z card add hook exists yet.

## 3. Exact S1 contract (after C8b/C8c)

### 3.1 Load and dmesg

```sh
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative z_family=1 z_hw_stage=2
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
echo snd-hda-codec-creative | sudo tee /sys/bus/pci/devices/$BDF/driver_override
echo $BDF | sudo tee /sys/bus/pci/drivers_probe
dmesg | tail -60
```

Required lines (the 04i/04k §6.2 contract):

```text
Sound Blaster Z SE detected: first-probe opt-in enabled
Z SE: GCAP 0x...., STATESTS 0x...., output SD base 0x...
Z: codec-type Zx, 37 dwords
Z SE: main codec confirmed (SSID 0x11020028)
Z SE: DSP ready (ctefx.bin, 0x40004 = 1)
Z SE: PCM 0 path ready (stage 2)
IRQ ... registered
Z SE: first-probe card registered (no debugfs yet)
```

`z_hw_stage=2` is required for a playback-capable S1; at the default stage
0 the path is inert and `prepare` fails.

Board-dependent/optional, not failures: `Z: PMR1 0x18b030 ...`,
pin-config readback, `DMA: 32-bit mask ...`, `BAR0`/`BAR2`, and
`Z: output pin 1 is 192KSR; skipped ...`.

Fail: `WARNING`, `BUG`, `Call Trace`, `timeout`,
`Z SE: main codec rejected`, `Z SE: HDA/codec probe failed`,
`Z SE: codec setup failed`, `Z SE: DSP initialisation failed`,
`Z SE: output switch failed`, or `codec SSID ... not supported`.

### 3.2 PCM map

Use the card id, not a hard-coded `SE`:

```sh
CARD=$(awk -F'[][]' '/Sound Blaster Z SE|SB-ZSE/{print $2; exit}' /proc/asound/cards)
cat /proc/asound/cards
cat /proc/asound/$CARD/pcm0p/info
ls /proc/asound/$CARD | grep -E '^pcm'
```

Expected:

| PCM | S1/S2 | S3/S4 |
| --- | --- | --- |
| 0 playback (`pcm0p`) | present | present |
| 0 capture (`pcm0c`) | **absent** | **absent** |
| 1 Direct | absent | absent |
| 2 What U Hear | absent (SKIP at S1/S2) | capture, 48 kHz, 2 ch |
| 3 optical in | absent (SKIP at S1/S2) | capture |
| 4 optical out | absent (SKIP at S1/S2) | playback |
| 5 passthrough | absent/optional | absent/optional |
| 6 DBpro | absent | absent |

S1/S2 treat PCM 2/3/4 absence as an expected SKIP; if they are already
present at S1/S2, the probe is not the minimal S1 card and the test fails.
PCM 0 capture is never expected in S1-S4.

### 3.3 Controls

```sh
amixer -c "$CARD" scontrols
amixer -c "$CARD" cget name='Card Model'
```

Expected mixer: only `Master Playback Volume` and `Master Playback Switch`,
plus the read-only `Card Model` = `Sound Blaster Z SE`.

There is no `PCM Bit Depth`, `Capture Bit Depth` or other capture control.
The Z family takes `creative_pcm_init()`'s `ops->pcm_init` return before
the AE block that adds those two controls. Forbidden at S1:
`Output Select`, `Headphone Jack`, `Speaker Config`, `Speaker
Level/Distance/Polarity`, `Enable InFX`, any `FX ...`, any `Optical ...`,
`ACM 600 Ohm Gain`, `Direct Output`, `Head Unit ...`, `DAC Filter`,
`Line Out Virtualization`.

### 3.4 `z_probe_ready` bit 4

```sh
cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready
scripts/z/z-enable --status
```

Expected: bit 4 set, i.e. `value & 4` is nonzero; `4`, or `12` when the
ZxR bit 8 is also set in the same module load. `z-enable --status` prints
`value 4 (z=no zx=no zse=yes)` (or the equivalent value) and no
`Z SE probe-ready: no` line.

C8c clears bit 4 at the start of a Z SE probe and sets it only after
bring-up, PCM 0 (`pcm0p` only), the Master controls, and
`snd_card_register()` succeed. A refusal, missing `ctefx.bin`, wrong codec
or failed control registration leaves bit 4 clear.

### 3.5 Playback and volume

```sh
aplay -D "plughw:$CARD,0" -f S16_LE -r 48000 -c 2 -d 2 /dev/zero
amixer -c "$CARD" cget name='Master Playback Volume'
amixer -c "$CARD" cset name='Master Playback Volume' 50%
amixer -c "$CARD" cset name='Master Playback Switch' off
amixer -c "$CARD" cset name='Master Playback Switch' on
```

Expected: `pcm0p` opens and runs at 48 kHz; volume reads back 0..90
(default 54, -36 dB) and changes; mute/unmute reads back (audible only on
a wired output). Do not test `pcm0c`.

## 4. S2/S3/S4 and skips

| Stage | Not skippable | Hardware-dependent SKIP |
| --- | --- | --- |
| S2 | reload loop, card/`pcm0p` return, `pcm0c` absent, bit 4, controls, no WARN | suspend/resume when there is no permission or no suspend-capable machine |
| S3 | PCM map (`pcm0p`, no `pcm0c`, PCM 2c/3c/4p required, no 1/6) | TOSLINK source at 44.1/48/88.2/96, receiver lock/loopback |
| S4 | profile property/name, profile switch, `creative-z.conf`, no `hw:%f,6` | actual wired sink/source playback/record; PipeWire not running is an environment skip |

A SKIP is not a PASS. PCM 0 remains `pcm0p` only at every stage; S3 adds
PCM 2/3/4, and S4 changes only the PipeWire profile wiring.

## 5. Changes made

- `docs/dev/reverse/05m-zse-matrix.md`
  - S1 title/preconditions now say playback-only; load uses
    `z_family=1 z_hw_stage=2`.
  - exact dmesg table, `pcm0p`/no-`pcm0c`, exact mixer, bit-4 check.
  - S2 checks `pcm0p`, no `pcm0c` and bit 4 after each reload/resume.
  - S3 table row 0 is playback only; S4 says the map does not change.
  - summary table adds S2 and separate `pcm0p`/`pcm0c` rows; fail/skip
    rules updated.
- `docs/dev/reverse/05s-c8c.md`
  - basis updated; marker contract is the exact 04i/04k S1 lines.
  - bit-4 set condition is `pcm0p` only; new §1.2.1 records the exact
    card/control contract.
  - manual sequence, gates and post-S2 plan use `pcm0p` only.
- `tests/z-family-probe.sh`
  - requires `pcm0p` and fails a present `pcm0c`;
  - checks `z_probe_ready & 4`;
  - checks the exact S1 dmesg lines and fail strings;
  - enforces the exact S1/S2 mixer whitelist and rejects `PCM Bit Depth`/
    `Capture Bit Depth`;
  - fails PCM 2/3/4 if they are present at S1/S2;
  - accepts the test-only `Z_PROBE_ROOT=<dir>` fake root (default is the
    real `/proc`/`/sys`).
- `tests/z-family-probe-test.sh` (new)
  - fake-root PASS/SKIP/FAIL coverage for the checker: `pcm0p` required,
    `pcm0c` forbidden, PCM 1/2/6 failures, `z_probe_ready` bit 4,
    the eight dmesg lines, the exact control whitelist and the refusal
    strings; see `01q-z-probe-fake-root.md`.
- `docs/dev/reverse/04l-s1-pcm0p.md` (this file).

## 6. Verification

```text
$ bash -n tests/z-family-probe.sh
bash -n: PASS

$ tests/z-family-probe.sh
Z-family first-probe checker
  [SKIP] no Z/Zx/Z SE card in /proc/asound/cards (ZxR ignored)

Checks: 0 PASS, 0 FAIL, 1 SKIP
RESULT: SKIP
exit=77

$ tests/z-family-probe-test.sh
z-family-probe fake-root test
...
Checks: 95 PASS, 0 FAIL
RESULT: PASS
```

The host has an AE-9 and a ZxR but no Z/Zx/Z SE, so the no-card SKIP path
still works. The fake-root test exercises the PASS/SKIP/FAIL branches
without root or hardware; it is documented in `01q-z-probe-fake-root.md`.
No hardware S1 run was possible; the dmesg/control/bit-4 expectations
above are the acceptance contract for C8b/C8c.

## 7. Sources

- C5 `0c554f0`; `cards/z/z_pcm.c` (`z_pcm_default`,
  `z_pcm_init_base`); `cards/z/zse/zse.c`.
- `04h-c5-pcm-patch.md` §2.4; `04i-c8b.md` §4-6;
  `04k-c6c-c8b-combined.md` §6; `04j-c6c-c8b.md` §6.2-6.5.
- `05m-zse-matrix.md`; `05s-c8c.md`; `05q-z-enable-guard.md`;
  `tests/z-family-probe.sh`; `tests/z-family-probe-test.sh`;
  `01q-z-probe-fake-root.md`.
