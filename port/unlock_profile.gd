extends Node
## 跨周目的结局/CG 解锁记录。启动时合并仍有效的槽位，补回中断前已写入槽位的新解锁。

const PROFILE_PATH := "user://ending_profile.json"
const FORMAT_VERSION := 1

var endings := PackedStringArray()
var gallery := PackedStringArray()
var _dirty := false
## 仅测试/诊断：成功落盘次数；迁移应恰好增加 1。
var save_count := 0


func _ready() -> void:
	recover_from_saves()


func has_ending(id: String) -> bool:
	return not id.is_empty() and endings.has(id)


func has_gallery(id: String) -> bool:
	return not id.is_empty() and gallery.has(id)


func merge_progress(progress: Dictionary) -> bool:
	var changed := false
	for id in _unique_ids(progress.get("endings", [])):
		if not endings.has(id):
			endings.append(id)
			changed = true
	for id in _unique_ids(progress.get("gallery", [])):
		if not gallery.has(id):
			gallery.append(id)
			changed = true
	_dirty = _dirty or changed
	return changed


## 只扫描并合并到内存，不写盘；供迁移测试和 migrate_from_saves() 使用。
func scan_saves() -> bool:
	var changed := false
	for slot in range(SaveSystem.MANUAL_SLOT_COUNT + 1):
		var progress := GameState.read_slot(slot, false)
		if not progress.is_empty():
			changed = merge_progress(progress) or changed
	return changed


func recover_from_saves() -> Error:
	load_profile()
	scan_saves()
	return flush_pending()


## 全部槽位读完后才尝试写盘。
func migrate_from_saves() -> Error:
	scan_saves()
	_dirty = true
	return flush_pending()


func load_profile() -> bool:
	endings = PackedStringArray()
	gallery = PackedStringArray()
	_dirty = false
	var data := _read_profile_file(PROFILE_PATH)
	if data.is_empty():
		# 原子写中断可能停在“旧档已移成 .bak、新档尚未 rename”之间。
		data = _read_profile_file(PROFILE_PATH + ".bak")
		_dirty = not data.is_empty()
	if data.is_empty():
		return false
	endings = _unique_ids(data.get("endings", []))
	gallery = _unique_ids(data.get("gallery", []))
	return true


func _read_profile_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or (data as Dictionary).get("version") != FORMAT_VERSION:
		return {}
	for key in ["endings", "gallery"]:
		var ids: Variant = data.get(key)
		if not ids is Array:
			return {}
		for id: Variant in ids:
			if not id is String or id.is_empty():
				return {}
	return data as Dictionary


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
		if _read_profile_file(PROFILE_PATH).is_empty() and not _read_profile_file(backup).is_empty():
			# 从备份恢复后，保留有效备份直到新主档提交成功。
			error = DirAccess.remove_absolute(PROFILE_PATH)
		else:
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
	_dirty = false
	save_count += 1
	return OK


## 测试用：清空内存和磁盘全局档，不会改任何槽位。
func reset() -> void:
	endings = PackedStringArray()
	gallery = PackedStringArray()
	_dirty = false
	for path in [PROFILE_PATH, PROFILE_PATH + ".tmp", PROFILE_PATH + ".bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func flush_pending() -> Error:
	if not _dirty:
		return OK
	var error := save_profile()
	if error != OK:
		push_warning("[profile] 保存结局/CG 全局档失败：%s" % error_string(error))
	return error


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


func _array_of(ids: PackedStringArray) -> Array:
	var out: Array = []
	for id in ids:
		out.append(id)
	return out
