#!/usr/bin/env python3
"""超分候选同赛道对比：同一张 1× 素材，跑多个算法，出主比对图 + 细节裁切 + 量化指标。

用法:
    python tools/port/upscale_bench.py --in port/art/bg_classroom_1x.png \
        --out-dir port/art/bench \
        --edl local/dl/EDSR_x4.pb \
        --waifu2x <path>/waifu2x-ncnn-vulkan.exe \
        --realcugan <path>/realcugan-ncnn-vulkan.exe

候选与标注规则（不许混标）:
    nearest    重采样        REAL=否（降级对照）
    lanczos    重采样        REAL=否（降级对照）
    edsr       AI 推理        REAL=是（照片向，cv2.dnn_superres）
    waifu2x    AI 推理        REAL=是（anime 向，ncnn-vulkan）
    realcugan  AI 推理        REAL=是（anime 向，ncnn-vulkan）
外部程序不存在时，该格标 "未运行"，绝不拿别的结果顶替。
"""
from __future__ import annotations

import argparse
import json
import subprocess
import time
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

FONT_PATH = "port/fonts/NotoSansSC-VF.ttf"


def _font(size: int):
    p = Path(FONT_PATH)
    return ImageFont.truetype(str(p), size) if p.exists() else ImageFont.load_default()


def run_nearest(bgr):
    t0 = time.time()
    out = cv2.resize(bgr, None, fx=4, fy=4, interpolation=cv2.INTER_NEAREST)
    return out, time.time() - t0


def run_lanczos(bgr):
    t0 = time.time()
    out = cv2.resize(bgr, None, fx=4, fy=4, interpolation=cv2.INTER_LANCZOS4)
    return out, time.time() - t0


def run_edsr(bgr, model):
    sr = cv2.dnn_superres.DnnSuperResImpl_create()
    sr.readModel(str(model))
    sr.setModel("edsr", 4)
    t0 = time.time()
    out = sr.upsample(bgr)
    return out, time.time() - t0


def run_external(exe: Path, bgr, args, tmp: Path):
    """调用 ncnn-vulkan 程序。返回 (图像, 秒)。"""
    tmp.parent.mkdir(parents=True, exist_ok=True)
    cv2.imwrite(str(tmp), bgr)
    outp = tmp.with_name(tmp.stem + "_x4.png")
    if outp.exists():
        outp.unlink()
    t0 = time.time()
    cp = subprocess.run([str(exe), "-i", str(tmp), "-o", str(outp)] + args,
                        capture_output=True, text=True)
    dt = time.time() - t0
    if cp.returncode != 0 or not outp.exists():
        raise RuntimeError(f"{exe.name} 失败 rc={cp.returncode}: {(cp.stderr or '')[-400:]}")
    img = cv2.imread(str(outp), cv2.IMREAD_COLOR)
    outp.unlink()
    return img, dt


# ---------- 指标 ----------
def lap_var(img) -> float:
    """Laplacian 方差：越高越锐（对噪声也敏感，配合看）。"""
    g = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
    return float(cv2.Laplacian(g, cv2.CV_64F).var())


def hf_ratio(img) -> float:
    """FFT 高频能量占比（半径 > 1/8 图宽）：细节密度旁证。"""
    g = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY).astype(np.float32)
    f = np.fft.fftshift(np.abs(np.fft.fft2(g)))
    h, w = f.shape
    yy, xx = np.ogrid[:h, :w]
    r = np.sqrt((yy - h // 2) ** 2 + (xx - w // 2) ** 2)
    hi = r > 0.125 * min(h, w)
    tot = f.sum()
    return float(f[hi].sum() / tot) if tot else 0.0


def grad_p99(img) -> float:
    """Sobel 梯度 99 分位：硬边强度。水彩化/柔化会显著拉低。"""
    g = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY).astype(np.float32)
    gx = cv2.Sobel(g, cv2.CV_32F, 1, 0, ksize=3)
    gy = cv2.Sobel(g, cv2.CV_32F, 0, 1, ksize=3)
    m = np.sqrt(gx * gx + gy * gy)
    return float(np.percentile(m, 99))


def flat_frac(img) -> float:
    """3×3 局部标准差 < 1 的像素占比：越高越像"抹平"的水彩块。"""
    g = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY).astype(np.float32)
    mu = cv2.blur(g, (3, 3))
    sd = np.sqrt(np.maximum(cv2.blur(g * g, (3, 3)) - mu * mu, 0))
    return float((sd < 1.0).mean())


