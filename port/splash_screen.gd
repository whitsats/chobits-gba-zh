extends Control
## 启动加载图：每次启动从原版结局 CG 里随机挑一张，淡入停留后进入标题。
## 资源在独立 PCK 内，AssetResolver 自动加载先于本场景执行，因此直接 load() 即可。

const NEXT_SCENE := "res://touch_shell.tscn"
## 原版结局 CG（02_end）。都是 2048×1365 的小叽立绘/场景图。
const IMAGES := [
	"res://assets/hd/02_end/160_end1.png",
	"res://assets/hd/02_end/162_end3.png",
	"res://assets/hd/02_end/165_end6.png",
	"res://assets/hd/02_end/167_end8.png",
	"res://assets/hd/02_end/168_end9.png",
	"res://assets/hd/02_end/169_end10.png",
]
const HOLD_SECONDS := 1.1
const FADE_IN_SECONDS := 0.25
const FADE_OUT_SECONDS := 0.3
const SKIP_GUARD_SECONDS := 0.35

var _art: TextureRect
var _overlay: ColorRect
var _elapsed := 0.0
var _leaving := false
var _can_skip := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var black := ColorRect.new()
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.color = Color(0.012, 0.010, 0.016)
	add_child(black)
	_art = TextureRect.new()
	_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.modulate = Color(1, 1, 1, 0)
	add_child(_art)
	_overlay = ColorRect.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.color = Color(0, 0, 0, 0)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay)

	var path: String = IMAGES[randi() % IMAGES.size()]
	var texture: Texture2D = null
	if ResourceLoader.exists(path, "Texture2D"):
		texture = load(path) as Texture2D
	if texture == null:
		# 贴图包缺失时不要卡在加载页。
		print("[splash] no texture for ", path, ", entering title")
		_enter_title()
		return
	_art.texture = texture
	print("[splash] showing ", path)
	var tween := create_tween()
	tween.tween_property(_art, "modulate:a", 1.0, FADE_IN_SECONDS)
	await tween.finished
	await get_tree().create_timer(HOLD_SECONDS).timeout
	await _leave()


func _process(delta: float) -> void:
	if _leaving:
		return
	_elapsed += delta
	if not _can_skip and _elapsed >= SKIP_GUARD_SECONDS:
		_can_skip = true
	if _can_skip and (Input.is_anything_pressed() or Input.is_action_just_pressed("ui_accept")):
		_leave()


func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	var tween := create_tween()
	tween.tween_property(_overlay, "color:a", 1.0, FADE_OUT_SECONDS)
	await tween.finished
	_enter_title()


func _enter_title() -> void:
	if is_inside_tree():
		get_tree().change_scene_to_file(NEXT_SCENE)
