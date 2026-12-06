# 05 — Z-family implementation plan (Z / Zx / ZxR / Z SE)

Status: plan, 2026-12-06. Read-only workstream: no driver source was changed.
Scope: add Z, Zx and Z SE support while keeping everything shared with the
ZxR in the **Z family**, exactly as `cards/ae/` groups AE-9/AE-7.

## 0. Inputs and dependencies

At the time of writing, `01-windows-packages.md` is present and
`02-command.md`, `03-hda-verbs.md` and `04-hardware.md` are **not**
(`ls docs/dev/reverse/`). This plan uses the tree, `01`, and the earlier
ZxR findings under `docs/zxr-v2/` (especially
`findings/02-inf-registry.md`, `08-gap-matrix.md`, `10-install-model.md`)
plus `docs/ZXR.md`. Every Z/Zx/Z SE statement that depends on a missing
workstream is marked **[?]** and must be confirmed before that card is
promoted.

Dependencies to close before the Z/Zx/Z SE promotions:

| Dep | Needed for |
| --- | --- |
| 01 packages (present) | 2014/2020 `ctHda.inf` sections, PCI/codec IDs, Z SE defaults, 0075 target |
| 02 Command | exact per-card control set, SBX/EQ/Scout availability, profile defaults |
| 03 HDA verbs | per-card pin configs, output-select/GPIO sequences, DAC map, optical codec/stream |
| 04 hardware | DACs, jacks, relay/600 Ω, LEDs, optical/DDL capability |

Until those land, the only code promoted is the ZxR-equivalent family
skeleton plus ZxR regression; new cards stay opt-in and hardware-unverified.

## 1. Invariants

1. `cards/z/` is the Z family: anything ZxR, Z, Zx and Z SE share lives
   there, never in a card directory and never in `cards/common/`.
2. `cards/z/zxr/`, `z/`, `zx/`, `zse/` contain only that card's identity,
   descriptors and hardware quirks.
3. `cards/common/` contains only what another family (AE) also uses.
   No `ZXR_*`, `zxr_`, or Z pin/codec constants in `cards/common/`.
4. Generic files never call a card function directly; they use
   `struct creative_board_ops` (existing board layer) or the family entry
   point the board table names.
5. No AE code or AE capability may leak into the Z path: no `ae_*` calls,
   no `CREATIVE_CAP_HEAD_UNIT/CODEC2/ES9038/AE9_DIAG/AE9_MIC/MIC_MON` on a Z
   board, no AE-9 head-unit/ES9038/DSD/384 kHz code.
6. The root keeps module entry, PCI table, probe/remove/suspend/resume and
   board selection. Z wiring goes through board ops, not `creative_is_zxr`.

## 2. Target tree

```
/                              module entry + selection only
  creative_core.c              probe/remove/suspend/resume, board dispatch
  creative_board_id.c          PCI/codec classification (generic)
  cards/
    common/                    generic engine (unchanged owner)
      creative.h
      creative_board.h
      corb.c dsp.c pcm.c seq.c seq_run.c ca0132_regs.h
    ae/                        AE family (untouched)
    z/
      z.h                      Z family state/types/caps/descriptor API
      z_family.c               include order, family detect, shared entry points
      z_core.c                 core bring-up, verbs, volume, output state machine
      z_pcm.c                  Z PCM engine, WUH, xcap/optical framework
      z_seq.c                  init verbs, clocks, pin apply, routes, capture seq
      z_fx.c                   outfx + infx (SBX/EQ/Scout/speaker/mic effects)
      zxr/
        zxr.c                  board table + ZxR identity/relay/600 Ω/debugfs
        zxr_pcm.c              DBpro capture descriptors + optical PCM 4/5
      z/
        z.c                    board table + Z descriptor/pin map/alt DAC map
        z_pcm.c                Z-only optical-in/out descriptors (codec 1)
      zx/
        zx.c                   Zx board + ACM descriptor/quirks
      zse/
        zse.c                  Z SE board + model/LED quirks
```

Build inclusion (unity build, same mechanism as AE):

```
creative_core.c
  #include "cards/z/z_family.c"
      z_core.c
        z_seq.c
        z_fx.c
      zxr/zxr.c, z/z.c, zx/zx.c, zse/zse.c

cards/common/pcm.c
  #include "cards/z/z_pcm.c"
      zxr/zxr_pcm.c, z/z_pcm.c, zx/zx_pcm.c, zse/zse_pcm.c
```

`z_pcm.c` stays a `pcm.c` extension so it keeps access to the generic
`creative_xcap_*`, BDL and stream helpers; `z_core.c`/`z_seq.c`/`z_fx.c`
stay in the `creative_core.c` translation unit. This is the current
`zxr_core.c`/`zxr_pcm.c` arrangement, made family-wide.

