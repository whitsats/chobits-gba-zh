#!/usr/bin/env python3
"""Decode the Chobits event-script VM from the real ROM.

Evidence chain
--------------
0x800264c  initialises the VM context (0x03000578) with
           script base 0x086fffdc, symbol table 0x0804d140, text table 0x08084e74.
0x8003dc4  is the interpreter loop.  It reads one byte from
           [ctx+0x2e88] + [ctx+0x2e74], masks it with 0x7f, indexes the
           128-entry table at 0x08093690, and calls the handler.
0x08093690 is the opcode -> handler table (verified by reading the ROM).
0x0804d140 is the symbol table.  A record is <IHHII>; its first field is a
           bytecode offset, not a CPU address.
0x086fffdc is the bytecode base (ROM file offset 0x6fffdc).

`0x36 <u16>` is the VM call opcode.  Its operand is a symbol index; the
handler loads record (index+1), copies the descriptor, and the VM continues
at that record's bytecode entry.  This is what makes Event*/day*/SelectDay*/
ending VM functions rather than a second native path.  Calls such as
AddMoney, AddChiTrust, Print, PlayMusic, DrawFace, and Select are reached
through this opcode; their arguments are the values pushed immediately
before the call.

The decoder keeps unknown opcodes explicit: an opcode whose operand width
has not been established stops the block and is recorded with an address and
a reason.  No event, choice, stat, resource, or ending is invented.

Usage:
    python -B tools/port/disasm_event_vm.py
    python -B tools/port/disasm_event_vm.py --verify
"""
from __future__ import annotations

import argparse
import json
import re
import struct
import sys
from collections import deque
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ROM = ROOT / "0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba"
OUT = ROOT / "port" / "data" / "event_script_disasm.json"

BYTECODE_BASE = 0x6FFFDC  # ROM file offset; CPU 0x086FFFDC
SYMBOL_TABLE = 0x4D140
SYMBOL_COUNT = 460
OPCODE_TABLE = 0x93690
TEXT_TABLE = 0x84E74
TEXT_COUNT = 9109
VM_INIT = 0x800264C
VM_LOOP = 0x8003DC4
VM_CTX = 0x03000578
CURSOR_OFFSET = 0x2E74
SCRIPT_OFFSET = 0x2E88
SYMBOL_OFFSET = 0x2E8C

# Operand width in bytes.  These were read from the handlers themselves:
# 0x01/0x06/0x08/0x36 read two bytes, 0x02..0x05 and 0x09..0x0c read one,
# 0x30/0x31/0x32 read a 24-bit target.  All other listed opcodes operate on
# the VM data stack and consume no inline bytes.
OP_LEN: dict[int, int] = {
    0x00: 0, 0x01: 2, 0x02: 1, 0x03: 1, 0x04: 1, 0x05: 1,
    0x06: 2, 0x07: 0, 0x08: 2, 0x09: 1, 0x0A: 1, 0x0B: 1, 0x0C: 1,
    0x0D: 0, 0x0E: 0, 0x0F: 0,
    0x10: 0, 0x11: 0, 0x12: 0, 0x13: 0, 0x14: 0, 0x15: 0,
    0x16: 0, 0x17: 0, 0x18: 0, 0x19: 0, 0x1A: 0, 0x1B: 0,
    0x1C: 0, 0x1D: 0, 0x1E: 0, 0x1F: 0,
    0x20: 0, 0x21: 0, 0x22: 0, 0x23: 0,
    0x24: 0, 0x25: 0, 0x26: 0, 0x27: 0,
    0x28: 0, 0x29: 0, 0x2A: 0, 0x2B: 0, 0x2C: 0, 0x2D: 0, 0x2E: 0, 0x2F: 0,
    0x30: 3, 0x31: 3, 0x32: 3, 0x33: 0, 0x34: 0, 0x35: 0,
    0x36: 2, 0x37: 0, 0x38: 0, 0x39: 0, 0x3A: 0, 0x3B: 0,
    0x3C: 0, 0x3D: 0, 0x3E: 0, 0x3F: 0,
    0x40: 0, 0x41: 0, 0x42: 0, 0x43: 0, 0x44: 0, 0x45: 0, 0x46: 0, 0x47: 0,
    0x48: 0, 0x49: 0, 0x4A: 0, 0x4B: 0, 0x4C: 0, 0x4D: 0, 0x4E: 0, 0x4F: 0,
    0x50: 0, 0x51: 0, 0x52: 0, 0x53: 0, 0x54: 0, 0x55: 0, 0x56: 0, 0x57: 0,
    0x58: 0, 0x59: 0, 0x5A: 0, 0x5B: 0, 0x5C: 0, 0x5D: 0, 0x5E: 0, 0x5F: 0,
    0x60: 0, 0x61: 0, 0x62: 0, 0x63: 0, 0x64: 0, 0x65: 0, 0x66: 0, 0x67: 0,
    0x68: 0, 0x69: 0, 0x6A: 0, 0x6B: 0, 0x6C: 0, 0x6D: 0, 0x6E: 0, 0x6F: 0,
    0x70: 0, 0x71: 0, 0x72: 0, 0x73: 0, 0x74: 0, 0x75: 0, 0x76: 0, 0x77: 0,
    0x78: 0, 0x79: 0, 0x7A: 0, 0x7B: 0, 0x7C: 0, 0x7D: 0, 0x7E: 0, 0x7F: 0,
}

