# ZxR: Windows firmware experiment (historical)

> **Historical record.** The `zxr_winfw` and `zxr_winfw_abi` module options
> described here have been **removed from the current tree**.
> `modinfo -p snd-hda-codec-creative` no longer lists them, and the
> extractor (`scripts/z/zxr/zxr-extract-win-firmware.py`) and companion
> test (`tests/zxr-v7-fwabi.sh`) are **not present** either. The commands
> below are kept as a record of the experiment, not as current
> instructions. The ZxR always loads the linux-firmware `ctefx.bin` path
> now, and remains the Z-family regression baseline.

The ZxR driver loads `/lib/firmware/ctefx.bin` (`dcf71cab…`), the
linux-firmware image. Windows' ZxR driver loads a different pair taken
from `ctHda.sys`: the 655436-byte main image `90ba1de2…` plus the
432-byte row-1 overlay `ecc0740b…`, then runs a MASTERCONTROL handshake.
This document records the removed opt-in experiment that loaded the
Windows pair, how it was extracted and verified, and how rollback worked.
It is kept for the evidence trail.

The experiment was **off by default**. The last live test (2026-12-06)
still produced silence, and the code was removed because it added no
capability over `ctefx.bin` and needed non-redistributable files. The
default `ctefx.bin` path was unchanged throughout. The current firmware
policy is in `cards/z/z_dsp.c`.

Evidence: [findings/04-firmware.md](zxr-v2/findings/04-firmware.md) and
[findings/11-firmware-selector.md](zxr-v2/findings/11-firmware-selector.md).

## What is different

| | default (`ctefx.bin`) | experiment (`zxr_winfw=1`, removed) |
|---|---|---|
| main image | `dcf71cab…f1440c9f`, 655436 B | `90ba1de2…7287e86`, 655436 B |
| boot overlay | none | `ecc0740b…712dfe1c`, 432 B, FLS row 1 |
| handshake | none (0x40004 ready marker) | `0x0c` 3→4→5, `0x0b` = row, `0x0a` alloc/free |
| `0x3a`/`0x3b` | n/a | **not sent** (Windows ZxR does not send them) |
| `0x3f3b4` | n/a | read once, logged only, never a pass/fail gate |
| `0x18b008` | never written | bit-3 set-then-clear pulse at DSP and playback start, clear at stop (`zxr_winfw_abi=1`) |
| post-load defaults | `0x32/0` only, at route init | `0x96/0x3c = 0`, `0x31/0 = 0x40000000`, then route init's `0x32/0` (`zxr_winfw_abi=1`) |
| `0x96/0x3a` unmute | DSP write + AE-9 GET readback | forced 0, no GET, logged once (`zxr_winfw_abi=1`) |

The last three rows are the wave-7 ABI steps from
[findings/14-win-firmware-routing.md](zxr-v2/findings/14-win-firmware-routing.md).
`zxr_winfw_abi` defaulted to 1 (Windows behaviour) and could be set to 0
on the module line to return to the earlier image+handshake-only
experiment. Neither option exists in the current module.

The overlay writes 78 words to XRAM `0xb7b10` and the jump table at
`0x3f3a0`; neither is present in the main image. The main image's `0x80020`
data section differs substantially from `ctefx.bin` (13.9 % of words equal),
which is why this was an experiment, not a parity fix.

## Windows ABI order (historical, wave 7)

This is what the removed experiment did with `zxr_winfw_abi=1`; none of
it is reachable in the current module.

```
DSP_INIT, 0x40004 = 0, FLS main image, run
0x0c = 3, 0x0a channel, 432-byte overlay, free 0x0a, 0x0b = 1, 0x0c = 4, 0x0c = 5
0x40004 == 1
0x18b008: read, write | 0x08, write & ~0x08        (DSP start pulse)
0x96/0x3c = 0                                      (headroom)
0x31/0x00 = 0x40000000                             (What U Hear source 2.0)
route init: 0x96/0x3a = 1.0 mute, ... , 0x32/0 = 0x40000000 (unchanged)
output setup: 0x96/0x3a = 0, write-only             (forced unmute, logged once)
playback prepare: 0x18b008 read, write | 0x08, write & ~0x08
playback stop/close: 0x18b008 read, write & ~0x08
```

`zxr_winfw_abi=0` removed the three `0x18b008` lines, the two post-load
defaults and the write-only unmute; the image and handshake stayed the
same.

## Risk (historical)

* The main image swap changes the DSP's `0x80020` data area. Audio may sound
  different or break.
* The overlay is a real code/jump-table patch. A wrong row or a failed
  halfway transfer can arm DSP DMA and leave the card silent until a power
  cycle. The selector report records this failure class for the AE-9 path.
* The handshake has 2 s timeouts. On failure the driver logged, freed the
  DMA channel and fell back to `ctefx.bin`; if `card_hung` was set it did
  not start another transfer.
* This ran on one card, with no playback/recording stream running, and kept
  the machine's power switch reachable.

The experiment was never made the default, and the extracted blobs were
never shipped in the repo.

## Extract from your own driver (historical)

