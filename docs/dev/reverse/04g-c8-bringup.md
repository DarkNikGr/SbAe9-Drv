# 04g — C8 bring-up / root ops for the first Z SE probe

Status: **C8a is apply-checkable and build-checked** against `1118bff`;
C8b (the functional PCM 0 probe) is a plan because C5/C7 helpers do not
exist in this tree. No source in `/home/darknik/work/zxr-final` was modified;
no QEMU was run.

## 1. Result

| Item | Value |
|---|---|
| Target commit | `1118bff` (`docs: update Zx/ZSE verification and reverse-engineering status`) |
| C8a patch files | `creative_core.c`, `cards/z/zse/zse.c` |
| `git apply --check` | **PASS**, exit `0` on a clean worktree at `1118bff` |
| `git diff --check` | **PASS**, exit `0` |
| Build | **PASS**: `make -j4` exit `0`; module linked |
| C8a probe result | opt-in Z SE reaches `zse_bringup()` and returns `-EOPNOTSUPP`; no card/PCM/controls, no AE fallback |
| C8b | functional PCM 0/Master probe; requires C5 (`z_pcm_init_base`) and C7 (`z_master_controls_add`) first |

Patch stat:

```text
 cards/z/zse/zse.c |   2 +
 creative_core.c   | 106 +++++++++++++++++++++++++++++++++++++++---------------
 2 files changed, 80 insertions(+), 28 deletions(-)
```

## 2. Current tree at 1118bff

Already present:

- `z_pci_match` / root probe still refuses all Z/Zx/Z SE
  (`creative_core.c:303-362,3912-3970`).
- `zse/zse.c` build-only skeleton with stub ops (`-EOPNOTSUPP`).
- `creative_board_ops` has `identify`, `bringup`, `shutdown`, `add_controls`
  (`cards/common/creative_board.h:85-89`).
- C3 InFX, C4 OutFX, type-verbs `z_send_type_verbs` in `z_seq.c`, and the
  Z route/GPIO/PMR1 helpers in `z/z_route.c`.

Missing for a functional first probe:

- **C5**: `cards/z/z_pcm.c` / `z_pcm_init_base()` for PCM 0.
- **C7**: family Master Volume/Switch helper (`z_master_controls_add`).
- **C8 family helpers**: `z_hda_start`, `z_bringup_minimal`,
  `z_identify_codec`, `z_shutdown`.
- Root resume/error dispatch for board ops.

C8a below is the safe root/opt-in half. C8b is the functional half.

## 3. C8a — apply-checkable root/opt-in patch

Extract and apply:

```sh
python3 - <<'EOF'
import pathlib, re
s = pathlib.Path("docs/dev/reverse/04g-c8-bringup.md").read_text()
m = re.search(r"^diff --git .*?(?=^\x60{3}$)", s, re.S | re.M)
pathlib.Path("/tmp/04g.patch").write_text(m.group(0))
EOF
git apply --check /tmp/04g.patch      # verified 0 on 1118bff
git apply /tmp/04g.patch
```

