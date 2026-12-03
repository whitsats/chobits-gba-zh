extends Node
## 常见手机宽高比全界面布局取证：16:9 / 18.8:9 / 19.5:9 / 20:9 / 21:9。
## 覆盖标题、新建记录、存档、VN、履历、暂停、结局、地图、小游戏；
## 所有状态由本工具构造，不依赖真机或手点。
##   Godot_v4.7.2-stable_win64_console.exe --path port \
##     res://verify/ui_aspect_capture.tscn --resolution 640x360 --audio-driver Dummy
## GBA_UI_CAPTURE_DIR 可指定独立取证目录。

const DEFAULT_OUT := "res://screenshots/ui"
const SIZES := [Vector2i(1920, 1080), Vector2i(2032, 1080), Vector2i(2340, 1080), Vector2i(2400, 1080), Vector2i(2520, 1080)]
const CAPTURES := ["title", "new_record", "saves", "vn", "day_card", "pause", "history", "ending", "map",
	"day_actions_large", "minigame", "minigame_input", "minigame_result", "minigame_practice"]
const HISTORY_MAX_WIDTH := 1500.0
const SAFE_LEFT := 112.0
const LONG_SAVE_NAME := "测试用超长玩家名字用于检查二十一比九屏幕上的截断行为"
const HISTORY_LINES := [
	"唧把额头贴在玻璃上，看着窗外慢慢亮起来的天色，又把今天想说的话在心里重复了一遍。她回过头的时候，秀树正好端着两杯热牛奶从厨房出来，杯口的热气在晨光里散开。",
	"秀树把早餐放在桌上，发现唧正认真地盯着电视里的晨间节目，于是也坐下来陪她看完。节目结束以后，唧学着主持人的样子比了一个手势，把秀树逗得笑出了声。",
	"从车站回来的路上风很大，唧把围巾往上拉了拉，只露出一双亮亮的眼睛看着秀树。她忽然加快脚步，又在前面的路口停下来等，像是怕他走丢，又像是想让他追上来。",
	"晚上店铺打烊以后，两个人沿着河边走回家，路灯把影子拉得很长，谁也没有先开口。过了很久，唧才小声说今天学会了一个新词，想在明天早晨第一个说给他听。",
	"唧忽然停下来，问秀树「明天也会在一起吗」，秀树点头，她就笑着继续往前走。走了几步，她又回头补了一句，说如果明天天气好，想一起去车站前面的那家店看看。",
	"这一天的记录被小心地收进抽屉，像一枚不会褪色的书签，夹在两个人的日常之间。抽屉合上之前，唧又看了一眼那张写着名字的纸，确认它还在原来的位置。",
]
const LONG_END := "冬天结束的时候，商店街的樱花又开了。秀树站在树下，看着唧从坡道尽头跑过来，围巾在风里轻轻扬起。她停在面前，认真地说，今天也一起回家吧。远处的广播响起傍晚的音乐，两个人并肩走进人群，身影渐渐被暖色的灯光包围。故事在这里告一段落，但属于他们的每一天还会继续。"

var _checks := 0
var _failures := 0
var _saved_this_run: Dictionary = {}
var _output_dir := DEFAULT_OUT


class CaptureErrorLog extends Logger:
	var count := 0
	var mutex := Mutex.new()

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			mutex.lock()
			count += 1
			mutex.unlock()


func _ready() -> void:
	var errors := CaptureErrorLog.new()
	OS.add_logger(errors)
	await _run()
	OS.remove_logger(errors)
	_check(errors.count == 0, "运行时错误 %d" % errors.count)
	for size: Vector2i in SIZES:
		for page: String in CAPTURES:
			var filename := "%s_%s.png" % [page, _size_label(size)]
			_check(_saved_this_run.has(filename), "本轮已完成 " + filename)
	print("[ui-capture] checks=%d failures=%d" % [_checks, _failures])
	if _failures == 0:
		print("UI_ASPECT_CAPTURE_OK")
	else:
		print("UI_ASPECT_CAPTURE_FAILED")
	get_tree().quit(0 if _failures == 0 else 1)


func _run() -> void:
	var configured := OS.get_environment("GBA_UI_CAPTURE_DIR")
	if not configured.is_empty():
		_output_dir = configured
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_output_dir))
	for size: Vector2i in SIZES:
		await _capture_title(size)
		await _capture_new_record(size)
		await _capture_save(size)
		await _capture_vn(size)
		await _capture_day_card(size)
		await _capture_map(size)
		await _capture_day_actions(size)
		await _capture_minigame(size)


func _capture_title(size: Vector2i) -> void:
	var vp := _viewport(size)
	var shell: Control = load("res://touch_shell.tscn").instantiate()
	vp.add_child(shell)
	await _frames(3)
	var tag := "标题 " + _size_label(size)
	var menu: Control = shell.get_node("%Menu")
	var safe: Control = shell.get_node("%SafeArea")
	var page: Control = shell._page_backdrop
	_check(_inside(menu.get_global_rect(), safe.get_global_rect(), 2.0), tag + " 菜单在安全区内")
	_check(_inside(page.get_global_rect(), safe.get_global_rect(), 2.0), tag + " 玻璃卡片在安全区内")
	_check(_inside(menu.get_global_rect(), page.get_global_rect(), 2.0), tag + " 菜单在玻璃卡片内")
	var footer: Control = shell.get_node("SafeArea/Footer")
	_check(not _overlap(footer.get_global_rect(), page.get_global_rect()), tag + " 页脚不压菜单卡片")
	_check_title_background(shell, size, tag)

	var buttons: Array[Button] = []
	_collect_menu_buttons(menu, buttons)
	var short_buttons := 0
	for button: Button in buttons:
		if button.size.y < 80.0:
			short_buttons += 1
		_check(_inside(button.get_global_rect(), page.get_global_rect(), 2.0), tag + " 按钮在卡片内：" + button.text)
		_check_button_text(button, tag)
	var expected_buttons := 5 if GameState.has_session() else 4
	_check(buttons.size() == expected_buttons, tag + " 标题页入口 %d（实际 %d）" % [expected_buttons, buttons.size()])
	_check(short_buttons == 0, tag + " 按钮触控高度 ≥ 80")
	var start_button := menu.get_node_or_null("StartGame") as Button
	_check(start_button != null and start_button.theme_type_variation == &"PrimaryButton",
		tag + " 开始按钮使用主题主按钮")
	await _save(vp, "title_%dx%d.png" % [size.x, size.y])
	_check_edge_luma(vp, tag)
	vp.queue_free()
	await get_tree().process_frame


