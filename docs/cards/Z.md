# Z / Zx / Z SE family

The Z family shares the `cards/z/` folder with the ZxR:

- `cards/z/z_family.c`: the Z-family include order.
- `cards/z/z/z.c`: the shared Z/Zx/Z SE quirks.
- `cards/z/zxr/`: the ZxR implementation.

The generic `snd-hda-codec-creative` module is the only module; Z-family
cards use the same CORB/RIRB, PCM, DSP and start-up engine from
`cards/common/`.

## PCI / codec IDs (from the 6.0.102.0075 INF)

| Card | PCI (device / subsystem) | Codec SSID | Creative `CodecType` |
| --- | --- | --- | --- |
| Z | `1102:0012` / `0023`, `0024`, `0027` | `11020023`, `11020024`, `11020027` | `Zx` |
| Zx | `1102:0012` / `0025` | `11020025` | `Zx` |
| Z SE | `1102:0012` / `0028` | `11020028` | `Zx` |
| ZxR | `1102:0012` / `0033` | `11020033` | `ZxR` |
| ZxR DBpro | `1102:0012` / `003F` | `1102003F` | none (MS `hdaudio`) |

`0023/0024/0025/0027/0028` are grouped as `CodecType "Zx"` by Creative's
driver; only `0033` is `"ZxR"`. Z SE is new in the 2020 INF (absent from the
2014 CD). The driver-side classification is in `creative_board_id.c`.

**Status: scaffolding.** The ZxR is the verified Z-family card in this tree.
The Z / Zx / Z SE entries exist so the family layout is explicit; a card is
not claimed as supported until it has its own bring-up, controls and tests.
If you have one of these cards, reports are welcome.

## Implementation status

| Area | ZxR | Z | Zx | Z SE |
| --- | --- | --- | --- | --- |
| PCI probe / bring-up | supported | pending | pending | pending |
| PCM playback | supported | pending | pending | pending |
| Mixer / output select | supported | pending | pending | pending |
| Capture (mic, What U Hear, DBpro) | supported | pending | pending | pending |
| Effects / EQ / Scout | supported | pending | pending | pending |
| Optical / DDL | supported | pending | pending | pending |
| Suspend / reload tests | supported | pending | pending | pending |

The reverse-engineering workstreams that feed this table are in
[docs/dev/reverse/](../dev/reverse/README.md); the family layer will live in
`cards/z/` and each card keeps only its own code under `cards/z/<card>/`.

A quick check for any Z-family card:

```sh
tests/z-family-smoke.sh
```

Back to the [card index](README.md) · [README](../../README.md)
