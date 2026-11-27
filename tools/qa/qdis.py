import sys, struct
from pathlib import Path
from capstone import *
rom = Path("0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba").read_bytes()
md_t = Cs(CS_ARCH_ARM, CS_MODE_THUMB); md_t.detail=False
md_a = Cs(CS_ARCH_ARM, CS_MODE_ARM)
def dump(start, end, mode="thumb"):
    md = md_t if mode=="thumb" else md_a
    print(f"=== {start:08x}..{end:08x} ({mode}) ===")
    code = rom[start:end]
    for i in md.disasm(code, 0x08000000+start):
        print(f"{i.address:08x}: {i.mnemonic}\t{i.op_str}")
if __name__ == "__main__":
    a=int(sys.argv[1],16); b=int(sys.argv[2],16)
    dump(a,b, sys.argv[3] if len(sys.argv)>3 else "thumb")
