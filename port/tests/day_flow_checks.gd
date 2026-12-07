extends Node
## dayNN VM 日程检查：第 1 天 → 第 2 天、地图行动点、事件内分支数据、冷启动恢复。

const DAY_FLOW := preload("res://game/day_flow.gd")
const EVENT_RUNNER := preload("res://game/event_runner.gd")

var _checks := 0
var _failures := 0


func _ready() -> void:
	await _run()
	print("[day-flow] checks=%d failures=%d" % [_checks, _failures])
	if _failures == 0:
		print("DAY_FLOW_CHECKS_OK")
	else:
		print("DAY_FLOW_CHECKS_FAILED")
	get_tree().quit(0 if _failures == 0 else 1)


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if ok:
		print("[day-flow] PASS ", message)
	else:
		_failures += 1
		printerr("[day-flow] FAIL: ", message)


class FlowProbe:
	var flow: RefCounted
	var events: Array
	var maps: Array
	var finished: Array
	var failures: Array


func _probe() -> FlowProbe:
	var probe := FlowProbe.new()
	probe.events = []
	probe.maps = []
	probe.finished = []
	probe.failures = []
	probe.flow = DAY_FLOW.new()
	# 信号回调只持有弱引用，避免 probe → flow → lambda → probe 的环在退出时泄漏。
	var weak: WeakRef = weakref(probe)
	probe.flow.event_requested.connect(func(scene_id: String, node_index: int, _resuming: bool) -> void:
		var active: FlowProbe = weak.get_ref()
		if active != null:
			active.events.append({"scene": scene_id, "node": node_index}))
	probe.flow.map_requested.connect(func(prompt: String, options: Array) -> void:
		var active: FlowProbe = weak.get_ref()
		if active != null:
			active.maps.append({"prompt": prompt, "options": options}))
	probe.flow.finished.connect(func(day: int) -> void:
		var active: FlowProbe = weak.get_ref()
		if active != null:
			active.finished.append(day))
	probe.flow.failed.connect(func(message: String) -> void:
		var active: FlowProbe = weak.get_ref()
		if active != null:
			active.failures.append(message))
	return probe


func _last_event(probe: FlowProbe) -> String:
	if probe.events.is_empty():
		return ""
	return str(probe.events[-1]["scene"])


func _last_points(probe: FlowProbe) -> Array:
	if probe.maps.is_empty():
		return []
	var point_values: Array = []
	var options: Array = probe.maps[-1]["options"]
	for raw: Variant in options:
		if raw is Dictionary and (raw as Dictionary).has("flow_point"):
			point_values.append(int((raw as Dictionary)["flow_point"]))
	return point_values


