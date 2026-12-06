#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (c) 2026 3xHelix
"""Extract the Windows ZxR firmware pair from the user's own ctHda.sys.

The Windows Sound Blaster ZxR driver embeds its DSP payload as FLS images
(MXFL records). The ZxR path loads row 0 = the 655436-byte main image and
row 1 = the 432-byte overlay (78 words at 0x0b7b10, 21 words at 0x03f3a0).
See docs/zxr-v2/findings/11-firmware-selector.md.

This script finds those two images by walking every FLS chain in the driver,
checks their sizes, segment layouts and SHA-256, and writes:

    /lib/firmware/creative-zxr/ctefx-win.bin          655436 B
    /lib/firmware/creative-zxr/ctefx-win-overlay.bin     432 B

The driver only reads them when the module option zxr_winfw=1 is set. The
blobs are extracted from the user's own driver and must not be committed.

Usage:
    sudo scripts/zxr-extract-win-firmware.py /path/to/ctHda.sys
    scripts/zxr-extract-win-firmware.py --dry-run /path/to/ctHda.sys
    scripts/zxr-extract-win-firmware.py --out-dir /tmp/zxr /path/to/ctHda.sys

Primary source (2020 package, driver 6.0.102.0074):
    release/SBZxRDriverInstaller_x/pf/Creative/Sound Blaster Z Series Driver/
        SBZZxRDriver/Driver/AMD64/ctHda.sys
    sha256 6171afae64edf4af1a526820439f4dc17414fbdb53b1d8c3543baade77b99c4a

The 2014 CD x64 ctHda.sys contains the same images and also works.
"""
import argparse
import hashlib
import os
import struct
import sys

MAGIC = 0x4c46584d  # "MXFL"
TERMINATOR_ADDR = 0xefbeadde


class Spec:
    def __init__(self, name, size, sha256, segments):
        self.name = name
        self.size = size
        self.sha256 = sha256
        self.segments = segments


MAIN = Spec(
    "main image (FLS row 0)",
    655436,
    "90ba1de2e2d088c2a42bd111c970f8ee3d986a3057a83bf5b3b5f187c7287e86",
    [(0xffffff01, 12), (0x80020, 65528), (0x0, 61440), (0x40000, 36864),
     (TERMINATOR_ADDR, 0)],
)
OVERLAY = Spec(
    "432-byte overlay (FLS row 1)",
    432,
    "ecc0740bde7ead2be16526edb9d6089ca6413c672679ceeb33b0f13b712dfe1c",
    [(0x0b7b10, 78), (0x03f3a0, 21), (TERMINATOR_ADDR, 0)],
)


def walk(data, start):
    """Return (segments, blob) for the FLS chain at start, or None."""
    if start + 12 > len(data):
        return None
    if struct.unpack_from("<I", data, start)[0] != MAGIC:
        return None
    off, segments = start, []
    while off + 12 <= len(data):
        magic, addr, count = struct.unpack_from("<III", data, off)
        if magic != MAGIC:
            return None
        segments.append((addr, count))
        off += 12 + count * 4
        if count == 0:
            return segments, data[start:off]
        if len(segments) > 100000:
            return None
    return None


def all_images(data):
    """Every valid FLS chain, including the nested suffixes a naive walk sees."""
    images, pos = [], 0
    needle = struct.pack("<I", MAGIC)
    while True:
        i = data.find(needle, pos)
        if i < 0:
            break
        found = walk(data, i)
        if found:
            segments, blob = found
            images.append((i, segments, blob))
        pos = i + 1
    return images


def pick(images, spec, force):
    exact = [im for im in images
             if len(im[2]) == spec.size and im[1] == spec.segments and
             hashlib.sha256(im[2]).hexdigest() == spec.sha256]
    if exact:
        return exact[0], True

    # A different driver build may carry the same layout with another build's
    # bytes. That is untested; only accept it with --force.
    layout = [im for im in images
              if len(im[2]) == spec.size and im[1] == spec.segments]
    if layout and force:
        return layout[0], False

    print("Not found: %s" % spec.name, file=sys.stderr)
    print("  wanted %d bytes, SHA-256 %s, segments %s" %
          (spec.size, spec.sha256, spec.segments), file=sys.stderr)
    if layout:
        print("  layout matched at 0x%x, but SHA-256 is %s (use --force to "
              "write this untested build)" %
              (layout[0][0], hashlib.sha256(layout[0][2]).hexdigest()),
              file=sys.stderr)
    print("  candidates:", file=sys.stderr)
    for off, segments, blob in images:
        print("    0x%06x %7d bytes sha256 %s segs %s" %
              (off, len(blob), hashlib.sha256(blob).hexdigest(), segments),
              file=sys.stderr)
    raise SystemExit(2)


def show(label, off, segments, blob, exact):
    print("%s:" % label)
    print("  offset   0x%x" % off)
    print("  size     %d bytes" % len(blob))
    print("  sha256   %s%s" %
          (hashlib.sha256(blob).hexdigest(),
           "" if exact else "  (NOT the tested image; --force)"))
    print("  segments " + " ".join("0x%x+%d" % (a, c) for a, c in segments))


def main():
    ap = argparse.ArgumentParser(
        description="Extract the Windows ZxR firmware pair from ctHda.sys")
    ap.add_argument("cthda_sys", metavar="ctHda.sys",
                    help="the user's own Creative Windows driver")
    ap.add_argument("--out-dir", default="/lib/firmware/creative-zxr",
                    help="output directory (default: %(default)s)")
    ap.add_argument("--dry-run", action="store_true",
                    help="find, verify and print, but write nothing")
    ap.add_argument("--force", action="store_true",
                    help="write an unknown build that has the expected layout")
    args = ap.parse_args()

    with open(args.cthda_sys, "rb") as f:
        data = f.read()
    print("source: %s" % args.cthda_sys)
    print("  size   %d bytes" % len(data))
    print("  sha256 %s" % hashlib.sha256(data).hexdigest())

    images = all_images(data)
    if not images:
        raise SystemExit("no FLS image found: is this ctHda.sys?")
    main_img, main_exact = pick(images, MAIN, args.force)
    ovl_img, ovl_exact = pick(images, OVERLAY, args.force)

    show(MAIN.name, *main_img, exact=main_exact)
    show(OVERLAY.name, *ovl_img, exact=ovl_exact)

    if args.dry_run:
        print("dry run: nothing written")
        return

    try:
        os.makedirs(args.out_dir, exist_ok=True)
        main_path = os.path.join(args.out_dir, "ctefx-win.bin")
        ovl_path = os.path.join(args.out_dir, "ctefx-win-overlay.bin")
        with open(main_path, "wb") as f:
            f.write(main_img[2])
        with open(ovl_path, "wb") as f:
            f.write(ovl_img[2])
    except OSError as exc:
        raise SystemExit("cannot write %s: %s\nRun it with sudo, or pass "
                         "--out-dir." % (args.out_dir, exc))
    print("wrote %s (%d bytes)" % (main_path, len(main_img[2])))
    print("wrote %s (%d bytes)" % (ovl_path, len(ovl_img[2])))
    print("verify: sha256sum %s %s" % (main_path, ovl_path))


if __name__ == "__main__":
    main()
