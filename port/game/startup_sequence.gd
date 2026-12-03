extends Control
## 启动开场时间轴：标题/新建记录之后、序章之前播放。
##
## 数据：res://data/startup_sequence.json。播放器按原版冷启动 OP 的 5.25fps
## 推进 472 帧（约 89.9s）；B01 从 0.2s 起播，时间轴结束即交还序章。
## 手动模式供测试逐帧推进：StartupSequence.manual = true。

signal finished(skipped: bool)
signal audio_cue(frame: int, kind: String, id: String, evidence: String)

const TIMELINE_PATH := "res://data/startup_sequence.json"
const HINT_TEXT := "点击 / 按键跳过"
## 标题页“开始”按钮的释放事件可能跨场景落到启动播放器上；
## 启动后短暂只消费输入、不跳过，保证开头至少真正显示出来。
const SKIP_GUARD_MSEC := 800

var time_scale := 1.0
var manual := false

var fps := 5.25
var total_frames := 0
var bgm_id := ""
var bgm_start_frame := 0
var bgm_start_msec := 0
var bgm_evidence := ""
var segment_meta: Array = []

var _frames: Array = []
var _frame := -1
var _frames_shown := 0
var _wait := 0.0
var _done := false
var _skipped := false
var _bgm_sent := false
var _segment := ""
var _skip_guard_until := 0

var _bg: TextureRect
var _overlay: TextureRect
var _flash: ColorRect
var _hint: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(false)
	_build()
	load_timeline()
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

	# 闪电段前三帧白闪：代码效果，不是 op_flash_frame（那是带边框的标题卡）。
	_flash = ColorRect.new()
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(1, 1, 1, 0.85)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.visible = false
	add_child(_flash)

	_hint = Label.new()
	_hint.text = HINT_TEXT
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


func load_timeline(path := TIMELINE_PATH) -> bool:
	_frames.clear()
	segment_meta.clear()
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		printerr("[startup] timeline parse failed: ", path)
		return false
	var data: Dictionary = parsed
	fps = clampf(float(data.get("fps", 5.25)), 1.0, 240.0)
	var audio: Dictionary = data.get("audio", {})
	bgm_id = str(audio.get("id", ""))
	bgm_start_frame = int(audio.get("start_frame", 0))
	bgm_start_msec = maxi(0, int(audio.get("start_msec", 0)))
	bgm_evidence = str(audio.get("evidence", ""))

	for value: Variant in data.get("segments", []):
		if not value is Dictionary:
			continue
		var seg: Dictionary = value
		var sid := str(seg.get("id", ""))
		var kind := str(seg.get("kind", "frames"))
		var category := str(seg.get("category", ""))
		var overlay_category := str(seg.get("overlay_category", ""))
		var ids: Array = seg.get("ids", [])
		var overlay_ids: Array = seg.get("overlay_ids", [])
		segment_meta.append({
			"id": sid,
			"label": str(seg.get("label", sid)),
			"kind": kind,
			"evidence": str(seg.get("evidence", "")),
			"frames": 0,
		})
		var segment_index := segment_meta.size() - 1
		if kind == "frames":
			for i in ids.size():
				_frames.append({
					"segment": sid,
					"category": category,
					"id": str(ids[i]),
					"overlay_category": overlay_category,
					"overlay_id": str(overlay_ids[i]) if i < overlay_ids.size() else "",
				})
		elif kind == "still":
			var still_frames := maxi(1, int(seg.get("frames", 1)))
			var flashes: Array = seg.get("flash_frames", [])
			for i in still_frames:
				var is_flash := false
				for flash_value: Variant in flashes:
					if int(flash_value) == i:
						is_flash = true
						break
				_frames.append({
					"segment": sid,
					"category": category,
					"id": str(seg.get("asset_id", seg.get("id", ""))),
					"overlay_category": overlay_category,
					"overlay_id": str(seg.get("overlay_id", "")),
					"flash": is_flash,
				})
		elif kind == "stills":
			var per := maxi(1, int(seg.get("frames_per", 12)))
			for id_value: Variant in ids:
				for _i in per:
					_frames.append({
						"segment": sid,
						"category": category,
						"id": str(id_value),
						"overlay_category": "",
						"overlay_id": "",
					})
		segment_meta[segment_index]["frames"] = 0
	total_frames = _frames.size()
	# 按真实帧数回填每段帧数，README/测试不依赖手写数字。
	var counts := {}
	for frame: Dictionary in _frames:
		counts[str(frame["segment"])] = int(counts.get(str(frame["segment"]), 0)) + 1
	for i in segment_meta.size():
		segment_meta[i]["frames"] = int(counts.get(str(segment_meta[i]["id"]), 0))
	if total_frames <= 0:
		printerr("[startup] timeline has no frames: ", path)
		return false
	var declared := int(data.get("total_frames", total_frames))
	if declared != total_frames:
		printerr("[startup] total_frames mismatch declared=%d actual=%d" % [declared, total_frames])
	return true


func is_ready_to_play() -> bool:
	return total_frames > 0


func duration_seconds() -> float:
	return float(total_frames) / maxf(fps, 0.001)


