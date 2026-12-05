# ZxR v2 — wave board

Status: `open` / `running` / `done` / `blocked`.
A role stays on the board across waves; it is re-opened when a new gap needs
its expertise.

## Wave 1 — Windows driver analysis

Source tree: `/home/darknik/work/zxr-v2-win/` (see `manifest.sha256`).
Linux tree: `/home/darknik/work/zxr-final` (branch `zxr-v2`).

| # | Role | Mission | Output |
|---|---|---|---|
| 1 | Package cartographer | Inventory installer/CD: files, versions, cabs, INF/SYS/CAT, firmware, hashes | `findings/01-package.md` |
| 2 | INF/registry analyst | Device IDs, services, AddReg defaults, APO/effects, interfaces, power keys | `findings/02-inf-registry.md` |
| 3 | Kernel PE analyst | Static analysis of `.sys`: imports, sections, version, IOCTLs, dispatch, strings | `findings/03-kernel-pe.md` |
| 4 | DSP/firmware analyst | Find and fingerprint firmware/microcode; command and register tables | `findings/04-firmware.md` |
| 5 | Control-panel/APO analyst | User-mode features, defaults, hidden knobs, presets (SBX/EQ/Scout/DBpro/600 Ω) | `findings/05-usermode.md` |
| 6 | GPIO/relay analyst | Pin/GPIO verbs, relay and jack-detect behavior, mute ordering | `findings/06-gpio-relay.md` |
| 7 | Streaming analyst | Rates, formats, Direct mode, speaker config, DDL/DTS, ASIO/buffers | `findings/07-streaming.md` |
| 8 | Linux parity analyst | Gap matrix: Windows evidence vs `creative_zxr_*.c`, SBC, AudioMon | `findings/08-gap-matrix.md` |
| 9 | Verification designer | Automated + hardware test design per gap; suite extensions | `findings/09-test-plan.md` |
| 10 | Install-model analyst | Driver-store/service/firmware-update flow; what Linux install must mirror | `findings/10-install-model.md` |

## Wave log

- 2026-12-05: branch `zxr-v2` created in driver/SBC/AudioMon from `zxr-final`.
- 2026-12-05: acquired Windows package; wave 1 started.

## Closed gaps

(none yet)
