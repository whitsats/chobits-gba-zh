extends Node

const OUT_PATH := "res://screenshots/frame_2400x1080.png"
const TEXT := "全美上映的同氏自制的电影一个月都没等就打破了票房收入的新纪录推测是这样的……那个……刚才说「以后每天都要充电」，改成「尽量频繁充电」可以吗……？这款游戏每个城市都用不同的服务器，同时还能限制玩游戏的玩家人数。"

func _ready() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(2400, 1080)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.transparent_bg = false
	add_child(vp)

	var bg_tex: Texture2D = load("res://art/bg_classroom_hd.png")
	var font: FontFile = load("res://fonts/NotoSansSC-VF.ttf")

	# 1. 扩展背景：同一张 4x+ 素材铺满，压暗充当侧边延伸
	var cover := TextureRect.new()
	cover.texture = bg_tex
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	cover.modulate = Color(0.45, 0.45, 0.5, 1.0)
	vp.add_child(cover)

	# 2. 高清背景：1:1 像素放置（1440x1080，来自 ROM 160x120 场景区的 16x 推理 + 降采样）
	var crisp := TextureRect.new()
	crisp.texture = bg_tex
	crisp.position = Vector2(480, 0)
	crisp.size = Vector2(1440, 1080)
	crisp.stretch_mode = TextureRect.STRETCH_SCALE
	vp.add_child(crisp)

	# 3. 九宫格对话框
	var panel := NinePatchRect.new()
	panel.texture = load("res://art/ui_panel.png")
	panel.patch_margin_left = 28
	panel.patch_margin_top = 28
	panel.patch_margin_right = 28
	panel.patch_margin_bottom = 28
	panel.position = Vector2(140, 700)
	panel.size = Vector2(2120, 300)
	vp.add_child(panel)

	var name_tag := Label.new()
	name_tag.text = "ちぃ"
	name_tag.add_theme_font_override("font", font)
	name_tag.add_theme_font_size_override("font_size", 36)
	name_tag.add_theme_color_override("font_color", Color8(246, 214, 140))
	name_tag.position = Vector2(200, 660)
	vp.add_child(name_tag)

	var lbl := Label.new()
	lbl.text = TEXT
	lbl.add_theme_font_override("font", font)
	lbl.add_theme_font_size_override("font_size", 38)
	lbl.add_theme_color_override("font_color", Color8(240, 238, 232))
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.position = Vector2(190, 728)
	lbl.size = Vector2(2020, 260)
	vp.add_child(lbl)

	for i in 3:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT_PATH))
	print("saved ", OUT_PATH, " ", img.get_width(), "x", img.get_height())
	get_tree().quit()
