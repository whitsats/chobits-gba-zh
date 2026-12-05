#!/usr/bin/env python3
"""校验「APK 与贴图分离」的产物（参照父项目 port 的壳 + 离线资源包）。

用法::

    python tools/port/verify_apk.py port/build/touch-shell-debug.apk [port/build/chobits_assets.pck]

检查项：

* APK 内**不含**任何 ``assets/hd`` / ``assets/base`` 贴图（0 个 .ctex），
  贴图只在独立 PCK 里，避免 700 MB 级安装包；
* APK 内的资源清单和运行时 JSON 均与当前工程逐文件比对 SHA-256；
* PCK 存在且不是空文件，也不被塞进 APK。

贴图包的内容与尺寸由 Godot 侧 ``port/tests/pack_checks.tscn`` 验证（291 hd / 1,634 base、
hd→base 回退 0、2048 长边），那是唯一能真正挂载 PCK 的运行时。
"""

from __future__ import annotations

import hashlib
import sys
import zipfile
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PORT = ROOT / "port"

REQUIRED_DATA = (
    "assets/manifest.json",
    "assets/pack_report.json",
    "data/scenes.json",
    "data/startup_sequence.json",
    "data/audio_manifest.json",
    "data/script_corpus.json",
    "data/legacy_nodes_v1.json",
    "data/shop_items.json",
    "data/endings.json",
    "data/event_vm.json",
    "data/action_map_layout.json",
)


def main(argv: list[str]) -> int:
    if len(argv) not in (2, 3):
        print("用法: python tools/port/verify_apk.py <apk> [pck]", file=sys.stderr)
        return 2
    apk_path = Path(argv[1])
    if not apk_path.is_file():
        print(f"[apk] 找不到 {apk_path}", file=sys.stderr)
        return 2

    failures: list[str] = []
    matched_data = 0
    try:
        with zipfile.ZipFile(apk_path) as apk:
            names = Counter(apk.namelist())
            for required in REQUIRED_DATA:
                member = f"assets/{required}"
                if not names[member]:
                    failures.append(f"缺少运行时数据 {member}")
                    continue
                if names[member] > 1:
                    failures.append(f"运行时数据重名 {member}（{names[member]} 个条目）")
                    continue
                local_path = PORT / required
                if not local_path.is_file():
                    failures.append(f"当前工程缺少比对文件 {local_path}")
                    continue
                expected = hashlib.sha256(local_path.read_bytes()).hexdigest()
                actual = hashlib.sha256(apk.read(member)).hexdigest()
                if actual == expected:
                    matched_data += 1
                else:
                    failures.append(f"{member} SHA-256 不一致：APK {actual}，当前工程 {expected}")
    except (OSError, zipfile.BadZipFile) as exc:
        print(f"[apk] 比对 {apk_path} 失败：{exc}", file=sys.stderr)
        return 1

    textures = sorted(
        name for name in names
        if name.startswith(("assets/assets/hd/", "assets/assets/base/"))
    )
    # 应用图标会占 1 个 ctex，不算游戏贴图；只要 hd/base 一条不嵌即合格。
    ctex_count = sum(1 for name in names if name.endswith(".ctex"))
    if textures:
        failures.append(f"APK 内仍内嵌 {len(textures)} 个贴图条目（首个 {textures[0]}）")

    embedded_packs = sorted(name for name in names if name.endswith(".pck"))
    if embedded_packs:
        failures.append(f"APK 内不应再塞 PCK：{embedded_packs[:3]}")

    pck_path: Path | None = None
    if len(argv) == 3:
        pck_path = Path(argv[2])
        if not pck_path.is_file():
            failures.append(f"找不到资源包 {pck_path}")
        elif pck_path.stat().st_size < 1024 * 1024:
            failures.append(f"资源包过小，疑似导出失败：{pck_path.stat().st_size} 字节")

    print(f"APK: {apk_path} ({apk_path.stat().st_size:,} 字节) · {len(names)} 个条目")
    print(f"内嵌贴图条目 {len(textures)} · .ctex {ctex_count}（含应用图标）· 运行时 JSON 与当前工程一致 {matched_data}/{len(REQUIRED_DATA)}")
    if pck_path is not None and pck_path.is_file():
        print(f"PCK: {pck_path} ({pck_path.stat().st_size:,} 字节)")

    if failures:
        print(f"\nFAIL {len(failures)} 项：")
        for line in failures:
            print("  -", line)
        return 1
    print("\nAPK_SPLIT_CHECKS_OK")
    print("贴图内容与尺寸请运行: godot --headless --path port res://tests/pack_checks.tscn -- <pck>")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
