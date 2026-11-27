"""Translate gallery OBJ captions while preserving the arrows and score."""

from tools.tiles4 import outlined_caption, read_pixels, write_pixels

COLLECTION = ((0x4AF820, 32), (0x4AF920, 32), (0x4AFA20, 8))
PAGING = ((0x4AF1E0, "上一张"), (0x4AF2C0, "下一张"))


def apply(rom: bytearray, font_path: str) -> dict:
    # Three adjacent OBJ sprites draw the 72x16 title in two tile rows each.
    title = outlined_caption("收集率", font_path, 72, 16, 12, 13, 6)
    x = 0
    for start, width in COLLECTION:
        rows = (start, start + width * 4)
        original = read_pixels(rom, rows, width)
        if {ink for row in original for ink in row} != {0, 6, 13}:
            raise ValueError(f"unexpected gallery collection label at {start:#x}")
        write_pixels(rom, rows, [row[x:x + width] for row in title])
        x += width
    for start, text in PAGING:
        original = read_pixels(rom, (start,), 32)
        if {ink for row in original for ink in row} != {0, 9, 10}:
            raise ValueError(f"unexpected gallery paging label at {start:#x}")
        write_pixels(rom, (start,), outlined_caption(text, font_path, 32, 8, 8, 9, 10))

    caption = outlined_caption("编号", font_path, 24, 16, 10, 10, 9)
    write_pixels(rom, (0x4AF360, 0x4AF3A0), [row[:16] for row in caption])
    write_pixels(rom, (0x4AF3E0, 0x4AF400), [row[16:] for row in caption])
    return {"gallery_captions": 4}
