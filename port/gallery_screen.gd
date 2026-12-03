extends VBoxContainer
## CG 鉴赏：按 manifest 顺序浏览已解包的 145 张事件 CG。
## 原版的鉴赏入口是脚本 VM 的「おまけ」操作码，G1 未解码前从标题页直接进入；
## 这里只展示 ROM 原始 CG，不伪造剧情文本或解锁条件。

signal back_requested

const CG_CATEGORY := "02_cg"
## 原版占位图不是可用 CG。
const PLACEHOLDER_IDS := ["005_dammy"]
const INFO_FORMAT := "%d/%d · %s/%s"
const DETAIL_FORMAT := "编号 %s · %d×%d · %s"

var _ids: PackedStringArray = []
var _index := 0
var _detail_open := false
var _only_unlocked := false
var _unlocked_button: Button

@onready var _stage: Variant = %GalleryStage
@onready var _info: Label = %GalleryInfo
@onready var _detail: Label = %GalleryDetail
@onready var _prev: Button = %GalleryPrev
@onready var _next: Button = %GalleryNext
@onready var _detail_button: Button = %GalleryDetailButton


func _ready() -> void:
	_prev.pressed.connect(func() -> void: step(-1))
	_next.pressed.connect(func() -> void: step(1))
	_detail_button.pressed.connect(toggle_detail)
	%GalleryBack.pressed.connect(func() -> void: back_requested.emit())
	var actions := get_node("Actions")
	_unlocked_button = Button.new()
	_unlocked_button.text = "只看已解锁"
	_unlocked_button.focus_mode = Control.FOCUS_NONE
	_unlocked_button.custom_minimum_size = Vector2(220, 88)
	_unlocked_button.add_theme_font_size_override("font_size", 28)
	_unlocked_button.pressed.connect(toggle_unlocked)
	actions.add_child(_unlocked_button)
	actions.move_child(_unlocked_button, %GalleryBack.get_index())


## 每次进入都从当前画质偏好重新解析路径，设置页切换 HD/基础后无需重建页面。
func open() -> void:
	_ids = _collect_ids()
	_index = clampi(_index, 0, maxi(0, _ids.size() - 1))
	refresh()


func count() -> int:
	return _ids.size()


func current_id() -> String:
	return "" if _ids.is_empty() else _ids[_index]


func current_index() -> int:
	return _index


func index_of(id: String) -> int:
	return _ids.find(id)


## 直接跳转，避免测试或页码定位时逐张解码中间 CG。
func jump(index: int) -> void:
	if _ids.is_empty():
		return
	_index = clampi(index, 0, _ids.size() - 1)
	refresh()


func detail_visible() -> bool:
	return _detail.visible


func step(direction: int) -> void:
	if _ids.is_empty():
		return
	_index = posmod(_index + direction, _ids.size())
	refresh()


func toggle_detail() -> void:
	_detail_open = not _detail_open
	refresh()


## 默认显示全部 ROM CG（调试浏览）；切换后只显示 GameState.gallery 中已解锁的条目。
func toggle_unlocked() -> void:
	_only_unlocked = not _only_unlocked
	_unlocked_button.text = "全部 CG" if _only_unlocked else "只看已解锁"
	_ids = _collect_ids()
	_index = 0
	refresh()


func only_unlocked() -> bool:
	return _only_unlocked


func refresh() -> void:
	if _ids.is_empty():
		_stage.call("clear_asset")
		_info.text = "CG 资产缺失"
		_detail.hide()
		_prev.disabled = true
		_next.disabled = true
		_detail_button.disabled = true
		return
	_prev.disabled = false
	_next.disabled = false
	_detail_button.disabled = false
	var id := current_id()
	# 单张 CG 原图最大 1440×2304；逐张缓存会一直累积，翻页时只用临时贴图。
	_stage.call("show_asset", CG_CATEGORY, id, false)
	var texture: Texture2D = _stage.get("texture") as Texture2D
	_info.text = INFO_FORMAT % [_index + 1, _ids.size(), CG_CATEGORY, id]
	if texture == null:
		_detail.text = DETAIL_FORMAT % [id, 0, 0, "CG 资产缺失"]
	else:
		var layer := "高清重绘" if str(_stage.get("layer")) == "hd" else "基础 4×（HD 缺失回退）"
		_detail.text = DETAIL_FORMAT % [id, texture.get_width(), texture.get_height(), layer]
	_detail.visible = _detail_open


func _collect_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for id: String in AssetResolver.list_ids(CG_CATEGORY):
		if id in PLACEHOLDER_IDS:
			continue
		if AssetResolver.resolve_path(CG_CATEGORY, id).is_empty():
			continue
		if _only_unlocked and not GameState.has_gallery(id):
			continue
		out.append(id)
	return out
