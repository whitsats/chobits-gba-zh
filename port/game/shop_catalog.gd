extends RefCounted
class_name ShopCatalog
## 商店/换装共用的目录读取器；目录本身是移植层测试数据，不伪造原作商品。

const DATA_PATH := "res://data/shop_items.json"

var items: Array = []


func _init() -> void:
	load_items()


func load_items() -> void:
	items.clear()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not data is Dictionary:
		return
	var raw: Variant = data.get("items", [])
	if raw is Array:
		for item: Variant in raw:
			if item is Dictionary and not str(item.get("id", "")).is_empty():
				items.append((item as Dictionary).duplicate(true))


func item(id: String) -> Dictionary:
	for row: Dictionary in items:
		if str(row.get("id", "")) == id:
			return row
	return {}


func clothing_id(id: String) -> String:
	var row := item(id)
	return str(row.get("clothing", "")) if not row.is_empty() else ""


func name_for(clothing: String) -> String:
	for row: Dictionary in items:
		if str(row.get("clothing", "")) == clothing:
			return str(row.get("name", clothing))
	return clothing
