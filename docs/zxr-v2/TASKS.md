# ZxR v2 — wave board

Status: `open` / `running` / `done` / `blocked`.
A role stays on the board across waves; it is re-opened when a new gap needs
its expertise.

## Wave 1 — Windows driver analysis

Source tree: `/home/darknik/work/zxr-v2-win/` (see `manifest.sha256`).
Primary: 2020 installer payload, driver 6.0.102.0074
(`release/SBZxRDriverInstaller_x/.../SBZZxRDriver/`). Secondary: 2014 CD
(driver 6.0.102.0032) for deltas only.
Linux tree: `/home/darknik/work/zxr-final` (branch `zxr-v2`).

| # | Role | Mission | Output |
|---|---|---|---|
| 1 | Package cartographer | Inventory installer/CD: files, versions, cabs, INF/SYS/CAT, firmware, hashes | `findings/01-package.md` |
| 2 | INF/registry analyst | Device IDs, services, AddReg defaults, APO/effects, interfaces, power keys | `findings/02-inf-registry.md` |
| 3 | Kernel PE analyst | Static analysis of `.sys`: imports, sections, version, IOCTLs, dispatch, strings | `findings/03-kernel-pe.md` |
| 4 | DSP/firmware analyst | Find and fingerprint firmware/microcode; command and register tables | `findings/04-firmware.md` |
| 5 | Control-panel/APO analyst | User-mode features, defaults, hidden knobs, presets (SBX/EQ/Scout/DBpro/600 Ω) | `findings/05-usermode.md` |
| 6 | GPIO/relay analyst | Pin/GPIO verbs, relay and jack-detect behavior, mute ordering | `findings/06-gpio-relay.md` |
| 7 | Streaming analyst | Rates, formats, Direct mode, speaker config, DDL/DTS, ASIO/buffers | `findings/07-streaming.md` |
| 8 | Linux parity analyst | Gap matrix: Windows evidence vs `creative_zxr_*.c`, SBC, AudioMon | `findings/08-gap-matrix.md` |
| 9 | Verification designer | Automated + hardware test design per gap; suite extensions | `findings/09-test-plan.md` |
| 10 | Install-model analyst | Driver-store/service/firmware-update flow; what Linux install must mirror | `findings/10-install-model.md` |

## Concurrency

- Wave 1 was launched with 10 agents before the limit was set; it runs to
  completion and is not extended.
- From wave 2 on: **maximum 5 agents at a time**. Split the 10 roles into
  two batches (1-5, 6-10) or pick the 5 roles the current gaps need.
- Primary Windows source is the 2020 package (driver 6.0.102.0074); the
  2014 CD is only for deltas.

## Wave log

- 2026-12-05: branch `zxr-v2` created in driver/SBC/AudioMon from `zxr-final`.
- 2026-12-05: acquired the official ZxR install CD (driver 6.0.102.0032) +
  manifest; wave 1 started with 10 parallel analysis agents.
- 2026-12-05: official 2020 installer acquired and unpacked (Inno Setup
  5.5.7, driver 6.0.102.0074); it becomes the primary source. Wave 1 is
  allowed to finish on its own; from wave 2 the cap is 5 concurrent agents.

### Wave 1 sessions

| # | Session | State |
|---|---|---|
| 1 package | ses_db804fa5cffemaHSf5YiXnsJSz | done |
| 2 inf | ses_db804e234ffeA3kZxW6ZJigRlR | done |
| 3 kernel | ses_db804c97bffefmcdBZtIsLp6tT | done |
| 4 firmware | ses_db804ae32ffeS2c9mu63JLu8qF | done |
| 5 usermode | ses_db8048fd6ffekNj7bjzeNF2uu4 | done |
| 6 gpio | ses_db8047587ffeJD0bV8u0GdHSEX | done |
| 7 streaming | ses_db8045bf5ffehHl8gPii0Y01xu | done |
| 8 parity | ses_db8044212ffeT4C4Wft8jJvob2 | done |
| 9 tests | ses_db803aef0ffe097Hpr8vjkrniQ | done |
| 10 install | ses_db802c62dffe7EjZEmDvPBs120 | done |

