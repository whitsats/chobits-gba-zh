"""渲染 GBA OAM 精灵（4bpp / 8bpp，1D 映射），用于判断文字是否由精灵绘制。"""

from __future__ import annotations

import argparse
import struct
from pathlib import Path

from PIL import Image

SIZES = {
    (0, 0): (8, 8), (0, 1): (16, 16), (0, 2): (32, 32), (0, 3): (64, 64),
    (1, 0): (16, 8), (1, 1): (32, 8), (1, 2): (32, 16), (1, 3): (64, 32),
    (2, 0): (8, 16), (2, 1): (8, 32), (2, 2): (16, 32), (2, 3): (32, 64),
}


def render(vram: bytes, pal: bytes, oam: bytes, base: int = 0x10000) -> Image.Image:
    img = Image.new("RGBA", (240, 160), (0, 0, 0, 255))
    px = img.load()
    for i in range(127, -1, -1):
        a0, a1, a2 = struct.unpack_from("<HHH", oam, i * 8)
        y = a0 & 0xFF
        x = a1 & 0x1FF
        if y == 0 or y >= 160 or x >= 240 or (a0 & 0x300 == 0x200):
            continue
        shape = (a0 >> 14) & 3
        size = (a1 >> 14) & 3
        w, h = SIZES.get((shape, size), (8, 8))
        tile = a2 & 0x3FF
        pbank = (a2 >> 12) & 0xF
        hf = (a1 >> 12) & 1
        vf = (a1 >> 13) & 1
        for ty in range(h // 8):
            for tx in range(w // 8):
                t = tile + ty * (w // 8) + tx
                for yy in range(8):
                    for xx in range(8):
                        b = vram[base + t * 32 + yy * 4 + xx // 2]
                        v = (b >> 4) if xx & 1 else (b & 0xF)
                        if v == 0:
                            continue
                        c = struct.unpack_from("<H", pal, (pbank * 16 + v) * 2)[0]
                        dx = xx + (w - 8 - 2 * xx if hf else 0)
                        dy = yy + (h - 8 - 2 * yy if vf else 0)
                        ax, ay = x + tx * 8 + dx, y + ty * 8 + dy
                        if 0 <= ax < 240 and 0 <= ay < 160:
                            px[ax, ay] = ((c & 31) * 8, ((c >> 5) & 31) * 8, ((c >> 10) & 31) * 8, 255)
    return img


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--tag", required=True)
    ap.add_argument("--dir", type=Path, default=Path("local/analysis"))
    args = ap.parse_args()
    d = args.dir
    img = render(
        (d / f"bh4_vram_{args.tag}.bin").read_bytes(),
        (d / f"bh4_pal_{args.tag}.bin").read_bytes(),
        (d / f"bh4_oam_{args.tag}.bin").read_bytes(),
    )
    out = d / f"obj_{args.tag}.png"
    img.convert("RGB").save(out)
    print(f"写出 {out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
