# GBA → Godot 全量移植实施方案

2026-12-01 · 适用工程 `D:\Code\Chobits\gba` · 对照当前工作区与历史验收记录编写

**交付目标**　离线 Android 原生触控版。从新记录出发，可以走完第 1～14 天、自然解锁可达的 6 个尾声（END1–4 已按 shipped 内容证明不可达并记录为 out of scope），并完成两种小游戏、换装、购物、收集和通关后的回顾。

**实现方式**　保留现有 Godot 外壳、触屏界面与资源加载链。在其上增加数据编译、事件调度和日程系统，新增剧情与规则通过独立的数据文件接入。下文给出数据接口、实施步骤和验收方法。具体台词、分支数据、原作规则样本和资源由你自行确认并填入本地工程。

**范围**　以项目 v3 的单机约定为准。横屏 Android、离线 APK 和配套贴图包为私用交付主线。原机双机通信延用既有范围中的豁免，历史入口可作为只读提示页保留；如要恢复实际传输，单独定义协议、目标设备与验收。AAB 只在选择商店交付时纳入。 [原移植 v3 计划](2026-11-28-port-v3.md)

## 1. 开工基线

| 模块 | 当前工作区能证明的进度 | 全量交付缺口 |
| --- | --- | --- |
| 剧情与中文 | `7,036` 条非空译文对齐。`scenes.json` 现有 1,277 个场景 / 16,153 个 say / 120 个 choice：序章、1,103 个 ROM 文本组回退场景、262 句档案，以及 VM 生成的 125 个运行期 Event、15 天 / 17 个 flow、14 个可加载 Select、10 尾声场景；`days` 1–14 全部为 `vm_decoded` | VM 已给出每日 Event 序列/选项/旗标/钱与数值/BGM/尾声条件；Day1–2 与 Day8 子流程已跑通。`AddParam(channel,value)` 是唯一属性变更，`AddChiParam*` 的 body 事件（SE/DrawChi/Chi 窗口/Print）已按顺序进入数据和 VN 执行路径；资源 index 已按 ROM 表解出：`DrawFace` 4,984 处（68 个唯一值，0x92a68 KAO 表）、`DrawBg`/`DrawEventBg` 486 处（482 真实 + 4 个 dammy 空白占位，0x9103c 表）、服装 30 处（10 个唯一值，0x925a0 表）；`SelectDay` 的 45 个回退场景已删除，14 个可加载 Select 的 42 个选项都有真实 Event 目标 |
| 日程与地图 | 第 1 天下午地图有 9 个标记，目前只有「回家」能到试玩终点 | 地点随日程、状态和前置事件开放。可达事件都有完成、返回或推进时段的后继 |
| 存档 | 一自动档、三手动档；手动载入同步继续位置。对白能恢复背景与 BGM，小游戏重新载入保留题目 | 以稳定节点 ID 持久化；兼容节点新增、旧档、跨日事务及重复结算 |
| 小游戏 | 两种模式的触屏引擎与级别参数已存在，主线目前实际只触发醒神操 Lv.1。已做逐拍反馈、准备条、暂停、同题重试与像素清晰化 | 两种模式均须正式进入剧情/练习入口，并以实际结果驱动等级、分支与奖励 |
| 图像、音乐及鉴赏 | 现有贴图包含 1,634 张基础、291 张高清；音频清单有 63 条。当前鉴赏页按资产清单浏览 145 张事件 CG | 核对逻辑收集 ID 与图像文件的映射、触发时机、解锁和回放。旧计划写 132 张，当前页面扫描 145 个事件图文件。先建立逻辑目录和文件映射，再确认验收数量 |
| Android | `port/build/touch-shell-debug.apk` 通过 v2/v3 签名，独立 PCK 能挂载（校验值见 `port/build/SHA256SUMS`） | 最新整包的真机触控、后台恢复、覆盖安装和低资源测试。桌面截图只证明布局 |

