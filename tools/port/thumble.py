#!/usr/bin/env python3
"""极简 Thumb BL/BLX 交叉引用扫描器（分析用）。

不依赖 capstone：只解码 32 位 Thumb-2 BL/BLX 前缀对，计算目标地址。
用途：给某个函数找调用者，确认 VM 命令流由谁生成。
"""
from __future__ import annotations

import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ROM = ROOT / "0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba"
CODE_LO, CODE_HI = 0x08000000, 0x08080000


def sign(value: int, bits: int) -> int:
    if value & (1 << (bits - 1)):
        return value - (1 << bits)
    return value


def scan(rom: bytes, lo: int, hi: int) -> dict[int, list[int]]:
    """返回 {目标地址: [调用指令地址...]}。"""
    xrefs: dict[int, list[int]] = {}
    start = lo - 0x08000000
    end = hi - 0x08000000
    i = start
    while i + 4 <= end:
        hw1, hw2 = struct.unpack_from("<HH", rom, i)
        # BL/BLX: 11110xxxxxxxxxxx 11xxxxxxxxxxxxx
        if (hw1 & 0xF800) == 0xF000 and (hw2 & 0xC000) == 0xC000:
            s = (hw1 >> 10) & 1
            j1 = (hw2 >> 13) & 1
            j2 = (hw2 >> 11) & 1
            imm10 = hw1 & 0x3FF
            imm11 = hw2 & 0x7FF
            i1 = 1 - (j1 ^ s)
            i2 = 1 - (j2 ^ s)
            offset = (s << 24) | (i1 << 23) | (i2 << 22) | (imm10 << 12) | (imm11 << 1)
            offset = sign(offset, 25)
            pc = 0x08000000 + i + 4
            target = pc + offset
            # BLX 的 bit0 由 hw2 bit12 决定；BL 目标总是奇数（Thumb）
            if (hw2 & 0x1000) == 0:
                target |= 1
            xrefs.setdefault(target & ~1, []).append(0x08000000 + i)
            i += 4
            continue
        i += 2
    return xrefs


def main() -> int:
    rom = ROM.read_bytes()
    xrefs = scan(rom, CODE_LO, CODE_HI)
    print(f"# BL/BLX 目标 {len(xrefs)} 个", file=sys.stderr)
    for arg in sys.argv[1:]:
        target = int(arg, 16) & ~1
        callers = xrefs.get(target, [])
        print(f"{target:#010x}: {len(callers)} callers")
        for c in callers:
            print(f"  {c:#010x}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