The 94-line `cards/z/zxr/zxr_dsp.c` does not become a file of its own:
its policy moves into `z_core.c` (`z_dsp_load()`), built on three exported
generic helpers from `cards/common/dsp.c` (`creative_dsp_dspio_send()`,
`creative_dsp_fls_transfer()`, `creative_dsp_run_state()`) instead of the
private statics it uses today.

## 3. What moves, what stays card-only

Current ZxR sizes: `zxr_core.c` 2226, `zxr_pcm.c` 1208, `zxr_seq.c` 1682,
`zxr_outfx.c` 1080, `zxr_infx.c` 440, `zxr_dsp.c` 94 lines
(`wc -l cards/z/zxr/*`).

| Current code | Family home | Card-only remainder |
| --- | --- | --- |
| `zxr_read/write/chip_verb/codec_id`, `creative_zxr_hold_reset` | `z_core.c` (thin `z_verb`, `z_codec_id`, reset) | codec SSID expected value per card |
| `zxr_identify` | `z_core.c` `z_identify()` dispatch | `zxr_identify()`: 11020033 + DBpro 1102003f |
| DBpro present/wake/ready, hotplug counters | none; family calls board op `dbpro_ready` | all of it: `zxr_dbpro_present/ready` |
| DAC volume, Master volume/switch | `z_core.c` | none |
| Output select/apply/state machine | `z_core.c` using `struct z_card_desc` | relay/GPIO/DAC2PORT/pin values in `zxr.c` |
| Headphone gain/notify/jack sample | `z_core.c` control + card op | ACM 600 Ω relay and ACM jack in `zxr.c` |
| `zxr_direct_pin`, direct output select | `z_core.c` (`DIRECT` cap) | ACM-vs-RCA direct selection in `zxr.c` |
| `zxr_bringup`, `zxr_shutdown`, `zxr_hda_start` | `z_core.c` orchestration + card hooks | DBpro shutdown/mute extras |
| debugfs `state`/`jack`/`cmd` | `z_core.c` generic state + card `state_show` | main-pin and DBpro lists |
| `zxr_dsp.c` | `z_core.c` `z_dsp_load()` | alternate image/marker if a card differs |
| PCM open/close/hw_params/prepare/trigger/pointer, BDL retain/release, fence | `z_pcm.c` | none |
| What U Hear, 6-ch WUH, rate/channel rules | `z_pcm.c` | rate mask/profile per card |
| optical out PCM + passthrough + IEC958 | `z_pcm.c` framework | DBpro codec-2 setup and PCM 4/5 in `zxr_pcm.c` |
| DBpro capture descriptors | `z_pcm.c` xcap framework | `zxr_xcaps[]` and DBpro gating |
| init verbs, clocks, pin-config apply, prepare_codec, stream/SCP, remap, DSP ref, capture/mic, monitor, route primitives | `z_seq.c` | pin-config table, GPIO map, DBpro wake/line-in, ACM/RCA select |
| `zxr_outfx.c` (SBX, EQ, Scout, speaker setup, X-Bass) | `z_fx.c` | profile: default output/speaker config, 220 µs ZxR base delay |
| `zxr_infx.c` (NR, AEC, SVM, Voice Focus/Morphing, Mic EQ) | `z_fx.c` | availability/profile per card |
| `zxr.h` (`struct zxr_state`, enums) | `z.h` (`struct z_state`, `z_card_desc`, enums) | ZxR fields: DBpro counters, ACM/600 Ω, direct-on-ACM |

Rule for the split: a function moves to `cards/z/` only if its body is
card-independent apart from values that can be read from
`struct z_card_desc`. If it hard-codes a ZxR NID, GPIO value, relay order
or codec address, it stays in `cards/z/zxr/` and is reached through a
card hook.

## 4. Per-card tables

### 4.1 Identity and code

Sources: `creative_board_id.c:34-69`, `cards/z/zxr/zxr_core.c:14-16`,
`docs/zxr-v2/findings/02-inf-registry.md:86-95`.

| Card | PCI dev:subsys | Codec SSID | Board object | Code |
| --- | --- | --- | --- | --- |
| ZxR | `1102:0012` / `0033` | `11020033` (+ DBpro `1102003f`) | `creative_board_zxr` | `cards/z/zxr/` |
| Z | `1102:0012` / `0023`, `0024`, `0027` | `11020023/24/27` | `creative_board_z` | `cards/z/z/` |
| Zx | `1102:0012` / `0025` | `11020025` | `creative_board_zx` | `cards/z/zx/` |
| Z SE | `1102:0012` / `0028` | `11020028` | `creative_board_zse` | `cards/z/zse/` |
| Recon3D/OEM | `0012` / `0013..0018`, `F012` | `11020013..18` | not claimed (`OTHER`) | — |