```diff
diff --git a/cards/z/zse/zse.c b/cards/z/zse/zse.c
index 916f370..fbc720c 100644
--- a/cards/z/zse/zse.c
+++ b/cards/z/zse/zse.c
@@ -17,6 +17,8 @@ static int zse_identify(struct creative_chip *chip)
 
 static int zse_bringup(struct creative_chip *chip)
 {
+	dev_err(chip->dev,
+		"Z SE: bring-up not implemented yet (C5-C8 pending)\n");
 	return -EOPNOTSUPP;
 }
 
diff --git a/creative_core.c b/creative_core.c
index 626ac18..e3a8108 100644
--- a/creative_core.c
+++ b/creative_core.c
@@ -77,6 +77,16 @@ static unsigned int acm_heartbeat_ms = 500;
 module_param(acm_heartbeat_ms, uint, 0444);
 MODULE_PARM_DESC(acm_heartbeat_ms, "Head-unit heartbeat poll interval (ms; 0 = off, used by tools/verbdiff; default 500)");
 
+/*
+ * First Z SE probe opt-in. Default 0: the id_table is unchanged and no Z
+ * card is bound unless a driver_override/new_id sends it here. Only the
+ * Sound Blaster Z SE (PCI 1102:0012 / subsystem 0028) is opened in this
+ * stage; Z/Zx remain refused.
+ */
+static bool z_family;
+module_param(z_family, bool, 0444);
+MODULE_PARM_DESC(z_family, "Enable the first Z SE probe path (default 0; bind with driver_override)");
+
 /*
  * The start-up tail: Windows' codec-1 boot stream from the first verb after
  * its MASTERCONTROL boot handshake (entries 1334-3164 of the captured
@@ -300,30 +310,39 @@ MODULE_DEVICE_TABLE(pci, creative_pci_tbl);
 /* The full PCI/codec identification table lives in its own file. */
 #include "creative_board_id.c"
 
-static bool zxr_pci_match(const struct pci_dev *pdev)
+static bool z_pci_match(const struct pci_dev *pdev)
 {
-	return creative_board_identify(pdev).kind == CREATIVE_BOARD_ZXR;
+	struct creative_board_ident id = creative_board_identify(pdev);
+
+	if (id.kind == CREATIVE_BOARD_ZXR)
+		return true;
+	if (id.kind == CREATIVE_BOARD_ZSE && z_family)
+		return true;
+	return false;
 }
 static const struct creative_bar_layout *
-creative_board_lookup(struct pci_dev *pdev, bool zxr_candidate)
+creative_board_lookup(struct pci_dev *pdev, bool z_candidate)
 {
 	static const struct creative_bar_layout creative_layout = {
 		.hda_bar = 0, .ext_bar = 2, .ext_min_size = 0x4000,
 	};
 	struct creative_board_ident id = creative_board_identify(pdev);
 
-	if (zxr_candidate) {
+	if (z_candidate) {
 		/*
 		 * The PCI subsystem says "Z family"; the codec SSID read in
-		 * zxr_identify() then confirms the ZxR (0x11020033) or
-		 * declines a plain Z with a clear message.
+		 * the card identify op then confirms the exact board or
+		 * declines it with a clear message.
 		 */
+		if (id.kind == CREATIVE_BOARD_ZSE)
+			dev_info(&pdev->dev,
+				 "Sound Blaster Z SE detected: first-probe opt-in enabled\n");
 		if (pci_resource_len(pdev, 0) < 0x4000 ||
 		    pci_resource_len(pdev, 2) < creative_layout.ext_min_size ||
 		    !(pci_resource_flags(pdev, 0) & IORESOURCE_MEM) ||
 		    !(pci_resource_flags(pdev, 2) & IORESOURCE_MEM)) {
 			dev_warn(&pdev->dev,
-				 "ZxR candidate has invalid BAR0/BAR2 resources\n");
+				 "Z candidate has invalid BAR0/BAR2 resources\n");
 			return NULL;
 		}
 		return &creative_layout;
@@ -3893,13 +3912,14 @@ static int creative_probe(struct pci_dev *pdev,
 			      const struct pci_device_id *ent)
 {
 	const struct creative_bar_layout *layout;
-	bool zxr_candidate = zxr_pci_match(pdev);
+	struct creative_board_ident id = creative_board_identify(pdev);
+	bool z_candidate = z_pci_match(pdev);
 	struct creative_chip *chip;
 	unsigned long flags;
 	int ret;
 
 	/* Select the board before enabling or mapping the function. */
-	layout = creative_board_lookup(pdev, zxr_candidate);
+	layout = creative_board_lookup(pdev, z_candidate);
 	if (!layout)
 		return -ENODEV;
 
@@ -3909,7 +3929,7 @@ static int creative_probe(struct pci_dev *pdev,
 		return ret;
 	}
 
-	if (!zxr_candidate)
+	if (!z_candidate)
 		pci_set_master(pdev);
 
 
@@ -3949,12 +3969,23 @@ static int creative_probe(struct pci_dev *pdev,
 	chip = devm_kzalloc(&pdev->dev, sizeof(*chip), GFP_KERNEL);
 	if (!chip)
 		return -ENOMEM;
-	if (zxr_candidate)
+	switch (id.kind) {
+	case CREATIVE_BOARD_ZXR:
 		chip->board = &creative_board_zxr;
-	else if (pdev->subsystem_device == CREATIVE_SUBSYS_AE7)
-		chip->board = &creative_board_ae7;
-	else
-		chip->board = &creative_board_ae9;
+		break;
+	case CREATIVE_BOARD_ZSE:
+		if (!z_family) {
+			dev_err(chip->dev,
+				"Z SE probe reached board selection without the opt-in\n");
+			return -ENODEV;
+		}
+		chip->board = &creative_board_zse;
+		break;
+	default:
+		chip->board = pdev->subsystem_device == CREATIVE_SUBSYS_AE7 ?
+			      &creative_board_ae7 : &creative_board_ae9;
+		break;
+	}
 	chip->r51_sel = -1;	/* no router-chip parameter selected yet */
 	chip->rirb_send_wp = -1;
 	chip->rirb_wp0 = -1;
@@ -3983,7 +4014,7 @@ static int creative_probe(struct pci_dev *pdev,
 	chip->hu_display_to = -1;
 	chip->hda_regs = pcim_iomap_table(pdev)[layout->hda_bar];
 	chip->ext_regs = pcim_iomap_table(pdev)[layout->ext_bar];
-	if (!creative_is_zxr(chip) && vlog_buf) {
+	if (chip->board->family == CREATIVE_FAMILY_AE && vlog_buf) {
 		mutex_lock(&vlog_owner_lock);
 		if (!rcu_access_pointer(vlog_owner)) {
 			chip->trace_owner = true;
@@ -4047,14 +4078,18 @@ static int creative_probe(struct pci_dev *pdev,
 		 layout->hda_bar, chip->hda_regs,
 		 layout->ext_bar, chip->ext_regs);
 
-	if (creative_is_zxr(chip))
+	if (creative_has_op(chip, bringup))
+		ret = chip->board->ops->bringup(chip);
+	else if (creative_is_zxr(chip))
 		ret = zxr_bringup(chip);
 	else
 		ret = creative_hw_bringup_retry(chip, "probe");
 	if (ret < 0)
 		goto err_hw;
 	/* a DSP that never answered its boot handshake isn't a usable card */
-	if (!(chip->dsp_done && (creative_is_zxr(chip) || chip->hs_ok))) {
+	if (!(chip->dsp_done &&
+	      (creative_has_op(chip, bringup) || creative_is_zxr(chip) ||
+	       chip->hs_ok))) {
 		dev_err(chip->dev, "DSP did not start after %u attempt(s); not registering the card (reload the driver or power-cycle)\n",
 			CREATIVE_RESUME_TRIES);
 		ret = -EIO;
@@ -4070,9 +4105,12 @@ static int creative_probe(struct pci_dev *pdev,
 		goto err_hw;
 	}
 
-	strscpy(chip->card->driver, creative_is_zxr(chip) ? "SB-ZxR" :
-		CREATIVE_DRV_NAME,
-		sizeof(chip->card->driver));
+	if (chip->board->family == CREATIVE_FAMILY_Z)
+		strscpy(chip->card->driver, chip->board->driver_id,
+			sizeof(chip->card->driver));
+	else
+		strscpy(chip->card->driver, CREATIVE_DRV_NAME,
+			sizeof(chip->card->driver));
 	/* the board creative_board_lookup() let through (an AE-7 only with ae7=1) */
 	strscpy(chip->card->shortname, chip->board->name, sizeof(chip->card->shortname));
 	snprintf(chip->card->longname, sizeof(chip->card->longname),
@@ -4083,11 +4121,15 @@ static int creative_probe(struct pci_dev *pdev,
 	ret = creative_pcm_init(chip);
 	if (ret < 0) {
 		dev_warn(chip->dev, "PCM init failed: %d\n", ret);
-		if (creative_is_zxr(chip))
+		if (chip->board->family == CREATIVE_FAMILY_Z)
 			goto err_card;
 	}
 
-	if (creative_is_zxr(chip)) {
+	if (creative_has_op(chip, add_controls)) {
+		ret = chip->board->ops->add_controls(chip);
+		if (ret < 0)
+			goto err_card;
+	} else if (creative_is_zxr(chip)) {
 		ret = zxr_add_controls(chip);
 		if (ret < 0)
 			goto err_card;
@@ -4100,14 +4142,18 @@ static int creative_probe(struct pci_dev *pdev,
 	chip->mic_level = 99;	/* +9 dB, as Windows' capture blocks */
 	if (creative_has(chip, CREATIVE_CAP_INPUTS))
 		snd_ctl_add(chip->card, snd_ctl_new1(&mic_level_control, chip));
-	if (creative_has(chip, CREATIVE_CAP_ES9038))
+	if (chip->board->family == CREATIVE_FAMILY_AE &&
+	    creative_has(chip, CREATIVE_CAP_ES9038))
 		CREATIVE_CALL(chip, dac_filter_add, chip);
+	/* Keep the common FX state initialised for every board, as before. */
 	creative_fx_init(chip);
-	if (creative_has(chip, CREATIVE_CAP_SBX))
-		creative_fx_controls_add(chip);
 	chip->cv.sent_voicefx = chip->cv.sent_miceq = -1;
-	if (creative_has(chip, CREATIVE_CAP_CV))
-		ae_cv_controls_add(chip);
+	if (chip->board->family == CREATIVE_FAMILY_AE) {
+		if (creative_has(chip, CREATIVE_CAP_SBX))
+			creative_fx_controls_add(chip);
+		if (creative_has(chip, CREATIVE_CAP_CV))
+			ae_cv_controls_add(chip);
+	}
 
 	/* IRQ before the card goes public: playback/capture need period
 	 * interrupts, so a failure is fatal; sync_irq lets ALSA synchronise
@@ -4164,6 +4210,10 @@ static int creative_probe(struct pci_dev *pdev,
 		dev_info(chip->dev, "ZxR: ACM PCMs registered\n");
 		return 0;
 	}
+	if (chip->board->family == CREATIVE_FAMILY_Z) {
+		dev_info(chip->dev, "Z SE: first-probe card registered (no debugfs yet)\n");
+		return 0;
+	}
 
 	chip->dbg_dir = debugfs_create_dir("creative_ae9", NULL);
 	if (chip->dbg_dir == ERR_PTR(-EEXIST))
```

