extends RefCounted
## 日程式 VM 解释器：按 dayNN 的块/分支执行 Event、NextTime、SetEventPoint、
## ViewMap 和数值/旗标效果。事件本身仍由 vn_screen 播放，播到 end 后回到这里。
## 所有状态都写进 GameState 的 `flow` 字段，冷启动可从中断块继续。
## Day8 的 Morning/Noon/Evening 是 call 子流程：用 `_stack` 保存返回点。

signal event_requested(scene_id: String, node_index: int, resuming: bool)
signal map_requested(prompt: String, options: Array)
signal finished(day: int)
signal failed(message: String)

const EVENT_RUNNER := preload("res://game/event_runner.gd")
# VM 行动点按地图地点名表排列。编号仍作为日程分支参数。
const MAP_LOCATION_IDS := ["kouenn", "gabu", "koku", "seki", "ekimae", "chiroru", "yama", "yorokonde", "duk"]

var _runner: RefCounted
var _day_name := ""
var _flow_id := ""
var _root_flow: Dictionary = {}
var _subflows: Dictionary = {}
var _flow: Dictionary = {}
var _blocks: Array = []
var _stack: Array = []
var _day := 1
var _period := 0
var _block := 0
var _op := 0
var _arg1 := -1
var _location := ""
var _points: Array = []
var _active := false
var _waiting_event := false
var _waiting_choice := false
var _event_scene := ""
var _event_node := 0


func _init() -> void:
	_runner = EVENT_RUNNER.new(GameState)


func start(day_name: String, saved: Dictionary = {}) -> bool:
	_day_name = day_name
	var scene := SceneData.scene("vm_%s_flow" % day_name)
	if scene.is_empty():
		_fail("缺少日程场景 vm_%s_flow" % day_name)
		return false
	var flow: Variant = scene.get("flow", {})
	if not flow is Dictionary:
		_fail("日程场景 %s 缺少 flow" % day_name)
		return false
	_root_flow = flow
	var raw_subflows: Variant = scene.get("subflows", {})
	_subflows = raw_subflows.duplicate(true) if raw_subflows is Dictionary else {}
	_flow_id = str(saved.get("flow_id", day_name))
	if _flow_id.is_empty():
		_flow_id = day_name
	if _flow_id == day_name:
		_flow = _root_flow
	else:
		var sub: Variant = _subflows.get(_flow_id, {})
		if not sub is Dictionary:
			_fail("日程 %s 的子流程 %s 不存在" % [day_name, _flow_id])
			return false
		_flow = sub
	_blocks = _flow.get("blocks", [])
	if _blocks.is_empty():
		_fail("日程 %s 的流程 %s 没有块" % [day_name, _flow_id])
		return false
	_day = int(scene.get("day", 1))
	_period = clampi(int(saved.get("period", 0)), 0, 2)
	_block = clampi(int(saved.get("block", 0)), 0, _blocks.size() - 1)
	_op = maxi(0, int(saved.get("op", 0)))
	_arg1 = int(saved.get("arg1", -1))
	_location = str(saved.get("location", ""))
	var points: Variant = saved.get("points", [])
	_points = points.duplicate() if points is Array else []
	var raw_stack: Variant = saved.get("stack", [])
	_stack = raw_stack.duplicate(true) if raw_stack is Array else []
	_event_scene = str(saved.get("event_scene", ""))
	_event_node = maxi(0, int(saved.get("event_node", 0)))
	_active = true
	_waiting_event = false
	_waiting_choice = false
	GameState.set_day(_day, _period)
	if not _event_scene.is_empty():
		# 事件播到一半冷启动：直接回到保存的事件节点。
		_waiting_event = true
		_checkpoint()
		event_requested.emit(_event_scene, _event_node, true)
		return true
	_run()
	return _active


func is_active() -> bool:
	return _active


func current_day() -> int:
	return _day


func current_period() -> int:
	return _period


func current_flow_id() -> String:
	return _flow_id


func current_location() -> String:
	return _location


func on_event_node(scene_id: String, node_index: int) -> void:
	if not _waiting_event:
		return
	# 同一日程事件可能跳到另一个 VN 场景。保存当前画面对应的场景和节点。
	_event_scene = scene_id
	_event_node = maxi(0, node_index)
	_checkpoint()


