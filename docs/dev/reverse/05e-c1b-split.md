# 05e — C1a verification and exact C1b field split

Status: read-only review/plan, 2026-12-06. No driver source changed, no
QEMU/VM. Build check: `make -j4` passed at `7a971de`; hardware acceptance
was not run by this workstream.

Basis: branch `sb-refactor` at `7a971de` (`z: move zxr_state to z_state
with a temporary alias (C1a)`). `z.h` is 246 lines, `zxr.h` 33 lines,
`creative.h` 953 lines.

## 0. Method

- `05d-c0-c1.md` was read first; §3.1 is the C1a contract.
- Current state/type files: `cards/z/z.h`, `cards/z/zxr/zxr.h`,
  `cards/common/creative.h`, `cards/z/z_cards.c`.
- Every `chip->zxr.<field>` use was inventoried with:

  ```sh
  grep -Rno "chip->zxr\.[A-Za-z0-9_]*" --include='*.c' --include='*.h' .
  ```

  Result: **527 accesses** across 56 fields (41 family, 15 card). Duplicate line numbers below
  mean two accesses on that line.
- `make -j4` succeeded; `creative_core.o`, `cards/common/pcm.o` and
  `snd-hda-codec-creative.ko` are newer than `z.h`/`creative.h`.

## 1. C1a verification

| Check | Result | Evidence |
| --- | --- | --- |
| `struct zxr_state` type references gone | **pass** | `grep -rn "struct zxr_state" --include='*.c' --include='*.h' .` returns nothing |
| state moved to `z.h` | **pass** | `struct z_state` at `z.h:119-194` |
| chip field is the anonymous union | **pass** | `creative.h:571-574` |
| union alias same type | **pass** | both members are `struct z_state`; `new`/`zxr` are one storage object, layout/size unchanged |
| no call site changes needed for C1a | **pass** | all 527 `chip->zxr.*` accesses still compile |
| `z.h` self-contained for `struct z_state` | **partial** | state includes/forwards are complete (`z.h:9-18`), but `z_card()`/`z_is_card()` prototypes at `z.h:237-238` use `struct creative_chip`, whose forward declaration is at `z.h:241`; it works only because `creative_board.h` declares it first |
| `z_card()`/`z_is_card()` helpers | **present** | prototypes `z.h:237-238`; implementations `z_cards.c:159-169` |

### 1.1 The alias

`cards/common/creative.h:571-574`:

```c
union {
        struct z_state z;
        struct z_state zxr;     /* temporary alias during the split */
};
```

Because both members are the same type, `chip->z` and `chip->zxr` name the
same object with the same layout. There is no ABI or persistence change;
this is only a source compatibility bridge. It cannot survive the C1b type
change: the moment `struct zxr_state` becomes a *different* type, the union
must be replaced by two separate fields.

### 1.2 Self-containment notes

`z.h` is self-contained for the state and descriptor declarations, but
not for the helper prototypes: `z_card()`/`z_is_card()` at `z.h:237-238`
use `struct creative_chip`, whose forward declaration is at `z.h:241`.
This works only because `creative_board.h` declares `struct creative_chip`
(`creative_board.h:59`) and `creative.h` includes it before `zxr.h`/`z.h`.
Move `struct creative_board;` and `struct creative_chip;` above the
prototypes as part of C1b step 0, or include `creative_board.h` from
`z.h`. The `make -j4` build therefore does not prove standalone
self-containment.

## 2. Field classification

Source lines are `cards/z/zxr/zxr.h` before C1a; after C1a the same fields
are `cards/z/z.h:119-194`. Counts are current accesses.

### 2.1 Family fields — stay `chip->z`

