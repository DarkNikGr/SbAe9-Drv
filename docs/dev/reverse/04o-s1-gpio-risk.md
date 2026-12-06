# 04o — Z SE S1 GPIO risk: `z_select_output()` transport and a safe bring-up

Status: **read-only analysis plus apply-checked/build-checked patches**. No
source in `/home/darknik/work/zxr-final` was modified by this workstream, no
QEMU/VM was started and no hardware was touched. Patches were applied and
built only in detached `/tmp` worktrees.

Basis: source-identical to `b289ace` / `1fee56e` (`1fee56e` is docs-only; the
`cards/`, `creative_core.c` and `scripts/` trees are unchanged between
them). The S1 path itself is the combined C6c+C8b patch from the 02p/02q
workstream (`02q-canonical.patch`, sha256
`c9ea8c1591bb46e15a4fa26edabe4a08a9e5903ef07726c3d6934b72fc7163eb`).
`cards/z/z_bringup.c` exists only after that patch.

Other workstreams edit the shared checkout while this runs; the apply-check
base is the pinned `b289ace` in a detached `/tmp` worktree, not whatever
uncommitted state the shared tree happens to be in. Re-pin before applying.

This document answers one question: what can the Z SE (`0x0028`) do to the
board when `z_select_output()` writes GPIO, and what is the smallest safe
first hardware step.

## 1. Result

| Item | Result |
|---|---|
| Current `z_select_output()` on Z SE | drives GPIO 7 and 4 through CA0113 `BAR2+0x320`, skips pin 1 only while `z_pin1_verified=0` |
| Descriptor/transport mismatch | **not** on pins 7/4 (both are INF path 1, same as the code); the only mismatch is pin 1 (INF path 0, code hard-codes BAR2) and pin 1 is already gated |
| Real top risk | the output switch runs with **no GPIO discoverability/init** and **no output-widget enable**; a failed/ineffective write and a never-enabled pin look identical |
| Safe default | `z_out_gpio=0`: read-only GPIO dump, no output-domain write; card/PCM/controls still come up |
| Audible minimum | `z_out_gpio=2`: line-out widget `0x0b` + front-mute pin 7 + DAC2PORT; pin 4 and pin 1 untouched |
| Pin 1 | never driven by the patched `z_select_output()` at any mode |
| Patch A (`z_route.c`) | applies standalone to `b289ace`; `git apply --check` 0; `make -j4` 0 |
| Patch B (`z_bringup.c`) | applies on top of C6c+C8b; `git apply --check` 0; combined `make -j4` 0 |

## 2. What the code does today

### 2.1 `z_select_output()` at `b289ace`

`cards/z/z/z_route.c:306-339`:

```c
vals = speakers ? d->out_spk : d->out_hp;
ksr = d->gpio ? &d->gpio[Z_GPIO_192KSR] : NULL;
for (i = 0; i < ARRAY_SIZE(d->out_pins); i++) {
	u8 pin = d->out_pins[i];

	if (ksr && ksr->valid && pin == ksr->pin && !z_pin1_verified) {
		dev_info_ratelimited(... "output pin %u is 192KSR; skipped" ...);
		continue;
	}
	err = z_gpio_command(chip, pin | (vals[i] ? BIT(8) : 0));
	if (err)
		return err;
}
return z_param(chip, 0x0d, speakers ? d->dac2port_spk : d->dac2port_hp);
```

For the Z SE descriptor (`cards/z/z_cards.c`):

```c
.out_pins = { 7, 4, 1 }, .out_spk = { 0, 1, 1 }, .out_hp = { 1, 1, 0 },
.dac2port_spk = 0x18, .dac2port_hp = 0x12,
```

So at `z_hw_stage=2` the current S1 bring-up performs, in order:

1. BAR2 `0x320` write `0x0007` (pin 7, level 0 — unmute front),
2. BAR2 `0x320` write `0x0104` (pin 4, level 1 — HP amp),
3. pin 1: skipped while `z_pin1_verified=0`,
4. NID `0x15` `0x717=0x0d`, `0x718=0x18` (DAC2PORT, EX path).

All of this happens **after** `z_load_firmware()` and **before** the card is
registered, under `chip->z.mutex`.

### 2.2 What the S1 path never does

The 02q `z_bringup.c` calls `z_select_output()` but never calls:

- `z_gpio_init()` (NID-1 dir/mask/data `0x07/0x07/0x04/0x06`), and
- the in-tree SBZ "GPIO discoverability" sequence (NID 1 `0x793=0x00`,
  `0x794=0x53`, `0x790=0x23`), and
- any output pin-widget control / EAPD write.

It also writes pin `0x11 = 0x44` in `z_pre_dsp()` **before** the two codec
resets and does not re-apply it afterwards.

This is the actual gap: the driver toggles two vendor GPIO lines on a board
whose GPIO transport has not been brought up, then expects audio from a
line-out widget it never enabled.

## 3. Transport comparison: Z/Zx/Z SE vs ZxR vs in-tree

### 3.1 Where the numbers come from

- INF `6.0.102.0075` `ctHda.inf`: GPIO blocks `:760-765` (`0023`),
  `:767-772` (`0024`), `:774-779` (`0025`), `:781-786` (`0027`),
  `:789-794` (`0028`); all five are byte-identical. ZxR block `:797-811`.
