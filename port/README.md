# port/ — Godot 4 触控壳与渲染验证

默认入口 `touch_shell.tscn` 用于验证安卓触控、安全区和逐级返回。桌面用 Esc 测试返回。

当前进展、已知限制和复验顺序见 [2026-12-03 GBA 移植交接](../docs/plans/2026-12-03-gba-port-handoff.md)。

主线行动地图的底图和地点坐标成对配置。默认读取 `scenes.json` 的 `maps.day1`。如果已准备好独立底图，可提供 `data/action_map_layout.json`，结构为 `{"background":["素材分类","素材 ID"],"locations":[{"id":"地点 ID","anchor":[0.5,0.5]}]}`。底图通过 `AssetResolver` 加载，`anchor` 是底图左上起算的归一化坐标。缺少坐标的可选地点在图旁显示，点击仍进入同一个日程分支。

`Godot_v4.7.2-stable_win64_console.exe --headless --path port --script res://verify/action_map_layout_probe.gd` 会从日程数据枚举地点组合，检查两种字号和五种横屏尺寸。命令末尾加 `-- --require-complete` 可要求独立底图已成功加载，并检查每个可去地点都有有效锚点。通过后再把实际画面与原版实拍逐点对照，确认地名所指建筑正确。

标题页的主按钮显示「开始游戏」或「继续游戏」。已有记录时会显示章节或地图时段，并提供独立的「新建记录」入口。
「鉴赏」汇集剧本档案、CG 鉴赏和声音测试；素材预览与显示区域位于「设置 → 调试工具」。
「新建记录」接收系统键盘输入并写入自动存档。「存档」可读取自动存档，也可保存或读取 1–3 号手动存档。
「设置」保存贴图画质偏好。`AssetResolver` 按 `<category>/<id>.png` 查找 HD 与基础贴图，基础贴图模式只查找 `assets/base/`。
「素材预览」用 `AssetStage` 等比展示 12 项代表性资产，并标注当前来自 `hd/` 还是回退 `base/`。
Android 导出把贴图分离到 `build/chobits_assets.pck`（见下文），APK 含代码、场景、JSON 清单、ROM 直采音频目录与应用图标。
「鉴赏」下的「剧本档案」入口：按 ROM 文本表顺序只读浏览 v0.9.6 全部 7,036 条译文，不写存档位置。
「CG 鉴赏」按 `assets/manifest.json` 的 `02_cg` 顺序翻看 145 张事件 CG（上一张/下一张、「详情」看编号与尺寸，竖长图可拖动）。
「声音测试」按 `data/audio_manifest.json` 浏览 63 条真实音频（19 BGM / 24 SE / 20 VOICE），可播放/停止 BGM（循环）与一次性 SE/VOICE；逐曲中文名译稿未覆盖，保留 manifest 符号名。

其余记录来自 P1 渲染验证场景 `main.tscn`。

## 资产合包（2026-11-29 交接）

`port/assets/` 由 `tools/port/pack_assets.py` 从 `local/port/assets_extracted/` 与 `redraw_out/` 生成：

| 目录 | 内容 |
| --- | --- |
| `assets/base/` | 1,634 PNG：`input_4x` 的 1,105 项 4× 资产 + 小游戏角色的 192 个原尺寸唯一帧 + `raw_1x/04_op_hands_anim_bg` 的 27 个唯一帧（共 28 帧）+ manifest 中 310 个 `exact_duplicate_of` 条目按主条目复制，其中 5 项跨目录；跳过 `01_bg/bb.png`、`02_cg/005_dammy.png` |
| `assets/hd/` | 291 张已验收重绘（2048×1536 / 2048×1365 / 2048×1840 / 2048×1944；含 6 张按原比例返工的竖向长图 1920×2048 / 1638×2048 / 1862×2048 / 1412×2048 / 1280×2048×2） |
| `assets/manifest.json` | kaggle_pack 索引原样复制，含 `target_hd_size` / `canvas_bbox` / `exact_duplicate_of` |
| `assets/pack_report.json` | 本轮合包计数、5 项跨目录去重与跳过清单 |

原先因居中裁切被跳过的六张竖向长图（`01_bg/prolog01`、`02_prologue/004_pro_grp04`、`02_cg/019_grp04`、`02_cg/039_grp24`、`02_cg/092_grp77`、`02_cg/118_grp103`）已按原图比例返工回传，现全部进入 `hd/`，不再回退 `base/`（这 6 张宽高比偏差 ≤0.029%，全库最大 0.174%）。

```bash
python tools/port/pack_assets.py        # 可重复执行，重建 base/ 与 hd/
```

`AssetResolver` 按 `<category>/<id>.png` 先查 `hd/` 再回退 `base/`；`bust_part_offset()` 返回 `dx = (part.canvas_bbox[0] - outfit.canvas_bbox[0]) * 4`、`dy` 同理。`AssetStage` 等比适配任意舞台尺寸（不写死 1440/1620），竖向长图按宽度铺满并支持拖动纵向滚动。

小游戏角色由最近邻采样显示现有原尺寸帧，保留像素边缘。角色帧收入贴图包，原有背景与界面采样保持原设置。

## 无头检查与截图回归

```bash
# 1) 导入 1,925 张 PNG（首次或资产变更后）
Godot_v4.7.2-stable_win64_console.exe --headless --path port --import

# 2) 资产契约：1,636 条 manifest、base 1,634、hd 291、310 去重（5 跨目录）、
#    0 张回退、宽高比、纹理加载、偏移公式、舞台布局；失败退出码 1
Godot_v4.7.2-stable_win64_console.exe --headless --path port res://tests/asset_checks.tscn

# 3) 截图：1920×1080 与 2400×1080，首次建立基线，之后按 MAE ≤ 1/255 回归
Godot_v4.7.2-stable_win64_console.exe --path port --resolution 640x360 res://verify/stage_capture.tscn
```

截图输出在 `screenshots/assets/`，基线在同目录 `baseline/`；改动舞台后删除对应基线即可重建。

## Android APK 导出（APK 与贴图分离）

参照父项目 `../port/` 的「壳 + 离线资源包」：APK 装代码、场景、JSON 清单与音频目录（约 107 MiB），
1,925 张贴图打进独立的 `chobits_assets.pck`（约 630 MiB），运行时由 `AssetResolver.mount_asset_pack()` 挂载。

```bash
# 1) 资源包（preset "Android Assets"，只含 assets/hd + assets/base）
Godot_v4.7.2-stable_win64_console.exe --headless --path port --export-pack "Android Assets" build/chobits_assets.pck

# 2) APK（preset "Android"，exclude 掉 assets/hd、assets/base，保留 JSON 清单与音频目录）
Godot_v4.7.2-stable_win64_console.exe --headless --path port --export-debug "Android" build/touch-shell-debug.apk

# 3) 分开校验：APK 内 0 张贴图 + JSON 齐备；PCK 内容交给 Godot 侧
python tools/port/verify_apk.py port/build/touch-shell-debug.apk port/build/chobits_assets.pck
Godot_v4.7.2-stable_win64_console.exe --headless --path port res://tests/pack_checks.tscn -- build/chobits_assets.pck
```

装机时推送资源包到应用私有外部目录（无需额外权限）：

```bash
adb install -r port/build/touch-shell-debug.apk
adb push port/build/chobits_assets.pck /sdcard/Android/data/com.chobits.port.shell/files/
```

`mount_asset_pack()` 依次查找 `res://`、`user://`、可执行文件旁、
`/sdcard/Android/data/<包名>/files/`、`/sdcard/`、`/sdcard/Download/`；工程目录里已有贴图时直接跳过，
编辑器与无头测试不受影响。想证明「只靠包能跑」，把 `assets/hd`、`assets/base` 临时移出工程目录后再跑 `pack_checks`。