### 3.1 What C8a does

- Adds `z_family` bool module parameter, default **0**, mode 0444.
- `z_pci_match()` accepts:
  - ZxR always (as today);
  - Z SE only when `z_family` is true.
- `creative_board_lookup()`:
  - ZxR and opted-in Z SE share the BAR0/BAR2 checks
    (`>= 0x4000`, `IORESOURCE_MEM`), with a clear `Z candidate` warning;
  - Z SE logs `Sound Blaster Z SE detected: first-probe opt-in enabled`;
  - Z/Zx still hit the existing refusal path.
- `creative_probe()`:
  - reads `id.kind` once and selects `creative_board_zxr`,
    `creative_board_zse` (opt-in only) or the existing AE board, **before**
    any AE capability/control/PCM test;
  - skips the early `pci_set_master()` for every Z candidate (ZxR already
    did; Z SE is now the same); AE keeps the early master;
  - dispatches `ops->bringup` when present, else ZxR `zxr_bringup()`, else
    AE retry;
  - accepts `dsp_done` for a board with a bringup op;
  - uses `board->driver_id` for Z boards (`SB-ZSE`/`SB-ZxR`); AE keeps the
    module driver name;
  - makes a Z-family PCM failure fatal;
  - dispatches `ops->add_controls` when present, else ZxR/AE controls;
  - gates AE-only DAC-filter/FX/CV control registration on
    `board->family == CREATIVE_FAMILY_AE`, while keeping the common
    `creative_fx_init()`/CV state initialisation as before;
  - skips the AE trace and AE debugfs on a Z SE, returning after
    `snd_card_register` with `Z SE: first-probe card registered (no debugfs yet)`.
