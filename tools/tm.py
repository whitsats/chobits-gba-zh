"""父项目译稿复用（翻译记忆）。

来源 ../../../data/translation_pc.jsonl（13,011 条已审，含日文原文 ja）。
索引与候选写入 local/analysis/，可再生，不入库。

用法：
  python -B -m tools.tm index
  python -B -m tools.tm match [--fuzzy 0.80]
"""

from __future__ import annotations

import argparse
import difflib
import json
import re
import unicodedata
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PARENT_TM = ROOT.parent / "data" / "translation_pc.jsonl"
INDEX_PATH = ROOT / "local" / "analysis" / "tm-index.jsonl"
MATCH_PATH = ROOT / "local" / "analysis" / "tm-match.jsonl"
TEXT_INDEX = ROOT / "data" / "text-index.jsonl"

_PUNCT = str.maketrans({"～": "〜", "−": "-", "–": "-", "—": "-", "‐": "-", "･": "・"})


def normalize(s: str) -> str:
    """去空白、统一标点；不做假名/汉字转换。"""
    s = unicodedata.normalize("NFKC", s)
    s = s.translate(_PUNCT)
    return re.sub(r"\s+", "", s)


def load_parent() -> list[dict]:
    rows = []
    with PARENT_TM.open(encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line:
                rows.append(json.loads(line))
    return rows


def pick(row: dict) -> str | None:
    for k in ("zh", "pc_zh", "ps2_zh"):
        v = (row.get(k) or "").strip()
        if v:
            return v
    return None


def cmd_index(args: argparse.Namespace) -> int:
    rows = load_parent()
    groups: dict[str, list[dict]] = defaultdict(list)
    for r in rows:
        ja = r.get("ja") or ""
        if not ja.strip():
            continue
        groups[normalize(ja)].append(r)

    out = INDEX_PATH
    out.parent.mkdir(parents=True, exist_ok=True)
    with out.open("w", encoding="utf-8", newline="\n") as f:
        for key, items in groups.items():
            best = items[0]
            for it in items[1:]:
                if it.get("zh") and not best.get("zh"):
                    best = it
            zh = pick(best)
            if not zh:
                continue
            f.write(
                json.dumps(
                    {
                        "key": key,
                        "ja": best["ja"],
                        "zh": zh,
                        "tm_id": best["id"],
                        "character": best.get("character"),
                        "dups": len(items),
                    },
                    ensure_ascii=False,
                )
                + "\n"
            )
    print(f"父项目 {len(rows)} 条，唯一规范化句 {len(groups)}，写出 {out}")
    return 0


def cmd_match(args: argparse.Namespace) -> int:
    if not INDEX_PATH.exists():
        print("缺少索引，先运行 python -B -m tools.tm index")
        return 1
    index: dict[str, dict] = {}
    with INDEX_PATH.open(encoding="utf-8") as f:
        for line in f:
            r = json.loads(line)
            index[r["key"]] = r

    keys = list(index)
    # 3-gram 倒排，用于模糊候选预筛（避免全量两两比较）
    gram_index: dict[str, list[int]] = defaultdict(list)
    for i, k in enumerate(keys):
        for g in {k[j : j + 3] for j in range(max(1, len(k) - 2))}:
            gram_index[g].append(i)
    slots = [json.loads(line) for line in TEXT_INDEX.open(encoding="utf-8")]

    stats = {"exact": 0, "fuzzy": 0, "manual": 0}
    out = MATCH_PATH
    out.parent.mkdir(parents=True, exist_ok=True)
    with out.open("w", encoding="utf-8", newline="\n") as f:
        for slot in slots:
            ja = slot["source_ja"]
            key = normalize(ja)
            hit = index.get(key)
            if hit:
                rec = {
                    "id": slot["id"],
                    "match": "exact",
                    "score": 1.0,
                    "tm_id": hit["tm_id"],
                    "zh": hit["zh"],
                    "ja": ja,
                }
                stats["exact"] += 1
            else:
                shared: dict[int, int] = defaultdict(int)
                for g in {key[j : j + 3] for j in range(max(1, len(key) - 2))}:
                    for i in gram_index.get(g, ()):
                        shared[i] += 1
                pool = sorted(shared, key=lambda i: -shared[i])[:80]
                best_i, best_s = None, 0.0
                for i in pool:
                    ratio = difflib.SequenceMatcher(None, key, keys[i]).ratio()
                    if ratio > best_s:
                        best_i, best_s = i, ratio
                if best_i is not None and best_s >= args.fuzzy:
                    hit = index[keys[best_i]]
                    score = best_s
                    rec = {
                        "id": slot["id"],
                        "match": "fuzzy",
                        "score": round(score, 4),
                        "tm_id": hit["tm_id"],
                        "zh": hit["zh"],
                        "ja": ja,
                        "candidate_ja": hit["ja"],
                    }
                    stats["fuzzy"] += 1
                else:
                    rec = {"id": slot["id"], "match": "manual", "score": 0.0, "ja": ja}
                    stats["manual"] += 1
            f.write(json.dumps(rec, ensure_ascii=False) + "\n")

    total = sum(stats.values())
    print(f"槽位 {total}：精确 {stats['exact']}（{stats['exact']/total:.1%}），"
          f"模糊 {stats['fuzzy']}（{stats['fuzzy']/total:.1%}），"
          f"未命中 {stats['manual']}（{stats['manual']/total:.1%}）")
    print(f"写出 {out}")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("index").set_defaults(func=cmd_index)
    m = sub.add_parser("match")
    m.add_argument("--fuzzy", type=float, default=0.80)
    m.set_defaults(func=cmd_match)
    args = ap.parse_args()
    return args.func(args)


if __name__ == "__main__":
    raise SystemExit(main())
