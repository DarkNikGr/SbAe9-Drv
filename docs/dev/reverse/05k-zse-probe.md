# 05k — minimal first Z SE probe

Status: read-only plan, 2026-12-06. No driver source changed, no QEMU/VM.
Basis: `sb-refactor` at `e9139c0` (`z: move InFX into cards/z/z_fx.c`,
C3). C4/C5–C8 are **not** applied.

This is the smallest safe probe for **Z SE**: PCI `1102:0012` /
subsystem `0028`, codec SSID `11020028`. It creates only PCM 0 and
Master Playback Volume/Switch, with no capture, optical, Direct, DBpro or
FX. It is opt-in (`z_family=0` by default), never adds `0028` to the module
id_table, and must not fall through to the AE path.

No apply-checkable diff is provided: the probe calls family helpers that
are introduced by C5–C8 (`z_pcm_init_base()`, family identify/prepare,
family control add, board-op dispatch). Applying it before those exists
would either duplicate ZxR code or call static functions that do not exist.
The exact files, functions and call order are below; it can be generated
as one patch after C5–C8.

## 1. Z SE board data and ops

Current data:

- `z_cards.c`: Z SE descriptor `Z_CARD_ZSE`, PCI `0x0028`, codec
  `0x11020028`, `.z_caps = Z_PROFILE_Z_CAPS`, Z base pins/GPIO/optical
  (`z_cards.c:64-65`).
- `creative_board_zse`: `.z = &z_cards[4]`, `.caps = 0`, `.ops = NULL`
  (`z_cards.c:126-133`).
- `ZXR_MAIN_CAD` is 1; Z SE uses codec address 1.

Add a card-only file `cards/z/zse/zse.c` and include it from
`cards/z/z_family.c` after `z_cards.c`:

```c
// cards/z/zse/zse.c
static int zse_identify(struct creative_chip *chip)
{
        return z_identify_codec(chip, 0x11020028, "Z SE");
}

static int zse_bringup(struct creative_chip *chip)
{
        return z_bringup_minimal(chip, &zse_profile);
}

static int zse_pcm_init(struct creative_chip *chip)
{
        return z_pcm_init_base(chip);   /* PCM 0 only */
}

static void zse_controls_add(struct creative_chip *chip)
{
        z_master_controls_add(chip);    /* Master Volume/Switch only */
}

static const struct z_board_ops zse_ops = {
        .identify = zse_identify,
        .bringup = zse_bringup,
        .pcm_init = zse_pcm_init,
        .add_controls = zse_controls_add,
        .shutdown = z_shutdown,
};
```

The exact function names depend on the C5–C8 exports; the important shape
is: identify → minimal bring-up → PCM 0 → Master controls. No
`zxr_add_controls`, `zxr_add_playback_controls`, `zxr_pcm_init` or
`zxr_bringup` call.

Attach the ops to the board:

```c
const struct creative_board creative_board_zse = {
        .subsys = 0,
        .name = "Sound Blaster Z SE",
        .driver_id = "SB-ZSE",
        .family = CREATIVE_FAMILY_Z,
        .z = &z_cards[4],
        .caps = 0,
        .ops = &zse_ops,
};
```

### 1.1 Minimal bring-up order

`z_bringup_minimal()` (C8 family helper) must do exactly:

1. `creative_zxr_hold_reset()` / GCTL reset (family helper from C8).
2. Read GCAP; set `playback_stream_base` from input descriptors.
3. GCTL reset + `AZX_GCTL_UNSOL`, delay, read STATESTS, set
   `codec_mask`.
4. `pci_set_master()` (family bring-up; root must not do it early for Z).
5. `z_send_type_verbs(chip)` (37-dword Zx table; C6).
6. `creative_corb_init()`.
7. `zse_identify()`: read `AC_PAR_VENDOR_ID` (must be `0x11020011`) and
   SSID (must be `0x11020028`); any mismatch returns `-ENODEV` **before**
   any control/PCM registration.
8. `z_load_firmware(chip)` (`ctefx.bin`, marker `0x40004`).
9. Minimal codec preparation: apply the Z SE `z_pincfg` table and the
   descriptor’s DAC2PORT/front pin/DAC amp defaults only. Do **not** call
   the ZxR output router, Direct clock, InFX, DBpro wake or optical setup.
