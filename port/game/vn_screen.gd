extends Control
## 原生触控 VN 播放器：点击推进、选项卡片、履历、自动/快进、隐藏 UI、
## 「和唧对话」悬浮按钮与安卓返回键。场景数据来自 res://data/scenes.json。

signal minigame_requested(mode: String, level: int, win_scene: String, win_node: int)
signal map_requested(map_id: String, source_scene: String, source_node: int)
signal exit_requested
signal manual_slot_loaded
signal ending_preview_requested(id: String)
signal scene_changed(scene_id: String, node_index: int)
## 每个实际节点变化都通知 DayFlow，供中途存档记录精确事件节点。
signal node_changed(scene_id: String, node_index: int)
## day_flow 控制器在事件场景播到 end 时接管；不显示结束卡。
signal scene_finished
signal day_flow_requested(scene_id: String)
signal flow_choice_selected(option: Dictionary)
## AddChiParam* 的 helper body 按顺序发出的可观测事件；测试/运行时共用。
signal chi_event(kind: String, payload: Dictionary)

const SAVE_RETRY_TEXT := "存档写入失败，请点击「保存并返回标题」重试。"
const EVENT_RUNNER := preload("res://game/event_runner.gd")
const ENDING_REGISTRY := preload("res://game/ending_registry.gd")
const ACTION_MAP := preload("res://game/action_map.gd")
const TYPING_CPS := 48.0
const HISTORY_PAGE_SIZE := 40
const HISTORY_SESSION_LIMIT := 200
## 21:9 上 30px 履历文字不超过约 50 个汉字一行；再宽会变成难读的超长行。
const HISTORY_MAX_WIDTH := 1500.0
const FACE_SIZE := 148.0
const DIALOGUE_PAD_X := 40
const DIALOGUE_PAD_Y := 28
const DIALOGUE_GAP := 26
const DIALOGUE_LINE_SPACING := 6
const CHII_LINES := [
	"AOCJ:0004fa04",
	"AOCJ:0004fb3c",
	"AOCJ:0004fbfc",
	"AOCJ:0004fd48",
]

var scene_id := ""
var node_index := 0

var _scene: Dictionary = {}
var _node: Dictionary = {}
var _history: Array[Dictionary] = []
var _last_dialogue: Dictionary = {}
var _history_start := 0
var _context_day := 0
var _reading_large := false
var _full_text := ""
var _typing := false
var _chars := 0.0
var _auto := false
var _skip := false
var _hide_ui := false
var _auto_timer := 0.0
var _interlude := false
var _chii_talk_index := 0

var _stage: Control
var _dim: ColorRect
var _portrait: TextureRect
var _panel: PanelContainer
var _advance_hint: Label
var _face: TextureRect
var _name_label: Label
var _text_label: Label
var _choice_box: VBoxContainer
var _choice_heading: Label
var _action_map: Control
var _top: HBoxContainer
var _schedule_badge: Label
var _schedule_chip: PanelContainer
var _auto_button: Button
var _skip_button: Button
var _chii_button: Button
var _history_overlay: ColorRect
var _history_frame: MarginContainer
var _history_list: VBoxContainer
var _history_scroll: ScrollContainer
var _flow_end := false
var _end_overlay: ColorRect
var _end_title: Label
var _end_body: Label
var _ending_preview: Button
var _ending_preview_id := ""
var _pause_overlay: ColorRect
var _shop: Control
var _wardrobe: Control
var _endings: Control
var _activity_backdrop: ColorRect
var _activity_open := false
var _paused := false
var _margins := SafeMargins.new()
var _runner: RefCounted
var _hint_tween: Tween
var _track_position := true
var _flow_mode := false
var _flow_choice := false
var _vm_arg1 := 0
var _chi_pose := -1
var _chi_window_open := false
## 「和唧对话」插入前后被替换的台词/立绘；返回时原样恢复，不重跑当前节点。
var _interlude_resume: Dictionary = {}
var _day_card: Control
var _day_card_title: Label
var _day_card_tween: Tween


func _ready() -> void:
	_runner = EVENT_RUNNER.new(GameState)
	theme = UiStyle.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_build()
	_apply_reading_size()
	resized.connect(_layout)
	_margins.watch(self, _layout)
	_layout()


func load_scene(id: String, start_node: int = 0, track_position := true, presentation := {}, resuming := false, flow_mode := false) -> void:
	var data := SceneData.scene(id)
	if data.is_empty():
		_show_error("场景缺失：" + id)
		return
	_flow_end = false
	var scene_kind := str(data.get("kind", "vn"))
	if scene_kind == "day_flow":
		scene_id = id
		day_flow_requested.emit(id)
		return
	if scene_kind == "map":
		map_requested.emit(str(data.get("map", "")), id, 0)
		return
	scene_id = id
	_flow_mode = flow_mode
	if not flow_mode:
		_clear_flow_context()
	_flow_choice = false
	_action_map.hide()
	_vm_arg1 = int(presentation.get("vm_arg1", 0))
	_scene = data
	_last_dialogue = {}
	var last: Variant = presentation.get("last_dialogue")
	if last is Dictionary:
		_last_dialogue = last
	if _history.is_empty():
		var recent: Variant = presentation.get("recent_dialogue")
		if recent is Array:
			for entry: Variant in recent:
				if entry is Dictionary and entry.has("text"):
					_history.append(entry)
	node_index = maxi(0, start_node)
	_interlude = false
	_paused = false
	_hide_ui = false
	_interlude_resume = {}
	_end_overlay.visible = false
	_pause_overlay.visible = false
	_top.visible = true
	_track_position = track_position
	_pause_overlay.set_manual_slots_available(_track_position)
	_chii_button.visible = false
	_chi_pose = -1
	_chi_window_open = false
	_panel.visible = true
	_choice_box.visible = false
	_reset_day_card()
	# 换场景时清掉上一场景的立绘/头像，避免没有 portrait 字段的新场景继承旧图。
	_portrait.texture = null
	_portrait.visible = false
	_face.texture = null
	_face.visible = false
	var day := int(_scene.get("day", 0))
	# 文本指针分组上的日期是素材注释。进入或重读这些对白均沿用玩家的日程。
	var scene_source: Dictionary = _scene.get("source", {})
	if track_position and not resuming and day >= 1 and scene_source.get("kind") != "text_pointer_group":
		GameState.set_day(day, int(_scene.get("period", 0)))
	_stage.clear_asset()
	_apply_asset_field("portrait", _scene, true)
	var saved_stage: Variant = presentation.get("stage")
	if saved_stage is Array and (saved_stage as Array).size() == 2:
		_apply_asset_field("stage", presentation)
	else:
		_apply_asset_field("background", _scene)
		_restore_prior_presentation(presentation.has("bgm"))
	_enter_node()
	_update_chii_visibility()
	if _track_position:
		GameState.set_position(scene_id, node_index)
	scene_changed.emit(scene_id, node_index)


