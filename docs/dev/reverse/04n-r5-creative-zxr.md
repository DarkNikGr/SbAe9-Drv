# 04n — R5: `creative_zxr_*` family API naming

Status: plan + apply-checkable rename patch, 2026-12-06. This file is the
only deliverable. No repository source was edited, no module was loaded,
and no QEMU/VM/hardware was used.

Basis: `6fb1b2b` (`z: move ZxR data to cards/z/zxr/zxr_data.c (R3 data)`).
The repository advanced to docs-only `ed0967a` while this workstream ran;
the driver source is identical at both commits, and the patch applies to
both. All counts below are from a clean clone checked out at `6fb1b2b`.

Legend: **[E]** observed (apply/build/audit), **[D]** derived,
**[?]** unverified (hardware).

---

## 0. Result

The audit at `6fb1b2b` is **FAIL, 165 offending lines** = 163 token lines
+ 2 direct-include lines, with 3 of 9 family files clean. That is the R1 +
R2 + R3-data-move state, not the 29-line forecast: the published R3 commit
is the data-ownership half only.

There are **20 distinct `creative_zxr_*` strings** in the driver source
(`*.c`/`*.h`): 18 live identifiers and 2 stale file-name comments. R5's
decision:

| Decision | Count | Symbols |
| --- | ---: | --- |
| Rename to `z_*` (family-facing API) | 16 | bind/unbind/stop playback, recover/prepare capture, prepare WUH, monitor sync, BDL fill, speaker follow, hold reset, release DMA, DBpro ready/wake, line-in prepare/restore, xcap desc |
| Stay card-only in `cards/z/zxr/` | 2 | `creative_zxr_pcm_init`, `creative_zxr_optical_shutdown` |
| Exempt / comment only | 2 | `creative_zxr_core.c`, `creative_zxr_infx.c` (stale file names) |

The 29 audited `creative_zxr_*` lines come from 11 of the 16 family
functions, because the other five are called only from
`cards/common/pcm.c`, which the audit does not scan.

Outcome of the proposed patch:

| Check | Result |
| --- | --- |
| Source patch size | 14 files, 77 changed lines (75 identifier occurrences + 2 comment fixes), `77 insertions / 77 deletions` [E] |
| `git apply --check` at `6fb1b2b` | **rc 0** [E] |
| `git apply --check` at `ed0967a` | **rc 0** [E] |
| `git diff --check` | **rc 0** [E] |
| Build `make -j$(nproc)` | **rc 0**, 9,217,656-byte `.ko` [E] |
| Build `make W=1` | **rc 0**, only the pre-existing `ae9_core.c:593` `-Wformat-truncation` warning [E] |
| Audit after R5 only | **FAIL, 136** = 134 token + 2 include [E] |
| Audit after full R3 + R5 | **PASS, 0** [D] |
| QEMU / live card | not run [E] |

The key correction to [RENAMES.md](RENAMES.md) is that a clean audit needs
**full R3 (function + include remainder) plus R5**, not R5 alone. At
`6fb1b2b`, R5 removes the 29 `creative_zxr_*` lines and leaves 136 R3
lines.

---

## 1. Basis and reproduction

The audit is source-only:

```sh
cd /home/darknik/work/zxr-final
tests/z-family-names.sh ; echo "exit=$?"
```

Observed at `6fb1b2b`:

```text
Z-family name audit
...
Files checked: 9; clean: 3; offending lines: 165
RESULT: FAIL
exit=1
```

The patch work was done in temporary clones, never in the repository:

```sh
git clone /home/darknik/work/zxr-final /tmp/opencode/r5-src
cd /tmp/opencode/r5-src
git checkout 6fb1b2b
git apply /path/to/extracted-04n-source.patch
make -j$(nproc)
tests/z-family-names.sh
```

`git apply --check` and the build were repeated on clean clones at
`6fb1b2b` and on the docs-only `ed0967a`. No repository file other than
this report was written.

---

## 2. Audit at `6fb1b2b` (R1 + R2 + R3 data move)

### 2.1 Per file

| File | token | include | total | note |
| --- | ---: | ---: | ---: | --- |
| `cards/z/z_cards.c` | 6 | 0 | 6 | 2 `ZXR_*` + 4 card data pointers |
| `cards/z/z_core.c` | 89 | 0 | 89 | 61 upper + 20 lower + 8 `creative_zxr_*` |
| `cards/z/z_fx.c` | 37 | 0 | 37 | 6 upper + 27 lower + 4 `creative_zxr_*` |
| `cards/z/z.h` | 2 | 0 | 2 | 2 card profile externs |
| `cards/z/z_pcm.c` | 24 | 1 | 25 | 3 upper + 8 lower + 13 `creative_zxr_*` + include |
| `cards/z/z_seq.c` | 5 | 1 | 6 | 1 lower + 4 `creative_zxr_*` + include |
| `cards/z/z_dsp.c` | 0 | 0 | 0 | clean |
| `cards/z/z_family.c` | 0 | 0 | 0 | clean (allowed include order) |
| `cards/z/z/z_route.c` | 0 | 0 | 0 | clean |
| **total** | **163** | **2** | **165** | 3/9 clean |

The two direct includes are still:

```text
cards/z/z_pcm.c:1059:#include "zxr/zxr_pcm.c"
cards/z/z_seq.c:1219:#include "zxr/zxr_seq.c"
```

### 2.2 Category split

| Category | Lines | Owner / workstream |
| --- | ---: | --- |
| card-only `ZXR_*` (uppercase) | 72 | R3 function/remainder |
| card-only `zxr_*` (lowercase, not `creative_zxr_`) | 62 | R3 function/remainder |
| `creative_zxr_*` | 29 | **R5 (this report)** |
| direct `zxr` includes | 2 | R3 include-order remainder |
| **total** | **165** | |

Before R3 data, the corresponding split was 72 uppercase + 80 lowercase +
29 `creative_zxr_*` + 2 includes = 183 after R1. R3 data moved 18 lowercase
lines out of the family files, leaving 165. The R3 data commit therefore
does **not** produce the 29-line state; the R3 function/include remainder
must clear the 136 non-R5 lines first.

---

## 3. Full `creative_zxr_*` inventory

"Audited" is the number of offending *lines in the scanned family files*
(`cards/z/z_*.c`, `cards/z/z.h`, `cards/z/z/z_*.c`), not total occurrences.
"Family API" means at least one reference is outside `cards/z/zxr/` and
`cards/common/creative.h`.

