# ZxR user-space DDL-style bridge: 6-ch What U Hear to S/PDIF AC-3/DTS

Status: prototype, offline-verified 2026-12-06. The encoder path and the
IEC 61937 framing are tested; the live PCM 2 to PCM 5 path and the receiver
indicator still need a hardware run.

## What this is, and what it is not

This is the Linux **user-space equivalent of the signal path** Windows uses
for Dolby Digital Live and DTS Connect:

```
Windows: 6-ch What U Hear (48 kHz, 32-bit/24-valid, FL FR FC LFE RL RR)
           -> licensed CTDDLEnc.dll / CTDTSIEn.dll (CPU encoder)
           -> S/PDIF endpoint as IEC 61937

Here:    hw:ZxR,2 (6 ch S32_LE 48 kHz, same Windows channel order)
           -> FFmpeg/libavcodec `ac3` (ATSC A/52A) or `dca` (DTS core)
           -> FFmpeg `spdif` muxer (IEC 61937)
           -> hw:ZxR,5 (the ZxR passthrough PCM, marked non-audio by the
              driver)
```

It is **not** Creative Dolby Digital Live and **not** DTS Connect. It is not
licensed, certified, or endorsed by Dolby Laboratories or DTS, Inc., and this
document makes no Dolby/DTS certification claim. The encoders are the free
libavcodec encoders already installed on the system; no codec is bundled with
the script. "Dolby", "Dolby Digital", "DTS" and "DTS Connect" are trademarks
of their owners and are named here only to describe the bitstream format and
the Windows feature this replaces.

The Windows evidence for the 6-channel source and the software encoder is in
[`findings/07-streaming.md`](findings/07-streaming.md) §4.2 and
[`findings/11-wuh-6ch.md`](findings/11-wuh-6ch.md). The 6-channel tap is the
DSP's real speaker mix, not an APO upmix, and the channel order is
FL FR FC LFE RL RR.

## PCM choice: use PCM 5, not PCM 4

The ZxR exposes two optical-playback PCMs on the DBpro:

| PCM | ALSA node | Role |
| --- | --- | --- |
| 4 | `hw:ZxR,4` | normal optical PCM; IEC958 default stays audio |
| 5 | `hw:ZxR,5` | passthrough; the driver marks the stream non-audio |

PCM 4 and PCM 5 share one DMA descriptor and converter, so only one can be
open at a time (`docs/ZXR.md`, "DBpro optical playback"). The bridge uses
PCM 5 because it does not have to change the IEC958 control and cannot leave
PCM 4 in a non-audio state for the next desktop stream. The playback format
is stereo `S16_LE` at 48 kHz; the AC-3/DTS payload is carried as IEC 61937
inside it.

## Requirements

* ZxR driver with the 6-channel What U Hear (the wave-3 change; see
  `findings/11-wuh-6ch.md`). The endpoint accepts 2 or 6 channels at
  48 kHz, S32_LE with 24 valid bits.
* FFmpeg with the `ac3` encoder, the `dca` encoder (DTS), and the `spdif`
  muxer. Check with `scripts/z/zxr/zxr-ddl-bridge.sh --check`.
* `arecord` and `aplay` from alsa-utils.
* For full 5.1 content, `Speaker Config` must be `5.1`. A running
  six-channel PCM 0 stream selects it after about 1.5 s
  (`docs/ZXR.md`); with a 2.0/2.1 layout the rear/centre channels carry
  whatever the DSP surround processing produces.

## Install and remove

`sudo scripts/dkms-install.sh` installs the driver and, with it, this bridge
as `/usr/local/bin/zxr-ddl-bridge` (mode 755). The copy is listed in
`/var/lib/creative-ae9/installed-files`, so
`sudo scripts/dkms-install.sh --remove` deletes only that installed copy. It
does not touch a copy in the source tree, and a file at that path that is not
this project's is left alone. No service is installed or enabled.

