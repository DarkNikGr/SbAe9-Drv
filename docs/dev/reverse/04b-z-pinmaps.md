# 04b — Exact Z-family pin/GPIO/DAC implementation data (0075)

Status: static extraction, no hardware run, no driver edits. This file turns
[04-hardware.md](04-hardware.md) into initializer-grade data for
`cards/z/z.h` / `cards/z/z_cards.c`. It uses the **6.0.102.0075** INF/INI,
which is newer than the 0074 INF used by 04.

## 0. Sources and verification

| Tag | Path / identity |
|---|---|
| `INF75` | `/tmp/opencode/zxr0075/pf/Creative/Sound Blaster Z Series Driver/SBZZxRDriver/Driver/ctHda.inf` — extracted with `innoextract -s -d /tmp/opencode/zxr0075 /home/darknik/work/zxr-v2-win/master_x/tmp/ZDriver/SBZxRDriverInstaller.exe`; sha256 `ec3b57aabe9f6a58310cbeb4d8238bd7af513d14865b0fae8e768ef04a17c2f3`; `DriverVer=12/01/2020, 6.0.102.0075` (`:17`) |
| `INI75` | same directory, `ctHda.ini`; sha256 `308e0d1970073adf950a2d3dc4a1833ef1e2d34505e7651f2661c458ca9522a6`; `Ver=1.02.0075` (`:6`) |
| `INF74` | `/home/darknik/work/zxr-v2-win/release/SBZxRDriverInstaller_x/pf/Creative/Sound Blaster Z Series Driver/SBZZxRDriver/Driver/ctHda.inf` — 0074 INF, used only for the 0074→0075 diff |
| `INF14` | `/home/darknik/work/zxr-v2-win/cd/Audio/program files/Creative/Sound Blaster Z-Series/Program/Driver/ctHda.inf` — 2014 `6.0.102.0032`; `grep -c "PinConfig\11020027"` → `0` |
| `CA617` | upstream `sound/hda/codecs/ca0132.c`, Linux `v6.17`, local copy `/tmp/opencode/ca0132_617.c`; no in-tree source exists on this host (`find /usr/src /home/darknik/work -name patch_ca0132.c` → empty) |
| `ZXR` | `/home/darknik/work/zxr-final/cards/z/zxr/` — the working ZxR reference |
| `ZH` | `/home/darknik/work/zxr-final/cards/z/z.h` — current family header |
| `ZC` | `/home/darknik/work/zxr-final/cards/z/z_cards.c` — current populated Z card table; audit in §10 |

`diff -u INF74 INF75` changes **only** `DriverVer`; `diff -u INI74 INI75`
changes **only** `Ver=`. Therefore every line number below is also valid for
0074. The 0075 INF/INI contain no pin/GPIO/DAC changes relative to 0074
(`docs/dev/reverse/01-windows-packages.md:83–90`).

`INI75` has **no hardware values**: only `[Device10K1] VEN_1102&DEV_0011`
(`:1–2`), `Ver` (`:6`), and the install mapping `[Mapper]` (`:134–152`). All
pin/GPIO/DAC data is in `INF75`.

Line references are `nl -ba` line numbers; a text INF has no meaningful byte
offsets. `[E]` = quoted, `[D]` = decoded, `[?]` = unknown.

## 1. New findings vs 04

1. **`0027` has no `PinConfig` block at all** in 0075 and 2014
   (`grep -c 'PinConfig\11020027' INF75` → `0`; `INF14` → `0`; `INF75:689–731` contains
   only `0023`, `0024`, `0025`, `0028`). It therefore inherits the global
   `[PinConfig.AddReg]` block (`INF75:667–684`). The inherited values have
   the **same default-device / connection-type / location** as the `0023`
   overrides for `0x0b/0x0f/0x10/0x11/0x12`; only **color** and
   **sequence** differ (association is identical). Treat it as a functional alias of Z for routing, but
   capture `GET_CONFIG_DEFAULT` to confirm (§11).
2. **In-tree `sbz_pincfgs[]` does not exactly match the 0075 Z block.**
   `0x0e` is `0x01c510f0` in-tree but `0x01c520f0` in the INF: that changes
   the default device from `0x1` (Speaker) to `0xc` (S/PDIF In). `0x11` is
   `0x01017014` in-tree but `0x01017011` in the INF (sequence 4 vs 1).
   The ZxR table matches the INF exactly. Details in §3.4.
3. **The in-tree Z output switch toggles GPIO pin 1 on every
   speakers/headphones change**, while the INF names pin 1
   `ExternalDAC_192KSR_SelPin` (192 kHz range select). This is a real
   semantic conflict, not just a rename: capture needed before copying
   `{7,4,1}` into the Z board ops (§4.4, §11).
4. **`Asi*Pin` entries are not GPIO lines.** The Windows GPIO parser's
   descriptor list (`06-gpio-relay.md:140–210`) does not contain
   `AsiBClkPin/AsiSyncPin/AsiSDO0Pin/AsiMClkPin/AsiSDO1Pin`; they are a
   separate ASI/I2S pin-mux group. Do not merge them into the GPIO map.
5. **`ConfigEx` is identical for Z-base and the global block**, and differs
   only for ZxR at `0x10` (`0x14` vs `0x04`). It has no standard HDA verb;
   it is Windows-driver-private.

## 2. Card identity and the current `z_cards[]`

`INF75` controller rows: `:44–50` (x86), `:63–69` (x64); codec rows:
`:53–59`, `:72–78`. Names: `:1194–1201`. `INI75` mapping: `:137–151`.

| `z_card_desc.id` | PCI SSID | Codec SSID | INF name line | `name` | `driver_id` |
|---|---|---|---|---|---|
| `Z_CARD_Z` | `0x0023` | `0x11020023` | `:45`, `:53`, `:1195` | `Sound Blaster Z` | `SB-Z` |
| `Z_CARD_Z` | `0x0024` | `0x11020024` | `:46`, `:54`, `:1195` | `Sound Blaster Z` | `SB-Z` |
| `Z_CARD_Z` | `0x0027` | `0x11020027` | `:48`, `:56`, `:1195` | `Sound Blaster Z` | `SB-Z` |
| `Z_CARD_ZX` | `0x0025` | `0x11020025` | `:47`, `:55`, `:1197` | `Sound Blaster Zx` | `SB-Zx` |
| `Z_CARD_ZSE` | `0x0028` | `0x11020028` | `:49`, `:57`, `:1198` | `Sound Blaster Z SE` | `SB-ZSE` |
| `Z_CARD_ZXR` | `0x0033` | `0x11020033` | `:50`, `:58`, `:1200` | `Sound Blaster ZxR` | `SB-ZxR` |
| — (codec only) | — | `0x1102003F` | `:59`, `:1201` | `Sound Blaster ZxR DBpro` | — |

`0010` is intentionally **not** a `z_cards[]` row: `INF75:44` labels it
`Sound Blaster Z`, but 2014 labelled it Recon3D and `0x11020010` is a
Recon3D codec (`INF14:83`). A `0010` card must be selected by its codec SSID,
not by `pci_subsys`. `z_card_by_pci(0x0010)` returning NULL is correct;
`z_card_by_codec(0x11020023/24/27)` covers a Z that happens to use `0010`.

`ZC:45–74` already models the three Z PCI/codec pairs as three rows with the
same `id`; that is the right shape because `0027` needs a different
`pincfg` (§3). The DBpro is not a PCI row (`003F` is a codec), so it must be
a sub-descriptor of `Z_CARD_ZXR`, not an entry in `z_cards[]`.

