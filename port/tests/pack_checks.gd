extends Node
## 校验分离出去的贴图包（APK 只带壳，贴图在 chobits_assets.pck）：
##   Godot_v4.7.2-stable_win64_console.exe --headless --path port \
##       res://tests/pack_checks.tscn -- build/chobits_assets.pck
## 以 replace_files=true 挂载，并配合「把 assets/hd、assets/base 移出工程目录」运行，
## 证明读到的是包内副本。期望清单来自 manifest：needs_redraw=291 即 hd 全集，
## 其余 1,634 项（去掉 2 个占位）为 base 全集。任一断言失败以退出码 1 结束。

const MANIFEST_PATH := "res://assets/manifest.json"
const HD_ROOT := "res://assets/hd"
const BASE_ROOT := "res://assets/base"
const HD_TOTAL := 291
const BASE_TOTAL := 1634
const LONG_EDGE := 2048
const SKIP_TIER := "placeholder_or_dup_skip"

const SAMPLES := [
	["01_bg", "prolog01", 1920, 2048],
	["02_prologue", "004_pro_grp04", 1638, 2048],
	["02_cg", "019_grp04", 1862, 2048],
	["02_cg", "039_grp24", 1412, 2048],
	["02_cg", "092_grp77", 1280, 2048],
	["02_cg", "118_grp103", 1280, 2048],
]

## 启动/开场实际引用的素材，必须在只挂 PCK（工程 assets 目录移出）时可加载。
const STARTUP_ASSETS := [
	["01_ui_screens", "title_stripe_bg"],
	["01_ui_screens", "title_chobits_logo"],
	["03_c14", "op_lightning"],
	["03_c14_anim", "eye_wake_s1_00"],
	["03_c14_anim", "g6b_hideki_turn_05"],
	["04_op_hands_anim_bg", "op_bg_00"],
	["04_op_hands_anim_rgba", "op_hands_00"],
]

var _failures := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var pack := args[0] if args.size() > 0 else "res://build/chobits_assets.pck"
	_check(ProjectSettings.load_resource_pack(pack, true), "挂载 %s" % pack)

	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	var assets: Array = (parsed as Dictionary).get("assets", []) if parsed is Dictionary else []
	_check(assets.size() == 1636, "manifest %d 项" % assets.size())

	var hd_loaded := 0
	var hd_missing := 0
	var base_loaded := 0
	var base_missing := 0
	for entry: Dictionary in assets:
		var key := "%s/%s.png" % [entry.get("category", ""), entry.get("id", "")]
		if bool(entry.get("needs_redraw", false)):
			if ResourceLoader.exists(HD_ROOT.path_join(key), "Texture2D"):
				hd_loaded += 1
			else:
				hd_missing += 1
				if hd_missing <= 5:
					printerr("[pack] 缺失 hd/", key)
		if str(entry.get("redraw_tier", "")) != SKIP_TIER:
			if ResourceLoader.exists(BASE_ROOT.path_join(key), "Texture2D"):
				base_loaded += 1
			else:
				base_missing += 1
				if base_missing <= 5:
					printerr("[pack] 缺失 base/", key)

	_check(hd_missing == 0 and hd_loaded == HD_TOTAL,
		"hd 可加载 %d/%d，缺失 %d" % [hd_loaded, HD_TOTAL, hd_missing])
	_check(base_missing == 0 and base_loaded == BASE_TOTAL,
		"base 可加载 %d/%d，缺失 %d" % [base_loaded, BASE_TOTAL, base_missing])

	for asset: Array in STARTUP_ASSETS:
		var key := "%s/%s.png" % [asset[0], asset[1]]
		_check(ResourceLoader.exists(BASE_ROOT.path_join(key), "Texture2D"),
			"启动素材 base/%s" % key)

	for sample: Array in SAMPLES:
		var path := HD_ROOT.path_join("%s/%s.png" % [sample[0], sample[1]])
		var texture := ResourceLoader.load(path, "Texture2D") as Texture2D
		if texture == null:
			_check(false, "读取 %s" % path)
			continue
		var size := Vector2i(texture.get_width(), texture.get_height())
		var expected := Vector2i(int(sample[2]), int(sample[3]))
		_check(size == expected, "%s %d×%d（期望 %d×%d）" % [sample[1], size.x, size.y, expected.x, expected.y])
		_check(maxi(size.x, size.y) == LONG_EDGE, "%s 长边 %d" % [sample[1], maxi(size.x, size.y)])

	if _failures > 0:
		printerr("[pack-checks] 失败 %d 项" % _failures)
		get_tree().quit(1)
		return
	print("[pack-checks] %d 项检查，失败 0 项" % (4 + STARTUP_ASSETS.size() + SAMPLES.size() * 2))
	print("PACK_CHECKS_OK")
	get_tree().quit(0)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("[pack] PASS ", label)
	else:
		printerr("[pack] FAIL ", label)
		_failures += 1
