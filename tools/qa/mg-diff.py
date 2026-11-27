#!/usr/bin/env python3
"""跨轮 WRAM 差分：在 IWRAM(0x03000000,16K) 与 EWRAM(0x02000000,256K) 里找
"每通过一轮就单调递增"的字段（1/2/4 字节宽），用于定位进度/等级计数器。

用法:
  python tools/qa/mg-diff.py --dir local/full-qa/mg --out docs/quality/evidence/mg-wram-diff.txt
"""
import argparse, struct
from pathlib import Path


def load(d, name):
    p = Path(d) / name
    return p.read_bytes() if p.exists() else None


def scan(files, width):
    fmt = {1: "<B", 2: "<H", 4: "<I"}[width]
    n = len(files[0])
    hits = []
    for i in range(0, n - width + 1):
        vals = [struct.unpack_from(fmt, b, i)[0] for b in files]
        if all(vals[k] < vals[k + 1] for k in range(len(vals) - 1)) and all(
            vals[k + 1] - vals[k] < 8 for k in range(len(vals) - 1)
        ):
            hits.append((i, vals))
    return hits


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", default="local/full-qa/mg")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    lines = []
    for tag, base, size in (("iw", 0x03000000, 0x4000), ("ew", 0x02000000, 0x40000)):
        after = [load(a.dir, f"{tag}-after-r{r}.bin") for r in (1, 2, 3)]
        if not all(after):
            lines.append(f"{tag.upper()}RAM: 缺少 after-r1..r3 快照，跳过")
            continue
        lines.append(f"== {tag.upper()}RAM base 0x{base:08X} size {size}")
        for w in (1, 2, 4):
            hits = scan(after, w)
            lines.append(f"  width {w}: {len(hits)} 个单调递增字段")
            for i, vals in hits[:10]:
                lines.append(f"    @0x{base + i:08X} w{w} {vals}")
    Path(a.out).parent.mkdir(parents=True, exist_ok=True)
    Path(a.out).write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("\n".join(lines))


if __name__ == "__main__":
    main()
