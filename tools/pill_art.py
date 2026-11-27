"""Redraw the save/load confirm capsules and space the file details.

The confirm dialog (「要保存吗？」/「要读取吗？」) draws two 32x16 OBJ word
sprites into the red capsule: はい on the left and いいえ on the right, plus a
pressed-state highlight sprite that carries its own copy of the word.  The
screen uploads this art from the compressed overlay block at 0x6E4E40, and the
same tiles also exist uncompressed in the atlas pages:

    0x42B26C   はい    (VRAM tiles 987..994)
    0x42B36C   いいえ  (VRAM tiles 995..1002)
    0x42886C   pressed はい  (tiles 857,858,861 / 859,860,862)
    0x42A96C   pressed いいえ (tiles 915..922)

Palette bank 15: the plate interior is index 15 (white), the glyph uses 13
(core), 3 (anti-alias) and 10 (dark edge).  The pressed highlight uses index 1
(red) and 2 (light red rim) with the same glyph indices.

Each word is replaced by a glyph from the game's own font: 12px on the normal
plate, 8px inside the pressed pill so it never spills past the rim.
"""

from __future__ import annotations

from tools.font import glyph_to_rows, render_char, sized_font
from tools.lz77c import compress
from tools.lzscan import lz77

WORD_LEFT = 0x42B26C
WORD_RIGHT = 0x42B36C
TILES_PER_WORD = 8
W, H = 32, 16

# (rom offset, tile order in the 24/32x16 grid, grid columns, character)
OVERLAYS = [(0x42886C, [0, 1, 4, 2, 3, 5], 3, "是"),
            (0x42A96C, list(range(8)), 4, "否")]

BLOCK = 0x6E4E40
BLOCK_POINTER = 0x38774     # 0x08 pointer that loads the overlay block
FREE = 0x760000             # untouched 0xFF tail

# Push-immediate operands in the FILE screen's layout script. The first
# three draw the leading digits, the next two draw the zero/filler groups,
# and the last draws the currency unit. The label stays at y=0x30.
AMOUNT_Y_OPERANDS = (0x705717, 0x70573D, 0x705774, 0x7057AD, 0x7057D3, 0x7057F5)
# Cold boot's load menu draws the same information with a separate Thumb
# routine. These are the MOVS immediate operands for each amount format.
LOAD_AMOUNT_Y = (
    (0x3A132, 0x21), (0x3A14C, 0x20), (0x3A216, 0x26), (0x3A25C, 0x22),
    (0x3A2F0, 0x20), (0x3A398, 0x21), (0x3A3B4, 0x20), (0x3A448, 0x23),
)

PLATE = 15
INK = 13
MID = 3
EDGE = 10
INK_INDICES = {INK, MID, EDGE, 11, 12}

# the plate's white interior is only 11 rows (3..13); the retail kana sit in
# 10 of them, so a CJK glyph has to render at 10px to keep the same margins
WORD_SIZE = 10
PLATE_ROWS = range(3, 14)

OVERLAY_PLATE = 1
OVERLAY_CORE = 15       # white, same as the normal word
OVERLAY_MID = 3         # pale pink anti-alias

# the pressed sprite is a 10-row capsule: red rim on rows 0 and 9, red body
# inside, and the original squashed kana drawn in the 8 rows between them
OVERLAY_ROWS = 8

# rows 0 and 14..15 of the normal word are the capsule's rounded rim
SAFE_Y = range(1, 14)


def _grid(raw: bytes) -> list[list[int]]:
    g = [[0] * W for _ in range(H)]
    for ty in range(2):
        for tx in range(4):
            t = ty * 4 + tx
            for y in range(8):
                for x in range(8):
                    b = raw[t * 32 + y * 4 + (x >> 1)]
                    g[ty * 8 + y][tx * 8 + x] = (b >> (4 * (x & 1))) & 0xF
    return g


def _bytes(g: list[list[int]], cols: int = 4) -> bytes:
    out = bytearray()
    for ty in range(2):
        for tx in range(cols):
            for y in range(8):
                for x in range(0, 8, 2):
                    lo = g[ty * 8 + y][tx * 8 + x] & 0xF
                    hi = g[ty * 8 + y][tx * 8 + x + 1] & 0xF
                    out.append(lo | (hi << 4))
    return bytes(out)