| # | Symbol | Definition | Main references | Owner | Audited | R5 decision |
| ---: | --- | --- | --- | --- | ---: | --- |
| 1 | `creative_zxr_bdl_fill` | `z_pcm.c:605` | `z_pcm.c:638,850`; `common/pcm.c:3183,3355`; `creative.h:593` | Family API | 3 | `z_bdl_fill` |
| 2 | `creative_zxr_bind_playback` | `z_core.c:411` | `z_pcm.c:877`; `creative.h:584` | Family API | 2 | `z_bind_playback` |
| 3 | `creative_zxr_dbpro_ready` | `zxr/zxr_core.c:115` | `zxr/zxr_core.c:211`; `common/pcm.c:3259`; `zxr/zxr_pcm.c:33` comment; `creative.h:581` | Family API (card impl.) | 0 | `z_dbpro_ready` |
| 4 | `creative_zxr_hold_reset` | `zxr/zxr_core.c:589` | `zxr/zxr_core.c:618,880`; `z_pcm.c:486`; `creative.h:577` | Family API (card impl.) | 1 | `z_hold_reset` |
| 5 | `creative_zxr_line_in_prepare` | `zxr/zxr_seq.c:332` | `common/pcm.c:3324`; `creative.h:591` | Family API (card impl.) | 0 | `z_line_in_prepare` |
| 6 | `creative_zxr_line_in_restore` | `zxr/zxr_seq.c:359` | `common/pcm.c:3221`; `creative.h:592` | Family API (card impl.) | 0 | `z_line_in_restore` |
| 7 | `creative_zxr_monitor_sync` | `z_seq.c:457` | `z_pcm.c:396`; `creative.h:590` | Family API | 2 | `z_monitor_sync_pcm` |
| 8 | `creative_zxr_optical_shutdown` | `zxr/zxr_pcm.c:249` | `zxr/zxr_core.c:828`; `creative.h:582` | Card-only | 0 | **stay card-only** |
| 9 | `creative_zxr_pcm_init` | `zxr/zxr_pcm.c:147` | `zxr/zxr_core.c:889` (`.pcm_init` ops); `creative.h:576` | Card-only | 0 | **stay card-only** |
| 10 | `creative_zxr_prepare_capture` | `z_seq.c:607` | `z_pcm.c:886`; `creative.h:588` | Family API | 2 | `z_prepare_capture` |
| 11 | `creative_zxr_prepare_wuh` | `z_seq.c:831` | `z_pcm.c:880`; `creative.h:589` | Family API | 2 | `z_prepare_wuh` |
| 12 | `creative_zxr_recover_capture` | `z_seq.c:982` | `z_core.c:1150`; `z_pcm.c:845`; `creative.h:587` | Family API | 3 | `z_recover_capture` |
| 13 | `creative_zxr_release_dma` | `z_pcm.c:543` | `creative_core.c:4586`; `zxr/zxr_core.c:599`; `creative.h:578` | Family API | 1 | `z_release_dma` |
| 14 | `creative_zxr_spk_follow` | `z_fx.c:1029` | `ae/ae_fx.c:1565`; `creative.h:799` | Family API | 1 | `z_spk_follow` |
| 15 | `creative_zxr_stop_playback` | `z_pcm.c:425` | `z_core.c:998,1034`; `z_fx.c:1195,1267,1330`; `creative.h:583` | Family API | 6 | `z_stop_playback` |
| 16 | `creative_zxr_unbind_playback` | `z_core.c:387` | `z_core.c:422,461,1002`; `z_pcm.c:400,756`; `creative.h:586` | Family API | 6 | `z_unbind_playback` |
| 17 | `creative_zxr_wake_dbpro_node` | `zxr/zxr_seq.c:92` | `zxr/zxr_core.c:133`; `zxr/zxr_pcm.c:208,212,214`; `common/pcm.c:3265-3268`; `creative.h:579` | Family API (card impl.) | 0 | `z_wake_dbpro_node` |
| 18 | `creative_zxr_xcap_desc` | `zxr/zxr_pcm.c:278` | `common/pcm.c:3034`; `zxr/zxr_data.c:110` (`.xcap_desc` ops); `zxr/zxr.h:50` | Family API (card impl.) | 0 | `z_xcap_desc` |
| 19 | `creative_zxr_core` | comment in `zxr/zxr_seq.c:4` | stale file-name reference; file is `zxr_core.c` | Exempt | 0 | fix comment |
| 20 | `creative_zxr_infx` | comment in `z.h:144` | stale file-name reference; no such file | Exempt | 0 | fix comment |

Audited lines from the 11 family-file symbols:

```text
unbind 6 + stop 6 + bdl 3 + recover 3 + bind 2 + monitor 2 +
prepare_capture 2 + prepare_wuh 2 + hold 1 + release_dma 1 + spk 1 = 29
```

The five family-facing symbols with 0 audited lines
(`dbpro_ready`, `wake_dbpro_node`, `line_in_prepare`, `line_in_restore`,
`xcap_desc`) are still renamed so the family API does not keep the
`creative_zxr_` prefix. Their callers are `cards/common/pcm.c` and the
card ops tables, which the audit does not scan.

---

## 4. Decision rules applied

1. **Called outside `cards/z/zxr/` ⇒ family API ⇒ `z_*`.** This covers all
   16 rows marked Family API, including the DBpro/line-in helpers whose
   implementation stays in the card folder. Rule 4 of RENAMES.md
   (`ZxR-only functions are reached through ops, not called from family
   files`) is a structural goal; R5 is naming-only and does not add the
   ops hooks. The names no longer claim a card-only owner, and a later
   ops-routing change can move the implementation without another rename.
2. **Only referenced from `cards/z/zxr/` (plus its declaration) ⇒
   card-only ⇒ keep.** `creative_zxr_pcm_init` is the `.pcm_init` ops
   implementation; `creative_zxr_optical_shutdown` is called only by
   `zxr_core.c`. Both live in `cards/z/zxr/`, which the audit does not
   scan. They keep their names. Their prototypes are still in
   `cards/common/creative.h` (which includes `zxr.h`); moving those two
   declarations to `zxr.h` is an ownership cleanup for R3/R4, not needed
   for the audit.
3. **Comments are not hits.** The scanner strips comments before matching.
   The two stale file-name references are fixed in the patch so a
   source-only grep no longer reports dead names.
4. **No blanket `creative_zxr_` exemption.** A prefix exemption would also
   hide a card-only function or a `creative_zxr_` token copied into a
   family file. Renaming the family API is stronger and matches RENAMES
   rule 2.

### 4.1 Name collisions

`z_monitor_sync` already exists as the static helper in `z_seq.c:435` and
is called from `z_seq.c`, `z_core.c`, `z_fx.c` and `zxr/zxr_core.c`. The
public wrapper `creative_zxr_monitor_sync` therefore becomes
**`z_monitor_sync_pcm`**, not `z_monitor_sync`. All other targets were
checked unique in the tree:

```text
z_bdl_fill z_bind_playback z_dbpro_ready z_hold_reset z_line_in_prepare
z_line_in_restore z_monitor_sync_pcm z_prepare_capture z_prepare_wuh
z_recover_capture z_release_dma z_spk_follow z_stop_playback
z_unbind_playback z_wake_dbpro_node z_xcap_desc
```

The build confirms there is no macro/type collision.

---

## 5. Apply-checkable rename patch

The patch in Appendix A is a literal `git diff` against `6fb1b2b`. It
changes 14 files and 77 lines (75 identifier occurrences plus the two
stale comment lines); it does not touch docs, tests, card behavior, or the
two card-only names.

Files touched:

```text
cards/ae/ae_fx.c
cards/common/creative.h
cards/common/pcm.c
cards/z/z.h
cards/z/z_core.c
cards/z/z_fx.c
cards/z/z_pcm.c
cards/z/z_seq.c
cards/z/zxr/zxr.h
cards/z/zxr/zxr_core.c
cards/z/zxr/zxr_data.c
cards/z/zxr/zxr_pcm.c
cards/z/zxr/zxr_seq.c
creative_core.c
```

Observed gates:

```text
git diff --check                                  rc 0
git apply --check            (6fb1b2b)            rc 0
git apply --check            (ed0967a, docs-only) rc 0
make -j$(nproc)                                   rc 0
make W=1 -j$(nproc)                               rc 0
```

The `W=1` build has one warning, the pre-existing
`cards/ae/ae9/ae9_core.c:593:57` `-Wformat-truncation` report (also noted
in `03i`), not from this patch. The built module is 9,217,656 bytes; BTF
generation is skipped because `/usr/src/kernels/7.3.6-200.fc44.x86_64` has
no `vmlinux`. No module load or runtime test was performed.

