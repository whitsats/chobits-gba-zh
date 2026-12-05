extends Node
## 启动时间轴无头检查：
##   Godot_v4.7.2-stable_win64_console.exe --headless --audio-driver Dummy \
##     --path port res://tests/startup_checks.tscn
## 验证：v2 原版实录时间轴、160 项唯一资产全覆盖、t_start/t_end 单调至 91.50s、
## B01 从 0ms 非循环起播、卡顿自动追帧抗漂移。

const TIMELINE_PATH := "res://data/startup_sequence.json"
const EXPECTED_TOTAL := 135
const EXPECTED_DURATION := 91.5
const EXPECTED_BGM_OFFSET_MSEC := 0
const EXPECTED_SEGMENTS := {
	"lightning": 2,
	"eye_wake": 38,
	"title_logo": 1,
	"intro_cuts": 16,
	"turns": 17,
	"chorus_cuts": 5,
	"hands": 28,
	"finale_cuts": 13,
	"closing_eyes": 15,
}
const EXPECTED_ORDER := [
	"lightning", "eye_wake", "title_logo", "intro_cuts", "turns",
	"chorus_cuts", "hands", "finale_cuts", "closing_eyes",
]

var _checks := 0
var _failures := 0
var _cues: Array = []


func _ready() -> void:
	await _run()
	print("[startup-checks] checks=%d failures=%d" % [_checks, _failures])
	if _failures == 0:
		print("STARTUP_CHECKS_OK %d/%d" % [_checks, _checks])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if ok:
		print("[startup-checks] ok: ", message)
	else:
		_failures += 1
		printerr("[startup-checks] FAIL: ", message)


func _run() -> void:
	var data := _read_timeline()
	_check(not data.is_empty(), "读取 startup_sequence.json")
	if data.is_empty():
		return
	_check(int(data.get("version", 0)) == 2, "时间轴版本 v2")
	_check(is_equal_approx(float(data.get("duration_seconds", 0.0)), EXPECTED_DURATION),
		"声明总时长 91.50s")
	var audio: Dictionary = data.get("audio", {})
	_check(str(audio.get("id", "")) == "B01", "BGM id=B01")
	_check(int(audio.get("start_frame", -1)) == 0, "BGM 从 frame 0 起播")
	_check(int(audio.get("start_msec", -1)) == EXPECTED_BGM_OFFSET_MSEC,
		"BGM 从 B01 0.000s 起播（对齐原版 t_op=3.82s）")
	_check(str(audio.get("evidence", "")) == "rom_boot_capture",
		"BGM 证据等级=冷启动原版 OP 实录")
	_check_coverage(data)
	_check_anim_accounting(data)

	ProjectSettings.set_setting("chobits/startup_manual", true)
	var seq = load("res://game/startup_sequence.gd").new()
	add_child(seq)
	await get_tree().process_frame
	seq.audio_cue.connect(_on_audio_cue)
	_check(seq.load_timeline(), "播放器加载时间轴")
	_check(seq.total_frames == EXPECTED_TOTAL, "播放器时间轴条目 = %d（实际 %d）" % [EXPECTED_TOTAL, seq.total_frames])
	_check_segments(seq)
	_check_ledger(seq)
	_check_monotonic_time(seq)

	var before := AudioLayer.requested_count("bgm", "B01")
	seq.start()
	var after := AudioLayer.requested_count("bgm", "B01")
	_check(after > before, "start() 在 frame 0 发起 BGM 请求（%d→%d）" % [before, after])
	_check(AudioLayer.current_bgm_id() == "B01", "frame 0 时 BGM=B01（%s）" % AudioLayer.current_bgm_id())
	_check(not AudioLayer.is_bgm_looping(), "OP 的 B01 为非循环")
	_check(_cues.size() == 1 and int(_cues[0].get("frame", -1)) == 0
		and str(_cues[0].get("id", "")) == "B01"
		and str(_cues[0].get("evidence", "")) == "rom_boot_capture",
		"audio_cue(frame=0, bgm, B01, rom_boot_capture)")

	var mismatches := 0
	for i in range(1, seq.total_frames):
		seq.advance_frames(1)
		var state: Dictionary = seq.frame_state(i)
		if seq.current_asset_id() != str(state.get("id", "")) \
			or seq.current_segment_id() != str(state.get("segment", "")):
			mismatches += 1
	_check(mismatches == 0, "%d 帧逐帧推进与时间轴一致（mismatch=%d）" % [EXPECTED_TOTAL, mismatches])
	_check(not seq.is_finished(), "最后一帧之前不提前 finished")
	seq.advance_frames(1)
	_check(seq.is_finished() and not seq.was_skipped(), "自然播放结束（未跳过）")
	_check(seq.frames_shown() == EXPECTED_TOTAL, "frames_shown=%d" % seq.frames_shown())
	_check(seq.current_frame_index() == EXPECTED_TOTAL - 1,
		"结束停在最后一帧（%d）" % seq.current_frame_index())
	_check(bool(seq.frame_state(0).get("flash", false))
		and not bool(seq.frame_state(1).get("flash", false)),
		"闪电段前 0.35s 白闪、随后恢复（frame 0 闪，frame 1 不闪）")
	_check(absf(seq.duration_seconds() - EXPECTED_DURATION) < 0.01,
		"播放器总时长 = 91.50s（实际 %.3f）" % seq.duration_seconds())
	_check(not AudioLayer.is_bgm_looping(),
		"OP 的 B01 仍为非循环，不等待 193s 全曲")

	await _check_catchup_and_skip_guard()

	print("[startup-checks] summary frames=%d segments=%d cues=%d mismatches=%d bgm=%s" % [
		seq.total_frames, seq.segment_meta.size(), _cues.size(), mismatches, AudioLayer.current_bgm_id(),
	])
	seq.queue_free()
	AudioLayer.stop_bgm()
	ProjectSettings.set_setting("chobits/startup_manual", false)


