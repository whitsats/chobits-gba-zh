extends Control
## 商店：从暂停菜单进入；商品目录是移植层合成数据，购买走 GameState 的原子写档。

signal exit_requested

const CATALOG := preload("res://game/shop_catalog.gd")

var _catalog
var _list: VBoxContainer
var _money: Label
var _status: Label
var _margin: MarginContainer
var _margins := SafeMargins.new()


func _ready() -> void:
	_catalog = CATALOG.new()
	theme = UiStyle.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	_margins.watch(self, _apply_safe_margins)
	hide()


func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.035, 0.03, 0.055, 0.98)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_margin)
	_apply_safe_margins()

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	_margin.add_child(box)

	var title := Label.new()
	title.text = "网上购物"
	title.add_theme_font_size_override("font_size", 48)
	title.add_theme_color_override("font_color", UiStyle.CREAM)
	box.add_child(title)

	var note := Label.new()
	note.text = "移植层测试商品"
	note.add_theme_font_size_override("font_size", 24)
	note.add_theme_color_override("font_color", UiStyle.MUTED)
	box.add_child(note)

	_money = Label.new()
	_money.add_theme_font_size_override("font_size", 30)
	_money.add_theme_color_override("font_color", UiStyle.GOLD_LIGHT)
	box.add_child(_money)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 12)
	scroll.add_child(_list)

	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 28)
	_status.add_theme_color_override("font_color", UiStyle.CREAM)
	box.add_child(_status)

	var back := Button.new()
	back.text = "返回"
	back.focus_mode = Control.FOCUS_NONE
	back.custom_minimum_size = Vector2(220, 88)
	back.add_theme_font_size_override("font_size", 30)
	back.add_theme_stylebox_override("normal", UiStyle.glass_style(18, 0.86))
	back.pressed.connect(func() -> void: exit_requested.emit())
	box.add_child(back)


func _apply_safe_margins() -> void:
	if _margin == null:
		return
	var insets := _margins.insets
	_margin.add_theme_constant_override("margin_left", 80 + ceili(insets.x))
	_margin.add_theme_constant_override("margin_right", 80 + ceili(insets.z))
	_margin.add_theme_constant_override("margin_top", 54 + ceili(insets.y))
	_margin.add_theme_constant_override("margin_bottom", 54 + ceili(insets.w))


func open() -> void:
	if _catalog == null:
		_catalog = CATALOG.new()
	_catalog.load_items()
	_status.text = ""
	rebuild()
	show()


func rebuild() -> void:
	if _list == null:
		return
	for child in _list.get_children():
		child.queue_free()
	_money.text = "持有金 %d" % int(GameState.snapshot().get("money", 0))
	for item: Dictionary in _catalog.items:
		_list.add_child(_item_row(item))


func _item_row(item: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	var name := Label.new()
	name.text = str(item.get("name", item.get("id", "")))
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.add_theme_font_size_override("font_size", 30)
	name.add_theme_color_override("font_color", UiStyle.CREAM)
	row.add_child(name)
	var price := Label.new()
	var amount := int(item.get("price", 0))
	price.text = "免费" if amount <= 0 else "价格 %d" % amount
	price.add_theme_font_size_override("font_size", 28)
	price.add_theme_color_override("font_color", UiStyle.GOLD_LIGHT)
	row.add_child(price)
	var buy := Button.new()
	var clothing := str(item.get("clothing", item.get("id", "")))
	var owned := GameState.has_clothing(clothing)
	buy.text = "已持有" if owned else "购买"
	buy.disabled = owned
	buy.focus_mode = Control.FOCUS_NONE
	buy.custom_minimum_size = Vector2(180, 76)
	buy.add_theme_font_size_override("font_size", 28)
	buy.add_theme_stylebox_override("normal", UiStyle.pill(Color(0.18, 0.16, 0.22), UiStyle.GOLD, 16))
	buy.add_theme_stylebox_override("hover", UiStyle.pill(Color(0.24, 0.16, 0.24), UiStyle.GOLD_LIGHT, 16))
	buy.add_theme_stylebox_override("pressed", UiStyle.pill(Color(0.55, 0.32, 0.40), UiStyle.CREAM, 16))
	buy.pressed.connect(buy_item.bind(str(item.get("id", ""))))
	row.add_child(buy)
	return row


func buy_item(id: String) -> Error:
	var item = _catalog.item(id)
	if item.is_empty():
		_status.text = "商品不存在"
		return ERR_DOES_NOT_EXIST
	var error := GameState.purchase_clothing(
		id, str(item.get("clothing", id)), int(item.get("price", 0)))
	match error:
		OK:
			_status.text = "已购买：%s" % str(item.get("name", id))
		ERR_ALREADY_EXISTS:
			_status.text = "已持有"
		ERR_UNAVAILABLE:
			_status.text = "余额不足"
		_:
			_status.text = "购买失败。"
	rebuild()
	return error
