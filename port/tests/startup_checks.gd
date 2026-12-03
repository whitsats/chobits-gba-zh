extends Node
## 启动时间轴无头检查：
##   Godot_v4.7.2-stable_win64_console.exe --headless --audio-driver Dummy \
##     --path port res://tests/startup_checks.tscn
## 逐帧推进 472 帧，验证：素材全部排入、每帧资产/段一致、
## BGM 在 frame 0 请求 B01、5.25fps≈89.90s，按时间轴结束而不等 193s 全曲。

const TIMELINE_PATH := "res://data/startup_sequence.json"
const EXPECTED_TOTAL := 472
const EXPECTED_FPS := 5.25
const EXPECTED_DURATION := 89.9048
const EXPECTED_BGM_OFFSET_MSEC := 200
const EXPECTED_SEGMENTS := {
	"eye_wake": 30,
	"lightning": 12,
	"transitions": 42,
	"cuts": 360,
	"hands": 28,
}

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
	_check(int(data.get("total_frames", 0)) == EXPECTED_TOTAL,
		"声明总帧数 %d" % EXPECTED_TOTAL)
	_check(is_equal_approx(float(data.get("fps", 0.0)), EXPECTED_FPS), "时间轴 fps=5.25")
	_check(is_equal_approx(float(data.get("total_frames", 0)) / float(data.get("fps", 1.0)), EXPECTED_DURATION),
		"472 帧 @5.25fps = 89.90s")
	var audio: Dictionary = data.get("audio", {})
	_check(str(audio.get("id", "")) == "B01", "BGM id=B01")
	_check(int(audio.get("start_frame", -1)) == 0, "BGM 从 frame 0 起播")
	_check(int(audio.get("start_msec", -1)) == EXPECTED_BGM_OFFSET_MSEC,
		"BGM 从 B01 0.200s 起播")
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
	_check(seq.total_frames == EXPECTED_TOTAL, "播放器总帧数 = %d" % EXPECTED_TOTAL)
	_check_segments(seq)
	_check_ledger(seq)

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
		if i % 60 == 0:
			print("[startup-checks] frame=%04d t=%.3f segment=%s asset=%s bgm=%s" % [
				i, float(i) / float(seq.fps), seq.current_segment_id(),
				seq.current_asset_id(), AudioLayer.current_bgm_id(),
			])
	_check(mismatches == 0, "472 帧逐帧推进与时间轴一致（mismatch=%d）" % mismatches)
	_check(not seq.is_finished(), "最后一帧之前不提前 finished")
	seq.advance_frames(1)
	_check(seq.is_finished() and not seq.was_skipped(), "自然播放结束（未跳过）")
	_check(seq.frames_shown() == EXPECTED_TOTAL,
		"frames_shown=%d" % seq.frames_shown())
	_check(seq.current_frame_index() == EXPECTED_TOTAL - 1,
		"结束停在最后一帧（%d）" % seq.current_frame_index())
	_check(bool(seq.frame_state(30).get("flash", false))
		and not bool(seq.frame_state(33).get("flash", false)),
		"闪电段前三帧白闪、第四帧恢复（frame 30 闪，frame 33 不闪）")

	_check(is_equal_approx(seq.duration_seconds(), EXPECTED_DURATION),
		"播放器时长 = 472 / 5.25 = 89.90s")
	_check(not AudioLayer.is_bgm_looping(),
		"OP 的 B01 仍为非循环，不等待 193s 全曲")
	await _check_skip_guard()

	print("[startup-checks] summary frames=%d segments=%d cues=%d mismatches=%d bgm=%s evidence=rom_boot_capture" % [
		seq.total_frames, seq.segment_meta.size(), _cues.size(), mismatches,
		AudioLayer.current_bgm_id(),
	])
	seq.queue_free()
	AudioLayer.stop_bgm()
	ProjectSettings.set_setting("chobits/startup_manual", false)


