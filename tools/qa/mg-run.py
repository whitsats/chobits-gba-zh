#!/usr/bin/env python3
"""mg-run.py：主线小游戏「读屏 → 回放」一键驱动器。

用法: python tools/qa/mg-run.py <起始state> [最大轮数] [map]
流程: advance(按一次 A) -> probe(50 帧连拍) -> mg-scan.py 识别提示 -> replay(等待+回放)
判据: Lv 数字区哈希变化 = 升级；每轮结束截图与 SRAM 0x00–0x8F dump 写入 run.log。
"""
import json, os, subprocess, sys, hashlib
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
DIR = os.path.join(ROOT, "local", "full-qa", "mg")
EMU = os.path.join(ROOT, "emulator", "bizhawk", "EmuHawk.exe")
ROM = os.path.join(ROOT, "local", "build", "v094a.gba")
LV = (226, 11, 234, 21)          # "Lv N" 的数字位

def run_lua():
    subprocess.run([EMU, "--lua=" + os.path.join(ROOT, "tools/qa/mg-rounds.lua"), ROM],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=180)

def lvhash(png):
    return hashlib.md5(Image.open(png).convert("RGB").crop(LV).tobytes()).hexdigest()[:10]

def plan(**kw):
    with open(os.path.join(DIR, "plan.txt"), "w") as f:
        for k, v in kw.items(): f.write(f"{k}={v}\n")

def main():
    state = sys.argv[1] if len(sys.argv) > 1 else "s09.state"
    rounds = int(sys.argv[2]) if len(sys.argv) > 2 else 20
    mapping = sys.argv[3] if len(sys.argv) > 3 else "1B,2A"
    base = lvhash(os.path.join(DIR, "p09.png"))
    log = open(os.path.join(DIR, "driver.log"), "a")
    for i in range(1, rounds + 1):
        plan(state=state, mode="advance", round=i); run_lua()
        plan(state="a.state", mode="probe", round=i); run_lua()
        sc = subprocess.run([sys.executable, os.path.join(ROOT, "tools/qa/mg-scan.py"), DIR, "n"],
                            capture_output=True, text=True).stdout.strip()
        log.write(f"round{i} probe: {sc}\n"); log.flush()
        if not sc.startswith("prompt in"):
            log.write(f"round{i} no prompt, keep advancing\n"); log.flush()
            state = "a.state"
            continue
        pj = json.load(open(os.path.join(DIR, "prompt.json")))
        seq = ",".join(map(str, pj["seq"]))
        wait = int(pj["press"]) * 5      # 每帧间隔 5 帧
        plan(state="a.state", mode="replay", round=i, seq=seq,
             map=mapping, wait=wait); run_lua()
        lv = lvhash(os.path.join(DIR, "r.png"))
        tag = "LEVEL_CHANGED" if lv != base else ""
        log.write(f"round{i} seq={seq} wait={wait} lv={lv} base={base} {tag}\n"); log.flush()
        if lv != base:
            os.replace(os.path.join(DIR, "r.png"), os.path.join(DIR, f"level{i}.png"))
            log.write(f"round{i} LEVEL up screenshot level{i}.png\n"); log.flush(); break
        state = "r.state"
    log.close()

main()
