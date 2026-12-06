# 05u — Z-family name audit

Status: test added, 2026-12-06. Source-only audit; no driver source changed,
no QEMU.

File: `tests/z-family-names.sh` (mode 755; `bash -n` clean).

## Run

```sh
tests/z-family-names.sh
```

Exit: `0` PASS, `1` FAIL. The script is static: it does not build, load a
module, touch hardware, or run QEMU.

## Checks

Family files are `cards/z/z_*.c`, `cards/z/z.h` and `cards/z/z/z_*.c`.
For each line, after removing `//` and `/* ... */` comments:

- `zxr_`/`ZXR_` tokens are failures, including inside strings.
- `chip->zxr.*` is allowed ZxR card state and is removed before the scan.
- `cards/z/zxr/` is not scanned; ZxR-only code keeps its names.
- `#include` paths are checked separately. Family files must not include
  `zxr` internals directly. `cards/z/z_family.c` is the one exception
  because it is the unity-build include-order file
  (`05b-zxr-split-map.md`).

A failed line is printed as `[FAIL] token|include file:line:text`, so the
same file can be passed directly to the rename/move workstreams.

## Current result

At creation time, C7b/C7c was already in the tree (`5b840f3`). The audit
reported **FAIL**:

```text
Files checked: 9; clean: 2; offending lines: 1364
RESULT: FAIL
```

Breakdown: 1,362 token lines and 2 direct-include lines. Per file:

| File | Offending lines |
| --- | ---: |
| `cards/z/z_fx.c` | 570 |
| `cards/z/z_core.c` | 314 |
| `cards/z/z_pcm.c` | 213 |
| `cards/z/z_seq.c` | 177 |
| `cards/z/z.h` | 56 |
| `cards/z/z/z_route.c` | 25 |
| `cards/z/z_cards.c` | 9 |

`cards/z/z_dsp.c` and `cards/z/z_family.c` are clean. The two direct
includes are:

```text
cards/z/z_pcm.c:1059:#include "zxr/zxr_pcm.c"
cards/z/z_seq.c:1219:#include "zxr/zxr_seq.c"
```

The failures are expected until R1/R2/R3 land. This script is the R4 final
audit gate, not a reason to block an intermediate rename commit. A clean
result is required before the family files are called renamed.
