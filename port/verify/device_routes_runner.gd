extends Node
## QA-only Node 版六路线跑测：作为 device_routes.tscn 的主场景在 Android 真机运行。
## 与 full_route_probe.gd 共用同一套真实标题/新档/OP/序章/Day1–Day14/VN/
## MinigameEngine 接口；每个 case 的路由策略与 tools/qa/run_ending_routes.sh 一致。
##
## PC 直接跑（不导出 APK）：
##   Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path port \
##     res://verify/device_routes.tscn -- --all-cases
## Android QA APK：使用独立包名 com.chobits.port.routeqa，构建方法见 port/README.md。
## 只接受 QA 包的内部存档目录。正式 APK 不包含 verify/*。

const AUTO_SLOT := 0
const QA_ANDROID_PACKAGE := "com.chobits.port.routeqa"
const COLD_SPECS := [
	{"day": 3, "node": 6},
	{"day": 10, "node": 5},
]
## Android QA 包用 `-- --all-cases` 在真机上连续跑十条真实路线；
## 每个 case 的策略与 tools/qa/run_ending_routes.sh 保持一致。
const DEVICE_CASES := [
	{"name": "end7", "ending": "166_end7", "stat": "total",
		"train": "balanced", "train_target": 10},
	{"name": "end9", "ending": "168_end9", "stat": "intelligence", "cap": 5,
		"final": 0, "train": "rest"},
	{"name": "end5", "ending": "164_end5", "stat": "min", "flow": "middle", "final": 1,
		"train": "balanced", "train_target": 10},
	{"name": "end6", "ending": "165_end6", "stat": "total", "flow": "middle",
		"day7_event044": true, "day7_event068": true,
		"flow_first_day": 13, "flow_last_day": 13, "final": 1, "train": "rest"},
	{"name": "end8", "ending": "167_end8", "stat": "intelligence", "cap": 5,
		"final": 1, "train": "rest"},
	{"name": "end10", "ending": "169_end10", "min": "affection", "final": 0,
		"train": "rest"},
	{"name": "end1", "ending": "160_end1", "train": "balanced", "train_target": 19,
		"min": "affection", "final": 1},
	{"name": "end2", "ending": "161_end2", "train": "balanced", "train_target": 20,
		"train_focus": "intelligence", "min": "affection", "final": 1},
	{"name": "end3", "ending": "162_end3", "train": "balanced", "train_target": 20,
		"train_focus": "affection", "min": "affection", "final": 1},
	{"name": "end4", "ending": "163_end4", "train": "balanced", "train_target": 18,
		"train_focus": "trust", "flag18": true, "final": 1},
]

## 结局阈值边界：同一状态在 N 与 N+1 各跑一次真实的 EndingRegistry 判定。
## 数值来自原版 ending 函数的 0x27(cmp/ble => 严格 >) 与 0x24(bne => ==)。
const BOUNDARY_ROWS := [
	{"name": "END1 trust", "ending": "160_end1", "field": "trust",
		"base": {"trust": 17, "intelligence": 18, "affection": 18}, "values": [17, 18], "expect": [false, true]},
	{"name": "END1 intelligence", "ending": "160_end1", "field": "intelligence",
		"base": {"trust": 18, "intelligence": 17, "affection": 18}, "values": [17, 18], "expect": [false, true]},
	{"name": "END1 affection", "ending": "160_end1", "field": "affection",
		"base": {"trust": 18, "intelligence": 18, "affection": 17}, "values": [17, 18], "expect": [false, true]},
	{"name": "END2 intelligence", "ending": "161_end2", "field": "intelligence",
		"base": {"trust": 18, "intelligence": 22, "affection": 18}, "values": [22, 23], "expect": [false, true]},
	{"name": "END3 affection", "ending": "162_end3", "field": "affection",
		"base": {"trust": 18, "intelligence": 22, "affection": 22}, "values": [22, 23], "expect": [false, true]},
	{"name": "END4 trust", "ending": "163_end4", "field": "trust",
		"base": {"trust": 22, "intelligence": 18, "affection": 18},
		"flags": ["flag_29"], "values": [22, 23], "expect": [false, true]},
	{"name": "END4 intelligence", "ending": "163_end4", "field": "intelligence",
		"base": {"trust": 23, "intelligence": 17, "affection": 18},
		"flags": ["flag_29"], "values": [17, 18], "expect": [false, true]},
	{"name": "END4 affection", "ending": "163_end4", "field": "affection",
		"base": {"trust": 23, "intelligence": 18, "affection": 17},
		"flags": ["flag_29"], "values": [17, 18], "expect": [false, true]},
	{"name": "END5 all stats", "ending": "164_end5", "field": "trust", "all": true,
		"base": {"trust": 9, "intelligence": 9, "affection": 9}, "values": [9, 10], "expect": [false, true]},
	{"name": "END6 all stats", "ending": "165_end6", "field": "trust", "all": true,
		"base": {"trust": 9, "intelligence": 9, "affection": 9},
		"flags": ["flag_89"], "values": [9, 10], "expect": [false, true]},
	{"name": "END7 trust", "ending": "166_end7", "field": "trust",
		"base": {"trust": 6, "intelligence": 7, "affection": 7},
		"flags": ["flag_101"], "values": [6, 7], "expect": [false, true]},
	{"name": "END8 trust", "ending": "167_end8", "field": "trust",
		"base": {"trust": 2, "intelligence": 3, "affection": 3}, "values": [2, 3], "expect": [false, true]},
	{"name": "END8 not all>6", "ending": "167_end8", "field": "trust", "all": true,
		"base": {"trust": 6, "intelligence": 6, "affection": 6}, "values": [6, 7], "expect": [true, false]},
	{"name": "END9 trust", "ending": "168_end9", "field": "trust",
		"base": {"trust": 2, "intelligence": 3, "affection": 3},
		"flags": ["flag_101"], "values": [2, 3], "expect": [false, true]},
	{"name": "END9 not all>6", "ending": "168_end9", "field": "trust", "all": true,
		"base": {"trust": 6, "intelligence": 6, "affection": 6},
		"flags": ["flag_101"], "values": [6, 7], "expect": [true, false]},
	{"name": "END10 not all>2", "ending": "169_end10", "field": "trust", "all": true,
		"base": {"trust": 2, "intelligence": 2, "affection": 2},
		"flags": ["flag_101"], "values": [2, 3], "expect": [true, false]},
]