# Restore sticky cues without executing earlier dialogue, sounds or gameplay effects.
func _restore_prior_presentation(music_restored: bool) -> void:
	var nodes: Array = _scene.get("nodes", [])
	var stage_restored := false
	for index in range(mini(node_index, nodes.size()) - 1, -1, -1):
		var cue: Dictionary = nodes[index]
		if not stage_restored:
			for field in ["cg", "background"]:
				var pair: Variant = cue.get(field)
				if pair is Array and pair.size() == 2:
					_apply_asset_field(field, cue)
					stage_restored = true
					break
		if not music_restored and cue.has("bgm"):
			var bgm := str(cue["bgm"])
			if bgm.is_empty():
				AudioLayer.stop_bgm()
			else:
				AudioLayer.request_bgm(bgm)
			music_restored = true
		if stage_restored and music_restored:
			break


func presentation_snapshot() -> Dictionary:
	return {
		"stage": [] if _stage.asset_id.is_empty() else [_stage.category, _stage.asset_id],
		"bgm": AudioLayer.current_bgm_id(),
		"vm_arg1": _vm_arg1,
		"last_dialogue": _last_dialogue,
		"recent_dialogue": _history.slice(-HISTORY_PAGE_SIZE),
	}


func checkpoint() -> Error:
	if _flow_end or _flow_choice:
		return GameState.checkpoint_position()
	if not _track_position or _scene.is_empty():
		return ERR_UNAUTHORIZED
	GameState.set_position(scene_id, node_index)
	return GameState.checkpoint_position(presentation_snapshot())


func continue_same_scene(index: int) -> void:
	node_index = maxi(0, index)
	_enter_node()
	scene_changed.emit(scene_id, node_index)


func _build() -> void:
	var stage_script := load("res://asset_stage.gd") as Script
	_stage = stage_script.new() as Control
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _stage.has_method("set_ambient_fill"):
		_stage.call("set_ambient_fill", true)
	add_child(_stage)

	_dim = ColorRect.new()
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.0, 0.0, 0.0, 0.22)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)

	_portrait = TextureRect.new()
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.visible = false
	add_child(_portrait)

	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = UiStyle.panel_style(
		Color(0.075, 0.050, 0.090, 0.90), UiStyle.with_alpha(UiStyle.GOLD, 0.76),
		28, 2, DIALOGUE_PAD_X, DIALOGUE_PAD_Y, 18)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", DIALOGUE_GAP)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(row)

	_face = TextureRect.new()
	_face.custom_minimum_size = Vector2(FACE_SIZE, FACE_SIZE)
	_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.visible = false
	row.add_child(_face)

	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(column)

	_name_label = Label.new()
	_name_label.add_theme_font_size_override("font_size", 32)
	_name_label.add_theme_color_override("font_color", UiStyle.GOLD_LIGHT)
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_name_label)

	_text_label = Label.new()
	_text_label.add_theme_font_size_override("font_size", 40)
	_text_label.add_theme_color_override("font_color", UiStyle.CREAM)
	_text_label.add_theme_constant_override("line_spacing", DIALOGUE_LINE_SPACING)
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_text_label)

	# 对白读完后在右下角闪一个 ▼，告诉玩家“再点一下继续”。
	_advance_hint = Label.new()
	_advance_hint.text = "▼"
	_advance_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_advance_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_advance_hint.add_theme_font_size_override("font_size", 28)
	_advance_hint.add_theme_color_override("font_color", UiStyle.GOLD_LIGHT)
	_advance_hint.add_theme_color_override("font_outline_color", Color(0.04, 0.025, 0.06, 0.9))
	_advance_hint.add_theme_constant_override("outline_size", 4)
	_advance_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_advance_hint.visible = false
	add_child(_advance_hint)

	_choice_heading = Label.new()
	_choice_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_choice_heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_choice_heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choice_heading.add_theme_font_size_override("font_size", 32)
	_choice_heading.add_theme_color_override("font_color", UiStyle.GOLD_LIGHT)
	UiStyle.outline(_choice_heading, 5)
	_choice_heading.hide()
	add_child(_choice_heading)

	_choice_box = VBoxContainer.new()
	_choice_box.add_theme_constant_override("separation", 16)
	_choice_box.visible = false
	_choice_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_choice_box)

	_top = HBoxContainer.new()
	_top.add_theme_constant_override("separation", 10)
	_top.alignment = BoxContainer.ALIGNMENT_END
	add_child(_top)
	_schedule_badge = Label.new()
	_schedule_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# 底片按文字实测宽度排版；overrun/clip 会让 Label 的最小宽度变成 1px。
	_schedule_badge.clip_text = true
	_schedule_badge.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_schedule_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_schedule_badge.add_theme_font_size_override("font_size", 28)
	_schedule_badge.add_theme_color_override("font_color", UiStyle.CREAM)
	UiStyle.outline(_schedule_badge, 4)
	# 日期小字放进 4:3 舞台的左上角，并加一层半透明底片保证在亮背景上也读得清。
	_schedule_chip = PanelContainer.new()
	_schedule_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_schedule_chip.add_theme_stylebox_override("panel", UiStyle.panel_style(
		Color(0.055, 0.035, 0.075, 0.88), UiStyle.with_alpha(UiStyle.GOLD, 0.55), 14, 1, 16, 6, 8))
	_schedule_chip.add_child(_schedule_badge)
	_schedule_chip.hide()
	add_child(_schedule_chip)
	_top.add_child(_top_button("履历", _open_history))
	_auto_button = _top_button("自动", _toggle_auto)
	_top.add_child(_auto_button)
	_skip_button = _top_button("快进", _toggle_skip)
	_top.add_child(_skip_button)
	_top.add_child(_top_button("隐藏", _toggle_ui))
	_top.add_child(_top_button("菜单", _toggle_pause))

	_chii_button = Button.new()
	_chii_button.text = "和唧对话"
	_chii_button.focus_mode = Control.FOCUS_NONE
	_chii_button.add_theme_font_size_override("font_size", 30)
	_chii_button.add_theme_color_override("font_color", UiStyle.INK)
	_chii_button.add_theme_stylebox_override("normal", UiStyle.pill(UiStyle.ROSE, UiStyle.CREAM, 26))
	_chii_button.add_theme_stylebox_override("hover", UiStyle.pill(
		Color(0.96, 0.74, 0.79, 1.0), UiStyle.CREAM, 26))
	_chii_button.add_theme_stylebox_override("pressed", UiStyle.pill(
		Color(0.82, 0.48, 0.58, 1.0), UiStyle.CREAM, 26))
	_chii_button.pressed.connect(_talk_to_chii)
	add_child(_chii_button)

	_action_map = ACTION_MAP.new()
	_action_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_action_map.option_selected.connect(_on_map_option)
	_action_map.history_requested.connect(_open_history)
	_action_map.menu_requested.connect(_toggle_pause)
	_action_map.hide()
	add_child(_action_map)

	_build_history()
	_build_end()
	_build_pause()
	_build_day_card()