- in-tree `sound/hda/codecs/ca0132.c` v6.17 (local copy
  `/tmp/opencode/ca0132_617.c`).
- `04b-z-pinmaps.md` §4 and §11; `04c-z-data-tables.md` §2.

### 3.2 Line map

| Function | Z/Zx/Z SE pin | Path | Dir | Inv | In-tree Z write | Spk | HP | Evidence |
|---|---|---:|---:|---:|---:|---:|---:|---|
| `AntiPop_MutePin` | 0 | 0 | out | 0 | none | — | — | `?` |
| `ExternalDACReset_Pin` | 5 | 0 | out | 0 | none | — | — | `[D]` |
| `ExternalDAC_192KSR_SelPin` | 1 | 0 | out | 0 | `0x320` on every switch | 1 | 0 | `[D]`/`?`, conflict |
| `FP_DetectPin` | 2 | 1 | **in** | 1 | none | — | — | `?` |
| `HPAMP_SHDNPin` | 4 | 1 | out | 1 | `0x320` 1 in both modes | 1 | 1 | `[D]` |
| `Front_MutePin` | 7 | 1 | out | 0 | `0x320` 0/1 | 0 | 1 | `[E]` |

ZxR for comparison: pins `0/1/2/3/4/5`, all path 1; output switch `{2,3,5}`
with speakers `{1,1,0}` and headphones `{0,1,1}`, DAC2PORT `0x24/0x21`.

### 3.3 Transport and initialisation

| Item | Z / Zx / Z SE (INF) | ZxR (INF) | in-tree `ca0132` |
|---|---|---|---|
| path 0 | NID 1 verbs: `SET_GPIO_DATA 0x715`, `SET_GPIO_MASK 0x716`, `SET_GPIO_DIRECTION 0x717`; reads `0xf15/0xf16/0xf17` | none | `ca0132_gpio_setup()` for QUIRK_SBZ: dir/mask `0x07`, data `0x04` then `0x06` |
| path 1 | CA0113 `BAR2+0x320`: `pin | (level << 8)`; read echoes command | same | `ca0113_mmio_gpio_set()` |
| GPIO "discoverability" | not in INF | not in INF | `ca0132_gpio_init()`: NID 1 `0x793=0x00`, `0x794=0x53`, `0x790=0x23` for SBZ/R3DI/AE5/AE7; **not** for ZXR |
| PCI quirk | `0023/0027` in table; `0028` **absent** | `0033` in table → QUIRK_SBZ, then codec SSID `0x11020033` → QUIRK_ZXR | `sbz_detect_quirk()` |
| 0028 if it were matched | codec SSID is `0x11020028`, so it would take the `default: QUIRK_SBZ` branch | — | not matched today |
| output switch | 7/4/1 | 2/3/5 | `quirk_out_set_data[QUIRK_SBZ]` / `[QUIRK_ZXR]` |
| pin widget/EAPD | not in INF | not in INF | `ca0132_alt_select_out()` sets EAPD and `PIN_OUT` on the selected pin and disables the other |

The path decode is the 04b reading of INF bits `23:16` (`0` = NID-1 verbs,
`1` = CA0113 BAR2). That is inferred from the Windows GPIO parser and is not
itself measured on a `0028` board; if the bit means something else, the
table below is the data to re-check first.

Consequences:

- **Pins 7 and 4 are path 1 on the Z group, and the current code uses
  path 1.** There is no 7/4 transport mismatch. The 04i/02p statement that
  `z_gpio_z[]` "marks most Z pins as path 0" is true of the array (4 of 6),
  but false for the two pins the switch actually drives.
- **Pin 1 is the only real path conflict.** The INF says path 0; the code
  (and the in-tree SBZ table) uses `0x320`. `z_pin1_verified=0` masks it
  today. The patch keeps it masked unconditionally.
- **The 0028 board is not a ZxR.** A ZxR needs neither the vendor
  discoverability writes nor the NID-1 setup; its BAR2 switch works without
  them. An SBZ does both. Which model 0028 follows is exactly the
  unmeasured variable.
- **Upstream has no `0x0028` quirk at all.** The in-tree driver today leaves
  a Z SE on the generic `QUIRK_NONE` path: no `gpio_init`, no
  `gpio_setup`, no `alt_select_out`, no SBZ pin map. The closest in-tree
  reference is therefore "what QUIRK_SBZ would do", not "what upstream does
  on a Z SE".

### 3.4 Latent inconsistency in `z_gpio_write()`

`z_gpio_write()` is unused, but its semantics do not match the output table:
`Z_GPIO_HPAMP_SHDN` has `invert = true` and `on_value = 1`, so
`z_gpio_write(chip, Z_GPIO_HPAMP_SHDN, true)` computes physical `0`. The
in-tree output switch writes physical `1` to enable the amp. Do not "fix"
`z_select_output()` by routing it through `z_gpio_write()`: it carries raw
levels, not logical function states. The patch adds a separate
`z_gpio_level_set()`.

## 4. Risk register

