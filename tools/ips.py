"""Create and apply IPS patches.

usage:
  python -B tools/ips.py make  <original> <modified> <patch.ips>
  python -B tools/ips.py apply <original> <patch.ips>  <output>
"""
from __future__ import annotations

import sys
from pathlib import Path

MAX_RECORD = 0xFFFF
MERGE_GAP = 8          # merge runs separated by up to this many unchanged bytes


def make(original: bytes, modified: bytes) -> bytes:
    if len(original) != len(modified):
        raise SystemExit("IPS cannot change the file size")
    runs: list[tuple[int, bytes]] = []
    i, n = 0, len(original)
    while i < n:
        if original[i] == modified[i]:
            i += 1
            continue
        start = i
        i += 1
        while i < n:
            if original[i] != modified[i]:
                i += 1
                continue
            # look ahead: keep merging when the unchanged gap is short
            j = i
            while j < n and original[j] == modified[j] and j - i <= MERGE_GAP:
                j += 1
            if j < n and original[j] != modified[j] and j - i <= MERGE_GAP:
                i = j + 1
                continue
            break
        runs.append((start, modified[start:i]))

    out = bytearray(b"PATCH")
    for start, data in runs:
        if start > 0xFFFFFF:
            raise SystemExit(f"offset {start:#x} does not fit IPS")
        for k in range(0, len(data), MAX_RECORD):
            chunk = data[k:k + MAX_RECORD]
            off = start + k
            out += off.to_bytes(3, "big") + len(chunk).to_bytes(2, "big") + chunk
    out += b"EOF"
    return bytes(out)


def apply(original: bytes, patch: bytes) -> bytes:
    if patch[:5] != b"PATCH":
        raise SystemExit("not an IPS patch")
    out = bytearray(original)
    i = 5
    while True:
        if patch[i:i + 3] == b"EOF":
            break
        off = int.from_bytes(patch[i:i + 3], "big")
        size = int.from_bytes(patch[i + 3:i + 5], "big")
        data = patch[i + 5:i + 5 + size]
        i += 5 + size
        if size == 0:                      # RLE record
            count = int.from_bytes(patch[i:i + 2], "big")
            value = patch[i + 2]
            i += 3
            out[off:off + count] = bytes([value]) * count
            continue
        out[off:off + size] = data
    return bytes(out)


def main() -> None:
    if len(sys.argv) < 3:
        raise SystemExit(__doc__)
    cmd = sys.argv[1]
    if cmd == "make":
        original = Path(sys.argv[2]).read_bytes()
        modified = Path(sys.argv[3]).read_bytes()
        out = Path(sys.argv[4])
        patch = make(original, modified)
        out.write_bytes(patch)
        print(f"wrote {out} ({len(patch)} bytes)")
    elif cmd == "apply":
        src, patch, out = Path(sys.argv[2]), Path(sys.argv[3]), Path(sys.argv[4])
        data = apply(src.read_bytes(), patch.read_bytes())
        out.write_bytes(data)
        print(f"wrote {out} ({len(data)} bytes)")
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main()
