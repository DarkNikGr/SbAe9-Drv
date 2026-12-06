# 04h — C5 PCM split patch

Status: **apply-checkable and build-checked** against `1399292`. This
workstream did not modify driver source in `/home/darknik/work/zxr-final`;
all source changes below were applied and built in a detached `/tmp`
worktree. No QEMU/VM and no hardware were run. This file contains the
complete C5 patch and the ZxR acceptance gate.

## 1. Result

| Item | Value |
|---|---|
| Target commit | `1399292` (`z: move verbs and volume/master into cards/z/z_core.c (C7a)`) |
| New file | `cards/z/z_pcm.c` (family PCM engine + `#include "zxr/zxr_pcm.c"`) |
| Modified files | `cards/common/pcm.c`, `cards/z/z.h`, `cards/z/z_cards.c`, `cards/z/zse/zse.c`, `cards/z/zxr/zxr_pcm.c` |
| `git apply --check` | **PASS**, exit `0` on a clean worktree at `1399292` |
| `git diff --check` | **PASS**, exit `0` |
| Build | **PASS**: `make -j4` exit `0`, module linked, no compiler warnings/errors |
| ZxR PCM map | **unchanged**: PCM 0/1/2/3/4/5/6, same names, same device numbers |
| Z/Zx/Z SE profile | **0/2/3/4**: Direct `0xff` (absent), optical in 3, optical out 4, passthrough absent, WUH 2 |
| Z SE PCM 0 | family base creates PCM 0 only; `pcm0_capture=false`, 2 ch, 44.1–192 kHz |

Patch stat:

```text
 cards/common/pcm.c    |    2 +-
 cards/z/z.h           |   30 ++++
 cards/z/z_cards.c     |    1 +
 cards/z/z_pcm.c       | 1059 +++++++++++++++++++++++++++++++++++++++++++++++++
 cards/z/zse/zse.c     |    2 +-
 cards/z/zxr/zxr_pcm.c | 1018 +++----------------------------------------------
 6 files changed, 1150 insertions(+), 962 deletions(-)
```

## 2. What C5 does

### 2.1 Family file: `cards/z/z_pcm.c`

Moved from `cards/z/zxr/zxr_pcm.c` unchanged unless noted:

- constants, `zxr_chmaps`, `zxr_ch_list`, `zxr_ch_constraint`,
  `zxr_pcm_hardware`;
- `zxr_pcm_path`, `zxr_pcm_base`, `zxr_pcm_configured`, `zxr_card_ready`,
  `zxr_pcm_ready`, `zxr_pcm_format`;
- the two rate/channel rules, `zxr_pcm_open`, `zxr_pcm_close`,
  `zxr_stop_sd`, `creative_zxr_stop_playback`, `zxr_adc_verb`,
  `zxr_pcm_fence`;
- `zxr_retain_dma`, `creative_zxr_release_dma`, `zxr_pcm_free_bdl`,
  `zxr_pcm_bdl`, `creative_zxr_bdl_fill`, `zxr_bdl_entries`,
  `zxr_bdl_max`;
- `zxr_pcm_hw_params`, `zxr_pcm_hw_free`, `zxr_pcm_prepare`,
  `zxr_pcm_trigger`, `zxr_pcm_pointer`, `zxr_pcm_ops`;
- `zxr_wuh_pcm_free`, `zxr_wuh_pcm_init`;
- `z_pcm_init_base()`, profile helpers and xcap hooks;
- ends with `#include "zxr/zxr_pcm.c"`, so the card file uses the family
  statics (`zxr_pcm_ops`, `zxr_chmaps`, `zxr_pcm_format`, ...).

The card optical hooks are still called by the family engine. They are
forward-declared at the top of `z_pcm.c` and defined in the included card
file:

```c
static bool zxr_optical_available(struct creative_chip *chip);
static int zxr_optical_setup(struct creative_chip *chip);
static void zxr_optical_error_locked(struct creative_chip *chip, int err);
```

### 2.2 Card file: `cards/z/zxr/zxr_pcm.c`

Kept card-only:

- `zxr_optical_available`, `zxr_dbpro_input_available`,
  `zxr_dbpro_capture_init`;
- `zxr_optical_pcm_init` (PCM 4/5);
- `zxr_optical_clear_locked`, `zxr_optical_error_locked`,
  `zxr_optical_setup`, `creative_zxr_optical_shutdown`;
- `zxr_xcaps[]`, `creative_zxr_xcap_desc`;
- `creative_zxr_pcm_init` as the board op, now:

```c
int creative_zxr_pcm_init(struct creative_chip *chip)
{
        int err = z_pcm_init_base(chip);

        if (err)
                return err;
        return zxr_pcm_add_devices(chip);
}
```

`zxr_pcm_add_devices()` preserves the original creation order exactly:
PCM 0 (family base), Direct 1, What U Hear 2, optical 4/5, DBpro 3/6. The
Direct `snd_pcm_new()` error is still propagated; WUH/optical/DBpro keep
their old warning-only failure semantics.

### 2.3 `struct z_pcm_profile`

Added to `cards/z/z.h`:

```c
struct z_pcm_profile {
        u8 direct_pcm;          /* 0xff = absent */
        u8 optical_in_pcm;
        u8 optical_out_pcm;
        u8 passthrough_pcm;     /* 0xff = absent */
        u8 wuh_pcm;             /* 0xff = absent */
        u8 pcm0_channels;       /* 2 or 6 */
        unsigned int rate_max;  /* stereo playback max */
        unsigned int rate_max_6ch;
        u32 rates;              /* common SNDRV_PCM_RATE_* bits */
        bool pcm0_capture;      /* PCM 0 has the capture direction */
        bool main_optical;      /* codec 1 optical, not DBpro */
        bool wuh_6ch;           /* What U Hear exposes 5.1 */
        const char *tag;        /* dmesg prefix, e.g. "ZxR" */
        const char *pcm0_name;  /* NULL = use the card shortname */
        const char *wuh_name;
        const struct creative_xcap *(*xcap_desc)(unsigned int i);
};
```

`struct z_card_desc` gains `const struct z_pcm_profile *pcm;`. Z/Zx/Z SE
descriptors leave it NULL and use `z_pcm_default`; the ZxR descriptor gets
`.pcm = &zxr_pcm_profile`.

The plan's original `u16 rate_max`/`rate_max_6ch` fields were widened to
`unsigned int`: `192000` and `96000` do not fit a `u16`. This is the only
profile-field deviation from 05j and it is required for correctness.

### 2.4 Z default profile

`z_pcm_default` (Z/Zx/Z SE):

```c
.direct_pcm       = 0xff,   /* absent */
.optical_in_pcm   = 3,
.optical_out_pcm  = 4,
.passthrough_pcm  = 0xff,   /* absent */
.wuh_pcm          = 2,
.pcm0_channels    = 2,      /* first Z SE probe: stereo only */
.rate_max         = 192000,
.rate_max_6ch     = 96000,
.rates            = 44.1/48/88.2/96 kHz,
.pcm0_capture     = false,  /* first Z SE probe has no capture */
.main_optical     = true,
.wuh_6ch          = false,
.tag              = "Z",
```

`z_pcm_init_base()` creates only PCM 0. It uses the profile name, or the
card shortname for Z/Zx/Z SE; for Z SE that is `Sound Blaster Z SE`. It
adds the capture direction and the 6-channel channel map only when the
profile says so. This is what makes the first Z SE probe PCM 0 stereo
44.1–192 kHz with no capture, while the ZxR keeps PCM 0 capture and 5.1.

The profile fields `optical_in_pcm=3`/`optical_out_pcm=4`/`wuh_pcm=2`
describe the eventual Z map, but C5 deliberately does **not** create Z PCM
2/3/4: the Z card add hook does not exist yet, and the Z SE optical map
has not been measured.

### 2.5 ZxR profile

`zxr_pcm_profile` is defined in the card file (inside the same `pcm.o`
translation unit) and referenced from the ZxR `z_cards[]` row:

```c
.direct_pcm      = 1,
.optical_in_pcm  = 3,
.optical_out_pcm = 4,
.passthrough_pcm = 5,
.wuh_pcm         = 2,
.pcm0_channels   = 6,
.rate_max        = 192000,
.rate_max_6ch    = 96000,
.rates           = 44.1/48/88.2/96 kHz,
.pcm0_capture    = true,
.main_optical    = false,
.wuh_6ch         = true,
.tag             = "ZxR",
.pcm0_name       = "ZxR ACM",
.wuh_name        = "ZxR What U Hear",
.xcap_desc       = creative_zxr_xcap_desc,
```

This reproduces the old constants and messages exactly. The family code
now uses the profile for device numbers, 192 kHz insertion, the 6-channel
rules, WUH channel/name and the dmesg tag; the ZxR values are identical to
the pre-C5 hard-coded ones.

### 2.6 xcap hooks

`struct creative_xcap` is private to `cards/common/pcm.c`, so `z.h` only
forward-declares it. C5 adds:

```c
const struct creative_xcap *z_pcm_xcap_desc(const struct creative_chip *chip,
                                            unsigned int i);
unsigned int z_pcm_xcap_idx_for_device(const struct creative_chip *chip,
                                       unsigned int device);
```

`z_pcm_xcap_desc()` returns the card profile's descriptor for a slot, or
NULL when the profile has no card xcap array. `z_pcm_xcap_idx_for_device()`
maps PCM 3/6 and WUH 2 to the existing slots. They are not yet used by
`creative_xcap_desc()`; that cross-file switch remains C7/C9, as planned.

### 2.7 Include and Z SE hook

- `cards/common/pcm.c:3923` now includes `cards/z/z_pcm.c` instead of
  `cards/z/zxr/zxr_pcm.c`.
- `zse_pcm_init()` now returns `z_pcm_init_base(chip)`. This is still
  unreachable in a probe because `zse_bringup()` remains `-EOPNOTSUPP`;
  it simply gives the first Z SE probe the correct PCM 0 entry point when
  C8 lands.

## 3. Apply-checkable patch

Extract and apply:

```sh
python3 - <<'EOF'
import pathlib, re
s = pathlib.Path("docs/dev/reverse/04h-c5-pcm-patch.md").read_text()
m = re.search(r"^diff --git .*?(?=^\x60{3}$)", s, re.S | re.M)
pathlib.Path("/tmp/04h-c5.patch").write_text(m.group(0))
EOF

git apply --check /tmp/04h-c5.patch      # verified 0 on 1399292
git apply /tmp/04h-c5.patch
make -j4
```

The patch was verified and built in a clean detached worktree:

```sh
git worktree add --detach /tmp/c5 1399292
cd /tmp/c5
git apply --check /tmp/04h-c5.patch      # exit 0
git apply /tmp/04h-c5.patch
make -j4                                 # exit 0, .ko linked
```

