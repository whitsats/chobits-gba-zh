extends Control
## 28 帧 OP 过场：背景层 + 透明手势层叠加，按配置帧率推进。
## 播完自动结束；点击/触摸/任意按键可跳过。剧情由 GameState.op_seen 保证只播一次。

signal finished(skipped: bool)

const DEFAULT_FPS := 12.0
const DEFAULT_FRAMES := 28
const DEFAULT_BG_CATEGORY := "04_op_hands_anim_bg"
const DEFAULT_OVERLAY_CATEGORY := "04_op_hands_anim_rgba"
const DEFAULT_BG_PREFIX := "op_bg_"
const DEFAULT_OVERLAY_PREFIX := "op_hands_"

var fps := DEFAULT_FPS
var total_frames := 0
var log_frames := false

var _requested_frames := DEFAULT_FRAMES
var _bg_category := DEFAULT_BG_CATEGORY
var _overlay_category := DEFAULT_OVERLAY_CATEGORY
var _bg_prefix := DEFAULT_BG_PREFIX
var _overlay_prefix := DEFAULT_OVERLAY_PREFIX
var _background_ids: Array[String] = []
var _overlay_ids: Array[String] = []
var _backgrounds_loaded := 0
var _overlays_loaded := 0
var _elapsed := 0.0
var _frame_wait := 0.0
var _frame := -1
var _frames_shown := 0
var _done := false
var _skipped := false
var _build_done := false

var _bg: TextureRect
var _overlay: TextureRect
var _hint: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(false)
	_build()
	_build_done = true
	_load_frame_ids()
	visible = false


func _build() -> void:
	var black := ColorRect.new()
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.color = Color(0.015, 0.012, 0.020)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black)

	var stage := AspectRatioContainer.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.ratio = 4.0 / 3.0
	stage.stretch_mode = AspectRatioContainer.STRETCH_FIT
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)

	_bg = TextureRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_SCALE
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(_bg)

	_overlay = TextureRect.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_overlay.stretch_mode = TextureRect.STRETCH_SCALE
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(_overlay)

	_hint = Label.new()
	_hint.text = "点击 / 按键跳过"
	_hint.add_theme_font_size_override("font_size", 26)
	_hint.add_theme_color_override("font_color", Color(0.96, 0.90, 0.80, 0.82))
	_hint.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.8))
	_hint.add_theme_constant_override("outline_size", 5)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_hint.position = Vector2(-330, -74)
	_hint.size = Vector2(290, 46)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)


func configure(config: Dictionary) -> void:
	fps = clampf(float(config.get("fps", DEFAULT_FPS)), 1.0, 240.0)
	_requested_frames = maxi(1, int(config.get("frame_count", DEFAULT_FRAMES)))
	log_frames = bool(config.get("log_frames", false))
	_bg_category = str(config.get("background_category", DEFAULT_BG_CATEGORY))
	_overlay_category = str(config.get("overlay_category", DEFAULT_OVERLAY_CATEGORY))
	_bg_prefix = str(config.get("background_prefix", DEFAULT_BG_PREFIX))
	_overlay_prefix = str(config.get("overlay_prefix", DEFAULT_OVERLAY_PREFIX))
	if _build_done:
		_load_frame_ids()


func _collect_ids(category: String, prefix: String) -> Array[String]:
	var result: Array[String] = []
	for id in AssetResolver.list_ids(category):
		if prefix.is_empty() or str(id).begins_with(prefix):
			result.append(str(id))
	result.sort()
	return result


func _load_frame_ids() -> void:
	_background_ids = _collect_ids(_bg_category, _bg_prefix)
	_overlay_ids = _collect_ids(_overlay_category, _overlay_prefix)
	total_frames = mini(_requested_frames, mini(_background_ids.size(), _overlay_ids.size()))
	if total_frames <= 0:
		print("[op] no frames bg=%s/%d overlay=%s/%d" % [
			_bg_category, _background_ids.size(), _overlay_category, _overlay_ids.size(),
		])


func start() -> void:
	if _done:
		return
	if _background_ids.is_empty() or _overlay_ids.is_empty():
		_load_frame_ids()
	if total_frames <= 0:
		_finish(false)
		return
	_elapsed = 0.0
	_frame_wait = 1.0 / fps
	_frame = -1
	_frames_shown = 0
	visible = true
	set_process(true)
	print("[op] start frames=%d fps=%.1f" % [total_frames, fps])
	_set_frame(0)


func _process(delta: float) -> void:
	if _done:
		return
	_elapsed += delta
	_frame_wait -= delta
	if _frame_wait > 0.0:
		return
	# 渲染掉帧时宁可让动画慢一点，也不静默跳过帧；28 帧都会显示。
	if _frame >= total_frames - 1:
		_finish(false)
		return
	_set_frame(_frame + 1)
	_frame_wait = 1.0 / fps


func _set_frame(index: int) -> void:
	if index < 0:
		return
	index = mini(index, total_frames - 1)
	if index == _frame:
		return
	_frame = index
	_frames_shown += 1
	var background: Texture2D = AssetResolver.load_texture(_bg_category, _background_ids[index])
	var overlay: Texture2D = AssetResolver.load_texture(_overlay_category, _overlay_ids[index])
	if background != null:
		_backgrounds_loaded += 1
	else:
		print("[op] missing frame layer=%s index=%d id=%s" % [_bg_category, index, _background_ids[index]])
	if overlay != null:
		_overlays_loaded += 1
	else:
		print("[op] missing frame layer=%s index=%d id=%s" % [_overlay_category, index, _overlay_ids[index]])
	_bg.texture = background
	_overlay.texture = overlay
	if log_frames or index % 7 == 0 or index == total_frames - 1:
		print("[op] frame %02d/%02d bg=%s overlay=%s elapsed=%.3f" % [
			index, total_frames, _background_ids[index], _overlay_ids[index], _elapsed,
		])


func skip() -> void:
	if _done:
		return
	_finish(true)


func _finish(skipped: bool) -> void:
	if _done:
		return
	_done = true
	_skipped = skipped
	set_process(false)
	print("[op] finished frames=%d/%d shown=%d skipped=%s elapsed=%.3f fps=%.1f" % [
		_frame + 1, total_frames, _frames_shown, skipped, _elapsed, fps,
	])
	finished.emit(skipped)


func is_finished() -> bool:
	return _done


func was_skipped() -> bool:
	return _skipped


func current_frame_index() -> int:
	return _frame


func frames_shown() -> int:
	return _frames_shown


func configured_fps() -> float:
	return fps


func is_ready_to_play() -> bool:
	return total_frames > 0


func _gui_input(event: InputEvent) -> void:
	if not visible or _done:
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT and mouse.pressed:
			accept_event()
			skip()
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			accept_event()
			skip()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _done:
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			get_viewport().set_input_as_handled()
			skip()
