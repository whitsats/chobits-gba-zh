class_name SafeMargins
extends RefCounted
## 把屏幕安全区（刘海/挖孔/系统栏）换算成 canvas 坐标下的四边内缩。
## 常规设备没有遮挡时四边全为 0，UI 保持铺满；只有被系统遮挡时才内缩。
## 用法：`_margins.watch(self, _layout)`，`_layout()` 里读 `_margins.insets`。

const SafeAreaScript := preload("res://safe_area.gd")

## (left, top, right, bottom)，单位是 canvas 像素。
var insets := Vector4.ZERO

var _owner: Control
var _apply: Callable
var _timer: Timer


func watch(owner: Control, apply: Callable) -> void:
	_owner = owner
	_apply = apply
	_owner.resized.connect(refresh)
	if OS.has_feature("android"):
		# 系统栏显隐不一定改变窗口尺寸，用低频轮询兜底。
		_timer = Timer.new()
		_timer.wait_time = 0.5
		_timer.timeout.connect(refresh)
		_owner.add_child(_timer)
		_timer.start()
	refresh()


func refresh() -> void:
	if _owner == null or not _owner.is_inside_tree():
		return
	var window := _owner.get_window()
	var visible_rect := window.get_visible_rect()
	var area := visible_rect
	if OS.has_feature("android"):
		area = SafeAreaScript.to_canvas(
			Rect2(DisplayServer.get_display_safe_area()), visible_rect, window.get_screen_transform()
		)
	insets = _compose(area, visible_rect) if area.has_area() else Vector4.ZERO
	_apply.call()


func _compose(area: Rect2, visible_rect: Rect2) -> Vector4:
	return Vector4(
		maxf(0.0, area.position.x - visible_rect.position.x),
		maxf(0.0, area.position.y - visible_rect.position.y),
		maxf(0.0, visible_rect.end.x - area.end.x),
		maxf(0.0, visible_rect.end.y - area.end.y),
	)
