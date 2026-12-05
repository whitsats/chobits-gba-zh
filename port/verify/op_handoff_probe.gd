extends Node
## 无头实跑探针：新建记录 -> game.tscn 自然播放 135 条目 / 91.5s OP ->
## OP 结束交还序章首节点。验证 B01(0ms, 非循环) 停止、B15(0ms, 循环)
## 接续，以及序章首句来自当前 script_corpus/scenes 的最新译文。
##
## 运行：
##   Godot_v4.7.2-stable_win64_console.exe --headless --audio-driver Dummy \
##     --fixed-fps 60 --path port res://verify/op_handoff_probe.tscn

const OP_BGM := "B01"
const PROLOGUE_BGM := "B15"
const OP_OFFSET_MSEC := 0
const FIRST_LINE := "AOCJ:0004f44c"
const EXPECTED_DURATION := 91.5
const MAX_WALL_MSEC := 150000
const SAVE_DIR := "user://saves"

var _checks := 0
var _failures := 0
var _last_bucket := -1
var _start_wall := 0
var _game: Control
var _save_dir_existed := false
var _save_files: Dictionary = {}
var _save_restored := false


func _ready() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if ok:
		print("[probe] PASS ", message)
	else:
		_failures += 1
		printerr("[probe] FAIL ", message)


func _run() -> void:
	_backup_save_state()
	var result: int = int(GameState.create_session("本须和秀树"))
	_check(result == OK, "创建新记录")
	_check(not GameState.has_flag("op_seen"), "新记录尚未看过 OP")
	print("[probe] scenes_sha=%s corpus_sha=%s" % [
		FileAccess.get_sha256("res://data/scenes.json"),
		FileAccess.get_sha256("res://data/script_corpus.json"),
	])
	print("[probe] expected_first_line=%s" % FIRST_LINE)

	_game = load("res://game/game.tscn").instantiate()
	add_child(_game)
	await get_tree().process_frame
	await get_tree().process_frame

	var op = _game._op
	_check(op.visible, "新记录自动显示 OP")
	_check(_game._vn.visible == false, "OP 播放期间 VN 隐藏")
	_check(op.bgm_id == OP_BGM, "OP 配置曲目 = B01")
	_check(op.bgm_start_msec == OP_OFFSET_MSEC, "OP 配置偏移 = 0ms")
	_check(absf(op.duration_seconds() - EXPECTED_DURATION) < 0.01, "OP 时长 = 91.500s")
	_check(AudioLayer.current_bgm_id() == OP_BGM, "OP 实际请求 B01")
	_check(AudioLayer.last_bgm_start_msec() == OP_OFFSET_MSEC, "B01 实际起播偏移 = 0ms")
	_check(not AudioLayer.is_bgm_looping(), "B01 实际为非循环")
	_check(AudioLayer.last_bgm_loop() == false, "最近 BGM 请求为非循环")
	print("[probe] op_start frames=%d fps=%.3f duration=%.3f bgm=%s start_msec=%d loop=%s" % [
		op.total_frames, op.fps, op.duration_seconds(), AudioLayer.current_bgm_id(),
		AudioLayer.last_bgm_start_msec(), str(AudioLayer.is_bgm_looping()),
	])
	_start_wall = Time.get_ticks_msec()

	while not op.is_finished():
		await get_tree().process_frame
		var timeline: float = float(op.current_frame_index()) / float(op.fps)
		var bucket: int = int(timeline / 5.0)
		if bucket != _last_bucket:
			_last_bucket = bucket
			print("[probe] op_progress frame=%d timeline_t=%.3f bgm=%s start_msec=%d loop=%s playing=%s" % [
				op.current_frame_index(), timeline, AudioLayer.current_bgm_id(),
				AudioLayer.last_bgm_start_msec(), str(AudioLayer.is_bgm_looping()),
				str(AudioLayer.is_bgm_playing()),
			])
		if Time.get_ticks_msec() - _start_wall > MAX_WALL_MSEC:
			_check(false, "OP 在 150s 内未结束")
			_finish_probe()
			return

	await get_tree().process_frame
	await get_tree().process_frame
	var wall_msec := Time.get_ticks_msec() - _start_wall
	print("[probe] op_finished frames=%d/%d shown=%d duration=%.3f wall_msec=%d skipped=%s" % [
		op.current_frame_index() + 1, op.total_frames, op.frames_shown(),
		op.duration_seconds(), wall_msec, str(op.was_skipped()),
	])
	_check(op.is_finished() and not op.was_skipped(), "OP 自然结束（非跳过）")
	_check(op.frames_shown() == op.total_frames or op.current_frame_index() == op.total_frames - 1,
		"OP 推进到最后一帧（shown=%d total=%d）" % [op.frames_shown(), op.total_frames])
	_check(op.current_frame_index() == op.total_frames - 1, "OP 停在最后一帧")
	_check(AudioLayer.last_stopped_bgm_id() == OP_BGM, "OP 结束时实际停止 B01")
	_check(_game._vn.visible, "OP 结束后 VN 已显示")
	_check(_game._vn.scene_id == "prologue", "OP 交还到 prologue")
	_check(_game._vn.node_index == 0, "交还到序章首节点")
	_check(AudioLayer.current_bgm_id() == PROLOGUE_BGM, "序章实际请求 B15")
	_check(AudioLayer.last_bgm_start_msec() == 0, "序章 B15 偏移 = 0ms（未继承 OP 的 200ms）")
	_check(AudioLayer.last_bgm_loop() == true, "序章 B15 为循环")
	_check(AudioLayer.requested_count("bgm", PROLOGUE_BGM) >= 1, "序章首节点发起 B15 请求")

	var nodes: Array = SceneData.scene("prologue").get("nodes", [])
	_check(not nodes.is_empty(), "序章有首节点")
	if not nodes.is_empty():
		var first: Dictionary = nodes[0]
		_check(str(first.get("line", "")) == FIRST_LINE, "序章首节点 line = " + FIRST_LINE)
		_check(str(first.get("bgm", "")) == PROLOGUE_BGM, "序章首节点 bgm 配置 = B15")
	var expected_text: String = SceneData.text(FIRST_LINE)
	var actual_text: String = str(_game._vn._full_text)
	print("[probe] first_line_id=%s expected_text=%s actual_text=%s" % [
		FIRST_LINE, expected_text, actual_text,
	])
	_check(not expected_text.is_empty() and actual_text == expected_text,
		"序章首句与当前 script_corpus 译文逐字一致")
	_check(actual_text.contains("今年19岁") and actual_text.contains("复读"),
		"序章首句包含最新译文关键内容")
	var probe_save_value: Variant = SaveSystem.read_slot(SaveSystem.AUTO_SLOT)
	var probe_save: Dictionary = probe_save_value if probe_save_value is Dictionary else {}
	var probe_flags: PackedStringArray = probe_save.get("flags", PackedStringArray())
	_check(not probe_save.is_empty() and probe_flags.has("op_seen"),
		"探针运行确实写入自动存档且含 op_seen")
	_finish_probe()


