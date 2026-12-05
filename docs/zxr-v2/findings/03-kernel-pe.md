# 03 — Kernel PE analysis (ctHda.sys / ctHDb.sys)

Status: **wave 1, agent 3**. Scope: static analysis of the two kernel drivers in
`.../Sound Blaster Z-Series/Program/Driver/AMD64/`. Read-only; no controls,
modules or audio were touched. Helper scripts and raw dumps live in
`/home/darknik/work/zxr-v2-win/extract/agent3/` (not in git).

Hashes verified against `/home/darknik/work/zxr-v2-win/manifest.sha256`:

| file | size | sha256 | build (UTC) |
|---|---|---|---|
| ctHda.sys | 1,065,728 | `ecb66a61e5ad85f63677139dc0563ab80451f8386f11807be032e35666078db6` | 2014-11-17 05:06:55 |
| ctHDb.sys | 34,048 | `8f5982f8a59cd68a28c1b9e68dca37be16a936250bd0fc3fb3d195a8ba73738b` | 2014-11-17 05:07:14 |

Both are 64-bit `PE32+` kernel drivers, `FileVersion 6.0.102.0032-1.02.0000`,
company *Creative Technology Ltd*, PDB `c:\cbs\build\db1125~1\in\malcol~1\build\WinLH\fre\amd64\cthda.pdb`
/ `cthdb.pdb`. Both carry a `WIN_CERTIFICATE` (type 2, 0x2300 bytes) signed by
*Creative Technology Ltd* through *DigiCert High Assurance Code Signing CA-1*
with a DigiCert timestamp countersignature. Checksums match the headers.

Tooling: `python3` + `pefile 2024.8.26`, `capstone 5.0.7`, `strings -el`,
`objdump`, `openssl`. Function boundaries are taken from `.pdata`
(`RUNTIME_FUNCTION`), not guessed.

---

## 1. PE structure

### ctHda.sys (codec/miniport driver — "Sound Blaster Audio Driver")

| section | VA | vsize | raw ptr | raw size | chars | entropy |
|---|---|---|---|---|---|---|
| .text | 0x001000 | 0x01ca94 | 0x000400 | 0x01cc00 | RX | 6.26 |
| .rdata | 0x01e000 | 0x0cc218 | 0x01d000 | 0x0cc400 | R | 3.57 |
| .data | 0x0eb000 | 0x01072c | 0x0e9400 | 0x010400 | RW | 6.56 |
| .pdata | 0x0fc000 | 0x001410 | 0x0f9800 | 0x001600 | R | 5.01 |
| PAGE | 0x0fe000 | 0x004fb6 | 0x0fae00 | 0x005000 | RX | 6.33 |
| INIT | 0x103000 | 0x0008b2 | 0x0ffe00 | 0x000a00 | RX, discardable | 4.77 |
| .rsrc | 0x104000 | 0x0003a8 | 0x100800 | 0x000400 | R | 3.08 |
| .reloc | 0x105000 | 0x001354 | 0x100c00 | 0x001400 | R | 3.44 |

* ImageBase `0x10000`, SizeOfImage `0x107000`, `AddressOfEntryPoint 0x103008`.
  That stub is the MSVC `__security_init_cookie` prologue and `jmp 0xfe008`
  (the real `DriverEntry`, which calls `PcInitializeAdapterDriver`).
* Checksum `0x111a8b` (computed equal). `.pdata` covers **428 functions**.
* Resources: only `RT_VERSION` (1033, 840 bytes). No embedded firmware, no
  manifest, no WMI MOF.
* Debug dir: CODEVIEW/RSDS, PDB path above.

### ctHDb.sys (HD-audio bus filter — "Sound Blaster Audio Controller Driver")

| section | VA | vsize | raw ptr | raw size | chars | entropy |
|---|---|---|---|---|---|---|
| .text | 0x001000 | 0x0033e0 | 0x000400 | 0x003400 | RX | 6.15 |
| .rdata | 0x005000 | 0x000578 | 0x003800 | 0x000600 | R | 4.10 |
| .data | 0x006000 | 0x000ee0 | 0x003e00 | 0x000c00 | RW | 3.37 |
| .pdata | 0x007000 | 0x00024c | 0x004a00 | 0x000400 | R | 2.62 |
| PAGE | 0x008000 | 0x00083e | 0x004e00 | 0x000a00 | RX | 5.22 |
| INIT | 0x009000 | 0x0003ca | 0x005800 | 0x000400 | RX, discardable | 4.73 |
| .rsrc | 0x00a000 | 0x0003c0 | 0x005c00 | 0x000400 | R | 3.14 |
| .reloc | 0x00b000 | 0x0000f0 | 0x006000 | 0x000200 | R | 1.96 |

* ImageBase `0x10000`, SizeOfImage `0xc000`, entry `0x9008` (INIT).
  `.pdata` covers **49 functions**.
* Only `RT_VERSION`. Signed, same certificate chain.

### Exports

**Neither driver exports anything.** Both are pure PnP/portcls drivers. All
cross-driver traffic is by device interfaces and IOCTLs (§4).

### Version resources

| | ctHda.sys | ctHDb.sys |
|---|---|---|
| FileDescription | Sound Blaster Audio Driver | Sound Blaster Audio Controller Driver |
| FileVersion | 6.0.102.0032-1.02.0000 | 6.0.102.0032-1.02.0000 |
| ProductName | Sound Blaster | Sound Blaster |
| OriginalFilename | CtHda.sys | CtHdb.sys |
| Copyright | 2010-2014 Creative Technology Ltd | 2010-2014 Creative Technology Ltd |

The INF (`ctHda.inf:10`) confirms `DriverVer=11/17/2014, 6.0.102.0032`, and the
ZxR rows are `PCI\VEN_1102&DEV_0012&SUBSYS_00331102` (controller) and
`HDAUDIO\FUNC_01&VEN_1102&DEV_0011&SUBSYS_11020033` (codec).

---

## 2. Imports (behaviour-revealing subset)

### ctHda.sys — 69 imports: `ntoskrnl.exe` (57) + `portcls.sys` (12)

`portcls.sys`: `PcInitializeAdapterDriver`, `PcAddAdapterDevice`,
`PcDispatchIrp`, `PcForwardIrpSynchronous`, `PcRegisterPhysicalConnection`,
`PcAddContentHandlers`, `PcRegisterAdapterPowerManagement`, `PcNewRegistryKey`,
`PcNewPort`, `PcRegisterSubdevice`, `PcRequestNewPowerState`,
`PcGetTimeInterval`.

`ntoskrnl.exe`, grouped by what it tells us:

* **Device interfaces / IOCTL plumbing** — `IoRegisterDeviceInterface`,
  `IoSetDeviceInterfaceState`, `IoGetDeviceInterfaces`,
  `IoGetDeviceObjectPointer`, `IoBuildDeviceIoControlRequest`,
  `IoAllocateIrp`, `IofCallDriver`, `IofCompleteRequest`, `ObReferenceObjectByHandle`,
  `ObfDereferenceObject`, `RtlGUIDFromString` (parses a GUID string from registry).
* **Registry / strings** — `IoGetDeviceProperty` (hardware ID, then `_wcsupr`),
  `RtlInitUnicodeString`, `RtlCompareUnicodeString`, `RtlAppendUnicodeToString`,
  `swprintf`, `wcsstr`, `PcNewRegistryKey`.
