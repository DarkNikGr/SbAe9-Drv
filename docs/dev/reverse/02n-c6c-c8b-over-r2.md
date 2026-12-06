# 02n — combined C6c+C8b rebased over R2 (`b358a62`)

Status: **apply-checkable, build-checked, statically gated; not runtime-
tested on the rebased module.** This is the 04k combined C6c+C8b patch
re-resolved against `b358a62` (`z: rename family zxr_* functions/types to
z_* (R2)`). The C6c/C8b behavior and the 04j/04k resolutions are preserved;
the moved/added code was renamed only where R2 had already renamed the
family API. No source in `/home/darknik/work/zxr-final` was modified (the
edits and builds were in detached temporary worktrees). No QEMU/VM was
started and the rebased `.ko` was **not** installed or loaded. This
document is the only file written.

## 1. Result

| Check | Result |
|---|---|
| Base | `b358a62` (`z: rename family zxr_* functions/types to z_* (R2)`) |
| Input | 04k combined C6c+C8b patch against `3cde4f2` |
| Patch | one patch, 14 changed files, +523/−219, 1003 lines, 34248 bytes |
| `git apply --check` on clean `b358a62` | **0** |
| `git apply --check --whitespace=error` | **0** (includes new `cards/z/z_bringup.c`) |
| `git apply` on clean `b358a62` | **0** |
| `make -j4` (fresh apply, kernel 7.3.6-200.fc44.x86_64) | **0**, `.ko` linked, no `error:`/`warning:` |
| `git diff --check` after apply | **0** |
| `git apply -R --check` on the patched tree | **0** |
| New file `cards/z/z_bringup.c` | 234 lines, ends `}\n`, no trailing whitespace |
| ZxR static acceptance gate | **12/12 PASS** (§5.1) |
| Z SE S1 contract, static | **PASS**, pcm0p only, `z_probe_ready` bit 4 (§6) |
| Rebased module runtime | **not run**; read-only acceptance was the installed 0.14.0 module (§5.3) |

Patch identity:

```text
1003 lines, 34248 bytes
sha256 0a89115b260aea071fe27928119f9c865a3a84acdff779b6f723ee5f6cd4586e
```

The file count and +/- line count are identical to 04k (14 files,
+523/−219); only the contents of the changed lines differ, due to R2.

## 2. Inputs and the conflict surface

- **04k** (`04k-c6c-c8b-combined.md`): the combined C6c+C8b patch against
  `3cde4f2`, already carrying the 04j §3.2–§4 and 04k §3.1–§3.4
  resolutions.
- **R2** (`02m-r2-rename.md`, landed as `b358a62`): a pure family rename
  `zxr_*` → `z_*` in the six family files plus call-site updates in
  `cards/z/zxr/*` and `creative_core.c`. It keeps card-only `zxr_*` names
  (`chip->zxr.*`, `zxr_direct_*`, `zxr_line_in_*`, 600-ohm/ACM/RCA,
  `zxr_optical_*`, `zxr_bar2_init`, `zxr_spk_delay_val`,
  `zxr_headphone_jack`, the ZxR profile/data tables).
- **Base identity**: `b358a62` is `3cde4f2` plus the 04j docs and R2; the
  source diff `3cde4f2..b358a62` is exactly the R2 rename (12 source files)
  and nothing else. A later `7f782ec` ("docs: record ...") appeared while
  this document was being written; it is docs-only and
  `git diff b358a62 7f782ec -- cards/z cards/common/pcm.c creative_core.c`
  is empty, so the source is the same as this base.

Applying 04k to `b358a62` with `git apply --reject` produced three hard
conflicts and needed a rename pass on the parts 04k adds:

