#!/usr/bin/env python3
"""Read selected members from a remote ZIP64 OTA using HTTP Range requests.

The OnePlus 9R LE2100 14.0.0.605(CN01) full OTA is ~6.65 GB.  For hardware
evidence we only need a few members (boot.img, firmware-update/dtbo.img, ...).
This script reads the ZIP central directory, then fetch/decompress just the
requested ranges with CRC-32 and size checks.  It never writes to the phone.
"""
from __future__ import annotations

import argparse
import pathlib
import struct
import sys
import time
import urllib.request
import zlib

DEFAULT_URL = (
    "https://gauss-componentotacostmanual-cn.allawnfs.com/"
    "remove-4a397bb9b303cfe4fe5bf0f86369c0c7/component-ota/25/03/17/"
    "c1ace47600074fbe9f670f6448b986a7.zip"
)
CHUNK = 4 * 1024 * 1024


def request(url: str, byte_range: tuple[int, int] | None = None,
            method: str = "GET") -> urllib.request.addinfourl:
    headers = {"User-Agent": "op9r-evidence/1"}
    if byte_range is not None:
        headers["Range"] = f"bytes={byte_range[0]}-{byte_range[1]}"
    req = urllib.request.Request(url, headers=headers, method=method)
    return urllib.request.urlopen(req, timeout=60)


def total_size(url: str) -> int:
    with request(url, byte_range=(0, 0), method="GET") as r:
        cr = r.headers.get("Content-Range", "")
        if cr:
            return int(cr.rsplit("/", 1)[1])
        return int(r.headers["Content-Length"])


def read_range(url: str, start: int, end: int) -> bytes:
    if end < start:
        return b""
    with request(url, (start, end)) as r:
        data = r.read()
    if len(data) != end - start + 1:
        raise IOError(f"short range read {start}-{end}: {len(data)} bytes")
    return data


def parse_central(data: bytes, base_offset: int = 0) -> list[dict]:
    entries: list[dict] = []
    p = 0
    while p + 46 <= len(data) and data[p:p + 4] == b"PK\x01\x02":
        h = struct.unpack_from("<4sHHHHHHIIIHHHHHII", data, p)
        flags, method, crc, cs, us, fl, el, cl = (
            h[3], h[4], h[7], h[8], h[9], h[10], h[11], h[12]
        )
        off = h[16]
        name_raw = data[p + 46:p + 46 + fl]
        name = name_raw.decode("utf-8", "replace")
        extra = data[p + 46 + fl:p + 46 + fl + el]
        q = 0
        while q + 4 <= len(extra):
            hid, hsz = struct.unpack_from("<HH", extra, q)
            d = extra[q + 4:q + 4 + hsz]
            q += 4 + hsz
            if hid != 1:
                continue
            i = 0
            out = []
            for fld in (us, cs, off):
                if fld == 0xFFFFFFFF:
                    out.append(struct.unpack_from("<Q", d, i)[0])
                    i += 8
                else:
                    out.append(fld)
            us, cs, off = out
        entries.append({
            "name": name, "flags": flags, "method": method, "crc": crc,
            "csize": cs, "usize": us, "offset": off + base_offset,
        })
        p += 46 + fl + el + cl
    return entries


def read_central(url: str, size: int) -> list[dict]:
    tail_len = min(size, 131072)
    base = size - tail_len
    tail = read_range(url, base, size - 1)
    eocd = tail.rfind(b"PK\x05\x06")
    if eocd < 0:
        raise ValueError("ZIP EOCD not found")
    loc = tail.rfind(b"PK\x06\x07", 0, eocd)
    if loc >= 0:
        _, _, z64_offset, _ = struct.unpack_from("<4sIQI", tail, loc)
        e64 = z64_offset - base
        if not (0 <= e64 < len(tail)):
            raise ValueError("ZIP64 EOCD outside tail window")
        vals = struct.unpack_from("<4sQHHIIQQQQ", tail, e64)
        n, cd_size, cd_off = vals[7], vals[8], vals[9]
    else:
        vals = struct.unpack_from("<4s4H2LH", tail, eocd)
        n, cd_size, cd_off = vals[4], vals[5], vals[6]
    print(f"ZIP: {n} entries, central directory {cd_off}+{cd_size} in {size}", file=sys.stderr)
    cd = read_range(url, cd_off, cd_off + cd_size - 1)
    entries = parse_central(cd)
    if len(entries) != n:
        raise ValueError(f"central directory count mismatch: {len(entries)} != {n}")
    return entries


def extract(url: str, ent: dict, out: pathlib.Path) -> None:
    out.parent.mkdir(parents=True, exist_ok=True)
    start = ent["offset"]
    hdr = read_range(url, start, start + 29)
    if hdr[:4] != b"PK\x03\x04":
        raise ValueError(f"bad local header for {ent['name']}")
    _, _, _, method, _, _, _, _, _, fl, el = struct.unpack("<4sHHHHHIIIHH", hdr)
    if method != ent["method"]:
        raise ValueError("local/central compression method mismatch")
    data_start = start + 30 + fl + el
    data_end = data_start + ent["csize"] - 1
    tmp = out.with_suffix(out.suffix + ".part")
    crc = 0
    written = 0
    t0 = time.time()
    with request(url, (data_start, data_end)) as r, tmp.open("wb") as f:
        remaining = ent["csize"]
        dec = zlib.decompressobj(-15) if method == 8 else None
        while remaining:
            chunk = r.read(min(CHUNK, remaining))
            if not chunk:
                raise IOError("stream ended early")
            remaining -= len(chunk)
            if dec is not None:
                plain = dec.decompress(chunk)
            else:
                plain = chunk
            if plain:
                crc = zlib.crc32(plain, crc)
                written += len(plain)
                f.write(plain)
        if dec is not None:
            tail = dec.flush()
            if tail:
                crc = zlib.crc32(tail, crc)
                written += len(tail)
                f.write(tail)
            if not dec.eof:
                raise IOError("deflate stream did not reach EOF")
    if written != ent["usize"] or (crc & 0xFFFFFFFF) != ent["crc"]:
        raise ValueError(
            f"verification failed for {ent['name']}: "
            f"size {written}/{ent['usize']} crc {crc&0xffffffff:08x}/{ent['crc']:08x}"
        )
    tmp.replace(out)
    print(f"OK {ent['name']} -> {out} ({written} bytes, "
          f"{time.time()-t0:.1f}s, crc32={crc&0xffffffff:08x})")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--url", default=DEFAULT_URL)
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--extract", action="append", default=[])
    ap.add_argument("--out-dir", type=pathlib.Path, default=pathlib.Path("downloads/le2100_14.0.0.605"))
    ap.add_argument("--cache-central", type=pathlib.Path,
                    help="optional local file caching central-directory listing JSON")
    args = ap.parse_args()
    if not args.list and not args.extract:
        ap.error("use --list and/or --extract NAME")
    size = total_size(args.url)
    entries = read_central(args.url, size)
    by_name = {e["name"]: e for e in entries}
    if args.list:
        for e in entries:
            print(f"{e['name']}\tmethod={e['method']}\tcompressed={e['csize']}\t"
                  f"uncompressed={e['usize']}\toffset={e['offset']}")
    for name in args.extract:
        if name not in by_name:
            raise SystemExit(f"member not found: {name}")
        ent = by_name[name]
        target = args.out_dir / name
        # Avoid path traversal while preserving firmware-update/ subdir.
        resolved = target.resolve()
        if args.out_dir.resolve() not in resolved.parents:
            raise SystemExit(f"unsafe output path: {target}")
        extract(args.url, ent, target)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