- `zse_bringup()` now logs `Z SE: bring-up not implemented yet (C5-C8 pending)`
  and returns `-EOPNOTSUPP`.

### 3.2 C8a expected behavior

Default load (`z_family=0`):

- `creative_board_lookup()` still refuses Z SE with the existing
  `... the Z-family layer is not enabled yet ...` line.
- No ID change, no auto-bind, ZxR/AE unchanged.

Opt-in load + `driver_override` on `0028`:

```text
Sound Blaster Z SE detected: first-probe opt-in enabled
Z SE: bring-up not implemented yet (C5-C8 pending)
```

Probe returns `-EOPNOTSUPP`; no ALSA card, PCM, controls; no AE board, no
AE controls. This is the C8a negative checkpoint, not the functional probe.

Z/Zx (`0023/0024/0025/0027`) remain refused even with `z_family=1`: only
`CREATIVE_BOARD_ZSE` is opened.

## 4. C8b — functional C8 plan

C8b is **not apply-checkable now** because the C5/C7 helpers and family
bring-up exports are absent. The exact shape:

### 4.1 `cards/z/zse/zse.c` final ops

```c
static int zse_identify(struct creative_chip *chip)
{
	return z_identify_codec(chip, 0x11020028, "Z SE");
}

static int zse_bringup(struct creative_chip *chip)
{
	return z_bringup_minimal(chip);
}

static int zse_pcm_init(struct creative_chip *chip)
{
	return z_pcm_init_base(chip);	/* PCM 0 only */
}

static int zse_controls_add(struct creative_chip *chip)
{
	return z_master_controls_add(chip);	/* Master Volume/Switch only */
}

static int zse_shutdown(struct creative_chip *chip)
{
	return z_shutdown(chip);
}

static const struct creative_board_ops zse_ops = {
	.identify = zse_identify,
	.bringup = zse_bringup,
	.shutdown = zse_shutdown,
	.pcm_init = zse_pcm_init,
	.add_controls = zse_controls_add,
};
```

