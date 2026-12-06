# Z / Zx / Z SE family

The Z family shares the `cards/z/` folder with the ZxR:

- `cards/z/z_family.c`: the Z-family include order.
- `cards/z/z/z.c`: the shared Z/Zx/Z SE quirks.
- `cards/z/zxr/`: the ZxR implementation.

The generic `snd-hda-codec-creative` module is the only module; Z-family
cards use the same CORB/RIRB, PCM, DSP and start-up engine from
`cards/common/`.

**Status: scaffolding.** The ZxR is the verified Z-family card in this tree.
The Z / Zx / Z SE entries exist so the family layout is explicit; a card is
not claimed as supported until it has its own bring-up, controls and tests.
If you have one of these cards, reports are welcome.

Back to the [card index](README.md) · [README](../../README.md)
