#!/usr/bin/env python3
"""Fix jagged 4x pixel edges on Chii RGBA cutouts and upscale 04_op_hands_anim_bg to 4x.

Why this exists:
  1. 04_op_hands_anim_rgba (28), 04_chii_closeup_rgba (19), and 04_chii_bust_rgba (18)
     originally had nearest-neighbor / hard-thresholded alpha on 4x upscales, leaving
     4x4 staircase jaggies and 1px fringe halos.
  2. 04_op_hands_anim_bg (28) was still 160x120 in base/, causing blocky pixels during
     the OP hands sequence.

Pipeline:
  - For RGBA categories:
      a) Color-bleed RGB into transparent (alpha == 0) pixels via 8 rounds of 3x3
         neighbor averaging so waifu2x never smears black/white background halos inward.
      b) Batch-upscale bled RGB 4x (2x twice) via waifu2x-ncnn-vulkan (models-cunet).
      c) Batch-upscale 1x alpha mask 4x (2x twice) via waifu2x-ncnn-vulkan, then apply
         smooth edge tightening clip((a - 56) / (216 - 56), 0, 1) * 255 to strip 1x
         palette fringe while keeping smooth anti-aliased edges.
      d) Recombine RGB + anti-aliased Alpha.
  - For 04_op_hands_anim_bg:
      Upscale 160x120 -> 640x480 via waifu2x (2x twice).
  - Preserve byte-exact deduplication for op_bg_27 -> op_bg_26 and op_hands_27 -> op_hands_26.
"""

from __future__ import annotations

import argparse
import shutil
import subprocess
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

REPO = Path(__file__).resolve().parents[2]
RAW_1X = REPO / "local/port/assets_extracted/raw_1x"
INPUT_4X = REPO / "local/port/assets_extracted/kaggle_pack/input_4x"
PORT_BASE = REPO / "port/assets/base"

WAIFU2X_EXE = REPO / "local/dl/up/waifu2x/waifu2x-ncnn-vulkan-20220728-windows/waifu2x-ncnn-vulkan.exe"
WAIFU2X_MODEL = REPO / "local/dl/up/waifu2x/waifu2x-ncnn-vulkan-20220728-windows/models-cunet"

RGBA_CATS = (
    "04_op_hands_anim_rgba",
    "04_chii_closeup_rgba",
    "04_chii_bust_rgba",
)
BG_CAT = "04_op_hands_anim_bg"

# Exact duplicate pairs in manifest.json that must stay byte-identical
DUP_COPIES = {
    "04_op_hands_anim_bg/op_bg_27.png": "04_op_hands_anim_bg/op_bg_26.png",
    "04_op_hands_anim_rgba/op_hands_27.png": "04_op_hands_anim_rgba/op_hands_26.png",
}


def color_bleed_rgb(rgba: np.ndarray, rounds: int = 8) -> np.ndarray:
    """Propagate foreground RGB colors outward into transparent pixels."""
    rgb = rgba[:, :, :3].astype(np.float32)
    mask = rgba[:, :, 3] > 0
    for _ in range(rounds):
        if mask.all():
            break
        h, w = mask.shape
        acc = np.zeros_like(rgb)
        cnt = np.zeros((h, w), dtype=np.float32)
        m_pad = np.pad(mask, 1, mode="constant", constant_values=False)
        r_pad = np.pad(rgb, ((1, 1), (1, 1), (0, 0)), mode="constant", constant_values=0.0)
        for dy in range(3):
            for dx in range(3):
                if dy == 1 and dx == 1:
                    continue
                nm = m_pad[dy : dy + h, dx : dx + w]
                nr = r_pad[dy : dy + h, dx : dx + w]
                acc[nm] += nr[nm]
                cnt[nm] += 1.0
        fill = (~mask) & (cnt > 0)
        if not fill.any():
            break
        rgb[fill] = acc[fill] / cnt[fill, None]
        mask |= fill
    return np.clip(np.round(rgb), 0, 255).astype(np.uint8)


def _run_waifu2x_dir_4x(src_dir: Path, dst_dir: Path) -> None:
    with tempfile.TemporaryDirectory() as mid_tmp:
        mid_dir = Path(mid_tmp) / "x2"
        mid_dir.mkdir(parents=True, exist_ok=True)
        dst_dir.mkdir(parents=True, exist_ok=True)
        subprocess.run(
            [str(WAIFU2X_EXE), "-i", str(src_dir), "-o", str(mid_dir), "-s", "2", "-n", "0", "-m", str(WAIFU2X_MODEL), "-f", "png"],
            check=True,
        )
        subprocess.run(
            [str(WAIFU2X_EXE), "-i", str(mid_dir), "-o", str(dst_dir), "-s", "2", "-n", "0", "-m", str(WAIFU2X_MODEL), "-f", "png"],
            check=True,
        )


