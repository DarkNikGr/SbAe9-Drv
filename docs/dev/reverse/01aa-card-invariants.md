# 01aa — Z-family card-table invariants

Status: **static source gate; no build, module load, hardware, QEMU or
audio.** The only files written for this task are
`tests/z-family-cards.sh` and this page. No driver source was edited.

The test is the authority. This page records what it asserts, how it parses
the table, the result observed on the current tree, and the mutations used
to prove each check can fail.

---

## 0. How to run

```sh
cd /home/darknik/work/zxr-final
tests/z-family-cards.sh
echo "exit=$?"
```

- Executable, `bash -n` clean.
- Exit 0: `RESULT: PASS`.
- Exit 1: `RESULT: FAIL`, one `  [FAIL] file:line: ...` line per violation.

It reads only these source files:

| File | What is parsed |
| --- | --- |
| `creative_board_id.c` | advertised Z-family PCI ids (`CREATIVE_BOARD_Z/ZX/ZSE/ZXR` rows) |
| `cards/z/z_cards.c` | `Z_PROFILE_ROW` macro body and every invocation |
| `cards/z/zxr/zxr.h` | the card-owned `Z_CARD_ROW_ZXR` row macro |
| `cards/z/z.h` | `enum z_card_id` member order/values |
| `creative_core.c` | `z_probe_ready` description and write site |

The test makes no network, build, sysfs or hardware access.

---

## 1. Invariants

### 1.1 Advertised PCI ids ↔ descriptor rows

Every `creative_pci_ids[]` entry whose kind is `CREATIVE_BOARD_Z`,
`CREATIVE_BOARD_ZX`, `CREATIVE_BOARD_ZSE` or `CREATIVE_BOARD_ZXR` must have
exactly one `z_cards[]` row with the same `pci_subsys`, and every descriptor
row must point at one of those advertised ids. `CREATIVE_BOARD_OTHER` rows
(the `0x0010` legacy Z id, Recon3D, AE boards) are deliberately excluded:
they are known ids, not advertised Z-family descriptors.

Duplicate descriptor PCI ids fail even if the advertised set still matches.

### 1.2 Codec SSIDs are exactly the five-card set

For a Z-family row, the codec SSID must be the PCI subsystem number in the
`1102xxxx` codec namespace:

| Card | PCI subsystem | Codec SSID |
| --- | ---: | ---: |
| Z | `0x0023` | `0x11020023` |
| Z | `0x0024` | `0x11020024` |
| Z | `0x0027` | `0x11020027` |
| Zx | `0x0025` | `0x11020025` |
| Z SE | `0x0028` | `0x11020028` |
| ZxR | `0x0033` | `0x11020033` |

The gate checks the exact PCI↔SSID pair (`SSID == 0x11020000 | PCI`), that
all six pairs exist, that no codec SSID is duplicated, and that a row cannot
carry a PCI id outside the six expected ids. An SSID that is one of the six
but belongs to a different PCI row also fails.

### 1.3 `.seq_ops` is ZxR-only

The ZxR row is the only row allowed to set `.seq_ops`, and it must set it.
Both the ZxR row macro and the shared `Z_PROFILE_ROW` macro body are checked,
so a ZxR-only hook cannot be smuggled into the Z/Zx/Z SE rows by editing the
shared macro.

This is the literal invariant requested. If a future tree drops
`.seq_ops` from `Z_CARD_ROW_ZXR` (for example by reverting the C6c/02r
work), this gate fails on purpose rather than silently accepting a missing
card-owned hook.

### 1.4 Non-ZxR rows claim no ZxR-only controls/profiles

The shared `Z_PROFILE_ROW` body and every non-ZxR row are scanned for:

- `.fx`, `.pcm`, `.seq_hw`, `.dbpro_cad`, `.dbpro_ssid`, `.direct_capable`;
- `Z_CAP_DBPRO`, `Z_CAP_600OHM`, `Z_CAP_I2S_DAC`,
  `Z_CAP_SURROUND_RELAY`, `Z_CAP_DIRECT`, `Z_ZXR_Z_CAPS`;
