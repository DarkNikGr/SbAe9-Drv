# 05aa — Removed ZxR flags and old `creative_zxr_*` paths

Status: audit complete, 2026-12-06, branch `sb-refactor`. Documentation and
script audit only: no driver source was edited, no module was built or
loaded, no hardware was touched, and no QEMU/VM was run.

Basis: `1fe477f` (`docs: R3 PASS, S1 GPIO risk and final gate`). All grep
counts and line numbers below are from that tree. The audit was run while
other workstreams were committing, so re-run the commands in §7 against
your own HEAD.

Audited names:

| Name | Kind |
| --- | --- |
| `zxr_winfw` | removed ZxR module option |
| `zxr_winfw_abi` | removed ZxR module option |
| `zxr_dsp_volume` | removed ZxR module option |
| `zxr_d0_wait` | removed ZxR module option / diagnostic |
| `zxr_volume_debug` | removed ZxR module option / debug log |
| `creative_zxr_*.c` | pre-refactor file paths |

## 1. Result

**The current tree has no live reference to any of the five removed
flags.** They are not module parameters, not read in source, and not
written by `config/`, `scripts/` or `packaging/`.

| Check | Result |
| --- | --- |
| `*.c` / `*.h` hits for the five names | **0** [E] |
| `config/`, `scripts/`, `packaging/`, `dkms.conf`, `Makefile` hits | **0** [E] |
| Live docs that still advertised a name as usable | 3 files fixed [E] |
| Historical records that mention a name | kept and marked [E] |
| Old `creative_zxr_*.c` paths outside historical records | **0** after fixes [E] |
| QEMU / hardware / module load | not run [E] |

Removal commits, from `git log -S<name> -- ':!docs'`:

| Name | Introduced | Removed |
| --- | --- | --- |
| `zxr_d0_wait` | `f06a53e` | `e1a6c3f` (`drop dead diagnostics`) |
| `zxr_volume_debug` | `8cbdef2` | `e1a6c3f` |
| `zxr_winfw` | `bb7732a` / `53d2aed` | `74237bf` (`Remove the Windows-firmware experiment`) |
| `zxr_winfw_abi` | `53d2aed` | `74237bf` |
| `zxr_dsp_volume` | `7055295` | `74237bf` |

The removal commit messages agree with the source: `e1a6c3f` says it
removed `zxr_d0_wait` and `zxr_volume_debug`; `74237bf` says it removed the
Windows-firmware experiment and the DSP-volume option.

## 2. Classification rule

* **Historical** — a record of a past branch, experiment, release or
  commit. It may name a removed flag or old path because that is the
  evidence being preserved. No reader should follow it as a current
  instruction. These files either carry an explicit marker, live under
  `docs/zxr-v2/` or `docs/dev/reverse/`, or are the changelog.
* **Live** — `OPTIONS.md`, `INSTALL-FROM-SOURCE.md`, `ZXR.md`,
  `DEVELOPING.md`, `TROUBLESHOOTING.md`, `USING.md`, `cards/*`,
  `config/`, `scripts/`, `packaging/`, the build files, and the test
  runner. A live file must not tell a reader to use a removed flag or a
  nonexistent path.
* **Historical note pinned to a commit** — `tests/zxr-dbpro-hotplug.md`.
  It is not a runbook; it is evidence written against `71e1ef3`. Kept,
  with a one-line caveat added.

## 3. Per-flag audit

### `zxr_winfw`

| File | Lines | Class | Action |
| --- | ---: | --- | --- |
| `docs/ZXR-WINDOWS-FIRMWARE.md` | 3, 31, 38–40, 44, 55, 71, 141–180, 222–246, 270–301 (28 hits) | historical, marked at top | kept |
| `docs/zxr-v2/findings/14-win-firmware-routing.md` | 347–349, 355, 376, 391, 406, 437 (8) | historical branch findings | kept |
| `docs/zxr-v2/findings/15-final-parity.md` | 30, 93, 107, 178 (4) | historical gap matrix | kept |
| `docs/zxr-v2/findings/18-commander-verification.md` | 230 (1) | historical | kept |
| `docs/zxr-v2/17-windows-trace-plan.md` | 102 (1) | historical plan | kept |
| `docs/zxr-v2/TASKS.md` | 347 (1) | historical task table | kept |
| `CHANGELOG.md` | 35, 41 (2) | historical release log | kept |
| `docs/OPTIONS.md` | 133, 290 (2) | live | already labelled removed; kept in “Removed from the current tree” |
| `docs/dev/REFACTOR-PLAN.md` | 133 (1) | live plan | **fixed**: “keep” changed to “removed in `74237bf`” |

### `zxr_winfw_abi`

| File | Lines | Class | Action |
| --- | ---: | --- | --- |
| `docs/ZXR-WINDOWS-FIRMWARE.md` | 3, 38–40, 44, 55, 71, 162–167, 180, 222, 240, 293–301 (17) | historical, marked | kept |
| `docs/zxr-v2/findings/14-win-firmware-routing.md` | 349 (1) | historical | kept |
| `CHANGELOG.md` | 41 (1) | historical | kept |
| `docs/OPTIONS.md` | 133, 290 (2) | live | already labelled removed |
| `docs/dev/REFACTOR-PLAN.md` | 133 (1) | live plan | **fixed** with `zxr_winfw` |

### `zxr_dsp_volume`

| File | Lines | Class | Action |
| --- | ---: | --- | --- |
| `docs/zxr-v2/findings/18-commander-verification.md` | 78, 85, 132, 230, 337 (5) | historical A/B evidence | kept |
| `docs/dev/reverse/03-hda-verbs.md` | 161–162 (2) | historical reverse note; already says “not in the current tree” | kept |
| `docs/dev/REFACTOR-PLAN.md` | 133 (1) | live plan | **fixed** as removed in `74237bf` |
| `docs/OPTIONS.md` | 296 (1) | live | **added** to “Removed from the current tree” |

There was no live OPTIONS entry for this flag before the audit, so an old
`modprobe.d` line was undocumented. The new entry closes that gap.

### `zxr_d0_wait`

| File | Lines | Class | Action |
| --- | ---: | --- | --- |
| `docs/zxr-v2/findings/10-install-model.md` | 531, 826 (2) | historical install model | kept |
| `docs/dev/REFACTOR-PLAN.md` | 123 (1) | live plan | **fixed**: marked removed in `e1a6c3f` |
| `docs/OPTIONS.md` | 299 (1) | live | **added** to “Removed from the current tree” |
| `docs/ZXR.md` | 902 (1) | live runbook | **fixed**: the addon section that used it is now marked historical |

The removed addon helper was the only live consumer. Its rediscovery is
covered in §6.

### `zxr_volume_debug`

| File | Lines | Class | Action |
| --- | ---: | --- | --- |
| `docs/dev/REFACTOR-PLAN.md` | 125 (1) | live plan | **fixed**: marked removed in `e1a6c3f` |
| `docs/OPTIONS.md` | 301 (1) | live | **added** to “Removed from the current tree” |

No historical finding outside the plan mentions it; the A/B result it
served is recorded in `docs/zxr-v2/findings/18-commander-verification.md`.

## 4. Old `creative_zxr_*.c` paths

After the fixes, every remaining hit is inside a historical record:

| Area | Files | Hits | Class |
| --- | --- | ---: | --- |
| `docs/zxr-v2/findings/` | 02, 03, 04, 05, 06, 07, 08, 10, 11, 12, 13, 14, 15, 18, 19 | 176 | historical branch findings |
| `docs/zxr-v2/17-windows-trace-plan.md` | 1 | 1 | historical |
| `docs/dev/reverse/` | 01h, 01l, 01n, 01o, 02n, 02o, 02p, 02q, 03, 03j, 03k, 04f, 04k, 04n, RENAMES | 25 | historical reverse records |
| `tests/zxr-dbpro-hotplug.md` | 1 | 15 | historical note pinned to `71e1ef3`; caveat added |

No live doc, config file, script, package spec, `dkms.conf` or `Makefile`
names an old `creative_zxr_*.c` path. The current card paths are
`cards/z/zxr/zxr_{core,pcm,dsp,seq,infx,outfx}.c`.

Live stale references fixed during the audit:

| File | Change |
| --- | --- |
| `docs/dev/REFACTOR-PLAN.md` §3 | “Now” column explicitly labelled pre-refactor; states the old `creative_zxr_*.c` paths no longer exist |
| `tests/zxr-testsuite.sh` | comment `creative_zxr_outfx.c` → `cards/z/zxr/zxr_outfx.c` |
| `tests/zxr-dbpro-hotplug.md` | revision note now says the cited `creative_zxr_*.c` paths are pre-refactor and map to `cards/z/zxr/zxr_*.c` |
| `docs/ZXR-WINDOWS-FIRMWARE.md` | historical extractor path corrected from `scripts/z/zxr/...` to its actual old location, `scripts/zxr-extract-win-firmware.py` |

## 5. Live instruction fixes

| File | Stale statement before | Now |
| --- | --- | --- |
| `docs/OPTIONS.md` | only `zxr_winfw`/`zxr_winfw_abi` listed as removed | also lists `zxr_dsp_volume`, `zxr_d0_wait`, `zxr_volume_debug` and says none is read |
| `docs/dev/REFACTOR-PLAN.md` §5 | “`zxr_winfw`, `zxr_winfw_abi` — keep; they select the opt-in Windows firmware, not dead.” | removed, with the removal commit |
| `docs/ZXR.md` | told the reader to build and boot the early addon and add `zxr_acm=` | persistent recipe is the supported path; addon marked historical and non-working |
| `scripts/z/zxr/zxr-initramfs-addon.sh` | installed a missing `zxr-early-probe.sh` and checked the removed `zxr:` parameter | marked `HISTORICAL`, refuses to build, and points at the persistent recipe |
| `scripts/restore-stock-audio.sh`, `scripts/dkms-install.sh` | named the deleted `toggle-ae9-mode.sh` in live comments | reworded to “older pre-refactor helper”; behaviour unchanged |
| `docs/ZXR-WINDOWS-FIRMWARE.md` | extractor path had been moved by an earlier refactor, so the historical record cited the wrong old path | corrected; still marked historical |

