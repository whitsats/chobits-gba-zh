extends Node
## 无头 VN 点击推进检查：通过 SubViewport 注入真实鼠标点击，而不是直接调 _advance()。
##   Godot_v4.7.2-stable_win64_console.exe --headless --path port res://tests/vn_click_checks.tscn
##
## 覆盖：序章（含唧立绘/背景切换）与第 1 天早晨；每次点击都必须推进到不同中文台词，
## 台词必须等于最新 translation.jsonl / translation-extra.jsonl 的 zh_full（展开名字控制符）。

const VIEW_SIZE := Vector2i(1920, 1080)
const CLICK_POSITION := Vector2(960, 880)
const EXPECTED_SOURCE_LINES := 7036

var _checks := 0
var _failures := 0
var _clicks := 0
var _vp: SubViewport
var _vn: Control
var _latest: Dictionary = {}


func _ready() -> void:
	await _run()
	print("[vn-click-checks] checks=%d failures=%d" % [_checks, _failures])
	if _failures == 0:
		print("VN_CLICK_CHECKS_OK")
	else:
		print("VN_CLICK_CHECKS_FAILED")
	get_tree().quit(0 if _failures == 0 else 1)


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if ok:
		print("[vn-click] PASS ", message)
	else:
		_failures += 1
		printerr("[vn-click] FAIL: ", message)


func _run() -> void:
	_latest = _read_latest_translations()
	_check(_latest.size() == EXPECTED_SOURCE_LINES,
		"最新译稿条数 = %d（实际 %d）" % [EXPECTED_SOURCE_LINES, _latest.size()])
	await _setup_viewport()

	# 序章 43→47：秀树→唧→秀树，唧节点必须有立绘；文本必须逐句变化。
	await _check_sequence("prologue", 43, 4, "序章 43→47", 2)
	# 序章 75→78：唧→秀树→新保，新保节点切换背景 BG_motoheya_m。
	await _check_sequence("prologue", 75, 3, "序章 75→78", 1)
	# 第 1 天早晨：丝茉茉/秀树交替，独立于序章验证修复不是单场景特例。
	await _check_sequence("day1_morning", 0, 6, "第 1 天早晨 0→6", 2)

	# 唧立绘不应在下一句秀树时继续残留（在 BG_motoheya_m 背景上的唧→秀树对白段）。
	var portrait_seen := false
	var portrait_cleared := false
	_vn.load_scene("prologue", 62)
	await _frames(2)
	await _click_advance()
	var at_chii := _snapshot()
	portrait_seen = bool(at_chii["portrait"])
	await _click_advance()
	await _click_advance()
	var after_chii := _snapshot()
	portrait_cleared = not bool(after_chii["portrait"])
	_check(portrait_seen, "序章唧节点显示立绘")
	_check(portrait_cleared, "序章唧之后切换秀树时清除立绘（实际 visible=%s）" % str(after_chii["portrait"]))

	# 背景/CG 切换必须在真实点击推进后发生（BG_motoheya_m → 114_grp99 → BG_motoheya_m）。
	_vn.load_scene("prologue", 75)
	await _frames(2)
	var before_bg := str(_snapshot()["background"])
	await _click_advance()
	var mid_bg := str(_snapshot()["background"])
	await _click_advance()
	var after_bg := str(_snapshot()["background"])
	_check(before_bg == "BG_motoheya_m" and mid_bg == "114_grp99" and after_bg == "BG_motoheya_m",
		"序章点击推进切换 CG 与背景：%s → %s → %s" % [before_bg, mid_bg, after_bg])
	_check(_clicks == 18, "真实点击总数 = 18（每句点击前已揭示）")

	_vn._reveal()
	var previous_node: int = _vn.node_index
	_vn._toggle_ui()
	_vn._toggle_auto()
	_vn._process(2.0)
	_check(_vn.node_index == previous_node and not _vn._panel.visible, "隐藏对白时自动播放暂停")
	await _click_once()
	_check(_vn.node_index == previous_node and _vn._panel.visible, "点击先恢复界面，保留当前对白")
	_vn._toggle_skip()
	_check(_vn._skip and not _vn._auto, "快进与自动播放互斥")
	_vn._stop_auto_advance()
	_vn._show_choices({"options": [{"text": "测试选项", "node": previous_node}]})
	await _frames(2)
	await _click_once()
	_check(_vn._choice_box.visible and _vn.node_index == previous_node, "点击选项外空白不会跳过选择")
	_vn._choice_box.hide()

	# Supply both delivery paths of a touch when Godot's touch-to-mouse is enabled.
	var touch := InputEventScreenTouch.new()
	touch.position = CLICK_POSITION
	touch.pressed = true
	_vp.push_input(touch, true)
	await _click_once()
	touch = InputEventScreenTouch.new()
	touch.position = CLICK_POSITION
	touch.pressed = false
	_vp.push_input(touch, true)
	_check(_vn.node_index == previous_node + 1, "触控事件与模拟鼠标事件只推进一次")

	# 日期卡用全屏 STOP 层吃掉真实点击：只收卡片，不推进卡片下面的台词。
	_vn.load_scene("prologue", 43)
	await _frames(2)
	await _wait_revealed()
	_vn.show_day_card(2)
	await _frames(2)
	var card_node: int = _vn.node_index
	await _click_once()
	var deadline := Time.get_ticks_msec() + 2000
	while _vn._day_card.visible and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(not _vn._day_card.visible and _vn.node_index == card_node,
		"日期卡显示时真实点击只收起卡片，不推进台词（节点 %d）" % card_node)
	_check(_vn._panel.visible and _vn._panel.modulate.a == 1.0, "日期卡收起后对话区恢复显示")

	# 日期胶囊只属于日程段落：序章/普通事件/结局不能顶着上一场的日期。
	GameState.create_session("胶囊检查")
	GameState.set_day(7, 1)
	_vn.show_flow_context(7)
	await _frames(1)
	_check(_vn._schedule_chip.visible and _vn._schedule_badge.text.begins_with("第 7 天"),
		"日程段落显示日期胶囊")
	_vn.load_scene("prologue", 43)
	await _frames(2)
	_check(not _vn._schedule_chip.visible and _vn._schedule_badge.text.is_empty(),
		"无日程的普通场景不残留日期胶囊")
	_check(_vn._schedule_chip.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"日期胶囊不拦截输入")

	await _check_reading_experience()
	_check_activity_back()
	_vp.queue_free()
	await _frames(2)


