# Workstream status

Five background agents were launched for the Z-family reverse engineering.
Each writes only its own file; the driver stays untouched while they run.

| # | Session | Output | State |
|---|---------|--------|-------|
| 1 | `ses_db3773847ffebVucpNIu7QNlWl` | 01..01g, [01h-c6-zseq.md](01h-c6-zseq.md) | 1g done (applied); 1h running |
| 2 | `ses_db3773846ffeyys70qtM5dylXA` | 02..02h, [02i-z-enable.md](02i-z-enable.md) | 2h done; 2i running |
| 3 | `ses_db3773844ffe6xZYZXe5Qq1ojZ` | 03..03e, [03f-c7-zcore.md](03f-c7-zcore.md) | 3e done (applied); 3f running |
| 4 | `ses_db3773843ffe6k1QdSdWDy6Bdy` | 04..04f, [04g-c8-bringup.md](04g-c8-bringup.md) | 4f done (C4 applied); 4g running |
| 5 | `ses_db3773841ffeAb6MqG1lzWDHHM` | 05..05l, [05m-zse-matrix.md](05m-zse-matrix.md) | 5l done (applied); 5m running |

When a stream finishes, its row is updated and the next task is assigned to
the same session, so the five stay open until the Z-family cards are done.