- `zxr_fx_profile`, `zxr_pcm_profile`, `zxr_seq_hw`, `zxr_seq_ops`.

A hit on a non-ZxR row fails at that row's `file:line` (or at the
`Z_PROFILE_ROW` definition line when the shared body is the source).

### 1.5 `z_probe_ready` bits are Z=1, Zx=2, Z SE=4, ZxR=8

The gate requires:

1. `enum z_card_id` to be exactly `Z_CARD_Z, Z_CARD_ZX, Z_CARD_ZSE,
   Z_CARD_ZXR` with implicit values `0,1,2,3` (or equivalent explicit
   values), so `BIT(id)` is `1,2,4,8`.
2. No extra or reordered enum member, and no duplicate bit value.
3. The `MODULE_PARM_DESC(z_probe_ready, ...)` text to state exactly
   `Z=1, Zx=2, Z SE=4, ZxR=8`.
4. The probe to set the parameter from
   `BIT(chip->board->z->id)`.
5. Every enum member to have at least one descriptor row. Z has three rows
   (0023/0024/0027); each of Zx, Z SE and ZxR has one. The card-id set is
   complete and the four bits are distinct and unique.

### 1.6 Every row has a name and a defined `z_ops`

The descriptor has no member literally named `z_ops`; this invariant is
implemented as the row's `z_caps` expression (the row's Z operations/caps
definition). Each row must also define the basic profile pointers `pincfg`
and `optical`.

For the shared `Z_PROFILE_ROW` body the gate additionally requires `.id`,
`.pci_subsys`, `.codec_ssid`, `.name`, `.driver_id`, `.z_caps`, `.pincfg`
and `.optical` to be present. The ZxR row is checked field-by-field through
`Z_CARD_ROW_ZXR`.

The test prints the full row/ops matrix (id, PCI, SSID, name, driver, caps,
pincfg, gpio, optical, fx, pcm, seq_hw, seq_ops) and a per-card summary with
the row count and `z_probe_ready` bit.

---

## 2. Parsing notes

- The two descriptor sources are parsed as macros, not as compiled C. This
  keeps the gate source-only and independent of the kernel build.
- `Z_PROFILE_ROW` invocations are accumulated until parentheses balance, so
  two-line rows and future one-line rows both parse.
- The macro bodies are joined across backslash continuations before field
  matching, which is why editing the shared body is visible to checks 3, 4
  and 6.
- PCI ids and SSIDs are normalised to lowercase 16/32-bit hex before
  comparison.
- Malformed numeric fields fail with `file:line` instead of reaching a shell
  arithmetic error.

---

## 3. Result on the current tree

Observed on the working tree at the time of writing (the tree containing the
ZxR `.seq_ops` row from the C6c/C8b bring-up work; rerun the test for the
current checkout):

```text
Rows: 6; advertised PCI ids: 6; checks: 21 passed, 0 failed
RESULT: PASS
exit=0
```

Current row matrix:

| Card | Row | PCI | Codec SSID | `z_caps` | fx | pcm | seq_hw | seq_ops |
| --- | --- | ---: | ---: | --- | --- | --- | --- | --- |
| Z | `cards/z/z_cards.c:36` | `0x0023` | `0x11020023` | `Z_PROFILE_Z_CAPS \| 0` | — | — | — | — |
| Z | `cards/z/z_cards.c:38` | `0x0024` | `0x11020024` | `Z_PROFILE_Z_CAPS \| 0` | — | — | — | — |
| Z | `cards/z/z_cards.c:41` | `0x0027` | `0x11020027` | `Z_PROFILE_Z_CAPS \| 0` | — | — | — | — |
| Zx | `cards/z/z_cards.c:43` | `0x0025` | `0x11020025` | `Z_PROFILE_Z_CAPS \| Z_CAP_FRONT_PANEL` | — | — | — | — |
| Z SE | `cards/z/z_cards.c:45` | `0x0028` | `0x11020028` | `Z_PROFILE_Z_CAPS \| 0` | — | — | — | — |
| ZxR | `cards/z/zxr/zxr.h:24` | `0x0033` | `0x11020033` | `Z_ZXR_Z_CAPS` | `zxr` | `zxr` | `zxr` | `zxr` |

