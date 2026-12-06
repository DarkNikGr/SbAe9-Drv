# 16 — ZxR DBpro capture rates (O8)

Agent D / wave 8. Code, docs and tests only; no module load, mixer write or
hardware stream was performed in this tree. Addresses the O8 item in
`15-final-parity.md`; the live rate sweep is still a hardware check.

Confidence tags follow the `15` convention:

* **[E]** directly observed in a file, binary or hardware read;
* **[D]** derived from a shown decode or an identical converter path;
* **[?]** still needs a live trace.

## 1. Result

PCM 3 (DBpro optical in) and PCM 6 (DBpro rear RCA in) now advertise
**44.1 / 48 / 88.2 / 96 kHz**, stereo, 24 valid bits in `S32_LE`. 48 kHz
remains the Windows endpoint default. 192 kHz is supported by the RCA ADC
but is not advertised: the DBpro optical link is specified to 96 kHz and
there is no end-to-end 192 kHz capture evidence.

The codec-2 capture path has **no DSP clock or resampler step**. The HDA
input stream is opened at the ALSA rate and the ADC is told the same rate
in `prepare()`; this is a converter feature, not a DSP feature.

## 2. Evidence

### 2.1 ZxR DBpro ADC capability

The read-only debugfs `cmd` file exposes `AC_PAR_PCM` (parameter `0x0a`).
On the ZxR DBpro, this hardware read was captured (local wave note
`zxr-dbg-notes.md`, also documented in `docs/ZXR.md`):

```
echo 'params 2 0x08 0x0a' | sudo tee $D/cmd   # ADC 0x08 supported rates
sudo cat $D/cmd
# ret=0 response=0x000a05e4
```

`0x000a05e4` decodes with the HDA `AC_PAR_PCM` bit table as:

| Bits | Rate | Present |
| --- | --- | --- |
| 2 | 16 kHz | yes |
| 5 | 44.1 kHz | yes |
| 6 | 48 kHz | yes |
| 7 | 88.2 kHz | yes |
| 8 | 96 kHz | yes |
| 9 | 176.4 kHz | no |
| 10 | 192 kHz | yes |

The upper 16 bits `0x000a` are 16/24-bit. This is the DBpro **RCA** ADC
`0x08`; the measured converter is therefore not limited to 48 kHz. **[E]**

For the optical ADC `0x09` the same read was not saved in this tree. The
AE-9 uses the same codec-2 CA0132 ADC pair and its Windows boot read gives
`ADC 0x09 = 0x000a05f0` (32/44.1/48/88.2/96/192 kHz, 16/24-bit) and
`ADC 0x08 = 0x000a05e4` (the value above). The ZxR DBpro uses the same
`0x08`/`0x09` node roles and the upstream `QUIRK_ZXR_DBPRO` mapping
(`creative_ae9_pcm.c`, `zxr_xcaps`). **[D]** for optical; the new test
prints the read commands so the value can be confirmed on the board.

### 2.2 Windows side

`ctHda.inf` binds the DBpro codec (`SUBSYS_1102003F`) to **MSHDAudio**,
not to Creative's `SoundCore3D` driver:

```
%Creative.SoundBlasterZxRDB.SoundCore3DDesc% = MSHDAudio,
    HDAUDIO\FUNC_01&VEN_1102&DEV_0011&SUBSYS_1102003F
```

(`cd/Audio/program files/Creative/Sound Blaster Z-Series/Program/Driver/ctHda.inf`
lines 59/65/95). The MSHDAudio COM interfaces are registered at lines
121–185; the input endpoints use `EPConfig.AddReg` (lines 959–962), whose
`PKEY_AudioEngine_OEMFormat` is 48 kHz, 2 ch, 32-bit container / 24 valid
bits. That is a **default**, not a capability limit: the inbox Microsoft
HDAudio bus driver builds KS dataranges from the codec's `AC_PAR_PCM`.
So Windows exposes the converter's rate list, and 48 kHz is only the
initial endpoint format. **[E]** for the INF default and binding; **[D]**
for the MSHDAudio datarange derivation.

The DBpro optical link is specified to 96 kHz (`docs/ZXR.md`, "DSD and
headphone profiles": "the DBpro optical link tops out at 96 kHz"). That is
why 192 kHz is not advertised even though the RCA ADC lists it. **[E]**
for the specification statement.

### 2.3 DSP input path

DBpro capture bypasses the ZxR main DSP and its playback clocking. In
`creative_ae9_xcap_prepare()`:

* `ae9_xcap_zxr_setup()` only confirms/wakes the DBpro, selects the input
  pin and un-mutes the converter input amp;
* `creative_zxr_line_in_prepare()` only applies the RCA pin mute control;
* the stream rate goes into `SDnFMT` and into the converter's
  `SET_STREAM_FORMAT` (`creative_ae9_stream_format(...)`), with the data
  taken directly by the HDA input descriptor.

There is no sample-rate converter and no ZxR DSP stream to reconfigure, so
no missing DSP clock step blocks 44.1/88.2/96 kHz. **[E]** in the code.

## 3. Change

`creative_ae9_pcm.c`, `zxr_xcaps[2]`:

```c
.rates = SNDRV_PCM_RATE_44100 | SNDRV_PCM_RATE_48000 |
         SNDRV_PCM_RATE_88200 | SNDRV_PCM_RATE_96000,
.rate_min = 44100, .rate_max = 96000,
```

for both PCM 3 (`nid 0x09`, optical) and PCM 6 (`nid 0x08`, RCA). The
descriptor comment records the `0x000a05e4` / `0x000a05f0` evidence and
the 96 kHz link limit.

`tests/zxr-v8-dbpro-rates.sh` checks the advertised set with
`arecord --dump-hw-params`, then does one guarded `arecord` per rate. It
SKIPs on a busy PCM, an absent DBpro, or a silent input (no source), and
writes no mixer or module state.

## 4. Validation still needed

The rate *capability* is evidenced above. End-to-end lock and pitch need
the board:

```sh
# optical: drive PCM 4 at the same rate, record PCM 3
arecord -D hw:ZxR,3 -f S32_LE -c 2 -r 96000 -d 2 /tmp/opt96.raw
aplay   -D hw:ZxR,4 -f S32_LE -c 2 -r 96000 /tmp/tone96.raw

# RCA: line-level source into the DBpro RCA jacks
arecord -D hw:ZxR,6 -f S32_LE -c 2 -r 96000 -d 2 /tmp/rca96.raw
```

Check `arecord --dump-hw-params` shows `RATE: [44100 96000]` with the four
discrete rates, `/proc/asound/ZxR/pcm3c/sub0/hw_params` follows the
requested rate, and a 1 kHz tone keeps its pitch and L/R identity at each
rate. If a rate does not lock, the next step is to capture the converter's
`AC_PAR_PCM` and `SDnFMT` at that rate before changing the mask again;
do not add 192 kHz to the optical path without a 192 kHz TOSLINK source.
