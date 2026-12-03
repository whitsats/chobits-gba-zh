extends Node
## 无头事件规则检查：条件组合、效果、单次结算、存档持久化。
##   Godot_v4.7.2-stable_win64_console.exe --headless --path port res://tests/event_rules_checks.tscn

const EVENT_RUNNER := preload("res://game/event_runner.gd")

var _checks := 0
var _failures := 0


func _ready() -> void:
	await _run()
	print("[event-rules] checks=%d failures=%d" % [_checks, _failures])
	if _failures == 0:
		print("EVENT_RULES_CHECKS_OK")
	else:
		print("EVENT_RULES_CHECKS_FAILED")
	get_tree().quit(0 if _failures == 0 else 1)


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if ok:
		print("[event-rules] PASS ", message)
	else:
		_failures += 1
		printerr("[event-rules] FAIL: ", message)


func _run() -> void:
	_check(GameState.create_session("规则测试") == OK, "建立测试记录")
	var rules = EVENT_RUNNER.new(GameState)
	_check(rules != null, "事件规则器可实例化")
	_check(rules.condition_met(null), "无条件默认通过")
	_check(rules.condition_met({}), "空条件默认通过")
	_check(not rules.condition_met({"flag": "met_test"}), "未设置旗标时不通过")
	GameState.add_flag("met_test")
	_check(rules.condition_met({"flag": "met_test"}), "旗标条件通过")
	_check(rules.condition_met({"not_flag": "blocked_test"}), "未设置禁用旗标时通过")
	_check(rules.condition_met({"all": [{"flag": "met_test"}, {"day": 1}]}), "all 条件通过")
	_check(not rules.condition_met({"all": [{"flag": "met_test"}, {"day": 2}]}), "all 中一项失败即失败")
	_check(rules.condition_met({"any": [{"flag": "missing"}, {"day": 1}]}), "any 中一项通过即通过")
	_check(not rules.condition_met({"not": {"flag": "met_test"}}), "not 条件取反")

	GameState.add_stat("affection", 2)
	var affection_before := int(GameState.snapshot().get("affection", 0))
	_check(rules.condition_met({"stat": "affection", "op": ">=", "value": 2}), "stat >= 条件通过")
	_check(not rules.condition_met({"stat": "affection", "op": ">", "value": 2}), "stat > 条件失败")
	_check(rules.option_available({"condition": {"flag": "met_test"}}), "选项条件满足")
	_check(not rules.option_available({"condition": {"flag": "missing"}}), "选项条件不满足")

	_check(rules.apply_effects({"stat": "affection", "delta": 1, "once": "test_aff"}), "首次领取加好感")
	_check(int(GameState.snapshot().get("affection", 0)) == affection_before + 1, "好感只加 1 点")
	_check(not rules.apply_effects({"stat": "affection", "delta": 1, "once": "test_aff"}), "重复领取被拒绝")
	_check(int(GameState.snapshot().get("affection", 0)) == affection_before + 1, "重复领取不再加点")
	_check(GameState.has_once("test_aff"), "单次令牌已写入内存")

	var money_before := int(GameState.snapshot().get("money", 0))
	_check(rules.apply_effects({"money": 50, "once": "test_money"}), "首次领取加钱")
	_check(not rules.apply_effects({"money": 50, "once": "test_money"}), "重复加钱被拒绝")
	_check(int(GameState.snapshot().get("money", 0)) == money_before + 50, "持有金只加 50")
	_check(rules.apply_effects({"flag": "event_done", "once": "test_flag"}), "首次领取写旗标")
	_check(GameState.has_flag("event_done"), "旗标已写入")
	_check(not rules.apply_effects({"flag": "event_done", "once": "test_flag"}), "重复写旗标被拒绝")

	GameState.set_day(2, 1)
	_check(rules.condition_met({"day": 2, "period": 1}), "日期/时段条件通过")
	_check(not rules.condition_met({"day": 3}), "日期不符失败")
	GameState.set_day(1, 0)

	GameState.checkpoint_position()
	var saved := GameState.read_slot(SaveSystem.AUTO_SLOT)
	_check(saved.get("once") is PackedStringArray, "自动档保存单次令牌数组")
	_check(PackedStringArray(saved.get("once", [])).has("test_aff"), "自动档含 test_aff 令牌")
	GameState.restore_slot(SaveSystem.AUTO_SLOT)
	_check(not rules.apply_effects({"stat": "affection", "delta": 1, "once": "test_aff"}), "读档后仍拒绝重复领取")
	_check(int(GameState.snapshot().get("affection", 0)) == affection_before + 1, "读档后好感没有二次增加")
	_check(GameState.claim_once("direct_token"), "直接申请单次令牌成功")
	_check(not GameState.claim_once("direct_token"), "直接重复申请失败")
	_check(GameState.claim_once(""), "空令牌不落盘且视为成功")

	_check(rules.validate_condition({"all": [{"flag": "x"}, {"stat": "trust", "op": "<=", "value": 3}]}) == "", "合法条件通过诊断")
	_check(not rules.validate_condition({"unknown": 1}).is_empty(), "未知条件字段被诊断")
	_check(not rules.validate_condition({"stat": "affection", "op": "~", "value": 1}).is_empty(), "未知比较符被诊断")
	_check(not rules.validate_condition({"all": []}).is_empty(), "空 all 被诊断")

	_check_reward_recovery(rules)
	await _check_vn_flow()
	await _check_vn_settlement_retry()
	await _check_chi_reaction_runtime()
	await _check_exercise_branches()


