# Generic Sound Blaster driver — refactor plan

Branch: `sb-refactor` (from `zxr-final`, 2026-12-06).
Goal: turn the AE-9-first out-of-tree module into a **generic Creative
Sound Blaster CA0132 driver**, with the generic engine at the project root
and one clear home per card/family.

## 1. Naming rules

| Scope | Prefix | Example |
| --- | --- | --- |
| generic engine (all cards) | `creative_` | `creative_corb_send_verb()` |
| AE family common | `ae_` | `ae_family_probe()` |
| AE-9 only | `ae9_` | `ae9_hu_controls_add()` |
| AE-7 only | `ae7_` | `ae7_bringup_check()` |
| AE-5/AE-5 Plus (unsupported) | `ae5_` | `ae5_detect()` |
| Z family common | `z_` | `z_family_detect()` |
| ZxR only | `zxr_` | `zxr_optical_setup()` |
| Z / Zx / Z SE only | `z_` | `z_card_quirk()` |

Rules:
* `ae9` may appear only in `cards/ae/ae9/` and in the AE-9 board table.
* A file in `cards/...` never contains another card's functions.
* Generic files never call a card-specific function directly: they use
  the `struct creative_board_ops` dispatch (the existing board layer).
* Family files hold what several cards of the same family share (AE-9/AE-7
  codec layout; ZxR/Z/Zx/Z SE layout).

## 2. Target tree

```
/                              generic engine + build files
  creative.h                   shared state/API (old creative_ae9.h)
  creative_board.h             board IDs, caps, ops (old creative_ae9_board.h)
  creative_board_id.c          PCI/codec classification (already generic)
  creative_core.c              probe/remove/suspend/resume, dispatch
  creative_corb.c              CORB/RIRB, verbs, IRQs
  creative_dsp.c               firmware, SCP, DMA, XRAM
  creative_i2c.c               I2C/GPIO
  creative_pcm.c               generic PCM, routes, stream ops
  creative_seq.c               shared start-up helpers
  creative_seq_run.c           shared run-time helpers
  ca0132_regs.h                register definitions (upstream name)
  cards/
    ae/
      ae_family.c/.h           AE-9/AE-7 common (codec layout, head unit?)
      ae9/
        ae9.h
        ae9.c                  board ops + AE-9-only probe hooks
        ae9_dsp.c              AE-9-only DSP sequences
        ae9_fx.c               AE-9 SBX/CV/head unit/ES9038
        ae9_pcm.c              AE-9-only routes
        ae9_seq.c
        ae9_seq_run.c
      ae7/
        ae7.h
        ae7.c / ae7_fx.c / ae7_pcm.c / ae7_seq.c / ae7_run.c
      ae5/
        ae5.c                  unsupported-card detection only
    z/
      z_family.c/.h            Z/Zx/Z SE/ZxR common
      zxr/
        zxr.h
        zxr.c / zxr_dsp.c / zxr_infx.c / zxr_outfx.c / zxr_pcm.c / zxr_seq.c
      z/
        z.c                    Z/Zx/Z SE quirks
```

The current tree is a **unity build**: card files are `#include`d by the
generic files they extend, so static helpers keep working. The refactor
keeps that mechanism per family (`cards/ae/ae_family.c` includes
`ae9/*.c` + `ae7/*.c`, `cards/z/z_family.c` includes `zxr/*.c`), then
later exports the few helpers needed to compile cards as separate
objects. Card files never include an AE-9 file.

## 3. File mapping (mechanical stage)

The **Now** column is the pre-refactor tree; those `creative_zxr_*.c`
paths no longer exist. The **New** column is the layout the branch has
since adopted; use it for current paths.

| Now (pre-refactor) | New (current) |
| --- | --- |
| `creative_ae9.h` | `creative.h` |
| `creative_ae9_board.h` | `creative_board.h` |
| `creative_ae9_core.c` | `creative_core.c` (generic) + `cards/ae/ae9/ae9.c` |
| `creative_ae9_corb.c` | `creative_corb.c` |
| `creative_ae9_dsp.c` | `creative_dsp.c` |
| `creative_ae9_i2c.c` | `creative_i2c.c` |
| `creative_ae9_pcm.c` | `creative_pcm.c` + `cards/ae/ae9/ae9_pcm.c` |
| `creative_ae9_fx.c` | `cards/ae/ae9/ae9_fx.c` |
| `creative_ae9_seq.c` | `creative_seq.c` + `cards/ae/ae9/ae9_seq.c` |
| `creative_ae9_seq_run.c` | `creative_seq_run.c` + `cards/ae/ae9/ae9_seq_run.c` |
| `creative_ae9_board.c` | `creative_board.c` |
| `creative_ae7_*` | `cards/ae/ae7/ae7_*` |
| `creative_zxr_*` | `cards/z/zxr/zxr_*` |
| module `snd-hda-codec-creative` | `snd-hda-codec-creative` |

The AE-9-only split is the one non-mechanical part: identify the head-unit,
ES9038, AE-9 mic amp, AE-9 CV and AE-9 DSP blocks and move them into
`cards/ae/ae9/`, leaving the generic CORB/DSP/PCM engine behind.

## 4. Stages (each ends with a green build)

1. **Plan + tree + card moves.** `git mv` the AE-7 and ZxR files into
   `cards/`, fix includes and the Makefile, build.
2. **Mechanical rename of generic files/symbols.** `creative_ae9_*` →
   `creative_*`; `ae9_*` → `creative_*` for engine functions; `AE9_*` →
   `CREATIVE_*`; keep `ae9_` only in `cards/ae/ae9/` and the AE-9 board
   table. Build after each family.
