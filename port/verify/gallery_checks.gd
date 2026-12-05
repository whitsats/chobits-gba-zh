extends Node
## CG 鉴赏页的布局/资产/翻页断言，并在 16:9 与 21:9 下截图。
##   Godot_v4.7.2-stable_win64_console.exe --path port \
##     res://verify/gallery_checks.tscn --resolution 640x360 --audio-driver Dummy

const OUT := "res://screenshots/ui"
const SIZES := [Vector2i(1920, 1080), Vector2i(2520, 1080)]
const EXPECTED_CG := 145
const TALL_CG := "092_grp77"

var _checks := 0
var _failures := 0
var _sizes: Array = []
var _started_ms := 0


func _ready() -> void:
	_sizes = _selected_sizes()
	_started_ms = Time.get_ticks_msec()
	await _run()
	var elapsed := Time.get_ticks_msec() - _started_ms
	print("[gallery] checks=%d failures=%d elapsed_ms=%d sizes=%s" % [
		_checks, _failures, elapsed, _size_list()])
	if _failures == 0:
		print("GALLERY_CHECKS_OK")
	else:
		print("GALLERY_CHECKS_FAILED")
	get_tree().quit(0 if _failures == 0 else 1)


## 支持 `-- --size 1920x1080` 单尺寸执行；不带参数时仍跑两个目标尺寸。
func _selected_sizes() -> Array:
	var args := OS.get_cmdline_user_args()
	var out: Array = []
	var i := 0
	while i < args.size():
		if args[i] == "--size" and i + 1 < args.size():
			var parts := str(args[i + 1]).split("x", true, 1)
			if parts.size() == 2:
				var width := int(parts[0])
				var height := int(parts[1])
				if width > 0 and height > 0:
					out.append(Vector2i(width, height))
					i += 2
					continue
			i += 1
		continue
		i += 1
	return out if not out.is_empty() else SIZES.duplicate()


func _size_list() -> String:
	var parts := PackedStringArray()
	for size: Vector2i in _sizes:
		parts.append("%dx%d" % [size.x, size.y])
	return ",".join(parts)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	# 鉴赏过滤和结局回放需要真实会话；这是隔离测试档，不碰用户存档。
	GameState.create_session("鉴赏界面检查")
	GameState.unlock_gallery("015_grp00")
	GameState.unlock_ending("160_end1")
	for size: Vector2i in _sizes:
		var size_started := Time.get_ticks_msec()
		await _check_size(size)
		print("[gallery] size=%dx%d elapsed_ms=%d" % [
			size.x, size.y, Time.get_ticks_msec() - size_started])


