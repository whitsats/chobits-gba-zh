extends Control
## 等比资产舞台：按可用区域等比适配，不写死 1440/1620 像素宽。
## 竖向长图（宽高比小于 0.6 的容纳宽度）按宽度铺满并纵向滚动，避免缩成中间一条。

const MIN_CONTAIN_WIDTH_RATIO := 0.6

var texture: Texture2D
var category := ""
var asset_id := ""
var layer := ""
var scroll_offset := 0.0
var ambient_fill := false

var _backdrop: TextureRect
var _rect: TextureRect
var _drag_origin := Vector2.ZERO
var _drag_scroll := 0.0


func _ready() -> void:
	clip_contents = true
	# 不在这里覆盖 mouse_filter：素材预览需要 STOP 才能拖动长图，
	# VN / 地图 / 小游戏会在加入节点前设为 IGNORE，让点击穿透到各自的输入层。
	# 宽屏上给 4:3 原版画面加一层低透明同图填充，避免左右纯黑边。
	_backdrop = TextureRect.new()
	_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.visible = false
	add_child(_backdrop)
	_rect = TextureRect.new()
	_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)
	resized.connect(_refresh)
	_refresh()


func set_ambient_fill(enabled: bool) -> void:
	ambient_fill = enabled
	_refresh()


func show_asset(asset_category: String, id: String, use_cache := true) -> bool:
	category = asset_category
	asset_id = id
	texture = AssetResolver.load_texture(asset_category, id, use_cache)
	layer = AssetResolver.resolve_layer(asset_category, id)
	scroll_offset = 0.0
	_refresh()
	return texture != null


func clear_asset() -> void:
	texture = null
	category = ""
	asset_id = ""
	layer = ""
	scroll_offset = 0.0
	_refresh()


func scroll_max() -> float:
	return float(layout().get("scroll_max", 0.0))


func set_scroll_ratio(ratio: float) -> void:
	var maximum := scroll_max()
	scroll_offset = clampf(maximum * ratio, 0.0, maximum)
	_refresh()


func scroll_by(delta: float) -> void:
	var maximum := scroll_max()
	scroll_offset = clampf(scroll_offset + delta, 0.0, maximum)
	_refresh()


## 返回 {"texture_rect": Rect2, "scroll_max": float, "scrollable": bool, "scale": float}。
func layout() -> Dictionary:
	var empty := {"texture_rect": Rect2(), "scroll_max": 0.0, "scrollable": false, "scale": 0.0}
	if texture == null or size.x <= 0.0 or size.y <= 0.0:
		return empty
	var texture_size := texture.get_size()
	if texture_size.x <= 0.0 or texture_size.y <= 0.0:
		return empty
	var scale := minf(size.x / texture_size.x, size.y / texture_size.y)
	var scrollable := false
	# 只有竖图（宽 < 高）才切到“按宽度铺满 + 纵向滚动”。
	# 4:3 原画在 21:9 上 contain 后宽度约 57%，不能因为这个比例就放大裁切。
	var texture_ratio := texture_size.x / texture_size.y
	if texture_ratio < 1.0 \
			and texture_size.x * scale < size.x * MIN_CONTAIN_WIDTH_RATIO:
		scale = size.x / texture_size.x
		scrollable = texture_size.y * scale > size.y + 0.5
	var drawn := texture_size * scale
	var maximum := maxf(0.0, drawn.y - size.y) if scrollable else 0.0
	scroll_offset = clampf(scroll_offset, 0.0, maximum)
	var offset := Vector2(
		(size.x - drawn.x) * 0.5,
		-scroll_offset if scrollable else (size.y - drawn.y) * 0.5
	)
	return {"texture_rect": Rect2(offset, drawn), "scroll_max": maximum, "scrollable": scrollable, "scale": scale}


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.035, 0.045, 0.06))


func _refresh() -> void:
	if _rect == null:
		return
	var computed := layout()
	if _backdrop != null:
		_backdrop.texture = texture
		_backdrop.visible = ambient_fill and texture != null
		_backdrop.modulate = Color(1, 1, 1, 0.28)
	_rect.texture = texture
	_rect.position = computed.texture_rect.position
	_rect.size = computed.texture_rect.size
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var maximum := scroll_max()
	if maximum <= 0.0:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_drag_origin = touch.position
			_drag_scroll = scroll_offset
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		scroll_offset = clampf(_drag_scroll - (drag.position.y - _drag_origin.y), 0.0, maximum)
		_refresh()
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT and button.pressed:
			_drag_origin = button.position
			_drag_scroll = scroll_offset
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if (motion.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			scroll_offset = clampf(_drag_scroll - (motion.position.y - _drag_origin.y), 0.0, maximum)
			_refresh()
