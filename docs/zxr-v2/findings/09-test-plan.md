# 09 — Verification design: automated + hardware test plan

Agent 9, wave 1. Branch `zxr-v2`, read-only on the system.
Scope: turn the Windows-parity behaviour evidence into an executable test
plan and a non-breaking extension of `tests/zxr-testsuite.sh`.

> Status: `08-gap-matrix.md` did not exist when this plan was started; it
> landed while the file was being written. §4.1 below cross-references
> every provisional `G-nn` to the matrix's `P1-nn`/`P2-nn`, and lists the
> matrix gaps that needed an extra test. If 08 changes, only §4.1, §5 and
> the “Closed by” column need re-keying; the test bodies are keyed to
> behaviour, not to gap numbers.

---

## 0. Method, limits, disclosures

Evidence used, in priority order:

| Source | Used for |
|---|---|
| `creative_zxr_*.c`, `creative_ae9.h` (this tree, 0.14.0-zxr) | actual control names/ranges/defaults, EBUSY paths, ordering, resume |
| `ctHda.inf` 2020 (`release/SBZxRDriverInstaller_x/.../Driver/ctHda.inf`) | Windows defaults (`11020033` block lines 926–957) |
| `ctHda.inf` 2014 CD (`zxr-v2-win/cd/.../Driver/ctHda.inf`) | pin config, `CalibDelay`, `VolumeSettings` (lines 733–750, 926–957) |
| `Interop.CtSndCr.dll` symbol names (2014 CD control panel) | Windows feature surface (`eParam*`) |
| `Sound Blaster Z-Series Control Panel/Profile/*.xml` | Windows effect-profile value model |
| `docs/ZXR.md` | documented Linux behaviour and previously measured results |
| `findings/02`, `findings/03` | gap candidates A1–A4, pin-config writer, GPIO snapshot/restore |
| `findings/06` | Windows relay/mute ordering, `HeadphoneAlwaysDual`, Direct is Speakers-only, jack sense |
| `findings/08` | authoritative gap IDs (`P1-nn`/`P2-nn`) used in §4.1 |

I did **not** run `tests/zxr-testsuite.sh` (it plays audio and writes the
mixer). The 72-test / 71 PASS / 1 SKIP baseline is taken from the mission
brief. I did run the two application suites once (521 tests total, temp
dirs only) to pin their gate commands; see §8.

Disclosures:

- Two **refused** mixer writes were attempted while checking how `amixer`
  reports errors (`Direct Output 7`, `Speaker Config 9`). Both were
  rejected/clamped by ALSA; the three affected controls were read back and
  were unchanged. No accepted mixer write, no audio playback, no module
  load/unload, no repo change.
- One `aplay --dump-hw-params` open was attempted on `hw:ZxR,0`; it failed
  with EBUSY before preparing any stream (no audio).
- The live state changed *during* this analysis: `Speaker Config` went
  `4 (5.1)` → `1 (2.1)` with no write from me. This is the driver's
  speaker-follow work reacting to PipeWire's running 2-channel PCM 0
  stream (§3.2). It is the strongest single piece of evidence for T-C3.

---

## 1. Live environment snapshot (read-only, 2026-12-05 23:20–23:25 EET)

| Item | Value | Consequence for tests |
|---|---|---|
| `/proc/asound/cards` | `2 [ZxR]`, `3 [AE9]` | suite must keep addressing only `ZxR` (already does) |
| driver | `snd-hda-codec-creative-ae9`, version `0.14.0-zxr` | as expected |
| PCMs | `0p 0c 1p 2c 3c 4p 5p 6c` | all eight present; DBpro was seen at probe |
| mixer elements | 67 total = 63 `MIXER` + 3 `PCM` + 1 `CARD` (`amixer contents`) | exact-inventory test target |
| simple controls | 54 (`amixer scontrols`) | `Capture Volume`+`Capture Switch` merge to `Capture`; `Mic Gain Capture Volume` → `Mic Gain`; `* Volume` suffixes stripped |
| `Master Playback Volume` | index 67 = −23 dB | not the fresh default (54) — `alsa-state` restored a saved state |
| `Speaker Config` | was 5.1, then 2.1 at 23:24 | PCM 0 stereo stream → follow |
| `SBX Switch` | on (fresh default off) | `alsa-state` restore; never assume defaults |
| sub-effect switches | Surround on / 67, Crystalizer on / 65, SVM on / 74 / Normal, Dialog+ off / 50, Bass off / 50 / 80 Hz | these *are* the source defaults except Bass volume (source 10) |
| `Output Select` / `Direct Output` | Headphones / Speakers | `Direct Output` reads Speakers before any Direct entry (zero-init artifact; see T-B1) |
| `ACM 600 Ohm Gain` | off | relay low |
| InFX | master on, NR on/10, AEC on, Focus off/20, Morph off/Neutral | `alsa-state` restore (fresh: master off) |
| PipeWire | 1.6.12 + WirePlumber active | see below |
| ZxR card node | `alsa_card.pci-0000_2c_00.0` (PCI `2c:00.0`) | detect by `alsa.id==ZxR`, never hard-code PCI |
| ZxR nodes | sinks `analog-stereo`, `optical_out`; sources `analog-stereo`, `line_in` (dev6), `what_u_hear` (dev2), `optical_in` (dev3); **no direct sink** | T-E1 read-only contract |
| profiles | `off`, `output:analog-stereo`, `output:analog-stereo+input:analog-stereo` (2 sinks/4 sources), `basic:output:analog-stereo+input:analog-stereo` (mic only, 1/1), `output:analog-surround-51`, `output:analog-surround-51+input:analog-stereo` (2/4), `basic:…surround-51…` (1/1), `input:analog-stereo`, `pro-audio` | T-E1/T-E2 |
| **PCM 0 playback is held by PipeWire** | `pcm0p/sub0/status` = `state: RUNNING`, `owner_pid 2103` (pipewire), `2ch S32_LE 48 kHz, period 1024, buffer 16384`; `aplay -D hw:ZxR,0 --dump-hw-params` → **EBUSY** | the default suite is **not** currently runnable without a release step; §7.3 |
| PCM 0 capture held by PipeWire | `fuser /dev/snd/pcmC2D0c` → pipewire | capture tests SKIP or release |
| debugfs | `/sys/kernel/debug/0000:2c:00.0/{state,cmd,playback_stream_format}` exists, `state` 0400 / `cmd` 0600 | root-only pin/format assertions |
| `dmesg` | `kernel.dmesg_restrict=1` → denied | use `journalctl -k` (readable) |
| locale | el_GR; some tools print localized strerror (`aplay` Greek, `amixer` English) | **never parse error strings**; use exit code + state readback |
| `alsactl` | `alsa-state.service` active, `/var/lib/alsa/asound.state` has 4 ZxR lines, saved 22:34 | restores mixer at boot; must be stopped for a true fresh-boot default test |

---

## 2. What the suite covers today (72 tests)

Counts are static (one `record` per normal path). Sections from
`tests/zxr-testsuite.sh`.

| Section (function, lines) | Tests | What is actually asserted | Weaknesses |
|---|---:|---|---|
| Preflight (`preflight`, 385–502) | 11 | card id/driver/module, AE-9 isolation, tools, mixer access, PCM 0/1/2 + 4 + 6 exist | no PCM **direction/name** check; no busy gate; no PipeWire probe |
| WAVs (`generate_wavs`, 509–610) | 1 | 10 stereo WAVs, 5 rates × 2 formats | no 6-channel, no long file, no loop-level file |
| dev0 (`playback_dev0_tests`, 678–686) | 10 | rc=0 and >1500 ms | no 6ch, no 88.2k |
| dev1 Direct (`playback_dev1_tests`, 688–754) | 10 | select Direct, 8 plays, restore | 88.2k missing; the v4 exit case is in `tests/zxr-v4-direct-exit.sh` |
| Direct clock (`direct_clock_switch_test`, 796–844) | 5 | 96→192→96 each ~2 s | no 96k “switch while open”, no direct-output change |
| Mixer (`mixer_tests`, 1238–1271) | 30 | read all simple controls; 39-name presence; SBX/EQ/Output/Speaker Config cycles; 6 level + 6 distance sweeps (3 values); redirect/xover/full-range; line-in mute; Scout; Mic Monitor; ACM 600; restore-all | ranges/TLV not checked; FX sub-effects never cycled; InFX never cycled; capture controls never cycled; EQ has no per-band sweep and no Custom detection; no EBUSY cases; no live-stream cases; no defaults; expected list is a subset (39 short names) |
| Capture (`capture_tests`, 1311–1316) | 2 | dev0 S16, dev2 S32 start and run 1 s | no formats/rates, no concurrency, no reopen, no 16 kHz |
| Line-in (`line_in_loop_test`, 1407–1570) | 1 | tone drop ≥20 dB on mute, return ≤6 dB | needs cable; no level tracking; no Direct-to-RCA path |
| Optical (`optical_test`, 1575–1615) | 1 | PCM4 plays 48k S16 | no IEC958 nonaudio check, no PCM3 loop |
| Safety (`ensure_master_safe`, 1620–1641) | 1 | Master ≤30 % | fine |

Controls asserted: presence of 39 short names; transitions on Output Select,
Speaker Config, 6 levels, 6 distances, crossover, 5 switches, EQ presets,
ACM 600. **Only manually tested today:** per-jack 5.1 routing, distance
delay, bass redirect/crossover magnitudes, full-range effect, Direct
routing to ACM/RCA, 600 Ω load, Mic Monitor audibility, DBpro absent/
hotplug, suspend/resume, optical receiver, external line-in source.
`tests/zxr-spk-hwtest.md`, `zxr-51ch-test.py`, `zxr-loopback.py`,
`zxr-dbpro-test.sh`, `zxr-micmon-test.sh` are the existing manual harnesses.

---

## 3. Windows behaviour checklist (parity, not control existence)

Legend: **C** = confirmed from a file line/symbol; **D** = documented by
`docs/ZXR.md`; **?** = inferred from a name only, needs the 07/08 wave to
confirm. “Linux” = this driver, 0.14.0-zxr.

### 3.1 Defaults (fresh probe / fresh Windows install)

| Behaviour | Windows evidence | Linux source default | Parity |
|---|---|---|---|
| Output routing | Windows Speaker endpoint is the default, most likely Speakers 5.1 (08 P1-09, `EPConfig`, speaker topo) **?**; `Output Select` is a Linux invention | Headphones (`zxr_output` zero, `creative_ae9.h:88`, `core.c:1675`) | **?** probe (A7) |
| HP stays usable with Speakers selected | `HeadphoneAlwaysDual=1` (`INF2020:753`, [C] read by `ctHda.sys`, semantics [?]) | exclusive: `zxr_apply_output` mutes all pins, enables one (`core.c:840–873`) | **?** probe (G-15) |
| Bass management | `FullRangeSpeaker=0x8` → only LFE declared full-range (`INF2020:973`) → fronts redirected | `full_range[0]=1; full_range[1]=1` (`outfx.c:201–202`) | **differs** (02-A2, G-02) |
| Mic boost | `Mic1Topo_Boost=0x001e0000` = +30 dB (`INF2020:945`) | `zxr_mic_boost = 1` = +10 dB (`core.c:1615`), 10 dB steps (`ae9_core.c:4081`) | **differs** (02-A3) |
| Mic capture volume | `Mic1Topo_Volume=0x00030000` = +3 dB (`INF2020:949`) | `ZXR_CAPTURE_MAX` 99 = +9 dB (`core.c:1613–1614`) | **differs** (02-A3) |
| Line-in | unmuted, ≈0 dB (`LineIn1Topo_Mute=0`, `Volume=0xfffffc00`) | unmuted, no gain (`core.c:1617`, mute-only) | matches (gain proven inert) |
| Speaker config | last saved (`LastSpeakerConfig`, `RestoreSpeakerConfig` in `SBZ.exe`) | 2.0 (`outfx.c:203`); `alsa-state`/SBC may restore | **differs** across reload (G-02) |
| 600 Ω load preference | `RetainHeadphoneLoadSetting` + `ckboxRetainHpHighGain` (control panel symbols [C]); default unknown [?] | forced low on every output change, suspend, unload (`seq.c:1107,1129,1160`; `core.c:1762`) | **differs** if Windows retains (G-14) |
| Volume/effects | registry/XML persisted (10 §“Settings are registry/XML-persisted”) | driver defaults + `alsa-state`/SBC | mechanism differs, no test gap |
| 5.1 rate cap | `MultichannelBasicRatesOnly=2` (`INF2020:930`), endpoint 6ch/48k (`:971`) | 6ch up to 96k (`pcm.c:125–153`) | **?** (G-07) |
| Pin config defaults | verbs `0x71C–0x71F` written by `ctHda!0x80dc` ([C], 03 §5.3) | never written (03 gap 1 / 02-A1) | **differs** (G-12) |
| Calibration delay | `CSubLR`/`RearLR=0xDC` 220 µs, no `FrontLR` (`INF2020:935–936`) | 220 µs base on center/sub/rear, 0 front (`outfx.c:47`) | matches (positive) |

