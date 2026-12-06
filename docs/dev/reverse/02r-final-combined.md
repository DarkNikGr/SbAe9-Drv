# 02r — final combined patch: R3-remainder + C6c/C8b over R5, audit PASS 0

Status: **apply-checkable, build-checked, statically gated; not runtime-tested.**
One patch against the current R5 tree. All edits, applies and builds ran in
detached temporary worktrees under `/tmp/opencode/final/`; this subagent made
no source edits in the shared checkout (`/home/darknik/work/zxr-final`), no
module was installed or loaded, and no QEMU/VM was started. This document is
the only file this subagent wrote.

Legend: **[E]** observed (apply/build/grep/test), **[D]** derived, **[?]**
unverified (hardware).

---

## 0. Result

| Item | Result |
|---|---|
| Base commit (exact, verify time) | **`06c052f`** (`docs: add the rebased S1 GPIO safe-ladder patch (A)`) |
| Patch blob context generated from | `4385c88` (`z: finish family ownership; naming audit PASS 0 (R3 remainder)`) |
| Source delta between `4385c88` and `06c052f` | **empty** for all 14 patched files [E] |
| Patch | 14 files, **+512 / −202**, 1,014 lines, 34,705 bytes |
| `sha256` | `6566d30377c0707e20684c5d9a839258e10273376e414d7d7013653814cad4e4` |
| `git apply --check` on `06c052f` | **rc 0** [E] |
| `git apply --check --whitespace=error` on `06c052f` | **rc 0** [E] |
| `git apply` on `06c052f` | **rc 0** [E] |
| `make -j4` after apply (fresh worktree, 7.3.6-200.fc44.x86_64) | **rc 0**, 0 `error:` / 0 `warning:` [E] |
| `.ko` | 9,299,576 B; `version 0.14.0-zxr`; `srcversion 2225EF9B95AD76B3D3075A1` [E] |
| `make W=1` | **rc 0**; only the pre-existing `ae9_core.c:593` warning [E] |
| `git diff --check` after apply | **rc 0** [E] |
| `git apply -R --check` on the patched tree | **rc 0** [E] |
| Naming audit before (`06c052f`) | **PASS**, 9 files, 0 offending lines [E] |
| Naming audit after | **PASS**, 10 files, 0 offending lines [E] |
| ZxR static acceptance gate | **12/12 PASS** (§5) |
| Z SE S1 contract, static | **17/17 PASS**, `pcm0p` only, Master, `z_probe_ready` bit 4 (§6) |
| S1 fake-root probe test (`tests/z-family-probe-test.sh`) | **95 PASS, 0 FAIL** [E] |
| `tests/zxr-acceptance.sh --read-only` | **PASS**: 7 PASS / 0 FAIL / 5 SKIP; 88 checks PASS, 4 SKIP [E] |
| Module runtime / S1 / S2 / QEMU | **not run** |

---

## 1. What happened to the base while this ran

This task asked for R3-remainder first and C6c+C8b on top. Both halves already
exist as documents, and the shared checkout advanced while the combination was
being built:

1. **Start state** (`8d54416`, then `1fee56e`/`642498d`+`5f73811`): R5 landed,
   R3-data (`6fb1b2b`) landed, R3-remainder **not** applied. The naming audit
   was **136 FAIL** (03j measured 165 on pre-R5 `6fb1b2b`; R5 renamed the
   `creative_zxr_*` family API and removed its exemption).
2. **R3-remainder rebase (stage A).** The 03j patch was replayed with
   `git apply --3way` on the R5 tree. 03k records six rejection points (R5
   renames, the include move and the test hunk); under `--3way` five files
   conflicted here (`z_pcm.c` merged cleanly). They were resolved, the 03j test
   hunk was dropped, and the result built and audited **0**.
3. **Concurrent landing.** While that ran, the shared branch gained
   `4385c88 z: finish family ownership; naming audit PASS 0 (R3 remainder)`
   — the same R3-remainder content as the 03k rebase (identical stat: 14 files, +792/−692;
   audit PASS 0, no `creative_zxr_*` test exemption). The final base therefore
   **already contains stage A**.
4. **Delivered patch (stage B).** The final patch is C6c+C8b (02q) rebased over
   that R3-remainder base, plus the ordering/audit resolutions in §2. It does
   **not** re-add R3-remainder; applying it to a pre-`4385c88` tree would
   duplicate that work.

