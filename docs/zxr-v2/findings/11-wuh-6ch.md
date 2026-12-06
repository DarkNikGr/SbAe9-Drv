# 11 — What U Hear at 6 channels (wave 3, ZxR)

Agent W / wave 3. Driver change in `zxr-v3-wuh`, branch `v3-wuh`.
Read-only analysis plus a kernel build; no audio, mixer, module or hardware
writes were performed.

## Question

Windows forces the ZxR's What U Hear (WUH) capture endpoint to 48 kHz /
6 channels when a software encoder starts (`07-streaming.md` §4.2). Is that
6-channel path a real DSP/hardware capture path, or a software upmix inside
a Creative APO?

## Answer: real DSP capture, not an APO upmix

1. **Windows runs no capture APO on this board.**
   `ctHda.inf` registers `CaptureAPO.AddReg` as `;;dummy`, and the real
   `CaptureAPO.AddReg_` (`CTCFX`) is unreferenced (`05-usermode.md` §3;
   `02-inf-registry.md`, `03-kernel-pe.md`). The WUH interfaces
   `WUHInWave`/`WUHInTopo` get only `EPConfig.AddReg` (48 kHz, 2 ch,
   32-bit container / 24 valid bits), no APO or effect-node CLSID.
   There is no Creative user-mode DSP in the WUH capture path to upmix.
2. **The Windows miniport is a pure HDA DMA/format gate.** `ctHda.sys`
   contains no audio processing or DDL/DTS code; its format gate accepts
   2/4/6 channels (`07-streaming.md` §2.3). The endpoint's 6-channel
   format is therefore the KS pin / converter format, not a post-capture
   software conversion. An HDA capture stream cannot manufacture samples
   the codec/DSP did not put in the DMA buffer.
3. **The DSP exposes the mix through the WUH converter.** On Linux the
   ZxR WUH capture binds ADC `0x0a` (`ZXR_WUH_ADC`) and the internal DSP
   connection `0x0a` (`ZXR_WUH_CONN`, `MEM_CONNID_WUH`), the same
   converter/connection pair the AE-9 uses. The shared AE-9 path already
   advertises 2 or 6 channels (`creative_ae9_xcap_open`) and records the
   six speaker channels level-exact (driver 0.12.1 change, `975f956`;
   `docs/USING.md`: "records all six channels (FL FR FC LFE RL RR, each
   level-exact)"). Windows' boot table sets the same WUH source and rate
   (`0x31/0x00 = 2.0`, connection `0x0a` at 48 kHz), so the 6-channel tap
   is not created by a special Windows userspace route.
4. **Channel order is the Windows 5.1 order.** The Speaker endpoint's
   `DeviceFormat` is 6 ch, mask `0x3F` = FL FR FC LFE BL BR
   (`ctHda.inf:971`, decoded in `07-streaming.md` §2.2). The Windows
   encoder consumes WUH in the same order (`07-streaming.md` §4.2:
   FL FR FC LFE RL RR). The DSP's processed 6-channel playback already
   uses that order on the ZxR (`zxr_chmaps`, `docs/ZXR.md` §5.1).

The encoder packs are user-mode CPU encoders; that is a separate fact from
the capture path and is not changed here.

## Linux gap found

`creative_zxr_pcm.c` used the shared `zxr_pcm_hardware` (2 channels) for
the WUH PCM and did not add the shared extra-capture 2/6 constraint. The
DSP path was capable; the ZxR front end simply advertised 2 channels and
used a 4 KiB period, which is not frame-aligned for 6-channel S32.

## Change

* `creative_zxr_pcm.c`
  * WUH open advertises `channels_max = 6` and the `{2, 6}` channel list.
  * A new `zxr_rule_period_by_ch()` selects the 12 KiB period for
    6 channels; stereo keeps the existing 4 KiB period so current apps
    (including `tests/zxr-testsuite.sh`) are unchanged.
  * A `Capture Channel Map` control is added with the Windows order
    FL FR FC LFE RL RR.
* `config/z/zxr/creative-zxr.conf`
  * New `what_u_hear_51` input mapping (FL FR FC LFE RL RR), used only by
    the 5.1 duplex profile. Stereo profiles keep the 2-channel mapping.
* `tests/zxr-v3-wuh.sh`
  * Read-only/arecord contract test: 2 ch still works, 6 ch negotiates
    48 kHz/S32/6 ch and a 12 KiB period, 4 ch is rejected, channel map is
    checked, per-channel RMS is reported, PCM 2 busy is a SKIP.
* `docs/ZXR.md` documents the 2/6-channel endpoint.

## Hardware validation

```sh
# 6-channel capture (the Windows encoder format)
arecord -D hw:ZxR,2 -f S32_LE -c 6 -r 48000 -d 10 /tmp/wuh-51.wav
ffprobe -f wav /tmp/wuh-51.wav          # 6 channels, 48000 Hz

# Channel order: play a known 6-channel FL FR FC LFE RL RR file while
# recording, with Speaker Config 5.1 (a 6-channel PCM 0 stream selects it
# after ~1.5 s)
aplay -D hw:ZxR,0 -f S32_LE -c 6 -r 48000 /path/to/6ch-FL-FR-FC-LFE-RL-RR.wav
arecord -D hw:ZxR,2 -f S32_LE -c 6 -r 48000 -d 10 /tmp/wuh-51.wav

# The full contract test (SKIPs when PCM 2 is busy)
tests/zxr-v3-wuh.sh
```

Expected: the six captured channels match the six played channels in
order, each level-exact; a 4-channel request is refused.


## Update after the merge (2026-12-06)

The latency work replaced the fixed periods with a page-bounded range, so the
`zxr_rule_period_by_ch()` 12 KiB rule was dropped. The merged driver exposes
2/6 channels and 256 B..4 KiB periods (2..32 periods, 128 KiB ring); a
4-period 8064-byte capture needs 11 page entries, so the shared capture BDL
was raised to 64. Hardware proof with Speakers/5.1 and six per-channel tones
(FL 300, FR 500, FC 700, LFE 50, RL 900, RR 1100 Hz) recorded on PCM 2 shows
the discrete channels in Windows order FL FR FC LFE RL RR.
