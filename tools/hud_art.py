"""Redraw the day / time-of-day HUD plates as Chinese.

The top-right HUD shows "N 日目" next to one of 朝 / 昼 / 夜.  Those marks are
pre-rendered OBJ art -- four 4bpp tiles forming one 16x16 sprite -- not text:
the strings never occur in the ROM and the 12x12 font table is never consulted
for them (a solid-block test on the 日 / 目 glyphs left the HUD unchanged).

The master copies sit uncompressed in the graphic atlas:
    0x42BF78   the 日目 plate (red field, white border, light counters)
    0x42C3B8  朝      0x42C438  昼      0x42C4B8  夜
Each plate is redrawn with the game's own 12x12 font, reusing only the palette
indices the plate already contains, so the "current" and "other" tints that the
engine selects through the OBJ palette banks keep working.
"""

from __future__ import annotations

from tools.font import glyph_to_rows, render_char

DAY_PLATE = 0x42BF78
TIME_PLATES = [(0x42C3B8, "早"), (0x42C438, "午"), (0x42C4B8, "晚")]
DAY_TEXT = "天"

W = H = 16
GLYPH_OFFSET = 2          # 12x12 glyph centred in the 16x16 plate

# 日目 plate: index 12 fills the box, 15 is the 1px white border,
# 14 the light counters, 0 the transparent corners.
DAY_FILL = 12
DAY_INK = 15
DAY_EDGE = 14

# 朝 / 昼 / 夜 plates: white core, bright / mid / light cyan shades.
TIME_LEVELS = {3: 15, 2: 15, 1: 10}


def _read(rom: bytes, off: int) -> list[list[int]]:
    grid = [[0] * W for _ in range(H)]
    for t in range(4):
        tx, ty = (t % 2) * 8, (t // 2) * 8
        base = off + t * 32
        for y in range(8):
            for x in range(8):
                byte = rom[base + y * 4 + (x >> 1)]
                grid[ty + y][tx + x] = (byte >> (4 * (x & 1))) & 0xF
    return grid


def _bytes(grid: list[list[int]]) -> bytes:
    out = bytearray()
    for t in range(4):
        tx, ty = (t % 2) * 8, (t // 2) * 8
        for y in range(8):
            for x in range(0, 8, 2):
                lo = grid[ty + y][tx + x] & 0xF
                hi = grid[ty + y][tx + x + 1] & 0xF
                out.append(lo | (hi << 4))
    return bytes(out)


def _levels(ch: str, font_path: str) -> list[list[int]]:
    return glyph_to_rows(render_char(ch, font_path, 12))


def _draw_day(grid: list[list[int]], ch: str, font_path: str) -> None:
    mask = [[grid[y][x] != 0 for x in range(W)] for y in range(H)]
    for y in range(H):
        for x in range(W):
            if mask[y][x]:
                grid[y][x] = DAY_FILL
    for gy, row in enumerate(_levels(ch, font_path)):
        for gx, lvl in enumerate(row):
            if not lvl:
                continue
            y, x = gy + GLYPH_OFFSET, gx + GLYPH_OFFSET
            if 0 <= y < H and 0 <= x < W and mask[y][x]:
                grid[y][x] = DAY_INK if lvl >= 2 else DAY_EDGE


def _draw_time(grid: list[list[int]], ch: str, font_path: str) -> None:
    for y in range(H):
        for x in range(W):
            grid[y][x] = 0
    for gy, row in enumerate(_levels(ch, font_path)):
        for gx, lvl in enumerate(row):
            if not lvl:
                continue
            y, x = gy + GLYPH_OFFSET, gx + GLYPH_OFFSET
            if 0 <= y < H and 0 <= x < W:
                grid[y][x] = TIME_LEVELS.get(lvl, 11)


def _broadcast(rom: bytearray, old: bytes, new: bytes) -> int:
    """Replace every copy of a 128-byte plate (some screens load duplicates)."""
    if old == new:
        return 0
    hits, i = 0, 0
    while True:
        j = rom.find(old, i)
        if j < 0:
            return hits
        rom[j:j + len(old)] = new
        hits += 1
        i = j + len(new)


def apply(rom: bytearray, font_path: str) -> dict:
    stats = {"hud_day_plates": 0, "hud_time_plates": 0}

    old = bytes(rom[DAY_PLATE:DAY_PLATE + 128])
    grid = _read(rom, DAY_PLATE)
    _draw_day(grid, DAY_TEXT, font_path)
    stats["hud_day_plates"] += _broadcast(rom, old, _bytes(grid))

    for off, ch in TIME_PLATES:
        old = bytes(rom[off:off + 128])
        grid = _read(rom, off)
        _draw_time(grid, ch, font_path)
        stats["hud_time_plates"] += _broadcast(rom, old, _bytes(grid))

    return stats
