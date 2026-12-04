#!/usr/bin/env python3
"""ZxR speaker-tuning hardware test harness (stdlib only).

Commands:
  preflight   check the card, driver, Speaker Config and the new controls;
              print "new driver not loaded" and exit 2 when they are absent
  front-level loop the front RCA pair into the DBpro RCA line-in, play a
              1 kHz front-only 6ch file and measure Speaker Level Front L/R
              at -12, 0 and +12 dB
  bass        measure the front-path attenuation at 100 Hz when bass
              redirect is on (the C/Sub jack is not looped, so the sub
              itself is an ear test)
  distance    report the expected delay and the loopback/mic procedure;
              no measurement is claimed
  all         preflight, front-level, bass, then the distance report

No sudo, no module load, no install.  Only Output Select, Speaker Config,
Master and the new speaker controls are changed; all are restored on exit.
If a PCM is busy, --release-pipewire stops only the user's PipeWire/
WirePlumber services and restarts them afterwards.
"""

from __future__ import annotations

import argparse
import array
import math
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import wave

CARD = "ZxR"
PLAYBACK = "hw:ZxR,0"
CAPTURE = "hw:ZxR,6"
RATE = 48000
CAP_CHANNELS = 2
CAP_FORMAT = "S32_LE"
FREQ = 1000.0
DURATION = 2.0
AMP = 0.12
MASTER_DB = -18.0

SPEAKERS = ("Front L", "Front R", "Center", "Sub", "Rear L", "Rear R")
LEVEL_CONTROLS = tuple(f"Speaker Level {name} Volume" for name in SPEAKERS)
DISTANCE_CONTROLS = tuple(f"Speaker Distance {name}" for name in SPEAKERS)
EXTRA_CONTROLS = (
    "Bass Redirect Switch",
    "Bass Redirect Crossover",
    "Full-Range Front Speakers",
    "Full-Range Rear Speakers",
)
NEW_CONTROLS = LEVEL_CONTROLS + DISTANCE_CONTROLS + EXTRA_CONTROLS
BASE_CONTROLS = ("Output Select", "Speaker Config", "Master")

# Expected raw ranges of the new controls.  dB values are the raw integer
# (the TLV makes them dB); distances are cm; crossover is Hz.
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
        raise Fail("missing command(s): " + ", ".join(missing) + " (alsa-utils)")


def card_index() -> int:
    try:
        text = open("/proc/asound/cards", encoding="utf-8").read()
    except OSError as exc:
        raise Fail(f"cannot read /proc/asound/cards: {exc}") from exc
    for line in text.splitlines():
        m = re.match(r"^\s*(\d+)\s+\[([^\]]+)\]\s*:", line)
        if m and m.group(2).strip() == CARD:
            return int(m.group(1))
    raise Fail("ALSA card ZxR not found (see `cat /proc/asound/cards`)")


def pcm_state(idx: int, dev: int, direction: str) -> str:
    letter = "p" if direction == "playback" else "c"
    path = f"/proc/asound/card{idx}/pcm{dev}{letter}/sub0/status"
    try:
        text = open(path, encoding="utf-8").read().strip()
    except OSError:
        return "missing"
    if not text:
        return "unknown"
    # This kernel prints just "closed" when idle and a multi-line block with
    # "state: RUNNING" while open; accept both forms.
    m = re.search(r"state:\s*(\w+)", text)
    if m:
        return m.group(1)
    return text.splitlines()[0].split()[0]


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
            "Stop the owning application, or stop only your user PipeWire/"
            "WirePlumber services:",
            "  systemctl --user stop pipewire.socket pipewire-pulse.socket "
            "wireplumber.service pipewire-pulse.service pipewire.service",
            "  systemctl --user start pipewire.service pipewire-pulse.service "
            "wireplumber.service pipewire.socket pipewire-pulse.socket",
            "Or rerun with --release-pipewire (no sudo).",
        ]
        raise Fail("\n".join(msg))
    if not shutil.which("systemctl"):
        raise Fail("\n".join(msg + ["systemctl is not available"]))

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
        raise Fail("PCM still busy after stopping user PipeWire: " + ", ".join(still))
    print("Stopped user PipeWire/WirePlumber for the test.")
    return stopped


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
    """ALSA's simple-mixer name strips the HDA " Volume"/" Switch" suffix.

    The driver registers "Speaker Level Front L Volume" and "Bass Redirect
    Switch"; `amixer scontrols`/`sget` expose them as "Speaker Level Front L"
    and "Bass Redirect".  Both forms are accepted here.
    """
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
    m = re.search(
        r"^\s*(?:Mono|Front Left|Front Right|Front Center|Rear Left|"
        r"Rear Right|Center|LFE|Side Left|Side Right):\s+"
        r"(?:(?:Playback|Capture)\s+)?(-?\d+)\b",
        text, re.M,
    )
    if not m:
        raise Fail(f"cannot parse integer {name}:\n{text}")
    values = [int(v) for v in re.findall(
        r"^\s*(?:Mono|Front Left|Front Right|Front Center|Rear Left|"
        r"Rear Right|Center|LFE|Side Left|Side Right):\s+"
        r"(?:(?:Playback|Capture)\s+)?(-?\d+)\b",
        text, re.M,
    )]
    return Control(sname, "int",
                   values[0] if len(values) == 1 else values,
                   _limits(text))


