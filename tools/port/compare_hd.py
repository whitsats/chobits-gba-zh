#!/usr/bin/env python3
"""1080p 成品对比：把两条超分链产出的同尺寸背景并排，并在 1:1 裁切上看硬边/光晕。

用法:
    python tools/port/compare_hd.py \
        --a local/port/chain/bg_hd_edsr_prev.png --label-a "EDSR 4×→4×→面积降采样" --time-a 58.0 \
        --b port/art/bg_classroom_hd.png --label-b "waifu2x anime 4×→4×→面积降采样" --time-b 2.7 \
        --crop 430,180,520,300 --out port/art/bench/compare_1080p.png
"""
from __future__ import annotations

import argparse
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

FONT_PATH = "port/fonts/NotoSansSC-VF.ttf"


def font(size):
    p = Path(FONT_PATH)
    return ImageFont.truetype(str(p), size) if p.exists() else ImageFont.load_default()


def stats(img):
    g = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY).astype(np.float32)
    gx = cv2.Sobel(g, cv2.CV_32F, 1, 0, ksize=3)
    gy = cv2.Sobel(g, cv2.CV_32F, 0, 1, ksize=3)
    m = np.sqrt(gx * gx + gy * gy)
    mu = cv2.blur(g, (3, 3))
    sd = np.sqrt(np.maximum(cv2.blur(g * g, (3, 3)) - mu * mu, 0))
    return {
        "lap_var": round(float(cv2.Laplacian(g.astype(np.uint8), cv2.CV_64F).var()), 1),
        "grad_p99": round(float(np.percentile(m, 99)), 1),
        "flat_frac": round(float((sd < 1.0).mean()), 3),
    }


def panel(img, lines, pad=12, lh=30):
    im = Image.fromarray(cv2.cvtColor(img, cv2.COLOR_BGR2RGB))
    out = Image.new("RGB", (im.width + pad * 2, im.height + pad * 2 + lh * len(lines)), (14, 14, 16))
    out.paste(im, (pad, pad))
    d = ImageDraw.Draw(out)
    f = font(20)
    for i, (txt, c) in enumerate(lines):
        d.text((pad, pad + im.height + 4 + lh * i), txt, font=f, fill=c)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--a", required=True); ap.add_argument("--label-a", default="A")
    ap.add_argument("--time-a", type=float, default=0.0)
    ap.add_argument("--b", required=True); ap.add_argument("--label-b", default="B")
    ap.add_argument("--time-b", type=float, default=0.0)
    ap.add_argument("--crop", default="430,180,520,300")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()

    ia = cv2.imread(a.a, cv2.IMREAD_COLOR)
    ib = cv2.imread(a.b, cv2.IMREAD_COLOR)
    if ia is None or ib is None:
        raise SystemExit("读不到输入图")
    if ia.shape != ib.shape:
        raise SystemExit(f"尺寸不一致 {ia.shape} vs {ib.shape}，不能 1:1 并排")

    x, y, w, h = [int(v) for v in a.crop.split(",")]
    ca, cb = ia[y:y + h, x:x + w], ib[y:y + h, x:x + w]
    sa, sb = stats(ca), stats(cb)

    pa = panel(ca, [
        (f"A: {a.label_a}", (235, 170, 120)),
        (f"1:1 裁切 {w}×{h} @({x},{y})  |  全链 {a.time_a:.1f}s/张", (205, 205, 205)),
        (f"lap_var {sa['lap_var']}  grad_p99 {sa['grad_p99']}  flat {sa['flat_frac']}", (170, 170, 170)),
    ])
    pb = panel(cb, [
        (f"B: {a.label_b}", (140, 230, 140)),
        (f"1:1 裁切 {w}×{h} @({x},{y})  |  全链 {a.time_b:.1f}s/张", (205, 205, 205)),
        (f"lap_var {sb['lap_var']}  grad_p99 {sb['grad_p99']}  flat {sb['flat_frac']}", (170, 170, 170)),
    ])
    head = Image.new("RGB", (pa.width + pb.width + 8, 62), (14, 14, 16))
    d = ImageDraw.Draw(head)
    d.text((10, 6), "1080p 成品对比 · 同一素材同一裁切、1:1 像素（未缩放）", font=font(22), fill=(240, 240, 240))
    d.text((10, 36), "grad_p99 越高=硬边越强；flat_frac 越高=越容易水彩化", font=font(17), fill=(165, 165, 165))
    canvas = Image.new("RGB", (pa.width + pb.width + 8, head.height + max(pa.height, pb.height)), (14, 14, 16))
    canvas.paste(head, (0, 0))
    canvas.paste(pa, (0, head.height))
    canvas.paste(pb, (pa.width + 8, head.height))
    canvas.save(a.out)
    print("wrote", a.out, "| A", sa, "| B", sb)


if __name__ == "__main__":
    main()