| # | Risk | Trigger | Symptom | Mitigation in this doc |
|---|---|---|---|---|
| R1 | Front-mute pin 7 write is ineffective | pin 7 only moves on the other transport, or needs the vendor discoverability sequence | echo may still be OK; output stays muted; S1 silent | mode 0/1 first; after-dump compares `0x320` to the command; mode 2 is the first pin write |
| R2 | HP-amp pin 4 is asserted into an unknown load | pin 4 physical level/meaning differs on 0028 | pop, amp/relay click, possible latch | mode 2 never touches pin 4; mode 3 is opt-in after speaker audio works |
| R3 | Pin 1 (192KSR) is driven | someone sets `z_pin1_verified=1`, or `z_gpio_init()` is called | 192 kHz select toggled at power-on; possible clock/DAC misbehaviour | patched `z_select_output()` never drives pin 1; `z_gpio_init()` stays off |
| R4 | BAR2 `0x320` accepts the command but no pin moves | 0028 needs NID-1 or the vendor init | echo matches, silence | the after-dump plus mode 0 baseline; if echo mismatches, stop |
| R5 | `z_gpio_init()` drives pins 0/1/2 | added to "make GPIO work" | writes 192KSR (0→1 in data 0x04→0x06) and direction-drives the FP-detect input | keep it disabled; not part of the patch |
| R6 | DAC2PORT `0x0d=0x18` is wrong for 0028 | inherited only from in-tree Z | wrong DAC/port selected, silence or wrong jack | mode 1 isolates it; DAC2PORT is gated and runs before the widget enable |
| R7 | Output widget `0x0b` never enabled | minimal path does no `PIN_WIDGET_CONTROL`/EAPD | silence that looks like a GPIO failure | mode 2 enables it before the GPIO write |
| R8 | Pin `0x11=0x44` is cleared by the codec reset | `z_pre_dsp()` before reset, no re-apply | rear line-out disabled; silence | separate capture; re-apply only after readback shows it cleared |
| R9 | Path-0 read-modify-write clobbers another masked pin | `z_gpio_std_set()` reads dir/mask/data and ORs one bit | unrelated GPIO changes | not used for pins 7/4; pin 1 is never written; mode 0 only reads |

The "relay" wording deserves a correction: the Z SE descriptor has no
`Z_CAP_SURROUND_RELAY` (that is ZxR-only, `z_cards.c` `Z_ZXR_Z_CAPS`). The
only relay-like line on a Z SE is the headphone-amplifier shutdown, pin 4.

## 5. Safe minimal bring-up

**Recommendation:** make the first Z SE hardware contact `z_out_gpio=0`.
That mode drives nothing, answers the transport questions in §6.2, and is
the only state that literally avoids mute, amp/relay and pin 1. Treat
`z_out_gpio=2` as a separate, explicitly approved step after the read-back
checks pass; never jump straight to the old `z_hw_stage=2` behaviour.

### 5.1 Gate ladder

`z_out_gpio` is a new `0444` module parameter (patch A):

| Value | Writes | Pins physically driven | `output_valid` | Use |
|---:|---|---|---|---|
| **0** (default) | none; GPIO dump only | none | no | first hardware contact; proves the card/PCM/controls without touching the analog output |
| 1 | DAC2PORT `0x0d` only | none | no | isolates the routing register from the pins |
| 2 | line-out `0x0b` EAPD+`PIN_OUT`, front-mute pin 7, DAC2PORT | `0x0b` widget, pin 7 | yes | minimal audible speaker path; pin 4 and pin 1 never |
| 3 | mode 2 + HP-amp pin 4 | + pin 4 | yes | full in-tree speaker/headphone switch |
| — | pin 1 | never written by `z_select_output()` | — | separate experiment after the 04b §11-5 capture |

Modes 0 and 1 deliberately keep `output_valid = false`; PCM 0 still opens
but `prepare` returns `-EIO`, exactly like the old `z_hw_stage<2` behaviour.
That is the safe state: the card registers, the mixer appears, and no
analog output line is driven.

### 5.2 Exact ops per mode

All verbs are CAD 1 (main codec), NID 1 unless stated.

**Mode 0 — read-only**

```text
GET  NID 1  0x0f17 (GPIO direction)   -> log
GET  NID 1  0x0f16 (GPIO mask)        -> log
GET  NID 1  0x0f15 (GPIO data)        -> log
READ BAR2   0x0320 (16-bit)           -> log
```

No writes. A `U32_MAX`/`0xffff` answer is logged, not fatal.

**Mode 1 — DAC2PORT only**

```text
poll  NID 0x15 VENDOR_CHIPIO_STATUS until idle
SET   NID 0x15 0x0717 = 0x0d   (PARAM_EX_ID)
SET   NID 0x15 0x0718 = 0x18   (PARAM_EX_VALUE, speakers; 0x12 headphones)
```

No GPIO and no widget write.

**Mode 2 — minimal audible speakers**

```text
WRITE BAR2 0x0320 = 0x0007     (pin 7, level 0; echo must read 0x0007)
DAC2PORT as mode 1
SET   NID 0x0b 0x070c = 0x01   (SET_EAPD_BTLENABLE)
SET   NID 0x0b 0x0707 = 0x40   (SET_PIN_WIDGET_CONTROL, OUT_EN)
GET   NID 0x0b 0x0f07          (verify OUT_EN; HP_EN must be clear)
```

The widget is enabled last, so the mute level and DAC2PORT are final before
the analog pin connects. This is the in-tree order (`..._quirk_set` first,
then the pin controls in `ca0132_alt_select_out()`).

`out_spk` is `{0,1,1}`, so pin 7 gets level 0. Pin 4 is skipped with a log
(`HP-amp pin 4 left alone`); pin 1 is skipped with a log (`192KSR; never
driven`).