### 5.1 Audit after the R5 patch only

Still **FAIL** at `6fb1b2b`:

```text
Files checked: 9; clean: 3; offending lines: 136
RESULT: FAIL
```

Per file:

| File | token | include | total |
| --- | ---: | ---: | ---: |
| `cards/z/z_cards.c` | 6 | 0 | 6 |
| `cards/z/z_core.c` | 81 | 0 | 81 |
| `cards/z/z_fx.c` | 33 | 0 | 33 |
| `cards/z/z.h` | 2 | 0 | 2 |
| `cards/z/z_pcm.c` | 11 | 1 | 12 |
| `cards/z/z_seq.c` | 1 | 1 | 2 |
| **total** | **134** | **2** | **136** |

There are **0** `creative_zxr_*` hits in the scanned files. The remaining
136 are the R3 function/include remainder: 72 card-only `ZXR_*` + 62
card-only `zxr_*` + 2 includes.

---

## 6. `tests/z-family-names.sh` exemption update

Decision: **no functional exemption**. The family-facing prefix is gone
after R5; the only remaining `creative_zxr_*` identifiers are card-only and
outside the scanned set. Adding a `creative_zxr_` prefix exemption would
mask the exact leak the audit is meant to catch.

Appendix B updates the script's exemption documentation only (proposed,
not applied; this workstream writes only this report):

- the header records that R5 renamed the family API and that a
  `creative_zxr_` token in a family file remains a failure;
- the `chip->zxr.*` stripping comment explains why `creative_zxr_*` is
  deliberately **not** stripped.

No awk matching logic changes. The patch applies to `6fb1b2b` with
`git apply --check` rc 0 [E].

Rejected alternative (not applied): one could add
`gsub(/creative_zxr_/, "", out)` next to the `chip->zxr.` line and leave
all 18 identifiers in place. That would make the audit count fall by 29
without an API cleanup, but it also exempts card-only names if family code
starts calling them, so it is weaker than the rename. If a reviewer prefers
that route, the RENAMES §R5 text would need to say the prefix is an
accepted exception; this report recommends the rename patch instead.

---

## 7. `RENAMES.md` update

Appendix B also contains the proposed RENAMES.md edits:

- §Accepted exceptions: `creative_zxr_*` is not exempt by prefix; the two
  card-local names are outside the scanned set.
- §C. Keep as-is: replace the old "separate R5 pass" bullet with the two
  card-only names; the family-facing API is R5's rename.
- §R5: record the real inventory (18 identifiers + 2 comments), the 16
  renames, the 2 card-only stays, the `z_monitor_sync_pcm` collision, the
  fact that the 29 lines come from 11 symbols, and the verified patch
  results.

The edits apply to `6fb1b2b` (and `ed0967a`) with `git apply --check` rc 0
[E].

---

## 8. Expected audit after R1 + R2 + R3 + R5

R1 and R2 are already in the tree (`71e446d`, `b358a62`). R3 at `6fb1b2b`
is the data move only. The full sequence is:

| State | Offending lines | Breakdown |
| --- | ---: | --- |
| `b358a62` (R2) | 688 | 686 token + 2 include |
| after R1 (`71e446d`) | 183 | 181 token + 2 include |
| after R1+R2+R3 data (`6fb1b2b`) | 165 | 163 token + 2 include |
| after R5 on `6fb1b2b` | 136 | 134 token + 2 include |
| after full R3 remainder | 29 | 29 `creative_zxr_*` token |
| after full R3 + R5 | **0** | **RESULT: PASS, exit 0** |

The arithmetic for PASS is:

```text
165 (163 token + 2 include)
  - 29  creative_zxr_* (R5)
  - 136 R3 remainder (72 uppercase + 62 lowercase + 2 includes)
  = 0
```

Full R3 must therefore do all of the following; R5 alone cannot reach
PASS:

1. Move/rename the remaining card-only helpers and macros in `z_core.c`,
   `z_fx.c`, `z_pcm.c`, `z_seq.c` and `z.h` (72 uppercase + 62 lowercase
   lines).
2. Clear `z_cards.c` as well. Its 6 lines are `Z_ZXR_Z_CAPS` (2) and the
   five descriptor pointer names `zxr_fx_profile`, `zxr_pcm_profile`,
   `zxr_seq_hw`, `zxr_pincfgs`, `zxr_optical` (four lines). The descriptor
   may keep card-owned data, but the names in the family table must not
   contain `zxr_`; use family aliases or move the reference behind a
   helper.
3. Remove the two direct includes from `z_pcm.c` and `z_seq.c` and settle
   the `pcm.o` statics/include-order blocker recorded in `03i`.
4. Do not introduce a `zxr_`-named alias; the audit scans the family files,
   not the card folder.

When those land, the R5 patch in Appendix A leaves no `creative_zxr_*`
token in the scanned set and the audit reports:

```text
Files checked: 9; all clean
RESULT: PASS
exit=0
```

R5 is naming-only and does not change the call graph, control order, PCM
map, or register writes. The build and static audit are the only gates
claimed here; live ZxR acceptance remains a separate R4 gate.

---

## 9. Residual notes

- **Card-only prototypes.** `creative_zxr_pcm_init` and
  `creative_zxr_optical_shutdown` are still declared in
  `cards/common/creative.h`. That header includes `cards/z/zxr/zxr.h`, so
  moving the two declarations to `zxr.h` is safe but is an ownership change,
  not a naming requirement. It can ride with the R3 function split.
- **Ops routing.** `dbpro_ready`, `wake_dbpro_node`, `line_in_prepare`,
  `line_in_restore` and `xcap_desc` are called from `cards/common/pcm.c`
  under `creative_is_zxr()` guards. Renaming them to `z_*` satisfies the
  audit; routing them through the card profile/ops is the cleaner
  follow-up and would remove ZxR knowledge from common PCM.
- **`z_monitor_sync_pcm`** is a wrapper that takes `chip->z.mutex`; the
  static helper `z_monitor_sync` assumes the lock is held. Keep that
  distinction when touching the PCM close path.
- **Stale comments.** `zxr/zxr_seq.c` said "Included by
  creative_zxr_core.c" and `z.h` said "see creative_zxr_infx.c"; both files
  are fixed in the patch to `zxr_core.c` and `zxr_data.c`.
- **No behavior claim.** The patch only replaces identifiers. The compiled
  module and source-level audit are clean, but no live ZxR playback/capture
  regression was run for this report.

---

## Appendix A — source rename patch (apply to `6fb1b2b`)

Extract the block below to a file (for example `04n-source.patch`) and run
`git apply --check 04n-source.patch` from the repository root.

