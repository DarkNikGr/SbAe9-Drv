# 05l — Z SE build-only skeleton

Status: read-only plan/patch, 2026-12-06. No driver source in
`/home/darknik/work/zxr-final` was modified; no QEMU/VM.
Basis: `sb-refactor` at `9a27ec8` (`docs: add the Z SE probe plan and
status`), source identical to `e9139c0` for the files below.

The skeleton adds the Z SE board ops and a card-only `zse.c`, but **does
not bind** the card: root selection still refuses Z SE, there is no
`z_family` parameter, and the PCI id_table is unchanged. ZxR behavior is
unchanged.

## 1. Skeleton design

- New `cards/z/zse/zse.c`:
  - `zse_identify()` — `-EOPNOTSUPP` until C5–C8 provide the identify
    helper.
  - `zse_bringup()` — `-EOPNOTSUPP`.
  - `zse_pcm_init()` — `-EOPNOTSUPP` (later: PCM 0 only).
  - `zse_controls_add()` — `-EOPNOTSUPP` (later: Master Volume/Switch).
  - `zse_shutdown()` — `-EOPNOTSUPP`.
  - `zse_ops` and `creative_board_zse` with `.ops = &zse_ops`.
- `creative_board_ops` gains four new slots used by the Z family:
  `identify`, `bringup`, `shutdown`, `add_controls`. Existing AE/ZxR
  tables use designated initializers, so they are unaffected.
- `creative_board_zse` moves from `cards/z/z_cards.c` to `zse.c` so the
  card owns its ops. The extern in `z.h` already exists.
- `cards/z/z_family.c` includes `zse/zse.c` after `z_cards.c`; no other
  include changes.
- No `id_table`, `z_family` parameter, root probe, udev/config or
  `config/z` changes in this commit.

Why this cannot change ZxR: the board object is not selected by root
(`creative_board_lookup()` still refuses Z SE at
`creative_core.c:354-362`), so `zse_ops` is never called. The only common
change is four unused function-pointer fields in `creative_board_ops`.

## 2. Exact patch

Save as `/tmp/zse.patch`:

```sh
cd /home/darknik/work/zxr-final
git apply --check /tmp/zse.patch
git apply /tmp/zse.patch
```

```diff
diff --git a/cards/common/creative_board.h b/cards/common/creative_board.h
index 18eb27e..21e05d9 100644
--- a/cards/common/creative_board.h
+++ b/cards/common/creative_board.h
@@ -81,6 +81,11 @@ struct creative_board_ops {
 	void (*quiesce)(struct creative_chip *chip);		/* suspend: before the rings go */
 	void (*tick)(struct creative_chip *chip);		/* ae9_hb_work() */
 	void (*controls_add)(struct creative_chip *chip);	/* ae9_hu_controls_add() */
+	/* Z/Zx/Z SE first-probe dispatch (C5-C8); stubs return -EOPNOTSUPP */
+	int (*identify)(struct creative_chip *chip);
+	int (*bringup)(struct creative_chip *chip);
+	int (*shutdown)(struct creative_chip *chip);
+	int (*add_controls)(struct creative_chip *chip);
 	int (*pcm_init)(struct creative_chip *chip);		/* creative_pcm_init() */
 	void (*resumed)(struct creative_chip *chip);		/* resume_work(), after the bring-up */
 	void (*state_show)(struct seq_file *m, struct creative_chip *chip); /* debugfs state */
diff --git a/cards/z/z_cards.c b/cards/z/z_cards.c
index d8b8dc0..f74336d 100644
--- a/cards/z/z_cards.c
+++ b/cards/z/z_cards.c
@@ -123,15 +123,6 @@ const struct creative_board creative_board_zx = {
 	.caps = 0,
 };
 
-const struct creative_board creative_board_zse = {
-	.subsys = 0,
-	.name = "Sound Blaster Z SE",
-	.driver_id = "SB-ZSE",
-	.family = CREATIVE_FAMILY_Z,
-	.z = &z_cards[4],
-	.caps = 0,
-};
-
 const struct z_card_desc *z_card(const struct creative_chip *chip)
 {
 	return chip->board ? chip->board->z : NULL;
diff --git a/cards/z/z_family.c b/cards/z/z_family.c
index 1772946..798e010 100644
--- a/cards/z/z_family.c
+++ b/cards/z/z_family.c
@@ -4,4 +4,5 @@
 // remaining Z-family quirks. The family descriptor table is not bound yet.
 #include "z/z.c"
 #include "z_cards.c"
+#include "zse/zse.c"
 #include "zxr/zxr_core.c"
diff --git a/cards/z/zse/zse.c b/cards/z/zse/zse.c
new file mode 100644
index 0000000..916f370
--- /dev/null
+++ b/cards/z/zse/zse.c
@@ -0,0 +1,54 @@
+// SPDX-License-Identifier: GPL-2.0-or-later
+// Sound Blaster Z SE (PCI 1102:0012 / subsystem 0028, codec 11020028).
+//
+// Build-only skeleton. The probe is not wired into root selection and no
+// PCI id_table entry is added. The stubs keep the first-probe contract in
+// one place and return -EOPNOTSUPP until C5-C8 provide the family helpers.
+
+#include <linux/errno.h>
+
+#include "../../common/creative_board.h"
+#include "../z.h"
+
+static int zse_identify(struct creative_chip *chip)
+{
+	return -EOPNOTSUPP;
+}
+
+static int zse_bringup(struct creative_chip *chip)
+{
+	return -EOPNOTSUPP;
+}
+
+static int zse_pcm_init(struct creative_chip *chip)
+{
+	return -EOPNOTSUPP;
+}
+
+static int zse_controls_add(struct creative_chip *chip)
+{
+	return -EOPNOTSUPP;
+}
+
+static int zse_shutdown(struct creative_chip *chip)
+{
+	return -EOPNOTSUPP;
+}
+
+static const struct creative_board_ops zse_ops = {
+	.identify = zse_identify,
+	.bringup = zse_bringup,
+	.shutdown = zse_shutdown,
+	.pcm_init = zse_pcm_init,
+	.add_controls = zse_controls_add,
+};
+
+const struct creative_board creative_board_zse = {
+	.subsys = 0,
+	.name = "Sound Blaster Z SE",
+	.driver_id = "SB-ZSE",
+	.family = CREATIVE_FAMILY_Z,
+	.z = &z_cards[4],
+	.caps = 0,
+	.ops = &zse_ops,
+};
```

