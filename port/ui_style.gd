class_name UiStyle
extends RefCounted
## 移植层统一视觉：深梅色玻璃面板、米金描边、唧粉强调。
## 所有屏幕共用一套 Theme，避免每个控件各写一份 StyleBox。

const PLUM := Color(0.141, 0.102, 0.165)
const PLUM_DEEP := Color(0.071, 0.047, 0.086)
const CREAM := Color(0.969, 0.937, 0.894)
const GOLD := Color(0.851, 0.702, 0.424)
const GOLD_LIGHT := Color(0.941, 0.812, 0.573)
const ROSE := Color(0.914, 0.655, 0.706)
const PINK := Color(0.949, 0.486, 0.604)
const TEAL := Color(0.561, 0.780, 0.741)
const MUTED := Color(0.761, 0.706, 0.749)
const INK := Color(0.165, 0.094, 0.133)

static var _theme: Theme
static var _reading_loaded := false
static var _reading_large := false
const READING_SETTINGS := "user://reading_preferences.cfg"


static func reading_large() -> bool:
	if not _reading_loaded:
		var settings := ConfigFile.new()
		if settings.load(READING_SETTINGS) == OK:
			_reading_large = settings.get_value("dialogue", "large_text", false) == true
		_reading_loaded = true
	return _reading_large


static func set_reading_large(value: bool) -> void:
	_reading_large = value
	_reading_loaded = true
	var settings := ConfigFile.new()
	settings.set_value("dialogue", "large_text", value)
	if settings.save(READING_SETTINGS) != OK:
		push_warning("Failed to save dialogue size preference.")


static func with_alpha(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, alpha)


static func panel_style(fill: Color, border: Color, radius := 24, border_width := 2,
		pad_x := 22, pad_y := 14, shadow := 10) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.content_margin_left = pad_x
	style.content_margin_right = pad_x
	style.content_margin_top = pad_y
	style.content_margin_bottom = pad_y
	if shadow > 0:
		style.shadow_color = Color(0.0, 0.0, 0.0, 0.30)
		style.shadow_size = shadow
		style.shadow_offset = Vector2(0, 4)
	return style


static func glass_style(radius := 22, fill_alpha := 0.88) -> StyleBoxFlat:
	return panel_style(with_alpha(PLUM, fill_alpha), with_alpha(GOLD, 0.52), radius, 2, 22, 12, 10)


static func primary_style() -> StyleBoxFlat:
	return panel_style(with_alpha(ROSE, 0.98), with_alpha(CREAM, 0.90), 26, 2, 24, 14, 14)


static func card_style(radius := 30) -> StyleBoxFlat:
	return panel_style(with_alpha(Color(0.086, 0.060, 0.102), 0.80),
		with_alpha(GOLD, 0.38), radius, 2, 30, 28, 18)


static func pill(fill: Color, border: Color, radius := 22) -> StyleBoxFlat:
	return panel_style(fill, border, radius, 2, 18, 10, 8)


static func outline(label: Label, size := 6) -> void:
	label.add_theme_color_override("font_outline_color", Color(0.04, 0.025, 0.06, 0.92))
	label.add_theme_constant_override("outline_size", size)


static func heading(label: Label, font_size: int, color := CREAM) -> void:
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	outline(label, 10)


static func apply(root: Control) -> void:
	root.theme = theme()


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var result := Theme.new()
	var font: FontFile = load("res://fonts/NotoSansSC-VF.ttf")
	result.default_font = font
	result.default_font_size = 34

	result.set_color("font_color", "Label", CREAM)
	result.set_color("font_shadow_color", "Label", Color(0.0, 0.0, 0.0, 0.30))
	result.set_constant("shadow_offset_x", "Label", 1)
	result.set_constant("shadow_offset_y", "Label", 1)

	var normal := glass_style(22, 0.86)
	var hover := panel_style(with_alpha(Color(0.20, 0.12, 0.23), 0.94),
		with_alpha(GOLD_LIGHT, 0.90), 22, 2, 22, 12, 12)
	var pressed := panel_style(with_alpha(Color(0.55, 0.32, 0.40), 0.98),
		with_alpha(ROSE, 1.0), 22, 2, 22, 12, 8)
	var disabled := panel_style(with_alpha(PLUM_DEEP, 0.55),
		with_alpha(MUTED, 0.25), 22, 1, 22, 12, 0)
	result.set_stylebox("normal", "Button", normal)
	result.set_stylebox("hover", "Button", hover)
	result.set_stylebox("pressed", "Button", pressed)
	result.set_stylebox("disabled", "Button", disabled)
	result.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	result.set_color("font_color", "Button", CREAM)
	result.set_color("font_hover_color", "Button", CREAM)
	result.set_color("font_pressed_color", "Button", INK)
	result.set_color("font_hover_pressed_color", "Button", INK)
	result.set_color("font_focus_color", "Button", CREAM)
	result.set_color("font_disabled_color", "Button", with_alpha(MUTED, 0.55))
	result.set_font_size("font_size", "Button", 34)
	result.set_color("font_outline_color", "Button", Color(0.05, 0.03, 0.07, 0.88))
	result.set_constant("outline_size", "Button", 4)

	result.set_type_variation("PrimaryButton", "Button")
	result.set_stylebox("normal", "PrimaryButton", primary_style())
	result.set_stylebox("hover", "PrimaryButton", panel_style(
		Color(0.96, 0.74, 0.79, 1.0), with_alpha(CREAM, 0.95), 26, 2, 24, 14, 14))
	result.set_stylebox("pressed", "PrimaryButton", panel_style(
		Color(0.82, 0.48, 0.58, 1.0), with_alpha(CREAM, 0.80), 26, 2, 24, 14, 8))
	result.set_color("font_color", "PrimaryButton", INK)
	result.set_color("font_hover_color", "PrimaryButton", INK)
	result.set_color("font_pressed_color", "PrimaryButton", Color(0.20, 0.08, 0.13))
	result.set_color("font_outline_color", "PrimaryButton", with_alpha(CREAM, 0.0))
	result.set_constant("outline_size", "PrimaryButton", 0)
	result.set_font_size("font_size", "PrimaryButton", 36)

	result.set_type_variation("CardPanel", "PanelContainer")
	result.set_stylebox("panel", "CardPanel", card_style())

	var input := panel_style(with_alpha(PLUM_DEEP, 0.88), with_alpha(GOLD, 0.45),
		18, 2, 20, 12, 6)
	var input_focus := panel_style(with_alpha(PLUM_DEEP, 0.94), with_alpha(ROSE, 0.95),
		18, 2, 20, 12, 10)
	result.set_stylebox("normal", "LineEdit", input)
	result.set_stylebox("focus", "LineEdit", input_focus)
	result.set_stylebox("read_only", "LineEdit", input)
	result.set_color("font_color", "LineEdit", CREAM)
	result.set_color("font_placeholder_color", "LineEdit", with_alpha(MUTED, 0.62))
	result.set_color("caret_color", "LineEdit", ROSE)
	result.set_color("selection_color", "LineEdit", with_alpha(ROSE, 0.30))
	result.set_font_size("font_size", "LineEdit", 34)

	_theme = result
	return _theme
