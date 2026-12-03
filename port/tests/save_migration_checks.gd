extends Node
## 无头存档迁移检查：旧对白档、旧地图档、节点插入、未来版本与失效节点 ID。
##   Godot_v4.7.2-stable_win64_console.exe --headless --path port res://tests/save_migration_checks.tscn

const AUTO_SLOT := 0

var _checks := 0
var _failures := 0


func _ready() -> void:
	await _run()
	print("[save-migration] checks=%d failures=%d" % [_checks, _failures])
	if _failures == 0:
		print("SAVE_MIGRATION_CHECKS_OK")
	else:
		print("SAVE_MIGRATION_CHECKS_FAILED")
	get_tree().quit(0 if _failures == 0 else 1)


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if ok:
		print("[save-migration] PASS ", message)
	else:
		_failures += 1
		printerr("[save-migration] FAIL: ", message)


func _legacy(state: Node) -> Dictionary:
	var legacy: Dictionary = state.snapshot().duplicate(true)
	legacy["version"] = 1
	legacy.erase("content_version")
	legacy.erase("node_id")
	return legacy


func _raw_auto() -> Dictionary:
	var raw: Variant = SaveSystem.read_slot(AUTO_SLOT)
	return raw if raw is Dictionary else {}


func _run() -> void:
	_check(SceneData.content_version == 1, "内容版本为 1")
	_check(not SceneData.legacy_node_ids.is_empty(), "已加载 v1 冻结节点映射")
	_check(GameState.create_session("迁移测试") == OK, "建立测试记录")
	var nodes: Array = SceneData.scene("prologue").get("nodes", [])
	_check(nodes.size() > 10, "序章节点表可读")
	if nodes.size() <= 10:
		return
	var index := 5
	var expected_id := SceneData.node_id_at("prologue", index)
	_check(not expected_id.is_empty(), "序章第 %d 节点有稳定 ID" % index)
	_check(SceneData.legacy_node_id_at("prologue", index) == expected_id, "冻结映射与当前 v1 节点 ID 一致")

	# 新档：位置、格式版本与内容版本一起落盘。
	GameState.set_position("prologue", index)
	_check(GameState.checkpoint_position() == OK, "写入新格式自动档")
	var raw := _raw_auto()
	_check(int(raw.get("version", 0)) == 2, "自动档格式版本为 2")
	_check(int(raw.get("content_version", 0)) == 1, "自动档内容版本为 1")
	_check(str(raw.get("node_id", "")) == expected_id, "自动档写入稳定节点 ID")

	# 旧对白档：无 content_version/node_id，恢复后补 ID。
	var legacy := _legacy(GameState)
	legacy["scene_id"] = "prologue"
	legacy["node_index"] = index
	_check(SaveSystem.write_slot(1, legacy) == OK, "写入旧对白档")
	GameState.set_position("prologue", 0)
	_check(GameState.restore_slot(1) == OK, "恢复旧对白档")
	var restored := GameState.position()
	_check(str(restored.get("node_id", "")) == expected_id, "旧对白档迁移出稳定节点 ID")
	_check(int(restored.get("node", -1)) == index, "旧对白档迁移后下标不变")
	_check(int(GameState.snapshot().get("version", 0)) == 2, "恢复后内存存档升级为格式 2")
	GameState.checkpoint_position()
	_check(str(_raw_auto().get("node_id", "")) == expected_id, "迁移结果写回自动档")

	# 在场景最前插入一个节点，模拟后续内容更新：旧档仍应指向原台词。
	var live_nodes: Array = SceneData.scenes["prologue"]["nodes"]
	live_nodes.insert(0, {"id": "say:TEST_INSERT", "type": "say", "speaker": "", "line": "AOCJ:TEST_INSERT"})
	SceneData._index_node_ids()
	_check(SceneData.resolve_node("prologue", expected_id, index) == index + 1, "插入节点后按稳定 ID 解析到新下标")
	_check(GameState.restore_slot(1) == OK, "插入节点后恢复旧对白档")
	_check(int(GameState.position().get("node", -1)) == index + 1, "旧档按冻结映射迁移到插入后的位置")

	# 新格式档直接按 node_id 解析，同样跟随插入。
	var current := GameState.snapshot().duplicate(true)
	current["scene_id"] = "prologue"
	current["node_id"] = expected_id
	current["node_index"] = index
	_check(SaveSystem.write_slot(2, current) == OK, "写入带节点 ID 的新格式档")
	_check(GameState.restore_slot(2) == OK, "恢复带节点 ID 的新格式档")
	_check(int(GameState.position().get("node", -1)) == index + 1, "新格式档按 ID 跟随插入后的节点")
	live_nodes.remove_at(0)
	SceneData._index_node_ids()

	# 旧地图档：没有节点 ID，恢复后仍停在地图。
	var map_legacy := _legacy(GameState)
	map_legacy["scene_id"] = "day1_map"
	map_legacy["node_index"] = 0
	_check(SaveSystem.write_slot(2, map_legacy) == OK, "写入旧地图档")
	_check(GameState.restore_slot(2) == OK, "恢复旧地图档")
	_check(str(GameState.position().get("scene", "")) == "day1_map", "旧地图档恢复地图场景")
	_check(str(GameState.position().get("node_id", "x")).is_empty(), "地图档没有节点 ID")

	# 未知未来版本：拒绝读入，保留当前进度。
	var keep := GameState.snapshot().duplicate(true)
	var future := keep.duplicate(true)
	future["version"] = 99
	_check(SaveSystem.write_slot(3, future) == OK, "写入未来版本档")
	_check(GameState.restore_slot(3) == ERR_INVALID_DATA, "未来版本档被拒绝")
	_check(GameState.snapshot() == keep, "拒绝未来版本后当前进度不变")

	# 失效节点 ID：报告并回退到保存时的数组下标。
	var dangling := keep.duplicate(true)
	dangling["scene_id"] = "prologue"
	dangling["node_index"] = index
	dangling["node_id"] = "say:DOES_NOT_EXIST"
	_check(SaveSystem.write_slot(3, dangling) == OK, "写入失效节点 ID 档")
	_check(GameState.restore_slot(3) == OK, "失效节点 ID 档仍可恢复")
	_check(int(GameState.position().get("node", -1)) == index, "失效节点 ID 回退到保存下标")
	_check(str(GameState.position().get("node_id", "")) == expected_id, "失效节点 ID 被回填为当前节点 ID")