Sources: `docs/dev/reverse/01-windows-packages.md` §§3.1–3.3, 7.1;
`creative_board_id.c:34-69`; `cards/z/zxr/zxr_core.c:14-16`.

PCI subsystem `0010` is **not** a Z card ID in the 2020 INF: it is a
legacy Recon3D label in 2014 and is not paired with a Z codec
(`01-windows-packages.md` §3.3 note). Leave it `OTHER`/refused; do not add
it to the Z board or the module `id_table`. The codec SSID remains the
final discriminator for any override-bound card.

### 4.2 Capabilities

`creative_board.caps` uses the generic `CREATIVE_CAP_*` vocabulary where it
describes hardware both families have. Z-only capabilities live in
`struct z_card` (`Z_CAP_*`) so they cannot accidentally gate AE code.

| Capability | ZxR | Z | Zx | Z SE | Evidence |
| --- | --- | --- | --- | --- | --- |
| `INPUTS` (mic, WUH) | yes | yes [?] | yes [?] | yes [?] | ZxR verified; Z family expected |
| `SURROUND` (5.1) | yes | yes [?] | yes [?] | yes [?] | 5.1 jacks on Z family |
| `SPK_SETUP` (levels/dist/redirect) | yes | yes [?] | yes [?] | yes [?] | `zxr_outfx.c` verified |
| `SBX` / `EQ_ALONE` | yes | yes [?] | yes [?] | yes [?] | Z-Series panel has SBX/EQ |
| `CV` (CrystalVoice/InFX) | yes | yes [?] | yes [?] | yes [?] | verify per card |
| `OPTICAL` | yes (DBpro) | yes (codec 1) | yes (codec 1) | yes (codec 1) | ZxR DBpro; Z INF pin map |
| `DIRECT` | yes | unknown [?] | unknown [?] | unknown [?] | only ZxR proven |
| `Z_CAP_DBPRO` | yes | no | no | no | DBpro codec `1102003f` |
| `Z_CAP_ACM` (jack/knob module) | yes | no | yes [?] | no | Zx panel/ACM; Z SE no ACM |
| `Z_CAP_600OHM` relay | yes | no [?] | yes [?] | no [?] | ZxR GPIO 1; verify others |
| `Z_CAP_OPTICAL_MAIN` (codec 1 S/PDIF) | no | yes [?] | yes [?] | yes [?] | Z pin block `0x0d/0x0e` |
| `Z_CAP_OPTICAL_DBPRO` (codec 2) | yes | no | no | no | DBpro only |
| `Z_CAP_WUH_6CH` | yes | yes [?] | yes [?] | yes [?] | ZxR 6-ch WUH verified |

Do **not** set `CREATIVE_CAP_HEAD_UNIT`, `CODEC2`, `ES9038`, `AE9_DIAG`,
`AE9_MIC` or `MIC_MON` on any Z board; those gate AE-9/AE-7 code.

### 4.3 Hardware deltas that drive the split

| Item | ZxR | Z / Zx / Z SE |
| --- | --- | --- |
| Front output | RCA on pin `0x0b` | 1/8" jacks, INF pin block `0x01017010…` (`02-inf-registry.md:253-256`); Z SE uses the Z map (`01-windows-packages.md` §7.2) |
| Headphone | ACM pin `0x10`, rear HP `0x0f` | card HP jack + Zx ACM |
| Rear/C-LFE | pins `0x11` / `0x10` | card 1/8" jacks, exact NIDs [?] |
| DAC map | `UseAltDACMapping=0`; DACs `0x02/0x03/0x04/0x06` | `UseAltDACMapping=1` on Z/Zx/Z SE (`02-inf-registry.md:226-227`) |
| Optical | DBpro codec 2, PCM 4/5 | main codec 1 S/PDIF, pins `0x0c/0x0d/0x0e` |
| Capture extras | DBpro optical/RCA + WUH | mic + WUH + main-codec optical in |
| Base delay | 220 µs C/Sub/Rear | 198 µs FrontLR on Z (`02-inf-registry.md:295`) |
| Volume clamp | none (`02-inf-registry.md:231-233`) | `-1 dB` `LineOutEx*_MaxVolume` on Z/Zx/Z SE |
| 600 Ω | GPIO 1 relay | verify per card; not on Z SE [?] |
| Firmware image | ZxR FLS image/marker in use | selector may choose another image for Z family (`01-windows-packages.md` §7.4) **[?]** |

