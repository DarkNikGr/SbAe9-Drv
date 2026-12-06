# 01t — R5 call-site verification

Status: measured 2026-12-06. Basis: `b289ace` (includes `642498d` and
`5f73811`), rebuilt in clean worktree `/tmp/opencode/01t-verify`. No source
edits, no QEMU.

## 1. Call sites

- `cards/ae/ae_fx.c`: one call, `z_spk_follow()`, inside the
  `creative_is_zxr()` guard. No `creative_zxr_*`.
- `cards/common/creative.h`: the 16 renamed `z_*` declarations. Only the
  card-only `creative_zxr_pcm_init` and `creative_zxr_optical_shutdown`
  remain.
- `cards/common/pcm.c`: 15 `z_*` calls, no `creative_zxr_*`.

Tree-wide grep finds the two card-only names only in their `cards/z/zxr/`
definitions and callers.

## 2. Build and audit

`make clean && make -j$(nproc)`: **rc 0**, no warnings, `.ko` 9,217,736 B.
`tests/z-family-names.sh`: **136** offending lines (134 token + 2 include),
3/9 clean, exit 1 — exactly the expected R3 remainder.

## 3. Isolation

No AE identifiers in `cards/z`; no stale names in `cards/ae`. `642498d`
touched only Z plus `creative_core.c`; `5f73811` changed one AE call line.
The only AE→Z reference is the guarded `z_spk_follow()`. No mismatch found.
