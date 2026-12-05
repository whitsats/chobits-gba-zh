#!/usr/bin/env python3
"""把 ROM 视觉资产合包进 ``port/assets/``（依据 docs/plans/2026-11-29-hd-handoff.md §3）。

产出结构::

    port/assets/manifest.json   资产总索引（manifest.json 原样复制）
    port/assets/pack_report.json  本次合包的计数与去重/跳过清单
    port/assets/base/<category>/<id>.png  1,634 个 PNG
    port/assets/hd/<category>/<id>.png    291 个已验收重绘

base 组成
    1,105  input_4x 的 4× 资产
      192  raw_1x 中小游戏角色的唯一帧
       27  raw_1x/04_op_hands_anim_bg 的唯一帧（该目录共 28 帧）
      310  manifest 中 ``exact_duplicate_of`` 非空的条目，按 pixel_sha1 相同的主条目
           复制（其中 5 项跨目录，不能假设去重项与主条目同目录）
    跳过 ``01_bg/bb.png``（纯黑占位）与 ``02_cg/005_dammy.png``（占位），共 1,634 项。

hd 组成
    291  redraw_out 中已验收的重绘，含 6 张按原比例返工的竖向长图
         （handoff §2.2，宽高比偏差 ≤ 0.174%）；不再需要回退 base。

脚本可重复执行：每次重建 base/ 与 hd/，不会留下上一轮的陈旧文件。
"""

from __future__ import annotations

import argparse
import json
import shutil
import struct
import sys
from collections import Counter
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
MANIFEST = REPO / "local/port/assets_extracted/kaggle_pack/manifest.json"
INPUT_4X = REPO / "local/port/assets_extracted/kaggle_pack/input_4x"
RAW_1X = REPO / "local/port/assets_extracted/raw_1x"
REDRAW = REPO / "redraw_out"
OUT = REPO / "port/assets"

#: 6 张竖向长图已按原比例返工回传（handoff §2.2），2026-11-29 起全部进入 hd/。
HD_SKIP: tuple[str, ...] = ()

#: 未进 input_4x 的纯占位图（handoff §2 的 25 张背景 / 145 张 CG 口径）。
PLACEHOLDERS = ("01_bg/bb.png", "02_cg/005_dammy.png")

EXPECTED = {
    "manifest_entries": 1636,
    "base_files": 1634,
    "hd_files": 291,
    "duplicates": 310,
    "cross_directory_duplicates": 5,
}


def load_manifest(path: Path) -> list[dict]:
    data = json.loads(path.read_text(encoding="utf-8"))
    assets = data.get("assets")
    if not isinstance(assets, list) or len(assets) != EXPECTED["manifest_entries"]:
        raise SystemExit(f"manifest 条目数异常: {len(assets) if isinstance(assets, list) else assets!r}")
    return assets


def representative(asset: dict, by_id: dict[str, dict]) -> tuple[dict, int]:
    """沿 exact_duplicate_of 找到主条目；manifest 里该字段只存 id，不带目录。"""
    current = asset
    hops = 0
    seen: set[str] = set()
    while current.get("exact_duplicate_of"):
        if current["id"] in seen:
            raise SystemExit(f"exact_duplicate_of 成环: {current['id']}")
        seen.add(current["id"])
        target = by_id.get(current["exact_duplicate_of"])
        if target is None:
            raise SystemExit(f"无法解析去重目标: {asset['raw_rel']} -> {current['exact_duplicate_of']}")
        current = target
        hops += 1
    return current, hops


def is_minigame_character_frame(asset: dict) -> bool:
    return asset["category"] == "06_minigame_rgba" and asset["id"].startswith(("hideki_", "sumomo_"))


def source_path(asset: dict) -> Path | None:
    if is_minigame_character_frame(asset):
        return RAW_1X / asset["raw_rel"]
    if asset["waifu4x_rel"]:
        rel = asset["waifu4x_rel"]
        if not rel.startswith("input_4x/"):
            raise SystemExit(f"waifu4x_rel 前缀异常: {rel}")
        return INPUT_4X / rel[len("input_4x/") :]
    if asset["category"] == "04_op_hands_anim_bg":
        upscaled = INPUT_4X / asset["raw_rel"]
        return upscaled if upscaled.is_file() else RAW_1X / asset["raw_rel"]
    return None


def png_size(path: Path) -> tuple[int, int]:
    with path.open("rb") as fh:
        head = fh.read(24)
    if len(head) < 24 or head[:8] != b"\x89PNG\r\n\x1a\n":
        raise SystemExit(f"不是有效 PNG: {path}")
    return struct.unpack(">II", head[16:24])


