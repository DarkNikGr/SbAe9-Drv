# Workstream status

Five background agents were launched for the Z-family reverse engineering.
Each writes only its own file; the driver stays untouched while they run.

| # | Session | Output | State |
|---|---------|--------|-------|
| 1 | `ses_db3773847ffebVucpNIu7QNlWl` | 01, 01b, 01c, [01d-codec-tables-c.md](01d-codec-tables-c.md) | 01c done; 1d running |
| 2 | `ses_db3773846ffeyys70qtM5dylXA` | 02, 02b, [02c-z-alsa-map.md](02c-z-alsa-map.md) | 2b done; 2c running |
| 3 | `ses_db3773844ffe6xZYZXe5Qq1ojZ` | 03, [03b-z-verbs.md](03b-z-verbs.md) | 3b running |
| 4 | `ses_db3773843ffe6k1QdSdWDy6Bdy` | 04, 04b, [04c-z-data-tables.md](04c-z-data-tables.md) | 4b done; 4c running |
| 5 | `ses_db3773841ffeAb6MqG1lzWDHHM` | 05, 05b, 05c, 05d, 05e, [05f-z-config-plan.md](05f-z-config-plan.md) | 5e done; 5f running |

When a stream finishes, its row is updated and the next task is assigned to
the same session, so the five stay open until the Z-family cards are done.
