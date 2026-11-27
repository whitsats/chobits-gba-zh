"""把 VRAM + 调色板渲染成 BG 层，用于定位文本层。

用法：python -B -m tools.bg --vram local/analysis/bh2_vram_b.bin --pal local/analysis/bh2_pal_b.bin \
                        --io local/analysis/bh2_io_b.bin --out local/analysis/bg
"""

from __future__ import annotations

import argparse
import struct
from pathlib import Path

from PIL import Image


def render(rom_vram: bytes, pal: bytes, char_base: int, map_base: int, bpp8: bool) -> Image.Image:
    img = Image.new("RGB", (240, 160))
    px = img.load()
    for ty in range(20):
        for tx in range(30):
            entry = struct.unpack_from("<H", rom_vram, map_base + (ty * 32 + tx) * 2)[0]
            tile = entry & 0x3FF
            hflip = (entry >> 10) & 1
            vflip = (entry >> 11) & 1
            pbank = (entry >> 12) & 0xF
            for y in range(8):
                for x in range(8):
                    sx = 7 - x if hflip else x
                    sy = 7 - y if vflip else y
                    if bpp8:
                        idx = rom_vram[char_base + tile * 64 + sy * 8 + sx]
                        color = struct.unpack_from("<H", pal, idx * 2)[0]
                    else:
                        byte = rom_vram[char_base + tile * 32 + sy * 4 + sx // 2]
                        idx = (byte >> 4) if sx & 1 else (byte & 0xF)
                        if idx == 0:
                            continue
                        color = struct.unpack_from("<H", pal, (pbank * 16 + idx) * 2)[0]
                    r = (color & 0x1F) * 8
                    g = ((color >> 5) & 0x1F) * 8
                    b = ((color >> 10) & 0x1F) * 8
                    px[tx * 8 + x, ty * 8 + y] = (r, g, b)
    return img


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--vram", type=Path, required=True)
    ap.add_argument("--pal", type=Path, required=True)
    ap.add_argument("--io", type=Path, required=True)
    ap.add_argument("--out", type=Path, required=True)
    args = ap.parse_args()

    vram = args.vram.read_bytes()
    pal = args.pal.read_bytes()
    io = args.io.read_bytes()
    args.out.parent.mkdir(parents=True, exist_ok=True)

    for i in range(4):
        cnt = struct.unpack_from("<H", io, 8 + i * 2)[0]
        if not (cnt & 0x40):  # BGxCNT bit 6? 实际是 BG 使能在 DISPCNT，这里只看已配置
            pass
        char_base = ((cnt >> 2) & 3) * 0x4000
        map_base = ((cnt >> 8) & 0x1F) * 0x800
        bpp8 = bool((cnt >> 7) & 1)
        img = render(vram, pal, char_base, map_base, bpp8)
        path = args.out.with_name(f"{args.out.name}_bg{i}.png")
        img.save(path)
        print(f"BG{i}: char {char_base:#06x} map {map_base:#06x} {'8bpp' if bpp8 else '4bpp'} -> {path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