func _top_button(caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(148, 76)
	button.add_theme_font_size_override("font_size", 28)
	button.add_theme_stylebox_override("normal", UiStyle.glass_style(20, 0.80))
	button.add_theme_stylebox_override("hover", UiStyle.pill(
		Color(0.20, 0.12, 0.23, 0.94), UiStyle.GOLD_LIGHT, 20))
	button.pressed.connect(callback)
	return button


func _pill_style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(16)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	return style


func _build_history() -> void:
	_history_overlay = ColorRect.new()
	_history_overlay.color = Color(0.03, 0.02, 0.045, 0.94)
	_history_overlay.visible = false
	_history_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_history_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_history_overlay)

	_history_frame = MarginContainer.new()
	_history_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_history_overlay.add_child(_history_frame)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiStyle.card_style(28))
	_history_frame.add_child(card)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	card.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	column.add_child(header)

	var title := Label.new()
	title.text = "留言履历"
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", UiStyle.GOLD_LIGHT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var close := Button.new()
	close.text = "关闭"
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2(160, 72)
	close.add_theme_stylebox_override("normal", UiStyle.glass_style(20, 0.88))
	close.pressed.connect(_close_history)
	header.add_child(close)

	_history_scroll = ScrollContainer.new()
	_history_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_history_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_history_scroll)

	_history_list = VBoxContainer.new()
	_history_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_history_list.add_theme_constant_override("separation", 16)
	_history_scroll.add_child(_history_list)


func _build_end() -> void:
	_end_overlay = ColorRect.new()
	_end_overlay.color = Color(0.02, 0.03, 0.05, 0.94)
	_end_overlay.visible = false
	_end_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	# 必须铺满：否则遮罩只有 0×0，按钮收不到点击、结局页也退不出去。
	_end_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_end_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end_overlay.add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiStyle.card_style(32))
	card.custom_minimum_size = Vector2(1180, 0)
	center.add_child(card)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(1040, 0)
	box.add_theme_constant_override("separation", 30)
	card.add_child(box)

	_end_title = Label.new()
	_end_title.add_theme_font_size_override("font_size", 58)
	_end_title.add_theme_color_override("font_color", Color(0.96, 0.82, 0.55))
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_end_title)

	_end_body = Label.new()
	_end_body.add_theme_font_size_override("font_size", 34)
	_end_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_end_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_body.custom_minimum_size = Vector2(1000, 0)
	box.add_child(_end_body)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 16)
	box.add_child(actions)

	_ending_preview = Button.new()
	_ending_preview.name = "ViewCurrentEnding"
	_ending_preview.text = "查看本次结局"
	_ending_preview.focus_mode = Control.FOCUS_NONE
	_ending_preview.custom_minimum_size = Vector2(380, 92)
	_ending_preview.theme_type_variation = &"PrimaryButton"
	_ending_preview.pressed.connect(func() -> void: ending_preview_requested.emit(_ending_preview_id))
	_ending_preview.hide()
	actions.add_child(_ending_preview)

	var back := Button.new()
	back.name = "ReturnToTitle"
	back.text = "保存并返回标题"
	back.focus_mode = Control.FOCUS_NONE
	back.custom_minimum_size = Vector2(460, 92)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.add_theme_stylebox_override("normal", _pill_style(
		UiStyle.with_alpha(UiStyle.PLUM, 0.94), UiStyle.with_alpha(UiStyle.GOLD, 0.62)))
	back.pressed.connect(_request_exit)
	actions.add_child(back)


func _build_pause() -> void:
	_pause_overlay = preload("res://game/pause_menu.gd").new()
	_pause_overlay.include_activities = true
	_pause_overlay.reading_size_available = true
	_pause_overlay.prepare_slot_save = checkpoint
	add_child(_pause_overlay)
	_pause_overlay.reading_size_requested.connect(_toggle_reading_size)
	_pause_overlay.manual_slot_loaded.connect(manual_slot_loaded.emit)
	_pause_overlay.resume_requested.connect(_pause_continue)
	_pause_overlay.save_requested.connect(_pause_save)
	_pause_overlay.title_requested.connect(_pause_title)
	_pause_overlay.shop_requested.connect(_open_activity.bind("shop"))
	_pause_overlay.wardrobe_requested.connect(_open_activity.bind("wardrobe"))
	_pause_overlay.endings_requested.connect(_open_activity.bind("endings"))
	_pause_overlay.set_schedule_advance_available(false)
	_pause_overlay.set_activities_available(false)


## 剧情内暂停不带活动入口；只有行动地图/小游戏暂停才露出商店、换装、结局回顾。
func _open_activity(kind: String) -> void:
	if _activity_open:
		return
	if _activity_backdrop == null:
		_activity_backdrop = ColorRect.new()
		_activity_backdrop.color = UiStyle.PLUM_DEEP
		_activity_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_activity_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_activity_backdrop)
	var screen: Control = null
	match kind:
		"shop":
			if _shop == null:
				_shop = load("res://game/shop_screen.gd").new()
				_shop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				add_child(_shop)
				_shop.exit_requested.connect(_close_activity)
			screen = _shop
		"wardrobe":
			if _wardrobe == null:
				_wardrobe = load("res://game/wardrobe_screen.gd").new()
				_wardrobe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				add_child(_wardrobe)
				_wardrobe.exit_requested.connect(_close_activity)
			screen = _wardrobe
		"endings":
			if _endings == null:
				_endings = load("res://game/ending_screen.gd").new()
				_endings.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				add_child(_endings)
				_endings.exit_requested.connect(_close_activity)
			screen = _endings
	if screen == null:
		return
	_activity_open = true
	_pause_overlay.hide()
	_action_map.hide()
	_activity_backdrop.show()
	screen.show()
	screen.call("open")


func _close_activity() -> void:
	for screen: Control in [_shop, _wardrobe, _endings]:
		if screen != null:
			screen.hide()
	if _activity_backdrop != null:
		_activity_backdrop.hide()
	_action_map.show()
	_activity_open = false
	_paused = true
	_pause_overlay.set_activities_available(_action_map.visible)
	_pause_overlay.open()


## 原版每天开头有 ViewDay 日期卡；移植版用它交代新的日程日，短暂显示后自动淡出。
func _build_day_card() -> void:
	_day_card = Control.new()
	_day_card.name = "DayCard"
	_day_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_day_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_day_card.visible = false
	_day_card.gui_input.connect(_on_day_card_input)
	add_child(_day_card)

	var scrim := ColorRect.new()
	scrim.color = Color(0.03, 0.02, 0.05, 0.62)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_day_card.add_child(scrim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_day_card.add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiStyle.card_style(36))
	card.custom_minimum_size = Vector2(560, 0)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)

	_day_card_title = Label.new()
	_day_card_title.add_theme_font_size_override("font_size", 84)
	_day_card_title.add_theme_color_override("font_color", Color(0.96, 0.82, 0.55))
	_day_card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiStyle.outline(_day_card_title, 12)
	box.add_child(_day_card_title)

	var period := Label.new()
	period.name = "Period"
	period.text = GameState.PERIODS[0] if not GameState.PERIODS.is_empty() else ""
	period.add_theme_font_size_override("font_size", 34)
	period.add_theme_color_override("font_color", UiStyle.with_alpha(UiStyle.CREAM, 0.82))
	period.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(period)


