extends Control
## 启动开场时间轴：标题/新建记录之后、序章之前播放。
##
## 数据：res://data/startup_sequence.json。
## 运行时优先以 AudioLayer.bgm_playback_position() 为主时钟追帧（自动抵消掉帧与切图卡顿）；
## headless / Dummy 音频驱动或倍速测试时回退到绝对累计时钟 `_elapsed`。
## 手动模式供测试逐帧推进：ProjectSettings `chobits/startup_manual = true`。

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
var _total_duration := 0.0
var _frame := -1
var _frames_shown := 0
var _elapsed := 0.0
var _last_t := 0.0
var _done := false
var _skipped := false
var _bgm_sent := false
var _segment := ""
var _skip_guard_until := 0
var _current_bg_key := ""
var _current_overlay_key := ""

var _bg: TextureRect
var _overlay: TextureRect
var _flash: ColorRect
var _hint: Label
var _hint_tween: Tween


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

	# 闪电段闪白：代码效果，不是 op_flash_frame（那是带边框的标题卡）。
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
	# 启动守卫期间点击/按键会被吞掉，提示跟着延后淡入，不和实际响应时间打架。
	_hint.modulate.a = 0.0
	add_child(_hint)


func load_timeline(path := TIMELINE_PATH) -> bool:
	_frames.clear()
	segment_meta.clear()
	_total_duration = 0.0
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

	var cursor_t := 0.0
	for value: Variant in data.get("segments", []):
		if not value is Dictionary:
			continue
		var seg: Dictionary = value
		var sid := str(seg.get("id", ""))
		var kind := str(seg.get("kind", "frames"))
		var category := str(seg.get("category", ""))
		var overlay_category := str(seg.get("overlay_category", ""))
		var start_idx := _frames.size()
		var seg_start_t := cursor_t

		if kind == "timeline":
			var items: Array = seg.get("items", [])
			for raw_item: Variant in items:
				if not raw_item is Dictionary:
					continue
				var item: Dictionary = raw_item
				var dur := maxf(0.01, float(item.get("duration", 1.0 / fps)))
				_frames.append({
					"segment": sid,
					"category": str(item.get("category", category)),
					"id": str(item.get("id", "")),
					"overlay_category": str(item.get("overlay_category", overlay_category)),
					"overlay_id": str(item.get("overlay_id", "")),
					"flash": bool(item.get("flash", false)),
					"duration": dur,
					"t_start": cursor_t,
					"t_end": cursor_t + dur,
				})
				cursor_t += dur
		elif kind == "frames":
			var ids: Array = seg.get("ids", [])
			var overlay_ids: Array = seg.get("overlay_ids", [])
			var count := maxi(1, ids.size())
			var seg_dur := float(seg.get("duration", float(count) / fps))
			var per := seg_dur / float(count)
			for i in ids.size():
				_frames.append({
					"segment": sid,
					"category": category,
					"id": str(ids[i]),
					"overlay_category": overlay_category,
					"overlay_id": str(overlay_ids[i]) if i < overlay_ids.size() else "",
					"flash": false,
					"duration": per,
					"t_start": cursor_t,
					"t_end": cursor_t + per,
				})
				cursor_t += per
		elif kind == "still":
			var asset_id := str(seg.get("asset_id", seg.get("id", "")))
			var overlay_id := str(seg.get("overlay_id", ""))
			if seg.has("duration"):
				var dur := maxf(0.01, float(seg.get("duration", 1.0)))
				var flash_dur := clampf(float(seg.get("flash_duration", 0.0)), 0.0, dur)
				if flash_dur > 0.0 and flash_dur < dur:
					_frames.append({
						"segment": sid,
						"category": category,
						"id": asset_id,
						"overlay_category": overlay_category,
						"overlay_id": overlay_id,
						"flash": true,
						"duration": flash_dur,
						"t_start": cursor_t,
						"t_end": cursor_t + flash_dur,
					})
					cursor_t += flash_dur
					var rem := dur - flash_dur
					_frames.append({
						"segment": sid,
						"category": category,
						"id": asset_id,
						"overlay_category": overlay_category,
						"overlay_id": overlay_id,
						"flash": false,
						"duration": rem,
						"t_start": cursor_t,
						"t_end": cursor_t + rem,
					})
					cursor_t += rem
				else:
					_frames.append({
						"segment": sid,
						"category": category,
						"id": asset_id,
						"overlay_category": overlay_category,
						"overlay_id": overlay_id,
						"flash": flash_dur > 0.0,
						"duration": dur,
						"t_start": cursor_t,
						"t_end": cursor_t + dur,
					})
					cursor_t += dur
			else:
				var still_frames := maxi(1, int(seg.get("frames", 1)))
				var flashes: Array = seg.get("flash_frames", [])
				var per := 1.0 / fps
				for i in still_frames:
					var is_flash := false
					for flash_value: Variant in flashes:
						if int(flash_value) == i:
							is_flash = true
							break
					_frames.append({
						"segment": sid,
						"category": category,
						"id": asset_id,
						"overlay_category": overlay_category,
						"overlay_id": overlay_id,
						"flash": is_flash,
						"duration": per,
						"t_start": cursor_t,
						"t_end": cursor_t + per,
					})
					cursor_t += per
		elif kind == "stills":
			var ids: Array = seg.get("ids", [])
			var per_frames := maxi(1, int(seg.get("frames_per", 12)))
			var per := 1.0 / fps
			for id_value: Variant in ids:
				for _i in per_frames:
					_frames.append({
						"segment": sid,
						"category": category,
						"id": str(id_value),
						"overlay_category": "",
						"overlay_id": "",
						"flash": false,
						"duration": per,
						"t_start": cursor_t,
						"t_end": cursor_t + per,
					})
					cursor_t += per

		segment_meta.append({
			"id": sid,
			"label": str(seg.get("label", sid)),
			"kind": kind,
			"evidence": str(seg.get("evidence", "")),
			"frames": _frames.size() - start_idx,
			"duration": cursor_t - seg_start_t,
		})

	total_frames = _frames.size()
	_total_duration = cursor_t
	if total_frames <= 0:
		printerr("[startup] timeline has no frames: ", path)
		return false
	if data.has("duration_seconds"):
		var declared_dur := float(data.get("duration_seconds", _total_duration))
		if absf(declared_dur - _total_duration) > 0.05:
			printerr("[startup] duration_seconds mismatch declared=%.3f actual=%.3f" % [declared_dur, _total_duration])
	return true


