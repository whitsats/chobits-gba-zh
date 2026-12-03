#!/usr/bin/env python3
"""把 VM handler 反汇编成带注释的清单（临时分析工具）。"""
from __future__ import annotations
import struct, sys
from pathlib import Path
from capstone import Cs, CS_ARCH_ARM, CS_MODE_THUMB

ROOT = Path(__file__).resolve().parents[2]
ROM = ROOT / "0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba"
SYMS_BASE = 0x4D140
SYMS_COUNT = 460
TEXT_LO, TEXT_HI = 0x0804EE00, 0x08084E72
SYM_LO, SYM_HI = 0x0808DCC8, 0x08094000


def cstr(rom: bytes, addr: int) -> str | None:
    off = addr - 0x08000000
    if not (0 <= off < len(rom)):
        return None
    end = rom.find(b"\0", off)
    if end < 0 or end - off > 64:
        return None
    raw = rom[off:end]
    if not raw or any(c < 32 or c >= 127 for c in raw):
        return None
    return raw.decode("ascii")


def load_syms(rom: bytes):
    syms = {}
    for i in range(SYMS_COUNT):
        off = SYMS_BASE + i * 16
        ident, flags, argc, p1, p2 = struct.unpack_from("<IHHII", rom, off)
        name = cstr(rom, p2)
        if name:
            syms[0x08000000 + (ident & ~1)] = (name, flags, argc, p1)
    return syms


def nearest(syms, addr):
    best = None
    for a, info in syms.items():
        if a <= addr and (best is None or a > best[0]):
            best = (a, info)
    if best and addr - best[0] <= 0x100:
        return best[1][0]
    return None


def main():
    a = int(sys.argv[1], 16)
    b = int(sys.argv[2], 16)
    rom = ROM.read_bytes()
    syms = load_syms(rom)
    md = Cs(CS_ARCH_ARM, CS_MODE_THUMB)
    for ins in md.disasm(rom[a:b], 0x08000000 + a):
        extra = ""
        if ins.mnemonic == "bl":
            tgt = int(ins.op_str.lstrip("#"), 16)
            nm = syms.get(tgt)
            if not nm:
                near = nearest(syms, tgt)
                nm = (near or "?") + f" @{tgt:#x}"
            else:
                nm = nm[0]
            extra = f"  ; {nm}"
        elif ins.mnemonic == "ldr" and "[pc," in ins.op_str:
            try:
                imm = int(ins.op_str.split("#")[-1].rstrip("]"), 16)
                pc = (ins.address + 4) & ~3
                tgt = pc + imm
                val = struct.unpack_from("<I", rom, tgt - 0x08000000)[0]
                note = ""
                if TEXT_LO <= val < TEXT_HI:
                    note = " TEXT"
                elif val in syms:
                    note = f" SYM:{syms[val][0]}"
                elif SYM_LO <= val < SYM_HI:
                    note = " SYMREC"
                elif 0x02000000 <= val < 0x02040000:
                    note = " EWRAM"
                elif 0x03000000 <= val < 0x03008000:
                    note = " IWRAM"
                extra = f"  ; [{tgt:#x}]={val:#010x}{note}"
            except Exception:
                pass
        print(f"{ins.address:08x}: {ins.mnemonic:8s} {ins.op_str}{extra}")


if __name__ == "__main__":
    main()
