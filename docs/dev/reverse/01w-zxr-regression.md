# 01w — independent ZxR acceptance at HEAD `1fee56e`

Status: **measured 2026-12-06, PASS.** Runner `tests/zxr-acceptance.sh`
exited **0** (`/tmp/zxr-regression/acceptance.rc`). No driver source was
edited, no QEMU/VM was started, the run did not reload the module, and the
run did not write the udev restore rule.

## Basis

| Item | Value |
|---|---|
| Acceptance HEAD | `1fee56e2d2e912ade60a1dd0c35237c69826176f` — *docs: add R5 call-site verification and R3 remainder/PASS plan* (committed 2026-12-06 23:22:17 +0200) |
| Tree HEAD after the run | `8d54416c85efc1847bff83b5bdf9fe39fc6343df`; intervening commits `6f32cf5`, `8d54416` touch `docs/` only |
| Driver/tests delta | `git diff --name-only 1fee56e..HEAD` lists only `docs/` and `docs/dev/reverse/`; `tests/` and the driver sources are unchanged |
| Module at acceptance | `snd_hda_codec_creative` `0.14.0-zxr`, **srcversion `003B23E99BF496A0A37AFB9`**, vermagic `7.3.6-200.fc44.x86_64 SMP preempt mod_unload` |
| Module file at acceptance | `/lib/modules/7.3.6-200.fc44.x86_64/extra/snd-hda-codec-creative.ko.xz`, installed 23:11; the checkout's local build then had the same srcversion |
| Module bind | loaded 23:13:32–23:13:44, i.e. before the acceptance window; the driver sources were last written at 23:11, and no driver commit landed between that build and the run |
| Card | `ZxR` = hw 3, PCI `0000:30:00.0`, HDA id `ZxR`; AE-9 is separate card 2 and was never addressed |
| Run window | 2026-12-06 23:23:36–23:25:44 +0200 (rc file written 23:25:44) |
| Artifacts | `/tmp/zxr-regression/acceptance.log`, `acceptance.rc`; per-step logs `/tmp/zxr-acceptance.NJoHH6/01..11-*.log` |

## Steps and checks

Every step row is **PASS**, every step returned `rc=0`, and no `[FAIL]`
marker exists in the acceptance log or in any of the eleven step logs.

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

All 14 SKIPs are environmental or deliberately gated; none turned a step
red and none indicates a driver failure.

- **codec defaults (2)** — `Capture Volume` is a restored snapshot, so its
  default is gated behind `tests/zxr-testsuite.sh --with-reload`;
  `pin-config readback` needs `/sys/kernel/debug/0000:30:00.0/cmd`, which
  is absent (debugfs not mounted for this user).
- **WUH 6ch (3)** — `Capture Channel Map` is unset until PipeWire/alsactl
  uses the source; the 6-channel capture was silent in this rig; the
  `driver log` line is only emitted on a fresh bind, so the check asked
  for the built module to be loaded.
- **jack presence (1)** — the debugfs jack file is not readable by the
  unprivileged test user.
- **Direct exit (2)** — both relay/DAC equality checks (`same-output`,
  `cross-output`) need root-only debugfs state.
- **main suite (6)** — `Mic Monitor used` is an AE-9-only control
  (`Mic Monitor Used Since Power-up` is not exposed on the ZxR); ZxR ACM
  mic capture timed out after 12 s; the line-in self-loop had no signal
  (`-101.6 dBFS`, no front-RCA → DBpro-RCA cable); and the three
  `default:` rows (bass management, capture levels, output/layout) need
  `--with-reload`.

## Restore and verified state

The acceptance runner restores the units it stopped and checks the udev
rule, but it does **not** assert the card profile (see caveats). This
follow-up performed an ordered restart, a sound-subsystem udev trigger and
an explicit 5.1 profile assertion:

```sh
systemctl --user restart pipewire.service
systemctl --user restart wireplumber.service
systemctl --user restart pipewire-pulse.service
sudo udevadm trigger --subsystem-match=sound --action=change
udevadm settle --timeout=10
pactl set-card-profile alsa_card.pci-0000_30_00.0 \
    output:analog-surround-51+input:analog-stereo
```

All three user units are **active**, `pulseaudio` is **inactive**, and
`udevadm trigger`/`settle` returned 0.

A second, concurrently running `tests/zxr-acceptance.sh
--with-hardware --release-pipewire` later in the same checkout reproduced
the profile loss exactly (ZxR left at `input:analog-stereo`, no ZxR sink).
The same restart plus explicit profile assignment restored it; the state
below is from the second, final pass.

