extends Node

const AUTO_SLOT := 0
const MANUAL_SLOT_COUNT := 3
const SAVE_DIRECTORY := "user://saves/"

var _slot_lock := Mutex.new()


func write_slot(slot: int, snapshot: Dictionary) -> Error:
	if slot < AUTO_SLOT or slot > MANUAL_SLOT_COUNT:
		return ERR_INVALID_PARAMETER
	_slot_lock.lock()
	var result := _write_snapshot(_slot_path(slot), snapshot)
	_slot_lock.unlock()
	return result


func has_slot(slot: int) -> bool:
	if slot < AUTO_SLOT or slot > MANUAL_SLOT_COUNT:
		return false
	var path := _slot_path(slot)
	_slot_lock.lock()
	var present := FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")
	_slot_lock.unlock()
	return present


func slot_modified_at(slot: int, recovered := false) -> int:
	if slot < AUTO_SLOT or slot > MANUAL_SLOT_COUNT:
		return 0
	var path := _slot_path(slot) + (".bak" if recovered else "")
	_slot_lock.lock()
	var modified_at := FileAccess.get_modified_time(path)
	_slot_lock.unlock()
	return modified_at


## Returns null for an empty, unreadable or invalid slot.
## allow_backup=false lets the caller distinguish a damaged primary from a healthy .bak.
func read_slot(slot: int, allow_backup := true) -> Variant:
	if slot < AUTO_SLOT or slot > MANUAL_SLOT_COUNT:
		return null
	var path := _slot_path(slot)
	_slot_lock.lock()
	var value: Variant = _read_snapshot(path)
	if value == null and allow_backup:
		value = _read_snapshot(path + ".bak")
	_slot_lock.unlock()
	return value


## Read only the .bak, even when the primary is present but semantically invalid.
func read_backup(slot: int) -> Variant:
	if slot < AUTO_SLOT or slot > MANUAL_SLOT_COUNT:
		return null
	var path := _slot_path(slot) + ".bak"
	_slot_lock.lock()
	var value: Variant = _read_snapshot(path)
	_slot_lock.unlock()
	return value


func _read_snapshot(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 4:
		return null
	if file.get_32() != file.get_length() - 4:
		return null
	file.seek(0)
	var value: Variant = file.get_var()
	return value if value is Dictionary and file.get_position() == file.get_length() else null


func _slot_path(slot: int) -> String:
	var filename := "auto.save" if slot == AUTO_SLOT else "slot_%d.save" % slot
	return SAVE_DIRECTORY.path_join(filename)


func _write_snapshot(path: String, snapshot: Dictionary) -> Error:
	var error := DirAccess.make_dir_recursive_absolute(SAVE_DIRECTORY)
	if error != OK:
		return error
	var pending := path + ".tmp"
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	if file.store_var(snapshot):
		file.flush()
		error = file.get_error()
	else:
		error = ERR_FILE_CANT_WRITE
	file.close()
	if error == OK:
		error = _commit_snapshot(pending, path)
	if error != OK:
		DirAccess.remove_absolute(pending)
	return error


func _commit_snapshot(pending: String, path: String) -> Error:
	# Some platforms delete an existing destination before completing the rename.
	var backup := path + ".bak"
	if FileAccess.file_exists(path):
		var backup_error := DirAccess.rename_absolute(path, backup)
		if backup_error != OK:
			return backup_error
	var error := DirAccess.rename_absolute(pending, path)
	if error == OK and FileAccess.file_exists(backup):
		DirAccess.remove_absolute(backup)
	return error
