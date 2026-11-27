#!/usr/bin/env python3
"""mg-scan.py：定位小游戏底部按键提示条、切分图标、生成模板与序列。

用法: python tools/qa/mg-scan.py <dir> [文件名前缀]
- 在 <dir>/<prefix>*.png 中挑「提示字母最多」的一帧（游戏可能逐字母显示）
- 图标判据：高饱和像素（|max-min| >= 50），红/绿都算，避免只认绿色漏读
输出 <dir>/prompt.json: press 帧号 / band 行列范围 / step 间距 / 每个模板的位图签名 / 序列
"""
import sys, json, os, glob, re
from PIL import Image

BAND = (132, 148)
XWIN = (54, 186)   # 提示框内部，排除右下 ▼ 光标

def sat(p):
    mx, mn = max(p), min(p)
    return mx - mn >= 50 and mx >= 90

def col_runs(px, y0, y1):
    cols = [any(sat(px[x, y]) for y in range(y0, y1 + 1)) for x in range(XWIN[0], XWIN[1])]
    runs, start = [], None
    for i, on in enumerate(cols):
        if on and start is None: start = i
        if not on and start is not None:
            runs.append((start + XWIN[0], i + XWIN[0])); start = None
    if start is not None: runs.append((start + XWIN[0], XWIN[1]))
    return [r for r in runs if 8 <= r[1] - r[0] <= 16]

def analyse(path):
    im = Image.open(path).convert("RGB"); px = im.load()
    ys = [y for y in range(*BAND) if sum(1 for x in range(*XWIN) if sat(px[x, y])) >= 8]
    if not ys: return None
    y0, y1 = ys[0], ys[-1]
    runs = col_runs(px, y0, y1)
    if len(runs) < 5: return None
    return dict(png=os.path.basename(path), px=px, y0=y0, y1=y1, runs=runs)

def main(d, prefix="p"):
    best = None
    for p in sorted(glob.glob(os.path.join(d, prefix + "*.png"))):
        a = analyse(p)
        if a and (best is None or len(a["runs"]) > len(best["runs"])):
            a["path"] = p; best = a
    if not best:
        print("NO_PROMPT"); return 1
    px, y0, y1, runs = best["px"], best["y0"], best["y1"], best["runs"]
    w = max(b - a for a, b in runs)
    step = runs[1][0] - runs[0][0] if len(runs) > 1 else 0
    sigs, order = {}, []
    for (a, b) in runs:
        bits = "".join("1" if (x < 240 and sat(px[x, y])) else "0"
                       for y in range(y0, y1 + 1) for x in range(a, a + w))
        sigs.setdefault(bits, len(sigs) + 1)
        order.append(sigs[bits])
    res = dict(press=int(re.sub(r"\D", "", os.path.basename(best["path"]))[:2] or 0),
               png=best["png"], band=[y0, y1], x=runs[0][0], step=step, width=w,
               templates={str(k): v for k, v in sigs.items()}, seq=order)
    json.dump(res, open(os.path.join(d, "prompt.json"), "w"), indent=1)
    print(f"prompt in {res['png']} (press={res['press']}) band y{y0}-{y1} "
          f"x{runs[0][0]} step={step} w={w} glyphs={len(order)} seq={order}")
    return 0

prefix = sys.argv[2] if len(sys.argv) > 2 else "p"
sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else "local/full-qa/mg", prefix))