### 4.2 Family helpers

Add to `cards/z/z.h`/`cards/z/z_core.c` (C8):

```c
int z_identify_codec(struct creative_chip *chip, u32 ssid, const char *tag);
int z_hda_start(struct creative_chip *chip);
int z_bringup_minimal(struct creative_chip *chip);
int z_shutdown(struct creative_chip *chip);
```

`z_hda_start()` is the generic form of `zxr_hda_start()`:

1. read GCAP, compute `playback_stream_base`, set tag 1;
2. `creative_zxr_hold_reset()` + `creative_hw_reset()`;
3. GCTL reset + `AZX_GCTL_UNSOL`, delay, STATESTS -> `codec_mask`;
4. `pci_set_master(chip->pci)` **after** STATESTS, before type verbs/CORB;
5. `z_send_type_verbs(chip, ops->type_verbs, ops->type_verbs_count)`
   (Z SE passes `NULL, 0`, selecting the 37-dword `z_type_verbs`; ZxR
   passes `zxr_type_verbs, 20`);
6. `creative_corb_init()`;
7. `ops->identify(chip)`; Z SE refuses any SSID != `0x11020028` with
   `-ENODEV` before card/PCM/control creation.

`z_bringup_minimal()` then does only:

- reset the minimal `chip->z` state (volume/mute defaults from C7 profile);
- `z_hda_start()`;
- `z_bar2_init()`, `z_pre_dsp()`, `z_set_pin_configs()`, `z_pmr1()`
  (`cards/z/z/z_route.c`);
- `z_load_firmware()` (C2; `ctefx.bin`, marker `0x40004`);
- the minimal DAC2PORT/route needed for PCM 0 to reach the front DAC
  (C6/C7 helper; no FX, no capture, no DBpro, no optical, no Direct);
- return 0. No `zxr_apply_output`, no OutFX, no InFX, no DBpro wake.

`z_shutdown()` does reset/CORB free/pci clear-master; no AE/ZxR shutdown.

### 4.3 Board ops additions

Add to `struct creative_board_ops`:

```c
const u32 *type_verbs;
unsigned int type_verbs_count;
int (*prepare)(struct creative_chip *chip);	/* optional minimal prep */
```

ZSE: `type_verbs = NULL`, `type_verbs_count = 0`, `identify/bringup/
shutdown/pcm_init/add_controls` as above, no `prepare` (or a minimal
prepare for pin/DAC2PORT).
ZxR: `type_verbs = zxr_type_verbs`, count 20; keep its existing
bringup/shutdown wrappers.

### 4.4 Root dispatch after C8b

- Probe already dispatches `ops->bringup`/`ops->add_controls` from C8a.
- Resume (`creative_resume_work`) must use:
  ```c
  if (creative_has_op(chip, bringup))
          ret = chip->board->ops->bringup(chip);
  else if (creative_is_zxr(chip))
          ret = zxr_bringup(chip);
  else
          ret = ...AE retry...
  ```
- Error/shutdown path must call `ops->shutdown` when present; otherwise the
  existing ZxR/AE path.
- `cards/z/z_dsp.c` `z_fw_tag()` must return `Z SE`, not `Z-family`, for
  `Z_CARD_ZSE` (same short-tag mapping as `z_fx_tag()`).
- IRQ: keep the existing request IRQ. The non-ZxR handler branches for
  capture/xcap must be verified no-op with no capture PCMs; if not, gate
  them on `board->family == CREATIVE_FAMILY_AE` or add a Z SE no-op. The
  first probe has no capture device.
- Debugfs: keep the C8a Z SE return (no AE debugfs). A later step can add a
  Z SE `state`/`cmd` node.

