# port/ — Godot 4 触控壳（人形电脑天使心 GBA 移植）

默认入口 `touch_shell.tscn`，安卓与桌面共用；桌面用 Esc 逐级返回。

当前状态、安装包指纹与真机验收清单见 [GBA 移植交接](../docs/plans/gba-port-handoff.md)；
最终树的全量验证（19 个登记套件 + 2 个端到端探针、打包与数据校验）见 `docs/quality/evidence/final_tree_2026-12-05.log`；19 个无头套件的历史记录见 `docs/quality/evidence/final_suite_2026-12-05.log`；存档补写与返回键修复的复验见 `docs/quality/evidence/current_checks_2026-12-06.log`。

## 当前产物（`port/build/`）

| 文件 | 大小 | 说明 |
| --- | --- | --- |
| `touch-shell-debug.apk` | 118,101,271 B | 代码、场景、JSON 清单、63 个音频、应用图标；包名 `com.chobits.chii`，应用名「人形电脑天使心」；不含贴图 |
| `touch-shell-debug.apk.idsig` | 939,489 B | `adb install` 用的 v4 签名分片 |
| `chobits_assets.pck` | 658,439,220 B | 1,925 张贴图（`assets/hd` + `assets/base`），运行时挂载 |
| `debug.keystore` | 2,666 B | debug 签名密钥 |
| `content-coverage.json` | 352,923 B | `build_scenes.py` 的覆盖清单 |
| `runtime_text_manifest.json` | 185,133 B | `scene_checks` 生成的运行时文本清单 |
| `SHA256SUMS` | 173 B | 上面 APK 与 PCK 的校验值，`sha256sum -c SHA256SUMS` 可直接校验 |

装机（无需额外权限，资源包放应用私有外部目录）：

```bash
adb install -r port/build/touch-shell-debug.apk
adb push port/build/chobits_assets.pck /sdcard/Android/data/com.chobits.chii/files/
```

启动时先显示 `splash_screen.tscn`：从 `assets/hd/02_end` 的结局 CG 里随机挑一张淡入，
点击或约 1.6 秒后进入标题。包名 `com.chobits.chii`，应用名「人形电脑天使心」。


## 主线行动地图

底图与地点坐标在 `data/action_map_layout.json` 成对配置：`background` 指向 ROM 直采底图 `01_ui_screens/town_action_map`，
`locations` 给出 9 个地点的归一化锚点（底图左上起算），`source` 记录底图 BG/OAM 与坐标表地址。
底图由 `AssetResolver` 加载并等比缩放；图钉画在锚点上，文字标签贴在旁边。
**图钉本体与文字标签都是可点区域**：`action_map.gd` 的 `_on_pin_input()` 在 `PIN_HIT_RADIUS`（40 画布单位，约 45 物理像素半径）
内取最近图钉并复用该地点按钮的 `pressed`，因此两者提交同一日程分支；地图空白处不选地点。

```bash
# 75 处行动地图、45 种地点组合、450 个布局用例；--require-complete 额外要求 9 个锚点齐备
Godot_v4.7.2-stable_win64_console.exe --headless --audio-driver Dummy --fixed-fps 60 \
  --path port --script res://verify/action_map_layout_probe.gd -- --require-complete
# 当前输出：custom=true、missing={}、views_without_all_anchors=0、layout_cases=450 failures=0
```

## 界面与系统

- 标题页：主按钮显示「开始游戏」或「继续游戏」，已有记录时显示章节/地图时段，并保留独立「新建记录」。
  冷启动从 `SaveSystem.AUTO_SLOT` 恢复自动存档，重装或重启后仍可继续。
- 「存档」：读自动存档，保存/读取 1–3 号手动存档；主槽损坏或截断时读同目录 `.bak` 并记录 `last_recovery`。
- 「设置」：贴图画质偏好；「设置 → 调试工具」里有素材预览与显示区域。
- 「鉴赏」：剧本档案（只读浏览 v0.9.6 全部 7,036 条译文）、CG 鉴赏（145 张事件 CG，只看已解锁/全部）、
  声音测试（63 条真实音频，19 BGM / 24 SE / 20 VOICE）。
