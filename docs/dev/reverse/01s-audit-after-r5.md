# 01s — Audit after R5

Status: measured, 2026-12-06. Basis: `642498d` (`z: rename creative_zxr_*
family API to z_* (R5)`). This report and the accompanying test/doc edits
are source-clean: no driver source, module, QEMU, VM or hardware was touched
by this workstream.

Legend: **[E]** observed (command run), **[D]** derived from the R3 work
list in `04n-r5-creative-zxr.md`.

---

## 0. Result

The audit after R5 is **FAIL, 136 offending lines** = **134 token + 2
include**, with 3 of 9 family files clean [E]. This matches the forecast in
`04n` §5.1 exactly.

```text
$ tests/z-family-names.sh ; echo "exit=$?"
Z-family name audit
...
Files checked: 9; clean: 3; offending lines: 136
RESULT: FAIL
exit=1
```

There are **0** `creative_zxr_*` hits left in the scanned family files. The
29 lines R5 removed were the family API calls/definitions; the remaining
136 are the R3 function/include remainder:

```text
72 card-only ZXR_* (uppercase)
62 card-only zxr_* (lowercase, not creative_zxr_)
 2 direct zxr includes
= 136
```

R5 alone therefore cannot reach `PASS`. After the R3 remainder clears these
136 lines the expected result is **PASS, 0** (§3).

---

## 1. Per-file split

| File | token | include | total |
| --- | ---: | ---: | ---: |
| `cards/z/z_cards.c` | 6 | 0 | 6 |
| `cards/z/z_core.c` | 81 | 0 | 81 |
| `cards/z/z_fx.c` | 33 | 0 | 33 |
| `cards/z/z.h` | 2 | 0 | 2 |
| `cards/z/z_pcm.c` | 11 | 1 | 12 |
| `cards/z/z_seq.c` | 1 | 1 | 2 |
| `cards/z/z_dsp.c` | 0 | 0 | 0 |
| `cards/z/z_family.c` | 0 | 0 | 0 |
| `cards/z/z/z_route.c` | 0 | 0 | 0 |
| **total** | **134** | **2** | **136** |

The two direct includes are still:

```text
cards/z/z_pcm.c:1059:#include "zxr/zxr_pcm.c"
cards/z/z_seq.c:1219:#include "zxr/zxr_seq.c"
```

The scanned files are unchanged by the docs/test commits that follow
`642498d`, so this count is the same at the current HEAD and with the
common-file R5 call-site edits in the working tree (those files are not
scanned).

---

## 2. Test/exemption update

The R5 test patch from `04n` Appendix B is applied: **comments only, no
matching-logic change**.

- `tests/z-family-names.sh` header records that R5 renamed the family-facing
  `creative_zxr_*` API to `z_*` and that the two remaining
  `creative_zxr_*` names (`pcm_init`, `optical_shutdown`) are card-local and
  unscanned.
- The `chip->zxr.` stripping comment now states why `creative_zxr_*` is
  deliberately **not** stripped: a `creative_zxr_` token in a family file
  must still fail.

Decision: **no `creative_zxr_` prefix exemption** [E/D]. Adding one would
mask card-only names leaking into family code, which is the failure mode the
audit exists to catch. The awk matching is byte-for-byte unchanged; the
script still passes `bash -n`.

```text
$ bash -n tests/z-family-names.sh
$ echo "exit=$?"
exit=0
```

`RENAMES.md` is updated to match: no prefix exemption, the two card-local
exceptions, the real R5 inventory (18 identifiers + 2 comments), the
`z_monitor_sync_pcm` collision, and the measured `165 -> 136` step.

---

## 3. Expected result after the R3 remainder

The R3 remainder is the only work left in the audit path. It must clear the
134 token lines (72 upper + 62 lower) and remove the two direct includes.
When that lands, the exact expected result is [D]:

```text
Z-family name audit
  [PASS] cards/z/z_cards.c: no family zxr tokens or direct zxr include
  [PASS] cards/z/z_core.c: no family zxr tokens or direct zxr include
  [PASS] cards/z/z_fx.c: no family zxr tokens or direct zxr include
  [PASS] cards/z/z.h: no family zxr tokens or direct zxr include
  [PASS] cards/z/z_pcm.c: no family zxr tokens or direct zxr include
  [PASS] cards/z/z_seq.c: no family zxr tokens or direct zxr include
  [PASS] cards/z/z_dsp.c: no family zxr tokens or direct zxr include
  [PASS] cards/z/z_family.c: no family zxr tokens or direct zxr include
  [PASS] cards/z/z/z_route.c: no family zxr tokens or direct zxr include

Files checked: 9; all clean
RESULT: PASS
exit=0
```

In one line: **offending lines 0 (0 token + 0 include), RESULT: PASS,
exit 0.** R5 is already in the tree; it supplies the `creative_zxr_*`
half, and the R3 remainder supplies the other 136 lines. Neither alone
reaches zero.

---

## 4. Arithmetic

| State | Offending lines | Breakdown |
| --- | ---: | --- |
| `b358a62` (R2) | 688 | 686 token + 2 include |
| after R1 (`71e446d`) | 183 | 181 token + 2 include |
| after R1+R2+R3 data (`6fb1b2b`) | 165 | 163 token + 2 include |
| after R5 (`642498d`) | **136** | **134 token + 2 include** |
| after the R3 remainder | **0** | **RESULT: PASS, exit 0** |

```text
165 (163 token + 2 include)
  - 29  creative_zxr_*            (R5, landed as 642498d)
  - 136 R3 function/include rest  (72 upper + 62 lower + 2 includes)
  = 0
```

No live ZxR playback/capture claim is made here; the audit is source-only.
R5 is naming-only, and the remaining work is the R3 function/include move
recorded in `RENAMES.md` §R3.
