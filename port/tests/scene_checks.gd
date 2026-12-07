extends Node
## 无头剧本/界面契约检查：
##   Godot_v4.7.2-stable_win64_console.exe --headless --path port res://tests/scene_checks.tscn

const EXPECTED_LINES := 7037
const EXPECTED_REFS := 9109
const EXPECTED_GROUPS := 1211
const RUNTIME_TEXT_SOURCES := [
	"res://touch_shell.tscn",
	"res://touch_shell.gd",
	"res://game/game.gd", "res://game/pause_menu.gd",
	"res://game/vn_screen.gd", "res://game/action_map.gd",
	"res://game/day_flow.gd",
	"res://game/map_screen.gd",
	"res://game/shop_screen.gd",
	"res://game/shop_catalog.gd",
	"res://game/wardrobe_screen.gd",
	"res://game/ending_registry.gd",
	"res://game/ending_screen.gd",
	"res://game/minigame_screen.gd",
	"res://game/op_sequence.gd",
	"res://game_state.gd",
	"res://scene_data.gd",
	"res://save_slots.tscn",
	"res://save_slots.gd",
	"res://save_system.gd",
	"res://minigame_engine.gd",
	"res://asset_resolver.gd",
	"res://gallery_screen.gd",
	"res://sound_room.gd",
	"res://safe_area.gd",
	"res://safe_margins.gd",
]

var _checks := 0
var _failures := 0


func _ready() -> void:
	await _run()
	get_tree().quit(0 if _failures == 0 else 1)


