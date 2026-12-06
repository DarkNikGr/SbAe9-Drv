# 03i — R3 data move: ZxR-only data to `cards/z/zxr/zxr_data.c`

Apply-checkable R3 data-move patch from [RENAMES.md](RENAMES.md). No live
source edits, no QEMU/VM. The patch was applied and built in temporary
archives of the current HEAD.

Basis: `7f782ec` (`docs: record R2 rename, C6c/C8b integration and R1/R3
status`), which has C7b/C7c as `5b840f3` and R2 as `b358a62`.

Prompt note: C7b/C7c was uncommitted when this workstream was issued; it is
now committed. R3 is therefore stacked on **C7b/C7c + R2** (current family
function/type names). R1 is still pending and is not part of this patch.
If a reviewer still has C7b/C7c uncommitted, apply the R2 changes first;
this patch's context uses the R2 names.

Legend: **[E]** observed (apply/build/grep), **[D]** derived, **[?]**
unverified (hardware).

---

## 0. Result

R3 moves ZxR-only tables/profiles/defaults out of the family files into
`cards/z/zxr/zxr_data.c`. The family descriptor keeps its pointer/ops
entries; only the objects they point at move.

| Item | Result |
|---|---|
| `cards/z/zxr/zxr_data.c` | **new, 324 lines** |
| `cards/z/z_cards.c` | 167 → **122** lines |
| `cards/z/z_fx.c` | 1620 → **1421** lines |
| `cards/z/z_core.c` | 1451 → **1445** lines |
| `cards/z/zxr/zxr_pcm.c` | 306 → **281** lines |
| `cards/z/zxr/zxr_core.c` | 898 → **899** lines |
| `cards/z/zxr/zxr_fx.c` | 38 → **deleted** |
| `cards/z/zxr/zxr.h` | 48 → **52** lines |
| `cards/z/z_family.c` | 10 → **11** lines |
| Patch | 762 lines; `+331 / -314` |
| `git apply --check` on `7f782ec` | **rc 0** [E] |
| clean module build | **rc 0**, ~9.22 MB `.ko` [E] |
| `make W=1` | **rc 0**; only the pre-existing `ae9_core.c:593` warning [E] |
| `git diff --check` | **rc 0** [E] |
| QEMU/hardware | not run |

### 0.1 Scope boundary

The current RENAMES.md R3 paragraph also asks for the `zxr_pcm.c` /
`zxr_seq.c` direct includes to be removed and for `tests/z-family-names.sh`
to pass. **This patch is the data-ownership half only**:

* It moves the ZxR tables/profiles/defaults and the card-only line-in
  kcontrol.
* It leaves the two direct card includes in `z_pcm.c`/`z_seq.c` in place.
  Removing `zxr_pcm.c` from `z_pcm.c` would move it out of `pcm.o`, where
  it uses the static `cards/common/pcm.c` helpers (`creative_xcap_*`,
  `creative_pcm_*`); that is an include-order/ownership change, not a
  behavior-preserving data move.
* It leaves family `zxr_*`/`ZXR_*` names to R1/R2/R4. The names audit still
  fails (see §7); R1 is not applied in this tree.

This is deliberate: the task asks for the data move with no behavior
change and an apply-checkable build, not the whole final rename audit.

---

## 1. What moved

### 1.1 From `z_cards.c` to `zxr_data.c`

| Symbol/data | New home |
|---|---|
| `zxr_pincfgs[]` (9 INF20 pin defaults) | `zxr_data.c` |
| `zxr_optical` (DBpro codec 2: 0x0c out / 0x0e in) | `zxr_data.c` |
| `zxr_seq_hw` (ZxR pins/streams/PMR1 profile) | `zxr_data.c` |

The ZxR descriptor row stays in `z_cards.c`. Its pointers still read
`.fx = &zxr_fx_profile`, `.pcm = &zxr_pcm_profile`,
`.seq_hw = &zxr_seq_hw`, `.pincfg = zxr_pincfgs`,
`.optical = &zxr_optical`, so the family table remains the single owner of
the descriptor topology.

### 1.2 From `z_fx.c` to `zxr_data.c`

The following ZxR OutFX schema and data moved:

* `enum z_outfx_type`, `struct z_outfx_param` (R2 names)
* `ZXR_EQ_*`, `ZXR_SBX_MASTER`, `ZXR_EQ_PRESET`, `ZXR_SPEAKER_CFG`,
  `ZXR_SCOUT`
* speaker schema macros: `ZXR_SPK_CHANNELS`, `ZXR_SPK_WIRE_CHANNELS`,
  `ZXR_SOUND_CM_S`, `ZXR_SPK_DELAY_US` (220 us), `ZXR_SPK_LVL_MIN/MAX`,
  `ZXR_SPK_DIST_MAX`, `ZXR_SPK_XOVER_*`, `ZXR_SPK_LEVEL_FIRST`,
  `ZXR_SPK_DIST_FIRST`, `ZXR_SPK_REDIRECT`, `ZXR_SPK_XOVER`,
  `ZXR_SPK_FULL_FRONT/REAR`, `ZXR_SPK_SUB_BOOST`, `ZXR_SPK_EQ`,
  `ZXR_SPK_POLARITY_FIRST`, `ZXR_OUTFX_CONTROLS`
* `zxr_outfx_params[]`, `zxr_eq_scout[]`, `zxr_sv_modes[]`,
  `zxr_spk_names[]`, `zxr_spk_cfgs[]`, `zxr_eq_curves[]`,
  `zxr_eq_names[]`, `zxr_outfx_ranges[]`, with their `static_assert`s.

Family implementation stays in `z_fx.c`: the `z_speaker_state` /
`z_outfx_state` / `z_outfx` types, the TLV tables, the InFX control array,
and all FX functions. They see the moved data because `zxr_data.c` is
included earlier in the same translation unit.

### 1.3 From `z_core.c` to `zxr_data.c`

The ZxR-only `Rear RCA In Mute Switch` entry was removed from the family
`z_capture_controls[]` array and is now a separate card control:

```c
static const struct snd_kcontrol_new zxr_line_in_mute_control = {
	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
	.name = "Rear RCA In Mute Switch",
	.info = snd_ctl_boolean_mono_info,
	.get = zxr_line_in_mute_get,
	.put = zxr_line_in_mute_put,
};
```

Card `zxr_add_controls()` adds it immediately after the remaining family
capture controls:

```c
for (i = 0; !err && i < ARRAY_SIZE(z_capture_controls); i++)
	err = snd_ctl_add(...);
err = err ?: snd_ctl_add(chip->card,
			 snd_ctl_new1(&zxr_line_in_mute_control, chip));
```

The registration order is unchanged: Mic Gain, Capture Volume, Capture
Switch, Rear RCA In Mute Switch, then InFX and headphone gain. Mixer IDs do
not move.

### 1.4 From `z_seq.c`

No ZxR-only data remains in `z_seq.c`. The 37-dword table is the
family/Zx type table; the 20-dword ZxR table is already card-local in
`cards/z/zxr/zxr_seq.c`. The ZxR pin/stream profile that `z_seq.c`
consumes (`zxr_seq_hw`) was in `z_cards.c` and moved to `zxr_data.c`.
`z_seq.c` itself is unchanged.

### 1.5 Profiles and empty card file

| Symbol | Old location | New location |
|---|---|---|
| `zxr_pcm_profile` | `zxr_pcm.c` | `zxr_data.c` |
| `ZXR_DIRECT_PCM`, `ZXR_OPTICAL_PCM`, `ZXR_PASSTHROUGH_PCM`, `ZXR_RATE_MAX_6CH` | `zxr_pcm.c` | `zxr.h` (shared by both objects) |
| `zxr_infx_defaults`, `zxr_outfx_defaults`, `zxr_fx_profile` | `zxr_fx.c` | `zxr_data.c` |
| `zxr_fx.c` (now empty) | `cards/z/zxr/zxr_fx.c` | removed; include dropped from `zxr_core.c` |

`zxr_pcm.c` keeps the ZxR PCM-device functions, xcap descriptors and
`ZXR_OPTICAL_PIN`; only the profile object moved.

### 1.6 Include order

```c
/* cards/z/z_family.c */
#include "z/z.c"
#include "zxr/zxr_data.c"   /* new: ZxR data, included before its users */
#include "z_cards.c"        /* descriptor rows point at zxr_data objects */
#include "zse/zse.c"
#include "z_core.c"
#include "zxr/zxr_core.c"   /* includes z_seq.c and z_fx.c */
#include "z/z_route.c"
```

