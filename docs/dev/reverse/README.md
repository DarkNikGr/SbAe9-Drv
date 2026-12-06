# Z-family reverse engineering (Z / Zx / ZxR / Z SE)

Five parallel workstreams to prepare a native driver for the rest of the
Z series, starting from the existing generic `snd-hda-codec-creative` tree
and Creative's latest Windows driver + Sound Blaster Command.

| # | Output | Scope |
|---|--------|-------|
| 1 | [01-windows-packages.md](01-windows-packages.md) | Windows driver/package inventory, versions, INF IDs, extracted files |
| 2 | [02-command.md](02-command.md) | Sound Blaster Command: products, controls, presets, per-card differences |
| 3 | [03-hda-verbs.md](03-hda-verbs.md) | HDA/CA0132 verb sequences for Z/Zx/ZxR/Z SE, gaps vs our driver |
| 4 | [04-hardware.md](04-hardware.md) | PCI IDs, codecs, DACs, jacks, GPIO, LEDs, optical/DDL per card |
| 5 | [05-z-family-plan.md](05-z-family-plan.md) | Implementation plan: files, board ops, caps, milestones, tests |

## Family grouping rule

Anything shared with the ZxR belongs to the **Z family**, not to a card and
not to `common`, exactly as the AE-9/AE-7 work was grouped:

- `cards/z/` (family): `z_core.c`, `z_pcm.c`, `z_seq.c`, `z_fx.c`, `z.h`,
  `z_family.c` — shared by ZxR, Z, Zx and Z SE.
- `cards/z/zxr/`, `cards/z/z/`, `cards/z/zx/`, `cards/z/zse/`: card-only
  code and data.
- `cards/common/`: only what another family (AE) uses too.

The plan must say, for every Z feature, whether it is family code, card
code, or already generic.

Rules for the workstreams:

- Read-only on driver sources; each stream writes only its own file.
- No QEMU/VM runs (the host cards stay bound to the Linux driver).
- Every claim names the path/command that produced it.
- Unknowns are listed as unknowns, not guessed.
- The target tree is `/home/darknik/work/zxr-final` on branch `sb-refactor`.
