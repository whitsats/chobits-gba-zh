# 人形电脑天使心（GBA）简体中文补丁 v0.9.3

《ちょびっツ ～アタシだけのヒト～》（AOCJ / CHOBITS-MMV1）的简体中文 IPS 补丁。

## 内容

| 文件 | 说明 |
|---|---|
| `chobits-gba-zh-hans.ips` | 日版 → 简中的 IPS 补丁（352,018 字节） |
| `SHA256SUMS` | 干净日版、成品 ROM、补丁本身的 SHA-256 |

补丁只改数据区：文本槽位、字模、压缩图形块（标题 logo/版权行、HUD 日/时段牌、地图店招、名字输入 UI、确认按钮、存/读档气泡）、三处新增 UI 文本。不改代码、不加调试入口，文件大小保持 8,388,608 字节。

## 安装

1. 准备干净日版 ROM：
   `0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba`
   SHA-256 必须是 `443cd8ece2124a9997283d8afb63cbdd95d17914424af65319f4b86e6914591f`。
2. 应用补丁（任选其一）：
   - Lunar IPS / Floating IPS（Flips）等常见 IPS 工具；
   - 本仓库自带：`python -B tools/ips.py apply <日版ROM> dist/chobits-gba-zh-hans.ips <输出.gba>`
3. 校验成品：
   SHA-256 应为 `1a1beb39ffde24dcf8186dcf92b167136e10874d05e09f18696aaa533dd001d7`
   （SHA-1 `4e26afd7416e8d24bc7cba4bbc3cc9c93db13bec`）。

## 字体与授权

中文字形由 **缝合像素字体 Fusion Pixel**（`fusion-12px/10px/8px-zh_hans`）生成，正文 12 px、按钮 10 px、
按下态 8 px，版权为 SIL Open Font License 1.1（`tools/fonts/Fusion-Pixel-OFL.txt`）。
日文原版字模与图形素材版权归原著作权人所有，本项目只做汉化替换。

## 从源码重建

```bash
PYTHONPATH=. python -B tools/build.py --out local/build/chobits_zh.gba --report local/build/report.json
```

同输入重复构建逐字节一致（本版已验证两次构建 SHA-1 相同）。

## 已知问题（v0.9.0）

- 存/读档确认气泡已改为「是／否」；按下态为深棕字叠在红色胶囊上，与原作一样下探到胶囊下缘，笔画略细，属观感项。
- 第 2 天午后「行动地图」在本轮验收中无法用任何按键确认（不影响汉化数据，见报告 §6.2）。
- 存档槽里的名字末尾会多出一个 `A` 字形（原因未定位）。
- 存档在本模拟器里「存了能读回」，但冷启动后读档列表显示「无记录」，落盘时机未查明（可能是模拟器回写时机，也可能是剧情节点才落盘），正式游玩前请先在真机/其他模拟器确认存档。
- 提示屏（含「没有提示信息」态）、换装菜单、跳舞小游戏、CG 鉴赏列表：文本已完备（含第 6/7/8 天提示），但本版**没有实机截图证据**，见 `docs/analysis/acceptance-report.md` §7。

## 版权

本补丁不含 ROM 本体，仅以差分形式发布；使用需自备正版卡带转储。