- 暂停菜单八项：继续、推进时段、商店、换装、结局回顾、写入自动存档、手动存档、返回标题。
  地图、VN、小游戏都能打开，关闭后回到原场景并重新打开暂停菜单。
- Android 返回键与桌面 Esc 走同一套逐级返回：先关商店/换装等活动界面并回到暂停页，再继续原有地图或对白；
  日期卡和履历也按此顺序收起。活动界面打开时 Enter/空格不再推进剧情。
- 日程：`GameState.advance_period()` 上午→下午→晚上→次日，跨天与存档同一次 checkpoint 落盘；
  第 14 天晚上返回 `ERR_UNAVAILABLE` 不越界。
- 商店/换装（`shop_catalog.gd` + `shop_items.json`，明确是移植层合成商品）：购买、扣款、加服装一次写档，
  余额不足不扣款、重复购买不二次扣款、换装读档恢复。
- 主线日程：`game/day_flow.gd` 按 `vm_dayNN_flow` 执行 Event / NextTime / SetEventPoint / ViewMap 与 Day 8 子流程，
  事件交给 `vn_screen.gd` 播放，播到 `end` 回到日程；进度写在 `GameState.flow`，冷启动可从中断块继续。
- 结局：`ending_registry.gd` 读 10 个原版 `02_end` 槽位；解锁条件取 `event_vm.json` 的 10 个 END 块（`0x36` call），
  由 `EventRunner.vm_condition_met()` 求值并标 `condition_status=vm_decoded`，`endings.json` 只保留资源槽位。
- 结局/CG 跨周目解锁存在 `user://ending_profile.json`。每次启动扫描自动档和 3 个手动档，补回已写入槽位但尚未写入全局档的解锁。槽位和全局档的主文件损坏时都尝试读取 `.bak`。如果全局档写入失败，下次覆盖自动档前会先重试。
- 事件规则：`event_runner.gd` 供 VN、地图与日程共用，支持 `flag`/`not_flag`/`day`/`period`/`stat`/`all`/`any`/`not`
  以及 VM 条件（`flag`/`stat`/`const`/`0x36` call）；效果走 `apply_effects()`（`stat`/`money`/`flag`），
  `once` 令牌先写自动档再发奖，读档重放不二次入账。
- 存档格式 version 2：每个 VN 节点带稳定 `id`（台词节点为 `say:<台词 key>`），旧档按 `legacy_nodes_v1.json`
  的冻结映射迁移，未知版本拒绝读入并保留当前进度。

## 资产与音频

`port/assets/` 由 `tools/port/pack_assets.py` 从 `local/port/assets_extracted/` 与 `redraw_out/` 生成，可重复执行：

| 目录 | 内容 |
| --- | --- |
| `assets/base/` | 1,634 PNG（`input_4x` 1,105 项 4× 资产 + 小游戏 192 个唯一帧 + 开场手部 27 个唯一帧 + 310 个 `exact_duplicate_of` 复制项） |
| `assets/hd/` | 291 张已验收重绘，含 6 张按原比例返工的竖向长图 |
| `assets/manifest.json` | kaggle_pack 索引，含 `target_hd_size` / `canvas_bbox` / `exact_duplicate_of` |
| `assets/pack_report.json` | 合包计数、跨目录去重与跳过清单 |

`AssetResolver` 按 `<category>/<id>.png` 先查 `hd/` 再回退 `base/`；`bust_part_offset()` 返回
`dx = (part.canvas_bbox[0] - outfit.canvas_bbox[0]) * 4`。`AssetStage` 等比适配任意舞台尺寸，竖向长图按宽度铺满并可拖动。

音频由 `tools/port/extract_rom_audio.py` 用原版 ROM 的 SOUND 菜单播放，BizHawk 44.1 kHz 数字输出后裁导航音转 OGG：
19 BGM（B05 在原版符号表里不存在）、24 SE、20 VOICE，共 63 个文件在 `port/audio/`。
SE 的长短按真实波形判定：先做每声道中位数去直流再找静音结束（`S30_MMV` 实为 0.942 秒一次性 SE，不是循环）。