func _run() -> void:
	_check(GameState.create_session("日程流程测试") == OK, "建立测试记录")
	GameState.set_day(1, 0)

	# 第 1 天：Event000 → 地图 2 → Event001 → 地图 1 → Event002。
	var day1 := _probe()
	_check(day1.flow.start("day01"), "启动第 1 天日程")
	_check(_last_event(day1) == "vm_Event000", "第 1 天先播 Event000")
	day1.flow.event_finished()
	_check(_last_points(day1) == [2], "Event000 后地图提供行动点 2")
	day1.flow.choose({"vm_arg1": 2})
	_check(_last_event(day1) == "vm_Event001", "行动点 2 进入 Event001")
	day1.flow.event_finished()
	_check(_last_points(day1) == [1], "Event001 后地图提供行动点 1")
	day1.flow.choose({"vm_arg1": 1})
	_check(_last_event(day1) == "vm_Event002", "行动点 1 进入 Event002")
	day1.flow.event_finished()
	_check(day1.finished == [1], "第 1 天在 Event002 后结束")
	_check(not day1.flow.is_active(), "第 1 天结束后 controller 停止")
	_check(GameState.flow_state().is_empty(), "第 1 天结束后清除 flow 状态")

	# 第 2 天：Event300 → 行动点 1/3 → Event003/004 → 行动点 7 → Event005。
	var day2 := _probe()
	_check(day2.flow.start("day02"), "启动第 2 天日程")
	_check(_last_event(day2) == "vm_DailyTraining", "第 2 天先进入每日育成")
	day2.flow.event_finished()
	_check(_last_event(day2) == "vm_Event300", "第 2 天先播 Event300")
	day2.flow.event_finished()
	_check(_last_points(day2) == [1, 3], "Event300 后地图提供行动点 1 和 3")
	var day2_map: Dictionary = day2.maps[-1]
	_check(day2_map["prompt"].contains("第 2 天 · 下午"), "地点选择显示当前日期和时段")
	_check(day2_map["options"][0]["text"] == "咬城崎" and day2_map["options"][1]["text"] == "关预备校",
		"第 2 天多地点选项显示实际目的地")
	day2.flow.choose({"vm_arg1": 1})
	_check(_last_event(day2) == "vm_Event003", "行动点 1 进入 Event003")
	day2.flow.event_finished()
	_check(_last_points(day2) == [7], "Event003 后进入行动点 7")
	day2.flow.choose({"vm_arg1": 7})
	_check(_last_event(day2) == "vm_Event005", "行动点 7 进入 Event005")
	day2.flow.event_finished()
	_check(day2.finished == [2], "第 2 天在 Event005 后结束")

	# 第 2 天另一条地图分支：行动点 3 → Event004。
	var day2b := _probe()
	_check(day2b.flow.start("day02"), "重开第 2 天日程")
	day2b.flow.event_finished()
	day2b.flow.event_finished()
	day2b.flow.choose({"vm_arg1": 3})
	_check(_last_event(day2b) == "vm_Event004", "行动点 3 进入 Event004")

	# Day8 子流程：无 flag48 且参数未过 4 时走 EventOmeza01 →
	# Morning → Noon → Evening；三个子流程都有各自的 ViewMap/NextTime。
	var day8 := _probe()
	_check(day8.flow.start("day08"), "启动第 8 天日程")
	_check(_last_event(day8) == "vm_DailyTraining", "第 8 天先进入每日育成")
	day8.flow.event_finished()
	_check(_last_event(day8) == "vm_EventOmeza01", "第 8 天先播 EventOmeza01")
	day8.flow.event_finished()
	_check(_last_points(day8) == [1, 3], "Morning 子流程提供行动点 1/3")
	day8.flow.choose({"vm_arg1": 1})
	_check(_last_event(day8) == "vm_Event201", "Morning 行动点 1 进入 Event201")
	day8.flow.event_finished()
	_check(_last_points(day8) == [7, 8], "Noon 子流程提供行动点 7/8")
	day8.flow.choose({"vm_arg1": 7})
	_check(_last_event(day8) == "vm_Event203", "Noon 行动点 7 进入 Event203")
	day8.flow.event_finished()
	_check(_last_points(day8) == [1], "Evening 子流程提供行动点 1")
	day8.flow.choose({"vm_arg1": 1})
	_check(_last_event(day8) == "vm_Event206", "Evening 行动点 1 进入 Event206")
	day8.flow.event_finished()
	_check(day8.finished == [8], "第 8 天在三个子流程后结束")
	_check(day8.failures.is_empty(), "第 8 天子流程没有 unsupported 失败")

	# 冷启动：事件中途保存块/op 和事件节点。
	var cold := _probe()
	_check(cold.flow.start("day01"), "冷启动前启动第 1 天")
	cold.flow.event_finished()
	var mid_map := GameState.flow_state()
	_check(mid_map.get("block", -1) == 0 and mid_map.get("op", -1) > 0, "地图选择前保存块/op")
	GameState.checkpoint_position()
	var reloaded := GameState.read_slot(SaveSystem.AUTO_SLOT)
	var reloaded_flow: Dictionary = reloaded.get("flow", {})
	_check(int(reloaded_flow.get("block", -1)) == 0, "自动档保存 flow 块")
	var cold_map := _probe()
	_check(cold_map.flow.start("day01", reloaded_flow), "从自动档恢复地图选择")
	_check(_last_points(cold_map) == [2], "恢复后重新提供行动点 2")
	_check(cold_map.maps[-1]["options"][0]["text"] == "国分寺家", "恢复后显示同一目的地名称")

	var cold_event := _probe()
	_check(cold_event.flow.start("day01"), "冷启动事件测试启动第 1 天")
	GameState.set_flow_state({
		"active": true, "day_name": "day01", "day": 1, "period": 0,
		"block": 0, "op": 1, "arg1": -1, "points": [],
		"event_scene": "vm_Event000", "event_node": 42,
	})
	var saved_event := GameState.flow_state()
	var resumed := _probe()
	_check(resumed.flow.start("day01", saved_event), "从事件中途恢复日程")
	_check(int(resumed.events[-1].get("node", -1)) == 42, "恢复事件节点 42")
	_check(_last_event(resumed) == "vm_Event000", "恢复场景仍是 Event000")

	# 事件内部的 Select/分支必须是图节点，而不是按地址平铺全部支路。
	var event2 := SceneData.scene("vm_Event002")
	var choices := 0
	var branches := 0
	var choice_options := 0
	for node: Dictionary in event2.get("nodes", []):
		if str(node.get("type", "")) == "choice":
			choices += 1
			choice_options = (node.get("options", []) as Array).size()
		elif str(node.get("type", "")) == "branch":
			branches += 1
	_check(choices == 1 and choice_options == 3, "Event002 有 1 个 3 项 Select")
	_check(branches >= 1, "Event002 的 arg1 分支保留为 branch 节点")
	var event300 := SceneData.scene("vm_Event300")
	var minigame: Dictionary = {}
	for node: Dictionary in event300.get("nodes", []):
		if str(node.get("type", "")) == "minigame":
			minigame = node
	_check(not minigame.is_empty(), "Event300 保留小游戏节点")
	_check(str(minigame.get("mode", "")) == "morning_exercise" and int(minigame.get("level", 0)) == 2,
		"Event300 小游戏 mode/level 来自 ViewExercisesWithLevel(1,2)")

	# VM 条件求值：flag/arg1/GetChiAllParamOver/GetChiMostParam。
	var rules = EVENT_RUNNER.new(GameState)
	_check(rules.vm_condition_met({"kind": "cmp", "op": "==",
		"left": {"kind": "arg1", "value": 0}, "right": {"kind": "const", "value": 2}}, 2),
		"arg1 条件按 Select 返回值求值")
	GameState.add_stat("intelligence", 3)
	GameState.add_stat("trust", 5)
	GameState.add_stat("affection", 1)
	_check(not rules.vm_condition_met({"kind": "call", "name": "GetChiAllParamOver", "args": [2]}),
		"GetChiAllParamOver(2) 在感情不超过 2 时为假")
	GameState.add_stat("affection", 3)
	_check(rules.vm_condition_met({"kind": "call", "name": "GetChiAllParamOver", "args": [2]}),
		"GetChiAllParamOver(2) 在智力/信赖/感情都 >2 时为真")
	_check(rules.vm_condition_met({"kind": "cmp", "op": "==",
		"left": {"kind": "value", "value": "GetChiMostParam"},
		"right": {"kind": "const", "value": 1}}),
		"GetChiMostParam 返回最高项（信赖=1）")
	GameState.add_flag("flag_48")
	_check(rules.vm_condition_met({"kind": "cmp", "op": "==",
		"left": {"kind": "flag", "value": 48}, "right": {"kind": "const", "value": 1}}),
		"flag 条件读取 VM flag_N")