func _check_exercise_branches() -> void:
	var rules := EVENT_RUNNER.new(GameState)
	var condition := {"kind": "call", "name": "IsExercisesGood"}
	GameState.create_session("小游戏分支")
	_check(not rules.vm_condition_met(condition), "新档未完成体操时没有成功成绩")
	var legacy := GameState.snapshot()
	legacy.erase("exercise_score")
	GameState.checkpoint(legacy)
	GameState.restore_slot(SaveSystem.AUTO_SLOT)
	_check(rules.vm_condition_met(condition), "缺少历史成绩的旧档保留原成功出口")

	var scene_id := "vm_Event021"
	var mini := SceneData.index_of_node(scene_id, "vm_minigame:10925")
	_check(mini >= 0, "Event021 含有小游戏入口")
	if mini < 0:
		return
	GameState.set_position(scene_id, mini)
	var game = preload("res://game/game.tscn").instantiate()
	add_child(game)
	await _frames(2)
	for hits: int in [0, 12, 13, 16]:
		if not game._minigame.visible:
			game._vn.load_scene(scene_id, mini)
		var engine: MinigameEngine = game._minigame._engine
		for round_index in MinigameEngine.ROUNDS:
			for beat in MinigameEngine.BEATS_PER_ROUND:
				engine.advance(engine.beat_duration())
			engine.advance(MinigameEngine.READY_SECONDS)
			for beat in MinigameEngine.BEATS_PER_ROUND:
				var expected := engine.current_expected()
				var index := round_index * MinigameEngine.BEATS_PER_ROUND + beat
				engine.submit(expected if index < hits else (expected + 1) % MinigameEngine.action_count(engine.level))
			if round_index == 0:
				engine.next_round()
		_check(engine.score() == hits and game._minigame._result.visible, "%d 拍输入计分完成" % hits)
		game._minigame._continue_button.pressed.emit()
		_check(GameState.read_slot(SaveSystem.AUTO_SLOT).get("exercise_score") == hits, "%d 拍成绩随返回剧情入档" % hits)
		GameState.restore_slot(SaveSystem.AUTO_SLOT)
		_check(rules.vm_condition_met(condition) == (hits >= 13), "%d 拍成绩读档后仍正确" % hits)
		game._vn._reveal()
		game._vn._advance()
		var expected_id := "vm_say:10969" if hits >= 13 else "vm_say:10991"
		_check(game._vn._node.get("id") == expected_id, "%d 拍进入 Event021 对应的剧情台词" % hits)
	game.queue_free()
	await _frames(2)


