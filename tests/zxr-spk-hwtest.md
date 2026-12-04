# ZxR speaker-tuning hardware test

Date: 2026-12-04  
Card: `ZxR` (card 4), driver `snd-hda-codec-creative-ae9`,
loaded module version `0.14.0`  
Harness: `/home/darknik/work/zxr-spk-hwtest.py`  
Captures: `/tmp/opencode/zxr-spk-hwtest-all/` (WAV files kept)

## Verdict

| Feature | Result | Key measurement |
| --- | --- | --- |
| Speaker Distance Front L/R | **PASS** | 100 cm measured **2.937 ms** (expected 2.939 ms); 500 cm measured **14.687 ms** (expected 14.693 ms); scale 1.000 |
| Bass Redirect + Crossover | **PASS** (front path) | 80 Hz front level **-4.15 dB** with redirect on, crossover 90 Hz; crossover 60/90/200 Hz = **-1.19 / -4.15 / -16.02 dB** |
| Full-Range Front | **PASS** (front path) | Front on -> off with redirect on = **-4.15 dB**; with redirect off = **0.00 dB** |
| Full-Range Rear | **PASS only as "no front crosstalk"** | Rear on -> off changed the front path by **0.00 dB**; the Rear jack itself is not looped |
| Center/Sub/Rear 220 us base delay | **SKIP** | Those jacks are not looped into the capture input; cannot be measured |

Overall front-loopback result: **PASS**. No `SKIP` on the two measured
front paths. The unlooped jack results are explicitly labelled "not
measured" rather than silently inferred.

## Setup and method

```
ZxR front RCA L/R  ->  DBpro RCA line-in
playback: hw:ZxR,0  (Output Select = Speakers, Speaker Config = 5.1)
capture : hw:ZxR,6  (DBpro RCA line-in, S32_LE, 48 kHz, 2 ch)
```

During measurements: `Master = -18 dB`, all six `Speaker Level` controls
at `0 dB`, `Bass Redirect = off`, crossover `90 Hz`, both `Full-Range`
switches `on`, distances `0` except the case under test. `FX Bass`
(X-Bass) was already off and was not touched; `SBX` was off.

No sudo, no module load, no install and no driver-repo changes. The
harness stopped only the user PipeWire/WirePlumber units while the ZxR
PCMs were needed and restarted them afterwards.

### Distance method (why the L/R channels are compared in one capture)

A 1 ms broadband click train (one click every 100 ms) is played on both
Front L and Front R. For a distance case, Front L and Front R are set to
different `Speaker Distance` values and the same click train is captured
in stereo. Cross-correlating the captured L and R channels then measures
the L-minus-R delay **inside one capture**. This removes playback-start
and capture-start jitter, which would otherwise swamp a 2.9 ms effect if
two separate takes were compared.

The "0 cm vs 100 cm" and "0 cm vs 500 cm" comparisons are therefore:
`FL 0 / FR 0` (baseline), `FL 100 / FR 0`, and `FL 500 / FR 0`. A
reversed case `FL 0 / FR 100` checks the sign.

## 1. Speaker Distance Front L/R - PASS

Expected delay from the driver's formula: `cm / 340.29 m/s`, front pair
base 0 us.

| Case | Expected | Measured (L - R) | Error | Implied distance | Correlation |
| --- | ---: | ---: | ---: | ---: | ---: |
| FL 0 / FR 0 | 0.000 ms | **-0.000 ms** | -0.000 ms | -0.0 cm | +1.00 |
| FL 100 / FR 0 | +2.939 ms | **+2.937 ms** | -0.001 ms | +100.0 cm | +1.00 |
| FL 500 / FR 0 | +14.693 ms | **+14.687 ms** | -0.006 ms | +499.8 cm | +1.00 |
| FL 0 / FR 100 | -2.939 ms | **-2.938 ms** | +0.001 ms | -100.0 cm | +1.00 |

Measured scale (`measured / expected`): **1.000, 1.000, 1.000**.
The 0 -> 100 cm step is **+2.937 ms** and the 0 -> 500 cm step is
**+14.687 ms**. Sign and scale both match: a larger Front L distance
arrives later by the expected amount.

