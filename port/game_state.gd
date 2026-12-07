extends Node

const FORMAT_VERSION := 2
const LEGACY_FORMAT_VERSION := 1
const LAST_DAY := 14
const LAST_DAY_FLOW := "vm_day14_flow"

var PERIODS: Array[String] = ["上午", "下午", "晚上"]

var _progress: Dictionary = {}
var _requested_scene := ""
## 最近一次读取是否从 .bak 恢复；只给测试/诊断看，不写进存档。
var last_recovery := ""


func _ready() -> void:
	# 时段文案由 build_scenes.py 从 translation-extra.jsonl 派生并写入 scenes.json。
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/scenes.json"))
	if data is Dictionary:
		var ui: Variant = data.get("ui", {})
		if ui is Dictionary:
			var periods: Variant = ui.get("periods", [])
			if periods is Array and periods.size() == PERIODS.size():
				var loaded: Array[String] = []
				for period: Variant in periods:
					loaded.append(str(period))
				PERIODS = loaded


func request_scene(scene_id: String) -> void:
	_requested_scene = scene_id


func take_requested_scene() -> String:
	var scene_id := _requested_scene
	_requested_scene = ""
	return scene_id


func has_session() -> bool:
	return not _progress.is_empty()


func create_session(player_name: String) -> Error:
	var name := player_name.strip_edges()
	if name.is_empty():
		return ERR_INVALID_PARAMETER
	return checkpoint({
		"version": FORMAT_VERSION,
		"content_version": _content_version(),
		"player_name": name,
		"day": 1,
		"period": 0,
		"money": 0,
		"intelligence": 0,
		"affection": 0,
		"trust": 0,
		"exercise_score": -1,
		"clothing": PackedStringArray(),
		"equipped": "",
		"gallery": PackedStringArray(),
		"endings": PackedStringArray(),
		"flags": PackedStringArray(),
		"once": PackedStringArray(),
		"scene_id": "",
		"node_index": 0,
		"node_id": "",
		"flow": {},
	})


func snapshot() -> Dictionary:
	return _progress.duplicate(true)


func checkpoint(progress: Dictionary) -> Error:
	if not _is_valid(progress):
		return ERR_INVALID_DATA
	# 上次自动档可能是某个待落盘解锁的唯一磁盘副本。先补写，再覆盖该槽。
	var profile_error := UnlockProfile.flush_pending()
	if profile_error != OK:
		return profile_error
	var pending := progress.duplicate(true)
	# 格式与内容分别版本化：格式随存档结构升级，内容随 scenes.json 的节点表升级。
	pending["version"] = FORMAT_VERSION
	pending["content_version"] = _content_version()
	var result := SaveSystem.write_slot(SaveSystem.AUTO_SLOT, pending)
	if result != OK:
		return result
	_progress = pending
	UnlockProfile.merge_progress(pending)
	return UnlockProfile.flush_pending()


func save_manual(slot: int) -> Error:
	if slot == SaveSystem.AUTO_SLOT or not has_session():
		return ERR_INVALID_PARAMETER
	return SaveSystem.write_slot(slot, _progress)


func read_slot(slot: int, report_recovery := true) -> Dictionary:
	if report_recovery:
		last_recovery = ""
	var progress: Variant = SaveSystem.read_slot(slot, false)
	if progress is Dictionary and _is_valid(progress):
		var primary := _migrate(progress as Dictionary)
		if not primary.is_empty():
			return primary
	# 主槽能解码但字段损坏（例如写了一半 / 未来版本）时，尝试同目录 .bak。
	var backup: Variant = SaveSystem.read_backup(slot)
	if backup is Dictionary and _is_valid(backup):
		var recovered := _migrate(backup as Dictionary)
		if report_recovery and not recovered.is_empty():
			last_recovery = "备份槽恢复：slot %d" % slot
			print("[save] %s" % last_recovery)
		return recovered
	return {}


func restore_slot(slot: int, use_as_auto_save := false) -> Error:
	var progress := read_slot(slot)
	if progress.is_empty():
		return ERR_INVALID_DATA
	if use_as_auto_save and slot != SaveSystem.AUTO_SLOT:
		return checkpoint(progress)
	_progress = progress
	# 旧档可能早于全局档存在：载入时把它的历史解锁并进去。
	UnlockProfile.merge_progress(progress)
	# 只读载入不覆盖旧档。补写失败可继续读取，后续自动档写入仍会要求先补写。
	UnlockProfile.flush_pending()
	return OK


func position() -> Dictionary:
	return {
		"scene": str(_progress.get("scene_id", "")),
		"node": int(_progress.get("node_index", 0)),
		"node_id": str(_progress.get("node_id", "")),
	}