`zxr_data.c` includes `creative.h` and `zxr.h`; it is self-contained for
`struct z_pincfg`, `z_seq_hw`, `z_pcm_profile`, `z_fx_profile`, the ZxR
PCM/xcap indices and the OutFX schema.

---

## 2. Family table / ops contract

The family table keeps the same pointer/hook shape:

```c
{ .id = Z_CARD_ZXR, .pci_subsys = 0x0033, .codec_ssid = 0x11020033,
  .name = "Sound Blaster ZxR", .driver_id = "SB-ZxR",
  .z_caps = Z_ZXR_Z_CAPS,
  .fx = &zxr_fx_profile,
  .pcm = &zxr_pcm_profile, .seq_hw = &zxr_seq_hw,
  .pincfg = zxr_pincfgs, .pincfg_count = ARRAY_SIZE(zxr_pincfgs),
  .gpio = NULL, .optical = &zxr_optical,
  ... }
```

`creative_board_zxr` and `zxr_ops` are unchanged. No board op or `.z`
pointer moves.

---

## 3. Behavior preservation

The moved blocks were compared token-by-token after whitespace
normalization against current `HEAD`:

| Block | Result |
|---|---|
| ZxR pincfgs | MATCH (654 normalized chars) |
| `zxr_seq_hw` | MATCH (707) |
| `zxr_infx_defaults` / `zxr_outfx_defaults` / `zxr_fx_profile` | MATCH (859) |
| `zxr_pcm_profile` | MATCH (569) |
| OutFX schema/types/macros | MATCH (3136) |
| `zxr_outfx_params[]` | MATCH (4467) |
| Scout/speaker/EQ names/cfgs | MATCH (544 + 889) |
| `zxr_outfx_ranges[]` | MATCH (526) |

The only non-verbatim data change is splitting the line-in kcontrol out of
`z_capture_controls[]` (§1.3), which preserves its name, callbacks and
registration position.

Expected runtime invariants:

* 74 ZxR controls unchanged, same `amixer -c ZxR scontrols` order.
* PCM map unchanged: Direct PCM 1, optical in 3, optical out 4,
  passthrough 5, WUH 2, PCM 0 six-channel, 192 kHz stereo / 96 kHz 6ch.
* `z_probe_ready=8`; no new log lines.

---

## 4. Patch

Extract and apply with:

```sh
awk '/^```diff$/{f=1;next} f&&/^```$/{exit} f' \
    docs/dev/reverse/03i-r3-move.md > /tmp/03i-r3.patch
git -C <tree> apply --check /tmp/03i-r3.patch
```

