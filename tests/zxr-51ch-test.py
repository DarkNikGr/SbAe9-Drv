#!/usr/bin/env python3
"""
zxr-51ch-test.py - rigorous 5.1 channel-mapping verifier for the Sound Blaster ZxR.

This tool tests the analog 5.1 outputs of the ZxR with an objective
self-loop measurement.  It never guesses: every mapping claim is backed by
a Goertzel amplitude measured on the DBpro RCA line input.

Available hardware paths
------------------------
  playback : hw:ZxR,0     ZxR processed PCM 0
             Output Select = Speakers, Speaker Config = 5.1 (or swept)
  capture  : hw:ZxR,6     ZxR DBpro RCA line-in, S32_LE, 48 kHz, 2 ch
  alternate: hw:AE9,3     AE-9 rear RCA input (use --pcm-capture hw:AE9,3)

The verified self-loop is:

      ZxR front RCA output (L/R)  ->  ZxR/DBpro RCA line-in (PCM 6)

For the rear and Center/Sub tests the user must move the source end of
that same cable to the corresponding ZxR jack:

      ZxR Rear 3.5 mm jack      ->  DBpro RCA line-in
      ZxR Center/Sub 3.5 mm jack ->  DBpro RCA line-in

Expected capture mapping (as measured on this hardware and documented in
the ZxR 5.1 notes):

      front RCA  : FL 440 Hz -> capture L, FR 550 Hz -> capture R
      rear jack  : RL 770 Hz -> capture L, RR 880 Hz -> capture R
      C/Sub jack : FC 660 Hz -> capture L, LFE 60 Hz -> capture R

Generated test files
--------------------
Six isolated 6-channel WAVs (one tone in exactly one channel) plus one
full 6-channel WAV.  All are 48 kHz, S32_LE, channel order
FL FR FC LFE RL RR:

      FL  440 Hz
      FR  550 Hz
      FC  660 Hz
      LFE  60 Hz
      RL  770 Hz
      RR  880 Hz

Safety / non-goals
------------------
  * Never uses sudo.
  * Only ZxR Output Select, Speaker Config and Master are changed; their
    original values are saved and restored on success, failure and Ctrl-C.
  * PipeWire/WirePlumber are stopped only if a required PCM is busy, only
    through the user's own systemctl --user services, and are restarted on
    exit.  Use --release-pipewire to allow that without a prompt.
  * No driver source, checkout or other repository is modified.
  * The script does not itself move any cable; it prints exact instructions
    and waits for the user before the rear and C/Sub measurements.

Typical use
-----------
  python3 zxr-51ch-test.py status
  python3 zxr-51ch-test.py generate
  python3 zxr-51ch-test.py front --release-pipewire
  python3 zxr-51ch-test.py rear  --release-pipewire
  python3 zxr-51ch-test.py csub  --release-pipewire
  python3 zxr-51ch-test.py all   --release-pipewire
  python3 zxr-51ch-test.py configs --release-pipewire
  python3 zxr-51ch-test.py stream  --release-pipewire

Run `python3 zxr-51ch-test.py --help` for all options.
"""

from __future__ import annotations

import argparse
import array
import dataclasses
import math
import os
import re
import shlex
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import wave

VERSION = "1.0"

# ---------------------------------------------------------------------------
# Fixed test configuration
# ---------------------------------------------------------------------------

RATE = 48000
CAPTURE_CHANNELS = 2
CAPTURE_FORMAT = "S32_LE"
CHMAP = "FL,FR,FC,LFE,RL,RR"
CHANNEL_NAMES = ("FL", "FR", "FC", "LFE", "RL", "RR")

# (channel index, speaker name, frequency)
TONES = (
    (0, "FL", 440.0),
    (1, "FR", 550.0),
    (2, "FC", 660.0),
    (3, "LFE", 60.0),
    (4, "RL", 770.0),
    (5, "RR", 880.0),
)
TONE_BY_CH = {ch: (name, freq) for ch, name, freq in TONES}
TEST_FREQS = tuple(sorted({freq for _, _, freq in TONES}))

SPEAKER_CONFIGS = ("2.0", "2.1", "4.0", "4.1", "5.1")

DEFAULT_PLAYBACK = "hw:ZxR,0"
DEFAULT_CAPTURE = "hw:ZxR,6"
ZXR_CARD = "ZxR"

DEFAULT_DURATION = 2.0
DEFAULT_AMP = 0.25
DEFAULT_MASTER_DB = -20.0
DEFAULT_CROSSTALK_DB = -30.0
DEFAULT_MIN_SIGNAL_DBFS = -70.0
DEFAULT_WRONG_TONE_DB = -20.0

RECORD_LEAD_S = 0.40
RECORD_TAIL_S = 0.60

# Mixer controls we are allowed to change.
CTRL_OUTPUT = ("Output Select", "enum")
CTRL_SPEAKER = ("Speaker Config", "enum")
CTRL_MASTER = ("Master", "int")


# ---------------------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------------------


def db_from_linear(value: float) -> float:
    if value <= 0.0:
        return -math.inf
    return 20.0 * math.log10(value)


def fmt_db(value: float, width: int = 9, places: int = 1) -> str:
    if not math.isfinite(value):
        return f"{'-inf':>{width}}"
    return f"{value:{width}.{places}f}"


def linear_from_db(db: float) -> float:
    return 10.0 ** (db / 20.0)


def tool_env() -> dict[str, str]:
    env = os.environ.copy()
    env["LC_ALL"] = "C"
    env["LANG"] = "C"
    return env


def run(cmd: list[str], *, check: bool = True, timeout: float | None = None,
        input_text: str | None = None) -> subprocess.CompletedProcess:
    proc = subprocess.run(
        cmd,
        text=True,
        stdin=subprocess.DEVNULL if input_text is None else None,
        input=input_text,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        env=tool_env(),
        timeout=timeout,
    )
    if check and proc.returncode != 0:
        detail = (proc.stderr or proc.stdout).strip()
        raise RuntimeError(
            f"{shlex.join(cmd)} failed (exit {proc.returncode}): "
            f"{detail or '<no output>'}"
        )
    return proc


def check_tools() -> None:
    missing = [n for n in ("aplay", "arecord", "amixer")
               if shutil.which(n) is None]
    if missing:
        raise RuntimeError(
            "missing required command(s): " + ", ".join(missing)
            + " (install alsa-utils)"
        )


def card_map() -> dict[str, int]:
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


def card_index(name: str = ZXR_CARD) -> int:
    cards = card_map()
    if name not in cards:
        found = ", ".join(f"{k}={v}" for k, v in sorted(cards.items())) or "none"
        raise RuntimeError(
            f"ALSA card {name!r} not found. Cards: {found}. "
            "Check `cat /proc/asound/cards`."
        )
    return cards[name]