def ringing(img) -> float:
    """强边附近的过冲（halo）：在梯度前 1% 的像素周围取局部极值 - 中值，再除以对比度。"""
    g = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY).astype(np.float32)
    gx = cv2.Sobel(g, cv2.CV_32F, 1, 0, ksize=3)
    gy = cv2.Sobel(g, cv2.CV_32F, 0, 1, ksize=3)
    m = np.sqrt(gx * gx + gy * gy)
    thr = np.percentile(m, 99)
    ys, xs = np.where(m >= thr)
    vals = []
    k = 2  # 4× 图上 ±2px
    h, w = g.shape
    for y, x in zip(ys[:2000], xs[:2000]):
        if k <= y < h - k and k <= x < w - k:
            win = g[y - k:y + k + 1, x - k:x + k + 1]
            lo, hi = np.percentile(win, 10), np.percentile(win, 90)
            if hi - lo > 8:
                vals.append((win.max() - hi) / (hi - lo))
    return float(np.mean(vals)) if vals else 0.0


def cell_panel(img, lines, pad=10, lh=30):
    im = Image.fromarray(cv2.cvtColor(img, cv2.COLOR_BGR2RGB))
    out = Image.new("RGB", (im.width + pad * 2, im.height + pad * 2 + lh * len(lines)), (18, 18, 20))
    out.paste(im, (pad, pad))
    d = ImageDraw.Draw(out)
    f = _font(19)
    for i, (txt, color) in enumerate(lines):
        d.text((pad, pad + im.height + 4 + lh * i), txt, font=f, fill=color)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="src", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--edl", default="local/dl/EDSR_x4.pb")
    ap.add_argument("--waifu2x", default="")
    ap.add_argument("--realcugan", default="")
    ap.add_argument("--dialog-crop", default="0,78,160,34", help="1× 坐标 x,y,w,h 对话框覆盖区")
    ap.add_argument("--detail-crop", default="40,8,70,34", help="1× 坐标 x,y,w,h 高频细节区")
    a = ap.parse_args()

    outdir = Path(a.out_dir)
    outdir.mkdir(parents=True, exist_ok=True)
    tmp = Path("local/port/bench_tmp.png")

    bgr = cv2.imread(a.src, cv2.IMREAD_COLOR)
    if bgr is None:
        raise SystemExit(f"读不到 {a.src}")
    h, w = bgr.shape[:2]

    cands = []   # (key, label, real, image, seconds)
    cands.append(("nearest", "最近邻 4×（重采样降级对照）", False, *run_nearest(bgr)))
    cands.append(("lanczos", "Lanczos4 4×（重采样降级对照）", False, *run_lanczos(bgr)))

    if Path(a.edl).exists():
        try:
            cands.append(("edsr", "EDSR_x4（AI·照片向, cv2.dnn_superres）", True, *run_edsr(bgr, a.edl)))
        except Exception as e:
            print("EDSR 未运行:", e)
            cands.append(("edsr", "EDSR_x4（未运行：模型/后端不可用）", None, None, None))
    else:
        cands.append(("edsr", "EDSR_x4（未运行：缺 .pb 模型）", None, None, None))

    waifu = Path(a.waifu2x) if a.waifu2x else None
    if waifu and waifu.exists():
        try:
            cands.append(("waifu2x", "waifu2x cunet -n0（AI·anime 向, ncnn-vulkan）", True,
                          *run_external(waifu, bgr, ["-s", "4", "-n", "0", "-m", "models-cunet"], tmp)))
        except Exception as e:
            print("waifu2x 未运行:", e)
            cands.append(("waifu2x", "waifu2x（未运行：执行失败）", None, None, None))
    else:
        cands.append(("waifu2x", "waifu2x（未运行：未提供可执行文件）", None, None, None))

    if waifu and waifu.exists():
        try:
            cands.append(("waifu2x_anime", "waifu2x upconv_7_anime -n0（AI·anime 专用模型）", True,
                          *run_external(waifu, bgr, ["-s", "4", "-n", "0",
                                                     "-m", "models-upconv_7_anime_style_art_rgb"], tmp)))
        except Exception as e:
            print("waifu2x_anime 未运行:", e)

    cugan = Path(a.realcugan) if a.realcugan else None
    if cugan and cugan.exists():
        try:
            cands.append(("realcugan", "Real-CUGAN se 4× -n -1（AI·anime 向）", True,
                          *run_external(cugan, bgr, ["-s", "4", "-n", "-1", "-m", "models-se"], tmp)))
        except Exception as e:
            print("realcugan 未运行:", e)
            cands.append(("realcugan", "Real-CUGAN（未运行：执行失败）", None, None, None))
    else:
        cands.append(("realcugan", "Real-CUGAN（未运行：未提供可执行文件）", None, None, None))

    # 落盘 4× 结果 + 指标
    metrics = {}
    for key, label, real, img, dt in cands:
        if img is None:
            continue
        cv2.imwrite(str(outdir / f"{key}_4x.png"), img)
        metrics[key] = {
            "label": label, "real": real, "seconds": round(dt, 2),
            "lap_var": round(lap_var(img), 1),
            "hf_ratio": round(hf_ratio(img), 4),
            "grad_p99": round(grad_p99(img), 1),
            "flat_frac": round(flat_frac(img), 3),
            "ringing": round(ringing(img), 3),
        }
    # ---- 主比对图：每算法一格，等比缩略 + 标注 ----
    cells = []
    thumb_w = 480
    for key, label, real, img, dt in cands:
        if img is None:
            ph = np.full((int(h * thumb_w / w), thumb_w, 3), 40, np.uint8)
            cells.append(cell_panel(ph, [
                (f"{label}", (250, 170, 90)),
                (f"源 {w}×{h} → 未运行", (200, 200, 200)),
            ]))
            continue
        th = cv2.resize(img, (thumb_w, int(img.shape[0] * thumb_w / img.shape[1])),
                        interpolation=cv2.INTER_AREA)
        tag = f"真跑·AI {dt:.2f}s" if real else f"真跑·重采样 {dt:.2f}s"
        cells.append(cell_panel(th, [
            (f"{label}", (140, 230, 140) if real else (250, 170, 90)),
            (f"源 {w}×{h} → 4× {img.shape[1]}×{img.shape[0]}  |  {tag}", (205, 205, 205)),
        ]))

    cols = 3
    rows = [cells[i:i + cols] for i in range(0, len(cells), cols)]
    roww = max(sum(c.width for c in r) + 8 * (len(r) - 1) for r in rows)
    rowh = sum(max(c.height for c in r) for r in rows) + 8 * (len(rows) - 1)
    main_img = Image.new("RGB", (roww, rowh), (12, 12, 14))
    y = 0
    for r in rows:
        x = 0
        for c in r:
            main_img.paste(c, (x, y))
            x += c.width + 8
        y += max(c.height for c in r) + 8
    title = Image.new("RGB", (roww, 84), (12, 12, 14))
    d = ImageDraw.Draw(title)
    d.text((12, 10), f"超分同赛道对比 · 素材: {Path(a.src).name}（Chobits GBA 教室 BG0, ROM VRAM 还原）", font=_font(24), fill=(240, 240, 240))
    d.text((12, 46), "绿=AI 推理真跑    橙=重采样降级对照    灰=未运行（不拿别的结果顶替）", font=_font(19), fill=(180, 180, 180))
    canvas = Image.new("RGB", (roww, rowh + title.height), (12, 12, 14))
    canvas.paste(title, (0, 0))
    canvas.paste(main_img, (0, title.height))
    canvas.save(outdir / "compare_main.png")

    # ---- 细节裁切：3 列网格，每格标全素材/倍数/算法/耗时/真跑-降级 ----
    src_name = Path(a.src).name
    for name, box in (("dialog", a.dialog_crop), ("detail", a.detail_crop)):
        x, y0, cw, ch = [int(v) for v in box.split(",")]
        tiles = []
        target_w = 560
        for key, label, real, img, dt in cands:
            if img is None:
                continue
            crop = img[y0 * 4:(y0 + ch) * 4, x * 4:(x + cw) * 4]
            f = target_w / crop.shape[1]
            zoom = cv2.resize(crop, (target_w, int(crop.shape[0] * f)), interpolation=cv2.INTER_NEAREST)
            kind = "AI 推理·真跑" if real else "重采样·降级对照"
            tiles.append(cell_panel(zoom, [
                (f"{key}", (140, 230, 140) if real else (250, 170, 90)),
                (f"源 {src_name} {w}×{h} → 4×  |  {dt:.2f}s", (200, 200, 200)),
                (f"{label.split('（')[0]}", (200, 200, 200)),
                (kind, (140, 230, 140) if real else (250, 170, 90)),
            ], lh=27))
        cols = 3
        rows = [tiles[i:i + cols] for i in range(0, len(tiles), cols)]
        cw_max = max(t.width for t in tiles)
        rh = [max(t.height for t in r) for r in rows]
        grid = Image.new("RGB", (cw_max * cols + 6 * (cols - 1), sum(rh) + 6 * (len(rows) - 1)), (12, 12, 14))
        yy = 0
        for r, h_ in zip(rows, rh):
            for i, t in enumerate(r):
                grid.paste(t, (i * (cw_max + 6), yy))
            yy += h_ + 6
        head = Image.new("RGB", (grid.width, 60), (12, 12, 14))
        d = ImageDraw.Draw(head)
        d.text((10, 6), f"细节裁切 · {name} 区（1× 坐标 x{x} y{y0} {cw}×{ch}），4× 结果再放大 {target_w/(cw*4):.1f}× 看像素台阶",
               font=_font(20), fill=(235, 235, 235))
        d.text((10, 32), "放大用最近邻，不引入新插值；格子颜色：绿=AI 真跑，橙=重采样降级", font=_font(17), fill=(170, 170, 170))
        out_img = Image.new("RGB", (grid.width, grid.height + head.height), (12, 12, 14))
        out_img.paste(head, (0, 0)); out_img.paste(grid, (0, head.height))
        out_img.save(outdir / f"crop_{name}.png")
        print("crop ->", outdir / f"crop_{name}.png")

    (outdir / "metrics.json").write_text(json.dumps(metrics, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(metrics, ensure_ascii=False, indent=2))
    print("main ->", outdir / "compare_main.png")


if __name__ == "__main__":
    main()
