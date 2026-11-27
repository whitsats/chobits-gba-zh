"""Draw the title screen artwork in Chinese.

Two compressed graphic blocks carry the retail title art:

  * 0x6fe580 - an 8 byte header followed by 76 units of 64 bytes.  A unit is a
    16x8 4bpp cell (two consecutive 8x8 tiles); the block is loaded at
    0x06008000 and displayed through the BG2 tile map at 0xE800.  It holds the
    ellipse, the "ちょびっツ" kana, the "Chobits" word and the pink subtitle.
  * 0x6fd958 - an 8 byte header followed by 99 4bpp tiles loaded at 0x06004000
    (BG1, tile map at 0xF000), the two copyright lines.

The tables below are the live tile map rows read back from a VRAM dump of the
retail title screen, so patched pixels land exactly where the old art was and
no tile map has to change.  Some tiles are shown in more than one cell; the
painters below refuse to write two different pixels into the same tile slot, so
a shared fill tile can never smear the new text across the logo.
"""

from __future__ import annotations

import struct

from tools.lz77c import compress
from tools.lzscan import lz77

LOGO_BLOCK = 0x6FE580
LOGO_PTR = 0x3C374
COPY_BLOCK = 0x6FD958
COPY_PTR = 0x3C360
HEADER = 8
FREE_START = 0x7E0000

# BG2 (logo) tile map: screen row -> 30 cell entries (palette bank << 12 | tile)
LOGO_ROWS = {
    3: [8193, 8193, 8193, 8193, 8193, 8193, 8193, 8193, 8193, 8193, 8193, 8193,
        8194, 8195, 8196, 8197, 8198, 8199, 8200, 8193, 8193, 8193, 8193, 8193,
        8193, 8193, 8193, 8193, 8193, 8193],
    4: [8193, 8193, 8193, 8193, 8193, 8193, 8193, 8193, 8201, 8202, 8203, 8204,
        8205, 8206, 8207, 8208, 8209, 8210, 8211, 8212, 8213, 8214, 8215, 8193,
        8193, 8193, 8193, 8193, 8193, 8193],
    5: [8193, 8193, 8193, 8193, 8193, 8193, 8216, 8217, 8218, 8219, 8220, 8221,
        8222, 8223, 8224, 8225, 8226, 8227, 8228, 8229, 8230, 8231, 8232, 8233,
        8234, 8193, 8193, 8193, 8193, 8193],
    6: [8193, 8193, 8193, 8193, 8193, 8193, 8235, 8236, 8236, 8237, 8238, 8239,
        8240, 8241, 8242, 8243, 8244, 8245, 8246, 8247, 8248, 8249, 8250, 8236,
        8251, 8193, 8193, 8193, 8193, 8193],
    7: [8193, 8193, 8193, 8193, 8193, 8193, 8252, 8253, 8236, 8236, 8254, 8255,
        8256, 8257, 8258, 8259, 8260, 8261, 8262, 8263, 8264, 8265, 8236, 8266,
        8267, 8193, 8193, 8193, 8193, 8193],
    8: [8193, 8193, 8193, 8193, 8193, 8193, 8268, 8269, 8270, 8271, 8272, 8236,
        8273, 8274, 8275, 8276, 8277, 8278, 8279, 8236, 8280, 8281, 8282, 8283,
        8193, 8193, 8193, 8193, 8193, 8193],
    9: [8193, 8193, 8193, 8193, 8193, 8193, 8193, 8193, 8193, 8284, 8285, 8286,
        8287, 8288, 8289, 8290, 8291, 8292, 8293, 8294, 8295, 8296, 8193, 8193,
        8193, 8193, 8193, 8193, 8193, 8193],
    10: [8193, 8193, 8193, 8193, 8193, 8193, 8193, 8193, 8193, 8193, 8297, 8298,
         8299, 8300, 8301, 8302, 8303, 8304, 8305, 8306, 8193, 8193, 8193, 8193,
         8193, 8193, 8193, 8193, 8193, 8193],
    11: [8193, 8193, 8193, 8193, 8193, 8193, 8193, 8193, 8193, 8193, 8307, 8308,
         8309, 8310, 8311, 8312, 8313, 8314, 8315, 8316, 8193, 8193, 8193, 8193,
         8193, 8193, 8193, 8193, 8193, 8193],
    12: [12289, 12289, 12289, 12289, 12289, 12289, 12289, 12289, 12413, 12414,
         12415, 12416, 12417, 12418, 12419, 12420, 12421, 12422, 12423, 12424,
         12425, 12426, 12289, 12289, 12289, 12289, 12289, 12289, 12289, 12289],
    13: [12289, 12289, 12289, 12289, 12289, 12289, 12289, 12289, 12289, 12427,
         12428, 12429, 12430, 12431, 12432, 12433, 12434, 12435, 12436, 12437,
         12438, 12439, 12289, 12289, 12289, 12289, 12289, 12289, 12289, 12289],
}

