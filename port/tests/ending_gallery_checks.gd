extends Node
## 结局/鉴赏检查：合成条件命中才解锁、已达成回放、CG 显示即入鉴赏、只看已解锁过滤。

const ENDING_REGISTRY := preload("res://game/ending_registry.gd")
const ENDING_SCREEN := preload("res://game/ending_screen.gd")
const VN := preload("res://game/vn_screen.gd")

var _checks := 0
var _failures := 0


func _ready() -> void:
	await _run()
	print("[ending-gallery] checks=%d failures=%d" % [_checks, _failures])
	if _failures == 0:
		print("ENDING_GALLERY_CHECKS_OK")
	else:
		print("ENDING_GALLERY_CHECKS_FAILED")
	get_tree().quit(0 if _failures == 0 else 1)


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if ok:
		print("[ending-gallery] PASS ", message)
	else:
		_failures += 1
		printerr("[ending-gallery] FAIL: ", message)


func _run() -> void:
	UnlockProfile.reset()
	await _check_legacy_merge()
	UnlockProfile.reset()
	_check(GameState.create_session("结局测试") == OK, "建立测试记录")
	var registry = ENDING_REGISTRY.new()
	_check(registry.count() == 10, "结局注册表有 10 个原版槽位")
	_check(registry.entry("160_end1").get("asset", []) == ["02_end", "160_end1"],
		"结局槽位引用原版 02_end 资源")
	_check(registry.evaluate(GameState) == [], "无真实条件时不伪造结局解锁")
	GameState.add_flag("ending_ready")
	var synthetic := [
		{"id": "160_end1", "condition": {"flag": "ending_ready"}},
		{"id": "161_end2", "condition": {"flag": "ending_missing"}},
	]
	var unlocked := registry.evaluate(GameState, synthetic)
	_check(unlocked == ["160_end1"], "合成条件命中时只解锁对应结局")
	_check(GameState.has_ending("160_end1"), "结局写入 GameState")
	_check(not GameState.has_ending("161_end2"), "条件未命中的结局保持锁定")
	_check(registry.evaluate(GameState, synthetic).is_empty(), "重复判定不重复解锁")
	var reloaded := GameState.read_slot(SaveSystem.AUTO_SLOT)
	_check((reloaded.get("endings", PackedStringArray()) as PackedStringArray).has("160_end1"),
		"结局达成记录写入自动档")

	GameState.unlock_gallery("015_grp00")
	GameState.create_session("第二周目")
	var fresh := GameState.snapshot()
	_check(GameState.has_ending("160_end1"), "新建档保留跨周目结局")
	_check(GameState.has_gallery("015_grp00"), "新建档保留跨周目 CG")
	_check(not (fresh.get("endings", PackedStringArray()) as PackedStringArray).has("160_end1"),
		"新建档只清当前局结局")
	_check(not (fresh.get("gallery", PackedStringArray()) as PackedStringArray).has("015_grp00"),
		"新建档只清当前局 CG")

	var screen = ENDING_SCREEN.new()
	add_child(screen)
	await get_tree().process_frame
	screen.open()
	_check(screen.visible and screen._list.get_child_count() == 10, "结局页列出 10 个槽位")
	_check(screen.selected_id() == "160_end1", "结局页默认回放第一个已达成结局")
	_check(screen.select("161_end2") == false, "未达成结局不能回放")
	_check(screen.select("160_end1") == true, "已达成结局可回放")
	_check(str(screen._stage.get("category")) == "02_end", "回放加载原版结局 CG")
	screen.queue_free()
	await get_tree().process_frame

	# 真实结局条件来自 event_vm.json 的 END 块，而不是合成条件。
	# END7：flag[101] == 1 且 trust/intelligence/affection 都 >= 6。
	_check(registry.entry("166_end7").get("condition_status", "") == "vm_decoded",
		"结局槽位加载 VM END7 解码条件")
	GameState.create_session("结局条件门控")
	for stat in ["trust", "intelligence", "affection"]:
		GameState.add_stat(str(stat), 20)
	GameState.add_flag("flag_101")
	var real_unlocked := registry.evaluate(GameState)
	_check(real_unlocked == ["166_end7"], "END7 条件命中时只解锁尾声 7")
	_check(GameState.has_ending("166_end7"), "真实条件写入已达成结局")
	_check(GameState.has_ending("160_end1"), "新建档仍保留已达成尾声 1")
	_check(not GameState.has_ending("161_end2"), "未命中的尾声 2 保持锁定")

	# 旧通关档可能留在第 14 天入口或最后一个 VM 事件的结束节点。
	for old_scene in [GameState.LAST_DAY_FLOW, "vm_Event087"]:
		GameState.set_day(14, 2)
		var old_node := SceneData.index_of_node(old_scene, "vm_end") if old_scene == "vm_Event087" else 0
		GameState.set_position(old_scene, old_node)
		GameState.checkpoint_position({"bgm": "B10"})
		GameState.restore_slot(SaveSystem.AUTO_SLOT)
		var legacy_game = preload("res://game/game.tscn").instantiate()
		add_child(legacy_game)
		_check(legacy_game._day_flow == null and legacy_game._vn._end_title.text == "尾声 7",
			"旧通关位置 %s 恢复已解锁尾声" % old_scene)
		var migrated := GameState.read_slot(SaveSystem.AUTO_SLOT)
		_check(migrated.get("scene_id") == GameState.LAST_DAY_FLOW
			and migrated.get("presentation", {}).get("ending_id") == "166_end7",
			"旧通关位置 %s 已保存为可恢复的结束卡" % old_scene)
		legacy_game.queue_free()
		await get_tree().process_frame

	GameState.create_session("无尾声条件")
	GameState.complete_day_flow(PackedStringArray())
	var no_ending = preload("res://game/game.tscn").instantiate()
	add_child(no_ending)
	_check(no_ending._day_flow == null and no_ending._vn._end_title.text == "第 14 天结束",
		"未命中尾声条件的完成档也能恢复结束卡")
	no_ending.queue_free()
	await get_tree().process_frame
	await _check_ending_entry_points()

	# 让 VN 展示一张合成 CG，验证真实播放路径会写入鉴赏。
	GameState.create_session("鉴赏测试")
	SceneData.scenes["gallery_flow"] = {
		"kind": "vn",
		"title": "鉴赏测试",
		"nodes": [{"id": "cg", "type": "say", "text": "测试 CG", "cg": ["02_cg", "015_grp00"]}],
	}
	SceneData._index_node_ids()
	var vn = VN.new()
	add_child(vn)
	await get_tree().process_frame
	vn.load_scene("gallery_flow", 0)
	await get_tree().process_frame
	_check(GameState.has_gallery("015_grp00"), "VN 显示 CG 后写入已解锁鉴赏")
	vn.queue_free()
	SceneData.scenes.erase("gallery_flow")
	SceneData._index_node_ids()
	await get_tree().process_frame

	var shell = load("res://touch_shell.tscn").instantiate()
	add_child(shell)
	await get_tree().process_frame
	var gallery = shell._gallery
	gallery.call("open")
	_check(int(gallery.call("count")) == 145, "鉴赏默认显示全部 145 张")
	gallery.call("toggle_unlocked")
	_check(bool(gallery.call("only_unlocked")), "鉴赏切到只看已解锁")
	_check(int(gallery.call("count")) == 1, "只看已解锁只显示 1 张")
	_check(str(gallery.call("current_id")) == "015_grp00", "已解锁 CG 可定位")
	gallery.call("toggle_unlocked")
	_check(int(gallery.call("count")) == 145, "切回全部 CG")
	shell.queue_free()