### 2.1 Encoding map (INF data -> HDA/CA0113 access)

| Data class | Example INF key | Applied as | Scope |
|---|---|---|---|
| `Config_<NID>` | `PinConfig\11020023,Config_0B` | `AC_VERB_SET_CONFIG_DEFAULT_BYTES_0..3` (`0x71c..0x71f`) at pin NID; `snd_hda_apply_pincfgs()` (`CA617:9723/9727`) | C |
| `ConfigEx_<NID>` | `PinConfig\11020023,ConfigEx_0B` | no standard HDA verb; Windows-driver-private (`INF75:668–750`) | C |
| GPIO path 0 | `CodecConfig\11020023,ExternalDACReset_Pin` | NID 1 `SET_GPIO_DATA 0x715`, `SET_GPIO_DIRECTION 0x717`, `SET_GPIO_MASK 0x716`; reads `0xf15/0xf16/0xf17` (`06-gpio-relay.md:220–245`) | C |
| GPIO path 1 | `CodecConfig\11020023,Front_MutePin` | CA0113 `BAR2+0x320`: low byte pin, bit 8 value (`CA617:3655–3665`) | C |
| DAC2PORT | not in INF | NID `0x15`, `0x717`=param `0x0d`, `0x718`=value (EX path; `CA617:1795–1813`, `4719`) | C |
| `AltDACMapping` | `CodecConfig\11020023,AltDACMapping` | route-table selection, no single verb (`14-routing:130–180`) | Z3 |
| Optical pin | `PinConfig` NID `0x0c/0x0d/0x0e` | `SET_PIN_WIDGET_CONTROL 0x707` at the pin NID (`ZXR/zxr_pcm.c:1100/1156`) | C |
| Jack sense | not in INF | `GET_PIN_SENSE 0xf09` at `0x0f/0x10/0x12`; `SET_UNSOLICITED_ENABLE 0x708` if used | C |
| Speaker delay | `CalibDelay` | DSP `0x96` request `0x31..0x36`, float seconds (`CA617:658–663`, `7806–7809`) | C |
| ADC/DAC node | not in INF | converter NIDs `0x02..0x0a`; stream-format/channel verbs on the converter (`CA617:9704–9822`) | F/C |

All values in §3 are card data (`C`); the family helper applies them. The
GPIO **transport** is family-shared (`F`), the pin map is `C`/`Z3`.

## 3. `PinConfig` — effective values per card

### 3.1 Raw config matrix

Each cell is `value@INF75-line`. `*` = inherited from the global block
`INF75:667–684` because the card has no override.

| NID | Z `0023` | Z `0024` | Z `0027` | Zx `0025` | Z SE `0028` | ZxR `0033` |
|---|---|---|---|---|---|---|
| `0x0b` | `0x01017010@689` | `0x01017010@700` | `0x01014110@667*` | `0x01017010@711` | `0x01017010@722` | `0x01047110@733` |
| `0x0c` | `0x014510f0@669*` | `0x014510f0@669*` | `0x014510f0@669*` | `0x014510f0@669*` | `0x014510f0@669*` | `0x414510f0@735` |
| `0x0d` | `0x014510f0@671*` | `0x014510f0@671*` | `0x014510f0@671*` | `0x014510f0@671*` | `0x014510f0@671*` | `0x014510f0@737` |
| `0x0e` | `0x01c520f0@673*` | `0x01c520f0@673*` | `0x01c520f0@673*` | `0x01c520f0@673*` | `0x01c520f0@673*` | `0x41c520f0@739` |
| `0x0f` | `0x0221701f@691` | `0x0221701f@702` | `0x0221401f@675*` | `0x0221701f@713` | `0x0221701f@724` | `0x0122711f@741` |
| `0x10` | `0x01017012@693` | `0x01017012@704` | `0x01016011@677*` | `0x01017012@715` | `0x01017012@726` | `0x01017111@743` |
| `0x11` | `0x01017011@695` | `0x01017011@706` | `0x01013014@679*` | `0x01017011@717` | `0x01017011@728` | `0x01017114@745` |
| `0x12` | `0x01a170f0@697` | `0x01a170f0@708` | `0x01a190f0@681*` | `0x01a170f0@719` | `0x01a170f0@730` | `0x01a271f0@747` |
| `0x13` | `0x908700f0@683*` | `0x908700f0@683*` | `0x908700f0@683*` | `0x908700f0@683*` | `0x908700f0@683*` | `0x908700f0@749` |

`INF75:686–687` is `PinConfig\11020016` and is **not** a Z card; ignore it.
`0x0c/0x0d/0x0e/0x13` are global defaults for every Z/Zx/Z SE card; only the
ZxR overrides them. `0x0027` has no per-card block at all.

### 3.2 `ConfigEx` matrix

`ConfigEx_<NID>` is a separate registry value next to each `Config_<NID>`
(`INF75:668–750`). It is used by `ctHda.sys`, not written by an HDA pin
config verb.

| NID | Z-base (`0023/24/25/28`) | Z `0027` (global) | ZxR `0033` |
|---|---|---|---|
| `0x0b` | `0x00000002@690` | `0x00000002@668` | `0x00000002@734` |
| `0x0c` | `0x00000004@670` | `0x00000004@670` | `0x00000004@736` |
| `0x0d` | `0x00000006@672` | `0x00000006@672` | `0x00000006@738` |
| `0x0e` | `0x00000005@674` | `0x00000005@674` | `0x00000005@740` |
| `0x0f` | `0x00000002@692` | `0x00000002@676` | `0x00000002@742` |
| `0x10` | `0x00000014@694` | `0x00000014@678` | **`0x00000004@744`** |
| `0x11` | `0x00000083@696` | `0x00000083@680` | `0x00000083@746` |
| `0x12` | `0x00000051@698` | `0x00000051@682` | `0x00000051@748` |
| `0x13` | `0x00000000@684` | `0x00000000@684` | `0x00000000@750` |

Z-base and global `ConfigEx` are identical. ZxR differs only at `0x10`
(`0x14` vs `0x04`). The meaning of these values is not decoded in the
artifacts; do not add `cfg_ex` to `struct z_pincfg` for Linux until a consumer
is proven. If it is added, it belongs beside the matching `cfg` entry.

### 3.3 Decoded config-default fields

Decoder: connectivity `31:30`, location `29:24`, default device `23:20`,
connection type `19:16`, color `15:12`, association `7:4`, sequence `3:0`
(kernel `AC_DEFCFG_*` layout).

**Z-base (`0023/0024/0025/0028`)**

| NID | raw | conn | loc | dev | ctype | color | assoc | seq | INF role comment |
|---|---|---|---|---|---|---|---|---|---|
| `0x0b` | `01017010` | jack | `1` rear | `0` LineOut | `1` 1/8" | `7` | `1` | `0` | Port G LineOut Front L/R |
| `0x0c` | `014510f0` | jack | `1` rear | `4` SPDIFOut | `5` optical | `1` | `f` | `0` | SpdifOut1 |
| `0x0d` | `014510f0` | jack | `1` rear | `4` SPDIFOut | `5` optical | `1` | `f` | `0` | DigitalOut |
| `0x0e` | `01c520f0` | jack | `1` rear | `c` SPDIFIn | `5` optical | `2` | `f` | `0` | SpdifIn |
| `0x0f` | `0221701f` | jack | `2` front | `2` HPOut | `1` 1/8" | `7` | `1` | `f` | Port A BackPanel HP |
| `0x10` | `01017012` | jack | `1` rear | `0` LineOut | `1` 1/8" | `7` | `1` | `2` | Center/LFE or FP Hp |
| `0x11` | `01017011` | jack | `1` rear | `0` LineOut | `1` 1/8" | `7` | `1` | `1` | LineMicIn2 / Rear L/R |
| `0x12` | `01a170f0` | jack | `1` rear | `a` MicIn | `1` 1/8" | `7` | `f` | `0` | LineIn1 |
| `0x13` | `908700f0` | fixed | `10` | `8` (WUH) | `7` other-analog | `0` | `f` | `0` | WUHIn |

