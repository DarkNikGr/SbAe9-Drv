# 01ac — ZxR Direct relay/mute/EQ A/B harness

Status: new host A/B aid, 2026-12-07. Verified with `--dry-run` only at
HEAD `bc30ad6` (branch `sb-refactor`; the task packet named `6f86c3f`,
which is the parent of the docs-only commit `bc30ad6`). While this task was
running, other workstreams merged the driver fix branch (`2580b55 Merge
fix/sb-zxr`) and continued committing (`bd4043a`, then `f6a7367` at the
time of this record); the dry run was re-run at the then-current HEAD and
still returns 0. Those commits are docs/tests changes and do not alter the
harness. The two files added for this task are:

- `tests/zxr-ab-direct.sh`
- `docs/dev/reverse/01ac-ab-direct-harness.md` (this page)

No driver source was edited, no module was loaded or unloaded, no `--run`
was executed, no audio was played, and no QEMU/VM was started. The harness
is deliberately separate from the build gate in
[01ab-build-identity-gate.md](01ab-build-identity-gate.md): 01ab proves
*which* build is loaded; this page proves *what that build does* to the
Direct relay, the Direct mute and the headphones EQ path.

## 1. Why this harness exists

The 3xHelix review found four ZxR behavior defects in the Direct/relay/
mute/EQ area. The fixes are the `fix/sb-zxr` commits, merged into this tree
by `2580b55` while this page was being written. The harness does **not**
assume which side is checked out: the operator names the expected build
with `--srcversion`, and the same script is run once against the original
module and once against the fixed module. The relevant fix commits are:

| Review finding | Fix commit | What changes |
| --- | --- | --- |
| 1. Direct relay never re-driven on Direct→Speakers/Headphones | `cc28a09` | `z_output_put()` no longer overwrites `zxr.direct_hp` before `z_apply_output()`, so the new output sees the old Direct pin |
| 2. Master Playback Switch does not mute Direct | `3f1cae4` | `z_direct_mute_sync()` parks the Direct analog pin when the Master switch is off |
| 3. Direct entry trusts a failed previous output | `cc28a09` | `z_apply_output(..., previous_valid)` treats an invalid previous output as “relay not proven”, so it re-drives |
| 4. Speaker EQ sent on Headphones | `7c4c3e2` | `z_outfx_apply()` gates 0x96/0x1f on `speakers`; `zxr_setup_headphones()` drops its unconditional bypass write |

The harness maps findings 1, 2 and 4 to the four requested steps. Finding 3
is the same `previous_valid`/relay path as finding 1, but its failure case
(an output that did not come up) cannot be induced without fault injection;
§7 states that limit explicitly. The steps are:

| Step | Transition / action | Finding under test |
| --- | --- | --- |
| A | Direct with Direct Output=Speakers → Output Select=Headphones | 1 (and the normal path of 3) |
| B | Direct with Direct Output=Headphones → Output Select=Speakers | 1 (and the normal path of 3) |
| C | Direct with Direct Output=Headphones → Master Playback Switch off | 2 |
| D | Headphones → Speaker EQ Switch on | 4 |

## 2. Safety model

The default mode is `--dry-run`. It prints every command the live run would
execute and writes nothing: no mixer value, no tracefs file, no audio, no
temporary artifact.

`--run` writes only these five mixer controls:

- `Output Select`
- `Direct Output`
- `Master Playback Switch`
- `Master Playback Volume`
- `Speaker EQ Switch`

It saves all five before the first write and restores them from the `EXIT`
trap. It never opens a PCM, never starts `aplay`/`arecord`, never loads or
unloads a module, never edits a source file, and never uses a VM. The
optional tracefs kprobes are observations of two driver functions; they are
removed at exit and do not change driver state.

`--run` refuses unless the loaded module's `srcversion` is the build the
operator named, or the operator explicitly accepts an unverified build:

```sh
# Compare: refuse on mismatch (exit 3).
sudo tests/zxr-ab-direct.sh --run --srcversion "$(cat /sys/module/snd_hda_codec_creative/srcversion)"

# Print and proceed explicitly on any build.
sudo tests/zxr-ab-direct.sh --run --allow-any-build
```

With neither option, the harness prints the loaded `srcversion` and refuses
with exit 3. This keeps an “A/B” from silently comparing the same build
twice or attributing a fixed-build result to the original.

## 3. Usage