var _checks := 0
var _failures := 0
var _boundary_checks := 0
var _growth_points := 0
var _event_points := 0
var _event_stat_writes := 0
var _all_points := 0
var _all_stat_writes := 0
var _training_writes := 0
var _event300_int := 0
var _training_choices := 0
var _flag18_writes := 0
var _game: Control
var _state: Node
var _data: Node
var _expected_ending := "169_end10"
var _expected_title := "尾声 10"
var _stat_target := ""
var _min_target := ""
var _force_final := -1
var _cap_target := -1
var _flow_target := ""
var _flow_last_day := -1
var _flow_first_day := -1
var _flow_first_all_day := -1
var _flow_first_seen := false
var _flow_day7_event068 := false
var _flow_day7_event044 := false
var _train_mode := ""
var _train_target := 20
var _train_focus := ""
var _flag18 := false
var _days_seen: Dictionary = {}
var _minigames := 0
var _choices := 0
var _says := 0
var _multi := false
var _case_index := 0
var _case_failures := 0


func _ready() -> void:
	if OS.has_feature("android") and not has_isolated_android_storage(OS.get_user_data_dir()):
		printerr("[device-routes] Refusing to run outside the Android QA package data directory")
		get_tree().quit(2)
		return
	_multi = "--all-cases" in OS.get_cmdline_user_args()
	if _multi:
		_run_cases.call_deferred()
	else:
		_run.call_deferred()


static func has_isolated_android_storage(path: String) -> bool:
	var parts := path.simplify_path().split("/", false)
	# OS.get_user_data_dir() uses the app's private files directory on Android.
	return parts.size() >= 3 and parts[0] == "data" and parts[parts.size() - 2] == QA_ANDROID_PACKAGE \
		and parts[parts.size() - 1] == "files"


func _run_cases() -> void:
	if "--boundaries-only" in OS.get_cmdline_user_args():
		_state = get_tree().root.get_node_or_null("GameState")
		var quick_failures := _run_boundaries()
		print("[device-routes] SUMMARY cases=0 failures=%d boundary=%d/%d" % [
			quick_failures, _boundary_checks - quick_failures, _boundary_checks])
		get_tree().quit(0 if quick_failures == 0 else 1)
		return
	for index in DEVICE_CASES.size():
		_case_index = index
		_checks = 0
		_failures = 0
		_flow_first_seen = false
		_growth_points = 0
		_event_points = 0
		_event_stat_writes = 0
		_all_points = 0
		_all_stat_writes = 0
		_training_writes = 0
		_event300_int = 0
		_training_choices = 0
		_flag18_writes = 0
		_days_seen = {}
		_minigames = 0
		_choices = 0
		_says = 0
		var case: Dictionary = DEVICE_CASES[index]
		print("[device-routes] BEGIN case=%s ending=%s" % [case["name"], case["ending"]])
		await _run()
		print("[device-routes] END case=%s checks=%d failures=%d growth=%d event_growth=%d event_writes=%d flag18=%d" % [
			case["name"], _checks, _failures, _growth_points, _event_points,
			_event_stat_writes, _flag18_writes])
		_case_failures += _failures
		if get_tree().current_scene != null:
			get_tree().current_scene.queue_free()
			get_tree().current_scene = null
		await _frames(3)
	var gallery = preload("res://game/ending_screen.gd").new()
	add_child(gallery)
	await _frames(2)
	gallery.call("open")
	var gallery_status := str(gallery._status.text)
	print("[device-routes] ending-gallery %s" % gallery_status)
	if gallery_status != "已达成 10/10":
		print("[device-routes] FAIL ending-gallery expected 已达成 10/10")
		_case_failures += 1
	gallery.queue_free()
	await _frames(2)
	var boundary_failures := _run_boundaries()
	_case_failures += boundary_failures
	print("[device-routes] SUMMARY cases=%d failures=%d gallery=%s boundary=%d/%d" % [
		DEVICE_CASES.size(), _case_failures, gallery_status,
		_boundary_checks - boundary_failures, _boundary_checks])
	get_tree().quit(0 if _case_failures == 0 else 1)


