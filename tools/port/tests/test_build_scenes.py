#!/usr/bin/env python3
"""内容编译器测试：合成样本、两条选择路径、无效跳转与确定性。"""
from __future__ import annotations

import copy
import hashlib
import json
import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))

import build_scenes as bs  # noqa: E402

FIXTURE = HERE.parent / "content" / "sample_event.json"

CHI_EXPECTED = {
    "AddChiParam0": [("get_current_cloth", None), ("draw_chi", 3),
                     ("draw_chi_window", None), ("print", 184),
                     ("get_current_cloth", None), ("draw_chi", 2)],
    "AddChiParam1": [("play_sound", "S10"), ("get_current_cloth", None),
                     ("draw_chi", 5), ("draw_chi_window", None),
                     ("print", 185), ("get_current_cloth", None), ("draw_chi", 4)],
    "AddChiParam2": [("play_sound", "S10"), ("get_current_cloth", None),
                     ("draw_chi", 7), ("draw_chi_window", None),
                     ("print", 186), ("get_current_cloth", None), ("draw_chi", 6)],
    "AddChiParam3": [("play_sound", "S31"), ("get_current_cloth", None),
                     ("draw_chi", 9), ("draw_chi_window", None),
                     ("print", 187), ("get_current_cloth", None), ("draw_chi", 8)],
    "AddChiParamDown": [("play_sound", "S11"), ("get_current_cloth", None),
                        ("draw_chi", 11), ("draw_chi_window", None),
                        ("print", 188), ("get_current_cloth", None), ("draw_chi", 10)],
    "AddChiParamData0": [("draw_chi_window", None), ("print", 189)],
    "AddChiParamData1": [("play_sound", "S10"), ("draw_chi_window", None), ("print", 190)],
    "AddChiParamData2": [("play_sound", "S10"), ("draw_chi_window", None), ("print", 191)],
    "AddChiParamData3": [("play_sound", "S31"), ("draw_chi_window", None), ("print", 192)],
    "AddChiParamDataDown": [("play_sound", "S11"), ("draw_chi_window", None), ("print", 193)],
}


def load_fixture() -> dict:
    return json.loads(FIXTURE.read_text(encoding="utf-8"))


def run_path(doc: dict, choice_id: str) -> dict:
    """按运行时支持的节点语义走一遍合成样本，返回终点与状态差。"""
    scene = str(doc["start"])
    node_index = 0
    state = {"affection": 0, "flags": []}
    visited: list[str] = []
    for _ in range(64):
        scene_data = doc["scenes"].get(scene, {})
        nodes = scene_data.get("nodes", [])
        if node_index < 0 or node_index >= len(nodes):
            return {"scene": scene, "node": node_index, "state": state, "visited": visited}
        node = nodes[node_index]
        visited.append(f"{scene}[{node.get('id', node_index)}]")
        node_type = node.get("type", "")
        if node_type == "choice":
            option = next(item for item in node["options"] if item["id"] == choice_id)
            if "stat" in option:
                state[option["stat"]] += int(option.get("delta", 0))
            if "flag" in option:
                state["flags"].append(option["flag"])
            scene = str(option.get("scene", scene))
            node_index = int(option.get("node", 0))
            continue
        if node_type in ("set", "flag"):
            if "stat" in node:
                state[node["stat"]] += int(node.get("delta", 0))
            if "flag" in node:
                state["flags"].append(node["flag"])
            node_index += 1
            continue
        if node_type == "jump":
            scene = str(node.get("scene", scene))
            node_index = int(node.get("node", 0))
            continue
        if node_type in ("end", "map"):
            return {"scene": scene, "node": node_index, "state": state, "visited": visited}
        node_index += 1
    raise AssertionError("合成样本未在执行预算内结束")