func _run() -> void:
	_check(SceneData.load_error.is_empty(), "SceneData 加载无错误（%s）" % SceneData.load_error)
	_check(SceneData.lines.size() == EXPECTED_LINES, "剧本行 %d" % SceneData.lines.size())
	_check(int(SceneData.stats.get("refs", 0)) == EXPECTED_REFS, "文本指针引用 %d" % int(SceneData.stats.get("refs", 0)))
	_check(int(SceneData.stats.get("groups", 0)) == EXPECTED_GROUPS, "文本组 %d" % int(SceneData.stats.get("groups", 0)))
	_check(int(SceneData.stats.get("translations", 0)) == EXPECTED_LINES - 1, "译文 7,036 条（1 个原版空槽）")
	_check(SceneData.start_scene == "prologue", "起始场景 prologue")
	_check(GameState.PERIODS[0] == "上午", "时段名与汉化界面一致：上午")
	_check_runtime_text()

	var prologue := SceneData.scene("prologue")
	_check(not prologue.is_empty() and str(prologue.get("kind", "")) == "vn", "序章场景存在")
	var prologue_says := 0
	for node: Dictionary in prologue.get("nodes", []):
		if str(node.get("type", "")) == "say":
			prologue_says += 1
			_check(not SceneData.text(str(node.get("line", ""))).begins_with("［缺少"), "序章台词可解析")
	_check(prologue_says >= 290, "序章已扩展至 290+ 条真实台词（实际 %d）" % prologue_says)
	var prologue_speakers := {}
	var prologue_backgrounds := {}
	var hint_nodes := 0
	for node: Dictionary in prologue.get("nodes", []):
		if str(node.get("type", "")) != "say":
			continue
		prologue_speakers[str(node.get("speaker", ""))] = true
		var bg: Array = node.get("background", [])
		if bg.size() == 2:
			prologue_backgrounds[str(bg[1])] = true
		if str(node.get("highlight", "")) == "chii":
			hint_nodes += 1
			_check(str(node.get("text", "")).find("和唧对话") >= 0, "触摸教学台词指向「和唧对话」按钮")
	for speaker in ["稔", "柚姬"]:
		_check(SceneData.speaker_config(speaker).has("face"), "新增说话人有头像：" + speaker)
		_check(prologue_speakers.has(speaker), "序章覆盖说话人：" + speaker)
	_check(hint_nodes == 2, "两处 R 键教学改为触摸按钮（实际 %d）" % hint_nodes)
	var has_exercise := false
	var has_dance := false
	for row: Variant in SceneData.lines.values():
		var body := str(row.get("zh", ""))
		if body.contains("醒神操"):
			has_exercise = true
		if body.contains("丝茉茉舞"):
			has_dance = true
	_check(has_exercise and has_dance, "小游戏名醒神操/丝茉茉舞来自 v0.9.6 译稿")
	_check(str(MinigameEngine.MODES["morning_exercise"]["title"]) == "醒神操", "小游戏标题与译稿用词一致")
	_check(str(MinigameEngine.MODES["sumomo_dance"]["title"]) == "丝茉茉舞", "第二小游戏标题与译稿用词一致")
	_check(prologue_backgrounds.has("BG_koku_m"), "序章切换到国分寺家门外背景")
	_check(prologue_backgrounds.has("BG_minoheya"), "序章进入稔的房间背景")
	_check(prologue_backgrounds.has("BG_motoheya_m"), "序章回到公寓背景")

	var morning := SceneData.scene("day1_morning")
	_check(not morning.is_empty(), "第 1 天早晨场景存在")
	_check(str(morning.get("title", "")) == "第 1 天 · 上午", "场景标题使用译稿时段：上午")
	var minigame: Dictionary = {}
	for node: Dictionary in morning.get("nodes", []):
		if str(node.get("type", "")) == "minigame":
			minigame = node
	_check(not minigame.is_empty(), "第 1 天包含小游戏节点")
	_check(str(minigame.get("mode", "")) == "morning_exercise", "小游戏模式 morning_exercise")
	_check(int(minigame.get("level", 0)) == 1, "小游戏等级 1")
	var win_target: Dictionary = minigame.get("on_win", {})
	_check(str(win_target.get("scene", "")) == "day1_morning", "小游戏胜利后进入育成选择")
	var win_index := int(win_target.get("node", -1))
	var win_node: Dictionary = morning.get("nodes", [])[win_index] if win_index >= 0 and win_index < morning.get("nodes", []).size() else {}
	_check(str(win_node.get("type", "")) == "choice" and bool(win_node.get("training", false)),
		"小游戏后提供知能/信赖/感情训练")

	var targets := SceneData.scenes.keys()
	for sid: String in targets:
		var scene: Dictionary = SceneData.scene(sid)
		if str(scene.get("kind", "")) == "map" or sid == "script_archive":
			continue
		for node: Dictionary in scene.get("nodes", []):
			match str(node.get("type", "")):
				"say":
					_check(SceneData.lines.has(str(node.get("line", ""))), "%s 台词 ID 存在" % sid)
				"jump":
					_check(str(node.get("scene", "")) in targets, "%s 跳转目标存在" % sid)
				"minigame":
					var win := str(node.get("on_win", {}).get("scene", ""))
					_check(win in targets, "%s 小游戏 on_win 存在" % sid)

	var map_data := SceneData.map("day1")
	_check(not map_data.is_empty(), "第 1 天地图存在")
	_check(str(map_data.get("title", "")) == "第 1 天 · 下午", "地图标题使用译稿时段：下午")
	var locations: Array = map_data.get("locations", [])
	_check(locations.size() == 9, "地图 9 个地点")
	var ids := {}
	for location: Dictionary in locations:
		var id := str(location.get("id", ""))
		_check(not ids.has(id), "地点 id 唯一：" + id)
		ids[id] = true
		var pos: Array = location.get("pos", [])
		_check(pos.size() == 2 and float(pos[0]) >= 0.0 and float(pos[0]) <= 1.0, "地点坐标合法：" + id)
	for location: Dictionary in locations:
		_check(SceneData.scenes.has(location.get("scene")), "首日地点有可加载的目标：" + str(location.id))
	var end_text := ""
	for node: Dictionary in SceneData.scene("slice_end").get("nodes", []):
		if str(node.get("type", "")) == "end":
			end_text = str(node.get("text", ""))
	_check(end_text.contains("第 1 天上午") and not end_text.contains("早晨"), "切片终点文案使用译稿时段：上午")

	# v0.9.6 全文本覆盖：每个有译文的语料行都必须被某个运行时 say 节点引用。
	var translated := {}
	for line_id: Variant in SceneData.lines:
		if not str(SceneData.line(str(line_id)).get("zh", "")).is_empty():
			translated[str(line_id)] = true
	var used := {}
	var story_used := {}
	for sid: Variant in SceneData.scenes:
		var entry: Dictionary = SceneData.scene(str(sid))
		if str(entry.get("kind", "")) != "vn":
			continue
		for node: Dictionary in entry.get("nodes", []):
			if str(node.get("type", "")) != "say":
				continue
			var line_id := str(node.get("line", ""))
			used[line_id] = true
			if str(sid) != "script_archive":
				story_used[line_id] = true
	var missing := {}
	for line_id: Variant in translated:
		if not used.has(str(line_id)):
			missing[str(line_id)] = true
	_check(used.size() == translated.size(), "运行时覆盖 %d 条译文（实际 %d）" % [translated.size(), used.size()])
	_check(missing.is_empty(), "译稿中有但运行时未使用 = %d 条" % missing.size())

	var archive := SceneData.scene("script_archive")
	_check(not archive.is_empty() and str(archive.get("kind", "")) == "vn", "全文本剧本档案场景存在")
	var archive_says := 0
	for node: Dictionary in archive.get("nodes", []):
		if str(node.get("type", "")) == "say":
			archive_says += 1
	_check(archive_says == translated.size() - story_used.size(), "剧本档案补齐 %d 条（实际 %d）" % [translated.size() - story_used.size(), archive_says])

	# 界面时段/地名必须由 translation-extra.jsonl 派生，而不是运行时另写一套。
	var ui := SceneData.ui_text()
	var derived_periods: Array = ui.get("periods", [])
	_check(derived_periods.size() == 3, "译稿派生 3 个时段")
	_check(str(derived_periods) == str(GameState.PERIODS), "GameState.PERIODS 与译稿时段一致：%s" % str(derived_periods))
	var derived_locations: Dictionary = ui.get("locations", {})
	for location: Dictionary in locations:
		var lid := str(location.get("id", ""))
		if derived_locations.has(lid):
			_check(str(location.get("name", "")) == str(derived_locations[lid]), "地图地点名与译稿一致：" + lid)
	_check(derived_locations.get("gabu", "") == "咬城崎", "地名咬城崎来自新译稿")
	_check(derived_locations.get("shop", "") == "网上购物", "地名网上购物来自新译稿")

	# 运行时显示的台词不得残留未展开的名字控制符。
	var bad_control := []
	for line_id: Variant in SceneData.lines:
		var body := SceneData.text(str(line_id))
		if body.contains("\u0001") or body.contains("\u0002") or body.contains("\u0009"):
			bad_control.append(str(line_id))
	_check(bad_control.is_empty(), "全部台词已展开名字控制符（异常 %d）" % bad_control.size())
	_check(SceneData.text("AOCJ:0004eed0").contains("［缺少译文"), "原版空槽显示缺译标记，不静默回退日文")

	# 触摸版不能把原版「按 R 键」教学直接显示出来。
	var rkey_nodes := []
	for sid: Variant in SceneData.scenes:
		var entry: Dictionary = SceneData.scene(str(sid))
		if str(entry.get("kind", "")) != "vn":
			continue
		for node: Dictionary in entry.get("nodes", []):
			if str(node.get("type", "")) != "say":
				continue
			var body := str(node.get("text", ""))
			if body.is_empty():
				body = SceneData.text(str(node.get("line", "")))
			if body.contains("R键") or body.contains("R 键") or body.contains("Ｒ键"):
				rkey_nodes.append(str(node.get("line", "")))
	_check(rkey_nodes.is_empty(), "触摸版无「按 R 键」残留（异常 %d）" % rkey_nodes.size())

	# 界面源码里不能混入上一版译名。
	var ui_files := [
		"res://game/vn_screen.gd", "res://game/map_screen.gd", "res://game/action_map.gd", "res://game/minigame_screen.gd",
		"res://minigame_engine.gd", "res://game_state.gd", "res://save_slots.gd",
		"res://touch_shell.gd", "res://touch_shell.tscn",
	]
	var banned := ["喜乐屋", "加布城崎", "在线购物", "起床体操", "小唧"]
	var banned_hits := []
	for path: String in ui_files:
		var source := FileAccess.get_file_as_string(path)
		for term: String in banned:
			if source.contains(term):
				banned_hits.append(path + ":" + term)
	var visible_entries: Array = []
	_scan_runtime_json(visible_entries)
	for entry: Dictionary in visible_entries:
		for term: String in banned:
			if str(entry.text).contains(term):
				banned_hits.append(str(entry.location) + ":" + term)
	_check(banned_hits.is_empty(), "运行时界面无旧译词（%s）" % str(banned_hits))

	_check(SceneData.clean_text("俺の名前は\u0002\u0001。") == "俺の名前は本须和秀树。", "0x02 展开玩家名并剥离 0x01")
	_check(SceneData.clean_text("\u0009测试").find("\u0009") == -1, "剥离 0x09 控制字节")

	await _check_shell()
	await _check_vn()
	await _check_bg_switching()
	await _check_prologue_walk()
	await _check_map()
	await _check_flow()
	await _check_day_card()
	await _check_archive()

	print("[scene-checks] %d 项检查，失败 %d 项" % [_checks, _failures])
	if _failures == 0:
		print("SCENE_CHECKS_OK")
	else:
		print("SCENE_CHECKS_FAILED")