**Mode 3 — add the headphone amp (speakers case)**

```text
WRITE BAR2 0x0320 = 0x0007     (pin 7, level 0)
WRITE BAR2 0x0320 = 0x0104     (pin 4, level 1; echo must read 0x0104)
DAC2PORT 0x0d = 0x18
EAPD 0x0b = 0x01; PIN_WIDGET 0x0b = 0x40; verify 0x0f07
```

Headphones (`speakers=false`, mode 3 only):

```text
WRITE BAR2 0x0320 = 0x0107     (pin 7 = 1, mute front)
WRITE BAR2 0x0320 = 0x0104     (pin 4 = 1)
DAC2PORT 0x0d = 0x12
SET   NID 0x0b 0x0707 = 0x00   (line-out off)
SET   NID 0x0f 0x0707 = 0xc0   (OUT_EN | HP_EN)
```

### 5.3 Ordering and gating

- `z_hw_stage=2` is still required; the ladder only subdivides stage 2.
- `z_out_gpio` is `0444`, so it cannot change under a loaded card.
- The ladder is entered only from `z_bringup_minimal()` (probe/resume), never
  from a mixer control; S1 has no `Output Select`.
- GPIO writes happen before DAC2PORT, and the widget/EAPD enable is last
  (same order as the in-tree `quirk_set` then `alt_select_out` sequence).
- Any write failure aborts before DAC2PORT and before `dsp_done=1`, so a
  failed output switch does not register a half-configured card.
- `output_valid` is set by patch B only when `z_hw_stage>=2 &&
  z_out_gpio>=2`; mode 0/1 cannot advertise a working output.
- The minimal path does not issue the in-tree DSP mute
  (`dspio 0x96 = SPEAKER_TUNING_MUTE`) around the switch. It runs at
  bring-up with no stream open, where the DSP is idle. If a click at mode 2
  is unacceptable, add the DSP mute as its own separate experiment rather
  than widening this patch.

### 5.4 What must stay off

- `z_pin1_verified=1`; pin 1 must not be part of S1 at all. The patch leaves
  the parameter defined for the later dedicated pin-1 experiment, but it no
  longer affects `z_select_output()`.
- `z_gpio_init()` (it writes `0x07/0x07/0x04/0x06`, i.e. it drives pins
  0, 1 and 2, including the FP-detect input).
- The NID 1 `0x793/0x794/0x790` discoverability sequence until a capture
  proves 0028 needs it. If mode 2 fails, try it as a separate experiment,
  not as part of the safe default.
- `z_route_init()`, `zxr_apply_output()`, `z_optical_codec()`,
  `z_set_mic_regs()`, any FX/InFX/OutFX block.

## 6. Checks before enabling output switching

### 6.1 Commands

```sh
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative z_family=1 z_hw_stage=2 z_out_gpio=0
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
echo snd-hda-codec-creative | sudo tee /sys/bus/pci/devices/$BDF/driver_override
echo "$BDF" | sudo tee /sys/bus/pci/drivers_probe
dmesg | tail -80

cat /sys/module/snd_hda_codec_creative/parameters/z_out_gpio   # 0
cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready
CARD=$(awk -F'[][]' '/SB-ZSE|Sound Blaster Z SE/{print $2; exit}' /proc/asound/cards)
awk -F'[][]' '/SB-ZSE|Sound Blaster Z SE/{print $2}' /proc/asound/cards
amixer -c "$CARD" scontrols
```

### 6.2 Required at mode 0

```text
Z SE: main codec confirmed (SSID 0x11020028)
Z SE: DSP ready (ctefx.bin, 0x40004 = 1)
Z: GPIO before output switch: NID-1 dir 0x.... mask 0x.... data 0x....; BAR2 0x320 0x....
Z: output switch speakers read-only (z_out_gpio=0), no pin driven
Z SE: z_hw_stage=2 z_out_gpio=0, output route not audible; PCM 0 prepare will fail
Z SE: PCM 0 path ready (stage 2)
```

There is **no** `Z: GPIO after output switch` at mode 0 (the function
returns before the second dump). If there is one, the gate is not working.

Acceptance criteria for the read-back:

1. `BAR2 0x320` is not `0xffff`. It is the CA0113 command echo; a dead
   region answers all ones.
2. Two consecutive loads return the same `0x320` value. Nothing in
   `z_bar2_init` writes `0x320`, so a change between loads with no GPIO
   command means the region is not a stable command echo.
3. The NID-1 triple is either readable (not `U32_MAX`) or consistently
   `NID-1 unavailable`. One load readable and the next not is a CORB/link
   problem, not GPIO.
4. `dmesg` has no `WARNING`, `BUG`, `Call trace` or `timeout`.
5. `pcm0p` exists, `pcm0c` does not, and the mixer is only
   `Master Playback Volume`, `Master Playback Switch`, `Card Model`.
6. `z_probe_ready & 4` is set (mode 0 still completes the card).

Then open and close PCM 0 without playing (or play and expect `-EIO` at
prepare):

```sh
aplay -D "plughw:$CARD,0" -f S16_LE -r 48000 -c 2 -d 1 /dev/zero || true
dmesg | tail -20
```

The second `Z: GPIO ...` dump must not appear. This proves the PCM/close
path does not touch GPIO behind the output gate.

### 6.3 Required at mode 1 (DAC2PORT only)