```diff
diff --git a/cards/common/pcm.c b/cards/common/pcm.c
index 7ef8e44..623f7db 100644
--- a/cards/common/pcm.c
+++ b/cards/common/pcm.c
@@ -3920,4 +3920,4 @@ static void creative_pcm_free(struct snd_pcm *pcm)
 
 /* the AE-7 (experimental): its pcm part, on this file's helpers */
 #include "cards/ae/ae7/ae7_pcm.c"
-#include "cards/z/zxr/zxr_pcm.c"
+#include "cards/z/z_pcm.c"
diff --git a/cards/z/z.h b/cards/z/z.h
index 6ada333..fdd4d39 100644
--- a/cards/z/z.h
+++ b/cards/z/z.h
@@ -21,8 +21,30 @@ struct creative_chip;
 struct snd_kcontrol;
 struct snd_pcm;
 struct snd_pcm_runtime;
+struct creative_xcap;
 struct zxr_outfx;
 
+/* PCM device map and limits. A card descriptor may point at its own row;
+ * a NULL descriptor uses the Z/Zx/Z SE default (PCM 0/2/3/4, no Direct). */
+struct z_pcm_profile {
+	u8 direct_pcm;		/* 0xff = absent */
+	u8 optical_in_pcm;
+	u8 optical_out_pcm;
+	u8 passthrough_pcm;	/* 0xff = absent */
+	u8 wuh_pcm;		/* 0xff = absent */
+	u8 pcm0_channels;	/* 2 or 6 */
+	unsigned int rate_max;	/* stereo playback max */
+	unsigned int rate_max_6ch;
+	u32 rates;		/* common SNDRV_PCM_RATE_* bits */
+	bool pcm0_capture;	/* PCM 0 has the capture direction */
+	bool main_optical;	/* codec 1 optical, not DBpro */
+	bool wuh_6ch;		/* What U Hear exposes 5.1 */
+	const char *tag;	/* dmesg prefix, e.g. "ZxR" */
+	const char *pcm0_name;	/* NULL = use the card shortname */
+	const char *wuh_name;
+	const struct creative_xcap *(*xcap_desc)(unsigned int i);
+};
+
 enum z_card_id {
 	Z_CARD_Z,
 	Z_CARD_ZX,
@@ -274,6 +296,7 @@ struct z_card_desc {
 	const char	*driver_id;	/* card->driver, e.g. SB-ZxR */
 	u32		z_caps;		/* Z_CAP_* only; never CREATIVE_CAP_* */
 	const struct z_fx_profile *fx;	/* card-only InFX/FX profile, NULL = none */
+	const struct z_pcm_profile *pcm;	/* NULL = Z/Zx/Z SE default */
 	const struct z_pincfg *pincfg;
 	unsigned int	pincfg_count;
 	const struct z_gpio *gpio;
@@ -301,6 +324,7 @@ struct z_card_desc {
 extern const struct z_card_desc z_cards[];
 extern const unsigned int z_card_count;
 extern const struct z_fx_profile zxr_fx_profile;
+extern const struct z_pcm_profile zxr_pcm_profile;
 
 const struct z_card_desc *z_card_by_pci(u16 subsys);
 const struct z_card_desc *z_card_by_codec(u32 ssid);
@@ -309,6 +333,12 @@ struct creative_chip;
 
 const struct z_card_desc *z_family_select(u16 pci_subsys, u32 codec_ssid);
 const struct z_card_desc *z_card(const struct creative_chip *chip);
+int z_pcm_init_base(struct creative_chip *chip);
+const struct z_pcm_profile *z_pcm_profile(const struct creative_chip *chip);
+const struct creative_xcap *z_pcm_xcap_desc(const struct creative_chip *chip,
+					    unsigned int i);
+unsigned int z_pcm_xcap_idx_for_device(const struct creative_chip *chip,
+				       unsigned int device);
 int z_load_firmware(struct creative_chip *chip);
 int z_send_type_verbs(struct creative_chip *chip,
 		      const u32 *card_verbs, size_t card_n);
diff --git a/cards/z/z_cards.c b/cards/z/z_cards.c
index f74336d..3ea1e41 100644
--- a/cards/z/z_cards.c
+++ b/cards/z/z_cards.c
@@ -67,6 +67,7 @@ const struct z_card_desc z_cards[] = {
 	  .name = "Sound Blaster ZxR", .driver_id = "SB-ZxR",
 	  .z_caps = Z_ZXR_Z_CAPS,
 	  .fx = &zxr_fx_profile,
+	  .pcm = &zxr_pcm_profile,
 	  .pincfg = zxr_pincfgs, .pincfg_count = ARRAY_SIZE(zxr_pincfgs),
 	  .gpio = NULL, .optical = &zxr_optical,
 	  .out_pins = { 2, 3, 5 }, .out_spk = { 1, 1, 0 },
diff --git a/cards/z/z_pcm.c b/cards/z/z_pcm.c
new file mode 100644
index 0000000..a8db9b1
--- /dev/null
+++ b/cards/z/z_pcm.c
@@ -0,0 +1,1059 @@
+// SPDX-License-Identifier: GPL-2.0-or-later
+// Z-family PCM engine: analog/Direct/optical playback, ACM mic, What U Hear.
+//
+// C5 moved the family engine out of cards/z/zxr/zxr_pcm.c. The card file is
+// included at the end and keeps the DBpro/optical PCM 4/5/6 devices and the
+// ZxR-specific descriptors. Device numbers, rates and channel maps come from
+// struct z_pcm_profile (z.h); the ZxR profile preserves the old constants.
+
+#include <linux/bitfield.h>
+#include <linux/interrupt.h>
+#include <linux/sizes.h>
+#include <sound/pcm_params.h>
+
+
+static const struct z_pcm_profile z_pcm_default = {
+	.direct_pcm = 0xff,
+	.optical_in_pcm = 3,
+	.optical_out_pcm = 4,
+	.passthrough_pcm = 0xff,
+	.wuh_pcm = 2,
+	.pcm0_channels = 2,
+	.rate_max = 192000,
+	.rate_max_6ch = 96000,
+	.rates = SNDRV_PCM_RATE_44100 | SNDRV_PCM_RATE_48000 |
+		 SNDRV_PCM_RATE_88200 | SNDRV_PCM_RATE_96000,
+	.pcm0_capture = false,
+	.main_optical = true,
+	.wuh_6ch = false,
+	.tag = "Z",
+};
+
+const struct z_pcm_profile *z_pcm_profile(const struct creative_chip *chip)
+{
+	const struct z_card_desc *d = z_card(chip);
+
+	return d && d->pcm ? d->pcm : &z_pcm_default;
+}
+
+const struct creative_xcap *z_pcm_xcap_desc(const struct creative_chip *chip,
+					    unsigned int i)
+{
+	const struct z_pcm_profile *p = z_pcm_profile(chip);
+
+	return p->xcap_desc ? p->xcap_desc(i) : NULL;
+}
+
+unsigned int z_pcm_xcap_idx_for_device(const struct creative_chip *chip,
+				       unsigned int device)
+{
+	const struct z_pcm_profile *p = z_pcm_profile(chip);
+
+	if (p->wuh_pcm != 0xff && device == p->wuh_pcm)
+		return CREATIVE_XCAP_WUH;
+	if (device == p->optical_in_pcm)
+		return ZXR_XCAP_OPTICAL_IN;
+	if (device == ZXR_LINE_IN_PCM)
+		return ZXR_XCAP_LINE_IN;
+	return CREATIVE_XCAP_WUH;
+}
+
+#define ZXR_CAPTURE_NID		0x07
+
+/* A CTHDA BDL entry must not cross a 4 KiB boundary (snd_hda_intel's
+ * AZX_DCAPS_4K_BDLE_BOUNDARY), so every entry is at most one page. A period
+ * is split into one entry per page segment; only the entry that ends a
+ * period carries the completion interrupt, so ALSA still sees one period
+ * per period. This makes any frame-aligned period work, not only 4 KiB
+ * multiples: the 6-channel 12/24-byte frames no longer force 12 KiB.
+ *
+ * The range is bounded by the BDL page-split budget: a period is at most
+ * one page (4 KiB), the ring is up to 32 periods (128 KiB), and the BDL
+ * allows 64 entries (two per period when a boundary falls mid-page). The
+ * 256-byte floor is 64 frames of S16 stereo (512 bytes for S32, 768/1536
+ * bytes for 6 channels), which covers the 64/128/256-frame ASIO-sized
+ * buffers. Periods step by 128 bytes because a BDL entry address must be
+ * 128-byte aligned; with the frame size this also keeps every split entry
+ * aligned for the DSP slots.
+ */
+#define ZXR_BDL_ENTRY_BYTES	SZ_4K
+#define ZXR_PERIOD_BYTES_MIN	256
+#define ZXR_PERIOD_BYTES_STEP	128
+/* One page per period keeps the BDL page-split bounded; large rings come
+ * from up to 32 periods, so low latency and 128 KiB buffers both work. */
+#define ZXR_PERIOD_BYTES_MAX	SZ_4K
+#define ZXR_PERIODS_MAX		32
+#define ZXR_BUFFER_BYTES_MAX	(ZXR_PERIODS_MAX * SZ_4K)
+/* Capture periods stay <= one page: a larger arbitrary period can split
+ * into many BDL entries and overflow the ring. Low-latency small periods
+ * and large buffers (32 periods) both remain available. */
+#define ZXR_CAP_PERIOD_BYTES_MAX SZ_4K
+#define ZXR_CAP_PERIODS_MAX 32
+#define ZXR_CAP_BUFFER_BYTES_MAX (ZXR_CAP_PERIODS_MAX * SZ_4K)
+
+
+/* Windows' 5.1 order: FL FR FC LFE RL RR. Pin 0x10 carries C/LFE and
+ * pin 0x11 rear, the reverse of ALSA's default pin order.
+ */
+static const struct snd_pcm_chmap_elem zxr_chmaps[] = {
+	{ .channels = 2, .map = { SNDRV_CHMAP_FL, SNDRV_CHMAP_FR } },
+	{ .channels = 6, .map = { SNDRV_CHMAP_FL, SNDRV_CHMAP_FR,
+				  SNDRV_CHMAP_FC, SNDRV_CHMAP_LFE,
+				  SNDRV_CHMAP_RL, SNDRV_CHMAP_RR } },
+	{ }
+};
+
+static const unsigned int zxr_ch_list[] = { 2, 6 };
+static const struct snd_pcm_hw_constraint_list zxr_ch_constraint = {
+	.count = ARRAY_SIZE(zxr_ch_list),
+	.list = zxr_ch_list,
+};
+
+static const struct snd_pcm_hardware zxr_pcm_hardware = {
+	.info = SNDRV_PCM_INFO_MMAP | SNDRV_PCM_INFO_MMAP_VALID |
+		SNDRV_PCM_INFO_INTERLEAVED,
+	.formats = SNDRV_PCM_FMTBIT_S16_LE | SNDRV_PCM_FMTBIT_S32_LE,
+	.subformats = SNDRV_PCM_SUBFMTBIT_MSBITS_24,
+	/* Rates common to the ACM DAC and ADC; open adds their own rates. */
+	.rates = SNDRV_PCM_RATE_44100 | SNDRV_PCM_RATE_48000 |
+		 SNDRV_PCM_RATE_88200 | SNDRV_PCM_RATE_96000,
+	.rate_min = 44100,
+	.rate_max = 96000,
+	.channels_min = 2,
+	.channels_max = 2,
+	.buffer_bytes_max = ZXR_BUFFER_BYTES_MAX,
+	.period_bytes_min = ZXR_PERIOD_BYTES_MIN,
+	.period_bytes_max = ZXR_PERIOD_BYTES_MAX,
+	.periods_min = 2,
+	.periods_max = ZXR_PERIODS_MAX,
+};
+
+static bool zxr_optical_available(struct creative_chip *chip);
+static int zxr_optical_setup(struct creative_chip *chip);
+static void zxr_optical_error_locked(struct creative_chip *chip, int err);
+
+static enum zxr_pcm_path zxr_pcm_path(struct snd_pcm_substream *substream)
+{
+	struct creative_chip *chip = snd_pcm_substream_chip(substream);
+	const struct z_pcm_profile *p = z_pcm_profile(chip);
+
+	if (substream->stream == SNDRV_PCM_STREAM_PLAYBACK)
+		return substream->pcm->device == p->optical_out_pcm ||
+		       (p->passthrough_pcm != 0xff &&
+			substream->pcm->device == p->passthrough_pcm) ?
+		       ZXR_PCM_OPTICAL : ZXR_PCM_PLAYBACK;
+	return p->wuh_pcm != 0xff && substream->pcm->device == p->wuh_pcm ?
+	       ZXR_PCM_WUH : ZXR_PCM_MIC;
+}
+
+static unsigned int zxr_pcm_base(struct creative_chip *chip,
+				 enum zxr_pcm_path path)
+{
+	if (path == ZXR_PCM_OPTICAL)
+		return CREATIVE_OPT_STREAM_BASE;
+	if (path == ZXR_PCM_WUH)
+		return creative_xcaps[CREATIVE_XCAP_WUH].base;
+	return path == ZXR_PCM_MIC ? CREATIVE_CAP_STREAM_BASE :
+	       chip->playback_stream_base;
+}
+
+static u16 *zxr_pcm_configured(struct creative_chip *chip,
+			       enum zxr_pcm_path path)
+{
+	if (path == ZXR_PCM_OPTICAL)
+		return &chip->opt_format;
+	if (path == ZXR_PCM_WUH)
+		return &chip->z.wuh_format;
+	return path == ZXR_PCM_MIC ? &chip->cap_format : &chip->pb_format;
+}
+
+static int zxr_card_ready(struct creative_chip *chip)
+{
+	if (creative_dead(chip) || READ_ONCE(chip->unloading) ||
+	    pci_dev_is_disconnected(chip->pci))
+		return -ENODEV;
+	if (READ_ONCE(chip->suspended) || !READ_ONCE(chip->dsp_done))
+		return -EBUSY;
+	return 0;
+}
+
+static int zxr_pcm_ready(struct creative_chip *chip, enum zxr_pcm_path path)
+{
+	const struct z_pcm_profile *p = z_pcm_profile(chip);
+
+	if (path == ZXR_PCM_OPTICAL && !p->main_optical &&
+	    !READ_ONCE(chip->zxr.optical_ready))
+		return -ENODEV;
+	return zxr_card_ready(chip);
+}
+
+static void zxr_pcm_format(struct creative_chip *chip, enum zxr_pcm_path path,
+			   u16 format)
+{
+	unsigned long flags;
+
+	spin_lock_irqsave(&chip->z.start_lock, flags);
+	WRITE_ONCE(*zxr_pcm_configured(chip, path), format);
+	spin_unlock_irqrestore(&chip->z.start_lock, flags);
+}
+
+/* 5.1 is limited to 96 kHz; stereo keeps the 192 kHz rate. */
+static int zxr_rule_rate_by_ch(struct snd_pcm_hw_params *params,
+			       struct snd_pcm_hw_rule *rule)
+{
+	struct snd_interval *ch = hw_param_interval(params,
+						    SNDRV_PCM_HW_PARAM_CHANNELS);
+	struct snd_interval *rate = hw_param_interval(params,
+						      SNDRV_PCM_HW_PARAM_RATE);
+	unsigned int max6 = (unsigned int)(unsigned long)rule->private;
+	struct snd_interval merge = { .min = 44100, .max = max6,
+				      .integer = 1 };
+
+	if (ch->min <= 2)
+		return 0;
+	return snd_interval_refine(rate, &merge);
+}
+
+static int zxr_rule_ch_by_rate(struct snd_pcm_hw_params *params,
+			       struct snd_pcm_hw_rule *rule)
+{
+	struct snd_interval *ch = hw_param_interval(params,
+						    SNDRV_PCM_HW_PARAM_CHANNELS);
+	struct snd_interval *rate = hw_param_interval(params,
+						      SNDRV_PCM_HW_PARAM_RATE);
+	unsigned int max6 = (unsigned int)(unsigned long)rule->private;
+	struct snd_interval stereo = { .min = 2, .max = 2, .integer = 1 };
+
+	if (rate->min <= max6)
+		return 0;
+	return snd_interval_refine(ch, &stereo);
+}
+
+static int zxr_pcm_open(struct snd_pcm_substream *substream)
+{
+	struct creative_chip *chip = snd_pcm_substream_chip(substream);
+	struct snd_pcm_runtime *runtime = substream->runtime;
+	struct snd_pcm_hardware *hw = &runtime->hw;
+	const struct z_pcm_profile *p = z_pcm_profile(chip);
+	enum zxr_pcm_path path = zxr_pcm_path(substream);
+	int err;
+
+	err = zxr_card_ready(chip);
+	if (err)
+		return err;
+	*hw = zxr_pcm_hardware;
+	hw->rates = p->rates;
+	if (substream->stream == SNDRV_PCM_STREAM_CAPTURE) {
+		hw->periods_max = ZXR_CAP_PERIODS_MAX;
+		hw->buffer_bytes_max = ZXR_CAP_BUFFER_BYTES_MAX;
+		hw->period_bytes_max = ZXR_CAP_PERIOD_BYTES_MAX;
+	}
+	switch (path) {
+	case ZXR_PCM_OPTICAL:
+		if (p->passthrough_pcm != 0xff &&
+		    substream->pcm->device == p->passthrough_pcm)
+			hw->formats = SNDRV_PCM_FMTBIT_S16_LE;
+		break;
+	case ZXR_PCM_PLAYBACK: /* DACs 0x02 and 0x06 both report 0x000a05e0 */
+		if (p->rate_max >= 192000) {
+			hw->rates |= SNDRV_PCM_RATE_192000;
+			hw->rate_max = p->rate_max;
+		}
+		if (substream->pcm->device == 0 && p->pcm0_channels > 2) {
+			/* Processed PCM 0: stereo or 5.1 through the DSP. */
+			hw->channels_max = p->pcm0_channels;
+			err = snd_pcm_hw_constraint_list(runtime, 0,
+					SNDRV_PCM_HW_PARAM_CHANNELS,
+					&zxr_ch_constraint);
+			if (err < 0)
+				return err;
+			err = snd_pcm_hw_rule_add(runtime, 0,
+					SNDRV_PCM_HW_PARAM_RATE,
+					zxr_rule_rate_by_ch,
+					(void *)(unsigned long)p->rate_max_6ch,
+					SNDRV_PCM_HW_PARAM_CHANNELS, -1);
+			if (err < 0)
+				return err;
+			err = snd_pcm_hw_rule_add(runtime, 0,
+					SNDRV_PCM_HW_PARAM_CHANNELS,
+					zxr_rule_ch_by_rate,
+					(void *)(unsigned long)p->rate_max_6ch,
+					SNDRV_PCM_HW_PARAM_RATE, -1);
+			if (err < 0)
+				return err;
+		}
+		break;
+	case ZXR_PCM_MIC: /* ADC 0x07: PCM capability 0x000a01e4 */
+		hw->rates |= SNDRV_PCM_RATE_16000;
+		hw->rate_min = 16000;
+		break;
+	case ZXR_PCM_WUH:
+		hw->formats = SNDRV_PCM_FMTBIT_S32_LE;
+		hw->rates = SNDRV_PCM_RATE_48000;
+		hw->rate_min = 48000;
+		hw->rate_max = 48000;
+		/* Windows reconfigures this capture endpoint to 48 kHz / 6 ch
+		 * while its software encoder runs. The DSP's What U Hear tap
+		 * feeds ADC 0x0a with the speaker mix, so expose 2 or 6
+		 * channels (Windows order FL FR FC LFE RL RR). Two channels
+		 * keep the existing stereo apps unchanged.
+		 */
+		if (p->wuh_6ch) {
+			hw->channels_max = 6;
+			err = snd_pcm_hw_constraint_list(runtime, 0,
+					SNDRV_PCM_HW_PARAM_CHANNELS,
+					&zxr_ch_constraint);
+			if (err < 0)
+				return err;
+		}
+		/* Period range/step come from the generic BDL constraints
+		 * below; a 6-channel S32 frame is 24 bytes and the 128-byte
+		 * step keeps every period frame-aligned. */
+		break;
+	default:
+		return -EINVAL;
+	}
+	/* snd_pcm_hw_constraint_integer() returns >0 when it changed the
+	 * interval, 0 when it was already satisfied, and <0 on error; the
+	 * msbits helper returns 0 or <0. Only a negative value is an error.
+	 * Returning the positive value aborted open() before
+	 * playback_substream was set, so the IRQ handler never called
+	 * snd_pcm_period_elapsed() and every write/drain timed out (~one
+	 * buffer) with -EIO.
+	 */
+	err = snd_pcm_hw_constraint_msbits(runtime, 0, 32, 24);
+	if (err < 0)
+		return err;
+	err = snd_pcm_hw_constraint_integer(runtime, SNDRV_PCM_HW_PARAM_PERIODS);
+	if (err < 0)
+		return err;
+	/* BDL entry addresses are 128-byte aligned; a period and the ring
+	 * built from it must keep that alignment at every entry start. */
+	err = snd_pcm_hw_constraint_step(runtime, 0,
+					SNDRV_PCM_HW_PARAM_PERIOD_BYTES,
+					ZXR_PERIOD_BYTES_STEP);
+	if (err < 0)
+		return err;
+	err = snd_pcm_hw_constraint_step(runtime, 0,
+					SNDRV_PCM_HW_PARAM_BUFFER_BYTES,
+					ZXR_PERIOD_BYTES_STEP);
+	if (err < 0)
+		return err;
+	err = 0;
+	if (path == ZXR_PCM_OPTICAL) {
+		mutex_lock(&chip->z.mutex);
+		/* PCM 4 and PCM 5 share one DMA descriptor and converter. */
+		err = zxr_card_ready(chip);
+		if (!err && !zxr_optical_available(chip))
+			err = -ENODEV;
+		if (!err && chip->opt_substream)
+			err = -EBUSY;
+		if (!err)
+			WRITE_ONCE(chip->opt_substream, substream);
+		mutex_unlock(&chip->z.mutex);
+	} else if (path == ZXR_PCM_WUH) {
+		WRITE_ONCE(chip->xcap[CREATIVE_XCAP_WUH].substream, substream);
+	} else if (path == ZXR_PCM_MIC) {
+		mutex_lock(&chip->z.mutex);
+		WRITE_ONCE(chip->capture_substream, substream);
+		mutex_unlock(&chip->z.mutex);
+	} else {
+		mutex_lock(&chip->z.mutex);
+		/* The two playback PCMs share one hardware stream and BDL. */
+		if (chip->playback_substream)
+			err = -EBUSY;
+		else
+			WRITE_ONCE(chip->playback_substream, substream);
+		mutex_unlock(&chip->z.mutex);
+	}
+	return err;
+}
+
+static int zxr_pcm_close(struct snd_pcm_substream *substream)
+{
+	struct creative_chip *chip = snd_pcm_substream_chip(substream);
+	enum zxr_pcm_path path = zxr_pcm_path(substream);
+
+	if (path == ZXR_PCM_OPTICAL) {
+		mutex_lock(&chip->z.mutex);
+		if (chip->opt_substream == substream) {
+			WRITE_ONCE(chip->opt_substream, NULL);
+			if (chip->z.irq_registered)
+				synchronize_irq(chip->pci->irq);
+		}
+		mutex_unlock(&chip->z.mutex);
+	} else if (path == ZXR_PCM_WUH) {
+		WRITE_ONCE(chip->xcap[CREATIVE_XCAP_WUH].substream, NULL);
+		/* Wait for an IRQ that still holds the previous substream. */
+		if (chip->z.irq_registered)
+			synchronize_irq(chip->pci->irq);
+	} else if (path == ZXR_PCM_MIC) {
+		mutex_lock(&chip->z.mutex);
+		WRITE_ONCE(chip->capture_substream, NULL);
+		mutex_unlock(&chip->z.mutex);
+		/* The hardware monitor outlives a recording: keep its loopbacks
+		 * applied if it is on. */
+		creative_zxr_monitor_sync(chip);
+	} else {
+		mutex_lock(&chip->z.mutex);
+		if (!zxr_pcm_ready(chip, path))
+			creative_zxr_unbind_playback(chip);
+		if (chip->z.reneg_runtime == substream->runtime)
+			chip->z.reneg_runtime = NULL;
+		WRITE_ONCE(chip->playback_substream, NULL);
+		mutex_unlock(&chip->z.mutex);
+	}
+	return 0;
+}
+
+static bool zxr_stop_sd(struct creative_chip *chip, unsigned int base)
+{
+	u32 ctl;
+
+	/* An unreadable descriptor must not be written back as a command. */
+	ctl = readl(chip->hda_regs + base + AZX_REG_SD_CTL);
+	if (ctl == U32_MAX)
+		ctl = readl(chip->hda_regs + base + AZX_REG_SD_CTL);
+	if (ctl == U32_MAX)
+		return false;
+	if (!(ctl & SD_CTL_DMA_START))
+		return true;
+	creative_sd_clear_run(chip, base, ctl);
+	return creative_sd_wait_stopped(chip, base, "after ZxR PCM stop");
+}
+
+int creative_zxr_stop_playback(struct creative_chip *chip, bool reprepare)
+{
+	const struct z_pcm_profile *p = z_pcm_profile(chip);
+	struct snd_pcm_substream *substream = READ_ONCE(chip->playback_substream);
+	struct snd_pcm_runtime *runtime;
+
+	lockdep_assert_held(&chip->z.mutex);
+	/* The caller has blocked START. ALSA may already be in XRUN. */
+	if (reprepare && substream) {
+		snd_pcm_stream_lock_irq(substream);
+		/* PREPARED streams also need a new binding after a DAC change. */
+		runtime = substream->runtime;
+		if (runtime && (snd_pcm_running(substream) ||
+				runtime->state == SNDRV_PCM_STATE_PREPARED))
+			snd_pcm_stop(substream, SNDRV_PCM_STATE_XRUN);
+		snd_pcm_stream_unlock_irq(substream);
+	} else if (substream) {
+		snd_pcm_stop_xrun(substream);
+	}
+	if (reprepare)
+		zxr_pcm_format(chip, ZXR_PCM_PLAYBACK, 0);
+	if (creative_dead(chip))
+		return -ENODEV;
+	if (!zxr_stop_sd(chip, chip->playback_stream_base)) {
+		dev_warn_ratelimited(chip->dev, "%s: PCM stop failed at base %#x\n",
+				     p->tag, chip->playback_stream_base);
+		return creative_gone(chip, "ZxR playback stop") ? -ENODEV : -EIO;
+	}
+	return creative_dead(chip) ? -ENODEV : 0;
+}
+
+static int zxr_adc_verb(struct creative_chip *chip, enum zxr_pcm_path path,
+			u16 verb, u16 value)
+{
+	u8 nid = path == ZXR_PCM_MIC ? ZXR_CAPTURE_NID : ZXR_WUH_ADC;
+	u32 reply;
+	int err;
+
+	err = creative_corb_send_verb_sync(chip,
+			creative_verb(1, nid, verb, value), &reply);
+	return err ?: (reply == U32_MAX ? -EIO : 0);
+}
+
+static int zxr_pcm_fence(struct creative_chip *chip, unsigned int base)
+{
+	const struct z_pcm_profile *p = z_pcm_profile(chip);
+	unsigned long flags;
+
+	if (chip->z.in_reset || pci_dev_is_disconnected(chip->pci))
+		return 0;
+	if (chip->pci->current_state == PCI_D3hot || chip->pci->current_state == PCI_D3cold)
+		return -ETIMEDOUT;
+	if (READ_ONCE(chip->card_gone) || zxr_stop_sd(chip, base))
+		return 0;
+	spin_lock_irqsave(&chip->z.start_lock, flags);
+	WRITE_ONCE(chip->card_hung, true);
+	spin_unlock_irqrestore(&chip->z.start_lock, flags);
+	pci_clear_master(chip->pci);
+	dev_err(chip->dev, "%s: SD %#x did not stop; bus mastering disabled\n",
+		p->tag, base);
+	/* A confirmed controller reset fences all stream descriptors. */
+	return creative_zxr_hold_reset(chip) ?: -EIO;
+}
+
+/* Keep both allocations across close and snd_card_free until reset or
+ * PCI disconnect confirms DMA cannot resume on this descriptor.
+ */
+static void zxr_retain_dma(struct creative_chip *chip, struct snd_pcm_substream *s,
+			   enum zxr_pcm_path path)
+{
+	const struct z_pcm_profile *p = z_pcm_profile(chip);
+	struct zxr_retained_dma *held = &chip->z.retained[path];
+	struct snd_dma_buffer *audio = s->runtime->dma_buffer_p;
+	struct creative_xcap_state *wuh = &chip->xcap[CREATIVE_XCAP_WUH];
+
+	if (path == ZXR_PCM_OPTICAL) {
+		held->bdl = chip->opt_bdl_raw;
+		held->addr = chip->opt_bdl_dma;
+		held->size = chip->opt_bdl_size;
+		chip->opt_bdl_raw = NULL;
+		chip->opt_bdl = NULL;
+	} else if (path == ZXR_PCM_PLAYBACK) {
+		held->bdl = chip->playback_bdl_raw;
+		held->addr = chip->playback_bdl_dma;
+		held->size = chip->playback_bdl_size;
+		chip->playback_bdl_raw = NULL;
+		chip->playback_bdl = NULL;
+	} else if (path == ZXR_PCM_MIC) {
+		held->bdl = chip->cap_bdl_raw;
+		held->addr = chip->cap_bdl_dma;
+		held->size = chip->cap_bdl_size;
+		chip->cap_bdl_raw = NULL;
+		chip->cap_bdl = NULL;
+	} else {
+		held->bdl = wuh->bdl_raw;
+		held->addr = wuh->bdl_dma;
+		held->size = wuh->bdl_size;
+		wuh->bdl_raw = NULL;
+		wuh->bdl = NULL;
+	}
+	if (audio) {
+		held->audio = *audio;
+		snd_pcm_set_runtime_buffer(s, NULL);
+		/* Hand ownership, including the allocation charge, out of ALSA. */
+		mutex_lock(&s->pcm->card->memory_mutex);
+		s->pcm->card->total_pcm_alloc_bytes -= audio->bytes;
+		mutex_unlock(&s->pcm->card->memory_mutex);
+		if (audio == &s->dma_buffer) {
+			audio->area = NULL;
+			audio->bytes = 0;
+		} else {
+			kfree(audio);
+		}
+	}
+	dev_err(chip->dev, "%s: retaining PCM %u DMA buffers until controller reset\n",
+		p->tag, s->pcm->device);
+}
+
+void creative_zxr_release_dma(struct creative_chip *chip)
+{
+	unsigned int i;
+
+	lockdep_assert_held(&chip->z.mutex);
+	for (i = 0; i < ARRAY_SIZE(chip->z.retained); i++) {
+		struct zxr_retained_dma *held = &chip->z.retained[i];
+
+		if (held->audio.area)
+			snd_dma_free_pages(&held->audio);
+		if (held->bdl)
+			dma_free_coherent(chip->dev, held->size, held->bdl, held->addr);
+		memset(held, 0, sizeof(*held));
+	}
+}
+
+static void zxr_pcm_free_bdl(struct creative_chip *chip, enum zxr_pcm_path path)
+{
+	if (path == ZXR_PCM_OPTICAL) {
+		if (chip->opt_bdl_raw)
+			dma_free_coherent(chip->dev, chip->opt_bdl_size,
+					  chip->opt_bdl_raw, chip->opt_bdl_dma);
+		chip->opt_bdl_raw = NULL;
+		chip->opt_bdl = NULL;
+	} else if (path == ZXR_PCM_WUH) {
+		creative_xcap_bdl_free(chip, CREATIVE_XCAP_WUH);
+	} else if (path == ZXR_PCM_MIC) {
+		creative_cap_bdl_free(chip);
+	} else if (chip->playback_bdl_raw) {
+		dma_free_coherent(chip->dev, chip->playback_bdl_size,
+				  chip->playback_bdl_raw, chip->playback_bdl_dma);
+		chip->playback_bdl_raw = NULL;
+		chip->playback_bdl = NULL;
+	}
+}
+
+static __le32 *zxr_pcm_bdl(struct creative_chip *chip, enum zxr_pcm_path path,
+			    dma_addr_t *dma)
+{
+	if (path == ZXR_PCM_OPTICAL) {
+		*dma = ALIGN(chip->opt_bdl_dma, 128);
+		return chip->opt_bdl;
+	}
+	if (path == ZXR_PCM_WUH) {
+		*dma = ALIGN(chip->xcap[CREATIVE_XCAP_WUH].bdl_dma, 128);
+		return chip->xcap[CREATIVE_XCAP_WUH].bdl;
+	}
+	if (path == ZXR_PCM_MIC) {
+		*dma = ALIGN(chip->cap_bdl_dma, 128);
+		return chip->cap_bdl;
+	}
+	*dma = chip->playback_bdl_dma;
+	return chip->playback_bdl;
+}
+
+/*
+ * Fill a period layout into a BDL. A CTHDA entry stops at a 4 KiB page
+ * boundary, so a period that starts or ends inside a page uses more than
+ * one entry; the entry that ends the period gets the completion interrupt.
+ * Returns the entry count, or -EINVAL if it would exceed max_entries.
+ * bdl == NULL only counts the entries.
+ */
+int creative_zxr_bdl_fill(__le32 *bdl, unsigned int period,
+			  unsigned int periods, dma_addr_t addr,
+			  unsigned int max_entries)
+{
+	unsigned int entries = 0, i;
+
+	for (i = 0; i < periods; i++) {
+		unsigned int left = period;
+
+		while (left) {
+			unsigned int chunk = min_t(unsigned int, left,
+					ZXR_BDL_ENTRY_BYTES -
+					(addr & (ZXR_BDL_ENTRY_BYTES - 1)));
+
+			if (entries >= max_entries)
+				return -EINVAL;
+			if (bdl) {
+				*bdl++ = cpu_to_le32(lower_32_bits(addr));
+				*bdl++ = cpu_to_le32(upper_32_bits(addr));
+				*bdl++ = cpu_to_le32(chunk);
+				*bdl++ = cpu_to_le32(chunk == left);
+			}
+			addr += chunk;
+			left -= chunk;
+			entries++;
+		}
+	}
+	return entries;
+}
+
+static unsigned int zxr_bdl_entries(unsigned int period, unsigned int periods,
+				    dma_addr_t addr, unsigned int max_entries)
+{
+	int entries = creative_zxr_bdl_fill(NULL, period, periods, addr,
+					    max_entries);
+
+	return entries < 0 ? max_entries + 1 : entries;
+}
+
+static unsigned int zxr_bdl_max(struct snd_pcm_substream *substream)
+{
+	return substream->stream == SNDRV_PCM_STREAM_PLAYBACK ?
+	       CREATIVE_PCM_BDL_MAX : CREATIVE_CAP_BDL_MAX;
+}
+
+static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
+			     struct snd_pcm_hw_params *params)
+{
+	struct creative_chip *chip = snd_pcm_substream_chip(substream);
+	struct snd_pcm_runtime *runtime = substream->runtime;
+	const struct z_pcm_profile *p = z_pcm_profile(chip);
+	enum zxr_pcm_path path = zxr_pcm_path(substream);
+	unsigned int base = zxr_pcm_base(chip, path);
+	unsigned int period = params_period_bytes(params);
+	unsigned int periods = params_periods(params);
+	unsigned int bytes = params_buffer_bytes(params);
+	unsigned int bdl_max = zxr_bdl_max(substream);
+	int err;
+
+	mutex_lock(&chip->z.mutex);
+	zxr_pcm_format(chip, path, 0);
+	err = zxr_card_ready(chip);
+	if (!err && (!period || !periods || period < ZXR_PERIOD_BYTES_MIN))
+		err = -EINVAL;
+	if (!err && bytes != period * periods)
+		err = -EINVAL;
+	/* The ring is page-aligned (checked below), so counting from offset
+	 * zero matches the address prepare() will use. */
+	if (!err && zxr_bdl_entries(period, periods, 0, bdl_max) > bdl_max)
+		err = -EINVAL;
+	if (!err && path == ZXR_PCM_OPTICAL && !zxr_optical_available(chip))
+		err = -ENODEV;
+	if (!err && chip->z.retained[path].bdl)
+		err = -EBUSY;
+	/* Direct Stereo bypasses the DSP and its 5.1 route, so only a stereo
+	 * stream can run on it. Reject a wider stream before any hardware or
+	 * DMA state is touched. prepare() repeats the check because Output
+	 * Select can change between hw_params and prepare.
+	 */
+	if (!err && path == ZXR_PCM_PLAYBACK &&
+	    chip->z.output == ZXR_DIRECT && params_channels(params) != 2)
+		err = -EINVAL;
+
+	err = err ?: zxr_pcm_fence(chip, base);
+	if (err)
+		goto out;
+	/* Allocate a padded ring for Direct and optical. Their common
+	 * hw_params helpers then set the negotiated logical byte size.
+	 */
+	if (path == ZXR_PCM_OPTICAL ||
+	    (path == ZXR_PCM_PLAYBACK && p->direct_pcm != 0xff &&
+	     substream->pcm->device == p->direct_pcm)) {
+		err = snd_pcm_lib_malloc_pages(substream,
+					       creative_dma_size(chip, params_buffer_bytes(params)));
+		if (err < 0)
+			goto out;
+	}
+	if (path == ZXR_PCM_OPTICAL) {
+		zxr_pcm_free_bdl(chip, path);
+		err = creative_opt_hw_params(substream, params);
+	} else if (path == ZXR_PCM_WUH) {
+		err = creative_xcap_hw_params(substream, params);
+	} else if (path == ZXR_PCM_MIC) {
+		err = creative_cap_hw_params(substream, params);
+	} else {
+		err = creative_pcm_hw_params(substream, params);
+	}
+	if (!err && (!IS_ALIGNED(runtime->dma_addr, ZXR_BDL_ENTRY_BYTES) ||
+		     runtime->dma_buffer_p->bytes <
+		     creative_dma_size(chip, params_buffer_bytes(params)))) {
+		zxr_pcm_free_bdl(chip, path);
+		snd_pcm_lib_free_pages(substream);
+		err = -ENOMEM;
+	}
+out:
+	mutex_unlock(&chip->z.mutex);
+	return err;
+}
+
+static int zxr_pcm_hw_free(struct snd_pcm_substream *substream)
+{
+	struct creative_chip *chip = snd_pcm_substream_chip(substream);
+	enum zxr_pcm_path path = zxr_pcm_path(substream);
+	unsigned int base = zxr_pcm_base(chip, path);
+	dma_addr_t bdl_dma;
+	int err = 0;
+
+	mutex_lock(&chip->z.mutex);
+	zxr_pcm_format(chip, path, 0);
+	if (zxr_pcm_bdl(chip, path, &bdl_dma)) {
+		err = zxr_pcm_fence(chip, base);
+		if (err == -ETIMEDOUT)
+			zxr_retain_dma(chip, substream, path);
+		else
+			zxr_pcm_free_bdl(chip, path);
+		if (!err && substream->stream == SNDRV_PCM_STREAM_CAPTURE &&
+		    !zxr_pcm_ready(chip, path) &&
+		    (path != ZXR_PCM_MIC || !chip->z.mic_needs_setup))
+			err = zxr_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0);
+	}
+	if (path == ZXR_PCM_OPTICAL) {
+		mutex_lock(&chip->spdif_mutex);
+		chip->zxr.optical_nonaudio = false;
+		if (!err && !zxr_pcm_ready(chip, path)) {
+			err = creative_spdif_out_apply_locked(chip);
+			if (err)
+				zxr_optical_error_locked(chip, err);
+		}
+		mutex_unlock(&chip->spdif_mutex);
+	}
+	if (!err && path == ZXR_PCM_PLAYBACK && !zxr_pcm_ready(chip, path))
+		err = creative_zxr_unbind_playback(chip);
+	snd_pcm_lib_free_pages(substream);
+	mutex_unlock(&chip->z.mutex);
+	return err;
+}
+
+static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
+{
+	struct creative_chip *chip = snd_pcm_substream_chip(substream);
+	struct snd_pcm_runtime *runtime = substream->runtime;
+	const struct z_pcm_profile *p = z_pcm_profile(chip);
+	enum zxr_pcm_path path = zxr_pcm_path(substream);
+	unsigned int base = zxr_pcm_base(chip, path);
+	unsigned int tag = path == ZXR_PCM_MIC ? ZXR_CAPTURE_TAG :
+			   chip->playback_stream_tag;
+	unsigned int max_periods = zxr_bdl_max(substream);
+	unsigned int bdl_max = max_periods;
+	unsigned int bytes = snd_pcm_lib_buffer_bytes(substream);
+	unsigned int period = snd_pcm_lib_period_bytes(substream);
+	unsigned int frame = snd_pcm_format_physical_width(runtime->format) / 8 *
+			     runtime->channels;
+	u16 format = creative_stream_format(runtime->channels,
+			runtime->format == SNDRV_PCM_FORMAT_S16_LE ? 16 : 24,
+			runtime->rate);
+	dma_addr_t bdl_dma;
+	__le32 *bdl;
+	unsigned int entries = 0;
+	int err;
+
+	mutex_lock(&chip->z.mutex);
+	zxr_pcm_format(chip, path, 0);
+	err = zxr_card_ready(chip);
+	if (err)
+		goto out;
+	if (path == ZXR_PCM_OPTICAL) {
+		err = zxr_optical_setup(chip);
+		if (err)
+			goto out;
+	}
+	if (path == ZXR_PCM_PLAYBACK) {
+		/* PCM 0 ("ZxR ACM") plays every output: the processed DSP
+		 * route in Headphones and Speakers, and the Direct converter
+		 * when Output Select is Direct Stereo. PCM 1 remains the raw
+		 * ALSA Direct-only interface; while it is selected for a
+		 * processed output, leave START gated (as before).
+		 */
+		if (p->direct_pcm != 0xff &&
+		    substream->pcm->device == p->direct_pcm &&
+		    chip->z.output != ZXR_DIRECT)
+			goto out;
+		if (!chip->z.output_valid) {
+			err = -EIO;
+			goto out;
+		}
+		/* Direct Stereo has no DSP mixer, so it is stereo only. */
+		if (chip->z.output == ZXR_DIRECT && runtime->channels != 2) {
+			err = -EINVAL;
+			goto out;
+		}
+		/* Refuse only the stale runtime that was live in Direct; a
+		 * fresh 192 kHz stream on the processed path is unchanged. */
+		if (chip->z.reneg_runtime == runtime &&
+		    chip->z.output != ZXR_DIRECT && runtime->rate > 96000) {
+			chip->z.reneg_runtime = NULL;
+			err = -EINVAL;
+			goto out;
+		}
+	}
+	err = zxr_pcm_fence(chip, base);
+	if (err)
+		goto out;
+
+	bdl = zxr_pcm_bdl(chip, path, &bdl_dma);
+	if (!bdl || !frame || runtime->periods < 2 ||
+	    runtime->periods > max_periods ||
+	    period < ZXR_PERIOD_BYTES_MIN ||
+	    period % frame || period % ZXR_PERIOD_BYTES_STEP ||
+	    bytes != period * runtime->periods ||
+	    zxr_bdl_entries(period, runtime->periods, runtime->dma_addr,
+			    bdl_max) > bdl_max) {
+		err = -EINVAL;
+		goto out;
+	}
+
+	if (path == ZXR_PCM_OPTICAL)
+		tag = CREATIVE_OPT_STREAM_TAG;
+	else if (path == ZXR_PCM_WUH)
+		tag = creative_xcaps[CREATIVE_XCAP_WUH].tag;
+	if (path == ZXR_PCM_MIC) {
+		err = creative_zxr_recover_capture(chip);
+		if (err)
+			goto out;
+	}
+	creative_stream_reset(chip, base);
+	err = creative_zxr_bdl_fill(bdl, period, runtime->periods,
+				    runtime->dma_addr, bdl_max);
+	if (err < 0) {
+		err = -EINVAL;
+		goto out;
+	}
+	entries = err;
+	/* Publish the BDL before handing its address to the controller. */
+	wmb();
+	creative_hda_writel(chip, base + AZX_REG_SD_CTL, tag << 20);
+	creative_hda_writeb(chip, base + AZX_REG_SD_STS, SD_INT_MASK);
+	creative_hda_writel(chip, base + AZX_REG_SD_CBL, bytes);
+	creative_hda_writew(chip, base + AZX_REG_SD_LVI, entries - 1);
+	creative_hda_writew(chip, base + AZX_REG_SD_FORMAT, format);
+	creative_hda_writel(chip, base + AZX_REG_SD_BDLPL, lower_32_bits(bdl_dma));
+	creative_hda_writel(chip, base + AZX_REG_SD_BDLPU, upper_32_bits(bdl_dma));
+	if (path == ZXR_PCM_OPTICAL) {
+		mutex_lock(&chip->spdif_mutex);
+		chip->zxr.optical_nonaudio =
+			p->passthrough_pcm != 0xff &&
+			substream->pcm->device == p->passthrough_pcm;
+		zxr_pcm_format(chip, path, format);
+		err = creative_spdif_out_apply_locked(chip);
+		if (err)
+			zxr_optical_error_locked(chip, err);
+		mutex_unlock(&chip->spdif_mutex);
+	} else if (path == ZXR_PCM_PLAYBACK) {
+		err = creative_zxr_bind_playback(chip, format, tag, runtime->rate);
+	} else {
+		if (path == ZXR_PCM_WUH)
+			err = creative_zxr_prepare_wuh(chip);
+		err = err ?: zxr_adc_verb(chip, path, AC_VERB_SET_STREAM_FORMAT, format);
+		err = err ?: zxr_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID,
+					 tag << 4);
+	}
+	if (!err && path == ZXR_PCM_MIC) {
+		err = creative_zxr_prepare_capture(chip, tag << 4);
+		if (err && zxr_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0))
+			dev_warn_ratelimited(chip->dev,
+					     "%s: capture ADC detach failed\n",
+					     p->tag);
+	}
+	if (err && path == ZXR_PCM_WUH &&
+	    zxr_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0))
+		dev_warn_ratelimited(chip->dev,
+				     "%s: What U Hear ADC detach failed\n",
+				     p->tag);
+	if (!err && path != ZXR_PCM_OPTICAL)
+		zxr_pcm_format(chip, path, format);
+	/* Speaker Config follows a stream that is still playing 1.5 s later,
+	 * as on the AE-9: PipeWire probes profiles at login, so a short-lived
+	 * 6-channel open must not flip the DSP.
+	 */
+	if (!err && path == ZXR_PCM_PLAYBACK && chip->z.output != ZXR_DIRECT) {
+		chip->spk_follow_ch = runtime->channels;
+		mod_delayed_work(chip->wq, &chip->spk_follow_work,
+				 msecs_to_jiffies(1500));
+	}
+out:
+	mutex_unlock(&chip->z.mutex);
+	return err;
+}
+
+static int zxr_pcm_trigger(struct snd_pcm_substream *substream, int cmd)
+{
+	struct creative_chip *chip = snd_pcm_substream_chip(substream);
+	const struct z_pcm_profile *p = z_pcm_profile(chip);
+	enum zxr_pcm_path path = zxr_pcm_path(substream);
+	unsigned int base = zxr_pcm_base(chip, path);
+	u16 *configured = zxr_pcm_configured(chip, path);
+	unsigned long flags;
+	int err;
+
+	switch (cmd) {
+	case SNDRV_PCM_TRIGGER_START:
+		spin_lock_irqsave(&chip->z.start_lock, flags);
+		err = zxr_pcm_ready(chip, path);
+		if (!err) {
+			if (READ_ONCE(*configured) &&
+			    (path != ZXR_PCM_PLAYBACK || chip->z.output_valid) &&
+			    (path != ZXR_PCM_MIC || chip->z.infx_valid))
+				creative_stream_start(chip, base);
+			else
+				err = -EPIPE;
+		}
+		spin_unlock_irqrestore(&chip->z.start_lock, flags);
+		return err;
+	case SNDRV_PCM_TRIGGER_STOP:
+	case SNDRV_PCM_TRIGGER_SUSPEND:
+		if (!READ_ONCE(chip->suspended) && !READ_ONCE(chip->card_gone) &&
+		    !zxr_stop_sd(chip, base)) {
+			dev_warn_ratelimited(chip->dev,
+					     "%s: SD %#x STOP unconfirmed\n",
+					     p->tag, base);
+			return -EIO;
+		}
+		return 0;
+	default:
+		return -EINVAL;
+	}
+}
+
+static snd_pcm_uframes_t zxr_pcm_pointer(struct snd_pcm_substream *substream)
+{
+	struct creative_chip *chip = snd_pcm_substream_chip(substream);
+	unsigned int base = zxr_pcm_base(chip, zxr_pcm_path(substream));
+	unsigned int pos;
+
+	if (creative_dead(chip))
+		return SNDRV_PCM_POS_XRUN;
+	pos = creative_hda_readl(chip, base + AZX_REG_SD_LPIB);
+	if (pos >= snd_pcm_lib_buffer_bytes(substream))
+		return 0;
+	return bytes_to_frames(substream->runtime, pos);
+}
+
+static const struct snd_pcm_ops zxr_pcm_ops = {
+	.open = zxr_pcm_open,
+	.close = zxr_pcm_close,
+	.hw_params = zxr_pcm_hw_params,
+	.hw_free = zxr_pcm_hw_free,
+	.prepare = zxr_pcm_prepare,
+	.trigger = zxr_pcm_trigger,
+	.pointer = zxr_pcm_pointer,
+};
+
+static void zxr_wuh_pcm_free(struct snd_pcm *pcm)
+{
+	struct creative_chip *chip = pcm->private_data;
+
+	WRITE_ONCE(chip->z.wuh_pcm, NULL);
+	creative_xcap_pcm_free(pcm);
+}
+
+static void zxr_wuh_pcm_init(struct creative_chip *chip)
+{
+	const struct z_pcm_profile *p = z_pcm_profile(chip);
+	const char *name = p->wuh_name ? p->wuh_name : "What U Hear";
+	size_t buffer = creative_dma_size(chip, ZXR_CAP_BUFFER_BYTES_MAX);
+	struct snd_pcm *pcm;
+	int err;
+
+	/* The first output descriptor follows all HDA input descriptors. */
+	if (chip->playback_stream_base <= creative_xcaps[CREATIVE_XCAP_WUH].base) {
+		dev_warn(chip->dev, "%s: no input descriptor for What U Hear\n",
+			 p->tag);
+		return;
+	}
+	err = snd_pcm_new(chip->card, name, p->wuh_pcm, 0, 1, &pcm);
+	if (err) {
+		dev_warn(chip->dev, "%s: What U Hear PCM unavailable (%d)\n",
+			 p->tag, err);
+		return;
+	}
+	strscpy(pcm->name, name, sizeof(pcm->name));
+	pcm->private_data = chip;
+	pcm->private_free = zxr_wuh_pcm_free;
+	creative_pcm_track(chip, pcm);
+	snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_CAPTURE, &zxr_pcm_ops);
+	err = snd_pcm_add_chmap_ctls(pcm, SNDRV_PCM_STREAM_CAPTURE,
+				     zxr_chmaps, p->wuh_6ch ? 6 : 2, 0, NULL);
+	if (err < 0)
+		dev_warn(chip->dev,
+			 "%s: What U Hear channel map unavailable (%d)\n",
+			 p->tag, err);
+	snd_pcm_lib_preallocate_pages_for_all(pcm, SNDRV_DMA_TYPE_DEV, chip->dev,
+					     buffer, buffer);
+	WRITE_ONCE(chip->z.wuh_pcm, pcm);
+	dev_info(chip->dev, "%s: PCM %u is What U Hear (48 kHz %s)\n",
+		 p->tag, p->wuh_pcm,
+		 p->wuh_6ch ? "stereo or 5.1" : "stereo");
+}
+
+int z_pcm_init_base(struct creative_chip *chip)
+{
+	const struct z_pcm_profile *p = z_pcm_profile(chip);
+	const struct z_card_desc *d = z_card(chip);
+	const char *name = p->pcm0_name ? p->pcm0_name :
+			   (d && d->name ? d->name : p->tag);
+	size_t buffer = creative_dma_size(chip, CREATIVE_PCM_BDL_MAX * ZXR_BDL_ENTRY_BYTES);
+	struct snd_pcm *pcm;
+	int err;
+
+	err = snd_pcm_new(chip->card, name, 0, 1, p->pcm0_capture ? 1 : 0,
+			  &pcm);
+	if (err)
+		return err;
+	strscpy(pcm->name, name, sizeof(pcm->name));
+	pcm->private_data = chip;
+	pcm->private_free = creative_pcm_free;
+	creative_pcm_track(chip, pcm);
+	snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_PLAYBACK, &zxr_pcm_ops);
+	if (p->pcm0_capture)
+		snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_CAPTURE, &zxr_pcm_ops);
+	snd_pcm_lib_preallocate_pages_for_all(pcm, SNDRV_DMA_TYPE_DEV, chip->dev,
+					     buffer, buffer);
+	if (p->pcm0_channels > 2) {
+		err = snd_pcm_add_chmap_ctls(pcm, SNDRV_PCM_STREAM_PLAYBACK,
+					     zxr_chmaps, p->pcm0_channels, 0,
+					     NULL);
+		if (err < 0)
+			dev_warn(chip->dev,
+				 "%s: playback channel map unavailable (%d)\n",
+				 p->tag, err);
+	}
+	chip->pcm = pcm;
+	return 0;
+}
+
+#include "zxr/zxr_pcm.c"
diff --git a/cards/z/zse/zse.c b/cards/z/zse/zse.c
index fbc720c..3c99285 100644
--- a/cards/z/zse/zse.c
+++ b/cards/z/zse/zse.c
@@ -24,7 +24,7 @@ static int zse_bringup(struct creative_chip *chip)
 
 static int zse_pcm_init(struct creative_chip *chip)
 {
-	return -EOPNOTSUPP;
+	return z_pcm_init_base(chip);	/* PCM 0 only, Z default profile */
 }
 
 static int zse_controls_add(struct creative_chip *chip)
diff --git a/cards/z/zxr/zxr_pcm.c b/cards/z/zxr/zxr_pcm.c
index 1c6ab0f..b3685c3 100644
--- a/cards/z/zxr/zxr_pcm.c
+++ b/cards/z/zxr/zxr_pcm.c
@@ -1,938 +1,16 @@
 // SPDX-License-Identifier: GPL-2.0-or-later
-// ZxR analog and optical playback, ACM mic and What U Hear.
+// ZxR card-only PCM devices: Direct Stereo, What U Hear, DBpro optical
+// PCM 4/5 and DBpro capture PCM 3/6. Included by cards/z/z_pcm.c.
+//
+// The family engine (PCM 0 and the shared PCM callbacks) lives above this
+// include; the profile data at the bottom attaches it to the ZxR.
 
-#include <linux/bitfield.h>
-#include <linux/interrupt.h>
-#include <linux/sizes.h>
-#include <sound/pcm_params.h>
-
-#define ZXR_CAPTURE_NID		0x07
 #define ZXR_DIRECT_PCM		1
 #define ZXR_OPTICAL_PCM		4
 #define ZXR_PASSTHROUGH_PCM	5
 #define ZXR_OPTICAL_PIN		0x0c
-
-/* A CTHDA BDL entry must not cross a 4 KiB boundary (snd_hda_intel's
- * AZX_DCAPS_4K_BDLE_BOUNDARY), so every entry is at most one page. A period
- * is split into one entry per page segment; only the entry that ends a
- * period carries the completion interrupt, so ALSA still sees one period
- * per period. This makes any frame-aligned period work, not only 4 KiB
- * multiples: the 6-channel 12/24-byte frames no longer force 12 KiB.
- *
- * The range is bounded by the BDL page-split budget: a period is at most
- * one page (4 KiB), the ring is up to 32 periods (128 KiB), and the BDL
- * allows 64 entries (two per period when a boundary falls mid-page). The
- * 256-byte floor is 64 frames of S16 stereo (512 bytes for S32, 768/1536
- * bytes for 6 channels), which covers the 64/128/256-frame ASIO-sized
- * buffers. Periods step by 128 bytes because a BDL entry address must be
- * 128-byte aligned; with the frame size this also keeps every split entry
- * aligned for the DSP slots.
- */
-#define ZXR_BDL_ENTRY_BYTES	SZ_4K
-#define ZXR_PERIOD_BYTES_MIN	256
-#define ZXR_PERIOD_BYTES_STEP	128
-/* One page per period keeps the BDL page-split bounded; large rings come
- * from up to 32 periods, so low latency and 128 KiB buffers both work. */
-#define ZXR_PERIOD_BYTES_MAX	SZ_4K
-#define ZXR_PERIODS_MAX		32
-#define ZXR_BUFFER_BYTES_MAX	(ZXR_PERIODS_MAX * SZ_4K)
-/* Capture periods stay <= one page: a larger arbitrary period can split
- * into many BDL entries and overflow the ring. Low-latency small periods
- * and large buffers (32 periods) both remain available. */
-#define ZXR_CAP_PERIOD_BYTES_MAX SZ_4K
-#define ZXR_CAP_PERIODS_MAX 32
-#define ZXR_CAP_BUFFER_BYTES_MAX (ZXR_CAP_PERIODS_MAX * SZ_4K)
 #define ZXR_RATE_MAX_6CH	96000
 
-/* Windows' 5.1 order: FL FR FC LFE RL RR. Pin 0x10 carries C/LFE and
- * pin 0x11 rear, the reverse of ALSA's default pin order.
- */
-static const struct snd_pcm_chmap_elem zxr_chmaps[] = {
-	{ .channels = 2, .map = { SNDRV_CHMAP_FL, SNDRV_CHMAP_FR } },
-	{ .channels = 6, .map = { SNDRV_CHMAP_FL, SNDRV_CHMAP_FR,
-				  SNDRV_CHMAP_FC, SNDRV_CHMAP_LFE,
-				  SNDRV_CHMAP_RL, SNDRV_CHMAP_RR } },
-	{ }
-};
-
-static const unsigned int zxr_ch_list[] = { 2, 6 };
-static const struct snd_pcm_hw_constraint_list zxr_ch_constraint = {
-	.count = ARRAY_SIZE(zxr_ch_list),
-	.list = zxr_ch_list,
-};
-
-static const struct snd_pcm_hardware zxr_pcm_hardware = {
-	.info = SNDRV_PCM_INFO_MMAP | SNDRV_PCM_INFO_MMAP_VALID |
-		SNDRV_PCM_INFO_INTERLEAVED,
-	.formats = SNDRV_PCM_FMTBIT_S16_LE | SNDRV_PCM_FMTBIT_S32_LE,
-	.subformats = SNDRV_PCM_SUBFMTBIT_MSBITS_24,
-	/* Rates common to the ACM DAC and ADC; open adds their own rates. */
-	.rates = SNDRV_PCM_RATE_44100 | SNDRV_PCM_RATE_48000 |
-		 SNDRV_PCM_RATE_88200 | SNDRV_PCM_RATE_96000,
-	.rate_min = 44100,
-	.rate_max = 96000,
-	.channels_min = 2,
-	.channels_max = 2,
-	.buffer_bytes_max = ZXR_BUFFER_BYTES_MAX,
-	.period_bytes_min = ZXR_PERIOD_BYTES_MIN,
-	.period_bytes_max = ZXR_PERIOD_BYTES_MAX,
-	.periods_min = 2,
-	.periods_max = ZXR_PERIODS_MAX,
-};
-
-static bool zxr_optical_available(struct creative_chip *chip);
-static int zxr_optical_setup(struct creative_chip *chip);
-static void zxr_optical_error_locked(struct creative_chip *chip, int err);
-
-static enum zxr_pcm_path zxr_pcm_path(struct snd_pcm_substream *substream)
-{
-	if (substream->stream == SNDRV_PCM_STREAM_PLAYBACK)
-		return substream->pcm->device == ZXR_OPTICAL_PCM ||
-		       substream->pcm->device == ZXR_PASSTHROUGH_PCM ?
-		       ZXR_PCM_OPTICAL : ZXR_PCM_PLAYBACK;
-	return substream->pcm->device == CREATIVE_XCAP_WUH + 1 ?
-	       ZXR_PCM_WUH : ZXR_PCM_MIC;
-}
-
-static unsigned int zxr_pcm_base(struct creative_chip *chip,
-				 enum zxr_pcm_path path)
-{
-	if (path == ZXR_PCM_OPTICAL)
-		return CREATIVE_OPT_STREAM_BASE;
-	if (path == ZXR_PCM_WUH)
-		return creative_xcaps[CREATIVE_XCAP_WUH].base;
-	return path == ZXR_PCM_MIC ? CREATIVE_CAP_STREAM_BASE :
-	       chip->playback_stream_base;
-}
-
-static u16 *zxr_pcm_configured(struct creative_chip *chip,
-			       enum zxr_pcm_path path)
-{
-	if (path == ZXR_PCM_OPTICAL)
-		return &chip->opt_format;
-	if (path == ZXR_PCM_WUH)
-		return &chip->z.wuh_format;
-	return path == ZXR_PCM_MIC ? &chip->cap_format : &chip->pb_format;
-}
-
-static int zxr_card_ready(struct creative_chip *chip)
-{
-	if (creative_dead(chip) || READ_ONCE(chip->unloading) ||
-	    pci_dev_is_disconnected(chip->pci))
-		return -ENODEV;
-	if (READ_ONCE(chip->suspended) || !READ_ONCE(chip->dsp_done))
-		return -EBUSY;
-	return 0;
-}
-
-static int zxr_pcm_ready(struct creative_chip *chip, enum zxr_pcm_path path)
-{
-	if (path == ZXR_PCM_OPTICAL && !READ_ONCE(chip->zxr.optical_ready))
-		return -ENODEV;
-	return zxr_card_ready(chip);
-}
-
-static void zxr_pcm_format(struct creative_chip *chip, enum zxr_pcm_path path,
-			   u16 format)
-{
-	unsigned long flags;
-
-	spin_lock_irqsave(&chip->z.start_lock, flags);
-	WRITE_ONCE(*zxr_pcm_configured(chip, path), format);
-	spin_unlock_irqrestore(&chip->z.start_lock, flags);
-}
-
-/* 5.1 is limited to 96 kHz; stereo keeps the 192 kHz rate. */
-static int zxr_rule_rate_by_ch(struct snd_pcm_hw_params *params,
-			       struct snd_pcm_hw_rule *rule)
-{
-	struct snd_interval *ch = hw_param_interval(params,
-						    SNDRV_PCM_HW_PARAM_CHANNELS);
-	struct snd_interval *rate = hw_param_interval(params,
-						      SNDRV_PCM_HW_PARAM_RATE);
-	struct snd_interval merge = { .min = 44100, .max = ZXR_RATE_MAX_6CH,
-				      .integer = 1 };
-
-	if (ch->min <= 2)
-		return 0;
-	return snd_interval_refine(rate, &merge);
-}
-
-static int zxr_rule_ch_by_rate(struct snd_pcm_hw_params *params,
-			       struct snd_pcm_hw_rule *rule)
-{
-	struct snd_interval *ch = hw_param_interval(params,
-						    SNDRV_PCM_HW_PARAM_CHANNELS);
-	struct snd_interval *rate = hw_param_interval(params,
-						      SNDRV_PCM_HW_PARAM_RATE);
-	struct snd_interval stereo = { .min = 2, .max = 2, .integer = 1 };
-
-	if (rate->min <= ZXR_RATE_MAX_6CH)
-		return 0;
-	return snd_interval_refine(ch, &stereo);
-}
-
-static int zxr_pcm_open(struct snd_pcm_substream *substream)
-{
-	struct creative_chip *chip = snd_pcm_substream_chip(substream);
-	struct snd_pcm_runtime *runtime = substream->runtime;
-	struct snd_pcm_hardware *hw = &runtime->hw;
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
-	int err;
-
-	err = zxr_card_ready(chip);
-	if (err)
-		return err;
-	*hw = zxr_pcm_hardware;
-	if (substream->stream == SNDRV_PCM_STREAM_CAPTURE) {
-		hw->periods_max = ZXR_CAP_PERIODS_MAX;
-		hw->buffer_bytes_max = ZXR_CAP_BUFFER_BYTES_MAX;
-		hw->period_bytes_max = ZXR_CAP_PERIOD_BYTES_MAX;
-	}
-	switch (path) {
-	case ZXR_PCM_OPTICAL:
-		if (substream->pcm->device == ZXR_PASSTHROUGH_PCM)
-			hw->formats = SNDRV_PCM_FMTBIT_S16_LE;
-		break;
-	case ZXR_PCM_PLAYBACK: /* DACs 0x02 and 0x06 both report 0x000a05e0 */
-		hw->rates |= SNDRV_PCM_RATE_192000;
-		hw->rate_max = 192000;
-		if (substream->pcm->device == 0) {
-			/* Processed PCM 0: stereo or 5.1 through the DSP. */
-			hw->channels_max = 6;
-			err = snd_pcm_hw_constraint_list(runtime, 0,
-					SNDRV_PCM_HW_PARAM_CHANNELS,
-					&zxr_ch_constraint);
-			if (err < 0)
-				return err;
-			err = snd_pcm_hw_rule_add(runtime, 0,
-					SNDRV_PCM_HW_PARAM_RATE,
-					zxr_rule_rate_by_ch, NULL,
-					SNDRV_PCM_HW_PARAM_CHANNELS, -1);
-			if (err < 0)
-				return err;
-			err = snd_pcm_hw_rule_add(runtime, 0,
-					SNDRV_PCM_HW_PARAM_CHANNELS,
-					zxr_rule_ch_by_rate, NULL,
-					SNDRV_PCM_HW_PARAM_RATE, -1);
-			if (err < 0)
-				return err;
-		}
-		break;
-	case ZXR_PCM_MIC: /* ADC 0x07: PCM capability 0x000a01e4 */
-		hw->rates |= SNDRV_PCM_RATE_16000;
-		hw->rate_min = 16000;
-		break;
-	case ZXR_PCM_WUH:
-		hw->formats = SNDRV_PCM_FMTBIT_S32_LE;
-		hw->rates = SNDRV_PCM_RATE_48000;
-		hw->rate_min = 48000;
-		hw->rate_max = 48000;
-		/* Windows reconfigures this capture endpoint to 48 kHz / 6 ch
-		 * while its software encoder runs. The DSP's What U Hear tap
-		 * feeds ADC 0x0a with the speaker mix, so expose 2 or 6
-		 * channels (Windows order FL FR FC LFE RL RR). Two channels
-		 * keep the existing stereo apps unchanged.
-		 */
-		hw->channels_max = 6;
-		err = snd_pcm_hw_constraint_list(runtime, 0,
-				SNDRV_PCM_HW_PARAM_CHANNELS,
-				&zxr_ch_constraint);
-		if (err < 0)
-			return err;
-		/* Period range/step come from the generic BDL constraints
-		 * below; a 6-channel S32 frame is 24 bytes and the 128-byte
-		 * step keeps every period frame-aligned. */
-		break;
-	default:
-		return -EINVAL;
-	}
-	/* snd_pcm_hw_constraint_integer() returns >0 when it changed the
-	 * interval, 0 when it was already satisfied, and <0 on error; the
-	 * msbits helper returns 0 or <0. Only a negative value is an error.
-	 * Returning the positive value aborted open() before
-	 * playback_substream was set, so the IRQ handler never called
-	 * snd_pcm_period_elapsed() and every write/drain timed out (~one
-	 * buffer) with -EIO.
-	 */
-	err = snd_pcm_hw_constraint_msbits(runtime, 0, 32, 24);
-	if (err < 0)
-		return err;
-	err = snd_pcm_hw_constraint_integer(runtime, SNDRV_PCM_HW_PARAM_PERIODS);
-	if (err < 0)
-		return err;
-	/* BDL entry addresses are 128-byte aligned; a period and the ring
-	 * built from it must keep that alignment at every entry start. */
-	err = snd_pcm_hw_constraint_step(runtime, 0,
-					SNDRV_PCM_HW_PARAM_PERIOD_BYTES,
-					ZXR_PERIOD_BYTES_STEP);
-	if (err < 0)
-		return err;
-	err = snd_pcm_hw_constraint_step(runtime, 0,
-					SNDRV_PCM_HW_PARAM_BUFFER_BYTES,
-					ZXR_PERIOD_BYTES_STEP);
-	if (err < 0)
-		return err;
-	err = 0;
-	if (path == ZXR_PCM_OPTICAL) {
-		mutex_lock(&chip->z.mutex);
-		/* PCM 4 and PCM 5 share one DMA descriptor and converter. */
-		err = zxr_card_ready(chip);
-		if (!err && !zxr_optical_available(chip))
-			err = -ENODEV;
-		if (!err && chip->opt_substream)
-			err = -EBUSY;
-		if (!err)
-			WRITE_ONCE(chip->opt_substream, substream);
-		mutex_unlock(&chip->z.mutex);
-	} else if (path == ZXR_PCM_WUH) {
-		WRITE_ONCE(chip->xcap[CREATIVE_XCAP_WUH].substream, substream);
-	} else if (path == ZXR_PCM_MIC) {
-		mutex_lock(&chip->z.mutex);
-		WRITE_ONCE(chip->capture_substream, substream);
-		mutex_unlock(&chip->z.mutex);
-	} else {
-		mutex_lock(&chip->z.mutex);
-		/* The two playback PCMs share one hardware stream and BDL. */
-		if (chip->playback_substream)
-			err = -EBUSY;
-		else
-			WRITE_ONCE(chip->playback_substream, substream);
-		mutex_unlock(&chip->z.mutex);
-	}
-	return err;
-}
-
-static int zxr_pcm_close(struct snd_pcm_substream *substream)
-{
-	struct creative_chip *chip = snd_pcm_substream_chip(substream);
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
-
-	if (path == ZXR_PCM_OPTICAL) {
-		mutex_lock(&chip->z.mutex);
-		if (chip->opt_substream == substream) {
-			WRITE_ONCE(chip->opt_substream, NULL);
-			if (chip->z.irq_registered)
-				synchronize_irq(chip->pci->irq);
-		}
-		mutex_unlock(&chip->z.mutex);
-	} else if (path == ZXR_PCM_WUH) {
-		WRITE_ONCE(chip->xcap[CREATIVE_XCAP_WUH].substream, NULL);
-		/* Wait for an IRQ that still holds the previous substream. */
-		if (chip->z.irq_registered)
-			synchronize_irq(chip->pci->irq);
-	} else if (path == ZXR_PCM_MIC) {
-		mutex_lock(&chip->z.mutex);
-		WRITE_ONCE(chip->capture_substream, NULL);
-		mutex_unlock(&chip->z.mutex);
-		/* The hardware monitor outlives a recording: keep its loopbacks
-		 * applied if it is on. */
-		creative_zxr_monitor_sync(chip);
-	} else {
-		mutex_lock(&chip->z.mutex);
-		if (!zxr_pcm_ready(chip, path))
-			creative_zxr_unbind_playback(chip);
-		if (chip->z.reneg_runtime == substream->runtime)
-			chip->z.reneg_runtime = NULL;
-		WRITE_ONCE(chip->playback_substream, NULL);
-		mutex_unlock(&chip->z.mutex);
-	}
-	return 0;
-}
-
-static bool zxr_stop_sd(struct creative_chip *chip, unsigned int base)
-{
-	u32 ctl;
-
-	/* An unreadable descriptor must not be written back as a command. */
-	ctl = readl(chip->hda_regs + base + AZX_REG_SD_CTL);
-	if (ctl == U32_MAX)
-		ctl = readl(chip->hda_regs + base + AZX_REG_SD_CTL);
-	if (ctl == U32_MAX)
-		return false;
-	if (!(ctl & SD_CTL_DMA_START))
-		return true;
-	creative_sd_clear_run(chip, base, ctl);
-	return creative_sd_wait_stopped(chip, base, "after ZxR PCM stop");
-}
-
-int creative_zxr_stop_playback(struct creative_chip *chip, bool reprepare)
-{
-	struct snd_pcm_substream *substream = READ_ONCE(chip->playback_substream);
-	struct snd_pcm_runtime *runtime;
-
-	lockdep_assert_held(&chip->z.mutex);
-	/* The caller has blocked START. ALSA may already be in XRUN. */
-	if (reprepare && substream) {
-		snd_pcm_stream_lock_irq(substream);
-		/* PREPARED streams also need a new binding after a DAC change. */
-		runtime = substream->runtime;
-		if (runtime && (snd_pcm_running(substream) ||
-				runtime->state == SNDRV_PCM_STATE_PREPARED))
-			snd_pcm_stop(substream, SNDRV_PCM_STATE_XRUN);
-		snd_pcm_stream_unlock_irq(substream);
-	} else if (substream) {
-		snd_pcm_stop_xrun(substream);
-	}
-	if (reprepare)
-		zxr_pcm_format(chip, ZXR_PCM_PLAYBACK, 0);
-	if (creative_dead(chip))
-		return -ENODEV;
-	if (!zxr_stop_sd(chip, chip->playback_stream_base)) {
-		dev_warn_ratelimited(chip->dev, "ZxR: PCM stop failed at base %#x\n",
-				     chip->playback_stream_base);
-		return creative_gone(chip, "ZxR playback stop") ? -ENODEV : -EIO;
-	}
-	return creative_dead(chip) ? -ENODEV : 0;
-}
-
-static int zxr_adc_verb(struct creative_chip *chip, enum zxr_pcm_path path,
-			u16 verb, u16 value)
-{
-	u8 nid = path == ZXR_PCM_MIC ? ZXR_CAPTURE_NID : ZXR_WUH_ADC;
-	u32 reply;
-	int err;
-
-	err = creative_corb_send_verb_sync(chip,
-			creative_verb(1, nid, verb, value), &reply);
-	return err ?: (reply == U32_MAX ? -EIO : 0);
-}
-
-static int zxr_pcm_fence(struct creative_chip *chip, unsigned int base)
-{
-	unsigned long flags;
-
-	if (chip->z.in_reset || pci_dev_is_disconnected(chip->pci))
-		return 0;
-	if (chip->pci->current_state == PCI_D3hot || chip->pci->current_state == PCI_D3cold)
-		return -ETIMEDOUT;
-	if (READ_ONCE(chip->card_gone) || zxr_stop_sd(chip, base))
-		return 0;
-	spin_lock_irqsave(&chip->z.start_lock, flags);
-	WRITE_ONCE(chip->card_hung, true);
-	spin_unlock_irqrestore(&chip->z.start_lock, flags);
-	pci_clear_master(chip->pci);
-	dev_err(chip->dev, "ZxR: SD %#x did not stop; bus mastering disabled\n",
-		base);
-	/* A confirmed controller reset fences all stream descriptors. */
-	return creative_zxr_hold_reset(chip) ?: -EIO;
-}
-
-/* Keep both allocations across close and snd_card_free until reset or
- * PCI disconnect confirms DMA cannot resume on this descriptor.
- */
-static void zxr_retain_dma(struct creative_chip *chip, struct snd_pcm_substream *s,
-			   enum zxr_pcm_path path)
-{
-	struct zxr_retained_dma *held = &chip->z.retained[path];
-	struct snd_dma_buffer *audio = s->runtime->dma_buffer_p;
-	struct creative_xcap_state *wuh = &chip->xcap[CREATIVE_XCAP_WUH];
-
-	if (path == ZXR_PCM_OPTICAL) {
-		held->bdl = chip->opt_bdl_raw;
-		held->addr = chip->opt_bdl_dma;
-		held->size = chip->opt_bdl_size;
-		chip->opt_bdl_raw = NULL;
-		chip->opt_bdl = NULL;
-	} else if (path == ZXR_PCM_PLAYBACK) {
-		held->bdl = chip->playback_bdl_raw;
-		held->addr = chip->playback_bdl_dma;
-		held->size = chip->playback_bdl_size;
-		chip->playback_bdl_raw = NULL;
-		chip->playback_bdl = NULL;
-	} else if (path == ZXR_PCM_MIC) {
-		held->bdl = chip->cap_bdl_raw;
-		held->addr = chip->cap_bdl_dma;
-		held->size = chip->cap_bdl_size;
-		chip->cap_bdl_raw = NULL;
-		chip->cap_bdl = NULL;
-	} else {
-		held->bdl = wuh->bdl_raw;
-		held->addr = wuh->bdl_dma;
-		held->size = wuh->bdl_size;
-		wuh->bdl_raw = NULL;
-		wuh->bdl = NULL;
-	}
-	if (audio) {
-		held->audio = *audio;
-		snd_pcm_set_runtime_buffer(s, NULL);
-		/* Hand ownership, including the allocation charge, out of ALSA. */
-		mutex_lock(&s->pcm->card->memory_mutex);
-		s->pcm->card->total_pcm_alloc_bytes -= audio->bytes;
-		mutex_unlock(&s->pcm->card->memory_mutex);
-		if (audio == &s->dma_buffer) {
-			audio->area = NULL;
-			audio->bytes = 0;
-		} else {
-			kfree(audio);
-		}
-	}
-	dev_err(chip->dev, "ZxR: retaining PCM %u DMA buffers until controller reset\n",
-		s->pcm->device);
-}
-
-void creative_zxr_release_dma(struct creative_chip *chip)
-{
-	unsigned int i;
-
-	lockdep_assert_held(&chip->z.mutex);
-	for (i = 0; i < ARRAY_SIZE(chip->z.retained); i++) {
-		struct zxr_retained_dma *held = &chip->z.retained[i];
-
-		if (held->audio.area)
-			snd_dma_free_pages(&held->audio);
-		if (held->bdl)
-			dma_free_coherent(chip->dev, held->size, held->bdl, held->addr);
-		memset(held, 0, sizeof(*held));
-	}
-}
-
-static void zxr_pcm_free_bdl(struct creative_chip *chip, enum zxr_pcm_path path)
-{
-	if (path == ZXR_PCM_OPTICAL) {
-		if (chip->opt_bdl_raw)
-			dma_free_coherent(chip->dev, chip->opt_bdl_size,
-					  chip->opt_bdl_raw, chip->opt_bdl_dma);
-		chip->opt_bdl_raw = NULL;
-		chip->opt_bdl = NULL;
-	} else if (path == ZXR_PCM_WUH) {
-		creative_xcap_bdl_free(chip, CREATIVE_XCAP_WUH);
-	} else if (path == ZXR_PCM_MIC) {
-		creative_cap_bdl_free(chip);
-	} else if (chip->playback_bdl_raw) {
-		dma_free_coherent(chip->dev, chip->playback_bdl_size,
-				  chip->playback_bdl_raw, chip->playback_bdl_dma);
-		chip->playback_bdl_raw = NULL;
-		chip->playback_bdl = NULL;
-	}
-}
-
-static __le32 *zxr_pcm_bdl(struct creative_chip *chip, enum zxr_pcm_path path,
-			    dma_addr_t *dma)
-{
-	if (path == ZXR_PCM_OPTICAL) {
-		*dma = ALIGN(chip->opt_bdl_dma, 128);
-		return chip->opt_bdl;
-	}
-	if (path == ZXR_PCM_WUH) {
-		*dma = ALIGN(chip->xcap[CREATIVE_XCAP_WUH].bdl_dma, 128);
-		return chip->xcap[CREATIVE_XCAP_WUH].bdl;
-	}
-	if (path == ZXR_PCM_MIC) {
-		*dma = ALIGN(chip->cap_bdl_dma, 128);
-		return chip->cap_bdl;
-	}
-	*dma = chip->playback_bdl_dma;
-	return chip->playback_bdl;
-}
-
-/*
- * Fill a period layout into a BDL. A CTHDA entry stops at a 4 KiB page
- * boundary, so a period that starts or ends inside a page uses more than
- * one entry; the entry that ends the period gets the completion interrupt.
- * Returns the entry count, or -EINVAL if it would exceed max_entries.
- * bdl == NULL only counts the entries.
- */
-int creative_zxr_bdl_fill(__le32 *bdl, unsigned int period,
-			  unsigned int periods, dma_addr_t addr,
-			  unsigned int max_entries)
-{
-	unsigned int entries = 0, i;
-
-	for (i = 0; i < periods; i++) {
-		unsigned int left = period;
-
-		while (left) {
-			unsigned int chunk = min_t(unsigned int, left,
-					ZXR_BDL_ENTRY_BYTES -
-					(addr & (ZXR_BDL_ENTRY_BYTES - 1)));
-
-			if (entries >= max_entries)
-				return -EINVAL;
-			if (bdl) {
-				*bdl++ = cpu_to_le32(lower_32_bits(addr));
-				*bdl++ = cpu_to_le32(upper_32_bits(addr));
-				*bdl++ = cpu_to_le32(chunk);
-				*bdl++ = cpu_to_le32(chunk == left);
-			}
-			addr += chunk;
-			left -= chunk;
-			entries++;
-		}
-	}
-	return entries;
-}
-
-static unsigned int zxr_bdl_entries(unsigned int period, unsigned int periods,
-				    dma_addr_t addr, unsigned int max_entries)
-{
-	int entries = creative_zxr_bdl_fill(NULL, period, periods, addr,
-					    max_entries);
-
-	return entries < 0 ? max_entries + 1 : entries;
-}
-
-static unsigned int zxr_bdl_max(struct snd_pcm_substream *substream)
-{
-	return substream->stream == SNDRV_PCM_STREAM_PLAYBACK ?
-	       CREATIVE_PCM_BDL_MAX : CREATIVE_CAP_BDL_MAX;
-}
-
-static int zxr_pcm_hw_params(struct snd_pcm_substream *substream,
-			     struct snd_pcm_hw_params *params)
-{
-	struct creative_chip *chip = snd_pcm_substream_chip(substream);
-	struct snd_pcm_runtime *runtime = substream->runtime;
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
-	unsigned int base = zxr_pcm_base(chip, path);
-	unsigned int period = params_period_bytes(params);
-	unsigned int periods = params_periods(params);
-	unsigned int bytes = params_buffer_bytes(params);
-	unsigned int bdl_max = zxr_bdl_max(substream);
-	int err;
-
-	mutex_lock(&chip->z.mutex);
-	zxr_pcm_format(chip, path, 0);
-	err = zxr_card_ready(chip);
-	if (!err && (!period || !periods || period < ZXR_PERIOD_BYTES_MIN))
-		err = -EINVAL;
-	if (!err && bytes != period * periods)
-		err = -EINVAL;
-	/* The ring is page-aligned (checked below), so counting from offset
-	 * zero matches the address prepare() will use. */
-	if (!err && zxr_bdl_entries(period, periods, 0, bdl_max) > bdl_max)
-		err = -EINVAL;
-	if (!err && path == ZXR_PCM_OPTICAL && !zxr_optical_available(chip))
-		err = -ENODEV;
-	if (!err && chip->z.retained[path].bdl)
-		err = -EBUSY;
-	/* Direct Stereo bypasses the DSP and its 5.1 route, so only a stereo
-	 * stream can run on it. Reject a wider stream before any hardware or
-	 * DMA state is touched. prepare() repeats the check because Output
-	 * Select can change between hw_params and prepare.
-	 */
-	if (!err && path == ZXR_PCM_PLAYBACK &&
-	    chip->z.output == ZXR_DIRECT && params_channels(params) != 2)
-		err = -EINVAL;
-
-	err = err ?: zxr_pcm_fence(chip, base);
-	if (err)
-		goto out;
-	/* Allocate a padded ring for Direct and optical. Their common
-	 * hw_params helpers then set the negotiated logical byte size.
-	 */
-	if (path == ZXR_PCM_OPTICAL ||
-	    (path == ZXR_PCM_PLAYBACK && substream->pcm->device == ZXR_DIRECT_PCM)) {
-		err = snd_pcm_lib_malloc_pages(substream,
-					       creative_dma_size(chip, params_buffer_bytes(params)));
-		if (err < 0)
-			goto out;
-	}
-	if (path == ZXR_PCM_OPTICAL) {
-		zxr_pcm_free_bdl(chip, path);
-		err = creative_opt_hw_params(substream, params);
-	} else if (path == ZXR_PCM_WUH) {
-		err = creative_xcap_hw_params(substream, params);
-	} else if (path == ZXR_PCM_MIC) {
-		err = creative_cap_hw_params(substream, params);
-	} else {
-		err = creative_pcm_hw_params(substream, params);
-	}
-	if (!err && (!IS_ALIGNED(runtime->dma_addr, ZXR_BDL_ENTRY_BYTES) ||
-		     runtime->dma_buffer_p->bytes <
-		     creative_dma_size(chip, params_buffer_bytes(params)))) {
-		zxr_pcm_free_bdl(chip, path);
-		snd_pcm_lib_free_pages(substream);
-		err = -ENOMEM;
-	}
-out:
-	mutex_unlock(&chip->z.mutex);
-	return err;
-}
-
-static int zxr_pcm_hw_free(struct snd_pcm_substream *substream)
-{
-	struct creative_chip *chip = snd_pcm_substream_chip(substream);
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
-	unsigned int base = zxr_pcm_base(chip, path);
-	dma_addr_t bdl_dma;
-	int err = 0;
-
-	mutex_lock(&chip->z.mutex);
-	zxr_pcm_format(chip, path, 0);
-	if (zxr_pcm_bdl(chip, path, &bdl_dma)) {
-		err = zxr_pcm_fence(chip, base);
-		if (err == -ETIMEDOUT)
-			zxr_retain_dma(chip, substream, path);
-		else
-			zxr_pcm_free_bdl(chip, path);
-		if (!err && substream->stream == SNDRV_PCM_STREAM_CAPTURE &&
-		    !zxr_pcm_ready(chip, path) &&
-		    (path != ZXR_PCM_MIC || !chip->z.mic_needs_setup))
-			err = zxr_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0);
-	}
-	if (path == ZXR_PCM_OPTICAL) {
-		mutex_lock(&chip->spdif_mutex);
-		chip->zxr.optical_nonaudio = false;
-		if (!err && !zxr_pcm_ready(chip, path)) {
-			err = creative_spdif_out_apply_locked(chip);
-			if (err)
-				zxr_optical_error_locked(chip, err);
-		}
-		mutex_unlock(&chip->spdif_mutex);
-	}
-	if (!err && path == ZXR_PCM_PLAYBACK && !zxr_pcm_ready(chip, path))
-		err = creative_zxr_unbind_playback(chip);
-	snd_pcm_lib_free_pages(substream);
-	mutex_unlock(&chip->z.mutex);
-	return err;
-}
-
-static int zxr_pcm_prepare(struct snd_pcm_substream *substream)
-{
-	struct creative_chip *chip = snd_pcm_substream_chip(substream);
-	struct snd_pcm_runtime *runtime = substream->runtime;
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
-	unsigned int base = zxr_pcm_base(chip, path);
-	unsigned int tag = path == ZXR_PCM_MIC ? ZXR_CAPTURE_TAG :
-			   chip->playback_stream_tag;
-	unsigned int max_periods = zxr_bdl_max(substream);
-	unsigned int bdl_max = max_periods;
-	unsigned int bytes = snd_pcm_lib_buffer_bytes(substream);
-	unsigned int period = snd_pcm_lib_period_bytes(substream);
-	unsigned int frame = snd_pcm_format_physical_width(runtime->format) / 8 *
-			     runtime->channels;
-	u16 format = creative_stream_format(runtime->channels,
-			runtime->format == SNDRV_PCM_FORMAT_S16_LE ? 16 : 24,
-			runtime->rate);
-	dma_addr_t bdl_dma;
-	__le32 *bdl;
-	unsigned int entries = 0;
-	int err;
-
-	mutex_lock(&chip->z.mutex);
-	zxr_pcm_format(chip, path, 0);
-	err = zxr_card_ready(chip);
-	if (err)
-		goto out;
-	if (path == ZXR_PCM_OPTICAL) {
-		err = zxr_optical_setup(chip);
-		if (err)
-			goto out;
-	}
-	if (path == ZXR_PCM_PLAYBACK) {
-		/* PCM 0 ("ZxR ACM") plays every output: the processed DSP
-		 * route in Headphones and Speakers, and the Direct converter
-		 * when Output Select is Direct Stereo. PCM 1 remains the raw
-		 * ALSA Direct-only interface; while it is selected for a
-		 * processed output, leave START gated (as before).
-		 */
-		if (substream->pcm->device == ZXR_DIRECT_PCM &&
-		    chip->z.output != ZXR_DIRECT)
-			goto out;
-		if (!chip->z.output_valid) {
-			err = -EIO;
-			goto out;
-		}
-		/* Direct Stereo has no DSP mixer, so it is stereo only. */
-		if (chip->z.output == ZXR_DIRECT && runtime->channels != 2) {
-			err = -EINVAL;
-			goto out;
-		}
-		/* Refuse only the stale runtime that was live in Direct; a
-		 * fresh 192 kHz stream on the processed path is unchanged. */
-		if (chip->z.reneg_runtime == runtime &&
-		    chip->z.output != ZXR_DIRECT && runtime->rate > 96000) {
-			chip->z.reneg_runtime = NULL;
-			err = -EINVAL;
-			goto out;
-		}
-	}
-	err = zxr_pcm_fence(chip, base);
-	if (err)
-		goto out;
-
-	bdl = zxr_pcm_bdl(chip, path, &bdl_dma);
-	if (!bdl || !frame || runtime->periods < 2 ||
-	    runtime->periods > max_periods ||
-	    period < ZXR_PERIOD_BYTES_MIN ||
-	    period % frame || period % ZXR_PERIOD_BYTES_STEP ||
-	    bytes != period * runtime->periods ||
-	    zxr_bdl_entries(period, runtime->periods, runtime->dma_addr,
-			    bdl_max) > bdl_max) {
-		err = -EINVAL;
-		goto out;
-	}
-
-	if (path == ZXR_PCM_OPTICAL)
-		tag = CREATIVE_OPT_STREAM_TAG;
-	else if (path == ZXR_PCM_WUH)
-		tag = creative_xcaps[CREATIVE_XCAP_WUH].tag;
-	if (path == ZXR_PCM_MIC) {
-		err = creative_zxr_recover_capture(chip);
-		if (err)
-			goto out;
-	}
-	creative_stream_reset(chip, base);
-	err = creative_zxr_bdl_fill(bdl, period, runtime->periods,
-				    runtime->dma_addr, bdl_max);
-	if (err < 0) {
-		err = -EINVAL;
-		goto out;
-	}
-	entries = err;
-	/* Publish the BDL before handing its address to the controller. */
-	wmb();
-	creative_hda_writel(chip, base + AZX_REG_SD_CTL, tag << 20);
-	creative_hda_writeb(chip, base + AZX_REG_SD_STS, SD_INT_MASK);
-	creative_hda_writel(chip, base + AZX_REG_SD_CBL, bytes);
-	creative_hda_writew(chip, base + AZX_REG_SD_LVI, entries - 1);
-	creative_hda_writew(chip, base + AZX_REG_SD_FORMAT, format);
-	creative_hda_writel(chip, base + AZX_REG_SD_BDLPL, lower_32_bits(bdl_dma));
-	creative_hda_writel(chip, base + AZX_REG_SD_BDLPU, upper_32_bits(bdl_dma));
-	if (path == ZXR_PCM_OPTICAL) {
-		mutex_lock(&chip->spdif_mutex);
-		chip->zxr.optical_nonaudio = substream->pcm->device == ZXR_PASSTHROUGH_PCM;
-		zxr_pcm_format(chip, path, format);
-		err = creative_spdif_out_apply_locked(chip);
-		if (err)
-			zxr_optical_error_locked(chip, err);
-		mutex_unlock(&chip->spdif_mutex);
-	} else if (path == ZXR_PCM_PLAYBACK) {
-		err = creative_zxr_bind_playback(chip, format, tag, runtime->rate);
-	} else {
-		if (path == ZXR_PCM_WUH)
-			err = creative_zxr_prepare_wuh(chip);
-		err = err ?: zxr_adc_verb(chip, path, AC_VERB_SET_STREAM_FORMAT, format);
-		err = err ?: zxr_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID,
-					 tag << 4);
-	}
-	if (!err && path == ZXR_PCM_MIC) {
-		err = creative_zxr_prepare_capture(chip, tag << 4);
-		if (err && zxr_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0))
-			dev_warn_ratelimited(chip->dev,
-					     "ZxR: capture ADC detach failed\n");
-	}
-	if (err && path == ZXR_PCM_WUH &&
-	    zxr_adc_verb(chip, path, AC_VERB_SET_CHANNEL_STREAMID, 0))
-		dev_warn_ratelimited(chip->dev, "ZxR: What U Hear ADC detach failed\n");
-	if (!err && path != ZXR_PCM_OPTICAL)
-		zxr_pcm_format(chip, path, format);
-	/* Speaker Config follows a stream that is still playing 1.5 s later,
-	 * as on the AE-9: PipeWire probes profiles at login, so a short-lived
-	 * 6-channel open must not flip the DSP.
-	 */
-	if (!err && path == ZXR_PCM_PLAYBACK && chip->z.output != ZXR_DIRECT) {
-		chip->spk_follow_ch = runtime->channels;
-		mod_delayed_work(chip->wq, &chip->spk_follow_work,
-				 msecs_to_jiffies(1500));
-	}
-out:
-	mutex_unlock(&chip->z.mutex);
-	return err;
-}
-
-static int zxr_pcm_trigger(struct snd_pcm_substream *substream, int cmd)
-{
-	struct creative_chip *chip = snd_pcm_substream_chip(substream);
-	enum zxr_pcm_path path = zxr_pcm_path(substream);
-	unsigned int base = zxr_pcm_base(chip, path);
-	u16 *configured = zxr_pcm_configured(chip, path);
-	unsigned long flags;
-	int err;
-
-	switch (cmd) {
-	case SNDRV_PCM_TRIGGER_START:
-		spin_lock_irqsave(&chip->z.start_lock, flags);
-		err = zxr_pcm_ready(chip, path);
-		if (!err) {
-			if (READ_ONCE(*configured) &&
-			    (path != ZXR_PCM_PLAYBACK || chip->z.output_valid) &&
-			    (path != ZXR_PCM_MIC || chip->z.infx_valid))
-				creative_stream_start(chip, base);
-			else
-				err = -EPIPE;
-		}
-		spin_unlock_irqrestore(&chip->z.start_lock, flags);
-		return err;
-	case SNDRV_PCM_TRIGGER_STOP:
-	case SNDRV_PCM_TRIGGER_SUSPEND:
-		if (!READ_ONCE(chip->suspended) && !READ_ONCE(chip->card_gone) &&
-		    !zxr_stop_sd(chip, base)) {
-			dev_warn_ratelimited(chip->dev, "ZxR: SD %#x STOP unconfirmed\n", base);
-			return -EIO;
-		}
-		return 0;
-	default:
-		return -EINVAL;
-	}
-}
-
-static snd_pcm_uframes_t zxr_pcm_pointer(struct snd_pcm_substream *substream)
-{
-	struct creative_chip *chip = snd_pcm_substream_chip(substream);
-	unsigned int base = zxr_pcm_base(chip, zxr_pcm_path(substream));
-	unsigned int pos;
-
-	if (creative_dead(chip))
-		return SNDRV_PCM_POS_XRUN;
-	pos = creative_hda_readl(chip, base + AZX_REG_SD_LPIB);
-	if (pos >= snd_pcm_lib_buffer_bytes(substream))
-		return 0;
-	return bytes_to_frames(substream->runtime, pos);
-}
-
-static const struct snd_pcm_ops zxr_pcm_ops = {
-	.open = zxr_pcm_open,
-	.close = zxr_pcm_close,
-	.hw_params = zxr_pcm_hw_params,
-	.hw_free = zxr_pcm_hw_free,
-	.prepare = zxr_pcm_prepare,
-	.trigger = zxr_pcm_trigger,
-	.pointer = zxr_pcm_pointer,
-};
-
-static void zxr_wuh_pcm_free(struct snd_pcm *pcm)
-{
-	struct creative_chip *chip = pcm->private_data;
-
-	WRITE_ONCE(chip->z.wuh_pcm, NULL);
-	creative_xcap_pcm_free(pcm);
-}
-
-static void zxr_wuh_pcm_init(struct creative_chip *chip)
-{
-	size_t buffer = creative_dma_size(chip, ZXR_CAP_BUFFER_BYTES_MAX);
-	struct snd_pcm *pcm;
-	int err;
-
-	/* The first output descriptor follows all HDA input descriptors. */
-	if (chip->playback_stream_base <= creative_xcaps[CREATIVE_XCAP_WUH].base) {
-		dev_warn(chip->dev, "ZxR: no input descriptor for What U Hear\n");
-		return;
-	}
-	err = snd_pcm_new(chip->card, "ZxR What U Hear", CREATIVE_XCAP_WUH + 1, 0, 1, &pcm);
-	if (err) {
-		dev_warn(chip->dev, "ZxR: What U Hear PCM unavailable (%d)\n", err);
-		return;
-	}
-	strscpy(pcm->name, "ZxR What U Hear", sizeof(pcm->name));
-	pcm->private_data = chip;
-	pcm->private_free = zxr_wuh_pcm_free;
-	creative_pcm_track(chip, pcm);
-	snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_CAPTURE, &zxr_pcm_ops);
-	err = snd_pcm_add_chmap_ctls(pcm, SNDRV_PCM_STREAM_CAPTURE,
-				     zxr_chmaps, 6, 0, NULL);
-	if (err < 0)
-		dev_warn(chip->dev,
-			 "ZxR: What U Hear channel map unavailable (%d)\n",
-			 err);
-	snd_pcm_lib_preallocate_pages_for_all(pcm, SNDRV_DMA_TYPE_DEV, chip->dev,
-					     buffer, buffer);
-	WRITE_ONCE(chip->z.wuh_pcm, pcm);
-	dev_info(chip->dev, "ZxR: PCM 2 is What U Hear (48 kHz stereo or 5.1)\n");
-}
-
 static bool zxr_optical_available(struct creative_chip *chip)
 {
 	u16 gcap;
@@ -1000,13 +78,14 @@ static void zxr_dbpro_capture_init(struct creative_chip *chip)
 
 static void zxr_optical_pcm_init(struct creative_chip *chip, size_t buffer)
 {
+	const struct z_pcm_profile *p = z_pcm_profile(chip);
 	struct snd_pcm *pcm;
 	int err;
 
 	if (!zxr_optical_available(chip))
 		return;
-	err = snd_pcm_new(chip->card, "Sound Blaster ZxR DBpro Optical Out", ZXR_OPTICAL_PCM,
-			  1, 0, &pcm);
+	err = snd_pcm_new(chip->card, "Sound Blaster ZxR DBpro Optical Out",
+			  p->optical_out_pcm, 1, 0, &pcm);
 	if (!err) {
 		err = creative_opt_iec958_new(chip, pcm->device);
 		if (err)
@@ -1023,8 +102,9 @@ static void zxr_optical_pcm_init(struct creative_chip *chip, size_t buffer)
 					      chip->dev, buffer, buffer);
 	creative_pcm_track(chip, pcm);
 
-	err = snd_pcm_new(chip->card, "Sound Blaster ZxR DBpro Optical Passthrough", ZXR_PASSTHROUGH_PCM,
-			  1, 0, &pcm);
+	err = snd_pcm_new(chip->card,
+			  "Sound Blaster ZxR DBpro Optical Passthrough",
+			  p->passthrough_pcm, 1, 0, &pcm);
 	if (err) {
 		dev_warn(chip->dev, "ZxR: optical passthrough PCM unavailable (%d)\n", err);
 		return;
@@ -1041,45 +121,42 @@ static void zxr_optical_pcm_init(struct creative_chip *chip, size_t buffer)
 		dev_warn(chip->dev, "ZxR: optical controls not added (%d)\n", err);
 }
 
-int creative_zxr_pcm_init(struct creative_chip *chip)
+
+static int zxr_pcm_add_devices(struct creative_chip *chip)
 {
+	const struct z_pcm_profile *p = z_pcm_profile(chip);
 	size_t buffer = creative_dma_size(chip, CREATIVE_PCM_BDL_MAX * ZXR_BDL_ENTRY_BYTES);
 	struct snd_pcm *pcm;
 	int err;
 
-	err = snd_pcm_new(chip->card, "ZxR ACM", 0, 1, 1, &pcm);
-	if (err)
-		return err;
-	strscpy(pcm->name, "ZxR ACM", sizeof(pcm->name));
-	pcm->private_data = chip;
-	pcm->private_free = creative_pcm_free;
-	creative_pcm_track(chip, pcm);
-	snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_PLAYBACK, &zxr_pcm_ops);
-	snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_CAPTURE, &zxr_pcm_ops);
-	snd_pcm_lib_preallocate_pages_for_all(pcm, SNDRV_DMA_TYPE_DEV, chip->dev,
-					     buffer, buffer);
-	err = snd_pcm_add_chmap_ctls(pcm, SNDRV_PCM_STREAM_PLAYBACK,
-				     zxr_chmaps, 6, 0, NULL);
-	if (err < 0)
-		dev_warn(chip->dev, "ZxR: playback channel map unavailable (%d)\n",
-			 err);
-	chip->pcm = pcm;
-	err = snd_pcm_new(chip->card, "ZxR Direct Stereo", ZXR_DIRECT_PCM, 1, 0,
-			  &pcm);
-	if (err)
-		return err;
-	strscpy(pcm->name, "ZxR Direct Stereo", sizeof(pcm->name));
-	pcm->private_data = chip;
-	creative_pcm_track(chip, pcm);
-	snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_PLAYBACK, &zxr_pcm_ops);
-	snd_pcm_lib_preallocate_pages_for_all(pcm, SNDRV_DMA_TYPE_DEV, chip->dev,
-					     0, buffer);
-	zxr_wuh_pcm_init(chip);
+	if (p->direct_pcm != 0xff) {
+		err = snd_pcm_new(chip->card, "ZxR Direct Stereo",
+				  p->direct_pcm, 1, 0, &pcm);
+		if (err)
+			return err;
+		strscpy(pcm->name, "ZxR Direct Stereo", sizeof(pcm->name));
+		pcm->private_data = chip;
+		creative_pcm_track(chip, pcm);
+		snd_pcm_set_ops(pcm, SNDRV_PCM_STREAM_PLAYBACK, &zxr_pcm_ops);
+		snd_pcm_lib_preallocate_pages_for_all(pcm, SNDRV_DMA_TYPE_DEV,
+						      chip->dev, 0, buffer);
+	}
+	if (p->wuh_pcm != 0xff)
+		zxr_wuh_pcm_init(chip);
 	zxr_optical_pcm_init(chip, buffer);
 	zxr_dbpro_capture_init(chip);
 	return 0;
 }
 
+int creative_zxr_pcm_init(struct creative_chip *chip)
+{
+	int err = z_pcm_init_base(chip);
+
+	if (err)
+		return err;
+	return zxr_pcm_add_devices(chip);
+}
+
 static int zxr_optical_clear_locked(struct creative_chip *chip)
 {
 	int pin_err, detach_err, mode_err;
@@ -1206,3 +283,24 @@ const struct creative_xcap *creative_zxr_xcap_desc(unsigned int i)
 {
 	return &zxr_xcaps[i - ZXR_XCAP_OPTICAL_IN];
 }
+
+
+const struct z_pcm_profile zxr_pcm_profile = {
+	.direct_pcm = ZXR_DIRECT_PCM,
+	.optical_in_pcm = ZXR_OPTICAL_IN_PCM,
+	.optical_out_pcm = ZXR_OPTICAL_PCM,
+	.passthrough_pcm = ZXR_PASSTHROUGH_PCM,
+	.wuh_pcm = CREATIVE_XCAP_WUH + 1,
+	.pcm0_channels = 6,
+	.rate_max = 192000,
+	.rate_max_6ch = ZXR_RATE_MAX_6CH,
+	.rates = SNDRV_PCM_RATE_44100 | SNDRV_PCM_RATE_48000 |
+		 SNDRV_PCM_RATE_88200 | SNDRV_PCM_RATE_96000,
+	.pcm0_capture = true,
+	.main_optical = false,
+	.wuh_6ch = true,
+	.tag = "ZxR",
+	.pcm0_name = "ZxR ACM",
+	.wuh_name = "ZxR What U Hear",
+	.xcap_desc = creative_zxr_xcap_desc,
+};
```

