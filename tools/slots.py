"""导出 GBA 文本槽位清单。

结构（已实测）：
  0x4ee00-0x84e72  文本区，Shift-JIS，NUL 结尾，4 字节对齐
  0x84e74-0x8dcc8  指针表，9109 条 0x08000000 基址指针，全部指向字符串起始

每个指针条目 = 一条消息（内部用 0x0A 换行）。多个条目可共享同一字符串。

输出 data/text-index.jsonl，一行一个唯一字符串，按偏移排序，id 稳定。
"""

from __future__ import annotations

import argparse
import hashlib
import json
import struct
from pathlib import Path

ROM_PATH = Path(__file__).resolve().parent.parent / "0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba"
OUT_PATH = Path(__file__).resolve().parent.parent / "data" / "text-index.jsonl"

TEXT_LO = 0x4EE00
TEXT_HI = 0x84E72
PTR_LO = 0x84E74
PTR_HI = 0x8DCC8


def read_rom(path: Path) -> bytes:
    return path.read_bytes()


def load_pointers(rom: bytes) -> list[int]:
    ptrs = []
    for off in range(PTR_LO, PTR_HI, 4):
        v = struct.unpack_from("<I", rom, off)[0]
        t = v - 0x08000000
        if not (TEXT_LO <= t < TEXT_HI):
            raise ValueError(f"指针表在 {off:#x} 处中断：{v:#010x}")
        ptrs.append(t)
    return ptrs


def read_string(rom: bytes, off: int) -> bytes:
    end = rom.find(b"\x00", off)
    if end < 0:
        raise ValueError(f"{off:#x} 处字符串未终止")
    return rom[off:end]


def control_codes(raw: bytes) -> list[str]:
    """记录除换行外的控制字节（Shift-JIS 双字节的首字节 >= 0x81，不会误判）。"""
    return [f"{b:02x}" for b in raw if b < 0x20 and b != 0x0A]


def slot_kind(off: int) -> str:
    if off < 0x4EEDC:
        return "table"
    if off < 0x4F000:
        return "system"
    return "script"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", type=Path, default=ROM_PATH)
    ap.add_argument("--out", type=Path, default=OUT_PATH)
    args = ap.parse_args()

    rom = read_rom(args.rom)
    ptrs = load_pointers(rom)

    counts: dict[int, int] = {}
    for t in ptrs:
        counts[t] = counts.get(t, 0) + 1

    rows = []
    for off in sorted(counts):
        raw = read_string(rom, off)
        try:
            text = raw.decode("shift_jis")
        except UnicodeDecodeError:
            text = raw.decode("shift_jis", "replace")
        rows.append(
            {
                "id": f"AOCJ:{off:08x}",
                "offset": off,
                "byte_len": len(raw),
                "source_sha256": hashlib.sha256(raw).hexdigest(),
                "source_ja": text,
                "ref_count": counts[off],
                "control_codes": control_codes(raw),
                "slot_kind": slot_kind(off),
            }
        )

    args.out.parent.mkdir(parents=True, exist_ok=True)
    with args.out.open("w", encoding="utf-8", newline="\n") as f:
        for r in rows:
            f.write(json.dumps(r, ensure_ascii=False) + "\n")

    total_bytes = sum(r["byte_len"] for r in rows)
    shared = sum(1 for r in rows if r["ref_count"] > 1)
    print(f"指针条目 {len(ptrs)}，唯一字符串 {len(rows)}，共享 {shared} 个")
    print(f"文本字节 {total_bytes}，最大长度 {max(r['byte_len'] for r in rows)}")
    print(f"控制符串 {sum(1 for r in rows if r['control_codes'])} 个")
    kinds: dict[str, int] = {}
    for r in rows:
        kinds[r["slot_kind"]] = kinds.get(r["slot_kind"], 0) + 1
    print("分类:", kinds)
    print(f"写出 {args.out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
