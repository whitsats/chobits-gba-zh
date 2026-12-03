extends Node
## 无头资产契约检查：
##   Godot_v4.7.2-stable_win64_console.exe --headless --path port res://tests/asset_checks.tscn
## 任一断言失败时以退出码 1 结束，供 CI / 交接复核。

const MANIFEST_PATH := "res://assets/manifest.json"
const REPORT_PATH := "res://assets/pack_report.json"
const BASE_ROOT := "res://assets/base"
const HD_ROOT := "res://assets/hd"

const EXPECTED_ENTRIES := 1636
const EXPECTED_BASE := 1634
const EXPECTED_HD := 291
const EXPECTED_DUPLICATES := 310
const EXPECTED_CROSS := 5

const PLACEHOLDERS := ["01_bg/bb.png", "02_cg/005_dammy.png"]
#: 6 张竖向长图已于 2026-11-29 按原比例返工收录，不再回退 base/。
const HD_SKIP: Array[String] = []
const CROSS_PAIRS := [
	["03_c14_anim", "g7_hideki_00", "03_c14", "c14_24"],
	["03_c14_anim", "g6a_chii_turn_05", "03_c14", "c14_18"],
	["03_c14_anim", "g6b_hideki_turn_03", "03_c14", "c14_17"],
	["03_c14_anim", "g6b_hideki_turn_05", "03_c14", "c14_17"],
	["05_kao_rgba", "KAO_smo_aob_f00", "01_ui_rgba", "ui_kao_sumomo_f00"],
]
const SAMPLES := {
	"01_bg": "BG_motoheya_m",
	"01_ui_screens": "ui_dress_bg",
	"01_ui_rgba": "ui_dialog_header",
	"02_cg": "030_grp15",
	"02_prologue": "001_pro_grp01",
	"02_end": "160_end1",
	"03_c14": "c14_24",
	"03_c14_anim": "g7_hideki_01",
	"04_chii_bust_rgba": "00_BU_motohuku_bust04",
	"04_chii_bust_parts_rgba": "bust04_f01",
	"04_chii_closeup_rgba": "chii_closeup_00",
	"04_op_hands_anim_bg": "op_bg_00",
	"04_op_hands_anim_rgba": "op_hands_00",
	"05_kao_rgba": "KAO_moto_aob_f00",
	"06_minigame_rgba": "mg_frame_bg",
}

var _checks := 0
var _failures := 0
var _assets: Array = []
var _by_id: Dictionary = {}
var _redraw_sizes: Dictionary = {}


func _ready() -> void:
	_run()


func _run() -> void:
	# 检查固定按“高清优先”跑，避免上一次「基础贴图」偏好影响结果。
	AssetResolver.prefer_hd = true
	_load_manifest()

	_check(AssetResolver.asset_count() == EXPECTED_ENTRIES,
		"AssetResolver 载入 manifest：%d 项" % AssetResolver.asset_count())

	var base_pngs := _collect_pngs(BASE_ROOT)
	var hd_pngs := _collect_pngs(HD_ROOT)
	_check(base_pngs.size() == EXPECTED_BASE, "base/ PNG = %d（期望 %d）" % [base_pngs.size(), EXPECTED_BASE])
	_check(hd_pngs.size() == EXPECTED_HD, "hd/ PNG = %d（期望 %d）" % [hd_pngs.size(), EXPECTED_HD])

	_check_manifest_presence()
	_check_report()
	_check_duplicates()
	_check_op_hands()
	_check_hd_layers(hd_pngs)
	_check_aspects(hd_pngs)
	_check_sample_loads()
	_check_bust_offset()
	await _check_stage_layout()
	_check_safety_and_stats()

	print("[asset-checks] %d 项检查，失败 %d 项" % [_checks, _failures])
	if _failures == 0:
		print("ASSET_CHECKS_OK")
	else:
		print("ASSET_CHECKS_FAILED")
	get_tree().quit(0 if _failures == 0 else 1)


