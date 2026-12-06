# 03l — R3 remainder verified from a clean archive (`4385c88`)

Status: **PASS 0 naming audit, clean module build, live module inventory
confirmed.** This verifies the committed R3-remainder tree
`4385c88` (`z: finish family ownership; naming audit PASS 0 (R3 remainder)`,
tree `9599c60d6dfccf5b34c8398c72402d0fd740e71b`) from a `git archive`
export, not from the shared checkout. No driver source was edited, no
module was loaded or unloaded by this task, no mixer value was written, no
QEMU/VM was started, and the full hardware acceptance suite was not rerun.
This document is the only file written by this verification.

The shared checkout advanced through docs-only and scripts-only commits
while this ran; the source-diff check below was recorded against `a0381ea`.
That does not change the verified module source:

```text
$ git diff --stat 4385c88 a0381ea -- cards creative_core.c creative_board_id.c Makefile config
(empty)
$ git diff --stat 4385c88 a0381ea -- tests/z-family-names.sh
(empty)
```

The only non-docs changes after `4385c88` are `scripts/*` and
`tests/zxr-dbpro-hotplug.md` / `tests/zxr-testsuite.sh`; the Z module
sources and the naming test are identical. The archive below is still taken
from the exact requested commit `4385c88`.

Legend: **[E]** observed command/build/inventory result, **[D]** derived,
**[?]** not tested here.

---

## 0. Result

| Check | Result |
|---|---|
| Source | `git archive 4385c88`; 295 archive entries, no `.o`/`.ko`/`.mod`/`Module.symvers` [E] |
| Archive tar sha256 | `eef9bbad02f137f13a684923e7d521c5f57cc977bd6426bddbcf4ac804908fdb` [E] |
| `tests/z-family-names.sh` | **RESULT: PASS**, 9/9 files clean, **0 offending lines**; rc `0` [E] |
| Clean `make -j4` | rc `0`; all objects compiled; `MODPOST`; `LD [M] snd-hda-codec-creative.ko`; no warning/error [E] |
| Built module | `9,235,032` bytes; sha256 `92dee01bf999b8bfa0c3b0b889cd3041d3b4671ccd514d5505bb3bad92b25443` [E] |
| Built `srcversion` | `EF66362EC39D2EBEEA16A0A` [E] |
| Live loaded module `srcversion` | `EF66362EC39D2EBEEA16A0A` — **matches the clean build** [E] |
| Live ZxR controls | **74** `scontrols` [E] |
| Live PCM map | PCM 0 duplex, 1 playback, 2 capture, 3 capture, 4 playback, 5 playback, 6 capture [E] |
| Live `z_probe_ready` | `8` (ZxR bit) [E] |
| Hardware playback/capture, load/unload, full acceptance | **not run** [?] |

Environment: Linux `7.3.6-200.fc44.x86_64`, gcc `16.2.1 20261029
(Red Hat 16.2.1-3)`, GNU Make `4.4.1`. Timestamp of the live inventory:
`2026-12-06 21:38:24 UTC` (`23:38:24 EET`).

---

## 1. Clean archive and naming audit

```sh
rm -rf /tmp/opencode/r3-verify-4385c88
mkdir -p /tmp/opencode/r3-verify-4385c88
cd /home/darknik/work/zxr-final
git archive --format=tar 4385c88 | tar -xf - -C /tmp/opencode/r3-verify-4385c88
cd /tmp/opencode/r3-verify-4385c88
bash tests/z-family-names.sh; echo "rc=$?"
```

Exact output [E]:

```text
Z-family name audit
  [PASS] cards/z/z_cards.c: no family zxr tokens or direct zxr include
  [PASS] cards/z/z_core.c: no family zxr tokens or direct zxr include
  [PASS] cards/z/z_dsp.c: no family zxr tokens or direct zxr include
  [PASS] cards/z/z_family.c: no family zxr tokens or direct zxr include
  [PASS] cards/z/z_fx.c: no family zxr tokens or direct zxr include
  [PASS] cards/z/z_pcm.c: no family zxr tokens or direct zxr include
  [PASS] cards/z/z_seq.c: no family zxr tokens or direct zxr include
  [PASS] cards/z/z.h: no family zxr tokens or direct zxr include
  [PASS] cards/z/z/z_route.c: no family zxr tokens or direct zxr include

Files checked: 9; all clean
RESULT: PASS
rc=0
```

This is the "PASS 0" result: nine family files checked, nine clean, zero
offending lines. It is source-only; it does not build, load, or touch the
card.