func start() -> void:
	if _frames.is_empty() and not load_timeline():
		_finish(false)
		return
	_done = false
	_skipped = false
	_frame = -1
	_frames_shown = 0
	_bgm_sent = false
	_segment = ""
	_skip_guard_until = Time.get_ticks_msec() + SKIP_GUARD_MSEC
	_wait = 0.0
	manual = bool(ProjectSettings.get_setting("chobits/startup_manual", false))
	visible = true
	set_process(not manual)
	print("[startup] begin frames=%d fps=%.3f duration=%.3f bgm=%s start_frame=%d start_msec=%d evidence=%s manual=%s" % [
		total_frames, fps, duration_seconds(), bgm_id, bgm_start_frame, bgm_start_msec, bgm_evidence, str(manual),
	])
	if bgm_start_frame <= 0:
		_fire_bgm()
	_set_frame(0)


func _process(delta: float) -> void:
	if manual or _done:
		return
	_wait -= delta * time_scale
	if _wait > 0.0:
		return
	if _frame >= total_frames - 1:
		_finish(false)
		return
	_set_frame(_frame + 1)
	_wait = 1.0 / fps


## 手动逐帧推进（测试/截图使用），返回实际推进的帧数。
func advance_frames(count: int) -> int:
	var moved := 0
	for _i in maxi(0, count):
		if _done:
			break
		if _frame >= total_frames - 1:
			_finish(false)
			break
		_set_frame(_frame + 1)
		moved += 1
	return moved


func _set_frame(index: int) -> void:
	if index < 0:
		return
	index = mini(index, total_frames - 1)
	if index == _frame:
		return
	_frame = index
	_frames_shown += 1
	var frame: Dictionary = _frames[index]
	var bg: Texture2D = AssetResolver.load_texture(str(frame.get("category", "")), str(frame.get("id", "")))
	var overlay: Texture2D = null
	if not str(frame.get("overlay_id", "")).is_empty():
		overlay = AssetResolver.load_texture(str(frame.get("overlay_category", "")), str(frame.get("overlay_id", "")))
	_bg.texture = bg
	_overlay.texture = overlay
	_overlay.visible = overlay != null
	_flash.visible = bool(frame.get("flash", false))
	if bg == null:
		printerr("[startup] missing asset category=%s id=%s frame=%d" % [
			frame.get("category", ""), frame.get("id", ""), index,
		])

	var sid := str(frame.get("segment", ""))
	var time_s := float(index) / fps
	if sid != _segment:
		_segment = sid
		print("[startup] segment frame=%04d t=%.3f id=%s asset=%s bgm=%s" % [
			index, time_s, sid, frame.get("id", ""), _bgm_state(),
		])
	if index % 12 == 0 or index == total_frames - 1:
		print("[startup] frame=%04d t=%.3f segment=%s asset=%s bgm=%s" % [
			index, time_s, sid, frame.get("id", ""), _bgm_state(),
		])
	if index == bgm_start_frame:
		_fire_bgm()


func _fire_bgm() -> void:
	if _bgm_sent or bgm_id.is_empty():
		return
	_bgm_sent = true
	var ok := AudioLayer.request_bgm(bgm_id, false, bgm_start_msec)
	print("[startup] audio frame=%04d t=%.3f kind=bgm id=%s start_msec=%d evidence=%s requested=%s playing=%s" % [
		maxi(_frame, 0), float(maxi(_frame, 0)) / fps, bgm_id, bgm_start_msec, bgm_evidence, str(ok), _bgm_state(),
	])
	audio_cue.emit(maxi(_frame, 0), "bgm", bgm_id, bgm_evidence)


func _bgm_state() -> String:
	return AudioLayer.current_bgm_id()


func _can_skip_input() -> bool:
	return Time.get_ticks_msec() >= _skip_guard_until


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
	print("[startup] finished frames=%d/%d shown=%d skipped=%s duration=%.3f bgm=%s" % [
		_frame + 1, total_frames, _frames_shown, str(skipped), duration_seconds(), _bgm_state(),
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


func current_asset_id() -> String:
	if _frame < 0 or _frame >= _frames.size():
		return ""
	return str((_frames[_frame] as Dictionary).get("id", ""))


func current_segment_id() -> String:
	if _frame < 0 or _frame >= _frames.size():
		return ""
	return str((_frames[_frame] as Dictionary).get("segment", ""))


func frame_state(index: int) -> Dictionary:
	if index < 0 or index >= _frames.size():
		return {}
	var state: Dictionary = (_frames[index] as Dictionary).duplicate()
	state["frame"] = index
	state["t"] = float(index) / fps
	return state


func _gui_input(event: InputEvent) -> void:
	if not visible or _done:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		accept_event()
		if touch.pressed:
			if _can_skip_input():
				skip()
			else:
				print("[startup] touch ignored during start guard")
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		accept_event()
		if mouse.button_index == MOUSE_BUTTON_LEFT and mouse.pressed:
			if _can_skip_input():
				skip()
			else:
				print("[startup] mouse ignored during start guard")


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _done:
		return
	if event is InputEventKey and (event as InputEventKey).pressed:
		get_viewport().set_input_as_handled()
		if _can_skip_input():
			skip()
		else:
			print("[startup] key ignored during start guard")
