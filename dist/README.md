# 人形电脑天使心（GBA）简体中文补丁 v0.9.4

《ちょびっツ ～アタシだけのヒト～》（AOCJ / CHOBITS-MMV1）的简体中文 IPS 补丁。

## 内容

| 文件 | 说明 |
|---|---|
| `chobits-gba-zh-hans.ips` | 日版 → 简中的 IPS 补丁（380,312 字节） |
| `SHA256SUMS` | 干净日版、成品 ROM、补丁本身的 SHA-256 |

补丁覆盖剧本文本、字模、界面图块和存读档金额行的布局坐标。标题画面沿用日版原始素材。ROM 大小为 8,388,608 字节。

## 安装

1. 准备干净日版 ROM：
   `0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba`
   SHA-256 必须是 `443cd8ece2124a9997283d8afb63cbdd95d17914424af65319f4b86e6914591f`。
2. 应用补丁（任选其一）：
   - Lunar IPS / Floating IPS（Flips）等常见 IPS 工具；
   - 本仓库自带：`python -B tools/ips.py apply <日版ROM> dist/chobits-gba-zh-hans.ips <输出.gba>`
3. 校验成品：
   SHA-256 应为 `9d1e89b5a2e035d3ed294d2a63822405d61822de029c182b5f8da2ede9960667`
   （SHA-1 `ace0f36f3d4c57c1b9071ce42b10c47f68a01c9c`）。

## 字体与授权

中文字形由 **缝合像素字体 Fusion Pixel**（`fusion-12px/10px/8px-zh_hans`）生成，正文 12 px、按钮 10 px、
按下态 8 px，版权为 SIL Open Font License 1.1（`tools/fonts/Fusion-Pixel-OFL.txt`）。
日文原版字模与图形素材版权归原著作权人所有，本项目只做汉化替换。

## 从源码重建

```bash
python -B -m tools.build --verify-complete --out local/build/chobits_zh.gba --report local/build/report.json
```

相同输入的两次构建逐字节一致。IPS 应用到干净 AOCJ 日版后，得到相同的成品。

## 验收范围

- BizHawk 实测从新游戏推进至第 14 天结局。尾声 8、9、存档后冷启动读回、附加内容、CG 鉴赏和早操小游戏均有游戏实帧。
- 换装四页、16 件衣服名称及提示两态已核对。真机联机传输和其余结局的自然解锁路线待实测。
- 存档提示恢复为「唧，记住了。」。`0 元` 和 `6000 元` 已在存档与冷启动读档界面分别核对。

详细记录见[验收报告](../docs/analysis/acceptance-report.md#33-攻略路线和界面验收)。

## 版权

本补丁不含 ROM 本体，仅以差分形式发布；使用需自备正版卡带转储。
