extends Node
## PC 渲染取证：标题/新建记录 + 当前启动时间轴（data/startup_sequence.json）的关键帧。
## 运行（需要渲染器，不是 --headless）：
##   Godot_v4.7.2-stable_win64.exe --path port res://verify/startup_capture.tscn \
##     --resolution 640x360 --audio-driver Dummy
## 输出：port/screenshots/startup/*.png + manifest.json
## 关键帧不写死帧号：取每段首/末帧（段长 ≥6 时再取中间帧），再补上闪白帧与其相邻普通帧，
## 时间取该帧的 t_start，因此时间轴改版后重跑即可与账本一致。

const OUT := "res://screenshots/startup"


func _ready() -> void:
	await _run()
	get_tree().quit(0)


func _run() -> void:
	# 与运行时默认一致：HD 优先，避免截图比实际画面模糊一个层级。
	AssetResolver.prefer_hd = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	ProjectSettings.set_setting("chobits/startup_manual", true)

	var vp := SubViewport.new()
	vp.size = Vector2i(960, 720)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var seq = load("res://game/startup_sequence.gd").new()
	vp.add_child(seq)
	if not seq.load_timeline():
		printerr("[startup-capture] FAIL: 无法加载时间轴")
		get_tree().quit(1)
		return
	seq.start()

	var targets := _frame_targets(seq)
	var manifest: Array = []
	var by_frame := {}
	for target: int in targets:
		var delta: int = target - seq.current_frame_index()
		if delta > 0:
			seq.advance_frames(delta)
		var state: Dictionary = seq.frame_state(target)
		var segment: String = str(state.get("segment", ""))
		var asset: String = str(state.get("id", ""))
		var file := "frame_%04d_%s.png" % [target, segment]
		var hash: String = await _save(vp, OUT + "/" + file)
		var entry := {
			"frame": target,
			"t_start": snappedf(float(state.get("t_start", 0.0)), 0.001),
			"t_end": snappedf(float(state.get("t_end", 0.0)), 0.001),
			"segment": segment,
			"asset": asset,
			"category": str(state.get("category", "")),
			"overlay": str(state.get("overlay_id", "")),
			"flash": bool(state.get("flash", false)),
			"bgm": AudioLayer.current_bgm_id(),
			"bgm_start_frame": seq.bgm_start_frame,
			"bgm_start_msec": seq.bgm_start_msec,
			"bgm_evidence": seq.bgm_evidence,
			"file": file,
			"sha256": hash,
		}
		manifest.append(entry)
		by_frame[target] = entry
		print("[startup-capture] frame=%04d t=%.3f..%.3f segment=%s asset=%s flash=%s bgm=%s file=%s" % [
			target, float(state.get("t_start", 0.0)), float(state.get("t_end", 0.0)),
			segment, asset, str(state.get("flash", false)), AudioLayer.current_bgm_id(), file,
		])

	var empty_hashes := 0
	var flash_pairs: Array = []
	for frame: int in by_frame:
		var entry: Dictionary = by_frame[frame]
		if str(entry.get("sha256", "")).is_empty():
			empty_hashes += 1
		var next: Dictionary = by_frame.get(frame + 1, {})
		if bool(entry.get("flash", false)) and not next.is_empty() \
			and str(next.get("segment", "")) == str(entry.get("segment", "")) \
			and not bool(next.get("flash", false)):
			flash_pairs.append([entry, next])
	var flash_ok := not flash_pairs.is_empty()
	for pair: Array in flash_pairs:
		var flash_hash := str((pair[0] as Dictionary).get("sha256", ""))
		var plain_hash := str((pair[1] as Dictionary).get("sha256", ""))
		var different := not flash_hash.is_empty() and flash_hash != plain_hash
		print("[startup-capture] flash frame=%04d vs plain=%04d different=%s" % [
			int((pair[0] as Dictionary).get("frame", -1)),
			int((pair[1] as Dictionary).get("frame", -1)), str(different),
		])
		flash_ok = flash_ok and different
	if empty_hashes > 0 or not flash_ok:
		printerr("[startup-capture] FAIL: 有 %d 张图未写出或缺少/无法区分闪白帧" % empty_hashes)
		get_tree().quit(1)
		return

	# 标题与新建记录页（竖屏 1080×1920，接近 Android 取景）。
	var title_vp := SubViewport.new()
	title_vp.size = Vector2i(1080, 1920)
	title_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(title_vp)
	var title = load("res://touch_shell.tscn").instantiate()
	title_vp.add_child(title)
	await _save(title_vp, OUT + "/00_title.png")
	manifest.append({
		"frame": -1,
		"t_start": 0.0,
		"t_end": 0.0,
		"segment": "title",
		"asset": "01_ui_screens/title_stripe_bg+ui_style",
		"category": "touch_shell",
		"overlay": "",
		"flash": false,
		"bgm": AudioLayer.current_bgm_id(),
		"file": "00_title.png",
	})
	title._open_new_record()
	await _save(title_vp, OUT + "/01_new_record.png")
	manifest.append({
		"frame": -1,
		"t_start": 0.0,
		"t_end": 0.0,
		"segment": "new_record",
		"asset": "touch_shell/new_record",
		"category": "touch_shell",
		"overlay": "",
		"flash": false,
		"bgm": AudioLayer.current_bgm_id(),
		"file": "01_new_record.png",
	})
	title.queue_free()

	var manifest_file := FileAccess.open(OUT + "/manifest.json", FileAccess.WRITE)
	manifest_file.store_string(JSON.stringify({
		"timeline": "res://data/startup_sequence.json",
		"prefer_hd": AssetResolver.prefer_hd,
		"total_frames": seq.total_frames,
		"duration_seconds": snappedf(seq.duration_seconds(), 0.001),
		"bgm": seq.bgm_id,
		"bgm_start_frame": seq.bgm_start_frame,
		"bgm_start_msec": seq.bgm_start_msec,
		"bgm_evidence": seq.bgm_evidence,
		"frames": manifest,
	}, "  "))
	manifest_file.close()
	var total_frames := int(seq.total_frames)
	var duration := float(seq.duration_seconds())
	seq.queue_free()
	AudioLayer.stop_bgm()
	ProjectSettings.set_setting("chobits/startup_manual", false)
	print("[startup-capture] manifest=%s/%s frames=%d total=%d duration=%.3f" % [
		OUT, "manifest.json", manifest.size(), total_frames, duration,
	])
	print("STARTUP_CAPTURE_OK")