## 用真实注册表（event_vm.json 解码条件 + EventRunner）在 N 与 N+1 各判一次，
## 证明每个结局的门控是严格大于，而不是 >=。
func _run_boundaries() -> int:
	var registry = load("res://game/ending_registry.gd").new()
	var failures := 0
	for row: Dictionary in BOUNDARY_ROWS:
		var values: Array = row["values"]
		var expect: Array = row["expect"]
		for index in values.size():
			var value := int(values[index])
			_state.create_session("阈值边界")
			var base: Dictionary = row["base"]
			for key: String in base.keys():
				var amount := value if (bool(row.get("all", false)) or key == str(row["field"])) else int(base[key])
				_state.add_stat(key, amount)
			for flag: Variant in row.get("flags", []):
				_state.add_flag(str(flag))
			var matches: PackedStringArray = registry.matching_ids(_state)
			var present := matches.has(str(row["ending"]))
			var selected := "(none)" if matches.is_empty() else str(matches[0])
			_boundary_checks += 1
			print("[ending-boundary] %s %s=%d -> present=%s selected=%s matches=%s" % [
				str(row["name"]), str(row["field"]), value, str(present), selected, str(matches)])
			if present != bool(expect[index]):
				failures += 1
				printerr("[ending-boundary] FAIL %s: %s=%d present=%s expected=%s" % [
					str(row["name"]), str(row["field"]), value, str(present), str(expect[index])])
	print("[ending-boundary] checks=%d failures=%d" % [_boundary_checks, failures])
	return failures


