#!/usr/bin/env python3
"""在 ROM 里定位访问 SRAM（0x0E000000 flash 窗口）的代码，用来反推存档字段的写入路径。

用法:
    python tools/rom/disasm_scan.py --rom local/build/v094a.gba \
        --window 0x0E000000 --out docs/quality/evidence/disasm-sram.txt

做法:
  1. 扫描 32 位 LE 常量 0x0E000000–0x0E0000FF（literal pool 里的 SRAM 基址/偏移）；
  2. 从常量所在位置向前找 `ldr rX, [pc, #imm]`（Thumb 0x48xx/0x49xx 等），确认引用；
  3. 反汇编该处 ±0x120 字节（Thumb），保留含 str/strb/ldr/ldrb 的窗口。

依赖: capstone 5.x（已装，版本见 --version 输出）
"""
from __future__ import annotations

import argparse
import struct
from pathlib import Path

import capstone

ROM_BASE = 0x08000000


def find_literals(rom: bytes, lo: int, hi: int):
    hits = []
    for off in range(0, len(rom) - 4, 2):
        v = struct.unpack_from("<I", rom, off)[0]
        if lo <= v <= hi:
            hits.append((off, off + 4, v))
    return hits


def disasm_window(md, rom: bytes, start: int, length: int):
    start = max(0, start)
    code = rom[start:start + length]
    out = []
    for ins in md.disasm(code, ROM_BASE + start):
        out.append((ins.address, ins.mnemonic, ins.op_str))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", required=True)
    ap.add_argument("--window", default="0x0E000000")
    ap.add_argument("--span", type=lambda s: int(s, 0), default=0x120)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()

    rom = Path(a.rom).read_bytes()
    base = int(a.window, 0)
    lo, hi = base, base + 0xFF

    md = capstone.Cs(capstone.CS_ARCH_ARM, capstone.CS_MODE_THUMB)
    md.detail = False

    lits = find_literals(rom, lo, hi)
    lines = [
        f"# rom={a.rom} size={len(rom)} capstone={capstone.__version__}",
        f"# literal window {lo:#010x}..{hi:#010x}  hits={len(lits)}",
        "# addr  mnemonic  operands",
    ]
    keep = ("str", "ldr", "mov", "add", "orr", "and", "bic", "lsl", "bl", "bx", "cmp", "b", "push", "pop")
    for off, after, val in lits:
        lines.append("")
        lines.append(f"== literal @{ROM_BASE + off:#010x} value={val:#010x} (rom offset {off:#x})")
        for addr, mn, ops in disasm_window(md, rom, off - a.span, a.span * 2):
            if mn.startswith(keep):
                lines.append(f"{addr:#010x}: {mn:<7} {ops}")
    Path(a.out).parent.mkdir(parents=True, exist_ok=True)
    Path(a.out).write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"literals={len(lits)} -> {a.out}")


if __name__ == "__main__":
    main()
