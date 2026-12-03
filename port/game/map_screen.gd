extends Control
## 行动地图：直接点击建筑气泡，不再移动光标；空地不响应。

const EVENT_RUNNER := preload("res://game/event_runner.gd")
const MAP_FONT_SIZE := 30
const MAP_BUTTON_MIN_WIDTH := 176.0
const MAP_BUTTON_MAX_WIDTH := 300.0
const MAP_BUTTON_MIN_HEIGHT := 92.0

signal location_selected(location_id: String, scene_id: String)
signal exit_requested

var map_id := ""
var _data: Dictionary = {}
var _stage: Control
var _toast_panel: Panel
var _title: Label
var _toast: Label
var _buttons: Array[Button] = []
var _runner: RefCounted
var _margins := SafeMargins.new()


func _ready() -> void:
	_runner = EVENT_RUNNER.new(GameState)
	theme = UiStyle.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_build()
	resized.connect(_layout)
	_margins.watch(self, _layout)
	_layout()


func show_map(id: String) -> void:
	map_id = id
	_data = SceneData.map(id)
	if _data.is_empty():
		return
	var background: Array = _data.get("background", ["01_ui_screens", "map_town_zoomed"])
	if background.size() == 2:
		_stage.show_asset(str(background[0]), str(background[1]))
	# 地图数据只负责第一次进入时的时段；日程推进后不能因为重开地图而倒退。
	var current := GameState.schedule()
	var target_day := int(_data.get("day", 1))
	var target_period := int(_data.get("period", 0))
	if target_day > int(current["day"]) \
			or (target_day == int(current["day"]) and target_period > int(current["period"])):
		GameState.set_day(target_day, target_period)
	_title.text = GameState.schedule_label()
	_toast.text = "选择高亮地点前往"
	_build_buttons()
	_layout()


func _build() -> void:
	var stage_script := load("res://asset_stage.gd") as Script
	_stage = stage_script.new() as Control
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _stage.has_method("set_ambient_fill"):
		_stage.call("set_ambient_fill", true)
	add_child(_stage)

	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.02, 0.03, 0.06, 0.18)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 46)
	_title.add_theme_color_override("font_color", UiStyle.CREAM)
	UiStyle.outline(_title, 9)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title)

	var back := Button.new()
	back.text = "菜单"
	back.focus_mode = Control.FOCUS_NONE
	back.custom_minimum_size = Vector2(160, 76)
	back.add_theme_font_size_override("font_size", 30)
	back.add_theme_stylebox_override("normal", UiStyle.glass_style(20, 0.86))
	back.add_theme_stylebox_override("hover", UiStyle.pill(
		Color(0.20, 0.12, 0.23, 0.95), UiStyle.GOLD_LIGHT, 20))
	back.pressed.connect(func() -> void: exit_requested.emit())
	add_child(back)
	back.name = "MenuButton"

	_toast_panel = Panel.new()
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_theme_stylebox_override("panel", UiStyle.panel_style(
		Color(0.06, 0.04, 0.08, 0.62), UiStyle.with_alpha(UiStyle.GOLD, 0.28),
		18, 1, 14, 8, 6))
	add_child(_toast_panel)

	_toast = Label.new()
	_toast.add_theme_font_size_override("font_size", 28)
	_toast.add_theme_color_override("font_color", UiStyle.CREAM)
	UiStyle.outline(_toast, 7)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast)


func _build_buttons() -> void:
	for button in _buttons:
		remove_child(button)
		button.queue_free()
	_buttons.clear()
	for raw: Variant in _data.get("locations", []):
		if not raw is Dictionary:
			continue
		var location: Dictionary = raw
		var button := Button.new()
		button.text = str(location.get("name", location.get("id", "")))
		var has_scene := location.get("scene") is String and not str(location["scene"]).is_empty()
		var allowed: bool = _runner.condition_met(location.get("requires", null))
		button.disabled = not has_scene or not allowed
		if button.disabled and not str(location.get("reason", "")).is_empty():
			button.tooltip_text = str(location["reason"])
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size", MAP_FONT_SIZE)
		button.add_theme_stylebox_override("normal", UiStyle.panel_style(
			UiStyle.ROSE, UiStyle.CREAM, 22, 2, 20, 12, 12))
		button.add_theme_stylebox_override("disabled", UiStyle.panel_style(
			Color(0.06, 0.09, 0.13, 0.80), UiStyle.with_alpha(UiStyle.CREAM, 0.24),
			22, 1, 20, 12, 0))
		button.add_theme_color_override("font_color", UiStyle.INK)
		button.add_theme_color_override("font_outline_color", Color.TRANSPARENT)
		button.add_theme_color_override("font_disabled_color", UiStyle.MUTED)
		button.add_theme_stylebox_override("hover", UiStyle.pill(
			Color(0.16, 0.12, 0.19, 0.96), UiStyle.ROSE, 22))
		button.add_theme_stylebox_override("pressed", UiStyle.pill(
			Color(0.55, 0.32, 0.40, 0.98), UiStyle.CREAM, 22))
		button.pressed.connect(_on_location.bind(location))
		add_child(button)
		_fit_button_to_text(button)
		_buttons.append(button)