func _check_legacy_merge() -> void:
	GameState.create_session("旧档全局合并")
	var legacy := GameState.snapshot()
	legacy["endings"] = PackedStringArray(["165_end6"])
	legacy["gallery"] = PackedStringArray(["015_grp00"])
	_check(SaveSystem.write_slot(1, legacy) == OK, "写入旧版手动档")
	UnlockProfile.reset()
	UnlockProfile.migrate_from_saves()
	_check(UnlockProfile.has_ending("165_end6"), "首次启动合并旧档结局")
	_check(UnlockProfile.has_gallery("015_grp00"), "首次启动合并旧档 CG")
	_check(UnlockProfile.load_profile(), "全局档可从磁盘重新读取")


func _check_ending_entry_points() -> void:
	GameState.create_session("结局入口")
	GameState.unlock_ending("160_end1")
	GameState.complete_day_flow(PackedStringArray(["166_end7"]))
	var completed_slot := GameState.read_slot(SaveSystem.AUTO_SLOT)
	var game = preload("res://game/game.tscn").instantiate()
	add_child(game)
	var preview: Button = game._vn.find_child("ViewCurrentEnding", true, false)
	_check(preview != null and preview.is_visible_in_tree(), "通关卡提供查看本次结局入口")
	if preview != null:
		preview.pressed.emit()
		_check(game._endings.visible and game._endings.selected_id() == "166_end7",
			"通关卡打开本次达成的尾声而非列表首项")
		var back: Button = game._endings.find_child("Back", true, false)
		back.pressed.emit()
		_check(game._vn.visible and game._vn._end_overlay.visible and not game._endings.visible,
			"结局回顾返回同一张通关卡")
		_check(GameState.read_slot(SaveSystem.AUTO_SLOT) == completed_slot,
			"通关卡查看与返回保留自动档")
	game.queue_free()
	await get_tree().process_frame

	var shell = preload("res://touch_shell.tscn").instantiate()
	add_child(shell)
	_check(shell._resume_progress.text == "已通关 · 尾声 7", "标题继续显示本次结局")
	shell.find_child("OpenExtras", true, false).pressed.emit()
	_check(shell._page == shell._extras, "标题打开鉴赏菜单")
	shell.find_child("OpenEndingGallery", true, false).pressed.emit()
	_check(shell._page == shell._ending_gallery and shell._ending_gallery.selected_id() == "160_end1",
		"标题鉴赏可打开已有结局列表")
	var gallery_back: Button = shell._ending_gallery.find_child("Back", true, false)
	gallery_back.pressed.emit()
	_check(shell._page == shell._extras and not shell._ending_gallery.visible,
		"结局列表返回标题鉴赏菜单")
	shell.queue_free()
	await get_tree().process_frame
