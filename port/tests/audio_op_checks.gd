extends Node
## 无头音频/OP 契约检查：
##   Godot_v4.7.2-stable_win64_console.exe --headless --audio-driver Dummy --path port res://tests/audio_op_checks.tscn
##
## 覆盖：
##   - manifest 19 BGM / 24 SE / 20 VOICE 的 id -> 路径约定
##   - 原版 ROM 直采的 63 个音频文件全部存在且可加载
##   - 场景节点 bgm/se/voice 由统一层播放，BGM 循环 / SE 一次性 / VOICE 换行打断
##   - 未知 id 仍安静降级并写入缺失清单，不阻塞剧情
##   - OP 28 帧按 fps 推进完成、点击/按键跳过
##   - 新记录进入 OP，结束后交还序章并继续推进

const EXPECTED_COUNTS := {"bgm": 19, "se": 24, "voice": 20}
const FIXTURES := [
	["bgm", "B18", "res://audio/bgm/B18_BGM18.wav", 440.0],
	["bgm", "B19", "res://audio/bgm/B19_BGM19.wav", 392.0],
	["se", "S31", "res://audio/se/S31_Whistle2.wav", 784.0],
	["voice", "V19", "res://audio/voice/V19_KyoumoGenkide.wav", 523.0],
]

var _checks := 0
var _failures := 0
var _fixture_created: Array[String] = []
var _save_backup := {}
var _op_done := false
var _op_skipped := true


func _ready() -> void:
	_backup_save_state()
	await _run()
	_restore_save_state()
	_remove_fixtures()
	print("[audio-op-checks] %d 项检查，失败 %d 项" % [_checks, _failures])
	if _failures == 0:
		print("AUDIO_OP_CHECKS_OK")
	else:
		print("AUDIO_OP_CHECKS_FAILED")
	get_tree().quit(0 if _failures == 0 else 1)


func _run() -> void:
	_remove_fixtures()
	_check_manifest()
	_check_latest_translation()
	_check_audio_assets()
	await _check_scene_audio()
	await _check_real_wav_layer()
	await _check_op_sequence()
	await _check_op_skip_input()
	await _check_op_integration()
	_print_missing_summary()


func _check_manifest() -> void:
	var counts := AudioLayer.manifest_counts()
	for kind in ["bgm", "se", "voice"]:
		_check(int(counts.get(kind, 0)) == int(EXPECTED_COUNTS[kind]),
			"manifest %s = %d" % [kind, EXPECTED_COUNTS[kind]])
		var entries := AudioLayer.manifest_entries(kind)
		_check(entries.size() == int(EXPECTED_COUNTS[kind]),
			"manifest %s 条目可按 name 解析" % kind)
		var bad: Array[String] = []
		for entry: Dictionary in entries:
			var expected := str(entry.get("expected", ""))
			if not expected.begins_with("res://audio/%s/" % kind) or not expected.ends_with(".ogg"):
				bad.append(str(entry.get("name", "")))
			if AudioLayer.expected_path(kind, str(entry.get("id", ""))).is_empty():
				bad.append("id:" + str(entry.get("id", "")))
		_check(bad.is_empty(), "%s 全部 id/name 解析到 res://audio/%s/*.ogg" % [kind, kind])
	_check(AudioLayer.expected_path("bgm", "B01").ends_with("B01_BGM01.ogg"),
		"B01 期望路径 B01_BGM01.ogg")
	_check(AudioLayer.expected_path("voice", "V04_Okaeri2").ends_with("V04_Okaeri2.ogg"),
		"VOICE V04 变体按完整名解析")
	_check(AudioLayer.declared_ids("bgm").size() == 19, "BGM 19 个 id")
	_check(AudioLayer.declared_ids("se").size() == 24, "SE 24 个 id")
	_check(AudioLayer.declared_ids("voice").size() == 19, "VOICE 19 个 id + V04 两个完整名变体")


func _check_latest_translation() -> void:
	var row := SceneData.line("AOCJ:0004f44c")
	_check(str(row.get("zh", "")) == "我叫\u0002\u0001。今年19岁，正在复读。",
		"最新译稿首句字段未被改写")
	_check(SceneData.text("AOCJ:0004f44c") == "我叫本须和秀树。今年19岁，正在复读。",
		"默认玩家名展开仍为最新译稿文本")
	var prologue := SceneData.scene("prologue")
	_check(str(prologue.get("title", "")) == "序章", "序章标题未变")
	_check(prologue.get("nodes", []).size() == 300, "序章节点数 300 未变")


