"""扫描 ROM 中未压缩的 Shift-JIS 字符串，并统计槽位对齐。

用法：
    python -B -m tools.text_scan [--rom 路径] [--out 输出] [--min-chars 4]

ROM 里既有真正的文本，也有图形/压缩数据碰巧构成的双字节序列；本工具只做
原始扫描，结果需要人工按上下文复核。输出 JSONL 每行一条：

    {"offset": 323200, "offset_hex": "0x4ee80", "chars": 2,
     "bytes": 4, "align4": 0, "text": "東京"}
"""

from __future__ import annotations

import argparse
import collections
import json
from pathlib import Path

from tools.rom import ROM_PATH, read_rom

DEFAULT_OUT = Path("local/analysis/sjis-strings.jsonl")


def is_lead(byte: int) -> bool:
    return 0x81 <= byte <= 0x9F or 0xE0 <= byte <= 0xEF


def is_trail(byte: int) -> bool:
    return 0x40 <= byte <= 0x7E or 0x80 <= byte <= 0xFC


def decodes(pair: bytes) -> bool:
    try:
        pair.decode("shift_jis")
    except UnicodeDecodeError:
        return False
    return True


def scan(rom: bytes, min_chars: int) -> list[tuple[int, bytes]]:
    runs: list[tuple[int, bytes]] = []
    size = len(rom)
    index = 0
    while index < size - 1:
        if not (is_lead(rom[index]) and is_trail(rom[index + 1])):
            index += 1
            continue
        start = index
        cursor = index
        while (
            cursor < size - 1
            and is_lead(rom[cursor])
            and is_trail(rom[cursor + 1])
            and decodes(rom[cursor : cursor + 2])
        ):
            cursor += 2
        if (cursor - start) // 2 >= min_chars:
            runs.append((start, rom[start:cursor]))
            index = cursor
        else:
            index = start + 1
    return runs


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rom", type=Path, default=ROM_PATH)
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    parser.add_argument("--min-chars", type=int, default=4)
    args = parser.parse_args(argv)

    rom = read_rom(args.rom)
    runs = scan(rom, args.min_chars)

    args.out.parent.mkdir(parents=True, exist_ok=True)
    with args.out.open("w", encoding="utf-8") as handle:
        for offset, raw in runs:
            record = {
                "offset": offset,
                "offset_hex": f"0x{offset:x}",
                "chars": len(raw) // 2,
                "bytes": len(raw),
                "align4": offset % 4,
                "text": raw.decode("shift_jis"),
            }
            handle.write(json.dumps(record, ensure_ascii=False) + "\n")

    total = sum(len(raw) for _, raw in runs)
    alignment = collections.Counter(offset % 4 for offset, _ in runs)
    per_64k = collections.Counter(offset // 0x10000 for offset, _ in runs)
    dense = [block for block, count in per_64k.items() if count >= 100]

    print(f"字符串    {len(runs):,} 条（≥{args.min_chars} 字）")
    print(f"字节      {total:,}")
    if runs:
        print(f"范围      0x{runs[0][0]:x} – 0x{runs[-1][0] + len(runs[-1][1]):x}")
    print(f"4 字节对齐  {dict(sorted(alignment.items()))}")
    print(f"密集 64KB 块 {[f'0x{b * 0x10000:x}' for b in sorted(dense)]}")
    print(f"输出      {args.out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