历史汉化补丁报告有原 ROM 主线、晨练到 Lv.20、尾声 8～10 的实跑证据。尾声 1～7 当时缺自然解锁证据。它可以作为独立参照，Godot 的每条路线仍需重新验收。 [工程说明](../../port/README.md) · [汉化验收报告](../quality/2026-11-28-acceptance-report.md) · [汉化验收矩阵](../quality/2026-11-28-acceptance-matrix.md)

**本次运行时复核（2026-12-05 最终数据）**　译稿同步通过；Godot 主线探针 57/57、日程检查 50/50、真实控制器 Day1→Day14 默认全路线通过；六条尾声路线 checks 150/150/154/152/150/150（0 失败），每条另做冷启动续档 6/0；Day1→Day2+Day8 E2E 56/56、结局条件 37/37、场景检查 17,734 项 0 失败。19 个登记套件 + 2 个端到端探针全部 rc=0，统一输出见 `docs/quality/evidence/final_tree_2026-12-05.log`。`full_route_probe.gd` 从新档连续到达 Day14 结束，Day3 与 Day10 两次事件中途冷启动均恢复同一节点；4 次真实小游戏 16/16，没有缺日、缺 flow、unsupported、unresolved 或脚本错误。

**保护现状**　当前 GBA 工作区有仍未跟踪的运行时文件和资源，`HEAD` 无法单独重建现有试玩版。开发前保留当前文件快照与隔离测试档。如果从新工作树开始，先确认它带上你实际使用的本地源码、清单和测试素材。路线生成文件、可编辑输入、构建证据各自有明确位置。仅对隔离存档运行会写入 `user://saves` 的探针。

## 2. 总体结构与数据契约

```text
你确认的本地场景及玩法资料
         ↓
本地内容源 → Python 编译 / 校验 → port/data/ 运行数据
                                      ↓
Godot：SceneData → 事件运行器 → GameState / SaveSystem
                          ↘ 统一切换入口 → VN / 地图 / 小游戏 / 其他活动
                                           ↘ AssetResolver / AudioLayer
独立验证：原作记录 + 人工测试样本 → 预期状态轨迹 ⇄ Godot 实际轨迹
```

| 数据 | 建议字段或约束 |
| --- | --- |
| 节点引用 | `scene_id + node_id`。台词 `text_id` 和素材键独立存在。相同台词可以被不同节点引用，插入新台词也不应改变后续旧档位置 |
| 事件 | 类型包括对白、选择、跳转、状态效果、资源提示、活动入口和结局。等待外部输入的事件返回明确状态。节点可记录 `evidence_ref` 指向本地证据目录 |
| 条件 | 只允许声明式比较、标志、集合包含及布尔组合。缺字段、类型错误和表项冲突都应报告。多条条件同时命中时显式声明优先级与默认后继 |
| 效果 | 持有金、能力值、旗标、收集项、当日动作标记等通过同一个状态入口申请更新。先验证条件和后继，再一次提交结果。可重复进入的事件须区分每次都允许、每日一次、整局一次 |
| 活动结果 | 活动实例 ID、模式、等级、成绩、结束原因、后继引用。失败、超时、退出、完成有明确去向。关闭暂停弹层只继续当前活动 |
| 存档 | 保存格式与内容分别版本化。局中状态、全局解锁和用户设置有明确所有权。记录可见的稳定位置、必要视听状态、关联活动及其恢复策略 |
| 证据 | 每项记录来源版本、初始条件、用户输入、预期后继、前后状态差值、观测方式和结论。标注 `observed`（实测）、`fixture_only`（定向测试）、`unverified`（待核） |

下面是供编译器和运行器使用的虚构测试数据。它能同时验证可写状态、选择后继与地图返回。

```yaml
scene_id: sample_event
entry: question
nodes:
  - id: question
    kind: choice
    options:
      - { id: help, target: add_point }
      - { id: leave, target: return }
  - id: add_point
    kind: effect
    effects: [{ field: sample_score, op: add, value: 1 }]
    next: return
  - id: return
    kind: activity_exit
    target: { scene_id: sample_map, node_id: entry }
```

预期从测试状态 `sample_score=0` 出发，选 `help` 得到 1，选 `leave` 仍为 0，两者的后继相同。给 `add_point` 与另一个无输入节点接成一个环，编译器应拦下；运行器的跨场景执行预算也应在这种输入下停止并报出最近几条执行记录。

