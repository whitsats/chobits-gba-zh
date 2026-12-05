extends Control
## 游戏根节点：在 VN / 地图 / 小游戏三个屏幕之间切换，并维护存档位置。

const ENDING_REGISTRY := preload("res://game/ending_registry.gd")

var _vn: Control
var _map: Control
var _minigame: Control
var _shop: Control
var _wardrobe: Control
var _endings: Control
var _pause: Control
var _system_origin := "map"
var _op: Control
var _op_start_scene := ""
var _op_start_node := 0
var _day_flow: RefCounted
var _day_flow_day := 0
var _day_card_pending := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_contents = true
	_vn = load("res://game/vn_screen.gd").new()
	_map = load("res://game/map_screen.gd").new()
	_minigame = load("res://game/minigame_screen.gd").new()
	_shop = load("res://game/shop_screen.gd").new()
	_wardrobe = load("res://game/wardrobe_screen.gd").new()
	_endings = load("res://game/ending_screen.gd").new()
	for screen in [_vn, _map, _minigame, _shop, _wardrobe, _endings]:
		screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(screen)
		if screen in [_shop, _wardrobe, _endings]:
			screen.hide()
	_vn.minigame_requested.connect(_on_minigame)
	_vn.map_requested.connect(_on_map)
	_vn.exit_requested.connect(_exit_to_title)
	_vn.manual_slot_loaded.connect(_resume_loaded_slot)
	_vn.ending_preview_requested.connect(_open_ending_from_card)
	_vn.scene_changed.connect(_on_vn_scene_changed)
	_vn.node_changed.connect(_on_vn_node_changed)
	_vn.scene_finished.connect(_on_vn_scene_finished)
	_vn.day_flow_requested.connect(_on_day_flow_requested)
	_vn.flow_choice_selected.connect(_on_flow_choice)
	_map.location_selected.connect(_on_location)
	_map.exit_requested.connect(_toggle_pause)
	_minigame.finished.connect(_on_minigame_finished)
	_minigame.cancelled.connect(_toggle_pause)
	_shop.exit_requested.connect(_close_system)
	_wardrobe.exit_requested.connect(_close_system)
	_endings.exit_requested.connect(_close_system)
	_pause = preload("res://game/pause_menu.gd").new()
	add_child(_pause)
	_pause.manual_slot_loaded.connect(_resume_loaded_slot)
	_pause.resume_requested.connect(_toggle_pause)
	_pause.save_requested.connect(_save_activity)
	_pause.title_requested.connect(_exit_activity)
	_pause.advance_requested.connect(_advance_schedule)
	_pause.shop_requested.connect(_open_shop)
	_pause.wardrobe_requested.connect(_open_wardrobe)
	_pause.endings_requested.connect(_open_endings)
	_op = load("res://game/startup_sequence.gd").new()
	_op.visible = false
	add_child(_op)
	_op.finished.connect(_on_op_finished)

	# 标题页「剧本档案」不写存档位置：只读查看全部译稿。
	var requested := GameState.take_requested_scene()
	if not requested.is_empty() and not SceneData.scene(requested).is_empty():
		_show_vn()
		_vn.load_scene(requested, 0, false)
		return

	# 日程中途退出/冷启动：flow 状态比 VN 的场景位置更权威，先恢复它。
	var saved_flow := GameState.flow_state()
	if GameState.has_flow_state():
		_show_vn()
		_start_day_flow(str(saved_flow.get("day_name", "day01")), saved_flow)
		return

	if _restore_completed_day():
		return
	var position := GameState.position()
	var start_scene := str(position.get("scene", ""))
	var start_node := int(position.get("node", 0))
	var resuming := not start_scene.is_empty() and not SceneData.scene(start_scene).is_empty()
	if not resuming:
		start_scene = SceneData.start_scene
		start_node = 0
	else:
		start_node = SceneData.resolve_node(start_scene, str(position.get("node_id", "")), start_node)
	if _should_play_op(start_scene, start_node, str(position.get("scene", ""))):
		_begin_op(start_scene, start_node)
	else:
		_show_vn()
		_vn.load_scene(start_scene, start_node, true, _saved_presentation(start_scene, start_node), resuming)


