# 13 — Windows DSP command map for the ZxR features still missing

Role: wave-5 agent D. Read-only static analysis of the Windows ZxR package; no
hardware, no module load, no mixer write, no driver change. The only repository
write is this file. Helper scripts and disassembly listings are outside the
repo under `/home/darknik/work/zxr-v2-win/extract/agentD5/`.

Sources (2014 CD unless stated; hashes computed in this session):

| Source | Size | SHA-256 |
| --- | ---: | --- |
| `.../Program/Driver/AMD64/CtHdaC64.DLL` | 601,600 | `cb93a99df92c24f3704e2fcfbe4c94b54730c41c7ebbc326fe90012ffccf2765` |
| `.../Program/Driver/AMD64/CTHRFX64.dll` | 2,353,432 | `bd9f88b2b85cf7b470d8ff9b1cd399ba3ad8e150577fafa0b224da47a087fc76` |
| `.../Program/Driver/AMD64/ctHda.sys` | 1,065,728 | `ecb66a61e5ad85f63677139dc0563ab80451f8386f11807be032e35666078db6` |
| `.../Sound Blaster Z-Series Control Panel/SBZ.exe` | 877,056 | `b007846ca450f3b5e18a10656357e991cbc385c1b883185caf977005bf3e21ce` |
| `.../Sound Blaster Z-Series Control Panel/en-US/SBZ.resources.dll` | 1,089,536 | `25e4ded04ed85c35da18acd553fd7d915f4fc02adc0a0f2238961fa24ef109eb` |
| `.../Program/Driver/CTHRFX64.hda` | 19,873 | `a83cece2c6a97a1433ad7fd1fd83f8e2c7092f11fe7b803ac2eb1b1d375bd2d7` |
| `.../Program/Driver/CTHMLX64.hda` | 6,404 | `8503e821a7b8b3753131b2ae3b5161c158a75e8f4de297d1523d952a9daa83aa` |
| 2020 `.../Driver/AMD64/CtHdaC64.DLL` | 630,184 | `4d12c738468743a42710f79fd53e8bb4d9b1449770e9fe8993eecd1d99dece17` |

Confidence tags: **[E]** directly observed in the file/disassembly, **[D]**
derived from the decode shown here, **[?]** needs a Windows trace or a
hardware A/B. “VA” is the image virtual address (CtHdaC64 `ImageBase =
0x400000`; ctHda.sys `ImageBase = 0x10000`). File offsets are raw file
offsets. The 2020 CtHdaC64 has the same command pattern shifted; addresses
below are the 2014 build used by the 2014 control panel.

---

## 0. One-line result

The Windows panel does **not** invent a private DSP protocol. `CtHdaC64.DLL`
builds ordinary SoundCore SCP messages (module, source `0x20`, request,
one or more float words) and sends them through
`DeviceIoControl(0x77774000)`; `ctHda.sys` forwards modules outside
`0x20..0x2f` straight to the DSP sender. Two static `0x1c`-byte
module/request tables in `CtHdaC64.DLL` are the complete map:

* `.data` VA `0x47c3f0`, 56 entries — playback (`0x96`, one `0x8f`);
* `.data` VA `0x47ca10`, 42 entries — microphone/VIP (`0x95`).

That map supplies every command still missing from the Linux ZxR driver,
including the Mic EQ **centre-frequency and width** commands, which the
earlier findings listed as parameters but did not map to DSP requests.

---

## 1. The Windows send path and message format

```
SBZ.exe (ISoundCore.SetParamValue)
  -> Interop.CtSndCr / CtHdaMgr COM
  -> CtHdaC64!0x4293a8  DeviceIoControl(0x77774000, msg, len)
  -> ctHda!0x131f0       (module 0x20..0x2f control dispatcher)
     or vtbl+0x2e0       (raw SCP sender for 0x37/0x80/0x8f/0x95/0x96)
  -> DSP
```

**[E]** `CtHdaC64!0x4293a8` is the only `DeviceIoControl` site
(`mov edx,0x77774000` at VA `0x429449`). It derives the buffer length from
byte 3 of the message, `((byte3 >> 3) * 4) + 4`. `ctHda!0x131f0` parses the
same header: byte 0 = module, byte 1 = source, byte 2 = `(request << 1) |
direction`, byte 3 = `nwords << 3`, payload from byte 4. Modules `0x20..0x2f`
are handled inside the driver; anything else is passed to the raw SCP sender
(`[codec_vtbl+0x2e0]`, call site `0x12460`) once the DSP-loaded flag
`[ctx+0x98]` is set (`0x12405..0x12431`).

