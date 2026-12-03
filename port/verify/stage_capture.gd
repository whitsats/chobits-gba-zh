extends Node
## 截图回归：用真实资产合成 1920×1080 与 2400×1080 舞台，保存并和基线做像素比对。
##   Godot_v4.7.2-stable_win64_console.exe --path port --resolution 640x360 res://verify/stage_capture.tscn
## 首次运行会在 screenshots/assets/baseline/ 建立基线；改动舞台后删除对应基线即可重建。

const STAGE_SCRIPT := preload("res://asset_stage.gd")
const FONT := preload("res://fonts/NotoSansSC-VF.ttf")
const OUT_DIR := "res://screenshots/assets"
const BASELINE_DIR := "res://screenshots/assets/baseline"
const MAX_MEAN_ERROR := 1.0

var _failures := 0


func _ready() -> void:
	_run()


func _run() -> void:
	# 截图固定按「高清优先」合成，保证基线与机器上的偏好设置无关。
	AssetResolver.prefer_hd = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BASELINE_DIR))
	await _capture(Vector2i(1920, 1080), false)
	await _capture(Vector2i(2400, 1080), true)
	if _failures == 0:
		print("STAGE_SCREENSHOT_OK")
	else:
		print("STAGE_SCREENSHOT_FAILED ", _failures)
	get_tree().quit(0 if _failures == 0 else 1)


func _capture(vp_size: Vector2i, tall: bool) -> void:
	var viewport := SubViewport.new()
	viewport.size = vp_size
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.transparent_bg = false
	add_child(viewport)
	viewport.add_child(_build_frame(vp_size, tall))

	for _frame in 4:
		await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	var filename := "stage_%dx%d.png" % [vp_size.x, vp_size.y]
	var output := OUT_DIR.path_join(filename)
	var error := image.save_png(ProjectSettings.globalize_path(output))
	_check(error == OK and FileAccess.file_exists(output), "输出 " + filename)
	_check(image.get_size() == vp_size, "%s 尺寸 %s" % [filename, str(image.get_size())])
	_check_not_blank(image, filename)
	_check_regression(image, filename)

	viewport.queue_free()
	await get_tree().process_frame


func _build_frame(vp_size: Vector2i, tall: bool) -> Control:
	var root := Control.new()
	root.size = Vector2(vp_size)

	var stage := STAGE_SCRIPT.new() as Control
	stage.size = Vector2(vp_size)
	root.add_child(stage)

	if tall:
		var shown: bool = stage.show_asset("02_cg", "092_grp77")
		_check(shown and stage.layer == "hd", "092_grp77 使用 hd 高清图")
		stage.set_scroll_ratio(0.5)
	else:
		var shown: bool = stage.show_asset("01_bg", "BG_motoheya_m")
		_check(shown and stage.layer == "hd", "BG_motoheya_m 使用 hd")
		_add_bust(root, vp_size)

	_add_caption(root, vp_size, tall)
	return root


func _add_bust(root: Control, vp_size: Vector2i) -> void:
	var outfit := AssetResolver.load_texture("04_chii_bust_rgba", "00_BU_motohuku_bust04")
	var part := AssetResolver.load_texture("04_chii_bust_parts_rgba", "bust04_f01")
	if outfit == null or part == null:
		_check(false, "小唧站姿/表情差分加载")
		return
	var scale := vp_size.y * 0.62 / outfit.get_height()
	var outfit_rect := TextureRect.new()
	outfit_rect.texture = outfit
	outfit_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	outfit_rect.stretch_mode = TextureRect.STRETCH_SCALE
	outfit_rect.size = outfit.get_size() * scale
	outfit_rect.position = Vector2(
		vp_size.x - outfit_rect.size.x - vp_size.x * 0.08,
		vp_size.y - outfit_rect.size.y - vp_size.y * 0.1
	)
	root.add_child(outfit_rect)

	var offset := AssetResolver.bust_part_offset("00_BU_motohuku_bust04", "bust04_f01")
	var part_rect := TextureRect.new()
	part_rect.texture = part
	part_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	part_rect.stretch_mode = TextureRect.STRETCH_SCALE
	part_rect.size = part.get_size() * scale
	part_rect.position = outfit_rect.position + Vector2(offset) * scale
	root.add_child(part_rect)


func _add_caption(root: Control, vp_size: Vector2i, tall: bool) -> void:
	var lines := PackedStringArray()
	lines.append("CHOBITS GBA · 资产合包截图回归")
	lines.append("%d×%d · base 1634 · hd 291 · 去重 310（跨目录 5）" % [vp_size.x, vp_size.y])
	if tall:
		lines.append("02_cg/092_grp77 · hd 1280×2048 · 纵向滚动 50%")
		lines.append("6 张竖向长图已按原比例返工收录，不再回退 base")
	else:
		lines.append("01_bg/BG_motoheya_m · hd 2048×1536 · 舞台 1440×1080 等比")
		lines.append("小唧立绘 + 表情差分 · dx 148 dy 140（canvas_bbox ×4）")

	var label := Label.new()
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", 34)
	label.add_theme_color_override("font_color", Color8(242, 239, 230))
	label.add_theme_color_override("font_outline_color", Color8(10, 12, 16, 220))
	label.add_theme_constant_override("outline_size", 8)
	label.position = Vector2(64, vp_size.y - 236)
	label.size = Vector2(1050, 200)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.text = "\n".join(lines)
	root.add_child(label)


func _check_not_blank(image: Image, filename: String) -> void:
	var probe := image.duplicate() as Image
	probe.resize(96, 54, Image.INTERPOLATE_BILINEAR)
	var colors := {}
	var luminance := 0.0
	for y in 54:
		for x in 96:
			var color := probe.get_pixel(x, y)
			colors[color.to_rgba32()] = true
			luminance += (color.r + color.g + color.b) / 3.0
	luminance /= 96.0 * 54.0
	_check(colors.size() >= 16 and luminance > 0.05,
		"%s 非空白（%d 色，亮度 %.3f）" % [filename, colors.size(), luminance])


func _check_regression(image: Image, filename: String) -> void:
	var baseline_path := BASELINE_DIR.path_join(filename)
	if not FileAccess.file_exists(baseline_path):
		var error := image.save_png(ProjectSettings.globalize_path(baseline_path))
		_check(error == OK, "建立基线 " + filename)
		return
	var baseline := Image.load_from_file(ProjectSettings.globalize_path(baseline_path))
	if baseline.is_empty() or baseline.get_size() != image.get_size():
		_check(false, "%s 基线缺失或尺寸不一致（删除 %s 可重建）" % [filename, baseline_path])
		return
	var mean_error := _mean_abs_error(image, baseline)
	_check(mean_error <= MAX_MEAN_ERROR, "%s 与基线一致（MAE %.3f/255）" % [filename, mean_error])


func _mean_abs_error(a: Image, b: Image) -> float:
	var total := 0.0
	var samples := 0
	for y in range(0, a.get_height(), 4):
		for x in range(0, a.get_width(), 4):
			var left := a.get_pixel(x, y)
			var right := b.get_pixel(x, y)
			total += absf(left.r - right.r) + absf(left.g - right.g) + absf(left.b - right.b)
			samples += 3
	return 0.0 if samples == 0 else total / samples * 255.0


func _check(condition: bool, label: String) -> void:
	if condition:
		print("[capture] PASS ", label)
	else:
		_failures += 1
		printerr("[capture] FAIL ", label)
