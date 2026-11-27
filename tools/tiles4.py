"""Read and draw small 4bpp tile groups in GBA pixel order."""

from __future__ import annotations

from tools.font import glyph_to_rows, render_char, sized_font


def read_pixels(data: bytes | bytearray, starts: tuple[int, ...], width: int) -> list[list[int]]:
    pixels = []
    for start in starts:
        for y in range(8):
            row = []
            for x in range(width):
                pos = start + (x // 8) * 32 + y * 4 + (x % 8) // 2
                row.append((data[pos] >> (4 * (x % 2))) & 15)
            pixels.append(row)
    return pixels


def write_pixels(data: bytearray, starts: tuple[int, ...], pixels: list[list[int]]) -> None:
    for start, first_row in zip(starts, range(0, len(pixels), 8), strict=True):
        for y, row in enumerate(pixels[first_row:first_row + 8]):
            for x in range(0, len(row), 2):
                pos = start + (x // 8) * 32 + y * 4 + (x % 8) // 2
                data[pos] = row[x] | (row[x + 1] << 4)


def text_pixels(text: str, font_path: str, size: int) -> set[tuple[int, int]]:
    face = sized_font(font_path, size)
    pixels = set()
    advance = 0
    for ch in text:
        rows = glyph_to_rows(render_char(ch, face, size))
        glyph = [(x, y) for y, row in enumerate(rows) for x, tone in enumerate(row) if tone]
        if not glyph:
            raise ValueError(f"missing tile caption glyph for {ch!r}")
        left = min(x for x, _ in glyph)
        right = max(x for x, _ in glyph)
        pixels.update((advance + x - left, y) for x, y in glyph)
        advance += right - left + 2
    top = min(y for _, y in pixels)
    return {(x, y - top) for x, y in pixels}


def outlined_caption(text: str, font_path: str, width: int, height: int,
                     size: int, ink: int, outline: int) -> list[list[int]]:
    pixels = [[0] * width for _ in range(height)]
    word = text_pixels(text, font_path, size)
    x0 = (width - max(x for x, _ in word) - 1) // 2
    y0 = (height - max(y for _, y in word) - 1) // 2
    if x0 < 0 or y0 < 0:
        raise ValueError(f"caption is too large: {text}")
    for x, y in word:
        for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            px, py = x0 + x + dx, y0 + y + dy
            if 0 <= px < width and 0 <= py < height:
                pixels[py][px] = outline
    for x, y in word:
        pixels[y0 + y][x0 + x] = ink
    return pixels