def pcm_devices(card_name: str = ZXR_CARD) -> list[tuple[str, int, str, str]]:
    """Return (card, device, direction, id/name) from /proc/asound/pcm."""
    idx = card_index(card_name)
    out: list[tuple[str, int, str, str]] = []
    try:
        with open("/proc/asound/pcm", "r", encoding="utf-8") as fh:
            for line in fh:
                m = re.match(r"^(\d+)-(\d+):\s*(.*)$", line)
                if not m or int(m.group(1)) != idx:
                    continue
                dev = int(m.group(2))
                fields = [x.strip() for x in m.group(3).split(":")]
                # First two fields are normally the PCM id and name.
                name = fields[0] if fields else f"device {dev}"
                caps = re.findall(r"\b(playback|capture)\s+(\d+)\b", m.group(3))
                for direction, count in caps:
                    if int(count):
                        out.append((m.group(1), dev, direction, name))
    except OSError:
        pass
    return out


def require_pcm(pcm: str, direction: str) -> None:
    """Validate a hw:CARD,DEV string against /proc/asound/pcm."""
    m = re.match(r"^hw:([^,]+),(\d+)$", pcm)
    if not m:
        raise RuntimeError(
            f"unsupported PCM name {pcm!r}; expected hw:CARD,DEV, "
            "for example hw:ZxR,0 or hw:ZxR,6"
        )
    card, dev = m.group(1), int(m.group(2))
    matches = [d for d in pcm_devices(card) if d[1] == dev and d[2] == direction]
    if not matches:
        raise RuntimeError(
            f"{pcm} has no {direction} PCM. Available: "
            + (", ".join(f"{c},{d} {dr} {n}" for c, d, dr, n in pcm_devices(card))
               or "none")
        )


def pcm_state(card_name: str, dev: int, direction: str) -> str | None:
    idx = card_index(card_name)
    path = f"/proc/asound/card{idx}/pcm{dev}{direction[0]}/sub0/status"
    try:
        with open(path, "r", encoding="utf-8") as fh:
            text = fh.read()
    except OSError:
        return None
    m = re.search(r"^state:\s*(\w+)", text, re.M)
    return m.group(1) if m else None


def pcm_busy(card_name: str, dev: int, direction: str) -> bool:
    state = pcm_state(card_name, dev, direction)
    return state is not None and state.lower() != "closed"


def busy_pcms(playback: str, capture: str) -> list[str]:
    busy: list[str] = []
    for pcm, direction, what in ((playback, "playback", "playback"),
                                (capture, "capture", "capture")):
        m = re.match(r"^hw:([^,]+),(\d+)$", pcm)
        if not m:
            continue
        card, dev = m.group(1), int(m.group(2))
        if pcm_busy(card, dev, direction):
            state = pcm_state(card, dev, direction)
            busy.append(f"{pcm} ({what}, state={state})")
    return busy


def fuser_hint(pcm: str, direction: str) -> str:
    m = re.match(r"^hw:([^,]+),(\d+)$", pcm)
    if not m:
        return ""
    try:
        idx = card_index(m.group(1))
    except RuntimeError:
        return ""
    node = f"/dev/snd/pcmC{idx}D{m.group(2)}{direction[0]}"
    try:
        proc = subprocess.run(
            ["fuser", "-v", node], text=True,
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=tool_env(),
        )
    except OSError:
        return f"  node: {node} (fuser not available)"
    return f"  node: {node}\n{proc.stdout.strip()}"


# ---------------------------------------------------------------------------
# WAV generation (stdlib only, WAVE_FORMAT_EXTENSIBLE for 6 channels)
# ---------------------------------------------------------------------------

PCM_GUID = bytes.fromhex("0100000000001000800000aa00389b71")