func _finish_probe() -> void:
	AudioLayer.stop_bgm()
	_restore_save_state()
	print("[probe] summary checks=%d failures=%d op_bgm=%s prologue_bgm=%s" % [
		_checks, _failures, OP_BGM, PROLOGUE_BGM,
	])
	if _failures == 0:
		print("OP_HANDOFF_PROBE_OK %d/%d" % [_checks, _checks])
		get_tree().quit(0)
	else:
		print("OP_HANDOFF_PROBE_FAILED %d/%d" % [_checks - _failures, _checks])
		get_tree().quit(1)


## 探针会新建记录并写自动存档；运行前快照 user://saves，结束后逐字节恢复。
func _backup_save_state() -> void:
	_save_files.clear()
	var abs_dir := ProjectSettings.globalize_path(SAVE_DIR)
	_save_dir_existed = DirAccess.dir_exists_absolute(abs_dir)
	if _save_dir_existed:
		for name: String in DirAccess.get_files_at(abs_dir):
			_save_files[name] = FileAccess.get_file_as_bytes(SAVE_DIR.path_join(name))
	print("[probe] save_backup dir=%s existed=%s files=%d" % [
		abs_dir, str(_save_dir_existed), _save_files.size(),
	])


func _restore_save_state() -> void:
	if _save_restored:
		return
	_save_restored = true
	var abs_dir := ProjectSettings.globalize_path(SAVE_DIR)
	var removed := 0
	if DirAccess.dir_exists_absolute(abs_dir):
		for name: String in DirAccess.get_files_at(abs_dir):
			if not _save_files.has(name) \
				and DirAccess.remove_absolute(abs_dir.path_join(name)) == OK:
				removed += 1
	if not _save_files.is_empty():
		DirAccess.make_dir_recursive_absolute(abs_dir)
		for name: String in _save_files:
			var file := FileAccess.open(SAVE_DIR.path_join(name), FileAccess.WRITE)
			if file != null:
				file.store_buffer(_save_files[name])
				file.close()

	var mismatches: Array[String] = []
	var present := {}
	if DirAccess.dir_exists_absolute(abs_dir):
		for name: String in DirAccess.get_files_at(abs_dir):
			present[name] = true
	for name: String in _save_files:
		if not present.has(name):
			mismatches.append("missing:" + name)
		elif FileAccess.get_file_as_bytes(SAVE_DIR.path_join(name)) != _save_files[name]:
			mismatches.append("bytes:" + name)
	for name: String in present:
		if not _save_files.has(name):
			mismatches.append("extra:" + name)
	if not _save_dir_existed and DirAccess.dir_exists_absolute(abs_dir) \
		and DirAccess.get_files_at(abs_dir).is_empty():
		DirAccess.remove_absolute(abs_dir)
	var dir_ok := _save_dir_existed or not DirAccess.dir_exists_absolute(abs_dir)
	_check(mismatches.is_empty() and dir_ok,
		"自动存档目录已恢复原状（原文件 %d，清理新增 %d，异常 %s）" % [
			_save_files.size(), removed, str(mismatches),
		])
	print("[probe] save_restore existed=%s files=%d removed_new=%d mismatches=%d dir_ok=%s" % [
		str(_save_dir_existed), _save_files.size(), removed, mismatches.size(), str(dir_ok),
	])
