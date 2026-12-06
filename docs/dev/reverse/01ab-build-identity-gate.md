# 01ab — Build-identity gate

Status: **automated read-only gate; measured 2026-12-06 23:55 EET at
HEAD `e2f3b86`, PASS.** No driver source was edited, no `make` was run in
the repository, no module was loaded or unloaded, no QEMU/VM was started,
and no root was used. The only files written for this task are
`tests/z-build-identity.sh` and this page.

This turns the manual measurements in
[01x-build-identity.md](01x-build-identity.md) into a repeatable check of
the git state, the loaded module, the installed `.ko`/`.ko.xz`, the DKMS
source tree, and an optional clean build.

## 0. How to run

```sh
cd /home/darknik/work/zxr-final
tests/z-build-identity.sh                 # read-only, the default
tests/z-build-identity.sh --dkms          # also compare DKMS source to HEAD
tests/z-build-identity.sh --build         # also clean-build HEAD in a temp dir
tests/z-build-identity.sh --read-only --dkms
```

The test is the authority. This page records what it checks, the exact
host output, and the exit-code rules.

| Flag | Effect |
| --- | --- |
| `--read-only` | Default. No build; no writes in the repository; no root. Can be combined with `--dkms`, which is also read-only. |
| `--dkms` | Resolve the installed DKMS source tree and compare every tracked `.c`/`.h`/`Makefile` with HEAD. Lists `missing:`, `differs:` and `unreadable:` paths. |
| `--build` | Export HEAD with `git archive`, build in a fresh temp directory, compare the built `srcversion` with the installed module. Never builds inside the checkout. Cannot be combined with an explicit `--read-only`. |
| `-h`, `--help` | Usage. |

Exit codes:

| Code | Meaning |
| ---: | --- |
| 0 | `RESULT: PASS`, including PASS-with-note when only the Build ID differs and `srcversion` matches |
| 1 | Hard mismatch: version, `srcversion`, vermagic, or a DKMS source file differs; the installed artifact is missing while the module is loaded; temp/build failure |
| 77 | SKIP: the module is not loaded, `modinfo` is unavailable, or the installed module cannot be decompressed |
| 2 | Usage error, or not inside a git checkout |

Environment overrides, mainly for tests on another tree or version:

```sh
DKMS_SOURCE=/path/to/dkms/source tests/z-build-identity.sh --dkms
ZXR_IDENTITY_TMPDIR=/tmp/opencode tests/z-build-identity.sh --build
```

## 1. What the gate checks

1. **Git state.** Prints HEAD, branch, `git describe`, and runs
   `git status --porcelain` restricted to the driver paths:
   `cards/`, root `creative_*.c`, `Makefile`, `dkms.conf` and `config/`.
   A clean set is `[PASS]`; a dirty set is listed and `[SKIP]`ped because
   the gate compares HEAD, not the working tree.
2. **Loaded module.** Looks for `/sys/module/snd_hda_codec_creative` and
   the `lsmod` entry. No loaded module is a SKIP with exit 77.
3. **Installed artifact.** Uses `modinfo -F filename` and falls back to
   `/lib/modules/$(uname -r)/{extra,updates}/snd-hda-codec-creative.ko*`.
   Handles plain `.ko`, `.ko.xz` and `.ko.zst`.
4. **Loaded versus installed metadata.**
   - `version`: `/sys/module/.../version` versus `modinfo -F version` on
     the installed artifact.
   - `srcversion`: `/sys/module/.../srcversion` versus `modinfo -F
     srcversion`. This is the source-content identity.
   - Build ID: the loaded GNU note
     `/sys/module/.../notes/.note.gnu.build-id` versus
     `readelf -n` on the decompressed installed `.ko`.
   - `vermagic`: the installed module's full string versus the loaded
     release in `.note.Linux` and the running `uname -r`.
5. **`--dkms` source identity.** Resolves
   `/var/lib/dkms/snd-hda-codec-creative/<version>/source` or
   `/usr/src/snd-hda-codec-creative-<version>`, hashes HEAD's blobs against
   the tree, and reports every mismatch. `dkms.conf` is compared after
   normalising `PACKAGE_VERSION`, the installer's intended substitution.
6. **`--build` clean build.** `git archive HEAD` into a temp directory,
   `make KDIR=/lib/modules/$(uname -r)/build`, then compare the built
   `srcversion` with the installed module. The temp tree is removed on
   exit.

### 1.1 Why vermagic is checked this way

The kernel exports the loaded module's `version` and `srcversion` in
sysfs, and its Build ID in the notes directory. It does **not** export the
full loaded `vermagic` string. The loaded `.note.Linux` does contain the
UTS release (`7.3.6-200.fc44.x86_64`). The gate therefore checks:

- installed `vermagic` has the same release as loaded `.note.Linux`;
- that release equals the running `uname -r`.

The full `vermagic` printed in the output comes from the installed
artifact. This is a real limitation, stated in the output, not an
unchecked claim.

## 2. Build ID versus srcversion

Build ID identifies a particular linked binary. It changes with the build
path, compiler version, link order, and even a different set of objects,
so it is **not** a source identity. `srcversion` is the kernel's
source-content identity, and it must match.

The gate's rule is:

| Loaded / installed comparison | Result |
| --- | --- |
| `version` differs | `[FAIL]`, exit 1 |
| `srcversion` differs | `[FAIL]`, exit 1 |
| `vermagic` release differs | `[FAIL]`, exit 1 |
| Build ID differs, `srcversion` matches | `[PASS]` plus `[NOTE]`, `RESULT: PASS (with 1 note(s))`, exit 0 |
| Build ID differs and `srcversion` also differs | `[FAIL]`, exit 1 |

So a packaged `.ko.xz` built in a different path may differ in Build ID
but still be the same source revision: the gate accepts it as
**PASS-with-note** only when `srcversion` matches. The `--build` run below
demonstrates this: the clean HEAD build has a different Build ID from the
installed DKMS link, but the same `srcversion`, and the gate reports PASS
with a note.

## 3. Host run: default (`--read-only`)

At HEAD `e2f3b86a98ab8df178a5788252948a8a52f8a020`, branch `sb-refactor`:

```text
$ tests/z-build-identity.sh
Build identity gate
  repo:   /home/darknik/work/zxr-final
  HEAD:   e2f3b86a98ab8df178a5788252948a8a52f8a020
  branch: sb-refactor
  describe: v0.14.0-285-ge2f3b86-dirty

  [PASS] driver paths clean

  [PASS] loaded module snd_hda_codec_creative present
  [PASS] installed module: /lib/modules/7.3.6-200.fc44.x86_64/extra/snd-hda-codec-creative.ko.xz
  lsmod: snd_hda_codec_creative   884736  4

  [PASS] version: 0.14.0-zxr
  [PASS] srcversion: 2225EF9B95AD76B3D3075A1
  [PASS] vermagic: 7.3.6-200.fc44.x86_64 SMP preempt mod_unload (loaded release 7.3.6-200.fc44.x86_64)
  full loaded vermagic is not exported by the kernel; release is from .note.Linux
  [PASS] Build ID: 4c1614fb06c8fdfe1adbb367b6ac49d761bea9f5

Summary: PASS=7 FAIL=0 SKIP=0 NOTE=0
RESULT: PASS
EXIT=0
```

The `describe` suffix `-dirty` comes from other workstreams' docs/tests
changes; the driver paths are clean, and `[PASS] driver paths clean` is
the gate's check.

## 4. Host run: `--dkms`

```text
$ tests/z-build-identity.sh --dkms
Build identity gate
  repo:   /home/darknik/work/zxr-final
  HEAD:   e2f3b86a98ab8df178a5788252948a8a52f8a020
  branch: sb-refactor
  describe: v0.14.0-285-ge2f3b86-dirty

  [PASS] driver paths clean

  [PASS] loaded module snd_hda_codec_creative present
  [PASS] installed module: /lib/modules/7.3.6-200.fc44.x86_64/extra/snd-hda-codec-creative.ko.xz
  lsmod: snd_hda_codec_creative   884736  4

  [PASS] version: 0.14.0-zxr
  [PASS] srcversion: 2225EF9B95AD76B3D3075A1
  [PASS] vermagic: 7.3.6-200.fc44.x86_64 SMP preempt mod_unload (loaded release 7.3.6-200.fc44.x86_64)
  full loaded vermagic is not exported by the kernel; release is from .note.Linux
  [PASS] Build ID: 4c1614fb06c8fdfe1adbb367b6ac49d761bea9f5

  DKMS source: /usr/src/snd-hda-codec-creative-0.14.0-zxr
  [PASS] DKMS source: 53/53 tracked .c/.h/Makefile files match HEAD
  [PASS] dkms.conf: matches HEAD after PACKAGE_VERSION substitution

Summary: PASS=9 FAIL=0 SKIP=0 NOTE=0
RESULT: PASS
EXIT=0
```

The tracked driver set grew from 52 files in 01x to 53 here because HEAD
gained `cards/z/z_bringup.c` with the Z SE bring-up. The DKMS tree was
refreshed by the same install; all 53 files match HEAD.

## 5. Host run: `--build`

