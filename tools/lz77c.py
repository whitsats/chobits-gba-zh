"""GBA BIOS LZ77 compressor (type 0x10).

Format: header = 0x10 | size<<8, then flag bytes; each flag bit covers one item,
MSB first: 0 = literal byte follows, 1 = 2-byte back-reference where
length = (b0 >> 4) + 3 (3..18) and disp = (((b0 & 0xF) << 8) | b1) + 1 (1..4096).
"""

from __future__ import annotations

MAX_LEN = 18
MAX_DISP = 0x1000
MAX_STEPS = 256        # hash-chain walk depth; deeper finds the long matches


def compress(data: bytes) -> bytes:
    n = len(data)
    if n > 0xFFFFFF:
        raise ValueError("too large for GBA LZ77 header")
    out = bytearray(4)
    out[0] = 0x10
    out[1] = n & 0xFF
    out[2] = (n >> 8) & 0xFF
    out[3] = (n >> 16) & 0xFF

    # hash chains over 3-byte prefixes for match finding
    head: dict[bytes, int] = {}
    prev = [-1] * n

    i = 0
    flags = 0
    pending = bytearray()
    bit = 0

    def flush_flag() -> None:
        nonlocal flags, bit, pending
        out.append(flags)
        out.extend(pending)
        pending = bytearray()
        flags = 0
        bit = 0

    while i < n:
        best_len = 0
        best_disp = 0
        if i + 3 <= n:
            key = data[i:i + 3]
            j = head.get(key, -1)
            steps = 0
            while j >= 0 and steps < MAX_STEPS:
                if i - j > MAX_DISP:
                    break
                length = 0
                limit = min(MAX_LEN, n - i)
                while length < limit and data[j + length] == data[i + length]:
                    length += 1
                if length > best_len:
                    best_len = length
                    best_disp = i - j
                    if length == limit:
                        break
                j = prev[j]
                steps += 1

        if best_len >= 3:
            code = ((best_len - 3) << 12) | (best_disp - 1)
            pending.append((code >> 8) & 0xFF)
            pending.append(code & 0xFF)
            flags |= 0x80 >> bit
            # register the skipped positions in the chain
            for k in range(i, i + best_len):
                if k + 3 <= n:
                    key = data[k:k + 3]
                    prev[k] = head.get(key, -1)
                    head[key] = k
            i += best_len
        else:
            pending.append(data[i])
            if i + 3 <= n:
                key = data[i:i + 3]
                prev[i] = head.get(key, -1)
                head[key] = i
            i += 1

        bit += 1
        if bit == 8:
            flush_flag()

    if bit:
        flush_flag()
    return bytes(out)