| Field | z.h line | Uses | Destination |
| --- | --- | --- | --- |
| `mutex` | 120 | 123 | `struct z_state` |
| `start_lock` | 121 | 13 | `struct z_state` |
| `retained` | 122 | 4 | `struct z_state` |
| `in_reset` | 123 | 3 | `struct z_state` |
| `codec_valid` | 124 | 3 | `struct z_state` |
| `streams_touched` | 125 | 3 | `struct z_state` |
| `irq_registered` | 126 | 4 | `struct z_state` |
| `output` | 131 | 33 | `struct z_state` |
| `output_valid` | 132 | 11 | `struct z_state` |
| `processed_route_ready` | 133 | 4 | `struct z_state` |
| `src_clock` | 134 | 4 | `struct z_state` |
| `playback_nid` | 135 | 9 | `struct z_state` |
| `dsp_playback_ref` | 138 | 9 | `struct z_state` |
| `dsp_ref_floor` | 139 | 3 | `struct z_state` |
| `dsp_ref_bindings` | 140 | 2 | `struct z_state` |
| `volume` | 141 | 12 | `struct z_state` |
| `muted` | 145 | 6 | `struct z_state` |
| `speaker_cfg` | 146 | 16 | `struct z_state` |
| `reneg_runtime` | 155 | 5 | `struct z_state` (Direct renegotiation is output state for now) |
| `jack_present` | 160 | 5 | `struct z_state` |
| `jack_valid` | 161 | 7 | `struct z_state` |
| `jack_sampled` | 162 | 5 | `struct z_state` |
| `capture_volume` | 163 | 16 | `struct z_state` |
| `mic_boost` | 164 | 10 | `struct z_state` |
| `capture_enabled` | 165 | 11 | `struct z_state` |
| `mic_needs_setup` | 168 | 15 | `struct z_state` |
| `infx_requested` | 170 | 5 | `struct z_state` |
| `infx_applied` | 170 | 6 | `struct z_state` |
| `infx_valid` | 171 | 6 | `struct z_state` |
| `capture_primed` | 172 | 4 | `struct z_state` |
| `capture_diag_done` | 173 | 4 | `struct z_state` |
| `wuh_pcm` | 174 | 4 | `struct z_state` |
| `wuh_format` | 175 | 3 | `struct z_state` |
| `wuh_pin_touched` | 176 | 3 | `struct z_state` |
| `outfx` | 177 | 17 | `struct z_state` |
| `monitor` | 182 | 7 | `struct z_state` |
| `monitor_level` | 183 | 8 | `struct z_state` |
| `monitor_active` | 184 | 7 | `struct z_state` |
| `monitor_ctl` | 185 | 3 | `struct z_state` |
| `capture_dirty` | 193 | 10 | `struct z_state` |
| `boost_dirty` | 193 | 8 | `struct z_state` |

Family total: **431** accesses.

### 2.2 ZxR-only fields — stay `chip->zxr`, move to new `struct zxr_state`

| Field | z.h line | Uses | Why card-only |
| --- | --- | --- | --- |
| `optical_ready` | 127 | 6 | DBpro optical path |
| `optical_touched` | 128 | 4 | DBpro optical path |
| `optical_retry_blocked` | 129 | 5 | DBpro retry policy |
| `optical_nonaudio` | 130 | 5 | DBpro passthrough |
| `direct_cleanup` | 136 | 5 | Direct is ZxR-only |
| `direct_hp` | 137 | 18 | Direct follows ACM/RCA |
| `hp_high_gain` | 147 | 7 | 600 Ω relay |
| `hp_gain_valid` | 148 | 13 | 600 Ω relay |
| `hp_load_requested` | 151 | 6 | 600 Ω request |
| `hp_gain_ctl` | 152 | 3 | 600 Ω kcontrol |
| `line_in_enabled` | 166 | 5 | DBpro RCA line-in |
| `line_in_prepared` | 167 | 6 | DBpro RCA line-in |
| `dbpro_wakes` | 190 | 3 | DBpro counters |
| `dbpro_gone` | 191 | 7 | DBpro counters |
| `dbpro_hotplug` | 192 | 3 | DBpro counters |

Card total: **96** accesses. Grand total 431 + 96 = **527**.

`optical_*` is card-only *for this split*. Z/Zx/Z SE main-codec optical will
need a family optical state later; do not treat these fields as the final
generic optical API.

## 3. Exact access lists

Format: `file: lines`. Duplicate numbers are two accesses on that line.
All files are relative to `/home/darknik/work/zxr-final`.

### 3.1 Family fields — every use changes to `chip->z.<field>`

