extends Node
## 剧本/场景数据：启动时读取 script_corpus.json 与 scenes.json，供 VN、地图与测试共用。

const CORPUS_PATH := "res://data/script_corpus.json"
const SCENES_PATH := "res://data/scenes.json"
const LEGACY_MAP_PATH := "res://data/legacy_nodes_v1.json"
const ACTION_MAP_LAYOUT_PATH := "res://data/action_map_layout.json"
const DEFAULT_PLAYER_NAME := "本须和秀树"

var lines: Dictionary = {}
var scenes: Dictionary = {}
var maps: Dictionary = {}
var speakers: Dictionary = {}
var ui: Dictionary = {}
var start_scene := ""
var stats: Dictionary = {}
var content_version := 0
## scene_id -> {node_id: node_index}，用于把存档里的稳定节点 ID 解析回当前数组位置。
var node_ids: Dictionary = {}
## scene_id -> [node_id]，按数组下标反查，避免每次推进都遍历整张表。
var node_id_list: Dictionary = {}
## 内容版本 1 冻结的 scene_id -> [node_id]，只服务没有 node_id 的旧档。
var legacy_node_ids: Dictionary = {}
var load_error := ""


func _ready() -> void:
	reload()


func reload() -> void:
	lines.clear()
	scenes.clear()
	maps.clear()
	speakers.clear()
	ui.clear()
	start_scene = ""
	stats.clear()
	content_version = 0
	node_ids.clear()
	node_id_list.clear()
	legacy_node_ids.clear()
	load_error = ""
	var corpus: Variant = _read_json(CORPUS_PATH)
	if corpus is Dictionary:
		stats = corpus.get("stats", {})
		var rows: Variant = corpus.get("lines", [])
		if rows is Array:
			for raw: Variant in rows:
				if raw is Dictionary and raw.has("id"):
					lines[str(raw["id"])] = raw
	else:
		load_error = "无法读取 " + CORPUS_PATH
		return
	var script: Variant = _read_json(SCENES_PATH)
	if script is Dictionary:
		scenes = script.get("scenes", {})
		maps = script.get("maps", {})
		speakers = script.get("speakers", {})
		ui = script.get("ui", {})
		start_scene = str(script.get("start", ""))
		content_version = int(script.get("content_version", 0))
		_index_node_ids()
		var legacy: Variant = _read_json(LEGACY_MAP_PATH)
		if legacy is Dictionary:
			var legacy_scenes: Variant = (legacy as Dictionary).get("scenes", {})
			if legacy_scenes is Dictionary:
				legacy_node_ids = legacy_scenes
	else:
		load_error = "无法读取 " + SCENES_PATH


func line(id: String) -> Dictionary:
	var value: Variant = lines.get(id, {})
	return value if value is Dictionary else {}


func text(id: String) -> String:
	var row := line(id)
	if row.is_empty():
		# 缺 key 是数据错误，必须显式暴露，不能悄悄退回日文。
		push_error("[scene-data] 缺少台词 id=%s" % id)
		return "［缺少台词 %s］" % id
	var zh := str(row.get("zh", ""))
	if zh.is_empty():
		# 原版有 1 个空槽；运行时应显示缺译标记，而不是把日文原文混进来。
		return "［缺少译文 %s］" % id
	return clean_text(zh)


func speaker_config(name: String) -> Dictionary:
	var value: Variant = speakers.get(name, {})
	return value if value is Dictionary else {}


func scene(id: String) -> Dictionary:
	var value: Variant = scenes.get(id, {})
	return value if value is Dictionary else {}


func _index_node_ids() -> void:
	node_ids.clear()
	node_id_list.clear()
	for scene_key: Variant in scenes.keys():
		var scene_id := str(scene_key)
		var scene_value: Variant = scenes[scene_key]
		if not scene_value is Dictionary:
			continue
		var table: Dictionary = {}
		var ids: Array[String] = []
		var nodes: Variant = (scene_value as Dictionary).get("nodes", [])
		if nodes is Array:
			for index in (nodes as Array).size():
				var node: Variant = (nodes as Array)[index]
				var node_id := ""
				if node is Dictionary:
					node_id = str((node as Dictionary).get("id", ""))
					if not node_id.is_empty():
						table[node_id] = index
				ids.append(node_id)
		node_ids[scene_id] = table
		node_id_list[scene_id] = ids


