# Z-family config

Config for the Sound Blaster Z family (Z `0023/0024/0027`, Zx `0025`,
Z SE `0028`) on `snd-hda-codec-creative`. The ZxR (`0033`) uses
`/config/z/zxr/`.

| File | Install to | Active? |
| --- | --- | --- |
| `89-z-pipewire.rules` | `/etc/udev/rules.d/` | yes, but it matches only while `DRIVERS=="snd-hda-codec-creative"` |
| `creative-z.conf` | `/usr/share/alsa-card-profile/mixer/profile-sets/` | yes (consumed only when the udev rule sets it) |
| `creative-z-output.conf` | `/usr/share/alsa-card-profile/mixer/paths/` | yes |
| `00-z-override.rules` | `/usr/share/creative-ae9/z/` | **no** — opt-in until the driver binds the card |

The driver still refuses Z/Zx/Z SE cards (`z_family` support is being
built). Do not copy `00-z-override.rules` to `/etc/udev/rules.d/` before
that lands: the in-tree `snd_hda_intel` + `ca0132` fallback should keep
handling the card until then.

When Z support is enabled:

```sh
sudo install -m644 00-z-override.rules /etc/udev/rules.d/
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=pci --action=add
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=sound --action=change
# then restart PipeWire/WirePlumber so ACP reads creative-z.conf
```

PCM map assumed by the profile set: 0 analog, 2 What U Hear,
3 optical in, 4 optical out (5 passthrough, conditional).
What U Hear stays 2-channel until 6-channel capture is proven on a Z card. Confirm it on the first Z hardware probe before promoting
the card.
