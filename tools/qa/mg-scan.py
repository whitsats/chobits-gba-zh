#!/usr/bin/env python3
"""mg-scan.py：读屏识别小游戏底部提示条 → 字母序列（A/B）。

用法: python tools/qa/mg-scan.py <dir> [前缀]
模板: tools/qa/mg-templates.json（由 mg/p09.png 的 A、B 两个图标位图生成，
      两模板 12×12 二值掩码像素级不同，见 README）。判据：高饱和像素，
      不依赖颜色（提示字母有红/绿两种绘制状态）。
输出: <dir>/prompt.json {press,png,band,glyphs,seq,conf}
"""
import sys, json, os, glob, re
from PIL import Image

BAND = (132, 148)
XWIN = (54, 186)
TPL = json.load(open(os.path.join(os.path.dirname(__file__), "mg-templates.json")))
W = TPL["width"]

def sat(p):
    mx, mn = max(p), min(p)
    return mx - mn >= 50 and mx >= 90

def glyphs(px):
    ys = [y for y in range(*BAND) if sum(1 for x in range(*XWIN) if sat(px[x, y])) >= 8]
    if not ys: return None
    y0, y1 = ys[0], ys[-1]
    cols = [any(sat(px[x, y]) for y in range(y0, y1 + 1)) for x in range(*XWIN)]
    runs, st = [], None
    for i, on in enumerate(cols):
        if on and st is None: st = i
        if not on and st is not None:
            runs.append((st + XWIN[0], i + XWIN[0])); st = None
    if st is not None: runs.append((st + XWIN[0], XWIN[1]))
    runs = [r for r in runs if 8 <= r[1] - r[0] <= 16]
    out = []
    for a, b in runs:
        m = "".join("1" if sat(px[x, y]) else "0"
                    for y in range(y0, y1 + 1) for x in range(a, a + W))
        out.append(m)
    return y0, y1, out

def ham(x, y): return sum(1 for a, b in zip(x, y) if a != b)

def read(path):
    px = Image.open(path).convert("RGB").load()
    g = glyphs(px)
    if not g: return None
    y0, y1, masks = g
    if len(masks) < 5: return None
    seq, conf = [], []
    for m in masks:
        da, db = ham(m, TPL["A"]["mask"]), ham(m, TPL["B"]["mask"])
        seq.append("A" if da < db else "B")
        conf.append(abs(da - db))
    return dict(band=[y0, y1], masks=masks, seq="".join(seq), conf=min(conf))

def main(d, prefix="p"):
    best = None
    for p in sorted(glob.glob(os.path.join(d, prefix + "*.png"))):
        r = read(p)
        if r and (best is None or len(r["masks"]) > len(best["masks"])):
            r["path"] = p; best = r
    if not best:
        print("NO_PROMPT"); return 1
    res = dict(press=int(re.sub(r"\D", "", os.path.basename(best["path"]))[:3] or 0),
               png=os.path.basename(best["path"]), band=best["band"],
               glyphs=len(best["masks"]), seq=best["seq"], conf=best["conf"],
               templates={"A": TPL["A"]["mask"], "B": TPL["B"]["mask"],
                          "source": TPL["source"]})
    json.dump(res, open(os.path.join(d, "prompt.json"), "w"), indent=1)
    print(f"prompt in {res['png']} press={res['press']} band y{res['band'][0]}-{res['band'][1]} "
          f"glyphs={res['glyphs']} seq={res['seq']} conf={res['conf']}")
    return 0

if __name__ == "__main__":
    prefix = sys.argv[2] if len(sys.argv) > 2 else "p"
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else "local/full-qa/mg", prefix))
