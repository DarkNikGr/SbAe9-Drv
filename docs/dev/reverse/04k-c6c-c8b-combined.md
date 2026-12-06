# 04k — one combined C6c + C8b patch against `3cde4f2`

Status: **apply-checkable, build-checked, not hardware-tested.** The patch
below is the resolved result of applying C6c (`01l-c6c.md`) and then C8b
(`04i-c8b.md`) on `3cde4f2`, with the conflict resolutions from
`04j-c6c-c8b.md`. It was applied and built in temporary worktrees only; no
source was modified by this workstream and no QEMU/VM or hardware was run.
This document is the only file written. The shared checkout had concurrent
uncommitted changes from another workstream at write time (see §8.7); the
verification worktrees were detached at `3cde4f2` and unaffected.

## 1. Result

| Check | Result |
|---|---|
| Base | `3cde4f2` (`test: add the Z-family naming audit`) |
| Base source vs `5b840f3` (C7b/C7c) | identical for `cards/` and `creative_core.c` (docs/tests only in between) |
| Patch | one patch, 14 changed files, +523/−219, 1003 lines |
| `git apply --check` on clean `3cde4f2` | **0** |
| `git apply --check --whitespace=error` | **0** (includes the new `cards/z/z_bringup.c`) |
| `git apply` on clean `3cde4f2` | **0** |
| `make -j4` (fresh apply, kernel 7.3.6-200.fc44.x86_64) | **0**, `snd-hda-codec-creative.ko` linked, no warnings/errors |
| `git diff --check` after apply | **0** |
| `git apply -R --check` on the patched tree | **0** |
| Sequential C6c→C8b tree vs one-shot combined apply | all 14 files byte-identical (`cmp`) |
| ZxR behavior | unchanged by construction; hardware suite **not run** |
| Z SE S1 | **not run**; expected PCM 0 playback + Master controls only |

Patch identity:

```text
1003 lines, 34544 bytes
sha256 279ef51858a0aab1fd282502a5baf06b2798d0537e81556523a0d96ac74fc617
```

## 2. Inputs and base

- **C6c**: `01l-c6c.md` §1 (final sequence split: `zxr_set_pin_configs`,
  `zxr_prepare_codec`, `zxr_write_src_clock`, `zxr_restore_processed_route`,
  `zxr_route_init`; new `seq_ops` hooks `direct_clock`, `start_streams`,
  `gpio_command`; `zxr_seq_ops` in `z_cards.c`).
- **C8b**: `04i-c8b.md` §12 (new `cards/z/z_bringup.c`, Z SE bring-up,
  PCM 0, Master controls, root shutdown/bringup dispatch, PCM-base gate).
- **Resolutions**: `04j-c6c-c8b.md` §3.2–§4.

`3cde4f2` was requested as the base. The checkout HEAD at test time was
`14e9d8b` (the 04j doc commit); `git diff 5b840f3 3cde4f2 -- cards
creative_core.c` is empty, and `14e9d8b` adds only docs, so the source used
here is the same C7b/C7c source that 04j rebased against.

Recommended landing order remains:

```text
C7b/C7c base (5b840f3)  ->  C6c  ->  C8b
```

This patch delivers both steps as one change against `3cde4f2`.

## 3. How the combined patch was produced

Worktree used for the sequential resolution:

```sh
cd /home/darknik/work/zxr-final
git worktree add --detach /tmp/opencode/04k-wt 3cde4f2
cd /tmp/opencode/04k-wt
```

C6c was extracted from `01l-c6c.md` §1 (the patch there has no `diff --git`
headers; it starts with `--- a/cards/z/z.h`). C8b was extracted from
`04i-c8b.md` §12.

```sh
git apply --reject /tmp/opencode/c6c.patch   # only zxr_core.c rejected
# resolutions 3.1-3.3 below
make -j4                                     # rc 0
git diff --check                             # rc 0
git apply --reject /tmp/opencode/c8b.patch   # only z.h rejected
# resolution 3.4 below
make -j4                                     # rc 0
git diff --check                             # rc 0
```

The combined patch is the final tree diff against `3cde4f2`, with the new
file force-added as intent-to-add so it is included:

```sh
git add -N cards/z/z_bringup.c
git diff --no-color > /tmp/opencode/04k-combined.patch
```

### 3.1 Non-static `zxr_gpio_command`

C6c's `zxr_core.c` hunk is context-only on this base (C7b/C7c left one blank
line where C6c's context expects two). The rejected hunk was dropped and
only the linkage change was made:

```diff
--- a/cards/z/zxr/zxr_core.c
+++ b/cards/z/zxr/zxr_core.c
@@
-static int zxr_gpio_command(struct creative_chip *chip, u16 command)
+int zxr_gpio_command(struct creative_chip *chip, u16 command)
 {
 	u16 reply;
```