func _check_activity_back() -> void:
	_vn.present_flow_choice("行动地图 · 第 7 天 · 下午", [
		{"text": "公园", "location_id": "kouenn", "flow_point": 1, "vm_arg1": 1},
	])
	_vn._toggle_pause()
	_vn._pause_overlay.shop_requested.emit()
	_check(_vn._activity_open and _vn._shop.visible and _vn._paused and not _vn._action_map.visible,
		"在行动地图暂停页打开商店")
	_vn.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(not _vn._activity_open and not _vn._shop.visible and not _vn._activity_backdrop.visible
		and _vn._paused and _vn._pause_overlay.visible and _vn._action_map.visible,
		"Android 返回先关闭商店并回到原行动地图的暂停页")
	var cancel := InputEventAction.new()
	cancel.action = "ui_cancel"
	cancel.pressed = true
	_vn._unhandled_input(cancel)
	_check(not _vn._paused and not _vn._pause_overlay.visible and _vn._action_map.visible
		and _vn.choice_buttons().size() == 1, "再次返回可继续选择原有地图地点")


func _check_reading_experience() -> void:
	GameState.create_session("阅读体验")
	UiStyle.set_reading_large(false)
	_vn._apply_reading_size()
	_vn.load_scene("prologue", 43)
	_vn._reveal()
	var context: String = _vn._text_label.text
	_vn._show_choices({"prompt": "Event002 · VM", "options": [{"text": "确认", "node": 44}]})
	_check(_vn._choice_heading.text == "请选择" and _vn._text_label.text == context,
		"剧情选择隐藏 VM 标记并保留上一句")
	_vn._toggle_pause()
	_vn._pause_overlay.reading_size_requested.emit()
	_check(UiStyle.reading_large() and _vn._text_label.get_theme_font_size("font_size") == 50,
		"暂停菜单可切换持久化的大字模式")
	_vn._pause_continue()

	var options := []
	for place in [["公园", "kouenn"], ["关预备校", "seki"], ["山谷书店", "yama"], ["居酒屋「乐意之至」", "yorokonde"]]:
		var point := options.size() + 1
		options.append({"text": place[0], "location_id": place[1], "flow_point": point, "vm_arg1": point})
	options.append({"text": "不去（结束本时段）", "id": "skip", "vm_arg1": -1})
	GameState.set_day(7, 1)
	_vn.show_flow_context(7)
	_vn.present_flow_choice("行动地图 · 第 7 天 · 下午", options)
	var layout_ok := true
	for width in [1920, 2160, 2340, 2400, 2520]:
		_vp.size = Vector2i(width, 1080)
		_vn._margins.insets = Vector4(112, 30, 112, 35)
		_vn._layout()
		await _frames(2)
		var buttons: Array = _vn.choice_buttons()
		for index in buttons.size():
			var rect: Rect2 = buttons[index].get_global_rect()
			layout_ok = (layout_ok and rect.position.y >= 30.0 and rect.end.y <= 1045.0
				and rect.position.x >= 112.0 and rect.end.x <= width - 112.0)
			for previous in index:
				layout_ok = layout_ok and not rect.intersects(buttons[previous].get_global_rect())
	_check(layout_ok and not _vn._panel.visible and _vn.choice_buttons().size() == 5,
		"五种手机横屏下，大字地图按钮各自可点且完整显示")
	var chosen: Array[int] = []
	_vn.flow_choice_selected.connect(func(option: Dictionary) -> void: chosen.append(int(option["vm_arg1"])))
	var history: Button = _vn._action_map._history
	await _click_once(history.get_global_rect().get_center())
	_check(_vn._history_overlay.visible and _vn._action_map.visible, "在地图上打开履历可保留地点选择")
	_vn._close_history()
	await _click_once(Vector2(128, 45))
	_check(_vn._action_map.visible and chosen.is_empty(), "点击地图空白不会选择地点")
	var spot: Button = _vn.choice_buttons()[2]
	await _click_once(spot.get_global_rect().get_center())
	_check(not _vn._action_map.visible and chosen == [3], "真实地点点击只发出一次日程分支编号")
	_vn.present_flow_choice("行动地图 · 第 7 天 · 下午", options)
	await _frames(2)
	var skip: Button = _vn.choice_buttons().back()
	await _click_once(skip.get_global_rect().get_center())
	_check(not _vn._action_map.visible and chosen == [3, -1], "结束本时段单独发出跳过请求")
	var map: Control = _vn._action_map
	var example_layout := {
		"background": SceneData.map("day1").get("background"),
		"locations": [{"id": "seki", "anchor": [0.32, 0.37]}, {"id": "kouenn", "anchor": [0.5, 1.2]}],
	}
	_check(map._apply_layout_data(example_layout) and not map._anchors.has("kouenn"),
		"可独立配置图片与地点锚点，越界坐标不绑定到图上")
	_vn.present_flow_choice("行动地图 · 第 7 天 · 下午", options)
	await _frames(2)
	var school: Button = _vn.choice_buttons()[1]
	var actual_pin: Vector2 = map._pins.get(school, Vector2.INF)
	_check(actual_pin.is_equal_approx(map._art.size * Vector2(0.32, 0.37))
		and school.get_parent() == map._board, "有底图坐标后地点会回到图上")
	await _click_once(school.get_global_rect().get_center())
	_check(chosen == [3, -1, 2], "切换底图坐标后点击仍提交同一日程编号")

	# 图钉本身（玫瑰色圆点）也要能点中，而不是只能点旁边的文字标签。
	_vn.present_flow_choice("行动地图 · 第 7 天 · 下午", options)
	await _frames(2)
	var pin_button: Button = _vn.choice_buttons()[1]
	var pin_local: Vector2 = map._pins.get(pin_button, Vector2.INF)
	var pin_global: Vector2 = map._markers.get_global_transform() * pin_local if pin_local.is_finite() else Vector2.INF
	var pin_covered := false
	for other: Button in _vn.choice_buttons():
		if other != pin_button and other.get_global_rect().has_point(pin_global):
			pin_covered = true
	_check(pin_local.is_finite() and not pin_covered, "图钉中心没有被文字标签盖住")
	await _click_once(pin_global)
	_check(chosen == [3, -1, 2, 2], "直接点图钉也能进入地点")

	_vn._history.clear()
	for number in 80:
		_vn._add_history({"speaker": "测试", "text": "台词 %d" % number, "node": number})
	_vn._open_history()
	await _frames(5)
	var scroll: ScrollBar = _vn._history_scroll.get_v_scroll_bar()
	_check(_vn._history_list.get_child_count() == 41 and scroll.value >= scroll.max_value - scroll.page - 1.0,
		"打开履历只显示最近四十句并滚到最后")
	_vn._history_list.get_child(0).pressed.emit()
	_check(_vn._history_list.get_child_count() == 80, "履历可向前加载")
	_vn._close_history()
	UiStyle.set_reading_large(false)


