# 01x — Build identity: HEAD, DKMS source, installed and loaded module

Status: **measured 2026-12-06 23:39–23:42 EET, PASS with one build-hygiene
caveat.** No driver source was edited, no `make`/rebuild was run, no module
was reloaded, no QEMU/VM was started, and the full acceptance suite was not
run. This document is the only file written by this task; the 1 s smoke
playback is the only hardware action.

Legend: **[E]** observed command/build/inventory result, **[?]** not tested
here.

## 0. Result

| Check | Result |
|---|---|
| Git HEAD at start | `a0381eafa38af35addcf3641e4a1f53448d4fa80` (`a0381ea`), tree `271fd9a1c149468166ad685fbece9d28c76591e8` [E] |
| Git HEAD at identity check | `c612e271ad9bd12709b1aea39773718093958ec8` (`c612e27`), tree `0c6f9acbf5d8378e1620a71e500f25f23e60e0cf` [E] |
| Git HEAD at write-up | `541ddd841063bf1a0dbb61112f72316a67d70acc` (`541ddd8`), tree `584d573aad16cf05ca1cb018a4ab831791e5e104` [E] |
| Last driver-source commit | `4385c88172527ccf394a35826210f6af88966714` (`4385c88`), tree `9599c60d6dfccf5b34c8398c72402d0fd740e71b` [E] |
| Driver source since `4385c88` | empty `git diff 4385c88..541ddd8 -- cards creative_core.c creative_board_id.c Makefile dkms.conf config` [E] |
| Module version, all copies | `0.14.0-zxr` [E] |
| `srcversion`, all copies | `EF66362EC39D2EBEEA16A0A` [E] |
| Loaded module Build ID | `4df76afadf0df4c15190290a165a50f05dc64925` [E] |
| Installed module Build ID | `4df76afadf0df4c15190290a165a50f05dc64925` [E] |
| Checkout-built `.ko` Build ID | `019a259cdf41b25112f2d8502b889fbf38db50c6` [E] |
| DKMS source vs HEAD | all **52/52** tracked `.c`/`.h`/`Makefile` files byte-identical; only the generated `dkms.conf` `PACKAGE_VERSION` differs, as intended [E] |
| Smoke test | `tests/z-family-smoke.sh ZxR`: `RESULT: PASS`, rc `0`, **74** mixer controls [E] |
| Verdict | DKMS source matches HEAD; the loaded module is exactly the installed DKMS artifact. No unexplained source mismatch. [D] |

The only differences are expected ones: the version substituted into
`dkms.conf`, and different Build IDs between the checkout-built `.ko` and
the DKMS-linked `.ko` (same `srcversion`). The DKMS build also reused five
copied `.o` files; see §3.4.

## 1. Git state

At the first command of this task:

```text
$ git rev-parse HEAD
a0381eafa38af35addcf3641e4a1f53448d4fa80
$ git describe --tags --always --dirty
v0.14.0-275-ga0381ea-dirty
$ git status --short
 M docs/dev/reverse/01w-zxr-regression.md
```

The checkout advanced during the task through docs-only commits from other
workstreams. At the identity check:

```text
$ git rev-parse HEAD
c612e271ad9bd12709b1aea39773718093958ec8
$ git describe --tags --always --dirty
v0.14.0-277-gc612e27-dirty
$ git status --short
 M docs/dev/reverse/01r-test-runner.md
 M tests/z-family-smoke.sh
```

Both working-tree modifications were another workstream's; neither was
touched here. The smoke-script diff changes only the no-card branch
(`exit 0` → `exit 77`) and does not affect a run with `CARD=ZxR`.

HEAD advanced once more while this document was written, to `541ddd8`
(*docs: track the five active Z-family workstreams*, tree
`584d573aad16cf05ca1cb018a4ab831791e5e104`). Its only change is
`docs/dev/reverse/STATUS.md`; the source delta `4385c88..541ddd8` is still
empty, and at write-up `git status --short` shows only this new document.

The last commit that changes driver source is `4385c88` (*z: finish family
ownership; naming audit PASS 0 (R3 remainder)*, 2026-12-06 23:34:17 +0200).
Every later commit touches `docs/`, `tests/` or `scripts/` only. The
source-diff check against both measured HEADs is empty:

```sh
git diff --stat 4385c88..541ddd8 -- \
    cards creative_core.c creative_board_id.c Makefile dkms.conf config
# (no output)

git diff --stat a0381ea..541ddd8 -- \
    cards creative_core.c creative_board_id.c Makefile dkms.conf
# (no output)
```

So despite `4385c88` being committed after the 23:29 DKMS copy, the copied
driver source and final HEAD source are the same content: the files had
already been written when DKMS copied them, and the commit only recorded
them.

## 2. Module identity

Kernel: `7.3.6-200.fc44.x86_64`; vermagic on all copies:
`7.3.6-200.fc44.x86_64 SMP preempt mod_unload`.

| Object | Path | Size | SHA-256 | Build ID |
|---|---|---|---:|---|
| Loaded module | `/lib/modules/7.3.6-200.fc44.x86_64/extra/snd-hda-codec-creative.ko.xz` (from `modinfo -F filename`) | — | — | `4df76afa…64925` [E] |
| Installed `.ko.xz` | same path | 288,040 | `ae995c61012cd71ed5c6e179e10197e85e80fa92ec7666429c91bf949e8d209e` | — |
| Installed `.ko`, decompressed | `/tmp/opencode/installed-creative.ko` | 1,810,349 | `c95eee8b9477e7ed9b26bdcbb45e9a0f7cb1b2285140d21137ea4e571c4d3a9c` | `4df76afa…64925` |
| DKMS-built `.ko.xz` | `/var/lib/dkms/snd-hda-codec-creative/0.14.0-zxr/7.3.6-200.fc44.x86_64/x86_64/module/snd-hda-codec-creative.ko.xz` | 288,040 | `ae995c61012cd71ed5c6e179e10197e85e80fa92ec7666429c91bf949e8d209e` | — |
| DKMS-built `.ko`, decompressed | `/tmp/opencode/dkms-built.ko` | 1,810,349 | `c95eee8b9477e7ed9b26bdcbb45e9a0f7cb1b2285140d21137ea4e571c4d3a9c` | `4df76afa…64925` |
| Checkout-built `.ko` | `/home/darknik/work/zxr-final/snd-hda-codec-creative.ko` | 9,234,976 | `d1eeefef8facb3f0b9d58bd89f4f494380226848bbef85e72b70d4f9ef4caf3e` | `019a259c…f38db50c6` |

The installed `.xz` and the DKMS artifact are byte-identical, and their
decompressed `.ko` is byte-identical. The loaded module's Build ID comes
from the kernel's own note, not from a file:

```text
$ od -An -tx1 -v /sys/module/snd_hda_codec_creative/notes/.note.gnu.build-id
04 00 00 00 14 00 00 00 03 00 00 00 47 4e 55 00
4d f7 6a fa df 0d f4 c1 51 90 29 0a 16 5a 50 f0
5d c6 49 25
```

That decodes to `4df76afadf0df4c15190290a165a50f05dc64925`, exactly the
installed/DKMS Build ID. Therefore the live module is the DKMS artifact, not
the checkout-built `.ko`.

```text
$ modinfo -F version snd_hda_codec_creative
0.14.0-zxr
$ modinfo -F srcversion snd_hda_codec_creative
EF66362EC39D2EBEEA16A0A
$ cat /sys/module/snd_hda_codec_creative/version
0.14.0-zxr
$ cat /sys/module/snd_hda_codec_creative/srcversion
EF66362EC39D2EBEEA16A0A
```

The checkout-built `.ko` has the same `version` and `srcversion`
(`EF66362EC39D2EBEEA16A0A`) but a different Build ID and a much larger file
because it retains debug info. The Build-ID difference is consistent with
the different build paths and the three objects recompiled in the DKMS
tree; `srcversion` is the source-content identity, and it agrees across all
copies. The clean-archive build in
[03l](03l-r3-verified.md) also produced `EF66362EC39D2EBEEA16A0A`,
independently corroborating the source tie.

Timeline from filesystem/log data [E]:

| Time (EET) | Event |
|---|---|
| 23:29:32 | checkout `snd-hda-codec-creative.ko` linked |
| 23:29:37 | DKMS `make` starts for `7.3.6-200.fc44.x86_64` |
| 23:29:50 | installed `.ko.xz` written |
| 23:31:53 | `/sys/module/snd_hda_codec_creative` directory timestamp |

## 3. DKMS source versus HEAD

### 3.1 Paths

```text
/var/lib/dkms/snd-hda-codec-creative/0.14.0-zxr/source
  -> /usr/src/snd-hda-codec-creative-0.14.0-zxr
```

The DKMS source tree is a plain copy, not a git checkout: it has no `.git`.
It contains 67 files, of which 52 are `.c`/`.h`/`Makefile` (HEAD has 53
build files including `dkms.conf`). `dkms status` reports version
`0.14.0-zxr` for kernels `7.2.12`, `7.2.14` and `7.3.6`; only the `7.3.6`
artifact is relevant here.

### 3.2 Content match

Every tracked build file was compared as a SHA-256 of the DKMS copy against
the SHA-256 of the HEAD blob. Result: **52 matched, 0 missing, 0
different**, excluding `dkms.conf`:

```sh
git ls-tree -r HEAD --name-only \
  | grep -E '(^|/)(Makefile|.*\.(c|h))$' \
  | while read -r f; do
      printf '%s  %s\n' \
        "$(git show "HEAD:$f" | sha256sum | cut -d' ' -f1)" "$f"
    done | sort -k2 | sha256sum
# 3845b0394430edb3bac605c8e050089dcc50ddc1f94b4fe8ea3e5f0b2d76ab7b

cd /usr/src/snd-hda-codec-creative-0.14.0-zxr
find . -type f \( -name '*.c' -o -name '*.h' -o -name Makefile \) \
  -printf '%P\n' | sort \
  | while read -r f; do
      printf '%s  %s\n' "$(sha256sum "$f" | cut -d' ' -f1)" "$f"
    done | sha256sum
# 3845b0394430edb3bac605c8e050089dcc50ddc1f94b4fe8ea3e5f0b2d76ab7b
```

The digests are equal, and the per-file loop printed no mismatch. This
comparison was repeated after HEAD reached `541ddd8`; the result was
unchanged.

### 3.3 `dkms.conf`

The only difference is the version the installer substitutes:

```diff
-PACKAGE_VERSION="0.9.9"
+PACKAGE_VERSION="0.14.0-zxr"
```

`scripts/dkms-install.sh` copies `dkms.conf` through
`sed "s/^PACKAGE_VERSION=.*/PACKAGE_VERSION=\"$VER\"/"`. Applying that
substitution to the checkout file gives SHA-256
`5b03b0b6abdabfb0307d3e5734b743e3a459e353247d32fc65d717642853180a`, the
same as the installed `/usr/src/.../dkms.conf`. This is the intended
difference, not drift.

### 3.4 Copied build artifacts and the build log

Because the installer does `cp -r "$SRC/cards" "$DEST/"`, it also copied
the checkout's build products. The DKMS source carries 14 untracked files:
seven `.o` and seven hidden `.cmd` files.

```text
cards/ae/ae9/ae9_i2c.o         cards/ae/ae9/.ae9_i2c.o.cmd
cards/ae/ae_family.o           cards/ae/.ae_family.o.cmd
cards/common/corb.o            cards/common/.corb.o.cmd
cards/common/dsp.o             cards/common/.dsp.o.cmd
cards/common/pcm.o             cards/common/.pcm.o.cmd
cards/common/seq.o             cards/common/.seq.o.cmd
cards/common/seq_run.o         cards/common/.seq_run.o.cmd
```

The DKMS `make.log` (dkms `3.4.4`) shows:

```text
# command: make ... KDIR=/lib/modules/7.3.6-200.fc44.x86_64/build
make -C .../build M=/var/lib/dkms/snd-hda-codec-creative/0.14.0-zxr/build modules
  CC [M]  creative_core.o
  CC [M]  cards/ae/ae_family.o
  CC [M]  cards/ae/ae9/ae9_i2c.o
  LD [M]  snd-hda-codec-creative.o
  CC [M]  snd-hda-codec-creative.mod.o
  CC [M]  .module-common.o
  LD [M]  snd-hda-codec-creative.ko
# exit code: 0
```

