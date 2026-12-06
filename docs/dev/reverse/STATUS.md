# Workstream status

Five background agents were launched for the Z-family reverse engineering.
Each writes only its own file; the driver stays untouched while they run.

| # | Session | Output | State |
|---|---------|--------|-------|
| 1 | `ses_db3773847ffebVucpNIu7QNlWl` | 01, 01b, 01c, 01d, 01e, [01f-family-type-verbs.md](01f-family-type-verbs.md) | 1e done (applied); 1f running |
| 2 | `ses_db3773846ffeyys70qtM5dylXA` | 02, 02b, 02c, 02d, 02e, [02f-z-config-test.md](02f-z-config-test.md) | 2e done; 2f running |
| 3 | `ses_db3773844ffe6xZYZXe5Qq1ojZ` | 03, 03b, 03c, [03d-z-route-patch.md](03d-z-route-patch.md) | 3c done; 3d running |
| 4 | `ses_db3773843ffe6k1QdSdWDy6Bdy` | 04, 04b, 04c, 04d, [04e-z-data-patch.md](04e-z-data-patch.md) | 4d done; 4e running |
| 5 | `ses_db3773841ffeAb6MqG1lzWDHHM` | 05, 05b, 05c, 05d, 05e, 05f, 05g, [05h-c3-infx.md](05h-c3-infx.md) | 5g done; 5h running |

When a stream finishes, its row is updated and the next task is assigned to
the same session, so the five stay open until the Z-family cards are done.