func _read_timeline() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TIMELINE_PATH))
	if not parsed is Dictionary:
		return {}
	return parsed


func _check_segments(seq) -> void:
	var ids: Array = []
	for meta: Dictionary in seq.segment_meta:
		ids.append(str(meta.get("id", "")))
		_check(int(meta.get("frames", 0)) == int(EXPECTED_SEGMENTS.get(str(meta.get("id", "")), -1)),
			"段 %s 帧数 = %d（实际 %d）" % [
				meta.get("id", ""), int(EXPECTED_SEGMENTS.get(str(meta.get("id", "")), -1)),
				int(meta.get("frames", 0)),
			])
	_check(ids == ["eye_wake", "lightning", "transitions", "cuts", "hands"],
		"段顺序 eye_wake→lightning→transitions→cuts→hands（%s）" % str(ids))


func _check_coverage(data: Dictionary) -> void:
	var seen := {}
	var anim := {}
	var c14 := {}
	var hands := {}
	var overlay := {}
	for seg_value: Variant in data.get("segments", []):
		if not seg_value is Dictionary:
			continue
		var seg: Dictionary = seg_value
		var category := str(seg.get("category", ""))
		var kind := str(seg.get("kind", ""))
		var ids: Array = []
		if kind == "frames" or kind == "stills":
			ids = seg.get("ids", [])
		elif kind == "still":
			ids = [str(seg.get("asset_id", seg.get("id", "")))]
		for id_value: Variant in ids:
			var id := str(id_value)
			seen[category + "/" + id] = true
			if category == "03_c14_anim":
				anim[id] = true
			elif category == "03_c14":
				c14[id] = true
			elif category.begins_with("04_op_hands_anim"):
				hands[id] = true
		if not str(seg.get("overlay_id", "")).is_empty():
			overlay[str(seg.get("overlay_category", "")) + "/" + str(seg.get("overlay_id", ""))] = true
		var overlay_ids: Array = seg.get("overlay_ids", [])
		for id_value: Variant in overlay_ids:
			var overlay_category := str(seg.get("overlay_category", ""))
			var overlay_key := overlay_category + "/" + str(id_value)
			overlay[overlay_key] = true
			if overlay_category.begins_with("04_op_hands_anim"):
				hands[overlay_key] = true
				seen[overlay_key] = true

	_check(anim.size() == 72, "03_c14_anim 72 帧全部排入（%d）" % anim.size())
	_check(c14.size() == 31, "03_c14 31 张全部排入（30 切图 + op_lightning，%d）" % c14.size())
	_check(hands.size() == 56, "手部 bg+rgba 56 张全部排入（%d）" % hands.size())
	_check(seen.size() == 72 + 31 + 56,
		"唯一资产 %d（72 动画 + 31 切图 + 56 手部）" % seen.size())

	var missing: Array = []
	for key_value: Variant in seen.keys():
		var key := str(key_value)
		var parts := key.split("/", true, 1)
		if parts.size() != 2 or AssetResolver.resolve_path(parts[0], parts[1]).is_empty():
			missing.append(key)
	for key_value: Variant in overlay.keys():
		var key := str(key_value)
		var parts := key.split("/", true, 1)
		if parts.size() != 2 or AssetResolver.resolve_path(parts[0], parts[1]).is_empty():
			missing.append(key)
	_check(missing.is_empty(), "全部时间轴资产可解析（缺失 %d：%s）" % [missing.size(), str(missing.slice(0, 8))])


func _check_anim_accounting(data: Dictionary) -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/manifest.json"))
	_check(parsed is Dictionary, "读取 assets/manifest.json")
	if not parsed is Dictionary:
		return
	var anim_rows: Array = []
	for value: Variant in (parsed as Dictionary).get("assets", []):
		if value is Dictionary and str((value as Dictionary).get("category", "")) == "03_c14_anim":
			anim_rows.append(value)
	var unique_rows: Array = []
	var dup_rows: Array = []
	var eye := 0
	var trans := 0
	var trans_unique := 0
	for value: Variant in anim_rows:
		var row: Dictionary = value
		var id := str(row.get("id", ""))
		var dup_value: Variant = row.get("exact_duplicate_of", null)
		var is_dup := dup_value != null and not str(dup_value).is_empty()
		if is_dup:
			dup_rows.append(row)
		else:
			unique_rows.append(row)
		if id.begins_with("eye_wake_"):
			eye += 1
		else:
			trans += 1
			if not is_dup:
				trans_unique += 1
	_check(anim_rows.size() == 72, "03_c14_anim 文件数 = 72（%d）" % anim_rows.size())
	_check(unique_rows.size() == 68, "03_c14_anim 去重条目 = 72 - 4 = 68（%d）" % unique_rows.size())
	_check(dup_rows.size() == 4, "exact_duplicate_of 条目 = 4（%d）" % dup_rows.size())
	_check(eye == 30 and trans == 42 and trans_unique == 38,
		"68 的构成：eye_wake 30 + 过场唯一 38（42 文件 - 4 重复）= %d" % (eye + trans_unique))
	_check(eye + trans_unique == 68, "68 含 eye_wake，不是另一段 68 帧过场")
	var pixel_shas := {}
	for value: Variant in anim_rows:
		pixel_shas[str((value as Dictionary).get("pixel_sha1", ""))] = true
	_check(pixel_shas.size() == 71, "pixel_sha1 直接去重 = 71（g6b_hideki_turn_03/05 同像素；68 是 manifest 口径）")
	var dup_ids: Array = []
	for value: Variant in dup_rows:
		dup_ids.append(str((value as Dictionary).get("id", "")))
	dup_ids.sort()
	_check(dup_ids == ["g6a_chii_turn_05", "g6b_hideki_turn_03", "g6b_hideki_turn_05", "g7_hideki_00"],
		"4 个重复条目：%s" % str(dup_ids))
	var in_timeline := {}
	for seg_value: Variant in data.get("segments", []):
		if seg_value is Dictionary and str((seg_value as Dictionary).get("id", "")) == "transitions":
			for id_value: Variant in (seg_value as Dictionary).get("ids", []):
				in_timeline[str(id_value)] = true
	var missing_dup: Array = []
	for id_value: Variant in dup_ids:
		if not in_timeline.has(str(id_value)):
			missing_dup.append(str(id_value))
	_check(missing_dup.is_empty(), "4 个重复条目也全部排在 transitions（缺失 %s）" % str(missing_dup))
	var c14_in_timeline := {}
	for seg_value: Variant in data.get("segments", []):
		if seg_value is Dictionary and str((seg_value as Dictionary).get("id", "")) == "cuts":
			for id_value: Variant in (seg_value as Dictionary).get("ids", []):
				c14_in_timeline[str(id_value)] = true
	var missing_targets: Array = []
	for value: Variant in dup_rows:
		var target := str((value as Dictionary).get("exact_duplicate_of", ""))
		if not target.is_empty() and not c14_in_timeline.has(target):
			missing_targets.append(target)
	_check(missing_targets.is_empty(), "4 个 exact_duplicate_of 指向的 c14 图像也在 cuts（缺失 %s）" % str(missing_targets))
	var accounting: Dictionary = data.get("accounting", {})
	_check(int(accounting.get("anim_files", 0)) == 72
		and int(accounting.get("anim_unique_exact_duplicate_of", 0)) == 68
		and int(accounting.get("transition_unique_exact_duplicate_of", 0)) == 38
		and int(accounting.get("eye_wake_files", 0)) == 30
		and int(accounting.get("anim_unique_pixel_sha1", 0)) == 71,
		"时间轴 accounting 元数据与素材清单一致")