func _saved_presentation(scene_id: String, node_index: int) -> Dictionary:
	var position := GameState.position()
	if position["scene"] != scene_id or position["node"] != node_index:
		return {}
	var presentation := GameState.presentation()
	if presentation.has("bgm"):
		var bgm := str(presentation["bgm"])
		if bgm.is_empty():
			AudioLayer.stop_bgm()
		else:
			AudioLayer.request_bgm(bgm)
	return presentation


func _should_play_op(scene_id: String, start_node: int, saved_scene: String) -> bool:
	if not GameState.has_session() or GameState.has_flag("op_seen"):
		return false
	if not saved_scene.is_empty() or start_node != 0 or scene_id != SceneData.start_scene:
		return false
	var config: Variant = SceneData.scene(scene_id).get("op", {})
	return config is Dictionary and not (config as Dictionary).is_empty()


func _begin_op(scene_id: String, start_node: int) -> void:
	_op_start_scene = scene_id
	_op_start_node = start_node
	_vn.hide()
	_map.hide()
	_minigame.hide()
	# 时间轴第 0 帧自己请求 B01（startup_sequence.json 的 audio.start_frame=0）；
	# B01 从 0.000s 起播，135 条目共 91.5s（v2），与原版冷启动 t_op 3.82s 起对齐。
	if not _op.is_ready_to_play():
		_op.load_timeline()
	_op.show()
	_op.start()


func _on_op_finished(skipped: bool) -> void:
	print("[op] handoff skipped=%s scene=%s node=%d" % [skipped, _op_start_scene, _op_start_node])
	# OP 的 B01 是原版片头片段，不把它带进序章；序章首节点改播原版 B15。
	AudioLayer.stop_bgm()
	# 只看过一次就记入存档；跳过也算看过。
	GameState.add_flag("op_seen")
	_op.hide()
	_show_vn()
	_vn.load_scene(_op_start_scene, _op_start_node)


func _show_vn() -> void:
	_pause.hide()
	_map.hide()
	_minigame.hide()
	_shop.hide()
	_wardrobe.hide()
	_endings.hide()
	if _op != null:
		_op.hide()
	_vn.show()


func _on_minigame(mode: String, level: int, win_scene: String, win_node: int) -> void:
	_vn.hide()
	_map.hide()
	_minigame.show()
	_minigame.set_meta("win_scene", win_scene)
	_minigame.set_meta("win_node", win_node)
	_minigame.set_process(true)
	var seed: Variant = GameState.presentation().get("minigame_seed", 0)
	_minigame.start_game(mode, level, seed if seed is int else 0)
	var presentation: Dictionary = _vn.presentation_snapshot()
	presentation["minigame_seed"] = _minigame.current_seed()
	GameState.checkpoint_position(presentation)


func _on_minigame_finished(_level: int, score: int, _perfect: bool) -> void:
	# 下一节点可能立即查询成绩。和返回剧情的位置一起写入自动存档。
	GameState.record_exercise_score(score)
	_show_vn()
	var win_scene := str(_minigame.get_meta("win_scene", _vn.scene_id))
	var win_node := int(_minigame.get_meta("win_node", 0))
	if win_scene == _vn.scene_id:
		_vn.continue_same_scene(win_node)
	else:
		_vn.load_scene(win_scene, win_node, true, {}, false, _day_flow != null and _day_flow.is_active())


func _on_map(map_id: String, source_scene: String, source_node: int) -> void:
	_vn.hide()
	_minigame.hide()
	_shop.hide()
	_wardrobe.hide()
	_endings.hide()
	_map.show()
	_map.show_map(map_id)
	GameState.set_position(source_scene, source_node)
	GameState.checkpoint_position({"bgm": AudioLayer.current_bgm_id()})


func _on_location(_location_id: String, scene_id: String) -> void:
	_show_vn()
	_vn.load_scene(scene_id, 0)


func _open_shop() -> void:
	_system_origin = "minigame" if _minigame.visible else "map"
	_pause.hide()
	_vn.hide()
	_map.hide()
	_minigame.hide()
	_shop.show()
	_shop.open()