func show_day_card(day: int, period := 0) -> void:
	if _day_card == null:
		return
	_day_card_title.text = "第 %d 天" % day
	var period_label := _day_card.find_child("Period", true, false) as Label
	if period_label != null and period >= 0 and period < GameState.PERIODS.size():
		period_label.text = GameState.PERIODS[period]
	_set_day_card_chrome_alpha(0.0)
	_day_card.visible = true
	_day_card.modulate.a = 0.0
	if _day_card_tween != null and _day_card_tween.is_valid():
		_day_card_tween.kill()
	_day_card_tween = create_tween()
	_day_card_tween.tween_property(_day_card, "modulate:a", 1.0, 0.18)
	_day_card_tween.tween_interval(1.15)
	_tween_day_card_out(0.28)


func _on_day_card_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_dismiss_day_card()
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		_dismiss_day_card()


func _dismiss_day_card() -> void:
	if _day_card == null or not _day_card.visible:
		return
	if _day_card_tween != null and _day_card_tween.is_valid():
		_day_card_tween.kill()
	_day_card_tween = create_tween()
	_tween_day_card_out(0.12)


## 卡片淡出的同时让对话区淡回来，结束后再恢复打字。
func _tween_day_card_out(duration: float) -> void:
	_day_card_tween.tween_property(_day_card, "modulate:a", 0.0, duration)
	for item: CanvasItem in [_panel, _choice_heading, _choice_box, _top, _action_map]:
		_day_card_tween.parallel().tween_property(item, "modulate:a", 1.0, duration)
	_day_card_tween.parallel().tween_property(_chii_button, "self_modulate:a", 1.0, duration)
	_day_card_tween.tween_callback(_hide_day_card)


## 日期卡期间只把对话区/选项/顶栏/和唧按钮调成透明，不改它们的 visible：
## 卡片下面的节点照常推进时（探针直接调 _advance），界面状态不会被旧快照盖掉。
## 和唧按钮的 modulate 归提示闪烁用，这里用 self_modulate（文字和底板都是按钮自己画的）。
func _set_day_card_chrome_alpha(alpha: float) -> void:
	for item: CanvasItem in [_panel, _choice_heading, _choice_box, _top, _action_map]:
		item.modulate.a = alpha
	_chii_button.self_modulate.a = alpha


func _hide_day_card() -> void:
	_day_card.visible = false
	_set_day_card_chrome_alpha(1.0)


func _reset_day_card() -> void:
	if _day_card_tween != null and _day_card_tween.is_valid():
		_day_card_tween.kill()
	_hide_day_card()


func _toggle_pause() -> void:
	if _end_overlay.visible:
		return
	if _paused:
		_pause_continue()
	else:
		_paused = true
		_pause_overlay.set_activities_available(_action_map.visible)
		_pause_overlay.open()


func _pause_continue() -> void:
	if _pause_overlay.back_from_slots():
		return
	_paused = false
	_pause_overlay.hide()


func _pause_save() -> void:
	_pause_overlay.show_save_result(checkpoint())


func _pause_title() -> void:
	if _track_position:
		var error := checkpoint()
		if error != OK:
			_pause_overlay.show_save_result(error)
			return
	exit_requested.emit()


func _layout() -> void:
	if _panel == null:
		return
	var w := size.x
	var h := size.y
	if w <= 1.0 or h <= 1.0:
		return
	var m := _margins.insets
	_action_map.set_safe_insets(m)
	var avail_w := maxf(0.0, w - m.x - m.z)
	var bottom := maxf(h * 0.035, 18.0) + m.w
	# 20:9/21:9 上不把台词拉成超长行：对话区最大 1760 宽并居中。
	var panel_w := minf(avail_w * 0.91, 1760.0)
	var panel_x := m.x + (avail_w - panel_w) * 0.5
	var panel_height := _dialogue_height(panel_w)
	_panel.position = Vector2(panel_x, h - panel_height - bottom)
	_panel.size = Vector2(panel_w, panel_height)
	if _advance_hint != null:
		_advance_hint.position = _panel.position + Vector2(panel_w - 54.0, panel_height - 46.0)
		_advance_hint.size = Vector2(38.0, 34.0)
	var choice_w := minf(avail_w * 0.78, 1180.0)
	var choice_x := m.x + (avail_w - choice_w) * 0.5
	var choice_top := m.y + 120.0
	var choice_bottom := _panel.position.y - 20.0 if _panel.visible else h - bottom
	var count := _choice_box.get_child_count()
	var separation := _choice_box.get_theme_constant("separation")
	var choice_height := maxf(0.0, choice_bottom - choice_top - 82.0)
	var card_height := clampf((choice_height - maxi(count - 1, 0) * separation) / maxi(count, 1), 76.0, 104.0)
	for card: Control in _choice_box.get_children():
		card.custom_minimum_size.y = card_height
	var list_height := _choice_box.get_combined_minimum_size().y
	var choice_y := choice_top + maxf(0.0, (choice_bottom - choice_top - list_height - 66.0) * 0.5)
	_choice_heading.position = Vector2(choice_x, choice_y)
	_choice_heading.size = Vector2(choice_w, 55.0)
	_choice_heading.visible = _choice_box.visible
	_choice_box.position = Vector2(choice_x, choice_y + 66.0)
	_choice_box.size = Vector2(choice_w, list_height)
	# 手机横屏顶部有系统手势/状态栏热区，顶栏压低到热区以下，避免按钮点不到。
	_top.position = Vector2(panel_x, m.y + h * 0.025 + 60.0)
	_top.size = Vector2(panel_w, 76)
	if _schedule_chip != null:
		# 换场时上下文可能被清空，空文本不该留下一个空胶囊；没有文本时既不画也不占位。
		_schedule_chip.visible = not _schedule_badge.text.is_empty()
		var stage_rect := _stage_rect()
		var text_width := 0.0
		var chip_font := _schedule_badge.get_theme_font("font")
		if chip_font != null:
			text_width = chip_font.get_string_size(_schedule_badge.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				_schedule_badge.get_theme_font_size("font_size")).x
		var chip_height := 46.0
		_schedule_chip.size = Vector2(
			minf(text_width + 32.0, maxf(0.0, stage_rect.size.x - 32.0)), chip_height)
		_schedule_chip.position = Vector2(stage_rect.position.x + 16.0,
			_top.position.y + (76.0 - chip_height) * 0.5)
	_chii_button.position = Vector2(panel_x + panel_w - 286, h * 0.40)
	_chii_button.size = Vector2(286, 104)
	if _history_frame != null:
		var side := maxf(24.0, (avail_w - minf(avail_w, HISTORY_MAX_WIDTH)) * 0.5)
		var vertical := maxf(20.0, h * 0.035)
		_history_frame.add_theme_constant_override("margin_left", int(side + m.x))
		_history_frame.add_theme_constant_override("margin_right", int(side + m.z))
		_history_frame.add_theme_constant_override("margin_top", int(vertical + m.y))
		_history_frame.add_theme_constant_override("margin_bottom", int(vertical + m.w))
	_refresh_portrait_rect()


func _dialogue_height(panel_width: float) -> float:
	var text_width := panel_width - DIALOGUE_PAD_X * 2
	if _face.visible:
		text_width -= FACE_SIZE + DIALOGUE_GAP
	var font := _text_label.get_theme_font("font")
	var font_size := _text_label.get_theme_font_size("font_size")
	var line_height := font.get_height(font_size)
	var flags := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	var text_height := font.get_multiline_string_size(
		_text_label.text, HORIZONTAL_ALIGNMENT_LEFT, maxf(1.0, text_width), font_size, -1, flags).y
	var line_count := maxi(1, roundi(text_height / line_height))
	var height := text_height + (line_count - 1) * DIALOGUE_LINE_SPACING
	if _name_label.visible:
		height += _name_label.get_minimum_size().y + 8
	if _face.visible:
		height = maxf(height, FACE_SIZE)
	return ceilf(maxf(height + DIALOGUE_PAD_Y * 2, 220.0 if line_count <= 2 else 304.0))


func _stage_rect() -> Rect2:
	if _stage == null:
		return Rect2(Vector2.ZERO, size)
	var computed: Dictionary = _stage.layout()
	var rect: Rect2 = computed.get("texture_rect", Rect2())
	return rect if rect.has_area() else Rect2(Vector2.ZERO, size)


func _refresh_portrait_rect() -> void:
	if _portrait.texture == null or not _portrait.visible:
		return
	var texture_size := _portrait.texture.get_size()
	if texture_size.x <= 0.0 or texture_size.y <= 0.0:
		return
	var target_height := size.y * 0.70
	var target_width := target_height * texture_size.x / texture_size.y
	_portrait.size = Vector2(target_width, target_height)
	var m := _margins.insets
	# 立绘贴住 4:3 画面右缘，而不是宽屏最右边，避免和原画脱节。
	var art_right := size.x
	if _stage != null:
		var computed: Dictionary = _stage.layout()
		var rect: Rect2 = computed.get("texture_rect", Rect2())
		if rect.has_area():
			art_right = rect.end.x
	art_right = minf(art_right, size.x - m.z)
	_portrait.position = Vector2(
		art_right - target_width - maxf(size.x * 0.02, 16.0),
		size.y - target_height - maxf(size.y * 0.02, 16.0) - m.w
	)


func _enter_node() -> void:
	var guard := 0
	while guard < 256:
		guard += 1
		var nodes: Array = _scene.get("nodes", [])
		if node_index < 0 or node_index >= nodes.size():
			_finish_scene()
			return
		var node: Dictionary = nodes[node_index]
		var kind := str(node.get("type", ""))
		# 条件不满足的节点不显示、不播音效、不写位置；直接跳过。
		# branch 的 condition 是 VM cmp/bool 表达式，由下面的 vm_condition_met
		# 求值；不能先交给声明式 condition_met，否则会把分支节点当普通节点跳过，
		# 形成 jump → branch → jump 的无限递归。
		if kind != "branch" and not _runner.condition_met(node.get("condition", null)):
			node_index += 1
			continue
		_node = node
		node_changed.emit(scene_id, node_index)
		if kind in ["set", "flag"] and not _effects_settled(node):
			_stop_auto_advance()
			_show_choices({
				"prompt": "无法写入自动存档",
				"options": [{"text": "写入自动存档", "node": node_index}],
			})
			if _track_position:
				GameState.set_position(scene_id, node_index)
			return
		# 所有 BGM / SE / VOICE 请求都经过统一音频层；换行时 voice 自动打断。
		AudioLayer.play_cues(node)
		_apply_visual(node)
		match kind:
			"say":
				_show_say(node)
				_update_chii_visibility()
				if _track_position:
					GameState.set_position(scene_id, node_index)
				return
			"choice":
				if _show_choices(node):
					_update_chii_visibility()
					if _track_position:
						GameState.set_position(scene_id, node_index)
					return
				node_index += 1
			"jump":
				var target := {"scene": str(node.get("scene", "")), "node": int(node.get("node", 0))}
				_goto(target)
				return
			"branch":
				var condition_met: bool = _runner.vm_condition_met(node.get("condition", null), _vm_arg1)
				var target_index := int(node.get("when_true" if condition_met else "when_false", -1))
				if target_index >= 0 and target_index < nodes.size():
					node_index = target_index
					_enter_node()
				else:
					node_index += 1
				return
			"set", "flag":
				node_index += 1
			"minigame":
				var win: Dictionary = node.get("on_win", {})
				_stop_auto_advance()
				GameState.set_position(scene_id, node_index)
				minigame_requested.emit(str(node.get("mode", "morning_exercise")), int(node.get("level", 1)),
					str(win.get("scene", scene_id)), int(win.get("node", 0)))
				return
			"map":
				_stop_auto_advance()
				map_requested.emit(str(node.get("map", "")), scene_id, node_index)
				return
			"end":
				if _flow_mode:
					_finish_flow_scene()
				else:
					_show_end(node)
				return
			"vm":
				var effect: Variant = node.get("vm_effect", {})
				if effect is Dictionary and _run_chi_reaction(effect):
					if _track_position:
						GameState.set_position(scene_id, node_index)
					return
				node_index += 1
			_:
				node_index += 1


func _show_say(node: Dictionary) -> void:
	var speaker := str(node.get("speaker", ""))
	var body := str(node.get("text", ""))
	if body.is_empty():
		body = SceneData.text(str(node.get("line", "")))
	_name_label.text = speaker
	_name_label.visible = not speaker.is_empty()
	_panel.visible = true
	_choice_box.visible = false
	_full_text = body
	_chars = 0.0
	_typing = true
	_auto_timer = 0.0
	_text_label.text = body
	_text_label.visible_characters = 0
	_layout()
	if _skip:
		_reveal()
	_last_dialogue = {"speaker": speaker, "text": body, "scene": scene_id, "node": node_index}
	_add_history(_last_dialogue)
	_play_hint(node)


func _show_choices(node: Dictionary) -> bool:
	for child in _choice_box.get_children():
		_choice_box.remove_child(child)
		child.queue_free()
	_typing = false
	_text_label.visible_characters = -1
	var prompt := str(node.get("prompt", ""))
	if prompt.ends_with(" · VM"):
		prompt = "请选择"
	_choice_heading.text = prompt
	_panel.visible = not _last_dialogue.is_empty()
	_name_label.text = str(_last_dialogue.get("speaker", ""))
	_name_label.visible = not _name_label.text.is_empty()
	_text_label.text = str(_last_dialogue.get("text", ""))
	var options: Array = node.get("options", [])
	var shown := 0
	for raw: Variant in options:
		if not raw is Dictionary:
			continue
		var option: Dictionary = raw
		if not _runner.option_available(option):
			continue
		var button := Button.new()
		button.text = str(option.get("text", "……"))
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(0, 104)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.add_theme_font_size_override("font_size", 42 if _reading_large else 36)
		var style := UiStyle.glass_style(22, 0.93)
		button.add_theme_stylebox_override("normal", style)
		button.add_theme_stylebox_override("hover", UiStyle.pill(
			Color(0.20, 0.12, 0.23, 0.96), UiStyle.GOLD_LIGHT, 22))
		button.pressed.connect(_on_choice.bind(option))
		_choice_box.add_child(button)
		shown += 1
	_choice_box.visible = shown > 0
	_layout()
	return shown > 0


func _on_choice(option: Dictionary) -> void:
	if not _choice_box.visible:
		return
	if not _effects_settled(option):
		_stop_auto_advance()
		_text_label.text = "无法写入自动存档"
		_layout()
		return
	_choice_box.visible = false
	_choice_heading.hide()
	if option.has("vm_arg1"):
		_vm_arg1 = int(option["vm_arg1"])
	_goto(option)


func _goto(target: Dictionary) -> void:
	var next_scene := str(target.get("scene", scene_id))
	var next_node := int(target.get("node", 0))
	if next_scene.is_empty() or next_scene == scene_id:
		node_index = maxi(0, next_node)
		_enter_node()
	else:
		load_scene(next_scene, next_node, _track_position, {}, false, _flow_mode)


func _effects_settled(event: Dictionary) -> bool:
	# 读档后重走已结算的分支时无需再写入；未领取的奖励必须写入成功后才能继续。
	return GameState.has_once(str(event.get("once", ""))) or _runner.apply_effects(event)


## 执行 AddChiParam* helper body 的事件序列。
## 不是把整条调用当 no-op：SE、Chi 窗口和 Print 文本都按 body 顺序发出；
## DrawChi 的 pose 没有已证实的贴图映射，因此只记录 pose（显式 pose_only）。
func _run_chi_reaction(effect: Dictionary) -> bool:
	if str(effect.get("kind", "")) != "chi_reaction":
		return false
	var raw_events: Variant = effect.get("events", [])
	if not raw_events is Array or (raw_events as Array).is_empty():
		return false
	_chi_window_open = true
	_panel.visible = true
	for raw: Variant in raw_events:
		if not raw is Dictionary:
			continue
		var event: Dictionary = raw
		var kind := str(event.get("kind", ""))
		match kind:
			"play_sound":
				var asset := str(event.get("asset", ""))
				var available := bool(event.get("available", false))
				var played := false
				if available and not asset.is_empty():
					played = AudioLayer.request_se(asset)
				elif not asset.is_empty() and event.get("resolution") != "rom_absent":
					print("[chi] missing SE %s (resolution=missing_asset)" % asset)
				chi_event.emit(kind, {
					"sound_id": event.get("sound_id"), "asset": asset,
					"available": available, "played": played,
					"resolution": event.get("resolution", ""),
				})
			"get_current_cloth":
				chi_event.emit(kind, {
					"equipped": str(GameState.snapshot().get("equipped", "")),
					"resolution": event.get("resolution", ""),
				})
			"draw_chi":
				_chi_pose = int(event.get("pose", -1))
				chi_event.emit(kind, {
					"pose": _chi_pose, "asset": event.get("asset"),
					"resolution": event.get("resolution", ""),
				})
			"draw_chi_window":
				_chi_window_open = true
				_panel.visible = true
				chi_event.emit(kind, {
					"window": "chi", "args": event.get("args", []),
					"resolution": event.get("resolution", ""),
				})
			"print":
				var text := str(event.get("zh", ""))
				if text.is_empty():
					text = SceneData.text(str(event.get("line_id", "")))
				_show_say({"speaker": "唧", "text": text})
				chi_event.emit(kind, {
					"text_id": event.get("text_id"), "text": text,
					"line_id": event.get("line_id"),
					"resolution": event.get("resolution", ""),
				})
			_:
				chi_event.emit(kind, event)
	return true


func _apply_visual(node: Dictionary) -> void:
	_apply_asset_field("background", node)
	_apply_asset_field("cg", node)
	_apply_asset_field("portrait", node, true)
	if node.has("face"):
		_set_face(node.get("face", []))
	else:
		var config := SceneData.speaker_config(str(node.get("speaker", "")))
		# 说话人没有立绘时清掉上一位的立绘；否则唧之后切回秀树会残留唧的胸像。
		# 全屏事件 CG 上不叠加默认胸像。
		var stage_is_cg: bool = str(_stage.category) in ["02_cg", "02_prologue", "02_end"]
		if not node.has("portrait"):
			if stage_is_cg:
				_set_portrait([])
			else:
				_set_portrait(config.get("portrait", []))
		# 说话人没有头像时清掉上一位的脸，避免旁白或新角色沿用旧头像。
		_set_face(config.get("face", []))


func _apply_asset_field(field: String, node: Dictionary, is_portrait := false) -> void:
	if not node.has(field):
		return
	var pair: Variant = node.get(field)
	if not pair is Array or pair.size() != 2:
		return
	if is_portrait:
		_set_portrait(pair)
		return
	var cat := str(pair[0])
	var id := str(pair[1])
	if _stage.category != cat or _stage.asset_id != id or _stage.texture == null:
		_stage.show_asset(cat, id)
	if field == "cg":
		# 看到 CG 即记入鉴赏；写档失败不阻断当前台词。
		if _track_position and cat == "02_cg":
			GameState.unlock_gallery(id)
		_portrait.visible = false


func _set_portrait(pair: Variant) -> void:
	if not pair is Array or pair.size() != 2:
		_portrait.texture = null
		_portrait.visible = false
		return
	var texture := AssetResolver.load_texture(str(pair[0]), str(pair[1]))
	_portrait.texture = texture
	_portrait.visible = texture != null
	_refresh_portrait_rect()


func _set_face(pair: Variant) -> void:
	if not pair is Array or pair.size() != 2:
		_face.texture = null
		_face.visible = false
		return
	var texture := AssetResolver.load_texture(str(pair[0]), str(pair[1]))
	_face.texture = texture
	_face.visible = texture != null


## 触摸版没有 R 键：原版「按 R 聊天」的教学节点改为闪烁「和唧对话」按钮。
func _play_hint(node: Dictionary) -> void:
	if _hint_tween != null and _hint_tween.is_valid():
		_hint_tween.kill()
	_chii_button.modulate = Color.WHITE
	if str(node.get("highlight", "")) != "chii":
		return
	_hint_tween = create_tween()
	_hint_tween.set_loops(3)
	_hint_tween.tween_property(_chii_button, "modulate", Color(1.35, 1.28, 1.30), 0.22)
	_hint_tween.tween_property(_chii_button, "modulate", Color.WHITE, 0.22)


func _process(delta: float) -> void:
	_refresh_advance_hint()
	if _paused or _hide_ui or not is_visible_in_tree():
		return
	# 日期卡显示期间先停住当前句，让玩家先看到「第 N 天」再开始打字。
	if _day_card != null and _day_card.visible:
		return
	if _typing:
		_chars += TYPING_CPS * delta
		if _chars >= float(_full_text.length()):
			_reveal()
		else:
			_text_label.visible_characters = int(_chars)
	if _typing or has_choices() or _end_overlay.visible or _history_overlay.visible:
		return
	_auto_timer += delta
	var reading_delay := clampf(0.9 + _full_text.length() / 26.0, 1.5, 6.0)
	if _auto and _auto_timer >= reading_delay and not AudioLayer.is_voice_playing():
		_advance()
	elif _skip and _auto_timer >= 0.08:
		_advance()


func _reveal() -> void:
	_text_label.visible_characters = -1
	_typing = false
	_auto_timer = 0.0


func _refresh_advance_hint() -> void:
	if _advance_hint == null:
		return
	var visible_now := is_visible_in_tree() and not _paused and not _hide_ui and not _typing \
		and _panel.visible and not has_choices() and not _end_overlay.visible \
		and not _history_overlay.visible and (_day_card == null or not _day_card.visible) \
		and not _full_text.is_empty()
	_advance_hint.visible = visible_now
	if visible_now:
		_advance_hint.modulate.a = 0.35 + 0.55 * (0.5 + 0.5 * sin(Time.get_ticks_msec() / 240.0))


func _advance() -> void:
	if _paused:
		return
	if _history_overlay.visible:
		_close_history()
		return
	if _end_overlay.visible or has_choices():
		return
	if _hide_ui:
		_toggle_ui()
		return
	if _typing:
		_reveal()
		return
	if _interlude:
		_end_interlude()
		return
	node_index += 1
	_enter_node()


## 和唧对话是原版 R 键的触控替代；在原始 R 键教学节点之前不出现。
## 教程标记来自 scenes.json 的 highlight=chii，而不是写死节点号。
func _chii_available() -> bool:
	if not _track_position:
		return false
	if scene_id != "prologue":
		return true
	var nodes: Array = _scene.get("nodes", [])
	for i in mini(node_index + 1, nodes.size()):
		if str(nodes[i].get("highlight", "")) == "chii":
			return true
	return false


func _update_chii_visibility() -> void:
	if _chii_button != null:
		_chii_button.visible = _chii_available() and not _hide_ui


func _talk_to_chii() -> void:
	if not _chii_available() or _end_overlay.visible or has_choices():
		return
	# 连续点「和唧对话」时保留第一次进入前的台词快照；返回时恢复原句，
	# 不重跑节点，避免履历重复、音效重放和重新打字。
	if not _interlude:
		_interlude_resume = {
			"speaker": _name_label.text,
			"speaker_visible": _name_label.visible,
			"text": _full_text,
			"portrait": _portrait.texture,
			"portrait_visible": _portrait.visible,
			"face": _face.texture,
			"face_visible": _face.visible,
			"panel_visible": _panel.visible,
		}
	var line_id: String = CHII_LINES[_chii_talk_index % CHII_LINES.size()]
	_chii_talk_index += 1
	_interlude = true
	AudioLayer.begin_line()
	_set_portrait(["04_chii_bust_rgba", "00_BU_motohuku_bust04"])
	_set_face([])
	_name_label.text = "唧"
	_name_label.visible = true
	_panel.visible = true
	_full_text = SceneData.text(line_id)
	_chars = 0.0
	_typing = true
	_auto_timer = 0.0
	_text_label.text = _full_text
	_text_label.visible_characters = 0
	_layout()
	_add_history({"speaker": "唧", "text": _full_text, "scene": scene_id, "node": node_index})


func _end_interlude() -> void:
	_interlude = false
	var state := _interlude_resume
	_interlude_resume = {}
	if state.is_empty():
		_enter_node()
		return
	_name_label.text = str(state.get("speaker", ""))
	_name_label.visible = bool(state.get("speaker_visible", false))
	_full_text = str(state.get("text", ""))
	_text_label.text = _full_text
	_portrait.texture = state.get("portrait") as Texture2D
	_portrait.visible = bool(state.get("portrait_visible", false))
	_face.texture = state.get("face") as Texture2D
	_face.visible = bool(state.get("face_visible", false))
	_panel.visible = bool(state.get("panel_visible", true))
	_reveal()
	_layout()


func _toggle_auto() -> void:
	var enable := not _auto
	_stop_auto_advance()
	_auto = enable
	_auto_button.text = "自动:开" if _auto else "自动"
	_auto_timer = 0.0


func _toggle_skip() -> void:
	var enable := not _skip
	_stop_auto_advance()
	_skip = enable
	_skip_button.text = "快进:开" if _skip else "快进"
	_auto_timer = 0.0


## 进小游戏/地图/结尾前必须停掉快进：VN 隐藏后仍在走 _process，
## 否则会直接越过小游戏节点把后续剧情跑完。
func _stop_auto_advance() -> void:
	_skip = false
	_auto = false
	_skip_button.text = "快进"
	_auto_button.text = "自动"


func _toggle_ui() -> void:
	if has_choices():
		return
	_hide_ui = not _hide_ui
	_panel.visible = not _hide_ui
	_top.visible = not _hide_ui
	_chii_button.visible = _chii_available() and not _hide_ui


func _add_history(entry: Dictionary) -> void:
	if _history.is_empty() or _history[-1] != entry:
		_history.append(entry)
	if _history.size() > HISTORY_SESSION_LIMIT:
		_history.pop_front()


func _open_history() -> void:
	_history_start = maxi(0, _history.size() - HISTORY_PAGE_SIZE)
	_history_overlay.show()
	_render_history()
	_scroll_history.call_deferred(true)


func _render_history() -> void:
	for child in _history_list.get_children():
		_history_list.remove_child(child)
		child.queue_free()
	if _history_start > 0:
		var older := _top_button("更早的记录", _load_older_history)
		_history_list.add_child(older)
	if _history.is_empty():
		var empty := Label.new()
		empty.text = "还没有对白记录"
		_history_list.add_child(empty)
	for index in range(_history_start, _history.size()):
		var entry: Dictionary = _history[index]
		var speaker := str(entry.get("speaker", ""))
		var body := str(entry.get("text", ""))
		var label := Label.new()
		label.add_theme_font_size_override("font_size", 38 if _reading_large else 30)
		label.add_theme_color_override("font_color", UiStyle.GOLD_LIGHT if not speaker.is_empty() else UiStyle.CREAM)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.text = ("%s：%s" % [speaker, body]) if not speaker.is_empty() else body
		_history_list.add_child(label)


func _load_older_history() -> void:
	_history_start = maxi(0, _history_start - HISTORY_PAGE_SIZE)
	_render_history()
	_scroll_history.call_deferred(false)


func _scroll_history(latest: bool) -> void:
	await get_tree().process_frame
	if _history_overlay.visible:
		_history_scroll.scroll_vertical = int(_history_scroll.get_v_scroll_bar().max_value) if latest else 0


func _close_history() -> void:
	_history_overlay.visible = false


func _apply_reading_size() -> void:
	_reading_large = UiStyle.reading_large()
	_pause_overlay.set_reading_large(_reading_large)
	_text_label.add_theme_font_size_override("font_size", 50 if _reading_large else 40)
	for card: Control in _choice_box.get_children():
		card.add_theme_font_size_override("font_size", 42 if _reading_large else 36)
	_action_map.set_large_text(_reading_large)
	_layout()


func _toggle_reading_size() -> void:
	UiStyle.set_reading_large(not _reading_large)
	_apply_reading_size()


## 日程之外的段落（序章、普通事件、结局）不该顶着上一场的日期。
func _clear_flow_context() -> void:
	_context_day = -1
	if _schedule_chip == null:
		return
	_schedule_badge.text = ""
	_schedule_chip.visible = false


func show_flow_context(day: int, location := "") -> void:
	var label := GameState.schedule_label()
	_schedule_badge.text = label if location.is_empty() else label + " · " + location
	_schedule_chip.visible = not _schedule_badge.text.is_empty()
	# 文本变了要重新排版，否则底片会停在 0 宽的空胶囊上。
	_layout()
	if day != _context_day:
		_context_day = day
		_schedule_badge.modulate.a = 0.45
		create_tween().tween_property(_schedule_badge, "modulate:a", 1.0, 0.3)


func _show_end(node: Dictionary, save_position := true) -> void:
	AudioLayer.begin_line()
	_paused = false
	_pause_overlay.visible = false
	_panel.visible = false
	_choice_box.visible = false
	_choice_heading.hide()
	_action_map.hide()
	_top.visible = false
	_clear_flow_context()
	_chii_button.visible = false
	_portrait.visible = false
	_end_title.text = str(node.get("title", "结束"))
	_end_body.text = str(node.get("text", ""))
	_end_overlay.modulate.a = 1.0
	_ending_preview.hide()
	_end_overlay.visible = true
	if _track_position:
		# 结局条件来自 event_vm.json 的 END 块；命中才登记。
		ENDING_REGISTRY.new().check_and_unlock(GameState)
	if save_position:
		checkpoint()


func _finish_scene() -> void:
	if _flow_mode:
		_finish_flow_scene()
		return
	var next_scene := str(_scene.get("next", ""))
	if not next_scene.is_empty():
		load_scene(next_scene, 0)
		return
	_show_end({"title": str(_scene.get("title", "场景结束")), "text": "本场景没有后续节点。"})


## 地图覆盖层留在 VN 中，共用日期卡、暂停菜单和当前日程存档。
func present_flow_choice(prompt: String, options: Array) -> void:
	_flow_choice = true
	_stop_auto_advance()
	_reset_day_card()
	_typing = false
	_panel.hide()
	_choice_box.hide()
	_choice_heading.hide()
	_top.hide()
	_chii_button.visible = false
	_last_dialogue = {}
	_action_map.present(prompt, options, _reading_large)
	if _action_map.choice_buttons().is_empty():
		_show_error("日程选择没有可用项：" + prompt)


func has_choices() -> bool:
	return _action_map.visible or _choice_box.visible


func choice_buttons() -> Array:
	return _action_map.choice_buttons() if _action_map.visible else _choice_box.get_children()


func _on_map_option(option: Dictionary) -> void:
	if not _flow_choice or _paused:
		return
	_flow_choice = false
	_action_map.hide()
	flow_choice_selected.emit(option)


func show_flow_end(title: String, text: String, save_result := OK, ending_id := "") -> void:
	_flow_mode = false
	_flow_choice = false
	_flow_end = true
	_track_position = false
	if save_result != OK:
		text += "\n" + SAVE_RETRY_TEXT
	_show_end({"title": title, "text": text}, false)
	_ending_preview_id = ending_id
	_ending_preview.visible = not ending_id.is_empty()


## 通关结束卡从黑底淡入；截图/无头用例不调用，保持一次成型。
func fade_in_end_card() -> void:
	if not _end_overlay.visible:
		return
	_end_overlay.modulate.a = 0.0
	create_tween().tween_property(_end_overlay, "modulate:a", 1.0, 0.35)


func _finish_flow_scene() -> void:
	_stop_auto_advance()
	_choice_box.visible = false
	_choice_heading.hide()
	_typing = false
	_text_label.visible_characters = -1
	_panel.visible = false
	_top.visible = false
	_chii_button.visible = false
	scene_finished.emit()


func _show_error(message: String) -> void:
	AudioLayer.begin_line()
	_scene = {}
	_panel.visible = false
	_choice_box.visible = false
	_choice_heading.hide()
	_action_map.hide()
	_top.visible = false
	_chii_button.visible = false
	_portrait.visible = false
	_end_title.text = "场景错误"
	_end_body.text = message
	_end_overlay.visible = true


func _request_exit() -> void:
	var result := checkpoint()
	if (_flow_end or _track_position) and result != OK:
		_end_body.text = SAVE_RETRY_TEXT
		return
	exit_requested.emit()


func _gui_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT and mouse.pressed:
			accept_event()
			_advance()
	elif event is InputEventScreenTouch:
		# With touch-to-mouse enabled, the generated mouse event is the click.
		if event.pressed and not ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true):
			accept_event()
			_advance()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	# 桌面/手柄：Enter、空格与手柄 A 等同一次点击；手机仍以触摸为主。
	if event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		if _day_card != null and _day_card.visible:
			_dismiss_day_card()
		elif _end_overlay.visible:
			return
		elif _history_overlay.visible:
			_close_history()
		elif _paused:
			_pause_continue()
		else:
			_advance()
		return
	if _day_card != null and _day_card.visible:
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			_dismiss_day_card()
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _end_overlay.visible:
			return
		if _history_overlay.visible:
			_close_history()
		elif _paused:
			_pause_continue()
		else:
			_toggle_pause()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready() and is_visible_in_tree():
		if _day_card != null and _day_card.visible:
			_dismiss_day_card()
			return
		if _end_overlay.visible:
			return
		if _history_overlay.visible:
			_close_history()
		elif _paused:
			_pause_continue()
		else:
			_toggle_pause()
