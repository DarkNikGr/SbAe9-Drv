# Sound Blaster AE-7

PCI `1102:0010`, subsystem `1102:0081`. **Experimental and opt-in**: the
driver recognises the card, but it is left to the in-tree driver until you
turn it on.

Back to the [card index](README.md) · [README](../../README.md) ·
[detailed AE-7 notes](../AE7.md)

## Enable it

```sh
sudo ae9-ae7-enable      # then reboot
```

or load the module with `ae7=1`. The module is the same as the AE-9's:
`snd-hda-codec-creative`.

**Careful:** the kernel's own driver has hung PCs at boot on AE-7 cards with
an ASMedia bridge (most cards from 2022 on). The detailed notes explain how
to check your bridge and how to boot a PC that hangs. Turning AE-7 support
off leaves such a card with no driver instead of handing it back.

## Hardware

- CA0132 DSP with the same `ctefx.bin` firmware as the AE-9.
- ESS ES9018K2M DAC (the AE-5's ES9016K2M has the same register map).
- A different Audio Control Module and output path from the AE-9, so it has
  its own start-up, output select, volume and routing code.

## Features

- Playback on the headphones and the Front jack, DSP mode at 44.1-96 kHz and
  Direct Mode straight to the DAC at 44.1, 48, 88.2, 96, 192 and 384 kHz.
- 5.1 and Speaker Config, with the speaker setup (Bass Redirect, per-speaker
  level and distance).
- Optical out at 44.1-96 kHz.
- SBX, the EQ, Scout Mode, headphone virtualization and CrystalVoice.
- The mic (44.1/48/96 kHz), What U Hear, jack detection, and a DAC that
  unmutes only after the volume reads back.
- Clean reloads, reboots and suspend.

Not yet: Line-In mode, mic monitor, the LED and DSD64.

## Code

- `cards/ae/ae7/`: `ae7_core.c`, `ae7_fx.c`, `ae7_pcm.c`, `ae7_run.c`,
  `ae7_seq.c`, `ae7.h`, `ae7_state.h`.
- `cards/ae/`: the shared AE-family code.
- `cards/common/`: the generic engine.
