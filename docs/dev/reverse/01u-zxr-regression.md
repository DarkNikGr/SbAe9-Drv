# 01u — independent ZxR regression

Status: **measured 2026-12-06, PASS.** Basis: `36a61c4` for driver source
and tests. The shared checkout advanced during the run through docs-only
commits (`1fee56e`, `6f32cf5`, `8d54416`); at test time `git diff 36a61c4
HEAD` touched only `docs/`, while `tests/` and the driver were
byte-identical, and the loaded module's `srcversion` matches the local
build. No driver source was edited by this run, no QEMU/VM was started, and
this run did not reload the module or write the udev rule. Another stream
started editing `cards/*` at 23:29:25, after the acceptance finished at
23:25:44; those edits are not part of this result.

## Environment

| Item | Value |
|---|---|
| Host | AMD Ryzen 7 2700X, Fedora, kernel `7.3.6-200.fc44.x86_64` |
| Card | `ZxR` = hw 3, PCI `0000:30:00.0`, HDA id `ZxR` |
| Module | `snd_hda_codec_creative` `0.14.0-zxr`, `zxr_revision 22`, srcversion `003B23E99BF496A0A37AFB9` |
| Module file | `/lib/modules/7.3.6-200.fc44.x86_64/extra/snd-hda-codec-creative.ko.xz`; same srcversion as local `snd-hda-codec-creative.ko` |
| Mixer | 74 simple controls; playback PCMs 0,1,4,5; capture PCMs 0,2,3,6 |
| Audio stack | PipeWire 1.6.12 (PulseAudio 15.0.0 protocol), WirePlumber |
| Baseline profile | `output:analog-surround-51+input:analog-stereo` on the ZxR |
| Default sink | AE-9 (`alsa_output.pci-0000_2d_00.0.analog-stereo`), unchanged |
| Run window | 2026-12-06 23:23:30–23:25:44 +02:00 |
| Artifacts | `/tmp/zxr-regression/`, step logs `/tmp/zxr-acceptance.NJoHH6/` |

The AE-9 was never addressed by either test; all commands use `-c ZxR` or
`hw:ZxR,...` / the `alsa_card.pci-0000_30_00.0` card.

## 1. `tests/z-family-smoke.sh ZxR`

Exit 0. PipeWire was running for this step.

```text
Z-family smoke test
  card: ZxR
  [PASS] module snd_hda_codec_creative is loaded
  [PASS] ALSA card directory /proc/asound/ZxR present
  [PASS] mixer controls: 74
  [PASS] playback 48 kHz stereo, 1 s
  [PASS] capture PCM 0 is registered
  [PASS] capture devices: 4

RESULT: PASS
```

Counts: **6 PASS, 0 FAIL, 0 SKIP**. No busy-SKIP occurred.

## 2. `tests/zxr-acceptance.sh --with-hardware --release-pipewire`

Runner exit **0**. Every step row is PASS; no `[FAIL]` marker exists in any
step log.

| # | Step | PASS | FAIL | SKIP |
|---:|---|---:|---:|---:|
| 1 | syntax checks | 30 | 0 | 0 |
| 2 | DDL offline encode | 22 | 0 | 0 |
| 3 | codec defaults | 4 | 0 | 2 |
| 4 | WUH 6ch | 7 | 0 | 3 |
| 5 | latency/periods | 41 | 0 | 0 |
| 6 | jack presence | 11 | 0 | 1 |
| 7 | panel controls | 14 | 0 | 0 |
| 8 | Direct exit | 25 | 0 | 2 |
| 9 | main suite | 76 | 0 | 6 |
| 10 | Mic EQ (v6) | 38 | 0 | 0 |
| 11 | polarity/centre (v6) | 27 | 0 | 0 |
| — | post-run safety | — | — | — |

```text
Steps:  12 PASS, 0 FAIL, 0 SKIP  (12 steps)
Checks: 295 PASS, 0 FAIL, 14 SKIP
RESULT: PASS (SKIP is not a failure)
```

The 14 SKIP checks are environmental or deliberately gated; none blocked a
whole step:

- **codec defaults (2):** `Capture Volume` is a restored snapshot, so its
  default is gated behind `--with-reload`; `pin-config readback` needs
  `/sys/kernel/debug/0000:30:00.0/cmd`, which is not present.
- **WUH 6ch (3):** `Capture Channel Map` is unset until PipeWire/alsactl
  uses the source; the 6-channel capture was silent in this rig; the
  driver-log line is only emitted on a fresh bind.
- **jack presence (1):** debugfs jack file is not readable by the
  unprivileged test user.
- **Direct exit (2):** both relay/DAC equality checks need root-only
  debugfs state.
- **main suite (6):** `Mic Monitor used` is an AE-9-only control;
  ZxR ACM mic capture timed out at 12 s; the line-in self-loop has no
  signal (`-101.6 dBFS`, no front-RCA → DBpro-RCA cable); and the three
  `default:` rows (bass management, capture levels, output/layout) need
  `--with-reload`.

