"""扫描 ROM 中所有 GBA BIOS LZ77 流并解压，用于定位被压缩的资源（如字库）。

用法：python -B -m tools.lzscan [--min 512] [--limit 40]
"""

from __future__ import annotations

import argparse
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ROM = ROOT / "0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba"


def lz77(src: bytes, start: int, max_out: int = 0x80000):
    if start + 4 > len(src):
        return None
    hdr = int.from_bytes(src[start : start + 4], "little")
    if hdr & 0xF0 != 0x10:
        return None
    size = hdr >> 8
    if size < 16 or size > max_out:
        return None
    out = bytearray()
    i = start + 4
    n = len(src)
    while len(out) < size:
        if i >= n:
            return None
        flags = src[i]
        i += 1
        for bit in range(8):
            if len(out) >= size:
                break
            if flags & (0x80 >> bit):
                if i + 1 >= n:
                    return None
                b0, b1 = src[i], src[i + 1]
                i += 2
                length = (b0 >> 4) + 3
                disp = (((b0 & 0xF) << 8) | b1) + 1
                if disp > len(out):
                    return None
                for _ in range(length):
                    out.append(out[len(out) - disp])
            else:
                out.append(src[i])
                i += 1
    return bytes(out), i


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--min", type=int, default=512)
    ap.add_argument("--limit", type=int, default=40)
    args = ap.parse_args()

    rom = ROM.read_bytes()
    hits = []
    for off in range(0, len(rom) - 4):
        if rom[off] & 0xF0 != 0x10:
            continue
        r = lz77(rom, off)
        if r and len(r[0]) >= args.min:
            hits.append((off, len(r[0]), r[1] - off, r[0]))
    print(f"有效 LZ77 流 {len(hits)} 个")
    hits.sort(key=lambda h: -h[1])
    for off, n, comp, _ in hits[: args.limit]:
        print(f"  {off:08x} 解压 {n:8d} 字节，压缩 {comp:8d}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
