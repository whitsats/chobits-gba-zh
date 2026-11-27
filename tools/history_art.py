"""Redraw the top and bottom captions in the message history frame."""

import struct

from tools.lz77c import compress
from tools.lzscan import lz77
from tools.tiles4 import read_pixels, text_pixels, write_pixels

FRAME = 0x17E6A0
FRAME_POINTER = 0x91180
FREE = 0x790000
TITLE = "留言履历"


def _paint(art: bytearray, font_path: str, tiles: tuple[int, ...],
           first: int, flip: bool) -> None:
    blank = read_pixels(art, (8 + 0xD * 32,), 8)
    if flip:
        blank.reverse()
    for tile in tiles:
        write_pixels(art, (8 + tile * 32,), blank)
    for i, char in enumerate(TITLE):
        pixels = [row.copy() for row in blank]
        mask = text_pixels(char, font_path, 8)
        x0 = (7 - max(x for x, _ in mask)) // 2
        # Scrolling hides the outer two scanlines of the frame tiles.
        y0 = 0 if flip else 2
        height = 1 + max(y for _, y in mask)
        for x, y in mask:
            pixels[y0 + y * 6 // height][x0 + x] = 7
        write_pixels(art, (8 + (first + i) * 32,), pixels)


def apply(rom: bytearray, font_path: str) -> dict:
    decoded = lz77(rom, FRAME)
    if decoded is None or len(decoded[0]) != 1224:
        raise ValueError("unexpected message history graphics")
    art, end = bytearray(decoded[0]), decoded[1]
    # The last four cells of each caption have unique tiles. The other cells
    # repeat some of their letter tiles and can all use the frame fill.
    _paint(art, font_path, (8, 9, 10, 11, 12, 14, 15), 0x10, False)
    _paint(art, font_path, tuple(range(0x1B, 0x22)), 0x22, True)
    packed = compress(bytes(art))
    destination = FRAME
    if len(packed) > end - FRAME:
        destination = FREE
        if (destination + len(packed) > len(rom)
                or any(b != 0xFF for b in rom[destination:destination + len(packed)])
                or struct.unpack_from("<I", rom, FRAME_POINTER)[0] != 0x08000000 + FRAME):
            raise ValueError("cannot relocate the message history graphics")
        struct.pack_into("<I", rom, FRAME_POINTER, 0x08000000 + destination)
    rom[destination:destination + len(packed)] = packed
    return {"message_history_captions": 2, "message_history_graphics": destination}