Wave 2 (fixes) opens when 08-gap-matrix.md has a ranked list; each row gets
an owner, a test, and a commit on `zxr-v2`.

## Wave 2 — fixes (5 agents, isolated worktrees)

| # | Work | Branch / tree | Session | State |
|---|---|---|---|---|
| A | 600 Ω persistence, speaker ordering, surround mute | `v2-output` / `zxr-v2-a` | ses_db7d5f00bffeGHI5a2lOQ7ADyR | merged `c977c30`; test parser follow-up |
| B | pin-config defaults, Direct 192K pin, bass/capture defaults | `v2-codec` / `zxr-v2-b` | ses_db7d5d30affeoS2J6epZ291q1S | merged `84b5c7d` |
| C | PCM-busy gate, fresh defaults, new tests | `v2-tests` / `zxr-v2-c` | ses_db7d5bc7effegxPFisA2V9BOgv | merged `b8c902b` |
| D | install/uninstall automation + docs | `v2-install` / `zxr-v2-d` | ses_db7d5a3a9ffePZEfZcKTcejyem | merged `27cecc3` |
| E | SBC Full-Range, 600 Ω refresh, DBpro labels | SBC `zxr-v2` | ses_db7d58d7cffeQk1ld2KkIaLaIo | done `da11513`, 529 tests |

Merge order after review: B (codec init) -> A (output) -> C (tests) -> D
(install), then E (SBC, separate repo). Run the full hardware suite after
the driver merge; no agent runs hardware tests in parallel.

Merged: B `84b5c7d` (pin config, GPIO4, bass/capture defaults, Port D
flag). Kernel build OK. C `b8c902b` (PCM-busy gate, `--control-only`,
`--release-pipewire`, `--with-reload`, wave-2 contracts); syntax + dry-run
pass. Hardware checks pending until all merges land.

## Wave 1 results

- 02 INF/registry: ZxR registry payload identical 2014↔2020; INF confirms
  GPIO 0-5 map and 220 µs delay. Top gaps: pin-config defaults never
  written (0x0c/0x0e), bass-management `FullRangeSpeaker=0x8` vs Linux
  1/1, capture defaults, GPIO 4 unused. DBpro is bound to MSHDAudio on
  Windows, so it is not a parity target.
- Live check confirms Linux `Full-Range Front/Rear = 1/1`, so A2 is real.
- 01 package: 8 top-level FLS chains, identical 2014↔2020; the 655,436-byte
  primary is SHA `90ba1de2…` (same as the AE-9 image), while the ZxR loads
  `ctefx.bin` `dcf71cab…`. Which chain the ZxR selector loads is still open.
  `.hda` files are PKCS#7 signed containers, not verb tables.
- 03 kernel: `\GPDHDA` IOCTL `0x4000a600` sub 5 is raw HDA verb injection;
  pin-config writer `0x71c-0x71f` confirmed missing in Linux; PMR1
  `0x18b030` and Port D 10 kΩ differ; ctHDb common init table only partly
  mirrored.
- 04 firmware: 11 top-level FLS chains (8 ≥1KB). Windows main image
  `90ba1de2…` vs installed `ctefx.bin` `dcf71cab…`: same layout, 30.4% of
  bytes differ. Linux sends no boot overlay / MASTERCONTROL handshake.
  Selector matrix located; ZxR row still unproven. No default change.
- 07 streaming: INF endpoint formats decoded (48k/2ch/24-in-32, 5.1 48k,
  DirectOut 192k). Direct Mode DSP params 214/215, Stereo Direct mask
  `0x08003003`. DDL/DTS are software encoders fed by a 6-ch What U Hear;
  Linux WUH is 2-ch. ASIO ceiling 96 kHz. Fixed 4K/12K periods are the
  main latency gap; auto speaker-config follow is a deliberate Linux
  divergence, not a bug.
