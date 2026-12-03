extends Node
## 无头小游戏契约检查：
##   Godot_v4.7.2-stable_win64_console.exe --headless --path port res://tests/minigame_checks.tscn

var _checks := 0
var _failures := 0


func _ready() -> void:
	await _run()
	get_tree().quit(0 if _failures == 0 else 1)


func _run() -> void:
	_check(MinigameEngine.ROUNDS == 2, "每级 2 组")
	_check(MinigameEngine.BEATS_PER_ROUND == 8, "每组 8 拍")
	_check(MinigameEngine.TOTAL_BEATS == 16, "合计 16 拍")
	_check(is_equal_approx(MinigameEngine.beat_seconds(1), 0.55), "Lv1 节拍 0.55s")
	_check(is_equal_approx(MinigameEngine.beat_seconds(20), 0.28), "Lv20 节拍 0.28s")

	var last_beat := 1.0
	for level in range(1, 21):
		var expected_count := 2 if level <= 3 else (4 if level <= 6 else (6 if level <= 9 else 8))
		_check(MinigameEngine.action_count(level) == expected_count,
			"Lv%d 动作数 %d" % [level, expected_count])
		var beat := MinigameEngine.beat_seconds(level)
		_check(beat <= last_beat + 0.0001, "Lv%d 节拍不慢于上一级" % level)
		last_beat = beat
		var actions := MinigameEngine.visible_actions(level)
		_check(actions.size() == expected_count and actions.max() == expected_count - 1,
			"Lv%d 槽位连续 0..%d" % [level, expected_count - 1])

	_check(MinigameEngine.mode_title("morning_exercise") == "醒神操", "模式标题：醒神操")
	_check(MinigameEngine.mode_title("sumomo_dance") == "丝茉茉舞", "模式标题：丝茉茉舞")

	var engine := MinigameEngine.new()
	engine.configure(1, "morning_exercise", 42)
	_check(engine.sequence.size() == 16, "序列长度 16")
	var only_low := true
	for action in engine.sequence:
		only_low = only_low and action < 2
	_check(only_low, "Lv1 只出现 2 种动作")
	_check(engine.phase == MinigameEngine.Phase.IDLE, "configure 后待机")

	var same := MinigameEngine.new()
	same.configure(1, "morning_exercise", 42)
	_check(same.sequence == engine.sequence, "同 seed 序列可复现")

	var demo_actions: Array[int] = []
	engine.event_occurred.connect(func(event: String, action: int) -> void:
		if event == "demo" or event == "demo_beat":
			demo_actions.append(action)
	)
	engine.start()
	_check(engine.phase == MinigameEngine.Phase.DEMO and engine.demo_revealed == 1, "开始进入演示")
	for _i in 8:
		engine.advance(engine.beat_duration())
	_check(engine.phase == MinigameEngine.Phase.READY, "8 拍演示后留出准备时间")
	_check(engine.submit(0) == "ignored" and engine.beat_index == 0, "准备时触碰动作键不会消耗首拍")
	engine.advance(MinigameEngine.READY_SECONDS * 0.5)
	_check(engine.phase == MinigameEngine.Phase.READY, "准备时间未结束时仍不计分")
	engine.advance(MinigameEngine.READY_SECONDS * 0.5)
	_check(engine.phase == MinigameEngine.Phase.INPUT and engine.beat_time == 0.0, "作答首拍得到完整时间")
	_check(PackedInt32Array(demo_actions) == engine.sequence.slice(0, 8), "首拍及连续重复动作都触发演示事件")
	for _i in 8:
		_check(engine.submit(engine.current_expected()) == "hit", "作答命中")
	_check(engine.phase == MinigameEngine.Phase.ROUND_BREAK, "第一组后进入组间结算")
	_check(engine.round_score() == 8, "第一组 8/8")
	engine.next_round()
	for _i in 8:
		engine.advance(engine.beat_duration())
	engine.advance(MinigameEngine.READY_SECONDS)
	for _i in 8:
		_check(engine.submit(engine.current_expected()) == "hit", "第二组作答命中")
	_check(engine.phase == MinigameEngine.Phase.DONE, "两组合计后结束")
	_check(engine.score() == 16 and engine.perfect(), "16/16 完美")
	_check(PackedInt32Array(demo_actions) == engine.sequence, "两组逐拍演示与实际题目顺序一致")
	_check(engine.submit(0) == "ignored", "结束后不再接受输入")

	var miss := MinigameEngine.new()
	miss.configure(1, "morning_exercise", 7)
	miss.start()
	for _i in 8:
		miss.advance(miss.beat_duration())
	miss.advance(MinigameEngine.READY_SECONDS)
	var expected := miss.current_expected()
	_check(miss.submit((expected + 1) % 2) == "miss", "错误动作判 miss")
	_check(miss.score() == 0 and not miss.perfect(), "错误后不是完美")

	var timeout := MinigameEngine.new()
	timeout.configure(1, "morning_exercise", 9)
	timeout.start()
	for _i in 8:
		timeout.advance(timeout.beat_duration())
	timeout.advance(MinigameEngine.READY_SECONDS)
	timeout.advance(timeout.beat_duration() + 0.01)
	_check(timeout.last_event == "timeout" and timeout.beat_index == 1, "超时自动记 miss 并推进")
	_check(timeout.score() == 0, "超时不计命中")
	_check(miss.beat_results[0] == MinigameEngine.BeatResult.WRONG
		and timeout.beat_results[0] == MinigameEngine.BeatResult.TIMEOUT, "引擎分别记录按错和超时")

	for level in range(1, 21):
		var auto := MinigameEngine.new()
		auto.configure(level, "sumomo_dance", level * 13)
		auto.start()
		for round_index in 2:
			for _i in 8:
				auto.advance(auto.beat_duration())
			auto.advance(MinigameEngine.READY_SECONDS)
			for _i in 8:
				auto.submit(auto.current_expected())
			if round_index == 0:
				auto.next_round()
		_check(auto.phase == MinigameEngine.Phase.DONE and auto.perfect(),
			"Lv%d 全 16 拍可完美通关" % level)

	await _check_screen()
	await _check_touch_geometry()
	print("[minigame-checks] %d 项检查，失败 %d 项" % [_checks, _failures])
	if _failures == 0:
		print("MINIGAME_CHECKS_OK")
	else:
		print("MINIGAME_CHECKS_FAILED")