func _capture_new_record(size: Vector2i) -> void:
	var vp := _viewport(size)
	var shell: Control = load("res://touch_shell.tscn").instantiate()
	vp.add_child(shell)
	await _frames(3)
	shell._open_new_record()
	await _frames(3)
	var tag := "新建记录 " + _size_label(size)
	var page: Control = shell._new_record
	var safe: Control = shell._safe_area
	var card: Control = shell._page_backdrop
	var heading := page.get_node("Heading") as Label
	var line := page.get_node("PlayerName") as LineEdit
	var start := page.get_node("StartRecord") as Button
	var back := page.get_node("Back") as Button
	var status := page.get_node("RecordStatus") as Label
	_check_shell_page(page, card, safe, tag)
	_check(_inside(heading.get_global_rect(), page.get_global_rect(), 2.0), tag + " 标题在页面内")
	_check(_inside(line.get_global_rect(), page.get_global_rect(), 2.0), tag + " 输入框在页面内")
	_check(_inside(start.get_global_rect(), page.get_global_rect(), 2.0), tag + " 开始按钮在页面内")
	_check(_inside(back.get_global_rect(), page.get_global_rect(), 2.0), tag + " 返回按钮在页面内")
	_check(_inside(status.get_global_rect(), page.get_global_rect(), 2.0), tag + " 状态文字在页面内")
	_check(!_overlap(heading.get_global_rect(), line.get_global_rect()), tag + " 标题不压输入框")
	_check(!_overlap(line.get_global_rect(), start.get_global_rect()), tag + " 输入框不压开始按钮")
	_check(!_overlap(start.get_global_rect(), back.get_global_rect()), tag + " 开始/返回按钮不重叠")
	_check_button_text(start, tag)
	_check_button_text(back, tag)
	_check_title_background(shell, size, tag)
	await _save(vp, "new_record_%dx%d.png" % [size.x, size.y])
	_check_edge_luma(vp, tag)
	if size.x == 2032:
		await _check_shell_cutout(shell, page, "新建记录")
	vp.queue_free()
	await get_tree().process_frame


func _capture_save(size: Vector2i) -> void:
	var vp := _viewport(size)
	var shell: Control = load("res://touch_shell.tscn").instantiate()
	vp.add_child(shell)
	await _frames(3)
	shell._open_saves()
	await _frames(3)
	var tag := "存档 " + _size_label(size)
	var page: Control = shell._save_slots
	var safe: Control = shell._safe_area
	var card: Control = shell._page_backdrop
	var heading := page.get_node("Heading") as Label
	var back := page.get_node("Back") as Button
	var status: Label = page._status as Label
	# 让第一行带上超长摘要，验证 21:9 和常规比例下都是省略而不是压住按钮。
	page._summaries[0].text = LONG_SAVE_NAME
	await _frames(1)
	shell._sync_page_backdrop()
	await _frames(1)
	_check_shell_page(page, card, safe, tag)
	_check(_inside(heading.get_global_rect(), page.get_global_rect(), 2.0), tag + " 标题在页面内")
	_check(_inside(back.get_global_rect(), page.get_global_rect(), 2.0), tag + " 返回按钮在页面内")
	_check(_inside(status.get_global_rect(), page.get_global_rect(), 2.0), tag + " 状态文字在页面内")
	var rows: Array = page._rows.get_children()
	for i in rows.size():
		var row: Control = rows[i]
		_check(_inside(row.get_global_rect(), page.get_global_rect(), 2.0), tag + " 第 %d 行在页面内" % i)
		for child in row.get_children():
			_check(_inside(child.get_global_rect(), row.get_global_rect(), 2.0),
				tag + " 第 %d 行控件不越行" % i)
	var summary: Label = page._summaries[0]
	_check(summary.size.x <= 676.0, tag + " 超长摘要宽 ≤ 675（%.1f）" % summary.size.x)
	_check(summary.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING, tag + " 摘要启用截断")
	for i in mini(page._summaries.size(), page._loads.size()):
		_check(not _overlap(page._summaries[i].get_global_rect(), page._loads[i].get_global_rect(), 2.0),
			tag + " 第 %d 行摘要不压读取按钮" % i)
	_check(!_overlap(back.get_global_rect(), rows[rows.size() - 1].get_global_rect()), tag + " 返回不压存档行")
	for button: Button in page._loads + page._saves:
		_check_button_text(button, tag)
	_check_title_background(shell, size, tag)
	await _save(vp, "saves_%dx%d.png" % [size.x, size.y])
	_check_edge_luma(vp, tag)
	if size.x == 2032:
		await _check_shell_cutout(shell, page, "存档")
	vp.queue_free()
	await get_tree().process_frame


