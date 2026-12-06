# Review of the shared/install fixes (findings 10–17)

Read-only review of the two committed fix branches. No build, module load,
QEMU, or source edits were performed. `bash -n` passes on every changed
script on both branches; `diff` shows the two DDL bridge scripts are
byte-identical. `shellcheck` is not installed on this host.

| Worktree | Branch | Reviewed range |
|---|---|---|
| `/tmp/opencode/fix-sb-shared` | `fix/sb-shared` | `8ccded3..dfc6b70` (7 commits) |
| `/tmp/opencode/fix-zk-shared` | `fix/zk-shared` | `194d6fa..dc6aa5f` (8 commits) |

Note: the local `sb-refactor` ref is now `cd6d806`; the real sb branch
point is `8ccded3` (see Divergence).

## Verdicts

| # | Finding | Verdict |
|---|---|---|
| 10 | `CREATIVE_CAP_BDL_MAX` 64 used by AE-9/AE-7 | **PASS** |
| 11 | opt-in winfw `MODULE_FIRMWARE` warnings | **PASS** |
| 12 | `install_copy` subshell / TOUCHED / `.bak` | **PASS** |
| 13 | compressed firmware + `updates/` | **CONCERN** |
| 14 | AE-7 0x0081 lost to ae0 ordering | **PASS** |
| 15 | dracut gating / unsafe `--remove` | **PASS** |
| 16 | bridge runtime dir and `--stop` PID checks | **CONCERN** |
| 17 | manifest mode / ZxR restore / BDF vs ID | **CONCERN** |

---

## 10 — capture BDL is 8 for AE-9/AE-7 and 64 for ZxR: PASS

Helper/constants: `cards/common/creative.h:191-192` (`CREATIVE_CAP_BDL_MAX 64`,
`CREATIVE_CAP_BDL_DEFAULT 8`) and `:622-625` (`creative_cap_bdl_max()` → 64 for
`creative_is_zxr()`, else 8). zxr-final: `creative_ae9_pcm.c:2681-2689` (same,
`ae9_is_zxr()`); `creative_zxr_pcm.c` is `#include`d at `:3959`, so it sees it.

Every capture periods_max / BDL alloc / prepare-validation site uses the
helper:

- `cards/common/pcm.c:2741` (cap open), `:2786` (cap BDL alloc),
  `:2831` (cap prepare guard), `:2836` (cap memset),
  `:3120` (xcap open), `:3167` (xcap ZxR fill check),
  `:3173` (xcap BDL alloc), `:3299` (xcap prepare guard),
  `:3335` (xcap memset), `:3338` (xcap fill),
  `:3584` (xcap buffer size).
- zxr-final equivalents: `creative_ae9_pcm.c:2760, 2805, 2850, 2855,
  3174, 3221, 3227, 3353, 3389, 3392, 3638`.

The remaining raw `CREATIVE_CAP_BDL_MAX` uses are ZxR/Z-family only:
`cards/z/z_pcm.c:661-662` (`z_bdl_max()`, Z/Zx/Z SE/ZxR PCMs; AE-9/AE-7 use
`cards/common/pcm.c`) and `creative_zxr_pcm.c:577-578` (ZxR-only). AE-7 shares
the AE-9 xcap path (`creative_ae7_pcm.c:474, 501`), so it also gets 8.

The common AE-9/AE-7 PCM keeps 64 playback periods
(`pcm.c:1863, 2359`; `creative_ae9_pcm.c:1867, 2363`), and its param text
is now 2–64 (`pcm.c:58`, `creative_ae9_pcm.c:59`, `docs/OPTIONS.md:35`,
`docs/dev/FLAGS.md:16` in the sb tree). The ZxR/Z-family PCMs keep their
own 32 (`cards/z/z_pcm.c:82, 125`; `creative_zxr_pcm.c:37, 80`).
Capture advertises 8 on AE-9/AE-7 and 32 on the ZxR xcap (`pcm.c:3114`),
both ≤ 64, so each stream's advertised range fits its ring. Residual
(not a regression): the ZxR xcap advertises 32 with a 64-entry BDL, and
the `pcm.c:3103-3110` "two 8-entry rings (16 KiB)" comment is stale.

## 11 — only opt-in winfw firmware declarations removed: PASS

- zxr-final: `creative_zxr_dsp.c:54` now has only
  `MODULE_FIRMWARE(ZXR_FIRMWARE)`; `ZXR_FIRMWARE` is `"ctefx.bin"` at
  `:4`. The two removed lines were `ZXR_WIN_MAIN`/`ZXR_WIN_OVERLAY`
  (commit `8b53f5e`).
- The names still appear at `creative_zxr_dsp.c:47-48, 230, 247`, but only
  as `request_firmware_direct()` names for the opt-in runtime path —
  intended, not initramfs declarations.
- sb tree has no winfw experiment: `cards/z/z_dsp.c:11, 14` declares only
  `ctefx.bin`; no `ctefx-win*` references exist.

## 12 — subshell state, rollback and `.bak` cleanup: PASS