The one-word float SET wrapper used by the effect map is
`CtHdaC64!0x429190`:

```
byte0 = module (dl)
byte1 = 0x20                 ; host source
byte2 = request << 1         ; SET (0)
byte3 = 0x08                 ; one float word
data  = IEEE-754 float
```

**[E]** `0x429190` .. `0x4291c6`. Multi-word messages use byte3 = `nwords << 3`
(e.g. `0x10` for two words at `0x41c398`). This is the same SCP framing the
Linux driver uses (`dspio_scp()`), so the Windows payloads are directly
usable on Linux.

### 1.1 The two static command tables

`CtHdaC64!0x4225b0` walks 56 entries at VA `0x47c3f0` (file `0x7a9f0`), stride
`0x1c`, and stores a pointer to each entry in the playback parameter map.
`CtHdaC64!0x4254f8` does the same for 42 entries at VA `0x47ca10` (file
`0x7b010`), the VIP/microphone map. In each entry the module is at `+0x0c`
and the request at `+0x0d`; the rest of the entry is zero in this build.

**[E]** table bases and strides are immediate in the code:
`lea r12,[rip+...] # 0x47c3f0` at `0x4225c5`, `cmp ebx,0x38` at `0x422648`;
`lea r12,[rip+...] # 0x47ca10` at `0x42550d`, `cmp ebx,0x2a` at `0x425590`.

The feature definitions at `0x47a330` (`EfxVIP_MicEQ`, feature `0x20000040`,
30 params, defs at VA `0x480620`), `0x47a100` (`EfxVIP_VoiceFX`, feature
`0x20000001`, 14 params), `0x479f40` (`EfxXBass`, feature `0x10000020`, 3
params), and the `BassManagement`/`SpeakerCalibrator` init code
(`0x45b026..`, `0x464f74..`) line up with the table order below. **[E]**

---

## 2. The complete recovered map

### 2.1 Playback table, VA `0x47c3f0` (56 entries)

| # | module/req | Feature / meaning | Evidence | Conf. |
| ---: | --- | --- | --- | --- |
| 0 | `96/00` | CMSS-3D enable | table; matches `etModuleCommandPlay` 0 | [E] |
| 1 | `96/01` | CMSS-3D immersion | “ | [E] |
| 2 | `96/02` | Dialog Plus enable | “ | [E] |
| 3 | `96/03` | Dialog Plus strength | “ | [E] |
| 4 | `96/04` | Smart Volume enable | “ | [E] |
| 5 | `96/05` | Smart Volume strength | “ | [E] |
| 6 | `96/06` | Smart Volume mode | “ | [E] |
| 7 | `96/07` | Crystalizer enable | “ | [E] |
| 8 | `96/08` | Crystalizer level | “ | [E] |
| 9 | `96/09` | Graphic EQ enable | “ | [E] |
| 10 | `96/0a` | Graphic EQ preamp | “ | [E] |
| 11–20 | `96/0b..14` | Graphic EQ band 0–9 | “ | [E] |
| 21 | `96/18` | X-Bass enable (shared) | table + `SpeakerEQ_XBass*` | [D] |
| 22 | `96/17` | X-Bass inter-speaker freq | “ | [D] |
| 23 | `96/19` | X-Bass inter-speaker strength | “ | [D] |
| 24 | `96/17` | X-Bass headphone freq | “ | [D] |
| 25 | `96/19` | X-Bass headphone strength | “ | [D] |
| 26 | `96/17` | X-Bass stereo freq | “ | [D] |
| 27 | `96/19` | X-Bass stereo strength | “ | [D] |
| 28 | `96/15` | Bass Management enable | feature `0x10000040` param 0 | [E] |
| 29 | `96/16` | Bass Management crossover Hz | param 1 | [E] |
| 30 | `96/1a` | Speaker size / full-range FLFR | param 2 | [E] |
| 31 | `96/1b` | Speaker size / full-range FCSW | param 3 | [E] |
| 32 | `96/1c` | Speaker size / full-range RLRR | param 4 | [E] |
| 33 | `96/1d` | Speaker size / full-range SLSR (no ZxR side pair) | param 5 | [E] |
| 34 | `96/1e` | **Subwoofer Boost** | param 6 | [E] |
| 35 | `96/1f` | **Speaker EQ enable** | feature `0x10000080` param 0 | [E] |
| 36 | `8f/01` | **Speaker EQ bypass attenuation** | feature `0x10000080` param 1 | [E] |
| 37 | `96/20` | **Speaker calibrator CenterEQ / centre position** | feature `0x10000100` param 0 | [D] |
| 38–43 | `96/21..26` | Speaker levels FL, FR, FC, LFE, RL, RR | params 1–6 | [E] |
| 44–49 | `96/29..2e` | **Speaker polarity invert FL, FR, FC, LFE, RL, RR** | params 9–14 | [D] |
| 50–55 | `96/31..36` | Speaker delays FL, FR, FC, LFE, RL, RR | params 17–22 | [E] |