- **mutex (123)** — `cards/z/zxr/zxr_core.c`: 301, 304, 333, 347, 373, 376, 389, 407, 423, 541, 552, 583, 611, 672, 695, 774, 777, 781, 788, 794, 798, 804, 904, 974, 1000, 1031, 1104, 1106, 1125, 1138, 1226, 1245, 1247, 1263, 1303, 1336, 1361, 1386, 1388, 1399, 1423, 1460, 1462, 1476, 1499, 1549, 1554, 1569, 1636, 1664, 1667, 1681, 1703, 1723, 1727, 1777, 1779, 1789, 1792, 1806, 1808, 1832, 1834, 1849, 1862, 1984, 2123, 2138, 2215; `cards/z/zxr/zxr_infx.c`: 209, 317, 319, 346, 379; `cards/z/zxr/zxr_outfx.c`: 503, 662, 704, 732, 762, 797, 886, 1015; `cards/z/zxr/zxr_pcm.c`: 278, 287, 291, 293, 295, 301, 312, 318, 325, 327, 332, 338, 364, 478, 594, 649, 661, 687, 713, 831, 1087, 1124; `cards/z/zxr/zxr_seq.c`: 320, 680, 705, 727, 729, 748, 772, 791, 1066, 1076, 1079, 1087, 1101, 1103, 1149, 1420; `creative_core.c`: 4008, 4524, 4526.
- **start_lock (13)** — `zxr_core.c`: 532, 534, 542, 544, 562, 565; `zxr_pcm.c`: 140, 142, 411, 413, 846, 856; `creative_core.c`: 4009.
- **retained (4)** — `zxr_pcm.c`: 427, 479, 480, 607.
- **in_reset (3)** — `zxr_core.c`: 1933, 1957; `zxr_pcm.c`: 405.
- **codec_valid (3)** — `zxr_core.c`: 228, 2015, 2159.
- **streams_touched (3)** — `zxr_core.c`: 2016, 2061, 2190.
- **irq_registered (4)** — `zxr_core.c`: 2154; `zxr_pcm.c`: 315, 322; `creative_core.c`: 4127.
- **output (33)** — `zxr_core.c`: 449, 450, 606, 917, 918, 1071, 1072, 1105, 1126, 1219, 1267, 1419, 2069, 2072, 2118, 2119; `zxr_outfx.c`: 269, 705, 716, 816, 840, 909, 953, 964, 966; `zxr_pcm.c`: 615, 731, 738, 745, 825; `zxr_seq.c`: 683, 1222, 1342.
- **output_valid (11)** — `zxr_core.c`: 543, 919, 1130, 1171, 1267, 1581, 2117; `zxr_outfx.c`: 705, 890; `zxr_pcm.c`: 733, 850.
- **processed_route_ready (4)** — `zxr_core.c`: 1061, 1078, 2033; `zxr_seq.c`: 1631.
- **src_clock (4)** — `zxr_core.c`: 2034; `zxr_seq.c`: 1519, 1526, 1668.
- **playback_nid (9)** — `zxr_core.c`: 586, 587, 590, 613, 613, 641, 681, 920, 2030.
- **dsp_playback_ref (9)** — `zxr_core.c`: 2032, 2194; `zxr_seq.c`: 1421, 1435, 1439, 1441, 1444, 1466, 1469.
- **dsp_ref_floor (3)** — `zxr_seq.c`: 1438, 1440, 1457.
- **dsp_ref_bindings (2)** — `zxr_seq.c`: 1436, 1458.
- **volume (12)** — `zxr_core.c`: 302, 303, 337, 341, 343, 396, 402, 1609, 1986, 1987; `zxr_seq.c`: 1244, 1348.
- **muted (6)** — `zxr_core.c`: 250, 375, 393, 395, 401, 1991.
- **speaker_cfg (16)** — `zxr_outfx.c`: 260, 333, 399, 707, 708, 710, 712, 714, 715, 719, 766, 902, 904, 905, 916; `zxr_seq.c`: 1324.
- **reneg_runtime (5)** — `zxr_core.c`: 1163; `zxr_pcm.c`: 335, 336, 744, 746.
- **jack_present (5)** — `zxr_core.c`: 515, 521, 1022, 1349, 1356.
- **jack_valid (7)** — `zxr_core.c`: 512, 522, 1023, 1347, 1356, 2020, 2140.
- **jack_sampled (5)** — `zxr_core.c`: 513, 523, 1024, 2021, 2141.
- **capture_volume (16)** — `zxr_core.c`: 1724, 1725, 1740, 1741, 1749, 1756, 1757, 1807, 1999, 2000; `zxr_seq.c`: 327, 339, 341, 360, 361, 1139.
- **mic_boost (10)** — `zxr_core.c`: 1665, 1686, 1687, 1690, 1694, 1700, 2001; `zxr_seq.c`: 323, 360, 1135.
- **capture_enabled (11)** — `zxr_core.c`: 1742, 1749, 1758, 1778, 1790, 2002; `zxr_seq.c`: 328, 340, 351, 361, 1140.
- **mic_needs_setup (15)** — `zxr_core.c`: 1407, 1666, 1685, 1726, 1739, 1745, 1791, 2017, 2099, 2121; `zxr_pcm.c`: 671; `zxr_seq.c`: 587, 1150, 1159, 1676.
- **infx_requested (5)** — `zxr_core.c`: 2010; `zxr_infx.c`: 318, 350, 374; `zxr_seq.c`: 331.
- **infx_applied (6)** — `zxr_core.c`: 2098, 2098; `zxr_infx.c`: 221, 235, 239; `zxr_seq.c`: 362.
- **infx_valid (6)** — `zxr_core.c`: 533; `zxr_infx.c`: 220, 354, 361, 377; `zxr_pcm.c`: 851.
- **capture_primed (4)** — `zxr_core.c`: 2022; `zxr_seq.c`: 326, 338, 349.
- **capture_diag_done (4)** — `zxr_core.c`: 2024; `zxr_seq.c`: 277, 354, 356.
- **wuh_pcm (4)** — `zxr_core.c`: 1948; `zxr_pcm.c`: 899, 932; `creative_core.c`: 4256.
- **wuh_format (3)** — `zxr_core.c`: 921, 2036; `zxr_pcm.c`: 114.
- **wuh_pin_touched (3)** — `zxr_core.c`: 2037; `zxr_seq.c`: 779, 792.
- **outfx (17)** — `zxr_outfx.c`: 271, 300, 316, 349, 505, 547, 659, 685, 686, 698, 759, 768, 815, 870, 1044, 1046, 1048.
- **monitor (7)** — `zxr_core.c`: 1387, 1403, 1416, 1486; `zxr_seq.c`: 707, 709, 715.
- **monitor_level (8)** — `zxr_core.c`: 1461, 1480, 1484, 1485, 1489, 2009; `zxr_seq.c`: 660, 662.
- **monitor_active (7)** — `zxr_core.c`: 2038, 2151; `zxr_seq.c`: 688, 691, 707, 716, 1675.
- **monitor_ctl (3)** — `zxr_core.c`: 1524; `zxr_seq.c`: 717, 719.
- **capture_dirty (10)** — `zxr_core.c`: 1726, 1739, 1748, 1750, 1754, 1791; `zxr_seq.c`: 326, 329, 342, 1141.
- **boost_dirty (8)** — `zxr_core.c`: 1666, 1690, 1694, 1695, 1699; `zxr_seq.c`: 322, 324, 1136.