**Z `0027` (global fallback)**

| NID | raw | conn | loc | dev | ctype | color | assoc | seq |
|---|---|---|---|---|---|---|---|---|
| `0x0b` | `01014110` | jack | `1` rear | `0` LineOut | `1` 1/8" | `4` | `1` | `0` |
| `0x0c` | `014510f0` | jack | `1` rear | `4` SPDIFOut | `5` optical | `1` | `f` | `0` |
| `0x0d` | `014510f0` | jack | `1` rear | `4` SPDIFOut | `5` optical | `1` | `f` | `0` |
| `0x0e` | `01c520f0` | jack | `1` rear | `c` SPDIFIn | `5` optical | `2` | `f` | `0` |
| `0x0f` | `0221401f` | jack | `2` front | `2` HPOut | `1` 1/8" | `4` | `1` | `f` |
| `0x10` | `01016011` | jack | `1` rear | `0` LineOut | `1` 1/8" | `6` | `1` | `1` |
| `0x11` | `01013014` | jack | `1` rear | `0` LineOut | `1` 1/8" | `3` | `1` | `4` |
| `0x12` | `01a190f0` | jack | `1` rear | `a` MicIn | `1` 1/8" | `9` | `f` | `0` |
| `0x13` | `908700f0` | fixed | `10` | `8` (WUH) | `7` other-analog | `0` | `f` | `0` |

The functional fields (`conn`, `loc`, `dev`, `ctype`) are identical to
Z-base for every analog NID. The differences are color (`4/6/3/9` vs `7`) and
sequence at `0x10`/`0x11` (`1/4` vs `2/1`); association is identical. So `0027` can use the Z
routing; writing the global dwords instead is a parity question, not a
functional one. `[D]`

**ZxR `0033`**

| NID | raw | conn | loc | dev | ctype | color | assoc | seq | INF role comment |
|---|---|---|---|---|---|---|---|---|---|
| `0x0b` | `01047110` | jack | `1` rear | `0` LineOut | `4` RCA | `7` | `1` | `0` | Port G LineOut Front L/R |
| `0x0c` | `414510f0` | **none** | `1` rear | `4` SPDIFOut | `5` optical | `1` | `f` | `0` | SpdifOut1 — Disabled |
| `0x0d` | `014510f0` | jack | `1` rear | `4` SPDIFOut | `5` optical | `1` | `f` | `0` | DigitalOut |
| `0x0e` | `41c520f0` | **none** | `1` rear | `c` SPDIFIn | `5` optical | `2` | `f` | `0` | SpdifIn — Disabled |
| `0x0f` | `0122711f` | jack | `1` rear | `2` HPOut | `2` 1/4" | `7` | `1` | `f` | Port A BackPanel HP |
| `0x10` | `01017111` | jack | `1` rear | `0` LineOut | `1` 1/8" | `7` | `1` | `1` | Center/LFE or FP Hp |
| `0x11` | `01017114` | jack | `1` rear | `0` LineOut | `1` 1/8" | `7` | `1` | `4` | LineMicIn2 / Rear L/R |
| `0x12` | `01a271f0` | jack | `1` rear | `a` MicIn | `2` 1/4" | `7` | `f` | `0` | LineIn1 |
| `0x13` | `908700f0` | fixed | `10` | `8` (WUH) | `7` other-analog | `0` | `f` | `0` | WUHIn |

`0x0c/0x0e` are explicitly disconnected (`conn=1`). `0x0d` remains a jack
(`conn=0`) but the manual's main-board list has no optical/coax connector
for it (`04-hardware.md:209–216`); capture needed.

### 3.4 In-tree `ca0132` comparison

`CA617:1207–1219` (`sbz_pincfgs[]`) and `CA617:1222–1234`
(`zxr_pincfgs[]`), applied at `CA617:9723`/`9727` through
`snd_hda_apply_pincfgs()`. The pin-config verbs are
`AC_VERB_SET_CONFIG_DEFAULT_BYTES_0..3` (`0x71c..0x71f`) at each pin NID.

| NID | Z inf | Z in-tree | Decode difference | Action |
|---|---|---|---|---|
| `0x0e` | `0x01c520f0` | `0x01c510f0` | default device `0xc` S/PDIF In → `0x1` Speaker | **fix** in-tree table |
| `0x11` | `0x01017011` | `0x01017014` | sequence `1` → `4`; same dev/ctype | fix for parity |
| `0x18` | not in INF | `0x50d000f0` | extra N/A pin | keep only if codec default needs it; not an INF Z value |
| ZxR `0x0b–0x13` | — | exact match | none | use as-is |
| ZxR `0x18` | not in INF | `0x50d000f0` | extra N/A pin | same note |

The Z in-tree table is otherwise the `0023` override set. It cannot serve
`0027` verbatim because `0027` has no override; use the `z_pincfg_z27[]`
array in §10.3.

## 4. GPIO map

### 4.1 Line map per variant

| Variant | GPIO block lines (`INF75`) |
|---|---|
| Z `0023` | `760–765` |
| Z `0024` | `767–772` |
| Z `0025` | `774–779` |
| Z `0027` | `781–786` |
| Z SE `0028` | `789–794` |
| ZxR `0033` | `797–811` (starts with the ASI mux entries) |

All five Z-group blocks are byte-identical (6 entries each). The ZxR block
has 15 entries: 5 `Asi*` mux + 6 GPIO outputs + 4 not-fitted mux entries.

### 4.2 Function table — Z / Zx / Z SE

`INF75:760–794`. Decode from `06-gpio-relay.md:140–210`: low byte = pin,
bits `23:16` = path flag (`0` = HDA NID 1 verbs, `1` = CA0113 BAR2),
bit 24 = input, bit 25 = invert.

| Function | Raw (all 5 Z blocks) | Line | Pin | Path | Dir | Inv | Logical level | Scope |
|---|---|---|---|---|---|---|---|---|
| `AntiPop_MutePin` | `0x00000000` | `760/767/774/781/789` | 0 | 0 | out | 0 | `?` (likely anti-pop assert; capture) | Z3 |
| `ExternalDACReset_Pin` | `0x00000005` | `761/768/775/782/790` | 5 | 0 | out | 0 | `0`=reset, `1`=run `[D]` | Z3 |
| `ExternalDAC_192KSR_SelPin` | `0x00000001` | `762/769/776/783/791` | 1 | 0 | out | 0 | `1`=192 kHz, `0`=96 kHz `[D]` | Z3 |
| `FP_DetectPin` | `0x03010002` | `763/770/777/784/792` | 2 | 1 | **in** | 1 | plug polarity `?` | Z3 |
| `Front_MutePin` | `0x00010007` | `764/771/778/785/793` | 7 | 1 | out | 0 | `1`=mute, `0`=unmute `[E]` | Z3 |
| `HPAMP_SHDNPin` | `0x02010004` | `765/772/779/786/794` | 4 | 1 | out | 1 | `1`=amp enabled, `0`=shutdown `[D]` | Z3 |