The archive is clean: `git archive --format=tar 4385c88 | tar -tf - | wc -l`
is `295`, and the entry list contains no build products (`grep -E
'\.(o|ko|mod|order|symvers)$'` returns nothing). The module was therefore
compiled from source, not relinked from tracked objects.

---

## 2. Clean build and module link

```sh
cd /tmp/opencode/r3-verify-4385c88
make -j4
```

Exact output [E]:

```text
make -C /lib/modules/7.3.6-200.fc44.x86_64/build M=/tmp/opencode/r3-verify-4385c88  modules
make[1]: Entering directory '/usr/src/kernels/7.3.6-200.fc44.x86_64'
make[2]: Entering directory '/tmp/opencode/r3-verify-4385c88'
  CC [M]  creative_core.o
  CC [M]  cards/common/corb.o
  CC [M]  cards/common/pcm.o
  CC [M]  cards/common/dsp.o
  CC [M]  cards/common/seq.o
  CC [M]  cards/common/seq_run.o
  CC [M]  cards/ae/ae_family.o
  CC [M]  cards/ae/ae9/ae9_i2c.o
  LD [M]  snd-hda-codec-creative.o
  MODPOST Module.symvers
  CC [M]  snd-hda-codec-creative.mod.o
  CC [M]  .module-common.o
  LD [M]  snd-hda-codec-creative.ko
  BTF [M] snd-hda-codec-creative.ko
Skipping BTF generation for snd-hda-codec-creative.ko due to unavailability of vmlinux
make[2]: Leaving directory '/tmp/opencode/r3-verify-4385c88'
make[1]: Leaving directory '/usr/src/kernels/7.3.6-200.fc44.x86_64'
```

`make_rc=0`. The module links through `MODPOST` and `LD [M]
snd-hda-codec-creative.ko`; there is no `error:` or `warning:` line. The BTF
skip is the normal external-module case on this kernel (no `vmlinux`), not a
build failure.

Artifact [E]:

```text
$ ls -l snd-hda-codec-creative.ko
-rw-r--r--. 1 darknik darknik 9235032 Dec  6 23:36 snd-hda-codec-creative.ko
$ sha256sum snd-hda-codec-creative.ko
92dee01bf999b8bfa0c3b0b889cd3041d3b4671ccd514d5505bb3bad92b25443  snd-hda-codec-creative.ko
$ file snd-hda-codec-creative.ko
snd-hda-codec-creative.ko: ELF 64-bit LSB relocatable, x86-64, version 1 (SYSV), BuildID[sha1]=88d810958fe03c177ee95c9607c99042b123c90b, with debug_info, not stripped
$ modinfo ./snd-hda-codec-creative.ko
filename:       /tmp/opencode/r3-verify-4385c88/./snd-hda-codec-creative.ko
zxr_revision:   22
version:        0.14.0-zxr
license:        GPL
description:    Creative Sound Blaster CA0132 HDA controller
author:         3xHelix
firmware:       ctefx.bin
srcversion:     EF66362EC39D2EBEEA16A0A
...
name:           snd_hda_codec_creative
vermagic:       7.3.6-200.fc44.x86_64 SMP preempt mod_unload
```

The size differs by 160 bytes from 03k's `9,234,872` build
(`03k-r3-over-r5.md` §0). Both are the same source: the `.ko` carries DWARF
and a source-path-dependent Build ID, so the export path
(`/tmp/opencode/r3-verify-4385c88`) changes the file bytes. The source
identity check is `srcversion`, not the file hash.

---

## 3. Live module identity

The installed module is
`/lib/modules/7.3.6-200.fc44.x86_64/extra/snd-hda-codec-creative.ko.xz`
(`288,040` bytes compressed) and the loaded module is
`snd_hda_codec_creative` with refcount 4 [E].

```text
$ cat /sys/module/snd_hda_codec_creative/srcversion
EF66362EC39D2EBEEA16A0A
$ modinfo /tmp/opencode/r3-verify-4385c88/snd-hda-codec-creative.ko | sed -n 's/^srcversion: *//p'
EF66362EC39D2EBEEA16A0A
$ xz -dc /lib/modules/7.3.6-200.fc44.x86_64/extra/snd-hda-codec-creative.ko.xz > /tmp/opencode/live-snd-hda-codec-creative.ko
$ ls -l /tmp/opencode/live-snd-hda-codec-creative.ko
-rw-r--r--. 1 darknik darknik 1810349 Dec  6 23:36 /tmp/opencode/live-snd-hda-codec-creative.ko
$ sha256sum /tmp/opencode/live-snd-hda-codec-creative.ko
c95eee8b9477e7ed9b26bdcbb45e9a0f7cb1b2285140d21137ea4e571c4d3a9c  /tmp/opencode/live-snd-hda-codec-creative.ko
```