- 06 GPIO: Windows uses two paths (HDA 0x715-0x717 and Creative 0x790-0x792;
  BAR2 0x320 is legitimate). Direct 96↔192 reset/192K-select sequence is
  missing; 600 Ω is forced off on every output change; speaker switch
  ordering is reversed; no jack-detect auto-mute.
- 08 parity: no confirmed P0. Priority P1: DDL/DTS (software encoder),
  6-ch What U Hear, bass default, capture defaults, Direct-exit >96 kHz,
  generic DSP image/overlay, Direct DAC reset.
- 09 tests: 72-test coverage map + 43 new tests + 10 hardware-only.
  PipeWire holds PCM 0, so playback tests need a busy gate/`--release-pipewire`.
  Docs say 43/43 vs suite 72; `zxr-linegain-test.py` is stale; alsa-state
  masks fresh defaults; output switch does `snd_pcm_stop_xrun` although
  docs claim the stream keeps running.
- 05 usermode: SBZ.exe → COM CtHdaMgr → IOCTL 0x77774000; CTAudEp for
  endpoint/master; effects are software APO + DSP. Windows defaults are
  -3.3 dB line-out, +3 dB capture, +30 dB boost; ZxR manual feature set
  captured. Gaps: speaker EQ/sub gain, polarity/centre, Mic EQ, monitor
  level, Full-Range UI, stock profiles, hotkeys, retain-high-gain.
- 10 install: the repo installs only the module/tools; udev, modprobe.d,
  dracut and PipeWire files are manual. `--remove` leaves stale files.
  Firmware: do not alias `ctefx.bin` with the AE-9 image.

## Closed gaps

(none yet)

### Hardware verification log

- 2026-12-06: installed merged driver; fresh bind (udev restore rule aside)
  gives Full-Range 0/0, Capture 93,93, Mic Gain 3, Output Headphones,
  Speaker Config 2.0, no pin-config readback warnings.
- Found: pin configs are overwritten after the DSP firmware load; B is
  re-applying them post-DSP.
- Found: the two new focused tests parsed fake amixer output and fail on
  the real card; A/B are fixing their own scripts.
- Found: udev `90-alsa-restore.rules` restores state on module reload;
  C is neutralising it during the fresh-default reload.
- SBC `zxr-v2` pushed at `da11513`; 529/529 tests.

## Wave 2 results (2026-12-06)

Merged into `zxr-v2`:
`84b5c7d` (codec defaults/pin config), `c977c30` (600 Ω/ordering),
`b8c902b` (tests), `27cecc3` (install), plus follow-ups `b4bf3a4`
(post-DSP pin config), `99cadbf` (real amixer parsers), `e86e373`
(udev restore isolation) and `02bf11d` (PCM state/Direct test fixes).
SBC `da11513` pushed.

Hardware acceptance:
```
tests/zxr-testsuite.sh --release-pipewire --keep
  77 PASS, 0 FAIL, 5 SKIP
tests/zxr-testsuite.sh --release-pipewire --with-reload --strict-parity --keep
  80 PASS, 0 FAIL, 2 SKIP
```
- Pin configs 0x0b–0x13: all 9 match the INF after the post-DSP re-apply.
- Direct 192 kHz: nid 0x06, prepared=converter=0x1831, `r2 0x320 = 0x104`
  (GPIO4 high), aplay rc=0.
- 600 Ω: request survives Speakers→Headphones; off stays off.
- Fresh bind: Full-Range off/off, Capture 93,93, Mic Gain 3, Headphones 2.0.
- udev restore rule restored, no `.saved` leftover.
- Remaining SKIPs: Mic Monitor used (AE-9-only), line-in self-loop (cable).

Final machine state: Headphones, Speaker Config 5.1, full-range off,
capture +3/+30, 6-channel sink, SBC + AudioMon running.

## Wave 3 — remaining P1 gaps (5 agents, isolated)

