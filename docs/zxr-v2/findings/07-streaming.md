# 07 — Streaming, formats, clocks (Windows parity)

Agent 7 / wave 1. Read-only analysis of the Windows package
(`/home/darknik/work/zxr-v2-win/`) compared with the Linux driver on
`zxr-v2`. No hardware was touched, no mixer state changed.

Sources used (all paths relative to the Windows package):

| Evidence | Path |
| --- | --- |
| Endpoint/format/AddReg defaults, codec config | `cd/Audio/program files/Creative/Sound Blaster Z-Series/Program/Driver/ctHda.inf` |
| Installer plumbing only (no streaming data) | `.../Program/Driver/ctHda.ini` |
| Kernel format gate, dataranges, rate masks | `.../Program/Driver/AMD64/ctHda.sys` (6.0.102.0032, 1 065 728 B) |
| ASIO | `.../Program/Driver/{AMD64/CtHdAs64.DLL,I386/CtHdAsio.DLL}` |
| Control-panel behaviour | `.../Sound Blaster Z-Series Control Panel/SBZ.exe` (managed, CLR) + `en-US/SBZ.resources.dll` (localised BAML) |
| DDL pack | `cd/Audio/extras/Audio/DDL/`, `extract/cabs/DDL/` |
| DTS pack | `cd/Audio/extras/Audio/DTSCon/`, `extract/cabs/DTSCon/` |

Method notes:

* The INF blob after `PKEY_AudioEngine_OEMFormat` / `DeviceFormat` is a
  WAVEFORMATEXTENSIBLE; decoding from the `FE FF` (`WAVE_FORMAT_EXTENSIBLE`)
  tag gives rate, channels, container bits, valid bits and channel mask.
  Every decoded average-bytes/sec value matches `rate*channels*4`, so the
  decode is self-consistent.
* `ctHda.sys` was scanned with capstone; no decompilation is quoted.
* SBZ.exe is a .NET assembly. Behaviour below comes from a small IL
  disassembler written for this wave (tokens resolved to method/field/string
  names). The user-visible English text comes from the satellite BAML
  (`en-US/SBZ.resources.dll`), not from a decompiler.
* Confidence: **[obs]** directly observed in a file; **[inf]** inferred
  from observed code/strings; **[?]** uncertain, stated as such.

---

## 1. Summary

1. Windows exposes **four playback topologies** on the ZxR: Speaker,
   Speaker/Headphone (LineOut), **DirectOut**, and DigitalOut/DigitalOut2
   (S/PDIF). Defaults from the INF: speaker/line-out endpoints are
   **48 kHz, 2 ch, 32-bit container / 24 valid bits**; the Speaker topology
   is **48 kHz, 6 ch (5.1)**; **DirectOut is 192 kHz, 2 ch**; all endpoints
   advertise event-driven mode. **[obs]** (INF 959-977)
2. The kernel format gate accepts 2/4/6 channels, 16/20/24/32 valid bits,
   and 8 k/11.025 k/16 k/22.05 k/32 k/44.1 k/48 k/88.2 k/96 k/176.4 k/
   192 k/384 k, gated by per-widget capability masks. **24 valid bits are
   only accepted in a 32-bit container.** DSP/mixer/selector nodes are
   clamped (≤ 96 kHz, or 44.1/48 only for one vendor type); the output
   converters/pins keep the DAC's 192 kHz mask. **[obs]** (`ctHda.sys`
   RVA 0xE3A8–0xE52B; masks at object +0x26c..+0x26e)
3. The static pin datarange template in `ctHda.sys` is **2 ch, 8..24 bits,
   4..96 kHz** (88-byte KSDATARANGE_AUDIO, 45 identical copies). The driver
   patches channels/rates from codec capabilities at runtime. **[obs]**
   (`.rdata` RVA 0xEB310 etc.)
4. **Direct Mode is a DSP ("Malcolm") parameter, not a separate KS
   pin/format path.** The panel writes param **214** for "Direct Mode" and
   **215** for "Stereo Direct Mode"; the "Stereo Direct" speaker config is
   mask **0x08003003** and is the 192 kHz stereo configuration. **[obs]**
   (IL: `ckboxDirectMode_Click`, `ckboxStereoDirectMode_Click`,
   `GetSpeakerConfigStr`)
5. **DDL and DTS Connect are software encoders, not hardware/firmware.**
   They are separate, licence-service-gated packs; `ctHda.sys`, the INF
   and the control panel contain no Dolby/DTS encoder code (only UI names
   and logos). The encoder COM DLLs (`CTDDLEnc.dll`, `CTDTSIEn.dll`) run
   on the CPU and feed the S/PDIF endpoint from a 6-channel What U Hear
   capture. **[obs]**
6. ASIO is installed with the driver and exposes **6 analog output
   channels + 2 S/PDIF output** channels (`Front L/R`, `Center/Sub`,
   `Rear L/R`, `Spdif Out L/R`) and line/mic/S/PDIF inputs. Its preference
   arrays in the image are **latency 2..100 ms, bit depth 16/24, sample
   rate 44.1/48/96 kHz**; no 176.4/192 kHz literal exists in the DLL.
   **[obs]** (`.data` 0x26A80, string list in `CtHdAs64.DLL`)
7. Linux is already close on the important path: 44.1/48/88.2/96/192 stereo,
   6 ch up to 96 kHz, 24-in-32, Windows 5.1 channel order, Direct Stereo,
   AC-3/DTS passthrough. The main gaps are **fixed 4 KiB/12 KiB periods
   (no low-latency buffer sizes)**, **no 176.4 kHz**, **no 32/22.05/16 kHz
   playback**, **no live DDL/DTS encode**, **no 6-channel What U Hear**,
   and speaker-config-follow semantics that differ from Windows. The
   wave-1 Direct-exit `-EBUSY` difference is fixed in the v4 driver (see
   §3.5).

---

## 2. Windows endpoints and advertised formats

### 2.1 Interfaces registered by the INF

`SoundCore3D.NTAMD64.Interfaces` (INF 360-455) registers, for the ZxR codec
`11020033`:

* Speaker (Wave/Topo) — "Sound Blaster Speakers"
* LineOut / LineOutEx (Wave/Topo) — "Sound Blaster Speaker/Headphone"
* **DirectOut** (Wave/Topo) — "Sound Blaster Speakers"
* DigitalOut, DigitalOut2 (Wave/Topo) — "Sound Blaster SPDIF-Out",
  "Sound Blaster Digital-Out"
