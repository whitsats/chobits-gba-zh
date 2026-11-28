# 人形电脑天使心 GBA 简体中文补丁 v0.9.4 验收报告

**验收日期** 2026 年 11 月 28 日  
**验收对象** AOCJ 日版《ちょびっツ ～アタシだけのヒト～》的 v0.9.4 简体中文补丁  
**结论** 单机主线、默认晨练 Lv 1–20 和发布物通过验收。尾声 8–10 已自然解锁，尾声 1–7 待实测。根据用户确认，本次验收范围为单机模拟器运行，双机传输和 GBA 真机兼容性免测。

CG 鉴赏详情的后续修订见[v0.9.5 排版回归](#八v095-cg-详情排版回归)。

从新游戏推进至第 14 天并返回标题，通关后可以进入 `Option` 和中文附加菜单。尾声 8、9、10 有自然解锁及章节可播放的证据。存档提示叠字、金额行贴靠和数字高低不齐均已复测。标题画面采用日版原始素材。

## 一、对象与方法

| 项目 | 实测条件 |
| --- | --- |
| 日版卡带 | `CHOBITS-MMV1`，游戏代码 `AOCJ`，厂商 `9N`，版本号 `0`，卡带头校验 `0x53` |
| 成品 | `local/build/v094a.gba` 与 `local/full-qa/chobits-zh-hans.gba` 使用同一发布哈希 |
| 运行环境 | Windows，BizHawk 2.11.1，mGBA 核心。以即时存档中的核心配置和版本字段为准 |
| 主线和分支 | 用游戏按键操作，按攻略在各时段选择开放地点，夜间走游戏内保存。从即时存档分段续跑，期间使用同一源码的逐步构建 |
| 发布构建回归 | 使用最终 IPS 回打所得 ROM，核对标题、存档、冷启动读档和通关附加菜单。章节和小游戏的单项证据分别标明覆盖范围 |
| 定向诊断 | 在隔离环境设置服装获得标志检查完整列表和提示。结局的自然解锁依据正常游玩后的存档位与章节回顾的可播放性 |

下文的「实测通过」表示做过列出的操作并得到对应结果。「构建核验通过」表示文字、字模或产物经过字节级检查。「待实测」表示缺少该项运行证据。`local/` 下的截图、脚本输出和即时存档均属本机证据。

## 二、主线和结局

第 1 天公寓教程出现「请按下 R 键」时，按 R 打开与唧的对话，完成当日剧情后写入 FILE 1。第 2 天可从新写入的存档继续推进。第 14 天夜间进入站前剧情，作出最终选择并推进至片尾，通关后可以返回标题。参见[第 1 天对话](../../local/full-qa/fresh-d01-conversation-r.png)、[第 2 天入口](../../local/full-qa/fresh-file-key1.png)和[第 14 天推进日志](../../local/full-qa/cleanfinish.log)。

### 一条从新建档出发的实跑路线

| 天数 | 早 | 午 | 夜 |
| --- | --- | --- | --- |
| 1 | 开场剧情 | 国分寺家 | 公寓，完成 R 键对话教学 |
| 2 | 晨间剧情和体操 | 关预备校 | 居酒屋 |
| 3 | 公寓 | 居酒屋 | 公寓 |
| 4 | 站前 | 公寓 | 居酒屋 |
| 5 | 站前 | 公园 | 公寓 |
| 6 | 公寓 | 公寓 | 公寓 |
| 7 | 山谷书店 | 站前 | 国分寺家 |
| 8 | 公寓 | 餐厅 | 公寓 |
| 9 | 公园 | 公寓 | 餐厅 |
| 10 | 奇洛儿 | 站前 | 公寓 |
| 11 | 公寓 | 公寓 | 居酒屋 |
| 12 | 关预备校 | 山谷书店 | 公寓 |
| 13 | 居酒屋 | 公寓 | 山谷书店 |
| 14 | 公寓 | 国分寺家 | 站前，选择结局 |

上表为实际进店顺序。日志中的 `apartment`、`pub` 和 `diner` 分别对应公寓、居酒屋和餐厅。参见[第 1 天日志](../../local/full-qa/fresh-route.log)、[第 2 至 6 天日志](../../local/full-qa/complete-route-continue.log)、[第 7 至 11 天日志](../../local/full-qa/complete-route-middle.log)、[第 12 至 14 天日志](../../local/full-qa/cleanfinish.log)、[中文资料集](https://bbs.newwise.com/thread-178-1-1.html)和[GameFAQs 流程攻略](https://gamefaqs.gamespot.com/gba/563129-chobits-for-gameboy-advance-atashi-dake-no-hito/faqs/19750)。

### 结局分支与存档

| 项目 | 结果 | 证据 |
| --- | --- | --- |
| 尾声 8 | 实测通过。`f4` 通关档的 `SRAM 0x30` bit 7 置位，章节回顾第 8 行可播放 | [存档位记录](evidence/accept-sram.log) · [播放探测](evidence/probe-end-f4.log) |
| 尾声 9 | 实测通过。`f1` 通关档的 `SRAM 0x3F` bit 0 置位，章节回顾第 9 行可播放 | [存档位记录](evidence/accept-sram.log) · [播放探测](evidence/probe-end-f1.log) |
| 尾声 10 | 实测通过。`f2` 和 `f6` 通关档的 `SRAM 0x3F` bit 1 置位，`f2` 的章节回顾第 10 行可播放 | [存档位记录](evidence/accept-sram.log) · [播放探测](evidence/probe-end-f2.log) |
| 尾声 1–7 | 文本构建核验通过。诊断中相应行可以点亮，自然解锁路线待实测 | [分支验收矩阵](2026-11-28-acceptance-matrix.md) |

默认晨练满级路线也推进到了结局。第 14 天早操结束时 `SRAM 0x30` 和 `0x3F` 都为 `00`。站前走首项后，`0x3F` 变为 `01`，章节回顾第 9 行可播放。`0x30` 保持 `00`。[存档与回顾日志](evidence/mg-journey-ending.log) · [尾声 9 播放](evidence/mg-journey-ending09.png)

## 三、界面与操作验收

| 验收项 | 结果 | 证据 |
| --- | --- | --- |
| 标题与入口 | 按约定使用日版原始标志、版权行和按键字样。三个图形资源及指针逐字节相同。启动画面、`Game Start` 和 `Data Load` 与原版逐像素一致。通关后实测从 `Option` 进入附加菜单 | [原标题](../../local/full-qa/original-title-a-start.png) · [原版选项入口](../../local/full-qa/original-title-a-extra.png) |
| 名字输入与开场 | 实测通过。字母、汉字、片假、平假标签及确认、取消可见，确认后可进入开场 | [名字输入](../../local/full-qa/cold-day1-name.png) · [开场](../../local/full-qa/d01-name-submitted.png) |
| 地图、日期和场景 | 实测通过。开放地点能进入，工作日和周末日期牌有中文实帧。居酒屋场景店招、打工及学习过场采用中文图块 | [周六](../../local/full-qa/release-d07-saturday.png) · [周日](../../local/full-qa/release-d08-sunday.png) · [居酒屋](../../local/full-qa/release-pub-entered-pub.png) · [打工](../../local/full-qa/current-work-sign.png) · [学习](../../local/full-qa/current-study-sign.png) |
| 留言履历 | 实测通过。上下标题显示「留言履历」 | [履历实帧](../../local/full-qa/history-release.png) |
| 换装 | 实测通过。日常可进入换装界面，使用隔离测试状态核对 4 页和全部 16 件已获得服装名 | [四页换装](../../local/wardrobe-qa/wardrobe-pages.png) |
| 换装提示 | 定向用例通过。核对无提示、带日期正文、网购提示、未获得遮罩和原版问号态 | [提示实帧汇总](../../local/wardrobe-qa/hint-sweep.png) |
| 附加菜单 | 实测通过。服装鉴赏、CG 鉴赏、声音鉴赏、章节回顾、通信五个入口有成品实帧 | [菜单](../../local/full-qa/report-option-menu.png) · [服装](../../local/full-qa/report-option-costume.png) · [声音](../../local/full-qa/report-option-sound.png) · [章节](../../local/full-qa/report-option-episode9.png) |
| CG 鉴赏 | 实测通过。列表显示编号与收集率，左右键切换图片，Select 显示或关闭详情，B 返回附加菜单 | [列表](../../local/full-qa/release-gallery-01.png) · [下一张](../../local/full-qa/release-gallery-02.png) · [详情](../../local/full-qa/release-gallery-detail.png) · [返回](../../local/full-qa/release-gallery-menu-return.png) |
| 通信菜单 | 已核对「发送提示信息」和「接收提示信息」入口。原版文本确认可分享 CG 和服装的收集提示。双机传输免测 | [通信页](../../local/full-qa/report-option-link.png) · [原版文本与译文](../../data/translation-extra.jsonl#L38) |

### 存档提示叠字

原版空槽 `0x4EED0` 曾写入「嗯？」，覆盖了 `0x4F000` 的「唧，记住了。」。恢复空槽后，保存或覆盖的完成提示只绘制一次。将「嗯？」重新填入空槽的负向测试会在严格构建时被拒绝。参见[存档完成实帧](../../local/full-qa/retail-title-save-6000.png)。

### 持有金和金额行

`6000` 的补零改用与首位一致的全角数字。存档界面和冷启动读档界面的金额绘制坐标均向下移 4 px。已检查 `0 元`、`6000 元`、空槽、两次确认和实际读档返回日程。

| 场景 | 结果 | 证据 |
| --- | --- | --- |
| 存档及覆盖 | 完成提示可读。四位数字落在同一行，持有金标签下方留有空隙 | [0 元](../../local/full-qa/retail-title-save-zero.png) · [6000 元](../../local/full-qa/retail-title-save-6000.png) |
| 冷启动读档 | 两个金额均清晰，空槽显示「无记录」 | [0 元](../../local/full-qa/retail-load-zero-slot.png) · [6000 元](../../local/full-qa/retail-load-6000-slot.png) · [空槽](../../local/full-qa/retail-load-zero-empty.png) |
| 读档确认与回到剧情 | 提示和确认可用，分别读回第 2 天与第 8 天 | [确认](../../local/full-qa/retail-load-6000-confirm.png) · [第 2 天](../../local/full-qa/retail-load-zero-resumed.png) · [第 8 天](../../local/full-qa/retail-load-6000-resumed.png) |

## 四、晨练计分与等级

### 同进程复核

交接用的 `f1-f1-d05-044-new-day.state` 实际显示第 6 天日期牌。读取该晨练前的检查点后，只用游戏按键进入和推进教学，进入 `0x1B40` 后一直在同一进程作答和等待结算。脚本读取该场景的按键扫描与应答序列，实际作答通过 `joypad.set` 完成。

零输入对照同样出现红字，并在 `DISPCNT=0x1B40` 时显示「主人完全不行」。颜色、字母数量和显示模式均无法单独判定得分。正常输入扫描 `0x08014186` 读取按键，在本次场景经 `0x08014238` 将正确数递增到 EWRAM `0x02014733`（场景对象 `+0x4433`）。每组独立从 0 数到 8。参见[零输入结算](evidence/mg-idle-result.png)和[逐键计分日志](evidence/mg-score-d06.log)。

| 等级 | 结果 | 证据 |
| --- | --- | --- |
| Lv 1 | 两组各 8/8，结算显示「好厉害～完美～」和 `LEVEL UP`，随后进入 Lv 2 | [Lv 1 结算](evidence/mg-score-lv01.png) |
| Lv 2 | 两组各 8/8，结算显示「不愧是主人。真是天才。」。确认后正常返回主线 | [Lv 2 结算](evidence/mg-score-lv02.png) · [返回主线](../../local/full-qa/minigame-proof-d06-exit.png) |

### 按日程连续验收

从第 5 天晨练前的日期牌出发，每天完成两级、共四组，照攻略推进当天日程并使用游戏内夜间存档。测试程序在体操正常结束后保存当日的即时检查点，供日程脚本接力。每场体操从自然进入到返回主线均在同一进程内操作。脚本读取题目队列以安排手柄按键，游戏自行执行判定、进阶和保存。

| 日程 | 实测等级 | 结算 |
| --- | --- | --- |
| 第 5 天 | Lv 1、2 | [Lv 1](evidence/mg-journey-lv01.png) · [Lv 2](evidence/mg-journey-lv02.png) |
| 第 6 天 | Lv 3、4 | [Lv 3](evidence/mg-journey-lv03.png) · [Lv 4](evidence/mg-journey-lv04.png) |
| 第 7 天 | Lv 5、6 | [Lv 5](evidence/mg-journey-lv05.png) · [Lv 6](evidence/mg-journey-lv06.png) |
| 第 8 天 | Lv 7、8 | [Lv 7](evidence/mg-journey-lv07.png) · [Lv 8](evidence/mg-journey-lv08.png) |
| 第 9 天 | Lv 9、10 | [Lv 9](evidence/mg-journey-lv09.png) · [Lv 10](evidence/mg-journey-lv10.png) |
| 第 10 天 | Lv 11、12 | [Lv 11](evidence/mg-journey-lv11.png) · [Lv 12](evidence/mg-journey-lv12.png) |
| 第 11 天 | Lv 13、14 | [Lv 13](evidence/mg-journey-lv13.png) · [Lv 14](evidence/mg-journey-lv14.png) |
| 第 12 天 | Lv 15、16 | [Lv 15](evidence/mg-journey-lv15.png) · [Lv 16](evidence/mg-journey-lv16.png) |
| 第 13 天 | Lv 17、18 | [Lv 17](evidence/mg-journey-lv17.png) · [Lv 18](evidence/mg-journey-lv18.png) |
| 第 14 天 | Lv 19、20 | [Lv 19](evidence/mg-journey-lv19.png) · [Lv 20](evidence/mg-journey-lv20.png) |

20 个等级各取得 16/16，共 40 组、320 次命中。第 14 天确认满级结算后已返回主线。参见[日期牌](evidence/mg-journey-day14.png)、[返回主线](evidence/mg-journey-exit.png)和[逐键与跨日衔接日志](evidence/mg-score-journey.log)。

### 重跑晨练计分

在 `gba` 子项目根目录使用隔离的验收配置。第 6 天前置即时存档位于 `local/full-qa/f1-f1-d05-044-new-day.state`。脚本逐键记录帧号、等级、组次和计分，输出默认前缀为 `minigame-proof`。

```powershell
$env:CHOBITS_QA_DIR = (Resolve-Path local/full-qa).Path.Replace([char]92, [char]47)
$lua = (Resolve-Path tools/qa/minigame-score-proof.lua).Path.Replace([char]92, [char]47)
Copy-Item local/build/v094a.gba local/full-qa/minigame-proof.gba
& ./emulator/bizhawk/EmuHawk.exe "--config=$env:CHOBITS_QA_DIR/config.ini" "--lua=$lua" local/full-qa/minigame-proof.gba
```

从第 5 天开始复跑时，将 `CHOBITS_QA_START` 设为 `f1-f1-d04-033-new-day`。每晚保存并到达下一张日期牌后，可传入当天检查点的文件名主干。`CHOBITS_QA_LABEL` 可为各次运行指定日志与截图前缀。[计分脚本](../../tools/qa/minigame-score-proof.lua)

## 五、文本、字模和 ROM 核验

| 检查 | 结果 |
| --- | --- |
| 原文槽与译稿覆盖 | 7,037 个 ID 一一对应。7,036 个有内容，1 个原版空槽保留为空。原文槽的 7,037 个 SHA-256 均与干净 ROM 中的字节匹配 |
| 控制符与附加文本 | 172 条漏掉的姓名占位符等原版控制符已恢复。严格构建检查 `0x01`、`0x02`、`0x09` 的顺序。298 项附加文本逐项核对成品字节 |
| 宽度和字模 | 11,100 行译文通过构建器的 15 字符宽度规则，超宽 0 行。1,835 个字模与构建源逐字节一致，默认姓名使用独立记录 |
| 文本搬迁 | 855 个槽位搬迁，涉及 1,375 个实际引用。逐项核对新旧指针及目标编码字节 |
| 内部标记 | 索引中的四条保留假名是内部标志，偏移为 `0x84538`、`0x84554`、`0x8465C`、`0x8467C` |
| 卡带头与差分 | 卡带头与原版相同。较日版修改 341,637 字节，分布于 16,747 段连续差异，首尾偏移 `0x0010AF4` 和 `0x7418DB`。IPS 共 2,342 条记录 |
| 可复现性 | 两次严格构建的 ROM 和 JSON 报告逐字节一致。将发布 IPS 应用于干净 AOCJ，结果与成品 ROM 逐字节一致 |

文本核验覆盖索引、原文哈希、控制符、字模和写入结果。逐句语义审校和全部路线逐屏排版核验的范围以运行证据为准。参见[构建报告](../../local/full-qa/original-title-a.json)、[历史验收记录](../analysis/acceptance-report.md)和[交接与专项假设](2026-11-28-handover.md)。

## 六、产物与复现

| 产物 | 字节数 | SHA-256 |
| --- | ---: | --- |
| 干净 AOCJ 日版 | 8,388,608 | `443cd8ece2124a9997283d8afb63cbdd95d17914424af65319f4b86e6914591f` |
| [v0.9.4 成品 ROM](../../local/full-qa/chobits-zh-hans.gba) | 8,388,608 | `9d1e89b5a2e035d3ed294d2a63822405d61822de029c182b5f8da2ede9960667` |
| [发布 IPS](../../dist/chobits-gba-zh-hans.ips) | 380,312 | `2776751cf0c445b0f15a6a63149c2dc27f9dfd55409b44fed8e6e8c0648242e9` |

在 `gba` 子项目根目录执行。复核使用 Python 3.14.10 和 Pillow 13.0.0。

```bash
python -B -m tools.rom
python -B -m tools.build --verify-complete --out local/build/verify-a.gba --report local/build/verify-a.json
python -B -m tools.build --verify-complete --out local/build/verify-b.gba --report local/build/verify-b.json
python -B -m tools.ips apply 0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba dist/chobits-gba-zh-hans.ips local/build/verify-ips.gba
```

比较三个 ROM 的 SHA-256，与上表成品值一致即通过。命令写出的 `local/...` 文件都是一次性产物，
2026-11-28 清理后需重跑上面的命令生成；入库证据在 `docs/quality/evidence/`，不受影响。发布目录提供 IPS、校验清单、安装说明和变更记录。参见[校验清单](../../dist/SHA256SUMS)、[安装说明](../../dist/README.md)和[变更记录](../../dist/CHANGELOG.md)。

## 七、覆盖边界

| 项目 | 当前证据 |
| --- | --- |
| 尾声 1–7 | 完成文本构建检查与回顾入口的受控验证，各自的自然触发条件和存档持久化待实测。[分支矩阵](2026-11-28-acceptance-matrix.md) |
| 双机传输 | 免测。验收覆盖成品的通信菜单和提示文字。 |
| 运行环境 | 本次验收环境为 BizHawk 的 mGBA 核心。GBA 真机兼容性免测，其他模拟器无本轮运行记录。 |
| 晨练成绩边界 | 已留零输入失败对照。部分命中、同等级重试和其他体操项目待实测。 |
| 全事件与全收集 | 主线按记录中的攻略路线推进。服装四页用受控存档查看，CG 已测试列表、翻页和详情。各分支全事件、全部 CG 与服装的自然收集待实测。 |
| 全文人工校译与全曲听音 | 有全量文本字节核验、关键画面抽查和声音鉴赏界面实帧。全对白逐句对照和全曲听音待实测。 |

## 八、v0.9.5 CG 详情排版回归

详情改用实色白底，时间和地点的表头与各自的内容左对齐，编号在右列对齐。表格的行列用留白分隔。打开详情、关闭详情、左右翻页及返回附加菜单均在 BizHawk 内复测。

用原通关存档核对了 34 条可打开的详情，包含单行和多行记录。以独立受控存档核对 CG 117 的三位数编号。从相同检查点进入普通看图画面，与 v0.9.4 的截图逐像素一致。[CG 1](evidence/gallery-v095-detail001.png) · [CG 90](evidence/gallery-v095-detail090.png) · [CG 117](evidence/gallery-v095-detail117.png) · [运行日志](evidence/gallery-v095-regression.log)

两次严格构建的 ROM 和报告逐字节一致。成品相对 v0.9.4 改动 22 字节，均位于 CG 详情相关数据与指令。以干净 AOCJ 应用修订 IPS 后，输出与成品 ROM 逐字节一致。[v0.9.5 IPS](../../dist/chobits-gba-zh-hans-v0.9.5.ips) · [校验清单](../../dist/SHA256SUMS)