OPCODE_INFO: dict[int, tuple[str, str]] = {
    0x00: ("nop", "no-op / padding"),
    0x01: ("load_global", "push 16-bit global slot"),
    0x02: ("load_arg0", "push argument/register byte"),
    0x03: ("load_arg1", "push argument/register byte"),
    0x04: ("load_arg2", "push argument/register byte"),
    0x05: ("load_arg3", "push argument/register byte"),
    0x06: ("push", "push 16-bit immediate"),
    0x07: ("nop", "no-op"),
    0x08: ("set_global_bit", "set/clear 16-bit global bit from stack value"),
    0x09: ("restore_slot0", "restore saved slot 0 (1-byte selector)"),
    0x0A: ("restore_slot1", "restore saved slot 1 (1-byte selector)"),
    0x0B: ("restore_slot2", "restore saved slot 2 (1-byte selector)"),
    0x0C: ("restore_slot3", "restore saved slot 3 (1-byte selector)"),
    0x1C: ("logical_and", "combine two stack booleans with AND"),
    0x1D: ("logical_or", "combine two stack booleans with OR"),
    0x24: ("cmp_eq", "pop two, push equality"),
    0x25: ("cmp_ne", "pop two, push inequality"),
    0x26: ("cmp_lt", "pop two, push less-than"),
    0x27: ("cmp_gt", "pop two, push greater-than (handler 0x6b00: cmp/ble)"),
    0x30: ("jump_if_zero", "3-byte target"),
    0x31: ("jump_if_nonzero", "3-byte target"),
    0x32: ("jump", "3-byte target; also function entry header"),
    0x36: ("call", "call symbol index (record index = operand + 1)"),
    0x37: ("enter", "enter VM frame"),
    0x38: ("return_value", "return top of stack"),
    0x39: ("return", "return from VM function"),
    0x3A: ("save_frame", "save VM frame/context"),
    0x3B: ("restore_frame", "restore VM frame/context"),
    0x6C: ("end_frame", "frame/epilogue helper"),
    0x6E: ("binary_op", "pop operator id and apply binary operation"),
}

# These five scripts are the authoritative day/route layer.  Every one has a
# 0x32 entry header pointing at its VM body.
DAY_NAMES = [f"day{i:02d}" for i in range(1, 16)]
SELECT_NAMES = [f"SelectDay{i:02d}" for i in range(1, 16)]
ENDING_NAMES = ["ending"]
# The ten AddChiParam helpers are native-looking VM bodies (0x32 headers) that
# are never called as Event functions, but whose exact helper calls define the
# cosmetic reaction sequence.  Decode them explicitly instead of treating the
# call sites as opaque effects.
CHI_HELPER_NAMES = [
    "AddChiParam0", "AddChiParam1", "AddChiParam2", "AddChiParam3",
    "AddChiParamDown", "AddChiParamData0", "AddChiParamData1",
    "AddChiParamData2", "AddChiParamData3", "AddChiParamDataDown",
]
TARGET_EVENT_RE = re.compile(r"^Event\d{3}$")
# Some day functions call VM scenes outside the Event000..Event087 range:
# the five EventOmeza scenes, the Smo dance scenes, Event042_2/Event313_CHI,
# and the local Morning/Noon/Evening subroutines of day08.  They are real
# 0x32 VM functions and are needed to compile the day flow, so decode them
# alongside the numbered events.  `events` in the output still means the
# numbered Event000..Event087 set; these extras live in `functions`.
EXTRA_VM_RE = re.compile(r"^(Event[A-Za-z0-9_]+|Smo\d{2}|Morning|Noon|Evening)$")

PRINT_NAMES = {"Print", "PrintNoWait", "TextOut", "TextOutWait"}
GETTERS = {"GetEventFlag", "GetChiTrust", "GetChiIntelligence", "GetChiEmotion",
           "GetMoney", "GetChiParamSame", "GetChiMostParam"}
STAT_EFFECTS = {
    "AddChiIntelligence": ("intelligence", 1),
    "AddChiTrust": ("trust", 1),
    "AddChiEmotion": ("affection", 1),
    "AddChiIntelligence2": ("intelligence", 1),
    "AddChiTrust2": ("trust", 1),
    "AddChiEmotion2": ("affection", 1),
}
RESOURCE_CALLS = {
    "PlayMusic": ("bgm", "B{:02d}"),
    "PlaySound": ("se", "S{:02d}"),
    "PlayVoice": ("voice", "V{:02d}"),
}


def u16(rom: bytes, off: int) -> int:
    return struct.unpack_from("<H", rom, off)[0]


def u24(rom: bytes, off: int) -> int:
    return rom[off] | (rom[off + 1] << 8) | (rom[off + 2] << 16)


def cstr(rom: bytes, addr: int) -> str | None:
    off = addr - 0x08000000
    if not (0 <= off < len(rom)):
        return None
    end = rom.find(b"\0", off, off + 80)
    if end < 0:
        return None
    raw = rom[off:end]
    try:
        return raw.decode("ascii")
    except UnicodeDecodeError:
        return None