func _setup_viewport() -> void:
	_vp = SubViewport.new()
	_vp.size = VIEW_SIZE
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.handle_input_locally = true
	add_child(_vp)
	_vn = load("res://game/vn_screen.gd").new()
	_vn.size = Vector2(VIEW_SIZE)
	_vp.add_child(_vn)
	await _frames(4)
	_check(_vn._panel != null and _vn._panel.size.x > 0.0, "VN 对话区已布局")
	_check(_vn._stage.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"VN 背景舞台为 IGNORE，点击可穿透")


func _check_sequence(scene_id: String, start_node: int, advances: int, label: String, min_speakers: int) -> void:
	_vn.load_scene(scene_id, start_node)
	await _frames(2)
	_check(_vn.scene_id == scene_id, "%s 载入场景 %s" % [label, scene_id])
	await _wait_revealed()
	var seen_texts := {}
	var seen_speakers := {}
	var initial := _snapshot()
	seen_texts[str(initial["text"])] = true
	seen_speakers[str(initial["speaker"])] = true
	_check(_matches_latest(initial), "%s 首句为最新中文译文：%s" % [label, str(initial["text"])])
	_print_snapshot(label, start_node, initial)
	for step in advances:
		var before := _snapshot()
		await _click_advance()
		await _wait_revealed()
		var current := _snapshot()
		_check(str(current["text"]) != str(before["text"]),
			"%s 第 %d 次点击推进到不同台词" % [label, step + 1])
		_check(not seen_texts.has(str(current["text"])),
			"%s 第 %d 次点击文本未重复" % [label, step + 1])
		_check(_matches_latest(current),
			"%s 第 %d 次点击文本等于最新译稿" % [label, step + 1])
		seen_texts[str(current["text"])] = true
		seen_speakers[str(current["speaker"])] = true
		_print_snapshot(label, int(_vn.node_index), current)
	_check(seen_texts.size() >= advances + 1,
		"%s 共看到 %d 条不同台词" % [label, seen_texts.size()])
	_check(seen_speakers.size() >= min_speakers,
		"%s 至少出现 %d 个不同说话人（实际 %d）" % [label, min_speakers, seen_speakers.size()])