### 3.2 Ordering and transitions

| Behaviour | Evidence | Linux implementation |
|---|---|---|
| Output change mutes first, applies route, unmutes last | Windows pin mute before route **?** (GPIO map 02 §3.2) | `zxr_apply_output`: mute pins → DSP mute `0x96/0x3a` → route → `setup_*` → DSP unmute last (`core.c:840–873`, `seq.c:1094–1194`) |
| Headphones/Speakers/Direct share one DAC+DMA | Windows: Speaker vs DirectOut endpoints, no second direct PCM | `zxr_pcm.c:249–259` one `playback_substream`; Direct = converter `0x06` on PCM0 |
| Direct is a **mode**, follows prior output | `SBZ.exe` `DirectMode`/`StereoDirectMode` + remembered output | `zxr_direct_hp` set at transition (`core.c:961–968`) |
| `Direct Output` changes only the analog pin | Windows DirectOut is Speakers-only (`06` P7); HP option is a **Linux extension** | `direct_output_put` mutes both pins, re-selects one, **does not** stop DMA (`core.c:1028–1082`) |
| Entering/leaving Direct from the *same* output must not re-drive relay/DAC2PORT/600 Ω | — | `same_relay` guards (`seq.c:1100,1192`), `zxr_apply_output` skips GPIO (`core.c:846–866`) |
| Speaker tuning only on Speakers, stored elsewhere | Windows APO is on Speaker/LineOut only (02 §7.2) | `zxr_speaker_put_locked` stores; sends only Speakers (`outfx.c:621–669`) |
| Speaker Config follows the stream | Windows APO/bass management reconfigures on format change [?] | 1.5 s debounce in `pcm.c:722–730`, `outfx.c:519–556` |

### 3.3 Idempotence

| Behaviour | Linux evidence | Test |
|---|---|---|
| Same `Output Select` while valid is a no-op (no relay, no XRUN) | `core.c:917` | T-B5 |
| Same `Direct Output` is a no-op | `core.c:1048–1049` | T-B1 |
| Same `Speaker Config` with clean state is a no-op | `outfx.c:705–707` | T-A4 |
| Same switch/level/preset is a no-op | `outfx.c:642–643,755–762`; `infx.c:269` | T-A4/A5 |
| Same `ACM 600 Ohm Gain` low re-opens the pin but does not toggle the relay | `core.c:1219–1225` | T-B1 |

### 3.4 Persistence and state

| Event | Windows | Linux |
|---|---|---|
| Output switch | remembered per endpoint | in `chip->zxr_output`; Direct remembers origin |
| Profile switch (ACP) | n/a | `creative-zxr-output` path deliberately omits `Output Select`; generic path would rewrite it (docs/ZXR.md 710–723) |
| Suspend/resume | outputs and settings restored (registry) | settings kept in RAM; output re-applied (`core.c:1673–1678`); 600 Ω forced low (`core.c:1762`); monitor re-synced (`core.c:1712`) |
| Module reload | registry keeps everything | full reset to source defaults; `alsa-state` may then replay an old snapshot |
| DBpro absent at probe | endpoint absent | PCM 3/6 not registered (`pcm.c:866–894`; docs/ZXR.md:553–566); needs reload when plugged later |
| DBpro asleep at probe | woken on demand | `-ENODEV` from prepare if gone; wake counters in `state` |

### 3.5 Errors and boundaries

| Case | Expected | Linux evidence |
|---|---|---|
| `Direct Output` outside Direct | EBUSY, value unchanged | `core.c:1044–1047` |
| `ACM 600 Ohm Gain on` outside Headphones | EBUSY | `core.c:1210–1212` |
| `ACM 600 Ohm Gain off` outside Headphones when invalid/high | EIO | `core.c:1213–1214` |
| Leaving Direct with a >96 kHz stream open (v4) | stops it (XRUN), completes the switch, app reopens at 96 kHz | `core.c` `zxr_output_put`; `tests/zxr-v4-direct-exit.sh` |
| Leaving Direct at ≤96 kHz | succeeds, stream XRUN | `core.c` `zxr_output_put` |
| Speaker tuning while `output_valid=false` | EIO | `outfx.c:694–697` |
| All mixer writes while suspended/!dsp_done | EBUSY | `zxr_mixer_ready`, `core.c:286–293` |
| 6ch on Direct | EINVAL at prepare | `pcm.c:629–632`, `:507` |
| PCM 0/1 second open, PCM 4/5 second open | EBUSY | `pcm.c:241–258` |
| WUH not 48k/S32, mic 192k | EINVAL | `pcm.c:207–216` |
| Period not a multiple of 4096 B / frame | EINVAL | `pcm.c:638–647` |
| Control value out of range | EINVAL, unchanged | `core.c:305,909,1203,1303,1396`, `outfx.c:687`, `infx.c:261` |
| `amixer` cannot prove EINVAL: it clamps some enum writes (observed) | test via state + rc only | §0 |

### 3.6 Windows feature surface relevant to ZxR (from `eParam*` names)

Supported on ZxR and already modelled: SBX master + Surround/Crystalizer/
Dialog+/SmartVolume(+mode), BassManagement(enable, crossover), GraphicEQ
(10 bands + preamp + preset), Scout, Crystalizer, DirectMonitor
(mic/line-in sources, levels), SpeakerCalibrator (per-speaker level,
delay, invert, mute, master), HeadphoneLoadSelect, SPDIF out source
select [?], SPDIF in bit-matched record [?].

Not modelled on Linux today (candidate gaps, 07/05 must confirm they are
not UI-only for other boards): per-speaker **invert**, subwoofer boost
(`0x1e`, deliberately not sent), speaker *size* per pair (only Full-Range
switches), SPDIF out source select, direct-monitor input select/levels
(Linux Mic Monitor is on/off only), `RetainHeadphoneLoadSetting`,
`HeadphoneJack_MuteSpeaker`/`OptimizeHP` (jack-detect policy).

---

## 4. Provisional gap list (for 08 to re-key)

| ID | Gap | Evidence | Closed by |
|---|---|---|---|
| G-01 | Control surface not contracted: 63 elements, ranges/TLV, enum items never asserted as a set; InFX/FX/capture controls not exercised | §2, §6.1 | T-A1…A6 |
| G-02 | Fresh defaults differ from Windows (bass management, mic boost/+30, capture +3) and Windows retains speaker config across reload | 02 §8 A2/A3; `outfx.c:201`, `core.c:1613–1615` | T-G2, T-A7 |
| G-03 | `Output Select` HP↔Speakers stops the running PCM (XRUN) although `docs/ZXR.md:152` says the stream keeps running | `core.c:949–960` → `pcm.c:315–343` (`snd_pcm_stop_xrun`) | T-B2 |
| G-04 | Direct-exit >96 kHz renegotiation untested after the v4 fix | `core.c` `zxr_output_put` | `tests/zxr-v4-direct-exit.sh` |
| G-05 | `Direct Output` guard/no-op/route untested (**Linux extension**, Windows Direct is Speakers-only) | `core.c:1017–1082`; 06 P7 | T-B1, T-B3, T-B6 |
| G-06 | Speaker Config follow (2↔6 ch, 4.0 stays) untested; observed live flip 5.1→2.1 | `outfx.c:519–556`; live 23:24 | T-C3, T-B9 |
| G-07 | 6ch rates >48 kHz vs Windows `MultichannelBasicRatesOnly=2`; 6ch playback missing entirely from suite; Direct 88.2k untested | `pcm.c:125–153`; INF2020:930 | T-C1, T-C2 |
| G-08 | Idempotent writes untested (same output/config/switch must not XRUN or re-drive relay) | `core.c:917,1048`; `outfx.c:642,705` | T-B5, T-A4 |
| G-09 | Concurrency/exclusive-DMA EBUSY untested (0↔1, 4↔5, 4 captures) | `pcm.c:241–258` | T-C4, T-D1, T-D2, T-D5 |
| G-10 | Suspend/resume not tested (settings, routing, monitor, DBpro counters) | `core.c:1729–1785`; docs/ZXR.md:80 | T-G1 |
| G-11 | DBpro absent-at-probe / hotplug not tested | docs/ZXR.md:553–566 | T-H7 (hw) |
| G-12 | Pin-config defaults (`0x71C–0x71F`) never written; jack topology wrong | 02-A1, 03 §5.3 | T-G3 (root), T-H5 |
| G-13 | PipeWire profile set has no direct sink and must not move `Output Select`; no automated gate | docs/ZXR.md:710–741 | T-E1, T-E2 |
| G-14 | 600 Ω never retained across output change/suspend/reload; Windows has `RetainHeadphoneLoadSetting`/`HeadphoneAlwaysDual` | control-panel symbols; `seq.c:1107,1129`; `core.c:1762` | T-B7, T-G1 (probe) |
| G-15 | Mic Monitor state across Direct/output switch untested | `core.c:1108–1160`, `core.c:997–999` | T-B8 |
| G-16 | Docs/changelog stale: “43/43” vs 72 tests; “stream keeps running” contradicted by code | `docs/ZXR.md:113–115,795`, `CHANGELOG.md:120` | fix-wave doc task |
| G-17 | `tests/zxr-linegain-test.py` is stale: it requires the removed `Line In Capture Volume` and exits 2 | `grep -n "Line In Capture Volume" tests/zxr-linegain-test.py:47,530` | delete/retire in fix wave |
| G-18 | PCM4/PCM5 IEC958 non-audio contract untested | `pcm.c:694–701`; docs/ZXR.md:505–516 | T-C6 |
| G-19 | Per-jack 5.1/distances/crossover not automated | docs/ZXR.md:76–79, 344–363 | T-D7, T-H1…H3 |
| G-20 | Suite not robust to a live desktop: PipeWire holds `pcm0p`/`pcm0c`, so playback tests FAIL today | §1 live snapshot | §7.3 gate |

### 4.1 Cross-reference to `08-gap-matrix.md`

| Provisional | 08 ID(s) | Note |
|---|---|---|
| G-01 control-surface contract | (hygiene; guards P1-12, P2-15, P2-17) | 08 §8.1 classifies 09 as test hygiene; the inventory test is the guard that no fix wave leaks/removes a control |
| G-02 fresh defaults | **P1-03**, **P1-05**, **P1-09** (verify) | one reload test covers all three; P1-09 must stay a probe until 05/07 confirm Windows default |
| G-03 output-switch stream continuity | **not in 08** | new candidate for 08 §8.3: Windows endpoint restart vs Linux `snd_pcm_stop_xrun`; T-B2 strict mode is the evidence |
| G-04 Direct-exit renegotiation (v4) | **P1-06** (fixed) | `tests/zxr-v4-direct-exit.sh` |
| G-05 Direct Output | (Linux extension, `06` P7; no parity gap) | no 08 row; T-B1/T-B3/T-B6 prevent regressions |
| G-06 speaker follow | (at parity, untested) | no 08 gap; T-C3 proves the 1.5 s debounce |
| G-07 6ch >48 k / Direct 88.2 | **P1-12** | T-C1/T-C2 |
| G-08 idempotence | (hygiene) | T-B5/T-A4 |
| G-09 concurrency/EBUSY | (hygiene) | T-C4/T-D2/T-D5 |
| G-10 suspend/resume | **P2-06**, **P2-16** | T-G1 |
| G-11 DBpro absent/hotplug | 10-install R14; **P2-07** adjacent | T-H7 (hardware) |
| G-12 pin-config defaults | **P2-01** | T-G3 |
| G-13 PipeWire profile/no direct sink | **P2-12**, **P1-10** | T-E1/T-E2 |
| G-14 600 Ω retention | **P2-16** | T-B7; T-G1 after suspend |
| G-15 Mic Monitor state | **P2-12** (AudioMon Direct rules) | T-B8 |
| G-16 docs stale | 08 §8.1 (G-16) | doc fix, not a test |
| G-17 stale `zxr-linegain-test.py` | 08 §8.1 (G-17) | retire in fix wave |
| G-18 IEC958/PCM5 contract | (at parity, untested) | T-C6 |
| G-19 per-jack measurements | (hardware) | T-D7 front half, T-H2/H3 |
| G-20 PipeWire holds PCMs | 08 §8.1 (G-20) | §7.3 gate |

Matrix gaps that needed additional tests not derived from my own scan:

| 08 ID | Extra test | Why |
|---|---|---|
| **P1-02** WUH stereo-only | **T-C7** below: WUH channel-count/format contract, probe vs 6 ch | 08 says Windows reconfigures WUH to 6 ch at 48 k for the encoder; the suite never asserts the 2-ch limit |
| **P1-04** SBC missing Full-Range widgets | **T-F4** source/UI parity probe | 08 found the driver controls exist but SBC does not expose them |
| **P1-08** low-latency buffers | **T-C5** gains the explicit 128/512 case | 08 says 64/128/256 frames are rejected by the fixed 4 KiB period; make that a named case |
| **P2-08** inverted mute name | **T-D4** asserts `off=mute`, `on=unmute` (not just read-back) | 08 flags the label/semantics inversion |
| **P2-15** no hardware Master mute | **T-A8** `master_mute_absent` parity probe | 08 lists it as a missing control; the inventory test would not catch a *requested* new control |
| **P2-07** DBpro capture rates | **T-D8** 44.1/48/88.2/96/192 on PCM 3/6 | 08 open Q6; the suite never tests DBpro rates |
| **P1-10 / P2-12** SBC/AudioMon ZxR naming | **T-F5** live app dry-run/status probe (opt-in) | both apps are absent in this session; unit suites only prove models |

---

## 5. Coverage map → new tests

`T-*` are defined in §6. Tiers: **T0** always (no PCM), **T1** default
(PCM, audio at ≤30 % Master), **T2** opt-in, **T3** hardware-only.

| Area | Windows behaviour | Suite today | New tests | Tier |
|---|---|---|---|---|
| Control inventory | one fixed Windows control set | subset presence | A1, A3, A6, A8 | T0 |
| Control ranges/TLV | ranges in panel | none | A2 | T0 |
| Enums | Normal/Loud/Night, 18 voices, 11 EQ, 5 layouts | 3 of 6 enums | A4 | T0 |
| Defaults | registry/XML persisted | none | G2 (Linux defaults), A7 (parity probe) | T2 |
| Bass management | default redirect on | links only | A7 (defaults), H2/H3 | T2/T3 |
| EQ Custom | preset becomes Custom when bands differ | select only | A5 | T0 |
| SBX last-state | master off/on keeps sub-switches | none | A5 | T0 |
| Output/HP/Speakers/Direct | one sink, Direct a mode | happy path only | B1–B7 | T1 |
| Direct Output | only inside Direct | presence only | B1, B3 | T1 |
| Direct exit >96k | v4: stops stream, switches, reopen at 96k | none | B4 + v4 script | T1 |
| Stream continuity | Windows does not kill app streams [?] | none | B2 (probe/strict) | T1 |
| Speaker Config follow | follows format | none | C3 | T1 |
| Speaker tuning only on Speakers | APO on speaker topology | none | B9 | T1 |
| 6ch playback | 48k/6ch endpoint | none | C2, C3 | T1 |
| Direct 88.2k | advertised | none | C1 | T1 |
| Raw PCM1 gating | DirectOut endpoint | none | C4 | T1 |
| Period/BDL limits | n/a | none | C5 | T1 |
| IEC958/PCM5 | passthrough, PCM4 stays audio | none | C6 | T1 |
| WUH channel count | Windows 6ch for DDL/DTS | 2ch only, untested | C7 | T1 |
| Low-latency buffers | ASIO 128 frames | fixed 4 KiB periods | C5 (128/512 row) | T1 |
| Concurrency | n/a | none | D2, D5 | T1 |
| DBpro capture rates | up to 96 kHz | 48 k only, untested | D8 | T1 |
| Capture formats/rates | endpoint formats | 2 starts | D3, D6 | T1 |
| Line-in mute state | n/a | loopback only | D3 | T1 |
| Front RCA loop/Direct route | Direct to RCA | loopback only (manual) | D7 | T1 (SKIP w/o cable) |
| PipeWire profile | one analog sink, no direct profile | none | E1 | T0 |
| Profile switch keeps output | `creative-zxr-output` | none | E2 | T2 |
| SBC/AudioMon parity | n/a | none | F1–F5 | T2 |
| Suspend/resume | registry restore | none | G1 | T2 |
| Reload defaults | registry restore | none | G2 | T2 |
| Pin config/jack | INF pin table | none | G3, H5 | T2/T3 |
| Per-jack levels/delay | CalibDelay 220 µs | manual only | H1–H3 | T3 |
| 600 Ω load | relay, retain | click only | H4 | T3 |
| Mic Monitor matrix | direct monitor | none | H6 | T3 |
| DBpro hotplug | drive bay | manual script | H7 | T3 |
| Optical loop/receiver | SPDIF | PCM4 plays | H8 | T3 |
| External line-in | line-in | loop only | H9 | T3 |
| Suspend with DBpro | drive bay | none | H10 | T3 |

---

## 6. Test catalog

Conventions used below:

```sh
C=ZxR
pace()   { sleep "${ZXR_TEST_PACE:-0.05}"; }
cget()   { amixer -c ZxR cget name="$1"; }
ival()   { cget "$1" | sed -n 's/^  : values=\([-0-9]*\).*/\1/p' | head -1; }
sval()   { amixer -c ZxR sget "$1" | sed -n "s/^  Item0: '\(.*\)'$/\1/p" | head -1; }
bval()   { cget "$1" | sed -n 's/^  : values=\(on\|off\).*/\1/p' | head -1; }
mval()   { cget "$1" | sed -n 's/^  : values=\(on\|off\).*/\1/p' | head -1; }
st()     { sed -n 's/^state: //p' "/proc/asound/ZxR/pcm$1/sub0/status"; }
rate()   { sed -n 's/^rate: \([0-9]*\).*/\1/p' "/proc/asound/ZxR/pcm$1/sub0/hw_params"; }
```

Rules every test follows:

- Controls are changed only through saved/restored values (`save_ctrl`,
  `restore_all`). A test that touches Master **must** save it with
  `save_master` (caps the saved value at index 27) and set it only with
  `set_master_index`/`set_master_percent`; thus no restore can ever
  leave Master above 30 %.
- Audio files are −26 dBFS (the suite’s existing WAVs) except the
  loopback file (−1 dBFS, Master capped at 30 %).
- Audio tests require the PCMs to be free (§7.3 gate). Non-audio tests
  run regardless.
- “Rejected” means: exit status ≠ 0 **and** the state read-back is
  unchanged. Never match localized `strerror` text.
- Audio tools run with `LC_ALL=C` (`LC_ALL=C aplay …`,
  `LC_ALL=C arecord …`) so aplay’s own `underrun occurred` line is
  always English; it is the most sensitive detector of a driver-forced
  XRUN. `amixer` values are parsed, never its messages.

**Hardware dependency:** unless a row below says otherwise, a test needs
only the ZxR card (for audio: no cable, no receiver, no microphone).
“Cable” means the front RCA → DBpro RCA loop; “ears” means a listener.
Every entry has the same fields: purpose, preconditions, steps,
expected/pass, runtime, hardware, and the gap/08 ID it proves; the
at-a-glance table collects the last four for review.

### 6.0 Catalog at a glance

| ID | Short purpose | Tier | PCM | Hardware | Runtime | Proves |
|---|---|---|---:|---|---:|---|
| A1 | exact 63-element inventory | T0 | no | card | 0.5 s | G-01 |
| A2 | ranges/TLV endpoints | T0 | no | card | 4 s | G-01 |
| A3 | short↔full name mapping (54/63) | T0 | no | card | 1 s | G-01 |
| A4 | enum items + idempotent values | T0 | no | card | 4 s | G-01/05/08 |
| A5 | SBX last-state + EQ Custom | T0 | no | card | 1 s | G-01 |
| A6 | InFX/capture ranges | T0 | no | card | 2 s | G-01 |
| A7 | fresh defaults + Windows probe | T2 | no | card + sudo | 30 s | G-02, P1-03/05/09 |
| A8 | Master mute absent probe | T0 | no | card | 0.5 s | P2-15 |
| B1 | Direct Output guard/no-op | T1 | yes | card | 1 s | G-05 |
| B2 | output switch vs live stream | T1 | yes | card | 10 s | G-03 |
| B3 | Direct Output vs live Direct stream | T1 | yes | card | 10 s | G-05 |
| B4 | leave Direct 192k: switch succeeds, 96k replay recovers (v4) | T1 | yes | card | 14 s | G-04, P1-06 |
| B5 | same-value writes are no-ops | T1 | yes | card | 9 s | G-08 |
| B6 | Direct origin round-trip | T1 | yes | card | 14 s | G-05/14 |
| B7 | 600 Ω gating/reset/retain probe | T1 | no | card + ears optional | 2 s | G-14, P2-16 |
| B8 | Mic Monitor across outputs | T1 | no | card | 2 s | G-15 |
| B9 | speaker tuning stored off-Speakers | T1 | yes | card | 8 s | G-06 |
| C1 | Direct 88.2 kHz | T1 | yes | card | 4 s | G-07 |
| C2 | 6ch 44.1/48/88.2/96 | T1 | yes | card | 12 s | G-07, P1-12 |
| C3 | follow + live 6ch tuning | T1 | yes | card | 24 s | G-06/08 |
| C4 | raw PCM1 gate | T1 | yes | card | 6 s | G-09 |
| C5 | period limits incl. 128/512 | T1 | yes | card | 5 s | G-01, P1-08 |
| C6 | IEC958 PCM4/PCM5 | T1 | yes | card | 8 s | G-18 |
| C7 | WUH 2ch vs Windows 6ch | T1 | yes | card | 3 s | P1-02 |
| D1 | PCM name/direction contract | T0 | no | card | 0.3 s | G-01 |
| D2 | 4-way capture concurrency | T1 | yes | card | 4 s | G-09 |
| D3 | capture format/rate matrix | T1 | yes | card | 8 s | G-01/07 |
| D4 | line-in mute state + semantics | T1 | yes | card, cable for semantics | 7 s | G-01, P2-08 |
| D5 | shared-DMA 0↔1, 4↔5 | T1 | yes | card | 12 s | G-09 |
| D6 | capture reopen ×6 | T1 | yes | card | 10 s | G-09/10 |
| D7 | front loop level + Direct route | T1 | yes | card + cable (auto-SKIP) | 14 s | G-03/19 |
| D8 | DBpro capture rates | T1 | yes | card + DBpro | 10 s | P2-07 |
| E1 | PipeWire nodes/profiles (read-only) | T0 | no | PipeWire | 0.5 s | G-13 |
| E2 | profile switch keeps output | T2 | yes | PipeWire | 8 s | G-13 |
| E3 | sink volume ↔ Master | T2 | no | PipeWire | 1 s | G-13 |
| F1 | SBC suite 518 | T2 | no | none | 45 s | app model parity |
| F2 | AudioMon suite 131 | T2 | no | none | 70 s | app model parity |
| F3 | SBC ZxR dry-run | T2 | no | card + PipeWire | 1 s | G-13 (live sink) |
| F4 | SBC Full-Range/DBpro UI probe | T2 | no | none | 0.5 s | P1-04/10 |
| F5 | AudioMon live ZxR nodes | T2 | no | PipeWire + app | 1 s | P2-12 |
| G1 | suspend/resume state | T2 | yes | sudo + 15 s suspend | 45 s | G-10, P2-06/16 |
| G2 | reload defaults | T2 | no | sudo + reload | 90 s | G-02 |
| G3 | debugfs route/pin/config parity | T2 | no | sudo/debugfs | 5 s | G-05/12, P2-01 |
| H1–H10 | per-jack, ears, DBpro, optical, line-in | T3 | yes | cables/receiver/mics | 30 min | G-19, P2-07/17 |

### 6.1 T-A — Control model (T0, no PCM; A7 is T2)

#### T-A1 `ctl_inventory_contract`
- Purpose: the exported control surface is exactly the 63 MIXER
  elements the driver intends, with the documented iface/type/count; no
  inert leftovers.
- Preconditions: mixer readable.
- Command: `amixer -c ZxR contents` → Python parser (below) compared
  with `ZXR_ELEMENTS`.
- Expected: 63 names present, identical set; `Capture Volume` and
  `Capture Switch` are separate MIXER elements; `Line In Capture
  Volume` and `Line In Capture Switch` absent; no unknown MIXER element.
- Pass: set equality and per-row type/count/iface match. Fail detail:
  `missing=…; extra=…; bad=…` (truncate).
- Runtime: <0.5 s. Hardware: none. Proves: G-01, G-17.
- Parser sketch:

```python
import re, subprocess, sys
txt = subprocess.run(["amixer","-c","ZxR","contents"],
                     capture_output=True, text=True).stdout
blocks = re.split(r"(?=^numid=)", txt, flags=re.M)
out = {}
for b in blocks:
    m = re.search(r"^numid=\d+,iface=(\w+),name='([^']+)'(?:,device=(\d+))?", b, re.M)
    if not m: continue
    iface, name, dev = m.groups()
    t = re.search(r"type=([A-Z]+),access=([a-z-]+),values=(\d+)", b)
    mn = re.search(r"min=(-?\d+),max=(-?\d+)", b)
    items = re.findall(r"Item #\d+ '([^']*)'", b)
    db = re.search(r"dBscale-min=(-?[\d.]+)dB,step=([\d.]+)dB", b)
    out[(iface, name, dev or "")] = dict(type=t.group(1), count=int(t.group(3)),
        min=int(mn.group(1)) if mn else None,
        max=int(mn.group(2)) if mn else None, items=items,
        db=(float(db.group(1)), float(db.group(2))) if db else None)
```

  `ZXR_ELEMENTS` is the table in §9.1.

#### T-A2 `ctl_ranges_endpoints`
- Purpose: every integer control accepts its declared min and max
  (boundary regression), and the dB TLV matches. Out-of-range values are
  **not** asserted here: `amixer`/ALSA clamps enum writes and the real
  errno is not observable (U8).
- Preconditions: T0; no PCM playing; SBX and EQ saved, then switched off
  for the sweep, and restored with their saved values at the end, so
  level writes are inaudible.
- Pseudo: for each `(control,min,max)` in §9.1 with a safe range
  (skip Master max 90 by policy; save Master with `save_master`, then
  write Master 0 and 27 instead):
  `amixer -c ZxR set '<short>' -- <min>` → `pace` → read back == min;
  same for max; restore. For `Capture` use `set Capture <n>` and
  `set Capture cap/nocap`.
- Expected: exact read-back; `Bass Redirect Crossover 15` clamps to 10
  (`rounddown`, `outfx.c:637`) — assert 10, not 15.
- Pass: all endpoints exact (the crossover clamp is the one allowed
  normalization, asserted explicitly). Fail: list.
- Runtime: ~4 s. Hardware: none. Proves: G-01.
- Note: `Master 0` is silent; `Master 27` is 30 %. Never 90.

#### T-A3 `ctl_simple_vs_full_names`
- Purpose: the suite’s short-name helpers still resolve to the full
  elements (protects `amixer sget`/`set` usage and detects ALSA renaming
  merges).
- Command: for each of the 54 `amixer scontrols` names, `amixer -c ZxR
  sget "<name>"` must succeed; for each of the 63 full MIXER names,
  `cget` must succeed; count scontrols == 54.
- Expected: 54/54 and 63/63; the merged pairs map as: `Master`→`Master
  Playback Volume`, `Mic Gain`→`Mic Gain Capture Volume`, `Capture`→
  {`Capture Volume`,`Capture Switch`}, `Speaker Level X`→`… Volume`,
  `Noise Reduction`/`Mic Smart Volume`/`Voice Focus`/`Voice Morphing`/
  `FX Surround`/`FX Crystalizer`/`FX Dialog Plus`/`FX Smart Volume`/
  `FX Bass`→switch+volume, `Mic Monitor`→`Mic Monitor Playback Switch`.
- Runtime: ~1 s. Hardware: none. Proves: G-01.

#### T-A4 `ctl_enum_transitions`
- Purpose: every enum accepts every item and reports it back; same
  value is a no-op; Direct Output is only writable in Direct.
- Preconditions: T0.
- Per control: save, iterate items in order with `pace`, read back,
  restore, verify.
  - `Output Select`: Headphones, Speakers, Direct Stereo (already in
    suite; keep here for the consolidated contract).
  - `Speaker Config`: 2.0, 2.1, 4.0, 4.1, 5.1.
  - `EQ Preset`: Flat…Vocal, Custom (Custom = no band change, asserted
    as in `eq_preset_test`).
  - `FX Smart Volume Mode`: Normal, Loud, Night.
  - `Voice Morphing Preset Capture Enum`: Neutral, Male, … Robot
    (18 items; cycle all, `pace`, restore Neutral unless saved).
  - `Direct Output`: only after selecting Direct; Headphones↔Speakers
    both accepted, same value accepted twice.
- Expected: exact read-back per item; no write error; no XRUN (no PCM).
- Pass: all items exact on the first read-back after `pace`.
- Runtime: ~4 s. Hardware: none. Proves: G-01, G-05.

#### T-A5 `fx_last_state_and_custom_eq`
- Purpose: Windows keeps each sub-effect’s state under the SBX master
  (`SBXMasterOnOff_FeaturesLastState`) and shows `Custom` when bands
  diverge from every curve.
- Steps:
  1. Save SBX, Crystalizer switch, EQ Preset, EQ 125Hz.
  2. `set Crystalizer on`; `set SBX off`; `set SBX on`; assert
     Crystalizer reads `on`.
  3. `set 'EQ Preset' Flat`; `set 'EQ 125Hz' +1` (index 10);
     assert `EQ Preset` reads `Custom`.
  4. Restore.
- Expected: Crystalizer stays on; EQ preset becomes Custom; restore
  returns Flat and 0.
- Pass: all three. Runtime: ~1 s. Proves: G-01.

#### T-A6 `infx_and_capture_transitions`
- Purpose: the InFX and capture controls accept their ranges with no
  capture client, and read back (state is stored for the next prepare).
- Steps (capture closed, verified via `fuser /dev/snd/pcmC2D0c`):
  - `Enable InFX` off/on/restore; `Noise Reduction` on/off, level
    0/10/100; `Acoustic Echo Cancellation` on/off; `Mic Smart Volume`
    switch, 0/74/100; `Voice Focus` switch, 20/180; `Voice Morphing`
    switch, preset 0/5/17; restore all.
  - `Capture` volume 0/50/99, capture switch off/on, `Mic Gain` 0/1/3;
    restore.
- Expected: read-back equals request each time; no EIO.
- Pass: 100 %. Runtime: ~2 s. Proves: G-01.

#### T-A8 `master_mute_absent` (parity probe, 08 P2-15)
- Purpose: Windows has a per-endpoint hardware `Mute`; Linux exposes no
  `Master Playback Switch` (08 P2-15).
- Steps: `amixer -c ZxR contents | grep -c "name='Master Playback
  Switch'"`; `amixer -c ZxR sset Master mute` (expect no such
  control / rc≠0, state unchanged).
- Pass (probe): PASS with detail `absent` or `present`; SKIP
  `parity-gap` under the `record_parity` convention is not used here —
  this is a missing-control probe, not a value difference.
  `--strict-parity`: FAIL while absent.
- Runtime <0.5 s. Hardware: none. Proves: G-01 (control surface), 08
  P2-15.

#### T-A7 `fresh_defaults` (Linux contract) and `windows_defaults` (parity probe)
- Preconditions: opt-in `--with-reload`; `sudo -n true`; PipeWire,
  WirePlumber, `sbae9-*` and `alsa-state` stopped (else they re-apply
  state); see §7.4.
- Linux contract (must PASS today, catches accidental default drift):
  Master 54, Mic Gain 1, Capture 99, Capture on, line-in mute on,
  ACM 600 off, Mic Monitor off, Output Select Headphones, Speaker
  Config 2.0, 6 levels 0, 6 distances 0, redirect off, xover 90,
  full-range on/on, EQ off/Flat/bands 0, SBX off, Surround on/67,
  Dialog+ off/50, SVM on/74/Normal, Crystalizer on/65, Bass off/10/80,
  Scout off, InFX off, NR off/10, AEC off, SVM off/74, Focus off/20,
  Morph off/Neutral.
- Windows parity probe (`record_parity` in §7.5): mic boost 3,
  capture 93 (+3 dB), full-range 0/0, speaker config/saved value,
  Output Select (Speaker default [?]).
- Pass: contract = exact; probe = PASS with detail `differs`/`matches`
  unless `--strict-parity` (then a difference is FAIL).
- Runtime: ~30 s incl. reload. Proves: G-02.

### 6.2 T-B — Output / Direct state machine (T1)

Common preconditions: PCMs free (§7.3), Master ≤27, saved values via
`save_ctrl`, WAV `$TEMP_DIR/zxr_long_48000_S16_LE.wav` (8 s, −26 dBFS).

#### T-B1 `direct_output_guard`
- Purpose: Direct Output is valid only in Direct; same-value is a no-op.
  This is a **Linux-extension regression test** (`06` P7: Windows Direct
  is Speakers-only), not a Windows-parity gate.
- Steps: `Output Select Speakers`; read `Direct Output` (may read
  `Speakers` before the first Direct entry, §1); attempt the other item
  `amixer -c ZxR cset name='Direct Output' Headphones` → rejected
  (rc≠0 + unchanged). `Output Select Direct Stereo`; set Headphones →
  accepted; set Headphones again → accepted, unchanged, no error; set
  Speakers → accepted. Restore.
- Pass: the out-of-Direct write is refused and state unchanged; both
  in-Direct writes accepted. Runtime ~1 s. Proves G-05, G-08.

#### T-B2 `output_switch_live_stream`
- Purpose: what an output switch does to a running stream, and that it
  never hangs.
- Steps (twice, HP→Speakers and Speakers→HP; `$target` is the other
  output):
  1. start `LC_ALL=C timeout 20 aplay -q -D hw:ZxR,0
     --period-size=1024 --buffer-size=16384 "$long" 2>"$log" & pid=$!`
  2. poll up to 3 s until `st 0p` = `RUNNING`
  3. `t0=$(date +%s%N)`; `amixer -c ZxR sset 'Output Select' "$target"`;
     `rc_ctl=$?`
  4. `wait $pid; rc_play=$?; t1=…`
- Expected today: `rc_ctl=0`, state = Speakers, the stream is stopped
  with XRUN on the driver side; aplay 1.2.16 auto-recovers
  (`underrun occurred` in `$log`) and may finish `rc_play=0`, total
  duration 1.5–12 s.
- Pass: control accepted, state correct, process terminates, no hang,
  no `-EIO` / `card STOPPED ANSWERING` journal line; detail records
  `underrun=yes|no`, `rc_play`, elapsed.
- `--strict-parity`: require `underrun=no` and a full ~8 s run (the
  “stream keeps running” claim, G-03).
- Runtime: ~10 s. Proves: G-03. Uncertainty U1: Windows continuity is
  inferred, not proven.

#### T-B3 `direct_output_live_stream`
- Purpose: Direct Output changes the analog pin without touching DMA.
- Steps: Direct Stereo; play 8 s; wait RUNNING; at t=1 s set
  `Direct Output Headphones`; at t=2 s set `Speakers`; wait.
- Expected: both writes succeed, `Output Select` still Direct Stereo,
  `rc_play=0`, total 8 s ±2 s, `underrun=no`, `Speaker Config`
  unchanged.
- Pass: all. Runtime: ~10 s. Proves: G-05.

#### T-B4 `leave_direct_ebusy`
- Purpose: >96 kHz guard, ≤96 kHz immediate.
- Steps:
  1. Direct Stereo; play 8 s 192k S32 (`zxr_long_192000_S32_LE.wav`);
     wait RUNNING and `rate 0p == 192000`.
  2. `amixer sset 'Output Select' Speakers` → rejected; state still
     Direct Stereo.
  3. wait the stream; then the same write → accepted.
  4. Direct Stereo again; play 2 s 96k S32; wait RUNNING (switch at
     ~0.5 s); write Speakers → accepted (driver stops the stream,
     `underrun occurred` expected), state Speakers; aplay may recover to
     the end.
- Pass: guard exactly as above; no hang. Runtime ~14 s. Proves G-04.
- Note: `amixer` writes while the stream runs; the driver takes
  `buffer_mutex` via `mutex_trylock` and retries for 20 ms before EBUSY
  (`core.c:924–929`). A first-write EBUSY that succeeds on retry is
  acceptable only if the state did not change; record it.

#### T-B5 `output_noop`
- Purpose: same-value writes do not disturb a stream or the relay.
- Steps: Direct Stereo; play 8 s; at t=1 s set `Output Select 'Direct
  Stereo'` twice with `pace`; expect rc=0 both and `rc_play=0`, ~8 s,
  `underrun=no`. While idle: set `Speaker Config` to its current item;
  `SBX` to its current state; `ACM 600 Ohm Gain off` (already off,
  Headphones); each rc=0, state unchanged.
- Pass: no XRUN, no error, no value change. Runtime ~9 s. Proves G-08.

#### T-B6 `direct_route_roundtrip`
- Purpose: Direct follows the output it was entered from; leaving
  returns there; playback works after each transition.
- Steps: for origin in Headphones Speakers: select origin; note
  `Direct Output`; select Direct; assert Direct Output == origin;
  play 2 s 48k (rc=0, 1.5–6 s); select origin; assert Output Select ==
  origin and `Direct Output` == origin.
- Pass: 4 transitions + 2 plays. Runtime ~14 s. Proves G-05, G-14
  (indirectly: relay re-driven only on cross-output move; pin proof is
  T-G3).
- Note: the Headphones origin of Direct is a Linux extension (`06` P7);
  the Speakers origin is the Windows-like path, so treat a failure there
  as parity-relevant and a Headphones-only failure as extension-only.

#### T-B7 `six_hundred_ohm_gate_and_reset`
- Purpose: 600 Ω only on Headphones; any output transition resets it;
  Windows’ retain option is a parity probe.
- Steps: Master 20 %; Speakers: `ACM 600 Ohm Gain on` → rejected
  (EBUSY), stays off. Headphones: on → accepted; Speakers: reads off;
  Headphones: reads off (reset). Restore.
- Pass (contract): exactly that. `record_parity`: Windows
  `RetainHeadphoneLoadSetting` would keep it on; detail
  `differs (Windows retain option)`.
- Runtime ~2 s. Proves G-14. Relay clicks are normal.

#### T-B8 `mic_monitor_state_machine`
- Purpose: switch state survives output changes; Direct stores it
  without a DSP route.
- Steps: Headphones → Mic Monitor on; Direct Stereo → still on
  (`journalctl -k` line “stored; Direct Stereo has no DSP monitor”);
  Speakers → still on; off; restore.
- Pass: read-back on in all three; no write error. Runtime ~2 s.
  Proves G-15.

#### T-B9 `speaker_tuning_stored_off_speakers`
- Purpose: tuning values are stored on Headphones/Direct and applied
  when Speakers is selected.
- Steps: Headphones: set `Speaker Level Front L` 6, `Speaker Distance
  Front L` 100; play 2 s (must run, no XRUN); Direct: same; Speakers:
  read back 6/100; play 2 s; restore.
- Pass: values persist, streams unaffected on non-Speakers. Runtime
  ~8 s. Proves G-06 (storage half; audio half is T-H1/H3).

### 6.3 T-C — Streams, rates, formats (T1)

#### T-C1 `direct_rate_88200`
- Purpose: the advertised-but-untested Direct 88.2 kHz.
- Steps: Direct Stereo; play 2 s 88200 S32 (period 1024, buffer 16384).
- Pass: rc=0, 1.5–6 s. Runtime ~4 s. Proves G-07.

#### T-C2 `six_channel_rate_matrix`
- Purpose: 6ch playback exists at all; map the Windows basic-rates
  question.
- Preconditions: `generate_extra_wavs` made 6ch 4 s S16 files at
  44.1/48/88.2/96 kHz (period 1024, buffer 4096 frames).
- Steps: Speakers, Speaker Config 5.1; for each rate: aplay; assert
  rc=0, 1.5–6 s, and Speaker Config still 5.1; restore.
- Pass: 44.1 and 48 required; 88.2/96 asserted as current capability
  (docs say ≤96k). If Windows parity later decides 48k only, convert
  the 88.2/96 rows to the documented expectation in the fix wave.
- Runtime ~12 s. Proves G-07. Uncertainty: `MultichannelBasicRatesOnly=2`
  semantics; do not “fix” before 07/08.

#### T-C3 `speaker_follow_and_live_tuning`
- Purpose: follow 2↔6ch with the 1.5 s debounce; 4.0 stays; live
  tuning does not stop a 6ch stream.
- Steps:
  1. Speakers, config 2.0; play 6ch 4 s; at t=2.2 s read config == 5.1.
  2. config 5.1; play 2ch 4 s; at t=2.2 s read config == 2.1.
  3. config 4.0; play 6ch; at t=2.2 s still 4.0; play 2ch; still 4.0.
  4. Direct; play 2ch; config unchanged.
  5. config 5.1; play 6ch 4 s; at t=1 s `Speaker Level Front L 6`; at
     t=2 s `Speaker Config 4.0`; at t=3 s `5.1`; play must finish
     rc=0 in ~4 s.
- Pass: follows exact; live writes accepted; `underrun=no` in the 6ch
  run (proves the DMA is not stopped); play finishes in ~4 s.
- Runtime ~24 s. Proves G-06, G-08.
- Note: a stray PipeWire stream makes this non-deterministic — hence
  the §7.3 gate. Observed live: config 5.1→2.1 with a 2ch PipeWire
  stream.

#### T-C4 `raw_direct_gate`
- Purpose: PCM 1 is a Direct-only interface.
- Steps: Speakers: `aplay -D hw:ZxR,1` 2 s → fails fast (<3 s,
  rc≠0, no hang); Direct: same → rc=0, 1.5–6 s.
- Pass: exactly. Runtime ~6 s. Proves G-09.

#### T-C5 `period_constraints`
- Purpose: the BDL/period contract rejects impossible layouts fast, and
  records the Windows low-latency gap (08 P1-08).
- Steps: 2ch 48k: `--period-size=1000` (4000 B not 4096-multiple) →
  rc≠0 <3 s; `--period-size=1024 --buffer-size=3000` (non-integer
  periods) → rc≠0 <3 s; `--period-size=128 --buffer-size=512` (the
  Windows ASIO minimum, 08 P1-08) → rc≠0 <3 s today; valid
  `--period-size=1024 --buffer-size=16384` → rc=0.
- Pass (contract): first three rejected, last accepted, no hang.
  `record_parity` on the 128/512 case: Windows ASIO/KS accepts it,
  Linux rejects → `differs` (SKIP) unless `--strict-parity` (FAIL).
- Runtime ~5 s. Proves G-01, 08 P1-08.

#### T-C6 `iec958_pcm4_pcm5`
- Purpose: PCM 5 is non-audio without touching PCM 4’s default.
- Steps: read `amixer -c ZxR cget iface=PCM,name='IEC958 Playback
  Default',device=4` → AES0=0x04; play 2 s S16 on PCM4; AES0 still
  0x04; play 2 s S16 on PCM5; AES0 still 0x04; play PCM4 again works.
- Privileged addition (T-G3): after the PCM5 run, `state` shows
  `nonaudio 1`; after a PCM4 prepare, `nonaudio 0`.
- Pass: AES0 constant + PCM4 replay + (if root) nonaudio flags.
- Runtime ~8 s. Proves G-18.
- Extra probe (08 open Q7): no control named `SPDIF-In Direct`,
  `SPDIF-Out Direct` or `Bit-Matched` exists today
  (`amixer contents | grep -i 'spdif.*direct\|bit'` → none). Record it
  in the detail; `--strict-parity` fails while the Windows panel knob is
  unimplemented.

#### T-C7 `wuh_channel_format` (parity probe, 08 P1-02)
- Purpose: What U Hear is 2ch/48k S32 on Linux; Windows reconfigures it
  to 6ch/48k for the DDL/DTS encoder.
- Steps:
  1. `LC_ALL=C arecord -D hw:ZxR,2 -f S32_LE -r 48000 -c 6 -d 1
     /dev/null` → today rc≠0 quickly (channels_max 2).
  2. `LC_ALL=C arecord -D hw:ZxR,2 -f S32_LE -r 44100 -c 2 -d 1
     /dev/null` → rc≠0 quickly (48 k only).
  3. `LC_ALL=C arecord -D hw:ZxR,2 -f S32_LE -r 48000 -c 2 -d 1
     /dev/null` → rc=0.
  4. `sed -n 's/^channels: //p' /proc/asound/ZxR/pcm2c/sub0/hw_params`
     while (3) runs → 2.
- Pass: (1)(2) rejected, (3) works, (4)=2; `record_parity`: Windows 6ch
  → `differs` (SKIP) unless `--strict-parity` (FAIL).
- Runtime ~3 s. Proves 08 P1-02.

### 6.4 T-D — Capture, DBpro, concurrency, front loop (T1)

#### T-D1 `pcm_topology`
- Purpose: PCM names/directions are the documented contract.
- Command: for each `pcm0p pcm0c pcm1p pcm2c pcm3c pcm4p pcm5p pcm6c`:
  `sed -n 's/^id: //p;s/^stream: //p' /proc/asound/ZxR/$d/info`.
- Expected exactly: `PLAYBACK ZxR ACM`, `CAPTURE ZxR ACM`, `PLAYBACK
  ZxR Direct Stereo`, `CAPTURE ZxR What U Hear`, `CAPTURE Sound
  Blaster ZxR DBpro Optical In`, `PLAYBACK Sound Blaster ZxR DBpro
  Optical Out`, `PLAYBACK Sound Blaster ZxR DBpro Optical
  Passthrough`, `CAPTURE Sound Blaster ZxR DBpro Rear RCA In`.
- Also assert no `pcm1c`, `pcm2p` … mismatch dirs.
- Runtime <0.3 s. Hardware: none. Proves G-01.

#### T-D2 `capture_concurrency`
- Purpose: four input descriptors; clean EBUSY when short.
- Steps: if `fuser -s /dev/snd/pcmC2D0c` → SKIP dev0 with owner pid.
  Otherwise start four 2 s `arecord -q -D hw:ZxR,N --period-size=512
  --buffer-size=4096 -f … -r 48000 -c 2 -d 2 /dev/null` concurrently
  (dev0 S16, dev2/3/6 S32), `wait`.
- Pass: no process hangs; each rc is 0 or a clean immediate failure
  (<2 s); at least dev2, dev3, dev6 succeed when their PCMs exist; a
  failure is only PASS-with-note if its error is EBUSY and the others
  completed.
- Runtime ~4 s. Proves G-09.

#### T-D3 `capture_format_matrix`
- Purpose: format/rate rejection is fast and correct.
- Steps: WUH dev2 `-f S16_LE` → rc≠0 <3 s; `-f S32_LE 48k` → rc=0;
  mic dev0 `-f S16_LE -r 16000` → rc=0; mic dev0 `-r 192000` → rc≠0
  <3 s; `-r 44100` → rc=0.
- Pass: exactly; no hang. Runtime ~8 s. Proves G-01/G-07.

#### T-D4 `line_in_mute_state`
- Purpose: the mute switch applies while closed and while open; it is
  independent of the mic/optical paths; **the `on` value means
  unmuted** (08 P2-08).
- Steps: read mute; with PCM6 closed toggle off/on; open a 4 s arecord
  on dev6 (signal irrelevant); toggle at t=1 s; assert rc=0; toggle
  after close; assert Capture Switch/Volume unchanged; restore.
- Semantics: when the front loop cable is present, reuse
  `line_in_loop_test`’s measured drop to assert `off` = muted and `on`
  = unmuted ≥20 dB. Without a cable, record `semantics unverified (no
  signal)` and keep the read-back check only.
- Pass: all writes rc=0, state follows; no effect on `Capture`; with a
  signal, `off` destroys the tone and `on` restores it.
- Runtime ~7 s. Proves G-01, 08 P2-08. Cable-free half always runs.

#### T-D5 `pcm_shared_dma`
- Purpose: 0↔1 and 4↔5 are mutually exclusive; 0p+0c are not.
- Steps:
  - play 2 s dev0; at t=0.5 s `aplay -D hw:ZxR,1` → fails <3 s; first
    completes rc=0.
  - play 2 s dev4; at t=0.5 s `aplay -D hw:ZxR,5` → fails <3 s; first
    completes.
  - play 2 s dev0 and capture 2 s dev0 concurrently → both rc=0.
- Pass: exactly. Runtime ~12 s. Proves G-09.

#### T-D6 `capture_reopen`
- Purpose: repeated open/close does not wedge the card.
- Steps: 3× each: `arecord -d 1` dev0 S16; `arecord -d 1` dev2 S32.
  Check `journalctl -k --since @start` for `did not stop`, `STOP
  unconfirmed`, `card STOPPED ANSWERING`, `ZxR: capture ADC detach
  failed`.
- Pass: 6× rc=0 and no matching journal line. Runtime ~10 s. Proves
  G-09/G-10 (pre-suspend baseline).

#### T-D7 `front_loop_level_and_direct_route` (auto-SKIP without cable)
- Purpose: objective, unattended version of the manual front loop: the
  front RCA output exists at two Master levels, and Direct-from-Speakers
  reaches the same jack.
- Preconditions: AUDIO_OK; PCM 6 present; `zxr_loop_48000_S16_LE.wav`
  (6 s, 0.9 FS, 1 kHz). If no 1 kHz tone is captured, SKIP — the
  absence of a cable is not a failure (same policy as
  `line_in_loop_test`).
- Steps:
  1. Speakers, config 2.0, redirect off; all speaker levels 0; save
     Master with `save_master`; set Master 18.
  2. play the loop file on dev0; capture 1 s dev6 → `rms1`, `ratio1`
     (`linein_wav_report` already exists, 1359–1405).
  3. Master 27; repeat → `rms2`.
  4. `Output Select Direct Stereo` (entered from Speakers); play 2 s
     1 kHz S16 on dev0; capture 1 s dev6 → `ratio3`.
  5. Restore.
- Expected: `ratio1 ≥ 4` when a cable exists; `rms2 - rms1 ≈ 8–10 dB`.
- Pass: both level checks within ±2 dB; Direct capture `ratio3 ≥ 4`
  and level > −90 dBFS. Any missing signal → SKIP `no front RCA →
  DBpro RCA loop`.
- Runtime ~14 s. Proves G-03 (Direct route) and G-19 (front half);
  C/Sub and Rear stay T-H2/H3.

#### T-D8 `dbpro_capture_rates` (08 P2-07)
- Purpose: DBpro capture is hard-coded 48 kHz today; Windows/ADC
  documentation suggests 44.1–96 kHz (08 open Q6).
- Preconditions: PCM 3 and 6 exist; AUDIO_OK; no PipeWire hold on them.
- Steps: for `dev in 3 6` and `rate in 48000 44100 88200 96000 192000`:
  `LC_ALL=C timeout 12 arecord -q -D hw:ZxR,$dev -f S32_LE -r $rate
  -c 2 -d 1 /dev/null`; record rc and elapsed time.
- Pass (contract): 48 k rc=0; the other rates may be rejected, but must
  fail fast (<3 s), not hang. `record_parity`: Windows 96 k supported
  (08 P2-07) → `differs` for 44.1/88.2/96 unless `--strict-parity`.
- Runtime ~10 s. Proves 08 P2-07. SKIP if a PCM is absent (no DBpro).

### 6.5 T-E — PipeWire / profile (T0 read-only; T2 switch)

#### T-E1 `pw_nodes_contract` (read-only)
- Command (exact, locale-safe):
  `pactl -f json list cards` and `pw-dump` filtered by property
  `alsa.id == "ZxR"` (script in §9.3).
- Expected: card node present; sinks exactly `{analog-stereo,
  optical_out}`; sources exactly `{analog-stereo (0), line_in (6),
  what_u_hear (2), optical_in (3)}`; no node name containing
  `direct`; every profile key listed in §1 (profiles row) present;
  active profile reports 2 sinks / 4 sources.
- Pass: all; extra nodes are reported but only FAIL if they are
  output nodes named `*direct*` or if a required profile is missing.
- Runtime <0.5 s. Proves G-13.
- SKIP if `pw-dump`/`pactl` absent or PipeWire not running.

#### T-E2 `pw_profile_keeps_output` (T2, `--with-pipewire`)
- Preconditions: T-E1 PASS; note Output Select, Speaker Config, active
  profile; no SBC/AudioMon app running (they self-pace, but avoid
  fighting them).
- Steps: `pactl set-card-profile <card> output:analog-surround-51+input:analog-stereo`;
  poll up to 10 s for 2 sinks; `sleep 2`; assert Output Select and
  Speaker Config unchanged; switch back; poll; `sleep 2`; assert again.
- Pass: control values identical after both switches; active profile
  restored. Runtime ~8 s. Proves G-13.
- Never switch to `off`; never loop profiles (ACP churn).

#### T-E3 `pw_sink_volume_maps_master` (T2, optional)
- Purpose: the analog-stereo path maps the hardware Master; a desktop
  volume change must move `Master Playback Volume`, not a software
  volume.
- Steps: `wpctl set-volume <sink-id> 0.20`; read Master index (expect
  ≈18); `wpctl set-volume <sink-id> 0.30`; expect ≈27 (30 % cap of the
  suite); restore both the sink volume and Master from the snapshot.
- Pass: index tracks 4.5 steps per 5 % ±1. Runtime ~1 s.
- Uncertainty: the exact mapping is WirePlumber’s; if it uses a
  software volume, record the discrepancy (probe, `record_parity`).

### 6.6 T-F — SBC / AudioMon regression gates (T2, `--with-apps`)

Verified on this machine on 2026-12-05.

#### T-F1 `sbc_suite`
- `cd /home/darknik/work/sbc && python3 -m unittest discover -s tests`
- Expected: last lines `Ran 518 tests` and `OK` (baseline 518, 41 s).
- Pass: rc=0, `OK`, `Ran ≥518`. Fail: `FAILED` + tail.
- Runtime ~45 s (600 s timeout). No card, temp dirs only.

#### T-F2 `audiomon_suite`
- `cd /home/darknik/work/audiomon && python3 -m unittest discover -s tests`
- Expected: `Ran 131 tests`, `OK` (67 s).
- Pass: rc=0, `OK`, `Ran ≥131`. Runtime ~70 s.

#### T-F3 `sbc_zxr_audible_dry_run`
- `cd /home/darknik/work/sbc && python3 tools/zxr_audible_test.py --dry-run`
- Expected: rc=0; output contains `ZxR (card <n>`, `current Output
  Select:` with one of the three items, `current sink:
  alsa_output.…`, `dry run: no mixer or volume change`.
- Pass: rc=0 + those four lines. Runtime <1 s. Read-only.
- SKIP if the card id is not `ZxR` or `pactl`/`amixer` absent.
- (This is the only live app check available without starting a GUI:
  neither SBC nor AudioMon is running in this session.)

#### T-F4 `sbc_zxr_ui_parity_probe` (08 P1-04, P1-10)
- Purpose: SBC gained ZxR support but 08 found two user-visible holes:
  no Full-Range widgets and DBpro inputs exposed under AE-9 names.
- This is a **temporary source/UI probe**, not a substitute for a real
  SBC test; the permanent test belongs in `work/sbc/tests`.
- Steps (read-only):
  1. `grep -n "Full-Range" /home/darknik/work/sbc/sbcommand/*.py` →
     expect no match today.
  2. `grep -n "DBpro Rear RCA In\|DBpro Optical In\|rear_rca\|optical_in"`
     in `pages.py`/`zxr.py` → record what exists.
- Pass (probe): PASS with `absent`/`present` detail; `--strict-parity`:
  FAIL while the Full-Range widgets and the DBpro names are missing.
- Runtime <0.5 s. Proves 08 P1-04/P1-10.

#### T-F5 `audiomon_live_zxr_nodes` (08 P2-12)
- Purpose: AudioMon's ZxR taps are named `sbae9-audiomon.zxr.*`; its
  DSP/Direct detection still keys on AE-9 `Direct Mode Switch`
  (08 P2-12).
- Steps: if `pgrep -f sbae9-audiomon` is empty → SKIP `AudioMon not
  running`. Else `pw-dump` and collect node names starting
  `sbae9-audiomon.zxr.`; assert the six ZxR taps are present
  (`monitor`, `optical_out`, `wuh`, `mic`, `optical`, `line_in`).
- Pass: six prefixed nodes; if some are missing, FAIL with the list and
  the running PID. Optionally toggle `Output Select` once (Headphones →
  current) and assert the app’s log settles (needs the app’s `--log`
  file; if unknown → note only).
- Runtime <1 s. Proves 08 P2-12 (name half; the DSP/Direct-rule half
  needs a live play, T-H6/H2).

### 6.7 T-G — Privileged system-state tests (T2)

All require `sudo -n true`; else SKIP `needs passwordless sudo`.
They are **off by default**; CI runs them on a dedicated box only.

#### T-G1 `suspend_resume_state` (`--with-suspend`)
- Precondition: T-D1/T-D6 passed; `rtcwake -m mem -s 15` works.
- Steps:
  1. Snapshot all §9.1 values + `Output Select` + `Speaker Config`.
  2. `start=$(date +%s)`; `sudo rtcwake -m mem -s 15`.
  3. Wait up to 60 s for `/proc/asound/ZxR/pcm0p` and for the driver
     to report `dsp_done` (a 2 s playback succeeds).
  4. Compare the snapshot; play 2 s 48k; capture 1 s dev2.
  5. `journalctl -k --since @$start | grep -E 'ZxR:'` → no
     `routing failed`, `output routing failed`, `playback unavailable`,
     `STOPPED ANSWERING`, `mic monitor .* failed`.
- Pass: card returns ≤60 s; controls identical; both PCMs work; no
  bad journal line. `Speaker Config` may legitimately be moved by a
  currently running PipeWire stream — release it (§7.3) or ignore that
  one value with a note.
- Runtime ~45 s + 15 s asleep. Proves G-10.
- With a DBpro present, additionally assert PCMs 3/6 still exist and
  `state` shows `wakes ≥1` or unchanged `gone`.

#### T-G2 `reload_defaults` (`--with-reload`)
- Precondition: T-A7 snapshot; user warned this also reloads the AE-9
  (same module).
- Steps:
  1. `systemctl --user stop ae9-headroom.service
     sbae9-sbc-encoder.service pipewire.socket pipewire-pulse.socket
     pipewire-pulse.service pipewire.service wireplumber.service`
     (the two helper units are what `scripts/ae9-reload.sh:34` stops too)
  2. `sudo systemctl stop alsa-state`
  3. `sudo fuser -v /dev/snd/*` (expect no holder; if any, stop it or SKIP)
  4. `sudo modprobe -r snd_hda_codec_creative_ae9`
     (if EBUSY: report and SKIP)
  5. `sudo modprobe snd_hda_codec_creative_ae9`
  6. wait for `ZxR` in `/proc/asound/cards` (≤90 s)
  7. assert the T-A7 Linux defaults
  8. restore the pre-test snapshot with `amixer` writes (names are
     stable), restart `alsa-state` and the user units
- Pass: card returns; defaults exact; restore read-back exact.
- Runtime ~60–90 s. Proves G-02. Safe ordering: stop users before
  unload; start them after restore.

#### T-G3 `debugfs_route_and_pin_parity`
- Precondition: `sudo -n cat <dbg>/state` works; dbg dir is
  `/sys/kernel/debug/$(basename "$(readlink -f
  /sys/class/sound/card2/device)")` → `0000:2c:00.0` here.
- Assertions per output (values from docs/ZXR.md 400–414 and
  `seq.c:1094–1194`):
  | Output | `state:` line | `nid` | `front out` ctl | `ACM hp/C-LFE` ctl |
  |---|---|---:|---:|---:|
  | Headphones | `output Headphones` | `0x02` | `0x00000000` | `0x000000c0` |
  | Speakers 2.0 | `output Speakers` | `0x02` | `0x00000040` | `0x00000000` |
  | Speakers 5.1 | `output Speakers` | `0x02` | `0x00000040` | `0x00000040` |
  | Direct from Speakers | `output Direct Stereo` | `0x06` | `0x00000040` | `0x00000000` |
  | Direct from Headphones | `output Direct Stereo` | `0x06` | `0x00000000` | `0x000000c0` |
  Also `rear surround` `0x40` only for 4.x/5.1; `pb fmt` `0x0831` for
  2ch S32 96k.
- Pin-config parity probe (G-12): for `nid 0x0b..0x13`:
  `echo 'r 1 0x0b 0xf1c 0' | sudo tee <dbg>/cmd; sudo cat <dbg>/cmd`
  and compare with the INF table (0x0b `0x01047110`, 0x0c `0x414510f0`,
  0x0d `0x014510f0`, 0x0e `0x41c520f0`, 0x0f `0x0122711f`, 0x10
  `0x01017111`, 0x11 `0x01017114`, 0x12 `0x01a271f0`, 0x13
  `0x908700f0`). Also 0x10 presence detect for T-H5.
- Pass: route table exact (contract); pin-config rows use
  `record_parity` (likely `differs` today).
- Runtime ~5 s. Proves G-05, G-12, and the relay claim (no-op = pins
  unchanged after a redundant write, T-B5).
- Ordering (08 P2-18 / `06` P3: Windows mutes HP before front-on) is
  **not** observable from `state` (it shows only the final control
  value). The ear test T-H4 and a future write trace are the only ways
  to check it; do not claim it from this test.
- Uncertainty: the 0xc0/0x40 bit names come from the docs; the raw
  values are what matters and are stable.

### 6.8 T-H — Hardware-only (T3)

Each is marked **HARDWARE-ONLY** with a manual procedure. They must be
reported as SKIP in an unattended run, never FAIL, unless the operator
declares the rig present with `ZXR_LOOPBACK=front|all|optical|linein`.

| ID | Check | Rig | Procedure | Pass |
|---|---|---|---|---|
| T-H1 | Front RCA loop level tracking | ZxR front RCA L/R → DBpro RCA in | Set Speakers 2.0, redirect off; play 1 kHz (`zxr-51ch-test.py` tone) at Master index 18 (−72 dB) and 27 (−63 dB); capture dev6 1 s each; compare RMS | Δ ≈ 9 dB ±2; no clipping; L/R within 1 dB |
| T-H2 | Center/Sub jack + bass redirect + crossover | move cable ZxR C/Sub → DBpro RCA in | 5.1; 60 Hz LFE / 1 kHz center file; redirect off/on at XO 60/90/200; capture dev6 | tone moves off front as XO rises; expected dB per docs/ZXR.md:340–343 (±2 dB); sub path present |
| T-H3 | Rear jack levels/distance | move cable ZxR Rear L/R → DBpro RCA in | 5.1; per-rear level −12/0/+12; distance 0/100/500 cm with click train; capture dev6 | level ±12.0 ±0.5 dB; delay 2.94/14.69 ms ±0.15 ms; 220 µs base vs front |
| T-H4 | 600 Ω relay/load | headphones on ACM, low volume | Master index 18; HP; toggle ACM 600 off/on; listen | click only; level change small; no pop/stuck mute |
| T-H5 | Jack detect / speaker mute | speakers + ACM HP plug/unplug | Speakers playing quietly; plug HP; read `state` 0x10 sense; listen | Windows parity: record whether speakers mute on plug if `HeadphoneJack_MuteSpeaker` is a ZxR feature |
| T-H6 | Mic Monitor matrix | mic in ACM/rear, HP/RCA out | Mic Monitor on; speak; check both jacks × both outputs, with/without arecord, after HP→Spk→Direct→HP | audible in all DSP outputs; silent in Direct (stored); no feedback at normal Master |
| T-H7 | DBpro absent/hotplug | unplug DBpro | reboot/reload with DBpro removed: PCM 3/6 absent, other PCMs fine, journal says so; plug while running: no PCMs until reload; reload: they appear | matches docs/ZXR.md:553–566; no codec timeouts |
| T-H8 | Optical loop + receiver | TOSLINK out→in; receiver | play PCM4 1 kHz, capture dev3; play AC-3 on PCM5, capture dev3; receiver display | dev3 non-silent, stereo identity; receiver shows Dolby Digital/DTS; PCM4 still audio after |
| T-H9 | External line-in | line source → DBpro RCA in | record dev6 with a known −6 dBFS 1 kHz source; check mute | level within 1 dB, no clipping, L/R identity, mute drops ≥20 dB |
| T-H10 | Suspend with DBpro | DBpro present | open playback+dev6 capture, suspend 15 s, resume | both resume clean; `state` wakes/hotplug counters sane; no `no response` while idle |

---

## 7. Integration plan for `tests/zxr-testsuite.sh`

Constraints: keep `record`-based accounting (`R_NAME/R_STATUS/R_DETAIL`)
and the `summary()` totals; keep `--keep` (temp dir kept wholesale) and
`--dry-run`; do not change the exit-status rule (FAIL → 1).

### 7.1 New options and globals

Insertion point: `parse_args()` (lines 213–224) and the globals block
after line 142 (`declare -a READ_CONTROLS=()`).

```bash
# globals
RELEASE_PW=0; WITH_PW=0; WITH_APPS=0; WITH_SUSPEND=0; WITH_RELOAD=0
STRICT_PARITY=0; HAVE_6CH=0; HAVE_LONG=0; HAVE_PW=0; CONTROL_ONLY=0
PW_STOPPED=0; AUDIO_OK=0; SUDO_OK=0
CTL_SETTLE=${ZXR_TEST_PACE:-0.05}    # DSP queue pacing
```

```bash
# in parse_args(), before 'shift'
      --release-pipewire) RELEASE_PW=1 ;;
      --with-pipewire)    WITH_PW=1 ;;
      --with-apps)        WITH_APPS=1 ;;
      --with-suspend)     WITH_SUSPEND=1 ;;
      --with-reload)      WITH_RELOAD=1 ;;
      --strict-parity)    STRICT_PARITY=1 ;;
      --control-only)     CONTROL_ONLY=1 ;;
```

`CONTROL_ONLY=1` skips every audio section (the existing playback/mixer
audio parts included) so the T0 contract can run on a busy desktop in
~15 s. It must still record one SKIP per skipped group.

`usage()` (192–211) gets one line per option. `--release-pipewire`
prints a warning that audio stops for the duration.

### 7.2 New helpers (after `restore_all`, line 355)

Copy/adapt the proven logic from `tests/zxr-spk-test.py:110–187`:

| Helper | Behaviour |
|---|---|
| `have_cmd c` | `command -v` |
| `pace` | `sleep "$CTL_SETTLE"` |
| `ctl_cget/ival/bval/eval12` | parse `amixer cget` (integer, bool, `values=a,b`) |
| `ctl_set_checked ctrl val` | set, capture rc + stderr, read back |
| `ctl_expect_rejected ctrl val` | recorded write must have rc≠0 **and** unchanged value; touches nothing |
| `pcm_state dev dir` | status file for `dir` = `p`/`c`: `/proc/asound/ZxR/pcm${dev}${dir}/sub0/status` |
| `wait_pcm_running dev [rate]` | poll status/hw_params up to 3 s; return 1 if never RUNNING |
| `saw_underrun log` | `grep -q 'underrun occurred' "$log"` (LC_ALL=C) |
| `pcm_owners` | `fuser -v /dev/snd/pcmC2D*p /dev/snd/pcmC2D*c` → PID list for the SKIP detail |
| `audio_available` | all of `0p 0c 1p 2c 3c 4p 6c` state `closed`; warn on first busy |
| `release_pipewire` | stop user units **only if** `RELEASE_PW=1`; record what stopped |
| `restore_pipewire` | start them again (also from `cleanup`) |
| `pw_card_json` | `pactl -f json list cards` → ZxR card object |
| `pw_nodes` | `pw-dump` → ZxR nodes (executable snippet, §9.3) |
| `record_parity name win linux` | PASS “matches” / SKIP “differs …” / FAIL under `--strict-parity` |
| `journal_has pat` | `journalctl -k --since "@$T" --no-pager \| grep -q -- "$pat"` |

`audio_available` must run **after** `preflight`, not inside it (so
control tests can still run when the PCMs are busy).

### 7.3 PCM-busy gate (the critical robustness fix)

Today a live desktop makes every playback test FAIL (observed: `hw:ZxR,0`
EBUSY, PipeWire owner 2103). Add, right after `preflight` succeeds in
`main`:

```bash
AUDIO_OK=1
if ! audio_available; then
  if [ "$RELEASE_PW" -eq 1 ] && release_pipewire; then
    AUDIO_OK=1
  else
    AUDIO_OK=0
    record 'PCMs free for audio tests' SKIP \
      "held by PipeWire/PID(s): $(pcm_owners); use --release-pipewire"
  fi
else
  record 'PCMs free for audio tests' PASS
fi
```

Every audio test keeps its body but starts with:

```bash
if [ "$AUDIO_OK" -ne 1 ]; then
  record "$name" SKIP 'PCM busy (see the PCM gate)'
  return
fi
```

This preserves the PASS/FAIL result of every existing test when the
stack is idle (it adds one PASS line for the gate itself) and turns
“FAIL because GNOME is open” into an honest SKIP. It is the single
highest-value change to the suite.

`restore_pipewire` must be called from `cleanup` (1682–1699) **before**
`restore_all`, and the existing `trap cleanup EXIT INT TERM` stays.

### 7.4 Fresh-default tests vs alsa-state

`alsa-state` restores `/var/lib/alsa/asound.state` at boot, which is
why the live mixer is not at source defaults. T-A7/T-G2 must
`sudo systemctl stop alsa-state` before the reload and start it after
restoring the snapshot. In an unattended CI image without `alsa-state`
or SBC, the same test runs unchanged. Add to the plan’s CI notes.

### 7.5 Parity recording without breaking PASS/FAIL

`record_parity` (new helper) emits exactly one `record`:

| Mode | Condition | Status |
|---|---|---|
| default | equal | PASS `matches Windows` |
| default | differs | SKIP `parity-gap: Linux x, Windows y` |
| `--strict-parity` | differs | FAIL `Linux x != Windows y` |

The summary/exits stay untouched (SKIP is not failure). Grep
`parity-gap` to feed the fix wave; run with `--strict-parity` to turn
the matrix red once 08 has ranked the gap.

### 7.6 Extra WAVs

Add `generate_extra_wavs()` after `generate_wavs` (line 610) and call
it from `main` right after `generate_wavs || true` (line 1730). One new
`record 'generate control/loopback WAVs'`:

- `zxr_long_48000_S16_LE.wav` — 8 s, 2ch, 440 Hz, −26 dBFS (fade 200).
- `zxr_long_192000_S32_LE.wav` — 8 s, 2ch, 440 Hz, −26 dBFS (T-B4).
- `zxr_4s_48000_S16_LE.wav` — 4 s, 2ch, 440 Hz, −26 dBFS (T-C3).
- `zxr_6ch_<rate>_S16_LE.wav` for 44100/48000/88200/96000 — 4 s,
  silence except FL 440 Hz (or all-zero for follow tests), order
  `FL FR FC LFE RL RR`.
- `zxr_loop_48000_S16_LE.wav` — 6 s, 0.9 FS, for cable tests (reuse
  `linein_make_tone`; it already exists at 1321–1356).

Keep the existing “generate test WAVs” PASS count unchanged (the new
files are a separate test) so the WAV-count assertion at 597 stays 10.

### 7.7 Test-function insertion

One block after `optical_test` (line 1615), before `ensure_master_safe`
(1620). Bash resolves functions at call time, so grouping them here
keeps the mid-file sections untouched:

```bash
# --- control model (T0) -----------------------------------------------------
control_model_tests()      # A1 A2 A3 A4 A5 A6 A8 (+A7 under --with-reload)
# --- output / direct (T1) ---------------------------------------------------
output_state_tests()       # B1 B5 B6 B7 B8 B9
output_stream_tests()      # B2 B3 B4 (need AUDIO_OK)
# --- streams (T1) -----------------------------------------------------------
stream_matrix_tests()      # C1 C2 C3 C4 C5 C6 C7
# --- capture / DBpro (T1) ---------------------------------------------------
capture_topology_tests()   # D1 D3 D4
capture_concurrency_tests()# D2 D5 D6 D7 D8
# --- pipewire (T0/T2) -------------------------------------------------------
pipewire_tests()           # E1 always; E2 only WITH_PW; E3 optional
# --- apps (T2) --------------------------------------------------------------
apps_regression_tests()    # F1 F2 F3 F4 F5 (WITH_APPS or ZXR_TEST_APPS=1)
# --- privileged (T2) --------------------------------------------------------
suspend_resume_test()      # G1
reload_defaults_test()     # G2
debugfs_parity_test()      # G3 (no suspend; sudo -n)
```

Each top-level function must emit a `SKIP` for every test it cannot run
(no audio, no root, no flag) so the test count stays predictable.

### 7.8 Call order in `main`

Replace lines 1736–1744 (`ensure_master_safe` … `restore_all`) with:

```bash
    ensure_master_safe
    playback_dev0_tests
    playback_dev1_tests
    direct_clock_switch_test
    mixer_tests
    control_model_tests          # T0, runs with or without PCMs
    pipewire_tests               # E1 before any release; E2 only WITH_PW
    output_state_tests           # T1
    output_stream_tests          # T1
    stream_matrix_tests          # T1
    capture_topology_tests       # T1
    capture_tests                # existing
    line_in_loop_test            # existing
    optical_test                 # existing
    capture_concurrency_tests    # T1
    apps_regression_tests        # T2
    debugfs_parity_test          # T2, no suspend
    suspend_resume_test          # T2, last but one
    reload_defaults_test         # T2, last (invalidates handles)
    restore_all
```

Rationale: read-only PipeWire test first; anything that reloads the
card last; existing order otherwise preserved so the current PASS/SKIP
result is unchanged when the new flags are off.

### 7.9 Accounting, `--keep`, `--dry-run`, cleanup

- **Accounting:** every new branch calls `record` exactly once. No
  counters are hard-coded; `summary()` already derives totals from the
  arrays. About 43 new test cases (≈45 record lines incl. the PCM gate
  and the extra-WAV generator) raise the default total from 72 to
  roughly 104 PASS+SKIP; with `--with-apps` ~111, with the privileged
  tests ~114. No hard-coded totals anywhere.
- **`--keep`:** new WAVs and captures live in `$TEMP_DIR`; `cleanup`
  already keeps the whole dir. No change.
- **`--dry-run`:** the new tests are inside the `else` branch; the
  extra WAV generator sits next to `generate_wavs` and therefore also
  runs in dry-run (still “preflight + WAV generation only”). If that is
  not wanted, guard it with `[ "$DRY_RUN" -eq 0 ]`. All audio tests
  remain skipped.
- **cleanup:** add `[ "$PW_STOPPED" -eq 1 ] && restore_pipewire` before
  `restore_all`; if a privileged test is interrupted after `modprobe -r`,
  the next run’s preflight will FAIL (no card) — acceptable and
  visible, but docs must say “if the card is missing after an aborted
  reload, run `sudo modprobe snd-hda-codec-creative-ae9`”.
- **Locale:** use exit codes and `amixer cget` values only. The helper
  `journal_has` uses driver English strings, which are not localized.
- **Pacing:** `pace` after every control write that can reach the DSP
  (FX, EQ bands, speaker tuning). Add `pace` to the existing
  `eq_preset_test` loop (currently unpaced, 11 presets × 11 writes) and
  between the five `Speaker Config` items, to close the queue-full risk
  described in `docs/ZXR.md:301–306`.

### 7.10 Suggested test-name prefixes

`control:`, `output:`, `stream:`, `capture:`, `pw:`, `apps:`,
`priv:`, plus the existing `mixer:`/`playback`/`clock switch`/`line-in`.
This keeps `grep '^  \[FAIL\]'` output readable and lets CI classify.

---

## 8. Execution tiers, runtime, CI

| Tier | Invocation | Tests | Runtime (est.) | Needs |
|---|---|---|---:|---|
| Smoke, no PCM | `./zxr-testsuite.sh --dry-run` | 12 | ~2 s | card + mixer |
| Control-only | `ZXR_CONTROL_ONLY=1 ./zxr-testsuite.sh` (proposed) | T0 | ~15 s | card |
| Default | `./zxr-testsuite.sh` | 72 + T0/T1 | ~7 min | card, PCMs free |
| Default, live desktop | `./zxr-testsuite.sh --release-pipewire` | 72 + T0/T1 | ~7 min | card, no other audio users |
| Full local | `./zxr-testsuite.sh --release-pipewire --with-pipewire --with-apps` | +E2/E3/F* | ~9 min | + PipeWire, app repos |
| Privileged | `… --with-suspend --with-reload` | +G1/G2 | ~12 min | passwordless sudo |
| Hardware rig | `ZXR_LOOPBACK=all ./zxr-testsuite.sh` + manual H* | +H1–H10 | ~30 min | cables/receiver/mics |

CI suggestion: one job per tier; the control-only job is cheap and
catches control-surface regressions on every commit. The app gates (F1,
F2) belong in the SBC/AudioMon CI too, so a driver change cannot land
with a broken app model.

---

## 9. Appendix

### 9.1 Expected MIXER inventory (63 elements, live 2026-12-05)

“TLV” = `dBscale-min,step`; “items” only for enums. Short names are the
`amixer scontrols` names the existing helpers use.

| # | Full element name | Type | Count | Min..Max | TLV / items | Source default | Short |
|---:|---|---|---:|---|---|---|---|
| 1 | Master Playback Volume | INT | 2 | 0..90 | −90, 1 dB | 54 | Master |
| 2 | Mic Gain Capture Volume | INT | 1 | 0..3 | 0, 10 dB | 1 | Mic Gain |
| 3 | Capture Volume | INT | 2 | 0..99 | −90, 1 dB | 99 | Capture (merged) |
| 4 | Capture Switch | BOOL | 1 | — | — | on | Capture (merged) |
| 5 | Rear RCA In Mute Switch | BOOL | 1 | — | — | on | Rear RCA In Mute |
| 6 | ACM 600 Ohm Gain | BOOL | 1 | — | — | off | ACM 600 Ohm Gain |
| 7 | Mic Monitor Playback Switch | BOOL | 1 | — | — | off | Mic Monitor |
| 8 | Output Select | ENUM | 1 | — | Headphones, Speakers, Direct Stereo | Headphones | Output Select |
| 9 | Direct Output | ENUM | 1 | — | Headphones, Speakers | — (reads Speakers) | Direct Output |
| 10 | Speaker Config | ENUM | 1 | — | 2.0, 2.1, 4.0, 4.1, 5.1 | 2.0 | Speaker Config |
| 11 | EQ Preset | ENUM | 1 | — | Flat, Acoustic, Classical, Country, Dance, Jazz, New Age, Pop, Rock, Vocal, Custom | Flat | EQ Preset |
| 12 | EQ Switch | BOOL | 1 | — | — | off | EQ |
| 13–23 | EQ Pre-gain Volume, EQ 31/62/125/250/500 Hz, 1/2/4/8/16 kHz Volume | INT | 1 | −120..120 | −12, 0.1 dB | 0 | EQ … |
| 24 | SBX Switch | BOOL | 1 | — | — | off | SBX |
| 25 | FX Surround Switch | BOOL | 1 | — | — | on | FX Surround (merged) |
| 26 | FX Surround Volume | INT | 1 | 0..100 | — | 67 | FX Surround |
| 27 | FX Crystalizer Switch | BOOL | 1 | — | — | on | FX Crystalizer |
| 28 | FX Crystalizer Volume | INT | 1 | 0..100 | — | 65 | FX Crystalizer |
| 29 | FX Dialog Plus Switch | BOOL | 1 | — | — | off | FX Dialog Plus |
| 30 | FX Dialog Plus Volume | INT | 1 | 0..100 | — | 50 | FX Dialog Plus |
| 31 | FX Smart Volume Switch | BOOL | 1 | — | — | on | FX Smart Volume |
| 32 | FX Smart Volume Volume | INT | 1 | 0..100 | — | 74 | FX Smart Volume |
| 33 | FX Smart Volume Mode | ENUM | 1 | — | Normal, Loud, Night | Normal | FX Smart Volume Mode |
| 34 | FX Bass Switch | BOOL | 1 | — | — | off | FX Bass |
| 35 | FX Bass Volume | INT | 1 | 0..100 | — | 10 | FX Bass |
| 36 | FX Bass Crossover (10 Hz) | INT | 1 | 1..100 | — | 8 (=80 Hz) | FX Bass Crossover (10 Hz) |
| 37 | Scout Mode | BOOL | 1 | — | — | off | Scout Mode |
| 38 | Enable InFX Capture Switch | BOOL | 1 | — | — | off | Enable InFX |
| 39 | Noise Reduction Capture Switch | BOOL | 1 | — | — | off | Noise Reduction |
| 40 | Noise Reduction Capture Volume | INT | 1 | 0..100 | — | 10 | Noise Reduction |
| 41 | Acoustic Echo Cancellation Capture Switch | BOOL | 1 | — | — | off | Acoustic Echo Cancellation |
| 42 | Mic Smart Volume Capture Switch | BOOL | 1 | — | — | off | Mic Smart Volume |
| 43 | Mic Smart Volume Capture Volume | INT | 1 | 0..100 | — | 74 | Mic Smart Volume |
| 44 | Voice Focus Capture Switch | BOOL | 1 | — | — | off | Voice Focus |
| 45 | Voice Focus Capture Volume | INT | 1 | 20..180 | — | 20 | Voice Focus |
| 46 | Voice Morphing Capture Switch | BOOL | 1 | — | — | off | Voice Morphing |
| 47 | Voice Morphing Preset Capture Enum | ENUM | 1 | — | 18: Neutral … Robot | Neutral | Voice Morphing Preset |
| 48–53 | Speaker Level {Front L, Front R, Center, Sub, Rear L, Rear R} Volume | INT | 1 | −12..12 | −12, 1 dB | 0 | Speaker Level … |
| 54–59 | Speaker Distance {Front L, Front R, Center, Sub, Rear L, Rear R} | INT | 1 | 0..500 | — | 0 | Speaker Distance … |
| 60 | Bass Redirect Switch | BOOL | 1 | — | — | off | Bass Redirect |
| 61 | Bass Redirect Crossover | INT | 1 | 10..1000, step 10 | — | 90 | Bass Redirect Crossover |
| 62 | Full-Range Front Speakers | BOOL | 1 | — | — | on | Full-Range Front Speakers |
| 63 | Full-Range Rear Speakers | BOOL | 1 | — | — | on | Full-Range Rear Speakers |

Plus `iface=PCM`: Playback Channel Map (`pcm0p`, 6 values, FL/FR and
5.1 maps), `IEC958 Playback Con Mask`/`Default` (device 4,
AES0=0x06/0x04), and `iface=CARD` `Card Model` = “Sound Blaster ZxR”.

Defaults are `zxr_bringup` (core.c:1611–1618), `zxr_outfx_init`
(outfx.c:188–205) and `zxr_infx_defaults` (infx.c:15–21); ranges are
`zxr_outfx_ranges` (outfx.c:172–186) and `zxr_infx_range`
(infx.c:180–201). The live card differs because `alsa-state` replayed
an older snapshot — hence T-A7 must stop it.

### 9.2 Windows evidence index

| Claim | File : line/symbol |
|---|---|
| ZxR pin config, GPIO map | `ctHda.inf` 2014 `:733–750`, 2020 `:733–811` |
| `HPLoad_SelPin=GPIO1` | 2014 `:803`, 2020 `:803` |
| ZxR `MultichannelBasicRatesOnly=2`, `SpeakerConfigAttrib=0x4B`, `PcHMicGain=0x0c` | 2020 `:930–932` |
| `CalibDelay CSubLR/RearLR=0xDC` (220 µs) | 2020 `:935–936` |
| Volume defaults (mic +30 dB boost, +3 dB volume, line-in unmuted ≈0 dB) | 2020 `:940–957` |
| 6ch/48 kHz speaker endpoint; `FullRangeSpeaker=0x8` | 2020 `:971–973` |
| `HeadphoneAlwaysDual=1` | 2020 `:753` |
| DirectOut endpoint 2ch/192k, no APO | 2020 `:967–978` |
| `RetainHeadphoneLoadSetting`, `HeadphoneLoadSelect`, `HeadphoneJack_MuteSpeaker`, `OptimizeHP`, `HeadphoneJack_OptimizeHP` | `Interop.CtSndCr.dll` symbol table |
| `*_Invert`, `*_Delay`, `*_Level`, `CenterEQ`, `MaxSpeakerDistance`, `SubwooferBoost`, per-pair speaker size | same DLL, `eParamSpeakerCalibrator_*`, `eParamBassManagement_*` |
| SBX/THX/VIP masters, `FeaturesLastState` | same DLL, `eParamEfxMasterControl_*` |
| EQ preset/bands/preamp, 10 bands | same DLL, `eParamGraphicEQ_*` |
| effect level model 0..1 | `Profile/*.xml` (`level="0.32"`, `cross_freq="80"`) |
| 600 Ω headphone amp, two ACM jacks | CD `Manual/English` text, p. “ACM / 600 ohm headphone amplifier” |
| control panel version 2.15.4.0 | `findings/01` §3.2 |

### 9.3 PipeWire detection snippet (locale-safe)

```bash
# card node (pactl JSON; keys are not localized; 2>/dev/null drops the
# "Invalid non-ASCII character" noise from localized descriptions)
pactl -f json list cards 2>/dev/null | python3 -c '
import json,sys
for c in json.load(sys.stdin):
    p=c.get("properties",{})
    if p.get("alsa.id")=="ZxR":
        print(c["name"], c.get("active_profile",""))
'
# nodes by alsa.id
pw-dump 2>/dev/null | python3 -c '
import json,sys
for o in json.load(sys.stdin):
    p=(o.get("info") or {}).get("props") or {}
    if p.get("alsa.id")=="ZxR":
        print(o.get("type","").rsplit(":",1)[-1], p.get("media.class"),
              p.get("node.name") or p.get("device.name"), p.get("alsa.device"))
'
```

Expected output is in §1.

### 9.4 Commands that are explicitly **not** allowed unattended

- `modprobe -r snd_hda_codec_creative_ae9` (also unbinds the AE-9) —
  only `--with-reload`.
- `rtcwake -m mem` / `echo mem > /sys/power/state` — only
  `--with-suspend`.
- `systemctl --user stop pipewire…` — only `--release-pipewire`, and
  it must be restored in `cleanup`.
- Anything that writes `Output Select` while a >96 kHz stream is open
  *other than* the T-B4 guard test.
- `pactl set-card-profile … off` — never.

### 9.5 Uncertainty register

| # | Uncertain | Impact | Resolution |
|---|---|---|---|
| U1 | Windows “stream keeps running” on output switch | T-B2 strict mode | 07/05: confirm from APO/KS switching; docs are the only Linux claim |
| U2 | `HeadphoneAlwaysDual=1` semantics (dual HP+RCA?) | G-14 probes, T-H5 | 03/05: trace `ctHda.sys` consumer of the key |
| U3 | `RetainHeadphoneLoadSetting` default/behaviour | T-B7 parity | 05: panel resource strings (BAML) |
| U4 | Windows default Output Select / Speaker Config | T-A7 probe | 05/02: default endpoint + `LastSpeaker*` |
| U5 | `MultichannelBasicRatesOnly=2` meaning | T-C2 | 07: endpoint formats |
| U6 | Per-channel invert is a ZxR UI feature, not generic | G-01 | 05: which `SpeakerCalibrator` controls the ZxR page shows |
| U7 | Pin sense/jack detect on ZxR 0x10 | T-H5 | hardware: plug test + `state` |
| U8 | Exact amixer EBUSY errno mapping | all rejection tests | use rc + unchanged state (already designed) |
| U9 | 72-test baseline arithmetic | totals | static count = 72 (30 mixer); orchestrator’s runtime count is authoritative |
| U10 | DBpro currently attached but cable state unknown | T-H1/H8 | signal detection → SKIP today |
| U11 | `Direct Output = Headphones` is a Linux extension, not Windows parity (`06` P7) | T-B1/B3/B6 are regression-only for that origin | keep unless parity requires hiding it |

— end of report —
