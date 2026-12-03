extends RefCounted
class_name EndingRegistry
## 结局注册表：条件命中才写 GameState.endings；回放页只读已达成项。
## endings.json 保留原版资源槽位；解锁条件来自 event_vm.json 的 10 个
## END 块（0x36 call），运行时用 EventRunner.vm_condition_met 求值。

const DATA_PATH := "res://data/endings.json"
const VM_PATH := "res://data/event_vm.json"
const CATEGORY := "02_end"
const EVENT_RUNNER := preload("res://game/event_runner.gd")

var entries: Array = []
var _vm_conditions: Dictionary = {}


func _init() -> void:
	load_entries()


func load_entries() -> void:
	entries.clear()
	_vm_conditions.clear()
	_load_vm_conditions()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not data is Dictionary:
		return
	var raw: Variant = data.get("endings", [])
	if raw is Array:
		for row: Variant in raw:
			if not row is Dictionary:
				continue
			var item := (row as Dictionary).duplicate(true)
			if str(item.get("id", "")).is_empty():
				continue
			var number := _ending_number(item)
			if _vm_conditions.has(number):
				var decoded: Dictionary = _vm_conditions[number]
				item["number"] = number
				item["conditions"] = decoded.get("conditions", [])
				item["condition_text"] = decoded.get("condition_text", "")
				item["condition_status"] = "vm_decoded"
			entries.append(item)


func _load_vm_conditions() -> void:
	if not FileAccess.file_exists(VM_PATH):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(VM_PATH))
	if not data is Dictionary:
		return
	var raw: Variant = data.get("endings", [])
	if not raw is Array:
		return
	for row: Variant in raw:
		if not row is Dictionary:
			continue
		var number := int((row as Dictionary).get("number", 0))
		var conditions: Variant = (row as Dictionary).get("conditions", [])
		if number <= 0 or not conditions is Array or (conditions as Array).is_empty():
			continue
		_vm_conditions[number] = {
			"conditions": (conditions as Array).duplicate(true),
			"condition_text": str((row as Dictionary).get("condition_text", "")),
		}


func _ending_number(row: Dictionary) -> int:
	var declared := int(row.get("number", 0))
	if declared > 0:
		return declared
	# endings.json ids are 160_end1..167_end8 / 168_end9 / 169_end10.
	var id := str(row.get("id", ""))
	var digits := ""
	for index in range(id.length() - 1, -1, -1):
		var ch := id.substr(index, 1)
		if not ch.is_valid_int():
			break
		digits = ch + digits
	return int(digits) if not digits.is_empty() else 0


func entry(id: String) -> Dictionary:
	for row: Dictionary in entries:
		if str(row.get("id", "")) == id:
			return row
	return {}


func count() -> int:
	return entries.size()


func unlocked_count(state: Node) -> int:
	var total := 0
	for row: Dictionary in entries:
		if state.has_ending(str(row.get("id", ""))):
			total += 1
	return total


## 返回本次新解锁的 ID。source_entries 为空时使用 endings.json；
## 测试传合成条目即可验证 all/any/stat/flag 条件，不会污染真实数据。
func evaluate(state: Node, source_entries: Array = []) -> Array:
	var unlocked: Array = []
	for id in matching_ids(state, source_entries):
		if state.unlock_ending(id):
			unlocked.append(id)
	return unlocked


func matching_ids(state: Node, source_entries: Array = []) -> PackedStringArray:
	var rows: Array = source_entries if not source_entries.is_empty() else entries
	var runner := EVENT_RUNNER.new(state)
	var matches := PackedStringArray()
	for row: Variant in rows:
		if not row is Dictionary:
			continue
		var data := row as Dictionary
		var id := str(data.get("id", ""))
		if id.is_empty():
			continue
		var conditions: Variant = data.get("conditions", [])
		var condition: Variant = data.get("condition", null)
		if conditions is Array and not (conditions as Array).is_empty():
			var all_met := true
			for decoded: Variant in conditions:
				if not runner.vm_condition_met(decoded):
					all_met = false
					break
			if not all_met:
				continue
		elif condition != null:
			if not runner.condition_met(condition):
				continue
		else:
			continue
		matches.append(id)
	return matches


func check_and_unlock(state: Node) -> Array:
	return evaluate(state)


func asset_for(id: String) -> Array:
	var row := entry(id)
	var pair: Variant = row.get("asset", [])
	return pair if pair is Array and pair.size() == 2 else []
