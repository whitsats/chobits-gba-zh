extends VBoxContainer

signal loaded
signal exit_requested

const ENDING_REGISTRY := preload("res://game/ending_registry.gd")

var prepare_save: Callable

@onready var _rows: VBoxContainer = %SlotRows
@onready var _status: Label = %SaveStatus
@onready var _back: Button = $Back

var _summaries: Array[Label] = []
var _details: Array[Label] = []
var _loads: Array[Button] = []
var _saves: Array[Button] = []
var _pending_slot := -1
var _confirm_box: VBoxContainer
var _confirm_message: Label
var _confirm_button: Button
var _cancel_button: Button


func _ready() -> void:
	_back.pressed.connect(request_back)
	for slot in range(SaveSystem.MANUAL_SLOT_COUNT + 1):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		_rows.add_child(row)

		var title := Label.new()
		title.custom_minimum_size.x = 164
		title.text = "自动存档" if slot == SaveSystem.AUTO_SLOT else "存档 %d" % slot
		row.add_child(title)

		var description := VBoxContainer.new()
		description.custom_minimum_size.x = 610
		description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		description.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(description)
		var summary := _slot_label(description, 32, UiStyle.CREAM)
		var details := _slot_label(description, 22, UiStyle.MUTED)
		_summaries.append(summary)
		_details.append(details)

		var load_button := _add_button(row, "读取")
		load_button.pressed.connect(_load_slot.bind(slot))
		_loads.append(load_button)

		var save_button := _add_button(row, "保存")
		if slot == SaveSystem.AUTO_SLOT:
			save_button.modulate.a = 0.0
			save_button.disabled = true
			save_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		else:
			save_button.pressed.connect(_save_slot.bind(slot))
		_saves.append(save_button)
	_build_confirmation()


func refresh() -> void:
	cancel_overwrite()
	_status.text = "" if GameState.has_session() else "新建或读取一份记录后即可保存。"
	for slot in range(_summaries.size()):
		var progress := GameState.read_slot(slot)
		var readable := not progress.is_empty()
		var recovered := readable and not GameState.last_recovery.is_empty()
		var occupied := readable or SaveSystem.has_slot(slot)
		if readable:
			_summaries[slot].text = progress_label(progress)
			_details[slot].text = _describe_record(slot, progress, recovered)
		else:
			_summaries[slot].text = "无法读取" if occupied else "无记录"
			_details[slot].text = ""
		_details[slot].visible = not _details[slot].text.is_empty()
		_loads[slot].disabled = not readable
		if slot != SaveSystem.AUTO_SLOT:
			_saves[slot].disabled = not GameState.has_session()
			_saves[slot].text = "覆盖" if occupied else "保存"


static func progress_label(progress: Dictionary) -> String:
	var scene_id := str(progress.get("scene_id", ""))
	var day := int(progress.get("day", 1))
	var period := clampi(int(progress.get("period", 0)), 0, GameState.PERIODS.size() - 1)
	var flow: Dictionary = progress.get("flow", {})
	var flow_active := bool(flow.get("active", false))
	var saved_presentation: Variant = progress.get("presentation", {})
	var presentation: Dictionary = saved_presentation if saved_presentation is Dictionary else {}
	var endings: PackedStringArray = progress.get("endings", PackedStringArray())
	var completed := scene_id == GameState.LAST_DAY_FLOW and presentation.has("ending_id")
	var legacy_ending: bool = scene_id.begins_with("vm_Event") and progress.get("node_id") == "vm_end" and not endings.is_empty()
	if not flow_active and day == GameState.LAST_DAY and period == GameState.PERIODS.size() - 1:
		completed = completed or scene_id == GameState.LAST_DAY_FLOW or legacy_ending
	if completed:
		var ending_id := str(presentation.get("ending_id", endings[-1] if not endings.is_empty() else ""))
		var title := str(ENDING_REGISTRY.new().entry(ending_id).get("title", "")) if not ending_id.is_empty() else ""
		return "已通关 · %s" % title if not title.is_empty() else "已通关"

	var schedule := "第 %d 天 · %s" % [day, GameState.PERIODS[period]]
	if scene_id.is_empty() or scene_id == SceneData.start_scene:
		return "序章"
	var location := str(flow.get("location", "")).strip_edges() if flow_active else ""
	if not location.is_empty():
		return "%s · %s" % [schedule, location]
	if (flow_active and str(flow.get("event_scene", "")).is_empty()) or SceneData.scene(scene_id).get("kind") == "map":
		return "%s · %s" % [schedule, "行动地图"]
	var nodes: Array = SceneData.scene(scene_id).get("nodes", [])
	var node_index := int(progress.get("node_index", 0))
	if node_index >= 0 and node_index < nodes.size() and nodes[node_index].get("type") == "minigame":
		return "%s · %s" % [schedule, "小游戏"]
	return schedule


func request_back() -> void:
	if not cancel_overwrite():
		exit_requested.emit()


func cancel_overwrite() -> bool:
	if _pending_slot < 0:
		return false
	_pending_slot = -1
	_confirm_box.hide()
	_rows.show()
	_status.show()
	_back.show()
	return true


func _describe_record(slot: int, progress: Dictionary, recovered: bool) -> String:
	var details := PackedStringArray([str(progress.get("player_name", ""))])
	var modified := SaveSystem.slot_modified_at(slot, recovered)
	if modified > 0:
		var local_offset := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
		details.append(Time.get_datetime_string_from_unix_time(modified + local_offset, true).left(16))
	if recovered:
		details.append("已用备份")
	return " · ".join(details)


func _slot_label(row: Control, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	row.add_child(label)
	return label


func _add_button(row: Control, caption: String) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(140, 88)
	button.focus_mode = Control.FOCUS_NONE
	button.text = caption
	row.add_child(button)
	return button


func _build_confirmation() -> void:
	_confirm_box = VBoxContainer.new()
	_confirm_box.add_theme_constant_override("separation", 22)
	_confirm_box.custom_minimum_size.x = 700
	add_child(_confirm_box)
	_confirm_message = Label.new()
	_confirm_message.add_theme_font_size_override("font_size", 34)
	_confirm_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_box.add_child(_confirm_message)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 18)
	_confirm_box.add_child(actions)
	_cancel_button = _add_button(actions, "取消")
	_cancel_button.pressed.connect(cancel_overwrite)
	_confirm_button = _add_button(actions, "确认覆盖")
	_confirm_button.pressed.connect(_confirm_overwrite)
	_confirm_box.hide()


func _load_slot(slot: int) -> void:
	var result := GameState.restore_slot(slot, true)
	if result == OK:
		loaded.emit()
	else:
		refresh()
		_status.text = "读取失败。"


func _save_slot(slot: int) -> void:
	if slot == SaveSystem.AUTO_SLOT or not GameState.has_session():
		return
	if SaveSystem.has_slot(slot):
		_pending_slot = slot
		_confirm_message.text = "覆盖存档 %d？该槽中的进度将被替换。" % slot
		_rows.hide()
		_status.hide()
		_back.hide()
		_confirm_box.show()
	else:
		_write_slot(slot)


func _confirm_overwrite() -> void:
	var slot := _pending_slot
	if cancel_overwrite():
		_write_slot(slot)


func _write_slot(slot: int) -> void:
	if prepare_save.is_valid() and int(prepare_save.call()) != OK:
		_status.text = "无法保存当前进度，请重试。"
		return
	var result := GameState.save_manual(slot)
	refresh()
	_status.text = "已保存。" if result == OK else "保存失败。"
