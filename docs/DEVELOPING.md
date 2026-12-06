# Developing

How the driver is built and where its knowledge comes from. Back to the
[README](../README.md). Building and testing a change:
[INSTALL-FROM-SOURCE.md](INSTALL-FROM-SOURCE.md#testing-a-new-build).

## Where this comes from

The driver replays what Creative's Windows driver does, recorded from a
Windows VM with the card passed through (VFIO). The capture data, analysis
and decode tools live in the development repository; the
`cards/common/seq.c` and `cards/common/seq_run.c` here hold everything the
driver uses from them, as code. Creative's Windows driver files are
not included, and none of its code is. Each source file names what it
adapted, with the original copyright notices.

## Source layout

The tree is a unity build. The root keeps only the module entry/probe and
card selection; the generic engine lives under `cards/common/`, each family
under `cards/<family>/`, and each card under `cards/<family>/<card>/`.

| Path | Purpose |
| --- | --- |
| `creative_core.c` | module entry, PCI probe/remove, bring-up, IRQ, debugfs |
| `creative_board_id.c` | PCI/subsystem identification and card selection |
| `cards/common/` | generic engine: `corb.c`, `pcm.c`, `dsp.c`, `seq.c`, `seq_run.c`, `creative.h`, `creative_board.h`, `creative_seq.h`, `ca0132_regs.h` |
| `cards/ae/` | AE family (AE-9 + AE-7): `ae.h`, `ae_fx.c`, `ae_cv.c`, `ae_mic.c`, `ae_state.c`, `ae_dispatch.c`, `ae_tail.c`, `ae_tail_data.c`, `ae_family.c`, `ae_core_family.c` |
| `cards/ae/ae9/` | AE-9 only: `ae9_core.c`, `ae9_bringup.c`, `ae9_post.c`, `ae9_out.c`, `ae9_tail.c`, `ae9_i2c.c`, `ae9.h` |
| `cards/ae/ae7/` | AE-7 only: `ae7_core.c`, `ae7_fx.c`, `ae7_pcm.c`, `ae7_run.c`, `ae7_seq.c`, `ae7.h`, `ae7_state.h` |
| `cards/z/` | Z family: `z_family.c` (include order), `z_cards.c`, `z.h`, and the shared `z_core.c`, `z_pcm.c`, `z_seq.c`, `z_fx.c`, `z_dsp.c` for ZxR / Z / Zx / Z SE |
| `cards/z/zxr/` | ZxR only: `zxr_core.c`, `zxr_pcm.c`, `zxr_seq.c`, `zxr_data.c`, `zxr.h`. C2-C4 moved the per-card FX/DSP code to `z_dsp.c`/`z_fx.c` and R3 moved the ZxR data to `zxr_data.c` |
| `cards/z/z/` | Z / Zx / Z SE family quirks (scaffolding): `z.c`, `z_route.c` |
| `cards/z/zse/` | Z SE probe skeleton (scaffolding): `zse.c`; `cards/z/zx/` is still planned |
| `docs/cards/` | per-card user documentation |
| `docs/dev/reverse/` | Z-family reverse-engineering workstreams |
| `config/`, `scripts/`, `packaging/` | boot wiring, helper scripts and packages |

## Test builds

`make AE9_TEST=1` builds a test version of the driver with five
fault-injection options for exercising its error paths: `dsp_fail_inject`,
`hung_inject`, `scp_full_inject`, `rirb_inject` and `rirb_inject_us`
(described in [OPTIONS.md](OPTIONS.md#test-hooks-test-builds-only)). Each
acts only with `debug=1` or more. Since 0.13.0 a test build also has two
AE-7 test options, `ae7_test` (the test kits' narrower levels) and
`ae7_lanes` (the Rear and C/Sub channel map), described in the same
section. A release build (a plain `make`, DKMS, the packages) has none of
these options nor their code (since 0.12.15; the AE-7's since 0.13.0):
`modinfo -p` lists 22 options there (with 0.13.0's `ae7`), 29 in a test
build.
