# 05j — C5 PCM split plan

Status: read-only plan, 2026-12-06. No driver source changed, no QEMU/VM.
Basis: `sb-refactor` at `e9139c0` (`z: move InFX into cards/z/z_fx.c`,
C3). C2/C3 are applied; C4 (OutFX) is not.

No single apply-checkable diff is provided for C5. Unlike C3, this is not a
file rename: it needs

- a new `struct z_pcm_profile` / descriptor data for Z/Zx/Z SE,
- a split of `creative_zxr_pcm_init()` into a family base and a card add
  hook,
- a cross-file xcap hook because `struct creative_xcap` is defined in
  `cards/common/pcm.c`, not in a header.

The exact file/line moves and edit sequence are below; they can be applied
in one commit once `z_pcm` profile fields are agreed.

## 1. Exact `zxr_pcm.c` groups

Source: `cards/z/zxr/zxr_pcm.c`, 1208 lines (`ctags` at `e9139c0`).

### 1.1 Move to `cards/z/z_pcm.c` (family)

| Lines | Group |
| --- | --- |
| 9-81 | capture/direct/optical constants, `zxr_chmaps`, `zxr_ch_list`, `zxr_ch_constraint`, `zxr_pcm_hardware` |
| 83-85 | forward declarations for card optical hooks |
| 87-95 | `zxr_pcm_path` |
| 97-106 | `zxr_pcm_base` |
| 108-116 | `zxr_pcm_configured` |
| 118-126 | `zxr_card_ready` |
| 128-133 | `zxr_pcm_ready` |
| 135-143 | `zxr_pcm_format` |
| 146-159 | rate-by-channel rule |
| 161-173 | channel-by-rate rule |
| 175-304 | `zxr_pcm_open` |
| 306-341 | `zxr_pcm_close` |
| 343-357 | `zxr_stop_sd` |
| 359-387 | `creative_zxr_stop_playback` |
| 389-399 | `zxr_adc_verb` |
| 401-419 | `zxr_pcm_fence` |
| 424-472 | `zxr_retain_dma` |
| 474-488 | `creative_zxr_release_dma` |
| 490-508 | `zxr_pcm_free_bdl` |
| 510-527 | `zxr_pcm_bdl` |
| 536-564 | `creative_zxr_bdl_fill` |
| 566-573 | `zxr_bdl_entries` |
| 575-579 | `zxr_bdl_max` |
| 581-651 | `zxr_pcm_hw_params` |
| 653-689 | `zxr_pcm_hw_free` |
| 691-833 | `zxr_pcm_prepare` |
| 835-869 | `zxr_pcm_trigger` |
| 871-883 | `zxr_pcm_pointer` |
| 885-893 | `zxr_pcm_ops` |
| 895-901 | `zxr_wuh_pcm_free` |
| 903-934 | `zxr_wuh_pcm_init` |
| 1044-1078 | `creative_zxr_pcm_init` base PCM 0 creation |
| 1079-1081 | the card add calls, moved to a hook (see §3) |

The family file still ends with `#include "zxr/zxr_pcm.c"`; the card file
uses the family statics (`zxr_pcm_ops`, `zxr_chmaps`, `zxr_pcm_format`,
`zxr_pcm_configured`, etc.).

### 1.2 Stay in `cards/z/zxr/zxr_pcm.c` (card-only)

| Lines | Group |
| --- | --- |
| 936-949 | `zxr_optical_available` (DBpro codec 2) |
| 963-970 | `zxr_dbpro_input_available` |
| 972-999 | `zxr_dbpro_capture_init` |
| 1001-1042 | `zxr_optical_pcm_init` (PCM 4/5) |
| 1083-1106 | `zxr_optical_clear_locked` |
| 1108-1116 | `zxr_optical_error_locked` |
| 1118-1174 | `zxr_optical_setup` |
| 1176-1186 | `creative_zxr_optical_shutdown` |
| 1189-1202 | `zxr_xcaps[]` |
| 1205-1208 | `creative_zxr_xcap_desc` |

The card hooks called by family code must be declared before the family
use and defined here:

```c
static bool zxr_optical_available(struct creative_chip *chip);
static int zxr_optical_setup(struct creative_chip *chip);
static void zxr_optical_error_locked(struct creative_chip *chip, int err);
static void zxr_dbpro_capture_init(struct creative_chip *chip);
static void zxr_optical_pcm_init(struct creative_chip *chip, size_t buffer);
```

