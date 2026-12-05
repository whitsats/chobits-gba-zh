extends Node
## 统一音频层：BGM / SE / VOICE 的唯一入口。
##
## 约定：
##   res://audio/bgm/<manifest name>.ogg|.wav|.mp3
##   res://audio/se/<manifest name>.ogg|.wav|.mp3
##   res://audio/voice/<manifest name>.ogg|.wav|.mp3
##
## 当前素材尚未采集；文件缺失时只记录、不报错、不阻塞剧情。
## 缺失详情同时写入 user://audio_missing_manifest.json，方便按 id 补档。

const MANIFEST_PATH := "res://data/audio_manifest.json"
const AUDIO_ROOT := "res://audio"
const MISSING_MANIFEST_PATH := "user://audio_missing_manifest.json"
const KINDS: Array[String] = ["bgm", "se", "voice"]
const EXTENSIONS: Array[String] = [".ogg", ".wav", ".mp3"]
const SE_POOL_SIZE := 8
const BGM_EVENT_LIMIT := 64

var _by_id: Dictionary = {}
var _by_name: Dictionary = {}
var _missing: Dictionary = {}
var _request_counts: Dictionary = {}
var _bgm_player: AudioStreamPlayer
var _se_players: Array[AudioStreamPlayer] = []
var _voice_player: AudioStreamPlayer
var _current_bgm := ""
var _last_stopped_bgm := ""
var _last_bgm_start_msec := 0
var _last_bgm_loop := true
var _bgm_events: Array[Dictionary] = []
var _bgm_event_seq := 0
var _current_voice := ""
var _last_se := ""
var _se_cursor := 0
var _tone_cache: Dictionary = {}


func _ready() -> void:
	_load_manifest()
	_bgm_player = _new_player("AudioBGM")
	_voice_player = _new_player("AudioVoice")
	for i in SE_POOL_SIZE:
		_se_players.append(_new_player("AudioSE%d" % i))
	_write_missing_manifest()
	print("[audio] manifest bgm=%d se=%d voice=%d" % [
		manifest_counts().get("bgm", 0),
		manifest_counts().get("se", 0),
		manifest_counts().get("voice", 0),
	])
	print("[audio] missing manifest path=", ProjectSettings.globalize_path(MISSING_MANIFEST_PATH))


func _new_player(player_name: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.bus = "Master"
	add_child(player)
	return player


func _load_manifest() -> void:
	_by_id.clear()
	_by_name.clear()
	for kind in KINDS:
		_by_id[kind] = {}
		_by_name[kind] = {}
	var raw := FileAccess.get_file_as_string(MANIFEST_PATH)
	if raw.is_empty():
		print("[audio] manifest missing path=", MANIFEST_PATH)
		return
	var data: Variant = JSON.parse_string(raw)
	if not data is Dictionary:
		print("[audio] manifest invalid path=", MANIFEST_PATH)
		return
	for kind in KINDS:
		var rows: Variant = data.get(kind, [])
		if not rows is Array:
			continue
		for item: Variant in rows:
			if not item is Dictionary:
				continue
			var row: Dictionary = item
			var id := str(row.get("id", "")).strip_edges()
			var entry_name := str(row.get("name", "")).strip_edges()
			if id.is_empty() or entry_name.is_empty():
				continue
			var entry := {"id": id, "name": entry_name, "kind": kind}
			# V04 有两个变体：按 id 默认取第一个，按完整 name 保留两个。
			if not _by_id[kind].has(id):
				_by_id[kind][id] = entry
			_by_name[kind][entry_name] = entry


func _lookup(kind: String, query: String) -> Dictionary:
	var q := query.strip_edges()
	if q.is_empty():
		return {}
	var names: Dictionary = _by_name.get(kind, {})
	if names.has(q):
		return names[q]
	var ids: Dictionary = _by_id.get(kind, {})
	if ids.has(q):
		return ids[q]
	return {}


func manifest_counts() -> Dictionary:
	return {
		"bgm": (_by_name.get("bgm", {}) as Dictionary).size(),
		"se": (_by_name.get("se", {}) as Dictionary).size(),
		"voice": (_by_name.get("voice", {}) as Dictionary).size(),
	}


func declared_ids(kind: String) -> Array[String]:
	var result: Array[String] = []
	var ids: Dictionary = _by_id.get(kind, {})
	for id: Variant in ids:
		result.append(str(id))
	result.sort()
	return result


func manifest_entries(kind: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var names: Dictionary = _by_name.get(kind, {})
	for entry_name: Variant in names:
		var entry: Dictionary = names[entry_name]
		result.append({
			"id": str(entry.get("id", "")),
			"name": str(entry.get("name", "")),
			"expected": expected_path(kind, str(entry.get("name", ""))),
		})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["name"]) < str(b["name"]))
	return result