APK 用 `export_filter="all_resources"`：`game.gd` 是用 `load("res://game/vn_screen.gd")` **动态**加载三个屏幕脚本的，
`scenes` 模式只带场景依赖，会漏掉它们（实机上进游戏直接 `SCRIPT ERROR`）。
`exclude_filter` 排掉贴图、`tests/`、`verify/`、旧 P1 场景 `main.tscn`/`main.gd`/`art/`。
JSON 清单靠 `include_filter`，**`assets/*.json` 不能漏**：漏掉时 `res://assets/manifest.json` 不在包内，
`AssetResolver` 读到的是空目录，实机上所有资产都会退回 `base/`。同一过滤器现在也包含
`audio/bgm/*`、`audio/se/*`、`audio/voice/*` 的 ogg/wav/mp3，已采集的 63 个音频会随 APK 一起打包。

### 外接设备验证（2026-11-29，本轮未复核）

> 历史记录：本轮（2026-11-30）用户明确没有连接真机，无法复核该设备与日志，因此本节不作为本轮真机验收。2026-11-30 22:57 的 701SH adb 日志同样无法复核是否为物理设备，已按「非真机证据」处理。

- 设备：Xiaomi `24069RA21C`（AVD 小屏模拟器亦已调通），Android 16，arm64-v8a，Adreno 735。
- 推送路径：`/sdcard/Android/data/com.chobits.port.shell/files/chobits_assets.pck`（660,338,436 字节）。
- logcat：`[assets] 已挂载 /storage/emulated/0/Android/data/com.chobits.port.shell/files/chobits_assets.pck`、
  `[assets] manifest 1636 项`。
- 序章 CG 截图：`screenshots/android/prologue_cg.png`（2712×1220 全屏）。
- 铺满校验：截图在 y=80/400/700/1100 四行上内容都从 x=0 到 x=2711，顶/底边像素也是 CG 本身，四边无黑边。

### 全屏与刘海（必须开 edge-to-edge）

`screen/edge_to_edge=true` 不能省：不开时 MIUI 按刘海安全区把整个窗口内缩 124px（`DisplayCutout insets=Rect(124,0,0,0)`），
左侧出现一条纯黑边，而且连 Godot 的灰色加载页也缩在里面——看起来既不是铺满也不是对称留边。
开启后内容可铺到刘海与系统栏下方，配合 `screen/immersive_mode=true` 隐藏状态栏/导航栏；
需要避让系统区域的 UI 仍可用 `DisplayServer.get_display_safe_area()`（`safe_area.gd`）。

运行时的 UI 内缩由 `port/safe_margins.gd` 统一换算：Android 每 0.5 s 读取安全区，把 cutout 的设备像素换算成
canvas 坐标，只在实际被遮挡的边生效（`insets=(left,top,right,bottom)`）。`vn_screen.gd`（顶部 HUD、底部对话框、唧按钮）、
`map_screen.gd`（标题、菜单、地点气泡 clamp）、`minigame_screen.gd`（动作键与结算弹层）在 `_layout()` 里消费这组边距；
无刘海设备边距为 0，不额外留边。冷启动会从 `SaveSystem.AUTO_SLOT` 恢复自动存档，重装或重启后标题页仍可「继续游戏」。

> 排查提示：「新建记录」输入名字时系统键盘会盖住「开始」按钮（`_process` 会随键盘高度上移面板），
> 用键盘的完成键提交（`text_submitted`）即可；或先收起键盘再点按钮。

## 游戏垂直切片（2026-11-30 更新）

标题页「开始游戏 / 继续游戏」→ 序章 VN → 第 1 天上午 → 醒神操 Lv.1 → 行动地图 → 切片终点。
标题页「剧本档案」→ 只读全文本 VN（未标注说话人/背景的 6,709 条按 ROM 顺序展示）。

### 剧本语料（G1 已解出的文本层）

```bash
python -B tools/port/disasm_script.py --verify   # -> port/data/script_corpus.json
python -B tools/port/build_scenes.py --check     # 只编译 + 静态校验，不写 scenes.json
python -B tools/port/build_scenes.py --verify    # -> port/data/scenes.json + build/content-coverage.json
python -m unittest discover -s tools/port/tests -v  # 合成分支/坏跳转/循环/确定性
```

`disasm_script.py` 解码 `0x84E74` 的 9,109 个文本指针：全部精确指向 7,037 个槽位，按指针顺序切成 1,211 个连续文本组。
`scenes.json` 是**垂直切片**：台词 ID 全部来自 ROM 文本表（`zh_full` 与 v0.9.6 全量重译逐条一致），说话人/背景切换/小游戏触发为人工标注；
已接入序章 299 句（`0x4F44C`–`0x51744`，含国分寺稔/柚姬段与聊天教学）与第 1 天上午。

2026-11-30 起 `script_corpus.json` 直接读取 `data/translation.jsonl` 与 `translation-extra.jsonl` 的 `zh_full`；
当前 7,036 条译文与 v0.9.6 发布包逐条比对 0 差异（1 条原版空槽）。`scenes.json` 为 5 个场景、7,036 条 say 节点
（剧情 327 条 + 全文本档案 6,709 条），运行时对译稿的未覆盖条目为 0；档案不写存档位置，也不伪造说话人/背景。
地图地点名与时段标签由 `build_scenes.py` 从 `translation-extra.jsonl` 派生并写入 `ui` 节点，运行时地图按钮与
`GameState.PERIODS` 直接读取（咬城崎 / 乐意之至 / 换衣服 / 网上购物；上午 / 下午 / 晚上）。

**内容编译与静态校验（2026-12-01，里程碑 1）**：`build_scenes.py` 新增 `--check`（只编译与校验，不写 `scenes.json`）、`--out` 显式输出和稳定 SHA-256；每次运行写 `port/build/content-coverage.json`。静态校验覆盖未知节点类型、重复节点/地点 ID、缺台词、缺图片/音频、空选择、无效跳转、无出口、无输入控制流环、未开放地点缺原因；失败时按 `文件:场景[节点].字段` 报出。当前 `--check` **0 问题**，相同输入二次 `--verify` 哈希一致：`scenes.json` **1,008,330 B**、SHA256 `3a1c51fc…`（`content_version=1`）。8 个未开放地点写入 `reason=等待 G1 脚本 VM 解码`，不伪造解锁。合成样本 `tools/port/content/sample_event.json`（两个选项：加 1 点 / 不加点，均回地图）与 **14 项**单测见 `tools/port/tests/test_build_scenes.py`；故意写错跳转时诊断包含 `sample_event.json`、`sample_event`、`options.help.scene`。说明见 `docs/quality/evidence/content_pipeline_2026-12-01.md`。

**稳定节点 ID 与旧档迁移（2026-12-01，里程碑 2 第 3 项）**：每个 VN 节点新增 `id`；台词节点用 `say:<台词 key>`，插入/重排后旧档仍指向同一句。`scenes.json` 顶层写入 `content_version=1`，`port/data/legacy_nodes_v1.json` 冻结 v1 的「场景下标 → 节点 ID」映射（5 场景、7,040 节点、190,259 B）。存档格式升到 **version 2**：写入 `content_version` 与 `node_id`；读取时旧档（无 ID）按冻结映射迁移，新档按 `node_id` 解析，插入节点后下标自动修正。未知未来格式/内容版本拒绝读入并保留当前进度；失效 ID 回退保存下标并报告。测试 `port/tests/save_migration_checks.gd` **33/33**，覆盖旧对白档、旧地图档、场景前部插入、未来版本与失效 ID；`mainline_probe` 增到 **41/41**，断言磁盘自动档带格式版本 2、内容版本与稳定节点 ID。说明见 `docs/quality/evidence/save_migration_2026-12-01.md`。