The `zxr.h` prototype added by C6c already declares it; no export is added.

### 3.2 Remove the conflicting `z_core.c` static forwards

C6c makes five functions module-internal non-static (declared in `zxr.h`).
C7b/C7c's `z_core.c` still had file-scope `static` forwards for them, which
is a hard error after C6c. These five lines were removed from the
forward-declaration block; every other static forward stays:

```diff
-static int zxr_mute_pins(struct creative_chip *chip);
-static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on);
-static int zxr_setup_output(struct creative_chip *chip, bool speakers);
-static int zxr_direct_clock(struct creative_chip *chip, bool high_rate);
-static int zxr_direct_route(struct creative_chip *chip, unsigned int rate);
```

Not removed: `zxr_direct_pin`, `zxr_set_output_pin`, `zxr_scp`,
`zxr_monitor_*`, `zxr_stop_playback_route`, `zxr_restore_processed_route`,
`zxr_select_*`, `zxr_wake_node`, `zxr_set_mic_boost`, `zxr_set_capture`,
`zxr_outfx_*`, `zxr_line_in_*`.

### 3.3 Trim the C6c EOF blank line

C6c's `zxr_seq.c` deletion leaves a trailing blank line, which
`git diff --check` reports as `new blank line at EOF`. The file now ends
exactly with the closing brace of `zxr_direct_route`:

```text
... zxr_direct_copy_routes(chip, pairs, rate == 192000);\n}\n
```

This is the only whitespace fix needed for `git diff --check`.

### 3.4 Move the C8b `z.h` prototypes below the inlines

C8b's `z.h` hunk was written against `81057cf`, where
`z_card()`/`z_pcm_init_base()`/`z_pcm_profile()` were contiguous. On
`3cde4f2` the `z_seq_hw`/`z_pin_hw`/`z_stream_hw` inline helpers sit between
`z_card()` and the PCM prototypes, so the hunk's context no longer exists.
Resolution: add the missing blank line after the `z_stream_hw()` inline and
insert the five C8b prototypes in the declaration block, after
`z_pcm_profile()` and before `z_pcm_xcap_desc()`:

```diff
@@ static inline u8 z_stream_hw(...)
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

No other C8b file needed a conflict edit. C8b's new `z_bringup.c`, the
`z_family.c` include, `z_dsp.c`, `z_pcm.c`, `zse.c`, `cards/common/pcm.c`
and `creative_core.c` all applied cleanly on C6c.

## 4. Verification

### 4.1 One-shot apply on a fresh `3cde4f2`

```sh
git worktree add --detach /tmp/opencode/04k-verify 3cde4f2
cd /tmp/opencode/04k-verify
git apply --check /tmp/opencode/04k-combined.patch          # rc 0
git apply --check --whitespace=error /tmp/opencode/04k-combined.patch  # rc 0
git apply /tmp/opencode/04k-combined.patch                  # rc 0
```

The created `cards/z/z_bringup.c` is 234 lines; its trailing bytes are
`}\n` and it contains no trailing whitespace.

### 4.2 Clean build

```sh
make -j4
```

Result: `rc 0`; `creative_core.o`, the `cards/common/*` objects, the AE
objects, `snd-hda-codec-creative.o` and `.ko` all built; `MODPOST` and the
final link ran; no `error:` and no `warning:`. The same build was also run
on the sequential C6c-only tree (`rc 0`) before C8b was applied.

### 4.3 Diff and whitespace

```sh
git diff --check        # rc 0 (tracked files)
```

Because `z_bringup.c` is a new untracked file after a plain `git apply`,
the whitespace gate for it is the `--whitespace=error` apply above, plus a
direct scan (`grep -nP '[ \t]+$' cards/z/z_bringup.c` finds nothing).

### 4.4 Equivalence and rollback

The one-shot tree was compared file by file against the sequentially
resolved `/tmp/opencode/04k-wt` tree for all 14 changed paths (including
`z_bringup.c`): **no differences**. Reverse application on the patched tree
passes:

```sh
git apply -R --check /tmp/opencode/04k-combined.patch    # rc 0
```

## 5. ZxR acceptance gate

The combined tree must not change ZxR behavior. Static invariants checked
in the patched tree:

- `creative_board_zxr.ops` (`zxr_ops`) still contains only `.pcm_init`
  (`creative_zxr_pcm_init`); no `bringup`/`shutdown`, so every C8b root
  branch (`creative_has_op(chip, shutdown/bringup)`) falls through to the
  existing ZxR path.
- `creative_pcm_init()`'s AE stream base/tag block is now gated on
  `family == CREATIVE_FAMILY_AE`; ZxR is `CREATIVE_FAMILY_Z`, so it still
  skips the AE base exactly as `!creative_is_zxr()` did.
- `z_pcm.c`'s 6-channel speaker-follow work is still gated on
  `creative_is_zxr()`; ZxR keeps it, Z SE never queues it.
- `z_fw_tag()` still returns `ZxR` for `Z_CARD_ZXR`.
- `z_cards.c`'s ZxR row gains `.seq_ops = &zxr_seq_ops`; the card hooks are
  the same functions C6c moved, and Z/Zx/Z SE rows still have `seq_ops`
  NULL (`seq_hw` stays as it was).
- No `id_table` change: `0028` is not in `creative_pci_tbl[]`; the Z SE
  probe still needs `z_family=1` plus a `driver_override`.
- ZxR call order in `zxr_core.c` is unchanged: `zxr_prepare_codec()` (line
  ~716) and `zxr_route_init()` (line ~731) still call the moved definitions
  from `z_seq.c` in the same translation unit.

Hardware/regression gate (**not run here**; no ZxR or Z SE hardware, no
QEMU):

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
unchanged.

## 6. Z SE S1 expectations

The patch does not change these; they are the acceptance contract for the
combined tree.

### 6.1 Load

```sh
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative z_family=1 z_hw_stage=2
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
echo snd-hda-codec-creative | sudo tee /sys/bus/pci/devices/$BDF/driver_override
echo $BDF | sudo tee /sys/bus/pci/drivers_probe
```

`z_family` default 0 and `z_hw_stage` default 0 are unchanged; the manual
override is still the only way to reach the first probe.

### 6.2 dmesg

Required lines (strings verified in the patched source):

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

Optional/board-dependent: `Z: PMR1 0x18b030 ... -> ...`, pin-config
readback warnings, `DMA: 32-bit mask ...`, `BAR0 (HDA) ...`, `BAR2 (ext)
...`, and `Z: output pin 1 is 192KSR; skipped ...` when `z_pin1_verified=0`.

### 6.3 PCM 0 and Master controls

- `pcm0p` exists; `pcm0c` does **not**; PCM 1/2/3/4/5/6 are absent.
  `zse_pcm_init()` calls `z_pcm_init_base()`, and the Z default profile has
  `pcm0_capture = false`, so `snd_pcm_new()` is created with 0 capture
  substreams.
- `amixer scontrols` contains exactly `Master Playback Volume`,
  `Master Playback Switch` and `Card Model` (the last one added by the
  common probe, not by `z_master_controls_add()`).
- `aplay -D "plughw:$CARD,0" -f S16_LE -r 48000 -c 2 -d 2 /dev/zero` runs;
  Master volume is 0..90 with default 54 (−36 dB), and mute/unmute reads
  back.
- `z_pcm.c`'s speaker-follow work is ZxR-only, so the Z SE queues no
  delayed AE/ZxR speaker job.

### 6.4 `z_probe_ready`

`enum z_card_id` is `Z=0, Zx=1, Z SE=2, ZxR=3`, so the Z SE bit is
`BIT(2)` = **4**. `creative_core.c` sets it only after `snd_card_register()`
succeeds, i.e. after bring-up, PCM 0 and the Master controls:

```sh
cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready
# 4    (12 if a ZxR bit 8 is set in the same module load)
```

A failed bring-up, wrong codec, missing `ctefx.bin`, PCM failure or control
failure keeps bit 4 clear. `z-enable --card zse` stays refused until it is
set; `modprobe -r` resets the parameter.

### 6.5 pcm0p-only test correction (still pending)

`05m-zse-matrix.md` and `tests/z-family-probe.sh` still require `pcm0p`
**and** `pcm0c` at S1/S2. That predates the Z default profile. They were
not edited here (this workstream writes only this document). Treat `pcm0c`
as SKIP at S1; do not set `pcm0_capture = true` to satisfy the old test.

## 7. Rollback

In the integration worktree, reverse the single patch (verified `rc 0`):

```sh
git apply -R /tmp/opencode/04k-combined.patch
make -j4
```

or discard the worktree / reset to the base:

```sh
git reset --hard 3cde4f2
make -j4
```

Card rollback:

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

1. **Z SE hardware path (unchanged from 04i §11).** The top risk is that
   `z_select_output()` drives pins 7/4/1 through `zxr_gpio_command()` (BAR2
   vendor GPIO) while `z_gpio_z[]` marks most Z pins as path 0 (standard
   NID-1 GPIO). If Z SE uses standard GPIO, S1 will be silent. Also open:
   post-reset pin `0x11` enable, the unmeasured Z PLL byte, the reused ZxR
   codec flags, Master DAC NIDs, CORB ring order, IRQ tracking, and no
   capture.
2. **C6c pin readback table.** `zxr_set_pin_configs()` in `z_seq.c` writes
   `z_card(chip)->pincfg` but compares readback against the local
   `zxr_pin_configs[i].cfg`. ZxR values match, so the ZxR gate is
   unaffected; fix it to compare `d->pincfg[i].cfg` before reusing the
   helper for Z/Zx.
3. **Naming audit regression (new observation).** `tests/z-family-names.sh`
   already fails at `3cde4f2` (1364 offending lines, RESULT: FAIL). This
   patch raises it to 1442 (+78): +22 in the new `z_bringup.c`, +10 in
   `z_cards.c` (`zxr_seq_ops` initializer), +51 in `z_seq.c` (the moved
   `zxr_*` sequence functions), +1 re-flagged `z_pcm.c` line, −6 in
   `z_core.c`/`z_pcm.c`. This is the R1 rename backlog, not an apply/build
   failure, but C6c deliberately puts card-named helpers into the family
   file, so R1 (or the audit's scope) must account for it.
4. **Cosmetic double blank line.** C6c's `z_cards.c` hunk leaves two blank
   lines between `zxr_seq_hw` and `zxr_seq_ops` (`};`, blank, blank,
   `static const struct z_seq_ops ...`). `git diff --check` does not flag
   it and it was left as C6c wrote it; trimming it is optional.
5. **pcm0c in the old S1 matrix/script** (§6.5) still needs the correction
   before it can be a strict S1 gate.
6. **No runtime evidence.** Nothing here was loaded or run on hardware or
   QEMU; S1/S2, the ZxR acceptance suite and the SBC/AudioMon unit suites
   remain the real gates.
7. **Concurrent workstream in the shared checkout.** While this patch was
   being verified, `/home/darknik/work/zxr-final` (HEAD `14e9d8b`) had
   uncommitted R1/R2 renames in `cards/z/*` and `creative_core.c` plus new
   `01n`/`02m`/`03i` docs from another workstream. This patch is against
   the committed `3cde4f2` source and must be rebased, not stacked on those
   dirty files. The `04k-*` worktrees were detached and clean.

## 9. Apply the patch

Extract the fenced `diff` block from this file:

```sh
python3 - <<'EOF'
import pathlib, re
s = pathlib.Path("docs/dev/reverse/04k-c6c-c8b-combined.md").read_text()
m = re.search(r"^```diff\n(diff --git .*?)^```$", s, re.S | re.M)
assert m, "patch block not found"
pathlib.Path("/tmp/04k-c6c-c8b.patch").write_text(m.group(1))
EOF

git worktree add --detach /tmp/04k-c6c-c8b 3cde4f2
cd /tmp/04k-c6c-c8b
git apply --check /tmp/04k-c6c-c8b.patch
git apply /tmp/04k-c6c-c8b.patch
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
index 245521d..55645a8 100644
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
index 0000000..b5de5bf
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
+	err = zxr_codec_id(chip, Z_MAIN_CAD, &got);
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
+ * no PortD key. The Z PLL byte remains unmeasured: zxr_set_clocks() writes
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
+	err = zxr_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET,
+			    CONTROL_FLAG_IDLE_ENABLE);
+	err = err ?: z_pre_dsp(chip);
+	/* NID 1 is the audio function group; Z_MAIN_CAD is the codec address. */
+	err = err ?: zxr_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
+	err = err ?: zxr_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
+	err = err ?: zxr_write(chip, 1, AC_VERB_SET_POWER_STATE, AC_PWRST_D0);
+	err = err ?: z_pmr1(chip);
+	err = err ?: z_set_pin_configs(chip);
+	z_bar2_init(chip);
+	for (i = 0; i < ARRAY_SIZE(flags); i++) {
+		err = err ?: zxr_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET,
+					   flags[i]);
+	}
+	err = err ?: zxr_chip_verb(chip, VENDOR_CHIPIO_CT_EXTENSIONS_ENABLE, 1);
+	err = err ?: zxr_write(chip, ZXR_DAC, 0x797, 0);
+	err = err ?: zxr_write(chip, ZXR_DAC, 0x798, 0);
+	err = err ?: zxr_pll(chip, 0x49, 0x88);
+	err = err ?: zxr_init_verbs(chip);
+	/* 03b §8: Windows writes all four 0x1890xx words, not just 0/0xc. */
+	err = err ?: creative_dsp_chipio_write(chip, 0x189004, 0x1f100);
+	err = err ?: creative_dsp_chipio_write(chip, 0x189008, 0x1f100);
+	return err ?: zxr_set_clocks(chip);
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
+	vol_err = zxr_set_volume(chip, chip->z.volume);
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
+			  snd_ctl_new1(&zxr_master_volume, chip));
+	if (err < 0)
+		return err;
+	return snd_ctl_add(chip->card,
+			   snd_ctl_new1(&zxr_master_switch, chip));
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
index 9f32092..bcd1833 100644
--- a/cards/z/z_cards.c
+++ b/cards/z/z_cards.c
@@ -80,6 +80,18 @@ static const struct z_seq_hw zxr_seq_hw = {
 	.pmr1_pdsns = 1,
 };
 