Every **[?]** above is a gate: a card is not marked supported until the
corresponding test in §8 passes on that card.

## 5. Board layer and root

### 5.1 PCI IDs / selection

- Keep the module `id_table` as is for now: AE-9 (`0010:0071`), AE-7
  (`0010:0081`), ZxR (`0012:0033`) (`creative_core.c:273-277`).
- Z/Zx/Z SE are reached through `driver_override`/`new_id` until each card
  has its own acceptance run. Add a `z_family` module option (default 0):
  board lookup accepts a non-`0033` Z candidate only when `z_family=1`;
  otherwise it refuses with one line naming the opt-in, exactly like the
  AE-7 policy text in `creative_core.c:290-291`.
- When a card is promoted, add its `PCI_DEVICE_SUB` entry to the table
  (one commit per card), never a blanket `0012` entry.

### 5.2 Board kinds and objects

Add `CREATIVE_BOARD_ZFAMILY` to `enum creative_board_kind`
(`creative_board_id.c:20-27`) and classify all `0012` Z rows as it. Replace
`zxr_pci_match()`/`CREATIVE_BOARD_ZXR` with `z_pci_match()`/ZFAMILY.

```c
/* cards/common/creative_board.h */
enum creative_family { CREATIVE_FAMILY_AE, CREATIVE_FAMILY_Z };

struct creative_board {
    u16 subsys;
    const char *name;
    const char *driver_id;      /* "SB-ZxR", "SB-Z", ... for card->driver */
    u32 caps;                   /* generic caps only */
    u16 bar2_id;
    enum creative_family family;
    const struct creative_board_ops *ops;
};
```

Per-card objects (one per directory; all in the Z family):

| Board | `name` | `driver_id` | `family` | `ops` |
| --- | --- | --- | --- | --- |
| `creative_board_zxr` | Sound Blaster ZxR | `SB-ZxR` | Z | `z_zxr_ops` |
| `creative_board_z` | Sound Blaster Z | `SB-Z` | Z | `z_ops` |
| `creative_board_zx` | Sound Blaster Zx | `SB-Zx` | Z | `zx_ops` |
| `creative_board_zse` | Sound Blaster Z SE | `SB-ZSE` | Z | `zse_ops` |

The ops tables are deliberately small: shared slots point at family
functions in `z_core.c`/`z_pcm.c`/`z_fx.c`; only the differing hooks point
into the card file. A card file never defines another card's hook.

### 5.3 Ops to add

Existing slots reused: `pcm_init`, `controls_add`, `state_show`, `quiesce`,
`probe_done`, `unsol`, `rirb_irq`, `cancel_works`, `streams_down`.

New slots needed by the root/Z family:

| Op | Called from | Z implementation |
| --- | --- | --- |
| `bringup` | `creative_probe()` after BAR mapping | `z_bringup()` family; card `identify`/`pin_configs` |
| `shutdown` | remove/suspend/reboot | `z_shutdown()` + card hook |
| `add_playback_controls` | probe before `snd_card_register` | family + card extras |
| `debugfs_init` | probe after register | family, card state/pins |
| `irq_streams` | `creative_irq_handler()` | Z stream-bit map per card |
| `suspend` / `resume` | `creative_suspend`/`creative_resume_work` | `z_shutdown` / `z_bringup` |
| `release` | remove after shutdown | release retained DMA |
| `xcap_desc` / `xcap_idx_for_device` | `cards/common/pcm.c` | Z descriptors/slot map, AE defaults otherwise |
| `spdif_cad` / `spdif_stream_idx` | generic S/PDIF helpers | codec 1 or 2, stream descriptor per card |
| `dbpro_ready` | Z capture prepare | ZxR only; NULL means no DBpro |

`creative_board_lookup()` (`creative_core.c:308-380`) gets a ZFAMILY case
with the BAR checks already used for ZxR (`BAR0 >= 0x4000`, `BAR2 >= 0x4000`,
both `IORESOURCE_MEM`).

### 5.4 Root diff (goal: no card names)

Remove every `creative_is_zxr()` branch from `creative_core.c`
(current sites: 3977, 4041, 4048, 4064, 4077, 4081, 4117, 4142, 4153,
4188, 4239, 4251, 4262, 4333, 4473, 4514, 4554, 4586). Replace with:

| Root site | New rule |
| --- | --- |
| probe board assignment | `creative_board_z_family` for ZFAMILY, concrete card set by `z_identify()` |
| bring-up | `CREATIVE_CALL(bringup)` or `creative_hw_bringup_retry` |
| DSP-ready check | `chip->dsp_done`; Z bring-up sets it; add `CREATIVE_CAP_NO_HS` or board flag if needed |
| `card->driver` | `board->driver_id` |
| controls | `add_controls` op, else AE `ae_controls_add` |
| IRQ | `irq_streams` op for Z bits; common playback/RIRB stays generic |
| debugfs | `debugfs_init` op, else generic AE debugfs |
| remove/suspend/resume/reboot | `release`/`shutdown`/`suspend`/`resume` ops |
| PCM init | `creative_pcm_init()` calls `pcm_init` op; drop the `creative_is_zxr` base assignment |
| xcap/optical | board ops, not `ZXR_XCAP_*` constants in `cards/common/pcm.c` |
| `creative_spdif_*` strictness | board flag `strict_verbs` instead of `creative_is_zxr()` |
| AE-only cap checks | `INPUTS`/`ES9038`/`SBX`/`CV` control additions stay inside the `family == AE` branch; a Z board must never reach `ae_controls_add`, `mic_boost_control` or `ae_cv_controls_add` |

`struct creative_chip` replaces `struct zxr_state zxr` with
`struct z_state z`; `cards/common/creative.h` includes `cards/z/z.h`.
Remove the ZxR prototypes from `creative.h`; `z.h` owns them.

## 6. Generic reuse / AE-only

### 6.1 Already generic — do not duplicate

| Area | Path | Use in Z |
| --- | --- | --- |
| CORB/RIRB, verb send, timeouts, hang detection | `cards/common/corb.c` | all Z verbs |
| DSP SCP, chipio, DMA, FLS transfer | `cards/common/dsp.c` | firmware, effects, routes |
| PCM DMA/BDL, tracking, xcap, optical controls, IEC958 | `cards/common/pcm.c` | `z_pcm.c` builds on it |
| Sequence/run helpers, power-down, SPDIF verbs | `cards/common/seq.c`, `seq_run.c` | Z start-up/teardown |
| Board identity, bars, chip state, caps/ops | `creative_board_id.c`, `creative_board.h`, `creative.h` | all cards |
| IRQ, dead/gone, DMA dump/quiesce, sense | `creative_core.c`, `cards/common/pcm.c` | Z IRQ/suspend |

Specific functions that must not be reimplemented in `cards/z/`:
`creative_corb_send_verb_sync`, `creative_dsp_chipio_read/write`,
`creative_dsp_prepare`, `dspxfr_image`, `creative_scp_send`,
`creative_pcm_track`, `creative_xcap_new_device`, `creative_xcap_irq`,
`creative_spdif_add_controls`, `creative_opt_new`, `creative_bdl_*`,
`creative_dma_size`, `creative_dead`, `creative_dma_dump/quiesce`.

### 6.2 AE-only — must not leak into Z

- Head unit / ACM UART: `cards/ae/ae9/ae9_i2c.c`, `ae9_core.c` (display,
  health, phantom), `ae9_out.c`, `ae9_post.c`, `ae9_tail.c`,
  `ae9_bringup.c`.
- AE effects: `cards/ae/ae_fx.c`, `ae_cv.c`, `ae_mic.c`, `ae_tail.c`,
  `ae_tail_data.c`, `ae_state.c`, `ae_dispatch.c`; `cards/ae/ae7/*`.
- AE controls/caps: `ae_controls_add`, `ae_cv_controls_add`,
  `creative_fx_*`, `dac_filters[]`, DSD/384 kHz, headphone profiles.
- Any `CREATIVE_CAP_HEAD_UNIT/CODEC2/ES9038/AE9_DIAG/AE9_MIC/MIC_MON` on a
  Z board; any `ae9_`/`ae7_` symbol in a Z file.
- `cards/common/` must not gain a Z NID/GPIO/SSID constant. If a helper
  needs a Z value, it comes through a board/family op.

## 7. Milestones (in order)

Each milestone ends with a green build, `modinfo`/`dmesg` check and the
existing ZxR acceptance baseline (no regression). A card is marked
supported only when its own hardware run is PASS.

### M1 — Bring-up / probe

Work: board kinds/objects/descriptors; `z_family_detect()`; `z_bringup`
(reset → CORB → codec identify → clocks → firmware → pin config → routes);
opt-in `z_family`; root ops conversion; ZxR behavior unchanged.

Acceptance:
- ZxR: current acceptance baseline still PASS; `dmesg` shows the same
  `ZxR: main codec confirmed` / DSP ready lines.