```diff
diff --git a/cards/z/z_cards.c b/cards/z/z_cards.c
index 9f32092..1b227dc 100644
--- a/cards/z/z_cards.c
+++ b/cards/z/z_cards.c
@@ -11,22 +11,6 @@
 /* Z/Zx/Z SE data (z_pincfg_zbase, z_pincfg_z27, z_gpio_z,
  * z_calib_delay_z, z_optical_z) lives in cards/z/z/z.c. */
 
-/* ZxR codec-1 pin defaults (INF20:733-750). */
-static const struct z_pincfg zxr_pincfgs[] = {
-	{ 0x0b, 0x01047110 },	/* RCA front L/R */
-	{ 0x0c, 0x414510f0 },	/* disabled (no physical) */
-	{ 0x0d, 0x014510f0 },	/* enabled, no connector identified */
-	{ 0x0e, 0x41c520f0 },	/* disabled; DBpro codec 2 has optical in */
-	{ 0x0f, 0x0122711f },	/* 6.3 mm rear HP */
-	{ 0x10, 0x01017111 },	/* 3.5 mm ACM HP / Center-LFE */
-	{ 0x11, 0x01017114 },	/* 3.5 mm Rear L/R */
-	{ 0x12, 0x01a271f0 },	/* 6.3 mm Mic In */
-	{ 0x13, 0x908700f0 },	/* What U Hear */
-};
-
-/* ZxR codec 2 (DBpro): 0x0c out, 0x0e in. */
-static const struct z_optical zxr_optical = { 2, 0x0c, 0, 0x0e };
-
 #define Z_ZXR_Z_CAPS	(Z_CORE_Z_CAPS | Z_CAP_DBPRO | Z_CAP_600OHM | \
 			 Z_CAP_I2S_DAC | Z_CAP_SURROUND_RELAY | \
 			 Z_CAP_FRONT_PANEL | Z_CAP_192KSR | Z_CAP_DIRECT)
@@ -51,35 +35,6 @@ static const struct z_optical zxr_optical = { 2, 0x0c, 0, 0x0e };
 }
 
 
-/* ZxR family sequence hardware profile (C6b2). */
-static const struct z_seq_hw zxr_seq_hw = {
-	.main_cad = 1, .dbpro_cad = 2,
-	.pins = {
-		[Z_SEQ_FRONT_PIN] = 0x0b,
-		[Z_SEQ_REAR_HP_PIN] = 0x0f,
-		[Z_SEQ_ACM_HP_PIN] = 0x10,
-		[Z_SEQ_CENTER_LFE_PIN] = 0x10,
-		[Z_SEQ_REAR_SURR_PIN] = 0x11,
-		[Z_SEQ_MIC_PIN] = 0x12,
-		[Z_SEQ_ADC] = 0x07,
-		[Z_SEQ_WUH_PIN] = 0x13,
-		[Z_SEQ_WUH_ADC] = 0x0a,
-		[Z_SEQ_DAC] = 0x02,
-		[Z_SEQ_DIRECT_DAC] = 0x06,
-	},
-	.streams = {
-		[Z_SEQ_PLAYBACK_STREAM] = 0x14,
-		[Z_SEQ_DIRECT_REF_STREAM] = 0x07,
-		[Z_SEQ_DSP_PLAYBACK_STREAM] = 0x0c,
-		[Z_SEQ_PLAYBACK_CP] = 0x48,
-		[Z_SEQ_RCA_SRC_CP] = 0x91,
-		[Z_SEQ_WUH_CONN] = 0x0a,
-	},
-	.rca_src_ctl = 0x18a020,
-	.src_clock_96 = 0x43, .src_clock_192 = 0x83,
-	.pmr1_pdsns = 1,
-};
-
 const struct z_card_desc z_cards[] = {
 	/* Sound Blaster Z: three PCI/codec subsystem pairs, one board. */
 	Z_PROFILE_ROW(Z_CARD_Z,   0x0023, 0x11020023, "Sound Blaster Z",
diff --git a/cards/z/z_core.c b/cards/z/z_core.c
index da14c6c..6d0dd83 100644
--- a/cards/z/z_core.c
+++ b/cards/z/z_core.c
@@ -1441,11 +1441,5 @@ static const struct snd_kcontrol_new z_capture_controls[] = {
 		.info = snd_ctl_boolean_mono_info,
 		.get = z_capture_switch_get,
 		.put = z_capture_switch_put,
-	}, {
-		.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
-		.name = "Rear RCA In Mute Switch",
-		.info = snd_ctl_boolean_mono_info,
-		.get = zxr_line_in_mute_get,
-		.put = zxr_line_in_mute_put,
 	},
 };
diff --git a/cards/z/z_family.c b/cards/z/z_family.c
index 7da7f33..f2989ef 100644
--- a/cards/z/z_family.c
+++ b/cards/z/z_family.c
@@ -3,6 +3,7 @@
 // translation unit. The ZxR file is card-local; the Z file holds the
 // remaining Z-family quirks. The family descriptor table is not bound yet.
 #include "z/z.c"
+#include "zxr/zxr_data.c"
 #include "z_cards.c"
 #include "zse/zse.c"
 #include "z_core.c"
diff --git a/cards/z/z_fx.c b/cards/z/z_fx.c
index 5cd3e66..6a7cd9d 100644
--- a/cards/z/z_fx.c
+++ b/cards/z/z_fx.c
@@ -508,77 +508,6 @@ static const struct snd_kcontrol_new z_infx_controls[] = {
  * controls and applies no requests (Z/Zx/Z SE until measured).
  */
 
-enum z_outfx_type {
-	ZXR_FX_SWITCH, ZXR_FX_PERCENT, ZXR_FX_MODE, ZXR_FX_XOVER,
-	ZXR_FX_DB, ZXR_FX_PRESET, ZXR_FX_SPKCFG, ZXR_FX_SPKLVL,
-	ZXR_FX_SPKDIST, ZXR_FX_REDIR_XOVER,
-};
-
-struct z_outfx_param {
-	const char *name;
-	enum z_outfx_type type;
-	u8 gate;	/* effect switch that enables this parameter */
-	s16 initial;
-};
-
-/* Index by the OUTPUT_CONTROL (0x96) request observed on the ZxR.
- * The EQ switch is independent of the five switches grouped under SBX.
- */
-#define ZXR_EQ_SWITCH 0x09
-#define ZXR_EQ_FIRST 0x0a
-#define ZXR_EQ_VALUES 11
-/* Software controls above the last headphone effect request (0x19). */
-#define ZXR_SBX_MASTER 0x1a
-#define ZXR_EQ_PRESET (ZXR_SBX_MASTER + 1)
-#define ZXR_SPEAKER_CFG (ZXR_EQ_PRESET + 1)
-#define ZXR_SCOUT (ZXR_SPEAKER_CFG + 1)
-
-/*
- * Speaker tuning lives in the same DSP module (0x96) as the effects, but
- * these requests are not part of the effect-parameter table below: they
- * are only sent on the speakers output, with the DSP muted.
- *
- * The request map is upstream patch_ca0132's ZxR map (QUIRK_ZXR): levels
- * 0x21..0x26 in dB as an IEEE-754 float, delays 0x31..0x36 in seconds, bass
- * redirection 0x15, its crossover 0x16, and the full-range pairs
- * 0x1a..0x1c. The dB convention is the CA0132 one
- * (float_vol_db_lookup: -90..+9 dB are sent as float dB); do not convert
- * the level to a linear gain. Upstream's ZxR default is 220 us on
- * center/LFE and rear (zxr_default_delay_values), so a distance of 0 cm is
- * sent as that base delay for those four, not as no delay.
- */
-#define ZXR_SPK_CHANNELS	6
-/* Windows always writes eight channel slots on the wire (side pair = 0). */
-#define ZXR_SPK_WIRE_CHANNELS	8
-#define ZXR_SOUND_CM_S		34029	/* cm/s */
-#define ZXR_SPK_DELAY_US	220	/* ZxR firmware default, center/LFE/rear */
-#define ZXR_SPK_LVL_MIN		(-12)	/* dB */
-#define ZXR_SPK_LVL_MAX		12
-#define ZXR_SPK_DIST_MAX	500	/* cm */
-#define ZXR_SPK_XOVER_MIN	10	/* Hz, upstream float_xbass_xover_lookup */
-#define ZXR_SPK_XOVER_MAX	1000
-#define ZXR_SPK_XOVER_STEP	10
-#define ZXR_SPK_XOVER_DEF	80	/* Windows Gaming/Bass profile and cold boot */
-#define ZXR_SPK_LEVEL_FIRST	(ZXR_SCOUT + 1)
-#define ZXR_SPK_DIST_FIRST	(ZXR_SPK_LEVEL_FIRST + ZXR_SPK_CHANNELS)
-#define ZXR_SPK_REDIRECT	(ZXR_SPK_DIST_FIRST + ZXR_SPK_CHANNELS)
-#define ZXR_SPK_XOVER		(ZXR_SPK_REDIRECT + 1)
-#define ZXR_SPK_FULL_FRONT	(ZXR_SPK_XOVER + 1)
-#define ZXR_SPK_FULL_REAR	(ZXR_SPK_FULL_FRONT + 1)
-#define ZXR_SPK_SUB_BOOST	(ZXR_SPK_FULL_REAR + 1)
-#define ZXR_SPK_EQ		(ZXR_SPK_SUB_BOOST + 1)
-/*
- * Per-speaker polarity invert. The six requests sit between the level block
- * (0x21..0x26) and the delay block (0x31..0x36) in the Windows playback
- * table, in the FL, FR, FC, LFE, RL, RR order. That order is independently
- * confirmed by the SpeakerCalibrator parameter IDs (inverts 9..14) and by the
- * panel's own parameter names ("SpeakerCal FL Invert" ...). The command
- * positions are [E]; the payload, 0.0 normal / 1.0 inverted, is [D] and still
- * needs one Windows SCP trace, so the evidence-backed default is normal (0).
- */
-#define ZXR_SPK_POLARITY_FIRST	(ZXR_SPK_EQ + 1)
-#define ZXR_OUTFX_CONTROLS	(ZXR_SPK_POLARITY_FIRST + ZXR_SPK_CHANNELS)
-
 struct z_speaker_state {
 	s16 level[ZXR_SPK_CHANNELS];	/* dB, -12..+12 */
 	s16 distance[ZXR_SPK_CHANNELS];	/* cm above the firmware base delay */
@@ -613,137 +542,9 @@ struct z_outfx {
 	s16 xbass_hp[3];
 };
 
-static const struct z_outfx_param zxr_outfx_params[] = {
-	[0x00] = { "FX Surround Switch", ZXR_FX_SWITCH, 0, 1 },
-	[0x01] = { "FX Surround Volume", ZXR_FX_PERCENT, 0x00, 67 },
-	[0x02] = { "FX Dialog Plus Switch", ZXR_FX_SWITCH },
-	[0x03] = { "FX Dialog Plus Volume", ZXR_FX_PERCENT, 0x02, 50 },
-	[0x04] = { "FX Smart Volume Switch", ZXR_FX_SWITCH, 0, 1 },
-	[0x05] = { "FX Smart Volume Volume", ZXR_FX_PERCENT, 0x04, 74 },
-	[0x06] = { "FX Smart Volume Mode", ZXR_FX_MODE, 0x04 },
-	[0x07] = { "FX Crystalizer Switch", ZXR_FX_SWITCH, 0, 1 },
-	[0x08] = { "FX Crystalizer Volume", ZXR_FX_PERCENT, 0x07, 65 },
-	[ZXR_EQ_SWITCH] = { "EQ Switch", ZXR_FX_SWITCH },
-	[0x0a] = { "EQ Pre-gain Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
-	[0x0b] = { "EQ 31Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
-	[0x0c] = { "EQ 62Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
-	[0x0d] = { "EQ 125Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
-	[0x0e] = { "EQ 250Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
-	[0x0f] = { "EQ 500Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
-	[0x10] = { "EQ 1kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
-	[0x11] = { "EQ 2kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
-	[0x12] = { "EQ 4kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
-	[0x13] = { "EQ 8kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
-	[0x14] = { "EQ 16kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
-	[0x17] = { "FX Bass Crossover (10 Hz)", ZXR_FX_XOVER, 0x18, 8 },
-	[0x18] = { "FX Bass Switch", ZXR_FX_SWITCH, 0, 1 },
-	[0x19] = { "FX Bass Volume", ZXR_FX_PERCENT, 0x18, 10 },
-	[ZXR_SBX_MASTER] = { "SBX Switch", ZXR_FX_SWITCH },
-	[ZXR_EQ_PRESET] = { "EQ Preset", ZXR_FX_PRESET },
-	[ZXR_SPEAKER_CFG] = { "Speaker Config", ZXR_FX_SPKCFG },
-	[ZXR_SCOUT] = { "Scout Mode", ZXR_FX_SWITCH },
-	/* Speaker tuning (speakers output only; see zxr_speaker_tuning). */
-	[ZXR_SPK_LEVEL_FIRST + 0] = { "Speaker Level Front L Volume", ZXR_FX_SPKLVL },
-	[ZXR_SPK_LEVEL_FIRST + 1] = { "Speaker Level Front R Volume", ZXR_FX_SPKLVL },
-	[ZXR_SPK_LEVEL_FIRST + 2] = { "Speaker Level Center Volume", ZXR_FX_SPKLVL },
-	[ZXR_SPK_LEVEL_FIRST + 3] = { "Speaker Level Sub Volume", ZXR_FX_SPKLVL },
-	[ZXR_SPK_LEVEL_FIRST + 4] = { "Speaker Level Rear L Volume", ZXR_FX_SPKLVL },
-	[ZXR_SPK_LEVEL_FIRST + 5] = { "Speaker Level Rear R Volume", ZXR_FX_SPKLVL },
-	[ZXR_SPK_DIST_FIRST + 0] = { "Speaker Distance Front L", ZXR_FX_SPKDIST },
-	[ZXR_SPK_DIST_FIRST + 1] = { "Speaker Distance Front R", ZXR_FX_SPKDIST },
-	[ZXR_SPK_DIST_FIRST + 2] = { "Speaker Distance Center", ZXR_FX_SPKDIST },
-	[ZXR_SPK_DIST_FIRST + 3] = { "Speaker Distance Sub", ZXR_FX_SPKDIST },
-	[ZXR_SPK_DIST_FIRST + 4] = { "Speaker Distance Rear L", ZXR_FX_SPKDIST },
-	[ZXR_SPK_DIST_FIRST + 5] = { "Speaker Distance Rear R", ZXR_FX_SPKDIST },
-	[ZXR_SPK_REDIRECT] = { "Bass Redirect Switch", ZXR_FX_SWITCH },
-	[ZXR_SPK_XOVER] = { "Bass Redirect Crossover", ZXR_FX_REDIR_XOVER },
-	[ZXR_SPK_FULL_FRONT] = { "Full-Range Front Speakers", ZXR_FX_SWITCH },
-	[ZXR_SPK_FULL_REAR] = { "Full-Range Rear Speakers", ZXR_FX_SWITCH },
-	/*
-	 * Windows' Bass Management "Subwoofer Gain" is a checkbox and the
-	 * driver's eParamBassManagement_SubwooferBoost is sent as
-	 * 0x96/0x1e = 0 or 1.0. It belongs to
-	 * the speaker block and only reaches the DSP with bass redirection
-	 * on in a layout that has an LFE channel.
-	 */
-	[ZXR_SPK_SUB_BOOST] = { "Bass Redirect Sub Boost Switch", ZXR_FX_SWITCH },
-	/*
-	 * The ZxR boot leaves 0x96/0x1f = 0 (Speaker EQ bypass). Windows has
-	 * a "Fine-tuned for" type selector (Headphones/Built-in/External),
-	 * but its curves are not in the extracted Windows data: the embedded
-	 * SoundCorePresets XML has only GraphicEQ, MicEQ, VoiceFX and
-	 * MicReverb, and SoundCoreFeatDefSettings only carries endpoint
-	 * volume/mute defaults. This switch only exposes the proven bypass
-	 * bit; there is deliberately no curve/preset selector yet.
-	 */
-	[ZXR_SPK_EQ] = { "Speaker EQ Switch", ZXR_FX_SWITCH },
-	/*
-	 * Per-speaker polarity invert, 0x96/0x29..0x2e. The payload is the
-	 * Windows SpeakerCalibrator 0/1 flag, not the sign of the level.
-	 */
-	[ZXR_SPK_POLARITY_FIRST + 0] = {
-		"Speaker Polarity Invert Front L Switch", ZXR_FX_SWITCH },
-	[ZXR_SPK_POLARITY_FIRST + 1] = {
-		"Speaker Polarity Invert Front R Switch", ZXR_FX_SWITCH },
-	[ZXR_SPK_POLARITY_FIRST + 2] = {
-		"Speaker Polarity Invert Center Switch", ZXR_FX_SWITCH },
-	[ZXR_SPK_POLARITY_FIRST + 3] = {
-		"Speaker Polarity Invert Sub Switch", ZXR_FX_SWITCH },
-	[ZXR_SPK_POLARITY_FIRST + 4] = {
-		"Speaker Polarity Invert Rear L Switch", ZXR_FX_SWITCH },
-	[ZXR_SPK_POLARITY_FIRST + 5] = {
-		"Speaker Polarity Invert Rear R Switch", ZXR_FX_SWITCH },
-};
-
-/* Scout Mode's curve, in tenths of a dB. */
-static const s16 zxr_eq_scout[ZXR_EQ_VALUES] = {
-	0, 20, 30, 30, -20, -20, 0, 30, 40, 30, 20
-};
-
-static const char * const zxr_sv_modes[] = { "Normal", "Loud", "Night" };
-/* DSP 0x80/0x04 values for the ZxR layout; ca0132's speaker_channel_cfgs. */
-static const char * const zxr_spk_names[] = { "2.0", "2.1", "4.0", "4.1", "5.1" };
-static const u32 zxr_spk_cfgs[] = { 1, 2, 5, 6, 8 };
-static_assert(ARRAY_SIZE(zxr_spk_names) == ZXR_SPK_COUNT);
-static_assert(ARRAY_SIZE(zxr_spk_cfgs) == ZXR_SPK_COUNT);
 static const DECLARE_TLV_DB_SCALE(z_eq_tlv, -1200, 10, 0);
 static const DECLARE_TLV_DB_SCALE(z_spk_tlv, ZXR_SPK_LVL_MIN * 100, 100, 0);
 
-/* The Z-series curves used by Linux ca0132, in tenths of a dB. */
-static const s16 zxr_eq_curves[][ZXR_EQ_VALUES] = {
-	{ 0 },						/* Flat */
-	{ 0,   0,  11,  20,  0,  0,   0,   0, 20, 20, 20 }, /* Acoustic */
-	{ 0,   0,  60,  60, 31,  0,   0,   0,  0, 31, 31 }, /* Classical */
-	{ 0, -12,   0,  13, 13, 11,   0,   0, 20, 31, 40 }, /* Country */
-	{ 0, -12,  20,  31, 42, -12, -12,  0,  0, 40, 40 }, /* Dance */
-	{ 0,   0,   0,  11, 40, 40,  40,   0, 11, 31, 31 }, /* Jazz */
-	{ 0,   0,  20,  20,  0,  0,   0,  11, 20, 20, 20 }, /* New Age */
-	{ 0, -16,   0,  20, 20,  0, -12, -12,  0, 31, 60 }, /* Pop */
-	{ 0, -12, -12,  11, 20, -12, -12,  0,  0, 40, 40 }, /* Rock */
-	{ 0, -20, -12, -12,  0, 31,  40,  31,  0,  0, 11 }, /* Vocal */
-};
-static const char * const zxr_eq_names[] = {
-	"Flat", "Acoustic", "Classical", "Country", "Dance", "Jazz",
-	"New Age", "Pop", "Rock", "Vocal", "Custom",
-};
-static_assert(ARRAY_SIZE(zxr_eq_names) == ARRAY_SIZE(zxr_eq_curves) + 1);
-
-static const struct {
-	s16 min, max, step;
-} zxr_outfx_ranges[] = {
-	[ZXR_FX_SWITCH]  = { 0, 1 },
-	[ZXR_FX_PERCENT] = { 0, 100 },
-	[ZXR_FX_MODE]    = { 0, ARRAY_SIZE(zxr_sv_modes) - 1 },
-	[ZXR_FX_XOVER]   = { 1, 100 },
-	[ZXR_FX_DB]      = { -120, 120 },
-	[ZXR_FX_PRESET]  = { 0, ARRAY_SIZE(zxr_eq_curves) },
-	[ZXR_FX_SPKCFG]  = { 0, ZXR_SPK_COUNT - 1 },
-	[ZXR_FX_SPKLVL]  = { ZXR_SPK_LVL_MIN, ZXR_SPK_LVL_MAX, 1 },
-	[ZXR_FX_SPKDIST] = { 0, ZXR_SPK_DIST_MAX, 1 },
-	[ZXR_FX_REDIR_XOVER] = { ZXR_SPK_XOVER_MIN, ZXR_SPK_XOVER_MAX,
-				 ZXR_SPK_XOVER_STEP },
-};
-
 static int z_outfx_init(struct creative_chip *chip)
 {
 	const struct z_fx_profile *p = z_fx_profile(chip);
diff --git a/cards/z/zxr/zxr.h b/cards/z/zxr/zxr.h
index 4ce517c..cfdec93 100644
--- a/cards/z/zxr/zxr.h
+++ b/cards/z/zxr/zxr.h
@@ -21,6 +21,10 @@ struct z_outfx;
 #define ZXR_XCAP_LINE_IN	4
 #define ZXR_OPTICAL_IN_PCM	3
 #define ZXR_LINE_IN_PCM		6
+#define ZXR_DIRECT_PCM		1
+#define ZXR_OPTICAL_PCM		4
+#define ZXR_PASSTHROUGH_PCM	5
+#define ZXR_RATE_MAX_6CH	96000
 #define CREATIVE_XCAP_SLOTS		(ZXR_XCAP_LINE_IN + 1)
 
 /* ZxR-only runtime state (chip->zxr); the family state is struct z_state. */
diff --git a/cards/z/zxr/zxr_core.c b/cards/z/zxr/zxr_core.c
index f539c4b..49b62d5 100644
--- a/cards/z/zxr/zxr_core.c
+++ b/cards/z/zxr/zxr_core.c
@@ -280,7 +280,6 @@ static int z_outfx_restore(struct creative_chip *chip, bool speakers);
 static int z_headphone_config(struct creative_chip *chip);
 
 #include "../z_seq.c"
-#include "zxr_fx.c"
 #include "../z_fx.c"
 
 /* Direct Stereo's own output, independent of the Output Select value. */
@@ -571,6 +570,8 @@ static int zxr_add_controls(struct creative_chip *chip)
 	for (i = 0; !err && i < ARRAY_SIZE(z_capture_controls); i++)
 		err = snd_ctl_add(chip->card,
 				  snd_ctl_new1(&z_capture_controls[i], chip));
+	err = err ?: snd_ctl_add(chip->card,
+				snd_ctl_new1(&zxr_line_in_mute_control, chip));
 	if (z_fx_infx_available(chip))
 		for (i = 0; !err && i < ARRAY_SIZE(z_infx_controls); i++)
 			err = snd_ctl_add(chip->card,
diff --git a/cards/z/zxr/zxr_data.c b/cards/z/zxr/zxr_data.c
new file mode 100644
index 0000000..2f15068
--- /dev/null
+++ b/cards/z/zxr/zxr_data.c
@@ -0,0 +1,324 @@
+// SPDX-License-Identifier: GPL-2.0-or-later
+// ZxR-only data: pin defaults, optical/sequence hardware, PCM/FX profiles,
+// OutFX defaults and the mixer metadata that is specific to this card.
+//
+// Included by cards/z/z_family.c before z_cards.c and zxr_core.c. The
+// family table keeps only pointers to these objects; no family implementation
+// lives here.
+
+#include <linux/kernel.h>
+#include <sound/pcm.h>
+#include "creative.h"
+#include "zxr.h"
+
+/* ZxR codec-1 pin defaults (INF20:733-750). */
+static const struct z_pincfg zxr_pincfgs[] = {
+	{ 0x0b, 0x01047110 },	/* RCA front L/R */
+	{ 0x0c, 0x414510f0 },	/* disabled (no physical) */
+	{ 0x0d, 0x014510f0 },	/* enabled, no connector identified */
+	{ 0x0e, 0x41c520f0 },	/* disabled; DBpro codec 2 has optical in */
+	{ 0x0f, 0x0122711f },	/* 6.3 mm rear HP */
+	{ 0x10, 0x01017111 },	/* 3.5 mm ACM HP / Center-LFE */
+	{ 0x11, 0x01017114 },	/* 3.5 mm Rear L/R */
+	{ 0x12, 0x01a271f0 },	/* 6.3 mm Mic In */
+	{ 0x13, 0x908700f0 },	/* What U Hear */
+};
+
+/* ZxR codec 2 (DBpro): 0x0c out, 0x0e in. */
+static const struct z_optical zxr_optical = { 2, 0x0c, 0, 0x0e };
+
+
+/* ZxR family sequence hardware profile (C6b2). */
+static const struct z_seq_hw zxr_seq_hw = {
+	.main_cad = 1, .dbpro_cad = 2,
+	.pins = {
+		[Z_SEQ_FRONT_PIN] = 0x0b,
+		[Z_SEQ_REAR_HP_PIN] = 0x0f,
+		[Z_SEQ_ACM_HP_PIN] = 0x10,
+		[Z_SEQ_CENTER_LFE_PIN] = 0x10,
+		[Z_SEQ_REAR_SURR_PIN] = 0x11,
+		[Z_SEQ_MIC_PIN] = 0x12,
+		[Z_SEQ_ADC] = 0x07,
+		[Z_SEQ_WUH_PIN] = 0x13,
+		[Z_SEQ_WUH_ADC] = 0x0a,
+		[Z_SEQ_DAC] = 0x02,
+		[Z_SEQ_DIRECT_DAC] = 0x06,
+	},
+	.streams = {
+		[Z_SEQ_PLAYBACK_STREAM] = 0x14,
+		[Z_SEQ_DIRECT_REF_STREAM] = 0x07,
+		[Z_SEQ_DSP_PLAYBACK_STREAM] = 0x0c,
+		[Z_SEQ_PLAYBACK_CP] = 0x48,
+		[Z_SEQ_RCA_SRC_CP] = 0x91,
+		[Z_SEQ_WUH_CONN] = 0x0a,
+	},
+	.rca_src_ctl = 0x18a020,
+	.src_clock_96 = 0x43, .src_clock_192 = 0x83,
+	.pmr1_pdsns = 1,
+};
+
+
+static const struct z_infx_state zxr_infx_defaults = {
+	.value = {
+		[ZXR_INFX_NR] = 1,
+		[ZXR_INFX_AEC] = 1,
+		[ZXR_INFX_NR_LEVEL] = 50,
+		[ZXR_INFX_SVM_LEVEL] = 74,
+		[ZXR_INFX_FOCUS_WIDTH] = 30,
+	},
+};
+
+/* ZxR OutFX defaults for 0x96 values 0x00..0x1a; zero means unset/default.
+ * The per-output X-Bass and speaker layout live in the profile fields below.
+ */
+static const s16 zxr_outfx_defaults[0x1b] = {
+	[0x00] = 1, [0x01] = 67, [0x03] = 50,
+	[0x04] = 1, [0x05] = 74, [0x07] = 1, [0x08] = 65,
+	[0x17] = 8, [0x18] = 1, [0x19] = 10,
+};
+
+const struct z_fx_profile zxr_fx_profile = {
+	.infx_defaults = &zxr_infx_defaults,
+	.infx = true,
+	.mic_eq = true,
+	.outfx = true,
+	.outfx_defaults = zxr_outfx_defaults,
+	.outfx_default_count = ARRAY_SIZE(zxr_outfx_defaults),
+	.outfx_spk_cfg = ZXR_SPK_2_0,
+	.outfx_xover = 80,
+	.outfx_xbass_spk = { 8, 0, 10 },
+	.outfx_xbass_hp = { 8, 1, 50 },
+};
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
+
+enum z_outfx_type {
+	ZXR_FX_SWITCH, ZXR_FX_PERCENT, ZXR_FX_MODE, ZXR_FX_XOVER,
+	ZXR_FX_DB, ZXR_FX_PRESET, ZXR_FX_SPKCFG, ZXR_FX_SPKLVL,
+	ZXR_FX_SPKDIST, ZXR_FX_REDIR_XOVER,
+};
+
+struct z_outfx_param {
+	const char *name;
+	enum z_outfx_type type;
+	u8 gate;	/* effect switch that enables this parameter */
+	s16 initial;
+};
+
+/* Index by the OUTPUT_CONTROL (0x96) request observed on the ZxR.
+ * The EQ switch is independent of the five switches grouped under SBX.
+ */
+#define ZXR_EQ_SWITCH 0x09
+#define ZXR_EQ_FIRST 0x0a
+#define ZXR_EQ_VALUES 11
+/* Software controls above the last headphone effect request (0x19). */
+#define ZXR_SBX_MASTER 0x1a
+#define ZXR_EQ_PRESET (ZXR_SBX_MASTER + 1)
+#define ZXR_SPEAKER_CFG (ZXR_EQ_PRESET + 1)
+#define ZXR_SCOUT (ZXR_SPEAKER_CFG + 1)
+
+/*
+ * Speaker tuning lives in the same DSP module (0x96) as the effects, but
+ * these requests are not part of the effect-parameter table below: they
+ * are only sent on the speakers output, with the DSP muted.
+ *
+ * The request map is upstream patch_ca0132's ZxR map (QUIRK_ZXR): levels
+ * 0x21..0x26 in dB as an IEEE-754 float, delays 0x31..0x36 in seconds, bass
+ * redirection 0x15, its crossover 0x16, and the full-range pairs
+ * 0x1a..0x1c. The dB convention is the CA0132 one
+ * (float_vol_db_lookup: -90..+9 dB are sent as float dB); do not convert
+ * the level to a linear gain. Upstream's ZxR default is 220 us on
+ * center/LFE and rear (zxr_default_delay_values), so a distance of 0 cm is
+ * sent as that base delay for those four, not as no delay.
+ */
+#define ZXR_SPK_CHANNELS	6
+/* Windows always writes eight channel slots on the wire (side pair = 0). */
+#define ZXR_SPK_WIRE_CHANNELS	8
+#define ZXR_SOUND_CM_S		34029	/* cm/s */
+#define ZXR_SPK_DELAY_US	220	/* ZxR firmware default, center/LFE/rear */
+#define ZXR_SPK_LVL_MIN		(-12)	/* dB */
+#define ZXR_SPK_LVL_MAX		12
+#define ZXR_SPK_DIST_MAX	500	/* cm */
+#define ZXR_SPK_XOVER_MIN	10	/* Hz, upstream float_xbass_xover_lookup */
+#define ZXR_SPK_XOVER_MAX	1000
+#define ZXR_SPK_XOVER_STEP	10
+#define ZXR_SPK_XOVER_DEF	80	/* Windows Gaming/Bass profile and cold boot */
+#define ZXR_SPK_LEVEL_FIRST	(ZXR_SCOUT + 1)
+#define ZXR_SPK_DIST_FIRST	(ZXR_SPK_LEVEL_FIRST + ZXR_SPK_CHANNELS)
+#define ZXR_SPK_REDIRECT	(ZXR_SPK_DIST_FIRST + ZXR_SPK_CHANNELS)
+#define ZXR_SPK_XOVER		(ZXR_SPK_REDIRECT + 1)
+#define ZXR_SPK_FULL_FRONT	(ZXR_SPK_XOVER + 1)
+#define ZXR_SPK_FULL_REAR	(ZXR_SPK_FULL_FRONT + 1)
+#define ZXR_SPK_SUB_BOOST	(ZXR_SPK_FULL_REAR + 1)
+#define ZXR_SPK_EQ		(ZXR_SPK_SUB_BOOST + 1)
+/*
+ * Per-speaker polarity invert. The six requests sit between the level block
+ * (0x21..0x26) and the delay block (0x31..0x36) in the Windows playback
+ * table, in the FL, FR, FC, LFE, RL, RR order. That order is independently
+ * confirmed by the SpeakerCalibrator parameter IDs (inverts 9..14) and by the
+ * panel's own parameter names ("SpeakerCal FL Invert" ...). The command
+ * positions are [E]; the payload, 0.0 normal / 1.0 inverted, is [D] and still
+ * needs one Windows SCP trace, so the evidence-backed default is normal (0).
+ */
+#define ZXR_SPK_POLARITY_FIRST	(ZXR_SPK_EQ + 1)
+#define ZXR_OUTFX_CONTROLS	(ZXR_SPK_POLARITY_FIRST + ZXR_SPK_CHANNELS)
+
+static const struct z_outfx_param zxr_outfx_params[] = {
+	[0x00] = { "FX Surround Switch", ZXR_FX_SWITCH, 0, 1 },
+	[0x01] = { "FX Surround Volume", ZXR_FX_PERCENT, 0x00, 67 },
+	[0x02] = { "FX Dialog Plus Switch", ZXR_FX_SWITCH },
+	[0x03] = { "FX Dialog Plus Volume", ZXR_FX_PERCENT, 0x02, 50 },
+	[0x04] = { "FX Smart Volume Switch", ZXR_FX_SWITCH, 0, 1 },
+	[0x05] = { "FX Smart Volume Volume", ZXR_FX_PERCENT, 0x04, 74 },
+	[0x06] = { "FX Smart Volume Mode", ZXR_FX_MODE, 0x04 },
+	[0x07] = { "FX Crystalizer Switch", ZXR_FX_SWITCH, 0, 1 },
+	[0x08] = { "FX Crystalizer Volume", ZXR_FX_PERCENT, 0x07, 65 },
+	[ZXR_EQ_SWITCH] = { "EQ Switch", ZXR_FX_SWITCH },
+	[0x0a] = { "EQ Pre-gain Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
+	[0x0b] = { "EQ 31Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
+	[0x0c] = { "EQ 62Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
+	[0x0d] = { "EQ 125Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
+	[0x0e] = { "EQ 250Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
+	[0x0f] = { "EQ 500Hz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
+	[0x10] = { "EQ 1kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
+	[0x11] = { "EQ 2kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
+	[0x12] = { "EQ 4kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
+	[0x13] = { "EQ 8kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
+	[0x14] = { "EQ 16kHz Volume", ZXR_FX_DB, ZXR_EQ_SWITCH },
+	[0x17] = { "FX Bass Crossover (10 Hz)", ZXR_FX_XOVER, 0x18, 8 },
+	[0x18] = { "FX Bass Switch", ZXR_FX_SWITCH, 0, 1 },
+	[0x19] = { "FX Bass Volume", ZXR_FX_PERCENT, 0x18, 10 },
+	[ZXR_SBX_MASTER] = { "SBX Switch", ZXR_FX_SWITCH },
+	[ZXR_EQ_PRESET] = { "EQ Preset", ZXR_FX_PRESET },
+	[ZXR_SPEAKER_CFG] = { "Speaker Config", ZXR_FX_SPKCFG },
+	[ZXR_SCOUT] = { "Scout Mode", ZXR_FX_SWITCH },
+	/* Speaker tuning (speakers output only; see zxr_speaker_tuning). */
+	[ZXR_SPK_LEVEL_FIRST + 0] = { "Speaker Level Front L Volume", ZXR_FX_SPKLVL },
+	[ZXR_SPK_LEVEL_FIRST + 1] = { "Speaker Level Front R Volume", ZXR_FX_SPKLVL },
+	[ZXR_SPK_LEVEL_FIRST + 2] = { "Speaker Level Center Volume", ZXR_FX_SPKLVL },
+	[ZXR_SPK_LEVEL_FIRST + 3] = { "Speaker Level Sub Volume", ZXR_FX_SPKLVL },
+	[ZXR_SPK_LEVEL_FIRST + 4] = { "Speaker Level Rear L Volume", ZXR_FX_SPKLVL },
+	[ZXR_SPK_LEVEL_FIRST + 5] = { "Speaker Level Rear R Volume", ZXR_FX_SPKLVL },
+	[ZXR_SPK_DIST_FIRST + 0] = { "Speaker Distance Front L", ZXR_FX_SPKDIST },
+	[ZXR_SPK_DIST_FIRST + 1] = { "Speaker Distance Front R", ZXR_FX_SPKDIST },
+	[ZXR_SPK_DIST_FIRST + 2] = { "Speaker Distance Center", ZXR_FX_SPKDIST },
+	[ZXR_SPK_DIST_FIRST + 3] = { "Speaker Distance Sub", ZXR_FX_SPKDIST },
+	[ZXR_SPK_DIST_FIRST + 4] = { "Speaker Distance Rear L", ZXR_FX_SPKDIST },
+	[ZXR_SPK_DIST_FIRST + 5] = { "Speaker Distance Rear R", ZXR_FX_SPKDIST },
+	[ZXR_SPK_REDIRECT] = { "Bass Redirect Switch", ZXR_FX_SWITCH },
+	[ZXR_SPK_XOVER] = { "Bass Redirect Crossover", ZXR_FX_REDIR_XOVER },
+	[ZXR_SPK_FULL_FRONT] = { "Full-Range Front Speakers", ZXR_FX_SWITCH },
+	[ZXR_SPK_FULL_REAR] = { "Full-Range Rear Speakers", ZXR_FX_SWITCH },
+	/*
+	 * Windows' Bass Management "Subwoofer Gain" is a checkbox and the
+	 * driver's eParamBassManagement_SubwooferBoost is sent as
+	 * 0x96/0x1e = 0 or 1.0. It belongs to
+	 * the speaker block and only reaches the DSP with bass redirection
+	 * on in a layout that has an LFE channel.
+	 */
+	[ZXR_SPK_SUB_BOOST] = { "Bass Redirect Sub Boost Switch", ZXR_FX_SWITCH },
+	/*
+	 * The ZxR boot leaves 0x96/0x1f = 0 (Speaker EQ bypass). Windows has
+	 * a "Fine-tuned for" type selector (Headphones/Built-in/External),
+	 * but its curves are not in the extracted Windows data: the embedded
+	 * SoundCorePresets XML has only GraphicEQ, MicEQ, VoiceFX and
+	 * MicReverb, and SoundCoreFeatDefSettings only carries endpoint
+	 * volume/mute defaults. This switch only exposes the proven bypass
+	 * bit; there is deliberately no curve/preset selector yet.
+	 */
+	[ZXR_SPK_EQ] = { "Speaker EQ Switch", ZXR_FX_SWITCH },
+	/*
+	 * Per-speaker polarity invert, 0x96/0x29..0x2e. The payload is the
+	 * Windows SpeakerCalibrator 0/1 flag, not the sign of the level.
+	 */
+	[ZXR_SPK_POLARITY_FIRST + 0] = {
+		"Speaker Polarity Invert Front L Switch", ZXR_FX_SWITCH },
+	[ZXR_SPK_POLARITY_FIRST + 1] = {
+		"Speaker Polarity Invert Front R Switch", ZXR_FX_SWITCH },
+	[ZXR_SPK_POLARITY_FIRST + 2] = {
+		"Speaker Polarity Invert Center Switch", ZXR_FX_SWITCH },
+	[ZXR_SPK_POLARITY_FIRST + 3] = {
+		"Speaker Polarity Invert Sub Switch", ZXR_FX_SWITCH },
+	[ZXR_SPK_POLARITY_FIRST + 4] = {
+		"Speaker Polarity Invert Rear L Switch", ZXR_FX_SWITCH },
+	[ZXR_SPK_POLARITY_FIRST + 5] = {
+		"Speaker Polarity Invert Rear R Switch", ZXR_FX_SWITCH },
+};
+
+/* Scout Mode's curve, in tenths of a dB. */
+static const s16 zxr_eq_scout[ZXR_EQ_VALUES] = {
+	0, 20, 30, 30, -20, -20, 0, 30, 40, 30, 20
+};
+
+static const char * const zxr_sv_modes[] = { "Normal", "Loud", "Night" };
+/* DSP 0x80/0x04 values for the ZxR layout; ca0132's speaker_channel_cfgs. */
+static const char * const zxr_spk_names[] = { "2.0", "2.1", "4.0", "4.1", "5.1" };
+static const u32 zxr_spk_cfgs[] = { 1, 2, 5, 6, 8 };
+static_assert(ARRAY_SIZE(zxr_spk_names) == ZXR_SPK_COUNT);
+static_assert(ARRAY_SIZE(zxr_spk_cfgs) == ZXR_SPK_COUNT);
+/* The Z-series curves used by Linux ca0132, in tenths of a dB. */
+static const s16 zxr_eq_curves[][ZXR_EQ_VALUES] = {
+	{ 0 },						/* Flat */
+	{ 0,   0,  11,  20,  0,  0,   0,   0, 20, 20, 20 }, /* Acoustic */
+	{ 0,   0,  60,  60, 31,  0,   0,   0,  0, 31, 31 }, /* Classical */
+	{ 0, -12,   0,  13, 13, 11,   0,   0, 20, 31, 40 }, /* Country */
+	{ 0, -12,  20,  31, 42, -12, -12,  0,  0, 40, 40 }, /* Dance */
+	{ 0,   0,   0,  11, 40, 40,  40,   0, 11, 31, 31 }, /* Jazz */
+	{ 0,   0,  20,  20,  0,  0,   0,  11, 20, 20, 20 }, /* New Age */
+	{ 0, -16,   0,  20, 20,  0, -12, -12,  0, 31, 60 }, /* Pop */
+	{ 0, -12, -12,  11, 20, -12, -12,  0,  0, 40, 40 }, /* Rock */
+	{ 0, -20, -12, -12,  0, 31,  40,  31,  0,  0, 11 }, /* Vocal */
+};
+static const char * const zxr_eq_names[] = {
+	"Flat", "Acoustic", "Classical", "Country", "Dance", "Jazz",
+	"New Age", "Pop", "Rock", "Vocal", "Custom",
+};
+static_assert(ARRAY_SIZE(zxr_eq_names) == ARRAY_SIZE(zxr_eq_curves) + 1);
+
+static const struct {
+	s16 min, max, step;
+} zxr_outfx_ranges[] = {
+	[ZXR_FX_SWITCH]  = { 0, 1 },
+	[ZXR_FX_PERCENT] = { 0, 100 },
+	[ZXR_FX_MODE]    = { 0, ARRAY_SIZE(zxr_sv_modes) - 1 },
+	[ZXR_FX_XOVER]   = { 1, 100 },
+	[ZXR_FX_DB]      = { -120, 120 },
+	[ZXR_FX_PRESET]  = { 0, ARRAY_SIZE(zxr_eq_curves) },
+	[ZXR_FX_SPKCFG]  = { 0, ZXR_SPK_COUNT - 1 },
+	[ZXR_FX_SPKLVL]  = { ZXR_SPK_LVL_MIN, ZXR_SPK_LVL_MAX, 1 },
+	[ZXR_FX_SPKDIST] = { 0, ZXR_SPK_DIST_MAX, 1 },
+	[ZXR_FX_REDIR_XOVER] = { ZXR_SPK_XOVER_MIN, ZXR_SPK_XOVER_MAX,
+				 ZXR_SPK_XOVER_STEP },
+};
+
+static int zxr_line_in_mute_get(struct snd_kcontrol *kc,
+				struct snd_ctl_elem_value *value);
+static int zxr_line_in_mute_put(struct snd_kcontrol *kc,
+				struct snd_ctl_elem_value *value);
+
+/* Card-only line-in switch, kept with the other ZxR mixer metadata. */
+static const struct snd_kcontrol_new zxr_line_in_mute_control = {
+	.iface = SNDRV_CTL_ELEM_IFACE_MIXER,
+	.name = "Rear RCA In Mute Switch",
+	.info = snd_ctl_boolean_mono_info,
+	.get = zxr_line_in_mute_get,
+	.put = zxr_line_in_mute_put,
+};
diff --git a/cards/z/zxr/zxr_fx.c b/cards/z/zxr/zxr_fx.c
deleted file mode 100644
index 37c6127..0000000
--- a/cards/z/zxr/zxr_fx.c
+++ /dev/null
@@ -1,38 +0,0 @@
-// SPDX-License-Identifier: GPL-2.0-or-later
-// ZxR-only InFX/CrystalVoice profile and defaults.
-//
-// The family implementation is cards/z/z_fx.c. A card without a profile
-// (Z/Zx/Z SE until measured) exposes no InFX controls and applies no
-// requests. The ZxR keeps the existing 19 controls and defaults.
-
-static const struct z_infx_state zxr_infx_defaults = {
-	.value = {
-		[ZXR_INFX_NR] = 1,
-		[ZXR_INFX_AEC] = 1,
-		[ZXR_INFX_NR_LEVEL] = 50,
-		[ZXR_INFX_SVM_LEVEL] = 74,
-		[ZXR_INFX_FOCUS_WIDTH] = 30,
-	},
-};
-
-/* ZxR OutFX defaults for 0x96 values 0x00..0x1a; zero means unset/default.
- * The per-output X-Bass and speaker layout live in the profile fields below.
- */
-static const s16 zxr_outfx_defaults[0x1b] = {
-	[0x00] = 1, [0x01] = 67, [0x03] = 50,
-	[0x04] = 1, [0x05] = 74, [0x07] = 1, [0x08] = 65,
-	[0x17] = 8, [0x18] = 1, [0x19] = 10,
-};
-
-const struct z_fx_profile zxr_fx_profile = {
-	.infx_defaults = &zxr_infx_defaults,
-	.infx = true,
-	.mic_eq = true,
-	.outfx = true,
-	.outfx_defaults = zxr_outfx_defaults,
-	.outfx_default_count = ARRAY_SIZE(zxr_outfx_defaults),
-	.outfx_spk_cfg = ZXR_SPK_2_0,
-	.outfx_xover = 80,
-	.outfx_xbass_spk = { 8, 0, 10 },
-	.outfx_xbass_hp = { 8, 1, 50 },
-};
diff --git a/cards/z/zxr/zxr_pcm.c b/cards/z/zxr/zxr_pcm.c
index e72215a..1f76515 100644
--- a/cards/z/zxr/zxr_pcm.c
+++ b/cards/z/zxr/zxr_pcm.c
@@ -5,11 +5,7 @@
 // The family engine (PCM 0 and the shared PCM callbacks) lives above this
 // include; the profile data at the bottom attaches it to the ZxR.
 
-#define ZXR_DIRECT_PCM		1
-#define ZXR_OPTICAL_PCM		4
-#define ZXR_PASSTHROUGH_PCM	5
 #define ZXR_OPTICAL_PIN		0x0c
-#define ZXR_RATE_MAX_6CH	96000
 
 static bool zxr_optical_available(struct creative_chip *chip)
 {
@@ -283,24 +279,3 @@ const struct creative_xcap *creative_zxr_xcap_desc(unsigned int i)
 {
 	return &zxr_xcaps[i - ZXR_XCAP_OPTICAL_IN];
 }
-
-
-const struct z_pcm_profile zxr_pcm_profile = {
-	.direct_pcm = ZXR_DIRECT_PCM,
-	.optical_in_pcm = ZXR_OPTICAL_IN_PCM,
-	.optical_out_pcm = ZXR_OPTICAL_PCM,
-	.passthrough_pcm = ZXR_PASSTHROUGH_PCM,
-	.wuh_pcm = CREATIVE_XCAP_WUH + 1,
-	.pcm0_channels = 6,
-	.rate_max = 192000,
-	.rate_max_6ch = ZXR_RATE_MAX_6CH,
-	.rates = SNDRV_PCM_RATE_44100 | SNDRV_PCM_RATE_48000 |
-		 SNDRV_PCM_RATE_88200 | SNDRV_PCM_RATE_96000,
-	.pcm0_capture = true,
-	.main_optical = false,
-	.wuh_6ch = true,
-	.tag = "ZxR",
-	.pcm0_name = "ZxR ACM",
-	.wuh_name = "ZxR What U Hear",
-	.xcap_desc = creative_zxr_xcap_desc,
-};
```

