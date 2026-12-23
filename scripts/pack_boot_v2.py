#!/usr/bin/env python3
"""Pack a OnePlus 9R (LE2100) boot.img v2 using the matching stock header as skeleton.

Defaults come from the exact official OTA 14.0.0.605(CN01) stock boot.img:
page_size=4096, kernel_addr=0x8000, ramdisk_addr=0x1000000, tags_addr=0x100,
dtb_addr=0x1f00000, header_version=2, header_size=1660.

The script also creates a minimal valid DTBO image which, like the documented
OnePlus 9R mainline approach (minhtritt1996/lemonades-linux), is intended to
replace the stock 19-entry vendor overlay table once the user authorises a
real-device test.  It contains no fragment/property overrides.  Without this
clearing step OnePlus ABL applies the stock vendor overlay to the mainline DTB.

Host-only: it never invokes adb/fastboot or touches the phone.
"""
from __future__ import annotations

import argparse
import hashlib
import os
import pathlib
import shutil
import struct
import subprocess
import tempfile

PAGE_DEFAULT = 4096
DTB_SIZE_OFF = 0x670
MODEM_CMDLINE = (
    "console=ttyMSM0,115200n8 console=tty0 "
    "earlycon=msm_geni_serial,0xa90000 loglevel=7 log_buf_len=8M "
    "fbcon=font:TER16x32 clk_ignore_unused pd_ignore_unused swiotlb=2048"
)


def align_up(n: int, page: int) -> int:
    return (n + page - 1) // page * page


def parse_boot_header(raw: bytes) -> dict:
    if raw[:8] != b"ANDROID!":
        raise ValueError("skeleton is not an Android boot image")
    (kernel_size, kernel_addr, ramdisk_size, ramdisk_addr, second_size,
     second_addr, tags_addr, page_size, header_version, os_version) = struct.unpack_from(
        "<10I", raw, 8)
    recovery_dtbo_size = struct.unpack_from("<I", raw, 0x660)[0]
    recovery_dtbo_offset = struct.unpack_from("<Q", raw, 0x664)[0]
    header_size = struct.unpack_from("<I", raw, 0x66c)[0]
    dtb_size = struct.unpack_from("<I", raw, 0x670)[0]
    dtb_addr = struct.unpack_from("<Q", raw, 0x674)[0]
    if header_version != 2 or header_size != 1660:
        raise ValueError("skeleton must be boot header v2, header_size=1660")
    if page_size != PAGE_DEFAULT:
        raise ValueError("skeleton page size is not 4096")
    return {
        "kernel_size": kernel_size, "kernel_addr": kernel_addr,
        "ramdisk_size": ramdisk_size, "ramdisk_addr": ramdisk_addr,
        "second_size": second_size, "second_addr": second_addr,
        "tags_addr": tags_addr, "page_size": page_size,
        "header_version": header_version, "os_version": os_version,
        "recovery_dtbo_size": recovery_dtbo_size,
        "recovery_dtbo_offset": recovery_dtbo_offset,
        "header_size": header_size, "dtb_size": dtb_size, "dtb_addr": dtb_addr,
    }


def pack_boot(stock: bytes, kernel: bytes, ramdisk: bytes, dtb: bytes,
              cmdline: str) -> tuple[bytes, dict]:
    info = parse_boot_header(stock)
    page = info["page_size"]
    if info["recovery_dtbo_size"] or info["second_size"]:
        raise ValueError("skeleton has second/recovery_dtbo; this packer targets stock layout")
    cmd = cmdline.encode("ascii")
    if b"\0" in cmd or len(cmd) >= 512:
        raise ValueError("cmdline empty/NUL or >=512 bytes")
    if dtb[:4] != b"\xd0\x0d\xfe\xed":
        raise ValueError("DTB magic missing")
    head = bytearray(stock[:page])
    struct.pack_into("<I", head, 8, len(kernel))
    struct.pack_into("<I", head, 16, len(ramdisk))
    struct.pack_into("<I", head, 24, 0)
    struct.pack_into("<I", head, 0x660, 0)
    struct.pack_into("<Q", head, 0x664, 0)
    struct.pack_into("<I", head, 0x66c, 1660)
    struct.pack_into("<I", head, DTB_SIZE_OFF, len(dtb))
    struct.pack_into("<Q", head, DTB_SIZE_OFF + 4, info["dtb_addr"])
    head[64:576] = cmd.ljust(512, b"\0")
    # AOSP mkbootimg boot_img_hdr id: SHA-1 over each non-empty image followed
    # by its little-endian u32 size; absent second/recovery_dtbo contribute a
    # zero u32 each (see mkbootimg.py update_sha()).  Replacing the stock id
    # avoids carrying a stale hash from the old kernel/ramdisk/dtb.
    h = hashlib.sha1()
    h.update(kernel)
    h.update(struct.pack("<I", len(kernel)))
    h.update(ramdisk)
    h.update(struct.pack("<I", len(ramdisk)))
    h.update(struct.pack("<I", 0))  # second
    h.update(struct.pack("<I", 0))  # recovery_dtbo
    h.update(dtb)
    h.update(struct.pack("<I", len(dtb)))
    head[0x240:0x260] = h.digest() + b"\0" * (32 - h.digest_size)
    buf = bytearray(head)
    buf += kernel + b"\0" * (align_up(len(kernel), page) - len(kernel))
    buf += ramdisk + b"\0" * (align_up(len(ramdisk), page) - len(ramdisk))
    buf += dtb + b"\0" * (align_up(len(dtb), page) - len(dtb))
    return bytes(buf), info


