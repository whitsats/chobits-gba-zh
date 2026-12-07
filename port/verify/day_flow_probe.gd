extends SceneTree
## 真实控制器端到端探针：标题新档 → OP → 序章 → Day1 Event000 → 地图 →
## Event001（中途存档/冷启动）→ 地图 → Event002 → Day2 Event300（选项+小游戏）
## → Event003 → 地图 → Event005 → 自动进入 Day3；之后单独验证 Day8 子流程
## → 自动进入 Day9。只通过真实 touch_shell/game.tscn/VN 接口驱动。
## 使用独立 APPDATA 运行，避免覆盖用户自动档：
##   APPDATA=<temp> Godot_v4.7.2-stable_win64_console.exe --headless --path port \
##     --script res://verify/day_flow_probe.gd

const AUTO_SLOT := 0

var _checks := 0
var _failures := 0
var _state: Node
var _data: Node


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if ok:
		print("[day-flow-e2e] PASS ", message)
	else:
		_failures += 1
		printerr("[day-flow-e2e] FAIL: ", message)


func _frames(count: int) -> void:
	for _i in count:
		await process_frame


func _run() -> void:
	_state = root.get_node_or_null("GameState")
	_data = root.get_node_or_null("SceneData")
	var save: Node = root.get_node_or_null("SaveSystem")
	_check(_state != null and _data != null and save != null, "自动加载 GameState/SceneData/SaveSystem")
	if _state == null or _data == null or save == null:
		_finish()
		return

	# 探针使用隔离 APPDATA；这里不再清空用户存档。
	var shell: Control = load("res://touch_shell.tscn").instantiate()
	root.add_child(shell)
	current_scene = shell
	await _frames(4)
	var start: Button = shell.get_node("%StartGame")
	var player_name: LineEdit = shell.get_node("%PlayerName")
	var start_record: Button = shell.get_node("%StartRecord")
	_check(start.text == "开始游戏", "标题显示开始游戏")
	start.pressed.emit()
	await _frames(2)
	player_name.text = "端到端日程"
	shell._on_name_changed(player_name.text)
	start_record.pressed.emit()
	await _frames(12)
	var game: Control = current_scene as Control
	_check(game != null and game.has_method("_start_day_flow"), "新建记录后进入真实 game.tscn")
	if game == null:
		_finish()
		return

	# OP 在无头探针里直接跳过；跳过仍写 op_seen，与真实按钮路径一致。
	if game._op != null and game._op.visible:
		game._op.skip()
		await _frames(6)
	_check(game._vn != null and game._vn.scene_id == "prologue", "OP 后进入序章")
	var prologue_guard := 0
	while game._vn.scene_id == "prologue" and prologue_guard < 400:
		prologue_guard += 1
		game._vn._reveal()
		game._vn._advance()
		await _frames(1)
	_check(prologue_guard < 400 and game._day_flow != null, "序章跳转启动 Day1 DayFlow")
	_check(game._vn.scene_id == "vm_Event000", "Day1 首个事件为 Event000")
	_check(_state.flow_state().get("day_name", "") == "day01", "Day1 flow 状态已写入 GameState")

	# Event000 → 地图（行动点 2）→ Event001。
	await _play_event(game, "vm_Event000")
	_check(_map_available(game), "Event000 后出现地图选择")
	_press_choice(game, 0)
	await _frames(2)
	_check(game._vn.scene_id == "vm_Event001", "地图行动点 2 进入 Event001")

	# 在 Event001 对白中途保存，回标题后冷启动继续同一事件节点。
	# 节点 6 不是事件入口的 jump 目标，能防止只记录入口节点也误通过。
	var target_node := 6
	var save_guard := 0
	while game._vn.scene_id == "vm_Event001" and game._vn.node_index < target_node and save_guard < 80:
		save_guard += 1
		game._vn._reveal()
		game._vn._advance()
		await _frames(1)
	var mid_node := int(game._vn.node_index)
	_check(game._vn.scene_id == "vm_Event001" and mid_node == target_node, "停在第 1 天 Event001 节点 6")
	game._vn.checkpoint()
	await _frames(2)
	var saved: Dictionary = _state.read_slot(AUTO_SLOT)
	var saved_flow: Dictionary = saved.get("flow", {})
	_check(str(saved_flow.get("event_scene", "")) == "vm_Event001"
		and int(saved_flow.get("event_node", -1)) == target_node,
		"自动档保存 Event001 节点 6")
	var wanted_id := str(saved.get("node_id", ""))
	_check(not wanted_id.is_empty() and saved_flow.get("event_node_id") == wanted_id,
		"新档为日程与对白保存相同的稳定节点 ID")
	# 模拟既有 v2 档；旧版本只在顶层写入稳定 ID。
	saved_flow.erase("event_node_id")
	_check(save.write_slot(AUTO_SLOT, saved) == OK, "写入没有日程节点 ID 的旧档")
	var nodes: Array = _data.scene("vm_Event001")["nodes"]
	var inserted: Dictionary = nodes[target_node].duplicate(true)
	inserted["id"] = "qa_inserted_say"
	nodes.insert(target_node, inserted)
	_data._index_node_ids()
	game = await _continue_from_title(game)
	_check(game._vn.scene_id == "vm_Event001" and game._vn.node_index == target_node + 1
		and game._vn._node["id"] == wanted_id, "插入对白后旧档从原来的同一句继续")
	# 刚刚的读档会写入新式日程档。还原场景再加载，验证双向移动。
	nodes.remove_at(target_node)
	_data._index_node_ids()
	game = await _continue_from_title(game)
	_check(game._vn.scene_id == "vm_Event001" and game._vn.node_index == target_node
		and game._vn._node["id"] == wanted_id, "新式日程档恢复到原场景的节点 6")
	_check(game._day_flow != null and game._day_flow.is_active(), "冷启动恢复 DayFlow 控制器")

	# 继续 Event001 → 地图（行动点 1）→ Event002。
	await _play_event(game, "vm_Event001")
	_check(_map_available(game), "Event001 后出现地图选择")
	_press_choice(game, 0)
	await _frames(2)
	_check(game._vn.scene_id == "vm_Event002", "地图行动点 1 进入 Event002")
	var event2_choice := await _play_event(game, "vm_Event002", 0)
	_check(event2_choice != "guard", "Event002 内部 3 项选择已执行")
	await _frames(4)
	_check(game._vn.scene_id == "vm_Event300", "Day1 结束后自动进入 Day2 Event300")
	_check(_state.flow_state().get("day_name", "") == "day02", "Day2 flow 状态已切换")

	# Event300 选第 2 项进入晨练小游戏，并用真实引擎完成 16/16。
	var status := await _play_event(game, "vm_Event300", 1)
	_check(status == "minigame" and game._minigame.visible, "Event300 选项 2 打开晨练小游戏")
	if not game._minigame.visible:
		_finish()
		return
	var seed_before := int(game._minigame.current_seed())
	game = await _continue_from_title(game)
	_check(game._minigame.visible and int(game._minigame.current_seed()) == seed_before,
		"从日程中的晨练存档继续，沿用同一题目种子")
	var engine: RefCounted = game._minigame._engine
	for round_index in 2:
		for _i in 8:
			engine.advance(engine.beat_duration())
		engine.advance(MinigameEngine.READY_SECONDS)
		for _i in 8:
			engine.submit(engine.current_expected())
		if round_index == 0:
			engine.next_round()
	_check(engine.perfect(), "晨练小游戏真实引擎完成 16/16")
	game._minigame._continue()
	await _frames(5)
	_check(game._vn.scene_id == "vm_Event300" and game._vn.node_index >= 165,
		"小游戏结算回到 Event300 的 on_win 节点")
	await _play_event(game, "vm_Event300", 0)
	await _frames(2)

	# Day2 地图 1/3 选 1 → Event003；再选 7 → Event005。
	_check(_map_available(game), "Event300 后出现 Day2 地图 1/3")
	var map: Control = game._vn._action_map
	map._menu.pressed.emit()
	_check(game._vn._pause_overlay.visible and game._vn._paused, "行动地图菜单打开游戏暂停")
	var before_map: Dictionary = _state.flow_state()
	_check(game._vn.checkpoint() == OK, "暂停时可以保存尚未选地点的地图")
	game = await _continue_from_title(game)
	var restored: Dictionary = _state.flow_state()
	_check(_map_available(game) and restored == before_map and not game._vn._day_card.visible,
		"冷启动恢复同一时段的行动地图，无需重复收起日期卡")
	var available: Array = game._vn.choice_buttons()
	_check(available.size() == 3 and available[0].get_meta("flow_point", -1) == 1
		and available[1].get_meta("flow_point", -1) == 3, "恢复后仍显示同样两个地点与跳过")
	_press_choice(game, 0)
	await _frames(2)
	_check(game._vn.scene_id == "vm_Event003", "Day2 行动点 1 进入 Event003")
	await _play_event(game, "vm_Event003")
	_check(_map_available(game), "Event003 后出现 Day2 地图 7")
	_press_choice(game, 0)
	await _frames(2)
	_check(game._vn.scene_id == "vm_Event005", "Day2 行动点 7 进入 Event005")
	var final_status := await _play_event(game, "vm_Event005")
	await _frames(3)
	_check(final_status != "guard" and game._day_flow != null, "Event005 播完自动进入 Day3 日程")
	_check(game._vn.scene_id == "vm_EventOmeza05", "Day2 结束自动播 Day3 首个事件")
	_check(_state.flow_state().get("day_name", "") == "day03", "Day3 flow 状态已切换")
	_check(int(_state.flow_state().get("block", -1)) == 0, "Day3 flow 从第 0 块开始")

	# Day8 三个子流程也走真实 VN/Game：EventOmeza01 → Morning(Event201) →
	# Noon(Event203) → Evening(Event206) → 第 8 天结束。
	_check(_state.create_session("Day8 子流程") == OK, "建立 Day8 子流程测试记录")
	game._start_day_flow("day08")
	await _frames(3)
	_check(game._vn.scene_id == "vm_DailyTraining", "Day8 先进入每日育成")
	await _play_event(game, "vm_DailyTraining", 0)
	await _frames(2)
	_check(game._vn.scene_id == "vm_EventOmeza01", "Day8 从 EventOmeza01 开始")
	await _play_event(game, "vm_EventOmeza01")
	_check(_map_available(game), "Day8 Morning 出现行动点 1/3")
	_press_choice(game, 0)
	await _frames(2)
	_check(game._vn.scene_id == "vm_Event201", "Day8 Morning 行动点 1 进入 Event201")
	var morning_status := await _play_event(game, "vm_Event201")
	if morning_status == "minigame":
		await _complete_minigame(game)
		morning_status = await _play_event(game, "vm_Event201")
	_check(morning_status != "guard", "Day8 Morning 的晨练小游戏后事件继续到结束")
	_check(_map_available(game), "Day8 Noon 出现行动点 7/8")
	_press_choice(game, 0)
	await _frames(2)
	_check(game._vn.scene_id == "vm_Event203", "Day8 Noon 行动点 7 进入 Event203")
	var noon_status := await _play_event(game, "vm_Event203")
	if noon_status == "minigame":
		await _complete_minigame(game)
		noon_status = await _play_event(game, "vm_Event203")
	_check(noon_status != "guard", "Day8 Noon 的晨练小游戏后事件继续到结束")
	_check(_map_available(game), "Day8 Evening 出现行动点 1")
	_press_choice(game, 0)
	await _frames(2)
	_check(game._vn.scene_id == "vm_Event206", "Day8 Evening 行动点 1 进入 Event206")
	var evening_status := await _play_event(game, "vm_Event206")
	if evening_status == "minigame":
		await _complete_minigame(game)
		evening_status = await _play_event(game, "vm_Event206")
	_check(evening_status != "guard", "Day8 Evening 的小游戏后事件继续到结束")
	await _frames(3)
	_check(game._day_flow != null and game._vn.scene_id == "vm_EventOmeza02",
		"Day8 三个子流程播完后自动进入 Day9")
	_check(_state.flow_state().get("day_name", "") == "day09", "Day9 flow 状态已切换")

	# 从 Day12 的 Event071 调用点开始，选第二项走到两条音乐分支的汇合处。
	game._start_day_flow("day12", {"block": 24, "op": 0, "period": 2})
	for _step in 140:
		if game._vn.node_index == 93:
			break
		if game._vn.has_choices():
			_press_choice(game, 1)
		else:
			game._vn._reveal()
			game._vn._advance()
	var audio := root.get_node("AudioLayer")
	_check(game._vn.scene_id == "vm_Event071" and game._vn.node_index == 93
		and audio.current_bgm_id() == "B13", "Event071 第二选项到达节点 93，正在播放 B13")
	_check(game._vn.checkpoint() == OK and _state.read_slot(AUTO_SLOT).presentation.bgm == "B13",
		"Event071 分支实际音乐 B13 随对白写盘")
	game = await _continue_from_title(game)
	_check(game._vn.scene_id == "vm_Event071" and game._vn.node_index == 93
		and audio.current_bgm_id() == "B13", "从标题继续后仍播放实际分支的 B13")

	_finish()