func _apply_case(case: Dictionary) -> void:
	_expected_ending = str(case["ending"])
	var registry = load("res://game/ending_registry.gd").new()
	_expected_title = str(registry.entry(_expected_ending).get("title", ""))
	_stat_target = str(case.get("stat", ""))
	_min_target = str(case.get("min", ""))
	_force_final = int(case.get("final", -1))
	_cap_target = int(case.get("cap", -1))
	_flow_target = str(case.get("flow", ""))
	_flow_last_day = int(case.get("flow_last_day", -1))
	_flow_first_day = int(case.get("flow_first_day", -1))
	_flow_first_all_day = int(case.get("flow_first_all_day", -1))
	_flow_day7_event068 = bool(case.get("day7_event068", false))
	_flow_day7_event044 = bool(case.get("day7_event044", false))
	_train_mode = str(case.get("train", ""))
	_train_target = int(case.get("train_target", 20))
	_train_focus = str(case.get("train_focus", ""))
	_flag18 = bool(case.get("flag18", false))


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if ok:
		print("[full-route] PASS ", message)
	else:
		_failures += 1
		printerr("[full-route] FAIL: ", message)


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _run() -> void:
	_state = get_tree().root.get_node_or_null("GameState")
	_data = get_tree().root.get_node_or_null("SceneData")
	var save: Node = get_tree().root.get_node_or_null("SaveSystem")
	_check(_state != null and _data != null and save != null, "自动加载 GameState/SceneData/SaveSystem")
	if _state == null or _data == null or save == null:
		_finish()
		return
	if not _state.stat_added.is_connected(_on_stat_added):
		_state.stat_added.connect(_on_stat_added)
		_state.flag_added.connect(_on_flag_added)

	if _multi:
		_apply_case(DEVICE_CASES[_case_index])
	else:
		_expected_ending = OS.get_environment("EXPECT_ENDING")
		if _expected_ending.is_empty():
			_expected_ending = "169_end10"
		var registry = load("res://game/ending_registry.gd").new()
		_expected_title = str(registry.entry(_expected_ending).get("title", ""))
		_stat_target = OS.get_environment("CASE_STAT")
		_min_target = OS.get_environment("CASE_MIN")
		_force_final = int(OS.get_environment("CASE_FINAL")) if OS.get_environment("CASE_FINAL").is_valid_int() else -1
		_cap_target = int(OS.get_environment("CASE_CAP")) if OS.get_environment("CASE_CAP").is_valid_int() else -1
		_flow_target = OS.get_environment("CASE_FLOW")
		_flow_last_day = int(OS.get_environment("CASE_FLOW_LAST_DAY")) if OS.get_environment("CASE_FLOW_LAST_DAY").is_valid_int() else -1
		_flow_first_day = int(OS.get_environment("CASE_FLOW_FIRST_DAY")) if OS.get_environment("CASE_FLOW_FIRST_DAY").is_valid_int() else -1
		_flow_first_all_day = int(OS.get_environment("CASE_FLOW_FIRST_ALL_DAY")) if OS.get_environment("CASE_FLOW_FIRST_ALL_DAY").is_valid_int() else -1
		_flow_day7_event068 = OS.get_environment("CASE_FLOW_DAY7_EVENT068") == "1"
		_flow_day7_event044 = OS.get_environment("CASE_FLOW_DAY7_EVENT044") == "1"
		_train_mode = OS.get_environment("CASE_TRAIN")
		_train_target = int(OS.get_environment("CASE_TRAIN_TARGET")) if OS.get_environment("CASE_TRAIN_TARGET").is_valid_int() else 20
		_train_focus = OS.get_environment("CASE_TRAIN_FOCUS")
		_flag18 = OS.get_environment("CASE_FLAG18") == "1"

	var shell: Control = load("res://touch_shell.tscn").instantiate()
	get_tree().root.add_child(shell)
	get_tree().current_scene = shell
	await _frames(4)
	if "--resume-ending" in OS.get_cmdline_user_args():
		await _verify_completed_continue(shell, _state.read_slot(AUTO_SLOT))
		_finish()
		return

	var start: Button = shell.get_node("%StartGame")
	var player_name: LineEdit = shell.get_node("%PlayerName")
	var start_record: Button = shell.get_node("%StartRecord")
	var title_wait := 0
	while start.text not in ["开始游戏", "继续游戏"] and title_wait < 30:
		title_wait += 1
		await _frames(2)
	if OS.get_environment("CASE_DEBUG") == "1":
		var auto_path := ProjectSettings.globalize_path("user://saves/auto.save")
		print("[full-route] title text=%s session=%s wait=%d auto=%s exists=%s" % [
			start.text, str(_state.has_session()), title_wait, auto_path,
			str(FileAccess.file_exists("user://saves/auto.save"))])
	_check(start.text in ["开始游戏", "继续游戏"], "标题显示开始/继续游戏")
	if start.text == "继续游戏":
		# A stale auto-save must not turn this into a continuation run.  Open the
		# real new-record page and overwrite the auto save with a fresh record.
		var new_record: Button = shell.get_node("%OpenNewRecord")
		_check(new_record.visible, "标题提供新建记录入口")
		new_record.pressed.emit()
	else:
		start.pressed.emit()
	await _frames(2)
	player_name.text = "全自然日程"
	shell._on_name_changed(player_name.text)
	start_record.pressed.emit()
	await _frames(12)
	var game: Control = get_tree().current_scene as Control
	_game = game
	_check(game != null and game.has_method("_start_day_flow"), "新建记录后进入真实 game.tscn")
	if game == null:
		_finish()
		return

	if game._op != null and game._op.visible:
		game._op.skip()
		await _frames(6)
	_check(game._vn != null and game._vn.scene_id == "prologue", "OP 后进入序章")
	var prologue_guard := 0
	while game._vn.scene_id == "prologue" and prologue_guard < 400:
		prologue_guard += 1
		game._vn._reveal()
		game._vn._advance()
		await _frames(1)
	_check(prologue_guard < 400 and game._day_flow != null, "序章跳转启动 Day1 DayFlow")
	_check(game._vn.scene_id == "vm_Event000", "Day1 首个事件为 Event000")

	var next_cold := 0
	var guard := 0
	var stall := 0
	var last_signature := ""
	while guard < 200000:
		guard += 1
		var snapshot: Dictionary = _state.snapshot()
		var day := int(snapshot.get("day", 0))
		if not _days_seen.has(day):
			_days_seen[day] = true
			print("[full-route] DAY %d period=%d flow=%s scene=%s" % [
				day, int(snapshot.get("period", 0)),
				str(_state.flow_state().get("day_name", "")), game._vn.scene_id,
			])

		if game._day_flow == null:
			if game._vn._end_overlay.visible:
				var title := str(game._vn._end_title.text)
				if day == 14 and (title == "第 14 天结束" or title.begins_with("尾声 ")):
					break
				_check(false, "第 %d 天结束卡异常：%s / %s" % [day, title, game._vn._end_body.text])
				_finish()
				return
			# 下一天启动可能在同一帧完成；稍等再看。
			await _frames(1)
			continue

		if game._vn._end_overlay.visible:
			_check(false, "第 %d 天在关卡内弹出结束卡：%s / %s" % [
				day, game._vn._end_title.text, game._vn._end_body.text])
			_finish()
			return

		if game._minigame.visible:
			await _complete_minigame(game)
			_minigames += 1
			stall = 0
			last_signature = ""
			continue

		if game._vn.has_choices():
			var options: Array = game._vn.choice_buttons()
			if options.is_empty():
				_check(false, "第 %d 天出现空选项框，scene=%s" % [day, game._vn.scene_id])
				_finish()
				return
			var wanted := 0
			var option_count := options.size()
			var current_node: Dictionary = {}
			var scene_nodes: Array = game._vn._scene.get("nodes", [])
			if game._vn.node_index >= 0 and game._vn.node_index < scene_nodes.size():
				current_node = scene_nodes[game._vn.node_index]
			if game._vn.scene_id == "vm_Event017_rfunc":
				# opt1「你想做发点心的打工吗？」是 SetEventFlag 18,1 的入口。
				wanted = 1 if _flag18 and option_count > 1 else 0
			elif current_node.get("training", false):
				var current: Dictionary = _state.snapshot()
				var choice := "rest"
				if _train_mode in ["intelligence", "trust", "affection"]:
					choice = _train_mode
				elif _train_mode == "balanced":
					var lowest := "intelligence"
					var lowest_value := 999999
					for key in ["intelligence", "trust", "affection"]:
						var value := int(current.get(key, 0))
						if value < lowest_value:
							lowest_value = value
							lowest = key
					if lowest_value < _train_target:
						choice = lowest
					elif not _train_focus.is_empty():
						choice = _train_focus
				var node_options: Array = current_node.get("options", [])
				for option_index in option_count:
					if option_index < node_options.size() and str(node_options[option_index].get("training", "")) == choice:
						wanted = option_index
						break
			elif _flag18 and day == 5 and game._vn._flow_choice:
				for option_index in option_count:
					if int(options[option_index].get_meta("flow_point", -1)) == 5:
						wanted = option_index
						break
			elif not _flow_target.is_empty() and game._vn._flow_choice and option_count >= 2:
				var flow_labels: Array = []
				for option_index in option_count:
					flow_labels.append(str(options[option_index].text))
				if OS.get_environment("CASE_DEBUG") == "1" and day == 13:
					print("[full-route] day13 flow labels=%s count=%d" % [str(flow_labels), option_count])
				var cards: Array = options
				var day7_event044 := (_flow_day7_event044 and day == 7
					and int(cards[0].get_meta("flow_point", -1)) == 6)
				var day7_event068 := (_flow_day7_event068 and day == 7
					and int(cards[0].get_meta("flow_point", -1)) == 2
					and int(cards[1].get_meta("flow_point", -1)) == 7)
				if day7_event044:
					wanted = 0
				elif day7_event068:
					wanted = 0
				elif not _flow_target.is_empty() and not _flow_first_seen and day == _flow_first_day:
					# Open the day with its first real point (e.g. Day13 -> Event074).
					wanted = 0
					_flow_first_seen = true
				elif day == _flow_last_day:
					wanted = option_count - 2
				elif day == _flow_first_all_day:
					wanted = 0
				elif _flow_target == "first":
					wanted = 0
				elif _flow_target == "middle" and day != _flow_last_day and option_count >= 3:
					wanted = 1
				else:
					# Last real point; DayFlow appends the skip entry last.
					wanted = option_count - 2
			elif not _stat_target.is_empty() and not game._vn._flow_choice:
				var current: Dictionary = _state.snapshot()
				var current_target := int(current.get(_stat_target, 0))
				if _stat_target == "min":
					var best_floor := -999
					for option_index in option_count:
						var option: Dictionary = game._vn._scene.get("nodes", [])[game._vn.node_index]["options"][option_index]
						var deltas := _option_stats(option, game._vn.scene_id)
						var floor := mini(mini(
							int(current.get("trust", 0)) + int(deltas.get("trust", 0)),
							int(current.get("intelligence", 0)) + int(deltas.get("intelligence", 0))),
							int(current.get("affection", 0)) + int(deltas.get("affection", 0)))
						if floor > best_floor:
							best_floor = floor
							wanted = option_index
				elif _cap_target >= 0 and current_target >= _cap_target:
					# Keep the capped stat in range: take the option that adds least.
					var floor_score := 999
					for option_index in option_count:
						var option: Dictionary = game._vn._scene.get("nodes", [])[game._vn.node_index]["options"][option_index]
						var score := _option_stat(option, game._vn.scene_id, _stat_target)
						if score < floor_score:
							floor_score = score
							wanted = option_index
				else:
					var best_score := -1
					for option_index in option_count:
						var option: Dictionary = game._vn._scene.get("nodes", [])[game._vn.node_index]["options"][option_index]
						var score := _option_stat(option, game._vn.scene_id, _stat_target)
						if score > best_score:
							best_score = score
							wanted = option_index
			elif not _min_target.is_empty() and not game._vn._flow_choice:
				var worst_score := 999
				for option_index in option_count:
					var option: Dictionary = game._vn._scene.get("nodes", [])[game._vn.node_index]["options"][option_index]
					var score := _option_stat(option, game._vn.scene_id, _min_target)
					if score < worst_score:
						worst_score = score
						wanted = option_index
			if _force_final >= 0 and day == 14 and game._vn.scene_id == "vm_Event087" and game._vn.node_index == 33:
				wanted = _force_final
			var scene_before := str(game._vn.scene_id)
			var observe: bool = bool(current_node.get("training", false)) \
				or scene_before == "vm_Event017_rfunc"
			var before_press: Dictionary = _state.snapshot()
			_press_choice(game, wanted)
			_choices += 1
			await _frames(2)
			if observe:
				_log_stat_source(current_node, wanted, before_press, scene_before)
			last_signature = ""
			stall = 0
			continue

		if next_cold < COLD_SPECS.size() and day == int(COLD_SPECS[next_cold]["day"]):
			game = await _cold_start(game, COLD_SPECS[next_cold])
			_game = game
			next_cold += 1
			last_signature = ""
			stall = 0
			continue

		var before := "%s:%d:%d" % [
			game._vn.scene_id, game._vn.node_index, game._vn.choice_buttons().size()]
		game._vn._reveal()
		game._vn._advance()
		_says += 1
		await _frames(1)
		var after := "%s:%d:%d" % [
			game._vn.scene_id, game._vn.node_index, game._vn.choice_buttons().size()]
		if after == before:
			stall += 1
		else:
			stall = 0
		if stall > 500:
			_check(false, "第 %d 天卡在 scene=%s node=%d（同一状态 500 次）" % [
				day, game._vn.scene_id, game._vn.node_index])
			_check(false, "flow 状态：%s" % str(_state.flow_state()))
			_finish()
			return

	_check(guard < 200000, "自然路线在 %d 步内到达第 14 天结束" % guard)
	_check(int(_state.snapshot().get("day", 0)) == 14, "结束状态停在第 14 天")
	var ending_ids: PackedStringArray = _state.snapshot().get("endings", PackedStringArray())
	_check(ending_ids.size() == 1 and ending_ids.has(_expected_ending),
		"Day14 只记录预期尾声 %s（实际 %s）" % [_expected_ending, str(ending_ids)])
	_check(_state.has_ending(_expected_ending), "结局回顾记录 %s" % _expected_ending)
	_check(str(game._vn._end_title.text) == _expected_title,
		"Day14 结束卡标题为 %s" % _expected_title)
	_check(_state.flow_state().is_empty(), "第 14 天结束后清除 flow 状态")
	_check(str(_state.position().get("scene", "")) == "vm_day14_flow", "结束位置指向 Day14 日程")
	_check(next_cold == COLD_SPECS.size(), "两次中途冷启动均已执行")
	for day in range(1, 15):
		_check(_days_seen.has(day), "实际到达第 %d 天" % day)
	# 育成（Day2–Day14 每日 +5，可休息）与早操（Event300 AddParam）都必须真实写入。
	_check(_training_choices == 13, "Day2–Day14 共 13 次育成选择（实际 %d）" % _training_choices)
	_event_points = _all_points - _growth_points
	_event_stat_writes = _all_stat_writes - _training_writes
	_check(_event_points >= 1, "事件 VM 属性写入在路线中发生（合计 +%d）" % _event_points)
	_check(_event300_int == 2, "Event300 早操/答对成长 intelligence +2 实际写入（实际 %+d）" % _event300_int)
	print("[route-growth-summary] training_choices=%d training_growth=%+d event_writes=%d event_growth=%+d all_writes=%d flag18_writes=%d" % [
		_training_choices, _growth_points, _event_stat_writes, _event_points, _all_stat_writes, _flag18_writes])
	if _flag18:
		_check(_flag18_writes == 1, "CASE_FLAG18 路线 flag_18 写入一次（实际 %d）" % _flag18_writes)
	var completed: Dictionary = _state.read_slot(AUTO_SLOT)
	_check(completed.get("presentation", {}).get("ending_id") == _expected_ending,
		"显示结束卡时自动档已记录本次尾声")
	game._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_check(_state.read_slot(AUTO_SLOT) == completed, "结束卡切后台保留通关存档")
	var back: Button = game._vn._end_overlay.find_child("ReturnToTitle", true, false)
	_check(back != null and back.is_visible_in_tree(), "结束卡的保存返回按钮可见")
	if back != null:
		back.pressed.emit()
		await _frames(10)
		await _verify_completed_continue(get_tree().current_scene, completed)
	print("[full-route] summary days=%d says=%d choices=%d minigames=%d cold_starts=%d" % [
		_days_seen.size(), _says, _choices, _minigames, next_cold])
	if OS.get_environment("CASE_DEBUG") == "1":
		var snap: Dictionary = _state.snapshot()
		print("[full-route] debug trust=%d int=%d aff=%d flags=%s" % [
			int(snap.get("trust", 0)), int(snap.get("intelligence", 0)),
			int(snap.get("affection", 0)), str(snap.get("flags", []))])
	_finish()


