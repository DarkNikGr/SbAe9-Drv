# 02o — combined C6c+C8b rebased over R1+R2 (`71e446d`)

Status: **apply-checkable, build-checked, statically gated; not runtime-
tested.** This is the 04k combined C6c+C8b patch, already rebased once over
R2 by [02n](02n-c6c-c8b-over-r2.md), re-resolved against `71e446d`
(`z: rename remaining family ZXR_* macros to Z_* (R1)`, which contains R2
`b358a62` and R1). It supersedes 02n for the `71e446d` base. The C6c/C8b
behavior and the 04j/04k resolutions are preserved; the only source edits
are the two conflict resolutions plus the R1 rename of the C8b-added lines
that either did not compile or still used a pre-R1 family name. This work
made no edits to source in `/home/darknik/work/zxr-final` (all edits and
builds were in detached temporary worktrees). No QEMU/VM was started; the
rebased `.ko` was **not** installed or loaded. This document is the only
file written.

## 1. Result

| Check | Result |
|---|---|
| Base | `71e446d` (`z: rename remaining family ZXR_* macros to Z_* (R1)`); current docs-only HEAD `e5da74a` has identical source |
| Input | 02n combined C6c+C8b patch against `b358a62` (34248 bytes) |
| Patch | one patch, 14 changed files, +523/−219, 1003 lines, 34254 bytes |
| `git apply --check` on clean `71e446d` / `e5da74a` | **0** |
| `git apply --check --whitespace=error` | **0** (includes new `cards/z/z_bringup.c`) |
| `git apply` on clean `71e446d` / `e5da74a` | **0** |
| `make -j4` (fresh apply, kernel 7.3.6-200.fc44.x86_64) | **0**, `.ko` linked, no `error:`/`warning:` |
| `git diff --check` after apply | **0** |
| `git apply -R --check` on the patched tree | **0** |
| Reverse apply + rebuild (rollback) | **0**, source back to `71e446d`, no warnings |
| New file `cards/z/z_bringup.c` | 234 lines, ends `}\n`, no trailing whitespace |
| ZxR static acceptance gate | **12/12 PASS** (§5.1) |
| Z SE S1 contract, static | **17/17 PASS**, pcm0p only, `z_probe_ready` bit 4 (§6) |
| Rebased module runtime | **not run**; the read-only acceptance run exercised the installed 0.14.0 module (§5.2) |

Patch identity:

```text
1003 lines, 34254 bytes
sha256 2bfbe65b4d9b4b71269723be7a22ead3f6f083e09c8ef63a104e38e929e87fac
```

File count and +/- line count are identical to 02n (14 files, +523/−219).
Only a handful of added lines differ: the two conflict resolutions, five
R1 constant renames, and context lines shifted by R1.

## 2. Inputs and the conflict surface

- **02n** (`02n-c6c-c8b-over-r2.md`): 04k's combined C6c+C8b patch already
  rebased over R2. It already carries the 04j §3.2–§4 and 04k §3.1–§3.4
  resolutions and R2's family `zxr_*` → `z_*` renames.
- **R1** (`01o-r1-remaining.md`, landed as `71e446d`): a pure rename of
  550 family `ZXR_*` macro/enum occurrences in `z.h`, `z_core.c`,
  `z_seq.c`, `z_pcm.c`, `z_fx.c`, `z/z_route.c` and the four
  `cards/z/zxr/*` call-site files. `git diff 7f782ec 71e446d` is exactly
  those 10 source files; no behavior, layout or string changed.
- **Base identity**: `71e446d` is `7f782ec` (docs-only child of `b358a62`)
  plus R1. During this work the shared checkout advanced to `e5da74a`
  ("docs: add R1 remaining patch, C6c/C8b over R2, and S1 correction"),
  which is docs-only: `git diff 71e446d e5da74a -- cards creative_core.c
  tests` is empty. The patch applies and builds on both.
- **Concurrent R3 source edits (uncommitted).** After this work began, a
  concurrent workstream started landing R3 in the shared checkout's
  working tree: a new `cards/z/zxr/zxr_data.c`, deletions from
  `z_cards.c`/`z_fx.c`/`zxr_fx.c`/`zxr_pcm.c`, and edits to
  `z_family.c`/`zxr_core.c`/`zxr.h` (still uncommitted at this writing).
  The patch is against the **committed** R1+R2 source, not those dirty
  files; `git apply --check` in the shared checkout now stops at
  `cards/z/z_cards.c:80` because R3 has already moved `zxr_seq_hw` and
  `zxr_pincfgs` to `zxr_data.c`. See risk 9.

Applying 02n to `71e446d` with `git apply --reject` produces exactly **two**
rejects:

| Path | 02n hunk | R1 cause | Resolution |
|---|---|---|---|
| `cards/z/z_pcm.c` | speaker-follow condition at old line 900 | base now has `Z_PCM_PLAYBACK` / `Z_OUTPUT_DIRECT` | add `creative_is_zxr(chip)` on the R1 names |
| `cards/z/zxr/zxr_seq.c` | hunk 6, `static` → `int z_set_dsp_playback_ref` | context now has `Z_DSP_REF_OWNED` / `Z_DSP_REF_ABSENT` | make one non-static definition on the R1 names |

All other 02n hunks applied (two with small offsets: `z.h` +2 lines,
`z_core.c` −2 lines). The other 12 files were unaffected by R1.

## 3. Resolutions

### 3.1 `z_pcm.c`: keep C8b's ZxR-only speaker-follow on R1 names

```diff
-	if (!err && path == Z_PCM_PLAYBACK && chip->z.output != Z_OUTPUT_DIRECT) {
+	if (!err && path == Z_PCM_PLAYBACK && chip->z.output != Z_OUTPUT_DIRECT &&
+	    creative_is_zxr(chip)) {
 		chip->spk_follow_ch = runtime->channels;
```

This is the C8b behavior unchanged: only a ZxR queues the delayed
speaker-follow work. The R1 conflict was only lexical.

### 3.2 `zxr_seq.c`: non-static `z_set_dsp_playback_ref`

```diff
-static int z_set_dsp_playback_ref(struct creative_chip *chip, bool on)
+int z_set_dsp_playback_ref(struct creative_chip *chip, bool on)
 {
 	enum z_dsp_playback_ref target = on ? Z_DSP_REF_OWNED : Z_DSP_REF_ABSENT;
```

The forward declaration at the top of the file was already changed to
non-static by an applied 02n hunk; only the definition hunk rejected. The
function is now module-internal and declared through `zxr.h`, as C6c
intended. No export is added.

### 3.3 R1 rename pass on the C8b/C6c-added lines

The appended `z_seq.c` block already used R1-era family names
(`Z_SEQ_*`, `Z_SR_*`, `Z_MAIN_CAD`), so it needed no further work. The new
`z_bringup.c` was written before R1 and still used three renamed family
constants. The compiler rejected two of them; the third (`ZXR_VOLUME_DEFAULT`)
still existed as a ZxR-card local alias and would have compiled with the
wrong provenance, so it was renamed for consistency:

| C8b-added name | Rebased name | Occurrences |
|---|---|---|
| `ZXR_SPEAKERS` | `Z_OUTPUT_SPEAKERS` | 2 |
| `ZXR_DSP_REF_ABSENT` | `Z_DSP_REF_ABSENT` | 1 |
| `ZXR_VOLUME_DEFAULT` | `Z_VOLUME_DEFAULT` | 2 |
| `ZXR_DAC` | **kept** | 2 |

`ZXR_DAC` is not in R1's rename map; it remains a family-level pin constant
(defined in `z_core.c` and `zxr_core.c`, value `0x02`) that R3 will move
with the card data. `z_bringup.c` also uses `creative_zxr_hold_reset()`,
which R2 deliberately kept card-only.

Only one uppercase `ZXR_*` token remains in the patch's added lines
(`ZXR_DAC`); every lowercase `zxr_*` in the added lines is one of the
card-only names R2 deliberately kept (`zxr_pmr1`, `zxr_direct_*`,
`zxr_start_dsp_streams`, `zxr_pin_configs`/`zxr_set_pin_configs`,
`zxr_route_init`, `zxr_write_src_clock`, `zxr_seq_ops`,
`zxr_bar2_init`).

### 3.4 C8b uses the Z route helpers, not the moved ZxR ones

Worth recording because of the similarly named C6c helper: the Z SE
minimal sequence calls `z_pmr1()` and `z_set_pin_configs()` from
`cards/z/z/z_route.c`, not the moved `zxr_pmr1()` /
`zxr_set_pin_configs()` in `z_seq.c`. `z_set_pin_configs()` compares
readback against `d->pincfg[i].cfg`; the C6c readback bug therefore cannot
affect the Z SE S1 path (04k §8.2).

### 3.5 04j/04k resolutions preserved

| Resolution | State in the rebased tree |
|---|---|
| 04j §3.2 / 04k §3.2 remove five static forwards | done in `z_core.c` (5 declarations removed) |
| 04j §3.3 / 04k §3.3 EOF blank-line trim | done; `zxr_seq.c` ends `...192000);\n}\n`, `git diff --check` 0 |
| 04k §3.1 non-static GPIO hook | done, `int z_gpio_command()` in `zxr_core.c` |
| 04k §3.4 `z.h` prototypes below the inlines | applied; after `z_stream_hw()` |
| 04k §8.2 pin-readback comparison bug | preserved (moved helper still compares `zxr_pin_configs[i].cfg`) |
| 04k §8.4 double blank line before `zxr_seq_ops` | preserved |