# BG1 (copyright) tile map rows; entries keep their h/v flip bits
COPY_ROWS = {
    16: [4096, 4097, 4098, 4096, 4099, 4099, 4097, 4100, 4101, 4098, 4096, 4102,
         4103, 4104, 4105, 4096, 4106, 4096, 4096, 4107, 4096, 4096, 5122, 4108,
         4109, 4101, 4110, 4111, 5121, 4096],
    17: [4096, 4112, 4113, 4114, 4115, 4116, 4117, 4118, 4119, 4120, 4121, 4122,
         4123, 4124, 4125, 4126, 4127, 4128, 4129, 4130, 4131, 4132, 4133, 4134,
         4135, 4136, 4137, 4138, 4139, 4096],
    # line 1 is 12 px tall: rows 0..3 of this map row carry its lower part and
    # rows 4..7 carry the top of the second line, which is left untouched
    18: [4096, 4140, 4141, 4142, 4143, 4144, 4145, 4146, 4147, 4148, 4149, 4150,
         4151, 4152, 4153, 4154, 4155, 4156, 4157, 4158, 4159, 4160, 4161, 4162,
         4163, 4164, 4165, 4166, 4167, 4096],
}

FILL = 12          # BG2 bank 2: the pale blue inside the ellipse
WHITE = 15         # BG2 bank 2: white
SHADOW = 2         # BG2 bank 2: dark blue
PINK = 4           # BG2 bank 3: the subtitle pink
PINK_DARK = 1      # BG2 bank 3: its shadow
COPY_INK = 15      # BG1 bank 1: white text
COPY_EDGE = 1      # BG1 bank 1: dark purple edge

LOGO_TEXT = "人形电脑天使心"
LOGO_SIZE = 12
LOGO_CENTER = 124
LOGO_TOP = 46

SUB_TEXT = "只属于我的人"
SUB_SIZE = 12
SUB_CENTER = 122
SUB_TOP = 102

CREDIT_TEXT = "© CLAMP・讲谈社／天使心制作委员会"
CREDIT_LEFT = 8
CREDIT_TOP = 136
CREDIT_BOTTOM = 148
CREDIT_WIDTH = 220


