# 04j — integration order: C6c then C8b

Status: read-only integration plan, verified in temporary worktrees. No
source in `/home/darknik/work/zxr-final` was modified; no QEMU/VM or
hardware was run.

Inputs:

- **C6c**: `01l-c6c.md` (final Z sequence split, patch in §1).
- **C8b**: `04i-c8b.md` (Z SE bring-up, PCM 0, Master controls; patch in
  §12).
- **C7b/C7c**: `03h-c7bc-rebased.md`, landed as `5b840f3` (`z: move
  jack/output/debugfs/controls into z_core.c (C7b/C7c)`). At read time it
  was still uncommitted in the shared checkout (`cards/z/z_core.c`,
  `cards/z/zxr/zxr_core.c` modified); the committed source is the same.

Head at the time of writing: `3cde4f2` (`test: add the Z-family naming
audit`). `5b840f3..3cde4f2` adds only docs/tests, so the source tree used
for this integration is still the C7b/C7c source (`5b840f3`).

## 1. Result

| Check | Result |
|---|---|
| C6c on clean `9424d73` | **apply `0`, build `0`** |
| C6c on `5b840f3` (C7b/C7c) | one patch-context hunk + two build/cleanup fixes; after resolution **build `0`** |
| C8b on clean `9424d73` + C6c | one `z.h` context hunk; after resolution **build `0`** |
| C8b on `5b840f3` + C6c | one `z.h` context hunk; after resolution **build `0`** |
| `git diff --check` after integration | `0` after trimming C6c's trailing blank line |
| ZxR source behavior | no semantic change beyond C6c/C7b/C7c; hardware acceptance still required |
| Z SE S1 | **not run**; expected PCM 0 playback only + Master Volume/Switch |

Recommended landing order:

```text
C7b/C7c base (5b840f3)  ->  C6c  ->  C8b
```

C6c first is deliberate: it finalizes the sequence API (`seq_hw`/`seq_ops`,
`zxr_*` hooks) and the card sequence table. C8b then adds the Z SE bring-up
on top of that shape. Applying C8b first also builds, but the C6c rebase is
less obvious and the C7b/C7c static-forward-declaration clash is easier to
reason about after C6c is settled.

## 2. Step 0 — choose the C7b/C7c base

C7b/C7c has landed as `5b840f3`; `3cde4f2` only adds docs/tests. Use
`5b840f3` (or the current HEAD, whose source is identical) as the base.
Do **not** apply C6c/C8b on top of dirty C7b/C7c files without a
recoverable point.

Recommended worktree:

```sh
cd /home/darknik/work/zxr-final
git worktree add --detach /tmp/integ 5b840f3
cd /tmp/integ
```

If integrating the original uncommitted state instead, checkpoint it first:

```sh
git switch -c c7bc-checkpoint
git add cards/z/z_core.c cards/z/zxr/zxr_core.c
git commit -m "z: move C7b/C7c core into cards/z/z_core.c (03h)"
```

or copy the two files to a worktree as was done for this verification.

Never mix the C7b/C7c dirty files with a partial C6c/C8b application in the
main tree. The rest of this document assumes the C7b/C7c tree above.

## 3. Step 1 — C6c first

### 3.1 Clean-base sanity check

On a clean `9424d73` worktree:

```sh
git worktree add --detach /tmp/c6c-clean 9424d73
cd /tmp/c6c-clean
# extract the 01l §1 diff into /tmp/c6c.patch
git apply --check /tmp/c6c.patch     # rc 0
git apply /tmp/c6c.patch
make -j4                            # rc 0
```

This establishes that C6c itself is sound before adding C7b/C7c on top of
the analysis.

### 3.2 Apply on the C7b/C7c tree

```sh
cd /tmp/integ
git apply --check /tmp/c6c.patch
```

Observed on `5b840f3` (C7b/C7c):

- z.h, z_cards.c, zxr.h, z_seq.c, zxr_seq.c hunks apply cleanly.
- the single `zxr_core.c` hunk fails on context only: C7b/C7c left one blank
  line where C6c expects two.

Resolution: apply the C6c hunk's one-line change manually.

```diff
--- a/cards/z/zxr/zxr_core.c
+++ b/cards/z/zxr/zxr_core.c
@@
-static int zxr_gpio_command(struct creative_chip *chip, u16 command)
+int zxr_gpio_command(struct creative_chip *chip, u16 command)
```

Then remove any `.rej`:

```sh
rm -f cards/z/zxr/zxr_core.c.rej
```

