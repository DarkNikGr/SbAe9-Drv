# 04p — Patch A rebase: `z_out_gpio` safe ladder over the R3 remainder

Status: **read-only rebase plus apply/build verification**. No source in
`/home/darknik/work/zxr-final` was modified by this workstream, no QEMU/VM
was started, no module was loaded and no hardware was touched. Every apply
and build ran in a detached `/tmp` worktree.

Basis: branch `sb-refactor`. The task names `4385c88` (R3 remainder); the
branch tip at run time is `1fe477f` (`docs: R3 PASS, S1 GPIO risk and final
gate`). `git diff 4385c88 1fe477f -- cards/ creative_core.c Makefile` is
empty, so the driver source is identical. Only `docs/`, `scripts/` and
`tests/` changed between them.

Input patch: 04o §7.2, `cards/z/z/z_route.c`, sha256
`1e339dcf31c335c21616a80f2fcaa6107f12b8bd8ff2675bd9d1e2889620c0fa`.
Patch B (04o §7.3) is **not applied** here; §4 documents its dependency.

Legend: **[E]** observed (apply/build/`git diff --check`), **[D]** derived
from source, **[?]** needs hardware.

---

## 0. Result

| Item | Result |
|---|---|
| Source base | `4385c88` (R3 remainder); tip `1fe477f` source-identical [E] |
| `cards/z/z/z_route.c` blob at `b289ace` / `4385c88` / `1fe477f` | **identical**, `4c14f1b2b1afa65ed5fed2c2e552b1f151af4a79` [E] |
| Patch A rebased/regenerated | **byte-identical** to 04o §7.2, same sha256 [E] |
| `git apply --check` on clean `4385c88` | **rc 0** [E] |
| `git apply --check` on clean `1fe477f` | **rc 0** [E] |
| apply + clean `make -j4` (A only) | **rc 0**, 0 warnings, `.ko` 9,255,632 B [E] |
| `make W=1` (A only) | **rc 0**, only the pre-existing `ae9_core.c:593` warning [E] |
| `git diff --check` | **rc 0**, no whitespace errors [E] |
| Default `z_out_gpio` | **0**, `0444`, read-only GPIO dump only [E] |
| Modes 1/2/3 | preserved exactly as 04o §5 [E] |
| Pin 1 | never written by `z_select_output()` at any mode [D]/[E] |
| Patch B on the current tree | **rc 1**: `cards/z/z_bringup.c` does not exist [E] |
| Patch B on the historical C6c+C8b base | applies, builds A+B, rc 0 [E] |
| Pin writes from this patch on the current tree | **none**: `z_select_output()` has no caller before C6c+C8b [E] |

---

## 1. The rebase is a no-op, and why

The 04o patch was cut against `b289ace`, before the R3-remainder commit. The
R3 remainder moved ownership of family code and data (`z_core.c`,
`z_cards.c`, `z_fx.c`, `z_pcm.c`, `z_seq.c`, `z.h`) but did not touch
`cards/z/z/z_route.c`. The blob is the same at all three bases:

```text
$ git rev-parse b289ace:cards/z/z/z_route.c \
                 4385c88:cards/z/z/z_route.c \
                 1fe477f:cards/z/z/z_route.c
4c14f1b2b1afa65ed5fed2c2e552b1f151af4a79
4c14f1b2b1afa65ed5fed2c2e552b1f151af4a79
4c14f1b2b1afa65ed5fed2c2e552b1f151af4a79
```

Consequently no hunk lost context and no line offsets had to be rewritten.
Applying A and regenerating the diff at the new base produces the same
bytes:

```text
$ git diff > /tmp/04p-A-rebased.patch
$ sha256sum /tmp/04p-A-rebased.patch /tmp/04o-A.patch
1e339dcf31c335c21616a80f2fcaa6107f12b8bd8ff2675bd9d1e2889620c0fa  /tmp/04p-A-rebased.patch
1e339dcf31c335c21616a80f2fcaa6107f12b8bd8ff2675bd9d1e2889620c0fa  /tmp/04o-A.patch

$ git diff --numstat
184	14	cards/z/z/z_route.c
```

"Rebase" here therefore means **re-verification at the new base**, not a
manual conflict resolution. There is nothing R3-specific in this patch: it
adds a new parameter, new helpers and a new body for `z_select_output()`,
all local to `z_route.c`.

---

## 2. Preserved contract

