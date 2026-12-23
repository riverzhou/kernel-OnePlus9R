#!/usr/bin/env python3
"""Extract DTBs from the exact OnePlus 9R 14.0.0.605 stock boot/dtbo images.

This is a host-only parser.  It never uploads/flashes/writes anything to the phone.
Input files are obtained read-only from the matching official full OTA by
scripts/fetch_ota_members.py.
"""
from __future__ import annotations

import argparse
import hashlib
import pathlib
import struct

FDT_MAGIC = b"\xd0\x0d\xfe\xed"
DTBO_MAGIC = 0xD7B7AB1E


def align_up(n: int, page: int) -> int:
    return (n + page - 1) // page * page


def parse_boot_v2(path: pathlib.Path) -> dict:
    b = path.read_bytes()
    if b[:8] != b"ANDROID!":
        raise ValueError("not an Android boot image")
    (kernel_size, kernel_addr, ramdisk_size, ramdisk_addr, second_size,
     second_addr, tags_addr, page_size, hdr_ver, os_ver) = struct.unpack_from(
        "<10I", b, 8)
    recovery_size = struct.unpack_from("<I", b, 0x660)[0]
    recovery_offset = struct.unpack_from("<Q", b, 0x664)[0]
    header_size = struct.unpack_from("<I", b, 0x66c)[0]
    dtb_size = struct.unpack_from("<I", b, 0x670)[0]
    dtb_addr = struct.unpack_from("<Q", b, 0x674)[0]
    if hdr_ver < 1:
        raise ValueError(f"boot header v{hdr_ver} has no recovery/dtbo fields")
    off = align_up(page_size, page_size)
    kernel_off = off
    off += align_up(kernel_size, page_size)
    ramdisk_off = off
    off += align_up(ramdisk_size, page_size)
    second_off = off
    off += align_up(second_size, page_size)
    recovery_dtbo_off = recovery_offset if recovery_offset else (
        off if recovery_size else None)
    if recovery_size:
        off += align_up(recovery_size, page_size)
    if hdr_ver >= 2 and dtb_size:
        dtb_off = off
        off += align_up(dtb_size, page_size)
    else:
        dtb_off = None
    return {
        "raw": b, "kernel_size": kernel_size, "kernel_off": kernel_off,
        "kernel_addr": kernel_addr, "ramdisk_size": ramdisk_size,
        "ramdisk_off": ramdisk_off, "ramdisk_addr": ramdisk_addr,
        "second_size": second_size, "second_off": second_off,
        "second_addr": second_addr, "tags_addr": tags_addr, "page_size": page_size,
        "header_version": hdr_ver, "os_version": os_ver, "header_size": header_size,
        "recovery_dtbo_size": recovery_size,
        "recovery_dtbo_offset": recovery_dtbo_off,
        "dtb_size": dtb_size, "dtb_off": dtb_off, "dtb_addr": dtb_addr,
        "total_size": len(b), "trailing_after_dtb": len(b) - (
            (dtb_off + dtb_size) if dtb_off is not None else off),
        "cmdline": b[0x40:0x40 + 512].split(b"\0", 1)[0].decode("ascii", "replace"),
    }


def split_fdts(blob: bytes, base_offset: int) -> list[dict]:
    out = []
    pos = 0
    while pos + 8 <= len(blob):
        if blob[pos:pos + 4] != FDT_MAGIC:
            # Search if there is alignment padding before next FDT.
            nxt = blob.find(FDT_MAGIC, pos + 1)
            if nxt < 0:
                break
            pos = nxt
        size = struct.unpack_from(">I", blob, pos + 4)[0]
        if size < 0x28 or pos + size > len(blob):
            raise ValueError(f"bad FDT at {pos:#x}: size {size:#x}")
        data = blob[pos:pos + size]
        out.append({
            "index": len(out), "offset": base_offset + pos, "size": size,
            "sha256": hashlib.sha256(data).hexdigest(), "data": data,
        })
        pos += size
    return out


def parse_dtbo(path: pathlib.Path) -> tuple[dict, list[dict]]:
    b = path.read_bytes()
    (magic, total_size, hdr_size, entry_size, count, entries_off,
     page_size, version) = struct.unpack_from(">8I", b, 0)
    if magic != DTBO_MAGIC:
        raise ValueError("not a DTBO table image")
    hdr = dict(total_size=total_size, header_size=hdr_size,
               entry_size=entry_size, entry_count=count,
               entries_offset=entries_off, page_size=page_size, version=version)
    entries = []
    for i in range(count):
        off = entries_off + i * entry_size
        size, dt_off, idv, rev = struct.unpack_from(">4I", b, off)
        data = b[dt_off:dt_off + size]
        if data[:4] != FDT_MAGIC:
            raise ValueError(f"dtbo entry {i} is not FDT at {dt_off:#x}")
        entries.append({"index": i, "offset": dt_off, "size": size,
                        "id": idv, "rev": rev,
                        "sha256": hashlib.sha256(data).hexdigest(), "data": data})
    return hdr, entries


