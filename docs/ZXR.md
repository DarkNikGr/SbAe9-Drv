# Experimental Sound Blaster ZxR ACM

The main card and ACM headphone and microphone jacks use the stereo
duplex PCM `hw:CARD=ZxR,DEV=0`. ALSA exposes the rates reported by
each converter in the ZxR Windows traces.

| Endpoint | Sample rates (kHz) | PCM format |
| --- | --- | --- |
| Headphones | 44.1, 48, 88.2, 96, 192 | `S16_LE` or 24 valid bits in `S32_LE` |
| Microphone | 16, 44.1, 48, 88.2, 96 | `S16_LE` or 24 valid bits in `S32_LE` |
| What U Hear (device 2) | 48 | 24 valid bits in `S32_LE` |

Playback and capture negotiate independently. For 24-bit audio the
sample occupies the high 24 bits of a 32-bit word. PipeWire can resample
applications to its graph rate. During playback or capture, read
`/proc/asound/ZxR/pcm0p/sub0/hw_params` or
`/proc/asound/ZxR/pcm0c/sub0/hw_params` to see the actual ALSA stream
format. The converter rates describe the host interface. The DSP keeps
its own processing rates, including 16 kHz for the mic voice processor.
The new combinations still need end-to-end testing on the card.

The headphone relay starts in low gain. The hardware Master Playback Volume
starts at -36 dB on a fresh probe and can reach 0 dB. Start with the ACM
knob low when testing because the desktop can restore a saved volume. The
microphone uses analog bias. On a fresh probe, both channels start with
+10 dB pin boost, following the ZxR Windows trace. The ADC and DSP
capture level start at +9 dB, matching the saved native Linux mixer level.
DBPro identity is reported when it responds. The exposed endpoints are
the ACM and the main codec's What U Hear loopback.

`ACM 600 Ohm Gain` switches the headphone relay to high gain for
high-impedance headphones. Set both Master channels to -36 dB or lower
before enabling the switch. The driver briefly disables the headphone
pin during a change and starts again in low gain after resume. If a
change fails and the output stays silent, select Off again to retry the
pin. ALSA can replay a saved mixer switch setting before WirePlumber
restores the output level. Save the switch off for low-impedance
headphones.

### Headphone SBX and equalizer

Select the ZxR in alsamixer and press F5. `SBX` enables the selected
Surround, Dialog Plus, Smart Volume, Crystalizer and Bass effects on the
stereo headphone stream. Each has a switch and a level. Smart Volume has
Normal, Loud and Night modes. Each step on `FX Bass Crossover (10 Hz)`
adds 10 Hz (1 to 100 on the control, 10 to 1000 Hz). Playback Smart
Volume and Mic Smart Volume are separate.

`EQ` independently enables the pre-gain and ten bands from 31 Hz to
16 kHz, adjustable from -12 to +12 dB in 0.1 dB steps. `EQ Preset`
offers the ten curves from the native Linux Z-series driver. It shows
`Custom` when the bands differ from every preset. SBX and EQ start off
and EQ starts flat. Set Master low before comparing effects that increase
levels. Settings edited while an effect is off take effect when it is
enabled. The driver restores the saved effects before releasing the DSP
output mute on resume. If restoration fails, it tries to bypass all
six effects and logs the error. The controls show the saved settings.
Writing a setting again retries after a transport error. DSP effect
writes are sent without an individual acknowledgment.

The controls address the stereo headphone DSP path. Multichannel
virtualization, Sound Blaster Command headphone profiles and the
audible response of each effect at each host rate remain unverified.

### Microphone

`Mic Gain Capture Volume` adjusts both input pin channels together in
10 dB steps up to +30 dB. `Capture Volume` adjusts the ADC and DSP together in 1 dB
steps from -90 to +9 dB. `Capture Switch` mutes both ADC channels.
The driver reapplies these settings after resume. PipeWire may use
`Capture Volume` for its input slider.

If the codec's audio function group reaches D0 while a microphone widget
remains asleep, the driver starts the headphones and registers the PCMs.
It retries the microphone setup at capture preparation. If the mic is
still unavailable, the headphone-only PipeWire profile remains available.

Select the ZxR in alsamixer and open the capture controls (F4), or show
all controls with F5. `Enable InFX` selects the voice processor. Each
optional effect starts off, so the master alone gives an InFX baseline.

| Control | Setting |
| --- | --- |
| Noise Reduction | Switch and level from 0 to 100, default 10 |
| Acoustic Echo Cancellation | Switch, experimental on the ZxR |
| Mic Smart Volume | Switch and level from 0 to 100, default 74 |
| Voice Focus | Switch and width from 20 to 180 degrees, default 20 |
| Voice Morphing | Independent switch and voice preset, default Neutral |

