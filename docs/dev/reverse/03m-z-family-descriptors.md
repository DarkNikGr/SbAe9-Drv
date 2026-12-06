# 03m — Z / Zx / Z SE descriptor completion

Status: **static, apply-checked and build-checked; no hardware run, no
module load, no QEMU.** This document is the only file written. No driver
source in `/home/darknik/work/zxr-final` was edited.

Basis: `158a160` (the source tree; the branch tip advanced through
docs-only commits while this ran). Inputs: `cards/z/z_cards.c`,
`cards/z/z.h`, `cards/z/z_family.c`, `cards/z/zse/zse.c`,
`cards/z/z/z.c`, `docs/dev/reverse/04c-z-data-tables.md`,
`docs/dev/reverse/03k-r3-over-r5.md`, `docs/dev/reverse/FINAL-GATE.md`,
`docs/dev/reverse/02q-c6c-c8b-over-r3r5.md`, and the 02r/04p artifacts
present in `/tmp/opencode/final/` and `/tmp/`.

Legend: **[E]** observed command/build result, **[D]** derived from source,
**[?]** needs a physical card or a later patch.

---

## 0. Result, and the state the task assumed

The task statement says the table currently has "only the ZxR row". That is
**not true of `158a160`**: `cards/z/z_cards.c` already contains five
`Z_PROFILE_ROW` entries (0023/0024/0027, 0025, 0028) plus
`Z_CARD_ROW_ZXR`. The rows landed before the R3-remainder commit; they are
not a pending addition. [E]

The two ordering inputs also do not remove them:

| Input | Touches `z_cards.c`? | What it actually does |
|---|---|---|
| 02r working artifact, `/tmp/opencode/final/02r.patch` (sha256 `6566d303…cad4e4`) | **No** — 14 files, `z_cards.c` absent | Adds `zxr_seq_ops` and `.seq_ops = &zxr_seq_ops` to `Z_CARD_ROW_ZXR` in `cards/z/zxr/zxr.h`/`zxr_data.c`; wires Z SE `zse_ops` to the C8b helpers [E]. `02r-final-combined.md` §2-§3 records the same resolution: the row stays `Z_CARD_ROW_ZXR` |
| 04p patch A, `/tmp/04p-A-rebased.patch` (sha256 `1e339dcf…c0fa`) | **No** — one file | Rewrites `cards/z/z/z_route.c`; adds `z_out_gpio` [E] |

Consequently there is **no row-adding delta to apply to unmodified HEAD or
to the 02r artifact**: the rows are already there. §3 therefore provides
the canonical row diff against the **ZxR-only array shape** that
`03k`/`FINAL-GATE` describe after a combined merge; it is the patch to use
only if that merge drops the Z/Zx/Z SE entries. A preflight guard (§3.3)
refuses to apply it when the rows are already present.

Observed checks (all in detached `/tmp` worktrees, source-only):

| Check | Base shape | Result |
|---|---|---|
| `git apply --check --whitespace=error` | `158a160` + 02r, ZxR-only array | **rc 0** [E] |
| `git apply` then compare to canonical array | same | **rc 0**, byte-identical [E] |
| `make -j4` | `158a160` + 02r + rows added | **rc 0**, no `error:`/`warning:`; `.ko` 9,299,400 B, srcversion `2225EF9B95AD76B3D3075A1` [E] |
| `make -j4` | `158a160` only + rows added | **rc 0**, no `error:`/`warning:` [E] |
| `git apply -R --check` | patched tree | **rc 0** [E] |
| `git apply --check` | `158a160` + 02r, rows still present | **rc 1** (would duplicate; guard exits 2) [E] |
| `git diff --check` | patched tree | **rc 0** [E] |

None of this is a support claim. Descriptors, a build and an apply-check are
not card support; see §6.

---

## 1. Exact current `z_cards[]` layout

`cards/z/z_cards.c:14-50` at `158a160` (post-02r only adds `.seq_ops` to
the ZxR row through `Z_CARD_ROW_ZXR`; the Z rows are unchanged):

```c
/* out_pins is the provisional in-tree table; pin 1 is 192KSR and must not
 * be driven from output switching until the 04c §7-5 capture lands. */
#define Z_PROFILE_ROW(_id, _pci, _ssid, _name, _drv, _pincfg, _extra_caps) \
{									\
	.id = _id, .pci_subsys = _pci, .codec_ssid = _ssid,		\
	.name = _name, .driver_id = _drv,				\
	.z_caps = Z_PROFILE_Z_CAPS | (_extra_caps),			\
	.pincfg = _pincfg, .pincfg_count = ARRAY_SIZE(_pincfg),		\
	.gpio = z_gpio_z, .optical = &z_optical_z,			\
	.out_pins = { 7, 4, 1 }, .out_spk = { 0, 1, 1 },		\
	.out_hp = { 1, 1, 0 },						\
	.dac2port_spk = 0x18, .dac2port_hp = 0x12,			\
	.alt_dac_mapping = Z_ALT_DAC_MAPPING, .use_alt_dacmap = true,	\
	.calib_delay_us = Z_CALIB_DELAY_Z,				\
	.main_cad = 1, .firmware_name = "ctefx.bin",			\
	.dsp_ready_addr = 0x40004,					\
	.pmr1_snsp = 0, .pmr1_pdsns = 0, .line_out_clamp = true,	\
}


const struct z_card_desc z_cards[] = {
	/* Sound Blaster Z: three PCI/codec subsystem pairs, one board. */
	Z_PROFILE_ROW(Z_CARD_Z,   0x0023, 0x11020023, "Sound Blaster Z",
		      "SB-Z", z_pincfg_zbase, 0),
	Z_PROFILE_ROW(Z_CARD_Z,   0x0024, 0x11020024, "Sound Blaster Z",
		      "SB-Z", z_pincfg_zbase, 0),
	/* 0027 has no PinConfig block; use the inherited global block. */
	Z_PROFILE_ROW(Z_CARD_Z,   0x0027, 0x11020027, "Sound Blaster Z",
		      "SB-Z", z_pincfg_z27, 0),
	Z_PROFILE_ROW(Z_CARD_ZX,  0x0025, 0x11020025, "Sound Blaster Zx",
		      "SB-Zx", z_pincfg_zbase, Z_CAP_FRONT_PANEL),
	Z_PROFILE_ROW(Z_CARD_ZSE, 0x0028, 0x11020028, "Sound Blaster Z SE",
		      "SB-ZSE", z_pincfg_zbase, 0),
	/* Card-owned row: data and pointer targets live in cards/z/zxr/. */
	Z_CARD_ROW_ZXR,
};
const unsigned int z_card_count = ARRAY_SIZE(z_cards);
```

Indexes are part of the contract:

| Index | Row | Board object that points at it |
|---:|---|---|
| 0 | Z 0023 | `creative_board_z.z = &z_cards[0]` (`z_cards.c:83`) |
| 1 | Z 0024 | — (`creative_board_z` still points at index 0) |
| 2 | Z 0027 | — (same) |
| 3 | Zx 0025 | `creative_board_zx.z = &z_cards[3]` (`z_cards.c:92`) |
| 4 | Z SE 0028 | `creative_board_zse.z = &z_cards[4]` (`zse/zse.c:51`) |
| 5 | ZxR 0033 | `creative_board_zxr.z = &z_cards[5]` (`zxr/zxr_core.c:840`) |

`z_card_by_pci()` scans `.pci_subsys` (`z_cards.c:52`),
`z_card_by_codec()` scans `.codec_ssid` (`z_cards.c:68`), and
`z_family_select()` ignores PCI and calls `z_card_by_codec()`
(`z_cards.c:62`). **`z_family_select()` has no caller at this HEAD.** [E]

### 1.1 One row, field by field