* **Interrupt/deferred work** — **no** `IoConnectInterrupt`,
  `KeSynchronizeExecution`, `WdfInterrupt*`, or DMA-adapter imports. The driver
  relies on `KeInitializeDpc`, `KeSetTimer`, `KeSetTimerEx`,
  `KeInitializeTimerEx`, `KeCancelTimer`, `KeRemoveQueueDpc`,
  `IoAllocateWorkItem`, `IoQueueWorkItem`, `KeFlushQueuedDpcs`,
  `KeAcquireSpinLockRaiseToDpc`, `KeAcquireInStackQueuedSpinLockAtDpcLevel`.
  Hardware interrupts are owned by the HDA bus/portcls; ctHda polls/defers.
* **DMA buffers** — `MmMapLockedPagesSpecifyCache`, `MmUnmapLockedPages`
  (user pages for the GPDHDA DMA protocol; see §4).
* **Power** — `PcRequestNewPowerState`, `PcRegisterAdapterPowerManagement`.
* **WMI** — **none** (no `*Wmi*`, no `Wmi*` imports).
* **IO/probing** — `ProbeForRead`, `ProbeForWrite` (user-buffer validation on
  the `\GPDHDA` IOCTL path).
* Misc: `KeBugCheckEx`, `_purecall`, `__C_specific_handler`, `srand`/`rand`,
  `KeQueryTimeIncrement`, `KeEnterGuardedRegion`/`KeLeaveGuardedRegion`.

### ctHDb.sys — 26 imports: `ntoskrnl.exe` (24) + `HAL.dll` (1) + `portcls.sys` (1)

`HAL.dll: KeStallExecutionProcessor` (µs busy-wait for the HDA immediate-command
mailbox). `portcls.sys: PcNewRegistryKey`.

`ntoskrnl.exe`: `IoCreateDevice`, `IoCreateSymbolicLink`, `IoDeleteDevice`,
`IoDeleteSymbolicLink`, `IoAttachDeviceToDeviceStack`, `IoDetachDevice`,
`IofCallDriver`, `IoBuildSynchronousFsdRequest`, `IofCompleteRequest`,
`IoGetDeviceProperty`, `MmMapIoSpace`, `MmUnmapIoSpace`,
`ExAllocatePoolWithTag`, `ExFreePool`, `ExFreePoolWithTag`,
`KeInitializeEvent`, `KeSetEvent`, `KeWaitForSingleObject`,
`KeDelayExecutionThread`, `KeBugCheckEx`, `RtlInitUnicodeString`, `swprintf`,
`wcsstr`, `_wcsupr`.

`MmMapIoSpace` + `KeStallExecutionProcessor` are the fingerprints of ctHDb's
job: it maps the HDA controller BAR and drives the **Immediate Command**
registers (`0x60`/`0x64`/`0x68`) itself, below the Microsoft HDA bus driver.

---

## 3. String / offset map (curated)

RVAs are image RVAs; file offsets are given where useful. `fn` = the `.pdata`
function that references the string (first few).

### ctHda.sys