Voice Morphing can select the voice route with `Enable InFX` off. Its
18 presets are selected through `Voice Morphing Preset` and use the
driver's existing Sound Blaster Command data. The
Neutral coefficients match the ZxR Windows capture. Voice Focus selects
the two-channel voice route observed on the ZxR, with the same host PCM
format. The
[ZxR Sound Blaster Command recording screen](https://support.creative.com/kb/ShowArticle.aspx?sid=200404)
shows these five effect groups.

Settings chosen while capture is idle take effect at the next capture
prepare. A prepared capture applies changes immediately. Route changes
detach and reattach the ADC, including a Focus switch. Noise Reduction
and its level can be compared live with the route left in place. Suspend
preserves the settings and the next capture prepare applies them again.
The mixer shows the requested settings. A saved switch can still show
on if the DSP could not apply the setting during capture prepare.
After a failed route change, repeat the setting or reopen capture. A new
capture cannot start with an unconfirmed route.

For a Noise Reduction comparison, keep `Enable InFX` on and the other
effects off. Compare Noise Reduction off and on at a fixed mic boost and
capture volume. Check echo cancellation separately. The native CA0132
driver hides it on PCI MMIO cards and the ZxR setting needs hardware
validation.

For an optional live mic return to the headphones on PipeWire, run
`wpctl status -n` to find the ZxR microphone source and headphone
sink. Substitute their node names in the command below. These example
names use a ZxR at PCI address `06:00.0`. Start with the headphone knob
low. Stop the return with Ctrl-C.

```sh
pw-loopback -C alsa_input.pci-0000_06_00.0.stereo-fallback \
            -P alsa_output.pci-0000_06_00.0.stereo-fallback \
            --capture-props='node.dont-fallback=true' \
            --playback-props='node.dont-fallback=true'
```

PipeWire carries the microphone signal to the selected output for as
long as the command runs. Use the microphone source here, since feeding
What U Hear into the same output creates a feedback loop.

## What U Hear

What U Hear is the main codec's stereo playback mix exposed as a separate
ALSA capture device, `hw:CARD=ZxR,DEV=2`. The first implementation uses
48 kHz and 24 significant bits in an `S32_LE` container. The PCM has its
own input descriptor, DMA buffer and converter. The ACM playback and
microphone endpoints remain on device 0. The loopback's position in the
playback processing chain and its signal level need hardware validation.

For desktop exposure, stage `config/creative-zxr.conf` in
`/usr/share/alsa-card-profile/mixer/profile-sets/` and
`config/89-zxr-pipewire.rules` in `/etc/udev/rules.d/` before booting the
ZxR kit. The rule matches the standalone driver only. The **Analog
Stereo Duplex + What U Hear** profile exposes the mic and the loopback
as separate sources, and the mic-only duplex profile is available as a
fallback. The boot addon and the desktop files are separate artifacts.

For WirePlumber 0.5, install `config/50-ae9-safe-volume.conf` in
`/etc/wireplumber/wireplumber.conf.d/` when setting up the ZxR from source.
It starts new output routes at -36 dB. WirePlumber 0.4 uses
`config/51-ae9-safe-volume.lua` in `/etc/wireplumber/main.lua.d/` for the
same default on all new output routes. WirePlumber can still restore a
previously saved volume.

Build the module for the kernel you intend to boot. The addon below is for
an initramfs-tools image with uncompressed stock audio modules and
`snd_hda_intel` built as a module. It reads the base image and prepends an
early probe in its init-top order, ahead of udev. It packages the already
installed Linux `ctefx.bin` and the matching module dependencies locally.

```sh
kernel=$(uname -r)
scripts/zxr-initramfs-addon.sh "$kernel" "/boot/initrd.img-$kernel" \
    ./snd-hda-codec-creative-ae9.ko /lib/firmware/ctefx.bin \
    /tmp/zxr-acm.cpio
```

For a one-shot boot, add `zxr_acm=0000:06:00.0` to the kernel command
line, using the ZxR's actual PCI address, and load the addon after the
unchanged base initrd with the bootloader. Keep the normal boot entry
available. The address opts in only the selected ZxR. An AE-9 and an enabled AE-7
can bind independently. The early addon snapshots the installed Creative
module options and available AE firmware. Rebuild it after changing them. The PCI IDs are shared with other Creative boards, so the
probe also requires the main codec subsystem ID `0x11020033` before
programming board-specific registers. The early probe clears its
override after attempting the bind. On failure it releases the slot
for normal modalias probing.

Verify the driver at the chosen PCI address with `lspci -nnk`, then
check the boot log for the ZxR codec, DSP ready marker and PCM
registration. PipeWire should expose a playback and capture endpoint.
At low volume, verify left and right independently on the ACM, verify
the microphone level with speech, and check simultaneous playback and
capture. Boot the ordinary entry again to return to the native driver.
