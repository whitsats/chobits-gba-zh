# 人形电脑天使心（GBA）简体中文汉化（已暂停发布）

> **停发公告（2026-11-29）**：经人工复核剧情译文，发现此前基于 `glm-4-flash` 批量翻译的文本存在较多错译、上下文错位串行及硬断行问题，整体阅读体验不达标。**现已将原 `v0.9.5` Release 撤回为草稿并暂停公开分发**，待全量文本重新翻译与人工精校后再另行发布。

GBA《ちょびっツ ～アタシだけのヒト～》（AOCJ / `CHOBITS-MMV1`）的简体中文汉化工程。
补丁以 IPS 差分发布，**不包含 ROM 本体**；请使用自己合法持有的日版卡带转储。

原作是 CLAMP 的漫画《Chobits》（《周刊 Young Magazine》2000–2002 年连载，全 8 卷 88 话）：
落榜生本须和秀树在垃圾堆里捡到一台只会说「唧」的人型电脑，把她带回家教她认识世界，
也一步步触到「Chobits」的来历。2002 年 Madhouse 制作、浅香守生监督的 26 话动画同步播出；
本作的 GBA 游戏由 Marvelous 于 2002-09-27 发行，是含对话、模仿与心理三条育成线的养成冒险，
汉化覆盖其全部文本、字模与界面图块。

- 项目主页（技术记录与当前状态）：<https://whitsats.github.io/chobits-gba-zh/>
- 发布状态：**暂停发布**（`v0.9.5` 已撤回草稿，等待文本全量返工）
- 同作 PS2 简体中文汉化：<https://whitsats.github.io/chobits-ps2-zh/> · [GitHub](https://github.com/whitsats/chobits-ps2-zh)
- 同作 PS2 → WebGAL / Android 移植：<https://whitsats.github.io/chobits-ps2-port/> · [GitHub](https://github.com/whitsats/chobits-ps2-port)

## 汉化范围

| 项 | 数量 |
| --- | --- |
| 主线与系统文本 | 7,037 条（就地 6,223、迁移 814，溢出 0） |
| 补回的原版控制符 | 172 条 |
| 字模 | 1,833 个（复用原字库记录） |
| 字形来源 | 缝合像素字体 Fusion Pixel，正文 12 px / 按钮 10 px / 按下态 8 px |
| 界面图块 | 标题 logo、版权行、姓名输入、日期与时段牌、地图店招、存读档胶囊、CG 鉴赏详情页 |

验收：BizHawk（mGBA 核心）实测主线至第 14 天结局；晨练 Lv 1–20 每级两组各 16/16；
尾声 8、9、10 自然解锁；尾声 1–7 的自然解锁路线未定位（矩阵 23 pass / 0 fail / 7 未覆盖）。
详见 [验收报告](docs/quality/2026-11-28-acceptance-report.md) 与
[验收矩阵](docs/quality/2026-11-28-acceptance-matrix.md)。

## 停发与本地重建说明

当前公开 Release（`v0.9.5`）已撤回为草稿，不再对外提供汉化包下载，等待译稿全面返工校对。
以下仅保留本地从仓库源码构建与校验的参考命令：

## 构建与验证

```bash
python -B -m tools.build --verify-complete --out local/build/chobits_zh.gba --report local/build/report.json
python -B tools/ips.py apply <干净日版.gba> dist/chobits-gba-zh-hans-v0.9.5.ips <输出.gba>
```

相同输入的两次构建逐字节一致；IPS 打回干净日版后与成品逐字节相同。

| 项 | 值 |
| --- | --- |
| 原盘 | `0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba`，8,388,608 字节 |
| 原盘 SHA-256 | `443cd8ece2124a9997283d8afb63cbdd95d17914424af65319f4b86e6914591f` |
| 成品 SHA-256 | `97b80e8f86b702857e970c18cdb862dbfdfdc274b0818cf151d30e53c5343da9` |
| 补齐 | `python -B -m tools.rom` 核对大小、哈希与卡带头 |

## 目录

```
patcher/                   一键打补丁工具（源码 + PyInstaller spec）
dist/                      补丁、汉化包与校验清单
data/                      译稿、译名与文本索引
tools/                     构建、文本、字库、图形与 IPS 工具
tools/qa/                  BizHawk Lua 验收脚本
docs/                      计划、验收报告、矩阵、交接与技术记录
port/                      Godot 移植试验
local/ emulator/           本地工作区与模拟器（已忽略，不入库）
```

## 文档

- [移交总览](docs/quality/2026-11-28-handover.md)
- [验收矩阵（尾声 × 晨练全等级）](docs/quality/2026-11-28-acceptance-matrix.md)
- [完整验收报告](docs/quality/2026-11-28-acceptance-report.md)
- [变更记录](dist/CHANGELOG.md)
- [早期静态取证与交接](docs/HANDOFF.md)

## 版权

本补丁不含 ROM 本体，仅以差分形式发布；日文原版文本、字模与图形素材版权归原著作权人所有，
本项目只做汉化替换。中文字形由缝合像素字体 Fusion Pixel 生成（SIL Open Font License 1.1，
许可证见 `tools/fonts/Fusion-Pixel-OFL.txt`）。仅供学习交流。