The `zxr_seq_ops` hook table and `zxr.h` prototypes still use exactly the
02n values; only the declarations' surrounding source moved by R1.

## 4. Verification

### 4.1 One-shot apply on a fresh `71e446d`

```sh
git worktree add --detach /tmp/opencode/02o-verify 71e446d
cd /tmp/opencode/02o-verify
git apply --check /tmp/opencode/02o-rebased.patch                   # rc 0
git apply --check --whitespace=error /tmp/opencode/02o-rebased.patch # rc 0
git apply /tmp/opencode/02o-rebased.patch                           # rc 0
```

The same check passes on a clean `e5da74a` worktree (docs-only child of
`71e446d`), where a full `make -j4` also returns rc 0 with 0
errors/warnings. It also passed against the shared checkout before the
concurrent R3 source edits appeared; it no longer applies to that dirty
tree (§2, risk 9). The new `cards/z/z_bringup.c` is 234 lines,
ends `}\n`, and has no trailing whitespace (`--whitespace=error` plus a
direct scan).

### 4.2 Clean build

```sh
make -j4
```

Result: rc 0, kernel `7.3.6-200.fc44.x86_64`; `creative_core.o`, the
`cards/common/*` and AE objects, `snd-hda-codec-creative.o` and the final
`.ko` all built; `MODPOST` and the link ran; **0** `error:` and **0**
`warning:` lines. A fresh worktree has no stale objects, so this is a full
build, not an incremental one.

### 4.3 Diff and whitespace

```sh
git diff --check        # rc 0
git apply -R --check /tmp/opencode/02o-rebased.patch   # rc 0
```

Reverse apply followed by `make -j4` returns rc 0, restores the tracked
tree to `71e446d` exactly, removes `z_bringup.c`, and builds clean with no
warnings (§7).

### 4.4 Built module identities

```text
version:    0.14.0-zxr
srcversion: 30EEC84062938902F6E4BDB       (this patched build)
```

The patched build carries the C8b entry points and the R2/R1 linkage:

```text
T z_bringup_minimal       T z_hda_start
T z_identify_codec        T z_master_controls_add
t z_prepare_codec         T z_shutdown
r zxr_seq_ops
T z_gpio_command          T z_mute_pins
T z_set_dsp_playback_ref  T z_setup_output
T zxr_direct_clock        T zxr_direct_route
T zxr_pmr1                t zxr_set_pin_configs
T zxr_start_dsp_streams
```

`modinfo` on the patched `.ko` shows `z_probe_ready` with the expected
description `BIT: Z=1, Zx=2, Z SE=4, ZxR=8`, plus `z_family`, `z_hw_stage`,
`z_pin1_verified` and `type_verbs`. This proves the C8b code is in the
build; it does not prove a Z SE binds.

### 4.5 Naming audit

`tests/z-family-names.sh` on the committed tree:

| Tree | Files | Offending lines | Token / include |
|---|---|---|---|
| `71e446d` (before) | 9 | **183** | 181 / 2 |
| patched | 10 | **199** | 197 / 2 |

Delta **+16**, entirely the C6c/C8b additions:

| File | Delta | Cause |
|---|---|---|
| `cards/z/z_bringup.c` | +4 | 2 × `ZXR_DAC`, 2 × `creative_zxr_hold_reset` (new file) |
| `cards/z/z_cards.c` | +6 | `zxr_seq_ops` initializer/hook table |
| `cards/z/z_core.c` | −2 | two removed `zxr_direct_*` forwards |
| `cards/z/z_seq.c` | +8 | moved `zxr_pin_configs`/`zxr_set_pin_configs`/`zxr_write_src_clock`/`zxr_route_init` lines |

The audit is still FAIL at the base (183 lines) and is an R1/R3 backlog, not
an apply/build failure. R3 must include the new `z_bringup.c`.

## 5. ZxR acceptance gate

### 5.1 Static invariants (12/12 PASS)

Checked in the patched `02o-verify` tree:

| # | Invariant | Evidence |
|---|---|---|
| 1 | `creative_board_zxr.ops` still contains only `.pcm_init` | `cards/z/zxr/zxr_core.c:887-889` |
| 2 | Only the ZxR descriptor sets `.seq_ops`; Z/Zx/Z SE stay NULL | `cards/z/z_cards.c:113`; exactly one `.seq_ops =` in the file |
| 3 | The Z SE row is a `Z_PROFILE_ROW` and carries no `seq_ops` | `cards/z/z_cards.c:106-107` |
| 4 | `0028` is not in `creative_pci_tbl[]` | `creative_core.c:284-294` (AE-9, AE-7, `0033` only) |
| 5 | AE stream base/tag is gated on `CREATIVE_FAMILY_AE`; Z/ZxR skip it | `cards/common/pcm.c:3843` |
| 6 | Speaker-follow work still requires `creative_is_zxr()` | `cards/z/z_pcm.c:903-904` |
| 7 | `z_fw_tag()` still returns `ZxR` for `Z_CARD_ZXR` | `cards/z/z_dsp.c:34-35` |
| 8 | ZxR call order: `z_prepare_codec()` then `zxr_route_init()` | `cards/z/zxr/zxr_core.c:716,731` |
| 9 | `zxr_seq_ops` has all 8 hooks and they resolve | `cards/z/z_cards.c:84-93`; build links |
| 10 | `zxr_ops` has no `bringup`/`shutdown`, so `creative_has_op()` is false | `cards/z/zxr/zxr_core.c:887-889` |
| 11 | `z_bringup_minimal()` is called only from `zse.c` | `cards/z/zse/zse.c:20`; no other caller |
| 12 | `z_shutdown()` is called only from `zse.c` | `cards/z/zse/zse.c:35`; no other caller |

Consequences:

- Every C8b root branch (`creative_has_op(chip, shutdown/bringup)`) is
  false for a ZxR (`zxr_ops` has neither field), so
  `creative_win_shutdown()`, `creative_shutdown()`, `creative_suspend()`
  and `creative_resume_work()` fall through to the existing
  `zxr_shutdown()` / `zxr_bringup()` paths (`creative_core.c:4258, 4404,
  4548, 4628, 4669`).
- `z_probe_ready` gains bit 8 on a ZxR probe (`BIT(Z_CARD_ZXR)`), which is
  the documented ZxR bit and has no control-flow effect.
- No Z/Zx/Z SE descriptor gets the hook table; their `seq_ops` remains
  NULL, so the C6c sequence is still ZxR-only.

### 5.2 Read-only acceptance run

`tests/zxr-acceptance.sh --read-only` was run in the verification worktree:

```text
Steps:  7 PASS, 0 FAIL, 5 SKIP  (12 steps)
Checks: 86 PASS, 0 FAIL, 4 SKIP
RESULT: PASS
```

This exercised the test harness and the **installed** module
(`0.14.0-zxr`, srcversion `40ED5710D2363620D210FAE`), not the rebased build
(srcversion `30EEC84062938902F6E4BDB`). It is a rig/baseline check only; the
patched `.ko` was not installed, so it is **not** evidence for the patch.
The live machine has a ZxR (`/proc/asound/cards` id `ZxR`, driver `SB-ZxR`)
and an AE-9; neither was reloaded or reconfigured.

### 5.3 Hardware gate still to run

After installing the rebased module on the ZxR machine:

```sh
make -j4
sudo make -C /lib/modules/$(uname -r)/build M=$PWD modules_install
sudo modprobe -r snd-hda-codec-creative 2>/dev/null
sudo modprobe snd-hda-codec-creative
tests/zxr-acceptance.sh --with-hardware --release-pipewire
cd ../sbc && python3 -m unittest discover -s tests -q
cd ../audiomon && python3 -m unittest discover -s tests -q
```

Expected: ZxR PCM map 0/1/2/3/4/5/6 unchanged, names/controls unchanged,
288 PASS baseline (SBC 612, AudioMon 149 per `04i` §9), DBpro/optical/WUH
unchanged, and the 01l §3 dmesg contract unchanged (`Z: codec-type ZxR, 20
dwords`, `ZxR: main codec confirmed`, `ZxR: DSP ready`, `ZxR: PMR1 ...`).

## 6. Z SE S1 contract

These are static findings, not a hardware result. 17/17 checks pass in the
patched tree.

### 6.1 pcm0p only

- `zse_pcm_init()` calls `z_pcm_init_base()`
  (`cards/z/zse/zse.c:23-25`).
- The Z default profile has `pcm0_capture = false`
  (`cards/z/z_pcm.c:26`), so `snd_pcm_new()` gets one playback and zero
  capture substreams (`cards/z/z_pcm.c:1034`).
- `z_pcm_init_base()` contains exactly one `snd_pcm_new()` (device 0); the
  Z SE path never calls `z_wuh_pcm_init()` or `zxr_optical_pcm_init()`.
  Therefore `pcm0p` exists; `pcm0c` does **not**; PCM 1/2/3/4/5/6 are
  absent.
- The speaker-follow job is ZxR-only (§5.1), so Z SE queues no delayed
  AE/ZxR speaker work.

### 6.2 Controls

`zse_controls_add()` calls `z_master_controls_add()`, which adds exactly
`z_master_volume` and `z_master_switch` (`cards/z/z_bringup.c:200-210`).
The common probe adds the read-only `Card Model` before
`snd_card_register()` (`creative_core.c:3308`). Expected
`amixer scontrols`: `Master Playback Volume`, `Master Playback Switch`,
`Card Model`. Volume range 0..90, default 54 (−36 dB), mute/unmute reads
back; `aplay -D "plughw:$CARD,0" -f S16_LE -r 48000 -c 2 -d 2 /dev/zero`
runs.

