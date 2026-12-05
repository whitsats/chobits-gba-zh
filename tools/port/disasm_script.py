#!/usr/bin/env python3
"""把 ROM 的文本指针表与 7,037 条槽位导出成 Godot 运行时可读的剧本语料。

这不是完整的事件反汇编：事件/日程/尾声是 0x32 VM 入口，字节码与条件由 `tools/port/disasm_event_vm.py` 解出并写入 `port/data/event_vm.json`（`days` 1–14 为 `vm_decoded`，10 个尾声条件来自 END 块）；背景/CG/BGM 的资源 index 仍保留为显式 unknown。
本工具只负责已经可验证的那一层——**文本指针的引用顺序**：

  1. `0x84E74` 起 9,109 个 32 位指针（`tools/build.py` 的 PTR_TABLE）；
  2. 每个指针都精确指向一个 7,037 槽位中的文本槽（实测 9,109/9,109）；
  3. 指针表中相邻且严格递增的连续段，是一个可复现的“文本组”（1,211 组）。

产物 `port/data/script_corpus.json`：
  - `lines`   按 ROM 偏移排序的槽位（id / offset / ja / zh / controls / refs）
  - `refs`    9,109 个指针，值为 `lines` 下标
  - `groups`  连续递增段（start_ref / end_ref / first_offset / last_offset）
  - `stats`   供无头检查断言的计数

用法：
    python -B tools/port/disasm_script.py
    python -B tools/port/disasm_script.py --verify
"""
from __future__ import annotations

import argparse
import json
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_ROM = ROOT / "0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba"
TEXT_INDEX = ROOT / "data" / "text-index.jsonl"
TRANSLATION = ROOT / "data" / "translation.jsonl"
TRANSLATION_EXTRA = ROOT / "data" / "translation-extra.jsonl"
OUT = ROOT / "port" / "data" / "script_corpus.json"

PTR_TABLE = 0x84E74
PTR_COUNT = 9109
EXPECTED_LINES = 7037
EXPECTED_TRANSLATIONS = 7036  # 原版有 1 个空槽，保持为空
EXPECTED_GROUPS = 1211


def load_translations() -> dict[str, str]:
    merged: dict[str, str] = {}
    for path in (TRANSLATION, TRANSLATION_EXTRA):
        if not path.exists():
            continue
        for line in path.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            row = json.loads(line)
            zh = row.get("zh_full") or row.get("zh")
            if row.get("id") and zh:
                merged[row["id"]] = zh
    return merged


def build(rom: bytes, index: list[dict], translations: dict[str, str]) -> dict:
    lines = sorted(index, key=lambda row: row["offset"])
    by_offset = {int(row["offset"]): i for i, row in enumerate(lines)}

    pointers = [struct.unpack_from("<I", rom, PTR_TABLE + i * 4)[0] for i in range(PTR_COUNT)]
    refs: list[int] = []
    for pointer in pointers:
        offset = pointer - 0x08000000
        if offset not in by_offset:
            raise SystemExit(f"指针 {pointer:#010x} 没有对应文本槽")
        refs.append(by_offset[offset])

    groups: list[dict] = []
    start = 0
    for i in range(1, PTR_COUNT + 1):
        if i == PTR_COUNT or refs[i] < refs[i - 1]:
            indices = refs[start:i]
            groups.append({
                "id": f"g{len(groups):04d}",
                "start_ref": start,
                "end_ref": i,
                "first_offset": int(lines[indices[0]]["offset"]),
                "last_offset": int(lines[indices[-1]]["offset"]),
            })
            start = i

    payload_lines = []
    for i, row in enumerate(lines):
        sid = str(row["id"])
        payload_lines.append({
            "id": sid,
            "offset": int(row["offset"]),
            "ja": str(row.get("source_ja", "")),
            "zh": translations.get(sid, ""),
            "controls": list(row.get("control_codes") or []),
            "refs": 0,
        })
    for index_in_lines in refs:
        payload_lines[index_in_lines]["refs"] += 1

    control_counts: dict[str, int] = {}
    for row in payload_lines:
        for code in row["controls"]:
            control_counts[str(code)] = control_counts.get(str(code), 0) + 1

    return {
        "version": 1,
        "source": {
            "rom": DEFAULT_ROM.name,
            "pointer_table": f"0x{PTR_TABLE:05x}",
            "pointer_count": PTR_COUNT,
            "note": "文本指针引用顺序；事件/日程/尾声的字节码与条件在 event_vm.json（由 disasm_event_vm.py 生成），背景/CG/BGM 的资源 index 仍为显式 unknown，均不在本文件内。",
        },
        "stats": {
            "lines": len(payload_lines),
            "translations": sum(1 for row in payload_lines if row["zh"]),
            "refs": len(refs),
            "groups": len(groups),
            "duplicate_refs": len(refs) - len(payload_lines),
            "control_counts": control_counts,
        },
        "lines": payload_lines,
        "refs": refs,
        "groups": groups,
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--rom", type=Path, default=DEFAULT_ROM)
    parser.add_argument("--out", type=Path, default=OUT)
    parser.add_argument("--verify", action="store_true", help="检查固定计数后退出")
    args = parser.parse_args()

    rom = args.rom.read_bytes()
    if len(rom) != 0x800000:
        raise SystemExit(f"ROM 大小异常：{len(rom)}")
    index = [json.loads(line) for line in TEXT_INDEX.read_text(encoding="utf-8").splitlines() if line.strip()]
    translations = load_translations()

    corpus = build(rom, index, translations)
    stats = corpus["stats"]
    if stats["lines"] != EXPECTED_LINES:
        raise SystemExit(f"文本槽 {stats['lines']} != {EXPECTED_LINES}")
    if stats["refs"] != PTR_COUNT:
        raise SystemExit(f"引用 {stats['refs']} != {PTR_COUNT}")
    if stats["groups"] != EXPECTED_GROUPS:
        raise SystemExit(f"文本组 {stats['groups']} != {EXPECTED_GROUPS}")
    if stats["translations"] != EXPECTED_TRANSLATIONS:
        raise SystemExit(f"译文 {stats['translations']} != {EXPECTED_TRANSLATIONS}")

    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(corpus, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(json.dumps(stats, ensure_ascii=False))
    print(f"wrote {args.out} ({args.out.stat().st_size} bytes)")
    if args.verify:
        print("DISASM_SCRIPT_OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
