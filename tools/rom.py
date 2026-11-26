"""校验 GBA 原版 ROM 基线与卡带头。

用法：
    python -B -m tools.rom [--rom 路径]

基线值来自 2026-11-26 对本地日版 ROM 的实测；任何一项不符即以非零码退出，
避免后续抽取、翻译和构建跑在错误的基盘上。
"""

from __future__ import annotations

import argparse
import hashlib
import struct
from pathlib import Path

ROM_PATH = Path("0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba")

BASELINE = {
    "size": 8_388_608,
    "sha256": "443cd8ece2124a9997283d8afb63cbdd95d17914424af65319f4b86e6914591f",
    "title": "CHOBITS-MMV1",
    "game_code": "AOCJ",
    "maker_code": "9N",
    "main_version": 0,
    "header_checksum": 0x53,
}

HEADER_TITLE = slice(0xA0, 0xAC)
HEADER_GAME_CODE = slice(0xAC, 0xB0)
HEADER_MAKER_CODE = slice(0xB0, 0xB2)
HEADER_FIXED = 0xB2
HEADER_MAIN_VERSION = 0xB3
HEADER_CHECKSUM = slice(0xBD, 0xBF)


def read_rom(path: Path = ROM_PATH) -> bytes:
    if not path.is_file():
        raise SystemExit(f"找不到 ROM：{path}")
    return path.read_bytes()


def header_checksum(rom: bytes) -> int:
    """卡带头校验：0xA0..0xBC 逐字节相减，再减 0x19。"""
    checksum = 0
    for byte in rom[HEADER_TITLE.start : HEADER_CHECKSUM.start]:
        checksum = (checksum - byte) & 0xFF
    return (checksum - 0x19) & 0xFF


def read_header(rom: bytes) -> dict[str, object]:
    return {
        "title": rom[HEADER_TITLE].decode("ascii", "replace").rstrip("\x00 "),
        "game_code": rom[HEADER_GAME_CODE].decode("ascii", "replace"),
        "maker_code": rom[HEADER_MAKER_CODE].decode("ascii", "replace"),
        "fixed": rom[HEADER_FIXED],
        "main_version": rom[HEADER_MAIN_VERSION],
        "header_checksum": struct.unpack("<H", rom[HEADER_CHECKSUM])[0] & 0xFF,
        "computed_checksum": header_checksum(rom),
    }


def verify(rom: bytes) -> list[str]:
    info = read_header(rom)
    problems: list[str] = []
    if len(rom) != BASELINE["size"]:
        problems.append(f"大小 {len(rom)} ≠ 基线 {BASELINE['size']}")
    digest = hashlib.sha256(rom).hexdigest()
    if digest != BASELINE["sha256"]:
        problems.append(f"SHA-256 {digest} ≠ 基线 {BASELINE['sha256']}")
    for key in ("title", "game_code", "maker_code", "main_version", "header_checksum"):
        if info[key] != BASELINE[key]:
            problems.append(f"{key} {info[key]!r} ≠ 基线 {BASELINE[key]!r}")
    if info["header_checksum"] != info["computed_checksum"]:
        problems.append(
            f"卡带头校验 0x{info['header_checksum']:02X} ≠ 计算值 0x{info['computed_checksum']:02X}"
        )
    return problems


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rom", type=Path, default=ROM_PATH)
    args = parser.parse_args(argv)

    rom = read_rom(args.rom)
    info = read_header(rom)
    digest = hashlib.sha256(rom).hexdigest()

    print(f"文件      {args.rom}")
    print(f"大小      {len(rom):,} 字节")
    print(f"SHA-256   {digest}")
    print(f"标题      {info['title']}")
    print(f"游戏代码  {info['game_code']}")
    print(f"厂商代码  {info['maker_code']}")
    print(f"版本      {info['main_version']}")
    print(
        "头校验    0x%02X（计算值 0x%02X）"
        % (info["header_checksum"], info["computed_checksum"])
    )

    problems = verify(rom)
    if problems:
        print("\n基线校验失败：")
        for problem in problems:
            print(f"  - {problem}")
        return 1
    print("\n基线校验通过")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