### 3.3 C6c build conflict in `z_core.c`

C6c makes these functions non-static and declares them in `zxr.h`:

- `zxr_mute_pins`
- `zxr_set_dsp_playback_ref`
- `zxr_setup_output`
- `zxr_direct_clock`
- `zxr_direct_route`

C7b/C7c's `z_core.c` still has file-scope `static` forward declarations for
them. After C6c the compiler reports:

```text
error: static declaration of 'zxr_mute_pins' follows non-static declaration
error: static declaration of 'zxr_set_dsp_playback_ref' follows non-static declaration
error: static declaration of 'zxr_setup_output' follows non-static declaration
error: static declaration of 'zxr_direct_clock' follows non-static declaration
error: static declaration of 'zxr_direct_route' follows non-static declaration
```

Resolution: delete those five `static` declarations from the forward-
declaration block in `cards/z/z_core.c`. Do not delete the other static
declarations (`zxr_direct_pin`, `zxr_set_output_pin`, `zxr_scp`,
`zxr_monitor_*`, `zxr_stop_playback_route`, `zxr_select_*`, `zxr_wake_node`,
`zxr_set_mic_boost`, `zxr_set_capture`, `zxr_outfx_*`, `zxr_line_in_*`).
The five now-live functions are already declared by `zxr.h`, which
`z_core.c` sees through `creative.h`.

### 3.4 C6c cleanup: trailing blank line

C6c's removal of the old `zxr_seq.c` tail leaves an extra blank line at EOF,
which `git diff --check` reports:

```text
cards/z/zxr/zxr_seq.c:561: new blank line at EOF.
```

Trim it:

```sh
python3 - <<'EOF'
from pathlib import Path
p = Path("cards/z/zxr/zxr_seq.c")
p.write_text(p.read_text().rstrip("\n") + "\n")
EOF
```

### 3.5 C6c gate

```sh
make -j4
git diff --check
```

Expected: build `0`; diff-check `0`. C6c's own ZxR gate remains the one in
01l §3 (type verbs, codec identify, PMR1, DBpro, PCM profile untouched).
Do not proceed to C8b until this build is clean.

## 4. Step 2 — C8b on top of C6c

```sh
cd /tmp/integ
git apply --check /tmp/c8b.patch
```

On C6c+C7b/C7c, every C8b hunk applies cleanly **except the `z.h`
prototype hunk**. C6c moved `z_pcm_init_base()` / `z_pcm_profile()` below
the new `z_seq_hw()` inline helpers, so C8b's expected context is no longer
contiguous.

Resolution: insert the five C8b prototypes once, after the `z_stream_hw()`
inline and before `z_pcm_init_base()`:

```diff
--- a/cards/z/z.h
+++ b/cards/z/z.h
@@
 	return hw ? hw->streams[stream] : 0xff;
 }
+
 int z_pcm_init_base(struct creative_chip *chip);
 const struct z_pcm_profile *z_pcm_profile(const struct creative_chip *chip);
+int z_hda_start(struct creative_chip *chip);
+int z_identify_codec(struct creative_chip *chip, u32 ssid, const char *tag);
+int z_bringup_minimal(struct creative_chip *chip);
+int z_master_controls_add(struct creative_chip *chip);
+int z_shutdown(struct creative_chip *chip);
 const struct creative_xcap *z_pcm_xcap_desc(const struct creative_chip *chip,
 					    unsigned int i);
```

Then remove `cards/z/z.h.rej`. No other C8b file needs a conflict edit:

| C8b file | C6c/C7b/C7c interaction |
|---|---|
| `cards/z/z_bringup.c` | new file; compiles after C6c |
| `cards/z/z_family.c` | include added after `z_route.c`; C6c does not touch |
| `cards/z/zse/zse.c` | ops now call C8b helpers; no C6c edit |
| `cards/z/z_dsp.c` | `Z SE` firmware tag; no conflict |
| `cards/z/z_pcm.c` | speaker-follow gate; C5/C6c do not touch this line |
| `cards/common/pcm.c` | AE stream-base gate; no C6c edit |
| `creative_core.c` | shutdown/bringup/resume dispatch; no C6c edit |
| `cards/z/z_cards.c` | C6c adds `zxr_seq_ops`/`.seq_ops`; C8b does not edit z_cards |

### 4.1 C8b gate

```sh
make -j4
git diff --check
```

Expected: build `0`; diff-check `0`. Then the Z SE S1 probe can run.

## 5. Alternative: clean C6c then C8b (without C7b/C7c)