func _check_chi_reaction_runtime() -> void:
	# 用真实的 vm_Event010 解码节点驱动 VN，而不是构造一份平行的假数据。
	var source := SceneData.scene("vm_Event010")
	var effect: Dictionary = {}
	for node: Dictionary in source.get("nodes", []):
		if str(node.get("vm_call", "")) == "AddChiParam3":
			effect = node.get("vm_effect", {})
			break
	_check(not effect.is_empty(), "找到真实的 AddChiParam3 VM 节点")
	if effect.is_empty():
		return
	var scene_id := "chi_reaction_probe"
	SceneData.scenes[scene_id] = {"kind": "vn", "nodes": [
		{"id": "chi", "type": "vm", "vm_call": "AddChiParam3", "vm_effect": effect},
		{"id": "end", "type": "end", "title": "Chi 探针结束", "text": "完成"},
	]}
	SceneData._index_node_ids()
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var vn = load("res://game/vn_screen.gd").new()
	vn.size = Vector2(1280, 720)
	vp.add_child(vn)
	await _frames(4)
	var seen: Array = []
	vn.chi_event.connect(func(kind: String, payload: Dictionary) -> void:
		seen.append({"kind": kind, "payload": payload})
	)
	vn.load_scene(scene_id)
	await _frames(3)
	var kinds: Array = []
	for row: Dictionary in seen:
		kinds.append(str(row["kind"]))
	_check(kinds == ["play_sound", "get_current_cloth", "draw_chi", "draw_chi_window",
			"print", "get_current_cloth", "draw_chi"],
		"AddChiParam3 按 body 顺序发出事件：%s" % str(kinds))
	_check(str(seen[0]["payload"].get("asset", "")) == "S31"
		and bool(seen[0]["payload"].get("available", false)), "事件使用已解析的 S31 SE")
	_check(int(seen[2]["payload"].get("pose", -1)) == 9
		and int(seen[6]["payload"].get("pose", -1)) == 8, "两次 DrawChi pose = 9, 8")
	_check(int(seen[4]["payload"].get("text_id", -1)) == 187
		and str(seen[4]["payload"].get("text", "")) == "唧——！", "Print 187 显示文本")
	_check(vn._text_label.text == "唧——！" and vn._name_label.text == "唧", "Chi 窗口显示已解析文本")
	_check(vn._chi_pose == 8 and vn._chi_window_open, "运行时记录 pose 与 Chi 窗口状态")
	vn._reveal()
	vn._advance()
	await _frames(2)
	_check(vn._end_overlay.visible, "执行 Chi 反应后可继续到结束节点")
	vn.queue_free()
	SceneData.scenes.erase(scene_id)
	SceneData._index_node_ids()
	await _frames(2)


func _check_reward_recovery(rules: EventRunner) -> void:
	var before := GameState.snapshot()
	var reward := {"once": "multi_reward", "stat": "trust", "delta": 2, "money": 35, "flag": "reward_received"}
	# 占用临时文件路径，让这次结算真实写盘失败。
	var pending := "user://saves/auto.save.tmp"
	_check(DirAccess.make_dir_absolute(pending) == OK, "模拟自动档暂时不可写")
	_check(not rules.apply_effects(reward), "自动档写失败时结算失败")
	_check(GameState.snapshot() == before, "写失败时内存的令牌和奖励都保留原值")
	_check(GameState.read_slot(SaveSystem.AUTO_SLOT) == before, "写失败时原自动档仍可完整读取")
	_check(DirAccess.remove_absolute(pending) == OK, "恢复自动档可写")
	_check(rules.apply_effects(reward), "恢复写入后能重试同一奖励")
	# 在任何后续 checkpoint 之前读档，等价于此刻结束进程后从自动档继续。
	_check(GameState.restore_slot(SaveSystem.AUTO_SLOT) == OK, "领取奖励后立即从磁盘恢复")
	_check(GameState.has_once("multi_reward") and GameState.has_flag("reward_received"),
		"冷恢复同时保留结算令牌和剧情旗标")
	_check(int(GameState.snapshot()["money"]) == int(before["money"]) + 35
			and int(GameState.snapshot()["trust"]) == int(before["trust"]) + 2,
		"冷恢复同时保留金钱和能力奖励")
	var recovered := GameState.snapshot()
	_check(not rules.apply_effects(reward) and GameState.snapshot() == recovered, "冷恢复后重放不会再发奖励")


