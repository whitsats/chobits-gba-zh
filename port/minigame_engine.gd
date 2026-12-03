class_name MinigameEngine
extends RefCounted
## 方案 A 节拍记忆引擎：Lv 1–20，每级 2 组 × 8 拍 = 16 拍。
## 纯逻辑，不依赖场景树，便于无头测试与 UI 复用。

signal event_occurred(event: String, action: int)

const ROUNDS := 2
const BEATS_PER_ROUND := 8
const TOTAL_BEATS := ROUNDS * BEATS_PER_ROUND
const PRACTICE_SEQUENCE := [0, 1, 1, 0]
## 两组累计命中超过 12 拍达标，与满分判定分开。
const PASSING_SCORE := 13
const ROUND_BREAK_SECONDS := 1.2
const READY_SECONDS := 0.85

## 8 个动作槽位：颜色、动作与左右手分区固定绑定，不出现任何 GBA 按键字样。
const ACTION_DEFS := [
	{"id": 0, "label": "拍手", "color": Color(0.98, 0.44, 0.66), "side": "right", "slot": 0},
	{"id": 1, "label": "蹲跳", "color": Color(0.36, 0.74, 0.98), "side": "left", "slot": 0},
	{"id": 2, "label": "左倾", "color": Color(0.98, 0.72, 0.30), "side": "left", "slot": 1},
	{"id": 3, "label": "右倾", "color": Color(0.36, 0.82, 0.52), "side": "right", "slot": 1},
	{"id": 4, "label": "旋转", "color": Color(0.98, 0.86, 0.32), "side": "right", "slot": 3},
	{"id": 5, "label": "点地", "color": Color(0.68, 0.50, 0.96), "side": "left", "slot": 2},
	{"id": 6, "label": "左滑", "color": Color(0.98, 0.55, 0.42), "side": "left", "slot": 3},
	{"id": 7, "label": "右滑", "color": Color(0.32, 0.82, 0.80), "side": "right", "slot": 2},
]

const MODES := {
	"morning_exercise": {"title": "醒神操", "sprite_prefix": "hideki"},
	"sumomo_dance": {"title": "丝茉茉舞", "sprite_prefix": "sumomo"},
}

enum Phase { IDLE, DEMO, INPUT, ROUND_BREAK, DONE, READY }
enum BeatResult { PENDING, HIT, WRONG, TIMEOUT }

var level := 1
var mode := "morning_exercise"
var phase := Phase.IDLE
var sequence := PackedInt32Array()
var hits := PackedByteArray()
var beat_results := PackedByteArray()
var round_count := ROUNDS
var beats_in_round := BEATS_PER_ROUND
var round_index := 0
var beat_index := 0
var beat_time := 0.0
var demo_revealed := 0
var last_event := ""
var seed_value := 0

var _rng := RandomNumberGenerator.new()


static func action_count(for_level: int) -> int:
	var value := clampi(for_level, 1, 20)
	if value <= 3:
		return 2
	if value <= 6:
		return 4
	if value <= 9:
		return 6
	return 8


static func beat_seconds(for_level: int) -> float:
	var value := clampi(for_level, 1, 20)
	return lerpf(0.55, 0.28, float(value - 1) / 19.0)


static func mode_title(for_mode: String) -> String:
	return str(MODES.get(for_mode, MODES["morning_exercise"])["title"])


static func visible_actions(for_level: int) -> Array[int]:
	var out: Array[int] = []
	for i in action_count(for_level):
		out.append(i)
	return out