func expected_path(kind: String, query: String) -> String:
	var entry := _lookup(kind, query)
	var expected_name := str(entry.get("name", "")) if not entry.is_empty() else _safe_name(query)
	return AUDIO_ROOT.path_join(kind).path_join(expected_name + ".ogg")


func _safe_name(value: String) -> String:
	var safe := value.strip_edges().replace("\\", "/").get_file()
	if safe.is_empty():
		safe = "unknown"
	return safe


func _candidate_paths(entry: Dictionary) -> Array[String]:
	var paths: Array[String] = []
	var base := AUDIO_ROOT.path_join(str(entry.get("kind", ""))).path_join(str(entry.get("name", "")))
	for extension in EXTENSIONS:
		paths.append(base + extension)
	return paths


func _find_path(entry: Dictionary) -> String:
	for path in _candidate_paths(entry):
		if ResourceLoader.exists(path, "AudioStream") or FileAccess.file_exists(path):
			return path
	return ""


func _load_stream(path: String) -> AudioStream:
	if path.is_empty():
		return null
	# 允许直接丢进目录的 WAV/OGG/MP3，即使项目还没有重新导入。
	# 先尝试原始文件，避免对未导入资源调用 load() 产生引擎错误日志。
	if FileAccess.file_exists(path):
		var lower := path.to_lower()
		var raw: AudioStream = null
		if lower.ends_with(".wav"):
			raw = AudioStreamWAV.load_from_file(path)
		elif lower.ends_with(".ogg"):
			raw = AudioStreamOggVorbis.load_from_file(path)
		elif lower.ends_with(".mp3"):
			raw = AudioStreamMP3.load_from_file(path)
		if raw != null:
			return raw
	if ResourceLoader.exists(path, "AudioStream"):
		var loaded: Variant = load(path)
		if loaded is AudioStream:
			return loaded
	return null


func _set_bgm_loop(stream: AudioStream, enabled := true) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = enabled
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = enabled
	elif stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		if enabled:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(wav.get_length() * float(wav.mix_rate))
		else:
			wav.loop_mode = AudioStreamWAV.LOOP_DISABLED


func _stop_bgm() -> void:
	var stopped := _current_bgm
	if _bgm_player != null:
		_bgm_player.stop()
		_bgm_player.stream = null
	_current_bgm = ""
	if not stopped.is_empty():
		_last_stopped_bgm = stopped
		print("[audio] bgm stop id=%s" % stopped)
		_record_bgm_event("stop", stopped)


func request_bgm(query: String, loop := true, start_msec := 0) -> bool:
	_bump_request("bgm", query)
	var entry := _lookup("bgm", query)
	if entry.is_empty():
		_record_missing("bgm", query, "", expected_path("bgm", query), "unknown_id")
		if _current_bgm != query:
			_stop_bgm()
		return false
	var path := _find_path(entry)
	if path.is_empty():
		_record_missing("bgm", str(entry["id"]), str(entry["name"]), expected_path("bgm", str(entry["name"])), "missing_file")
		if _current_bgm != str(entry["id"]):
			_stop_bgm()
		return false
	if _current_bgm == str(entry["id"]) and _bgm_player.playing:
		# 同一首仍在播时不重头开始；需要时只调整循环或定位。
		if _bgm_player.stream != null and is_bgm_looping() != loop:
			_set_bgm_loop(_bgm_player.stream, loop)
			print("[audio] bgm loop changed id=%s loop=%s" % [_current_bgm, str(loop)])
			_record_bgm_event("loop_changed", _current_bgm, start_msec, loop)
		_last_bgm_start_msec = start_msec
		_last_bgm_loop = loop
		if start_msec > 0:
			_bgm_player.seek(float(start_msec) / 1000.0)
		return true
	var stream := _load_stream(path)
	if stream == null:
		_record_missing("bgm", str(entry["id"]), str(entry["name"]), path, "load_failed")
		if _current_bgm != str(entry["id"]):
			_stop_bgm()
		return false
	_set_bgm_loop(stream, loop)
	_bgm_player.stop()
	_bgm_player.stream = stream
	_bgm_player.play(float(start_msec) / 1000.0)
	_current_bgm = str(entry["id"])
	_last_bgm_start_msec = start_msec
	_last_bgm_loop = loop
	print("[audio] bgm id=%s name=%s path=%s loop=%s start_msec=%d" % [
		_current_bgm, entry["name"], path, str(loop), start_msec,
	])
	_record_bgm_event("start", _current_bgm, start_msec, loop)
	return true


