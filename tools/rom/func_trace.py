#!/usr/bin/env python3
"""从 SRAM 基址 literal 向上找 Thumb 函数入口，再反汇编函数体，定位写 base+偏移 的指令。

用法:
    python tools/rom/func_trace.py --rom local/build/v094a.gba \
        --literals 0x08160C18,0x085103F6,0x08511638,0x0851163E,0x08512BE8,0x085314CE \
        --out docs/quality/evidence/disasm-funcs.txt

做法:
  1. 以 literal 地址为中心向前最多 0x600 字节，找 0xB5xx（push {…, lr}）作为候选函数入口；
  2. 从入口线性反汇编到 literal 之后 0x80 字节；
  3. 只保留访问 [reg, #0x30]/[reg, #0x3F]/[reg, #0x38] 或 str/strb 的行，并标注命中行号。
"""
from __future__ import annotations

import argparse
import struct
from pathlib import Path

import capstone

ROM_BASE = 0x08000000
FLD_ST = capstone.CS_ARCH_ARM, capstone.CS_MODE_THUMB


def find_entry(rom: bytes, addr: int, back: int = 0x600):
    off = addr - ROM_BASE
    lo = max(0, off - back)
    cands = []
    for o in range(lo, off, 2):
        if (rom[o + 1] & 0xF8) == 0xB0 and (rom[o + 1] & 0x0F) != 0:  # push {..., lr}
            if struct.unpack_from("<H", rom, o)[0] & 0x0100:  # lr bit
                cands.append(o)
    return cands[-1] if cands else None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", required=True)
    ap.add_argument("--literals", required=True)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()

    rom = Path(a.rom).read_bytes()
    md = capstone.Cs(*FLD_ST)
    lines = [f"# rom={a.rom} capstone={capstone.__version__}", ""]

    for tok in a.literals.split(","):
        addr = int(tok.strip(), 0)
        entry = find_entry(rom, addr)
        lines.append(f"== literal @{addr:#010x}")
        if entry is None:
            lines.append("   （向前 0x600 内没找到 push {…,lr}，可能不是函数指针池或入口在更前面）")
            lines.append("")
            continue
        lines.append(f"   entry @{ROM_BASE + entry:#010x} (literal-{addr - (ROM_BASE + entry):#x})")
        code = rom[entry:addr - ROM_BASE + 0x80]
        hits = 0
        for ins in md.disasm(code, ROM_BASE + entry):
            ops = ins.op_str
            interesting = (
                ins.mnemonic.startswith("str") or ins.mnemonic.startswith("ldr")
                or "#0x30" in ops or "#0x3f" in ops or "#0x38" in ops
            )
            if interesting:
                lines.append(f"   {ins.address:#010x}: {ins.mnemonic:<7} {ops}")
                if "#0x30" in ops or "#0x3f" in ops or "#0x38" in ops:
                    hits += 1
                    lines.append("   ^^^ 命中存档字段偏移")
        lines.append(f"   # 字段偏移命中 {hits} 处")
        lines.append("")

    Path(a.out).parent.mkdir(parents=True, exist_ok=True)
    Path(a.out).write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("->", a.out)


if __name__ == "__main__":
    main()
