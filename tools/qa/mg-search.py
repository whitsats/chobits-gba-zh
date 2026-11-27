#!/usr/bin/env python3
"""从一个提示存档出发，验证 OCR 读到的序列：试原序列与每个位的翻转，看哪一个被接受。

验收判据（不放宽）: 回放后出现"满 8 字母且序列不同"的新提示 = 该序列被接受。
用法: python -B tools/qa/mg-search.py <state> <seq> [--max-flips 1]
"""
import importlib.util, itertools, os, subprocess, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
DIR = os.path.join(ROOT, "local", "full-qa", "mg")
EMU = os.path.join(ROOT, "emulator", "bizhawk", "EmuHawk.exe")
ROM = os.path.join(ROOT, "local", "build", "v094a.gba")
spec = importlib.util.spec_from_file_location("mgscan", os.path.join(ROOT, "tools/qa/mg-scan.py"))
mgscan = importlib.util.module_from_spec(spec); spec.loader.exec_module(mgscan)


def plan(**kw):
    with open(os.path.join(DIR, "plan.txt"), "w") as f:
        for k, v in kw.items():
            f.write(f"{k}={v}\n")


def run():
    subprocess.run([EMU, "--lua=" + os.path.join(ROOT, "tools/qa/mg-wait.lua"), ROM],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=180)


def ocr(tag):
    r = mgscan.read(os.path.join(DIR, tag + ".png"))
    return (len(r["masks"]), r["seq"]) if r else (0, "")


def main():
    state, seq = sys.argv[1], sys.argv[2]
    flips = int(sys.argv[3]) if len(sys.argv) > 3 else 1
    variants = [seq]
    for n in range(1, flips + 1):
        for pos in itertools.combinations(range(len(seq)), n):
            v = list(seq)
            for i in pos:
                v[i] = "B" if v[i] == "A" else "A"
            variants.append("".join(v))
    log = open(os.path.join(DIR, "search.log"), "a")
    for i, v in enumerate(variants):
        tag = f"s{i}"
        plan(state=state, mode="burstwait", tag=tag, seq=v, gap=8, prewait=0,
             maxframes=1100, minframes=760, stable=10)
        run()
        n, got = ocr(tag)
        ok = n == 8 and got != v
        log.write(f"try{i} state={state} seq={v} -> glyphs={n} next={got} {'ACCEPT' if ok else 'reject'}\n")
        log.flush()
        if ok:
            log.write(f"FOUND accepted={v} next={got}\n"); log.flush()
            print(f"accepted: {v} -> {got}")
            break
    else:
        print("no variant accepted")
    log.close()


if __name__ == "__main__":
    main()