| Field | Z 0023/0024 | Z 0027 | Zx 0025 | Z SE 0028 | Notes |
|---|---|---|---|---|---|
| `.id` | `Z_CARD_Z` | `Z_CARD_Z` | `Z_CARD_ZX` | `Z_CARD_ZSE` | `enum z_card_id` |
| `.pci_subsys` | `0x0023` / `0x0024` | `0x0027` | `0x0025` | `0x0028` | PCI subsystem device, `1102:0012` |
| `.codec_ssid` | `0x11020023` / `0x11020024` | `0x11020027` | `0x11020025` | `0x11020028` | HDAUDIO codec SSID |
| `.name` | `"Sound Blaster Z"` | same | `"Sound Blaster Zx"` | `"Sound Blaster Z SE"` | card shortname |
| `.driver_id` | `"SB-Z"` | `"SB-Z"` | `"SB-Zx"` | `"SB-ZSE"` | ALSA driver id |
| `.z_caps` | `Z_PROFILE_Z_CAPS` | same | `Z_PROFILE_Z_CAPS \| Z_CAP_FRONT_PANEL` | `Z_PROFILE_Z_CAPS` | see §2.2 |
| `.fx` | `NULL` | `NULL` | `NULL` | `NULL` | no InFX/OutFX profile |
| `.pcm` | `NULL` | `NULL` | `NULL` | `NULL` | selects `z_pcm_default` |
| `.seq_hw` | `NULL` | `NULL` | `NULL` | `NULL` | no Z pin/stream row yet |
| `.seq_ops` | `NULL` | `NULL` | `NULL` | `NULL` | **ZxR-only** |
| `.pincfg` | `z_pincfg_zbase` | `z_pincfg_z27` | `z_pincfg_zbase` | `z_pincfg_zbase` | 9 NIDs each |
| `.pincfg_count` | `ARRAY_SIZE(...)` = 9 | 9 | 9 | 9 | |
| `.gpio` | `z_gpio_z` | same | same | same | 6 entries |
| `.optical` | `&z_optical_z` | same | same | same | `{1, 0x0c, 0x0d, 0x0e}` |
| `.out_pins` | `{7, 4, 1}` | same | same | same | pin 1 is 192KSR, never driven |
| `.out_spk` | `{0, 1, 1}` | same | same | same | provisional in-tree |
| `.out_hp` | `{1, 1, 0}` | same | same | same | provisional in-tree |
| `.dac2port_spk` | `0x18` | same | same | same | in-tree value [?] |
| `.dac2port_hp` | `0x12` | same | same | same | |
| `.alt_dac_mapping` | `Z_ALT_DAC_MAPPING` = `0xff010200` | same | same | same | |
| `.use_alt_dacmap` | `true` | same | same | same | |
| `.calib_delay_us` | `{198,198,0,0,0,0}` | same | same | same | FL,FR,C,LFE,RL,RR |
| `.main_cad` | `1` | same | same | same | |
| `.dbpro_cad` | `0` | `0` | `0` | `0` | no DBpro |
| `.dbpro_ssid` | `0` | `0` | `0` | `0` | |
| `.firmware_name` | `"ctefx.bin"` | same | same | same | |
| `.dsp_ready_addr` | `0x40004` | same | same | same | |
| `.direct_capable` | `false` | `false` | `false` | `false` | `Z_CAP_DIRECT` absent |
| `.pmr1_snsp` | `0` | same | same | same | |
| `.pmr1_pdsns` | `0` | same | same | same | |
| `.line_out_clamp` | `true` | same | same | same | per-channel −1 dB clamp |
| `.capture_max` | `0` | `0` | `0` | `0` | 0 is used literally by `z_core.c`; no capture controls at S1 |
| `.mic_boost_max` | `0` | `0` | `0` | `0` | same |

There is **no `z_ops` field** in `struct z_card_desc`. The operational
hooks are `.seq_ops` (card sequence hooks) and the separate
`struct creative_board_ops` on the board object. Adding a `z_ops` name would
require a contract change and is not part of this patch.

After 02r, `Z_CARD_ROW_ZXR` (`zxr/zxr.h:24-45`) carries
`.seq_ops = &zxr_seq_ops`; the five `Z_PROFILE_ROW` rows above do not, so
their `.seq_ops` stays `NULL` as intended. [E]

---

## 2. What a Z / Zx / Z SE row must contain

### 2.1 Identity: five rows for three cards

The Z card has three PCI/codec pairs; Zx and Z SE have one each. A
"three-card" implementation therefore needs **five descriptor rows**, not
three, because 0027 has a different pin table.

| Card | Rows | PCI subsys | Codec SSID | Name | Driver | Pincfg | Extra caps |
|---|---|---:|---|---|---|---|---|
| Z | 0 | `0x0023` | `0x11020023` | `Sound Blaster Z` | `SB-Z` | `z_pincfg_zbase` | — |
| Z | 1 | `0x0024` | `0x11020024` | `Sound Blaster Z` | `SB-Z` | `z_pincfg_zbase` | — |
| Z | 2 | `0x0027` | `0x11020027` | `Sound Blaster Z` | `SB-Z` | `z_pincfg_z27` | — |
| Zx | 3 | `0x0025` | `0x11020025` | `Sound Blaster Zx` | `SB-Zx` | `z_pincfg_zbase` | `Z_CAP_FRONT_PANEL` |
| Z SE | 4 | `0x0028` | `0x11020028` | `Sound Blaster Z SE` | `SB-ZSE` | `z_pincfg_zbase` | — |

