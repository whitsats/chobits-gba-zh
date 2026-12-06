extends Node
## 视觉资产解析：优先 res://assets/hd/，缺失时回退 res://assets/base/。
## 元数据来自 res://assets/manifest.json（1,636 项，含 target_hd_size / canvas_bbox / exact_duplicate_of）。
## base/ 已按 pixel_sha1 展开 manifest 的 310 个去重条目，因此这里按 <category>/<id>.png 直接查找即可。

const HD_ROOT := "res://assets/hd"
const BASE_ROOT := "res://assets/base"
const MANIFEST_PATH := "res://assets/manifest.json"
## APK 与贴图分离（同父项目 port 的「壳 + 离线资源包」）：贴图全部在独立 PCK 里。
const PACK_FILE := "chobits_assets.pck"
const SETTINGS_PATH := "user://asset_preferences.cfg"
const BUST_OUTFIT_CATEGORY := "04_chii_bust_rgba"
const BUST_PART_CATEGORY := "04_chii_bust_parts_rgba"
## base/hd 都是原图 4× 图层，canvas_bbox 是 1× 画布坐标。
const ART_SCALE := 4

var prefer_hd := true

var _entries: Dictionary = {}
var _by_id: Dictionary = {}
var _manifest_state := "未加载"

static var _pack_state := ""


func _ready() -> void:
	mount_asset_pack()
	_load_manifest()
	print("[assets] manifest ", _manifest_state)
	_load_preference()


## 挂载结果，供启动日志与界面诊断使用。
func pack_state() -> String:
	if _pack_state.is_empty():
		mount_asset_pack()
	return _pack_state


## 幂等：工程目录/APK 内已有贴图时不动；否则依次尝试各处的 chobits_assets.pck。
## Android 外部私有目录可用 `adb push <pck> /sdcard/Android/data/<包名>/files/` 直推。
static func mount_asset_pack() -> String:
	if not _pack_state.is_empty():
		return _pack_state
	if ResourceLoader.exists(HD_ROOT.path_join("01_bg/BG_motoheya_m.png"), "Texture2D"):
		_pack_state = "内置贴图"
		return _pack_state
	var candidates := PackedStringArray([
		"res://" + PACK_FILE,
		"user://" + PACK_FILE,
		OS.get_executable_path().get_base_dir().path_join(PACK_FILE),
	])
	if OS.has_feature("android"):
		# 内部目录为 <包名>/files。用当前包名定位外部资源，QA 与正式包各自读取。
		var package_name := OS.get_user_data_dir().get_base_dir().get_file()
		candidates.append("/sdcard/Android/data/%s/files/%s" % [package_name, PACK_FILE])
		candidates.append("/sdcard/" + PACK_FILE)
		candidates.append("/sdcard/Download/" + PACK_FILE)
	for path in candidates:
		if not FileAccess.file_exists(path):
			continue
		if ProjectSettings.load_resource_pack(path, false):
			_pack_state = "已挂载 " + path
			break
		_pack_state = "挂载失败 " + path
		break
	if not _pack_state.begins_with("已挂载"):
		if _pack_state.is_empty():
			_pack_state = "未找到 " + PACK_FILE
		printerr("[assets] ", _pack_state)
	else:
		print("[assets] ", _pack_state)
	return _pack_state


func save_preference(use_hd: bool) -> Error:
	var settings := ConfigFile.new()
	settings.set_value("graphics", "prefer_hd", use_hd)
	var result := settings.save(SETTINGS_PATH)
	if result == OK:
		prefer_hd = use_hd
	return result


func manifest_state() -> String:
	return _manifest_state


func asset_count() -> int:
	return _entries.size()


func has_asset(category: String, id: String) -> bool:
	return _entries.has(_key(category, id))


func entry(category: String, id: String) -> Dictionary:
	var value: Variant = _entries.get(_key(category, id))
	return value if value is Dictionary else {}


func list_ids(category: String) -> PackedStringArray:
	var ids := PackedStringArray()
	for value: Dictionary in _entries.values():
		if str(value.get("category", "")) == category:
			ids.append(str(value.get("id", "")))
	ids.sort()
	return ids


func pixel_sha1(category: String, id: String) -> String:
	return str(entry(category, id).get("pixel_sha1", ""))


## 沿 exact_duplicate_of 找到主条目的 "category/id"；无重复时返回自身，未知资产返回空串。
func canonical_key(category: String, id: String) -> String:
	var key := _key(category, id)
	var value := entry(category, id)
	if value.is_empty():
		return ""
	var seen := {}
	# manifest 当前只有一层，留出余量防止后续出现链式重复。
	for _hop in 8:
		var target := _duplicate_target(value)
		if target.is_empty():
			return key
		if seen.has(key):
			return ""
		seen[key] = true
		key = str(_by_id.get(target, ""))
		if key.is_empty():
			return ""
		var next: Variant = _entries.get(key)
		if not next is Dictionary:
			return ""
		value = next
	return ""


