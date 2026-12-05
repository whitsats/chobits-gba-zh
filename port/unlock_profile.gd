extends Node
## 跨周目的结局/CG 解锁记录。旧档里的 endings/gallery 只在首次启动时合并一次；
## 新建记录只清当前 progress，不会清这里。文件独立于 SaveSystem 的四个槽位。

const PROFILE_PATH := "user://ending_profile.json"
const FORMAT_VERSION := 1

var endings := PackedStringArray()
var gallery := PackedStringArray()
## 仅测试/诊断：成功落盘次数；迁移应恰好增加 1。
var save_count := 0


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


func merge_ending_ids(ids: PackedStringArray, persist := true) -> bool:
	var changed := false
	for id in ids:
		if not id.is_empty() and not endings.has(id):
			endings.append(id)
			changed = true
	if changed and persist:
		_save_if_changed()
	return changed


func merge_gallery_ids(ids: PackedStringArray, persist := true) -> bool:
	var changed := false
	for id in ids:
		if not id.is_empty() and not gallery.has(id):
			gallery.append(id)
			changed = true
	if changed and persist:
		_save_if_changed()
	return changed


## 载入旧槽位时把其中的历史解锁并入全局记录；盘上的旧档不改写。
## scan_saves() 会在所有槽位读完后才调用 save_profile()，persist=false 防止中间落盘。
func merge_progress(progress: Dictionary, persist := true) -> bool:
	var changed := merge_ending_ids(_ids(progress.get("endings", [])), persist)
	changed = merge_gallery_ids(_ids(progress.get("gallery", [])), persist) or changed
	return changed


## 只扫描并合并到内存，不写盘；供迁移测试和 migrate_from_saves() 使用。
func scan_saves() -> bool:
	var changed := false
	for slot in range(SaveSystem.MANUAL_SLOT_COUNT + 1):
		var progress := _read_slot_for_migration(slot)
		if not progress.is_empty():
			changed = merge_progress(progress, false) or changed
	return changed


## 首次启动（还没有全局档）时扫描全部槽位，全部读完才写一次全局档。
## 扫描中途退出不会留下半成品；下次启动会从头重扫。
func migrate_from_saves() -> Error:
	scan_saves()
	var error := save_profile()
	if error != OK:
		push_warning("[profile] 迁移写盘失败：%s" % error_string(error))
	return error


## 迁移时优先读主档；主档存在但结构损坏则显式读 .bak，而不是把它当空档。
func _read_slot_for_migration(slot: int) -> Dictionary:
	var primary: Variant = SaveSystem.read_slot(slot, false)
	if _is_migration_progress(primary):
		return primary as Dictionary
	var backup: Variant = SaveSystem.read_backup(slot)
	if _is_migration_progress(backup):
		return backup as Dictionary
	return {}


func _is_migration_progress(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	var progress := value as Dictionary
	var version: Variant = progress.get("version")
	if not version is int or int(version) < 1 or int(version) > 2:
		return false
	var name: Variant = progress.get("player_name")
	if not name is String or str(name).strip_edges().is_empty():
		return false
	if not progress.get("day") is int:
		return false
	for key in ["endings", "gallery"]:
		if progress.has(key) and not progress[key] is PackedStringArray \
				and not progress[key] is Array:
			return false
	return true


func load_profile() -> bool:
	endings = PackedStringArray()
	gallery = PackedStringArray()
	var data := _read_profile_file(PROFILE_PATH)
	if data.is_empty():
		# 原子写中断可能停在“旧档已移成 .bak、新档尚未 rename”之间。
		data = _read_profile_file(PROFILE_PATH + ".bak")
	if data.is_empty():
		return false
	endings = _unique_ids(data.get("endings", []))
	gallery = _unique_ids(data.get("gallery", []))
	return true


func _read_profile_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or int((data as Dictionary).get("version", 0)) != FORMAT_VERSION:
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
	save_count += 1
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
