"""GBA Chobits font: 12x12 2bpp glyphs with a 12288-entry offset table.

Layout (little endian) at FONT_BASE:
  +0  u8  width        (12)
  +1  u8  height       (12)
  +2  u8  bpp          (2)
  +3  u8  bytes/row    (3)
  +4  u16 glyph size   (36)
  +6  u16 offset table byte size (0x6000)
  +8  u16 offsets[0x3000]
  +8+0x6000  glyph records, glyph_size bytes each

Glyph index for a big-endian 16-bit code:
  ((code >> 8) & 0x3F) * 192 + ((code - 0x40) & 0xFF)
"""
from __future__ import annotations

import struct
from pathlib import Path

FONT_BASE = 0x4866EC
FONT_W = 12
FONT_H = 12
FONT_BPP = 2
FONT_BPR = 3
GLYPH_SIZE = 36
TABLE_OFF = 0x6000
TABLE = FONT_BASE + 8
GLYPH_BASE = FONT_BASE + 8 + TABLE_OFF
TABLE_ENTRIES = TABLE_OFF // 2

SJIS_LEADS = list(range(0x81, 0xA0)) + list(range(0xE0, 0xEB))
SJIS_TRAILS = list(range(0x40, 0x7F)) + list(range(0x80, 0xFD))


def code_index(code: int) -> int:
    return ((code >> 8) & 0x3F) * 192 + ((code - 0x40) & 0xFF)


def index_code(index: int) -> int | None:
    for lead in SJIS_LEADS:
        for trail in SJIS_TRAILS:
            code = (lead << 8) | trail
            if code_index(code) == index:
                return code
    return None


def all_codes() -> list[int]:
    """Every code the renderer can address, in a stable order."""
    out, seen = [], set()
    for lead in SJIS_LEADS:
        for trail in SJIS_TRAILS:
            code = (lead << 8) | trail
            idx = code_index(code)
            if idx in seen:
                continue
            seen.add(idx)
            out.append(code)
    return out


def read_glyph(rom: bytes | bytearray, code: int) -> bytes:
    idx = code_index(code)
    off = struct.unpack_from("<H", rom, TABLE + idx * 2)[0]
    start = GLYPH_BASE + off * GLYPH_SIZE
    return bytes(rom[start:start + GLYPH_SIZE])


def write_glyph(rom: bytearray, code: int, data: bytes) -> None:
    assert len(data) == GLYPH_SIZE
    idx = code_index(code)
    off = struct.unpack_from("<H", rom, TABLE + idx * 2)[0]
    start = GLYPH_BASE + off * GLYPH_SIZE
    rom[start:start + GLYPH_SIZE] = data


