"""Localize gallery captions and lay out the CG details panel."""

from tools.tiles4 import outlined_caption, read_pixels, write_pixels

COLLECTION = ((0x4AF820, 32), (0x4AF920, 32), (0x4AFA20, 8))
PAGING = ((0x4AF1E0, "上一张"), (0x4AF2C0, "下一张"))


def _layout_detail(rom: bytearray) -> None:
    right_column = 96  # X origin used by the native location values.
    edits = [
        # movs r5, #x: align the place heading with the place values.
        (0x248B6, b"\x48\x25", bytes((right_column, 0x25))),
        # Hide the legacy separator glyph in every metadata row.
        (0x9BD30, b"\x81\x62", b"\x00\x00"),
        # BLDALPHA on Select: fully opaque details over the scene artwork.
        (0x9BD38, b"\x0e\x02", b"\x10\x00"),
    ]
    # movs r1, #x: one-, two-, and three-digit IDs start in the right column.
    digit_positions = (
        (0x2494C, 0x4E), (0x2496E, 0x5A), (0x24986, 0x66),
        (0x249AA, 0x4E), (0x249C2, 0x5A), (0x249D8, 0x4E),
    )
    for offset, x in digit_positions:
        edits.append((offset, bytes((x, 0x21)), bytes((right_column + x - 0x4E, 0x21))))
    for offset, expected, replacement in edits:
        end = offset + len(expected)
        if rom[offset:end] != expected:
            raise ValueError(f"unexpected gallery detail data at {offset:#x}")
        rom[offset:end] = replacement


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
    _layout_detail(rom)
    return {"gallery_captions": 4, "gallery_detail_layout": True}
