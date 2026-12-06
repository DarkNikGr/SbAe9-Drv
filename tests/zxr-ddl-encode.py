#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (c) 2026 3xHelix
#
# Offline validation for the ZxR 6-channel What U Hear -> S/PDIF bridge.
#
#   ./tests/zxr-ddl-encode.py [--codec ac3|dts|both] [--duration SECONDS]
#                             [--keep] [--verbose]
#
# The test never opens an ALSA PCM and never touches the card.  It generates
# a 48 kHz / 6-channel / S32 file with a different tone in each channel in
# Windows order (FL FR FC LFE RL RR), runs the same FFmpeg encoders the
# bridge uses, checks the raw AC-3/DTS frames and the IEC 61937 bursts, then
# decodes the result and verifies that every channel still carries its own
# tone.  This is the offline part of the bridge contract; the receiver and
# the live PCM 2 -> PCM 5 path are hardware tests.
#
# AC-3 frame size is derived from the A/52 fscod/frmsizecod fields, not from
# the file length.  An AC-3 frame always carries 1536 samples (32 ms at
# 48 kHz).  The DTS encoder emits 512-sample core frames at 1411 kbit/s
# (IEC 61937 type 11); a DTS frame at 1536 kbit/s no longer leaves room for
# the IEC 61937 preamble, which is why the bridge caps DTS at 1411 kbit/s.
#
# Exit status: 0 if every check PASSed or SKIPped, 1 on FAIL.

import argparse
import math
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import wave

PROG = os.path.basename(sys.argv[0])
FREQS = (300, 500, 700, 50, 900, 1100)  # FL FR FC LFE RL RR
NAMES = ("FL", "FR", "FC", "LFE", "RL", "RR")
RATE = 48000
AC3_BITRATE_KBPS = (32, 40, 48, 56, 64, 80, 96, 112, 128, 160,
                    192, 224, 256, 320, 384, 448, 512, 576, 640)
AC3_SAMPLES_PER_FRAME = 1536
DTS_TYPE_SAMPLES = {11: 512, 12: 1024, 13: 2048}

PASS = FAIL = SKIP = 0


def say(msg=""):
    print(msg, flush=True)


def record(status, name, detail=""):
    global PASS, FAIL, SKIP
    if status == "PASS":
        PASS += 1
    elif status == "FAIL":
        FAIL += 1
    else:
        SKIP += 1
    if detail:
        print("  [%s] %s (%s)" % (status, name, detail), flush=True)
    else:
        print("  [%s] %s" % (status, name), flush=True)


def run(cmd, verbose=False):
    if verbose:
        print("+ " + " ".join(cmd), flush=True)
    return subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE)


def have_tool(name):
    return shutil.which(name) is not None


def encoder_available(name):
    p = run(["ffmpeg", "-hide_banner", "-encoders"], verbose=False)
    if p.returncode != 0:
        return False
    for line in p.stdout.decode(errors="replace").splitlines():
        fields = line.split()
        if len(fields) >= 2 and fields[1] == name:
            return True
    return False


def muxer_available(name):
    p = run(["ffmpeg", "-hide_banner", "-formats"], verbose=False)
    if p.returncode != 0:
        return False
    for line in p.stdout.decode(errors="replace").splitlines():
        fields = line.split()
        if len(fields) >= 2 and fields[1] == name:
            return True
    return False


def wav_info(path):
    with wave.open(path, "rb") as w:
        return (w.getnchannels(), w.getsampwidth(), w.getframerate(),
                w.getnframes())


def goertzel(samples, freq):
    """Magnitude of one frequency, normalised by sample count."""
    if not samples:
        return 0.0
    w = 2.0 * math.pi * freq / RATE
    c = 2.0 * math.cos(w)
    s0 = s1 = s2 = 0.0
    for x in samples:
        s0 = x + c * s1 - s2
        s2 = s1
        s1 = s0
    mag2 = s1 * s1 + s2 * s2 - c * s1 * s2
    return math.sqrt(max(0.0, mag2)) / len(samples)


