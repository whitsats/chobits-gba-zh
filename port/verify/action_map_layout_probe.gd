extends SceneTree
## 枚举主线真实地点组合，检查两种字号和五种横屏在安全区内的地图布局。
## --require-complete 额外要求正式底图已加载且每个可去地点都有锚点。

const WIDTHS := [1920, 2032, 2340, 2400, 2520]
const INSETS := Vector4(112, 30, 112, 35)

var _case_count := 0
var _failures := 0
var _day_flow: Script


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# 从 --script 启动时，等 SceneTree 初始化全局节点后再加载运行时脚本。
	_day_flow = load("res://game/day_flow.gd")
	var action_map := load("res://game/action_map.gd") as Script
	var data := root.get_node("SceneData")
	var combinations := _collect_maps(data.scenes)
	if combinations.is_empty():
		printerr("[action-map] no ViewMap operations found")
		quit(1)
		return
	var viewport := SubViewport.new()
	viewport.size = Vector2i(WIDTHS[0], 1080)
	root.add_child(viewport)
	var map: Control = action_map.new()
	map.theme = UiStyle.theme()
	viewport.add_child(map)
	map.set_safe_insets(INSETS)
	var missing := _report_coverage(combinations, map)
	for width: int in WIDTHS:
		viewport.size.x = width
		map.size = Vector2(width, 1080)
		var safe := Rect2(INSETS.x, INSETS.y, width - INSETS.x - INSETS.z, 1080 - INSETS.y - INSETS.w)
		for large: bool in [false, true]:
			for entry: Dictionary in combinations.values():
				var options: Array[Dictionary] = _day_flow.map_options(entry.points)
				map.present("行动地图 · 第 7 天 · 下午", options, large)
				await process_frame
				_check_map(map, options, safe, "%dpx large=%s points=%s" % [width, large, str(entry.points)])
	if "--require-complete" in OS.get_cmdline_user_args() and (not map._custom_layout_loaded or not missing.is_empty()):
		_fail("complete", "需要可加载的独立底图和全部主线地点锚点")
	print("[action-map] layout_cases=%d failures=%d" % [_case_count, _failures])
	quit(0 if _failures == 0 else 1)


func _collect_maps(scenes: Dictionary) -> Dictionary:
	var combinations := {}
	for scene: Dictionary in scenes.values():
		if scene.get("kind") != "day_flow":
			continue
		var flows: Array = [scene.get("flow", {})]
		var subflows: Dictionary = scene.get("subflows", {})
		flows.append_array(subflows.values())
		for flow: Dictionary in flows:
			for block: Dictionary in flow.get("blocks", []):
				for op: Dictionary in block.get("ops", []):
					if op.get("op") == "view_map":
						var points: Array = op.get("points", [])
						var key := str(points)
						if not combinations.has(key):
							combinations[key] = {"points": points, "count": 0}
						combinations[key]["count"] += 1
	return combinations


func _report_coverage(combinations: Dictionary, map: Control) -> Dictionary:
	var missing := {}
	var required := {}
	var total := 0
	var affected := 0
	for entry: Dictionary in combinations.values():
		var count := int(entry.count)
		total += count
		var missing_in_view := false
		for option: Dictionary in _day_flow.map_options(entry.points):
			if option.id == "skip":
				continue
			var key := str(option.location_id)
			if key.is_empty():
				key = str(option.id)
			required[key] = true
			if not map._anchors.has(key):
				missing[key] = int(missing.get(key, 0)) + count
				missing_in_view = true
		if missing_in_view:
			affected += count
	print("[action-map] view_maps=%d distinct=%d required_locations=%d views_without_all_anchors=%d custom=%s" % [
		total, combinations.size(), required.size(), affected, map._custom_layout_loaded])
	print("[action-map] missing=%s" % JSON.stringify(missing, "", true))
	return missing


func _check_map(map: Control, options: Array, safe: Rect2, tag: String) -> void:
	_case_count += 1
	var buttons: Array = map.choice_buttons()
	if buttons.size() != options.size():
		_fail(tag, "地点选项丢失")
		return
	var board: Rect2 = map._board.get_global_rect()
	for index in buttons.size():
		var button: Button = buttons[index]
		var rect := button.get_global_rect()
		if not button.is_visible_in_tree() or not safe.grow(1.0).encloses(rect) or rect.size.y < 84.0:
			_fail(tag, "触控区域过小或越界：" + button.text)
		for prior_index in index:
			var prior: Button = buttons[prior_index]
			if rect.intersects(prior.get_global_rect()):
				_fail(tag, "触控区域重叠：%s / %s" % [prior.text, button.text])
		var option: Dictionary = options[index]
		if option.id == "skip":
			if rect.intersects(board):
				_fail(tag, "结束时段占用地图区域")
			continue
		if button.get_meta("flow_point", -1) != option.flow_point or button.text != option.text:
			_fail(tag, "地点与日程选项不一致")
		var id := str(option.location_id)
		if map._anchors.has(id):
			var pin: Vector2 = map._pins.get(button, Vector2.INF)
			var expected: Vector2 = map._art.size * map._anchors[id]
			if not board.grow(1.0).encloses(rect) or not pin.is_equal_approx(expected):
				_fail(tag, "地点标记偏离底图锚点：" + button.text)
		elif map._pins.has(button) or rect.intersects(board):
			_fail(tag, "缺少锚点的地点被误标在底图上：" + button.text)


func _fail(tag: String, reason: String) -> void:
	_failures += 1
	printerr("[action-map] FAIL %s %s" % [tag, reason])