| # | Work | Branch / tree | Session |
|---|---|---|---|
| W | 6-channel What U Hear feasibility + implementation if real | `v3-wuh` / `zxr-v3-wuh` | ses_db7ab1ab0ffeE3J5eZyo2Uid0l |
| L | flexible PCM periods (low latency / large buffers) | `v3-latency` / `zxr-v3-latency` | ses_db7ab06cdffee37r9L44lsmZi9 |
| S | SBC speaker EQ/sub gain/mic monitor/Mic EQ/polarity | SBC `zxr-v2` | ses_db7aaf577ffepdJcUXsqY5TXp4 |
| M | AudioMon AE-9 leakage and ZxR naming/rates | AudioMon `zxr-v2` | ses_db7aae473ffeYXj6f0fHvWoMhO |
| F | prove the Windows firmware/overlay selector (read-only) | `v3-fw` / `zxr-v3-fw` | ses_db7aacfc6ffeTXGPPtCW31HJiq |

Wave 3 is capped at 5 concurrent. Merge one at a time after review; run the
hardware suite again after the driver merges (W/L) and the SBC/AudioMon
suites after S/M.

## Wave 3 results (2026-12-06)

Merged/committed:
`d6d32bc` + `d57cf77` (5.1 What U Hear, page-bounded periods, BDL 64),
`4967a29` (period range), `1ff46f6` (firmware selector proof).
SBC `e94ec43` (Voice Clarity levels + stock profiles), AudioMon `30e883b`
(AE-9 leakage removed); both pushed.

Hardware:
```
tests/zxr-testsuite.sh --release-pipewire --with-reload --strict-parity
  79 PASS, 0 FAIL, 3 SKIP
tests/zxr-v3-latency.sh   41 PASS, 0 FAIL
tests/zxr-v3-wuh.sh       PASS (2/6 ch, 4 ch rejected)
SBC 542 tests, AudioMon 141 tests
```
- Default aplay/arecord now work for stereo and 5.1 (periods 256 B..4 KiB,
  2..32 periods, 128 KiB ring, BDL 64).
- 6-channel WUH proof with Speakers/5.1 and six tones: captured FL 300,
  FR 500, FC 700, LFE 50, RL 900, RR 1100 Hz — discrete, Windows order.
- Firmware selector: Windows ZxR loads row 0 `90ba1de2` + row 1 432-byte
  overlay `ecc0740b`; Linux loads `ctefx.bin` `dcf71cab` (30.4% bytes
  differ). Not changed; opt-in plan in `findings/11-firmware-selector.md`.
- Remaining SKIPs: Mic Monitor used (AE-9-only), line-in self-loop (cable).
- Final state: Headphones, 5.1, 6-channel sink, SBC + AudioMon running.

## Wave 4 — Windows parity endgame (5 agents, isolated)

| # | Work | Branch / tree | Session |
|---|---|---|---|
| F | opt-in Windows firmware/overlay loader + extractor + rollback | `v4-fw` / `zxr-v4-fw` | ses_db74b67afffevPRqjfiTYlbyxK |
| D | 6ch WUH -> AC-3/DTS S/PDIF bridge (user space) | `v4-ddl` / `zxr-v4-ddl` | ses_db74b5026ffefTpx3Sl2Qf0cGU |
| J | jack detect / HeadphoneAlwaysDual per Windows evidence | `v4-jack` / `zxr-v4-jack` | ses_db74b3d58ffeTawi8fO36T68I4 |
| X | Direct exit >96 kHz renegotiation | `v4-direct` / `zxr-v4-direct` | ses_db74b29b5ffelWVF7wWnLh23Vp |
| C | sub gain, monitor level, speaker EQ, Mic EQ, PMR1 | `v4-controls` / `zxr-v4-controls` | ses_db74b1666ffeie1F1dUteNtbJF |

Default firmware and all wave-3 behavior stay unchanged; each change is
opt-in or evidence-backed, merged one at a time, then the strict hardware
suite runs again.