```diff
diff --git a/cards/ae/ae_fx.c b/cards/ae/ae_fx.c
index 1f0f11a..caa8f44 100644
--- a/cards/ae/ae_fx.c
+++ b/cards/ae/ae_fx.c
@@ -1562,7 +1562,7 @@ void creative_fx_spk_follow(struct creative_chip *chip, unsigned int channels)
 	unsigned int want = fx->spk, i;
 
 	if (creative_is_zxr(chip)) {
-		creative_zxr_spk_follow(chip, channels);
+		z_spk_follow(chip, channels);
 		return;
 	}
 
diff --git a/cards/common/creative.h b/cards/common/creative.h
index f52d726..edcd1ef 100644
--- a/cards/common/creative.h
+++ b/cards/common/creative.h
@@ -574,23 +574,23 @@ struct creative_chip {
 
 extern const struct creative_board creative_board_zxr;
 int creative_zxr_pcm_init(struct creative_chip *chip);
-int creative_zxr_hold_reset(struct creative_chip *chip);
-void creative_zxr_release_dma(struct creative_chip *chip);
-int creative_zxr_wake_dbpro_node(struct creative_chip *chip, u8 nid,
+int z_hold_reset(struct creative_chip *chip);
+void z_release_dma(struct creative_chip *chip);
+int z_wake_dbpro_node(struct creative_chip *chip, u8 nid,
 				ktime_t deadline, bool *stayed_asleep);
-int creative_zxr_dbpro_ready(struct creative_chip *chip);
+int z_dbpro_ready(struct creative_chip *chip);
 void creative_zxr_optical_shutdown(struct creative_chip *chip);
-int creative_zxr_stop_playback(struct creative_chip *chip, bool reprepare);
-int creative_zxr_bind_playback(struct creative_chip *chip, u16 format,
+int z_stop_playback(struct creative_chip *chip, bool reprepare);
+int z_bind_playback(struct creative_chip *chip, u16 format,
 			       u8 tag, unsigned int rate);
-int creative_zxr_unbind_playback(struct creative_chip *chip);
-int creative_zxr_recover_capture(struct creative_chip *chip);
-int creative_zxr_prepare_capture(struct creative_chip *chip, u8 binding);
-int creative_zxr_prepare_wuh(struct creative_chip *chip);
-void creative_zxr_monitor_sync(struct creative_chip *chip);
-int creative_zxr_line_in_prepare(struct creative_chip *chip);
-void creative_zxr_line_in_restore(struct creative_chip *chip);
-int creative_zxr_bdl_fill(__le32 *bdl, unsigned int period,
+int z_unbind_playback(struct creative_chip *chip);
+int z_recover_capture(struct creative_chip *chip);
+int z_prepare_capture(struct creative_chip *chip, u8 binding);
+int z_prepare_wuh(struct creative_chip *chip);
+void z_monitor_sync_pcm(struct creative_chip *chip);
+int z_line_in_prepare(struct creative_chip *chip);
+void z_line_in_restore(struct creative_chip *chip);
+int z_bdl_fill(__le32 *bdl, unsigned int period,
 			  unsigned int periods, dma_addr_t addr,
 			  unsigned int max_entries);
 
@@ -796,7 +796,7 @@ void creative_fx_unmute(struct creative_chip *chip);
 void creative_fx_hp_work(struct work_struct *w);
 void creative_fx_spk_follow(struct creative_chip *chip, unsigned int channels);
 void creative_fx_spk_follow_work(struct work_struct *w);
-void creative_zxr_spk_follow(struct creative_chip *chip, unsigned int channels);
+void z_spk_follow(struct creative_chip *chip, unsigned int channels);
 void creative_dsp_switch_kick(struct creative_chip *chip);
 void creative_dsp_mode(struct creative_chip *chip, bool dsp);
 void creative_dsp_mode_start(struct creative_chip *chip, u16 format);
diff --git a/cards/common/pcm.c b/cards/common/pcm.c
index 623f7db..bec1631 100644
--- a/cards/common/pcm.c
+++ b/cards/common/pcm.c
@@ -3031,7 +3031,7 @@ static const struct creative_xcap *creative_xcap_desc(const struct creative_chip
 {
 	if (creative_is_zxr(chip) && i >= ZXR_XCAP_OPTICAL_IN &&
 	    i <= ZXR_XCAP_LINE_IN)
-		return creative_zxr_xcap_desc(i);
+		return z_xcap_desc(i);
 	return &creative_xcaps[i];
 }
 
@@ -3180,7 +3180,7 @@ static int creative_xcap_hw_params(struct snd_pcm_substream *substream,
 	 * layout that would need more than the 8-entry ring before touching
 	 * DMA state. */
 	if (creative_is_zxr(chip) &&
-	    creative_zxr_bdl_fill(NULL, params_period_bytes(hw_params),
+	    z_bdl_fill(NULL, params_period_bytes(hw_params),
 				  params_periods(hw_params), 0,
 				  CREATIVE_CAP_BDL_MAX) < 0)
 		return -EINVAL;
@@ -3218,7 +3218,7 @@ static int creative_xcap_hw_free(struct snd_pcm_substream *substream)
 	if (dbpro)
 		creative_xcap_verb(chip, x, x->nid, 0x706, 0, NULL);	/* off the stream */
 	if (dbpro && creative_is_zxr(chip) && i == ZXR_XCAP_LINE_IN)
-		creative_zxr_line_in_restore(chip);
+		z_line_in_restore(chip);
 	if (dbpro && creative_is_zxr(chip) && x->in_pin && !creative_dead(chip))
 		creative_xcap_verb(chip, x, x->in_pin,
 			      AC_VERB_SET_PIN_WIDGET_CONTROL, 0, NULL);
@@ -3256,16 +3256,16 @@ static int creative_xcap_zxr_setup(struct creative_chip *chip,
 	 * asleep after resume, or connect later. Returns -ENODEV when it is
 	 * gone, which is what the ALSA prepare path reports to the app.
 	 */
-	err = creative_zxr_dbpro_ready(chip);
+	err = z_dbpro_ready(chip);
 	if (err)
 		return err;
 	if (!(READ_ONCE(chip->codec_ok_mask) & BIT(x->cad)))
 		return -ENODEV;
 	/* Widgets cannot enter D0 while their audio function group sleeps. */
-	err = creative_zxr_wake_dbpro_node(chip, 0x01, deadline, &stayed_asleep);
-	err = err ?: creative_zxr_wake_dbpro_node(chip, x->in_pin, deadline,
+	err = z_wake_dbpro_node(chip, 0x01, deadline, &stayed_asleep);
+	err = err ?: z_wake_dbpro_node(chip, x->in_pin, deadline,
 						  &stayed_asleep);
-	err = err ?: creative_zxr_wake_dbpro_node(chip, x->nid, deadline,
+	err = err ?: z_wake_dbpro_node(chip, x->nid, deadline,
 						  &stayed_asleep);
 	if (err) {
 		dev_warn_ratelimited(chip->dev,
@@ -3321,7 +3321,7 @@ static int creative_xcap_prepare(struct snd_pcm_substream *substream)
 		if (err)
 			return err;
 		if (i == ZXR_XCAP_LINE_IN) {
-			err = creative_zxr_line_in_prepare(chip);
+			err = z_line_in_prepare(chip);
 			if (err)
 				return err;
 		}
@@ -3352,7 +3352,7 @@ static int creative_xcap_prepare(struct snd_pcm_substream *substream)
 
 	memset(st->bdl, 0, CREATIVE_CAP_BDL_MAX * 16);
 	if (creative_is_zxr(chip)) {
-		int n = creative_zxr_bdl_fill(st->bdl, period, periods, addr,
+		int n = z_bdl_fill(st->bdl, period, periods, addr,
 					      CREATIVE_CAP_BDL_MAX);
 
 		if (n < 0)
diff --git a/cards/z/z.h b/cards/z/z.h
index a13fd2b..6621c64 100644
--- a/cards/z/z.h
+++ b/cards/z/z.h
@@ -141,7 +141,7 @@ enum z_infx_control {
 	/*
 	 * Mic EQ: enable at VIP 0x95/0x13 and eight band gains at
 	 * 0x95/0x14..0x1b (float dB). The state is signed because the gains
-	 * are negative below flat; see creative_zxr_infx.c.
+	 * are negative below flat; see zxr_data.c.
 	 */
 	Z_INFX_MICEQ,
 	Z_INFX_MICEQ_BAND0,
diff --git a/cards/z/z_core.c b/cards/z/z_core.c
index b1e9418..555f239 100644
--- a/cards/z/z_core.c
+++ b/cards/z/z_core.c
@@ -384,7 +384,7 @@ static void z_capture_unprepare(struct creative_chip *chip)
 		z_capture_xrun(chip);
 }
 
-int creative_zxr_unbind_playback(struct creative_chip *chip)
+int z_unbind_playback(struct creative_chip *chip)
 {
 	int detach = 0, mute = 0, stop = 0;
 
@@ -408,7 +408,7 @@ int creative_zxr_unbind_playback(struct creative_chip *chip)
 	return mute ?: detach ?: stop;
 }
 
-int creative_zxr_bind_playback(struct creative_chip *chip, u16 format,
+int z_bind_playback(struct creative_chip *chip, u16 format,
 			       u8 tag, unsigned int rate)
 {
 	bool direct = chip->z.output == Z_OUTPUT_DIRECT;
@@ -419,7 +419,7 @@ int creative_zxr_bind_playback(struct creative_chip *chip, u16 format,
 	lockdep_assert_held(&chip->z.mutex);
 	/* Keep RCA off until the Direct clock, tag and routes are ready. */
 	if (chip->z.playback_nid && chip->z.playback_nid != nid) {
-		err = creative_zxr_unbind_playback(chip);
+		err = z_unbind_playback(chip);
 		if (err)
 			return err;
 	}
@@ -458,7 +458,7 @@ int creative_zxr_bind_playback(struct creative_chip *chip, u16 format,
 			      zxr_enable_acm_hp_pins(chip) :
 			      zxr_enable_rca_pins(chip));
 		if (err) {
-			int detach = creative_zxr_unbind_playback(chip);
+			int detach = z_unbind_playback(chip);
 
 			dev_warn_ratelimited(chip->dev,
 					     "ZxR: Direct prepare failed (%d), cleanup %d\n",
@@ -971,8 +971,8 @@ retry:
 	 * a held stream has to be stopped either way. Above 96 kHz it is also
 	 * a format change: the processed path runs at 96 kHz. Match Windows,
 	 * which restarts the audio engine when the output format changes:
-	 * creative_zxr_stop_playback() xruns the stream and
-	 * creative_zxr_unbind_playback() tears the Direct route down before
+	 * z_stop_playback() xruns the stream and
+	 * z_unbind_playback() tears the Direct route down before
 	 * zxr_restore_processed_route() switches the 192->96 kHz clock, so the
 	 * teardown cannot race the clock change. The app then reopens at
 	 * 96 kHz on the newly selected output. A stream that hw_free left at
@@ -995,18 +995,18 @@ retry:
 	}
 	if (change_dac || !chip->z.output_valid) {
 		z_output_valid(chip, false);
-		err = creative_zxr_stop_playback(chip, change_dac);
+		err = z_stop_playback(chip, change_dac);
 		if (change_dac && runtime)
 			mutex_unlock(&runtime->buffer_mutex);
 		if (!err && change_dac)
-			err = creative_zxr_unbind_playback(chip);
+			err = z_unbind_playback(chip);
 		if (err) {
 			z_mute_pins(chip);
 			goto out;
 		}
 	}
 	/* Direct follows the Headphones/Speakers choice made before it. Keep
-	 * the old pin selection until creative_zxr_unbind_playback() above has
+	 * the old pin selection until z_unbind_playback() above has
 	 * muted the pin that actually carried the previous Direct stream.
 	 */
 	if (output != Z_OUTPUT_DIRECT)
@@ -1031,7 +1031,7 @@ retry:
 
 			z_output_valid(chip, false);
 			z_monitor_apply(chip, false);
-			stop_err = creative_zxr_stop_playback(chip, false);
+			stop_err = z_stop_playback(chip, false);
 			mute_err = z_mute_pins(chip);
 			dev_warn_ratelimited(chip->dev,
 					     "ZxR: output recovery failed (%d), DMA stop %d, output mute %d\n",
@@ -1147,7 +1147,7 @@ static int z_monitor_put(struct snd_kcontrol *kc,
 	if (on && chip->z.mic_needs_setup) {
 		/* The monitor needs the mic path even with no recording open;
 		 * try the same wake-up a capture prepare would. */
-		err = creative_zxr_recover_capture(chip);
+		err = z_recover_capture(chip);
 		if (err)
 			goto out;
 	}
diff --git a/cards/z/z_fx.c b/cards/z/z_fx.c
index 67b4a0d..7791957 100644
--- a/cards/z/z_fx.c
+++ b/cards/z/z_fx.c
@@ -1026,7 +1026,7 @@ static int z_spk_cfg_apply(struct creative_chip *chip)
  * to 2.1. 4.0/4.1 stay the user's choice. Headphones hold the value for the
  * next Speakers selection; Direct Stereo bypasses the DSP and is ignored.
  */
-void creative_zxr_spk_follow(struct creative_chip *chip, unsigned int channels)
+void z_spk_follow(struct creative_chip *chip, unsigned int channels)
 {
 	struct z_outfx *out;
 	struct snd_kcontrol *kc;
@@ -1192,7 +1192,7 @@ static int z_speaker_put_locked(struct creative_chip *chip, unsigned int id,
 
 		fx->dirty = true;
 		z_output_valid(chip, false);
-		stop_err = creative_zxr_stop_playback(chip, false);
+		stop_err = z_stop_playback(chip, false);
 		pin_err = z_set_output_pin(chip, ZXR_FRONT_PIN, 0);
 		dev_warn_ratelimited(chip->dev,
 				     "%s: speaker tuning recovery failed (%d), DMA stop %d, pin mute %d; reselect output\n",
@@ -1264,7 +1264,7 @@ static int z_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 
 				fx->dirty = true;
 				z_output_valid(chip, false);
-				stop_err = creative_zxr_stop_playback(chip, false);
+				stop_err = z_stop_playback(chip, false);
 				pin_err = z_set_output_pin(chip, ZXR_FRONT_PIN, 0);
 				dev_warn_ratelimited(chip->dev,
 						     "%s: speaker config recovery failed (%d), DMA stop %d, pin mute %d; reselect output\n",
@@ -1327,7 +1327,7 @@ static int z_outfx_put(struct snd_kcontrol *kc, struct snd_ctl_elem_value *val)
 
 			fx->dirty = true;
 			z_output_valid(chip, false);
-			stop_err = creative_zxr_stop_playback(chip, false);
+			stop_err = z_stop_playback(chip, false);
 			pin_err = z_set_output_pin(chip, pin, 0);
 			dev_warn_ratelimited(chip->dev,
 					     "%s: effects recovery failed (%d), DMA stop %d, pin mute %d; reselect output\n",
diff --git a/cards/z/z_pcm.c b/cards/z/z_pcm.c
index 95ddd39..b324ee6 100644
--- a/cards/z/z_pcm.c
+++ b/cards/z/z_pcm.c
@@ -393,11 +393,11 @@ static int z_pcm_close(struct snd_pcm_substream *substream)
 		mutex_unlock(&chip->z.mutex);
 		/* The hardware monitor outlives a recording: keep its loopbacks
 		 * applied if it is on. */
-		creative_zxr_monitor_sync(chip);
+		z_monitor_sync_pcm(chip);
 	} else {
 		mutex_lock(&chip->z.mutex);
 		if (!z_pcm_ready(chip, path))
-			creative_zxr_unbind_playback(chip);
+			z_unbind_playback(chip);
 		if (chip->z.reneg_runtime == substream->runtime)
 			chip->z.reneg_runtime = NULL;
 		WRITE_ONCE(chip->playback_substream, NULL);
@@ -422,7 +422,7 @@ static bool z_stop_sd(struct creative_chip *chip, unsigned int base)
 	return creative_sd_wait_stopped(chip, base, "after ZxR PCM stop");
 }
 
-int creative_zxr_stop_playback(struct creative_chip *chip, bool reprepare)
+int z_stop_playback(struct creative_chip *chip, bool reprepare)
 {
 	const struct z_pcm_profile *p = z_pcm_profile(chip);
 	struct snd_pcm_substream *substream = READ_ONCE(chip->playback_substream);
@@ -483,7 +483,7 @@ static int z_pcm_fence(struct creative_chip *chip, unsigned int base)
 	dev_err(chip->dev, "%s: SD %#x did not stop; bus mastering disabled\n",
 		p->tag, base);
 	/* A confirmed controller reset fences all stream descriptors. */
-	return creative_zxr_hold_reset(chip) ?: -EIO;
+	return z_hold_reset(chip) ?: -EIO;
 }
 
 /* Keep both allocations across close and snd_card_free until reset or
@@ -540,7 +540,7 @@ static void z_retain_dma(struct creative_chip *chip, struct snd_pcm_substream *s
 		p->tag, s->pcm->device);
 }
 
-void creative_zxr_release_dma(struct creative_chip *chip)
+void z_release_dma(struct creative_chip *chip)
 {
 	unsigned int i;
 
@@ -602,7 +602,7 @@ static __le32 *z_pcm_bdl(struct creative_chip *chip, enum z_pcm_path path,
  * Returns the entry count, or -EINVAL if it would exceed max_entries.
  * bdl == NULL only counts the entries.
  */
-int creative_zxr_bdl_fill(__le32 *bdl, unsigned int period,
+int z_bdl_fill(__le32 *bdl, unsigned int period,
 			  unsigned int periods, dma_addr_t addr,
 			  unsigned int max_entries)
 {
@@ -635,7 +635,7 @@ int creative_zxr_bdl_fill(__le32 *bdl, unsigned int period,
 static unsigned int z_bdl_entries(unsigned int period, unsigned int periods,
 				    dma_addr_t addr, unsigned int max_entries)
 {
-	int entries = creative_zxr_bdl_fill(NULL, period, periods, addr,
+	int entries = z_bdl_fill(NULL, period, periods, addr,
 					    max_entries);
 
 	return entries < 0 ? max_entries + 1 : entries;
@@ -753,7 +753,7 @@ static int z_pcm_hw_free(struct snd_pcm_substream *substream)
 		mutex_unlock(&chip->spdif_mutex);
 	}
 	if (!err && path == Z_PCM_PLAYBACK && !z_pcm_ready(chip, path))
-		err = creative_zxr_unbind_playback(chip);
+		err = z_unbind_playback(chip);
 	snd_pcm_lib_free_pages(substream);
 	mutex_unlock(&chip->z.mutex);
 	return err;
@@ -842,12 +842,12 @@ static int z_pcm_prepare(struct snd_pcm_substream *substream)
 	else if (path == Z_PCM_WUH)
 		tag = creative_xcaps[CREATIVE_XCAP_WUH].tag;
 	if (path == Z_PCM_MIC) {
-		err = creative_zxr_recover_capture(chip);
+		err = z_recover_capture(chip);
 		if (err)
 			goto out;
 	}
 	creative_stream_reset(chip, base);
-	err = creative_zxr_bdl_fill(bdl, period, runtime->periods,
+	err = z_bdl_fill(bdl, period, runtime->periods,
 				    runtime->dma_addr, bdl_max);
 	if (err < 0) {
 		err = -EINVAL;
@@ -874,16 +874,16 @@ static int z_pcm_prepare(struct snd_pcm_substream *substream)
 			zxr_optical_error_locked(chip, err);
 		mutex_unlock(&chip->spdif_mutex);
 	} else if (path == Z_PCM_PLAYBACK) {
-		err = creative_zxr_bind_playback(chip, format, tag, runtime->rate);
+		err = z_bind_playback(chip, format, tag, runtime->rate);
 	} else {
 		if (path == Z_PCM_WUH)
-			err = creative_zxr_prepare_wuh(chip);
+			err = z_prepare_wuh(chip);
 		err = err ?: z_adc_verb(chip, path, AC_VERB_SET_STREAM_FORMAT, format);
 		err = err ?: z_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID,
 					 tag << 4);
 	}
 	if (!err && path == Z_PCM_MIC) {
-		err = creative_zxr_prepare_capture(chip, tag << 4);
+		err = z_prepare_capture(chip, tag << 4);
 		if (err && z_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0))
 			dev_warn_ratelimited(chip->dev,
 					     "%s: capture ADC detach failed\n",
diff --git a/cards/z/z_seq.c b/cards/z/z_seq.c
index f75c82e..f5abb5c 100644
--- a/cards/z/z_seq.c
+++ b/cards/z/z_seq.c
@@ -454,7 +454,7 @@ static void z_monitor_sync(struct creative_chip *chip)
 }
 
 /* For the ZxR PCM close path, which does not hold zxr_mutex. */
-void creative_zxr_monitor_sync(struct creative_chip *chip)
+void z_monitor_sync_pcm(struct creative_chip *chip)
 {
 	if (!chip->board || chip->board->family != CREATIVE_FAMILY_Z)
 		return;
@@ -604,7 +604,7 @@ static int z_set_capture(struct creative_chip *chip, const u8 volume[2],
 static int z_set_mic_boost(struct creative_chip *chip, u8 boost);
 static void z_monitor_sync(struct creative_chip *chip);
 
-int creative_zxr_prepare_capture(struct creative_chip *chip, u8 binding)
+int z_prepare_capture(struct creative_chip *chip, u8 binding)
 {
 	const struct {
 		const char *name;
@@ -828,7 +828,7 @@ static int z_wake_codec(struct creative_chip *chip)
  * AE-9's 0x27, which is that board's warm-state value. This is a ZxR-only
  * helper: the AE-7/AE-9 path keeps its own cold-chipio sequence.
  */
-int creative_zxr_prepare_wuh(struct creative_chip *chip)
+int z_prepare_wuh(struct creative_chip *chip)
 {
 	const struct z_seq_hw *hw = z_seq_hw(chip);
 	int err;
@@ -979,7 +979,7 @@ static int z_setup_mic(struct creative_chip *chip)
 	return err;
 }
 
-int creative_zxr_recover_capture(struct creative_chip *chip)
+int z_recover_capture(struct creative_chip *chip)
 {
 	int err;
 
diff --git a/cards/z/zxr/zxr.h b/cards/z/zxr/zxr.h
index cfdec93..281df71 100644
--- a/cards/z/zxr/zxr.h
+++ b/cards/z/zxr/zxr.h
@@ -47,6 +47,6 @@ struct zxr_state {
 };
 
 struct creative_xcap;
-const struct creative_xcap *creative_zxr_xcap_desc(unsigned int i);
+const struct creative_xcap *z_xcap_desc(unsigned int i);
 int zxr_send_dbpro_verbs(struct creative_chip *chip);
 #endif
diff --git a/cards/z/zxr/zxr_core.c b/cards/z/zxr/zxr_core.c
index e676b52..1b8e386 100644
--- a/cards/z/zxr/zxr_core.c
+++ b/cards/z/zxr/zxr_core.c
@@ -112,7 +112,7 @@ static bool zxr_dbpro_present(struct creative_chip *chip)
  * -ENODEV when it is absent or does not answer, so capture fails cleanly
  * instead of hanging on a dead codec address.
  */
-int creative_zxr_dbpro_ready(struct creative_chip *chip)
+int z_dbpro_ready(struct creative_chip *chip)
 {
 	bool stayed_asleep = false;
 	ktime_t deadline;
@@ -130,7 +130,7 @@ int creative_zxr_dbpro_ready(struct creative_chip *chip)
 
 	/* Its AFG can still be in D3 after a reload, resume or hotplug. */
 	deadline = ktime_add_ms(ktime_get(), 2000);
-	err = creative_zxr_wake_dbpro_node(chip, 0x01, deadline,
+	err = z_wake_dbpro_node(chip, 0x01, deadline,
 					   &stayed_asleep);
 	if (err) {
 		dev_warn_ratelimited(chip->dev,
@@ -208,7 +208,7 @@ static int zxr_identify(struct creative_chip *chip)
 	 */
 	if (!zxr_dbpro_present(chip))
 		return 0;
-	err = creative_zxr_dbpro_ready(chip);
+	err = z_dbpro_ready(chip);
 	if (err)
 		dev_warn(chip->dev,
 			 "ZxR: DBpro present but not ready (%d); capture will retry\n",
@@ -586,7 +586,7 @@ static int zxr_add_controls(struct creative_chip *chip)
 	return err;
 }
 
-int creative_zxr_hold_reset(struct creative_chip *chip)
+int z_hold_reset(struct creative_chip *chip)
 {
 	u32 ctl;
 	int err;
@@ -596,7 +596,7 @@ int creative_zxr_hold_reset(struct creative_chip *chip)
 				 !(ctl & AZX_GCTL_RESET), 1000, 20000);
 	chip->z.in_reset = !err;
 	if (!err)
-		creative_zxr_release_dma(chip);
+		z_release_dma(chip);
 	return err;
 }
 
@@ -615,7 +615,7 @@ static int zxr_hda_start(struct creative_chip *chip)
 	chip->playback_stream_tag = 1;
 
 	creative_hda_writel(chip, AZX_REG_INTCTL, 0);
-	err = creative_zxr_hold_reset(chip);
+	err = z_hold_reset(chip);
 	if (err)
 		return err;
 	chip->z.in_reset = false;
@@ -877,7 +877,7 @@ static void zxr_shutdown(struct creative_chip *chip, const char *why)
 	}
 	if (chip->corb_buf)
 		creative_corb_free(chip);
-	err = creative_zxr_hold_reset(chip);
+	err = z_hold_reset(chip);
 	pci_clear_master(chip->pci);
 	if (err)
 		dev_warn(chip->dev, "ZxR: controller reset timed out (%d)\n", err);
diff --git a/cards/z/zxr/zxr_data.c b/cards/z/zxr/zxr_data.c
index 03161c1..90121fe 100644
--- a/cards/z/zxr/zxr_data.c
+++ b/cards/z/zxr/zxr_data.c
@@ -107,7 +107,7 @@ const struct z_pcm_profile zxr_pcm_profile = {
 	.tag = "ZxR",
 	.pcm0_name = "ZxR ACM",
 	.wuh_name = "ZxR What U Hear",
-	.xcap_desc = creative_zxr_xcap_desc,
+	.xcap_desc = z_xcap_desc,
 };
 
 enum z_outfx_type {
diff --git a/cards/z/zxr/zxr_pcm.c b/cards/z/zxr/zxr_pcm.c
index fb9eafa..0828d2d 100644
--- a/cards/z/zxr/zxr_pcm.c
+++ b/cards/z/zxr/zxr_pcm.c
@@ -30,7 +30,7 @@ static bool zxr_optical_available(struct creative_chip *chip)
  * playback descriptor).
  *
  * The PCMs are registered even when the DBpro is absent at probe: a capture
- * prepare then finds/wakes it (creative_zxr_dbpro_ready), so a DBpro that
+ * prepare then finds/wakes it (z_dbpro_ready), so a DBpro that
  * connects or wakes later still works. Opening one while it is absent
  * succeeds, and prepare returns -ENODEV.
  */
@@ -205,13 +205,13 @@ static int zxr_optical_setup(struct creative_chip *chip)
 	/* Share one D0 polling budget across the function group and widgets. */
 	deadline = ktime_add_ms(ktime_get(), 2000);
 	/* Widgets cannot enter D0 while their audio function group sleeps. */
-	err = creative_zxr_wake_dbpro_node(chip, 0x01, deadline, &stayed_asleep);
+	err = z_wake_dbpro_node(chip, 0x01, deadline, &stayed_asleep);
 	if (!err)
 		chip->zxr.optical_touched = true;
 	err = err ?: creative_spdif_out_verb(chip, AC_VERB_SET_DIGI_CONVERT_3, 0x80);
-	err = err ?: creative_zxr_wake_dbpro_node(chip, CREATIVE_SPDIF_OUT_NID,
+	err = err ?: z_wake_dbpro_node(chip, CREATIVE_SPDIF_OUT_NID,
 						deadline, &stayed_asleep);
-	err = err ?: creative_zxr_wake_dbpro_node(chip, ZXR_OPTICAL_PIN,
+	err = err ?: z_wake_dbpro_node(chip, ZXR_OPTICAL_PIN,
 						 deadline, &stayed_asleep);
 	err = err ?: creative_spdif_verb(chip, CREATIVE_SPDIF_OUT_NID,
 				   AC_VERB_SET_CHANNEL_STREAMID, 0);
@@ -275,7 +275,7 @@ static const struct creative_xcap zxr_xcaps[2] = {
 };
 
 
-const struct creative_xcap *creative_zxr_xcap_desc(unsigned int i)
+const struct creative_xcap *z_xcap_desc(unsigned int i)
 {
 	return &zxr_xcaps[i - ZXR_XCAP_OPTICAL_IN];
 }
diff --git a/cards/z/zxr/zxr_seq.c b/cards/z/zxr/zxr_seq.c
index c7e701b..beaec87 100644
--- a/cards/z/zxr/zxr_seq.c
+++ b/cards/z/zxr/zxr_seq.c
@@ -1,7 +1,7 @@
 // SPDX-License-Identifier: GPL-2.0-or-later
 // ZxR sequences adapted from Linux v7.3.3 sound/hda/codecs/ca0132.c.
 // Copyright (c) 2011 Creative Technology Ltd. (original CA0132 code)
-// Included by creative_zxr_core.c for its CORB verb helpers.
+// Included by zxr_core.c for its CORB verb helpers.
 
 static int z_mute_pins(struct creative_chip *chip)
 {
@@ -89,7 +89,7 @@ static int z_wake_node(struct creative_chip *chip, u8 nid, bool *stayed_asleep)
 	return z_wake_codec_node(chip, ZXR_MAIN_CAD, nid, 0, stayed_asleep);
 }
 
-int creative_zxr_wake_dbpro_node(struct creative_chip *chip, u8 nid,
+int z_wake_dbpro_node(struct creative_chip *chip, u8 nid,
 				ktime_t deadline, bool *stayed_asleep)
 {
 	return z_wake_codec_node(chip, ZXR_DBPRO_CAD, nid, deadline, stayed_asleep);
@@ -329,7 +329,7 @@ static int zxr_line_in_apply_locked(struct creative_chip *chip)
 	return zxr_line_in_write(chip, chip->zxr.line_in_enabled);
 }
 
-int creative_zxr_line_in_prepare(struct creative_chip *chip)
+int z_line_in_prepare(struct creative_chip *chip)
 {
 	int err;
 
@@ -356,7 +356,7 @@ static void zxr_line_in_restore_locked(struct creative_chip *chip)
 	chip->zxr.line_in_prepared = false;
 }
 
-void creative_zxr_line_in_restore(struct creative_chip *chip)
+void z_line_in_restore(struct creative_chip *chip)
 {
 	mutex_lock(&chip->z.mutex);
 	zxr_line_in_restore_locked(chip);
diff --git a/creative_core.c b/creative_core.c
index 7a6d985..dc6a3a2 100644
--- a/creative_core.c
+++ b/creative_core.c
@@ -4583,7 +4583,7 @@ static void creative_remove(struct pci_dev *pdev)
 		creative_win_shutdown(chip, "unload");
 	if (creative_is_zxr(chip) && pci_dev_is_disconnected(pdev)) {
 		mutex_lock(&chip->z.mutex);
-		creative_zxr_release_dma(chip);
+		z_release_dma(chip);
 		mutex_unlock(&chip->z.mutex);
 	}
 
```

