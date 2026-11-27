# 主线小游戏「读屏 → 回放」驱动器

前置：`local/full-qa/f1-f1-d05-044-new-day.state`（f1 第 5 天，new-day），
`tools/qa/minigame-play.lua` 可把它推进到 DISPCNT==0x1b40（Lv 1 小游戏）。

## 一键流程
    python -B tools/qa/mg-run.py <起始state> [轮数] [模板映射]
    python -B tools/qa/mg-run.py s09.state 12 1B,2A

内部三次调用同一份 `tools/qa/mg-rounds.lua`（plan.txt 驱动）：
  advance : 按一次 A 推进对白，存 `a.state`
  probe   : 不按键连拍 50 帧 `n01..n50.png`（间隔 5 帧）
  replay  : 等 wait 帧后按识别出的序列回放，存 `r.png` / `r.state`

识别：`tools/qa/mg-scan.py <dir> <前缀>` —— 在 `<前缀>*.png` 里挑字母最多的一帧，
输出 `prompt.json`（press 帧号、band 行列、step 间距、模板位图签名、序列模板号）。

## 提示区域（实测）
- 行列范围：**y = 134..145，x = 59..176**；字母宽 12 px，间距 15 px，最多 8 个字母。
- 图标模板：A 与 B 两种（形状互异：A 有中横杠+两侧斜边，B 为上下两个碗），
  位图签名（`1/0` 串，12×12）存在 `prompt.json` 的 `templates` 里，可复用比对。
- 颜色判据用「高饱和」而非绿色：字母在显示阶段是红色/绿色交替，
  只认绿色会漏读（早期版本即因此读到 5 个而实际是 8 个）。

## 模板编号 → 按键
`1=B, 2=A`（由 `mg/r.png` 实证：识别 `[1,1,2,2,1,1,2,2]` 对应画面 `BBAABBAA`）。
所以 `mg-run.py` 的默认映射是 `1B,2A`；若改图源需重新校准。

## 判据
`mg-run.py` 取 (226,11)-(234,21) 这个「Lv N」的数字位做哈希，变化即视为升级，
并把当轮 `r.png` 另存为 `level<N>.png`。每轮 SRAM 0x00–0x8F 全 dump 写进 `run.log`。
