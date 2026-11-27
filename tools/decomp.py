"""GBA BIOS 压缩格式：LZ77(0x10) / Huffman(0x20) / RLE(0x30) 的解压与扫描。"""

from __future__ import annotations

from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ROM = ROOT / "0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba"


def lz77(src: bytes, start: int, max_out: int = 0x100000):
    if start + 4 > len(src):
        return None
    hdr = int.from_bytes(src[start : start + 4], "little")
    if hdr & 0xF0 != 0x10:
        return None
    size = hdr >> 8
    if size < 16 or size > max_out:
        return None
    out = bytearray()
    i = start + 4
    n = len(src)
    while len(out) < size:
        if i >= n:
            return None
        flags = src[i]
        i += 1
        for bit in range(8):
            if len(out) >= size:
                break
            if flags & (0x80 >> bit):
                if i + 1 >= n:
                    return None
                b0, b1 = src[i], src[i + 1]
                i += 2
                length = (b0 >> 4) + 3
                disp = (((b0 & 0xF) << 8) | b1) + 1
                if disp > len(out):
                    return None
                for _ in range(length):
                    out.append(out[len(out) - disp])
            else:
                out.append(src[i])
                i += 1
    return bytes(out), i


def rle(src: bytes, start: int, max_out: int = 0x100000):
    if start + 4 > len(src):
        return None
    hdr = int.from_bytes(src[start : start + 4], "little")
    if hdr & 0xF0 != 0x30:
        return None
    size = hdr >> 8
    if size < 16 or size > max_out:
        return None
    out = bytearray()
    i = start + 4
    n = len(src)
    while len(out) < size:
        if i >= n:
            return None
        flag = src[i]
        i += 1
        for bit in range(8):
            if len(out) >= size:
                break
            if flag & (0x80 >> bit):
                if i + 1 >= n:
                    return None
                length = src[i] + 3
                value = src[i + 1]
                i += 2
                out.extend(bytes([value]) * length)
            else:
                out.append(src[i])
                i += 1
    return bytes(out), i


def huffman(src: bytes, start: int, max_out: int = 0x100000):
    """GBA BIOS Huffman：4bit 数据长度、树大小，节点 1 字节（左/右子或叶子值）。"""
    if start + 5 > len(src):
        return None
    hdr = src[start]
    if hdr & 0xF0 != 0x20:
        return None
    data_size = (hdr & 0xF) << 8 | src[start + 1]
    tree_size = src[start + 2]
    if tree_size == 0:
        return None
    tree_start = start + 3
    tree_end = tree_start + tree_size + 1  # tree_size*2-1 节点
    if tree_end > len(src):
        return None
    tree = src[tree_start:tree_end]
    root = (tree_size * 2 - 1) - 1
    out = bytearray()
    node = root
    i = tree_end
    n = len(src)
    bitpos = 0
    cur = 0
    have = False
    while len(out) < data_size:
        if not have:
            if i >= n:
                return None
            cur = src[i]
            i += 1
            bitpos = 0
            have = True
        bit = (cur >> (7 - bitpos)) & 1
        bitpos += 1
        if bitpos == 8:
            have = False
        # 节点编码：叶子为高位置 1 的负偏移；简化：按 GBA 规则
        v = tree[node]
        if v & 0x80:
            out.append(v & 0x7F)
            node = root
        else:
            node = node - (tree_size + 1) if bit == 0 else node - 1
            if node < 0 or node >= len(tree):
                return None
    return bytes(out), i


DECODERS = (("lz77", lz77), ("huffman", huffman), ("rle", rle))


def scan(src: bytes, patterns: dict[str, bytes], min_out: int = 256):
    found: dict[str, list[tuple[int, int]]] = {k: [] for k in patterns}
    for name, fn in DECODERS:
        for off in range(0, len(src) - 5):
            r = fn(src, off)
            if not r or len(r[0]) < min_out:
                continue
            blob = r[0]
            for pname, pat in patterns.items():
                idx = blob.find(pat)
                if idx >= 0:
                    found[pname].append((off, idx))
    return found