10. Return 0; no routes, no effects, no capture.

The card `zse_bringup` does not create the ALSA card itself; root probe
continues to `snd_card_new`/controls/PCM as usual.

### 1.2 Minimal PCM and controls

- `z_pcm_init_base()` (from C5): creates PCM 0 only, uses the Z default
  profile (PCM 0 stereo, 44.1–192 kHz playback, 2 ch; 48 kHz default).
  The Z card add hook returns 0, so no PCM 2/3/4.
- `z_master_controls_add()` (from C7): adds only `Master Playback Volume`
  and `Master Playback Switch`; no `Output Select`, `Headphone Jack`,
  `Speaker Config`, InFX, capture or monitor.
- If a C7 helper still needs a card profile, use the Z default; do not
  attach the ZxR profile.

## 2. `z_family` opt-in and root selection

Current root still refuses Z/Zx/Z SE (`creative_core.c:354-362`) and maps
every non-ZxR/non-AE7 candidate to `creative_board_ae9`
(`creative_core.c:3952-3957`). The probe patch must change both.

### 2.1 Module parameter

Add to `creative_core.c`:

```c
static bool z_family;
module_param(z_family, bool, 0444);
MODULE_PARM_DESC(z_family,
        "Enable the Z/Zx/Z SE probe path (default 0; the card is still selected by driver_override)");
```

Default `0`. Loading it alone does not bind a Z card.

### 2.2 Candidate and board lookup

Replace `zxr_pci_match()` with a candidate test that returns:

- ZxR (`CREATIVE_BOARD_ZXR`) always, as today;
- Z SE (`CREATIVE_BOARD_ZSE`) only when `z_family` is true **and** the PCI
  subsystem is `0x0028`;
- Z/Zx remain refused for this first probe (do not open 0023/24/25/27 yet).

`creative_board_lookup()`:

- Keep the ZxR branch.
- Add a `CREATIVE_BOARD_ZSE` case: require `z_family`, BAR0/BAR2
  `>= 0x4000` and `IORESOURCE_MEM` (same checks as ZxR), then return the
  creative layout.
- Log one line: `Sound Blaster Z SE detected: first-probe opt-in enabled`.
- Other Z/Zx cases keep the existing refusal.

### 2.3 Probe order

Current probe (`creative_core.c:3896-3970`):

```c
bool zxr_candidate = zxr_pci_match(pdev);
layout = creative_board_lookup(pdev, zxr_candidate);
...
if (!zxr_candidate)
        pci_set_master(pdev);
...
if (zxr_candidate)
        chip->board = &creative_board_zxr;
else if (pdev->subsystem_device == CREATIVE_SUBSYS_AE7)
        chip->board = &creative_board_ae7;
else
        chip->board = &creative_board_ae9;
```

Replace with:

1. `bool z_candidate = z_candidate(pdev);` (true for ZxR, or ZSE with
   `z_family`).
2. `layout = creative_board_lookup(pdev, z_candidate);`
3. Do **not** call `pci_set_master()` early for a Z candidate; the family
   bring-up does it after reset/STATESTS.
4. Board assignment:
   - `CREATIVE_BOARD_ZXR` → `&creative_board_zxr`;
   - `CREATIVE_BOARD_ZSE` and `z_family` → `&creative_board_zse`;
   - AE-7 as before;
   - otherwise AE-9 (AE-9 path only; the ZSE case must return `-ENODEV` if
     `z_family` is off before reaching this).
5. Bring-up:
   - if `creative_has_op(chip, bringup)` call `ops->bringup(chip)`;
   - else ZxR `zxr_bringup()`;
   - else `creative_hw_bringup_retry()`.
6. The `dsp_done` check must accept a board with a bringup op, not only
   ZxR (`creative_has_op(chip, bringup)`), otherwise Z SE is rejected
   after successful bring-up.
7. `card->driver` uses `chip->board->driver_id` (already present); no
   hard-coded `"SB-ZxR"` for Z SE.

The full `creative_is_zxr()` to `ops` conversion is C8/C9; the probe patch
must at least route bring-up, PCM, controls, debugfs and IRQ through the
Z SE ops, or keep them inert. For the minimal probe, PCM/controls are the
only required ops; IRQ can stay off if PCM 0 uses the existing period
path, but the ZxR path uses IRQs—document the chosen behavior.