def load_symbols(rom: bytes) -> list[dict]:
    rows = []
    for i in range(SYMBOL_COUNT):
        ident, flags, argc, p1, p2 = struct.unpack_from("<IHHII", rom, SYMBOL_TABLE + i * 16)
        rows.append({
            "index": i,
            "ident": ident,
            "flags": flags,
            "argc": argc,
            "p1": p1,
            "name": cstr(rom, p2) or "",
        })
    return rows


def load_opcode_table(rom: bytes) -> list[int]:
    return [struct.unpack_from("<I", rom, OPCODE_TABLE + i * 4)[0] & ~1 for i in range(128)]


def decode_block(rom: bytes, start: int, limit: int, symbols: list[dict]) -> dict:
    """Decode a straight-line VM block starting at `start`."""
    p = start
    instructions: list[dict] = []
    calls: list[dict] = []
    branches: list[dict] = []
    pending: list[dict] = []
    symbolic: list[dict] = []
    unknown: dict | None = None
    while p < limit:
        op = rom[BYTECODE_BASE + p]
        if op == 0xFF:
            instructions.append({"addr": p, "op": op, "mnemonic": "end_script", "operand": None, "bytes": ""})
            break
        width = OP_LEN.get(op)
        if width is None:
            unknown = {
                "addr": p,
                "op": op,
                "reason": "opcode has no established operand width; stopped before guessing",
            }
            instructions.append({"addr": p, "op": op, "mnemonic": "unknown", "operand": None, "bytes": ""})
            break
        operand = None
        raw = rom[BYTECODE_BASE + p + 1: BYTECODE_BASE + p + 1 + width]
        if width == 1:
            operand = raw[0]
        elif width == 2:
            operand = u16(rom, BYTECODE_BASE + p + 1)
        elif width == 3:
            operand = u24(rom, BYTECODE_BASE + p + 1)
        mnemonic, meaning = OPCODE_INFO.get(op, ("op_" + f"{op:02x}", "handler-backed opcode; stack effect not yet named"))
        ins = {
            "addr": p,
            "op": op,
            "mnemonic": mnemonic,
            "operand": operand,
            "operand_hex": f"0x{operand:0{width * 2}x}" if operand is not None else None,
            "bytes": raw.hex(),
        }
        instructions.append(ins)

        if op == 0x06:
            pending.append({"kind": "const", "value": operand, "addr": p})
            symbolic.append({"kind": "const", "value": operand})
        elif op == 0x01:
            pending.append({"kind": "global", "value": operand, "addr": p})
            symbolic.append({"kind": "global", "value": operand})
        elif op in (0x02, 0x03, 0x04, 0x05):
            pending.append({"kind": f"arg{op - 2}", "value": operand, "addr": p})
            symbolic.append({"kind": f"arg{op - 2}", "value": operand})
        elif op in (0x24, 0x25, 0x26, 0x27):
            right = symbolic.pop() if symbolic else None
            left = symbolic.pop() if symbolic else None
            names = {0x24: "==", 0x25: "!=", 0x26: "<", 0x27: ">"}
            if left is not None and right is not None:
                symbolic.append({"kind": "cmp", "op": names[op], "left": left, "right": right, "addr": p})
            pending = []
        elif op in (0x1C, 0x1D):
            right = symbolic.pop() if symbolic else None
            left = symbolic.pop() if symbolic else None
            if left is not None and right is not None:
                symbolic.append({"kind": "bool", "op": "and" if op == 0x1C else "or",
                                 "left": left, "right": right, "addr": p})
            pending = []
        elif op in (0x30, 0x31):
            cond = symbolic.pop() if symbolic else None
            branches.append({
                "addr": p,
                "op": mnemonic,
                "target": operand,
                "condition": cond,
                "condition_kind": "jump_if_zero" if op == 0x30 else "jump_if_nonzero",
            })
            pending = []
            symbolic = []
            p += 1 + width
            break
        elif op == 0x32:
            branches.append({"addr": p, "op": "jump", "target": operand, "condition": None})
            pending = []
            symbolic = []
            p += 1 + width
            break
        elif op == 0x36:
            index = int(operand) + 1
            name = symbols[index]["name"] if 0 <= index < len(symbols) else "?invalid_symbol?"
            call = {
                "addr": p,
                "symbol_index": index,
                "name": name,
                "args": list(pending),
            }
            calls.append(call)
            # Calls consume their arguments from the VM stack.  Keeping them
            # would pollute later comparisons in the same block.
            for _ in pending:
                if symbolic:
                    symbolic.pop()
            # Getters leave a value on the stack; ordinary calls do not.
            if name in GETTERS:
                if name == "GetEventFlag":
                    flag = next((a["value"] for a in reversed(pending) if a["kind"] == "const"), None)
                    symbolic.append({"kind": "flag", "value": flag, "addr": p})
                elif name == "GetChiTrust":
                    symbolic.append({"kind": "stat", "value": "trust", "addr": p})
                elif name == "GetChiIntelligence":
                    symbolic.append({"kind": "stat", "value": "intelligence", "addr": p})
                elif name == "GetChiEmotion":
                    symbolic.append({"kind": "stat", "value": "affection", "addr": p})
                elif name == "GetMoney":
                    symbolic.append({"kind": "stat", "value": "money", "addr": p})
                else:
                    symbolic.append({"kind": "value", "value": name, "addr": p})
            pending = []
        p += 1 + width
        if op == 0x39:
            break
        if p - start > 20000:
            unknown = {"addr": p, "op": op, "reason": "block length guard exceeded"}
            break
    return {
        "start": start,
        "end": p,
        "instructions": instructions,
        "calls": calls,
        "branches": branches,
        "unknown": unknown,
        "terminal": rom[BYTECODE_BASE + p - 1] if p > start else None,
    }