func _check_screen() -> void:
	var screen: Control = load("res://game/minigame_screen.gd").new()
	add_child(screen)
	await get_tree().process_frame
	screen.start_game("morning_exercise", 1, 7)
	await get_tree().process_frame
	_check(screen._buttons.size() == 8, "UI 创建 8 枚动作键")
	var visible_lv1 := 0
	for button in screen._buttons:
		if button.visible:
			visible_lv1 += 1
	_check(visible_lv1 == 2, "Lv1 只显示 2 枚圆键（实际 %d）" % visible_lv1)
	_check(screen._notes.size() == 8, "UI 创建 8 格音符条")
	_check(screen._sprite.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "角色贴图采用最近邻采样")
	var hideki_idle: Texture2D = AssetResolver.load_texture("06_minigame_rgba", "hideki_idle_00")
	_check(hideki_idle != null and hideki_idle.get_size() == Vector2(21, 42), "秀树使用既有原尺寸帧")
	var sumomo_idle: Texture2D = AssetResolver.load_texture("06_minigame_rgba", "sumomo_idle_00")
	_check(sumomo_idle != null and sumomo_idle.get_size() == Vector2(35, 43), "丝茉茉使用既有原尺寸帧")
	screen.start_game("sumomo_dance", 13, 7)
	await get_tree().process_frame
	var visible_lv13 := 0
	for button in screen._buttons:
		if button.visible:
			visible_lv13 += 1
	_check(visible_lv13 == 8, "Lv13 显示 8 枚圆键（实际 %d）" % visible_lv13)
	var sequence: PackedInt32Array = screen._engine.sequence.duplicate()
	screen._retry()
	_check(screen._engine.sequence == sequence, "重试保留同一序列")
	for _i in 8:
		screen._engine.advance(screen._engine.beat_duration())
	screen._refresh_timer()
	_check(screen._timer_track.visible, "准备阶段显示倒计时")
	screen._engine.advance(MinigameEngine.READY_SECONDS)
	screen._on_action(screen._engine.current_expected())
	_check(screen._note_labels[0].text == "✓", "命中使用独立符号")
	screen._engine.advance(screen._engine.beat_duration())
	_check(screen._note_labels[1].text == "–" and screen._hint_label.text.begins_with("超时"),
		"超时立即显示独立符号与提示")
	var wrong := (int(screen._engine.current_expected()) + 1) % MinigameEngine.action_count(13)
	screen._on_action(wrong)
	_check(screen._note_labels[2].text == "×" and screen._hint_label.text.begins_with("点错了"),
		"错误动作显示另一种符号与提示")
	_check(screen._buttons[0].action_mode == BaseButton.ACTION_MODE_BUTTON_PRESS, "触摸按下即提交")
	for mode in ["morning_exercise", "sumomo_dance"]:
		screen.start_game(mode, 13, 7)
		for action in 8:
			screen._engine.sequence[action] = action
		screen._engine.start()
		for _beat in 8:
			screen._engine.advance(screen._engine.beat_duration())
		screen._engine.advance(MinigameEngine.READY_SECONDS)
		var played: Array = []
		for action in 8:
			screen._action_time = 0.0
			screen._buttons[action].pressed.emit()
			_check(screen._engine.hits[action] == 1 and screen._action_time > 0.0
				and not screen._action_frames.is_empty() and not played.has(screen._action_frames),
				"%s 第 %d 枚动作键命中时播放独立角色动画" % [mode, action + 1])
			played.append(screen._action_frames)
	_check_practice(screen)
	screen.queue_free()
	await get_tree().process_frame