### 6.3 `z_probe_ready` bit 4

`enum z_card_id` is `Z=0, Zx=1, Z SE=2, ZxR=3`
(`cards/z/z.h:55-60`), so `BIT(Z_CARD_ZSE)` is **4** and the module
parameter is:

```text
z_probe_ready:Z-family cards with a completed probe (BIT: Z=1, Zx=2, Z SE=4, ZxR=8)
```

`creative_core.c` sets the bit only after `snd_card_register()` succeeds
(`creative_core.c:4209,4216-4217`), i.e. after bring-up, PCM 0 and the
Master controls. Expected read-back after a successful first probe:

```sh
cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready
# 4        (12 if a ZxR bit 8 is set in the same module load)
```

A failed bring-up, wrong codec, missing `ctefx.bin`, PCM failure or control
failure on a fresh module load leaves bit 4 clear. `scripts/z/z-enable`
agrees: `card_bit zse` is 2 and it tests `val & (1 << 2)`.

### 6.4 dmesg strings (present in the rebased source)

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

Sources: `Z SE: GCAP`/`main codec confirmed`/`PCM 0 path ready` in
`cards/z/z_bringup.c`; the codec-type line in `cards/z/z_seq.c` (SSID
`0x11020028` selects the 37-dword Zx table); `DSP ready` via
`z_fw_tag()` = `Z SE` in `cards/z/z_dsp.c`; the last line in
`creative_core.c:4225`. Optional/board-dependent lines remain as in
`04l` §3.1 (`Z: PMR1`, `Z:` pin readback, DMA mask, etc.).

### 6.5 Loading and the old pcm0c expectation

```sh
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative z_family=1 z_hw_stage=2
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
echo snd-hda-codec-creative | sudo tee /sys/bus/pci/devices/$BDF/driver_override
echo $BDF | sudo tee /sys/bus/pci/drivers_probe
```

At committed `71e446d`, `tests/z-family-probe.sh:273` still requires
`pcm0p && pcm0c`, and the committed `05m-zse-matrix.md` body still lists
both. The shared checkout currently has the [04l](04l-s1-pcm0p.md)
correction **uncommitted** (the script now passes on `pcm0p` and fails on
`pcm0c`; the matrix is edited too). Treat `pcm0c` as **SKIP** at S1 and do
not set `pcm0_capture = true` to satisfy the old test.

## 7. Rollback

In the integration worktree:

```sh
git apply -R /tmp/opencode/02o-rebased.patch
make -j4
```

or discard the worktree / reset to the base:

```sh
git reset --hard 71e446d
make -j4
```

Both were exercised: reverse apply restored the tracked tree exactly
(0 dirty tracked files), removed `cards/z/z_bringup.c`, and rebuilt with
rc 0 and no warnings.

Card rollback (only if the module was installed and the Z SE override was
used):

```sh
sudo modprobe -r snd-hda-codec-creative
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
sudo sh -c "echo '' > /sys/bus/pci/devices/$BDF/driver_override"
sudo sh -c "echo $BDF > /sys/bus/pci/drivers_probe"
```

Verify with `readlink /sys/bus/pci/devices/$BDF/driver`,
`cat /proc/asound/cards`, `lsmod | grep snd_hda_codec_creative`, and
`test ! -e /sys/module/snd_hda_codec_creative/parameters/z_probe_ready`.
No persistent state, firmware deletion or mixer-state change. A wedged DSP
after a failed bring-up may still need a power-cycle.

## 8. Remaining unknowns / risks

1. **Z SE hardware path (unchanged from 04i §11).** The top risk remains
   `z_select_output()` driving pins 7/4/1 through `z_gpio_command()` (BAR2
   vendor GPIO) while `z_gpio_z[]` marks most Z pins as path 0 (standard
   NID-1 GPIO). If the Z SE uses standard GPIO, S1 will be silent. Also
   open: post-reset pin `0x11` enable, the unmeasured Z PLL byte, the
   reused ZxR codec flags, Master DAC NIDs, CORB ring order, IRQ tracking
   (`chip->z.irq_registered` is not set for Z SE), and no capture.
2. **C6c pin-readback table (preserved bug).** The moved
   `zxr_set_pin_configs()` in `z_seq.c` writes `z_card(chip)->pincfg` but
   compares readback against the local `zxr_pin_configs[i].cfg`. ZxR
   values match, so the ZxR gate is unaffected; Z SE uses the separate Z
   route helper `z_set_pin_configs()` (§3.4) and is unaffected. Fix the
   comparison to `d->pincfg[i].cfg` before reusing the ZxR helper for
   Z/Zx.
3. **Naming-audit regression (+16, expected R1/R3 backlog).**
   `tests/z-family-names.sh` reports 183 offending lines at `71e446d`
   and 199 on the rebased tree: `z_bringup.c` +4 (2 × `ZXR_DAC`, 2 ×
   `creative_zxr_hold_reset`), `z_cards.c` +6 (`zxr_seq_ops`),
   `z_core.c` −2, `z_seq.c` +8. This is the R1/R3 backlog, not an
   apply/build failure. R3 must also account for the new `z_bringup.c`
   and decide whether `ZXR_DAC` / `creative_zxr_hold_reset` are family or
   card names.
4. **Cosmetic double blank line.** C6c's `z_cards.c` hunk leaves two blank
   lines between `zxr_seq_hw` and `zxr_seq_ops`; `git diff --check` does
   not flag it and it was preserved from 04k.
5. **pcm0c in the old S1 script/matrix** (§6.5). At committed `71e446d`
   the script and matrix body still require it; the working tree has the
   `04l` fix uncommitted. Before the script is a strict S1 gate, commit
   that correction.
6. **`z_probe_ready` is set-only in this patch.** There is no clear of bit
   4 at the start of a Z SE probe (that is C8c/05s); a failed re-probe
   after a successful probe in the same module load can leave a stale bit
   set. `modprobe -r` resets the parameter, and the first probe path is
   unaffected.
7. **No runtime evidence for the rebased module.** Nothing here was
   installed or loaded; S1/S2, the ZxR hardware acceptance suite and the
   SBC/AudioMon unit suites remain the real gates. The `--read-only`
   acceptance PASS in §5.2 was the installed 0.14.0 module
   (`40ED5710D2363620D210FAE`), not this build
   (`30EEC84062938902F6E4BDB`).
8. **Stale comments / skeleton prose.** `cards/z/zse/zse.c` still says
   "Build-only skeleton ... return -EOPNOTSUPP until C5-C8", and three
   comments still name pre-R2 functions (`zxr_prepare_codec`,
   `zxr_restore_processed_route`, `zxr_set_volume`). They are
   non-functional and were left untouched to keep the patch mechanical.
9. **Shared checkout moved during this work.** HEAD advanced from
   `71e446d` to docs-only `e5da74a` (source identical), and the working
   tree acquired uncommitted **R3 source** changes (new
   `cards/z/zxr/zxr_data.c`, removals from `z_cards.c`/`z_fx.c`/
   `zxr_fx.c`/`zxr_pcm.c`, edits to `z_family.c`/`zxr_core.c`/`zxr.h`)
   plus `04m-s1-runbook.md`. The patch is against the committed R1+R2
   source; it does **not** apply to the dirty R3 tree (first failure:
   `cards/z/z_cards.c:80`, where R3 has already moved `zxr_seq_hw` and
   `zxr_pincfgs`). Rebase over R3 once it commits; expect additional
   conflicts in `z_cards.c`/`z_family.c` beyond the two resolved here.
10. **Base advanced from 02n.** 02n targeted `b358a62`; this patch targets
    `71e446d`. Keep the two documents separate so a future rebase does not
    run the R1-unaware 02n patch against an R1 tree.

## 9. Apply the patch

Extract the fenced `diff` block from this file:

```sh
python3 - <<'EOF'
import pathlib, re
s = pathlib.Path("docs/dev/reverse/02o-c6c-c8b-over-r1r2.md").read_text()
m = re.search(r"^```diff\n(diff --git .*?)^```$", s, re.S | re.M)
assert m, "patch block not found"
pathlib.Path("/tmp/02o-c6c-c8b-over-r1r2.patch").write_text(m.group(1))
EOF

git worktree add --detach /tmp/02o-c6c-c8b 71e446d
cd /tmp/02o-c6c-c8b
git apply --check /tmp/02o-c6c-c8b-over-r1r2.patch
git apply /tmp/02o-c6c-c8b-over-r1r2.patch
make -j4
git diff --check
```

(`e5da74a`, the current docs-only HEAD, has identical source and works the
same way.)

## 10. Combined patch