| Path | 04k hunks | Rebase work |
|---|---|---|
| `cards/z/z_core.c` | 1 rejected | delete the five `static` forwards whose definitions became non-static |
| `cards/z/zxr/zxr_core.c` | 1 rejected | `static z_gpio_command` → `z_gpio_command` |
| `cards/z/zxr/zxr_seq.c` | 7 rejected, 2 applied | linkage changes + remove the moved bodies |
| `cards/z/z_seq.c` | applied | rename the appended C6c block to the R2 names |
| `cards/z/z_bringup.c` | applied (new) | rename the C8b call sites to the R2 names |
| `cards/z/z_cards.c` | applied | rename the `zxr_seq_ops` hook values |
| `cards/z/zxr/zxr.h` | applied | rename four prototypes |
| `cards/z/z.h`, `z_dsp.c`, `z_family.c`, `z_pcm.c`, `zse/zse.c`, `cards/common/pcm.c`, `creative_core.c` | applied | no rename needed |

The other 04k files were byte-for-byte applicable because R2 did not touch
the lines they change.

## 3. How the rebased patch was produced

```sh
cd /home/darknik/work/zxr-final
git worktree add --detach /tmp/opencode/02n-wt b358a62
cd /tmp/opencode/02n-wt
# extract the fenced diff from 04k-c6c-c8b-combined.md
git apply --reject /tmp/opencode/04k-combined.patch
# resolutions 3.1-3.4 below
make -j4                                       # rc 0
git diff --check                               # rc 0
git add -N cards/z/z_bringup.c
git diff --no-color > /tmp/opencode/02n-rebased.patch
```

### 3.1 `z_core.c`: remove the clashing static forwards

04k removes the file-scope `static` forwards for the five functions C6c
makes module-internal. After R2 those declarations are:

```diff
-static int z_mute_pins(struct creative_chip *chip);
 static int z_stop_playback_route(struct creative_chip *chip);
-static int z_set_dsp_playback_ref(struct creative_chip *chip, bool on);
 static int z_restore_processed_route(struct creative_chip *chip);
-static int z_setup_output(struct creative_chip *chip, bool speakers);
...
-static int zxr_direct_clock(struct creative_chip *chip, bool high_rate);
-static int zxr_direct_route(struct creative_chip *chip, unsigned int rate);
```

`z_restore_processed_route` stays declared `static`: C6c moves its
definition to `z_seq.c` but keeps it file-scope, and `z_core.c` is included
earlier in the same translation unit. `z_stop_playback_route` and all other
static forwards stay. The five live functions are declared through
`zxr.h`, which `z_core.c` sees via `creative.h`.

### 3.2 `zxr_core.c`: non-static GPIO hook

```diff
-static int z_gpio_command(struct creative_chip *chip, u16 command)
+int z_gpio_command(struct creative_chip *chip, u16 command)
```

This is the 04k §3.1 change with the R2 name. `zxr.h` already declares it
after the rebase, so no export is added.

### 3.3 `zxr_seq.c`: linkage and removal of the moved bodies

The two hunks that applied were the `zxr_direct_clock()` /
`zxr_direct_route()` linkage changes (and the removal of
`zxr_write_src_clock()`). The seven rejected hunks were resolved as:

- `static int z_mute_pins` → `int z_mute_pins` (R2 name),
- remove the local `zxr_pin_configs[]` table and the old
  `zxr_set_pin_configs()` body (moved to `z_seq.c`),
- `static int zxr_pmr1` → `int zxr_pmr1` (card-only name kept),
- remove the old `z_prepare_codec()` body (moved to `z_seq.c`),
- `static int z_setup_output` → `int z_setup_output`,
- `static int z_set_dsp_playback_ref(...)` forward and definition →
  `int z_set_dsp_playback_ref(...)`,
- `static int zxr_start_dsp_streams` → `int zxr_start_dsp_streams`
  (card-only name kept),
- remove the tail `z_restore_processed_route()` and `zxr_route_init()`
  bodies (moved to `z_seq.c`).

The file now ends exactly with the closing brace of `zxr_direct_route()`
(`... rate == 192000);\n}\n`), so the 04j §3.4 / 04k §3.3 EOF whitespace
fix is preserved.

Final linkage of the sequence API:

| Function | Name after rebase | Linkage |
|---|---|---|
| `z_mute_pins` | `z_mute_pins` | module-internal (`z_cards.c`, `zxr.h`) |
| `zxr_pmr1` | `zxr_pmr1` | module-internal (`zxr.h`) |
| `z_setup_output` | `z_setup_output` | module-internal (`zxr.h`) |
| `z_set_dsp_playback_ref` | `z_set_dsp_playback_ref` | module-internal (`zxr.h`) |
| `zxr_start_dsp_streams` | `zxr_start_dsp_streams` | module-internal (`zxr.h`) |
| `zxr_direct_clock` | `zxr_direct_clock` | module-internal (`zxr.h`) |
| `zxr_direct_route` | `zxr_direct_route` | module-internal (`zxr.h`) |
| `z_gpio_command` | `z_gpio_command` | module-internal (`zxr.h`) |
| `z_prepare_codec` | `z_prepare_codec` | static, moved to `z_seq.c` |
| `z_restore_processed_route` | `z_restore_processed_route` | static, moved to `z_seq.c` |
| `zxr_set_pin_configs` | `zxr_set_pin_configs` | static, moved to `z_seq.c` |
| `zxr_write_src_clock` | `zxr_write_src_clock` | static, moved to `z_seq.c` |
| `zxr_route_init` | `zxr_route_init` | static, moved to `z_seq.c` |

### 3.4 Rename pass on the appended C6c block and the new C8b file

The 04k patch adds code written before R2. Applying R2's mapping to that
code is the semantic part of this rebase; it changed 59 identifier
occurrences (43 in the appended `z_seq.c` block, 16 in `z_bringup.c`):

| 04k name | Rebased name |
|---|---|
| `zxr_prepare_codec` | `z_prepare_codec` |
| `zxr_restore_processed_route` | `z_restore_processed_route` |
| `zxr_chip_verb` | `z_chip_verb` |
| `zxr_write` / `zxr_read` | `z_write` / `z_read` |
| `zxr_rate` / `zxr_param` / `zxr_pll` | `z_rate` / `z_param` / `z_pll` |
| `zxr_init_verbs` / `zxr_set_clocks` | `z_init_verbs` / `z_set_clocks` |
| `zxr_wake_codec` / `zxr_wake_mic` | `z_wake_codec` / `z_wake_mic` |
| `zxr_require_group_d0` | `z_require_group_d0` |
| `zxr_log_codec_power` / `zxr_log_mic_state` | `z_log_codec_power` / `z_log_mic_state` |
| `zxr_stop_playback_route` / `zxr_processed_route` | `z_stop_playback_route` / `z_processed_route` |
| `zxr_scp` / `zxr_set_mic1_direct` | `z_scp` / `z_set_mic1_direct` |
| `zxr_monitor_write` / `zxr_setup_mic` | `z_monitor_write` / `z_setup_mic` |
| `zxr_codec_id` | `z_codec_id` |
| `zxr_set_volume` | `z_set_volume` |
| `zxr_master_volume` / `zxr_master_switch` | `z_master_volume` / `z_master_switch` |

Deliberately kept `zxr_*`: `zxr_pin_configs`, `zxr_set_pin_configs`,
`zxr_bar2_init`, `zxr_write_src_clock`, `zxr_route_init`, `zxr_pmr1`,
`zxr_direct_clock`, `zxr_direct_route`, `zxr_start_dsp_streams`. These are
the card-only sequence/data names R2 left alone; `zxr_set_pin_configs`
cannot become `z_set_pin_configs` because that name already belongs to the
Z route helper in `cards/z/z/z_route.c`.

`z_cards.c`'s hook table and `zxr.h`'s prototypes were updated with the
same mapping:

```c
static const struct z_seq_ops zxr_seq_ops = {
	.pmr1 = zxr_pmr1,
	.mute_pins = z_mute_pins,
	.setup_output = z_setup_output,
	.direct_route = zxr_direct_route,
	.direct_clock = zxr_direct_clock,
	.set_dsp_ref = z_set_dsp_playback_ref,
	.start_streams = zxr_start_dsp_streams,
	.gpio_command = z_gpio_command,
};
```

### 3.5 04j/04k resolutions preserved