def set_control(name: str, value) -> None:
    sname = simple_name(name)
    switches = ("Bass Redirect", "Full-Range Front Speakers",
                "Full-Range Rear Speakers")
    if sname in switches and not isinstance(value, (list, tuple)):
        text = "on" if int(value) else "off"
    elif isinstance(value, (list, tuple)):
        text = ",".join(str(v) for v in value)
    elif isinstance(value, int):
        text = str(value)
    else:
        text = str(value)
    # "--" is required: amixer's getopt otherwise rejects a negative value
    # such as -12 as an option.
    proc = run(["amixer", "-c", CARD, "sset", sname, "--", text])
    if proc.returncode != 0:
        raise Fail(f"amixer sset {name} {text}: {proc.stderr.strip()}")
    got = read_control(name).value
    want = value if isinstance(value, (list, tuple)) else (
        1 if value in (True, "on", 1) and read_control(name).kind == "switch"
        else 0 if value in (False, "off", 0) and read_control(name).kind == "switch"
        else value
    )
    if got != want:
        raise Fail(f"{name}: set {value!r}, read back {got!r}")


def master_index(value: float) -> int:
    text = run(["amixer", "-c", CARD, "sget", "Master"]).stdout
    lo = re.search(r"Limits:\s+Playback\s+(\d+)\s*-\s*(\d+)", text)
    dbmin = re.search(r"dBscale-min=(-?\d+(?:\.\d+)?)dB", text)
    step = re.search(r"step=(\d+(?:\.\d+)?)dB", text)
    if not lo:
        raise Fail("cannot parse Master limits")
    minimum, maximum = int(lo.group(1)), int(lo.group(2))
    # amixer sget does not always print the TLV dB scale.  On the ZxR
    # Master is 0..90 for -90..0 dB, i.e. 1 dB per step.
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


def check_new_controls() -> tuple[list[str], list[str]]:
    missing: list[str] = []
    bad: list[str] = []
    for name in NEW_CONTROLS:
        try:
            ctl = read_control(name)
        except FileNotFoundError:
            missing.append(name)
            continue
        expected = EXPECTED_RANGE.get(name)
        if expected is not None and ctl.limits != expected:
            bad.append(f"{name}: limits {ctl.limits}, expected {expected}")
    return missing, bad


def preflight() -> int:
    check_tools()
    idx = card_index()
    driver = driver_name(idx)
    print(f"Card        : {CARD} (index {idx})")
    print(f"Driver      : {driver}")
    if driver != "unknown" and not (
        driver.startswith("snd-hda-codec-creative") or "ca0132" in driver
    ):
        print(f"ERROR: unexpected driver {driver!r} for card {CARD}",
              file=sys.stderr)
        return 2

    for dev, direction in ((0, "playback"), (6, "capture")):
        state = pcm_state(idx, dev, direction)
        print(f"PCM         : hw:{CARD},{dev} {direction:8s} {state}")
        if state == "missing":
            print(f"ERROR: hw:{CARD},{dev} ({direction}) is not registered",
                  file=sys.stderr)
            return 2

    speaker = read_control("Speaker Config").value
    print(f"Speaker Config: {speaker}"
          + ("" if speaker == "5.1" else "  (tests set 5.1 and restore it)"))

    missing, bad = check_new_controls()
    if missing:
        print("ERROR: new driver not loaded")
        print(f"  {len(missing)}/{len(NEW_CONTROLS)} speaker-tuning controls "
              "are missing:")
        for name in missing:
            print(f"    - {name}")
        print("  The running module predates the ZxR speaker-tuning controls.")
        print("  Install the new DKMS build and reboot/reload, then retry.")
        return 2
    if bad:
        print("ERROR: speaker-tuning controls have unexpected ranges",
              file=sys.stderr)
        for item in bad:
            print("  " + item, file=sys.stderr)
        return 2

    print(f"Controls    : {len(NEW_CONTROLS)}/{len(NEW_CONTROLS)} present")
    for name in NEW_CONTROLS:
        ctl = read_control(name)
        if ctl.kind == "switch":
            value = "on" if ctl.value else "off"
        elif ctl.kind == "int":
            value = (",".join(str(v) for v in ctl.value)
                     if isinstance(ctl.value, list) else str(ctl.value))
            if name in LEVEL_CONTROLS:
                value += " dB"
            elif name in DISTANCE_CONTROLS:
                value += " cm"
            elif name == "Bass Redirect Crossover":
                value += " Hz"
        else:
            value = str(ctl.value)
        print(f"  {name:38s} {value}")
    print("\nPREFLIGHT: PASS")
    return 0