func flow_state() -> Dictionary:
	var value: Variant = _progress.get("flow", {})
	return value.duplicate(true) if value is Dictionary else {}


func has_flow_state() -> bool:
	return bool(flow_state().get("active", false))


func set_flow_state(state: Dictionary) -> void:
	if has_session():
		_progress["flow"] = state.duplicate(true)


func clear_flow_state() -> void:
	if has_session():
		_progress.erase("flow")


func set_position(scene_id: String, node_index: int, node_ref := "") -> void:
	if not has_session():
		return
	var next_node := maxi(0, node_index)
	var next_id := str(node_ref)
	if next_id.is_empty():
		var data = _scene_data()
		if data != null:
			next_id = str(data.node_id_at(scene_id, next_node))
	if _progress.get("scene_id") != scene_id or _progress.get("node_index") != next_node \
			or _progress.get("node_id", "") != next_id:
		_progress.erase("presentation")
	_progress["scene_id"] = scene_id
	_progress["node_index"] = next_node
	_progress["node_id"] = next_id


func checkpoint_position(presentation := {}) -> Error:
	if not has_session():
		return ERR_UNCONFIGURED
	if presentation.is_empty():
		return checkpoint(_progress)
	var pending := snapshot()
	pending["presentation"] = presentation
	return checkpoint(pending)


func presentation() -> Dictionary:
	var value: Variant = _progress.get("presentation", {})
	return value.duplicate(true) if value is Dictionary else {}


func set_day(day: int, period: int) -> void:
	if not has_session():
		return
	_progress["day"] = clampi(day, 1, LAST_DAY)
	_progress["period"] = clampi(period, 0, PERIODS.size() - 1)


func schedule() -> Dictionary:
	return {
		"day": int(_progress.get("day", 1)),
		"period": int(_progress.get("period", 0)),
	}


func schedule_label() -> String:
	var now := schedule()
	var index := clampi(int(now["period"]), 0, PERIODS.size() - 1)
	return "第 %d 天 · %s" % [int(now["day"]), PERIODS[index]]


func is_last_schedule_period() -> bool:
	return int(_progress.get("day", 1)) >= LAST_DAY \
		and int(_progress.get("period", 0)) >= PERIODS.size() - 1


## 上午 → 下午 → 晚上 → 次日；最后一天晚上返回 ERR_UNAVAILABLE，不越界。
## 推进与存档在同一次 checkpoint 里落盘，跨天/跨时段恢复不会回到旧时段。
func advance_period() -> Error:
	if not has_session():
		return ERR_UNCONFIGURED
	var day := int(_progress.get("day", 1))
	var period := int(_progress.get("period", 0))
	if period + 1 < PERIODS.size():
		period += 1
	elif day < LAST_DAY:
		day += 1
		period = 0
	else:
		return ERR_UNAVAILABLE
	var pending := snapshot()
	pending["day"] = day
	pending["period"] = period
	return checkpoint(pending)


func has_clothing(id: String) -> bool:
	if not has_session() or id.is_empty():
		return false
	var items: PackedStringArray = _progress.get("clothing", PackedStringArray())
	return items.has(id)


func equipped_clothing() -> String:
	return str(_progress.get("equipped", ""))


## 购买是原子的：先校验余额/重复，再一次性写自动档；写盘失败不扣钱。
func purchase_clothing(item_id: String, clothing_id: String, price: int) -> Error:
	if not has_session() or item_id.is_empty() or clothing_id.is_empty() or price < 0:
		return ERR_INVALID_PARAMETER
	if has_clothing(clothing_id):
		return ERR_ALREADY_EXISTS
	if int(_progress.get("money", 0)) < price:
		return ERR_UNAVAILABLE
	var pending := snapshot()
	pending["money"] = int(pending.get("money", 0)) - price
	var items: PackedStringArray = pending.get("clothing", PackedStringArray())
	items.append(clothing_id)
	pending["clothing"] = items
	return checkpoint(pending)


func equip_clothing(clothing_id: String) -> Error:
	if not has_session() or clothing_id.is_empty():
		return ERR_INVALID_PARAMETER
	if not has_clothing(clothing_id):
		return ERR_DOES_NOT_EXIST
	var pending := snapshot()
	pending["equipped"] = clothing_id
	return checkpoint(pending)


func has_gallery(id: String) -> bool:
	if id.is_empty():
		return false
	if UnlockProfile.has_gallery(id):
		return true
	if not has_session():
		return false
	var items: PackedStringArray = _progress.get("gallery", PackedStringArray())
	return items.has(id)


func unlock_gallery(id: String) -> bool:
	if not has_session() or id.is_empty() or has_gallery(id):
		return false
	var pending := snapshot()
	var items: PackedStringArray = pending.get("gallery", PackedStringArray())
	items.append(id)
	pending["gallery"] = items
	return checkpoint(pending) == OK


