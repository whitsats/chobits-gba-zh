"""Localize the wardrobe title, garment name plates and unavailable label."""

from __future__ import annotations

import struct

from tools.lz77c import compress
from tools.lzscan import lz77
from tools.tiles4 import read_pixels, text_pixels, write_pixels

TITLE = 0x45A348
RAW_ATLAS = 0x45AE04
PACKED_ATLAS = 0x46539C
PACKED_POINTER = 0x10AC8
FREE = 0x780000

# Most plates are laid out two abreast, with 30 tiles between their two rows.
# The T-shirt and the second tea dress straddle a change in atlas layout.
# Each entry gives the start tile of each row followed by the Chinese label.
COMMON = (
    (0x001, 0x01F, "茶色连衣裙"),
    (0x010, 0x02E, "圆领连衣裙B"),
    (0x03D, 0x05B, "乐意之至制服"),
    (0x04C, 0x06A, "围裙"),
    (0x079, 0x097, "奇洛儿制服"),
    (0x088, 0x0A6, "唧的衣服"),
    (0x0B5, 0x0D3, "性感衣服"),
    (0x0C4, 0x0E2, "缎带连衣裙"),
    (0x0F1, 0x10F, "圆领连衣裙"),
    (0x12D, 0x14B, "水手服"),
    (0x13C, 0x15A, "茶色连衣裙"),
    (0x169, 0x188, "T恤"),
    (0x178, 0x197, "茶色连衣裙"),
)

# After the common region the two atlases arrange the same plates differently.
TAIL = (
    (0x1A7, 0x1C5, 0x1A7, "睡衣A"),
    (0x1E3, 0x202, 0x1C5, "体操服"),
    (0x221, 0x240, 0x1E3, "浴衣"),
    (0x24F, 0x25E, 0x201, "泳衣"),
    (0x26D, 0x27C, 0x21F, "奇洛儿制服B"),
    (0x28B, 0x29A, 0x23D, "睡衣B"),
    (0x2A9, 0x2B8, 0x25B, "睡衣C"),
)


def _draw_title(rom: bytearray, font_path: str) -> None:
    # BG1 cells (1,0)..(7,2) contain only letters over the shared green plate.
    # Index 15 is the highlight and 2 is the original offset shadow.
    starts = (TITLE, TITLE + 7 * 32, TITLE + 14 * 32)
    original = read_pixels(rom, starts, 56)
    pixels = [[0] * 56 for _ in range(24)]
    word = text_pixels("换衣服", font_path, 12)
    x0 = (56 - max(x for x, _ in word) - 1) // 2
    y0 = 6 + (12 - max(y for _, y in word) - 1) // 2
    for x, y in word:
        pixels[y0 + y + 1][x0 + x + 1] = 2
    for x, y in word:
        pixels[y0 + y][x0 + x] = 15
    if not any(15 in row for row in original) or any(
        tone not in (0, 1, 2, 15) for row in original for tone in row
    ):
        raise ValueError("unexpected wardrobe title tiles")
    write_pixels(rom, starts, pixels)


def _draw_names(data: bytearray, entries: tuple[tuple[int, int, str], ...], font_path: str) -> None:
    for top, bottom, text in entries:
        starts = (8 + top * 32, 8 + bottom * 32)
        pixels = read_pixels(data, starts, 112)
        # Replace ink and its edge with the plate colour sampled at the left
        # of the text. The pink stripe behind the selected name must survive.
        for row in pixels[2:13]:
            background = row[18]
            for x in range(16, 105):
                if row[x] in (2, 4):
                    row[x] = background
        word = text_pixels(text, font_path, 10)
        x0 = 60 - (max(x for x, _ in word) + 1) // 2
        y0 = 3 + (10 - max(y for _, y in word) - 1) // 2
        for x, y in word:
            pixels[y0 + y][x0 + x] = 2
        write_pixels(data, starts, pixels)


def _draw_unavailable(data: bytearray, font_path: str) -> None:
    # BG3 draws this two-line overlay above the dimmed outfit preview.
    starts = tuple(8 + tile * 32 for tile in (0x1B6, 0x1D4, 0x1F2, 0x211))
    pixels = [[0] * 112 for _ in range(32)]
    for row, text in ((0, "尚未获得"), (16, "这件衣服")):
        word = text_pixels(text, font_path, 10)
        x0 = 53 - (max(x for x, _ in word) + 1) // 2
        for x, y in word:
            pixels[row + y + 1][x0 + x + 1] = 1
        for x, y in word:
            pixels[row + y][x0 + x] = 2
    write_pixels(data, starts, pixels)


def apply(rom: bytearray, font_path: str) -> dict:
    _draw_title(rom, font_path)
    raw_end = RAW_ATLAS + 8 + 0x2C7 * 32
    raw = rom[RAW_ATLAS:raw_end]
    decoded = lz77(rom, PACKED_ATLAS)
    if decoded is None or len(decoded[0]) != 8 + 0x279 * 32:
        raise ValueError("unexpected compressed wardrobe atlas")
    packed, end = bytearray(decoded[0]), decoded[1]
    raw_tail = tuple((top, bottom, text) for top, bottom, _, text in TAIL)
    packed_tail = tuple((top, top + 15, text) for _, _, top, text in TAIL)
    _draw_names(raw, COMMON + raw_tail, font_path)
    _draw_names(packed, COMMON + packed_tail, font_path)
    _draw_unavailable(raw, font_path)
    rom[RAW_ATLAS:raw_end] = raw

    encoded = compress(bytes(packed))
    store = PACKED_ATLAS
    if len(encoded) > end - store:
        store = FREE
        if (store + len(encoded) > len(rom)
                or any(byte != 0xFF for byte in rom[store:store + len(encoded)])
                or struct.unpack_from("<I", rom, PACKED_POINTER)[0] != 0x08000000 + PACKED_ATLAS):
            raise ValueError("cannot relocate the wardrobe atlas")
        struct.pack_into("<I", rom, PACKED_POINTER, 0x08000000 + store)
    rom[store:store + len(encoded)] = encoded
    return {
        "wardrobe_title": TITLE,
        "wardrobe_labels_per_atlas": len(COMMON) + len(TAIL),
        "wardrobe_atlas_store": store,
        "wardrobe_atlas_packed_size": len(encoded),
    }
