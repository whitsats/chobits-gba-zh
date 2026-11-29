# 人形电脑天使心（GBA）简体中文补丁 v0.9.5（已暂停发布）

> **停发说明（2026-11-29）**：由于剧本译文存在较多错译、上下文错位串行及硬断行问题，`v0.9.5` 已从 GitHub Releases 撤回为草稿并暂停对外分发，待文本重译精校后重新打包发布。

《ちょびっツ ～アタシだけのヒト～》（AOCJ / CHOBITS-MMV1）的简体中文 IPS 补丁（存档保留）。

## 内容

| 文件 | 说明 |
|---|---|
| `chobits-gba-zh-hans-v0.9.5.ips` | 日版 → 简中的 IPS 补丁（380,368 字节） |
| `chobits-gba-zh-hans-v0.9.5.zip` | 汉化包：IPS + 一键工具 + 使用说明（不含 ROM） |
| `chobits-gba-zh-hans-v0.9.4.zip` | v0.9.4 归档 |
| `SHA256SUMS` | 干净日版、成品 ROM、补丁本身的 SHA-256 |

补丁覆盖剧本文本、字模、界面图块和存读档金额行的布局坐标。标题画面沿用日版原始素材。ROM 大小为 8,388,608 字节。

## 安装

1. 准备干净日版 ROM：
   `0623_-_Chobits_-_Atashi_Dake_no_Hito_JP__64Mb.gba`
   SHA-256 必须是 `443cd8ece2124a9997283d8afb63cbdd95d17914424af65319f4b86e6914591f`。
2. 应用补丁（任选其一）：
   - Lunar IPS / Floating IPS（Flips）等常见 IPS 工具；
   - 本仓库自带：`python -B tools/ips.py apply <日版ROM> dist/chobits-gba-zh-hans-v0.9.5.ips <输出.gba>`
3. 校验成品：
   SHA-256 应为 `97b80e8f86b702857e970c18cdb862dbfdfdc274b0818cf151d30e53c5343da9`。

## 汉化包（Release 附件）

`chobits-gba-zh-hans-v0.9.5.zip` 是发给玩家的完整包，**不含 ROM**：

```
chobits-gba-zh-hans-v0.9.5/
  chobits-gba-zh-hans-v0.9.5.ips
  Chobits-GBA-Patcher.exe      把干净日版拖上去即可，先校验原盘再校验成品
  使用说明.txt
  SHA256SUMS
```

打包命令：`python -B tools/package_release.py`（EXE 由 `patcher/patcher.spec` 构建）。

## 成品 ROM（单一文件）

最终交付是一个**已经打好补丁的 ROM**：工作区根目录的 `人形电脑天使心.gba`（8,388,608 字节，
SHA-256 `97b80e8f86b702857e970c18cdb862dbfdfdc274b0818cf151d30e53c5343da9`），可直接在模拟器或烧录卡上运行，
不需要再应用 IPS。`dist/` 里只放差分补丁，是因为 ROM 本体不入库（见文末版权说明）；要从日版自行重建时，按上面的步骤打补丁即可。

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

- BizHawk 实测从新游戏推进至第 14 天结局。尾声 8、9、10、存档后冷启动读回、附加内容和 CG 鉴赏均有运行证据。默认晨练 Lv 1–20 各取得 16/16，并在满级结算后正常返回主线。
- 换装四页、16 件衣服名称及提示两态已核对。尾声 1–7 的自然解锁路线待实测。双机传输和 GBA 真机兼容性免测。
- 存档提示恢复为「唧，记住了。」。`0 元` 和 `6000 元` 已在存档与冷启动读档界面分别核对。

主线验收与 CG 鉴赏详情排版回归见[验收报告](../docs/quality/2026-11-28-acceptance-report.md)。

## 版权

本补丁不含 ROM 本体，仅以差分形式发布；使用需自备正版卡带转储。