func is_ready_to_play() -> bool:
	return total_frames > 0


func duration_seconds() -> float:
	return _total_duration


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
	_current_bg_key = ""
	_current_overlay_key = ""
	_skip_guard_until = Time.get_ticks_msec() + SKIP_GUARD_MSEC
	_elapsed = 0.0
	_last_t = 0.0
	manual = bool(ProjectSettings.get_setting("chobits/startup_manual", false))
	visible = true
	set_process(not manual)
	if not manual:
		if _hint_tween != null and _hint_tween.is_valid():
			_hint_tween.kill()
		_hint.modulate.a = 0.0
		_hint_tween = create_tween()
		_hint_tween.tween_interval(float(SKIP_GUARD_MSEC) / 1000.0)
		_hint_tween.tween_property(_hint, "modulate:a", 1.0, 0.35)
	print("[startup] begin frames=%d duration=%.3f bgm=%s start_frame=%d start_msec=%d evidence=%s manual=%s" % [
		total_frames, duration_seconds(), bgm_id, bgm_start_frame, bgm_start_msec, bgm_evidence, str(manual),
	])
	if bgm_start_frame <= 0:
		_fire_bgm()
	_set_frame(0)


func _process(delta: float) -> void:
	if manual or _done:
		return
	_elapsed += delta * time_scale
	var t := _elapsed
	if is_equal_approx(time_scale, 1.0) and AudioLayer.current_bgm_id() == bgm_id:
		var audio_pos: float = AudioLayer.bgm_playback_position()
		if audio_pos >= 0.0:
			var master_t := maxf(0.0, audio_pos - float(bgm_start_msec) / 1000.0)
			t = maxf(_last_t, master_t)
			# 音频时钟优先时同步累计时钟；BGM 意外停止后可无缝回退，不回退帧。
			_elapsed = maxf(_elapsed, t)
	_last_t = t
	if t >= _total_duration:
		_finish(false)
		return
	var target := _frame_at_time(t)
	if target != _frame:
		_set_frame(target)


