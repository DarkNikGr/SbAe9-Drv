# ZxR: Windows firmware experiment (opt-in)

The ZxR driver normally loads `/lib/firmware/ctefx.bin` (`dcf71cab…`), the
linux-firmware image. Windows' ZxR driver loads a different pair taken from
`ctHda.sys`: the 655436-byte main image `90ba1de2…` plus the 432-byte row-1
overlay `ecc0740b…`, then runs a MASTERCONTROL handshake. This document
describes the opt-in experiment that loads the Windows pair, how to extract
and verify it, and how to roll back.

It is **off by default** and has **not been tested on hardware yet**. The
default path is unchanged.

Evidence: [findings/04-firmware.md](zxr-v2/findings/04-firmware.md) and
[findings/11-firmware-selector.md](zxr-v2/findings/11-firmware-selector.md).

## What is different

| | default (`ctefx.bin`) | experiment (`zxr_winfw=1`) |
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
`zxr_winfw_abi` defaults to 1 (Windows behaviour) and can be set to 0 on the
module line to return to the earlier image+handshake-only experiment.

The overlay writes 78 words to XRAM `0xb7b10` and the jump table at
`0x3f3a0`; neither is present in the main image. The main image's `0x80020`
data section differs substantially from `ctefx.bin` (13.9 % of words equal),
which is why this is an experiment, not a parity fix.

## Windows ABI order (wave 7, `zxr_winfw=1`)

With `zxr_winfw_abi=1` (the default) the bring-up is:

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

`zxr_winfw_abi=0` removes the three `0x18b008` lines, the two post-load
defaults and the write-only unmute; the image and handshake stay the same.

## Risk

* The main image swap changes the DSP's `0x80020` data area. Audio may sound
  different or break.
* The overlay is a real code/jump-table patch. A wrong row or a failed
  halfway transfer can arm DSP DMA and leave the card silent until a power
  cycle. The selector report records this failure class for the AE-9 path.
* The handshake has 2 s timeouts. On failure the driver logs, frees the DMA
  channel and falls back to `ctefx.bin`; if `card_hung` is set it does not
  start another transfer.
* Do this on one card, with no playback/recording stream running, and keep
  the machine's power switch reachable.

Do not make this the default. Do not ship the extracted blobs in the repo.

## Extract from your own driver

The 2020 package (`SBZxRDriverInstaller.exe`, driver 6.0.102.0074) has
`ctHda.sys` at:

```
release/SBZxRDriverInstaller_x/pf/Creative/Sound Blaster Z Series Driver/
    SBZZxRDriver/Driver/AMD64/ctHda.sys
sha256 6171afae64edf4af1a526820439f4dc17414fbdb53b1d8c3543baade77b99c4a
```

Run the extractor from the driver source tree:

```
sudo scripts/zxr-extract-win-firmware.py /path/to/ctHda.sys
```

It walks every FLS chain, matches both images by size, segment layout and
SHA-256, prints the offsets and writes:

```
/lib/firmware/creative-zxr/ctefx-win.bin            655436 B
/lib/firmware/creative-zxr/ctefx-win-overlay.bin       432 B
```

A dry run (no write) and a custom directory work too:

```
scripts/zxr-extract-win-firmware.py --dry-run /path/to/ctHda.sys
scripts/zxr-extract-win-firmware.py --out-dir /tmp/zxr /path/to/ctHda.sys
```

Expected images:

```
90ba1de2e2d088c2a42bd111c970f8ee3d986a3057a83bf5b3b5f187c7287e86  ctefx-win.bin
ecc0740bde7ead2be16526edb9d6089ca6413c672679ceeb33b0f13b712dfe1c  ctefx-win-overlay.bin
```

Verify the written files and the segment headers:

```
sha256sum /lib/firmware/creative-zxr/ctefx-win.bin \
          /lib/firmware/creative-zxr/ctefx-win-overlay.bin
modinfo -p snd-hda-codec-creative-ae9 | grep zxr_winfw
```

A different layout-matching build is refused unless `--force` is given; it is
untested.

## Enable the experiment

Load the module (or reboot) with `zxr_winfw=1`. One-shot:

```
sudo modprobe -r snd-hda-codec-creative-ae9
sudo modprobe snd-hda-codec-creative-ae9 zxr_winfw=1
```

`zxr_winfw_abi` defaults to 1, so this runs the Windows ABI steps too. To
keep only the image and handshake (the earlier experiment, or to isolate a
regressing ABI step), add `zxr_winfw_abi=0`:

```
sudo modprobe snd-hda-codec-creative-ae9 zxr_winfw=1 zxr_winfw_abi=0
```

Persistent (keep the file so rollback is one edit):

```
echo 'options snd-hda-codec-creative-ae9 zxr_winfw=1' |
    sudo tee /etc/modprobe.d/zxr-win-firmware.conf
```