`[E]` for Front_Mute comes from `CA617:1411–1430`: speakers write pin7=0,
headphones pin7=1, i.e. 1 mutes the front amp. `[D]` for the reset/192K
levels comes from the analogous ZxR Windows sequence (`06-gpio-relay.md:4.4`)
and is not measured on a Z.

### 4.3 Function table — ZxR

`INF75:797–811`.

| Function | Raw | Line | Pin | Path | Dir | Inv | Logical level | Scope |
|---|---|---|---|---|---|---|---|---|
| `AsiBClkPin` | `0x00000000` | `797` | 0 | — | mux | — | ASI pin-mux, not GPIO `[?]` | C |
| `AsiSyncPin` | `0x00000001` | `798` | 1 | — | mux | — | ASI pin-mux, not GPIO `[?]` | C |
| `AsiSDO0Pin` | `0x00000002` | `799` | 2 | — | mux | — | ASI pin-mux, not GPIO `[?]` | C |
| `AsiMClkPin` | `0x00000003` | `800` | 3 | — | mux | — | ASI pin-mux, not GPIO `[?]` | C |
| `AsiSDO1Pin` | `0x00000005` | `801` | 5 | — | mux | — | ASI pin-mux, not GPIO `[?]` | C |
| `ExternalDACReset_Pin` | `0x00010000` | `802` | 0 | 1 | out | 0 | `0`=reset, `1`=run `[E]` | C |
| `HPLoad_SelPin` | `0x00010001` | `803` | 1 | 1 | out | 0 | `1`=600 Ω, `0`=low `[E]` | C |
| `Front_MutePin` | `0x02010002` | `804` | 2 | 1 | out | 1 | `1`=unmuted, `0`=muted `[E]` | C |
| `Surround_MutePin` | `0x02010003` | `805` | 3 | 1 | out | 1 | `1`=unmuted, `0`=muted `[E]` | C |
| `ExternalDAC_192KSR_SelPin` | `0x00010004` | `806` | 4 | 1 | out | 0 | `1`=192 kHz, `0`=96 kHz `[E]` | C |
| `HP_MutePin` | `0x02010005` | `807` | 5 | 1 | out | 1 | `1`=unmuted, `0`=muted `[E]` | C |
| `FPHPCenterLFE_SelPin` | `0xFFFFFFFF` | `808/810` | — | — | — | — | not fitted | — |
| `RearLineMicFPMic_SelPin` | `0xFFFFFFFF` | `809` | — | — | — | — | not fitted | — |
| `FPMicFPAux_SelPin` | `0xFFFFFFFF` | `811` | — | — | — | — | not fitted | — |

`[E]` for ZxR levels: `ZXR/zxr_seq.c:1233–1237` (HP: 0x002, 0x103, 0x105),
`ZXR/zxr_seq.c:1268–1271` (Speakers: 0x005, 0x103, 0x102);
`ZXR/zxr_core.c:432–436` (HPLoad); `06-gpio-relay.md:4.4` (reset/192K).
The ASI entries are **not** in the Windows GPIO parser's 16-line descriptor
table (`06-gpio-relay.md:140–210`), so their low bytes are not safe to use as
GPIO pins. Treat them as an I2S pin-mux group until captured.

### 4.4 Transport and the pin-1 conflict

- Z path-0 pins (`0`, `1`, `5`) should use the standard HDA GPIO verbs at NID
  1: `SET_GPIO_DATA 0x715`, `SET_GPIO_DIRECTION 0x717`, `SET_GPIO_MASK
  0x716`; reads `0xf15/0xf16/0xf17` (`06-gpio-relay.md:220–245`).
- Z path-1 pins (`2`, `4`, `7`) and all ZxR output pins use the CA0113
  register `BAR2+0x320`: `value = pin | (level << 8)`, read-back echoes the
  command (`CA617:3655–3665`; `ZXR/zxr_core.c:419–429`).
- The in-tree driver writes **all** Z pins through `0x320`
  (`CA617:3655–3665`), including the path-0 pins 0/1/5. This works on the
  ZxR but is unproven on a Z; capture §11 item 3.
- The in-tree Z output switch (`CA617:1411–1430`) writes:
  `speakers {pin7=0,pin4=1,pin1=1}`, `headphones {pin7=1,pin4=1,pin1=0}`.
  Pin 1 is `ExternalDAC_192KSR_SelPin` in the INF, yet it is toggled per
  output, not per sample rate. Do **not** copy this table into the Z board
  ops until the pin-1 semantics are captured. In particular, the ZxR output
  switch (`{2,3,5}`) does not touch its 192KSR pin, which is the expected
  behaviour for a rate-select line.

## 5. DAC / ADC map

### 5.1 DAC path flags (`INF75:814–837`)

| Flag | Z `0023` | Z `0024` | Z `0027` | Zx `0025` | Z SE `0028` | ZxR `0033` |
|---|---|---|---|---|---|---|
| `UseSPDIFDAC` | `1@814` | `1@818` | `1@826` | `1@822` | `1@830` | `1@834` |
| `UseI2SDAC` | absent | absent | absent | absent | absent | `1@835` |
| `UseAltDACMapping` | `1@815` | `1@819` | `1@827` | `1@823` | `1@831` | `0@836` |
| `AltDACMapping` | `0xff010200@816` | `0xff010200@820` | `0xff010200@828` | `0xff010200@824` | `0xff010200@832` | `0xff010200@837` |

`UseAltDACMapping=1` selects the Windows `0x22864` route; 14-routing decodes
its INF value `0xff010200` to DSP destinations `E0/E1/E4/E5/E2/E3`
(`14-routing:130–180`, `280–300`). This is a **route-table selection**, not
a register; no single verb writes it. `UseI2SDAC=1` is ZxR-only and selects
the PCM1794A/PCM1798 I2S path.

### 5.2 `DAC2PORT` (ChipIO param `0x0d`)

Not in the INF; the values are the in-tree reference (`CA617:1411–1453`):

| Card | Speakers | Headphones | In-tree |
|---|---|---|---|
| Z / Zx / Z SE | `0x18` | `0x12` | `CA617:1411–1430` |
| ZxR | `0x24` | `0x21` | `CA617:1433–1453` |

Encoding: `chipio_set_control_param(codec, 0x0d, value)`
(`CA617:1795–1813`). Because all four values are `>= 8`, the EX path is
used: NID `0x15` (`WIDGET_CHIP_CTRL`), verb `0x717` (`PARAM_EX_ID_SET`) =
`0x0d`, then verb `0x718` (`PARAM_EX_VALUE_SET`) = value
(`CA617:865–880`, `1804–1813`). The ZxR driver does this at
`ZXR/zxr_seq.c:1237`/`1269` and `1308`.

The Z **Direct** DAC2PORT (if any) is not in the in-tree table; only
speakers/headphones are known. Capture needed (§11 item 4).

### 5.3 ADC / converter map

| Item | Z / Zx / Z SE | ZxR codec 1 | ZxR codec 2 (DBpro) | Source |
|---|---|---|---|---|
| DAC widget NIDs | `0x02/0x03/0x04` | `0x02/0x03/0x04` | `0x02/0x03/0x04` | `CA617:9704–9706` |
| ADC mic | `0x07` rear mic/line-in | `0x07` mic | — | `CA617:9775–9785`, `9805–9810` |
| ADC front mic | `0x08` (`if no DSP`) | `0x08` **not connected** | — | same |
| ADC WUH | `0x0a` | `0x0a` | — | same |
| Input pins | `0x12` (rear mic/line), `0x13` (WUH) | `0x12`, `0x13` | `0x11` RCA aux in | `CA617:9780–9810`, `9815–9822` |
| Optical ADC | — | — | `0x09` | `CA617:9815–9822`; `ZXR/zxr_pcm.c:1189–1201` |
| Digital out/in NID | `0x05/0x09` | `0x05/0x09` | `0x05/0x09` | `CA617:9784–9786`, `9815–9822` |
| WUH pin | `0x13` | `0x13` | — | `INF75:683`, `749` |