func _load_manifest() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	_check(parsed is Dictionary, "manifest.json 可解析")
	if not parsed is Dictionary:
		return
	var assets: Variant = parsed.get("assets")
	if not assets is Array:
		_check(false, "manifest.assets 是数组")
		return
	_assets = assets
	_check(_assets.size() == EXPECTED_ENTRIES, "manifest 条目 = %d（期望 %d）" % [_assets.size(), EXPECTED_ENTRIES])
	for raw: Variant in _assets:
		if not raw is Dictionary:
			continue
		_by_id[str(raw.get("id", ""))] = raw
		var redraw_rel := str(raw.get("redraw_rel", ""))
		var size: Variant = raw.get("size")
		if not redraw_rel.is_empty() and size is Array and size.size() == 2:
			_redraw_sizes[redraw_rel] = Vector2(float(size[0]), float(size[1]))


func _check_manifest_presence() -> void:
	var present := 0
	var missing := PackedStringArray()
	for raw: Variant in _assets:
		if not raw is Dictionary:
			continue
		var rel := str(raw.get("raw_rel", ""))
		if rel in PLACEHOLDERS:
			continue
		if FileAccess.file_exists(BASE_ROOT.path_join(rel)):
			present += 1
		else:
			missing.append(rel)
	_check(present == EXPECTED_BASE and missing.is_empty(),
		"base/ 覆盖全部 %d 个非占位条目（缺 %s）" % [EXPECTED_BASE, str(missing.slice(0, 5))])


func _check_report() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(REPORT_PATH))
	_check(parsed is Dictionary, "pack_report.json 可解析")
	if not parsed is Dictionary:
		return
	_check(int(parsed.get("base_files", 0)) == EXPECTED_BASE, "报告 base_files = 1634")
	_check(int(parsed.get("hd_files", 0)) == EXPECTED_HD, "报告 hd_files = 291")
	_check(int(parsed.get("duplicates_resolved", 0)) == EXPECTED_DUPLICATES, "报告去重 310 项")
	var cross: Variant = parsed.get("cross_directory_duplicates", [])
	var excluded: Variant = parsed.get("excluded_tall_redraws", [])
	_check(cross is Array and cross.size() == EXPECTED_CROSS, "报告跨目录去重 5 项")
	_check(excluded is Array and excluded.size() == HD_SKIP.size(), "报告跳过 0 张长图")


func _check_duplicates() -> void:
	var total := 0
	var bad := PackedStringArray()
	for raw: Variant in _assets:
		if not raw is Dictionary:
			continue
		var target_value: Variant = raw.get("exact_duplicate_of")
		if target_value == null or str(target_value).is_empty():
			continue
		var target := str(target_value)
		total += 1
		var rep: Variant = _by_id.get(target)
		if not rep is Dictionary:
			bad.append(str(raw.get("raw_rel", "")) + " -> ?")
			continue
		if str(rep.get("pixel_sha1", "")) != str(raw.get("pixel_sha1", "")):
			bad.append(str(raw.get("raw_rel", "")) + " pixel_sha1")
			continue
		var duplicate_bytes := FileAccess.get_file_as_bytes(BASE_ROOT.path_join(str(raw.get("raw_rel", ""))))
		var canonical_bytes := FileAccess.get_file_as_bytes(BASE_ROOT.path_join(str(rep.get("raw_rel", ""))))
		if duplicate_bytes.is_empty() or duplicate_bytes != canonical_bytes:
			bad.append(str(raw.get("raw_rel", "")) + " bytes")
	_check(total == EXPECTED_DUPLICATES, "manifest 去重条目 = %d（期望 %d）" % [total, EXPECTED_DUPLICATES])
	_check(bad.is_empty(), "base/ 中 310 个去重文件与主条目逐字节一致（异常 %s）" % str(bad.slice(0, 5)))

	for pair: Array in CROSS_PAIRS:
		var key := AssetResolver.canonical_key(pair[0], pair[1])
		_check(key == str(pair[2]) + "/" + str(pair[3]),
			"跨目录去重映射 %s/%s -> %s/%s（实际 %s）" % [pair[0], pair[1], pair[2], pair[3], key])
		_check(AssetResolver.pixel_sha1(pair[0], pair[1]) != ""
			and AssetResolver.pixel_sha1(pair[0], pair[1]) == AssetResolver.pixel_sha1(pair[2], pair[3]),
			"跨目录去重 pixel_sha1 一致 %s/%s" % [pair[0], pair[1]])


