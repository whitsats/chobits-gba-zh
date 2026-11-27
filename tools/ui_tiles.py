"""Overwrite the name-entry UI sprites with Chinese text.

The four tab labels (英数 / 漢字 / カタカナ / ひらがな) and the confirm buttons
(はい / いいえ) are OBJ sprites, not background text.  Their tiles live in an
LZ77 graphic block at 0x462e68 (8,808 bytes decompressed, 4,415 compressed,
pointed at by 0xe68c); the block starts with an 8-byte header, so tile N sits at
8 + N*32.

The very same tile art is duplicated in other graphic blocks that the game loads
for other screens, so after editing the master copy every changed 32-byte tile
is broadcast to every LZ77 block in the ROM that still holds the original bytes.

Text is redrawn with the game's own 12x12 font, keeping the plate colours, the
palette bank and the tile indices untouched.
"""

from __future__ import annotations

import struct

from tools import font
from tools.lz77c import compress
from tools.lzscan import lz77

BLOCK = 0x462E68
POINTER = 0xE68C
ORIG_COMPRESSED = 4415
TILE_BASE = 8          # block header
FREE_START = 0x7E0000  # above the relocated text area (0x732254 ...)

# (tile map, Chinese text, ink index, anti-alias index, background index, box)
# 32x16 tab plates: pale body, dark olive text
TABS = [
    ([[63, 64, 65, 66], [67, 68, 69, 70]], "字母", 4, 6, None, (2, 1, 30, 14)),
    ([[147, 148, 149, 150], [151, 152, 153, 154]], "汉字", 4, 6, None, (2, 1, 30, 14)),
    ([[157, 158, 159, 160], [161, 162, 163, 164]], "片假", 4, 6, None, (2, 1, 30, 14)),
    ([[167, 168, 169, 170], [171, 172, 173, 174]], "平假", 4, 6, None, (2, 1, 30, 14)),
]

# The pill is two capsules, one per option, and the game picks which capsule
# art to show on each side per selection state (verified by tinting each tile
# group and screenshotting both states):
#   state A (no key):  left = 227..234 "はい",  right = 263..270 "いいえ"
#   state B (Left):    left = 227..234 "はい" + 257..262 (selected-word overlay),
#                      right = 235..242 "いいえ"
# 227 keeps the word, so the overlay 257..262 is simply cleared away; the two
# right-hand capsules both become 取消.
CONFIRM = [
    # unselected capsules
    # wipe only the capsule interior (its border must survive), background is
    # forced per sprite: white plates for 227/235, red capsule for 263
    ([[227, 228, 229, 230], [231, 232, 233, 234]], "确认", 1, 3, 15, (1, 2, 31, 14)),
    ([[235, 236, 237, 238], [239, 240, 241, 242]], "取消", 1, 3, 15, (1, 2, 31, 14)),
    # this sprite's palette bank maps 15 to red and 1 to white, so the
    # indices are swapped relative to the other plate to keep red-on-white
    ([[263, 264, 265, 266], [267, 268, 269, 270]], "取消", 15, 14, 1, (2, 0, 30, 14)),
]

# 257..262 is the selected-word overlay: it is only ~20px wide while the capsule
# word is 25px, so it cannot cover the capsule word - leaving it blank keeps the
# selected state free of doubled glyphs (the capsule already carries 确认)
OVERLAYS = [[257, 258, 259, 260, 261, 262]]


# 8x16 separator sprites that sit between the tabs and still hold a kana dot
BLANKS = [[71, 72], [155, 156], [165, 166], [175, 176]]