func _read_timeline() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TIMELINE_PATH))
	return parsed if parsed is Dictionary else {}


func _check_segments(seq) -> void:
	var ids: Array = []
	for meta: Dictionary in seq.segment_meta:
		var sid := str(meta.get("id", ""))
		ids.append(sid)
		_check(int(meta.get("frames", 0)) == int(EXPECTED_SEGMENTS.get(sid, -1)),
			"段 %s 帧数 = %d（实际 %d）" % [
				sid, int(EXPECTED_SEGMENTS.get(sid, -1)), int(meta.get("frames", 0)),
			])
	_check(ids == EXPECTED_ORDER, "段顺序与原版实录一致（%s）" % str(ids))


func _check_monotonic_time(seq) -> void:
	var prev_end := 0.0
	var monotonic := true
	for i in range(int(seq.total_frames)):
		var st: Dictionary = seq.frame_state(i)
		var t0 := float(st.get("t_start", -1.0))
		var t1 := float(st.get("t_end", -1.0))
		if absf(t0 - prev_end) > 0.001 or t1 <= t0:
			monotonic = false
			break
		prev_end = t1
	_check(monotonic and absf(prev_end - EXPECTED_DURATION) < 0.01,
		"每帧 t_start/t_end 严密衔接且累计 91.50s（实际 %.3f）" % prev_end)


