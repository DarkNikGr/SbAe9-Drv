# 02q — combined C6c+C8b rebased over R3+R5 (`1fee56e`)

Status: **apply-checkable, build-checked, statically gated; not runtime-
tested.** This is the 02p combined C6c+C8b patch re-resolved against R5
(`642498d`, `z: rename creative_zxr_* family API to z_*`) on top of R3
(`6fb1b2b`, the data move). Two hunks rejected on R5 context; one new-file
call site needed the R5 name. The C6c/C8b behavior and the 04j/04k/02o/02p
resolutions are preserved. All edits and builds were in detached temporary
worktrees; no source in `/home/darknik/work/zxr-final` was changed, no
QEMU/VM was started, and the rebased `.ko` was not installed or loaded. This
document is the only file written.

While this work ran, the shared checkout advanced from `642498d` through
`5f73811` (`z: update R5 call sites in common/AE`) and then several docs-only
commits to `1fee56e`. **`5f73811` matters:** R5's own commit renamed the
definitions but left `cards/common/creative.h`, `cards/common/pcm.c` and
`cards/ae/ae_fx.c` on the old `creative_zxr_*` names, so bare `642498d` does
not build. `5f73811` is the missing half of R5; the source in `1fee56e` is
identical to `642498d` + that completion. The patch is verified on the
current `1fee56e` tree.

## 1. Result

| Check | Result |
|---|---|
| Base | `1fee56e` (current HEAD; `642498d` R5 + `5f73811` R5 call-site completion + docs) |
| Input | 02p combined patch against `6fb1b2b` (14 files, +522/−219, 1002 lines, 34189 bytes) |
| Patch | one patch, 14 changed files, +522/−219, 1002 lines, 34136 bytes |
| `git apply --check` on `642498d` (bare) and `1fee56e` | **0** |
| `git apply --check --whitespace=error` on both | **0** (includes new `cards/z/z_bringup.c`) |
| `git apply` on `1fee56e` | **0** |
| `make -j4` on `1fee56e` (fresh apply, kernel 7.3.6-200.fc44.x86_64) | **0**, `.ko` linked, no `error:`/`warning:` |
| `make -j4` on unpatched `1fee56e` | **0** (R5 completion builds standalone), srcversion `003B23E99BF496A0A37AFB9` |
| `git diff --check` after apply | **0** |
| `git apply -R --check` on the patched tree | **0** |
| New file `cards/z/z_bringup.c` | 234 lines, ends `}\n`, no trailing whitespace |
| ZxR static acceptance gate | **12/12 PASS** (§5) |
| Z SE S1 contract, static | **17/17 PASS**, pcm0p only, `z_probe_ready` bit 4 (§6) |
| S1 fake-root probe test (`tests/z-family-probe-test.sh`) | **95 PASS, 0 FAIL** |
| `tests/zxr-acceptance.sh --read-only` | **PASS**: 7 PASS / 0 FAIL / 5 SKIP; 88 checks PASS, 4 SKIP |
| Naming audit (`tests/z-family-names.sh`) | 136 offending lines at base, 150 patched (**+14**, expected C6c/C8b additions) |
| Rebased module runtime | **not run**; the read-only run exercised the installed R5 module |

Patch identity:

```text
1002 lines, 34136 bytes
sha256 c9ea8c1591bb46e15a4fa26edabe4a08a9e5903ef07726c3d6934b72fc7163eb
```

