extends SceneTree
## 路线衔接回归。使用空 APPDATA，避免覆盖真实自动存档。
## godot --headless --fixed-fps 60 --path port --script res://verify/story_continuity_probe.gd

const GAME_PATH := "res://game/game.tscn"
const EVENT302 := "vm_Event302"
const NEXT_DAY4_EVENT := "vm_Smo04"
const FIXTURE_FLOW := "vm_qa_continuity_flow"
const FIXTURE_EVENT := "qa_continuity_minigame"
const FIXTURE_JUMP := "qa_continuity_after_jump"
const FIXTURE_NEXT := "qa_continuity_next_event"
const FIRST_STAGE := ["01_bg", "BG_motoheya_m"]
const NEXT_STAGE := ["01_bg", "BG_minoheya"]

var _state: Node
var _data: Node
var _checks := 0
var _failures := 0
var _completed_day4 := false
var _completed_fixture := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_state = root.get_node("GameState")
	_data = root.get_node("SceneData")
	var save_system: Node = root.get_node("SaveSystem")
	if save_system.has_slot(0):
		printerr("[story-continuity] 使用已有自动档的运行目录，请设置独立 APPDATA。")
		quit(1)
		return
	await _check_day4_branch()
	_install_fixture()
	await _check_minigame_and_scene_jump()
	_check(_completed_day4 and _completed_fixture, "两条衔接回归均运行到终点")
	print("[story-continuity] checks=%d failures=%d" % [_checks, _failures])
	if _failures == 0:
		print("STORY_CONTINUITY_OK")
	quit(0 if _failures == 0 else 1)


func _check_day4_branch() -> void:
	var game := await _open_test_game("第 4 天分支", "vm_day04_flow")
	if game == null:
		return
	var vn: Control = game._vn
	for _step in 120:
		if vn.scene_id == EVENT302 and vn.has_choices() and not vn._flow_choice:
			break
		if vn.has_choices():
			var index := 0
			if vn._flow_choice and int(_state.schedule().period) == 0:
				index = vn.choice_buttons().size() - 1
			_choose(vn, index)
		else:
			_advance(vn)
		await process_frame
	if not _check(vn.scene_id == EVENT302 and vn.has_choices() and not vn._flow_choice,
			"第 4 天从日程和地点选择进入 Event302"):
		return
	_choose(vn, 1)
	var before_fork := "vm_say:0e3ff"
	for _step in 20:
		if vn._node.get("id") == before_fork or vn.scene_id != EVENT302:
			break
		_advance(vn)
	if not _check(vn._node.get("id") == before_fork, "第二个选择到达 Event302 分叉前的台词"):
		return
	_check(vn.checkpoint() == OK, "分叉前自动存档成功")
	var saved: Dictionary = _state.read_slot(0)
	var presentation: Dictionary = saved.get("presentation", {})
	_check(saved.get("node_id") == before_fork and presentation.get("vm_arg1") == 1,
		"自动档保存同一句对白和选择参数")
	_advance(vn)
	var continuous_id := str(vn._node.get("id", ""))
	_check(vn.scene_id == NEXT_DAY4_EVENT and not continuous_id.is_empty(),
		"连续游玩进入第 4 天后续日程事件")
	_check(_state.checkpoint(saved) == OK, "从同一个分叉前检查点重跑")
	game = await _continue_from_title(game)
	if game == null:
		return
	vn = game._vn
	_check(vn.scene_id == EVENT302 and vn._node.get("id") == before_fork and vn._vm_arg1 == 1,
		"标题继续恢复分叉前的台词和选择参数")
	_advance(vn)
	_check(vn.scene_id == NEXT_DAY4_EVENT and vn._node.get("id") == continuous_id,
		"续玩和连续游玩进入同一条剧情")
	var flow: Dictionary = _state.read_slot(0).get("flow", {})
	_check(flow.get("event_scene") == NEXT_DAY4_EVENT and flow.get("event_node_id") == continuous_id,
		"后续日程事件成为新的存档位置")
	_completed_day4 = true


func _install_fixture() -> void:
	_data.scenes[FIXTURE_FLOW] = {
		"kind": "day_flow", "day": 1,
		"flow": {"blocks": [{"ops": [
			{"op": "event", "scene": FIXTURE_EVENT},
			{"op": "event", "scene": FIXTURE_NEXT},
		], "next": 1}]},
	}
	_data.scenes[FIXTURE_EVENT] = {"kind": "vn", "nodes": [
		{"id": "choice", "type": "choice", "options": [
			{"text": "另一条路线", "node": 1, "vm_arg1": 0},
			{"text": "进入晨练", "node": 2, "vm_arg1": 2},
		]},
		{"id": "other-route", "type": "say", "text": "另一条路线。"},
		{"id": "before-minigame", "type": "say", "text": "准备晨练。", "background": FIRST_STAGE, "bgm": "B17"},
		{"id": "skip-other-cue", "type": "jump", "node": 5},
		{"id": "skipped-cue", "type": "say", "text": "没有经过这句。", "background": NEXT_STAGE, "bgm": "B15"},
		{"id": "minigame", "type": "minigame", "mode": "morning_exercise", "level": 2,
			"on_win": {"scene": FIXTURE_EVENT, "node": 6}},
		{"id": "after-minigame", "type": "say", "text": "继续此前的场景。"},
		{"id": "minigame-with-new-cue", "type": "minigame", "mode": "morning_exercise", "level": 2,
			"on_win": {"scene": FIXTURE_EVENT, "node": 8}},
		{"id": "new-cue", "type": "say", "text": "切换演出。", "background": NEXT_STAGE, "bgm": "B15"},
		{"id": "jump-to-vn", "type": "jump", "scene": FIXTURE_JUMP},
	]}
	_data.scenes[FIXTURE_JUMP] = {"kind": "vn", "nodes": [
		{"id": "after-jump", "type": "say", "text": "同一日程事件的另一个场景。"},
		{"id": "finish-subscene", "type": "end"},
	]}
	_data.scenes[FIXTURE_NEXT] = {"kind": "vn", "nodes": [
		{"id": "next-event", "type": "say", "text": "开始下一个日程事件。"},
	]}
	_data._index_node_ids()