`scripts/dkms-install.sh --check` (no root needed) reports the bridge
separately from the driver, without opening a PCM:

* **script installed** — present, executable, matching this tree, and in the
  manifest (otherwise it says which part is missing or stale; without root
  the root-only manifest is reported as unreadable, not as missing);
* **ffmpeg encoders** — `ac3`, `dca` and the `spdif` muxer;
* **PCM 5 free** — read from `/proc/asound/ZxR/pcm5p/sub0/status`.

The installed script is the same one that runs from the source tree and can
still be started and stopped by hand.

## Commands

The examples use the installed `zxr-ddl-bridge`; from a source tree before
installing, run `./scripts/z/zxr/zxr-ddl-bridge.sh` with the same options.

```sh
# Read-only: tools, encoders, PCM nodes.  Does not open a PCM.
zxr-ddl-bridge --check

# Print the exact pipeline without opening anything.
zxr-ddl-bridge --dry-run --codec ac3
zxr-ddl-bridge --dry-run --codec dts

# Start in the background (setsid; pid/log under $XDG_RUNTIME_DIR or /run).
zxr-ddl-bridge --start --codec ac3 --bitrate 640k

zxr-ddl-bridge --status
zxr-ddl-bridge --stop
```

Options (also accepted with a positional action such as `check` or `start`):

| Option | Default | Meaning |
| --- | --- | --- |
| `--card ID` | `ZxR` | ALSA card id; no card number is hard-coded |
| `--capture-dev DEV` | `hw:ZxR,2` | 6-ch What U Hear capture |
| `--playback-dev DEV` | `hw:ZxR,5` | S/PDIF passthrough playback |
| `--codec ac3\|dts` | `ac3` | libavcodec encoder |
| `--bitrate RATE` | `640k` AC-3, `1411k` DTS | bitstream rate |
| `--period FRAMES` | `128` | capture period (3072 B = 2.67 ms) |
| `--buffer FRAMES` | `512` | capture ring (12 KiB = 10.67 ms) |
| `--out-period FRAMES` | `512` | playback period (2048 B = 10.67 ms) |
| `--out-buffer FRAMES` | `2048` | playback ring (8 KiB = 42.67 ms) |
| `--pidfile PATH` | runtime dir | pid file override |
| `--logfile PATH` | runtime dir | log file override |

An overridden `--pidfile`/`--logfile` directory must be owned by the current
user and not writable by others. The script creates a missing directory mode
0700, but it never chmods an existing directory (so `--logfile /tmp/x.log`
is refused rather than changing `/tmp`).

The script addresses the card only by its ALSA id, never by card number, so
an AE-9 in the same machine is not touched. It refuses to start when either
PCM is not `closed`; it does not suspend PipeWire by itself.

## Start at login (optional, systemd --user)

`config/z/zxr/zxr-ddl-bridge.service` is a user-unit template. It is not installed
or enabled by `dkms-install.sh`: that script runs as root, and writing into
the invoking user's systemd manager from there is the wrong session. Copy it
into your own `~/.config/systemd/user/` instead; no root is needed:

```sh
mkdir -p ~/.config/systemd/user
cp config/z/zxr/zxr-ddl-bridge.service ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable --now zxr-ddl-bridge.service
systemctl --user status zxr-ddl-bridge.service
journalctl --user -u zxr-ddl-bridge.service -f

# stop and disable:
systemctl --user disable --now zxr-ddl-bridge.service
```

The unit runs `zxr-ddl-bridge foreground --codec ac3 --bitrate 640k`. Edit
your copy for DTS (`--codec dts --bitrate 1411k`) or other options. Because
the unit does not use `--start`, there is no pid file for it: use
`systemctl --user status`/`stop`, not `zxr-ddl-bridge --status`/`--stop`.
The bridge still starts manually with `zxr-ddl-bridge --start` when the unit
is not enabled.

`--check` output on the test machine:

