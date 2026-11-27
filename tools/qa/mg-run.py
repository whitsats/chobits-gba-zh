#!/usr/bin/env python3
"""mg-run.py：主线小游戏「读屏 → 回放」一键驱动器。

用法: python -B tools/qa/mg-run.py <起始state> [最大轮数]
每轮: advance(按 A) -> probe(60 帧 @4) -> mg-scan 识别序列 -> replay(条件等待后回放)
判定: 右上面板(196,4)-(240,32) 的像素哈希变化 = 本轮通过（轮次数字/Lv 变），
      否则同一提示重试，等待量依次 +30/+80 帧并逐次记录。
"""
import json, os, subprocess, sys, hashlib
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
DIR = os.path.join(ROOT, "local", "full-qa", "mg")
EMU = os.path.join(ROOT, "emulator", "bizhawk", "EmuHawk.exe")
ROM = os.path.join(ROOT, "local", "build", "v094a.gba")
PANEL = (214, 24, 238, 34)   # 右侧轮次数字

def run_lua():
    subprocess.run([EMU, "--lua=" + os.path.join(ROOT, "tools/qa/mg-rounds.lua"), ROM],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=180)

def h(png, box=PANEL):
    return hashlib.md5(Image.open(png).convert("RGB").crop(box).tobytes()).hexdigest()[:10]

def plan(**kw):
    with open(os.path.join(DIR, "plan.txt"), "w") as f:
        for k, v in kw.items(): f.write(f"{k}={v}\n")

def main():
    state = sys.argv[1] if len(sys.argv) > 1 else "s09.state"
    rounds = int(sys.argv[2]) if len(sys.argv) > 2 else 20
    log = open(os.path.join(DIR, "driver.log"), "a")
    for i in range(1, rounds + 1):
        plan(state=state, mode="advance", round=i); run_lua()
        plan(state="a.state", mode="probe", round=i); run_lua()
        sc = subprocess.run([sys.executable, os.path.join(ROOT, "tools/qa/mg-scan.py"), DIR, "n"],
                            capture_output=True, text=True).stdout.strip()
        log.write(f"round{i} probe: {sc}\n"); log.flush()
        if not sc.startswith("prompt in"):
            log.write(f"round{i} no prompt -> advance again\n"); log.flush()
            state = "a.state"; continue
        pj = json.load(open(os.path.join(DIR, "prompt.json")))
        seq, wait0 = pj["seq"], 4 * (int(pj["press"]) - 1) + 10
        before = h(os.path.join(DIR, pj["png"]))
        ok = False
        for attempt, extra in enumerate((0, 30, 80), 1):
            wait = wait0 + extra
            plan(state="a.state", mode="replay", round=i, seq=seq, wait=wait); run_lua()
            after = h(os.path.join(DIR, "r.png"))
            ok = after != before
            os.replace(os.path.join(DIR, "r.png"),
                       os.path.join(DIR, f"r{i}_{attempt}.png"))
            log.write(f"round{i} attempt{attempt} seq={seq} wait={wait} panel {before}->{after} "
                      f"{'PASS' if ok else 'FAIL'}\n"); log.flush()
            if ok: break
        if ok:
            state = "r.state"
        else:
            log.write(f"round{i} retries exhausted, keep state\n"); log.flush()
            state = "r.state"
    log.close()

main()