class Canvas:
    """A 4bpp screen area backed by tile bytes, with write-conflict tracking."""

    def __init__(self, data: bytearray, rows: dict[int, list[int]]) -> None:
        self.data = data
        self.rows = rows
        self.owner: dict[tuple[int, int], tuple[int, int]] = {}
        self.value: dict[tuple[int, int], int] = {}
        self.conflicts: list[tuple[int, int]] = []

    def _slot(self, x: int, y: int) -> tuple[int, int]:
        e = self.rows[y // 8][x // 8]
        if self.rows is LOGO_ROWS:
            # a unit is two consecutive 8x8 4bpp tiles, so the left/right half
            # of the 16x8 cell is simply tile +0 / tile +1
            t = e & 0x3FF
            o = (t >> 1) * 64 + (t & 1) * 32 + (y % 8) * 4 + (x % 8) // 2
            return o, (x % 2) * 4
        sx, sy = x % 8, y % 8
        if e & 0x400:
            sx = 7 - sx
        if e & 0x800:
            sy = 7 - sy
        return (e & 0x3FF) * 32 + sy * 4 + sx // 2, (sx % 2) * 4

    def get(self, x: int, y: int) -> int:
        o, sh = self._slot(x, y)
        return (self.data[o] >> sh) & 0xF

    def set(self, x: int, y: int, v: int) -> None:
        o, sh = self._slot(x, y)
        key = (o, sh)
        cell = (x // 8, y // 8)
        owner = self.owner.get(key)
        # two cells that share a tile must paint it the same way, otherwise the
        # later write silently wins for both of them
        if owner is not None and owner != cell and self.value[key] != v:
            self.conflicts.append(key)
        self.owner[key] = cell
        self.value[key] = v
        self.data[o] = (self.data[o] & ~(0xF << sh)) | ((v & 0xF) << sh)


def _body(rom: bytes, addr: int) -> tuple[bytes, bytearray]:
    """The block's 8 byte header (u32 id, u32 tile count) and its tile data."""
    dec = lz77(rom, addr)
    if dec is None:
        raise SystemExit(f"no LZ77 stream at {addr:#x}")
    return dec[0][:HEADER], bytearray(dec[0][HEADER:])


def _mask(ch: str, font_path: str, size: int,
          level: int = 110) -> list[list[bool]]:
    from PIL import Image, ImageDraw, ImageFont

    from tools.font import is_pixel_font

    font = ImageFont.truetype(font_path, size)
    if is_pixel_font(font_path):
        img = Image.new("1", (size * 3, size + 4), 0)
        ImageDraw.Draw(img).text((3, 1), ch, fill=1, font=font)
        return [[bool(img.getpixel((x, y))) for x in range(size * 3)]
                for y in range(size + 4)]
    img = Image.new("L", (size * 3, size + 4), 0)
    ImageDraw.Draw(img).text((3, 1), ch, fill=255, font=font)
    px = img.load()
    return [[px[x, y] >= level for x in range(size * 3)] for y in range(size + 4)]


def _blit(canvas: Canvas, ink_px: set[tuple[int, int]], ink: int,
          shadow: int | None, bounds: tuple[int, int, int, int],
          ring: bool = True) -> None:
    """Paint the ink, with a one pixel `shadow` edge around it.

    `ring` puts the edge on all four sides (a white glyph on light blue needs
    it to read); otherwise only the bottom right, which keeps 8 px text open.
    """
    x0, x1, y0, y1 = bounds
    outside = [p for p in ink_px if not (x0 <= p[0] < x1 and y0 <= p[1] < y1)]
    if outside:
        raise SystemExit(f"title text leaves its box at {outside[0]}")
    if shadow is not None:
        steps = ((1, 0), (0, 1), (-1, 0), (0, -1), (1, 1)) if ring else ((1, 1),)
        rim = set()
        for (x, y) in ink_px:
            for dx, dy in steps:
                p = (x + dx, y + dy)
                if p not in ink_px:
                    rim.add(p)
        for (x, y) in sorted(rim):
            if x0 <= x < x1 and y0 <= y < y1:
                canvas.set(x, y, shadow)
    for (x, y) in sorted(ink_px):
        canvas.set(x, y, ink)


def _draw_text(canvas: Canvas, text: str, font_path: str, size: int,
               center: tuple[int, int] | None,
               bounds: tuple[int, int, int, int], ink: int,
               shadow: int | None = None, level: int = 110,
               ring: bool = True, left: int = 0,
               target: int | None = None) -> None:
    """Draw one line, centred on `center` or starting at `left`.

    `target` squeezes the advances into that width, which is how an eleven
    character sentence fits the 230 px the retail art uses.
    """
    from PIL import ImageFont

    font = ImageFont.truetype(font_path, size)
    adv = [font.getlength(ch) for ch in text]
    k = 1.0 if not target else target / sum(adv)
    pen = 0.0
    ink_px: set[tuple[int, int]] = set()
    for ch, a in zip(text, adv):
        if ch != " ":
            mask = _mask(ch, font_path, size, level)
            # _mask renders at x=3, so drop that margin and then align on the
            # glyph's own first inked column: pixel faces have a 1px side bearing
            cols = [gx for line in mask for gx, on in enumerate(line) if on]
            anchor = min(cols) if cols else 3
            for gy, line in enumerate(mask):
                for gx, on in enumerate(line):
                    if on:
                        ink_px.add((int(round(pen)) + gx - anchor, gy))
        pen += a * k

    xs = [p[0] for p in ink_px]
    ys = [p[1] for p in ink_px]
    if center is None:
        dx = left - min(xs)
        dy = bounds[2] - min(ys)
    else:
        dx = center[0] - (min(xs) + max(xs) + 1) // 2
        dy = center[1] - (min(ys) + max(ys) + 1) // 2
    _blit(canvas, {(x + dx, y + dy) for (x, y) in ink_px}, ink, shadow, bounds, ring)


def _draw_font12(canvas: Canvas, text: str, font_path: str,
                 center: tuple[int, int], bounds: tuple[int, int, int, int],
                 shades: dict[int, int]) -> None:
    """The game's own 12x12 dialogue font, which stays crisp at this size.

    `shades` maps the font's coverage levels (3 solid, 2 mid, 1 edge) to palette
    indices, so the line keeps the same anti-aliased look as the retail art.
    """
    from tools.font import glyph_to_rows, render_char

    px: list[tuple[int, int, int]] = []
    for i, ch in enumerate(text):
        for gy, line in enumerate(glyph_to_rows(render_char(ch, font_path, 12))):
            for gx, level in enumerate(line):
                if level:
                    px.append((i * 12 + gx, gy, level))
    xs = [p[0] for p in px]
    ys = [p[1] for p in px]
    dx = center[0] - (min(xs) + max(xs) + 1) // 2
    dy = center[1] - (min(ys) + max(ys) + 1) // 2
    for (x, y, level) in px:
        if level in shades:
            canvas.set(x + dx, y + dy, shades[level])


def _draw_cells8(canvas: Canvas, text: str, font_path: str, left: int, top: int,
                 ink: int, shadow: int | None,
                 bounds: tuple[int, int, int, int]) -> None:
    """One 8x8 cell per full width character, from the game's own 12x12 font."""
    from tools.ui_tiles import glyph8

    ink_px: set[tuple[int, int]] = set()
    x = left
    for ch in text:
        if ch == " ":
            x += 4
            continue
        for gy, line in enumerate(glyph8(ch, font_path)):
            for gx, on in enumerate(line):
                if on:
                    ink_px.add((x + gx, top + gy))
        x += 8 if ord(ch) > 0x2E80 else 6
    _blit(canvas, ink_px, ink, shadow, bounds, ring=False)


def _paint_logo(canvas: Canvas, font_path: str) -> None:
    # 1. wipe the kana band: rows 33..62 sit inside the ellipse, so everything
    #    between the pale blue fill edges turns back into plain fill
    for y in range(33, 63):
        fills = [x for x in range(240) if canvas.get(x, y) == FILL]
        if not fills:
            continue
        for x in range(min(fills) + 3, max(fills) - 2):
            if canvas.get(x, y) != FILL:
                canvas.set(x, y, FILL)

    # 2. the new title, centred in the ellipse and kept inside the columns
    #    whose tiles belong to a single cell
    _draw_text(canvas, LOGO_TEXT, font_path, LOGO_SIZE,
               (LOGO_CENTER, LOGO_TOP), (80, 176, 32, 56), WHITE, SHADOW)

    # 3. the pink subtitle: its cells are the transparent bank-3 ones, so the
    #    whole band goes back to the page colour and the new sentence follows
    for y in range(96, 112):
        for x in range(240):
            if (LOGO_ROWS[y // 8][x // 8] >> 12) == 3:
                canvas.set(x, y, 15)
    _draw_font12(canvas, SUB_TEXT, font_path, (SUB_CENTER, SUB_TOP),
                 (80, 168, 96, 112), {3: PINK, 2: PINK, 1: 7})


def _paint_copyright(canvas: Canvas, font_path: str) -> None:
    # line 1 sits on tile map rows 16/17; blank its art completely so no kana
    # tail can survive, then write the new sentence into the lower row (row 16
    # reuses two of its tiles at two different columns)
    for t in {e & 0x3FF for e in COPY_ROWS[16] + COPY_ROWS[17]}:
        canvas.data[t * 32:t * 32 + 32] = b"\x00" * 32
    for y in range(144, 148):
        for x in range(240):
            canvas.set(x, y, 0)
    from tools.font import sized_font

    _draw_text(canvas, CREDIT_TEXT, sized_font(font_path, 10), 10, None,
               (0, 240, CREDIT_TOP, CREDIT_BOTTOM), COPY_INK, COPY_EDGE,
               level=90, ring=False, left=CREDIT_LEFT, target=CREDIT_WIDTH)


def _check_tiles(original: bytes, art: bytes, rows: dict[int, list[int]],
                 unit: bool) -> None:
    """A tile that several cells display must never be edited."""
    uses: dict[int, set[tuple[int, int]]] = {}
    for cy in rows:
        for cx in range(30):
            uses.setdefault(rows[cy][cx] & 0x3FF, set()).add((cx, cy))
    for t, cells in uses.items():
        if len(cells) < 2:
            continue
        if unit:
            a, b = t >> 1, t & 1
            start, size = a * 64 + b * 32, 32
        else:
            start, size = t * 32, 32
        old, new = original[start:start + size], art[start:start + size]
        if old == new:
            continue
        # erasing back to fill or to transparency is fine (every cell that shows
        # the tile agrees); painting new ink into it is not
        for i in range(size):
            if old[i] == new[i]:
                continue
            for sh in (0, 4):
                a, b = (old[i] >> sh) & 0xF, (new[i] >> sh) & 0xF
                if a != b and b not in (FILL, 0):
                    raise SystemExit(
                        f"tile {t} is shown by {len(cells)} cells but gained ink")


def _packed_len(rom: bytes, addr: int) -> int:
    dec = lz77(rom, addr)
    return dec[1] - addr


def _store(rom: bytearray, addr: int, budget: int, pointers: list[int],
           data: bytes) -> dict:
    packed = compress(data)
    if len(packed) <= budget:
        rom[addr:addr + len(packed)] = packed
        rom[addr + len(packed):addr + budget] = b"\x00" * (budget - len(packed))
        return {"packed": len(packed), "budget": budget, "in_place": True,
                "offset": addr}
    span = len(packed) + (-len(packed) % 4)
    off = FREE_START
    if off + span >= len(rom):
        raise SystemExit("no room for the title graphics")
    rom[off:off + span] = packed + b"\x00" * (span - len(packed))
    for p in pointers:
        struct.pack_into("<I", rom, p, 0x08000000 + off)
    return {"packed": len(packed), "budget": budget, "in_place": False,
            "offset": off}


def apply(rom: bytearray, font_path: str) -> dict:
    report: dict[str, object] = {}

    logo_budget = _packed_len(bytes(rom), LOGO_BLOCK)
    logo_head, logo = _body(bytes(rom), LOGO_BLOCK)
    logo_orig = bytes(logo)
    canvas = Canvas(logo, LOGO_ROWS)
    _paint_logo(canvas, font_path)
    _check_tiles(logo_orig, bytes(logo), LOGO_ROWS, True)
    report["title_logo"] = _store(rom, LOGO_BLOCK, logo_budget, [LOGO_PTR],
                                  logo_head + bytes(logo))
    report["title_logo_conflicts"] = len(canvas.conflicts)

    copy_budget = _packed_len(bytes(rom), COPY_BLOCK)
    copy_head, copy = _body(bytes(rom), COPY_BLOCK)
    copy_orig = bytes(copy)
    canvas = Canvas(copy, COPY_ROWS)
    _paint_copyright(canvas, font_path)
    _check_tiles(copy_orig, bytes(copy), COPY_ROWS, False)
    report["title_credit"] = _store(rom, COPY_BLOCK, copy_budget, [COPY_PTR],
                                    copy_head + bytes(copy))
    report["title_credit_conflicts"] = len(canvas.conflicts)

    report["title_texts"] = [LOGO_TEXT, SUB_TEXT, CREDIT_TEXT]
    return report
