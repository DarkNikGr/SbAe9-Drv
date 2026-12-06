# Z / Zx / Z SE family

The Z family shares the `cards/z/` folder with the ZxR:

- `cards/z/z_family.c`: the Z-family include order.
- `cards/z/z_cards.c`: the Z/Zx/Z SE/ZxR descriptor table.
- `cards/z/z_core.c`, `z_seq.c`, `z_fx.c`, `z_pcm.c`, `z_dsp.c`: the shared
  implementation (R2/R3 split; InFX and OutFX are both in `z_fx.c`).
- `cards/z/z/z.c` and `cards/z/z/z_route.c`: the shared Z/Zx/Z SE quirks and
  route helpers.
- `cards/z/zxr/`: the ZxR implementation; its card-only tables and profiles
  are in `zxr_data.c`.
- `cards/z/zse/zse.c`: the Z SE probe skeleton.

There is no `cards/z/zxr/zxr_outfx.c`, `zxr_infx.c` or `zxr_dsp.c`: the
family code is in `z_core.c`/`z_seq.c`/`z_fx.c`/`z_pcm.c`, and the ZxR
tables and profiles are in `zxr_data.c` (the R2/R3 layout).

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

**Status: scaffolding.** The ZxR is the only implemented Z-family card and
the regression baseline for the family. The last independently recorded full
acceptance predates R2/R3, so rerun it at HEAD before treating the refactored
tree as verified. The Z / Zx / Z SE entries exist so the family layout is
explicit; a card is not claimed as supported until it has its own bring-up,
controls and tests. The current probe accepts ZxR and, with `z_family=1`,
Z SE; Z and Zx are still refused.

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

The ZxR column is the regression baseline; the R2/R3 refactors have not had
an independent full-acceptance rerun here. The Z/Zx/Z SE columns are targets,
not code in this tree.

C6b2 moved the shared capture/mic/WUH and route helpers into
`cards/z/z_seq.c`, but the Z/Zx/Z SE descriptor rows still have
`.seq_hw == NULL`. C6c/C8b add the Z SE profile first; Z and Zx need their
own pin/stream data before their probes. These rows therefore remain
descriptors only; the ZxR is the only `seq_hw` row today. In the R2/R3
tree the family code is in `z_core.c`, `z_seq.c`, `z_fx.c` and `z_pcm.c`,
and the ZxR tables/profiles are in `zxr/zxr_data.c`;
`zxr_outfx.c`/`zxr_infx.c` no longer exist.

The reverse-engineering workstreams that feed this table are in
[docs/dev/reverse/](../dev/reverse/README.md); the family layer will live in
`cards/z/` and each card keeps only its own code under `cards/z/<card>/`.

A quick check for any Z-family card:

```sh
tests/z-family-smoke.sh
```

## Opt-in hand-over (after Z support lands)

The Z/Zx/Z SE files in `config/z/z/` are staged. C8a added the
`z_family` option, but the probe accepts only ZxR and Z SE; Z/Zx are still
refused. `z-enable` also requires `z_probe_ready`; this build exposes it,
but no Z/Zx probe has set a bit yet, so real enable refuses. **Do not enable
Z or Zx** until the probe opens their IDs and sets that bit; keep the
in-tree `snd_hda_intel` + `ca0132` fallback. `scripts/dkms-install.sh`
installs the helper as `ae9-z-enable` in `/usr/local/bin`; the source path
below works from a checkout.

Use `--status` read-only; `--card z --dry-run` only previews the hand-over.

```sh
scripts/z/z-enable --status
scripts/z/z-enable --card z --dry-run   # reports refusal

# enable only after the probe accepts 0023/0024/0027 and sets z_probe_ready
# sudo scripts/z/z-enable --card z
```

`--card z` writes only the Z subsystems (`0x0023`, `0x0024`, `0x0027`).
`--card zx` writes `0x0025`; `--card zse` writes `0x0028`. Do not copy the
family-wide `config/z/z/00-z-override.rules` by hand: it covers all five IDs.

### What enable writes

| File | Contents |
| --- | --- |
| `/etc/udev/rules.d/00-z-override.rules` | generated `driver_override` rule for the selected subsystem(s) only |
| `/etc/modprobe.d/ae0-z-override.conf` | generated `options snd-hda-codec-creative z_family=1` and `install snd_hda_intel` fallback for the same IDs; includes `0x0033` only when `ae0-zxr-override.conf` is active |
| `/etc/udev/rules.d/89-z-pipewire.rules` | shared copy; guarded by `DRIVERS=="snd-hda-codec-creative"` |
| `/usr/share/alsa-card-profile/mixer/profile-sets/creative-z.conf` | shared ACP profile set |
| `/usr/share/alsa-card-profile/mixer/paths/creative-z-output.conf` | shared output path (Master only) |

A manifest at `/var/lib/creative-ae9/z-enable.files` records what the helper
installed. The shared 89 rule and profile set are left in place by
`--disable` when `dkms-install.sh` or a package already installed them; they
are inert without the override.

Safety rules:

- Enable refuses if `modinfo -F parm snd-hda-codec-creative` has no
  `z_family` line, if the selected card's `z_probe_ready` bit is clear, or
  if another unrelated `install snd_hda_intel` line would win. A packaged
  AE-9/AE-7 fallback is ignored while that card is
  absent; if an AE-9 or AE-7 is in the PC, one Creative card per PC is the
  supported setup, so it refuses. A ZxR fallback is compatible: the
  generated line also marks `0x0033`.
- The new rule applies at the next boot; the helper does not hand over the
  running card.
- For Z SE (`0x0028`) the stock fallback is less certain: it is a 2020 ID,
  so an older in-tree `ca0132` may not bind it after rollback.

### Test after reboot

```sh
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /002[34578]/ {print $1; exit}')
cat /sys/bus/pci/devices/$BDF/driver_override
readlink /sys/bus/pci/devices/$BDF/driver
udevadm info --query=property --path=/sys/class/sound/cardN |
  grep ACP_PROFILE_SET
pactl list cards short
pactl list cards | grep -E 'Name:|Active Profile:|analog-stereo|analog-surround-51'
tests/z-family-config.sh
tests/z-family-controls.sh
tests/z-family-smoke.sh
```

### Rollback

```sh
sudo scripts/z/z-enable --disable
sudo reboot
```

`--disable` removes the generated override and fallback, and the shared
files only when this helper installed them. It does not unbind the running
card or blacklist `snd_hda_intel`; the next boot returns the card to the
stock path. Use `--card z` with `--disable` only to guard against removing a
different card's active opt-in.

The hardware map, profile set and remaining unknowns are in
[02c](../dev/reverse/02c-z-alsa-map.md) and
[05f](../dev/reverse/05f-z-config-plan.md).

Back to the [card index](README.md) · [README](../../README.md)