So "R3-remainder first, C6c+C8b on top" is satisfied as: base `4385c88` =
R3-remainder, patch = C6c+C8b on top. R5 is the base of both.

---

## 2. What the patch contains

The 14 files are the 02q C6c+C8b delta (`cards/z/z_bringup.c` new, the Z SE
route, the master controls, the minimum first-probe path, the sequence-hook
table, the DSP tag, and the common-probe `z_probe_ready` write), with these
ordering/ownership changes so the naming audit stays at 0:

| Area | Final placement | Why |
|---|---|---|
| Include order | `cards/z/z_family.c` only (R3-remainder) | 02q re-appended `#include "zxr/zxr_seq.c"` to `z_seq.c`; dropped, the unity list is the single owner |
| ZxR descriptor row | `Z_CARD_ROW_ZXR` in `cards/z/zxr/zxr.h` | R3-remainder moved the row; `.seq_ops = &zxr_seq_ops` is added **inside the macro**, so `z_cards.c` stays row-only |
| `zxr_seq_ops` table | `cards/z/zxr/zxr_data.c` | card data/hook wiring, not family implementation |
| C6c card block (`zxr_pin_configs`, `zxr_set_pin_configs`, `z_prepare_codec`, `zxr_write_src_clock`, `zxr_route_init`) | `cards/z/zxr/zxr_seq.c` | card code; keeps `cards/z/z_*.c` clean |
| `z_restore_processed_route` | `cards/z/z_seq.c` | generic, uses only `seq_ops` hooks and is NULL-safe |
| `ZXR_DAC` in `z_bringup.c` | `Z_MAIN_DAC` in `cards/z/z.h` (0x02) | the minimal bring-up is shared with Z SE; no card token in a family file |
| Opt-in hooks in `z_pcm_profile` | `zxr_data.c` keeps `z_xcap_desc` and adds `xcap_idx_for_device` + 3 optical hooks | R5 name plus R3 hook surface |

Behavior is the 02q behavior. No PCM path, control, firmware or persistent
state was added or removed by this ordering work.

---

## 3. Ordering conflicts and resolutions

`git apply --3way 02q.patch` on the R3-remainder base rejected four files.
They are exactly the places where 02q's pre-R3 layout meets R3's ownership
split:

| Path | Conflict | Resolution |
|---|---|---|
| `cards/z/z_cards.c` | 02q adds `.seq_ops` to the inline ZxR row; R3 replaced it with `Z_CARD_ROW_ZXR` | row stays `Z_CARD_ROW_ZXR`; `.seq_ops` added in `zxr.h` |
| `cards/z/z_core.c` | 02q deletes static forwards that R3 had already partly deleted | drop the remaining `z_mute_pins` / `z_set_dsp_playback_ref` / `z_setup_output` forwards; `zxr.h` declares the exported hooks |
| `cards/z/z_seq.c` | 02q appends the C6c block and re-adds the zxr_seq include | no include; card part moved to `zxr_seq.c`, generic part kept |
| `cards/z/zxr/zxr_seq.c` | 02q deletes the block that R3 keeps there; 03j added `zxr_bar2_init` + `z_select_direct_output` at the end | keep both card helpers, receive the moved C6c block, drop the stale `static z_gpio_command` forward (the hook is global) |

The 03j-only resolution details (for stage A, already in the base) were: take
R5's `z_xcap_desc` plus the new hooks in `zxr_data.c`; merge R5
`z_stop_playback` with 03j's `z_pin_hw(chip, Z_SEQ_FRONT_PIN)` in `z_fx.c`;
delete the moved bind/unbind block from `z_core.c` (the copies live in
`zxr_core.c` and were renamed to `z_bind_playback` / `z_unbind_playback`);
keep R5's test script unchanged (no `creative_zxr_*` exemption).

---

## 4. Verification

### 4.1 Apply

```sh
git worktree add --detach /tmp/opencode/final/head 06c052f
cd /tmp/opencode/final/head
git apply --check /tmp/opencode/final/02r.patch                      # rc 0
git apply --check --whitespace=error /tmp/opencode/final/02r.patch   # rc 0
git apply /tmp/opencode/final/02r.patch                              # rc 0
git diff --check                                                     # rc 0
git apply -R --check /tmp/opencode/final/02r.patch                   # rc 0
```

