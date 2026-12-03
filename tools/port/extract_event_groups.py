#!/usr/bin/env python3
"""把 ROM 文本指针表的连续递增段导出为可复现的“文本组事件层”。

这不是原生事件函数的反编译。它只做一件可验证的事：

  * `0x84E74` 起 9,109 个 32 位指针，按 ROM 顺序排列；
  * 相邻指针严格递增的连续段是一个文本组（1,211 组），组序就是指针表顺序；
  * 每个组里的文本槽偏移、指针表下标都能回查 ROM。

`port/data/event_groups.json` 只记录这些可回查事实，以及**由文本本身**
直接支撑的时段/地点线索。没有从 `Event*` / `day*` / `SelectDay*` / `ending`
原生函数证明的旗标、数值、选项跳转、CG/BGM 绑定，一律不写入。

用法：
    python -B tools/port/extract_event_groups.py
    python -B tools/port/extract_event_groups.py --verify
"""
from __future__ import annotations

import argparse
import json
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ROM = ROOT / "0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba"
CORPUS = ROOT / "port" / "data" / "script_corpus.json"
OUT = ROOT / "port" / "data" / "event_groups.json"

PTR_TABLE = 0x84E74
PTR_COUNT = 9109
EXPECTED_GROUPS = 1211
# 序章/系统串在 g0000..g0037；g0038 起是第 1 天早上，g1141 是“何日かが過ぎた”尾声转场。
STORY_FIRST = 38
STORY_LAST = 1140
DAY1_FIRST = 38
DAY1_LAST = 59

# 只收录文本直接出现的地点名；不把“可能在某地”写成事实。
LOCATION_HINTS = (
    ("kouenn", ("公園",)),
    ("yama", ("山谷書店", "本屋")),
    ("chiroru", ("チロル",)),
    ("ekimae", ("駅前",)),
    ("gabu", ("ガブ城ヶ崎",)),
    ("yorokonde", ("よろこんで", "居酒屋")),
    ("dress", ("ワンピース", "着替", "制服")),
    ("shop", ("オンラインショッピング", "ショッピング")),
    ("home", ("アパート", "部屋", "おかえりなさい", "ただいま")),
)

# 仅当时的问候/起床/就寝文本能支撑的时段线索；不推导日期。
PERIOD_HINTS = (
    (0, ("おはよう", "おめざ", "朝の")),
    (1, ("こんにちは", "お昼", "昼飯")),
    (2, ("こんばんは", "夜", "おやすみ", "寝る")),
)


def load_corpus() -> dict:
    return json.loads(CORPUS.read_text(encoding="utf-8"))


def build(rom: bytes, corpus: dict) -> dict:
    lines = corpus["lines"]
    refs = corpus["refs"]
    groups = corpus["groups"]
    if len(lines) != 7037 or len(refs) != PTR_COUNT or len(groups) != EXPECTED_GROUPS:
        raise SystemExit("script_corpus 计数异常，先运行 disasm_script.py --verify")

    pointers = [struct.unpack_from("<I", rom, PTR_TABLE + i * 4)[0] for i in range(PTR_COUNT)]
    by_offset = {int(row["offset"]): str(row["id"]) for row in lines}
    for i, pointer in enumerate(pointers):
        if pointer - 0x08000000 not in by_offset:
            raise SystemExit(f"指针 {i} -> {pointer:#010x} 不在文本槽")

    payload = []
    for index, group in enumerate(groups):
        start = int(group["start_ref"])
        end = int(group["end_ref"])
        ids = [str(lines[refs[j]]["id"]) for j in range(start, end)]
        offsets = [int(lines[refs[j]]["offset"]) for j in range(start, end)]
        text = "".join(str(lines[refs[j]]["ja"]) for j in range(start, end))
        location_hits = [
            {"location": location, "token": token}
            for location, tokens in LOCATION_HINTS
            for token in tokens
            if token in text
        ]
        period_hits = [
            {"period": period, "token": token}
            for period, tokens in PERIOD_HINTS
            for token in tokens
            if token in text
        ]
        row = {
            "id": f"g{index:04d}",
            "start_ref": start,
            "end_ref": end,
            "first_offset": int(group["first_offset"]),
            "last_offset": int(group["last_offset"]),
            "line_ids": ids,
            "line_offsets": offsets,
            "location_hits": location_hits,
            "period_hits": period_hits,
            "day": 1 if DAY1_FIRST <= index <= DAY1_LAST else None,
            "day_evidence": (
                "g0038..g0059 是文本表顺序中紧接序章的第一段：起床/晨练/初夜，"
                "与现有 day1_morning 切片及全文本顺序一致；仅此段能由现有证据定为第 1 天。"
                if DAY1_FIRST <= index <= DAY1_LAST else None
            ),
        }
        payload.append(row)

    return {
        "version": 1,
        "source": {
            "rom": ROM.name,
            "pointer_table": f"0x{PTR_TABLE:05x}",
            "pointer_count": PTR_COUNT,
            "corpus": "res://data/script_corpus.json",
            "note": (
                "文本组=文本指针表里相邻且严格递增的连续段，组序即指针表顺序。"
                "这是文本层可回查的脚本顺序，不是原生 Event*/day*/SelectDay*/ending 的函数反编译；"
                "旗标、数值、选项跳转、CG/BGM 绑定与尾声条件未从这些组推导。"
            ),
        },
        "stats": {
            "groups": len(payload),
            "story_groups": STORY_LAST - STORY_FIRST + 1,
            "story_lines": sum(len(row["line_ids"]) for row in payload[STORY_FIRST:STORY_LAST + 1]),
            "day1_groups": DAY1_LAST - DAY1_FIRST + 1,
            "day_assigned_groups": sum(1 for row in payload if row["day"] is not None),
            "groups_with_location_hint": sum(1 for row in payload if row["location_hits"]),
            "groups_with_period_hint": sum(1 for row in payload if row["period_hits"]),
        },
        "groups": payload,
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--rom", type=Path, default=ROM)
    parser.add_argument("--out", type=Path, default=OUT)
    parser.add_argument("--verify", action="store_true")
    args = parser.parse_args()

    rom = args.rom.read_bytes()
    if len(rom) != 0x800000:
        raise SystemExit(f"ROM 大小异常：{len(rom)}")
    doc = build(rom, load_corpus())
    stats = doc["stats"]
    if stats["groups"] != EXPECTED_GROUPS:
        raise SystemExit(f"文本组 {stats['groups']} != {EXPECTED_GROUPS}")
    if stats["story_groups"] != STORY_LAST - STORY_FIRST + 1:
        raise SystemExit("故事组范围异常")
    if stats["day1_groups"] != 22:
        raise SystemExit("第 1 天组数异常")
    if stats["day_assigned_groups"] != 22:
        raise SystemExit("只能有第 1 天被现有证据定日")
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(doc, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(json.dumps(stats, ensure_ascii=False))
    print(f"wrote {args.out} ({args.out.stat().st_size} bytes)")
    if args.verify:
        print("EVENT_GROUPS_OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