The Z front-mic ADC `0x08` exists in the in-tree table but is explicitly
"only if no DSP" (`CA617:9780`). The ZxR says "Not connected, no front mic"
(`CA617:9805`). The DBpro ADC `0x08` is the RCA aux input, not a front mic.

## 6. Clock and delay values

### 6.1 Speaker calibration delay

| Card | INF key | Raw | Decoded | INF line | In-tree |
|---|---|---|---|---|---|
| Z `0023` | `CalibDelay\FrontLR` | `0x000000c6` | 198 µs | `911` | `sbz_default_delay_values[0..1] = 0x394f9e38` (`CA617:7753–7756`) |
| Z `0024` | same | `0x000000c6` | 198 µs | `914` | same |
| Z `0027` | same | `0x000000c6` | 198 µs | `920` | same |
| Zx `0025` | same | `0x000000c6` | 198 µs | `917` | same |
| Z SE `0028` | same | `0x000000c6` | 198 µs | `923` | same |
| ZxR `0033` | `CalibDelay\CSubLR`, `RearLR` | `0x000000dc` each | 220 µs | `935–936` | `zxr_default_delay_values[2..5] = 0x3966afcd` (`CA617:7758–7761`) |

The six values are written in channel order **FL, FR, C, LFE, RL, RR**
(`SPEAKER_TUNING_FRONT_LEFT_DELAY=0x31` … `REAR_RIGHT_DELAY=0x36`,
`CA617:658–663`, `7806–7809`). Therefore:

- Z / Zx / Z SE: `{198,198,0,0,0,0}` µs.
- ZxR: `{0,0,220,220,220,220}` µs.

A single `unsigned int calib_delay_us` (`ZH:54`) cannot express this; see
§10.2. `MSSpeakerSync=0` is present for every card (`INF75:910/913/916/919/922/934`)
but is a user-mode service policy, not a hardware value.

### 6.2 RCA/SRC clock (ZxR only; Z unknown)

| Item | Value | Source |
|---|---|---|
| RCA SRC clock register | `0x18a020` | `ZXR/zxr_seq.c:1366` |
| 96 kHz | `0x43` | `ZXR/zxr_seq.c:1367`, `1668` |
| 192 kHz | `0x83` | `ZXR/zxr_seq.c:1368`; shutdown `ZXR/zxr_core.c:2198` |
| Z equivalent | **unknown** | no Z capture; §11 item 6 |

### 6.3 ZxR/Z3 DSP clock and MMIO differences

| Item | Z / Zx / Z SE (`QUIRK_SBZ`) | ZxR (`QUIRK_ZXR`) | Source |
|---|---|---|---|
| CA0113 MMIO init tmp | `0x00820680`, `0x00000083` | `0x00880480`, `0x00000080` | `CA617:9282–9324` |
| MMIO data table | `ca0113_mmio_init_data_sbz` | `ca0113_mmio_init_data_zxr` (index 2: `0x03`→`0x00`; index 6: `0xc1`→`0x01`) | `CA617:9247–9264` |
| Pre-DSP `0x01c` | `0x00820680` twice | — | `CA617:9168–9172` |
| Pre-DSP `0x18b0a4` | `0x000000c2` | — | `CA617:9174` |
| Pre-DSP pin `0x11` | `SET_PIN_WIDGET_CONTROL 0x44` | — | `CA617:9176–9177` |
| ZxR `0x189000/0x18900c` | — | `0x0001f100` (50 ms apart) | `CA617:9215–9218` |
| ZxR exram `0xfa92` | — | `0x22` (RET) | `CA617:9225` |
| ZxR PLL `0x51` | — | `0x98` | `CA617:9227` |
| ZxR `0x725` / ASI param | — | `0x82` / `3` | `CA617:9229–9230` |
| ZxR `0x18902c` | — | `0` then `3` | `CA617:9232–9234` |
| ZxR PLL PMU pairs | — | `0x43=0x08, 0x40=0x0c, 0x41=0x0b, 0x42=0x07, 0x45=0x0d` | `CA617:9210–9213`, `9236–9237` |

These are card/group data, not family constants. The ZxR PLL block exists
because the surround DACs are alternative I2S converters (`CA617:9206–9208`).

## 7. Optical path

| Card | Optical out | Optical in | INF/config | Current driver |
|---|---|---|---|---|
| Z / Zx / Z SE | codec 1, `0x0c` (`SpdifOut1`) and/or `0x0d` (`DigitalOut`); physical jack **unknown** | codec 1, `0x0e` (`SpdifIn`) | `INF75:669/671/673` global; per-card overrides do not change them | none; planned `Z_CAP_MAIN_OPTICAL` |
| ZxR | codec 2, `0x0c` | codec 2, `0x0e` | codec 1 `0x0c/0x0e` disabled (`INF75:735/739`); codec 1 `0x0d` enabled (`737`) but no main-board connector | PCM 4/5 out (`ZXR/zxr_pcm.c:1189–1196`), PCM 3 in (`:1189–1201`) |
| ZxR DBpro | codec 2, `0x0c` | codec 2, `0x0e` | no `PinConfig\1102003F` block in `INF75` | `ZXR/zxr_pcm.c` uses `0x0c/0x0e`; `0x11` RCA in |

Optical verbs: `SET_PIN_WIDGET_CONTROL 0x707` at the pin NID
(`ZXR/zxr_pcm.c:1100`, `1156`); the digital converter is NID `0x05` out /
`0x09` in (`CA617:9784–9786`).

For Z, the two output widgets `0x0c` and `0x0d` are both configured as
optical S/PDIF out. The INF does not say which one is the physical TOSLINK.
Do not pick one in `z_cards[]` until a loopback identifies it; represent both
as `optical_out_nid` + `optical_out_nid_alt` and default the PCM to the one
that captures a signal (§11 item 2).

## 8. Jack / relay / 600 Ω / 192KSR summary

| Feature | Z / Zx / Z SE | ZxR | Scope |
|---|---|---|---|
| Front output pin | `0x0b` (3.5 mm, LineOut) | `0x0b` (RCA, LineOut) | C |
| HP pin | `0x0f` (3.5 mm, HPOut; INF says BackPanel but loc=`2` front) | `0x0f` (6.3 mm, HPOut, loc=`1` rear) | C |
| Center/LFE / ACM HP | `0x10` (3.5 mm) | `0x10` (3.5 mm, ACM HP/C-LFE) | C |
| Rear / line-mic | `0x11` (3.5 mm) | `0x11` (3.5 mm) | C |
| Mic / line in | `0x12` (3.5 mm, MicIn) | `0x12` (6.3 mm, MicIn) | C |
| WUH | `0x13` fixed/internal | `0x13` fixed/internal | F |
| Front mute | GPIO 7, active-high (`1`=mute) | GPIO 2, active-low (`1`=unmuted) | C |
| Surround mute | — | GPIO 3, active-low | C |
| HP mute / shutdown | GPIO 4 `HPAMP_SHDN`, inverted (`1`=on) | GPIO 5 `HP_Mute`, active-low | C |
| 600 Ω load | — | GPIO 1 `HPLoad_Sel`, `1`=600 Ω | C |
| 192KSR | GPIO 1 `ExternalDAC_192KSR_Sel` | GPIO 4 `ExternalDAC_192KSR_Sel` | C (pin differs) |
| External DAC reset | GPIO 5 | GPIO 0 | C |
| Anti-pop | GPIO 0 | — | Z3 |
| FP detect | GPIO 2 input | — (pin sense only) | Z3 |
| Jack sense | GPIO 2 input + `GET_PIN_SENSE 0xf09`? | `GET_PIN_SENSE 0xf09` only | C |
| 5.1 relays | none (only front mute + HP amp) | front/surround/HP relays | C |
| DBpro | — | codec 2 `003F`, CAD 2, PCM 3/5/6 | C |

