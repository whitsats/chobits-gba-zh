# 游戏开发子项目执行计划（供并行开发智能体使用）

**日期** 2026-11-28　　**适用范围** `gba/` 子项目下的程序开发、脚本逆向与音频采集  
**总架构约束** 遵循 [2026-11-28-port-v3.md](2026-11-28-port-v3.md)：**Godot 4.7.2（`gl_compatibility`）+ 纯安卓原生触控 + 方案 A 完整小游戏 + 纯 GBA 素材体系**。  
**并行边界（重要）**：高清美术素材（AI 重绘）由另两条线协同产出；开发侧先用 `extract_all.py` 解出的 1× / `waifu2x` 占位图推进全部逻辑，**严禁在开发代码中写死超分细节或混用父仓 PS2 素材**，只需严格遵守第 2 节的「资产接口契约」。

---

## 0. 绝对约束（开工前必读）

1. **严禁引入 GBA 虚拟按键或外接手柄逻辑**：不做屏幕虚拟十字键 / A / B / L / R / Select / Start，不做蓝牙/OTG 手柄兼容代码。
2. **严禁混用父仓 PS2 素材**：`../port/`、`../ps2-port/` 属于另一款 Broccoli PS2 游戏，所有输入与资产严格限定在 `gba/` 目录内。
3. **小游戏不得简化**：必须完整保留「起床体操（おめざ体操）/ 丝茉茉舞（すももダンス）」Lv 1–20、每级 2 组 × 8 拍 = 16/16 的节拍记忆玩法与升级逻辑，触控采用 **方案 A（2→4→6→8 对称色彩动作圆键）**。
4. **代码规范与验证闭环**：每次完成一个模块必须实际运行 Godot 无头检查 / 截图或单测验证并报告输出，不以“应该可以”结项。

---

## 1. 模块拆解与推进顺序

### 模块 G1：ROM 事件脚本与分支逆向（优先，消除流程猜谜）
**目标**：从日版 ROM `0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba` 自动解码事件脚本与分支状态机，生成完整可执行的 `port/data/scenes.json`，同时彻底查清汉化阶段尚未覆盖的「尾声 1–7」自然解锁条件。