### 2.1 Parameter

```c
int z_out_gpio;
module_param(z_out_gpio, int, 0444);
MODULE_PARM_DESC(z_out_gpio,
		 "Z output writes: 0 read-only, 1 DAC2PORT, 2 +line-out/mute, 3 +HP amp");
```

- zero-initialised global, so a fresh load is **0** [E];
- `0444`, so it cannot change under a loaded card [E];
- `modinfo` lists it in the built A-only module [E].

### 2.2 Ladder

| `z_out_gpio` | GPIO pins driven | DAC2PORT `0x0d` | Widget `0x0b` / EAPD | Headphones |
|---:|---|---|---|---|
| **0** (default) | none; NID-1 + BAR2 dump only | no | no | read-only return |
| 1 | none | yes | no | skipped (needs 3) |
| 2 | pin 7 only (pin 4 left alone, pin 1 skipped) | yes | `OUT_EN` + EAPD `0x01` | skipped (needs 3) |
| 3 | pin 7 + pin 4 | yes | `OUT_EN` + EAPD `0x01` | `0x0b` off, `0x0f` `OUT_EN|HP_EN` |

This is the 04o §5.1 ladder unchanged. The reason a mode-0/1 load is safe is
structural: the function returns before the GPIO loop and before
`output_valid` can be advertised.

### 2.3 Pin 1 is never driven

Inside the only GPIO loop:

```c
if (ksr && ksr->valid && pin == ksr->pin) {
	dev_info_ratelimited(chip->dev,
		"Z: output pin %u is 192KSR; never driven from output switch\n",
		pin);
	continue;
}
```

`ksr` is `&d->gpio[Z_GPIO_192KSR]` and the Z SE table has
`{ 1, true, 0, false, false, 1 }` (`cards/z/z/z.c`), so the check fires for
pin 1 at every mode. `z_pin1_verified` is still defined (`0444`) for the
later dedicated experiment but is **no longer read by `z_select_output()`**
[E]. The old `!z_pin1_verified` condition is gone.

One assumption is explicit rather than coded: the skip depends on
`ksr->valid`. Do not mark `Z_GPIO_192KSR` invalid in `z_gpio_z`; with an
invalid entry and pin 1 still in `out_pins`, modes 2/3 would fall through to
`z_gpio_level_set()` and drive it. See risk R-A2.

### 2.4 What A deliberately does not do

- It does not set `chip->z.output_valid`. That is patch B's only change.
- It does not call `z_gpio_init()`, does not issue the NID-1
  `0x793/0x794/0x790` discoverability writes, and does not use
  `z_gpio_write()` (which carries logical, inverted states).
- It has no caller on the current tree, so landing it now cannot drive a
  pin even accidentally [E]:

```text
$ grep -rn z_select_output cards/
cards/z/z.h:485:int z_select_output(struct creative_chip *chip, bool speakers);
cards/z/z/z_route.c:406:int z_select_output(struct creative_chip *chip, bool speakers)
```

`cards/z/z_bringup.c` (02q) is the first caller.

---

## 3. Apply/build evidence

### 3.1 Patch A on the current tree

Worktree `/tmp/04p-a` at `1fe477f`; `/tmp/04p-base` at `4385c88` for the
base-specific check.

```text
$ cd /tmp/04p-base && git apply --check /tmp/04o-A.patch
rc 0
$ cd /tmp/04p-a    && git apply --check /tmp/04o-A.patch
rc 0
$ git apply /tmp/04o-A.patch
$ git diff --check
rc 0
$ make clean && make -j4
rc 0
0 lines matching warning|error
snd-hda-codec-creative.ko  9,255,632 bytes
srcversion EF66362EC39D2EBEEA16A0A
```

`make W=1` also returns 0. Its only diagnostic is the pre-existing
`cards/ae/ae9/ae9_core.c:593:57: warning: '%u' directive output may be
truncated`, the same one recorded by 03k and unrelated to this patch.

The built module exposes the new parameter:

```text
$ modinfo -F parm ./snd-hda-codec-creative.ko | grep z_out_gpio
parm: z_out_gpio:Z output writes: 0 read-only, 1 DAC2PORT, 2 +line-out/mute, 3 +HP amp (int)

$ nm -g --defined-only snd-hda-codec-creative.ko | grep z_out_gpio
0000000000000000 B z_out_gpio
```

`B` (BSS) is the expected storage class: the default is 0 without an
initialiser.