+
+static const struct z_seq_ops zxr_seq_ops = {
+	.pmr1 = zxr_pmr1,
+	.mute_pins = zxr_mute_pins,
+	.setup_output = zxr_setup_output,
+	.direct_route = zxr_direct_route,
+	.direct_clock = zxr_direct_clock,
+	.set_dsp_ref = zxr_set_dsp_playback_ref,
+	.start_streams = zxr_start_dsp_streams,
+	.gpio_command = zxr_gpio_command,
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
index 297b5af..4c4d1ca 100644
--- a/cards/z/z_core.c
+++ b/cards/z/z_core.c
@@ -56,17 +56,12 @@ static int zxr_set_output_pin(struct creative_chip *chip, u8 nid, u16 mode);
 static int zxr_scp(struct creative_chip *chip, u8 module, u8 request, u32 value);
 static int zxr_monitor_apply(struct creative_chip *chip, bool requested);
 static void zxr_monitor_sync(struct creative_chip *chip);
-static int zxr_mute_pins(struct creative_chip *chip);
 static int zxr_stop_playback_route(struct creative_chip *chip);
-static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on);
 static int zxr_restore_processed_route(struct creative_chip *chip);
-static int zxr_setup_output(struct creative_chip *chip, bool speakers);
 static int zxr_select_acm_hp(struct creative_chip *chip);
 static int zxr_select_rca(struct creative_chip *chip);
 static int zxr_enable_acm_hp_pins(struct creative_chip *chip);
 static int zxr_enable_rca_pins(struct creative_chip *chip);