```sh
cd /home/darknik/work/zxr-final

tests/zxr-ab-direct.sh                    # dry run, safe, default
tests/zxr-ab-direct.sh --dry-run          # same
tests/zxr-ab-direct.sh --dry-run --no-trace --srcversion HEX --out /tmp/opencode/ab-plan

sudo tests/zxr-ab-direct.sh --run --srcversion "$(cat /sys/module/snd_hda_codec_creative/srcversion)"
sudo tests/zxr-ab-direct.sh --run --allow-any-build --no-trace
sudo tests/zxr-ab-direct.sh --run --srcversion HEX --out /tmp/opencode/ab-fixed
tests/zxr-ab-direct.sh --help
```

| Flag | Effect |
| --- | --- |
| `--dry-run` | Default. Print the exact planned sequence; write nothing. |
| `--run` | Perform the four steps against the real card, then restore. |
| `--srcversion HEX` | Require the loaded `snd_hda_codec_creative` `srcversion` to equal `HEX` (case-insensitive). Mismatch is a refusal. |
| `--allow-any-build` | Print the loaded `srcversion` and allow `--run` without a comparison. |
| `--no-trace` | Do not arm the optional tracefs kprobes; A/B relay and D EQ-write expectations become INFO. |
| `--out DIR` | Write artifacts to `DIR` instead of a fresh `mktemp -d`. |
| `--card NAME` | Card id, default `ZxR` (also `ZXR_CARD_ID`). |
| `-h`, `--help` | Usage. |

Environment: `ZXR_CARD_ID` (card name), `ZXR_AB_TMPDIR` (base for the
temporary artifact directory, default `/tmp/opencode`).

Exit codes:

| Code | Meaning |
| ---: | --- |
| 0 | The run completed (dry run, or `--run` with the five restored controls confirmed). Expectations may still include FAIL. |
| 2 | Usage error. |
| 3 | Refusal: wrong/unknown build, card or control missing, or the original state could not be saved. |
| 4 | The run completed but the saved mixer state could not be confirmed after restore; check the artifacts. |

Expectations are reported, not enforced. A completed A/B run exits 0 even
when Step A/B/C/D print `[FAIL]`, because the purpose is to compare two
builds by eye and by artifact diff, not to gate a tree.

## 4. What the harness captures

For every “before” and “after” checkpoint it writes:

- `amixer -c ZxR contents` → `<label>.contents`, with a SHA-256 digest.
- `amixer cget` of the five controls → `<label>.cget` (enums also get
  `amixer sget`, so the selected item name is readable).
- The driver debugfs `state` (mode `0400`) → `<label>.state`, with a
  SHA-256 digest and the counter-bearing lines
  (`state:`, `codecs:`, `optical:`, `DBpro:`) echoed to the console.
- Debugfs `route` if that file exists → `<label>.route`. The ZxR debugfs
  at this HEAD exposes `state`, `jack`, `cmd` and `playback_stream_format`;
  it does not expose a `route` file, so this line is normally absent.
- Optional tracefs probe output → `<label>.trace` (see below).

The debugfs pin readback is the main “hardware” readback available without
touching the vendor DSP:

```text
state: up, output Headphones, pb fmt 0x0000 nid 0x00, cap fmt 0x0000, WUH fmt 0x0000
  cad1 nid 0x0b front out      pwr 0x00 D0 ctl 0x00000000 ...
  cad1 nid 0x10 ACM hp/C-LFE   pwr 0x00 D0 ctl 0x000000c0 ...
```

`ctl` is the pin widget control: `0x40` is `AC_PINCTL_OUT_EN`, `0x80` is
`AC_PINCTL_HP_EN`. The ACM headphone pin active is therefore `0xc0`; off
is `0x00`. These bits are what Steps A/B/C evaluate.

### Optional tracefs evidence

ALSA and debugfs cannot show a GPIO command or a DSP parameter write. When
`--run` is root and tracefs is writable, the harness arms two kprobes for
the duration of one action:

| Probe | Function | Captured argument | Used for |
| --- | --- | --- | --- |
| `zxr_ab_gpio` | `z_gpio_command(chip, cmd)` | `cmd=%si:x16` | Step A/B relay sequence |
| `zxr_ab_scp` | `creative_dsp_scp_send(chip, hdr, data, count)` | `hdr=%si:x32` | Step D 0x96/0x1f write |

The SCP header encodes module and request as in `z_scp()`:
`hdr = module | (0x20 << 8) | (request << 17) | BIT(27)`. The harness
counts headers with `module == 0x96` and `request == 0x1f`; a fixed build
produces 0, the original produces 1.

