# Workstream status

Five background agents were launched for the Z-family reverse engineering.
Each writes only its own file; the driver stays untouched while they run.

| # | Session | Output | State |
|---|---------|--------|-------|
| 1 | `ses_db2dd299effd292raawxKcNOUC` (new) | 01..01o, [01p-r1-audit.md](01p-r1-audit.md) | R1 applied; R3 audit running |
| 2 | `ses_db2dd299effe52DxSl17tRvUGL` (new) | 02..02n, [02o-c6c-c8b-over-r1r2.md](02o-c6c-c8b-over-r1r2.md) | C6c/C8b over R1+R2 running |
| 3 | `ses_db3773844ffe6xZYZXe5Qq1ojZ` | 03..03h, [03i-r3-move.md](03i-r3-move.md) | 3i running (R3) |
| 4 | `ses_db2dd299cffeyrlqbhX7X79NMK` (new) | 04..04l, [04m-s1-runbook.md](04m-s1-runbook.md) | S1 runbook running |
| 5 | `ses_db2e55a94ffe6kAC1BUAtbqU0I` (new) | 05..05v, [04l-s1-pcm0p.md](04l-s1-pcm0p.md) | R2 audit/readiness running |

When a stream finishes, its row is updated and the next task is assigned to
the same session, so the five stay open until the Z-family cards are done.