func _check_size(size: Vector2i) -> void:
	var tag := "%dx%d" % [size.x, size.y]
	var vp := _viewport(size)
	var shell: Control = load("res://touch_shell.tscn").instantiate()
	vp.add_child(shell)
	await _frames(3)

	var menu: Control = shell.get_node("%Menu")
	var safe: Control = shell.get_node("%SafeArea")
	var card: Control = shell._page_backdrop
	var extras: Control = shell.get_node("%Extras")
	menu.get_node("MenuGrid/OpenExtras").pressed.emit()
	await _frames(3)
	_check(extras.visible and not menu.visible, tag + " 从标题进入鉴赏页")
	var entry := extras.get_node_or_null("OpenCGallery") as Button
	_check(entry != null, tag + " 鉴赏页有 CG 鉴赏入口")
	if entry != null:
		_check(entry.text == "CG 鉴赏", tag + " 入口文案为 CG 鉴赏")
		_check(entry.size.y >= 80.0, tag + " 入口触控高度 ≥ 80")
		_check(_inside(entry.get_global_rect(), card.get_global_rect(), 2.0), tag + " 入口在菜单卡片内")

	entry.pressed.emit()
	await _frames(3)
	var gallery: Control = shell.get_node("%CGallery")
	var stage: Control = shell.get_node("%GalleryStage")
	var info: Label = shell.get_node("%GalleryInfo")
	var detail: Label = shell.get_node("%GalleryDetail")
	var actions: Control = gallery.get_node("Actions")
	var heading: Control = gallery.get_node("Heading")
	_check(gallery.visible and not menu.visible, tag + " 进入 CG 鉴赏页")
	_check(_inside(gallery.get_global_rect(), safe.get_global_rect(), 2.0), tag + " 鉴赏页在安全区内")
	_check(_inside(card.get_global_rect(), safe.get_global_rect(), 2.0), tag + " 玻璃卡片在安全区内")

	_check(int(gallery.call("count")) == EXPECTED_CG, tag + " CG 数量 %d" % EXPECTED_CG)
	_check(str(gallery.call("current_id")) == "015_grp00", tag + " 默认从第一张 CG 开始")
	var texture: Texture2D = stage.get("texture") as Texture2D
	_check(texture != null, tag + " 首张 CG 贴图已加载")
	if texture != null:
		_check(texture.get_width() > 0 and texture.get_height() > 0, tag + " 首张 CG 尺寸有效")
	_check(str(stage.get("layer")) == "hd", tag + " 鉴赏使用 HD 重绘")
	_check(info.text.contains("1/%d" % EXPECTED_CG), tag + " 计数显示 1/%d" % EXPECTED_CG)
	_check(not gallery.call("detail_visible"), tag + " 详情默认隐藏")
	var filter := _find_button(actions, "只看已解锁")
	_check(filter != null, tag + " 鉴赏有只看已解锁按钮")
	if filter != null:
		_check(_inside(filter.get_global_rect(), actions.get_global_rect(), 2.0),
			tag + " 鉴赏过滤按钮在按钮栏内")
		gallery.call("toggle_unlocked")
		_check(int(gallery.call("count")) == 1, tag + " 只看已解锁只显示已解锁 CG")
		_check(str(gallery.call("current_id")) == "015_grp00", tag + " 已解锁 CG 可定位")
		gallery.call("toggle_unlocked")
		_check(int(gallery.call("count")) == EXPECTED_CG, tag + " 切回全部 CG")

	_check(not _overlap(heading.get_global_rect(), stage.get_global_rect()), tag + " 标题不压画面")
	_check(not _overlap(info.get_global_rect(), actions.get_global_rect()), tag + " 信息不压按钮")
	_check(_inside(stage.get_global_rect(), gallery.get_global_rect(), 2.0), tag + " 画面舞台在页面内")
	_check(_inside(actions.get_global_rect(), safe.get_global_rect(), 2.0), tag + " 翻页按钮在安全区内")

	gallery.call("step", 1)
	_check(int(gallery.call("current_index")) == 1, tag + " 下一张推进到 2")
	gallery.call("step", -1)
	_check(int(gallery.call("current_index")) == 0, tag + " 上一张退回 1")
	gallery.call("step", -1)
	_check(int(gallery.call("current_index")) == EXPECTED_CG - 1, tag + " 从第一张向前循环到末张")
	gallery.call("step", 1)
	_check(int(gallery.call("current_index")) == 0, tag + " 从末张向后循环到首张")

	gallery.call("toggle_detail")
	await _frames(1)
	_check(detail.visible, tag + " 详情按钮展开元数据")
	_check(detail.text.contains("015_grp00") and detail.text.contains("×"), tag + " 详情含编号与尺寸")
	_check(not _overlap(detail.get_global_rect(), actions.get_global_rect()), tag + " 详情不压按钮")
	gallery.call("toggle_detail")
	await _frames(1)
	_check(not detail.visible, tag + " 再点详情收起")

	var tall_index := int(gallery.call("index_of", TALL_CG))
	_check(tall_index >= 0, tag + " 找到竖长 CG " + TALL_CG)
	if tall_index >= 0:
		gallery.call("jump", tall_index)
		await _frames(2)
		var layout: Dictionary = stage.call("layout")
		_check(bool(layout.get("scrollable")), tag + " 竖长 CG 可纵向滚动")
		_check(float(layout.get("scroll_max")) > 0.0, tag + " 竖长 CG 滚动范围 > 0")
		var tall_texture: Texture2D = stage.get("texture") as Texture2D
		_check(tall_texture != null and tall_texture.get_height() > tall_texture.get_width(),
			tag + " 竖长 CG 源图高大于宽")
		_check(str(gallery.call("current_id")) == TALL_CG, tag + " 竖长 CG 索引正确")

	gallery.call("jump", 0)
	await _frames(2)
	await _save(vp, "gallery_%dx%d.png" % [size.x, size.y])

	var back := gallery.get_node("%GalleryBack") as Button
	back.pressed.emit()
	await _frames(2)
	_check(extras.visible and not gallery.visible, tag + " 返回鉴赏页")
	_check(not shell._page_backdrop.visible or _inside(card.get_global_rect(), safe.get_global_rect(), 2.0),
		tag + " 返回后玻璃卡片仍在安全区内")

	await _check_pause_layout(vp, size, tag)
	await _check_ending_layout(vp, size, tag)

	vp.queue_free()
	await get_tree().process_frame


