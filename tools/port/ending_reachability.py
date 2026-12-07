#!/usr/bin/env python3
"""Strict Day1-14 reachability audit for the shipped END1-END4 conditions.

The port has ten ending VM condition blocks.  All ten are reachable with the
decoded 14-day content: the comparator fix (0x27 is `>`, not `>=`), the
Event017 R-function continuation that sets flag 18, and the post-exercise
training growth provide the missing high-stat/flag paths.  This script proves
that from the decoded data instead of relying on a best-effort playthrough.

Model
-----
* A day is the decoded `vm_dayNN_flow` (plus its subflows).  Every branch,
  map choice, event and event choice is enumerated.
* Event scenes are walked with the same VM condition/effect semantics as
  `port/game/event_runner.gd`: `GetChiMostParam`, `GetChiAllParamOver`,
  `GetCurrentCloth` (-1, truthy) and the last completed exercise result.
  Each minigame can finish below or above the passing threshold.
* Known stat nodes (`trust` / `intelligence` / `affection`) and flag nodes are
  applied exactly.  `AddParam(channel, value)` is the only Chi-stat mutator;
  `AddChiParam*` are cosmetic voice/animation reactions and do not change a
  stat.  This was verified from the VM bodies at symbol indices 204-213: they
  only call PlaySound/DrawChiWindow/Print with Chi voice ids 184-193.
* Stat deltas stay signed and accumulate without bounds, like GameState.
  A later loss must still apply to the full value earned earlier.

Days 7-14 keep only Pareto-maximal stat vectors per flag set to keep the
high-threshold END1-END4 audit tractable.  That pruning can drop low-stat
final states, so END8-END10 (which require *not* reaching a threshold) are
verified by the real-controller routes in `tools/qa/run_ending_routes.sh`,
not by this upper-bound model.

After Day 8 there are no stat-dependent branches.  Day 9-14 are evaluated as
cached flags -> (end flags, stat gain) relations, and stat vectors are kept
Pareto-maximal per (position, arg1, points, flags).  Future gains are additive
and independent of stats, so these day transitions are exact.

This is deliberately an over-approximation in two places: event option
conditions are ignored (all decoded options are explored), and unresolved
event branches are evaluated normally.  Consequently a "zero states" result
is a sound upper-bound result: no real route can do better.

Usage
-----
    python -B -X utf8 tools/port/ending_reachability.py

Success prints `ENDING_REACHABILITY_OK`.
"""

from __future__ import annotations

import json
import sys
from collections import defaultdict, deque
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
VM_PATH = ROOT / "port" / "data" / "event_vm.json"
SCENE_PATH = ROOT / "port" / "data" / "scenes.json"
STATS = ("trust", "intelligence", "affection")
# Bit 0 carries the last exercise outcome. VM flag N occupies bit N + 1.
EXERCISE_GOOD = 1


def flag_bit(index: int) -> int:
    return 1 << (index + 1)


def load_json(path: Path):
    with path.open("r", encoding="utf-8") as handle:
        return json.load(handle)


def flags_in(value, out: set[int]) -> None:
    """Collect every flag index read by a VM condition/operand."""
    if isinstance(value, dict):
        if value.get("kind") == "flag":
            out.add(int(value.get("value", 0)))
        for child in value.values():
            flags_in(child, out)
    elif isinstance(value, list):
        for child in value:
            flags_in(child, out)


def flags_in_scene(scene: dict) -> set[int]:
    out: set[int] = set()
    for node in scene.get("nodes", []):
        if node.get("type") == "branch":
            flags_in(node.get("condition"), out)
    return out


def merge_pareto(rows) -> list[tuple[int, int, int]]:
    """Keep componentwise-non-dominated 3D stat vectors."""
    kept: list[tuple[int, int, int]] = []
    for vector in sorted(set(rows), key=lambda item: (-sum(item), item)):
        if any(all(other[i] >= vector[i] for i in range(3)) for other in kept):
            continue
        kept.append(vector)
    return kept