### 3.2 Card fields — every use stays `chip->zxr.<field>`

- **optical_ready (6)** — `zxr_core.c`: 923; `zxr_pcm.c`: 130, 1089, 1125, 1160; `creative_core.c`: 4271.
- **optical_touched (4)** — `zxr_core.c`: 923; `zxr_pcm.c`: 1093, 1104, 1137.
- **optical_retry_blocked (5)** — `zxr_core.c`: 924; `zxr_pcm.c`: 1113, 1127, 1168, 1182.
- **optical_nonaudio (5)** — `cards/common/pcm.c`: 750; `zxr_core.c`: 924; `zxr_pcm.c`: 676, 795, 1091.
- **direct_cleanup (5)** — `zxr_core.c`: 584, 592, 594, 619, 2031.
- **direct_hp (18)** — `zxr_core.c`: 78, 450, 649, 1071, 1072, 1075, 1127, 1188, 1190, 1202, 1246, 1271, 1274, 1279, 1282, 1290; `zxr_seq.c`: 1222, 1342.
- **hp_high_gain (7)** — `zxr_core.c`: 440, 462, 472, 1589, 2162; `zxr_seq.c`: 1220, 1296.
- **hp_gain_valid (13)** — `zxr_core.c`: 437, 441, 461, 471, 472, 1588, 1605, 1628, 2161, 2171, 2177; `zxr_seq.c`: 1219, 1295.
- **hp_load_requested (6)** — `zxr_core.c`: 462, 464, 1553, 1573, 1577, 1587.
- **hp_gain_ctl (3)** — `zxr_core.c`: 470, 474, 1921.
- **line_in_enabled (5)** — `zxr_core.c`: 1833, 1850, 1859, 2003; `zxr_seq.c`: 1069.
- **line_in_prepared (6)** — `zxr_core.c`: 1851, 2023, 2206; `zxr_seq.c`: 1078, 1088, 1096.
- **dbpro_wakes (3)** — `zxr_core.c`: 205, 205, 926.
- **dbpro_gone (7)** — `zxr_core.c`: 166, 166, 178, 178, 195, 196, 927.
- **dbpro_hotplug (3)** — `zxr_core.c`: 140, 140, 928.