# Page-switch labels above the tabs.  Each kana is one 8x8 OBJ tile sitting on
# the white plate; the screen cells were mapped by painting one tile at a time
# and diffing consecutive frames (the blinking cursor is the only other motion):
#   left  "←ひらがな": x=24 tile 215, x=32 201, x=40 202, x=48 203
#   right "かたかな→": x=170 219, 178 220, 186 221, 194 216, 202 217, 210 218
#   "L" shoulder hint: x=42, 16x8 sprite = tiles 225,226
#   "R" shoulder hint: x=171..183, 16x16 sprite at y=-2 = tiles 208,209 / 210,211
#     (it starts two rows above the screen, which is why a plain y>0 OAM scan
#      misses it; located by painting every OBJ tile 0..255 in turn)
# (tile map, text or None, x offset, y offset inside the map)
LABELS = [
    ([[215]], "平", 0, 0), ([[201]], "假", 0, 0), ([[202]], "名", 0, 0),
    ([[203]], None, 0, 0),
    ([[219]], None, 0, 0), ([[220]], None, 0, 0), ([[221]], None, 0, 0),
    ([[216]], "片", 0, 0), ([[217]], "假", 0, 0), ([[218]], "名", 0, 0),
    ([[225, 226]], "左", 4, 0),
    ([[208, 209], [210, 211]], "右", 4, 6),   # sprite sits at y=-6, rows 6+ are on screen
]
LABEL_INK = 7          # the green the kana used (OBJ palette bank 0 index 7)
LABEL_SIZE = 8         # the cells are one 8x8 tile high

# The right-edge scroll column of the name grid: an up arrow (8x32 at y=28), an
# 8x8 cell at y=60, the "DOWN" word (8x32 at y=67) and the down arrow (8x16 at
# y=99).  The arrows are kept as they are; the two latin words become 上 / 下 in
# the same green as the 左 / 右 hints.
UPDOWN_CLEAR = [196, 253, 254, 256]
UPDOWN = [(244, "上"), (255, "下")]


def _clamp(tmap: list[list[int]], box) -> tuple[int, int, int, int]:
    x0, y0, x1, y1 = box
    return x0, y0, min(x1, 8 * len(tmap[0])), min(y1, 8 * len(tmap))