The extractor used by the experiment is **not in this tree**. The commands
below are the historical ones; in the current checkout they fail because
the file does not exist. Use them only with an old checkout that still has
`scripts/z/zxr/zxr-extract-win-firmware.py`.

The 2020 package (`SBZxRDriverInstaller.exe`, driver 6.0.102.0074) has
`ctHda.sys` at:

```
release/SBZxRDriverInstaller_x/pf/Creative/Sound Blaster Z Series Driver/
    SBZZxRDriver/Driver/AMD64/ctHda.sys
sha256 6171afae64edf4af1a526820439f4dc17414fbdb53b1d8c3543baade77b99c4a
```

At the time, the extractor was run from the driver source tree:

```
sudo scripts/z/zxr/zxr-extract-win-firmware.py /path/to/ctHda.sys
```

It walked every FLS chain, matched both images by size, segment layout and
SHA-256, printed the offsets and wrote:

```
/lib/firmware/creative-zxr/ctefx-win.bin            655436 B
/lib/firmware/creative-zxr/ctefx-win-overlay.bin       432 B
```

A dry run (no write) and a custom directory worked too:

```
scripts/z/zxr/zxr-extract-win-firmware.py --dry-run /path/to/ctHda.sys
scripts/z/zxr/zxr-extract-win-firmware.py --out-dir /tmp/zxr /path/to/ctHda.sys
```

Expected images:

```
90ba1de2e2d088c2a42bd111c970f8ee3d986a3057a83bf5b3b5f187c7287e86  ctefx-win.bin
ecc0740bde7ead2be16526edb9d6089ca6413c672679ceeb33b0f13b712dfe1c  ctefx-win-overlay.bin
```

To verify the written files and the segment headers, the historical check
was:

```
sha256sum /lib/firmware/creative-zxr/ctefx-win.bin \
          /lib/firmware/creative-zxr/ctefx-win-overlay.bin
# Historical: the current module has no zxr_winfw parameter, so this
# grep prints nothing (and exits 1).
modinfo -p snd-hda-codec-creative | grep zxr_winfw
```

A different layout-matching build was refused unless `--force` was given;
it was untested.

## Enable the experiment (historical)

Do **not** use these lines on the current tree: they name options that are
no longer module parameters, so `modprobe` logs an unknown-parameter
warning. They record how the experiment was enabled at the time.

At the time, the module or a reboot was loaded with `zxr_winfw=1`. One-shot:

```
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative zxr_winfw=1
```

`zxr_winfw_abi` defaulted to 1, so this ran the Windows ABI steps too. To
keep only the image and handshake (the earlier experiment, or to isolate a
regressing ABI step), `zxr_winfw_abi=0` was added:

```
sudo modprobe snd-hda-codec-creative zxr_winfw=1 zxr_winfw_abi=0
```

Persistent (keeping the file so rollback was one edit):

```
echo 'options snd-hda-codec-creative zxr_winfw=1' |
    sudo tee /etc/modprobe.d/zxr-win-firmware.conf
```

The options were read at load only (`0444`, not writable at runtime).

Expected kernel log on success (the three `winfw-abi` lines appeared only
with `zxr_winfw_abi=1`; the playback lines after the first stream):

```
ZxR: Windows firmware experiment: loading creative-zxr/ctefx-win.bin (655436 B) + creative-zxr/ctefx-win-overlay.bin (432 B)
ZxR: Windows firmware: 0x0c=3 set ret=0, DSP reports 0x3
ZxR: Windows firmware: overlay DMA channel 0x…
ZxR: Windows firmware: 0x0b=1 ret=0
ZxR: Windows firmware: 0x0c=4 ...
ZxR: Windows firmware: 0x0c=5 ...
ZxR: DSP ready (Windows creative-zxr/ctefx-win.bin + creative-zxr/ctefx-win-overlay.bin, 0x40004 = 1)
ZxR winfw-abi: DSP start 0x18b008 pulse 0x… -> 0x… -> 0x… (bit 3 set then clear)
ZxR winfw-abi: post-load defaults after handshake: 0x96/0x3c=0 (headroom), 0x31/0=0x40000000 (WUH source 2.0); 0x32/0 stays with route init
ZxR winfw-abi: output unmute forced 0x96/0x3a=0 (no GET readback, logged once)
ZxR winfw-abi: playback start 0x18b008 pulse ...
ZxR winfw-abi: playback stop 0x18b008 ... (bit 3 clear)
```

On a missing file or a failed handshake it logged why and then loaded the
default image:

```
ZxR: Windows firmware: creative-zxr/ctefx-win.bin unavailable (-2)
ZxR: Windows firmware experiment failed (-2); falling back to ctefx.bin
```

Informational readback (not a gate; Windows ZxR does not poll it):

```
0x3f3b4 = 0x04000086
```

## Rollback (historical)

With the option removed, a current reload already takes the default
`ctefx.bin` path. These were the rollback steps while the experiment
existed:

1. Stop audio.
2. Remove the option (or set it to 0) and reload:
   `sudo rm /etc/modprobe.d/zxr-win-firmware.conf` (if it was used), then
   `sudo modprobe -r snd-hda-codec-creative && sudo modprobe snd-hda-codec-creative`.
   To keep the Windows image but drop only the wave-7 ABI steps, load with
   `zxr_winfw=1 zxr_winfw_abi=0` instead.
3. If the DSP is wedged, the module unload may not recover it. Power-cycle
   the machine; a cold boot reloads the default `ctefx.bin` path.
4. If the card is reported hung (`card_hung` in `dmesg`, bus mastering
   disabled), only a power cycle is guaranteed to restore it.

Rollback did not require removing the extracted files: they were ignored
while `zxr_winfw` was 0.

## What the experiment never established

The experiment was removed before these were established:

* that the Windows main image plus this overlay brings the ZxR up on Linux;
* that `0x0b` carries row 1 on the real board (the selector report says the
  loader writes the row index, 1; the brief's "0x0b = 0" is not what
  `11-firmware-selector.md` §4.1/§8.3 documents);
* whether the wave-7 ABI steps were the missing piece: compare
  `zxr_winfw=1 zxr_winfw_abi=1`, `zxr_winfw=1 zxr_winfw_abi=0` and
  `zxr_winfw=0` with the same 1 kHz playback + What U Hear capture;
* audio after the patch: loopback/capture at 44.1/48/96/192 kHz, SBX/EQ/Scout
  toggles, headphone/speaker relays, suspend/resume, ten cold boots.

The removed companion test, `tests/zxr-v7-fwabi.sh`, was the read-only
check: it SKIPped unless the running module had `zxr_winfw=1`, checked the
log for the exact ABI lines and printed the manual playback/capture and
A/B-recovery steps. It is not part of the current tree.

## Files (current locations)

The experiment lived in the old per-card files, which no longer exist. The
current files that contain the surviving code and data are:

* `cards/z/z_dsp.c` — firmware/DSP policy; the Windows-firmware branch has
  been removed.
* `cards/z/zxr/zxr_seq.c` — ZxR sequence helpers.
* `cards/z/zxr/zxr_core.c` — ZxR core.
* `cards/z/zxr/zxr_pcm.c` — ZxR PCM devices.
* `cards/z/z_fx.c` — shared InFX/OutFX code, with the ZxR profile data in
  `cards/z/zxr/zxr_data.c`.
* `cards/common/dsp.c` — shared DSP engine, including
  `dspxfr_image_chan()`.
* Extractor `scripts/z/zxr/zxr-extract-win-firmware.py` — **removed**,
  not in this tree.
* Test `tests/zxr-v7-fwabi.sh` — **removed**, not in this tree.

## Live result (2026-12-06, this machine; historical)

`insmod ... zxr_winfw=1` loaded the Windows pair and completed the handshake:

```
0x0c=3 -> overlay -> 0x0b=1 -> 0x0c=4 -> 0x0c=5
overlay DMA channel 0x0
0x03f3b4 = 0x04000086 (informational)
DSP ready (Windows ctefx-win.bin + ctefx-win-overlay.bin, 0x40004 = 1)
```

The card registered and the control surface worked, but a 1 kHz stereo
playback produced **silence** on the What U Hear capture (RMS 0) while the
same test with the default `ctefx.bin` gave a strong signal (RMS 167833105).
The Windows image was therefore not a drop-in replacement: the Linux DSP
routing/command programming did not match that firmware's ABI.

At the time the decision was that `zxr_winfw` stayed **default 0** and was
documented as an experiment. Closing this gap needed a Windows DSP-command
trace to port the routing/effect command set, not just the image and
handshake. The option has since been removed.

## Wave 7 status (historical)

The three ABI steps in this document were compiled but never validated on
hardware. The silence result above still describes `zxr_winfw_abi=0` and
the pre-wave-7 build. The removed test was to be used for the read-only log
check and the manual 1 kHz playback + What U Hear A/B; the pass criterion
was a non-zero capture RMS with `zxr_winfw=1 zxr_winfw_abi=1`, measured
against both `zxr_winfw_abi=0` and `zxr_winfw=0` on the same card and file.

## ABI experiment result (2026-12-06; historical)

With `zxr_winfw=1 zxr_winfw_abi=1`, the driver applied the report's three
differences:

```
DSP start 0x18b008 pulse 0xf0 -> 0xf8 -> 0xf0
post-load 0x96/0x3c=0, 0x31/0=0x40000000
output unmute forced 0x96/0x3a=0
playback start/stop 0x18b008 pulses
```

The card still produced **silence** on the What U Hear capture (RMS 0) while
the default `ctefx.bin` path immediately after gave RMS 161826489. The ABI
steps were not sufficient: the Windows image still diverged in its
boot/router state. Closing this needed a Windows boot/SCP trace (or porting
the full Windows init/tail sequence), not more blind writes. The
experiment has since been removed.

## Current status

The ZxR always loads the linux-firmware `ctefx.bin` path and is the
Z-family regression baseline. The Z, Zx and Z SE paths remain scaffolding:
only the Z SE (`0028`) probe skeleton is present, Z/Zx are still refused,
and nothing in this document implies support for those cards or for the
Windows image.
