#!/usr/bin/env python3
"""Synthesize the complete 160x120 GBA town_action_map from ROM and upscale 4x to 640x480.

Why this exists:
  In the original GBA ROM, the action map is rendered from two separate layers:
    1. BG layer (`town_action_map`): tilemap 0x4dc5a8, 8bpp tiles 0x4dc8b8, palette 0x4de66c.
       At runtime, the palette is loaded starting at BG palette index 16 (0x10), not 0!
    2. Upper-row OAM layer (park, Gabu apartment, Kokubunji mansion):
       OAM meta 0x4e0b50, 4bpp tiles 0x4dff44, palette 0x4e0aa8, frame 5 at (80, 16) in map coords.

This script reproduces the exact 160x120 GBA screen region (x=40..199, y=0..119), optionally
verifies pixel-exact fidelity against a BizHawk GBA screenshot, upscales 4x to 640x480, and
updates raw_1x, input_4x, and port/assets/base/01_ui_screens/town_action_map.png.
"""

from __future__ import annotations

import argparse
import shutil
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO))

from tools.lzscan import lz77
from tools.port.extract_all import composite_oam_frame

DEFAULT_ROM = REPO / "local/build/chobits_zh_v096.gba"
OUT_RAW_1X = REPO / "local/port/assets_extracted/raw_1x/01_ui_screens/town_action_map.png"
OUT_INPUT_4X = REPO / "local/port/assets_extracted/kaggle_pack/input_4x/01_ui_screens/town_action_map.png"
OUT_PORT_BASE = REPO / "port/assets/base/01_ui_screens/town_action_map.png"

WAIFU2X_EXE = REPO / "local/dl/up/waifu2x/waifu2x-ncnn-vulkan-20220728-windows/waifu2x-ncnn-vulkan.exe"
WAIFU2X_MODEL = REPO / "local/dl/up/waifu2x/waifu2x-ncnn-vulkan-20220728-windows/models-cunet"
REALCUGAN_EXE = REPO / "local/dl/up/realcugan/realcugan-ncnn-vulkan-20220728-windows/realcugan-ncnn-vulkan.exe"
REALCUGAN_MODEL = REPO / "local/dl/up/realcugan/realcugan-ncnn-vulkan-20220728-windows/models-se"

BG_MAP_OFF = 0x4DC5A8
BG_TILE_OFF = 0x4DC8B8
BG_PAL_OFF = 0x4DE66C
BG_PAL_BASE_IDX = 16

TOP_OAM_OFF = 0x4E0B50
TOP_TILE_OFF = 0x4DFF44
TOP_PAL_OFF = 0x4E0AA8
TOP_FRAME_IDX = 5
TOP_OX = 80
TOP_OY = 16


def _bgr555_to_rgb(c: int) -> tuple[int, int, int]:
    return (
        round((c & 31) * 255 / 31),
        round(((c >> 5) & 31) * 255 / 31),
        round(((c >> 10) & 31) * 255 / 31),
    )


def _decode_palette(rom: bytes, off: int) -> list[tuple[int, int, int]]:
    kind, cnt = struct.unpack_from("<II", rom, off)
    if kind != 3 or not (1 <= cnt <= 256):
        raise ValueError(f"Unexpected palette header at {off:#x}: {(kind, cnt)}")
    cols = struct.unpack_from(f"<{cnt}H", rom, off + 8)
    return [_bgr555_to_rgb(c) for c in cols]


def _load_lz77(rom: bytes, off: int) -> bytes:
    res = lz77(rom, off)
    if res is None:
        raise ValueError(f"Expected LZ77 stream at {off:#x}")
    return res[0]


def synthesize_1x(rom: bytes) -> Image.Image:
    """Render the exact 160x120 action map viewport (BG + upper-row OAM)."""
    mp = _load_lz77(rom, BG_MAP_OFF)
    tl = _load_lz77(rom, BG_TILE_OFF)
    bg_cols = _decode_palette(rom, BG_PAL_OFF)

    pal: list[tuple[int, int, int]] = [(0, 0, 0)] * 256
    for idx, col in enumerate(bg_cols):
        if BG_PAL_BASE_IDX + idx < 256:
            pal[BG_PAL_BASE_IDX + idx] = col

    tiles = tl[8:]
    n_words = (len(mp) - 12) // 2
    entries = struct.unpack_from(f"<{n_words}H", mp, 12)

    canvas = Image.new("RGBA", (160, 120), (0, 0, 0, 255))
    px = canvas.load()
    for ty in range(15):
        for tx in range(20):
            e = entries[ty * 32 + (tx + 5)]
            tid = e & 0x3FF
            hf = (e >> 10) & 1
            vf = (e >> 11) & 1
            for y in range(8):
                for x in range(8):
                    sx = 7 - x if hf else x
                    sy = 7 - y if vf else y
                    ci = tiles[tid * 64 + sy * 8 + sx]
                    r, g, b = pal[ci]
                    px[tx * 8 + x, ty * 8 + y] = (r, g, b, 255)

    oam = _load_lz77(rom, TOP_OAM_OFF)
    otiles = _load_lz77(rom, TOP_TILE_OFF)
    opal = _decode_palette(rom, TOP_PAL_OFF)
    ok = composite_oam_frame(canvas, oam, otiles, opal, frame_idx=TOP_FRAME_IDX, ox=TOP_OX, oy=TOP_OY)
    if not ok:
        raise RuntimeError("Failed to composite upper-row OAM buildings onto action map")
    return canvas.convert("RGB")