先沿用 `port/data/scenes.json` 作为运行接口。建议新增可编辑目录 `tools/port/content/` 和生成报告 `port/build/content-coverage.json`，由 `tools/port/build_scenes.py` 生成运行产物。`script_corpus.json` 和原译稿仍提供台词文本。运行时只加载结构化数据及资源键，解释器、渲染层和数据生成脚本之间通过上述接口交接。上述两个新路径是建议，当前尚不存在。

## 3. 里程碑一 · 冻结基线与建立内容清单

改动位置建议为 `tools/port/build_scenes.py`、`tools/port/verify_translation_sync.py`、`port/scene_data.gd`。以现有主线探针和一组通用的最小场景数据作为初始测试。

1. **冻结当前样本。** 从目前的试玩目录导出自动档和手动档只读副本，覆盖序章中途、小游戏入口、地图及试玩结束。记录包版本、剧情数据哈希、生成工具版本和现有测试结果。
2. **建立逻辑目录。** 按天-时段-活动、地点、可选条件、收集项、小游戏模式、结局建立唯一 ID。每个条目都写预期入口、退出、状态变化、所需视听资源、证据和当前验证状态。将现有地图 9 个地点视为当日样本。
3. **先使编译器可试跑。** 为 `build_scenes.py` 增加显式输出目录和只校验模式。排序固定，生成报告有稳定字段和缺项列表。现有脚本的 `--verify` 会重写运行数据，建议先跑第 9 节的只读译稿校验。
4. **实现静态检查。** 未知节点类型、重复 ID、找不到的文本/图片/音频/跳转、空选择、无退出路径、无输入的控制流循环均报错。故意不开放的位置有明确原因和标记。全量构建要求所有完成路径有合法终点，诊断场景从测试入口单独挂载。
5. **加一个合成样本。** 例如“日程样本 A → 两个选项 → 选择一加一分、选择二不加分 → 返回地图”。断言两条路径的后继和状态差分别正确。刻意放入一个无效跳转 ID，确认编译器失败并给出数据文件、事件 ID 和对应字段。

**完成门槛**　相同输入两次生成的数据哈希一致。现有序章和第 1 天试玩通过回归。编译报告能明确列出下一批需要补的数据。`7,036` 条译文对齐与剧情可达率在报告中分开。

## 4. 里程碑二 · 事件运行器与旧档兼容

核心改动落在 `port/game/game.gd`、`port/game/vn_screen.gd`、`port/game_state.gd`、`port/save_system.gd`。建议将纯规则执行放在新 `port/game/event_runner.gd`，让同一套代码能在无头测试中执行。

1. **分离执行与显示。** 运行器给出“等对白确认、等选择、等活动结果、到结局”之一，UI 订阅呈现效果并提交用户输入。将目前在 VN 节点循环里处理的状态效果逐类迁移。未知节点要报告错误，自动执行预算要覆盖整次跨场景推进，避免递归跳转重置计数。用原有切片对照，前台不重复响声，连点和双重返回只处理一次。
2. **统一活动出口。** 地图、小游戏和菜单统一返回调用者指定的后继。同一活动完成 ID 只提交一次，即使双击结算键、切后台或加载同一检查点也不重复扣款或发奖励。
3. **给旧档迁移。** 冻结当前 `scene_id / node_index` 映射，生成 `content_version` 对应的 `node_id`。对已知旧档先在内存迁移、校验和保存新副本。旧档无法定位时，报告无法匹配的章节，并给可选的最近安全检查点，保留原槽。未知未来版本停止读入。
4. **决定检查点语义。** 对白位置保存到已显示节点，恢复时重建画面与当前 BGM。避免重复执行钱款、解锁、一次性事件。地图恢复到原日程。小游戏先沿用“同题从头”，如改为中拍恢复，再增加相位、输入序号和计时状态做独立迁移。
5. **验证异常恢复。** 在隔离目录用截断档、结构错误档、过期版本、拒写或空间不足做回归。现有 `SaveSystem` 会在解码失败时回退 `.bak`，还要覆盖“能解码成字典，字段校验却失效”的情况。对自动和手动槽分别检测写入中断后至少存在一个可读版本。

