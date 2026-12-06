# Z-family driver — completion status (2026-12-07)

**Headline:** the Z-family driver is about **41% complete overall** — but that
number is pulled down by the missing hardware for Z/Zx/Z SE. The **ZxR is
~95%**, the **Z SE ~40%**, and **Z/Zx ~15%**.

## Per-card score

| Card | Descriptor/IDs | Bring-up | Controls | PCM | Hardware validation | Total |
|---|---:|---:|---:|---:|---:|---:|
| **ZxR (0033)** | 100% | 100% | 95% | 95% | 90% | **~95%** |
| **Z SE (0028)** | 100% | 80% (software) | 25% | 20% | 0% | **~40%** |
| **Z (0023/24/27)** | 100% | 10% | 5% | 5% | 0% | **~15%** |
| **Zx (0025)** | 100% | 10% | 5% | 5% | 0% | **~15%** |

**Overall completion (equal weight per card):**

**(95 + 40 + 15 + 15) / 4 ≈ 41%**

## What is at 100%

- Refactor/architecture: naming audit **PASS 0** (`tests/z-family-names.sh`,
  10 files clean), `cards/z` / `cards/zxr` ownership, shared engine.
- Descriptors, PCI IDs, codec SSIDs (0023/24/27, 0025, 0028, 0033) and
  `z_probe_ready` bits (Z=1, Zx=2, Z SE=4, ZxR=8); card-invariant gate
  **21/21 PASS**.
- ZxR regression: **296 PASS / 0 FAIL / 16 SKIP**, 74 controls,
  Direct/FX/PCM, hardware acceptance on the real card.
- Host A/B for review findings 1–4: relay traces `z_gpio_command
  0x002,0x103,0x105` / `0x005,0x103,0x102`, Master mute parks and reopens
  the Direct pin (`ctl 0xc0 -> 0x0 -> 0xc0`), Speaker EQ sends **0**
  `0x96/0x1f` writes on headphones.
- SBC **640 tests OK**, AudioMon **160 tests OK**, install/packaging fixes
  (BDL max per card, compressed firmware, dracut gating, bridge hardening,
  rollback).

## What is missing (the other ~59%)

- **Z SE:** the S1 software path exists (C6c+C8b bring-up, static S1
  contract 17/17), but **no S1–S4 has run on hardware**. Controls are only
  Master Volume/Switch + Card Model; the full surface and PCM map are
  targets.
- **Z / Zx:** descriptors/IDs only; root selection still refuses them, no
  bring-up/controls/PCM, zero hardware validation.
- **ZxR:** manual checks remain (relay click on every Direct transition,
  600 Ω toggle while muted, live numids on the fixed build, jack timing).

## What moves the needle

- Z SE S1–S4 on hardware: **+~15 points** (41% → ~56%).
- Z/Zx bring-up + validation: **+~30 points** (→ ~85–90%).
- ZxR manual finish: **+~1–2 points**.

## Verdict

As a **generic Z-family module** it is architecturally and functionally
ready for the ZxR, but as a **four-card family** it is ~41% — not because
the infrastructure is missing, but because 3 of the 4 cards have not gone
through hardware bring-up.

## Evidence basis

- Branch `sb-refactor` at `b4880db`; module `0.14.0-zxr`, srcversion
  `29790B8C2BFB00B4A49749E`, 74 controls.
- Branch `zxr-final` at `5dace2b` with the same review fixes in the
  pre-refactor layout.
- SBC `89db0b6`, AudioMon `47075f8`.
- Software tests: naming PASS, card invariants 21/21, family suite
  4 PASS / 4 SKIP, read-only acceptance 89 PASS / 0 FAIL / 6 SKIP,
  hardware acceptance 296 PASS / 0 FAIL / 16 SKIP.