| Resolution | State in the rebased tree |
|---|---|
| 04j §3.2 / 04k §3.2 remove five static forwards | done, with R2 names (§3.1) |
| 04j §3.3 / 04k §3.3 EOF blank-line trim | done, `git diff --check` = 0 |
| 04k §3.1 non-static GPIO hook | done, `z_gpio_command` (§3.2) |
| 04k §3.4 `z.h` prototypes below the inlines | applied verbatim; ends up after `z_stream_hw()` |
| 04k §8.2 pin-readback comparison bug | **preserved** (the moved helper still compares against `zxr_pin_configs[i].cfg`) |
| 04k §8.4 double blank line before `zxr_seq_ops` | preserved |

## 4. Verification

### 4.1 One-shot apply on a fresh `b358a62`

```sh
git worktree add --detach /tmp/opencode/02n-verify b358a62
cd /tmp/opencode/02n-verify
git apply --check /tmp/opencode/02n-rebased.patch                 # rc 0
git apply --check --whitespace=error /tmp/opencode/02n-rebased.patch # rc 0
git apply /tmp/opencode/02n-rebased.patch                         # rc 0
```

The same check also passes on the docs-only `7f782ec` (`rc 0`), whose
source is identical to `b358a62`.

The created `cards/z/z_bringup.c` is 234 lines; its trailing bytes are
`}\n`; a direct scan (`grep -nP '[ \t]+$'`) finds no trailing whitespace.

### 4.2 Clean build

```sh
make -j4
```

Result: `rc 0`, kernel `7.3.6-200.fc44.x86_64`; `creative_core.o`,
the `cards/common/*` objects, the AE objects,
`snd-hda-codec-creative.o` and the final `.ko` all built; `MODPOST` and the
link ran; no `error:` and no `warning:` in the log.

The built module carries the new C8b entry points and the R2 linkage:

```text
T z_bringup_minimal
T z_hda_start
T z_identify_codec
T z_master_controls_add
t z_prepare_codec
T z_shutdown
r zxr_seq_ops
T z_gpio_command          T z_mute_pins
T z_set_dsp_playback_ref  T z_setup_output
T zxr_direct_clock        T zxr_direct_route
T zxr_pmr1                t zxr_set_pin_configs
T zxr_start_dsp_streams
```

`modinfo` on the built module shows `z_probe_ready` (uint) and the three
Z-family parameters. This is the evidence that the rebased C8b path is in
the build; it is not evidence that it binds a Z SE.

### 4.3 Diff and whitespace

```sh
git diff --check        # rc 0
```

Because `z_bringup.c` is a new untracked file after a plain `git apply`,
its whitespace gate is the `--whitespace=error` apply above plus the direct
scan. Reverse application on the patched tree also passes:

```sh
git apply -R --check /tmp/opencode/02n-rebased.patch   # rc 0
```

## 5. ZxR acceptance gate

### 5.1 Static invariants (all PASS)

Checked in the patched `02n-verify` tree:

| Invariant | Evidence |
|---|---|
| `creative_board_zxr.ops` still contains only `.pcm_init` | `cards/z/zxr/zxr_core.c:887-889` |
| Only the ZxR descriptor sets `.seq_ops`; Z/Zx/Z SE rows stay NULL | `cards/z/z_cards.c:113`; one `.seq_ops =` in the file |
| `0028` is not in `creative_pci_tbl[]` | `creative_core.c:284-294` (AE-9, AE-7, `0033` only) |
| AE stream base/tag is gated on `CREATIVE_FAMILY_AE`; Z/ZxR skip it | `cards/common/pcm.c:3843` |
| Speaker-follow work still requires `creative_is_zxr()` | `cards/z/z_pcm.c:903-905` |
| `z_fw_tag()` still returns `ZxR` for `Z_CARD_ZXR` | `cards/z/z_dsp.c:34-35` |
| ZxR call order unchanged: `z_prepare_codec()` then `zxr_route_init()` | `cards/z/zxr/zxr_core.c:716,731` |
| ZxR sequence hooks resolve to the renamed/moved definitions | `zxr_seq_ops` + `zxr.h`; build links |

Consequences:

- Every C8b root branch (`creative_has_op(chip, shutdown/bringup)`) is
  false for ZxR, so `creative_win_shutdown()`, `creative_shutdown()`,
  `creative_suspend()` and `creative_resume_work()` fall through to the
  existing `zxr_shutdown()` / `zxr_bringup()` paths.
- `z_probe_ready` gains bit 8 on a ZxR probe (the board is family Z), which
  is the documented "ZxR bit" in 04k §6.4; it has no control-flow effect.
- The `zxr_seq_ops` table is populated exactly as C6c intended. No Z/Zx/Z
  SE descriptor gets the hook table, so their `seq_ops` remains NULL.

### 5.2 Read-only acceptance run

`tests/zxr-acceptance.sh --read-only` was run in the verification worktree:

```text
Steps:  7 PASS, 0 FAIL, 5 SKIP  (12 steps)
Checks: 86 PASS, 0 FAIL, 4 SKIP
RESULT: PASS
```

This exercised the test harness and the **installed** module/card
(`0.14.0-zxr`, srcversion `40ED5710D2363620D210FAE`), not the rebased build
(srcversion `F4A4D3EFC01DE43927B3898`). It is a rig/baseline check only;
the patched `.ko` was not installed, so it is **not** evidence for the
patch. The live machine has a ZxR (`/proc/asound/cards` id `ZxR`, driver
`SB-ZxR`) and an AE-9; neither was reloaded or reconfigured.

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

The rebased tree keeps the C8b contract; these are static findings, not a
hardware result.

### 6.1 pcm0p only

- `zse_pcm_init()` calls `z_pcm_init_base()` (`cards/z/zse/zse.c:23-26`).
- The Z default profile has `pcm0_capture = false`
  (`cards/z/z_pcm.c:26`), so `snd_pcm_new()` gets one playback and zero
  capture substreams (`cards/z/z_pcm.c:1034`).
- No other `snd_pcm_new()` runs on the Z SE path; `z_pcm_init_base()` only
  creates device 0. Therefore `pcm0p` exists; `pcm0c` does **not**; PCM
  1/2/3/4/5/6 are absent.
- `z_pcm.c`'s speaker-follow job is ZxR-only (§5.1), so Z SE queues no
  delayed AE/ZxR speaker work.

### 6.2 Controls

`zse_controls_add()` calls `z_master_controls_add()`, which adds exactly
`z_master_volume` and `z_master_switch`. The common probe adds the
read-only `Card Model` before `snd_card_register()`. Expected
`amixer scontrols`: `Master Playback Volume`, `Master Playback Switch`,
`Card Model`. Volume range 0..90, default 54 (−36 dB), mute/unmute reads
back; `aplay -D "plughw:$CARD,0" -f S16_LE -r 48000 -c 2 -d 2 /dev/zero`
runs.

### 6.3 `z_probe_ready` bit 4

`enum z_card_id` is `Z=0, Zx=1, Z SE=2, ZxR=3`
(`cards/z/z.h:53-58`), so `BIT(Z_CARD_ZSE)` is **4** and the module
parameter is:

```text
z_probe_ready:Z-family cards with a completed probe (BIT: Z=1, Zx=2, Z SE=4, ZxR=8)
```

`creative_core.c` sets the bit only after `snd_card_register()` succeeds
(`creative_core.c:4213-4217`), i.e. after bring-up, PCM 0 and the Master
controls. Expected read-back after a successful first probe:

```sh
cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready
# 4        (12 if a ZxR bit 8 is set in the same module load)
```

A failed bring-up, wrong codec, missing `ctefx.bin`, PCM failure or control
failure on a fresh module load leaves bit 4 clear. `scripts/z/z-enable`
agrees: `card_bit zse` is 2 and it tests `val & (1 << 2)`.

### 6.4 dmesg strings (verified present in the rebased source)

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

The `Z SE: DSP ready` tag comes from the C8b `z_fw_tag()` addition
(`cards/z/z_dsp.c:36-37`). Optional/board-dependent lines remain as in
`04i` §4.

### 6.5 Loading and the old pcm0c expectation