The 100 cm value is 2.937 ms against the 2.9387 ms geometric expectation
(-0.06%); 500 cm is 14.687 ms against 14.6935 ms (-0.04%). At 48 kHz the
raw sample period is 20.8 us; the cross-correlation peak was interpolated
and the correlation coefficient was +1.00 in every case.

### 220 us base delay for Center / Sub / Rear

The driver sends `distance/340.29` for the front pair and
`220 us + distance/340.29` for Center, Sub, Rear L and Rear R. With this
wiring only the front RCA pair is looped, so the expected values below
were **not** measured:

| Distance | Front L/R | Center/Sub/Rear (expected) |
| ---: | ---: | ---: |
| 0 cm | 0 us | 220 us |
| 100 cm | 2.939 ms | 3.159 ms |
| 500 cm | 14.693 ms | 14.913 ms |

The front result confirms the `0.029387 ms/cm` scale and the zero front
base; the 220 us base on the other four channels remains a **SKIP** until
one of those jacks is looped or measured acoustically.

## 2. Bass Redirect + Crossover - PASS (front path)

Front-only 80 Hz sine (plus 60 Hz and 100 Hz checks), levels 0 dB,
Master -18 dB. "FF" = `Full-Range Front Speakers`, "BR" = `Bass
Redirect`, "XO" = `Bass Redirect Crossover`.

| Case | FL | FR | Mean | Change |
| --- | ---: | ---: | ---: | ---: |
| 80 Hz, BR off, FF on, XO 90 | -39.85 dBFS | -39.91 dBFS | **-39.88 dBFS** | reference |
| 80 Hz, BR off, FF off, XO 90 | -39.85 dBFS | -39.91 dBFS | **-39.88 dBFS** | **0.00 dB** |
| 80 Hz, BR on, FF off, XO 90 | -44.00 dBFS | -44.06 dBFS | **-44.03 dBFS** | **-4.15 dB** |
| 80 Hz, BR on, FF on, XO 90 | -39.85 dBFS | -39.91 dBFS | **-39.88 dBFS** | **0.00 dB** |
| 80 Hz, BR on, FF off, XO 60 | -41.03 dBFS | -41.10 dBFS | **-41.07 dBFS** | **-1.19 dB** |
| 80 Hz, BR on, FF off, XO 200 | -55.87 dBFS | -55.93 dBFS | **-55.90 dBFS** | **-16.02 dB** |
| 60 Hz, BR off, FF off, XO 90 | -39.89 dBFS | -39.96 dBFS | **-39.93 dBFS** | reference |
| 60 Hz, BR on, FF off, XO 90 | -47.72 dBFS | -47.79 dBFS | **-47.76 dBFS** | **-7.83 dB** |
| 100 Hz, BR off, FF off, XO 90 | -39.83 dBFS | -39.89 dBFS | **-39.86 dBFS** | reference |
| 100 Hz, BR on, FF off, XO 90 | -42.02 dBFS | -42.08 dBFS | **-42.05 dBFS** | **-2.19 dB** |

Interpretation:

- Turning Bass Redirect on with Full-Range Front **off** lowered the
  front 80 Hz level by **4.15 dB**. Bass redirect is therefore reaching
  the DSP and taking low frequency out of the front pair.
- With Full-Range Front **on**, the front 80 Hz level did not change
  (`0.00 dB`), as documented: redirect only moves bass from a pair whose
  full-range switch is off.
- The crossover control changes the front corner: at 80 Hz the drop is
  -1.19 dB at XO 60, -4.15 dB at XO 90 and -16.02 dB at XO 200. At the
  default XO 90, the drop is larger at 60 Hz (-7.83 dB) than at 100 Hz
  (-2.19 dB), consistent with a low-frequency high-pass/redirect corner.
- `Full-Range Front` off with Bass Redirect **off** changed nothing
  (`0.00 dB`), so the switch by itself does not alter the front path.