```
check: card 'ZxR' present
check: hw:ZxR,2 -> pcm2c (PCM 2 capture (What U Hear, 6 ch)), state closed
check: hw:ZxR,5 -> pcm5p (PCM 5 playback (S/PDIF passthrough)), state closed
check: ffmpeg found (/usr/bin/ffmpeg)
...
check: ffmpeg ac3 encoder:                  ATSC A/52A (AC-3)
check: ffmpeg dca encoder:                  DCA (DTS Coherent Acoustics) (codec dts) (experimental; uses -strict -2)
check: ffmpeg spdif muxer (IEC 61937) present
check: PCMs were not opened (read-only /proc/asound inspection)
```

## Measured offline results

Test machine: FFmpeg 8.1.3, 10 s of 6-channel S32 48 kHz input (six tones,
FL 300, FR 500, FC 700, LFE 50, RL 900, RR 1100 Hz), 24-in-32 samples.

| Format | Raw bitstream | IEC 61937 output | Frames | Frame size | Frame duration | Encode time |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| AC-3 640 kbit/s | 801,280 B | 1,923,072 B | 313 | 2,560 B | 1536 samples = 32.000 ms | 0.16 s (62x realtime) |
| DTS 1411 kbit/s | 1,767,192 B | 1,921,024 B | 938 | 1,884 B | 512 samples = 10.667 ms | 0.54 s (18x realtime) |

The IEC 61937 carrier is a fixed 1.536 Mbit/s at 48 kHz: AC-3 uses a 6144-byte
repetition period (type 1, Pd = 20480 bits), DTS type 11 uses a 2048-byte
period (Pd = 15072 bits). The output is larger than the raw bitstream
because each burst is padded to its fixed period.

Channel mapping was checked by decoding the AC-3 and DTS bitstreams back to
six channels and measuring each channel's tone: every channel kept its own
frequency, in Windows order. The DTS LFE is about -9 dB relative to the other
channels, a codec LFE convention, not a channel swap.

Encoder delay, measured by encoding 1 s of silence followed by a 1 kHz tone
and finding the decoded onset: AC-3 +254 samples (5.29 ms), DTS +512 samples
(10.67 ms). For a live stream the encoder must also wait for a complete
frame; the worst case is one frame (32.0 ms AC-3, 10.7 ms DTS) before a
sample can be emitted.

## Live latency budget

With the defaults above, the added buffering is:

| Stage | AC-3 | DTS |
| --- | ---: | ---: |
| capture period (128 frames) | 2.67 ms | 2.67 ms |
| encoder frame | 32.00 ms | 10.67 ms |
| playback ring (2048 frames, worst case) | 42.67 ms | 42.67 ms |
| **worst-case added** | **~77 ms** | **~56 ms** |

The playback ring is deliberately one and a third AC-3 bursts (6144 B). A
smaller `--out-buffer` reduces the cushion but risks an underrun because one
AC-3 burst is already 32 ms. Lower the capture ring to `--buffer 256` and the
playback ring to `--out-buffer 1536` if the receiver is stable, and measure
the result; do not assume the numbers above are the hardware latency. The
live path was not opened during this work.

The pipe between `arecord` and FFmpeg is drained continuously; the encoder
runs 18-62x faster than realtime on this machine, so it does not add a
growing queue. If the machine is heavily loaded, the kernel pipe can hold up
to 64 KiB (about 57 ms of 6-channel S32) before back-pressure reaches
`arecord`.

## Live hardware test

Use low monitoring levels and a receiver you can mute. Nothing below is run
by the automated test.

