"""人形电脑天使心（GBA）汉化补丁 —— 一键打补丁工具。

把干净日版 ROM 拖到本程序上（或在命令行给出路径），程序会：
  1. 校验原盘 SHA-256 是否为指定的日版转储；
  2. 应用同目录下的 IPS 补丁；
  3. 校验成品 SHA-256，并在原盘旁写出 `<原名>-汉化版-v0.9.5.gba`。

命令行：
  chobits-patcher.exe <干净日版.gba>
  python patcher.py <干净日版.gba> [--ips <补丁.ips>] [--out <输出.gba>]

不带参数运行时打开选择文件的窗口。只用标准库。
"""
from __future__ import annotations

import hashlib
import sys
from pathlib import Path

VERSION = "v0.9.5"
SOURCE_SHA256 = "443cd8ece2124a9997283d8afb63cbdd95d17914424af65319f4b86e6914591f"
PATCHED_SHA256 = "97b80e8f86b702857e970c18cdb862dbfdfdc274b0818cf151d30e53c5343da9"
ROM_SIZE = 8_388_608
PATCH_NAME = "chobits-gba-zh-hans-v0.9.5.ips"
SUFFIX = f"-汉化版-{VERSION}"


class PatchError(Exception):
    """可直接展示给用户的失败原因。"""


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def apply_ips(original: bytes, patch: bytes) -> bytes:
    if patch[:5] != b"PATCH":
        raise PatchError("补丁文件不是有效的 IPS（缺少 PATCH 头）。")
    out = bytearray(original)
    i = 5
    while True:
        if i + 3 > len(patch):
            raise PatchError("补丁文件被截断（缺少 EOF）。")
        if patch[i:i + 3] == b"EOF":
            break
        if i + 5 > len(patch):
            raise PatchError("补丁文件被截断（记录头不完整）。")
        off = int.from_bytes(patch[i:i + 3], "big")
        size = int.from_bytes(patch[i + 3:i + 5], "big")
        data = patch[i + 5:i + 5 + size]
        i += 5 + size
        if size == 0:                       # RLE 记录
            if i + 3 > len(patch):
                raise PatchError("补丁文件被截断（RLE 记录不完整）。")
            count = int.from_bytes(patch[i:i + 2], "big")
            value = patch[i + 2]
            i += 3
            if off + count > len(out):
                raise PatchError("补丁写入越界：原盘大小与补丁不匹配。")
            out[off:off + count] = bytes([value]) * count
            continue
        if len(data) != size or off + size > len(out):
            raise PatchError("补丁写入越界：原盘大小与补丁不匹配。")
        out[off:off + size] = data
    return bytes(out)


def find_patch(explicit: str | None) -> Path:
    if explicit:
        path = Path(explicit)
        if not path.is_file():
            raise PatchError(f"找不到补丁文件：{path}")
        return path
    roots = [Path(sys.executable).resolve().parent, Path(__file__).resolve().parent, Path.cwd()]
    names = [PATCH_NAME, "chobits-gba-zh-hans.ips"]
    for root in roots:
        for name in names:
            candidate = root / name
            if candidate.is_file():
                return candidate
        ips = sorted(root.glob("*.ips"))
        if len(ips) == 1:
            return ips[0]
    raise PatchError(
        f"找不到补丁文件 {PATCH_NAME}。\n"
        "请把补丁 .ips 与本程序放在同一个文件夹里，或用 --ips 指定。"
    )


def output_path(rom: Path, explicit: str | None) -> Path:
    if explicit:
        return Path(explicit)
    target = rom.with_name(rom.stem + SUFFIX + ".gba")
    n = 2
    while target.exists():
        target = rom.with_name(f"{rom.stem}{SUFFIX}-{n}.gba")
        n += 1
    return target


def patch_rom(rom_arg: str, ips_arg: str | None = None, out_arg: str | None = None) -> Path:
    rom = Path(rom_arg)
    if not rom.is_file():
        raise PatchError(f"找不到 ROM：{rom}")
    data = rom.read_bytes()
    if len(data) != ROM_SIZE:
        raise PatchError(
            f"文件大小是 {len(data):,} 字节，不是 GBA 的 8,388,608 字节。\n"
            "请确认选中的是 .gba 原盘，而不是存档或压缩包。"
        )
    digest = sha256(data)
    if digest != SOURCE_SHA256:
        raise PatchError(
            "这不是本补丁对应的日版原盘。\n"
            f"你的文件 SHA-256：{digest}\n"
            f"需要的 SHA-256：{SOURCE_SHA256}\n\n"
            "本补丁只支持《ちょびっツ ～アタシだけのヒト～》日版（AOCJ / CHOBITS-MMV1）。"
        )
    patch = find_patch(ips_arg)
    result = apply_ips(data, patch.read_bytes())
    got = sha256(result)
    if got != PATCHED_SHA256:
        raise PatchError(
            "打完补丁的校验值不符，输出已放弃写入。\n"
            f"得到：{got}\n应为：{PATCHED_SHA256}\n"
            f"使用的补丁：{patch}"
        )
    out = output_path(rom, out_arg)
    out.write_bytes(result)
    return out


def message(text: str, title: str = f"人形电脑天使心 汉化补丁 {VERSION}", error: bool = False) -> None:
    try:
        import tkinter as tk
        from tkinter import messagebox
    except Exception:
        print(text, file=sys.stderr if error else sys.stdout)
        return
    root = tk.Tk()
    root.withdraw()
    (messagebox.showerror if error else messagebox.showinfo)(title, text, parent=root)
    root.destroy()


def choose_rom() -> str | None:
    try:
        import tkinter as tk
        from tkinter import filedialog
    except Exception:
        return None
    root = tk.Tk()
    root.withdraw()
    path = filedialog.askopenfilename(
        title="选择干净日版 ROM",
        filetypes=[("GBA ROM", "*.gba"), ("所有文件", "*.*")],
    )
    root.destroy()
    return path or None


def report(text: str, error: bool = False) -> None:
    if sys.stdout is None or sys.stderr is None:      # 无控制台的窗口版 EXE
        message(text, error=error)
        return
    print(text, file=sys.stderr if error else sys.stdout)


def main(argv: list[str]) -> int:
    args = argv[1:]
    rom: str | None = None
    ips: str | None = None
    out: str | None = None
    i = 0
    while i < len(args):
        arg = args[i]
        if arg == "--ips" and i + 1 < len(args):
            ips = args[i + 1]
            i += 2
            continue
        if arg == "--out" and i + 1 < len(args):
            out = args[i + 1]
            i += 2
            continue
        if arg in ("-h", "--help"):
            report(__doc__ or "")
            return 0
        if rom is None:
            rom = arg
        i += 1

    interactive = not rom
    if interactive:
        rom = choose_rom()
        if not rom:
            return 2

    try:
        result = patch_rom(rom, ips, out)
    except PatchError as exc:
        if interactive or sys.stderr is None:
            message(str(exc), error=True)
        else:
            print(f"失败：{exc}", file=sys.stderr)
        return 1
    except OSError as exc:
        if interactive or sys.stderr is None:
            message(f"读写文件失败：{exc}", error=True)
        else:
            print(f"失败：{exc}", file=sys.stderr)
        return 1

    text = (
        "汉化完成。\n\n"
        f"输出：{result}\n"
        f"SHA-256：{PATCHED_SHA256}\n\n"
        "用模拟器或烧录卡直接加载这个文件即可；原盘没有被修改。"
    )
    if interactive or sys.stdout is None:
        message(text)
    else:
        print(text)
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