func _check_pause_layout(vp: SubViewport, size: Vector2i, tag: String) -> void:
	var pause = load("res://game/pause_menu.gd").new()
	vp.add_child(pause)
	await _frames(2)
	pause.open()
	await _frames(2)
	var card := _find_panel(pause)
	var grid := _find_grid(pause)
	_check(card != null and grid != null, tag + " 暂停菜单有卡片和按钮网格")
	if card == null or grid == null:
		pause.queue_free()
		return
	_check(grid.columns == 2, tag + " 暂停菜单为两列")
	var pause_rect := Rect2(Vector2.ZERO, Vector2(size))
	_check(_inside(card.get_global_rect(), pause_rect, 2.0), tag + " 暂停卡片在视口内")
	var buttons: Array[Button] = []
	for child in grid.get_children():
		if child is Button:
			buttons.append(child as Button)
	# 地图/小游戏暂停的完整入口：继续、推进时段、商店、换装、结局回顾、写入、手动、返回标题。
	var pause_texts: PackedStringArray = []
	for button: Button in buttons:
		pause_texts.append(button.text)
	_check(pause_texts == PackedStringArray([
		"继续", "推进时段", "商店", "换装", "结局回顾", "写入自动存档", "手动存档", "返回标题",
	]), tag + " 暂停菜单入口齐全（%s）" % ", ".join(pause_texts))
	for button: Button in buttons:
		_check(_inside(button.get_global_rect(), card.get_global_rect(), 2.0),
			tag + " 暂停按钮在卡片内：" + button.text)
	for i in buttons.size():
		for j in range(i):
			_check(not _overlap(buttons[i].get_global_rect(), buttons[j].get_global_rect()),
				tag + " 暂停按钮不重叠：%s / %s" % [buttons[j].text, buttons[i].text])
	_check(_inside(pause._status.get_global_rect(), card.get_global_rect(), 2.0),
		tag + " 暂停状态在卡片内")
	pause.queue_free()
	await get_tree().process_frame


func _check_ending_layout(vp: SubViewport, size: Vector2i, tag: String) -> void:
	var ending = load("res://game/ending_screen.gd").new()
	vp.add_child(ending)
	await _frames(2)
	ending.open()
	await _frames(2)
	var ending_rect := Rect2(Vector2.ZERO, Vector2(size))
	_check(_inside(ending.get_global_rect(), ending_rect, 2.0), tag + " 结局页在视口内")
	_check(ending._list.get_child_count() == 10, tag + " 结局页列出 10 个槽位")
	_check(ending.selected_id() == "160_end1", tag + " 结局页默认回放已达成项")
	_check(str(ending._stage.get("category")) == "02_end", tag + " 结局页加载原版 02_end")
	var back := _find_button(ending, "返回")
	_check(back != null and _inside(back.get_global_rect(), ending_rect, 2.0),
		tag + " 结局返回按钮在视口内")
	ending.queue_free()
	await get_tree().process_frame


func _find_button(root: Node, caption: String) -> Button:
	for child in root.get_children():
		if child is Button and (child as Button).text == caption:
			return child as Button
		var nested := _find_button(child, caption)
		if nested != null:
			return nested
	return null


func _find_grid(root: Node) -> GridContainer:
	for child in root.get_children():
		if child is GridContainer:
			return child as GridContainer
		var nested := _find_grid(child)
		if nested != null:
			return nested
	return null


func _find_panel(root: Node) -> PanelContainer:
	for child in root.get_children():
		if child is PanelContainer:
			return child as PanelContainer
		var nested := _find_panel(child)
		if nested != null:
			return nested
	return null


func _inside(inner: Rect2, outer: Rect2, tolerance := 1.0) -> bool:
	return inner.position.x >= outer.position.x - tolerance \
		and inner.position.y >= outer.position.y - tolerance \
		and inner.end.x <= outer.end.x + tolerance \
		and inner.end.y <= outer.end.y + tolerance


func _overlap(a: Rect2, b: Rect2, tolerance := 1.0) -> bool:
	var hit := a.intersection(b)
	return hit.size.x > tolerance and hit.size.y > tolerance


func _viewport(size: Vector2i) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = size
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.transparent_bg = false
	add_child(vp)
	return vp


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _save(vp: SubViewport, filename: String) -> void:
	if DisplayServer.get_name() == "headless":
		# 无头模式没有绘制帧，不能等待 frame_post_draw；断言继续，截图留给窗口模式。
		print("[gallery] skip screenshot in headless: " + filename)
		return
	for _i in 3:
		await RenderingServer.frame_post_draw
	var image := vp.get_texture().get_image()
	var path := OUT.path_join(filename)
	var error := image.save_png(ProjectSettings.globalize_path(path))
	_check(error == OK and FileAccess.file_exists(path), "输出 " + filename)


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if ok:
		print("[gallery] PASS ", message)
	else:
		_failures += 1
		printerr("[gallery] FAIL ", message)
