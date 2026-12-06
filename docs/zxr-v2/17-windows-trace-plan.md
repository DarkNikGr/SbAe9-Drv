# 17 — Windows trace plan (next step for the firmware/feature gaps)

Status: **blocked on a Windows machine/trace.** This file is the exact
procedure to capture what the Linux side is missing. The ZxR driver
(6.0.102.0074) has no WPP/ETW provider; only `DbgPrint` is imported, so a
kernel debugger or a bus/MMIO capture is required.

## What the trace must close

| ID | Gap | What to capture |
|---|---|---|
| O1 | Windows firmware audio ABI (image+overlay loads, WUH RMS 0) | Full boot/route write order with the Windows image, especially `0x18b008`, `0x96/0x3c`, `0x31/0`, `0x96/0x3a`, SCP/ChipIO writes |
| O2 | CenterEQ value encoding (`0x96/0x20`) | Payload for Above/Below, defaults, when it is sent |
| O3 | Mic EQ centre/width (`0x95/0x1c..0x2b`) | Units, ranges, defaults while moving the Windows sliders |
| O4 | Polarity payload (`0x96/0x29..0x2e`) | Payload/order when toggling “Invert speaker polarity” |

These are the only technical items blocking a literal “100% like Windows”.
O5/O6 are licensing/Windows-API exclusions, O7 needs a receiver, O8 needs a
source, O9 needs a suspend/resume run.

## Recommended capture: WinDbg kernel debug + BAR/MMIO watch

Requirements: a Windows 10/11 machine with the ZxR (or a VM with PCI
passthrough), the official 6.0.102.0074 driver, administrator, and a second
machine for WinDbg (USB or network kernel debugging).

1. Enable kernel debugging on the target (reboot required):
   ```bat
   bcdedit /debug on
   bcdedit /dbgsettings usb targetname:ZXRDBG
   ```
   (or `net hostip:… port:… key:…`). Attach WinDbg before boot if possible.
2. Find the driver and its base:
   ```
   lm m ctHda
   ```
   The offsets below are RVAs from `findings/14-win-firmware-routing.md`;
   add the module base (`ctHda+0x…`). ASLR changes the base, not the RVA.
3. Watch the vendor register that carries the DSP hold/mute state:
   ```
   !arbiter 4            ; BAR list for the ZxR
   !pcitree
   ba w4 <BAR2+0x18b008> ".printf \"18b008 %x\\n\", @eax; g"
   ```
   Adjust the access width to the write (the driver writes 32-bit words;
   `ba w4` catches them). Do the same for the SCP/ChipIO command/data
   registers identified in the disassembly if the exact write function is
   not obvious.
4. Break/log the known Windows functions (2020 x64 RVAs; verify with
   `u ctHda+<rva>` before setting):
   - `+0xa085` — `0x18b008` hold pulse at playback/output transition
   - `+0xf637` — `0x18b008` clear at stop
   - `+0x9e88` — PMR1 `0x18b030` (PDSNS)
   - `+0x80dc` — pin-config writer (0x71c..0x71f)
   - `+0xe570` — `SetOutputMode` (DAC2PORT/relay)
   - `+0x2aae`, `+0x2b18` — post-load defaults (`0x96/0x3c`, `0x31/0`)
   Log the call arguments with `.printf` and `g`; keep a `.logopen` file.
5. If function breakpoints are too noisy, the definitive capture is a
   PCIe analyzer on the card's slot. It records every MMIO write with
   timestamps and removes all driver/debugger guesswork.

## Minimum scenario set

Do these in one session, with a marker/timestamp between each:

1. **Cold boot** to the desktop, no audio (firmware load + default route).
2. **First playback**: 1 kHz stereo 48 kHz on Speakers, then on Headphones.
3. **Direct**: 192 kHz in Direct Stereo, then leave Direct to Speakers.
4. **5.1**: 6-channel playback with the 5.1 speaker config.
5. **Features**: toggle Mic EQ (one band), polarity (one channel), CenterEQ
   Above/Below, sub gain, 600 Ω, monitor level.
6. **Suspend/resume** once.

The first two are the highest value for O1; the feature toggles close
O2–O4. A boot trace alone answers the firmware ABI question.

## Also collect (cheap, no debugger)

- `ctHda.inf`, driver version/hashes, and the registry key
  `HKLM\SYSTEM\CurrentControlSet\Control\Class\{4d36e96c-…}\…\DriverSettings`
  (especially `Context`, `SpeakerMode`, `LineOutConfigOverWrite`).
- BAR0/BAR2 dumps with RWEverything at: after boot, after first playback,
  after Direct exit, after each feature toggle. These give the expected
  register state even if the command order is missed.
- The Windows control-panel version and the exact `SBZ.exe` build.

## Package to send back

Zip with:
```
trace.etl / windbg.log      (timestamps, function/RVA, args, MMIO writes)
bar-boot.bin bar-<scenario>.bin
driver-hashes.txt inf/ registry.txt
scenarios.txt               (order + wall-clock markers)
```
State the card slot, Windows build, driver version and whether the image
was the official 2020 package.

## What we will do with it

1. Diff the Windows writes against `creative_zxr_seq.c` / `creative_zxr_dsp.c`
   and add only the missing writes under `zxr_winfw=1` first.
2. A/B the Windows image against `ctefx.bin` (WUH RMS + front-RCA loop),
   then decide whether any write belongs in the default path.
3. Decode `0x96/0x20`, `0x95/1c..2b`, `0x96/29..2e` and add the remaining
   controls (or document the exact payload/range).
4. Re-run `tests/zxr-acceptance.sh --with-hardware --release-pipewire` and
   the strict suite; update `15-final-parity.md`.

## What only the user can provide

- A Windows machine/VM with the ZxR and debug access (or a PCIe trace).
- A receiver on the DBpro optical output (O7).
- A TOSLINK/RCA source for the DBpro rate lock (O8).
- A suspend/resume session (O9).

Until then, the default path (`ctefx.bin`) is the verified configuration;
the Windows image stays opt-in and default 0.