func _check_audio_assets() -> void:
	var missing: Array[String] = []
	var empty: Array[String] = []
	var total := 0
	for kind in ["bgm", "se", "voice"]:
		for entry: Dictionary in AudioLayer.manifest_entries(kind):
			total += 1
			var path := str(entry.get("expected", ""))
			if not FileAccess.file_exists(path):
				missing.append(path)
				continue
			var file := FileAccess.open(path, FileAccess.READ)
			if file == null or file.get_length() < 1000:
				empty.append(path)
				continue
			file.close()
	_check(total == 63, "19 BGM + 24 SE + 20 VOICE 共 63 个音频条目")
	_check(missing.is_empty(), "全部音频文件存在（缺失 %d）" % missing.size())
	_check(empty.is_empty(), "全部音频文件非空（异常 %d）" % empty.size())


func _check_scene_audio() -> void:
	var prologue := SceneData.scene("prologue")
	var first: Dictionary = prologue.get("nodes", [])[0]
	_check(str(first.get("bgm", "")) == "B15", "序章首节点携带 bgm=B15")
	_check(str(first.get("se", "")) == "S07", "序章首节点携带 se=S07")
	_check(str(first.get("voice", "")) == "V03", "序章首节点携带 voice=V03")

	var vn: Control = load("res://game/vn_screen.gd").new()
	add_child(vn)
	await get_tree().process_frame
	vn.load_scene("prologue", 0)
	await get_tree().process_frame
	_check(AudioLayer.requested_count("bgm", "B15") >= 1, "VN 将 BGM 请求交给统一层")
	_check(AudioLayer.requested_count("se", "S07") >= 1, "VN 将 SE 请求交给统一层")
	_check(AudioLayer.requested_count("voice", "V03") >= 1, "VN 将 VOICE 请求交给统一层")
	_check(AudioLayer.current_bgm_id() == "B15", "序章 BGM 实际由统一层播放")
	_check(AudioLayer.last_se_id() == "S07", "序章 SE 实际由统一层播放")
	_check(AudioLayer.current_voice_id() == "V03", "序章 VOICE 实际由统一层播放")
	_check(AudioLayer.missing_count() == 0, "真实音频齐全时不产生缺失记录")

	# 未知 id 的安静降级仍然覆盖三类音频，不阻塞对白。
	var before := AudioLayer.missing_count()
	_check(not AudioLayer.request_bgm("B99_NO_SUCH"), "未知 BGM 安静降级")
	_check(not AudioLayer.request_se("S99_NO_SUCH"), "未知 SE 安静降级")
	_check(not AudioLayer.request_voice("V99_NO_SUCH"), "未知 VOICE 安静降级")
	_check(AudioLayer.missing_count() == before + 3, "未知 id 收集到缺失清单（%d 项）" % AudioLayer.missing_count())

	var kinds := {}
	for entry: Dictionary in AudioLayer.missing_entries():
		kinds[str(entry.get("kind", ""))] = true
		var expected := str(entry.get("expected", ""))
		_check(expected.begins_with("res://audio/") and expected.ends_with(".ogg"),
			"缺失清单记录期望路径：" + expected)
	_check(kinds.has("bgm") and kinds.has("se") and kinds.has("voice"),
		"缺失清单覆盖 bgm / se / voice")

	var missing_path := AudioLayer.missing_manifest_path()
	_check(FileAccess.file_exists(missing_path), "缺失清单已写入 " + missing_path)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(missing_path))
	_check(data is Dictionary, "缺失清单是合法 JSON")
	if data is Dictionary:
		var entries: Variant = data.get("entries", [])
		_check(entries is Array and (entries as Array).size() >= 3, "缺失清单包含明细")
		_check(int(data.get("counts", {}).get("total", 0)) == AudioLayer.missing_count(),
			"缺失清单 total 与内存一致")

	# 真实 VOICE 在换行时被打断，但不应阻塞推进。
	_check(vn._full_text.contains("本须和秀树"), "首句仍使用最新译稿文本")
	var first_text: String = vn._full_text
	vn._reveal()
	vn._advance()
	await get_tree().process_frame
	_check(vn.node_index == 1, "音频播放时剧情仍推进到下一节点")
	_check(vn._full_text != first_text or vn._full_text.is_empty(), "下一节点文本已切换")
	vn.queue_free()
	await get_tree().process_frame


