#!/usr/bin/env python3
"""用 BizHawk 存档读取“进入场景时”的当前文本槽指针，回查文本组。

这不是事件函数反编译；它只回答一个可复现的问题：某个 QA 存档停在某句台词时，
`0x03003400` 指向哪个文本槽，从而落在 event_groups.json 的哪一组。

用法：
    python -B tools/port/probe_state_slots.py \
        local/full-qa/cleanwalkb-d02-02-entered.state ...

输出 `local/analysis/state_slots.json`，并打印每个存档的槽偏移/行/候选组。
"""
from __future__ import annotations

import argparse
import json
import re
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
EMU = ROOT / "emulator" / "bizhawk" / "EmuHawk.exe"
ROM = ROOT / "0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba"
CORPUS = ROOT / "port" / "data" / "script_corpus.json"
GROUPS = ROOT / "port" / "data" / "event_groups.json"
OUT = ROOT / "local" / "analysis" / "state_slots.json"

LUA = """local out = assert(io.open("__OUT__", "w"))
local ok, slot = pcall(memory.read_u32_le, 0x03003400, "System Bus")
if ok then
  out:write(string.format("slot=%08x\\n", slot))
  out:write(string.format("offset=%05x\\n", slot - 0x08000000))
end
for _, addr in ipairs({0x03003cde, 0x03003cdf, 0x03004681}) do
  local okb, b = pcall(memory.read_u8, addr, "System Bus")
  if okb then out:write(string.format("u8_%08x=%02x\\n", addr, b)) end
end
out:close()
client.exit()
"""


def load_corpus() -> tuple[dict[int, str], dict[str, list[str]]]:
    corpus = json.loads(CORPUS.read_text(encoding="utf-8"))
    by_offset = {int(row["offset"]): str(row["id"]) for row in corpus["lines"]}
    groups = json.loads(GROUPS.read_text(encoding="utf-8"))["groups"]
    by_line: dict[str, list[str]] = {}
    for group in groups:
        for line_id in group["line_ids"]:
            by_line.setdefault(str(line_id), []).append(str(group["id"]))
    return by_offset, by_line


def probe(state: Path) -> dict:
    with tempfile.NamedTemporaryFile("w", suffix=".txt", delete=False, encoding="utf-8") as fh:
        result_path = Path(fh.name)
    lua_path = ROOT / "local" / "analysis" / "probe_slot.lua"
    lua_path.write_text(LUA.replace("__OUT__", str(result_path).replace("\\", "/")), encoding="utf-8")
    try:
        subprocess.run(
            [str(EMU), "--chromeless", "--load-state", str(state), "--lua", str(lua_path), str(ROM)],
            cwd=str(ROOT), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            timeout=45, check=False,
        )
        text = result_path.read_text(encoding="utf-8", errors="replace")
    except subprocess.TimeoutExpired:
        text = ""
    finally:
        result_path.unlink(missing_ok=True)
    row: dict[str, object] = {"state": str(state), "lua": text.strip().splitlines()}
    for line in text.splitlines():
        if "=" in line:
            key, value = line.split("=", 1)
            row[key] = value
    return row


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("states", nargs="+", type=Path)
    parser.add_argument("--out", type=Path, default=OUT)
    args = parser.parse_args()
    by_offset, by_line = load_corpus()
    rows = []
    for state in args.states:
        row = probe(state)
        offset = row.get("offset")
        if isinstance(offset, str):
            off = int(offset, 16) + 4  # 0x03003400 指向槽前 4 字节
            row["line_offset"] = f"{off:05x}"
            row["line"] = by_offset.get(off)
            row["groups"] = by_line.get(str(row["line"]), [])
        match = re.search(r"d(\d{2})", state.name)
        row["state_day"] = int(match.group(1)) if match else None
        rows.append(row)
        print(json.dumps(row, ensure_ascii=False))
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps({"version": 1, "rows": rows}, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"wrote {args.out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