---

## 5. Verification performed

All commands ran in temp trees; the live checkout was not touched.

```sh
# current HEAD: C7b/C7c (5b840f3) + R2 (b358a62)
rm -rf /tmp/opencode/03i-r2check
mkdir -p /tmp/opencode/03i-r2check
git -C /home/darknik/work/zxr-final archive 7f782ec | \
    tar -x -C /tmp/opencode/03i-r2check
cd /tmp/opencode/03i-r2check
git init -q && git add -A && git commit -qm base
git apply --check /tmp/opencode/03i-r3-r2.patch     # rc 0
git apply /tmp/opencode/03i-r3-r2.patch
make -s -C /lib/modules/$(uname -r)/build M=$PWD modules  # rc 0
make -s -C /lib/modules/$(uname -r)/build M=$PWD W=1 modules # rc 0
```

Observed:

| Check | Result |
|---|---|
| `git apply --check` on `7f782ec` | rc 0 |
| build on `7f782ec` | rc 0, ~9.22 MB `.ko` |
| `git diff --check` | rc 0 |
| `make W=1` | rc 0; only pre-existing `ae9_core.c:593` warning |
| new warnings/errors | none |

Patch identity and size:

```text
sha256  482b96ccb68b77d5ecdfb68ca8e77437e5d643731f366efe8810fd8148b65231
lines   762
stat   9 files changed, 331 insertions(+), 314 deletions(-)
       new: cards/z/zxr/zxr_data.c (324)
       del: cards/z/zxr/zxr_fx.c (38)
```