The same patch also applies cleanly on `4385c88`, `541ddd8` and `c612e27`; those commits
have the same source for the 14 patched files. A separate worktree at
`06c052f` was used for the final build, so the reported `.ko` is from the
current tree, not from the generation base.

### 4.2 Build and audit

```text
make -j4          rc 0, 0 error, 0 warning
make -j4 W=1      rc 0, only ae9_core.c:593 (pre-existing)
tests/z-family-names.sh
  Files checked: 10; all clean
  RESULT: PASS
```

Audit movement: `06c052f` **0** (9 files) → patched **0** (10 files; the new
`z_bringup.c` is clean). The C6c additions carry no `zxr_`/`ZXR_` token in a
family file because the row, the hook table and the card block live in
`cards/z/zxr/`, and `Z_MAIN_DAC` replaces `ZXR_DAC`.

### 4.3 Tests

```text
tests/z-family-probe-test.sh      Checks: 95 PASS, 0 FAIL   RESULT: PASS
tests/zxr-acceptance.sh --read-only
  Steps:  7 PASS, 0 FAIL, 5 SKIP  (12 steps)
  Checks: 88 PASS, 0 FAIL, 4 SKIP
  RESULT: PASS
```

The acceptance read-only run exercises the installed R5 module
(`srcversion 003B23E99BF496A0A37AFB9`) and the test rig; it is not evidence
that the rebased `.ko` was loaded. The machine has a ZxR and an AE-9; neither
was reloaded or reconfigured.

---

## 5. ZxR acceptance gate

### 5.1 Static invariants (12/12 PASS)

| # | Invariant | Evidence in the patched tree |
|---|---|---|
| 1 | `creative_board_zxr.ops` contains only `.pcm_init` | `cards/z/zxr/zxr_core.c:831-833` |
| 2 | Only the ZxR row sets `.seq_ops`; Z/Zx/Z SE stay NULL | `cards/z/zxr/zxr.h:30` (one `.seq_ops =`), `cards/z/z_cards.c:44-48` |
| 3 | The Z SE row is a `Z_PROFILE_ROW` with no `seq_ops` | `cards/z/z_cards.c:44-46` |
| 4 | `0028` is not in `creative_pci_tbl[]` | `creative_core.c:284-295` (AE-9, AE-7, `0033` only) |
| 5 | AE stream base/tag is gated on `CREATIVE_FAMILY_AE` | `cards/common/pcm.c:3830-3833` |
| 6 | Speaker-follow work requires `creative_is_zxr()` | `cards/z/z_pcm.c:919-922` |
| 7 | `z_fw_tag()` returns `ZxR` / `Z SE` | `cards/z/z_dsp.c:31-40` |
| 8 | ZxR order: `z_prepare_codec()` then `zxr_route_init()` | `cards/z/zxr/zxr_core.c:660,675` |
| 9 | `zxr_seq_ops` has all 8 hooks and they resolve | `cards/z/zxr/zxr_data.c:104-113`; all 8 are `T` in the `.o` |
| 10 | `zxr_ops` has no `bringup`/`shutdown` | `cards/z/zxr/zxr_core.c:831-833` |
| 11 | `z_bringup_minimal()` is called only from `zse.c` | `cards/z/zse/zse.c:20` |
| 12 | `z_shutdown()` is called only from `zse.c` | `cards/z/zse/zse.c:35` |

Consequences:

- Every C8b root branch (`creative_has_op(chip, bringup/shutdown)`) is false
  for a ZxR, so the existing `zxr_bringup()` / `zxr_shutdown()` paths are used.
- A ZxR probe gains `z_probe_ready` bit 8, the documented ZxR bit; no control
  flow depends on it.
- No Z/Zx/Z SE descriptor gets the hook table, so the C6c sequence remains
  ZxR-only.

### 5.2 Hardware gate still to run

```sh
make -j4
sudo make -C /lib/modules/$(uname -r)/build M=$PWD modules_install
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative
tests/zxr-acceptance.sh --with-hardware --release-pipewire
tests/zxr-testsuite.sh --strict-parity
```

Expected (unchanged from 04i/01l): PCM map 0/1/2/3/4/5/6, 74 controls,
4 capture devices, `z_probe_ready=8`, the same `ZxR:` dmesg lines, and no
`WARNING`/`BUG`/`Oops`/timeout.

---

## 6. Z SE S1 contract