Notes:

* The `1a..1d` group is the four *Bass Management speaker-size* parameters
  (`SpeakerSize_FLFR/FCSW/RLRR/SLSR`), not three full-range flags. Linux uses
  `1a/1b/1c` for the same small/large (full-range) decision; `1d` is the
  side-pair flag and is unused on a 5.1 ZxR. **[E]/[D]**
* The `21..26` / `29..2e` / `31..36` triplets are the six speakers of the
  ZxR. The table has no `27/28`, `2f/30`, `37/38` entries; those would be the
  side L/R and any extra channels on a larger board. **[D]**
* The level/invert/delay order is fixed by `CtHdaC64!0x464f74`:
  names are initialised FL, FR, FC, LFE, RL, RR, then the inverts with param
  IDs 9–14 (`0x465c06`: `lea edx,[rbp+9]` + `lea rax,[0x40d7e8]` =
  “SpeakerCal FL Invert”; `0x465d6a` param 10 + “SpeakerCal FR Invert”),
  then delays with 17–22. **[E]**
* `96/20` is the only centre-related command and the only SpeakerCalibrator
  param before the levels (`CenterEQ`, param 0). **[D]**

### 2.2 VIP / microphone table, VA `0x47ca10` (42 entries)

| # | module/req | Feature / meaning | Evidence | Conf. |
| ---: | --- | --- | --- | --- |
| 0 | `95/00` | AEC enable | table + `0x95/00` Linux map | [E] |
| 1 | `95/04` | Noise Reduction enable | table; feature `0x20000004` | [E] |
| 2 | `95/05` | Noise Reduction strength | “ | [E] |
| 3 | `95/06` | Mic array / beamforming enable | “ | [E] |
| 4 | `95/07` | Mic distance | “ | [E] |
| 5 | `95/08` | Wedge angle | “ | [E] |
| 6 | `95/0a` | VoiceFX / morphing enable | “ | [E] |
| 7–14 | `95/0b..12` | VoiceFX formant 1/2/3, pitch, envelope, pitch var, quiver, contour | “ | [E] |
| 15 | `95/13` | **Mic EQ enable** | feature `0x20000040` param 0 | [E] |
| 16–23 | `95/14..1b` | **Mic EQ band 0–7 level (dB)** | params 1,4,7,…22 | [E] |
| 24–31 | `95/1c..23` | **Mic EQ band 0–7 centre frequency (Hz)** | params 2,5,8,…23 | [D] |
| 32–39 | `95/24..2b` | **Mic EQ band 0–7 width** | params 3,6,9,…24 | [D] |
| 40 | `95/2c` | Mic Smart Volume enable | “ | [E] |
| 41 | `95/2d` | Mic Smart Volume strength | “ | [E] |

`95/09` (MicArray source angle) and `95/01..03` (AEC delay/reference) have no
command in this table; they are driver-side parameters. **[E]**

The centre/width group is new relative to `05-usermode.md`: the earlier work
only knew `95/13` + `95/14..1b`. The Linux AE-9 code already documents that
Windows writes `95/1c..23` as “62 Hz … 6 kHz” at boot
(`creative_ae9_dsp.c:3735`), which independently fixes the centre-frequency
group. **[E]/[D]**

---

## 3. Feature deep dives

### 3.1 Mic EQ (8 bands)

**Commands**