运行时 `audio_layer.gd`（autoload `AudioLayer`）按 `data/audio_manifest.json` 在
`res://audio/{bgm,se,voice}/<name>.ogg|wav|mp3` 查找：BGM 切换并循环，SE 一次性，VOICE 在换行时打断；
缺失只记录 `[audio] missing` 并汇总到 `user://audio_missing_manifest.json`，不用占位音。

## 启动序列

新建记录后 `game.tscn` 播放 `data/startup_sequence.json` 的 9 段共 135 个时间轴条目（91.50 s），再交还 `prologue:0`：

| 段 | 条目 | 对应原版 `t_op` | 画面 |
| --- | --- | --- | --- |
| `lightning` | 2（1.50 s） | 3.82–5.32 s | `03_c14/op_lightning`，前 0.35 s 代码白闪 |
| `eye_wake` | 38 | 5.32–13.57 s | `03_c14_anim/eye_wake_s1_*` 12 + `s2_*` 18 + `g8_chii_iris_*` 8 |
| `title_logo` | 1（5.35 s） | 13.57–18.92 s | `01_ui_screens/title_chobits_logo` |
| `intro_cuts` | 16 | 18.92–45.12 s | `03_c14/c14_00..15`，含 07–10 四连快切 |
| `turns` | 17 | 45.12–54.42 s | `g6a` 6 + `g6b` 6 + `c14_16..18` 往返 |
| `chorus_cuts` | 5 | 54.42–71.82 s | `c14_19..23` |
| `hands` | 28（3.20 s，8.75 fps） | 71.82–75.02 s | `04_op_hands_anim_bg` + `04_op_hands_anim_rgba` 各 28 |
| `finale_cuts` | 13 | 75.02–88.12 s | `c14_24` + `g7_hideki` 7 + `c14_25..29` |
| `closing_eyes` | 15（7.20 s） | 88.12–95.32 s | `03_c14_anim/g15_chii_*` |

每帧带 `t_start/t_end`，按原版冷启动实录（`local/analysis/op_boot/op_full.wav`，`t_op` 3.82 s 起）分段时间对齐；
B01 从 **0 ms** 非循环起播，时间轴结束停止 B01，序章首节点接 B15（0 ms、循环）。
掉帧时按墙钟追帧（测试断言落后 1.6 s 后直达 `eye_wake`）；起播后 800 ms 守卫内的第一个点击只被消费、不跳过 OP，
守卫结束后点击/触摸/任意按键可跳过，`op_seen` 在结束后写入。

**启动账本**：时间轴实际调度 **160 个唯一资产** = `03_c14_anim` 72 + `03_c14` 31（30 张切图 + `op_lightning`）
+ 手部 56 + 标题卡 1。前 72 个动画文件里有 4 个 `exact_duplicate_of`（`g7_hideki_00`→`c14_24`、
`g6a_chii_turn_05`→`c14_18`、`g6b_hideki_turn_03`/`_05`→`c14_17`），所以 manifest 口径是 **72−4=68** 个去重条目；
按像素 `pixel_sha1` 去重是 **71**（`g6b_hideki_turn_03` 与 `_05` 同像素）。68 是 manifest 的去重口径，
不是像素唯一数，也不是另一段 68 帧过场。`startup_checks` 断言 72/68/31/28/28 账本、160 项唯一资产、
每段条目数、`t_start/t_end` 无缝累计 91.50 s 与 B01 0 ms 非循环。

## 无头检查

从干净 clone 起步时先跑一次导入，生成 `.godot/global_script_class_cache.cfg`；跳过这一步，`GameState` 等 autoload 会因为 `class_name` 未注册而在解析阶段报 `Identifier "MinigameEngine" not declared`：

```bash
$Godot --headless --path port --import
```

所有探针必须用**独立空 `APPDATA`**（例如 `export APPDATA=$PWD/.tmp/app_xxx`）：本机日常存档在
`%APPDATA%/Godot/app_userdata/ChobitsPort`，不隔离时 `mainline_probe` 会读到「继续游戏」而误报。

```bash
Godot=local/dl/Godot_v4.7.2-stable_win64_console.exe

$Godot --headless --path port res://tests/asset_checks.tscn            # 74
$Godot --headless --audio-driver Dummy --path port res://tests/audio_op_checks.tscn   # 94
$Godot --headless --path port res://tests/day_flow_checks.tscn         # 52
$Godot --headless --fixed-fps 60 --path port res://tests/ending_gallery_checks.tscn   # 74
$Godot --headless --fixed-fps 60 --path port res://tests/event_rules_checks.tscn      # 106
$Godot --headless --path port res://tests/minigame_checks.tscn         # 175
$Godot --headless --path port res://tests/scene_checks.tscn            # 18516
$Godot --headless --fixed-fps 60 --path port res://tests/save_migration_checks.tscn   # 33
$Godot --headless --fixed-fps 60 --path port res://tests/save_recovery_checks.tscn    # 12
$Godot --headless --fixed-fps 60 --path port res://tests/schedule_checks.tscn         # 47
$Godot --headless --fixed-fps 60 --path port res://tests/shop_wardrobe_checks.tscn    # 36
$Godot --headless --audio-driver Dummy --path port res://tests/startup_checks.tscn    # 43
$Godot --headless --path port res://tests/vn_click_checks.tscn         # 85
$Godot --headless --path port res://tests/pack_checks.tscn -- build/chobits_assets.pck  # 23
$Godot --headless --path port res://verify/gallery_checks.tscn         # 170
$Godot --headless --path port res://verify/sound_room_checks.tscn      # 112
$Godot --headless --audio-driver Dummy --fixed-fps 60 --path port res://verify/op_handoff_probe.tscn  # 29
$Godot --headless --audio-driver Dummy --fixed-fps 60 --path port --script res://verify/mainline_probe.gd  # 59
$Godot --headless --fixed-fps 60 --path port --script res://verify/day_flow_probe.gd     # 77
$Godot --headless --fixed-fps 60 --path port --script res://verify/story_continuity_probe.gd  # 36
```

第 19 个套件是上面「主线行动地图」里的 `action_map_layout_probe --require-complete`（450 个布局用例）；
外加 `day_flow_probe`、`story_continuity_probe` 两个端到端探针。`final_suite_2026-12-05.log` 记录 19 个套件，
`full_regression_2026-12-07.log` 记录当前数据下 21 个目标全部 rc=0。

`tests/` 里是断言套件，`verify/` 里是探针与截图工具（`ui_aspect_capture`、`stage_capture`、`startup_capture`、
`game_capture`）——截图输出在 `port/screenshots/`，改动布局后可重建。

`scene_checks.gd` 每次运行都扫描 26 个运行时 UI 源文件与 `scenes.json` 的显示字段，按 v0.9.6 译稿做正向比对，
非译稿项必须列进 `tests/runtime_text_whitelist.json` 并写明理由；当前 `total=704 translation=452 whitelist=252 unaligned=0`，
清单写入 `build/runtime_text_manifest.json`。把「开始游戏」改成「开始游戏X」会让场景检查退出码为 1。

内容侧（`scenes.json`、覆盖清单、译稿同步）由 Python 侧编译与校验：

```bash
python -B tools/port/build_scenes.py --check     # 只编译 + 静态校验，不写 scenes.json
python -B tools/port/build_scenes.py --verify    # -> port/data/scenes.json + port/build/content-coverage.json
python -m unittest discover -s tools/port/tests -v
python -B tools/port/verify_translation_sync.py --verify
```

## 截图基线与出图

首次或资产变更后先导入 1,925 张贴图（无头即可）：

```bash
Godot=local/dl/Godot_v4.7.2-stable_win64_console.exe
$Godot --headless --path port --import
```

截图回归用真实资产合成 1920×1080 与 2400×1080 两个舞台，写到 `port/screenshots/assets/stage_*.png`，
基线在同目录 `baseline/`；首次运行自动建立基线，之后按平均绝对误差 **MAE ≤ 1/255** 比对
（2026-12-05 复跑：1920×1080 MAE 0.805、2400×1080 0.000）。改动舞台后删掉对应基线文件再跑即可重建：

```bash
$Godot --path port --resolution 640x360 res://verify/stage_capture.tscn   # -> STAGE_SCREENSHOT_OK
```