`0027` inherits the global `PinConfig` block because the 0075/2014 INF has
no `PinConfig\11020027`; this is exactly why it cannot share row 0's
`pincfg`. [E] per 04b §1.1/§3.1.

### 2.2 Caps

`Z_PROFILE_Z_CAPS` (`z.h:95-97`) is:

```text
Z_CORE_Z_CAPS = Z_CAP_INPUTS | Z_CAP_SURROUND | Z_CAP_SBX |
                Z_CAP_EQ | Z_CAP_CV | Z_CAP_SPK_SETUP
Z_PROFILE_Z_CAPS = Z_CORE_Z_CAPS | Z_CAP_MAIN_OPTICAL |
                   Z_CAP_ALT_DACMAP | Z_CAP_HPAMP_SHDN |
                   Z_CAP_FP_DETECT | Z_CAP_192KSR
```

| Bit | Present on Z/Zx/Z SE | Meaning | Evidence |
|---|---|---|---|
| `Z_CAP_INPUTS` | yes | mic / What U Hear | family core cap |
| `Z_CAP_SURROUND` | yes | 5.1 outputs | family core cap |
| `Z_CAP_SBX`, `Z_CAP_EQ`, `Z_CAP_CV`, `Z_CAP_SPK_SETUP` | yes | effects / EQ / CrystalVoice / speaker setup | family core caps |
| `Z_CAP_MAIN_OPTICAL` | yes | codec-1 optical `0x0c/0x0d/0x0e` | 04c §6 |
| `Z_CAP_ALT_DACMAP` | yes | `0xff010200` route | 04c §6 |
| `Z_CAP_HPAMP_SHDN` | yes | GPIO 4 headphone-amp shutdown | 04c §6 |
| `Z_CAP_FP_DETECT` | yes | GPIO 2 front-panel detect | 04c §6 |
| `Z_CAP_192KSR` | yes | external-DAC 192 kHz select | 04c §6 |
| `Z_CAP_FRONT_PANEL` | **Zx only** | ACM/front-panel bundle | 04c §6 |
| `Z_CAP_DBPRO`, `Z_CAP_600OHM`, `Z_CAP_I2S_DAC`, `Z_CAP_SURROUND_RELAY`, `Z_CAP_DIRECT` | **no** | ZxR-only / unproven | 04c §6 |

Do not add `Z_CAP_DIRECT` or set `.direct_capable = true` for Z/Zx/Z SE;
Direct is not proven on these cards (04c §6, unknown 4). Do not set DBpro,
600 Ω, I2S or the surround relay without a card capture.

### 2.3 Profile: PCM and FX must stay at the family default

`.pcm = NULL` selects `z_pcm_default` (`z_pcm.c:15-30`):

| Field | Value | Consequence at S1 |
|---|---|---|
| `.direct_pcm` | `0xff` | no Direct PCM |
| `.optical_in_pcm` | `3` | not registered until optical exists |
| `.optical_out_pcm` | `4` | not registered until optical exists |
| `.passthrough_pcm` | `0xff` | no passthrough |
| `.wuh_pcm` | `2` | not registered by `z_pcm_init_base()` |
| `.pcm0_channels` | `2` | stereo PCM 0 |
| `.rate_max` | `192000` | playback max [D], not hardware-verified for Z |
| `.rate_max_6ch` | `96000` | unused while PCM 0 is stereo |
| `.rates` | 44.1 / 48 / 88.2 / 96 kHz | 192 kHz is outside this mask [D] |
| `.pcm0_capture` | `false` | **PCM 0 is playback-only** |
| `.main_optical` | `true` | codec-1 optical, not DBpro |
| `.wuh_6ch` | `false` | 2-channel WUH only |
| `.tag` | `"Z"` | dmesg prefix |