| Param | Command | Payload |
| --- | --- | --- |
| Enable (`VIP_MicEQ Enable`, param 0) | `0x95/0x13` | float `0.0` / `1.0` |
| Band 0–7 level (params 1,4,7,10,13,16,19,22) | `0x95/0x14..0x1b` | float dB, 0.1 dB resolution in the panel |
| Band 0–7 centre (params 2,5,8,11,14,17,20,23) | `0x95/0x1c..0x23` | float Hz |
| Band 0–7 width (params 3,6,9,12,15,18,21,24) | `0x95/0x24..0x2b` | float (octaves / Q type not decoded) |
| Preamp (param 25) | no table entry | — |
| Preset management (params 26–29) | no table entry | — |

**Evidence**

* `CtHdaC64!0x425e54` (MicEQ preset apply) builds an 8-element request list
  with `FeatureId=0x20000040` and `ParamId = 1,4,7,10,13,16,19,22`
  (`0x425e8a..0x425fc7`); those are the eight level params in the native
  3-params-per-band layout. **[E]**
* The VIP table `0x47ca10` has the contiguous sequence
  `95/13, 95/14..1b, 95/1c..23, 95/24..2b` (entries 15–39). **[E]**
* The Windows feature definition `0x47a330` says `EfxVIP_MicEQ`,
  feature `0x20000040`, 30 params, defs at `0x480620`. 30 = 1 enable +
  8×3 band params + 1 preamp + 4 preset params. **[E]/[D]**
* AE-9 Linux `creative_ae9_dsp.c:3699-3700` already sends
  `0x95/13` + `0x95/14..1b`; `:3735` notes Windows writes the centre group
  `0x95/1c..23`. **[E]**

**Flat/preset table**

* `SoundCorePresets` XML (`CtHdaC64` offset `0x3670`) has one `MicEQ`
  preset, **Flat**, FeatureId `536870976` (`0x20000040`), ParamId
  `1,4,7,10,13,16,19,22`, all gains `0`. **[E]**
* The 2014 app offers Preset 1–10 and DM-1 (`ePresetMicEQ_Preset1..DM1`
  in `SBZ.exe`). Those curves are **not** in the static `SoundCorePresets`
  XML and were not found as a static table in `CtHdaC64`. The only complete
  numeric table in our sources is the newer Creative Sound Blaster Command
  capture in `creative_ae9_dsp.c:3742-3756` (same 11 names, 8 dB values
  each). Treat it as a candidate, not as proven 2014 ZxR data. **[D]/[?]**

**Defaults**

* Enable: not proven; the UI likely starts Flat/off. The only static preset
  is Flat with all gains 0. **[?]**
* Centre frequencies in the Linux table are fixed at boot (62 Hz … 6 kHz);
  no static Windows default array was found. **[?]**

**Proposed Linux control**

`Mic EQ Capture Switch` (`0x95/13`), `Mic EQ Band 0..7 Capture Volume`
(`0x95/14..1b`, float dB), optional `Mic EQ Band 0..7 Center Frequency`
(`0x95/1c..23`) and `Mic EQ Band 0..7 Width` (`0x95/24..2b`). Keep the
preamp and preset params host-side until a trace shows a command. No guessed
write.

### 3.2 Speaker EQ / “Fine-tuned for” curves

**Commands**

| Param | Command | Payload |
| --- | --- | --- |
| `SpeakerEQ Enable` (feature `0x10000080` param 0) | `0x96/0x1f` | float `0.0` bypass / `1.0` enable |
| `SpeakerEQ BypassAttenuation` (param 1) | `0x8f/0x01` | float, Windows boot value `0` |

**Evidence**

* Playback table entries 35/36: `96/1f`, `8f/01`. **[E]**
* Feature `eFeature_Effects_SpeakerEnhancement = 0x10000080` and param
  enum `EQEnable=0`, `BypassAttenuation=1`, `EnumPreset=2`,
  `EnumPresetV2=3`, `Preset=4` (`Interop.CtSndCr`). **[E]**
* Windows UI strings `cboxSpeakerEQ`, `Fine-tuned for` and
  `ApolloEightSpeakerType = Headphones(0)/BuiltIn(1)/External(2)` are in
  the panel (`05-usermode.md` §4.2/§7). **[E]**
* Linux currently sends only `0x96/1f = 0` at boot and has a bypass-bit
  switch (`12-v4-controls.md` §1.3). **[E]**

**Curves**