**事件条件、效果与单次结算（2026-12-01，里程碑 2 第 1/2/4 项）**：新增 `port/game/event_runner.gd`，VN 与地图共用声明式规则。支持 `flag` / `not_flag` / `day` / `period` / `stat`（`>= > <= < == !=`）/ `all` / `any` / `not`；节点、选项和地图地点分别用 `condition` / `requires` 门控。效果统一走 `EventRunner.apply_effects()`，支持 `stat`、`money`、`flag`；`once` 令牌先写自动档再发奖，重复选择、双击、切后台或读档重放都不会二次入账。条件不满足的节点不显示/不播音效/不写位置，选项按条件过滤；地图地点不满足 `requires` 时禁用并保留 `reason`。合成流程 `port/tests/event_rules_checks.gd` **54/54**：两条选择路径、节点跳过、选项过滤、地图门控、好感/金钱/旗标、读档后重复领取仍拒绝。说明见 `docs/quality/evidence/event_rules_2026-12-01.md`。

**非 W1 系统层（2026-12-01）**：暂停菜单新增「推进时段 / 商店 / 换装 / 结局回顾」，按 2 列排布，地图/小游戏暂停都能进入，关闭回到原场景并重新打开暂停菜单。
日程：`GameState.advance_period()` 执行上午→下午→晚上→次日，跨天与存档同一次 checkpoint 落盘；第 14 天晚上返回 `ERR_UNAVAILABLE` 不越界；地图标题跟随当前日程且重开地图不会倒退。
商店/换装：`shop_screen.gd` / `wardrobe_screen.gd` + `shop_catalog.gd`；购买、扣款、加服装在 `GameState.purchase_clothing()` 一次写档，余额不足不扣款，重复购买不二次扣款；换装写入 `equipped` 并读档恢复。目录 `port/data/shop_items.json` 明确标为移植层合成测试商品，不是原作商品表。
结局：`ending_registry.gd` 读取 10 个原版 `02_end` 槽位，按声明式条件解锁并持久化；`ending_screen.gd` 只允许回放已达成项。`endings.json` 的条件为空（W1 未解出真实条件），因此真实游戏不会伪造解锁；合成条件测试验证了判定/去重/持久化。
鉴赏：VN 真正显示 `02_cg` 时调用 `GameState.unlock_gallery()`，鉴赏页新增「只看已解锁 / 全部 CG」过滤；原版逻辑收藏 ID 与完整解锁条件仍待 W1。
存档：`GameState.read_slot()` 先精确读主槽，字段损坏或截断时读取同目录 `.bak`，记录 `last_recovery`；`SaveSystem.read_backup()` 不因主槽存在而跳过备份。
测试 `schedule_checks` **23/23**、`shop_wardrobe_checks` **36/36**、`ending_gallery_checks` **20/20**、`save_recovery_checks` **12/12**。说明见 `docs/quality/evidence/systems_2026-12-01.md`。

### 运行时中文文本正向审计（2026-11-30）

`scene_checks.gd` 每次运行都会扫描 23 个运行时 UI 源文件，以及 `scenes.json` 的显示字段
（场景标题/结束文案/触摸改写台词/说话人名/地图名/时段），按 v0.9.6 的 `translation.jsonl` 与
`translation-extra.jsonl` 做 exact/substring 匹配；既不在译稿、也不在白名单的字符串会让 SCENE 失败。
非译稿项必须列在 `tests/runtime_text_whitelist.json`（14 类，逐项带理由），当前实测：

```text
[runtime-text] total=239 translation=70 whitelist=169 unaligned=0
```

对话台词（7,036 条）由上一节的语料覆盖断言保证，不在本清单里重复展开；本清单针对 UI 字面量与 `scenes.json` 显示字段。

清单由测试扫描后写入 `build/runtime_text_manifest.json`，不是手工维护的副本；每项都带
`file` / `line` 或 JSON 路径、命中译稿 ID 或白名单理由。译稿命中的典型项包括：存档 / 读取 / 保存 / 覆盖 /
无记录、衣服 / 持有金 / 智能 / 感情 / 信赖度、上午 / 下午 / 晚上、九处地图地名、醒神操 / 丝茉茉舞、人物名。白名单只覆盖移植层新增的触屏控件、
调试/开发预览、小游戏触屏提示、档案/切片说明和触摸改写台词。反例验证：把「开始游戏」改成「开始游戏X」后，
SCENE 退出码为 1，报 `运行时文本未对齐 = 1：开始游戏X @ res://touch_shell.tscn:67`；恢复后 737/737。

**尚未解码**：VM 命令流的背景/CG/BGM/选择支/三维数值/服装解锁/尾声 1–10 条件。地图上除「回家」外的地点会提示等待 G1 接入，不伪造剧情。

### 音频清单与 ROM 数字直采

```bash
python -B tools/port/extract_audio_manifest.py --verify   # -> port/data/audio_manifest.json
python -B tools/port/extract_rom_audio.py --only bgm      # 19 BGM
python -B tools/port/extract_rom_audio.py --only se       # 24 SE
python -B tools/port/extract_rom_audio.py --only voice    # 20 VOICE
```

从 `0x8DCC8` 的开发期符号名解出原版声音鉴赏条目：19 首 BGM（B01–B04、B06–B20；B05 在原版符号表中不存在）、
24 个 SE、20 条 VOICE。GBA 的 BGM 不是 WAV/OGG，而是声音驱动实时合成的音序 + 采样；
所以不能像图片一样按文件头切出成品曲目。`extract_rom_audio.py` 用**原版 ROM** 的 SOUND 菜单，
让游戏自己的声音引擎播放，再由 BizHawk 2.11.1 以 44.1 kHz 立体声数字输出 WAV，
最后裁掉菜单导航音并转成 OGG。无需真机、无需麦克风，也不会混入桌面环境声。

当前 `port/audio/` 已有 63 个文件：19 BGM（约 33 MB）、24 SE（约 7.0 MB）、20 VOICE（约 0.4 MB）。
15.26 秒的原因已查清：不是 BizHawk 或声音鉴赏的上限，而是旧脚本把 SE 固定录成 15 秒；
声音鉴赏本身不会在 15 秒停下。现在脚本先短录，未结束时再长录到静音；
S18/S19/S20 的实际播放内容约 159.1–159.4 秒，均在长录中自然结束；
S30_MMV 不是循环：实际波形只有约 0.812 秒，之后 WAV 是每声道恒定的 2303/2304 直流偏置（不是声音）。
旧版把这段 DC 当成持续信号，才误判为循环；现在先做每声道中位数去直流，再按真实静音结束导出 0.942 秒一次性 SE。
独立 control 录制在 DC 段之后触发 S31，S31 仍录到真实波形（去直流峰值 10303 LSB），排除了录音链冻结；详见验证报告。
`local/analysis/rom_audio/report.json` 记录每项的尝试窗口、raw 首/末声音时间、DC 偏置、自然结束/循环判定与输出时长；
完整验证与采集日志见 `docs/quality/evidence/audio-long-se-2026-11-30.md`。

### 音频运行时（2026-11-30）

`audio_layer.gd` 已注册为 autoload `AudioLayer`。`scenes.json` 节点可带 `bgm` / `se` / `voice`，
`vn_screen.gd` 每个节点调用 `AudioLayer.play_cues(node)`；BGM 会切换并循环，SE 一次性播放，
VOICE 在换行时由 `begin_line()` 立即打断。小游戏的合成提示音也改为 `AudioLayer.play_tone()`。

文件查找约定（按 manifest 的 `id` 或完整 `name` 均可）：

```text
res://audio/bgm/<name>.ogg|.wav|.mp3
res://audio/se/<name>.ogg|.wav|.mp3
res://audio/voice/<name>.ogg|.wav|.mp3
```

