extends Node
## PC 渲染取证：标题/新建记录 + 开场关键帧。
## 运行（需要渲染器，不是 --headless）：
##   Godot_v4.7.2-stable_win64.exe --path port res://verify/startup_capture.tscn \
##     --resolution 640x360 --audio-driver Dummy
## 输出：port/screenshots/startup/*.png + manifest.json

const OUT := "res://screenshots/startup"
const FRAME_TARGETS := [0, 15, 29, 30, 33, 41, 42, 63, 84, 183, 342, 402, 420, 443, 471]


func _ready() -> void:
	await _run()
	get_tree().quit(0)


func _run() -> void:
	AssetResolver.prefer_hd = false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	ProjectSettings.set_setting("chobits/startup_manual", true)

	var vp := SubViewport.new()
	vp.size = Vector2i(960, 720)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var seq = load("res://game/startup_sequence.gd").new()
	vp.add_child(seq)
	seq.load_timeline()
	seq.start()

	var manifest: Array = []
	var hashes := {}
	for target: int in FRAME_TARGETS:
		var delta: int = target - seq.current_frame_index()
		if delta > 0:
			seq.advance_frames(delta)
		var segment: String = seq.current_segment_id()
		var asset: String = seq.current_asset_id()
		var file := "frame_%04d_%s.png" % [target, segment]
		var hash: String = await _save(vp, OUT + "/" + file)
		hashes[target] = hash
		manifest.append({
			"frame": target,
			"t": snappedf(float(target) / float(seq.fps), 0.001),
			"segment": segment,
			"asset": asset,
			"bgm": AudioLayer.current_bgm_id(),
			"bgm_start_frame": seq.bgm_start_frame,
			"bgm_evidence": seq.bgm_evidence,
			"file": file,
			"sha256": hash,
		})
		print("[startup-capture] frame=%04d t=%.3f segment=%s asset=%s bgm=%s file=%s" % [
			target, float(target) / float(seq.fps), segment, asset,
			AudioLayer.current_bgm_id(), file,
		])

	var flash_hash_ok := str(hashes.get(30, "")) != "" \
		and str(hashes.get(30, "")) != str(hashes.get(33, ""))
	print("[startup-capture] flash sha256 frame30=%s frame33=%s different=%s" % [
		str(hashes.get(30, "")), str(hashes.get(33, "")), str(flash_hash_ok),
	])
	if not flash_hash_ok:
		printerr("[startup-capture] FAIL: 闪电白闪帧与普通闪电帧哈希相同")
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
		"t": 0.0,
		"segment": "title",
		"asset": "01_ui_screens/title_stripe_bg+ui_style",
		"bgm": AudioLayer.current_bgm_id(),
		"file": "00_title.png",
	})
	title._open_new_record()
	await _save(title_vp, OUT + "/01_new_record.png")
	manifest.append({
		"frame": -1,
		"t": 0.0,
		"segment": "new_record",
		"asset": "touch_shell/new_record",
		"bgm": AudioLayer.current_bgm_id(),
		"file": "01_new_record.png",
	})
	title.queue_free()

	var manifest_file := FileAccess.open(OUT + "/manifest.json", FileAccess.WRITE)
	manifest_file.store_string(JSON.stringify({
		"fps": float(seq.fps),
		"total_frames": seq.total_frames,
		"bgm": seq.bgm_id,
		"bgm_start_frame": seq.bgm_start_frame,
		"bgm_evidence": seq.bgm_evidence,
		"frames": manifest,
	}, "  "))
	manifest_file.close()
	seq.queue_free()
	AudioLayer.stop_bgm()
	ProjectSettings.set_setting("chobits/startup_manual", false)
	print("[startup-capture] manifest=%s/%s frames=%d" % [OUT, "manifest.json", manifest.size()])
	print("STARTUP_CAPTURE_OK")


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
