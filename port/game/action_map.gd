extends Control
## 主线行动地图。图像和地点锚点共用坐标系，事件跳转由 DayFlow 决定。

signal option_selected(option: Dictionary)
signal history_requested
signal menu_requested

var _frame: Control
var _board: Panel
var _ambient: TextureRect
var _art: TextureRect
var _markers: Control
var _other: VBoxContainer
var _other_heading: Label
var _heading: Label
var _schedule: Label
var _hint: Label
var _history: Button
var _menu: Button
var _skip: Button
var _buttons: Array[Button] = []
var _anchors: Dictionary = {}
var _pinned: Dictionary = {}
var _unpinned: Array[Button] = []
var _pins: Dictionary = {}
var _font: FontVariation
var _insets := Vector4.ZERO
var _large_text := false
var _custom_layout_loaded := false
## 图钉本身的触控半径（画布单位）。文字标签仍是主入口，图钉只是同一选项的第二个命中区。
const PIN_HIT_RADIUS := 40.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = FontVariation.new()
	_font.base_font = UiStyle.theme().default_font
	_font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 510}
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = UiStyle.PLUM_DEEP
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	# 4:3 底图在 20:9/21:9 上两侧留黑边：用同一张图压暗铺满，保留暗边但不空。
	_ambient = TextureRect.new()
	_ambient.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ambient.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ambient.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_ambient.modulate = Color(0.72, 0.68, 0.78, 0.20)
	_ambient.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ambient)
	_frame = Control.new()
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frame)
	_heading = _label("行动地图", 58, UiStyle.CREAM)
	_schedule = _label("", 30, UiStyle.GOLD_LIGHT)
	_hint = _label("", 29, UiStyle.MUTED)
	_history = _button("履历", false, _frame)
	_history.pressed.connect(history_requested.emit)
	_menu = _button("菜单", false, _frame)
	_menu.pressed.connect(menu_requested.emit)
	_board = Panel.new()
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.add_theme_stylebox_override("panel", UiStyle.panel_style(
		Color(0.13, 0.13, 0.19), UiStyle.with_alpha(UiStyle.GOLD, 0.45), 32, 2, 0, 0, 14))
	_frame.add_child(_board)
	_art = TextureRect.new()
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.add_child(_art)
	_markers = Control.new()
	_markers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# PASS：空白处不吃事件，落在图钉圆圈内才认领；文字标签按钮在它上层，仍然优先。
	_markers.mouse_filter = Control.MOUSE_FILTER_PASS
	_markers.draw.connect(_draw_markers)
	_markers.gui_input.connect(_on_pin_input)
	_board.add_child(_markers)
	_other = VBoxContainer.new()
	_other.add_theme_constant_override("separation", 14)
	_other.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(_other)
	_other_heading = _label("其他可去地点", 28, UiStyle.GOLD_LIGHT)
	_other_heading.reparent(_other, false)
	_load_board()
	resized.connect(_layout)
	_layout()


func present(prompt: String, options: Array, large_text: bool) -> void:
	for button in _buttons:
		button.get_parent().remove_child(button)
		button.queue_free()
	_buttons.clear()
	_pinned.clear()
	_unpinned.clear()
	_pins.clear()
	_skip = null
	_schedule.text = prompt.trim_prefix("行动地图 · ")
	for raw: Variant in options:
		if not raw is Dictionary:
			continue
		var option: Dictionary = raw
		var skip := str(option.get("id", "")) == "skip"
		var location := str(option.get("location_id", ""))
		var mapped := not skip and _anchors.has(location)
		var parent: Control = _board if mapped else _other
		if skip:
			parent = _frame
		var button := _button(str(option.get("text", "")), not skip, parent)
		button.pressed.connect(func() -> void: option_selected.emit(option))
		_buttons.append(button)
		button.set_meta("location_id", location)
		if option.has("flow_point"):
			button.set_meta("flow_point", option["flow_point"])
		if skip:
			_skip = button
		elif mapped:
			_pinned[button] = _anchors[location]
		else:
			_unpinned.append(button)
	_other.visible = not _unpinned.is_empty()
	_other_heading.text = "可去地点" if _pinned.is_empty() else "其他可去地点"
	_hint.text = "本时段没有可前往的地点" if _pinned.is_empty() and _unpinned.is_empty() else "点击高亮地点前往"
	show()
	set_large_text(large_text)


func choice_buttons() -> Array[Button]:
	return _buttons.duplicate()


func set_large_text(value: bool) -> void:
	_large_text = value
	for button in _buttons:
		button.add_theme_font_size_override("font_size", 42 if value else 34)
	_layout()


func set_safe_insets(insets: Vector4) -> void:
	_insets = insets
	_layout()


