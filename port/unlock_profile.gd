extends Node
## 跨周目的结局/CG 解锁记录。旧档里的 endings/gallery 只在首次启动时合并一次；
## 新建记录只清当前 progress，不会清这里。文件独立于 SaveSystem 的四个槽位。

const PROFILE_PATH := "user://ending_profile.json"
const FORMAT_VERSION := 1

var endings := PackedStringArray()
var gallery := PackedStringArray()


func _ready() -> void:
	if not load_profile():
		migrate_from_saves()


func has_ending(id: String) -> bool:
	return not id.is_empty() and endings.has(id)


func has_gallery(id: String) -> bool:
	return not id.is_empty() and gallery.has(id)


## 返回是否真的新增；写盘失败时保留内存记录，下一次启动仍会重试合并。
func unlock_ending(id: String) -> bool:
	if id.is_empty() or endings.has(id):
		return false
	endings.append(id)
	_save_if_changed()
	return true


func unlock_gallery(id: String) -> bool:
	if id.is_empty() or gallery.has(id):
		return false
	gallery.append(id)
	_save_if_changed()
	return true


func merge_ending_ids(ids: PackedStringArray) -> bool:
	var changed := false
	for id in ids:
		if not id.is_empty() and not endings.has(id):
			endings.append(id)
			changed = true
	if changed:
		_save_if_changed()
	return changed


func merge_gallery_ids(ids: PackedStringArray) -> bool:
	var changed := false
	for id in ids:
		if not id.is_empty() and not gallery.has(id):
			gallery.append(id)
			changed = true
	if changed:
		_save_if_changed()
	return changed


## 载入旧槽位时把其中的历史解锁并入全局记录；盘上的旧档不改写。
func merge_progress(progress: Dictionary) -> bool:
	var changed := merge_ending_ids(_ids(progress.get("endings", [])))
	changed = merge_gallery_ids(_ids(progress.get("gallery", []))) or changed
	return changed


## 首次启动（还没有全局档）时扫描自动档和三个手动档。
func migrate_from_saves() -> void:
	var changed := false
	for slot in range(SaveSystem.MANUAL_SLOT_COUNT + 1):
		var progress: Variant = SaveSystem.read_slot(slot, true)
		if progress is Dictionary:
			changed = merge_progress(progress as Dictionary) or changed
	# 即使没有旧档也落一个空档，避免每次启动重复扫描。
	if changed:
		_save_if_changed()
	else:
		save_profile()


func load_profile() -> bool:
	endings = PackedStringArray()
	gallery = PackedStringArray()
	if not FileAccess.file_exists(PROFILE_PATH):
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PROFILE_PATH))
	if not data is Dictionary or int((data as Dictionary).get("version", 0)) != FORMAT_VERSION:
		return false
	endings = _unique_ids((data as Dictionary).get("endings", []))
	gallery = _unique_ids((data as Dictionary).get("gallery", []))
	return true


func save_profile() -> Error:
	var data := {
		"version": FORMAT_VERSION,
		"endings": _array_of(endings),
		"gallery": _array_of(gallery),
	}
	var pending := PROFILE_PATH + ".tmp"
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data))
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		DirAccess.remove_absolute(pending)
		return error
	var backup := PROFILE_PATH + ".bak"
	if FileAccess.file_exists(PROFILE_PATH):
		DirAccess.remove_absolute(backup)
		error = DirAccess.rename_absolute(PROFILE_PATH, backup)
		if error != OK:
			DirAccess.remove_absolute(pending)
			return error
	error = DirAccess.rename_absolute(pending, PROFILE_PATH)
	if error != OK:
		DirAccess.remove_absolute(pending)
		if FileAccess.file_exists(backup) and not FileAccess.file_exists(PROFILE_PATH):
			DirAccess.rename_absolute(backup, PROFILE_PATH)
		return error
	if FileAccess.file_exists(backup):
		DirAccess.remove_absolute(backup)
	return OK


## 测试用：清空内存和磁盘全局档，不会改任何槽位。
func reset() -> void:
	endings = PackedStringArray()
	gallery = PackedStringArray()
	for path in [PROFILE_PATH, PROFILE_PATH + ".tmp", PROFILE_PATH + ".bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _save_if_changed() -> void:
	var error := save_profile()
	if error != OK:
		push_warning("[profile] 保存结局/CG 全局档失败：%s" % error_string(error))


func _unique_ids(value: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	if value is PackedStringArray:
		for id: Variant in value:
			var text := str(id)
			if not text.is_empty() and not out.has(text):
				out.append(text)
	elif value is Array:
		for id: Variant in value:
			var text := str(id)
			if not text.is_empty() and not out.has(text):
				out.append(text)
	return out


func _ids(value: Variant) -> PackedStringArray:
	return _unique_ids(value)


func _array_of(ids: PackedStringArray) -> Array:
	var out: Array = []
	for id in ids:
		out.append(id)
	return out