**完成门槛**　插入节点前后，旧档进入同一段内容并得到同一背景、音乐、日程；领取之前退出可续做，领取之后重启不二次入账。事件测试须覆盖前台、返回标题和冷启动三条路径。

## 5. 里程碑三 · 日程与路线，用可玩的整天交付

核心改动在 `port/game/map_screen.gd`、`port/game_state.gd`、`port/game/game.gd` 和内容输入。建议新增集中式的日程规则模块与同一份条目目录，由地图和事件运行器共享。

1. **先做第 1 天的完整循环。** 用你已验证的一条真实记录填入数据，从上午活动进入下午地点，完成后进入晚间，休息并存档，冷启动后进入第 2 天。还要覆盖另一条地点选择、拒绝或退出路径，以及同一时段返回地图。
2. **实现同一套门控规则。** 门店、地点、打工、学习、回家、对话、换装和购物共享时段与地点判定。读写时间只由日程系统执行。地图禁用状态可解释，地点入口复用同一个资格判断。
3. **先铺通主线，再分批补支线。** 建议工作批次为第 1～2 天、第 3～7 天、第 8～13 天、第 14 天与回顾。每批都从前一批的正常存档进入，记录中途返回的去向；如果批次里存在重复地点，先写规则再扩数据。
4. **同时覆盖正负用例。** 足额与余额差一单位、阈值下/等于/上、前置未完成与完成、重复访问、同一事件在不同日期、提前和越时段进入都要有样本。条目没有证据时保留待核状态。
5. **集中结局判定。** 先建立 10 个预期 ID、回放入口及其各自的预期标志。跑出自然路线后再登记为通过。阈值重叠按证据定优先级。12 月 2 日 已完成：END5/6/7/8/9/10 六条路线由真实控制器记录；END1–4 记录为 shipped 内容不可达（见 W1 §8.1）。

**完成门槛**　至少一条路线从全新存档独立走完 14 天。同一份报告覆盖所有必需日程、所有已开放地点、10 个自然触发结局及其标题页回放。手工预置状态适合测阈值和 UI，只计定向证据。

## 6. 里程碑四 · 完成小游戏、收集系统与触屏体验

实现文件见下表。先用合成活动结果测试主线效果，再接现有 UI 的真实输入。这一批可以与第 1～2 天之后的路线数据并行推进。

| 模块 | 实施步骤 | 可交付的验收证据 |
| --- | --- | --- |
| 两种小游戏 | 在 `port/minigame_engine.gd` 保留节拍逻辑可固定 seed 回放；`port/game/minigame_screen.gd` 保留准备条、按下即响应、符号与震动、触屏暂停和原尺寸像素帧。在 `port/game/game.gd` 接收真实成绩与结束原因，按你验证的数据处理等级、后继与奖励 | 两种模式分别验 Lv.1～20，着重测动作种类边界 Lv.1、4、7、10、20。测正确、误按、提前、超时、长按、快速连续、多点、帧率抖动及后台。另从真实入口完成升级、继续剧情和冷启动后的恢复 |
| 服装与购物 | 建议新增 `port/game/wardrobe_screen.gd`、`port/game/shop_screen.gd`。用显式条目表示获得、未获得提示、可购买、在途和已送达。扣款与下单同一次提交，跨日只投递一次，已有服装重复购买由内容规则决定 | 分页、查阅、换装、余额不足、成功下单、从下单前与送达前存档恢复。触摸和系统返回均回到来处 |
| 鉴赏与回看 | 在 `port/gallery_screen.gd`、`port/sound_room.gd` 增加玩家已解锁逻辑和章节回放。保留素材浏览作为调试工具。按逻辑收藏 ID 显示，支持一项关联多张图片，回放通过只读会话打开 | 自然解锁前后能看到差异，回放不会改变主线位置、数值或额外解锁。声音页退出后清理音频。缺项日志按逻辑 ID 报告 |
| 音频与转场 | 在 `port/audio_layer.gd` 与场景数据登记 BGM、SE、VOICE 和停止时机。稳定的场景切换函数统一处理旧画面退出、下一场预加载、遮罩和输入恢复 | 抽测对白和分支的背景、立绘、CG、换曲、语音停止；进出小游戏、晚间跨日和结局过场的停留、连点、后台和返回没有吞输入 |
| 通用触控 | 沿用 `safe_margins.gd` 和现有 16:9～21:9 测试。主操作留在安全区，地图可用状态兼用文字或形状，小游戏命中反馈已有符号。支持从隐藏对白状态先恢复界面 | 对话、选项、地图和圆键均由真实按钮或视口输入测试。用常见横屏比例和手机正反横屏分别查刘海、系统手势、软键盘和多指操作 |