func _check_shell() -> void:
	var shell: Control = load("res://touch_shell.tscn").instantiate()
	add_child(shell)
	await get_tree().process_frame
	_check(shell.get_node_or_null("%StartGame") is Button, "标题页有开始/继续游戏按钮")
	_check(shell.get_node_or_null("SafeArea/Center/Menu/MenuGrid/OpenSaves") is Button, "标题页保留存档入口")
	var extras_button: Button = shell.get_node("SafeArea/Center/Menu/MenuGrid/OpenExtras")
	extras_button.pressed.emit()
	_check(shell._extras.visible and not shell._menu.visible, "标题页可进入鉴赏")
	var archive_button: Button = shell._extras.get_node_or_null("OpenArchive")
	_check(archive_button is Button, "鉴赏页有剧本档案入口")
	_check(archive_button != null and archive_button.pressed.is_connected(Callable(shell, "_open_archive")), "剧本档案入口已连接")
	shell._go_back()
	_check(shell._menu.visible, "鉴赏返回标题")
	shell.get_node("SafeArea/Center/Menu/MenuGrid/OpenSettings").pressed.emit()
	shell._settings.get_node("OpenDebugTools").pressed.emit()
	shell._debug_tools.get_node("OpenDisplayInfo").pressed.emit()
	shell._request_back()
	_check(shell._debug_tools.visible, "显示区域返回调试工具")
	shell._request_back()
	_check(shell._settings.visible, "调试工具返回设置")
	shell.queue_free()
	await get_tree().process_frame