```sh
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative z_family=1 z_hw_stage=2 z_out_gpio=1
# re-bind as above
```

- `Z: output switch speakers` must **not** be `read-only`; there is no
  per-mode line, but the absence of the read-only line plus a second dump
  confirms the path ran.
- The before and after dumps must be byte-identical. Any change means a
  GPIO write leaked in.
- `BAR2 0x320` still reads the same value; DAC2PORT is not a GPIO.
- No `write failed` line. A pop here with the speaker connected means the
  front mute is not asserted at power-on; record it, and treat mode 2's
  unmute as a no-op before continuing.

### 6.4 Required at mode 2 (first pin write)

Expected new lines:

```text
Z: GPIO before output switch: ... BAR2 0x320 0x....   (recorded baseline)
Z: output pin 1 is 192KSR; never driven from output switch
Z: HP-amp pin 4 left alone (z_out_gpio=2)
Z: GPIO after output switch: ... BAR2 0x320 0x0007
```

Checks:

1. `0x320` after == `0x0007` (last command echo). If it is not, the BAR2
   write was rejected or another write raced it: stop, do not try mode 3.
2. NID-1 `data` bits 0..2 are unchanged from the mode 0 baseline. If they
   changed, something is doing a path-0 RMW.
3. `dmesg` has no `Z: output pin 7 path 1 write failed`.
4. `aplay` at 48 kHz now runs and is audible on the rear line-out.
5. If `0x320` echo is correct but there is no audio, the fault is **not**
   the pin-7 GPIO transport. Continue with, in order:
   - `0x0b` `PIN_WIDGET_CONTROL` read-back (`z_set_output_pin()` verifies
     `OUT_EN`; a mismatch would have failed the probe) and EAPD (write-only,
     no read-back),
   - DAC2PORT `0x0d` value,
   - pin `0x11` re-apply after reset (R8),
   - DSP route/clock, not GPIO.

Decision summary:

| Observation | Meaning | Next |
|---|---|---|
| `0x320` after != `0x0007` | transport/echo failed | stop; NID-1 or vendor-init experiment, not another pin |
| echo OK, NID-1 data changed | path-0 alias or RMW | stop; capture `0xf15` per pin |
| echo OK, still silent | widget/DAC2PORT/route | do not change GPIO; check `0x0b`, `0x0d`, `0x11` |
| speaker audio OK | pin 7 path 1 confirmed | mode 3 for pin 4, then pin 1 capture separately |

### 6.5 What to record for the next workstream

For every run, record in the S1 log:

- `lspci -vv -s $BDF` and `cat .../resource2` (BAR2 base/size),
- the exact before/after `z_gpio_dump` values,
- whether the NID-1 triple was readable,
- the `0x320` value after each command,
- the `amixer scontrols` list,
- whether audio was present and on which jack.

## 7. Patch plan

Two patches. A is standalone against the current source; B is one hunk on
top of C6c+C8b. Applying A without B is safe: the output stays read-only and
the old C8b code still sets `output_valid` at stage 2, but no pin is driven.
Applying B without A is not useful and does not apply (`z_out_gpio` is
defined by A).

ZxR is untouched: it never calls `z_select_output()` (it uses
`zxr_apply_output()`), and `z_out_gpio` has no other consumer. The ZxR
acceptance suite remains the release gate.

### 7.1 Apply check (verified)

Patch A alone, at `b289ace`:

```text
git apply --check /tmp/04o-A.patch      -> 0
git apply /tmp/04o-A.patch
make -j4                                -> 0, .ko linked, no warnings
```

Patches A+B on `b289ace` + the 02q combined C6c+C8b patch:

```text
git apply --check 02q-canonical.patch   -> 0
git apply         02q-canonical.patch
git apply --check /tmp/04o-A.patch      -> 0
git apply         /tmp/04o-A.patch
git apply --check /tmp/04o-B.patch      -> 0
git apply         /tmp/04o-B.patch
make -j4                                -> 0, .ko linked, no warnings
```

The two worktrees used were `/tmp/04o-sa` (A only) and `/tmp/04o-final`
(A+B). The shared checkout was not modified.

Patch hashes:

```text
A  1e339dcf31c335c21616a80f2fcaa6107f12b8bd8ff2675bd9d1e2889620c0fa
B  1404b61b37547562a4439114664d124e9e8ecee59463d85b3298cc4ff67c32af
```

Extract the two blocks below to files:

```sh
python3 - <<'EOF'
import re, pathlib
s = pathlib.Path("docs/dev/reverse/04o-s1-gpio-risk.md").read_text()
b = re.findall(r"^```diff\n(diff --git .*?)^```$", s, re.S | re.M)
pathlib.Path("/tmp/04o-A.patch").write_text(b[0])
pathlib.Path("/tmp/04o-B.patch").write_text(b[1])
EOF
```

### 7.2 Patch A — `cards/z/z/z_route.c`

Adds `z_out_gpio`, a read-only GPIO dump, a path-aware raw-level setter
with read-back, and the gated output switch. Pin 1 is unconditionally
removed from `z_select_output()`.

