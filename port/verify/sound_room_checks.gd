extends Node
## 声音测试页断言：真实 manifest 条目、按需加载、播放/停止、列表滚动、返回与两档布局。
##   Godot_v4.7.2-stable_win64_console.exe --path port \
##     res://verify/sound_room_checks.tscn --resolution 640x360 --audio-driver Dummy

const OUT := "res://screenshots/ui"
const SIZES := [Vector2i(1920, 1080), Vector2i(2520, 1080)]
const EXPECTED_TOTAL := 63
const EXPECTED_BGM := 19
const EXPECTED_SE := 24
const EXPECTED_VOICE := 20

var _checks := 0
var _failures := 0


func _ready() -> void:
	await _run()
	print("[sound-room] checks=%d failures=%d" % [_checks, _failures])
	if _failures == 0:
		print("SOUND_ROOM_CHECKS_OK")
	else:
		print("SOUND_ROOM_CHECKS_FAILED")
	get_tree().quit(0 if _failures == 0 else 1)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for size: Vector2i in SIZES:
		await _check_size(size)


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
	var entry := extras.get_node_or_null("OpenSoundRoom") as Button
	_check(entry != null, tag + " 鉴赏页有声音测试入口")
	if entry != null:
		_check(entry.text == "声音测试", tag + " 入口文案为声音测试")
		_check(entry.size.y >= 80.0, tag + " 入口触控高度 ≥ 80")
		_check(_inside(entry.get_global_rect(), card.get_global_rect(), 2.0), tag + " 入口在菜单卡片内")

	var buttons: Array[Button] = []
	_collect_buttons(extras, buttons)
	var extras_texts: PackedStringArray = []
	for button: Button in buttons:
		extras_texts.append(button.text)
	# 鉴赏页入口固定为五项（含返回）；只断言数量会把“换掉一个入口”当成通过。
	_check(extras_texts == PackedStringArray(["剧本档案", "CG 鉴赏", "声音测试", "结局回顾", "返回"]),
		tag + " 鉴赏页入口为剧本档案/CG/声音/结局/返回（%s）" % ", ".join(extras_texts))
	var overlaps := 0
	for i in buttons.size():
		for j in range(i + 1, buttons.size()):
			if _overlap(buttons[i].get_global_rect(), buttons[j].get_global_rect(), 2.0):
				overlaps += 1
				printerr("[sound-room] overlap %s <-> %s" % [buttons[i].text, buttons[j].text])
	_check(overlaps == 0, tag + " 鉴赏页入口互不重叠")
	_check(not _overlap(buttons[0].get_global_rect(), buttons[buttons.size() - 1].get_global_rect(), 2.0),
		tag + " 首尾入口不重叠")
	var footer: Control = shell.get_node("SafeArea/Footer")
	_check(not _overlap(card.get_global_rect(), footer.get_global_rect()), tag + " 卡片不压页脚")

	entry.pressed.emit()
	await _frames(3)
	var room: Control = shell.get_node("%SoundRoom")
	var list: ScrollContainer = shell.get_node("%SoundList")
	var rows: Control = shell.get_node("%SoundRows")
	var detail: Control = room.get_node("Content/Detail")
	var actions: Control = room.get_node("Actions")
	var heading: Control = room.get_node("Heading")
	_check(room.visible and not menu.visible, tag + " 进入声音测试页")
	_check(_inside(room.get_global_rect(), safe.get_global_rect(), 2.0), tag + " 声音页在安全区内")
	_check(_inside(card.get_global_rect(), safe.get_global_rect(), 2.0), tag + " 玻璃卡片在安全区内")
	_check(int(room.call("total")) == EXPECTED_TOTAL, tag + " 条目总数 %d" % EXPECTED_TOTAL)
	var counts: Dictionary = room.call("counts")
	_check(int(counts.get("bgm", 0)) == EXPECTED_BGM, tag + " BGM %d 条" % EXPECTED_BGM)
	_check(int(counts.get("se", 0)) == EXPECTED_SE, tag + " SE %d 条" % EXPECTED_SE)
	_check(int(counts.get("voice", 0)) == EXPECTED_VOICE, tag + " VOICE %d 条" % EXPECTED_VOICE)
	_check(rows.get_child_count() > EXPECTED_TOTAL, tag + " 列表含分组标题与 63 行")
	var first: Dictionary = room.call("current_entry")
	_check(str(first.get("id", "")) == "B01" and str(first.get("kind", "")) == "bgm", tag + " 默认选中 B01")
	# 详情里的「ID · 曲名」必须一一对应；曾经出现 B01 配到 B02_BGM02 的读图误判，
	# 这里逐条锁住 manifest 的 id/name 配对，任何错位都会当场报出来。
	var mismatched := 0
	for i in EXPECTED_TOTAL:
		room.call("select", i)
		var probe: Dictionary = room.call("current_entry")
		var probe_id := str(probe.get("id", ""))
		var probe_name := str(probe.get("name", ""))
		if probe_id.is_empty() or not probe_name.begins_with(probe_id):
			mismatched += 1
			printerr("[sound-room] id/name 错位 %s -> %s" % [probe_id, probe_name])
	_check(mismatched == 0, tag + " %d 条 id 与 name 一一对应" % EXPECTED_TOTAL)
	room.call("select", 0)
	var bgm_before := AudioLayer.requested_count("bgm", "B01")
	var se_before := AudioLayer.requested_count("se", "S01")
	_check(AudioLayer.missing_count() == 0, tag + " 浏览列表无缺失记录")

	room.call("step", -1)
	_check(int(room.call("current_index")) == EXPECTED_TOTAL - 1, tag + " 首条向前循环到末条")
	room.call("step", 1)
	_check(int(room.call("current_index")) == 0, tag + " 末条向后循环到首条")
	room.call("step", 1)
	_check(int(room.call("current_index")) == 1, tag + " 下一首推进到 B02")

	room.call("select", EXPECTED_BGM)
	await _frames(2)
	var se_entry: Dictionary = room.call("current_entry")
	_check(str(se_entry.get("kind", "")) == "se", tag + " 第 20 条进入 SE 分组")
	_check(str(se_entry.get("expected", "")).ends_with(".ogg"), tag + " SE 详情给出真实文件路径")

	room.call("select", EXPECTED_TOTAL - 1)
	await _frames(3)
	_check(list.scroll_vertical > 0, tag + " 末条时列表已纵向滚动")
	_check(list.scroll_vertical <= int(list.get_v_scroll_bar().max_value), tag + " 滚动位置在范围内")
	var last_button := rows.get_child(rows.get_child_count() - 1) as Button
	_check(_inside(last_button.get_global_rect(), list.get_global_rect(), 2.0), tag + " 末条行可见")
	_check(int(list.get_v_scroll_bar().max_value) > list.size.y, tag + " 长列表可滚动")
	_check(AudioLayer.requested_count("bgm", "B01") == bgm_before, tag + " 浏览 63 条不请求 BGM")
	_check(AudioLayer.requested_count("se", "S01") == se_before, tag + " 选中 SE 不自动播放")

	room.call("select", 0)
	await _frames(1)
	room.call("play_current")
	await _frames(2)
	_check(AudioLayer.is_bgm_playing(), tag + " 播放 BGM")
	_check(AudioLayer.current_bgm_id() == "B01", tag + " 当前 BGM 为 B01")
	_check(AudioLayer.is_bgm_looping(), tag + " BGM 循环播放")
	_check(str(room.call("status_text")) == "播放中", tag + " 状态显示播放中")
	room.call("play_current")
	await _frames(2)
	_check(not AudioLayer.is_bgm_playing(), tag + " 再点一次停止 BGM")
	_check(str(room.call("status_text")) == "已停止", tag + " 状态显示已停止")
	_check(AudioLayer.missing_count() == 0, tag + " BGM 播放无缺失记录")

	room.call("select", EXPECTED_BGM)
	await _frames(1)
	room.call("play_current")
	await _frames(2)
	var se_id := str(room.call("current_entry").get("id", ""))
	_check(AudioLayer.last_se_id() == se_id, tag + " 播放 SE " + se_id)
	_check(not AudioLayer.is_bgm_playing(), tag + " 播放 SE 不残留 BGM")

	room.call("select", EXPECTED_BGM + EXPECTED_SE)
	await _frames(1)
	var voice_id := str(room.call("current_entry").get("id", ""))
	room.call("play_current")
	await _frames(1)
	_check(AudioLayer.current_voice_id() == voice_id, tag + " 播放 VOICE " + voice_id)
	_check(AudioLayer.missing_count() == 0, tag + " SE/VOICE 播放无缺失记录")

	_check(not _overlap(heading.get_global_rect(), list.get_global_rect()), tag + " 标题不压列表")
	_check(not _overlap(list.get_global_rect(), detail.get_global_rect(), 2.0), tag + " 列表与详情不重叠")
	_check(not _overlap(actions.get_global_rect(), detail.get_global_rect(), 2.0), tag + " 按钮不压详情")
	_check(_inside(actions.get_global_rect(), safe.get_global_rect(), 2.0), tag + " 按钮在安全区内")
	_check(rows.size.x <= list.size.x + 2.0, tag + " 列表内容不横向溢出")
	_check(rows.size.y > list.size.y, tag + " 列表内容高于滚动区（滚动有效）")

	room.call("select", 0)
	await _frames(1)
	room.call("play_current")
	await _frames(2)
	_check(AudioLayer.is_bgm_playing(), tag + " 返回前 BGM 正在播放")
	await _save(vp, "sound_room_%dx%d.png" % [size.x, size.y])

	var back := shell.get_node("%SoundBack") as Button
	back.pressed.emit()
	await _frames(3)
	_check(extras.visible and not room.visible, tag + " 返回鉴赏页")
	_check(not AudioLayer.is_bgm_playing(), tag + " 离开页面停止 BGM")
	_check(not AudioLayer.is_voice_playing(), tag + " 离开页面停止 VOICE")

	entry.pressed.emit()
	await _frames(2)
	room.call("play_current")
	await _frames(2)
	_check(AudioLayer.is_bgm_playing(), tag + " 系统返回前 BGM 正在播放")
	# Android 返回键与桌面 Esc 都走 touch_shell._request_back → _go_back。
	shell._request_back()
	await _frames(3)
	_check(extras.visible and not room.visible, tag + " 系统返回键回鉴赏页")
	_check(not AudioLayer.is_bgm_playing(), tag + " 系统返回后停止 BGM")

	vp.queue_free()
	await get_tree().process_frame


func _collect_buttons(node: Node, out: Array[Button]) -> void:
	for child in node.get_children():
		if child is Button:
			out.append(child as Button)
		else:
			_collect_buttons(child, out)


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
		# 无头显示服务器没有 draw 帧，等待 frame_post_draw 会永久挂起。
		# 仍然计入一次断言，保证无头与有头运行的检查数一致。
		_check(true, "无头模式跳过截图 " + filename)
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
		print("[sound-room] PASS ", message)
	else:
		_failures += 1
		printerr("[sound-room] FAIL ", message)