The uncompressed installed file is the packaged artifact with debug info
removed, so it is not byte-identical to the archive build (`1,810,349` vs
`9,235,032` bytes).
Its `srcversion` and `vermagic` match the clean build exactly. That is the
link between the just-built source and the module actually running [E].

Live module parameters [E]:

```text
z_probe_ready=8
z_family=N
z_hw_stage=0
```

`8` is the ZxR probe-ready bit. The live card is card 3, ALSA id `ZxR`,
driver `SB-ZxR`.

---

## 4. Live ZxR controls: 74

```sh
amixer -c ZxR scontrols | wc -l
```

Exact result [E]:

```text
74
```

Exact `scontrols` list, in ALSA order [E]:

```text
Simple mixer control 'Master',0
Simple mixer control 'Headphone Jack',0
Simple mixer control 'Speaker Config',0
Simple mixer control 'Speaker Distance Center',0
Simple mixer control 'Speaker Distance Front L',0
Simple mixer control 'Speaker Distance Front R',0
Simple mixer control 'Speaker Distance Rear L',0
Simple mixer control 'Speaker Distance Rear R',0
Simple mixer control 'Speaker Distance Sub',0
Simple mixer control 'Speaker EQ',0
Simple mixer control 'Speaker Level Center',0
Simple mixer control 'Speaker Level Front L',0
Simple mixer control 'Speaker Level Front R',0
Simple mixer control 'Speaker Level Rear L',0
Simple mixer control 'Speaker Level Rear R',0
Simple mixer control 'Speaker Level Sub',0
Simple mixer control 'Speaker Polarity Invert Center',0
Simple mixer control 'Speaker Polarity Invert Front L',0
Simple mixer control 'Speaker Polarity Invert Front R',0
Simple mixer control 'Speaker Polarity Invert Rear L',0
Simple mixer control 'Speaker Polarity Invert Rear R',0
Simple mixer control 'Speaker Polarity Invert Sub',0
Simple mixer control 'Bass Redirect',0
Simple mixer control 'Bass Redirect Crossover',0
Simple mixer control 'Bass Redirect Sub Boost',0
Simple mixer control 'Mic EQ',0
Simple mixer control 'Mic EQ Band 0',0
Simple mixer control 'Mic EQ Band 1',0
Simple mixer control 'Mic EQ Band 2',0
Simple mixer control 'Mic EQ Band 3',0
Simple mixer control 'Mic EQ Band 4',0
Simple mixer control 'Mic EQ Band 5',0
Simple mixer control 'Mic EQ Band 6',0
Simple mixer control 'Mic EQ Band 7',0
Simple mixer control 'Mic Gain',0
Simple mixer control 'Mic Monitor',0
Simple mixer control 'Mic Smart Volume',0
Simple mixer control 'Capture',0
Simple mixer control 'ACM 600 Ohm Gain',0
Simple mixer control 'Acoustic Echo Cancellation',0
Simple mixer control 'Direct Output',0
Simple mixer control 'EQ',0
Simple mixer control 'EQ 125Hz',0
Simple mixer control 'EQ 16kHz',0
Simple mixer control 'EQ 1kHz',0
Simple mixer control 'EQ 250Hz',0
Simple mixer control 'EQ 2kHz',0
Simple mixer control 'EQ 31Hz',0
Simple mixer control 'EQ 4kHz',0
Simple mixer control 'EQ 500Hz',0
Simple mixer control 'EQ 62Hz',0
Simple mixer control 'EQ 8kHz',0
Simple mixer control 'EQ Pre-gain',0
Simple mixer control 'EQ Preset',0
Simple mixer control 'Enable InFX',0
Simple mixer control 'FX Bass',0
Simple mixer control 'FX Bass Crossover (10 Hz)',0
Simple mixer control 'FX Crystalizer',0
Simple mixer control 'FX Dialog Plus',0
Simple mixer control 'FX Smart Volume',0
Simple mixer control 'FX Smart Volume Mode',0
Simple mixer control 'FX Surround',0
Simple mixer control 'Full-Range Front Speakers',0
Simple mixer control 'Full-Range Rear Speakers',0
Simple mixer control 'Noise Reduction',0
Simple mixer control 'Optical Out',0
Simple mixer control 'Optical Out Mirror',0
Simple mixer control 'Output Select',0
Simple mixer control 'Rear RCA In Mute',0
Simple mixer control 'SBX',0
Simple mixer control 'Scout Mode',0
Simple mixer control 'Voice Focus',0
Simple mixer control 'Voice Morphing',0
Simple mixer control 'Voice Morphing Preset',0
```