```diff
diff --git a/cards/z/z/z_route.c b/cards/z/z/z_route.c
index 4c14f1b..0f263f8 100644
--- a/cards/z/z/z_route.c
+++ b/cards/z/z/z_route.c
@@ -30,6 +30,24 @@ module_param(z_pin1_verified, bool, 0444);
 MODULE_PARM_DESC(z_pin1_verified,
 		 "allow output switching to drive GPIO pin 1 (default 0)");
 
+/*
+ * Output-domain write ladder.  The Z SE has the Z GPIO map from the INF but
+ * no captured behaviour, so no output pin is driven until a hardware session
+ * moves this value:
+ *
+ *   0  read-only probe (default): dump GPIO, write nothing
+ *   1  DAC2PORT (0x0d) only: route the DAC, still no pin drive
+ *   2  + front line-out widget 0x0b and front-mute pin 7 (speakers)
+ *   3  + headphone-amp pin 4 for the headphone output
+ *
+ * Pin 1 (ExternalDAC_192KSR_Sel) is never written by z_select_output() at
+ * any value; z_pin1_verified stays a separate, later experiment.
+ */
+int z_out_gpio;
+module_param(z_out_gpio, int, 0444);
+MODULE_PARM_DESC(z_out_gpio,
+		 "Z output writes: 0 read-only, 1 DAC2PORT, 2 +line-out/mute, 3 +HP amp");
+
 static inline bool z_stage(int n)
 {
 	return z_hw_stage >= n;
@@ -246,6 +264,79 @@ static int z_gpio_std_set(struct creative_chip *chip, u8 pin, bool value)
 	return err ?: z_write(chip, 1, AC_VERB_SET_GPIO_DATA, data);
 }
 
+/* Read-only NID-1 GPIO snapshot (path-0 transport). */
+static int z_gpio_std_get(struct creative_chip *chip, u32 *dir, u32 *mask,
+			  u32 *data)
+{
+	int err;
+
+	err = z_read(chip, Z_MAIN_CAD, 1, AC_VERB_GET_GPIO_DIRECTION, 0, dir);
+	err = err ?: z_read(chip, Z_MAIN_CAD, 1, AC_VERB_GET_GPIO_MASK, 0,
+			    mask);
+	return err ?: z_read(chip, Z_MAIN_CAD, 1, AC_VERB_GET_GPIO_DATA, 0,
+			     data);
+}
+
+/* Descriptor entry for a physical pin, or NULL when the pin is unknown. */
+static const struct z_gpio *z_gpio_pin(const struct z_card_desc *d, u8 pin)
+{
+	unsigned int i;
+
+	if (!d || !d->gpio)
+		return NULL;
+	for (i = 0; i < Z_GPIO_NR; i++)
+		if (d->gpio[i].valid && d->gpio[i].pin == pin)
+			return &d->gpio[i];
+	return NULL;
+}
+
+/*
+ * Drive one line at a raw physical level, on the transport the INF gives it.
+ * This is deliberately not z_gpio_write(): the output switch carries raw
+ * levels from out_spk/out_hp, not logical per-function "on" values.
+ */
+static int z_gpio_level_set(struct creative_chip *chip,
+			    const struct z_gpio *line, bool level)
+{
+	int err;
+
+	if (line->path)
+		return z_gpio_command(chip, line->pin | (level ? BIT(8) : 0));
+
+	err = z_gpio_std_set(chip, line->pin, level);
+	if (!err) {
+		u32 data;
+
+		err = z_read(chip, Z_MAIN_CAD, 1, AC_VERB_GET_GPIO_DATA, 0,
+			     &data);
+		if (!err && !!(data & BIT(line->pin)) != level)
+			err = -EIO;
+	}
+	return err;
+}
+
+/*
+ * Print the transport state before and after a switch.  A Z SE that does not
+ * implement one of the transports answers U32_MAX; log that instead of
+ * failing the probe.
+ */
+static void z_gpio_dump(struct creative_chip *chip, const char *when)
+{
+	u16 bar = creative_ext_readw(chip, ZXR_GPIO_CTL);
+	u32 dir = 0, mask = 0, data = 0;
+	int err;
+
+	err = z_gpio_std_get(chip, &dir, &mask, &data);
+	if (err)
+		dev_info(chip->dev,
+			 "Z: GPIO %s: NID-1 unavailable (%d); BAR2 0x320 %#06x\n",
+			 when, err, bar);
+	else
+		dev_info(chip->dev,
+			 "Z: GPIO %s: NID-1 dir %#06x mask %#06x data %#06x; BAR2 0x320 %#06x\n",
+			 when, dir, mask, data, bar);
+}
+
 int z_gpio_write(struct creative_chip *chip, enum z_gpio_fn id, bool value)
 {
 	const struct z_card_desc *d = z_card(chip);
@@ -297,19 +388,29 @@ int __maybe_unused z_set_mic_regs(struct creative_chip *chip)
 	return err ?: creative_dsp_chipio_write(chip, 0x18b09c, 0x0000000c);
 }
 
+/* Front line-out and rear headphone widgets on the Z/Zx/Z SE pin map. */
+#define Z_FRONT_LINE_OUT_NID	0x0b
+#define Z_REAR_HP_NID		0x0f
+
 /*
  * Z output switch (CA617:1411-1431):
  *   speakers:   GPIO 7=0, 4=1, 1=1; DAC2PORT 0x0d=0x18
  *   headphones: GPIO 7=1, 4=1, 1=0; DAC2PORT 0x0d=0x12
- * GPIO first, DAC2PORT last. Pin 1 is skipped unless z_pin1_verified.
+ * GPIO first, DAC2PORT last.
+ *
+ * On Z/Zx/Z SE the INF puts pin 7 (front mute) and pin 4 (HP-amp shutdown)
+ * on the BAR2 path (0x320) and pin 1 (192KSR) on NID-1.  The writes are
+ * therefore split by the descriptor's per-line path, and pin 1 is never
+ * driven here.  z_out_gpio gates every output-domain write.
  */
 int z_select_output(struct creative_chip *chip, bool speakers)
 {
 	const struct z_card_desc *d = z_card(chip);
 	const struct z_gpio *ksr;
+	const struct z_gpio *line;
 	const u8 *vals;
 	unsigned int i;
-	int err;
+	int err = 0;
 
 	if (!d)
 		return -ENODEV;
@@ -319,23 +420,92 @@ int z_select_output(struct creative_chip *chip, bool speakers)
 			 speakers ? "speakers" : "headphones", z_hw_stage);
 		return 0;
 	}
+
+	z_gpio_dump(chip, "before output switch");
+
+	if (z_out_gpio <= 0) {
+		dev_info(chip->dev,
+			 "Z: output switch %s read-only (z_out_gpio=0), no pin driven\n",
+			 speakers ? "speakers" : "headphones");
+		return 0;
+	}
+	if (!speakers && z_out_gpio < 3) {
+		dev_info(chip->dev,
+			 "Z: headphone switch needs z_out_gpio=3; skipped at %d\n",
+			 z_out_gpio);
+		return 0;
+	}
+
 	vals = speakers ? d->out_spk : d->out_hp;
-	ksr = d->gpio ? &d->gpio[Z_GPIO_192KSR] : NULL;
-	for (i = 0; i < ARRAY_SIZE(d->out_pins); i++) {
-		u8 pin = d->out_pins[i];
-
-		if (ksr && ksr->valid && pin == ksr->pin && !z_pin1_verified) {
-			dev_info_ratelimited(chip->dev,
-				"Z: output pin %u is 192KSR; skipped (set z_pin1_verified=1 after capture)\n",
-				pin);
-			continue;
+
+	if (z_out_gpio >= 2) {
+		ksr = d->gpio ? &d->gpio[Z_GPIO_192KSR] : NULL;
+		for (i = 0; i < ARRAY_SIZE(d->out_pins); i++) {
+			u8 pin = d->out_pins[i];
+
+			if (ksr && ksr->valid && pin == ksr->pin) {
+				dev_info_ratelimited(chip->dev,
+					"Z: output pin %u is 192KSR; never driven from output switch\n",
+					pin);
+				continue;
+			}
+			line = z_gpio_pin(d, pin);
+			if (!line || line->input) {
+				dev_warn(chip->dev,
+					 "Z: output pin %u has no verified GPIO line; skipped\n",
+					 pin);
+				continue;
+			}
+			if (z_out_gpio < 3 &&
+			    line == &d->gpio[Z_GPIO_HPAMP_SHDN]) {
+				dev_info(chip->dev,
+					 "Z: HP-amp pin %u left alone (z_out_gpio=%d)\n",
+					 pin, z_out_gpio);
+				continue;
+			}
+			err = z_gpio_level_set(chip, line, vals[i]);
+			if (err) {
+				dev_err(chip->dev,
+					"Z: output pin %u path %u write failed (%d)\n",
+					pin, line->path, err);
+				return err;
+			}
+		}
+	}
+
+	if (z_out_gpio >= 1) {
+		err = z_param(chip, 0x0d,
+			       speakers ? d->dac2port_spk : d->dac2port_hp);
+		if (err)
+			return err;
+	}
+
+	if (z_out_gpio >= 2) {
+		/*
+		 * Standard HDA widget enable, not a vendor GPIO line.  It is
+		 * last so the mute level and DAC2PORT are final before the
+		 * analog pin connects.
+		 */
+		if (speakers) {
+			err = z_write(chip, Z_FRONT_LINE_OUT_NID,
+				      AC_VERB_SET_EAPD_BTLENABLE, 0x01);
+			if (err)
+				return err;
 		}
-		err = z_gpio_command(chip, pin | (vals[i] ? BIT(8) : 0));
+		err = z_set_output_pin(chip, Z_FRONT_LINE_OUT_NID,
+				       speakers ? AC_PINCTL_OUT_EN : 0);
 		if (err)
 			return err;
+		if (!speakers) {
+			err = z_set_output_pin(chip, Z_REAR_HP_NID,
+					       AC_PINCTL_OUT_EN | AC_PINCTL_HP_EN);
+			if (err)
+				return err;
+		}
 	}
-	return z_param(chip, 0x0d,
-			 speakers ? d->dac2port_spk : d->dac2port_hp);
+
+	z_gpio_dump(chip, "after output switch");
+	return 0;
 }
 
 /* Z processed route: 0x14 + 12-word 0x0c for the alt DAC map. */
```

