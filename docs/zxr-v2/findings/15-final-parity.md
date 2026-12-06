# 15 — Final ZxR Windows-parity status (wave 7)

Owner: wave-7 agent M. Analysis/docs only: no code, module, mixer or hardware
write was performed. Basis: findings `00`–`14`, `TASKS.md`, `CHANGELOG.md`,
`docs/ZXR.md`, plus read-only inspection of the driver and tests at
`6121db2`.

Status: **this file supersedes `08-gap-matrix.md`** as the current parity
record. `08` stays as the wave-1 evidence trail and stable ID registry; its
per-row history is not repeated here. Confidence tags are the `08`
convention: **[E]** observed in a file/binary, **[D]** derived from a shown
decode, **[?]** needs a live trace or A/B.

---

## 1. Verdict

The objective was "100% like Windows". At this commit:

| Bucket | Count | Meaning |
| --- | ---: | --- |
| Closed | **19** | Implemented, with a committed test and/or captured hardware output. |
| Open — mandated evidence items | **9** | Cannot be closed with the evidence in hand; listed in §4.1. |
| Open — residual verification/cleanup | **6** | Real but narrower than the nine; listed in §4.2. |
| Excluded from the denominator | 6 | Windows APIs/branding/hardware that are not ZxR behaviors; §5. |

There is **no known audio-loss or crash gap** on the default path. The
default firmware (`ctefx.bin`) and the processed/Direct routes are the
verified configuration. The one high-risk area is the **opt-in** Windows
firmware audio ABI, which is isolated behind `zxr_winfw=1` and does not
affect the default.

Final wave 8/9 update (2026-12-06): R2 (6ch 88.2/96k) is **closed** by a
hardware rate check; **Master Playback Switch** and profile Mic EQ/polarity
are implemented (SBC `dffd6ea`/`f5c445f`, AudioMon `1d47bd5`); DBpro rates
(44.1/48/88.2/96) are implemented and advertised, with the matching-source
lock still pending (O8). Final gates: acceptance **287 PASS / 0 FAIL / 14
SKIP**, strict suite **79 PASS / 0 FAIL / 3 SKIP**. Buckets are now
**19 closed / 9 mandated / 6 residual**.

The headline "every feature the hardware has" is met for the closed rows.
Literal "100% like Windows" cannot be claimed until the nine mandated items
in §4.1 have a trace/log or an explicit, signed exclusion; §6 defines the
gate.

---

## 2. What "100% like Windows" means here

The ZxR is a PCM card driven by a Windows kernel miniport plus a user-mode
control panel. Some Windows features are not card behaviors:

* ASIO, DirectSound/ALchemy and EAX are Windows APIs or user-mode wrappers.
* Dolby Digital Live / DTS Connect branding is a license, not a bitstream.
* DSD, 32 headphone profiles, LED, THX/Karaoke/7.1 are not ZxR hardware.

Therefore the parity target used below is:

> Every ZxR hardware/DSP behavior and every evidence-backed Windows panel
> control is reproduced on Linux, with a committed test or captured output,
> or is recorded as a deliberate divergence with a reason.

"100%" is reached when §3 stays green, §4 is empty or its rows have a signed
exclusion, and the §6 gates pass. It is **not** reached by matching Windows
API names or licensed logos.

---

## 3. Closed features

Each row has Windows evidence, current Linux behavior, the verification
evidence (commit and/or test/hardware run), and the residual risk that is
tracked elsewhere.

| Feature | Windows evidence | Current Linux status | Verification evidence | State | Remaining risk |
| --- | --- | --- | --- | --- | --- |
| **C1. 5.1 stream + Speaker Config** | Speaker endpoint 6 ch/48 k, mask `0x3F` = FL FR FC LFE RL RR; `SpeakerMode`; DSP `0x80/0x04` values (`02` §3.8, `07` §2.2) | PCM 0 plays 6 ch at 48 k in Windows order; `Speaker Config` 2.0/2.1/4.0/4.1/5.1; a 6-ch stream selects 5.1 after ~1.5 s, a 2-ch stream 2.1, 4.x stays | `0c35262`, `892392a`, `4e289da`, `5c8acb8`; six-channel playback measured (CHANGELOG); SBC switch; strict suite 79/0/3 | **Closed** | 6-ch 88.2/96 k advertised but only 48 k measured (R2); rear/sub jacks not looped |
| **C2. Direct Stereo + Direct Output** | Direct endpoint 192 k stereo; `DirectOut` names/mask (`ctHda.inf:975-982,1241-1242`, `07` §3.1) | `Output Select=Direct Stereo` uses PCM 0 / raw PCM 1; `Direct Output` switches Headphones/RCA inside Direct without leaving it; 44.1–192 k | `6796522`, `0067958`, `331d412`; ACM and front-RCA Direct measured (CHANGELOG); strict suite | **Closed** | Pin 0 external-DAC reset is deliberately not re-added (R6) |
| **C3. 600 Ω persistence** | GPIO 1 `HPLoad_Sel` relay; `RetainHeadphoneLoadSetting` / "always high" panel strings (`06` §4.3, `02` §3.5) | `ACM 600 Ohm Gain` records the request; survives Speakers↔Headphones and suspend/resume; relay only driven in the HP path; off stays off; clip is normal | `c627b95`, `c977c30`, `331d412`, `0067958`; wave-2 hardware "request survives Speakers→Headphones"; strict suite | **Closed** | No Windows A/B of the exact post-resume policy |
| **C4. Pin configurations** | INF `Config_0B..13`; `SET_CONFIG_DEFAULT` `0x71c..0x71f` (`02` §3.1, `03` §5.3) | Nine pin-config defaults written and read back with `GET_CONFIG_DEFAULT`; re-applied after the DSP firmware load so they are not overwritten | `84b5c7d`, `b4bf3a4`; hardware: all 9 match the INF after post-DSP re-apply (TASKS wave 2) | **Closed** | — |
| **C5. GPIO 4 / 192 k range select** | `ExternalDAC_192KSR_SelPin=0x00010004`; `0x104` at 192 k, `0x004` at 96 k (`06` §4.4, `14-win-firmware` §1.7) | GPIO 4 driven after a successful Direct clock write; external-DAC reset pin 0 is not pulsed | `84b5c7d`; hardware: 192 k `r2 0x320 = 0x104`, `aplay` rc 0; strict suite | **Closed** | Windows also pulses pin 0; Linux works without it and has no capture (R6) |
| **C6. Direct exit above 96 k** | Panel/endpoint renegotiates or restarts the audio engine; no `-EBUSY` (`07` §3.5) | `Output Select` stops the Direct stream (XRUN), tears down the route, switches 192→96 k, completes the output change; app reopens at 96 k | `f2e7965`, `41a4438`; `tests/zxr-v4-direct-exit.sh` 25 PASS/0 FAIL/2 SKIP | **Closed** | — |
| **C7. What U Hear 6 ch** | Encoder forces WUH to 6 ch/48 k; real DSP capture, not an APO upmix (`07` §4.2, `11-wuh-6ch`) | PCM 2 accepts 2 or 6 ch at 48 k S32; FL FR FC LFE RL RR; page-bounded periods; 4 ch rejected | `d6d32bc`, `d57cf77`; six per-channel tones (300/500/700/50/900/1100 Hz) captured discrete; `tests/zxr-v3-wuh.sh` PASS | **Closed** | — |
| **C8. Jack presence** | `GET_PIN_SENSE 0xf09`; `HeadphoneMuteSpeaker` default 0, `HeadphoneAlwaysDual=1`; Windows default does not auto-mute/switch (`06` §4.5) | Read-only `Headphone Jack` from ACM pin sense with 3-sample debounce; debugfs `jack`; routing is untouched | `f80137f`; `tests/zxr-v4-jack.sh` 11 PASS/0 FAIL/1 SKIP | **Closed** | Auto-switch policy is opt-in on Windows too; not implemented as a Linux policy |
| **C9. Monitor / sub / Speaker EQ controls** | `Mic Monitoring Volume`, `sldrMicMonitoring`; Bass Management `Subwoofer Gain`; `SpeakerEQ_Enable`/`ByPassGain` (`05` §4.2, `12-v4-controls`) | `Mic Monitor Playback Volume` 0..100; `Bass Redirect Sub Boost Switch` (`0x96/0x1e`); `Speaker EQ Switch` (`0x96/0x1f` bypass/enable) | `dd8a7dc`; `tests/zxr-v4-controls.sh` 14 PASS/0 FAIL; strict suite | **Closed** | Midpoint is a documented driver scale (R7); Windows speaker-type curves are absent (R1) |
| **C10. Mic EQ 8 bands** | `EfxVIP_MicEQ` feature `0x20000040`; `0x95/0x13` enable, `0x95/0x14..0x1b` gains (`13` §3.1) | `Mic EQ Capture Switch` plus `Mic EQ Band 0..7 Capture Volume`, −12.0..+12.0 dB in 0.1 dB; InFX-gated; applied at prepare or live; survives resume | `42ebace`; Mic EQ 38/38 in acceptance; `tests/zxr-v6-miceq.sh` | **Closed** | Centre/width not exposed (O3); no hardware listening curve yet |
| **C11. Speaker polarity** | `0x96/0x29..0x2e`, six speakers in FL FR FC LFE RL RR order; `SpeakerCalibrator` invert params 9–14 (`13` §3.3, `14-v6-pol` §1) | Six `Speaker Polarity Invert … Switch`, default normal, sent inside the `0x96/0x3a` mute after levels and before delays | `89b24e1`; polarity 27/27 in acceptance; `tests/zxr-v6-pol.sh` | **Closed** | Payload 0.0/1.0 is derived, not traced (O4) |
| **C12. PMR1 bit 4 (PDSNS)** | ZxR INF `PMR1_PDSNS=1`, `PMR1_SNSP` unset; read-modify-write bit 4 only (`03` §6.5, `13` §3.6) | `zxr_pmr1()` reads `0x18b030`, sets bit 4, preserves bit 3, logs old→new; called after codec reset at bring-up | `89b24e1`; hardware log `ZxR: PMR1 0x18b030 0x30 -> 0x30 (PDSNS)`, bit 4 already set | **Closed** | No A/B of the analog/power effect |
| **C13. DDL-style bridge** | 6-ch WUH → licensed `CTDDLEnc`/`CTDTSIEn` → IEC 61937 S/PDIF (`07` §4.2, `01` §3.4) | User-space `zxr-ddl-bridge`: `hw:ZxR,2` 6 ch → FFmpeg `ac3`/`dca` → `hw:ZxR,5`; installed/removable; optional user unit | `802e225`, `41524a4`; offline 22 PASS/0 FAIL; live PCM 2→PCM 5 both RUNNING; acceptance runner | **Closed** | Receiver not observed (O7); not licensed DDL/DTS (O5); ~56–77 ms added latency |
| **C14. SBC / AudioMon UI** | Windows panel pages: speaker setup, mic EQ, polarity, output/Direct, jack, DDL toggle | SBC: 5.1 stream, speaker tuning, Full-Range, DBpro inputs, Mic EQ, polarity, monitor, sub boost, Speaker EQ, jack, DDL toggle. AudioMon: 6-ch WUH, jack, new controls, ZxR naming | SBC `da11513`, `e94ec43`, `b840e43`, `37312e0` (579 tests); AudioMon `30e883b`, `382ecb8` (147 tests) | **Closed** | Windows-only conveniences remain (R5) |
| **C15. Codec defaults / bass management** | `FullRangeSpeaker=0x8` (only LFE); mic `+3.0` dB, boost `+30.0`; `PortA10KOhmLoad=1`, no Port D (`02` §3.2/§3.7, `03` §6.4) | Full-Range off/off, capture +3 dB, mic +30 dB, Port D 10 kΩ flag dropped; bass redirect/crossover defaults match | `84b5c7d`; fresh bind measured Full-Range 0/0, Capture 93/93, Mic Gain 3; strict suite | **Closed** | Full Windows first-boot layout comparison is R3 |
| **C16. Low-latency periods** | ASIO 64/128/256 frames, KS 4–96 k (`07` §5.1) | Page-bounded periods 256 B..4 KiB, 2..32 periods, 128 KiB ring, BDL 64; stereo and 5.1 | `4967a29`, `d57cf77`; `tests/zxr-v3-latency.sh` 41 PASS/0 FAIL | **Closed** | Not identical to ASIO buffer semantics (no ASIO on Linux) |
| **C17. Windows firmware selector/load path** | ZxR row 0 `90ba1de2…` + 432-byte overlay `ecc0740b…`; handshake `0x0c` 3→4→5 (`11-firmware-selector`, `14-win-firmware` §1) | Extractor plus opt-in `zxr_winfw=1` loader with rollback; default remains `ctefx.bin`; handshake and `0x3f3b4=0x04000086` observed | `1ff46f6`, `2acc1de`; wave-4 opt-in run handshake OK | **Closed** | The opt-in image is silent until O1 is fixed; default path unaffected |
| **C18. Install / boot wiring** | Driver-store/service/firmware-update flow (`10-install-model`) | `dkms-install.sh` writes the ZxR `zxr=<BDF>` modprobe override, both udev rules, PipeWire config/path, dracut omit and early-load file; `--check`, `--dry-run`, exact `--remove` | `27cecc3`; `--check`/dry-run pass; TASKS wave 2 | **Closed** | Clean-machine and distro coverage remain operational testing |

---

## 4. Open items

### 4.1 Mandated evidence items

These are the nine rows that still prevent a literal "100% like Windows"
claim. Each needs a captured Windows trace and/or a hardware run.

| # | Feature | Windows evidence | Current Linux status | Missing evidence / next test | State | Risk |
| --- | --- | --- | --- | --- | --- | --- |
| **O1** | Windows firmware audio ABI | Post-load `0x96/0x3c=0`, `0x31/0=0x40000000`; `0x18b008` bit-3 set/clear pulse at stream start and clear at stop; `0x96/0x3a` mute is user-mode (`14-win-firmware` §1.1/§1.6) | `zxr_winfw=1` downloads `90ba1de2` + overlay, handshakes, then WUH RMS 0; explicit route, DAC2PORT, Direct path and mute values match Windows; default `ctefx.bin` is unaffected | Hardware stages in `14-win-firmware` §5: (1) read-only baseline `0x18b008`/route/mute; (2) pulse `0x18b008` bit 3; (3) send `0x96/0x3c=0` and `0x31/0=0x40000000`, force `0x96/0x3a=0`; (4) route readback and, only as a diagnostic, the AE-9 tail. Then 10 cold boots + one resume | **Open** | High for the opt-in path, zero for default; a wrong write can wedge the DSP until reload/power-cycle. **Tested 2026-12-06:** `0x18b008` pulse + `0x96/0x3c=0` + `0x31/0=0x40000000` + forced `0x96/0x3a=0` still gave WUH RMS 0 (default 161826489); the image/router boot state differs, so a Windows boot/SCP trace or full init-tail port is required. |
| **O2** | CenterEQ value encoding | `0x96/0x20`, SpeakerCalibrator param 0 `CenterEQ`; panel "Front Center Channel Position" (`13` §3.5) | Command known; no control and no write. `zxr_speaker_tuning()` carries a gap comment; the test asserts no guessed name exists | One Windows SCP trace of the Above/Below selection, recording whether the payload is `0/1`, a reversed pair, an index or a signed offset; then an A/B tone test | **Open** | Guessing could invert or mis-filter the centre channel |
| **O3** | Mic EQ centre frequency / width | `0x95/0x1c..0x23` (Hz) and `0x95/0x24..0x2b` (octaves/Q undecoded); marked `[D]`, no range/default (`13` §3.1, `14-miceq` §4) | Eight gains are live (C10); centre/width are left at firmware defaults; no controls, no writes | Trace the Windows panel moving each centre/width slider (units, limits, defaults); then add the 16 values with the observed TLV and a listening test | **Open** | Exposing guessed units would mis-tune the mic EQ |
| **O4** | Polarity payload trace | Six positions `0x96/0x29..0x2e` are `[E]/[D]`; payload `0.0/1.0` is `[D]` from the SpeakerCalibrator invert flag (`14-v6-pol` §1) | Six switches exist and are sent (C11); default normal | One Windows SCP trace while toggling "Invert speaker polarity", plus an audible/loopback polarity check on one speaker | **Open** | If Windows sends a signed gain instead of 0/1, the command positions stay but the value is wrong |
| **O5** | Licensed Dolby Digital Live / DTS Connect branding | `CTDDLEnc.dll` 3.1.5.0 / `CTDTSIEn.dll` 3.2.0.0; paid licensing APOs (`01` §3.4) | Free FFmpeg AC-3/DTS bridge only; no Creative encoder, no certification, no Dolby/DTS claim | None technically possible. Requires a license and a certified encoder; must stay an explicit exclusion | **Open — impossible on Linux** | Legal/branding only; the bitstream path is closed (C13) |
| **O6** | ASIO / ALchemy / EAX | `CtHdAs64.DLL` (ASIO 2–100 ms); ALchemy DirectSound→OpenAL; hardware EAX is not a ZxR feature (`07` §5, `08` §7) | ALSA/JACK/PipeWire provide the native path; no ASIO/ALchemy/EAX compatibility layer | None as a driver feature. ASIO needs a Windows COM/KS host; ALchemy/EAX are Windows user-mode. Keep as an explicit exclusion; JACK/PipeWire are the Linux equivalents | **Open — impossible as native driver parity** | User-visible only if a Windows-only app assumes ASIO/EAX |
| **O7** | Receiver indication | Windows DDL/DTS receivers show Dolby Digital/DTS on the S/PDIF link (`07` §4.2) | DDL bridge opens PCM 2 and PCM 5 and both show RUNNING with an AC-3 640k stream; no receiver was attached | Connect an AC-3/DTS receiver to the DBpro optical output; play 5.1; record the receiver's indicator and, in parallel, capture PCM 3 for a valid IEC 61937 stream | **Open** | The bitstream is proven offline; the last mile (optical level/framing/receiver) is unproven |
| **O8** | DBpro inputs 48 k only | Manual/panel: recording and S/PDIF-in up to 96 k; the same ADC on the AE-9 accepts 44.1–192 k (`07` §2.4, `08` P2-07) | PCM 3/6 now advertise 44.1/48/88.2/96 k from the converter `AC_PAR_PCM` (`16-dbpro-rates.md`; `creative_ae9_pcm.c` `zxr_xcaps`); 48 k remains the Windows endpoint default | One hardware rate sweep with `tests/zxr-v8-dbpro-rates.sh` at 44.1/88.2/96 k with a matching TOSLINK/RCA source; confirm lock, pitch and L/R | **Open — code/evidence done, hardware lock pending** | Only the live rate sweep remains; 48 k unchanged |
| **O9** | Suspend/resume edge cases | Windows power keys, endpoint restore and service re-sync (`02` §6, `03` §5.4) | 600 Ω, pin configs, PMR1 and Mic EQ are re-applied on bring-up; DBpro wake/retry exists; no full matrix has been run | One suspend/resume run in each state: Headphones/Speakers/Direct, 600 Ω on/off, DBpro present/asleep/removed, jack plugged/unplugged, DDL bridge active; compare mixer, pin state, PMR1 log, audio and DBpro counters | **Open** | A resume edge can leave a relay, route or DBpro in the wrong state until reload |