func target_size(category: String, id: String) -> Vector2i:
	var raw: Variant = entry(category, id).get("target_hd_size")
	if raw is Array and raw.size() == 2:
		return Vector2i(int(raw[0]), int(raw[1]))
	return Vector2i.ZERO


## canvas_bbox 在 manifest 中存为 [x0, y0, x1, y1]（1× 画布坐标）。
func canvas_bbox(category: String, id: String) -> Rect2i:
	var raw: Variant = entry(category, id).get("canvas_bbox")
	if raw is Array and raw.size() == 4:
		var x0 := int(raw[0])
		var y0 := int(raw[1])
		return Rect2i(x0, y0, int(raw[2]) - x0, int(raw[3]) - y0)
	return Rect2i()


## 小唧站姿表情叠加：dx = (part.canvas_bbox[0] - outfit.canvas_bbox[0]) * 4，dy 同理。
func bust_part_offset(outfit_id: String, part_id: String) -> Vector2i:
	var outfit := canvas_bbox(BUST_OUTFIT_CATEGORY, outfit_id)
	var part := canvas_bbox(BUST_PART_CATEGORY, part_id)
	if outfit.size == Vector2i.ZERO or part.size == Vector2i.ZERO:
		return Vector2i.ZERO
	return (part.position - outfit.position) * ART_SCALE


## use_cache=false 供大图翻页浏览：CG 原图单张可达 2048×2304，默认缓存会逐张累积。
func load_texture(category: String, id: String, use_cache := true) -> Texture2D:
	var path := resolve_path(category, id)
	if path.is_empty():
		return null
	var mode := ResourceLoader.CACHE_MODE_REUSE if use_cache else ResourceLoader.CACHE_MODE_IGNORE
	return ResourceLoader.load(path, "Texture2D", mode) as Texture2D


## 返回 "hd" / "base" / ""，用于界面标注当前贴图来源。
func resolve_layer(category: String, id: String) -> String:
	var path := resolve_path(category, id)
	if path.is_empty():
		return ""
	return "hd" if path.begins_with(HD_ROOT) else "base"


func resolve_path(category: String, id: String, force_base := false) -> String:
	if not _is_segment(category) or not _is_segment(id):
		return ""
	var relative_path := category.path_join(id + ".png")
	if prefer_hd and not force_base:
		var hd_path := HD_ROOT.path_join(relative_path)
		if ResourceLoader.exists(hd_path, "Texture2D"):
			return hd_path
	var base_path := BASE_ROOT.path_join(relative_path)
	return base_path if ResourceLoader.exists(base_path, "Texture2D") else ""


func stats() -> Dictionary:
	var hd_count := 0
	var base_count := 0
	for value: Dictionary in _entries.values():
		var relative_path := str(value.get("category", "")).path_join(str(value.get("id", "")) + ".png")
		if ResourceLoader.exists(HD_ROOT.path_join(relative_path), "Texture2D"):
			hd_count += 1
		if ResourceLoader.exists(BASE_ROOT.path_join(relative_path), "Texture2D"):
			base_count += 1
	return {"entries": _entries.size(), "hd": hd_count, "base": base_count}


func _load_manifest() -> void:
	_entries.clear()
	_by_id.clear()
	var text := FileAccess.get_file_as_string(MANIFEST_PATH)
	if text.is_empty():
		_manifest_state = "缺失 " + MANIFEST_PATH
		push_error("AssetResolver: 无法读取 " + MANIFEST_PATH)
		return
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		_manifest_state = "manifest 格式错误"
		push_error("AssetResolver: manifest 不是 JSON 对象")
		return
	var assets: Variant = parsed.get("assets")
	if not assets is Array:
		_manifest_state = "manifest 缺少 assets"
		push_error("AssetResolver: manifest 缺少 assets 数组")
		return
	for raw: Variant in assets:
		if not raw is Dictionary:
			continue
		var category := str(raw.get("category", ""))
		var id := str(raw.get("id", ""))
		if not _is_segment(category) or not _is_segment(id):
			continue
		var key := _key(category, id)
		_entries[key] = raw
		_by_id[id] = key
	_manifest_state = "%d 项" % _entries.size()


func _load_preference() -> void:
	var settings := ConfigFile.new()
	if settings.load(SETTINGS_PATH) == OK:
		var saved_preference: Variant = settings.get_value("graphics", "prefer_hd", true)
		if saved_preference is bool:
			prefer_hd = saved_preference


## JSON 里的 exact_duplicate_of 是 null 或字符串；str(null) 会得到 "<null>"，必须先判空。
static func _duplicate_target(value: Dictionary) -> String:
	var target: Variant = value.get("exact_duplicate_of")
	return "" if target == null else str(target)


static func _key(category: String, id: String) -> String:
	return category + "/" + id


static func _is_segment(value: String) -> bool:
	return not value.is_empty() and value.is_valid_filename() and value != "." and value != ".."
