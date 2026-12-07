extends SceneTree
## 无头主线探针：真实标题/新建记录 → 游戏 VN → 自动存档 → 小游戏 → 地图地点 → 返回标题继续。
##   Godot_v4.7.2-stable_win64_console.exe --headless --path port --script res://verify/mainline_probe.gd
##
## 使用独立空 APPDATA 运行；不访问真机。标题按钮通过 pressed 信号触发，场景切换由项目真实代码完成。

const AUTO_SLOT := 0

var _checks := 0
var _failures := 0
var _state: Node
var _save: Node
var _data: Node


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if ok:
		print("[mainline] PASS ", message)
	else:
		_failures += 1
		printerr("[mainline] FAIL: ", message)


func _frames(count: int) -> void:
	for _i in count:
		await process_frame


func _run() -> void:
	_state = root.get_node_or_null("GameState")
	_save = root.get_node_or_null("SaveSystem")
	_data = root.get_node_or_null("SceneData")
	_check(_state != null and _save != null and _data != null, "自动加载 GameState/SaveSystem/SceneData")
	if _state == null or _save == null or _data == null:
		_finish()
		return
	var shell: Control = load("res://touch_shell.tscn").instantiate()
	root.add_child(shell)
	current_scene = shell
	await _frames(4)
	var start: Button = shell.get_node("%StartGame")
	var new_record: Control = shell.get_node("%NewRecord")
	var player_name: LineEdit = shell.get_node("%PlayerName")
	var start_record: Button = shell.get_node("%StartRecord")
	_check(start != null and start.text == "开始游戏", "标题显示开始游戏")
	_check(not shell._new_record_button.visible and not shell._resume_progress.visible, "无存档时标题只保留一个开始入口")
	start.pressed.emit()
	await _frames(2)
	_check(shell._page == new_record, "标题开始进入新建记录")
	player_name.text = "无真机流程"
	shell._on_name_changed(player_name.text)
	_check(not start_record.disabled, "输入名字后开始按钮可用")
	start_record.pressed.emit()
	await _frames(12)
	var game: Control = current_scene as Control
	_check(game != null and game.has_method("_on_minigame"), "新建记录后进入真实 game.tscn")
	if game == null:
		_finish()
		return
	# 新记录会先播 OP；这里跳过 OP，只验证主线交接，不等待 89.9 秒。
	if game._op != null and game._op.visible:
		game._op.skip()
		await _frames(6)
	_check(game._vn != null and game._vn.scene_id == "prologue", "OP 后进入序章 VN")
	var position: Dictionary = _state.position()
	_check(str(position.get("scene", "")) == "prologue", "自动存档位置为 prologue")
	var first_text: String = game._vn._full_text
	var first_line: String = str(game._vn._node.get("line", ""))
	_check(not first_text.is_empty() and _data.lines.has(first_line), "序章首句来自语料 key")
	# 通过真实游戏实例推进两句，确认存档位置随剧情移动。
	game._vn._advance()
	game._vn._advance()
	await _frames(2)
	var second_text: String = game._vn._full_text
	_check(second_text != first_text, "游戏内点击推进到下一句")
	game._vn.checkpoint()
	await _frames(2)
	var auto_slot: Dictionary = _state.read_slot(AUTO_SLOT)
	_check(not auto_slot.is_empty(), "自动存档可读")
	_check(str(auto_slot.get("scene_id", "")) == "prologue", "自动存档记录序章位置")
	var raw_auto: Variant = _save.read_slot(AUTO_SLOT)
	_check(raw_auto is Dictionary and int((raw_auto as Dictionary).get("version", 0)) == 2,
		"磁盘自动档为格式版本 2")
	_check(raw_auto is Dictionary and int((raw_auto as Dictionary).get("content_version", 0)) == int(_data.get("content_version")),
		"磁盘自动档记录内容版本")
	_check(raw_auto is Dictionary and not str((raw_auto as Dictionary).get("node_id", "")).is_empty(),
		"磁盘自动档记录稳定节点 ID")
	_check(_state.save_manual(1) == OK, "手动存档 1 写入成功")
	var manual_slot: Dictionary = _state.read_slot(1)
	_check(not manual_slot.is_empty() and str(manual_slot.get("scene_id", "")) == "prologue",
		"手动存档 1 可读且位置正确")
	_check(_state.restore_slot(1) == OK, "从手动存档 1 读取成功")
	game._vn._toggle_pause()
	var vn_pause: Control = game._vn._pause_overlay
	vn_pause._manual_slots_button.pressed.emit()
	_check(vn_pause._slots_card.visible and not vn_pause._menu_card.visible, "剧情暂停可打开手动存档")
	var slots: Control = vn_pause._slots
	slots._saves[2].pressed.emit()
	var old_slot: Dictionary = _state.read_slot(2)
	_check(old_slot.get("node_id") == auto_slot.get("node_id") and not slots._confirm_box.visible,
		"空槽直接保存实际对白与演出状态")
	_check(not slots._details[2].text.is_empty() and _save.slot_modified_at(2) > 0,
		"手动存档显示记录名和保存时间")
	game._vn._pause_continue()
	_check(vn_pause.visible and not vn_pause._slots_card.visible, "返回存档页上一层仍暂停剧情")
	game._vn._pause_continue()

	# 从已切换过背景的对话位置真正返回标题，再从自动存档继续。
	for _i in 77:
		game._vn._reveal()
		game._vn._advance()
	game._vn._toggle_pause()
	vn_pause._manual_slots_button.pressed.emit()
	slots._saves[2].pressed.emit()
	_check(slots._confirm_box.visible and _state.read_slot(2) == old_slot, "已占用槽需要确认才写盘")
	game._vn._pause_continue()
	_check(not slots._confirm_box.visible and vn_pause._slots_card.visible and _state.read_slot(2) == old_slot,
		"取消覆盖保留原槽并返回列表")
	slots._saves[2].pressed.emit()
	slots._confirm_button.pressed.emit()
	var overwritten: Dictionary = _state.read_slot(2)
	_check(overwritten.get("node_id") != old_slot.get("node_id") and overwritten.get("node_index") == game._vn.node_index,
		"确认覆盖只写入当前精确进度")
	game._vn._pause_continue()
	game._vn._pause_continue()
	var background_before: String = game._vn._stage.asset_id
	var audio = root.get_node("AudioLayer")
	var music_before: String = audio.current_bgm_id()
	var dialogue_before: String = game._vn._full_text
	_check(background_before == "BG_motoheya_m" and music_before == "B15", "对话检查使用切换过的背景与音乐")
	game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var paused_save: Dictionary = _state.read_slot(AUTO_SLOT)
	_check(paused_save.get("node_index") == game._vn.node_index, "应用进后台时保存当前对白")
	game._vn._pause_title()
	await _frames(8)
	current_scene.get_node("%StartGame").pressed.emit()
	await _frames(10)
	game = current_scene as Control
	_check(game._vn._full_text == dialogue_before and game._vn._stage.asset_id == background_before
		and audio.current_bgm_id() == music_before, "从标题继续恢复对话、背景和背景音乐")

	# 进入真实小游戏节点：直接把 VN 定位到小游戏节点，走 game 的 minigame_requested。
	var nodes: Array = _data.scene("day1_morning").get("nodes", [])
	var minigame_index := -1
	for i in nodes.size():
		if str(nodes[i].get("type", "")) == "minigame":
			minigame_index = i
			break
	_check(minigame_index >= 0, "第 1 天找到小游戏节点")
	game._vn.load_scene("day1_morning", minigame_index)
	await _frames(3)
	_check(game._minigame.visible, "小游戏屏幕已打开")
	game._minigame._menu_button.pressed.emit()
	var beat_time: float = game._minigame._engine.beat_time
	await _frames(45)
	_check(game._pause.visible and game._minigame._engine.beat_time == beat_time, "小游戏暂停冻结节拍")
	game._pause._manual_slots_button.pressed.emit()
	game._pause._slots._saves[3].pressed.emit()
	var activity_slot: Dictionary = _state.read_slot(3)
	_check(activity_slot.get("presentation", {}).get("minigame_seed") == game._minigame.current_seed(),
		"小游戏暂停手动存档保留题目种子")
	game._pause.resume_requested.emit()
	_check(game._pause.visible and not game._minigame.is_processing(), "从存档页返回仍冻结小游戏")
	game._pause.resume_requested.emit()
	_check(not game._pause.visible and game._minigame.is_processing(), "小游戏从暂停继续")
	var sequence: PackedInt32Array = game._minigame._engine.sequence.duplicate()
	game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_check(game._pause.visible and not game._minigame.is_processing(), "小游戏切后台自动暂停")
	game._pause.advance_requested.emit()
	var saved_schedule: Dictionary = _state.schedule()
	_check(saved_schedule == {"day": 1, "period": 1}, "暂停菜单推进至下午")
	game._pause.title_requested.emit()
	await _frames(8)
	current_scene.get_node("%StartGame").pressed.emit()
	await _frames(10)
	game = current_scene as Control
	_check(game._minigame.visible and game._minigame._engine.sequence == sequence, "退出后继续小游戏恢复同一道题")
	_check(_state.schedule() == saved_schedule, "继续小游戏保留已写入的日程")
	for round_index in 2:
		for _i in 8:
			game._minigame._engine.advance(game._minigame._engine.beat_duration())
		game._minigame._engine.advance(MinigameEngine.READY_SECONDS)
		for _i in 8:
			game._minigame._engine.submit(game._minigame._engine.current_expected())
		if round_index == 0:
			game._minigame._engine.next_round()
	_check(game._minigame._engine.perfect(), "小游戏 16/16 完成")
	game._minigame._continue()
	await _frames(3)
	_check(game._vn.has_choices(), "小游戏结算进入育成选择")
	var train_buttons: Array = game._vn.choice_buttons()
	_check(train_buttons.size() >= 4, "育成提供三项训练与休息")
	if not train_buttons.is_empty():
		train_buttons[0].pressed.emit()
	await _frames(3)
	_check(game._map.visible, "小游戏结算进入行动地图")
	game._map.get_node("MenuButton").pressed.emit()
	_check(game._pause.visible and game._map.visible and not game._vn.visible, "地图菜单停留在地图")
	game._pause._manual_slots_button.pressed.emit()
	_check(game._pause._slots_card.visible, "地图暂停可进入手动存档")
	game._pause.resume_requested.emit()
	game._pause.resume_requested.emit()
	_check(game._map.visible and not game._pause.visible, "关闭菜单回到地图")
	var locations: Array = _data.map("day1").get("locations", [])
	_check(locations.size() == 9 and game._map._buttons.size() == locations.size(), "首日地图显示九个地点")
	var home_scene := ""
	var home_label := ""
	for location: Dictionary in locations:
		if location.id == "home":
			home_scene = str(location.get("scene", ""))
			home_label = str(location.name)
	_check(not home_scene.is_empty() and not _data.scene(home_scene).is_empty(), "回家地点有可加载的场景")
	game._map.get_node("MenuButton").pressed.emit()
	game._pause.title_requested.emit()
	await _frames(8)
	var resume_progress: Label = current_scene.get_node("%ResumeProgress")
	_check(resume_progress.visible and resume_progress.text == "第 1 天 · 下午 · 行动地图", "继续按钮下方显示时段和地图进度")
	current_scene.get_node("%StartGame").pressed.emit()
	await _frames(10)
	game = current_scene as Control
	_check(game._map.visible and _state.position().get("scene") == "day1_map", "从标题恢复地图存档")
	var home_clicked := false
	var schedule_before: Dictionary = _state.schedule()
	for button: Button in game._map._buttons:
		if button.text == home_label and not button.disabled:
			button.pressed.emit()
			home_clicked = true
			break
	await _frames(3)
	_check(home_clicked and game._vn.visible and game._vn.scene_id == home_scene
		and not game._vn._end_overlay.visible and not game._vn._full_text.is_empty(), "点回家进入地点对白")
	_check(_state.schedule() == schedule_before, "地图地点的文本分组不会倒拨日程")
	var location_text: String = game._vn._full_text
	var location_node: String = str(_state.position().get("node_id", ""))
	_check(not location_node.is_empty(), "地点对白有稳定存档位置")

	# 返回标题，确认自动存档令「继续游戏」可用，并再次进入游戏。
	game._exit_to_title()
	await _frames(8)
	var title_again: Control = current_scene as Control
	_check(title_again != null, "返回标题成功")
	if title_again != null:
		var continue_button: Button = title_again.get_node("%StartGame")
		_check(continue_button.text == "继续游戏", "返回标题后按钮为继续游戏")
		continue_button.pressed.emit()
		await _frames(10)
		var game_again: Control = current_scene as Control
		_check(game_again != null and game_again._vn != null, "继续游戏重新进入游戏")
		_check(game_again._vn.scene_id == home_scene and game_again._vn._full_text == location_text
			and _state.position().get("node_id") == location_node and _state.schedule() == schedule_before,
			"继续游戏恢复地点、同一句对白与日程")
		game_again._vn._toggle_pause()
		game_again._vn._pause_overlay._manual_slots_button.pressed.emit()
		game_again._vn._pause_overlay._slots._loads[2].pressed.emit()
		await _frames(10)
		game_again = current_scene as Control
		_check(game_again._vn.scene_id == "prologue" and game_again._vn.node_index == overwritten.get("node_index"),
			"剧情暂停可从磁盘载入另一槽并恢复对应对白")

		# Load an older manual slot through the real title UI and inspect the disk save.
		game_again._exit_to_title()
		await _frames(8)
		var shell_for_load: Control = current_scene as Control
		shell_for_load._open_saves()
		shell_for_load._save_slots._loads[1].pressed.emit()
		await _frames(10)
		var reloaded_auto: Dictionary = _state.read_slot(AUTO_SLOT)
		_check(reloaded_auto.get("scene_id") == manual_slot.get("scene_id")
			and reloaded_auto.get("node_index") == manual_slot.get("node_index"), "读取手动存档后磁盘上的继续位置同步")
		_check(_state.read_slot(1) == manual_slot, "读取手动存档保留原槽内容")
	_finish()


func _finish() -> void:
	print("[mainline] checks=%d failures=%d" % [_checks, _failures])
	if _failures == 0:
		print("MAINLINE_PROBE_OK")
	else:
		print("MAINLINE_PROBE_FAILED")
	quit(0 if _failures == 0 else 1)