### 4.2 Residual verification / cleanup

These are real but narrower than §4.1. They do not block the audio path; they
must be closed or accepted as documented divergences for a clean 100% claim.

| # | Item | Current status | Missing evidence / action | State |
| --- | --- | --- | --- | --- |
| **R1** | Speaker EQ "Fine-tuned for" curves | Only the `0x96/0x1f` bypass/enable bit is exposed (C9). `SoundCorePresets` has no SpeakerEQ block and no per-type curve table was extracted (`12-v4-controls` §1.3) | Capture the Windows APO/driver curve payloads for Headphones/Built-in/External, or record the feature as unavailable. Do not invent curves | Open — Windows data missing |
| **R2** | 6-ch 88.2/96 k | Advertised by the rate rules; only 48 k measured. Windows `MultichannelBasicRatesOnly=2` and the 6-ch endpoint suggest 44.1/48 only (`08` P1-12) | **Closed 2026-12-06:** 6ch raw playback ran at both rates and `/proc/asound/ZxR/pcm0p/sub0/hw_params` reported `channels: 6, rate: 88200/96000`; no per-channel loopback (cable) but the converter/route locked. | Closed — hardware verified |
| **R3** | Fresh Windows default output/layout | Linux fresh bind is Headphones + 2.0; Windows fresh is most likely Speakers/5.1 but was never read from a clean install (`08` P1-09) | Read `Output Select`, `Speaker Config` and Master volume on a clean Windows install; change only with that evidence | Open — Windows install needed |
| **R4** | Rear RCA mute name/polarity | `Rear RCA In Mute Switch` reads `on = unmuted` because it stores the input-enable state; the name still says "Mute" (`08` P2-08, `creative_zxr_core.c:1735-1784`) | Rename to `Rear RCA In Enable Switch` or invert get/put; add a mixer contract test. Cosmetic/UX, not audio loss | Open — known fix |
| **R5** | Windows panel conveniences | **Master Playback Switch** (wave 8, `tests/zxr-v8-master.sh` 18/18) and **profile Mic EQ/polarity** (SBC `f5c445f`) are implemented. Global hotkeys and DTS Neo:PC/DRC remain; NeoPC/DRC need a libavcodec feature. | Add hotkeys if the SBC keybinding model can carry them; keep NeoPC/DRC as documented exclusions | Partially closed — hotkeys/NeoPC/DRC open |
| **R6** | Unproven boot/power sequences | Direct pin 0 reset is deliberately not re-added; ctHDb's longer init table and default GPIO persistence are not replayed; no measured defect (`03` §7, `06` §4.4, `08` P2-05/06) | Capture Windows boot verbs and GPIO defaults, then A/B one board; keep the current working path as fallback. Do not replay blindly | Open — Windows trace |
| **R7** | Mic Monitor midpoint | Only the two DSP endpoints (full mix / off) are proven; 0..100 is a linear driver scale (`12-v4-controls` §1.1) | A/B 100/50/0 with a mic and headphones; if a Windows capture of the endpoint monitor control exists, map it and replace the linear scale | Open — hardware/Windows |