## Wave 4 results (2026-12-06)

Merged:
`2acc1de` (opt-in Windows firmware), `f2e7965` (Direct-exit renegotiation),
`f80137f` (read-only Headphone Jack), `dd8a7dc` (sub boost, monitor level,
speaker EQ), `802e225` (6ch WUH AC-3/DTS bridge), `41a4438` (quarantine only
the stale Direct runtime; fix the controls test).

Hardware/offline:
```
strict suite (with-reload)   79 PASS, 0 FAIL, 3 SKIP
Direct-exit test             25 PASS, 0 FAIL, 2 SKIP
Jack test                    11 PASS, 0 FAIL, 1 SKIP
Controls test                14 PASS, 0 FAIL
DDL offline encode           22 PASS, 0 FAIL
```
- Windows firmware opt-in: handshake `0x0c 3→4→5`, `0x0b=1`, overlay
  channel 0, `0x40004=1`, but 1 kHz playback produced silence on WUH
  (RMS 0 vs 167833105 with `ctefx.bin`). Default stays 0; needs a Windows
  DSP command trace.
- Direct exit with a 192 kHz stream: switch succeeds, stale runtime is
  quarantined, app reopens at 96 kHz; fresh 192 kHz streams still work.
- Jack: Windows default does not auto-mute/auto-switch; read-only
  `Headphone Jack` added, routing untouched.
- New controls: Mic Monitor Playback Volume, Bass Redirect Sub Boost
  Switch, Speaker EQ Switch. Mic EQ/PMR1/polarity remain unproven.
- DDL bridge: AC-3/DTS IEC 61937 from 6ch What U Hear, offline verified;
  live receiver indication not measured.

## Wave 5 — UI, install, acceptance, DSP map (5 agents)

| # | Work | Branch / tree | Session |
|---|---|---|---|
| S | SBC: monitor volume, sub boost, Speaker EQ, jack, DDL toggle | SBC `zxr-v2` | ses_db71b423effe3EtpEI2h5ysQs8 |
| M | AudioMon: 6ch WUH, jack, new controls | AudioMon `zxr-v2` | ses_db71b2eccffewFYLYdsz4SYhSq |
| I | install/remove the DDL bridge | `v5-install` / `zxr-v5-install` | ses_db71b1afdffeBM6cs4T3Nx7TN7 |
| T | one acceptance runner for wave-3/4 tests | `v5-tests` / `zxr-v5-tests` | ses_db71b084bffeP3Br4uS9Tx9NX5 |
| D | Windows DSP command map (read-only) | `v5-dsp` / `zxr-v5-dsp` | ses_db71af25bffel1rvrPe38A73dO |

Wave 5 is capped at 5. Merge after review; UI changes add tests, the DSP
map is analysis only.

### Wave 5 interim

- `v5-install` merged: the DDL bridge is installed as `/usr/local/bin/zxr-ddl-bridge`,
  `--check` verifies script/encoders/PCM 5, `--remove` deletes only our copy,
  and an opt-in user unit ships as a template. `bash -n` + dry-run + check pass.
- DDL live run (PipeWire stopped, Speakers/5.1): AC-3 640k bridge opened
  `hw:ZxR,2` 6ch and `hw:ZxR,5`, both showed RUNNING while a 6ch tone file
  played on PCM 0, then `--stop` cleaned up. Receiver indicator not observed.

- `v5-tests` merged: `tests/zxr-acceptance.sh` runs syntax, DDL offline,
  codec, WUH, latency, jack, controls, Direct-exit and the main suite with
  PASS/FAIL/SKIP per step, `--read-only` / `--with-hardware` /
  `--release-pipewire` / `--keep`, and restores PipeWire + the udev rule.
  Read-only run: 7 PASS / 0 FAIL / 3 SKIP, 74 checks PASS.

## Wave 5 results (2026-12-06)