## 通关位置写自动档；尾声/CG 解锁同时写全局档。写盘失败时保留内存状态供重试。
func complete_day_flow(matches: PackedStringArray) -> Error:
	if not has_session():
		return ERR_UNCONFIGURED
	set_day(LAST_DAY, PERIODS.size() - 1)
	clear_flow_state()
	set_position(LAST_DAY_FLOW, 0)
	var endings: PackedStringArray = _progress.get("endings", PackedStringArray())
	for id in matches:
		if not endings.has(id):
			endings.append(id)
	_progress["endings"] = endings
	_progress["presentation"] = {"ending_id": matches[0] if not matches.is_empty() else ""}
	return checkpoint_position()


func has_ending(id: String) -> bool:
	if id.is_empty():
		return false
	if UnlockProfile.has_ending(id):
		return true
	if not has_session():
		return false
	var items: PackedStringArray = _progress.get("endings", PackedStringArray())
	return items.has(id)


func unlock_ending(id: String) -> bool:
	if not has_session() or id.is_empty() or has_ending(id):
		return false
	var pending := snapshot()
	var items: PackedStringArray = pending.get("endings", PackedStringArray())
	items.append(id)
	pending["endings"] = items
	return checkpoint(pending) == OK


func record_exercise_score(score: int) -> void:
	if has_session():
		_progress["exercise_score"] = clampi(score, 0, MinigameEngine.TOTAL_BEATS)


func exercise_passed() -> bool:
	# 更新前的存档没有成绩，当时的 VM 总走成功出口；继续沿用直到下一局结算。
	if not _progress.has("exercise_score"):
		return has_session()
	return int(_progress["exercise_score"]) >= MinigameEngine.PASSING_SCORE


## 供 QA/审计观察真实属性写入，不改变存档行为。
signal stat_added(key: String, delta: int, before: int, after: int)
signal flag_added(flag: String)


func add_stat(key: String, delta: int) -> void:
	if has_session():
		var before := int(_progress.get(key, 0))
		_add_stat_to(_progress, key, delta)
		var after := int(_progress.get(key, 0))
		if after != before:
			stat_added.emit(key, after - before, before, after)


func _add_stat_to(progress: Dictionary, key: String, delta: int) -> void:
	if key in ["money", "intelligence", "affection", "trust"]:
		progress[key] = int(progress.get(key, 0)) + delta


func add_flag(flag: String) -> void:
	if has_session():
		var had := has_flag(flag)
		_add_flag_to(_progress, flag)
		if not had and has_flag(flag):
			flag_added.emit(flag)


func _add_flag_to(progress: Dictionary, flag: String) -> void:
	if flag.is_empty():
		return
	var flags: PackedStringArray = progress.get("flags", PackedStringArray())
	if not flags.has(flag):
		flags.append(flag)
	progress["flags"] = flags


func remove_flag(flag: String) -> void:
	if not has_session() or flag.is_empty():
		return
	var flags: PackedStringArray = _progress.get("flags", PackedStringArray())
	if flags.has(flag):
		flags.remove_at(flags.find(flag))
		_progress["flags"] = flags


func has_flag(flag: String) -> bool:
	if not has_session():
		return false
	var flags: PackedStringArray = _progress.get("flags", PackedStringArray())
	return flags.has(flag)


func has_once(token: String) -> bool:
	if token.is_empty() or not has_session():
		return false
	var settled: PackedStringArray = _progress.get("once", PackedStringArray())
	return settled.has(token)


func claim_once(token: String) -> bool:
	if token.is_empty():
		return true
	return apply_event_effects({"once": token})


## 带令牌的事件将奖励和令牌一次写入自动档；普通事件仍随剧情检查点保存。
func apply_event_effects(event: Dictionary) -> bool:
	var token := str(event.get("once", ""))
	if not has_session():
		return token.is_empty()
	if has_once(token):
		return false
	var target := _progress if token.is_empty() else snapshot()
	if event.has("stat"):
		var stat_key := str(event["stat"])
		var stat_before := int(target.get(stat_key, 0))
		_add_stat_to(target, stat_key, int(event.get("delta", 0)))
		var stat_after := int(target.get(stat_key, 0))
		if stat_after != stat_before:
			stat_added.emit(stat_key, stat_after - stat_before, stat_before, stat_after)
	if event.has("money"):
		_add_stat_to(target, "money", int(event["money"]))
	if event.has("flag"):
		var flag_key := str(event["flag"])
		var flag_had := has_flag(flag_key)
		_add_flag_to(target, flag_key)
		if not flag_had and has_flag(flag_key):
			flag_added.emit(flag_key)
	if token.is_empty():
		return true
	var settled: PackedStringArray = target.get("once", PackedStringArray())
	settled.append(token)
	target["once"] = settled
	return checkpoint(target) == OK


