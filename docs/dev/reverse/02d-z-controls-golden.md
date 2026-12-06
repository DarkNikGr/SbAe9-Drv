# 02d — Golden Z-family control list for tests

Workstream 2d. Read-only: no driver source or test file was edited, no
QEMU/VM. This is the only file written. It follows `02b-z-controls.md` and
`02c-z-alsa-map.md`.

The golden list is **source-derived** today. Z/Zx/Z SE are not bound by the
current driver (the probe still refuses them), so this list must be used only
after a card is bound by `snd-hda-codec-creative` and `Z_FAMILY_TESTS=1`.
Do not use it against a card still owned by `snd_hda_intel` + `ca0132`.

Format of each machine-readable line:

```text
name|type|range-or-items|default|owner-file/op
```

`type` is one of `BOOL`, `BOOL_RO`, `INT1`, `INT2`, `ENUM`, `CARD_ENUM`.
`owner-file/op` names the target family file and the current/expected ALSA op;
the current live ZxR code still uses `zxr_core.c`, `zxr_outfx.c` and
`zxr_infx.c`. `TBD`/`PIN`/`board-name` means “do not compare the default in
the first pass”.

---

## 1. Golden list

### 1.1 Z, Zx, Z SE common block (82 `scontrols`)

This block is used verbatim by **Z** and **Z SE**. **Zx** uses it plus the
optional `Headphone Jack` line in §1.2. The order is the expected `numid`
order; do not sort it.