### 7.3 Patch B — `cards/z/z_bringup.c`

Applies after C6c+C8b (the file does not exist before it). It stops C8b
from advertising a working output when the ladder is still read-only.

```diff
diff --git a/cards/z/z_bringup.c b/cards/z/z_bringup.c
--- a/cards/z/z_bringup.c
+++ b/cards/z/z_bringup.c
@@ -177,13 +177,13 @@
 		dev_err(chip->dev, "Z SE: output switch failed (%d)\n", err);
 		goto out;
 	}
-	if (z_hw_stage >= 2) {
+	if (z_hw_stage >= 2 && z_out_gpio >= 2) {
 		chip->z.output = Z_OUTPUT_SPEAKERS;
 		chip->z.output_valid = true;
 	} else {
 		dev_warn(chip->dev,
-			 "Z SE: z_hw_stage=%d, output route not applied; PCM 0 prepare will fail\n",
-			 z_hw_stage);
+			 "Z SE: z_hw_stage=%d z_out_gpio=%d, output route not audible; PCM 0 prepare will fail\n",
+			 z_hw_stage, z_out_gpio);
 	}
 	vol_err = z_set_volume(chip, chip->z.volume);
 	if (vol_err)
```

### 7.4 Rollback

```sh
git apply -R /tmp/04o-B.patch
git apply -R /tmp/04o-A.patch
make -j4
```