func stop_bgm() -> void:
	_stop_bgm()


func current_bgm_id() -> String:
	return _current_bgm


func last_stopped_bgm_id() -> String:
	return _last_stopped_bgm


func last_bgm_start_msec() -> int:
	return _last_bgm_start_msec


func last_bgm_loop() -> bool:
	return _last_bgm_loop


func is_bgm_playing() -> bool:
	return _bgm_player != null and _bgm_player.playing


## 返回当前 BGM 的真实播放秒数；headless / Dummy 驱动或未播放时返回 -1.0。
func bgm_playback_position() -> float:
	if _bgm_player == null or not _bgm_player.playing:
		return -1.0
	if DisplayServer.get_name() == "headless" or AudioServer.get_driver_name() == "Dummy":
		return -1.0
	var pos := _bgm_player.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
	return maxf(0.0, pos)


func is_bgm_looping() -> bool:
	if _bgm_player == null or _bgm_player.stream == null:
		return false
	var stream := _bgm_player.stream
	if stream is AudioStreamOggVorbis:
		return (stream as AudioStreamOggVorbis).loop
	if stream is AudioStreamMP3:
		return (stream as AudioStreamMP3).loop
	if stream is AudioStreamWAV:
		return (stream as AudioStreamWAV).loop_mode != AudioStreamWAV.LOOP_DISABLED
	return false


## 最近 BGM 事件的单调序号；测试用 from_seq 截取某个动作之后的事件。
func bgm_event_count() -> int:
	return _bgm_event_seq


func bgm_events(from_seq := 0) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for event: Dictionary in _bgm_events:
		if int(event.get("seq", 0)) >= from_seq:
			result.append(event.duplicate(true))
	return result


func _record_bgm_event(event: String, id: String, start_msec := 0, loop := false) -> void:
	if id.is_empty():
		return
	_bgm_event_seq += 1
	_bgm_events.append({
		"seq": _bgm_event_seq,
		"event": event,
		"id": id,
		"start_msec": start_msec,
		"loop": loop,
	})
	if _bgm_events.size() > BGM_EVENT_LIMIT:
		_bgm_events.pop_front()


func play_cues(node: Dictionary) -> void:
	# 每个节点都是一次“换行”：先打断上一句 voice，再应用本节点音频字段。
	begin_line()
	if node.has("bgm"):
		var bgm := str(node["bgm"])
		if bgm.is_empty():
			stop_bgm()
		else:
			request_bgm(bgm)
	if node.has("se"):
		var se: Variant = node.get("se")
		if se is Array:
			for item: Variant in se:
				request_se(str(item))
		else:
			request_se(str(se))
	if node.has("voice"):
		request_voice(str(node.get("voice", "")))


func request_se(query: String) -> bool:
	_bump_request("se", query)
	var entry := _lookup("se", query)
	if entry.is_empty():
		_record_missing("se", query, "", expected_path("se", query), "unknown_id")
		return false
	var path := _find_path(entry)
	if path.is_empty():
		_record_missing("se", str(entry["id"]), str(entry["name"]), expected_path("se", str(entry["name"])), "missing_file")
		return false
	var stream := _load_stream(path)
	if stream == null:
		_record_missing("se", str(entry["id"]), str(entry["name"]), path, "load_failed")
		return false
	_play_on_se_pool(stream)
	_last_se = str(entry["id"])
	print("[audio] se id=%s name=%s path=%s one_shot" % [_last_se, entry["name"], path])
	return true


func last_se_id() -> String:
	return _last_se


func _play_on_se_pool(stream: AudioStream) -> void:
	if _se_players.is_empty():
		return
	var player: AudioStreamPlayer = null
	for candidate in _se_players:
		if not candidate.playing:
			player = candidate
			break
	if player == null:
		player = _se_players[_se_cursor % _se_players.size()]
		_se_cursor += 1
	player.stream = stream
	player.play()


