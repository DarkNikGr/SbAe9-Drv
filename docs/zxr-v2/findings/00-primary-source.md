# 00 — Primary source baseline (2020 package)

Owner: orchestrator. This file is the source-of-truth for which Windows
build the v2 work targets. Agent reports must cite it instead of the 2014 CD
unless they are explicitly discussing a delta.

## Package

| Item | Value |
|---|---|
| Installer | `SBZxRDriverInstaller.exe` |
| Size | 4,855,592 bytes |
| sha256 | `4b3f2e57906cd88d1e601f3f8c42dd7fc55c3c2f0eb04e86d7329e453370349e` |
| Wrapper | Inno Setup 5.5.7 |
| Driver version | **6.0.102.0074**, DriverVer 10/30/2020 |
| Extracted tree | `/home/darknik/work/zxr-v2-win/release/SBZxRDriverInstaller_x/pf/Creative/Sound Blaster Z Series Driver/SBZZxRDriver/` |
| Manifest | `/home/darknik/work/zxr-v2-win/manifest.sha256` |

Secondary (2014 CD, only for deltas): driver 6.0.102.0032, sha256 of the
image `867c5487…955a68`.

## Driver artifacts, old → new

| File | 2014 CD | 2020 | sha256 (2020) |
|---|---:|---:|---|
| `ctHda.sys` (x64) | 1,065,728 | 1,081,168 | `6171afae…b99c4a` |
| `ctHDb.sys` (x64) | 34,048 | 44,368 | `9f5a35fd…ece091` |
| `ctHda.inf` | 69,897 | 68,838 | `fd0b27bc…98bbd` |
| `ctHda.ini` | 22,391 | 21,335 | `487fcd7a…82f37b` |
| `CTHMLX64.hda` | 6,404 | 9,190 | `46e895e2…58cfc9` |
| `CTHRFX64.hda` | 19,873 | 21,237 | `7dfe3c24…cd5157` |
| `CTHMLX64.dll` | 235,352 | 443,480 | `f97c75ea…bc0e50` |
| `CTHRFX64.dll` | 2,353,432 | 2,174,928 | `21a3d6c9…b9a05af` |
| `CtHdaC64.DLL` | 601,600 | 630,184 | `4d12c738…dece17` |

The INF delta is 73 added / 73 removed lines: adds an `NTX86` install path,
adds the `SUBSYS_0028` (Z SE) board, and renames some Z/Zx descriptions.
**The ZxR pin configuration is byte-for-byte identical between 2014 and
2020**, so the 2014 pin evidence is still valid; the newer driver, service,
APOs and `.hda` tables are not.

## ZxR GPIO / pin map from `ctHda.inf` (2020, lines 797-811)

Values are `0x00010001,<value>`; the low byte is the GPIO index, the upper
word carries level/polarity flags. `0xFFFFFFFF` means "not wired".

| INF name | raw | GPIO | Meaning (from name/comments) |
|---|---|---:|---|
| `ExternalDACReset_Pin` | `0x00010000` | 0 | external DAC reset (must be released outside the 192 kHz clock change) |
| `HPLoad_SelPin` | `0x00010001` | 1 | headphone load select — 600 Ω relay, not a gain stage |
| `Front_MutePin` | `0x02010002` | 2 | front (RCA) mute |
| `Surround_MutePin` | `0x02010003` | 3 | surround (C/Sub/Rear) mute |
| `ExternalDAC_192KSR_SelPin` | `0x00010004` | 4 | 192 kHz sample-rate select on the external DAC |
| `HP_MutePin` | `0x02010005` | 5 | ACM headphone mute |
| `FPHPCenterLFE_SelPin` | `0xFFFFFFFF` | — | not wired on ZxR |
| `RearLineMicFPMic_SelPin` | `0xFFFFFFFF` | — | not wired |
| `FPMicFPAux_SelPin` | `0xFFFFFFFF` | — | not wired |

I2S/ASI pins: `AsiBClkPin=0`, `AsiSyncPin=1`, `AsiSDO0Pin=2`,
`AsiMClkPin=3`, `AsiSDO1Pin=5` (GPIO indices; not the same as the mute map).

## ZxR defaults from `ctHda.inf` (2020)

| Key | Value | Note |
|---|---|---|
| `UseSPDIFDAC` | 1 | SPDIF DAC enabled |
| `UseI2SDAC` | 1 | I2S DAC enabled |
| `UseAltDACMapping` | 0 | normal mapping |
| `AltDACMapping` | `0xff010200` | alternative channel map (unused by default) |
| `PMR1_PDSNS` | 1 | pin-sense power setting |
| `DoCodecRecovery` | 0 | no codec recovery loop |
| `SupportDriveBay` | 0 | no 5.25" drive bay on ZxR |
| `SupportedMultiplexOutputs` | 3 | output multiplex mask |
| `SupportedMultiplexInputs` | 1 | input multiplex mask |
| `MultichannelBasicRatesOnly` | 2 | multichannel restricted to basic rates (44.1/48) — verify |
| `SpeakerConfigAttrib` | `0x4B` | supported speaker-config bitmask |
| `PcHMicGain` | `0x0c` | 12 (dB? check control-panel scale) |
| `CalibDelay\CSubLR`, `RearLR` | `0xdc` | **220 µs** base delay, confirms the known value |

