# 02k — Z-enable install/packaging verification

Status: verification, 2026-12-06. Basis: `81057cf`
(`install/packaging: add the Z-family ae9-z-enable helper`). No driver source
changed, no QEMU/VM, no live `/etc` install. Only this file was written.

Host: Fedora, Linux 7.3.6, AE-9 plus ZxR bound to
`snd-hda-codec-creative`; no Z / Zx / Z SE card, so the hardware tests SKIP.

## 0. Result

| Check | Result | Notes |
| --- | --- | --- |
| `scripts/dkms-install.sh --check` | **PASS** | exit 0; Z WARNs are expected because this host has not run the post-81057cf install |
| `scripts/dkms-install.sh --dry-run` | **PASS** | exit 0; helper, active PipeWire files and staged Z files are printed |
| `tests/z-enable-test.sh` | **PASS** | 44 PASS, 0 FAIL |
| `tests/z-enable-guard.sh` | **PASS** | 9 PASS, 0 FAIL |
| `tests/z-family-config.sh` | **SKIP** | exit 77; no Z-family card |
| `tests/z-family-probe.sh` | **SKIP** | exit 77; no Z/Zx/Z SE card |
| `udevadm verify` | **PASS** | source and generated Z rules, 2/2 each |
| RPM specs | **PASS** | both `rpmspec -P`; Z paths and preun present |
| DEB Z paths / prerm | **PASS** | verified in a temporary copy |
| DEB full build in this tree | **FAIL** | pre-existing source-copy bug at `build-deb.sh:34` (`*.h`) |
| Source install/remove inspection | **PASS** | helper/remove/restore paths present |
| Documentation consistency | **FAIL (docs only)** | four stale statements need correction |

The Z-enable changes themselves are consistent. The only packaging blocker
found is an older DEB/DKMS source-copy problem that is not specific to the Z
files, and four documentation paragraphs that still describe the pre-2j
installer/helper state.

## 1. Installer checks

### 1.1 `scripts/dkms-install.sh --check`

Exit status: **0**.

Key output:

```text
Z-family opt-in:
  WARN helper: not installed (/usr/local/bin/ae9-z-enable; run without --check)
  WARN staged: missing /usr/share/creative-ae9/z/00-z-override.rules
  WARN staged: missing /usr/share/creative-ae9/z/89-z-pipewire.rules
  WARN staged: missing /usr/share/creative-ae9/z/creative-z.conf
  WARN staged: missing /usr/share/creative-ae9/z/creative-z-output.conf
  WARN active: missing /etc/udev/rules.d/89-z-pipewire.rules
  WARN active: missing /usr/share/alsa-card-profile/mixer/profile-sets/creative-z.conf
  WARN active: missing /usr/share/alsa-card-profile/mixer/paths/creative-z-output.conf
  OK   opt-in: inactive (default)
  OK   driver: z_family:Enable the first Z SE probe path ...
  OK   driver: z_probe_ready:Z-family cards with a completed probe ...
       running value: 8
```

The WARNs are expected on this host: commit `81057cf` is applied to the
source tree but the new install has not been run, so the helper/staged/active
files are absent. `--check` correctly exits 0 and still verifies the running
driver parameters. `z_probe_ready=8` is the ZxR bit; the Z SE bit is clear.

### 1.2 `scripts/dkms-install.sh --dry-run`

Exit status: **0**. The output includes:

```text
install -Dm755 .../scripts/z/z-enable /usr/local/bin/ae9-z-enable
...
Z-family config (PipeWire active; ae9-z-enable installed; override inactive):
  install ... /etc/udev/rules.d/89-z-pipewire.rules
  install ... /usr/share/alsa-card-profile/mixer/profile-sets/creative-z.conf
  install ... /usr/share/alsa-card-profile/mixer/paths/creative-z-output.conf
  install ... /usr/share/creative-ae9/z/00-z-override.rules
  install ... /usr/share/creative-ae9/z/89-z-pipewire.rules
  install ... /usr/share/creative-ae9/z/creative-z.conf
  install ... /usr/share/creative-ae9/z/creative-z-output.conf
  install ... /usr/share/creative-ae9/z/README.md
```

This matches the installer contract: helper in `/usr/local/bin`, active
PipeWire files in place, and the full Z source set staged under
`/usr/share/creative-ae9/z/` for `ae9-z-enable`.

Minor observation: the dry-run manifest preview lists only files that already
exist, so it omits the new Z files from the printed
`/var/lib/creative-ae9/installed-files` preview. A real install would include
them. This is a reporting gap, not a functional failure.