-static int zxr_direct_clock(struct creative_chip *chip, bool high_rate);
-static int zxr_direct_route(struct creative_chip *chip, unsigned int rate);
 static int zxr_wake_node(struct creative_chip *chip, u8 nid, bool *stayed_asleep);
 static bool zxr_power_is_d0(u32 state);
 static int zxr_set_mic_boost(struct creative_chip *chip, u8 boost);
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
index a8db9b1..49e5e48 100644
--- a/cards/z/z_pcm.c
+++ b/cards/z/z_pcm.c
@@ -900,7 +900,8 @@ static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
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
index 3f4af78..8437731 100644
--- a/cards/z/z_seq.c
+++ b/cards/z/z_seq.c
@@ -1216,4 +1216,217 @@ static int zxr_processed_route(struct creative_chip *chip)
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
+			err = zxr_write(chip, d->pincfg[i].nid,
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
+		err = zxr_read(chip, hw->main_cad, d->pincfg[i].nid,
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
+static int zxr_prepare_codec(struct creative_chip *chip)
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
+	err = zxr_wake_codec(chip);
+	err = err ?: ops->mute_pins(chip);
+	err = err ?: zxr_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET,
+				   CONTROL_FLAG_IDLE_ENABLE);
+	err = err ?: creative_dsp_chipio_write(chip, 0x18b0a4, 0xc2);
+	if (err)
+		return err;
+
+	/* ca0132_init_chip() resets the main AFG twice. Require the analog
+	 * pins disabled again after reset.
+	 */
+	zxr_log_codec_power(chip, "before-reset", false);
+	err = zxr_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
+	err = err ?: zxr_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
+	err = err ?: zxr_write(chip, 1, AC_VERB_SET_POWER_STATE, AC_PWRST_D0);
+	if (!err)
+		zxr_log_codec_power(chip, "after-reset", false);
+	err = err ?: ops->mute_pins(chip);
+	err = err ?: ops->pmr1(chip);
+	err = err ?: zxr_set_pin_configs(chip);
+	/*
+	 * Mic nodes that were already in D3 can remain asleep after the
+	 * group reset. Wake the pin before its converter.
+	 */
+	err = err ?: zxr_wake_mic(chip, &mic_asleep);
+	if (mic_asleep) {
+		err = zxr_require_group_d0(chip);
+		if (!err) {
+			chip->z.mic_needs_setup = true;
+			dev_warn(chip->dev,
+				 "ZxR: mic still asleep; will retry on capture prepare\n");
+		}
+	}
+	if (err)
+		return err;
+	if (!mic_asleep)
+		zxr_log_codec_power(chip, "after-mic-d0", false);
+
+	zxr_bar2_init(chip);
+	err = zxr_rate(chip, z_stream_hw(chip, Z_SEQ_WUH_CONN), Z_SR_48);
+	err = err ?: zxr_rate(chip, 0x0b, Z_SR_48);
+	err = err ?: zxr_param(chip, CONTROL_PARAM_SPDIF1_SOURCE, 0);
+	err = err ?: zxr_param(chip, 0, 0);
+	err = err ?: zxr_param(chip, CONTROL_PARAM_VIP_SOURCE, 0);
+	err = err ?: zxr_param(chip, CONTROL_PARAM_PORTA_160OHM_GAIN, 6);
+	err = err ?: zxr_param(chip, CONTROL_PARAM_PORTD_160OHM_GAIN, 6);
+	if (err)
+		return err;
+	for (i = 0; i < ARRAY_SIZE(flags); i++) {
+		err = zxr_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET, flags[i]);
+		if (err)
+			return err;
+	}
+
+	err = zxr_chip_verb(chip, VENDOR_CHIPIO_CT_EXTENSIONS_ENABLE, 1);
+	err = err ?: zxr_write(chip, z_pin_hw(chip, Z_SEQ_DAC), 0x797, 0);
+	err = err ?: zxr_write(chip, z_pin_hw(chip, Z_SEQ_DAC), 0x798, 0);
+	err = err ?: zxr_pll(chip, 0x49, 0x88);
+	err = err ?: zxr_init_verbs(chip);
+	return err ?: zxr_set_clocks(chip);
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
+static int zxr_restore_processed_route(struct creative_chip *chip)
+{
+	const struct z_seq_ops *ops = z_card(chip) ? z_card(chip)->seq_ops : NULL;
+	int err;
+
+	if (!ops)
+		return -EOPNOTSUPP;
+	err = zxr_stop_playback_route(chip);
+	err = err ?: ops->direct_clock(chip, false);
+	err = err ?: ops->set_dsp_ref(chip, true);
+	return err ?: zxr_processed_route(chip);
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
+	err = err ?: zxr_scp(chip, 0x96, 0x3a, 0x3f800000);
+	/* Match ca0132's mic setup before the first DSP stream allocation. */
+	err = err ?: zxr_set_mic1_direct(chip);
+	err = err ?: zxr_rate(chip, 0x05, Z_SR_96); /* MICIN2 */
+	err = err ?: zxr_rate(chip, 0x0e, Z_SR_96); /* MICOUT2 */
+	err = err ?: zxr_scp(chip, 0x80, 0x01, 0);
+	if (!err)
+		zxr_log_mic_state(chip, "before-start");
+	err = err ?: ops->start_streams(chip);
+	if (err)
+		return err;
+	zxr_log_mic_state(chip, "after-start");
+	*clock_err = zxr_write_src_clock(chip, hw->src_clock_96);
+	*clock_err = *clock_err ?: ops->gpio_command(chip, 0x004);
+	if (*clock_err == -ENODEV || creative_dead(chip))
+		return -ENODEV;
+	if (!*clock_err) {
+		chip->z.src_clock = hw->src_clock_96;
+		err = zxr_processed_route(chip);
+	}
+	err = err ?: zxr_scp(chip, 0x32, 0, 0x40000000);
+	err = err ?: zxr_scp(chip, 0x80, 4, 0);
+	/* Disable the two internal mic-to-output loopback paths. */
+	err = err ?: zxr_monitor_write(chip, false);
+	chip->z.monitor_active = false;
+	if (!err && !chip->z.mic_needs_setup) {
+		err = zxr_setup_mic(chip);
+		if (!err)
+			zxr_log_mic_state(chip, "after-mic");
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
index 2ffe43f..0bc8aa4 100644
--- a/cards/z/zxr/zxr.h
+++ b/cards/z/zxr/zxr.h
@@ -45,4 +45,12 @@ struct zxr_state {
 struct creative_xcap;
 const struct creative_xcap *creative_zxr_xcap_desc(unsigned int i);
 int zxr_send_dbpro_verbs(struct creative_chip *chip);
+int zxr_pmr1(struct creative_chip *chip);
+int zxr_mute_pins(struct creative_chip *chip);
+int zxr_setup_output(struct creative_chip *chip, bool speakers);
+int zxr_direct_route(struct creative_chip *chip, unsigned int rate);
+int zxr_direct_clock(struct creative_chip *chip, bool high_rate);
+int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on);
+int zxr_start_dsp_streams(struct creative_chip *chip);
+int zxr_gpio_command(struct creative_chip *chip, u16 command);
 #endif
diff --git a/cards/z/zxr/zxr_core.c b/cards/z/zxr/zxr_core.c
index b864e51..4e277b8 100644
--- a/cards/z/zxr/zxr_core.c
+++ b/cards/z/zxr/zxr_core.c
@@ -216,7 +216,7 @@ static int zxr_identify(struct creative_chip *chip)
 	return 0;
 }
 
-static int zxr_gpio_command(struct creative_chip *chip, u16 command)
+int zxr_gpio_command(struct creative_chip *chip, u16 command)
 {
 	u16 reply;
 
diff --git a/cards/z/zxr/zxr_seq.c b/cards/z/zxr/zxr_seq.c
index df9f2b4..8f5787b 100644
--- a/cards/z/zxr/zxr_seq.c
+++ b/cards/z/zxr/zxr_seq.c
@@ -3,7 +3,7 @@
 // Copyright (c) 2011 Creative Technology Ltd. (original CA0132 code)
 // Included by creative_zxr_core.c for its CORB verb helpers.
 
-static int zxr_mute_pins(struct creative_chip *chip)
+int zxr_mute_pins(struct creative_chip *chip)
 {
 	static const u8 pins[] = { ZXR_ACM_HP_PIN, ZXR_REAR_HP_PIN,
 				   ZXR_FRONT_PIN, ZXR_REAR_SURR_PIN };
@@ -32,58 +32,6 @@ static void zxr_force_amps_off(struct creative_chip *chip)
 	zxr_set_output_pin(chip, ZXR_ACM_HP_PIN, 0);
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
-			err = zxr_write(chip, zxr_pin_configs[i].nid,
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
-		err = zxr_read(chip, ZXR_MAIN_CAD, zxr_pin_configs[i].nid,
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
 static int zxr_wake_node(struct creative_chip *chip, u8 nid, bool *stayed_asleep)
 {
 	return zxr_wake_codec_node(chip, ZXR_MAIN_CAD, nid, 0, stayed_asleep);
@@ -95,7 +43,7 @@ int creative_zxr_wake_dbpro_node(struct creative_chip *chip, u8 nid,
 	return zxr_wake_codec_node(chip, ZXR_DBPRO_CAD, nid, deadline, stayed_asleep);
 }
 
-static int zxr_pmr1(struct creative_chip *chip)
+int zxr_pmr1(struct creative_chip *chip)
 {
 	u32 reg, new;
 	int err;
@@ -174,92 +122,9 @@ int zxr_send_dbpro_verbs(struct creative_chip *chip)
 	return 0;
 }
 
-static int zxr_prepare_codec(struct creative_chip *chip)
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
-	err = zxr_wake_codec(chip);
-	err = err ?: zxr_mute_pins(chip);
-	err = err ?: zxr_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET,
-				   CONTROL_FLAG_IDLE_ENABLE);
-	err = err ?: creative_dsp_chipio_write(chip, 0x18b0a4, 0xc2);
-	if (err)
-		return err;
-
-	/* ca0132_init_chip() resets the main AFG twice. Require the analog
-	 * pins disabled again after reset.
-	 */
-	zxr_log_codec_power(chip, "before-reset", false);
-	err = zxr_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
-	err = err ?: zxr_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
-	err = err ?: zxr_write(chip, 1, AC_VERB_SET_POWER_STATE, AC_PWRST_D0);
-	if (!err)
-		zxr_log_codec_power(chip, "after-reset", false);
-	err = err ?: zxr_mute_pins(chip);
-	err = err ?: zxr_pmr1(chip);
-	err = err ?: zxr_set_pin_configs(chip);
-	/*
-	 * Mic nodes that were already in D3 can remain asleep after the
-	 * group reset. Wake the pin before its converter.
-	 */
-	err = err ?: zxr_wake_mic(chip, &mic_asleep);
-	if (mic_asleep) {
-		err = zxr_require_group_d0(chip);
-		if (!err) {
-			chip->z.mic_needs_setup = true;
-			dev_warn(chip->dev,
-				 "ZxR: mic still asleep; will retry on capture prepare\n");
-		}
-	}
-	if (err)
-		return err;
-	if (!mic_asleep)
-		zxr_log_codec_power(chip, "after-mic-d0", false);
-
-	zxr_bar2_init(chip);
-	err = zxr_rate(chip, ZXR_WUH_CONN, ZXR_SR_48);
-	err = err ?: zxr_rate(chip, 0x0b, ZXR_SR_48);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_SPDIF1_SOURCE, 0);
-	err = err ?: zxr_param(chip, 0, 0);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_VIP_SOURCE, 0);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_PORTA_160OHM_GAIN, 6);
-	err = err ?: zxr_param(chip, CONTROL_PARAM_PORTD_160OHM_GAIN, 6);
-	if (err)
-		return err;
-	for (i = 0; i < ARRAY_SIZE(flags); i++) {
-		err = zxr_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET, flags[i]);
-		if (err)
-			return err;
-	}
-
-	err = zxr_chip_verb(chip, VENDOR_CHIPIO_CT_EXTENSIONS_ENABLE, 1);
-	err = err ?: zxr_write(chip, ZXR_DAC, 0x797, 0);
-	err = err ?: zxr_write(chip, ZXR_DAC, 0x798, 0);
-	err = err ?: zxr_pll(chip, 0x49, 0x88);
-	err = err ?: zxr_init_verbs(chip);
-	return err ?: zxr_set_clocks(chip);
-}
-
-static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on);
+int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on);
 