## 4. C1b mechanical patch order

Do not use one global `s/chip->zxr/chip->z/`: it would also move the 96
card accesses. Convert one family field group at a time; the union keeps
untouched accesses compiling until step 7.

### Step 0 — add the card struct and `z_has_cap()` (no ref conversion)

1. `cards/z/zxr/zxr.h`, after the constants:

   ```c
   struct zxr_state {
           bool optical_ready;
           bool optical_touched;
           bool optical_retry_blocked;
           bool optical_nonaudio;
           bool direct_cleanup;
           bool direct_hp;
           bool hp_high_gain;
           bool hp_gain_valid;
           bool hp_load_requested;
           struct snd_kcontrol *hp_gain_ctl;
           bool line_in_enabled;
           bool line_in_prepared;
           unsigned int dbpro_wakes;
           unsigned int dbpro_gone;
           unsigned int dbpro_hotplug;
   };
   ```

2. `z.h`: move `struct creative_chip;` and `struct creative_board;`
   above the `z_card()`/`z_is_card()` prototypes (`z.h:237-241`), then add
   `bool z_has_cap(const struct creative_chip *chip, u32 cap);` next to
   them. Implement in
   `z_cards.c` after `z_is_card()`:

   ```c
   bool z_has_cap(const struct creative_chip *chip, u32 cap)
   {
           const struct z_card_desc *d = z_card(chip);
           return d && (d->z_caps & cap);
   }
   ```

3. Build only; no call sites change.

### Group 1 — locks and controller state (153 uses)

Fields: `mutex`, `start_lock`, `retained`, `in_reset`, `codec_valid`,
`streams_touched`, `irq_registered`.

Convert every use in §3.1 to `chip->z.<field>`. Includes
`creative_core.c:4008,4009,4127,4524,4526` and all ZxR files.

Gate: `make -j4`; `tests/zxr-acceptance.sh --read-only`; `dmesg` clean.

### Group 2 — output, volume, jack (117 uses)

Fields: `output`, `output_valid`, `processed_route_ready`, `src_clock`,
`playback_nid`, `volume`, `muted`, `speaker_cfg`, `reneg_runtime`,
`jack_present`, `jack_valid`, `jack_sampled`.

This group touches the output state machine and the Direct/volume paths;
run **Gate B** (full hardware) here.

### Group 3 — DSP playback reference (14 uses)

Fields: `dsp_playback_ref`, `dsp_ref_floor`, `dsp_ref_bindings`. All in
`zxr_seq.c`; build + read-only gate.

### Group 4 — capture, mic, InFX (95 uses)

Fields: `capture_volume`, `mic_boost`, `capture_enabled`,
`mic_needs_setup`, `infx_requested`, `infx_applied`, `infx_valid`,
`capture_primed`, `capture_diag_done`, `capture_dirty`, `boost_dirty`.

Run **Gate B**: capture controls and mic paths are the most stateful.

### Group 5 — PCM/WUH (10 uses)

Fields: `wuh_pcm`, `wuh_format`, `wuh_pin_touched`. Includes
`creative_core.c:4256`; build + read-only gate.

### Group 6 — FX/monitor (42 uses)

Fields: `outfx`, `monitor`, `monitor_level`, `monitor_active`,
`monitor_ctl`. Run **Gate B** (effects/monitor controls).

### Step 7 — remove card fields from `z_state`, switch the union

Only after groups 1–6 have no remaining family `chip->zxr.*` access:

1. Delete the 15 card fields from `struct z_state` (`z.h:127-130,
   136-137,147-152,166-167,190-192`). `struct z_state` now contains only
   the family fields.
2. Add `struct zxr_state` to `zxr.h` as in step 0 (it can be added earlier
   and left unused).
3. Replace `creative.h:571-574` with:

   ```c
   struct z_state z;
   struct zxr_state zxr;
   ```

4. Build. Any missed family use now fails because `struct zxr_state` has
   no such field; this is the compile-time oracle.
5. Run the full acceptance gate and the `amixer`/`debugfs` checks.

### Step 8 — alias cleanup and verification

- Remove the comment “temporary alias” from `z.h:118` and
  `creative.h:573`.
- Verify:

  ```sh
  grep -rn "struct zxr_state" cards/z cards/common creative_core.c
  grep -rho "chip->zxr\.[A-Za-z0-9_]*" cards/z cards/common creative_core.c \
    | sort | uniq -c | sort -nr
  grep -rho "chip->z\.[A-Za-z0-9_]*" cards/z cards/common creative_core.c \
    | sort | uniq -c | sort -nr
  ```

  Every `chip->zxr.*` must be one of the 15 card fields; every `chip->z.*`
  must be one of the 41 family fields.

## 5. Build, ZxR acceptance and rollback

### Gate A (after each group)

```sh
make -j4
```

Plus, with the ZxR present and no streams open:

```sh
tests/zxr-acceptance.sh --read-only
amixer -c ZxR scontrols > /tmp/zxr.scontrols.after
diff -u /tmp/zxr.scontrols.before /tmp/zxr.scontrols.after
```

### Gate B (after groups 2, 4, 6, 7 and final)

```sh
sudo make -C /lib/modules/$(uname -r)/build M=$PWD modules_install
sudo modprobe -r snd-hda-codec-creative 2>/dev/null
sudo modprobe snd-hda-codec-creative
tests/zxr-acceptance.sh --with-hardware --release-pipewire
cd ../sbc && python3 -m unittest discover -s tests -q
cd ../audiomon && python3 -m unittest discover -s tests -q
```

Checks:

- `dmesg` has the usual `ZxR: main codec confirmed`, `ZxR: DSP ready
  (ctefx.bin, 0x40004 = 1)` and no new `WARNING`/`BUG`.
- `amixer -c ZxR scontrols` is byte-identical to the pre-C1b golden list.
- `/sys/kernel/debug/<pci-name>/state` still shows the same DBpro, optical,
  output and stream lines.
- No BDL/DMA leak in the debugfs state.
- Baseline from `05-z-family-plan.md` §4.7: 287 PASS / 0 FAIL, SBC 612,
  AudioMon 149 (or the current documented baseline).

### Rollback

- C1b is one commit per group plus the structural step 7. Revert the last
  group first; the union alias remains until step 7, so a group revert
  returns to the last green split.
- Revert step 7 to restore the full `struct z_state` and the union; then
  revert groups if needed.
- No persistent state or on-disk format changes; a rebuild/reload is
  enough. If a ZxR stream was open, close it; if the card is stuck, power
  cycle as for any failed reload.
- Keep the Z opt-in off during C1b; no new card should bind.

## 6. Remaining `creative_is_zxr()` / `ZXR_*` leaks

Counts at `7a971de`:

| Area | Count | Location |
| --- | --- | --- |
| `creative_is_zxr()` in `cards/common` | 32 | `corb.c:2`, `dsp.c:7`, `pcm.c:22`, `creative.h:1` |
| `creative_is_zxr()` in root | 18 | `creative_core.c` sites at 3986, 4050, 4057, 4073, 4086, 4090, 4126, 4151, 4162, 4197, 4248, 4260, 4271, 4342, 4482, 4523, 4563, 4595 |
| `ZXR_*` symbols in `cards/common` | 11 | `pcm.c:3010,3032,3033,3044,3045,3046,3047,3209,3220,3232,3323` |
| `ZXR_*` symbols in root | 6 | `creative_core.c:43,275` (PCI ID), `4264,4266,4267,4269` (DBpro IRQ bits) |
| `chip->zxr` in common | 1 | `pcm.c:750` (`optical_nonaudio`, a card field) |

What this means:

- C1b does **not** remove `creative_is_zxr()`; it is still a pointer test in
  `creative.h:600-603` and in common PCM/DSP/CORB. That is the C7 cleanup.
  It remains a ZxR-specific branch in generic code, not an AE-cap leak.
- `cards/common/pcm.c` still dereferences a card field
  (`chip->zxr.optical_nonaudio`, `pcm.c:750`). After C1b it compiles against
  `struct zxr_state`, but common still knows the ZxR state. Replace it with
  an `optical_nonaudio` accessor/op when the optical code moves (C5/C7).
- `creative_core.c:4271` also reads `chip->zxr.optical_ready`; after C1b
  this is a card field in root. Move the DBpro optical IRQ gate into the
  Z `irq_streams` op in the probe/IRQ work.
- `cards/common/pcm.c` uses `ZXR_XCAP_*`, `ZXR_DBPRO_CAD` and
  `creative_zxr_*`; these are the C5/C7 split, not C1b. They are listed
  here so C1b is not mistaken for the final cleanup.

### AE-cap leak

`creative_board.caps` is 0 for the Z boards (`z_cards.c:137,146,155`), so
`creative_has(chip, CREATIVE_CAP_*)` is false once a Z board is installed.
C0 removed the aliasing. Two residual conditions:

1. `creative_has()` is true when `chip->board == NULL`
   (`creative_board.h:165`); a path that calls it before probe assigns a
   board takes the AE branch. C1b must not move state access earlier than
   board selection.
2. Z boards still have `.ops = NULL` (`z_cards.c:131-156`), so
   `creative_has_op()` is false and `creative_hw_bringup_retry()`,
   `ae_controls_add()` and `creative_pcm_init()` fall back to AE code if a
   Z board is selected (`creative_core.c:4050-4053,4095-4110`;
   `cards/common/pcm.c:3843-3905`). This is the probe/ops work, not C1b;
   keep Z refused.

### Z data in common

- `creative.h:30` includes `cards/z/zxr/zxr.h`; `creative.h:571-574`
  embeds the union; `creative.h:578-598` declares `creative_zxr_*`.
- `creative_is_zxr()` (`creative.h:600-603`) compares against
  `creative_board_zxr`.
- Root IRQ uses `ZXR_XCAP_*` (`creative_core.c:4264-4269`).
- `z_cards.c:23-34` still contains the ZxR pin table and
  `z_cards.c:92-101` the ZxR descriptor; ZxR data is still in the family
  file. C1b does not need to move it, but it remains an ownership gap.

## 7. Unknowns

- `optical_*` is card-only in C1b; the Z/Zx/Z SE main-codec optical path
  will need a family optical state in C5. Do not expose the card fields as
  the final API.
- `reneg_runtime` is family in C1b because it belongs to the output state
  machine; if Direct becomes strictly ZxR, it can move card-only later.
- `Z_CAP_192KSR` and `Z_CAP_FRONT_PANEL` remain data `[?]` from 05d §2.4;
  C1b does not touch caps.
- `creative_board_zxr` still has no `.z`; `z_card(chip)` returns NULL on
  ZxR. C1b must not use `z_card()`/`z_has_cap()` on the ZxR path until
  `zxr_core.c:2222-2228` is linked to `z_cards[5]`.
- `creative_board_z` points only at `z_cards[0]`; 0024/0027 descriptor
  mismatch remains (05d §2.2). C1b does not select boards.
- Build was checked; full hardware acceptance was not run by this
  workstream.

## 8. Sources

- C1a commit: `7a971de`; `git show --stat 7a971de`.
- State definition: `cards/z/z.h:119-194`; union `cards/common/creative.h:571-574`.
- Helpers: `cards/z/z.h:237-238`, `cards/z/z_cards.c:159-169`.
- Access inventory: `grep -Rno "chip->zxr\.[A-Za-z0-9_]*" --include='*.c'
  --include='*.h' .` at `7a971de` (527 hits).
- Root probes/IRQ: `creative_core.c:3986-4162,4248-4271,4482-4595`.
- Common uses: `cards/common/corb.c:43,175`; `cards/common/dsp.c:2423-2902`;
  `cards/common/pcm.c:692-3843`; `cards/common/creative.h:600-603`.
- Plan context: `05d-c0-c1.md` §§2-4, `05b-zxr-split-map.md` §§1,8-12,
  `05-z-family-plan.md` §§2-5.