### 1.3 Source install/remove inspection

Pass, by inspection:

- `Z_SHARE=/usr/share/creative-ae9/z`
- `Z_ENABLE=/usr/local/bin/ae9-z-enable`
- `z_config_install()` stages `00-z-override.rules`, `89-z-pipewire.rules`,
  `creative-z.conf`, `creative-z-output.conf`, `README.md`
- `CONFIG_FILES` includes the staged copies, so `config_remove()` removes them
- `--remove` calls `scripts/z/z-enable --disable` before the helper/staged
  files are removed
- `--remove` prints `ae9-z-enable` in its dry-run and final text
- `scripts/restore-stock-audio.sh` disables the Z opt-in, removes the same
  active/staged files, and clears a Z-family `driver_override`

Live removal was not run because it writes `/etc` and sysfs.

## 2. Test results

### 2.1 `tests/z-enable-test.sh`

```text
Checks: 44 PASS, 0 FAIL
RESULT: PASS
```

Covered: missing `z_family`, missing `z_probe_ready`, dry-run with no probe,
status before/after enable, enable with Z SE bit 4, wrong-card disable,
`--disable --dry-run`, real disable cleanup, and unknown
`install snd_hda_intel` refusal. All calls use `Z_ENABLE_ROOT`; no real
`/etc`, `/sys`, udev or driver state was touched.

### 2.2 `tests/z-enable-guard.sh`

```text
Checks: 9 PASS, 0 FAIL
RESULT: PASS
```

Covered: absent/zero `z_probe_ready`, real enable refusal, Z SE-ready
dry-run, and Z / Z SE bit isolation.

### 2.3 Z-family hardware tests

```text
tests/z-family-config.sh: SKIP (exit 77) - no Z-family card detected
tests/z-family-probe.sh:  SKIP (exit 77) - no Z/Zx/Z SE card in /proc/asound/cards
```

These are expected on this AE-9/ZxR host. They must be run on the Z SE probe
machine after `z_probe_ready` bit 4 is set.

## 3. Udev

`udevadm verify` on the source files:

```text
2 udev rules files have been checked.
  Success: 2
  Fail:    0
```

A generated fake-root Z SE enable was also verified:

```text
2 udev rules files have been checked.
  Success: 2
  Fail:    0
```

The generated `00-z-override.rules` matched only subsystem `0x0028`, with
`ATTR{driver_override}="snd-hda-codec-creative"` and `drivers_probe`.

## 4. Packaging

### 4.1 RPM

Both specs parse with `rpmspec -P`:

- `packaging/creative-ae9.spec`
- `packaging/creative-ae9-dkms.spec`

Z paths are installed and listed:

- `89-z-pipewire.rules` in the udev rules directory
- `creative-z.conf` in `profile-sets`
- `creative-z-output.conf` in `paths`
- `00-z-override.rules`, `89-z-pipewire.rules`, `creative-z.conf`,
  `creative-z-output.conf`, `README.md` under `creative-ae9/z/`
- `ae9-z-enable` in `%{_bindir}`

Removal behavior is present in both specs:

```text
/usr/bin/ae9-z-enable --disable || :
```

inside the `%preun` `$1 = 0` branch, before package files are removed.
Upgrades skip it.

### 4.2 DEB builder

Z-specific staging and removal are correct. A temporary source copy and a
fake `dpkg-deb` were used to inspect the package root:

```text
/usr/bin/ae9-z-enable
/usr/lib/udev/rules.d/89-z-pipewire.rules
/usr/share/alsa-card-profile/mixer/profile-sets/creative-z.conf
/usr/share/alsa-card-profile/mixer/paths/creative-z-output.conf
/usr/share/creative-ae9/z/{00-z-override.rules,89-z-pipewire.rules,
                          creative-z.conf,creative-z-output.conf,README.md}
```

The generated `DEBIAN/prerm` contains:

```sh
if [ "$1" = remove ] && { [ -e /etc/modprobe.d/ae0-z-override.conf ] || [ -e /etc/udev/rules.d/00-z-override.rules ]; }; then
	/usr/bin/ae9-z-enable --disable || true
fi
```

**FAIL (pre-existing, blocks a normal DEB build):**

`packaging/deb/build-deb.sh:34` runs:

```sh
install -m 644 "$SRC"/Makefile "$SRC"/*.c "$SRC"/*.h "$D/"
```

There are no top-level `*.h` files in this tree; all headers are under
`cards/`. The builder therefore stops before reaching the Z install lines:

```text
install: cannot stat '/home/darknik/work/zxr-final/*.h': No such file or directory
```

`packaging/creative-ae9-dkms.spec:60` has the same `Makefile *.c *.h` copy
pattern and does not copy `cards/`, so the DKMS RPM source payload is likely
broken for the same reason. This is not caused by the Z-enable commit, but a
full DEB verification cannot pass until it is fixed. Suggested fix: copy
`cards/` and remove the top-level `*.h` glob (or list the headers explicitly).
The Z-specific lines were verified with a temporary placeholder header and
are correct.

### 4.3 Removal summary

| Path | Behavior | Result |
| --- | --- | --- |
| `dkms-install.sh --remove` | calls source `z-enable --disable`, removes helper/staged/active files | PASS (inspection) |
| RPM `%preun` | calls `/usr/bin/ae9-z-enable --disable` on removal | PASS |
| DEB `prerm` | calls `/usr/bin/ae9-z-enable --disable` on removal | PASS |
| `restore-stock-audio.sh` | disables opt-in, removes files, clears Z override | PASS (inspection) |

## 5. Documentation consistency

Passing items:

- `docs/INSTALL-FROM-SOURCE.md` uses `ae9-z-enable` for the installed helper
  and `scripts/z/z-enable` for an uninstalled tree.
- The documented staged path `/usr/share/creative-ae9/z/` matches the
  installer/package.
- `docs/OPTIONS.md` documents `z_family` and the `z_probe_ready` bits
  (Z=1, Zx=2, Z SE=4, ZxR=8), matching the driver and helper.
- The card docs correctly say the current probe selects Z SE with
  `z_family=1` but the bring-up is still incomplete.

Fixes needed (docs only; not applied):

1. `docs/INSTALL-FROM-SOURCE.md:95` - the `--remove` paragraph still says it
   removes "(the ZxR modprobe option and rules, the PipeWire profile
   set/path...)" and never mentions the Z opt-in/helper/staged files. It
   should include `ae9-z-enable --disable` and the Z paths.
2. `docs/INSTALL-FROM-SOURCE.md:103` - the `--check` summary says it shows
   "the boot wiring and the ZxR firmware"; it should include the Z-family
   opt-in files too.
3. `docs/cards/ZSE.md:164` - still says "Do not install it until the driver
   id table/`z_family` opt-in accepts Z SE". `z_family` now accepts/selects
   Z SE; the real gate is `z_probe_ready` bit 4 and the S1 probe. The
   wording should match `docs/cards/ZSE.md:178-184`.
4. Safety bullets omit the `z_probe_ready` refusal:
   `docs/cards/Z.md:97`, `docs/cards/Zx.md:197`, and
   `docs/cards/ZSE.md:211` list `z_family` and install-line conflicts but not
   the selected-card `z_probe_ready` bit. The surrounding prose does mention
   it, so this is an internal inconsistency.

## 6. Limitations

- No Z / Zx / Z SE hardware is present; `z-family-config.sh` and
  `z-family-probe.sh` SKIP.
- The real `dkms-install.sh` install/remove and package install/removal were
  not run; they would alter `/etc`, sysfs and package state.
- The DEB builder was exercised only far enough to verify Z staging, using a
  temporary source copy with a placeholder `.h` to get past the pre-existing
  source-copy bug.
- No QEMU/VM, no driver source change.

## 7. Evidence

| Item | Evidence |
| --- | --- |
| Installer/helper | `scripts/dkms-install.sh:196-205,375-410,567-590,674-690,815-825` |
| Helper | `scripts/z/z-enable` |
| Fake-root tests | `tests/z-enable-test.sh`, `tests/z-enable-guard.sh` |
| Source restore | `scripts/restore-stock-audio.sh:64,92-100,122-131` |
| RPM non-DKMS | `packaging/creative-ae9.spec:65-83,99-105,121-143` |
| RPM DKMS | `packaging/creative-ae9-dkms.spec:75-94,116-128,139-172` |
| DEB | `packaging/deb/build-deb.sh:53-73,182-189` |
| udev source | `config/z/z/00-z-override.rules`, `config/z/z/89-z-pipewire.rules` |
| Docs | `docs/INSTALL-FROM-SOURCE.md`, `docs/OPTIONS.md`, `docs/cards/{Z,Zx,ZSE}.md` |

Back to [reverse-engineering index](README.md).