func event_finished() -> void:
	if not _waiting_event:
		return
	_waiting_event = false
	_event_scene = ""
	_event_node = 0
	_checkpoint()
	_run()


func choose(option: Dictionary) -> void:
	if not _waiting_choice:
		return
	_waiting_choice = false
	# `view_map` 本身保留在 _op 上以便冷启动重放；玩家确认后才推进。
	_op += 1
	_arg1 = int(option.get("vm_arg1", -1))
	_location = _location_name(_arg1)
	_points = []
	_checkpoint()
	_run()


func _run() -> void:
	var guard := 0
	while _active and not _waiting_event and not _waiting_choice:
		guard += 1
		if guard > 10000:
			_fail("日程 %s 块 %d 执行超过 10000 步，疑似 VM 环" % [_day_name, _block])
			return
		if _block < 0 or _block >= _blocks.size():
			_finish()
			return
		var block: Dictionary = _blocks[_block]
		var ops: Array = block.get("ops", [])
		if _op < ops.size():
			var op: Dictionary = ops[_op]
			match str(op.get("op", "")):
				"event":
					_op += 1
					_event_scene = str(op.get("scene", ""))
					_event_node = 0
					_waiting_event = true
					_checkpoint()
					event_requested.emit(_event_scene, _event_node, false)
					return
				"next_time":
					_period = mini(_period + 1, 2)
					_location = ""
					GameState.set_day(_day, _period)
					_op += 1
				"set_point":
					var point := int(op.get("value", -1))
					if point >= 0:
						_points.append(point)
					_op += 1
				"view_map":
					_show_map(op)
					return
				"effect":
					if not _apply_effect(op):
						return
					_op += 1
				"ui":
					_op += 1
				"subflow":
					var next_flow := str(op.get("flow", ""))
					if not _subflows.has(next_flow):
						_fail("日程 %s 的子流程 %s 尚未接入" % [_day_name, next_flow])
						return
					_stack.append(_make_frame())
					_enter_flow(next_flow)
					_checkpoint()
				"unsupported":
					_fail("日程 %s 未支持调用 %s @ %s" % [
						_day_name, op.get("call", ""), op.get("addr", "")])
					return
				_:
					_op += 1
			continue
		var branch: Variant = block.get("branch")
		if branch is Dictionary:
			var target := 0
			if str(branch.get("op", "")) == "jump":
				target = int(branch.get("when_true", _blocks.size()))
			else:
				var condition_met: bool = _runner.vm_condition_met(branch.get("condition"), _arg1)
				if bool(branch.get("condition_unresolved", false)):
					push_warning("[day-flow] %s 块 %d 条件未完全解出，按 false 分支继续" % [_day_name, _block])
				target = int(branch.get("when_true" if condition_met else "when_false", _blocks.size()))
			_block = target
			_op = 0
			continue
		var next_index := int(block.get("next", _blocks.size()))
		if next_index >= _blocks.size():
			_finish()
			return
		_block = next_index
		_op = 0


func _make_frame() -> Dictionary:
	# subflow 返回后从调用点的下一条 op 继续；时段由 subflow 自己推进，不能回滚。
	return {
		"flow_id": _flow_id,
		"block": _block,
		"op": _op + 1,
		"arg1": _arg1,
		"points": _points.duplicate(),
		"event_scene": _event_scene,
		"event_node": _event_node,
	}


func _enter_flow(flow_id: String) -> void:
	_flow_id = flow_id
	_flow = _subflows.get(flow_id, {})
	_blocks = _flow.get("blocks", [])
	_block = 0
	_op = 0
	_arg1 = -1
	_points = []
	_event_scene = ""
	_event_node = 0


func _restore_frame(frame: Dictionary) -> void:
	_flow_id = str(frame.get("flow_id", _day_name))
	if _flow_id == _day_name:
		_flow = _root_flow
	else:
		_flow = _subflows.get(_flow_id, {})
	_blocks = _flow.get("blocks", [])
	_block = clampi(int(frame.get("block", 0)), 0, maxi(0, _blocks.size() - 1))
	_op = maxi(0, int(frame.get("op", 0)))
	_arg1 = int(frame.get("arg1", -1))
	var points: Variant = frame.get("points", [])
	_points = points.duplicate() if points is Array else []
	_event_scene = str(frame.get("event_scene", ""))
	_event_node = maxi(0, int(frame.get("event_node", 0)))


