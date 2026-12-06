# Workstream status

Five background agents were launched for the Z-family reverse engineering.
Each writes only its own file; the driver stays untouched while they run.

| # | Session | Output | State |
|---|---------|--------|-------|
| 1 | `ses_db3773847ffebVucpNIu7QNlWl` | [01-windows-packages.md](01-windows-packages.md), [01b-0075-settings.md](01b-0075-settings.md), [01c-cthdb-codec-tables.md](01c-cthdb-codec-tables.md) | 01/1b done; 1c running |
| 2 | `ses_db3773846ffeyys70qtM5dylXA` | [02-command.md](02-command.md), [02b-z-controls.md](02b-z-controls.md) | 02 done; 2b running |
| 3 | `ses_db3773844ffe6xZYZXe5Qq1ojZ` | [03-hda-verbs.md](03-hda-verbs.md), [03b-z-verbs.md](03b-z-verbs.md) | 03 done; 3b running |
| 4 | `ses_db3773843ffe6k1QdSdWDy6Bdy` | [04-hardware.md](04-hardware.md), [04b-z-pinmaps.md](04b-z-pinmaps.md) | 04 done; 4b running |
| 5 | `ses_db3773841ffeAb6MqG1lzWDHHM` | [05-z-family-plan.md](05-z-family-plan.md), [05b-zxr-split-map.md](05b-zxr-split-map.md), [05c-contract-review.md](05c-contract-review.md), [05d-c0-c1.md](05d-c0-c1.md) | 05/05b/05c done; 5d running |

When a stream finishes, its row is updated and the next task is assigned to
the same session, so the five stay open until the Z-family cards are done.