`z_pcm_init_base()` calls `snd_pcm_new(..., playback=1,
capture = p->pcm0_capture ? 1 : 0)` and adds the playback ops; with the
default profile it creates **one playback stream and zero capture streams**
(`z_pcm.c:1049-1059`). That is the intended S1 shape for Z/Zx/Z SE:
`pcm0p` only, no `pcm0c`, no PCM 1/2/3/4/5/6. [E]

`.fx = NULL` means no InFX/OutFX controls and no effect requests
(`z.h:172-192`). Do not point a Z/Zx/Z SE row at `zxr_fx_profile`; the ZxR
OutFX/InFX tables are card data.

### 2.4 Limits

`.capture_max = 0` and `.mic_boost_max = 0` are **not** family defaults in
code: `z_core.c:773/834` uses the values directly as the ALSA integer
maximum. At S1 only `z_master_controls_add()` is called, so no zero-range
capture control is exposed. A future full mixer must set measured nonzero
values before adding Capture/Mic Boost; until then the values stay 0 and
the controls stay absent. [?]

---

## 3. Descriptor patch

### 3.1 Ordering and precondition

Apply **after**:

1. **02r-final-combined**, because it changes the ZxR row macro and the
   card sequence wiring. The 02r artifact in this tree does not touch
   `z_cards.c`, but a combined merge may rewrite the array; apply only to
   the resulting ZxR-only shape.
2. **04p patch A**, if it is in the same series. 04p touches only
   `cards/z/z/z_route.c`; it cannot conflict with `z_cards.c`, but it must
   be present before any hardware run because pin 1/GPIO writes are gated
   by `z_out_gpio`.

Preconditions in the post-02r tree:

```sh
grep -q 'define Z_PROFILE_ROW' cards/z/z_cards.c
grep -q 'Z_CARD_ROW_ZXR' cards/z/z_cards.c
! grep -qE '^[[:space:]]*Z_PROFILE_ROW\(' cards/z/z_cards.c
```

If the last check finds rows, **stop**: the descriptors are already
complete for that tree and applying this diff would duplicate them. The
guard in §3.3 implements exactly that test.

### 3.2 The diff

Destination blob is `6f24328` — byte-identical to the current HEAD
`cards/z/z_cards.c`. Source is the same file with the five `Z_PROFILE_ROW`
entries removed but the macro and `Z_CARD_ROW_ZXR` kept. The patch adds the
five rows (three card models) and no ops stubs; see §3.4 for why.

```diff
diff --git a/cards/z/z_cards.c b/cards/z/z_cards.c
index f3ef56e..6f24328 100644
--- a/cards/z/z_cards.c
+++ b/cards/z/z_cards.c
@@ -32,6 +32,18 @@
 
 
 const struct z_card_desc z_cards[] = {
+	/* Sound Blaster Z: three PCI/codec subsystem pairs, one board. */
+	Z_PROFILE_ROW(Z_CARD_Z,   0x0023, 0x11020023, "Sound Blaster Z",
+		      "SB-Z", z_pincfg_zbase, 0),
+	Z_PROFILE_ROW(Z_CARD_Z,   0x0024, 0x11020024, "Sound Blaster Z",
+		      "SB-Z", z_pincfg_zbase, 0),
+	/* 0027 has no PinConfig block; use the inherited global block. */
+	Z_PROFILE_ROW(Z_CARD_Z,   0x0027, 0x11020027, "Sound Blaster Z",
+		      "SB-Z", z_pincfg_z27, 0),
+	Z_PROFILE_ROW(Z_CARD_ZX,  0x0025, 0x11020025, "Sound Blaster Zx",
+		      "SB-Zx", z_pincfg_zbase, Z_CAP_FRONT_PANEL),
+	Z_PROFILE_ROW(Z_CARD_ZSE, 0x0028, 0x11020028, "Sound Blaster Z SE",
+		      "SB-ZSE", z_pincfg_zbase, 0),
 	/* Card-owned row: data and pointer targets live in cards/z/zxr/. */
 	Z_CARD_ROW_ZXR,
 };
```

This diff does **not** add:

- a `.seq_ops` table for Z/Zx/Z SE — `.seq_ops` must remain ZxR-only;
- `.fx`, `.pcm` or `.seq_hw` — `NULL` is the intended S1 default;
- board ops for Z/Zx — those belong on `creative_board_z`/`_zx`, not in
  the descriptor row, and are still missing (§6);