63 个真实音频已接入；BGM 切换后循环，SE 一次性播放，VOICE 在换行时打断。
若以后删掉某个文件，仍只记录缺失、不使用占位音：首次缺失打印
`[audio] missing <kind> id=... name=... expected=...`，并汇总到
`user://audio_missing_manifest.json`（桌面实测 `%APPDATA%/Godot/app_userdata/ChobitsPort/`）。
清单里的 id/name 来自 `audio_manifest.json`；直接把 OGG/WAV/MP3 放进目录即可由运行时加载，无需改代码。
APK 的 `include_filter` 已包含三类音频目录。

### 启动 / 开机序列（2026-11-30）

启动入口仍是 `touch_shell.tscn`：标题底用 ROM 解包的 `01_ui_screens/title_stripe_bg`，其上是 `title_chobits_logo` 的白色 Chobits 卡片；按钮布局与「新建记录」是移植层 UI。标题与名字输入阶段没有 BGM——没有可验证的原版标题曲，不拿序章 B15 冒充。

新建记录后 `game.tscn` 播放 `data/startup_sequence.json` 的 472 帧，再交还 `prologue:0`：

| 段 | 帧 | 画面 | 依据等级 |
| --- | --- | --- | --- |
| `eye_wake` | 30 | `03_c14_anim/eye_wake_s1_*` 12 + `s2_*` 18 | 原版 30 帧可证；12 fps/位置=移植层 |
| `lightning` | 12 | `03_c14/op_lightning`；前 3 帧代码白闪 | 素材 1 张；12 帧保持/白闪=移植层（非 `op_flash_frame`） |
| `transitions` | 42 | `g7_hideki` 7 + `g15_chii` 15 + `g8_chii_iris` 8 + `g6a` 6 + `g6b` 6 | 原版 42 文件/38 去重可证；顺序=移植层 |
| `cuts` | 360 | `03_c14/c14_00..29`，每张 12 帧 | 原版 30 张可证；12 帧/顺序=移植层 |
| `hands` | 28 | `04_op_hands_anim_bg` + `04_op_hands_anim_rgba` 各 28 | 原版 28+28 帧可证；12 fps=沿用旧配置 |

总时长 472 / 5.25 = **89.90 s**（原版冷启动 OP 约 5.5–95.4 s；旧 12fps/39.33s 会提前约 50s 结束，已废弃）。**68 帧的账**：`03_c14_anim` 磁盘 72 个文件，manifest 中 4 个 `exact_duplicate_of`（`g7_hideki_00`→`c14_24`、`g6a_chii_turn_05`→`c14_18`、`g6b_hideki_turn_03`→`c14_17`、`g6b_hideki_turn_05`→`c14_17`），所以 72−4=68 个去重条目（按 `pixel_sha1` 直接去重是 71，因为 `g6b_hideki_turn_03` 与 `_05` 同像素；68 是 manifest 的 `exact_duplicate_of` 口径，不是像素唯一数）。68 的构成是 `eye_wake` 30 + 过场 42 个文件中的 38 个非重复条目；**68 含 `eye_wake`，不是另外一段 68 帧过场**。当前 `transitions` 段保留全部 42 个文件（含 4 个重复引用，以维持 20 簇帧序），`eye_wake` 30 帧单独成段；即 42+30=72 个动画引用 / 68 个 manifest 去重条目（pixel_sha1 71）。手部 28 帧不在 68 内。原版帧数由 `tools/port/extract_all.py` 的序列表按 ROM 地址解出：`g7` 7、`g15` 15、`g8` 8、`g6a` 6、`g6b` 6，`eye_wake` 两个 OAM 段 12+18；磁盘文件名与序号一致。31 张 `03_c14`（30 切图 + `op_lightning`）和手部 bg+rgba 各 28 共 56 张全部排入。`op_flash_frame` 是 896×640 RGB、黑心白边带 “Chobits” 的标题卡，不是白色闪白帧，因此不排入时间轴；闪电前 3 帧白闪由代码 `ColorRect` 产生，标为移植层效果。

逐项账本（`startup_checks` 会打印 159 行 `[startup-ledger]`，并断言每一项的起始帧/持续帧数）：

| 素材 | 文件数 | 时间轴段 | 起始帧 | 每项持续 |
| --- | --- | --- | --- | --- |
| `eye_wake_s1_*` | 12 | `eye_wake` | 0..11 | 1 帧 |
| `eye_wake_s2_*` | 18 | `eye_wake` | 12..29 | 1 帧 |
| `op_lightning` | 1 | `lightning` | 30..41 | 12 帧 |
| `g7_hideki_*` | 7 | `transitions` | 42..48 | 1 帧 |
| `g15_chii_*` | 15 | `transitions` | 49..63 | 1 帧 |
| `g8_chii_iris_*` | 8 | `transitions` | 64..71 | 1 帧 |
| `g6a_chii_turn_*` | 6 | `transitions` | 72..77 | 1 帧 |
| `g6b_hideki_turn_*` | 6 | `transitions` | 78..83 | 1 帧 |
| `c14_00..29` | 30 | `cuts` | `84 + 12i`（i=0..29） | 12 帧 |
| `op_bg_00..27` | 28 | `hands` | `444 + i` | 1 帧 |
| `op_hands_00..27` | 28 | `hands` | `444 + i` | 1 帧 |

账本合计 159 个唯一资产：30 睁眼 + 1 闪电 + 42 过场 + 30 切图 + 56 手部；前 72 个动画引用中 68 个是 manifest 去重条目（pixel_sha1 71），4 个是 `exact_duplicate_of` 引用，仍然播出以保持帧序。逐资产 159 行见 `docs/quality/evidence/startup_checks_2026-11-30.log` 的 `[startup-ledger]`；截图 SHA256 见 `startup_capture_2026-11-30.log` 和 `screenshots/startup/manifest.json`。

BGM：`startup_sequence.json` 的 `audio` 为 `B01 / start_frame=0 / start_msec=200 / evidence=rom_boot_capture`。原版冷启动录制（`local/analysis/op_boot/op_full.wav`，取 5.5–95.0 s）与 B01 全曲最佳偏移 **0.2 s**、包络相关 **0.866**；B15 是命名后序章曲目。472 帧按 **5.25 fps** 为 **89.90 s**，B01 非循环播放，时间轴结束即交还序章（不再等 193 s 全曲循环）。交还时停止 B01，序章首节点请求 B15。原版 OP 命令流/顺序仍未完全解码，472 帧的排列仍属移植层编排；这里的同步是**片头起播点与总时长**对齐，不是逐帧复刻原版命令流。事件日志示例：

```text
[startup] begin frames=472 fps=5.250 duration=89.905 bgm=B01 start_frame=0 start_msec=200 evidence=rom_boot_capture manual=false
[startup] audio frame=0000 t=0.000 kind=bgm id=B01 start_msec=200 evidence=rom_boot_capture requested=true playing=B01
[startup] segment frame=0030 t=5.714 id=lightning asset=op_lightning bgm=B01
[startup] frame=0471 t=89.714 segment=hands asset=op_bg_27 bgm=B01
[startup] finished frames=472/472 shown=472 skipped=false duration=89.905 bgm=B01
```

`game/op_sequence.gd`（28 帧手部单元测试用的旧播放器）仍保留；游戏内已改用 `game/startup_sequence.gd`。点击/触摸/任意按键可跳过，`op_seen` 仍由 `game.gd` 在结束后写入，`scenes.json` 的 `line` / `speaker` / 译文不动。

### 验证边界与更正（2026-11-30）

- 用户明确当前没有连接真机。上一轮 22:57 的 701SH adb 日志无法在本轮复核是否为物理设备，**不作为真机验收**，也不再把它表述为真机证据。
- 上方 2026-11-29 的外接设备记录保留为历史；本轮未复核，不作为当前结论。
- 本轮证据只有两类：无头测试（逐帧断言 + `[startup]` / `[audio]` 日志）与 PC `SubViewport` 渲染截图（`port/screenshots/startup/`）。没有扬声器听感、没有真机录屏。
- 标题截图是在空的临时 `APPDATA` 用户目录下拍的，所以按钮是「开始游戏」而不是「继续游戏」；这证明空存档启动路径，同时不影响磁盘上的真实存档。