### 3.2 Patch A + B on the historical C6c+C8b base (context check)

Patch B cannot run on the current tree (§4), so its hunk was re-checked on
the only published tree that has `cards/z/z_bringup.c`: `1fee56e` plus the
02q canonical patch, sha256
`c9ea8c1591bb46e15a4fa26edabe4a08a9e5903ef07726c3d6934b72fc7163eb`.

Worktree `/tmp/04p-b2`:

```text
$ git apply --check /tmp/opencode/02q/02q-canonical.patch
rc 0
$ git apply /tmp/opencode/02q/02q-canonical.patch
$ git apply --check /tmp/04o-A.patch   # rc 0
$ git apply         /tmp/04o-A.patch
$ git apply --check /tmp/04o-B.patch   # rc 0
$ git apply         /tmp/04o-B.patch
$ git diff --check                     # rc 0
$ make -j4                             # rc 0, 0 warnings
snd-hda-codec-creative.ko  9,303,392 bytes
srcversion 02CE353EDAA45DF868447AD
```

The larger `.ko` is expected: the 02q tree carries C6c+C8b code that this
current tree does not have yet. The point of this run is that **B's context
still matches the `z_bringup.c` that 02q produces**, and A+B compile together.

### 3.3 What was not run

No QEMU, no `modprobe`, no `aplay`, no `amixer`, no `driver_override`. No
Z SE hardware was present or touched.

---

## 4. Patch B dependency: C6c+C8b, and that rebase is still open

### 4.1 The direct blocker

Patch B (04o §7.3, sha256
`1404b61b37547562a4439114664d124e9e8ecee59463d85b3298cc4ff67c32af`)
edits `cards/z/z_bringup.c`. That file is **created by C6c+C8b** and does
not exist on the current tree:

```text
$ test -e cards/z/z_bringup.c -> no
$ git apply --check /tmp/04o-B.patch
error: cards/z/z_bringup.c: No such file or directory
rc 1
```

So B is not a rebase conflict; it is simply unreachable until C6c+C8b lands.

### 4.2 The second, larger blocker: C6c+C8b itself is not over R3

The published 02q canonical patch is based on `1fee56e` plus R3 **data**,
not on the R3 remainder. On `4385c88`/`1fe477f` it rejects in six files:

```text
$ git apply --check /tmp/opencode/02q/02q-canonical.patch
error: patch failed: cards/z/z.h:402
error: patch failed: cards/z/z_cards.c:53
error: patch failed: cards/z/z_core.c:54
error: patch failed: cards/z/z_family.c:9
error: patch failed: cards/z/z_seq.c:1216
error: patch failed: cards/z/zxr/zxr_seq.c:3
rc 1
```

This is the Gate 2 state recorded in `FINAL-GATE.md` §1.2: a re-resolved
combined artifact (`02q-r3r5.patch`) does not exist yet. It must preserve the
R3 ownership moves while adding C6c/C8b; that is a separate workstream, not
part of patch A.

### 4.3 Required order

```text
4385c88 (R3 remainder, committed)
  -> rebased C6c+C8b over R3 remainder   (02q-r3r5, FINAL-GATE Gate 2)
  -> patch A (z_route.c)                 [verified here]
  -> patch B (z_bringup.c)               [re-check after the rebase]
```

B must come after A: B references `z_out_gpio`, which A defines. This is a
compile dependency, not an apply one. On the 02q-only tree, B applies
textually but fails to build:

```text
$ git apply /tmp/04o-B.patch
$ make -j4
cards/z/z_bringup.c:180:32: error: 'z_out_gpio' undeclared
   180 | if (z_hw_stage >= 2 && z_out_gpio >= 2) {
rc 2
```

That corrects 04o §7's wording: B *does* apply without A, but it does not
build. Apply A first regardless.

### 4.4 Why B is not optional

C8b's `z_bringup_minimal()` sets

```c
if (z_hw_stage >= 2) {
	chip->z.output = Z_OUTPUT_SPEAKERS;
	chip->z.output_valid = true;
}
```

With A but not B, a safe `z_hw_stage=2 z_out_gpio=0` load still advertises a
valid output while driving no pin. `z_pcm.c:821` then lets `prepare` through
(`if (!chip->z.output_valid) err = -EIO;`), so `aplay` succeeds and is silent.
That is electrically safe but operationally misleading: the S1 log would say
the route is ready when nothing was driven.