## 4. ZxR acceptance gate

C5 is not complete until the unchanged ZxR behavior is checked on hardware.
Expected PCM map after C5:

| PCM | Name | Streams | Rates/channels |
|---|---|---|---|
| 0 | `ZxR ACM` | playback + capture | 44.1/48/88.2/96/192; 2 or 6 ch; 6 ch capped at 96 kHz |
| 1 | `ZxR Direct Stereo` | playback | stereo, 44.1–192 |
| 2 | `ZxR What U Hear` | capture | 48 kHz, 2 or 6 ch |
| 3 | `Sound Blaster ZxR DBpro Optical In` | capture | 44.1–96 |
| 4 | `Sound Blaster ZxR DBpro Optical Out` | playback | 44.1–96 |
| 5 | `Sound Blaster ZxR DBpro Optical Passthrough` | playback | 48 kHz S16 |
| 6 | `Sound Blaster ZxR DBpro Rear RCA In` | capture | 44.1–96 |

Run:

```sh
make -j4
sudo make -C /lib/modules/$(uname -r)/build M=$PWD modules_install
sudo modprobe -r snd-hda-codec-creative 2>/dev/null
sudo modprobe snd-hda-codec-creative
tests/zxr-acceptance.sh --with-hardware --release-pipewire
cd ../sbc && python3 -m unittest discover -s tests -q
cd ../audiomon && python3 -m unittest discover -s tests -q
```