def read_string(blob: bytes, off: int) -> str:
    if off + 4 > len(blob):
        return ""
    n = struct.unpack_from(">I", blob, off)[0]
    if n > 1024 or off + 4 + n > len(blob):
        return ""
    return blob[off + 4:off + 4 + n].split(b"\0", 1)[0].decode("utf-8", "replace")


def summarize_root(data: bytes) -> str:
    """Read only a few root strings from an FDT without needing libfdt."""
    try:
        off_struct, off_strings = struct.unpack_from(">2I", data, 8)
        p = off_struct
        while p + 4 <= len(data):
            tok = struct.unpack_from(">I", data, p)[0]
            p += 4
            if tok == 1:  # FDT_BEGIN_NODE
                end = data.index(b"\0", p)
                p = (end + 4) & ~3
                depth = 1
                vals = {}
                while p + 4 <= len(data):
                    t = struct.unpack_from(">I", data, p)[0]
                    p += 4
                    if t == 1:
                        depth += 1
                        end = data.index(b"\0", p)
                        p = (end + 4) & ~3
                    elif t == 2:
                        depth -= 1
                        if depth == 0:
                            return " | ".join(f"{k}={v}" for k, v in vals.items())
                    elif t == 3:
                        length = struct.unpack_from(">I", data, p)[0]
                        nameoff = struct.unpack_from(">I", data, p + 4)[0]
                        p += 8
                        v = data[p:p + length]
                        p = (p + length + 3) & ~3
                        name = data[off_strings + nameoff:data.index(
                            b"\0", off_strings + nameoff)].decode("ascii", "replace")
                        if name in ("model", "compatible", "oplus,dtsi_no",
                                    "oplus,pcb_range", "qcom,board-id",
                                    "qcom,msm-id"):
                            if name in ("oplus,dtsi_no", "qcom,board-id", "qcom,msm-id"):
                                vals[name] = ",".join(hex(x) for x in struct.unpack(
                                    f">{length//4}I", v[:length // 4 * 4]))
                            elif name == "oplus,pcb_range":
                                vals[name] = ",".join(str(x) for x in struct.unpack(
                                    f">{length//4}I", v[:length // 4 * 4]))
                            else:
                                vals[name] = v.replace(b"\0", b",").decode(
                                    "utf-8", "replace").strip(",")
                    elif t == 4:
                        continue
                    elif t == 9:
                        return " | ".join(f"{k}={v}" for k, v in vals.items())
                    else:
                        return "parse-stop"
    except Exception as e:  # summary only
        return f"parse-error({e})"
    return ""


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--boot", type=pathlib.Path, required=True)
    ap.add_argument("--dtbo", type=pathlib.Path, required=True)
    ap.add_argument("--out-dir", type=pathlib.Path, required=True)
    ap.add_argument("--select-base", type=int, default=15)
    ap.add_argument("--select-overlay", type=int, default=17)
    args = ap.parse_args()
    args.out_dir.mkdir(parents=True, exist_ok=True)
    info = parse_boot_v2(args.boot)
    if info["dtb_off"] is None:
        raise SystemExit("boot image has no v2 DTB area")
    chunk = info["raw"][info["dtb_off"]:info["dtb_off"] + info["dtb_size"]]
    fdts = split_fdts(chunk, info["dtb_off"])
    (args.out_dir / "boot-dtb-all.bin").write_bytes(chunk)
    meta = []
    for f in fdts:
        name = f"base-{f['index']:02d}.dtb"
        (args.out_dir / name).write_bytes(f["data"])
        meta.append(f"base[{f['index']:02d}] off={f['offset']:#x} size={f['size']} "
                    f"sha256={f['sha256']} :: {summarize_root(f['data'])}")
    (args.out_dir / "base-index.txt").write_text("\n".join(meta) + "\n")
    hdr, overlays = parse_dtbo(args.dtbo)
    ometa = []
    for f in overlays:
        name = f"overlay-{f['index']:02d}.dtbo"
        (args.out_dir / name).write_bytes(f["data"])
        ometa.append(f"overlay[{f['index']:02d}] off={f['offset']:#x} size={f['size']} "
                     f"sha256={f['sha256']} :: {summarize_root(f['data'])}")
    (args.out_dir / "overlay-index.txt").write_text("\n".join(ometa) + "\n")
    (args.out_dir / "selected.txt").write_text(
        f"device_props: ro.boot.dtb_idx={args.select_base}, "
        f"ro.boot.dtbo_idx={args.select_overlay}\n"
        f"selected_base=base-{args.select_base:02d}.dtb\n"
        f"selected_overlay=overlay-{args.select_overlay:02d}.dtbo\n")
    print(f"boot: kernel_size={info['kernel_size']} ramdisk_size={info['ramdisk_size']} "
          f"header_version={info['header_version']} header_size={info['header_size']} "
          f"dtb_size={info['dtb_size']} dtb_addr={info['dtb_addr']:#x} "
          f"dtb_count={len(fdts)} trailing={info['trailing_after_dtb']}")
    print(f"dtbo: {hdr}, entries={len(overlays)}")
    print("\n".join(meta))
    print("\n".join(ometa))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
