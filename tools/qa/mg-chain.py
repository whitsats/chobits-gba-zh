#!/usr/bin/env python3
"""mg-chain.py：无人工干预的连续小游戏驱动（wait → OCR → burst → wait → 比对）。

与 mg-run.py 的区别（都是上一轮实跑暴露的缺陷）:
  1. 「揭示完成」不用固定帧数，交给 mg-wait.lua 用 BG3 字母条 tilemap 校验值的稳定采样判定；
  2. 每次只截 1 张图 + 存 1 个状态（旧版 220 采样 × PNG+state 太重，且会读到 stale 采样）；
  3. PASS 判据收紧为「回放后出现了**不同的**满 8 字母提示」——旧判据只看"字母≥5"，
     会把"游戏没接受、提示还停在原地"误判成通过（2026-11-28 实测：回放后读到的序列与回放前完全相同）。

用法:
    python -B tools/qa/mg-chain.py <起始state> [轮数]
"""
import importlib.util
import os
import subprocess
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
DIR = os.path.join(ROOT, "local", "full-qa", "mg")
EMU = os.path.join(ROOT, "emulator", "bizhawk", "EmuHawk.exe")
ROM = os.path.join(ROOT, "local", "build", "v094a.gba")

spec = importlib.util.spec_from_file_location("mgscan", os.path.join(ROOT, "tools/qa/mg-scan.py"))
mgscan = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mgscan)


def plan(**kw):
    with open(os.path.join(DIR, "plan.txt"), "w") as f:
        for k, v in kw.items():
            f.write(f"{k}={v}\n")


def run_lua():
    subprocess.run([EMU, "--lua=" + os.path.join(ROOT, "tools/qa/mg-wait.lua"), ROM],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=180)


def ocr(tag):
    p = os.path.join(DIR, tag + ".png")
    r = mgscan.read(p)
    return (len(r["masks"]), r["seq"]) if r else (0, "")


def main():
    state = sys.argv[1] if len(sys.argv) > 1 else "r.state"
    rounds = int(sys.argv[2]) if len(sys.argv) > 2 else 6
    log = open(os.path.join(DIR, "chain.log"), "a")
    passed = 0
    for r in range(1, rounds + 1):
        # 先快速抓（提示可能已经揭完，慢抓会等过输入窗口把字母条等空）
        plan(state=state, mode="wait", tag=f"w{r}", maxframes=300, minframes=10, stable=6, dump=f"iw{r}.bin")
        run_lua()
        n1, seq1 = ocr(f"w{r}")
        if n1 < 8:
            # 还没揭完：等 780 帧后再抓
            plan(state=state, mode="wait", tag=f"w{r}", maxframes=1200, minframes=760, stable=10, dump=f"iw{r}.bin")
            run_lua()
            n1, seq1 = ocr(f"w{r}")
        log.write(f"round{r} prompt state={state} glyphs={n1} seq={seq1}\n")
        log.flush()
        if n1 < 8:
            log.write(f"round{r} STOP: 揭示未完成或非提示画面（glyphs={n1}）\n")
            log.flush()
            break
        plan(state=f"w{r}.state", mode="burst", tag=f"b{r}", seq=seq1, gap=8, prewait=0, tailwait=200)
        run_lua()
        plan(state=f"b{r}.state", mode="wait", tag=f"w{r}n", maxframes=1100, minframes=760, stable=10, dump=f"iw{r}n.bin")
        run_lua()
        n2, seq2 = ocr(f"w{r}n")
        ok = n2 == 8 and seq2 != seq1
        log.write(f"round{r} replay seq={seq1} -> next glyphs={n2} seq={seq2} "
                  f"{'PASS' if ok else 'FAIL'} shots=w{r}.png,b{r}.png,w{r}n.png\n")
        log.flush()
        if not ok:
            break
        passed += 1
        state = f"w{r}n.state"
    log.write(f"summary rounds_passed={passed}/{rounds} final_state={state}\n")
    log.flush()
    log.close()
    print(f"passed {passed}/{rounds}, final state {state}")


if __name__ == "__main__":
    main()
