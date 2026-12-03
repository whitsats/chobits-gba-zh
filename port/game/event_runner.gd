extends RefCounted
class_name EventRunner
## 声明式事件规则：条件、效果与单次结算。
## VN 与地图共用同一套判断；不持有 UI，可在无头测试里直接实例化。
## 条件示例：
##   {"flag": "met_sumomo"}
##   {"all": [{"day": 1}, {"stat": "affection", "op": ">=", "value": 2}]}
##   {"any": [{"flag": "a"}, {"not_flag": "b"}]}
##   {"not": {"flag": "blocked"}}
## 效果示例：
##   {"stat": "affection", "delta": 1, "once": "event_be_kind"}
##   {"money": 50, "once": "daily_allowance_d1"}
##   {"flag": "met_chii", "once": "first_chii_talk"}

const CONDITION_KEYS := ["all", "any", "not", "flag", "not_flag", "day", "period", "stat", "op", "value"]
const STAT_OPS := [">=", ">", "<=", "<", "==", "!="]

var _state: Node


func _init(state: Node) -> void:
	_state = state


func condition_met(condition: Variant) -> bool:
	if condition == null:
		return true
	if not condition is Dictionary:
		return false
	var value := condition as Dictionary
	if value.is_empty():
		return true
	for key: Variant in value.keys():
		if str(key) not in CONDITION_KEYS:
			return false
	if value.has("all"):
		var rows: Variant = value["all"]
		if not rows is Array:
			return false
		for row: Variant in rows:
			if not condition_met(row):
				return false
		return true
	if value.has("any"):
		var rows: Variant = value["any"]
		if not rows is Array or (rows as Array).is_empty():
			return false
		for row: Variant in rows:
			if condition_met(row):
				return true
		return false
	if value.has("not"):
		return not condition_met(value["not"])
	var ok := true
	if value.has("flag"):
		ok = ok and _state.has_flag(str(value["flag"]))
	if value.has("not_flag"):
		ok = ok and not _state.has_flag(str(value["not_flag"]))
	if value.has("day"):
		ok = ok and int(_state.snapshot().get("day", 0)) == int(value["day"])
	if value.has("period"):
		ok = ok and int(_state.snapshot().get("period", 0)) == int(value["period"])
	if value.has("stat"):
		var snapshot: Dictionary = _state.snapshot()
		var current := int(snapshot.get(str(value["stat"]), 0))
		var target := int(value.get("value", 0))
		match str(value.get("op", ">=")):
			">=":
				ok = ok and current >= target
			">":
				ok = ok and current > target
			"<=":
				ok = ok and current <= target
			"<":
				ok = ok and current < target
			"==":
				ok = ok and current == target
			"!=":
				ok = ok and current != target
			_:
				return false
	return ok


func option_available(option: Dictionary) -> bool:
	return condition_met(option.get("condition", null))


## VM 条件（event_vm.json 的 cmp/bool/call）与声明式条件分开求值。
## arg1 是 Select 返回值；事件内部选项和日程地图选择都沿用它。
func vm_condition_met(condition: Variant, arg1: int = 0) -> bool:
	if condition == null:
		return true
	if not condition is Dictionary:
		return false
	var c: Dictionary = condition
	match str(c.get("kind", "")):
		"const":
			return int(c.get("value", 0)) != 0
		"cmp":
			var left := _vm_operand(c.get("left", {}), arg1)
			var right := _vm_operand(c.get("right", {}), arg1)
			return _vm_compare(left, right, str(c.get("op", "==")))
		"bool":
			var a := vm_condition_met(c.get("left"), arg1)
			var b := vm_condition_met(c.get("right"), arg1)
			return a and b if str(c.get("op", "and")) == "and" else a or b
		"call":
			return int(_vm_call(c, arg1)) != 0
		"not":
			# VM ending blocks encode negation as {"kind":"not","expr":...};
			# hand-authored scene conditions use {"kind":"not","value":...}.
			return not vm_condition_met(c.get("value", c.get("expr")), arg1)
	return false


