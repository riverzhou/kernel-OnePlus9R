#!/usr/bin/env python3
"""Wrap an already-compiled overlay FDT into an Android DTBO table image."""
from __future__ import annotations

import argparse
import hashlib
import pathlib
import struct

DTBO_MAGIC = 0xD7B7AB1E


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--overlay-fdt", required=True, type=pathlib.Path)
    ap.add_argument("--out", required=True, type=pathlib.Path)
    ap.add_argument("--id", type=lambda x: int(x, 0), default=0x164)
    ap.add_argument("--rev", type=lambda x: int(x, 0), default=0x20001)
    ap.add_argument("--pad-to", type=lambda x: int(x, 0), default=0)
    args = ap.parse_args()
    fdt = args.overlay_fdt.read_bytes()
    if fdt[:4] != b"\xd0\x0d\xfe\xed":
        raise SystemExit("not an FDT")
    header_size, entry_size, offset = 32, 32, 64
    total = offset + len(fdt)
    header = struct.pack(">8I", DTBO_MAGIC, total, header_size, entry_size,
                         1, header_size, 4096, 0)
    entry = struct.pack(">8I", len(fdt), offset, args.id, args.rev, 0, 0, 0, 0)
    image = bytearray(header + entry + fdt)
    if args.pad_to:
        if len(image) > args.pad_to:
            raise SystemExit("DTBO larger than requested padded size")
        image += b"\0" * (args.pad_to - len(image))
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_bytes(image)
    print(f"{args.out}: {len(image)} bytes (un-padded {total}), "
          f"sha256={hashlib.sha256(image).hexdigest()}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