def decode_function(rom: bytes, symbols: list[dict], symbol_index: int,
                    code_end: int) -> dict:
    sym = symbols[symbol_index]
    entry = sym["ident"]
    # A function body may live past the next public symbol (day08's body is
    # after Morning/Noon/Night).  Use the first symbol start after the body,
    # which keeps its private blocks but not the next top-level function.
    if 0 <= entry < len(rom) - BYTECODE_BASE and rom[BYTECODE_BASE + entry] == 0x32:
        body_hint = u24(rom, BYTECODE_BASE + entry + 1)
        later = [s["ident"] for s in symbols if s["ident"] > body_hint]
        if later:
            code_end = min(later)
    if not (0 <= entry < code_end):
        return {
            "name": sym["name"], "symbol_index": symbol_index,
            "entry": entry, "body": None, "kind": "out_of_range",
            "blocks": [], "calls": [], "unknown": {"addr": entry, "reason": "entry outside bytecode range"},
        }
    first = rom[BYTECODE_BASE + entry]
    if first != 0x32:
        return {
            "name": sym["name"], "symbol_index": symbol_index,
            "entry": entry, "body": None, "kind": "non_vm_entry",
            "blocks": [], "calls": [],
            "unknown": {"addr": entry, "op": first,
                        "reason": "symbol entry is not a 0x32 VM header"},
        }
    body = u24(rom, BYTECODE_BASE + entry + 1)
    work = deque([body])
    seen: set[int] = set()
    covered: list[tuple[int, int]] = []
    blocks: list[dict] = []

    def is_covered(addr: int) -> bool:
        return any(lo <= addr < hi for lo, hi in covered)

    while work:
        start = work.popleft()
        if start in seen or not (0 <= start < code_end) or is_covered(start):
            continue
        seen.add(start)
        block = decode_block(rom, start, code_end, symbols)
        blocks.append(block)
        covered.append((block["start"], block["end"]))
        for branch in block["branches"]:
            target = branch.get("target")
            if isinstance(target, int) and 0 <= target < code_end and target not in seen:
                work.append(target)
            # Conditional branch falls through to the next instruction.
            if branch["op"] != "jump" and block["end"] < code_end:
                work.append(block["end"])
        if len(blocks) > 4096:
            break
    blocks.sort(key=lambda b: b["start"])
    # Trim overlaps: a branch target may start inside a larger fallthrough
    # block.  The later start owns the overlapping instructions.
    for i, block in enumerate(blocks):
        stop = blocks[i + 1]["start"] if i + 1 < len(blocks) else block["end"]
        if stop < block["end"]:
            block["instructions"] = [ins for ins in block["instructions"] if ins["addr"] < stop]
            block["calls"] = [call for call in block["calls"] if call["addr"] < stop]
            block["branches"] = [branch for branch in block["branches"] if branch["addr"] < stop]
            block["end"] = stop
    calls = [call for block in blocks for call in block["calls"]]
    return {
        "name": sym["name"],
        "symbol_index": symbol_index,
        "entry": entry,
        "body": body,
        "kind": "vm",
        "blocks": blocks,
        "calls": calls,
        "unknown": next((b["unknown"] for b in blocks if b["unknown"]), None),
    }


def _value(expr: dict | None) -> dict | None:
    if not expr:
        return None
    kind = expr.get("kind")
    if kind in ("const", "global", "arg0", "arg1", "arg2", "arg3"):
        return {"kind": kind, "value": expr.get("value")}
    if kind == "stat":
        return {"kind": "stat", "value": expr.get("value")}
    if kind == "flag":
        return {"kind": "flag", "value": expr.get("value")}
    if kind == "cmp":
        return {
            "kind": "cmp",
            "op": expr.get("op"),
            "left": _value(expr.get("left")),
            "right": _value(expr.get("right")),
        }
    if kind == "bool":
        return {
            "kind": "bool",
            "op": expr.get("op"),
            "left": _value(expr.get("left")),
            "right": _value(expr.get("right")),
        }
    if kind == "not":
        return {"kind": "not", "expr": _value(expr.get("expr"))}
    return {"kind": kind, "value": expr.get("value")}


def _const_args(call: dict) -> list[int]:
    return [int(a["value"]) for a in call["args"] if a.get("kind") == "const"]


def _first_const(call: dict) -> int | None:
    vals = _const_args(call)
    return vals[0] if vals else None