func _check_vn_settlement_retry() -> void:
	var scene_id := "reward_retry_flow"
	SceneData.scenes[scene_id] = {"kind": "vn", "nodes": [
		{"id": "choice", "type": "choice", "options": [
			{"text": "领取", "once": "retry_choice", "money": 4, "node": 1}]},
		{"id": "notice", "type": "say", "text": "下一步"},
		{"id": "reward", "type": "flag", "once": "retry_flag", "flag": "flag_after_retry"},
		{"id": "end", "type": "end"},
	]}
	SceneData._index_node_ids()
	var vn = preload("res://game/vn_screen.gd").new()
	add_child(vn)
	await _frames(2)
	vn.load_scene(scene_id)
	var money_before := int(GameState.snapshot()["money"])
	var pending := "user://saves/auto.save.tmp"
	_check(DirAccess.make_dir_absolute(pending) == OK, "选择前模拟自动档写失败")
	var option: Button = vn._choice_box.get_child(0)
	option.pressed.emit()
	_check(vn.node_index == 0 and vn._choice_box.visible, "写失败后停在原选项")
	_check(vn._text_label.text == "无法写入自动存档", "选项写失败显示存档提示")
	_check(not GameState.has_once("retry_choice") and int(GameState.snapshot()["money"]) == money_before,
		"选项写失败时保留原金额和令牌")
	_check(DirAccess.remove_absolute(pending) == OK, "恢复选择结算写入")
	option.pressed.emit()
	_check(vn.node_index == 1 and not vn._choice_box.visible, "再次点原选项后进入下一段")
	_check(GameState.has_once("retry_choice") and int(GameState.snapshot()["money"]) == money_before + 4,
		"重试选项只领取一次")

	_check(DirAccess.make_dir_absolute(pending) == OK, "进入自动事件前模拟写失败")
	vn._reveal()
	vn._advance()
	await _frames(2)
	_check(vn.node_index == 2 and vn._choice_box.visible and not vn._end_overlay.visible,
		"自动事件写失败时保留节点和重试按钮")
	_check(vn._choice_heading.visible and vn._choice_heading.text == "无法写入自动存档"
		and not GameState.has_flag("flag_after_retry"),
		"自动事件失败提示可见且旗标未发放")
	var retry: Button = vn._choice_box.get_child(0) if vn._choice_box.visible else null
	if retry != null:
		retry.pressed.emit()
	await _frames(2)
	_check(vn.node_index == 2 and not GameState.has_once("retry_flag"), "连续失败时仍允许重试")
	_check(DirAccess.remove_absolute(pending) == OK, "恢复自动事件结算写入")
	if vn._choice_box.visible:
		(vn._choice_box.get_child(0) as Button).pressed.emit()
	_check(vn._end_overlay.visible and GameState.has_flag("flag_after_retry"), "自动事件重试成功后正常结束")
	_check(GameState.restore_slot(SaveSystem.AUTO_SLOT) == OK, "从自动档读取重试后的结算")
	vn.load_scene(scene_id)
	await _frames(2)
	(vn._choice_box.get_child(0) as Button).pressed.emit()
	vn._reveal()
	vn._advance()
	_check(vn._end_overlay.visible and int(GameState.snapshot()["money"]) == money_before + 4,
		"已领取选项和自动事件可再次经过且不重复发钱")
	vn.queue_free()
	SceneData.scenes.erase(scene_id)
	SceneData._index_node_ids()
	await _frames(2)


