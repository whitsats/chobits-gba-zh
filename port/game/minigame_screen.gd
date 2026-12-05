extends Control
## 方案 A 小游戏触控屏：2/4/6/8 枚彩色动作圆键、8 格音符条、演示与作答两阶段。

signal finished(level: int, score: int, perfect: bool)
signal cancelled

const BUTTON_DIAMETER := 180.0
const ACTION_GAP := 18.0
const SPRITE_CATEGORY := "06_minigame_rgba"
const ACTION_SYMBOLS := ["●", "↑", "◀", "▶", "↻", "↓", "←", "→"]
const ACTION_ANIMS := {
	"morning_exercise": ["pom_a", "bow", "hoop_a", "hoop_b", "turn", "hoop_c", "wave_a", "wave_b"],
	"sumomo_dance": ["pom_a", "bow", "hoop_a", "hoop_b", "spin", "step", "pom_b", "pom_c"],
}

var _engine := MinigameEngine.new()
var _mode := "morning_exercise"
var _level := 1
var _seed := 0
var _practicing := false
var _action_clips: Dictionary = {}
var _idle_frames: Array[Texture2D] = []
var _action_frames: Array[Texture2D] = []
var _idle_time := 0.0
var _action_time := 0.0

var _stage: Control
var _hud: Panel
var _sprite: TextureRect
var _buttons: Array[Button] = []
var _notes: Array[PanelContainer] = []
var _note_labels: Array[Label] = []
var _title_label: Label
var _round_label: Label
var _score_label: Label
var _hint_label: Label
var _menu_button: Button
var _practice_button: Button
var _timer_track: ColorRect
var _timer_fill: ColorRect
var _result: ColorRect
var _result_title: Label
var _result_body: Label
var _result_legend: Label
var _beat_review: GridContainer
var _beat_review_labels: Array[Label] = []
var _result_practice_button: Button
var _retry_button: Button
var _continue_button: Button
var _margins := SafeMargins.new()


func _ready() -> void:
	theme = UiStyle.theme().duplicate()
	var readable := FontVariation.new()
	readable.base_font = theme.default_font
	readable.variation_opentype = {"wght": 500}
	theme.default_font = readable
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_build()
	_engine.event_occurred.connect(_on_engine_event)
	resized.connect(_layout)
	_margins.watch(self, _layout)
	_layout()


func start_game(mode: String, level: int, seed_value: int = 0) -> void:
	_mode = mode if MinigameEngine.MODES.has(mode) else "morning_exercise"
	_level = clampi(level, 1, 20)
	_seed = seed_value if seed_value != 0 else int(Time.get_ticks_usec())
	_load_sprite_frames()
	_begin_run(false)


func current_seed() -> int:
	# 暂停/退出时，始终保存正式关卡的种子。
	return _seed


func _begin_run(practice: bool) -> void:
	_practicing = practice
	_engine.configure(1 if practice else _level, _mode, _seed, practice)
	_idle_time = 0.0
	_action_time = 0.0
	_result.hide()
	var mode_title := MinigameEngine.mode_title(_mode)
	_title_label.text = "%s · 练习" % mode_title if practice else "%s · Lv.%d" % [mode_title, _level]
	_practice_button.text = "返回正式关卡" if practice else "先练习（不计分）"
	_refresh_buttons()
	_layout_notes(maxf(0.0, size.x - _margins.insets.x - _margins.insets.z), _margins.insets.x)
	_engine.start()
	_animate_buttons()
	_refresh_timer()


func _toggle_practice() -> void:
	_begin_run(not _practicing)


func _build() -> void:
	var stage_script := load("res://asset_stage.gd") as Script
	_stage = stage_script.new() as Control
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _stage.has_method("set_ambient_fill"):
		_stage.call("set_ambient_fill", true)
	add_child(_stage)
	var shown: bool = _stage.show_asset("06_minigame_rgba", "mg_frame_bg")
	if not shown:
		var fallback := ColorRect.new()
		fallback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fallback.color = Color(0.05, 0.08, 0.12)
		fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(fallback)

	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.02, 0.03, 0.06, 0.36)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	_hud = Panel.new()
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_theme_stylebox_override("panel", UiStyle.panel_style(
		Color(0.08, 0.05, 0.10, 0.66), UiStyle.with_alpha(UiStyle.GOLD, 0.30),
		22, 1, 14, 8, 8))
	add_child(_hud)

	_sprite = TextureRect.new()
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sprite)

	_title_label = _label(34, UiStyle.GOLD_LIGHT)
	UiStyle.outline(_title_label, 7)
	add_child(_title_label)
	_round_label = _label(32, UiStyle.CREAM)
	_round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiStyle.outline(_round_label, 6)
	add_child(_round_label)
	_score_label = _label(32, UiStyle.CREAM)
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UiStyle.outline(_score_label, 6)
	add_child(_score_label)
	_hint_label = _label(30, UiStyle.TEAL)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiStyle.outline(_hint_label, 6)
	add_child(_hint_label)

	_menu_button = Button.new()
	_menu_button.text = "菜单"
	_menu_button.add_theme_font_size_override("font_size", 28)
	_menu_button.focus_mode = Control.FOCUS_NONE
	_menu_button.pressed.connect(cancelled.emit)
	add_child(_menu_button)

	_timer_track = ColorRect.new()
	_timer_track.color = UiStyle.with_alpha(UiStyle.CREAM, 0.25)
	_timer_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_track.hide()
	add_child(_timer_track)
	_timer_fill = ColorRect.new()
	_timer_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_track.add_child(_timer_fill)

	for i in 8:
		var cell := PanelContainer.new()
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_theme_stylebox_override("panel", _cell_style(
			Color(0.08, 0.07, 0.10, 0.90), UiStyle.with_alpha(UiStyle.GOLD, 0.30)))
		var label := Label.new()
		label.text = str(i + 1)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 30)
		cell.add_child(label)
		add_child(cell)
		_notes.append(cell)
		_note_labels.append(label)

	for i in 8:
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size", 25)
		button.clip_text = true
		button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
		button.add_theme_color_override("font_outline_color", Color.TRANSPARENT)
		for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			button.add_theme_color_override(state, UiStyle.INK)
		button.pressed.connect(_on_action.bind(i))
		add_child(button)
		_buttons.append(button)

	_practice_button = _result_button("先练习（不计分）")
	_practice_button.hide()
	_practice_button.pressed.connect(_toggle_practice)
	add_child(_practice_button)

	_build_result()


func _build_result() -> void:
	_result = ColorRect.new()
	_result.color = Color(0.02, 0.03, 0.05, 0.88)
	_result.visible = false
	_result.mouse_filter = Control.MOUSE_FILTER_STOP
	_result.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_result)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result.add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiStyle.card_style(32))
	card.custom_minimum_size = Vector2(980, 0)
	center.add_child(card)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(860, 0)
	box.add_theme_constant_override("separation", 26)
	card.add_child(box)

	_result_title = Label.new()
	_result_title.add_theme_font_size_override("font_size", 64)
	_result_title.add_theme_color_override("font_color", Color(0.96, 0.82, 0.55))
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_result_title)

	_result_body = Label.new()
	_result_body.add_theme_font_size_override("font_size", 36)
	_result_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_body.custom_minimum_size = Vector2(820, 0)
	box.add_child(_result_body)

	_result_legend = _label(30, UiStyle.CREAM)
	_result_legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_result_legend)

	_beat_review = GridContainer.new()
	_beat_review.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_beat_review.add_theme_constant_override("h_separation", 10)
	_beat_review.add_theme_constant_override("v_separation", 6)
	box.add_child(_beat_review)
	for i in MinigameEngine.TOTAL_BEATS:
		var label := _label(24, UiStyle.CREAM)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.custom_minimum_size = Vector2(92, 38)
		_beat_review.add_child(label)
		_beat_review_labels.append(label)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 24)
	box.add_child(actions)

	_result_practice_button = _result_button("先练习（不计分）")
	_result_practice_button.pressed.connect(_toggle_practice)
	actions.add_child(_result_practice_button)
	_retry_button = _result_button("再来一次")
	_retry_button.pressed.connect(_retry)
	actions.add_child(_retry_button)
	_continue_button = _result_button("继续")
	_continue_button.pressed.connect(_continue)
	actions.add_child(_continue_button)


func _result_button(caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(300, 92)
	button.add_theme_font_size_override("font_size", 34)
	_style_result_button(button)
	return button


func _style_result_button(button: Button, primary := false) -> void:
	var fill := UiStyle.ROSE if primary else UiStyle.with_alpha(UiStyle.PLUM, 0.94)
	var hover := fill.lightened(0.08) if primary else Color(0.20, 0.12, 0.23, 0.97)
	var ink := UiStyle.INK if primary else UiStyle.CREAM
	button.add_theme_stylebox_override("normal", _cell_style(fill, UiStyle.GOLD, 16))
	button.add_theme_stylebox_override("hover", _cell_style(hover, UiStyle.GOLD_LIGHT, 16))
	button.add_theme_stylebox_override("pressed", _cell_style(hover, UiStyle.GOLD_LIGHT, 16))
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(key, ink)


func _label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _cell_style(fill: Color, border: Color, radius := 18) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style


func _layout() -> void:
	if _notes.is_empty():
		return
	var w := size.x
	var h := size.y
	if w <= 1.0 or h <= 1.0:
		return
	var m := _margins.insets
	var avail_w := maxf(0.0, w - m.x - m.z)
	# HUD 贴住 4:3 画面；动作圆键仍按整屏边缘排，方便双手拇指。
	var art := Rect2(0.0, 0.0, w, h)
	if _stage != null and _stage.has_method("layout"):
		var computed: Dictionary = _stage.layout()
		var rect: Rect2 = computed.get("texture_rect", Rect2())
		if rect.has_area():
			art = rect
	var art_w := maxf(0.0, art.size.x)
	var hud_left := maxf(art.position.x + 16, m.x)
	var hud_right := minf(art.end.x - 16, w - m.z)
	_hud.position = Vector2(hud_left, m.y + 10)
	_hud.size = Vector2(maxf(0.0, hud_right - hud_left), 96)
	_menu_button.size = Vector2(132, 74)
	_menu_button.position = Vector2(hud_right - _menu_button.size.x - 12, _hud.position.y + 11)
	_title_label.position = Vector2(maxf(art.position.x + art_w * 0.04, hud_left + 12), m.y + h * 0.03)
	_title_label.size = Vector2(art_w * 0.42, 52)
	_round_label.position = Vector2(art.position.x + art_w * 0.40, m.y + h * 0.03)
	_round_label.size = Vector2(art_w * 0.20, 48)
	_score_label.position = Vector2(art.position.x + art_w * 0.62, m.y + h * 0.03)
	_score_label.size = Vector2(maxf(0.0, _menu_button.position.x - 16 - _score_label.position.x), 48)
	_hint_label.position = Vector2(art.position.x + art_w * 0.25, m.y + h * 0.115)
	_hint_label.size = Vector2(art_w * 0.50, 48)
	_timer_track.position = _hint_label.position + Vector2(0.0, 52.0)
	_timer_track.size = Vector2(_hint_label.size.x, 8.0)
	_refresh_timer()

	_layout_notes(avail_w, m.x)

	_sprite.size = Vector2(h * 0.42, h * 0.42)
	var sprite_top := maxf(h * 0.30, _notes[0].position.y + _notes[0].size.y + 10.0)
	_sprite.position = Vector2(art.position.x + (art.size.x - _sprite.size.x) * 0.5, sprite_top)

	var avail_h := maxf(0.0, h - m.y - m.w)
	_practice_button.size = Vector2(300, 92)
	_practice_button.position = Vector2(m.x + (avail_w - _practice_button.size.x) * 0.5,
		h - m.w - _practice_button.size.y - 18)
	_layout_actions(avail_w, avail_h, m)


func _layout_notes(avail_w: float, left: float) -> void:
	var count := _engine.beats_in_round
	var gap := 14.0
	var note_size := clampf((avail_w - gap * (count - 1)) / count, 0.0, 104.0)
	var total := note_size * count + gap * (count - 1)
	var start_x := left + maxf(0.0, (avail_w - total) * 0.5)
	var top := maxf(size.y * 0.19, _timer_track.position.y + _timer_track.size.y + 10.0)
	for i in _notes.size():
		_notes[i].position = Vector2(start_x + i * (note_size + gap), top)
		_notes[i].size = Vector2(note_size, note_size)


func _layout_actions(avail_w: float, avail_h: float, margins: Vector4) -> void:
	# 每只手独立使用两行两列。按安全区分配实际点击矩形，间距覆盖所有动作。
	var edge_pad := minf(avail_w * 0.045, 90.0)
	var max_width := (avail_w - 2.0 * edge_pad - 3.0 * ACTION_GAP) * 0.25
	var diameter := maxf(0.0, minf(BUTTON_DIAMETER, minf(max_width, avail_h * 0.20)))
	var step := diameter + ACTION_GAP
	var row_top := margins.y + avail_h * 0.43
	for i in _buttons.size():
		var def: Dictionary = MinigameEngine.ACTION_DEFS[i]
		var slot := int(def["slot"])
		var outer_shift := float(slot < 2) * step
		var x := edge_pad + outer_shift
		if def["side"] == "right":
			x = avail_w - diameter - x
		var button := _buttons[i]
		button.position = Vector2(margins.x + x, row_top + float(slot % 2 == 0) * step)
		button.size = Vector2(diameter, diameter)
		button.add_theme_stylebox_override("normal", _button_style(i, false))
		button.add_theme_stylebox_override("hover", _button_style(i, true))
		button.add_theme_stylebox_override("pressed", _button_style(i, true))


func _button_style(action: int, bright: bool) -> StyleBoxFlat:
	var def: Dictionary = MinigameEngine.ACTION_DEFS[action]
	var color: Color = def["color"]
	var fill := color
	fill.a = 0.96 if bright else 0.88
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = Color(1.0, 0.97, 0.88, 0.95 if bright else 0.65)
	style.set_border_width_all(5)
	style.set_corner_radius_all(int(BUTTON_DIAMETER * 0.5))
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 10
	return style


func _refresh_buttons() -> void:
	var visible_ids := MinigameEngine.visible_actions(_engine.level)
	for i in _buttons.size():
		_buttons[i].text = _action_caption(i)
		_buttons[i].visible = i in visible_ids


func _action_caption(action: int) -> String:
	return "%s\n%s" % [ACTION_SYMBOLS[action], MinigameEngine.ACTION_DEFS[action]["label"]]


func _load_sprite_frames() -> void:
	var prefix := str(MinigameEngine.MODES[_mode]["sprite_prefix"])
	var ids := AssetResolver.list_ids(SPRITE_CATEGORY)
	_idle_frames = _collect_frames(ids, prefix + "_idle_")
	_action_clips.clear()
	for action in MinigameEngine.visible_actions(_level):
		var clip := str(ACTION_ANIMS[_mode][action])
		_action_clips[action] = _collect_frames(ids, prefix + "_" + clip + "_")
	if not _idle_frames.is_empty():
		_sprite.texture = _idle_frames[0]
	_sprite.visible = not _idle_frames.is_empty()


func _collect_frames(ids: PackedStringArray, prefix: String) -> Array[Texture2D]:
	var frames: Array[Texture2D] = []
	for id in ids:
		if not id.begins_with(prefix):
			continue
		var texture := AssetResolver.load_texture(SPRITE_CATEGORY, id)
		if texture != null:
			frames.append(texture)
	return frames


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_engine.advance(delta)
	_refresh_timer()
	_animate_sprite(delta)
	_animate_buttons()


func _on_engine_event(event: String, action: int) -> void:
	match event:
		"demo", "demo_beat":
			_hint_label.text = "看一遍动作，再照着点"
			if action >= 0:
				_play_action_animation(action)
				_play_tone(520.0 + 40.0 * action)
		"ready":
			_hint_label.text = "准备作答"
			_play_tone(620.0)
		"input_start":
			_hint_label.text = "轮到你：按刚才的顺序点 %d 下" % _engine.beats_in_round
			_play_tone(760.0)
		"hit":
			_hint_label.text = "命中，继续下一拍"
			_play_action_animation(action)
			_play_tone(880.0)
		"miss":
			_play_tone(220.0)
		"timeout":
			_hint_label.text = "超时，继续下一拍"
			_play_tone(180.0)
		"round_break":
			_hint_label.text = "第 %d 组完成：%d / 8" % [_engine.round_index + 1, _engine.round_score()]
		"done":
			_show_result()
	_refresh_round_ui()


func _refresh_timer() -> void:
	var ready := _engine.phase == MinigameEngine.Phase.READY
	_timer_track.visible = ready or _engine.phase == MinigameEngine.Phase.INPUT
	if not _timer_track.visible:
		return
	var duration := MinigameEngine.READY_SECONDS if ready else _engine.beat_duration()
	var remaining := 1.0 - clampf(_engine.beat_time / duration, 0.0, 1.0)
	_timer_fill.color = UiStyle.GOLD_LIGHT if ready else UiStyle.TEAL
	_timer_fill.size = Vector2(_timer_track.size.x * remaining, _timer_track.size.y)


func _animate_buttons() -> void:
	if _engine.phase != MinigameEngine.Phase.DEMO:
		for button in _buttons:
			button.modulate = Color.WHITE
		return
	var active := _engine.demo_action()
	for i in 8:
		var glow := lerpf(1.55, 1.07, clampf(_engine.beat_time / _engine.beat_duration(), 0.0, 1.0))
		_buttons[i].modulate = Color(glow, glow, glow) if i == active else Color(0.86, 0.86, 0.86)


func _animate_sprite(delta: float) -> void:
	if _idle_frames.is_empty():
		return
	if _action_time > 0.0 and not _action_frames.is_empty():
		_action_time -= delta
		var index := int((0.5 - _action_time) * 14.0) % _action_frames.size()
		_sprite.texture = _action_frames[index]
		return
	_idle_time += delta
	_sprite.texture = _idle_frames[int(_idle_time * 8.0) % _idle_frames.size()]


func _play_action_animation(action: int) -> void:
	if not _action_clips.has(action):
		return
	_action_frames = _action_clips[action]
	_action_time = 0.5 if not _action_frames.is_empty() else 0.0


func _refresh_round_ui() -> void:
	_round_label.text = "不计入剧情" if _practicing else "第 %d / 2 组" % (_engine.round_index + 1)
	_score_label.text = "%d / %d" % [_engine.score(), _engine.sequence.size()]
	_practice_button.visible = not _result.visible and (_practicing or (_engine.round_index == 0
		and _engine.phase in [MinigameEngine.Phase.DEMO, MinigameEngine.Phase.READY]))
	for i in _notes.size():
		var cell := _notes[i]
		cell.visible = i < _engine.beats_in_round
		if not cell.visible:
			continue
		var label := _note_labels[i]
		var index := _engine.round_index * _engine.beats_in_round + i
		var grade := _engine.beat_results[index]
		label.text = str(i + 1)
		var fill := Color(0.08, 0.07, 0.10, 0.90)
		var border := UiStyle.with_alpha(UiStyle.GOLD, 0.30)
		var ink := Color(0.75, 0.80, 0.86)
		if _engine.phase == MinigameEngine.Phase.DEMO and i < _engine.demo_revealed:
			label.text = _action_caption(_engine.sequence[index])
			fill = Color(0.98, 0.82, 0.42, 0.95)
			border = UiStyle.CREAM
			ink = UiStyle.INK
		elif _engine.phase == MinigameEngine.Phase.INPUT and i == _engine.beat_index:
			fill = UiStyle.TEAL
			border = UiStyle.CREAM
			ink = UiStyle.INK
		elif grade != MinigameEngine.BeatResult.PENDING:
			label.text = _grade_mark(grade)
			fill = _grade_color(grade, true)
			border = _grade_color(grade)
			ink = UiStyle.INK if grade == MinigameEngine.BeatResult.HIT else UiStyle.CREAM
		cell.add_theme_stylebox_override("panel", _cell_style(fill, border))
		label.add_theme_color_override("font_color", ink)


func _grade_mark(grade: int) -> String:
	match grade:
		MinigameEngine.BeatResult.HIT: return "✓"
		MinigameEngine.BeatResult.WRONG: return "×"
		MinigameEngine.BeatResult.TIMEOUT: return "–"
		_: return ""


func _grade_color(grade: int, background := false) -> Color:
	match grade:
		MinigameEngine.BeatResult.HIT: return Color(0.30, 0.72, 0.44) if background else Color(0.65, 0.95, 0.72)
		MinigameEngine.BeatResult.WRONG: return Color(0.62, 0.22, 0.24) if background else Color(0.95, 0.60, 0.60)
		_: return Color(0.21, 0.27, 0.36) if background else Color(0.68, 0.76, 0.86)


func _on_action(action: int) -> void:
	if not is_processing() or _engine.phase != MinigameEngine.Phase.INPUT:
		return
	var expected := _engine.current_expected()
	var result := _engine.submit(action)
	if result == "miss" and _engine.phase == MinigameEngine.Phase.INPUT:
		_hint_label.text = "点错了，正确是「%s」" % MinigameEngine.ACTION_DEFS[expected]["label"]
	_vibrate()


func _show_result() -> void:
	_result.show()
	_result_practice_button.visible = not _practicing and not _engine.perfect()
	_retry_button.visible = _practicing or not _engine.perfect()
	_retry_button.text = "再练一次" if _practicing else "再来一次"
	_continue_button.text = "开始正式关卡" if _practicing else "继续"
	var score := _engine.score()
	if _practicing:
		_result_title.text = "练习完成"
		_result_body.text = "练习成绩不影响剧情。"
	elif _engine.perfect():
		_result_title.text = "16 / 16　完美！"
		_result_body.text = ""
	else:
		_result_title.text = "%d / 16" % score
		if score >= MinigameEngine.PASSING_SCORE:
			_result_body.text = "已达标，可以继续剧情。"
		else:
			_result_body.text = "再命中 %d 拍即可达标。可以重试或继续剧情。" % (MinigameEngine.PASSING_SCORE - score)
	var should_retry := not _practicing and score < MinigameEngine.PASSING_SCORE
	_style_result_button(_retry_button, should_retry)
	_style_result_button(_continue_button, not should_retry)
	_fill_beat_review()
	_play_tone(1040.0)


func _fill_beat_review() -> void:
	_beat_review.columns = _engine.beats_in_round
	var wrong := 0
	var timeout := 0
	for index in _beat_review_labels.size():
		var label := _beat_review_labels[index]
		label.visible = index < _engine.sequence.size()
		if not label.visible:
			continue
		var grade := _engine.beat_results[index]
		var action := _engine.sequence[index]
		wrong += int(grade == MinigameEngine.BeatResult.WRONG)
		timeout += int(grade == MinigameEngine.BeatResult.TIMEOUT)
		label.text = "%s %s" % [MinigameEngine.ACTION_DEFS[action]["label"], _grade_mark(grade)]
		label.add_theme_color_override("font_color", _grade_color(grade))
	_result_legend.text = "✓ 命中 %d　·　× 按错 %d　·　– 超时 %d" % [_engine.score(), wrong, timeout]


func _retry() -> void:
	_begin_run(_practicing)


func _continue() -> void:
	if _engine.phase != MinigameEngine.Phase.DONE:
		return
	if _practicing:
		_begin_run(false)
	else:
		finished.emit(_engine.level, _engine.score(), _engine.perfect())


func _vibrate() -> void:
	if OS.has_feature("android"):
		Input.vibrate_handheld(18)


func _play_tone(frequency: float) -> void:
	AudioLayer.play_tone(frequency)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT and mouse.pressed:
			accept_event()
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready() and is_visible_in_tree():
		cancelled.emit()