B changes the condition to `z_hw_stage >= 2 && z_out_gpio >= 2` and logs
`z_out_gpio` in the else branch. After B, mode 0/1 keeps `output_valid=false`
and `prepare` returns `-EIO`, which is the honest safe-probe result
(FINAL-GATE §1.3, 04o §5.1).

### 4.5 What to re-verify after C6c+C8b is rebased

The B hunk was verified against 02q's file, but the re-resolved
`02q-r3r5.patch` may shift line numbers or neighbouring code in
`z_bringup.c`. Before shipping B:

```sh
git apply --check /tmp/04o-A.patch
git apply         /tmp/04o-A.patch
git apply --check /tmp/04o-B.patch
git apply         /tmp/04o-B.patch
make -j4
grep -n 'z_hw_stage >= 2 && z_out_gpio >= 2' cards/z/z_bringup.c
```

If the hunk rejects, re-cut B against the new `z_bringup.c` rather than
forcing context. The semantic requirement is only the two-line condition
change plus the `z_out_gpio` value in the warning; it does not depend on
surrounding lines.

---

## 5. Behaviour/documentation delta

A changes the pin-1 message, adds a mode-0 read-only line, and adds the
before/after dumps:

| Before | After (A) |
|---|---|
| `Z: output pin 1 is 192KSR; skipped (set z_pin1_verified=1 after capture)` | `Z: output pin 1 is 192KSR; never driven from output switch` |
| only `Z: output switch ...` at stage 2 | `Z: output switch speakers read-only (z_out_gpio=0), no pin driven` at mode 0 |
| — | `Z: GPIO before output switch: NID-1 dir ... mask ... data ...; BAR2 0x320 ...` |
| — | `Z: GPIO after output switch: ...` for modes 1/2/3 |

Mode 0 returns before the after-dump, so its absence is itself the gate check
(04o §6.2). Mode 1 prints both dumps and must show them byte-identical.

Docs that still quote the old `skipped` string and must be updated when A
lands: `FINAL-GATE.md` §3.1, `05m-zse-matrix.md` (expected dmesg list),
`05s-c8c.md`. No file in `tests/` greps this string, so no test-runner edit
is required by A itself.

The `04o` S1 contract also needs its S1a/S1b rows: at `z_out_gpio=0/1`,
`pcm0p` exists, `pcm0c` is absent, the two Master controls appear, but
`prepare` returns `-EIO` and playback is a SKIP, not a PASS. That is a doc
change in the S1 matrix, not part of these two patches.

---

## 6. Risks and residual issues

| # | Risk | Why it remains | Mitigation |
|---|---|---|---|
| R-A1 | `z_gpio_dump()` reads `BAR2 0x320` even at mode 0, and `creative_ext_readw()` has no NULL check | mode 0 is the default; the dump is the only hardware access | caller is stage-2 bring-up, after `z_bar2_init()` mapped `ext_regs`; if the caller ever moves before BAR2 init, add an `ext_regs` guard to the dump |
| R-A2 | Pin-1 skip depends on `Z_GPIO_192KSR.valid`, not on the pin number | `z_gpio_pin()` would return pin 1 and drive it if the descriptor entry were marked invalid | keep `{ 1, true, ... }` in `z_gpio_z`; a later patch can add an explicit `pin == ksr->pin` guard independent of `valid` |
| R-A3 | A alone leaves `output_valid` true at stage 2 once C8b is present | C8b's condition is `z_hw_stage >= 2` only | ship A and B together, or do not load a C8b tree without B above `z_out_gpio=0`; B is the fix |
| R-A4 | Partial output state if a later write fails | pin 7 is written, then DAC2PORT, then the widget; a DAC2PORT failure returns with pin 7 already at the new level | the failure aborts before `dsp_done=1` and the card is not registered; a subsequent bring-up re-runs the ladder. No automatic rollback of pin 7 |
| R-A5 | Path-1 "success" is a register echo, not a measured pin | `z_gpio_command()` accepts the write when `0x320` echoes it (mask `0x10f`) | 04o U1/U2: after-dump plus scope/multimeter; mode 0 baseline first |
| R-A6 | Headphones at mode 2 are silently skipped | the guard returns 0 before any write | intended; headphones need mode 3. But the caller cannot distinguish "skipped" from "applied" except by the log line |
| R-A7 | Mode 0 still logs a before-dump on every call | `z_gpio_dump()` runs before the `z_out_gpio` gate | currently only one bring-up call; if a mixer control is ever wired to `z_select_output()`, move the dump behind the gate or rate-limit it |
| R-A8 | `z_out_gpio` is a non-static global | matches the existing `z_hw_stage`/`z_pin1_verified` style | no collision in the unity build [E]; if symbols are later namespaced, move all three together |