The new-file/deleted-file hunks are part of the patch; reversing it recreates
`zxr_fx.c`.

An earlier pre-R2 attempt was generated against `b0b9ac7`; R2 landed during
this workstream and changed the family function/type names. The patch here
is regenerated against `7f782ec` and is the one to use.

---

## 6. ZxR acceptance gate, invariants, rollback

Not run here (no QEMU/hardware). R3 is a data move, but C5/C6/C6b2/C7/R2
also changed the PCM/seq/core layers, so the full gate must be rerun.

### 6.1 Commands

```sh
make -j4
tests/z-family-smoke.sh
tests/zxr-acceptance.sh --read-only
amixer -c ZxR scontrols > /tmp/after.scontrols
diff -u /tmp/before.scontrols /tmp/after.scontrols      # must be empty
tests/zxr-acceptance.sh --with-hardware --release-pipewire
(cd ../sbc && python3 -m unittest discover -s tests -q)
(cd ../audiomon && python3 -m unittest discover -s tests -q)
tests/zxr-testsuite.sh --strict-parity
```

### 6.2 Baseline / expected result

| Suite | Expected |
|---|---|
| `tests/zxr-acceptance.sh` | last recorded **288 PASS / 0 FAIL** at `9b484f9`; rerun after C3–C7/C6b2/R2/R3 |
| `tests/z-family-smoke.sh` | PASS on ZxR: **74 controls**, 48 kHz playback, **4 capture devices** |
| strict-parity suite | prior baseline **79 PASS / 0 FAIL / 3 SKIP**; rerun |
| SBC | 612 tests OK |
| AudioMon | 149 tests OK |
| `z_probe_ready` | `8` (ZxR bit) |

