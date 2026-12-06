# Workstream status

Five background agents were launched for the Z-family reverse engineering.
Each writes only its own file; the driver stays untouched while they run.

| # | Session | Output | State |
|---|---------|--------|-------|
| 1 | `ses_db2e55a97ffeuXu91vUqDYhWQV` (new) | 01..01n, [01o-r1-remaining.md](01o-r1-remaining.md) | R2 applied; R1-remaining running |
| 2 | `ses_db2e55a96ffenSLEXOpvCdyaEd` (new) | 02..02m, [02n-c6c-c8b-over-r2.md](02n-c6c-c8b-over-r2.md) | R2 applied; C6c/C8b rebase running |
| 3 | `ses_db3773844ffe6xZYZXe5Qq1ojZ` | 03..03h, [03i-r3-move.md](03i-r3-move.md) | 3i running (R3) |
| 4 | `ses_db2e55a95ffeY30ThWChDKC5aU` (new) | 04..04k, [04l-s1-pcm0p.md](04l-s1-pcm0p.md) | S1 pcm0p correction running |
| 5 | `ses_db2e55a94ffe6kAC1BUAtbqU0I` (new) | 05..05v, [04l-s1-pcm0p.md](04l-s1-pcm0p.md) | R2 audit/readiness running |

When a stream finishes, its row is updated and the next task is assigned to
the same session, so the five stay open until the Z-family cards are done.
