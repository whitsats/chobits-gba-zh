# GBA 移植交接（2026-12-03）

交接对象是 `D:\Code\Chobits\gba` 的 Godot 安卓移植，工程入口在 `port/project.godot`。先从同一工作区复验。汉化基线为 v0.9.6，移植方案见 [V3](2026-11-28-port-v3.md)，工程与资源说明见 [port README](../../port/README.md)。

## 当前状态

- 主线从序章进入第 1–14 天日程，现有流程可从地图选地点、进事件、结算小游戏、保存和续档。现有六条结局路线已走通。
- 主线地图显示现有城镇底图。图上的标记与底图共用归一化坐标。地点的可用性、选择后的分支和自动存档仍由日程控制器管理。地图上可打开菜单和履历，也可结束当前时段。
- **原版地图布局尚未验收。** 当前使用的 `map_town_zoomed` 与实拍画面有差异，国分寺家（`koku`）、关预备校（`seki`）、DUKLYON（`duk`）缺少已验证的底图锚点。全量检查枚举到 75 处行动地图、45 种地点组合，其中 30 处至少缺一个锚点。缺锚点的可选地点会出现在图旁，剧情仍可继续。
- 本轮主要证据来自 Windows 上的 Godot 桌面检查。新地图尚未做同版本安卓真机验收。旧 APK 或旧设备截图不能代替此次验收。

## 从哪里接手

| 路径 | 负责的行为 |
| --- | --- |
| [port/game/day_flow.gd](../../port/game/day_flow.gd) | 日程和地点分支。`map_options()` 把 VM 行动点编号转成显示选项，保留 `flow_point` 和 `vm_arg1`。 |
| [port/game/game.gd](../../port/game/game.gd) 和 [port/game/vn_screen.gd](../../port/game/vn_screen.gd) | `_on_day_flow_map()` 进入主线地图，`present_flow_choice()` 接入画面、暂停、履历和续档。 |
| [port/game/action_map.gd](../../port/game/action_map.gd) | 主线地图显示、地点标记、触控、安全区和缺锚点列表。 |
| [port/game/map_screen.gd](../../port/game/map_screen.gd) | 旧切片地图入口。验证第 7 天行动地图时应走主线日程。 |
| [port/verify/action_map_layout_probe.gd](../../port/verify/action_map_layout_probe.gd) | 枚举所有主线地点组合，检查两种字号、五种横屏的按钮尺寸、重叠、越界和锚点。 |

## 在本机复验

安装或使用已有的 Godot 4.7.2。工作区的可执行文件在 `local/dl/Godot_v4.7.2-stable_win64_console.exe`。`port/assets/base`、`port/assets/hd` 和 `port/audio` 使用现有本地测试素材。源码提交包括运行数据和资源清单，完整画面和音频检查仍依赖这些本地文件。安卓构建的 APK 和贴图 PCK 分离，导出与装机命令见 [port README](../../port/README.md#android-apk-导出apk-与贴图分离)。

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

| 检查 | 本轮开发期间记录的结果 |
| --- | --- |
| 行动地图组合 | 450 个布局用例，0 失败。 |
| 行动地图 `--require-complete` | 当前预期退出 1。输出 `custom=false`、`missing={"duk":7,"koku":15,"seki":11}`，这是缺素材的验收结果。 |
| 日程 E2E | 72 项通过，含地图保存、冷启动恢复、点选回到正确事件。 |
| VN 点击 | 77 项通过，含点击地点、空白、跳过和独立底图坐标的验证。 |
| 五种横屏截图 | 2667 项通过。第 7 天的文件名为 `day_actions_large_1920x1080.png`，其余比例同一前缀。 |
| 六条结局路线 | END5–END10 各路线均无失败。需要复跑时在仓库根目录用 Git Bash 执行 `bash tools/qa/run_ending_routes.sh`。 |

## 剩余验收

1. 使用能直接接入的完整城镇底图及其地点坐标。通过 `port/data/action_map_layout.json` 配置底图资源分类、资源 ID 和地点锚点。设定前先用原版实拍核实建筑与地点的对应关系。
2. 确认全部九个地点都具备有效锚点。标记应随底图等比缩放，其触控按钮保持在安全区内。严格检查应退出 0，且输出 `custom=true`、`missing={}` 和 `views_without_all_anchors=0`。
3. 人工对照第 2 天和第 7 天，复核原版的建筑、地名与落点。严格检查能证明配置、坐标范围和触控布局通过，建筑对应关系仍需看图确认。
4. 地图视觉验收通过后，导出同一版本 APK/PCK，再在手机上复验点击、跳过、保存、退出和继续游戏。

本机的两张 GBA 实拍位于 `C:\Users\whits\.codex\visualizations\2026\12\03\01a239e8-d05e-72e1-b63a-f06682cc85b2\`，文件名为 `gba-original-day2-map.png` 和 `gba-original-day7-map.png`。两张图均由 BizHawk 载入本地存档后截取，含当时的汉化文字和界面覆盖层，供对照验收。
