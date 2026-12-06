# Workstream status

Five background agents were launched for the Z-family reverse engineering.
Each writes only its own file; the driver stays untouched while they run.

| # | Session | Output | State |
|---|---------|--------|-------|
| 1 | `ses_db3773847ffebVucpNIu7QNlWl` | 01, 01b, 01c, 01d, [01e-type-verbs-integration.md](01e-type-verbs-integration.md) | 1d done; 1e running |
| 2 | `ses_db3773846ffeyys70qtM5dylXA` | 02, 02b, 02c, 02d, [02e-z-controls-test.md](02e-z-controls-test.md) | 2d done; 2e running |
| 3 | `ses_db3773844ffe6xZYZXe5Qq1ojZ` | 03, 03b, [03c-z-route-c.md](03c-z-route-c.md) | 3b done; 3c running |
| 4 | `ses_db3773843ffe6k1QdSdWDy6Bdy` | 04, 04b, 04c, [04d-z-data-integration.md](04d-z-data-integration.md) | 4c done; 4d running |
| 5 | `ses_db3773841ffeAb6MqG1lzWDHHM` | 05, 05b, 05c, 05d, 05e, 05f, [05g-next-extraction.md](05g-next-extraction.md) | 5f done; 5g running |

When a stream finishes, its row is updated and the next task is assigned to
the same session, so the five stay open until the Z-family cards are done.