`z_out_gpio` defaults to 0, so even without a rollback a fresh load never
drives an output pin.

## 8. What the S1 contract must change

The 04i/02p S1 contract assumes `z_hw_stage=2` is enough for audio. With this
ladder:

- **S1a (safe)** — `z_out_gpio=0`: card, PCM 0 (`pcm0p` only), Master
  controls, DSP, `z_probe_ready & 4`. Playback prepare returns `-EIO`.
  This is the first hardware run.
- **S1b (routing)** — `z_out_gpio=1`: DAC2PORT only, still no pin. Same
  card/PCM/control result.
- **S1c (audible)** — `z_out_gpio=2`: minimal speakers. `pcm0p` playback
  works.
- **S1d (HP)** — `z_out_gpio=3`: adds pin 4.

`tests/z-family-probe.sh`, `05m-zse-matrix.md` and `05s-c8c.md` currently
treat S1 as "stage 2 == playback". They must accept S1a/S1b (card + PCM
registration, no playback) before they can be a strict gate, and the new
`Z: GPIO ...` lines must be part of the expected dmesg. This workstream did
not edit tests or docs other than this file.

## 9. Unknowns

| # | Unknown | Why it blocks a stronger claim | Capture |
|---|---|---|---|
| U1 | Does 0028 move path-1 pins 7/4 through BAR2 `0x320` without the vendor init? | the whole mode-2 write | 04b §11-3; after-dump echo + scope/multimeter on the mute line |
| U2 | Does `0x320` read reflect pin state or only the last command? | the "echo OK" check only proves register acceptance | toggle pin via known-good path and read `0x320`/`0xf15` |
| U3 | Does NID-1 `0xf15` reflect pins 7/4 too? | path-0 RMW safety, after-dump interpretation | read `0xf15` with pin 7 known 0 and 1 |
| U4 | Pin 1 semantics: 192KSR (INF) or per-output toggle (in-tree) | whether pin 1 can ever join the switch | 04b §11-5 |
| U5 | Pin 4 `HPAMP_SHDN` polarity: 1 = enabled (`[D]`) or 1 = shutdown (invert bit)? | mode 3 | 04b §11-9 |
| U6 | DAC2PORT `0x18/0x12` on 0028 | mode 1/2 audio | 04b §11-4 |
| U7 | Does the codec reset clear pin `0x11=0x44`? | silence after a correct GPIO write | read `GET_PIN_WIDGET_CONTROL 0x11` after reset and after `z_pre_dsp` |
| U8 | Does 0028 need NID 1 `0x793/0x794/0x790`? | if mode 2 echo fails | Windows trace or A/B on hardware |
| U9 | Which pin is the physical rear line-out on 0028 (`0x0b` per INF)? | silent-but-echo-OK case | jack continuity / play per pin |
| U10 | Does the DSP (ctefx.bin) program pin widgets itself? | whether mode 2's `0x0b` write is redundant | read `0x0f07` before/after firmware load |

## 10. Sources

- `cards/z/z/z_route.c` (`z_gpio_std_set`, `z_gpio_write`, `z_gpio_init`,
  `z_select_output`), `cards/z/z/z.c` (`z_gpio_z`),
  `cards/z/z_cards.c` (`Z_PROFILE_ROW`, `out_pins`),
  `cards/z/z.h` (`struct z_gpio`, `Z_GPIO_*`), `cards/z/zxr/zxr_core.c`
  (`z_gpio_command`, `ZXR_GPIO_CTL`), `cards/z/z_seq.c` (`z_param`,
  `z_set_output_pin`, `z_init_verbs`).
- 02q `cards/z/z_bringup.c` (`z_prepare_codec_minimal`,
  `z_bringup_minimal`) and `cards/z/z_family.c` include order.
- `/tmp/opencode/ca0132_617.c`: `ca0113_mmio_gpio_set` (3652),
  `ca0132_gpio_init` (3754), `ca0132_gpio_setup` (3777),
  `quirk_out_set_data[QUIRK_SBZ]` (1411), `ca0132_alt_select_out_quirk_set`
  (4672), `ca0132_alt_select_out` (4766), `ca0132_alt_init` (9455),
  `sbz_detect_quirk` (9949), quirk table (1294).
- `04b-z-pinmaps.md` §4.2-4.4, §10.1-10.4, §11; `04c-z-data-tables.md`
  §2.1-2.4, §7; `04i-c8b.md` §3.2, §8, §11; `04l-s1-pcm0p.md` §3;
  `02p-c6c-c8b-over-r3.md` §8.