class ContentCompilerTest(unittest.TestCase):
    def setUp(self) -> None:
        self.doc = load_fixture()

    def test_sample_document_is_valid(self) -> None:
        problems = bs.validate_document(self.doc, {"lines": []}, source="sample_event.json")
        self.assertEqual([], problems)

    def test_two_choice_paths(self) -> None:
        helped = run_path(self.doc, "help")
        left = run_path(self.doc, "leave")
        self.assertEqual(("sample_map", 0), (helped["scene"], helped["node"]))
        self.assertEqual(("sample_map", 0), (left["scene"], left["node"]))
        self.assertEqual(1, helped["state"]["affection"])
        self.assertEqual(0, left["state"]["affection"])
        self.assertIn("sample_event[add_point]", helped["visited"])
        self.assertNotIn("sample_event[add_point]", left["visited"])

    def test_invalid_jump_reports_file_event_field(self) -> None:
        bad = copy.deepcopy(self.doc)
        bad["scenes"]["sample_event"]["nodes"][0]["options"][0]["scene"] = "missing_scene"
        problems = bs.validate_document(bad, {"lines": []}, source="sample_event.json")
        hits = [p for p in problems
                if p["scene"] == "sample_event" and p["field"] == "options.help.scene"]
        self.assertTrue(hits, problems)
        self.assertEqual("sample_event.json", hits[0]["source"])
        self.assertIn("missing_scene", hits[0]["message"])

    def test_duplicate_node_id(self) -> None:
        bad = copy.deepcopy(self.doc)
        bad["scenes"]["sample_event"]["nodes"][1]["id"] = "question"
        problems = bs.validate_document(bad, {"lines": []}, source="sample_event.json")
        self.assertTrue(any("节点 id 重复" in p["message"] for p in problems), problems)

    def test_empty_choice(self) -> None:
        bad = copy.deepcopy(self.doc)
        bad["scenes"]["sample_event"]["nodes"][0]["options"] = []
        problems = bs.validate_document(bad, {"lines": []}, source="sample_event.json")
        self.assertTrue(any(p["field"] == "options" for p in problems), problems)

    def test_unknown_node_type(self) -> None:
        bad = copy.deepcopy(self.doc)
        bad["scenes"]["sample_event"]["nodes"][1]["type"] = "teleport"
        problems = bs.validate_document(bad, {"lines": []}, source="sample_event.json")
        self.assertTrue(any("未知节点类型" in p["message"] for p in problems), problems)

    def test_missing_audio_id(self) -> None:
        bad = copy.deepcopy(self.doc)
        bad["scenes"]["sample_event"]["nodes"][1]["bgm"] = "B99"
        problems = bs.validate_document(
            bad, {"lines": []},
            audio={"bgm": {"B01"}, "se": set(), "voice": set()},
            source="sample_event.json",
        )
        self.assertTrue(any(p["field"] == "bgm" for p in problems), problems)

    def test_input_free_loop(self) -> None:
        bad = copy.deepcopy(self.doc)
        bad["scenes"]["sample_event"]["nodes"].append(
            {"id": "spin", "type": "jump", "scene": "sample_event", "node": 3})
        problems = bs.validate_document(bad, {"lines": []}, source="sample_event.json")
        self.assertTrue(any("无输入控制流环" in p["message"] for p in problems), problems)

    def test_report_is_deterministic(self) -> None:
        first = bs.serialize(self.doc)
        second = bs.serialize(copy.deepcopy(self.doc))
        self.assertEqual(first, second)
        digest = hashlib.sha256(first.encode("utf-8")).hexdigest()
        self.assertEqual(digest, hashlib.sha256(second.encode("utf-8")).hexdigest())
        coverage = bs.build_coverage(self.doc, {"lines": []}, [], digest)
        self.assertEqual(1, coverage["format"])
        self.assertEqual(3, coverage["totals"]["scenes"])
        self.assertEqual(1, coverage["totals"]["choice"])
        self.assertEqual(1, len(coverage["maps"]))
        self.assertEqual(2, coverage["maps"][0]["enabled"])
        self.assertEqual([], coverage["problems"])

    def test_generated_document_is_deterministic(self) -> None:
        first = bs.serialize(bs.build({"lines": []}, {}))
        second = bs.serialize(bs.build({"lines": []}, {}))
        self.assertEqual(first, second)

    def test_valid_condition_once_and_map_gate(self) -> None:
        doc = copy.deepcopy(self.doc)
        option = doc["scenes"]["sample_event"]["nodes"][0]["options"][0]
        option["condition"] = {"all": [{"flag": "ready"}, {"stat": "affection", "op": ">=", "value": 1}]}
        option["once"] = "sample_help"
        doc["maps"]["sample_map"]["locations"][0]["requires"] = {"day": 1, "period": 1}
        problems = bs.validate_document(doc, {"lines": []}, source="sample_event.json")
        self.assertEqual([], problems)

    def test_invalid_condition_field(self) -> None:
        bad = copy.deepcopy(self.doc)
        bad["scenes"]["sample_event"]["nodes"][0]["options"][0]["condition"] = {"unknown": True}
        problems = bs.validate_document(bad, {"lines": []}, source="sample_event.json")
        self.assertTrue(any(p["field"].endswith("condition") and "未知条件字段" in p["message"] for p in problems), problems)

    def test_invalid_condition_value_and_once(self) -> None:
        bad = copy.deepcopy(self.doc)
        option = bad["scenes"]["sample_event"]["nodes"][0]["options"][0]
        option["condition"] = {"stat": "affection", "op": "~", "value": "one"}
        option["once"] = ""
        problems = bs.validate_document(bad, {"lines": []}, source="sample_event.json")
        fields = [p["field"] for p in problems]
        self.assertTrue(any(field.endswith("condition.op") for field in fields), problems)
        self.assertTrue(any(field.endswith("condition.value") for field in fields), problems)
        self.assertTrue(any(field.endswith("options.help.once") for field in fields), problems)

    def test_generated_node_ids_are_unique_and_stable(self) -> None:
        first = bs.build({"lines": []}, {})
        second = bs.build({"lines": []}, {})
        self.assertEqual(1, first["content_version"])
        first_ids = []
        for scene_id, scene in first["scenes"].items():
            ids = [str(node.get("id", "")) for node in scene.get("nodes", [])]
            self.assertTrue(all(ids), f"{scene_id} 有节点缺少稳定 id")
            self.assertEqual(len(ids), len(set(ids)), f"{scene_id} 节点 id 重复")
            first_ids.extend(f"{scene_id}/{node_id}" for node_id in ids)
        second_ids = []
        for scene_id, scene in second["scenes"].items():
            second_ids.extend(f"{scene_id}/{node.get('id', '')}" for node in scene.get("nodes", []))
        self.assertEqual(first_ids, second_ids)
        prologue = first["scenes"]["prologue"]["nodes"]
        self.assertEqual("say:AOCJ:0004f44c", prologue[0]["id"])

    def test_days_come_from_vm_day_functions(self) -> None:
        doc = bs.build({"lines": []}, {})
        self.assertEqual([str(i) for i in range(1, 15)], list(doc["days"]))
        for day in range(1, 15):
            row = doc["days"][str(day)]
            self.assertEqual("vm_decoded", row["status"])
            self.assertEqual(f"vm_day{day:02d}", row["scene"])
            self.assertTrue(row["events"], f"day{day:02d} 没有 VM Event 调用")
            self.assertTrue(row["entry"].startswith("0x"))
        self.assertEqual("vm_day01", doc["days"]["1"]["scene"])
        self.assertEqual("0x0ad48", doc["days"]["1"]["entry"])
        self.assertEqual("vm_Event000", doc["days"]["1"]["events"][0]["scene"])
        self.assertIn("Event207", [row["event"] for row in doc["days"]["8"]["events"]])

    def test_vm_event_scene_keeps_print_and_effect_addresses(self) -> None:
        doc = bs.build({"lines": []}, {})
        scene = doc["scenes"]["vm_Event000"]
        self.assertEqual("0x08136", scene["vm"]["entry"])
        says = [node for node in scene["nodes"] if node.get("type") == "say"]
        self.assertTrue(says)
        self.assertTrue(any(node.get("line") and node.get("vm_text_id") == 221 for node in says))
        self.assertTrue(all("source_offset" in node for node in scene["nodes"]))
        event3 = doc["scenes"]["vm_Event003"]
        sets = [node for node in event3["nodes"] if node.get("type") == "set"]
        self.assertTrue(sets, "Event003 的 VM 调用没有 set 效果")
        self.assertEqual("flag_0", sets[0]["flag"])
        self.assertEqual(1, sets[0]["vm_flag_value"])
        event2 = doc["scenes"]["vm_Event002"]
        stats = [node for node in event2["nodes"] if node.get("stat") in ("intelligence", "trust", "affection")]
        # AddParam(2, ...) selects the affection slot; AddChiParamN is only
        # the following Chi voice reaction and must not create a stat node.
        self.assertEqual(["affection", "affection"], [node["stat"] for node in stats])
        self.assertEqual([1, 2], [node["delta"] for node in stats])
        event303 = doc["scenes"]["vm_Event303"]
        money = [node for node in event303["nodes"] if node.get("type") == "set" and "money" in node]
        self.assertTrue(money)
        self.assertIn(10, [node["money"] for node in money])
        bgm = [node for node in scene["nodes"] if node.get("bgm") == "B17"]
        self.assertTrue(bgm)
        self.assertEqual("B17_BGM17", bgm[0]["table_entry"])

    def test_chi_helper_bodies_are_executable_and_fully_resolved(self) -> None:
        root = HERE.parents[2]
        data = json.loads((root / "port" / "data" / "event_vm.json").read_text(encoding="utf-8"))
        chi = data.get("chi_reactions", {})
        self.assertEqual(set(CHI_EXPECTED), set(chi), "解码数据必须包含 10 个 AddChiParam helper")
        self.assertEqual(0, data["stats"].get("chi_unknown"), "Chi helper 不得再有 unknown")

        def signature(events: list[dict]) -> list[tuple[str, object]]:
            rows = []
            for event in events:
                kind = event["kind"]
                if kind == "play_sound":
                    value = event.get("asset")
                elif kind == "draw_chi":
                    value = event.get("pose")
                elif kind == "print":
                    value = event.get("text_id")
                else:
                    value = None
                rows.append((kind, value))
            return rows

        for name, expected in CHI_EXPECTED.items():
            row = chi[name]
            self.assertNotEqual("unknown", row.get("resolution"))
            self.assertEqual("body_events_verified", row.get("resolution"))
            self.assertEqual(expected, signature(row.get("events", [])), name)

        effects = [effect for event in data["events"].values()
                   for effect in event.get("effects", [])
                   if effect.get("kind") == "chi_reaction"]
        # AddChiParam 调用点补全后由 236 增至 309（2026-12-07 复核）
        self.assertEqual(309, len(effects))
        self.assertTrue(all(effect.get("resolution") == "body_events_verified" for effect in effects))
        target_counts = {"AddChiParam3": 11, "AddChiParamDown": 21,
                         "AddChiParamData0": 1, "AddChiParamData1": 1,
                         "AddChiParamData2": 0, "AddChiParamData3": 2,
                         "AddChiParamDataDown": 2}
        counts = {name: 0 for name in target_counts}
        for effect in effects:
            if effect.get("call") in counts:
                counts[effect["call"]] += 1
        self.assertEqual(target_counts, counts, "点名的调用点必须全部有可执行事件")
        self.assertEqual(38, sum(counts.values()))
        complete = [effect for effect in effects
                    if any(e["kind"] == "play_sound" for e in effect["events"])
                    and any(e["kind"] == "draw_chi_window" for e in effect["events"])
                    and any(e["kind"] == "print" and e.get("zh") for e in effect["events"])]
        self.assertTrue(complete, "至少一个真实调用点必须包含 PlaySound/DrawChiWindow/Print")
        print_events = [e for effect in effects for e in effect["events"]
                        if e["kind"] == "print"]
        print_events += [e for row in chi.values() for e in row.get("events", [])
                         if e["kind"] == "print"]
        self.assertEqual(set(range(184, 194)), {e["text_id"] for e in print_events})
        self.assertTrue(all(e.get("zh") for e in print_events), "184–193 的 Print 文本必须全部解析")
        self.assertEqual(48, data["stats"].get("chi_reaction_events"))
        absent_sound = [e for effect in effects for e in effect["events"]
                        if e["kind"] == "play_sound" and e.get("resolution") == "rom_absent"]
        self.assertTrue(absent_sound and all(e.get("asset") == "S10" for e in absent_sound),
                        "S10 必须保留为显式 rom_absent，而不是猜成别的 SE")
        self.assertTrue(all(not e.get("available") for e in absent_sound))
        self.assertTrue(all("0x92f08" in str(e.get("reason", "")) for e in absent_sound),
                        "rom_absent 必须带 ROM 名称表地址")
        self.assertFalse([e for effect in effects for e in effect["events"]
                          if e["kind"] == "play_sound" and e.get("resolution") == "missing_asset"],
                         "最终树不应再有 missing_asset")

    def test_vm_select_has_text_ids_and_targets(self) -> None:
        doc = bs.build({"lines": []}, {})
        scene = doc["scenes"]["vm_SelectDay01"]
        choice = scene["nodes"][0]
        self.assertEqual("choice", choice["type"])
        self.assertEqual([8861, 8862, 8863], [option["vm_text_id"] for option in choice["options"]])
        self.assertEqual(["vm_Event000", "vm_Event001", "vm_Event002"],
                         [option["scene"] for option in choice["options"]])
        self.assertTrue(all(option["text"] for option in choice["options"]))
        self.assertNotIn("vm_SelectDay15", doc["scenes"], "无 Event 的孤立 SelectDay15 不应生成场景")
        self.assertFalse([sid for sid in doc["scenes"] if "unresolved" in sid],
                         "最终树不应再有 SelectDay 回退场景")

    def test_vm_endings_have_comparison_constants(self) -> None:
        doc = bs.build({"lines": []}, {})
        self.assertEqual(list(range(1, 11)), [row["number"] for row in doc["endings"]])
        end7 = next(row for row in doc["endings"] if row["number"] == 7)
        self.assertIn("flag[101] == 1", end7["condition_text"])
        self.assertIn("trust > 6", end7["condition_text"])
        self.assertIn("intelligence > 6", end7["condition_text"])
        self.assertIn("affection > 6", end7["condition_text"])
        self.assertIn("vm_ending", doc["scenes"])
        self.assertEqual(10, len(doc["scenes"]["vm_ending"]["vm"]["endings"]))

    def test_vm_backgrounds_and_prologue_cgs_are_resolved(self) -> None:
        root = HERE.parents[2]
        vm = json.loads((root / "port" / "data" / "event_vm.json").read_text(encoding="utf-8"))
        bg_rows = [
            row
            for event in vm["events"].values()
            for row in (event.get("resources") or {}).get("background", [])
        ]
        self.assertTrue(bg_rows)
        self.assertFalse([row for row in bg_rows if row.get("resolution") == "unknown"])

        doc = bs.build({"lines": []}, {})
        ev0_nodes = doc["scenes"]["vm_Event000"]["nodes"]
        self.assertTrue(any(n.get("background") == ["01_bg", "BG_motoheya_m"] for n in ev0_nodes))
        self.assertTrue(any(n.get("cg") == ["02_cg", "015_grp00"] for n in ev0_nodes))

        prologue = doc["scenes"]["prologue"]
        self.assertEqual(["02_prologue", "000_pro_grp00"], prologue.get("background"))
        seen_cgs = {tuple(n["cg"]) for n in prologue["nodes"] if "cg" in n}
        seen_bgs = {tuple(n["background"]) for n in prologue["nodes"] if "background" in n}
        for pair in [
            ("02_prologue", "000_pro_grp00"),
            ("02_prologue", "001_pro_grp01"),
            ("02_prologue", "012_pro_grp12"),
            ("02_cg", "015_grp00"),
        ]:
            self.assertIn(pair, seen_cgs)
        for pair in [
            ("01_bg", "BG_motoheya_m"),
            ("01_bg", "BG_koku_m"),
            ("01_bg", "BG_minoheya"),
            ("01_bg", "BG_motoheya_n"),
        ]:
            self.assertIn(pair, seen_bgs)


if __name__ == "__main__":
    unittest.main()
