extends Node
## 异常存档恢复：主槽可解码但字段损坏、主槽截断时，read_slot 必须回退 .bak。

var _checks := 0
var _failures := 0


func _ready() -> void:
	await _run()
	print("[save-recovery] checks=%d failures=%d" % [_checks, _failures])
	if _failures == 0:
		print("SAVE_RECOVERY_CHECKS_OK")
	else:
		print("SAVE_RECOVERY_CHECKS_FAILED")
	get_tree().quit(0 if _failures == 0 else 1)


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if ok:
		print("[save-recovery] PASS ", message)
	else:
		_failures += 1
		printerr("[save-recovery] FAIL: ", message)


func _run() -> void:
	_check(GameState.create_session("恢复测试") == OK, "建立测试记录")
	GameState.set_day(2, 1)
	_check(GameState.checkpoint_position() == OK, "写入自动档")
	_check(GameState.save_manual(1) == OK, "写入手动槽 1")
	var primary := "user://saves/slot_1.save"
	var backup := primary + ".bak"
	_check(FileAccess.file_exists(primary), "手动槽文件存在")
	DirAccess.copy_absolute(
		ProjectSettings.globalize_path(primary), ProjectSettings.globalize_path(backup))

	# 主槽仍能解码，但 version=99 会让 _is_valid 失败；应回退备份。
	var broken: Dictionary = GameState.snapshot()
	broken["version"] = 99
	var file := FileAccess.open(primary, FileAccess.WRITE)
	_check(file != null, "可写入损坏主槽")
	if file != null:
		file.store_var(broken)
		file.close()
	var recovered := GameState.read_slot(1)
	_check(int(recovered.get("day", 0)) == 2 and int(recovered.get("period", -1)) == 1,
		"损坏主槽从 .bak 恢复日程")
	_check(GameState.last_recovery.contains("备份槽恢复"), "记录备份恢复来源")
	_check((recovered.get("clothing", PackedStringArray()) as PackedStringArray).is_empty(),
		"恢复内容来自备份而不是损坏主槽")
	_check(GameState.restore_slot(1) == OK, "标题继续路径可恢复备份槽")
	_check(GameState.schedule() == {"day": 2, "period": 1}, "恢复后内存日程为第 2 天下午")

	# 主槽截断到无法解码，也应回退备份。
	var trunc := FileAccess.open(primary, FileAccess.WRITE)
	if trunc != null:
		trunc.store_32(4)
		trunc.store_32(0)
		trunc.close()
	var recovered_trunc := GameState.read_slot(1)
	_check(int(recovered_trunc.get("day", 0)) == 2, "截断主槽从 .bak 恢复")
	_check(GameState.last_recovery.contains("备份槽恢复"), "截断恢复也记录来源")