func _click_advance() -> void:
	await _wait_revealed()
	await _click_once()


func _wait_revealed() -> void:
	for _i in 2400:
		if not bool(_vn._typing):
			return
		await get_tree().process_frame
	_check(false, "等待当前句揭示完成超时")


func _click_once(position := CLICK_POSITION) -> void:
	_clicks += 1
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = position
	_vp.push_input(down, true)
	await get_tree().process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = position
	_vp.push_input(up, true)
	await get_tree().process_frame


func _snapshot() -> Dictionary:
	return {
		"text": str(_vn._full_text),
		"speaker": str(_vn._name_label.text),
		"portrait": bool(_vn._portrait.visible),
		"background": str(_vn._stage.asset_id),
		"line": str(_vn._node.get("line", "")),
	}


func _matches_latest(snapshot: Dictionary) -> bool:
	var line_id := str(snapshot["line"])
	if line_id.is_empty() or not _latest.has(line_id):
		return false
	var expected := SceneData.clean_text(str(_latest[line_id]))
	return not expected.is_empty() and str(snapshot["text"]) == expected


func _print_snapshot(label: String, node_index: int, snapshot: Dictionary) -> void:
	print("[vn-click] %s node=%d speaker=%s text=%s background=%s portrait=%s" % [
		label, node_index, str(snapshot["speaker"]), str(snapshot["text"]),
		str(snapshot["background"]), str(snapshot["portrait"]),
	])


func _read_latest_translations() -> Dictionary:
	var out := {}
	var root := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	for rel: String in ["data/translation.jsonl", "data/translation-extra.jsonl"]:
		var file := FileAccess.open(root.path_join(rel), FileAccess.READ)
		if file == null:
			continue
		while not file.eof_reached():
			var raw := file.get_line()
			if raw.strip_edges().is_empty():
				continue
			var row: Variant = JSON.parse_string(raw)
			if not row is Dictionary:
				continue
			var zh := str(row.get("zh_full", ""))
			if zh.is_empty():
				zh = str(row.get("zh", ""))
			if not str(row.get("id", "")).is_empty() and not zh.is_empty():
				out[str(row["id"])] = zh
	return out


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame
