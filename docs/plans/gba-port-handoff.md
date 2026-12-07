# GBA 移植交接（2026-12-06 更新）

交接对象是 `D:\Code\Chobits\gba` 的 Godot 安卓移植，工程入口在 `port/project.godot`。先从同一工作区复验。汉化基线为 v0.9.6，移植方案见 [V3](2026-11-28-port-v3.md)，工程与资源说明见 [port README](../../port/README.md)。

## 当前状态（2026-12-06）

- 主线从序章进入第 1–14 天日程，现有流程可从地图选地点、进事件、结算小游戏、保存和续档。十条结局路线（END1–END10）已全部走通；本次补齐了日常育成属性成长与 `flag_18` 来源，并把 `0x27` 修正为严格 `>`（详见 [V3](../plans/2026-11-28-port-v3.md)）。
- 行动地图已换成 ROM 直采底图 `01_ui_screens/town_action_map`，九个地点锚点在 `port/data/action_map_layout.json` 中成对配置，`source` 字段记录底图 BG/OAM 与坐标表地址。严格检查已通过：`custom=true`、`missing={}`、`views_without_all_anchors=0`（75 处行动地图、45 种组合、450 个布局用例、0 失败）。
- 地点有两个等价入口：玫瑰色**图钉本体**（`action_map.gd` 的 `PIN_HIT_RADIUS = 40` 画布单位，约 45 物理像素半径；取最近图钉并复用该地点按钮的 `pressed`）和旁边的**文字标签**。两者提交同一日程分支，地图空白处不选地点。
- 本轮打磨已进入本构建：首屏（标题→OP 交接）、背景切换、BGM 切换、地图（描边/压暗/图钉/日期胶囊）与暂停菜单、鉴赏、声音测试；声音测试详情曲名与 `audio_manifest.json` 一一对应（63 条 `id`/`name` 配对断言）。文档与 `port/build` 已按最终包对齐，`SHA256SUMS` 校验通过。
- 安装包：`port/build/touch-shell-debug.apk`（118,101,271 B，包名 `com.chobits.chii`、应用名「人形电脑天使心」，2026-12-07 用十条结局数据重导出并加入随机结局 CG 启动图，SHA256 `5455e2b16cb80b5b863f5f333b19b490331ea31ac1ebe300d939fc6ac5ddc8dd`；含全局结局/CG 解锁档、写入失败补写、返回键修复、早操/育成成长与 `flag_18` 来源）+ `port/build/chobits_assets.pck`（658,439,972 B，SHA256 `2fd6e6a8db3f445a4d88cca8c97d710f4bc3f176db24fe603c839333c92f5d1d`，与当前 `port/assets` 逐文件对齐）。2026-12-07 在 POCO 2509FPN0BC（HyperOS V816，Android 17）装机：正式包启动即挂载 PCK（manifest 1636 项）无脚本错误；QA 包（`com.chobits.port.routeqa`）自动跑完十条真实路线，`SUMMARY cases=10 failures=0`，结局画廊 `已达成 10/10`。12-05 的历史真机证据（首屏→新建记录→OP→序章→推进→存档→冷启动续档、10 分钟 soak、用户手打尾声 5–10 六条完整路线、代理 QA 探针六路线）对应旧包，保留作历史记录。三种验收分开记录（详见最终证据日志）。
- 结局/CG 解锁已改为全局档 `user://ending_profile.json`：新建记录只清当前局；每次启动扫描自动档和 3 个手动档，补回已写入槽位但尚未写入全局档的解锁，写失败时下次覆盖自动档前先重试。本次修复后十条结局都有真实路线证据（每条路线独立存档目录，`ENDING_ROUTES_OK (10/10)`）；设备上的 6/10 对应 12-05 历史包，12-07 新包在 2509FPN0BC 上已是 10/10。
- 证据：本轮修复复验见 [current_checks_2026-12-06.log](../../docs/quality/evidence/current_checks_2026-12-06.log)；当前数据 21 个目标的全量回归见 [full_regression_2026-12-07.log](../../docs/quality/evidence/full_regression_2026-12-07.log)（rc 全 0）；最终树全量验证见 [final_tree_2026-12-05.log](../../docs/quality/evidence/final_tree_2026-12-05.log)，更早的 19 套无头回归见 [final_suite_2026-12-05.log](../../docs/quality/evidence/final_suite_2026-12-05.log)；本轮真机截图见 `.tmp/device/04_unlocked.png`（标题）、`05_new_record.png`（新建记录）、`07_op.png`（OP）、`08_vn.png`（序章立绘/对白）、`12_resume.png`（续档）、`13_cold_resume.png`（冷启动续档）。

## 剩余工作

1. 真机首屏→新建记录→OP→序章→推进→存档→冷启动续档→Day1 下午地图/事件与 10 分钟自动推进由代理验收；尾声 5–10 六条结局由用户在手机上手动完成完整路线并通过；代理另用 QA 探针在真机自动跑完六条完整路线（6/0，非手点）作为补充；2026-12-07 在 2509FPN0BC 上扩到十条（10/0，含四条新增路线的育成/`flag_18` 策略）。代理未逐日旁观用户路线；Day1–Day14 的逐日回归仍以 PC 真实控制器路线为证据。
2. 可选：用原版 GBA 实拍复核建筑与地名对应关系（坐标已从 ROM 直接解出，此步只做人工看图确认）。
3. 仅剩语义/资料缺口：CG 鉴赏的原版收藏 ID；建筑与地名对应仍需原版实拍人工复核。`SelectDay` 回退、`DrawFace`/背景/服装 index 已在 2026-12-05 收掉（详见 README「已知边界」）。结局/CG 跨周目全局档已完成。

## 从哪里接手

| 路径 | 负责的行为 |
| --- | --- |
| [port/game/day_flow.gd](../../port/game/day_flow.gd) | 日程和地点分支。`map_options()` 把 VM 行动点编号转成显示选项，保留 `flow_point` 和 `vm_arg1`。 |
| [port/game/game.gd](../../port/game/game.gd) 和 [port/game/vn_screen.gd](../../port/game/vn_screen.gd) | `_on_day_flow_map()` 进入主线地图，`present_flow_choice()` 接入画面、暂停、履历和续档。 |
| [port/game/action_map.gd](../../port/game/action_map.gd) | 主线地图显示、地点标记、触控、安全区和缺锚点列表。 |
| [port/game/map_screen.gd](../../port/game/map_screen.gd) | 旧切片地图入口。验证第 7 天行动地图时应走主线日程。 |
| [port/verify/action_map_layout_probe.gd](../../port/verify/action_map_layout_probe.gd) | 枚举所有主线地点组合，检查两种字号、五种横屏的按钮尺寸、重叠、越界和锚点。 |

## 在本机复验

安装或使用已有的 Godot 4.7.2。工作区的可执行文件在 `local/dl/Godot_v4.7.2-stable_win64_console.exe`。`port/assets/base`、`port/assets/hd` 和 `port/audio` 使用现有本地测试素材。源码提交包括运行数据和资源清单，完整画面和音频检查仍依赖这些本地文件。安卓构建的 APK 和贴图 PCK 分离，导出与装机命令见 [port README](../../port/README.md#android-导出apk-与贴图分离)。

从仓库根目录运行以下 PowerShell。每个命令使用独立的 `APPDATA`，避免探针写入日常存档和阅读偏好。布局取证使用桌面渲染。

```powershell
$godot = (Resolve-Path 'local/dl/Godot_v4.7.2-stable_win64_console.exe').Path
$qa = Join-Path $env:TEMP ('gba-port-qa-' + [guid]::NewGuid().ToString('N'))
$oldAppData = $env:APPDATA
$oldCaptureDir = $env:GBA_UI_CAPTURE_DIR
function Use-GbaQaProfile($name) {
    $env:APPDATA = Join-Path $qa $name
    New-Item -ItemType Directory -Path $env:APPDATA -Force | Out-Null
}
try {
    Use-GbaQaProfile 'map'
    & $godot --headless --path port --audio-driver Dummy --fixed-fps 60 --script res://verify/action_map_layout_probe.gd

    Use-GbaQaProfile 'map-complete'
    & $godot --headless --path port --audio-driver Dummy --fixed-fps 60 --script res://verify/action_map_layout_probe.gd -- --require-complete

    Use-GbaQaProfile 'day-flow'
    & $godot --headless --path port --audio-driver Dummy --fixed-fps 60 --script res://verify/day_flow_probe.gd

    Use-GbaQaProfile 'click'
    & $godot --headless --path port --audio-driver Dummy --fixed-fps 60 res://tests/vn_click_checks.tscn

    Use-GbaQaProfile 'screens'
    $env:GBA_UI_CAPTURE_DIR = Join-Path $qa 'screenshots'
    & $godot --path port --audio-driver Dummy --resolution 640x360 res://verify/ui_aspect_capture.tscn
} finally {
    $env:APPDATA = $oldAppData
    $env:GBA_UI_CAPTURE_DIR = $oldCaptureDir
}
```

> 探针必须用独立的空 `APPDATA`。本机 `%APPDATA%/Godot/app_userdata/ChobitsPort` 有日常存档，直接跑 `mainline_probe` 会读到「继续游戏」而误报失败。

| 检查 | 2026-12-05 全量结果 |
| --- | --- |
| 行动地图组合 | 450 个布局用例，0 失败。 |
| 行动地图 `--require-complete` | 退出 0：`custom=true`、`missing={}`、`views_without_all_anchors=0`。 |
| 日程 | `day_flow_checks` 50 / `schedule_checks` 47，0 失败。 |
| 剧本与场景 | `scene_checks` 18516，0 失败。 |
| VN 点击 | `vn_click_checks` 85，含点图钉、点标签、空白不选、独立底图坐标、返回键逐级关闭活动界面。 |
| 鉴赏与声音测试 | `gallery_checks` 170（两种横屏）、`sound_room_checks` 112。 |
| 首屏与音频 | `startup_checks` 43、`audio_op_checks` 94、`op_handoff_probe` 29。 |
| 其余系统 | `event_rules` 106、`minigame` 175、`save_migration` 33、`save_recovery` 12、`shop_wardrobe` 36、`ending_gallery` 74、`asset_checks` 74、`pack_checks` 23。 |
| 主线 E2E | `mainline_probe` 59，含自动/手动存档、读档恢复、返回标题继续；另有 `day_flow_probe` 77、`story_continuity_probe` 36。 |
| 十条结局路线 | END1–END10 各路线均无失败（END7 158、END9 163、END5 160、END6 165、END8 163、END10 163、END1/2/3 158、END4 153），收尾 `ENDING_ROUTES_OK (10/10)`；`ending_reachability.py` 输出 `ENDING_REACHABILITY_OK`。需要复跑时在仓库根目录用 Git Bash 执行 `bash tools/qa/run_ending_routes.sh`。 |

## 已完成的旧验收项

1. 完整城镇底图及其地点坐标：已由 `port/data/action_map_layout.json` 提供（`01_ui_screens/town_action_map` + 9 个锚点）。
2. 九个地点的有效锚点：严格检查退出 0，输出 `custom=true`、`missing={}`、`views_without_all_anchors=0`。
3. 同一版本 APK/PCK：已导出并在 24069RA21C 上装机验收过图钉点击、跳过、保存、退出与继续游戏。
4. 建筑与地名的人工对照仍属可选项（坐标来自 ROM，检查只证明配置与触控布局，不证明语义对应）。

原版 GBA 实拍（供人工对照）位于 `C:\Users\whits\.codex\visualizations\2026\12\03\01a239e8-d05e-72e1-b63a-f06682cc85b2\`，文件名为 `gba-original-day2-map.png` 和 `gba-original-day7-map.png`。