Merged/pushed:
SBC `b840e43` (568 tests: monitor volume, sub boost, Speaker EQ, jack,
DDL toggle), AudioMon `382ecb8` (147 tests: 6ch WUH, jack, new controls),
`41524a4` (DDL bridge install/remove/check + user-unit template),
`a9d39dc` (acceptance runner), `97b6d5c` (Windows DSP command map).

Evidence:
```
tests/zxr-acceptance.sh --with-hardware --release-pipewire
  Steps 10 PASS / 0 FAIL, Checks 217 PASS / 0 FAIL / 14 SKIP
tests/zxr-testsuite.sh --release-pipewire --with-reload --strict-parity
  79 PASS, 0 FAIL, 3 SKIP
DDL live: pcm2c RUNNING -> pcm5p RUNNING (AC-3 640k), clean stop
zxr-ddl-bridge installed at /usr/local/bin (check OK)
```
DSP command map (13-dsp-command-map.md) recovered: Mic EQ enable/8 bands/
frequency/width (`0x95/0x13..2b`), 6-channel polarity (`0x96/0x29..2e`),
CenterEQ (`0x96/0x20`), sub gain (`0x96/0x1e`), speaker EQ enable-only
(`0x96/0x1f`, no curve payload), PMR1 bit 3/4 decode (PDSNS=1 -> bit 4 only).
These make the next driver controls evidence-backed.

## Wave 6 — commands from the DSP map (5 agents)

| # | Work | Branch / tree | Session |
|---|---|---|---|
| Q | Mic EQ (enable, 8 bands, freq/width) | `v6-miceq` / `zxr-v6-miceq` | ses_db703e17cffe31qDtwCOd1jO7J |
| P | polarity, CenterEQ, PMR1 bit 4 | `v6-pol` / `zxr-v6-pol` | ses_db703cd97ffequp2AXeuu5VdGo |
| U | SBC Mic EQ / polarity / centre UI | SBC `zxr-v2` | ses_db703bbecffe7yg57jld2LTdii |
| T | acceptance runner wave-6 steps | `v6-tests` / `zxr-v6-tests` | ses_db703ab5affeprfA7Qh8xtL9Ze |
| F | Windows firmware routing ABI (read-only) | `v6-fwabi` / `zxr-v6-fwabi` | ses_db7039674ffezLE7a7nQfVBSL5 |

Baseline before wave 6: acceptance 217 PASS / 0 FAIL / 14 SKIP, strict suite
79 PASS / 0 FAIL / 3 SKIP, SBC 568, AudioMon 147.

## Wave 6 results (2026-12-06)

Merged/pushed:
`42ebace` (Mic EQ), `89b24e1` (polarity + PMR1), `8de2193` (acceptance
steps), SBC `37312e0` (Mic EQ/polarity UI, 579 tests), `12a3b33`
(Windows firmware routing ABI).

Evidence:
```
tests/zxr-acceptance.sh --with-hardware --release-pipewire
  Steps 12 PASS / 0 FAIL, Checks 284 PASS / 0 FAIL / 14 SKIP
  Mic EQ 38/38, polarity 27/27
tests/zxr-testsuite.sh --with-reload --strict-parity
  79 PASS, 0 FAIL, 3 SKIP
PMR1: ZxR: PMR1 0x18b030 0x30 -> 0x30 (PDSNS); bit 4 already set
```
Controls live: 9 Mic EQ + 6 polarity. CenterEQ, Mic EQ frequency/width,
and the polarity payload still need one Windows SCP trace (documented).
Firmware ABI report: explicit ZxR route matches Linux; the remaining
differences are `0x18b008` bit-3 hold release, missing `0x96/0x3c = 0` and
`0x31/0 = 0x40000000`, and a possible stuck `0x96/0x3a`.

## Wave 7 — firmware ABI, profiles, final matrix (3 agents)