func _verify_completed_continue(shell: Node, completed: Dictionary) -> void:
	var button: Button = shell.get_node_or_null("%StartGame")
	_check(button != null and button.text == "继续游戏", "通关后标题提供继续游戏")
	if button == null or button.text != "继续游戏":
		return
	_check(completed.get("presentation", {}).get("ending_id") == _expected_ending
		and _state.read_slot(AUTO_SLOT) == completed, "标题仍持有完整的通关自动档")
	button.pressed.emit()
	await _frames(12)
	var resumed: Control = get_tree().current_scene as Control
	_check(resumed != null and resumed.has_method("_on_day_flow_finished"), "继续游戏进入游戏画面")
	if resumed == null or not resumed.has_method("_on_day_flow_finished"):
		return
	_check(resumed._day_flow == null and resumed._vn._end_overlay.visible
		and resumed._vn._end_title.text == _expected_title, "继续游戏直接显示同一尾声")
	_check(_state.snapshot() == completed, "恢复尾声不重跑事件、不重复结算奖励")


func _cold_start(game: Control, spec: Dictionary) -> Control:
	var target_node := int(spec.get("node", 5))
	var saved_scene := str(game._vn.scene_id)
	var saved_flow_before: Dictionary = _state.flow_state().duplicate(true)
	await _advance_to_node(game, target_node)
	var saved_node := int(game._vn.node_index)
	_check(game._vn.scene_id == saved_scene and saved_node >= target_node,
		"第 %d 天事件 %s 推进到节点 %d" % [int(spec.day), saved_scene, saved_node])
	game._vn.checkpoint()
	await _frames(2)
	var disk: Dictionary = _state.read_slot(AUTO_SLOT)
	var disk_flow: Dictionary = disk.get("flow", {})
	_check(str(disk_flow.get("event_scene", "")) == saved_scene
		and int(disk_flow.get("event_node", -1)) == saved_node,
		"第 %d 天自动档保存事件 %s 节点 %d" % [int(spec.day), saved_scene, saved_node])
	_check(str(disk_flow.get("day_name", "")) == "day%02d" % int(spec.day),
		"第 %d 天自动档保存 day_name" % int(spec.day))
	game._exit_to_title()
	await _frames(10)
	var title: Control = get_tree().current_scene as Control
	var continue_button: Button = title.get_node("%StartGame")
	_check(continue_button.text == "继续游戏", "第 %d 天冷启动标题显示继续游戏" % int(spec.day))
	continue_button.pressed.emit()
	await _frames(12)
	var resumed: Control = get_tree().current_scene as Control
	_check(resumed != null and resumed._vn.scene_id == saved_scene
		and resumed._vn.node_index == saved_node,
		"第 %d 天冷启动恢复到 %s 节点 %d" % [int(spec.day), saved_scene, saved_node])
	_check(resumed._day_flow != null and resumed._day_flow.is_active(),
		"第 %d 天冷启动恢复 DayFlow" % int(spec.day))
	_check(str(_state.flow_state().get("day_name", "")) == "day%02d" % int(spec.day),
		"第 %d 天冷启动恢复 day_name" % int(spec.day))
	_check(int(_state.snapshot().get("day", 0)) == int(spec.day),
		"第 %d 天冷启动恢复日期" % int(spec.day))
	if str(saved_flow_before.get("day_name", "")) != str(_state.flow_state().get("day_name", "")):
		_check(false, "冷启动前后 day_name 不一致")
	return resumed