`creative_zxr_pcm_init` is the board op. It becomes:

```c
int creative_zxr_pcm_init(struct creative_chip *chip)
{
        int err = z_pcm_init_base(chip);

        if (err)
                return err;
        zxr_pcm_add_devices(chip);
        return 0;
}
```

Where `z_pcm_init_base()` (family) creates PCM 0 and, if the profile says
so, What U Hear; `zxr_pcm_add_devices()` (card) creates Direct PCM 1,
optical PCM 4/5 and DBpro capture 3/6. For a first Z SE probe only PCM 0 is
created; the Z card add hook returns without any extra device.

## 2. Minimal family API

Add to `cards/z/z.h`:

```c
struct creative_xcap;           /* already defined in cards/common/pcm.c */

struct z_pcm_profile {
        u8 direct_pcm;          /* 0xff = absent */
        u8 optical_in_pcm;
        u8 optical_out_pcm;
        u8 passthrough_pcm;     /* 0xff = absent */
        u8 wuh_pcm;             /* 0xff = absent */
        u16 rate_max;           /* stereo playback max */
        u16 rate_max_6ch;
        u32 rates;              /* common SNDRV_PCM_RATE_* bits */
        bool main_optical;      /* codec 1, not DBpro */
        bool wuh_6ch;           /* false until measured */
        const struct creative_xcap *(*xcap_desc)(unsigned int i);
};
```

`struct z_card_desc` gains `const struct z_pcm_profile *pcm;`; add
`extern const struct z_pcm_profile zxr_pcm_profile;` next to the ZxR FX
extern in `z.h`.

Family helper:

```c
const struct z_pcm_profile *z_pcm_profile(const struct creative_chip *chip);
```

Implementation returns `z_card(chip)->pcm` or `&z_pcm_default`. `z_pcm_default`
is the Z/Zx/Z SE profile:

```c
static const struct z_pcm_profile z_pcm_default = {
        .direct_pcm = 0xff,
        .optical_in_pcm = 3,
        .optical_out_pcm = 4,
        .passthrough_pcm = 0xff,
        .wuh_pcm = 2,
        .rate_max = 192000,
        .rate_max_6ch = 96000,
        .rates = SNDRV_PCM_RATE_44100 | SNDRV_PCM_RATE_48000 |
                 SNDRV_PCM_RATE_88200 | SNDRV_PCM_RATE_96000,
        .main_optical = true,
        .wuh_6ch = false,
};
```

ZxR profile (card `zxr_pcm.c` or a small `zxr_pcm_data.c`):

```c
static const struct z_pcm_profile zxr_pcm_profile = {
        .direct_pcm = 1,
        .optical_in_pcm = 3,
        .optical_out_pcm = 4,
        .passthrough_pcm = 5,
        .wuh_pcm = 2,
        .rate_max = 192000,
        .rate_max_6ch = 96000,
        .rates = SNDRV_PCM_RATE_44100 | SNDRV_PCM_RATE_48000 |
                 SNDRV_PCM_RATE_88200 | SNDRV_PCM_RATE_96000,
        .main_optical = false,
        .wuh_6ch = true,
        .xcap_desc = creative_zxr_xcap_desc,
};
```

Attach it to the ZxR descriptor (`z_cards.c`, ZxR row) with
`.pcm = &zxr_pcm_profile`; Z/Zx/Z SE descriptors need no `.pcm` and use
`z_pcm_default`. `z_pcm_default` must live where `z_card`/`z_pcm.c` can see
it; `cards/z/z_pcm.c` is the natural home, with a prototype in `z.h`.

### 2.1 Rate/channel/device use

Replace the hard-coded `ZXR_*` device constants in the family functions:

| Current | Profile use |
| --- | --- |
| `ZXR_DIRECT_PCM` in `zxr_pcm_path` | `p->direct_pcm`; absent → `-EINVAL` |
| `ZXR_OPTICAL_PCM`, `ZXR_PASSTHROUGH_PCM` | `p->optical_out_pcm`, `p->passthrough_pcm` |
| `CREATIVE_XCAP_WUH + 1` | `p->wuh_pcm` |
| `ZXR_RATE_MAX_6CH` in the two rules | `p->rate_max_6ch` |
| `SNDRV_PCM_RATE_192000` in `zxr_pcm_open` | add 192 only if `p->rate_max >= 192000` |
| `ZXR_OPTICAL_PIN`, `ZXR_DBPRO_CAD` | card-only, remain in `zxr_pcm.c` |

