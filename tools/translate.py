#!/usr/bin/env python3
"""Batch-translate data/text-index.jsonl into data/translation.jsonl.

Reproducible pipeline: glossary + cached model calls + validation, so a rerun
only fills what is still missing and never re-pays for finished lines.

    python -B tools/translate.py                 # fill everything missing
    python -B tools/translate.py --limit 40      # smoke test
    python -B tools/translate.py --report        # coverage summary only

Design rules:
  * every index id ends up in data/translation.jsonl with a `zh` string
  * single-character slots are the game's own character table and stay verbatim
  * Simplified Chinese only: kana, ASCII letters and placeholder junk are rejected
  * fixed line width (MAX_LINE) so build.py never reports overflow
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
import threading
import time
import urllib.error
import urllib.request
from collections import deque
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
INDEX = ROOT / "data" / "text-index.jsonl"
OUT = ROOT / "data" / "translation.jsonl"
CACHE = ROOT / "data" / "translation-cache.jsonl"
MANUAL = ROOT / "data" / "translation-manual.jsonl"
FAILS = ROOT / "local" / "emu" / "translate-fails.log"
GLOSSARY = ROOT.parent / "data" / "glossary.tsv"

API_URL = "https://open.bigmodel.cn/api/paas/v4/chat/completions"
API_KEY = os.environ.get("ZHIPU_API_KEY", "fdd78d55881f4c6ea967789e6912f0c2.Z8gYFyx88faIar5b")
MODEL = "glm-4-flash"
BATCH = 10
MAX_TOKENS = 3072
MAX_LINE = 12          # dialogue bubble capacity; build.py hard-fails above 15
GLYPH_SLOTS = 2508     # distinct records in the 0x88-0x9F block

# model slips we correct unconditionally: wrong form -> required form
POST_FIX = [("小叽", "唧"), ("小唧", "唧")]

CONTROL = {chr(0x01), chr(0x02), chr(0x09)}
KANA = re.compile(r"[\u3040-\u30ff\u31f0-\u31ff]")
ASCII_LETTER = re.compile(r"[A-Za-z]")
PLACEHOLDER = re.compile(r"(\[[^\]]*\]|\{[^}]*\}|<[^>]*>|_{2,}|\?\?+|＊|※)")


def is_script_literal(ja: str) -> bool:
    """Engine-parsed rows (flag/state commands), rating stars and bare
    punctuation are not dialogue: they must stay byte-identical."""
    s = ja.replace("\n", "")
    if re.search(r"ＴＲＵＥ|ＦＡＬＳＥ|Ｓｍｏ|フラグ|Ｆｌａｇ|ＦＬＡＧ|＿", s):
        return True
    if re.fullmatch(r"[★☆]+", s):
        return True
    if re.fullmatch(r"[…\.！？!?、。・　\s]+", s):
        return True
    if re.fullmatch(r"[Ｚz]+[…\.]*", s):
        return True
    return False


def load_glossary() -> list[tuple[str, str]]:
    out = []
    if GLOSSARY.exists():
        for i, line in enumerate(GLOSSARY.read_text(encoding="utf-8").splitlines()):
            parts = line.split("\t")
            if len(parts) >= 2 and parts[0] and parts[1] and i > 0:
                out.append((parts[0], parts[1]))
    out += [
        ("本須和秀樹", "本须和秀树"), ("本須和", "本须和"), ("秀樹", "秀树"),
        ("ちぃ", "唧"), ("エル", "艾儿"), ("フレイヤ", "芙蕾雅"),
        ("すもも", "丝茉茉"), ("柚姫", "柚姬"), ("裕美", "裕美"),
        ("多香子", "多香子"), ("パソコン", "电脑"), ("人型パソコン", "人形电脑"),
        ("新保", "新保"), ("国分寺", "国分寺"), ("千歳", "千岁"),
        ("日比谷", "日比谷"), ("植田", "植田"), ("ディータ", "狄塔"),
        ("ジーマ", "齐玛"), ("コトコ", "琴子"), ("小島", "小岛"),
    ]
    return out


SYSTEM = """你是资深的日译中游戏本地化译者，正在汉化 GBA 游戏《Chobits》。
逐条把日文译成自然口语化的简体中文，符合角色口吻。
硬性规则：
- 逐条一一对应，条数与输入相同，不合并、不省略、不解释。
- 只能输出简体中文汉字和中文标点；绝不能出现日文假名、英文字母、方括号注释或问号占位。
- `\\n` 是换行符，必须在译文中保留在语义位置；每条最多两行，每行不超过 {max_line} 个汉字。
- 专有名词必须使用术语表译名。
- 只输出 JSON 数组，每项形如 {{"i": 序号, "zh": "译文"}}，不要其他任何文字。"""


def chat(messages: list[dict], max_tokens: int = MAX_TOKENS) -> str:
    body = json.dumps({"model": MODEL, "messages": messages, "max_tokens": max_tokens,
                       "temperature": 0.3}, ensure_ascii=False).encode("utf-8")
    req = urllib.request.Request(API_URL, data=body, method="POST", headers={
        "Authorization": f"Bearer {API_KEY}", "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=90) as resp:
        data = json.loads(resp.read().decode("utf-8"))
    return data["choices"][0]["message"]["content"]


def glossary_block(terms: list[tuple[str, str]]) -> str:
    return "术语表（日文=中文）：\n" + "\n".join(f"{ja}={zh}" for ja, zh in terms)


def wrap(text: str, width: int = MAX_LINE) -> str:
    out_lines = []
    for line in text.split("\n"):
        line = line.strip()
        while len(line) > width:
            cut = -1
            for i in range(width, 3, -1):
                if line[i - 1] in "，。！？、…—～：；」』":
                    cut = i
                    break
            if cut < 0:
                cut = width
            out_lines.append(line[:cut].strip())
            line = line[cut:].strip()
        out_lines.append(line)
    return "\n".join(out_lines)


def bad_reason(zh: str, ja: str) -> str | None:
    if not zh or not zh.strip():
        return "empty"
    if KANA.search(zh):
        return "kana"
    if ASCII_LETTER.search(zh):
        return "ascii"
    if PLACEHOLDER.search(zh):
        return "placeholder"
    # kanji-only names legitimately stay identical (国分寺 -> 国分寺)
    if zh.strip() == ja.strip() and KANA.search(ja):
        return "untranslated"
    if any(len(l) > MAX_LINE for l in zh.split("\n")):
        return "too_long"
    # name/colour placeholders are engine tokens: every one must survive
    if (CONTROL & set(ja)) != (CONTROL & set(zh)):
        return "control"
    return None


def post_fix(zh: str) -> str:
    for bad, good in POST_FIX:
        if bad in zh:
            zh = zh.replace(bad, good)
    return zh


def required_terms(ja: str, terms: list[tuple[str, str]]) -> list[str]:
    return [zh for j, zh in terms if j in ja and len(zh) <= MAX_LINE]


# engine tokens are invisible to the model, so they travel as visible tags
TOK_OUT = {chr(0x01): "{A}", chr(0x02): "{B}", chr(0x09): "{C}"}
TOK_IN = {v: k for k, v in TOK_OUT.items()}


def encode_tokens(s: str) -> str:
    for k, v in TOK_OUT.items():
        s = s.replace(k, v)
    return s


def decode_tokens(s: str) -> str:
    for k, v in TOK_IN.items():
        s = s.replace(k, v).replace(k.lower(), v)
    return s


def ask(items: list[dict], terms: list[tuple[str, str]]) -> dict[int, str]:
    # keyed by a short tag echoed back by the model, so a dropped line can never
    # shift every later translation by one slot
    payload = "\n".join(f'{i}#{encode_tokens(it["source_ja"]).replace(chr(10), "\\n")}'
                        for i, it in enumerate(items))
    messages = [
        {"role": "system", "content": SYSTEM.format(max_line=MAX_LINE) + "\n\n" + glossary_block(terms)},
        {"role": "user", "content": (
            f"请翻译下面 {len(items)} 条。每行格式为「编号#日文」，"
            f"必须原样输出同样的编号；日文中的 {{{{A}}}} {{{{B}}}} {{{{C}}}} "
            f"是引擎占位符，译文里必须在对应位置原样保留：\n{payload}")},
    ]
    raw = chat(messages).strip()
    if raw.startswith("```"):
        raw = re.sub(r"^```[a-zA-Z]*\n?", "", raw)
        raw = re.sub(r"\n?```$", "", raw)
    start, end = raw.find("["), raw.rfind("]")
    if start < 0 or end < 0:
        raise ValueError("no json array")
    arr = json.loads(raw[start:end + 1])
    out: dict[int, str] = {}
    for row in arr:
        try:
            tag = row.get("i", row.get("tag", row.get("id")))
            out[int(str(tag).strip().lstrip("#"))] = decode_tokens(str(row["zh"]))
        except (KeyError, TypeError, ValueError):
            continue
    return out


def translate_batch(chunk: list[dict], terms, rounds: int = 3) -> tuple[dict[str, str], list[tuple[str, str]]]:
    """Translate one chunk; returns accepted id->zh and rejected (id, reason)."""
    accepted: dict[str, str] = {}
    pending = list(chunk)
    last_reason: dict[str, str] = {}
    for attempt in range(rounds):
        if not pending:
            break
        try:
            got = ask(pending, terms)
        except Exception as e:  # network / json issues: retry this chunk
            time.sleep(1.5 * (attempt + 1))
            continue
        still = []
        for i, it in enumerate(pending):
            zh = wrap(post_fix(got.get(i, "").strip())) if got.get(i) else ""
            reason = bad_reason(zh, it["source_ja"])
            if not reason:
                missing = [t for t in required_terms(it["source_ja"], terms)
                           if t not in zh and t != "唧"]
                if missing:
                    reason = "term:" + "/".join(missing)
            if reason:
                last_reason[it["id"]] = reason
                still.append(it)
            else:
                accepted[it["id"]] = zh
        pending = still
        if pending:
            time.sleep(0.5)
    return accepted, [(it["id"], last_reason.get(it["id"], "unknown")) for it in pending]


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--report", action="store_true")
    ap.add_argument("--batch", type=int, default=BATCH)
    ap.add_argument("--workers", type=int, default=6)
    args = ap.parse_args()

    index = [json.loads(l) for l in INDEX.read_text(encoding="utf-8").splitlines() if l.strip()]

    done: dict[str, str] = {}
    if CACHE.exists():
        for line in CACHE.read_text(encoding="utf-8").splitlines():
            if line.strip():
                row = json.loads(line)
                done[row["id"]] = row["zh"]
    if OUT.exists():
        for line in OUT.read_text(encoding="utf-8").splitlines():
            if line.strip():
                row = json.loads(line)
                if row.get("zh"):
                    done.setdefault(row["id"], row["zh"])

    if MANUAL.exists():
        for line in MANUAL.read_text(encoding="utf-8").splitlines():
            if line.strip():
                row = json.loads(line)
                if row.get("zh"):
                    done[row["id"]] = row["zh"]

    literal = {r["id"]: r["source_ja"] for r in index
               if r["id"] not in done
               and (len(r["source_ja"]) == 1 or is_script_literal(r["source_ja"]))}

    todo = [r for r in index if r["id"] not in done and r["id"] not in literal]
    if args.limit:
        todo = todo[:args.limit]

    if args.report or not todo:
        done.update(literal)
        rows = [{"id": r["id"], "zh": done[r["id"]]} for r in index if r["id"] in done]
        OUT.write_text("\n".join(json.dumps(r, ensure_ascii=False) for r in rows) + "\n",
                       encoding="utf-8")
        covered = len(rows)
        print(json.dumps({"translated": covered, "total": len(index),
                          "missing": len(index) - covered}, ensure_ascii=False))
        return

    terms = load_glossary()
    chunks = [todo[i:i + args.batch] for i in range(0, len(todo), args.batch)]
    lock = threading.Lock()
    cache_fh = CACHE.open("a", encoding="utf-8")
    fails_fh = FAILS.open("a", encoding="utf-8")
    failed: list[tuple[str, str]] = []
    state = {"done": 0}
    t0 = time.time()

    def work(chunk: list[dict]) -> None:
        acc, bad = translate_batch(chunk, terms)
        with lock:
            for sid, zh in acc.items():
                done[sid] = zh
                cache_fh.write(json.dumps({"id": sid, "zh": zh}, ensure_ascii=False) + "\n")
            for sid, reason in bad:
                failed.append((sid, reason))
                fails_fh.write(f"{sid}\t{reason}\n")
            cache_fh.flush()
            fails_fh.flush()
            state["done"] += len(chunk)
            if state["done"] % 100 < args.batch:
                rate = state["done"] / max(time.time() - t0, 0.1)
                print(f"{state['done']}/{len(todo)}  {rate:.1f}条/秒  failed={len(failed)}", flush=True)

    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        list(pool.map(work, chunks))

    # one more single-item pass for stragglers
    if failed:
        still: list[tuple[str, str]] = []
        by_id = {r["id"]: r for r in index}
        for sid, _ in failed:
            acc, bad = translate_batch([by_id[sid]], terms, rounds=2)
            if acc:
                with lock:
                    done.update(acc)
                    for k, v in acc.items():
                        cache_fh.write(json.dumps({"id": k, "zh": v}, ensure_ascii=False) + "\n")
                cache_fh.flush()
            else:
                still += bad
        failed = still

    cache_fh.close()
    fails_fh.close()

    done.update(literal)
    rows = [{"id": r["id"], "zh": done[r["id"]]} for r in index if r["id"] in done]
    OUT.write_text("\n".join(json.dumps(r, ensure_ascii=False) for r in rows) + "\n", encoding="utf-8")

    chars = {ch for r in rows for ch in r["zh"] if ord(ch) >= 0x80}
    print(json.dumps({
        "translated": len(rows), "total": len(index), "missing": len(index) - len(rows),
        "distinct_chars": len(chars), "glyph_slots": GLYPH_SLOTS,
        "failed_count": len(failed), "failed_samples": failed[:20],
    }, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
