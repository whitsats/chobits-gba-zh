# 主线小游戏「读屏 → 回放」驱动器

## 一键用法
    python -B tools/qa/mg-run.py <起始state> [轮数]
    python -B tools/qa/mg-run.py s09.state 12

内部调用 `tools/qa/mg-rounds.lua`（plan.txt 驱动）三种模式：
  advance : 按一次 A 推进对白，存 `a.state`
  probe   : 不按键连拍 130 帧（间隔 4 帧）`n001..n130.png`
  replay  : 等 wait 帧后按 seq（字母串）回放，存 `r.png` / `r.state`，
            每次按键后 dump `SRAM 0x00–0x8F`
识别：`tools/qa/mg-scan.py <dir> <前缀>` → `prompt.json`（press/band/seq/conf/templates）

## 实测提示区域
- 行列范围：**y 134–145，x 59–176**；字母宽 12 px，间距 15 px，一轮最多 **8** 个字母。
- 颜色判据用「高饱和」（max−min ≥ 50），不认具体色相：字母在显示期有红/绿两种状态，
  只认绿色会漏读（早期版本读到 5 个，实际 8 个）。

## 图标模板（`tools/qa/mg-templates.json`）
| 模板 | 来源截图 | 位图签名（12×12 二值，节选） |
|---|---|---|
| A | `local/full-qa/mg/p09.png`，x59–71 | `.##########.####....#####...` 顶部收窄、中部横杠 |
| B | `local/full-qa/mg/p09.png`，x89–101 | `.##########.##.......######..` 上下两个碗 |
两模板汉明距离 27（完全相同为 0），像素级不同。自检：用模板判 `mg/t09.png` 得
`BBAABBA`（首字母距离 A=27 / B=0），判 `mg/p09.png`、`mg/p11.png` 得 `AABBA`、`AABBAABB`。

## 判据
- 每轮通过判定：右侧**轮次数字**（x214–238，y24–34）像素哈希变化（`driver.log` 里 `PASS`）。
- 失败自动重试：同一提示按 wait、wait+30、wait+80 三档各试一次，逐次记录。
- 每轮、每次尝试的键序列、wait、面板哈希、SRAM 0x00–0x8F 全 dump 都在 `mg/run.log`、`mg/driver.log`。