### VN 与触控

`game/vn_screen.gd` 支持点击推进、打字机、履历、自动/快进、隐藏 UI、暂停菜单（写入自动存档/返回标题）、
「和唧对话」悬浮按钮；安卓返回键与 `ui_cancel` 逐级退回。`game/map_screen.gd` 直接点地点气泡，空地不响应。
序章两处原版「按 R 键」教学（`AOCJ:00051458`、`AOCJ:000514cc`）在移植层改写为点击「和唧对话」，
并在显示这两句时让按钮闪烁提示；说话人切换会清掉上一位的头像，稔与柚姬使用 `KAO_koku_aob_f00` / `KAO_yu_aob_f00`。

### 小游戏（方案 A，Lv 1–20）

`minigame_engine.gd` 为纯逻辑：每级 2 组 × 8 拍 = 16 拍；动作数 Lv1–3=2、Lv4–6=4、Lv7–9=6、Lv10–20=8；
节拍 0.55s→0.28s；8 枚彩色动作圆键按左右拇指对称弧区布局，演示期呼吸高亮，作答期按节拍窗判定，
16/16 触发 `LEVEL UP`。`game/minigame_screen.gd` 负责精灵动画、音符条、触觉反馈与合成提示音。

```bash
# 122 项：等级表/节拍/可复现序列/16 拍完美通关/错误与超时/UI 圆键数量
Godot_v4.7.2-stable_win64_console.exe --headless --path port res://tests/minigame_checks.tscn

# 94 项：63 个真实音频存在性/manifest 路径/未知 id 安静降级/BGM 切换与循环/SE/VOICE 打断/游戏内 472 帧启动时间轴/点击与按键跳过/自然播完并交还序章/只播一次/B01 stop→B15 start 顺序与 B15 0ms 循环
Godot_v4.7.2-stable_win64_console.exe --headless --audio-driver Dummy --path port res://tests/audio_op_checks.tscn

# 49 项：472 帧逐帧资产/段一致、68=72−4 manifest 账本 / pixel_sha1=71、159 项资产 start/持续帧账本、闪电白闪、BGM frame 0/200ms、5.25fps=89.90s、非循环结束
Godot_v4.7.2-stable_win64_console.exe --headless --audio-driver Dummy --path port res://tests/startup_checks.tscn

# 30 项：真实 game.tscn 无头启动，自然播完 472 帧；验证 B01(200ms/非循环) 停止、B15(0ms/循环) 接续、最新译文，以及运行前快照/运行后逐字节恢复自动存档
# --fixed-fps 60 会让 89.905s 时间轴快于墙钟；日志同时记录 timeline_t 与 wall_msec
Godot_v4.7.2-stable_win64_console.exe --headless --audio-driver Dummy --fixed-fps 60 --path port res://verify/op_handoff_probe.tscn

# 标题/新建记录 + 15 个开场关键帧；输出 screenshots/startup/*.png + manifest.json
Godot_v4.7.2-stable_win64_console.exe --path port res://verify/startup_capture.tscn --resolution 640x360 --audio-driver Dummy

# 内容编译器单测：合成分支两条路径/无效跳转诊断/重复 ID/空选择/循环/确定性
python -m unittest discover -s tools/port/tests -v

# 内容编译只读校验：未知节点/缺台词/缺资源/空选择/坏跳转/无出口/无输入环；不写 scenes.json
python -B tools/port/build_scenes.py --check

# 802 项：语料计数/台词与跳转/标题与档案入口/序章 299 句走通/全文本覆盖/时段地名派生/运行时中文文本正向审计/新说话人与背景/触摸教学/和唧入口解锁/地图译名/地图气泡按文本实测尺寸与建筑锚点/VN 点击穿透/小游戏→地图→终点全流程
Godot_v4.7.2-stable_win64_console.exe --headless --path port res://tests/scene_checks.tscn

# 63 项：SubViewport 注入真实鼠标点击；序章 43→47、75→78 与第 1 天早晨 0→6；每句揭示后单击推进，逐句断言最新译文、说话人、立绘/背景
Godot_v4.7.2-stable_win64_console.exe --headless --path port res://tests/vn_click_checks.tscn

# 41 项：无头真实主线，标题→新建记录→游戏→自动/手动存档→小游戏→地图→结局→返回标题继续；断言旧档迁移与稳定节点 ID
Godot_v4.7.2-stable_win64_console.exe --headless --audio-driver Dummy --path port --script res://verify/mainline_probe.gd

# 33 项：旧对白档/旧地图档迁移、节点插入后定位、未来版本拒绝、失效节点 ID 回退
Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path port res://tests/save_migration_checks.tscn

# 54 项：条件组合、节点/选项/地图门控、两条选择路径、单次结算与读档防重
Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path port res://tests/event_rules_checks.tscn

# 23 项：上午→下午→晚上→次日、第 14 天边界、写档恢复、暂停按钮、地图/标题不倒退
Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path port res://tests/schedule_checks.tscn

# 36 项：合成商品购买/余额不足/重复扣款/换装/读档；真实按钮点击与暂停菜单入口
Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path port res://tests/shop_wardrobe_checks.tscn

# 20 项：10 个原版结局槽位、合成条件判定/持久化/回放；CG 显示入鉴赏、只看已解锁过滤
Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path port res://tests/ending_gallery_checks.tscn

# 12 项：主槽字段损坏/截断时从 .bak 恢复、记录来源并验证继续读档
Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path port res://tests/save_recovery_checks.tscn

# 全量数据核对：7,037 槽位/7,036 最新译文，所有 say 显示文本逐条比对；缺 key、旧译文、未批准覆盖均失败
python -B tools/port/verify_translation_sync.py --verify

# 三张 1920×1080 渲染截图：VN / 地图 / Lv13 小游戏
Godot_v4.7.2-stable_win64_console.exe --path port --resolution 640x360 res://verify/game_capture.tscn

# 2009 项：9 个界面 × 16:9 / 18.8:9 / 19.5:9 / 20:9 / 21:9；标题页 9 个入口；输出 screenshots/ui/
Godot_v4.7.2-stable_win64_console.exe --path port res://verify/ui_aspect_capture.tscn --resolution 640x360 --audio-driver Dummy

# 156 项（78/尺寸）：CG 鉴赏入口/145 张/翻页/详情/竖长滚动/只看已解锁切换；两列暂停菜单、结局回放页布局；输出 screenshots/ui/gallery_*.png
# 单尺寸：... -- --size 1920x1080（或 2520x1080）；无头模式会跳过截图等待并继续断言
Godot_v4.7.2-stable_win64_console.exe --path port res://verify/gallery_checks.tscn --resolution 640x360 --audio-driver Dummy

# 108 项：声音测试页 63 条真实音频/分组/循环/详情/播放停止/滚动/返回/两档入口不重叠；输出 screenshots/ui/sound_room_*.png
Godot_v4.7.2-stable_win64_console.exe --path port res://verify/sound_room_checks.tscn --resolution 640x360 --audio-driver Dummy
```

截图输出在 `screenshots/game/`。启动序列截图在 `screenshots/startup/`（17 PNG + `manifest.json`；含空存档标题页、新建记录、eye_wake、闪电白闪、过场、切图、手部关键帧；manifest 带 sha256，frame 30 与 frame 33 不同）。多宽高比 UI 截图在 `screenshots/ui/`。

本轮从 `--import` 开始，主要入口全部通过（每项独立进程）：