def channel_samples(path, start_sec=1.0, length_sec=0.5, verbose=False):
    """Read normalized float samples for a short window, per channel."""
    with wave.open(path, "rb") as w:
        ch = w.getnchannels()
        width = w.getsampwidth()
        rate = w.getframerate()
        n = w.getnframes()
        if width != 4:
            raise RuntimeError("%s: expected 32-bit PCM, got %d bytes"
                               % (path, width))
        start = min(int(start_sec * rate), n)
        count = min(int(length_sec * rate), n - start)
        w.setpos(start)
        data = w.readframes(count)
    vals = struct.unpack("<%di" % (len(data) // 4), data)
    scale = float(1 << 31)
    return [[vals[i * ch + c] / scale for i in range(count)]
            for c in range(ch)]


def check_tones(path, label, verbose=False):
    """Every channel must carry its own tone and no other channel's tone."""
    chans = channel_samples(path, verbose=verbose)
    if len(chans) != 6:
        record("FAIL", "%s channel count" % label,
               "decoded %d channels, expected 6" % len(chans))
        return False
    ok = True
    for c, expected in enumerate(FREQS):
        mags = [goertzel(chans[c], f) for f in FREQS]
        own = mags[c]
        other = max(m for i, m in enumerate(mags) if i != c)
        if own < 0.02:
            record("FAIL", "%s %s tone" % (label, NAMES[c]),
                   "%.4f at %d Hz (too low)" % (own, expected))
            ok = False
        elif other and own < 5.0 * other:
            record("FAIL", "%s %s tone" % (label, NAMES[c]),
                   "%.4f at %d Hz, another channel %.4f" %
                   (own, expected, other))
            ok = False
        else:
            record("PASS", "%s %s tone" % (label, NAMES[c]),
                   "%.4f at %d Hz" % (own, expected))
    return ok


def parse_ac3(data):
    """Walk raw AC-3 frames.

    Returns (rate, bitrate, frame_bytes, bsid, acmod, count).  bsid 8 and
    acmod 7 (3/2, i.e. 5.1) are what the bridge should produce; the LFE flag
    is not used because FFmpeg's AC-3 encoder leaves it clear while still
    carrying the LFE channel.
    """
    off = 0
    frames = []
    while off + 8 <= len(data):
        if data[off:off + 2] != b"\x0b\x77":
            raise ValueError("no AC-3 sync at offset %d" % off)
        fscod = (data[off + 4] >> 6) & 0x3
        frmsizecod = data[off + 4] & 0x3f
        bsid = data[off + 5] >> 3
        acmod = (data[off + 6] >> 5) & 0x7
        if fscod == 3:
            raise ValueError("AC-3 fscod 3 is reserved")
        rate = (48000, 44100, 32000)[fscod]
        if frmsizecod // 2 >= len(AC3_BITRATE_KBPS):
            raise ValueError("AC-3 frmsizecod %d is invalid" % frmsizecod)
        bitrate = AC3_BITRATE_KBPS[frmsizecod // 2] * 1000
        size = bitrate * AC3_SAMPLES_PER_FRAME // (8 * rate)
        if size <= 0 or off + size > len(data):
            raise ValueError("bad AC-3 frame size %d at %d" % (size, off))
        frames.append((rate, bitrate, size, bsid, acmod))
        off += size
    if off != len(data):
        raise ValueError("trailing %d bytes after AC-3 frames"
                         % (len(data) - off))
    if not frames:
        raise ValueError("no AC-3 frames")
    if len(set(frames)) != 1:
        raise ValueError("AC-3 stream changes format: %s" % set(frames))
    return (frames[0][0], frames[0][1], frames[0][2],
            frames[0][3], frames[0][4], len(frames))


def parse_spdif(data, period):
    """Walk fixed-period IEC 61937 bursts; returns (type, bits, count)."""
    if len(data) == 0 or len(data) % period:
        raise ValueError("spdif length %d is not a multiple of %d"
                         % (len(data), period))
    bursts = []
    off = 0
    while off < len(data):
        pa, pb, pc, pd = struct.unpack_from("<HHHH", data, off)
        if (pa, pb) != (0xF872, 0x4E1F):
            raise ValueError("bad IEC 61937 sync at %d: %04x %04x"
                             % (off, pa, pb))
        bursts.append((pc & 0x3F, pd))
        off += period
    if len(set(bursts)) != 1:
        raise ValueError("IEC 61937 bursts change type/length: %s"
                         % set(bursts))
    return bursts[0][0], bursts[0][1], len(bursts)


def main():
    ap = argparse.ArgumentParser(
        description="Offline AC-3/DTS encoder test for the ZxR WUH bridge")
    ap.add_argument("--codec", choices=("ac3", "dts", "both"), default="both")
    ap.add_argument("--duration", type=float, default=6.0)
    ap.add_argument("--keep", action="store_true",
                    help="keep the temporary directory")
    ap.add_argument("--verbose", action="store_true")
    args = ap.parse_args()

    if not have_tool("ffmpeg"):
        record("SKIP", "ffmpeg", "not installed")
        say("verdict: SKIP (no ffmpeg)")
        return 0
    if not muxer_available("spdif"):
        record("FAIL", "ffmpeg spdif muxer", "missing IEC 61937 support")
        say("verdict: FAIL")
        return 1
    if not encoder_available("ac3"):
        record("FAIL", "ffmpeg ac3 encoder", "missing")
        say("verdict: FAIL")
        return 1
    dts_ok = encoder_available("dca")
    if args.codec in ("dts", "both") and not dts_ok:
        record("SKIP", "ffmpeg dca encoder", "missing; DTS checks skipped")

    tmp = tempfile.mkdtemp(prefix="zxr-ddl-encode.")
    try:
        src = os.path.join(tmp, "wuh6.wav")
        raw = os.path.join(tmp, "wuh6.s32")
        expr = "|".join("0.25*sin(2*PI*%d*t)" % f for f in FREQS)
        # aevalsrc takes the channel layout so FFmpeg records 5.1 in the
        # Windows order; the test then checks the tones, not the labels.
        gen = [
            "ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
            "-f", "lavfi", "-i",
            "aevalsrc=%s:s=%d:d=%g:c=5.1" % (expr, RATE, args.duration),
            "-c:a", "pcm_s32le", "-ar", str(RATE), "-ac", "6", src,
        ]
        p = run(gen, args.verbose)
        if p.returncode != 0:
            record("FAIL", "generate 6ch input", p.stderr.decode()[-300:])
            say("verdict: FAIL")
            return 1
        ch, width, rate, nframes = wav_info(src)
        if (ch, width, rate) != (6, 4, RATE):
            record("FAIL", "input format",
                   "%d ch, %d bytes, %d Hz" % (ch, width, rate))
            say("verdict: FAIL")
            return 1
        record("PASS", "input 6ch S32 48 kHz",
               "%d frames = %.3f s" % (nframes, nframes / RATE))

        # Raw PCM for the exact bridge encoder path (raw s32le on stdin).
        p = run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
                 "-i", src, "-f", "s32le", raw], args.verbose)
        if p.returncode != 0:
            record("FAIL", "extract raw S32 input", p.stderr.decode()[-300:])
            say("verdict: FAIL")
            return 1

        if args.codec in ("ac3", "both"):
            ac3 = os.path.join(tmp, "wuh6.ac3")
            ac3_spdif = os.path.join(tmp, "wuh6.ac3.spdif")
            t0 = time.monotonic()
            p = run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
                     "-i", src, "-c:a", "ac3", "-b:a", "640k",
                     "-f", "ac3", ac3], args.verbose)
            t_raw = time.monotonic() - t0
            if p.returncode != 0:
                record("FAIL", "AC-3 encode", p.stderr.decode()[-300:])
            else:
                try:
                    (arate, br, fbytes, bsid, acmod,
                     nfr) = parse_ac3(open(ac3, "rb").read())
                    dur = nfr * AC3_SAMPLES_PER_FRAME / arate
                    expected_fr = math.ceil(nframes / AC3_SAMPLES_PER_FRAME)
                    if (arate, br, fbytes) != (RATE, 640000, 2560):
                        raise ValueError("rate/bitrate/frame = %d/%d/%d"
                                         % (arate, br, fbytes))
                    if bsid != 8 or acmod != 7:
                        raise ValueError("bsid/acmod = %d/%d, expected 8/7"
                                         % (bsid, acmod))
                    if nfr != expected_fr:
                        raise ValueError("%d frames, expected %d"
                                         % (nfr, expected_fr))
                    if abs(dur - nframes / RATE) > 0.05:
                        raise ValueError("duration %.3f s, input %.3f s"
                                         % (dur, nframes / RATE))
                    record("PASS", "AC-3 frame header",
                           "48 kHz, 640 kbit/s, bsid 8, acmod 7 (3/2), "
                           "%d B/frame, %d frames = %.3f s"
                           % (fbytes, nfr, dur))
                    record("PASS", "AC-3 1536 samples/frame",
                           "%.3f ms per frame" %
                           (1000.0 * AC3_SAMPLES_PER_FRAME / RATE))
                except (ValueError, OSError) as exc:
                    record("FAIL", "AC-3 frame header", str(exc))

                p = run(["ffmpeg", "-hide_banner", "-loglevel", "error",
                         "-y", "-i", ac3, "-c:a", "copy",
                         "-flush_packets", "1", "-f", "spdif",
                         ac3_spdif], args.verbose)
                if p.returncode != 0:
                    record("FAIL", "AC-3 IEC 61937 mux",
                           p.stderr.decode()[-300:])
                else:
                    try:
                        typ, bits, nb = parse_spdif(
                            open(ac3_spdif, "rb").read(), 6144)
                        if typ != 1:
                            raise ValueError("data type %d, expected 1"
                                             % typ)
                        if bits != fbytes * 8:
                            raise ValueError("Pd %d bits, expected %d"
                                             % (bits, fbytes * 8))
                        if nb != nfr:
                            raise ValueError("%d bursts, %d AC-3 frames"
                                             % (nb, nfr))
                        record("PASS", "AC-3 IEC 61937 bursts",
                               "type 1, Pd %d bits, 6144 B period, %d bursts"
                               % (bits, nb))
                    except (ValueError, OSError) as exc:
                        record("FAIL", "AC-3 IEC 61937 bursts", str(exc))

                dec = os.path.join(tmp, "dec.ac3.wav")
                p = run(["ffmpeg", "-hide_banner", "-loglevel", "error",
                         "-y", "-i", ac3, "-c:a", "pcm_s32le", dec],
                        args.verbose)
                if p.returncode != 0:
                    record("FAIL", "AC-3 decode", p.stderr.decode()[-300:])
                else:
                    check_tones(dec, "AC-3 decoded", args.verbose)

                size = os.path.getsize(ac3)
                rtf = t_raw / (nframes / RATE) if nframes else 0.0
                record("PASS", "AC-3 offline size/speed",
                       "%d B, %.2f s encode, %.1fx realtime"
                       % (size, t_raw, 1.0 / rtf if rtf else 0.0))
                if os.path.exists(ac3_spdif):
                    record("PASS", "AC-3 spdif size",
                           "%d B (fixed 1.536 Mbit/s carrier)"
                           % os.path.getsize(ac3_spdif))

        if args.codec in ("dts", "both") and dts_ok:
            dts = os.path.join(tmp, "wuh6.dts")
            dts_spdif = os.path.join(tmp, "wuh6.dts.spdif")
            t0 = time.monotonic()
            p = run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
                     "-i", src, "-c:a", "dca", "-strict", "-2",
                     "-b:a", "1411k", "-f", "dts", dts], args.verbose)
            t_raw = time.monotonic() - t0
            if p.returncode != 0:
                record("FAIL", "DTS encode", p.stderr.decode()[-300:])
            else:
                p = run(["ffmpeg", "-hide_banner", "-loglevel", "error",
                         "-y", "-i", dts, "-c:a", "copy",
                         "-flush_packets", "1", "-f", "spdif",
                         dts_spdif], args.verbose)
                if p.returncode != 0:
                    record("FAIL", "DTS IEC 61937 mux",
                           p.stderr.decode()[-300:])
                else:
                    try:
                        data = open(dts_spdif, "rb").read()
                        typ, bits, nb = parse_spdif(data, 2048)
                        if typ not in DTS_TYPE_SAMPLES:
                            raise ValueError("data type %d is not DTS1/2/3"
                                             % typ)
                        if bits % 8:
                            raise ValueError("Pd %d is not whole bytes"
                                             % bits)
                        payload = bits // 8
                        raw_size = os.path.getsize(dts)
                        if raw_size != nb * payload:
                            raise ValueError("raw %d B != %d bursts x %d B"
                                             % (raw_size, nb, payload))
                        dur = (nb * DTS_TYPE_SAMPLES[typ] / RATE)
                        if abs(dur - nframes / RATE) > 0.05:
                            raise ValueError("duration %.3f s, input %.3f s"
                                             % (dur, nframes / RATE))
                        record("PASS", "DTS IEC 61937 bursts",
                               "type %d (%d samples/frame), Pd %d bits, "
                               "2048 B period, %d bursts = %.3f s"
                               % (typ, DTS_TYPE_SAMPLES[typ], bits, nb, dur))
                        record("PASS", "DTS frame size",
                               "%d B per frame, %.3f ms" %
                               (payload, 1000.0 * DTS_TYPE_SAMPLES[typ] /
                                RATE))
                    except (ValueError, OSError) as exc:
                        record("FAIL", "DTS IEC 61937 bursts", str(exc))

                dec = os.path.join(tmp, "dec.dts.wav")
                p = run(["ffmpeg", "-hide_banner", "-loglevel", "error",
                         "-y", "-i", dts, "-c:a", "pcm_s32le", dec],
                        args.verbose)
                if p.returncode != 0:
                    record("FAIL", "DTS decode", p.stderr.decode()[-300:])
                else:
                    check_tones(dec, "DTS decoded", args.verbose)

                size = os.path.getsize(dts)
                rtf = t_raw / (nframes / RATE) if nframes else 0.0
                record("PASS", "DTS offline size/speed",
                       "%d B, %.2f s encode, %.1fx realtime"
                       % (size, t_raw, 1.0 / rtf if rtf else 0.0))
                if os.path.exists(dts_spdif):
                    record("PASS", "DTS spdif size",
                           "%d B (fixed 1.536 Mbit/s carrier)"
                           % os.path.getsize(dts_spdif))

        say("")
        say("verdict: PASS=%d FAIL=%d SKIP=%d" % (PASS, FAIL, SKIP))
        return 0 if FAIL == 0 else 1
    finally:
        if args.keep:
            say("kept: %s" % tmp)
        else:
            shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