func _continue_from_title(game: Control) -> Control:
	_state._progress = {}  # Simulate losing the session when the process exits.
	game._exit_to_title()
	await _frames(8)
	var button: Button = current_scene.get_node("%StartGame")
	_check(button.text == "继续游戏", "标题显示继续游戏")
	button.pressed.emit()
	await _frames(10)
	return current_scene as Control


func _complete_minigame(game: Control) -> void:
	var engine: RefCounted = game._minigame._engine
	for round_index in 2:
		for _i in 8:
			engine.advance(engine.beat_duration())
		engine.advance(MinigameEngine.READY_SECONDS)
		for _i in 8:
			engine.submit(engine.current_expected())
		if round_index == 0:
			engine.next_round()
	_check(engine.perfect(), "小游戏真实引擎完成 16/16")
	game._minigame._continue()
	await _frames(5)


func _map_available(game: Control) -> bool:
	return game._day_flow != null and game._day_flow.is_active() \
		and bool(game._day_flow._waiting_choice) and game._vn._action_map.visible


func _press_choice(game: Control, index: int) -> void:
	var buttons: Array = game._vn.choice_buttons()
	_check(index >= 0 and index < buttons.size(), "选项卡存在第 %d 项" % index)
	if index < 0 or index >= buttons.size():
		return
	buttons[index].pressed.emit()


func _play_event(game: Control, event_id: String, choice_index := 0) -> String:
	var guard := 0
	while guard < 1200:
		guard += 1
		if game._minigame.visible:
			return "minigame"
		if game._vn.has_choices():
			if _map_available(game):
				return "map"
			_press_choice(game, choice_index)
			await _frames(2)
			continue
		if game._vn.scene_id != event_id:
			return "changed"
		if game._vn._end_overlay.visible:
			return "end"
		game._vn._reveal()
		game._vn._advance()
		await _frames(1)
	return "guard"


func _finish() -> void:
	print("[day-flow-e2e] checks=%d failures=%d" % [_checks, _failures])
	if _failures == 0:
		print("DAY_FLOW_E2E_OK")
	else:
		print("DAY_FLOW_E2E_FAILED")
	quit(0 if _failures == 0 else 1)