3. **Split AE-9-specific code** into `cards/ae/ae9/`; the generic probe
   calls board ops. Build + `modinfo` + acceptance.
4. **Module rename** to `snd-hda-codec-creative`; update DKMS, udev,
   config, tests, docs.
5. **Remove dead flags/options** (see §5); build + acceptance.
6. **Per-card ops tables** for Z/Zx/Z SE; keep ZxR code card-local.
7. **Final acceptance**: 287 PASS/0 FAIL, SBC 612, AudioMon 149.

## 5. Flag/option audit (candidates)

Diagnostics/experiments that do not belong in a generic release build:

* `zxr_d0_wait` (0444, diagnostic delay) — **removed** in `e1a6c3f`; no
  release reader remains.
* `zxr_volume_debug` — **removed** in `e1a6c3f`; the A/B investigation
  closed.
* `bus_reset`, `dma_pad`, `posted_flush`, `ring_order`, `dac_start_skip`,
  `mmio_log`, `verb_log`, `acm_heartbeat_ms` — verify whether any release
  path reads them; remove dead ones.
* `ae7_test`, `ae7_lanes`, `rirb_inject`, `hung_inject`, `dsp_fail_inject`,
  `scp_full_inject` — already `AE9_TEST`-only; keep there, rename test
  prefix if needed.
* `zxr_winfw`, `zxr_winfw_abi`, `zxr_dsp_volume` — **removed** in
  `74237bf`; the ZxR loads `ctefx.bin` and uses the DAC-amp volume path.
  Recorded as historical in [ZXR-WINDOWS-FIRMWARE.md](../ZXR-WINDOWS-FIRMWARE.md).

Removal is gated on `grep` proving no release reader and on the acceptance
suite; never remove a flag that a config/udev file still writes.

## 6. Verification per stage

```sh
make -j4
sudo make -C /lib/modules/$(uname -r)/build M=$PWD modules_install
sudo modprobe -r snd-hda-codec-creative 2>/dev/null
sudo modprobe snd-hda-codec-creative
tests/zxr-acceptance.sh --with-hardware --release-pipewire
cd ../sbc && python3 -m unittest discover -s tests -q
```

## 7. Shared app data (verified 2026-12-06)

The Commander's **25 profiles** and **35 EQ presets** are identical for
every PCIe AE/Z product: comparing the `Settings` payload of
`Product/<P>/Profiles/*.json` and `Product/<P>/Presets/EQ/*.json` across
ZxR, AE9, AE7, Z, ZSE, Zx, AE5 and AE5Plus gives one identical signature
for every file. They belong in the generic app data
(`sbcommand/commander_data.py`), not under `cards/`; only the driver's DSP
curve format/implementation is per family.

## 8. File ownership audit (2026-12-06)

| Where | What belongs there |
|-------|--------------------|
| `creative.h`, `creative_board.h`, `creative_board_id.c` | chip/engine state, board interface and capabilities, PCI identity |
| `creative_corb.c`, `creative_i2c.c` | CORB/RIRB verbs, I2C/SPI/GPIO transports (shared) |
| `creative_pcm.c`, `creative_dsp.c`, `creative_seq.c`, `creative_seq_run.c`, `creative_seq.h` | generic PCM/DMA, DSP core, verb/sequence senders (shared) |
| `cards/ae/ae.h`, `ae_fx.c`, `ae_cv.c`, `ae_mic.c`, `ae_tail.c` | AE-family shared: FX engine, Voice Clarity/Morphing, mic amps, tail resend (AE-9 + AE-7) |
| `cards/ae/ae_family.c`, `ae_core_family.c` | AE unity-build include order only |
| `cards/ae/ae9/*` | AE-9 only: board, head unit, health, ES9038 filter, post-boot replay, output switch, AE-9 start-up tail |
| `cards/ae/ae7/*` | AE-7 only |
| `cards/z/zxr/*` | ZxR only: PCM/capture, DSP, FX in/out |
| `cards/z/z_family.c`, `cards/z/z/z.c` | Z-family include order and Z/Z SE quirks |
| Commander `Profiles/*.json`, `Presets/EQ/*.json`, Voice Morphing values | generic app data (byte-identical across ZxR/AE9/AE7/Z/ZSE/Zx/AE5/AE5Plus) |

The remaining root references are the AE-9 hooks the generic core still calls
by name (`ae9_post_fw`, head-unit controls/health/DAC filter) and the ZxR
probe/bringup helpers. They are the next target: every one moves behind
`creative_board_ops`, with `creative_board_ae9` carrying an explicit table.

## 9. Root after the split (2026-12-06)

The root keeps only the generic engine plus card selection/startup:
`creative_probe`/`creative_remove`, PCI identity and board lookup, the ZxR
probe/bringup entry points, and the unity-build `#include`s of the card
files. AE-9 runtime code now lives entirely under `cards/ae/ae9/`;
AE-9/AE-7 common code under `cards/ae/` (`ae_fx.c`, `ae_cv.c`, `ae_mic.c`,
`ae_tail.c`, `ae_tail_data.c`, `ae_state.c`, `ae_dispatch.c`); AE-7 under
`cards/ae/ae7/`; ZxR under `cards/z/zxr/`.
`chip->ae7` and `chip->zxr` are embedded card states declared in
`ae7_state.h` and `zxr.h`; the AE-9 head-unit and DAC hooks are board ops
(`ae9_ops`), so the generic engine no longer calls AE-9 functions by name.
