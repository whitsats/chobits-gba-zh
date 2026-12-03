extends Control
## 结局回顾：列出 10 个原版 02_end 资源；未达成项禁用，达成项显示 CG。
## 条件/剧情文本未从 W1 解出，因此这里只显示序号，不编造结局台词。

signal exit_requested

const REGISTRY := preload("res://game/ending_registry.gd")
const STAGE_SCRIPT := preload("res://asset_stage.gd")

var _registry
var _margin: MarginContainer
var _scroll: ScrollContainer
var _list: VBoxContainer
var _stage: Control
var _info: Label
var _status: Label
var _selected := ""
var _row_buttons: Dictionary = {}
var _margins := SafeMargins.new()


func _ready() -> void:
	theme = UiStyle.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	_margins.watch(self, _apply_safe_margins)
	hide()


func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.035, 0.03, 0.055, 0.98)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_margin.add_child(box)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 20)
	box.add_child(top)
	var title := Label.new()
	title.text = "结局回顾"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 48)
	title.add_theme_color_override("font_color", UiStyle.CREAM)
	top.add_child(title)
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 26)
	_status.add_theme_color_override("font_color", UiStyle.GOLD_LIGHT)
	top.add_child(_status)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 24)
	box.add_child(body)

	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(430, 0)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.custom_minimum_size = Vector2(400, 0)
	_list.add_theme_constant_override("separation", 8)
	_scroll.add_child(_list)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	body.add_child(right)
	_stage = STAGE_SCRIPT.new() as Control
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _stage.has_method("set_ambient_fill"):
		_stage.call("set_ambient_fill", true)
	right.add_child(_stage)
	_info = Label.new()
	_info.add_theme_font_size_override("font_size", 28)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.add_theme_color_override("font_color", UiStyle.CREAM)
	right.add_child(_info)

	var back := Button.new()
	back.name = "Back"
	back.text = "返回"
	back.focus_mode = Control.FOCUS_NONE
	back.custom_minimum_size = Vector2(220, 84)
	back.add_theme_font_size_override("font_size", 30)
	back.add_theme_stylebox_override("normal", UiStyle.glass_style(18, 0.86))
	back.pressed.connect(func() -> void: exit_requested.emit())
	box.add_child(back)


func _apply_safe_margins() -> void:
	var insets := _margins.insets
	_margin.add_theme_constant_override("margin_left", 56 + ceili(insets.x))
	_margin.add_theme_constant_override("margin_top", 36 + ceili(insets.y))
	_margin.add_theme_constant_override("margin_right", 56 + ceili(insets.z))
	_margin.add_theme_constant_override("margin_bottom", 36 + ceili(insets.w))


func open(preselected_id: String = "") -> void:
	if _registry == null:
		_registry = REGISTRY.new()
	_selected = ""
	rebuild()
	show()
	if not preselected_id.is_empty() and select(preselected_id):
		return
	for row: Dictionary in _registry.entries:
		if select(str(row.get("id", ""))):
			return
	_stage.call("clear_asset")
	_info.text = "尚未达成任何结局"


func rebuild() -> void:
	if _list == null:
		return
	if _registry == null:
		_registry = REGISTRY.new()
	_row_buttons.clear()
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var total: int = int(_registry.count())
	_status.text = "已达成 %d/%d" % [_registry.unlocked_count(GameState), total]
	for row: Dictionary in _registry.entries:
		var id := str(row.get("id", ""))
		var unlocked := GameState.has_ending(id)
		var button := Button.new()
		button.text = str(row.get("title", id))
		button.disabled = not unlocked
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(390, 72)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.add_theme_font_size_override("font_size", 28)
		button.add_theme_stylebox_override("normal", UiStyle.pill(Color(0.14, 0.12, 0.18), UiStyle.GOLD, 14))
		button.add_theme_stylebox_override("pressed", UiStyle.pill(Color(0.25, 0.16, 0.24), UiStyle.GOLD_LIGHT, 14))
		button.add_theme_stylebox_override("disabled", UiStyle.pill(Color(0.07, 0.07, 0.09), UiStyle.with_alpha(UiStyle.CREAM, 0.18), 14))
		button.pressed.connect(select.bind(id))
		button.set_pressed_no_signal(id == _selected)
		_list.add_child(button)
		_row_buttons[id] = button


func select(id: String) -> bool:
	if not GameState.has_ending(id):
		return false
	if _registry == null:
		_registry = REGISTRY.new()
	var asset = _registry.asset_for(id)
	if asset.size() != 2:
		return false
	if _row_buttons.has(_selected):
		_row_buttons[_selected].set_pressed_no_signal(false)
	_selected = id
	var found: bool = _stage.call("show_asset", str(asset[0]), str(asset[1]))
	var row = _registry.entry(id)
	var title := str(row.get("title", id))
	_info.text = title if found else "%s · 结局图片未安装" % title
	if _row_buttons.has(id):
		var button: Button = _row_buttons[id]
		button.set_pressed_no_signal(true)
		_scroll.ensure_control_visible.call_deferred(button)
	return true


func selected_id() -> String:
	return _selected