func _check_vn() -> void:
	var vn: Control = load("res://game/vn_screen.gd").new()
	add_child(vn)
	await get_tree().process_frame
	vn.load_scene("prologue", 0)
	await get_tree().process_frame
	_check(vn.scene_id == "prologue", "VN 载入序章")
	_check(not vn._full_text.is_empty(), "VN 首句文本非空")
	_check(vn._text_label.text == vn._full_text, "VN 对话框显示首句")
	var first: String = vn._full_text
	vn._advance()
	await get_tree().process_frame
	vn._advance()
	await get_tree().process_frame
	_check(vn._full_text != first, "第一次点到全句，第二次推进到下一句")
	_check(vn._stage.mouse_filter == Control.MOUSE_FILTER_IGNORE, "VN 背景舞台不拦截剧情点击")
	_check(not vn._chii_button.visible, "首幕未到 R 键教学时隐藏「和唧对话」")
	var before_locked: String = vn._full_text
	vn._talk_to_chii()
	await get_tree().process_frame
	_check(vn._full_text == before_locked and not vn._interlude, "未解锁时不能和唧对话")
	vn.load_scene("prologue", 272)
	await get_tree().process_frame
	_check(vn._chii_button.visible, "到达 R 键教学节点后显示「和唧对话」")
	vn._reveal()
	var story_text: String = vn._full_text
	var story_speaker: String = vn._name_label.text
	var story_node: int = vn.node_index
	var history_before: int = vn._history.size()
	vn._talk_to_chii()
	await get_tree().process_frame
	_check(vn._interlude and vn._name_label.text == "唧", "「和唧对话」插入唧台词")
	vn._talk_to_chii()
	await get_tree().process_frame
	_check(vn._interlude and vn._history.size() == history_before + 2, "连续和唧对话各记一条履历")
	vn._advance()
	await get_tree().process_frame
	vn._advance()
	await get_tree().process_frame
	_check(not vn._interlude, "插入对话后回到剧情")
	_check(vn._full_text == story_text and vn._name_label.text == story_speaker and vn.node_index == story_node,
		"返回原剧情句与说话人，不前进节点")
	_check(not vn._typing and vn._text_label.visible_characters == -1, "返回的原句直接完整显示，不重新打字")
	_check(vn._history.size() == history_before + 2, "返回剧情不把原句再次写入履历")
	vn._advance()
	await get_tree().process_frame
	_check(vn.node_index > story_node, "返回后下一次点击推进到后续台词")
	vn._toggle_pause()
	_check(vn._paused and vn._pause_overlay.visible, "暂停菜单可打开")
	vn._pause_continue()
	_check(not vn._paused and not vn._pause_overlay.visible, "暂停菜单可关闭")
	vn.load_scene("day1_morning", 0)
	await get_tree().process_frame
	_check(vn._chii_button.visible, "进入第一天后保留「和唧对话」入口")
	vn.checkpoint()
	vn.queue_free()
	await get_tree().process_frame


func _check_bg_switching() -> void:
	var vn: Control = load("res://game/vn_screen.gd").new()
	add_child(vn)
	await get_tree().process_frame
	vn.load_scene("prologue", 0, false)
	await get_tree().process_frame
	_check(vn._stage.category == "02_prologue" and vn._stage.asset_id == "000_pro_grp00",
		"序章首句显示 000_pro_grp00")
	for _i in 6:
		if vn.node_index >= 2:
			break
		vn._reveal()
		vn._advance()
		await get_tree().process_frame
	_check(vn.node_index == 2 and vn._stage.asset_id == "001_pro_grp01",
		"序章第 3 句切换至 001_pro_grp01")

	vn.load_scene("vm_Event000", 0, false)
	await get_tree().process_frame
	_check(vn._stage.category == "01_bg" and vn._stage.asset_id == "BG_motoheya_m",
		"vm_Event000 首句显示本须和房间背景")
	var saw_cg := false
	var returned_bg := false
	for _i in 120:
		if vn._stage.category == "02_cg" and vn._stage.asset_id == "015_grp00":
			saw_cg = true
		elif saw_cg and vn._stage.category == "01_bg" and vn._stage.asset_id == "BG_motoheya_m":
			returned_bg = true
			break
		vn._reveal()
		vn._advance()
		await get_tree().process_frame
	_check(saw_cg, "vm_Event000 剧情中途切换到 015_grp00 CG")
	_check(returned_bg, "vm_Event000 播完 CG 后切回 BG_motoheya_m")

	vn.load_scene("vm_Event000", 10, false, {"stage": [], "bgm": "B17"}, true)
	await get_tree().process_frame
	_check(vn._stage.category == "01_bg" and vn._stage.asset_id == "BG_motoheya_m",
		"空 stage 读档会回溯恢复最近的背景")
	vn.queue_free()
	await get_tree().process_frame


func _check_map() -> void:
	var map: Control = load("res://game/map_screen.gd").new()
	add_child(map)
	await get_tree().process_frame
	map.show_map("day1")
	await get_tree().process_frame
	_check(map._buttons.size() == 9, "地图 UI 创建 9 个地点按钮")
	var named := 0
	for button in map._buttons:
		if not button.text.is_empty():
			named += 1
	_check(named == 9, "地图按钮均有地点名")
	var labels := {}
	for button in map._buttons:
		labels[button.text] = true
	for expected in ["咬城崎", "乐意之至", "换衣服", "网上购物"]:
		_check(labels.has(expected), "地图地点名与 v0.9.6 一致：" + expected)
	var locations: Array = map._data.get("locations", [])
	for i in mini(locations.size(), map._buttons.size()):
		var location: Dictionary = locations[i]
		var button: Button = map._buttons[i]
		var anchor: Variant = location.get("anchor")
		_check(anchor is Array and anchor.size() == 2,
			"地图地点有建筑锚点：" + str(location.get("id", "")))
		if anchor is Array and anchor.size() == 2:
			_check(float(anchor[0]) >= 0.0 and float(anchor[0]) <= 1.0
				and float(anchor[1]) >= 0.0 and float(anchor[1]) <= 1.0,
				"地图建筑锚点在底图内：" + button.text)
		_check(str(location.get("side", "")) == "center",
			"地图地点使用建筑中心锚点：" + button.text)
		_check(button.custom_minimum_size.x >= 176.0,
			"地图气泡宽度不小于最小触控宽度：" + button.text)
		_check(button.custom_minimum_size.y >= 92.0,
			"地图气泡高度不小于最小触控高度：" + button.text)
		var font := button.get_theme_font("font")
		if font != null:
			var font_size := button.get_theme_font_size("font_size")
			var text_width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			_check(text_width <= button.custom_minimum_size.x - 32.0,
				"地图地名实际宽度放得进气泡：" + button.text)
	# 动态尺寸不能只对四个字成立：长地名应把气泡撑宽（最多到 300），而不是溢出。
	var probe: Button = map._buttons[0]
	var old_text := probe.text
	var old_width := probe.custom_minimum_size.x
	probe.text = "很长的地点名称测试"
	map._fit_button_to_text(probe)
	_check(probe.custom_minimum_size.x > old_width or probe.custom_minimum_size.x >= 300.0,
		"地图气泡会随长地名变宽")
	probe.text = old_text
	map._fit_button_to_text(probe)
	map.queue_free()
	await get_tree().process_frame


func _check_prologue_walk() -> void:
	var vn: Control = load("res://game/vn_screen.gd").new()
	add_child(vn)
	await get_tree().process_frame
	vn.load_scene("prologue", 0)
	await get_tree().process_frame
	var guard := 0
	while vn.scene_id == "prologue" and guard < 900:
		guard += 1
		vn._reveal()
		vn._advance()
		await get_tree().process_frame
	_check(vn.scene_id == "day1_morning" or vn.scene_id == "vm_day01_flow", "序章 299 句可一路推进到第 1 天日程（实际 %s，%d 步）" % [vn.scene_id, guard])
	vn.queue_free()
	await get_tree().process_frame


func _check_flow() -> void:
	var game: Control = load("res://game/game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	var morning := SceneData.scene("day1_morning")
	var minigame_index := -1
	var nodes: Array = morning.get("nodes", [])
	for i in nodes.size():
		if str(nodes[i].get("type", "")) == "minigame":
			minigame_index = i
	_check(minigame_index >= 0, "流程测试找到小游戏节点")
	game._vn.load_scene("day1_morning", minigame_index)
	await get_tree().process_frame
	_check(game._minigame.visible, "流程：进入小游戏屏幕")
	var mini: Control = game._minigame
	for round_index in 2:
		for _i in 8:
			mini._engine.advance(mini._engine.beat_duration())
		mini._engine.advance(MinigameEngine.READY_SECONDS)
		for _i in 8:
			mini._engine.submit(mini._engine.current_expected())
		if round_index == 0:
			mini._engine.next_round()
	_check(mini._engine.perfect(), "流程：小游戏模拟 16/16")
	mini._continue()
	await get_tree().process_frame
	_check(game._vn.has_choices(), "流程：小游戏结算后进入育成选择")
	var training_buttons: Array = game._vn.choice_buttons()
	_check(training_buttons.size() >= 4, "流程：育成提供三项训练与休息")
	if not training_buttons.is_empty():
		training_buttons[0].pressed.emit()
	await get_tree().process_frame
	_check(game._vn.scene_id == "day1_map" or game._map.visible, "流程：育成后进入地图")
	var home_label := str(SceneData.ui_text()["locations"]["home"])
	var home_target := ""
	for location: Dictionary in SceneData.map("day1")["locations"]:
		if location.id == "home":
			home_target = str(location.scene)
	for button: Button in game._map._buttons:
		if button.text == home_label and not button.disabled:
			button.pressed.emit()
			break
	await get_tree().process_frame
	_check(game._vn.visible and game._vn.scene_id == home_target and not game._vn._end_overlay.visible
		and not game._vn._full_text.is_empty(), "流程：从地图回家按钮进入地点对白")
	game.queue_free()
	await get_tree().process_frame


func _check_day_card() -> void:
	var game: Control = load("res://game/game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	var vn: Control = game._vn
	game._start_day_flow("day01")
	await get_tree().process_frame
	_check(vn._day_card.visible and vn._day_card_title.text == "第 1 天", "新的一天先显示日期卡「第 1 天」")
	var period_label := vn._day_card.find_child("Period", true, false) as Label
	_check(period_label != null and period_label.text == GameState.PERIODS[0],
		"日期卡副标题显示当前时段「%s」" % (period_label.text if period_label != null else "（缺失）"))
	_check(vn._panel.modulate.a == 0.0 and vn._top.modulate.a == 0.0
		and vn._panel.visible and vn._top.visible,
		"日期卡期间对话区与顶栏淡出，但可见状态不变（不干扰卡片下的剧情状态）")
	var typed_before: int = vn._text_label.visible_characters
	vn._process(0.5)
	_check(vn._text_label.visible_characters == typed_before, "日期卡显示期间台词暂停打字")
	var node_before: int = vn.node_index
	vn._dismiss_day_card()
	await _wait_day_card_hidden(vn)
	_check(not vn._day_card.visible and vn.node_index == node_before, "点击收起日期卡，不推进剧情")
	_check(vn._panel.modulate.a == 1.0 and vn._top.modulate.a == 1.0,
		"日期卡收起后对话区与顶栏恢复不透明")
	vn.show_day_card(2)
	var cancel := InputEventAction.new()
	cancel.action = "ui_cancel"
	cancel.pressed = true
	vn._unhandled_input(cancel)
	await _wait_day_card_hidden(vn)
	_check(not vn._day_card.visible and not vn._paused, "返回键先收起日期卡，不打开暂停菜单")
	var saved: Dictionary = game._day_flow._make_frame()
	saved["day"] = 1
	saved["period"] = 0
	saved["event_scene"] = vn.scene_id
	saved["event_node"] = vn.node_index
	game._start_day_flow("day01", saved)
	await get_tree().process_frame
	_check(game._day_flow.is_active() and vn.scene_id == saved["event_scene"] and not vn._day_card.visible,
		"中途续档恢复日程时不重复显示日期卡")
	game.queue_free()
	await get_tree().process_frame


func _wait_day_card_hidden(vn: Control) -> void:
	var deadline := Time.get_ticks_msec() + 2000
	while vn._day_card.visible and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


func _check_archive() -> void:
	var before := GameState.position()
	GameState.request_scene("script_archive")
	var game: Control = load("res://game/game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	_check(game._vn.scene_id == "script_archive", "剧本档案可从标题直接进入")
	_check(not game._vn._full_text.is_empty(), "剧本档案首条文本非空")
	_check(not game._vn._track_position, "剧本档案不追踪存档位置")
	_check(not game._vn._chii_button.visible, "剧本档案隐藏和唧入口")
	_check(GameState.position() == before, "剧本档案不覆盖存档位置")
	game.queue_free()
	await get_tree().process_frame


func _check_runtime_text() -> void:
	var records := _runtime_translation_records()
	var whitelist := _runtime_whitelist()
	_check(not records.is_empty(), "运行时文本审计读取到译稿（%d 条）" % records.size())
	var summary_terms := ["衣服", "持有金", "智能", "感情", "信赖度"]
	var missing_terms: Array = []
	for term: String in summary_terms:
		if _runtime_substring_match(term, records).is_empty():
			missing_terms.append(term)
	_check(missing_terms.is_empty(), "存档摘要用词命中译稿：%s 缺失 %s" % [str(summary_terms), str(missing_terms)])
	var entries: Array = []
	for path: String in RUNTIME_TEXT_SOURCES:
		_scan_runtime_source(path, entries)
	_scan_runtime_json(entries)

	var exact := {}
	for record: Dictionary in records:
		exact[str(record["text"])] = record
	var hits := 0
	var allowed := 0
	var used_whitelist := {}
	var unaligned: Array = []
	for entry: Dictionary in entries:
		var text := str(entry.get("text", ""))
		if exact.has(text):
			var rec: Dictionary = exact[text]
			entry["source"] = "translation"
			entry["match"] = "exact"
			entry["translation"] = "%s (%s)" % [rec["id"], rec["file"]]
			hits += 1
			continue
		var sub := _runtime_substring_match(text, records)
		if not sub.is_empty():
			entry["source"] = "translation"
			entry["match"] = "substring"
			entry["translation"] = "%s (%s)" % [sub["id"], sub["file"]]
			hits += 1
			continue
		if whitelist.has(text):
			entry["source"] = "whitelist"
			entry["reason"] = whitelist[text]
			allowed += 1
			used_whitelist[text] = true
			continue
		entry["source"] = "unaligned"
		unaligned.append(entry)

	var counts := {
		"total": entries.size(),
		"translation": hits,
		"whitelist": allowed,
		"unaligned": unaligned.size(),
	}
	var manifest_path := _write_runtime_text_manifest(counts, entries)
	print("[runtime-text] total=%d translation=%d whitelist=%d unaligned=%d manifest=%s" % [entries.size(), hits, allowed, unaligned.size(), manifest_path])
	_check(entries.size() > 100, "运行时中文清单非空（%d 条）" % entries.size())
	_check(hits + allowed + unaligned.size() == entries.size(), "运行时文本分类计数一致")
	_check(unaligned.is_empty(), "运行时文本未对齐 = %d：%s" % [unaligned.size(), _runtime_text_detail(unaligned)])
	_check(FileAccess.file_exists("res://build/runtime_text_manifest.json"), "运行时文本清单已生成")
	var unused: Array = []
	for key: Variant in whitelist:
		if not used_whitelist.has(str(key)):
			unused.append(str(key))
	_check(unused.is_empty(), "白名单无失效项（%s）" % str(unused))


func _runtime_translation_records() -> Array:
	var records: Array = []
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
			if zh.is_empty():
				continue
			records.append({
				"text": zh,
				"file": rel,
				"id": str(row.get("id", row.get("ja", ""))),
			})
	return records


func _runtime_whitelist() -> Dictionary:
	var out := {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/runtime_text_whitelist.json"))
	if not data is Dictionary:
		return out
	for category: Variant in data.get("categories", []):
		if not category is Dictionary:
			continue
		var reason := str(category.get("reason", ""))
		for item: Variant in category.get("items", []):
			out[str(item)] = reason
	return out


func _runtime_substring_match(text: String, records: Array) -> Dictionary:
	if text.is_empty():
		return {}
	for record: Dictionary in records:
		if str(record["text"]).contains(text):
			return record
	return {}


func _scan_runtime_source(path: String, entries: Array) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		entries.append({"text": "［无法读取运行时文本源］", "file": path, "location": path})
		return
	var line_no := 0
	while not file.eof_reached():
		var line := file.get_line()
		line_no += 1
		if line.strip_edges().begins_with("#"):
			continue
		var pos := 0
		while true:
			var start := line.find("\"", pos)
			if start < 0:
				break
			var end := start + 1
			var escaped := false
			while end < line.length():
				var ch := line[end]
				if escaped:
					escaped = false
				elif ch == "\\":
					escaped = true
				elif ch == "\"":
					break
				end += 1
			if end >= line.length():
				break
			var text := _decode_source_literal(line.substr(start + 1, end - start - 1))
			if _has_cjk(text):
				entries.append({"text": text, "file": path, "line": line_no, "location": "%s:%d" % [path, line_no]})
			pos = end + 1


func _decode_source_literal(raw: String) -> String:
	var out := ""
	var i := 0
	while i < raw.length():
		var ch := raw[i]
		if ch != "\\" or i + 1 >= raw.length():
			out += ch
			i += 1
			continue
		var code := raw[i + 1]
		match code:
			"n":
				out += "\n"
				i += 2
			"t":
				out += "\t"
				i += 2
			"r":
				out += "\r"
				i += 2
			"\\":
				out += "\\"
				i += 2
			"\"":
				out += "\""
				i += 2
			"u":
				if i + 5 < raw.length():
					out += String.chr(raw.substr(i + 2, 4).hex_to_int())
					i += 6
				else:
					out += ch
					i += 1
			_:
				out += ch
				i += 1
	return out


func _scan_runtime_json(entries: Array) -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/scenes.json"))
	if not data is Dictionary:
		entries.append({"text": "［无法读取 scenes.json］", "file": "res://data/scenes.json", "location": "res://data/scenes.json"})
		return
	var ui: Dictionary = data.get("ui", {})
	var periods: Array = ui.get("periods", [])
	for i in periods.size():
		_add_runtime_json(entries, str(periods[i]), "$.ui.periods[%d]" % i)
	var locations: Dictionary = ui.get("locations", {})
	for key: Variant in locations:
		_add_runtime_json(entries, str(locations[key]), "$.ui.locations.%s" % str(key))
	for name: Variant in data.get("speakers", {}).keys():
		_add_runtime_json(entries, str(name), "$.speakers.%s" % str(name))
	var scenes: Dictionary = data.get("scenes", {})
	for sid: Variant in scenes:
		var scene: Dictionary = scenes[sid]
		if scene.has("title"):
			_add_runtime_json(entries, str(scene["title"]), "$.scenes.%s.title" % str(sid))
		var nodes: Array = scene.get("nodes", [])
		for i in nodes.size():
			var node: Dictionary = nodes[i]
			for field: String in ["title", "text", "prompt"]:
				if node.has(field):
					_add_runtime_json(entries, str(node[field]), "$.scenes.%s.nodes[%d].%s" % [str(sid), i, field])
			var options: Array = node.get("options", [])
			for j in options.size():
				var option: Variant = options[j]
				if option is Dictionary and option.has("text"):
					_add_runtime_json(entries, str(option["text"]), "$.scenes.%s.nodes[%d].options[%d].text" % [str(sid), i, j])
	var maps: Dictionary = data.get("maps", {})
	for mid: Variant in maps:
		var map_data: Dictionary = maps[mid]
		if map_data.has("title"):
			_add_runtime_json(entries, str(map_data["title"]), "$.maps.%s.title" % str(mid))
		var map_locations: Array = map_data.get("locations", [])
		for i in map_locations.size():
			var location: Dictionary = map_locations[i]
			_add_runtime_json(entries, str(location.get("name", "")), "$.maps.%s.locations[%d].name" % [str(mid), i])


func _add_runtime_json(entries: Array, text: String, location: String) -> void:
	if text.is_empty() or not _has_cjk(text):
		return
	entries.append({"text": text, "file": "res://data/scenes.json", "location": location})


func _has_cjk(text: String) -> bool:
	for i in text.length():
		var code := text.unicode_at(i)
		if code >= 0x4E00 and code <= 0x9FFF:
			return true
	return false


func _runtime_text_detail(entries: Array) -> String:
	var out := ""
	var limit := mini(entries.size(), 12)
	for i in limit:
		if i > 0:
			out += "；"
		var entry: Dictionary = entries[i]
		out += "%s @ %s" % [entry.get("text", ""), entry.get("location", "")]
	return out


func _write_runtime_text_manifest(counts: Dictionary, entries: Array) -> String:
	var path := "res://build/runtime_text_manifest.json"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "(write failed)"
	file.store_string(JSON.stringify({
		"generated_by": "port/tests/scene_checks.gd",
		"sources": RUNTIME_TEXT_SOURCES,
		"counts": counts,
		"entries": entries,
	}, "  "))
	file.close()
	return path


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("[check] PASS ", label)
	else:
		_failures += 1
		printerr("[check] FAIL ", label)