`zxr_pcm_init` creates only the devices the profile/board actually has:
PCM 0 always; Direct only if `direct_pcm != 0xff`; WUH only if
`wuh_pcm != 0xff`; optical/DBpro via the card hook.

### 2.2 xcap API and descriptors

`struct creative_xcap` is defined inside `cards/common/pcm.c` (around
line 2982), so `z.h` can only forward-declare it. The minimal API is:

```c
/* z_pcm_profile */
const struct creative_xcap *(*xcap_desc)(unsigned int i);

/* z_pcm.c */
const struct creative_xcap *z_pcm_xcap_desc(const struct creative_chip *chip,
                                            unsigned int i);
unsigned int z_pcm_xcap_idx_for_device(const struct creative_chip *chip,
                                       unsigned int device);
```

- ZxR: `xcap_desc = creative_zxr_xcap_desc`; `i` is the existing slot
  `ZXR_XCAP_OPTICAL_IN..ZXR_XCAP_LINE_IN`. `xcap_idx_for_device` maps
  PCM 3 → slot 3, PCM 6 → slot 4, PCM 2 → WUH slot 1.
- Z/Zx/Z SE: no card xcap array yet; `xcap_desc = NULL` until the main
  codec optical descriptors exist. PCM 3/4 are main-codec S/PDIF
  (`02c-z-alsa-map.md` §2.1), not DBpro.
- Keep `zxr_xcaps[]` and `creative_zxr_xcap_desc()` in
  `cards/z/zxr/zxr_pcm.c`; do not move them to `z_pcm.c`.

C5 should not yet change `cards/common/pcm.c`’s `creative_xcap_desc()`
(`creative_is_zxr` + `ZXR_XCAP_*`), because that is a separate cross-file
change. Add the hook and use it from `z_pcm.c` only; C7/C9 can switch
`creative_xcap_desc()` to `ops->xcap_desc`.

## 3. Edit sequence

1. **Header/API** — `z.h`: forward `struct creative_xcap`, add
   `struct z_pcm_profile`, `.pcm` in `z_card_desc`, `z_pcm_profile()`,
   `z_pcm_xcap_desc()`, `z_pcm_xcap_idx_for_device()`. No behavior change.
2. **Family file** — create `cards/z/z_pcm.c` from the family ranges in
   §1.1. Move the top includes and the forward declarations. At the bottom
   add `#include "zxr/zxr_pcm.c"`.
3. **Card file** — reduce `cards/z/zxr/zxr_pcm.c` to §1.2; add the card
   hooks/prototypes and `zxr_pcm_add_devices()`; keep
   `creative_zxr_pcm_init()` as the board op.
4. **Include** — `cards/common/pcm.c:3923` changes from
   `cards/z/zxr/zxr_pcm.c` to `cards/z/z_pcm.c`.
5. **Profile data** — add `zxr_pcm_profile` in the ZxR card data and
   `.pcm = &zxr_pcm_profile` in the ZxR descriptor. Z/Zx/Z SE use the
   default; no `.pcm` needed.
6. **Build** — `make -j4`; fix any static-order/prototype issue.
7. **Gate** — the full ZxR acceptance suite (see §4). Z is still refused.

Do not create Z optical/DBpro devices in this step. The Z card add hook is
an empty `return 0;` for the first probe; PCM 3/4 are added only after the
Z SE PCM map is measured.

## 4. Build and ZxR acceptance gate

After C5:

```sh
make -j4
sudo make -C /lib/modules/$(uname -r)/build M=$PWD modules_install
sudo modprobe -r snd-hda-codec-creative 2>/dev/null
sudo modprobe snd-hda-codec-creative
tests/zxr-acceptance.sh --with-hardware --release-pipewire
cd ../sbc && python3 -m unittest discover -s tests -q
cd ../audiomon && python3 -m unittest discover -s tests -q
```

Expected:

- Build clean; no new `WARNING`/`BUG`.
- `ZxR` PCM map unchanged: PCM 0 (ACM, 2/6 ch, 44.1-192), PCM 1 Direct,
  PCM 2 What U Hear (2/6 ch, 48), PCM 3 DBpro optical in, PCM 4 DBpro
  optical out, PCM 5 passthrough, PCM 6 DBpro RCA in.
- `aplay -D hw:ZxR,0` at 44.1/48/88.2/96/192; 6 ch at 48/96; Direct
  exit test; `tests/zxr-v8-dbpro-rates.sh`; `zxr-v3-wuh.sh`.