## 5. Test ladder

### 5.1 C8a (apply now)

```sh
make -j4
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative z_family=1
lspci -D -d 1102:0012
# still no bind; only an explicit override:
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
echo snd-hda-codec-creative | sudo tee /sys/bus/pci/devices/$BDF/driver_override
echo $BDF | sudo tee /sys/bus/pci/drivers_probe
dmesg | tail -40
```

Expected: opt-in line + `Z SE: bring-up not implemented yet (C5-C8 pending)`,
probe `-EOPNOTSUPP`, no card/PCM/controls, no AE fallback. With
`z_family=0`, the old refusal line appears and no `zse_*` call.

### 5.2 C8b (after C5/C7/C8b)

1. `modprobe snd-hda-codec-creative z_family=1`; no auto-bind.
2. `driver_override`/`drivers_probe` for the `0028` BDF.
3. `dmesg` expected:
   - `Sound Blaster Z SE detected: first-probe opt-in enabled`
   - `Z: codec-type Zx, 37 dwords`
   - `Z SE: main codec confirmed (SSID 0x11020028)`
   - `Z SE: DSP ready (ctefx.bin, 0x40004 = 1)`
   - card registration, PCM 0 only.
4. `aplay -l`, `/proc/asound/cards`; `amixer -c <id> scontrols`:
   only `Master Playback Volume`/`Master Playback Switch` (plus generic
   card model, no InFX/Output Select/Head Unit/DAC Filter).
5. `aplay -D hw:<id>,0 -f S16_LE -r 48000 -c 2 -d 1 /dev/zero`;
   `amixer set Master 50%`; mute/unmute; verify audible/silent.
6. 10 module reloads and 5 suspend/resume cycles; no firmware timeout,
   no card hang, no oops.
7. `tests/z-family-smoke.sh "<id>"`.

### 5.3 Refusal tests

- Z SE with wrong codec SSID: `Z SE: codec SSID ... not supported`,
  `-ENODEV`, no card.
- Z/Zx (`0023/0024/0025/0027`) with `z_family=1`: still refused.
- `z_family=0`: no Z SE bind even with override.
- ZxR and AE-9/AE-7: unchanged acceptance.

## 6. Safety

- `id_table` is unchanged; no `0028` entry; no auto-bind.
- `z_family` defaults to 0; only `driver_override`/`new_id` reaches the
  probe.
- No udev rule, no `modprobe.d` file, no `config/z` profile is installed or
  enabled by C8a/C8b.
- Only `0028` is opened; `0023/0024/0025/0027` remain refused.
- Z SE board `.caps = 0`; no AE `CREATIVE_CAP_*` path; C8a gates AE-only
  control/FX blocks by family.
- No DBpro, optical, capture, Direct, InFX/SBX/EQ, Output Select or 600 Ω
  in the minimal probe.
- `pci_set_master()` ordering: Z candidates do not set it early; C8b sets
  it in `z_hda_start` after GCTL/STATESTS, before type verbs/CORB. AE keeps
  the early master.

## 7. Rollback

C8a:

```sh
git apply -R /tmp/04g.patch       # or revert the C8a commit
make -j4
```

C8b: revert its commit/replace the zse ops with the C8a stub, rebuild.
Then:

```sh
sudo modprobe -r snd-hda-codec-creative
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
sudo sh -c "echo '' > /sys/bus/pci/devices/$BDF/driver_override"
sudo sh -c "echo $BDF > /sys/bus/pci/drivers_probe"
```

The in-tree `snd_hda_intel`/`ca0132` fallback should bind; Z SE in-tree
support is `[?]` (2020 codec `0028` is not in the older quirk tables). Do
not delete `/lib/firmware`; no persistent state changes.

## 8. Unknowns / blockers

- C5 `z_pcm_init_base()` and C7 `z_master_controls_add()` are absent at
  `1118bff`; C8b cannot be applied/built until they exist.
- Whether a PCM 0-only card needs IRQ for period elapse; the plan keeps the
  existing IRQ request and requires a no-oops check.
- The minimal DAC2PORT/route sequence for Z SE playback is unmeasured;
  C8b must use the C6/C7 route helper, not ZxR output routing.
- Z SE codec SSID confirmation is planned but no hardware has confirmed
  the current PCI `0028` card/fallback behavior.
- No QEMU/hardware was run; all gates above are for the first real probe.
