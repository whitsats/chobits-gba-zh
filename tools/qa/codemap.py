"""按窗口统计 Thumb/ARM 可解码率，划出 ROM 里的真实代码区。

用法：python -B tools/qa/codemap.py [--window 128] [--min-blocks 4]
输出：每段的起止偏移、模式、平均得分，以及总分。
"""

from __future__ import annotations

import sys
from pathlib import Path

from capstone import CS_ARCH_ARM, CS_MODE_ARM, CS_MODE_THUMB, Cs

ROOT = Path(__file__).resolve().parents[2]
ROM = ROOT / "0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba"

# 明显不像指令的助记符（capstone 会把数据解成这些）
BAD = {"undefined", "udf", "svc", "bkpt", "hlt", "mcr", "mrc", "mcrr", "mrrc",
       "cdp", "ldc", "stc", "ldmib", "stmib"}


def score(md, code: bytes, base: int):
    n = 0
    bad = 0
    end = 0
    for ins in md.disasm(code, base):
        n += 1
        end = ins.address + ins.size - base
        if ins.mnemonic in BAD:
            bad += 1
    if n == 0:
        return 0.0, 0
    return (n - bad) / n, end


def main() -> int:
    win = 128
    for i, a in enumerate(sys.argv):
        if a == "--window":
            win = int(sys.argv[i + 1])
    rom = ROM.read_bytes()
    md_t = Cs(CS_ARCH_ARM, CS_MODE_THUMB)
    md_a = Cs(CS_ARCH_ARM, CS_MODE_ARM)
    segs = []
    cur = None
    total_code = 0
    for off in range(0, len(rom) - win, win):
        code = rom[off : off + win]
        if code.count(0) > win * 0.5 or len(set(code)) < 12:
            s_t = s_a = 0.0
        else:
            s_t, end_t = score(md_t, code, 0x08000000 + off)
            s_a, end_a = score(md_a, code, 0x08000000 + off)
            # 恰好解到窗口末尾才算“整齐”
            if end_t != win:
                s_t *= 0.5
            if end_a != win:
                s_a *= 0.5
        s, mode = (s_t, "thumb") if s_t >= s_a else (s_a, "arm")
        ok = s >= 0.85
        if ok:
            total_code += win
        if cur and cur["mode"] == mode and cur["end"] == off and ok:
            cur["end"] = off + win
            cur["score"] += s
            cur["blocks"] += 1
        elif ok:
            if cur:
                segs.append(cur)
            cur = {"start": off, "end": off + win, "mode": mode, "score": s, "blocks": 1}
        else:
            if cur:
                segs.append(cur)
            cur = None
    if cur:
        segs.append(cur)
    segs = [s for s in segs if s["end"] - s["start"] >= 1024]
    print(f"window={win} code_bytes={total_code} ({total_code*100//len(rom)}%) segments={len(segs)}")
    for s in segs:
        avg = s["score"] / s["blocks"]
        print(f"{s['start']:08x}-{s['end']:08x} {s['mode']:5s} {s['end']-s['start']:7d}B avg={avg:.3f}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