func _capture_vn(size: Vector2i) -> void:
	var vp := _viewport(size)
	var vn: Control = load("res://game/vn_screen.gd").new()
	vn.size = Vector2(size)
	vp.add_child(vn)
	await _frames(2)
	vn.load_scene("prologue", 0)
	# 序章首图是 0.94:1 的角色拼图；换成同场景的 4:3 卧室背景，
	# 让 VN 也覆盖“4:3 原画区域等比居中”的验收面。
	vn._stage.show_asset("01_bg", "BG_motoheya_m")
	vn._reveal()
	await _frames(2)
	var tag := "VN " + _size_label(size)
	var safe := _safe_rect(vn, vn._margins.insets)
	var art: Rect2 = vn._stage.layout().get("texture_rect", Rect2())
	_check_art(art, size, tag)
	_check_stage_fill(vn._stage, size, tag)
	var panel: Rect2 = vn._panel.get_global_rect()
	_check(_inside(panel, safe, 2.0), tag + " 对话区在安全区内")
	_check(vn._stage.mouse_filter == Control.MOUSE_FILTER_IGNORE, tag + " VN 背景舞台不拦截点击")
	_check(vn._panel.size.x <= 1760.5, tag + " 对话区宽 ≤ 1760（%.1f）" % vn._panel.size.x)
	_check(panel.size.y <= 240.0, tag + " 短对白使用紧凑布局")
	_check(absf(panel.get_center().x - size.x * 0.5) <= 1.5, tag + " 对话区水平居中")
	_check(_inside(vn._text_label.get_global_rect(), panel, 4.0), tag + " 台词在玻璃底内")
	_check(_inside(vn._name_label.get_global_rect(), panel, 4.0), tag + " 说话人在玻璃底内")
	if vn._face.visible:
		_check(_inside(vn._face.get_global_rect(), panel, 4.0), tag + " 头像在玻璃底内")
	_check(_inside(vn._top.get_global_rect(), safe, 2.0), tag + " 顶栏在安全区内")
	_check(!_overlap(vn._top.get_global_rect(), panel), tag + " 顶栏不压对话区")
	_check(not vn._chii_button.visible, tag + " 首幕隐藏「和唧对话」入口")
	await _save(vp, "vn_%dx%d.png" % [size.x, size.y])
	_check_edge_luma(vp, tag)
	vn._show_say({"text": "第一行正文。\n第二行正文。\n第三行正文。\n第四行正文。"})
	vn._reveal()
	await _frames(2)
	var long_panel: Rect2 = vn._panel.get_global_rect()
	_check(long_panel.size.y > panel.size.y, tag + " 长对白有足够高度")
	_check(_inside(vn._text_label.get_global_rect(), long_panel, 2.0), tag + " 长对白文字在面板内")
	_check(absf(long_panel.end.y - panel.end.y) < 1.0, tag + " 对话面板底边保持稳定")

	# 到原始 R 键教学节点后入口才出现；后续暂停/履历/结局用此状态。
	vn.load_scene("prologue", 272)
	vn._stage.show_asset("01_bg", "BG_motoheya_m")
	vn._reveal()
	await _frames(2)
	_check(vn._chii_button.visible, tag + " 教学节点显示「和唧对话」入口")
	_check(_inside(vn._chii_button.get_global_rect(), safe, 2.0), tag + " 唧按钮在安全区内")
	_check(!_overlap(vn._chii_button.get_global_rect(), vn._panel.get_global_rect()), tag + " 唧按钮不压对话区")
	_check(!_overlap(vn._chii_button.get_global_rect(), vn._top.get_global_rect()), tag + " 唧按钮不压顶栏")

	# 暂停菜单的操作由共享组件构建，按可见按钮检查实际布局。
	vn._toggle_pause()
	await _frames(2)
	var pause_tag := "暂停 " + _size_label(size)
	var pause_overlay: ColorRect = vn._pause_overlay
	_check(pause_overlay.size.x >= size.x - 1.0 and pause_overlay.size.y >= size.y - 1.0,
		pause_tag + " 遮罩满宽")
	var cards := pause_overlay.find_children("*", "PanelContainer", true, false).filter(
		func(card: Control) -> bool: return card.is_visible_in_tree())
	_check(cards.size() == 1, pause_tag + " 显示一张菜单卡片")
	if cards.size() != 1:
		vp.queue_free()
		return
	var pause_card := cards[0] as Control
	_check(_inside(pause_card.get_global_rect(), safe, 2.0), pause_tag + " 卡片在安全区内")
	var pause_buttons: Array[Button] = []
	_collect_menu_buttons(pause_card, pause_buttons)
	var captions: Array[String] = []
	var controls: Array[Control] = []
	for button: Button in pause_buttons:
		captions.append(button.text)
		controls.append(button)
		_check_button_text(button, pause_tag)
	var expected := ["继续", "写入自动存档", "手动存档", "字号：标准", "返回标题"]
	for caption in expected:
		_check(captions.has(caption), pause_tag + " 存在操作：" + caption)
	_check(captions.size() == expected.size(), pause_tag + " 对白菜单展示当前可用的操作")
	var labels := pause_card.find_children("*", "Label", true, false)
	for label: Label in labels:
		if label.is_visible_in_tree():
			controls.append(label)
	_check(controls.size() >= pause_buttons.size() + 2, pause_tag + " 标题和状态均可见")
	for i in controls.size():
		var rect := controls[i].get_global_rect()
		_check(_inside(rect, pause_card.get_global_rect(), 2.0), pause_tag + " 内容在卡片内")
		for j in range(i):
			_check(!_overlap(rect, controls[j].get_global_rect()), pause_tag + " 文字与操作互不重叠")
	await _save(vp, "pause_%dx%d.png" % [size.x, size.y])
	vn._pause_continue()

	# 履历：内容宽 ≤1500，标题/关闭不互相覆盖。
	vn._history.clear()
	for i in HISTORY_LINES.size():
		vn._history.append({"speaker": "唧", "text": HISTORY_LINES[i]})
	vn._open_history()
	vn._layout()
	await _frames(2)
	var history_tag := "履历 " + _size_label(size)
	var history_overlay: ColorRect = vn._history_overlay
	_check(history_overlay.size.x >= size.x - 1.0 and history_overlay.size.y >= size.y - 1.0,
		history_tag + " 遮罩满宽")
	var frame: MarginContainer = vn._history_frame as MarginContainer
	var history_card: Control = frame.get_child(0) as Control
	var history_column: Control = history_card.get_child(0) as Control
	var history_header: Control = history_column.get_child(0) as Control
	var history_title: Label = history_header.get_child(0) as Label
	var history_close: Button = history_header.get_child(1) as Button
	var scroll: ScrollContainer = history_column.get_child(1) as ScrollContainer
	var history_width: float = frame.size.x \
		- float(frame.get_theme_constant("margin_left")) \
		- float(frame.get_theme_constant("margin_right"))
	_check(history_width <= HISTORY_MAX_WIDTH + 0.5, history_tag + " 内容宽 ≤1500（%.1f）" % history_width)
	_check(_inside(history_card.get_global_rect(), history_overlay.get_global_rect(), 2.0), history_tag + " 卡片在遮罩内")
	_check(_inside(history_title.get_global_rect(), history_card.get_global_rect(), 2.0), history_tag + " 标题在卡片内")
	_check(_inside(history_close.get_global_rect(), history_card.get_global_rect(), 2.0), history_tag + " 关闭在卡片内")
	_check(!_overlap(history_title.get_global_rect(), history_close.get_global_rect()), history_tag + " 标题不压关闭")
	_check(_inside(scroll.get_global_rect(), history_card.get_global_rect(), 2.0), history_tag + " 列表在卡片内")
	for child in vn._history_list.get_children():
		if child is Label:
			var label: Label = child
			_check(label.size.x <= HISTORY_MAX_WIDTH + 0.5, history_tag + " 单行宽 ≤1500")
			_check(label.get_line_count() >= 2, history_tag + " 长句自动换行")
	_check_button_text(history_close, history_tag)
	await _save(vp, "history_%dx%d.png" % [size.x, size.y])
	vn._close_history()

	# 结局：长文本在卡片内换行，不越安全区、不压按钮。
	# 纯渲染用例不写存档；清掉可能从自动存档恢复的内存会话。
	GameState._progress = {}
	vn.show_flow_end("尾声 7", LONG_END, OK, "166_end7")
	await _frames(2)
	var end_tag := "结局 " + _size_label(size)
	var end_overlay: ColorRect = vn._end_overlay
	_check(end_overlay.size.x >= size.x - 1.0 and end_overlay.size.y >= size.y - 1.0,
		end_tag + " 遮罩满宽")
	var end_card: Control = end_overlay.get_child(0).get_child(0) as Control
	var end_box: Control = end_card.get_child(0) as Control
	var end_title: Label = end_box.get_child(0) as Label
	var end_body: Label = end_box.get_child(1) as Label
	var end_back := end_box.find_child("ReturnToTitle", true, false) as Button
	var end_preview := end_box.find_child("ViewCurrentEnding", true, false) as Button
	_check(end_preview.is_visible_in_tree() and _inside(end_preview.get_global_rect(), end_card.get_global_rect(), 2.0),
		end_tag + " 查看本次结局按钮在卡片内")
	_check(not _overlap(end_back.get_global_rect(), end_preview.get_global_rect()),
		end_tag + " 查看和返回按钮互不遮挡")
	_check_button_text(end_preview, end_tag)
	_check(_inside(end_card.get_global_rect(), safe, 2.0), end_tag + " 卡片在安全区内")
	_check(_inside(end_title.get_global_rect(), end_card.get_global_rect(), 2.0), end_tag + " 标题在卡片内")
	_check(_inside(end_body.get_global_rect(), end_card.get_global_rect(), 2.0), end_tag + " 正文在卡片内")
	_check(_inside(end_back.get_global_rect(), end_card.get_global_rect(), 2.0), end_tag + " 按钮在卡片内")
	_check(!_overlap(end_title.get_global_rect(), end_body.get_global_rect()), end_tag + " 标题不压正文")
	_check(!_overlap(end_body.get_global_rect(), end_back.get_global_rect()), end_tag + " 正文不压按钮")
	_check(end_body.size.x <= 1120.5, end_tag + " 正文行宽 ≤1120（%.1f）" % end_body.size.x)
	_check(end_body.get_line_count() >= 2, end_tag + " 长正文自动换行")
	_check_button_text(end_back, end_tag)
	await _save(vp, "ending_%dx%d.png" % [size.x, size.y])

	if size.x == 2032:
		await _check_game_cutout(vn, "VN")
	vp.queue_free()
	await get_tree().process_frame


func _capture_day_card(size: Vector2i) -> void:
	var vp := _viewport(size)
	var vn: Control = load("res://game/vn_screen.gd").new()
	vn.size = Vector2(size)
	vp.add_child(vn)
	await _frames(2)
	vn.load_scene("prologue", 0)
	vn._stage.show_asset("01_bg", "BG_motoheya_m")
	vn.show_day_card(7, 0)
	await _frames(4)
	var tag := "日期卡 " + _size_label(size)
	var safe := _safe_rect(vn, vn._margins.insets)
	var card: Control = vn._day_card
	var period := card.find_child("Period", true, false) as Label
	_check(card.visible, tag + " 日期卡可见")
	_check(vn._day_card_title.text == "第 7 天", tag + " 日期文字为第 7 天（%s）" % vn._day_card_title.text)
	_check(_inside(vn._day_card_title.get_global_rect(), safe, 2.0), tag + " 日期文字在安全区内")
	_check(period != null and not period.text.is_empty()
		and _inside(period.get_global_rect(), safe, 2.0), tag + " 时段文字在安全区内")
	_check(card.mouse_filter == Control.MOUSE_FILTER_STOP, tag + " 日期卡拦截点击")
	_check(vn._panel.modulate.a == 0.0 and vn._top.modulate.a == 0.0,
		tag + " 对话区与顶栏在日期卡期间淡出")
	# 截图要稳定的一帧：把淡入直接走完，不让渲染耗时决定卡片透明度。
	if vn._day_card_tween != null and vn._day_card_tween.is_valid():
		vn._day_card_tween.kill()
	card.modulate.a = 1.0
	await _save(vp, "day_card_%dx%d.png" % [size.x, size.y])
	_check_edge_luma(vp, tag)
	if size.x == 2032:
		await _check_game_cutout(vn, "日期卡")
	vp.queue_free()
	await get_tree().process_frame


func _capture_map(size: Vector2i) -> void:
	var vp := _viewport(size)
	var map: Control = load("res://game/map_screen.gd").new()
	map.size = Vector2(size)
	vp.add_child(map)
	await _frames(2)
	map.show_map("day1")
	await _frames(2)
	var tag := "地图 " + _size_label(size)
	var art: Rect2 = map._stage.layout().get("texture_rect", Rect2())
	_check_art(art, size, tag)
	_check_stage_fill(map._stage, size, tag)
	var safe := _safe_rect(map, map._margins.insets)
	var title: Label = map._title as Label
	var menu: Button = map.get_node("MenuButton") as Button
	var toast_panel: Panel = map._toast_panel as Panel
	var toast: Label = map._toast as Label
	_check(_inside(title.get_global_rect(), safe, 2.0), tag + " 标题在安全区内")
	_check(_inside(menu.get_global_rect(), safe, 2.0), tag + " 菜单在安全区内")
	_check(!_overlap(title.get_global_rect(), menu.get_global_rect()), tag + " 标题不压菜单")
	_check(title.position.x >= art.position.x - 1.0, tag + " 标题贴近 4:3 画面左缘")
	_check(menu.position.x + menu.size.x <= art.end.x + 1.0, tag + " 菜单贴近 4:3 画面右缘")
	_check(_inside(toast_panel.get_global_rect(), safe, 2.0), tag + " 提示玻璃底在安全区内")
	_check(_inside(toast.get_global_rect(), toast_panel.get_global_rect(), 4.0), tag + " 提示文字在玻璃底内")
	for i in range(map._buttons.size()):
		var button: Button = map._buttons[i]
		_check(_inside(button.get_global_rect(), safe, 2.0), tag + " 地点按钮在安全区内：" + button.text)
		_check(button.position.x >= art.position.x and button.position.x + button.size.x <= art.end.x,
			tag + " 地点按钮在 4:3 画面内：" + button.text)
		_check(!_overlap(toast_panel.get_global_rect(), button.get_global_rect()), tag + " 提示不压地点按钮")
		_check_button_text(button, tag)
		var text_width := _button_text_width(button)
		_check(text_width <= button.size.x - 32.0,
			tag + " 地点文字实际宽度放得进气泡：%s（%.1f/%.1f）" % [button.text, text_width, button.size.x])
		_check(button.size.y >= 92.0, tag + " 地点气泡保持最小触控高度：" + button.text)
		var current_rect: Rect2 = button.get_global_rect()
		for j in range(i):
			var previous: Button = map._buttons[j]
			var previous_rect: Rect2 = previous.get_global_rect()
			_check(!_overlap(current_rect, previous_rect),
				tag + " 地点按钮互不重叠：%s / %s" % [previous.text, button.text])
			var vertical_overlap := current_rect.position.y < previous_rect.end.y \
				and previous_rect.position.y < current_rect.end.y
			if vertical_overlap:
				var horizontal_gap := maxf(current_rect.position.x - previous_rect.end.x,
					previous_rect.position.x - current_rect.end.x)
				_check(horizontal_gap >= 8.0,
					tag + " 同一排地点按钮至少留 8px：%s / %s" % [previous.text, button.text])
	var locations: Array = map._data.get("locations", [])
	for i in mini(locations.size(), map._buttons.size()):
		var location: Dictionary = locations[i]
		var anchor: Variant = location.get("anchor")
		if not (anchor is Array and anchor.size() == 2):
			continue
		var ax := float(anchor[0])
		var ay := float(anchor[1])
		var button: Button = map._buttons[i]
		var rect: Rect2 = button.get_global_rect()
		var anchor_point := art.position + Vector2(ax, ay) * art.size
		var center := rect.get_center()
		_check(ax >= 0.0 and ax <= 1.0 and ay >= 0.0 and ay <= 1.0,
			tag + " 建筑锚点在 4:3 画面内：" + button.text)
		_check(absf(center.x - anchor_point.x) <= 2.0,
			tag + " 地点气泡水平对齐建筑锚点：" + button.text)
		if str(location.get("side", "")) == "center":
			_check(absf(center.y - anchor_point.y) <= 2.0,
				tag + " 地点气泡垂直对齐建筑锚点：" + button.text)
	_check(toast.text.length() > 0, tag + " 提示文字非空")
	await _save(vp, "map_%dx%d.png" % [size.x, size.y])
	_check_edge_luma(vp, tag)
	if size.x == 2032:
		await _check_game_cutout(map, "地图")
	vp.queue_free()
	await get_tree().process_frame


func _capture_day_actions(size: Vector2i) -> void:
	var vp := _viewport(size)
	var previous := GameState.snapshot()
	GameState._progress = {}
	var game: Control = load("res://game/game.tscn").instantiate()
	vp.add_child(game)
	await _frames(2)
	var position := _day07_actions_checkpoint()
	var tag := "主线行动地图大字 " + _size_label(size)
	_check(not position.is_empty(), tag + " 有真实四地点节点")
	if not position.is_empty():
		game._vn._reading_large = true
		game._start_day_flow("day07", position)
		await _frames(2)
		var vn: Control = game._vn
		var map: Control = vn._action_map
		vn._margins.insets = Vector4(SAFE_LEFT, 30, 0, 35)
		vn._layout()
		await _frames(2)
		var safe := _safe_rect(vn, vn._margins.insets)
		var heading: Rect2 = map._heading.get_global_rect()
		var board: Rect2 = map._board.get_global_rect()
		var buttons: Array = map.choice_buttons()
		_check(map._schedule.text.contains("第 7 天") and _inside(heading, safe, 2.0)
			and _inside(map._schedule.get_global_rect(), safe, 2.0),
			tag + " 日期和时段标题位于安全区")
		_check(map.visible and buttons.size() == 5 and not vn._panel.visible, tag + " 显示四个地点和结束时段")
		_check(_inside(board, safe, 2.0) and not _overlap(board, map._menu.get_global_rect()),
			tag + " 地图板位于安全区，菜单独立")
		var texture: Texture2D = map._art.texture
		_check(texture != null and absf(board.size.aspect() - texture.get_size().aspect()) < 0.005,
			tag + " 底图保持原始宽高比")
		var history: Rect2 = map._history.get_global_rect()
		_check(_inside(history, safe, 2.0) and not _overlap(history, map._menu.get_global_rect())
			and not _overlap(history, heading) and not _overlap(history, board), tag + " 履历入口不遮挡地图或菜单")
		for i in buttons.size():
			var button: Button = buttons[i]
			var rect := button.get_global_rect()
			_check(_inside(rect, safe, 2.0) and not _overlap(rect, heading),
				tag + " 卡片在标题下方且不越安全区：" + button.text)
			_check(button.size.y >= 84 and button.get_theme_font_size("font_size") >= 42,
				tag + " 卡片保持触控高度及大字号：" + button.text)
			var location := str(button.get_meta("location_id", ""))
			if map._anchors.has(location):
				var pin: Vector2 = map._pins.get(button, Vector2.INF)
				var expected: Vector2 = map._art.size * map._anchors[location]
				_check(_inside(rect, board, 2.0) and pin.is_equal_approx(expected),
					tag + " 地点标记沿用同一张底图的建筑锚点：" + button.text)
			elif button.has_meta("flow_point"):
				_check(not map._pins.has(button) and not _overlap(rect, board),
					tag + " 无锚点地点仍可选，且不在底图上误标：" + button.text)
			else:
				_check(not _overlap(rect, board), tag + " 跳过独立于地图地点")
			for prior_index in i:
				_check(not _overlap(rect, buttons[prior_index].get_global_rect()), tag + " 触控按钮不重叠")
			_check_button_text(button, tag)
	await _save(vp, "day_actions_large_%dx%d.png" % [size.x, size.y])
	GameState._progress = previous
	vp.queue_free()
	await get_tree().process_frame


func _day07_actions_checkpoint() -> Dictionary:
	var flow: Dictionary = SceneData.scene("vm_day07_flow").get("flow", {})
	var blocks: Array = flow.get("blocks", [])
	for block in blocks.size():
		var ops: Array = blocks[block].get("ops", [])
		for op in ops.size():
			var record: Dictionary = ops[op]
			if record.get("op") == "view_map" and record.get("points", []).size() == 4:
				return {"block": block, "op": op, "period": 1}
	return {}


func _capture_minigame(size: Vector2i) -> void:
	var vp := _viewport(size)
	var game: Control = load("res://game/minigame_screen.gd").new()
	game.size = Vector2(size)
	vp.add_child(game)
	await _frames(2)
	game.start_game("morning_exercise", 13, 5)
	await _frames(2)
	var tag := "小游戏 " + _size_label(size)
	var art: Rect2 = game._stage.layout().get("texture_rect", Rect2())
	# 小游戏底图是 GBA 的 240×160（3:2），按原生比例居中，不强行拉成 4:3。
	_check_art(art, size, tag, 1.5, "原始 3:2")
	_check_stage_fill(game._stage, size, tag)
	var safe := _safe_rect(game, game._margins.insets)
	var hud: Rect2 = game._hud.get_global_rect()
	_check(_inside(hud, safe, 2.0), tag + " HUD 在安全区内")
	_check(game._hud.size.x <= art.size.x + 0.5, tag + " HUD 不超出 3:2 画面")
	_check(_inside(game._menu_button.get_global_rect(), hud, 2.0), tag + " 菜单键在 HUD 内")
	_check(!_overlap(game._menu_button.get_global_rect(), _text_rect(game._score_label)), tag + " 菜单键不遮挡分数")
	for label in [game._title_label, game._round_label, game._score_label]:
		_check(_inside(_text_rect(label), hud, 3.0), tag + " HUD 文字在玻璃底内")
	_check(_inside(game._hint_label.get_global_rect(), safe, 2.0), tag + " 提示在安全区内")
	_check(!_overlap(game._hint_label.get_global_rect(), hud), tag + " 提示不压 HUD")
	var first_note: Rect2 = game._notes[0].get_global_rect()
	_check(!_overlap(game._hint_label.get_global_rect(), first_note), tag + " 提示不压音符格")
	for i in game._notes.size():
		var note: Control = game._notes[i]
		_check(_inside(note.get_global_rect(), safe, 2.0), tag + " 音符格在安全区内")
		_check(!_overlap(note.get_global_rect(), hud), tag + " 音符格不压 HUD")
		_check(!_overlap(note.get_global_rect(), game._sprite.get_global_rect()), tag + " 音符格不压角色")
	var checked: Array[Button] = []
	for button: Button in game._buttons:
		if not button.visible:
			continue
		_check(_inside(button.get_global_rect(), safe, 2.0), tag + " 动作键在安全区内：" + button.text)
		for previous: Button in checked:
			_check(not button.get_global_rect().intersects(previous.get_global_rect()), tag + " 动作键点击区域互不重叠")
		checked.append(button)
		_check(!_overlap(button.get_global_rect(), hud), tag + " 动作键不压 HUD")
		_check(!_overlap(button.get_global_rect(), first_note), tag + " 动作键不压音符格")
		_check_button_text(button, tag)
	_check(_inside(game._sprite.get_global_rect(), safe, 2.0), tag + " 角色在安全区内")
	await _save(vp, "minigame_%dx%d.png" % [size.x, size.y])
	_check_edge_luma(vp, tag)
	for _i in 8:
		game._engine.advance(game._engine.beat_duration())
	await _frames(2)
	var timer: Rect2 = game._timer_track.get_global_rect()
	_check(game._timer_track.visible and _inside(timer, safe, 2.0), tag + " 准备倒计时显示在安全区")
	_check(!_overlap(timer, first_note) and !_overlap(timer, game._hint_label.get_global_rect()), tag + " 倒计时不遮挡提示或拍格")
	game._engine.advance(MinigameEngine.READY_SECONDS)
	await _frames(2)
	await _save(vp, "minigame_input_%dx%d.png" % [size.x, size.y])
	if size.x == 2032:
		await _check_game_cutout(game, "小游戏")
	var engine: MinigameEngine = game._engine
	for round_index in engine.round_count:
		if round_index == 1:
			engine.next_round()
			for beat in engine.beats_in_round:
				engine.advance(engine.beat_duration())
			engine.advance(MinigameEngine.READY_SECONDS)
		for beat in engine.beats_in_round:
			if beat == 5:
				engine.advance(engine.beat_duration())
			else:
				engine.submit(-1 if beat == 7 else engine.current_expected())
	await _frames(2)
	_check(game._result.is_visible_in_tree() and game._result_legend.text.contains("按错 2")
		and game._result_legend.text.contains("超时 2"), tag + " 实际输入和超时结果分列")
	for button: Button in [game._result_practice_button, game._retry_button, game._continue_button]:
		_check(_inside(button.get_global_rect(), safe, 2.0), tag + " 结算操作在安全区")
		_check_button_text(button, tag)
	await _save(vp, "minigame_result_%dx%d.png" % [size.x, size.y])
	game._result_practice_button.pressed.emit()
	await _frames(2)
	_check(game._practicing and engine.beats_in_round == 4 and not game._buttons[2].visible,
		tag + " 从结算进入双动作四拍练习")
	_check(_inside(game._practice_button.get_global_rect(), safe, 2.0), tag + " 练习返回按钮在安全区")
	_check_button_text(game._practice_button, tag)
	await _save(vp, "minigame_practice_%dx%d.png" % [size.x, size.y])
	vp.queue_free()
	await get_tree().process_frame


func _check_shell_page(page: Control, card: Control, safe: Control, tag: String) -> void:
	_check(_inside(page.get_global_rect(), safe.get_global_rect(), 2.0), tag + " 页面在安全区内")
	_check(_inside(card.get_global_rect(), safe.get_global_rect(), 2.0), tag + " 玻璃卡片在安全区内")
	_check(_inside(page.get_global_rect(), card.get_global_rect(), 2.0), tag + " 页面在玻璃卡片内")


func _check_shell_cutout(shell: Control, page: Control, label: String) -> void:
	var saved_left: float = shell._safe_area.offset_left
	shell._safe_area.offset_left = SAFE_LEFT
	shell._sync_page_backdrop()
	await _frames(2)
	var safe: Rect2 = shell._safe_area.get_global_rect()
	var rect: Rect2 = page.get_global_rect()
	_check(rect.position.x >= safe.position.x - 1.0 and rect.end.x <= safe.end.x + 1.0,
		"%s 模拟左侧 %dpx 刘海后仍在安全区内" % [label, int(SAFE_LEFT)])
	shell._safe_area.offset_left = saved_left
	shell._sync_page_backdrop()
	await _frames(1)


func _check_game_cutout(screen: Control, label: String) -> void:
	var saved: Vector4 = screen._margins.insets
	screen._margins.insets = Vector4(SAFE_LEFT, 0, 0, 0)
	screen._layout()
	await _frames(1)
	var safe := _safe_rect(screen, screen._margins.insets)
	var buttons: Variant = screen.get("_buttons")
	var button_list: Array = buttons if buttons is Array else []
	for button: Button in button_list:
			if not button.visible:
				continue
			_check(button.get_global_rect().position.x >= safe.position.x - 1.0,
				"%s 模拟左侧 %dpx 刘海后按钮不越安全区" % [label, int(SAFE_LEFT)])
	if screen.has_method("show_map"):
		_check(screen._title.get_global_rect().position.x >= safe.position.x - 1.0,
			"%s 模拟刘海后标题不越安全区" % label)
		_check(screen._toast_panel.get_global_rect().position.x >= safe.position.x - 1.0,
			"%s 模拟刘海后提示不越安全区" % label)
	elif screen.has_method("start_game"):
		_check(screen._hud.get_global_rect().position.x >= safe.position.x - 1.0,
			"%s 模拟刘海后 HUD 不越安全区" % label)
	else:
		_check(screen._panel.get_global_rect().position.x >= safe.position.x - 1.0,
			"%s 模拟刘海后对话区不越安全区" % label)
		_check(screen._top.get_global_rect().position.x >= safe.position.x - 1.0,
			"%s 模拟刘海后顶栏不越安全区" % label)
	screen._margins.insets = saved
	screen._layout()
	await _frames(1)


func _check_title_background(shell: Control, size: Vector2i, tag: String) -> void:
	var bg := shell.get_node_or_null("TitleAtmosphere/TitleBackground") as TextureRect
	_check(bg != null, tag + " 标题背景存在")
	if bg == null:
		return
	_check(bg.size.x >= size.x - 1.0 and bg.size.y >= size.y - 1.0, tag + " 标题背景满宽")
	_check(bg.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_COVERED, tag + " 标题背景覆盖模式")
	var atlas := bg.texture as AtlasTexture
	_check(atlas != null, tag + " 标题背景已裁掉 ROM 黑边")
	if atlas != null:
		_check(atlas.region.position.x >= float(atlas.atlas.get_width()) * 0.19,
			tag + " 标题背景左侧 20% 黑边已裁除")


func _check_stage_fill(stage: Control, size: Vector2i, tag: String) -> void:
	_check(stage.ambient_fill, tag + " 4:3 环境填充已开启")
	var backdrop: TextureRect = stage._backdrop
	_check(backdrop.visible and backdrop.texture != null, tag + " 环境填充纹理存在")
	_check(backdrop.size.x >= size.x - 1.0 and backdrop.size.y >= size.y - 1.0, tag + " 环境填充满宽")
	_check(backdrop.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_COVERED, tag + " 环境填充覆盖模式")
	_check(not bool(stage.layout().get("scrollable", false)), tag + " 宽屏下不误触发纵向滚动放大")


func _check_art(art: Rect2, size: Vector2i, tag: String, expected_ratio := 4.0 / 3.0,
		label := "4:3") -> void:
	_check(art.has_area(), tag + " " + label + " 画面存在")
	if not art.has_area():
		return
	var ratio := art.size.x / maxf(art.size.y, 1.0)
	_check(absf(ratio - expected_ratio) <= 0.01, tag + " %s 画面等比（%.3f）" % [label, ratio])
	_check(absf(art.get_center().x - size.x * 0.5) <= 1.0, tag + " " + label + " 画面水平居中")
	_check(art.position.y >= -1.0 and art.end.y <= size.y + 1.0, tag + " " + label + " 画面纵向在屏内")


func _button_text_width(button: Button) -> float:
	var font := button.get_theme_font("font")
	if font == null:
		return 0.0
	var font_size := button.get_theme_font_size("font_size")
	return font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


func _collect_menu_buttons(node: Node, out: Array[Button]) -> void:
	for child in node.get_children():
		if child is Button:
			if child.is_visible_in_tree():
				out.append(child as Button)
		else:
			_collect_menu_buttons(child, out)


func _check_button_text(button: Button, tag: String) -> void:
	var width := _button_text_width(button)
	if width <= 0.0:
		return
	_check(width <= button.size.x - 24.0, "%s 按钮文字不越界：%s（%.1f/%.1f）" % [
		tag, button.text, width, button.size.x,
	])


func _text_rect(label: Label) -> Rect2:
	var min_width := label.get_combined_minimum_size().x
	var x := label.global_position.x
	if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
		x += (label.size.x - min_width) * 0.5
	elif label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		x += label.size.x - min_width
	return Rect2(Vector2(x, label.global_position.y), Vector2(minf(min_width, label.size.x), label.size.y))


func _check_edge_luma(vp: SubViewport, tag: String) -> void:
	var image := vp.get_texture().get_image()
	var width := image.get_width()
	var height := image.get_height()
	if width <= 2 or height <= 2:
		_check(false, tag + " 截图尺寸有效")
		return
	var left := 0.0
	var right := 0.0
	var samples := 12
	for i in samples:
		var y := int((float(i) + 0.5) * float(height) / float(samples))
		left += _luma(image.get_pixel(1, y))
		right += _luma(image.get_pixel(width - 2, y))
	left /= float(samples)
	right /= float(samples)
	_check(left > 0.006 and right > 0.006, tag + " 屏幕两侧无纯黑边（%.3f/%.3f）" % [left, right])
	_check(minf(left, right) > maxf(left, right) * 0.18, tag + " 无单侧黑边（%.3f/%.3f）" % [left, right])


func _luma(color: Color) -> float:
	return (color.r + color.g + color.b) / 3.0


func _safe_rect(owner: Control, insets: Vector4) -> Rect2:
	return Rect2(
		insets.x, insets.y,
		maxf(0.0, owner.size.x - insets.x - insets.z),
		maxf(0.0, owner.size.y - insets.y - insets.w)
	)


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
	await _frames(3)
	# 子视口截图独立于桌面窗口重绘；遮挡窗口时也要提交当前帧。
	RenderingServer.force_draw(false)
	var image := vp.get_texture().get_image()
	var path := _output_dir.path_join(filename)
	var error := image.save_png(ProjectSettings.globalize_path(path))
	var written := error == OK and FileAccess.file_exists(path)
	_check(written, "输出 " + filename)
	if written:
		_saved_this_run[filename] = true


func _size_label(size: Vector2i) -> String:
	return "%dx%d" % [size.x, size.y]


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if ok:
		print("[ui-capture] PASS ", message)
	else:
		_failures += 1
		printerr("[ui-capture] FAIL ", message)