**完成门槛**　每个互动系统至少有一条从正常入口进入、操作、保存、重启或完成、回到原场景的路径。通过关卡引擎的固定 seed 单测与触屏验收分别记录。

## 7. 里程碑五 · 离线 Android 与资源容错

改动位置为 `port/export_presets.cfg`、`port/asset_resolver.gd`、`tools/port/verify_apk.py` 和 `port/tests/pack_checks.gd`。保留 APK 与贴图 PCK 双产物。

1. **配对。** 每次候选版本保存代码快照、Godot 与导出模板版本、包名、ABI、版本号、源码与资源数据哈希、APK/PCK SHA-256。给资源目录设置内容版本，APK 启动时能清楚提示缺包、错包和加载失败。正常更新沿用包名和可更新的签名。
2. **独立挂载。** 在临时最小工程中只有测试、清单和 PCK，运行贴图挂载检查。这样能发现“工作区图片有、发布包里没有”。游戏资源在引用前完成挂载。多包同路径时，Godot 的挂载顺序与替换参数会影响实际读取来源。 [Godot 资源包文档](https://docs.godotengine.org/en/stable/tutorials/export/exporting_pcks.html)
3. **真机走完整操作。** 设备需记录型号、Android 版本、刷新率、分辨率和 APK/PCK 哈希。用同一对产物测冷启动、标题、新记录软键盘、继续、地图、小游戏、切后台、进程重建、离线、覆盖安装续档。额外检查存储空间不足、资源错配时是否能恢复。
4. **设性能基线。** 记录冷启动到可点标题、最慢转场、连续切换 CG 后内存、小游戏长帧分布、首拍触控到反馈的感受或录像。先在自己的目标手机取得数据，再定阈值；记录版本间变化，并重跑关键帧率场景。
5. **对应不同证据。** PC 无头覆盖数据和状态，PC 渲染覆盖布局，模拟器覆盖启动和部分兼容。真机覆盖物理触屏、声音和系统生命周期。应用暂停通知可以用于快速保存，仍需通过强制结束进程后读档的用例验证。 [Godot Node 生命周期文档](https://docs.godotengine.org/en/stable/classes/class_node.html)

**完成门槛**　Android 候选 APK 签名通过、正确 PCK 在空贴图环境可独立加载，真机断网能从新档正常进入游玩。稳定存档能被同签名的下一版本继承。缺包与错包的提示有处理路径。

## 8. 完成总表与记录模板

| 完成项 | 最低证据要求 |
| --- | --- |
| 日程与剧情 | 14 天全部有可达路径。每个必需事件/地点存在从正常入口进入和返回的记录；分支条件有边界用例；无试玩终点或未接入占位阻断正式路径 |
| 10 个尾声 | 6 个可达尾声均从有效新档出发正常游玩获得目标 ID，记录最终状态与回放；END1–4 记录不可达的同数据证据，不用 stub 冒充。 |
| 小游戏 | 2 × 20 级的逻辑用例，加两种模式从正常入口的实际操作。每种结束原因的后继及状态效果通过，重复提交不重发 |
| 中文与呈现 | 生成校验没有缺失或未获准覆盖。剧情、系统和图鉴的文本使用正确源、长句不裁切，背景/CG、BGM/SE/VOICE 的挂接有场景样本 |
| 收藏与道具 | 每个应收集项有唯一逻辑条目及对应展示，取得、保留、查看、返回与越界购买分别覆盖 |
| 存档 | 四个槽的读写和版本迁移、后台和冷启动、坏档与写入异常。重放临界点后，进度保留且状态效果只发生一次 |
| 安卓 | 离线安装、包签名和资源、设备横屏、输入、生命周期和同签名更新通过。按哈希保留候选包与对应报告 |

每条测试用下面字段记录一行，放在本地路线证据报告。分母用你确认的逻辑目录，分别统计未实现、已实现待实测、定向用例通过和自然流程通过。

```text
case_id | source_version | content_version | initial_state
        | input_sequence_reference | expected_target | actual_target
        | expected_state_delta | actual_state_delta | evidence_path | result
```

覆盖同一条流程的测试可一起运行，但每一项要能追溯到独立证据。例如菜单可显示全部结局列表只能证明 UI，完整验收还需要其实际获得、存档和回放证据。

## 9. 当前可运行的命令

从 `D:\Code\Chobits\gba` 用 PowerShell 执行。建议在单独开的 PowerShell 窗口里使用临时 `APPDATA`，关闭窗口后回到原环境。以下只运行现有入口，前面提到的事件/存档/全路线新检查随相应里程碑实现。

```powershell
$godot = (Resolve-Path .\local\dl\Godot_v4.7.2-stable_win64_console.exe).Path
$qaUserData = Join-Path ([IO.Path]::GetTempPath()) ("chobits-port-qa-" + [guid]::NewGuid())
New-Item -ItemType Directory -Path $qaUserData | Out-Null
$env:APPDATA = $qaUserData

python -B -X utf8 tools/port/verify_translation_sync.py --verify
& $godot --headless --path port --import
& $godot --headless --fixed-fps 60 --path port res://tests/scene_checks.tscn
& $godot --headless --fixed-fps 60 --path port res://tests/vn_click_checks.tscn
& $godot --headless --fixed-fps 60 --path port res://tests/minigame_checks.tscn
& $godot --headless --fixed-fps 60 --path port res://tests/asset_checks.tscn
& $godot --headless --fixed-fps 60 --path port res://tests/audio_op_checks.tscn
& $godot --headless --fixed-fps 60 --path port res://tests/day_flow_checks.tscn
& $godot --headless --fixed-fps 60 --path port res://tests/ending_gallery_checks.tscn
& $godot --headless --fixed-fps 60 --path port res://verify/op_handoff_probe.tscn
& $godot --headless --fixed-fps 60 --path port --script res://verify/mainline_probe.gd
& $godot --headless --fixed-fps 60 --path port --script res://verify/day_flow_probe.gd
& $godot --headless --fixed-fps 60 --path port --script res://verify/full_route_probe.gd

& $godot --path port res://verify/ui_aspect_capture.tscn --resolution 640x360 --audio-driver Dummy
```

每条命令需单独确认退出码和结束标记。文本、主线、日程、真实控制器 E2E、全自然日程、小游戏、布局的成功标记分别为 `TRANSLATION_SYNC_VERIFY_OK`、`MAINLINE_PROBE_OK`、`DAY_FLOW_CHECKS_OK`、`DAY_FLOW_E2E_OK`、`FULL_ROUTE_OK`、`MINIGAME_CHECKS_OK`、`UI_ASPECT_CAPTURE_OK`。`day_flow_probe.gd` 与 `full_route_probe.gd` 会新建自动档并回标题恢复，必须使用临时 `APPDATA`。截图场景需要渲染，默认会写入 `port/screenshots/ui/`；想保留既有截图时，先选用独立输出路径或保留副本。Godot 的 `--fixed-fps` 用来加速确定性验证，真机计时用实际帧间隔。

```powershell
$releasePair = Join-Path (Get-Location).Path "port/build/candidate"
New-Item -ItemType Directory -Path $releasePair -Force | Out-Null
$pck = Join-Path $releasePair "chobits_assets.pck"
$apk = Join-Path $releasePair "touch-shell-debug.apk"
& $godot --headless --path port --export-pack "Android Assets" $pck
& $godot --headless --path port --export-debug "Android" $apk
python -B -X utf8 tools/port/verify_apk.py $apk $pck
Get-FileHash -Algorithm SHA256 -LiteralPath $apk,$pck
```

APK 结构验证的成功标记为 `APK_SPLIT_CHECKS_OK`。贴图读入仍要单独跑 `pack_checks.tscn -- <PCK绝对路径>`，使用临时最小工程。按本机的 Android SDK 版本用 `apksigner verify --verbose` 验证签名，然后安排真机流程。导出工具与版本设置详见工程说明。 [项目导出说明](../../port/README.md) · [Godot 命令行导出](https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html#exporting)

## 10. 开工顺序

第一批工作可以按以下顺序落地，每项都可单独验收。

- [x] （不适用/已由隔离回归覆盖）本轮不覆盖现有试玩工作区：所有 Godot 路线与套件都通过绝对 `APPDATA` 使用独立存档，未读写用户存档；基线结果记录在本轮最终回归日志。
- [x] 给内容生成脚本加可选输出目录与只校验模式，用现有数据和一份故意写错的样本验证。
- [x] 冻结 v1 索引到稳定节点 ID 的映射，用一份旧地图档和一份旧对白档测试。
- [x] 做一个不含原作内容的分支样本，通过两条路径验证条件、状态、重复回放与单次结算。
- [x] 接入日程推进与门控、结局注册/回放、商店/换装/鉴赏解锁、异常存档恢复；用合成数据验证并接到真实暂停菜单/地图/VN 路径。VM 事件层已解出：`event_script_disasm.json` + `event_vm.json` + `scenes.json` 的 `vm_*` 场景、1–14 天 `days`、15 个 Select、10 个尾声条件；`AddParam(channel,value)` 已接入为唯一属性变更，`AddChiParam*` 的 body 事件已由 VN 执行并由 `event_rules_checks` 断言；剩余立绘/CG/服装 index 资源映射为显式 unknown（带地址与 reason），详见 [w1-native-events.md](../analysis/w1-native-events.md)。
- [x] 从真实标题新档跑通第 1 天 Event000/001/002 → 第 2 天 Event300（选项/小游戏）/Event003/Event005；在 Event001 中途存档并冷启动恢复同一节点。
- [x] Day8 Morning/Noon/Evening 作为带返回栈的子流程执行到第 8 天结束；`ending_registry.gd` 读取 VM 条件并验证 END7 只解锁尾声 7；另有六条 `EXPECT_ENDING` 路线验证 END5/6/7/8/9/10。
- [x] 用真实控制器从新档连续跑完 Day1–Day14 的默认行动路线；Day3/Day10 两次事件中途冷启动恢复同一节点，第 14 天结束卡正常。没有 blocked 日期或缺少的 flow。
- [x] 检查完整性审计：恢复 Day2-stop 和 stale `flow.event_node` 两处真实缺陷，确认 `full_route_probe` 与 `day_flow_probe` 变红后，从备份逐文件恢复；回滚后 140/0 与 56/0，全部 suites、Python 校验和生成物哈希恢复通过。审计 before/after 见 [w1-native-events.md](../analysis/w1-native-events.md#11-检查完整性审计12-月-2-日)。
- [x] 余下尾声的自然解锁路线逐个验收（12 月 2 日）：END5/6/7/8/9/10 六条真实路线均从新档跑到 Day14 并记录对应 ID（当前 checks 分别为 146/0、144/0、142/0、142/0、142/0、142/0）；END1–4 以 `tools/port/ending_reachability.py` 的严格上界枚举（6,296 个最终状态、最高总和 51 但无 `17/17/17`）和 `flag_29` 唯一 setter 的 `flag_18` 门不可满足为依据，记录为 out of scope。明细见 [w1-native-events.md §8.1](../analysis/w1-native-events.md#81-尾声路线实测与不可达证据12-月-2-日)。

在前五项通过前，大规模逐条录入剧情会被不稳定的跳转、存档与状态规则拖慢。先让一整天成为可反复回归的样本，再用同一套运行器和证据要求扩展余下内容。