func _check_real_wav_layer() -> void:
	_check(_make_fixtures(), "真实 OGG 测试素材存在（无临时 WAV 时使用）")
	for fixture: Array in FIXTURES:
		var path := str(fixture[2])
		if not FileAccess.file_exists(path):
			_check(false, "测试素材存在 " + path)
			return

	_check(AudioLayer.request_bgm("B19"), "WAV 丢入目录后 BGM 可加载")
	_check(AudioLayer.current_bgm_id() == "B19", "统一层切换到 B19")
	_check(AudioLayer.is_bgm_looping(), "BGM 设为循环")
	_check(AudioLayer.request_bgm("B18") and AudioLayer.current_bgm_id() == "B18",
		"BGM 可在两首曲目间切换")
	_check(AudioLayer.request_bgm("B19") and AudioLayer.current_bgm_id() == "B19",
		"BGM 切回 B19")

	_check(AudioLayer.request_se("S31"), "SE 可一次性播放")
	_check(AudioLayer.last_se_id() == "S31", "SE 走统一层")
	_check(AudioLayer.request_voice("V19"), "VOICE 可播放")
	_check(AudioLayer.current_voice_id() == "V19", "VOICE 走统一层")
	var missing_before := AudioLayer.missing_count()
	AudioLayer.play_tone(880.0)
	AudioLayer.play_tone(880.0)
	_check(AudioLayer.missing_count() == missing_before, "小游戏合成提示音接入且不产生缺失记录")

	# 直接送入一个带三字段的节点，验证统一入口。
	AudioLayer.play_cues({"bgm": "B19", "se": ["S31"], "voice": "V19"})
	_check(AudioLayer.current_bgm_id() == "B19" and AudioLayer.last_se_id() == "S31"
		and AudioLayer.current_voice_id() == "V19", "节点 bgm/se/voice 全部由统一层处理")
	AudioLayer.begin_line()
	_check(AudioLayer.current_voice_id() == "", "换行时 VOICE 被立即打断")
	AudioLayer.stop_bgm()
	_check(AudioLayer.current_bgm_id() == "", "返回标题前可停止 BGM")


func _check_op_sequence() -> void:
	var op: Control = load("res://game/op_sequence.gd").new()
	add_child(op)
	await get_tree().process_frame
	op.configure({
		"fps": 24.0,
		"frame_count": 28,
		"log_frames": true,
	})
	_op_done = false
	_op_skipped = true
	op.finished.connect(_on_op_test_finished)
	_check(op.is_ready_to_play(), "OP 找到 28 帧两层素材")
	_check(op.total_frames == 28, "OP 总帧数 28")
	op.start()
	_check(op.visible, "OP 开始后可见")
	var deadline := Time.get_ticks_msec() + 5000
	while not op.is_finished() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(op.is_finished(), "OP 在超时前结束")
	_check(_op_done, "OP finished 信号已发出")
	_check(not _op_skipped, "自然播放不算跳过")
	_check(op.current_frame_index() == 27, "OP 推进到第 28 帧（index 27）")
	_check(op.frames_shown() == 28, "OP 实际显示 28 帧（%d）" % op.frames_shown())
	print("[op-checks] natural finish frame=%d shown=%d fps=%.1f" % [
		op.current_frame_index(), op.frames_shown(), op.configured_fps(),
	])
	op.queue_free()
	await get_tree().process_frame


func _check_op_skip_input() -> void:
	var op: Control = load("res://game/op_sequence.gd").new()
	add_child(op)
	await get_tree().process_frame
	op.configure({"fps": 2.0, "frame_count": 28, "log_frames": false})
	_op_done = false
	_op_skipped = false
	op.finished.connect(_on_op_test_finished)
	op.start()
	await get_tree().process_frame
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	op._gui_input(click)
	_check(op.is_finished() and _op_done and _op_skipped, "鼠标点击可跳过 OP")
	op.queue_free()
	await get_tree().process_frame

	var key_op: Control = load("res://game/op_sequence.gd").new()
	add_child(key_op)
	await get_tree().process_frame
	key_op.configure({"fps": 2.0, "frame_count": 28, "log_frames": false})
	_op_done = false
	_op_skipped = false
	key_op.finished.connect(_on_op_test_finished)
	key_op.start()
	await get_tree().process_frame
	var key := InputEventKey.new()
	key.pressed = true
	key_op._unhandled_input(key)
	_check(key_op.is_finished() and _op_done and _op_skipped, "任意按键可跳过 OP")
	key_op.queue_free()
	await get_tree().process_frame