<!-- BEGIN GOLDEN Z3 -->
```text
Optical Out Playback Switch|BOOL|0/1|1|z_pcm.c:creative_spdif_add_controls
Optical Out Mirror Switch|BOOL|0/1|0|z_pcm.c:creative_spdif_add_controls
Master Playback Volume|INT2|0..90 step1 TLV -90..0 dB|54|z_core.c:zxr_volume_info
Mic Gain Capture Volume|INT1|0..3 step1 (10 dB/step)|3|z_core.c:zxr_mic_boost_info
Capture Volume|INT2|0..99 step1 TLV -90..+9 dB|93|z_core.c:zxr_capture_volume_info
Capture Switch|BOOL|0/1|1|z_core.c:zxr_capture_switch_get
Input Select|ENUM|front-mic,front-aux,rear-line-in|TBD|z_core.c:TBD
Enable InFX Capture Switch|BOOL|0/1|0|z_fx.c:zxr_infx_info
Noise Reduction Capture Switch|BOOL|0/1|1|z_fx.c:zxr_infx_info
Noise Reduction Capture Volume|INT1|0..100 step1|50|z_fx.c:zxr_infx_info
Acoustic Echo Cancellation Capture Switch|BOOL|0/1|1|z_fx.c:zxr_infx_info
Mic Smart Volume Capture Switch|BOOL|0/1|0|z_fx.c:zxr_infx_info
Mic Smart Volume Capture Volume|INT1|0..100 step1|74|z_fx.c:zxr_infx_info
Voice Focus Capture Switch|BOOL|0/1|0|z_fx.c:zxr_infx_info
Voice Focus Capture Volume|INT1|20..180 step1|30|z_fx.c:zxr_infx_info
Voice Morphing Capture Switch|BOOL|0/1|0|z_fx.c:zxr_infx_info
Voice Morphing Preset Capture Enum|ENUM|Neutral,Male,Female,Kid,Elderly,Deep Voice,From Up North,Unstable,Emo,Elf,Dwarf,Demon,Infiltrator,Brute,Orc,Marine,Chipmunk,Robot|0 (Neutral)|z_fx.c:zxr_infx_info
Mic EQ Capture Switch|BOOL|0/1|0|z_fx.c:zxr_infx_info
Mic EQ Band 0 Capture Volume|INT1|-120..120 step1 TLV -12..+12 dB|0|z_fx.c:zxr_infx_info
Mic EQ Band 1 Capture Volume|INT1|-120..120 step1 TLV -12..+12 dB|0|z_fx.c:zxr_infx_info
Mic EQ Band 2 Capture Volume|INT1|-120..120 step1 TLV -12..+12 dB|0|z_fx.c:zxr_infx_info
Mic EQ Band 3 Capture Volume|INT1|-120..120 step1 TLV -12..+12 dB|0|z_fx.c:zxr_infx_info
Mic EQ Band 4 Capture Volume|INT1|-120..120 step1 TLV -12..+12 dB|0|z_fx.c:zxr_infx_info
Mic EQ Band 5 Capture Volume|INT1|-120..120 step1 TLV -12..+12 dB|0|z_fx.c:zxr_infx_info
Mic EQ Band 6 Capture Volume|INT1|-120..120 step1 TLV -12..+12 dB|0|z_fx.c:zxr_infx_info
Mic EQ Band 7 Capture Volume|INT1|-120..120 step1 TLV -12..+12 dB|0|z_fx.c:zxr_infx_info
FX Surround Switch|BOOL|0/1|1|z_fx.c:zxr_outfx_info
FX Surround Volume|INT1|0..100 step1|67|z_fx.c:zxr_outfx_info
FX Dialog Plus Switch|BOOL|0/1|0|z_fx.c:zxr_outfx_info
FX Dialog Plus Volume|INT1|0..100 step1|50|z_fx.c:zxr_outfx_info
FX Smart Volume Switch|BOOL|0/1|1|z_fx.c:zxr_outfx_info
FX Smart Volume Volume|INT1|0..100 step1|74|z_fx.c:zxr_outfx_info
FX Smart Volume Mode|ENUM|Normal,Loud,Night|0 (Normal)|z_fx.c:zxr_outfx_info
FX Crystalizer Switch|BOOL|0/1|1|z_fx.c:zxr_outfx_info
FX Crystalizer Volume|INT1|0..100 step1|65|z_fx.c:zxr_outfx_info
EQ Switch|BOOL|0/1|0|z_fx.c:zxr_outfx_info
EQ Pre-gain Volume|INT1|-120..120 step1 TLV -12..+12 dB|0|z_fx.c:zxr_outfx_info
EQ 31Hz Volume|INT1|-120..120 step1 TLV -12..+12 dB|0|z_fx.c:zxr_outfx_info
EQ 62Hz Volume|INT1|-120..120 step1 TLV -12..+12 dB|0|z_fx.c:zxr_outfx_info
EQ 125Hz Volume|INT1|-120..120 step1 TLV -12..+12 dB|0|z_fx.c:zxr_outfx_info
EQ 250Hz Volume|INT1|-120..120 step1 TLV -12..+12 dB|0|z_fx.c:zxr_outfx_info
EQ 500Hz Volume|INT1|-120..120 step1 TLV -12..+12 dB|0|z_fx.c:zxr_outfx_info
EQ 1kHz Volume|INT1|-120..120 step1 TLV -12..+12 dB|0|z_fx.c:zxr_outfx_info
EQ 2kHz Volume|INT1|-120..120 step1 TLV -12..+12 dB|0|z_fx.c:zxr_outfx_info
EQ 4kHz Volume|INT1|-120..120 step1 TLV -12..+12 dB|0|z_fx.c:zxr_outfx_info
EQ 8kHz Volume|INT1|-120..120 step1 TLV -12..+12 dB|0|z_fx.c:zxr_outfx_info
EQ 16kHz Volume|INT1|-120..120 step1 TLV -12..+12 dB|0|z_fx.c:zxr_outfx_info
FX Bass Crossover (10 Hz)|INT1|1..100 step1 (10..1000 Hz)|8 (80 Hz)|z_fx.c:zxr_outfx_info
FX Bass Switch|BOOL|0/1|1|z_fx.c:zxr_outfx_info
FX Bass Volume|INT1|0..100 step1|10|z_fx.c:zxr_outfx_info
SBX Switch|BOOL|0/1|0|z_fx.c:zxr_outfx_info
EQ Preset|ENUM|Flat,Acoustic,Classical,Country,Dance,Jazz,New Age,Pop,Rock,Vocal,Custom|0 (Flat)|z_fx.c:zxr_outfx_info
Speaker Config|ENUM|2.0,2.1,4.0,4.1,5.1|0 (2.0)|z_fx.c:zxr_outfx_info
Scout Mode|BOOL|0/1|0|z_fx.c:zxr_outfx_info
Output Select|ENUM|Headphones,Speakers|0 (Headphones)|z_core.c:zxr_output_info
Mic Monitor Playback Switch|BOOL|0/1|0|z_core.c:zxr_monitor_control
Mic Monitor Playback Volume|INT1|0..100 step1|100|z_core.c:zxr_monitor_level_info
Speaker Level Front L Volume|INT1|-12..+12 step1 TLV -12..+12 dB|0|z_fx.c:zxr_outfx_info
Speaker Level Front R Volume|INT1|-12..+12 step1 TLV -12..+12 dB|0|z_fx.c:zxr_outfx_info
Speaker Level Center Volume|INT1|-12..+12 step1 TLV -12..+12 dB|0|z_fx.c:zxr_outfx_info
Speaker Level Sub Volume|INT1|-12..+12 step1 TLV -12..+12 dB|0|z_fx.c:zxr_outfx_info
Speaker Level Rear L Volume|INT1|-12..+12 step1 TLV -12..+12 dB|0|z_fx.c:zxr_outfx_info
Speaker Level Rear R Volume|INT1|-12..+12 step1 TLV -12..+12 dB|0|z_fx.c:zxr_outfx_info
Speaker Distance Front L|INT1|0..500 step1|0|z_fx.c:zxr_outfx_info
Speaker Distance Front R|INT1|0..500 step1|0|z_fx.c:zxr_outfx_info
Speaker Distance Center|INT1|0..500 step1|0|z_fx.c:zxr_outfx_info
Speaker Distance Sub|INT1|0..500 step1|0|z_fx.c:zxr_outfx_info
Speaker Distance Rear L|INT1|0..500 step1|0|z_fx.c:zxr_outfx_info
Speaker Distance Rear R|INT1|0..500 step1|0|z_fx.c:zxr_outfx_info
Bass Redirect Switch|BOOL|0/1|0|z_fx.c:zxr_outfx_info
Bass Redirect Crossover|INT1|10..1000 step10|80|z_fx.c:zxr_outfx_info
Full-Range Front Speakers|BOOL|0/1|0|z_fx.c:zxr_outfx_info
Full-Range Rear Speakers|BOOL|0/1|0|z_fx.c:zxr_outfx_info
Bass Redirect Sub Boost Switch|BOOL|0/1|0|z_fx.c:zxr_outfx_info
Speaker EQ Switch|BOOL|0/1|0|z_fx.c:zxr_outfx_info
Speaker Polarity Invert Front L Switch|BOOL|0/1|0|z_fx.c:zxr_outfx_info
Speaker Polarity Invert Front R Switch|BOOL|0/1|0|z_fx.c:zxr_outfx_info
Speaker Polarity Invert Center Switch|BOOL|0/1|0|z_fx.c:zxr_outfx_info
Speaker Polarity Invert Sub Switch|BOOL|0/1|0|z_fx.c:zxr_outfx_info
Speaker Polarity Invert Rear L Switch|BOOL|0/1|0|z_fx.c:zxr_outfx_info
Speaker Polarity Invert Rear R Switch|BOOL|0/1|0|z_fx.c:zxr_outfx_info
Master Playback Switch|BOOL|0/1|1|z_core.c:zxr_master_switch_get
```
<!-- END GOLDEN Z3 -->

