"""Redraw the baked katakana shop sign on the town map as Chinese.

The map screen's "エンジェル" sign is not text: it is four 8x8 8bpp background
tiles, one katakana per tile, sitting in the LZ77 graphic block at 0x4dc8b8
(0x3e48 bytes decompressed, 7,601 compressed, tiles at 8 + N*64).  Tile
indices 0x81..0x84 are the glyph row of the sign (0x85 starts the sign's right
frame, so it is left alone); the plate around them uses a
per-row shade ramp (0xa3 top, 0xa2, 0xa1, 0xa0, 0xa4 body, 0x9f bottom) with
0x17 as the ink, and 0x16 as the sign's left frame.

The replacement is drawn on the same 32x8 plate: each pixel keeps the plate
shade of its own row, so the sign's gradient survives, and the Chinese text is
centred in the 32px field and sliced back into the four tiles.  Any other LZ77
block that still holds the original sign tiles is patched the same way, so the
sign reads Chinese wherever the map graphics were duplicated.
"""

from __future__ import annotations

import struct

from tools.lz77c import compress
from tools.lzscan import lz77

BLOCK = 0x4DC8B8
TILE_BASE = 8              # block header
SIGN_TILES = [0x81, 0x82, 0x83, 0x84]
TEXT = "天使之店"

INK = 0x17
FRAME = 0x16
PLATE = {0x9F, 0xA0, 0xA1, 0xA2, 0xA3, 0xA4}

# 8x8 bitmaps cut from SimHei at 8px, threshold 110.
GLYPHS = {
    "天": ["........", "..####..", "........", ".######.",
           "...##...", "...#.#..", ".##..##.", "........"],
    "使": ["........", ".#.####.", ".#..##..", "##.##.#.",
           ".#.####.", ".#.##...", ".#..#...", ".#.#..#."],
    "之": ["........", "...#....", ".#####..", "....##..",
           "...#....", "..#.....", ".###....", ".....##."],
    "店": ["........", ".######.", ".#..#...", ".#..###.",
           ".#..#...", ".##...#.", ".##...#.", "......#."],
}

W = len(SIGN_TILES) * 8
H = 8


def _mask() -> list[list[bool]]:
    grid = [[False] * W for _ in range(H)]
    text_w = 8 * len(TEXT)
    x0 = (W - text_w) // 2
    for i, ch in enumerate(TEXT):
        rows = GLYPHS[ch]
        for y, row in enumerate(rows):
            for x, c in enumerate(row):
                if c == "#":
                    grid[y][x0 + i * 8 + x] = True
    return grid


def _tile(buf: bytes | bytearray, t: int) -> list[list[int]]:
    base = TILE_BASE + t * 64
    return [list(buf[base + y * 8: base + y * 8 + 8]) for y in range(8)]


def _row_bg(tile: list[list[int]], y: int, fallback: int) -> int:
    counts: dict[int, int] = {}
    for v in tile[y]:
        if v in PLATE:
            counts[v] = counts.get(v, 0) + 1
    if not counts:
        return fallback
    return max(counts, key=counts.get)


def redraw(buf: bytearray) -> int:
    """Replace the five katakana tiles inside buf; return the number changed."""
    mask = _mask()
    tiles = [_tile(buf, t) for t in SIGN_TILES]
    changed = 0
    for i, t in enumerate(SIGN_TILES):
        old = tiles[i]
        fallback = 0xA4
        new: list[list[int]] = []
        for y in range(H):
            bg = _row_bg(old, y, fallback)
            fallback = bg
            row = []
            for x in range(H):
                cur = old[y][x]
                if cur == FRAME:
                    row.append(cur)
                elif mask[y][i * 8 + x]:
                    row.append(INK)
                else:
                    row.append(bg)
            new.append(row)
        if new == old:
            continue
        base = TILE_BASE + t * 64
        for y in range(H):
            for x in range(H):
                buf[base + y * 8 + x] = new[y][x]
        changed += 1
    return changed


def _patch_in_place(rom: bytearray, start: int, buf: bytes, budget: int) -> int:
    packed = compress(bytes(buf))
    if len(packed) > budget:
        raise SystemExit(
            f"map art: {start:#x} needs {len(packed)} bytes, only {budget} available")
    rom[start:start + len(packed)] = packed
    for i in range(start + len(packed), start + budget):
        rom[i] = 0
    return len(packed)


def apply(rom: bytearray) -> dict:
    got = lz77(bytes(rom), BLOCK)
    if not got:
        raise SystemExit(f"map art: no LZ77 stream at {BLOCK:#x}")
    out, end = got
    budget = end - BLOCK
    old_tiles = [bytes(out[TILE_BASE + t * 64: TILE_BASE + t * 64 + 64]) for t in SIGN_TILES]

    buf = bytearray(out)
    changed = redraw(buf)
    used = _patch_in_place(rom, BLOCK, buf, budget)

    copies = 0
    for off in range(0, len(rom) - 4, 4):
        hdr = struct.unpack_from("<I", rom, off)[0]
        if off == BLOCK or hdr & 0xF0 != 0x10:
            continue
        size = hdr >> 8
        if not 0x1000 <= size <= 0x8000:
            continue
        got = lz77(bytes(rom), off)
        if not got:
            continue
        data, stop = got
        if not any(t in data for t in old_tiles):
            continue
        dup = bytearray(data)
        if not redraw(dup):
            continue
        _patch_in_place(rom, off, dup, stop - off)
        copies += 1

    return {
        "map_sign_tiles": changed,
        "map_sign_copies": copies,
        "map_sign_compressed": used,
        "map_sign_budget": budget,
    }