## ZxR pin configuration (identical in 2014 and 2020)

| Pin | Raw config | Meaning from INF comment |
|---:|---|---|
| `0x0B` | `0x01047110` | Port G: LineOut Front L/R |
| `0x0C` | `0x414510f0` | SPDIF Out1 — disabled |
| `0x0D` | `0x014510f0` | Digital Out |
| `0x0E` | `0x41c520f0` | SPDIF In — disabled |
| `0x0F` | `0x0122711f` | Port A — back-panel HP |
| `0x10` | `0x01017111` | Port D — Center/LFE or front-panel HP |
| `0x11` | `0x01017114` | Port B — Line/Mic In2 / Rear L/R (`ConfigEx=0x83`, not input) |
| `0x12` | `0x01a271f0` | Port C — Line In1 |
| `0x13` | `0x908700f0` | What U Hear in |

## Immediate wave-2 questions (5-agent cap)

1. `MultichannelBasicRatesOnly=2`: does Windows cap 5.1 to 44.1/48 kHz while
   our PCM allows 96/192? Test both and align.
2. `SpeakerConfigAttrib=0x4B`: which configs are advertised, and does our
   stereo/5.1 follow match (2.1 vs 5.1 wording)?
3. `PcHMicGain=0x0c`: map to our `Mic Gain` control range and default.
4. `SupportedMultiplexOutputs/Inputs`: any routing/multiplex feature we lack?
5. `.hda` growth (+2.8 KB routing, +1.4 KB effects): which sequences are new
   in 2020 and are they ZxR-relevant?
6. Confirm the 2020 service/APO behavior differences (master-volume lag fix,
   DDL/x570 fix) that may explain Linux-side workarounds.

## Firmware facts (verified after 01/04)

- The driver embeds **11 top-level FLS chains; 8 are ≥1 KB**. Agent 01
  counted the ≥1 KB set, agent 04 counted all 11 including the 432/392/352-byte
  overlays. Both are right; this note is the reconciliation.
- Main image: 655,436 bytes, SHA `90ba1de2…7287e86` (same image as the AE-9
  `ctefx-desktop.bin`), 5 segments at chip addresses `0xffffff01`, `0x80020`,
  `0x0`, `0x40000`, terminator.
- The installed ZxR firmware `/lib/firmware/ctefx.bin` is `dcf71cab…`: same
  655,436-byte size and segment layout, but **199,569 bytes differ (30.4%)**.
- Linux ZxR sends no boot overlay and no MASTERCONTROL handshake; the AE-9
  path already has that machinery (`creative_ae9_dsp.c`). The 432-byte overlay
  is `ecc0740b…` (the same overlay the AE-9 uses).
- Selector: an 8×9 pointer matrix at VA `0x109150` (2014) / `0x10a440` (2020),
  row chosen by codec type. ZxR is row 5 or row 3; not proven yet.
- **Decision:** do not change the default firmware or replay overlays until
  the selector is proven; any experiment is opt-in with a module parameter.
- `.hda` files are PKCS#7 Certificate Trust Lists with page hashes of the
  sibling DLL, not presets or firmware.

## Hardware verification 2026-12-06 (merged A+B+C)

Fresh bind with `alsa-state` stopped **and** the udev restore rule moved
aside (`/usr/lib/udev/rules.d/90-alsa-restore.rules`), module reloaded:

```
Full-Range Front Speakers   off
Full-Range Rear Speakers    off
Capture Volume              93,93      (+3 dB)
Mic Gain Capture Volume     3          (+30 dB)
Output Select               0          (Headphones)
Speaker Config              0          (2.0)
dmesg pin-config warnings   none
```

The udev rule matters: with it active, a reload runs `alsactl restore` and
the old state (full-range 1/1, capture 99) masks the new defaults. The test
harness must neutralise it for the fresh-default window.

Post-bring-up GET_CONFIG_DEFAULT (debugfs `r 1 <nid> 0xf1c 0`) returned
the codec ROM values, not the INF table, although the immediate readback
after the write matched (no dmesg warning). The DSP firmware load resets
the codec side. Fix: re-apply the table after the DSP has started and
verify there (agent B).

The two focused tests written in wave 2 were validated against fake amixer
output; on the real card they mis-parsed BOOLEAN/ENUM values. Both are
being corrected (A/B) before the acceptance run.