### 1.2 Zx optional line

Zx may add this before `Master Playback Switch` if its ACM headphone jack is
confirmed. Z and Z SE must **not** have it by default. The owner op is the
current ZxR `zxr_jack_get`; a Zx-specific copy belongs in `z/zx/zx.c`.

<!-- BEGIN GOLDEN ZX_OPT -->
```text
Headphone Jack|BOOL_RO|0/1|PIN|zxr/zxr.c:zxr_jack_get
```
<!-- END GOLDEN ZX_OPT -->

### 1.3 Card-interface element (not in `scontrols`)

`Card Model` is `SNDRV_CTL_ELEM_IFACE_CARD`, not a mixer `scontrols` element.
Check it separately from `amixer contents` (or `amixer cget`).

<!-- BEGIN GOLDEN CARD -->
```text
Card Model|CARD_ENUM|board-name|0|creative_core.c:card_model_info
```
<!-- END GOLDEN CARD -->

Per-card `board-name`:

| Card | `Card Model` item |
| --- | --- |
| Z | `Sound Blaster Z` |
| Zx | `Sound Blaster Zx` |
| Z SE | `Sound Blaster Z SE` |

`IEC958 Playback Default` / `IEC958 Playback Con Mask` are iface-PCM
(device 4), not `scontrols`; check them separately if the optical PCM exists.