## Appendix B — audit and RENAMES update (non-source; apply to `6fb1b2b`)

This block updates `tests/z-family-names.sh` comments and the RENAMES.md
sections. It does not change the audit matching logic.

```diff
diff --git a/docs/dev/reverse/RENAMES.md b/docs/dev/reverse/RENAMES.md
index 57a1371..51337cc 100644
--- a/docs/dev/reverse/RENAMES.md
+++ b/docs/dev/reverse/RENAMES.md
@@ -118,9 +118,11 @@ The audit passes a family file only when every hit falls into one of these:
   and may include card `.c` files directly (`allow_include=1`). It currently
   carries `#include "zxr/zxr_core.c"`. The other family files may not.
 
-`creative_zxr_*` is **not** exempt: the scanner matches the `zxr_`
-substring, so 29 lines carrying that family API are counted today. R1 and
-R3 do not rename it; see §R5.
+`creative_zxr_*` is **not** exempt by prefix. R5 renamed the family-facing
+API to `z_*`; the two remaining identifiers (`creative_zxr_pcm_init`,
+`creative_zxr_optical_shutdown`) are card-local in `cards/z/zxr/` and
+`cards/common/creative.h`, outside the scanned set. A `creative_zxr_`
+token in a family file still fails.
 
 `#include` paths are checked separately; an allowed include is not also
 counted as a token hit.