| RVA | file off | section | string | fn |
|---|---|---|---|---|
| 0x01c780 | 0x01bb80 | .text | `SpeakerConfigAttrib` | 0x145c |
| 0x01c7b0 | 0x01bbb0 | .text | `DriverSettings` | 0x145c, 0x25fc, 0x2ed0 |
| 0x01c810 | 0x01bc10 | .text | `SupportedMultiplexInputs` | 0x145c |
| 0x01c850 | 0x01bc50 | .text | `SupportedMultiplexOutputs` | 0x145c |
| 0x01c8e0 | 0x01bce0 | .text | `MultichannelBasicRatesOnly` | 0x145c |
| 0x01c920 | 0x01bd20 | .text | `PcHMicGain` / `PcHNMicGain` | 0x145c |
| 0x01c970 | 0x01bd70 | .text | `DspLoaded` | 0x22d4, 0x25fc |
| 0x01c990 | 0x01bd90 | .text | `DspImage` | 0x22d4, 0x25fc, 0x31f0 |
| 0x01c9b0 | 0x01bdb0 | .text | `LoadImage` | 0x25fc, 0x31f0, 0x424c |
| 0x01ca20 | 0x01be20 | .text | `DSPLoadFail` | 0x25fc |
| 0x01cac0 | 0x01bec0 | .text | `VIPMasterControl` / `VIPSource` | 0x25fc, 0x2ffc, 0x51d0 |
| 0x01caf0 | 0x01bef0 | .text | `SpdifOutSource` | 0x25fc, 0x2ed0 |
| 0x01cb10 | 0x01bf10 | .text | `THXMasterControl` | 0x25fc, 0x31f0, 0x5a90 |
| 0x01cbf0 | 0x01bff0 | .text | `SpeakerMode` | 0x4468, 0x6244, 0x73bc |
| 0x01cc20 | 0x01c020 | .text | `HeadphoneMuteSpeaker` | 0x31f0, 0xc7a8 |
| 0x01cc50 | 0x01c050 | .text | `DefaultGpioAssignment` | 0x7004, 0x71c4 |
| 0x01cc80 | 0x01c080 | .text | `DefaultGpioInOut` | 0x7004, 0x71c4 |
| 0x01ccb0 | 0x01c0b0 | .text | `DefaultGpioData` | 0x7004, 0x71c4 |
| 0x01cd90 | 0x01c190 | .text | `HW_CTL_MX_BSIZE` | 0x9e88 |
| 0x01cdb0 | 0x01c1b0 | .text | `PortA10KOhmLoad` | 0x9e88, 0xb834 |
| 0x01cdd0 | 0x01c1d0 | .text | `CodecConfig` | 0x6244, 0x9e88, 0xb834 |
| 0x01cdf0 | 0x01c1f0 | .text | `PortD10KOhmLoad` | 0x9e88, 0xb834 |
| 0x01ce10 | 0x01c210 | .text | `PMR1_PDSNS` | 0x9e88 |
| 0x01ce30 | 0x01c230 | .text | `PMR1_SNSP` | 0x9e88 |
| 0x01ce90 | 0x01c290 | .text | `UseI2SDAC` | 0xb834, 0x11600, 0x120d4 |
| 0x01cf90 | 0x01c390 | .text | `DoCodecRecovery` | 0xb834 |
| 0x01d130 | 0x01c530 | .text | `DirectOut` | 0xd3fc |
| 0x01d2c0 | 0x01c6c0 | .text | `EnableSpdif2Out` | 0xf12c |
| 0x01d300 | 0x01c700 | .text | `Verb_%d` | 0x10238 |
| 0x01d310 | 0x01c710 | .text | `Config_%02X` | 0x10038, 0x10364, 0x10430 |
| 0x01d330 | 0x01c730 | .text | `PinConfig` | 0x10364, 0x10430 |
| 0x01d350 | 0x01c750 | .text | `OriginalPinConfig` | 0x10038, 0x10430 |
| 0x01d380 | 0x01c780 | .text | `ConfigEx_%02X` | 0x10430 |
| 0x01d3a0 | 0x01c7a0 | .text | `FP_DetectPin` | 0x10958 |
| 0x01d3c0 | 0x01c7c0 | .text | `FPHPSideLR_SelPin` | 0x10958 |
| 0x01d3f0 | 0x01c7f0 | .text | `FPHPSideLR_MutePin` | 0x10958 |
| 0x01d450 | 0x01c850 | .text | `FPHPCenterLFE_SelPin` | 0x10958 |
| 0x01d480 | 0x01c880 | .text | `FPHPCenterLFE_MutePin` | 0x10958 |
| 0x01d4b0 | 0x01c8b0 | .text | `HPAMP_SHDNPin` | 0x10958 |
| 0x01d500 | 0x01c900 | .text | `ExternalDACReset_Pin` | 0x10958 |
| 0x01d530 | 0x01c930 | .text | `ExternalDAC_192KSR_SelPin` | 0x10958 |
| 0x01d570 | 0x01c970 | .text | `AntiPop_MutePin` | 0x10958 |
| 0x01d590 | 0x01c990 | .text | `Front_MutePin` | 0x10958 |
| 0x01d5b0 | 0x01c9b0 | .text | `HP_MutePin` | 0x10958 |
| 0x01d5d0 | 0x01c9d0 | .text | `Surround_MutePin` | 0x10958 |
| 0x01d600 | 0x01ca00 | .text | `HPLoad_SelPin` | 0x10958 |
| 0x01d620 | 0x01ca20 | .text | `SpdifInPin` | 0x11600 |
| 0x01d690 | 0x01ca90 | .text | `SpdifOut1Pin` / `SpdifOut2Pin` | 0x11600 |
| 0x01d6d0 | 0x01cad0 | .text | `EAPDPin` | 0x11600 |
| 0x01d6e0 | 0x01cae0 | .text | `DMicEnable`/`DMicMClkPin`/`DMicData1Pin`/`DMicData2Pin`/`DMicDolphin`/`DMicRate48` | 0x11600 |
| 0x01d7f0 | 0x01cbf0 | .text | `AsiMClkPin` / `AsiBClkPin` / `AsiSyncPin` / `AsiSDO0Pin` / `AsiSDO1Pin` | 0x11600 |
| 0x01d8c0 | 0x01ccc0 | .text | `UseSPDIFDAC` / `UseAltDACMapping` / `AltDACMapping` | 0x120d4, 0x12c10 |
| 0x01da00 | 0x01ce00 | .text | `\Device\CTHDB` | 0x2124, 0x184f8, 0x187ac |
| 0x01da20 | 0x01ce20 | .text | `\Registry\Machine\System\CurrentControlSet\Services\CTHDB` | 0x2124, 0x184f8 |
| 0x0eb110 | 0x0e9510 | .data | `\Registry\Machine\System\CurrentControlSet\Control\CtHda\` | 0x1ac20 |
| 0x0e92b8 | 0x0e82b8 | .rdata | `GpdHda.sys : IOCTL_GPDPALLOCATE_DMA_BUFFER` | 0x1aff4 |
| 0x0e8fb8 | 0x0e7fb8 | .rdata | `EnableDolbyDecodeTesting` | (flag read) |
| 0x0e9340..0x0e9438 | 0x0e8340.. | .rdata | `GPDHDA : STATUS_*` (8×) | 0x1b760 |
| 0x0f9968 | 0x0f7d68 | .data | `IntAzAudPrivateInterface` | 0x11e34 |
| 0x0f99a0 | 0x0f7da0 | .data | `\IntAzAudPrivateInterface` | 0x11e34 |
| 0x102f10 | 0x0ffd10 | PAGE | `\GPDHDA` | 0xfe0ac |
| 0x102f20 | 0x0ffd20 | PAGE | `GPDHDA` | 0xfe0ac |
| 0x102f30 | 0x0ffd30 | PAGE | `LoadImage` / `DspImage` / `AutoStart` / `DSPVersion` | 0xfe8dc |

Debug/error strings worth noting (all in .text):
`CTDMA: WARNING: Dma.cpp: Illegal stream state transition detected` (0x1ccd0),
`CTDMA: WARNING: buffer not freed- make sure stream is in ResetState`
(0x1cd20). There is **no** literal "ZxR", "DBpro", "relay", "impedance",
"600" or "jack" string in ctHda.sys; the only feature-name string is the
`EnableDolbyDecodeTesting` flag (`.rdata` 0xe8fb8). The codec type string
("ZxR") is in ctHDb's data table, not ctHda.

### ctHDb.sys

| RVA | file off | section | string | fn |
|---|---|---|---|---|
| 0x0042d0 | 0x0036d0 | .text | `SUBSYS` | 0x1488 |
| 0x0042f0 | 0x0036f0 | .text | `CodecId_2` | 0x1ff0 |
| 0x004310 | 0x003710 | .text | `CodecConfig` | 0x1ff0, 0x24b0 |
| 0x004330 | 0x003730 | .text | `CodecId_1` | 0x1ff0 |
| 0x004350 | 0x003750 | .text | `F_InitCodec` | 0x1ff0 |
| 0x004370 | 0x003770 | .text | `CodecType_%08X` | 0x24b0 |
| 0x004390 | 0x003790 | .text | `InitVerbs_%08X` | 0x24b0 |
| 0x0043b0 | 0x0037b0 | .text | `CodecConfig\%s` | 0x24b0 |
| 0x0043d0 | 0x0037d0 | .text | `Verb_%d` | 0x24b0 |
| 0x006840 | 0x004640 | .data | `Recon3D` + two more entries (`Zx`, `ZxR`) | 0x24b0 |
| 0x008720 | 0x005520 | PAGE | `\Device\CTHDB` | 0x8008 |
| 0x008740 | 0x005540 | PAGE | `\DosDevices\CTHDB` | 0x8008, 0x8260 |
| 0x008770 | 0x005570 | PAGE | `\Registry\...\Control\CtHdb\` | 0x38d8, 0x8008 |
| 0x0087f0 | 0x0055f0 | PAGE | `PatchPCIeConfig` | 0x8130 |
| 0x008820 | 0x005620 | PAGE | `PatchPCIConfig` | 0x8130 |

ctHDb has **no** `\DosDevices` name for the GPDHDA control interface (that is
ctHda), but it does create a user-openable `\DosDevices\CTHDB` symlink.

---

## 4. Device interfaces and IOCTLs exposed to user mode

There are **three** distinct surfaces.

### 4.1 `\Device\CTHDB` / `\DosDevices\CTHDB` (ctHDb.sys) — kernel-internal verb channel

`AddDevice` at `ctHDb!0x8008`:
`IoCreateDevice(FILE_DEVICE_UNKNOWN=0x22, extension 0x208)` with name
`\Device\CTHDB`, `IoCreateSymbolicLink(\DosDevices\CTHDB)`, sets
`DO_BUFFERED_IO` (`or dword [devobj+0x30], 4`), clears
`DO_DEVICE_INITIALIZING` (`btr [devobj+0x30], 7`). Dispatch handlers are
installed in the device extension. The IOCTL handler at `0x83ec` reads
`Parameters.DeviceIoControl.IoControlCode` from `[irpstack+0x18]` and switches:

| IOCTL | in | out | meaning (inferred) |
|---|---|---|---|
| `0x3f3e0004` | 12 | 12 | version/capability handshake; ctHda passes `{5,0,0}` and requires the returned fields to be ≥ its own |
| `0x3f3e0008` | 0 | 4 | capability/flag query |
| `0x3f3e000c` | 4 (`0xffffffff`) | 4 | release/unregister |
| `0x3f3e0044` | 0 | 8 | returns a **function pointer** (interface factory) and bumps a refcount |

The returned pointer is a `GetInterface(GUID*, void**)`-style entry: the
handler at `0x8480` compares the 16-byte GUID argument against
`{0c82aba3-a410-4500-a4e1-e96c4f5a937f}` (ctHDb .data RVA `0x5150`) and invokes
the registered callback. ctHda's connector is `ctHda!0x184f8`: it opens
`\Device\CTHDB` twice, sends `0x3f3e0004`→`0x3f3e0008`→`0x3f3e0044`, and on
teardown `0x187ac` sends `0x3f3e000c` with `0xffffffff`.

Because the device is `FILE_DEVICE_UNKNOWN` with a DOS symlink and buffered I/O,
a sufficiently privileged user-mode caller could also open `\\.\CTHDB` and send
these codes. The driver checks no explicit access mask in the disassembly; the
security descriptor defaults to the one created by `IoCreateDevice`.

### 4.2 `\GPDHDA` interface (ctHda.sys) — the control-panel/hidden-feature surface

`ctHda!AddDevice` at `0xfe0ac`:
`PcAddAdapterDevice(... device extension 0x310)`, then
`IoRegisterDeviceInterface(pdo, GUID {c37acb87-d563-4aa0-b761-996e7864af79},
"GPDHDA", &symlink)` + `IoSetDeviceInterfaceState(TRUE)`. (A `\GPDHDA`
UNICODE_STRING global is initialised alongside it.)
This is the interface the user-mode control panel opens. A second interface
`{a17579f0-4fec-4936-9364-249460863be5}` with reference
`\IntAzAudPrivateInterface` is registered by `0x11e78` (a KS private interface).

The GPDHDA IRP dispatch is `0xfe3a8` (and siblings `0xfe658`, `0xfe6e4`,
`0xff458`); unhandled IRPs go to `PcDispatchIrp`. It routes IOCTLs to
`0x22d4`:

```
IOCTL 0x4000a600  -> 0xf9e8   (sub-command dispatcher, see below)
IOCTL 0x77774000  -> 0x31f0   (settings blob / registry)
(ioctl & 0xffff0000)==0x40000000 -> 0x1aff4 (DMA/GPD protocol, 0x4000a5xx)
default            -> DSP image / "DspLoaded"/"DspImage" handling
```

**`0x4000a600` sub-commands** (selector = first dword of input; output buffer
starts with status, then payload):

| sub | action |
|---|---|
| 0 | invalid (`STATUS_INVALID_PARAMETER`) |
| 1/2 | refcount `[ctx+0xd0]` ++/-- |
| 3 | read status/state via codec vtable `+0x40,+0x28,+0x48,+0x38,+0x20,+0x148,+0x158` |
| 4 | set 32-bit value via vtable `+0x2a0` |
| **5** | **raw HDA verb**: `cad=in[8]`, `verb=in[0xc]`, `payload=in[0x10]`, response written at `buf+8` (shared buffered system buffer) (call vtable `+0x60`) |
| 6/10 | DSP image operation (`0xb19c`) then vtable `+0x2b8` |
| 7/8 | vtable `+0x2c8` / `+0x2d0` |
| 9 | vtable `+0x10` (pointer set?) |
| 11 | read up to 64 wide chars via vtable `+0x10` |
| 12 | vtable `+0x2e0` (args in `in[0x14]`, `in+0xa0`) |
| 13/14/15/16/17/18 | vtable `+0x338/+0x340/+0x330/+0x250/+0x258/+0x190` |

So **sub-command 5 is an arbitrary HDA-verb injection path from user mode**,
and sub-command 6/10 loads a DSP image. This is the most security- and
parity-relevant fact in the driver: the control panel can issue any CA0132
verb and trigger DSP (re)load through `\GPDHDA`.

**`0x4000a540 … 0x4000a560` (step 4)** — DMA/GPD protocol (`0x1aff4`). It
implements allocate/lock/map/unmap/free of a DMA buffer and logs
`GpdHda.sys : IOCTL_GPDPALLOCATE_DMA_BUFFER`, `UserVirtualAddress`,
`SystemVirtualAddress`, `BufferSize`; it uses
`MmMapLockedPagesSpecifyCache` and calls methods `+0x40/+0x48/+0x50/+0x58` of
the GPD object. This is how the Windows DSP gets a physically contiguous
buffer (the Linux driver uses the HDA stream DMA instead).

**`0x77774000`** — variably-sized settings blob. The dispatch checks
`input[0]` is in `0x20..0x2f` and calls `0x31f0`, which does registry
get/set of `DriverSettings` values including `DspImage`, `LoadImage`,
`THXMasterControl`, `HeadphoneMuteSpeaker`. **User-mode evidence:**
`CtHdaC64.DLL` (same folder) contains the immediate `0x77774000` and a
`DeviceIoControl` call at DLL RVA `0x2944a`; the helper at `0x293a8` computes
the output size as `((in[3] >> 3) * 4) + 4`, i.e. a 4-byte length/status prefix
followed by a variable payload.

No other user-mode communication was found: there is no WMI, no
`\Device\` control for the DSP other than GPDHDA, and no exported function.

### 4.3 `IntAzAudPrivateInterface` (ctHda.sys)

Registered by `0x11e78` with class GUID
`{a17579f0-4fec-4936-9364-249460863be5}` and reference string
`\IntAzAudPrivateInterface`. This is a KS private interface (the audio filter's
custom property set), used by `CtHdaC64.DLL` for topology/endpoint settings.
Adjacent `.data` holds candidate property-set GUIDs
`{a000b9a3-22c9-9631-3e77-e865568fd011}` and
`{a000b9a3-22c9-9631-0000-000000000000}` (RVA `0xe8410`/`0xe8420`); the exact
mapping to KS properties is **not** resolved here (no user-mode symbols).

### 4.4 Kernel-private interface GUIDs (ctHda ↔ ctHDb)

ctHda `0x1214` performs the full attach:

1. `0x184f8` opens `\Device\CTHDB`, version handshake, then `0x3f3e0044`
   returns a factory pointer.
2. Calls the factory with:
   * `rcx` = GUID `{0c82aba3-a410-4500-a4e1-e96c4f5a937f}` (ctHda RVA `0xe83f0`)
   * `rdx` = pointer to a table of callback descriptors at RVA `0x1e0c0`
   * `r8`  = `&out`
3. On the root object it calls `QueryInterface` (vtable[0]) for:
   * `{e18c8c99-3c9d-496f-b619-7e9f0523c4b9}` → `ctx+0x2e8`
   * `{a42a1869-c28f-41b1-a291-74aa02b9c01f}` → `ctx+0x2f0` (GPIO controller)
4. It then calls `vtable[0x18]` on `+0x2e8` and `vtable[0x98]` on `+0x2f0`
   with the adapter context.

Additional GUIDs in the same table (`0xe83c0`, `0xe83d0`) are
`{c60d74eb-d7b8-45b0-8fd1-ded2f8877da4}` and
`{a42a1869-c28f-41b1-a291-74aa02b9c01f}`; their exact roles are inferred
(GPIO/auxiliary register access).

**Important architectural consequence:** ctHda performs **no MMIO** itself
(no `0x320` GPIO writes, no BAR mapping imports). All register access, GPIO and
HDA command/response transfers go through ctHDb's private interface, whose
immediate-command routine `ctHDb!0x1ed4` writes `[ctrl+0x60]`, polls
`[ctrl+0x68]` bit0/bit1 and reads `[ctrl+0x64]` — i.e. the Intel HDA
*Immediate Command Output/Input/Status* registers, bypassing CORB/RIRB.

---

## 5. Annotated behaviour sequences

### 5.1 ctHDb codec bring-up (`F_InitCodec` = `0x1ff0`, table applier = `0x24b0`)

`0x1ff0`:
1. Checks the codec device id at `[ctx+0xec] == 0x00101102`
   (`VEN_1102&DEV_0011`). Reads `STATESTS` (`[ctrl+0xe] & 0x7fff`) to see which
   codec addresses are present.
2. If codec 1 is present, sends `0x101f2000` and reads the response
   (`[rsp+0x48]`) — the subsystem ID (e.g. `0x11020033` for ZxR). It then
   writes the four bytes of that ID back through verbs `0x720/0x721/0x722/0x723`.
3. Repeats the same for codec 2 (`0x201f2000`), i.e. the second CA0132/DBpro
   device on the ZxR.
4. Waits **10 ms** (`KeDelayExecutionThread`, `-100000` = 100 000 × 100 ns)
   after the reset handshake.
5. Calls `0x24b0` with the subsystem ID → selects the per-board table.
6. If the ID is `0x1102xxxx`, also applies a fixed **248-entry** table at
   RVA `0x6460` (file 0x4260) and waits **200 ms** (`-0x1e8480`) first.

`0x24b0`:
1. Reads `CodecConfig\CodecType_%08X` (e.g. `ZxR`) from
   `HKLM\SYSTEM\CurrentControlSet\Control\cthdb`.
2. Scans a 3-entry descriptor array at RVA `0x6840` (`Recon3D`, `Zx`, `ZxR`;
   each 0xb0 bytes: name[0x98], verb-array pointer @+0xa0, count @+0xa8).
3. Sends the matching table's dwords via `0x1ed4`, **4-byte HDA commands**
   (`cad<<28 | nid<<20 | verb<<8 | payload`).
4. Then reads optional `CodecConfig\InitVerbs_%08X` (binary blob) and replays
   each dword; logs each as `Verb_%d`.

**ZxR type table — RVA `0x6410`, file `0x4210`, 20 dwords** (cad=1):

```
11570d09  cad1 nid15 verb70d pay09     1027a1e4  cad1 nid02 verb7a1 paye4
11570c23  cad1 nid15 verb70c pay23     1027a205  cad1 nid02 verb7a2 pay05
11570a01  cad1 nid15 verb70a pay01     1027a30a  cad1 nid02 verb7a3 pay0a
1067a1e0  cad1 nid06 verb7a1 paye0     1077a1e4  cad1 nid07 verb7a1 paye4
1067a205  cad1 nid06 verb7a2 pay05     1077a201  cad1 nid07 verb7a2 pay01
1067a30a  cad1 nid06 verb7a3 pay0a     1077a30a  cad1 nid07 verb7a3 pay0a
10621831  cad1 nid06 verb218 pay31     10673e80  cad1 nid06 verb73e pay80
11570d44  cad1 nid15 verb70d pay44     11570c06  cad1 nid15 verb70c pay06
10679300  cad1 nid06 verb793 pay00     11552390  cad1 nid15 verb523 pay90
10670d01  cad1 nid06 verb70d pay01     11570a00  cad1 nid15 verb70a pay00
```

The `Zx` table (`0x6370`) is a superset (37 entries) with extra PLL writes
`0x70d 0x40/0x41/0x45` + `0x70c 0x02`, `0x503 0x90`, `0x523 0x93`, `0x522 0x90`.
The `Recon3D` table (`0x6310`, 21 entries) is the same skeleton with different
converter nids (2/3/5/7/9) and no ZxR/Zx extras.

**Common table — RVA `0x6460`, file `0x4260`, 248 dwords** (cad=2, i.e. the
second codec address = DBpro on ZxR):

* entries 0–26: `0x70d/0x70e/0x707` 8051 address/data writes and coef writes
  `0x53c/0x575/0x53d/0x5b7/0x53a/0x546/0x53b/0x5e8`, exactly the first 27
  entries of the Linux `zxr_init_verbs` table (see §6).
* then `0x70f 0x02` (VENDOR_CHIPIO_FLAG_SET, flag 2 = IDLE_ENABLE), PLL
  `0x70d 0x49 / 0x70c 0x88`, `0x70d 0x20 / 0x70e 0x19 / 0x707 0x00`,
  `0x71a 0x05 / 0x71b 0x29 / 0x71a 0x04 / 0x71b 0x29`.
* `0x7a1/0x7a2/0x7a3` triples on nids 5, 7, 8, 9.
* a second, long 8051 block (entries 52–197): 19 address writes, 11 high-byte
  writes, ~149 data writes (verbs `0x707`).
* `0x717/0x718` parameter-ex writes (`0x717 0x18 / 0x718 0x12`,
  `0x717 0x19 / 0x718 0xc4`, `0x717 0x17 / 0x718 0x10`).
* `0x725 0x83`, then a second PLL block (`0x70d 0x40/0x43/0x51/0x44/0x45/0x52`
  with `0x70c 0x0c/0x0b/0xb8/0x08/0x00/0x0d`).
* entries 229–247: pin-config default writes `0x71c..0x71f` on nids
  `0x0b,0x0c,0x0e,0x0f,0x10,0x11,0x12,0x13,0x18` (e.g. nid 0x0b `0x71f 0x41`,
  nid 0x0c `0x71c 0xf0 / 0x71d 0x21 / 0x71e 0x45 / 0x71f 0x01` =
  `0x014521f0`, nid 0x11 `0x71c 0xf0 / 0x71d 0x71 / 0x71e 0x94 / 0x71f 0x01`
  = `0x019471f0`).

Caveat: whether these `cad=2` writes reach the DBpro or the main codec depends
on the board's codec enumeration. On the ZxR Linux driver, `ZXR_MAIN_CAD=1`
and `ZXR_DBPRO_CAD=2` (`creative_zxr_core.c:13`, `creative_ae9.h:79`), which is
consistent with the ZxR type table using cad=1 and the common table cad=2 — but
the "common" table being DBpro-only is an inference, not proven.

### 5.2 ctHda miniport init (`0x15e8`)

Order observed (short excerpt):

```
IoGetDeviceProperty(DevicePropertyHardwareID) -> _wcsupr
ExAllocatePoolWithTag(0x2260) -> 0x98c0  (codec object construction)
vtable +0x280  (attach/initialize codec object)
ExAllocatePoolWithTag(0x388)  -> 0x1438c (DSP object construction)
0x1764         (property-store / registry helper)
0x145c         (read DriverSettings: SpeakerConfigAttrib, SupportedMultiplex*, ...)
0x2e48         (start timer / polling)
loop 0x20: vtable +0x2a0 then 0xf12c (release temp objects)
```

The **actual hardware programming** is done later through miniport vtables, not
in this routine: pin config (`0x10430`), GPIO (`0x10958`/`0x11020`/`0x6f1c`),
power/PMR1 (`0x9e88`), DSP load (`0x25fc`), headphone logic (`0xc7a8`). Those
functions have no direct `call` xref because their addresses are stored in
vtables at RVA `0xe8560`–`0xe85d0` and `0xe88b0`–`0xe8920` (e.g. `0x80dc`,
`0x81a0`, `0x81c8`, `0x8234` are all vtable slots).

### 5.3 Pin-config default writer (`0x80dc`, verbs `0x71c..0x71f`)

Short excerpt (annotated, `verb(this, cad, verb, payload, resp)` through vtable
`+0x60`):

```asm
80f6  movzx r9d, r8b          ; payload byte 0
80fa  mov   r8d, 0x71c        ; SET_CONFIG_DEFAULT byte 0
8109  call  [rax+0x60]
810f  movzx r9d, [rsp+0x51]   ; payload byte 1
8115  mov   r8d, 0x71d
8125  call  [r11+0x60]
...   0x71e, 0x71f
```

The 32-bit value is written little-endian: `0x01047110` → `0x71c=0x10`,
`0x71d=0x71`, `0x71e=0x04`, `0x71f=0x01`. The caller `0x10430` reads the
`PinConfig\Config_%02X` / `PinConfig\ConfigEx_%02X` / `OriginalPinConfig`
registry values (per INF `[PinConfig.AddReg]`) and invokes this vtable slot for
each node. The INF is authoritative for the values:

```
PinConfig\11020033:
  Config_0B = 0x01047110   Port G  LineOut Front L/R
  Config_0C = 0x414510f0   SpdifOut1 disabled
  Config_0D = 0x014510f0   DigitalOut
  Config_0E = 0x41c520f0   SpdifIn disabled
  Config_0F = 0x0122711f   Port A  BackPanel HP
  Config_10 = 0x01017111   Port D  Center/LFE or FP HP
  Config_11 = 0x01017114   Port B  LineMicIn2 / Rear L/R
  Config_12 = 0x01a271f0   Port C  LineIn1
  Config_13 = 0x908700f0   WUHIn
  ConfigEx_0B..13 = 02 04 06 05 02 04 83 51 00