def _bytes_ordered(g: list[list[int]], order: list[int], cols: int) -> bytes:
    """Serialise back to the blob's own tile order (grid order may differ)."""
    out = bytearray(len(order) * 32)
    for i, t in enumerate(order):
        ty, tx = divmod(i, cols)
        for y in range(8):
            for x in range(0, 8, 2):
                lo = g[ty * 8 + y][tx * 8 + x] & 0xF
                hi = g[ty * 8 + y][tx * 8 + x + 1] & 0xF
                out[t * 32 + y * 4 + x // 2] = lo | (hi << 4)
    return bytes(out)


def _draw_word(g: list[list[int]], ch: str, font_path: str) -> None:
    # erase the old kana across the whole white panel, not just the pixels that
    # are still white: the retail glyph also paints the panel edge (the い tail
    # lands on the seam column), and those pixels used to survive as stray dots
    for y in PLATE_ROWS:
        xs = [x for x in range(W) if g[y][x] == PLATE]
        if not xs:
            continue
        lo, hi = min(xs), max(xs)
        if lo <= 2:            # seam side of the two 32px halves
            lo = 0
        if hi >= W - 3:
            hi = W - 1
        for x in range(lo, hi + 1):
            g[y][x] = PLATE
    inner = [(y, x) for y in PLATE_ROWS for x in range(W) if g[y][x] == PLATE]
    top_y = min(y for y, _ in inner)
    bot_y = max(y for y, _ in inner)
    left_x = min(x for _, x in inner)
    right_x = max(x for _, x in inner)

    rows = glyph_to_rows(render_char(ch, sized_font(font_path, WORD_SIZE), WORD_SIZE))
    top = top_y + ((bot_y - top_y + 1) - len(rows)) // 2
    left = left_x + ((right_x - left_x + 1) - len(rows[0])) // 2
    for gy, line in enumerate(rows):
        for gx, lvl in enumerate(line):
            if not lvl:
                continue
            y, x = top + gy, left + gx
            if left_x <= x <= right_x and top_y <= y <= bot_y:
                g[y][x] = INK if lvl >= 2 else MID


def _redraw_overlay(raw: bytes, order: list[int], cols: int, ch: str,
                    font_path: str) -> bytes:
    w = cols * 8
    g = [[0] * w for _ in range(H)]
    for ty in range(2):
        for tx in range(cols):
            t = order[ty * cols + tx]
            for y in range(8):
                for x in range(8):
                    b = raw[t * 32 + y * 4 + (x >> 1)]
                    g[ty * 8 + y][tx * 8 + x] = (b >> (4 * (x & 1))) & 0xF

    # the capsule is every non-transparent pixel; erode it by one so the rounded
    # ends survive, then repaint that interior red so no old kana is left
    body = [[g[y][x] != 0 for x in range(w)] for y in range(H)]
    inner = [[body[y][x] and all(0 <= y + dy < H and 0 <= x + dx < w and body[y + dy][x + dx]
                                 for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)))
              for x in range(w)] for y in range(H)]
    xs = [x for y in range(H) for x in range(w) if inner[y][x]]
    ys = [y for y in range(H) for x in range(w) if inner[y][x]]
    x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if inner[y][x]:
                g[y][x] = OVERLAY_PLATE

    # one glyph, 8px tall, centred on the capsule so it stops at the rim
    rows = glyph_to_rows(render_char(ch, sized_font(font_path, OVERLAY_ROWS), OVERLAY_ROWS))
    top = y0 + ((y1 - y0 + 1) - len(rows)) // 2
    left = x0 + ((x1 - x0 + 1) - len(rows[0])) // 2
    for gy, line in enumerate(rows):
        for gx, lvl in enumerate(line):
            if not lvl:
                continue
            y, x = top + gy, left + gx
            if 0 <= y < H and inner[y][x]:
                g[y][x] = OVERLAY_CORE if lvl >= 2 else OVERLAY_MID

    return _bytes_ordered(g, order, cols)


def _store(rom: bytearray, addr: int, budget: int, data: bytes):
    packed = compress(data)
    if len(packed) <= budget:
        rom[addr:addr + len(packed)] = packed
        rom[addr + len(packed):addr + budget] = bytes(budget - len(packed))
        return len(packed), True, addr
    span = len(packed) + (-len(packed) % 4)
    if FREE + span >= len(rom):
        raise SystemExit("pill block does not fit and there is no free space")
    rom[FREE:FREE + span] = packed + bytes(span - len(packed))
    rom[BLOCK_POINTER:BLOCK_POINTER + 4] = (0x08000000 + FREE).to_bytes(4, "little")
    return len(packed), False, FREE


def _replace_all(buf: bytearray, old: bytes, new: bytes) -> int:
    hits, i = 0, 0
    while True:
        j = buf.find(old, i)
        if j < 0:
            return hits
        buf[j:j + len(old)] = new
        hits += 1
        i = j + len(old)


def apply(rom: bytearray, font_path: str) -> dict:
    """Redraw the words and their pressed copies in every ROM copy."""
    stats = {"pill_words": 0, "pill_diffs": [], "pill_tiles": 0}
    pairs: list[tuple[bytes, bytes]] = []

    for addr, ch in ((WORD_LEFT, "是"), (WORD_RIGHT, "否")):
        old = bytes(rom[addr:addr + TILES_PER_WORD * 32])
        g = _grid(old)
        _draw_word(g, ch, font_path)
        new = _bytes(g)
        pairs.append((old, new))
        stats["pill_diffs"].append({"addr": hex(addr),
                                    "bytes": sum(1 for a, b in zip(old, new) if a != b)})
        stats["pill_words"] += 1

    for addr, order, cols, ch in OVERLAYS:
        old = bytes(rom[addr:addr + len(order) * 32])
        pairs.append((old, _redraw_overlay(old, order, cols, ch, font_path)))
        stats["pill_words"] += 1

    dec = lz77(bytes(rom), BLOCK)
    if dec is None:
        raise SystemExit(f"no LZ77 stream at {BLOCK:#x}")
    raw = bytearray(dec[0])

    for old, new in pairs:
        stats["pill_tiles"] += _replace_all(rom, old, new)
        stats["pill_tiles"] += _replace_all(raw, old, new)

    packed, in_place, off = _store(rom, BLOCK, dec[1] - BLOCK, bytes(raw))
    stats["pill_block"] = {"addr": hex(BLOCK), "size": packed,
                           "budget": dec[1] - BLOCK, "in_place": in_place,
                           "offset": hex(off)}
    for addr in AMOUNT_Y_OPERANDS:
        if rom[addr:addr + 3] != b"\x06\x3c\x00":
            raise ValueError(f"unexpected file amount position at {addr:#x}")
        rom[addr + 1] = 0x40
    for addr, opcode in LOAD_AMOUNT_Y:
        if rom[addr:addr + 2] != bytes((0x3C, opcode)):
            raise ValueError(f"unexpected load amount position at {addr:#x}")
        rom[addr] = 0x40
    stats["file_amount_baseline_shift"] = 4
    return stats
