# FINAL-GATE — Z SE S1

Status: ordered gate/runbook, 2026-12-06. **Read-only document: no driver
source is changed here, no QEMU/VM, no module load.**

Basis: branch `sb-refactor` at `8d54416` (docs tip; source identical to
`1fee56e`), R5 (`642498d` + `5f73811`), R3 data (`6fb1b2b`). The published
inputs are [03k](03k-r3-over-r5.md) (R3 remainder over R5) and
[02q](02q-c6c-c8b-over-r3r5.md) (C6c+C8b over R5 + R3 data). S1 expectations
come from [04m](04m-s1-runbook.md), [05m](05m-zse-matrix.md) and
[05s](05s-c8c.md).

Legend: **[E]** observed source/build/apply result, **[D]** derived,
**[?]** requires the physical card. A SKIP is not a PASS.

---

## 0. What is and is not proven

| Item | State | Evidence |
|---|---|---|
| Audit at `8d54416` | **FAIL, 136** (9 files) | [E] `tests/z-family-names.sh`; the live checkout may already carry 03k uncommitted (audit 0) |
| R3 remainder ([03k](03k-r3-over-r5.md)) | **PASS, 0**; build rc 0 | [E] 03k §0; patch `b0e959ca…` |
| C6c+C8b ([02q](02q-c6c-c8b-over-r3r5.md)) | build rc 0 on `1fee56e`; **not** over R3 remainder | [E] 02q §1 |
| Combined 03k+02q | **not published; 6 file rejects** | [E] §1.2 below |
| Z SE S1 (hardware) | **not run** | [?] |
| S2 reload/suspend | **not run** | [?] |
| 04o S1 GPIO safety (`z_out_gpio`) | **pending**, not in 02q | [E] 04o working diff |
| C8c pre-probe clear of bit 4 | **not in 02q** | [E] 02q risk 5 |

This gate finishes **S1 only**. S2 follows S1; S3/S4 and Z/Zx are out of
scope.

---

## 1. Blocking facts to resolve before the probe

### 1.1 R3 remainder is clean

[03k](03k-r3-over-r5.md) is a mechanical rebase of 03j over R5. On `8d54416`
it applies with plain `git apply`, builds, and takes the audit **136 → PASS,
0**. It changes no card behaviour by itself. This is Gate 1 and is already
verified in a temporary worktree.

### 1.2 C6c+C8b is not rebased over the R3 remainder

[02q](02q-c6c-c8b-over-r3r5.md) is based on `1fee56e` (`642498d` + `5f73811`
+ docs) with R3 **data** only. It is not based on the 03k tree. Measured on
`8d54416` + 03k:

```text
$ git apply --check /tmp/02q-c6c-c8b-over-r3r5.patch
error: patch failed: cards/z/z.h:402
error: patch failed: cards/z/z_cards.c:53
error: patch failed: cards/z/z_core.c:54
error: patch failed: cards/z/z_family.c:9
error: patch failed: cards/z/z_seq.c:1216
error: patch failed: cards/z/zxr/zxr_seq.c:3
rc 1
```

So **the gate needs one combined artifact: `02q-r3r5.patch`**. Do not commit
conflict markers or call a hand-merged tree "02q". The resolution must keep
the R3 ownership rules:

| File | Keep from 03k (R3) | Add from 02q (C6c/C8b) |
|---|---|---|
| `cards/z/z.h` | generic hooks, no `zxr_*` | `z_hda_start`, `z_identify_codec`, `z_bringup_minimal`, `z_master_controls_add`, `z_shutdown`, `z_seq_ops` additions |
| `cards/z/z_cards.c` | only `Z_CARD_ROW_ZXR` | `zxr_seq_ops` must live in the card folder / card-owned macro, not as family `zxr_*` names |
| `cards/z/z_core.c` | card code moved out | only the five removed forwards |
| `cards/z/z_family.c` | unity include order | `z_bringup.c` last |
| `cards/z/z_seq.c` | `zxr_bar2_init` already moved out | C6c helpers, **without** re-adding `zxr_pin_configs`; use the card/pin hook |
| `cards/z/zxr/zxr_seq.c` | moved BAR2/Direct hook | non-static `z_mute_pins`, `zxr_pmr1`, `zxr_direct_*`, `z_gpio_command` |
| `cards/z/z_bringup.c` | — | new file; replace `ZXR_DAC` with the generic DAC NID/hook |