func _open_wardrobe() -> void:
	_system_origin = "minigame" if _minigame.visible else "map"
	_pause.hide()
	_vn.hide()
	_map.hide()
	_minigame.hide()
	_wardrobe.show()
	_wardrobe.open()


func _open_endings() -> void:
	_system_origin = "minigame" if _minigame.visible else "map"
	_pause.hide()
	_vn.hide()
	_map.hide()
	_minigame.hide()
	_endings.show()
	_endings.open()


func _open_ending_from_card(id: String) -> void:
	_system_origin = "ending_card"
	_vn.hide()
	_endings.open(id)


func _close_system() -> void:
	if not _system_is_open():
		return
	_shop.hide()
	_wardrobe.hide()
	_endings.hide()
	if _system_origin == "ending_card":
		_show_vn()
		return
	if _system_origin == "minigame":
		_minigame.show()
		_minigame.set_process(false)
	else:
		_map.show()
		_map.show_map(_map.map_id)
	_pause.open()


func _system_is_open() -> bool:
	return _shop.visible or _wardrobe.visible or _endings.visible


func _advance_schedule() -> void:
	if _day_flow != null and _day_flow.is_active():
		return
	var error := GameState.advance_period()
	_pause.show_schedule_result(error)
	if error == OK and _map.visible:
		_map.show_map(_map.map_id)


func _on_vn_scene_changed(_scene_id: String, _node_index: int) -> void:
	if _day_flow != null and _day_flow.is_active():
		_day_flow.on_event_node(_scene_id, _node_index)
	if _vn.visible:
		_vn.checkpoint()


func _on_vn_node_changed(_scene_id: String, node_index: int) -> void:
	# 只更新 DayFlow 的内存节点，不逐句写盘；玩家 checkpoint 时会把当前
	# flow.event_node 一起写入自动档，避免中途存档恢复重播整个事件。
	if _day_flow != null and _day_flow.is_active():
		_day_flow.on_event_node(_scene_id, node_index)


func _on_day_flow_requested(scene_id: String) -> void:
	var day_name := scene_id.trim_prefix("vm_").trim_suffix("_flow")
	if day_name.is_empty():
		_vn.show_flow_end("日程错误", "无法从场景 %s 解析日期" % scene_id)
		return
	_start_day_flow(day_name)


func _start_day_flow(day_name: String, saved: Dictionary = {}) -> void:
	_day_card_pending = saved.is_empty()
	_day_flow = load("res://game/day_flow.gd").new()
	_day_flow.event_requested.connect(_on_day_flow_event)
	_day_flow.map_requested.connect(_on_day_flow_map)
	_day_flow.finished.connect(_on_day_flow_finished)
	_day_flow.failed.connect(_on_day_flow_failed)
	_show_vn()
	_day_flow.start(day_name, saved)


func _on_day_flow_event(scene_id: String, node_index: int, resuming: bool) -> void:
	_show_vn()
	_vn.show_flow_context(_day_flow.current_day(), _day_flow.current_location())
	var presentation := _saved_presentation(scene_id, node_index) if resuming else {}
	_vn.load_scene(scene_id, node_index, true, presentation, resuming, true)
	_show_pending_day_card()


func _on_day_flow_map(prompt: String, options: Array) -> void:
	_show_vn()
	_vn.show_flow_context(_day_flow.current_day())
	_vn.present_flow_choice(prompt, options)
	_show_pending_day_card()


## 每天第一个日程画面出现时补一张原版 ViewDay 式日期卡；续档和中途恢复不重复显示。
func _show_pending_day_card() -> void:
	if not _day_card_pending or _day_flow == null:
		return
	_day_card_pending = false
	_vn.show_day_card(_day_flow.current_day(), _day_flow.current_period())


func _on_flow_choice(option: Dictionary) -> void:
	if _day_flow != null and _day_flow.is_active():
		_day_flow.choose(option)


func _on_vn_scene_finished() -> void:
	if _day_flow != null and _day_flow.is_active():
		_day_flow.event_finished()