@@ -167,8 +169,8 @@ published 03i patch moved tables/profiles only; see §R3).
 - Comments that mention `zxr_*`/`ZXR_*`.
 - The direct card include in `cards/z/z_family.c` (include-order file).
 - The descriptor `.z` pointer and `z_card()` API.
-- `creative_zxr_*` is a separate family-API naming pass (R5); it is not
-  renamed by R1/R3 but is counted by the audit until then.
+- `creative_zxr_pcm_init`/`creative_zxr_optical_shutdown` (card-local,
+  unscanned); the family-facing `creative_zxr_*` API is R5's rename.
 
 ## Implementation order
 
@@ -373,15 +375,31 @@ Build, ZxR acceptance and the audit. A clean `tests/z-family-names.sh`
 (9/9 files) additionally requires R5 (or an audit exemption); R3 alone
 leaves the 29 `creative_zxr_*` lines.
 
-### R5 — `creative_zxr_*` family API naming
-
-The 11 public `creative_zxr_*` functions are declared in
-`cards/common/creative.h` and called from `cards/common/pcm.c`,
-`cards/ae/ae_fx.c`, `creative_core.c` and `cards/z/zxr/*`. Either rename
-them (e.g. `creative_z_*`) across those files, or add an explicit
-`creative_zxr_` exception to `tests/z-family-names.sh` with the same
-rationale as `chip->zxr.*`. Until one of those lands, the audit cannot
-report `PASS`. This is a naming-only pass; no card behavior changes.
+### R5 — `creative_zxr_*` family API naming (`04n-r5-creative-zxr.md`)
+
+There are 18 live `creative_zxr_*` identifiers plus two stale file-name
+comments. R5 renames the 16 family-facing functions to `z_*` across
+`cards/common/creative.h`, `cards/common/pcm.c`, `cards/ae/ae_fx.c`,
+`creative_core.c`, the family `cards/z/` files and `cards/z/zxr/*`. The
+two card-only functions stay in `cards/z/zxr/`: `creative_zxr_pcm_init`
+(the `.pcm_init` ops hook) and `creative_zxr_optical_shutdown` (called only
+from `zxr_core.c`). The public monitor wrapper becomes
+`z_monitor_sync_pcm`, because `z_monitor_sync` is already the static helper
+in `z_seq.c`.
+
+The 29 audited lines come from 11 of the 16 family functions; the other
+five (`dbpro_ready`, `wake_dbpro_node`, `line_in_prepare/restore`,
+`xcap_desc`) are called only from `cards/common/pcm.c`, so they are
+renamed for API consistency but do not change the audit count. The two
+stale comments (`creative_zxr_core.c`, `creative_zxr_infx.c`) are fixed to
+`zxr_core.c`/`zxr_data.c`; comments are not hits. No prefix exemption is
+added to `tests/z-family-names.sh`: a `creative_zxr_` hit in a family file
+is still a failure.
+
+`04n` records a patch that applies to `6fb1b2b` with `git apply --check`
+rc 0 and builds with `make -j$(nproc)` rc 0. R5 alone leaves **136**
+offending lines (134 token + 2 include) at `6fb1b2b`; `PASS` needs full R3
+as well. This is a naming-only pass; no card behavior changes.
 
 ## How to run
 