```diff
diff --git a/cards/common/pcm.c b/cards/common/pcm.c
index 623f7db..8de45d0 100644
--- a/cards/common/pcm.c
+++ b/cards/common/pcm.c
@@ -3840,7 +3840,7 @@ int creative_pcm_init(struct creative_chip *chip)
 	struct snd_pcm *pcm;
 	int ret;
 
-	if (!creative_is_zxr(chip)) {
+	if (chip->board->family == CREATIVE_FAMILY_AE) {
 		chip->playback_stream_tag = CREATIVE_PCM_STREAM_TAG;
 		chip->playback_stream_base = CREATIVE_PCM_STREAM_BASE;
 	}
diff --git a/cards/z/z.h b/cards/z/z.h
index a13fd2b..10cd14b 100644
--- a/cards/z/z.h
+++ b/cards/z/z.h
@@ -323,6 +323,9 @@ struct z_seq_ops {
 	int (*setup_output)(struct creative_chip *chip, bool speakers);
 	int (*direct_route)(struct creative_chip *chip, unsigned int rate);
 	int (*set_dsp_ref)(struct creative_chip *chip, bool on);
+	int (*direct_clock)(struct creative_chip *chip, bool high_rate);
+	int (*start_streams)(struct creative_chip *chip);
+	int (*gpio_command)(struct creative_chip *chip, u16 command);
 	int (*dbpro_prepare)(struct creative_chip *chip);
 	int (*line_in_prepare)(struct creative_chip *chip);
 	void (*line_in_restore)(struct creative_chip *chip);
@@ -402,8 +405,14 @@ static inline u8 z_stream_hw(const struct creative_chip *chip,
 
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
 unsigned int z_pcm_xcap_idx_for_device(const struct creative_chip *chip,
diff --git a/cards/z/z_bringup.c b/cards/z/z_bringup.c
new file mode 100644
index 0000000..6bc1a09
--- /dev/null
+++ b/cards/z/z_bringup.c
@@ -0,0 +1,234 @@
+// SPDX-License-Identifier: GPL-2.0-or-later
+// Z-family first-probe bring-up and minimal controls.
+//
+// Included after z_route.c, so it can use the C7a transports/controls in
+// z_core.c, the C6 sequence in z_seq.c/zxr_seq.c, and the Z route helpers.
+// The Z SE path deliberately stops after PCM 0: no Direct, capture, DBpro,
+// optical, InFX/OutFX, Output Select, speaker setup or 600 ohm.
+
+#include <linux/bitfield.h>
+#include <linux/delay.h>
+#include <sound/hda_verbs.h>
+#include "ca0132_regs.h"
+#include "creative.h"
+
+/* The 37-dword Zx table is selected when card_verbs is NULL. */
+int z_hda_start(struct creative_chip *chip)
+{
+	u16 gcap = creative_hda_readw(chip, AZX_REG_GCAP);
+	unsigned int inputs = FIELD_GET(AZX_GCAP_ISS, gcap);
+	u16 statests;
+	int err;
+
+	if (gcap == U16_MAX || !FIELD_GET(AZX_GCAP_OSS, gcap) || !inputs)
+		return -ENODEV;
+	chip->playback_stream_base = 0x80 + 0x20 * inputs;
+	chip->playback_stream_tag = 1;
+
+	creative_hda_writel(chip, AZX_REG_INTCTL, 0);
+	err = creative_zxr_hold_reset(chip);
+	if (err)
+		return err;
+	chip->z.in_reset = false;
+	err = creative_hw_reset(chip);
+	if (err)
+		return err;
+
+	/* Accept DSP reply announcements before starting the CORB and RIRB. */
+	creative_hda_writel(chip, AZX_REG_GCTL, AZX_GCTL_RESET | AZX_GCTL_UNSOL);
+	chip->unsol_parked = false;
+	msleep(CREATIVE_CODEC_PROBE_DELAY_MS);
+	statests = creative_hda_readw(chip, AZX_REG_STATESTS);
+	if (statests == U16_MAX)
+		return -ENODEV;
+	chip->codec_mask = statests & 0x0f;
+	creative_hda_writew(chip, AZX_REG_STATESTS, chip->codec_mask);
+	dev_info(chip->dev,
+		 "Z SE: GCAP %#06x, STATESTS %#06x, output SD base %#x\n",
+		 gcap, statests, chip->playback_stream_base);
+	pci_set_master(chip->pci);
+
+	err = z_send_type_verbs(chip, NULL, 0);
+	if (err) {
+		dev_err(chip->dev, "Z SE: codec-type init failed (%d)\n", err);
+		return err;
+	}
+	return creative_corb_init(chip);
+}
+
+int z_identify_codec(struct creative_chip *chip, u32 ssid, const char *tag)
+{
+	u32 got = 0;
+	int err;
+
+	err = z_codec_id(chip, Z_MAIN_CAD, &got);
+	if (err || got != ssid) {
+		const char *name = creative_codec_name(got);
+
+		if (name)
+			dev_err(chip->dev,
+				"%s: detected %s (codec SSID %#010x): not supported by this driver yet\n",
+				tag, name, got);
+		else
+			dev_err(chip->dev, "%s: main codec rejected (SSID %#010x)\n",
+				tag, got);
+		return err ?: -ENODEV;
+	}
+	chip->codec_ok_mask = BIT(Z_MAIN_CAD);
+	chip->z.codec_valid = true;
+	dev_info(chip->dev, "%s: main codec confirmed (SSID %#010x)\n",
+		 tag, got);
+	return 0;
+}
+
+/*
+ * The Z Windows sequence is the common codec init with the Z route helpers
+ * substituted for the ZxR BAR2/pin/mic blocks. The ZxR codec flags are used
+ * verbatim because the 0075 INF sets the same global PortA10KOhmLoad=1 and
+ * no PortD key. The Z PLL byte remains unmeasured: z_set_clocks() writes
+ * the ZxR byte, so a hardware trace may still replace it.
+ */
+static int z_prepare_codec_minimal(struct creative_chip *chip)
+{
+	static const u8 flags[] = {
+		0x80 | CONTROL_FLAG_DSP_96KHZ, 0x80 | CONTROL_FLAG_DAC_96KHZ,
+		0x80 | CONTROL_FLAG_ADC_B_96KHZ, 0x80 | CONTROL_FLAG_ADC_C_96KHZ,
+		0x80 | CONTROL_FLAG_SRC_RATE_96KHZ, CONTROL_FLAG_IDLE_ENABLE,
+		CONTROL_FLAG_SPDIF2OUT,
+		0x80 | CONTROL_FLAG_PORT_A_10KOHM_LOAD,
+	};
+	unsigned int i;
+	int err;
+
+	err = z_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET,
+			    CONTROL_FLAG_IDLE_ENABLE);
+	err = err ?: z_pre_dsp(chip);
+	/* NID 1 is the audio function group; Z_MAIN_CAD is the codec address. */
+	err = err ?: z_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
+	err = err ?: z_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
+	err = err ?: z_write(chip, 1, AC_VERB_SET_POWER_STATE, AC_PWRST_D0);
+	err = err ?: z_pmr1(chip);
+	err = err ?: z_set_pin_configs(chip);
+	z_bar2_init(chip);
+	for (i = 0; i < ARRAY_SIZE(flags); i++) {
+		err = err ?: z_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET,
+					   flags[i]);
+	}
+	err = err ?: z_chip_verb(chip, VENDOR_CHIPIO_CT_EXTENSIONS_ENABLE, 1);
+	err = err ?: z_write(chip, ZXR_DAC, 0x797, 0);
+	err = err ?: z_write(chip, ZXR_DAC, 0x798, 0);
+	err = err ?: z_pll(chip, 0x49, 0x88);
+	err = err ?: z_init_verbs(chip);
+	/* 03b §8: Windows writes all four 0x1890xx words, not just 0/0xc. */
+	err = err ?: creative_dsp_chipio_write(chip, 0x189004, 0x1f100);
+	err = err ?: creative_dsp_chipio_write(chip, 0x189008, 0x1f100);
+	return err ?: z_set_clocks(chip);
+}
+
+int z_bringup_minimal(struct creative_chip *chip)
+{
+	int err, vol_err;
+
+	mutex_lock(&chip->z.mutex);
+	if (!chip->card) {
+		chip->z.volume[0] = Z_VOLUME_DEFAULT;
+		chip->z.volume[1] = Z_VOLUME_DEFAULT;
+		chip->z.muted = false;
+	}
+	chip->z.codec_valid = false;
+	chip->z.streams_touched = false;
+	chip->z.output_valid = false;
+	chip->z.output = Z_OUTPUT_SPEAKERS;
+	chip->z.playback_nid = 0;
+	chip->z.processed_route_ready = false;
+	chip->z.src_clock = 0;
+	chip->z.wuh_pin_touched = false;
+	chip->z.dsp_playback_ref = Z_DSP_REF_ABSENT;
+	chip->z.mic_needs_setup = false;
+	chip->card_hung = false;
+	chip->card_gone = false;
+	chip->corb_to_run = 0;
+	chip->codec_ok_mask = 0;
+	WRITE_ONCE(chip->pb_format, 0);
+	WRITE_ONCE(chip->cap_format, 0);
+	WRITE_ONCE(chip->z.wuh_format, 0);
+	WRITE_ONCE(chip->dsp_done, 0);
+	creative_dsp_chipio_addr_invalidate();
+
+	err = z_hda_start(chip);
+	if (err) {
+		dev_err(chip->dev, "Z SE: HDA/codec probe failed (%d)\n", err);
+		goto out;
+	}
+	err = z_identify_codec(chip, 0x11020028, "Z SE");
+	if (err)
+		goto out;
+	err = z_prepare_codec_minimal(chip);
+	if (err) {
+		dev_err(chip->dev, "Z SE: codec setup failed (%d)\n", err);
+		goto out;
+	}
+	err = z_load_firmware(chip);
+	if (err)
+		goto out;
+
+	err = z_select_output(chip, true);
+	if (err) {
+		dev_err(chip->dev, "Z SE: output switch failed (%d)\n", err);
+		goto out;
+	}
+	if (z_hw_stage >= 2) {
+		chip->z.output = Z_OUTPUT_SPEAKERS;
+		chip->z.output_valid = true;
+	} else {
+		dev_warn(chip->dev,
+			 "Z SE: z_hw_stage=%d, output route not applied; PCM 0 prepare will fail\n",
+			 z_hw_stage);
+	}
+	vol_err = z_set_volume(chip, chip->z.volume);
+	if (vol_err)
+		dev_warn(chip->dev, "Z SE: master volume default not applied (%d)\n",
+			 vol_err);
+	WRITE_ONCE(chip->dsp_done, 1);
+	WRITE_ONCE(chip->suspended, false);
+	dev_info(chip->dev, "Z SE: PCM 0 path ready (stage %d)\n", z_hw_stage);
+out:
+	mutex_unlock(&chip->z.mutex);
+	return err;
+}
+
+int z_master_controls_add(struct creative_chip *chip)
+{
+	int err;
+
+	err = snd_ctl_add(chip->card,
+			  snd_ctl_new1(&z_master_volume, chip));
+	if (err < 0)
+		return err;
+	return snd_ctl_add(chip->card,
+			   snd_ctl_new1(&z_master_switch, chip));
+}
+
+int z_shutdown(struct creative_chip *chip)
+{
+	unsigned int i;
+	int err = 0;
+
+	if (chip->card) {
+		for (i = 0; i < chip->npcms; i++)
+			snd_pcm_suspend_all(chip->pcms[i]);
+	}
+	mutex_lock(&chip->z.mutex);
+	WRITE_ONCE(chip->dsp_done, 0);
+	chip->z.output_valid = false;
+	chip->z.codec_valid = false;
+	creative_irq_hands_off(chip);
+	if (chip->corb_buf)
+		creative_corb_free(chip);
+	err = creative_zxr_hold_reset(chip);
+	pci_clear_master(chip->pci);
+	dev_info(chip->dev, "Z SE: shutdown, bus mastering disabled%s\n",
+		 err ? " (controller reset timed out)" : "");
+	mutex_unlock(&chip->z.mutex);
+	return err;
+}
diff --git a/cards/z/z_cards.c b/cards/z/z_cards.c
index 9f32092..acdd51e 100644
--- a/cards/z/z_cards.c
+++ b/cards/z/z_cards.c
@@ -80,6 +80,18 @@ static const struct z_seq_hw zxr_seq_hw = {
 	.pmr1_pdsns = 1,
 };
 
+
+static const struct z_seq_ops zxr_seq_ops = {
+	.pmr1 = zxr_pmr1,
+	.mute_pins = z_mute_pins,
+	.setup_output = z_setup_output,
+	.direct_route = zxr_direct_route,
+	.direct_clock = zxr_direct_clock,
+	.set_dsp_ref = z_set_dsp_playback_ref,
+	.start_streams = zxr_start_dsp_streams,
+	.gpio_command = z_gpio_command,
+};
+
 const struct z_card_desc z_cards[] = {
 	/* Sound Blaster Z: three PCI/codec subsystem pairs, one board. */
 	Z_PROFILE_ROW(Z_CARD_Z,   0x0023, 0x11020023, "Sound Blaster Z",
@@ -98,6 +110,7 @@ const struct z_card_desc z_cards[] = {
 	  .z_caps = Z_ZXR_Z_CAPS,
 	  .fx = &zxr_fx_profile,
 	  .pcm = &zxr_pcm_profile, .seq_hw = &zxr_seq_hw,
+	  .seq_ops = &zxr_seq_ops,
 	  .pincfg = zxr_pincfgs, .pincfg_count = ARRAY_SIZE(zxr_pincfgs),
 	  .gpio = NULL, .optical = &zxr_optical,
 	  .out_pins = { 2, 3, 5 }, .out_spk = { 1, 1, 0 },
diff --git a/cards/z/z_core.c b/cards/z/z_core.c
index 6288700..27db5bd 100644
--- a/cards/z/z_core.c
+++ b/cards/z/z_core.c
@@ -54,17 +54,12 @@ static int z_set_output_pin(struct creative_chip *chip, u8 nid, u16 mode);
 static int z_scp(struct creative_chip *chip, u8 module, u8 request, u32 value);
 static int z_monitor_apply(struct creative_chip *chip, bool requested);
 static void z_monitor_sync(struct creative_chip *chip);
-static int z_mute_pins(struct creative_chip *chip);
 static int z_stop_playback_route(struct creative_chip *chip);
-static int z_set_dsp_playback_ref(struct creative_chip *chip, bool on);
 static int z_restore_processed_route(struct creative_chip *chip);
-static int z_setup_output(struct creative_chip *chip, bool speakers);
 static int zxr_select_acm_hp(struct creative_chip *chip);
 static int zxr_select_rca(struct creative_chip *chip);
 static int zxr_enable_acm_hp_pins(struct creative_chip *chip);
 static int zxr_enable_rca_pins(struct creative_chip *chip);
-static int zxr_direct_clock(struct creative_chip *chip, bool high_rate);
-static int zxr_direct_route(struct creative_chip *chip, unsigned int rate);
 static int z_wake_node(struct creative_chip *chip, u8 nid, bool *stayed_asleep);
 static bool z_power_is_d0(u32 state);
 static int z_set_mic_boost(struct creative_chip *chip, u8 boost);
diff --git a/cards/z/z_dsp.c b/cards/z/z_dsp.c
index 4955dfb..273a7f0 100644
--- a/cards/z/z_dsp.c
+++ b/cards/z/z_dsp.c
@@ -31,7 +31,11 @@ static const char *z_fw_tag(struct creative_chip *chip)
 {
 	const struct z_card_desc *d = z_card(chip);
 
-	return d && d->id == Z_CARD_ZXR ? "ZxR" : "Z-family";
+	if (d && d->id == Z_CARD_ZXR)
+		return "ZxR";
+	if (d && d->id == Z_CARD_ZSE)
+		return "Z SE";
+	return "Z-family";
 }
 
 /*
diff --git a/cards/z/z_family.c b/cards/z/z_family.c
index 7da7f33..9f03833 100644
--- a/cards/z/z_family.c
+++ b/cards/z/z_family.c
@@ -8,3 +8,4 @@
 #include "z_core.c"
 #include "zxr/zxr_core.c"
 #include "z/z_route.c"
+#include "z_bringup.c"
diff --git a/cards/z/z_pcm.c b/cards/z/z_pcm.c
index 95ddd39..8bf31c0 100644
--- a/cards/z/z_pcm.c
+++ b/cards/z/z_pcm.c
@@ -900,7 +900,8 @@ static int z_pcm_prepare(struct snd_pcm_substream *substream)
 	 * as on the AE-9: PipeWire probes profiles at login, so a short-lived
 	 * 6-channel open must not flip the DSP.
 	 */
-	if (!err && path == Z_PCM_PLAYBACK && chip->z.output != Z_OUTPUT_DIRECT) {
+	if (!err && path == Z_PCM_PLAYBACK && chip->z.output != Z_OUTPUT_DIRECT &&
+	    creative_is_zxr(chip)) {
 		chip->spk_follow_ch = runtime->channels;
 		mod_delayed_work(chip->wq, &chip->spk_follow_work,
 				 msecs_to_jiffies(1500));
diff --git a/cards/z/z_seq.c b/cards/z/z_seq.c
index f75c82e..f5963d7 100644
--- a/cards/z/z_seq.c
+++ b/cards/z/z_seq.c
@@ -1216,4 +1216,217 @@ static int z_processed_route(struct creative_chip *chip)
 	return err;
 }
 
+static const struct {
+	u8 nid;
+	u32 cfg;
+} zxr_pin_configs[] = {
+	{ 0x0b, 0x01047110 },	/* Port G: line out, RCA (front L/R) */
+	{ 0x0c, 0x414510f0 },	/* S/PDIF out 1: no physical connection */
+	{ 0x0d, 0x014510f0 },	/* digital out: optical */
+	{ 0x0e, 0x41c520f0 },	/* S/PDIF in: no physical connection */
+	{ 0x0f, 0x0122711f },	/* Port A: rear headphone */
+	{ 0x10, 0x01017111 },	/* Port D: center/LFE or front-panel HP */
+	{ 0x11, 0x01017114 },	/* Port B: line/mic in 2 or rear L/R */
+	{ 0x12, 0x01a271f0 },	/* Port C: line in 1 */
+	{ 0x13, 0x908700f0 },	/* What U Hear in */
+};
+
+static int zxr_set_pin_configs(struct creative_chip *chip)
+{
+	const struct z_card_desc *d = z_card(chip);
+	const struct z_seq_hw *hw = z_seq_hw(chip);
+	unsigned int i, byte;
+	u32 cfg, got;
+	int err;
+
+	if (!d || !hw)
+		return -ENODEV;
+	for (i = 0; i < d->pincfg_count; i++) {
+		cfg = d->pincfg[i].cfg;
+		for (byte = 0; byte < 4; byte++, cfg >>= 8) {
+			err = z_write(chip, d->pincfg[i].nid,
+					AC_VERB_SET_CONFIG_DEFAULT_BYTES_0 + byte,
+					cfg & 0xff);
+			if (err)
+				return err;
+		}
+	}
+
+	/* Read back, as mainline's set_pincfg() does; a mismatch is a
+	 * diagnostic, not a reason to abort bring-up.
+	 */
+	for (i = 0; i < d->pincfg_count; i++) {
+		err = z_read(chip, hw->main_cad, d->pincfg[i].nid,
+			       AC_VERB_GET_CONFIG_DEFAULT, 0, &got);
+		if (err) {
+			dev_warn(chip->dev,
+				 "ZxR: pin 0x%02x config default read failed (%d)\n",
+				 d->pincfg[i].nid, err);
+		} else if (got != zxr_pin_configs[i].cfg) {
+			dev_warn(chip->dev,
+				 "ZxR: pin 0x%02x config default %#010x, expected %#010x\n",
+				 d->pincfg[i].nid, got,
+				 d->pincfg[i].cfg);
+		}
+	}
+	return 0;
+}
+
+static int z_prepare_codec(struct creative_chip *chip)
+{
+	/*
+	 * Port D's 10 kOhm load stays off: ctHda.inf sets only the global
+	 * PortA10KOhmLoad=1 and never PortD10KOhmLoad, so the Windows ZxR
+	 * runs with port A enabled and port D disabled (ctHda!0x9e88).
+	 * PMR1 0x18b030 is programmed after the codec reset by zxr_pmr1(),
+	 * from the decoded Windows read-modify-write (bit 4 PDSNS=1, bit 3
+	 * SNSP untouched).
+	 */
+	static const u8 flags[] = {
+		0x80 | CONTROL_FLAG_DSP_96KHZ, 0x80 | CONTROL_FLAG_DAC_96KHZ,
+		0x80 | CONTROL_FLAG_ADC_B_96KHZ, 0x80 | CONTROL_FLAG_ADC_C_96KHZ,
+		0x80 | CONTROL_FLAG_SRC_RATE_96KHZ, CONTROL_FLAG_IDLE_ENABLE,
+		CONTROL_FLAG_SPDIF2OUT,
+		0x80 | CONTROL_FLAG_PORT_A_10KOHM_LOAD,
+	};
+	const struct z_seq_hw *hw = z_seq_hw(chip);
+	const struct z_seq_ops *ops = z_card(chip) ? z_card(chip)->seq_ops : NULL;
+	bool mic_asleep = false;
+	unsigned int i;
+	int err;
+
+	if (!hw || !ops)
+		return -EOPNOTSUPP;
+	err = z_wake_codec(chip);
+	err = err ?: ops->mute_pins(chip);
+	err = err ?: z_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET,
+				   CONTROL_FLAG_IDLE_ENABLE);
+	err = err ?: creative_dsp_chipio_write(chip, 0x18b0a4, 0xc2);
+	if (err)
+		return err;
+
+	/* ca0132_init_chip() resets the main AFG twice. Require the analog
+	 * pins disabled again after reset.
+	 */
+	z_log_codec_power(chip, "before-reset", false);
+	err = z_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
+	err = err ?: z_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
+	err = err ?: z_write(chip, 1, AC_VERB_SET_POWER_STATE, AC_PWRST_D0);
+	if (!err)
+		z_log_codec_power(chip, "after-reset", false);
+	err = err ?: ops->mute_pins(chip);
+	err = err ?: ops->pmr1(chip);
+	err = err ?: zxr_set_pin_configs(chip);
+	/*
+	 * Mic nodes that were already in D3 can remain asleep after the
+	 * group reset. Wake the pin before its converter.
+	 */
+	err = err ?: z_wake_mic(chip, &mic_asleep);
+	if (mic_asleep) {
+		err = z_require_group_d0(chip);
+		if (!err) {
+			chip->z.mic_needs_setup = true;
+			dev_warn(chip->dev,
+				 "ZxR: mic still asleep; will retry on capture prepare\n");
+		}
+	}
+	if (err)
+		return err;
+	if (!mic_asleep)
+		z_log_codec_power(chip, "after-mic-d0", false);
+
+	zxr_bar2_init(chip);
+	err = z_rate(chip, z_stream_hw(chip, Z_SEQ_WUH_CONN), Z_SR_48);
+	err = err ?: z_rate(chip, 0x0b, Z_SR_48);
+	err = err ?: z_param(chip, CONTROL_PARAM_SPDIF1_SOURCE, 0);
+	err = err ?: z_param(chip, 0, 0);
+	err = err ?: z_param(chip, CONTROL_PARAM_VIP_SOURCE, 0);
+	err = err ?: z_param(chip, CONTROL_PARAM_PORTA_160OHM_GAIN, 6);
+	err = err ?: z_param(chip, CONTROL_PARAM_PORTD_160OHM_GAIN, 6);
+	if (err)
+		return err;
+	for (i = 0; i < ARRAY_SIZE(flags); i++) {
+		err = z_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET, flags[i]);
+		if (err)
+			return err;
+	}
+
+	err = z_chip_verb(chip, VENDOR_CHIPIO_CT_EXTENSIONS_ENABLE, 1);
+	err = err ?: z_write(chip, z_pin_hw(chip, Z_SEQ_DAC), 0x797, 0);
+	err = err ?: z_write(chip, z_pin_hw(chip, Z_SEQ_DAC), 0x798, 0);
+	err = err ?: z_pll(chip, 0x49, 0x88);
+	err = err ?: z_init_verbs(chip);
+	return err ?: z_set_clocks(chip);
+}
+
+static int zxr_write_src_clock(struct creative_chip *chip, u8 target)
+{
+	const struct z_seq_hw *hw = z_seq_hw(chip);
+	unsigned int unsteady = 0;
+	u32 active;
+	int err;
+
+	if (!hw)
+		return -EOPNOTSUPP;
+
+	err = creative_dsp_chipio_write(chip, hw->rca_src_ctl, target);
+	err = err ?: creative_chipio_read_pair(chip, hw->rca_src_ctl, &active, &unsteady);
+	return err ?: (active == target ? 0 : -EIO);
+}
+
+static int z_restore_processed_route(struct creative_chip *chip)
+{
+	const struct z_seq_ops *ops = z_card(chip) ? z_card(chip)->seq_ops : NULL;
+	int err;
+
+	if (!ops)
+		return -EOPNOTSUPP;
+	err = z_stop_playback_route(chip);
+	err = err ?: ops->direct_clock(chip, false);
+	err = err ?: ops->set_dsp_ref(chip, true);
+	return err ?: z_processed_route(chip);
+}
+
+static int zxr_route_init(struct creative_chip *chip, int *clock_err)
+{
+	const struct z_seq_hw *hw = z_seq_hw(chip);
+	const struct z_seq_ops *ops = z_card(chip) ? z_card(chip)->seq_ops : NULL;
+	int err;
+
+	if (!hw || !ops)
+		return -EOPNOTSUPP;
+	/* Keep the analog outputs off while programming the DSP and relays. */
+	err = ops->mute_pins(chip);
+	err = err ?: z_scp(chip, 0x96, 0x3a, 0x3f800000);
+	/* Match ca0132's mic setup before the first DSP stream allocation. */
+	err = err ?: z_set_mic1_direct(chip);
+	err = err ?: z_rate(chip, 0x05, Z_SR_96); /* MICIN2 */
+	err = err ?: z_rate(chip, 0x0e, Z_SR_96); /* MICOUT2 */
+	err = err ?: z_scp(chip, 0x80, 0x01, 0);
+	if (!err)
+		z_log_mic_state(chip, "before-start");
+	err = err ?: ops->start_streams(chip);
+	if (err)
+		return err;
+	z_log_mic_state(chip, "after-start");
+	*clock_err = zxr_write_src_clock(chip, hw->src_clock_96);
+	*clock_err = *clock_err ?: ops->gpio_command(chip, 0x004);
+	if (*clock_err == -ENODEV || creative_dead(chip))
+		return -ENODEV;
+	if (!*clock_err) {
+		chip->z.src_clock = hw->src_clock_96;
+		err = z_processed_route(chip);
+	}
+	err = err ?: z_scp(chip, 0x32, 0, 0x40000000);
+	err = err ?: z_scp(chip, 0x80, 4, 0);
+	/* Disable the two internal mic-to-output loopback paths. */
+	err = err ?: z_monitor_write(chip, false);
+	chip->z.monitor_active = false;
+	if (!err && !chip->z.mic_needs_setup) {
+		err = z_setup_mic(chip);
+		if (!err)
+			z_log_mic_state(chip, "after-mic");
+	}
+	return err;
+}
 #include "zxr/zxr_seq.c"
diff --git a/cards/z/zse/zse.c b/cards/z/zse/zse.c
index 3c99285..263f441 100644
--- a/cards/z/zse/zse.c
+++ b/cards/z/zse/zse.c
@@ -12,14 +12,12 @@
 
 static int zse_identify(struct creative_chip *chip)
 {
-	return -EOPNOTSUPP;
+	return z_identify_codec(chip, 0x11020028, "Z SE");
 }
 
 static int zse_bringup(struct creative_chip *chip)
 {
-	dev_err(chip->dev,
-		"Z SE: bring-up not implemented yet (C5-C8 pending)\n");
-	return -EOPNOTSUPP;
+	return z_bringup_minimal(chip);
 }
 
 static int zse_pcm_init(struct creative_chip *chip)
@@ -29,12 +27,12 @@ static int zse_pcm_init(struct creative_chip *chip)
 
 static int zse_controls_add(struct creative_chip *chip)
 {
-	return -EOPNOTSUPP;
+	return z_master_controls_add(chip);
 }
 
 static int zse_shutdown(struct creative_chip *chip)
 {
-	return -EOPNOTSUPP;
+	return z_shutdown(chip);
 }
 
 static const struct creative_board_ops zse_ops = {
diff --git a/cards/z/zxr/zxr.h b/cards/z/zxr/zxr.h
index 4ce517c..89c8ec0 100644
--- a/cards/z/zxr/zxr.h
+++ b/cards/z/zxr/zxr.h
@@ -45,4 +45,12 @@ struct zxr_state {
 struct creative_xcap;
 const struct creative_xcap *creative_zxr_xcap_desc(unsigned int i);
 int zxr_send_dbpro_verbs(struct creative_chip *chip);
+int zxr_pmr1(struct creative_chip *chip);
+int z_mute_pins(struct creative_chip *chip);
+int z_setup_output(struct creative_chip *chip, bool speakers);
+int zxr_direct_route(struct creative_chip *chip, unsigned int rate);
+int zxr_direct_clock(struct creative_chip *chip, bool high_rate);
+int z_set_dsp_playback_ref(struct creative_chip *chip, bool on);
+int zxr_start_dsp_streams(struct creative_chip *chip);
+int z_gpio_command(struct creative_chip *chip, u16 command);
 #endif
diff --git a/cards/z/zxr/zxr_core.c b/cards/z/zxr/zxr_core.c
index 17d686f..3689297 100644
--- a/cards/z/zxr/zxr_core.c
+++ b/cards/z/zxr/zxr_core.c
@@ -216,7 +216,7 @@ static int zxr_identify(struct creative_chip *chip)
 	return 0;
 }
 
-static int z_gpio_command(struct creative_chip *chip, u16 command)
+int z_gpio_command(struct creative_chip *chip, u16 command)
 {
 	u16 reply;
 
diff --git a/cards/z/zxr/zxr_seq.c b/cards/z/zxr/zxr_seq.c
index c7e701b..e1323ab 100644
--- a/cards/z/zxr/zxr_seq.c
+++ b/cards/z/zxr/zxr_seq.c
@@ -3,7 +3,7 @@
 // Copyright (c) 2011 Creative Technology Ltd. (original CA0132 code)
 // Included by creative_zxr_core.c for its CORB verb helpers.
 
-static int z_mute_pins(struct creative_chip *chip)
+int z_mute_pins(struct creative_chip *chip)
 {
 	static const u8 pins[] = { ZXR_ACM_HP_PIN, ZXR_REAR_HP_PIN,
 				   ZXR_FRONT_PIN, ZXR_REAR_SURR_PIN };
@@ -32,58 +32,6 @@ static void zxr_force_amps_off(struct creative_chip *chip)
 	z_set_output_pin(chip, ZXR_ACM_HP_PIN, 0);
 }
 
-static const struct {
-	u8 nid;
-	u32 cfg;
-} zxr_pin_configs[] = {
-	{ 0x0b, 0x01047110 },	/* Port G: line out, RCA (front L/R) */
-	{ 0x0c, 0x414510f0 },	/* S/PDIF out 1: no physical connection */
-	{ 0x0d, 0x014510f0 },	/* digital out: optical */
-	{ 0x0e, 0x41c520f0 },	/* S/PDIF in: no physical connection */
-	{ 0x0f, 0x0122711f },	/* Port A: rear headphone */
-	{ 0x10, 0x01017111 },	/* Port D: center/LFE or front-panel HP */
-	{ 0x11, 0x01017114 },	/* Port B: line/mic in 2 or rear L/R */
-	{ 0x12, 0x01a271f0 },	/* Port C: line in 1 */
-	{ 0x13, 0x908700f0 },	/* What U Hear in */
-};
-
-static int zxr_set_pin_configs(struct creative_chip *chip)
-{
-	unsigned int i, byte;
-	u32 cfg, got;
-	int err;
-
-	for (i = 0; i < ARRAY_SIZE(zxr_pin_configs); i++) {
-		cfg = zxr_pin_configs[i].cfg;
-		for (byte = 0; byte < 4; byte++, cfg >>= 8) {
-			err = z_write(chip, zxr_pin_configs[i].nid,
-					AC_VERB_SET_CONFIG_DEFAULT_BYTES_0 + byte,
-					cfg & 0xff);
-			if (err)
-				return err;
-		}
-	}
-
-	/* Read back, as mainline's set_pincfg() does; a mismatch is a
-	 * diagnostic, not a reason to abort bring-up.
-	 */
-	for (i = 0; i < ARRAY_SIZE(zxr_pin_configs); i++) {
-		err = z_read(chip, ZXR_MAIN_CAD, zxr_pin_configs[i].nid,
-			       AC_VERB_GET_CONFIG_DEFAULT, 0, &got);
-		if (err) {
-			dev_warn(chip->dev,
-				 "ZxR: pin 0x%02x config default read failed (%d)\n",
-				 zxr_pin_configs[i].nid, err);
-		} else if (got != zxr_pin_configs[i].cfg) {
-			dev_warn(chip->dev,
-				 "ZxR: pin 0x%02x config default %#010x, expected %#010x\n",
-				 zxr_pin_configs[i].nid, got,
-				 zxr_pin_configs[i].cfg);
-		}
-	}
-	return 0;
-}
-
 static int z_wake_node(struct creative_chip *chip, u8 nid, bool *stayed_asleep)
 {
 	return z_wake_codec_node(chip, ZXR_MAIN_CAD, nid, 0, stayed_asleep);
@@ -95,7 +43,7 @@ int creative_zxr_wake_dbpro_node(struct creative_chip *chip, u8 nid,
 	return z_wake_codec_node(chip, ZXR_DBPRO_CAD, nid, deadline, stayed_asleep);
 }
 
-static int zxr_pmr1(struct creative_chip *chip)
+int zxr_pmr1(struct creative_chip *chip)
 {
 	u32 reg, new;
 	int err;
@@ -174,92 +122,9 @@ int zxr_send_dbpro_verbs(struct creative_chip *chip)
 	return 0;
 }
 
-static int z_prepare_codec(struct creative_chip *chip)
-{
-	/*
-	 * Port D's 10 kOhm load stays off: ctHda.inf sets only the global
-	 * PortA10KOhmLoad=1 and never PortD10KOhmLoad, so the Windows ZxR
-	 * runs with port A enabled and port D disabled (ctHda!0x9e88).
-	 * PMR1 0x18b030 is programmed after the codec reset by zxr_pmr1(),
-	 * from the decoded Windows read-modify-write (bit 4 PDSNS=1, bit 3
-	 * SNSP untouched).
-	 */
-	static const u8 flags[] = {
-		0x80 | CONTROL_FLAG_DSP_96KHZ, 0x80 | CONTROL_FLAG_DAC_96KHZ,
-		0x80 | CONTROL_FLAG_ADC_B_96KHZ, 0x80 | CONTROL_FLAG_ADC_C_96KHZ,
-		0x80 | CONTROL_FLAG_SRC_RATE_96KHZ, CONTROL_FLAG_IDLE_ENABLE,
-		CONTROL_FLAG_SPDIF2OUT,
-		0x80 | CONTROL_FLAG_PORT_A_10KOHM_LOAD,
-	};
-	bool mic_asleep = false;
-	unsigned int i;
-	int err;
-
-	err = z_wake_codec(chip);
-	err = err ?: z_mute_pins(chip);
-	err = err ?: z_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET,
-				   CONTROL_FLAG_IDLE_ENABLE);
-	err = err ?: creative_dsp_chipio_write(chip, 0x18b0a4, 0xc2);
-	if (err)
-		return err;
-
-	/* ca0132_init_chip() resets the main AFG twice. Require the analog
-	 * pins disabled again after reset.
-	 */
-	z_log_codec_power(chip, "before-reset", false);
-	err = z_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
-	err = err ?: z_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
-	err = err ?: z_write(chip, 1, AC_VERB_SET_POWER_STATE, AC_PWRST_D0);
-	if (!err)
-		z_log_codec_power(chip, "after-reset", false);
-	err = err ?: z_mute_pins(chip);
-	err = err ?: zxr_pmr1(chip);
-	err = err ?: zxr_set_pin_configs(chip);
-	/*
-	 * Mic nodes that were already in D3 can remain asleep after the
-	 * group reset. Wake the pin before its converter.
-	 */
-	err = err ?: z_wake_mic(chip, &mic_asleep);
-	if (mic_asleep) {
-		err = z_require_group_d0(chip);
-		if (!err) {
-			chip->z.mic_needs_setup = true;
-			dev_warn(chip->dev,
-				 "ZxR: mic still asleep; will retry on capture prepare\n");
-		}
-	}
-	if (err)
-		return err;
-	if (!mic_asleep)
-		z_log_codec_power(chip, "after-mic-d0", false);
-
-	zxr_bar2_init(chip);
-	err = z_rate(chip, ZXR_WUH_CONN, ZXR_SR_48);
-	err = err ?: z_rate(chip, 0x0b, ZXR_SR_48);
-	err = err ?: z_param(chip, CONTROL_PARAM_SPDIF1_SOURCE, 0);
-	err = err ?: z_param(chip, 0, 0);
-	err = err ?: z_param(chip, CONTROL_PARAM_VIP_SOURCE, 0);
-	err = err ?: z_param(chip, CONTROL_PARAM_PORTA_160OHM_GAIN, 6);
-	err = err ?: z_param(chip, CONTROL_PARAM_PORTD_160OHM_GAIN, 6);
-	if (err)
-		return err;
-	for (i = 0; i < ARRAY_SIZE(flags); i++) {
-		err = z_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET, flags[i]);
-		if (err)
-			return err;
-	}
-
-	err = z_chip_verb(chip, VENDOR_CHIPIO_CT_EXTENSIONS_ENABLE, 1);
-	err = err ?: z_write(chip, ZXR_DAC, 0x797, 0);
-	err = err ?: z_write(chip, ZXR_DAC, 0x798, 0);
-	err = err ?: z_pll(chip, 0x49, 0x88);
-	err = err ?: z_init_verbs(chip);
-	return err ?: z_set_clocks(chip);
-}
-
-static int z_set_dsp_playback_ref(struct creative_chip *chip, bool on);
+int z_set_dsp_playback_ref(struct creative_chip *chip, bool on);
 
-static int zxr_start_dsp_streams(struct creative_chip *chip)
+int zxr_start_dsp_streams(struct creative_chip *chip)
 {
 	static const u8 streams[] = { 0x0c, 0x03, 0x04 };
 	unsigned int i;
@@ -502,7 +367,7 @@ static int zxr_setup_speakers(struct creative_chip *chip)
 	return err ?: z_speaker_mute(chip, false);
 }
 
-static int z_setup_output(struct creative_chip *chip, bool speakers)
+int z_setup_output(struct creative_chip *chip, bool speakers)
 {
 	return speakers ? zxr_setup_speakers(chip) : zxr_setup_headphones(chip);
 }
@@ -517,7 +382,7 @@ static int z_setup_output(struct creative_chip *chip, bool speakers)
 #define ZXR_SRC_CLOCK_192	0x83
 #define ZXR_DIRECT_MAX_PAIRS	16
 
-static int z_set_dsp_playback_ref(struct creative_chip *chip, bool on)
+int z_set_dsp_playback_ref(struct creative_chip *chip, bool on)
 {
 	enum z_dsp_playback_ref target = on ? Z_DSP_REF_OWNED : Z_DSP_REF_ABSENT;
 	int refs, host, wuh, expected, actual, err, command_err;
@@ -579,18 +444,7 @@ static int z_set_dsp_playback_ref(struct creative_chip *chip, bool on)
 	return command_err ?: err ?: -EIO;
 }
 
-static int zxr_write_src_clock(struct creative_chip *chip, u8 target)
-{
-	unsigned int unsteady = 0;
-	u32 active;
-	int err;
-
-	err = creative_dsp_chipio_write(chip, ZXR_RCA_SRC_CTL, target);
-	err = err ?: creative_chipio_read_pair(chip, ZXR_RCA_SRC_CTL, &active, &unsteady);
-	return err ?: (active == target ? 0 : -EIO);
-}
-
-static int zxr_direct_clock(struct creative_chip *chip, bool high_rate)
+int zxr_direct_clock(struct creative_chip *chip, bool high_rate)
 {
 	u8 target = high_rate ? ZXR_SRC_CLOCK_192 : ZXR_SRC_CLOCK_96;
 	unsigned int unsteady = 0;
@@ -671,7 +525,7 @@ out:
 	return err;
 }
 
-static int zxr_direct_route(struct creative_chip *chip, unsigned int rate)
+int zxr_direct_route(struct creative_chip *chip, unsigned int rate)
 {
 	u8 cp_rate;
 	unsigned int pairs;
@@ -704,52 +558,3 @@ static int zxr_direct_route(struct creative_chip *chip, unsigned int rate)
 	err = z_playback_route(chip, 0, cp_rate);
 	return err ?: zxr_direct_copy_routes(chip, pairs, rate == 192000);
 }
-
-static int z_restore_processed_route(struct creative_chip *chip)
-{
-	int err;
-
-	err = z_stop_playback_route(chip);
-	err = err ?: zxr_direct_clock(chip, false);
-	err = err ?: z_set_dsp_playback_ref(chip, true);
-	return err ?: z_processed_route(chip);
-}
-
-static int zxr_route_init(struct creative_chip *chip, int *clock_err)
-{
-	int err;
-
-	/* Keep the analog outputs off while programming the DSP and relays. */
-	err = z_mute_pins(chip);
-	err = err ?: z_scp(chip, 0x96, 0x3a, 0x3f800000);
-	/* Match ca0132's mic setup before the first DSP stream allocation. */
-	err = err ?: z_set_mic1_direct(chip);
-	err = err ?: z_rate(chip, 0x05, ZXR_SR_96); /* MICIN2 */
-	err = err ?: z_rate(chip, 0x0e, ZXR_SR_96); /* MICOUT2 */
-	err = err ?: z_scp(chip, 0x80, 0x01, 0);
-	if (!err)
-		z_log_mic_state(chip, "before-start");
-	err = err ?: zxr_start_dsp_streams(chip);
-	if (err)
-		return err;
-	z_log_mic_state(chip, "after-start");
-	*clock_err = zxr_write_src_clock(chip, ZXR_SRC_CLOCK_96);
-	*clock_err = *clock_err ?: z_gpio_command(chip, 0x004);
-	if (*clock_err == -ENODEV || creative_dead(chip))
-		return -ENODEV;
-	if (!*clock_err) {
-		chip->z.src_clock = ZXR_SRC_CLOCK_96;
-		err = z_processed_route(chip);
-	}
-	err = err ?: z_scp(chip, 0x32, 0, 0x40000000);
-	err = err ?: z_scp(chip, 0x80, 4, 0);
-	/* Disable the two internal mic-to-output loopback paths. */
-	err = err ?: z_monitor_write(chip, false);
-	chip->z.monitor_active = false;
-	if (!err && !chip->z.mic_needs_setup) {
-		err = z_setup_mic(chip);
-		if (!err)
-			z_log_mic_state(chip, "after-mic");
-	}
-	return err;
-}
diff --git a/creative_core.c b/creative_core.c
index 7a6d985..10a1321 100644
--- a/creative_core.c
+++ b/creative_core.c
@@ -4255,7 +4255,8 @@ err_hw:
 	creative_set_unloading(chip);
 	/* works the bring-up scheduled (ACM/heartbeat) must not outlive chip */
 	creative_stop_works(chip);
-	if (creative_is_zxr(chip) || (chip->corb_buf && !chip->card_gone))
+	if (creative_is_zxr(chip) || creative_has_op(chip, shutdown) ||
+	    (chip->corb_buf && !chip->card_gone))
 		creative_win_shutdown(chip, "probe failure");
 	else
 		creative_corb_free(chip);
@@ -4400,6 +4401,10 @@ static void creative_win_shutdown(struct creative_chip *chip, const char *why)
 {
 	u32 ctl;
 
+	if (creative_has_op(chip, shutdown)) {
+		chip->board->ops->shutdown(chip);
+		return;
+	}
 	if (creative_is_zxr(chip)) {
 		zxr_shutdown(chip, why);
 		return;
@@ -4540,6 +4545,10 @@ static void creative_shutdown(struct pci_dev *pdev)
 	creative_stop_works(chip);
 	if (READ_ONCE(chip->suspended))
 		return;
+	if (creative_has_op(chip, shutdown)) {
+		chip->board->ops->shutdown(chip);
+		return;
+	}
 	if (creative_is_zxr(chip)) {
 		zxr_shutdown(chip, "reboot/power-off");
 		return;
@@ -4616,6 +4625,10 @@ static int creative_suspend(struct device *dev)
 	cancel_work_sync(&chip->resume_work);
 	cancel_work_sync(&chip->dead_work);
 	snd_power_change_state(chip->card, SNDRV_CTL_POWER_D3hot);
+	if (creative_has_op(chip, shutdown)) {
+		chip->board->ops->shutdown(chip);
+		return 0;
+	}
 	/* native DSD (pcm_dsd) off: the stream is suspended already; the
 	 * app's prepare after the resume brings DSD up again */
 	creative_dsd_abort(chip, "suspend");
@@ -4653,6 +4666,16 @@ static void creative_resume_work(struct work_struct *work)
 	unsigned long flags;
 	int ret = -EIO;
 
+	if (creative_has_op(chip, bringup)) {
+		ret = chip->board->ops->bringup(chip);
+		if (ret && creative_has_op(chip, shutdown))
+			chip->board->ops->shutdown(chip);
+		else if (!ret)
+			creative_hda_writel(chip, AZX_REG_INTCTL,
+					    AZX_INT_GLOBAL_EN);
+		snd_power_change_state(chip->card, SNDRV_CTL_POWER_D0);
+		return;
+	}
 	if (creative_is_zxr(chip)) {
 		ret = zxr_bringup(chip);
 		if (ret)
```

## 11. Sources

- `02n-c6c-c8b-over-r2.md` (04k's C6c+C8b patch rebased over `b358a62`).
- `04k-c6c-c8b-combined.md` (original combined C6c+C8b patch against
  `3cde4f2`, 04j/04k resolutions).
- `01o-r1-remaining.md` and `71e446d` (R1 family `ZXR_*` → `Z_*` rename).
- `02m-r2-rename.md` and `b358a62` (R2 family `zxr_*` → `z_*` rename).
- `04j-c6c-c8b.md` (landing order and conflict resolutions).
- `01l-c6c.md` (C6c sequence split and ZxR gate).
- `04i-c8b.md` (C8b bring-up, dmesg/refusals, S1/S2, `z_probe_ready`,
  pcm0p-only correction, hardware unknowns).
- `04l-s1-pcm0p.md` (S1 PCM 0 playback-only contract).
- `05m-zse-matrix.md`, `05q-z-enable-guard.md`, `scripts/z/z-enable`.
- Verification trees: `/tmp/opencode/02o-wt` (resolution),
  `/tmp/opencode/02o-verify` (clean apply/build/rollback),
  `/tmp/opencode/02o-base` (naming-audit baseline).