def process_rgba_category(cat: str, alpha_low: float, alpha_high: float) -> list[Path]:
    raw_dir = RAW_1X / cat
    raw_files = sorted(raw_dir.glob("*.png"))
    written: list[Path] = []
    with tempfile.TemporaryDirectory() as tmp:
        tmp_path = Path(tmp)
        rgb_in = tmp_path / "rgb_in"
        alpha_in = tmp_path / "alpha_in"
        rgb_out = tmp_path / "rgb_out"
        alpha_out = tmp_path / "alpha_out"
        rgb_in.mkdir()
        alpha_in.mkdir()

        items: list[tuple[str, tuple[int, int]]] = []
        for p in raw_files:
            rel = f"{cat}/{p.name}"
            if rel in DUP_COPIES:
                continue
            im = Image.open(p).convert("RGBA")
            arr = np.asarray(im)
            bled = color_bleed_rgb(arr)
            Image.fromarray(bled, mode="RGB").save(rgb_in / p.name)
            a_mask = np.where(arr[:, :, 3] > 0, 255, 0).astype(np.uint8)
            Image.fromarray(a_mask, mode="L").save(alpha_in / p.name)
            items.append((p.name, (im.width * 4, im.height * 4)))

        _run_waifu2x_dir_4x(rgb_in, rgb_out)
        _run_waifu2x_dir_4x(alpha_in, alpha_out)

        for fname, expected_size in items:
            rgb_im = Image.open(rgb_out / fname).convert("RGB")
            a_im = Image.open(alpha_out / fname).convert("L")
            if rgb_im.size != expected_size:
                rgb_im = rgb_im.resize(expected_size, Image.Resampling.LANCZOS)
            if a_im.size != expected_size:
                a_im = a_im.resize(expected_size, Image.Resampling.LANCZOS)

            a_im = a_im.filter(ImageFilter.GaussianBlur(radius=1.2))
            a_arr = np.asarray(a_im, dtype=np.float32)
            a_clean = np.clip((a_arr - alpha_low) / (alpha_high - alpha_low), 0.0, 1.0) * 255.0
            rgba = np.dstack([np.asarray(rgb_im, dtype=np.uint8), np.round(a_clean).astype(np.uint8)])
            out_im = Image.fromarray(rgba, mode="RGBA")

            for root in (INPUT_4X, PORT_BASE):
                dest = root / cat / fname
                dest.parent.mkdir(parents=True, exist_ok=True)
                out_im.save(dest)
                written.append(dest)

    return written


def process_bg_category(cat: str) -> list[Path]:
    raw_dir = RAW_1X / cat
    raw_files = sorted(raw_dir.glob("*.png"))
    written: list[Path] = []
    with tempfile.TemporaryDirectory() as tmp:
        tmp_path = Path(tmp)
        bg_in = tmp_path / "bg_in"
        bg_out = tmp_path / "bg_out"
        bg_in.mkdir()
        items: list[tuple[str, tuple[int, int]]] = []
        for p in raw_files:
            rel = f"{cat}/{p.name}"
            if rel in DUP_COPIES:
                continue
            im = Image.open(p).convert("RGB")
            im.save(bg_in / p.name)
            items.append((p.name, (im.width * 4, im.height * 4)))
        _run_waifu2x_dir_4x(bg_in, bg_out)
        for fname, expected_size in items:
            out_im = Image.open(bg_out / fname).convert("RGB")
            if out_im.size != expected_size:
                out_im = out_im.resize(expected_size, Image.Resampling.LANCZOS)
            for root in (INPUT_4X, PORT_BASE):
                dest = root / cat / fname
                dest.parent.mkdir(parents=True, exist_ok=True)
                out_im.save(dest)
                written.append(dest)
    return written


def sync_duplicates() -> None:
    for dup_rel, canon_rel in DUP_COPIES.items():
        for root in (INPUT_4X, PORT_BASE):
            src = root / canon_rel
            dst = root / dup_rel
            if src.is_file():
                dst.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(src, dst)


def make_compare(out_path: Path) -> None:
    samples = [
        ("op_hands_20 (composited on op_bg_20)", PORT_BASE / "04_op_hands_anim_bg/op_bg_20.png", PORT_BASE / "04_op_hands_anim_rgba/op_hands_20.png"),
        ("chii_closeup_00 (on dark bg)", None, PORT_BASE / "04_chii_closeup_rgba/chii_closeup_00.png"),
        ("00_BU_motohuku_bust04 (on dark bg)", None, PORT_BASE / "04_chii_bust_rgba/00_BU_motohuku_bust04.png"),
    ]
    rows: list[Image.Image] = []
    for _label, bg_p, fg_p in samples:
        fg = Image.open(fg_p).convert("RGBA")
        if bg_p is not None and bg_p.exists():
            bg = Image.open(bg_p).convert("RGBA").resize(fg.size, Image.Resampling.BILINEAR)
        else:
            bg = Image.new("RGBA", fg.size, (32, 24, 42, 255))
        comp = Image.alpha_composite(bg, fg).convert("RGB")
        # Crop center-right detail at 1:1 (max width 640)
        if comp.width > 640:
            comp = comp.resize((640, int(640 * comp.height / comp.width)), Image.Resampling.LANCZOS)
        rows.append(comp)
    w = max(r.width for r in rows)
    h = sum(r.height + 10 for r in rows)
    canvas = Image.new("RGB", (w, h), (18, 16, 24))
    y = 0
    for r in rows:
        canvas.paste(r, (0, y))
        y += r.height + 10
    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path)
    print(f"[fix-edges] compare saved: {out_path}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--alpha-low", type=float, default=108.0)
    parser.add_argument("--alpha-high", type=float, default=228.0)
    parser.add_argument("--compare-out", type=Path, default=None)
    args = parser.parse_args()

    total = 0
    for cat in RGBA_CATS:
        written = process_rgba_category(cat, args.alpha_low, args.alpha_high)
        print(f"[fix-edges] {cat}: wrote {len(written)} PNGs")
        total += len(written)
    bg_written = process_bg_category(BG_CAT)
    print(f"[fix-edges] {BG_CAT}: wrote {len(bg_written)} PNGs")
    total += len(bg_written)
    sync_duplicates()
    print(f"[fix-edges] synced {len(DUP_COPIES)} duplicate pairs; total writes={total}")

    if args.compare_out is not None:
        make_compare(args.compare_out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
