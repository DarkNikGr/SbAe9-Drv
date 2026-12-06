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
| `/tmp/opencode/fix-zk-shared` | `fix/zk-shared` | DONE: zxr-final shared/install, 10–17 (2468dc0, 8b53f5e, 9d3865d, df1c8eb, f97449d, abc3d66, 018a589, dc6aa5f) |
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
