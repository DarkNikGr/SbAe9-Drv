# Cards

One module, `snd-hda-codec-creative`, binds every supported Creative CA0132
card. The driver is split by family and by card:

| Card | PCI (device / subsystem) | Status | Doc | Code |
| --- | --- | --- | --- | --- |
| Sound Blaster AE-9 | `1102:0010` / `1102:0071` | supported | [AE9.md](AE9.md) | `cards/ae/ae9/` |
| Sound Blaster AE-7 | `1102:0010` / `1102:0081` | experimental, opt-in | [AE7.md](AE7.md) | `cards/ae/ae7/` |
| Sound Blaster ZxR | `1102:0012` / `1102:0033` | experimental (regression baseline) | [ZxR.md](ZxR.md) | `cards/z/zxr/` |
| Sound Blaster Z | `1102:0012` / `0023`, `0024`, `0027` | scaffolding | [Z.md](Z.md) | `cards/z/z/` |
| Sound Blaster Zx | `1102:0012` / `0025` | scaffolding | [Zx.md](Zx.md) | `cards/z/z/` + planned `cards/z/zx/` |
| Sound Blaster Z SE | `1102:0012` / `0028` | scaffolding | [ZSE.md](ZSE.md) | `cards/z/z/` + `cards/z/zse/` (probe skeleton) |

## Source layout

- `creative_core.c`, `creative_board_id.c` (root): module entry, probe/remove,
  PCI identity and card selection.
- `cards/common/`: the generic engine shared by every card (CORB/RIRB, PCM,
  DSP, start-up senders, headers).
- `cards/ae/`: code shared by the AE-9 and AE-7 (FX, CrystalVoice, mic amps,
  tail data, health, volume).
- `cards/ae/ae9/`, `cards/ae/ae7/`: card-only code.
- `cards/z/`: the Z family. `z_family.c` sets the include order, `z_cards.c`
  holds the descriptors, and `z_core.c`, `z_seq.c`, `z_fx.c`, `z_pcm.c` and
  `z_dsp.c` are the shared Z implementation. `cards/z/zxr/` is the ZxR,
  `cards/z/z/` the shared Z/Zx/Z SE quirks, and `cards/z/zse/zse.c` the Z SE
  probe skeleton. `cards/z/zx/` is still a planned card dir for the Zx ACM.
- After R2/R3 the ZxR-only tables and profiles live in
  `cards/z/zxr/zxr_data.c`; the generic InFX/OutFX code lives in
  `cards/z/z_fx.c`, and the firmware/DSP policy in `cards/z/z_dsp.c`. The
  old per-card `zxr_*` implementation files are gone.

The build is a unity build: family and card `.c` files are included by the
generic object they extend, so static helpers stay static. Every file under
`cards/` is part of the module source tree.

## Which doc to read

- Feature and control reference: [../USING.md](../USING.md)
- Module options: [../OPTIONS.md](../OPTIONS.md)
- Install and firmware: [../INSTALL-FROM-SOURCE.md](../INSTALL-FROM-SOURCE.md)
- Problems: [../TROUBLESHOOTING.md](../TROUBLESHOOTING.md)
