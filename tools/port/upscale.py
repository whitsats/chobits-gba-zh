#!/usr/bin/env python3
"""4× 超分管线：把 GBA 1× 素材放大到 4×，并生成带标注的并排比对图。

用法:
    python tools/port/upscale.py --in port/art/bg_classroom_1x.png \
        --out port/art/bg_classroom_4x.png --compare port/art/compare_bg.png \
        --model local/dl/EDSR_x4.pb --label "教室背景 BG0"

算法选择（按可用性回退，实测结果写进 --compare 的标注）:
    1. cv2.dnn_superres + EDSR_x4    —— 真实 AI 超分（需 opencv-contrib 与 .pb 模型）
    2. cv2.INTER_LANCZOS4            —— 降级对照（传统重采样，非 AI）
"""
from __future__ import annotations
import argparse, time, sys
from pathlib import Path
import cv2
import numpy as np

FONT = "port/fonts/NotoSansSC-VF.ttf"

def upscale_edsr(img, model):
    sr = cv2.dnn_superres.DnnSuperResImpl_create()
    sr.readModel(str(model)); sr.setModel("edsr", 4)
    t0 = time.time(); out = sr.upsample(img); dt = time.time() - t0
    return out, dt, "EDSR_x4 (cv2.dnn_superres)"

def upscale_lanczos(img):
    t0 = time.time()
    out = cv2.resize(img, None, fx=4, fy=4, interpolation=cv2.INTER_LANCZOS4)
    return out, time.time() - t0, "Lanczos4 (降级对照, 非 AI)"

def nearest(img):
    return cv2.resize(img, None, fx=4, fy=4, interpolation=cv2.INTER_NEAREST)

def annotate(bgr, lines, pad=14, line_h=34):
    """PIL 绘制中文标注（cv2.putText 不支持 CJK）。"""
    from PIL import Image, ImageDraw, ImageFont
    rgb = cv2.cvtColor(bgr, cv2.COLOR_BGR2RGB)
    im = Image.fromarray(rgb)
    out = Image.new("RGB", (im.width, im.height + pad * 2 + line_h * len(lines)), (22, 22, 22))
    out.paste(im, (0, pad))
    d = ImageDraw.Draw(out)
    font = ImageFont.truetype(FONT, 20) if Path(FONT).exists() else ImageFont.load_default()
    for i, ln in enumerate(lines):
        d.text((12, pad + im.height + 6 + line_h * i), ln, font=font, fill=(236, 236, 236))
    return cv2.cvtColor(np.array(out), cv2.COLOR_RGB2BGR)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="src", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--compare", required=True)
    ap.add_argument("--model", default="local/dl/EDSR_x4.pb")
    ap.add_argument("--label", default="")
    ap.add_argument("--crop", default="160,120,200,150", help="x,y,w,h 局部放大区（1× 坐标）")
    a = ap.parse_args()

    bgr = cv2.imread(a.src, cv2.IMREAD_COLOR)
    if bgr is None:
        sys.exit(f"读不到 {a.src}")
    h, w = bgr.shape[:2]

    method, dt = None, 0.0
    if Path(a.model).exists() and hasattr(cv2, "dnn_superres"):
        try:
            up, dt, method = upscale_edsr(bgr, a.model)
        except Exception as e:                     # 模型/后端不可用 -> 显式降级
            print("EDSR 不可用:", e)
            up, dt, method = upscale_lanczos(bgr)
    else:
        up, dt, method = upscale_lanczos(bgr)
    cv2.imwrite(a.out, up)

    x, y, cw, ch = [int(v) for v in a.crop.split(",")]
    crop1 = nearest(bgr)[y*4:(y+ch)*4, x*4:(x+cw)*4]
    crop4 = up[y*4:(y+ch)*4, x*4:(x+cw)*4]
    sep = np.full((crop1.shape[0], 8, 3), 255, np.uint8)
    pair = np.hstack([crop1, sep, crop4])
    pair = cv2.resize(pair, (pair.shape[1]*2, pair.shape[0]*2), interpolation=cv2.INTER_NEAREST)

    panel = annotate(pair, [
        f"{a.label}  |  源 {w}x{h}  ->  4x {up.shape[1]}x{up.shape[0]}",
        f"左: 1x 最近邻放大 (baseline)    右: {method}",
        f"算法耗时 {dt:.2f}s (CPU, {a.model if 'EDSR' in method else 'n/a'})",
        f"局部区域 1x 坐标 x{x} y{y} {cw}x{ch}，左右各放大 8x 便于比细节",
    ])
    cv2.imwrite(a.compare, panel)
    print(f"{method}  {w}x{h} -> {up.shape[1]}x{up.shape[0]}  {dt:.2f}s  -> {a.out}")
    print("compare ->", a.compare)

if __name__ == "__main__":
    main()