```text
$ tests/z-build-identity.sh --build
Build identity gate
  repo:   /home/darknik/work/zxr-final
  HEAD:   e2f3b86a98ab8df178a5788252948a8a52f8a020
  branch: sb-refactor
  describe: v0.14.0-285-ge2f3b86-dirty

  [PASS] driver paths clean

  [PASS] loaded module snd_hda_codec_creative present
  [PASS] installed module: /lib/modules/7.3.6-200.fc44.x86_64/extra/snd-hda-codec-creative.ko.xz
  lsmod: snd_hda_codec_creative   884736  4

  [PASS] version: 0.14.0-zxr
  [PASS] srcversion: 2225EF9B95AD76B3D3075A1
  [PASS] vermagic: 7.3.6-200.fc44.x86_64 SMP preempt mod_unload (loaded release 7.3.6-200.fc44.x86_64)
  full loaded vermagic is not exported by the kernel; release is from .note.Linux
  [PASS] Build ID: 4c1614fb06c8fdfe1adbb367b6ac49d761bea9f5

  [PASS] clean build: HEAD built in /tmp/opencode/zxr-identity-build.8K2YRU
  [PASS] clean build srcversion: 2225EF9B95AD76B3D3075A1 (matches installed)
  [NOTE] clean-build Build ID 640b0f4a1694e348560c4afc75087df6c03705cb differs from installed 4c1614fb06c8fdfe1adbb367b6ac49d761bea9f5 (expected; srcversion matches)

Summary: PASS=9 FAIL=0 SKIP=0 NOTE=1
RESULT: PASS (with 1 note(s))
EXIT=0
```

The temp directory named in the output exists only for that run; the
script's `EXIT`/`INT`/`TERM` trap removes it. The clean build was about
16 s on this host, and no file in the repository was written.

This is the Build-ID caveat in practice: a clean build of the same HEAD
has a different Build ID from the installed DKMS link but the same
`srcversion`, so the identity passes with a note.

## 6. What a hard mismatch looks like

During this task another workstream installed a new DKMS build at
23:50:48 and reloaded the module a few minutes later. Before that reload,
the gate correctly returned exit 1 with:

```text
  [FAIL] srcversion: loaded 'EF66362EC39D2EBEEA16A0A' != installed '2225EF9B95AD76B3D3075A1'
  [FAIL] Build ID: loaded '4df76afadf0df4c15190290a165a50f05dc64925' != installed '4c1614fb06c8fdfe1adbb367b6ac49d761bea9f5' (with other mismatches)
```

The loaded module was still the 01x artifact (`EF66…`, Build ID
`4df76afa…`), while the installed `.ko.xz` had already been replaced. The
gate did not silently accept the Build-ID change because `srcversion`
also differed. After the external reload, the same checks passed as
recorded above. No reload was performed by this task.

## 7. Script identity and safety

```text
$ bash -n tests/z-build-identity.sh
$ echo $?
0
$ ls -l tests/z-build-identity.sh
-rwxr-xr-x. 1 darknik darknik 15435 ...
$ sha256sum tests/z-build-identity.sh
8d80eebf81d2fcecd7a6bea51101127e45393cd0351affdd4aefe56434e0ff23
$ git rev-parse HEAD:tests/z-build-identity.sh
af7edc5612d483e26140f8618b7232598f642057
```

- Default mode reads only git metadata, `/sys/module`, `lsmod`, `modinfo`,
  `readelf`, `od` and the installed/DKMS paths.
- `--build` writes only under `${ZXR_IDENTITY_TMPDIR:-/tmp/opencode}` and
  removes its directory on exit.
- `--dkms` reads the DKMS source tree; it does not write it.
- No `sudo`, no module load/unload, no QEMU, no audio, no driver-source
  edits.

A concurrent test/docs commit (`4889cb9`, 23:55:53) added the already
written `tests/z-build-identity.sh` to the tree without changing it; the
runs above were taken at `e2f3b86`, and the script blob at `4889cb9` is
identical (`af7edc56…`). The task packet named `0a735e4` as the starting
HEAD, but other workstreams advanced HEAD during the measurement, as the
01x run also recorded. The driver source delta from `0a735e4` to
`e2f3b86` is the Z SE bring-up (`69d2b92`), which is why the current
`srcversion` is `2225EF9B95AD76B3D3075A1` rather than 01x's
`EF66362EC39D2EBEEA16A0A`.

## Verdict

**PASS.** The loaded module and the installed `.ko.xz` agree on version,
`srcversion`, vermagic release and Build ID; the DKMS source tree matches
HEAD's 53 tracked build files; and a clean build of HEAD reproduces the
installed `srcversion`, with only the expected Build-ID difference. The
gate catches the opposite case (installed replaced, loaded module stale)
as a hard mismatch with exit 1, and reports an absent loaded module as
SKIP with exit 77.