- New card (override + `z_family=1`): `dmesg` shows card name, codec SSID,
  `DSP ready`; `aplay -l` and `/proc/asound/cards` show the card; `amixer
  scontrols` is non-empty; 3 consecutive reloads succeed.
- Wrong codec (`11020033` on a Z heap, `11020023` on ZxR): one clear
  refusal, no partial card, no AE controls registered.

### M2 — PCM

Work: shared `z_pcm.c` engine; per-card rate/channel masks; PCM 0 stereo,
6-ch 5.1, Direct PCM when `CREATIVE_CAP_DIRECT`, WUH; BDL/retain/release,
xrun, close/reopen. Card files add DBpro/optical devices only.

Acceptance:
- `aplay` at every advertised rate/format; `/proc/asound/<card>/pcm0p/
  sub0/hw_params` matches; 5.1 `speaker-test -c 6` maps FL/FR/FC/LFE/RL/RR.
- 100 open/close cycles without BDL leak (`debugfs state`, `bdl_leaks`).
- Unsupported rate returns `-EINVAL`; no hang; capture and playback can run
  together where the card has both.

### M3 — Output / volume

Work: Master Playback Volume/Switch (DAC amp), `Output Select`,
Direct output when supported, card relay/GPIO/DAC2PORT/pin hooks, headphone
jack sense, 600 Ω only on `Z_CAP_600OHM`, defaults in `z_card`.

Acceptance:
- Every output switch while playing completes without a stuck stream; app
  sees XRUN and can reopen (ZxR `tests/zxr-v4-direct-exit.sh` behavior).
- Volume steps and mute match the card profile; mute is real DAC mute;
  state survives output switches; no pop/DC on switch.
- `Headphone Jack` read-only and debounced on cards with the jack;
  `ACM 600 Ohm Gain` exists only on `Z_CAP_600OHM` cards.

### M4 — Mixer

Work: complete per-card control set; family control names; `Speaker Config`,
levels, distances, polarity, bass redirect/full-range, Mic Gain; no AE
names; no duplicate names.

Acceptance:
- `amixer scontrols` equals the card's golden list (new test); every
  control `get` and `set` succeeds and reads back; no `-EINVAL`.
- `alsactl store/restore` round-trips; SBC enumerates the same features.
- No `Head Unit *`, `DAC Filter`, `Line Out Virtualization`, `Direct Mode
  Switch` on a Z card.

### M5 — Effects / EQ

Work: `z_fx.c` outfx/infx: SBX switches/levels, 10-band EQ + presets,
Scout, speaker EQ bypass, InFX (NR/AEC/SVM/Focus/Morphing), Mic EQ.
Per-card availability/defaults in `z_card`.

Acceptance:
- SBX/EQ/Scout audible in a loopback; EQ preset list exact; values read
  back; DSP stays up after rapid toggles (100 cycles).
- Mic EQ bands sweep -12/+12 dB without a card hang; unavailable effects
  absent (no dead controls).
- Fresh defaults match Windows/SBC for that card or are documented as a
  deliberate Linux default.

### M6 — Capture

Work: mic ADC 0x07, WUH ADC 0x0a (stereo/6-ch), main-codec optical in on
Z/Zx/Z SE, DBpro optical/RCA in on ZxR, line-in where present; wake/absent
handling; `-ENODEV` clean.

Acceptance:
- `arecord` at each advertised rate/device; channel identity verified by
  loopback; simultaneous mic + WUH works where hardware allows.
- Absent DBpro: PCM 3/6 not registered on ZxR (or `-ENODEV` prepare),
  no verb storm, no card hang. Cards without DBpro never expose PCM 3/6.
- Hotplug/wake of DBpro works after resume/reload (ZxR).

### M7 — Optical / DDL

Work: optical out PCM + passthrough on the card's codec (1 for Z family,
2 for ZxR DBpro), IEC958 controls, mirror, non-audio bit, DDL bridge and
per-card ALSA device map.

Acceptance:
- Receiver locks at 44.1/48/88.2/96 kHz; PCM stereo works; AC-3/DTS
  passthrough decodes; non-audio bit set only for passthrough.
- Stopping the stream leaves no stale S/PDIF binding; mirror off/on works.
- DDL bridge selects the right card/PCM via udev/ACP profile; 5.1 encode
  works if the card/SBC supports it (otherwise documented as 2.0).

### M8 — Suspend / reload

Work: ops `suspend`/`resume`/`shutdown`/`release`; retained DMA release;
firmware reload; card state restore (output, volume, mute, effects, jack).

Acceptance:
- 10 suspend/resume cycles + 10 module reloads + warm reboot: M2–M7 smoke
  tests pass after each; no leaked BDL/DMA; no IRQ storm; `dmesg` clean.