def resettable(path: Path) -> Path:
    if path.exists():
        shutil.rmtree(path)
    path.mkdir(parents=True)
    return path


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--report", type=Path, default=OUT / "pack_report.json")
    args = parser.parse_args()

    assets = load_manifest(MANIFEST)
    by_id: dict[str, dict] = {}
    for asset in assets:
        if asset["id"] in by_id:
            raise SystemExit(f"manifest id 不唯一: {asset['id']}")
        by_id[asset["id"]] = asset

    base_root = resettable(OUT / "base")
    hd_root = resettable(OUT / "hd")

    source_counts: Counter[str] = Counter()
    duplicates: list[dict] = []
    cross: list[dict] = []
    skipped: list[str] = []

    for asset in assets:
        dest = base_root / asset["raw_rel"]
        if asset["exact_duplicate_of"]:
            rep, hops = representative(asset, by_id)
            if rep["pixel_sha1"] != asset["pixel_sha1"]:
                raise SystemExit(f"去重项与主条目 pixel_sha1 不一致: {asset['raw_rel']}")
            src = source_path(rep)
            if src is None:
                raise SystemExit(f"去重项主条目没有源文件: {asset['raw_rel']} -> {rep['raw_rel']}")
            source_counts["duplicate_copies"] += 1
            duplicates.append({"rel": asset["raw_rel"], "canonical": rep["raw_rel"], "hops": hops})
            if rep["category"] != asset["category"]:
                cross.append({"rel": asset["raw_rel"], "canonical": rep["raw_rel"]})
        else:
            src = source_path(asset)
            if src is None:
                skipped.append(asset["raw_rel"])
                continue
            source_counts[src.parent.parent.name if src.is_relative_to(INPUT_4X) else src.parent.name] += 1

        if not src.is_file():
            raise SystemExit(f"源文件缺失: {src}")
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, dest)

    for rel in PLACEHOLDERS:
        if rel not in skipped:
            raise SystemExit(f"预期跳过占位图但未跳过: {rel}")

    # hd：仅收录 manifest 中标记为最终重绘的条目。
    redraw_eligible = {
        a["redraw_rel"]
        for a in assets
        if a.get("redraw_rel") and a.get("needs_redraw") and not a["exact_duplicate_of"]
    }
    hd_copied: list[str] = []
    hd_aspect: list[dict] = []
    for path in sorted(REDRAW.rglob("*.png")):
        rel = path.relative_to(REDRAW).as_posix()
        if rel in HD_SKIP:
            continue
        if rel not in redraw_eligible:
            raise SystemExit(f"redraw_out 中出现 manifest 未标记重绘的文件: {rel}")
        target = hd_root / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(path, target)
        hd_copied.append(rel)
        entry = next(a for a in assets if a["redraw_rel"] == rel)
        raw_w, raw_h = entry["size"]
        hd_w, hd_h = png_size(target)
        hd_aspect.append(
            {
                "rel": rel,
                "aspect_error": abs((hd_w / hd_h) / (raw_w / raw_h) - 1.0),
                "size": [hd_w, hd_h],
            }
        )

    shutil.copyfile(MANIFEST, OUT / "manifest.json")

    base_files = sorted(p.relative_to(base_root).as_posix() for p in base_root.rglob("*.png"))
    hd_files = sorted(hd_copied)
    counts = {
        "manifest_entries": len(assets),
        "base_files": len(base_files),
        "hd_files": len(hd_files),
        "duplicates": len(duplicates),
        "cross_directory_duplicates": len(cross),
    }
    for key, expected in EXPECTED.items():
        if counts[key] != expected:
            raise SystemExit(f"{key} 应为 {expected}，实际 {counts[key]}")

    for rel in HD_SKIP:
        if rel in hd_files:
            raise SystemExit(f"裁切异常的长图不应进入 hd/: {rel}")
        if (base_root / rel).is_file() is False:
            raise SystemExit(f"被跳过的长图必须存在于 base/: {rel}")

    worst = sorted(hd_aspect, key=lambda item: item["aspect_error"], reverse=True)[:5]
    report = {
        "source_manifest": MANIFEST.relative_to(REPO).as_posix(),
        "manifest_entries": counts["manifest_entries"],
        "base_files": counts["base_files"],
        "hd_files": counts["hd_files"],
        "duplicates_resolved": counts["duplicates"],
        "cross_directory_duplicates": cross,
        "skipped_placeholders": list(PLACEHOLDERS),
        "excluded_tall_redraws": list(HD_SKIP),
        "source_breakdown": dict(sorted(source_counts.items())),
        "hd_aspect_worst": worst,
    }
    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    print(f"base: {counts['base_files']} PNG（input_4x + raw_1x 动画 + 去重复制）")
    print(f"hd:   {counts['hd_files']} PNG（全部重绘已收录，跳过 {len(HD_SKIP)} 张）")
    print(f"去重: {counts['duplicates']} 项，其中跨目录 {counts['cross_directory_duplicates']} 项")
    print(f"跳过占位: {', '.join(PLACEHOLDERS)}")
    print("hd 宽高比最大偏差（应为 0，裁切图已排除）:")
    for item in worst:
        print(f"  {item['aspect_error'] * 100:6.3f}%  {item['size'][0]}x{item['size'][1]}  {item['rel']}")
    print(f"报告: {args.report.relative_to(REPO).as_posix()}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