Acceptance for Gate 2:

```sh
git apply --check /tmp/02q-r3r5.patch        # rc 0
git apply /tmp/02q-r3r5.patch
make -j4                                      # rc 0, no error/warning
tests/z-family-names.sh ; echo "audit=$?"
```

Expected audit: **0** if C6c additions are card-owned; **14** if 02q is
applied verbatim (`z_bringup.c` +2, `z_cards.c` +6, `z_seq.c` +8,
`z_core.c` −2). 14 is an R4 backlog item, not an S1 failure; record which
tree was built. Never report 14 as a clean audit.

### 1.3 S1 GPIO risk — read before Gate 5

02q's `z_bringup_minimal()` calls `z_select_output(chip, true)` and, at
`z_hw_stage >= 2`, marks the output valid. For Z SE the descriptor has
`out_pins = {7, 4, 1}` and `gpio = z_gpio_z`, so the output switch issues
BAR2 GPIO writes for pins **7 and 4**; pin 1 is skipped only because
`z_pin1_verified=0`. Those Z SE pin writes are not hardware-verified.

The pending 04o patch adds `z_out_gpio` (default 0 = read-only) and gates
both the switch writes and the valid-output state. It is **not in 02q**.

Choose explicitly before probing:

- **Safe probe (04o in the build, `z_out_gpio=0`)**: no pin is driven; the
  card, PCM0, Master controls and bit 4 can pass, but `PCM 0 prepare` is
  expected to fail, so playback is **SKIP**, not PASS.
- **Audible probe (`z_out_gpio=2`)**: drives pins 7/4. Treat as a separate,
  risk-accepted hardware step; never do it silently.
- **04o absent**: `z_hw_stage=2` drives pins 7/4 unconditionally. Obtain the
  risk decision first; the gate does not authorize it.

Do **not** set `z_pin1_verified=1` at any point in S1.

### 1.4 C8c is not in 02q

02q sets bit 4 after registration but does **not** clear it at probe start.
A failed re-probe in the same module load can leave a stale bit 4. For S1:

- make the first probe on a freshly loaded module (`z_probe_ready=0`);
- use `modprobe -r` between attempts;
- do not use bit 4 alone to prove C8c or S2.

---

## 2. Exact ordered gate

### Gate 0 — preserve the baseline

```sh
cd /home/darknik/work/zxr-final
git status --short
git switch -c z-se-s1 8d54416      # or a detached worktree
git log --oneline -1
```

PASS: source tree is `8d54416`/`1fee56e`-equivalent. The live checkout may
already have 03k applied uncommitted; check before stacking:

```sh
git diff --stat
# 03k: 14 files, +792/-692; audit PASS 0
tests/z-family-names.sh ; echo "audit=$?"
```

If it matches 03k exactly, record Gate 1 as already applied and skip the
`git apply` step; do not apply the patch twice.

Record the pre-change ZxR control list for the regression diff:

```sh
amixer -c ZxR scontrols > /tmp/zxr-before.scontrols
```

### Gate 1 — apply R3 remainder (audit PASS 0)

If Gate 0 did not already find 03k applied:

```sh
awk '/^```diff$/{f=1;next} f&&/^```$/{exit} f' \
    docs/dev/reverse/03k-r3-over-r5.md > /tmp/03k-r3-over-r5.patch
sha256sum /tmp/03k-r3-over-r5.patch
# expected: b0e959ca4bdb19a6f4126bb5c5bd59ed0fd3352ca51335b1f4449682c38fb86e

git apply --check /tmp/03k-r3-over-r5.patch   # rc 0
git apply /tmp/03k-r3-over-r5.patch
tests/z-family-names.sh ; echo "audit=$?"     # PASS, 0
make -j4                                      # rc 0
```

PASS: `Files checked: 9; all clean` / `RESULT: PASS`, build rc 0.
Optional regression check before proceeding:

```sh
tests/zxr-acceptance.sh --read-only           # rc 0
```

### Gate 2 — apply C6c+C8b over R3+R5

Preflight (must fail while only the published 02q exists):