No hardware step was blocked as a whole: PL, capture enumeration, 5.1
latency/period checks, direct-exit renegotiation, v6 Mic EQ and
polarity/centre all executed on the card.

## 3. dmesg key lines

The ring buffer was cleared immediately before this regression, so every
line below is from this run (unless marked bind-time). Counts are limited
to the acceptance window (through 23:25:44); the stack restore opens the
sources again and repeats a few of them. There are **0** `error`, `warn`,
`fault`, `BUG`, `oops` or `timeout` matches.

```text
snd-hda-codec-creative 0000:30:00.0: ZxR: leaving Direct with a 192000 Hz stream on PCM 0; stopping it for the headphones, reopen at 96 kHz   (x2)
snd-hda-codec-creative 0000:30:00.0: ZxR: Mic Monitor on
snd-hda-codec-creative 0000:30:00.0: ZxR: Mic Monitor off
snd-hda-codec-creative 0000:30:00.0: ZxR line-in: pin 0x11 unmuted (0x24); no accessible gain   (x5)
snd-hda-codec-creative 0000:30:00.0: ZxR line-in: pin 0x11 muted (0x0); no accessible gain       (x7)
snd-hda-codec-creative 0000:30:00.0: optical in: no signal; recording silence until one comes in (x3)
snd-hda-codec-creative 0000:2d:00.0: optical in: no signal; recording silence until one comes in (x3)
snd-hda-codec-creative 0000:30:00.0: scp: cleared a reply nobody waited for: hdr 0x........ (1 words, first 0x00000000)   (x52)
```

The two `leaving Direct ... for the headphones` lines come from the
Direct-exit test's 192 kHz → 96 kHz renegotiation and are the expected
driver log for that step. The `30:00.0` line-in/optical lines are the
self-loop test probing the unconnected DBpro RCA and TOSLINK inputs. The
three `2d:00.0` lines are the AE-9's PipeWire source closing when the
desktop stack was released before the WUH step; no test opens an AE-9
device.

Bind-time lines from the journal (module load at 23:13, before this run):

```text
snd-hda-codec-creative 0000:30:00.0: ZxR: PMR1 0x18b030 0x43 -> 0x53 (PDSNS)
snd-hda-codec-creative 0000:30:00.0: ZxR: ACM headphones configured, microphone configured
snd-hda-codec-creative 0000:30:00.0: ZxR: ACM PCMs registered
snd-hda-codec-creative 0000:30:00.0: ZxR: DBpro optical path confirmed in D0
```

The SCP drain message is pre-existing noise (also present before the run),
not new in this regression.

## 4. Cleanup and restoration

- PipeWire, `pipewire-pulse` and WirePlumber are **active** again;
  `pulseaudio` is **inactive**, matching the pre-run baseline.
- `90-alsa-restore.rules` is present at both `/usr/lib/udev/rules.d/` and
  `/lib/udev/rules.d/` with the same SHA-256
  `b1208eae9bfb9f920409b0563900b467946f5ba5d323a2e2a7aaf60ada8053e3`.
  No `*.zxr-testsuite.saved` backup remains.
- ZxR profile after the runner: the card came back with only
  `off`/`input:analog-stereo`/`pro-audio`, i.e. **all output profiles were
  missing**, although the runner's own post-run safety row passed (it checks
  units and udev, not card profiles). A single
  `systemctl --user restart wireplumber` restored the saved route, and no
  `pactl set-card-profile` was needed.
- Final verified state:

```text
Active Profile: output:analog-surround-51+input:analog-stereo
alsa_output.pci-0000_30_00.0.analog-surround-51   s32le 6ch 48000Hz  SUSPENDED
alsa_output.pci-0000_30_00.0.optical_out          s32le 2ch 48000Hz  SUSPENDED
alsa_input.pci-0000_30_00.0.{analog-stereo,line_in,what_u_hear_51,optical_in}
```

The profile loss is a **restore-order/session-manager race, not a driver
failure**: the runner starts `pipewire.socket` and then WirePlumber right
after the card was exercised, and WirePlumber logs
`s-monitors: Failed to create ALSA node
alsa_input.pci-0000_30_00.0.analog-stereo: ... PipeWire proxy destroyed`
before settling on the input-only profile set. Restarting WirePlumber
re-reads `creative-zxr.conf` and the 5.1 route. Suggested follow-up for the
runner (not applied here): after restoring the units, either restart
WirePlumber once more or assert the ZxR `Active Profile`/sinks before
declaring post-run safety, so an unattended run leaves the desktop with
outputs.

## Verdict

**PASS.** Smoke 6/6; acceptance 12/12 step rows PASS, 295 checks PASS,
0 FAIL, 14 SKIP, runner exit 0. ZxR 5.1 profile and both ZxR sinks are
present at the end of the session; udev and the user audio units are
restored. The only caveat is the non-driver WirePlumber restore race
described above.
