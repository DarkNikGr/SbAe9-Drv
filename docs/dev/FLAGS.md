# Module parameters / build flags — inventory (2026-12-06)

Every parameter the driver exposes today, with its default, permissions and
recommendation. `0444` = load-time only; `0644` = writable at runtime;
`module_param_cb` = custom get/set.

## A. User-facing / documented — keep

| Flag | Type / perm | Default | What it does |
| --- | --- | --- | --- |
| `surround` | uint 0644 | `1` | Offer 6-channel playback and the 4.0/4.1/5.1 speaker configs; 0 = stereo only. |
| `pcm_rates` | uint 0644 | `2` | Playback rates: 0 = 48k only, 1 = 48/96/192/384k, 2 = also 44.1/88.2/176.4k. |
| `pcm_bits` | uint 0644 | `24` | Playback bits sent to the card (24 or 32); also `PCM Bit Depth`. |
| `cap_bits` | uint 0644 | `24` | Recording bits (24 or 32); also `Capture Bit Depth`. |
| `pcm_dsd` | bool 0644 | `1` | Native DSD64 on playback device 0 (Direct, RCA/headphones). |
| `pcm_periods` | uint 0644 | `8` | Maximum playback periods per buffer (2–32). |
| `optical_mirror` | bool 0644 | `0` | Optical out mirrors the main stream while the optical PCM is idle; also `Optical Out Mirror Switch`. |
| `spdif_out` | bool 0644 | `1` | Optical output on; also `Optical Out Playback Switch`. |
| `hu_auto_switch` | bool 0444 | `0` | Start with `Head Unit Auto Switch` on (3.5 mm jack follows headphones/speakers). |
| `mic_boost_30` | bool 0444 | `0` | Offer the mic amp's +30 dB step (Windows stops at +20 dB). |
| `hp_custom` | string 0644 | empty | Up to four custom headphone profiles (`KEY=Name;...`). |
| `zxr_winfw` | bool 0444 | `0` | ZxR: load the Windows `ctHda.sys` image + 432-byte overlay (opt-in). |
| `zxr_winfw_abi` | bool 0444 | `1` | With `zxr_winfw=1`, run the Windows boot/stream ABI steps. |

## B. Platform / compatibility workarounds — keep

| Flag | Type / perm | Default | What it does |
| --- | --- | --- | --- |
| `bus_reset` | int 0444 | `-1` | Secondary bus reset at probe; -1 auto (on behind every bridge). |
| `posted_flush` | int 0444 | `-1` | Read back after every MMIO write; -1 auto (ASMedia bridge). |
| `ring_order` | int 0444 | `-1` | CORB start order; -1 auto (Windows order behind ASMedia). |
| `dma_pad` | int 0444 | `-1` | Spare KB after each DMA buffer; -1 auto (64 behind ASMedia). |
| `acm_heartbeat_ms` | uint 0444 | `500` | Head-unit heartbeat poll interval (0 = off). |
| `dac_start_skip` | bool 0644 | `1` | Skip redundant DAC start commands when rate/output are unchanged. |
| `surround_ports` | uint[4] 0644 | `0x50,0x51,0x60,0x61` | DSP router targets for C/LFE/RL/RR; expert override. |

## C. Debug — keep, but tighten

| Flag | Type / perm | Default | What it does | Recommendation |
| --- | --- | --- | --- | --- |
| `debug` | uint 0644 | `0` | Log detail (0 normal, 1 verbose, 2 raw head-unit state). | **Keep** (main diagnostic switch). |
| `verb_log` | uint 0444 | `0` | Number of verbs/responses kept in debugfs `verblog`. | **Keep**, debug-only. |
| `mmio_log` | uint 0444 | `0` | Also log BAR0/BAR2 accesses (needs `verb_log`). | **Fold into `verb_log` level** or remove. |
| `zxr_dsp_volume` | bool 0644 | `0` | Route Master through DSP `0x32` like Windows (A/B option). | **Decide**: keep as documented opt-in, or remove now that DAC/DSP paths are proven equivalent. |

## D. Test-only (`make AE9_TEST=1`) — keep out of release

| Flag | Type / perm | Default | What it does |
| --- | --- | --- | --- |
| `ae7_test` | int 0444 | `0` | AE-7 test level (identify / stereo / 6ch). |
| `ae7_lanes` | u8[6] 0644 | `e0,e1,e4,e5,e2,e3` | AE-7 DSP lane mapping. |
| `rirb_inject` | uint 0644 | `0` | Hide every Nth RIRB entry (late-entry test). |
| `rirb_inject_us` | uint 0644 | `300` | How long `rirb_inject` hides it. |
| `hung_inject` | uint 0644 | `0` | Count the next N commands as timed out (card-stop test). |
| `dsp_fail_inject` | uint 0644 | `0` | Fail the next DSP download/handshake once. |
| `scp_full_inject` | uint 0644 | `0` | Treat every Nth DSP word as `queue full` once. |

These are already compiled out of a release build by `#ifdef AE9_TEST`.

## E. Build flags

| Flag | Where | Meaning |
| --- | --- | --- |
| `AE9_TEST=1` | `make` | Includes the test hooks above and the fault-injection code. |
| `AE9_HAVE_HRTIMER_SETUP` | auto (`Makefile`) | Kernel has `hrtimer_setup()` (6.13+/backport). |

## Recommendation summary

* **Keep** A + B.
* **Keep** `debug` + `verb_log`; fold/remove `mmio_log`.
* **Removed 2026-12-06:** `zxr_d0_wait`, `zxr_volume_debug`.
* **Decide** `zxr_dsp_volume` (functional Windows-path option vs. closed A/B).
* **Keep test-only** D under `AE9_TEST`; never in release.

Removal is gated on `grep` proving no release reader and on the acceptance
suite; a flag still written by a config/udev file stays.
