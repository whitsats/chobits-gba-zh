#!/usr/bin/env python3
"""Audit the ten ending gates against the original ROM bytecode.

Two independent checks:

1. Comparison opcodes.  The VM opcode table at 0x93690 maps indices 0x24-0x27 to
   Thumb handlers.  Disassemble each handler and require the terminal compare:
     0x24 cmp/bne  -> "=="      0x25 cmp/beq -> "!="
     0x26 cmp/bge  -> "<"       0x27 cmp/ble -> ">"
   0x28/0x29 are not comparison handlers (both point at the default stub), so a
   ">=" or "<=" can only have been invented by a decoder.

2. Ending conditions.  Walk the `ending` function's raw instruction stream,
   rebuild the symbolic stack, and collect every comparison with the field it
   reads (GetChiTrust/GetChiIntelligence/GetChiEmotion/GetEventFlag) and the
   constant it compares against.  Compare that set with the leaves of the
   decoded trees in port/data/event_vm.json.

Only the ROM and the committed data files are read; nothing is regenerated.
"""

from __future__ import annotations

import json
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ROM = ROOT / "0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba"
DISASM = ROOT / "port/data/event_script_disasm.json"
VM = ROOT / "port/data/event_vm.json"
OPCODE_TABLE = 0x93690
ROM_BASE = 0x08000000

GETTERS = {
    "GetChiTrust": "trust",
    "GetChiIntelligence": "intelligence",
    "GetChiEmotion": "affection",
    "GetEventFlag": "flag",
}
CMP_OPS = {0x24: "==", 0x25: "!=", 0x26: "<", 0x27: ">"}
EXPECTED_TERMINAL = {0x24: "bne", 0x25: None, 0x26: "bge", 0x27: "ble"}
# 0x25 ("!=") is branchless: eor, rsb, orr, lsr #31 produce 0/1.


def thumb_handlers(rom: bytes) -> dict[int, list[tuple[int, str, str]]]:
    try:
        import capstone
    except ImportError as exc:  # pragma: no cover - environment guard
        raise SystemExit(f"capstone is required for the handler audit: {exc}")
    md = capstone.Cs(capstone.CS_ARCH_ARM, capstone.CS_MODE_THUMB)
    out: dict[int, list[tuple[int, str, str]]] = {}
    for op in CMP_OPS:
        ptr = struct.unpack_from("<I", rom, OPCODE_TABLE + op * 4)[0] & ~1
        off = ptr - ROM_BASE
        body = list(md.disasm(rom[off:off + 0xA0], ptr))
        out[op] = [(ins.address, ins.mnemonic, ins.op_str) for ins in body]
    return out


def audit_handlers(rom: bytes) -> list[str]:
    problems: list[str] = []
    handlers = thumb_handlers(rom)
    for op, expected in EXPECTED_TERMINAL.items():
        body = handlers[op]
        ptr = struct.unpack_from("<I", rom, OPCODE_TABLE + op * 4)[0]
        if expected is None:
            mnemonics = [row[1] for row in body]
            ok = "eors" in mnemonics and any(
                row[1] == "lsrs" and row[2].endswith("#0x1f") for row in body)
            print(f"  opcode 0x{op:02x} -> handler 0x{ptr:08x}: "
                  f"branchless xor/normalize => {CMP_OPS[op]}" if ok else
                  f"  opcode 0x{op:02x} -> handler 0x{ptr:08x}: UNEXPECTED body")
            if not ok:
                problems.append(f"0x{op:02x} handler is not the branchless != sequence")
            continue
        cmp_index = next((i for i, row in enumerate(body) if row[1] == "cmp"), None)
        if cmp_index is None:
            problems.append(f"0x{op:02x} handler has no cmp")
            continue
        branch = body[cmp_index + 1] if cmp_index + 1 < len(body) else None
        if branch is None or branch[1] != expected:
            problems.append(
                f"0x{op:02x} handler branch {branch[1] if branch else '?'} != {expected}")
        print(f"  opcode 0x{op:02x} -> handler 0x{ptr:08x}: "
              f"cmp/{branch[1] if branch else '?'} => {CMP_OPS[op]}")
    for op in (0x28, 0x29):
        ptr = struct.unpack_from("<I", rom, OPCODE_TABLE + op * 4)[0] & ~1
        stub = struct.unpack_from("<I", rom, OPCODE_TABLE + 0x29 * 4)[0] & ~1
        print(f"  opcode 0x{op:02x} -> 0x{ptr:08x} "
              f"(default stub: {'yes' if ptr == stub else 'NO'})")
        if not op == 0x28:
            continue
        if ptr != stub:
            problems.append(f"0x{op:02x} is not the default stub; re-check its meaning")
    return problems