func _check_minigame_and_scene_jump() -> void:
	var game := await _open_test_game("晨练场景衔接", FIXTURE_FLOW)
	if game == null:
		return
	var vn: Control = game._vn
	if not _check(vn.scene_id == FIXTURE_EVENT and vn.has_choices(),
			"日程控制器显示测试剧情选项"):
		return
	_choose(vn, 1)
	_advance(vn)
	if not _check(game._minigame.visible, "剧情通过真实入口打开晨练"):
		return
	var seed := int(game._minigame.current_seed())
	var presentation: Dictionary = _state.read_slot(0).get("presentation", {})
	_check(presentation.get("stage") == FIRST_STAGE and presentation.get("bgm") == "B17"
		and presentation.get("vm_arg1") == 2 and presentation.get("minigame_seed") == seed,
		"晨练节点保存正确的背景、音乐、分支参数和题目种子")
	game = await _continue_from_title(game)
	if game == null:
		return
	vn = game._vn
	if not _check(game._minigame.visible and game._minigame.current_seed() == seed,
			"读档实际回到同一个晨练题目"):
		return
	_check(_presentation_matches(vn, FIRST_STAGE, "B17", 2), "读取晨练档时恢复实际走过的演出")
	if not await _complete_minigame(game):
		return
	_check(vn.scene_id == FIXTURE_EVENT and vn._node.get("id") == "after-minigame"
		and _presentation_matches(vn, FIRST_STAGE, "B17", 2),
		"晨练结算回同一场景，延续背景、音乐和选择参数")
	var after: Dictionary = _state.read_slot(0)
	_check(after.get("node_id") == "after-minigame" and after.get("exercise_score") == 16,
		"晨练成绩与回到剧情的位置一起持久化")
	_advance(vn)
	if not _check(game._minigame.visible, "进入下一场晨练") or not await _complete_minigame(game):
		return
	_check(vn._node.get("id") == "new-cue" and _presentation_matches(vn, NEXT_STAGE, "B15", 2),
		"下一场晨练结束后，回到的节点显式指定新背景和音乐时，以新演出为准")
	_advance(vn)
	_check(vn.scene_id == FIXTURE_JUMP and _state.flow_state().get("event_scene") == FIXTURE_JUMP,
		"日程内部跨场景跳转后跟踪当前剧情")
	game = await _continue_from_title(game)
	if game == null:
		return
	vn = game._vn
	_check(vn.scene_id == FIXTURE_JUMP and vn._node.get("id") == "after-jump",
		"读档恢复跳转后的场景与节点")
	_advance(vn)
	_check(vn.scene_id == FIXTURE_NEXT and _state.flow_state().get("event_scene") == FIXTURE_NEXT,
		"跳转后的剧情结束后返回日程并启动下一事件")
	_completed_fixture = true


func _complete_minigame(game: Control) -> bool:
	var engine: RefCounted = game._minigame._engine
	for round_index in 2:
		for _beat in 8:
			engine.advance(engine.beat_duration())
		engine.advance(MinigameEngine.READY_SECONDS)
		for _beat in 8:
			game._minigame._buttons[engine.current_expected()].pressed.emit()
		if round_index == 0:
			engine.next_round()
	if not _check(engine.perfect() and game._minigame._continue_button.is_visible_in_tree(),
			"通过晨练动作按钮完成并显示结算"):
		return false
	game._minigame._continue_button.pressed.emit()
	await process_frame
	return true


func _open_test_game(name: String, scene: String) -> Control:
	if not _check(_state.create_session(name) == OK, "建立独立测试档 %s" % name):
		return null
	_state.set_position(scene, 0)
	if not _check(change_scene_to_file(GAME_PATH) == OK, "打开真实游戏控制器"):
		return null
	await _frames(3)
	var game := current_scene as Control
	if not _check(game != null and game.has_method("_start_day_flow") and game._vn != null, "游戏控制器加载剧情界面"):
		return null
	return game


func _continue_from_title(game: Control) -> Control:
	_state._progress = {}
	game._exit_to_title()
	await _frames(4)
	var button := current_scene.get_node_or_null("%StartGame") as Button
	if not _check(button != null and button.text == "继续游戏", "返回标题后从磁盘显示继续游戏"):
		return null
	button.pressed.emit()
	await _frames(4)
	var resumed: Control = current_scene as Control
	if not _check(resumed != null and resumed.has_method("_start_day_flow") and resumed._vn != null, "继续游戏重新创建控制器"):
		return null
	return resumed


func _frames(count: int) -> void:
	for _frame in count:
		await process_frame


func _advance(vn: Control) -> void:
	vn._reveal()
	vn._advance()


func _choose(vn: Control, index: int) -> void:
	var button: Button = vn.choice_buttons()[index]
	button.pressed.emit()


func _presentation_matches(vn: Control, stage: Array, bgm: String, arg1: int) -> bool:
	var current: Dictionary = vn.presentation_snapshot()
	return current.get("stage") == stage and current.get("bgm") == bgm and current.get("vm_arg1") == arg1


func _check(success: bool, message: String) -> bool:
	_checks += 1
	if success:
		print("[story-continuity] PASS ", message)
	else:
		_failures += 1
		printerr("[story-continuity] FAIL ", message)
	return success
