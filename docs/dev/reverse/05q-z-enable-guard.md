# 05q — z-enable probe-ready guard

Status: implementation note, 2026-12-06. No driver source changed; no QEMU.
Basis: `sb-refactor` at current tree after the C8a z-enable work.

Dependency note: `docs/dev/reverse/02i-*.md` was requested but **does not
exist** in this tree. The design below is based on `READINESS.md`,
`05m-zse-matrix.md`, `05n-probe-test.md`, `scripts/z/z-enable` and the
current root code.

## 1. Problem

`scripts/z/z-enable` previously checked only that the installed module
advertised `z_family`. C8a added that option and the Z SE board-selection
path, but `zse_bringup()` still returns `-EOPNOTSUPP`. On a Z-only PC the
helper could therefore write a persistent override for a card the probe
cannot bring up, detaching it from the in-tree `snd_hda_intel` + `ca0132`
fallback. The option advertises intent, not readiness.

## 2. Probe-ready signal

Define a read-only module parameter:

```c
/* creative_core.c */
static uint z_probe_ready;
module_param(z_probe_ready, uint, 0444);
MODULE_PARM_DESC(z_probe_ready,
        "Bitmask of Z cards that completed a real probe (PCM0 + Master controls)");
```

Bit mapping follows `enum z_card_id`:

| Bit | Card |
| --- | --- |
| `BIT(0)` = 1 | Z |
| `BIT(1)` = 2 | Zx |
| `BIT(2)` = 4 | Z SE |
| `BIT(3)` = 8 | ZxR (not used by z-enable) |

The driver sets a bit only after the full first-probe card is registered:
bring-up succeeded, `pcm_init` created PCM0, controls were added, and
`snd_card_register()` returned 0.

### Exact driver one-line proposal

After the successful `snd_card_register()` in `creative_probe()` (and only
for `chip->board->family == CREATIVE_FAMILY_Z`):

```c
WRITE_ONCE(z_probe_ready, z_probe_ready | BIT(z_card(chip)->id));
```

The declaration above is required; this is the only state-changing line.
It is a proposal only; this workstream did not edit `creative_core.c`.

Properties:

- Default 0. A build without C8b does not expose the parameter, so the
  helper refuses.
- A build with C8b but a failed/refused probe keeps the bit clear.
- A successful S1 probe (PCM0 + Master) sets the bit; only then can the
  persistent opt-in be installed.
- `modprobe -r` resets it. After the persistent opt-in, the next boot's
  automatic probe sets it again; `--status` then shows ready.

## 3. z-enable changes

Updated `scripts/z/z-enable`:

- Reads `/sys/module/snd_hda_codec_creative/parameters/z_probe_ready`.
- `card_bit()`: z=0, zx=1, zse=2.
- `probe_ready_card()`: numeric parse and bit test; missing parameter or
  clear bit = not ready.
- `probe_ready_state()`: `not exposed`, `value N (z=… zx=… zse=…)`, or
  `invalid`.
- `do_enable()`: after the `z_family` support check and before any write:
  - real run: refuses with a message naming S1 and `z_probe_ready`;
  - dry run: prints “would refuse” and continues to the preview.
- `do_status()`: prints
  - `snd-hda-codec-creative z_probe_ready: not exposed` (current tree) or
    `value N (z=… zx=… zse=…)`;
  - `Z SE probe-ready: no (C8b/C8c pending; run the S1 manual probe first)`
    when absent/clear.
- Usage/header now says the guard requires both `z_family` and the selected
  card's `z_probe_ready` bit.

The helper still refuses on an AE-9/AE-7 present or an unrelated
`install snd_hda_intel` line; that logic is unchanged.

### Current behavior

Current tree has no `z_probe_ready` parameter (C8b not applied):

```text
$ scripts/z/z-enable --status
  snd-hda-codec-creative z_family support: yes
  snd-hda-codec-creative z_probe_ready: not exposed
    Z SE probe-ready: no (parameter absent; driver build predates C8b/C8c)

$ scripts/z/z-enable --card zse --dry-run
  dry run only: Sound Blaster Z SE has no successful probe yet;
  z_probe_ready bit is not set ...
  the real command would refuse; run the S1 manual probe first.
```

A real `--card zse` exits 1 before writing anything. This is the intended
state until C8b/C8c.

## 4. Test

New `tests/z-enable-guard.sh` (mode 755), fake-root only:

- absent `z_probe_ready` → dry-run refusal; status says `not exposed`;
- value 0 → refusal; real enable exits 1 and writes no
  `00-z-override.rules`;
- value 4 (`BIT(Z_CARD_ZSE)`) → dry-run proceeds and plans the override;
- value 1 (Z bit) → refuses Z SE;
- value 4 (Z SE bit) → refuses Z.

Result:

```text
Checks: 9 PASS, 0 FAIL
RESULT: PASS
```

`bash -n tests/z-enable-guard.sh scripts/z/z-enable` passes. The test does
not load/unload modules, touch `/etc`, run udev, or access hardware.

## 5. Workflow

1. Manual S1 probe first (05m):
   `modprobe ... z_family=1`, `driver_override` for `0028`, verify PCM0
   and Master controls.
2. Confirm `cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready`
   has bit 4 set (`value & 4`).
3. Only then `sudo scripts/z/z-enable --card zse`; it writes the persistent
   override/fallback/profile and prints the reboot instruction.
4. After reboot the automatic probe re-sets the bit; `--status` should show
   `zse=yes`.

If the card is absent or was never probed, the helper refuses; that is
deliberate. It cannot pre-provision a machine before a successful
bring-up.

## 6. Docs updated

- `docs/dev/reverse/READINESS.md`: guard status, evidence and the C8b
  requirement to set `z_probe_ready`.
- `docs/cards/ZSE.md`, `Zx.md`, `Z.md`: opt-in sections say the helper now
  requires `z_probe_ready`, and current trees without it refuse.
- `05n-probe-test.md`: guard test and fake-root result.

## 7. Sources

- `scripts/z/z-enable` (header, `driver_support`, `do_enable`,
  `do_status`).
- `creative_core.c` Z SE selection/bringup path
  (`z_family`, `zse_bringup`).
- `tests/z-enable-guard.sh`.
- `READINESS.md`, `05m-zse-matrix.md`, `05n-probe-test.md`.
- Missing dependency: `02i-*.md` absent.
