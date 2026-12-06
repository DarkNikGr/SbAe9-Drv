# 3xHelix review fixes — work log (2026-12-07)

Scope per user: all 25 findings, applied to the driver in BOTH the
`zxr-final` branch and the `sb-refactor` tree, plus the SBC and AudioMon
repos.

## Branches / worktrees

| Worktree | Branch | Content |
|---|---|---|
| `/tmp/opencode/fix-sb-zxr` | `fix/sb-zxr` | DONE + MERGED 2580b55: sb-refactor driver 1–9 (9 commits; finding 8 n/a, winfw removed) |
| `/tmp/opencode/fix-sb-shared` | `fix/sb-shared` | DONE: sb-refactor shared/install, 10–17 (7a506ec, 9ae809c, 41aa89d, 326d7d3, 88c9170, 05a134a, dfc6b70) |
| `/tmp/opencode/fix-zk-zxr` | `fix/zk-zxr` | DONE: zxr-final branch driver 1–9 (7411392, 33f79d1, e9729f3, 4dcf624, f42a7f5, 7c9e5a8, e6d7fe1, e21a902, 6df0969) |
| `/tmp/opencode/fix-zk-shared` | `fix/zk-shared` | DONE + review follow-ups (0539b4f, cc74ca0, df0e16d, 28d4e2c); to merge on 194d6fa base |
| `/home/darknik/work/sbc` | `zxr-final` | DONE: SBC 18–23 (a7ab72f, af55b57, 7073e66, e9de54e, 87de558, 5e66416; 625 tests OK) |
| `/home/darknik/work/audiomon` | `zxr-final` | DONE: AudioMon 24–25 (94114ef, 158 tests) |

## Finding map

1. Direct relay never re-driven on Direct→Speakers/Headphones.
2. Master Playback Switch does not mute Direct.
3. Direct entry trusts a failed previous output.
4. Speaker EQ sent on Headphones.
5. Default-on untraced writes (PMR1, GPIO4, polarity, Port D, full-range).
6. `reneg_runtime` never cleared on success.
7. Direct Output put returns -EBUSY outside Direct.
8. winfw DMA channel / 0x18b008 read failure.
9. Nits (Mic Monitor error, numids, Headphone Jack notify/sleep, changelog).
10. `CREATIVE_CAP_BDL_MAX` 64 applied to AE-9/AE-7.
11. `MODULE_FIRMWARE` winfw entries warn AE users.
12. `install_copy` subshell loses TOUCHED / leaves .bak / rollback gap.
13. Firmware check misses `.bin.xz`/`.zst` and `/lib/firmware/updates`.
14. `ae0-zxr-override.conf` ordering loses AE-7 0x0081.
15. dracut/initramfs handling on non-dracut distros; unsafe `--remove`.
16. DDL bridge tmp dir and `--stop` PID checks.
17. Manifest 0600, restore-stock-audio ZxR files, BDF vs ID binding.
18. AC-3/DTS profile switch on AE-9 / race / no restore.
19. AC-3/DTS in Direct kills the sink.
20. SBX profiles snapshot mic/bass on every card.
21. Recording page Phantom label row mismatch.
22. ctl output toggle in Direct ignores shown_output().
23. ddl.status() on GUI thread; hard-coded path.
24. AudioMon held="" branch can fire ONE-SIDED wrongly.
25. AudioMon watches a control the ZxR lacks.

## Verification plan

- Driver: build 0 new warnings, naming audit PASS, merge fix branches, then
  a host A/B on the ZxR (original vs fixed) for relay/mute/EQ behavior.
- SBC/AudioMon: full test suites, focused regression tests.
- VM: no PCI passthrough setup found (IOMMU groups exist, but no VFIO bind
  and no VM image), so hardware behavior is verified on the host rig.

## Landing record

### Driver — sb-refactor (merged, pushed `f368ba0`)
Findings 1–17. Merge commits: `2580b55` (1–9), `f368ba0` (10–17),
plus `d06da80` (reneg_runtime order). Verification: `make -j4` 0 warnings,
naming audit PASS (10/10), card invariants PASS (21/21), family software
suite 4 PASS/4 SKIP, read-only acceptance 89 PASS/0 FAIL/6 SKIP.
New module loaded for hardware testing: srcversion `29790B8C2BFB00B4A49749E`,
74 controls.

### Driver — zxr-final branch (merged, pushed `5dace2b`)
Findings 1–17 adapted to the pre-refactor layout, plus the review
follow-ups (Direct pin ownership, jack locking, numids, DMA channel release,
bridge/firmware/--check). `make -j4 W=1` clean except the documented
pre-existing `creative_ae9_core.c` warning.

### SBC (pushed `89db0b6`)
Findings 18–23 plus the independent-review must-fix (single stop/restore
path, switch race, exact target profile, startup reconciliation, DDL
timeout/error/stale status). `python3 -m unittest discover -s tests -q`:
640 tests OK.

### AudioMon (pushed `47075f8`)
Findings 24–25 plus review follow-ups. The ZxR really exposes
`Voice Morphing Capture Switch` and `Voice Morphing Preset Capture Enum`
(verified live); only `Voice Morphing Capture Enum` is AE-9-only.
160 tests OK.

### Independent reviews
`01ad` (shared/install), `01ae` (SBC), `01af` (driver 1–9), `01ag`
(AudioMon); all must-fix items landed. `01ac` is the host A/B harness.

### Hardware-only checks still open
- Direct relay re-drive and audible routing on Direct transitions.
- Master switch silences both Direct pins (ACM and front RCA).
- Speaker EQ no longer affects headphones.
- 600 Ohm toggle while Direct is muted.
- Jack notification without the old mutex stall.
- Live numids on a card registered by the fixed build.
- Real encoder stop/restore timing and DDL bridge timeouts.

## Host A/B result (2026-12-07, ZxR on the real rig)

Fixed build `sb-refactor` @ `f368ba0`, module srcversion
`29790B8C2BFB00B4A49749E`, 74 controls.

- Hardware acceptance: **296 PASS / 0 FAIL / 16 SKIP** (12/12 steps).
- `tests/zxr-ab-direct.sh --run` (root, tracefs kprobes):
  **PASS=37 FAIL=0 INFO=3**
  - A Direct(Speakers) -> Headphones: `z_gpio_command 0x002,0x103,0x105`.
  - B Direct(Headphones) -> Speakers: `z_gpio_command 0x005,0x103,0x102`.
  - C Master off in Direct: pin `ctl 0x000000c0 -> 0x00000000`, reopened to
    `0x000000c0` on unmute.
  - D Speaker EQ on Headphones: **0** `0x96/0x1f` SET headers.
- Mixer state restored and digest verified after every step.

Original build `sb-refactor` @ `8ccded3` (before 1-9), srcversion
`2225EF9B95AD76B3D3075A1`:

- C confirms the reviewer: Direct pin was parked but **not reopened** on
  Master unmute (`ctl 0x00000000`, wanted `0xc0`) - FAIL.
- A/B/D could not be traced on that build: `z_gpio_command` was inlined
  (`kallsyms` has no symbol), so the kprobe could not attach. The relay
  click remains a manual audible check; the fixed build's trace is the
  positive evidence.

The fixed module was reinstalled afterwards (`29790B8C...`, 74 controls)
and the ZxR 5.1/optical sinks were restored.