Per-card bits:

| Card | `z_probe_ready` bit | Rows |
| --- | ---: | --- |
| Z | 1 | 0023, 0024, 0027 |
| Zx | 2 | 0025 |
| Z SE | 4 | 0028 |
| ZxR | 8 | 0033 |

Key source locations at that observation:

- advertised ids: `creative_board_id.c:63-68`;
- shared Z row: `cards/z/z_cards.c:16` and rows `36/38/41/43/45`;
- ZxR row: `cards/z/zxr/zxr.h:24-40`, with `.seq_ops` at line 30;
- enum: `cards/z/z.h:66-71`;
- `z_probe_ready` description: `creative_core.c:95`;
- write site: `creative_core.c:4216-4217`.

This is a source gate, not a support claim. It says nothing about whether a
Z, Zx or Z SE card probes, binds, mixes or plays audio; READINESS.md remains
the evidence dashboard for that.

---

## 4. Mutation evidence

Each check was exercised against a temporary copy of the five source files
plus the test, with the original tree left untouched. All mutations fail the
gate and exit 1.

| Check | Mutation | Observed failure |
| --- | --- | --- |
| 1 | delete the `0x0027` descriptor row | `creative_board_id.c:66: advertised Sound Blaster Z PCI subsystem 0x0027 has no descriptor row` |
| 1 | change row 0024's PCI to `0x0023` | `cards/z/z_cards.c:38: duplicate descriptor row for PCI 0x0023` |
| 2 | change `0x11020028` to `0x11020029` | `cards/z/z_cards.c:45: PCI 0x0028 (Z SE) has codec SSID 0x11020029, expected 0x11020028` |
| 2 | change `0x11020024` to `0x11020023` | `duplicate codec SSID 0x11020023` plus PCI/SSID mismatch |
| 3 | remove `.seq_ops` from `Z_CARD_ROW_ZXR` | `cards/z/zxr/zxr.h:24: ZxR row has no .seq_ops` |
| 3 | add `.seq_ops` to `Z_PROFILE_ROW` | `cards/z/z_cards.c:16: Z_PROFILE_ROW (non-ZxR rows) defines .seq_ops` |
| 4 | add `.fx = &zxr_fx_profile` to `Z_PROFILE_ROW` | `cards/z/z_cards.c:16: Z_PROFILE_ROW (non-ZxR rows) claims ZxR-only .fx` |
| 5 | change the description to `ZxR=9` | `creative_core.c:95: z_probe_ready description bits are '... ZxR=9'` |
| 5 | swap `Z_CARD_ZSE`/`Z_CARD_ZXR` in the enum | `cards/z/z.h:69/70: Z_CARD_ZXR = 2, expected 3` (and Z SE = 3, expected 2) |
| 6 | make the Z SE name `""` | `cards/z/z_cards.c:45: descriptor row Z_CARD_ZSE has an empty name` |
| 6 | remove `.pincfg` from `Z_PROFILE_ROW` | `cards/z/z_cards.c:16: Z_PROFILE_ROW does not define .pincfg` |

The unmodified copy reports `RESULT: PASS`, exit 0, so the failures are
caused by the mutations and not by the harness.

---

## 5. Boundaries

- No driver source was edited, no module was built or loaded, no mixer value
  was written, no QEMU/VM was started and no audio was played.
- The gate intentionally has no hardware path. Hardware readiness stays with
  `READINESS.md`, `tests/z-family-probe.sh` and `tests/zxr-acceptance.sh`.
- `tests/z-family-names.sh` covers naming/ownership; this gate covers the
  table's identity, SSID, hook-ownership, bitmask and row-definition
  invariants. They are complementary and can be run together.