Static findings, 17/17 in the patched tree; the fake-root probe test (§4.3)
enforces the same contract.

### 6.1 `pcm0p` only

1. `zse_pcm_init()` calls `z_pcm_init_base()` (`zse.c:23-26`).
2. The Z default profile has `pcm0_capture = false` (`z_pcm.c:26`).
3. `z_pcm_init_base()` has exactly one `snd_pcm_new()` (device 0)
   (`z_pcm.c:1049`).
4. It passes playback substreams `1`.
5. It passes capture `p->pcm0_capture ? 1 : 0`, i.e. `0`.
6. The Z SE path never calls `z_wuh_pcm_init()` (only `zxr_pcm.c:152`).
7. The Z SE path never calls `zxr_optical_pcm_init()` (only `zxr_pcm.c:153`).

Therefore `pcm0p` exists; `pcm0c` does not, and PCM 1/2/3/4/5/6 are absent.

### 6.2 Controls

8. `zse_controls_add()` calls `z_master_controls_add()` (`zse.c:28-31`).
9. That adds exactly `z_master_volume` and `z_master_switch`
   (`z_bringup.c:200-210`).
10. The common probe adds the read-only `Card Model` before registration
    (`creative_core.c:3308,4200`).

Expected `amixer scontrols`: `Master Playback Volume`, `Master Playback
Switch`, `Card Model`; volume 0..90, default 54 (−36 dB), mute reads back.

### 6.3 `z_probe_ready` bit 4

11. `enum z_card_id` is `Z=0, Zx=1, Z SE=2, ZxR=3` (`z.h:66-71`).
12. `BIT(Z_CARD_ZSE)` is therefore **4**.
13. `MODULE_PARM_DESC` names it: `BIT: Z=1, Zx=2, Z SE=4, ZxR=8`
    (`creative_core.c:95`).
14. The bit is set only after `snd_card_register()` succeeds
    (`creative_core.c:4209,4214-4218`).
15. A failed bring-up, codec, firmware, PCM or control path `goto err_card`
    before the `WRITE_ONCE`, so a fresh failed probe leaves bit 4 clear.
16. `scripts/z/z-enable` agrees: `card_bit zse` is 2 and it tests
    `val & (1 << bit)` (`scripts/z/z-enable:175-180,195`).
17. The S1 dmesg strings are present: `Z SE: GCAP` (`z_bringup.c:47`),
    `main codec confirmed` (`z_bringup.c:79`), `PCM 0 path ready`
    (`z_bringup.c:194`), `first-probe card registered`
    (`creative_core.c:4225`), `codec-type Zx, 37 dwords`
    (`z_seq.c:350`), `DSP ready` via `z_fw_tag()` (`z_dsp.c:107`).

```sh
cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready
# 4        (12 if a ZxR bit 8 is set in the same module load)
```

Do not set `pcm0_capture = true` to satisfy the old `pcm0c` expectation.

---

## 7. Rollback

In the target worktree:

```sh
git apply -R /tmp/opencode/final/02r.patch
make -j4
```

or discard the worktree / reset to the base:

```sh
git reset --hard 06c052f
make -j4
```

`git apply -R --check` returns 0. Card rollback (only if the module was
installed and the Z SE override was used):

```sh
sudo modprobe -r snd-hda-codec-creative
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
sudo sh -c "echo '' > /sys/bus/pci/devices/$BDF/driver_override"
sudo sh -c "echo $BDF > /sys/bus/pci/drivers_probe"
```

No persistent state, firmware deletion or mixer-state change. A wedged DSP
after a failed bring-up may still need a power-cycle.

---

## 8. Remaining risks

1. **No runtime evidence.** The rebased `.ko` was not installed or loaded; S1,
   S2, the ZxR hardware suite and the SBC/AudioMon unit suites remain the real
   gates. The `--read-only` PASS used the installed R5 module.
2. **Z SE hardware path (unchanged from 04i §11).** `z_select_output()` drives
   pins 7/4/1 through `z_gpio_command()` while `z_gpio_z[]` marks most Z pins
   as path 0. Post-reset pin `0x11`, the Z PLL byte, reused ZxR codec flags,
   Master DAC NIDs, CORB ring order and IRQ tracking for Z SE are still open.