If tracefs is unavailable (not root, `CONFIG_KPROBE_EVENTS` disabled,
lockdown, or an enable failure), the corresponding expectation is printed
as `[INFO]` with a manual-check note; it is not a failure. The probe
instance is `zxr_ab` under the tracefs mount's `instances/` directory
(`/sys/kernel/tracing` or `/sys/kernel/debug/tracing`, whichever is
writable), and both the instance and the probe definitions are removed by
the exit trap.

## 5. The four steps in detail

The setup writes at the start of each step are canonical, so the dry run
and the live run perform the same visible sequence regardless of the
starting state.

### Step A — Direct (Speakers) → Output Select Headphones

Setup: `Output Select=Speakers`, `Output Select=Direct Stereo`,
`Direct Output=Speakers`. The card is now in Direct with the speaker-side
pin selected.

Action: `Output Select=Headphones`.

Fixed behavior: `z_apply_output()` runs while `chip->z.output` is still
`Direct Stereo` and `zxr.direct_hp` is still false (Speakers), so
`zxr_setup_headphones()` computes `same_relay=false` and sends the
headphone relay/DAC2PORT sequence: `z_gpio_command(0x002)`,
`z_gpio_command(0x103)`, `z_gpio_command(0x105)` and DSP parameter
`0x0d=0x21`.

Original behavior: `zxr.direct_hp` was already overwritten to true before
`z_apply_output()`, so `same_relay=true`; the relay and DAC2PORT are
skipped even though the analog path was the speaker side.

Readback in both builds: `Output Select=Headphones`, `Direct Output` reads
`Headphones` (the post-update value), debugfs `output Headphones`, ACM HP
pin `ctl 0xc0`, front pin off. **The pin readback alone does not
distinguish the builds**, because `zxr_setup_headphones()` always opens
the ACM pin at the end; the skipped part is the relay/DAC2PORT switch.
The GPIO trace is the discriminator, and the audible relay click is the
final manual confirmation.

PASS/FAIL: `[PASS]` if the GPIO trace contains 0x002 and 0x105; `[FAIL]`
if the trace is present and they are missing (the original result);
`[INFO]` if tracefs was unavailable.

### Step B — Direct (Headphones) → Output Select Speakers

Setup: `Output Select=Headphones`, `Output Select=Direct Stereo`,
`Direct Output=Headphones`.

Action: `Output Select=Speakers`.

Fixed behavior: `zxr_setup_speakers()` runs with the old Direct pin still
set to Headphones, computes `same_relay=false`, and sends the speaker
relay/DAC2PORT sequence: `z_gpio_command(0x005)`,
`z_gpio_command(0x103)`, `z_gpio_command(0x102)` and DSP parameter
`0x0d=0x24`.

Original behavior: `zxr.direct_hp` was overwritten to false first, so
`same_relay=true`; the relay and DAC2PORT are skipped.

Readback in both builds: `Output Select=Speakers`, `Direct Output=Speakers`,
debugfs `output Speakers`, front pin `ctl 0x40`, ACM HP pin off. Again the
GPIO trace is the discriminator; the front pin is opened by
`z_enable_speaker_pins()` in both builds.

PASS/FAIL: `[PASS]` if the GPIO trace contains 0x005 and 0x102; `[FAIL]`
if missing; `[INFO]` without tracefs.

### Step C — Master mute while in Direct (Headphones)

Setup: `Output Select=Headphones`, `Output Select=Direct Stereo`,
`Direct Output=Headphones`, `Master Playback Switch=on`.

Action: `Master Playback Switch=off`.

Fixed behavior: `z_master_switch_put()` calls `z_direct_mute_sync()`,
which sees `output == Direct Stereo` and `z.muted == true` and calls
`z_set_output_pin(zxr_direct_pin(chip), 0)`. For Direct-on-Headphones that
is the ACM HP pin, so debugfs `ctl` changes from `0xc0` to `0x00`.

Original behavior: the switch only re-sends the DAC amp mute through
`z_set_volume()`. The Direct path uses converter 0x06, whose analog pin is
not in that mute path, so the ACM HP pin stays `ctl 0xc0` and audio can
still reach the headphones.

The stored `Master Playback Volume` is not changed by the switch. The
harness then unmutes again and checks that the Direct pin reopens (`ctl`
returns to `0xc0` on the fixed build).

PASS/FAIL: `[PASS]` if the switch reads off, the state still says
`Direct Stereo`, and the ACM pin `ctl` has `OUT_EN`/`HP_EN` clear;
`[FAIL]` if the pin stays active (the original result). No tracefs is
needed for this step: debugfs pin `ctl` is the evidence.