### 2.4 No AE fallback

The Z SE board must never reach:

- `ae_controls_add()` (`creative_core.c:4095`),
- `creative_fx_init()` / `creative_fx_controls_add()` (`:4105-4107`),
- `ae_cv_controls_add()` (`:4110`),
- `creative_hw_bringup_retry()` (`:4053`),
- `creative_pcm_init()`’s AE PCM block (`cards/common/pcm.c:3843-3905`).

Required guards:

- `zse_ops.pcm_init` and `zse_ops.add_controls` are non-NULL, so the
  family path wins.
- Root AE-only blocks are inside `if (board->family == CREATIVE_FAMILY_AE)`
  or `if (!creative_has_op(chip, add_controls))`.
- Z SE board `.caps = 0`, so no `CREATIVE_CAP_*` path runs.
- `creative_has()` returns true when `board == NULL`; assign
  `creative_board_zse` before any capability test.

## 3. Exact files and call order

| Step | File | Change |
| --- | --- | --- |
| 1 | `cards/z/zse/zse.c` (new) | `zse_ops`, minimal bringup/PCM/controls |
| 2 | `cards/z/z_family.c` | include `zse/zse.c` after `z_cards.c` |
| 3 | `cards/z/z_cards.c` | `.ops = &zse_ops` on `creative_board_zse` |
| 4 | `cards/common/creative_board.h` | ops slots `bringup`, `shutdown`, `add_controls` (C8 adds the rest) |
| 5 | `cards/z/z.h` | Z SE/probe helper prototypes (`z_identify_codec`, `z_bringup_minimal`, `z_pcm_init_base`, `z_master_controls_add`) after C5–C8 |
| 6 | `cards/z/z_cards.c` | `.pcm` profile not required for Z SE; C5 default handles it |
| 7 | `creative_core.c` | `z_family` param, candidate/lookup, board assignment, pci_set_master, ops bring-up/controls/PCM guards |
| 8 | `cards/common/pcm.c` | `creative_pcm_init()` returns `pcm_init` op; no Z SE path creates AE PCM/xcaps |
| 9 | `cards/z/z/z.c` | Z SE shared data already; no new card profile for PCM0 |

Call order in one probe:

```
creative_probe:
  z_candidate(pdev) -> board_lookup -> enable/map/BAR
  chip->board = &creative_board_zse
  chip->dev/pci; DMA mask; IRQ work init
  ops->bringup (zse_bringup)
      reset -> GCTL/STATESTS -> pci_set_master -> type_verbs -> CORB
      -> identify 11020028 -> z_load_firmware -> pin config -> stop
  snd_card_new; card name/driver = Z SE
  ops->pcm_init (z_pcm_init_base, PCM0 only)
  ops->add_controls (Master Volume/Switch only)
  request IRQ (or leave off)
  snd_card_register
  debugfs (optional)
```

## 4. Test ladder, expected logs and rollback

### Ladder

1. Build/install module; `modprobe snd-hda-codec-creative z_family=1`.
2. Confirm still no id_table binding: `lspci -D -d 1102:0012`, no card
   claimed until override.
3. Bind only the Z SE:
   ```sh
   BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
   echo snd-hda-codec-creative | sudo tee /sys/bus/pci/devices/$BDF/driver_override
   echo $BDF | sudo tee /sys/bus/pci/drivers_probe
   ```
4. `dmesg` checks (expected):
   - `Sound Blaster Z SE detected: first-probe opt-in enabled`
   - `Z: codec-type Zx, 37 dwords`
   - `Z SE: main codec confirmed (SSID 0x11020028)`
   - `Z SE: DSP ready (ctefx.bin, 0x40004 = 1)`
   - card registration line, PCM 0 only.
5. `aplay -l`/`/proc/asound/cards`; `amixer -c <id> scontrols` shows
   exactly Master Playback Volume/Switch (plus only unavoidable generic
   controls; no InFX/Head Unit/DAC Filter/Output Select).
6. `aplay -D hw:<id>,0 -f S16_LE -r 48000 -c 2 -d 1 /dev/zero`;
   `amixer set Master 50%`, mute/unmute; verify audible/silent.
7. 10 module reloads + 5 suspend/resume cycles; no card hang, no
   firmware timeout.