- any change to `Z_CARD_ROW_ZXR` or the five helper functions.

### 3.3 Preflight guard

Run in the post-02r tree before `git apply`:

```sh
#!/bin/sh
# Refuse to apply 03m when the Z/Zx/Z SE descriptor rows are already present.
set -e
f=cards/z/z_cards.c
[ -f "$f" ]
n=$(grep -cE '^[[:space:]]*Z_PROFILE_ROW\(' "$f" || true)
if [ "$n" -ne 0 ]; then
	echo "SKIP: $f already has $n Z_PROFILE_ROW call(s); 03m is already applied" >&2
	exit 2
fi
grep -q 'Z_CARD_ROW_ZXR' "$f" || { echo "FAIL: no Z_CARD_ROW_ZXR anchor" >&2; exit 1; }
grep -q 'define Z_PROFILE_ROW' "$f" || { echo "FAIL: no Z_PROFILE_ROW macro" >&2; exit 1; }
echo "OK: ZxR-only table, safe to apply 03m"
```

Observed: exit **0** on the ZxR-only shape, exit **2** with five rows
present. [E]

### 3.4 Why no per-card ops stubs

A stub `z_seq_ops` for Z/Zx/Z SE would be worse than `NULL`:
`z_seq.c`/`zxr_seq.c` dispatch only when `d->seq_ops` is non-NULL, and the
02r gate explicitly checks that only the ZxR row sets `.seq_ops`. A stub
would either return errors on paths the family expects to skip, or hide a
missing hook behind a success. Keep `.seq_ops = NULL` until each card has a
real, measured sequence implementation. Likewise, a stub `.pcm` profile
would replace the working playback-only default with a second copy of the
same values; keep `.pcm = NULL`. The Z SE already has `zse_ops`; Z/Zx board
ops are a separate board-layer task.

---

## 4. Static self-check matrix

Post-02r state (the state to which the patch applies); `[E]` from source,
`[?]` not hardware-verified.

| Card | Rows | `.seq_ops` present? | `.fx` | `.pcm` | `.seq_hw` | Board ops | PCM created |
|---|---|---|---|---|---|---|---|
| Z (0023/24/27) | 0/1/2 | **NO** (`NULL`) | `NULL` | `NULL` → default | `NULL` | `creative_board_z.ops = NULL` | `z_pcm_init_base()`: PCM0 playback only, no capture |
| Zx (0025) | 3 | **NO** (`NULL`) | `NULL` | `NULL` → default | `NULL` | `creative_board_zx.ops = NULL` | same |
| Z SE (0028) | 4 | **NO** (`NULL`) | `NULL` | `NULL` → default | `NULL` | `zse_ops` (real helpers after 02r) | same |
| ZxR (0033) | 5 | **YES** (`&zxr_seq_ops` via `Z_CARD_ROW_ZXR`) | `&zxr_fx_profile` | `&zxr_pcm_profile` | `&zxr_seq_hw` | `zxr_ops` (`.pcm_init` only) | PCM0 duplex + 1p + 2c/3c/4p/5p/6c |

Additional per-row checks:

| # | Check | Expected | Evidence |
|---:|---|---|---|
| 1 | Z rows use `Z_CARD_Z`, Zx uses `Z_CARD_ZX`, Z SE uses `Z_CARD_ZSE` | 3 / 1 / 1 rows | `z_cards.c:36-46` |
| 2 | 0027 uses `z_pincfg_z27`; all others `z_pincfg_zbase` | yes | `z_cards.c:41-42` |
| 3 | Only the Zx row adds `Z_CAP_FRONT_PANEL` | yes | `z_cards.c:43-44` |
| 4 | No Z/Zx/Z SE row has DBpro/600 Ω/I2S/relay/Direct caps | yes | `Z_PROFILE_Z_CAPS` |
| 5 | `.seq_ops` count in `z_cards.c` is **zero**; only `Z_CARD_ROW_ZXR` supplies one | yes, post-02r | `zxr/zxr.h:30` |
| 6 | `.pcm` is `NULL` for Z/Zx/Z SE, so `z_pcm_profile()` returns `z_pcm_default` | yes | `z_pcm.c:32-36` |
| 7 | `z_pcm_default.pcm0_capture == false` | yes | `z_pcm.c:26` |
| 8 | `z_pcm_init_base()` creates one playback and zero capture substreams with the default profile | yes | `z_pcm.c:1049-1059` |
| 9 | ZxR descriptor/board indexes stay 5 / 5 | yes | `zxr/zxr_core.c:840` |
| 10 | Z SE descriptor/board index stays 4 / 4 | yes | `zse/zse.c:51` |
| 11 | Zx descriptor/board index stays 3 / 3 | yes | `z_cards.c:92` |
| 12 | `z_card_count` becomes/remains 6 | yes | `z_cards.c:50` |

