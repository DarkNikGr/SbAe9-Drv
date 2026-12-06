# Workstream status

Five background agents were launched for the Z-family reverse engineering.
Each writes only its own file; the driver stays untouched while they run.

| # | Session | Output | State |
|---|---------|--------|-------|
| 1 | `ses_db2c3b599ffeLqBGcbL08AvVmH` (new) | 01..01t, [01u-zxr-regression.md](01u-zxr-regression.md) | R5 callsites verified; independent ZxR regression running |
| 2 | `ses_db2c8f7e8ffevo7qmWyMwmTV65` (new) | 02..02p, [02q-c6c-c8b-over-r3r5.md](02q-c6c-c8b-over-r3r5.md) | C6c/C8b over R3+R5 running |
| 3 | `ses_db2c39e95ffeQCp8uIxwiRGy1L` (new) | 03..03j, [03k-r3-over-r5.md](03k-r3-over-r5.md) | R3 remainder PASS; rebase over R5 running |
| 4 | `ses_db2c8f7e6ffeosP1HgBs3zq1vu` (new) | 04..04n, [04o-s1-gpio-risk.md](04o-s1-gpio-risk.md) | R5 applied; S1 GPIO risk running |
| 5 | `ses_db2c6064effeO7jJ4eQEpy1oy7` (new) | 05..05y, per-card docs | docs audit done; stale OPTIONS/firmware docs running |

When a stream finishes, its row is updated and the next task is assigned to
the same session, so the five stay open until the Z-family cards are done.
