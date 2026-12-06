# 14 — Wave 6: polarity, CenterEQ decision and PMR1

Role: wave-6 agent P. Branch `zxr-v6-pol` (worktree
`/home/darknik/work/zxr-v6-pol`). Code and test changes only; no hardware,
audio, module load or mixer write was performed in this session. The static
evidence is `13-dsp-command-map.md`, `02-inf-registry.md` and
`06-gpio-relay.md`; the commands come from the 2014 Windows ZxR package.

---

## 1. Per-speaker polarity invert

### Command

`0x96/0x29..0x2e`, one IEEE-754 word per speaker in the order
**Front L, Front R, Center, Sub, Rear L, Rear R**. Payload `0.0` normal /
`1.0` inverted.

### Confidence

* Request positions: **[E]/[D]**. The Windows playback table has six
  contiguous entries `96/29..2e` between the six levels (`96/21..26`) and
  the six delays (`96/31..36`); the SpeakerCalibrator parameter IDs are
  level 1–8, invert 9–14, delay 17–22, and the panel names at
  `CtHdaC64!0x464f74` are “SpeakerCal FL Invert”, “SpeakerCal FR Invert”, …
  This is three independent orderings, not a live trace.
* Payload `0.0/1.0`: **[D]**, not **[E]**. The parameter is the
  SpeakerCalibrator invert flag, so the two values are the evidence-backed
  choice, but one Windows SCP trace while toggling “Invert speaker
  polarity” is still outstanding. If a trace ever shows a signed gain
  instead, the control value is wrong but the command positions stay.
* Default: **normal (`0`)** for all six. The parameter defaults and the
  panel page start normal; the driver must not invert audio by default.

### Implementation

`creative_zxr_outfx.c`:

* `struct zxr_speaker_state.polarity[6]`, default 0.
* Six mixer switches:
  `Speaker Polarity Invert Front L Switch`,
  `Speaker Polarity Invert Front R Switch`,
  `Speaker Polarity Invert Center Switch`,
  `Speaker Polarity Invert Sub Switch`,
  `Speaker Polarity Invert Rear L Switch`,
  `Speaker Polarity Invert Rear R Switch`.
* `zxr_speaker_tuning()` sends `0x96/0x29 + i` after the six level writes
  and before the six delay writes. Its caller always holds the speaker
  block under `0x96/0x3a = 1.0`:
  * `zxr_setup_speakers()` → `zxr_outfx_restore(true)` on output selection;
  * `zxr_spk_cfg_apply()` on a live `Speaker Config` change;
  * `zxr_speaker_ctl_apply()` on a live speaker-control change.
  The block is unmuted afterwards, so a failure cannot leave the output
  half-applied. Values are stored on Headphones and Direct and sent when
  Speakers is selected again, matching the existing level/delay controls.

The controls are registered after `Speaker EQ Switch`, so no existing
mixer number moves. The six requests are also sent for layouts without an
LFE channel, like the level and delay blocks; the ZxR DSP has six speaker
channels regardless of the current pair layout.

---

## 2. CenterEQ `0x96/0x20` — deliberately not exposed

The map proves the command (playback table entry 37, SpeakerCalibrator
parameter 0 `CenterEQ`, feature `0x10000100`) and the Windows UI string
“Front Center Channel Position”. It does **not** decode whether Above/Below
is `0.0/1.0`, a reversed pair, an EQ preset index, or a signed offset.

No control was added and the driver never writes `0x96/0x20`. A comment in
`zxr_speaker_tuning()` states the gap. `tests/zxr-v6-pol.sh` asserts that no
plausible guessed name (`Front Center Position`, `Center EQ`, …) appears.
A Windows trace of the Above/Below selection is required first.

---

## 3. PMR1 `0x18b030` bit 4 (PDSNS)

### Decoded Windows behaviour

```
reg = read(0x18b030);
if (PMR1_PDSNS) {
        if (!(reg & 0x10)) reg |= 0x10;
        write(0x18b030, reg);          // SNSP/bit 3 is not touched
} else {
        reg &= ~0x10;
        if (PMR1_SNSP) reg |= 0x08; else reg &= ~0x08;
        write(0x18b030, reg);
}
```