func _load_board() -> void:
	_custom_layout_loaded = _apply_layout_data(SceneData.action_map_layout())
	if not _custom_layout_loaded:
		_apply_layout_data(SceneData.map("day1"))


func _apply_layout_data(data: Dictionary) -> bool:
	var asset: Variant = data.get("background")
	if not asset is Array or (asset as Array).size() != 2:
		return false
	var texture := AssetResolver.load_texture(str(asset[0]), str(asset[1]))
	if texture == null:
		return false
	var locations: Variant = data.get("locations", [])
	if not locations is Array:
		return false
	var anchors := {}
	for raw: Variant in locations:
		if not raw is Dictionary:
			continue
		var id := str(raw.get("id", ""))
		var point: Variant = raw.get("anchor")
		if id.is_empty() or not point is Array or (point as Array).size() != 2:
			continue
		if not (point[0] is float or point[0] is int) or not (point[1] is float or point[1] is int):
			continue
		var anchor := Vector2(float(point[0]), float(point[1]))
		if anchor.is_finite() and anchor.x >= 0.0 and anchor.x <= 1.0 and anchor.y >= 0.0 and anchor.y <= 1.0:
			anchors[id] = anchor
	_art.texture = texture
	if _ambient != null:
		_ambient.texture = _ambient_texture(texture)
	_anchors = anchors
	return true


## 环境底只保留压暗的模糊色块：直接铺原图会把「云停之町」这类招牌放大到屏幕边缘，
## 看起来像贴图错位。缩到 40×30 再线性放大即可得到廉价模糊，招牌退成色块。
func _ambient_texture(source: Texture2D) -> Texture2D:
	var image := source.get_image()
	if image == null or image.is_empty():
		return source
	image.resize(40, 30, Image.INTERPOLATE_BILINEAR)
	return ImageTexture.create_from_image(image)


