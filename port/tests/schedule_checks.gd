extends Node
## 日程推进检查：上午→下午→晚上→次日、第 14 天边界、写档恢复、暂停菜单按钮、地图不倒退。

const PAUSE := preload("res://game/pause_menu.gd")
const MAP := preload("res://game/map_screen.gd")
const EVENT_RUNNER := preload("res://game/event_runner.gd")

var _checks := 0
var _failures := 0


func _ready() -> void:
	await _run()
	print("[schedule] checks=%d failures=%d" % [_checks, _failures])
	if _failures == 0:
		print("SCHEDULE_CHECKS_OK")
	else:
		print("SCHEDULE_CHECKS_FAILED")
	get_tree().quit(0 if _failures == 0 else 1)


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if ok:
		print("[schedule] PASS ", message)
	else:
		_failures += 1
		printerr("[schedule] FAIL: ", message)


func _run() -> void:
	_check(GameState.create_session("日程测试") == OK, "建立测试记录")
	GameState.set_day(1, 0)
	_check(GameState.schedule_label() == "第 1 天 · 上午", "初始日程为第 1 天上午")
	var rules = EVENT_RUNNER.new(GameState)
	_check(not rules.condition_met({"day": 2, "period": 0}), "次日门控在当天不通过")
	_check(not rules.condition_met({"day": 1, "period": 2}), "晚间门控在上午不通过")
	_check(GameState.advance_period() == OK, "上午推进到下午")
	_check(GameState.schedule() == {"day": 1, "period": 1}, "推进后为第 1 天下午")
	_check(GameState.advance_period() == OK, "下午推进到晚上")
	_check(GameState.schedule() == {"day": 1, "period": 2}, "推进后为第 1 天晚上")
	_check(GameState.advance_period() == OK, "晚上推进到次日")
	_check(GameState.schedule() == {"day": 2, "period": 0}, "跨天到第 2 天上午")
	_check(rules.condition_met({"day": 2, "period": 0}), "跨天后次日门控通过")

	var reloaded := GameState.read_slot(SaveSystem.AUTO_SLOT)
	_check(int(reloaded.get("day", 0)) == 2 and int(reloaded.get("period", -1)) == 0,
		"跨天后的自动档保存第 2 天上午")
	GameState.set_day(14, 2)
	_check(GameState.is_last_schedule_period(), "第 14 天晚上是最后时段")
	var end_result := GameState.advance_period()
	_check(end_result == ERR_UNAVAILABLE, "最后时段不再推进")
	_check(GameState.schedule() == {"day": 14, "period": 2}, "拒绝推进后仍停在第 14 天晚上")

	GameState.set_day(2, 0)
	var pause = PAUSE.new()
	add_child(pause)
	await get_tree().process_frame
	pause.open()
	_check(pause._status.text == "第 2 天 · 上午", "暂停菜单显示当前日程")
	var advance_button := _find_button(pause, "推进时段")
	_check(advance_button != null, "暂停菜单有推进时段按钮")
	var emitted := [0]
	pause.advance_requested.connect(func() -> void: emitted[0] += 1)
	if advance_button != null:
		advance_button.pressed.emit()
		_check(emitted[0] == 1, "推进时段按钮发出请求")
	var shop := _find_button(pause, "商店")
	var wardrobe := _find_button(pause, "换装")
	var endings := _find_button(pause, "结局回顾")
	_check(shop != null and wardrobe != null and endings != null, "暂停菜单有商店/换装/结局入口")
	pause.queue_free()
	await get_tree().process_frame

	var map = MAP.new()
	add_child(map)
	await get_tree().process_frame
	map.show_map("day1")
	_check(map._title.text == "第 2 天 · 上午", "地图标题跟随当前日程而不是旧数据")
	_check(GameState.schedule() == {"day": 2, "period": 0}, "重开地图不会把日程倒退到第 1 天下午")
	map.queue_free()
	GameState.set_position("day1_map", 0)
	_check(GameState.checkpoint_position() == OK, "写回地图位置供标题继续")
	var shell = load("res://touch_shell.tscn").instantiate()
	add_child(shell)
	await get_tree().process_frame
	var resume: Label = shell.get_node("%ResumeProgress")
	_check(resume.visible and resume.text == "第 2 天 · 上午 · 行动地图", "标题继续进度显示推进后的日程")
	shell.queue_free()
	await get_tree().process_frame
	await _check_android_back()


func _check_android_back() -> void:
	var game = load("res://game/game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	var pages := {"商店": game._shop, "换装": game._wardrobe, "结局回顾": game._endings}
	for activity in [game._map, game._minigame]:
		var is_minigame: bool = activity == game._minigame
		var origin := "小游戏" if is_minigame else "地图"
		if is_minigame:
			game._on_minigame("morning_exercise", 1, "day1_map", 0)
		for caption: String in pages:
			var page: Control = pages[caption]
			if game._pause.visible:
				game._toggle_pause()
			game.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
			await get_tree().process_frame
			_check(game._pause.visible, "%s系统返回打开暂停菜单" % origin)
			_find_button(game._pause, caption).pressed.emit()
			_check(page.visible and not game._pause.visible, "从%s菜单进入%s" % [origin, caption])
			game.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
			await get_tree().process_frame
			_check(not page.visible and game._pause.visible and activity.visible
				and (not is_minigame or not activity.is_processing()),
				"从%s的%s按一次系统返回留在暂停菜单" % [origin, caption])
			game.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
			await get_tree().process_frame
			_check(not page.visible and not game._pause.visible and activity.visible
				and (not is_minigame or activity.is_processing()),
				"再按一次系统返回恢复%s" % origin)
			if page.visible:
				page.exit_requested.emit()
	game.queue_free()


func _find_button(root: Node, caption: String) -> Button:
	for child in root.get_children():
		if child is Button and (child as Button).text == caption:
			return child as Button
		var nested := _find_button(child, caption)
		if nested != null:
			return nested
	return null