---

## 5. Excluded from the denominator

These are not ZxR hardware behaviors or cannot exist on Linux. They are
listed so "100%" is not silently inflated.

| Item | Why it is excluded |
| --- | --- |
| Dolby/DTS certification, logos, "Dolby Digital Live" naming | Licensed branding; the bridge (C13) makes the same bitstream without a license claim |
| ASIO, ALchemy, EAX | Windows APIs/user-mode wrappers; Linux uses ALSA/JACK/PipeWire |
| Native DSD | ZxR DACs are PCM-only (PCM1794A/PCM1798); DBpro optical stops at 96 k |
| 32 SB Command headphone profiles, LED/lighting, THX/Karaoke/7.1, CMSS3D | Not ZxR hardware/features |
| Windows `MSSpeakerSync`/`CtHdaSvc` multi-endpoint service | Windows architecture; Linux has one card/clock |
| `\GPDHDA` raw-verb/DSP-load IOCTL | Deliberately not exposed; read-only debugfs covers diagnostics |

These remain open in §4.1 only where the mission requires an explicit
"impossible" mark (O5, O6); they do not count as fixable parity work.

---

## 6. Definition of done

### 6.1 Gates that must pass for 100%

A release can claim the objective only when all of the following are true.

1. **Build and style.** Module builds against the target kernel; `checkpatch`
   reports 0 errors/0 warnings; no new warnings.
2. **Fresh bind.** With userspace restore neutralised: Full-Range off/off,
   Capture +3 dB, Mic Gain +30 dB, Headphones, 2.0, 9/9 pin configs match the
   INF, PMR1 bit 4 set, no mixer/HDA readback warnings.
3. **Driver suite.** `tests/zxr-testsuite.sh --release-pipewire
   --with-reload --strict-parity` has **0 FAIL** (current baseline 79 PASS,
   0 FAIL, 3 SKIP; the two hardware SKIPs — AE-9-only mic monitor and the
   line-in cable — are explained, not hidden).
4. **Acceptance.** `tests/zxr-acceptance.sh --with-hardware
   --release-pipewire` has **0 FAIL** (current baseline 284 checks PASS,
   0 FAIL, 14 SKIP; steps 12/12).
5. **UI suites.** SBC **≥579** tests and AudioMon **≥147** tests pass; the
   ZxR feature map agrees between them (no AE-9-only control shown).
6. **DDL.** Offline `tests/zxr-ddl-encode.py` 22 PASS/0 FAIL; live PCM 2→PCM 5
   AC-3 and DTS both RUNNING; a real receiver shows Dolby Digital and DTS
   (O7).
7. **Power/edge matrix.** 10 cold boots and one suspend/resume in each state
   of O9, with mixer/pin/PMR1/DBpro logs and audio checks.