There is **no curve or preset payload command** in the Windows command map.
The map has exactly two commands for the whole SpeakerEnhancement feature:
enable and bypass attenuation. The `EnumPreset/EnumPresetV2/Preset`
parameters have no entry in either table. Therefore:

* If the ZxR firmware has a built-in speaker curve, `0x96/1f = 1.0` enables
  it; the curve is not transmitted.
* Otherwise the curve is applied by the render APO. `CTHRFX64.dll` contains
  a `CSpeakerEQEfxMod` class and the `APOINFO_HW_THX2_APOLLO_*` tables
  (`CTHRFX64` strings), i.e. host-side software is a real possibility.
* The 2014 `SoundCorePresets`/`SoundCoreFeatDefSettings` blobs contain no
  Headphones/Built-in/External curve table (`12-v4-controls.md` §1.3, still
  true after this pass). **Do not mine `.hda`; it is a signature catalog**
  (see §5).

**Confidence:** command map [E]; “the curves are firmware or APO, not a
command payload” [D]; which of the two is audible on ZxR [?].

**Proposed Linux control:** keep the existing `Speaker EQ Switch`
(`0x96/1f`) and, if a range is ever proven, `Speaker EQ Bypass Attenuation`
(`0x8f/01`). Do **not** add a “Fine-tuned for” enum until a trace or a
hardware A/B proves where the three curves live.

### 3.3 Subwoofer gain / Bass Management

**Command:** `0x96/0x1e`, one float: `0.0` off / `1.0` on. **[E]**

**Evidence**

* Playback table entry 34 = `96/1e`. **[E]**
* Feature `0x10000040` (`eFeature_Effects_BassManagement`) has params
  `Enable=0`, `CrossOverFreq_Hz=1`, `SpeakerSize_FLFR=2`,
  `SpeakerSize_FCSW=3`, `SpeakerSize_RLRR=4`, `SpeakerSize_SLSR=5`,
  `SubwooferBoost=6`. The playback table entries 28–34 are exactly
  `96/15, 96/16, 96/1a, 96/1b, 96/1c, 96/1d, 96/1e` in that order. **[E]**
* Windows UI `Subwoofer Gain` / `ckboxSpkSwfBoost` (`SBZ.resources.dll`
  412825; `05-usermode.md` §7). **[E]**
* Linux AE-9 `K_SUBGAIN` uses the same `0x96/1e` 0/1.0
  (`creative_ae9_fx.c:1471-1480`); ZxR v4 already added the switch
  (`12-v4-controls.md` §1.2). **[E]**

**Default:** off. The stock profiles have `swf_mgt` gain off; the panel
control is a checkbox, not a continuous gain. Do not invent a dB range.
**[E]/[D]**

### 3.4 Polarity invert per speaker

**Command:** `0x96/0x29..0x2e`, one per speaker in the order
FL, FR, FC, LFE, RL, RR; payload float `0.0` normal / `1.0` inverted. **[D]**

**Evidence**

* The playback table entries 44–49 are exactly `96/29..2e`, six contiguous
  commands between the six levels (`96/21..26`) and the six delays
  (`96/31..36`). **[E]**
* `CtHdaC64!0x464f74` initialises the SpeakerCalibrator params in this
  order: level params 1–8, invert params 9–16, delay params 17–24; the
  names are FL, FR, FC, LFE, RL, RR (+ SL/SR). The code at `0x465c06`
  builds param ID 9 with the string “SpeakerCal FL Invert”
  (`VA 0x40d7e8`), `0x465d6a` param 10 with “SpeakerCal FR Invert”
  (`VA 0x40d7c0`), etc. **[E]**
* `Interop.CtSndCr` `etParamSpeakerCalibrator` has
  `FrontLeft_Invert=9` … `SurroundRight_Invert=16`; ZxR uses 9–14. **[E]**
* Therefore the six commands between levels and delays are the six invert
  flags. This is an inference from three independent orderings (table,
  param IDs, names), not a live trace. **[D]**

**Default:** `0.0` for every speaker (param defaults are 0; the UI page
starts normal). **[D]**

**Proposed Linux control:** six switches
`Speaker Polarity Invert Front L/R, Center, Sub, Rear L/R`, each writing
`0x96/0x29..0x2e` with `0.0/1.0`. Send them inside the already-muted
speaker block, like levels and delays. This replaces the earlier hypothesis
that invert is the sign of the level; it is a separate DSP command.