| 入口 | 结果 |
| --- | --- |
| `startup_checks` | 49/49；472 帧、mismatch=0、159 项账本、BGM frame=0/0.200s、5.25fps=89.90s |
| `audio_op_checks` | 94/94；含 B01 stop→B15 start、B15 0ms 循环顺序断言 |
| `scene_checks` | 802/802 |
| `translation_sync` | 7,036 条最新译文、7,036 个 say 显示节点逐条一致；UI 字段 39（7 源文案 + 21 派生 + 11 白名单）0 未对齐；缺 key 0、旧译文 0 |
| `vn_click_checks` | 63/63；18 次真实 GUI 点击，两个 VN 场景、逐句文本/说话人/立绘/背景 |
| `mainline_probe` | 41/41；标题→新建记录→对话→存档→小游戏→地图→结局→继续；磁盘档带格式/内容版本与稳定节点 ID |
| `content_compiler` | 14/14；`--check` 0 问题；二次 `--verify` 哈希一致 `3a1c51fc…`；覆盖报告 `port/build/content-coverage.json` |
| `save_migration_checks` | 33/33；旧对白/旧地图档迁移、节点插入、未来版本拒绝、失效 ID 回退 |
| `event_rules_checks` | 54/54；条件组合、节点/选项/地图门控、两条路径、单次结算、读档防重 |
| `schedule_checks` | 23/23；跨时段/跨天、第 14 天边界、写档恢复、暂停按钮、地图日程不倒退、标题继续日程 |
| `shop_wardrobe_checks` | 36/36；购买/余额不足/重复扣款/换装/读档；真实按钮与暂停菜单入口 |
| `ending_gallery_checks` | 20/20；10 个结局槽位、合成条件判定/持久化/回放、CG 入鉴赏、已解锁过滤 |
| `save_recovery_checks` | 12/12；字段损坏/截断主槽回退 `.bak`、记录来源、继续读档 |
| `asset_checks` | 74/74 |
| `pack_checks` | 23/23；只挂新 PCK（先把 `assets/base`、`assets/hd` 移出工程）291/291 hd + 1,634/1,634 base；7 个点名启动素材全部可加载 |
| `minigame_checks` | 135/135 |
| `tools/port/verify_apk.py` | `APK_SPLIT_CHECKS_OK`；0 个内嵌贴图；6/6 运行时 JSON |
| `startup_capture` | 17 帧，`STARTUP_CAPTURE_OK` |
| `game_capture` | 3 张 1920×1080，`GAME_SCREENSHOT_OK` |
| `gallery_checks` | 156/156；1920/2520 各 78 项；145 张 CG、翻页/详情/竖长滚动、只看已解锁切换、两列暂停菜单、结局回放页；总 3.159s（1920 1.702s、2520 1.443s） |
| `sound_room_checks` | 108/108；63 条真实音频、19/24/20 分组、循环、详情、播放/停止、长列表滚动、返回、两档入口互不重叠 |
| `ui_aspect_capture` | 2009/2009；1920/2032/2340/2400/2520×1080 的标题（9 个入口）/CG 鉴赏/新建记录/存档/VN/暂停/履历/结局/地图/小游戏；满宽、4:3 或原生比例居中、安全区、玻璃文字不压盖；履历 ≤1500；首幕隐藏和唧入口；VN 背景不拦截点击；地图 9 个地点按实际建筑中心锚点定位、气泡随文本实测尺寸、全部文字放得进气泡、全对不重叠且同排间距 ≥8px |

`startup_checks` 的 472 帧 mismatch=0，BGM 日志为 `frame=0000 t=0.000 start_msec=200`；`audio_op_checks` 94/94，覆盖 63 个音频入口、B01 非循环 OP 与交还序章 B15，并断言事件顺序 `B01 stop → B15 start(start_msec=0, loop=true)`。

**常见手机宽高比适配与界面视觉（2026-12-01）**：目标不是把 4:3 拉伸到手机，而是 16:9–21:9 满宽；4:3 原画等比居中，两侧用低透明同图环境填充。标题背景原图左侧 20% 是 ROM 黑边占位，已在代码里裁除，标题不再有假黑边或末项裁切。统一主题为深梅玻璃 + 米金描边 + 唧粉主按钮（`ui_style.gd`）；标题主按钮 104px、次级 84px，VN 顶栏 148×76、唧按钮 286×104，地图地点按文本实测 **176–300×≥92**（同排间距 ≥8px），小游戏动作键直径 180。对话区最大 1760、履历最大 1500，20:9/21:9 不会拉成超长行；VN/地图以 4:3 画面为锚点，小游戏 HUD 以原生 3:2 画面为锚点。

**地图地点气泡与建筑锚点重做（2026-12-01，PC + 701SH 真机复核）**：PC 的 2032/1920/2340/2400/2520×1080 截图显示，旧布局仍有上排地点浮在天空/道路上、底排压住门面、固定 220×92 无法覆盖最新译名的问题。现在 `map_screen.gd` 用实际字体测量决定气泡宽度（176–300，长名最多换行，高度至少 92）；`scenes.json` 的 9 个地点带归一化 `anchor`/`side`，按 4:3 底图实际建筑中心定位：公园在左上树丛，山谷书店在第二栋，奇洛儿在底部店铺，站前/回家在右侧绿色车站，换衣服在中央 CHOBITS，咬城崎/网上购物在右侧高楼，乐意之至在左侧 Eden。提示条下移到底部，避免压住最底排气泡。`ui_aspect_capture` 当时为 **1984/1984**，新增每个地名的实际文本宽度、建筑锚点对齐、全对不重叠与同排间距断言；`scene_checks` 为 **798/798**，新增锚点/最小触控尺寸/长地名自适应断言。截图见 `docs/quality/evidence/map_*_rework.png`、联系表 `map_aspects_rework_contact.png`；日志 `docs/quality/evidence/ui_aspect_capture_map_rework_2026-12-01.log`、`scene_checks_map_rework_2026-12-01.log`。PC SubViewport 部分属于本地证据。同日 701SH（Android 9，物理 1080×2032）装同一 APK/PCK 复核：真机横屏截图与 PC 2032×1080 基准逐像素最大差 **2/255**、平均绝对差 **0.0567**，9 个地名与建筑锚点一致；点「回家」(1477,950) 后与预期结局卡逐像素最大差 **2/255**，证明触摸落点有效。验收用临时 `day1_map` 存档，结束后原 392 B 自动存档已按 SHA-256 逐字节恢复并 `am force-stop`。详见 `docs/quality/evidence/device_map_acceptance_2026-12-01.md`；该记录属于当次真机复核，本次（翻译/点击）复核未再连接真机。

**重译数据与无头点击（2026-12-01，未连接真机）**：`translation_sync` 全量 7,036 条最新译文、7,036 个 say 显示节点逐条一致，缺 key 0、旧译文 0、未批准覆盖 0；场景/章节/地图 UI 字段 39 条中 7 条直接来自译稿、21 条由译稿派生、11 条为移植层白名单，未对齐 0；`scene_checks` 的运行时 UI 字面量审计为 total=170、translation=57、whitelist=113、unaligned=0。`vn_click_checks` 在 `SubViewport` 注入真实鼠标点击，序章 43→47 的 4 次点击得到「呜哇！」「什……什么情况！？到底怎么回事啊！」「……唧」「唧……？那是你的名字吗？」；第 1 天早晨 0→6 的 6 次点击得到 7 条互不相同台词；序章 75→78 同时验证背景 `prolog01 → BG_motoheya_m`。探针在每句文字揭示完成后才发下一次点击，因此是 **18 次真实输入对应 18 次推进**，不是“两次输入算一次推进”。`mainline_probe` 23/23 走通标题→新建记录→对话→存档→小游戏→地图→结局→继续。以上均为本地无头/SubViewport 证据，不是物理触摸。