`docs/ZXR-WINDOWS-FIRMWARE.md` remains the detailed historical record for
`zxr_winfw` and `zxr_winfw_abi`, including the removed ABI writes, the
extractor and the rollback. Its commands are explicitly non-current.

## 6. `config/`, `scripts/`, `packaging/` verification

Commands:

```sh
grep -rn -E 'zxr_winfw|zxr_dsp_volume|zxr_d0_wait|zxr_volume_debug' \
    config scripts packaging dkms.conf Makefile
# no output, rc 1
```

Result: **no removed parameter is written or documented as current by any
config, script or package file.** [E]

Referenced-path sweep over the same files:

```sh
python3 - <<'PY'
import os, re
roots = ['config','scripts','packaging','dkms.conf','Makefile']
pat = re.compile(r'(?<![\w/])((?:cards|scripts|config|docs|tests|packaging|tools)/'
                 r'[A-Za-z0-9_./+@-]*?\.(?:c|h|sh|py|md|conf|rules|service|lua|spec|txt|wav|bin|patch|ko)\b)')
files = [r for r in roots if os.path.isfile(r)]
for r in roots:
    if os.path.isdir(r):
        files += [os.path.join(dp, f) for dp, _, fs in os.walk(r) for f in fs]
missing = {}
for f in files:
    text = open(f, errors='ignore').read()
    for m in pat.finditer(text):
        p = m.group(1)
        if not os.path.exists(p):
            missing.setdefault(p, []).append(f)
for p, fs in sorted(missing.items()):
    print('MISSING', p, '<-', ', '.join(sorted(set(fs))[:4]))
PY
```

Remaining output is explained:

| Reported path | Verdict |
| --- | --- |
| `config/pipewire/pipewire.conf`, `config/wireplumber/...` | false positives: these are `~/.config/...` example paths, not repository files |
| `docs/dev/reverse/05aa-removed-flags.md` | this file; created after the sweep |
| `scripts/zxr-early-probe.sh` | intentional negative check in the historical addon guard; the file is removed |

No packaging file references a removed flag. The DKMS source copy still
uses `creative*.c` plus `cards/`; both exist in the current tree, and
`packaging/deb/build-deb.sh` and the DKMS spec copy `cards/` as well.

## 7. Reproduction

```sh
cd /home/darknik/work/zxr-final

# 1. Source of truth: no removed flag is a module parameter.
grep -rn --include='*.c' --include='*.h' \
    -E 'zxr_winfw|zxr_dsp_volume|zxr_d0_wait|zxr_volume_debug' .
# expect no output

# 2. Current parameter list.
modinfo -F parm ./snd-hda-codec-creative.ko | cut -d: -f1 | sort

# 3. Config / script / packaging references.
grep -rn -E 'zxr_winfw|zxr_dsp_volume|zxr_d0_wait|zxr_volume_debug' \
    config scripts packaging dkms.conf Makefile
# expect no output

# 4. Old card paths outside historical records.
grep -rn --exclude-dir=.git -E 'creative_zxr_[a-z_]+\.(c|h)' . \
    | grep -v '^./docs/zxr-v2/' \
    | grep -v '^./docs/dev/reverse/' \
    | grep -v '^./tests/zxr-dbpro-hotplug.md'
# expect no output

# 5. Syntax of the touched scripts.
bash -n scripts/z/zxr/zxr-initramfs-addon.sh
bash -n scripts/restore-stock-audio.sh
bash -n scripts/dkms-install.sh
bash -n tests/zxr-testsuite.sh
```

Expected `modinfo` parameter list at this commit (26 in the release build,
33 declarations including `AE9_TEST`-only ones) does not contain any
audited name.

## 8. Historical records retained

These files keep the removed names on purpose; do not “clean” them:

* `docs/ZXR-WINDOWS-FIRMWARE.md` — full experiment record, marked at the
  top and again at the extractor/test list.
* `docs/zxr-v2/**` — branch work log, findings and gap matrix; historical
  by branch and purpose.
* `docs/dev/reverse/**` — reverse-engineering records, including
  `03-hda-verbs.md`, which already states `zxr_dsp_volume` is absent.
* `CHANGELOG.md` — release history for the waves that introduced the
  experiments.
* `tests/zxr-dbpro-hotplug.md` — preparation note pinned to `71e1ef3`,
  now with an explicit pre-refactor path caveat.

## 9. Follow-ups outside this audit

1. The early initramfs addon is now guarded but not functional. If it is
   wanted again, it needs a new probe helper that binds the ZxR without the
   removed `zxr` module parameter; until then the persistent udev/modprobe
   recipe is the supported path.
2. `docs/dev/FLAGS.md` lists today's parameters only and needs no change;
   re-run the §7 grep if a future refactor removes another option.
3. The old `creative_zxr_*.c` references in `docs/zxr-v2/` are evidence
   tied to their branch. Rewriting them would break line references in the
   findings; leave them historical.

No driver source was changed for this audit.