func _check_coverage(data: Dictionary) -> void:
	var seen := {}
	var anim := {}
	var c14 := {}
	var hands := {}
	var ui_assets := {}
	for seg_value: Variant in data.get("segments", []):
		if not seg_value is Dictionary:
			continue
		var seg: Dictionary = seg_value
		var kind := str(seg.get("kind", ""))
		var category := str(seg.get("category", ""))
		if kind == "timeline":
			for raw_item: Variant in seg.get("items", []):
				if not raw_item is Dictionary:
					continue
				var item: Dictionary = raw_item
				var icat := str(item.get("category", category))
				var iid := str(item.get("id", ""))
				_record_asset(seen, anim, c14, hands, ui_assets, icat, iid)
		elif kind == "frames":
			var ov_cat := str(seg.get("overlay_category", ""))
			for id_value: Variant in seg.get("ids", []):
				_record_asset(seen, anim, c14, hands, ui_assets, category, str(id_value))
			for id_value: Variant in seg.get("overlay_ids", []):
				_record_asset(seen, anim, c14, hands, ui_assets, ov_cat, str(id_value))
		elif kind == "still":
			_record_asset(seen, anim, c14, hands, ui_assets, category, str(seg.get("asset_id", seg.get("id", ""))))

	_check(anim.size() == 72, "03_c14_anim 72 帧全部排入（%d）" % anim.size())
	_check(c14.size() == 31, "03_c14 31 张全部排入（%d）" % c14.size())
	_check(hands.size() == 56, "手部 bg+rgba 56 张全部排入（%d）" % hands.size())
	_check(ui_assets.has("01_ui_screens/title_chobits_logo"), "包含标题卡 01_ui_screens/title_chobits_logo")
	_check(seen.size() == 72 + 31 + 56 + 1, "唯一资产 %d 项" % seen.size())

	var missing: Array = []
	for key: String in seen.keys():
		var parts := key.split("/", true, 1)
		if parts.size() != 2 or AssetResolver.resolve_path(parts[0], parts[1]).is_empty():
			missing.append(key)
	_check(missing.is_empty(), "全部时间轴资产可解析（缺失 %d：%s）" % [missing.size(), str(missing.slice(0, 8))])


func _record_asset(seen: Dictionary, anim: Dictionary, c14: Dictionary, hands: Dictionary, ui_assets: Dictionary, cat: String, id: String) -> void:
	var key := cat + "/" + id
	seen[key] = true
	if cat == "03_c14_anim":
		anim[id] = true
	elif cat == "03_c14":
		c14[id] = true
	elif cat.begins_with("04_op_hands_anim"):
		hands[key] = true
	else:
		ui_assets[key] = true


func _check_anim_accounting(data: Dictionary) -> void:
	var accounting: Dictionary = data.get("accounting", {})
	_check(int(accounting.get("anim_files", 0)) == 72
		and int(accounting.get("anim_unique_exact_duplicate_of", 0)) == 68
		and int(accounting.get("c14_files", 0)) == 31
		and int(accounting.get("hands_bg_files", 0)) == 28
		and int(accounting.get("hands_overlay_files", 0)) == 28,
		"时间轴 accounting 元数据完整")


func _check_ledger(seq) -> void:
	var ledger := {}
	for i in range(int(seq.total_frames)):
		var state: Dictionary = seq.frame_state(i)
		var key := str(state.get("category", "")) + "/" + str(state.get("id", ""))
		ledger[key] = true
		var overlay_id := str(state.get("overlay_id", ""))
		if not overlay_id.is_empty():
			ledger[str(state.get("overlay_category", "")) + "/" + overlay_id] = true
	_check(ledger.size() == 160, "播放器实际调度唯一资产 = 160（实际 %d）" % ledger.size())


func _check_catchup_and_skip_guard() -> void:
	ProjectSettings.set_setting("chobits/startup_manual", false)
	var guard_seq = load("res://game/startup_sequence.gd").new()
	add_child(guard_seq)
	await get_tree().process_frame
	guard_seq.load_timeline()
	guard_seq.start()
	# 模拟掉帧卡顿 1.6s：应直接跳到 eye_wake 段（t=1.6s），绝不累计落后。
	guard_seq._process(1.6)
	_check(guard_seq.current_frame_index() >= 2 and guard_seq.current_segment_id() == "eye_wake",
		"卡顿 1.6s 后自动追帧到 eye_wake（frame=%d seg=%s）" % [
			guard_seq.current_frame_index(), guard_seq.current_segment_id(),
		])
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	guard_seq._gui_input(click)
	_check(not guard_seq.is_finished(), "启动守卫内的首个点击只被消费，不跳过 OP")
	guard_seq._skip_guard_until = 0
	var key := InputEventKey.new()
	key.pressed = true
	guard_seq._unhandled_input(key)
	_check(guard_seq.is_finished() and guard_seq.was_skipped(), "守卫结束后按键仍可跳过 OP")
	guard_seq.queue_free()


func _on_audio_cue(frame: int, kind: String, id: String, evidence: String) -> void:
	_cues.append({"frame": frame, "kind": kind, "id": id, "evidence": evidence})
	print("[startup-checks] audio_cue frame=%d kind=%s id=%s evidence=%s" % [frame, kind, id, evidence])