**PCM profile match at S1:** the default profile is playback-only
(`pcm0_capture = false`), 2-channel, 44.1–96 kHz in the rate mask with
`rate_max = 192000`; `z_pcm_init_base()` exposes `pcm0p` only. Therefore
Z/Zx/Z SE match the S1 playback-only contract. `pcm0c` is **not** expected;
do not flip `pcm0_capture` to satisfy an old duplex test. [E]/[D]

**What is *not* proven by this matrix:** that the cards bind. `z_pci_match()`
accepts only ZxR and Z SE (the latter with `z_family=1`); Z/Zx still have no
board ops and no root selection (`creative_core.c:320-328, 3984-3993`).
The matrix proves descriptor shape only. [E]

---

## 5. Verification commands

Source-only; no module load, no hardware, no QEMU.

```sh
cd /home/darknik/work/zxr-final
git worktree add --detach /tmp/03m-apply 158a160
cd /tmp/03m-apply

# 1. Mandatory ordering inputs.
git apply /tmp/opencode/final/02r.patch
git apply /tmp/04p-A-rebased.patch        # optional for this file; required before a GPIO run

# 2. Extract the diff above from this document.
python3 - <<'EOF'
import pathlib, re
s = pathlib.Path("docs/dev/reverse/03m-z-family-descriptors.md").read_text()
m = re.search(r"^```diff\n(diff --git .*?)^```$", s, re.S | re.M)
assert m, "patch block not found"
pathlib.Path("/tmp/03m-rows.patch").write_text(m.group(1))
EOF

# 3. Guard: exit 2 means the rows are already present; do not apply.
/tmp/03m/preflight.sh

# 4. Apply-check, apply, build.
git apply --check --whitespace=error /tmp/03m-rows.patch
git apply /tmp/03m-rows.patch
make -j4
git diff --check
git apply -R --check /tmp/03m-rows.patch

# 5. Source gates.
tests/z-family-names.sh ; echo "audit=$?"
tests/zxr-acceptance.sh --read-only
```

Expected results, as observed here:

| Command | Expected |
|---|---|
| `git apply --check --whitespace=error` on the ZxR-only shape | rc 0 |
| `git apply` | rc 0; `cards/z/z_cards.c` matches the canonical array |
| `make -j4` | rc 0; no `error:`/`warning:`; `.ko` links |
| `git diff --check` | rc 0 |
| `git apply -R --check` | rc 0 |
| `tests/z-family-names.sh` | no new offending lines in `z_cards.c` (it contains no `zxr_`/`ZXR_` tokens) |
| `tests/zxr-acceptance.sh --read-only` | no regression; this patch touches no ZxR file |

**ZxR gate that must not regress:** the live ZxR must still enumerate
**74** simple controls:

```sh
amixer -c ZxR scontrols | wc -l        # 74
tests/zxr-acceptance.sh --with-hardware --release-pipewire
```

The 74-control count is the measured ZxR inventory (03l §4). The reported
full-acceptance baseline is 293 PASS (`6fb1b2b` message) / 295 PASS in the
later regression; treat the documented current baseline as the gate, not a
number invented here. This patch changes only the five Z rows and no ZxR
row, so a ZxR control-count change is a hard stop. [E]/[D]

---

## 6. Hardware-dependent unknowns — not support

The following are **not** claimed by this document:

1. **Z/Zx root selection.** `z_pci_match()` still accepts only ZxR and Z SE
   (`z_family=1`). Z 0023/0024/0027 and Zx 0025 are refused before any
   descriptor is used. Descriptor rows alone do not make them first-class.
2. **Z board descriptor selection is wrong for 0024/0027.**
   `creative_board_z.z = &z_cards[0]`, and `z_family_select()` is never
   called. If 0024 or 0027 bound through `creative_board_z`, `z_card()`
   would return row 0 and use `z_pincfg_zbase` for 0027. A real Z board must
   select the descriptor by codec (or probe must replace `board->z`) before
   0024/0027 can be called supported.