8. `tests/z-family-smoke.sh "<id>"`.

### Expected refusal

- Wrong codec SSID on `0028` (e.g. 11020033 or an unknown code): one
  `Z SE: codec SSID ... not supported` line, `-ENODEV`, no card, no
  controls, no PCM.
- Z/Zx (`0023/0024/0025/0027`) with `z_family=1` but no matching opt-in
  remains refused; this probe opens only `0028`.
- `z_family=0`: no Z SE bind even with override; one opt-in notice.

### Rollback

```sh
sudo modprobe -r snd-hda-codec-creative
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
sudo sh -c "echo '' > /sys/bus/pci/devices/$BDF/driver_override"
sudo sh -c "echo $BDF > /sys/bus/pci/drivers_probe"
```

The in-tree `snd_hda_intel` + `ca0132` fallback should bind. Z SE in-tree
support is `[?]` (2020 codec `0028` is not in the older quirk tables); if
no in-tree driver binds, warn and power-cycle. No persistent state; module
reload is enough. Do not delete `/lib/firmware`.

### Must stay disabled

- No `00-z-override.rules` in `/etc`; no `ae0-z*` modprobe file active.
- No `89-z-pipewire.rules` / `creative-z.conf` active for the first probe
  (05f stage 2 only after PCM map).
- No id_table entry for `0028`; no udev auto-bind.
- No Z/Zx (`0023/0024/0025/0027`) binding; no ZxR changes.
- No DBpro, optical, capture, Direct, InFX/SBX/EQ, Output Select, 600 Ω.
- No AE cap path: `z_family` does not set AE caps; board `.caps = 0`.

## 5. What remains before applying

C5–C8 are prerequisites:

- **C5:** `cards/z/z_pcm.c`; `z_pcm_init_base()` PCM 0, `struct
  z_pcm_profile` and Z default (05j).
- **C6:** family `z_seq.c`; `z_send_type_verbs` move, identify/prepare
  helpers, pin-config applier (type verbs currently in `zxr_seq.c`).
- **C7:** family `z_core.c`; Master Volume/Switch controls, minimal
  `z_master_controls_add()` without capture/InFX/output.
- **C8:** family bring-up/board ops and root ops dispatch; `z_bringup_minimal`
  / `z_identify_codec` exports.

Also required before the probe:

- C3 is applied; C4 (OutFX) is optional for PCM 0/volume, but do not call
  `zxr_apply_output`/outfx in the minimal bring-up.
- C2b cleanup of duplicate `z_state` fields (05g) can land before or with
  C5–C8; it is not behaviorally required for probe but keeps the state
  clean.
- Z SE descriptor is already present with codec `11020028`; no id_table
  change.
- `z_family` parameter and root selection must land only after C5–C8, so
  the probe cannot accidentally take the AE PCM/controls path.

## 6. Remaining leaks / risks

- `creative_is_zxr()` remains 32 uses in `cards/common` and 18 in root
  (05g §5). The probe patch must not add another; use ops/family.
- `ZXR_*` remains 11 in common PCM and 6 in root; C5/C7/C9 move them.
- Z boards still have `.caps = 0` and no ops until C8; selecting one
  earlier triggers AE fallback. The probe patch must attach `zse_ops`
  first.
- `creative_has()` true on a NULL board; assign the board before tests.
- `z_state` duplicate card fields (C2b) remain until cleaned; not an AE
  leak.
- Z SE in-tree `ca0132` fallback is `[?]`; document no-driver state on
  disable.

## 7. Sources

- Current tree `e9139c0`; C3 `e9139c0`, C2 `d095ec4`, C1b `934b06c`,
  type-verbs `9b484f9`.
- Z SE data/board: `cards/z/z_cards.c:64-65,126-133`;
  `cards/z/z.h` descriptor; `cards/z/z_family.c:1-7`.
- Root: `creative_core.c:303-306,354-362,3896-3970`; `pci_set_master`
  at `:3912-3913`; board assignment `:3952-3957`.
- Board ops: `cards/common/creative_board.h:70-137`.
- C5 plan: `05j-c5-pcm.md` §1-3; C6-C8: `05g-next-extraction.md` §3.
- AE fallback: `creative_core.c:4050-4053,4095-4110`;
  `cards/common/pcm.c:3843-3905`.