func _fit_button_to_text(button: Button) -> void:
	# 地名来自重译稿，不能假设固定四字。按实际字体测量宽度；过长时允许换行，
	# 同时保留至少 92px 的触控高度。
	var font: Font = theme.default_font if theme != null else null
	if font == null:
		font = ThemeDB.fallback_font
	var text_width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, MAP_FONT_SIZE).x
	var width := clampf(ceilf(text_width + 52.0), MAP_BUTTON_MIN_WIDTH, MAP_BUTTON_MAX_WIDTH)
	var line_height := font.get_height(MAP_FONT_SIZE)
	var text_area := maxf(width - 40.0, 1.0)
	var lines := maxi(1, ceili(text_width / text_area))
	var height := maxf(MAP_BUTTON_MIN_HEIGHT, ceilf(line_height * float(lines) + 28.0))
	button.custom_minimum_size = Vector2(width, height)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER


func _on_location(location: Dictionary) -> void:
	var scene := str(location.get("scene", "")) if location.get("scene") != null else ""
	if scene.is_empty():
		return
	location_selected.emit(str(location.get("id", "")), scene)


func _pill(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(3)
	style.set_corner_radius_all(18)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	return style


func _layout() -> void:
	if _title == null:
		return
	var w := size.x
	var h := size.y
	if w <= 1.0 or h <= 1.0:
		return
	var m := _margins.insets

	# 地图是 4:3，等比居中；标题/菜单/提示以实际画面为锚点，宽屏上不会漂到黑边里。
	var art := Rect2(0.0, 0.0, w, h)
	if _stage != null and _stage.has_method("layout"):
		var computed: Dictionary = _stage.layout()
		var rect: Rect2 = computed.get("texture_rect", Rect2())
		if rect.has_area():
			art = rect
	var art_w := maxf(0.0, art.size.x)
	_title.position = Vector2(maxf(art.position.x + art_w * 0.04, m.x), m.y + h * 0.035)
	_title.size = Vector2(art_w * 0.66, 72)
	var menu := get_node_or_null("MenuButton") as Button
	if menu != null:
		var menu_x := minf(art.end.x - 160 - art_w * 0.02, w - m.z - 160)
		menu.position = Vector2(maxf(menu_x, m.x), m.y + h * 0.035)
		menu.size = Vector2(160, 76)
	# 提示下移，给最底排建筑上的地点气泡留出完整的可点击区域。
	_toast.position = Vector2(art.position.x + art_w * 0.10, h * 0.94 - m.w)
	_toast.size = Vector2(art_w * 0.80, 52)
	_toast_panel.position = _toast.position - Vector2(18, 9)
	_toast_panel.size = _toast.size + Vector2(36, 18)

	var locations: Array = _data.get("locations", [])
	for i in mini(_buttons.size(), locations.size()):
		var location: Dictionary = locations[i]
		var pos: Array = location.get("pos", [0.5, 0.5])
		var button := _buttons[i]
		button.size = button.custom_minimum_size
		var half := button.size * 0.5
		var center := art.position + Vector2(float(pos[0]), float(pos[1])) * art.size
		# 新数据带 anchor/side 时，气泡贴着底图建筑屋脊/门面；旧存档/旧数据仍按 pos 回退。
		var anchor: Variant = location.get("anchor")
		var side := str(location.get("side", ""))
		if anchor is Array and anchor.size() == 2 and (side == "above" or side == "below" or side == "center"):
			var anchor_point := art.position + Vector2(float(anchor[0]), float(anchor[1])) * art.size
			if side == "center":
				center = anchor_point
			else:
				var gap := maxf(10.0, art.size.y * 0.012)
				var direction := -1.0 if side == "above" else 1.0
				center = Vector2(anchor_point.x, anchor_point.y + direction * (gap + half.y))
		# 刘海/挖孔在侧边时把气泡按钮夹回可用区，常规设备内缩为 0 不影响布局。
		center.x = clampf(center.x, m.x + half.x, w - m.z - half.x)
		center.y = clampf(center.y, m.y + half.y, h - m.w - half.y)
		button.position = center - half


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready() and is_visible_in_tree():
		exit_requested.emit()
