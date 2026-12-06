# 02e — How to run the Z-family control test

The executable checker is `tests/z-family-controls.sh`; its golden data is
`docs/dev/reverse/02d-z-controls-golden.md`.

It is read-only: only `amixer scontrols`, `sget`, `cget` and `contents` are
used. It never writes mixer state, never reloads the driver, and does not run
QEMU or a VM.

## Basic run

```sh
# Auto-detect the first Z-family card
./tests/z-family-controls.sh

# Explicit ALSA card index or id
./tests/z-family-controls.sh 1
./tests/z-family-controls.sh Zx

# Force a check (e.g. model detection could not read Card Model)
Z_FAMILY_TESTS=1 Z_MODEL=Zx ./tests/z-family-controls.sh 1
```

With no `CARD`, the script looks for `/sys/class/sound/card*`, reads the
iface-CARD `Card Model` item (falling back to `/proc/asound/card*/id` or
`/proc/asound/cards`), and picks the first `Z`, `Zx` or `Z SE` card. It skips
a ZxR: the 82-control map is for Z/Zx/Z SE only.

## What is compared

- `amixer -c CARD scontrols` names against the golden block in `02d`.
- Missing and extra controls.
- Forbidden names: `Head Unit*`, `DAC Filter`, `Direct Mode Switch`,
  `Headphone Gain`, `Line Out Virtualization Switch`,
  `Headphone Virtualization Switch`, `Multipurpose Input Select`,
  `Mic Monitor Used Since Power-up`; plus ZxR-only `Direct Output`,
  `ACM 600 Ohm Gain`, `Rear RCA In Mute Switch`.
- `Headphone Jack` is optional on Zx and forbidden on Z/Z SE.
- Every expected control's `amixer sget` and ALSA type
  (`BOOLEAN` / `INTEGER` / `ENUMERATED`).
- `Card Model` separately, because it is iface CARD and not a `scontrols`
  mixer element.
- Optional order/`numid` diff; `Master Playback Switch` is expected last,
  `Headphone Jack` immediately before it on Zx, and the two optical controls
  first.

## Environment

| Variable | Default | Meaning |
| --- | --- | --- |
| `Z_FAMILY_TESTS` | `0` | `1` forces a check when model detection fails; without it a non-Z card is skipped |
| `Z_MODEL` | auto | `Z`, `Zx` or `ZSE` override |
| `Z_INPUT_SELECT` | `0` | `1` requires the planned `Input Select`; `0` tolerates its absence/presence |
| `Z_ORDER` | `1` | `0` disables the order/numid diff |
| `Z_GOLDEN_DOC` | `02d` path | alternate golden document |

## Counts / exit status

- Default run: 81 common controls expected (`Input Select` is optional until
  implemented); Zx with `Headphone Jack` gets one extra `sget` check but still
  81 expected.
- `Z_INPUT_SELECT=1`: 82 expected.
- `Zx` with the optional jack: `get=<n>/<n+1>` because the jack is checked
  when present but is not part of the required set.
- `PASS` exit `0`; `FAIL` exit `1`; `SKIP` exit `77`.

The summary line has the form:

```text
PASS: card=1 model=Z expected=81 actual=81 missing=0 extra=0 forbidden=0 get=81/81 type=81/81 card_model=ok order=ok
FAIL: card=1 model=Zx expected=81 actual=82 missing=0 extra=1 forbidden=0 get=81/81 type=81/81 card_model=ok order=fail
SKIP: no Z-family card detected (expected=0 actual=0 ...)
```

## When it is safe to run

Run it only after the card is bound by `snd-hda-codec-creative`. The current
tree still refuses Z/Zx/Z SE, and `00-z-override.rules` must stay inactive
until the driver id table / `z_family` opt-in accepts them. On a card still
owned by `snd_hda_intel` + `ca0132`, the check is expected to fail; do not use
that result as a driver regression.

`tests/z-family-controls.sh` is executable and `bash -n` clean.