窗口分辨率不影响出图：`stage_capture` 与 `game_capture` 都用 `SubViewport` 按目标尺寸独立渲染。
其余出图入口：`game_capture.tscn`（VN / 行动地图 / Lv13 小游戏各一张 1920×1080）、
`ui_aspect_capture.tscn`（16:9 / 18.8:9 / 19.5:9 / 20:9 / 21:9 五个比例，输出目录可用 `GBA_UI_CAPTURE_DIR` 指定）、
以及 `gallery_checks` / `sound_room_checks` 跑断言时顺带出的 `gallery_*` / `sound_room_*` 截图（`-- --size 1920x1080` 只跑单一尺寸）。

`screenshots/startup/` 由 `startup_capture.tscn` 按当前 `startup_sequence.json` 现出（当前这批为 2026-12-05 由 v2 时间轴重出），不是固定帧号：
每段取首/末帧（段长 ≥6 时再取中间帧），再加闪电白闪帧与相邻普通帧，共 **23 张 OP 关键帧**，加标题、新建记录 2 张，合计 25 PNG + `manifest.json`。
manifest 记录帧号、`t_start/t_end`、段、资产、BGM 与每张的 SHA-256；`t_start` 从时间轴 0 s 起算，
对应原版 `t_op = t_start + 3.82 s`（例：`title_logo` 在 manifest 为 9.75 s，即 `t_op` 13.57 s）。

```bash
$Godot --path port --resolution 640x360 --audio-driver Dummy res://verify/startup_capture.tscn   # -> STARTUP_CAPTURE_OK
```

该目录被 `.gitignore` 排除，是 PC `SubViewport` 渲染（OP 960×720、标题 1080×1920，HD 优先，与运行时默认一致），不是真机截图；
时间轴或布局改动后重跑同一命令即可，勿拿旧图当账本证据。

## Android 导出（APK 与贴图分离）

```bash
Godot=local/dl/Godot_v4.7.2-stable_win64_console.exe

# 1) 资源包（preset "Android Assets"，只含 assets/hd + assets/base）
$Godot --headless --path port --export-pack "Android Assets" build/chobits_assets.pck

# 2) APK（preset "Android"，exclude 掉 assets/hd、assets/base，保留 JSON 清单与音频目录）
$Godot --headless --path port --export-debug "Android" build/touch-shell-debug.apk

# 3) 分开校验 + 重新生成校验文件
python tools/port/verify_apk.py port/build/touch-shell-debug.apk port/build/chobits_assets.pck
$Godot --headless --path port res://tests/pack_checks.tscn -- build/chobits_assets.pck
cd port/build && sha256sum touch-shell-debug.apk chobits_assets.pck > SHA256SUMS && sha256sum -c SHA256SUMS
```

两个 preset 的过滤器是导出成败的关键：

- `Android` 用 `export_filter="all_resources"`：`game.gd` 用 `load("res://game/vn_screen.gd")` 动态加载屏幕脚本，
  `scenes` 模式只带场景依赖会漏掉它们（实机进游戏直接 `SCRIPT ERROR`）。
  `exclude_filter` = `assets/hd/*,assets/base/*,tests/*,verify/*,build/*,screenshots/*,main.tscn,main.gd,art/*`；
  `include_filter` = `assets/*.json,data/*.json` + 三类音频的 ogg/wav/mp3。
  漏掉 `assets/*.json` 时 `res://assets/manifest.json` 不在包内，`AssetResolver` 读到空目录、全部资产退回 `base/`。
- `Android Assets` 用 `export_filter="scenes"` + `include_filter="assets/hd/*.png,assets/base/*.png"`，只出 PCK。
- 校验口径：`verify_apk.py` 要求 APK 内 0 张内嵌贴图、325 个条目、11 个运行时 JSON 与磁盘逐字节一致；
  `pack_checks` 再核对 PCK 内 291 张 hd（全部重绘）与 1,634 张 base 及其尺寸。
