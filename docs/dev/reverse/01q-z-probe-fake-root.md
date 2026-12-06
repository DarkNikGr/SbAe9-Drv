# 01q — Z-family probe fake-root test

Status: test added, 2026-12-06. No driver source changed, no QEMU/VM and no
hardware. This note covers `tests/z-family-probe-test.sh` only.

## Run

```sh
tests/z-family-probe-test.sh
```

Exit: `0` PASS, `1` FAIL. It does not need root, a Z SE, a loaded module,
PipeWire or an audio device. Every path it creates or reads lives under a
`mktemp -d` tree that is removed on exit.

## Fake root

`tests/z-family-probe.sh` now accepts `Z_PROBE_ROOT=<dir>`, the same
test-only pattern as `z-enable`'s `Z_ENABLE_ROOT`:

- empty (default): read the real `/proc` and `/sys`;
- absolute existing directory: prefix every `/proc`/`/sys` read with it;
- `/`, a relative path, or a non-directory: exit 2 without reading anything.

Only the kernel pseudo-files are rooted. `amixer`, `dmesg` and `lsmod`
still come from `PATH`, so the test puts small stubs ahead of the normal
path; they read fixture files in the temporary tree. No production path
was added outside `tests/` and no driver source is involved.

## Coverage

- PASS: complete S1 fake tree (`pcm0p` only, eight dmesg lines, both
  Master controls, `Card Model = Sound Blaster Z SE`, `z_probe_ready=4`);
  `z_probe_ready=12`; S2 with the same map; `Card Model` listed in
  `scontrols` (allowed); numeric and id card arguments.
- SKIP: empty `/proc/asound/cards`; a ZxR-only list; an explicitly
  selected ZxR; an unloaded module. Exit 77.
- FAIL — PCM: missing `pcm0p`; present `pcm0c` (S1 and S3); present PCM
  1/2/6; `pcm0c` never becomes legal. S3 with PCM 2/3/4 is a PASS.
- FAIL — bit 4/opt-in: `z_probe_ready` 0, 1, 8, absent or non-numeric;
  `z_family=0`; wrong `driver_override`. An absent `z_family` is a SKIP,
  and `Z_REQUIRE_OPTIN=0` downgrades the override check to a SKIP.
- FAIL — dmesg: any missing required line, a WARNING; an unreadable
  `dmesg` is a SKIP.
- FAIL — controls: missing Master Volume/Switch; `Output Select`, an
  arbitrary extra control, an AE-only name, `PCM Bit Depth`; wrong
  `Card Model`.

Current result on the development host: `95 PASS, 0 FAIL`.

## Sources

- `docs/dev/reverse/04l-s1-pcm0p.md` §3 (exact S1 contract) and §6.
- `docs/dev/reverse/04m-s1-runbook.md` §3-4 (runbook and refusal strings).
- `docs/dev/reverse/05n-probe-test.md` (probe test note).
- `tests/z-family-probe.sh`, `tests/z-family-probe-test.sh`.