8. **No default regression.** `zxr_winfw=0` and `ctefx.bin` remain the
   default; the opt-in experiment is never enabled by package scripts; a
   rollback leaves the card usable.
9. **Open list.** Every §4.1 row is either closed with a captured trace/log
   or explicitly signed off as an exclusion; every §4.2 row is closed or
   accepted as a documented divergence.

### 6.2 What still needs Windows

| Item | Why Linux alone cannot close it |
| --- | --- |
| O1 firmware ABI | The three post-load commands and the `0x18b008` pulse can be tested on Linux, but the intended **Windows boot ordering** and the image's internal `0x80020` state need either the Windows driver trace or the staged hardware experiment |
| O2 CenterEQ encoding | The command is known; the Above/Below value/units exist only in the Windows panel behavior |
| O3 Mic EQ centre/width | Units, ranges and defaults come from the Windows `GetParamInfo`/panel, not from the extracted tables |
| O4 polarity payload | The 0/1 meaning is derived; only a Windows SCP capture settles it |
| R1 Speaker EQ curves | The curve data lives in the Windows APO/driver, not in the extracted presets |
| R3 fresh default layout | Requires a clean Windows install/registry/endpoint read |
| R6 boot/power sequences | Requires a Windows boot capture (or a hardware A/B) |

### 6.3 What still needs hardware

| Item | Hardware needed |
| --- | --- |
| O1, O7, O9 | ZxR + DBpro, power switch, AC-3/DTS receiver for O7, suspend-capable host |
| O8 | DBpro + a 96 k TOSLINK/line source |
| R2 | 6-channel loopback or per-jack measurement at 88.2/96 k |
| R7 | Microphone + headphones for the 100/50/0 monitor comparison |
| C1 residual | Rear and C/Sub jacks looped (front is already measured) |

### 6.4 Impossible without a license or a different OS

* Dolby Digital Live / DTS Connect **branding and certification** (O5).
* Native **ASIO**, **ALchemy** and **EAX** as Windows APIs (O6).
* Native **DSD** and the non-ZxR panel features in §5.

These are excluded from the denominator; they do not block the definition of
done above, but the final report must name them so "100%" is not overstated.

---

## 7. Supersession map (old `08` IDs)

This is an index, not a second matrix. `08` keeps the evidence for each ID.

