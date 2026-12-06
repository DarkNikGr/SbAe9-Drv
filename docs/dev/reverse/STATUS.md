# Workstream status

Five background agents were launched for the Z-family reverse engineering.
Each writes only its own file; the driver stays untouched while they run.

| # | Session | Output | State |
|---|---------|--------|-------|
| 1 | `ses_db2c62ccbffemLcSuHwTUKi3xb` (new) | 01..01s, [01t-r5-callsites.md](01t-r5-callsites.md) | audit 136; R5 call-site verify running |
| 2 | `ses_db2c8f7e8ffevo7qmWyMwmTV65` (new) | 02..02p, [02q-c6c-c8b-over-r3r5.md](02q-c6c-c8b-over-r3r5.md) | C6c/C8b over R3+R5 running |
| 3 | `ses_db2d4ffaeffe2AJF1vve2jsk9M` (new) | 03..03i, [03j-r3-remainder.md](03j-r3-remainder.md) | R3 data done; R3 remainder running |
| 4 | `ses_db2c8f7e6ffeosP1HgBs3zq1vu` (new) | 04..04n, [04o-s1-gpio-risk.md](04o-s1-gpio-risk.md) | R5 applied; S1 GPIO risk running |
| 5 | `ses_db2d4ffabffef2xjRW3mUFpgmi` (new) | 05..05w, [READINESS.md](READINESS.md) | R3 data readiness recorded: audit 165; R3 remainder/R5/C6c/S1 pending |

When a stream finishes, its row is updated and the next task is assigned to
the same session, so the five stay open until the Z-family cards are done.