**Still needed:** a Windows SCP trace to confirm that the panel actually
sends `96/29..2e` (and not, for example, a negative level) and that the
DSP wants 0/1 rather than a signed gain.

### 3.5 Front centre position / CenterEQ

**Command:** `0x96/0x20`, one float; the only centre-related entry in the
map (playback table entry 37, SpeakerCalibrator param 0 `CenterEQ`). **[D]**

**Evidence:** table entry 37; feature `0x10000100` param 0 is
`eParamSpeakerCalibrator_CenterEQ`; the UI string
`Front Center Channel Position:` is in the panel (`05-usermode.md` §10.2,
offset 489596). The native param is named `CenterEQ`, not “position”, so the
UI Above/Below value is probably encoded as 0/1 in this parameter, but the
encoding is not decoded. **[D]/[?]**

**Default:** 0 (param default). **Proposed control:** a two-value enum
“Above Screen / Below Screen” writing `0x96/0x20`, only after a trace
confirms the value mapping. Do not add it from the string alone.

### 3.6 PMR1 `0x18b030` bits 3/4 (PDSNS / SNSP)

This is a chip register write, not an SCP command, in the boot/power path
`ctHda!0x9e88` (RVA `0x9e88`, VA `0x19e88`; the `0x18b030` write is at
VA `0x1a29b`).

Decoded read-modify-write:

```
reg = read(0x18b030);
if (PMR1_PDSNS) {                 // 0x1a226..0x1a24d
        if (!(reg & 0x10)) reg |= 0x10;
        write(0x18b030, reg);
        // SNSP is not read or changed on this branch
} else {
        reg &= ~0x10;             // 0x1a26e..0x1a273
        if (PMR1_SNSP) reg |= 0x08; else reg &= ~0x08;
        write(0x18b030, reg);
}
```

**[E]** Instructions: `test al,0x10` at `0x1a22f`, `or ebx,0x10` at
`0x1a237`, `test bl,0x10` / `and ebx,0xef` at `0x1a26e/0x1a273`,
`and ebx,0xf7` / `or ebx,0x8` at `0x1a283/0x1a28b`, write at `0x1a29b`.
Strings `PMR1_PDSNS`/`PMR1_SNSP` are read at `0x1a1fc`/`0x1a25b`.

So **bit 4 = PDSNS, bit 3 = SNSP**, but bit 3 is only programmed when
PDSNS is 0. The ZxR INF (`11020033`) sets `PMR1_PDSNS=1` and does not set
`PMR1_SNSP` (`ctHda.inf:887`). Stock ZxR therefore writes bit 4 = 1 and
leaves bit 3 alone; on a reset value of 0 the register becomes `0x10`.
Linux ZxR never writes `0x18b030`; the AE-9 path writes `0x27`
(`creative_ae9_seq.c:1333`), which is a different board's value.
**[E]/[D]**

**Proposed Linux change (boot init, not a control):** in
`creative_zxr_seq.c`, read `0x18b030` and set bit 4, preserving the other
bits, when the INF/board says `PMR1_PDSNS=1`. Do not copy the AE-9 `0x27`
verbatim. This is a one-line boot fix and should be A/B tested for
power/analog behaviour.

### 3.7 Mic monitoring `0x37` (known, for completeness)

The kernel sends `0x37/0x08` and `0x37/0x10` with float values
(`ctHda!0x1e7b0..0x1e850`); `0` is full mix and `1.0` is off. This is
already implemented in the ZxR driver (`creative_zxr_seq.c` monitor write)
and is not part of the missing set. **[E]**

### 3.8 What is APO/endpoint software, not a DSP command

* **Speaker EQ curves** — no command payload; `CTHRFX64` has a
  `CSpeakerEQEfxMod` software class and Apollo-Eight hardware tables.
  The DSP map only carries enable/bypass. **[D]**
* **Mic monitoring level** — the panel slider is an endpoint monitor
  control (`CTAudEp`), not a DSP parameter (`12-v4-controls.md` §1.1).
* **Master volume/mute, endpoint format, speaker configuration** — the
  `CTAudEp` / Windows endpoint path, not the SCP map.
* **DDL/DTS Connect** — software encoder packs, not DSP SCP.
* **THX/EAX/Karaoke/7.1/ANC/Bluetooth/HP-amp** — product-gated on other
  boards; no ZxR command in these tables. **[E]**

---

## 4. Evidence index (2014 build)