`0x0f` on Z/Zx/Z SE decodes `loc=2` (front) while the INF comment says
"BackPanel HP". This is an INF inconsistency; the jack could be front-panel
on some Z variants or the default is inherited. Capture `GET_CONFIG_DEFAULT`
and the physical jack before deciding whether to rewrite `0x0f`.

## 9. Machine-readable per-card summary

One row per PCI/codec variant. `pincfg_lines` / `gpio_lines` / `dacmap_lines`
/ `delay_lines` are `INF75` line numbers. `out_*` and `delay` are
semicolon-separated.

```csv
card,pci_subsys,codec_ssid,pincfg_set,pincfg_lines,gpio_lines,dacmap_lines,delay_lines,out_pins,out_spk,out_hp,dac2port_spk,dac2port_hp,delay_us_FL_FR_C_LFE_RL_RR,alt_dacmap,optical_cad,optical_out_nid,optical_in_nid,dbpro,600ohm,192ksr_pin,caps
Z0023,0x0023,0x11020023,zbase,689-698,760-765,814-816,911,7;4;1,0;1;1,1;1;0,0x18,0x12,198;198;0;0;0;0,0xff010200,1,0x0c|0x0d,0x0e,no,no,1,MAIN_OPTICAL|ALT_DACMAP|HPAMP_SHDN|192KSR|FP_DETECT
Z0024,0x0024,0x11020024,zbase,700-709,767-772,818-820,914,7;4;1,0;1;1,1;1;0,0x18,0x12,198;198;0;0;0;0,0xff010200,1,0x0c|0x0d,0x0e,no,no,1,MAIN_OPTICAL|ALT_DACMAP|HPAMP_SHDN|192KSR|FP_DETECT
Z0027,0x0027,0x11020027,z27_global,none(667-684),781-786,826-828,920,7;4;1,0;1;1,1;1;0,0x18,0x12,198;198;0;0;0;0,0xff010200,1,0x0c|0x0d,0x0e,no,no,1,MAIN_OPTICAL|ALT_DACMAP|HPAMP_SHDN|192KSR|FP_DETECT
ZX0025,0x0025,0x11020025,zbase,711-720,774-779,822-824,917,7;4;1,0;1;1,1;1;0,0x18,0x12,198;198;0;0;0;0,0xff010200,1,0x0c|0x0d,0x0e,no,no,1,MAIN_OPTICAL|ALT_DACMAP|HPAMP_SHDN|192KSR|FP_DETECT|FRONT_PANEL
ZSE0028,0x0028,0x11020028,zbase,722-731,789-794,830-832,923,7;4;1,0;1;1,1;1;0,0x18,0x12,198;198;0;0;0;0,0xff010200,1,0x0c|0x0d,0x0e,no,no,1,MAIN_OPTICAL|ALT_DACMAP|HPAMP_SHDN|192KSR|FP_DETECT
ZXR0033,0x0033,0x11020033,zxr,733-750,797-811,834-837,935-936,2;3;5,1;1;0,0;1;1,0x24,0x21,0;0;220;220;220;220,0xff010200(unused),2,0x0c,0x0e,yes,yes,4,DBPRO|600OHM|I2S_DAC|SURROUND_RELAY|192KSR|FRONT_PANEL|DIRECT
```

`optical_out_nid=0x0c|0x0d` means both are configured; the physical one is
unknown. `dac2port_*` and `out_*` are in-tree values, not INF values. `caps`
is the proposed §10.4 set.

## 10. Mapping to the current `cards/z/z.h` / `z_cards.c`

The tree changed while this document was written: `z.h` now has the full
`Z_CAP_*` set and `z_cards.c` is populated. This section audits the current
table against 0075, rather than proposing a table from scratch. Snapshot:
2026-12-06 20:35 local; re-check the line numbers before applying, because
`z.h`/`z_cards.c` are being edited by the family workstream.

### 10.1 Current fields

`z.h:205–229` (`struct z_card_desc`, current working tree; field names are stable, line numbers move):

| Field | Line | Covers |
|---|---|---|
| `id` | `206` | `Z_CARD_Z/ZX/ZSE/ZXR` (`:13–18`) |
| `pci_subsys`, `codec_ssid` | `207–208` | identity |
| `name`, `driver_id` | `209–210` | ALSA names |
| `z_caps` | `211` | `Z_CAP_*` only (separate from `creative_board.caps`) |
| `pincfg`, `pincfg_count` | `212–213` | pin config |
| `out_pins/out_spk/out_hp` | `214–216` | output-switch GPIO |
| `dac2port_spk/hp` | `217–218` | ChipIO param `0x0d` |
| `calib_delay_us` | `219` | **one** delay, not six |
| `main_cad`, `dbpro_cad`, `dbpro_ssid` | `220–222` | codec addresses |
| `firmware_name`, `dsp_ready_addr` | `223–224` | DSP load |
| `direct_capable` | `225` | Direct switch |
| `pmr1_snsp`, `pmr1_pdsns` | `226–227` | PMR1 bits |
| `line_out_clamp` | `228` | `LineOutEx*_MaxVolume` |

`z.h:27–44` now defines `Z_CAP_INPUTS`, `Z_CAP_SURROUND`, `Z_CAP_SBX`,
`Z_CAP_EQ`, `Z_CAP_CV`, `Z_CAP_SPK_SETUP`, `Z_CAP_DIRECT` in addition to the
ten caps used below.

Still **not expressible**: full GPIO map (path/direction/invert/active
level), optical CAD/NIDs, ADC/DAC node map, `AltDACMapping`, named jack
pins, per-channel delay, PCM count, `HPLoad`/`192KSR` pins, `ConfigEx`.

### 10.2 Audit of the current `z_cards[]`