func request_voice(query: String) -> bool:
	begin_line()
	_bump_request("voice", query)
	var entry := _lookup("voice", query)
	if entry.is_empty():
		_record_missing("voice", query, "", expected_path("voice", query), "unknown_id")
		return false
	var path := _find_path(entry)
	if path.is_empty():
		_record_missing("voice", str(entry["id"]), str(entry["name"]), expected_path("voice", str(entry["name"])), "missing_file")
		return false
	var stream := _load_stream(path)
	if stream == null:
		_record_missing("voice", str(entry["id"]), str(entry["name"]), path, "load_failed")
		return false
	_voice_player.stop()
	_voice_player.stream = stream
	_voice_player.play()
	_current_voice = str(entry["id"])
	print("[audio] voice id=%s name=%s path=%s" % [_current_voice, entry["name"], path])
	return true


func begin_line() -> void:
	if _voice_player != null and _voice_player.playing:
		_voice_player.stop()
	if not _current_voice.is_empty():
		print("[audio] voice interrupted id=", _current_voice)
	_current_voice = ""
	if _voice_player != null:
		_voice_player.stream = null


func stop_voice() -> void:
	begin_line()


func current_voice_id() -> String:
	return _current_voice


func is_voice_playing() -> bool:
	return _voice_player != null and _voice_player.playing


## 小游戏合成提示音也走统一层，但不会产生“缺失文件”记录。
func play_tone(frequency: float) -> void:
	var key := int(frequency)
	if not _tone_cache.has(key):
		_tone_cache[key] = _make_tone(frequency)
	_play_on_se_pool(_tone_cache[key] as AudioStream)


func _make_tone(frequency: float) -> AudioStreamWAV:
	var rate := 22050
	var count := int(rate * 0.10)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var envelope := 1.0 - float(i) / float(count)
		var sample := sin(TAU * frequency * float(i) / float(rate)) * 0.22 * envelope
		data.encode_s16(i * 2, int(sample * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav


func _bump_request(kind: String, query: String) -> void:
	var entry := _lookup(kind, query)
	var entry_name := str(entry.get("name", "")) if not entry.is_empty() else query.strip_edges()
	var key := kind + ":" + (entry_name if not entry_name.is_empty() else query)
	_request_counts[key] = int(_request_counts.get(key, 0)) + 1


func _record_missing(kind: String, id: String, entry_name: String, expected: String, reason: String) -> void:
	var key := kind + ":" + (entry_name if not entry_name.is_empty() else id)
	var record: Dictionary = _missing.get(key, {})
	if record.is_empty():
		record = {
			"key": key,
			"kind": kind,
			"id": id,
			"name": entry_name,
			"expected": expected,
			"reason": reason,
			"requests": 0,
		}
		print("[audio] missing %s id=%s name=%s expected=%s reason=%s" % [kind, id, entry_name, expected, reason])
	record["requests"] = int(_request_counts[key])
	_missing[key] = record
	_write_missing_manifest()


func requested_count(kind: String, query: String) -> int:
	var entry := _lookup(kind, query)
	var key_name := str(entry.get("name", "")) if not entry.is_empty() else query
	var key := kind + ":" + (key_name if not key_name.is_empty() else query)
	return int(_request_counts.get(key, 0))


func missing_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for record: Variant in _missing.values():
		result.append((record as Dictionary).duplicate(true))
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["key"]) < str(b["key"]))
	return result


func missing_count() -> int:
	return _missing.size()


func missing_manifest_path() -> String:
	return MISSING_MANIFEST_PATH


func _write_missing_manifest() -> void:
	var counts := {"total": _missing.size(), "bgm": 0, "se": 0, "voice": 0}
	for record: Dictionary in _missing.values():
		var kind := str(record.get("kind", ""))
		if counts.has(kind):
			counts[kind] = int(counts[kind]) + 1
	var file := FileAccess.open(MISSING_MANIFEST_PATH, FileAccess.WRITE)
	if file == null:
		print("[audio] missing manifest write failed path=", MISSING_MANIFEST_PATH)
		return
	file.store_string(JSON.stringify({
		"generated_by": "audio_layer.gd",
		"note": "Drop .ogg/.wav/.mp3 files into res://audio/<kind>/<name>.<ext>; ids and names come from data/audio_manifest.json.",
		"counts": counts,
		"entries": missing_entries(),
	}, "  "))
	file.close()