Acceptance:

- Build clean; no new `WARNING`/`BUG`/oops.
- `aplay -l` and `/proc/asound/cards` show the same seven ZxR PCMs and
  names as before C5.
- PCM 0 at 44.1/48/88.2/96/192; 6 ch at 48/96; 192 kHz is stereo-only.
- Direct PCM 1 exit test; DBpro PCM 3/4/5/6 tests
  (`tests/zxr-v8-dbpro-rates.sh`, `tests/zxr-v3-wuh.sh`).
- No BDL leak (`debugfs state`, `bdl_leaks`); `amixer -c ZxR scontrols`
  unchanged.
- Baseline from `9b484f9`: **288 PASS**, SBC 612, AudioMon 149.

Z/Zx/Z SE must still be refused by the root probe (C8a opt-in only opens
Z SE, not Z/Zx) and must not reach these PCM paths.

## 5. Rollback

C5 is one commit. Either:

```sh
git revert <c5-commit>
make -j4
```

or, before committing:

```sh
git apply -R /tmp/04h-c5.patch
make -j4
```

The rollback restores the single `cards/z/zxr/zxr_pcm.c` include and the
old `creative_zxr_pcm_init()`; there is no persistent state, firmware or
udev change. Close any open stream before reloading. If the card is stuck
after a failed test, power-cycle; no QEMU recovery is required.