func _scene_data() -> Node:
	return get_node_or_null("/root/SceneData")


func _content_version() -> int:
	var data = _scene_data()
	return int(data.content_version) if data != null else 1


## 把旧档迁到当前格式：补 content_version/node_id，并按稳定 ID 修正数组下标。
## 未知的未来格式或内容版本返回空字典，调用方保留原槽与当前进度。
func _migrate(progress: Dictionary) -> Dictionary:
	var migrated := progress.duplicate(true)
	var version := int(migrated.get("version", 0))
	if version > FORMAT_VERSION:
		push_warning("[save] 拒绝未知存档格式 version=%d" % version)
		return {}
	var saved_content := int(migrated.get("content_version", LEGACY_FORMAT_VERSION))
	var current_content := _content_version()
	if saved_content > current_content:
		push_warning("[save] 拒绝未来内容版本 version=%d current=%d" % [saved_content, current_content])
		return {}
	migrated["version"] = FORMAT_VERSION
	migrated["content_version"] = current_content
	var scene_id := str(migrated.get("scene_id", ""))
	var node_index := int(migrated.get("node_index", 0))
	var node_id := str(migrated.get("node_id", ""))
	var data = _scene_data()
	if data != null and not scene_id.is_empty():
		if node_id.is_empty():
			var legacy_id := ""
			if saved_content <= 1:
				legacy_id = str(data.legacy_node_id_at(scene_id, node_index))
			if legacy_id.is_empty():
				legacy_id = str(data.node_id_at(scene_id, node_index))
			if not legacy_id.is_empty():
				node_id = legacy_id
				print("[save] 旧档迁移：%s#%d -> %s" % [scene_id, node_index, node_id])
		if not node_id.is_empty():
			var resolved := int(data.index_of_node(scene_id, node_id))
			if resolved >= 0:
				node_index = resolved
			else:
				push_warning("[save] 节点 ID 无法定位：%s/%s，回退节点 %d" % [scene_id, node_id, node_index])
				var fallback_id := str(data.node_id_at(scene_id, node_index))
				if not fallback_id.is_empty():
					node_id = fallback_id
		migrated["node_id"] = node_id
		migrated["node_index"] = node_index
	var flow: Dictionary = migrated.get("flow", {})
	var event_scene := str(flow.get("event_scene", ""))
	if data != null and not event_scene.is_empty():
		var index := int(flow.get("event_node", 0))
		var ref := str(flow.get("event_node_id", ""))
		# 旧日程档只有顶层位置带 ID，两处原本指向同一节点时沿用它。
		if ref.is_empty() and event_scene == scene_id and index == int(progress.get("node_index", 0)):
			ref = node_id
		index = int(data.resolve_node(event_scene, ref, index))
		flow["event_node"] = index
		flow["event_node_id"] = str(data.node_id_at(event_scene, index))
	return migrated


func _is_valid(progress: Dictionary) -> bool:
	var version: Variant = progress.get("version")
	if not version is int or version < LEGACY_FORMAT_VERSION or version > FORMAT_VERSION:
		return false
	if progress.has("content_version") and not progress.get("content_version") is int:
		return false
	var player_name: Variant = progress.get("player_name")
	if not player_name is String or player_name.strip_edges().is_empty():
		return false
	var day: Variant = progress.get("day")
	if not day is int or day < 1 or day > LAST_DAY:
		return false
	var period: Variant = progress.get("period")
	if not period is int or period < 0 or period >= PERIODS.size():
		return false
	for key in ["money", "intelligence", "affection", "trust"]:
		if not progress.get(key) is int:
			return false
	for key in ["clothing", "gallery", "endings"]:
		if not progress.get(key) is PackedStringArray:
			return false
	if progress.has("flags") and not progress.get("flags") is PackedStringArray:
		return false
	if progress.has("once") and not progress.get("once") is PackedStringArray:
		return false
	if progress.has("exercise_score"):
		var score: Variant = progress["exercise_score"]
		if not score is int or score < -1 or score > MinigameEngine.TOTAL_BEATS:
			return false
	if progress.has("equipped") and not progress.get("equipped") is String:
		return false
	if progress.has("scene_id") and not progress.get("scene_id") is String:
		return false
	if progress.has("node_index") and not progress.get("node_index") is int:
		return false
	if progress.has("node_id") and not progress.get("node_id") is String:
		return false
	if progress.has("flow") and not progress.get("flow") is Dictionary:
		return false
	return true
