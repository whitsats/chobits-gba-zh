"""Build a localized ROM: patch glyphs and text strings.

usage: python -B tools/build.py --translations data/translation.jsonl --out local/build/chobits_zh.gba
"""
from __future__ import annotations

import argparse
import json
import struct
from pathlib import Path

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from tools import font, rom as baseline

ROOT = Path(__file__).resolve().parent.parent
ROM_IN = ROOT / "0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba"
INDEX = ROOT / "data" / "text-index.jsonl"

FREE_START = 0x732254
PTR_TABLE = 0x84E74
PTR_COUNT = 9109
ROM_SIZE = 0x800000
CN_FONT = str(ROOT / "tools" / "fonts" / "fusion-12px-zh_hans.ttf")
MAX_LINE = 15

CONTROL = {0x01, 0x02, 0x09}


def load_index() -> list[dict]:
    return [json.loads(line) for line in INDEX.read_text(encoding="utf-8").splitlines() if line.strip()]


def slot_codes(rom: bytes) -> list[int]:
    """One code per distinct glyph record (kana/blank records excluded).

    The engine reads the font at its hardcoded ROM address, so new glyphs must
    overwrite existing records; two codes sharing a record cannot both be used.
    """
    import struct

    def off_of(code: int) -> int:
        return struct.unpack_from("<H", rom, font.TABLE + font.code_index(code) * 2)[0]

    seen: dict[int, int] = {}
    for code in font.all_codes():
        lead = code >> 8
        # Only the 0x88-0x9F kanji block is safe: the text engine treats 0x81/0x82
        # as symbols and decodes 0xE0+ as single-byte, which corrupts a line.
        if not (0x88 <= lead <= 0x9F):
            continue
        off = off_of(code)
        if off in (0, 1):
            continue
        seen.setdefault(off, code)
    return list(seen.values())


# The engine writes the default player name 本須和秀樹 into its name buffer as
# fixed codes, and expands the  placeholder with the same literals, so those
# five records must carry the Chinese glyphs: name plates, the name-entry field
# and every "…先生" line then read 本须和 / 秀树 instead of the retail kanji.
NAME_CODES = {"本": 0x967B, "须": 0x907B, "和": 0x9861, "秀": 0x8F47, "树": 0x8EF7}
PROTECTED_RANGES = [(0x94A80, 0x94C00)]   # name-entry kana grids


def protected_records(rom: bytes) -> set[int]:
    """Glyph record offsets that must keep their retail drawing."""
    import struct

    def off_of(code: int) -> int:
        return struct.unpack_from("<H", rom, font.TABLE + font.code_index(code) * 2)[0]

    out = {off_of(code) for code in NAME_CODES.values()}
    for start, end in PROTECTED_RANGES:
        for i in range(start, end - 1):
            if not (0x88 <= rom[i] <= 0x9F):
                continue
            out.add(off_of((rom[i] << 8) | rom[i + 1]))
    out.discard(0)
    out.discard(1)
    return out


def assign_codes(rom: bytes, chars: set[str]) -> dict[str, int]:
    fixed = {ch: code for ch, code in NAME_CODES.items() if ch in chars}
    chars = chars - set(fixed)
    protected = protected_records(rom)
    codes, seen = [], set()
    for code in slot_codes(rom):
        off = struct.unpack_from("<H", rom, font.TABLE + font.code_index(code) * 2)[0]
        if off in protected or off in seen:
            continue
        seen.add(off)
        codes.append(code)
    if len(chars) > len(codes):
        raise SystemExit(f"not enough glyph records: {len(chars)} > {len(codes)}")
    out = {ch: codes[i] for i, ch in enumerate(sorted(chars))}
    out.update(fixed)
    return out


# The script format writes line and page breaks as full width ＄ / ＃, and the
# engine reads those two *byte pairs* directly, so they must not be re-encoded
# as font glyphs.
RESERVED = {"＄": b"\x81\x90", "＃": b"\x81\x94"}


def encode(text: str, cmap: dict[str, int], *, fullwidth_ascii: bool = False) -> bytes:
    out = bytearray()
    for ch in text:
        o = ord(ch)
        if o in CONTROL:
            out.append(o)
        elif ch == "\n":
            out.append(0x0A)
        elif ch in RESERVED:
            out += RESERVED[ch]
        elif fullwidth_ascii and 0x20 <= o < 0x7F:
            # Some UI renderers advance two bytes per glyph, including digits.
            wide = "\u3000" if ch == " " else chr(o + 0xFEE0)
            out += wide.encode("cp932")
        elif o < 0x80:
            out.append(o)
        else:
            code = cmap.get(ch)
            if code is None:
                raise KeyError(ch)
            out += struct.pack(">H", code)
    return bytes(out)


def check_lines(text: str) -> list[str]:
    bad = []
    for line in text.split("\n"):
        width = sum(1 for ch in line if ord(ch) not in CONTROL)
        if width > MAX_LINE:
            bad.append(f"{width}>{MAX_LINE}: {line}")
    return bad


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--translations", default="data/translation.jsonl")
    ap.add_argument("--extra", default="data/translation-extra.jsonl")
    ap.add_argument("--out", default="local/build/chobits_zh.gba")
    ap.add_argument("--report", default="local/build/report.json")
    ap.add_argument("--verify-complete", action="store_true",
                    help="verify the clean ROM, script coverage, controls and text slot bounds")
    args = ap.parse_args()

    rom = bytearray(ROM_IN.read_bytes())
    if args.verify_complete and (problems := baseline.verify(rom)):
        raise SystemExit("\n".join(problems))
    index = {row["id"]: row for row in load_index()}

    translations: dict[str, str] = {}
    for line in (ROOT / args.translations).read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        row = json.loads(line)
        source = index.get(row["id"])
        if "zh" not in row or (not row["zh"] and (source is None or source["byte_len"] != 0)):
            continue
        if args.verify_complete and row["id"] in translations:
            raise SystemExit(f"duplicate translation: {row['id']}")
        translations[row["id"]] = row["zh"]

    unknown = [i for i in translations if i not in index]
    if unknown:
        raise SystemExit(f"unknown ids: {unknown[:5]}")
    if args.verify_complete and (missing := sorted(index.keys() - translations.keys())):
        raise SystemExit(f"{len(missing)} missing translations: {missing[:5]}")
    if args.verify_complete:
        for sid, zh in translations.items():
            row = index[sid]
            source = row["source_ja"]
            if row["byte_len"] == 0 and zh:
                raise SystemExit(f"originally blank script slot contains text: {sid}")
            source_controls = [ord(ch) for ch in source if ord(ch) in CONTROL]
            if [ord(ch) for ch in zh if ord(ch) in CONTROL] != source_controls:
                raise SystemExit(f"script controls differ from the original: {sid}")

    extra_path = ROOT / args.extra
    extras = []
    if extra_path.exists():
        for line in extra_path.read_text(encoding="utf-8").splitlines():
            if line.strip():
                row = json.loads(line)
                if row.get("zh"):
                    extras.append(row)
    if args.verify_complete:
        slots = {row["offset"]: (row["byte_len"], translations[sid]) for sid, row in index.items()}
        for row in extras:
            off, span, zh = row["offset"], row["byte_len"], row["zh"]
            if off in slots:
                index_span, index_text = slots[off]
                if zh != index_text or any(rom[off + index_span:off + span]):
                    raise SystemExit(f"inconsistent shared text slot: {off:#x}")
                span = max(span, index_span)
            slots[off] = span, zh
        end = 0
        for off, (span, _) in sorted(slots.items()):
            if off < end or span < 0 or off + span > len(rom):
                raise SystemExit(f"overlapping or out-of-bounds text slot: {off:#x}")
            end = off + span

    chars = {ch for zh in list(translations.values()) + [r["zh"] for r in extras]
             for ch in zh if ord(ch) >= 0x80 and ord(ch) not in CONTROL}

    # 1. glyphs: overwrite existing records in place (engine uses a fixed address)
    cmap = assign_codes(bytes(rom), chars)
    for ch, code in cmap.items():
        font.write_glyph(rom, code, font.render_char(ch, CN_FONT))

    # 2. text
    free = FREE_START
    relocated, kept = 0, 0
    report = {"glyphs": len(cmap), "strings": len(translations), "relocated": 0, "kept": 0, "overflow_lines": []}

    for sid, zh in translations.items():
        row = index[sid]
        if row["byte_len"] == 0 and not zh:
            kept += 1
            continue
        data = encode(zh, cmap) + b"\x00"
        if len(data) <= row["byte_len"]:
            off = row["offset"]
            rom[off:off + len(data)] = data
            rom[off + len(data):off + row["byte_len"]] = b"\x00" * (row["byte_len"] - len(data))
            kept += 1
            continue
        if free + len(data) > ROM_SIZE:
            raise SystemExit("free space exhausted")
        while free % 4:
            free += 1
        rom[free:free + len(data)] = data
        old = 0x08000000 + row["offset"]
        new = 0x08000000 + free
        patched = 0
        for i in range(PTR_COUNT):
            p = PTR_TABLE + i * 4
            if struct.unpack_from("<I", rom, p)[0] == old:
                struct.pack_into("<I", rom, p, new)
                patched += 1
        if not patched:
            raise SystemExit(f"string {sid} has no pointer; cannot relocate")
        report.setdefault("moved", {})[sid] = {"old": old, "new": new, "ptr": patched}
        free += len(data)
        relocated += 1

    # 3. loose strings addressed by absolute offset (name entry screen etc.)
    extra_count = 0
    for row in extras:
        data = encode(row["zh"], cmap, fullwidth_ascii=row.get("fullwidth_ascii", False)) + b"\x00"
        if len(data) > row["byte_len"]:
            raise SystemExit(f"extra string too long at {row['offset']:#x}: {len(data)} > {row['byte_len']}")
        rom[row["offset"]:row["offset"] + row["byte_len"]] = data.ljust(row["byte_len"], b"\x00")
        extra_count += 1
    report["extra"] = extra_count

    report["relocated"] = relocated
    report["kept"] = kept

    # 4. Localized UI and scene art. The title screen uses the retail assets.
    from tools import activity_art, extra_art, gallery_art, history_art, hud_art
    from tools import map_art, pill_art, ui_tiles, wardrobe_art
    report.update(ui_tiles.apply(rom, CN_FONT))
    report.update(hud_art.apply(rom, CN_FONT))
    report.update(map_art.apply(rom))
    report.update(pill_art.apply(rom, CN_FONT))
    report.update(wardrobe_art.apply(rom, CN_FONT))
    report.update(gallery_art.apply(rom, CN_FONT))
    report.update(history_art.apply(rom, CN_FONT))
    report.update(activity_art.apply(rom, CN_FONT))
    report.update(extra_art.apply(rom, CN_FONT))
    for sid, zh in translations.items():
        bad = check_lines(zh)
        if bad:
            report["overflow_lines"].append({"id": sid, "lines": bad})
    if args.verify_complete and report["overflow_lines"]:
        raise SystemExit(f"{len(report['overflow_lines'])} script entries exceed the line width")

    out = ROOT / args.out
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_bytes(rom)
    (ROOT / args.report).write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps({k: v for k, v in report.items() if k not in ("moved", "overflow_lines")}, ensure_ascii=False))
    print("overflow lines:", len(report["overflow_lines"]))
    print("wrote", out)


if __name__ == "__main__":
    main()