| Row / field | Current (`z_cards.c`) | 0075 data | Action |
|---|---|---|---|
| `0023/0024` `pincfg` | `z_pincfgs[]` (`:12–22`, used `:50/:59`) | exactly `INF75:689–698` / `700–709` | **correct**, no change |
| `0025/0028` `pincfg` | same `z_pincfgs[]` (`:78/:87`) | exactly `INF75:711–720` / `722–731` | **correct**, no change |
| `0033` `pincfg` | `zxr_pincfgs[]` (`:25–35`, used `:96`) | exactly `INF75:733–750` | **correct**, no change |
| `0027` `pincfg` | `NULL`, count `0` (`:69`) | global `INF75:667–684` is explicit, not “no config” | **add `z_pincfg_z27[]`**; `NULL` leaves codec defaults, not the INF block |
| `Z_SUBFAMILY_Z_CAPS` | `:39–40` lacks `Z_CAP_192KSR` | Z group has `ExternalDAC_192KSR_SelPin` (`INF75:762…`) | **add `Z_CAP_192KSR`** |
| `Z_CAP_FRONT_PANEL` | Zx (`:77`) and ZxR (`:95`) only | Z/Zx/Z SE have `SupportDriveBay=1`; ZxR has `0` but an external ACM | define cap as **ACM bundle** (current behaviour) or split `Z_CAP_FP_HEADER`; comment at `z.h:35` is ambiguous |
| `Z_CAP_DIRECT` | ZxR only (`:43`) | INF registers `DirectOut` for every `SoundCore3D` model (`INF75:364–369`) | **verify on Z/Zx/Z SE**; if Direct works there, add to `Z_SUBFAMILY_Z_CAPS` |
| `calib_delay_us` | `198` Z (`:53/:62/:72/:81/:90`), `220` ZxR (`:99`) | Z `{198,198,0,0,0,0}`; ZxR `{0,0,220,220,220,220}` | **change field to `u16 calib_delay_us[6]`** (`z.h:219`) |
| `out_pins` | `{7,4,1}` Z (`:51…`), `{2,3,5}` ZxR (`:97`) | in-tree only; Z pin 1 conflicts with `192KSR` | keep as provisional; capture §11 item 5 |
| `dac2port_spk/hp` | `0x18/0x12` Z, `0x24/0x21` ZxR | in-tree, not INF | keep; Z Direct value unknown (§11 item 4) |
| `0027` caps / clamp / PMR1 | `Z_SUBFAMILY_Z_CAPS`, clamp `true`, `pmr1_snsp=0` (`:68/:73–74`) | same GPIO/DAC/DriverSettings as 0023; clamp present; `PMR1_SNSP=0` | **correct** |
| `main_cad`, `dbpro_*` | `1`, `2`, `0x1102003f` (`z_cards.c:99–100`) | `INF75:59`, CAD 2 | **correct** |
| `line_out_clamp` | Z true, ZxR false (`:55/:102`) | `LineOutEx*_MaxVolume` only for `0023–0028` (`INF75:840–863`) | **correct** |
| `pmr1_pdsns` | ZxR `1` (`:102`) | `CodecConfig\11020033,PMR1_PDSNS=1` (`INF75:879`) | **correct** |

The current `z_pincfgs[]` already fixes the two in-tree mismatches: it uses
`0x0e=0x01c520f0` and `0x11=0x01017011` (`z_cards.c:16/19`), unlike
`CA617:1212/1214`. Do not copy the in-tree values back.

### 10.3 Exact additions

**`z_pincfg_z27[]`** (global block, `INF75:667–684`):

```c
static const struct z_pincfg z_pincfg_z27[] = {
    {0x0b, 0x01014110}, {0x0c, 0x014510f0}, {0x0d, 0x014510f0},
    {0x0e, 0x01c520f0}, {0x0f, 0x0221401f}, {0x10, 0x01016011},
    {0x11, 0x01013014}, {0x12, 0x01a190f0}, {0x13, 0x908700f0},
};
```

Use it in the `0027` row (`z_cards.c:69`) with
`.pincfg_count = ARRAY_SIZE(z_pincfg_z27)`. If a hardware capture proves the
codec defaults are byte-identical, `NULL` can stay, but that is not what the
INF says.

**GPIO map** (new `struct z_gpio` array per card):

```c
/* Z / Zx / Z SE: INF75:760-794; all six entries identical. */
static const struct z_gpio z_gpio_z[Z_GPIO_NR] = {
    [Z_GPIO_ANTIPOP]       = {0, true, false, false, false, 0xff},
    [Z_GPIO_EXT_DAC_RESET] = {5, true, false, false, false, 1},
    [Z_GPIO_192KSR]        = {1, true, false, false, false, 1},
    [Z_GPIO_FP_DETECT]     = {2, true, true,  true,  true,  0xff},
    [Z_GPIO_HPAMP_SHDN]    = {4, true, true,  false, true,  1},
    [Z_GPIO_FRONT_MUTE]    = {7, true, true,  false, false, 0},
};

/* ZxR: INF75:797-811. */
static const struct z_gpio zxr_gpio[Z_GPIO_NR] = {
    [Z_GPIO_EXT_DAC_RESET] = {0, true, true, false, false, 1},
    [Z_GPIO_HPLOAD]        = {1, true, true, false, false, 1},
    [Z_GPIO_FRONT_MUTE]    = {2, true, true, false, true,  1},
    [Z_GPIO_SURROUND_MUTE] = {3, true, true, false, true,  1},
    [Z_GPIO_192KSR]        = {4, true, true, false, false, 1},
    [Z_GPIO_HP_MUTE]       = {5, true, true, false, true,  1},
};
```

The last field is `on_value`: the logical value for the **enabled / unmuted /
run / 192 kHz / 600 Ω** state. For a mute pin it is the value that unmutes,
not the value that mutes. `0xff` = unknown. This makes Z front mute (`0` =
unmuted) and ZxR front mute (`1` = unmuted) explicit without a per-pin
inversion rule. The `vendor` field is the INF path flag (`0` = NID 1 verbs,
`1` = BAR2 `0x320`). See §4 for the exact raw values and line refs.

**Optical / ADC / DBpro fields**:

```c
struct z_optical { u8 cad, out_nid, out_nid_alt, in_nid; };
struct z_dbpro  { u8 cad, optical_out_nid, optical_in_nid, line_in_nid;
                  u8 line_in_adc, optical_in_adc; };

/* Z group: cad 1, 0x0c/0x0d out (physical unknown), 0x0e in. */
{ .cad = 1, .out_nid = 0x0c, .out_nid_alt = 0x0d, .in_nid = 0x0e }
/* ZxR: cad 2, 0x0c out, 0x0e in; codec-1 0x0c/0x0e disabled. */
{ .cad = 2, .out_nid = 0x0c, .out_nid_alt = 0, .in_nid = 0x0e }
```

ADC/DAC values: `dac_nids = {0x02,0x03,0x04}`, `adc_nid_mic=0x07`,
`adc_nid_line=0x08` (Z group; ZxR “not connected”), `adc_nid_wuh=0x0a`,
`wuh_pin=0x13`; DBpro `line_in_adc=0x08`, `optical_in_adc=0x09`,
`line_in_nid=0x11`, `optical_out_nid=0x0c`, `optical_in_nid=0x0e`
(`CA617:9704–9706`, `9775–9822`; `ZXR/zxr_pcm.c:1189–1201`).

**Delay array**:

```c
u16 calib_delay_us[6];  /* FL,FR,C,LFE,RL,RR */
/* Z / Zx / Z SE */ {198,198,0,0,0,0}
/* ZxR            */ {0,0,220,220,220,220}
```

**Caps line changes**:

```c
/* z_cards.c:39-40: add Z_CAP_192KSR */
#define Z_SUBFAMILY_Z_CAPS (Z_CORE_Z_CAPS | Z_CAP_MAIN_OPTICAL | \
                            Z_CAP_ALT_DACMAP | Z_CAP_HPAMP_SHDN | \
                            Z_CAP_FP_DETECT | Z_CAP_192KSR)
```

If Direct is confirmed on Z/Zx/Z SE, add `Z_CAP_DIRECT` to the same macro;
otherwise leave it ZxR-only and state why in `z_cards.c`.

If the ACM/header distinction matters, split `Z_CAP_FRONT_PANEL` into
`Z_CAP_ACM` (Zx bundle, ZxR external ACM) and `Z_CAP_FP_HEADER`
(`SupportDriveBay=1`: Z, Zx, Z SE). The current table sets FRONT_PANEL only
on Zx/ZxR, which is the **ACM** interpretation.