func _on_day_flow_finished(day: int) -> void:
	_day_card_pending = false
	_day_flow_day = day
	GameState.clear_flow_state()
	GameState.set_position("vm_day%02d_flow" % day, 0)
	# 第 1～13 天结束就进入下一天；第 14 天结束才停到日程结束卡。
	# 之前这里固定停在第 2 天，导致第 3 天以后的日程数据虽然已生成，
	# 真实控制器却永远不会自动进入。
	if day < 14:
		GameState.set_day(day + 1, 0)
		_start_day_flow("day%02d" % (day + 1))
		return
	_day_flow = null
	var registry := ENDING_REGISTRY.new()
	var result := GameState.complete_day_flow(registry.matching_ids(GameState))
	_show_completed_day(registry, result)


func _restore_completed_day() -> bool:
	var position := GameState.position()
	var scene := str(position.scene)
	var saved := GameState.presentation()
	if scene == GameState.LAST_DAY_FLOW and saved.has("ending_id"):
		_show_completed_day(ENDING_REGISTRY.new())
		return true

	# 旧版结算留下第 14 天入口；按过返回按钮的旧档会指向最后一个事件的 end。
	if not GameState.is_last_schedule_period():
		return false
	var endings: PackedStringArray = GameState.snapshot().get("endings", PackedStringArray())
	var legacy_event_end: bool = scene.begins_with("vm_Event") and position.node_id == "vm_end" and not endings.is_empty()
	if scene != GameState.LAST_DAY_FLOW and not legacy_event_end:
		return false
	var registry := ENDING_REGISTRY.new()
	var matches := registry.matching_ids(GameState) if endings.is_empty() else PackedStringArray([endings[-1]])
	var result := GameState.complete_day_flow(matches)
	_show_completed_day(registry, result)
	return true


func _show_completed_day(registry: EndingRegistry, save_result := OK) -> void:
	var id := str(GameState.presentation().get("ending_id", ""))
	var row := registry.entry(id)
	var title := str(row.get("title", "第 14 天结束"))
	var body := "已走完第 1～14 天的日程。"
	if not row.is_empty():
		body = "已达成%s，可在结局回顾中查看。" % title
	_show_vn()
	_vn.show_flow_end(title, body, save_result, id if not row.is_empty() else "")
	_vn.fade_in_end_card()


func _on_day_flow_failed(message: String) -> void:
	_day_card_pending = false
	GameState.set_position("vm_day%02d_flow" % maxi(1, _day_flow.current_day()), 0)
	_vn.show_flow_end("日程错误", message)
	_day_flow = null


func _exit_to_title() -> void:
	AudioLayer.stop_bgm()
	AudioLayer.stop_voice()
	get_tree().change_scene_to_file("res://touch_shell.tscn")


func _resume_loaded_slot() -> void:
	AudioLayer.stop_bgm()
	AudioLayer.stop_voice()
	get_tree().change_scene_to_file("res://game/game.tscn")


func _toggle_pause() -> void:
	if _pause.visible:
		if _pause.back_from_slots():
			return
		_pause.hide()
		if _minigame.visible:
			_minigame.set_process(true)
	else:
		if _minigame.visible:
			_minigame.set_process(false)
		_pause.set_schedule_advance_available(_day_flow == null or not _day_flow.is_active())
		_pause.open()


func _save_activity() -> void:
	_pause.show_save_result(GameState.checkpoint_position())


func _exit_activity() -> void:
	var error := GameState.checkpoint_position()
	if error != OK:
		_pause.show_save_result(error)
		return
	_exit_to_title()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _system_is_open():
		get_viewport().set_input_as_handled()
		_close_system()
		return
	if (_map.visible or _minigame.visible) and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_toggle_pause()


func _notification(what: int) -> void:
	if not is_node_ready():
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_visible_in_tree() and _system_is_open():
		# 等本次通知传完，再让地图或小游戏可见，防止同一次返回穿过暂停菜单。
		_close_system.call_deferred()
		return
	if what != NOTIFICATION_APPLICATION_PAUSED or not GameState.has_session():
		return
	if _minigame.visible:
		if not _pause.visible:
			_toggle_pause()
		GameState.checkpoint_position()
	elif _map.visible:
		GameState.checkpoint_position()
	elif _vn.visible:
		_vn.checkpoint()
	elif _system_is_open():
		GameState.checkpoint_position()