def raw_comparisons(disasm: dict) -> list[dict]:
    fn = disasm["functions"]["ending"]
    out: list[dict] = []
    for block in fn["blocks"]:
        stack: list[tuple[str, object]] = []
        calls = {c["addr"]: c for c in block["calls"]}
        for ins in block["instructions"]:
            op = ins["op"]
            if op == 0x06:
                stack.append(("const", ins["operand"]))
            elif op in (0x02, 0x03, 0x04, 0x05):
                stack.append(("arg", ins["operand"]))
            elif op == 0x36:
                call = calls.get(ins["addr"])
                name = call["name"] if call else None
                field = GETTERS.get(name)
                if field == "flag":
                    flag = next((v for k, v in reversed(stack) if k == "const"), None)
                    stack.append(("flag", flag))
                elif field:
                    stack.append(("stat", field))
                elif stack:
                    stack.pop()
            elif op in CMP_OPS:
                right = stack.pop() if stack else None
                left = stack.pop() if stack else None
                out.append({
                    "addr": ins["addr"],
                    "opcode": op,
                    "op": CMP_OPS[op],
                    "left": left,
                    "right": right,
                    "block": block["start"],
                })
                stack.append(("bool", None))
            elif op in (0x1C, 0x1D):
                if stack:
                    stack.pop()
                if stack:
                    stack.pop()
                stack.append(("bool", None))
            elif op in (0x30, 0x31, 0x32):
                stack = []
    return out


def condition_leaves(node, out: list) -> None:
    if not isinstance(node, dict):
        return
    kind = node.get("kind")
    if kind == "cmp":
        def side(value):
            if not isinstance(value, dict):
                return ("?", value)
            if value.get("kind") == "stat":
                return ("stat", value.get("value"))
            if value.get("kind") == "flag":
                return ("flag", int(value.get("value", 0)))
            if value.get("kind") == "const":
                return ("const", int(value.get("value", 0)))
            return (value.get("kind"), value.get("value"))

        out.append((side(node.get("left")), node.get("op"), side(node.get("right"))))
    elif kind == "bool":
        condition_leaves(node.get("left"), out)
        condition_leaves(node.get("right"), out)
    elif kind == "not":
        condition_leaves(node.get("expr"), out)


def describe(leaf) -> str:
    left, op, right = leaf
    def side(value):
        kind, payload = value
        if kind == "stat":
            return str(payload)
        if kind == "flag":
            return f"flag[{payload}]"
        return str(payload)
    return f"{side(left)} {op} {side(right)}"


def main() -> int:
    if not ROM.exists():
        raise SystemExit(f"ROM not found: {ROM}")
    rom = ROM.read_bytes()
    disasm = json.loads(DISASM.read_text(encoding="utf-8"))
    vm = json.loads(VM.read_text(encoding="utf-8"))

    print("== comparison handlers")
    problems = audit_handlers(rom)

    raw = raw_comparisons(disasm)
    print(f"\n== raw comparisons in the ending function: {len(raw)}")
    opcodes = sorted({row["opcode"] for row in raw})
    print("   opcodes used: " + ", ".join(f"0x{op:02x}({CMP_OPS[op]})" for op in opcodes))
    if set(opcodes) - set(CMP_OPS):
        problems.append(f"unexpected comparison opcodes: {opcodes}")

    raw_set = {
        (row["left"], row["op"], row["right"]): row
        for row in raw
    }
    leaves: set = set()
    per_ending: dict[int, list] = {}
    for ending in vm["endings"]:
        found: list = []
        for condition in ending["conditions"]:
            condition_leaves(condition, found)
        per_ending[ending["number"]] = found
        leaves.update(found)

    missing_in_raw = leaves - set(raw_set)
    missing_in_tree = set(raw_set) - leaves
    for leaf in sorted(missing_in_raw, key=describe):
        problems.append(f"decoded condition not present in raw bytecode: {describe(leaf)}")
    for leaf in sorted(missing_in_tree, key=describe):
        problems.append(f"raw comparison missing from every decoded gate: {describe(leaf)}")

    print("\n== per-ending gate leaves")
    for number in range(1, 11):
        rows = sorted({row for row in per_ending.get(number, [])}, key=describe)
        print(f"END{number}:")
        for row in rows:
            raw_row = raw_set.get(row)
            where = (f"0x{raw_row['addr']:05x}/opcode 0x{raw_row['opcode']:02x}"
                     if raw_row else "NO RAW MATCH")
            print(f"  {describe(row):<40} {where}")

    if problems:
        print("\nENDING_THRESHOLDS_FAILED")
        for problem in problems:
            print(" - " + problem)
        return 1
    print("\nENDING_THRESHOLDS_OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