Finding 12 was `write_zxr_modprobe()`: the old `{ cat … } | sed … |
install_content` pipeline ran the last stage in a subshell, losing
`TOUCHED`/`CHANGED_INITRAMFS`; it is now a main-shell heredoc:

- sb `scripts/dkms-install.sh:692` / zk `:622` —
  `install_content "$MODPROBE" 644 <<'EOF'` (no pipeline).
- `TOUCHED+=("$dst")` runs in the main shell: sb `:282`, zk `:271`.
- `rollback()` restores `.bak` or removes new files: sb `:323-340`,
  zk `:312-329`.
- `.bak` files are deleted after a successful install: sb `:1067`,
  zk `:964`.
- `.bak` is created only after the `looks_like_ours`/manifest check:
  sb `:276-280`, zk `:265-269`.

Minor: `install_content()` can leave its `mktemp` file behind if a later step fails (`:290-303` / `:279-292`).

## 13 — compressed firmware and `updates/`: CONCERN

- sb `dkms-install.sh:169-186` (`find_fw`/`fw_read`), `:188-214` (`fw_state`); zk `:163-180`, `:182-208`.
- Search order `/lib/firmware/updates`, then `/lib/firmware`, each as
  `ctefx.bin`, `.bin.xz`, `.bin.zst` — matches the kernel's preference.
- Size and SHA-256 come from the **decompressed** stream (`fw_read | wc
  -c`, `fw_read | sha256sum`), so the 655436-byte / `dcf71cab` check is
  valid for `.xz`/`.zst`.
- Callers do `find_fw || true` before `fw_state` (sb `:516, 949`; zk
  `:456, 853`), because `FW` set inside the `state=$(fw_state)` subshell
  would not propagate. Correct.

Concern: when a compressed file is present but the decompressor is
missing, `fw_state` returns success without checking size or hash —
`"ok (compressed; xz not installed, not verified)"` (sb `:194-200`, zk
`:188-194`). The preflight therefore installs an unverified image and
only the later DSP load would reveal a wrong/corrupt file. A second minor
gap: the kernel-versioned `/lib/firmware/<kver>/` and
`/lib/firmware/updates/<kver>/` paths are not searched.

## 14 — AE-7 0x0081 no longer lost to ae0 ordering: PASS

- sb `scripts/dkms-install.sh:706` / zk `:636`: the single
  `install snd_hda_intel` line now marks device `0x0010` with
  subsystem `0x0071` **or** `0x0081`, and device `0x0012` with
  `0x0033`.
- The file is `ae0-zxr-override.conf`; `ae0` sorts before `ae7`/`ae9`,
  and modprobe uses the first `install` line, so including 0x0081 here is
  the correct fix. Comment updated at sb `:700-703`, zk `:630-634`.
- `--check` validates the file exists with `install` + `0x0012`/`0x0033`
  (sb `:524-531`, zk `:464-471`) but does **not** assert `0x0071`/`0x0081`,
  so this exact regression could return silently.

Residual behavior change (low risk): on a ZxR + AE-7 machine that never
ran the AE-7 opt-in, the AE-7 is now marked for this driver. The driver
auto-binds AE-7 by PCI ID (`creative_core.c:368-378`; no `ae7=` parameter
exists), so it should work; the old file left the AE-7 to
`snd_hda_intel`. Worth a release note, not a code change.

## 15 — dracut gating, `--check` on packages, `--remove` safety: PASS

- Install/remove/check all gate on `command -v dracut`:
  sb `:734` (install), `:750` (remove cmp), `:471` (check);
  zk `:651`, `:666`, `:412`.
- Non-dracut: install prints "not needed" (`:737-739` / `:654-656`),
  remove leaves the file (`:748-749` / `:664-665`), check reports OK.
- Packaged installs: the `--check` block (sb `:455`, zk `:396`) runs
  before the packaged-build refusal (sb `:594`, zk `:534`), and checks
  both `/etc/dracut.conf.d/…` and `/usr/lib/dracut/dracut.conf.d/…`
  (`DRACUT_PKG`, sb `:232`, zk `:222`).
- Unsafe `--remove`: a differing `/etc/dracut.conf.d/ae9-omit.conf` is
  left in place via `cmp -s "$SRC/config/.../ae9-omit.conf" "$f"`
  (sb `:750`, zk `:666`); a missing source file also fails the cmp and
  leaves the file. Safe.
- `early_install()` no longer forces `CHANGED_INITRAMFS` for the
  modules-load file (sb `:674-681`, zk `:604-611`), which is correct:
  modules-load needs no initramfs.

Minor: `shared_config_install()` gates on `dracut`, while
`initramfs_cmd()` prefers `update-initramfs`/`mkinitcpio` (sb `:806-819`,
zk `:722-735`); with both installed, the omit could be written for dracut
but the rebuild done by mkinitcpio. Rare; gate on the tool
`initramfs_cmd` will pick.

## 16 — bridge runtime dir and `--stop` PID checks: CONCERN

Implemented and correct:

- `scripts/z/zxr/zxr-ddl-bridge.sh:119-134` (sb; identical file in zk
  `scripts/zxr-ddl-bridge.sh`) — rejects a symlink before and after
  creation, requires a directory owned by the current uid, creates with
  `umask 077`, then `chmod 700`.
- `:437-451` — `is_bridge_pid()` requires pid > 1, a readable
  `/proc/<pid>/cmdline`, a script basename in
  `{PROG, zxr-ddl-bridge, zxr-ddl-bridge.sh}`, and the `foreground`
  argument.
- `start_daemon` calls it before creating anything (`:480-486`);
  `stop_daemon` refuses to signal a non-bridge pid and removes the stale
  pid/state files (`:555-562`); `status` uses it (`:596`).

Concerns:

1. **Pre-existing, but in scope:** `start_daemon` still does
   `chmod 700 "$(dirname "$LOGFILE")"` for any non-default log directory
   (`:483-486`). `--logfile /tmp/x.log` run as root would `chmod 700
   /tmp`. The new `ensure_runtime_dir` helper should be the only place
   that chmods, and only a directory it created or verified as ours.
2. `ensure_runtime_dir` is called only for the default runtime dir; an
   overridden `--pidfile`/`--logfile` directory is not symlink/owner
   checked.
3. Residual TOCTOU: `is_bridge_pid` then `kill` (process-group kill at
   `:565-573`) leaves a small pid-reuse window; `is_bridge_pid` does not
   check the process uid (the 0700 pid dir is the real protection).

## 17 — manifest, ZxR restore, BDF vs ID text: CONCERN

PASS parts:

- Manifest is now readable: `chmod 0644 "$tmp"` before `mv`
  (sb `dkms-install.sh:788`, zk `:704`), replacing the 0600 mktemp mode.
- `restore-stock-audio.sh` removes the ZxR wiring: sb `:92-98`
  (`ae0-zxr-override.conf`, `00-zxr-override.rules`,
  `89-zxr-pipewire.rules`, profile set/path) and clears
  `0x0033` in the driver_override loop (`:189`); zk `:88-94`, `:150-156`.
- The generated `ae0-zxr-override.conf` no longer contains a BDF
  (`write_zxr_modprobe`, sb `:691-707`, zk `:621-636`); detection still
  uses the BDF only to report/find the card (`:941-951` / `:843-853`).
  User docs updated: `docs/INSTALL-FROM-SOURCE.md:71, 149-150` (sb),
  `:70, 143-144` (zk); `docs/ZXR.md:834`.

CONCERN — contradictory BDF text remains. The new text says moving the
card does **not** need a re-run, but these say the opposite (the file has
no address and no `zxr=` parameter exists):

- `scripts/dkms-install.sh:38` (sb) / `:35` (zk) and
  `docs/INSTALL-FROM-SOURCE.md:170` (sb) / `:164` (zk):
  "moving the card only needs a re-run".
- `tests/zxr-dbpro-hotplug.md:300-302` (sb) / `:298-300` (zk): "the
  address in `/etc/modprobe.d/ae0-zxr-override.conf` must match; after
  moving the card the old address makes the driver skip it" — false now,
  the generated file is ID-only.

## Divergence / integration

- `fix/zk-shared` is based exactly on the `zxr-final` tip (`194d6fa`).
- `fix/sb-shared` is based on `8ccded3`, not the current `sb-refactor`
  tip (`cd6d806`, which includes the `2580b55` fix/sb-zxr merge and
  later doc commits), so it lacks findings 1–9. The only path changed by
  both is `cards/z/z_pcm.c` (the fix branch does not touch it; the later
  commits add 9 lines), so a rebase/merge should be conflict-free, but
  is required before landing.
- The remaining driver/doc differences are structural, not semantic: the
  sb tree keeps the Z-family opt-in and `docs/dev/FLAGS.md`; the
  zxr-final tree has neither. The DDL bridge is byte-identical.

## Required corrections

1. `scripts/z/zxr/zxr-ddl-bridge.sh:483-486` / `scripts/zxr-ddl-bridge.sh:483-486`:
   never `chmod 700` an arbitrary `$(dirname "$LOGFILE")`; chmod only a
   directory the script created (or verified is owned by the current uid),
   and apply the same check to overridden pid/log dirs. (Finding 16.)
2. Fix the three stale BDF statements: `scripts/dkms-install.sh:38`/`:35`,
   `docs/INSTALL-FROM-SOURCE.md:170`/`:164`,
   `tests/zxr-dbpro-hotplug.md:300-302`/`:298-300`. (Finding 17.)
3. Recommended: in `fw_state` (sb `:188-214`, zk `:182-208`) return a
   non-OK state when a compressed image cannot be decompressed, and add
   the kernel-versioned firmware directories to `find_fw`. (Finding 13.)
4. Recommended: extend the `--check` modprobe assertion (sb `:524-531`,
   zk `:464-471`) to require `0x0071`/`0x0081`, so finding 14 has a
   regression guard. (Finding 14.)
5. Rebase or merge `fix/sb-shared` onto `cd6d806` before landing; verify
   the `cards/z/z_pcm.c` merge. (Integration.)