func _frame_at_time(t: float) -> int:
	if _frames.is_empty():
		return 0
	var start := maxi(0, _frame)
	for i in range(start, total_frames):
		if t < float((_frames[i] as Dictionary).get("t_end", 0.0)):
			return i
	return total_frames - 1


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


func _use_texture_cache(category: String) -> bool:
	return category.begins_with("04_op_hands_anim") or category == "01_ui_screens"


func _set_frame(index: int) -> void:
	if index < 0:
		return
	index = mini(index, total_frames - 1)
	if index == _frame:
		return
	_frame = index
	_frames_shown += 1
	var frame: Dictionary = _frames[index]
	var cat := str(frame.get("category", ""))
	var asset_id := str(frame.get("id", ""))
	var bg_key := cat + "/" + asset_id
	if bg_key != _current_bg_key:
		var bg: Texture2D = AssetResolver.load_texture(cat, asset_id, _use_texture_cache(cat))
		_bg.texture = bg
		_current_bg_key = bg_key
		if bg == null:
			printerr("[startup] missing asset category=%s id=%s frame=%d" % [cat, asset_id, index])

	var ov_cat := str(frame.get("overlay_category", ""))
	var ov_id := str(frame.get("overlay_id", ""))
	var ov_key := "" if ov_id.is_empty() else (ov_cat + "/" + ov_id)
	if ov_key != _current_overlay_key:
		_current_overlay_key = ov_key
		if ov_key.is_empty():
			_overlay.texture = null
			_overlay.visible = false
		else:
			var overlay: Texture2D = AssetResolver.load_texture(ov_cat, ov_id, _use_texture_cache(ov_cat))
			_overlay.texture = overlay
			_overlay.visible = overlay != null

	_flash.visible = bool(frame.get("flash", false))

	var sid := str(frame.get("segment", ""))
	var time_s := float(frame.get("t_start", 0.0))
	if sid != _segment:
		_segment = sid
		print("[startup] segment frame=%04d t=%.3f id=%s asset=%s bgm=%s" % [
			index, time_s, sid, asset_id, _bgm_state(),
		])
	if index % 12 == 0 or index == total_frames - 1:
		print("[startup] frame=%04d t=%.3f segment=%s asset=%s bgm=%s" % [
			index, time_s, sid, asset_id, _bgm_state(),
		])
	# 主时钟追帧时会跳过中间帧：BGM 起点一旦越过就要补发，不能只等 == 命中。
	if not _bgm_sent and index >= bgm_start_frame:
		_fire_bgm()


func _fire_bgm() -> void:
	if _bgm_sent or bgm_id.is_empty():
		return
	_bgm_sent = true
	var ok := AudioLayer.request_bgm(bgm_id, false, bgm_start_msec)
	var time_s := float(frame_state(maxi(_frame, 0)).get("t", 0.0))
	print("[startup] audio frame=%04d t=%.3f kind=bgm id=%s start_msec=%d evidence=%s requested=%s playing=%s" % [
		maxi(_frame, 0), time_s, bgm_id, bgm_start_msec, bgm_evidence, str(ok), _bgm_state(),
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
	if _hint_tween != null and _hint_tween.is_valid():
		_hint_tween.kill()
	_hint.modulate.a = 0.0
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
	state["t"] = float(state.get("t_start", 0.0))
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
