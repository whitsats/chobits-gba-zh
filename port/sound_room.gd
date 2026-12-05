extends VBoxContainer
## 声音测试：浏览 audio_manifest.json 的 63 条真实音频（19 BGM / 24 SE / 20 VOICE）。
## 原版的「おまけ」入口是脚本 VM 操作码，G1 未解码前作为移植层入口；
## 条目名直接使用 manifest 的开发期符号名，译稿没有逐曲中文名，不臆造。
## 浏览不加载音频；只有点「播放」才请求当前一条，SoundRoom 隐藏时停止 BGM/VOICE。

signal back_requested

const KINDS: Array[String] = ["bgm", "se", "voice"]
const ONESHOT_STATUS_MS := 800

var _entries: Array[Dictionary] = []
var _buttons: Array[Button] = []
var _index := 0
var _oneshot_active := false

@onready var _scroll: ScrollContainer = %SoundList
@onready var _rows: VBoxContainer = %SoundRows
@onready var _title: Label = %SoundTitle
@onready var _name: Label = %SoundName
@onready var _kind: Label = %SoundKind
@onready var _path: Label = %SoundPath
@onready var _status: Label = %SoundStatus
@onready var _play_button: Button = %SoundPlay


func _ready() -> void:
	custom_minimum_size = Vector2(1500, 0)
	%SoundPrev.pressed.connect(func() -> void: step(-1))
	%SoundNext.pressed.connect(func() -> void: step(1))
	%SoundBack.pressed.connect(func() -> void: back_requested.emit())
	_play_button.pressed.connect(play_current)
	visibility_changed.connect(_on_visibility_changed)
	_build()


func total() -> int:
	return _entries.size()


func counts() -> Dictionary:
	var out := {}
	for entry: Dictionary in _entries:
		var kind := str(entry.get("kind", ""))
		out[kind] = int(out.get(kind, 0)) + 1
	return out


func current_index() -> int:
	return _index


func current_entry() -> Dictionary:
	return {} if _entries.is_empty() else _entries[_index]


func status_text() -> String:
	return _status.text


func select(index: int) -> void:
	if _entries.is_empty():
		return
	_index = clampi(index, 0, _entries.size() - 1)
	refresh()


func step(direction: int) -> void:
	if _entries.is_empty():
		return
	_index = posmod(_index + direction, _entries.size())
	refresh()


## 每次进入页面都从第一条开始，避免上次选中的 SE 还停在详情里。
func open() -> void:
	_index = 0
	refresh()
	_scroll.scroll_vertical = 0
	_ensure_selected_visible()


func play_current() -> void:
	var entry := current_entry()
	if entry.is_empty():
		return
	var kind := str(entry.get("kind", ""))
	var id := str(entry.get("id", ""))
	match kind:
		"bgm":
			if AudioLayer.current_bgm_id() == id and AudioLayer.is_bgm_playing():
				AudioLayer.stop_bgm()
			else:
				AudioLayer.request_bgm(id, true)
		"se":
			AudioLayer.request_se(id)
			_start_oneshot_status()
		"voice":
			AudioLayer.request_voice(id)
			_start_oneshot_status()
	refresh()


func refresh() -> void:
	var entry := current_entry()
	if entry.is_empty():
		_title.text = ""
		_name.text = ""
		_kind.text = ""
		_path.text = ""
		_status.text = "已停止"
		_play_button.text = "播放"
		return
	var index_text := "%d / %d" % [_index + 1, _entries.size()]
	_title.text = index_text
	_name.text = "%s · %s" % [str(entry.get("id", "")), str(entry.get("name", ""))]
	_kind.text = str(entry.get("kind", "")).to_upper()
	_path.text = str(entry.get("expected", ""))
	for i in _buttons.size():
		var label := "%s · %s" % [str(_entries[i].get("id", "")), str(_entries[i].get("name", ""))]
		_buttons[i].text = ("▶ " + label) if i == _index else label
	_refresh_status()
	_ensure_selected_visible()


func _build() -> void:
	var pending_kind := ""
	for kind in KINDS:
		for raw: Dictionary in AudioLayer.manifest_entries(kind):
			var expected := str(raw.get("expected", ""))
			# 导出包里音频是导入资源（.ogg.import），FileAccess 看不到 res:// 的导入文件；
			# 只用它判断一次会把整张列表清空，Android 上就变成空白声音测试页。
			if not expected.is_empty() and not ResourceLoader.exists(expected) \
					and not FileAccess.file_exists(expected):
				continue
			if pending_kind != kind:
				var header := Label.new()
				header.text = "%s · %d" % [kind.to_upper(), AudioLayer.manifest_counts().get(kind, 0)]
				header.add_theme_font_size_override("font_size", 24)
				header.add_theme_color_override("font_color", UiStyle.GOLD_LIGHT)
				_rows.add_child(header)
				pending_kind = kind
			var button := Button.new()
			button.custom_minimum_size = Vector2(0, 60)
			button.focus_mode = Control.FOCUS_NONE
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.add_theme_font_size_override("font_size", 24)
			_rows.add_child(button)
			_buttons.append(button)
			_entries.append({
				"kind": kind,
				"id": str(raw.get("id", "")),
				"name": str(raw.get("name", "")),
				"expected": expected,
			})
			var entry_index := _entries.size() - 1
			button.pressed.connect(func() -> void: select(entry_index))


func _refresh_status() -> void:
	var entry := current_entry()
	if entry.is_empty():
		_status.text = "已停止"
		_play_button.text = "播放"
		return
	var kind := str(entry.get("kind", ""))
	var id := str(entry.get("id", ""))
	var playing := false
	if kind == "bgm":
		playing = AudioLayer.current_bgm_id() == id and AudioLayer.is_bgm_playing()
	elif kind == "voice":
		playing = AudioLayer.current_voice_id() == id and AudioLayer.is_voice_playing()
	else:
		playing = _oneshot_active
	_status.text = "播放中" if playing else "已停止"
	_play_button.text = "停止" if kind == "bgm" and playing else "播放"


func _start_oneshot_status() -> void:
	_oneshot_active = true
	_refresh_status()
	await get_tree().create_timer(ONESHOT_STATUS_MS / 1000.0).timeout
	_oneshot_active = false
	_refresh_status()


func _ensure_selected_visible() -> void:
	if _index < 0 or _index >= _buttons.size():
		return
	_scroll.ensure_control_visible(_buttons[_index])


func _on_visibility_changed() -> void:
	if visible:
		return
	AudioLayer.stop_bgm()
	AudioLayer.stop_voice()
	_oneshot_active = false
	_refresh_status()