3. **No Z/Zx board ops.** `creative_board_z.ops` and
   `creative_board_zx.ops` are `NULL`; only `zse_ops` exists (stubs at HEAD,
   real helpers after 02r). The Zx ACM/front-panel quirks are not
   implemented.
4. **0027 pin map.** It inherits the global `PinConfig` block; equality with
   the codec defaults needs `GET_CONFIG_DEFAULT` on 0x0b–0x13 (04b unknown 1).
5. **Optical out NID.** `z_optical_z` uses `0x0c` with `0x0d` as alternate;
   which is the physical output is unknown (04b unknown 2).
6. **Pin 1 / 192KSR.** `out_pins = {7,4,1}` is provisional; pin 1 is
   `ExternalDAC_192KSR_Sel` and must never be driven from output switching.
   04p's `z_out_gpio=0` default enforces read-only; polarity is still
   unknown (04c unknown 5).
7. **GPIO transport.** Path-0 NID-1 GPIO vs CA0113 BAR2 `0x320` for pins
   0/1/5 is unverified; a wrong transport can leave S1 silent (04c
   unknown 3; 04p).
8. **`direct_capable` / Direct DAC2PORT.** Unproven for all Z-family cards;
   the rows intentionally leave `Z_CAP_DIRECT` and `direct_capable` clear.
9. **`dac2port_spk = 0x18`.** In-tree value, not in the INF; `0x18` is an
   unknown pin (04c unknown 14).
10. **Capture limits.** `capture_max = 0` and `mic_boost_max = 0` are
    placeholders; no capture control is exposed at S1. A full mixer must
    not add zero-range controls.
11. **Z SE S1+.** The 02r helpers implement the bring-up path, but no Z SE
    card was probed; `z_probe_ready` bit 4 and `pcm0p` are unverified here.
    Do not promote Z SE from this descriptor patch.
12. **PCM rates / 6-channel.** `rate_max = 192000` is the family profile
    value; Z/Zx/Z SE 5.1 above 48 kHz and the 192 kHz path are unmeasured
    (04c unknown 15).
13. **Line-out clamp.** `line_out_clamp = true` records the INF's −1 dB
    clamp; the raw `0xFFFFFF9C` value is not decoded or applied.
14. **General.** No Z, Zx or Z SE hardware was available. Every statement
    above is source-level only; a SKIP is not a PASS.

---

## 7. Sources

- `cards/z/z_cards.c` (rows, boards, lookups), `cards/z/z.h`
  (`struct z_card_desc`, `Z_PROFILE_Z_CAPS`, `struct z_pcm_profile`),
  `cards/z/z/z.c` (`z_pincfg_zbase`, `z_pincfg_z27`, `z_gpio_z`,
  `Z_CALIB_DELAY_Z`, `z_optical_z`), `cards/z/z_pcm.c`
  (`z_pcm_default`, `z_pcm_init_base`), `cards/z/zse/zse.c`,
  `cards/z/zxr/zxr.h`/`zxr_data.c`/`zxr_core.c`,
  `creative_core.c` (`z_pci_match`, board selection).
- `docs/dev/reverse/04b-z-pinmaps.md` (INF pin/GPIO extraction),
  `04c-z-data-tables.md` §3–§7 (row shape, caps, unknowns),
  `03k-r3-over-r5.md` (R3-remainder ownership),
  `FINAL-GATE.md` §1.2 (combined 03k+02q merge surface),
  `02q-c6c-c8b-over-r3r5.md` (C6c/C8b; older `z_cards.c` hunk shape),
  `02r-final-combined.md` §2-§3 (final row/seq_ops placement).
- 02r working patch: `/tmp/opencode/final/02r.patch`, 14 files, no
  `z_cards.c`; 04p patch A: `/tmp/04p-A-rebased.patch`, one file,
  `z/z_route.c`.
- Observed builds: `158a160` + 02r + rows (rc 0, `.ko` 9,299,400 B,
  srcversion `2225EF9B95AD76B3D3075A1`) and `158a160` + rows without 02r
  (rc 0). Both in detached `/tmp` worktrees; no module was installed or
  loaded.