| Old ID | Final state | Where |
| --- | --- | --- |
| P1-01 DDL 5.1 | Bridge closed; branding/receiver open | C13, O5, O7 |
| P1-02 WUH 6 ch | Closed | C7 |
| P1-03 bass default | Closed | C15 |
| P1-04 SBC Full-Range | Closed | C14 |
| P1-05 capture defaults | Closed | C15 |
| P1-06 Direct exit | Closed | C6 |
| P1-07 firmware image | Selector/loader closed; audio ABI open | C17, O1 |
| P1-08 low latency | Closed | C16 |
| P1-09 fresh output/layout | Residual verification | R3 |
| P1-10 SBC DBpro inputs | Closed | C14 |
| P1-11 Direct GPIO/192K | GPIO 4 closed; pin 0 divergence | C5, R6 |
| P1-12 6-ch 88.2/96 | Residual verification | R2 |
| P2-01 pin configs | Closed | C4 |
| P2-02 PMR1 | Closed | C12 |
| P2-03 Port D | Closed | C15 |
| P2-05 ctHDb init verbs | Residual trace | R6 |
| P2-06 GPIO persistence | Part of suspend/resume | O9, R6 |
| P2-07 DBpro rates | Open | O8 |
| P2-08 RCA mute name | Residual cleanup | R4 |
| P2-09..P2-14 UI | Closed at feature level; conveniences remain | C14, R5 |
| P2-15 master mute | Residual convenience | R5 |
| P2-16 600 Ω | Closed | C3 |
| P2-17 jack sense | Closed as read-only; auto policy not a Windows default | C8 |
| P2-18 relay ordering | Closed (HP-first, read-back, 600 Ω) | C3 |

---

## 8. Evidence index

| Area | Commits / tests |
| --- | --- |
| 5.1, Speaker Config, WUH 6 ch | `0c35262`, `892392a`, `4e289da`, `d6d32bc`, `d57cf77`; `tests/zxr-v3-wuh.sh` |
| Direct / Direct Output / Direct exit | `6796522`, `0067958`, `331d412`, `f2e7965`, `41a4438`; `tests/zxr-v4-direct-exit.sh` |
| 600 Ω | `c627b95`, `c977c30`; wave-2 hardware run |
| Pin configs, GPIO 4, codec defaults | `84b5c7d`, `b4bf3a4`; `tests/zxr-v2-codec.sh` |
| Jack | `f80137f`; `tests/zxr-v4-jack.sh` |
| Monitor / sub / Speaker EQ | `dd8a7dc`; `tests/zxr-v4-controls.sh` |
| Mic EQ | `42ebace`; `tests/zxr-v6-miceq.sh`; 38/38 |
| Polarity / PMR1 | `89b24e1`; `tests/zxr-v6-pol.sh`; 27/27 |
| DDL bridge | `802e225`, `41524a4`; `tests/zxr-ddl-encode.py`; 22/22 |
| Latency | `4967a29`, `d57cf77`; `tests/zxr-v3-latency.sh`; 41/41 |
| Firmware selector / ABI | `1ff46f6`, `2acc1de`, `12a3b33`; `14-win-firmware-routing.md` |
| Install | `27cecc3`; `scripts/dkms-install.sh --check` |
| UI | SBC `da11513`, `e94ec43`, `b840e43`, `37312e0`; AudioMon `30e883b`, `382ecb8` |
| Suite baselines | strict 79/0/3; acceptance 284/0/14; latency 41/0; controls 14/0; jack 11/0/1; Direct-exit 25/0/2; DDL 22/0 |

---

## 9. Bottom line

* **18 closed** features/behaviors cover the ZxR audio path, the Windows
  panel controls that have evidence, the 6-channel capture/encoder path, and
  the install/boot wiring.
* **9 open mandated items** remain: one high-risk opt-in firmware ABI, three
  Windows-trace-only DSP encodings (CenterEQ, Mic EQ centre/width, polarity
  payload), two impossible-on-Linux API/licensing items, and three
  hardware-proof items (receiver, DBpro rates, suspend/resume).
* **7 residual items** are verification/cleanup, not audio-path failures.
* The default path is at parity; "100% like Windows" is a **finite,
  named list**, not an open-ended claim. Close §4.1, accept or close §4.2,
  and run the §6 gates; then the objective is met for everything the
  hardware and the Windows evidence expose.