def write_wav(path: str, frames: list[list[float]]) -> None:
    n = len(frames)
    nch = len(frames[0])
    fade = min(int(RATE * 0.010), n // 2)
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


def make_tone_wav(path: str, freq: float,
                  channels: tuple[int, ...]) -> None:
    n = int(round(RATE * DURATION))
    frames = []
    step = 2.0 * math.pi * freq / RATE
    for i in range(n):
        frame = [0.0] * 6
        for ch in channels:
            frame[ch] = AMP * math.sin(step * i)
        frames.append(frame)
    write_wav(path, frames)


def read_capture(path: str) -> tuple[int, list[list[float]]]:
    with wave.open(path, "rb") as wav:
        nch = wav.getnchannels()
        width = wav.getsampwidth()
        rate = wav.getframerate()
        raw = wav.readframes(wav.getnframes())
    if width == 4:
        ints = array.array("i")
        ints.frombytes(raw)
        if sys.byteorder != "little":
            ints.byteswap()
        values = [v / 2147483648.0 for v in ints]
    elif width == 2:
        ints = array.array("h")
        ints.frombytes(raw)
        if sys.byteorder != "little":
            ints.byteswap()
        values = [v / 32768.0 for v in ints]
    else:
        raise Fail(f"unsupported capture width {width * 8} bits")
    usable = len(values) - len(values) % nch
    values = values[:usable]
    return rate, [values[c::nch] for c in range(nch)]


def select_window(channels: list[list[float]], rate: int) -> tuple[int, int]:
    n = min(len(ch) for ch in channels)
    frame = max(1, int(rate * 0.020))
    count = n // frame
    if count < 4:
        return 0, n
    levels = []
    for fi in range(count):
        a, b = fi * frame, (fi + 1) * frame
        total = sum(sum(x * x for x in ch[a:b]) / (b - a) for ch in channels)
        levels.append(math.sqrt(total / len(channels)))
    peak = max(levels)
    if peak < 1e-8:
        return int(n * 0.10), int(n * 0.90)
    threshold = max(1e-8, peak * 0.08)
    runs, i = [], 0
    while i < len(levels):
        if levels[i] < threshold:
            i += 1
            continue
        j = i
        energy = 0.0
        while j < len(levels) and levels[j] >= threshold:
            energy += levels[j]
            j += 1
        runs.append((i, j, energy))
        i = j
    if not runs:
        return int(n * 0.10), int(n * 0.90)
    best = max(runs, key=lambda item: item[2])
    margin = int(rate * 0.050)
    return max(0, best[0] * frame - margin), min(n, best[1] * frame + margin)


def tone_db(path: str) -> tuple[float, float]:
    rate, channels = read_capture(path)
    start, end = select_window(channels[:2], rate)
    n = end - start
    if n < rate // 10:
        raise Fail(f"capture {path} has no usable window")
    win = [0.5 - 0.5 * math.cos(2.0 * math.pi * i / max(n - 1, 1))
           for i in range(n)]
    win_sum = sum(win)
    out = []
    for ch in channels[:2]:
        seg = [x * w for x, w in zip(ch[start:end], win)]
        coeff = 2.0 * math.cos(2.0 * math.pi * FREQ / rate)
        s1 = s2 = 0.0
        for x in seg:
            s0 = x + coeff * s1 - s2
            s2, s1 = s1, s0
        power = s1 * s1 + s2 * s2 - coeff * s1 * s2
        amp = 2.0 * math.sqrt(max(power, 0.0)) / win_sum if power > 0 else 0.0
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
            raise Fail("arecord exited early: " + (rec.stderr.read() or "").strip())
        play = subprocess.Popen(
            ["aplay", "-q", "-D", PLAYBACK, "--chmap=FL,FR,FC,LFE,RL,RR", wav],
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


def audio_session(args, workdir: str, body) -> int:
    stopped: list[str] = []
    saved: list[Control] = []
    try:
        stopped = ensure_pcms_free(args.release_pipewire)
        for name in BASE_CONTROLS + NEW_CONTROLS:
            try:
                saved.append(read_control(name))
            except FileNotFoundError:
                pass
        set_control("Output Select", "Speakers")
        set_control("Speaker Config", "5.1")
        set_control("Master", [master_index(args.master_db)] * 2)
        print(f"Work dir: {workdir}")
        print(f"Playback {PLAYBACK} (Speakers/5.1), capture {CAPTURE}, "
              f"Master {args.master_db:g} dB\n")
        return body(saved)
    except Fail as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2
    finally:
        # Restart PipeWire before restoring: WirePlumber may re-apply its
        # own mixer state when it comes back.
        start_pipewire(stopped)
        failures = []
        for ctl in reversed(saved):
            try:
                set_control(ctl.name, ctl.value)
            except Exception as exc:
                failures.append(f"{ctl.name}: {exc}")
        if saved:
            if failures:
                print("WARNING: could not restore: " + "; ".join(failures),
                      file=sys.stderr)
            else:
                print("Controls restored: " + ", ".join(c.name for c in saved))
        if args.keep:
            print(f"Kept: {workdir}")


def run_front_level(args, workdir: str) -> int:
    wav = os.path.join(workdir, "front-1k-6ch.wav")
    make_tone_wav(wav, FREQ, (0, 1))

    def body(saved: list[Control]) -> int:
        results: dict[int, tuple[float, float]] = {}
        for level in (0, 12, -12):
            set_control(LEVEL_CONTROLS[0], level)
            set_control(LEVEL_CONTROLS[1], level)
            time.sleep(0.15)
            cap = os.path.join(workdir, f"level-{level:+d}.wav")
            print(f"Speaker Level Front L/R = {level:+d} dB ... ",
                  end="", flush=True)
            record_and_play(wav, cap, DURATION)
            fl, fr = tone_db(cap)
            results[level] = (fl, fr)
            print(f"FL {fl:7.2f} dBFS, FR {fr:7.2f} dBFS")

        print("\nRelative to 0 dB (expected about -12 / 0 / +12 dB):")
        ref_l, ref_r = results[0]
        ok = True
        for level in (-12, 0, 12):
            fl, fr = results[level]
            dl, dr = fl - ref_l, fr - ref_r
            print(f"  {level:+3d} dB : FL {dl:+6.2f} dB, FR {dr:+6.2f} dB")
            if level != 0 and (abs(dl - level) > 2.0 or abs(dr - level) > 2.0):
                ok = False
        if ref_l < -80.0 or ref_r < -80.0:
            ok = False
            print("  WARNING: 0 dB looks like silence; check the speaker-level "
                  "write and the loaded module.")
        print("\nRESULT:", "PASS" if ok else "FAIL (see the numbers above)")
        return 0 if ok else 1

    return audio_session(args, workdir, body)


def run_bass(args, workdir: str) -> int:
    wav = os.path.join(workdir, "front-100hz-6ch.wav")
    make_tone_wav(wav, 100.0, (0,))  # Front L only

    def body(saved: list[Control]) -> int:
        for name in LEVEL_CONTROLS:
            set_control(name, 0)
        set_control("Bass Redirect Crossover", 90)
        set_control("Full-Range Front Speakers", 1)
        set_control("Full-Range Rear Speakers", 1)
        set_control("Bass Redirect Switch", 0)

        def measure(tag: str) -> float:
            cap = os.path.join(workdir, f"bass-{tag}.wav")
            print(f"  {tag:12s} ... ", end="", flush=True)
            record_and_play(wav, cap, DURATION)
            fl, _fr = tone_db(cap)
            print(f"front L {fl:7.2f} dBFS")
            return fl

        print("100 Hz front-L only, Front L/R level 0 dB, 5.1:")
        base = measure("off")
        set_control("Full-Range Front Speakers", 0)
        set_control("Full-Range Rear Speakers", 0)
        set_control("Bass Redirect Switch", 1)
        set_control("Bass Redirect Crossover", 90)
        at90 = measure("on-90Hz")
        set_control("Bass Redirect Crossover", 200)
        at200 = measure("on-200Hz")

        print("\nFront-path change when redirect takes the bass:")
        print(f"  off -> on, 90 Hz crossover : {at90 - base:+6.2f} dB")
        print(f"  off -> on, 200 Hz crossover: {at200 - base:+6.2f} dB")
        print("  (A negative change means 100 Hz left the front pair.)")
        print("\nThe C/Sub jack is not looped here, so the sub output itself "
              "cannot be measured.\nOnly the front path is measured; the sub "
              "is an ear test:")
        print("  1. Connect the sub to Center/Sub, Speakers output, 5.1.")
        print("  2. Keep Front L/R at 0 dB; Full-Range Front/Rear off;")
        print("     Bass Redirect on, crossover 90 Hz, Master low.")
        print("  3. Play a 40-80 Hz tone on the front pair: bass should come")
        print("     from the sub, not the front RCA pair.")
        print("  4. Toggle Bass Redirect off: the bass should return to the")
        print("     front pair. Raise Sub level only after the routing works.")
        return 0

    return audio_session(args, workdir, body)


def print_distance() -> int:
    print("Speaker Distance -> DSP delay")
    print("  delay_ms = distance_cm / 34.029   (340.29 m/s)")
    print("  front L/R: that delay, starting at 0 us")
    print("  Center/Sub/Rear L/R: 220 us firmware base + delay\n")
    print("  distance   front L/R    Center/Sub/Rear")
    for cm in (0, 10, 50, 100, 170, 300, 500):
        front = cm / 34.029
        other = 0.220 + front
        print(f"  {cm:5d} cm  {front:8.3f} ms  {other:8.3f} ms")
    print("\nLoopback / microphone procedure (NOT run by this command):")
    print("  * Front pair: this harness only loops the front RCA pair into")
    print("    hw:ZxR,6. To measure arrival time, play a click or a short")
    print("    1 kHz burst and capture it; without a second reference")
    print("    channel the absolute ADC/DAC latency is included, so compare")
    print("    two distance settings (0 vs 500 cm) on the same path.")
    print("  * Center/Sub/Rear: loop that jack into a capture input, or use")
    print("    a measurement microphone (REW/ARTA) and compare the arrival")
    print("    of the same click at 0 and 500 cm. The C/Sub jack is not")
    print("    looped in this harness.")
    print("  * Expected direction: larger distance = later arrival; 500 cm")
    print("    is 14.693 ms later than 0 cm on the front pair, and the four")
    print("    surround channels keep the 220 us base at 0 cm.")
    print("\nNO DISTANCE MEASUREMENT WAS PERFORMED BY THIS COMMAND.")
    return 0


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(
        prog="zxr-spk-test.py",
        description=(
            "ZxR speaker-tuning hardware harness: preflight, front-level "
            "loopback, bass-redirect front-path check and a distance report."
        ),
        epilog=(
            "Wiring for front-level/bass: ZxR front RCA L/R -> DBpro RCA "
            "line-in (capture hw:ZxR,6).  No sudo; only user PipeWire/"
            "WirePlumber can be stopped with --release-pipewire."
        ),
    )
    ap.add_argument("command", nargs="?", default="preflight",
                    choices=("preflight", "front-level", "bass", "distance",
                             "all"),
                    help="action (default: preflight)")
    ap.add_argument("--workdir", help="directory for the WAV and captures "
                                      "(default: a fresh /tmp/opencode dir)")
    ap.add_argument("--master-db", type=float, default=MASTER_DB,
                    help=f"Master during the test (default: {MASTER_DB:g} dB)")
    ap.add_argument("--release-pipewire", action="store_true",
                    help="if a PCM is busy, stop only user PipeWire/WirePlumber "
                         "for the test and restart it afterwards")
    ap.add_argument("--keep", action="store_true", help="keep the WAV/captures")
    args = ap.parse_args(argv)

    if not (-90.0 <= args.master_db <= 0.0):
        print("ERROR: --master-db must be between -90 and 0 dB", file=sys.stderr)
        return 2

    if args.command == "distance":
        try:
            check_tools()
            card_index()
        except Fail as exc:
            print(f"ERROR: {exc}", file=sys.stderr)
            return 2
        return print_distance()

    rc = preflight()
    if rc != 0 or args.command == "preflight":
        return rc

    base = "/tmp/opencode" if os.path.isdir("/tmp/opencode") else None
    workdir = args.workdir or tempfile.mkdtemp(prefix="zxr-spk-", dir=base)
    os.makedirs(workdir, exist_ok=True)

    if args.command == "front-level":
        return run_front_level(args, workdir)
    if args.command == "bass":
        return run_bass(args, workdir)

    # all: front path first, then the bass front-path check, then the report.
    rc = run_front_level(args, workdir)
    rc2 = run_bass(args, workdir)
    print()
    print_distance()
    return rc or rc2


if __name__ == "__main__":
    raise SystemExit(main())