def glyph_to_rows(data: bytes) -> list[list[int]]:
    """Decode a record. Pixels are packed low-bit first inside each byte:
    byte bit pairs are x%4 == 0,1,2,3 from least significant to most."""
    rows = []
    for y in range(FONT_H):
        row = []
        for x in range(FONT_W):
            b = data[y * FONT_BPR + x // 4]
            row.append((b >> (2 * (x % 4))) & 3)
        rows.append(row)
    return rows


def rows_to_glyph(rows: list[list[int]]) -> bytes:
    out = bytearray(GLYPH_SIZE)
    for y, row in enumerate(rows):
        for x, v in enumerate(row):
            if v:
                out[y * FONT_BPR + x // 4] |= (v & 3) << (2 * (x % 4))
    return bytes(out)


def art(data: bytes) -> str:
    chars = ".+o#"
    return "\n".join("".join(chars[v] for v in row) for row in glyph_to_rows(data))


PIXEL_FAMILIES = ("cubic", "fusion")


def is_pixel_font(font_path: str) -> bool:
    """True for the bundled bitmap-style CJK faces (Fusion Pixel / Cubic 11)."""
    stem = Path(font_path).stem.replace("-", "_").lower()
    return stem.startswith(PIXEL_FAMILIES)


def sized_font(font_path: str, size: int) -> str:
    """The same pixel family at another native size, when the file exists.

    Fusion Pixel ships 8 / 10 / 12 px designs; each one is drawn on its own grid,
    so asking FreeType to scale 12px down to 8 destroys the strokes.
    """
    import re

    p = Path(font_path)
    alt = p.with_name(re.sub(r"-\d+px-", f"-{size}px-", p.name))
    return str(alt) if alt.exists() else font_path


def render_char(ch: str, font_path: str, size: int = 12, bold_outline: bool = False) -> bytes:
    """Render one character into a 12x12 2bpp glyph.

    The cell is filled from the origin (no bbox centering: the engine advances a
    fixed 12px per glyph, so off-centre ink makes neighbouring glyphs collide).

    A pixel face is rasterised without anti-aliasing at its design size, so every
    stroke lands on the pixel grid with the retail font's 1px weight.  Outlined
    faces keep the three-level coverage used before: 3 = solid, 2 = mid, 1 = edge.
    """
    from PIL import Image, ImageDraw, ImageFont

    font = ImageFont.truetype(font_path, size)
    rows = [[0] * FONT_W for _ in range(FONT_H)]
    if is_pixel_font(font_path):
        img = Image.new("1", (FONT_W, FONT_H), 0)
        ImageDraw.Draw(img).text((0, 0), ch, fill=1, font=font)
        px = img.load()
        for yy in range(FONT_H):
            for xx in range(FONT_W):
                if px[xx, yy]:
                    # the retail 12x12 face paints solid strokes at level 2; its
                    # level 3 is a highlight tone, which reads thin and washed out
                    rows[yy][xx] = 2
    else:
        img = Image.new("L", (FONT_W, FONT_H), 0)
        # draw one pixel high: the engine's dialogue line sits at the bubble's lower
        # edge, so ink touching row 11 collides with the border and looks truncated
        ImageDraw.Draw(img).text((0, -1), ch, fill=255, font=font)
        px = img.load()
        for yy in range(FONT_H):
            for xx in range(FONT_W):
                v = px[xx, yy]
                if v >= 200:
                    rows[yy][xx] = 3
                elif v >= 110:
                    rows[yy][xx] = 2
                elif v >= 40:
                    rows[yy][xx] = 1

    if bold_outline:
        for yy in range(FONT_H):
            for xx in range(FONT_W):
                if rows[yy][xx]:
                    continue
                for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    ny, nx = yy + dy, xx + dx
                    if 0 <= ny < FONT_H and 0 <= nx < FONT_W and rows[ny][nx]:
                        rows[yy][xx] = 1
                        break
    return rows_to_glyph(rows)


class FontBuilder:
    """Rebuild the whole font (header + offset table + glyph records) in free ROM.

    The engine resolves a font through a pointer table at FONT_TABLE_ROM, so the
    rebuilt blob can live anywhere as long as the header keeps the same shape.
    """

    FONT_TABLE_ROM = 0x99D20  # holds 0x084866ec

    def __init__(self, rom: bytes):
        self.original = rom
        self.table = [struct.unpack_from("<H", rom, TABLE + i * 2)[0] for i in range(TABLE_ENTRIES)]
        self.records: list[bytes] = []
        self.remap: dict[int, int] = {}
        for off in self.table:
            if off not in self.remap:
                self.remap[off] = len(self.records)
                start = GLYPH_BASE + off * GLYPH_SIZE
                self.records.append(bytes(rom[start:start + GLYPH_SIZE]))
        self.codes: dict[str, int] = {}
        self.assigned: set[int] = set()

    def assign(self, chars: set[str]) -> dict[str, int]:
        codes = all_codes()
        ci = 0
        for ch in sorted(chars):
            while ci < len(codes) and codes[ci] in self.assigned:
                ci += 1
            if ci >= len(codes):
                raise SystemExit("out of glyph slots")
            self.codes[ch] = codes[ci]
            self.assigned.add(code_index(codes[ci]))
            ci += 1
        return self.codes

    def set_glyph(self, ch: str, data: bytes) -> None:
        idx = code_index(self.codes[ch])
        off = len(self.records)
        self.records.append(data)
        self.table[idx] = off

    def blob(self) -> bytes:
        if len(self.records) > 0xFFFF:
            raise SystemExit("too many glyph records for 16-bit offsets")
        head = bytes([FONT_W, FONT_H, FONT_BPP, FONT_BPR]) + struct.pack("<HH", GLYPH_SIZE, TABLE_OFF)
        table = b"".join(struct.pack("<H", off) for off in self.table)
        data = b"".join(self.records)
        return head + table + data

    def install(self, rom: bytearray, at: int) -> int:
        blob = self.blob()
        if at + len(blob) > len(rom):
            raise SystemExit("no room for rebuilt font")
        rom[at:at + len(blob)] = blob
        struct.pack_into("<I", rom, self.FONT_TABLE_ROM, 0x08000000 + at)
        return at + len(blob)