- ZxR with DBpro present/asleep/absent; Z/Zx/Z SE without DBpro.

### M9 — Tests / docs / packaging

Work: new family tests and per-card golden data; parameterize
`tests/zxr-acceptance.sh`/`tests/zxr-testsuite.sh` by card; SBC/AudioMon
models and unit tests; `docs/cards/*.md`, `docs/ZXR.md`, `docs/OPTIONS.md`;
udev/ACP/PipeWire profiles and packaging for Z/Zx/Z SE.

Acceptance:
- Full matrix: ZxR baseline unchanged (REFACTOR-PLAN §4.7 target:
  287 PASS / 0 FAIL, SBC 612, AudioMon 149); Z, Zx, Z SE runs PASS or
  SKIP-with-reason on absent hardware, 0 FAIL.
- `tests/z-family-smoke.sh` passes on every card; docs status table
  updated from "pending" only for cards actually run.

## 8. Test plan

### 8.1 Existing tests

| Test | Applies to | Use |
| --- | --- | --- |
| `tests/zxr-acceptance.sh` | ZxR | baseline runner; parameterize `CARD_ID` later |
| `tests/zxr-testsuite.sh` | ZxR | main hardware suite; clone per card |
| `tests/zxr-v2-codec.sh` | all | codec defaults; expected values per card |
| `tests/zxr-v2-output.sh` | all with output select | output/pin checks |
| `tests/zxr-v3-latency.sh` | all | period/buffer range |
| `tests/zxr-v3-wuh.sh` | all | What U Hear, 2/6 ch |
| `tests/zxr-v4-controls.sh` | all | controls; golden list per card |
| `tests/zxr-v4-direct-exit.sh` | `CREATIVE_CAP_DIRECT` only | direct switch during playback |
| `tests/zxr-v4-jack.sh` | ZxR/Zx (ACM) | jack sense |
| `tests/zxr-v6-miceq.sh` | cards with `CV` | mic EQ |
| `tests/zxr-v6-pol.sh` | 5.1 cards | polarity/center EQ/PMR1 |
| `tests/zxr-v8-master.sh` | all | master volume/switch |
| `tests/zxr-v8-dbpro-rates.sh`, `zxr-dbpro-test.sh` | ZxR + DBpro only | DBpro rates/hotplug |
| `tests/zxr-51ch-test.py`, `loopback.py`, `linegain.py`, `micmon`, `spk-*` | per feature | loopback/levels/speakers |
| `tests/zxr-ddl-encode.py` | cards with optical/DDL | offline encode |
| SBC `python3 -m unittest discover -s tests` | all | 612 tests baseline |
| AudioMon unit suite | all | 149 tests baseline |

### 8.2 New tests

| Test | Asserts | Hardware |
| --- | --- | --- |
| `tests/z-family-probe.sh` | PCI/subsys → board → codec SSID → name/caps; refusal for unknown; no AE controls | each card |
| `tests/z-family-pcm.sh` | per-card device map, rates, formats, 2/6 ch, reopen | each card |
| `tests/z-family-controls.sh` | golden `scontrols` per card; get/set all; no duplicates/AE names | each card |
| `tests/z-family-output.sh` | output select, volume/mute, jack, 600 Ω gating, defaults | each card + headphones |
| `tests/z-family-capture.sh` | mic/WUH/optical/line-in, absence paths, simultaneous capture | each card + sources |
| `tests/z-family-optical.sh` | optical out/passthrough/IEC958/mirror | each card + receiver/loopback |
| `tests/z-family-suspend.sh` | 10× suspend/resume/reload/reboot, state restore, no leaks | each card |
| `tests/z-family-negative.sh` | no DBpro ⇒ no DBpro capture devices; no ACM ⇒ no 600 Ω; no Direct ⇒ no Direct PCM | Z/Z SE + ZxR without DBpro |
| SBC/AudioMon model tests | device map and feature flags per Z card | CI only |

### 8.3 Hardware needed

| Card | Card unit | Accessories |
| --- | --- | --- |
| ZxR | ZxR + DBpro | optical loopback + receiver, 5.1 analog loop/speakers, mic, 600 Ω headphones |
| Z | Z | 5.1 speakers/loopback, optical loopback + receiver, mic, headphones |
| Zx | Zx + ACM module | same as Z, plus ACM jack/knob test |
| Z SE | Z SE | same as Z |
| All | test host with kernel headers | SBC and AudioMon checkouts, `alsa-utils`, `ffmpeg` for DDL |

No QEMU or Windows VM is used by this workstream; Windows traces come from
workstreams 01–04 and the existing `docs/zxr-v2/` captures.