diff --git a/tests/z-family-names.sh b/tests/z-family-names.sh
index b9a16b4..aa409ba 100755
--- a/tests/z-family-names.sh
+++ b/tests/z-family-names.sh
@@ -10,6 +10,10 @@
 # Family files are cards/z/z_*.c, cards/z/z.h and cards/z/z/z_*.c. They
 # must not carry zxr_/ZXR_ names outside comments. chip->zxr.* is the
 # allowed ZxR card state. cards/z/zxr/ is card code and is not scanned.
+# R5 renamed the family-facing creative_zxr_* API to z_*; the two remaining
+# creative_zxr_* names (pcm_init, optical_shutdown) are card-local and live
+# outside the scanned set. There is no creative_zxr_ prefix exemption: a
+# creative_zxr_ token in a family file is still a failure.
 # Direct includes of zxr internals are rejected in family files; the
 # unity-build include order file cards/z/z_family.c is the one exception
 # (05b-zxr-split-map.md).
@@ -133,7 +137,9 @@ audit_file() {
 
 		# chip->zxr.* is ZxR card state, not a family symbol. Remove
 		# it before looking for zxr_/ZXR_ tokens, so a line that also
-		# has a real family-name hit still reports it.
+		# has a real family-name hit still reports it. Do not strip
+		# creative_zxr_*: the family API is z_* after R5, so a hit
+		# here is card code that leaked into a family file.
 		gsub(/chip->zxr\./, "", out)
 
 		if (out ~ /(zxr_|ZXR_)/)
```