func _check_vn_flow() -> void:
	var scene := {
		"kind": "vn",
		"title": "规则样本",
		"day": 1,
		"period": 0,
		"nodes": [
			{"id": "gated", "type": "set", "stat": "money", "delta": 999, "condition": {"flag": "never"}},
			{
				"id": "choice",
				"type": "choice",
				"prompt": "测试选择",
				"options": [
					{"id": "help", "text": "帮忙", "condition": {"flag": "can_help"}, "once": "flow_help",
						"stat": "affection", "delta": 10, "scene": "event_flow", "node": 2},
					{"id": "leave", "text": "离开", "condition": {"not_flag": "can_help"},
						"scene": "event_flow", "node": 3},
				],
			},
			{"id": "apply", "type": "set", "stat": "trust", "delta": 1, "once": "flow_trust"},
			{"id": "end", "type": "end", "title": "结束", "text": "完成"},
		],
	}
	SceneData.scenes["event_flow"] = scene
	SceneData._index_node_ids()
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.handle_input_locally = true
	add_child(vp)
	var vn = load("res://game/vn_screen.gd").new()
	vn.size = Vector2(1280, 720)
	vp.add_child(vn)
	await _frames(4)

	var money_before := int(GameState.snapshot().get("money", 0))
	vn.load_scene("event_flow", 0)
	await _frames(3)
	_check(vn.node_index == 1, "条件不满足的节点被跳过")
	_check(int(GameState.snapshot().get("money", 0)) == money_before, "被跳过节点不执行效果")
	_check(vn._choice_box.get_child_count() == 1
		and (vn._choice_box.get_child(0) as Button).text == "离开", "条件未满足时只显示离开")
	var leave_option: Dictionary = scene["nodes"][1]["options"][1]
	var leave_affection := int(GameState.snapshot().get("affection", 0))
	vn._on_choice(leave_option)
	await _frames(3)
	_check(vn._end_overlay.visible, "离开路径到达结局")
	_check(int(GameState.snapshot().get("affection", 0)) == leave_affection, "离开路径不加好感")
	_check(not GameState.has_once("flow_help"), "离开路径不领取帮忙令牌")
	vn.load_scene("event_flow", 0)
	await _frames(3)
	GameState.add_flag("can_help")
	vn.load_scene("event_flow", 0)
	await _frames(8)
	_check(vn._choice_box.get_child_count() == 1
		and (vn._choice_box.get_child(0) as Button).text == "帮忙", "条件满足后只显示帮忙")

	var option: Dictionary = scene["nodes"][1]["options"][0]
	var affection_before := int(GameState.snapshot().get("affection", 0))
	var trust_before := int(GameState.snapshot().get("trust", 0))
	vn._on_choice(option)
	await _frames(3)
	_check(vn._end_overlay.visible, "选择后到达结局")
	_check(int(GameState.snapshot().get("affection", 0)) == affection_before + 10, "选择效果加 10 点好感")
	_check(int(GameState.snapshot().get("trust", 0)) == trust_before + 1, "set 节点加 1 点信赖")

	vn.load_scene("event_flow", 0)
	await _frames(3)
	vn._on_choice(option)
	await _frames(3)
	_check(int(GameState.snapshot().get("affection", 0)) == affection_before + 10, "重复选择不二次加好感")
	_check(int(GameState.snapshot().get("trust", 0)) == trust_before + 1, "重复经过 set 节点不二次加信赖")
	_check(GameState.has_once("flow_help") and GameState.has_once("flow_trust"), "两个单次令牌都已结算")

	await _check_map_gate()
	SceneData.scenes.erase("event_flow")
	SceneData._index_node_ids()
	vp.queue_free()
	await _frames(2)


func _check_map_gate() -> void:
	SceneData.maps["event_map"] = {
		"title": "规则地图",
		"locations": [
			{"id": "gate", "name": "门控点", "pos": [0.5, 0.5], "scene": "event_flow", "requires": {"flag": "map_open"}},
		],
	}
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var map = load("res://game/map_screen.gd").new()
	map.size = Vector2(1280, 720)
	vp.add_child(map)
	await _frames(3)
	map.show_map("event_map")
	await _frames(2)
	_check(map._buttons.size() == 1 and map._buttons[0].disabled, "地图条件未满足时地点禁用")
	GameState.add_flag("map_open")
	map.show_map("event_map")
	await _frames(2)
	_check(map._buttons.size() == 1 and not map._buttons[0].disabled, "地图条件满足后地点开放")
	SceneData.maps.erase("event_map")
	vp.queue_free()
	await _frames(2)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame
