# Chobits GBA 汉化与移植

GBA《ちょびっツ ～アタシだけのヒト～》日版的简体中文汉化与移植工作区。

## 基线

| 项 | 实测值 |
| --- | --- |
| ROM | `0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba` |
| 大小 | 8,388,608 字节（8 MiB） |
| SHA-256 | `443cd8ece2124a9997283d8afb63cbdd95d17914424af65319f4b86e6914591f` |
| 卡带头标题 | `CHOBITS-MMV1` |
| 游戏代码 / 厂商 | `AOCJ` / `9N` |
| 区域 / 版本 | 日版（J）/ 0 |

复核：`python -B -m tools.rom`（大小、哈希、卡带头与头校验全部核对）。

## 当前状态

初始化完成：基线校验、Shift-JIS 文本扫描、静态取证记录与实施方案。**当前主线是全量汉化**，移植方案未定、暂缓。文本表与字库尚未逆向，暂无译文与补丁；译文将优先复用父项目已审的 13,011 条 PS2/PC 译稿（含日文原文）。

已定位未压缩的 Shift-JIS 剧本区 `0x4ee00–0x84e72`：10,447 条（≥4 字，194,950 字节），字符串以 NUL 结尾、按 4 字节对齐。`0x4b0000` 之后的大量“字符串”是图形数据误报，见[交接记录](docs/HANDOFF.md)。

## 与父项目的关系

本目录是 `D:\Code\Chobits`（PS2 汉化 + WebGAL 移植）下的独立子项目：

- 自带 git 仓库和 `.freebuff/project-id`，按独立项目开发；
- 父项目 `.gitignore` 已加入 `/gba/`，不纳入父项目的提交或发布；
- 译名以父项目 `../data/glossary.tsv` 为唯一来源（只读引用，不复制），GBA 文本核对后再记录本作差异。

## 目录

```
README.md                  项目说明与基线
docs/HANDOFF.md            当前状态、静态证据与复核命令
docs/plans/                计划总览与两个子项目方案
data/                      译名与译稿（当前仅说明文件）
tools/rom.py               ROM 基线校验
tools/text_scan.py         Shift-JIS 字符串扫描
local/                     本地工作区（已忽略，不入库）
```

## 命令

```bash
python -B -m tools.rom              # 基线校验
python -B -m tools.text_scan        # 扫描文本，输出 local/analysis/sjis-strings.jsonl
```

## 下一步

以[计划总览](docs/plans/README.md)为准，**只推进汉化**：

- [汉化（ROM 补丁）](docs/plans/2026-11-26-localization.md)：文本表与指针逆向 → 字库 → 父项目译稿复用（TM）+ 人工补译 → 构建回归 → 发布。
- [移植](docs/plans/2026-11-26-port.md)：方案未定，暂缓，汉化完成后再立项。