### What cannot be measured here

The Center/Sub jack is **not looped** into `hw:ZxR,6`. The measurements
prove that the front pair loses low frequency when redirect is enabled;
they do **not** prove that the sub output receives it, nor do they measure
the sub's level, acoustic crossover or boost. That part needs the C/Sub
jack looped or an acoustic measurement.

## 3. Full-Range Front / Rear - PASS (front path)

Same 80 Hz front-only tone, levels 0 dB.

| Case | Mean | Front-path change |
| --- | ---: | ---: |
| BR off, Full-Range Front on, Rear on | -39.88 dBFS | reference |
| BR off, Full-Range Front off, Rear on | -39.88 dBFS | **0.00 dB** |
| BR on, Full-Range Front on, Rear on | -39.88 dBFS | reference |
| BR on, Full-Range Front off, Rear on | -44.03 dBFS | **-4.15 dB** |
| BR on, Full-Range Front on, Rear off | -39.88 dBFS | **0.00 dB** |

Interpretation:

- `Full-Range Front Speakers` on/off has **no effect while Bass Redirect
  is off** (`0.00 dB`). This is expected: the switch controls whether that
  pair's bass is eligible for redirection, not the front response itself.
- With Bass Redirect on, switching Full-Range Front from on to off gives
  the same **-4.15 dB** front drop as the redirect test. The control
  semantics (on = full range, off = redirect) are therefore correct.
- `Full-Range Rear Speakers` on/off did **not** change the front path
  (`0.00 dB`). The Rear jack itself is not looped, so this only proves the
  rear control does not crosstalk into the front; the rear output's own
  full-range/redirect behaviour is **not measured**.

## Journal

The kernel log after the runs contained no speaker-tuning warnings or
errors. In particular, there was no
`ZxR: bass redirect crossover not accepted` and no
`ZxR: speaker tuning recovery failed`.

The only new `ZxR` lines were the expected DBpro line-in pin mute/unmute
messages produced at capture prepare, for example:

```
snd-hda-codec-creative-ae9 0000:2f:00.0: ZxR line-in: pin 0x11 muted (0x0); no accessible gain
snd-hda-codec-creative-ae9 0000:2f:00.0: ZxR line-in: pin 0x11 unmuted (0x24); no accessible gain
```

A filtered query for warnings/errors was empty:

```sh
journalctl -k --since '2026-12-04 22:00' |
  grep -iE 'zxr.*(warn|error|fail|recovery|crossover|tuning|speaker)'
# no output
```

## Restoration

At the end of the last run the harness restored every control it saved.
The final user-visible state is:

```
Output Select                 Headphones
Speaker Config                5.1
Master                       67 / 67  (-23.00 dB)
Speaker Level Front L/R      -5 / -5 dB
Speaker Level Center/Sub      0 / 0 dB
Speaker Level Rear L/R        0 / 0 dB
All Speaker Distance          0 cm
Bass Redirect                 off
Bass Redirect Crossover       90 Hz
Full-Range Front Speakers     on
Full-Range Rear Speakers      on
```

User services are running again:

```
pipewire          active
pipewire-pulse    active
wireplumber       active
```

No sudo was used, no module was loaded/unloaded by this test, and the
driver repository was not modified.

## Reproduce

```sh
python3 /home/darknik/work/zxr-spk-hwtest.py preflight
python3 /home/darknik/work/zxr-spk-hwtest.py distance  --release-pipewire
python3 /home/darknik/work/zxr-spk-hwtest.py bass      --release-pipewire
python3 /home/darknik/work/zxr-spk-hwtest.py fullrange --release-pipewire
python3 /home/darknik/work/zxr-spk-hwtest.py all       --release-pipewire
```

`--release-pipewire` stops only the user's PipeWire/WirePlumber units if
`hw:ZxR,0` or `hw:ZxR,6` is busy, and restarts them in a `finally` block.
The harness saves and restores `Output Select`, `Speaker Config`,
`Master`, all six levels, all six distances, Bass Redirect, its crossover
and both Full-Range switches.