**全主要界面无头复核（2026-12-01 第二轮，未连接真机）**：标题、新建记录、存档、VN、暂停、履历、结局、地图、小游戏九个界面 × 五个比例，由 `verify/ui_aspect_capture.tscn` 构造状态并截图，当时 **1984/1984** 通过。本轮修复了 `AssetStage` 在 21:9 把 4:3 原画误判成竖长图、放大到 2520×1890 导致地图按钮与提示重叠的问题；竖长图滚动只在宽小于高时启用。「和唧对话」入口不再从第一幕就显示：以 `scenes.json` 的 `highlight=chii` 教学节点为解锁条件，首幕隐藏，到达原版 R 键教学后出现，进入第一天保留，剧本档案继续隐藏。另修复 VN 背景舞台把 `mouse_filter` 强制设成 `STOP`、吞掉对话区点击的问题；现在 VN 背景为 `IGNORE`，素材预览仍保留拖动。所有证据来自 SubViewport 渲染与几何断言；截图在 `screenshots/ui/`，说明见 `docs/quality/evidence/ui_all_screens_headless_2026-12-01.md`。

**CG 鉴赏页（2026-12-01，未连接真机）**：原版的「おまけ」（CG/换装/声音/回忆）不是菜单项也不是场景表场景，而是脚本 VM 执行到的操作码，编号仍属 G1 未解码范围；因此这一轮把 **CG 鉴赏** 作为移植层入口放在标题页，只展示 ROM 已解包的 145 张事件 CG，不伪造解锁条件。数据取自 `port/assets/manifest.json` 的 `02_cg`（146 条去掉占位图 `005_dammy`），`assets/hd/02_cg` 与 `base/02_cg` 各 145 张，全部走 HD 重绘。页面提供上一张/下一张循环、「详情」元数据（编号/像素尺寸/来源）、竖长 CG（如 `092_grp77` 2304 高）纵向拖动和返回；单张原图最高约 18 MB，鉴赏页改用 `ResourceLoader.CACHE_MODE_IGNORE` 只保留当前一张，`vn_screen` 等既有调用仍用默认缓存。加入第 8 个标题入口后菜单原尺寸会压到页脚，因此按钮 84→80（仍 ≥80）、菜单间距 12→6、标题 64→52、副标题 25/24→20，1920×1080 下卡片底 981 < 页脚顶 1024。验证：`gallery_checks` **156/156**（1920/2520，本轮系统层复验；旧版 68/68）、`scene_checks` **798/798**、`ui_aspect_capture` 当轮 **1994/1994**（多出的 10 项来自第 8 个标题入口 ×5 比例 ×2 条断言）。截图 `port/screenshots/ui/gallery_1920x1080.png`、`gallery_2520x1080.png`；说明见 `docs/quality/evidence/cg_gallery_2026-12-01.md`。全部为 PC `SubViewport` 证据，不是真机触摸验收。

**声音测试页（2026-12-01，未连接真机）**：在「声音测试」与「回忆」两个候选中，声音数据齐全（`audio_manifest.json` 19 BGM + 24 SE + 20 VOICE = **63 条**，`port/audio/{bgm,se,voice}` 里 63/63 `.ogg` 全部存在），而回忆只有序章 299 句与第 1 天上午 28 句可回放、没有章节索引，因此本轮做声音测试，回忆留到 G1 之后。标题页入口沿用 CG 鉴赏的移植层做法（原版「おまけ」仍是脚本 VM 操作码，G1 未解码，不伪造解锁条件）。列表按 BGM/SE/VOICE 分组，行文本与详情用 manifest 真实符号名（`B01_BGM01`、`S01_Whistle`、`V01_Chi`），上一首/下一首跨分组循环、选中行自动滚入可视区；BGM 循环播放、再点一次停止，SE/VOICE 一次性播放；离开页面（按钮或系统返回）立即停止 BGM/VOICE。**译稿缺口**：最新译稿没有逐曲中文名（`BGM01`/`Whistle`/`Okaeri`/`ホイッスル`/`BGM` 均 0 命中），只有 `translation-extra` 的 `サウンドテストを＄するのね？` → `要玩＄声音测试吧？`，页面标题取其中的「声音测试」，其余不编中文。**内存**：建列表不加载音频（断言浏览 63 条时 `AudioLayer.requested_count` 不变），仅播放当前一条；`AudioLayer` 只保留 1 个 BGM、1 个 VOICE 与 8 个 SE 播放器池，切曲替换流，不累积。标题页入口增至 9 个后改为两列 `MenuGrid`（主按钮 104、次级 80、间距 6），两档分辨率下入口两两不重叠、卡片不压页脚。验证：`sound_room_checks` **108/108**、`scene_checks` **798/798**、`ui_aspect_capture` **2009/2009**（按钮改为递归扫描 `MenuGrid` 并断言入口 ≥ 9）、`gallery_checks` **68/68**。截图 `port/screenshots/ui/sound_room_1920x1080.png`、`sound_room_2520x1080.png`；说明见 `docs/quality/evidence/sound_room_2026-12-01.md`。播放只断言了 `AudioLayer` 的 id/playing/loop/无缺失，没有真机听感验收。

**OP → 序章无头实跑（2026-11-30）**：`port/verify/op_handoff_probe.gd` 实例化真实 `game.tscn`，自然播完 472 帧后记录到 `[startup] finished ... duration=89.905`、`[op] handoff`、`[audio] bgm stop id=B01`、`B15 ... loop=true start_msec=0`，探针 **30/30**（2026-12-01 加固：运行前快照 `user://saves`，结束后逐字节恢复并自检；预置哨兵存档 SHA256 前后一致）。同时核对首句 `AOCJ:0004f44c` 与当前 corpus 逐字一致；探针日志、译文比对和完整说明见 `docs/quality/evidence/op_handoff_2026-11-30.md`、`op_handoff_runtime_2026-12-01.log`、`op_handoff_translation_2026-11-30.log`。

**本轮重新导出（2026-11-30，UTC）**：删除旧 APK/PCK 后，PCK 14:57:07 完成，APK 14:57:48 完成。版本 `com.chobits.port.shell` / versionName `0.1` / versionCode `1`，APK 280 entries、111,564,003 B、SHA256 `ee5b0177af7f...`，已通过 `apksigner` v2/v3 校验、`unzip -t` 无错误；PCK 660,351,192 B、SHA256 `6049a6c196ad...`。APK 内 `assets/data/startup_sequence.json` 与磁盘同哈希 `63ea7d9f312d...`，`accounting` 字段完整（31/72/68/71/38/28）；`assets/data/scenes.json` 与当时磁盘同哈希 `3ffee3bea2c6...`。该构建早于本轮 OP/B15 改动；当前场景哈希为 `416b501f...`，本轮验收以实跑探针和回归日志为准。PCK 只挂包验证为 291/291 + 1,634/1,634，7 个启动素材全部通过。证据：`docs/quality/evidence/build_2026-11-30.json`、`build_2026-11-30.log`、`pack_checks_2026-11-30.log`、`verify_apk_2026-11-30.log`。

音频只做了无头加载/播放状态验证与无真机原版冷启动录制比对；尚未在真机扬声器上听感验收。B01 已由冷启动 OP 实录验证为片头曲（偏移 0.2s、相关 0.866），不再是占位；B15 为命名后序章曲。**2026-12-01 的第二轮全界面复核未连接真机**；历史设备记录不作为本轮证据。`port/data/scenes.json` 当前 1,008,330 B（2026-12-01 加入稳定 `id`、`content_version`，并保持 LF），`port/data/legacy_nodes_v1.json` 190,259 B，`script_corpus.json` 1,275,029 B，`startup_sequence.json` 6,770 B。

> OP 同步那一轮只验证代码、真实无头启动探针、既有无头测试和 PC 截图，没有重新导出 APK/PCK；上方 2026-11-30 构建哈希是那一轮产物。2026-12-01 的界面适配历史构建曾尝试在 701SH 上验收；**本轮（2026-12-01 翻译/点击复核）没有连接真机，未引用任何设备截图、日志或安装结果作为证据**。

## 环境（实测）