The options are read at load only (`0444`, not writable at runtime).

Expected kernel log on success (the three `winfw-abi` lines appear only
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

On a missing file or a failed handshake it logs why and then loads the
default image:

```
ZxR: Windows firmware: creative-zxr/ctefx-win.bin unavailable (-2)
ZxR: Windows firmware experiment failed (-2); falling back to ctefx.bin
```

Informational readback (not a gate; Windows ZxR does not poll it):

```
0x3f3b4 = 0x04000086
```

## Rollback

1. Stop audio.
2. Remove the option (or set it to 0) and reload:
   `sudo rm /etc/modprobe.d/zxr-win-firmware.conf` (if it was used), then
   `sudo modprobe -r snd-hda-codec-creative-ae9 && sudo modprobe snd-hda-codec-creative-ae9`.
   To keep the Windows image but drop only the wave-7 ABI steps, load with
   `zxr_winfw=1 zxr_winfw_abi=0` instead.
3. If the DSP is wedged, the module unload may not recover it. Power-cycle
   the machine; a cold boot reloads the default `ctefx.bin` path.
4. If the card is reported hung (`card_hung` in `dmesg`, bus mastering
   disabled), only a power cycle is guaranteed to restore it.

Rollback does not require removing the extracted files: they are ignored
while `zxr_winfw` is 0.

## Still needs a live test

No module was loaded for this change. The code compiles and the extractor was
run against the 2020 driver, but the following are unproven:

* that the Windows main image plus this overlay brings the ZxR up on Linux;
* that `0x0b` carries row 1 on the real board (the selector report says the
  loader writes the row index, 1; the brief's "0x0b = 0" is not what
  `11-firmware-selector.md` §4.1/§8.3 documents);
* whether the wave-7 ABI steps are the missing piece: compare
  `zxr_winfw=1 zxr_winfw_abi=1`, `zxr_winfw=1 zxr_winfw_abi=0` and
  `zxr_winfw=0` with the same 1 kHz playback + What U Hear capture;
* audio after the patch: loopback/capture at 44.1/48/96/192 kHz, SBX/EQ/Scout
  toggles, headphone/speaker relays, suspend/resume, ten cold boots.

`tests/zxr-v7-fwabi.sh` is the read-only companion: it SKIPs unless the
running module has `zxr_winfw=1`, checks the log for the exact ABI lines and
prints the manual playback/capture and A/B-recovery steps.

## Files

* `creative_zxr_dsp.c` — options, Windows load path, ZxR handshake, fallback.
* `creative_zxr_seq.c` — `0x18b008` hold helpers, post-load defaults, the
  forced write-only unmute.
* `creative_zxr_core.c` — ABI lifecycle at DSP bring-up, playback start and
  stop.
* `creative_ae9_dsp.c` — `dspxfr_image_chan()` so the overlay can use the
  channel allocated with `0x0a`; the existing callers still pass 0.
* `scripts/zxr-extract-win-firmware.py` — the extractor.
* `tests/zxr-v7-fwabi.sh` — read-only ABI/log test and manual A/B notes.

## Live result (2026-12-06, this machine)

`insmod ... zxr_winfw=1` loaded the Windows pair and completed the handshake:

```
0x0c=3 -> overlay -> 0x0b=1 -> 0x0c=4 -> 0x0c=5
overlay DMA channel 0x0
0x03f3b4 = 0x04000086 (informational)
DSP ready (Windows ctefx-win.bin + ctefx-win-overlay.bin, 0x40004 = 1)
```

The card registered and the control surface worked, but a 1 kHz stereo
playback produced **silence** on the What U Hear capture (RMS 0) while the
same test with the default `ctefx.bin` gives a strong signal (RMS 167833105).
The Windows image is therefore not a drop-in replacement: the Linux DSP
routing/command programming does not match that firmware's ABI.

Decision: `zxr_winfw` stays **default 0** and is documented as an
experiment. Closing this gap needs a Windows DSP-command trace to port the
routing/effect command set, not just the image and handshake.

## Wave 7 status

The three ABI steps in this document are compiled but not yet run on
hardware. The silence result above still describes `zxr_winfw_abi=0` and the
pre-wave-7 build. Use `tests/zxr-v7-fwabi.sh` for the read-only log check
and the manual 1 kHz playback + What U Hear A/B; the pass criterion is a
non-zero capture RMS with `zxr_winfw=1 zxr_winfw_abi=1`, measured against
both `zxr_winfw_abi=0` and `zxr_winfw=0` on the same card and file.

## ABI experiment result (2026-12-06)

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
steps are not sufficient: the Windows image still diverges in its boot/router
state. Closing this needs a Windows boot/SCP trace (or porting the full
Windows init/tail sequence), not more blind writes. `zxr_winfw` remains
default 0; `zxr_winfw_abi` only applies with it.
