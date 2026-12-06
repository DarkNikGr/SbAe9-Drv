# 02f — How to run the Z-family PipeWire/ACP test

The executable checker is `tests/z-family-config.sh`. It is read-only on
ALSA/driver state, but it temporarily changes the card’s active PipeWire
profile to the 5.1 profile and restores the original on exit.

```sh
# Auto-detect the first Z/Zx/Z SE card
./tests/z-family-config.sh

# Explicit ALSA card index or id
./tests/z-family-config.sh 1
./tests/z-family-config.sh Zx
```

Exit codes: `0` PASS, `1` FAIL, `77` SKIP.

## What it checks

| Area | Check |
| --- | --- |
| udev | `ACP_PROFILE_SET=creative-z.conf` on `/sys/class/sound/cardN`; `ID_MODEL_FROM_DATABASE` matches Z/Zx/Z SE |
| Installed files | `/usr/share/alsa-card-profile/mixer/profile-sets/creative-z.conf`; `/usr/share/alsa-card-profile/mixer/paths/creative-z-output.conf` |
| Profile set contents | `[General]`, `auto-profiles = no`, `paths-output=creative-z-output`, `paths-input=analog-input`, required mappings; no `line_in`, `rear_rca`, `hw:%f,6`, `hw:%f,1`, `DBpro`, `ZxR`, `Direct Stereo`, `creative-zxr` |
| Output path | `[Element Master]`; no `[Element Output Select]` |
| `spa-acp-tool` | profile count 8 or 9 (`off` + 7 required + optional `pro-audio`), exact required profile names, required PCM strings `hw:%f,0/2/3/4`, no PCM 1/6 or AE/ZxR tokens |
| `pactl` | card is exposed; `device.profile-set=creative-z.conf`; all 7 required profiles; no 71/HDMI/fallback/ZxR profiles |
| 5.1 switch | activates `output:analog-surround-51+input:analog-stereo`, checks `analog-surround-51`/`optical_out` sinks, `analog-stereo`/`optical_in`/What U Hear sources, then restores the original profile |

The 7 required profiles are:

```text
output:analog-stereo+input:analog-stereo
output:analog-surround-51+input:analog-stereo
output:analog-stereo
output:analog-surround-51
input:analog-stereo
basic:output:analog-stereo+input:analog-stereo
basic:output:analog-surround-51+input:analog-stereo
```

`spa-acp-tool` is invoked as:

```sh
spa-acp-tool -c "$CARD" -p "device.profile-set=creative-z.conf" list-verbose
```

`-p` takes a `key=value` property, not a bare profile filename. `list-verbose`
is used because it prints every profile; `list-profiles` can omit profiles
that are not currently available.

## Environment

| Variable | Default | Meaning |
| --- | --- | --- |
| `Z_MODEL` | auto | `Z`, `Zx` or `ZSE` override (diagnostics only) |
| `Z_PROFILE_FILE` | installed `creative-z.conf` | alternate profile-set path |
| `Z_PATH_FILE` | installed `creative-z-output.conf` | alternate output-path path |
| `Z_PROFILE_NAME` | `creative-z.conf` | alternate ACP profile-set name |
| `Z_KEEP_PROFILE` | `0` | `1` leaves the 5.1 profile active on failure; do not use in CI |

## Skip conditions

The test skips (`77`) when:

- `amixer`, `udevadm`, `spa-acp-tool` or `pactl` is missing;
- no Z/Zx/Z SE card is detected;
- PipeWire/PulseAudio is not running.

A detected ZxR is also skipped: the 82-control/Z3 profile map is not the ZxR
map. A Z/Zx/Z SE card that is present but not exposed by `pactl`, or whose
profile set/udev property is wrong, **fails**.

## Safety

- The only state change is `pactl set-card-profile` to 5.1 and back. The
  original active profile is saved and restored via an EXIT trap.
- It does not write ALSA mixer controls, driver files, or the profile set.
- No QEMU/VM is used.
- Run only after the card is bound by `snd-hda-codec-creative`; on
  `snd_hda_intel`/`ca0132` the profile property and names will be wrong and
  the test should not be used as a driver regression.

`tests/z-family-config.sh` is executable and `bash -n` clean.