3. **C6c readback trap (preserved).** The moved `zxr_set_pin_configs()` in
   `zxr_seq.c` writes `z_card(chip)->pincfg` but compares readback against its
   local `zxr_pin_configs[i].cfg`. Values are identical today; a future
   `zxr_data.c` edit would desync the comparison. Fix to the descriptor table
   before reusing the helper for Z/Zx.
4. **`z_probe_ready` is set-only.** Bit 4 is not cleared at probe start
   (C8c/05s); a failed re-probe in the same module load can leave a stale bit.
   `modprobe -r` resets it; the first-probe path is unaffected.
5. **The shared checkout keeps moving.** This patch assumes R3-remainder
   `4385c88` (or a source-identical descendant). It will conflict on a
   pre-`4385c88` tree by design, and it does not include R3-remainder or R5.
   Re-check `git diff 4385c88 HEAD -- cards creative_core.c` before reusing the
   apply result if HEAD moves again.
6. **Stale prose.** `zse.c:5-7` still says "Build-only skeleton"; comments in
   `z_core.c` / `z_seq.c` still name pre-R2 helpers. Non-functional.

---

## 9. Patch

Apply to `06c052f` (or `4385c88`; source-identical for the patched files).
Extract with:

```sh
python3 - <<'PY'
import pathlib, re
s = pathlib.Path("docs/dev/reverse/02r-final-combined.md").read_text()
m = re.search(r"^```diff\n(diff --git .*?)^```$", s, re.S | re.M)
assert m, "patch block not found"
pathlib.Path("/tmp/02r-final-combined.patch").write_text(m.group(1))
PY
git apply --check /tmp/02r-final-combined.patch
```