The delta from 02p is exactly the R5 rebase: the same 1002 lines, 53 bytes
shorter (R5's shorter names), four text changes:

| Location | 02p | 02q |
|---|---|---|
| `z_bringup.c` added lines ×2 | `creative_zxr_hold_reset(chip)` | `z_hold_reset(chip)` |
| `zxr.h` hunk context | `creative_zxr_xcap_desc` | `z_xcap_desc` |
| `zxr_seq.c` hunk 1 context | comment `creative_zxr_core.c` | comment `zxr_core.c` |
| `zxr_seq.c` hunk header | `... creative_zxr_wake_dbpro_node ...` | `... z_wake_dbpro_node ...` |

No behavior changed.

## 2. Inputs and the conflict surface

- **02p** (`02p-c6c-c8b-over-r3.md`): the 04k combined C6c+C8b patch rebased
  over R3, carrying the 04j §3.2–§4, 04k §3.1–§3.4 and 02o §3.4
  resolutions and the R1/R2/R3 renames.
- **R5** (`642498d`): renames 16 family-facing `creative_zxr_*` symbols to
  `z_*` and keeps the two card-only ones (`creative_zxr_pcm_init`,
  `creative_zxr_optical_shutdown`). The complete R5 also needs `5f73811`,
  which updates the prototypes in `cards/common/creative.h` and the callers
  in `cards/common/pcm.c` / `cards/ae/ae_fx.c`.
- **R5 call-site completion** (`5f73811`): no behavior change; it is the
  other half of the same rename and the reason the tree builds.

Only two 02p hunks reject against R5, both on context that R5 edited; one
added new-file line carries an old symbol name and would compile-fail rather
than reject:

| Path | 02p hunk | R5 cause | Resolution |
|---|---|---|---|
| `cards/z/zxr/zxr.h` | hunk 1, context around the new hook prototypes | `creative_zxr_xcap_desc` became `z_xcap_desc` | update the context line |
| `cards/z/zxr/zxr_seq.c` | hunk 1, change `z_mute_pins` from static | file comment `creative_zxr_core.c` became `zxr_core.c` | update the context line |
| `cards/z/z_bringup.c` | new file, `z_hda_start()` and `z_shutdown()` | `creative_zxr_hold_reset` became `z_hold_reset` | use `z_hold_reset()` (declared `cards/common/creative.h:577`) |

Every other hunk applies cleanly. R5's edits to `z_pcm.c` (lines 393–886)
sit above the patch's single hunk at 900; R5's `z_core.c` edits (lines
384–1147) sit below the five-forward deletion at line 54; R5's `z_seq.c`
edits (lines 454–979) sit above the appended C6c block at 1216. The patch
has no hunk in `z_fx.c`, `zxr_data.c`, `zxr_pcm.c` or `creative.h`.
`zxr_seq.c`'s later hunks (§95 onward) contain no R5-renamed context except
the hunk-header function name, which `git apply` does not match on.

## 3. Resolutions

### 3.1 `zxr.h`: add the hooks next to the R5 `z_xcap_desc` prototype

R5 renamed the one context line. The patch adds its eight hook prototypes
after `zxr_send_dbpro_verbs()`; `z_xcap_desc()` is now the preceding line:

```c
const struct creative_xcap *z_xcap_desc(unsigned int i);
int zxr_send_dbpro_verbs(struct creative_chip *chip);
int zxr_pmr1(struct creative_chip *chip);
int z_mute_pins(struct creative_chip *chip);
int z_setup_output(struct creative_chip *chip, bool speakers);
int zxr_direct_route(struct creative_chip *chip, unsigned int rate);
int zxr_direct_clock(struct creative_chip *chip, bool high_rate);
int z_set_dsp_playback_ref(struct creative_chip *chip, bool on);
int zxr_start_dsp_streams(struct creative_chip *chip);
int z_gpio_command(struct creative_chip *chip, u16 command);
```

`cards/z/zxr/zxr.h:50-59`. No duplicate declaration: `z_hold_reset()` is not
in this header, it is family-wide in `cards/common/creative.h:577`.

### 3.2 `zxr_seq.c`: keep the C6c block under R5's comment

The only rejected hunk was the `static int z_mute_pins` → `int z_mute_pins`
change. R5 had rewritten the two-line file comment to
`// Included by zxr_core.c for its CORB verb helpers.`; the hunk's third
context line is that comment. Re-anchored verbatim at `zxr_seq.c:3-6`; the
rest of the hunk is unchanged. The big deletion (the old
`zxr_pin_configs[]`, `zxr_set_pin_configs()`, `zxr_prepare_codec()`,
`zxr_write_src_clock()`, `zxr_restore_processed_route()` and
`zxr_route_init()`) applied cleanly.

### 3.3 `z_bringup.c`: call the R5 family name

The new file's two reset calls now read:

```c
err = z_hold_reset(chip);
```

at `z_bringup.c:29` (`z_hda_start()`) and `z_bringup.c:228`
(`z_shutdown()`). `z_hold_reset()` is defined at
`cards/z/zxr/zxr_core.c:589` and declared in `cards/common/creative.h:577`,
which `z_bringup.c` includes. This is a pure rename; the reset sequence,
return handling and dmesg text are unchanged.

### 3.4 R5 renames absorbed without behavior change

| R5 rename | Where the rebased tree uses it |
|---|---|
| `creative_zxr_hold_reset` → `z_hold_reset` | `z_bringup.c:29,228`; `z_pcm.c:486`; `zxr_core.c:618,880` |
| `creative_zxr_release_dma` → `z_release_dma` | `zxr_core.c:599` |
| `creative_zxr_wake_dbpro_node` → `z_wake_dbpro_node` | `zxr_core.c`, `zxr_pcm.c`, `cards/common/pcm.c` |
| `creative_zxr_dbpro_ready` → `z_dbpro_ready` | `zxr_core.c`, `cards/common/pcm.c` |
| `creative_zxr_stop_playback` → `z_stop_playback` | `z_core.c`, `z_fx.c` |
| `creative_zxr_bind_playback` → `z_bind_playback` | `z_pcm.c` |
| `creative_zxr_unbind_playback` → `z_unbind_playback` | `z_core.c`, `z_pcm.c` |
| `creative_zxr_recover_capture` → `z_recover_capture` | `z_core.c`, `z_pcm.c` |
| `creative_zxr_prepare_capture` → `z_prepare_capture` | `z_pcm.c` |
| `creative_zxr_prepare_wuh` → `z_prepare_wuh` | `z_pcm.c` |
| `creative_zxr_monitor_sync` → `z_monitor_sync_pcm` | `z_pcm.c` |
| `creative_zxr_bdl_fill` → `z_bdl_fill` | `z_pcm.c`, `cards/common/pcm.c` |
| `creative_zxr_xcap_desc` → `z_xcap_desc` | `zxr_data.c`; `zxr.h` context |
| `creative_zxr_spk_follow` → `z_spk_follow` | `cards/ae/ae_fx.c` |
| `creative_zxr_line_in_prepare` / `_restore` → `z_*` | `cards/common/pcm.c` |

The patch itself introduces only the two old names listed in §1, both now
fixed. Nothing in the added C6c/C8b code references a card-only symbol that
R5 kept or removed.

### 3.5 04j/04k/02o/02p resolutions preserved

| Resolution | State in the rebased tree |
|---|---|
| 04j §3.2 / 04k §3.2 remove five static forwards | done in `z_core.c` (5 declarations removed; `z_restore_processed_route` forward intentionally kept) |
| 04j §3.3 / 04k §3.3 EOF blank-line trim | done; `zxr_seq.c` ends `...192000);\n}\n`, `git diff --check` 0 |
| 04k §3.1 non-static GPIO hook | done, `int z_gpio_command()` at `zxr_core.c:219` |
| 04k §3.4 `z.h` prototypes below the inlines | applied at `z.h:411-415` |
| 04k §8.2 pin-readback comparison bug | preserved; moved helper still compares `zxr_pin_configs[i].cfg` (`z_seq.c:1265`) |
| 04k §8.4 double blank line before `zxr_seq_ops` | preserved (`z_cards.c:36-37`) |
| 02o §3.4 Z SE uses `z_pmr1()`/`z_set_pin_configs()` | preserved; `z_bringup.c` calls the Z route helpers |
| 02p §3.1 ops table before `z_cards[]` | preserved (`z_cards.c:38-47`) |

## 4. Verification

### 4.1 Apply and build

```sh
git worktree add --detach /tmp/opencode/02q/head2 1fee56e
cd /tmp/opencode/02q/head2
git apply --check /tmp/opencode/02q/02q.patch                    # rc 0
git apply --check --whitespace=error /tmp/opencode/02q/02q.patch # rc 0
git apply /tmp/opencode/02q/02q.patch                            # rc 0
make -j4                                                         # rc 0
git diff --check                                                 # rc 0
git apply -R --check /tmp/opencode/02q/02q.patch                 # rc 0
```

`git apply --check` also returns 0 on bare `642498d`; only the build differs,
because `642498d` alone is a half-applied R5:

```text
$ git worktree add --detach /tmp/opencode/02q/verify 642498d
$ git apply /tmp/opencode/02q/02q.patch && make -j4
...
cards/z/z_pcm.c:877: error: implicit declaration of function 'z_bind_playback'
cards/z/z_pcm.c:880: error: implicit declaration of function 'z_prepare_wuh'
cards/z/z_pcm.c:886: error: implicit declaration of function 'z_prepare_capture'
cards/z/zxr/zxr_pcm.c:208: error: implicit declaration of function 'z_wake_dbpro_node'
...
```

15 `error:` lines, 11 distinct renamed symbols (the rest of the list is
`creative_zxr_xcap_desc`, `z_hold_reset`, `z_monitor_sync_pcm`,
`z_recover_capture`, `z_release_dma`, `z_stop_playback`,
`z_unbind_playback`). With `5f73811`'s three-file completion applied first,
the same source builds clean. Do not rebase on `642498d` without the
completion.

Both full builds are fresh worktrees on kernel `7.3.6-200.fc44.x86_64`:
`creative_core.o`, the `cards/common/*` and AE objects,
`snd-hda-codec-creative.o` and the final `.ko` linked, **0** `error:` and
**0** `warning:`.

The new `cards/z/z_bringup.c` is 234 lines, ends `}\n`, and has no trailing
whitespace (`--whitespace=error` plus a direct scan).

### 4.2 Built module identities

```text
patched 1fee56e:  version 0.14.0-zxr, srcversion 02CE353EDAA45DF868447AD
unpatched base:   version 0.14.0-zxr, srcversion 003B23E99BF496A0A37AFB9
installed module:                  srcversion 003B23E99BF496A0A37AFB9
```

`modinfo -p` still shows `z_probe_ready` with
`BIT: Z=1, Zx=2, Z SE=4, ZxR=8`, plus `z_family`, `z_hw_stage`,
`z_pin1_verified` and `type_verbs`. The C6c/C8b entry points and the R5
names are present in the linked object:

```text
T z_bringup_minimal       T z_hda_start
T z_identify_codec        T z_master_controls_add
T z_shutdown              T z_gpio_command
T z_mute_pins             T z_set_dsp_playback_ref
T z_setup_output          T zxr_direct_clock
T zxr_direct_route        T zxr_pmr1
T z_hold_reset            T zxr_start_dsp_streams
t zxr_set_pin_configs     r zxr_seq_ops
```

This proves the code is in the build; it does not prove a Z SE binds.

### 4.3 Naming audit

`tests/z-family-names.sh` (the `1fee56e` version, which no longer exempts a
`creative_zxr_*` prefix in family files):

| Tree | Files | Offending lines |
|---|---|---|
| `1fee56e` (before) | 9 | **136** |
| patched | 10 | **150** |

Delta **+14**, all C6c/C8b additions:

| File | Delta | Cause |
|---|---|---|
| `cards/z/z_bringup.c` | +2 | 2 × `ZXR_DAC` (new file) |
| `cards/z/z_cards.c` | +6 | `zxr_seq_ops` initializer/hook table |
| `cards/z/z_core.c` | −2 | two removed `zxr_direct_*` forwards |
| `cards/z/z_seq.c` | +8 | moved `zxr_pin_configs`/`zxr_set_pin_configs`/`zxr_write_src_clock`/`zxr_route_init` lines |

02p reported +16 because its new file also carried two
`creative_zxr_hold_reset` lines; R5 renamed them, so +14 is the correct new
delta. The audit is FAIL at the base and remains an R4/R5 backlog, not an
apply/build failure. R4 must include the new `z_bringup.c`.

## 5. ZxR acceptance gate

### 5.1 Static invariants (12/12 PASS)

Checked in `/tmp/opencode/02q/head2`:

| # | Invariant | Evidence |
|---|---|---|
| 1 | `creative_board_zxr.ops` still contains only `.pcm_init` | `cards/z/zxr/zxr_core.c:888-890` |
| 2 | Only the ZxR descriptor sets `.seq_ops`; Z/Zx/Z SE stay NULL | `cards/z/z_cards.c:67`; exactly one `.seq_ops =` |
| 3 | The Z SE row is a `Z_PROFILE_ROW` and carries no `seq_ops` | `cards/z/z_cards.c:60-61` |
| 4 | `0028` is not in `creative_pci_tbl[]` | `creative_core.c:284-295` (AE-9, AE-7, `0033` only) |
| 5 | AE stream base/tag is gated on `CREATIVE_FAMILY_AE`; Z/ZxR skip it | `cards/common/pcm.c:3843` |
| 6 | Speaker-follow work still requires `creative_is_zxr()` | `cards/z/z_pcm.c:903-905` |
| 7 | `z_fw_tag()` returns `ZxR` for `Z_CARD_ZXR` and `Z SE` for Z SE | `cards/z/z_dsp.c:30-39` |
| 8 | ZxR call order: `z_prepare_codec()` then `zxr_route_init()` | `cards/z/zxr/zxr_core.c:717,732` |
| 9 | `zxr_seq_ops` has all 8 hooks and they resolve | `cards/z/z_cards.c:38-47`; all 8 symbols `T` in the `.o` |
| 10 | `zxr_ops` has no `bringup`/`shutdown`, so `creative_has_op()` is false | `cards/z/zxr/zxr_core.c:888-890` |
| 11 | `z_bringup_minimal()` is called only from `zse.c` | `cards/z/zse/zse.c:20`; no other caller |
| 12 | `z_shutdown()` is called only from `zse.c` | `cards/z/zse/zse.c:35`; no other caller |

Consequences:

- Every C8b root branch (`creative_has_op(chip, shutdown/bringup)`) is
  false for a ZxR (`zxr_ops` has neither field), so
  `creative_win_shutdown()`, `creative_shutdown()`, `creative_suspend()`
  and `creative_resume_work()` fall through to the existing
  `zxr_shutdown()` / `zxr_bringup()` paths.
- `z_probe_ready` gains bit 8 on a ZxR probe (`BIT(Z_CARD_ZXR)`), the
  documented ZxR bit; no control-flow effect.
- No Z/Zx/Z SE descriptor gets the hook table; their `seq_ops` remains
  NULL, so the C6c sequence is still ZxR-only.

### 5.2 Read-only acceptance run

`tests/zxr-acceptance.sh --read-only` in `head2`:

```text
Steps:  7 PASS, 0 FAIL, 5 SKIP  (12 steps)
Checks: 88 PASS, 0 FAIL, 4 SKIP
RESULT: PASS
```

This exercised the test harness and the **installed** module
(`srcversion 003B23E99BF496A0A37AFB9`, i.e. the unpatched R5 build), not the
rebased build (`02CE353EDAA45DF868447AD`). It is a rig/baseline check only.
The machine has a ZxR (`/proc/asound/cards` id `ZxR`, driver `SB-ZxR`,
`z_probe_ready` = 8) and an AE-9; neither was reloaded or reconfigured.

### 5.3 Hardware gate still to run

After installing the rebased module on the ZxR machine:

```sh
make -j4
sudo make -C /lib/modules/$(uname -r)/build M=$PWD modules_install
sudo modprobe -r snd-hda-codec-creative 2>/dev/null
sudo modprobe snd-hda-codec-creative
tests/zxr-acceptance.sh --with-hardware --release-pipewire
cd ../sbc && python3 -m unittest discover -s tests -q
cd ../audiomon && python3 -m unittest discover -s tests -q
```

Expected: ZxR PCM map 0/1/2/3/4/5/6 unchanged, names/controls unchanged,
288 PASS baseline (SBC 612, AudioMon 149 per `04i` §9), DBpro/optical/WUH
unchanged, and the 01l §3 dmesg contract unchanged (`Z: codec-type ZxR, 20
dwords`, `ZxR: main codec confirmed`, `ZxR: DSP ready`, `ZxR: PMR1 ...`).

## 6. Z SE S1 contract

Static findings, not a hardware result. 17/17 checks pass in the patched
tree, and the fake-root probe test passes 95/95.

### 6.1 pcm0p only

1. `zse_pcm_init()` calls `z_pcm_init_base()`
   (`cards/z/zse/zse.c:23-26`).
2. The Z default profile has `pcm0_capture = false`
   (`cards/z/z_pcm.c:26`).
3. `z_pcm_init_base()` contains exactly one `snd_pcm_new()` (device 0)
   (`cards/z/z_pcm.c:1034`).
4. That call passes playback substreams `1`.
5. It passes capture substreams `p->pcm0_capture ? 1 : 0`, i.e. `0`.
6. The Z SE path never calls `z_wuh_pcm_init()`
   (only `cards/z/zxr/zxr_pcm.c:141`).
7. The Z SE path never calls `zxr_optical_pcm_init()`
   (only `cards/z/zxr/zxr_pcm.c:142`).

Therefore `pcm0p` exists; `pcm0c` does **not**; PCM 1/2/3/4/5/6 are
absent. The speaker-follow job is ZxR-only (§5.1), so Z SE queues no
delayed AE/ZxR speaker work.

### 6.2 Controls

8. `zse_controls_add()` calls `z_master_controls_add()`
   (`cards/z/zse/zse.c:28-31`).
9. That adds exactly `z_master_volume` and `z_master_switch`
   (`cards/z/z_bringup.c:200-211`).
10. The common probe adds the read-only `Card Model` before
    `snd_card_register()` (`creative_core.c:3308,4201-4213`).

Expected `amixer scontrols`: `Master Playback Volume`, `Master Playback
Switch`, `Card Model`. Volume range 0..90, default 54 (−36 dB),
mute/unmute reads back; `aplay -D "plughw:$CARD,0" -f S16_LE -r 48000
-c 2 -d 2 /dev/zero` runs.

### 6.3 `z_probe_ready` bit 4

11. `enum z_card_id` is `Z=0, Zx=1, Z SE=2, ZxR=3`
    (`cards/z/z.h:55-60`).
12. `BIT(Z_CARD_ZSE)` is therefore **4**.
13. The module parameter description names it:
    `BIT: Z=1, Zx=2, Z SE=4, ZxR=8` (`creative_core.c:95`).
14. The bit is set only after `snd_card_register()` succeeds
    (`creative_core.c:4209,4216-4217`).
15. A failed bring-up, wrong codec, missing `ctefx.bin`, PCM failure or
    control failure on a fresh module load leaves bit 4 clear (all failure
    paths `goto err_card` before the `WRITE_ONCE`).
16. `scripts/z/z-enable` agrees: `card_bit zse` is 2 and it tests
    `val & (1 << bit)` (`scripts/z/z-enable:175-180,195`).
17. The S1 dmesg contract strings are present (§6.4).

```sh
cat /sys/module/snd_hda_codec_creative/parameters/z_probe_ready
# 4        (12 if a ZxR bit 8 is set in the same module load)
```

The committed S1 checker enforces this: `tests/z-family-probe.sh` requires
`pcm0p`, forbids `pcm0c`, accepts `z_probe_ready` 4 or 12, and fails 0/1/8.
`tests/z-family-probe-test.sh` (fake root, no hardware) reports **95 PASS,
0 FAIL** on the patched tree.

### 6.4 dmesg strings (present in the rebased source)

```text
Sound Blaster Z SE detected: first-probe opt-in enabled
Z SE: GCAP 0x...., STATESTS 0x...., output SD base 0x...
Z: codec-type Zx, 37 dwords
Z SE: main codec confirmed (SSID 0x11020028)
Z SE: DSP ready (ctefx.bin, 0x40004 = 1)
Z SE: PCM 0 path ready (stage 2)
IRQ ... registered
Z SE: first-probe card registered (no debugfs yet)
```

Sources: `Z SE: GCAP`/`main codec confirmed`/`PCM 0 path ready` in
`cards/z/z_bringup.c:47,79,194`; the codec-type line in
`cards/z/z_seq.c:350` (SSID `0x11020028` selects the 37-dword Zx table);
`DSP ready` via `z_fw_tag()` = `Z SE` in `cards/z/z_dsp.c:107`; the last
line in `creative_core.c:4225`; the opt-in line in `creative_core.c:346`.

### 6.5 Loading

```sh
sudo modprobe -r snd-hda-codec-creative
sudo modprobe snd-hda-codec-creative z_family=1 z_hw_stage=2
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
echo snd-hda-codec-creative | sudo tee /sys/bus/pci/devices/$BDF/driver_override
echo $BDF | sudo tee /sys/bus/pci/drivers_probe
```

Do not set `pcm0_capture = true` to satisfy the old pcm0c expectation.
The S1 gate is `pcm0p` only.

## 7. Rollback

In the integration worktree:

```sh
git apply -R /tmp/opencode/02q/02q.patch
make -j4
```

or discard the worktree / reset to the base:

```sh
git reset --hard 1fee56e
make -j4
```

`git apply -R --check` returns 0. Card rollback (only if the module was
installed and the Z SE override was used):

```sh
sudo modprobe -r snd-hda-codec-creative
BDF=$(lspci -D -d 1102:0012 | awk '$3 ~ /0028/ {print $1; exit}')
sudo sh -c "echo '' > /sys/bus/pci/devices/$BDF/driver_override"
sudo sh -c "echo $BDF > /sys/bus/pci/drivers_probe"
```

No persistent state, firmware deletion or mixer-state change. A wedged
DSP after a failed bring-up may still need a power-cycle.

## 8. Remaining unknowns / risks

1. **Z SE hardware path (unchanged from 04i §11).** The top risk remains
   `z_select_output()` driving pins 7/4/1 through `z_gpio_command()` (BAR2
   vendor GPIO) while `z_gpio_z[]` marks most Z pins as path 0 (standard
   NID-1 GPIO). If the Z SE uses standard GPIO, S1 will be silent. Also
   open: post-reset pin `0x11` enable, the unmeasured Z PLL byte, the
   reused ZxR codec flags, Master DAC NIDs, CORB ring order, IRQ tracking
   (`chip->z.irq_registered` is not set for Z SE), and no capture.
2. **C6c pin-readback table is still duplicated by R3.** The moved
   `zxr_set_pin_configs()` in `z_seq.c` writes `z_card(chip)->pincfg`
   (R3's `zxr_pincfgs[]` in `zxr_data.c`) but compares readback against
   its own `zxr_pin_configs[i].cfg` (`z_seq.c:1265`). The values are
   currently identical, so the ZxR gate is unaffected and Z SE uses the
   separate Z route helper. This preserved 04k §8.2 bug is a maintenance
   trap: a future edit to `zxr_data.c` will silently desync the
   comparison. Fix to `d->pincfg[i].cfg` and drop the local table before
   reusing this helper for Z/Zx.
3. **Naming-audit regression (+14, expected R4/R5 backlog).**
   `tests/z-family-names.sh` reports 136 at `1fee56e` and 150 on the
   rebased tree. R4 must include `z_bringup.c` and decide whether
   `ZXR_DAC` is a family or card name.
4. **Cosmetic double blank line.** The C6c `z_cards.c` placement leaves
   two blank lines between the `Z_PROFILE_ROW` macro and
   `zxr_seq_ops`; `git diff --check` does not flag it and it was preserved
   from 04k.
5. **`z_probe_ready` is set-only in this patch.** There is no clear of bit
   4 at the start of a Z SE probe (that is C8c/05s); a failed re-probe
   after a successful probe in the same module load can leave a stale bit
   set. `modprobe -r` resets the parameter, and the first probe path is
   unaffected.
6. **No runtime evidence for the rebased module.** Nothing here was
   installed or loaded; S1/S2, the ZxR hardware acceptance suite and the
   SBC/AudioMon unit suites remain the real gates. The `--read-only`
   PASS in §5.2 was the installed R5 module
   (`003B23E99BF496A0A37AFB9`), not this build
   (`02CE353EDAA45DF868447AD`).
7. **Stale comments / skeleton prose.** `cards/z/zse/zse.c:5-7` still says
   "Build-only skeleton ... return -EOPNOTSUPP until C5-C8" even though
   every stub now calls the real helper, and `z_core.c` /
   `z_seq.c` comments still name pre-R2 functions. Non-functional; left
   untouched to keep the patch mechanical.
8. **The ops table is in a different file from its data.** `zxr_seq_ops`
   is in `z_cards.c` while its `zxr_seq_hw` lives in `zxr_data.c`. That
   matches R3's "data in the card folder, descriptor ops in the family
   table" split, but a later R4 hook-registry move must update both files.
9. **R5 was committed in two halves.** `642498d` renames the definitions,
   `5f73811` updates the prototypes/callers. The rebased patch applies to
   either, but bare `642498d` fails to build with 15 implicit-declaration
   errors. Rebase on `1fee56e` (or `642498d` + `5f73811`), not on bare
   `642498d`.
10. **R3/R5's own audit target is 136, not 0.** R5 reduced the backlog
    from 165 to 136 but did not clear it. The +14 from C6c/C8b is expected;
    the remaining 136 at the base still need the R4 cleanup, including
    family references to `zxr_fx_profile`/`zxr_pcm_profile` in `z.h`.
11. **Keep the rebase patches separate.** 02n is C6c+C8b over R2, 02o over
    R1+R2, 02p over R3, 02q over R3+R5. Running 02p against an R5 tree
    produces the two rejects documented here; running 02q against a pre-R5
    tree will leave the old names and the new file will not compile.
12. **Shared checkout keeps advancing.** HEAD moved
    `642498d` → `5f73811` → … → `1fee56e` during this work, and the
    R5-installed module now matches the base build. If HEAD moves again,
    re-check `git diff 1fee56e HEAD -- cards creative_core.c scripts` is
    empty before reusing the build result.

## 9. Apply the patch

Extract the fenced `diff` block from this file:

```sh
python3 - <<'EOF'
import pathlib, re
s = pathlib.Path("docs/dev/reverse/02q-c6c-c8b-over-r3r5.md").read_text()
m = re.search(r"^```diff\n(diff --git .*?)^```$", s, re.S | re.M)
assert m, "patch block not found"
pathlib.Path("/tmp/02q-c6c-c8b-over-r3r5.patch").write_text(m.group(1))
EOF

git worktree add --detach /tmp/02q-c6c-c8b 1fee56e
cd /tmp/02q-c6c-c8b
git apply --check /tmp/02q-c6c-c8b-over-r3r5.patch
git apply /tmp/02q-c6c-c8b-over-r3r5.patch
make -j4
git diff --check
```

Do not use bare `642498d` as the build base; see risk 9.

## 10. Combined patch

```diff
diff --git a/cards/common/pcm.c b/cards/common/pcm.c
index bec1631..4eb26d9 100644
--- a/cards/common/pcm.c
+++ b/cards/common/pcm.c
@@ -3840,7 +3840,7 @@ int creative_pcm_init(struct creative_chip *chip)
 	struct snd_pcm *pcm;
 	int ret;
 
-	if (!creative_is_zxr(chip)) {
+	if (chip->board->family == CREATIVE_FAMILY_AE) {
 		chip->playback_stream_tag = CREATIVE_PCM_STREAM_TAG;
 		chip->playback_stream_base = CREATIVE_PCM_STREAM_BASE;
 	}
diff --git a/cards/z/z.h b/cards/z/z.h
index 6621c64..1271449 100644
--- a/cards/z/z.h
+++ b/cards/z/z.h
@@ -323,6 +323,9 @@ struct z_seq_ops {
 	int (*setup_output)(struct creative_chip *chip, bool speakers);
 	int (*direct_route)(struct creative_chip *chip, unsigned int rate);
 	int (*set_dsp_ref)(struct creative_chip *chip, bool on);
+	int (*direct_clock)(struct creative_chip *chip, bool high_rate);
+	int (*start_streams)(struct creative_chip *chip);
+	int (*gpio_command)(struct creative_chip *chip, u16 command);
 	int (*dbpro_prepare)(struct creative_chip *chip);
 	int (*line_in_prepare)(struct creative_chip *chip);
 	void (*line_in_restore)(struct creative_chip *chip);
@@ -402,8 +405,14 @@ static inline u8 z_stream_hw(const struct creative_chip *chip,
 
 	return hw ? hw->streams[stream] : 0xff;
 }
+
 int z_pcm_init_base(struct creative_chip *chip);
 const struct z_pcm_profile *z_pcm_profile(const struct creative_chip *chip);
+int z_hda_start(struct creative_chip *chip);
+int z_identify_codec(struct creative_chip *chip, u32 ssid, const char *tag);
+int z_bringup_minimal(struct creative_chip *chip);
+int z_master_controls_add(struct creative_chip *chip);
+int z_shutdown(struct creative_chip *chip);
 const struct creative_xcap *z_pcm_xcap_desc(const struct creative_chip *chip,
 					    unsigned int i);
 unsigned int z_pcm_xcap_idx_for_device(const struct creative_chip *chip,
diff --git a/cards/z/z_bringup.c b/cards/z/z_bringup.c
new file mode 100644
index 0000000..8511995
--- /dev/null
+++ b/cards/z/z_bringup.c
@@ -0,0 +1,234 @@
+// SPDX-License-Identifier: GPL-2.0-or-later
+// Z-family first-probe bring-up and minimal controls.
+//
+// Included after z_route.c, so it can use the C7a transports/controls in
+// z_core.c, the C6 sequence in z_seq.c/zxr_seq.c, and the Z route helpers.
+// The Z SE path deliberately stops after PCM 0: no Direct, capture, DBpro,
+// optical, InFX/OutFX, Output Select, speaker setup or 600 ohm.
+
+#include <linux/bitfield.h>
+#include <linux/delay.h>
+#include <sound/hda_verbs.h>
+#include "ca0132_regs.h"
+#include "creative.h"
+
+/* The 37-dword Zx table is selected when card_verbs is NULL. */
+int z_hda_start(struct creative_chip *chip)
+{
+	u16 gcap = creative_hda_readw(chip, AZX_REG_GCAP);
+	unsigned int inputs = FIELD_GET(AZX_GCAP_ISS, gcap);
+	u16 statests;
+	int err;
+
+	if (gcap == U16_MAX || !FIELD_GET(AZX_GCAP_OSS, gcap) || !inputs)
+		return -ENODEV;
+	chip->playback_stream_base = 0x80 + 0x20 * inputs;
+	chip->playback_stream_tag = 1;
+
+	creative_hda_writel(chip, AZX_REG_INTCTL, 0);
+	err = z_hold_reset(chip);
+	if (err)
+		return err;
+	chip->z.in_reset = false;
+	err = creative_hw_reset(chip);
+	if (err)
+		return err;
+
+	/* Accept DSP reply announcements before starting the CORB and RIRB. */
+	creative_hda_writel(chip, AZX_REG_GCTL, AZX_GCTL_RESET | AZX_GCTL_UNSOL);
+	chip->unsol_parked = false;
+	msleep(CREATIVE_CODEC_PROBE_DELAY_MS);
+	statests = creative_hda_readw(chip, AZX_REG_STATESTS);
+	if (statests == U16_MAX)
+		return -ENODEV;
+	chip->codec_mask = statests & 0x0f;
+	creative_hda_writew(chip, AZX_REG_STATESTS, chip->codec_mask);
+	dev_info(chip->dev,
+		 "Z SE: GCAP %#06x, STATESTS %#06x, output SD base %#x\n",
+		 gcap, statests, chip->playback_stream_base);
+	pci_set_master(chip->pci);
+
+	err = z_send_type_verbs(chip, NULL, 0);
+	if (err) {
+		dev_err(chip->dev, "Z SE: codec-type init failed (%d)\n", err);
+		return err;
+	}
+	return creative_corb_init(chip);
+}
+
+int z_identify_codec(struct creative_chip *chip, u32 ssid, const char *tag)
+{
+	u32 got = 0;
+	int err;
+
+	err = z_codec_id(chip, Z_MAIN_CAD, &got);
+	if (err || got != ssid) {
+		const char *name = creative_codec_name(got);
+
+		if (name)
+			dev_err(chip->dev,
+				"%s: detected %s (codec SSID %#010x): not supported by this driver yet\n",
+				tag, name, got);
+		else
+			dev_err(chip->dev, "%s: main codec rejected (SSID %#010x)\n",
+				tag, got);
+		return err ?: -ENODEV;
+	}
+	chip->codec_ok_mask = BIT(Z_MAIN_CAD);
+	chip->z.codec_valid = true;
+	dev_info(chip->dev, "%s: main codec confirmed (SSID %#010x)\n",
+		 tag, got);
+	return 0;
+}
+
+/*
+ * The Z Windows sequence is the common codec init with the Z route helpers
+ * substituted for the ZxR BAR2/pin/mic blocks. The ZxR codec flags are used
+ * verbatim because the 0075 INF sets the same global PortA10KOhmLoad=1 and
+ * no PortD key. The Z PLL byte remains unmeasured: z_set_clocks() writes
+ * the ZxR byte, so a hardware trace may still replace it.
+ */
+static int z_prepare_codec_minimal(struct creative_chip *chip)
+{
+	static const u8 flags[] = {
+		0x80 | CONTROL_FLAG_DSP_96KHZ, 0x80 | CONTROL_FLAG_DAC_96KHZ,
+		0x80 | CONTROL_FLAG_ADC_B_96KHZ, 0x80 | CONTROL_FLAG_ADC_C_96KHZ,
+		0x80 | CONTROL_FLAG_SRC_RATE_96KHZ, CONTROL_FLAG_IDLE_ENABLE,
+		CONTROL_FLAG_SPDIF2OUT,
+		0x80 | CONTROL_FLAG_PORT_A_10KOHM_LOAD,
+	};
+	unsigned int i;
+	int err;
+
+	err = z_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET,
+			    CONTROL_FLAG_IDLE_ENABLE);
+	err = err ?: z_pre_dsp(chip);
+	/* NID 1 is the audio function group; Z_MAIN_CAD is the codec address. */
+	err = err ?: z_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
+	err = err ?: z_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
+	err = err ?: z_write(chip, 1, AC_VERB_SET_POWER_STATE, AC_PWRST_D0);
+	err = err ?: z_pmr1(chip);
+	err = err ?: z_set_pin_configs(chip);
+	z_bar2_init(chip);
+	for (i = 0; i < ARRAY_SIZE(flags); i++) {
+		err = err ?: z_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET,
+					   flags[i]);
+	}
+	err = err ?: z_chip_verb(chip, VENDOR_CHIPIO_CT_EXTENSIONS_ENABLE, 1);
+	err = err ?: z_write(chip, ZXR_DAC, 0x797, 0);
+	err = err ?: z_write(chip, ZXR_DAC, 0x798, 0);
+	err = err ?: z_pll(chip, 0x49, 0x88);
+	err = err ?: z_init_verbs(chip);
+	/* 03b §8: Windows writes all four 0x1890xx words, not just 0/0xc. */
+	err = err ?: creative_dsp_chipio_write(chip, 0x189004, 0x1f100);
+	err = err ?: creative_dsp_chipio_write(chip, 0x189008, 0x1f100);
+	return err ?: z_set_clocks(chip);
+}
+
+int z_bringup_minimal(struct creative_chip *chip)
+{
+	int err, vol_err;
+
+	mutex_lock(&chip->z.mutex);
+	if (!chip->card) {
+		chip->z.volume[0] = Z_VOLUME_DEFAULT;
+		chip->z.volume[1] = Z_VOLUME_DEFAULT;
+		chip->z.muted = false;
+	}
+	chip->z.codec_valid = false;
+	chip->z.streams_touched = false;
+	chip->z.output_valid = false;
+	chip->z.output = Z_OUTPUT_SPEAKERS;
+	chip->z.playback_nid = 0;
+	chip->z.processed_route_ready = false;
+	chip->z.src_clock = 0;
+	chip->z.wuh_pin_touched = false;
+	chip->z.dsp_playback_ref = Z_DSP_REF_ABSENT;
+	chip->z.mic_needs_setup = false;
+	chip->card_hung = false;
+	chip->card_gone = false;
+	chip->corb_to_run = 0;
+	chip->codec_ok_mask = 0;
+	WRITE_ONCE(chip->pb_format, 0);
+	WRITE_ONCE(chip->cap_format, 0);
+	WRITE_ONCE(chip->z.wuh_format, 0);
+	WRITE_ONCE(chip->dsp_done, 0);
+	creative_dsp_chipio_addr_invalidate();
+
+	err = z_hda_start(chip);
+	if (err) {
+		dev_err(chip->dev, "Z SE: HDA/codec probe failed (%d)\n", err);
+		goto out;
+	}
+	err = z_identify_codec(chip, 0x11020028, "Z SE");
+	if (err)
+		goto out;
+	err = z_prepare_codec_minimal(chip);
+	if (err) {
+		dev_err(chip->dev, "Z SE: codec setup failed (%d)\n", err);
+		goto out;
+	}
+	err = z_load_firmware(chip);
+	if (err)
+		goto out;
+
+	err = z_select_output(chip, true);
+	if (err) {
+		dev_err(chip->dev, "Z SE: output switch failed (%d)\n", err);
+		goto out;
+	}
+	if (z_hw_stage >= 2) {
+		chip->z.output = Z_OUTPUT_SPEAKERS;
+		chip->z.output_valid = true;
+	} else {
+		dev_warn(chip->dev,
+			 "Z SE: z_hw_stage=%d, output route not applied; PCM 0 prepare will fail\n",
+			 z_hw_stage);
+	}
+	vol_err = z_set_volume(chip, chip->z.volume);
+	if (vol_err)
+		dev_warn(chip->dev, "Z SE: master volume default not applied (%d)\n",
+			 vol_err);
+	WRITE_ONCE(chip->dsp_done, 1);
+	WRITE_ONCE(chip->suspended, false);
+	dev_info(chip->dev, "Z SE: PCM 0 path ready (stage %d)\n", z_hw_stage);
+out:
+	mutex_unlock(&chip->z.mutex);
+	return err;
+}
+
+int z_master_controls_add(struct creative_chip *chip)
+{
+	int err;
+
+	err = snd_ctl_add(chip->card,
+			  snd_ctl_new1(&z_master_volume, chip));
+	if (err < 0)
+		return err;
+	return snd_ctl_add(chip->card,
+			   snd_ctl_new1(&z_master_switch, chip));
+}
+
+int z_shutdown(struct creative_chip *chip)
+{
+	unsigned int i;
+	int err = 0;
+
+	if (chip->card) {
+		for (i = 0; i < chip->npcms; i++)
+			snd_pcm_suspend_all(chip->pcms[i]);
+	}
+	mutex_lock(&chip->z.mutex);
+	WRITE_ONCE(chip->dsp_done, 0);
+	chip->z.output_valid = false;
+	chip->z.codec_valid = false;
+	creative_irq_hands_off(chip);
+	if (chip->corb_buf)
+		creative_corb_free(chip);
+	err = z_hold_reset(chip);
+	pci_clear_master(chip->pci);
+	dev_info(chip->dev, "Z SE: shutdown, bus mastering disabled%s\n",
+		 err ? " (controller reset timed out)" : "");
+	mutex_unlock(&chip->z.mutex);
+	return err;
+}
diff --git a/cards/z/z_cards.c b/cards/z/z_cards.c
index 1b227dc..e764f36 100644
--- a/cards/z/z_cards.c
+++ b/cards/z/z_cards.c
@@ -35,6 +35,17 @@
 }
 
 
+static const struct z_seq_ops zxr_seq_ops = {
+	.pmr1 = zxr_pmr1,
+	.mute_pins = z_mute_pins,
+	.setup_output = z_setup_output,
+	.direct_route = zxr_direct_route,
+	.direct_clock = zxr_direct_clock,
+	.set_dsp_ref = z_set_dsp_playback_ref,
+	.start_streams = zxr_start_dsp_streams,
+	.gpio_command = z_gpio_command,
+};
+
 const struct z_card_desc z_cards[] = {
 	/* Sound Blaster Z: three PCI/codec subsystem pairs, one board. */
 	Z_PROFILE_ROW(Z_CARD_Z,   0x0023, 0x11020023, "Sound Blaster Z",
@@ -53,6 +64,7 @@ const struct z_card_desc z_cards[] = {
 	  .z_caps = Z_ZXR_Z_CAPS,
 	  .fx = &zxr_fx_profile,
 	  .pcm = &zxr_pcm_profile, .seq_hw = &zxr_seq_hw,
+	  .seq_ops = &zxr_seq_ops,
 	  .pincfg = zxr_pincfgs, .pincfg_count = ARRAY_SIZE(zxr_pincfgs),
 	  .gpio = NULL, .optical = &zxr_optical,
 	  .out_pins = { 2, 3, 5 }, .out_spk = { 1, 1, 0 },
diff --git a/cards/z/z_core.c b/cards/z/z_core.c
index 555f239..0a6c60d 100644
--- a/cards/z/z_core.c
+++ b/cards/z/z_core.c
@@ -54,17 +54,12 @@ static int z_set_output_pin(struct creative_chip *chip, u8 nid, u16 mode);
 static int z_scp(struct creative_chip *chip, u8 module, u8 request, u32 value);
 static int z_monitor_apply(struct creative_chip *chip, bool requested);
 static void z_monitor_sync(struct creative_chip *chip);
-static int z_mute_pins(struct creative_chip *chip);
 static int z_stop_playback_route(struct creative_chip *chip);
-static int z_set_dsp_playback_ref(struct creative_chip *chip, bool on);
 static int z_restore_processed_route(struct creative_chip *chip);
-static int z_setup_output(struct creative_chip *chip, bool speakers);
 static int zxr_select_acm_hp(struct creative_chip *chip);
 static int zxr_select_rca(struct creative_chip *chip);
 static int zxr_enable_acm_hp_pins(struct creative_chip *chip);
 static int zxr_enable_rca_pins(struct creative_chip *chip);
-static int zxr_direct_clock(struct creative_chip *chip, bool high_rate);
-static int zxr_direct_route(struct creative_chip *chip, unsigned int rate);
 static int z_wake_node(struct creative_chip *chip, u8 nid, bool *stayed_asleep);
 static bool z_power_is_d0(u32 state);
 static int z_set_mic_boost(struct creative_chip *chip, u8 boost);
diff --git a/cards/z/z_dsp.c b/cards/z/z_dsp.c
index 4955dfb..273a7f0 100644
--- a/cards/z/z_dsp.c
+++ b/cards/z/z_dsp.c
@@ -31,7 +31,11 @@ static const char *z_fw_tag(struct creative_chip *chip)
 {
 	const struct z_card_desc *d = z_card(chip);
 
-	return d && d->id == Z_CARD_ZXR ? "ZxR" : "Z-family";
+	if (d && d->id == Z_CARD_ZXR)
+		return "ZxR";
+	if (d && d->id == Z_CARD_ZSE)
+		return "Z SE";
+	return "Z-family";
 }
 
 /*
diff --git a/cards/z/z_family.c b/cards/z/z_family.c
index f2989ef..72a7e90 100644
--- a/cards/z/z_family.c
+++ b/cards/z/z_family.c
@@ -9,3 +9,4 @@
 #include "z_core.c"
 #include "zxr/zxr_core.c"
 #include "z/z_route.c"
+#include "z_bringup.c"
diff --git a/cards/z/z_pcm.c b/cards/z/z_pcm.c
index b324ee6..9a4710e 100644
--- a/cards/z/z_pcm.c
+++ b/cards/z/z_pcm.c
@@ -900,7 +900,8 @@ static int z_pcm_prepare(struct snd_pcm_substream *substream)
 	 * as on the AE-9: PipeWire probes profiles at login, so a short-lived
 	 * 6-channel open must not flip the DSP.
 	 */
-	if (!err && path == Z_PCM_PLAYBACK && chip->z.output != Z_OUTPUT_DIRECT) {
+	if (!err && path == Z_PCM_PLAYBACK && chip->z.output != Z_OUTPUT_DIRECT &&
+	    creative_is_zxr(chip)) {
 		chip->spk_follow_ch = runtime->channels;
 		mod_delayed_work(chip->wq, &chip->spk_follow_work,
 				 msecs_to_jiffies(1500));
diff --git a/cards/z/z_seq.c b/cards/z/z_seq.c
index f5abb5c..4203490 100644
--- a/cards/z/z_seq.c
+++ b/cards/z/z_seq.c
@@ -1216,4 +1216,217 @@ static int z_processed_route(struct creative_chip *chip)
 	return err;
 }
 
+static const struct {
+	u8 nid;
+	u32 cfg;
+} zxr_pin_configs[] = {
+	{ 0x0b, 0x01047110 },	/* Port G: line out, RCA (front L/R) */
+	{ 0x0c, 0x414510f0 },	/* S/PDIF out 1: no physical connection */
+	{ 0x0d, 0x014510f0 },	/* digital out: optical */
+	{ 0x0e, 0x41c520f0 },	/* S/PDIF in: no physical connection */
+	{ 0x0f, 0x0122711f },	/* Port A: rear headphone */
+	{ 0x10, 0x01017111 },	/* Port D: center/LFE or front-panel HP */
+	{ 0x11, 0x01017114 },	/* Port B: line/mic in 2 or rear L/R */
+	{ 0x12, 0x01a271f0 },	/* Port C: line in 1 */
+	{ 0x13, 0x908700f0 },	/* What U Hear in */
+};
+
+static int zxr_set_pin_configs(struct creative_chip *chip)
+{
+	const struct z_card_desc *d = z_card(chip);
+	const struct z_seq_hw *hw = z_seq_hw(chip);
+	unsigned int i, byte;
+	u32 cfg, got;
+	int err;
+
+	if (!d || !hw)
+		return -ENODEV;
+	for (i = 0; i < d->pincfg_count; i++) {
+		cfg = d->pincfg[i].cfg;
+		for (byte = 0; byte < 4; byte++, cfg >>= 8) {
+			err = z_write(chip, d->pincfg[i].nid,
+					AC_VERB_SET_CONFIG_DEFAULT_BYTES_0 + byte,
+					cfg & 0xff);
+			if (err)
+				return err;
+		}
+	}
+
+	/* Read back, as mainline's set_pincfg() does; a mismatch is a
+	 * diagnostic, not a reason to abort bring-up.
+	 */
+	for (i = 0; i < d->pincfg_count; i++) {
+		err = z_read(chip, hw->main_cad, d->pincfg[i].nid,
+			       AC_VERB_GET_CONFIG_DEFAULT, 0, &got);
+		if (err) {
+			dev_warn(chip->dev,
+				 "ZxR: pin 0x%02x config default read failed (%d)\n",
+				 d->pincfg[i].nid, err);
+		} else if (got != zxr_pin_configs[i].cfg) {
+			dev_warn(chip->dev,
+				 "ZxR: pin 0x%02x config default %#010x, expected %#010x\n",
+				 d->pincfg[i].nid, got,
+				 d->pincfg[i].cfg);
+		}
+	}
+	return 0;
+}
+
+static int z_prepare_codec(struct creative_chip *chip)
+{
+	/*
+	 * Port D's 10 kOhm load stays off: ctHda.inf sets only the global
+	 * PortA10KOhmLoad=1 and never PortD10KOhmLoad, so the Windows ZxR
+	 * runs with port A enabled and port D disabled (ctHda!0x9e88).
+	 * PMR1 0x18b030 is programmed after the codec reset by zxr_pmr1(),
+	 * from the decoded Windows read-modify-write (bit 4 PDSNS=1, bit 3
+	 * SNSP untouched).
+	 */
+	static const u8 flags[] = {
+		0x80 | CONTROL_FLAG_DSP_96KHZ, 0x80 | CONTROL_FLAG_DAC_96KHZ,
+		0x80 | CONTROL_FLAG_ADC_B_96KHZ, 0x80 | CONTROL_FLAG_ADC_C_96KHZ,
+		0x80 | CONTROL_FLAG_SRC_RATE_96KHZ, CONTROL_FLAG_IDLE_ENABLE,
+		CONTROL_FLAG_SPDIF2OUT,
+		0x80 | CONTROL_FLAG_PORT_A_10KOHM_LOAD,
+	};
+	const struct z_seq_hw *hw = z_seq_hw(chip);
+	const struct z_seq_ops *ops = z_card(chip) ? z_card(chip)->seq_ops : NULL;
+	bool mic_asleep = false;
+	unsigned int i;
+	int err;
+
+	if (!hw || !ops)
+		return -EOPNOTSUPP;
+	err = z_wake_codec(chip);
+	err = err ?: ops->mute_pins(chip);
+	err = err ?: z_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET,
+				   CONTROL_FLAG_IDLE_ENABLE);
+	err = err ?: creative_dsp_chipio_write(chip, 0x18b0a4, 0xc2);
+	if (err)
+		return err;
+
+	/* ca0132_init_chip() resets the main AFG twice. Require the analog
+	 * pins disabled again after reset.
+	 */
+	z_log_codec_power(chip, "before-reset", false);
+	err = z_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
+	err = err ?: z_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
+	err = err ?: z_write(chip, 1, AC_VERB_SET_POWER_STATE, AC_PWRST_D0);
+	if (!err)
+		z_log_codec_power(chip, "after-reset", false);
+	err = err ?: ops->mute_pins(chip);
+	err = err ?: ops->pmr1(chip);
+	err = err ?: zxr_set_pin_configs(chip);
+	/*
+	 * Mic nodes that were already in D3 can remain asleep after the
+	 * group reset. Wake the pin before its converter.
+	 */
+	err = err ?: z_wake_mic(chip, &mic_asleep);
+	if (mic_asleep) {
+		err = z_require_group_d0(chip);
+		if (!err) {
+			chip->z.mic_needs_setup = true;
+			dev_warn(chip->dev,
+				 "ZxR: mic still asleep; will retry on capture prepare\n");
+		}
+	}
+	if (err)
+		return err;
+	if (!mic_asleep)
+		z_log_codec_power(chip, "after-mic-d0", false);
+
+	zxr_bar2_init(chip);
+	err = z_rate(chip, z_stream_hw(chip, Z_SEQ_WUH_CONN), Z_SR_48);
+	err = err ?: z_rate(chip, 0x0b, Z_SR_48);
+	err = err ?: z_param(chip, CONTROL_PARAM_SPDIF1_SOURCE, 0);
+	err = err ?: z_param(chip, 0, 0);
+	err = err ?: z_param(chip, CONTROL_PARAM_VIP_SOURCE, 0);
+	err = err ?: z_param(chip, CONTROL_PARAM_PORTA_160OHM_GAIN, 6);
+	err = err ?: z_param(chip, CONTROL_PARAM_PORTD_160OHM_GAIN, 6);
+	if (err)
+		return err;
+	for (i = 0; i < ARRAY_SIZE(flags); i++) {
+		err = z_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET, flags[i]);
+		if (err)
+			return err;
+	}
+
+	err = z_chip_verb(chip, VENDOR_CHIPIO_CT_EXTENSIONS_ENABLE, 1);
+	err = err ?: z_write(chip, z_pin_hw(chip, Z_SEQ_DAC), 0x797, 0);
+	err = err ?: z_write(chip, z_pin_hw(chip, Z_SEQ_DAC), 0x798, 0);
+	err = err ?: z_pll(chip, 0x49, 0x88);
+	err = err ?: z_init_verbs(chip);
+	return err ?: z_set_clocks(chip);
+}
+
+static int zxr_write_src_clock(struct creative_chip *chip, u8 target)
+{
+	const struct z_seq_hw *hw = z_seq_hw(chip);
+	unsigned int unsteady = 0;
+	u32 active;
+	int err;
+
+	if (!hw)
+		return -EOPNOTSUPP;
+
+	err = creative_dsp_chipio_write(chip, hw->rca_src_ctl, target);
+	err = err ?: creative_chipio_read_pair(chip, hw->rca_src_ctl, &active, &unsteady);
+	return err ?: (active == target ? 0 : -EIO);
+}
+
+static int z_restore_processed_route(struct creative_chip *chip)
+{
+	const struct z_seq_ops *ops = z_card(chip) ? z_card(chip)->seq_ops : NULL;
+	int err;
+
+	if (!ops)
+		return -EOPNOTSUPP;
+	err = z_stop_playback_route(chip);
+	err = err ?: ops->direct_clock(chip, false);
+	err = err ?: ops->set_dsp_ref(chip, true);
+	return err ?: z_processed_route(chip);
+}
+
+static int zxr_route_init(struct creative_chip *chip, int *clock_err)
+{
+	const struct z_seq_hw *hw = z_seq_hw(chip);
+	const struct z_seq_ops *ops = z_card(chip) ? z_card(chip)->seq_ops : NULL;
+	int err;
+
+	if (!hw || !ops)
+		return -EOPNOTSUPP;
+	/* Keep the analog outputs off while programming the DSP and relays. */
+	err = ops->mute_pins(chip);
+	err = err ?: z_scp(chip, 0x96, 0x3a, 0x3f800000);
+	/* Match ca0132's mic setup before the first DSP stream allocation. */
+	err = err ?: z_set_mic1_direct(chip);
+	err = err ?: z_rate(chip, 0x05, Z_SR_96); /* MICIN2 */
+	err = err ?: z_rate(chip, 0x0e, Z_SR_96); /* MICOUT2 */
+	err = err ?: z_scp(chip, 0x80, 0x01, 0);
+	if (!err)
+		z_log_mic_state(chip, "before-start");
+	err = err ?: ops->start_streams(chip);
+	if (err)
+		return err;
+	z_log_mic_state(chip, "after-start");
+	*clock_err = zxr_write_src_clock(chip, hw->src_clock_96);
+	*clock_err = *clock_err ?: ops->gpio_command(chip, 0x004);
+	if (*clock_err == -ENODEV || creative_dead(chip))
+		return -ENODEV;
+	if (!*clock_err) {
+		chip->z.src_clock = hw->src_clock_96;
+		err = z_processed_route(chip);
+	}
+	err = err ?: z_scp(chip, 0x32, 0, 0x40000000);
+	err = err ?: z_scp(chip, 0x80, 4, 0);
+	/* Disable the two internal mic-to-output loopback paths. */
+	err = err ?: z_monitor_write(chip, false);
+	chip->z.monitor_active = false;
+	if (!err && !chip->z.mic_needs_setup) {
+		err = z_setup_mic(chip);
+		if (!err)
+			z_log_mic_state(chip, "after-mic");
+	}
+	return err;
+}
 #include "zxr/zxr_seq.c"
diff --git a/cards/z/zse/zse.c b/cards/z/zse/zse.c
index 3c99285..263f441 100644
--- a/cards/z/zse/zse.c
+++ b/cards/z/zse/zse.c
@@ -12,14 +12,12 @@
 
 static int zse_identify(struct creative_chip *chip)
 {
-	return -EOPNOTSUPP;
+	return z_identify_codec(chip, 0x11020028, "Z SE");
 }
 
 static int zse_bringup(struct creative_chip *chip)
 {
-	dev_err(chip->dev,
-		"Z SE: bring-up not implemented yet (C5-C8 pending)\n");
-	return -EOPNOTSUPP;
+	return z_bringup_minimal(chip);
 }
 
 static int zse_pcm_init(struct creative_chip *chip)
@@ -29,12 +27,12 @@ static int zse_pcm_init(struct creative_chip *chip)
 
 static int zse_controls_add(struct creative_chip *chip)
 {
-	return -EOPNOTSUPP;
+	return z_master_controls_add(chip);
 }
 
 static int zse_shutdown(struct creative_chip *chip)
 {
-	return -EOPNOTSUPP;
+	return z_shutdown(chip);
 }
 
 static const struct creative_board_ops zse_ops = {
diff --git a/cards/z/zxr/zxr.h b/cards/z/zxr/zxr.h
index 281df71..efe4568 100644
--- a/cards/z/zxr/zxr.h
+++ b/cards/z/zxr/zxr.h
@@ -49,4 +49,12 @@ struct zxr_state {
 struct creative_xcap;
 const struct creative_xcap *z_xcap_desc(unsigned int i);
 int zxr_send_dbpro_verbs(struct creative_chip *chip);
+int zxr_pmr1(struct creative_chip *chip);
+int z_mute_pins(struct creative_chip *chip);
+int z_setup_output(struct creative_chip *chip, bool speakers);
+int zxr_direct_route(struct creative_chip *chip, unsigned int rate);
+int zxr_direct_clock(struct creative_chip *chip, bool high_rate);
+int z_set_dsp_playback_ref(struct creative_chip *chip, bool on);
+int zxr_start_dsp_streams(struct creative_chip *chip);
+int z_gpio_command(struct creative_chip *chip, u16 command);
 #endif
diff --git a/cards/z/zxr/zxr_core.c b/cards/z/zxr/zxr_core.c
index 1b8e386..c0b8c0f 100644
--- a/cards/z/zxr/zxr_core.c
+++ b/cards/z/zxr/zxr_core.c
@@ -216,7 +216,7 @@ static int zxr_identify(struct creative_chip *chip)
 	return 0;
 }
 
-static int z_gpio_command(struct creative_chip *chip, u16 command)
+int z_gpio_command(struct creative_chip *chip, u16 command)
 {
 	u16 reply;
 
diff --git a/cards/z/zxr/zxr_seq.c b/cards/z/zxr/zxr_seq.c
index beaec87..228103b 100644
--- a/cards/z/zxr/zxr_seq.c
+++ b/cards/z/zxr/zxr_seq.c
@@ -3,7 +3,7 @@
 // Copyright (c) 2011 Creative Technology Ltd. (original CA0132 code)
 // Included by zxr_core.c for its CORB verb helpers.
 
-static int z_mute_pins(struct creative_chip *chip)
+int z_mute_pins(struct creative_chip *chip)
 {
 	static const u8 pins[] = { ZXR_ACM_HP_PIN, ZXR_REAR_HP_PIN,
 				   ZXR_FRONT_PIN, ZXR_REAR_SURR_PIN };
@@ -32,58 +32,6 @@ static void zxr_force_amps_off(struct creative_chip *chip)
 	z_set_output_pin(chip, ZXR_ACM_HP_PIN, 0);
 }
 
-static const struct {
-	u8 nid;
-	u32 cfg;
-} zxr_pin_configs[] = {
-	{ 0x0b, 0x01047110 },	/* Port G: line out, RCA (front L/R) */
-	{ 0x0c, 0x414510f0 },	/* S/PDIF out 1: no physical connection */
-	{ 0x0d, 0x014510f0 },	/* digital out: optical */
-	{ 0x0e, 0x41c520f0 },	/* S/PDIF in: no physical connection */
-	{ 0x0f, 0x0122711f },	/* Port A: rear headphone */
-	{ 0x10, 0x01017111 },	/* Port D: center/LFE or front-panel HP */
-	{ 0x11, 0x01017114 },	/* Port B: line/mic in 2 or rear L/R */
-	{ 0x12, 0x01a271f0 },	/* Port C: line in 1 */
-	{ 0x13, 0x908700f0 },	/* What U Hear in */
-};
-
-static int zxr_set_pin_configs(struct creative_chip *chip)
-{
-	unsigned int i, byte;
-	u32 cfg, got;
-	int err;
-
-	for (i = 0; i < ARRAY_SIZE(zxr_pin_configs); i++) {
-		cfg = zxr_pin_configs[i].cfg;
-		for (byte = 0; byte < 4; byte++, cfg >>= 8) {
-			err = z_write(chip, zxr_pin_configs[i].nid,
-					AC_VERB_SET_CONFIG_DEFAULT_BYTES_0 + byte,
-					cfg & 0xff);
-			if (err)
-				return err;
-		}
-	}
-
-	/* Read back, as mainline's set_pincfg() does; a mismatch is a
-	 * diagnostic, not a reason to abort bring-up.
-	 */
-	for (i = 0; i < ARRAY_SIZE(zxr_pin_configs); i++) {
-		err = z_read(chip, ZXR_MAIN_CAD, zxr_pin_configs[i].nid,
-			       AC_VERB_GET_CONFIG_DEFAULT, 0, &got);
-		if (err) {
-			dev_warn(chip->dev,
-				 "ZxR: pin 0x%02x config default read failed (%d)\n",
-				 zxr_pin_configs[i].nid, err);
-		} else if (got != zxr_pin_configs[i].cfg) {
-			dev_warn(chip->dev,
-				 "ZxR: pin 0x%02x config default %#010x, expected %#010x\n",
-				 zxr_pin_configs[i].nid, got,
-				 zxr_pin_configs[i].cfg);
-		}
-	}
-	return 0;
-}
-
 static int z_wake_node(struct creative_chip *chip, u8 nid, bool *stayed_asleep)
 {
 	return z_wake_codec_node(chip, ZXR_MAIN_CAD, nid, 0, stayed_asleep);
@@ -95,7 +43,7 @@ int z_wake_dbpro_node(struct creative_chip *chip, u8 nid,
 	return z_wake_codec_node(chip, ZXR_DBPRO_CAD, nid, deadline, stayed_asleep);
 }
 
-static int zxr_pmr1(struct creative_chip *chip)
+int zxr_pmr1(struct creative_chip *chip)
 {
 	u32 reg, new;
 	int err;
@@ -174,92 +122,9 @@ int zxr_send_dbpro_verbs(struct creative_chip *chip)
 	return 0;
 }
 
-static int z_prepare_codec(struct creative_chip *chip)
-{
-	/*
-	 * Port D's 10 kOhm load stays off: ctHda.inf sets only the global
-	 * PortA10KOhmLoad=1 and never PortD10KOhmLoad, so the Windows ZxR
-	 * runs with port A enabled and port D disabled (ctHda!0x9e88).
-	 * PMR1 0x18b030 is programmed after the codec reset by zxr_pmr1(),
-	 * from the decoded Windows read-modify-write (bit 4 PDSNS=1, bit 3
-	 * SNSP untouched).
-	 */
-	static const u8 flags[] = {
-		0x80 | CONTROL_FLAG_DSP_96KHZ, 0x80 | CONTROL_FLAG_DAC_96KHZ,
-		0x80 | CONTROL_FLAG_ADC_B_96KHZ, 0x80 | CONTROL_FLAG_ADC_C_96KHZ,
-		0x80 | CONTROL_FLAG_SRC_RATE_96KHZ, CONTROL_FLAG_IDLE_ENABLE,
-		CONTROL_FLAG_SPDIF2OUT,
-		0x80 | CONTROL_FLAG_PORT_A_10KOHM_LOAD,
-	};
-	bool mic_asleep = false;
-	unsigned int i;
-	int err;
-
-	err = z_wake_codec(chip);
-	err = err ?: z_mute_pins(chip);
-	err = err ?: z_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET,
-				   CONTROL_FLAG_IDLE_ENABLE);
-	err = err ?: creative_dsp_chipio_write(chip, 0x18b0a4, 0xc2);
-	if (err)
-		return err;
-
-	/* ca0132_init_chip() resets the main AFG twice. Require the analog
-	 * pins disabled again after reset.
-	 */
-	z_log_codec_power(chip, "before-reset", false);
-	err = z_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
-	err = err ?: z_write(chip, 1, AC_VERB_SET_CODEC_RESET, 0);
-	err = err ?: z_write(chip, 1, AC_VERB_SET_POWER_STATE, AC_PWRST_D0);
-	if (!err)
-		z_log_codec_power(chip, "after-reset", false);
-	err = err ?: z_mute_pins(chip);
-	err = err ?: zxr_pmr1(chip);
-	err = err ?: zxr_set_pin_configs(chip);
-	/*
-	 * Mic nodes that were already in D3 can remain asleep after the
-	 * group reset. Wake the pin before its converter.
-	 */
-	err = err ?: z_wake_mic(chip, &mic_asleep);
-	if (mic_asleep) {
-		err = z_require_group_d0(chip);
-		if (!err) {
-			chip->z.mic_needs_setup = true;
-			dev_warn(chip->dev,
-				 "ZxR: mic still asleep; will retry on capture prepare\n");
-		}
-	}
-	if (err)
-		return err;
-	if (!mic_asleep)
-		z_log_codec_power(chip, "after-mic-d0", false);
-
-	zxr_bar2_init(chip);
-	err = z_rate(chip, ZXR_WUH_CONN, ZXR_SR_48);
-	err = err ?: z_rate(chip, 0x0b, ZXR_SR_48);
-	err = err ?: z_param(chip, CONTROL_PARAM_SPDIF1_SOURCE, 0);
-	err = err ?: z_param(chip, 0, 0);
-	err = err ?: z_param(chip, CONTROL_PARAM_VIP_SOURCE, 0);
-	err = err ?: z_param(chip, CONTROL_PARAM_PORTA_160OHM_GAIN, 6);
-	err = err ?: z_param(chip, CONTROL_PARAM_PORTD_160OHM_GAIN, 6);
-	if (err)
-		return err;
-	for (i = 0; i < ARRAY_SIZE(flags); i++) {
-		err = z_chip_verb(chip, VENDOR_CHIPIO_FLAG_SET, flags[i]);
-		if (err)
-			return err;
-	}
-
-	err = z_chip_verb(chip, VENDOR_CHIPIO_CT_EXTENSIONS_ENABLE, 1);
-	err = err ?: z_write(chip, ZXR_DAC, 0x797, 0);
-	err = err ?: z_write(chip, ZXR_DAC, 0x798, 0);
-	err = err ?: z_pll(chip, 0x49, 0x88);
-	err = err ?: z_init_verbs(chip);
-	return err ?: z_set_clocks(chip);
-}
-
-static int z_set_dsp_playback_ref(struct creative_chip *chip, bool on);
+int z_set_dsp_playback_ref(struct creative_chip *chip, bool on);
 
-static int zxr_start_dsp_streams(struct creative_chip *chip)
+int zxr_start_dsp_streams(struct creative_chip *chip)
 {
 	static const u8 streams[] = { 0x0c, 0x03, 0x04 };
 	unsigned int i;
@@ -502,7 +367,7 @@ static int zxr_setup_speakers(struct creative_chip *chip)
 	return err ?: z_speaker_mute(chip, false);
 }
 
-static int z_setup_output(struct creative_chip *chip, bool speakers)
+int z_setup_output(struct creative_chip *chip, bool speakers)
 {
 	return speakers ? zxr_setup_speakers(chip) : zxr_setup_headphones(chip);
 }
@@ -517,7 +382,7 @@ static int z_setup_output(struct creative_chip *chip, bool speakers)
 #define ZXR_SRC_CLOCK_192	0x83
 #define ZXR_DIRECT_MAX_PAIRS	16
 
-static int z_set_dsp_playback_ref(struct creative_chip *chip, bool on)
+int z_set_dsp_playback_ref(struct creative_chip *chip, bool on)
 {
 	enum z_dsp_playback_ref target = on ? Z_DSP_REF_OWNED : Z_DSP_REF_ABSENT;
 	int refs, host, wuh, expected, actual, err, command_err;
@@ -579,18 +444,7 @@ static int z_set_dsp_playback_ref(struct creative_chip *chip, bool on)
 	return command_err ?: err ?: -EIO;
 }
 
-static int zxr_write_src_clock(struct creative_chip *chip, u8 target)
-{
-	unsigned int unsteady = 0;
-	u32 active;
-	int err;
-
-	err = creative_dsp_chipio_write(chip, ZXR_RCA_SRC_CTL, target);
-	err = err ?: creative_chipio_read_pair(chip, ZXR_RCA_SRC_CTL, &active, &unsteady);
-	return err ?: (active == target ? 0 : -EIO);
-}
-
-static int zxr_direct_clock(struct creative_chip *chip, bool high_rate)
+int zxr_direct_clock(struct creative_chip *chip, bool high_rate)
 {
 	u8 target = high_rate ? ZXR_SRC_CLOCK_192 : ZXR_SRC_CLOCK_96;
 	unsigned int unsteady = 0;
@@ -671,7 +525,7 @@ out:
 	return err;
 }
 
-static int zxr_direct_route(struct creative_chip *chip, unsigned int rate)
+int zxr_direct_route(struct creative_chip *chip, unsigned int rate)
 {
 	u8 cp_rate;
 	unsigned int pairs;
@@ -704,52 +558,3 @@ static int zxr_direct_route(struct creative_chip *chip, unsigned int rate)
 	err = z_playback_route(chip, 0, cp_rate);
 	return err ?: zxr_direct_copy_routes(chip, pairs, rate == 192000);
 }
-
-static int z_restore_processed_route(struct creative_chip *chip)
-{
-	int err;
-
-	err = z_stop_playback_route(chip);
-	err = err ?: zxr_direct_clock(chip, false);
-	err = err ?: z_set_dsp_playback_ref(chip, true);
-	return err ?: z_processed_route(chip);
-}
-
-static int zxr_route_init(struct creative_chip *chip, int *clock_err)
-{
-	int err;
-
-	/* Keep the analog outputs off while programming the DSP and relays. */
-	err = z_mute_pins(chip);
-	err = err ?: z_scp(chip, 0x96, 0x3a, 0x3f800000);
-	/* Match ca0132's mic setup before the first DSP stream allocation. */
-	err = err ?: z_set_mic1_direct(chip);
-	err = err ?: z_rate(chip, 0x05, ZXR_SR_96); /* MICIN2 */
-	err = err ?: z_rate(chip, 0x0e, ZXR_SR_96); /* MICOUT2 */
-	err = err ?: z_scp(chip, 0x80, 0x01, 0);
-	if (!err)
-		z_log_mic_state(chip, "before-start");
-	err = err ?: zxr_start_dsp_streams(chip);
-	if (err)
-		return err;
-	z_log_mic_state(chip, "after-start");
-	*clock_err = zxr_write_src_clock(chip, ZXR_SRC_CLOCK_96);
-	*clock_err = *clock_err ?: z_gpio_command(chip, 0x004);
-	if (*clock_err == -ENODEV || creative_dead(chip))
-		return -ENODEV;
-	if (!*clock_err) {
-		chip->z.src_clock = ZXR_SRC_CLOCK_96;
-		err = z_processed_route(chip);
-	}
-	err = err ?: z_scp(chip, 0x32, 0, 0x40000000);
-	err = err ?: z_scp(chip, 0x80, 4, 0);
-	/* Disable the two internal mic-to-output loopback paths. */
-	err = err ?: z_monitor_write(chip, false);
-	chip->z.monitor_active = false;
-	if (!err && !chip->z.mic_needs_setup) {
-		err = z_setup_mic(chip);
-		if (!err)
-			z_log_mic_state(chip, "after-mic");
-	}
-	return err;
-}
diff --git a/creative_core.c b/creative_core.c
index dc6a3a2..59ad86c 100644
--- a/creative_core.c
+++ b/creative_core.c
@@ -4255,7 +4255,8 @@ err_hw:
 	creative_set_unloading(chip);
 	/* works the bring-up scheduled (ACM/heartbeat) must not outlive chip */
 	creative_stop_works(chip);
-	if (creative_is_zxr(chip) || (chip->corb_buf && !chip->card_gone))
+	if (creative_is_zxr(chip) || creative_has_op(chip, shutdown) ||
+	    (chip->corb_buf && !chip->card_gone))
 		creative_win_shutdown(chip, "probe failure");
 	else
 		creative_corb_free(chip);
@@ -4400,6 +4401,10 @@ static void creative_win_shutdown(struct creative_chip *chip, const char *why)
 {
 	u32 ctl;
 
+	if (creative_has_op(chip, shutdown)) {
+		chip->board->ops->shutdown(chip);
+		return;
+	}
 	if (creative_is_zxr(chip)) {
 		zxr_shutdown(chip, why);
 		return;
@@ -4540,6 +4545,10 @@ static void creative_shutdown(struct pci_dev *pdev)
 	creative_stop_works(chip);
 	if (READ_ONCE(chip->suspended))
 		return;
+	if (creative_has_op(chip, shutdown)) {
+		chip->board->ops->shutdown(chip);
+		return;
+	}
 	if (creative_is_zxr(chip)) {
 		zxr_shutdown(chip, "reboot/power-off");
 		return;
@@ -4616,6 +4625,10 @@ static int creative_suspend(struct device *dev)
 	cancel_work_sync(&chip->resume_work);
 	cancel_work_sync(&chip->dead_work);
 	snd_power_change_state(chip->card, SNDRV_CTL_POWER_D3hot);
+	if (creative_has_op(chip, shutdown)) {
+		chip->board->ops->shutdown(chip);
+		return 0;
+	}
 	/* native DSD (pcm_dsd) off: the stream is suspended already; the
 	 * app's prepare after the resume brings DSD up again */
 	creative_dsd_abort(chip, "suspend");
@@ -4653,6 +4666,16 @@ static void creative_resume_work(struct work_struct *work)
 	unsigned long flags;
 	int ret = -EIO;
 
+	if (creative_has_op(chip, bringup)) {
+		ret = chip->board->ops->bringup(chip);
+		if (ret && creative_has_op(chip, shutdown))
+			chip->board->ops->shutdown(chip);
+		else if (!ret)
+			creative_hda_writel(chip, AZX_REG_INTCTL,
+					    AZX_INT_GLOBAL_EN);
+		snd_power_change_state(chip->card, SNDRV_CTL_POWER_D0);
+		return;
+	}
 	if (creative_is_zxr(chip)) {
 		ret = zxr_bringup(chip);
 		if (ret)
```