| # | Work | Branch / tree | Session |
|---|---|---|---|
| F | `0x18b008` hold, `0x96/0x3c`, `0x31/0`, forced unmute under `zxr_winfw=1` | `v7-fwabi` / `zxr-v7-fwabi` | ses_db6eba9feffeG10z1fL18Sz8AJ |
| S | SBC profiles snapshot Mic EQ + polarity | SBC `zxr-v2` | ses_db6eb97c2ffeBU0ij9Hhu1JJZY |
| M | final parity matrix / definition of done | `v7-matrix` / `zxr-v7-matrix` | ses_db6eb8483ffeEu1jXxpz0e8VCG |

The default firmware and existing behavior stay unchanged; F is an opt-in
experiment with a live A/B and rollback.

## Wave 7 results (2026-12-06)

- `53d2aed` (Windows firmware ABI opt-in) merged. Live A/B: handshake and
  the three ABI steps run, but the Windows image still gives WUH RMS 0
  (default `ctefx.bin` 161826489. Confirms the remaining gap is the
  image/router boot state; a Windows trace is required. Default unchanged.
- SBC `f5c445f` (profiles save/apply Mic EQ + polarity; 586 tests), pushed.
- `70a440b` final parity matrix: 18 closed, 9 open mandated, 7 residual.

## Wave 8 — feasible residuals (2 agents)

| # | Work | Branch / tree | Session |
|---|---|---|---|
| M | Master Playback Switch (P2-15) | `v8-master` / `zxr-v8-master` | ses_db6e16e6bffeDGsPCszGjeIWl4 |
| D | DBpro capture rates 44.1/88.2/96 (O8) | `v8-dbpro` / `zxr-v8-dbpro` | ses_db6e15be0ffes6y8YEeddKGm4n |

The Windows-firmware ABI gap (O1) remains blocked on a Windows boot/SCP
trace; CenterEQ, Mic EQ frequency/width and the polarity payload likewise.
Licensed DDL/DTS and ASIO/ALchemy/EAX stay explicit exclusions.

- R2 (6ch 88.2/96 kHz) closed by hardware: raw 6-channel playback ran at
  both rates and hw_params reported 6 channels at 88200/96000.

## Wave 8 results (2026-12-06)

- `d3d611c` Master Playback Switch merged; mute uses `AC_AMP_MUTE` on
  DACs 0x02/0x03/0x04, volume unchanged, re-applied on output/resume.
  `tests/zxr-v8-master.sh`: 18/18.
- `b0b352a` DBpro rates: PCM 3/6 advertise `[44100 96000]`, ADC 0x08/0x09
  capability read, captures at 44.1/48/88.2/96 complete. A matching
  TOSLINK/RCA source is still needed for lock/pitch (O8 code done,
  hardware-source verification pending). Test 14/0/4.
- R2 closed: 6ch playback ran at 88200/96000 with `channels: 6` in
  hw_params.

## Wave 9 — final UI (2 agents)

| # | Work | Tree | Session |
|---|---|---|---|
| S | SBC Master mute toggle | SBC `zxr-v2` | ses_db6d2c14effeWq8hnOhqnLiWVj |
| M | AudioMon muted indicator | AudioMon `zxr-v2` | ses_db6d2b224ffeSHM926e62XoJOR |

## Wave 9 results and final gates (2026-12-06)

- SBC `dffd6ea` Master mute toggle (593 tests), AudioMon `1d47bd5` muted
  indicator (149 tests); both pushed.
- Master Playback Switch: 18/18; DBpro rates: 14/0/4 (source lock pending);
  6ch 88.2/96k: closed.
- `tests/zxr-acceptance.sh --with-hardware --release-pipewire`:
  Steps 12 PASS, Checks **287 PASS / 0 FAIL / 14 SKIP**.
- `tests/zxr-testsuite.sh --with-reload --strict-parity`:
  **79 PASS / 0 FAIL / 3 SKIP**.
- Final parity buckets: **19 closed / 9 mandated / 6 residual**.
  Remaining items need a Windows SCP/boot trace, a licensed encoder, a
  receiver, or a matching DBpro source; no known default-path audio loss.