```diff
diff --git a/cards/common/pcm.c b/cards/common/pcm.c
index bc2dfa6..227b08c 100644
--- a/cards/common/pcm.c
+++ b/cards/common/pcm.c
@@ -3827,7 +3827,7 @@ int creative_pcm_init(struct creative_chip *chip)
 	struct snd_pcm *pcm;
 	int ret;
 
-	if (!creative_is_zxr(chip)) {
+	if (chip->board->family == CREATIVE_FAMILY_AE) {
 		chip->playback_stream_tag = CREATIVE_PCM_STREAM_TAG;
 		chip->playback_stream_base = CREATIVE_PCM_STREAM_BASE;
 	}
diff --git a/cards/z/z.h b/cards/z/z.h
index 134aa62..e16ba50 100644
--- a/cards/z/z.h
+++ b/cards/z/z.h
@@ -16,6 +16,7 @@
 struct creative_chip;
 
 #define Z_MAIN_CAD		1
+#define Z_MAIN_DAC		0x02	/* main front DAC widget */
 #define Z_CODEC_ID		0x11020011
 #define Z_CODEC_SUBSYS_ZXR	0x11020033
 #define Z_ROUTE_WORDS		256
@@ -361,6 +362,9 @@ struct z_seq_ops {
 	int (*setup_output)(struct creative_chip *chip, bool speakers);
 	int (*direct_route)(struct creative_chip *chip, unsigned int rate);
 	int (*set_dsp_ref)(struct creative_chip *chip, bool on);
+	int (*direct_clock)(struct creative_chip *chip, bool high_rate);
+	int (*start_streams)(struct creative_chip *chip);
+	int (*gpio_command)(struct creative_chip *chip, u16 command);
 	int (*dbpro_prepare)(struct creative_chip *chip);
 	int (*line_in_prepare)(struct creative_chip *chip);
 	void (*line_in_restore)(struct creative_chip *chip);
@@ -440,11 +444,17 @@ static inline u8 z_stream_hw(const struct creative_chip *chip,
 
 	return hw ? hw->streams[stream] : 0xff;
 }
+
 int z_pcm_init_base(struct creative_chip *chip);
 extern const struct snd_pcm_ops z_pcm_ops;
 void z_pcm_format(struct creative_chip *chip, enum z_pcm_path path, u16 format);
 void z_wuh_pcm_init(struct creative_chip *chip);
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
index 0000000..5ed208b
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
+	err = z_hold_reset(chip);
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
+	err = err ?: z_write(chip, Z_MAIN_DAC, 0x797, 0);
+	err = err ?: z_write(chip, Z_MAIN_DAC, 0x798, 0);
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
+	err = z_hold_reset(chip);
+	pci_clear_master(chip->pci);
+	dev_info(chip->dev, "Z SE: shutdown, bus mastering disabled%s\n",
+		 err ? " (controller reset timed out)" : "");
+	mutex_unlock(&chip->z.mutex);
+	return err;
+}
diff --git a/cards/z/z_core.c b/cards/z/z_core.c
index 0e97494..e9b6a10 100644
--- a/cards/z/z_core.c
+++ b/cards/z/z_core.c
@@ -28,11 +28,8 @@ static int z_set_output_pin(struct creative_chip *chip, u8 nid, u16 mode);
 static int z_scp(struct creative_chip *chip, u8 module, u8 request, u32 value);
 static int z_monitor_apply(struct creative_chip *chip, bool requested);
 static void z_monitor_sync(struct creative_chip *chip);
-static int z_mute_pins(struct creative_chip *chip);
 static int z_stop_playback_route(struct creative_chip *chip);
-static int z_set_dsp_playback_ref(struct creative_chip *chip, bool on);
 static int z_restore_processed_route(struct creative_chip *chip);
-static int z_setup_output(struct creative_chip *chip, bool speakers);
 static bool z_power_is_d0(u32 state);
 static int z_set_mic_boost(struct creative_chip *chip, u8 boost);
 static int z_set_capture(struct creative_chip *chip, const u8 volume[2],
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
index 5bc1cfe..3516a8a 100644
--- a/cards/z/z_family.c
+++ b/cards/z/z_family.c
@@ -13,3 +13,4 @@
 #include "zxr/zxr_pcm.c"
 #include "zxr/zxr_core.c"
 #include "z/z_route.c"
+#include "z_bringup.c"
diff --git a/cards/z/z_pcm.c b/cards/z/z_pcm.c
index 2a666c9..218d4a0 100644
--- a/cards/z/z_pcm.c
+++ b/cards/z/z_pcm.c
@@ -915,7 +915,8 @@ static int z_pcm_prepare(struct snd_pcm_substream *substream)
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
index e3f4b4c..58c17b5 100644
--- a/cards/z/z_seq.c
+++ b/cards/z/z_seq.c
@@ -1201,3 +1201,16 @@ static int z_processed_route(struct creative_chip *chip)
 	chip->z.processed_route_ready = !err;
 	return err;
 }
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
index b53a72b..92eca59 100644
--- a/cards/z/zxr/zxr.h
+++ b/cards/z/zxr/zxr.h
@@ -27,6 +27,7 @@ struct z_outfx;
 	.z_caps = Z_ZXR_Z_CAPS,						\
 	.fx = &zxr_fx_profile,						\
 	.pcm = &zxr_pcm_profile, .seq_hw = &zxr_seq_hw,			\
+	.seq_ops = &zxr_seq_ops,					\
 	.pincfg = zxr_pincfgs, .pincfg_count = ARRAY_SIZE(zxr_pincfgs),	\
 	.gpio = NULL, .optical = &zxr_optical,				\
 	.out_pins = { 2, 3, 5 }, .out_spk = { 1, 1, 0 },		\
@@ -132,4 +133,12 @@ struct zxr_state {
 struct creative_xcap;
 const struct creative_xcap *z_xcap_desc(unsigned int i);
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
index b96a2ca..01051ec 100644
--- a/cards/z/zxr/zxr_core.c
+++ b/cards/z/zxr/zxr_core.c
@@ -162,7 +162,7 @@ static int zxr_identify(struct creative_chip *chip)
 	return 0;
 }
 
-static int z_gpio_command(struct creative_chip *chip, u16 command)
+int z_gpio_command(struct creative_chip *chip, u16 command)
 {
 	u16 reply;
 
diff --git a/cards/z/zxr/zxr_data.c b/cards/z/zxr/zxr_data.c
index 617df35..eaa270d 100644
--- a/cards/z/zxr/zxr_data.c
+++ b/cards/z/zxr/zxr_data.c
@@ -97,6 +97,21 @@ const struct z_fx_profile zxr_fx_profile = {
 	.outfx_xbass_hp = { 8, 1, 50 },
 };
 
+/* ZxR sequence hooks: the family descriptor row points here through
+ * Z_CARD_ROW_ZXR (zxr.h). The implementations are the card functions
+ * declared above; none of this is family code.
+ */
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
 const struct z_pcm_profile zxr_pcm_profile = {
 	.direct_pcm = ZXR_DIRECT_PCM,
 	.optical_in_pcm = ZXR_OPTICAL_IN_PCM,
diff --git a/cards/z/zxr/zxr_seq.c b/cards/z/zxr/zxr_seq.c
index 1904d89..046a2a5 100644
--- a/cards/z/zxr/zxr_seq.c
+++ b/cards/z/zxr/zxr_seq.c
@@ -3,7 +3,6 @@
 // Copyright (c) 2011 Creative Technology Ltd. (original CA0132 code)
 // Included by cards/z/z_family.c after z_seq.c; the family code reaches
 // these helpers through the generic wrappers declared in z.h.
-static int z_gpio_command(struct creative_chip *chip, u16 command);
 static int z_outfx_restore(struct creative_chip *chip, bool speakers);
 static int zxr_apply_headphone_load(struct creative_chip *chip);
 static void zxr_headphone_gain_notify(struct creative_chip *chip,
@@ -25,35 +24,6 @@ static void zxr_bar2_init(struct creative_chip *chip)
 		creative_ext_writel(chip, init[i].offset, init[i].value);
 }
 
-static int z_mute_pins(struct creative_chip *chip)
-{
-	static const u8 pins[] = { ZXR_ACM_HP_PIN, ZXR_REAR_HP_PIN,
-				   ZXR_FRONT_PIN, ZXR_REAR_SURR_PIN };
-	unsigned int i;
-	int err;
-
-	for (i = 0; i < ARRAY_SIZE(pins); i++) {
-		err = z_set_output_pin(chip, pins[i], 0);
-		if (err)
-			return err;
-	}
-	return z_write(chip, ZXR_FRONT_PIN, AC_VERB_SET_EAPD_BTLENABLE, 0);
-}
-
-/*
- * Best-effort safety stop after a failed output switch: mute all three GPIO
- * amp lines and the two analog output pins. The caller returns the original
- * error, so the upper layer repeats its own mute.
- */
-static void zxr_force_amps_off(struct creative_chip *chip)
-{
-	z_gpio_command(chip, 0x002); /* front amp off */
-	z_gpio_command(chip, 0x003); /* surround amp off */
-	z_gpio_command(chip, 0x005); /* HP amp off */
-	z_set_output_pin(chip, ZXR_FRONT_PIN, 0);
-	z_set_output_pin(chip, ZXR_ACM_HP_PIN, 0);
-}
-
 static const struct {
 	u8 nid;
 	u32 cfg;
@@ -71,14 +41,18 @@ static const struct {
 
 static int zxr_set_pin_configs(struct creative_chip *chip)
 {
+	const struct z_card_desc *d = z_card(chip);
+	const struct z_seq_hw *hw = z_seq_hw(chip);
 	unsigned int i, byte;
 	u32 cfg, got;
 	int err;
 
-	for (i = 0; i < ARRAY_SIZE(zxr_pin_configs); i++) {
-		cfg = zxr_pin_configs[i].cfg;
+	if (!d || !hw)
+		return -ENODEV;
+	for (i = 0; i < d->pincfg_count; i++) {
+		cfg = d->pincfg[i].cfg;
 		for (byte = 0; byte < 4; byte++, cfg >>= 8) {
-			err = z_write(chip, zxr_pin_configs[i].nid,
+			err = z_write(chip, d->pincfg[i].nid,
 					AC_VERB_SET_CONFIG_DEFAULT_BYTES_0 + byte,
 					cfg & 0xff);
 			if (err)
@@ -89,23 +63,197 @@ static int zxr_set_pin_configs(struct creative_chip *chip)
 	/* Read back, as mainline's set_pincfg() does; a mismatch is a
 	 * diagnostic, not a reason to abort bring-up.
 	 */
-	for (i = 0; i < ARRAY_SIZE(zxr_pin_configs); i++) {
-		err = z_read(chip, ZXR_MAIN_CAD, zxr_pin_configs[i].nid,
+	for (i = 0; i < d->pincfg_count; i++) {
+		err = z_read(chip, hw->main_cad, d->pincfg[i].nid,
 			       AC_VERB_GET_CONFIG_DEFAULT, 0, &got);
 		if (err) {
 			dev_warn(chip->dev,
 				 "ZxR: pin 0x%02x config default read failed (%d)\n",
-				 zxr_pin_configs[i].nid, err);
+				 d->pincfg[i].nid, err);
 		} else if (got != zxr_pin_configs[i].cfg) {
 			dev_warn(chip->dev,
 				 "ZxR: pin 0x%02x config default %#010x, expected %#010x\n",
-				 zxr_pin_configs[i].nid, got,
-				 zxr_pin_configs[i].cfg);
+				 d->pincfg[i].nid, got,
+				 d->pincfg[i].cfg);
 		}
 	}
 	return 0;
 }
 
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
+
+int z_mute_pins(struct creative_chip *chip)
+{
+	static const u8 pins[] = { ZXR_ACM_HP_PIN, ZXR_REAR_HP_PIN,
+				   ZXR_FRONT_PIN, ZXR_REAR_SURR_PIN };
+	unsigned int i;
+	int err;
+
+	for (i = 0; i < ARRAY_SIZE(pins); i++) {
+		err = z_set_output_pin(chip, pins[i], 0);
+		if (err)
+			return err;
+	}
+	return z_write(chip, ZXR_FRONT_PIN, AC_VERB_SET_EAPD_BTLENABLE, 0);
+}
+
+/*
+ * Best-effort safety stop after a failed output switch: mute all three GPIO
+ * amp lines and the two analog output pins. The caller returns the original
+ * error, so the upper layer repeats its own mute.
+ */
+static void zxr_force_amps_off(struct creative_chip *chip)
+{
+	z_gpio_command(chip, 0x002); /* front amp off */
+	z_gpio_command(chip, 0x003); /* surround amp off */
+	z_gpio_command(chip, 0x005); /* HP amp off */
+	z_set_output_pin(chip, ZXR_FRONT_PIN, 0);
+	z_set_output_pin(chip, ZXR_ACM_HP_PIN, 0);
+}
+
 static int z_wake_node(struct creative_chip *chip, u8 nid, bool *stayed_asleep)
 {
 	return z_wake_codec_node(chip, ZXR_MAIN_CAD, nid, 0, stayed_asleep);
@@ -117,7 +265,7 @@ int z_wake_dbpro_node(struct creative_chip *chip, u8 nid,
 	return z_wake_codec_node(chip, ZXR_DBPRO_CAD, nid, deadline, stayed_asleep);
 }
 
-static int zxr_pmr1(struct creative_chip *chip)
+int zxr_pmr1(struct creative_chip *chip)
 {
 	u32 reg, new;
 	int err;
@@ -196,92 +344,9 @@ int zxr_send_dbpro_verbs(struct creative_chip *chip)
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
@@ -524,7 +589,7 @@ static int zxr_setup_speakers(struct creative_chip *chip)
 	return err ?: z_speaker_mute(chip, false);
 }
 
-static int z_setup_output(struct creative_chip *chip, bool speakers)
+int z_setup_output(struct creative_chip *chip, bool speakers)
 {
 	return speakers ? zxr_setup_speakers(chip) : zxr_setup_headphones(chip);
 }
@@ -539,7 +604,7 @@ static int z_setup_output(struct creative_chip *chip, bool speakers)
 #define ZXR_SRC_CLOCK_192	0x83
 #define ZXR_DIRECT_MAX_PAIRS	16
 
-static int z_set_dsp_playback_ref(struct creative_chip *chip, bool on)
+int z_set_dsp_playback_ref(struct creative_chip *chip, bool on)
 {
 	enum z_dsp_playback_ref target = on ? Z_DSP_REF_OWNED : Z_DSP_REF_ABSENT;
 	int refs, host, wuh, expected, actual, err, command_err;
@@ -601,18 +666,7 @@ static int z_set_dsp_playback_ref(struct creative_chip *chip, bool on)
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
@@ -693,7 +747,7 @@ out:
 	return err;
 }
 
-static int zxr_direct_route(struct creative_chip *chip, unsigned int rate)
+int zxr_direct_route(struct creative_chip *chip, unsigned int rate)
 {
 	u8 cp_rate;
 	unsigned int pairs;
@@ -727,55 +781,6 @@ static int zxr_direct_route(struct creative_chip *chip, unsigned int rate)
 	return err ?: zxr_direct_copy_routes(chip, pairs, rate == 192000);
 }
 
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
-
 /* Family hook: pick the card's Direct output pin pair. */
 int z_select_direct_output(struct creative_chip *chip, bool hp)
 {
diff --git a/creative_core.c b/creative_core.c
index dc6a3a2..59ad86c 100644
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
