extends Control
## 换装：只列出已持有服装；选中即写入 equipped，并在读档后恢复。

signal exit_requested

const CATALOG := preload("res://game/shop_catalog.gd")

var _catalog
var _list: VBoxContainer
var _status: Label
var _margin: MarginContainer
var _margins := SafeMargins.new()


func _ready() -> void:
	_catalog = CATALOG.new()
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
	_apply_safe_margins()

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	_margin.add_child(box)

	var title := Label.new()
	title.text = "换衣服"
	title.add_theme_font_size_override("font_size", 48)
	title.add_theme_color_override("font_color", UiStyle.CREAM)
	box.add_child(title)

	var note := Label.new()
	note.text = "移植层测试换装"
	note.add_theme_font_size_override("font_size", 24)
	note.add_theme_color_override("font_color", UiStyle.MUTED)
	box.add_child(note)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 12)
	scroll.add_child(_list)

	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 28)
	_status.add_theme_color_override("font_color", UiStyle.CREAM)
	box.add_child(_status)

	var back := Button.new()
	back.text = "返回"
	back.focus_mode = Control.FOCUS_NONE
	back.custom_minimum_size = Vector2(220, 88)
	back.add_theme_font_size_override("font_size", 30)
	back.add_theme_stylebox_override("normal", UiStyle.glass_style(18, 0.86))
	back.pressed.connect(func() -> void: exit_requested.emit())
	box.add_child(back)


func _apply_safe_margins() -> void:
	if _margin == null:
		return
	var insets := _margins.insets
	_margin.add_theme_constant_override("margin_left", 80 + ceili(insets.x))
	_margin.add_theme_constant_override("margin_right", 80 + ceili(insets.z))
	_margin.add_theme_constant_override("margin_top", 54 + ceili(insets.y))
	_margin.add_theme_constant_override("margin_bottom", 54 + ceili(insets.w))


func open() -> void:
	if _catalog == null:
		_catalog = CATALOG.new()
	_catalog.load_items()
	_status.text = ""
	rebuild()
	show()


func rebuild() -> void:
	if _list == null:
		return
	for child in _list.get_children():
		child.queue_free()
	var owned: PackedStringArray = GameState.snapshot().get("clothing", PackedStringArray())
	if owned.is_empty():
		var empty := Label.new()
		empty.text = "还没有服装"
		empty.add_theme_font_size_override("font_size", 30)
		empty.add_theme_color_override("font_color", UiStyle.MUTED)
		_list.add_child(empty)
		return
	var current := GameState.equipped_clothing()
	for clothing: String in owned:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		var name := Label.new()
		name.text = _catalog.name_for(clothing)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.add_theme_font_size_override("font_size", 30)
		name.add_theme_color_override("font_color", UiStyle.CREAM)
		row.add_child(name)
		var wear := Button.new()
		wear.text = "当前" if clothing == current else "换上"
		wear.disabled = clothing == current
		wear.focus_mode = Control.FOCUS_NONE
		wear.custom_minimum_size = Vector2(180, 76)
		wear.add_theme_font_size_override("font_size", 28)
		wear.add_theme_stylebox_override("normal", UiStyle.pill(Color(0.18, 0.16, 0.22), UiStyle.GOLD, 16))
		wear.add_theme_stylebox_override("hover", UiStyle.pill(Color(0.24, 0.16, 0.24), UiStyle.GOLD_LIGHT, 16))
		wear.add_theme_stylebox_override("pressed", UiStyle.pill(Color(0.55, 0.32, 0.40), UiStyle.CREAM, 16))
		wear.pressed.connect(equip.bind(clothing))
		row.add_child(wear)
		_list.add_child(row)


func equip(clothing: String) -> Error:
	var error := GameState.equip_clothing(clothing)
	if error == OK:
		_status.text = "当前：%s" % _catalog.name_for(clothing)
	else:
		_status.text = "换装失败。"
	rebuild()
	return error