## 6. Test ladder after C5

1. Apply-check and build as in §3.
2. Load on the ZxR; confirm the seven PCMs and names in §4.
3. Run the ZxR acceptance suite and the SBC/AudioMon baselines.
4. Reload the module 10 times; no `-ENOMEM`, firmware timeout, BDL leak or
   oops.
5. Suspend/resume 5 times; PCM 0 and DBpro streams reopen normally.
6. Only after this gate: add the Z/Zx card add hook and test the Z SE PCM 0
   path from C8.

## 7. Unknowns / blockers

- C5 creates no Z optical/DBpro devices. The default profile carries PCM
  3/4 (and WUH 2) for the later Z map, but the Z SE main-optical path is
  unmeasured; do not enable it before the first Z SE probe.
- The family open/prepare/hw_free optical branches still call the DBpro
  card hooks (`zxr_optical_available()`, `zxr_optical_setup()`,
  `zxr_optical_error_locked()`); `main_optical` only relaxes the readiness
  check. A Z main-optical PCM 4 must not be registered until those branches
  are ported (C7/C9).
- `z_pcm_xcap_desc()`/`z_pcm_xcap_idx_for_device()` are API only in C5;
  `creative_xcap_desc()` still uses `creative_is_zxr()` + `ZXR_XCAP_*`
  until C7/C9.
- The Z SE PCM 0 path still needs C7 (`z_master_controls_add`), C8
  bring-up (`zse_bringup`/`z_hda_start`) and the root resume/shutdown
  dispatch. C5 alone does not make a Z SE probe functional.
- No hardware or QEMU was used; the ZxR gate in §4 is mandatory before
  calling C5 complete.