```

These are exactly the HDA `SET_CONFIG_DEFAULT` (0x71C) payloads. **The Linux
ZxR driver never writes 0x71C** (grep across `creative_zxr_*.c` returns
nothing), so it relies on the codec/BIOS defaults.

### 5.4 ZxR GPIO descriptor decode (`0x10958`) and apply (`0x11020` / `0x6f1c`)

`0x10958` reads the `CodecConfig\11020033\*Pin` values via `0x1ef4` and
decodes each 32-bit descriptor as:

```
bits  0..7   = GPIO pin number
bits 16..23  = GPIO "bank"/register selector
bit 24       = flag A (stored at struct+0x14)
bit 25       = flag B (stored at struct+0x18)
0xffffffff   = disabled
```

INF values for the ZxR:

| name | value | pin | bank | flags |
|---|---|---|---|---|
| ExternalDACReset_Pin | `0x00010000` | 0 | 1 | – |
| HPLoad_SelPin | `0x00010001` | 1 | 1 | – |
| Front_MutePin | `0x02010002` | 2 | 1 | B |
| Surround_MutePin | `0x02010003` | 3 | 1 | B |
| ExternalDAC_192KSR_SelPin | `0x00010004` | 4 | 1 | – |
| HP_MutePin | `0x02010005` | 5 | 1 | B |
| AsiBClkPin | `0x00000000` | 0 | 0 | – |
| AsiSyncPin | `0x00000001` | 1 | 0 | – |
| AsiSDO0Pin | `0x00000002` | 2 | 0 | – |
| AsiMClkPin | `0x00000003` | 3 | 0 | – |
| AsiSDO1Pin | `0x00000005` | 5 | 0 | – |
| FPHPCenterLFE_SelPin / RearLineMicFPMic_SelPin / FPMicFPAux_SelPin | `0xffffffff` | disabled | | |

Apply:
* `0x11020(ctx, idx=2, val=0)`: for a pin descriptor, if `bank==0` it does
  read-modify-write of the GPIO data byte through **verbs `0xf90` (get) /
  `0x790` (set)** on cad 1; if `bank!=0` it calls `0x6f1c`, which drives the
  GPIO-controller sub-interface (`ctx+0x2f0`) methods `+0x18/+0x20/+0x28/+0x30/+0x88/+0x90`.
* `0x11020(ctx, idx=1, val=0)` repeats for the second pin group.
* `0x7004` **saves** the current 8 pins (methods `+0x18/+0x28/+0x78`) into
  `DefaultGpioAssignment`, `DefaultGpioInOut`, `DefaultGpioData`.
* `0x71c4` **restores** those three masks (methods `+0x20/+0x30/+0x90/+0x88`),
  only for pins where Assignment & InOut are set.

This is a persistent GPIO snapshot/restore mechanism that the Linux driver does
not have; Linux writes GPIO commands directly.

### 5.5 Port A/D 10 kΩ and PMR1 (`0x9e88`)

Short excerpt (flag ids are literal immediates = 20 = `0x14`, 21 = `0x15`):

```asm
a1af  mov rcx, [rdi+8]          ; chipio object
a1b6  cmp [rsp+0x78], 0         ; PortA10KOhmLoad
a1be  mov edx, 0x14             ; CONTROL_FLAG_PORT_A_10KOHM_LOAD
a1c7  call [rax+0x170]          ; VENDOR_CHIPIO_FLAG_SET
...
a1d7  mov edx, 0x15             ; CONTROL_FLAG_PORT_D_10KOHM_LOAD
a1e8  call [rax+0x170]
...
a21a  lea edx, [rsi+0x28]       ; chipio offset base 0x18b028 -> 0x18b030
a220  call [rax+0x1f8]          ; read chipio
a22f  test al, 0x10             ; bit 4 (PDSNS)
a24c  ...
a26e  test bl, 0x10 / and ebx,0xef  ; clear/set bit 4
a283  and ebx, 0xf7 / or ebx, 8     ; clear/set bit 3 (SNSP)
a29b  mov edx, 0x18b030
a2a0  call [rax+0x208]          ; write chipio 0x18b030
```

So Windows sets the 10 kΩ flags conditionally and does a read-modify-write of
PMR1 register `0x18b030` bits 3/4 driven by `PMR1_PDSNS`/`PMR1_SNSP`
(ZxR INF: `PMR1_PDSNS=1`, `PMR1_SNSP` unset). It then calls
`[rax+0x230]` with `(edx=4, r8=0x3ff)` (a converter/stream format reset).

### 5.6 DSP image load (`0x25fc`)

Short shape:

```
0x1d88                       (cancel/stop existing streams)
vtable +0x28                 (quiesce)
vtable +0x310                (get DSP image / version)
registry "DspImage"/"LoadImage", swprintf
0xfe8dc                     (DMA/stream setup; sets 0x70d/0x70c and nids 9,8,6,7,11)
0x424c                       (parse/locate image)
vtable +0x198
KeDelayExecutionThread(-10000000)  ; -1 s  (100ns units)
loop 0x20: vtable +0x2a0 -> 0xf2c4 (destroy temp object)
KeDelayExecutionThread(-10000000)  ; -1 s
PcRequestNewPowerState(devobj, 4)  ; DEVICE_POWER_STATE 4 = D3
KeClearEvent
KeDelayExecutionThread(-10000000)  ; -1 s
loop 0x20: vtable +0x2a0 -> 0xf12c
KeDelayExecutionThread(-10000000)  ; -1 s
PcRequestNewPowerState(devobj, 4)
registry "DspLoaded" set, "DSPLoadFail" on error
```

Both `PcRequestNewPowerState` calls use `4` (D3) in the paths shown; the
adapter's power policy callback then brings the codec back. The exact D0
request is likely inside the portcls power management, not this routine. The
1-second sleeps are significant and match the "slow resume/load" behaviour.

---

## 6. Cross-check against the Linux driver (`creative_zxr_*`, `ca0132_regs.h`)

### 6.1 Init verbs — exact match then divergence

Linux `zxr_init_verbs()` (`creative_zxr_seq.c:100-128`) is the mainline
QUIRK_ZXR table. Its first **27 entries match ctHDb's common table entries
0–26 byte-for-byte** (`0x70d 0xf0`, `0x70e 0xfe`, `0x707 0x75` … `0x53b 0xce`,
`0x5e8 0xc9`). After that:

* Windows inserts `0x70f 0x02` (IDLE_ENABLE), PLL `0x70d 0x49 / 0x70c 0x88`,
  `0x70d 0x20 / 0x70e 0x19 / 0x707 0x00`, then `0x71a/0x71b` writes.
* Linux instead continues with `0x539 0xce`, `0x546 0xc9`, `0x70d 0xb7`,
  `0x70e 0x09`, `0x707 0x10`, … `0x6ff 0xc4`.
* Windows' common table then runs a *second*, much longer 8051 patch and PLL
  block (see §5.1) that has no counterpart in `zxr_init_verbs`.

The Linux table is applied to `ZXR_MAIN_CAD=1`; the Windows ZxR type table is
also cad=1, so those are comparable. The 248-entry common table is cad=2, so
its extra steps may be DBpro-only — **confidence medium**.

### 6.2 Pin config defaults (0x71C–0x71F) — **missing in Linux**

Windows: INF `[PinConfig.AddReg]` + `ctHda!0x10430` → `0x80dc` writes
`0x71c..0x71f` per node. Linux: no `0x71c` write anywhere in
`creative_zxr_*.c`. The Linux driver only manipulates pin *widget control*
(`AC_VERB_SET_PIN_WIDGET_CONTROL`, EAPD) and relies on the codec defaults for
*configuration default* (jack location/association/sequence). Given Creative
explicitly overrides those defaults in the INF (and disables S/PDIF pins with
the `0x4…` "no connection" encoding), this is the highest-value parity item.

### 6.3 GPIO pin numbers — **match**

Linux `zxr_gpio_command()` (`creative_zxr_core.c:339-350`) writes a 16-bit
command to BAR2 `0x320` (`ZXR_GPIO_CTL`, `creative_zxr_core.c:40`) and checks
the echo. Command = `pin | (level<<8)`, mask `GENMASK(3,0)|BIT(8)`
(`creative_zxr_core.c:41-42`). Linux uses:

```
0x002 (pin2 low), 0x102 (pin2 high), 0x103 (pin3 high),
0x105 (pin5 high), 0x005 (pin5 low), 0x004 (pin4 high),
0x101 (pin1 high = HP gain), 0x001/0x000 unused
```

These pin numbers map exactly to the INF ZxR GPIO descriptors:
Front_MutePin=2, Surround_MutePin=3, ExternalDAC_192KSR_SelPin=4,
HP_MutePin=5, HPLoad_SelPin=1 (`zxr_set_headphone_gain`). So Linux's pin
numbering is consistent with Windows. The **mechanism** differs (direct 0x320
write vs GPDHDA GPIO-controller methods), but the observable effect should be
the same.

What is **not** mirrored:
* `ExternalDACReset_Pin = pin 0` is configured by Windows (`0x00010000`) but
  Linux never issues a pin-0 command (`0x000`/`0x100` absent).
* `ExternalDAC_192KSR_SelPin = pin 4` is driven once (`0x004`, `seq.c:1511`)
  but Windows keeps it as part of the GPIO descriptor set.
* Windows saves/restores all 8 GPIOs via
  `DefaultGpioAssignment/InOut/Data` (`0x7004`/`0x71c4`); Linux has no
  persistence and re-derives output state on resume.

### 6.4 Port A/D 10 kΩ — **Linux sets one flag Windows does not**

Linux `zxr_prepare_codec()` (`creative_zxr_seq.c:447-448`) always sets:

```c
CONTROL_FLAG_SPDIF2OUT, CONTROL_FLAG_PORT_D_10KOHM_LOAD,
0x80 | CONTROL_FLAG_PORT_A_10KOHM_LOAD,
```

i.e. both flag 20 and 21. Windows `0x9e88` sets flag 20 only if
`CodecConfig\PortA10KOhmLoad` and flag 21 only if
`CodecConfig\PortD10KOhmLoad`. The shipped INF sets only
`PortA10KOhmLoad=1` (globally, `ctHda.inf:762`) and never sets
`PortD10KOhmLoad`; the ZxR section does not override it. So the Windows ZxR
runs with **A 10 kΩ enabled, D 10 kΩ disabled**, while Linux enables both.
(Impact: output load/impedance on Port D; low severity but concrete.)

### 6.5 PMR1 `0x18b030` bits 3/4 — **missing in Linux ZxR**

Windows `0x9e88` does a read-modify-write of chip register `0x18b030` bits
3/4 from `PMR1_PDSNS`/`PMR1_SNSP` (ZxR INF: `PMR1_PDSNS=1`). Linux
`creative_zxr_*.c` never writes `0x18b030` (only `0x18b098/0x18b09c/0x18b0a4`).
The AE-7/AE-9 cold-boot code in this repo does program `0x18b030`
(`creative_ae9_seq.c:1333-1335`), which corroborates the register's meaning.
This is a plausible cause of power/analog differences on ZxR.

### 6.6 Port A/D 160 Ω gain — **match**

Linux sets `CONTROL_PARAM_PORTA_160OHM_GAIN` and `PORTD...` to 6
(`creative_zxr_seq.c:496-497`), matching the ca0132 parameter IDs in
`ca0132_regs.h` (8/10). The Windows `0x9e88` tail calls `[rax+0x230]`
with `(4, 0x3ff)`; the exact parameter encoding was not fully resolved, but
the Linux values are consistent with the mainline table.

### 6.7 Headphone / relay / speaker selection — **mostly match**

Linux `zxr_setup_headphones` (`seq.c:1095-1117`) and `zxr_select_acm_hp`
(`seq.c:1150-1163`) write `0x002, 0x103, 0x105` then DAC2PORT `0x0d,0x21`
(headphones); `zxr_select_rca` (`seq.c:1119-1132`) writes `0x102, 0x103, 0x005`
then DAC2PORT `0x0d,0x24` (speakers). Windows has the equivalent relay/pin
logic driven by `HeadphoneMuteSpeaker` and `HeadphoneAlwaysDual`
(`ctHda!0xc7a8`, `0x31f0`), with the same ZxR GPIO descriptors. The global
INF sets `HeadphoneAlwaysDual=1`; the Linux driver's behaviour for that flag
was not verified here. **Action for gap matrix:** confirm Linux honours
"headphone always dual" (front + ACM HP simultaneously) as Windows does.

### 6.8 DSP load — **different mechanism, same intent**

Windows `0x25fc` power-cycles to D3 with 1 s sleeps and loads
`DspImage`/`LoadImage` from registry. Linux loads a firmware file and uses the
DSP/DMA objects (`creative_zxr_dsp.c`, `creative_zxr_seq.c:1264+`). The verb
preamble (`0x70d/0x70c` and nid 9/8/6/7/11 setup in `0xfe8dc`) is present on
both sides but the timing/order was not proven identical.

### 6.9 Codec type / table selection

Windows selects the table from `CodecConfig\CodecType_%08X` written by the INF
(`Recon3D`, `Zx`, `ZxR`) and from `CodecId_1`/`CodecId_2`. Linux selects by
PCI subsystem ID in `creative_zxr_core.c` (`0x11020033` for ZxR,
`0x1102003f` for DBpro). Functionally equivalent.

### 6.10 What ctHDb's PCI patch does (and does not do by default)

`ctHDb!0x8130` reads `HKLM\...\Control\cthdb\PatchPCIeConfig` and
`PatchPCIConfig` (4-byte values) and, only if non-zero, sends an FSD request to
the lower bus driver (`0x84d8`, `IoBuildSynchronousFsdRequest`) to patch PCI
config space. The shipped INF sets neither value, so on a stock install the
patch is inert. Linux therefore does not need to mirror it for a stock ZxR.

---

## 7. Ranked gap list (for `08-gap-matrix.md`)

| # | Gap | Evidence (Windows) | Linux status / file | Confidence |
|---|---|---|---|---|
| 1 | **ZxR pin-config defaults (verbs 0x71C–0x71F) are not applied.** | INF `[PinConfig.AddReg]` `Config_0B..13`; `ctHda!0x10430` → `0x80dc` writes 4 bytes 0x71c–0x71f | No `0x71c` write in `creative_zxr_*.c`; only pin-widget-control in `creative_zxr_seq.c:71-97` | High |
| 2 | **PMR1 register `0x18b030` bits 3/4 (PDSNS/SNSP) not programmed on ZxR.** | `ctHda!0x9e88` read-modify-write, INF `PMR1_PDSNS=1` | Never writes `0x18b030` (`creative_zxr_*.c`); AE-9 does (`creative_ae9_seq.c:1333`) | Medium-High |
| 3 | **Port D 10 kΩ flag differs.** Linux forces flag 21 on; Windows leaves it off for ZxR. | `0x9e88` conditional flag 0x15; INF sets only `PortA10KOhmLoad` | `creative_zxr_seq.c:447-448` sets both 20 and 21 | Medium |
| 4 | **External-DAC reset (GPIO pin 0) and 192KSR (pin 4) sequencing.** | INF `ExternalDACReset_Pin=0x00010000`, `ExternalDAC_192KSR_SelPin=0x00010004`; `ctHda!0x10958` stores them | Linux drives pin 4 once (`seq.c:1511`), never pin 0 | Medium |
| 5 | **ctHDb extra init steps absent from `zxr_init_verbs`.** | `0x70f 0x02`, PLL `0x49/0x88`, `0x71a/0x71b`, `0x7a1/2/3`, `0x717/0x718`, `0x725 0x83`, 248-entry common table (`ctHDb!0x6410/0x6460`) | `creative_zxr_seq.c:100-128` stops at the 27-entry common prefix | Medium (may be DBpro/cad-2 only) |
| 6 | **Default GPIO snapshot/restore (`DefaultGpioAssignment/InOut/Data`) not mirrored.** | `ctHda!0x7004` save, `0x71c4` restore | No persistence in `creative_zxr_*.c`; resume path re-derives | Low-Medium |
| 7 | **ASI/DMIC pin assignment from CodecConfig not modelled.** | `ctHda!0x11600` reads `Asi*Pin`, `DMic*` | Linux uses fixed ASI params/routing, no pin-assignment verbs | Low-Medium |
| 8 | **User-mode raw-verb / DSP-load channel has no Linux equivalent.** Informational: Windows `\GPDHDA` IOCTL `0x4000a600` sub 5 = arbitrary HDA verb, sub 6/10 = DSP load. | `ctHda!0xf9e8`, interface GUID `{c37acb87-…}`; `CtHdaC64.DLL` sends `0x77774000` | By design Linux does not expose this; matters for documenting what the control panel can change | Info |

---

## 8. What remains unknown / next steps

1. **No symbols.** Function names are inferred from call sites, strings and
   vtable slots. The private-interface method semantics (`+0x170/+0x1f8/+0x208/
   +0x230`, `+0x18/+0x20/+0x88/+0x90`) are inferred from context and from the
   ca0132 mainline equivalents, not proven.
2. **Codec address mapping.** Windows' common table is cad=2 and the ZxR
   type table cad=1; Linux uses `MAIN_CAD=1`, `DBPRO_CAD=2`. Whether the
   common table is DBpro-only (and therefore irrelevant to main-codec parity)
   needs a hardware capture or the DBpro firmware analysis (agent 4).
3. **The full 248-entry common table** was decoded to dwords (available in the
   helper output) but only summarised here. Agent 4 should compare the 149
   `0x707` data writes against the ca0132 firmware file.
4. **Pin-config timing.** It is not proven whether Windows re-applies the
   pin defaults on every D0/resume or only at init. `0x10430` is a vtable
   miniport callback; call frequency was not traced.
5. **`IntAzAudPrivateInterface` property set contents.** The class GUID and
   two candidate property-set GUIDs are known, but the KS property IDs/payloads
   are in `CtHdaC64.DLL` and belong to the user-mode analysis (agent 5).
6. **`0x3f3e0044` returned function signature.** The GUID-compare stub at
   `ctHDb!0x8480` shows a `GetInterface(GUID, out)` shape, but the exact
   calling convention/refcount contract is only partially recovered.
7. **`PatchPCIeConfig`/`PatchPCIConfig` payloads** are not in the shipped INF.
   If the service (`CtHSvc64.EXE`) or control panel writes them at runtime,
   the actual PCIe configuration patch is not captured here.
8. **No WMI / no interrupt ownership** was confirmed by imports; any interrupt
   behaviour is portcls/HDA-bus-owned, so Linux parity there is not a driver
   concern.

### Reproduction

```sh
cd /home/darknik/work/zxr-v2-win/extract/agent3
python3 pe_report.py "<...>/ctHda.sys"          # sections/imports/version
python3 strings_map.py "<...>/ctHda.sys" . 5    # ASCII/UTF-16 + offsets
python3 xref.py "<...>/ctHda.sys" xr_cthda      # RVA->string xrefs, .pdata
python3 callgraph.py "<...>/ctHda.sys" callers 0x80dc
python3 annotate.py "<...>/ctHda.sys" fn 0x80dc 0x8173
python3 constscan.py "<...>/ctHda.sys" 0x707 0x71c 0x320
```

Raw dumps kept: `pe_cthda.txt`, `pe_cthdb.txt`, `str_cthda_all.txt`,
`str_cthdb_all.txt`, `xr_cthda/`, `xr_cthdb/`, `fn_dspload.txt`,
`fn_gpio_zxr.txt`, `fn_hp.txt`, `fn_recovery.txt`, `fn_hdb_init.txt`,
`fn_hdb_verbs.txt`.