## 旧档没有 node_id 时按冻结的 v1 下标表迁移；即使后来在场景前部插入节点，也仍指向原台词。
func legacy_node_id_at(scene_id: String, index: int) -> String:
	var rows: Variant = legacy_node_ids.get(scene_id, [])
	if not rows is Array or index < 0 or index >= (rows as Array).size():
		return ""
	return str((rows as Array)[index])


func node_id_at(scene_id: String, index: int) -> String:
	var rows: Variant = node_id_list.get(scene_id, [])
	if not rows is Array or index < 0 or index >= (rows as Array).size():
		return ""
	return str((rows as Array)[index])


func index_of_node(scene_id: String, node_id: String) -> int:
	if node_id.is_empty():
		return -1
	var table: Variant = node_ids.get(scene_id, {})
	if not table is Dictionary or not (table as Dictionary).has(node_id):
		return -1
	return int((table as Dictionary)[node_id])


## 优先用稳定节点 ID 定位；旧档没有 ID 或 ID 失效时退回保存时的数组下标。
func resolve_node(scene_id: String, node_id: String, fallback_index: int) -> int:
	var resolved := index_of_node(scene_id, node_id)
	if resolved >= 0:
		return resolved
	var scene_value: Variant = scenes.get(scene_id, {})
	var count := 0
	if scene_value is Dictionary:
		var nodes: Variant = (scene_value as Dictionary).get("nodes", [])
		if nodes is Array:
			count = (nodes as Array).size()
	return clampi(fallback_index, 0, maxi(count - 1, 0))


func map(id: String) -> Dictionary:
	var value: Variant = maps.get(id, {})
	return value if value is Dictionary else {}


## 单独维护的主线地图图像与锚点，避免重编译剧情数据时覆盖美术配置。
func action_map_layout() -> Dictionary:
	if not FileAccess.file_exists(ACTION_MAP_LAYOUT_PATH):
		return {}
	var value: Variant = _read_json(ACTION_MAP_LAYOUT_PATH)
	return value if value is Dictionary else {}


func ui_text() -> Dictionary:
	return ui


func player_name() -> String:
	var snapshot := GameState.snapshot()
	var value := str(snapshot.get("player_name", ""))
	return DEFAULT_PLAYER_NAME if value.is_empty() else value


## 0x02+0x01 展开为玩家全名；单独 0x02 展开为姓氏（默认「本须和」），单独 0x01 展开为名字（默认「秀树」）；
## 若玩家自定义了非默认姓名，则 0x01 / 0x02 均展开为该自定义姓名；0x09 移植层不显示。
func clean_text(raw: String) -> String:
	var full_name := player_name()
	var is_default := full_name == DEFAULT_PLAYER_NAME
	var surname := "本须和" if is_default else full_name
	var given := "秀树" if is_default else full_name
	var out := ""
	var i := 0
	var n := raw.length()
	while i < n:
		var code := raw[i].unicode_at(0)
		if code == 0x02 and i + 1 < n and raw[i + 1].unicode_at(0) == 0x01:
			out += full_name
			i += 2
			continue
		elif code == 0x01 and i + 1 < n and raw[i + 1].unicode_at(0) == 0x02:
			out += full_name
			i += 2
			continue
		elif code == 0x02:
			out += surname
		elif code == 0x01:
			out += given
		elif code == 0x09:
			pass
		else:
			out += raw[i]
		i += 1
	return out


func _read_json(path: String) -> Variant:
	var text_data := FileAccess.get_file_as_string(path)
	if text_data.is_empty():
		return null
	return JSON.parse_string(text_data)