```sh
python3 - <<'EOF'
import pathlib, re
s = pathlib.Path("docs/dev/reverse/02q-c6c-c8b-over-r3r5.md").read_text()
m = re.search(r"^```diff\n(diff --git .*?)^```$", s, re.S | re.M)
assert m, "02q patch block not found"
pathlib.Path("/tmp/02q-c6c-c8b-over-r3r5.patch").write_text(m.group(1))
EOF

git apply --check /tmp/02q-c6c-c8b-over-r3r5.patch
# expected rc 1 with the six rejects in §1.2; a rc 0 means a re-resolved
# 02q was already published — verify its base before using it
```

Then apply the re-resolved `02q-r3r5.patch` per §1.2:

```sh
git apply --check /tmp/02q-r3r5.patch          # rc 0
git apply /tmp/02q-r3r5.patch
make -j4                                       # rc 0
tests/z-family-names.sh ; echo "audit=$?"      # 0, or 14 recorded
```

PASS: build rc 0; `cards/z/z_bringup.c` present; `zse.c` calls
`z_bringup_minimal()`/`z_master_controls_add()`/`z_shutdown()`;
`zxr_seq_ops` present; audit 0 or the documented 14.

**If `02q-r3r5.patch` does not exist, STOP here.** S1 cannot be built from
the published patches alone; do not probe a hand-merged tree.

Static ZxR guard (source-only):

```sh
grep -c '\.seq_ops = ' cards/z/z_cards.c                  # 1 (ZxR row only)
grep -n 'Z_PROFILE_ROW(Z_CARD_ZSE' cards/z/z_cards.c     # Z SE row: no seq_ops
awk '/creative_pci_tbl\[\]/,/^};/' creative_core.c | grep -c 0028   # 0
```

### Gate 3 — build and install

```sh
make -j4
sudo make install          # modules_install + depmod
modinfo -F parm snd-hda-codec-creative |
    grep -E '^(z_family|z_hw_stage|z_probe_ready):'
```

Expected: three parameters; `z_probe_ready` description names
`Z=1, Zx=2, Z SE=4, ZxR=8`. Record `modinfo -F srcversion` and the `.ko`
size; both must change from the pre-gate values.

PASS: `make install` rc 0 and the installed `.ko` is the one just built.

### Gate 4 — probe preflight

```sh
test -r /lib/firmware/ctefx.bin && ls -l /lib/firmware/ctefx.bin

ls -l /etc/udev/rules.d/00-z-override.rules \
      /etc/modprobe.d/ae0-z-override.conf \
      /etc/udev/rules.d/89-z-pipewire.rules 2>/dev/null || true

BDF=$(for d in /sys/bus/pci/devices/*; do
    [ "$(cat "$d/vendor" 2>/dev/null)" = 0x1102 ] || continue
    [ "$(cat "$d/device" 2>/dev/null)" = 0x0012 ] || continue
    [ "$(cat "$d/subsystem_device" 2>/dev/null)" = 0x0028 ] || continue
    printf '%s\n' "${d##*/}"; break
done)
echo "BDF=$BDF"
readlink /sys/bus/pci/devices/$BDF/driver || echo none
cat /sys/bus/pci/devices/$BDF/driver_override 2>/dev/null || true

sudo dmesg -C
```

PASS: firmware readable; **no** persistent opt-in files; exactly one BDF;
driver is `snd_hda_intel` or none; override empty; dmesg cleared.

### Gate 5 — manual `0028` probe (`z_family=1 z_hw_stage=2`)

```sh
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative z_family=1 z_hw_stage=2

cat /sys/module/snd_hda_codec_creative/parameters/z_family       # 1
cat /sys/module/snd_hda_codec_creative/parameters/z_hw_stage     # 2
cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready  # 0
# 0 on a Z SE-only host; 8 if a ZxR already probed in this same load

printf '%s\n' snd-hda-codec-creative |
    sudo tee /sys/bus/pci/devices/$BDF/driver_override
cat /sys/bus/pci/devices/$BDF/driver_override

printf '%s\n' "$BDF" | sudo tee /sys/bus/pci/drivers_probe
sleep 1
readlink /sys/bus/pci/devices/$BDF/driver      # .../snd-hda-codec-creative

dmesg | tail -80
dmesg > /tmp/zse-s1-dmesg.txt
```