This is a read-only enumeration (`amixer scontrols`), not a value dump.
`amixer` shortens long names in `scontrols` (for example `Rear RCA In Mute`
is the `Rear RCA In Mute Switch` control). The count and order above are
the live module's.

---

## 5. Live PCM map

Exact inventory from `/proc/asound/card3` [E]:

```text
$ for d in /proc/asound/card3/pcm*/info; do
>   dev=$(basename "$(dirname "$d")")
>   printf '%-6s ' "$dev"
>   awk '/^device:/{printf "device=%s ",$2} /^stream:/{printf "stream=%s ",$2} /^id:/{sub(/^id: /,""); printf "id=%s",$0}' "$d"
>   echo
> done
pcm0c  device=0 stream=CAPTURE id=ZxR ACM
pcm0p  device=0 stream=PLAYBACK id=ZxR ACM
pcm1p  device=1 stream=PLAYBACK id=ZxR Direct Stereo
pcm2c  device=2 stream=CAPTURE id=ZxR What U Hear
pcm3c  device=3 stream=CAPTURE id=Sound Blaster ZxR DBpro Optical In
pcm4p  device=4 stream=PLAYBACK id=Sound Blaster ZxR DBpro Optical Out
pcm5p  device=5 stream=PLAYBACK id=Sound Blaster ZxR DBpro Optical Passthrough
pcm6c  device=6 stream=CAPTURE id=Sound Blaster ZxR DBpro Rear RCA In
```

Map [E]:

| PCM | Direction | Live ID |
|---:|---|---|
| 0 | playback + capture | `ZxR ACM` |
| 1 | playback | `ZxR Direct Stereo` |
| 2 | capture | `ZxR What U Hear` |
| 3 | capture | `Sound Blaster ZxR DBpro Optical In` |
| 4 | playback | `Sound Blaster ZxR DBpro Optical Out` |
| 5 | playback | `Sound Blaster ZxR DBpro Optical Passthrough` |
| 6 | capture | `Sound Blaster ZxR DBpro Rear RCA In` |

This confirms the map in 03k §3 for PCM 0–5 and additionally shows the
DBpro rear RCA capture at PCM 6. `aplay -l` reports devices 0, 1, 4, 5 for
card 3; `arecord -l` reports devices 0, 2, 3, 6. The `pcm0p`/`pcm0c` pair is
one duplex PCM.

---

## 6. Caveats and scope

- **No source changes.** The clean tree was a `git archive` export; the
  shared checkout was only read. The live module and mixer were not
  modified.
- **No hardware acceptance.** Playback, capture, jack detect, suspend/
  resume, module reload and the 295-check acceptance run were not redone.
  Those remain the previous run's result; this document only proves the
  naming audit, the clean build, and the live inventory.
- **No QEMU/VM.**
- **`srcversion` is the source match, not the file hash.** The installed
  package `.ko` has its debug info removed and is compressed; the archive
  `.ko` carries DWARF. Byte size/hash equality is not expected. The loaded
  `srcversion` equals the clean build's `EF66362EC39D2EBEEA16A0A`.
- **BTF was skipped** because this external-module build has no `vmlinux`.
  This is normal on the test kernel and is not counted as a warning.
- **The tree advanced during the run.** The source-diff check was recorded
  against `a0381ea`; the module sources and `tests/z-family-names.sh` are
  identical to `4385c88` (`git diff` empty for `cards/`, the root C files,
  `Makefile`, `config/` and the test). Later commits are docs/tests-only and
  do not affect this result.
- **Control count is live and conditional.** 74 is this ZxR with the DBpro
  installed and the current module parameters. Older planning documents
  (for example `02c-z-alsa-map.md` §0) quote 85 as a ZxR target/estimate;
  they are not a live inventory. `amixer scontrols` also abbreviates long
  names. Do not use 02c's number in place of this measured 74.
- **PCM channels/rates are not re-measured here.** `/proc` confirms the
  device map and directions, not the negotiated rate or channel count. The
  six-channel PCM 0 / 192 kHz stereo / 96 kHz 6ch behaviour remains from the
  prior hardware acceptance.