func configure(for_level: int, for_mode: String, for_seed: int = 0, practice := false) -> void:
	level = clampi(for_level, 1, 20)
	mode = for_mode if MODES.has(for_mode) else "morning_exercise"
	seed_value = for_seed
	_rng.seed = for_seed
	round_count = 1 if practice else ROUNDS
	beats_in_round = PRACTICE_SEQUENCE.size() if practice else BEATS_PER_ROUND
	var total := round_count * beats_in_round
	if practice:
		sequence = PackedInt32Array(PRACTICE_SEQUENCE)
	else:
		var actions := visible_actions(level)
		sequence.resize(total)
		for i in total:
			sequence[i] = actions[_rng.randi_range(0, actions.size() - 1)]
	hits.resize(total)
	hits.fill(0)
	beat_results.resize(total)
	beat_results.fill(BeatResult.PENDING)
	round_index = 0
	beat_index = 0
	beat_time = 0.0
	demo_revealed = 0
	phase = Phase.IDLE
	last_event = ""


func start() -> void:
	hits.fill(0)
	beat_results.fill(BeatResult.PENDING)
	round_index = 0
	beat_index = 0
	beat_time = 0.0
	demo_revealed = 1
	phase = Phase.DEMO
	_emit_event("demo", demo_action())


func beat_duration() -> float:
	return beat_seconds(level)


func global_index() -> int:
	return clampi(round_index * beats_in_round + beat_index, 0, sequence.size() - 1)


func demo_action() -> int:
	if sequence.is_empty():
		return -1
	return sequence[round_index * beats_in_round + mini(beat_index, beats_in_round - 1)]


func current_expected() -> int:
	if phase != Phase.INPUT or sequence.is_empty():
		return -1
	return sequence[global_index()]


func score() -> int:
	var total := 0
	for value in hits:
		total += value
	return total


func round_score() -> int:
	var total := 0
	for i in beats_in_round:
		total += hits[round_index * beats_in_round + i]
	return total


func perfect() -> bool:
	return not sequence.is_empty() and score() == sequence.size()


func advance(delta: float) -> void:
	match phase:
		Phase.DEMO:
			beat_time += delta
			var duration := beat_duration()
			while beat_time >= duration and beat_index < beats_in_round:
				beat_time -= duration
				beat_index += 1
				demo_revealed = mini(beat_index + 1, beats_in_round)
				if beat_index < beats_in_round:
					_emit_event("demo_beat", demo_action())
			if beat_index >= beats_in_round:
				phase = Phase.READY
				beat_index = 0
				beat_time = 0.0
				_emit_event("ready")
		Phase.READY:
			beat_time += delta
			if beat_time >= READY_SECONDS:
				phase = Phase.INPUT
				beat_time = 0.0
				_emit_event("input_start")
		Phase.INPUT:
			beat_time += delta
			if beat_time >= beat_duration():
				_record_beat(BeatResult.TIMEOUT, "timeout")
		Phase.ROUND_BREAK:
			beat_time += delta
			if beat_time >= ROUND_BREAK_SECONDS:
				next_round()


func submit(action: int) -> String:
	if phase != Phase.INPUT:
		return "ignored"
	var expected := current_expected()
	var hit := action == expected
	var result := "hit" if hit else "miss"
	_record_beat(BeatResult.HIT if hit else BeatResult.WRONG, result, action)
	return result


func _record_beat(grade: BeatResult, event: String, action := -1) -> void:
	var index := global_index()
	hits[index] = int(grade == BeatResult.HIT)
	beat_results[index] = grade
	beat_time = 0.0
	beat_index += 1
	_emit_event(event, action)
	if beat_index >= beats_in_round:
		_end_round()


func next_round() -> void:
	if round_index >= round_count - 1:
		phase = Phase.DONE
		return
	round_index += 1
	beat_index = 0
	beat_time = 0.0
	demo_revealed = 1
	phase = Phase.DEMO
	_emit_event("demo", demo_action())


func _end_round() -> void:
	if round_index >= round_count - 1:
		phase = Phase.DONE
		_emit_event("done")
	else:
		phase = Phase.ROUND_BREAK
		beat_time = 0.0
		_emit_event("round_break")


func _emit_event(event: String, action := -1) -> void:
	last_event = event
	event_occurred.emit(event, action)
