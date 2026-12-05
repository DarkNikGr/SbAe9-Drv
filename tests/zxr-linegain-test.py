#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""
ZxR DBpro RCA line-in mute / regression test.

Current drivers expose the DBpro RCA input as a mute-only pin (PCM 6,
codec 2, pin 0x11) through "Rear RCA In Mute Switch" (on = unmuted).
The old "Line In Capture Volume" was removed: ADC 0x08's input amp reads
back but is not in the captured path.  If an older build still exposes
that control, the gain sweep runs as a compatibility check; otherwise the
script says so and tests the mute plus the optical/mic/optical-out paths.

The card's front RCA output is expected to be looped into the DBpro RCA
input (male-male stereo RCA) for the signal checks.  No sudo is used.  If
PipeWire / the sbae9-audiomon user service hold the card, pass
--free-devices to stop them for the duration and have them restarted
afterwards (user services only).

Use --check-controls to verify the card, driver and control surface
without opening any PCM (safe on a busy desktop).

Exit codes:
  0  pass
  1  gain or mute test failed
  2  card / driver / required control missing
  3  audio devices busy
  4  self-loop not detected
  5  a regression test failed
"""

import argparse
import json
import math
import os
import re
import shutil
import signal
import struct
import subprocess
import sys
import tempfile
import time
import wave

CARD = "ZxR"
TONE_HZ = 1000.0
RATE = 48000
CAPTURE_DEV = 6       # Sound Blaster ZxR DBpro Rear RCA In (DBpro RCA)
OPTICAL_IN_DEV = 3    # Sound Blaster ZxR DBpro Optical In
OPTICAL_OUT_DEV = 4   # Sound Blaster ZxR DBpro Optical Out
MIC_CAPTURE_DEV = 0   # ZxR ACM capture (mic)
PLAYBACK_DEV = 0      # ZxR ACM playback (Speakers)

VOL_CONTROL = "Line In Capture Volume"  # legacy build only; optional
# The current control is the pin-0x11 mute.  The first name is the fixed
# driver; the others are accepted for older builds.
MUTE_CONTROLS = ("Rear RCA In Mute Switch", "Line In Mute Switch", "Line In Capture Switch")
SW_CONTROL = MUTE_CONTROLS[0]
SWEEP = [0, 30, 60, 90, 99]

# Controls we change and must restore.  The legacy volume is included only
# so an older build that still exposes it is restored; snapshot() skips a
# missing control and restore() skips a control that is not in the snapshot.
SNAPSHOT_CONTROLS = [
    "Output Select",
    "Speaker Config",
    "Master Playback Volume",
    VOL_CONTROL,
    "Rear RCA In Mute Switch",
    "Line In Mute Switch",
    "Line In Capture Switch",
    "Capture Volume",
    "Capture Switch",
    "Mic Gain Capture Volume",
]

TMP = None
_cleanup = []


def run(cmd, **kw):
    return subprocess.run(cmd, text=True, stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE, **kw)


def out(cmd, **kw):
    p = run(cmd, **kw)
    return p.returncode, p.stdout.strip(), p.stderr.strip()


def card_index():
    try:
        text = open("/proc/asound/cards", encoding="utf-8").read()
    except OSError:
        return None
    m = re.search(r"^\s*(\d+)\s+\[%s\s*\]:\s*(.+)$" % re.escape(CARD),
                  text, re.MULTILINE)
    return int(m.group(1)) if m else None


def driver_name(idx):
    try:
        for line in open("/proc/asound/cards", encoding="utf-8"):
            if "[%s " % CARD in line or "[%s]" % CARD in line:
                return line.rstrip()
    except OSError:
        pass
    return ""


def control_exists(name):
    p = run(["amixer", "-c", CARD, "cget", "name=%s" % name])
    return p.returncode == 0


def cget(name):
    p = run(["amixer", "-c", CARD, "cget", "name=%s" % name])
    if p.returncode != 0:
        return None
    txt = p.stdout
    m = re.search(r"^  : values=(.+)$", txt, re.MULTILINE)
    if not m:
        return None
    vals = m.group(1).strip()
    if re.fullmatch(r"-?\d+(,-?\d+)*", vals):
        return [int(x) for x in vals.split(",")]
    return vals


def cset(name, value):
    p = run(["amixer", "-c", CARD, "cset", "name=%s" % name, str(value)])
    return p.returncode == 0


def control_range(name):
    """Return (min, max, min_db, step_db) from amixer cget, or None."""
    p = run(["amixer", "-c", CARD, "cget", "name=%s" % name])
    if p.returncode != 0:
        return None
    txt = p.stdout
    m = re.search(r"min=(-?\d+),max=(-?\d+)", txt)
    if not m:
        return None
    lo, hi = int(m.group(1)), int(m.group(2))
    m = re.search(r"dBscale-min=(-?[\d.]+)dB,step=([\d.]+)dB", txt)
    min_db = float(m.group(1)) if m else 0.0
    step_db = float(m.group(2)) if m else 0.0
    return lo, hi, min_db, step_db


def sweep_points(lo, hi):
    """Five points from lo to hi, rounded to control steps."""
    span = hi - lo
    vals = [lo + int(math.floor(span * f + 0.5))
            for f in (0.0, 0.25, 0.5, 0.75, 1.0)]
    return sorted(set(vals))


def snapshot():
    snap = {}
    for name in SNAPSHOT_CONTROLS:
        v = cget(name)
        if v is not None:
            snap[name] = v
    return snap


def restore(snap):
    failures = []
    # controls with other controls depending on them last-to-first
    for name in reversed(SNAPSHOT_CONTROLS):
        if name not in snap:
            continue
        v = snap[name]
        val = ",".join(str(x) for x in v) if isinstance(v, list) else v
        if not cset(name, val):
            failures.append(name)
    return failures


def free_user_audio():
    """Stop user audio services holding the card.  Returns a restart list."""
    restart = []
    # sbae9-audiomon is a desktop app, not a systemd unit.  Kill only the
    # interpreter running its package, never this script or its parent.
    p = run(["pgrep", "-f", "from audiomon.__main__ import main"])
    if p.returncode == 0:
        me = {os.getpid(), os.getppid()}
        for tok in p.stdout.split():
            try:
                pid = int(tok)
            except ValueError:
                continue
            if pid not in me:
                run(["kill", "-TERM", str(pid)])
        restart.append(("audiomon", None))
    for unit in ("pipewire-pulse.socket", "pipewire-pulse.service",
                 "pipewire.socket", "pipewire.service",
                 "wireplumber.service"):
        st = run(["systemctl", "--user", "is-active", unit])
        if st.returncode == 0 and st.stdout.strip() == "active":
            run(["systemctl", "--user", "stop", unit])
            restart.append(("systemd", unit))
    time.sleep(1.5)
    return restart


def restore_user_audio(restart):
    for kind, unit in reversed(restart):
        if kind == "systemd":
            run(["systemctl", "--user", "start", unit])
    # The audiomon app is restarted by the desktop session / command app;
    # don't guess its launcher here.


def devices_busy():
    if not shutil.which("fuser"):
        return False
    for dev in ("/dev/snd/pcmC%dD%dp" % (card_index() or 4, PLAYBACK_DEV),
                "/dev/snd/pcmC%dD%dc" % (card_index() or 4, CAPTURE_DEV)):
        p = run(["fuser", dev])
        if p.returncode == 0:
            return True
    return False


def make_tone(path, seconds=20.0, amp=0.25, channels=2, rate=RATE):
    n = int(seconds * rate)
    frames = bytearray()
    # 1 kHz at amp full scale, S32_LE; same on every channel.
    scale = int(amp * 2147483647)
    step = 2.0 * math.pi * TONE_HZ / rate
    for i in range(n):
        s = int(scale * math.sin(step * i))
        packed = struct.pack("<i", s)
        frames += packed * channels
    w = wave.open(path, "wb")
    w.setnchannels(channels)
    w.setsampwidth(4)
    w.setframerate(rate)
    w.writeframes(bytes(frames))
    w.close()


def read_wav(path):
    w = wave.open(path, "rb")
    ch = w.getnchannels()
    sw = w.getsampwidth()
    rate = w.getframerate()
    raw = w.readframes(w.getnframes())
    w.close()
    if sw == 4:
        vals = struct.unpack("<%di" % (len(raw) // 4), raw)
        div = 2147483648.0
    elif sw == 2:
        vals = struct.unpack("<%dh" % (len(raw) // 2), raw)
        div = 32768.0
    else:
        raise ValueError("unsupported sample width %d" % sw)
    left = vals[0::ch]
    right = vals[1::ch] if ch > 1 else left
    return ([v / div for v in left], [v / div for v in right], rate)


def goertzel(x, freq, rate):
    if not x:
        return 0.0
    n = len(x)
    k = int(0.5 + n * freq / rate)
    w = 2.0 * math.pi * k / n
    c = 2.0 * math.cos(w)
    s1 = s2 = 0.0
    for v in x:
        s0 = v + c * s1 - s2
        s2 = s1
        s1 = s0
    p = s1 * s1 + s2 * s2 - c * s1 * s2
    return math.sqrt(max(0.0, p)) / n


def analyse(path):
    l, r, rate = read_wav(path)
    rms_l = math.sqrt(sum(v * v for v in l) / len(l)) if l else 0.0
    rms_r = math.sqrt(sum(v * v for v in r) / len(r)) if r else 0.0
    peak = max((abs(v) for v in l), default=0.0)
    g_l = goertzel(l, TONE_HZ, rate)
    g_r = goertzel(r, TONE_HZ, rate)
    # Broadband check at two nearby non-tone frequencies for a tone/noise ratio.
    n1 = goertzel(l, 700.0, rate)
    n2 = goertzel(l, 1300.0, rate)
    noise = max((n1 + n2) / 2.0, 1e-12)
    return {
        "rms_l": rms_l, "rms_r": rms_r, "peak": peak,
        "goertzel_l": g_l, "goertzel_r": g_r,
        "tone_over_noise": g_l / noise,
        "db_rms_l": 20.0 * math.log10(rms_l) if rms_l > 0 else -999.0,
    }


def capture(dev, seconds, path):
    # arecord -d takes whole seconds; round up so 1.5 s is 2 s.
    dur = max(1, int(math.ceil(seconds)))
    p = run(["arecord", "-q", "-D", "hw:%s,%d" % (CARD, dev),
             "-f", "S32_LE", "-c", "2", "-r", str(RATE),
             "-d", str(dur), path])
    return p.returncode == 0, p.stderr.strip()


def play(dev, path):
    return run(["aplay", "-q", "-D", "hw:%s,%d" % (CARD, dev),
                "-f", "S32_LE", "-c", "2", "-r", str(RATE), path])


def play_bg(dev, path):
    return subprocess.Popen(["aplay", "-q", "-D", "hw:%s,%d" % (CARD, dev),
                             "-f", "S32_LE", "-c", "2", "-r", str(RATE),
                             path],
                            stdout=subprocess.DEVNULL,
                            stderr=subprocess.DEVNULL)


def stop(proc):
    if proc is None:
        return
    if proc.poll() is None:
        proc.send_signal(signal.SIGTERM)
        try:
            proc.wait(timeout=2)
        except subprocess.TimeoutExpired:
            proc.kill()


def fmt_db(v):
    return "-inf" if v is None else "%+.2f" % v


def main():
    global TMP
    ap = argparse.ArgumentParser(
        description="ZxR DBpro RCA line-in mute/gain/regression test",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="Loop the ZxR front RCA output into the DBpro RCA input.\n"
               "Exit: 0 pass, 1 gain/mute fail, 2 card/driver/control missing,\n"
               "      3 busy, 4 no self-loop, 5 regression fail.")
    ap.add_argument("--seconds", type=float, default=1.0,
                    help="capture length per step (default 1.0)")
    ap.add_argument("--free-devices", action="store_true",
                    help="stop user PipeWire/audiomon for the test, "
                         "restart PipeWire afterwards")
    ap.add_argument("--skip-regression", action="store_true",
                    help="skip optical/mic/optical-out checks")
    ap.add_argument("--check-controls", action="store_true",
                    help="verify card/driver/controls and exit without "
                         "opening any PCM (safe on a busy desktop)")
    ap.add_argument("--json", metavar="PATH", help="write results as JSON")
    args = ap.parse_args()

    TMP = tempfile.mkdtemp(prefix="zxr-linegain-")
    _cleanup.append(lambda: shutil.rmtree(TMP, ignore_errors=True))

    report = {"card": CARD, "pass": False, "checks": {}, "errors": []}
    missing_tools = [t for t in ("amixer", "aplay", "arecord")
                     if not shutil.which(t)]
    if missing_tools:
        print("FAIL: missing required tool(s): %s" % ", ".join(missing_tools))
        print("      install alsa-utils (amixer/aplay/arecord)")
        return 2
    idx = card_index()
    print("== preflight ==")
    if idx is None:
        print("FAIL: card id ZxR not found in /proc/asound/cards")
        return 2
    print("card: %d (%s)" % (idx, driver_name(idx) or "?"))
    print("driver: snd-hda-codec-creative-ae9 loaded: %s" %
          ("yes" if os.path.exists(
              "/sys/module/snd_hda_codec_creative_ae9") else "no"))

    sw_present = next((n for n in MUTE_CONTROLS if control_exists(n)), None)
    if not sw_present:
        print("FAIL: missing line-in mute control (%s)" %
              " / ".join(MUTE_CONTROLS))
        print("      the ZxR driver is not loaded or predates the mute-only build")
        report["errors"].append("required mute control missing")
        return 2
    global SW_CONTROL
    SW_CONTROL = sw_present
    vol_present = control_exists(VOL_CONTROL)
    print("mute control: %s = %s" % (SW_CONTROL, cget(SW_CONTROL)))
    if vol_present:
        print("volume control: %s = %s" %
              (VOL_CONTROL, cget(VOL_CONTROL)))
        rg = control_range(VOL_CONTROL)
        if not rg:
            print("FAIL: cannot read %s's range/TLV" % VOL_CONTROL)
            return 2
        vol_lo, vol_hi, min_db, step_db = rg
        if step_db <= 0.0:
            step_db = 1.0
        zero = int(round(-min_db / step_db))
        zero = max(vol_lo, min(vol_hi, zero))
        points = sweep_points(vol_lo, vol_hi)
        expected_span = (vol_hi - vol_lo) * step_db
        print("range %d..%d, %.2f dB/step, 0 dB at %d, "
              "expected full span %+.2f dB" %
              (vol_lo, vol_hi, step_db, zero, expected_span))
    else:
        print("volume control: absent (current driver: mute-only; the "
              "ADC 0x08 amp is not in the RCA path)")
        print("                testing the pin-0x11 mute only")
        vol_lo = vol_hi = zero = 0
        step_db = expected_span = 0.0
        points = []

    if args.check_controls:
        print("\ncontrol check: PASS (no PCM was opened)")
        report["pass"] = True
        report["checks"]["control_check"] = True
        if args.json:
            with open(args.json, "w", encoding="utf-8") as f:
                json.dump(report, f, indent=2)
            print("wrote %s" % args.json)
        return 0

    snap = snapshot()
    restart = []
    if devices_busy():
        print("devices busy (PipeWire/audiomon or another app holds the PCMs)")
        if not args.free_devices:
            print("FAIL: rerun with --free-devices (stops user audio services)")
            return 3
        restart = free_user_audio()
        if devices_busy():
            print("FAIL: devices still busy after stopping user services")
            return 3

    tone = os.path.join(TMP, "tone.wav")
    tone_short = os.path.join(TMP, "tone_short.wav")
    tone_len = max(20.0, 5.0 * (args.seconds + 1.0) + 8.0)
    make_tone(tone, seconds=tone_len)
    make_tone(tone_short, seconds=1.5)
    try:
        # Known-good routing for the physical loop.  Writes can fail with
        # EIO/EBUSY if the card is in a bad power/DSP state; say so instead
        # of silently measuring a muted path.
        setup = [("Output Select", "Speakers"),
                 ("Speaker Config", "2.0"),
                 ("Master Playback Volume", "90,90")]
        if vol_present:
            setup.append((VOL_CONTROL, "%d,%d" % (zero, zero)))
        setup += [(SW_CONTROL, "on"),
                  ("Capture Volume", "90,90"),
                  ("Capture Switch", "on")]
        for name, value in setup:
            if not cset(name, value):
                print("FAIL: cannot set '%s' (%s); card control write "
                      "failed (EIO/EBUSY). Reload the driver, then rerun."
                      % (name, value))
                report["errors"].append("control write failed: %s" % name)
                return 3

        # --- self-loop ---------------------------------------------------
        print("\n== self-loop check (hw:%s,0 -> hw:%s,%d) ==" %
              (CARD, CARD, CAPTURE_DEV))
        proc = play_bg(PLAYBACK_DEV, tone)
        time.sleep(0.6)
        loop_wav = os.path.join(TMP, "loop.wav")
        ok, err = capture(CAPTURE_DEV, 1.0, loop_wav)
        stop(proc)
        if not ok:
            print("FAIL: capture hw:%s,%d: %s" % (CARD, CAPTURE_DEV, err))
            report["errors"].append("capture failed")
            return 3
        m = analyse(loop_wav)
        report["checks"]["self_loop"] = m
        print("1 kHz: L %.6g R %.6g  RMS %.2f dBFS  tone/noise %.1f" %
              (m["goertzel_l"], m["goertzel_r"], m["db_rms_l"],
               m["tone_over_noise"]))
        if m["db_rms_l"] < -45.0 or m["tone_over_noise"] < 8.0:
            print("FAIL: no tone on the DBpro RCA input.")
            print("      check: front RCA out -> DBpro RCA in, "
                  "Output Select=Speakers, Speaker Config=2.0")
            report["errors"].append("no self-loop")
            return 4
        print("OK: self-loop present")

        if vol_present:
            # --- gain sweep --------------------------------------------------
            print("\n== gain sweep ==")
            print("%4s %12s %12s %10s %10s %8s" %
                  ("vol", "RMS", "1kHz L", "dBFS", "step dB", "expect"))
            sweep = []
            proc = play_bg(PLAYBACK_DEV, tone)
            time.sleep(0.6)
            for v in points:
                if not cset(VOL_CONTROL, "%d,%d" % (v, v)):
                    stop(proc)
                    print("FAIL: cannot set %s to %d (card control write failed)"
                          % (VOL_CONTROL, v))
                    report["errors"].append("control write failed at %d" % v)
                    return 3
                time.sleep(0.25)
                path = os.path.join(TMP, "vol_%d.wav" % v)
                ok, err = capture(CAPTURE_DEV, args.seconds, path)
                if not ok:
                    stop(proc)
                    print("FAIL: capture at volume %d: %s" % (v, err))
                    report["errors"].append("capture failed at %d" % v)
                    return 3
                a = analyse(path)
                a["vol"] = v
                a["set"] = cget(VOL_CONTROL)
                sweep.append(a)
            stop(proc)

            prev = None
            for a in sweep:
                step = None if prev is None else a["db_rms_l"] - prev["db_rms_l"]
                expect = None if prev is None else (a["vol"] - prev["vol"]) * step_db
                print("%4d %12.6g %12.6g %10.2f %10s %8s" %
                      (a["vol"], a["rms_l"], a["goertzel_l"], a["db_rms_l"],
                       fmt_db(step) if step is not None else "-",
                       ("%+.2f" % expect) if expect is not None else "-"))
                a["step_db"] = step
                prev = a
            report["checks"]["sweep"] = sweep

            # The control must move the level over the range the TLV advertises
            # (0.75 dB/step on the real amp; 1 dB/step on the old control).
            span = sweep[-1]["db_rms_l"] - sweep[0]["db_rms_l"]
            v_first, v_last = sweep[0]["vol"], sweep[-1]["vol"]
            span_expect = (v_last - v_first) * step_db
            slope = None
            if v_last != v_first:
                slope = span / float(v_last - v_first)
            report["checks"]["span_db"] = span
            report["checks"]["slope_db_per_step"] = slope
            print("\nspan %d..%d: %+.2f dB (expected %+.2f); "
                  "slope: %s dB/step (expected %.3f)" %
                  (v_first, v_last, span, span_expect,
                   "n/a" if slope is None else "%.3f" % slope, step_db))
            gain_ok = (span_expect > 0.0 and span >= 0.75 * span_expect and
                       slope is not None and
                       abs(slope - step_db) <= max(0.2, 0.25 * step_db))
            report["checks"]["gain_ok"] = gain_ok
            if not gain_ok:
                print("FAIL: the line-in volume does not change the capture "
                      "level (or the slope is wrong).")
            else:
                print("OK: gain steps follow the TLV (%.2f dB/step)" % step_db)
        else:
            print("\n== gain sweep ==")
            print("SKIP: no Line In Capture Volume; this hardware has "
                  "no accessible gain (ADC 0x08 amp is not in the RCA "
                  "path). The pin mute is tested below.")
            gain_ok = True
            report["checks"]["gain_skipped"] = True

        # --- mute / unmute ----------------------------------------------
        print("\n== mute / unmute ==")
        if vol_present:
            cset(VOL_CONTROL, "%d,%d" % (zero, zero))
        cset(SW_CONTROL, "on")
        time.sleep(0.3)
        proc = play_bg(PLAYBACK_DEV, tone)
        time.sleep(0.5)
        on_wav = os.path.join(TMP, "mute_on.wav")
        ok, err = capture(CAPTURE_DEV, 1.0, on_wav)
        if not ok:
            stop(proc)
            print("FAIL: capture (unmuted): %s" % err)
            report["errors"].append("capture failed (mute on)")
            return 3
        on = analyse(on_wav)
        cset(SW_CONTROL, "off")
        time.sleep(0.3)
        off_wav = os.path.join(TMP, "mute_off.wav")
        ok, err = capture(CAPTURE_DEV, 1.0, off_wav)
        cset(SW_CONTROL, "on")
        if not ok:
            stop(proc)
            print("FAIL: capture (muted): %s" % err)
            report["errors"].append("capture failed (mute off)")
            return 3
        off = analyse(off_wav)
        drop = on["db_rms_l"] - off["db_rms_l"]
        cset(SW_CONTROL, "on")
        time.sleep(0.3)
        back_wav = os.path.join(TMP, "mute_back.wav")
        ok, _ = capture(CAPTURE_DEV, 1.0, back_wav)
        back = analyse(back_wav) if ok else None
        stop(proc)
        print("on: %.2f dBFS, off: %.2f dBFS, drop %.1f dB, "
              "back on: %s dBFS" %
              (on["db_rms_l"], off["db_rms_l"], drop,
               "%.2f" % back["db_rms_l"] if back else "capture failed"))
        report["checks"]["mute"] = {"on_db": on["db_rms_l"],
                                    "off_db": off["db_rms_l"],
                                    "drop_db": drop}
        mute_ok = drop >= 30.0 and back is not None and \
            abs(back["db_rms_l"] - on["db_rms_l"]) < 6.0
        report["checks"]["mute_ok"] = mute_ok
        print("OK: mute drops the capture and unmute restores it"
              if mute_ok else
              "FAIL: the mute switch does not gate the capture")

        reg_ok = True
        if not args.skip_regression:
            print("\n== regression ==")
            # Mic capture on device 0 (same PCM as Speakers, capture side).
            mic_wav = os.path.join(TMP, "mic.wav")
            ok, err = capture(MIC_CAPTURE_DEV, 1.0, mic_wav)
            if ok:
                mm = analyse(mic_wav)
                print("mic hw:%s,%d: opened, RMS %.2f dBFS" %
                      (CARD, MIC_CAPTURE_DEV, mm["db_rms_l"]))
                report["checks"]["mic"] = mm
            else:
                print("FAIL: mic capture hw:%s,%d: %s" %
                      (CARD, MIC_CAPTURE_DEV, err))
                report["errors"].append("mic capture failed")
                reg_ok = False

            # Optical out: aplay must accept the S/PDIF PCM.
            p = play(OPTICAL_OUT_DEV, tone_short)
            if p.returncode == 0:
                print("optical out hw:%s,%d: playback accepted" %
                      (CARD, OPTICAL_OUT_DEV))
                report["checks"]["optical_out"] = True
            else:
                print("FAIL: optical out hw:%s,%d: %s" %
                      (CARD, OPTICAL_OUT_DEV, p.stderr.strip()))
                report["checks"]["optical_out"] = False
                report["errors"].append("optical out failed")
                reg_ok = False

            # Optical in: only meaningful with a TOSLINK loopback.
            opt_wav = os.path.join(TMP, "optical.wav")
            proc = play_bg(OPTICAL_OUT_DEV, tone)
            time.sleep(0.6)
            ok, err = capture(OPTICAL_IN_DEV, 1.5, opt_wav)
            stop(proc)
            if not ok:
                print("SKIP: optical in hw:%s,%d: %s" %
                      (CARD, OPTICAL_IN_DEV, err))
                report["checks"]["optical_in"] = "skip"
            else:
                om = analyse(opt_wav)
                report["checks"]["optical_in"] = om
                if om["db_rms_l"] > -45 and om["tone_over_noise"] > 8:
                    print("optical in: 1 kHz RMS %.2f dBFS (loopback OK)" %
                          om["db_rms_l"])
                else:
                    print("SKIP: optical in silent (no TOSLINK loopback); "
                          "device opened without error")
                    report["checks"]["optical_in"] = "no-loop"
            report["checks"]["regression_ok"] = reg_ok

        report["pass"] = bool(gain_ok and mute_ok and reg_ok)
        print("\n== result ==")
        if report["pass"] and not vol_present:
            print("PASS (mute-only: no accessible line-in gain)")
        else:
            print("PASS" if report["pass"] else "FAIL")
        if args.json:
            with open(args.json, "w", encoding="utf-8") as f:
                json.dump(report, f, indent=2)
            print("wrote %s" % args.json)
        if not report["pass"]:
            return 5 if (not reg_ok) else 1
        return 0
    finally:
        fails = restore(snap)
        if fails:
            print("warning: could not restore: %s" % ", ".join(fails))
        restore_user_audio(restart)
        for f in _cleanup:
            f()


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        print("\ninterrupted")
        sys.exit(130)