func _advance_to_node(game: Control, target: int) -> void:
	var scene := str(game._vn.scene_id)
	var guard := 0
	while game._vn.scene_id == scene and game._vn.node_index < target and guard < 120:
		guard += 1
		if game._minigame.visible or game._vn.has_choices() or game._vn._end_overlay.visible:
			return
		game._vn._reveal()
		game._vn._advance()
		await _frames(1)


func _option_stat(option: Dictionary, scene_id: String, stat: String) -> int:
	var nodes: Array = _data.scene(scene_id).get("nodes", [])
	var index := int(option.get("node", 0))
	var total := 0
	var seen: Dictionary = {}
	var guard := 0
	while guard < 40 and index >= 0 and index < nodes.size() and not seen.has(index):
		guard += 1
		seen[index] = true
		var node: Dictionary = nodes[index]
		if stat == "total" and node.has("stat"):
			total += int(node.get("delta", 0))
		elif str(node.get("stat", "")) == stat:
			total += int(node.get("delta", 0))
		var kind := str(node.get("type", ""))
		if kind == "jump":
			index = int(node.get("node", index + 1))
			continue
		if kind in ["branch", "choice", "end", "minigame", "map"]:
			break
		index += 1
	return total


func _option_stats(option: Dictionary, scene_id: String) -> Dictionary:
	var nodes: Array = _data.scene(scene_id).get("nodes", [])
	var index := int(option.get("node", 0))
	var result: Dictionary = {"trust": 0, "intelligence": 0, "affection": 0}
	var seen: Dictionary = {}
	var guard := 0
	while guard < 40 and index >= 0 and index < nodes.size() and not seen.has(index):
		guard += 1
		seen[index] = true
		var node: Dictionary = nodes[index]
		var stat := str(node.get("stat", ""))
		if result.has(stat):
			result[stat] = int(result[stat]) + int(node.get("delta", 0))
		var kind := str(node.get("type", ""))
		if kind == "jump":
			index = int(node.get("node", index + 1))
			continue
		if kind in ["branch", "choice", "end", "minigame", "map"]:
			break
		index += 1
	return result