def build_summary(fn: dict) -> dict:
    """Turn decoded calls into text ids, effects, and resource triggers."""
    text_ids: list[dict] = []
    effects: list[dict] = []
    resources: dict[str, list[dict]] = {"bgm": [], "se": [], "voice": [], "background": [], "face": [], "cloth": []}
    for call in fn["calls"]:
        name = call["name"]
        args = _const_args(call)
        if name in PRINT_NAMES:
            text_ids.append({"addr": call["addr"], "symbol": name, "text_id": args[-1] if args else None})
        elif name == "AddMoney":
            effects.append({"addr": call["addr"], "kind": "money", "delta": args[0] if args else None, "args": args})
        elif name in STAT_EFFECTS:
            stat, sign = STAT_EFFECTS[name]
            effects.append({"addr": call["addr"], "kind": "stat", "stat": stat,
                            "delta": (args[0] if args else None), "sign": sign, "args": args})
        elif name == "AddMovePoint":
            effects.append({"addr": call["addr"], "kind": "move_point", "delta": args[0] if args else None, "args": args})
        elif name == "SetEventFlag":
            effects.append({"addr": call["addr"], "kind": "flag", "flag": args[0] if args else None,
                            "value": args[1] if len(args) > 1 else None, "args": args})
        elif name == "SetEventPoint":
            effects.append({"addr": call["addr"], "kind": "event_point", "value": args[0] if args else None, "args": args})
        elif name == "AddCloth":
            resources["cloth"].append({"addr": call["addr"], "index": args[0] if args else None, "mode": "add"})
        elif name == "SetCurrentCloth":
            resources["cloth"].append({"addr": call["addr"], "index": args[0] if args else None, "mode": "set"})
        elif name in ("DrawBg", "DrawEventBg", "SetBgPosition"):
            resources["background"].append({"addr": call["addr"], "call": name,
                                            "index": args[0] if args else None})
        elif name == "DrawFace":
            resources["face"].append({"addr": call["addr"], "index": args[0] if args else None})
        elif name in RESOURCE_CALLS:
            kind, fmt = RESOURCE_CALLS[name]
            value = args[-1] if args else None
            resources[kind].append({"addr": call["addr"], "index": value,
                                    "asset": fmt.format(value) if isinstance(value, int) else None})
    return {"text_ids": text_ids, "effects": effects, "resources": resources}


def build_conditions(fn: dict) -> dict:
    """Extract branch and ending conditions with their source addresses."""
    branches = []
    for block in fn["blocks"]:
        for branch in block["branches"]:
            branches.append({
                "block": f"0x{block['start']:05x}",
                "addr": f"0x{branch['addr']:05x}",
                "op": branch["op"],
                "target": f"0x{branch['target']:05x}",
                "condition": _value(branch.get("condition")),
            })
    event_calls = []
    for call in fn["calls"]:
        if TARGET_EVENT_RE.fullmatch(call["name"]) or EXTRA_VM_RE.fullmatch(call["name"]):
            event_calls.append({"addr": f"0x{call['addr']:05x}", "event": call["name"]})
    return {"branches": branches, "event_calls": event_calls}


def _negate(expr: dict | None) -> dict | None:
    if expr is None:
        return None
    return {"kind": "not", "expr": expr}


def _and_all(conds: list[dict | None]) -> dict | None:
    rows = [c for c in conds if c]
    if not rows:
        return None
    out = rows[0]
    for row in rows[1:]:
        out = {"kind": "bool", "op": "and", "left": out, "right": row}
    return out


def _entry_conditions(fn: dict) -> dict[int, dict | None]:
    """Immediate predecessor condition for each block.

    This intentionally does not concatenate every ancestor: nested menus can
    revisit the same block, and a full path would turn a simple "arg1 == 2"
    into an impossible conjunction.  The result is the condition on the edge
    that enters the block; `path_condition` remains available in the raw
    disassembly for callers that want the full tree.
    """
    edges: dict[int, list[dict]] = {}
    blocks = {b["start"]: b for b in fn["blocks"]}
    for block in fn["blocks"]:
        for branch in block["branches"]:
            cond = _value(branch.get("condition"))
            target = branch.get("target")
            if isinstance(target, int) and target in blocks:
                if branch["op"] == "jump":
                    edge = None
                elif branch["op"] == "jump_if_zero":
                    edge = _negate(cond)
                else:
                    edge = cond
                edges.setdefault(target, []).append(edge) if edge is not None else None
            if branch["op"] != "jump" and block["end"] in blocks:
                if branch["op"] == "jump_if_zero":
                    fall_edge = cond
                else:
                    fall_edge = _negate(cond)
                if fall_edge is not None:
                    edges.setdefault(block["end"], []).append(fall_edge)
    out: dict[int, dict | None] = {}
    for start, rows in edges.items():
        # Keep only distinct expressions.
        unique = []
        for row in rows:
            if row not in unique:
                unique.append(row)
        out[start] = unique[0] if len(unique) == 1 else _and_all(unique)
    return out