func _check_op_integration() -> void:
	ProjectSettings.set_setting("chobits/startup_manual", true)
	var result := GameState.create_session("本须和秀树")
	_check(result == OK, "新建记录用于 OP 流程测试")
	_check(not GameState.has_flag("op_seen"), "新记录尚未看过 OP")
	var before_bgm := AudioLayer.requested_count("bgm", "B01")
	var before_prologue := AudioLayer.requested_count("bgm", "B15")
	var event_from := AudioLayer.bgm_event_count() + 1
	var game: Control = load("res://game/game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	_check(game._op.visible, "新记录进入剧情前自动播放 OP")
	_check(not game._vn.visible, "OP 播放期间 VN 隐藏，不抢台词")
	_check(game._op.total_frames == 472, "游戏内启动时间轴为 472 帧（%d）" % game._op.total_frames)
	_check(game._op.bgm_id == "B01" and game._op.bgm_start_frame == 0,
		"游戏内 BGM 配置为 B01@frame 0")
	_check(is_equal_approx(game._op.fps, 5.25) and is_equal_approx(game._op.duration_seconds(), 89.9048),
		"游戏内时间轴为 5.25fps / 89.90s")
	_check(game._op.bgm_start_msec == 200, "游戏内 B01 从 0.200s 起播")
	game._op.advance_frames(game._op.total_frames)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(game._op.is_finished(), "游戏内 OP 自然播放结束")
	_check(AudioLayer.requested_count("bgm", "B01") > before_bgm,
		"游戏内 OP 在 frame 0 发起了 BGM 请求")
	_check(not game._op.was_skipped() and game._op.frames_shown() == game._op.total_frames,
		"游戏内播满 %d 帧（%d）" % [game._op.total_frames, game._op.frames_shown()])
	_check(not game._op.visible, "OP 结束后隐藏")
	_check(game._vn.visible and game._vn.scene_id == "prologue", "OP 结束正常交还序章")
	_check(GameState.has_flag("op_seen"), "OP 只看一次并写入 op_seen 标记")
	_check(AudioLayer.requested_count("bgm", "B15") > before_prologue,
		"序章首节点重新请求 B15")
	_check(AudioLayer.current_bgm_id() == "B15" and AudioLayer.is_bgm_looping(),
		"交还序章后 B15 在循环（current=%s looping=%s）" % [
			AudioLayer.current_bgm_id(), str(AudioLayer.is_bgm_looping()),
		])
	var events := AudioLayer.bgm_events(event_from)
	for event: Dictionary in events:
		print("[audio-op-checks] bgm_event seq=%d event=%s id=%s start_msec=%d loop=%s" % [
			int(event.get("seq", 0)), event.get("event", ""), event.get("id", ""),
			int(event.get("start_msec", 0)), str(event.get("loop", false)),
		])
	var b15_index := -1
	for i in events.size():
		var event: Dictionary = events[i]
		if str(event.get("event", "")) == "start" and str(event.get("id", "")) == "B15":
			b15_index = i
			break
	_check(b15_index >= 0, "交还序章产生 B15 起播事件")
	_check(b15_index > 0 \
		and str(events[b15_index - 1].get("event", "")) == "stop" \
		and str(events[b15_index - 1].get("id", "")) == "B01",
		"B01 停止事件紧邻 B15 起播（stop→start）")
	_check(b15_index >= 0 and int(events[b15_index].get("start_msec", -1)) == 0,
		"B15 实际起播偏移 = 0ms（未继承 B01 的 200ms）")
	_check(b15_index >= 0 and bool(events[b15_index].get("loop", false)),
		"B15 实际请求为循环")
	var first_text: String = game._vn._full_text
	_check(first_text.contains("本须和秀树"), "交还后的首句仍是最新译稿")
	game._vn._reveal()
	game._vn._advance()
	await get_tree().process_frame
	_check(game._vn.node_index == 1, "OP 之后剧情继续推进到下一节点")
	_check(game._vn._full_text != first_text, "OP 之后下一句文本已切换")
	game.queue_free()
	await get_tree().process_frame

	var again: Control = load("res://game/game.tscn").instantiate()
	add_child(again)
	await get_tree().process_frame
	_check(not again._op.visible and again._vn.visible, "op_seen 后再次进入不重播 OP")
	again.queue_free()
	await get_tree().process_frame
	ProjectSettings.set_setting("chobits/startup_manual", false)


func _on_op_test_finished(skipped: bool) -> void:
	_op_done = true
	_op_skipped = skipped


func _make_fixtures() -> bool:
	for fixture: Array in FIXTURES:
		var path := str(fixture[2])
		if FileAccess.file_exists(path):
			# 不覆盖用户后来补入的真实音频。
			print("[audio-checks] fixture exists, skip write: ", path)
			continue
		var abs_dir := ProjectSettings.globalize_path(path.get_base_dir())
		var dir_error := DirAccess.make_dir_recursive_absolute(abs_dir)
		if dir_error != OK:
			print("[audio-checks] fixture dir error=", dir_error, " path=", abs_dir)
			return false
		if not _write_wav(path, float(fixture[3])):
			return false
		_fixture_created.append(path)
	return true


func _write_wav(path: String, frequency: float) -> bool:
	var rate := 22050
	var samples := int(rate * 0.18)
	var pcm := PackedByteArray()
	pcm.resize(samples * 2)
	for i in samples:
		var envelope := 1.0 - float(i) / float(samples)
		var sample := sin(TAU * frequency * float(i) / float(rate)) * 0.20 * envelope
		pcm.encode_s16(i * 2, int(sample * 32767.0))
	var data_size := pcm.size()
	var header := PackedByteArray()
	header.append_array("RIFF".to_ascii_buffer())
	header.append_array(_u32(36 + data_size))
	header.append_array("WAVEfmt ".to_ascii_buffer())
	header.append_array(_u32(16))
	header.append_array(_u16(1))
	header.append_array(_u16(1))
	header.append_array(_u32(rate))
	header.append_array(_u32(rate * 2))
	header.append_array(_u16(2))
	header.append_array(_u16(16))
	header.append_array("data".to_ascii_buffer())
	header.append_array(_u32(data_size))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		print("[audio-checks] fixture open failed path=", path)
		return false
	file.store_buffer(header)
	file.store_buffer(pcm)
	file.close()
	return true


func _u16(value: int) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(2)
	bytes.encode_u16(0, value)
	return bytes


func _u32(value: int) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(4)
	bytes.encode_u32(0, value)
	return bytes


func _remove_fixtures() -> void:
	for path: String in _fixture_created:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_fixture_created.clear()
	for dir in ["res://audio/bgm", "res://audio/se", "res://audio/voice", "res://audio"]:
		var abs_dir := ProjectSettings.globalize_path(dir)
		if not DirAccess.dir_exists_absolute(abs_dir):
			continue
		if DirAccess.get_files_at(abs_dir).is_empty() and DirAccess.get_directories_at(abs_dir).is_empty():
			DirAccess.remove_absolute(abs_dir)


func _backup_save_state() -> void:
	# OP 集成测试会写自动存档；先备份用户原有自动存档，结束后恢复。
	for path in ["user://saves/auto.save", "user://saves/auto.save.bak"]:
		if FileAccess.file_exists(path):
			_save_backup[path] = FileAccess.get_file_as_bytes(path)


func _restore_save_state() -> void:
	for path in ["user://saves/auto.save", "user://saves/auto.save.bak"]:
		if _save_backup.has(path):
			var file := FileAccess.open(path, FileAccess.WRITE)
			if file != null:
				file.store_buffer(_save_backup[path])
				file.close()
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _print_missing_summary() -> void:
	var entries := AudioLayer.missing_entries()
	var kinds := {"bgm": 0, "se": 0, "voice": 0}
	for entry: Dictionary in entries:
		var kind := str(entry.get("kind", ""))
		if kinds.has(kind):
			kinds[kind] = int(kinds[kind]) + 1
	print("[audio-checks] missing total=%d bgm=%d se=%d voice=%d manifest=%s" % [
		entries.size(), kinds["bgm"], kinds["se"], kinds["voice"],
		ProjectSettings.globalize_path(AudioLayer.missing_manifest_path()),
	])
	for entry: Dictionary in entries:
		print("[audio-checks] missing id=%s name=%s expected=%s" % [
			entry.get("id", ""), entry.get("name", ""), entry.get("expected", ""),
		])


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("[check] PASS ", label)
	else:
		_failures += 1
		printerr("[check] FAIL ", label)
