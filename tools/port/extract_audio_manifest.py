#!/usr/bin/env python3
"""从 ROM 内的开发期符号名导出 G5 音频清单（本工具只生成目录）。

符号名表位于 `0x8DCC8` 起，包含 `B01_BGM01`、`S09_Pause`、`V01_Chi`
这类原版内部名。它们能证明原版声音鉴赏的条目集合，但不含音频数据。
清单生成后，用 `tools/port/extract_rom_audio.py` 从原版 ROM 数字直采成品音频。

产物 `port/data/audio_manifest.json`：
  - `bgm`    B##_BGM##（B05 在原版符号表中不存在，不补造）
  - `se`     S##_名称
  - `voice`  V##_名称（V04 有两个变体，按完整名保留）

用法：
    python -B tools/port/extract_audio_manifest.py
    python -B tools/port/extract_audio_manifest.py --verify
"""
from __future__ import annotations

import argparse
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_ROM = ROOT / "0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba"
OUT = ROOT / "port" / "data" / "audio_manifest.json"

SYMBOL_START = 0x8DCC8
SYMBOL_END = 0x94500
EXPECTED_BGM = 19  # B01-B04, B06-B20（无 B05）
EXPECTED_SE = 24
EXPECTED_VOICE = 20

BGM_RE = re.compile(r"^B(\d{2})_BGM(\d{2})$")
SE_RE = re.compile(r"^S(\d{2})_(.+)$")
VOICE_RE = re.compile(r"^V(\d{2})_(.+)$")


def read_names(rom: bytes) -> list[str]:
    names: list[str] = []
    for match in re.finditer(rb"[ -~]{5,}\x00", rom[SYMBOL_START:SYMBOL_END]):
        names.append(match.group()[:-1].decode("ascii"))
    return names


def build(names: list[str]) -> dict:
    bgm = []
    se = []
    voice = []
    for name in names:
        m = BGM_RE.match(name)
        if m:
            bgm.append({"id": f"B{m.group(1)}", "track": int(m.group(2)), "name": name})
            continue
        m = SE_RE.match(name)
        if m:
            se.append({"id": f"S{m.group(1)}", "name": name, "label": m.group(2)})
            continue
        m = VOICE_RE.match(name)
        if m:
            voice.append({"id": f"V{m.group(1)}", "name": name, "label": m.group(2)})

    bgm.sort(key=lambda row: row["track"])
    se.sort(key=lambda row: int(row["id"][1:]))
    voice.sort(key=lambda row: (int(row["id"][1:]), row["name"]))
    present = {row["track"] for row in bgm}
    absent = [f"B{track:02d}" for track in range(1, 21) if track not in present]
    return {
        "version": 1,
        "source": {
            "rom": DEFAULT_ROM.name,
            "table": f"0x{SYMBOL_START:05x}",
            "note": "原版开发期符号名；成品音频由 extract_rom_audio.py 从 ROM 声音鉴赏数字直采。",
        },
        "notes": [
            "B05 在原版符号表中不存在，未补造。",
            "B06_BGM06_count 是计数器符号，不是曲目，已排除。",
            "V04 有两个变体（Okaeri1 / Okaeri2），按完整名保留。",
        ],
        "bgm": bgm,
        "se": se,
        "voice": voice,
        "counts": {"bgm": len(bgm), "se": len(se), "voice": len(voice), "absent_bgm": absent},
        "audio_files": "port/audio/{bgm,se,voice}/<name>.ogg，由 extract_rom_audio.py 从原版 ROM 数字直采",
    }


def verify(payload: dict) -> list[str]:
    problems: list[str] = []
    counts = payload["counts"]
    if counts["bgm"] != EXPECTED_BGM:
        problems.append(f"BGM {counts['bgm']} != {EXPECTED_BGM}")
    if counts["se"] != EXPECTED_SE:
        problems.append(f"SE {counts['se']} != {EXPECTED_SE}")
    if counts["voice"] != EXPECTED_VOICE:
        problems.append(f"VOICE {counts['voice']} != {EXPECTED_VOICE}")
    if counts["absent_bgm"] != ["B05"]:
        problems.append(f"缺失 BGM 列表异常：{counts['absent_bgm']}")
    for group in ("bgm", "se", "voice"):
        names = [row["name"] for row in payload[group]]
        if len(names) != len(set(names)):
            problems.append(f"{group} 有重名条目")
        if names != sorted(names, key=lambda n: (n[0], int(n[1:3]), n)):
            problems.append(f"{group} 未按编号排序")
    return problems


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--rom", type=Path, default=DEFAULT_ROM)
    parser.add_argument("--out", type=Path, default=OUT)
    parser.add_argument("--verify", action="store_true")
    args = parser.parse_args()

    rom = args.rom.read_bytes()
    if len(rom) != 0x800000:
        raise SystemExit(f"ROM 大小异常：{len(rom)}")
    payload = build(read_names(rom))
    problems = verify(payload)
    if problems:
        raise SystemExit("\n".join(problems))

    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(payload["counts"], ensure_ascii=False))
    print(f"wrote {args.out} ({args.out.stat().st_size} bytes)")
    if args.verify:
        print("EXTRACT_AUDIO_MANIFEST_OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
