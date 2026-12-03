extends Control

var _refresh_timer: Timer


func _ready() -> void:
	get_window().size_changed.connect(_refresh)
	if OS.has_feature("android"):
		# System bars can change their insets without resizing the window.
		_refresh_timer = Timer.new()
		_refresh_timer.wait_time = 0.25
		_refresh_timer.timeout.connect(_refresh)
		add_child(_refresh_timer)
		_refresh_timer.start()
	_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready():
		_refresh()


static func to_canvas(display_area: Rect2, visible_rect: Rect2, canvas_to_screen: Transform2D) -> Rect2:
	if not display_area.has_area() or is_zero_approx(canvas_to_screen.determinant()):
		return visible_rect
	var area := (canvas_to_screen.affine_inverse() * display_area).intersection(visible_rect)
	return area if area.has_area() else visible_rect


func _refresh() -> void:
	var window := get_window()
	var visible_rect := window.get_visible_rect()
	if not visible_rect.has_area():
		return
	var area := visible_rect
	if OS.has_feature("android"):
		area = to_canvas(
			Rect2(DisplayServer.get_display_safe_area()), visible_rect, window.get_screen_transform()
		)
	var start := (area.position - visible_rect.position).ceil()
	var end := (area.end - visible_rect.end).floor()
	offset_left = start.x
	offset_top = start.y
	offset_right = end.x
	offset_bottom = end.y
