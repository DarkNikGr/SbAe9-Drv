# Sound Blaster ZxR

PCI `1102:0012`, subsystem `1102:0033`. Supported by the generic
`snd-hda-codec-creative` module. The DBpro daughterboard is optional; the
driver registers its extra capture PCMs only when it is present at probe.

Back to the [card index](README.md) · [README](../../README.md) ·
[detailed ZxR notes](../ZXR.md)

## Hardware

- CA0132 DSP with Creative's `ctefx.bin` firmware.
- On-card stereo DAC and the DBpro daughterboard: optical in/out, RCA line
  in, and the 5.1 RCA outputs.
- ACM-style headphone and microphone jacks on the card.

## Features

- Stereo and 5.1 playback, with `Output Select` (Speakers / Headphones /
  Direct Stereo) and `Speaker Config`.
- Front RCA, ACM headphones and ACM microphone on PCM device 0; Direct
  Stereo on device 1; What U Hear on device 2; DBpro optical in on device 3;
  DBpro optical out on device 4; DBpro RCA line in on device 6.
- 44.1-192 kHz playback, 44.1-192 kHz capture (per endpoint; see the detailed
  table in [../ZXR.md](../ZXR.md)).
- `Headphone Jack`, `Speaker Distance ...`, `Speaker Config`, the ZxR input
  effects and the DBpro optical/RCA paths.
- Optional DDL/DTS bridge for encoded 5.1 over optical.

## Code

- `cards/z/zxr/`: `zxr_core.c`, `zxr_pcm.c`, `zxr_seq.c`, `zxr_data.c`,
  `zxr.h` (including `struct zxr_state`). The R3 data move (`6fb1b2b`)
  put the ZxR pincfg/optical/seq_hw, PCM/InFX/OutFX profiles, EQ/scout/
  speaker tables and the Rear RCA control in `zxr_data.c`.
- `cards/z/z_family.c` and `cards/z/z/z.c`: the Z-family include order and
  the shared Z/Zx/Z SE quirks.
- `cards/common/`: the generic engine.

## Docs

- [Detailed ZxR notes](../ZXR.md)
- [Using the driver](../USING.md)
- [Troubleshooting](../TROUBLESHOOTING.md)
