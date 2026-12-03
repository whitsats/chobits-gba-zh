extends Node
## 渲染截图：VN 序章、行动地图、Lv13 小游戏各一张 1920×1080。
##   Godot_v4.7.2-stable_win64_console.exe --path port --resolution 640x360 res://verify/game_capture.tscn

const OUT_DIR := "res://screenshots/game"
const FONT := preload("res://fonts/NotoSansSC-VF.ttf")

var _failures := 0


func _ready() -> void:
	AudioServer.set_bus_mute(0, true)
	_run()


func _run() -> void:
	AssetResolver.prefer_hd = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	await _capture_vn()
	await _capture_map()
	await _capture_minigame()
	if _failures == 0:
		print("GAME_SCREENSHOT_OK")
	else:
		print("GAME_SCREENSHOT_FAILED ", _failures)
	get_tree().quit(0 if _failures == 0 else 1)


func _capture_vn() -> void:
	var viewport := _new_viewport()
	var vn: Control = load("res://game/vn_screen.gd").new()
	vn.size = Vector2(1920, 1080)
	viewport.add_child(vn)
	await get_tree().process_frame
	vn.load_scene("prologue", 0)
	vn._advance()
	vn._advance()
	await _save(viewport, "game_vn.png")
	viewport.queue_free()
	await get_tree().process_frame


func _capture_map() -> void:
	var viewport := _new_viewport()
	var map: Control = load("res://game/map_screen.gd").new()
	map.size = Vector2(1920, 1080)
	viewport.add_child(map)
	await get_tree().process_frame
	map.show_map("day1")
	await _save(viewport, "game_map.png")
	viewport.queue_free()
	await get_tree().process_frame


func _capture_minigame() -> void:
	var viewport := _new_viewport()
	var game: Control = load("res://game/minigame_screen.gd").new()
	game.size = Vector2(1920, 1080)
	viewport.add_child(game)
	await get_tree().process_frame
	game.start_game("morning_exercise", 13, 5)
	for _i in 3:
		game._engine.advance(game._engine.beat_duration())
	await _save(viewport, "game_minigame.png")
	viewport.queue_free()
	await get_tree().process_frame


func _new_viewport() -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1920, 1080)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.transparent_bg = false
	add_child(viewport)
	return viewport


func _save(viewport: SubViewport, filename: String) -> void:
	for _frame in 5:
		await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	var path := OUT_DIR.path_join(filename)
	var error := image.save_png(ProjectSettings.globalize_path(path))
	_check(error == OK and FileAccess.file_exists(path), "输出 " + filename)
	_check(image.get_size() == Vector2i(1920, 1080), "%s 尺寸 1920×1080" % filename)
	_check_not_blank(image, filename)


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
	_check(colors.size() >= 20 and luminance > 0.05,
		"%s 非空白（%d 色，亮度 %.3f）" % [filename, colors.size(), luminance])


func _check(condition: bool, label: String) -> void:
	if condition:
		print("[capture] PASS ", label)
	else:
		_failures += 1
		printerr("[capture] FAIL ", label)
