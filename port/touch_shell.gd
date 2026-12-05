extends Control

const ANDROID_BACK_DUPLICATE_WINDOW_MS := 100
const SAVE_SLOTS := preload("res://save_slots.gd")
const ENDING_SCREEN := preload("res://game/ending_screen.gd")
const PREVIEW_ASSETS := [
	["01_bg", "BG_motoheya_m"],
	["02_cg", "030_grp15"],
	["02_cg", "092_grp77"],
	["02_prologue", "001_pro_grp01"],
	["02_end", "160_end1"],
	["03_c14", "c14_24"],
	["03_c14_anim", "g7_hideki_01"],
	["01_ui_screens", "ui_dress_bg"],
	["01_ui_rgba", "ui_dialog_header"],
	["06_minigame_rgba", "mg_frame_bg"],
	["04_chii_bust_rgba", "00_BU_motohuku_bust04"],
	["05_kao_rgba", "KAO_moto_aob_f00"],
]

var _next_system_back_ms := 0
var _preview_index := 0
var _page: Control
var _page_backdrop: Panel
var _ending_gallery: Control
var _mode_before_name := DisplayServer.WINDOW_MODE_WINDOWED
var _keyboard_lift := 0.0

@onready var _menu: Control = %Menu
@onready var _start_game: Button = %StartGame
@onready var _menu_grid: GridContainer = %MenuGrid
@onready var _resume_progress: Label = %ResumeProgress
@onready var _new_record_button: Button = %OpenNewRecord
@onready var _extras: Control = %Extras
@onready var _debug_tools: Control = %DebugTools
@onready var _display_info: Control = %DisplayInfo
@onready var _safe_area: Control = %SafeArea
@onready var _center: CenterContainer = %Center
@onready var _size_label: Label = %DisplaySize
@onready var _exit_prompt: Control = %ExitPrompt
@onready var _new_record: Control = %NewRecord
@onready var _player_name: LineEdit = %PlayerName
@onready var _start_record: Button = %StartRecord
@onready var _record_status: Label = %RecordStatus
@onready var _save_slots: VBoxContainer = %SaveSlots
@onready var _settings: Control = %Settings
@onready var _hd: Button = %PreferHD
@onready var _base: Button = %PreferBase
@onready var _settings_status: Label = %SettingsStatus
@onready var _preview: Control = %Preview
@onready var _gallery: Control = %CGallery
@onready var _sound_room: Control = %SoundRoom
@onready var _preview_stage: Variant = %Stage
@onready var _preview_info: Label = %PreviewInfo


func _ready() -> void:
	theme = UiStyle.theme()
	_page = _menu
	set_process(false)
	_safe_area.resized.connect(_update_display_info)
	_save_slots.connect("loaded", _enter_game)
	_save_slots.exit_requested.connect(_go_back)
	_gallery.back_requested.connect(_go_back)
	_sound_room.back_requested.connect(_go_back)
	_ending_gallery = ENDING_SCREEN.new()
	add_child(_ending_gallery)
	_ending_gallery.exit_requested.connect(_go_back)
	# 冷启动时把磁盘上的自动存档读回内存，否则重启后「继续游戏」会消失。
	if not GameState.has_session() and SaveSystem.has_slot(SaveSystem.AUTO_SLOT):
		GameState.restore_slot(SaveSystem.AUTO_SLOT)
	_refresh_start_button()
	_update_display_info()
	_install_title_art()
	_build_page_backdrop()
	resized.connect(_sync_page_backdrop)
	_sync_page_backdrop.call_deferred()


## 标题背景来自原版解包；渐变、光晕、字标与菜单卡片由移植层绘制。
func _install_title_art() -> void:
	var atmosphere := Control.new()
	atmosphere.name = "TitleAtmosphere"
	atmosphere.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	atmosphere.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(atmosphere)
	move_child(atmosphere, 1)

	var bg_texture := AssetResolver.load_texture("01_ui_screens", "title_stripe_bg")
	if bg_texture != null:
		# 原图左侧 20% 是纯黑占位（800×480 的前 160px）；裁掉后再铺满，避免假黑边。
		var title_texture: Texture2D = bg_texture
		var source_width := bg_texture.get_width()
		if source_width > 0:
			var atlas := AtlasTexture.new()
			atlas.atlas = bg_texture
			atlas.region = Rect2(source_width * 0.20, 0, source_width * 0.80, bg_texture.get_height())
			title_texture = atlas
		var bg := TextureRect.new()
		bg.name = "TitleBackground"
		bg.texture = title_texture
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		atmosphere.add_child(bg)

	var scrim := ColorRect.new()
	scrim.name = "TitleScrim"
	scrim.color = Color(0.035, 0.025, 0.055, 0.62)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	atmosphere.add_child(scrim)

	atmosphere.add_child(_vertical_gradient())
	atmosphere.add_child(_radial_glow(Color(0.95, 0.55, 0.68, 0.30), true))
	atmosphere.add_child(_radial_glow(Color(0.45, 0.72, 0.68, 0.22), false))

	var heading := _menu.get_node_or_null("Heading") as Label
	if heading != null:
		heading.visible = true
		heading.text = "人形电脑天使心"
		UiStyle.heading(heading, 62)
		heading.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.45))
		heading.add_theme_constant_override("shadow_offset_x", 3)
		heading.add_theme_constant_override("shadow_offset_y", 4)

	var kicker := Label.new()
	kicker.name = "Kicker"
	kicker.text = "C H O B I T S  ·  T O U C H"
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kicker.add_theme_font_size_override("font_size", 22)
	kicker.add_theme_color_override("font_color", UiStyle.with_alpha(UiStyle.GOLD_LIGHT, 0.90))
	_menu.add_child(kicker)
	_menu.move_child(kicker, 0)

	# 标题与主按钮之间加一条淡金细线，让首屏层级更清楚。
	var rule_row := HBoxContainer.new()
	rule_row.name = "TitleRule"
	rule_row.alignment = BoxContainer.ALIGNMENT_CENTER
	rule_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(240, 2)
	rule.color = UiStyle.with_alpha(UiStyle.GOLD, 0.42)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule_row.add_child(rule)
	_menu.add_child(rule_row)
	_menu.move_child(rule_row, 2)

	var footer := Label.new()
	footer.name = "Footer"
	footer.text = "GBA 剧情移植 · 非官方中文版"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_size_override("font_size", 22)
	footer.add_theme_color_override("font_color", UiStyle.with_alpha(UiStyle.MUTED, 0.60))
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_top = -56
	footer.offset_bottom = -18
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe_area.add_child(footer)


func _vertical_gradient() -> TextureRect:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.04, 0.025, 0.06, 0.10))
	gradient.set_color(1, Color(0.03, 0.02, 0.05, 0.88))
	gradient.add_point(0.55, Color(0.10, 0.05, 0.12, 0.38))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 8
	texture.height = 256
	texture.fill_from = Vector2(0, 0)
	texture.fill_to = Vector2(0, 1)
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _radial_glow(color: Color, top_right: bool) -> TextureRect:
	var gradient := Gradient.new()
	gradient.set_color(0, color)
	gradient.set_color(1, UiStyle.with_alpha(color, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 256
	texture.height = 256
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	var glow := TextureRect.new()
	glow.texture = texture
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if top_right:
		glow.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		glow.offset_left = -960
		glow.offset_top = -360
		glow.offset_right = 180
		glow.offset_bottom = 780
	else:
		glow.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		glow.offset_left = -320
		glow.offset_top = -760
		glow.offset_right = 820
		glow.offset_bottom = 380
	return glow


func _build_page_backdrop() -> void:
	_page_backdrop = Panel.new()
	_page_backdrop.name = "PageBackdrop"
	_page_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page_backdrop.add_theme_stylebox_override("panel", UiStyle.card_style(32))
	_safe_area.add_child(_page_backdrop)
	_safe_area.move_child(_page_backdrop, 0)


## 让玻璃卡片跟随当前页面的实际尺寸，兼容横屏、竖屏与安全区变化。
func _sync_page_backdrop() -> void:
	if _page_backdrop == null or _page == null or not _page.visible:
		return
	if _page == _ending_gallery:
		return
	var rect := _page.get_global_rect()
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var origin := _safe_area.global_position
	var start := rect.position - origin - Vector2(28, 24)
	var end := rect.position - origin + rect.size + Vector2(28, 24)
	start.x = maxf(start.x, 8.0)
	start.y = maxf(start.y, 8.0)
	end.x = minf(end.x, _safe_area.size.x - 8.0)
	end.y = minf(end.y, _safe_area.size.y - 8.0)
	_page_backdrop.position = start
	_page_backdrop.size = (end - start).max(Vector2.ZERO)


func _refresh_start_button() -> void:
	var has_record := GameState.has_session()
	_start_game.text = "继续游戏" if has_record else "开始游戏"
	_new_record_button.visible = has_record
	_menu_grid.columns = 2 if has_record else 3
	_resume_progress.visible = has_record
	if not has_record:
		return
	_resume_progress.text = SAVE_SLOTS.progress_label(GameState.snapshot())


func _start_or_continue() -> void:
	if GameState.has_session():
		_enter_game()
	else:
		_open_new_record()


func _enter_game() -> void:
	get_tree().change_scene_to_file("res://game/game.tscn")


func _process(_delta: float) -> void:
	if _page != _new_record:
		_set_keyboard_lift(0.0)
		return
	var keyboard_height := DisplayServer.virtual_keyboard_get_height()
	var scale_y := get_viewport().get_final_transform().get_scale().y
	if keyboard_height <= 0 or is_zero_approx(scale_y):
		_set_keyboard_lift(0.0)
		return
	# 键盘物理像素换算回画布坐标；只为「输入框自身」让出位置。
	# 旧实现按键盘高度整页硬抬，输入框本来就在键盘上方时也会把整张卡片顶到屏幕顶。
	var keyboard_top := get_viewport_rect().size.y - keyboard_height / scale_y
	var field := _player_name.get_global_rect()
	field.position.y += _keyboard_lift
	var safe_top := _safe_area.global_position.y + 8.0
	var wanted := field.end.y + 12.0 - keyboard_top
	var limit := maxf(0.0, field.position.y - safe_top)
	_set_keyboard_lift(clampf(wanted, 0.0, limit))


func _set_keyboard_lift(lift: float) -> void:
	if is_equal_approx(lift, _keyboard_lift):
		return
	_keyboard_lift = lift
	# 上下 offset 一起平移，CenterContainer 的高度不变，卡片整体上移 lift；
	# 只改底边会让卡片被压扁、并且只上移一半，看起来像被键盘顶飞。
	_center.offset_top = -lift
	_center.offset_bottom = -lift


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST or not is_node_ready():
		return
	if OS.has_feature("android"):
		# Android can deliver the same Back request through two Godot callbacks.
		var now_ms := Time.get_ticks_msec()
		if now_ms < _next_system_back_ms:
			return
		_next_system_back_ms = now_ms + ANDROID_BACK_DUPLICATE_WINDOW_MS
	_request_back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_request_back()


func _open_extras() -> void:
	_show_page(_extras)


func _open_debug_tools() -> void:
	_show_page(_debug_tools)


func _open_display_info() -> void:
	_show_page(_display_info)


func _open_archive() -> void:
	GameState.request_scene("script_archive")
	_enter_game()


func _open_new_record() -> void:
	_player_name.clear()
	_start_record.disabled = true
	_record_status.text = ""
	_start_record.text = "开始并覆盖自动存档" if SaveSystem.has_slot(SaveSystem.AUTO_SLOT) else "开始"
	_show_page(_new_record)
	# 桌面/掌机接键盘时直接可输入；安卓继续由点击输入框唤起 IME，避免横屏键盘提前弹出。
	if not OS.has_feature("android"):
		_player_name.grab_focus.call_deferred()


func _on_name_changed(new_name: String) -> void:
	_start_record.disabled = new_name.strip_edges().is_empty()


func _on_name_submitted(submitted_name: String) -> void:
	if not submitted_name.strip_edges().is_empty():
		_create_record()


func _create_record() -> void:
	var result := GameState.create_session(_player_name.text)
	if result == OK:
		# 新建记录页为了弹键盘切到了非全屏；直接换场景不会经过 _show_page，
		# 必须自己恢复，否则整局游戏都顶着系统状态条（顶部被吃掉一截）。
		_leave_name_entry_mode()
		# 让按钮的释放事件先结束，避免它跨场景被启动播放器当成“跳过”。
		call_deferred("_enter_game")
	else:
		_record_status.text = "新建记录失败。"


func _open_cgallery() -> void:
	_gallery.call("open")
	_show_page(_gallery)


func _open_sound_room() -> void:
	_sound_room.call("open")
	_show_page(_sound_room)


func _open_ending_gallery() -> void:
	_ending_gallery.open()
	_show_page(_ending_gallery)


func _open_saves() -> void:
	_save_slots.refresh()
	_show_page(_save_slots)


func _open_settings() -> void:
	_settings_status.text = ""
	_update_preference_buttons()
	_show_page(_settings)


func _open_preview() -> void:
	_refresh_preview()
	_show_page(_preview)


func _step_preview(direction: int) -> void:
	_preview_index = posmod(_preview_index + direction, PREVIEW_ASSETS.size())
	_refresh_preview()


func _refresh_preview() -> void:
	var item: Array = PREVIEW_ASSETS[_preview_index]
	var category: String = item[0]
	var id: String = item[1]
	if not _preview_stage.show_asset(category, id):
		_preview_info.text = "%s/%s · 资产缺失" % [category, id]
		return
	var texture: Texture2D = _preview_stage.texture
	var source := "高清重绘" if _preview_stage.layer == "hd" else "基础 4×（HD 缺失回退）"
	_preview_info.text = "%d/%d · %s/%s\n%s · %d×%d" % [
		_preview_index + 1, PREVIEW_ASSETS.size(), category, id, source,
		texture.get_width(), texture.get_height(),
	]


func _select_hd(use_hd: bool) -> void:
	var result := AssetResolver.save_preference(use_hd)
	_settings_status.text = "" if result == OK else "保存画质偏好失败。"
	_update_preference_buttons()
	if _preview.visible:
		_refresh_preview()


func _update_preference_buttons() -> void:
	_hd.set_pressed_no_signal(AssetResolver.prefer_hd)
	_base.set_pressed_no_signal(not AssetResolver.prefer_hd)


## 名称输入页为弹键盘把窗口切成非全屏；离开时必须恢复原模式，
## 否则状态栏会一直压在游戏画面上方，顶部按钮落在系统热区里。
func _leave_name_entry_mode() -> void:
	if not OS.has_feature("android"):
		return
	_player_name.release_focus()
	_set_keyboard_lift(0.0)
	set_process(false)
	DisplayServer.window_set_mode(_mode_before_name)


func _show_page(page: Control) -> void:
	if _page == _new_record:
		_leave_name_entry_mode()
	_page.hide()
	_page = page
	_page.show()
	if not _page.resized.is_connected(_sync_page_backdrop):
		_page.resized.connect(_sync_page_backdrop)
	_sync_page_backdrop.call_deferred()
	if _page == _new_record and OS.has_feature("android"):
		# Allow the system IME to display while editing a name in landscape.
		_mode_before_name = DisplayServer.window_get_mode()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		set_process(true)


func _go_back() -> void:
	if _page == _gallery or _page == _sound_room or _page == _ending_gallery:
		_show_page(_extras)
	elif _page == _preview or _page == _display_info:
		_show_page(_debug_tools)
	elif _page == _debug_tools:
		_show_page(_settings)
	else:
		_show_page(_exit_prompt if _page == _menu else _menu)


func _request_back() -> void:
	if _page == _new_record and _player_name.has_focus():
		_player_name.release_focus()
		return
	if _page == _save_slots:
		_save_slots.request_back()
		return
	_go_back()


func _quit() -> void:
	get_tree().quit()


func _update_display_info() -> void:
	var dimensions := Vector2i(_safe_area.size)
	_size_label.text = "安全区 %d × %d" % [dimensions.x, dimensions.y]
	_sync_page_backdrop.call_deferred()