func _expected_ledger() -> Dictionary:
	var expected := {}
	for i in range(30):
		var id := ("eye_wake_s1_%02d" % i) if i < 12 else ("eye_wake_s2_%02d" % (i - 12))
		expected["03_c14_anim/" + id] = {"segment": "eye_wake", "start": i, "frames": 1}
	expected["03_c14/op_lightning"] = {"segment": "lightning", "start": 30, "frames": 12}
	var transitions: Array = []
	for i in range(7):
		transitions.append("g7_hideki_%02d" % i)
	for i in range(15):
		transitions.append("g15_chii_%02d" % i)
	for i in range(8):
		transitions.append("g8_chii_iris_%02d" % i)
	for i in range(6):
		transitions.append("g6a_chii_turn_%02d" % i)
	for i in range(6):
		transitions.append("g6b_hideki_turn_%02d" % i)
	for i in range(transitions.size()):
		expected["03_c14_anim/" + str(transitions[i])] = {
			"segment": "transitions", "start": 42 + i, "frames": 1,
		}
	for i in range(30):
		expected["03_c14/c14_%02d" % i] = {"segment": "cuts", "start": 84 + 12 * i, "frames": 12}
	for i in range(28):
		expected["04_op_hands_anim_bg/op_bg_%02d" % i] = {
			"segment": "hands", "start": 444 + i, "frames": 1,
		}
		expected["04_op_hands_anim_rgba/op_hands_%02d" % i] = {
			"segment": "hands", "start": 444 + i, "frames": 1,
		}
	return expected


func _ledger_add(ledger: Dictionary, key: String, segment: String, index: int) -> void:
	if not ledger.has(key):
		ledger[key] = {
			"segment": segment,
			"start": index,
			"end": index,
			"frames": 0,
		}
	var entry: Dictionary = ledger[key]
	entry["frames"] = int(entry["frames"]) + 1
	entry["end"] = index


func _check_ledger(seq) -> void:
	var ledger := {}
	for i in range(int(seq.total_frames)):
		var state: Dictionary = seq.frame_state(i)
		var key := str(state.get("category", "")) + "/" + str(state.get("id", ""))
		_ledger_add(ledger, key, str(state.get("segment", "")), i)
		var overlay_id := str(state.get("overlay_id", ""))
		if not overlay_id.is_empty():
			_ledger_add(ledger, str(state.get("overlay_category", "")) + "/" + overlay_id,
				str(state.get("segment", "")), i)
	var expected := _expected_ledger()
	var mismatches := 0
	for key_value: Variant in expected.keys():
		var key := str(key_value)
		if not ledger.has(key):
			mismatches += 1
			continue
		var want: Dictionary = expected[key]
		var got: Dictionary = ledger[key]
		if int(got["start"]) != int(want["start"]) \
			or int(got["frames"]) != int(want["frames"]) \
			or str(got["segment"]) != str(want["segment"]):
			mismatches += 1
	_check(expected.size() == 159, "账本期望资产 = 30 睁眼 + 1 闪电 + 42 过场 + 30 切图 + 56 手部 = %d" % expected.size())
	_check(ledger.size() == expected.size(), "时间轴唯一资产 = %d（实际 %d）" % [expected.size(), ledger.size()])
	_check(mismatches == 0, "159 项资产的起始帧/持续帧数/段一致（mismatch=%d）" % mismatches)
	var keys: Array = ledger.keys()
	keys.sort()
	for key_value: Variant in keys:
		var key := str(key_value)
		var got: Dictionary = ledger[key]
		print("[startup-ledger] %s segment=%s start=%d end=%d frames=%d" % [
			key, got["segment"], int(got["start"]), int(got["end"]), int(got["frames"]),
		])


func _check_skip_guard() -> void:
	var guard_seq = load("res://game/startup_sequence.gd").new()
	add_child(guard_seq)
	await get_tree().process_frame
	guard_seq.load_timeline()
	guard_seq.start()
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
