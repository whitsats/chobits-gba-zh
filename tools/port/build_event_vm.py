#!/usr/bin/env python3
"""Build the compact, runtime-facing event VM layer from the VM disassembly.

`event_script_disasm.json` is the audit artifact: every instruction has a ROM
offset.  This file resolves its call arguments against the real text/audio
tables and exposes the event/day/select/ending structure that `build_scenes.py`
embeds in `scenes.json`.

Usage:
    python -B tools/port/build_event_vm.py
    python -B tools/port/build_event_vm.py --verify
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ROM = ROOT / "0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba"
DISASM = ROOT / "port" / "data" / "event_script_disasm.json"
CORPUS = ROOT / "port" / "data" / "script_corpus.json"
AUDIO = ROOT / "port" / "data" / "audio_manifest.json"
OUT = ROOT / "port" / "data" / "event_vm.json"

PRINT_NAMES = {"Print", "PrintNoWait", "TextOut", "TextOutWait"}
CHI_STAT = {0: "intelligence", 1: "trust", 2: "affection"}
# The ROM SE name table at 0x92f08 jumps S09_Pause -> S11_Param_Up; no S10
# symbol or capture exists.  AddChiParam bodies still call PlaySound(10), so
# record it as ROM-absent instead of pretending an asset is missing.
ROM_ABSENT_SE = {"S10"}
CHI_REACTION_REASON = (
    "AddChiParam* is a cosmetic Chi reaction: the decoded helper body emits "
    "PlaySound/GetCurrentCloth/DrawChi/DrawChiWindow/Print in body order; "
    "it does not read or write the global-41 stat slots. The preceding "
    "AddParam(channel, value) is the actual stat delta."
)


def signed16(value: int | None) -> int | None:
    if not isinstance(value, int):
        return None
    return value - 0x10000 if value >= 0x8000 else value
# 0x93074 is the engine sound table used by the sound wrappers.  Each 12-byte
# record is {name_ptr, data_ptr, kind}; names are B01_BGM01, S06_Cancel, ...
SOUND_TABLE = 0x93074
SOUND_RECORD = 12
# 0x9103c is the unified 16-byte-per-entry graphics table {map, tiles, pal, name_ptr}.
# DrawBg(idx) accesses entry 32 + idx (0x9123c..); DrawEventBg(idx) accesses 64 + idx (0x9143c..).
GRAPHICS_TABLE = 0x9103C
GRAPHICS_RECORD = 16
GRAPHICS_COUNT = 256
DRAW_BG_BASE = 32
DRAW_EVENT_BG_BASE = 64
# 0x92a68: 18 five-word KAO records; word 4 is the `KAO_*_aob` name.
# DrawFace(index) uses index = (character << 4) | expression_frame.
FACE_TABLE = 0x92A68
FACE_RECORD = 20
# 0x925a0: 18 sixty-byte clothing records; the first word is `BU_*_aob`.
# AddCloth/SetCurrentCloth(index) addresses this table directly.
CLOTH_TABLE = 0x925A0
CLOTH_RECORD = 0x3C
ASSETS_DIR = ROOT / "port" / "assets"


def _const(args: list[dict]) -> list[int]:
    return [int(a["value"]) for a in args if a.get("kind") == "const"]


def _call_sort(calls: list[dict]) -> list[dict]:
    seen = set()
    rows = []
    for call in sorted(calls, key=lambda c: c["addr"]):
        key = (call["addr"], call["name"])
        if key in seen:
            continue
        seen.add(key)
        rows.append(call)
    return rows


def build_chi_events(definition: dict, corpus: dict,
                     audio_ids: dict[str, set[str]]) -> list[dict]:
    """Turn one decoded AddChiParam helper body into ordered runtime events.

    The helper bodies are small VM functions.  Keeping their call order and
    constants is what makes the reaction executable rather than a cosmetic
    label: PlaySound -> (GetCurrentCloth) -> DrawChi -> DrawChiWindow -> Print
    -> (GetCurrentCloth) -> DrawChi.  Unresolved asset ids stay explicit; they
    are never silently replaced with a guessed sprite/sound.
    """
    events: list[dict] = []
    for call in _call_sort(definition.get("calls", [])):
        name = str(call.get("name", ""))
        args = _const(call.get("args", []))
        if name == "PlaySound":
            value = args[-1] if args else None
            asset = f"S{value:02d}" if isinstance(value, int) else None
            available = bool(asset and asset in audio_ids.get("se", set()))
            rom_absent = bool(asset in ROM_ABSENT_SE)
            events.append({
                "kind": "play_sound", "call": name, "addr": call["addr"],
                "args": args, "sound_id": value, "asset": asset,
                "available": available,
                "resolution": ("resolved_asset" if available
                               else "rom_absent" if rom_absent else "missing_asset"),
                "reason": ("sound id resolves through the SE manifest" if available
                           else "ROM 0x92f08 SE name table has no S10 symbol; the original call is silent"
                           if rom_absent else
                           "PlaySound id has no matching SE file in the manifest; runtime must report it"),
            })
        elif name == "DrawChi":
            pose = args[-1] if args else None
            events.append({
                "kind": "draw_chi", "call": name, "addr": call["addr"],
                "args": args, "pose": pose, "asset": None,
                "resolution": "pose_only",
                "reason": "DrawChi receives a pose id; no verified pose->sprite mapping exists, so runtime records the pose without inventing an image",
            })
        elif name == "DrawChiWindow":
            events.append({
                "kind": "draw_chi_window", "call": name, "addr": call["addr"],
                "args": args, "window": "chi", "resolution": "body_no_args",
                "reason": "helper body passes no DrawChiWindow arguments; the runtime opens the Chi text window",
            })
        elif name in PRINT_NAMES:
            text_id = args[-1] if args else None
            text = resolve_text(text_id, corpus)
            events.append({
                "kind": "print", "call": name, "addr": call["addr"],
                "args": args, "text_id": text_id, "line_id": text.get("line_id"),
                "zh": text.get("zh", ""), "text": text,
                "resolution": "resolved_text" if text.get("status") == "resolved" else "unresolved_text",
            })
        elif name == "GetCurrentCloth":
            events.append({
                "kind": "get_current_cloth", "call": name, "addr": call["addr"],
                "args": args, "resolution": "runtime_state_read",
                "reason": "helper reads the equipped cloth before/after the pose; no argument is encoded",
            })
        else:
            events.append({
                "kind": "helper_call", "call": name, "addr": call["addr"],
                "args": args, "resolution": "body_call_verified",
            })
    return events


def build_chi_reactions(disasm: dict, corpus: dict, audio: dict) -> dict[str, dict]:
    audio_ids = {kind: {str(r["id"]) for r in audio.get(kind, [])}
                 for kind in ("bgm", "se", "voice")}
    rows = {}
    for name, definition in disasm.get("chi_reactions", {}).items():
        events = build_chi_events(definition, corpus, audio_ids)
        rows[name] = {
            "symbol_index": definition.get("symbol_index"),
            "entry": definition.get("entry"),
            "body": definition.get("body"),
            "kind": "chi_reaction",
            "resolution": "body_events_verified" if events else "unresolved_body",
            "events": events,
        }
    return rows


def load_sound_table(rom: bytes) -> list[dict]:
    rows = []
    for index in range(32):
        off = SOUND_TABLE + index * SOUND_RECORD
        name_ptr = int.from_bytes(rom[off:off + 4], "little") - 0x08000000
        data_ptr = int.from_bytes(rom[off + 4:off + 8], "little") - 0x08000000
        if not (0 <= name_ptr < len(rom) - 32 and 0 <= data_ptr < len(rom)):
            break
        end = rom.find(b"\0", name_ptr, name_ptr + 48)
        if end < 0:
            break
        try:
            name = rom[name_ptr:end].decode("ascii")
        except UnicodeDecodeError:
            break
        if not name or not name[0].isalpha():
            break
        rows.append({
            "index": index,
            "addr": f"0x{off:05x}",
            "name": name,
            "asset": name.split("_")[0],
            "data_ptr": f"0x{data_ptr + 0x08000000:08x}",
        })
    return rows


def resolve_bgm(value: int | None, table: list[dict]) -> dict:
    if value == 0:
        return {"index": 0, "asset": None, "table_index": None,
                "table_entry": None, "semantic": "stop"}
    if not isinstance(value, int) or not (1 <= value <= len(table)):
        return {"index": value, "asset": None, "table_index": None,
                "table_entry": None, "semantic": "unknown"}
    entry = table[value - 1]
    return {"index": value, "asset": entry["asset"], "table_index": entry["index"],
            "table_entry": entry["name"], "table_addr": entry["addr"], "semantic": "bgm"}


def _ascii_at(rom: bytes, addr: int) -> str:
    off = addr - 0x08000000 if addr >= 0x08000000 else addr
    if not (0 <= off < len(rom)):
        return ""
    end = rom.find(b"\0", off, off + 64)
    if end < 0:
        return ""
    return rom[off:end].decode("ascii", errors="replace")


def load_face_table(rom: bytes) -> list[dict]:
    """Decode the 18-entry KAO table at 0x92a68."""
    rows: list[dict] = []
    off = FACE_TABLE
    while True:
        _flag, o_addr, _t_addr, _p_addr, name_addr = (
            int.from_bytes(rom[off + i * 4:off + i * 4 + 4], "little") for i in range(5)
        )
        if o_addr == 0:
            break
        name = _ascii_at(rom, name_addr)
        if not name.startswith("KAO_"):
            break
        rows.append({"index": len(rows), "addr": f"0x{off:05x}", "name": name})
        off += FACE_RECORD
    return rows


def load_cloth_table(rom: bytes) -> list[dict]:
    """Decode the 18-entry clothing table at 0x925a0."""
    rows: list[dict] = []
    for index in range(32):
        off = CLOTH_TABLE + index * CLOTH_RECORD
        name = _ascii_at(rom, int.from_bytes(rom[off:off + 4], "little"))
        if not name.startswith("BU_"):
            break
        rows.append({"index": index, "addr": f"0x{off:05x}", "name": name})
    return rows


def _asset_pair_available(pair: list[str] | None) -> bool:
    if not pair or len(pair) != 2:
        return False
    return any((ASSETS_DIR / layer / pair[0] / f"{pair[1]}.png").is_file()
               for layer in ("hd", "base", "raw"))


def resolve_face(value: int | None, table: list[dict]) -> dict:
    """Resolve DrawFace(index) through the KAO table."""
    if not isinstance(value, int) or value < 0:
        return {"index": value, "asset": None, "asset_pair": None,
                "available": False, "resolution": "unknown",
                "reason": "DrawFace index is not a non-negative integer"}
    character, frame = divmod(value, 16)
    if character >= len(table):
        return {"index": value, "asset": None, "asset_pair": None,
                "available": False, "character_index": character, "frame": frame,
                "resolution": "unknown", "reason": "face character index outside 0x92a68"}
    stem = table[character]["name"]
    asset = f"{stem}_f{frame:02d}"
    pair = ["05_kao_rgba", asset]
    available = _asset_pair_available(pair)
    return {
        "index": value,
        "character_index": character,
        "frame": frame,
        "asset": f"05_kao_rgba/{asset}",
        "asset_pair": pair,
        "available": available,
        "table_index": character,
        "table_entry": stem,
        "table_addr": table[character]["addr"],
        "resolution": "rom_table_verified" if available else "unknown",
        "reason": "" if available else f"KAO frame {asset} is not in port/assets",
    }


def resolve_cloth(value: int | None, table: list[dict]) -> dict:
    """Resolve AddCloth/SetCurrentCloth(index) through the clothing table."""
    if not isinstance(value, int) or not (0 <= value < len(table)):
        return {"index": value, "asset": None, "asset_pair": None,
                "available": False, "resolution": "unknown",
                "reason": "cloth index outside the 0x925a0 table"}
    entry = table[value]
    stem = entry["name"].removesuffix("_aob")
    directory = ASSETS_DIR / "base" / "04_chii_bust_rgba"
    matches = sorted(p.stem for p in directory.glob(f"{value:02d}_{stem}_*.png"))
    if len(matches) != 1:
        return {"index": value, "asset": None, "asset_pair": None,
                "available": False, "table_index": value, "table_entry": entry["name"],
                "table_addr": entry["addr"], "resolution": "unknown",
                "reason": f"expected one 04_chii_bust_rgba asset for {value:02d}_{stem}, found {matches}"}
    pair = ["04_chii_bust_rgba", matches[0]]
    return {
        "index": value,
        "asset": f"04_chii_bust_rgba/{matches[0]}",
        "asset_pair": pair,
        "available": True,
        "table_index": value,
        "table_entry": entry["name"],
        "table_addr": entry["addr"],
        "resolution": "rom_table_verified",
    }


def load_graphics_table(rom: bytes) -> list[dict]:
    """Decode the 256-entry graphics table at 0x9103c used by op_40 / DrawBg / DrawEventBg."""
    rows: list[dict] = []
    for table_index in range(GRAPHICS_COUNT):
        off = GRAPHICS_TABLE + table_index * GRAPHICS_RECORD
        m_ptr = int.from_bytes(rom[off:off + 4], "little")
        name_ptr = int.from_bytes(rom[off + 12:off + 16], "little") - 0x08000000
        name = ""
        if 0 <= name_ptr < len(rom):
            end = rom.find(b"\0", name_ptr, name_ptr + 64)
            if end >= 0:
                name = rom[name_ptr:end].decode("ascii", errors="replace")
        stem = name.removesuffix("_asc") if name else ""
        category = ""
        asset_id = ""
        is_dummy = (m_ptr == 0 or not stem or stem in ("NULL", "dammy"))
        if not is_dummy:
            if DRAW_BG_BASE <= table_index < DRAW_EVENT_BG_BASE:
                category = "01_bg"
                asset_id = stem
            elif DRAW_EVENT_BG_BASE <= table_index < GRAPHICS_COUNT:
                ev_idx = table_index - DRAW_EVENT_BG_BASE
                if stem.startswith("end"):
                    category = "02_end"
                elif stem.startswith("pro_"):
                    category = "02_prologue"
                else:
                    category = "02_cg"
                asset_id = f"{ev_idx:03d}_{stem}"
        available = False
        if not is_dummy and category and asset_id:
            available = any(
                (ASSETS_DIR / layer / category / f"{asset_id}.png").is_file()
                for layer in ("hd", "base", "raw")
            )
        rows.append({
            "table_index": table_index,
            "addr": f"0x{off:05x}",
            "name": name,
            "stem": stem,
            "category": category,
            "asset_id": asset_id,
            "is_dummy": is_dummy,
            "available": available,
        })
    return rows


def resolve_background(call_name: str, value: int | None, gfx_table: list[dict]) -> dict:
    """Resolve DrawBg/DrawEventBg index via the ROM 0x9103c table."""
    if not isinstance(value, int) or value < 0:
        return {"index": value, "asset": None, "asset_pair": None,
                "available": False, "resolution": "unknown"}
    base = DRAW_BG_BASE if call_name == "DrawBg" else DRAW_EVENT_BG_BASE
    table_index = base + value
    if not (0 <= table_index < len(gfx_table)):
        return {"index": value, "asset": None, "asset_pair": None,
                "available": False, "table_index": table_index, "resolution": "unknown"}
    entry = gfx_table[table_index]
    if entry["is_dummy"]:
        return {
            "index": value,
            "asset": None,
            "asset_pair": None,
            "available": False,
            "table_index": table_index,
            "table_entry": entry["name"],
            "table_addr": entry["addr"],
            "resolution": "rom_dummy_verified",
            "reason": "ROM 0x9103c entry points to dammy_asc; the original draws a blank placeholder",
        }
    if entry["available"] and entry["category"] and entry["asset_id"]:
        pair = [entry["category"], entry["asset_id"]]
        return {
            "index": value,
            "asset": f"{entry['category']}/{entry['asset_id']}",
            "asset_pair": pair,
            "available": True,
            "table_index": table_index,
            "table_entry": entry["name"],
            "table_addr": entry["addr"],
            "resolution": "rom_table_verified",
        }
    return {
        "index": value,
        "asset": None,
        "asset_pair": None,
        "available": False,
        "table_index": table_index,
        "table_entry": entry["name"],
        "table_addr": entry["addr"],
        "resolution": "unknown",
        "reason": f"Graphics entry {entry['name']} not found in port/assets",
    }


def resolve_text(text_id: int | None, corpus: dict) -> dict:
    if not isinstance(text_id, int) or not (0 <= text_id < len(corpus["refs"])):
        return {
            "text_id": text_id,
            "status": "unknown",
            "reason": "text id is outside the 9,109-entry 0x84e74 pointer table",
        }
    line_index = int(corpus["refs"][text_id])
    line = corpus["lines"][line_index]
    return {
        "text_id": text_id,
        "status": "resolved",
        "ref_index": text_id,
        "line_index": line_index,
        "line_id": line["id"],
        "offset": line["offset"],
        "ja": line["ja"],
        "zh": line["zh"],
    }


MINIGAME_MODES = {1: "morning_exercise", 2: "sumomo_dance"}
PRINT_NAMES = {"Print", "PrintNoWait", "TextOut", "TextOutWait"}


def _node_addr(node: dict) -> int:
    return int(str(node.get("source_offset", "0x0")), 16)


def _arg1_targets(fn: dict) -> dict[int, int]:
    """Map Select result K -> VM block start for an `arg1 == K` branch."""
    out: dict[int, int] = {}
    for block in fn.get("blocks", []):
        for branch in block.get("branches", []):
            cond = branch.get("condition") or {}
            left = cond.get("left") or {}
            right = cond.get("right") or {}
            if cond.get("kind") != "cmp" or cond.get("op") != "==":
                continue
            if left.get("kind") not in ("arg1", "arg2") or right.get("kind") != "const":
                continue
            target = block.get("end") if branch.get("op") == "jump_if_zero" else branch.get("target")
            if isinstance(target, int):
                out.setdefault(int(right.get("value")), target)
    return out


def _cut_index(cuts: list[int], target: int | None) -> int | None:
    if target is None:
        return None
    # Branch targets are instruction addresses.  A target inside a block is
    # promoted to a cut by the callers; otherwise it must equal an existing cut.
    if target in cuts:
        return cuts.index(target)
    return None


def _compile_event_graph_v1(name: str, fn: dict, flat_nodes: list[dict], corpus: dict) -> tuple[list[dict], list[dict]]:
    """Compile the VM event CFG into VN nodes.

    The old flat list sorted every Print/effect/resource by address and played
    all branches.  That is wrong for events with Select (Event002, Event300,
    EventOmeza*, ...).  This compiler keeps every call address, cuts blocks at
    branch targets, emits `choice` / `branch` / `jump` nodes, and records any
    call that has no runtime node as `unsupported_calls` for the verifier.
    """
    scene_id = f"vm_{name}"
    blocks = sorted(fn["blocks"], key=lambda b: b["start"])
    if not blocks:
        return [{"id": "vm_end", "type": "end", "source_offset": f"0x{fn['entry']:05x}",
                 "title": f"{name} · VM", "text": "empty VM event"}], []
    max_end = max(b["end"] for b in blocks)
    cuts = {b["start"] for b in blocks}
    for block in blocks:
        for branch in block.get("branches", []):
            target = branch.get("target")
            if isinstance(target, int) and fn["body"] <= target <= max_end:
                cuts.add(target)
    cuts = sorted(cuts)
    cut_set = set(cuts)

    def containing(addr: int) -> dict | None:
        for block in blocks:
            if block["start"] <= addr < block["end"]:
                return block
        return None

    # Every call that cannot become a VN node is preserved for diagnostics.
    unsupported: list[dict] = []
    call_nodes: dict[int, dict] = {}
    handled_names: set[str] = set(PRINT_NAMES)
    for node in flat_nodes:
        call_nodes.setdefault(_node_addr(node), node)
        if node.get("vm_call"):
            handled_names.add(str(node["vm_call"]))
    select_calls = {c["addr"]: c for c in fn.get("calls", []) if c["name"] == "Select"}
    minigame_calls = {c["addr"]: c for c in fn.get("calls", []) if c["name"] == "ViewExercisesWithLevel"}
    condition_names = {"GetChiAllParamOver", "GetChiMostParam", "GetCurrentCloth",
                       "GetEventFlag", "IsExercisesGood", "GetParam", "GetChiParam"}
    # Cosmetic/textbox calls are intentionally not nodes: the VN owns the
    # textbox and backgrounds.  Record them so nothing is silently skipped.
    for call in fn.get("calls", []):
        if call["name"] in handled_names or call["name"] == "Select":
            continue
        if call["name"] == "ViewExercisesWithLevel":
            continue
        if call["name"] in condition_names:
            continue
        unsupported.append({
            "addr": f"0x{call['addr']:05x}",
            "call": call["name"],
            "args": [a.get("value") for a in call.get("args", [])],
            "reason": "event VM call has no dedicated VN node; verified cosmetic/no-op unless listed in the scene runtime log",
        })
    arg1_targets = _arg1_targets(fn)
    nodes: list[dict] = []
    cut_index: dict[int, int] = {}

    def target_index(addr: int | None) -> int:
        if addr is None:
            return len(nodes)
        if addr in cut_index:
            return cut_index[addr]
        # A target inside a block that was not promoted: use the cut after it.
        later = [c for c in cuts if c >= addr]
        if later and later[0] in cut_index:
            return cut_index[later[0]]
        return len(nodes)

    for position, cut in enumerate(cuts):
        cut_index[cut] = len(nodes)
        end = cuts[position + 1] if position + 1 < len(cuts) else max_end
        block = containing(cut)
        if block is None:
            continue
        # Merge say/effect/resource/choice/minigame by call address.
        rows: list[tuple[int, str, dict]] = []
        for addr, node in call_nodes.items():
            if cut <= addr < end or (addr == cut and cut == block["start"]):
                rows.append((addr, "node", node))
        for addr, call in select_calls.items():
            if cut <= addr < end:
                rows.append((addr, "select", call))
        for addr, call in minigame_calls.items():
            if cut <= addr < end:
                rows.append((addr, "minigame", call))
        rows.sort(key=lambda row: (row[0], 0 if row[1] == "node" else 1))
        select_at_end = False
        for addr, kind, payload in rows:
            if kind == "node":
                nodes.append(dict(payload))
            elif kind == "select":
                select_at_end = True
                args = [int(a["value"]) for a in payload.get("args", []) if a.get("kind") == "const"]
                options = []
                for index, text_id in enumerate(args[1:]):
                    if text_id == 0xFFFF:
                        continue
                    target = arg1_targets.get(index)
                    text = resolve_text(text_id, corpus)
                    options.append({
                        "id": f"opt{index}",
                        "text": str(text.get("zh") or text.get("ja") or f"text {text_id}"),
                        "scene": scene_id,
                        "node": 0,  # filled after the pass
                        "vm_text_id": text_id,
                        "vm_arg1": index,
                        "_target_cut": target,
                    })
                nodes.append({
                    "id": f"vm_choice:{addr:05x}",
                    "type": "choice",
                    "prompt": f"{name} · VM",
                    "source_offset": f"0x{addr:05x}",
                    "options": options,
                })
            else:
                args = [int(a["value"]) for a in payload.get("args", []) if a.get("kind") == "const"]
                mode = MINIGAME_MODES.get(args[0] if args else 0, "morning_exercise")
                level = args[1] if len(args) > 1 else 1
                nodes.append({
                    "id": f"vm_minigame:{addr:05x}",
                    "type": "minigame",
                    "mode": mode,
                    "level": level,
                    "source_offset": f"0x{addr:05x}",
                    "vm_mode_arg": args[0] if args else None,
                    "vm_level_arg": level,
                    "on_win": {"scene": scene_id, "node": len(nodes)},
                })
        # Resolve this block's terminal branch.  A Select node covers the
        # arg1 dispatch; do not add a second branch node for the same dispatch.
        branch = block.get("branches", [])[-1] if block.get("branches") else None
        at_block_end = end >= block["end"]
        if branch is not None and at_block_end:
            if branch["op"] == "jump":
                target = target_index(branch.get("target"))
                if target != len(nodes):
                    nodes.append({
                        "id": f"vm_jump:{branch['addr']:05x}",
                        "type": "jump",
                        "scene": scene_id,
                        "node": target,
                        "source_offset": f"0x{branch['addr']:05x}",
                    })
            elif not select_at_end:
                cond = branch.get("condition")
                if cond is None:
                    # GetChiAllParamOver / IsExercisesGood leaves its result on
                    # the stack; keep the test explicit for the runtime.
                    getter = None
                    for call in sorted(block.get("calls", []), key=lambda c: c["addr"]):
                        if call["addr"] < branch["addr"] and call["name"] in (
                                "GetChiAllParamOver", "IsExercisesGood"):
                            getter = call
                    if getter is not None:
                        cond = {"kind": "call", "name": getter["name"],
                                "args": [int(a["value"]) for a in getter.get("args", [])
                                         if a.get("kind") == "const"]}
                    else:
                        cond = {"kind": "const", "value": 1}
                if branch["op"] == "jump_if_zero":
                    when_true, when_false = target_index(block["end"]), target_index(branch.get("target"))
                else:
                    when_true, when_false = target_index(branch.get("target")), target_index(block["end"])
                nodes.append({
                    "id": f"vm_branch:{branch['addr']:05x}",
                    "type": "branch",
                    "condition": cond,
                    "when_true": when_true,
                    "when_false": when_false,
                    "source_offset": f"0x{branch['addr']:05x}",
                })
    end_index = len(nodes)
    # Fill forward references now that every cut has an index.
    for node in nodes:
        if node.get("type") == "choice":
            for option in node.get("options", []):
                target = option.pop("_target_cut", None)
                option["node"] = target_index(target) if target is not None else end_index
        elif node.get("type") == "minigame":
            on_win = node.get("on_win", {})
            # The VM continues with the next node after the exercise call.
            current = nodes.index(node)
            on_win["node"] = current + 1
            node["on_win"] = on_win
    nodes.append({
        "id": "vm_end",
        "type": "end",
        "source_offset": f"0x{fn['entry']:05x}",
        "title": f"{name} · VM",
        "text": f"VM entry 0x{fn['entry']:05x} / body 0x{fn['body']:05x}.",
    })
    return nodes, unsupported


def compile_event_graph(name: str, fn: dict, flat_nodes: list[dict], corpus: dict) -> tuple[list[dict], list[dict]]:
    """Compile the event VM CFG into VN nodes with forward-resolved targets."""
    scene_id = f"vm_{name}"
    blocks = sorted(fn["blocks"], key=lambda b: b["start"])
    if not blocks:
        return [{"id": "vm_end", "type": "end", "source_offset": f"0x{fn['entry']:05x}",
                 "title": f"{name} · VM", "text": "empty VM event"}], []
    max_end = max(b["end"] for b in blocks)
    cuts = {b["start"] for b in blocks}
    for block in blocks:
        for branch in block.get("branches", []):
            target = branch.get("target")
            if isinstance(target, int) and fn["body"] <= target <= max_end:
                cuts.add(target)
    cuts = sorted(cuts)

    def block_at(addr: int) -> dict | None:
        for block in blocks:
            if block["start"] <= addr < block["end"]:
                return block
        return None

    unsupported: list[dict] = []
    call_nodes: dict[int, dict] = {}
    handled_names: set[str] = set(PRINT_NAMES)
    for node in flat_nodes:
        call_nodes.setdefault(_node_addr(node), node)
        if node.get("vm_call"):
            handled_names.add(str(node["vm_call"]))
    select_calls = {c["addr"]: c for c in fn.get("calls", []) if c["name"] == "Select"}
    minigame_calls = {c["addr"]: c for c in fn.get("calls", []) if c["name"] == "ViewExercisesWithLevel"}
    condition_names = {"GetChiAllParamOver", "GetChiMostParam", "GetCurrentCloth",
                       "GetEventFlag", "IsExercisesGood", "GetParam", "GetChiParam"}
    for call in fn.get("calls", []):
        if call["name"] in handled_names or call["name"] in ("Select", "ViewExercisesWithLevel"):
            continue
        if call["name"] in condition_names:
            continue
        unsupported.append({
            "addr": f"0x{call['addr']:05x}",
            "call": call["name"],
            "args": [a.get("value") for a in call.get("args", [])],
            "reason": "event VM call has no dedicated VN node; verified cosmetic/no-op unless listed in the scene runtime log",
        })
    # Blocks that form the arg1 dispatch chain after a Select.  Their terminal
    # comparison is already represented by the choice options; emitting a
    # branch node here would evaluate the old arg1 a second time.
    def dispatch_targets(select_addr: int) -> dict[int, int]:
        targets: dict[int, int] = {}
        block = block_at(select_addr)
        seen: set[int] = set()
        while block is not None and block["start"] not in seen:
            seen.add(block["start"])
            branches = block.get("branches", [])
            if not branches:
                break
            branch = branches[-1]
            cond = branch.get("condition") or {}
            left = cond.get("left") or {}
            right = cond.get("right") or {}
            if (cond.get("kind") != "cmp" or left.get("kind") not in ("arg1", "arg2")
                    or right.get("kind") != "const"):
                break
            key = int(right.get("value"))
            target = block["end"] if branch.get("op") == "jump_if_zero" else branch.get("target")
            if isinstance(target, int):
                targets.setdefault(key, target)
            nxt = branch.get("target") if branch.get("op") == "jump_if_zero" else block["end"]
            block = block_at(int(nxt)) if isinstance(nxt, int) else None
        return targets

    dispatch_blocks: set[int] = set()
    select_targets: dict[int, dict[int, int]] = {}
    for call in select_calls.values():
        select_targets[call["addr"]] = dispatch_targets(call["addr"])
        block = block_at(call["addr"])
        while block is not None and block["start"] not in dispatch_blocks:
            dispatch_blocks.add(block["start"])
            branches = block.get("branches", [])
            if not branches:
                break
            branch = branches[-1]
            cond = branch.get("condition") or {}
            left = cond.get("left") or {}
            right = cond.get("right") or {}
            if (cond.get("kind") != "cmp" or left.get("kind") not in ("arg1", "arg2")
                    or right.get("kind") != "const"):
                break
            nxt = branch.get("target") if branch.get("op") == "jump_if_zero" else block["end"]
            block = block_at(int(nxt)) if isinstance(nxt, int) else None

    nodes: list[dict] = []
    cut_index: dict[int, int] = {}
    for position, cut in enumerate(cuts):
        cut_index[cut] = len(nodes)
        end = cuts[position + 1] if position + 1 < len(cuts) else max_end
        block = block_at(cut)
        if block is None:
            continue
        rows: list[tuple[int, int, str, dict]] = []
        for addr, node in call_nodes.items():
            if cut <= addr < end:
                rows.append((addr, 0, "node", node))
        for addr, call in select_calls.items():
            if cut <= addr < end:
                rows.append((addr, 1, "select", call))
        for addr, call in minigame_calls.items():
            if cut <= addr < end:
                rows.append((addr, 1, "minigame", call))
        rows.sort(key=lambda row: (row[0], row[1]))
        for addr, _order, kind, payload in rows:
            if kind == "node":
                nodes.append(dict(payload))
            elif kind == "select":
                args = [int(a["value"]) for a in payload.get("args", []) if a.get("kind") == "const"]
                options = []
                targets = select_targets.get(addr, {})
                for index, text_id in enumerate(args[1:]):
                    if text_id == 0xFFFF:
                        continue
                    text = resolve_text(text_id, corpus)
                    options.append({
                        "id": f"opt{index}",
                        "text": str(text.get("zh") or text.get("ja") or f"text {text_id}"),
                        "scene": scene_id,
                        "vm_text_id": text_id,
                        "vm_arg1": index,
                        "_target_cut": targets.get(index),
                    })
                nodes.append({
                    "id": f"vm_choice:{addr:05x}",
                    "type": "choice",
                    "prompt": f"{name} · VM",
                    "source_offset": f"0x{addr:05x}",
                    "options": options,
                })
            else:
                args = [int(a["value"]) for a in payload.get("args", []) if a.get("kind") == "const"]
                mode = MINIGAME_MODES.get(args[0] if args else 0, "morning_exercise")
                level = args[1] if len(args) > 1 else 1
                nodes.append({
                    "id": f"vm_minigame:{addr:05x}",
                    "type": "minigame",
                    "mode": mode,
                    "level": level,
                    "source_offset": f"0x{addr:05x}",
                    "vm_mode_arg": args[0] if args else None,
                    "vm_level_arg": level,
                    "on_win": {"scene": scene_id, "node": -1},
                })
        branch = block.get("branches", [])[-1] if block.get("branches") else None
        at_block_end = end >= block["end"]
        if branch is not None and at_block_end and block["start"] not in dispatch_blocks:
            if branch["op"] == "jump":
                nodes.append({
                    "id": f"vm_jump:{branch['addr']:05x}",
                    "type": "jump",
                    "scene": scene_id,
                    "source_offset": f"0x{branch['addr']:05x}",
                    "_target_cut": branch.get("target"),
                })
            else:
                cond = branch.get("condition")
                if cond is None:
                    getter = None
                    for call in sorted(block.get("calls", []), key=lambda c: c["addr"]):
                        if call["addr"] < branch["addr"] and call["name"] in (
                                "GetChiAllParamOver", "IsExercisesGood"):
                            getter = call
                    if getter is not None:
                        cond = {"kind": "call", "name": getter["name"],
                                "args": [int(a["value"]) for a in getter.get("args", [])
                                         if a.get("kind") == "const"]}
                    else:
                        cond = {"kind": "const", "value": 1}
                if branch["op"] == "jump_if_zero":
                    when_true, when_false = block["end"], branch.get("target")
                else:
                    when_true, when_false = branch.get("target"), block["end"]
                nodes.append({
                    "id": f"vm_branch:{branch['addr']:05x}",
                    "type": "branch",
                    "condition": cond,
                    "source_offset": f"0x{branch['addr']:05x}",
                    "_when_true_cut": when_true,
                    "_when_false_cut": when_false,
                })
    end_index = len(nodes)
    nodes.append({
        "id": "vm_end",
        "type": "end",
        "source_offset": f"0x{fn['entry']:05x}",
        "title": f"{name} · VM",
        "text": f"VM entry 0x{fn['entry']:05x} / body 0x{fn['body']:05x}.",
    })

    def resolve(addr: int | None) -> int:
        if addr is None:
            return end_index
        if addr in cut_index:
            return cut_index[addr]
        later = [c for c in cuts if c >= addr]
        if later and later[0] in cut_index:
            return cut_index[later[0]]
        return end_index

    for node in nodes:
        if node.get("type") == "choice":
            for option in node.get("options", []):
                option["node"] = resolve(option.pop("_target_cut", None))
        elif node.get("type") == "jump":
            node["node"] = resolve(node.pop("_target_cut", None))
        elif node.get("type") == "branch":
            node["when_true"] = resolve(node.pop("_when_true_cut", None))
            node["when_false"] = resolve(node.pop("_when_false_cut", None))
        elif node.get("type") == "minigame":
            node["on_win"]["node"] = nodes.index(node) + 1
    return nodes, unsupported


def build_events(disasm: dict, corpus: dict, audio: dict, sound_table: list[dict],
                 chi_reactions: dict[str, dict], gfx_table: list[dict],
                 face_table: list[dict], cloth_table: list[dict]) -> dict[str, dict]:
    events = {}
    audio_ids = {kind: {str(r["id"]) for r in audio.get(kind, [])} for kind in ("bgm", "se", "voice")}
    event_functions = {
        name: fn for name, fn in disasm["functions"].items()
        if (name.startswith("Event") and len(name) == 8 and name[5:].isdigit())
        or (name.startswith("Event") and len(name) > 8 and not name.startswith("EventCheck"))
        or (name.startswith("Smo") and len(name) == 5 and name[3:].isdigit())
    }
    for name, fn in sorted(event_functions.items()):
        nodes = []
        texts = []
        effects = []
        resources = {"bgm": [], "se": [], "voice": [], "face": [], "background": [], "cloth": []}
        for call in _call_sort(fn.get("calls", [])):
            cname = call["name"]
            args = _const(call["args"])
            if cname in PRINT_NAMES:
                text = resolve_text(args[-1] if args else None, corpus)
                texts.append({"addr": call["addr"], **text})
                if text["status"] == "resolved":
                    nodes.append({
                        "id": f"vm_say:{call['addr']:05x}",
                        "type": "say",
                        "speaker": "",
                        "line": text["line_id"],
                        "vm_text_id": text["text_id"],
                        "source_offset": f"0x{call['addr']:05x}",
                    })
                else:
                    nodes.append({
                        "id": f"vm_say:{call['addr']:05x}",
                        "type": "say",
                        "speaker": "",
                        "text": f"unknown text id {text['text_id']}",
                        "vm_text_id": text["text_id"],
                        "unknown": text,
                        "source_offset": f"0x{call['addr']:05x}",
                    })
            elif cname == "AddParam":
                channel = args[0] if args else None
                raw = args[1] if len(args) > 1 else None
                stat = CHI_STAT.get(channel)
                if stat is None:
                    # No shipped event uses a fourth channel; refusing to map
                    # one silently is safer than inventing a stat name.
                    effects.append({
                        "addr": call["addr"], "kind": "stat_unresolved",
                        "channel": channel, "raw": raw,
                        "delta": signed16(raw), "call": cname, "args": args,
                        "resolution": "unresolved_channel",
                        "reason": f"AddParam channel {channel!r} has no verified stat slot",
                    })
                else:
                    effects.append({
                        "addr": call["addr"], "kind": "stat", "stat": stat,
                        "delta": signed16(raw), "raw": raw, "channel": channel,
                        "call": cname, "args": args,
                        "resolution": "channel_map",
                        "reason": (
                            "AddParam writes global-41 channel 0/1/2, the same "
                            "slots read by GetChiIntelligence/GetChiTrust/"
                            "GetChiEmotion; the following AddChiParam* call is "
                            "only its cosmetic voice reaction."
                        ),
                    })
            elif cname == "AddMoney":
                effects.append({"addr": call["addr"], "kind": "money",
                                "delta": signed16(args[0]) if args else None,
                                "raw": args[0] if args else None, "call": cname, "args": args})
            elif cname.startswith("AddChiParam"):
                definition = chi_reactions.get(cname, {})
                reaction_events = definition.get("events", [])
                effects.append({
                    "addr": call["addr"], "kind": "chi_reaction", "call": cname,
                    "args": args, "cosmetic": True,
                    "body": definition.get("body"),
                    "events": reaction_events,
                    "resolution": "body_events_verified" if reaction_events else "unresolved_body",
                    "reason": CHI_REACTION_REASON,
                })
            elif cname == "AddOmezaEmotion":
                effects.append({"addr": call["addr"], "kind": "stat", "stat": "affection",
                                "delta": 1, "call": cname, "args": args,
                                "resolution": "inferred_from_name",
                                "reason": "AddOmezaEmotion has no numeric argument; +1 affection is inferred from the symbol name"})
            elif cname == "AddMovePoint":
                effects.append({"addr": call["addr"], "kind": "move_point", "delta": args[0] if args else None,
                                "call": cname, "args": args})
            elif cname == "SetEventFlag":
                effects.append({"addr": call["addr"], "kind": "flag", "flag": args[0] if args else None,
                                "value": args[1] if len(args) > 1 else None, "call": cname, "args": args})
            elif cname == "SetEventPoint":
                effects.append({"addr": call["addr"], "kind": "event_point", "value": args[0] if args else None,
                                "call": cname, "args": args})
            elif cname in ("DrawBg", "DrawEventBg"):
                resolved = resolve_background(cname, args[0] if args else None, gfx_table)
                resources["background"].append({
                    "addr": call["addr"],
                    "call": cname,
                    "args": args,
                    **resolved,
                })
            elif cname == "DrawFace":
                resolved = resolve_face(args[0] if args else None, face_table)
                resources["face"].append({
                    "addr": call["addr"], "call": cname, "args": args, **resolved,
                })
            elif cname in ("AddCloth", "SetCurrentCloth"):
                resolved = resolve_cloth(args[0] if args else None, cloth_table)
                resources["cloth"].append({
                    "addr": call["addr"], "call": cname, "args": args, **resolved,
                })
            elif cname in ("PlayMusic", "PlaySound", "PlayVoice"):
                kind = {"PlayMusic": "bgm", "PlaySound": "se", "PlayVoice": "voice"}[cname]
                value = args[-1] if args else None
                if kind == "bgm":
                    resolved = resolve_bgm(value, sound_table)
                    asset = resolved["asset"]
                    resources[kind].append({
                        "addr": call["addr"], "call": cname, "index": value,
                        "asset": asset, "available": asset in audio_ids[kind] if asset else False,
                        **resolved,
                    })
                else:
                    prefix = {"se": "S", "voice": "V"}[kind]
                    asset = f"{prefix}{value:02d}" if isinstance(value, int) else None
                    resources[kind].append({
                        "addr": call["addr"], "call": cname, "index": value, "asset": asset,
                        "available": asset in audio_ids[kind] if asset else False,
                    })
        for effect in effects:
            node = {
                "id": f"vm_set:{effect['addr']:05x}",
                "type": "set",
                "source_offset": f"0x{effect['addr']:05x}",
                "vm_call": effect["call"],
                "vm_args": effect["args"],
            }
            if effect["kind"] == "money":
                node["money"] = effect["delta"]
            elif effect["kind"] == "stat" and effect["stat"] in ("intelligence", "trust", "affection"):
                node["stat"] = effect["stat"]
                node["delta"] = effect["delta"]
            elif effect["kind"] == "flag":
                node["flag"] = f"flag_{effect['flag']}"
                node["vm_flag_value"] = effect["value"]
            else:
                node["type"] = "vm"
                node["vm_effect"] = effect
            nodes.append(node)
        for kind in ("bgm", "se", "voice", "face", "background", "cloth"):
            for row in resources[kind]:
                node = {
                    "id": f"vm_res:{kind}:{row['addr']:05x}",
                    "type": "vm",
                    "resource": kind,
                    "source_offset": f"0x{row['addr']:05x}",
                    "vm_call": row["call"],
                }
                if kind in ("bgm", "se", "voice") and row.get("available"):
                    node[kind] = row["asset"]
                elif kind == "background" and row.get("available") and row.get("asset_pair"):
                    bg_field = "cg" if row["call"] == "DrawEventBg" else "background"
                    node[bg_field] = row["asset_pair"]
                    node["index"] = row.get("index")
                    node["table_index"] = row.get("table_index")
                    node["table_entry"] = row.get("table_entry")
                    node["table_addr"] = row.get("table_addr")
                    node["resolution"] = row.get("resolution")
                elif kind == "face" and row.get("available") and row.get("asset_pair"):
                    node["face"] = row["asset_pair"]
                    node["index"] = row.get("index")
                    node["character_index"] = row.get("character_index")
                    node["frame"] = row.get("frame")
                    node["table_entry"] = row.get("table_entry")
                    node["table_addr"] = row.get("table_addr")
                    node["resolution"] = row.get("resolution")
                elif kind == "cloth" and row.get("available") and row.get("asset_pair"):
                    node["index"] = row.get("index")
                    node["asset"] = row.get("asset")
                    node["asset_pair"] = row["asset_pair"]
                    node["table_entry"] = row.get("table_entry")
                    node["table_addr"] = row.get("table_addr")
                    node["resolution"] = row.get("resolution")
                else:
                    node["index"] = row.get("index")
                    node["asset"] = row.get("asset")
                    if kind == "background":
                        if row.get("table_index") is not None:
                            node["table_index"] = row.get("table_index")
                        if row.get("table_entry"):
                            node["table_entry"] = row.get("table_entry")
                        if row.get("table_addr"):
                            node["table_addr"] = row.get("table_addr")
                        if row.get("resolution"):
                            node["resolution"] = row.get("resolution")
                        if row.get("reason"):
                            node["reason"] = row.get("reason")
                if kind == "bgm":
                    node["table_index"] = row.get("table_index")
                    node["table_entry"] = row.get("table_entry")
                    node["table_addr"] = row.get("table_addr")
                    node["semantic"] = row.get("semantic")
                if kind != "background" and row.get("resolution") == "unknown":
                    node["resolution"] = "unknown"
                    node["reason"] = row.get("reason")
                nodes.append(node)
        graph_nodes, unsupported = compile_event_graph(name, fn, nodes, corpus)
        if name.endswith("_rfunc"):
            # The R-function receives the Select result in arg2; the VN and
            # model carry a single selector in arg1, so normalize it here.
            def _to_arg1(value):
                if isinstance(value, dict):
                    if value.get("kind") == "arg2":
                        value["kind"] = "arg1"
                    for child in value.values():
                        _to_arg1(child)
                elif isinstance(value, list):
                    for child in value:
                        _to_arg1(child)
            for node in graph_nodes:
                if node.get("type") == "branch":
                    _to_arg1(node.get("condition"))
        rfunc_name = f"{name}_rfunc"
        if name == "Event017" and rfunc_name in disasm["functions"] and graph_nodes:
            # SetRFunc installs this body as the event's continuation.  Keep
            # the decoded choice/flags by running it after the event body.
            jump = {
                "id": f"vm_rfunc:{graph_nodes[-1].get('source_offset', '0x0').replace('0x', '')}",
                "type": "jump",
                "scene": f"vm_{rfunc_name}",
                "node": 0,
                "source_offset": graph_nodes[-1].get("source_offset", "0x0"),
            }
            if graph_nodes[-1].get("type") == "end":
                graph_nodes.insert(-1, jump)
            else:
                graph_nodes.append(jump)
        events[name] = {
            "scene": f"vm_{name}",
            "entry": f"0x{fn['entry']:05x}",
            "body": f"0x{fn['body']:05x}",
            "texts": texts,
            "effects": effects,
            "resources": resources,
            "nodes": graph_nodes,
            "unsupported_calls": unsupported,
        }
    return events


def build_days(disasm: dict, events: dict[str, dict]) -> dict[str, dict]:
    days = {}
    for name, row in sorted(disasm["days"].items()):
        if name == "day15":
            days[name] = {
                "status": "epilogue_entry",
                "entry": row.get("entry"),
                "body": row.get("body"),
                "events": [],
                "note": "day15 calls the ending VM; ending conditions are in `endings`.",
            }
            continue
        day_events = []
        for event_row in row.get("events", []):
            event_row = dict(event_row)
            event_name = event_row.get("event")
            if event_name in ("Morning", "Noon", "Evening"):
                # These are day08 subflows, not standalone event scenes.
                continue
            if event_name in events:
                event_row["scene"] = events[event_name]["scene"]
            day_events.append(event_row)
        days[name] = {
            "status": row.get("status", "unknown"),
            "entry": row.get("entry"),
            "body": row.get("body"),
            "events": day_events,
            "calls": row.get("calls", []),
        }
    return days


DAY_UI_IGNORE = {
    "ViewDay", "InitEvent", "SetCoffeeBreak", "ViewCoffeeBreak",
    "GetEventFlag", "GetChiIntelligence", "GetChiTrust", "GetChiAffection",
    "GetChiEmotion", "GetChiMostParam", "GetChiAllParamOver", "GetCurrentCloth",
    "GetCurrentBg", "DrawFace", "DrawBg", "DrawEventBg", "DrawDefaultWindow",
    "DrawChi", "DrawChiWindow", "PlayMusic", "PlaySound", "PlayVoice",
    "Print", "PrintNoWait", "FadeIn", "FadeOut", "FadeOutSD", "StopMusic",
    "Talk004", "SetBgPosition", "Wait", "TextClear",
}
DAY_EFFECTS = {
    "SetEventFlag", "AddMoney", "AddChiParam0", "AddChiParam1", "AddChiParam2",
    "AddChiParam3", "AddChiParamDown", "AddOmezaEmotion", "AddParam", "AddMovePoint",
}


def compile_day_flow(name: str, fn: dict, events: dict[str, dict], subflows: set[str]) -> dict:
    blocks = sorted(fn.get("blocks", []), key=lambda b: b["start"])
    if not blocks:
        return {"entry": 0, "blocks": [], "unsupported": 0}
    max_end = max(b["end"] for b in blocks)
    cuts = {b["start"] for b in blocks}
    for block in blocks:
        for branch in block.get("branches", []):
            target = branch.get("target")
            if isinstance(target, int) and fn["body"] <= target <= max_end:
                cuts.add(target)
    cuts = sorted(cuts)
    end_index = len(cuts)

    def block_at(addr: int) -> dict | None:
        for block in blocks:
            if block["start"] <= addr < block["end"]:
                return block
        return None

    out: list[dict] = []
    pending_points: list[int] = []
    unsupported_count = 0
    for position, cut in enumerate(cuts):
        end = cuts[position + 1] if position + 1 < len(cuts) else None
        block = block_at(cut)
        if block is None:
            out.append({"start": f"0x{cut:05x}", "ops": [], "next": position + 1,
                        "branch": None, "end_day": False})
            continue
        ops: list[dict] = []
        for call in sorted(block.get("calls", []), key=lambda c: c["addr"]):
            if call["addr"] < cut:
                continue
            if end is not None and call["addr"] >= end:
                continue
            call_name = call["name"]
            args = [a.get("value") for a in call.get("args", []) if a.get("kind") == "const"]
            if call_name in events:
                ops.append({"op": "event", "event": call_name,
                            "scene": events[call_name]["scene"],
                            "addr": f"0x{call['addr']:05x}"})
            elif call_name in subflows:
                ops.append({"op": "subflow", "flow": f"{name}_{call_name.lower()}",
                            "name": call_name, "addr": f"0x{call['addr']:05x}"})
            elif call_name == "NextTime":
                ops.append({"op": "next_time", "addr": f"0x{call['addr']:05x}"})
            elif call_name == "SetEventPoint":
                point = args[0] if args else None
                ops.append({"op": "set_point", "value": point,
                            "addr": f"0x{call['addr']:05x}"})
                if isinstance(point, int):
                    pending_points.append(point)
            elif call_name == "ViewMap":
                ops.append({"op": "view_map", "map": args[0] if args else 0,
                            "points": pending_points[:], "addr": f"0x{call['addr']:05x}"})
                pending_points = []
            elif call_name in DAY_EFFECTS:
                ops.append({"op": "effect", "call": call_name, "args": args,
                            "addr": f"0x{call['addr']:05x}"})
            elif call_name in DAY_UI_IGNORE:
                if call_name in ("SetCoffeeBreak", "ViewCoffeeBreak"):
                    ops.append({"op": "ui", "call": call_name, "args": args,
                                "addr": f"0x{call['addr']:05x}",
                                "reason": "coffee-break transition is owned by the VN/day-flow UI"})
            else:
                unsupported_count += 1
                ops.append({"op": "unsupported", "call": call_name, "args": args,
                            "addr": f"0x{call['addr']:05x}",
                            "reason": "day-flow call is outside the decoded VM/UI set"})
        branch = None
        at_block_end = end is None or end >= block["end"]
        next_index = position + 1 if position + 1 < len(cuts) else end_index
        if at_block_end and block.get("branches"):
            raw = block["branches"][-1]
            target = raw.get("target")
            target_index = cuts.index(target) if target in cuts else end_index
            if raw["op"] == "jump":
                branch = {"condition": None, "when_true": target_index,
                          "when_false": target_index, "addr": f"0x{raw['addr']:05x}",
                          "op": "jump"}
            else:
                cond = raw.get("condition")
                condition_unresolved = False
                if cond is None:
                    getter = None
                    for call in sorted(block.get("calls", []), key=lambda c: c["addr"]):
                        if call["addr"] < raw["addr"] and call["name"] in (
                                "GetChiAllParamOver", "GetChiMostParam", "GetCurrentCloth"):
                            getter = call
                    if getter is not None:
                        cond = {"kind": "call", "name": getter["name"],
                                "args": [a.get("value") for a in getter.get("args", [])
                                         if a.get("kind") == "const"]}
                    else:
                        condition_unresolved = True
                if raw["op"] == "jump_if_zero":
                    when_true, when_false = next_index, target_index
                else:
                    when_true, when_false = target_index, next_index
                branch = {"condition": cond, "when_true": when_true,
                          "when_false": when_false, "addr": f"0x{raw['addr']:05x}",
                          "op": raw["op"], "condition_unresolved": condition_unresolved}
        end_day = branch is None and next_index >= end_index
        out.append({"start": f"0x{cut:05x}", "ops": ops, "next": None if branch else next_index,
                    "branch": branch, "end_day": end_day})
    import re as _re
    if _re.fullmatch(r"day(?:0[2-9]|1[0-4])", name) and out:
        out[0]["ops"].insert(0, {"op": "event", "event": "DailyTraining",
                                 "scene": "vm_DailyTraining",
                                 "addr": "synthetic:daily_training"})
    return {"entry": 0, "blocks": out, "unsupported": unsupported_count}


def build_day_flows(disasm: dict, events: dict[str, dict]) -> dict[str, dict]:
    subflows = {"Morning", "Noon", "Evening"}
    flows: dict[str, dict] = {}
    for name, row in sorted(disasm["days"].items()):
        if name == "day15" or name not in disasm["functions"]:
            continue
        fn = disasm["functions"][name]
        flows[name] = compile_day_flow(name, fn, events, subflows)
        flows[name]["returns"] = False
        if name == "day08":
            for sub in sorted(subflows):
                if sub in disasm["functions"]:
                    flow = compile_day_flow(f"{name}_{sub.lower()}", disasm["functions"][sub],
                                            events, set())
                    flow["returns"] = True
                    flows[f"{name}_{sub.lower()}"] = flow
    return flows


def build_selects(disasm: dict, corpus: dict) -> dict[str, dict]:
    selects = {}
    for name, row in sorted(disasm["selects"].items()):
        options = []
        for index, text_id in enumerate(row.get("option_text_ids") or []):
            text = resolve_text(text_id, corpus)
            options.append({"index": index, "text_id": text_id, **text})
        selects[name] = {
            "status": row.get("status"),
            "entry": row.get("entry"),
            "body": row.get("body"),
            "select_addr": row.get("select_addr"),
            "option_text_ids": row.get("option_text_ids") or [],
            "options": options,
            "events": row.get("options") or [],
        }
    return selects


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--verify", action="store_true")
    args = parser.parse_args()

    disasm = json.loads(DISASM.read_text(encoding="utf-8"))
    corpus = json.loads(CORPUS.read_text(encoding="utf-8"))
    audio = json.loads(AUDIO.read_text(encoding="utf-8"))
    rom_bytes = ROM.read_bytes()
    sound_table = load_sound_table(rom_bytes)
    gfx_table = load_graphics_table(rom_bytes)
    face_table = load_face_table(rom_bytes)
    cloth_table = load_cloth_table(rom_bytes)
    chi_reactions = build_chi_reactions(disasm, corpus, audio)
    events = build_events(disasm, corpus, audio, sound_table, chi_reactions, gfx_table,
                          face_table, cloth_table)
    days = build_days(disasm, events)
    day_flows = build_day_flows(disasm, events)
    for flow_name, flow in day_flows.items():
        if flow_name in days:
            days[flow_name]["flow"] = flow
    # Day8's Morning/Noon/Evening are callable subflows rather than days.
    # Keep them in a top-level map so the scene builder can embed them beside
    # the day08 entry flow instead of dropping them from the generated data.
    selects = build_selects(disasm, corpus)
    endings = disasm.get("endings", [])
    payload = {
        "format": 1,
        "source": {
            "disasm": "res://data/event_script_disasm.json",
            "rom": disasm["source"]["rom"],
            "opcode_table": disasm["source"]["opcode_table"],
            "symbol_table": disasm["source"]["symbol_table"],
            "bytecode_base_file": disasm["source"]["bytecode_base_file"],
            "vm_loop": disasm["source"]["vm_loop"],
            "text_table": disasm["source"]["text_table"],
            "sound_table": "0x093074",
            "sound_table_entries": len(sound_table),
            "graphics_table": "0x9103c",
            "draw_bg_base": DRAW_BG_BASE,
            "draw_event_bg_base": DRAW_EVENT_BG_BASE,
            "face_table": f"0x{FACE_TABLE:05x}",
            "cloth_table": f"0x{CLOTH_TABLE:05x}",
        },
        "sound_table": sound_table,
        "chi_reactions": chi_reactions,
        "events": events,
        "days": days,
        "day_flows": day_flows,
        "selects": selects,
        "endings": endings,
        "stats": {
            "events": len(events),
            "events_000_087": sum(1 for n in events if n.startswith("Event0")),
            "events_missing": disasm["stats"]["events_missing"],
            "days": len(days),
            "days_with_events": sum(1 for d in days.values() if d.get("events")),
            "day_flows": len(day_flows),
            "flow_blocks": sum(len(f["blocks"]) for f in day_flows.values()),
            "flow_unsupported": sum(f.get("unsupported", 0) for f in day_flows.values()),
            "flow_events": sum(1 for f in day_flows.values() for b in f["blocks"]
                               for op in b.get("ops", []) if op.get("op") == "event"),
            "selects": len(selects),
            "endings": len(endings),
            "chi_reactions": len(chi_reactions),
            "chi_reaction_events": sum(len(row.get("events", [])) for row in chi_reactions.values()),
            "chi_unknown": sum(1 for row in chi_reactions.values()
                               if row.get("resolution") == "unresolved_body"),
            "face_calls": sum(len(e["resources"]["face"]) for e in events.values()),
            "face_unique": len({r["index"] for e in events.values() for r in e["resources"]["face"]}),
            "face_unknown": sum(1 for e in events.values() for r in e["resources"]["face"]
                                if r.get("resolution") == "unknown"),
            "cloth_calls": sum(len(e["resources"]["cloth"]) for e in events.values()),
            "cloth_unique": len({r["index"] for e in events.values() for r in e["resources"]["cloth"]}),
            "cloth_unknown": sum(1 for e in events.values() for r in e["resources"]["cloth"]
                                 if r.get("resolution") == "unknown"),
            "background_calls": sum(len(e["resources"]["background"]) for e in events.values()),
            "background_unknown": sum(1 for e in events.values() for r in e["resources"]["background"]
                                      if r.get("resolution") == "unknown"),
            "background_dummy": sum(1 for e in events.values() for r in e["resources"]["background"]
                                    if r.get("resolution") == "rom_dummy_verified"),
        },
    }
    if args.verify:
        problems = []
        if not (80 <= len(events) <= 140):
            problems.append(f"event count {len(events)} outside expected range")
        if len(days) != 15:
            problems.append(f"days {len(days)} != 15")
        if len(selects) != 15:
            problems.append(f"selects {len(selects)} != 15")
        if [e["number"] for e in endings] != list(range(1, 11)):
            problems.append("ending numbers are not 1..10")
        if len(sound_table) < 20:
            problems.append(f"sound table only {len(sound_table)} entries")
        if len(chi_reactions) != 10:
            problems.append(f"Chi helper definitions {len(chi_reactions)} != 10")
        for name in ("AddChiParam0", "AddChiParam1", "AddChiParam2", "AddChiParam3",
                     "AddChiParamDown", "AddChiParamData0", "AddChiParamData1",
                     "AddChiParamData2", "AddChiParamData3", "AddChiParamDataDown"):
            row = chi_reactions.get(name)
            if row is None:
                problems.append(f"missing Chi helper definition {name}")
            elif row.get("resolution") != "body_events_verified" or not row.get("events"):
                problems.append(f"{name}: helper body has no verified event sequence")
        for name, event in events.items():
            if not event["texts"]:
                problems.append(f"{name}: no Print calls")
            for text in event["texts"]:
                if text["status"] != "resolved":
                    problems.append(f"{name}: unresolved text id {text['text_id']}")
            for node in event["nodes"]:
                if node.get("type") == "say" and "line" not in node and "text" not in node:
                    problems.append(f"{name}: say node without line/text")
                effect = node.get("vm_effect")
                if isinstance(effect, dict) and effect.get("kind") == "chi_reaction":
                    if effect.get("resolution") != "body_events_verified" or not effect.get("events"):
                        problems.append(f"{name}: Chi reaction has no executable event sequence")
            for row in event["resources"]["bgm"]:
                if row.get("index") == 0:
                    if row.get("semantic") != "stop":
                        problems.append(f"{name}: PlayMusic(0) is not stop")
                elif not row.get("table_entry") or not row.get("available"):
                    problems.append(f"{name}: BGM {row.get('index')} not resolved by 0x93074")
            for row in event["resources"]["background"]:
                res = row.get("resolution")
                if res not in ("rom_table_verified", "rom_dummy_verified"):
                    problems.append(f"{name}: background {row.get('call')}({row.get('index')}) resolution={res}")
                elif res == "rom_table_verified":
                    pair = row.get("asset_pair")
                    if not row.get("available") or not isinstance(pair, list) or len(pair) != 2:
                        problems.append(f"{name}: background {row.get('call')}({row.get('index')}) invalid pair={pair}")
            for row in event["resources"]["face"]:
                if row.get("resolution") != "rom_table_verified" or not row.get("available"):
                    problems.append(f"{name}: face {row.get('index')} resolution={row.get('resolution')}")
                elif not isinstance(row.get("asset_pair"), list) or len(row["asset_pair"]) != 2:
                    problems.append(f"{name}: face {row.get('index')} invalid pair")
            for row in event["resources"]["cloth"]:
                if row.get("resolution") != "rom_table_verified" or not row.get("available"):
                    problems.append(f"{name}: cloth {row.get('index')} resolution={row.get('resolution')}")
                elif not isinstance(row.get("asset_pair"), list) or len(row["asset_pair"]) != 2:
                    problems.append(f"{name}: cloth {row.get('index')} invalid pair")
        for name, day in days.items():
            if name == "day15":
                continue
            if not day.get("events"):
                problems.append(f"{name}: no Event calls")
            for event_row in day.get("events", []):
                if event_row.get("event") not in events:
                    problems.append(f"{name}: target {event_row.get('event')} absent from events")
        for name, flow in day_flows.items():
            indices = range(len(flow["blocks"]))
            if not flow["blocks"]:
                problems.append(f"day flow {name}: no blocks")
            for position, block in enumerate(flow["blocks"]):
                for op in block.get("ops", []):
                    if op.get("op") == "event" and op.get("event") not in events:
                        problems.append(f"day flow {name}: event {op.get('event')} absent")
                    if op.get("op") == "unsupported":
                        problems.append(f"day flow {name}: unsupported {op.get('call')} at {op.get('addr')}")
                limit = len(flow["blocks"])
                target = block.get("next")
                if target is not None and not (0 <= target <= limit):
                    problems.append(f"day flow {name}: next {target} outside blocks")
                branch = block.get("branch")
                if branch:
                    for key in ("when_true", "when_false"):
                        if not (0 <= branch[key] <= limit):
                            problems.append(f"day flow {name}: {key} {branch[key]} outside blocks")
        for required in ("day01", "day02"):
            flow = day_flows.get(required)
            if not flow:
                problems.append(f"day flow {required}: missing")
                continue
            events_in_flow = [op["event"] for block in flow["blocks"]
                              for op in block.get("ops", []) if op.get("op") == "event"]
            expected = (["Event000", "Event001", "Event002"] if required == "day01"
                        else ["Event300", "Event003", "Event004", "Event005"])
            for event_name in expected:
                if event_name not in events_in_flow:
                    problems.append(f"day flow {required}: missing {event_name}")
        for name, sel in selects.items():
            if not sel["option_text_ids"]:
                problems.append(f"{name}: no Select option ids")
            for opt in sel["options"]:
                if opt["status"] != "resolved":
                    problems.append(f"{name}: unresolved option text id {opt['text_id']}")
        if problems:
            for problem in problems:
                print("EVENT_VM_DATA_PROBLEM", problem)
            return 1
        print("EVENT_VM_DATA_OK")
        print(json.dumps(payload["stats"], ensure_ascii=False))
        return 0

    OUT.write_text(json.dumps(payload, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"wrote {OUT} ({OUT.stat().st_size} bytes)")
    print(json.dumps(payload["stats"], ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
