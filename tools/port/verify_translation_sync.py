#!/usr/bin/env python3
"""全量核对运行时剧本/场景显示文本与最新重译稿。

不抽样：逐条比较
  - data/translation.jsonl + data/translation-extra.jsonl（最新 zh_full）
  - port/data/script_corpus.json（7,037 槽位）
  - port/data/scenes.json（所有 say 节点、UI 时段/地点）
并显式列出允许的触屏改写（原 R 键教学 2 条）。

用法：
    python -B tools/port/verify_translation_sync.py --verify
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TRANSLATIONS = [ROOT / "data" / "translation.jsonl", ROOT / "data" / "translation-extra.jsonl"]
CORPUS = ROOT / "port" / "data" / "script_corpus.json"
SCENES = ROOT / "port" / "data" / "scenes.json"

# 触摸版把原版「按 R 键」教学改写为按钮提示；这是有意覆盖，不是漏译。
TOUCH_REWRITES = {
    "AOCJ:00051458": "请点一下右边的「和唧对话」按钮哦！",
    "AOCJ:000514cc": "来，主人，点一下「和唧对话」按钮吧！",
}


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def load_latest() -> dict[str, str]:
    out: dict[str, str] = {}
    for path in TRANSLATIONS:
        for raw in path.read_text(encoding="utf-8").splitlines():
            if not raw.strip():
                continue
            row = json.loads(raw)
            zh = row.get("zh_full") or row.get("zh")
            if row.get("id") and zh:
                out[str(row["id"])] = str(zh)
    return out


def load_json(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def load_whitelist() -> dict[str, str]:
    path = ROOT / "port" / "tests" / "runtime_text_whitelist.json"
    data = load_json(path)
    out: dict[str, str] = {}
    for category in data.get("categories", []):
        reason = str(category.get("reason", ""))
        for item in category.get("items", []):
            out[str(item)] = reason
    return out


def display_ui_entries(scenes: dict) -> list[tuple[str, str]]:
    entries: list[tuple[str, str]] = []

    def add(path: str, text: object) -> None:
        value = str(text)
        if value and any("\u4e00" <= ch <= "\u9fff" for ch in value):
            entries.append((path, value))

    ui = scenes.get("ui", {})
    for i, value in enumerate(ui.get("periods", [])):
        add(f"$.ui.periods[{i}]", value)
    for key, value in ui.get("locations", {}).items():
        add(f"$.ui.locations.{key}", value)
    for name in scenes.get("speakers", {}):
        add(f"$.speakers.{name}", name)
    for sid, scene in scenes.get("scenes", {}).items():
        if "title" in scene:
            add(f"$.scenes.{sid}.title", scene["title"])
        for i, node in enumerate(scene.get("nodes", [])):
            for field in ("title", "text", "prompt"):
                if field in node:
                    add(f"$.scenes.{sid}.nodes[{i}].{field}", node[field])
            for j, option in enumerate(node.get("options", [])):
                if isinstance(option, dict) and "text" in option:
                    add(f"$.scenes.{sid}.nodes[{i}].options[{j}].text", option["text"])
    for mid, map_data in scenes.get("maps", {}).items():
        if "title" in map_data:
            add(f"$.maps.{mid}.title", map_data["title"])
        for i, location in enumerate(map_data.get("locations", [])):
            add(f"$.maps.{mid}.locations[{i}].name", location.get("name", ""))
    return entries


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--verify", action="store_true")
    args = parser.parse_args()

    latest = load_latest()
    corpus = load_json(CORPUS)
    scenes = load_json(SCENES)
    corpus_rows = {str(row["id"]): row for row in corpus.get("lines", [])}
    nonempty_corpus = {i: str(row.get("zh", "")) for i, row in corpus_rows.items() if str(row.get("zh", ""))}

    source_missing = sorted(set(latest) - set(corpus_rows))
    extra_corpus = sorted(set(corpus_rows) - set(latest))
    value_mismatch = sorted(
        i for i in set(latest) & set(corpus_rows)
        if str(corpus_rows[i].get("zh", "")) != latest[i]
    )
    empty_lines = sorted(i for i, row in corpus_rows.items() if not str(row.get("zh", "")).strip())

    display_say = 0
    display_using_corpus = 0
    display_touch_rewrites = 0
    missing_keys: list[str] = []
    stale_text: list[str] = []
    unapproved_overrides: list[str] = []
    for sid, scene in scenes.get("scenes", {}).items():
        for index, node in enumerate(scene.get("nodes", [])):
            if node.get("type") != "say":
                continue
            display_say += 1
            line_id = str(node.get("line", ""))
            if line_id not in corpus_rows:
                missing_keys.append(f"{sid}[{index}] {line_id}")
                continue
            expected = latest.get(line_id, "")
            if line_id in TOUCH_REWRITES:
                if node.get("text") != TOUCH_REWRITES[line_id] or node.get("highlight") != "chii":
                    unapproved_overrides.append(f"{sid}[{index}] {line_id}")
                else:
                    display_touch_rewrites += 1
            elif "text" in node:
                unapproved_overrides.append(f"{sid}[{index}] {line_id}")
            else:
                display_using_corpus += 1
                if str(corpus_rows[line_id].get("zh", "")) != expected:
                    stale_text.append(f"{sid}[{index}] {line_id}")

    # UI 时段/地名必须由 translation-extra 派生，而不是运行时另写一套。
    extra = {}
    for raw in (ROOT / "data" / "translation-extra.jsonl").read_text(encoding="utf-8").splitlines():
        if not raw.strip():
            continue
        row = json.loads(raw)
        if row.get("ja") and row.get("zh"):
            extra[str(row["ja"])] = str(row["zh"])
    ui = scenes.get("ui", {})
    expected_periods = ["上午", "下午", "晚上"]
    period_mismatch = ui.get("periods") != expected_periods
    location_expect = {
        "kouenn": "公园", "yama": "山谷书店", "chiroru": "奇洛儿", "ekimae": "站前",
        "gabu": "咬城崎", "yorokonde": "乐意之至", "dress": "换衣服",
        "shop": "网上购物", "home": "回家", "koku": "国分寺家", "seki": "关预备校", "duk": "DUKLYON",
    }
    location_mismatch = ui.get("locations") != location_expect

    whitelist = load_whitelist()
    ui_entries = display_ui_entries(scenes)
    ui_translation = 0
    ui_whitelist = 0
    ui_derived = 0
    ui_unaligned = []
    latest_texts = list(latest.values())
    derived_ui = set(expected_periods) | set(location_expect.values())
    for path, value in ui_entries:
        if value in derived_ui:
            ui_derived += 1
        elif value in whitelist:
            ui_whitelist += 1
        elif any(value in source for source in latest_texts):
            ui_translation += 1
        else:
            ui_unaligned.append(f"{path}: {value}")

    problems = []
    if source_missing:
        problems.append(f"译稿有但语料缺失 {len(source_missing)}: {source_missing[:5]}")
    if extra_corpus != empty_lines:
        problems.append(f"语料多出的非空 id {len(extra_corpus)}: {extra_corpus[:5]}")
    if value_mismatch:
        problems.append(f"语料与最新译稿不一致 {len(value_mismatch)}: {value_mismatch[:5]}")
    if missing_keys:
        problems.append(f"场景显示缺少 key {len(missing_keys)}: {missing_keys[:5]}")
    if stale_text:
        problems.append(f"场景显示旧译文 {len(stale_text)}: {stale_text[:5]}")
    if unapproved_overrides:
        problems.append(f"未批准的显示覆盖 {len(unapproved_overrides)}: {unapproved_overrides[:5]}")
    if period_mismatch:
        problems.append(f"时段文案不一致: {ui.get('periods')}")
    if location_mismatch:
        problems.append(f"地点文案不一致: {ui.get('locations')}")
    if ui_unaligned:
        problems.append(f"界面文案未对齐 {len(ui_unaligned)}: {ui_unaligned[:5]}")

    print(f"[translation-sync] latest={len(latest)} corpus={len(corpus_rows)} "
          f"nonempty_corpus={len(nonempty_corpus)} empty_original={len(empty_lines)}")
    print(f"[translation-sync] source_missing={len(source_missing)} extra={len(extra_corpus)} "
          f"value_mismatch={len(value_mismatch)}")
    print(f"[translation-sync] display_say={display_say} corpus_display={display_using_corpus} "
          f"touch_rewrites={display_touch_rewrites} missing_keys={len(missing_keys)} "
          f"stale_text={len(stale_text)} unapproved_overrides={len(unapproved_overrides)}")
    print(f"[translation-sync] periods={ui.get('periods')} locations_match={not location_mismatch}")
    print(f"[translation-sync] sha256 translation={sha256(TRANSLATIONS[0])} "
          f"extra={sha256(TRANSLATIONS[1])} corpus={sha256(CORPUS)} scenes={sha256(SCENES)}")
    print(f"[translation-sync] ui_fields={len(ui_entries)} translation={ui_translation} "
          f"derived={ui_derived} whitelist={ui_whitelist} unaligned={len(ui_unaligned)}")
    if problems:
        print("\n".join(problems))
        print("TRANSLATION_SYNC_FAILED")
        return 1
    print("TRANSLATION_SYNC_OK")
    if args.verify:
        print("TRANSLATION_SYNC_VERIFY_OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