- `mount_asset_pack()` 幂等：工程目录里已有贴图（`assets/hd/01_bg/BG_motoheya_m.png` 可解析）时直接标记「内置贴图」，
  编辑器与无头测试不受影响；否则依次查 `res://`、`user://`、可执行文件旁、
  `/sdcard/Android/data/<包名>/files/`、`/sdcard/`、`/sdcard/Download/`。
  想证明「只靠包能跑」，把 `assets/hd`、`assets/base` 临时移出工程目录后再跑 `pack_checks`。

### Android 十路线 QA 包

在独立工程副本中使用 `Android` 导出配置，将 `package/unique_name` 设为 `com.chobits.port.routeqa`，
从 `exclude_filter` 移除 `verify/*`，并将 `command_line/extra_args` 设为 `-- --all-cases`。
将副本的 `project.godot` 中 `run/main_scene` 设为 `res://verify/device_routes.tscn`，按上述命令将 APK
导出到 `build/touch-shell-routeqa-debug.apk`（自动跑十条结局路线并核对结局画廊 10/10）。安装 QA 包，将同一份 `chobits_assets.pck` 推到
`/sdcard/Android/data/com.chobits.port.routeqa/files/`，启动后用 `adb logcat` 查看 `[device-routes]` 日志。
测试会反复开新档。Android 跑测入口在启动用例前检查 QA 包的内部存档目录。日常游玩的 APK 使用
`com.chobits.chii`，导出配置继续排除 `verify/*`；QA 包只用于自动跑测，验证完应卸载，
手机上只保留正式包。

## 全屏与刘海

`screen/edge_to_edge=true` 不能省：不开时 MIUI 按刘海安全区把整个窗口内缩 124px，左侧出现纯黑边，
连 Godot 的灰色加载页也缩在里面。开启后内容铺到刘海与系统栏下方，配合 `screen/immersive_mode=true` 隐藏状态栏/导航栏。
运行时由 `safe_margins.gd` 每 0.5 s 读一次安全区，把 cutout 设备像素换算成 canvas 坐标，只在实际被遮挡的边生效；
`vn_screen.gd`、`map_screen.gd`、`minigame_screen.gd` 在 `_layout()` 里消费这组边距。

「新建记录」输入名字时只为输入框让位：输入框已在键盘上方就不动页面，被盖住才上移最小距离；
「开始」被键盘挡住时用键盘完成键提交（`text_submitted`）。收键盘、结束时统一走 `_leave_name_entry_mode()`，
不会把整局游戏留在非全屏状态。

## 已知边界

原版 VM 已经解出：`event_script_disasm.json` 反汇编 `0x8003dc4` 解释器（opcode 表 `0x93690`、符号表 `0x4d140`），
`scenes.json` 由此生成 14 天 `vm_dayNN(_flow)`、120 个 `vm_Event*` 场景与 10 个结局的 `conditions`。
仍存的数据边界在资料里显式标注，运行时不猜：

- `SelectDay*`：14 个可加载 Select 场景的 42 个选项全部指向已解码 Event 场景；45 个 `_unresolved_` 回退场景已删除。
  `SelectDay15` 是无 `events` 的孤立尾声包装，保留在 `event_vm.json` 作诊断，不生成可玩场景。
- 资源 index：`DrawFace` 4,984 处 / 68 个唯一值全部按 ROM `0x92a68` KAO 表解为 `角色号<<4 | 表情帧`；
  `DrawBg`/`DrawEventBg` 486 处中 482 处按 `0x9103c` 解出，4 处是原版 `dammy_asc` 空白占位；
  服装 30 处 / 10 个唯一值按 `0x925a0` 服装表映射到 `04_chii_bust_rgba`。全部为 `rom_table_verified`，没有 `unknown`。
- `S10`：ROM 的 SE 名称表从 `S09_Pause` 直接跳到 `S11_Param_Up`，没有 S10 音频；`AddChiParam*` 的 PlaySound(10) 标为 `rom_absent`，运行时不再报缺失。
- CG 鉴赏的「原版收藏 ID」仍未解出；鉴赏按实际显示过的 `02_cg` 解锁，不伪造条件。
- 建筑与地名的语义对应仍建议用原版实拍人工复核：坐标来自 ROM，自动检查只证明配置与触控布局。