### Step D — Speaker EQ Switch on Headphones

Setup: `Output Select=Headphones`, `Speaker EQ Switch=off`.

Action: `Speaker EQ Switch=on`.

Fixed behavior: `z_outfx_apply()` is called with `speakers=false`; the
0x96/0x1f branch is gated by `speakers &&`, and the unconditional
0x96/0x1f write in `zxr_setup_headphones()` has been removed. The requested
speaker-EQ value is stored for the next Speakers selection, but no DSP
write is issued on the headphones path.

Original behavior: the `old->speaker_eq != next->speaker_eq` branch is not
gated by the output, so the original sends one `0x96/0x1f = 0x3f800000`
write even though no speakers block is active.

Readback in both builds: `Speaker EQ Switch=on`, `Output Select=Headphones`,
ACM HP pin `ctl` unchanged. The ALSA readback therefore cannot prove the
finding; the SCP trace is the evidence. `[PASS]` means 0 matching
0x96/0x1f headers; `[FAIL]` reports the count (the original result);
`[INFO]` without tracefs.

## 6. Restore contract

Before the first live write, the harness saves:

```text
Output Select, Direct Output, Master Playback Switch,
Master Playback Volume, Speaker EQ Switch
```

The exit trap restores in this order:

```sh
amixer cset name='Output Select' 'Direct Stereo'      # make Direct Output writable
amixer cset name='Direct Output' "$saved_direct"
amixer cset name='Output Select' "$saved_output"
amixer cset name='Direct Output' "$saved_direct"      # best effort, see below
amixer cset name='Master Playback Volume' -- "$saved_volume"
amixer cset name='Master Playback Switch' "$saved_switch"
amixer cset name='Speaker EQ Switch' "$saved_eq"
```

Entering Direct once is needed for the original driver, whose `Direct
Output` put returns `-EBUSY` outside Direct (review finding 7). Leaving
Direct makes both drivers point `Direct Output` at the output just
selected, so the harness repeats the `Direct Output` set after the output
restore. The fixed driver stores that value (it accepts the control outside
Direct); the original driver refuses it, which is harmless because its
saved pair is always consistent. The same sequence also works when the
saved output is already `Direct Stereo`.
After restoring, the harness reads all five controls back and compares them
with the saved values. A mismatch is a `[FAIL]` and makes the run exit 4.
The `amixer contents` digest is compared with the preflight digest as an
additional check; a difference there is `[INFO]`, not a failure, because
PipeWire or another client may have changed an unrelated control during
the run.

## 7. Running the actual A/B

This page does not instruct the harness to install or reload a module; that
is an operator step outside the harness. Use the build-identity gate to
prove which module is loaded, record its `srcversion`, then run the harness
with that exact value. At the time of writing, the host still had the
pre-merge module loaded (`srcversion 2225EF9B95AD76B3D3075A1`), while the
checkout already contained the merged fix (`2580b55`). The loaded value,
not the checkout state, decides what a run is measuring.

```sh
# Record the original build's identity before changing anything.
ORIG_SRC=$(cat /sys/module/snd_hda_codec_creative/srcversion)
sudo tests/zxr-ab-direct.sh --run \
    --srcversion "$ORIG_SRC" \
    --out /tmp/opencode/ab-original

# Install/reload the fixed build in the usual way (not done by the harness),
# confirm identity with tests/z-build-identity.sh, then record the new value.
FIXED_SRC=$(cat /sys/module/snd_hda_codec_creative/srcversion)
[ "$FIXED_SRC" != "$ORIG_SRC" ] || { echo "still the same build"; exit 1; }
sudo tests/zxr-ab-direct.sh --run \
    --srcversion "$FIXED_SRC" \
    --out /tmp/opencode/ab-fixed
```

Expected difference table:

| Check | Original | Fixed |
| --- | --- | --- |
| A: `[A-gpio.trace]` has 0x002 and 0x105 | no → FAIL | yes → PASS |
| B: `[B-gpio.trace]` has 0x005 and 0x102 | no → FAIL | yes → PASS |
| C: ACM pin `ctl` after mute | `0xc0` → FAIL | `0x00` → PASS |
| D: 0x96/0x1f SET count | 1 → FAIL | 0 → PASS |
| A/B pin/output readback | same | same |
| C Volume readback | unchanged | unchanged |
| D EQ readback | on | on |

Compare the artifacts directly:

```sh
diff -u /tmp/opencode/ab-original/A-before.cget /tmp/opencode/ab-fixed/A-before.cget
diff -u /tmp/opencode/ab-original/A-after.state  /tmp/opencode/ab-fixed/A-after.state
wc -l /tmp/opencode/ab-original/A-gpio.trace /tmp/opencode/ab-fixed/A-gpio.trace
grep -h '^\s*\[' /tmp/opencode/ab-original/run.log   # if you saved the console
```

If tracefs is blocked, Steps A, B and D print `[INFO]` in both runs. Step C
still discriminates through debugfs, and A/B still require the manual
relay-click check. That is a weaker A/B, not a failed harness.

### Finding 3 (failed previous output)

Finding 3 is “Direct entry trusts a failed previous output”. The fixed code
threads `previous_valid` into `z_apply_output()` so an invalid previous
output forces the relay path. The harness does not inject a verb failure or
force `output_valid=false`; doing so would require fault injection into the
live driver, which is outside the stated safety boundary. Steps A/B
exercise the same `previous_valid`/relay path on the normal (valid) path,
and every `state` capture includes the driver's `(invalid)` marker if it
appears, so an operator who reaches that state by other means can still see
it in the artifacts. The failure-injection case remains an explicit gap.

## 8. Dry-run verification record

Only `--dry-run` was used for verification. No `--run` was executed and no
mixer value was written.

```text
$ bash -n tests/zxr-ab-direct.sh
$ echo $?
0

$ tests/zxr-ab-direct.sh --dry-run
ZxR Direct relay/mute/EQ A/B harness (DRY RUN)
  card:       ZxR
  expected:   <not checked in dry run>
  artifacts:  /tmp/opencode/zxr-ab-dry-run (would be created on --run)
  trace:      best-effort kprobes

== Preflight (nothing is written in a dry run) ==
    $ amixer -c ZxR cget name=Direct\ Output
    $ amixer -c ZxR cget name=Output\ Select
    $ amixer -c ZxR cget name=Master\ Playback\ Switch
    $ amixer -c ZxR cget name=Master\ Playback\ Volume
    $ amixer -c ZxR cget name=Speaker\ EQ\ Switch
    $ cat /sys/module/snd_hda_codec_creative/srcversion
  build gate: compare the loaded srcversion with '<none>'
  no --srcversion: --run would refuse unless --allow-any-build is given
    $ cat /sys/kernel/debug/PCI_NAME/state
    $ cat /sys/kernel/debug/PCI_NAME/route
  debugfs path is resolved from /sys/class/sound/card*/device
  save the five original values; restore them in the EXIT trap
    $ echo 0 > /sys/kernel/tracing/tracing_on
    $ echo p:zxr_ab_gpio\ z_gpio_command\ cmd=%si:x16 >> /sys/kernel/tracing/kprobe_events
    $ echo p:zxr_ab_scp\ creative_dsp_scp_send\ hdr=%si:x32 >> /sys/kernel/tracing/kprobe_events
    $ mkdir -p /sys/kernel/tracing/instances/zxr_ab
    $ echo 1 > .../instances/zxr_ab/events/kprobes/zxr_ab_gpio/enable
    $ echo 1 > .../instances/zxr_ab/events/kprobes/zxr_ab_scp/enable
  trace: would count relay GPIO commands and 0x96/0x1f DSP writes

== Step A - Direct (Speakers) -> Output Select Headphones ==
  fixed: leaving Direct re-drives the headphone relay; original: skips it
    $ amixer -c ZxR cset name=Output\ Select Speakers
    $ amixer -c ZxR cset name=Output\ Select Direct\ Stereo
    $ amixer -c ZxR cset name=Direct\ Output Speakers
    $ amixer -c ZxR contents > /tmp/opencode/zxr-ab-dry-run/A-before.contents
    ...
    $ amixer -c ZxR cset name=Output\ Select Headphones
    ...
  expect fixed: z_gpio_command 0x002,0x103,0x105 present; original: none
  manual: listen for the headphone relay click

== Step C - Master mute while in Direct (Headphones) ==
  fixed: parks the Direct analog pin; original: only the DAC amp mute, wrong path
    ...
    $ amixer -c ZxR cset name=Master\ Playback\ Switch off
    ...
  expect: Master Playback Switch=off; state output Direct Stereo
  expect fixed: ACM HP pin ctl loses OUT_EN/HP_EN; original: pin stays active
  expect: Master Playback Volume readback unchanged

== Step D - Speaker EQ Switch on Headphones ==
  fixed: no 0x96/0x1f write on the headphones path; original: sends it
    ...
    $ amixer -c ZxR cset name=Speaker\ EQ\ Switch on
    ...
  expect fixed: 0 x 0x96/0x1f DSP writes; original: 1 x 0x96/0x1f

== Restore original mixer state (planned) ==
    $ amixer -c ZxR cset name=Output\ Select Direct\ Stereo
    $ amixer -c ZxR cset name=Direct\ Output \<saved\ Direct\ Output\>
    ...
  then read the five controls back and compare with the preflight snapshot

Summary: PASS=0 FAIL=0 INFO=0 (dry run)
RESULT: DRY RUN COMPLETE - 0 mixer writes, 0 tracefs writes, 0 audio
```