## 每段取首/中/末帧，再补闪白帧与同段相邻普通帧；始终含首末帧。
func _frame_targets(seq) -> Array:
	var targets := {}
	var segment_start := 0
	var segment := ""
	for index in range(seq.total_frames):
		var state: Dictionary = seq.frame_state(index)
		var sid := str(state.get("segment", ""))
		if index == 0:
			segment = sid
		if sid != segment:
			_add_segment_targets(targets, segment_start, index - 1)
			segment = sid
			segment_start = index
		if bool(state.get("flash", false)):
			targets[index] = true
			if index + 1 < seq.total_frames:
				var next: Dictionary = seq.frame_state(index + 1)
				if str(next.get("segment", "")) == sid and not bool(next.get("flash", false)):
					targets[index + 1] = true
	_add_segment_targets(targets, segment_start, seq.total_frames - 1)
	var sorted: Array = targets.keys()
	sorted.sort()
	return sorted


func _add_segment_targets(targets: Dictionary, first: int, last: int) -> void:
	targets[first] = true
	targets[last] = true
	if last - first >= 5:
		targets[int((first + last) / 2)] = true


func _save(vp: SubViewport, path: String) -> String:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := vp.get_texture().get_image()
	var absolute := ProjectSettings.globalize_path(path)
	var error := image.save_png(absolute)
	if error != OK:
		printerr("[startup-capture] save failed error=%d path=%s" % [error, path])
		return ""
	return FileAccess.get_sha256(absolute)