func _complete_minigame(game: Control) -> void:
	var engine: RefCounted = game._minigame._engine
	for round_index in 2:
		for _i in 8:
			engine.advance(engine.beat_duration())
		engine.advance(MinigameEngine.READY_SECONDS)
		for _i in 8:
			engine.submit(engine.current_expected())
		if round_index == 0:
			engine.next_round()
	_check(engine.perfect(), "小游戏真实引擎完成 16/16")
	game._minigame._continue()
	await _frames(5)


func _stat_snapshot(snap: Dictionary) -> String:
	return str({"trust": int(snap.get("trust", 0)),
		"intelligence": int(snap.get("intelligence", 0)),
		"affection": int(snap.get("affection", 0))})


func _stat_deltas(before: Dictionary, after: Dictionary) -> Dictionary:
	var deltas := {}
	for key in ["trust", "intelligence", "affection"]:
		var delta := int(after.get(key, 0)) - int(before.get(key, 0))
		if delta != 0:
			deltas[key] = delta
	return deltas


## 观察 GameState 的真实属性写入：打印每次写入的字段/增量/前后值。
func _on_stat_added(key: String, delta: int, before: int, after: int) -> void:
	_all_stat_writes += 1
	_all_points += delta
	var scene_id := ""
	if _game != null and _game._vn != null:
		scene_id = str(_game._vn.scene_id)
	print("[route-stat-write] scene=%s key=%s delta=%+d before=%d after=%d" % [
		scene_id, key, delta, before, after])
	if scene_id == "vm_DailyTraining":
		_training_writes += 1
	if scene_id == "vm_Event300" and key == "intelligence":
		_event300_int += delta