Only three objects were compiled; the five `cards/common/*.o` files were
considered up to date and reused from the copy. This does **not** indicate
source drift here: each reused `.o` is byte-identical to the checkout's
`.o`, and those were built at 23:29:27–23:29:30, after their sources'
mtimes. The build is still not a clean-room rebuild, and the installed
Build ID belongs to this particular DKMS link. A future install from a
checkout containing `.o` files can reuse stale objects; exporting a clean
tree (`git archive`, as in 03l) avoids that.

## 4. Smoke test

Run with the installed module loaded and the ZxR bound:

```text
$ ./tests/z-family-smoke.sh ZxR
Z-family smoke test
  card: ZxR
  [PASS] module snd_hda_codec_creative is loaded
  [PASS] ALSA card directory /proc/asound/ZxR present
  [PASS] mixer controls: 74
  [PASS] playback 48 kHz stereo, 1 s
  [PASS] capture PCM 0 is registered
  [PASS] capture devices: 4

RESULT: PASS
EXIT=0
```

`amixer -c ZxR scontrols | wc -l` independently returned `74`. The test was
run before and after the concurrent smoke-script edit; both runs reported
74 controls and `RESULT: PASS`. The script only reads mixer controls and
plays 1 s of silence; it does not write mixer state. This is the
74-control ZxR result also recorded in
[05ab](05ab-test-run.md) and [03l](03l-r3-verified.md).

Script identity: working-tree SHA-256
`6ee330a2b3de41f3e154dc547f9fd50256aec3b5fb047977de49c2c11598fe82`;
HEAD blob `c535811e6053d91c62678886b83e61b478a92f34`. The diff is the
no-card `exit 77` change only.

## 5. Mismatches and caveats

1. **No source mismatch.** All 52 tracked driver-source and Makefile files
   in `/usr/src/snd-hda-codec-creative-0.14.0-zxr` are byte-identical to
   HEAD. `dkms.conf` differs only by the installer's version substitution.
2. **Build ID is not a source ID.** The checkout-built `.ko` and the
   installed/DKMS module have different Build IDs (`019a259c…` vs
   `4df76afa…`), but the same `srcversion` (`EF66…`) and version
   (`0.14.0-zxr`). The loaded Build ID proves it is the installed DKMS
   artifact. Do not use Build ID to compare a DKMS module with a local
   build.
3. **DKMS build reused objects.** Five `cards/common/*.o` were copied in
   and reused. Their hashes match the checkout objects built from the same
   sources seconds earlier, so the linked code matches HEAD, but the
   build is not reproducible from a clean tree. Clean-tree verification is
   in 03l.
4. **`dkms status` has an unrelated broken entry.**
   `snd-hda-codec-creative-ae9/0.14.0-zxr` reports a missing source
   directory. It is not the `snd-hda-codec-creative` module measured here
   and does not affect the loaded driver.
5. **HEAD moved during measurement.** `a0381ea` was HEAD when the task
   started, `c612e27` at the identity check and `541ddd8` at write-up. All
   commits between the source commit `4385c88` and `541ddd8` are
   docs/tests/scripts only; the source delta restricted to driver paths is
   empty. Other workstreams' working-tree edits to `01r-test-runner.md` and
   `tests/z-family-smoke.sh` are no longer present at write-up.
6. **No archive provenance.** The DKMS tree has no git metadata and no
   signature; the match above is per-file content equality against HEAD,
   not a commit or signed-artifact identity.

## Verdict

**PASS for build identity.** The installed DKMS source matches HEAD's
driver source file-for-file; the installed `.ko.xz` is exactly the DKMS
artifact; and the loaded module's Build ID, version and `srcversion` match
that installation. The ZxR smoke test passes with 74 controls. The only
mismatches are the expected `dkms.conf` version substitution and Build IDs
across different build paths; the DKMS tree's copied `.o` artifacts are a
reproducibility caveat, not evidence of source drift.
