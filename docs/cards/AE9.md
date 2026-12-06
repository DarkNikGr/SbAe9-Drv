# Sound Blaster AE-9

PCI `1102:0010`, subsystem `1102:0071`. Supported by the generic
`snd-hda-codec-creative` module; no module option is needed.

Back to the [card index](README.md) · [README](../../README.md)

## Hardware

- CA0132 "Sound Core3D" DSP with Creative's `ctefx.bin` firmware.
- Front DAC: ESS ES9038Q2M. Rear DAC: ESS SABRE9006A (channels for the Rear
  and C/Sub jacks).
- Detachable ACM (Audio Control Module, the head unit): display, volume knob,
  mute, speakers/headphones switch, knob light, SBX button, 48 V phantom
  power, headphone and mic plug detection. It talks to the card over the
  BAR2 UART.
- PCIe bridge: Tundra Tsi381 or ASMedia; both are supported.

## Features

- Playback on the card's RCA outputs and the head unit's headphone jacks:
  44.1 to 384 kHz, 24- or 32-bit, with the knob and the desktop slider in
  sync.
- Native DSD64 (on by default): `.dsf`/`.dff` straight to the ES9038's DSD
  decoder.
- 5.1 on the RCA, Rear and C/Sub jacks.
- SBX (Surround, Dialog Plus, Smart Volume, Crystalizer, Bass), the EQ with
  Windows' presets, Scout Mode, speaker setup and Sound Blaster Command's
  headphone profiles.
- Recording: the head unit's XLR/TRS and 3.5 mm mic (48/96 kHz) with Voice
  Clarity, Voice Morphing and mic monitoring; the head unit's rear RCA input;
  optical in; What U Hear.
- Optical (S/PDIF) out up to 24-bit/192 kHz, including Dolby Digital / DTS
  passthrough to a receiver.
- Suspend/resume, reboot and reload.

## AE-9-only controls

- `DAC Filter` (the ES9038Q2M's seven filters).
- `Line Out Virtualization` (headphone mode on the card's RCA out).
- `Head Unit Output`, `Head Unit Display`, `Head Unit Phantom Power`, the
  plug-status controls and `Head Unit Auto Switch`.
- `Mic Gain` (+30 dB step), `Mic Monitor`, `Mic Monitor Used Since Power-up`.

## Code

- `cards/ae/ae9/`: `ae9_core.c` (board, head unit, health, DAC filter),
  `ae9_bringup.c`, `ae9_post.c`, `ae9_out.c`, `ae9_tail.c`, `ae9_i2c.c`
  (the ACM UART), `ae9.h`.
- `cards/ae/`: the code shared with the AE-7 (FX, CrystalVoice, mic amps,
  tail data, health, volume).
- `cards/common/`: the generic engine.

## Docs

- [Using the driver](../USING.md)
- [Module options](../OPTIONS.md)
- [Troubleshooting](../TROUBLESHOOTING.md)
- [Source install](../INSTALL-FROM-SOURCE.md)