### 10.4 Cap assignment table (current names)

| Cap (`z.h:27–44`) | Z `0023/24/27` | Zx `0025` | Z SE `0028` | ZxR `0033` | Evidence |
|---|---|---|---|---|---|
| `Z_CAP_DBPRO` | — | — | — | yes | `INF75:59`, CAD 2 |
| `Z_CAP_600OHM` | — | — | — | yes | `INF75:803` |
| `Z_CAP_I2S_DAC` | — | — | — | yes | `INF75:835` |
| `Z_CAP_SURROUND_RELAY` | — | — | — | yes | `INF75:805` |
| `Z_CAP_MAIN_OPTICAL` | yes | yes | yes | — | `INF75:669–673` |
| `Z_CAP_ALT_DACMAP` | yes | yes | yes | — | `INF75:815–832` |
| `Z_CAP_HPAMP_SHDN` | yes | yes | yes | — | `INF75:765–794` |
| `Z_CAP_FRONT_PANEL` (ACM) | — | yes | — | yes | `SupportDriveBay` / product |
| `Z_CAP_192KSR` | **add** | **add** | **add** | yes | `INF75:762`, `806` |
| `Z_CAP_FP_DETECT` | yes | yes | yes | — | `INF75:763–792` |
| `Z_CAP_INPUTS` | yes | yes | yes | yes | core |
| `Z_CAP_SURROUND` | yes | yes | yes | yes | core |
| `Z_CAP_SBX` | yes | yes | yes | yes | core |
| `Z_CAP_EQ` | yes | yes | yes | yes | core |
| `Z_CAP_CV` | yes | yes | yes | yes | core |
| `Z_CAP_SPK_SETUP` | yes | yes | yes | yes | core |
| `Z_CAP_DIRECT` | verify | verify | verify | yes | `INF75:364–369` |

`Z_CAP_192KSR` is the one **definite cap** gap: the Z group has
`ExternalDAC_192KSR_SelPin` (`INF75:762/769/776/783/791`) but the macro
`Z_SUBFAMILY_Z_CAPS` does not include the cap. The other “missing” bits are
policy/verification items, not INF contradictions.

### 10.5 Family split

| Layer | Owns | Must not contain |
|---|---|---|
| `z.h` | types, `Z_CAP_*`, `struct z_card_desc`, lookup helpers | card values |
| `z_cards.c` | `z_cards[]`, pincfg/GPIO/optical/ADC data | ZxR PCM/PLL code |
| `z_family.c` | include order, `z_card_by_*`, `z_family_select` | card quirks |
| `z_core.c` | output-switch engine, GPIO helper, pincfg apply | 600 Ω/DBpro/Z3 alt route |
| `z_pcm.c` | processed/Direct/WUH/main-optical PCMs | DBpro PCM 3/5/6 |
| `z_seq.c` | shared start-up/route | ZxR PLL/192KSR/external DAC |
| `z_fx.c` | shared DSP FX | — |
| `z/z.c` | Z pincfg (`zbase`/`z27`), alt DAC map, GPIO map, main optical, 198 µs, FP input | ZxR relay/DBpro |
| `zxr/zxr_*.c` | DBpro + PCM 3/5/6, 600 Ω, I2S, surround relay, 192KSR pin 4, 220 µs, PLL | Z pincfg/GPIO |
| `zx/zx.c` | ACM/front-panel quirks | shared Z data |
| `zse/zse.c` | ID/bundle quirks | shared Z data |

`creative_board` already has `.family = CREATIVE_FAMILY_Z` and a `.z` pointer
(`cards/common/creative_board.h:123–138`). `z_cards.c:132–159` defines
`creative_board_z/zx/zse` with `.z = &z_cards[0/3/4]` and `.caps = 0`;
`creative_board_zxr` remains in `zxr/zxr_core.c:2222`. The Z bits live in
`z_caps`, not `creative_board.caps`, so the generic engine must test
`z_caps` for Z-family features and the common `caps` only for generic ones.

The current `z_cards.c` already puts the arrays in the family table, which is
correct. The only “family” logic that must not become card code is the
`z_card_desc` lookup and the cap-driven dispatch. ZxR-only and Z3-only
behaviour should be selected by the caps above, not by `id` checks, so a new
board row does not need a new `switch`.

## 11. Unknown values and the capture that closes each

| # | Unknown | Cards | Capture |
|---|---|---|---|
| 1 | `0027` effective `PinConfig`: does Windows really write the global block, and does the color/assoc/seq difference matter? | Z `0027` | `GET_CONFIG_DEFAULT` (`0xf1c..0xf1f` or debugfs `params`) for `0x0b–0x13`; compare with `0023`; physical jack/color |
| 2 | Which of `0x0c`/`0x0d` is the physical optical out on Z/Zx/Z SE? | Z group | play 1 kHz on a candidate PCM/pin, optical loopback; `GET_PIN_SENSE`; physical inspection |
| 3 | Do Z path-0 GPIO pins 0/1/5 work through BAR2 `0x320`, or only NID 1 `0x715`? | Z group | write pin 0/1/5 both ways; measure DAC reset / 192K / anti-pop; read back `0x320` and `0xf15` |
| 4 | Z Direct DAC2PORT value (if any) | Z group | play Direct at 44.1/192, read ChipIO param `0x0d` via a Windows trace or infer from the route; compare with `0x18`/`0x12` |
| 5 | Z `ExternalDAC_192KSR` pin 1 polarity and whether it is toggled at 192 kHz or per output | Z group | scope pin 1 at 44.1/96/192; A/B with pin forced 0/1; compare with the in-tree `{7,4,1}` |
| 6 | Z RCA/SRC clock register/value (is `0x18a020` used?) | Z group | play 96/192, read `0x18a020` via debugfs BAR2 or Windows trace |
| 7 | Z `ExternalDACReset` pin 5 polarity/timing | Z group | scope pin 5 at boot/rate change; A/B with 0/1 |
| 8 | Z `AntiPop_MutePin` pin 0 polarity/effect | Z group | toggle pin 0 at mute/unmute; measure pop |
| 9 | Z `HPAMP_SHDN` pin 4: does 0 actually shut the amp down? | Z group | toggle 0/1 with output muted; measure HP jack |
| 10 | Z `FP_Detect` pin 2 polarity and which jack it senses | Z group | plug/unplug HP/mic; read GPIO 2 and `GET_PIN_SENSE` on `0x0f/0x10/0x12` |
| 11 | ZxR main-codec `0x0d`: any physical connector? | ZxR | optical/coax loopback on the main board; continuity |
| 12 | ZxR `ExternalDAC_192KSR` pin 4: Windows toggles it, Linux does not | ZxR | Windows SCP/GPIO trace or scope pin 4 during 96↔192 |
| 13 | DBpro PinConfig defaults (no `1102003F` block) | ZxR | `GET_CONFIG_DEFAULT` on CAD 2 pins `0x0c/0x0e/0x11`; compare with the driver's raw use |
| 14 | `ConfigEx` semantics | all | Windows trace of `ctHda.sys` registry reads/writes; no HDA verb exists |
| 15 | Z/Zx/Z SE DAC/ADC part numbers and DAC input (I2S vs internal S/PDIF) | Z group | board photos/teardown; `AC_PAR_*`; scope `Asi*`/S/PDIF |
| 16 | `0x0f` location on Z/Zx/Z SE says `loc=2` (front) while the INF says BackPanel HP | Z group | `GET_CONFIG_DEFAULT` + physical jack; decide whether to rewrite `0x0f` |
