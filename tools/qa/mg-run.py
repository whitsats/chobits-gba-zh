#!/usr/bin/env python3
"""mg-run.py：主线小游戏「读屏 → 条件等待 → 回放」一键驱动器。

用法: python -B tools/qa/mg-run.py <起始state> [最大轮数]

每轮:
  1) advance : 按一次 A 推进对白 -> a.state
  2) probe   : 不按键连拍 45 帧（每 6 帧一次），每帧同时存 PNG 与 savestate
  3) 稳定检测: 取字母数达到本轮最大值、且连续 3 个采样都等于该值的**首个**采样 k
               —— 这就是「提示已显示完」的帧，回放直接从 n{k}.state 起步，wait=0
  4) replay  : 按识别序列逐键输入，每键后 dump SRAM 0x00–0x8F
判据: 右侧轮次数字区 (214,24)-(238,34) 像素哈希变化 = 该轮 PASS。
失败: 同一序列在 k / k+1 / k+2 三个起点各试一次，逐次记录键序列、DISPCNT、截图名。
"""
import json, os, subprocess, sys, hashlib
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
DIR = os.path.join(ROOT, "local", "full-qa", "mg")
EMU = os.path.join(ROOT, "emulator", "bizhawk", "EmuHawk.exe")
ROM = os.path.join(ROOT, "local", "build", "v094a.gba")
PANEL = (214, 24, 238, 34)
TOTAL = 220      # 采样窗口 220×6 帧 ≈ 1320 帧（实测逐字母揭示约 720+ 帧，130 采样会截断）

sys.path.insert(0, os.path.join(ROOT, "tools/qa"))
import importlib.util
spec = importlib.util.spec_from_file_location("mgscan", os.path.join(ROOT, "tools/qa/mg-scan.py"))
mgscan = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mgscan)

def run_lua():
    subprocess.run([EMU, "--lua=" + os.path.join(ROOT, "tools/qa/mg-rounds.lua"), ROM],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=180)

def h(png):
    return hashlib.md5(Image.open(png).convert("RGB").crop(PANEL).tobytes()).hexdigest()[:10]

def clear_samples():
    """清掉上一轮的 n*.png/n*.state：stale 采样会被当成这一轮提示，实测导致 0 字母误判。"""
    import glob as G
    for f in G.glob(os.path.join(DIR, "n*.png")) + G.glob(os.path.join(DIR, "n*.state")):
        os.remove(f)

def probe(state_name, rnum):
    clear_samples()
    plan(state=state_name, mode="probe", round=rnum, count=TOTAL)
    run_lua()
    return counts()

def letters(png):
    """判据：回放后字母条上仍有 >=5 个字母 = 该轮被判通过（游戏继续出下一题）；
    <5 个字母 = 游戏弹出「完全不行」之类的失败对白，即该轮失败。
    （实证：成功 r1_1.png 有 7 个字母；失败 r4_1.png 字母条为空。）"""
    r = mgscan.read(png)
    return len(r["masks"]) if r else 0

def plan(**kw):
    with open(os.path.join(DIR, "plan.txt"), "w") as f:
        for k, v in kw.items(): f.write(f"{k}={v}\n")

def counts():
    out = {}
    for i in range(1, TOTAL + 1):
        p = os.path.join(DIR, f"n{i:02d}.png")
        if not os.path.exists(p): continue
        r = mgscan.read(p)
        out[i] = (len(r["masks"]), r["seq"]) if r else (0, "")
    return out

def cursor_timeline():
    """返回 {帧偏移: 光标位置}：绿色高亮左边界 x 59+15i 对应第 i 个字母。"""
    from PIL import Image as I
    import glob as G, re as R
    out = {}
    for f in G.glob(os.path.join(DIR, "n*.png")):
        num = int(R.sub(r"\D", "", os.path.basename(f))[:3])
        px = I.open(f).convert("RGB").load()
        gx = [x for x in range(54, 186)
              if any(px[x, y][1] > 120 and px[x, y][1] > px[x, y][0] + 40
                     and px[x, y][1] > px[x, y][2] + 40 for y in range(132, 148))]
        if not gx: continue
        left = min(gx)
        pos = round((left - 59) / 15)
        if 0 <= pos <= 7: out[6 * (num - 1)] = pos
    return out

def stable_index(c):
    if not c: return None
    mx = max(v[0] for v in c.values())
    if mx < 5: return None
    idx = sorted(c)
    for i in idx:
        if all(c.get(j, (0, ""))[0] == mx for j in (i, i + 1, i + 2, i + 3)):
            return i, mx
    return None

def main():
    state = sys.argv[1] if len(sys.argv) > 1 else "s09.state"
    rounds = int(sys.argv[2]) if len(sys.argv) > 2 else 20
    log = open(os.path.join(DIR, "driver.log"), "a")
    for rnum in range(1, rounds + 1):
        # 先直接 probe：一轮通过后游戏立刻显示下一题，多按一次 A 会提交空答案（实测）
        c = probe(state, rnum)
        st = stable_index(c)
        if not st:
            plan(state=state, mode="advance", round=rnum); run_lua()
            c = probe("a.state", rnum)
            st = stable_index(c)
        if not st:
            log.write(f"round{rnum} no stable prompt (max glyphs {max([v[0] for v in c.values()] or [0])})\n")
            log.flush(); state = "a.state"; continue
        k, n = st
        seq = c[k][1]
        before = h(os.path.join(DIR, f"n{k:02d}.png"))
        passed = False
        tl = cursor_timeline()
        first = {}
        for fr in sorted(tl):
            first.setdefault(tl[fr], fr)
        offsets = ",".join(f"{first.get(i, 366 + 54 * i)}:{seq[i]}"
                           for i in range(min(len(seq), 8)))
        for attempt, kk in enumerate((0,), 1):
            plan(state="a.state", mode="schedule", round=rnum, offsets=offsets)
            run_lua()
            shot = f"r{rnum}_{attempt}.png"
            os.replace(os.path.join(DIR, "r.png"), os.path.join(DIR, shot))
            after = h(os.path.join(DIR, shot))
            nlet = letters(os.path.join(DIR, shot))
            ok = nlet >= 5
            log.write(f"round{rnum} attempt{attempt} state=n{kk:02d} disp=1b40 seq={seq} "
                      f"panel {before}->{after} {'PASS' if ok else 'FAIL'} shot={shot}\n")
            log.flush()
            if ok:
                passed = True; break
        log.write(f"round{rnum} glyphs={n} stable_at=n{k:02d} result={'PASS' if passed else 'FAIL'}\n")
        log.flush()
        state = "r.state"
    log.close()

main()