The same z.h fix is needed on a clean `9424d73` + C6c tree; there is **no**
`z_core.c` static-declaration conflict and **no** `zxr_core.c` context hunk.
This path is useful to isolate a C6c or C8b regression before mixing the
large C7b/C7c move:

```sh
git worktree add --detach /tmp/clean 9424d73
cd /tmp/clean
git apply /tmp/c6c.patch             # rc 0
make -j4                             # rc 0
git apply --reject /tmp/c8b.patch    # only z.h rejects
# insert the five prototypes as in §4
make -j4                             # rc 0
```

## 6. Expected Z SE result after both

`z_family=1 z_hw_stage=2` plus a manual `driver_override` for the `0028`
BDF:

```sh
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative z_family=1 z_hw_stage=2
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
echo snd-hda-codec-creative | sudo tee /sys/bus/pci/devices/$BDF/driver_override
echo $BDF | sudo tee /sys/bus/pci/drivers_probe
```

### 6.1 dmesg

Required:

```text
Sound Blaster Z SE detected: first-probe opt-in enabled
Z SE: GCAP 0x...., STATESTS 0x...., output SD base 0x...
Z: codec-type Zx, 37 dwords
Z SE: main codec confirmed (SSID 0x11020028)
Z SE: DSP ready (ctefx.bin, 0x40004 = 1)
Z SE: PCM 0 path ready (stage 2)
IRQ ... registered
Z SE: first-probe card registered (no debugfs yet)
```

C6c does not change the Z SE path; it only finalizes the ZxR sequence
helpers. The Z SE still uses the C8b minimal bring-up, not
`zxr_prepare_codec()`/`zxr_route_init()` from C6c.

### 6.2 PCM and controls

- PCM 0 **playback only**: `pcm0p` exists; `pcm0c` does **not**.
- PCM 1/2/3/4/5/6 absent.
- `amixer` contains only `Master Playback Volume`, `Master Playback
  Switch`, and `Card Model`.
- `aplay -D "plughw:$CARD,0" -f S16_LE -r 48000 -c 2 -d 2 /dev/zero` runs.
- volume change/mute/unmute read back.

### 6.3 pcm0p-only correction

`05m-zse-matrix.md` and `tests/z-family-probe.sh` currently require
`pcm0p` **and** `pcm0c` at S1/S2. That predates C5's Z default profile
(`pcm0_capture = false`). For this integration, S1 is playback-only:
`pcm0p` must exist, `pcm0c` must be absent. Update the matrix/script to
mark capture SKIP (or require it only at a later capture stage) before using
it as a strict S1 gate. Do not set `pcm0_capture = true` just to satisfy
the old test: the Z SE capture map is not implemented.

### 6.4 z_probe_ready

`z_probe_ready` is a bitmask of `enum z_card_id`; Z SE is bit 2 = **4**.
C8b sets it only after `snd_card_register()` succeeds, i.e. after bring-up,
PCM 0 and the Master controls. A failure keeps the bit clear.

```sh
cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready
# 4   (12 if a ZxR bit 8 is also set in the same module load)
scripts/z/z-enable --status
# zse=yes only after the manual S1 pass
```

`z-enable --card zse` must stay refused until bit 4 is set. `modprobe -r`
resets the parameter. Do not use the persistent helper for the first probe;
use `driver_override`.

## 7. Apply-check/build gates summary

| Tree | Step | `git apply --check` | Build | Notes |
|---|---|---|---|---|
| clean `9424d73` | C6c | 0 | 0 | baseline sanity |
| `5b840f3` (C7b/C7c) | C6c | fails only `zxr_core.c` context | 0 after §3.2-3.4 | static decls + EOF blank |
| clean C6c | C8b | fails only `z.h` | 0 after §4 | no z_core conflict |
| `5b840f3`+C6c | C8b | fails only `z.h` | 0 after §4 | final integration |
| final | `git diff --check` | — | — | 0 after EOF trim |

The C6c/C8b patches themselves were separately verified: C6c on
`2d64fe7`/`9424d73`; C8b on `81057cf`. The integration above is the
additional rebase against the C7b/C7c tree.

## 8. ZxR acceptance gate

C6c + C7b/C7c + C8b must keep ZxR behavior:

```sh
make -j4
sudo make -C /lib/modules/$(uname -r)/build M=$PWD modules_install
sudo modprobe -r snd-hda-codec-creative 2>/dev/null
sudo modprobe snd-hda-codec-creative
tests/zxr-acceptance.sh --with-hardware --release-pipewire
cd ../sbc && python3 -m unittest discover -s tests -q
cd ../audiomon && python3 -m unittest discover -s tests -q
```

