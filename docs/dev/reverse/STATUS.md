# Workstream status

Five background agents were launched for the Z-family reverse engineering.
Each writes only its own file; the driver stays untouched while they run.

| # | Session | Output | State |
|---|---------|--------|-------|
| 1 | `ses_db3773847ffebVucpNIu7QNlWl` | 01, 01b, 01c, 01d, 01e, 01f, [01g-family-type-verbs-patch.md](01g-family-type-verbs-patch.md) | 1f done; 1g running |
| 2 | `ses_db3773846ffeyys70qtM5dylXA` | 02, 02b, 02c, 02d, 02e, 02f, 02g, [02h-zx-zse-verification.md](02h-zx-zse-verification.md) | 2g done; 2h running |
| 3 | `ses_db3773844ffe6xZYZXe5Qq1ojZ` | 03, 03b, 03c, 03d, [03e-z-route-rebased.md](03e-z-route-rebased.md) | 3d done; 3e running |
| 4 | `ses_db3773843ffe6k1QdSdWDy6Bdy` | 04, 04b, 04c, 04d, 04e, [04f-c4-outfx-patch.md](04f-c4-outfx-patch.md) | 4e done (applied); 4f running |
| 5 | `ses_db3773841ffeAb6MqG1lzWDHHM` | 05, 05b, 05c, 05d, 05e, 05f, 05g, 05h, 05i, 05j, 05k, [05l-zse-skeleton.md](05l-zse-skeleton.md) | 5k done; 5l running |

When a stream finishes, its row is updated and the next task is assigned to
the same session, so the five stay open until the Z-family cards are done.
