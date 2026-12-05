extends ColorRect

signal resume_requested
signal save_requested
signal title_requested
signal advance_requested
signal shop_requested
signal wardrobe_requested
signal endings_requested
signal manual_slot_loaded
signal reading_size_requested

var _status: Label
var _menu_card: PanelContainer
var _slots_card: PanelContainer
var _slots: VBoxContainer
var _autosave_button: Button
var _manual_slots_button: Button
var _reading_size_button: Button
var _advance_button: Button
var _shop_button: Button
var _wardrobe_button: Button
var _endings_button: Button
var include_activities := true
var allow_manual_slots := true
var reading_size_available := false
var prepare_slot_save: Callable


func _ready() -> void:
	theme = UiStyle.theme()
	color = Color(0.02, 0.03, 0.05, 0.90)
	hide()
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_menu_card = PanelContainer.new()
	_menu_card.add_theme_stylebox_override("panel", UiStyle.card_style(32))
	_menu_card.custom_minimum_size = Vector2(720, 0)
	center.add_child(_menu_card)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(600, 0)
	box.add_theme_constant_override("separation", 22)
	_menu_card.add_child(box)

	var title := Label.new()
	title.text = "暂停"
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", Color(0.96, 0.82, 0.55))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 2 if include_activities else 1
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 14)
	box.add_child(grid)
	grid.add_child(_pause_button("继续", resume_requested.emit, true))
	if include_activities:
		_advance_button = _pause_button("推进时段", advance_requested.emit)
		grid.add_child(_advance_button)
		_shop_button = _pause_button("商店", shop_requested.emit)
		grid.add_child(_shop_button)
		_wardrobe_button = _pause_button("换装", wardrobe_requested.emit)
		grid.add_child(_wardrobe_button)
		_endings_button = _pause_button("结局回顾", endings_requested.emit)
		grid.add_child(_endings_button)
	_autosave_button = _pause_button("写入自动存档", save_requested.emit)
	grid.add_child(_autosave_button)
	_manual_slots_button = _pause_button("手动存档", _open_manual_slots)
	grid.add_child(_manual_slots_button)
	set_manual_slots_available(allow_manual_slots)
	if reading_size_available:
		_reading_size_button = _pause_button("字号：标准", reading_size_requested.emit)
		grid.add_child(_reading_size_button)
	grid.add_child(_pause_button("返回标题", title_requested.emit))

	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 28)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_status)
	_slots_card = PanelContainer.new()
	_slots_card.add_theme_stylebox_override("panel", UiStyle.card_style(32))
	_slots_card.hide()
	center.add_child(_slots_card)


func _pause_button(caption: String, callback: Callable, primary := false) -> Button:
	var button := Button.new()
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(286, 78)
	button.add_theme_font_size_override("font_size", 34)
	if primary:
		# 「继续」用整个界面的主按钮样式，其余项统一深梅玻璃，避免蓝灰按钮跳色。
		button.theme_type_variation = &"PrimaryButton"
	else:
		button.add_theme_stylebox_override("normal", UiStyle.pill(
			UiStyle.with_alpha(UiStyle.PLUM, 0.94), UiStyle.with_alpha(UiStyle.GOLD, 0.58), 18))
		button.add_theme_stylebox_override("hover", UiStyle.pill(
			Color(0.20, 0.12, 0.23, 0.97), UiStyle.GOLD_LIGHT, 18))
		button.add_theme_stylebox_override("pressed", UiStyle.pill(
			Color(0.55, 0.32, 0.40, 0.98), UiStyle.CREAM, 18))
	button.pressed.connect(callback)
	return button


func open() -> void:
	_close_manual_slots()
	_status.text = GameState.schedule_label() if GameState.has_session() else ""
	show()


func set_manual_slots_available(available: bool) -> void:
	allow_manual_slots = available
	if _manual_slots_button != null:
		_manual_slots_button.visible = available
		_autosave_button.visible = available


func set_reading_large(value: bool) -> void:
	if _reading_size_button != null:
		_reading_size_button.text = "字号：大字" if value else "字号：标准"


func set_schedule_advance_available(value: bool) -> void:
	if _advance_button != null:
		_advance_button.visible = value


## 地图/小游戏暂停才提供商店、换装与结局回顾；剧情中隐藏，避免无意义入口。
func set_activities_available(value: bool) -> void:
	for button in [_shop_button, _wardrobe_button, _endings_button]:
		if button != null:
			button.visible = value


func back_from_slots() -> bool:
	if _slots_card == null or not _slots_card.visible:
		return false
	_slots.request_back()
	return true


func _open_manual_slots() -> void:
	if not allow_manual_slots or not GameState.has_session():
		return
	if _slots == null:
		_slots = preload("res://save_slots.tscn").instantiate()
		_slots.prepare_save = _prepare_slot_save
		_slots.exit_requested.connect(_close_manual_slots)
		_slots.loaded.connect(manual_slot_loaded.emit)
		_slots_card.add_child(_slots)
	_slots.refresh()
	_menu_card.hide()
	_slots_card.show()


func _close_manual_slots() -> void:
	_slots_card.hide()
	_menu_card.show()


func _prepare_slot_save() -> Error:
	if prepare_slot_save.is_valid():
		return int(prepare_slot_save.call()) as Error
	return GameState.checkpoint_position()


func show_schedule_result(error: Error) -> void:
	if error == OK:
		_status.text = GameState.schedule_label()
	else:
		_status.text = "已是最后时段"


func show_save_result(error: Error) -> void:
	_status.text = "已写入自动存档" if error == OK else "无法写入自动存档"