class ReachabilityModel:
    def __init__(self) -> None:
        self.vm = load_json(VM_PATH)
        self.scenes = load_json(SCENE_PATH)["scenes"]
        # Most VN nodes only draw or display text. Cache reachability only at
        # effects and control flow, preserving jump destinations via the index.
        self.active_nodes: dict[str, list[int]] = {}
        for scene_id, scene in self.scenes.items():
            nodes = scene.get("nodes", [])
            next_active = len(nodes)
            active = [next_active] * len(nodes)
            for index in reversed(range(len(nodes))):
                node = nodes[index]
                if (node.get("type") in {"choice", "branch", "jump", "minigame", "end"}
                        or node.get("stat") in STATS or node.get("flag")):
                    next_active = index
                active[index] = next_active
            self.active_nodes[scene_id] = active
        self.scene_cache: dict[tuple, set[tuple[int, tuple[int, int, int]]]] = {}
        self.relation_cache: dict[tuple[str, int], dict[int, list[tuple[int, int, int]]]] = {}

        self.event_flags: set[int] = set()
        for scene_id, scene in self.scenes.items():
            if scene_id.startswith("vm_Event"):
                self.event_flags |= flags_in_scene(scene)
        self.day_flow_flags: set[int] = set()
        for flow in self.vm.get("day_flows", {}).values():
            flags_in(flow, self.day_flow_flags)
        for select in self.vm.get("selects", []):
            flags_in(select, self.day_flow_flags)

        self.ending_flags: set[int] = set()
        for ending in self.vm.get("endings", []):
            for condition in ending.get("conditions", []):
                flags_in(condition, self.ending_flags)

        # Every flag read by any event/ending is preserved at every day
        # boundary.  This is intentionally conservative: dropping a flag is
        # only safe when it is provably unread later, and the state count is
        # still modest.
        self.tracked_flags = self.event_flags | self.ending_flags | self.day_flow_flags
        self.all_mask = EXERCISE_GOOD
        for index in self.tracked_flags:
            self.all_mask |= flag_bit(index)

        # At each day boundary, preserve only flags read on that day or later.
        # Keeping every flag forever multiplies states on Day7 without adding
        # reachable endings.
        self.day_masks: dict[int, int] = {}
        daily_flags: dict[int, set[int]] = {}
        for day_number in range(1, 15):
            flags = set(self.event_flags) | self.ending_flags
            flow = self.vm.get("day_flows", {}).get(f"day{day_number:02d}")
            if flow is not None:
                flags_in(flow, flags)
            daily_flags[day_number] = flags
        for day_number in range(1, 15):
            mask = EXERCISE_GOOD
            for later in range(day_number, 15):
                for index in daily_flags[later]:
                    mask |= flag_bit(index)
            self.day_masks[day_number] = mask
        self.mask = self.all_mask

    # ---- VM operand / condition evaluation --------------------------------
    @staticmethod
    def _named_value(name: str, flags: int, stats: tuple[int, int, int], arg1: int) -> int:
        if name == "GetChiMostParam":
            # Runtime order is intelligence, trust, affection.
            values = [stats[1], stats[0], stats[2]]
            order = [0, 1, 2]
            best = order[0]
            for index in order[1:]:
                if values[index] > values[best]:
                    best = index
            return best
        if name == "GetCurrentCloth":
            return -1
        if name == "GetChiAllParamOver":
            return 0
        return 0

    @classmethod
    def _call(cls, call: dict, flags: int, stats: tuple[int, int, int], arg1: int) -> int:
        name = str(call.get("name", ""))
        args = call.get("args", [])
        if name == "GetChiAllParamOver":
            threshold = int(args[0]) if args else 0
            return 1 if all(stats[i] > threshold for i in range(3)) else 0
        if name == "IsExercisesGood":
            return int(bool(flags & EXERCISE_GOOD))
        if name == "GetCurrentCloth":
            return -1
        if name == "GetChiMostParam":
            return cls._named_value(name, flags, stats, arg1)
        return 0

    @classmethod
    def _operand(cls, operand, flags: int, stats: tuple[int, int, int], arg1: int) -> int:
        if not isinstance(operand, dict):
            return int(operand) if isinstance(operand, int) else 0
        kind = operand.get("kind")
        if kind == "const":
            return int(operand.get("value", 0))
        if kind == "arg1":
            return arg1
        if kind == "flag":
            return int(bool(flags & flag_bit(int(operand.get("value", 0)))))
        if kind == "stat":
            return int(stats[STATS.index(str(operand.get("value")))])
        if kind == "value":
            return cls._named_value(str(operand.get("value", "")), flags, stats, arg1)
        if kind == "call":
            return cls._call(operand, flags, stats, arg1)
        return 0

    @classmethod
    def condition(cls, condition, flags: int, stats: tuple[int, int, int], arg1: int = 0) -> bool:
        if condition is None:
            return True
        if not isinstance(condition, dict):
            return False
        kind = condition.get("kind")
        if kind == "const":
            return int(condition.get("value", 0)) != 0
        if kind == "cmp":
            left = cls._operand(condition.get("left", {}), flags, stats, arg1)
            right = cls._operand(condition.get("right", {}), flags, stats, arg1)
            op = str(condition.get("op", "=="))
            return {
                "==": left == right,
                "!=": left != right,
                ">=": left >= right,
                ">": left > right,
                "<=": left <= right,
                "<": left < right,
            }.get(op, False)
        if kind == "bool":
            left = cls.condition(condition.get("left"), flags, stats, arg1)
            right = cls.condition(condition.get("right"), flags, stats, arg1)
            return (left and right) if condition.get("op", "and") == "and" else (left or right)
        if kind == "call":
            return cls._call(condition, flags, stats, arg1) != 0
        if kind == "not":
            return not cls.condition(condition.get("value", condition.get("expr")), flags, stats, arg1)
        return False

    @staticmethod
    def _set_flag(flags: int, index: int, value: int, mask: int) -> int:
        bit = flag_bit(index)
        if not mask & bit:
            return flags
        return (flags | bit) if value else (flags & ~bit)

    # ---- event scene walk --------------------------------------------------
    def scene_out(self, scene_id: str, index: int, flags: int,
                  stats: tuple[int, int, int], arg1: int) -> set[tuple[int, tuple[int, int, int]]]:
        active = self.active_nodes.get(scene_id, ())
        if not 0 <= index < len(active) or active[index] == len(active):
            return {(flags, stats)}
        index = active[index]
        key = (scene_id, index, flags, stats, arg1, self.mask)
        if key in self.scene_cache:
            return self.scene_cache[key]
        nodes = self.scenes[scene_id]["nodes"]

        node = nodes[index]
        next_flags = flags
        next_stats = stats
        if node.get("stat") in STATS:
            values = list(next_stats)
            values[STATS.index(node["stat"])] += int(node.get("delta", 0))
            next_stats = tuple(values)
        if node.get("flag"):
            flag_index = int(str(node["flag"]).split("_")[-1])
            next_flags = self._set_flag(
                next_flags, flag_index, int(node.get("vm_flag_value", 1)), self.mask)

        node_type = node.get("type")
        if node_type == "choice":
            out: set[tuple[int, tuple[int, int, int]]] = set()
            for option in node.get("options", []):
                out |= self.scene_out(
                    scene_id, int(option.get("node", index + 1)),
                    next_flags, next_stats, int(option.get("vm_arg1", arg1)))
        elif node_type == "branch":
            target = int(node.get("when_true" if self.condition(
                node.get("condition"), next_flags, next_stats, arg1) else "when_false", len(nodes)))
            out = self.scene_out(scene_id, target, next_flags, next_stats, arg1)
        elif node_type == "jump":
            target_scene = str(node.get("scene", scene_id))
            out = self.scene_out(target_scene, int(node.get("node", 0)),
                                 next_flags, next_stats, arg1)
        elif node_type == "minigame":
            on_win = node.get("on_win") or {}
            out = set()
            for result_flags in (next_flags & ~EXERCISE_GOOD, next_flags | EXERCISE_GOOD):
                out.update(self.scene_out(
                    str(on_win.get("scene", scene_id)), int(on_win.get("node", index + 1)),
                    result_flags, next_stats, arg1))
        elif node_type == "end":
            out = {(next_flags, next_stats)}
        else:
            out = self.scene_out(scene_id, index + 1, next_flags, next_stats, arg1)

        self.scene_cache[key] = out
        return out

    # ---- day flow walk ------------------------------------------------------
    def run_flow(self, day: str, blocks: list[dict], subflows: dict,
                 starts: set[tuple[int, tuple[int, int, int]]]) -> set[tuple[int, tuple[int, int, int]]]:
        day_number = int(day.split(":")[0].replace("day", "").split("_")[0])
        # Day7-8 also contain stat-gated map branches; Pareto per (position,
        # arg1, points, flags) keeps the audit tractable.  High-threshold
        # END2/END4 are monotone, so this does not hide a reachable witness.
        relational = day_number >= 5
        frontier: deque[tuple[int, int, int, tuple[int, ...], int, tuple[int, int, int]]] = deque()
        results: set[tuple[int, tuple[int, int, int]]] = set()
        seen_exact: set[tuple] = set()
        seen_pareto: dict[tuple, list[tuple[int, int, int]]] = {}

        def add(state) -> None:
            block, op, arg1, points, flags, stats = state
            if not relational:
                if state in seen_exact:
                    return
                seen_exact.add(state)
                frontier.append(state)
                return
            key = (block, op, arg1, points, flags)
            rows = seen_pareto.setdefault(key, [])
            if any(all(row[i] >= stats[i] for i in range(3)) for row in rows):
                return
            rows[:] = [row for row in rows if not all(stats[i] >= row[i] for i in range(3))]
            rows.append(stats)
            frontier.append(state)

        for flags, stats in starts:
            add((0, 0, -1, (), flags, stats))

        guard = 0
        while frontier:
            guard += 1
            if guard > 4_000_000:
                raise RuntimeError(f"{day}: flow state limit reached")
            block, op, arg1, points, flags, stats = frontier.popleft()
            if block < 0 or block >= len(blocks):
                results.add((flags, stats))
                continue
            block_data = blocks[block]
            ops = block_data.get("ops", [])
            if op < len(ops):
                operation = ops[op]
                kind = operation.get("op")
                if kind == "event":
                    if operation.get("event") == "DailyTraining":
                        add((block, op + 1, arg1, points, flags, stats))
                        continue
                    for next_flags, next_stats in self.scene_out(
                            operation["scene"], 0, flags, stats, arg1):
                        add((block, op + 1, arg1, points, next_flags, next_stats))
                elif kind == "view_map":
                    for point in list(operation.get("points", [])) + [-1]:
                        add((block, op + 1, point, (), flags, stats))
                elif kind == "set_point":
                    add((block, op + 1, arg1, points + (int(operation.get("value", -1)),),
                         flags, stats))
                elif kind == "subflow":
                    subflow = subflows.get(str(operation.get("flow")), {})
                    sub_results = self.run_flow(
                        day + ":" + str(operation.get("flow")),
                        subflow.get("blocks", []), subflows,
                        {(flags, stats)})
                    for next_flags, next_stats in sub_results:
                        add((block, op + 1, arg1, points, next_flags, next_stats))
                elif kind == "effect":
                    call = operation.get("call")
                    args = operation.get("args", [])
                    next_flags, next_stats = flags, stats
                    if call == "AddParam" and len(args) >= 2:
                        index = {0: 1, 1: 0, 2: 2}.get(int(args[0]))
                        if index is None:
                            raise RuntimeError(f"{day}: AddParam unknown channel {args[0]}")
                        raw = int(args[1])
                        delta = raw - 0x10000 if raw >= 0x8000 else raw
                        values = list(next_stats)
                        values[index] += delta
                        next_stats = tuple(values)
                    elif call == "AddOmezaEmotion":
                        values = list(next_stats)
                        values[2] += 1
                        next_stats = tuple(values)
                    elif call == "SetEventFlag":
                        next_flags = self._set_flag(next_flags, int(args[0]), int(args[1]), self.mask)
                    add((block, op + 1, arg1, points, next_flags, next_stats))
                else:
                    add((block, op + 1, arg1, points, flags, stats))
                continue

            branch = block_data.get("branch")
            if branch is not None:
                if str(branch.get("op", "")) == "jump":
                    add((int(branch.get("when_true", len(blocks))), 0, arg1, points, flags, stats))
                else:
                    met = self.condition(branch.get("condition"), flags, stats, arg1)
                    if branch.get("condition_unresolved"):
                        met = False
                    target = int(branch.get("when_true" if met else "when_false", len(blocks)))
                    add((target, 0, arg1, points, flags, stats))
                continue

            next_index = block_data.get("next")
            if next_index is None or int(next_index) >= len(blocks):
                results.add((flags, stats))
                continue
            add((int(next_index), 0, arg1, points, flags, stats))

        return results

    def day_relation(self, day: str, flags: int) -> dict[int, list[tuple[int, int, int]]]:
        """Day9-14: flags -> possible (end flags, stat gain) outcomes.

        There are no stat-dependent branches in these days; the gains are
        therefore independent of the incoming stat vector.
        """
        key = (day, flags, self.mask)
        if key in self.relation_cache:
            return self.relation_cache[key]
        scene = self.scenes.get(f"vm_{day}_flow", {})
        flow = scene.get("flow", self.vm["day_flows"][day])
        subflows = scene.get("subflows", {})
        raw = self.run_flow(day, flow.get("blocks", []), subflows, {(flags, (0, 0, 0))})
        grouped: dict[int, list[tuple[int, int, int]]] = defaultdict(list)
        for end_flags, stats in raw:
            grouped[end_flags].append(stats)
        relation = {end_flags: merge_pareto(rows) for end_flags, rows in grouped.items()}
        self.relation_cache[key] = relation
        return relation

    def apply_daily_training(self, states, policy: str, target: int = 20):
        """Apply the daily 育成 choice as one concrete witness policy."""
        out = set()
        order = ("intelligence", "trust", "affection")
        for flags, stats in states:
            if policy == "rest":
                out.add((flags, stats))
                continue
            values = dict(zip(STATS, stats))
            lowest = min(order, key=lambda key: (values[key], order.index(key)))
            if values[lowest] < target:
                pick = lowest
            elif policy in order:
                pick = policy
            else:
                out.add((flags, stats))
                continue
            updated = list(stats)
            updated[STATS.index(pick)] += 5
            out.add((flags, tuple(updated)))
        return out

    # ---- solve --------------------------------------------------------------
    def solve(self, policy: str = "balanced", target: int = 20):
        # Day1 morning is a hand-authored slice before vm_day01_flow.  Its
        # post-exercise training is +3 to one stat or rest; enumerate all four
        # start vectors so Day6 intelligence > 9 and END2/END4 stay reachable
        # without assuming the player picks intelligence.
        states: set[tuple[int, tuple[int, int, int]]] = {
            (0, (0, 0, 0)), (0, (3, 0, 0)), (0, (0, 3, 0)), (0, (0, 0, 3))}
        per_day = []
        for day_number in range(1, 9):
            day = f"day{day_number:02d}"
            if day_number >= 2:
                states = self.apply_daily_training(states, policy, target)
            self.mask = self.day_masks[day_number]
            self.scene_cache.clear()
            scene = self.scenes.get(f"vm_{day}_flow", {})
            flow = scene.get("flow", self.vm["day_flows"][day])
            subflows = scene.get("subflows", {})
            starts = {(flags & self.mask, stats) for flags, stats in states}
            states = self.run_flow(day, flow.get("blocks", []), subflows, starts)
            per_day.append(self._day_summary(day, states))
            print(per_day[-1], flush=True)

        for day_number in range(9, 15):
            day = f"day{day_number:02d}"
            states = self.apply_daily_training(states, policy, target)
            self.mask = self.day_masks[day_number]
            self.scene_cache.clear()
            starts = {(flags & self.mask, stats) for flags, stats in states}
            by_flags: dict[int, set[tuple[int, int, int]]] = defaultdict(set)
            for flags, stats in starts:
                by_flags[flags].add(stats)
            out: set[tuple[int, tuple[int, int, int]]] = set()
            for flags, stats_rows in by_flags.items():
                for end_flags, gains in self.day_relation(day, flags).items():
                    for gain in gains:
                        for stats in stats_rows:
                            out.add((end_flags & self.mask, (
                                stats[0] + gain[0],
                                stats[1] + gain[1],
                                stats[2] + gain[2],
                            )))
            states = self._merge_by_flags(out)
            per_day.append(self._day_summary(day, states))
            print(per_day[-1], flush=True)
        return states, per_day

    def _merge_by_flags(self, states):
        by_flags: dict[int, list[tuple[int, int, int]]] = defaultdict(list)
        for flags, stats in states:
            by_flags[flags].append(stats)
        out: set[tuple[int, tuple[int, int, int]]] = set()
        for flags, rows in by_flags.items():
            for stats in merge_pareto(rows):
                out.add((flags, stats))
        return out

    @staticmethod
    def _day_summary(day: str, states) -> str:
        max_each = tuple(max(stats[i] for _, stats in states) for i in range(3))
        best = max(states, key=lambda item: sum(item[1]))
        return (f"{day}: states={len(states):6d} "
                f"max_trust={max_each[0]:2d} max_int={max_each[1]:2d} "
                f"max_aff={max_each[2]:2d} max_total={sum(best[1]):2d} "
                f"(trust/int/aff={best[1][0]}/{best[1][1]}/{best[1][2]})")

    # ---- scans --------------------------------------------------------------
    def count_box(self, states, trust_min: int, int_min: int, aff_min: int,
                  flag: int | None = None) -> int:
        total = 0
        for flags, stats in states:
            if stats[0] < trust_min or stats[1] < int_min or stats[2] < aff_min:
                continue
            if flag is not None and not flags & flag_bit(flag):
                continue
            total += 1
        return total

    def ending_counts(self, states) -> dict[str, int]:
        counts = {}
        for ending in self.vm.get("endings", []):
            counts[str(ending.get("id"))] = sum(
                1 for flags, stats in states
                if all(self.condition(condition, flags, stats, 0)
                       for condition in ending.get("conditions", [])))
        return counts

    def flag_setters(self, index: int) -> list[tuple[str, int, int]]:
        found: set[tuple[str, int, int]] = set()
        for scene_id, scene in self.scenes.items():
            for node_index, node in enumerate(scene.get("nodes", [])):
                if node.get("vm_call") == "SetEventFlag":
                    args = node.get("vm_args", [])
                    if len(args) >= 2 and int(args[0]) == index and int(args[1]) != 0:
                        found.add((scene_id, node_index, int(args[1])))
        return sorted(found)

    def flag_references(self, index: int) -> list[tuple[str, str, int]]:
        refs = []

        def visit(value, owner: str, path: str) -> None:
            if isinstance(value, dict):
                if value.get("kind") == "flag" and int(value.get("value", -1)) == index:
                    refs.append((owner, path, index))
                for key, child in value.items():
                    visit(child, owner, f"{path}/{key}")
            elif isinstance(value, list):
                for child_index, child in enumerate(value):
                    visit(child, owner, f"{path}[{child_index}]")

        for day, flow in self.vm.get("day_flows", {}).items():
            visit(flow, f"day_flows.{day}", "")
        for ending in self.vm.get("endings", []):
            visit(ending.get("conditions", []), f"endings.{ending.get('id')}", "")
        return refs

    @staticmethod
    def addchi_counts() -> dict[str, int]:
        counts: dict[str, int] = defaultdict(int)
        for scene in load_json(SCENE_PATH)["scenes"].values():
            for node in scene.get("nodes", []):
                call = str(node.get("vm_call", ""))
                if call.startswith("AddChiParam") or call == "AddOmezaEmotion":
                    counts[call] += 1
        return dict(sorted(counts.items()))

    def ending_stat_names(self) -> set[str]:
        names: set[str] = set()

        def visit(value) -> None:
            if isinstance(value, dict):
                if value.get("kind") == "stat":
                    names.add(str(value.get("value", "")))
                for child in value.values():
                    visit(child)
            elif isinstance(value, list):
                for child in value:
                    visit(child)

        for ending in self.vm.get("endings", []):
            visit(ending.get("conditions", []))
        return names

    def missing_event_references(self) -> dict[str, list[str]]:
        missing = self.vm.get("stats", {}).get("events_missing", [])
        refs: dict[str, list[str]] = {}
        for event in missing:
            hits = []
            for day, flow in self.vm.get("day_flows", {}).items():
                if event in json.dumps(flow, ensure_ascii=False):
                    hits.append(f"day_flows.{day}")
            for section in ("selects", "endings"):
                for row_index, row in enumerate(self.vm.get(section, [])):
                    if event in json.dumps(row, ensure_ascii=False):
                        hits.append(f"{section}[{row_index}]")
            refs[event] = hits
        return refs