func _check_practice(screen: Control) -> void:
	screen.start_game("morning_exercise", 10, 1234)
	var sequence: PackedInt32Array = screen._engine.sequence.duplicate()
	var emitted := []
	screen.finished.connect(func(level: int, score: int, perfect: bool) -> void:
		emitted.append([level, score, perfect])
	)
	_check(screen._practice_button.is_visible_in_tree(), "正式演示首组提供可选练习入口")
	screen._practice_button.pressed.emit()
	_check(screen._practicing and screen._engine.sequence == PackedInt32Array([0, 1, 1, 0])
		and screen._buttons[0].visible and not screen._buttons[2].visible, "练习只有四拍和两种动作")
	_check(screen.current_seed() == 1234 and screen._note_labels[0].text.ends_with("拍手"),
		"练习保留正式关卡种子，演示同时显示动作名")
	screen._practice_button.pressed.emit()
	_check(not screen._practicing and screen._engine.sequence == sequence, "可中途返回同一题正式关卡")
	screen._practice_button.pressed.emit()
	var engine: MinigameEngine = screen._engine
	_start_input(engine)
	screen._on_action(1)
	engine.advance(engine.beat_duration())
	screen._on_action(engine.current_expected())
	screen._on_action(engine.current_expected())
	_check(screen._result.visible and screen._result_title.text == "练习完成" and emitted.is_empty(),
		"练习结算不触发剧情完成")
	_check(screen._result_legend.text.contains("按错 1") and screen._result_legend.text.contains("超时 1")
		and screen._beat_review_labels[0].text.ends_with("×") and screen._beat_review_labels[1].text.ends_with("–"),
		"结算逐拍标出按错和超时，并分别统计")
	screen._continue_button.pressed.emit()
	_check(not screen._practicing and engine.sequence == sequence and engine.score() == 0 and emitted.is_empty(),
		"练习结束回到同一题，练习成绩不带入")
	for round_index in MinigameEngine.ROUNDS:
		_start_input(engine)
		for beat in MinigameEngine.BEATS_PER_ROUND:
			if round_index == 1 and beat >= 5:
				engine.advance(engine.beat_duration())
			else:
				screen._on_action(engine.current_expected())
		if round_index == 0:
			engine.next_round()
	_check(engine.score() == MinigameEngine.PASSING_SCORE and screen._result_body.text.begins_with("已达标"),
		"正式关卡仍以 13/16 达标")
	screen._continue_button.pressed.emit()
	_check(emitted == [[10, 13, false]], "仅正式结算向剧情提交关卡和成绩")
	screen._retry_button.pressed.emit()
	_check(engine.sequence == sequence and engine.score() == 0, "正式关卡重试使用同一题")
	screen.start_game("morning_exercise", 10, 1234)
	_check(engine.sequence == sequence and not screen._practicing, "从同一种子继续进入正式关卡")


func _start_input(engine: MinigameEngine) -> void:
	for _beat in engine.beats_in_round:
		engine.advance(engine.beat_duration())
	engine.advance(MinigameEngine.READY_SECONDS)


func _check_touch_geometry() -> void:
	var viewport := SubViewport.new()
	add_child(viewport)
	var screen: Control = load("res://game/minigame_screen.gd").new()
	viewport.add_child(screen)
	var received: Array[int] = []
	for action in screen._buttons.size():
		screen._buttons[action].pressed.connect(func() -> void: received.append(action))
	screen.start_game("morning_exercise", 10, 42)
	screen.set_process(false)
	for width: int in [1920, 2032, 2340, 2400, 2520]:
		viewport.size = Vector2i(width, 1080)
		screen.size = Vector2(viewport.size)
		await get_tree().process_frame
		for insets: Vector4 in [Vector4.ZERO, Vector4(140, 32, 110, 45)]:
			screen._margins.insets = insets
			screen._layout()
			var safe := Rect2(Vector2(insets.x, insets.y),
				Vector2(width - insets.x - insets.z, 1080 - insets.y - insets.w))
			var all_fit := true
			var all_clear := true
			for a in screen._buttons.size():
				var rect: Rect2 = screen._buttons[a].get_global_rect()
				all_fit = all_fit and safe.encloses(rect) and rect.size.x >= 160.0
				for b in range(a + 1, screen._buttons.size()):
					all_clear = all_clear and not rect.intersects(screen._buttons[b].get_global_rect())
			_check(all_fit and all_clear, "%d×1080 八枚大尺寸触区安全且互不重叠（%s）" % [width, insets])
	received.clear()
	for action in screen._buttons.size():
		var rect: Rect2 = screen._buttons[action].get_global_rect()
		var point := rect.position + Vector2(rect.size.x - 2.0, rect.size.y - 2.0)
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.position = point
		press.pressed = true
		viewport.push_input(press, true)
		var release := press.duplicate() as InputEventMouseButton
		release.pressed = false
		viewport.push_input(release, true)
	_check(received == [0, 1, 2, 3, 4, 5, 6, 7], "每枚动作键的边缘点击只发送本键")
	viewport.queue_free()
	await get_tree().process_frame


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("[check] PASS ", label)
	else:
		_failures += 1
		printerr("[check] FAIL ", label)
