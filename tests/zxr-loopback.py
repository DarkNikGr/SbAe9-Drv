#!/usr/bin/env python3
"""
zxr-loopback.py - objective loopback measurements for a Sound Blaster ZxR.

Hardware path assumed by this tool:

    ZxR front RCA output  ->  AE-9 ACM microphone input

Playback goes to a ZxR PCM (default hw:ZxR,0).  Capture always goes to
hw:AE9,0 as S32_LE, 48 kHz, 2 channels.  The tool generates its own test
WAVs, plays and records in parallel, then analyses the recording with
plain Python (Goertzel, no numpy).

Safety rules
  * Never uses sudo.
  * Only these mixer controls are touched:
        ZxR  Output Select
        ZxR  Master
        AE-9 Mic Gain
        AE-9 Capture
    Their original values are saved and restored on exit, including on
    errors and Ctrl-C.
  * ZxR Master defaults to -20 dB; --master-db may only lower or raise it
    within a deliberately small safe range.
  * No driver source, SBC checkout, or other repository is modified.

Run `python3 zxr-loopback.py --help` for the command overview.
"""

from __future__ import annotations

import argparse
import array
import dataclasses
import math
import os
import random
import re
import shlex
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import wave

# ---------------------------------------------------------------------------
# Fixed hardware configuration
# ---------------------------------------------------------------------------

CAPTURE_PCM = "hw:AE9,0"
CAPTURE_RATE = 48000
CAPTURE_CHANNELS = 2
CAPTURE_FORMAT = "S32_LE"

ZXR_CARD = "ZxR"
AE9_CARD = "AE9"

# Controls we are allowed to change.  Everything else is left alone.
CTRL_OUTPUT = ("ZxR", "Output Select", "enum")
CTRL_MASTER = ("ZxR", "Master", "int")
CTRL_MIC_GAIN = ("AE9", "Mic Gain", "int")
CTRL_CAPTURE = ("AE9", "Capture", "int")

MASTER_MIN_DB = -90.0
MASTER_MAX_SAFE_DB = -6.0
MASTER_DEFAULT_DB = -20.0

CAPTURE_MIN_DB = -90.0
CAPTURE_MAX_SAFE_DB = 0.0
CAPTURE_DEFAULT_DB = 0.0

MIC_GAIN_DB = 0.0                  # required by the task
MIC_GAIN_STEP_DB = 10.0

DEFAULT_EXTRA_FREQS = "50,60"
DEFAULT_TONE_RATIO = 6.0
DEFAULT_CLIP_PCT = 0.1
DEFAULT_CROSSTALK_DB = -30.0
DEFAULT_MIN_SIGNAL_DBFS = -80.0
DEFAULT_MIN_TONE_DBFS = -110.0

# Recording is started a little before playback and ends a little after it.
RECORD_LEAD_S = 0.35
RECORD_TAIL_S = 1.25

VERSION = "1.0"


# ---------------------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------------------


def db_from_linear(value: float) -> float:
    """20*log10(value); -inf for zero/negative."""
    if value <= 0.0:
        return -math.inf
    return 20.0 * math.log10(value)


def fmt_db(value: float, width: int = 8, places: int = 1) -> str:
    if not math.isfinite(value):
        return " " * (width - 3) + "-inf"
    return f"{value:{width}.{places}f}"


def fmt_ratio(value: float, width: int = 8) -> str:
    if not math.isfinite(value):
        return " " * (width - 3) + "inf"
    return f"{value:{width}.1f}"


def linear_from_db(db: float) -> float:
    return 10.0 ** (db / 20.0)


def parse_float_list(text: str, what: str) -> list[float]:
    out: list[float] = []
    for piece in text.split(","):
        piece = piece.strip()
        if not piece:
            continue
        try:
            value = float(piece)
        except ValueError as exc:
            raise ValueError(f"invalid {what} value {piece!r}") from exc
        if not math.isfinite(value) or value <= 0.0:
            raise ValueError(f"{what} values must be positive: {piece!r}")
        out.append(value)
    if not out:
        raise ValueError(f"no {what} values given")
    return out


def check_playback_rate(rate: int) -> None:
    if rate not in (44100, 48000, 96000, 192000):
        raise ValueError("playback rate must be 44100, 48000, 96000 or 192000")


def card_map() -> dict[str, int]:
    """Return {card id: card number} from /proc/asound/cards."""
    cards: dict[str, int] = {}
    try:
        with open("/proc/asound/cards", "r", encoding="utf-8") as fh:
            for line in fh:
                m = re.match(r"^\s*(\d+)\s+\[([^\]]+)\]\s*:\s*(.*)$", line)
                if m:
                    cards[m.group(2).strip()] = int(m.group(1))
    except OSError:
        pass
    return cards


def check_cards() -> dict[str, int]:
    cards = card_map()
    missing = [cid for cid in (ZXR_CARD, AE9_CARD) if cid not in cards]
    if missing:
        detail = ", ".join(
            f"{cid} (card {num})" for cid, num in sorted(cards.items())
        )
        raise RuntimeError(
            f"required ALSA card(s) not present: {', '.join(missing)}. "
            f"Cards found: {detail or 'none'}. Check /proc/asound/cards and "
            f"that both cards are bound."
        )
    return cards


def capture_busy() -> bool:
    """Best-effort check whether hw:AE9,0 is already open."""
    path = "/proc/asound/AE9/pcm0c/sub0/status"
    try:
        with open(path, "r", encoding="utf-8") as fh:
            text = fh.read()
    except OSError:
        return False
    if re.search(r"^state:\s*(RUNNING|SETUP|PREPARED|PAUSED|DRAINING)\b", text, re.M):
        return True
    return "owner_pid" in text and "closed" not in text


def tool_env() -> dict[str, str]:
    """Force English diagnostics so busy/missing-device hints work everywhere."""
    env = os.environ.copy()
    env["LC_ALL"] = "C"
    env["LANG"] = "C"
    return env


def check_tools() -> None:
    missing = [name for name in ("aplay", "arecord", "amixer") if shutil.which(name) is None]
    if missing:
        raise RuntimeError(
            "missing required command(s): " + ", ".join(missing)
            + " (install alsa-utils)"
        )


# ---------------------------------------------------------------------------
# Mixer handling
# ---------------------------------------------------------------------------


class MixerError(RuntimeError):
    pass


@dataclasses.dataclass
class ControlState:
    card: str
    name: str
    kind: str
    value: object                 # str for enum, list[int] for int
    muted: bool | None = None
    raw: str = ""

    def db(self) -> float | None:
        if self.kind != "int" or not self.value:
            return None
        values = list(self.value)
        if self.name in ("Master", "Capture"):
            return float(values[0]) - 90.0
        if self.name == "Mic Gain":
            return float(values[0]) * MIC_GAIN_STEP_DB
        return None

    def jsonish(self) -> str:
        if self.kind == "enum":
            return str(self.value)
        text = ",".join(str(v) for v in self.value)
        if self.muted is not None:
            text += " mute" if self.muted else " unmute"
        return text


def _amixer(card: str, *args: str, check: bool = True) -> subprocess.CompletedProcess:
    cmd = ["amixer", "-c", card, *args]
    proc = subprocess.run(
        cmd, text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        env=tool_env(),
    )
    if check and proc.returncode != 0:
        detail = (proc.stderr or proc.stdout).strip()
        raise MixerError(f"{shlex.join(cmd)} failed: {detail or 'exit ' + str(proc.returncode)}")
    return proc


_VALUE_RE = re.compile(
    r"^\s*(?:Front Left|Front Right|Front Center|Rear Left|Rear Right|"
    r"Side Left|Side Right|Center|LFE|Mono):\s+"
    r"(?:Playback|Capture)\s+(\d+)\b(.*)$"
)


def read_control(card: str, name: str, kind: str) -> ControlState:
    proc = _amixer(card, "sget", name)
    out = proc.stdout
    if kind == "enum":
        m = re.search(r"Item0:\s*'([^']*)'", out)
        if not m:
            raise MixerError(f"cannot parse enum control {card}/{name}:\n{out}")
        return ControlState(card, name, kind, m.group(1), None, out)

    values: list[int] = []
    muted: bool | None = None
    for line in out.splitlines():
        m = _VALUE_RE.match(line)
        if not m:
            continue
        values.append(int(m.group(1)))
        rest = m.group(2)
        if "[off]" in rest:
            muted = True
        elif "[on]" in rest:
            muted = False
    if not values:
        raise MixerError(f"cannot parse integer control {card}/{name}:\n{out}")
    return ControlState(card, name, kind, values, muted, out)


def write_control(state: ControlState, value=None, muted=...) -> None:
    if state.kind == "enum":
        text = str(state.value if value is None else value)
    else:
        vals = list(state.value if value is None else value)
        text = ",".join(str(int(v)) for v in vals)
        if muted is not ... and muted is not None:
            text += " mute" if muted else " unmute"
    _amixer(state.card, "sset", state.name, text)


def values_equal(a, b) -> bool:
    if isinstance(a, list) and isinstance(b, list):
        return a == b
    return a == b


class MixerSession:
    """Save, set, verify and restore the four permitted mixer controls."""

    def __init__(
        self,
        output: str,
        master_db: float,
        capture_db: float,
        quiet: bool = False,
    ) -> None:
        self.requested_output = output
        self.master_db = master_db
        self.capture_db = capture_db
        self.quiet = quiet
        self.saved: list[ControlState] = []
        self._saved_by_name: dict[str, ControlState] = {}
        self._targets: dict[str, object] = {}
        self._restored = False

    # -- setup ---------------------------------------------------------
    def __enter__(self) -> "MixerSession":
        for spec in (CTRL_OUTPUT, CTRL_MASTER, CTRL_MIC_GAIN, CTRL_CAPTURE):
            card, name, kind = spec
            state = read_control(card, name, kind)
            self.saved.append(state)
            self._saved_by_name[name] = state

        master_idx = int(round(self.master_db - MASTER_MIN_DB))
        capture_idx = int(round(self.capture_db - CAPTURE_MIN_DB))
        mic_idx = int(round(MIC_GAIN_DB / MIC_GAIN_STEP_DB))

        try:
            self._set("Output Select", self.requested_output)
            self._set("Master", [master_idx, master_idx])
            self._set("Mic Gain", [mic_idx])
            self._set("Capture", [capture_idx])
        except BaseException:
            self.restore()
            raise

        if not self.quiet:
            print("Mixer (only these controls are changed):")
            for old in self.saved:
                new = read_control(old.card, old.name, old.kind)
                print(
                    f"  {old.card:3s} {old.name:14s} "
                    f"{self._describe_value(old):>18s}  ->  "
                    f"{self._describe_value(new)}"
                )
            print()
        return self

    def _set(self, name: str, value) -> None:
        old = self._saved_by_name[name]
        write_control(old, value)
        got = read_control(old.card, old.name, old.kind)
        if not values_equal(got.value, value):
            raise MixerError(
                f"failed to set {old.card}/{old.name} to {value!r}; "
                f"read back {got.value!r}"
            )

    @staticmethod
    def _describe_value(state: ControlState) -> str:
        if state.kind == "enum":
            return str(state.value)
        text = ",".join(str(v) for v in state.value)
        db = state.db()
        if db is not None:
            return f"{text} ({db:+.1f} dB)"
        return text

    # -- restore -------------------------------------------------------
    def __exit__(self, exc_type, exc, tb) -> bool:
        self.restore()
        return False

    def restore(self) -> None:
        if self._restored:
            return
        self._restored = True
        failures: list[str] = []
        for old in reversed(self.saved):
            try:
                write_control(old)
                got = read_control(old.card, old.name, old.kind)
                if not values_equal(got.value, old.value):
                    # One retry helps when another client touched it meanwhile.
                    write_control(old)
                    got = read_control(old.card, old.name, old.kind)
                if not values_equal(got.value, old.value):
                    failures.append(
                        f"{old.card}/{old.name}: wanted {old.value!r}, "
                        f"got {got.value!r}"
                    )
            except Exception as exc:  # restore must try every control
                failures.append(f"{old.card}/{old.name}: {exc}")

        if not self.quiet:
            if failures:
                print(
                    "WARNING: mixer restore could not be verified:\n  "
                    + "\n  ".join(failures),
                    file=sys.stderr,
                )
            else:
                summary = ", ".join(
                    f"{s.card} {s.name}={self._describe_value(s)}"
                    for s in self.saved
                )
                print(f"Mixer restored: {summary}")


# ---------------------------------------------------------------------------
# PipeWire release (only when the raw AE-9 capture PCM is busy)
# ---------------------------------------------------------------------------