PASS: all three parameters before the probe; override reads back; device
binds to our module; dmesg saved.

If `z_out_gpio` exists in this build, leave it at its default **0** for the
safe probe (§1.3) unless the pin-write risk was explicitly accepted.

### Gate 6 — S1 verification

```sh
CARD=$(awk -F'[][]' '/Sound Blaster Z SE|SB-ZSE/{print $2; exit}' \
    /proc/asound/cards | sed 's/[[:space:]]*$//')
echo "CARD=$CARD"
cat /proc/asound/cards
cat /proc/asound/$CARD/pcm0p/info
ls /proc/asound/$CARD | grep -E '^pcm'

amixer -c "$CARD" scontrols
amixer -c "$CARD" cget name='Card Model'
amixer -c "$CARD" cget name='Master Playback Volume'
amixer -c "$CARD" cget name='Master Playback Switch'

cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready
scripts/z/z-enable --status
Z_PROBE_STAGE=S1 tests/z-family-probe.sh "$CARD"
```

PASS: every item in §3; `z_probe_ready` has bit 4; probe checker
`RESULT: PASS`. Any failure, WARN/BUG, or refusal string is S1 FAIL.

### Gate 7 — rollback (always, after recording evidence)

```sh
sudo modprobe -r snd-hda-codec-creative
sudo sh -c "echo '' > /sys/bus/pci/devices/$BDF/driver_override"
sudo sh -c "echo $BDF > /sys/bus/pci/drivers_probe"
```

Then run §7.1 residue checks. Rollback is mandatory after the S1 run even
when S1 passes; S2 reloads are a separate, explicit run.

### Gate 8 — S2 (only after S1 PASS)

S2 is described in §6. Do not run `z-enable --card zse` before S2 PASS.

---

## 3. Expected S1 evidence

### 3.1 Required dmesg lines (all eight)

```text
Sound Blaster Z SE detected: first-probe opt-in enabled
Z SE: GCAP 0x<hex>, STATESTS 0x<hex>, output SD base 0x<hex>
Z: codec-type Zx, 37 dwords
Z SE: main codec confirmed (SSID 0x11020028)
Z SE: DSP ready (ctefx.bin, 0x40004 = 1)
Z SE: PCM 0 path ready (stage 2)
IRQ <n> registered
Z SE: first-probe card registered (no debugfs yet)
```

Board-dependent/optional, not failures: `Z: PMR1 0x18b030 …`, pin-config
readback, `DMA: 32-bit mask …`, `BAR0`/`BAR2`, and
`Z: output pin 1 is 192KSR; skipped …`.

Any `WARNING`, `BUG`, `Call Trace`, `timeout`, or a refusal from 04m §4 is
a FAIL. A read-only GPIO probe may additionally log
`Z: output switch speakers read-only (z_out_gpio=0), no pin driven`; that is
expected only in the safe-probe variant.

### 3.2 PCM map — `pcm0p` only

`ls /proc/asound/$CARD | grep '^pcm'` must print exactly:

```text
pcm0p
```

| Entry | S1 |
|---|---|
| `pcm0p` | **present**, `stream: PLAYBACK` |
| `pcm0c` | **absent** |
| `pcm1p` / `pcm2c` / `pcm3c` / `pcm4p` / `pcm5p` / `pcm6c` | absent |

`pcm0c` present is a FAIL: C5's Z default profile is
`pcm0_capture=false`. Do not flip it to satisfy an old expectation.

### 3.3 Master controls only

`amixer -c "$CARD" scontrols` prints exactly:

```text
Simple mixer control 'Master Playback Volume',0
Simple mixer control 'Master Playback Switch',0
```

`Card Model` is a card-interface enum control; it may or may not appear in
`scontrols`, and is the only allowed extra. Expected values:

- `Card Model` = `Sound Blaster Z SE`
- `Master Playback Volume`: 0..90, default 54 (`-36.00dB`)
- `Master Playback Switch`: `[on]`

Forbidden at S1: `Output Select`, `Headphone Jack`, `Speaker Config`,
`Speaker Level/Distance/Polarity`, `Enable InFX`, any `FX …`, any
`Optical …`, `ACM 600 Ohm Gain`, `Direct Output`, `Head Unit …`,
`DAC Filter`, `Line Out Virtualization`, `PCM Bit Depth`,
`Capture Bit Depth`, or any capture/mic control.