def write_wav_s32(path: str, rate: int, frames: list[list[float]]) -> dict:
    """Write interleaved float frames as 32-bit PCM, normalised to <= 0.95.

    frames[frame][channel], channel order is exactly as supplied.
    """
    if not frames:
        raise ValueError("no frames to write")
    nch = len(frames[0])
    if nch < 1 or any(len(f) != nch for f in frames):
        raise ValueError("ragged frame list")
    n = len(frames)

    peak = 0.0
    for frame in frames:
        for value in frame:
            a = abs(value)
            if a > peak:
                peak = a
    scale = 1.0
    if peak > 0.95:
        scale = 0.95 / peak

    fade = min(int(rate * 0.010), n // 2)
    pcm = array.array("i")
    append = pcm.append
    full = 2147483647.0
    for i, frame in enumerate(frames):
        g = 1.0
        if fade > 1:
            if i < fade:
                g = 0.5 - 0.5 * math.cos(math.pi * i / fade)
            elif i >= n - fade:
                g = 0.5 - 0.5 * math.cos(math.pi * (n - 1 - i) / fade)
        for value in frame:
            v = value * scale * g
            if v > 1.0:
                v = 1.0
            elif v < -1.0:
                v = -1.0
            append(int(round(v * full)))
    if pcm.itemsize != 4:
        raise RuntimeError("this Python's array('i') is not 32-bit")
    if sys.byteorder != "little":
        pcm.byteswap()
    payload = pcm.tobytes()

    bits = 32
    block_align = nch * bits // 8
    byte_rate = rate * block_align
    # WAVE_FORMAT_EXTENSIBLE: cbSize=22, valid bits, channel mask, PCM GUID.
    fmt = struct.pack(
        "<HHIIHHH", 0xFFFE, nch, rate, byte_rate, block_align, bits, 22
    ) + struct.pack("<HI", bits, 0x3F) + PCM_GUID
    assert len(fmt) == 40

    with open(path, "wb") as out:
        out.write(b"RIFF")
        out.write(struct.pack("<I", 4 + 8 + len(fmt) + 8 + len(payload)))
        out.write(b"WAVE")
        out.write(b"fmt ")
        out.write(struct.pack("<I", len(fmt)))
        out.write(fmt)
        out.write(b"data")
        out.write(struct.pack("<I", len(payload)))
        out.write(payload)

    return {"frames": n, "channels": nch, "peak": peak, "scale": scale,
            "bytes": os.path.getsize(path)}


def generate_test_files(outdir: str, duration: float, amp: float) -> dict[str, str]:
    """Generate the six isolated files and the full 6-channel file."""
    os.makedirs(outdir, exist_ok=True)
    n = int(round(RATE * duration))
    files: dict[str, str] = {}

    def make(name: str, tones: list[tuple[int, float]]) -> None:
        frames: list[list[float]] = []
        phases = [2.0 * math.pi * freq / RATE for _, freq in tones]
        for i in range(n):
            frame = [0.0] * 6
            for (ch, _freq), step in zip(tones, phases):
                frame[ch] = amp * math.sin(step * i)
            frames.append(frame)
        path = os.path.join(outdir, name)
        info = write_wav_s32(path, RATE, frames)
        files[name] = path
        print(
            f"  {name:30s} {info['frames'] / RATE:5.2f} s  "
            f"{info['channels']} ch S32  peak {info['peak']:.2f}"
            + (f"  scaled {info['scale']:.2f}" if info["scale"] != 1.0 else "")
        )

    print(f"Generating 48 kHz S32_LE 6-channel WAVs in {outdir}:")
    for ch, speaker, freq in TONES:
        make(f"zxr-51-{speaker.lower()}-{int(freq)}.wav",
             [(ch, freq)])
    make("zxr-51-full-6ch.wav", [(ch, freq) for ch, _, freq in TONES])
    return files


FILE_SPECS = {
    "fl": ("zxr-51-fl-440.wav", 0, 440.0),
    "fr": ("zxr-51-fr-550.wav", 1, 550.0),
    "fc": ("zxr-51-fc-660.wav", 2, 660.0),
    "lfe": ("zxr-51-lfe-60.wav", 3, 60.0),
    "rl": ("zxr-51-rl-770.wav", 4, 770.0),
    "rr": ("zxr-51-rr-880.wav", 5, 880.0),
    "full": ("zxr-51-full-6ch.wav", None, None),
}


def resolve_files(outdir: str) -> dict[str, str]:
    files = {key: os.path.join(outdir, spec[0])
             for key, spec in FILE_SPECS.items()}
    missing = [p for p in files.values() if not os.path.isfile(p)]
    if missing:
        raise RuntimeError(
            "test WAVs are missing; run `generate` first:\n  "
            + "\n  ".join(missing)
        )
    return files


# ---------------------------------------------------------------------------
# Mixer save / set / restore
# ---------------------------------------------------------------------------


@dataclasses.dataclass
class ControlState:
    card: str
    name: str
    kind: str
    value: object
    raw: str = ""
    master_min: int = 0
    master_max: int = 90
    master_min_db: float = -90.0
    master_step_db: float = 1.0


_VALUE_RE = re.compile(
    r"^\s*(?:Front Left|Front Right|Front Center|Rear Left|Rear Right|"
    r"Side Left|Side Right|Center|LFE|Mono):\s+"
    r"(?:Playback|Capture)\s+(\d+)\b(.*)$"
)


def amixer(card: str, *args: str, check: bool = True) -> subprocess.CompletedProcess:
    return run(["amixer", "-c", card, *args], check=check)


def read_control(card: str, name: str, kind: str) -> ControlState:
    out = amixer(card, "sget", name).stdout
    if kind == "enum":
        m = re.search(r"Item0:\s*'([^']*)'", out)
        if not m:
            raise RuntimeError(f"cannot parse enum {card}/{name}:\n{out}")
        return ControlState(card, name, kind, m.group(1), out)

    values: list[int] = []
    for line in out.splitlines():
        m = _VALUE_RE.match(line)
        if m:
            values.append(int(m.group(1)))
    if not values:
        raise RuntimeError(f"cannot parse integer {card}/{name}:\n{out}")

    state = ControlState(card, name, kind, values, out)
    if name == "Master":
        lim = re.search(r"Limits:\s+Playback\s+(\d+)\s*-\s*(\d+)", out)
        if lim:
            state.master_min = int(lim.group(1))
            state.master_max = int(lim.group(2))
        dbmin = re.search(r"dBscale-min=(-?\d+(?:\.\d+)?)dB", out)
        dbstep = re.search(r"step=(\d+(?:\.\d+)?)dB", out)
        if dbmin:
            state.master_min_db = float(dbmin.group(1))
        if dbstep:
            state.master_step_db = float(dbstep.group(1))
    return state


def write_control(state: ControlState, value=None) -> None:
    if state.kind == "enum":
        text = str(state.value if value is None else value)
    else:
        vals = list(state.value if value is None else value)
        text = ",".join(str(int(v)) for v in vals)
    amixer(state.card, "sset", state.name, text)


def control_value(state: ControlState):
    return read_control(state.card, state.name, state.kind).value


class MixerSession:
    """Save, set and restore only Output Select, Speaker Config, Master."""

    def __init__(self, output: str, speaker: str, master_db: float,
                 quiet: bool = False) -> None:
        self.output = output
        self.speaker = speaker
        self.master_db = master_db
        self.quiet = quiet
        self.saved: list[ControlState] = []
        self._by_name: dict[str, ControlState] = {}
        self._restored = False

    def __enter__(self) -> "MixerSession":
        for name, kind in (CTRL_OUTPUT, CTRL_SPEAKER, CTRL_MASTER):
            state = read_control(ZXR_CARD, name, kind)
            self.saved.append(state)
            self._by_name[name] = state

        try:
            self.set("Output Select", self.output)
            self.set("Speaker Config", self.speaker)
            self.set_master_db(self.master_db)
        except BaseException:
            self.restore()
            raise

        if not self.quiet:
            print("Mixer (only these three controls are changed):")
            for old in self.saved:
                new = read_control(old.card, old.name, old.kind)
                print(
                    f"  ZxR {old.name:14s} {self._describe(old):>18s}"
                    f"  ->  {self._describe(new)}"
                )
            print()
        return self

    @staticmethod
    def _describe(state: ControlState) -> str:
        if state.kind == "enum":
            return str(state.value)
        vals = ",".join(str(v) for v in state.value)
        if state.name == "Master":
            return f"{vals} ({state.value[0] - 90:+d} dB)"
        return vals

    def set(self, name: str, value) -> None:
        state = self._by_name[name]
        write_control(state, value)
        got = control_value(state)
        if got != value:
            raise RuntimeError(
                f"failed to set ZxR/{name} to {value!r}; read back {got!r}"
            )

    def set_speaker(self, value: str) -> None:
        self.set("Speaker Config", value)

    def set_master_db(self, db: float) -> None:
        state = self._by_name["Master"]
        idx = int(round(
            state.master_min + (db - state.master_min_db) / state.master_step_db
        ))
        idx = max(state.master_min, min(state.master_max, idx))
        current = control_value(state)
        self.set("Master", [idx] * len(current))

    def __exit__(self, exc_type, exc, tb) -> bool:
        self.restore()
        return False

    def reapply(self) -> None:
        """Restore the saved values again after PipeWire/WirePlumber restart."""
        if not self.saved:
            return
        self._restored = False
        self.restore()
        print("Mixer re-applied after PipeWire/WirePlumber restart.")

    def restore(self) -> None:
        if self._restored:
            return
        self._restored = True
        failures: list[str] = []
        for old in reversed(self.saved):
            try:
                write_control(old)
                got = control_value(old)
                if got != old.value:
                    write_control(old)
                    got = control_value(old)
                if got != old.value:
                    failures.append(
                        f"ZxR/{old.name}: wanted {old.value!r}, got {got!r}"
                    )
            except Exception as exc:  # try every control even if one fails
                failures.append(f"ZxR/{old.name}: {exc}")
        if not self.quiet:
            if failures:
                print("WARNING: mixer restore could not be verified:",
                      file=sys.stderr)
                for item in failures:
                    print("  " + item, file=sys.stderr)
            else:
                summary = ", ".join(
                    f"{s.name}={self._describe(s)}" for s in self.saved
                )
                print(f"Mixer restored: {summary}")


# ---------------------------------------------------------------------------
# PipeWire / WirePlumber release (user services only, never sudo)
# ---------------------------------------------------------------------------


class PipeWireReleaser:
    STOP_ORDER = (
        "pipewire.socket",
        "pipewire-pulse.socket",
        "wireplumber.service",
        "pipewire-pulse.service",
        "pipewire.service",
    )
    START_ORDER = (
        "pipewire.service",
        "pipewire-pulse.service",
        "wireplumber.service",
        "pipewire.socket",
        "pipewire-pulse.socket",
    )

    def __init__(self, playback: str, capture: str, enabled: bool,
                 assume_yes: bool) -> None:
        self.playback = playback
        self.capture = capture
        self.enabled = enabled
        self.assume_yes = assume_yes
        self.stopped: list[str] = []
        self.did_restart = False

    @staticmethod
    def _systemctl(*args: str) -> bool:
        if shutil.which("systemctl") is None:
            return False
        proc = subprocess.run(
            ["systemctl", "--user", *args],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            env=tool_env(),
        )
        return proc.returncode == 0

    def _busy(self) -> list[str]:
        return busy_pcms(self.playback, self.capture)

    def __enter__(self) -> "PipeWireReleaser":
        busy = self._busy()
        if not busy:
            self._announce_free()
            return self

        print("Required PCM(s) are busy:")
        for item in busy:
            print("  " + item)

        if not self.enabled:
            print()
            print("PipeWire/WirePlumber probably owns them.  This tool can stop")
            print("only your own user services for the duration of the test and")
            print("restart them afterwards (no sudo):")
            print(
                "  systemctl --user stop pipewire.socket pipewire-pulse.socket "
                "wireplumber.service pipewire-pulse.service pipewire.service"
            )
            print(
                "  systemctl --user start pipewire.service pipewire-pulse.service "
                "wireplumber.service pipewire.socket pipewire-pulse.socket"
            )
            print("Or rerun with --release-pipewire to do that automatically.")
            if not (self.assume_yes or sys.stdin.isatty()):
                raise RuntimeError("required PCM is busy")
            if not self.assume_yes:
                answer = input("Stop user PipeWire/WirePlumber now? [y/N] ")
                if answer.strip().lower() not in ("y", "yes"):
                    raise RuntimeError("required PCM is busy; not released")
            self.enabled = True

        if shutil.which("systemctl") is None:
            raise RuntimeError(
                "PCM is busy and systemctl is unavailable; stop the owning "
                "process manually (fuser -v /dev/snd/...)"
            )

        print("Stopping user PipeWire/WirePlumber for the test...")
        for unit in self.STOP_ORDER:
            if self._systemctl("is-active", "--quiet", unit):
                if self._systemctl("stop", unit):
                    self.stopped.append(unit)

        deadline = time.monotonic() + 5.0
        while time.monotonic() < deadline:
            if not self._busy():
                break
            time.sleep(0.20)
        still = self._busy()
        if still:
            lines = ["PCM is still busy after stopping user PipeWire/WirePlumber:"]
            for item in still:
                lines.append("  " + item)
                hint = fuser_hint(item.split()[0], "playback"
                                  if "playback" in item else "capture")
                if hint:
                    lines.append(hint)
            lines.append("Another process owns the device; stop that program and retry.")
            raise RuntimeError("\n".join(lines))
        self._announce_free()
        return self

    def _announce_free(self) -> None:
        print(f"PCM free: playback {self.playback}, capture {self.capture}")

    def __exit__(self, exc_type, exc, tb) -> bool:
        if self.stopped:
            print("Restarting user PipeWire/WirePlumber...")
            for unit in self.START_ORDER:
                if unit in self.stopped:
                    self._systemctl("start", unit)
            self.did_restart = True
            # Let WirePlumber apply its session policy before the caller
            # re-applies the saved mixer values for the final state.
            time.sleep(0.8)
            self.stopped = []
        return False


# ---------------------------------------------------------------------------
# Capture + Goertzel analysis
# ---------------------------------------------------------------------------


@dataclasses.dataclass
class Capture:
    path: str
    rate: int
    nch: int
    channels: list[list[float]]


def read_wav(path: str) -> Capture:
    try:
        with wave.open(path, "rb") as wav:
            nch = wav.getnchannels()
            width = wav.getsampwidth()
            rate = wav.getframerate()
            nframes = wav.getnframes()
            raw = wav.readframes(nframes)
    except (OSError, wave.Error) as exc:
        raise RuntimeError(f"cannot read capture {path}: {exc}") from exc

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
        values = []
        for i in range(0, len(raw) - 2, 3):
            v = raw[i] | (raw[i + 1] << 8) | (raw[i + 2] << 16)
            if v & 0x800000:
                v -= 1 << 24
            values.append(v / 8388608.0)
    else:
        raise RuntimeError(f"unsupported WAV sample width {width * 8} bits")

    if nch < 1:
        raise RuntimeError("capture has no channels")
    usable = len(values) - (len(values) % nch)
    values = values[:usable]
    channels = [values[ch::nch] for ch in range(nch)]
    return Capture(path, rate, nch, channels)


def select_window(channels: list[list[float]], rate: int) -> tuple[int, int]:
    """Choose the strongest active run, ignoring record lead-in/out silence."""
    n = min(len(ch) for ch in channels)
    if n == 0:
        return 0, 0
    frame = max(1, int(rate * 0.020))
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
    if peak < 1e-8:
        return int(n * 0.10), int(n * 0.90)

    threshold = max(1e-8, peak * 0.08)
    runs: list[tuple[int, int, float]] = []
    i = 0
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


def goertzel_amp(samples: list[float], rate: int, freq: float,
                 win_sum: float) -> float:
    """Amplitude of one tone in already-windowed samples."""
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


def refine_frequency(samples: list[float], rate: int, center: float,
                     win_sum: float, span: float = 0.12,
                     steps: int = 121) -> tuple[float, float]:
    """Goertzel scan around center; return (measured Hz, amplitude)."""
    if center <= 0.0 or not samples:
        return 0.0, 0.0
    best_f = center
    best_a = -1.0
    best_i = 0
    amps: list[float] = []
    for i in range(steps):
        f = center * (1.0 - span + 2.0 * span * i / max(steps - 1, 1))
        a = goertzel_amp(samples, rate, f, win_sum)
        amps.append(a)
        if a > best_a:
            best_a = a
            best_f = f
            best_i = i
    if 0 < best_i < steps - 1:
        y0 = math.log(max(amps[best_i - 1], 1e-30))
        y1 = math.log(max(amps[best_i], 1e-30))
        y2 = math.log(max(amps[best_i + 1], 1e-30))
        denom = y0 - 2.0 * y1 + y2
        if abs(denom) > 1e-15:
            delta = 0.5 * (y0 - y2) / denom
            if -1.0 < delta < 1.0:
                step = center * 2.0 * span / max(steps - 1, 1)
                best_f += delta * step
    return best_f, best_a


@dataclasses.dataclass
class MappingResult:
    label: str
    path: str
    expected_ch: int
    expected_freq: float
    window_start: float
    window_end: float
    amps: list[list[float]]       # [capture_ch][test_freq_index]
    signal_amp: float
    signal_db: float
    leak_amp: float
    crosstalk_db: float
    measured_freq: float
    measured_amp: float
    dominant_freq: float
    other_ratio_db: float
    passed: bool
    reasons: list[str]


def analyse_mapping(path: str, expected_ch: int, expected_freq: float,
                    label: str, crosstalk_db: float,
                    min_signal_dbfs: float,
                    wrong_tone_db: float) -> MappingResult:
    cap = read_wav(path)
    if cap.nch < 2:
        raise RuntimeError(
            f"capture {path} has {cap.nch} channel(s); need 2 for L/R mapping"
        )
    start, end = select_window(cap.channels, cap.rate)
    if end <= start:
        raise RuntimeError(f"capture {path} is empty")
    n = end - start
    win = hann_window(n)
    win_sum = sum(win)
    windowed = [ch[start:end] for ch in cap.channels[:2]]
    windowed = [[x * w for x, w in zip(ch, win)] for ch in windowed]

    amps = [
        [goertzel_amp(ch, cap.rate, f, win_sum) for f in TEST_FREQS]
        for ch in windowed
    ]
    exp_idx = TEST_FREQS.index(expected_freq)
    signal_amp = amps[expected_ch][exp_idx]
    leak_amp = amps[1 - expected_ch][exp_idx]
    signal_db = db_from_linear(signal_amp)
    crosstalk = db_from_linear(leak_amp) - signal_db

    measured_f, measured_a = refine_frequency(
        windowed[expected_ch], cap.rate, expected_freq, win_sum
    )

    # Strongest of the six test tones on the expected capture channel.
    dom_idx = max(range(len(TEST_FREQS)), key=lambda i: amps[expected_ch][i])
    dominant_f = TEST_FREQS[dom_idx]
    other = max(
        (amps[expected_ch][i] for i in range(len(TEST_FREQS)) if i != exp_idx),
        default=0.0,
    )
    other_ratio_db = db_from_linear(other) - signal_db

    reasons: list[str] = []
    if signal_db < min_signal_dbfs:
        reasons.append(
            f"signal {signal_db:.1f} dBFS is below {min_signal_dbfs:.1f} dBFS"
        )
    if abs(measured_f - expected_freq) > max(2.0, 0.01 * expected_freq):
        reasons.append(
            f"measured {measured_f:.2f} Hz differs from {expected_freq:.0f} Hz"
        )
    if dominant_f != expected_freq:
        reasons.append(
            f"strongest test tone on capture CH{expected_ch} is "
            f"{dominant_f:.0f} Hz, expected {expected_freq:.0f} Hz"
        )
    if crosstalk > crosstalk_db:
        reasons.append(
            f"crosstalk {crosstalk:.1f} dB exceeds {crosstalk_db:.1f} dB"
        )
    if other_ratio_db > wrong_tone_db:
        reasons.append(
            f"another test tone is only {other_ratio_db:.1f} dB down "
            f"(limit {wrong_tone_db:.1f} dB)"
        )

    return MappingResult(
        label=label,
        path=path,
        expected_ch=expected_ch,
        expected_freq=expected_freq,
        window_start=start / cap.rate,
        window_end=end / cap.rate,
        amps=amps,
        signal_amp=signal_amp,
        signal_db=signal_db,
        leak_amp=leak_amp,
        crosstalk_db=crosstalk,
        measured_freq=measured_f,
        measured_amp=measured_a,
        dominant_freq=dominant_f,
        other_ratio_db=other_ratio_db,
        passed=not reasons,
        reasons=reasons,
    )


def print_mapping_result(res: MappingResult) -> None:
    print(f"\n{res.label}")
    print(f"  capture file : {os.path.basename(res.path)}")
    print(
        f"  window       : {res.window_start:.3f}-{res.window_end:.3f} s"
    )
    print("  Goertzel amplitudes, dBFS (48 kHz S32_LE line-in):")
    print("    freq Hz        L          R")
    for i, freq in enumerate(TEST_FREQS):
        marker = "  <-- expected" if freq == res.expected_freq else ""
        print(
            f"    {freq:7.0f} {fmt_db(db_from_linear(res.amps[0][i]))} "
            f"{fmt_db(db_from_linear(res.amps[1][i]))}{marker}"
        )
    print(
        f"  expected     : CH{res.expected_ch} "
        f"({'L' if res.expected_ch == 0 else 'R'}) at {res.expected_freq:.0f} Hz"
    )
    print(
        f"  measured     : {res.measured_freq:8.2f} Hz on CH{res.expected_ch}, "
        f"signal {res.signal_db:7.1f} dBFS"
    )
    print(
        f"  crosstalk    : opposite CH at {res.expected_freq:.0f} Hz is "
        f"{db_from_linear(res.leak_amp):7.1f} dBFS -> {res.crosstalk_db:6.1f} dB"
    )
    print(
        f"  strongest other test tone on CH{res.expected_ch}: "
        f"{res.other_ratio_db:6.1f} dB relative to the wanted tone"
    )
    print(f"  VERDICT      : {'PASS' if res.passed else 'FAIL'}")
    for reason in res.reasons:
        print(f"    - {reason}")


# ---------------------------------------------------------------------------
# Playback / capture orchestration
# ---------------------------------------------------------------------------


@dataclasses.dataclass
class TestContext:
    args: argparse.Namespace
    workdir: str
    files: dict[str, str]
    session: MixerSession

    @property
    def playback(self) -> str:
        return self.args.pcm_playback

    @property
    def capture(self) -> str:
        return self.args.pcm_capture

    @property
    def duration(self) -> float:
        return self.args.duration


def _friendly_audio_error(tool: str, cmd: list[str], rc: int,
                          stderr: str) -> str:
    detail = "\n".join(ln for ln in stderr.strip().splitlines() if ln.strip())
    tail = "\n".join(detail.splitlines()[-4:])
    parts = [f"{tool} failed (exit {rc})"]
    if tail:
        parts.append(tail)
    low = detail.lower()
    if "busy" in low or "resource temporarily unavailable" in low:
        parts.append(
            "Hint: the PCM is busy; rerun with --release-pipewire or stop "
            "the owning process (see fuser -v /dev/snd/...)."
        )
    if "eio" in low or "input/output error" in low:
        parts.append(
            "Hint: an EIO here means the driver rejected the stream while "
            "starting. Check Output Select=Speakers, Speaker Config, and the "
            "kernel log."
        )
    if "invalid argument" in low or "unsupported" in low:
        parts.append(
            "Hint: the PCM rejected the format. This tool uses S32_LE, "
            "48 kHz; the ZxR 6-channel path expects 44.1/48/88.2/96 kHz."
        )
    return "\n".join(parts)


def play_only(wav: str, playback: str, timeout_extra: float = 15.0
              ) -> tuple[int, float, str]:
    """Play one WAV and return (exit code, wall seconds, stderr)."""
    cmd = ["aplay", "-q", "-D", playback, wav]
    t0 = time.monotonic()
    try:
        proc = subprocess.run(
            cmd, text=True, stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            env=tool_env(), timeout=timeout_extra + 60.0,
        )
    except subprocess.TimeoutExpired:
        return 124, time.monotonic() - t0, "aplay timed out"
    wall = time.monotonic() - t0
    return proc.returncode, wall, proc.stderr


def record_and_play(wav: str, cap_path: str, ctx: TestContext,
                    verbose: bool = False) -> None:
    duration = ctx.duration
    cap_secs = int(math.ceil(duration + RECORD_LEAD_S + RECORD_TAIL_S))
    arecord = shutil.which("arecord")
    aplay = shutil.which("aplay")
    if not arecord or not aplay:
        raise RuntimeError("arecord/aplay not found (install alsa-utils)")

    rec_cmd = [
        arecord, "-q",
        "-D", ctx.capture,
        "-f", CAPTURE_FORMAT,
        "-r", str(RATE),
        "-c", str(CAPTURE_CHANNELS),
        "-d", str(cap_secs),
        cap_path,
    ]
    play_cmd = [
        aplay, "-q",
        "-D", ctx.playback,
        "--chmap=" + CHMAP,
        wav,
    ]
    if verbose:
        print("  arecord: " + shlex.join(rec_cmd))
        print("  aplay:   " + shlex.join(play_cmd))

    try:
        rec = subprocess.Popen(
            rec_cmd, stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
            text=True, env=tool_env(),
        )
    except OSError as exc:
        raise RuntimeError(f"cannot start arecord: {exc}") from exc

    play = None
    try:
        time.sleep(RECORD_LEAD_S)
        rc = rec.poll()
        if rc is not None:
            err = rec.stderr.read() if rec.stderr else ""
            raise RuntimeError(
                _friendly_audio_error("arecord", rec_cmd, rc, err)
            )

        try:
            play = subprocess.Popen(
                play_cmd, stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
                text=True, env=tool_env(),
            )
        except OSError as exc:
            raise RuntimeError(f"cannot start aplay: {exc}") from exc

        try:
            play_rc = play.wait(timeout=duration + 15.0)
        except subprocess.TimeoutExpired:
            play.kill()
            play.wait()
            raise RuntimeError("aplay did not finish in time and was killed")
        play_err = play.stderr.read() if play.stderr else ""
        if play_rc != 0:
            raise RuntimeError(
                _friendly_audio_error("aplay", play_cmd, play_rc, play_err)
            )

        try:
            rec_rc = rec.wait(timeout=cap_secs + 10.0)
        except subprocess.TimeoutExpired:
            rec.kill()
            rec.wait()
            raise RuntimeError("arecord did not finish in time and was killed")
        rec_err = rec.stderr.read() if rec.stderr else ""
        if rec_rc != 0:
            raise RuntimeError(
                _friendly_audio_error("arecord", rec_cmd, rec_rc, rec_err)
            )
        if not os.path.isfile(cap_path) or os.path.getsize(cap_path) <= 44:
            raise RuntimeError(
                f"arecord produced no usable data ({cap_path}); check the "
                "line-in cable and that hw:ZxR,6 is the DBpro RCA input."
            )
    finally:
        for proc in (play, rec):
            if proc is not None and proc.poll() is None:
                try:
                    proc.kill()
                    proc.wait(timeout=2.0)
                except Exception:
                    pass


def capture_filename(ctx: TestContext, tag: str) -> str:
    path = os.path.join(ctx.workdir, f"capture-{tag}.wav")
    return path


def run_isolated(ctx: TestContext, key: str, expected_ch: int,
                 expected_freq: float, label: str) -> MappingResult:
    wav = ctx.files[key]
    cap = capture_filename(ctx, key)
    print(f"\nPlaying {os.path.basename(wav)} -> {ctx.playback}")
    print(f"Recording {ctx.capture} -> {os.path.basename(cap)}")
    record_and_play(wav, cap, ctx, verbose=ctx.args.verbose)
    res = analyse_mapping(
        cap, expected_ch, expected_freq, label,
        crosstalk_db=ctx.args.crosstalk_db,
        min_signal_dbfs=ctx.args.min_signal_dbfs,
        wrong_tone_db=ctx.args.wrong_tone_db,
    )
    print_mapping_result(res)
    return res


def ensure_speaker_config(ctx: TestContext, value: str) -> None:
    got = control_value(ctx.session._by_name["Speaker Config"])
    if got != value:
        print(f"Setting Speaker Config {got} -> {value}")
        ctx.session.set_speaker(value)
    else:
        print(f"Speaker Config already {value}")


def print_front_setup(ctx: TestContext) -> None:
    print()
    print("=" * 74)
    print("FRONT PAIR (FL/FR) - self-loop cable must be on the front RCA output")
    print("=" * 74)
    print("Cable: ZxR front RCA output L/R  ->  ZxR/DBpro RCA line-in (PCM 6).")
    print("Output Select=Speakers, Speaker Config=5.1; headphones may stay plugged in")
    print("(the front speakers and the ACM headphone output are different routes).")
    print("Expected: FL 440 Hz on capture left, FR 550 Hz on capture right.")


def run_front_suite(ctx: TestContext) -> list[MappingResult]:
    print_front_setup(ctx)
    ensure_speaker_config(ctx, "5.1")
    results = [
        run_isolated(ctx, "fl", 0, 440.0,
                     "FL only: 440 Hz must appear on capture L"),
        run_isolated(ctx, "fr", 1, 550.0,
                     "FR only: 550 Hz must appear on capture R"),
    ]

    # Full 6-channel file: both front tones at once.
    cap = capture_filename(ctx, "full-front")
    print("\nPlaying the full 6-channel file; checking both front tones at once.")
    record_and_play(ctx.files["full"], cap, ctx, verbose=ctx.args.verbose)
    results.append(analyse_mapping(
        cap, 0, 440.0,
        "Full 6ch: FL 440 Hz on capture L",
        crosstalk_db=ctx.args.crosstalk_db,
        min_signal_dbfs=ctx.args.min_signal_dbfs,
        wrong_tone_db=ctx.args.wrong_tone_db,
    ))
    print_mapping_result(results[-1])
    results.append(analyse_mapping(
        cap, 1, 550.0,
        "Full 6ch: FR 550 Hz on capture R",
        crosstalk_db=ctx.args.crosstalk_db,
        min_signal_dbfs=ctx.args.min_signal_dbfs,
        wrong_tone_db=ctx.args.wrong_tone_db,
    ))
    print_mapping_result(results[-1])
    return results


INSTRUCTIONS_REAR = """
CABLE MOVE REQUIRED
-------------------
Move the SOURCE end of the self-loop cable from the ZxR front RCA output
pair to the ZxR REAR 3.5 mm jack (the rear-surround output; use a 3.5 mm
stereo plug or the appropriate adapter).  Leave the DESTINATION end in the
ZxR/DBpro RCA line-in (PCM 6).

Expected as measured on this hardware:
    RL 770 Hz -> capture LEFT
    RR 880 Hz -> capture RIGHT
"""

INSTRUCTIONS_CSUB = """
CABLE MOVE REQUIRED
-------------------
Move the SOURCE end of the self-loop cable to the ZxR CENTER/SUB 3.5 mm
jack (the C/Sub output).  Leave the DESTINATION end in the ZxR/DBpro RCA
line-in (PCM 6).

Expected as measured on this hardware:
    Center (FC) 660 Hz -> capture LEFT
    LFE         60 Hz  -> capture RIGHT
The LFE path may roll off; the absolute level is reported so a weak but
present LFE is still distinguished from silence.
"""


def wait_for_cable(ctx: TestContext, text: str) -> None:
    print(text)
    if ctx.args.yes:
        print("--yes given: continuing without an interactive wait.")
        return
    if not sys.stdin.isatty():
        raise RuntimeError(
            "this step needs the cable moved; rerun with --yes after moving it"
        )
    input("Press Enter when the cable is in place... ")


def run_rear_suite(ctx: TestContext) -> list[MappingResult]:
    print()
    print("=" * 74)
    print("REAR PAIR (RL/RR)")
    print("=" * 74)
    wait_for_cable(ctx, INSTRUCTIONS_REAR)
    ensure_speaker_config(ctx, "5.1")
    return [
        run_isolated(ctx, "rl", 0, 770.0,
                     "RL only: 770 Hz must appear on capture L"),
        run_isolated(ctx, "rr", 1, 880.0,
                     "RR only: 880 Hz must appear on capture R"),
    ]


def run_csub_suite(ctx: TestContext) -> list[MappingResult]:
    print()
    print("=" * 74)
    print("CENTER / SUB (FC/LFE)")
    print("=" * 74)
    wait_for_cable(ctx, INSTRUCTIONS_CSUB)
    ensure_speaker_config(ctx, "5.1")
    return [
        run_isolated(ctx, "fc", 0, 660.0,
                     "FC only: 660 Hz must appear on capture L"),
        run_isolated(ctx, "lfe", 1, 60.0,
                     "LFE only: 60 Hz must appear on capture R"),
    ]


# ---------------------------------------------------------------------------
# Stream and Speaker Config checks
# ---------------------------------------------------------------------------


def check_stream(ctx: TestContext, seconds: float | None = None,
                 label: str = "6-channel stream") -> bool:
    wav = ctx.files["full"]
    duration = seconds if seconds is not None else ctx.duration
    print(f"\n{label}: playing {os.path.basename(wav)} -> {ctx.playback}")
    rc, wall, stderr = play_only(wav, ctx.playback)
    low = stderr.lower()
    eio = "eio" in low or "input/output error" in low
    # Wall time should track the file duration; allow ALSA startup/setup.
    timing_ok = (duration * 0.85) <= wall <= (duration + 2.5)
    ok = rc == 0 and not eio and timing_ok
    print(
        f"  exit={rc}  wall={wall:.2f} s (file {duration:.2f} s)  "
        f"EIO={'yes' if eio else 'no'}  timing={'ok' if timing_ok else 'BAD'}"
    )
    if stderr.strip():
        print("  aplay stderr:")
        for line in stderr.strip().splitlines()[-8:]:
            print("    " + line)
    print(f"  VERDICT: {'PASS' if ok else 'FAIL'}")
    return ok


def run_config_sweep(ctx: TestContext) -> bool:
    print()
    print("=" * 74)
    print("SPEAKER CONFIG SWEEP + 6-CHANNEL STREAM TIMING")
    print("=" * 74)
    print("Output Select must be Speakers; each config is read back from ALSA.")
    all_ok = True
    for cfg in SPEAKER_CONFIGS:
        print(f"\nSpeaker Config {cfg}")
        try:
            ctx.session.set_speaker(cfg)
            readback = control_value(ctx.session._by_name["Speaker Config"])
            print(f"  readback: {readback}")
            if readback != cfg:
                print("  VERDICT: FAIL (readback mismatch)")
                all_ok = False
                continue
        except Exception as exc:
            print(f"  VERDICT: FAIL ({exc})")
            all_ok = False
            continue
        if not check_stream(ctx, seconds=ctx.duration,
                            label=f"6ch stream with Speaker Config {cfg}"):
            all_ok = False
    # Leave the tested state as 5.1 for any later mapping test; restore still
    # returns the user's original value.
    ctx.session.set_speaker("5.1")
    return all_ok


# ---------------------------------------------------------------------------
# Status / generate commands
# ---------------------------------------------------------------------------


def print_status(args: argparse.Namespace) -> None:
    print(f"zxr-51ch-test.py {VERSION}")
    try:
        cards = card_map()
        print("ALSA cards:")
        for name, idx in sorted(cards.items(), key=lambda kv: kv[1]):
            print(f"  {idx}: {name}")
    except Exception as exc:
        print(f"  (cannot read cards: {exc})")

    try:
        idx = card_index(ZXR_CARD)
        print(f"ZxR card index: {idx}")
    except RuntimeError as exc:
        print(f"  {exc}")
        return

    print("\nZxR PCM devices:")
    for card, dev, direction, name in pcm_devices(ZXR_CARD):
        state = pcm_state(ZXR_CARD, dev, direction)
        print(f"  hw:{ZXR_CARD},{dev} {direction:8s} {name:24s} state={state}")

    print("\nCurrent relevant mixer controls:")
    for name, kind in (CTRL_OUTPUT, CTRL_SPEAKER, CTRL_MASTER):
        try:
            state = read_control(ZXR_CARD, name, kind)
            if kind == "enum":
                print(f"  {name:14s} = {state.value}")
            else:
                vals = ",".join(str(v) for v in state.value)
                print(f"  {name:14s} = {vals} (master {vals.split(',')[0]} raw)")
        except Exception as exc:
            print(f"  {name:14s} ! {exc}")

    print("\nBusy state for the defaults:")
    busy = busy_pcms(args.pcm_playback, args.pcm_capture)
    if busy:
        for item in busy:
            print("  BUSY " + item)
        print("  Use --release-pipewire to stop/restart user PipeWire for a test.")
    else:
        print("  free")

    print(f"\nPlayback PCM : {args.pcm_playback}")
    print(f"Capture PCM  : {args.pcm_capture}")
    print(f"Work dir     : {args.workdir}")
    if os.path.isdir(args.workdir):
        wavs = sorted(f for f in os.listdir(args.workdir)
                      if f.startswith("zxr-51-") and f.endswith(".wav"))
        if wavs:
            print("Generated WAVs:")
            for name in wavs:
                print("  " + os.path.join(args.workdir, name))


# ---------------------------------------------------------------------------
# Argument parsing and dispatch
# ---------------------------------------------------------------------------


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="zxr-51ch-test.py",
        description=(
            "Objective 5.1 channel-mapping verifier for the Sound Blaster ZxR. "
            "Generates isolated 6-channel 48 kHz S32 WAVs, plays them through "
            "hw:ZxR,0 with Speakers/5.1, captures the DBpro RCA line-in "
            "(hw:ZxR,6) and measures Goertzel amplitudes and crosstalk."
        ),
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""commands:
  status    show cards, PCMs, mixer state, busy state and generated files
  generate  create the six isolated WAVs plus the full 6-channel WAV
  front     front-pair self-loop test (FL/FR), no cable move
  rear      prompt to move the cable to the Rear jack, then test RL/RR
  csub      prompt to move the cable to the C/Sub jack, then test FC/LFE
  all       front, then rear, then C/Sub in one run
  configs   verify Speaker Config 2.0/2.1/4.0/4.1/5.1 and 6ch stream timing
  stream    verify only that the full 6ch stream runs without EIO

examples:
  python3 zxr-51ch-test.py status
  python3 zxr-51ch-test.py generate
  python3 zxr-51ch-test.py front --release-pipewire
  python3 zxr-51ch-test.py all   --release-pipewire
  python3 zxr-51ch-test.py configs --release-pipewire
  python3 zxr-51ch-test.py front --pcm-capture hw:AE9,3

Notes:
  * Only ZxR Output Select, Speaker Config and Master are changed, and all
    three are restored on exit.
  * --release-pipewire stops only the user's PipeWire/WirePlumber services,
    and only if a required PCM is busy; they are restarted on exit.
  * No sudo is used.  The script does not move cables; the rear/C-Sub
    commands print exact instructions and wait for the user.
""",
    )
    parser.add_argument("command", nargs="?", default="status",
                        choices=("status", "generate", "front", "rear",
                                 "csub", "all", "configs", "stream"),
                        help="action to perform (default: status)")
    parser.add_argument("--pcm-playback", default=DEFAULT_PLAYBACK,
                        help=f"ZxR playback PCM (default: {DEFAULT_PLAYBACK})")
    parser.add_argument("--pcm-capture", default=DEFAULT_CAPTURE,
                        help=f"capture PCM (default: {DEFAULT_CAPTURE}; "
                             "the AE-9 rear RCA input is hw:AE9,3)")
    parser.add_argument("--workdir", default=None,
                        help="directory for WAVs and captures "
                             "(default: a fresh /tmp/opencode/zxr-51ch-* dir)")
    parser.add_argument("--duration", type=float, default=DEFAULT_DURATION,
                        help=f"tone duration in seconds (default: "
                             f"{DEFAULT_DURATION:g})")
    parser.add_argument("--amp", type=float, default=DEFAULT_AMP,
                        help=f"per-tone amplitude, 0..1 (default: {DEFAULT_AMP:g})")
    parser.add_argument("--master-db", type=float, default=DEFAULT_MASTER_DB,
                        help=f"ZxR Master during the test (default: "
                             f"{DEFAULT_MASTER_DB:g} dB)")
    parser.add_argument("--crosstalk-db", type=float, default=DEFAULT_CROSSTALK_DB,
                        help="maximum allowed opposite-channel crosstalk in dB "
                             f"(default: {DEFAULT_CROSSTALK_DB:g})")
    parser.add_argument("--min-signal-dbfs", type=float,
                        default=DEFAULT_MIN_SIGNAL_DBFS,
                        help="minimum wanted-tone level in dBFS "
                             f"(default: {DEFAULT_MIN_SIGNAL_DBFS:g})")
    parser.add_argument("--wrong-tone-db", type=float, default=DEFAULT_WRONG_TONE_DB,
                        help="maximum level of any other test tone relative to "
                             f"the wanted tone (default: {DEFAULT_WRONG_TONE_DB:g} dB)")
    parser.add_argument("--release-pipewire", action="store_true",
                        help="if a PCM is busy, stop user PipeWire/WirePlumber "
                             "for the test and restart them afterwards")
    parser.add_argument("--yes", action="store_true",
                        help="do not prompt for confirmation or cable moves "
                             "(for rear/csub, move the cable first)")
    parser.add_argument("--verbose", action="store_true",
                        help="print the exact arecord/aplay commands")
    parser.add_argument("--version", action="version",
                        version=f"%(prog)s {VERSION}")
    return parser


def validate_args(args: argparse.Namespace) -> None:
    if not (0.3 <= args.duration <= 20.0):
        raise SystemExit("--duration must be between 0.3 and 20 seconds")
    if not (0.001 <= args.amp <= 1.0):
        raise SystemExit("--amp must be between 0.001 and 1.0")
    if not (-90.0 <= args.master_db <= 0.0):
        raise SystemExit("--master-db must be between -90 and 0 dB")
    if args.crosstalk_db > 0.0:
        raise SystemExit("--crosstalk-db must be <= 0")


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    validate_args(args)
    check_tools()

    if args.workdir is None:
        base = "/tmp/opencode" if os.path.isdir("/tmp/opencode") else None
        args.workdir = tempfile.mkdtemp(prefix="zxr-51ch-", dir=base)
    else:
        os.makedirs(args.workdir, exist_ok=True)
    args.workdir = os.path.abspath(args.workdir)

    try:
        require_pcm(args.pcm_playback, "playback")
        require_pcm(args.pcm_capture, "capture")
    except RuntimeError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2

    if args.command == "status":
        print_status(args)
        return 0

    print(f"Work dir: {args.workdir}")
    if args.command in ("generate", "front", "rear", "csub", "all"):
        generate_test_files(args.workdir, args.duration, args.amp)
        files = resolve_files(args.workdir)
    else:
        files = resolve_files(args.workdir)
        if args.command in ("configs", "stream"):
            print(f"Using existing test files in {args.workdir}")

    if args.command == "generate":
        print("\nGenerated files:")
        for key, path in files.items():
            print(f"  {key:5s} {path}")
        return 0

    results: list[MappingResult] = []
    stream_ok = True
    session = None
    releaser = PipeWireReleaser(
        args.pcm_playback, args.pcm_capture,
        enabled=args.release_pipewire, assume_yes=args.yes,
    )
    try:
        with releaser:
            with MixerSession("Speakers", "5.1", args.master_db) as session:
                ctx = TestContext(args=args, workdir=args.workdir,
                                  files=files, session=session)
                print(
                    f"Playback {ctx.playback}, capture {ctx.capture}, "
                    f"{RATE} Hz, S32_LE, duration {ctx.duration:g} s\n"
                )
                if args.command == "front":
                    results = run_front_suite(ctx)
                elif args.command == "rear":
                    results = run_rear_suite(ctx)
                elif args.command == "csub":
                    results = run_csub_suite(ctx)
                elif args.command == "all":
                    results += run_front_suite(ctx)
                    results += run_rear_suite(ctx)
                    results += run_csub_suite(ctx)
                elif args.command == "configs":
                    stream_ok = run_config_sweep(ctx)
                elif args.command == "stream":
                    stream_ok = check_stream(ctx, label="Full 6ch stream")
    except KeyboardInterrupt:
        print("\nInterrupted; mixer and PipeWire restore ran.", file=sys.stderr)
        return 130
    except RuntimeError as exc:
        print(f"\nERROR: {exc}", file=sys.stderr)
        return 2
    finally:
        # WirePlumber may re-apply its profile when it restarts; put the
        # user's saved Output Select / Speaker Config / Master back for the
        # final state as well.
        if session is not None and releaser.did_restart:
            try:
                session.reapply()
            except Exception as exc:
                print(f"WARNING: post-restart mixer re-apply failed: {exc}",
                      file=sys.stderr)

    if results:
        passed = sum(1 for r in results if r.passed)
        print()
        print("=" * 74)
        print(f"SUMMARY: {passed}/{len(results)} mapping checks passed")
        for r in results:
            print(f"  {'PASS' if r.passed else 'FAIL'}  {r.label}")
        print("=" * 74)
        return 0 if passed == len(results) else 1

    if args.command in ("configs", "stream"):
        print("\n" + ("All stream/config checks passed."
                      if stream_ok else "Stream/config checks FAILED."))
        return 0 if stream_ok else 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