-static int zxr_start_dsp_streams(struct creative_chip *chip)
+int zxr_start_dsp_streams(struct creative_chip *chip)
 {
 	static const u8 streams[] = { 0x0c, 0x03, 0x04 };
 	unsigned int i;
@@ -502,7 +367,7 @@ static int zxr_setup_speakers(struct creative_chip *chip)
 	return err ?: zxr_speaker_mute(chip, false);
 }
 
-static int zxr_setup_output(struct creative_chip *chip, bool speakers)
+int zxr_setup_output(struct creative_chip *chip, bool speakers)
 {
 	return speakers ? zxr_setup_speakers(chip) : zxr_setup_headphones(chip);
 }
@@ -517,7 +382,7 @@ static int zxr_setup_output(struct creative_chip *chip, bool speakers)
 #define ZXR_SRC_CLOCK_192	0x83
 #define ZXR_DIRECT_MAX_PAIRS	16
 
-static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on)
+int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on)
 {
 	enum zxr_dsp_playback_ref target = on ? ZXR_DSP_REF_OWNED : ZXR_DSP_REF_ABSENT;
 	int refs, host, wuh, expected, actual, err, command_err;
@@ -579,18 +444,7 @@ static int zxr_set_dsp_playback_ref(struct creative_chip *chip, bool on)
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
 	err = zxr_playback_route(chip, 0, cp_rate);
 	return err ?: zxr_direct_copy_routes(chip, pairs, rate == 192000);
 }
