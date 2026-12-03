extends Node
## 商店/换装检查：真实 GameState 原子写档 + 可用控件；商品目录明确是移植层合成数据。

const SHOP := preload("res://game/shop_screen.gd")
const WARDROBE := preload("res://game/wardrobe_screen.gd")
const CATALOG := preload("res://game/shop_catalog.gd")

var _checks := 0
var _failures := 0


func _ready() -> void:
	await _run()
	print("[shop-wardrobe] checks=%d failures=%d" % [_checks, _failures])
	if _failures == 0:
		print("SHOP_WARDROBE_CHECKS_OK")
	else:
		print("SHOP_WARDROBE_CHECKS_FAILED")
	get_tree().quit(0 if _failures == 0 else 1)


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if ok:
		print("[shop-wardrobe] PASS ", message)
	else:
		_failures += 1
		printerr("[shop-wardrobe] FAIL: ", message)


func _run() -> void:
	_check(GameState.create_session("商店测试") == OK, "建立测试记录")
	var catalog = CATALOG.new()
	_check(catalog.items.size() == 3, "测试商品目录有 3 项")
	_check(catalog.name_for("test_dress_a") == "测试服装 A", "目录能解析服装名")

	GameState.add_stat("money", 100)
	var free_error := GameState.purchase_clothing("test_dress_a", "test_dress_a", 0)
	_check(free_error == OK, "免费商品可购买")
	_check(GameState.has_clothing("test_dress_a"), "购买后持有服装")
	_check(int(GameState.snapshot().get("money", 0)) == 100, "免费商品不扣钱")
	var expensive_error := GameState.purchase_clothing("test_dress_b", "test_dress_b", 120)
	_check(expensive_error == ERR_UNAVAILABLE, "余额不足时拒绝购买")
	_check(not GameState.has_clothing("test_dress_b"), "余额不足不写入服装")
	_check(int(GameState.snapshot().get("money", 0)) == 100, "余额不足不扣钱")

	GameState.add_stat("money", 50)
	_check(GameState.purchase_clothing("test_dress_b", "test_dress_b", 120) == OK, "余额足够可购买")
	_check(int(GameState.snapshot().get("money", 0)) == 30, "购买后扣除价格")
	_check(GameState.purchase_clothing("test_dress_b", "test_dress_b", 120) == ERR_ALREADY_EXISTS,
		"重复购买不二次扣钱")
	_check(int(GameState.snapshot().get("money", 0)) == 30, "重复购买后余额不变")
	_check(GameState.equip_clothing("test_dress_b") == OK, "可换上已持有服装")
	_check(GameState.equipped_clothing() == "test_dress_b", "当前服装写入状态")
	_check(GameState.equip_clothing("test_dress_missing") == ERR_DOES_NOT_EXIST,
		"未持有服装不能换上")

	var reloaded := GameState.read_slot(SaveSystem.AUTO_SLOT)
	_check((reloaded.get("clothing", PackedStringArray()) as PackedStringArray).has("test_dress_a")
		and (reloaded.get("clothing", PackedStringArray()) as PackedStringArray).has("test_dress_b"),
		"自动档保存已购服装")
	_check(str(reloaded.get("equipped", "")) == "test_dress_b", "自动档保存当前服装")

	var shop = SHOP.new()
	add_child(shop)
	await get_tree().process_frame
	shop.open()
	_check(shop.visible and shop._list.get_child_count() == 3, "商店界面显示 3 件商品")
	_check(shop._money.text == "持有金 30", "商店显示当前余额")
	_check(shop.buy_item("test_dress_c") == ERR_UNAVAILABLE, "界面购买余额不足返回错误")
	_check(shop._status.text == "余额不足", "界面显示余额不足")
	GameState.add_stat("money", 500)
	shop.rebuild()
	var buy_button := _find_button(shop, "购买")
	_check(buy_button != null, "商店有可点击购买按钮")
	if buy_button != null:
		buy_button.pressed.emit()
		_check(GameState.has_clothing("test_dress_c"), "点击购买按钮写入服装")
		_check(int(GameState.snapshot().get("money", 0)) == 230, "点击购买按钮扣除余额")
	shop.queue_free()
	await get_tree().process_frame

	var wardrobe = WARDROBE.new()
	add_child(wardrobe)
	await get_tree().process_frame
	wardrobe.open()
	_check(wardrobe.visible and wardrobe._list.get_child_count() == 3, "换装界面列出 3 件已持有服装")
	var wear_button := _find_button(wardrobe, "换上")
	_check(wear_button != null, "换装界面有可点击换上按钮")
	if wear_button != null:
		wear_button.pressed.emit()
		_check(GameState.equipped_clothing() != "test_dress_b", "点击换上按钮改变当前服装")
	_check(wardrobe.equip("test_dress_a") == OK, "换装界面可切换服装")
	_check(GameState.equipped_clothing() == "test_dress_a", "换装结果写回 GameState")
	wardrobe.queue_free()
	await get_tree().process_frame

	# 真实主流程：从游戏内暂停菜单打开商店/换装/结局，并推进时段。
	GameState.add_flag("op_seen")
	GameState.set_position("day1_morning", 0)
	var game = load("res://game/game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game._on_map("day1", "day1_morning", 0)
	await get_tree().process_frame
	_check(game._map.visible, "系统入口测试进入地图")
	game._pause.open()
	game._pause.shop_requested.emit()
	await get_tree().process_frame
	_check(game._shop.visible and not game._pause.visible, "暂停菜单商店进入真实商店页")
	game._close_system()
	await get_tree().process_frame
	_check(game._map.visible and game._pause.visible, "商店返回地图并重新打开暂停菜单")
	game._pause.wardrobe_requested.emit()
	await get_tree().process_frame
	_check(game._wardrobe.visible, "暂停菜单换装进入真实换装页")
	game._close_system()
	await get_tree().process_frame
	game._pause.endings_requested.emit()
	await get_tree().process_frame
	_check(game._endings.visible, "暂停菜单结局进入真实回放页")
	game._close_system()
	await get_tree().process_frame
	var before_day := int(GameState.schedule()["day"])
	var before_period := int(GameState.schedule()["period"])
	game._pause.advance_requested.emit()
	await get_tree().process_frame
	var after := GameState.schedule()
	_check(int(after["day"]) > before_day or int(after["period"]) > before_period,
		"暂停菜单推进时段改变真实日程")
	game.queue_free()


func _find_button(root: Node, caption: String) -> Button:
	for child in root.get_children():
		if child is Button and (child as Button).text == caption:
			return child as Button
		var nested := _find_button(child, caption)
		if nested != null:
			return nested
	return null