The ZxR INF (`11020033`) sets `PMR1_PDSNS=1` and does not set
`PMR1_SNSP` (`02-inf-registry.md` §3.3, `ctHda.inf:879`). The correct ZxR
action is therefore a read-modify-write of **bit 4 only**. The AE-9's
`0x27` is that board's warm-state value and is not copied.

### Implementation

`creative_zxr_seq.c`:

* `zxr_pmr1()` reads `0x18b030`, rejects the transport's all-ones failed
  read, sets `BIT(4)`, logs
  `ZxR: PMR1 0x18b030 <old> -> <new> (PDSNS)` and writes the result.
* It is called from `zxr_prepare_codec()` **after** the two
  `AC_VERB_SET_CODEC_RESET` writes and the D0 request, before the pin
  configuration is applied. The codec reset is the reason for that order:
  a power-management register written before the reset could be lost.
* There is no module parameter and no mixer control for PMR1.
* The helper is `static` in the ZxR sequence and is called only from
  `zxr_prepare_codec()`, which is only reached from `zxr_bringup()`.
  `creative_ae9_seq.c` / `creative_ae7_seq.c` are unchanged, so the AE-9
  and AE-7 cold-boot PMR1 writes (`0x27` and read-back-as-read) keep their
  existing behaviour. This is a build/static check only; no AE-9 hardware
  run was made.

**Still a hardware fact:** the reset value of `0x18b030` on a ZxR and
whether any other code touches bits 3/4. The log line records the observed
old and new value on every bring-up for the A/B.

---

## 4. Test

`tests/zxr-v6-pol.sh` (mixer/log contract, no PCM, no module reload):

* all six polarity controls exist, are readable BOOLEANs, round-trip
  on/off/off, and report the fresh default `off` with
  `ZXR_EXPECT_FRESH_DEFAULTS=1`;
* a live `Speaker Config` is still present, so the block has its normal
  layout path;
* the four plausible guessed CenterEQ names are absent;
* the newest `ZxR: PMR1 0x18b030` log line is parsed and bit 4 must be set;
  a missing line is SKIP (ring buffer rotated or an older module), not a
  false pass;
* no `pmr1`/`pmr1_pdsns` module parameter exists;
* every mixer value it touches is saved and restored on exit.

It passed `bash -n`. It was not executed against a card, because this
session was restricted to build and commit only. On the target:

```sh
./tests/zxr-v6-pol.sh
ZXR_EXPECT_FRESH_DEFAULTS=1 ./tests/zxr-v6-pol.sh   # after a fresh bind
sudo dmesg | grep 'ZxR: PMR1 0x18b030'
```

An audible polarity check still needs a test tone and the 5.1 route; the
mixer round-trip does not prove the DSP payload, which is exactly the
remaining trace listed in §1.

---

## 5. Build

```
make -j$(nproc)
```

Against `7.3.6-200.fc44.x86_64`, GCC. Module
`snd-hda-codec-creative-ae9.ko`, 8,927,056 bytes, SHA-256
`04495acce5d67276614c749fd169a5c094c12132d61c782b3321ab10de64f772`.
`checkpatch.pl --strict` on the diff: 0 errors, 0 warnings, 0 checks.

---

## 6. Files changed

* `creative_zxr_seq.c` — `zxr_pmr1()` and its call in `zxr_prepare_codec()`;
  removes the old “PMR1 is a documented gap” comment.
* `creative_zxr_outfx.c` — polarity state and six controls, their
  `0x96/0x29..0x2e` writes in `zxr_speaker_tuning()`, get/put plumbing, the
  CenterEQ gap comment.
* `tests/zxr-v6-pol.sh` — new contract test.
* `docs/ZXR.md` — status rows and the control/PMR1 paragraphs.
* `CHANGELOG.md` — wave-6 bullet.
* `docs/zxr-v2/findings/14-v6-pol.md` — this file.