```sh
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative z_family=1 z_hw_stage=2
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
echo snd-hda-codec-creative | sudo tee /sys/bus/pci/devices/$BDF/driver_override
echo $BDF | sudo tee /sys/bus/pci/drivers_probe
```

The test correction is still incomplete in the `b358a62` tree:
`tests/z-family-probe.sh:273` requires `pcm0p && pcm0c`, and
`05m-zse-matrix.md` says both exist at S1 in its detailed section (even
though its S1 preamble says playback-only). A concurrent workstream is
editing both files. Treat `pcm0c` as SKIP at S1; do not set
`pcm0_capture = true` to satisfy the old test.

## 7. Rollback

In the integration worktree:

```sh
git apply -R /tmp/opencode/02n-rebased.patch
make -j4
```

or discard the worktree / reset to the base:

```sh
git reset --hard b358a62
make -j4
```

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
   values match, so the ZxR gate is unaffected; fix it to compare
   `d->pincfg[i].cfg` before reusing the helper for Z/Zx.
3. **Naming-audit regression (+21, expected R1/R3 backlog).**
   `tests/z-family-names.sh` on `b358a62` reports 688 offending lines in
   9 files; on the rebased tree it reports 709 in 10 files (+21):
   `z_bringup.c` +9 (new file), `z_seq.c` +8 (moved block),
   `z_cards.c` +6 (`zxr_seq_ops` initializer), `z_core.c` −2. This is the
   R1 uppercase `ZXR_*` and R3 data-move backlog, not an apply/build
   failure. R3 must also account for the new `z_bringup.c`.
4. **Cosmetic double blank line.** C6c's `z_cards.c` hunk leaves two blank
   lines between `zxr_seq_hw` and `zxr_seq_ops`; `git diff --check` does
   not flag it and it was preserved from 04k.
5. **pcm0c in the old S1 script/matrix** (§6.5). At `b358a62` the script
   and the matrix body still require it; that needs correcting (a
   concurrent workstream is already editing them) before they are a strict
   S1 gate.
6. **`z_probe_ready` is set-only in this patch.** There is no clear of bit
   4 at the start of a Z SE probe (that is C8c/05s); a failed re-probe
   after a successful probe in the same module load can leave a stale bit
   set. `modprobe -r` resets the parameter, and the first probe path is
   unaffected.
7. **No runtime evidence for the rebased module.** Nothing here was
   installed or loaded; S1/S2, the ZxR hardware acceptance suite and the
   SBC/AudioMon unit suites remain the real gates. The `--read-only`
   acceptance PASS in §5.2 was the installed 0.14.0 module, not this
   build.
8. **Stale comments / skeleton prose.** `cards/z/zse/zse.c` still says
   "Build-only skeleton ... return -EOPNOTSUPP until C5-C8", and three
   comments still name pre-R2 functions (`zxr_prepare_codec`,
   `zxr_restore_processed_route`, `zxr_set_volume`). They are
   non-functional and were left untouched to keep the patch mechanical.
9. **Shared checkout moved during this work.** Every edit and build here
   used detached worktrees at `b358a62`. While this document was being
   written the shared checkout advanced to `7f782ec` (docs-only, source
   identical to `b358a62`) and then acquired **uncommitted R3 changes** in
   `cards/z/*`, `tests/z-family-probe.sh` and several reverse docs from
   another workstream. This patch is against the committed `b358a62`
   source, not against those dirty files; rebase again if R3 lands before
   this patch is applied.

## 9. Apply the patch

Extract the fenced `diff` block from this file:

```sh
python3 - <<'EOF'
import pathlib, re
s = pathlib.Path("docs/dev/reverse/02n-c6c-c8b-over-r2.md").read_text()
m = re.search(r"^```diff\n(diff --git .*?)^```$", s, re.S | re.M)
assert m, "patch block not found"
pathlib.Path("/tmp/02n-c6c-c8b-over-r2.patch").write_text(m.group(1))
EOF

git worktree add --detach /tmp/02n-c6c-c8b b358a62
cd /tmp/02n-c6c-c8b
git apply --check /tmp/02n-c6c-c8b-over-r2.patch
git apply /tmp/02n-c6c-c8b-over-r2.patch
make -j4
git diff --check
```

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
index 9172708..e3488e0 100644
--- a/cards/z/z.h
+++ b/cards/z/z.h
@@ -321,6 +321,9 @@ struct z_seq_ops {
 	int (*setup_output)(struct creative_chip *chip, bool speakers);
 	int (*direct_route)(struct creative_chip *chip, unsigned int rate);
 	int (*set_dsp_ref)(struct creative_chip *chip, bool on);
+	int (*direct_clock)(struct creative_chip *chip, bool high_rate);
+	int (*start_streams)(struct creative_chip *chip);
+	int (*gpio_command)(struct creative_chip *chip, u16 command);
 	int (*dbpro_prepare)(struct creative_chip *chip);
 	int (*line_in_prepare)(struct creative_chip *chip);
 	void (*line_in_restore)(struct creative_chip *chip);
@@ -400,8 +403,14 @@ static inline u8 z_stream_hw(const struct creative_chip *chip,
 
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
index 0000000..560c45d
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
+		chip->z.volume[0] = ZXR_VOLUME_DEFAULT;
+		chip->z.volume[1] = ZXR_VOLUME_DEFAULT;
+		chip->z.muted = false;
+	}
+	chip->z.codec_valid = false;
+	chip->z.streams_touched = false;
+	chip->z.output_valid = false;
+	chip->z.output = ZXR_SPEAKERS;
+	chip->z.playback_nid = 0;
+	chip->z.processed_route_ready = false;
+	chip->z.src_clock = 0;
+	chip->z.wuh_pin_touched = false;
+	chip->z.dsp_playback_ref = ZXR_DSP_REF_ABSENT;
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
+		chip->z.output = ZXR_SPEAKERS;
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
index da14c6c..3be1702 100644
--- a/cards/z/z_core.c
+++ b/cards/z/z_core.c
@@ -56,17 +56,12 @@ static int z_set_output_pin(struct creative_chip *chip, u8 nid, u16 mode);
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
index c1c7912..2cc93e3 100644
--- a/cards/z/z_pcm.c
+++ b/cards/z/z_pcm.c
@@ -900,7 +900,8 @@ static int z_pcm_prepare(struct snd_pcm_substream *substream)
 	 * as on the AE-9: PipeWire probes profiles at login, so a short-lived
 	 * 6-channel open must not flip the DSP.
 	 */
-	if (!err && path == ZXR_PCM_PLAYBACK && chip->z.output != ZXR_DIRECT) {
+	if (!err && path == ZXR_PCM_PLAYBACK && chip->z.output != ZXR_DIRECT &&
+	    creative_is_zxr(chip)) {
 		chip->spk_follow_ch = runtime->channels;
 		mod_delayed_work(chip->wq, &chip->spk_follow_work,
 				 msecs_to_jiffies(1500));
diff --git a/cards/z/z_seq.c b/cards/z/z_seq.c
index 2c4da5a..a0e5904 100644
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
index f539c4b..373830f 100644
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
index c26097d..6dc755c 100644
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
 	enum z_dsp_playback_ref target = on ? ZXR_DSP_REF_OWNED : ZXR_DSP_REF_ABSENT;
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

- `04k-c6c-c8b-combined.md` (combined C6c+C8b patch against `3cde4f2`,
  04j/04k resolutions).
- `02m-r2-rename.md` and `b358a62` (R2 family `zxr_*` → `z_*` rename).
- `04j-c6c-c8b.md` (landing order and conflict resolutions).
- `01l-c6c.md` (C6c sequence split and ZxR gate).
- `04i-c8b.md` (C8b bring-up, dmesg/refusals, S1/S2, `z_probe_ready`,
  pcm0p-only correction, hardware unknowns).
- `05m-zse-matrix.md`, `05q-z-enable-guard.md`, `scripts/z/z-enable`.
- Verification trees: `/tmp/opencode/02n-wt` (resolution),
  `/tmp/opencode/02n-verify` (clean apply + build),
  `/tmp/opencode/02n-base` (naming-audit baseline).