| 项 | 实测值 |
| --- | --- |
| Godot | 4.7.2.stable.official.ed1daf0bf（`Godot_v4.7.2-stable_win64.exe`） |
| 渲染器 | `gl_compatibility`（Compatibility / OpenGL 3.3，AMD Radeon 780M） |
| 截图分辨率 | 2400×1080（横屏手机级），由 `SubViewport` 独立渲染后读回 |
| 字体 | `fonts/NotoSansSC-VF.ttf`（Noto Sans SC 变量字体，38px） |
| JDK / SDK | Temurin 21.0.12 / Android SDK 36.1（build-tools 36.0.0，platform android-36） |
| 导出模板 | `Godot_v4.7.2-stable_export_templates.tpz`（1.28 GB，只取 android_debug/release.apk） |

## 跑起来

```bash
# 首次：导入资源（无头即可，不需要窗口）
Godot_v4.7.2-stable_win64_console.exe --headless --path port --import

# 启动触控壳
Godot_v4.7.2-stable_win64_console.exe --path port

# 出帧：渲染验证场景截图后退出
Godot_v4.7.2-stable_win64_console.exe --path port --resolution 1200x540 res://main.tscn
# -> port/screenshots/frame_2400x1080.png
```

`main.gd` 用 `SubViewport(2400×1080)` 独立渲染，所以窗口大小不影响出图分辨率。

## Android 导出（已实测成功）

```bash
Godot_v4.7.2-stable_win64_console.exe --headless --path port \
    --export-debug "Android" build/touch-shell-debug.apk
```

P1 导出的历史实测：

- `package: com.chobits.port  versionCode=1  versionName=0.1  minSdk=24  targetSdk=36`
- 42.6 MB（arm64-v8a + debug 模板），`apksigner verify` 通过，已签名
- APK **不入库**（`.gitignore` 已排除 `port/build/`）

两个必须知道的坑（都是本轮踩到的）：

1. **首次导出报错**：`导出 Android 版本需要 ETC2/ASTC 纹理压缩格式`。
   修复 = `project.godot` 里 `rendering/textures/vram_compression/import_etc2_astc=true`。
   这不是环境问题，是工程配置项，已写进工程。
2. **AAB 需要 Gradle 构建**（`gradle_build/use_gradle_build=true` + android build template），
   当前用的是 prebuilt 模板，只能出 APK。要上 Google Play 再开 Gradle，本轮没做。

## 素材与超分

真素材来源：`local/port/vram.bin` + `pal.bin`（BizHawk 在小游戏画面上 dump；当时的 `local/full-qa/mg/n18.state`
已在 2026-11-28 清理，截图 `n18.png` 与两份 bin 保留，重建方式见验收矩阵 §5.1），
由 `tools/port/extract_bg.py` 还原 BG 层。

```bash
python tools/port/extract_bg.py --vram local/port/vram.bin --pal local/port/pal.bin \
    --cnt 0x1f03 --out port/art/bg_classroom_1x.png --crop-to-content

python tools/port/upscale.py --in port/art/bg_classroom_1x.png \
    --out port/art/bg_classroom_4x.png --compare port/art/compare_bg_classroom.png \
    --label "..." --crop 60,30,50,40
```

算法：`cv2.dnn_superres` + **EDSR_x4**（TensorFlow 模型，CPU 推理）。
模型下载：`https://github.com/Saafke/EDSR_Tensorflow/raw/master/models/EDSR_x4.pb`（37 MB）。

实测耗时（CPU，单张）：

| 输入 | 输出 | 耗时 |
| --- | --- | --- |
| 160×120 | 640×480 | 2.49 s |
| 240×160 | 960×640 | 5.15 s |
| 640×480 | 2560×1920 | 55.4 s |
| 960×640 | 3840×2560 | 116.4 s |

耗时随像素数近似线性增长。

## 实测结论（判据见 docs/plans/2026-11-28-port-v2.md §10）

1. **中文在 1080p 是真矢量**：38px Noto Sans SC 在 1620 宽的对话框里自动折行三行，
   放大 1:1 看笔画边缘是抗锯齿曲线，没有点阵方块。截图 `screenshots/frame_2400x1080.png`。
2. **九宫格对话框可用**：96×96 素材 + 28px margin 拉到 2120×300，圆角与描边无拉伸伪影。
3. **EDSR 对像素画偏软**：窗框、线稿这类硬边被"水彩化"，4× 结果观感比最近邻"高级"但**不如原版锐利**。
   → 支持「PS2 原素材优先」，B 级应换 anime 向模型（Real-ESRGAN anime / waifu2x）而不是 EDSR。
   证据 `art/compare_bg_classroom.png`（左=最近邻 baseline，右=EDSR）。
4. **场景可见区实测是 160×120，不是 240×160**：BG0 只绘制画面中间一块，其余索引为 0（透明）。
   1080p 满高需要 1440×1080 → 相当于 9× 于原始素材，单张要 16× 推理再降采样。

## 多算法对比（本轮新增）

⚠️ EDSR 那条线已被取代：它对像素画的硬边会"水彩化"。现在按同一素材、同一判据跑多个候选：

```bash
python tools/port/upscale_bench.py --in port/art/bg_classroom_1x.png --out-dir port/art/bench   --edl local/dl/EDSR_x4.pb   --waifu2x "<dir>/waifu2x-ncnn-vulkan.exe"   --realcugan "<dir>/realcugan-ncnn-vulkan.exe"   --dialog-crop 30,76,100,34 --detail-crop 52,10,46,26
```

外部依赖（二者都是免安装 zip，解压即用，需要 Vulkan 设备）：

- waifu2x-ncnn-vulkan 20220728：`https://github.com/nihui/waifu2x-ncnn-vulkan/releases/download/20220728/waifu2x-ncnn-vulkan-20220728-windows.zip`
- realcugan-ncnn-vulkan 20220728：`https://github.com/nihui/realcugan-ncnn-vulkan/releases/download/20220728/realcugan-ncnn-vulkan-20220728-windows.zip`

产物：

| 文件 | 内容 |
| --- | --- |
| `art/bench/compare_main.png` | 6 格总览（最近邻/Lanczos/EDSR/waifu2x×2/Real-CUGAN），每格标素材·倍数·算法·耗时·真跑/降级 |
| `art/bench/crop_detail.png` | 天花板与窗框高频区，4× 后再放大 3× 看像素台阶 |
| `art/bench/crop_dialog.png` | 对话框覆盖区（1× 坐标 x30 y76 100×34） |
| `art/bench/compare_1080p*.png` | EDSR 链 vs waifu2x 链的 1:1 成品裁切 |
| `art/bench/metrics.json` | lap_var / grad_p99 / flat_frac / ringing / 耗时 |

实测（GPU，单张 160×120）：

| 候选 | 耗时 | grad_p99 | ringing |
| --- | --- | --- | --- |
| nearest（降级） | 0.00 s | 299.7 | 0.004（锐度来自方块） |
| lanczos（降级） | 0.00 s | 176.0 | 0.028 |
| EDSR_x4 | 2.44 s | 243.1 | 0.015 |
| waifu2x cunet -n0 | 0.93 s | 331.0 | 0.009 |
| **waifu2x upconv_7 anime -n0** | **0.68 s** | **356.7** | 0.010 |
| Real-CUGAN se -n-1 | 0.78 s | 331.1 | 0.013 |

1080p 全链（4× → 4× → 面积降采样到 1440×1080）：EDSR 58 s/张 vs **waifu2x anime 2.7 s/张**，
对话框区 grad_p99 160.0 → **312.0**。`art/bg_classroom_hd.png` 与 `screenshots/frame_2400x1080.png` 已换成新链产物。

判据与结论见 `docs/plans/2026-11-28-port-v2.md` §10.7：硬边保留 ✅、无塑料感/光晕 ✅、细节密度实质增加 ❌（超分无法创造信息）。