Expected: ZxR PCM map 0/1/2/3/4/5/6 unchanged; names/controls unchanged;
288 PASS baseline; DBpro/optical/WUH tests unchanged. C8b's root branches
are only taken when `ops->bringup`/`ops->shutdown` exist (ZxR ops still has
only `pcm_init`). C6c's card hooks are only exercised by the ZxR
`zxr_seq_ops`; Z SE `seq_ops` stays NULL.

## 9. Rollback

Reverse order:

```sh
# in the integration worktree
git apply -R /tmp/c8b.patch      # plus the z.h rebase hunk
git apply -R /tmp/c6c.patch      # plus the zxr_core/z_core/EOF edits
```

or reset to the C7b/C7c commit and rebuild:

```sh
git reset --hard 5b840f3
make -j4
```

Card rollback:

```sh
sudo modprobe -r snd-hda-codec-creative
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
sudo sh -c "echo '' > /sys/bus/pci/devices/$BDF/driver_override"
sudo sh -c "echo $BDF > /sys/bus/pci/drivers_probe"
```

No persistent state, firmware deletion or mixer-state change. If the card
is stuck after a failed bring-up, power-cycle. If integrating the original dirty
C7b/C7c state, restore it from the saved worktree/copy before resetting.

## 10. What must stay disabled

- No `id_table` entry for `0028`; no auto-bind.
- `z_family` default 0; `z_hw_stage` default 0. S1 uses explicit
  `z_family=1 z_hw_stage=2` and `driver_override`.
- No udev/modprobe.d/ALSA-profile/`z-enable` hand-over for S1.
- No Z/Zx binding; only `0028` is opened.
- No PCM 1/2/3/4/5/6, no capture (`pcm0c` absent).
- No DBpro, optical, Direct, Output Select, Headphone Jack, Speaker
  Config/Level/Distance, 600 Ω, mic monitor, InFX/SBX/EQ/CrystalVoice, DAC
  Filter or Head Unit.
- No `z_route_init()`, `zxr_apply_output()`, `z_optical_codec()`,
  `z_set_mic_regs()`, `z_gpio_init()`, `creative_fx_controls_add()`,
  `ae_controls_add()` or `ae_cv_controls_add()`.
- C6c's `zxr_prepare_codec()`/`zxr_route_init()` are ZxR `seq_ops` only;
  Z/Zx/Z SE `seq_hw`/`seq_ops` remain NULL. Do not use them for S1.
- No AE caps: `creative_board_zse.caps = 0`; AE-only control/FX blocks are
  family-gated.

## 11. Unknowns / risks

1. **C7b/C7c base.** It was uncommitted at read time and is now `5b840f3`;
   `3cde4f2` adds only docs/tests. Verify the base commit before rebasing;
   if using the original dirty state, checkpoint it first.
2. **C6c readback table.** The moved `zxr_set_pin_configs()` writes
   `z_card(chip)->pincfg` but still compares the readback against the local
   `zxr_pin_configs[i].cfg` table. ZxR values match, so the ZxR gate is
   unaffected; fix it to compare `d->pincfg[i].cfg` before using the helper
   for Z/Zx.
3. **C6c EOF blank.** `zxr_seq.c` needs the trailing blank-line trim for
   `git diff --check`; it does not affect the build.
4. **C8b hardware unknowns** remain as in 04i: Z GPIO path in
   `z_select_output()`, post-reset pin 0x11 enable, unmeasured Z PLL byte,
   codec flags, Master DAC NIDs, CORB ring order, IRQ tracking, and no
   capture.
5. **No hardware/QEMU** was used; S1/S2 and the ZxR acceptance suite are the
   real gates.

## 12. Sources

- `01l-c6c.md` (C6c patch, ZxR gate, leaks).
- `04i-c8b.md` (C8b patch, dmesg/refusals, S1/S2, pcm0p-only note,
  z_probe_ready).
- `03h-c7bc-rebased.md` (C7b/C7c tree, landed as `5b840f3`; `z_probe_ready` context).
- `05m-zse-matrix.md`, `05n-probe-test.md`, `05q-z-enable-guard.md`.
- C7b/C7c `5b840f3`; current HEAD `3cde4f2` (docs/tests only on top);
  `cards/z/z_core.c`, `cards/z/zxr/zxr_core.c`.