| Item | VA | File offset | Meaning |
| --- | ---: | ---: | --- |
| `CtHdaC64!0x4293a8` | `0x4293a8` | `0x287a8` | only `DeviceIoControl(0x77774000)` sender |
| `CtHdaC64!0x429190` | `0x429190` | `0x28590` | one-float SCP SET wrapper |
| `CtHdaC64!0x4225b0` | `0x4225b0` | `0x219b0` | builds 56-entry playback map |
| `CtHdaC64!0x4254f8` | `0x4254f8` | `0x248f8` | builds 42-entry VIP map |
| playback table | `0x47c3f0` | `0x7a9f0` | 56 × 0x1c, module `+0xc`, req `+0xd` |
| VIP table | `0x47ca10` | `0x7b010` | 42 × 0x1c |
| MicEQ feature def | `0x47a330` | `0x78930` | `EfxVIP_MicEQ`, `0x20000040`, 30 params |
| MicEQ preset apply | `0x425e54` | `0x25254` | ParamIds 1,4,7,…22 |
| SpeakerCal init | `0x464f74` | `0x64374` | levels 1–8, inverts 9–16, delays 17–24 |
| BassMgt init | `0x45b026` | `0x5a426` | feature `0x10000040`, params 0–6 |
| `ctHda!0x131f0` | `0x131f0` | `0x25f0` | 0x77774000 dispatcher |
| `ctHda!0x19e88` | `0x19e88` | `0x9288` | PMR1/PDSNS/SNSP function |
| `ctHda!0x1e7b0` | `0x1e7b0` | `0xdbb0` | `0x37` monitor messages |

**2020 build:** the same `96/1e`, `96/1f`, `95/13`, `96/29` patterns are
present at shifted offsets (e.g. `96/1e` at file `0x7ce54` vs `0x7adb4`).
The command map and the `0x18b030` logic are unchanged; only addresses move.
**[E]**

---

## 5. Negative results (do not spend time here)

* **`.hda` are catalogs, not effect tables.** `openssl asn1parse` shows
  `pkcs7-signedData` for both `CTHRFX64.hda` and `CTHMLX64.hda`; the prior
  `05-usermode.md` §6.3 result stands. No SCP/module/request bytes.
* **`SBTRed.dll` is skins only.** It contains no `DSP`, `SCP`, `0x96`,
  `SpeakerEQ`, `MicEQ` or `Polarity` string.
* **The kernel driver never sends `0x95` or `0x8f`.** `ctHda.sys` `.text`
  has no `0x95`/`0x8f` module immediates; the only `0x96` message is the
  post-load `96/3c` at `0x12aae`. Microphone and speaker-EQ commands come
  from user mode via the raw SCP path. **[E]**
* **No `0x96/1f` curve payload.** There is no multi-word message for
  SpeakerEQ in either table; the only commands are enable and bypass.
* **No `96/27/28` or `96/2f/30` entries.** The polarity command group is
  `96/29..2e`; the side-pair and extra-channel variants are absent from the
  ZxR map.

---

## 6. What still needs a Windows trace

1. **Mic EQ live write.** Capture `0x95/13`, `0x95/14..1b`, and optionally
   `0x95/1c..23` / `0x95/24..2b` while moving each slider. Confirm the band
   order (band 0 → `14/1c/24` or reversed) and the payload scales
   (dB, Hz, width unit). The static map gives the command set; the trace
   gives the order and the actual values.
2. **Mic EQ presets.** Capture the 11 factory presets (Flat, Preset 1–10,
   DM-1) or extract the 2014 `SBZ.exe` IL/XML. The AE-9 table is a
   candidate, not proven for 2014.
3. **Polarity invert.** Capture the six `96/29..2e` writes while toggling
   “Invert speaker polarity”. Confirm 0/1 float and the speaker order.
4. **Centre position.** Capture `96/20` for Above Screen vs Below Screen;
   confirm whether it is 0/1 or an EQ preset index.
5. **Speaker EQ / “Fine-tuned for”.** Capture whether `96/1f` is only 0/1
   or carries a preset index, and whether any APO property/curve is sent
   for Headphones / Built-in / External. A/B the three settings on the ZxR.
6. **Sub gain.** Confirm `96/1e` is 0/1.0 and whether it is gated by
   `96/15` (bass redirect) and an LFE channel. v4 already implements the
   conservative version.