def make_empty_dtbo(dtb_out: pathlib.Path, dtbo_out: pathlib.Path) -> None:
    dtc = shutil.which("dtc")
    if not dtc:
        raise RuntimeError("dtc not found in PATH")
    # This is intentionally an empty overlay (no fragment@ nodes).  The table
    # entry id/rev mirrors the stock overlay for SM8250 v2.1.  Its single
    # qcom,board-id pair (MTP=8, subtype 0) matches the mainline DTB's first
    # selector and the documented lemonades direct-ABL empty-overlay layout.
    # Source IDs: docs/device-evidence.md (stock base[15]/overlay[17]).
    dts_text = (
        "/dts-v1/;\n"
        "/ {\n"
        "\tqcom,msm-id = <0x164 0x10000 0x164 0x20001>;\n"
        # Keep the selector pairs identical to the known-good lemonades
        # direct-ABL empty overlay: MTP(8), subtype 0 + zero fallback.
        "\tqcom,board-id = <0x8 0x0 0x0 0x0>;\n"
        "};\n"
    )
    with tempfile.TemporaryDirectory() as td:
        dts = pathlib.Path(td) / "empty.dts"
        fdt = pathlib.Path(td) / "empty.dtb"
        dts.write_text(dts_text)
        subprocess.run([dtc, "-I", "dts", "-O", "dtb", "-q", "-o",
                        str(fdt), str(dts)], check=True)
        dtb = fdt.read_bytes()
    if dtb[:4] != b"\xd0\x0d\xfe\xed":
        raise ValueError("dtc produced non-FDT output")
    # AOSP dt_table_header (all fields big-endian):
    # magic,total_size,header_size,dt_entry_size,dt_entry_count,
    # dt_entries_offset,page_size,version (8 x u32); entries follow header.
    hdr_size, entry_size, offset = 32, 32, 64
    total = offset + len(dtb)
    header = struct.pack(">8I", 0xD7B7AB1E, total, hdr_size, entry_size,
                         1, hdr_size, 4096, 0)
    # dt_table_entry: dt_size,dt_offset,id,rev,custom[4]
    entry = struct.pack(">8I", len(dtb), offset, 0x164, 0x20001, 0, 0, 0, 0)
    out = header + entry + dtb
    if len(out) != total:
        raise AssertionError("DTBO size mismatch")
    dtb_out.parent.mkdir(parents=True, exist_ok=True)
    dtbo_out.parent.mkdir(parents=True, exist_ok=True)
    dtb_out.write_bytes(dtb)
    dtbo_out.write_bytes(out)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--stock-boot", required=True, type=pathlib.Path)
    ap.add_argument("--kernel", required=True, type=pathlib.Path)
    ap.add_argument("--ramdisk", required=True, type=pathlib.Path)
    ap.add_argument("--dtb", required=True, type=pathlib.Path)
    ap.add_argument("--out", required=True, type=pathlib.Path)
    ap.add_argument("--dtbo-out", type=pathlib.Path)
    ap.add_argument("--cmdline", default=os.environ.get("LEMONADES_CMDLINE", MODEM_CMDLINE))
    ap.add_argument("--max-boot-size", type=int, default=96 * 1024 * 1024)
    args = ap.parse_args()
    stock = args.stock_boot.read_bytes()
    kernel = args.kernel.read_bytes()
    ramdisk = args.ramdisk.read_bytes()
    dtb = args.dtb.read_bytes()
    image, info = pack_boot(stock, kernel, ramdisk, dtb, args.cmdline)
    if len(image) > args.max_boot_size:
        raise SystemExit(f"boot image {len(image)} exceeds limit {args.max_boot_size}")
    if len(image) > 96 * 1024 * 1024:
        raise SystemExit("boot image exceeds community-reported 96 MiB partition size")
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_bytes(image)
    print(f"boot: {args.out} ({len(image)} bytes), kernel={len(kernel)}, "
          f"ramdisk={len(ramdisk)}, dtb={len(dtb)}, page={info['page_size']}")
    print(f"offsets preserved: kernel_addr={info['kernel_addr']:#x}, "
          f"ramdisk_addr={info['ramdisk_addr']:#x}, tags_addr={info['tags_addr']:#x}, "
          f"dtb_addr={info['dtb_addr']:#x}")
    # structural parse of our output
    p = parse_boot_header(image)
    assert len(image) >= p["kernel_size"] + p["ramdisk_size"] + p["dtb_size"]
    if args.dtbo_out:
        make_empty_dtbo(args.out.with_name(args.out.stem + ".empty-overlay.dtb"),
                        args.dtbo_out)
        print(f"dtbo: {args.dtbo_out} ({args.dtbo_out.stat().st_size} bytes, empty overlay)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