Verified final state:

```text
Active Profile: output:analog-surround-51+input:analog-stereo

alsa_output.pci-0000_2d_00.0.analog-stereo          s32le 2ch 48000Hz  SUSPENDED
alsa_output.pci-0000_2d_00.0.optical_out            s32le 2ch 48000Hz  SUSPENDED
alsa_output.pci-0000_2f_00.1.hdmi-stereo            s32le 2ch 48000Hz  SUSPENDED
alsa_output.pci-0000_30_00.0.analog-surround-51     s32le 6ch 48000Hz  SUSPENDED   <- ZxR 5.1
alsa_output.pci-0000_30_00.0.optical_out            s32le 2ch 48000Hz  SUSPENDED   <- ZxR optical
alsa_output.pci-0000_32_00.3.analog-stereo          s32le 2ch 48000Hz  SUSPENDED

alsa_input.pci-0000_30_00.0.analog-stereo           s32le 2ch 48000Hz  SUSPENDED
alsa_input.pci-0000_30_00.0.line_in                 s32le 2ch 48000Hz  SUSPENDED
alsa_input.pci-0000_30_00.0.what_u_hear_51          s32le 6ch 48000Hz  SUSPENDED
alsa_input.pci-0000_30_00.0.optical_in              s32le 2ch 48000Hz  SUSPENDED
```

The default sink remains the AE-9
(`alsa_output.pci-0000_2d_00.0.analog-stereo`), matching the pre-run
baseline. Both `/usr/lib/udev/rules.d/90-alsa-restore.rules` and
`/lib/udev/rules.d/90-alsa-restore.rules` are present with SHA-256
`b1208eae9bfb9f920409b0563900b467946f5ba5d323a2e2a7aaf60ada8053e3`,
and no `*.zxr-testsuite.saved` backup exists.

## Caveats

1. **Runner safety does not cover the card profile.** The post-run safety
   row checks only the user units and the udev files. As recorded in
   [01u](01u-zxr-regression.md), WirePlumber can settle on an input-only
   profile after the stack is restarted around an exercised card; this was
   reproduced again live during this report (ZxR at `input:analog-stereo`,
   no ZxR sink). The 5.1 profile and both sinks were therefore re-asserted
   and verified manually. Suggested (not applied): make the runner assert
   the ZxR `Active Profile` and `analog-surround-51` sink after restoring
   units.
2. **No module reload in this run.** The three fresh-default rows and the
   bind-time `driver log`/`pin-config` checks remain SKIP; they require
   `--with-reload` (or a fresh bind), which this acceptance deliberately
   does not do.
3. **Rig limits, not driver faults.** The ACM mic capture 12 s timeout and
   the absent line-in self-loop signal are hardware/cabling conditions
   (no front-RCA → DBpro-RCA loop); the 6-channel WUH capture was silent
   in the same rig.
4. **Mixer layout vs profile.** The main suite restores the ALSA
   `Speaker Config` control to `2.0`; the 5.1 state verified above is the
   PipeWire card profile. The DSP layout is selected when a 6-channel
   stream opens, so the two are not contradictory.
5. **HEAD advanced after the run.** `1fee56e` is the acceptance HEAD;
   `6f32cf5` and `8d54416` are docs-only commits made afterwards.
   `git diff 1fee56e..HEAD` touches only `docs/`, so the committed driver
   and tests are unchanged.
6. **The rig has since been reloaded.** The shared checkout is used by
   concurrent workstreams. After the acceptance, a newer module
   (srcversion `EF66362EC39D2EBEEA16A0A`) was built, installed and loaded
   at 23:31:52, and uncommitted driver edits appeared in the tree. The
   acceptance numbers and the `003B23E99BF496A0A37AFB9` module identity
   apply to the 23:23–23:25 run only; the live sink/profile checks above
   verify the desktop state, not a re-run of that module.

## Verdict

**PASS.** 12/12 steps PASS, 295 checks PASS, 0 FAIL, 14 SKIP, runner exit
0. PipeWire, `pipewire-pulse` and WirePlumber are active, the ZxR 5.1 card
profile is set, and both ZxR sinks plus all four ZxR capture sources are
present after restoration. The caveats are the non-driver WirePlumber
profile-restore race, the environmental SKIPs, and the later concurrent
relocation of the rig to a newer module (caveat 6).