Expected log lines are unchanged:

```text
ZxR: main codec confirmed (SSID 0x11020033)
ZxR: DSP ready (ctefx.bin, 0x40004 = 1)
ZxR: ACM headphones configured
```

or the selected-output variants (`RCA speakers configured`,
`RCA Direct Stereo selected`). No new `WARNING`, `BUG`, `Oops`, timeout or
output-switch failure.

### 6.3 Controls / PCM / debugfs invariants

* `amixer -c ZxR scontrols` byte-identical; current smoke baseline 74
  controls.
* `Rear RCA In Mute Switch` is still present and still the fourth capture
  control (after Mic Gain, Capture Volume, Capture Switch).
* `Output Select` still has Headphones/Speakers/Direct Stereo; `Direct
  Output`, `ACM 600 Ohm Gain`, `Headphone Jack`, monitor/capture controls
  unchanged.
* PCM map unchanged: Direct PCM 1, optical in 3, optical out 4,
  passthrough 5, WUH 2, PCM 0 six-channel, 192 kHz stereo / 96 kHz 6ch.
* debugfs still has exactly `playback_stream_format`, `cmd`, `state`,
  `jack`; `state` first line is still `driver 0.14.0-zxr, ZxR`.
* unload/reload 10 times: no BDL/DMA leak, clean dmesg.

