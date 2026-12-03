#!/usr/bin/env python3
"""Turn the compact VM layer into scenes.json nodes.

The VM layer is authoritative for Event*/day*/SelectDay*/ending.  This module
does not infer anything from text adjacency: every node carries the VM call
address, and every say node carries the Print text id and ROM text offset.
"""
from __future__ import annotations


def _option_text(opt: dict) -> str:
    if opt.get("status") == "resolved":
        return str(opt.get("zh") or opt.get("ja") or f"text {opt.get('text_id')}")
    return f"unknown text {opt.get('text_id')}"


def _event_scene(event: dict) -> dict:
    nodes = list(event.get("nodes") or [])
    return {
        "kind": "vn",
        "title": f"{event.get('entry', '')} · VM",
        "day": 0,
        "period": 0,
        "vm": {
            "entry": event.get("entry"),
            "body": event.get("body"),
            "texts": event.get("texts", []),
            "effects": event.get("effects", []),
            "resources": event.get("resources", {}),
        },
        "nodes": nodes,
    }


def _day_scene(name: str, day: dict, vm: dict) -> dict:
    event_rows = day.get("events") or []
    nodes = []
    if event_rows:
        nodes.append({
            "id": "vm_day_events",
            "type": "vm",
            "resource": "day_events",
            "source_offset": day.get("entry"),
            "events": event_rows,
            "entry": day.get("entry"),
            "body": day.get("body"),
        })
        first = event_rows[0].get("event")
        if first in vm.get("events", {}):
            nodes.append({
                "id": "vm_day_first",
                "type": "jump",
                "scene": vm["events"][first]["scene"],
                "node": 0,
                "vm_selected_event": first,
            })
    if not nodes:
        nodes.append({
            "id": "vm_day_empty",
            "type": "vm",
            "resource": "day_events",
            "source_offset": day.get("entry"),
            "events": event_rows,
            "note": "day has no EventNNN call; see ending entry for epilogue days",
        })
    return {
        "kind": "vn",
        "title": f"{name} · VM",
        "day": int(name[3:]) if name[3:].isdigit() else 0,
        "period": 0,
        "vm": {
            "entry": day.get("entry"),
            "body": day.get("body"),
            "events": event_rows,
        },
        "nodes": nodes,
    }


def _day_flow_scene(name: str, day: dict, all_flows: dict) -> dict:
    flow = day.get("flow") or {}
    subflows = {
        flow_id: subflow
        for flow_id, subflow in all_flows.items()
        if flow_id.startswith(f"{name}_") and subflow.get("returns") is True
    }
    scene = {
        "kind": "day_flow",
        "day": int(name[3:]) if name[3:].isdigit() else 0,
        "period": 0,
        "flow_scene": f"vm_{name}_flow",
        "vm": {
            "entry": day.get("entry"),
            "body": day.get("body"),
            "events": day.get("events", []),
        },
        "flow": flow,
        "nodes": [],
    }
    if subflows:
        scene["subflows"] = subflows
    return scene


def _select_scene(name: str, select: dict, vm: dict) -> dict:
    options = []
    events = select.get("events") or []
    for index, opt in enumerate(select.get("options") or []):
        target = None
        if index < len(events):
            event_name = events[index].get("event")
            if event_name in vm.get("events", {}):
                target = vm["events"][event_name]["scene"]
        if not target:
            # Keep the choice valid even when the VM event is outside the
            # current scene set; the raw VM condition stays in `vm_condition`.
            target = f"vm_{name}_unresolved_{index}"
        options.append({
            "id": f"opt{index}",
            "text": _option_text(opt),
            "scene": target,
            "node": 0,
            "vm_text_id": opt.get("text_id"),
            "vm_event": events[index].get("event") if index < len(events) else None,
            "vm_condition": events[index].get("condition") if index < len(events) else None,
            "vm_condition_text": events[index].get("condition_text") if index < len(events) else None,
        })
    nodes = []
    if options:
        nodes.append({
            "id": f"vm_choice:{name}",
            "type": "choice",
            "prompt": f"{name} · VM",
            "source_offset": select.get("select_addr"),
            "options": options,
        })
    else:
        nodes.append({
            "id": f"vm_choice_empty:{name}",
            "type": "vm",
            "resource": "select",
            "source_offset": select.get("entry"),
            "note": "no Select option text ids decoded",
        })
    return {
        "kind": "vn",
        "title": f"{name} · VM",
        "day": int(name[9:]) if name[9:].isdigit() else 0,
        "period": 0,
        "vm": {
            "entry": select.get("entry"),
            "body": select.get("body"),
            "select_addr": select.get("select_addr"),
            "option_text_ids": select.get("option_text_ids"),
            "events": events,
        },
        "nodes": nodes,
    }


def build_vm_scenes(vm: dict) -> dict[str, dict]:
    scenes: dict[str, dict] = {}
    events = vm.get("events") or {}
    for name, event in sorted(events.items()):
        scenes[event["scene"]] = _event_scene(event)
    for name, day in sorted((vm.get("days") or {}).items()):
        scenes[f"vm_{name}"] = _day_scene(name, day, vm)
        if day.get("flow"):
            scenes[f"vm_{name}_flow"] = _day_flow_scene(name, day, vm.get("day_flows") or {})
    for name, select in sorted((vm.get("selects") or {}).items()):
        scenes[f"vm_{name}"] = _select_scene(name, select, vm)
    # A valid fallback for choices whose event is absent from the ROM symbol
    # table (the three missing Event numbers are documented in event_vm.json).
    for name, select in sorted((vm.get("selects") or {}).items()):
        for index, _opt in enumerate(select.get("options") or []):
            scene_id = f"vm_{name}_unresolved_{index}"
            if scene_id in scenes:
                continue
            scenes[scene_id] = {
                "kind": "vn",
                "title": f"{name} unresolved option {index}",
                "day": 0,
                "period": 0,
                "nodes": [{
                    "id": f"unresolved:{name}:{index}",
                    "type": "vm",
                    "resource": "unresolved_select_target",
                    "note": f"{name} option {index} has no decoded Event target",
                }, {
                    "id": f"unresolved:{name}:{index}:end",
                    "type": "end",
                    "title": "VM select target unresolved",
                    "text": f"{name} option {index}: the VM event target is not in the decoded set.",
                }],
            }
    return scenes


def build_ending_scene(vm: dict) -> dict:
    endings = vm.get("endings") or []
    lines = [f"END{e['number']}: {e.get('condition_text', 'fallback')} @ {e.get('block', '?')}"
             for e in endings]
    return {
        "kind": "vn",
        "title": "VM ending",
        "day": 15,
        "period": 2,
        "vm": {"endings": endings},
        "nodes": [{
            "id": "vm_endings",
            "type": "vm",
            "resource": "endings",
            "endings": endings,
        }, {
            "id": "vm_endings_end",
            "type": "end",
            "title": "VM ending",
            "text": "\n".join(lines) if lines else "no ending conditions decoded",
        }],
    }