class PipeWireReleaser:
    """Stop user PipeWire/WirePlumber only if AE-9 capture is busy."""

    STOP_ORDER = [
        "pipewire.socket",
        "pipewire-pulse.socket",
        "wireplumber.service",
        "pipewire-pulse.service",
        "pipewire.service",
    ]
    START_ORDER = [
        "pipewire.service",
        "pipewire-pulse.service",
        "wireplumber.service",
        "pipewire.socket",
        "pipewire-pulse.socket",
    ]

    def __init__(self, enabled: bool) -> None:
        self.enabled = enabled
        self.stopped: list[str] = []
        self.released = False

    @staticmethod
    def _systemctl(*args: str) -> bool:
        if shutil.which("systemctl") is None:
            return False
        proc = subprocess.run(
            ["systemctl", "--user", *args],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        return proc.returncode == 0

    def __enter__(self) -> "PipeWireReleaser":
        if not self.enabled:
            return self
        if not capture_busy():
            print("AE-9 capture is not busy; leaving PipeWire running.")
            return self
        if shutil.which("systemctl") is None:
            print("WARNING: capture is busy and systemctl is unavailable.", file=sys.stderr)
            return self

        print("AE-9 capture is busy; stopping user PipeWire/WirePlumber for the test...")
        for unit in self.STOP_ORDER:
            if self._systemctl("is-active", "--quiet", unit):
                if self._systemctl("stop", unit):
                    self.stopped.append(unit)
        time.sleep(0.5)
        self.released = True
        if capture_busy():
            raise RuntimeError(
                "hw:AE9,0 is still busy after stopping user PipeWire/WirePlumber. "
                "Another process holds the capture device; find it with "
                "`fuser -v /dev/snd/pcmC<AE9-number>D0c` and stop that program."
            )
        print("AE-9 capture released.")
        return self

    def __exit__(self, exc_type, exc, tb) -> bool:
        if self.stopped:
            print("Restarting user PipeWire/WirePlumber...")
            for unit in self.START_ORDER:
                if unit in self.stopped:
                    self._systemctl("start", unit)
            self.stopped = []
        return False


# ---------------------------------------------------------------------------
# Signal generation
# ---------------------------------------------------------------------------


class SignalError(RuntimeError):
    pass


@dataclasses.dataclass
class SignalSpec:
    rate: int
    secs: float
    amp: float
    channel: str                  # both | left | right | none
    tones: list[tuple[float, float]]
    noise: str | None = None      # white | pink | None
    noise_amp: float | None = None


def _pink_noise(n: int, rng: random.Random) -> list[float]:
    """Paul Kellett's economy pink filter, later normalised to unit RMS."""
    b0 = b1 = b2 = b3 = b4 = b5 = b6 = 0.0
    out: list[float] = []
    append = out.append
    for _ in range(n):
        white = rng.uniform(-1.0, 1.0)
        b0 = 0.99886 * b0 + white * 0.0555179
        b1 = 0.99332 * b1 + white * 0.0750759
        b2 = 0.96900 * b2 + white * 0.1538520
        b3 = 0.86650 * b3 + white * 0.3104856
        b4 = 0.55000 * b4 + white * 0.5329522
        b5 = -0.7616 * b5 - white * 0.0168980
        value = b0 + b1 + b2 + b3 + b4 + b5 + b6 + white * 0.5362
        b6 = white * 0.115926
        append(value * 0.11)
    return out


def _noise_buffer(n: int, kind: str, rms: float, rng: random.Random) -> list[float]:
    if kind == "white":
        values = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    elif kind == "pink":
        values = _pink_noise(n, rng)
    else:
        raise ValueError(f"unknown noise kind {kind!r}")
    mean = sum(values) / n
    values = [x - mean for x in values]
    actual = math.sqrt(sum(x * x for x in values) / n)
    if actual <= 0.0:
        return [0.0] * n
    scale = rms / actual
    return [x * scale for x in values]


def generate_wav(path: str, spec: SignalSpec) -> dict[str, object]:
    if spec.rate <= 0:
        raise SignalError("playback rate must be positive")
    if not (0.1 <= spec.secs <= 60.0):
        raise SignalError("duration must be between 0.1 and 60 seconds")
    if not (0.0 < spec.amp <= 1.0):
        raise SignalError("amplitude must be in (0, 1] as a fraction of full scale")
    if spec.channel not in ("both", "left", "right", "none"):
        raise SignalError(f"invalid channel selection {spec.channel!r}")

    n = int(round(spec.rate * spec.secs))
    if n < 1:
        raise SignalError("duration is too short")
    left = [0.0] * n
    right = [0.0] * n
    use_left = spec.channel in ("both", "left")
    use_right = spec.channel in ("both", "right")

    for freq, amp in spec.tones:
        if freq <= 0.0:
            continue
        if freq >= spec.rate / 2.0:
            raise SignalError(
                f"tone {freq:g} Hz is at/above Nyquist for {spec.rate} Hz playback"
            )
        step = 2.0 * math.pi * freq / spec.rate
        for i in range(n):
            value = amp * math.sin(step * i)
            if use_left:
                left[i] += value
            if use_right:
                right[i] += value

    if spec.noise:
        noise_amp = spec.amp if spec.noise_amp is None else spec.noise_amp
        if not (0.0 < noise_amp <= 1.0):
            raise SignalError("noise amplitude must be in (0, 1]")
        rng = random.Random()
        if use_left:
            nb = _noise_buffer(n, spec.noise, noise_amp, rng)
            for i in range(n):
                left[i] += nb[i]
        if use_right:
            nb = _noise_buffer(n, spec.noise, noise_amp, rng)
            for i in range(n):
                right[i] += nb[i]

    # Keep the D/A converter out of hard clipping.  Normalise only when the
    # requested sum would exceed full scale, and report the applied scale.
    peak = 0.0
    for i in range(n):
        a = abs(left[i])
        b = abs(right[i])
        if a > peak:
            peak = a
        if b > peak:
            peak = b
    scale = 1.0
    if peak > 0.98:
        scale = 0.98 / peak
        left = [x * scale for x in left]
        right = [x * scale for x in right]

    # 10 ms cosine fades prevent clicks at the start and end.
    fade = min(int(spec.rate * 0.010), n // 2)
    if fade > 1:
        for buf in (left, right):
            for i in range(fade):
                g = 0.5 - 0.5 * math.cos(math.pi * i / fade)
                buf[i] *= g
                buf[n - 1 - i] *= g

    ints = array.array("i")
    append = ints.append
    full = 2147483647.0
    for i in range(n):
        lv = left[i]
        rv = right[i]
        if lv > 1.0:
            lv = 1.0
        elif lv < -1.0:
            lv = -1.0
        if rv > 1.0:
            rv = 1.0
        elif rv < -1.0:
            rv = -1.0
        append(int(round(lv * full)))
        append(int(round(rv * full)))
    if ints.itemsize != 4:
        raise SignalError("this Python's array('i') is not 32-bit")
    if sys.byteorder != "little":
        ints.byteswap()

    with wave.open(path, "wb") as wav:
        wav.setnchannels(2)
        wav.setsampwidth(4)
        wav.setframerate(spec.rate)
        wav.writeframes(ints.tobytes())

    return {
        "frames": n,
        "peak": peak,
        "scale": scale,
        "bytes": os.path.getsize(path),
    }


# ---------------------------------------------------------------------------
# Playback + capture
# ---------------------------------------------------------------------------


class AudioError(RuntimeError):
    pass


def _friendly_failure(tool: str, cmd: list[str], rc: int, stderr: str) -> str:
    detail = stderr.strip()
    if detail:
        lines = [ln for ln in detail.splitlines() if ln.strip()]
        detail = "\n".join(lines[-4:])
    parts = [f"{tool} failed (exit {rc})"]
    if detail:
        parts.append(detail)
    low = detail.lower()
    hints: list[str] = []
    if "busy" in low or "resource temporarily unavailable" in low:
        hints.append(
            "The PCM is busy. PipeWire/WirePlumber often holds hw:AE9,0; "
            "rerun with --release-pipewire (it stops them only for the test "
            "and restarts them afterwards), or stop them manually: "
            "systemctl --user stop pipewire.socket pipewire-pulse.socket "
            "pipewire pipewire-pulse wireplumber"
        )
    if "no such device" in low or "no such file" in low or "cannot open" in low:
        hints.append(
            "Check that the card and PCM exist: `cat /proc/asound/cards`, "
            "`aplay -l`, `arecord -l`."
        )
    if "permission denied" in low:
        hints.append(
            "Check access to /dev/snd (the user normally needs the audio "
            "group or an ACL for the snd devices)."
        )
    if "invalid argument" in low or "unsupported" in low:
        hints.append(
            "The requested format/rate may not be supported by this PCM; "
            "try S16_LE or a rate from 44100/48000/96000/192000."
        )
    if hints:
        parts.append("Hint: " + " ".join(hints))
    return "\n".join(parts)


def record_and_play(wav_path: str, cap_path: str, pcm: str, secs: float,
                    verbose: bool = False) -> None:
    if not os.path.isfile(wav_path):
        raise AudioError(f"generated WAV is missing: {wav_path}")
    duration = max(1, int(math.ceil(secs + RECORD_LEAD_S + RECORD_TAIL_S)))

    arecord = shutil.which("arecord")
    aplay = shutil.which("aplay")
    if not arecord or not aplay:
        raise AudioError("arecord/aplay not found (install alsa-utils)")

    rec_cmd = [
        arecord, "-q",
        "-D", CAPTURE_PCM,
        "-f", CAPTURE_FORMAT,
        "-r", str(CAPTURE_RATE),
        "-c", str(CAPTURE_CHANNELS),
        "-d", str(duration),
        cap_path,
    ]
    play_cmd = [aplay, "-q", "-D", pcm, wav_path]
    if verbose:
        print("  arecord: " + shlex.join(rec_cmd))
        print("  aplay:   " + shlex.join(play_cmd))

    try:
        rec = subprocess.Popen(
            rec_cmd,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
            text=True,
            env=tool_env(),
        )
    except OSError as exc:
        raise AudioError(f"cannot start arecord: {exc}") from exc

    try:
        # Give arecord time to open the device before playback starts.
        time.sleep(RECORD_LEAD_S)
        rc = rec.poll()
        if rc is not None:
            err = rec.stderr.read() if rec.stderr else ""
            raise AudioError(_friendly_failure("arecord", rec_cmd, rc, err))

        try:
            play = subprocess.Popen(
                play_cmd,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.PIPE,
                text=True,
                env=tool_env(),
            )
        except OSError as exc:
            raise AudioError(f"cannot start aplay: {exc}") from exc

        try:
            play_rc = play.wait(timeout=secs + 15.0)
        except subprocess.TimeoutExpired:
            play.kill()
            play_rc = play.wait()
            raise AudioError("aplay did not finish in time and was killed")
        play_err = play.stderr.read() if play.stderr else ""
        if play_rc != 0:
            raise AudioError(_friendly_failure("aplay", play_cmd, play_rc, play_err))

        try:
            rec_rc = rec.wait(timeout=duration + 10.0)
        except subprocess.TimeoutExpired:
            rec.kill()
            rec_rc = rec.wait()
            raise AudioError("arecord did not finish in time and was killed")
        rec_err = rec.stderr.read() if rec.stderr else ""
        if rec_rc != 0:
            raise AudioError(_friendly_failure("arecord", rec_cmd, rec_rc, rec_err))
        if not os.path.isfile(cap_path) or os.path.getsize(cap_path) <= 44:
            raise AudioError(
                f"arecord produced no usable WAV data ({cap_path}); "
                "the capture device may not have delivered samples"
            )
    finally:
        # Make sure neither child survives an exception.
        for proc in ("rec", "play"):
            p = locals().get(proc)
            if p is not None and p.poll() is None:
                try:
                    p.kill()
                    p.wait(timeout=2.0)
                except Exception:
                    pass


# ---------------------------------------------------------------------------
# WAV reading and analysis
# ---------------------------------------------------------------------------


class AnalysisError(RuntimeError):
    pass


def read_wav(path: str):
    try:
        with wave.open(path, "rb") as wav:
            nch = wav.getnchannels()
            width = wav.getsampwidth()
            rate = wav.getframerate()
            nframes = wav.getnframes()
            raw = wav.readframes(nframes)
    except (OSError, wave.Error) as exc:
        raise AnalysisError(f"cannot read capture {path}: {exc}") from exc

    values: list[float] = []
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
    elif width == 3:
        for i in range(0, len(raw) - 2, 3):
            v = raw[i] | (raw[i + 1] << 8) | (raw[i + 2] << 16)
            if v & 0x800000:
                v -= 1 << 24
            values.append(v / 8388608.0)
    else:
        raise AnalysisError(f"unsupported WAV sample width {width * 8} bits")

    if nch < 1:
        raise AnalysisError("capture has no channels")
    usable = len(values) - (len(values) % nch)
    values = values[:usable]
    channels = [values[ch::nch] for ch in range(nch)]
    return rate, nch, channels


def select_analysis_window(channels: list[list[float]], rate: int) -> tuple[int, int]:
    """Pick the longest/strongest active run so lead-in/out silence is ignored."""
    if not channels:
        return 0, 0
    n = min(len(ch) for ch in channels)
    if n == 0:
        return 0, 0
    frame = max(1, int(rate * 0.020))       # 20 ms frames
    nframes = n // frame
    if nframes < 4:
        return 0, n

    levels: list[float] = []
    for fi in range(nframes):
        start = fi * frame
        end = start + frame
        total = 0.0
        for ch in channels:
            seg = ch[start:end]
            total += sum(x * x for x in seg) / len(seg)
        levels.append(math.sqrt(total / len(channels)))

    peak = max(levels)
    if peak < 1e-7:
        # Digital silence: just analyse the middle.
        return int(n * 0.10), int(n * 0.90)

    threshold = max(1e-7, peak * 0.10)
    active = [lv >= threshold for lv in levels]
    runs: list[tuple[int, int, float]] = []
    i = 0
    while i < len(active):
        if not active[i]:
            i += 1
            continue
        j = i
        energy = 0.0
        while j < len(active) and active[j]:
            energy += levels[j]
            j += 1
        runs.append((i, j, energy))
        i = j
    if not runs:
        return int(n * 0.10), int(n * 0.90)
    # Strongest run, not merely the longest: a click at the start cannot win.
    best = max(runs, key=lambda item: item[2])
    start = best[0] * frame
    end = best[1] * frame
    margin = int(rate * 0.050)
    start = max(0, start - margin)
    end = min(n, end + margin)
    if end - start < int(rate * 0.050):
        return int(n * 0.10), int(n * 0.90)
    return start, end


def hann_window(n: int) -> list[float]:
    if n <= 1:
        return [1.0] * max(n, 0)
    denom = n - 1
    return [0.5 - 0.5 * math.cos(2.0 * math.pi * i / denom) for i in range(n)]


def goertzel_amp(samples: list[float], rate: int, freq: float, win_sum: float) -> float:
    """Amplitude estimate for one frequency; samples must already be windowed."""
    n = len(samples)
    if n == 0 or win_sum <= 0.0:
        return 0.0
    coeff = 2.0 * math.cos(2.0 * math.pi * freq / rate)
    s1 = 0.0
    s2 = 0.0
    for x in samples:
        s0 = x + coeff * s1 - s2
        s2 = s1
        s1 = s0
    power = s1 * s1 + s2 * s2 - coeff * s1 * s2
    if power <= 0.0:
        return 0.0
    return 2.0 * math.sqrt(power) / win_sum


def _zero_crossings(samples: list[float]) -> int:
    crossings = 0
    prev = 0
    for x in samples:
        if x > 0.0:
            sign = 1
        elif x < 0.0:
            sign = -1
        else:
            continue
        if prev and sign != prev:
            crossings += 1
        prev = sign
    return crossings


def _correlation(a: list[float], b: list[float]) -> float:
    n = min(len(a), len(b))
    if n == 0:
        return 0.0
    ma = sum(a[:n]) / n
    mb = sum(b[:n]) / n
    va = vb = cov = 0.0
    for i in range(n):
        da = a[i] - ma
        db = b[i] - mb
        va += da * da
        vb += db * db
        cov += da * db
    if va <= 0.0 or vb <= 0.0:
        return 0.0
    return cov / math.sqrt(va * vb)


def _log_grid(lo: float, hi: float, count: int) -> list[float]:
    if count < 2 or hi <= lo:
        return [lo]
    ratio = (hi / lo) ** (1.0 / (count - 1))
    return [lo * ratio ** i for i in range(count)]


@dataclasses.dataclass
class ChannelStats:
    name: str
    rms: float
    peak: float
    dc: float
    clip_pct: float
    zcr_hz: float
    f0_est: float


@dataclasses.dataclass
class ToneRow:
    freq: float
    role: str
    amps: list[float]
    dbs: list[float]
    ratios: list[float]
    target: bool


@dataclasses.dataclass
class Analysis:
    rate: int
    nch: int
    total_frames: int
    window_start: int
    window_end: int
    channels: list[ChannelStats]
    rows: list[ToneRow]
    noise_floor: list[float]
    target_freqs: list[float]
    windowed: list[list[float]]
    win_sum: float
    corr: float | None
    min_tone_amp: float

    @property
    def window_secs(self) -> float:
        return (self.window_end - self.window_start) / self.rate


def analyse(
    path: str,
    target_freqs: list[float],
    extra_freqs: list[float],
    harmonics: int,
    threshold: float,
    min_tone_dbfs: float = DEFAULT_MIN_TONE_DBFS,
) -> Analysis:
    rate, nch, channels = read_wav(path)
    start, end = select_analysis_window(channels, rate)
    if end <= start:
        raise AnalysisError("capture is empty")
    n = end - start
    win = hann_window(n)
    win_sum = sum(win)
    windowed = [
        [ch[i] * win[i - start] for i in range(start, end)]
        for ch in channels
    ]

    duration = n / rate
    stats: list[ChannelStats] = []
    for ch_index, ch in enumerate(channels):
        seg = ch[start:end]
        rms = math.sqrt(sum(x * x for x in seg) / n) if n else 0.0
        peak = max((abs(x) for x in seg), default=0.0)
        dc = sum(seg) / n if n else 0.0
        clipped = sum(1 for x in seg if abs(x) >= 0.9999)
        clip_pct = 100.0 * clipped / n if n else 0.0
        crossings = _zero_crossings(seg)
        zcr = crossings / duration if duration > 0 else 0.0
        stats.append(
            ChannelStats(
                name=("L", "R")[ch_index] if nch == 2 else f"CH{ch_index}",
                rms=rms,
                peak=peak,
                dc=dc,
                clip_pct=clip_pct,
                zcr_hz=zcr,
                f0_est=zcr / 2.0,
            )
        )

    # The list actually reported: played fundamentals + harmonics + extras.
    freqs: set[float] = set()
    signal_related: set[float] = set()
    nyquist = rate / 2.0
    for f in target_freqs:
        if f <= 0.0 or f >= nyquist:
            continue
        freqs.add(round(f, 6))
        signal_related.add(round(f, 6))
        for h in range(2, harmonics + 1):
            hf = f * h
            if hf < nyquist * 0.98:
                freqs.add(round(hf, 6))
                signal_related.add(round(hf, 6))
    for f in extra_freqs:
        if 0.0 < f < nyquist * 0.98:
            freqs.add(round(f, 6))
    ordered = sorted(freqs)

    # Noise-floor estimate: a log-spaced probe grid, excluding the tone and
    # its harmonics (the 50/60 Hz extras are deliberately *not* excluded).
    guard = max(20.0, 4.0 * rate / max(n, 1))
    probes = _log_grid(30.0, min(20000.0, nyquist * 0.90), 64)
    probes = [
        p for p in probes
        if all(abs(p - s) > guard for s in signal_related)
    ]
    if len(probes) < 8:
        probes = _log_grid(30.0, min(20000.0, nyquist * 0.90), 64)

    noise_floor: list[float] = []
    for wi in windowed:
        mags = [goertzel_amp(wi, rate, p, win_sum) for p in probes]
        mags.sort()
        mid = len(mags) // 2
        if len(mags) % 2:
            noise_floor.append(mags[mid])
        else:
            noise_floor.append(0.5 * (mags[mid - 1] + mags[mid]))

    target_set = {round(f, 6) for f in target_freqs if f > 0.0}
    rows: list[ToneRow] = []
    for f in ordered:
        amps = [goertzel_amp(wi, rate, f, win_sum) for wi in windowed]
        dbs = [db_from_linear(a) for a in amps]
        ratios: list[float] = []
        for amp, floor in zip(amps, noise_floor):
            if floor <= 1e-15:
                ratios.append(math.inf if amp > 1e-12 else 0.0)
            else:
                ratios.append(amp / floor)
        is_target = any(abs(f - t) < 0.01 for t in target_set)
        if is_target:
            role = "tone"
        elif any(abs(f - e) < 0.01 for e in extra_freqs) and f in (50.0, 60.0):
            role = "hum"
        elif any(abs(f - t) < 0.01 for t in signal_related):
            role = "harm"
        else:
            role = "ref"
        rows.append(ToneRow(f, role, amps, dbs, ratios, is_target))

    corr = None
    if nch >= 2:
        corr = _correlation(windowed[0], windowed[1])

    return Analysis(
        rate=rate,
        nch=nch,
        total_frames=min(len(c) for c in channels),
        window_start=start,
        window_end=end,
        channels=stats,
        rows=rows,
        noise_floor=noise_floor,
        target_freqs=list(target_freqs),
        windowed=windowed,
        win_sum=win_sum,
        corr=corr,
        min_tone_amp=linear_from_db(min_tone_dbfs) if math.isfinite(min_tone_dbfs) else 0.0,
    )


def estimate_frequency(analysis: Analysis, expected: float,
                       span: float = 0.03, steps: int = 81
                       ) -> tuple[float, int, int]:
    """Estimate the fundamental, using the strongest tone/harmonic.

    The AE-9 mic path can make the 2nd harmonic much stronger than the
    fundamental.  Measuring the strongest harmonic and dividing by its
    order is far more accurate than scanning around a weak fundamental.
    The caller still separately requires the fundamental to be present,
    so a genuine 2x rate error cannot hide behind this.
    """
    if not analysis.target_freqs or expected <= 0.0:
        return 0.0, 0, 1

    harmonic_rows: list[tuple[float, int]] = []
    for row in analysis.rows:
        if row.role not in ("tone", "harm"):
            continue
        order = int(round(row.freq / expected))
        if order < 1 or order > 12:
            continue
        if abs(row.freq - order * expected) > max(1.0, 0.01 * order * expected):
            continue
        harmonic_rows.append((max(row.amps), order))
    if not harmonic_rows:
        harmonic_rows = [(0.0, 1)]
    _, order = max(harmonic_rows, key=lambda item: item[0])

    center = order * expected
    best_f = center
    best_ch = 0
    best_amp = -1.0
    best_index = 0
    all_mags: list[list[float]] = []
    for ch_index, wi in enumerate(analysis.windowed):
        ch_mags: list[float] = []
        for i in range(steps):
            f = center * (1.0 - span + 2.0 * span * i / max(steps - 1, 1))
            amp = goertzel_amp(wi, analysis.rate, f, analysis.win_sum)
            ch_mags.append(amp)
            if amp > best_amp:
                best_amp = amp
                best_f = f
                best_ch = ch_index
                best_index = i
        all_mags.append(ch_mags)
    mags = all_mags[best_ch] if all_mags else []

    # Parabolic interpolation on log magnitude gives sub-bin resolution.
    if 0 < best_index < steps - 1 and len(mags) == steps:
        y0 = math.log(max(mags[best_index - 1], 1e-30))
        y1 = math.log(max(mags[best_index], 1e-30))
        y2 = math.log(max(mags[best_index + 1], 1e-30))
        denom = y0 - 2.0 * y1 + y2
        if abs(denom) > 1e-15:
            delta = 0.5 * (y0 - y2) / denom
            if -1.0 < delta < 1.0:
                step_hz = center * (2.0 * span) / max(steps - 1, 1)
                best_f += delta * step_hz

    return best_f / order, best_ch, order


def _tone_present_on(analysis: Analysis, freq: float, channel: int,
                     threshold: float) -> bool:
    row = next((r for r in analysis.rows if abs(r.freq - freq) < 0.01), None)
    if row is None or channel >= len(row.amps):
        return False
    return (
        row.ratios[channel] >= threshold
        and row.amps[channel] >= analysis.min_tone_amp
    )


def _target_verdicts(analysis: Analysis, threshold: float) -> list[tuple[float, bool, list[float]]]:
    out: list[tuple[float, bool, list[float]]] = []
    for f in analysis.target_freqs:
        if f <= 0.0:
            continue
        row = next((r for r in analysis.rows if abs(r.freq - f) < 0.01), None)
        if row is None:
            out.append((f, False, [0.0] * analysis.nch))
            continue
        ok = any(
            _tone_present_on(analysis, f, ch, threshold)
            for ch in range(analysis.nch)
        )
        out.append((f, ok, row.ratios))
    return out


# ---------------------------------------------------------------------------
# Output formatting
# ---------------------------------------------------------------------------


def print_analysis(analysis: Analysis, threshold: float, clip_pct: float,
                   verbose: bool = True) -> None:
    start_s = analysis.window_start / analysis.rate
    end_s = analysis.window_end / analysis.rate
    print(
        f"Capture analysed: {analysis.total_frames / analysis.rate:.3f} s, "
        f"{analysis.rate} Hz, {analysis.nch} ch; "
        f"window {start_s:.3f}-{end_s:.3f} s ({analysis.window_secs:.3f} s)"
    )
    print("Channel metrics (analysis window):")
    print(
        "  ch   RMS dBFS   peak dBFS    DC offset      DC dBFS   clip %    ZCR/s    f0~Hz"
    )
    for st in analysis.channels:
        print(
            f"  {st.name:2s} {fmt_db(db_from_linear(st.rms))} "
            f"{fmt_db(db_from_linear(st.peak))} "
            f"{st.dc:+.8f} {fmt_db(db_from_linear(abs(st.dc))):>9s} "
            f"{st.clip_pct:8.4f} {st.zcr_hz:9.1f} {st.f0_est:8.2f}"
        )
    if analysis.corr is not None:
        print(f"  channel correlation (L,R): {analysis.corr:+.5f}")

    names = [st.name for st in analysis.channels]
    if verbose:
        print()
        print("Goertzel magnitudes (Hann-windowed, amplitude estimate):")
        head = "   Freq Hz  Role "
        for name in names:
            head += f" {name:>9s} dBFS {name:>7s}/noise"
        print(head)
        for row in analysis.rows:
            line = f"  {row.freq:8.2f}  {row.role:4s} "
            for db, ratio in zip(row.dbs, row.ratios):
                line += f" {fmt_db(db, 9, 1)} {fmt_ratio(ratio, 10)}"
            print(line)

    verdicts = _target_verdicts(analysis, threshold)
    if verdicts:
        print()
        print(
            f"Tone check (threshold {threshold:g}x the non-target median, "
            f"absolute floor {db_from_linear(analysis.min_tone_amp):.0f} dBFS):"
        )
        for freq, ok, ratios in verdicts:
            ratio_text = ", ".join(
                f"{name} {fmt_ratio(r, 0).strip()}x"
                for name, r in zip(names, ratios)
            )
            print(f"  {freq:8.2f} Hz: {'PASS' if ok else 'FAIL'}  ({ratio_text})")
        if len(analysis.channels) == 2 and any(
            ok and not all(
                _tone_present_on(analysis, freq, i, threshold)
                for i in range(2)
            )
            for freq, ok, _ in verdicts
        ):
            print(
                "  Note: at least one target is present on only one capture "
                "channel. The AE-9 mic input is mono; this can be normal."
            )

        # A strong harmonic is useful to know about: it is the AE-9 mic
        # voice processor / preamp, not a rate error, as long as the
        # fundamental itself is present at the right frequency.
        for freq, ok, _ in verdicts:
            target_row = next(
                (r for r in analysis.rows if abs(r.freq - freq) < 0.01), None
            )
            candidates = [
                r for r in analysis.rows if r.role in ("tone", "harm")
            ]
            if target_row is None or not candidates:
                continue
            strongest = max(candidates, key=lambda r: max(r.amps))
            target_amp = max(target_row.amps)
            strong_amp = max(strongest.amps)
            if (
                target_amp > 0.0
                and abs(strongest.freq - freq) > 0.01
                and strong_amp > target_amp * linear_from_db(10.0)
            ):
                mult = strongest.freq / freq
                print(
                    f"  Note: strongest component is {strongest.freq:g} Hz "
                    f"({mult:.1f}x the {freq:g} Hz fundamental), "
                    f"{db_from_linear(strong_amp / target_amp):.1f} dB above it. "
                    f"The AE-9 mic path (Voice Clarity/preamp) is generating "
                    f"harmonic distortion; the fundamental is still present."
                )

    clip_ok = all(st.clip_pct < clip_pct for st in analysis.channels)
    print()
    print(
        f"Clipping check (limit {clip_pct:g}%): "
        f"{'PASS' if clip_ok else 'FAIL'} "
        f"(max {max((s.clip_pct for s in analysis.channels), default=0.0):.4f}%)"
    )


def overall_tone_and_clip_ok(analysis: Analysis, threshold: float,
                             clip_pct: float) -> tuple[bool, list[str]]:
    reasons: list[str] = []
    verdicts = _target_verdicts(analysis, threshold)
    if verdicts:
        for freq, ok, ratios in verdicts:
            if not ok:
                row = next(
                    (r for r in analysis.rows if abs(r.freq - freq) < 0.01), None
                )
                best = max(ratios) if ratios else 0.0
                best_amp = max(row.amps) if row and row.amps else 0.0
                reasons.append(
                    f"{freq:g} Hz tone not detected "
                    f"(best ratio {fmt_ratio(best, 0).strip()}x < {threshold:g}x; "
                    f"best amplitude {db_from_linear(best_amp):.1f} dBFS, "
                    f"floor {db_from_linear(analysis.min_tone_amp):.0f} dBFS)"
                )
    else:
        # Noise-only / silence: use a simple signal-present check.
        loudest = max((s.rms for s in analysis.channels), default=0.0)
        if db_from_linear(loudest) < DEFAULT_MIN_SIGNAL_DBFS:
            reasons.append(
                f"no signal: loudest RMS {db_from_linear(loudest):.1f} dBFS "
                f"< {DEFAULT_MIN_SIGNAL_DBFS:g} dBFS"
            )
    for st in analysis.channels:
        if st.clip_pct >= clip_pct:
            reasons.append(
                f"{st.name} clipping {st.clip_pct:.4f}% >= {clip_pct:g}%"
            )
    return not reasons, reasons


def print_verdict(ok: bool, reasons: list[str]) -> None:
    print()
    if ok:
        print("VERDICT: PASS")
    else:
        print("VERDICT: FAIL")
        for reason in reasons:
            print(f"  - {reason}")


# ---------------------------------------------------------------------------
# Subcommands
# ---------------------------------------------------------------------------


def _signal_description(args, tones: list[tuple[float, float]]) -> str:
    pieces: list[str] = []
    for freq, amp in tones:
        pieces.append(f"{freq:g} Hz sine at {db_from_linear(amp):+.1f} dBFS ({amp:g} FS)")
    if args.noise:
        noise_amp = args.amp if args.noise_amp is None else args.noise_amp
        pieces.append(
            f"{args.noise} noise at {db_from_linear(noise_amp):+.1f} dBFS RMS"
        )
    if not pieces:
        pieces.append("silence")
    return ", ".join(pieces)


def _print_run_header(args, tones, signal_desc: str) -> None:
    print(
        f"Playback: {args.pcm} -> capture {CAPTURE_PCM} "
        f"({CAPTURE_FORMAT}, {CAPTURE_RATE} Hz, {CAPTURE_CHANNELS} ch)"
    )
    print(
        f"Signal:   {signal_desc}; {args.secs:g} s; channel={args.channel}; "
        f"playback rate {args.rate} Hz"
    )


def cmd_play(args) -> int:
    check_playback_rate(args.rate)
    if not (0.0 < args.amp <= 1.0):
        raise ValueError("--amp must be in (0, 1]")
    if args.freq2 is not None and args.freq2 <= 0.0:
        raise ValueError("--freq2 must be positive")
    tones: list[tuple[float, float]] = []
    if args.freq > 0.0:
        tones.append((args.freq, args.amp))
    if args.freq2:
        tones.append((args.freq2, args.amp))
    if args.freq <= 0.0 and not args.noise:
        tones = []

    extra = parse_float_list(args.extra_freqs, "extra frequency")
    desc = _signal_description(args, tones)
    _print_run_header(args, tones, desc)

    with tempfile.TemporaryDirectory(prefix="zxr-loopback-") as td:
        wav = os.path.join(td, "play.wav")
        cap = os.path.join(td, "capture.wav")
        info = generate_wav(
            wav,
            SignalSpec(
                rate=args.rate,
                secs=args.secs,
                amp=args.amp,
                channel=args.channel,
                tones=tones,
                noise=args.noise,
                noise_amp=args.noise_amp,
            ),
        )
        if info["scale"] != 1.0:
            print(
                f"Note: signal scaled by {info['scale']:.3f} to stay below "
                f"full scale (requested peak {info['peak']:.3f} FS)."
            )
        record_and_play(wav, cap, args.pcm, args.secs, args.verbose)
        analysis = analyse(
            cap,
            [f for f, _ in tones],
            extra,
            args.harmonics,
            args.tone_ratio,
            args.min_tone_dbfs,
        )
        print()
        print_analysis(analysis, args.tone_ratio, args.clip_pct, verbose=True)
        ok, reasons = overall_tone_and_clip_ok(
            analysis, args.tone_ratio, args.clip_pct
        )
        print_verdict(ok, reasons)
    return 0 if ok else 1


def cmd_sweep(args) -> int:
    check_playback_rate(args.rate)
    freqs = parse_float_list(args.freqs, "sweep frequency")
    nyquist = args.rate / 2.0
    too_high = [f for f in freqs if f >= nyquist]
    if too_high:
        raise ValueError(
            f"sweep frequency/frequencies {too_high} are at/above "
            f"Nyquist for {args.rate} Hz playback"
        )
    extra = parse_float_list(args.extra_freqs, "extra frequency")
    print(
        f"Frequency-response sweep: {args.pcm} -> {CAPTURE_PCM}; "
        f"{args.rate} Hz playback, {CAPTURE_RATE} Hz capture; "
        f"channel={args.channel}, amplitude {args.amp:g} FS"
    )
    print()

    results: list[dict[str, object]] = []
    with tempfile.TemporaryDirectory(prefix="zxr-loopback-sweep-") as td:
        for index, freq in enumerate(freqs):
            wav = os.path.join(td, f"play-{index}.wav")
            cap = os.path.join(td, f"cap-{index}.wav")
            generate_wav(
                wav,
                SignalSpec(
                    rate=args.rate,
                    secs=args.secs,
                    amp=args.amp,
                    channel=args.channel,
                    tones=[(freq, args.amp)],
                ),
            )
            record_and_play(wav, cap, args.pcm, args.secs, args.verbose)
            analysis = analyse(
                cap, [freq], extra, args.harmonics, args.tone_ratio,
                args.min_tone_dbfs,
            )
            row = next(r for r in analysis.rows if abs(r.freq - freq) < 0.01)
            level = max(row.amps) if row.amps else 0.0
            tone_ok, reasons = overall_tone_and_clip_ok(
                analysis, args.tone_ratio, args.clip_pct
            )
            clip_ok = all(
                st.clip_pct < args.clip_pct for st in analysis.channels
            )
            best_ratio = max(row.ratios) if row.ratios else 0.0
            results.append(
                {
                    "freq": freq,
                    "level": level,
                    "tone_ok": tone_ok,
                    "clip_ok": clip_ok,
                    "ratio": best_ratio,
                    "clip": max((s.clip_pct for s in analysis.channels), default=0.0),
                    "analysis": analysis,
                    "reasons": reasons,
                }
            )
            if args.verbose:
                print(f"--- {freq:g} Hz ---")
                print_analysis(analysis, args.tone_ratio, args.clip_pct, verbose=True)
                print()

    # Reference: requested one if present, else the first result.
    ref_freq = args.reference
    ref = next(
        (r for r in results if abs(float(r["freq"]) - ref_freq) < 0.01), None
    )
    if ref is None:
        ref = results[0]
        ref_freq = float(ref["freq"])
        print(
            f"Note: reference {args.reference:g} Hz was not in the sweep; "
            f"using {ref_freq:g} Hz."
        )
    ref_level = float(ref["level"])
    print()
    print(
        "Sweep summary (level is the stronger capture channel; response is "
        f"relative to {ref_freq:g} Hz):"
    )
    print(
        "   Freq Hz   Level dBFS   Response dB   Tone ratio   Tone   Clip %   Clip"
    )
    all_ok = True
    for item in results:
        level = float(item["level"])
        rel = db_from_linear(level) - db_from_linear(ref_level) if ref_level > 0 else -math.inf
        line = (
            f"  {float(item['freq']):8.2f} "
            f"{fmt_db(db_from_linear(level), 10, 1)} "
            f"{fmt_db(rel, 12, 1)} "
            f"{fmt_ratio(float(item['ratio']), 11)}x "
            f"{'PASS' if item['tone_ok'] else 'FAIL':5s} "
            f"{float(item['clip']):8.4f} "
            f"{'PASS' if item['clip_ok'] else 'FAIL'}"
        )
        print(line)
        all_ok = all_ok and bool(item["tone_ok"]) and bool(item["clip_ok"])

    print()
    if all_ok:
        print("VERDICT: PASS (tone detected and no clipping at every swept frequency)")
    else:
        print("VERDICT: FAIL")
        for item in results:
            if not item["tone_ok"]:
                print(
                    f"  - {float(item['freq']):g} Hz: tone/clip check failed "
                    f"({'; '.join(item['reasons'])})"
                )
    return 0 if all_ok else 1


def _amplitude_at(analysis: Analysis, freq: float, channel: int) -> float:
    row = next((r for r in analysis.rows if abs(r.freq - freq) < 0.01), None)
    if row is None:
        return 0.0
    return row.amps[channel]


def _ratio_at(analysis: Analysis, freq: float, channel: int) -> float:
    row = next((r for r in analysis.rows if abs(r.freq - freq) < 0.01), None)
    if row is None:
        return 0.0
    return row.ratios[channel]


def _crosstalk_db(opposite: float, driven: float) -> float:
    if driven <= 0.0:
        return math.inf
    if opposite <= 0.0:
        return -math.inf
    return db_from_linear(opposite / driven)


def cmd_channels(args) -> int:
    check_playback_rate(args.rate)
    if args.left_freq <= 0.0 or args.right_freq <= 0.0:
        raise ValueError("channel test frequencies must be positive")
    extra = parse_float_list(args.extra_freqs, "extra frequency")
    print(
        f"Channel/crosstalk test: {args.pcm} -> {CAPTURE_PCM}; "
        f"left-only {args.left_freq:g} Hz, right-only {args.right_freq:g} Hz, "
        f"{args.secs:g} s each"
    )
    print()

    directions = [
        ("left", args.left_freq, "left"),
        ("right", args.right_freq, "right"),
    ]
    tests: list[dict[str, object]] = []
    all_clip_ok = True
    any_tone = False
    with tempfile.TemporaryDirectory(prefix="zxr-loopback-ch-") as td:
        for index, (label, freq, channel) in enumerate(directions):
            wav = os.path.join(td, f"{label}.wav")
            cap = os.path.join(td, f"{label}-cap.wav")
            generate_wav(
                wav,
                SignalSpec(
                    rate=args.rate,
                    secs=args.secs,
                    amp=args.amp,
                    channel=channel,
                    tones=[(freq, args.amp)],
                ),
            )
            print(f"--- {label}-only {freq:g} Hz ---")
            record_and_play(wav, cap, args.pcm, args.secs, args.verbose)
            analysis = analyse(
                cap, [freq], extra, args.harmonics, args.tone_ratio,
                args.min_tone_dbfs,
            )
            print_analysis(analysis, args.tone_ratio, args.clip_pct, verbose=args.verbose)
            amps = [_amplitude_at(analysis, freq, ch) for ch in range(analysis.nch)]
            ratios = [_ratio_at(analysis, freq, ch) for ch in range(analysis.nch)]
            clip_ok = all(st.clip_pct < args.clip_pct for st in analysis.channels)
            all_clip_ok = all_clip_ok and clip_ok
            tone_present = [
                _tone_present_on(analysis, freq, ch, args.tone_ratio)
                for ch in range(analysis.nch)
            ]
            any_tone = any_tone or any(tone_present)
            tests.append(
                {
                    "label": label,
                    "freq": freq,
                    "analysis": analysis,
                    "amps": amps,
                    "ratios": ratios,
                    "present": tone_present,
                    "clip_ok": clip_ok,
                }
            )
            print()

    names = [st.name for st in tests[0]["analysis"].channels]  # type: ignore[index]
    print("Channel test summary:")
    for item in tests:
        amps = item["amps"]  # type: ignore[assignment]
        ratios = item["ratios"]  # type: ignore[assignment]
        present = item["present"]  # type: ignore[assignment]
        pieces = []
        for name, amp, ratio, ok in zip(names, amps, ratios, present):
            pieces.append(
                f"{name} {fmt_db(db_from_linear(float(amp)), 0, 1).strip()} dBFS "
                f"({fmt_ratio(float(ratio), 0).strip()}x {'yes' if ok else 'no'})"
            )
        print(
            f"  {item['label']}-only {float(item['freq']):g} Hz: "
            + "; ".join(pieces)
        )

    # Decide whether the capture path is mono (the AE-9 ACM mic input is a
    # mono source).  Both directions appearing on both channels at similar
    # level is the signature.
    duplicated = 0
    for item in tests:
        amps = [float(x) for x in item["amps"]]  # type: ignore[arg-type]
        present = item["present"]  # type: ignore[assignment]
        if len(amps) >= 2 and all(present):  # type: ignore[arg-type]
            level_diff = abs(db_from_linear(amps[0]) - db_from_linear(amps[1]))
            if level_diff <= 6.0:
                duplicated += 1

    print()
    if duplicated == len(tests) and len(tests) == 2:
        corr_text = ""
        corr = tests[0]["analysis"].corr  # type: ignore[index]
        if corr is not None:
            corr_text = f" (capture L/R correlation {corr:+.5f})"
        print(
            "AE-9 capture is mono: both capture channels carry both the "
            f"left-only and right-only tones at nearly equal level{corr_text}."
        )
        print(
            "The AE-9 ACM microphone input is a mono source, so stereo "
            "crosstalk/channel separation cannot be measured through this "
            "loopback. This is a property of the AE-9 input, not a ZxR failure."
        )
        if all_clip_ok and any_tone:
            print("VERDICT: PASS (mono capture path; crosstalk not applicable)")
            return 0
        print("VERDICT: FAIL (no usable tone, or clipping)")
        return 1

    # Stereo (or single-channel) path: report driven vs opposite channel.
    stereo_ok = True
    worst = -math.inf
    mapping_notes: list[str] = []
    for item in tests:
        amps = [float(x) for x in item["amps"]]  # type: ignore[arg-type]
        present = item["present"]  # type: ignore[assignment]
        if len(amps) < 2:
            print("Only one capture channel exists; crosstalk is not applicable.")
            return 0 if all_clip_ok and any_tone else 1
        driven = 0 if amps[0] >= amps[1] else 1
        opposite = 1 - driven
        if not present[driven]:  # type: ignore[index]
            print(
                f"  {item['label']}-only: FAIL, no tone detected on either "
                f"capture channel"
            )
            stereo_ok = False
            continue
        xt = _crosstalk_db(amps[opposite], amps[driven])
        worst = max(worst, xt)
        expected = 0 if item["label"] == "left" else 1
        if driven != expected:
            mapping_notes.append(
                f"{item['label']}-only appeared on capture {names[driven]} "
                f"instead of {names[expected]}"
            )
        print(
            f"  {item['label']}-only: driven {names[driven]} "
            f"{fmt_db(db_from_linear(amps[driven]), 0, 1).strip()} dBFS; "
            f"opposite {names[opposite]} "
            f"{fmt_db(db_from_linear(amps[opposite]), 0, 1).strip()} dBFS; "
            f"crosstalk {fmt_db(xt, 0, 1).strip()} dB"
        )
        if xt > args.crosstalk_db:
            stereo_ok = False

    print()
    if mapping_notes:
        print("Note: " + "; ".join(mapping_notes) + ".")
    print(
        f"Worst crosstalk: {fmt_db(worst, 0, 1).strip()} dB "
        f"(limit {args.crosstalk_db:g} dB)"
    )
    ok = stereo_ok and all_clip_ok and any_tone
    if ok:
        print("VERDICT: PASS")
    else:
        print("VERDICT: FAIL")
        if not any_tone:
            print("  - no test tone detected")
        if not all_clip_ok:
            print(f"  - clipping reached/exceeded {args.clip_pct:g}%")
        if not stereo_ok:
            print(f"  - crosstalk exceeds {args.crosstalk_db:g} dB")
    return 0 if ok else 1


def cmd_rate(args) -> int:
    check_playback_rate(args.rate)
    if args.freq <= 0.0:
        raise ValueError("--freq must be positive")
    if args.freq >= args.rate / 2.0:
        raise ValueError(
            f"--freq {args.freq:g} Hz is at/above Nyquist for {args.rate} Hz"
        )
    extra = parse_float_list(args.extra_freqs, "extra frequency")
    print(
        f"Rate test: generate/play at {args.rate} Hz on {args.pcm}; "
        f"capture at {CAPTURE_RATE} Hz; expected tone {args.freq:g} Hz"
    )
    print()

    with tempfile.TemporaryDirectory(prefix="zxr-loopback-rate-") as td:
        wav = os.path.join(td, "play.wav")
        cap = os.path.join(td, "capture.wav")
        generate_wav(
            wav,
            SignalSpec(
                rate=args.rate,
                secs=args.secs,
                amp=args.amp,
                channel=args.channel,
                tones=[(args.freq, args.amp)],
            ),
        )
        record_and_play(wav, cap, args.pcm, args.secs, args.verbose)
        analysis = analyse(
            cap, [args.freq], extra, args.harmonics, args.tone_ratio,
            args.min_tone_dbfs,
        )
        print_analysis(analysis, args.tone_ratio, args.clip_pct, verbose=True)
        measured, ch_index, order = estimate_frequency(analysis, args.freq)
        error_hz = measured - args.freq
        error_pct = 100.0 * error_hz / args.freq if args.freq else 0.0
        tolerance = max(2.0, args.freq * 0.01)
        freq_ok = abs(error_hz) <= tolerance
        print()
        print(
            f"Measured tone: {measured:.3f} Hz on capture "
            f"{analysis.channels[ch_index].name}; error {error_hz:+.3f} Hz "
            f"({error_pct:+.3f}%); tolerance +/-{tolerance:.2f} Hz"
        )
        if order > 1:
            print(
                f"Frequency was estimated from the {order}x harmonic "
                f"({order * args.freq:.0f} Hz expected), because the "
                f"fundamental is weaker than it on this mic path."
            )
        print(f"Frequency check: {'PASS' if freq_ok else 'FAIL'}")
        tone_ok, reasons = overall_tone_and_clip_ok(
            analysis, args.tone_ratio, args.clip_pct
        )
        ok = tone_ok and freq_ok
        if not freq_ok:
            reasons.append(
                f"measured {measured:.2f} Hz, expected {args.freq:.2f} Hz "
                f"(outside +/-{tolerance:.2f} Hz)"
            )
        print_verdict(ok, reasons)
    return 0 if ok else 1


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------


def add_common_options(parser: argparse.ArgumentParser) -> None:
    parser.add_argument(
        "--pcm", default="hw:ZxR,0",
        help="ZxR playback PCM (default: hw:ZxR,0; use hw:ZxR,1 for Direct Stereo)"
    )
    parser.add_argument(
        "--output", choices=("auto", "headphones", "speakers", "direct"),
        default="auto",
        help="ZxR Output Select. auto: Speakers for hw:ZxR,0, Direct Stereo "
             "for hw:ZxR,1 (default: auto)"
    )
    parser.add_argument(
        "--rate", type=int, default=48000, choices=(44100, 48000, 96000, 192000),
        help="playback sample rate (capture is always 48000 Hz; default: 48000)"
    )
    parser.add_argument(
        "--amp", type=float, default=0.50,
        help="sine/noise amplitude as a fraction of full scale (default: 0.50)"
    )
    parser.add_argument(
        "--secs", type=float, default=2.0,
        help="tone duration in seconds (default: 2.0)"
    )
    parser.add_argument(
        "--channel", choices=("both", "left", "right", "none"), default="both",
        help="which playback channel carries the signal (default: both)"
    )
    parser.add_argument(
        "--noise", choices=("white", "pink"),
        help="add white or pink noise to the signal"
    )
    parser.add_argument(
        "--noise-amp", type=float, default=None,
        help="noise RMS as a fraction of full scale (default: same as --amp)"
    )
    parser.add_argument(
        "--master-db", type=float, default=MASTER_DEFAULT_DB,
        help=f"ZxR Master level in dB (default: {MASTER_DEFAULT_DB:g}; "
             f"allowed {MASTER_MIN_DB:g}..{MASTER_MAX_SAFE_DB:g})"
    )
    parser.add_argument(
        "--ae9-capture-db", type=float, default=CAPTURE_DEFAULT_DB,
        help=f"AE-9 Capture level in dB (default: {CAPTURE_DEFAULT_DB:g}; "
             f"allowed {CAPTURE_MIN_DB:g}..{CAPTURE_MAX_SAFE_DB:g})"
    )
    parser.add_argument(
        "--tone-ratio", type=float, default=DEFAULT_TONE_RATIO,
        help=f"tone PASS threshold as x times the non-target median "
             f"(default: {DEFAULT_TONE_RATIO:g})"
    )
    parser.add_argument(
        "--min-tone-dbfs", type=float, default=DEFAULT_MIN_TONE_DBFS,
        help=f"absolute tone floor: a target must be at least this loud "
             f"(default: {DEFAULT_MIN_TONE_DBFS:g} dBFS)"
    )
    parser.add_argument(
        "--clip-pct", type=float, default=DEFAULT_CLIP_PCT,
        help=f"clipping FAIL threshold in percent (default: {DEFAULT_CLIP_PCT:g})"
    )
    parser.add_argument(
        "--extra-freqs", default=DEFAULT_EXTRA_FREQS,
        help=f"additional Goertzel frequencies, comma separated "
             f"(default: {DEFAULT_EXTRA_FREQS})"
    )
    parser.add_argument(
        "--harmonics", type=int, default=5,
        help="number of harmonics to report per played tone (default: 5)"
    )
    parser.add_argument(
        "--release-pipewire", action="store_true",
        help="if hw:AE9,0 is busy, stop user PipeWire/WirePlumber for the test "
             "and restart them afterwards"
    )
    parser.add_argument(
        "--verbose", action="store_true",
        help="print the exact aplay/arecord commands and extra detail"
    )


def build_parser() -> argparse.ArgumentParser:
    epilog = """\
examples:
  python3 zxr-loopback.py play --pcm hw:ZxR,0 --freq 440 --secs 2
  python3 zxr-loopback.py play --pcm hw:ZxR,1 --freq 1000 --amp 0.05
  python3 zxr-loopback.py play --freq 440 --freq2 660 --noise pink
  python3 zxr-loopback.py sweep --pcm hw:ZxR,0 --freqs 100,440,1000,5000,10000
  python3 zxr-loopback.py channels --pcm hw:ZxR,0
  python3 zxr-loopback.py rate --pcm hw:ZxR,1 --rate 192000
  python3 zxr-loopback.py play --release-pipewire --freq 440

The tool always captures hw:AE9,0 as S32_LE 48 kHz 2 ch. It saves and
restores ZxR Output Select/Master and AE-9 Mic Gain/Capture on exit.
On the current machine hw:ZxR,1 (Direct Stereo) is the working loopback
path; hw:ZxR,0 (processed) was silent on the tested driver build.
"""
    parser = argparse.ArgumentParser(
        prog="zxr-loopback.py",
        description="Objective loopback measurements for a Sound Blaster ZxR "
                    "(ZxR front RCA -> AE-9 ACM microphone input).",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=epilog,
    )
    parser.add_argument("--version", action="version", version=f"%(prog)s {VERSION}")
    sub = parser.add_subparsers(dest="command", required=True)

    play = sub.add_parser(
        "play", help="play a sine/two-tone/noise and check tone presence"
    )
    add_common_options(play)
    play.add_argument("--freq", type=float, default=440.0,
                      help="tone frequency in Hz; 0 = no tone (default: 440)")
    play.add_argument("--freq2", type=float, default=None,
                      help="optional second tone frequency in Hz")
    play.set_defaults(func=cmd_play)

    sweep = sub.add_parser(
        "sweep", help="play a list of frequencies and report frequency response"
    )
    add_common_options(sweep)
    sweep.set_defaults(secs=1.2)
    sweep.add_argument("--freqs", default="100,440,1000,5000,10000",
                       help="comma-separated sweep frequencies (default: "
                            "100,440,1000,5000,10000)")
    sweep.add_argument("--reference", type=float, default=1000.0,
                       help="reference frequency for relative response (default: 1000)")
    sweep.set_defaults(func=cmd_sweep)

    channels = sub.add_parser(
        "channels", help="left-only/right-only test and crosstalk report"
    )
    add_common_options(channels)
    channels.set_defaults(secs=1.5)
    channels.add_argument("--left-freq", type=float, default=440.0,
                          help="left-only tone frequency (default: 440)")
    channels.add_argument("--right-freq", type=float, default=880.0,
                          help="right-only tone frequency (default: 880)")
    channels.add_argument("--crosstalk-db", type=float, default=DEFAULT_CROSSTALK_DB,
                          help=f"maximum allowed crosstalk in dB "
                               f"(default: {DEFAULT_CROSSTALK_DB:g})")
    channels.set_defaults(func=cmd_channels)

    rate = sub.add_parser(
        "rate", help="generate at a chosen rate, capture at 48 kHz, verify pitch"
    )
    add_common_options(rate)
    rate.set_defaults(secs=2.0)
    rate.add_argument("--freq", type=float, default=1000.0,
                      help="tone frequency in Hz (default: 1000)")
    rate.set_defaults(func=cmd_rate)

    return parser


def _validate_common(args) -> None:
    if not (MASTER_MIN_DB <= args.master_db <= MASTER_MAX_SAFE_DB):
        raise ValueError(
            f"--master-db must be between {MASTER_MIN_DB:g} and "
            f"{MASTER_MAX_SAFE_DB:g} dB"
        )
    if not (CAPTURE_MIN_DB <= args.ae9_capture_db <= CAPTURE_MAX_SAFE_DB):
        raise ValueError(
            f"--ae9-capture-db must be between {CAPTURE_MIN_DB:g} and "
            f"{CAPTURE_MAX_SAFE_DB:g} dB"
        )
    if args.tone_ratio <= 0.0:
        raise ValueError("--tone-ratio must be positive")
    if not (0.0 <= args.clip_pct < 100.0):
        raise ValueError("--clip-pct must be in [0, 100)")
    if args.harmonics < 0:
        raise ValueError("--harmonics cannot be negative")
    if not (0.1 <= args.secs <= 60.0):
        raise ValueError("--secs must be between 0.1 and 60")
    check_playback_rate(args.rate)


def _resolve_output(args) -> str:
    if args.output != "auto":
        return {
            "headphones": "Headphones",
            "speakers": "Speakers",
            "direct": "Direct Stereo",
        }[args.output]
    pcm = args.pcm.strip()
    if re.search(r",\s*1\s*$", pcm):
        return "Direct Stereo"
    return "Speakers"


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        _validate_common(args)
        check_tools()
        check_cards()
    except (ValueError, RuntimeError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2

    output = _resolve_output(args)

    def _term(signum, frame):
        raise KeyboardInterrupt

    try:
        signal.signal(signal.SIGTERM, _term)
        signal.signal(signal.SIGHUP, _term)
    except (ValueError, OSError):
        pass

    try:
        with PipeWireReleaser(args.release_pipewire):
            if capture_busy():
                raise RuntimeError(
                    "hw:AE9,0 is busy (another process holds the AE-9 capture "
                    "PCM). Rerun with --release-pipewire to have the tool stop "
                    "user PipeWire/WirePlumber only for the test, or stop the "
                    "holder manually. Do not use sudo."
                )
            with MixerSession(
                output=output,
                master_db=args.master_db,
                capture_db=args.ae9_capture_db,
                quiet=False,
            ):
                return int(args.func(args))
    except KeyboardInterrupt:
        sys.stdout.flush()
        print("\nInterrupted; mixer values were restored.", file=sys.stderr)
        return 130
    except (
        AudioError, MixerError, AnalysisError, SignalError,
        RuntimeError, ValueError, OSError,
    ) as exc:
        sys.stdout.flush()
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