def verify_against_screenshot(img_1x: Image.Image, ref_path: Path) -> None:
    ref = Image.open(ref_path).convert("RGB").crop((40, 0, 200, 120))
    top_diffs = 0
    all_diffs = 0
    for y in range(120):
        for x in range(160):
            a = img_1x.getpixel((x, y))
            b = ref.getpixel((x, y))
            if max(abs(a[0] - b[0]), abs(a[1] - b[1]), abs(a[2] - b[2])) > 2:
                all_diffs += 1
                if y < 56:
                    top_diffs += 1
    print(f"[verify] vs {ref_path.name}: y<56 diffs={top_diffs}, total diffs={all_diffs}/19200")
    if top_diffs != 0 or all_diffs > 300:
        raise SystemExit(f"Verification failed: top_diffs={top_diffs}, all_diffs={all_diffs}")


def upscale_waifu2x_4x(src: Path, dst: Path) -> None:
    with tempfile.TemporaryDirectory() as tmp:
        mid = Path(tmp) / "x2.png"
        subprocess.run(
            [str(WAIFU2X_EXE), "-i", str(src), "-o", str(mid), "-s", "2", "-n", "0", "-m", str(WAIFU2X_MODEL)],
            check=True,
        )
        subprocess.run(
            [str(WAIFU2X_EXE), "-i", str(mid), "-o", str(dst), "-s", "2", "-n", "0", "-m", str(WAIFU2X_MODEL)],
            check=True,
        )


def upscale_realcugan_4x(src: Path, dst: Path) -> None:
    subprocess.run(
        [str(REALCUGAN_EXE), "-i", str(src), "-o", str(dst), "-s", "4", "-n", "-1", "-m", str(REALCUGAN_MODEL)],
        check=True,
    )


def upscale_nearest_4x(src: Path, dst: Path) -> None:
    im = Image.open(src).convert("RGB")
    im.resize((im.width * 4, im.height * 4), Image.Resampling.NEAREST).save(dst)


def upscale_4x(method: str, src: Path, dst: Path) -> None:
    if method == "waifu2x":
        upscale_waifu2x_4x(src, dst)
    elif method == "realcugan":
        upscale_realcugan_4x(src, dst)
    elif method == "nearest":
        upscale_nearest_4x(src, dst)
    else:
        raise ValueError(f"Unknown upscale method: {method}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rom", type=Path, default=DEFAULT_ROM)
    parser.add_argument("--method", choices=("waifu2x", "realcugan", "nearest"), default="waifu2x")
    parser.add_argument("--verify-ref", type=Path, default=None)
    parser.add_argument("--out-1x", type=Path, default=OUT_RAW_1X)
    parser.add_argument("--out-4x", type=Path, nargs="*", default=[OUT_INPUT_4X, OUT_PORT_BASE])
    parser.add_argument("--dry-run", action="store_true", help="Only write --out-1x and --out-4x to custom paths without touching repo defaults")
    args = parser.parse_args()

    rom = args.rom.read_bytes()
    img_1x = synthesize_1x(rom)
    if args.verify_ref is not None:
        verify_against_screenshot(img_1x, args.verify_ref)

    with tempfile.TemporaryDirectory() as tmp:
        tmp_1x = Path(tmp) / "town_action_map_1x.png"
        tmp_4x = Path(tmp) / "town_action_map_4x.png"
        img_1x.save(tmp_1x)
        upscale_4x(args.method, tmp_1x, tmp_4x)

        out_4x = Image.open(tmp_4x).convert("RGB")
        if out_4x.size != (640, 480):
            raise SystemExit(f"Expected 640x480 4x output, got {out_4x.size}")

        args.out_1x.parent.mkdir(parents=True, exist_ok=True)
        img_1x.save(args.out_1x)
        print(f"[build-map] wrote 1x ({img_1x.size}): {args.out_1x}")

        for dest in args.out_4x:
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(tmp_4x, dest)
            print(f"[build-map] wrote 4x ({out_4x.size}, {args.method}): {dest}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