func _check_op_hands() -> void:
	# 04_op_hands_anim_bg 不在 input_4x 里，需要从 raw_1x 补入；两个目录都是 28 帧 / 27 去重。
	var bg_root := BASE_ROOT.path_join("04_op_hands_anim_bg")
	var fg_root := BASE_ROOT.path_join("04_op_hands_anim_rgba")
	var bg := _collect_pngs(bg_root)
	var fg := _collect_pngs(fg_root)
	_check(bg.size() == 28 and _unique_bytes(bg, bg_root) == 27,
		"04_op_hands_anim_bg 28 帧 / 27 去重（实际 %d / %d）" % [bg.size(), _unique_bytes(bg, bg_root)])
	_check(fg.size() == 28 and _unique_bytes(fg, fg_root) == 27,
		"04_op_hands_anim_rgba 28 帧 / 27 去重（实际 %d / %d）" % [fg.size(), _unique_bytes(fg, fg_root)])


func _check_hd_layers(hd_pngs: PackedStringArray) -> void:
	var on_hd := 0
	for rel: String in hd_pngs:
		if AssetResolver.resolve_layer(rel.get_base_dir(), rel.get_file().get_basename()) == "hd":
			on_hd += 1
	_check(on_hd == EXPECTED_HD, "291 张 hd/ 均被优先解析（实际 %d）" % on_hd)

	for rel: String in HD_SKIP:
		var category := rel.get_base_dir()
		var id := rel.get_file().get_basename()
		var path := AssetResolver.resolve_path(category, id)
		_check(AssetResolver.resolve_layer(category, id) == "base" and path.begins_with(BASE_ROOT),
			"%s 回退 base/（实际 %s）" % [rel, path])
		_check(not FileAccess.file_exists(HD_ROOT.path_join(rel)), "%s 不在 hd/ 中" % rel)


func _check_aspects(hd_pngs: PackedStringArray) -> void:
	var worst := 0.0
	var worst_rel := ""
	var bad := PackedStringArray()
	for rel: String in hd_pngs:
		var raw_size: Variant = _redraw_sizes.get(rel)
		var size := _png_size(HD_ROOT.path_join(rel))
		if not raw_size is Vector2 or size == Vector2i.ZERO:
			bad.append(rel + " 无法读取")
			continue
		var error := absf((float(size.x) / float(size.y)) / (raw_size.x / raw_size.y) - 1.0)
		if error > worst:
			worst = error
			worst_rel = rel
		if error > 0.01:
			bad.append("%s %.3f%%" % [rel, error * 100.0])
	_check(bad.is_empty(), "hd/ 宽高比与 1× 一致（最大偏差 %.3f%% @ %s；异常 %s）" % [worst * 100.0, worst_rel, str(bad.slice(0, 5))])


func _check_sample_loads() -> void:
	for category: String in SAMPLES:
		var id: String = SAMPLES[category]
		var texture := AssetResolver.load_texture(category, id)
		_check(texture != null, "加载 %s/%s（%s）" % [category, id, AssetResolver.resolve_layer(category, id)])
		if texture != null:
			var declared := _png_size(AssetResolver.resolve_path(category, id))
			_check(Vector2i(texture.get_width(), texture.get_height()) == declared,
				"%s/%s 纹理尺寸 %d×%d" % [category, id, texture.get_width(), texture.get_height()])


func _check_bust_offset() -> void:
	var outfit := AssetResolver.canvas_bbox("04_chii_bust_rgba", "00_BU_motohuku_bust04")
	var part := AssetResolver.canvas_bbox("04_chii_bust_parts_rgba", "bust04_f01")
	var offset := AssetResolver.bust_part_offset("00_BU_motohuku_bust04", "bust04_f01")
	_check(outfit.position == Vector2i(67, 17) and part.position == Vector2i(104, 52),
		"canvas_bbox 解析（outfit %s / part %s）" % [str(outfit.position), str(part.position)])
	_check(offset == Vector2i(148, 140), "表情差分偏移 dx 148 dy 140（实际 %s）" % str(offset))


func _check_stage_layout() -> void:
	var stage_script := load("res://asset_stage.gd") as Script
	var stage := stage_script.new() as Control
	stage.size = Vector2(1920, 1080)
	add_child(stage)
	await get_tree().process_frame

	_check(stage.show_asset("01_bg", "BG_motoheya_m"), "舞台加载 01_bg/BG_motoheya_m")
	var computed: Dictionary = stage.layout()
	var rect: Rect2 = computed["texture_rect"]
	_check(is_equal_approx(rect.size.x, 1440.0) and is_equal_approx(rect.size.y, 1080.0),
		"1920×1080 舞台等比到 1440×1080（实际 %s）" % str(rect.size))
	_check(is_equal_approx(rect.position.x, 240.0), "4:3 背景水平居中 x=240（实际 %d）" % int(rect.position.x))

	stage.size = Vector2(2400, 1080)
	await get_tree().process_frame
	rect = stage.layout()["texture_rect"]
	_check(is_equal_approx(rect.position.x, 480.0) and is_equal_approx(rect.size.x, 1440.0),
		"2400 宽不写死舞台宽度，x=480（实际 %d，宽 %d）" % [int(rect.position.x), int(rect.size.x)])

	stage.size = Vector2(1920, 1080)
	await get_tree().process_frame
	_check(stage.show_asset("02_cg", "092_grp77"), "舞台加载竖向长图 02_cg/092_grp77")
	_check(stage.layer == "hd", "092_grp77 使用 hd 高清图（实际 %s）" % stage.layer)
	computed = stage.layout()
	_check(computed["scrollable"] == true, "长图进入纵向滚动模式")
	_check(is_equal_approx(computed["scroll_max"], 1992.0), "长图滚动范围 1992（实际 %.1f）" % float(computed["scroll_max"]))
	_check(is_equal_approx(computed["texture_rect"].size.x, 1920.0), "长图按宽度铺满 1920（实际 %d）" % int(computed["texture_rect"].size.x))

	stage.set_scroll_ratio(0.5)
	await get_tree().process_frame
	rect = stage.layout()["texture_rect"]
	_check(is_equal_approx(rect.position.y, -996.0), "滚动到 50%% 时 y=-996（实际 %d）" % int(rect.position.y))
	stage.queue_free()
	await get_tree().process_frame


func _check_safety_and_stats() -> void:
	_check(AssetResolver.resolve_path("01_bg", "../manifest") == "", "拒绝 id 路径穿越")
	_check(AssetResolver.resolve_path("..", "BG_motoheya_m") == "", "拒绝 category 路径穿越")
	var stats: Dictionary = AssetResolver.stats()
	_check(stats["hd"] == EXPECTED_HD, "可解析 hd 层 = 291（实际 %d）" % int(stats["hd"]))
	_check(stats["base"] == EXPECTED_BASE, "可解析 base 层 = 1634（实际 %d）" % int(stats["base"]))


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("[check] PASS ", label)
	else:
		_failures += 1
		printerr("[check] FAIL ", label)


func _collect_pngs(root: String, relative := "") -> PackedStringArray:
	var result := PackedStringArray()
	var directory := root if relative.is_empty() else root.path_join(relative)
	var dir := DirAccess.open(directory)
	if dir == null:
		return result
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if dir.current_is_dir():
			if name != "." and name != "..":
				result.append_array(_collect_pngs(root, name if relative.is_empty() else relative.path_join(name)))
		elif name.ends_with(".png"):
			result.append(name if relative.is_empty() else relative.path_join(name))
		name = dir.get_next()
	dir.list_dir_end()
	return result


func _unique_bytes(files: PackedStringArray, root: String) -> int:
	var unique := {}
	for rel: String in files:
		var data := FileAccess.get_file_as_bytes(root.path_join(rel))
		if not data.is_empty():
			unique[data.hex_encode()] = true
	return unique.size()


func _png_size(path: String) -> Vector2i:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 24:
		return Vector2i.ZERO
	var header := file.get_buffer(24)
	file.close()
	var signature := PackedByteArray([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
	if header.slice(0, 8) != signature:
		return Vector2i.ZERO
	# PNG 的 IHDR 是大端；PackedByteArray.decode_u32 是小端，不能直接用。
	var width := (int(header[16]) << 24) | (int(header[17]) << 16) | (int(header[18]) << 8) | int(header[19])
	var height := (int(header[20]) << 24) | (int(header[21]) << 16) | (int(header[22]) << 8) | int(header[23])
	return Vector2i(width, height)
