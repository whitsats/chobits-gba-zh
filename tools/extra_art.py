"""Localize the post-clear menu and its chapter, sound and link screens."""

from tools.lz77c import compress
from tools.lzscan import lz77
from tools.tiles4 import outlined_caption, read_pixels, text_pixels, write_pixels

MENU = 0x6E4218
LINK = 0x482178
EPISODE = 0x4AA8AC
SOUND = 0x4BB1D4

# OBJ tile IDs and widths, in screen order. A 16 px high OBJ uses one
# consecutive row of tiles for each eight scanlines.
MENU_ROWS = (
    (0x000, 0x105, "服装鉴赏"), (0x060, 0x121, "CG鉴赏"),
    (0x07C, 0x13D, "声音鉴赏"), (0x0BA, 0x159, "章节回顾"),
    (0x0E9, 0x175, "通信"),
)
EPISODES = (4, 8, 1, 5, 9, 2, 6, 10, 3, 7)
SEND_LABEL = ((0x55, 32), (0x5D, 16), (0x61, 32), (0x69, 32), (0x71, 8))
RECEIVE_LABEL = ((0xBC, 32), (0xC4, 16), (0xD0, 32), (0x90, 32), (0x98, 16))


def _pieces(first: int, widths: tuple[int, ...]) -> tuple[tuple[int, int], ...]:
    return tuple((first + sum(widths[:i]) // 4, width) for i, width in enumerate(widths))


def _addresses(base: int, tile: int, width: int, height: int) -> tuple[int, ...]:
    return tuple(base + tile * 32 + y * width * 4 for y in range(height // 8))


def _read(data: bytearray, base: int, sprites: tuple[tuple[int, int], ...],
          height: int) -> list[list[int]]:
    pixels = [[] for _ in range(height)]
    for tile, width in sprites:
        rows = read_pixels(data, _addresses(base, tile, width, height), width)
        for row, part in zip(pixels, rows, strict=True):
            row.extend(part)
    return pixels


def _write(data: bytearray, base: int, sprites: tuple[tuple[int, int], ...],
           pixels: list[list[int]]) -> None:
    x = 0
    for tile, width in sprites:
        write_pixels(data, _addresses(base, tile, width, len(pixels)),
                     [row[x:x + width] for row in pixels])
        x += width


def _button(data: bytearray, base: int, sprites: tuple[tuple[int, int], ...],
            text: str, font_path: str, box: tuple[int, int, int, int],
            size: int, fill: int, ink: int) -> None:
    pixels = _read(data, base, sprites, 16)
    left, top, width, height = box
    for y in range(top, top + height):
        pixels[y][left:left + width] = [fill] * width
    word = text_pixels(text, font_path, size)
    x0 = left + (width - 1 - max(x for x, _ in word)) // 2
    y0 = top + (height - 1 - max(y for _, y in word)) // 2
    if x0 < left or y0 < top:
        raise ValueError(f"extra menu label is too large: {text}")
    for x, y in word:
        pixels[y0 + y][x0 + x] = ink
    _write(data, base, sprites, pixels)


def _double(pixels: list[list[int]]) -> list[list[int]]:
    return [[v for v in row for _ in range(2)] for row in pixels for _ in range(2)]


def _menu(art: bytearray, font_path: str) -> None:
    for selected, normal, text in MENU_ROWS:
        _button(art, 8, _pieces(selected, (32, 32, 32)), text, font_path,
                (11, 2, 85, 10), 10, 8, 2)
        _button(art, 8, _pieces(normal, (32, 32, 32, 16)), text, font_path,
                (12, 2, 85, 10), 10, 8, 2)


def _link(art: bytearray, font_path: str) -> None:
    title = _double(outlined_caption("通信菜单", font_path, 51, 12, 10, 1, 15))
    title = [row + [0] * 18 for row in title]
    _write(art, 8, _pieces(0x181, (32, 32, 32, 16, 8)), title[:16])
    tail = ((0x1BB, 32), (0x1BF, 32), (0x1C3, 32), (0x1C7, 16), (0x1C9, 8))
    _write(art, 8, tail, title[16:])
    _write(art, 8, SEND_LABEL,
           outlined_caption("发送提示信息", font_path, 120, 16, 12, 10, 15))
    write_pixels(art, (8 + 0x73 * 32,), [[0] * 8 for _ in range(8)])
    _write(art, 8, RECEIVE_LABEL,
           outlined_caption("接收提示信息", font_path, 128, 16, 12, 1, 15))


def _compressed(rom: bytearray, start: int, size: int, painter, font_path: str) -> None:
    decoded = lz77(rom, start)
    if decoded is None or len(decoded[0]) != size:
        raise ValueError(f"unexpected extra menu graphics at {start:#x}")
    art, end = bytearray(decoded[0]), decoded[1]
    painter(art, font_path)
    packed = compress(bytes(art))
    if len(packed) > end - start:
        raise ValueError(f"extra menu graphics exceed the original allocation at {start:#x}")
    rom[start:start + len(packed)] = packed


def apply(rom: bytearray, font_path: str) -> dict:
    _compressed(rom, MENU, 12840, _menu, font_path)
    _compressed(rom, LINK, 22792, _link, font_path)

    for index, number in enumerate(EPISODES):
        _button(rom, EPISODE, _pieces(index * 0x14, (32, 32, 16)),
                f"尾声{number}", font_path, (5, 2, 69, 10), 10, 1, 5)
    _button(rom, EPISODE, _pieces(0xE0, (32, 32, 16)), "序章", font_path,
            (5, 2, 69, 10), 10, 1, 5)

    for index, text in enumerate(("配乐", "音效", "语音")):
        _button(rom, SOUND, _pieces(index * 12, (32, 16)), text, font_path,
                (3, 3, 34, 7), 8, 1, 10)
    sprites = ((0x4B, 64), (0x6B, 32), (0x7B, 16))
    original = _read(rom, SOUND, sprites, 32)
    heading = _double(outlined_caption("声音鉴赏", font_path, 43, 16, 10, 7, 9))
    _write(rom, SOUND, sprites, [row + old[86:] for row, old in zip(heading, original, strict=True)])
    return {"extra_menu_captions": len(MENU_ROWS), "extra_episode_captions": len(EPISODES) + 1,
            "extra_link_captions": 3, "extra_sound_captions": 4}