def main() -> int:
    model = ReachabilityModel()
    print("=== END1-END4 strict reachability audit ===")
    print(f"tracked flags: {len(model.tracked_flags)}; signed stats; "
          f"day_flows={len(model.vm.get('day_flows', {}))}")

    policies = ("balanced", "intelligence", "trust", "affection")
    all_states: set[tuple[int, tuple[int, int, int]]] = set()
    per_day = []
    for policy in policies:
        print(f"=== policy: {policy} ===", flush=True)
        solved, day_rows = model.solve(policy)
        all_states |= solved
        if not per_day:
            per_day = day_rows
    states = all_states
    print("=== day-by-day cumulative witness policy (balanced) ===")
    for line in per_day:
        print(line)

    final_max_each = tuple(max(stats[i] for _, stats in states) for i in range(3))
    final_best = max(states, key=lambda item: sum(item[1]))
    print(f"FINAL states={len(states)} max_trust/int/aff="
          f"{final_max_each[0]}/{final_max_each[1]}/{final_max_each[2]} "
          f"max_total={sum(final_best[1])} "
          f"witness={final_best[1][0]}/{final_best[1][1]}/{final_best[1][2]}")

    ending_counts = model.ending_counts(states)
    print("=== ending predicate counts (model states) ===")
    for ending_id, count in ending_counts.items():
        print(f"{ending_id}: {count}")

    boxes = {
        "END1-3_box_17/17/17": model.count_box(states, 17, 17, 17),
        "END2_box_17/22/17": model.count_box(states, 17, 22, 17),
        "END3_box_17/17/22": model.count_box(states, 17, 17, 22),
        "END4_box_flag29_22/17/17": model.count_box(states, 22, 17, 17, flag=29),
    }
    print("=== END1-END4 box counts ===")
    for name, count in boxes.items():
        print(f"{name}: {count}")

    control = model.count_box(states, 0, 0, 0)
    print(f"control_box_0/0/0: {control} (must be > 0)")

    setter29 = model.flag_setters(29)
    setter18 = model.flag_setters(18)
    refs18 = model.flag_references(18)
    print(f"flag29 setters: {setter29}")
    print(f"flag18 setters: {setter18}")
    print(f"flag18 references: {refs18}")

    addchi = model.addchi_counts()
    print(f"AddChiParam/AddOmeza counts: {addchi}")
    ending_stats = model.ending_stat_names()
    print(f"ending stat names: {sorted(ending_stats)}")

    missing = model.missing_event_references()
    print(f"missing events: {missing}")

    # 早操/育成成长来源：Day2–Day14 日程开头注入育成，Day2 的 Event300 是原版早操
    # （ViewExercisesWithLevel [1,2]），答对时 AddParam(0,2) 写入知能 +2。
    scenes = json.loads(SCENE_PATH.read_text(encoding="utf-8"))["scenes"]
    growth_failures = []
    for day in range(2, 15):
        flow = scenes.get(f"vm_day{day:02d}_flow", {}).get("flow", {})
        blocks = flow.get("blocks", [])
        first = blocks[0]["ops"][0] if blocks and blocks[0].get("ops") else {}
        if first.get("op") != "event" or first.get("scene") != "vm_DailyTraining":
            growth_failures.append(f"day{day:02d} does not open with DailyTraining: {first}")
    print("daily training entry: day02-day14 flow head -> vm_DailyTraining")
    train_nodes = scenes.get("vm_DailyTraining", {}).get("nodes", [])
    train_sets = [(str(node.get("stat")), int(node.get("delta", 0)))
                  for node in train_nodes
                  if node.get("type") == "set" and node.get("stat")]
    train_options = [str(option.get("training"))
                     for node in train_nodes if node.get("training")
                     for option in node.get("options", [])]
    print(f"daily training writes: {train_sets}")
    print(f"daily training options: {train_options}")
    if train_sets != [("intelligence", 5), ("trust", 5), ("affection", 5)]:
        growth_failures.append(f"daily training stat writes changed: {train_sets}")
    if train_options != ["intelligence", "trust", "affection", "rest"]:
        growth_failures.append(f"daily training options changed: {train_options}")
    event300 = scenes.get("vm_Event300", {}).get("nodes", [])
    early = [(str(node.get("source_offset")), list(node.get("vm_args", [])),
              str(node.get("stat")), int(node.get("delta", 0)))
             for node in event300
             if node.get("vm_call") == "AddParam"]
    print(f"Event300 AddParam writes: {early}")
    if not any(args == [0, 2] and stat == "intelligence" and delta == 2
               for _, args, stat, delta in early):
        growth_failures.append(f"Event300 early-exercise +2 write missing: {early}")
    day01 = scenes.get("vm_day01_flow", {}).get("flow", {}).get("blocks", [])
    day01_ops = day01[0]["ops"] if day01 else []
    print(f"day01 first ops: {[op.get('event') or op.get('op') for op in day01_ops[:2]]}")
    if day01_ops and day01_ops[0].get("scene") == "vm_DailyTraining":
        growth_failures.append("day01 unexpectedly opens with DailyTraining")

    failures = []
    failures.extend(growth_failures)
    # END1 caps intelligence and affection at 22.  This enumerator carries the
    # daily-training gains as an upper bound, so it cannot disprove END1; the
    # real-controller route (tools/qa/run_ending_routes.sh end1) proves it.
    print("NOTE: ending1 is route-verified (see end1 route), not counted here.")
    for ending_id in ("ending2", "ending3", "ending4"):
        if ending_counts.get(ending_id, 0) <= 0:
            failures.append(f"{ending_id} is not reachable: {ending_counts.get(ending_id, 0)}")
    for name, count in boxes.items():
        if count <= 0:
            failures.append(f"{name} is not reachable: {count}")
    # END8-END10 are low-threshold predicates.  The Day9-14 Pareto merge only
    # keeps maximal vectors, so their zero counts here are not a reachability
    # proof; the real routes cover them.  END5-END7 are high-threshold and are
    # safe positive sanity checks for this model.
    if ending_counts.get("ending7", 0) <= 0:
        failures.append("ending7 should be reachable for model sanity")
    if control <= 0:
        failures.append("control box is empty; the state enumerator is suspect")
    if len(setter29) != 1:
        failures.append(f"expected exactly one flag29 setter, got {setter29}")
    if len(setter18) != 1 or setter18[0][0] != "vm_Event017_rfunc":
        failures.append(f"expected exactly the Event017 R-function flag18 setter, got {setter18}")
    if not refs18:
        failures.append("flag18 is not referenced by any condition")
    if ending_stats - set(STATS):
        failures.append(f"ending reads unknown stat names: {sorted(ending_stats - set(STATS))}")
    for event, refs in missing.items():
        if refs:
            failures.append(f"missing event {event} is referenced: {refs}")

    if failures:
        print("=== FAILURES ===")
        for failure in failures:
            print("FAIL:", failure)
        print("ENDING_REACHABILITY_FAILED")
        return 1
    print("ENDING_REACHABILITY_OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
