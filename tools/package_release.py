"""把 dist/ 里的补丁与一键工具打成 Release 用的汉化包（不含 ROM）。

usage:
  python -B tools/package_release.py [--exe local/dist/Chobits-GBA-Patcher.exe]
"""
from __future__ import annotations

import hashlib
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
VERSION = "v0.9.5"
NAME = f"chobits-gba-zh-hans-{VERSION}"
DIST = ROOT / "dist"
PATCH = DIST / f"chobits-gba-zh-hans-{VERSION}.ips"
GUIDE = DIST / "使用说明.txt"
SCRIPT = ROOT / "patcher" / "patcher.py"
DEFAULT_EXE = ROOT / "local" / "dist" / "Chobits-GBA-Patcher.exe"


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main(argv: list[str]) -> int:
    exe = DEFAULT_EXE
    if "--exe" in argv:
        exe = Path(argv[argv.index("--exe") + 1])
    for path in (PATCH, GUIDE, SCRIPT, exe):
        if not path.is_file():
            raise SystemExit(f"缺少文件：{path}")

    members = [
        (PATCH, PATCH.name),
        (exe, exe.name),
        (SCRIPT, "patcher.py"),
        (GUIDE, GUIDE.name),
    ]
    sums = "".join(f"{sha256(path)}  {arcname}\n" for path, arcname in members)

    out = DIST / f"{NAME}.zip"
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        for path, arcname in members:
            zf.write(path, f"{NAME}/{arcname}")
        zf.writestr(f"{NAME}/SHA256SUMS", sums)

    print(f"wrote {out.relative_to(ROOT)} ({out.stat().st_size:,} bytes)")
    print(f"sha256 {sha256(out)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