func _label(caption: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	_frame.add_child(label)
	return label


func _button(caption: String, primary: bool, parent: Control) -> Button:
	var button := Button.new()
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.add_theme_font_override("font", _font)
	if primary:
		button.theme_type_variation = &"PrimaryButton"
	else:
		button.add_theme_font_size_override("font_size", 30)
	parent.add_child(button)
	return button


func _layout() -> void:
	if _board == null or size.x <= 1.0 or size.y <= 1.0:
		return
	var safe := Rect2(Vector2(_insets.x, _insets.y),
		size - Vector2(_insets.x + _insets.z, _insets.y + _insets.w))
	var width := minf(1760.0, safe.size.x - 96.0)
	var top := maxf(32.0, safe.size.y * 0.045)
	var footer := 98.0
	_frame.position = safe.position + Vector2((safe.size.x - width) * 0.5, top)
	_frame.size = Vector2(width, safe.size.y - top * 2.0)
	_heading.position = Vector2(6, 0)
	_heading.size = Vector2(width * 0.52, 74)
	_schedule.position = Vector2(8, 80)
	_schedule.size = Vector2(width * 0.52, 42)
	# 手机横屏顶部有系统手势/状态栏热区，标题栏按钮下压到热区以下。
	_menu.position = Vector2(width - 154.0, 84)
	_menu.size = Vector2(154, 82)
	_history.position = _menu.position - Vector2(170, 0)
	_history.size = _menu.size
	var body_height := _frame.size.y - 144.0 - footer - 24.0
	var list_width := 0.0 if _unpinned.is_empty() else minf(430.0, width * 0.30)
	var image_room := width if list_width == 0.0 else width - list_width - 28.0
	var art_size := Vector2.ZERO
	if _art.texture != null:
		var native_size := _art.texture.get_size()
		art_size = native_size * minf(image_room / native_size.x, body_height / native_size.y)
	var content_width := art_size.x + list_width
	if art_size.x > 0.0 and list_width > 0.0:
		content_width += 28.0
	var body_x := (width - content_width) * 0.5
	_board.visible = art_size.x > 0.0
	_board.position = Vector2(body_x, 144 + (body_height - art_size.y) * 0.5)
	_board.size = art_size
	_art.size = art_size
	if list_width > 0.0:
		for button in _unpinned:
			button.custom_minimum_size.y = 98 if _large_text else 90
		var list_height := _other.get_combined_minimum_size().y
		var list_x := body_x + (art_size.x + 28.0 if art_size.x > 0.0 else 0.0)
		_other.position = Vector2(list_x, 144 + maxf(0.0, body_height - list_height) * 0.5)
		_other.size = Vector2(list_width, list_height)
	_hint.position = Vector2(8, _frame.size.y - footer)
	_hint.size = Vector2(width * 0.53, footer)
	if _skip != null:
		var skip_width := 440.0 if _large_text else 390.0
		_skip.position = Vector2(width - skip_width, _frame.size.y - footer)
		_skip.size = Vector2(skip_width, footer)
	_layout_markers(art_size)


func _layout_markers(art_size: Vector2) -> void:
	_pins.clear()
	var placed: Array[Rect2] = []
	for button: Button in _pinned:
		_pins[button] = art_size * _pinned[button]
	for button: Button in _pinned:
		var font_size := button.get_theme_font_size("font_size")
		var text_width := _font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		button.size = Vector2(clampf(ceilf(text_width + 60.0), 176.0, minf(350.0, art_size.x * 0.47)),
			98.0 if _large_text else 88.0)
		button.position = _place_label(button, art_size, placed)
		placed.append(button.get_rect())
	_markers.queue_redraw()


func _place_label(button: Button, art_size: Vector2, placed: Array[Rect2]) -> Vector2:
	var pin: Vector2 = _pins[button]
	var half := button.size * 0.5
	var candidates: Array[Vector2] = [
		pin + Vector2(0, -half.y - 18),
		pin + Vector2(0, half.y + 18),
		pin + Vector2(-half.x - 18, 0),
		pin + Vector2(half.x + 18, 0),
		pin + Vector2(-half.x, -half.y - 24),
		pin + Vector2(half.x, -half.y - 24),
		pin + Vector2(-half.x, half.y + 24),
		pin + Vector2(half.x, half.y + 24),
	]
	# 当相邻建筑按钮碰撞时，向外扩圈并尝试贴着已放置按钮外缘错开。
	for gap: float in [36.0, 64.0, 100.0, 140.0]:
		candidates.append(pin + Vector2(0, -half.y - gap))
		candidates.append(pin + Vector2(0, half.y + gap))
		candidates.append(pin + Vector2(-half.x - gap, 0))
		candidates.append(pin + Vector2(half.x + gap, 0))
		candidates.append(pin + Vector2(-half.x - gap * 0.6, -half.y - gap * 0.6))
		candidates.append(pin + Vector2(half.x + gap * 0.6, -half.y - gap * 0.6))
		candidates.append(pin + Vector2(-half.x - gap * 0.6, half.y + gap * 0.6))
		candidates.append(pin + Vector2(half.x + gap * 0.6, half.y + gap * 0.6))
	for occupied: Rect2 in placed:
		candidates.append(Vector2(pin.x, occupied.position.y - half.y - 12.0))
		candidates.append(Vector2(pin.x, occupied.end.y + half.y + 12.0))
		candidates.append(Vector2(occupied.position.x - half.x - 12.0, pin.y))
		candidates.append(Vector2(occupied.end.x + half.x + 12.0, pin.y))
	var min_center := half + Vector2(8, 8)
	var max_center := (art_size - half - Vector2(8, 8)).max(min_center)
	var best := Vector2.ZERO
	var best_cost := INF
	for raw_center: Vector2 in candidates:
		var center := raw_center.clamp(min_center, max_center)
		var rect := Rect2(center - half, button.size)
		var cost := center.distance_to(pin)
		for occupied: Rect2 in placed:
			if rect.grow(8).intersects(occupied):
				cost += 10000.0
		for other: Vector2 in _pins.values():
			if rect.grow(8).has_point(other):
				cost += 3000.0
		if cost < best_cost:
			best_cost = cost
			best = rect.position
	return best


## 图钉（玫瑰色圆点+引线）自己也算可点区域：手指落在圆点附近就等同于点中该地点的标签。
func _on_pin_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var best: Button = null
	var best_distance := PIN_HIT_RADIUS
	for button: Button in _pinned:
		var pin: Vector2 = _pins.get(button, Vector2.ZERO)
		var distance := mb.position.distance_to(pin)
		if distance <= best_distance:
			best_distance = distance
			best = button
	if best == null:
		return
	accept_event()
	best.pressed.emit()


func _draw_markers() -> void:
	# 面板的金色描边会被整块底图盖住，这里在地图外沿补一圈细金线，避免地图像直接贴在背景上。
	_markers.draw_rect(Rect2(Vector2(1.5, 1.5), size - Vector2(3.0, 3.0)),
		UiStyle.with_alpha(UiStyle.GOLD, 0.55), false, 3.0)
	for button: Button in _pins:
		var pin: Vector2 = _pins[button]
		var rect := button.get_rect()
		var edge := pin.clamp(rect.position, rect.end)
		_markers.draw_line(pin, edge, UiStyle.PLUM_DEEP, 7.0, true)
		_markers.draw_line(pin, edge, UiStyle.ROSE, 3.0, true)
		_markers.draw_circle(pin, 12, UiStyle.PLUM_DEEP, true, -1.0, true)
		_markers.draw_circle(pin, 7, UiStyle.ROSE, true, -1.0, true)
