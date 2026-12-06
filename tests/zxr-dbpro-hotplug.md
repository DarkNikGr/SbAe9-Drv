# ZxR DBpro presence, hotplug and `-ENODEV`

Preparation note for the ZxR DBpro capture path. Tree: `/home/darknik/work/zxr-final`
at commit `71e1ef3`. No audio stream was opened, no `sudo` was run and the
driver was not reloaded while producing this note.

> **Revision note.** This note was written against `71e1ef3`; current
> `main` gates PCM 3/6 on `STATESTS` bit 2 at probe (`7bcd1fd`). Where the
> text below says "registered unconditionally", read: absent at probe means
> no PCM 3/6 at all, while a merely asleep DBpro still gets them and is
> woken at prepare. The wake/identify and `-ENODEV` paths are unchanged.
> The `creative_zxr_*.c` paths cited below are from the pre-refactor tree;
> those files now live under `cards/z/zxr/zxr_*.c`.

Companion script: `/home/darknik/work/zxr-dbpro-test.sh` (bash, no `sudo`;
see [§7](#7-the-test-script)).

---

## 1. Quick summary

* The ZxR card is HDA codec 1 (CAD 1), the DBpro daughterboard is HDA codec 2
  (CAD 2). The main codec subsystem is `0x11020033`; the DBpro subsystem is
  `0x1102003f` (`creative_zxr_core.c:14-16`).
* PCM 3 (`Sound Blaster ZxR DBpro Optical In`, ADC `0x09`, pin `0x0e`) and PCM 6 (`Sound Blaster ZxR DBpro Rear RCA In`,
  ADC `0x08`, pin `0x11`) are registered only when `STATESTS` bit 2 was set
  at probe (`creative_zxr_pcm.c:855+`). A DBpro that is present but asleep
  still sets the bit, so its PCMs exist and prepare wakes it.
* If the DBpro was absent at probe, PCM 3/6 are not registered; connecting
  it later needs a driver reload. If it was present but asleep, opening
  PCM 3/6 succeeds and prepare calls `creative_zxr_dbpro_ready()`, which
  wakes it or returns `-ENODEV` when it is gone (`creative_ae9_pcm.c`,
  `creative_zxr_core.c:127-188`).
* `zxr_dbpro_present()` still adopts `STATESTS` bit 2 into `codec_mask` and
  increments the `hotplug` counter for a DBpro that appears after probe;
  this is what makes a present-at-probe but reset DBpro recover.
* `STATESTS` is sticky. A DBpro that disappears without a bus reset can stay
  marked present; a **verb/wake timeout** is the real "it is gone" signal.

---

## 2. Data the driver keeps

`struct creative_chip` (`creative_ae9.h`):

| Field | Meaning | Where set / cleared |
| --- | --- | --- |
| `codec_mask` | Codecs seen on the HDA link, from `STATESTS & 0x0f` | Set at bring-up (`creative_zxr_core.c:1452`), extended by `zxr_dbpro_present()` (`:119-120`) |
| `codec_ok_mask` | Codecs that answered vendor/SSID detection | Cleared at each bring-up (`creative_zxr_core.c:1492`); main set in `zxr_identify()` (`:200`); DBpro set in `creative_zxr_dbpro_ready()` (`:180-182`) |
| `zxr_dbpro_wakes` | Successful `creative_zxr_dbpro_ready()` calls (probe, resume, each successful capture prepare) | Incremented at `:186` |
| `zxr_dbpro_gone` | Failed DBpro checks: no presence, wake failure, wrong/missing SSID | Incremented at `:147`, `:159`, `:176-177` |
| `zxr_dbpro_hotplug` | `STATESTS` bit 2 adopted while `codec_mask` lacked it | Incremented at `:121` |

The three counters are zero from allocation and are **not** reset by
`zxr_bringup()` on resume. A module reload creates a new `creative_chip`, so
the counters restart at 0 after a reload. PCM IDs are in `creative_ae9.h:79-83`.

---

## 3. Exact code paths

### 3.1 Probe and resume both run `zxr_bringup()`

`zxr_bringup()` (`creative_zxr_core.c:1463-1579`) resets the runtime flags,
including `codec_ok_mask = 0` (`:1492`), then calls `zxr_hda_start()`
(`:1506`). Resume calls the same function from
`creative_ae9_resume_work()` (`creative_ae9_core.c:6278-6287`); this is why a
resume is a full re-identification, not just a wake.

### 3.2 `zxr_hda_start()` and `STATESTS`

`creative_zxr_core.c:1422-1461`:

1. Reads `GCAP`, computes the playback stream base (`0x80 + 0x20 * inputs`).
2. Resets the controller/DSP and waits.
3. Reads `AZX_REG_STATESTS`; `0xffff` means the controller is not answering ->
   `-ENODEV` (`:1449-1451`).
4. `chip->codec_mask = statests & 0x0f` (`:1452`) and writes the value back
   to `STATESTS` (`:1453`) — this clears the controller's sticky status bits.
5. Starts CORB/RIRB and calls `zxr_identify()` (`:1457-1460`).

Consequence: at a cold probe or resume **the initial `codec_mask` already
contains whatever `STATESTS` reported**. If the DBpro was present at that
instant, `zxr_dbpro_present()` returns from the cached mask and does not log
"connected". The "connected" log is for a bit that appears **later**, while
`codec_mask` still lacks it.

### 3.3 `zxr_identify()`

`creative_zxr_core.c:190-218`:

1. `zxr_codec_id(chip, 1, &ssid)`; vendor must be `0x11020011`, subsystem
   must be `ZXR_CODEC_SUBSYS` (`0x11020033`), otherwise
   `dev_err_probe(..., "ZxR: main codec rejected (SSID %#010x)")` and probe
   fails.
2. On success: `codec_ok_mask = BIT(1)`, `zxr_codec_valid = true`, log
   `ZxR: main codec confirmed (SSID 0x11020033)`.
3. `if (!zxr_dbpro_present(chip)) return 0;` — an absent DBpro is not an
   error here and produces **no DBpro log**.
4. `creative_zxr_dbpro_ready(chip)`; on failure only a warning:
   `ZxR: DBpro present but not ready (%d); capture will retry` (`:213-216`).

This is why a probe with a sleeping or unhappy DBpro still succeeds: the
card and PCMs are registered, and the capture prepare retries.

### 3.4 `zxr_dbpro_present()`

`creative_zxr_core.c:101-125`:

```c
if (READ_ONCE(chip->codec_mask) & BIT(ZXR_DBPRO_CAD))
        return true;
if (!chip->corb_buf || pci_dev_is_disconnected(chip->pci) ||
    creative_ae9_dead(chip))
        return false;
statests = creative_hda_readw(chip, AZX_REG_STATESTS);
if (statests == U16_MAX || !(statests & BIT(ZXR_DBPRO_CAD)))
        return false;
WRITE_ONCE(chip->codec_mask, ... | BIT(ZXR_DBPRO_CAD));
WRITE_ONCE(chip->zxr_dbpro_hotplug, ... + 1);
dev_info(..., "ZxR: DBpro connected (STATESTS %#06x)\n", statests);
return true;
```

Key points:

* The cached mask is checked first. Once bit 2 is in `codec_mask`, presence is
  "true" without touching hardware.
* If the cached bit is missing, the live `STATESTS` read is the hotplug
  detection. `0xffff` is a dead controller, not a hotplug.
* The adopted bit is only a **hint**. `creative_zxr_dbpro_ready()` still has
  to wake and identify codec 2.
* `STATESTS` remains set after a codec disappears without a bus reset, so a
  live unplug generally does **not** clear the cached bit. The wake/verb
  timeout is what reports the loss.

`ZXR_DBPRO_CAD` is 2; the codec address mapping is in `creative_zxr_core.c`
and `creative_ae9.h:79-83`.

### 3.5 `creative_zxr_dbpro_ready()`

`creative_zxr_core.c:127-188`, called from `zxr_identify()` and from every
DBpro capture prepare (`ae9_xcap_zxr_setup()`,
`creative_ae9_pcm.c:3219-3234`).

Order of checks:

| Step | Code | Result |
| --- | --- | --- |
| Card usable? | `!corb_buf || pci_dev_is_disconnected() || creative_ae9_dead() || unloading` | `-ENODEV`, **no counter, no log** (`:143-145`) |
| Present? | `zxr_dbpro_present()` | false -> `gone++`, `-ENODEV` (`:146-149`); no log here |
| Wake AFG `nid 0x01` | `creative_zxr_wake_dbpro_node()` with a 2 s deadline | error -> `dev_warn_ratelimited("ZxR: DBpro did not wake (%d); capture needs it")`, `gone++`, returns `-ENODEV` (`:151-161`) |
| Identify if `codec_ok_mask` bit 2 is clear | `zxr_codec_id(chip, 2, &ssid)`, 5 tries with 20 ms sleeps | wrong vendor/SSID or error -> `dev_warn_ratelimited("ZxR: DBpro awake but not identified (%d, SSID %#010x)")`, `gone++`, `-ENODEV` (`:163-179`) |
| Success | vendor/SSID matched | set `codec_ok_mask` bit 2, log `ZxR: DBpro confirmed (SSID 0x1102003f)`, `wakes++`, return 0 (`:180-187`) |

The wake is retried on **every** prepare, so a DBpro that slept or was
hotplugged needs no driver reload. `wakes` counts ready successes, not
physical D0 transitions; the optical playback path calls the wake helper
directly and does not increment it.

### 3.6 Capture prepare (`-ENODEV` reaches userspace here)

`creative_ae9_xcap_prepare()` (`creative_ae9_pcm.c:3270-3357`):

1. `creative_ae9_dead(chip)` -> `-ENODEV` immediately (`:3287-3288`).
2. For a ZxR, `ae9_xcap_zxr_setup(chip, x)` (`:3292-3295`).
3. `ae9_xcap_zxr_setup()` (`creative_ae9_pcm.c:3219-3268`):
   * `creative_zxr_dbpro_ready(chip)`; its `-ENODEV` is returned unchanged.
   * Defensive `if (!(codec_ok_mask & BIT(x->cad))) return -ENODEV;`
     (`:3235-3236`).
   * Wakes pin/converter (`0x01`, `in_pin`, `nid`). A failure here logs
     `ZxR: DBpro input DAC/nid %#x not in D0 (%d)` and returns that error
     (`-ETIMEDOUT`/`-EIO`), not necessarily `-ENODEV`.
   * Selects the input pin and unmutes the converter input amp.
4. For PCM 6 only, `creative_zxr_line_in_prepare(chip)` applies the
   `Rear RCA In Mute Switch` (`creative_zxr_seq.c:950-959`).
5. The rest of the prepare programs the HDA stream descriptor.

ALSA therefore reports `-ENODEV` (userspace: `No such device`) from
`snd_pcm_prepare()` when the DBpro is absent or cannot be woken. Opening the
substream itself succeeds because the PCM device exists.

### 3.7 PCM registration

`creative_zxr_pcm_init()` calls `zxr_dbpro_capture_init()` at the end
(`creative_zxr_pcm.c:915-951`). `zxr_dbpro_capture_init()` (`:834-874`):

* Logs `ZxR: DBpro not present; capture devices wait for it` when neither
  `codec_mask` nor `codec_ok_mask` has bit 2.
* Registers PCM 3 if descriptor index 1 (`0xa0`) is below the playback base.
* Registers PCM 6 if descriptor index 3 (`0xe0`) is below the playback base;
  this needs the controller to report **four input descriptors**. With only
  three, it logs `ZxR: no free input descriptor for DBpro line in` and PCM 6
  is absent (PCM 3 still works).

So "PCM 6 is missing" can be a controller-descriptor limitation, not proof
that the DBpro is absent.

---

## 4. What the driver logs in each case

`dev_err_probe()` prepends the usual `error <errno>: ` prefix. `ratelimited`
messages may be suppressed if the same line repeats quickly.

| Situation | Log line (format) | Level / source |
| --- | --- | --- |
| Bring-up reads status | `ZxR: GCAP %#06x, STATESTS %#06x, output SD base %#x` | info, `zxr_hda_start()` |
| Main codec wrong/absent | `ZxR: main codec rejected (SSID %#010x)` | error via `dev_err_probe`, `zxr_identify()` |
| Main codec good | `ZxR: main codec confirmed (SSID %#010x)` | info, `zxr_identify()` |
| DBpro was absent at probe | `ZxR: DBpro not present; capture devices wait for it` | info, `zxr_dbpro_capture_init()` |
| PCM 3 registered | `ZxR: PCM 3 is DBpro optical in (48 kHz stereo)` | info, `zxr_dbpro_capture_init()` |
| PCM 6 registered | `ZxR: PCM 6 is DBpro RCA line in (48 kHz stereo)` | info, `zxr_dbpro_capture_init()` |
| No descriptor for PCM 6 | `ZxR: no free input descriptor for DBpro line in` | info, `zxr_dbpro_capture_init()` |
| Late DBpro bit adopted | `ZxR: DBpro connected (STATESTS %#06x)` | info, `zxr_dbpro_present()` |
| Present but ready failed at probe | `ZxR: DBpro present but not ready (%d); capture will retry` | warn, `zxr_identify()` |
| Wake failed in ready | `ZxR: DBpro did not wake (%d); capture needs it` | warn ratelimited, `creative_zxr_dbpro_ready()` |
| Woke but wrong SSID | `ZxR: DBpro awake but not identified (%d, SSID %#010x)` | warn ratelimited, `creative_zxr_dbpro_ready()` |
| Successfully identified | `ZxR: DBpro confirmed (SSID %#010x)` | info, `creative_zxr_dbpro_ready()` |
| D0 request observed | `ZxR: request D0 cad=2 nid=%#04x raw=0x%08x` | info, `zxr_wake_codec_node()` |
| D0 not confirmed | `ZxR: D0 not confirmed for cad=2 nid=%#04x (raw=0x%08x)` | error via `dev_err_probe`, `zxr_wake_codec_node()` |
| 2 s D0 deadline | `ZxR: DBpro D0 deadline reached at nid=%#04x` | error via `dev_err_probe`, `zxr_wake_codec_node()` |
| Pin/converter not D0 | `ZxR: DBpro input DAC/nid %#x not in D0 (%d)` | warn ratelimited, `ae9_xcap_zxr_setup()` |
| Line-in pin applied | `ZxR line-in: pin 0x11 unmuted (0x24); no accessible gain` | info ratelimited, `zxr_line_in_write()` |
| Line-in pin muted on close | `ZxR line-in: pin 0x11 muted (0x0); no accessible gain` | info ratelimited, `zxr_line_in_write()` |
| Line-in write failed | `ZxR: line-in mute mute/unmute failed (%d)` | warn ratelimited |
| Suspend | `ZxR: suspend, bus mastering disabled` | info, `zxr_shutdown()` |
| Resume success | `ZxR: GCAP ...`, then main/DBpro `confirmed`, then `ZxR: RCA speakers configured, microphone configured` (or `ZxR: ACM headphones configured, microphone configured`) | info, bring-up |
| Resume failure | `ZxR: resume failure, bus mastering disabled` | info, `zxr_shutdown()` after a failed `zxr_bringup()` |

Absent DBpro at prepare: there is **no driver log at all** for the common
case. `zxr_dbpro_present()` returns false silently, `gone++` moves, and ALSA
returns `-ENODEV`; only the `state` counters show what happened. A `dmesg`
grep alone can therefore miss the failure.

---

## 5. The `state` debugfs file

The ZxR debugfs directory is named after the PCI device
(`zxr_debugfs_init()`, `creative_zxr_core.c:809-820`), so take the address
from the card's slot (`lspci -D -d 1102:0012`):

```sh
BDF=$(lspci -D -d 1102:0012 | cut -d' ' -f1)
ls "/sys/kernel/debug/$BDF/state"
```

`state` is mode **0400** (`creative_zxr_core.c:818`); `cmd` is 0600. It is
readable only by root (or through a readable copy). The driver prints
(`zxr_dbg_state_show()`, `:701-806`):

```
codecs: STATESTS 0x0006, mask 0x6, identified 0x6
DBpro: wakes 1, gone/failed 0, hotplug 0, optical-in -, line-in -
```

* `STATESTS` is the current hardware register.
* `mask` is `codec_mask`; `identified` is `codec_ok_mask`.
* `optical-in` / `line-in` show `open` only while a PCM 3/6 substream is open,
  otherwise `-`.
* If the card is suspended/gone/not up, later codec lines say
  `codec state: not readable now (suspended, gone or not up)`, but the
  counters above are still printed.
* The counters are monotonically increasing (except a driver reload resets
  them). Snapshot before and after; a single reading only gives a baseline.

Manual capture on the test machine (the script prints this itself):

```sh
BDF=$(lspci -D -d 1102:0012 | cut -d' ' -f1)
sudo cat "/sys/kernel/debug/$BDF/state" > /tmp/zxr-dbpro-test/state-before.txt
./zxr-dbpro-test.sh --state-file /tmp/zxr-dbpro-test/state-before.txt
```

If `debugfs` is not mounted:

```sh
sudo mount -t debugfs none /sys/kernel/debug
```

Expected masks:

| DBpro state | `STATESTS` | `mask` | `identified` |
| --- | --- | --- | --- |
| Present at probe/resume | `0x0006` | `0x6` | `0x6` |
| Absent at probe/resume | `0x0002` | `0x2` | `0x2` |
| Absent, then hotplugged | `0x0006` | `0x6` | `0x6`, `hotplug` incremented |
| Present, unplugged while running | often `0x0006` (sticky) | `0x6` | `0x6`; `gone` increments on prepare |

---

## 6. Hardware test plan

### 6.0 Preconditions and safety

* Driver loaded and card registered: `cat /proc/asound/cards` shows `ZxR`;
  `lsmod | grep creative` shows `snd_hda_codec_creative`.
* The ZxR is auto-detected by its PCI/codec IDs; there is no `zxr=` module
  option. Read the current slot with `lspci -D -d 1102:0012` for information
  only: `/etc/modprobe.d/ae0-zxr-override.conf` matches by IDs and carries
  no address, so moving the card to another slot needs no re-run. Confirm
  the card with `cat /proc/asound/cards` and the PCI IDs under
  `/sys/bus/pci/devices/<BDF>/`.
* PipeWire normally keeps PCM 3 and PCM 6 open. An `arecord` attempt then
  fails with `-EBUSY`, not `-ENODEV`. Stop the user audio stack for the test
  (the script's `--release-pipewire` does this and restarts it) or use the
  exact `systemctl --user` commands printed by the script.
* `dmesg` is often restricted (`kernel.dmesg_restrict=1`). `journalctl -k`
  works for a user in `adm`/`wheel`/`systemd-journal`; otherwise the script
  prints the `sudo dmesg` command. It never runs it.
* No `sudo`, no module reload and no capture is done by the preparation
  itself. The script only performs the PCM test when run without
  `--dry-run`.

### 6.1 Baseline: DBpro present

```sh
cd /home/darknik/work
./zxr-dbpro-test.sh --dry-run          # inspect first, touches nothing
./zxr-dbpro-test.sh --release-pipewire --expect present
```

Pass evidence:

* Preflight finds PCM 3 `Sound Blaster ZxR DBpro Optical In` and PCM 6 `Sound Blaster ZxR DBpro Rear RCA In`.
* `state` before/after: `identified 0x6`; `wakes` increases by at least 1;
  `gone/failed` stays 0; `hotplug` stays 0.
* PCM 6 `open+prepare+capture` succeeds.
* Kernel log may show `ZxR line-in: pin 0x11 unmuted ...` but no
  `DBpro did not wake` / `not identified`.
* Other ZxR PCMs (0, 2, 4) still work; no card-wide errors.

### 6.2 Suspend/resume

```sh
cd /home/darknik/work
./zxr-dbpro-test.sh --phase before --plan suspend
# capture the printed state-before command if you are not root

# either:
sudo rtcwake -m mem -s 5
# or suspend from the desktop menu/power button

# after wake, wait for the resume bring-up (DSP load 10-25 s):
./zxr-dbpro-test.sh --phase after --expect present
```

`--phase before` only preflights and snapshots; it does not capture. It
writes `/tmp/zxr-dbpro-test/mark-epoch`, which `--phase after` uses as the
kernel-log start, so the comparison covers the sleep, not just the second
script run.

Expected on a healthy resume:

```
ZxR: GCAP 0x..., STATESTS 0x0006, output SD base 0x100
ZxR: main codec confirmed (SSID 0x11020033)
ZxR: DBpro confirmed (SSID 0x1102003f)
ZxR: RCA speakers configured, microphone configured
# or: ZxR: ACM headphones configured, microphone configured
```

* Counters persist across suspend: `wakes` increases by 1 (the resume
  identify path), `gone/failed` is unchanged, `hotplug` normally unchanged.
* PCM 6 prepare succeeds after resume.
* If the DBpro is missing at resume and `STATESTS` bit 2 is clear, the probe
  is silent about the DBpro: no `DBpro` log, no counter, and only the PCM test
  reveals `-ENODEV` (`gone/failed` +1). This is an important case to check.
* If the bit is sticky but codec 2 does not answer, expect
  `ZxR: DBpro did not wake (...)` then `gone/failed` +1 and `-ENODEV`.
* If resume itself fails, expect `ZxR: resume failure, bus mastering
  disabled`; do not interpret the later PCM errors as a DBpro-only bug.
* `state` after resume should say `state: up` and show `identified 0x6`.

Alternative: `systemctl suspend` from the desktop (polkit, no `sudo` in the
script). `rtcwake -m mem -s 5` needs root and is only a user-run command.

### 6.3 Module reload

The ZxR is auto-detected by its PCI/codec IDs; there is no module parameter
selecting the slot. A plain `modprobe snd-hda-codec-creative` after unload
is enough: the driver claims the card by its PCI IDs and the ID-matched udev
rule/driver_override if `snd_hda_intel` races it. The PCI address is only
used to find the card and its debugfs directory.

Stop the holders first (PipeWire keeps the card open), then:

```sh
BDF=$(lspci -D -d 1102:0012 | cut -d' ' -f1)   # informational only
systemctl --user stop pipewire.socket pipewire-pulse.socket pipewire.service pipewire-pulse.service wireplumber.service
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative
systemctl --user start pipewire.socket pipewire-pulse.socket pipewire.service pipewire-pulse.service wireplumber.service
```

Then wait for the card and test:

```sh
./zxr-dbpro-test.sh --phase after --expect present --wait-card 90
```

Expected:

* New `zxr_hda_start` line with `STATESTS 0x0006`.
* `ZxR: main codec confirmed`, `ZxR: DBpro confirmed`.
* PCM 3/6 re-registered.
* Counters **restart at 0** (new `creative_chip`); a before/after diff that
  goes backwards is the reload, not a fault.
* Do not use a plain `ae9-reload` unless your installed wrapper knows the
  ZxR auto-detection; the AE-9-oriented script does not pass a slot and can
  leave the ZxR unbound.

To test "absent at reload" without unplugging, this does **not** work: the
DBpro is still on the link. Only physical removal or a card power cycle with
the DBpro disconnected produces the absent-at-probe state.

### 6.4 Physical DBpro absence and late hotplug

The DBpro is codec 2 on the card's HDA link. `STATESTS` is a hardware
register; there is no driver parameter, debugfs write or module option that
hides it. A real absence test requires disconnecting the DBpro, and a late
hotplug requires connecting it while the machine runs.

**Only do this if the DBpro cable/connector is accessible and you accept the
risk.** If it is inside the case, behind the card, or not safely
hot-pluggable, do not force it. Mark this check **not run** and say why:
suspend/resume and module reload can verify wake/identify, but they cannot
verify adoption of a newly appeared codec from `STATESTS`.

#### A. Absent at boot (safest)

1. Power off, disconnect the DBpro from the ZxR, boot.
2. `cat /proc/asound/cards` still shows `ZxR`; PCM 3/6 are **absent**.
3. Run `./zxr-dbpro-test.sh --expect absent`.
4. Expected:
   * `ZxR: DBpro not present at probe; PCM 3/6 not registered`
   * `state`: `STATESTS 0x0002, mask 0x2, identified 0x2`; all DBpro counters 0
   * PCM 6: `no-pcm`, because the device was never registered
   * PCM 0/2/4 still work.

#### B. Hotplug while running (DBpro present at probe or after a reload)

1. Start with the DBpro present at probe (or reload with it connected), so
   PCM 3/6 exist. Unplug/replug or let it reset, then reconnect while the
   system runs (if the connector is safe).
2. Run `./zxr-dbpro-test.sh --expect present`.
3. Expected:
   * `ZxR: DBpro connected (STATESTS ...)` when the bit was lost
   * `ZxR: DBpro confirmed (SSID 0x1102003f)`
   * `state`: mask bit 2 set; `hotplug` +1 when adopted; `wakes` +1;
     `gone/failed` unchanged
   * PCM 6 prepare succeeds; PCM 3 also works.
4. A first connection after an **absent-at-probe** boot does not create
   PCM 3/6; reload the driver with the DBpro connected.

If the DBpro was present at boot and you merely unplug/replug it, the
`STATESTS` bit is usually still set in `codec_mask`; there is **no**
"connected" log on replug. Recovery is the wake plus identify (and a
`gone/failed` increment from the unplugged attempt).

#### C. Live unplug (informative, riskiest)

1. With the DBpro working, unplug it.
2. Run `./zxr-dbpro-test.sh --expect absent`.
3. Expected:
   * prepare waits for the 2 s wake deadline and fails with `-ENODEV`
   * `ZxR: DBpro did not wake (...)` (rate-limited) or, depending on how the
     verb times out, `D0 not confirmed` / `DBpro D0 deadline reached`
   * `gone/failed` +1, `wakes` unchanged, `hotplug` unchanged
   * `STATESTS` may still read `0x0006` (sticky); that is not a contradiction.
4. Reconnect and run `--expect present`; the next prepare must wake/identify
   and capture again. If the card stops answering (`state` says
   `card STOPPED ANSWERING`), power off and do not repeat the live unplug.

The preparation cannot run any of this: it would change the hardware state
and requires physical access. The script is limited to the software-visible
checks.

### 6.5 Restore after a test

* The script closes the capture stream, restarts the PipeWire units it
  stopped, and verifies `subdevices_avail` returns to the pre-test value.
* It makes no mixer/control writes. Closing a successful PCM 6 capture mutes
  DBpro pin `0x11` by design (`creative_zxr_line_in_restore()`); the next
  prepare unmutes it according to `Rear RCA In Mute Switch`.
* Counters are not reset by suspend/resume; only a module reload resets them.
* If a live-unplug test leaves the card confused, a full power-off (PSU
  switch or unplug for 15-30 s) is the reliable recovery; a module reload
  may not recover a wedged DSP.

---

## 7. The test script

`/home/darknik/work/zxr-dbpro-test.sh` is bash, does not call `sudo`, and
does not modify the driver or mixer.

What it does:

1. **Preflight**: finds the `ZxR` ALSA card under
   `snd-hda-codec-creative`, resolves its PCI BDF, checks the module and
   auto-detection, verifies PCI IDs `1102:0012`, and reports PCM 3/6 with
   their names and `subdevices_avail`.
2. **State snapshot**: reads the debugfs `state` when permitted (root or a
   readable `--state-file`); otherwise prints the exact
   `sudo cat .../state > ...` command and continues. It extracts the
   `codecs:` mask line and the three `DBpro:` counters, and diffs before vs
   after.
3. **PCM 6 test**: attempts
   `LC_ALL=C arecord -D hw:<card>,6 -f S32_LE -c 2 -r 48000 -d 1 -t raw /dev/null`.
   It classifies the result as:
   * `present` — open/prepare/capture succeeded;
   * `absent` — `prepare error: No such device` (the expected `-ENODEV`);
   * `busy` — `-EBUSY` (PipeWire or another app holds it);
   * `no-pcm` — the device is not registered;
   * `card-gone`, `timeout`, `error`.
   `--both` also tests PCM 3.
4. **Kernel log**: captures `journalctl -k` from the test start, or `dmesg`
   if the kernel buffer is readable. It saves both the window and a filtered
   ZxR/DBpro view, plus the boot's ZxR lines.
5. **Restore**: restarts PipeWire if `--release-pipewire` stopped it, clears
   its child `arecord` (guarded by `timeout`), and reports the final PCM
   availability.

Useful invocations:

```sh
./zxr-dbpro-test.sh --dry-run
./zxr-dbpro-test.sh --release-pipewire --expect present
./zxr-dbpro-test.sh --release-pipewire --both --expect present
./zxr-dbpro-test.sh --phase before --plan suspend
./zxr-dbpro-test.sh --phase after --expect present
./zxr-dbpro-test.sh --phase before --plan reload
./zxr-dbpro-test.sh --phase after --expect present --wait-card 90
./zxr-dbpro-test.sh --state-file /tmp/zxr-dbpro-test/state-before.txt \
                     --state-file-after /tmp/zxr-dbpro-test/state-after.txt
```

Options: `--dry-run`, `--release-pipewire`, `--both`, `--seconds N`,
`--phase single|before|after`, `--expect any|present|absent`,
`--plan suspend|reload|absence`, `--wait-card N`, `--wait-resume N`,
`--state-file FILE`, `--state-file-after FILE`, `--log-dir DIR`.

Exit status: `0` test ran and matched `--expect` (or dry-run); `1`
environment/test failure or mismatch; `2` usage error.

The debugfs limitation is deliberate: the script must not use `sudo`, and
`state` is 0400. To get the counters as a normal user:

```sh
BDF=$(lspci -D -d 1102:0012 | cut -d' ' -f1)
sudo cat "/sys/kernel/debug/$BDF/state" > /tmp/zxr-dbpro-test/state-before.txt
# suspend/resume or reload
sudo cat "/sys/kernel/debug/$BDF/state" > /tmp/zxr-dbpro-test/state-after.txt
./zxr-dbpro-test.sh --state-file /tmp/zxr-dbpro-test/state-before.txt \
                     --state-file-after /tmp/zxr-dbpro-test/state-after.txt
```

Validated with `bash -n` and `--dry-run` (see the report at the end).

---

## 8. Pass/fail matrix

| Scenario | Observed via | Pass | Fail / investigate |
| --- | --- | --- | --- |
| Present baseline | PCM 6 prepare | succeeds; `wakes` +1; `gone` 0 | `-ENODEV`, `did not wake`, `not identified`, or counters move `gone` |
| Absent at boot | PCM 6 prepare; `state` | open succeeds, prepare `-ENODEV`; masks `0x2`; `gone` +1; PCM 0/2/4 work | card error, PCM 6 missing on a 4-descriptor controller, `-EBUSY` |
| Late hotplug | prepare; `state`; log | `DBpro connected`, `DBpro confirmed`; `hotplug` +1; `wakes` +1; prepare succeeds | no `connected` and still `-ENODEV`; SSID mismatch; wake timeout |
| Suspend/resume | before/after state + prepare | counters persist; `wakes` +1; `hotplug` 0; prepare succeeds; `state: up` | counters reset, `resume failure`, no DBpro line then `-ENODEV` |
| Module reload | new probe log + prepare | counters reset; `STATESTS 0x0006`; both codecs confirmed; prepare succeeds | card unbound (not handed over), `STATESTS 0x2`, no DBpro confirmation |
| Live unplug | prepare | wake timeout -> `-ENODEV`; `gone` +1; card stays healthy | card `STOPPED ANSWERING`; re-plug does not recover; other PCMs fail |
| Replug after unplug | prepare | wake/identify recovers; capture succeeds; maybe no `connected` log | remains `-ENODEV`; `not identified`; needs reload/power cycle |

---

## 9. Known limits and caveats

* **`state` is root-only.** A non-root run cannot show the counters. The
  script's `--state-file` path is the intended workaround; do not conclude
  "no counters" means "no DBpro activity".
* **`-ENODEV` at prepare can mean more than "absent":** a dead/unresponsive
  card (`creative_ae9_dead`), a removed PCI device, a module unload in
  progress, a failed wake, or a wrong SSID. The `gone/failed` counter and
  the one-shot `did not wake` / `not identified` warning distinguish the
  DBpro cases; a card-wide fault is silent at the early return.
* **PCM 6 registration is not DBpro presence.** It needs the fourth input
  descriptor. A 3-descriptor controller omits PCM 6 while PCM 3 and the
  DBpro still work.
* **`-EBUSY` is not `-ENODEV`.** PipeWire keeps both DBpro inputs open by
  default. Release it before drawing conclusions.
* **`STATESTS` is sticky.** Unplugging may leave `0x0006` and `mask 0x6`;
  only a wake/verb timeout reveals the loss. Conversely, a cold boot after
  unplugging shows `0x0002`.
* **`wakes` is not a D0-transition count.** It counts successful
  `creative_zxr_dbpro_ready()` calls, including ones where the AFG was
  already awake.
* **Counters are per-load.** A reload resets them; a suspend/resume does
  not. Compare masks and logs, not just absolute counter values, after a
  reload.
* **The log is rate-limited and sometimes silent.** The absent-DBpro
  prepare path intentionally logs nothing; `state` is the primary evidence.
* **`dmesg` is often restricted.** Use `journalctl -k` or a root-run
  `dmesg`.
* **The physical test needs access and hot-plug-safe hardware.** Without it,
  the STATESTS-adoption half remains unverified; it cannot be simulated in
  software.

---

## 10. Validation performed

```
$ bash -n /home/darknik/work/zxr-dbpro-test.sh
bash -n: OK

$ /home/darknik/work/zxr-dbpro-test.sh --dry-run
... card ZxR (card 3), PCI 0000:2c:00.0
... PCM 3 'Sound Blaster ZxR DBpro Optical In', PCM 6 'Sound Blaster ZxR DBpro Rear RCA In'
... debugfs state not readable as uid 1000 (mode 0400)
... PCM 6 dry-run only; no device opened
... verdict: dry-run complete (no hardware touched)
```

No real PCM was opened, no service was stopped, no `sudo` was invoked and
no driver/module state was changed for this preparation. The dry-run also
parsed synthetic before/after snapshots and reported the expected
`hotplug +1`, `wakes +1` and mask `0x2 -> 0x6` transitions.