---

## 2. Family-shared vs card-only

### 2.1 Family-shared (with ZxR)

81 of the 82 lines in §1.1 are shared by all four Z cards (ZxR included).
They belong in `cards/z/z_core.c`, `z_fx.c`, `z_pcm.c` (or the current
`zxr_core.c`/`zxr_outfx.c`/`zxr_infx.c` until the rename).

`Input Select` is the **Z3-only extension** (Z/Zx/Z SE, not ZxR); it is in
the 82-line Z3 block but is not a four-card family control.

### 2.2 Card-only / not four-card family

| Name | Z | Zx | Z SE | Where |
| --- | --- | --- | --- | --- |
| `Headphone Jack` | — | optional `[?]` | — | `zxr/zxr.c` for ZxR; `z/zx/zx.c` for Zx if confirmed |
| `Input Select` | yes (planned) | yes (planned) | yes (planned) | `z_core.c` + `z/z.c`; Z3-only, not ZxR |
| `ACM 600 Ohm Gain` | — | — | — | ZxR only; forbidden here |
| `Direct Output` | — | — | — | ZxR only; forbidden here |
| `Rear RCA In Mute Switch` | — | — | — | ZxR only; forbidden here |
| `Direct Stereo` (`Output Select` item) | — | — | — | ZxR only; forbidden here |

`Input Select` is Z3-only and is **not** in the current source; its name and
item order are planned. Do not use the AE name `Multipurpose Input Select`.
The four-card family count is therefore 81; the Z3 test block is 82.

### 2.3 Forbidden AE names

These must not appear in `amixer -c CARD scontrols` on any Z-family card:

| Forbidden name | Why |
| --- | --- |
| `Head Unit Output` | AE head-unit output; Z uses `Output Select` |
| `Head Unit Playback Volume` | AE head unit |
| `Head Unit Playback Switch` | AE head unit |
| `Head Unit Display` | AE head unit |
| `Head Unit Auto Switch` | AE head unit |
| `Head Unit 3.5mm Phones Plugged` | AE head-unit jack |
| `Head Unit 3.5mm Mic Plugged` | AE head-unit jack |
| `Head Unit Phantom Power` | AE head-unit phantom |
| `DAC Filter` | AE-9 ES9038/ES9018 |
| `Direct Mode Switch` | AE-7/AE-9 Direct switch; ZxR uses `Output Select`/`Direct Output` |
| `Headphone Gain` | AE enum gain; ZxR uses boolean `ACM 600 Ohm Gain` |
| `Headphone Virtualization Switch` | AE only |
| `Line Out Virtualization Switch` | AE-9 RCA-out virtualization |
| `Multipurpose Input Select` | AE selector; Z3 uses `Input Select` |
| `Mic Monitor Used Since Power-up` | AE telemetry |

Also forbidden on Z/Zx/Z SE:

| Forbidden name | Scope |
| --- | --- |
| `Direct Output` | all Z3 |
| `ACM 600 Ohm Gain` | all Z3 |
| `Rear RCA In Mute Switch` | all Z3 (DBpro only) |
| `Headphone Jack` | Z and Z SE; Zx may add it only if confirmed |
| `ZxR ACM`, `ZxR Direct Stereo`, `ZxR What U Hear`, `Sound Blaster ZxR DBpro *` | PCM names, not scontrols; do not leak into the Z3 PCM map |
| `Sound Blaster AE-9`, `Sound Blaster AE-7` | `Card Model` items only |

`PCM Bit Depth` / `Capture Bit Depth` are not AE-only (they are generic
`cards/common/pcm.c` controls), but the current ZxR map does not add them.
Treat them as “extra” until a Z3 design explicitly enables them.

---

## 3. Checker sketch: `tests/z-family-controls.sh`

The sketch is deliberately read-only: `amixer sget`/`scontrols`/`contents`
only. It must be skipped until the driver binds and `Z_FAMILY_TESTS=1`.