static func _location_id(point: int) -> String:
	if point < 0 or point >= MAP_LOCATION_IDS.size():
		return ""
	return MAP_LOCATION_IDS[point]


static func _location_name(point: int) -> String:
	var names: Dictionary = SceneData.ui_text().get("locations", {})
	return str(names.get(_location_id(point), ""))


static func map_options(points: Array) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	for raw: Variant in points:
		var point := int(raw)
		var label := _location_name(point)
		options.append({
			"id": "point_%d" % point,
			"location_id": _location_id(point),
			"text": label if not label.is_empty() else "前往行动点 %d" % point,
			"vm_arg1": point,
			"flow_point": point,
		})
	options.append({
		"id": "skip",
		"text": "不去（结束本时段）",
		"vm_arg1": -1,
	})
	return options


func _show_map(op: Dictionary) -> void:
	_location = ""
	_waiting_choice = true
	_checkpoint()
	GameState.checkpoint_position()
	map_requested.emit("行动地图 · %s" % _schedule_label(), map_options(op.get("points", [])))


func _apply_effect(op: Dictionary) -> bool:
	var call := str(op.get("call", ""))
	var args: Array = op.get("args", [])
	var event := {}
	match call:
		"AddParam":
			if args.size() < 2:
				_fail("AddParam 参数不足 @ %s" % op.get("addr", ""))
				return false
			var channel := int(args[0])
			var raw := int(args[1])
			var delta := raw - 65536 if raw >= 32768 else raw
			var stat := str({
				0: "intelligence", 1: "trust", 2: "affection",
			}.get(channel, ""))
			if stat.is_empty():
				_fail("AddParam 未知通道 %d @ %s" % [channel, op.get("addr", "")])
				return false
			event = {"stat": stat, "delta": delta}
		"AddChiParam0", "AddChiParam1", "AddChiParam2", "AddChiParam3", \
		"AddChiParamDown", "AddChiParamData0", "AddChiParamData1", \
		"AddChiParamData2", "AddChiParamData3", "AddChiParamDataDown":
			# 原版函数体只播放 Chi 语音/表情；数值由紧邻的 AddParam 写入。
			return true
		"AddOmezaEmotion":
			event = {"stat": "affection", "delta": 1}
		"AddMoney":
			event = {"money": int(args[0]) if not args.is_empty() else 0}
		"SetEventFlag":
			if args.size() < 2:
				_fail("SetEventFlag 参数不足 @ %s" % op.get("addr", ""))
				return false
			var flag := "flag_" + str(int(args[0]))
			if int(args[1]) != 0:
				event = {"flag": flag}
			else:
				GameState.remove_flag(flag)
				return true
		"AddMovePoint":
			push_warning("[day-flow] AddMovePoint 尚未映射到存档字段：%s" % str(args))
			return true
		_:
			_fail("日程 %s 未实现效果 %s @ %s" % [_day_name, call, op.get("addr", "")])
			return false
	if event.is_empty():
		return true
	return _runner.apply_effects(event)


func _schedule_label() -> String:
	var index := clampi(_period, 0, GameState.PERIODS.size() - 1)
	return "第 %d 天 · %s" % [_day, GameState.PERIODS[index]]


func _checkpoint() -> void:
	GameState.set_flow_state({
		"active": true,
		"day_name": _day_name,
		"flow_id": _flow_id,
		"day": _day,
		"period": _period,
		"block": _block,
		"op": _op,
		"arg1": _arg1,
		"location": _location,
		"points": _points,
		"stack": _stack,
		"event_scene": _event_scene,
		"event_node": _event_node,
		"event_node_id": SceneData.node_id_at(_event_scene, _event_node),
	})


func _finish() -> void:
	if not _stack.is_empty():
		var frame: Dictionary = _stack.pop_back()
		_restore_frame(frame)
		_checkpoint()
		_run()
		return
	_active = false
	_waiting_event = false
	_waiting_choice = false
	GameState.clear_flow_state()
	GameState.set_position("vm_%s_flow" % _day_name, 0)
	# 最后一天由控制器把通关位置与尾声一次性写盘。
	if _day != GameState.LAST_DAY:
		GameState.checkpoint_position()
	finished.emit(_day)


func _fail(message: String) -> void:
	_active = false
	_waiting_event = false
	_waiting_choice = false
	GameState.clear_flow_state()
	push_error("[day-flow] " + message)
	failed.emit(message)