* Mic1, FPMic1, Mic2, LineIn1, LineIn2, DigitalIn, **WUHIn** ("What U
  Hear"), Aux

The **DBpro** is not driven by this INF: `SUBSYS_1102003F` is assigned to
`MSHDAudio` (INF 65/95). The ZxR main codec's own S/PDIF pins are disabled
(`PinConfig\11020033,Config_0C = 0x414510f0` "SpdifOut1 - Disabled",
`Config_0E = 0x41c520f0` "SpdifIn - Disabled", INF 743/747). Therefore the
DBpro's optical/RCA streaming on Windows is the inbox Microsoft HDAudio
driver, not ctHda.

### 2.2 Default endpoint formats (decoded INF blobs)

| Topology / INF section | Format | Rate | Ch | Container / valid | Mask | Source |
| --- | --- | --- | --- | --- | --- | --- |
| Speaker, LineOut (`EPConfig`, 959-962) | `PKEY_AudioEngine_OEMFormat` | 48000 | 2 | 32 / 24 | 0x3 FL FR | [obs] |
| Speaker (`EP_SPKConfig`, 969-973) | `DeviceFormat` | 48000 | 6 | 32 / 24 | 0x3F FL FR FC LFE BL BR | [obs] |
| DirectOut (`EPConfigEx`, 964-967) | `PKEY_AudioEngine_OEMFormat` | **192000** | 2 | 32 / 24 | 0x3 | [obs] |
| DirectOut (`EP_SPKConfigEx`, 975-977) | `DeviceFormat` | **192000** | 2 | 32 / 24 | 0x3 | [obs] |
| Mic/LineIn/WUH/DigitalIn (`EPConfig`) | OEMFormat | 48000 | 2 | 32 / 24 | 0x3 | [obs] |

Evidence excerpt (INF 971):

```
HKR,"EP\0",%PKEY_AudioEngine_DeviceFormat%,0x0001,41,00,18,74,28,00,00,00,
FE,FF,06,00,80,BB,00,00,00,94,11,00,18,00,20,00,16,00,18,00,3F,00,00,00,...
```

`FE FF` = WAVE_FORMAT_EXTENSIBLE, `06 00` = 6 channels, `80 BB 00 00` =
48000, `94 11 00` = 1 152 000 B/s, `18` = block align 24, `20` = 32-bit
container, `16` = cbSize 22, `18` = 24 valid bits, `3F 00 00 00` = 5.1
mask. The DirectOut blob (INF 967) has `00 EE 02 00` = 192000 and mask 3.

These are **defaults**, not the full range: the kernel gate (2.3) lets
each endpoint expose the rates/channels its converter supports, so
DirectOut is a full stereo endpoint whose default is 192 kHz and the
Speaker endpoint is a stereo/5.1 endpoint whose default is 48 kHz.

Also observed:

* `PKEY_AudioEndpoint_Supports_EventDriven_Mode = 1` on both `EPConfig`
  and `EPConfigEx` (INF 961/966).
* `PKEY_AudioEngine_PhysicalSpeaker`: 0x3F (5.1) for Speaker, 0x3 for
  DirectOut; `FullRangeSpeaker`: 0x8 / 0x3 (INF 972/977).

### 2.3 Kernel format gate (`ctHda.sys`)

Function at RVA **0xE3A8** validates a WAVEFORMATEXTENSIBLE against a
stream/widget object:

```
movzx r10d, word [rdx+2]        ; nChannels
mov eax,  dword [rdx+4]         ; nSamplesPerSec
...
cmp eax, 0xBB80  (48000)  -> test bit 6 of [rcx+0x26C] (or 0x26D for >96k)
cmp eax, 0x1F40  (8000)   -> bit 0
cmp eax, 0x2B11  (11025)  -> bit 1
cmp eax, 0x3E80  (16000)  -> bit 2
cmp eax, 0x5622  (22050)  -> bit 3
cmp eax, 0x7D00  (32000)  -> bit 4
cmp eax, 0xAC44  (44100)  -> bit 5
cmp eax, 0x15888 (88200)  -> bit 7 of 0x26C
cmp eax, 0x17700 (96000)  -> bit 0 of 0x26D
cmp eax, 0x2B110 (176400) -> bit 1 of 0x26D
cmp eax, 0x2EE00 (192000) -> bit 2 of 0x26D
cmp eax, 0x5DC00 (384000) -> bit 3 of 0x26D
```

Bit depth is checked against `[rcx+0x26E]` (16/20/24/32); channels 2 pass,
4 requires max-channels ≥ 4, 6 requires max-channels ≥ 6. Finally:

```
cmp edx, 0x18        ; valid bits == 24
jne ok
cmp r9d, 0x20        ; wBitsPerSample == 32
jne reject
```

So **24-in-24 is rejected; only 24-in-32 is accepted** — exactly the
`S32_LE` + `SNDRV_PCM_SUBFMTBIT_MSBITS_24` model Linux uses.

The capability masks at `[obj+0x26C..0x26E]` are filled from the HDA
widget at RVA 0xCA01 (`call [rax+0x80]`, `r8 = obj+0x26C`) and then
adjusted (RVA 0xCA14-0xCA4B):

```
and byte [rdi+0x26E], 0xEE
cmp eax, 0x0B  -> vendor widget: zero masks, then
                  or [0x26E],0x0A (16/24-bit), or [0x26C],0x60 (44.1/48k)
cmp eax, {0x0A,2,3} -> and byte [rdi+0x26D], 0xF1   ; clear 176.4/192/384
mov dword [rdi+0x20], 2                             ; max channels default
```

`eax` is the HDA widget type (`[obj+0x18]`). The trim applies to widget
types 0x0A, 2 and 3 (clear 176.4/192/384) and to type 0x0B (replace the
rate mask with 44.1/48 only); any other type keeps the codec's full mask.
Types 2/3 are the standard mixer/selector nodes; 0x0A/0x0B are Creative
DSP/vendor nodes. **Consequence:** anything routed through a DSP/mixer
node is capped at 96 kHz (or 44.1/48 for 0x0B), while the output
converters/pins keep the DAC's 192 kHz mask. This is the hardware reason
Windows can offer 192 kHz stereo but only ≤ 96 kHz for 5.1.

The static datarange template (`.rdata` RVA 0xEB310):

```
KSDATAFORMAT: size 88, flags 2, major=KSDATAFORMAT_TYPE_AUDIO
subformat=KSDATAFORMAT_SUBTYPE_PCM, specifier=KSDATAFORMAT_SPECIFIER_WAVEFORMATEX
KSDATARANGE_AUDIO: max channels 2, bits 8..24, rate 4000..96000
```

There are 45 identical copies; this is a template that the miniport clones
and patches per pin. It is therefore **not** the final union; the final
per-pin list comes from the codec masks above. **[inf]**

`MultichannelBasicRatesOnly` (INF 893/896/900/904/908) is read into the
codec object and stored as a boolean (`setne` at RVA 0x1573-0x158C), so the
INF values 1 and 2 behave identically. The name and the ZxR override (=2)
imply **multichannel is limited to the "basic" rates**. Whether "basic"
means {44.1, 48} only or {44.1, 48, 88.2, 96} is **not yet proven**; the
code path that consumes this flag was not fully identified. Treat the
following as **[?]**: Windows 5.1 is probably 44.1/48 kHz only, while
Linux allows 6 ch up to 96 kHz (a superset).

### 2.4 What Windows advertises vs what Linux exposes

Legend: ✅ same, ⚠️ Windows wider, ➕ Linux wider, ❌ missing.

| Path | Windows (observed/inferred) | Linux (`creative_zxr_pcm.c`) | Verdict |
| --- | --- | --- | --- |
| Speaker/LineOut stereo | 48 k default, kernel 8 k–192 k, 16/20/24/32 valid bits (24-in-32) | 44.1/48/88.2/96/192, S16 or 24-in-32 | ❌ no 176.4 k; no 32/22.05/16/8 k |
| Speaker 5.1 | 48 k default, 6 ch, ≤96 k by DSP; possibly 44.1/48 only (`MultichannelBasicRatesOnly`) | 44.1/48/88.2/96, 6 ch | ➕ Linux wider (if Windows is basic-only) |
| DirectOut | 192 k default, 2 ch, mask 0x3, separate endpoint | PCM 0 with `Output Select=Direct Stereo`, and raw PCM 1; 44.1/48/88.2/96/192 | ⚠️ endpoint model differs; rates similar |
| Direct "Stereo Direct" config | mask 0x08003003, 192 kHz stereo | same conversion path | ✅/⚠️ semantics differ |
| S/PDIF out (DBpro) | MS HDAudio, DBpro codec ≤96 k; SPDIF-Out Direct = 24-bit/96 k bit-perfect | PCM 4 44.1–96 (S16/S32-24); PCM 5 passthrough S16 | ✅ rates; ❌ no "SPDIF-Out Direct" control |
| S/PDIF in (DBpro) | MS HDAudio; SPDIF-In Direct = 24-bit/96 k | PCM 3 48 k only, S32-24 | ⚠️ Windows direct up to 96 k |
| Mic | 48 k default; ADC capability 16 k–96 k | 16/44.1/48/88.2/96 | ✅ |
| What U Hear | 48 k default, **6 ch when an encoder starts** | 48 k, 2 ch, S32 only | ❌ no 6 ch; no 16/24-bit |
| Format packing | 24 valid bits only in 32-bit container | `S16_LE` or `S32_LE` + MSBITS_24 | ✅ |
| DSD | none anywhere | none (docs/ZXR.md "not supported") | ✅ (not a feature) |
| Event-driven | `PKEY_...Supports_EventDriven_Mode=1` | no equivalent | ➖ |

Notes:

* Linux `zxr_pcm_hardware` (pcm.c 44-61) starts at 44.1/48/88.2/96; only
  the playback path adds 192 k (pcm.c 176-178), only the mic path adds
  16 k (207-209), and only the WUH path narrows to 48 k (211-216).
* Linux 6 ch is `44.1/48/88.2/96` via the two rate/channel rules
  (pcm.c 125-153) and the 12 KiB period (pcm.c 24).
* Linux has no 176.4 case anywhere: `zxr_direct_route()` accepts only
  44100/48000/88200/96000/192000 (`creative_zxr_seq.c` 1430-1459).
* The INF's 192 k DirectOut and `ExternalDAC_192KSR_SelPin` (INF 825)
  correspond to the Linux `zxr_direct_clock()` 96/192 kHz GPIO-less clock
  switch (`creative_zxr_seq.c` 1352-1375).
* 176.4 kHz: the kernel gate has an explicit 176400 case and the ZxR DACs
  are 192 k parts, so Windows very likely advertises 176.4 kHz for stereo.
  Not observed in INF/DBpro data, so mark **[?]** for endpoint exposure.
* 32 valid bits: the Windows gate also accepts 32 valid bits in a 32-bit
  container (`[0x26E]` bit 4). Linux pins `msbits = 24` for every S32
  stream (pcm.c 228), so a 32-valid-bit request is rounded to 24. Practice
  is unaffected (the DACs are 24-bit); note it only for completeness.
* 8 channels: there is no 8-channel ZxR endpoint. The shared Z-series
  speaker-config list has 7.1 masks, but the ZxR is a 6-channel analog
  card (front, rear, C/Sub; the docs list 2.0/2.1/4.0/4.1/5.1). Linux
  exposes 2/6 only. No 8-ch gap. **[?]** for virtual 7.1 on headphones.
* AC-3/DTS **passthrough** (not DDL re-encode) is an app/WASAPI-exclusive
  bitstream to the DBpro S/PDIF endpoint under the inbox HDAudio driver on
  Windows. Linux PCM 5 is the equivalent and was loop-verified
  (`docs/ZXR.md`). Parity; the only difference is presentation (Windows
  has no Creative passthrough switch either, because it is app-driven).

---

## 3. Windows Direct Mode semantics

### 3.1 Two different "Direct" things

The control panel has **two checkboxes labelled "Direct Mode"** plus two
S/PDIF direct checkboxes:

| UI control | Malcolm param | Grid | Meaning |
| --- | --- | --- | --- |
| `ckboxDirectMode` | **214** | `gridSpkDirectMode` | Direct Mode for the current/processed speaker config |
| `ckboxStereoDirectMode` | **215** | `gridSpkStereoDirectMode` | Direct Mode for the Stereo Direct (192 kHz) config |
| `ckboxSPDIFInPassThrough` | **216** | `gridSPDIFInPassThrough` | "SPDIF-In Direct" |
| `ckboxSPDIFOutPassThrough` | **217** | `gridSPDIFOutPassThrough` | "SPDIF-Out Direct" |

Evidence: IL of the four `*_Click` handlers (`SetParamInt(214/215/216/217,
IsChecked)`), `InitializeDirectMode` (`ValidateControl(214)`),
`InitializeStereoDirectMode` (`ValidateControl(215)`).

User-visible text (en-US BAML):

> Direct Mode gives you audio in its purest form, directly from the source.
>
> SPDIF-In Direct allows bit-to-bit input stream of up to 24-bit 96kHz
> signals without processing. When turned on, other audio input sources
> will be disabled.
>
> SPDIF-Out Direct allows bit-to-bit streaming of up to 24-bit 96kHz PCM
> data signals without processing.

Speaker-config list text includes **"Stereo Direct"**. `GetSpeakerConfigStr`
maps mask **0x08003003** to `resStrStereoDirect192kHz`, confirming that the
192 kHz path is a *speaker configuration*, not a separate KS device for the
speaker endpoint. (DirectOut is still a separate KS endpoint; see 2.1.)

### 3.2 Which endpoint / PCM

* The **DirectOut** topology is a real KS render endpoint ("Sound Blaster
  Speakers", `DirectOutWave`/`DirectOutTopo`) with 192 kHz stereo default
  and a redirect control (`CTPKEY_SOUNDCORECTL_REDIRECT=1`, INF 1015-1018).
  It is the endpoint the panel calls out for games/DDL that must play
  "directly" to the device.
* The **Speaker** endpoint can additionally be switched into the
  "Stereo Direct" configuration (mask 0x08003003), which makes that same
  speaker endpoint a 192 kHz stereo PCM path.
* Direct Mode does **not** create a new format range: it is a DSP routing
  flag (params 214/215). The KS format is still the endpoint's format; the
  DSP is told to pass the source through instead of processing it.

Linux analogue: `Output Select` = `Direct Stereo` on PCM 0 plus the raw
PCM 1 (`ZXR_DIRECT_PCM`, pcm.c 10) which only starts when `zxr_output ==
ZXR_DIRECT` (pcm.c 621-623). `zxr_direct_clock()` and `zxr_direct_route()`
reprogram the RCA source converter (`creative_zxr_seq.c` 1352-1489).

### 3.3 Rate switching

* Entering Direct at 192 kHz reprograms the external DAC's 192 k clock
  select (`ExternalDAC_192KSR_SelPin`, INF 825; CodecConfig
  `SPDIFDAC_Stereo192K=1`, INF 849) and the RCA source converter.
* `EPConfigEx` fixes the DirectOut default at 192 kHz, so the Windows
  audio engine is normally already at 192 k when the user plays to that
  endpoint. Changing the shared-mode rate restarts the audio engine.
* The Linux driver does the same clock switch without the old GPIO reset
  pulse (`zxr_direct_clock`, seq.c 1352-1375) and only supports the
  96↔192 high/low pair; 44.1/48/88.2 use `ZXR_SR_*` and pair counts in
  `zxr_direct_route` (seq.c 1430-1459).

### 3.4 Interaction with Speaker Config (stereo vs 5.1)

* Speaker Config is Malcolm param **204**; the driver enumerates choices
  through param **207** (`GetSpkConfigList`), and the panel renders each
  `st_EnumSpeakerConfigData.speakerMask` through `GetSpeakerConfigStr`.
* Known masks decoded from `GetSpeakerConfigStr`: 0x3 = Stereo,
  0x33 = Quadraphonic, 0x3F = 5.1, 0xFF/0x107/0x60F/0x63F =
  7.1 variants (Z-series only), 0x40000000 = built-in speakers,
  0x80000000 = headphones, **0x08003003 = Stereo Direct (192 kHz)**.
* The driver also sets `SpeakerConfigAttrib=0x4B` for all Z-series
  (INF 897…), a supported-configuration bitmask. 0x4B = bits 0,1,3,6;
  exact bit meanings are **[?]** (not decoded).
* Selecting 5.1 and selecting Stereo Direct are mutually exclusive
  choices in the same combo box; the Direct Mode checkbox(es) then act on
  the chosen layout. A 6-channel stream on a "Stereo Direct" layout is not
  possible: the layout itself is stereo.

Linux difference: `Speaker Config` follows the running stream after a
1.5 s debounce (`pcm.c` 722-730; `creative_ae9_fx.c` 1543-1588). Windows
does not do this; the user's speaker config is explicit. Windows also
re-sends the audio-engine format when the config changes (see 3.5).

### 3.5 Leaving Direct with an open stream

The panel saves the previous audio-engine format before switching and
restores it afterwards:

* `SaveAudioEngineDeviceFormatOfOutputEndpoint` reads the current
  `PKEY_AudioEngine_DeviceFormat` (via `CSCTGet...`) and stores rate, bits
  and channel mask under the user registry key (`SetRestoreSpeakerFormat`,
  string family `LastSpeakerConfig`, `LastSpeakerSamplesPerSec`,
  `LastSpeakerBitsPerSample`, `RestoreSpeakerConfig`).
* `SetWindowsAudioEngineDeviceFormatOfAudioOutputEndpoint` forces
  **48000/24** (fallback **48000/16**) if the current format is not
  already 48000/24 — i.e. the DSP/encoder path runs at 48 k/24.
* `ResetAudioEngineDeviceFormatOfOutputEndpoint` restores the saved
  rate/bits/mask when the special mode ends.
* If the device is in use, the set-format call fails; the panel has the
  string "The task requires exclusive use of your audio device. Please
  stop playback and try again." and "The audio format is not supported."

So on Windows, leaving Direct/encoder mode with an open stream either
renegotiates the endpoint format (audio engine restart) or fails with an
exclusive-use error; the previous format is restored from registry.

Linux difference: the v2/wave-1 driver refused to leave `Direct Stereo`
while a **> 96 kHz** stream was open, returning `-EBUSY`
(`creative_zxr_core.c` 928-948). The v4 driver matches Windows instead:
leaving Direct stops the stream (XRUN), unbinds the Direct DAC/route and
completes the output switch; a stream above 96 kHz is stopped before the
192→96 kHz clock change, so the app reopens at 96 kHz and plays on the new
output. At ≤ 96 kHz the driver already stopped the stream, unbound and
switched. There is no saved-format restore because ALSA apps own the
format; the XRUN is the renegotiation point.

---

## 4. DDL (Dolby Digital Live) and DTS Connect

### 4.1 What ships

| Pack | Version | Installer | Encoder DLL | Licensing/service DLL | Option DLL |
| --- | --- | --- | --- | --- | --- |
| Dolby Digital Live Pack | 3.03 (2012-08-13) | `extras/Audio/DDL/setup.exe` (InstallShield) | `CTDDLEnc.dll` v3.1.5.0 | `CTDDLSvc.dll` — "Creative Dolby Digital Live Pack Licensing Service" | `CTOPT399.dll` |
| DTS Connect Pack | 1.04 (2012-08-13) | `extras/Audio/DTSCon/setup.exe` | `CTDTSIEn.dll` v3.2.0.0 | `CTDTSSvc.dll` — "Creative DTS Connect Pack Licensing Service" | `CTOPT352.dll` |

Observed strings:

* `CTDDLEnc.dll`: "DDL Encoder plugin", "ac3_enc: crc1 codes cannot be
  computed - bit rate is too low", PDB path
  `D:\MyProject\CTDDLEncode (20120813 v3.1.5.0 Released)`.
* `CTDTSIEn.dll`: "DTSI Encoder plugin", `CCTDTSIEnc`, PDB path
  `D:\MyProject\CTDTSIEncode (20120813 v3.2.0.0 Released)`.
* Both are COM in-proc servers (`DllGetClassObject`, `DllRegisterServer`)
  and import `DeviceIoControl`, `SetupDi*`, `Reg*`, `CoCreateInstance` —
  user-mode, not kernel.
* `CTDDLSvc.dll` / `CTDTSSvc.dll` are 32-bit licensing services; the panel
  has "The license is invalid" and "The {0} module could not be found or
  its license is not available."
* The DTS pack's `DTSPack.ini` requires `WINVISTA` or later; the DDL
  pack's `DDLPack.ini` requires `WINXP` or later.

### 4.2 Encoder path and channel mapping

`SBZ.exe` IL (`StartEncoder`, `StopEncoder`, `SetSpkConfigForEncoder`):

1. `SaveAudioEngineDeviceFormatOfInputEndpoint(WhatUHearEndpointID, 6, 0)`
   — save the What U Hear format **as 6 channels**.
2. `SetSpkConfigForEncoder(..., 1)` — switch the speaker config to 5.1.
3. `SetAudioEngineDeviceFormatOfInputEndpointForEncoding(WhatUHearEndpointID,
   6, 0)` — force What U Hear to 6 channels for the encoder.
4. `StartGlobalMonitorAudioInputEndpoint(WhatUHearEndpointID,
   SpdifOutEndpointID, encoderName, 2)` — monitor What U Hear to the
   S/PDIF endpoint (2-channel encoded stream).
5. Encoder-specific params: 702 (DTS Interactive enable), 703 (DTS
   Neo:PC enable). DTS Connect includes Neo:PC (stereo→5.1 upmix) and
   DTS Interactive (5.1→DTS bitstream).

So the channel mapping is the standard 5.1 order **FL FR FC LFE RL RR**
(the same order as the INF 0x3F mask and the Linux `zxr_chmaps`), captured
from What U Hear and encoded to AC-3 or DTS, then emitted as an IEC 61937
stream on S/PDIF.

Encoder availability is discovered at runtime:
`CheckEncoderSupported` calls `CSCTGetAvailableAudioEncodersByEndpoint`
and compares the returned GUIDs against `CTAUDENCODING_DolbyDigitalLive`
and `CTAUDENCODING_DTSInteractive`. So the pack/licence service decides
whether the checkbox appears.

### 4.3 Hardware/firmware support

**None.** Evidence:

* `ctHda.sys` contains no "Dolby", "DTS", "DDL", "AC3" strings (ASCII or
  UTF-16); the only audio-format handling is the PCM/WAVEFORMATEX gate in
  section 2.3.
* The INF has no DDL/DTS keys; the packs install outside the driver.
* The encoder DLLs are COM user-mode components and the licensing
  services are Win32 services.
* The panel warns "Dolby Digital Live cannot be supported in your system.
  The minimum requirement is an Intel Pentium 4, AMD Athlon 64 or
  equivalent processor" — a CPU requirement, confirming software encode.
* The DSP parameter list (`CtHdaC64.DLL`) has no encoder node; its
  processing parameters are sample rate, speaker config, EQ, voice, EAX
  and THX effects.

### 4.4 What Linux would need

* Kernel work: **none** for passthrough (PCM 5 already emits non-audio
  IEC 61937, verified in `docs/ZXR.md`). For *live* encode, the kernel
  would also not be the right place.
* User space: an AC-3 (`ac3`/`ac3_fixed`) or DTS (`dca`) encoder fed from
  a 6-channel monitor of the playback mix, written to the optical PCM
  in IEC 61937 frames. PipeWire/PulseAudio modules or a small daemon can
  do this; a JACK/ALSA loopback + ffmpeg is the simplest proof.
* Linux gap for parity: **What U Hear is stereo-only** (pcm.c 211-216),
  while Windows reconfigures it to 6 ch for encoding. To reproduce the
  Windows feature the capture path must accept 6 ch at 48 kHz (or the
  encoder must tap the 5.1 monitor directly).
* Licensing is a Windows-pack artefact and has no Linux equivalent; a
  free encoder (libavcodec) is the natural substitute. No Dolby/DTS
  certification should be implied.

---

## 5. Buffers, periods, latency, ASIO

### 5.1 Windows ASIO

`CtHdAs64.DLL` / `CtHdAsio.DLL` implement an ASIO COM class
(`{B2D4D5A1-1B17-4AB6-8A6D-667095C480B2}`, "Creative SBZ Series ASIO"),
registered by the INF (`RegisterDlls`, 1170-1185). It talks to KS pins
directly (`KsCreatePin`, `KSPROPERTY_RTAUDIO_BUFFER_WITH_NOTIFICATION`,
"Failed to retrieve audio stream hardware latency").

Observed channel names:

```
Front L/R      Center/Sub      Rear L/R
Line In L/R    Mic L/R         Spdif In L/R    Spdif Out L/R
```

So 6 analog outputs (5.1) + 2 S/PDIF outputs; 2 line + 2 mic + 2 S/PDIF
inputs. Windows ASIO therefore maps to the **processed 5.1 path**, not
the raw DirectOut 192 k stereo endpoint (no separate 192 k ASIO pair).

Preference data in `.data` 0x26A80:

```
02 04 05 06 08 0A 14 28 32 3C 50 64   ; appears to be latency choices
                                      ; 2,4,5,6,8,10,20,40,50,60,80,100 (ms)
10 18 44 AC 00 00 80 BB 00 00 00 77 01 00   ; bit depth 16/24, rates 44100/48000/96000
```

Registry value names under `HKCU\Software\Creative Tech\CtHdAsio\`:
`Latency`, `BitDepth`, `SampleRate`. The ASIO control panel is
`IDD_ASIOCP_MALCOLM` with "Latency :" and "Preferences".

**Conclusion:** ASIO preferences apparently expose 2–100 ms latency,
16/24-bit, and 44.1/48/96 kHz. **Both** the 32-bit and 64-bit ASIO DLLs
contain only the literals 32000/44100/48000/96000 — **no 176400 or
192000**. If ASIO can do 192 k it would have to come from a KS property
query, which is unlikely given the static list. Treat "ASIO is capped at
96 kHz" as **[?]** but well supported by the data. This is a real Windows
limitation, not a Linux gap (Linux raw PCM can do 192 k, but has no ASIO).

### 5.2 Linux PCM constraints

From `creative_zxr_pcm.c`:

* `ZXR_PERIOD_BYTES = SZ_4K`, `ZXR_PERIOD_BYTES_6CH = 12 KiB`
  (pcm.c 23-24).
* `period_bytes_min == period_bytes_max` (pcm.c 57-58); 6 ch raises the
  max to 12 KiB (182) and adds a 4 KiB step (200-202). Periods 2..32
  (`CREATIVE_PCM_BDL_MAX`, `creative_ae9_pcm.c` 40; capture 2..8,
  `CREATIVE_CAP_BDL_MAX` 2662).
* `buffer_bytes_max = 32 * 4 KiB = 128 KiB` (pcm.c 56).
* `prepare()` additionally requires `period % frame == 0`,
  `period % 4 KiB == 0`, `bytes == period * periods`
  (pcm.c 639-644).

Consequences (period = 4 KiB, N periods):

| Rate | S16 stereo | S32 (24-in-32) stereo | 6 ch S16 / S32 |
| --- | --- | --- | --- |
| 44.1 k | 1024 fr = 23.2 ms | 512 fr = 11.6 ms | 1024 / 512 fr = 23.2 / 11.6 ms |
| 48 k | 1024 fr = 21.3 ms | 512 fr = 10.7 ms | 1024 / 512 fr = 21.3 / 10.7 ms |
| 96 k | 1024 fr = 10.7 ms | 512 fr = 5.3 ms | 1024 / 512 fr = 10.7 / 5.3 ms |
| 192 k | 1024 fr = 5.3 ms | 512 fr = 2.7 ms | n/a |

Minimum ALSA latency is **2 periods**: e.g. S32 stereo at 48 k =
21.3 ms; S16 at 48 k = 42.7 ms. This is much larger than the Windows ASIO
2–10 ms choices. The cause is the fixed 4 KiB period, not the BDL
boundary: the BDL code already splits one period into 4 KiB entries
(pcm.c 659-684), so smaller periods are mechanically possible but not
advertised.

Also absent from `zxr_pcm_hardware`: `SNDRV_PCM_INFO_SYNC_APPLPTR`,
`SNDRV_PCM_INFO_NO_PERIOD_WAKEUP`, batch, or any event-driven mode. Only
`MMAP | MMAP_VALID | INTERLEAVED` (pcm.c 45-46).

### 5.3 Practical effect

PipeWire/WirePlumber must pick a quantum that satisfies the fixed period:
at 48 k, S32 stereo, the smallest is 512 frames (10.7 ms); S16 forces
1024 frames (21.3 ms). DAWs/JACK cannot get 64/128/256-frame buffers.
Windows ASIO can. This is the largest user-visible streaming gap.

---

## 6. Multi-client, endpoints and exclusive mode

### 6.1 Windows

* **Shared mode** is the default for Speaker/LineOut/DigitalOut: the
  Windows audio engine mixes apps and resamples to the endpoint format
  (48 k default). The control panel itself changes this format
  (`SetWindowsAudioEngineDeviceFormat...`), which restarts the engine.
* **Exclusive** use is normal for ASIO (KS pin) and is *required* by DDL/
  DTS: the panel says the DirectOut device "will be used exclusively for
  Dolby Digital Live playback… no other software can play directly to the
  audio device."
* **What U Hear** is a capture endpoint that can be open while playback
  runs; it is also the encoder source (reconfigured to 6 ch).
* **DBpro** optical/RCA endpoints are inbox MS HDAudio, shared-mode with
  the standard Microsoft SRC; the ZxR main codec's S/PDIF pins are
  disabled (INF 743/747), so all S/PDIF I/O is on the DBpro codec.
* **Exclusive-mode errors:** "The task requires exclusive use of your
  audio device", "The audio format is not supported", "The {0} device is
  currently being used by another application."

### 6.2 Linux

* Each ZxR PCM has **one playback substream**: `zxr_pcm_open` returns
  `-EBUSY` if `chip->playback_substream` is set (pcm.c 252-259). The two
  playback PCMs (0 and 1) also share one hardware stream/BDL (pcm.c 254).
  So native ALSA is single-client per PCM; PipeWire provides mixing.
* PCM 4 and PCM 5 share one DMA descriptor and converter; opening both is
  `-EBUSY` (pcm.c 235-245).
* What U Hear is a separate capture PCM (device 2) and can run alongside
  playback; PCM 3/6 are DBpro capture, also independent.
* There are standard **IEC958 Playback Default / Con Mask** controls on the
  optical PCM (iface PCM, device 4; `creative_ae9_pcm.c` 2533-2605). They
  set the AES0 non-audio bit for AC-3/DTS passthrough; PCM 5 also forces
  non-audio automatically (`creative_zxr_pcm.c` 696). What Linux lacks is
  not IEC958 but the Windows routing switches: no **SPDIF-Out Direct**
  (bit-perfect bypass), no **"Play stereo mix to digital output"**
  (param 902), and no S/PDIF source select. **Gap.**

### 6.3 Sample-rate conversion

* Windows shared mode always resamples to the endpoint mix format; the
  audio engine can change the device format (48 k default, 192 k for
  DirectOut) and restarts streams.
* Linux does **not** resample in the driver. Apps must open the native
  rate or PipeWire resamples. The converter rate follows the stream
  (`creative_ae9_stream_format(...)`, pcm.c 596-598). This is the normal
  ALSA model and matches Windows *exclusive* mode, not shared mode.

---

## 7. Linux gaps and behaviour differences (with code references)

| # | Gap / difference | Windows evidence | Linux code | Impact |
| --- | --- | --- | --- | --- |
| G1 | Fixed 4 KiB (stereo) / 12 KiB (6 ch) period; no small buffers | ASIO 2–100 ms latency choices; min/preferred buffer from KS | `creative_zxr_pcm.c` 23-24, 57-58, 182, 200-202, 639-644 | High (DAW/game latency) |
| G2 | No 176.4 kHz | kernel gate has explicit 176400 case; 192 k DACs | `creative_zxr_pcm.c` 44-61/176-178; `creative_zxr_seq.c` 1430-1459 has no 176400 | Medium (hi-res material) |
| G3 | No 32/22.05/16/8 kHz playback | kernel gate supports all; static template 4 k–96 k | pcm.c 50-53 (44.1/48/88.2/96 only) | Medium-low (legacy/voice content) |
| G4 | No live DDL/DTS encoder | separate packs, software encoders | none; PCM 5 is passthrough only | Medium (HTPC/games) |
| G5 | What U Hear is 2 ch only; Windows uses 6 ch for encoding | IL `SetAudioEngineDeviceFormatOfInputEndpointForEncoding(...,6,...)` | pcm.c 211-216 | Medium for G4, low otherwise |
| G6 | Leaving Direct with >96 kHz open used to return `-EBUSY` | panel restores saved format or errors "exclusive use" | v4: `creative_zxr_core.c` xruns the stream, tears Direct down, switches the clock, then completes the output switch; the app reopens at 96 kHz (`tests/zxr-v4-direct-exit.sh`) | Fixed in v4 (parity) |
| G7 | Speaker Config follows the stream (1.5 s debounce) | Windows config is explicit; format change is user-driven | pcm.c 722-730; `creative_ae9_fx.c` 1543-1588 | Low-medium (surprise config changes) |
| G8 | No SPDIF-Out Direct / "play stereo mix to digital" / source select | params 217/902, text quoted in §3.1 | IEC958 Default/Con Mask exist (`creative_ae9_pcm.c` 2533-2605) but no routing switches | Medium (routing control) |
| G9 | DBpro optical input 48 k only | MS HDAudio + SPDIF-In Direct up to 24/96 | `docs/ZXR.md` table; PCM 3 48 k | Low-medium (recording) |
| G10 | No multi-client at ALSA level | Windows shared mode mixes | pcm.c 252-259 `-EBUSY` | Low (PipeWire covers) |
| G11 | 5.1 allowed up to 96 kHz (Windows may cap at 44.1/48) | `MultichannelBasicRatesOnly=2` | pcm.c 125-153 | Behavioural; Linux is a superset |
| G12 | No event-driven mode | `Supports_EventDriven_Mode=1` | not advertised | Low |
| G13 | No ASIO | ASIO DLL installed | none | Low on Linux (JACK/ALSA) |
| G14 | 24-in-24 rejected | kernel rejects 24 valid in 24-bit container | only S16/S32 offered | ✅ parity, not a gap |
| G15 | DSD | none | none | ✅ parity (not applicable) |

Notes on G2/G3: the Linux converter capability reported by the codec may
not include 32 k/22.05 k/16 k on the DACs, so exposing them may require
the DSP only. The Windows kernel gate accepts them, but endpoint exposure
is **[?]**. 176.4 k is the most defensible missing rate because the DACs
are 192 k parts and the Windows gate has an explicit case.

---

## 8. Ranked gaps by user impact

1. **G1 — low-latency buffers.** Fixed 4 KiB/12 KiB periods force ≥ 2
   periods and ≥ ~10.7 ms per period at 48 k for 24-in-32. DAWs,
   instrument monitoring and competitive games are affected. Windows ASIO
   offers 2–10 ms. This is the single biggest streaming parity gap.
2. **G4 + G5 — DDL/DTS live encoding.** Windows provides it as a licensed
   software pack fed from 6-channel What U Hear. Linux has bitstream
   passthrough but no live encode and no 6-channel WUH. Affects HTPC and
   games that only output 5.1 PCM.
3. **G6 — Direct exit behaviour (fixed in v4).** The wave-1 driver
   refused to leave Direct while a >96 kHz stream was open (`-EBUSY`),
   whereas Windows renegotiates or reports an exclusive-use error and
   restores the saved format. The v4 driver stops the stream (XRUN) and
   completes the switch so the app can reopen at 96 kHz.
4. **G7 — Speaker Config auto-follow.** Streams silently change the DSP
   speaker layout after 1.5 s; Windows keeps the user's explicit config.
   Can surprise multi-channel users and breaks "what you set is what you
   get".
5. **G8 — S/PDIF routing controls.** No "SPDIF-Out Direct", no "play
   stereo mix to digital output", no source select. Users must know about
   PCM 4 vs PCM 5. Medium.
6. **G2 — 176.4 kHz.** Hi-res files at 176.4 k cannot play natively;
   PipeWire resamples. Medium for audiophiles, low for most.
7. **G9 — DBpro capture rates.** Optical/RCA input fixed at 48 k; Windows
   direct capture can do up to 96 k. Low-medium.
8. **G3 — 32/22.05/16/8 kHz playback.** Resampled today; rarely noticed.
9. **G10/G12/G13 — multi-client, event-driven, ASIO.** Covered by
   PipeWire/JACK on Linux; low impact for the target user.
10. **G11 — 5.1 at 88.2/96 kHz.** Linux is wider than Windows (if the
    "basic rates" reading is right), so not a gap; document it as a
    superset and verify against a Windows capture if one becomes
    available.

---

## 9. Uncertainty / open items

* **"MultichannelBasicRatesOnly" semantics.** The flag is parsed as a
  boolean (`setne`, `ctHda.sys` RVA 0x1573-0x158C), so the INF values 1
  and 2 are equivalent. Whether it means {44.1,48} or {44.1,48,88.2,96}
  was not proven. A Windows `GetDeviceFormat`/KS datarange dump on real
  hardware would settle it.
* **176.4 kHz endpoint exposure.** The kernel code supports it; the INF
  default is 192 k; no INF blob mentions 176.4. Mark **[?]** until a
  Windows property dump is available.
* **ASIO maximum rate.** No 192000 literal in `CtHdAs64.DLL`; the static
  preference list is 44.1/48/96. It may still query KS; treat 96 k as the
  observed ceiling.
* **Direct Mode (214) vs Stereo Direct Mode (215).** Both write DSP
  parameters; the exact DSP effect (which internal bus is bypassed, and
  whether 214 is 5.1-only) is not decoded. The UI text and the
  `0x08003003` mask establish the user-visible semantics.
* **DDL/DTS bitrate and exact host process.** The encoder DLLs contain an
  AC-3/DTS encoder but no bitrate strings; the panel has no bitrate combo.
  The encode host is one of the Creative services/CTAUD; not identified.
* **DBpro formats under Windows.** Because the DBpro is `MSHDAudio`, its
  ranges come from the inbox driver/codec, not from ctHda. The INF gives
  no defaults for it.

---

## Appendix A — Evidence commands / offsets

```
# INF defaults
sed -n '959,977p' ".../Program/Driver/ctHda.inf"
# → EPConfig 48k/2ch/32-24 mask 3; EP_SPKConfig 48k/6ch mask 3F;
#   EPConfigEx 192k/2ch; EP_SPKConfigEx 192k/2ch.

# Kernel strings (UTF-16LE)
strings -a -el -n 4 ".../AMD64/ctHda.sys" | grep -E \
  'MultichannelBasicRatesOnly|SpeakerConfigAttrib|DirectOut|SPDIFDAC_Stereo192K'

# Kernel format gate
#   RVA 0xE3A8-0xE52B: rate/bit-depth/channel validator.
#   Masks at object +0x26C/+0x26D/+0x26E; mixer/selector types clear
#   0xF1 from +0x26D (176.4/192/384).
#   Static KSDATARANGE_AUDIO at .rdata 0xEB310: 2ch, 8..24 bits, 4..96k.

# ASIO
strings -a -n 4 ".../AMD64/CtHdAs64.DLL" | grep -E \
  'Front L/R|Center/Sub|Rear L/R|Spdif|Latency|BitDepth|SampleRate'
#   .data 0x26A80: 2,4,5,6,8,10,20,40,50,60,80,100 (ms)
#   .data 0x26AB0: 16, 24, 44100, 48000, 96000

# Control panel (managed)
#   SBZ.exe IL: params 204/207 = speaker config, 214/215 = Direct,
#   216/217 = SPDIF in/out direct, 901 = bit-matched, 902 = SPDIF source,
#   702/703 = DTS interactive/Neo:PC.
#   en-US/SBZ.resources.dll BAML: "Stereo Direct", "Direct Mode gives you
#   audio in its purest form...", "SPDIF-Out Direct ... up to 24-bit
#   96kHz PCM ... without processing."

# DDL/DTS packs
strings -a -n 4 extract/cabs/DDL/SharedFiles/CTDDLEnc.dll | grep -i \
  'DDL Encoder|ac3_enc|PDB'
strings -a -n 4 extract/cabs/DTSCon/SharedFiles/CTDTSIEn.dll | grep -i \
  'DTSI Encoder|PDB'
strings -a -el -n 4 extract/cabs/DDL/Common/CTDDLSvc.dll | grep -i \
  'Dolby Digital Live Pack'
strings -a -el -n 4 extract/cabs/DTSCon/Common/CTDTSSvc.dll | grep -i \
  'DTS Connect Pack'
```

## Appendix B — Linux constants referenced

| Symbol | Value | File:line |
| --- | --- | --- |
| `ZXR_PERIOD_BYTES` | 4 KiB | `creative_zxr_pcm.c:23` |
| `ZXR_PERIOD_BYTES_6CH` | 12 KiB | `creative_zxr_pcm.c:24` |
| `ZXR_RATE_MAX_6CH` | 96000 | `creative_zxr_pcm.c:25` |
| PCM rates (base) | 44.1/48/88.2/96 | `creative_zxr_pcm.c:50-51` |
| stereo 192 k | playback only | `creative_zxr_pcm.c:176-178` |
| mic 16 k | capture only | `creative_zxr_pcm.c:207-209` |
| WUH 48 k S32 | capture | `creative_zxr_pcm.c:211-216` |
| 6-ch map | FL FR FC LFE RL RR | `creative_zxr_pcm.c:30-34` |
| direct stereo-only | `-EINVAL` | `creative_zxr_pcm.c:506-508, 629-631` |
| speaker follow delay | 1500 ms | `creative_zxr_pcm.c:726-730` |
| PCM devices | 0 ACM, 1 Direct, 2 WUH, 3 opt-in, 4 opt-out, 5 passthru, 6 RCA-in | `creative_zxr_pcm.c:941-971` |
| Direct exit, v4 | stop/XRUN, switch, reopen at 96 kHz | leaving Direct with a stream open (`creative_zxr_core.c` `zxr_output_put`) |
| Direct clock 96/192 | no GPIO reset | `creative_zxr_seq.c:1352-1375` |
| Direct route rates | 44.1/48/88.2/96/192 (no 176.4) | `creative_zxr_seq.c:1430-1459` |
| `CREATIVE_PCM_BDL_MAX` | 32 | `creative_ae9_pcm.c:40` |
| `CREATIVE_CAP_BDL_MAX` | 8 | `creative_ae9_pcm.c:2662` |
| testsuite rates | 44.1/48/88.2/96/192; Direct 44.1/48/96/192 | `tests/zxr-testsuite.sh:64-67` |