Safe-probe variant: aplay is SKIP if `z_out_gpio=0`; the PCM map, Master
readback and bit 4 are not skippable.

```sh
aplay -D "plughw:$CARD,0" -f S16_LE -r 48000 -c 2 -d 2 /dev/zero
amixer -c "$CARD" cset name='Master Playback Volume' 50%
amixer -c "$CARD" cset name='Master Playback Switch' off
amixer -c "$CARD" cset name='Master Playback Switch' on
```

Audible output is a wired-hardware SKIP; the `pcm0p` open and control
readback are not.

### 3.4 `z_probe_ready` = 4

```sh
cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready
test $(( $(cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready) & 4 )) -ne 0 &&
    echo "bit 4 set"
scripts/z/z-enable --status
```

Expected value: `4`, or `12` when ZxR bit 8 is also set in the same load.
In both cases `value & 4` is nonzero. `--status` must print:

```text
  snd-hda-codec-creative z_probe_ready: value 4 (z=no zx=no zse=yes)
```

and must not print `Z SE probe-ready: no`.

Bit 4 after a failed probe is a FAIL, not a pass: the probe creates no card
and must leave it clear (02q does not prove this; use a fresh module).

### 3.5 Checker

```sh
Z_PROBE_STAGE=S1 tests/z-family-probe.sh "$CARD"
```

Expected: `RESULT: PASS`. The checker also accepts `12` for bit 8+4, forbids
`pcm0c`, and prints SKIP for absent PCM 2/3/4/5. Those SKIPs are expected at
S1; a checker SKIP because no Z SE card was found is not a PASS.

---

## 4. `z-enable` guard

**Do not run** `sudo scripts/z/z-enable --card zse` for S1. Before S1 the
guard must refuse (exact strings):

```text
z-enable: refusing: Sound Blaster Z SE has no successful probe in the running module.
z_probe_ready does not have the selected card's bit set. The probe must create
PCM0 and the Master controls first; see docs/dev/reverse/05m-zse-matrix.md S1.
Nothing was changed. The in-tree snd_hda_intel + ca0132 fallback still owns the card.
```

Dry run:

```text
z-enable: dry run only: Sound Blaster Z SE has no successful probe yet;
z_probe_ready bit is not set (PCM0 + Master controls not created).
the real command would refuse; run the S1 manual probe first.
```

After S1, `--status` may show `value 4 (z=no zx=no zse=yes)`, but the
persistent enable is still deferred until **S2 PASS**. The guard is a gate,
not a formality: never bypass it, never edit `z_probe_ready`, and never add a
`0028` id_table entry to force a bind.

---

## 5. What must remain disabled

| Surface | S1 state | Why |
|---|---|---|
| Persistent opt-in (`z-enable --card zse`) | **disabled** | S2 not run; guard must refuse before S1 |
| `driver_override` | manual, per boot | never an id_table/automatic bind |
| `creative_pci_tbl` entry for `0028` | **absent** | binding stays opt-in |
| Z (`0023/0024/0027`) and Zx (`0025`) | **refused** | not in `z_pci_match`; no `seq_hw`/board ops |
| `z_probe_ready` Z (1) and Zx (2) bits | **clear** | only bit 4 (and optional ZxR bit 8) |
| `pcm0c`, `pcm1p`, `pcm2c`, `pcm3c`, `pcm4p`, `pcm5p`, `pcm6c` | **absent** | S1 is PCM0 playback only |
| Capture/mic/WUH, optical in/out, DBpro, Direct | **disabled** | not wired in C8b; S3/S4 later |
| Every control except Master Volume/Switch (+`Card Model`) | **disabled** | C8b minimal-controls contract |
| GPIO output writes (pins 7/4) | **disabled** by default | 04o `z_out_gpio=0`; unverified Z SE map |
| GPIO pin 1 (192KSR) | **never driven** | `z_pin1_verified=0` |
| `z_hw_stage` | **2 only** | 0/1 inert; 3 is full audio, out of scope |
| S2 reload/suspend loops | **not before S1 PASS** | ordering |
| S3 PCM 2/3/4 and S4 PipeWire profile/rules | **disabled** | only after S2 |
| QEMU/VM substitute | **not used** | S1 is a physical-card gate |