def _block_paths(fn: dict) -> dict[int, dict | None]:
    """Path condition from the VM body to every reachable block."""
    blocks = {b["start"]: b for b in fn["blocks"]}
    if not blocks or fn.get("body") is None:
        return {}
    paths: dict[int, dict | None] = {fn["body"]: None}
    work = deque([fn["body"]])
    while work:
        start = work.popleft()
        block = blocks.get(start)
        if not block:
            continue
        incoming = paths.get(start)
        for branch in block["branches"]:
            target = branch.get("target")
            if not isinstance(target, int) or target not in blocks:
                continue
            cond = _value(branch.get("condition"))
            if branch["op"] == "jump":
                edge = incoming
            elif branch["op"] == "jump_if_zero":
                edge = _and_all([incoming, _negate(cond)])
            else:
                edge = _and_all([incoming, cond])
            if target not in paths or paths[target] is None:
                paths[target] = edge
                work.append(target)
            # Conditional fallthrough.
            fall = block["end"]
            if branch["op"] != "jump" and fall in blocks:
                if branch["op"] == "jump_if_zero":
                    fall_edge = _and_all([incoming, cond])
                else:
                    fall_edge = _and_all([incoming, _negate(cond)])
                if fall not in paths or paths[fall] is None:
                    paths[fall] = fall_edge
                    work.append(fall)
    return paths


def build_endings(functions: dict[str, dict]) -> list[dict]:
    out: list[dict] = []
    if "ending" not in functions:
        return out
    fn = functions["ending"]
    paths = _block_paths(fn)
    for block in fn["blocks"]:
        local = []
        for branch in block["branches"]:
            if branch.get("condition"):
                local.append(_value(branch["condition"]))
        path_cond = paths.get(block["start"])
        conds = [c for c in [path_cond] + local if c]
        ends = [c for c in block["calls"] if re.fullmatch(r"END(?:10|[1-9])", c["name"])]
        for call in ends:
            number = int(call["name"][3:])
            out.append({
                "id": f"ending{number}",
                "number": number,
                "block": f"0x{block['start']:05x}",
                "call_addr": f"0x{call['addr']:05x}",
                "init_addr": next((f"0x{c['addr']:05x}" for c in block["calls"] if c["name"] == "InitEvent"), None),
                "conditions": conds,
                "condition_text": format_condition(conds),
                "evidence": {
                    "kind": "vm_ending_block",
                    "opcode_call": "0x36",
                    "symbol": call["name"],
                },
            })
    out.sort(key=lambda r: r["number"])
    # Some ENDn calls are reachable through more than one block.  Keep the
    # block with the most concrete conditions, then the lowest address.
    best: dict[int, dict] = {}
    for row in out:
        current = best.get(row["number"])
        if current is None or (len(row["conditions"]), -int(row["block"], 16)) > (
                len(current["conditions"]), -int(current["block"], 16)):
            best[row["number"]] = row
    return [best[n] for n in sorted(best)]


def format_condition(conds: list[dict]) -> str:
    if not conds:
        return "fallback"
    parts = []
    for cond in conds:
        parts.append(_format_expr(cond))
    return " && ".join(parts)


def _format_expr(expr: dict | None) -> str:
    if not expr:
        return "?"
    kind = expr.get("kind")
    if kind == "cmp":
        return f"{_format_expr(expr.get('left'))} {expr.get('op')} {_format_expr(expr.get('right'))}"
    if kind == "bool":
        return f"({_format_expr(expr.get('left'))} {expr.get('op')} {_format_expr(expr.get('right'))})"
    if kind == "not":
        return f"!({_format_expr(expr.get('expr'))})"
    if kind == "stat":
        return str(expr.get("value"))
    if kind == "flag":
        return f"flag[{expr.get('value')}]"
    if kind == "const":
        return str(expr.get("value"))
    if kind == "global":
        return f"global[{expr.get('value')}]"
    if kind in ("arg0", "arg1", "arg2", "arg3"):
        return f"arg{kind[-1]}"
    return str(expr.get("value", kind))


def build_days(functions: dict[str, dict]) -> dict[str, dict]:
    days: dict[str, dict] = {}
    for name in DAY_NAMES:
        fn = functions.get(name)
        if not fn or fn["kind"] != "vm":
            days[name] = {"status": "unknown", "reason": "no 0x32 VM entry"}
            continue
        paths = _entry_conditions(fn)
        events = []
        for call in fn["calls"]:
            if TARGET_EVENT_RE.fullmatch(call["name"]) or EXTRA_VM_RE.fullmatch(call["name"]):
                conds = []
                for block in fn["blocks"]:
                    if block["start"] <= call["addr"] < block["end"]:
                        path_cond = paths.get(block["start"])
                        if path_cond:
                            conds.append(path_cond)
                        for branch in block["branches"]:
                            if branch["addr"] < call["addr"] and branch.get("condition"):
                                conds.append(_value(branch["condition"]))
                        break
                condition = _and_all(conds)
                events.append({
                    "event": call["name"],
                    "addr": f"0x{call['addr']:05x}",
                    "condition": condition,
                    "condition_text": format_condition([condition]) if condition else "unconditional",
                })
        days[name] = {
            "status": "vm_decoded",
            "entry": f"0x{fn['entry']:05x}",
            "body": f"0x{fn['body']:05x}",
            "events": events,
            "calls": [{"addr": f"0x{c['addr']:05x}", "name": c["name"], "args": c["args"]}
                      for c in fn["calls"]
                      if not (TARGET_EVENT_RE.fullmatch(c["name"]) or EXTRA_VM_RE.fullmatch(c["name"]))],
        }
    return days