## 3. Apply-check and build

Against the current working tree:

```text
git apply --check /tmp/zse.patch -> exit 0 (no output)
```

Build in a detached worktree at `9a27ec8` with the patch applied:

```text
make -j4 -> clean
  CC [M] creative_core.o
  ...
  LD [M] snd-hda-codec-creative.ko
```

The worktree build is a source-only check; no module was installed and no
hardware was touched. The patched tree contains 4 changed files plus the
new `cards/z/zse/zse.c`.

## 4. Expected dmesg / refusal path

Normal module load (no `0028` override):

- No Z SE line at all; `creative_board_lookup()` is only called for an
  id_table match (`0010:0071/0081`, `0012:0033`) or an explicit
  `driver_override`.
- ZxR logs are unchanged.

A `driver_override` on a Z SE (`1102:0012` / `0028`) reaches
`creative_board_lookup()` and still hits the existing Z family refusal
(`creative_core.c:354-362`):

```text
Sound Blaster Z SE detected (PCI 1102:0012, subsystem 1102:0028): the Z-family layer is not enabled yet; leaving it to the in-tree ca0132 driver
```

Then `-ENODEV` from probe: no ALSA card, no PCM, no controls, no
`zse_*` log. This is the expected build-only state.

If the board were selected by future code before C5–C8, the first call
would be `zse_bringup()` and return `-EOPNOTSUPP`; root must fail the
probe rather than fall through to AE. There is no such path in this
patch.

## 5. Rollback

```sh
cd /home/darknik/work/zxr-final
git apply -R /tmp/zse.patch
make -j4
```

or revert the commit. No persistent state, no module option, no
`/etc`/udev/config change. The Z SE remains refused and the in-tree
`ca0132` fallback is untouched.

## 6. What remains before the first probe

- **C5:** `cards/z/z_pcm.c`; `z_pcm_init_base()` PCM 0 only, Z default
  profile.
- **C6:** family `z_seq.c`; type-verbs move, identify/prepare/pin-apply
  helpers.
- **C7:** family `z_core.c`; Master Volume/Switch only helper.
- **C8:** family bring-up/board ops and root ops dispatch; replace the
  `zse_*` stubs with the real calls and add `z_family` opt-in/root
  selection.
- C3 is applied; C4 (OutFX) is optional for the first PCM 0/volume probe,
  but the minimal bring-up must not call OutFX.
- No config activation, no id_table entry, no other Z card.

## 7. Sources

- Current HEAD `9a27ec8`; source state `e9139c0`.
- `cards/common/creative_board.h:70-137`; `cards/z/z_cards.c:64-65,
  123-133`; `cards/z/z_family.c:1-7`; `cards/z/z.h` externs.
- Root refusal `creative_core.c:354-362`; board assignment `:3952-3957`;
  `pci_set_master` `:3912-3913`.
- `05k-zse-probe.md` §1-5; `05j-c5-pcm.md` §2-3;
  `05g-next-extraction.md` §3.