`z_probe_ready` is read-only (`0444`) and must never be written from
userspace.

---

## 6. After S1/S2 — what to verify

### 6.1 S1 acceptance (before S2)

- §3.1 all eight dmesg lines; no WARN/BUG/timeout/refusal.
- §3.2 exactly `pcm0p`; no `pcm0c`, PCM 1/2/3/4/5/6.
- §3.3 exactly the two Master controls (+`Card Model`); no forbidden name.
- §3.4 bit 4 set (`4` or `12`); `--status` says `zse=yes`.
- §3.5 `Z_PROBE_STAGE=S1 tests/z-family-probe.sh` PASS.
- Record `CARD`, dmesg file, `z_probe_ready`, checker result, and the
  safe/audible GPIO choice in the test log.

### 6.2 S2 reload/suspend (only after S1 PASS)

```sh
CARD=$(awk -F'[][]' '/Sound Blaster Z SE|SB-ZSE/{print $2; exit}' \
    /proc/asound/cards | sed 's/[[:space:]]*$//')

for i in $(seq 1 10); do
  sudo modprobe -r snd-hda-codec-creative
  sudo modprobe snd-hda-codec-creative z_family=1 z_hw_stage=2
  # driver_override persists on the PCI device
  sleep 2
  grep -q 'Sound Blaster Z SE' /proc/asound/cards || exit 1
  [ -e "/proc/asound/$CARD/pcm0p" ] || exit 1
  [ ! -e "/proc/asound/$CARD/pcm0c" ] || exit 1
  test $(( $(cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready) & 4 )) -ne 0 || exit 1
done
```

Then 5 suspend/resume cycles. After each resume verify: card present,
`pcm0p` present, `pcm0c` absent, Master controls readable, bit 4 set, no
firmware timeout/WARN, and (only in the audible variant) a short 48 kHz
playback works.

S2 PASS: 10 reloads and 5 resumes with PCM0 + Master + bit 4 restored each
time; no WARN/BUG/timeout. A stale bit 4 without a card is a FAIL.

### 6.3 Regression and release gates

```sh
make -j4
tests/z-family-smoke.sh                    # ZxR: 74 controls, 48 kHz, 4 capture devices
tests/zxr-acceptance.sh --with-hardware --release-pipewire
(cd ../sbc && python3 -m unittest discover -s tests -q)
(cd ../audiomon && python3 -m unittest discover -s tests -q)
tests/zxr-testsuite.sh --strict-parity
```

Also:

- `amixer -c ZxR scontrols` byte-identical to `/tmp/zxr-before.scontrols`;
  `Rear RCA In Mute Switch` still fourth among capture controls.
- ZxR PCM map unchanged (Direct 1, WUH 2, optical in 3, optical out 4,
  passthrough 5, PCM 0 six-channel); `z_probe_ready` still has bit 8.
- Audit state of the built tree recorded (0 for R3-only, 0/14 combined).
- Only after S2 PASS: `sudo scripts/z/z-enable --card zse`, reboot, then
  confirm the automatic probe restores bit 4 and PCM0/Master; this is the
  start of S3/S4, not part of this gate.

---

## 7. Rollback

### 7.1 Card rollback (after every probe run)

```sh
BDF=$(for d in /sys/bus/pci/devices/*; do
    [ "$(cat "$d/vendor" 2>/dev/null)" = 0x1102 ] || continue
    [ "$(cat "$d/device" 2>/dev/null)" = 0x0012 ] || continue
    [ "$(cat "$d/subsystem_device" 2>/dev/null)" = 0x0028 ] || continue
    printf '%s\n' "${d##*/}"; break
done)

sudo modprobe -r snd-hda-codec-creative
sudo sh -c "echo '' > /sys/bus/pci/devices/$BDF/driver_override"
sudo sh -c "echo $BDF > /sys/bus/pci/drivers_probe"
```

Verify:

```sh
readlink /sys/bus/pci/devices/$BDF/driver || echo none
cat /sys/bus/pci/devices/$BDF/driver_override 2>/dev/null
lsmod | grep '^snd_hda_codec_creative ' || echo "not loaded"
cat /proc/asound/cards
grep -F 'SB-ZSE' /proc/asound/cards || echo "no SB-ZSE card"
cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready 2>/dev/null ||
    echo "module unloaded; parameter absent"
ls -l /etc/udev/rules.d/00-z-override.rules \
      /etc/modprobe.d/ae0-z-override.conf 2>/dev/null || true
modprobe -c | grep -E 'z_family|snd-hda-codec-creative' || true
```

Expected: `snd_hda_intel` or no driver; empty override; module unloaded;
no `SB-ZSE` card; no `pcm0c` from our module; no generated udev/modprobe
files; no `z_family=1` in `modprobe -c`. A stock in-tree ca0132 longname may
still contain the text `Sound Blaster Z SE`; check the **driver** field, not
just the string.

If S4 files were installed, remove them and reload udev/PipeWire. If a
persistent opt-in was installed, `sudo scripts/z/z-enable --disable` and
reboot.

### 7.2 Source rollback

Reverse the patches in reverse order, then rebuild/install:

```sh
git apply -R /tmp/02q-r3r5.patch
git apply -R /tmp/03k-r3-over-r5.patch
make -j4
sudo make install
```

or reset the branch to `8d54416` and rebuild. R5 and the R3 data move stay
applied; no firmware, mixer-format or persistent-state change is made by
either patch. A wedged DSP after a failed bring-up may still need a
power-cycle.

---

## 8. Compact checklist

**Build and audit**

- [ ] Branch/worktree at `8d54416`; pre-change `amixer -c ZxR scontrols`
      saved.
- [ ] `03k` patch extracted; sha256 `b0e959ca…`; `git apply --check` rc 0.
- [ ] `03k` applied; audit `RESULT: PASS`, 0.
- [ ] `make -j4` rc 0 after 03k.
- [ ] Combined `02q-r3r5` patch exists; `git apply --check` rc 0 after 03k.
- [ ] Combined tree builds rc 0; `z_bringup.c`, `zse` real helpers and
      `zxr_seq_ops` present.
- [ ] Audit after combined is 0, or 14 explicitly recorded (not called
      clean).
- [ ] `make install`; `modinfo` shows `z_family`, `z_hw_stage`,
      `z_probe_ready`; new `srcversion`.

**Probe**

- [ ] `ctefx.bin` readable; no persistent opt-in files; one `BDF`.
- [ ] `sudo dmesg -C`.
- [ ] `modprobe -r`, then `modprobe z_family=1 z_hw_stage=2`.
- [ ] `z_family=1`, `z_hw_stage=2`, `z_probe_ready=0` before binding.
- [ ] Safe/audible GPIO decision made; `z_out_gpio=0` unless risk accepted;
      `z_pin1_verified` never set.
- [ ] `driver_override` = `snd-hda-codec-creative`; `drivers_probe` binds
      our module.
- [ ] dmesg saved; all eight §3.1 lines present; no WARN/BUG/timeout.
- [ ] `pcm0p` present, `stream: PLAYBACK`; `pcm0c` and PCM 1–6 absent.
- [ ] Exactly Master Volume + Master Switch (+`Card Model`); values correct;
      no forbidden control.
- [ ] `z_probe_ready` is 4 or 12; `value & 4` nonzero.
- [ ] `z-enable --status` shows `zse=yes`; no `Z SE probe-ready: no`.
- [ ] `Z_PROBE_STAGE=S1 tests/z-family-probe.sh "$CARD"` PASS.
- [ ] S1 result, card id, dmesg and GPIO choice recorded.
- [ ] Rollback (§7.1) done; residue checks clean.

**Before promotion**

- [ ] S2: 10 reloads + 5 suspend/resume; PCM0/Master/bit 4 restored each
      time; no stale bit without a card.
- [ ] ZxR smoke/acceptance unchanged; control list byte-identical; bit 8
      still set.
- [ ] SBC and AudioMon suites pass.
- [ ] Only then `z-enable --card zse`; reboot; re-verify bit 4 and PCM0.
- [ ] S3/S4 remain disabled until their own gates run.

**Never in this gate:** edit driver source by hand without the Gate 2
resolution rules; write `z_probe_ready`; add a `0028` id_table entry;
enable PCM capture/optical/DBpro/Direct; drive pin 1; use QEMU as evidence.