### 6.4 Rollback

```sh
git apply -R /tmp/03i-r3.patch
make -j4
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative
```

or revert the commit carrying R3. The reverse patch recreates the deleted
`cards/z/zxr/zxr_fx.c`. No firmware, mixer format or persistent state
changes; only the ZxR path is affected.

---

## 7. Remaining leaks / RENAMES gap

R3 moves data only; it does not finish the naming audit. At the R2+R3 tree:

| File | `zxr_`/`ZXR_` occurrences (incl. comments) |
|---|---:|
| `cards/z/z.h` | 43 |
| `cards/z/z_core.c` | 141 |
| `cards/z/z_seq.c` | 12 |
| `cards/z/z_fx.c` | 335 |
| `cards/z/z_pcm.c` | 107 |
| `cards/z/z_cards.c` | 6 |
| `cards/z/z/z_route.c` | 11 |
| `cards/z/zxr/zxr_data.c` | 210 (card folder, allowed) |

`tests/z-family-names.sh` at the R2+R3 tree: **FAIL**, 9 files checked,
2 clean, 572 offending lines. R1 is still pending, and the two direct
includes remain:

```text
cards/z/z_pcm.c:1059:#include "zxr/zxr_pcm.c"
cards/z/z_seq.c:1219:#include "zxr/zxr_seq.c"
```