```bash
#!/bin/bash
# tests/z-family-controls.sh — read-only golden-control check for Z/Zx/Z SE
# Usage: Z_FAMILY_TESTS=1 tests/z-family-controls.sh CARD [Z|Zx|ZSE]
set -euo pipefail

CARD=${1:?usage: $0 CARD [Z|Zx|ZSE]}
MODEL=${2:-Z}
DOC=$(cd "$(dirname "$0")/.." && pwd)/docs/dev/reverse/02d-z-controls-golden.md
ORDER=${ORDER:-1}
CHECK_DEFAULTS=${CHECK_DEFAULTS:-0}
INPUT_SELECT=${INPUT_SELECT:-0}   # 1 once the planned Input Select exists
ZX_HP_JACK=${ZX_HP_JACK:-0}       # 1 only for a confirmed Zx ACM jack

# Never run against stock snd_hda_intel/ca0132 or before z-enable.
[ "${Z_FAMILY_TESTS:-0}" = 1 ] || { echo "skip: set Z_FAMILY_TESTS=1"; exit 77; }
case "$MODEL" in Z|Zx|ZSE) ;; *) echo "bad model: $MODEL" >&2; exit 2 ;; esac

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
amixer -c "$CARD" scontrols |
  sed -n "s/^Simple mixer control '\(.*\)',[0-9][0-9]*$/\1/p" > "$tmp/actual.all"
# Card Model is iface CARD and may or may not appear in scontrols; ignore it
# for the mixer set/order check and check it separately below.
grep -vxF 'Card Model' "$tmp/actual.all" > "$tmp/actual"

# Common block between the markers.
awk '/^<!-- BEGIN GOLDEN Z3 -->/{f=1;next}
     /^<!-- END GOLDEN Z3 -->/{f=0}
     f' "$DOC" | sed -n '/^```text$/,/^```$/p' |
  sed '1d;$d' | cut -d'|' -f1 > "$tmp/expected"
if [ "$MODEL" = Zx ] && [ "$ZX_HP_JACK" = 1 ]; then
  # Insert the optional line before Master Playback Switch, matching source.
  awk '/^<!-- BEGIN GOLDEN ZX_OPT -->/{f=1;next}
       /^<!-- END GOLDEN ZX_OPT -->/{f=0}
       f' "$DOC" | sed -n '/^```text$/,/^```$/p' |
    sed '1d;$d' | cut -d'|' -f1 > "$tmp/hp"
  hp=$(cat "$tmp/hp")
  awk -v hp="$hp" '$0=="Master Playback Switch"{print hp} {print}' \
    "$tmp/expected" > "$tmp/expected.new"
  mv "$tmp/expected.new" "$tmp/expected"
fi
# Planned control: default off means tolerate absence/presence; set
# INPUT_SELECT=1 to require it and to include it in the order check.
if [ "$INPUT_SELECT" != 1 ]; then
  grep -vxF 'Input Select' "$tmp/expected" > "$tmp/e" || true
  mv "$tmp/e" "$tmp/expected"
  grep -vxF 'Input Select' "$tmp/actual" > "$tmp/a" || true
  mv "$tmp/a" "$tmp/actual"
fi

fail=0
missing=$(comm -23 <(sort -u "$tmp/expected") <(sort -u "$tmp/actual"))
extra=$(comm -13 <(sort -u "$tmp/expected") <(sort -u "$tmp/actual"))
[ -z "$missing" ] || { echo "MISSING:"; printf '%s\n' "$missing"; fail=1; }
[ -z "$extra" ]   || { echo "EXTRA:";   printf '%s\n' "$extra";   fail=1; }

# Forbidden names, exact match.
for n in \
  'Head Unit Output' 'Head Unit Playback Volume' 'Head Unit Playback Switch' \
  'Head Unit Display' 'Head Unit Auto Switch' \
  'Head Unit 3.5mm Phones Plugged' 'Head Unit 3.5mm Mic Plugged' \
  'Head Unit Phantom Power' 'DAC Filter' 'Direct Mode Switch' \
  'Headphone Gain' 'Headphone Virtualization Switch' \
  'Line Out Virtualization Switch' 'Multipurpose Input Select' \
  'Mic Monitor Used Since Power-up' 'Direct Output' \
  'ACM 600 Ohm Gain' 'Rear RCA In Mute Switch'; do
  if grep -Fxq "$n" "$tmp/actual.all"; then
    echo "FORBIDDEN: $n"; fail=1
  fi
done
if [ "$MODEL" != Zx ] && grep -Fxq 'Headphone Jack' "$tmp/actual.all"; then
  echo "FORBIDDEN on $MODEL: Headphone Jack"; fail=1
fi

# Per-control get and type check.
while IFS='|' read -r name type range def owner; do
  [ -n "$name" ] || continue
  [ "$name" = Card Model ] && continue
  if ! out=$(amixer -c "$CARD" sget "$name" 2>/dev/null); then
    echo "GET FAILED: $name"; fail=1; continue
  fi
  case "$type" in
    BOOL|BOOL_RO) want=BOOLEAN ;;
    INT1|INT2)    want=INTEGER ;;
    ENUM)         want=ENUMERATED ;;
    *)            want= ;;
  esac
  got=$(printf '%s\n' "$out" | sed -n 's/.*type=\([A-Z]*\).*/\1/p' | head -1)
  [ -z "$want" ] || [ "$got" = "$want" ] || {
    echo "TYPE: $name got=$got want=$want"; fail=1; }
  # Optional: compare default only for numeric defaults when state is fresh.
  if [ "$CHECK_DEFAULTS" = 1 ] && [[ "$def" =~ ^[0-9-]+$ ]]; then
    :
    # A real implementation would parse `values=` and compare; restore/state
    # differences are common, so this is off by default.
  fi
done < <(awk '/^<!-- BEGIN GOLDEN Z3 -->/{f=1;next}
              /^<!-- END GOLDEN Z3 -->/{f=0}
              f' "$DOC" | sed -n '/^```text$/,/^```$/p' |
           sed '1d;$d')

# Ordered check: actual common names must equal expected order.
if [ "$ORDER" = 1 ]; then
  # Drop the optional HP jack from both sides for the common order check.
  grep -vxF 'Headphone Jack' "$tmp/expected" > "$tmp/expected.order" || true
  grep -vxF 'Headphone Jack' "$tmp/actual" > "$tmp/actual.order" || true
  if ! diff -u "$tmp/expected.order" "$tmp/actual.order" > "$tmp/order.diff"; then
    echo "ORDER/NUMID MISMATCH:"; cat "$tmp/order.diff"; fail=1
  fi
fi

# Card Model (iface CARD): one item, exact board name.
if amixer -c "$CARD" cget 'Card Model' >/dev/null 2>&1; then
  want_model="Sound Blaster $MODEL"
  [ "$MODEL" = ZSE ] && want_model='Sound Blaster Z SE'
  amixer -c "$CARD" contents | grep -F "Card Model" >/dev/null ||
    { echo "MISSING: Card Model"; fail=1; }
  # The item string is printed by `amixer contents`/`cget`; an exact check
  # depends on amixer version, so at minimum require the correct card id:
  [ "$(cat "/proc/asound/card$CARD/id" 2>/dev/null || true)" ] ||
    { echo "no /proc/asound/card$CARD/id"; fail=1; }
else
  echo "MISSING: Card Model"; fail=1
fi

[ "$fail" = 0 ] || exit 1
echo "OK: $MODEL card $CARD matches the golden Z3 map"
```

Notes for the sketch:

- `amixer scontrols` order is the `numid` order; the `ORDER=1` check is
  intentionally a sequence diff, not `sort`. `Card Model` is filtered because
  it is iface CARD.
- `ZX_HP_JACK=1` is opt-in and only valid for `MODEL=Zx`; Z/Z SE fail if
  `Headphone Jack` appears.
- `INPUT_SELECT=1` requires the planned `Input Select`; default 0 tolerates
  its absence **and** presence (the control is not implemented yet). When it
  lands, flip the default and add it to the released golden set.
- `CHECK_DEFAULTS=1` is intentionally a stub: current values after
  `alsactl`/desktop restore are not necessarily shipped defaults. Compare
  defaults only on a freshly probed card, and parse `amixer contents` rather
  than `sget`.
- `IEC958 Playback Default/Con Mask` are iface PCM; add a separate check if
  PCM 4 exists.
- `Card Model` is checked via `cget`/`contents`, not `scontrols`.
- `amixer` type strings are `BOOLEAN`, `INTEGER`, `ENUMERATED`, `IEC958`,
  `CARD`; the sketch maps the golden `BOOL/INT/ENUM` names accordingly.

---

## 4. Order / `numid` constraints

1. `Optical Out Playback Switch` and `Optical Out Mirror Switch` are added
   during PCM init, before the core controls. They are first in the golden
   order when optical exists.
2. `Master Playback Volume` and the capture group follow.
3. `Input Select` is a Z3-only planned control; place it after
   `Capture Switch` (before `Enable InFX`) so the rest of the family order is
   unchanged.
4. The 19 InFX controls then the 28 OutFX controls follow.
5. `Output Select`, `Mic Monitor`, the 24 speaker controls and
   `Master Playback Switch` close the list. `Master Playback Switch` is last
   on ZxR and must stay last on Z3.
6. `Headphone Jack` is immediately before `Master Playback Switch` if Zx has
   it.
7. `Card Model` is added between the core and effect blocks but is iface
   CARD; it has a numid but is not in `scontrols`. Do not insert it into the
   golden `scontrols` sequence.
8. Do not reorder existing controls after a card is released. ALSA numids are
   assigned in add order; app/PipeWire mostly use names, but `alsactl` state
   and tests should not see gratuitous shifts. Add new controls at the end or
   at the documented Z3 insertion point before release.

### Regeneration

Preferred (bound card):

```sh
CARD=Zx            # or 0, or the ALSA id
amixer -c "$CARD" scontrols |
  sed -n "s/^Simple mixer control '\(.*\)',[0-9][0-9]*$/\1/p"
amixer -c "$CARD" contents          # type/min/max/step/current, iface CARD/PCM
```

Source-derived (current, no card required):

- Names/order: `02b-z-controls.md` §5.2 and `02c-z-alsa-map.md` §1.2.
- Types/ranges/defaults: `02b` §§2.1–2.5; `cards/z/zxr/zxr_outfx.c` params
  and `zxr_infx.c` defaults for the current live code.
- Enum item lists: source arrays (`zxr_sv_modes`, `zxr_spk_names`,
  `zxr_eq_names`, `creative_voicefx_presets`); `amixer sget` only shows the
  current item, not all items.
- `UPDATE=1` in the checker should rewrite names only; review
  type/range/default by hand before committing.

---

## 5. Must stay inactive until the driver binds

- `00-z-override.rules`: do not install to `/etc/udev/rules.d/` until the
  driver id table / `z_family` opt-in accepts Z/Zx/Z SE. The current
  `creative_pci_tbl[]` only has ZxR/AE; an early override leaves the card
  unbound.
- `89-z-pipewire.rules`: guarded by `DRIVERS=="snd-hda-codec-creative"`, so
  it cannot match stock `snd_hda_intel`; still ship it only with the same
  `z-enable` as the override.
- `creative-z.conf` / `creative-z-output.conf`: inert without
  `ACP_PROFILE_SET`; do not document them as active until the driver binds.
- `Input Select`, `Headphone Jack` (Z/Z SE), `ACM 600 Ohm Gain`,
  `Direct Output`/PCM 1, PCM 6/`line_in`, PCM 5 passthrough and 6-ch WUH are
  not active until implemented/verified.
- `creative-zxr-direct.conf` and `zxr-ddl-bridge.service` are ZxR-only and
  must not be installed for Z/Zx/Z SE.

The test must `exit 77` unless `Z_FAMILY_TESTS=1` and the card is bound by
`snd-hda-codec-creative`. Running it on the stock `snd_hda_intel`/`ca0132`
card would compare the wrong map.

---

## Appendix — Why the 82 count

82 is the Z/Zx/Z SE `scontrols` count when the planned `Input Select` is
present, before `Card Model` (iface CARD) and before the optional Zx
`Headphone Jack`. The ZxR reference is 85 `scontrols`
(83 core/effect/playback + 2 optical) plus `Card Model`; Z3 removes
`Direct Output`, `ACM 600 Ohm Gain`, `Rear RCA In Mute Switch` and
`Headphone Jack` (4) and adds `Input Select` (1): 85 - 4 + 1 = 82. If Zx
gets `Headphone Jack`, it is 83.
