#!/usr/bin/env python3
"""ZxR speaker-tuning hardware test: distance, bass redirect, full range.

Wiring used here:

    ZxR front RCA L/R  ->  DBpro RCA line-in
    playback: hw:ZxR,0 (Speakers, Speaker Config 5.1)
    capture : hw:ZxR,6 (DBpro RCA line-in, S32_LE, 48 kHz, 2 ch)

The Center/Sub and Rear jacks are not looped, so those outputs cannot be
measured.  The front pair is measured in one take with Front L and Front R
at different Speaker Distance values; that makes the R channel an in-capture
0 cm reference and removes capture-start jitter.

No sudo, no module load, no install.  Only mixer controls are changed and
every one is restored.  If a PCM is busy, --release-pipewire stops only the
user's PipeWire/WirePlumber units and restarts them afterwards.

Commands:
    preflight   card, driver, PCMs and speaker-tuning controls
    distance    click train, Front L/R distance 0/100/500 cm
    bass        front-only 80 Hz (plus 60/100 Hz) with Bass Redirect on/off
    fullrange   same 80 Hz front test with Full-Range Front/Rear on/off
    all         distance + bass + fullrange
"""

from __future__ import annotations

import argparse
import array
import math
import os
import random
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import wave

try:
    import numpy as np
except Exception as exc:  # pragma: no cover - the analysis needs numpy
    print("ERROR: this harness needs numpy for FFT cross-correlation: "
          f"{exc}", file=sys.stderr)
    raise SystemExit(2)

CARD = "ZxR"
PLAYBACK = "hw:ZxR,0"
CAPTURE = "hw:ZxR,6"
RATE = 48000
CAP_CHANNELS = 2
CAP_FORMAT = "S32_LE"
SPEED_CM_PER_MS = 34.029  # 340.29 m/s

CLICK_MS = 1.0
CLICK_PERIOD_MS = 100.0
CLICK_DURATION = 3.0
CLICK_AMP = 0.50

TONE_DURATION = 2.0
TONE_AMP = 0.12
MASTER_DB = -18.0

SPEAKERS = ("Front L", "Front R", "Center", "Sub", "Rear L", "Rear R")
LEVEL_CONTROLS = tuple(f"Speaker Level {name} Volume" for name in SPEAKERS)
DISTANCE_CONTROLS = tuple(f"Speaker Distance {name}" for name in SPEAKERS)
TOUCHED_CONTROLS = (
    ("Output Select", "Speaker Config", "Master")
    + LEVEL_CONTROLS
    + DISTANCE_CONTROLS
    + (
        "Bass Redirect Switch",
        "Bass Redirect Crossover",
        "Full-Range Front Speakers",
        "Full-Range Rear Speakers",
    )
)
SWITCH_CONTROLS = {
    "Bass Redirect Switch",
    "Full-Range Front Speakers",
    "Full-Range Rear Speakers",
}
SWITCH_SIMPLE = {name.removesuffix(" Switch") for name in SWITCH_CONTROLS}
EXPECTED_RANGE = {
    **{name: (-12, 12) for name in LEVEL_CONTROLS},
    **{name: (0, 500) for name in DISTANCE_CONTROLS},
    "Bass Redirect Crossover": (10, 1000),
    "Bass Redirect Switch": (0, 1),
    "Full-Range Front Speakers": (0, 1),
    "Full-Range Rear Speakers": (0, 1),
}

PCM_GUID = bytes.fromhex("0100000000001000800000aa00389b71")


class Fail(RuntimeError):
    pass


class Skip(RuntimeError):
    pass


def env() -> dict[str, str]:
    e = os.environ.copy()
    e["LC_ALL"] = "C"
    e["LANG"] = "C"
    return e


def run(cmd: list[str]) -> subprocess.CompletedProcess:
    return subprocess.run(
        cmd, text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        stdin=subprocess.DEVNULL, env=env(),
    )


def check_tools() -> None:
    missing = [n for n in ("amixer", "aplay", "arecord") if not shutil.which(n)]
    if missing:
        raise Skip("missing command(s): " + ", ".join(missing) + " (alsa-utils)")


def card_index() -> int:
    try:
        text = open("/proc/asound/cards", encoding="utf-8").read()
    except OSError as exc:
        raise Skip(f"cannot read /proc/asound/cards: {exc}") from exc
    for line in text.splitlines():
        m = re.match(r"^\s*(\d+)\s+\[([^\]]+)\]\s*:", line)
        if m and m.group(2).strip() == CARD:
            return int(m.group(1))
    raise Skip("ALSA card ZxR not found (see `cat /proc/asound/cards`)")


def pcm_state(idx: int, dev: int, direction: str) -> str:
    letter = "p" if direction == "playback" else "c"
    path = f"/proc/asound/card{idx}/pcm{dev}{letter}/sub0/status"
    try:
        text = open(path, encoding="utf-8").read().strip()
    except OSError:
        return "missing"
    if not text:
        return "unknown"
    m = re.search(r"state:\s*(\w+)", text)
    if m:
        return m.group(1)
    return text.splitlines()[0].split()[0]


def start_pipewire(stopped: list[str]) -> None:
    if not stopped:
        return
    order = (
        "pipewire.service", "pipewire-pulse.service", "wireplumber.service",
        "pipewire.socket", "pipewire-pulse.socket",
    )
    print("Restarting user PipeWire/WirePlumber...")
    for unit in order:
        if unit in stopped:
            run(["systemctl", "--user", "start", unit])
    time.sleep(0.5)


def ensure_pcms_free(release: bool) -> list[str]:
    idx = card_index()
    busy = []
    for dev, direction in ((0, "playback"), (6, "capture")):
        state = pcm_state(idx, dev, direction)
        if state != "closed":
            busy.append(f"{direction} hw:ZxR,{dev} state={state}")
    if not busy:
        return []

    msg = ["PCM(s) busy: " + ", ".join(busy)]
    if not release:
        msg += [
            "Stop the owning application, or rerun with --release-pipewire "
            "to stop only user PipeWire/WirePlumber (no sudo).",
        ]
        raise Skip("\n".join(msg))
    if not shutil.which("systemctl"):
        raise Skip("\n".join(msg + ["systemctl is not available"]))

    units = (
        "pipewire.socket", "pipewire-pulse.socket", "wireplumber.service",
        "pipewire-pulse.service", "pipewire.service",
    )
    stopped = []
    for unit in units:
        active = run(["systemctl", "--user", "is-active", "--quiet", unit]).returncode == 0
        if active:
            if run(["systemctl", "--user", "stop", unit]).returncode == 0:
                stopped.append(unit)
    time.sleep(0.5)
    still = []
    for dev, direction in ((0, "playback"), (6, "capture")):
        state = pcm_state(idx, dev, direction)
        if state != "closed":
            still.append(f"{direction} hw:ZxR,{dev} state={state}")
    if still:
        start_pipewire(stopped)
        raise Skip("PCM still busy after stopping user PipeWire: "
                   + ", ".join(still))
    print("Stopped user PipeWire/WirePlumber for the test.")
    return stopped


class Control:
    def __init__(self, name: str, kind: str, value, limits=None):
        self.name = name
        self.kind = kind
        self.value = value
        self.limits = limits


def _limits(text: str) -> tuple[int, int] | None:
    m = re.search(r"Limits:\s+(?:(?:Playback|Capture)\s+)?(-?\d+)\s+-\s+(-?\d+)", text)
    return (int(m.group(1)), int(m.group(2))) if m else None


def simple_name(name: str) -> str:
    """ALSA's simple mixer names strip the HDA " Volume"/" Switch" suffix."""
    for suffix in (" Volume", " Switch"):
        if name.endswith(suffix):
            return name[:-len(suffix)]
    return name


def read_control(name: str) -> Control:
    sname = simple_name(name)
    proc = run(["amixer", "-c", CARD, "sget", sname])
    if proc.returncode != 0:
        raise FileNotFoundError(name)
    text = proc.stdout
    if "Items:" in text:
        m = re.search(r"Item0:\s*'([^']*)'", text)
        if not m:
            raise Fail(f"cannot parse enum {name}")
        return Control(sname, "enum", m.group(1))
    if re.search(r"\[(?:on|off)\]", text):
        m = re.search(r"\[(on|off)\]", text)
        return Control(sname, "switch", 1 if m.group(1) == "on" else 0,
                       (0, 1))
    nums = [int(v) for v in re.findall(
        r"^\s*(?:Mono|Front Left|Front Right|Front Center|Rear Left|"
        r"Rear Right|Center|LFE|Side Left|Side Right):\s+"
        r"(?:(?:Playback|Capture)\s+)?(-?\d+)\b",
        text, re.M,
    )]
    if not nums:
        raise Fail(f"cannot parse integer {name}:\n{text}")
    return Control(sname, "int", nums[0] if len(nums) == 1 else nums,
                   _limits(text))


def set_control(name: str, value) -> None:
    sname = simple_name(name)
    if isinstance(value, (list, tuple)):
        text = ",".join(str(int(v)) for v in value)
    elif name in SWITCH_CONTROLS or sname in SWITCH_SIMPLE:
        text = "on" if int(value) else "off"
    else:
        text = str(value)
    proc = run(["amixer", "-c", CARD, "sset", sname, "--", text])
    if proc.returncode != 0:
        raise Fail(f"amixer sset {name} {text}: {proc.stderr.strip()}")
    ctl = read_control(name)
    if ctl.kind == "switch":
        ok = int(ctl.value) == int(value)
    elif isinstance(value, (list, tuple)):
        ok = list(ctl.value) == [int(v) for v in value]
    elif ctl.kind == "enum":
        ok = ctl.value == value
    else:
        ok = int(ctl.value) == int(value)
    if not ok:
        raise Fail(f"{name}: set {value!r}, read back {ctl.value!r}")


def master_index(value: float) -> int:
    text = run(["amixer", "-c", CARD, "sget", "Master"]).stdout
    lo = re.search(r"Limits:\s+Playback\s+(\d+)\s*-\s*(\d+)", text)
    dbmin = re.search(r"dBscale-min=(-?\d+(?:\.\d+)?)dB", text)
    step = re.search(r"step=(\d+(?:\.\d+)?)dB", text)
    if not lo:
        raise Fail("cannot parse Master limits")
    minimum, maximum = int(lo.group(1)), int(lo.group(2))
    minimum_db = float(dbmin.group(1)) if dbmin else float(minimum - maximum)
    step_db = float(step.group(1)) if step else 1.0
    idx = int(round(minimum + (value - minimum_db) / step_db))
    return max(minimum, min(maximum, idx))


def driver_name(idx: int) -> str:
    path = f"/sys/class/sound/card{idx}/device/driver"
    try:
        return os.path.basename(os.path.realpath(path))
    except OSError:
        return "unknown"


def module_version() -> str:
    # Prefer sysfs: the .ko file can be replaced by a build while the
    # already-loaded module keeps running.
    try:
        loaded = open("/sys/module/snd_hda_codec_creative_ae9/version",
                      encoding="utf-8").read().strip()
        if loaded:
            return loaded
    except OSError:
        pass
    proc = run(["modinfo", "-F", "version", "snd-hda-codec-creative-ae9"])
    return proc.stdout.strip() if proc.returncode == 0 else "unknown"


def check_controls() -> None:
    missing, bad = [], []
    for name in TOUCHED_CONTROLS:
        try:
            ctl = read_control(name)
        except FileNotFoundError:
            missing.append(name)
            continue
        expected = EXPECTED_RANGE.get(name)
        if expected is not None and ctl.limits != expected:
            bad.append(f"{name}: limits {ctl.limits}, expected {expected}")
    if missing:
        raise Skip("new driver not loaded; missing controls:\n  "
                   + "\n  ".join(missing))
    if bad:
        raise Fail("unexpected control ranges:\n  " + "\n  ".join(bad))


def print_preflight() -> None:
    check_tools()
    idx = card_index()
    print(f"Card         : {CARD} (index {idx})")
    print(f"Driver       : {driver_name(idx)}")
    print(f"Module ver.  : {module_version()}")
    for dev, direction in ((0, "playback"), (6, "capture")):
        state = pcm_state(idx, dev, direction)
        print(f"PCM          : hw:{CARD},{dev} {direction:8s} {state}")
        if state == "missing":
            raise Skip(f"hw:{CARD},{dev} ({direction}) is not registered")
    check_controls()
    print(f"Controls     : all {len(TOUCHED_CONTROLS)} present")
    print(f"Output Select: {read_control('Output Select').value}")
    print(f"Speaker Config: {read_control('Speaker Config').value}")
    master = read_control("Master")
    print(f"Master       : {master.value}")
    for name in DISTANCE_CONTROLS:
        print(f"  {name:28s} {read_control(name).value} cm")
    print("PREFLIGHT: PASS")


# ---------------------------------------------------------------- WAV files

def write_wav(path: str, frames: list[list[float]], fade_s: float = 0.0) -> None:
    n = len(frames)
    nch = len(frames[0])
    fade = min(int(RATE * fade_s), n // 2)
    pcm = array.array("i")
    for i, frame in enumerate(frames):
        g = 1.0
        if fade > 1:
            if i < fade:
                g = 0.5 - 0.5 * math.cos(math.pi * i / fade)
            elif i >= n - fade:
                g = 0.5 - 0.5 * math.cos(math.pi * (n - 1 - i) / fade)
        for value in frame:
            v = max(-1.0, min(1.0, value * g))
            pcm.append(int(round(v * 2147483647.0)))
    if sys.byteorder != "little":
        pcm.byteswap()
    payload = pcm.tobytes()
    bits = 32
    block = nch * bits // 8
    # WAVE_FORMAT_EXTENSIBLE, 6-channel mask 0x3F (FL FR FC LFE RL RR)
    fmt = struct.pack(
        "<HHIIHHH", 0xFFFE, nch, RATE, RATE * block, block, bits, 22
    ) + struct.pack("<HI", bits, 0x3F) + PCM_GUID
    with open(path, "wb") as out:
        out.write(b"RIFF")
        out.write(struct.pack("<I", 4 + 8 + len(fmt) + 8 + len(payload)))
        out.write(b"WAVEfmt ")
        out.write(struct.pack("<I", len(fmt)))
        out.write(fmt)
        out.write(b"data")
        out.write(struct.pack("<I", len(payload)))
        out.write(payload)


def make_click_wav(path: str) -> None:
    n = int(round(RATE * CLICK_DURATION))
    frames = [[0.0] * 6 for _ in range(n)]
    click_len = max(2, int(round(RATE * CLICK_MS / 1000.0)))
    rng = random.Random(0x5A2F)
    click = []
    for i in range(click_len):
        win = 0.5 - 0.5 * math.cos(2.0 * math.pi * i / (click_len - 1))
        click.append(win * rng.uniform(-1.0, 1.0))
    peak = max(abs(v) for v in click) or 1.0
    click = [CLICK_AMP * v / peak for v in click]
    period = max(click_len + 1, int(round(RATE * CLICK_PERIOD_MS / 1000.0)))
    # 50 ms of silence keeps the first click away from the file boundary.
    for pos in range(int(RATE * 0.050), n - click_len, period):
        for j, v in enumerate(click):
            frames[pos + j][0] += v  # Front L
            frames[pos + j][1] += v  # Front R
    write_wav(path, frames, fade_s=0.0)


def make_tone_wav(path: str, freq: float, channels: tuple[int, ...]) -> None:
    n = int(round(RATE * TONE_DURATION))
    frames = []
    step = 2.0 * math.pi * freq / RATE
    for i in range(n):
        frame = [0.0] * 6
        value = TONE_AMP * math.sin(step * i)
        for ch in channels:
            frame[ch] = value
        frames.append(frame)
    write_wav(path, frames, fade_s=0.02)


def read_wav(path: str) -> tuple[int, list[np.ndarray]]:
    with wave.open(path, "rb") as wav:
        nch = wav.getnchannels()
        width = wav.getsampwidth()
        rate = wav.getframerate()
        raw = wav.readframes(wav.getnframes())
    if width == 4:
        values = np.frombuffer(raw, dtype="<i4").astype(np.float64) / 2147483648.0
    elif width == 2:
        values = np.frombuffer(raw, dtype="<i2").astype(np.float64) / 32768.0
    else:
        raise Fail(f"unsupported capture width {width * 8} bits")
    usable = len(values) - len(values) % nch
    values = values[:usable]
    return rate, [values[c::nch].copy() for c in range(nch)]


# ------------------------------------------------------------- measurement

def active_region(channels: list[np.ndarray], rate: int,
                  frame_ms: float, threshold_ratio: float,
                  margin_ms: float) -> tuple[int, int]:
    n = min(len(ch) for ch in channels)
    frame = max(1, int(rate * frame_ms / 1000.0))
    sq = np.zeros(n, dtype=np.float64)
    for ch in channels:
        sq += ch[:n] * ch[:n]
    csum = np.concatenate(([0.0], np.cumsum(sq)))
    count = n // frame
    if count < 2:
        return 0, n
    idx = np.arange(count) * frame
    energy = (csum[idx + frame] - csum[idx]) / frame
    rms = np.sqrt(np.maximum(energy, 0.0))
    peak = float(np.max(rms))
    if peak <= 1e-12:
        raise Fail("capture is silent")
    above = np.where(rms >= peak * threshold_ratio)[0]
    if len(above) == 0:
        raise Fail("no active audio found in capture")
    margin = int(rate * margin_ms / 1000.0)
    start = max(0, int(above[0]) * frame - margin)
    end = min(n, (int(above[-1]) + 1) * frame + margin)
    return start, end


def fft_delay(x: np.ndarray, y: np.ndarray,
              max_lag: int) -> tuple[float, float]:
    """Return (delay of x relative to y in samples, normalized correlation).

    Positive means x arrives later than y.  The peak is picked by absolute
    correlation, so an inverted loopback still reports the right time and a
    negative correlation coefficient.
    """
    x = np.asarray(x, dtype=np.float64)
    y = np.asarray(y, dtype=np.float64)
    x = x - float(np.mean(x))
    y = y - float(np.mean(y))
    n = len(x)
    if n < 64:
        raise Fail("analysis window too short")
    nfft = 1 << (2 * n - 1).bit_length()
    c = np.fft.irfft(
        np.fft.rfft(x, nfft) * np.conj(np.fft.rfft(y, nfft)), nfft
    )
    c = np.fft.fftshift(c)
    lags = np.arange(nfft, dtype=np.float64) - nfft // 2
    sel = np.abs(lags) <= max_lag
    cs = c[sel]
    ls = lags[sel]
    if len(cs) < 3:
        raise Fail("lag search window too short")
    i = int(np.argmax(np.abs(cs)))
    peak = float(ls[i])
    if 0 < i < len(cs) - 1:
        y0, y1, y2 = float(cs[i - 1]), float(cs[i]), float(cs[i + 1])
        denom = y0 - 2.0 * y1 + y2
        if abs(denom) > 1e-20:
            peak += 0.5 * (y0 - y2) / denom
    norm = math.sqrt(float(np.dot(x, x)) * float(np.dot(y, y)))
    corr = float(cs[i]) / norm if norm > 0 else 0.0
    return peak, corr


def measure_click_delay(path: str) -> tuple[float, float, int]:
    rate, chans = read_wav(path)
    if len(chans) < 2:
        raise Fail(f"{path}: expected 2 capture channels")
    start, end = active_region(chans[:2], rate, frame_ms=2.0,
                               threshold_ratio=0.05, margin_ms=10.0)
    x = chans[0][start:end]
    y = chans[1][start:end]
    max_lag = int(rate * 0.049)  # < half the 100 ms click period
    lag, corr = fft_delay(x, y, max_lag)
    return lag / rate * 1000.0, corr, end - start


def tone_level_db(path: str, freq: float) -> tuple[float, float]:
    rate, chans = read_wav(path)
    if len(chans) < 2:
        raise Fail(f"{path}: expected 2 capture channels")
    start, end = active_region(chans[:2], rate, frame_ms=50.0,
                               threshold_ratio=0.10, margin_ms=100.0)
    n = end - start
    if n < int(rate * 0.4):
        raise Fail(f"{path}: no usable tone window ({n / rate:.3f} s)")
    # Use at most 1.5 s from the middle of the active region.
    take = min(n, int(rate * 1.5))
    a = start + (n - take) // 2
    b = a + take
    t = np.arange(take, dtype=np.float64) / rate
    win = np.hanning(take)
    wsum = float(np.sum(win))
    out = []
    for ch in chans[:2]:
        seg = ch[a:b] - float(np.mean(ch[a:b]))
        amp = 2.0 * abs(np.sum(seg * win * np.exp(-2j * math.pi * freq * t))) / wsum
        out.append(20.0 * math.log10(amp) if amp > 0 else -math.inf)
    return out[0], out[1]


def record_and_play(wav: str, cap: str, duration: float) -> None:
    cap_secs = int(math.ceil(duration + 1.1))
    rec = subprocess.Popen(
        ["arecord", "-q", "-D", CAPTURE, "-f", CAP_FORMAT, "-r", str(RATE),
         "-c", str(CAP_CHANNELS), "-d", str(cap_secs), cap],
        stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
        stderr=subprocess.PIPE, text=True, env=env(),
    )
    play = None
    try:
        time.sleep(0.6)
        if rec.poll() is not None:
            raise Fail("arecord exited early: "
                       + (rec.stderr.read() or "").strip())
        play = subprocess.Popen(
            ["aplay", "-q", "-D", PLAYBACK,
             "--chmap=FL,FR,FC,LFE,RL,RR", wav],
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE, text=True, env=env(),
        )
        rc = play.wait(timeout=duration + 15.0)
        err = (play.stderr.read() or "").strip()
        if rc != 0:
            raise Fail(f"aplay failed ({rc}): {err}")
        rc = rec.wait(timeout=cap_secs + 10.0)
        err = (rec.stderr.read() or "").strip()
        if rc != 0:
            raise Fail(f"arecord failed ({rc}): {err}")
    finally:
        for proc in (play, rec):
            if proc is not None and proc.poll() is None:
                proc.kill()
                proc.wait()


# ----------------------------------------------------------------- session

def reset_common() -> None:
    for name in LEVEL_CONTROLS:
        set_control(name, 0)
    for name in DISTANCE_CONTROLS:
        set_control(name, 0)
    set_control("Bass Redirect Switch", 0)
    set_control("Bass Redirect Crossover", 90)
    set_control("Full-Range Front Speakers", 1)
    set_control("Full-Range Rear Speakers", 1)


def run_distance(workdir: str) -> tuple[bool, list[str]]:
    reset_common()
    wav = os.path.join(workdir, "click-train-6ch.wav")
    make_click_wav(wav)
    # Front L and Front R get the same click train.  A nonzero L-R distance
    # difference is then an in-capture delay measurement.
    cases = [
        ("FL 0 / FR 0", 0, 0, 0.0),
        ("FL 100 / FR 0", 100, 0, 100.0 / SPEED_CM_PER_MS),
        ("FL 500 / FR 0", 500, 0, 500.0 / SPEED_CM_PER_MS),
        ("FL 0 / FR 100", 0, 100, -100.0 / SPEED_CM_PER_MS),
    ]
    rows = []
    print("Speaker Distance: 1 ms clicks every 100 ms, FL and FR, 5.1")
    print("  L-R delay is measured inside one capture (positive = FL later)")
    for label, fl, fr, expected in cases:
        set_control("Speaker Distance Front L", fl)
        set_control("Speaker Distance Front R", fr)
        time.sleep(0.20)
        cap = os.path.join(workdir, f"dist-FL{fl}-FR{fr}.wav")
        print(f"  {label:18s} expected {expected:+7.3f} ms ... ",
              end="", flush=True)
        record_and_play(wav, cap, CLICK_DURATION)
        ms, corr, nsamp = measure_click_delay(cap)
        rows.append((label, expected, ms, corr, nsamp))
        print(f"measured {ms:+7.3f} ms  (corr {corr:+.2f}, "
              f"{nsamp / RATE:.2f} s)")
    base = rows[0][2]
    print("\n  Distance results:")
    ok = True
    for label, expected, ms, corr, _nsamp in rows:
        implied = ms * SPEED_CM_PER_MS
        err = ms - expected
        print(f"    {label:18s} exp {expected:+7.3f} ms  "
              f"meas {ms:+7.3f} ms  err {err:+6.3f} ms  "
              f"implied {implied:+7.1f} cm  corr {corr:+.2f}")
    if abs(base) > 0.20:
        ok = False
        print(f"    FAIL: 0 cm baseline is {base:+.3f} ms, expected ~0")
    for label, expected, ms, _corr, _n in rows[1:]:
        tol = max(0.30, abs(expected) * 0.10)
        if abs(ms - expected) > tol or (expected > 0) != (ms > 0):
            ok = False
    scale = [ms / expected for _l, expected, ms, _c, _n in rows[1:]]
    print("    scale (measured/expected): "
          + ", ".join(f"{s:.3f}" for s in scale))
    print("    front base is 0 us; Center/Sub/Rear use a 220 us base, but")
    print("    those jacks are not looped and cannot be measured here.")
    print("  DISTANCE:", "PASS" if ok else "FAIL")
    return ok, [f"{l}: exp {e:+.3f} ms, meas {m:+.3f} ms"
                for l, e, m, _c, _n in rows]


def measure_tone_case(workdir: str, freq: float, br: int, xo: int,
                      ff: int, fr: int, tag: str) -> tuple[float, float]:
    set_control("Bass Redirect Switch", br)
    set_control("Bass Redirect Crossover", xo)
    set_control("Full-Range Front Speakers", ff)
    set_control("Full-Range Rear Speakers", fr)
    time.sleep(0.18)
    wav = os.path.join(workdir, f"tone-{freq:g}hz-6ch.wav")
    if not os.path.exists(wav):
        make_tone_wav(wav, freq, (0, 1))  # front pair only
    cap = os.path.join(workdir, f"tone-{tag}.wav")
    print(f"  {tag:38s} ... ", end="", flush=True)
    record_and_play(wav, cap, TONE_DURATION)
    fl, fr_db = tone_level_db(cap, freq)
    mean_db = 10.0 * math.log10(
        0.5 * (10.0 ** (fl / 10.0) + 10.0 ** (fr_db / 10.0))
    )
    print(f"FL {fl:7.2f} dBFS  FR {fr_db:7.2f} dBFS  mean {mean_db:7.2f}")
    return fl, fr_db


def run_bass(workdir: str) -> tuple[bool, list[str]]:
    reset_common()
    print("\nBass Redirect / Crossover: front-only sine, 5.1, levels 0 dB")
    print("  (Center/Sub and Rear jacks are not looped: only the front")
    print("   path can be measured; the sub output itself is NOT measured)")
    m = {}
    # 80 Hz: the main matrix.
    m["80_off_ff_on"] = measure_tone_case(
        workdir, 80, 0, 90, 1, 1, "80Hz BRoff FFon XO90")
    m["80_off_ff_off"] = measure_tone_case(
        workdir, 80, 0, 90, 0, 1, "80Hz BRoff FFoff XO90")
    m["80_on_ff_off_90"] = measure_tone_case(
        workdir, 80, 1, 90, 0, 1, "80Hz BRon FFoff XO90")
    m["80_on_ff_on_90"] = measure_tone_case(
        workdir, 80, 1, 90, 1, 1, "80Hz BRon FFon XO90")
    m["80_on_ff_off_60"] = measure_tone_case(
        workdir, 80, 1, 60, 0, 1, "80Hz BRon FFoff XO60")
    m["80_on_ff_off_200"] = measure_tone_case(
        workdir, 80, 1, 200, 0, 1, "80Hz BRon FFoff XO200")
    # Frequency dependence at the default crossover.
    for freq in (60, 100):
        m[f"{freq}_off_ff_off"] = measure_tone_case(
            workdir, freq, 0, 90, 0, 1, f"{freq}Hz BRoff FFoff XO90")
        m[f"{freq}_on_ff_off_90"] = measure_tone_case(
            workdir, freq, 1, 90, 0, 1, f"{freq}Hz BRon FFoff XO90")

    def mean_db(pair):
        return 10.0 * math.log10(
            0.5 * (10.0 ** (pair[0] / 10.0) + 10.0 ** (pair[1] / 10.0))
        )

    base_off = mean_db(m["80_off_ff_off"])
    base_on = mean_db(m["80_off_ff_on"])
    d_off_switch = base_off - base_on
    d_redirect = mean_db(m["80_on_ff_off_90"]) - base_off
    d_fullrange = mean_db(m["80_on_ff_on_90"]) - base_on
    d_xo60 = mean_db(m["80_on_ff_off_60"]) - base_off
    d_xo200 = mean_db(m["80_on_ff_off_200"]) - base_off
    d_60 = mean_db(m["60_on_ff_off_90"]) - mean_db(m["60_off_ff_off"])
    d_100 = mean_db(m["100_on_ff_off_90"]) - mean_db(m["100_off_ff_off"])

    print("\n  Front-path changes (negative = front low frequency dropped):")
    print(f"    BR off, Full-Range Front off vs on : {d_off_switch:+6.2f} dB"
          "  (expected ~0)")
    print(f"    BR on,  Full-Range Front off       : {d_redirect:+6.2f} dB"
          "  (expected negative)")
    print(f"    BR on,  Full-Range Front on        : {d_fullrange:+6.2f} dB"
          "  (expected ~0)")
    print(f"    XO 60 Hz vs off at 80 Hz           : {d_xo60:+6.2f} dB")
    print(f"    XO 90 Hz vs off at 80 Hz           : {d_redirect:+6.2f} dB")
    print(f"    XO 200 Hz vs off at 80 Hz          : {d_xo200:+6.2f} dB")
    print(f"    BR on vs off at 60 Hz, XO 90        : {d_60:+6.2f} dB")
    print(f"    BR on vs off at 100 Hz, XO 90       : {d_100:+6.2f} dB")

    ok = True
    if d_redirect > -3.0:
        ok = False
        print("    FAIL: redirect did not lower the front 80 Hz level")
    if abs(d_fullrange) > 2.0:
        ok = False
        print("    FAIL: full-range front on did not preserve the front level")
    if d_xo200 > d_xo60 - 2.0:
        ok = False
        print("    FAIL: crossover 200 Hz is not more attenuating than 60 Hz")
    print("  BASS:", "PASS" if ok else "FAIL")
    return ok, [
        f"BRoff FFon XO90 {base_on:+.2f} dBFS",
        f"BRoff FFoff XO90 {base_off:+.2f} dBFS",
        f"BRon FFoff XO90 {d_redirect:+.2f} dB",
        f"BRon FFon XO90 {d_fullrange:+.2f} dB",
        f"XO60 {d_xo60:+.2f} dB, XO90 {d_redirect:+.2f} dB, "
        f"XO200 {d_xo200:+.2f} dB",
        f"60 Hz {d_60:+.2f} dB, 100 Hz {d_100:+.2f} dB",
    ]


def run_fullrange(workdir: str) -> tuple[bool, list[str]]:
    reset_common()
    print("\nFull-Range Front/Rear: front-only 80 Hz, 5.1, levels 0 dB")
    m = {}
    m["br_off_ff_on"] = measure_tone_case(
        workdir, 80, 0, 90, 1, 1, "80Hz BRoff FFon FRon")
    m["br_off_ff_off"] = measure_tone_case(
        workdir, 80, 0, 90, 0, 1, "80Hz BRoff FFoff FRon")
    m["br_on_ff_off"] = measure_tone_case(
        workdir, 80, 1, 90, 0, 1, "80Hz BRon  FFoff FRon")
    m["br_on_ff_on"] = measure_tone_case(
        workdir, 80, 1, 90, 1, 1, "80Hz BRon  FFon  FRon")
    m["br_on_ff_on_fr_off"] = measure_tone_case(
        workdir, 80, 1, 90, 1, 0, "80Hz BRon  FFon  FRoff")

    def mean_db(pair):
        return 10.0 * math.log10(
            0.5 * (10.0 ** (pair[0] / 10.0) + 10.0 ** (pair[1] / 10.0))
        )

    d_switch_alone = mean_db(m["br_off_ff_off"]) - mean_db(m["br_off_ff_on"])
    d_redirect_off = mean_db(m["br_on_ff_off"]) - mean_db(m["br_on_ff_on"])
    d_rear_front_path = (mean_db(m["br_on_ff_on_fr_off"])
                         - mean_db(m["br_on_ff_on"]))
    print("\n  Front-path changes:")
    print(f"    BR off, Full-Range Front on -> off : {d_switch_alone:+6.2f} dB"
          "  (expected ~0)")
    print(f"    BR on,  Full-Range Front on -> off : {d_redirect_off:+6.2f} dB"
          "  (expected negative)")
    print(f"    BR on,  Full-Range Rear on -> off  : {d_rear_front_path:+6.2f} dB"
          "  (front path; rear jack is not looped)")
    ok = True
    if abs(d_switch_alone) > 1.0:
        ok = False
        print("    FAIL: Full-Range Front changed the front level with"
              " Bass Redirect off")
    if d_redirect_off > -3.0:
        ok = False
        print("    FAIL: Full-Range Front off did not hand front bass to"
              " the redirect")
    if abs(d_rear_front_path) > 1.0:
        ok = False
        print("    FAIL: Full-Range Rear changed the front path")
    print("  FULL-RANGE:", "PASS" if ok else "FAIL")
    print("    Full-Range Rear's own output is NOT measurable: the Rear jack")
    print("    is not looped.  This only proves it does not affect the front.")
    return ok, [
        f"BRoff FFon->off {d_switch_alone:+.2f} dB",
        f"BRon FFon->off {d_redirect_off:+.2f} dB",
        f"BRon FRon->off front path {d_rear_front_path:+.2f} dB",
    ]


# -------------------------------------------------------------------- main

def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(
        prog="zxr-spk-hwtest.py",
        description="ZxR Speaker Distance / Bass Redirect / Full-Range "
                    "hardware test (front RCA loopback).",
    )
    ap.add_argument("command", nargs="?", default="all",
                    choices=("preflight", "distance", "bass", "fullrange",
                             "all"))
    ap.add_argument("--workdir", help="WAV/capture directory "
                                      "(default: fresh /tmp/opencode dir)")
    ap.add_argument("--master-db", type=float, default=MASTER_DB,
                    help=f"Master during the test (default: {MASTER_DB:g} dB)")
    ap.add_argument("--release-pipewire", action="store_true",
                    help="if a PCM is busy, stop only user PipeWire/"
                         "WirePlumber for the test and restart it")
    ap.add_argument("--keep", action="store_true", default=True,
                    help="keep WAV/capture files (default)")
    args = ap.parse_args(argv)

    if not (-90.0 <= args.master_db <= 0.0):
        print("ERROR: --master-db must be between -90 and 0", file=sys.stderr)
        return 2

    base = "/tmp/opencode" if os.path.isdir("/tmp/opencode") else None
    workdir = args.workdir or tempfile.mkdtemp(prefix="zxr-spk-hw-", dir=base)
    os.makedirs(workdir, exist_ok=True)

    try:
        if args.command == "preflight":
            print_preflight()
            return 0

        check_tools()
        idx = card_index()
        print(f"Card : {CARD} (index {idx}), driver {driver_name(idx)}, "
              f"module {module_version()}")
        check_controls()

        stopped: list[str] = []
        saved: list[Control] = []
        overall = True
        summary: list[str] = []
        journal_since = int(time.time()) - 2
        try:
            stopped = ensure_pcms_free(args.release_pipewire)
            for name in TOUCHED_CONTROLS:
                saved.append(read_control(name))
            set_control("Output Select", "Speakers")
            set_control("Speaker Config", "5.1")
            set_control("Master", [master_index(args.master_db)] * 2)
            reset_common()
            print(f"Work dir: {workdir}")
            print(f"Playback {PLAYBACK} (Speakers/5.1), capture {CAPTURE}, "
                  f"Master {args.master_db:g} dB\n")

            if args.command in ("distance", "all"):
                ok, rows = run_distance(workdir)
                overall &= ok
                summary.append("distance: " + ("PASS" if ok else "FAIL"))
                summary.extend("  " + row for row in rows)
            if args.command in ("bass", "all"):
                ok, rows = run_bass(workdir)
                overall &= ok
                summary.append("bass redirect: " + ("PASS" if ok else "FAIL"))
                summary.extend("  " + row for row in rows)
            if args.command in ("fullrange", "all"):
                ok, rows = run_fullrange(workdir)
                overall &= ok
                summary.append("full-range: " + ("PASS" if ok else "FAIL"))
                summary.extend("  " + row for row in rows)

            print("\n================ SUMMARY ================")
            for line in summary:
                print(line)
            print("OVERALL:", "PASS" if overall else "FAIL")
            print(f"Captures kept in {workdir}")

            proc = run(["journalctl", "-k", "--no-pager", "--since",
                        f"@{journal_since}"])
            if proc.returncode == 0:
                interesting = [
                    line for line in proc.stdout.splitlines()
                    if re.search(r"zxr", line, re.I)
                    and re.search(r"speaker|crossover|redirect|tuning|"
                                  r"recovery|delay|output", line, re.I)
                ]
                if interesting:
                    print("\nNew ZxR kernel messages:")
                    for line in interesting:
                        print("  " + line)
            return 0 if overall else 1
        finally:
            start_pipewire(stopped)
            failures = []
            for ctl in reversed(saved):
                try:
                    set_control(ctl.name, ctl.value)
                except Exception as exc:
                    failures.append(f"{ctl.name}: {exc}")
            if saved:
                if failures:
                    print("WARNING: could not restore: "
                          + "; ".join(failures), file=sys.stderr)
                else:
                    print("Controls restored: "
                          + ", ".join(c.name for c in saved))
    except Skip as exc:
        print(f"SKIP: {exc}", file=sys.stderr)
        return 2
    except Fail as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        return 2
    except KeyboardInterrupt:
        print("Interrupted", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