RENAMES.md's full R3 expects the audit to PASS after include-order cleanup.
That is **not** this data-move patch. The blockers are concrete:

1. `zxr_pcm.c` is included by `z_pcm.c` in `pcm.o`; it uses the static
   `cards/common/pcm.c` xcap/PCM helpers. Moving the include to
   `z_family.c` would move the card code into `creative_core.o` and lose
   those statics unless the common PCM layer is reorganised.
2. `zxr_seq.c` is included by `z_seq.c`; moving it requires moving
   `z_seq.c`/its prototypes into the family include order and forward
   declarations for the card hooks.
3. R1 (`ZXR_*` → `Z_*`) has not landed; the family files still carry the
   tokens above.

Other remaining items:

* The descriptor pointers in `z_cards.c` still spell `zxr_pincfgs`,
  `zxr_optical`, `zxr_seq_hw`, `zxr_fx_profile`, `zxr_pcm_profile`
  (six references). They point at card data by design; R1/R4 can either
  keep them as card-owned names or add family aliases.
* `Z_ZXR_Z_CAPS` remains a scalar in `z_cards.c`; it is card-only data
  embedded in the descriptor row, not a pointer object.
* `chip->zxr.*` (15 fields) remains ZxR card state and is intentionally
  not moved.
* `zxr_fx.c` is gone. Future ZxR FX *code* should go to `zxr_core.c` or a
  new `zxr_fx.c`; data belongs in `zxr_data.c`.
* `zxr_pcm_profile` moved from `pcm.o` to `creative_core.o`. This is safe:
  `z_pcm.c` uses the descriptor pointer through `z_pcm_profile(chip)`, and
  only `z_cards.c` references the profile object.

R3 safe properties:

* no behavior change: all moved profile/table blocks match token-for-token;
* control registration order and PCM map are unchanged;
* the family descriptor keeps the pointer/ops hooks;
* no `creative_core.c`, `cards/common`, board object or firmware change.

---

## 8. Reproduce

```sh
cd /home/darknik/work/zxr-final
git archive 7f782ec | tar -x -C /tmp/opencode/03i-final
cd /tmp/opencode/03i-final
git init -q && git add -A && git commit -qm base
awk '/^```diff$/{f=1;next} f&&/^```$/{exit} f' \
    /home/darknik/work/zxr-final/docs/dev/reverse/03i-r3-move.md \
    > /tmp/03i-r3.patch
git apply --check /tmp/03i-r3.patch
git apply /tmp/03i-r3.patch
make -s -C /lib/modules/$(uname -r)/build M=$PWD modules
```