func _on_flag_added(flag: String) -> void:
	if flag != "flag_18":
		return
	_flag18_writes += 1
	var scene_id := ""
	if _game != null and _game._vn != null:
		scene_id = str(_game._vn.scene_id)
	print("[route-flag] scene=%s option_set_flag_18 source=GameState.add_flag" % scene_id)


## 记录育成选择与 flag_18 选项的实际写入值，并校验增量与来源一致。
func _log_stat_source(node: Dictionary, wanted: int, before: Dictionary, scene_id: String) -> void:
	var after: Dictionary = _state.snapshot()
	if node.get("training", false):
		var options: Array = node.get("options", [])
		var choice := ""
		if wanted >= 0 and wanted < options.size():
			choice = str(options[wanted].get("training", ""))
		var deltas := _stat_deltas(before, after)
		var gained := int(deltas.get(choice, 0))
		var expected := 0 if choice == "rest" else (3 if scene_id == "day1_morning" else 5)
		_growth_points += gained
		_training_choices += 1
		print("[route-growth] scene=%s choice=%s before=%s after=%s delta=%s" % [
			scene_id, choice, _stat_snapshot(before), _stat_snapshot(after), str(deltas)])
		_check(gained == expected,
			"%s %s 成长 +%d（期望 +%d）" % [scene_id, choice, gained, expected])


func _press_choice(game: Control, index: int) -> void:
	var buttons: Array = game._vn.choice_buttons()
	_check(index >= 0 and index < buttons.size(), "选项卡存在第 %d 项" % index)
	if index >= 0 and index < buttons.size():
		buttons[index].pressed.emit()


func _finish() -> void:
	print("[full-route] checks=%d failures=%d" % [_checks, _failures])
	if _failures == 0:
		print("FULL_ROUTE_OK")
	else:
		print("FULL_ROUTE_FAILED")
	if _multi:
		return
	get_tree().quit(0 if _failures == 0 else 1)