def _get(data: bytes, tmap: list[list[int]], x: int, y: int) -> int:
    t = tmap[y // 8][x // 8]
    o = TILE_BASE + t * 32 + (y % 8) * 4 + (x % 8) // 2
    return (data[o] >> (((x % 8) % 2) * 4)) & 0xF


def _put(data: bytearray, tmap: list[list[int]], x: int, y: int, idx: int) -> None:
    t = tmap[y // 8][x // 8]
    o = TILE_BASE + t * 32 + (y % 8) * 4 + (x % 8) // 2
    shift = ((x % 8) % 2) * 4
    data[o] = (data[o] & ~(0xF << shift)) | (idx << shift)


def glyph8(ch: str, font_path: str) -> list[list[int]]:
    """12x12 game font downsampled to the 8x8 label cells (area threshold)."""
    rows = font.glyph_to_rows(font.render_char(ch, font_path, 12))
    out = []
    for y in range(8):
        line = []
        for x in range(8):
            on = tot = 0
            for yy in range(12):
                if yy * 8 // 12 != y:
                    continue
                for xx in range(12):
                    if xx * 8 // 12 != x:
                        continue
                    tot += 1
                    on += 1 if rows[yy][xx] else 0
            line.append(1 if tot and on / tot >= 0.35 else 0)
        out.append(line)
    return out


def draw_label(raw: bytearray, tmap, ch: str | None, font_path: str,
               dx: int = 0, dy: int = 0, ink: int = LABEL_INK) -> None:
    # the kana tiles carried the white plate behind the glyph, so a plain wipe
    # would let the pink background show through.  Only the plate's own opaque
    # pixels are repainted: a pixel the sprite never drew stays transparent, so
    # the rounded corners of the white plate survive.
    for row in tmap:
        for t in row:
            o = TILE_BASE + t * 32
            for i in range(32):
                b = raw[o + i]
                raw[o + i] = (0xC0 if b & 0xF0 else 0) | (0x0C if b & 0x0F else 0)
    if ch is None:
        return
    h = len(tmap) * 8
    for gy, line in enumerate(glyph8(ch, font_path)):
        y = gy + dy
        if not 0 <= y < h:
            continue
        t = tmap[y // 8][0]
        o = TILE_BASE + t * 32 + (y % 8) * 4
        for gx, lit in enumerate(line):
            x = gx + dx
            if not lit or not 0 <= x < len(tmap[0]) * 8:
                continue
            if x // 8:
                t2 = tmap[y // 8][x // 8]
                o2 = TILE_BASE + t2 * 32 + (y % 8) * 4
            else:
                o2 = o
            p = o2 + (x % 8) // 2
            shift = (x % 2) * 4
            raw[p] = (raw[p] & ~(0xF << shift)) | (ink << shift)


def _background(data: bytes, tmap, box) -> int:
    from collections import Counter

    x0, y0, x1, y1 = _clamp(tmap, box)
    cnt = Counter(_get(data, tmap, x, y) for y in range(y0, y1) for x in range(x0, x1))
    return cnt.most_common(1)[0][0]


def draw_text(data: bytearray, tmap, box, text: str, ink: int, mid: int,
              bg_index, font_path: str, size: int = 12) -> None:
    x0, y0, x1, y1 = _clamp(tmap, box)
    bg = _background(data, tmap, box) if bg_index is None else bg_index
    for y in range(y0, y1):
        for x in range(x0, x1):
            _put(data, tmap, x, y, bg)

    glyphs = [font.glyph_to_rows(font.render_char(ch, font_path, size)) for ch in text]
    h = min(size, y1 - y0)
    drop_top = (size - h) // 2
    step = size + 1
    width = len(glyphs) * step - 1
    gx0 = x0 + max(0, ((x1 - x0) - width) // 2)
    gy0 = y0 + max(0, ((y1 - y0) - h) // 2)
    for i, rows in enumerate(glyphs):
        for yy in range(h):
            src = rows[yy + drop_top]
            for xx, level in enumerate(src):
                if not level:
                    continue
                px, py = gx0 + i * step + xx, gy0 + yy
                if x0 <= px < x1 and y0 <= py < y1:
                    _put(data, tmap, px, py, ink if level >= 2 else mid)


# graphic blocks that carry their own copy of this tile art (found by scanning
# every 0x08 pointer in the graphics area for the original tile bytes), with the
# pointer slots that reference them so a block that no longer fits can move
COPIES = {
    0x460E20: [0xC834, 0x29514],
    0x4669A4: [0x10AE4],
    0x482178: [0x16B08],
    0x44D438: [0x10AF4, 0x2DAA0, 0x92A70],
    0x44E6D4: [0x92A84],
}

# free 0xFF tail of the cartridge (verified: last used byte is 0x7366ee)
FREE_LO = 0x740000
_free = [FREE_LO]


def _blocks(rom: bytes) -> list[int]:
    """Known graphic blocks that still decode as LZ77 streams."""
    return [a for a in COPIES if lz77(rom, a) is not None]


def _store(rom: bytearray, addr: int, budget: int, pointers: list[int],
           data: bytes):
    packed = compress(data)
    if len(packed) <= budget:
        rom[addr:addr + len(packed)] = packed
        rom[addr + len(packed):addr + budget] = b"\x00" * (budget - len(packed))
        return len(packed), True, addr
    if not pointers:          # secondary copy that no longer fits: leave it alone
        return None
    span = len(packed) + (-len(packed) % 4)
    off = _free[0]
    if off + span >= len(rom):
        return None
    rom[off:off + span] = packed + b"\x00" * (span - len(packed))
    _free[0] = off + span + 4
    for p in pointers:
        struct.pack_into("<I", rom, p, 0x08000000 + off)
    return len(packed), False, off


def apply(rom: bytearray, font_path: str) -> dict:
    """Draw the Chinese labels, then push the changed tiles to every copy."""
    decoded = lz77(rom, BLOCK)
    if decoded is None:
        raise SystemExit(f"no LZ77 stream at {BLOCK:#x}")
    raw = bytearray(decoded[0])
    orig = bytes(raw)

    touched: list[int] = []
    for tmap, *_ in TABS + CONFIRM:
        touched += [t for row in tmap for t in row]
    for tiles in BLANKS + OVERLAYS:
        touched += tiles
    touched += [t for tmap, *_ in LABELS for row in tmap for t in row]
    touched += [t for tmap, *_ in TABS for row in tmap for t in row]
    touched += UPDOWN_CLEAR + [t for t, _ in UPDOWN]
    before = {t: orig[TILE_BASE + t * 32:TILE_BASE + t * 32 + 32] for t in touched}

    # wipe each tab plate's interior with its own body colour before drawing,
    # so no tail of the original kana can survive under the new word
    for tmap, _text, _ink, _mid, _bg, box in TABS:
        body = _background(raw, tmap, box)
        x0, y0, x1, y1 = _clamp(tmap, (0, 1, 32, 15))
        for y in range(y0, y1):
            for x in range(x0, x1):
                _put(raw, tmap, x, y, body)

    for entry in TABS + CONFIRM:
        tmap, text, ink, mid, bg, box = entry[:6]
        size = entry[6] if len(entry) > 6 else 12
        draw_text(raw, tmap, box, text, ink, mid, bg, font_path, size)
    # the separator sprites are drawn straight on top of the tab strip, so the
    # only clean state is fully transparent (index 0): the plate shows through
    for tiles in BLANKS:
        for t in tiles:
            o = TILE_BASE + t * 32
            raw[o:o + 32] = b"\x00" * 32

    # page-switch labels and the L/R hints (8x8 cells on the white plate)
    for tmap, ch, dx, dy in LABELS:
        draw_label(raw, tmap, ch, font_path, dx, dy)

    # scroll column: drop the latin words, then put 上 / 下 on the freed cells
    for t in UPDOWN_CLEAR:
        o = TILE_BASE + t * 32
        raw[o:o + 32] = b"\x00" * 32
    for t, ch in UPDOWN:
        o = TILE_BASE + t * 32
        raw[o:o + 32] = b"\x00" * 32
        for gy, line in enumerate(glyph8(ch, font_path)):
            for gx, lit in enumerate(line):
                if not lit:
                    continue
                p = o + gy * 4 + gx // 2
                sh = (gx % 2) * 4
                raw[p] = (raw[p] & ~(0xF << sh)) | (LABEL_INK << sh)

    # The selected-word overlay is a 24x12 box drawn on top of the capsule and
    # lands exactly on the word (measured: x=168..191, y=148..159).  Keep the
    # selection visible as a red underline on the one row below the glyphs
    # (y=159, i.e. row 3 of the lower tile row) so no stroke is covered.
    for tiles in OVERLAYS:
        for t in tiles:
            o = TILE_BASE + t * 32
            raw[o:o + 32] = b"\x00" * 32
            # only the two tiles that form the bottom row of the 16x16 part:
            # their row 3 is screen row y=159, the one row below the glyphs
            if (t - tiles[0]) in (2, 3):
                raw[o + 12:o + 16] = b"\x11" * 4

    pairs = [(before[t], bytes(raw[TILE_BASE + t * 32:TILE_BASE + t * 32 + 32]))
             for t in touched]
    pairs = [(o, n) for o, n in pairs if o != n]

    stored = _store(rom, BLOCK, ORIG_COMPRESSED, [POINTER], bytes(raw))
    if stored is None:
        raise SystemExit("UI tiles do not fit and there is no free space")
    packed, in_place, off = stored

    mirrored = 0
    moved = []
    for addr in _blocks(bytes(rom)):
        if addr in (BLOCK, off):
            continue
        dec = lz77(bytes(rom), addr)
        if dec is None:
            continue
        budget = dec[1] - addr
        mraw = bytearray(dec[0])
        changed = False
        for old, new in pairs:
            start = 0
            while True:
                i = mraw.find(old, start)
                if i < 0:
                    break
                mraw[i:i + 32] = new
                changed = True
                start = i + 1
        if changed:
            res = _store(rom, addr, budget, COPIES.get(addr, []), bytes(mraw))
            if res is None:
                raise SystemExit(f"copy at {addr:#x} does not fit and has no pointer")
            if not res[1]:
                moved.append((hex(addr), hex(res[2])))
            mirrored += 1

    return {
        "ui_block": BLOCK,
        "ui_out_size": len(raw),
        "ui_compressed": packed,
        "ui_orig_compressed": ORIG_COMPRESSED,
        "ui_in_place": in_place,
        "ui_store_offset": off,
        "ui_copies": mirrored,
        "ui_moved": moved,
        "ui_texts": [t[1] for t in TABS + CONFIRM],
    }