-
-static int zxr_restore_processed_route(struct creative_chip *chip)
-{
-	int err;
-
-	err = zxr_stop_playback_route(chip);
-	err = err ?: zxr_direct_clock(chip, false);
-	err = err ?: zxr_set_dsp_playback_ref(chip, true);
-	return err ?: zxr_processed_route(chip);
-}
-
-static int zxr_route_init(struct creative_chip *chip, int *clock_err)
-{
-	int err;
-
-	/* Keep the analog outputs off while programming the DSP and relays. */
-	err = zxr_mute_pins(chip);
-	err = err ?: zxr_scp(chip, 0x96, 0x3a, 0x3f800000);
-	/* Match ca0132's mic setup before the first DSP stream allocation. */
-	err = err ?: zxr_set_mic1_direct(chip);
-	err = err ?: zxr_rate(chip, 0x05, ZXR_SR_96); /* MICIN2 */
-	err = err ?: zxr_rate(chip, 0x0e, ZXR_SR_96); /* MICOUT2 */
-	err = err ?: zxr_scp(chip, 0x80, 0x01, 0);
-	if (!err)
-		zxr_log_mic_state(chip, "before-start");
-	err = err ?: zxr_start_dsp_streams(chip);
-	if (err)
-		return err;
-	zxr_log_mic_state(chip, "after-start");
-	*clock_err = zxr_write_src_clock(chip, ZXR_SRC_CLOCK_96);
-	*clock_err = *clock_err ?: zxr_gpio_command(chip, 0x004);
-	if (*clock_err == -ENODEV || creative_dead(chip))
-		return -ENODEV;
-	if (!*clock_err) {
-		chip->z.src_clock = ZXR_SRC_CLOCK_96;
-		err = zxr_processed_route(chip);
-	}
-	err = err ?: zxr_scp(chip, 0x32, 0, 0x40000000);
-	err = err ?: zxr_scp(chip, 0x80, 4, 0);
-	/* Disable the two internal mic-to-output loopback paths. */
-	err = err ?: zxr_monitor_write(chip, false);
-	chip->z.monitor_active = false;
-	if (!err && !chip->z.mic_needs_setup) {
-		err = zxr_setup_mic(chip);
-		if (!err)
-			zxr_log_mic_state(chip, "after-mic");
-	}
-	return err;
-}
diff --git a/creative_core.c b/creative_core.c
index 982a6ea..5b08ccc 100644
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

- `01l-c6c.md` (C6c patch and ZxR gate).
- `04i-c8b.md` (C8b patch, dmesg/refusals, S1/S2, `z_probe_ready`,
  pcm0p-only note, hardware unknowns).
- `04j-c6c-c8b.md` (conflict resolutions and landing order).
- `03h-c7bc-rebased.md` / `5b840f3` (C7b/C7c base), `3cde4f2` (base).
- `05m-zse-matrix.md`, `05n-probe-test.md`, `05q-z-enable-guard.md`.
- Patched tree: `cards/z/z.h`, `cards/z/z_cards.c`, `cards/z/z_core.c`,
  `cards/z/z_seq.c`, `cards/z/zxr/*`, `cards/z/z_bringup.c`,
  `cards/z/zse/zse.c`, `cards/common/pcm.c`, `creative_core.c`.