def build_selects(functions: dict[str, dict]) -> dict[str, dict]:
    selects: dict[str, dict] = {}
    for name in SELECT_NAMES:
        fn = functions.get(name)
        if not fn or fn["kind"] != "vm":
            selects[name] = {"status": "unknown", "reason": "no 0x32 VM entry"}
            continue
        select_call = next((c for c in fn["calls"] if c["name"] == "Select"), None)
        options = _const_args(select_call)[1:] if select_call else []
        paths = _entry_conditions(fn)
        mapping = []
        for call in fn["calls"]:
            if TARGET_EVENT_RE.fullmatch(call["name"]) or EXTRA_VM_RE.fullmatch(call["name"]):
                conds = []
                for block in fn["blocks"]:
                    if block["start"] <= call["addr"] < block["end"]:
                        path_cond = paths.get(block["start"])
                        if path_cond:
                            conds.append(path_cond)
                        for branch in block["branches"]:
                            if branch["addr"] < call["addr"] and branch.get("condition"):
                                conds.append(_value(branch["condition"]))
                        break
                condition = _and_all(conds)
                mapping.append({"event": call["name"], "addr": f"0x{call['addr']:05x}",
                                "condition": condition,
                                "condition_text": format_condition([condition]) if condition else "unconditional"})
        selects[name] = {
            "status": "vm_decoded",
            "entry": f"0x{fn['entry']:05x}",
            "body": f"0x{fn['body']:05x}",
            "select_addr": f"0x{select_call['addr']:05x}" if select_call else None,
            "option_text_ids": options,
            "options": mapping,
        }
    return selects


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--verify", action="store_true")
    args = parser.parse_args()

    rom = ROM.read_bytes()
    if len(rom) != 0x800000:
        raise SystemExit(f"unexpected ROM size: {len(rom)}")
    symbols = load_symbols(rom)
    handlers = load_opcode_table(rom)
    by_name = {s["name"]: s for s in symbols if s["name"]}
    target_names = list(dict.fromkeys(
        [s["name"] for s in symbols
         if TARGET_EVENT_RE.fullmatch(s["name"]) or EXTRA_VM_RE.fullmatch(s["name"])]
        + DAY_NAMES + SELECT_NAMES + ENDING_NAMES
    ))
    # The symbol table is ordered by bytecode offset; a function's code end is
    # the next symbol's entry (or the end of the bytecode area).
    ordered = sorted(symbols, key=lambda s: s["ident"])
    end_by_index = {}
    for i, s in enumerate(ordered):
        end_by_index[s["index"]] = ordered[i + 1]["ident"] if i + 1 < len(ordered) else 0x2F900
    functions: dict[str, dict] = {}
    for name in target_names:
        sym = by_name.get(name)
        if sym is None:
            continue
        fn = decode_function(rom, symbols, sym["index"], end_by_index[sym["index"]])
        summary = build_summary(fn) if fn["kind"] == "vm" else {"text_ids": [], "effects": [], "resources": {}}
        fn.update(summary)
        fn.update(build_conditions(fn))
        functions[name] = fn

    # Some VM events install an R-function continuation with SetRFunc.  The
    # symbol table names those continuation bodies "B" and places their entry
    # four bytes after the owning Event entry; the body ends exactly where the
    # Event body starts.  Export them under a unique name so the event compiler
    # can link the continuation instead of dropping its flags/choices.
    events_by_entry = {fn["entry"]: name for name, fn in functions.items()
                       if TARGET_EVENT_RE.fullmatch(name)}
    for sym in ordered:
        if sym["name"] != "B":
            continue
        owner = events_by_entry.get(sym["ident"] - 4)
        if owner is None or f"{owner}_rfunc" in functions:
            continue
        fn = decode_function(rom, symbols, sym["index"], end_by_index[sym["index"]])
        if fn["kind"] != "vm" or not fn.get("blocks"):
            continue
        body_end = max(int(block["end"]) for block in fn["blocks"])
        if body_end != functions[owner]["body"]:
            continue
        fn["name"] = f"{owner}_rfunc"
        summary = build_summary(fn)
        fn.update(summary)
        fn.update(build_conditions(fn))
        functions[fn["name"]] = fn

    # Decode the ten Chi reaction helper bodies for the data/runtime contract.
    # They are not Event/day entries, so keep them separate from `functions`
    # (which stays the 160 target functions used by the existing verifier).
    chi_reactions: dict[str, dict] = {}
    for name in CHI_HELPER_NAMES:
        sym = by_name.get(name)
        if sym is None:
            continue
        fn = decode_function(rom, symbols, sym["index"], end_by_index[sym["index"]])
        summary = build_summary(fn) if fn["kind"] == "vm" else {"text_ids": [], "effects": [], "resources": {}}
        fn.update(summary)
        chi_reactions[name] = fn

    opcodes = []
    for op in range(128):
        handler = handlers[op]
        mnemonic, meaning = OPCODE_INFO.get(op, (f"op_{op:02x}", "unimplemented/empty handler"))
        opcodes.append({
            "op": op,
            "handler": f"0x{handler:08x}",
            "operand_bytes": OP_LEN.get(op, 0),
            "mnemonic": mnemonic,
            "meaning": meaning,
            "documented": op in OPCODE_INFO,
        })

    events = {name: fn for name, fn in functions.items()
              if TARGET_EVENT_RE.fullmatch(name) and 0 <= int(name[5:]) <= 87}
    days = build_days(functions)
    selects = build_selects(functions)
    endings = build_endings(functions)
    doc = {
        "format": 1,
        "source": {
            "rom": ROM.name,
            "vm_init": f"0x{VM_INIT:08x}",
            "vm_loop": f"0x{VM_LOOP:08x}",
            "opcode_table": f"0x{OPCODE_TABLE:05x}",
            "symbol_table": f"0x{SYMBOL_TABLE:05x}",
            "text_table": f"0x{TEXT_TABLE:05x}",
            "bytecode_base_file": f"0x{BYTECODE_BASE:06x}",
            "bytecode_base_cpu": f"0x{BYTECODE_BASE + 0x08000000:08x}",
            "ctx": f"0x{VM_CTX:08x}",
            "cursor": f"ctx+0x{CURSOR_OFFSET:04x}",
            "script": f"ctx+0x{SCRIPT_OFFSET:04x}",
            "symbol_base": f"ctx+0x{SYMBOL_OFFSET:04x}",
            "note": (
                "0x8003dc4 is the interpreter loop; 0x93690 is its 128-entry handler table. "
                "0x36 is the call opcode (operand+1 indexes the 0x4d140 symbol records). "
                "All Event*/day*/SelectDay*/ending entries are 0x32 VM headers, so these are VM paths, "
                "not a second native function path.  Handler names return through 0x36."
            ),
        },
        "opcode_spec": {
            "dispatch": "0x8003dc4",
            "dispatch_evidence": [
                "0x8003df0: ldr r1,[r7]            ; cursor",
                "0x8003df2: adds r0,r0,r1           ; script + cursor",
                "0x8003df4: ldrb r0,[r0]            ; opcode",
                "0x8003e12: ands r0,#0x7f           ; low 7 bits index",
                "0x8003e18: ldr r0,[table+r0*4]     ; handler",
                "0x8003e1a: bl 0x8042cf4             ; invoke handler",
            ],
            "table": f"0x{OPCODE_TABLE:05x}",
            "opcodes": opcodes,
        },
        "functions": functions,
        "events": events,
        "days": days,
        "selects": selects,
        "endings": endings,
        "chi_reactions": chi_reactions,
        "stats": {
            "target_functions": len(functions),
            "events": len(events),
            "events_expected": 88,
            "events_missing": [f"Event{i:03d}" for i in range(88)
                               if f"Event{i:03d}" not in events],
            "days": len(days),
            "selects": len(selects),
            "endings": len(endings),
            "chi_reactions": len(chi_reactions),
            "chi_reaction_unknowns": sum(1 for f in chi_reactions.values()
                                          if f["kind"] != "vm" or f.get("unknown")),
            "vm_functions": sum(1 for f in functions.values() if f["kind"] == "vm"),
            "unknown_blocks": sum(1 for f in functions.values() if f.get("unknown")),
        },
    }

    if args.verify:
        problems = []
        missing = [f"Event{i:03d}" for i in range(88) if f"Event{i:03d}" not in events]
        if len(events) != 85 or missing != ["Event013", "Event029", "Event058"]:
            problems.append(f"events {len(events)} missing {missing}; ROM lacks Event013/029/058")
        if len(days) != 15:
            problems.append(f"days {len(days)} != 15")
        if len(selects) != 15:
            problems.append(f"selects {len(selects)} != 15")
        if len(endings) != 10:
            problems.append(f"endings {len(endings)} != 10")
        missing_chi = [name for name in CHI_HELPER_NAMES if name not in chi_reactions]
        if missing_chi:
            problems.append(f"Chi helper bodies missing: {missing_chi}")
        for name in CHI_HELPER_NAMES:
            fn = chi_reactions.get(name)
            if fn is None:
                continue
            if fn["kind"] != "vm" or fn.get("unknown"):
                problems.append(f"{name}: helper body is not fully decoded")
        for name, fn in functions.items():
            if fn["kind"] != "vm":
                problems.append(f"{name}: not a 0x32 VM entry")
            elif fn.get("unknown"):
                problems.append(f"{name}: unknown at {fn['unknown'].get('addr')}")
            for block in fn["blocks"]:
                for ins in block["instructions"]:
                    if ins["mnemonic"] == "unknown":
                        problems.append(f"{name}: unknown opcode at 0x{ins['addr']:05x}")
        for day, row in days.items():
            if row.get("status") != "vm_decoded":
                problems.append(f"{day}: not vm_decoded")
        for sel, row in selects.items():
            if row.get("status") != "vm_decoded" or not row.get("option_text_ids"):
                problems.append(f"{sel}: missing VM select options")
        if [e["number"] for e in endings] != list(range(1, 11)):
            problems.append("ending numbers are not 1..10")
        if any(not e["conditions"] for e in endings if e["number"] != 1):
            problems.append("an ending other than the fallback END1 has no condition")
        if problems:
            for problem in problems:
                print("EVENT_VM_PROBLEM", problem, file=sys.stderr)
            return 1
        print("EVENT_VM_OK")
        print(f"events={len(events)} days={len(days)} selects={len(selects)} endings={len(endings)}")
        return 0

    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(doc, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"wrote {OUT} ({OUT.stat().st_size} bytes)")
    print(json.dumps(doc["stats"], ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