func _vm_operand(value: Variant, arg1: int) -> int:
	if not value is Dictionary:
		return int(value) if value is int else 0
	var operand: Dictionary = value
	match str(operand.get("kind", "")):
		"const":
			return int(operand.get("value", 0))
		"arg1":
			return arg1
		"flag":
			# Godot's JSON parser may expose integer literals as floats; normalize
			# before composing the persisted flag name (101.0 must read flag_101).
			return 1 if _state.has_flag("flag_" + str(int(operand.get("value", 0)))) else 0
		"stat":
			return int(_state.snapshot().get(str(operand.get("value", "")), 0))
		"value":
			return _vm_named_value(str(operand.get("value", "")))
		"call":
			return _vm_call(operand, arg1)
	return 0


func _vm_named_value(name: String) -> int:
	match name:
		"GetChiMostParam":
			var snapshot: Dictionary = _state.snapshot()
			var values := [
				int(snapshot.get("intelligence", 0)),
				int(snapshot.get("trust", 0)),
				int(snapshot.get("affection", 0)),
			]
			var best := 0
			for index in range(1, values.size()):
				if values[index] > values[best]:
					best = index
			return best
		"GetChiAllParamOver":
			return 0
		"GetCurrentCloth":
			return -1
	return 0


func _vm_call(call: Dictionary, arg1: int) -> int:
	var name := str(call.get("name", ""))
	var args: Array = call.get("args", [])
	match name:
		"GetChiAllParamOver":
			var threshold := int(args[0]) if not args.is_empty() else 0
			var snapshot: Dictionary = _state.snapshot()
			for key in ["intelligence", "trust", "affection"]:
				if int(snapshot.get(key, 0)) <= threshold:
					return 0
			return 1
		"IsExercisesGood":
			return int(_state.exercise_passed())
		"GetCurrentCloth":
			return -1
		"GetChiMostParam":
			return _vm_named_value("GetChiMostParam")
	return 0


func _vm_compare(left: int, right: int, op: String) -> bool:
	match op:
		"==":
			return left == right
		"!=":
			return left != right
		">=":
			return left >= right
		">":
			return left > right
		"<=":
			return left <= right
		"<":
			return left < right
	return false


func apply_effects(container: Dictionary) -> bool:
	return _state.apply_event_effects(container)


func validate_condition(condition: Variant, depth := 0) -> String:
	## 运行期诊断入口；编译期由 build_scenes.py 做同一套静态检查。
	if condition == null:
		return ""
	if depth > 4:
		return "条件嵌套超过 4 层"
	if not condition is Dictionary:
		return "条件必须是对象"
	var value := condition as Dictionary
	for key: Variant in value.keys():
		if str(key) not in CONDITION_KEYS:
			return "未知条件字段 " + str(key)
	if value.has("all") or value.has("any"):
		var rows: Variant = value.get("all", value.get("any"))
		if not rows is Array or (rows as Array).is_empty():
			return "all/any 必须是非空数组"
		for row: Variant in rows:
			var error := validate_condition(row, depth + 1)
			if not error.is_empty():
				return error
	if value.has("not"):
		return validate_condition(value["not"], depth + 1)
	if value.has("flag") and not (value["flag"] is String):
		return "flag 必须是字符串"
	if value.has("not_flag") and not (value["not_flag"] is String):
		return "not_flag 必须是字符串"
	if value.has("day") and (not (value["day"] is int) or value["day"] < 1 or value["day"] > 14):
		return "day 必须是 1..14"
	if value.has("period") and (not (value["period"] is int) or value["period"] < 0 or value["period"] > 2):
		return "period 必须是 0..2"
	if value.has("stat"):
		if not value["stat"] in ["money", "intelligence", "affection", "trust"]:
			return "未知 stat"
		if not value.get("op", ">=") in STAT_OPS:
			return "未知比较符"
		if not (value.get("value") is int):
			return "stat 条件缺少整数 value"
	elif value.has("op") or value.has("value"):
		return "op/value 只能与 stat 同时出现"
	return ""