- **已有入口线索（已在汉化文档核实）**：
  - 文本槽位与译文：[data/text-index.jsonl](../../data/text-index.jsonl)（7,037 条）、[data/translation.jsonl](../../data/translation.jsonl)、[data/translation-extra.jsonl](../../data/translation-extra.jsonl)（298 条）。
  - 文本指针表：`0x84E74`（9,109 项，见 [tools/build.py](../../tools/build.py#L24)）。
  - 56 项场景处理器表：`0x087317FC`（每项 8 字节，指向 Thumb 场景函数）。
  - 事件解释器与存档结构：派发入口 `0x080086FC`；尾声解锁位位于 `SRAM 0x30`（bit0–7 对应尾声 1–8）与 `SRAM 0x3F`（bit0–1 对应尾声 9–10）；行动地图门控表位于 `0x08099D24`。
  - 已有静态分析底座：[tools/rom/disasm_scan.py](../../tools/rom/disasm_scan.py)、[tools/rom/func_trace.py](../../tools/rom/func_trace.py)、[tools/qa/codemap.py](../../tools/qa/codemap.py)（已内置 `capstone` 5.x）。
- **产出**：
  - `tools/port/disasm_script.py`
  - `port/data/scenes.json`（包含每段剧情的 `scene_id`、背景 ID、CG ID、立绘/头像 ID、BGM ID、说话人、台词文本 ID、选择支跳转、三维数值增减、服装解锁标志、小游戏触发点、第 14 天尾声 1–10 判定条件）
- **验证方式**：第 1、2、7、14 天主线及尾声 8/9/10 路线与实机攻略对照一致，同时在脚本层面给出尾声 1–7 的精确触发条件表。

---

### 模块 G2：Godot 4.7.2 安卓自适应壳与原生触控框架
**目标**：重构 `port/`，搭建适配 16:9～20:9 横屏手机、安全区避让与安卓系统返回键的通用运行时外壳。

- **环境基线（已验证可用）**：
  - Godot：`local/dl/Godot_v4.7.2-stable_win64_console.exe`（`4.7.2.stable.official.ed1daf0bf`）
  - 渲染器：`gl_compatibility`，开启 `rendering/textures/vram_compression/import_etc2_astc=true`
  - 字体：`port/fonts/NotoSansSC-VF.ttf`（或按需生成静态中文字集防止低端机首帧卡顿）
  - Android SDK：`D:\SoftWares\AndroidSDK`、JDK：`D:\SoftWares\JDK`
- **关键工程要求**：
  - `project.godot` 配置：`viewport_width=1920`、`viewport_height=1080`、`stretch/mode="canvas_items"`、`stretch/aspect="expand"`、`window/handheld/orientation=4`（`sensor_landscape`）。
  - 避坑：**禁止**使用 `Color(246, 214, 140)` 传 0–255 整数（旧版 spike 的过曝 Bug），一律用 `Color8(...)` 或归一化浮点。
  - 安全区适配：监听窗口尺寸变化，通过 `DisplayServer.get_display_safe_area()` 换算画布边距避让刘海/挖孔屏。
  - 安卓返回键：`func _notification(what)` 截获 `NOTIFICATION_WM_GO_BACK_REQUEST`（同步在桌面端绑定 `ui_cancel`），实现逐级退回（子界面 → 主菜单 → 退出确认弹窗）。
- **核心 Autoload 单例**：
  - `GameState`：管理当前天数（1–14）、时段（早/午/夜）、金钱、三维（智能/感情/信赖）、服装收集位（16 件）、CG 解锁位（132 张）、尾声解锁位（1–10）。
  - `SaveSystem`：3 个手动存档槽 + 1 个自动存档槽（序列化到 `user://saves/`），界面复刻原版天数/衣服数/持有金/能力值两页切换。
  - `AssetResolver`：按「第 2 节资产契约」加载 `assets/hd/`（优先）或回退 `assets/base/`（1×/`waifu2x`），支持设置里一键切换「**高清重绘 / 像素原味**」。

---

### 模块 G3：全系统原生触控界面移植
基于 G1 产出的 `scenes.json` 与 G2 框架，依次实现以下纯触控模块：

| 系统 | 原版逻辑保留 | 原生安卓触控改造（去按键） |
| --- | --- | --- |
| **标题与开场** | Start / Data Load / 通关后 Option 附加菜单 | 直接点击按钮；通关标志解锁附加菜单入口 |
| **主角命名** | 默认「本须和秀树」与自定义姓名 | 直接调用安卓软键盘 `LineEdit`，附「一键恢复默认」 |
| **剧情对白与日常** | 7,037 条对白、控制符 `0x01`/`0x02`/`0x09`、选择支、打工/学习过场 | 点击舞台推进，直接点击选项卡片；屏幕右侧悬浮「**和唧对话**」按钮替代原 `R 键`（并将第 1 天 `AOCJ:00051458`/`000514cc`「请按下 R 键」提示同步适配为引导点击该按钮）；顶部/底栏放「履历 / 自动 / 快进 / 隐藏UI / 菜单」 |
| **行动地图** | 每日开放地点列表（共 10 类地点 + 换装 + 网购） | 直接点击地图建筑气泡进店（不再移动光标，彻底消除空地误触） |
| **换装与网购** | 4 页 × 16 套服装展示、未获得提示屏、网购隔日送达 | 左右滑动或点击 `< / >` 翻页（替代 `L/R`）；直接点选穿戴或查看获取提示 |
| **CG / 声音 / 章节** | 132 张 CG 列表+详情、BGM/SE 鉴赏、序章+10 尾声回顾 | 滑动/`< >` 翻页；右上角「**详情**」图标按钮切换 CG 编号/时间/地点元数据（替代 `Select`） |
| **留言履历** | 历史对白回看 | 触摸上下滚动列表 |

---

### 模块 G4：小游戏独立实现（方案 A · Lv 1–20 完整版）
**规则基线**（源自 [minigame-score-proof.lua](../../tools/qa/minigame-score-proof.lua) 与 [mg-score-journey.log](../quality/evidence/mg-score-journey.log)）：
- 共用同一套引擎，分「**起床体操**」与「**丝茉茉舞**」两种模式；
- 每级 **2 组 × 8 拍 = 16 拍**；随等级解锁不同动作数量：**Lv 1–3 用 2 种 → Lv 4–6 用 4 种 → Lv 7–9 用 6 种 → Lv 10–20 用 8 种**；
- 演示期按节拍（随等级从 ~0.55s 提速至 ~0.28s）播放笛声提示并依次点亮 8 个音符格；作答期按节拍窗点击对应动作，命中率写入 16 格竖向进度条并判定升级（`LEVEL UP`）及主线数值/服装奖励。

**方案 A 触控 UI 规格**：
- 严禁出现 `A/B/L/R/方向箭头` 字样；将 8 个指令槽位抽象为 **8 种固定颜色 + 丝茉茉动作剪影 + 简短中文标签的圆形拍击键**（左右大拇指对称弧区各最多 4 枚，随等级动态显隐 `2/4/6/8` 枚）：
  - 左区：`1 蹲跳(天蓝)`、`2 左倾(琥珀)`、`5 点地(紫罗兰)`、`6 左滑(珊瑚橙)`
  - 右区：`0 拍手(粉红)`、`3 右倾(翠绿)`、`4 旋转(金黄)`、`7 右滑(青碧)`
- **小游戏 Q 版精灵（丝茉茉/秀树）**一律使用整数倍近邻 / xBRZ Shader 渲染，保持像素锐利与动画流畅，附带 `Input.vibrate_handheld(18)` 轻触震动反馈。

---

### 模块 G5：音频全量采集
- 编写 BizHawk Lua 脚本自动打开通关存档的「声音鉴赏（Sound Test）」菜单，遍历全部 BGM 与 SE 曲目导出干净 `.wav`，用 Python/FFmpeg 裁切静音并识别循环点，转码为 `.ogg` 放入 `port/assets/audio/` 并生成 `audio_manifest.json`（含 `bgm`、`se`、`whistle_cues`）。

---

## 2. 并行协作：资产接口契约（Dev 组 ↔ HD 美术组唯一对接面）

> **最新实测交接（2026-11-29）**：高清化审阅结果、已过检 `285/291` 清单、`6` 张长图暂退 `input_4x` 规则及立绘/`exact_duplicate_of` 合包指南详见 [2026-11-29-hd-handoff.md](2026-11-29-hd-handoff.md)。

高清组（`tools/port/extract_all.py` + Muse 重绘产线）输出的 [manifest.json](../../local/port/assets_extracted/kaggle_pack/manifest.json) 与重绘包共覆盖 **1,636** 项 ROM 视觉资产（含 **1,297** 项去重 `waifu2x 4×` 输入，其中 **291** 项 / **219** 基础簇走 SDXL 重绘，其余 UI/立绘/精灵走 `waifu2x 4×`），并已拆分打包为 7 个单包 `< 22 MB` 的自包含压缩包 `kaggle_pack_input_part1..7.zip`（合计 `1,299` 个唯一文件，与 `manifest.json` 严格一致）。

所有资产均采用统一的 `<category>/<id>.png` 相对路径键（`raw_rel` / `waifu4x_rel` / `redraw_rel` 一一对应），重绘项另附按原始比例计算的 `sdxl_size` 与 `target_hd_size` 字段，确保长卷 CG 不被压扁。游戏开发组按以下实测目录契约读取即可实现「**开发先跑占位图、重绘图随时零改码热替换**」：

```text
gba/port/assets/
  manifest.json                       # 资产总索引：继承 assets_extracted/kaggle_pack/manifest.json（含 target_hd_size / canvas_bbox）
  {hd|base}/                          # 同结构两套根目录（hd=AI重绘成品，base=local/port/assets_extracted/kaggle_pack/input_4x 或 raw_1x）
    01_bg/<id>.png                    # 25 张可用场景背景（24 张 4:3 -> 1440×1080；prolog01 长图 240×256 -> 1620×1728；跳过纯黑 bb）
    01_ui_screens/<id>.png            # 31 张 UI/标题/Logo/城镇地图/换装网购/画廊/履历底板（含 2 张片尾艺术底图可重绘 + 29 张 waifu2x 4×）
    01_ui_rgba/<id>.png               # 782 帧（534 去重 4×）透明 UI：对话框/选项/存档卡/履历框/日历徽章/按钮/角色半身立绘/片尾字幕/0x9c9d0 丝茉茉菜单动画
    02_cg/<id>.png                    # 145 张可用事件 CG（含 pro/tall 竖向长图：grp04 1440×1584、grp15 1440×1296、grp24 1440×2088、grp77/103 1440×2304、grp102 1440×1368；跳过 005_dammy）
    02_prologue/<id>.png              # 10 张序章切图（000_pro_grp00..012_pro_grp12，含长图 004_pro_grp04 -> 1440×1800）
    02_end/<id>.png                   # 10 张尾声全屏图（160_end1..169_end10，3:2 -> 1620×1080）
    03_c14/<id>.png                   # 31 张 OP/剧情切图（c14_00..29 + op_lightning，4:3 -> 1440×1080）
    03_c14_anim/<id>.png              # 72 帧过场动画（68 去重，20 簇）：g7_hideki(7f)、g15_chii(15f)、g8_chii_iris(8f)、g6a/b(各6f)、唤醒之眼 eye_wake(30f)
    04_chii_bust_rgba/<id>.png        # 18 套小唧站姿换装全身合成图 RGBA（waifu2x 4× + canvas_bbox 对齐锚点）
    04_chii_bust_parts_rgba/<id>.png  # 80 帧（79 去重 4×）bust01..04 表情差分图层；叠加偏移 dx=(part.canvas_bbox[0]-outfit.canvas_bbox[0])*4, dy=(part.canvas_bbox[1]-outfit.canvas_bbox[1])*4
    04_chii_closeup_rgba/<id>.png     # 19 帧小唧特写唇形与眨眼动画 RGBA（waifu2x 4×）
    04_op_hands_anim_bg/<id>.png      # 28 帧 OP 手部剪影背景（160×120 4bpp）
    04_op_hands_anim_rgba/<id>.png    # 28 帧（27 去重 4×）OP 手部前景透明动画 RGBA
    05_kao_rgba/<id>.png              # 74 帧（73 去重 4×）18 位角色对话框头像 RGBA
    06_minigame_rgba/<id>.png         # 281 帧（227 去重 4×）早操小游戏全集：mg_frame_bg + 35 枚 mg_icon HUD + 全部 22 套丝茉茉/秀树动作动画（246 帧）
  audio/bgm/*.ogg                     # BGM + loops.json
  audio/se/*.ogg                      # SE 音效
```

**降级查找顺序**：`AssetResolver` 加载某 `<category>/<id>.png` 时，优先查 `res://assets/hd/<rel_path>`（Muse 重绘成品），不存在则自动回退 `res://assets/base/<rel_path>`（`input_4x/` 或 `raw_1x/` 占位），从而保证游戏开发与 AI 重绘两条线全程零阻塞并行。

---

## 3. 验收标准与里程碑（Dev 组交付检查表）

1. **M1（脚本与音频通）**：`disasm_script.py` 导出全量 `scenes.json`（含尾声 1–10 判定逻辑），音频列表与声音鉴赏 100% 对齐无爆音。
2. **M2（核心框架 + 方案 A 小游戏）**：Godot 跑通桌面 & Android Debug APK；安全区/返回键正常；小游戏 Lv 1/4/7/13/20 全档位可玩且 16/16 升级闭环成立。
3. **M3（全系统与 14 天通测）**：从新建存档打通第 1–14 天主线及换装、地图、CG 鉴赏、10 尾声，无日文残留与死锁。
4. **M4（安卓真机打包验收）**：接入高清重绘包后导出签名 Release APK / AAB，验证冷启动、前后台切换存档不丢失、不同宽高比手机无裁切。