## 9. Risks and unknowns

| Risk / unknown | Impact | Mitigation |
| --- | --- | --- |
| Z/Zx/Z SE pin maps, DAC map, jack/relay, Direct support not captured | wrong output or hang | keep **[?]** card data out of release; M1 read-only captures first; mute pins before any write |
| PCI subsys `0010` is a legacy Recon3D label | wrong card bound | refuse it; do not map it to a Z board or id_table entry; codec SSID is the discriminator for override-bound cards |
| Root de-special-casing regresses ZxR | high | pure-move commits, ZxR acceptance after each; no behavior changes in M1 |
| `ctefx.bin` / marker compatibility on Z family | no DSP/audio | workstream 01 finds a per-card FLS image selector in `ctHda.sys` (§7.4); A/B the Z images vs `ctefx.bin`, keep a card op for image/marker, keep the verified ZxR path unchanged |
| Optical on codec 1 vs 2 and stream descriptor | no optical/DDL | `spdif_cad`/`spdif_stream_idx` ops; per-card test before enabling PCM |
| 5.1 rates/default speaker config differ from ZxR | wrong speed/silence | restrict to verified rates; per-card defaults; `MultichannelBasicRatesOnly` hint in `02-inf-registry.md:295` |
| DDL bridge and SBC assume ZxR device numbers | DDL/SBC mismatch | per-card ALSA map/udev/ACP profile; SBC model tests |
| Test scripts hardcode `ZxR` | false PASS/SKIP | parameterize card id/subsys; add `--card` |
| Missing workstreams 02–04 | unverified data | dependencies table in §0; no card promoted without them |
| Control-name collisions / ALSA id | SBC/alsamixer confusion | golden control test; `driver_id` and card name per board |

## 10. First three commits

1. **`z: add the family contract and card descriptors (no binding)`**
   Add `cards/z/z.h`, `z_family.c` skeleton, and
   `cards/z/{z,zx,zse}/...` descriptor tables for Z/Zx/Z SE; add
   `z_family_detect()` but do not call it. Build only; ZxR unchanged.
2. **`board: route the Z family through creative_board_ops`**
   Add `CREATIVE_BOARD_ZFAMILY`, `creative_family`, `driver_id`, the new
   ops slots, `z_family` opt-in and board lookup. Convert the root
   `creative_is_zxr()` sites to ops; ZxR behavior must be identical.
   Gate: build + ZxR acceptance baseline.
3. **`z: split ZxR into family z_core/z_pcm/z_seq/z_fx + zxr card`**
   Mechanical extraction of the shared functions listed in §3; ZxR card
   keeps DBpro, ACM/600 Ω, RCA pins, pin configs and debugfs extras.
   Gate: build + ZxR acceptance baseline (287 PASS / 0 FAIL, SBC 612,
   AudioMon 149). Split by file in review if needed, with a build after
   each file.

After commit 3 the family contract is stable; each new card then lands as
`descriptor + M1–M8 hardware runs + M9 promotion`, one commit series per
card.

## 11. Claim sources

- Family rule and target names: `docs/dev/reverse/README.md`.
- Board layer and naming: `docs/dev/REFACTOR-PLAN.md` §§1–4, 8–9.
- Current Z root special-casing: `creative_core.c:303-380, 3887-4154,
  4200-4600` (`grep -n creative_is_zxr creative_core.c`).
- Current ZxR board: `cards/z/zxr/zxr_core.c:2218-2226`.
- ZxR codec/DBpro IDs: `cards/z/zxr/zxr_core.c:14-16`.
- Z PCI/codec table and Z SE defaults:
  `docs/dev/reverse/01-windows-packages.md` §§3.1–3.3, 7.1–7.2.
- Z INF matrix, DAC mapping, pin contrasts, delays, clamps:
  `docs/zxr-v2/findings/02-inf-registry.md:86-95, 218-300`.
- ZxR PCM devices/rates: `docs/zxr-v2/findings/08-gap-matrix.md:135-145`,
  `docs/ZXR.md:9-16`.
- Generic xcap/PCM hooks: `cards/common/pcm.c:2982-3060, 3838-3905`.
- Board ops: `cards/common/creative_board.h:70-131`.
- Unity include points: `Makefile`,
  `cards/z/z_family.c`, `cards/common/{pcm,dsp,seq,seq_run}.c` bottom
  includes (`grep -n '#include "cards' cards/common/*.c`).
- Test baseline: `docs/dev/REFACTOR-PLAN.md` §4.7; test inventory:
  `ls tests/`, `tests/README-acceptance.md`.