```sh
# 1. Read-only preflight.
zxr-ddl-bridge --check

# 2. Start the AC-3 bridge (PCM 5 must be free).
zxr-ddl-bridge --start --codec ac3 --bitrate 640k
zxr-ddl-bridge --status

# 3. In another shell, play 5.1 content on the analog processed PCM so the
#    DSP's What U Hear mix carries all six channels.  A six-channel stream
#    selects Speaker Config 5.1 after about 1.5 s.
speaker-test -D hw:ZxR,0 -c 6 -r 48000 -t sine -l 1
# or:
aplay -D hw:ZxR,0 -f S32_LE -c 6 -r 48000 /path/to/6ch-FL-FR-FC-LFE-RL-RR.wav

# 4. The receiver on the DBpro optical output should report Dolby Digital
#    (AC-3).  If the TOSLINK output is looped to the optical input, capture
#    the non-audio stream read-only:
arecord -D hw:ZxR,3 -f S32_LE -c 2 -r 48000 -d 5 /tmp/zxr-optical-in.wav

# 5. Stop.
zxr-ddl-bridge --stop
```

For DTS, repeat with `--start --codec dts --bitrate 1411k`; the receiver
should report DTS. Do not use 1536 kbit/s: at that rate a DTS core frame
exactly fills the IEC 61937 DTS1 period, FFmpeg omits the preamble, and some
receivers will not detect it. The script caps DTS at 1411 kbit/s for this
reason.

If `--check` says a PCM is busy, find the owner:

```sh
fuser -v /dev/snd/pcmC*D2c /dev/snd/pcmC*D5p
pactl list sinks short
```

PipeWire/WirePlumber may hold PCM 4 or 5 for the optical sink. Use the
desktop's sound settings to stop the optical stream, or suspend that sink
while testing. The bridge intentionally does not stop desktop audio by
itself.

## Offline test

```sh
./tests/zxr-ddl-encode.py
./tests/zxr-ddl-encode.py --codec ac3 --duration 4 --keep
```

The test generates its own 6-channel file (no hardware, no ALSA device),
runs the same FFmpeg encoders, validates the AC-3 frame header/frame size/
duration, the IEC 61937 preamble/type/length/period, the DTS frame count and
duration, decodes both bitstreams and checks every channel's tone. It prints
`PASS`/`FAIL`/`SKIP` and exits non-zero on failure. The test makes no
Dolby/DTS certification claim; it only checks the bitstream structure.

Example:

```
[PASS] AC-3 frame header (48 kHz, 640 kbit/s, 2560 B/frame, 125 frames = 4.000 s)
[PASS] AC-3 IEC 61937 bursts (type 1, Pd 20480 bits, 6144 B period, 125 bursts)
[PASS] AC-3 decoded LFE tone (0.1250 at 50 Hz)
[PASS] DTS IEC 61937 bursts (type 11 (512 samples/frame), Pd 15072 bits, 2048 B period, 375 bursts = 4.000 s)
verdict: PASS=22 FAIL=0 SKIP=0
```

## Limitations and blockers

* **No kernel or driver change is needed.** The 6-channel WUH already exists
  in the wave-3 driver; PCM 5 already emits non-audio IEC 61937. The bridge
  is entirely user space.
* **No PipeWire module.** The bridge uses raw ALSA. It cannot mix with a
  desktop stream on PCM 5; PCM 5 is exclusive. PCM 4 and PCM 5 cannot be
  open together.
* **No sample-rate conversion.** The source is fixed at 48 kHz, which is the
  WUH and AC-3/DTS rate. 44.1 kHz content is resampled by the desktop before
  it reaches the 5.1 mix.
* **AC-3 frame latency is 32 ms.** This is the format, not a tuning issue.
  DTS is ~10.7 ms but is an experimental libavcodec encoder (`-strict -2`).
* **DTS above 1411 kbit/s is rejected.** The IEC 61937 preamble no longer
  fits at 1536 kbit/s with 512-sample core frames.
* **No Dolby/DTS certification or licensed encoder.** The script uses
  FFmpeg/libavcodec and bundles no codec. It is not Creative DDL/DTS Connect.
* **Live latency and receiver indication were not measured here.** The
  numbers above are offline encoder/framing measurements, not a hardware
  loopback.