None of these is a reason to change A during the rebase; they are recorded so
the next patch does not silently rely on the wrong invariant.

---

## 7. Rollback

### 7.1 Source

In an applied tree, reverse order (B first, then A) and rebuild:

```sh
git apply -R /tmp/04o-B.patch
git apply -R /tmp/04o-A.patch
make -j4
```

A-only trees reverse just A. Reverting A restores the **old** behaviour:
`z_select_output()` drives pins 7 and 4 at stage 2 again. Do not use "revert
A" as the safety mechanism on a C8b tree; the safety mechanism is the
`z_out_gpio=0` default that A adds. If A must be removed, remove the output
switch call or keep the module unloaded.

### 7.2 Runtime

`z_out_gpio` is `0444`, so changing it requires a module reload:

```sh
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative z_family=1 z_hw_stage=2 z_out_gpio=0
```

A fresh load is always mode 0 even without any rollback [E].

### 7.3 Worktrees used

`/tmp/04p-a` (A only, `1fe477f`), `/tmp/04p-base` (A-check only,
`4385c88`), `/tmp/04p-b2` (02q+A+B, `1fee56e`), `/tmp/04p-c` (02q+B without
A, build-failure proof). None is the shared checkout.

```sh
git worktree remove --force /tmp/04p-a /tmp/04p-base /tmp/04p-b2 /tmp/04p-c
```

---

## 8. Reproduce

```sh
cd /home/darknik/work/zxr-final

# 1. extract A from 04o (the block hashes to 1e339dcf...)
python3 - <<'EOF'
import pathlib, re
s = pathlib.Path("docs/dev/reverse/04o-s1-gpio-risk.md").read_text()
b = re.findall(r"^```diff\n(diff --git .*?)^```$", s, re.S | re.M)
pathlib.Path("/tmp/04o-A.patch").write_text(b[0])
EOF
sha256sum /tmp/04o-A.patch   # 1e339dcf31c3...

# 2. fresh worktree at the R3 remainder (or the docs tip)
git worktree add --detach /tmp/04p-repro 4385c88
cd /tmp/04p-repro

# 3. apply + whitespace check + build
git apply --check /tmp/04o-A.patch
git apply         /tmp/04o-A.patch
git diff --check
make clean && make -j4

# 4. confirm the contract
grep -n "z_out_gpio" cards/z/z/z_route.c
sed -n '/^int z_select_output/,/^}/p' cards/z/z/z_route.c
modinfo -F parm ./snd-hda-codec-creative.ko | grep z_out_gpio
```

Expected: rc 0 at every step, no warning in the build log, parameter present
with default 0, pin 1 skipped unconditionally.

---

## 9. Sources

- `docs/dev/reverse/04o-s1-gpio-risk.md` §5 (ladder), §7.1-7.4 (patch A/B,
  rollback).
- `docs/dev/reverse/03k-r3-over-r5.md` (R3 remainder base; `z_route.c`
  untouched).
- `docs/dev/reverse/02q-c6c-c8b-over-r3r5.md` (C6c+C8b; `z_bringup_minimal`)
  and `/tmp/opencode/02q/02q-canonical.patch`.
- `docs/dev/reverse/FINAL-GATE.md` §1.2 (02q not over R3), §1.3 (S1 GPIO
  decision), §3.1 (expected dmesg).
- Source: `cards/z/z/z_route.c` (patched: `z_out_gpio` 46, `z_gpio_std_get`
  268, `z_gpio_pin` 281, `z_gpio_level_set` 298, `z_gpio_dump` 323,
  `z_select_output` 406), `cards/z/z/z.c` (`z_gpio_z`), `cards/z/z_cards.c`
  (`out_pins`, `out_spk`, `out_hp`, DAC2PORT), `cards/z/zxr/zxr_core.c`
  (`z_gpio_command`, mask `0x10f`), `cards/z/z_pcm.c:821`
  (`output_valid` -> `-EIO`), `cards/z/z_bringup.c` (02q only).
