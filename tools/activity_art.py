"""Localize work and study captions and the pub's painted sign."""

from tools.lz77c import compress
from tools.lzscan import lz77
from tools.tiles4 import outlined_caption, read_pixels, text_pixels, write_pixels

PUB_BACKGROUND = 0x1A282C
PUB_NAME = "乐意之至"

# (ROM tile offset, x, y, width, height) in each caption's visible layout.
WORK = (
    (0x4CF46C, 0, 0, 64, 32), (0x4CF86C, 64, 0, 16, 32),
    (0x4CF96C, 80, 0, 8, 32),
    (0x4CF9EC, 0, 32, 32, 16), (0x4CFAEC, 32, 32, 32, 16),
    (0x4CFBEC, 64, 32, 16, 16), (0x4CFC6C, 80, 32, 8, 16),
    (0x4CFCAC, 0, 48, 32, 8), (0x4CFD2C, 32, 48, 32, 8),
    (0x4CFDAC, 64, 48, 16, 8), (0x4CFDEC, 80, 48, 8, 8),
)
STUDY = (
    (0x4CD924, 0, 0, 64, 32), (0x4CDD24, 64, 0, 32, 32),
    (0x4CDF24, 96, 0, 16, 32),
)


def _write_caption(rom: bytearray, sprites: tuple[tuple[int, int, int, int, int], ...],
                   pixels: list[list[int]]) -> None:
    for start, x, y, width, height in sprites:
        rows = tuple(start + dy * width * 4 for dy in range(height // 8))
        shaped = [[pixels[(y + dy) // 2][(x + dx) // 2] for dx in range(width)]
                  for dy in range(height)]
        write_pixels(rom, rows, shaped)


def _paint_pub_sign(rom: bytearray, font_path: str) -> None:
    decoded = lz77(rom, PUB_BACKGROUND)
    if decoded is None or len(decoded[0]) != 9640:
        raise ValueError("unexpected pub background graphics")
    art, end = bytearray(decoded[0]), decoded[1]
    # The scene starts at screen x=40 and uses rows of twenty BG tiles.
    # From (120,32) the bottom line of the sign occupies the final ten tiles.
    rows = tuple(8 + (row * 20 + 10) * 32 for row in range(4, 8))
    original = read_pixels(art, rows, 80)
    pixels = [row.copy() for row in original]
    for y in range(6, 23):
        for x in range(2, 80):
            if original[y][x] < 11:
                fill = min((i for i in range(y % 2 + 4, 28, 2) if original[i][x] >= 11),
                           key=lambda i: abs(i - y))
                pixels[y][x] = original[fill][x]
    for index, char in enumerate(PUB_NAME):
        word = text_pixels(char, font_path, 12)
        left = 6 + index * 19
        top = 7 + index
        for x, y in word:
            for dx, dy in ((1, 0), (0, 1)):
                pixels[top + y + dy][left + x + dx] = 7
        for x, y in word:
            pixels[top + y][left + x] = 3
    write_pixels(art, rows, pixels)
    packed = compress(bytes(art))
    if len(packed) > end - PUB_BACKGROUND:
        raise ValueError("pub background graphics exceed the original LZ77 allocation")
    rom[PUB_BACKGROUND:PUB_BACKGROUND + len(packed)] = packed


def apply(rom: bytearray, font_path: str) -> dict:
    work = outlined_caption("居酒屋", font_path, 44, 15, 10, 13, 12)
    work += outlined_caption(PUB_NAME, font_path, 44, 13, 10, 13, 12)
    _write_caption(rom, WORK, work)
    # The moving student's sprite starts about 60 px into this group.
    study = outlined_caption("学习中", font_path, 30, 16, 8, 1, 4)
    _write_caption(rom, STUDY, [row + [0] * 26 for row in study])
    _paint_pub_sign(rom, font_path)
    return {"activity_captions": 2, "activity_background_signs": 1}
