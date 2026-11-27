#!/usr/bin/env python3
"""从 BizHawk dump 的 VRAM/PALRAM 还原指定 BG 层为 1× PNG。

用法:
    python tools/port/extract_bg.py --vram local/port/vram.bin --pal local/port/pal.bin \
        --cnt 0x1f03 --out port/art/bg_classroom_1x.png

index 0 视为透明；用 --fill dominant（默认）时取该层出现最多的颜色填充，
--fill backdrop 时用调色板 0 号色。
"""
from __future__ import annotations
import argparse, struct
from PIL import Image

def col(pal: bytes, i: int):
    c = struct.unpack_from("<H", pal, i * 2)[0]
    return ((c & 0x1F) * 8, ((c >> 5) & 0x1F) * 8, ((c >> 10) & 0x1F) * 8)

def render(vram: bytes, pal: bytes, cnt: int, w: int = 240, h: int = 160,
           fill: str = "dominant") -> Image.Image:
    charb = ((cnt >> 2) & 3) * 0x4000
    scrb = ((cnt >> 8) & 0x1F) * 0x800
    bpp8 = (cnt >> 7) & 1
    size = (cnt >> 14) & 3
    mapw = 512 if size in (1, 3) else 256
    img = Image.new("RGB", (w, h)); px = img.load()
    holes = []
    for y in range(h):
        for x in range(w):
            tx, ty = x // 8, y // 8
            off = scrb + (((ty // 32) * (mapw // 8) + tx // 32) * 32 + (ty % 32) * 32 + (tx % 32)) * 2
            e = struct.unpack_from("<H", vram, off)[0]
            tile, hf, vf, bank = e & 0x3FF, (e >> 10) & 1, (e >> 11) & 1, (e >> 12) & 0xF
            sx = 7 - x % 8 if hf else x % 8
            sy = 7 - y % 8 if vf else y % 8
            if bpp8:
                idx = vram[charb + tile * 64 + sy * 8 + sx]
                px[x, y] = col(pal, idx)
            else:
                b = vram[charb + tile * 32 + sy * 4 + sx // 2]
                idx = (b >> 4) if sx & 1 else (b & 0xF)
                if idx:
                    px[x, y] = col(pal, bank * 16 + idx)
                else:
                    px[x, y] = (0, 0, 0)
                    holes.append((x, y))
    if holes:
        bgc = col(pal, 0) if fill == "backdrop" else _dominant(img, set(holes))
        for x, y in holes:
            px[x, y] = bgc
    return img

def _dominant(img: Image.Image, holes: set) -> tuple:
    from collections import Counter
    c = Counter()
    w, h = img.size
    px = img.load()
    for y in range(h):
        for x in range(w):
            if (x, y) not in holes:
                c[px[x, y]] += 1
    return c.most_common(1)[0][0]

def _crop_content(vram, pal, cnt, filled):
    """包围盒 = 有非零调色板索引的像素范围。"""
    import struct
    charb = ((cnt >> 2) & 3) * 0x4000
    scrb = ((cnt >> 8) & 0x1F) * 0x800
    bpp8 = (cnt >> 7) & 1
    mapw = 512 if ((cnt >> 14) & 3) in (1, 3) else 256
    xs, ys = [], []
    for y in range(160):
        for x in range(240):
            tx, ty = x // 8, y // 8
            off = scrb + (((ty // 32) * (mapw // 8) + tx // 32) * 32 + (ty % 32) * 32 + (tx % 32)) * 2
            e = struct.unpack_from("<H", vram, off)[0]
            tile, hf, vf = e & 0x3FF, (e >> 10) & 1, (e >> 11) & 1
            sx = 7 - x % 8 if hf else x % 8
            sy = 7 - y % 8 if vf else y % 8
            if bpp8:
                idx = vram[charb + tile * 64 + sy * 8 + sx]
            else:
                b = vram[charb + tile * 32 + sy * 4 + sx // 2]
                idx = (b >> 4) if sx & 1 else (b & 0xF)
            if idx:
                xs.append(x); ys.append(y)
    if not xs:
        return filled
    return filled.crop((min(xs), min(ys), max(xs) + 1, max(ys) + 1))

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--vram", required=True); ap.add_argument("--pal", required=True)
    ap.add_argument("--cnt", required=True); ap.add_argument("--out", required=True)
    ap.add_argument("--fill", default="dominant", choices=["dominant", "backdrop"])
    ap.add_argument("--crop-to-content", action="store_true",
                    help="按非透明像素包围盒裁掉空边（BG 层常只绘制画面中一块）")
    a = ap.parse_args()
    vram = open(a.vram, "rb").read(); pal = open(a.pal, "rb").read()
    img = render(vram, pal, int(a.cnt, 16), fill=a.fill)
    if a.crop_to_content:
        img = _crop_content(vram, pal, int(a.cnt, 16), img)
    print("size", img.size)
    img.save(a.out)
    print("wrote", a.out)