- Baseline from `9b484f9`: **288 PASS**, SBC 612, AudioMon 149.
- No BDL leak (`debugfs state`, `bdl_leaks`); no change in
  `amixer -c ZxR scontrols`.

### Rollback

C5 is one commit; `git revert` restores the single `zxr_pcm.c` include and
the old `creative_zxr_pcm_init`. No state/persistence change. Rebuild and
reload; if a stream is open, close it first. If the card is stuck, power
cycle; no QEMU.

## 5. Before the first Z SE probe

Minimum after C5:

1. **C5 profile** — add `z_pcm_default` and `zxr_pcm_profile`; attach the
   ZxR profile; leave Z/Zx/Z SE on the default (PCM 0/2/3/4, no Direct).
2. **C6/C7/C8** — sequence/base init, core volume/controls, bring-up and
   board ops. C3 is applied; C4 can land later, but the minimal bring-up
   must not call `zxr_apply_output`/outfx before the PCM path exists.
3. **Z SE board/ops** — `creative_board_zse` needs an ops table with
   `bringup`, `shutdown`, `add_controls`, `pcm_init`, `debugfs_init`,
   `irq_streams`; `.z = &z_cards[4]` is already set by the current
   `z_cards.c` board object.
4. **Root opt-in** — `z_family`/`z_cards` parameter, accept only a Z SE
   candidate after the opt-in, select the board before `snd_card_new`, and
   remove the `creative_board_ae9` fallthrough (`creative_core.c:3952-3957`).
5. **Minimal card** — PCM 0 stereo 48 kHz, Master Playback Volume/Switch;
   no Direct, no optical, no capture, no FX, no DBpro. The card add hook
   adds nothing.
6. **Manual probe** — `driver_override` + `drivers_probe`, no id_table
   entry, no udev `00-z` active. Verify codec SSID `11020028`, `ctefx.bin`
   ready, PCM 0, volume, 10 reloads.
7. **Then** add Z PCM 2/3/4 and the config profile only after the first
   probe and a PCM map test.

## 6. Remaining leak audit

At `e9139c0`:

| Area | Count | Location |
| --- | --- | --- |
| `creative_is_zxr()` in `cards/common` | 32 | `corb.c` 2, `dsp.c` 7, `pcm.c` 22, `creative.h` 1 |
| `creative_is_zxr()` in root | 18 | `creative_core.c` 3986-4595 |
| `ZXR_*` in `cards/common` | 11 | `pcm.c` 3010, 3032-3047, 3209, 3220, 3232, 3323 |
| `ZXR_*` in root | 6 | `creative_core.c` 43, 275, 4264-4269 |
| `chip->zxr` in common | 1 | `pcm.c:750` (`optical_nonaudio`) |

C5 should not increase these. It moves family PCM code only; the DBpro
card code and `creative_zxr_xcap_desc` stay in `zxr_pcm.c`. The xcap hook
is the first step toward removing the `ZXR_XCAP_*`/`creative_is_zxr`
dependence, but the actual `creative_xcap_desc()` change is C7/C9.

AE fallback risk:

- Z boards have `.caps = 0` and `.ops = NULL`; if selected before C8,
  `creative_has_op()` is false and `creative_hw_bringup_retry()`,
  `ae_controls_add()` and `creative_pcm_init()` fall back to AE code
  (`creative_core.c:4050-4053,4095-4110`;
  `cards/common/pcm.c:3843-3905`).
- `creative_has()` returns true when `chip->board == NULL`
  (`creative_board.h:165`); assign the Z board before any capability test.
- C5’s `z_pcm_default` is Z data, not AE; do not attach it to
  `creative_board_ae9`.
- C5’s `z_pcm_profile` must use `z_has_cap`/profile data, not
  `CREATIVE_CAP_*`.

## 7. Sources

- `cards/z/zxr/zxr_pcm.c:9-1208`; `ctags -x --c-kinds=f` at `e9139c0`.
- `cards/common/pcm.c:3923` include; `creative_xcap` around `:2982`.
- `cards/z/z.h` descriptor/API; `cards/z/z_cards.c` ZxR row.
- `05g-next-extraction.md` §3 C5; `05b-zxr-split-map.md` §3;
  `02c-z-alsa-map.md` §2.1 (Z PCM 0/2/3/4, no 1/6).
- Root/probe: `creative_core.c:3952-3957,4050-4053,4095-4110`;
  `cards/common/pcm.c:3843-3905`.