The exact full output is reproducible with
`tests/zxr-ab-direct.sh --dry-run`; the excerpt above trims repeated capture
blocks and abbreviates long paths only. `--dry-run --no-trace` prints the
same plan without any `tracing_on`/kprobe lines, and `--help`, an unknown
flag and a missing `--srcversion` value return 0, 2 and 2 respectively.

The same checks were repeated after the concurrent merge at the
then-current HEADs (`bd4043a`, `f6a7367`): `bash -n` 0, `--dry-run` 0,
`--dry-run --no-trace` 0, `--help` 0. No `--run` was executed at any HEAD.

Script identity at the time of this record:

```text
$ ls -l tests/zxr-ab-direct.sh
-rwxr-xr-x. 1 darknik darknik 35607 ...
$ sha256sum tests/zxr-ab-direct.sh
939c45c739b81772e6577436783df69f54a3acd1207a427f0214c0bb05699baf
$ bash -n tests/zxr-ab-direct.sh
$ echo $?
0
```

## 9. Limits

1. **GPIO/relay state cannot be read back directly.** There is no sysfs or
   debugfs register for the relay GPIO lines or the ZXR_GPIO_CTL echo. The
   harness reports the pin widget `ctl` and, when possible, the
   `z_gpio_command()` calls. It cannot prove the relay contact actually
   moved; that remains the audible click check.
2. **The pin readback does not distinguish A/B.** `zxr_setup_headphones()`
   always opens the ACM pin and `z_enable_speaker_pins()` always opens the
   front pin in both builds. The skipped relay/DAC2PORT write is visible
   only in the GPIO trace (or by ear).
3. **No SCP write counter exists in debugfs at this HEAD.** Debugfs `state`
   exposes stream/optical/DBpro counters, not DSP parameter writes. Step D
   depends on the optional `creative_dsp_scp_send` kprobe; without tracefs
   it is INFO, not a proof.
4. **Tracefs may be unavailable.** `--run` may be non-root (mixer may still
   be writable through the audio group) but debugfs `state` is mode `0400`
   and tracefs is root-only. Lockdown or a kernel without
   `CONFIG_KPROBE_EVENTS` also blocks the probes. The harness degrades to
   INFO, and the operator should fall back to the audible check.
5. **No audio is played.** The harness proves control/relay/mute/DSP-write
   behavior, not that the DAC stream reaches a speaker or that a 192 kHz
   Direct stream is intact. Those are separate playback tests.
6. **No fault injection.** Finding 3's “failed previous output” case is not
   forced; see §7. The normal `previous_valid` path is exercised by A/B.
7. **Expectations are not enforced.** A run with all four FAILs still exits
   0 if it completed and restored. That is intentional for a manual A/B
   aid; use the build-identity gate and the test suite for enforcement.
8. **Concurrent clients.** PipeWire/PulseAudio or a desktop mixer can change
   the same controls during a run. The five restored controls are checked
   strictly; the whole-`contents` digest is only INFO when it differs. A
   client holding a Direct stream above 96 kHz can make `Output Select`
   return `-EBUSY`; stop playback before an A/B so the steps are clean.
9. **Artifact ownership.** With `sudo`, the `--out` artifacts are root-owned.
   That is a convenience issue, not a state issue.

## 10. Verdict

The harness is a safe, repeatable host A/B aid for review items 1, 2 and 4,
and for the normal path of item 3. It defaults to a no-write dry run,
refuses an unverified build, captures the exact mixer/debugfs state around
each transition, uses optional tracefs probes for the two facts userspace
cannot read back, and restores the five controls it touches. Its weak
points are stated rather than hidden: relay contact and audible output are
manual, and the failed-previous-output case is not fault-injected.