7. **PMR1.** Read `0x18b030` before/after the Windows boot path on a ZxR;
   confirm the reset value and that no other code touches bits 3/4. The
   decode above is exact for the code, but the reset value is a hardware
   fact.
8. **`96/1d` on ZxR.** Confirm the side-pair speaker-size command is never
   sent on a 5.1 configuration.
9. **Mic EQ default.** Confirm whether the panel starts with Mic EQ off or
   Flat, and whether it writes `95/13` at boot.

---

## 7. Proposed Linux controls (no implementation in this wave)

| Feature | Control | DSP |
| --- | --- | --- |
| Mic EQ | `Mic EQ Capture Switch` | `95/13 = 0/1.0` |
| Mic EQ | `Mic EQ Band 0..7 Capture Volume` | `95/14..1b`, float dB |
| Mic EQ | `Mic EQ Band 0..7 Center Frequency` | `95/1c..23`, float Hz |
| Mic EQ | `Mic EQ Band 0..7 Width` | `95/24..2b`, float |
| Speaker EQ | existing `Speaker EQ Switch` | `96/1f = 0/1.0` |
| Speaker EQ | optional `Bypass Attenuation` | `8f/01`, default 0 |
| Sub gain | existing `Bass Redirect Sub Boost Switch` | `96/1e = 0/1.0` |
| Polarity | `Speaker Polarity Invert …` ×6 | `96/29..2e = 0/1.0` |
| Centre | `Front Center Position` enum (Above/Below) | `96/20`, mapping to be traced |
| Boot | PMR1 init | read-modify-write `0x18b030` bit 4 = 1 |

### Top three actionable commands

1. **`0x95/0x13 = 1.0` plus `0x95/0x14..0x1b = band dB`** — the Mic EQ
   enable and the eight band gains. This is the only missing feature with a
   complete, contiguous, independently corroborated command set (table +
   feature def + AE-9 code). The centre/width commands `0x95/1c..2b` are
   the bonus recovery from this pass.
2. **`0x96/0x29..0x2e = 0.0/1.0`** — per-speaker polarity invert. Six
   commands, one per ZxR speaker, between the known level and delay groups;
   send inside the muted speaker block.
3. **`0x96/0x20`** — centre-speaker `CenterEQ` / front-centre position.
   The command is certain; the Above/Below value encoding needs one trace.
   If a trace is not available, do not expose it yet.

PMR1 `0x18b030` is the fourth actionable item but it is a boot register
write, not an SCP command; it is the cheapest power/analog parity fix.

---

## Appendix A — reproduction

Helper scripts under `/home/darknik/work/zxr-v2-win/extract/agentD5/`:

* `peutil.py` — PE32+ RVA/VA/file mapping.
* `xref.py <pe> <va>…` — capstone RIP-relative xrefs.
* `dump_cmdmap.py <pe>` — prints the two 0x1c-stride command tables.
* `cthdac.asm`, `cthrfx.asm`, `cthda.asm` — full `objdump -d -M intel`
  listings used for the addresses above.

Exact command sequence for the two tables:

```bash
cd /home/darknik/work/zxr-v2-win/extract/agentD5
python3 - <<'PY'
from peutil import PE
p=PE('/home/darknik/work/zxr-v2-win/cd/Audio/program files/Creative/'
     'Sound Blaster Z-Series/Program/Driver/AMD64/CtHdaC64.DLL')
for base,count,label in [(0x47c3f0,56,'PLAY'),(0x47ca10,42,'VIP')]:
    print('====',label)
    for i in range(count):
        o=p.va2off(base+i*0x1c)
        print(i, '%02x/%02x' % (p.d[o+0xc], p.d[o+0xd]))
PY
```

The `0x1c` stride, `+0xc` module and `+0xd` request fields are the key to
the whole map; the rest of each entry is zero in the 2014 and 2020 builds.

## Appendix B — 2020 build spot checks

| Pattern | 2014 file | 2020 file |
| --- | ---: | ---: |
| `96/1e` | `0x7adb4` | `0x7ce54` |
| `96/1f` | `0x7add0` | `0x7ce70` |
| `95/13` | `0x7b1c0` | `0x7d260` |
| `96/29` | `0x7aecc` | `0x7cf6c` |

The 2020 package has no control panel, but the driver's command tables are
the same; the 2014 panel is the only UI that drives them. **[E]**
