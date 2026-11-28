# 验收矩阵：自然解锁路线 × 小游戏全等级分支

**日期** 2026-11-28　**对象构建** `local/build/v094a.gba`（v0.9.4 成品 ROM，SHA-256 见 `dist/SHA256SUMS`）
**运行环境** BizHawk（mGBA 核心，`emulator/bizhawk/EmuHawk.exe`）+ 即时存档
**关联** 计划侧 [2026-11-28-port-v2.md §10.10](../plans/2026-11-28-port-v2.md)；历史取证见 [acceptance-report.md §35](../analysis/acceptance-report.md)

> 三态约定：**pass** = 有本轮实跑证据且判据成立；**fail** = 实跑不满足判据（必须在本轮修到 pass 或降级说明）；
> **未覆盖** = 无法在本仓库验证，附阻断原因与依赖。**未覆盖不等于通过，也不从矩阵里删除。**

> 11 月 28 日交接复核已读出游戏的实际计分写入。正文中的现行判据以 §25 为准，§7–§24 保留早期实验。主线、界面和产物见[完整验收报告](2026-11-28-acceptance-report.md)。

---

## 0. 结论摘要

| 验收域 | 格数 | pass | fail | 未覆盖 |
| --- | --- | --- | --- | --- |
| 自然解锁路线（尾声 1–10） | 10 | 3（尾声 8、9、10） | 0 | 7（尾声 1–7） |
| 默认晨练等级（Lv 1–20） | 20 | 20（每级 16/16） | 0 | 0 |
| **合计** | **30** | **23** | **0** | **7** |

默认晨练从第 5 天连续推进至第 14 天，每天完成两个等级。第 14 天确认 Lv 20 结算后回到主线。全路线覆盖还缺尾声 1–7 的自然解锁证据。参见[逐键日志](evidence/mg-score-journey.log)和[Lv 20 结算](evidence/mg-journey-lv20.png)。

---

## 1. 验收依据（来源与可核对性）

| 依据 | 位置 | 用途 |
| --- | --- | --- |
| 攻略路线表（每日地点 + 时段） | `tools/qa/route-policy.lua` 的 `guide` 表（第 2–14 天，每天 3 个时段）；来源为[中文资料集](https://bbs.newwise.com/thread-178-1.html)与 [GameFAQs 流程攻略](https://gamefaqs.gamespot.com/gba/563129-chobits-for-gameboy-advance-atashi-dake-no-hito/faqs/19750)，与 `docs/analysis/acceptance-report.md` §33 引用同源 | 自然解锁路线的行进脚本 |
| 站前最终选择 → 结局 | 实跑：`f1`–`f6` 六条完整 14 天路线（报告 §35.3） | 尾声 8/9/10 的进入条件 |
| 解锁字段 → 可播行 | `light10.log`（`0x30` 单 bit 扫描）、`sweep30.log`（组合自洽）、`probe-end-*.log` | 判据本身（受控写入的正向确认） |
| 小游戏提示判据 | `tools/qa/README-minigame.txt`：字母区 y134–145 / x59–176，宽 12、间距 15、最多 8 个 | Lv 分支的读屏判据 |
| 小游戏通过的判据 | 实际命中指令更新计分字段，随后出现该等级的结果画面。零输入也可出现红字和满条 | 每等级通过或待实测，详见 §25 |

**依据缺口（不填补、只标注）**：攻略原文不在仓库内，仓库里只有被脚本消化过的 `guide` 表；
「哪一天的哪个选项写入哪一位解锁位」没有书面依据，也没有实测映射（见 §3.1）。

---

## 2. 自然解锁路线矩阵

### 2.1 判据

一条路线判 **pass** 需要同时满足：

1. 从 `fresh-file-key1` 存档起步，经第 1–14 天自然游玩到站前终局（不使用诊断入口）；
2. 终局后返回标题，存档字段满足「该尾声对应位被置位」；
3. 章节回顾里对应行可播放（`probe-end-*.log` 的逐行探测）。

字段表（受控写入正向确认，`light10.log` / `sweep30.log`）：

| 尾声 | 字段 | 位 |
| --- | --- | --- |
| 1–8 | `SRAM 0x30` | bit0–bit7 |
| 9–10 | `SRAM 0x3F` | bit0 / bit1 |

### 2.2 矩阵

| # | 尾声 | 自然进入条件 | 状态 | 本轮实测证据 |
| --- | --- | --- | --- | --- |
| 1 | 尾声 1 | 未定位 | 未覆盖 | §7.2：ROM 内 `0x0E000030` 零 literal，写入走 base+偏移；受控写入可点亮（`light10.log ep01`） |
| 2 | 尾声 2 | 未定位 | 未覆盖 | 同上（`light10.log ep02`；ROM 证据 §7.2） |
| 3 | 尾声 3 | 未定位 | 未覆盖 | 同上（`light10.log ep03`；ROM 证据 §7.2） |
| 4 | 尾声 4 | 未定位 | 未覆盖 | 同上（`light10.log ep04`；ROM 证据 §7.2） |
| 5 | 尾声 5 | 未定位 | 未覆盖 | 同上（`light10.log ep05`；ROM 证据 §7.2） |
| 6 | 尾声 6 | 未定位 | 未覆盖 | 同上（`light10.log ep06`；ROM 证据 §7.2） |
| 7 | 尾声 7 | 未定位 | 未覆盖 | 同上（`light10.log ep07`；ROM 证据 §7.2） |
| 8 | 尾声 8 | 站前最终选择「第二项」类分支（`f4` 路线） | **pass** | `evidence/accept-sram.log` 中 `f4 80 70 00`（`0x30` bit7=1）+ `evidence/probe-end-f4.log`：`row 8 left=true`（其余 1–7、9、10 全 false） |
| 9 | 尾声 9 | 站前最终选择「第一项」类分支（`f1`/`f5` 路线） | **pass** | `accept-sram.log` 中 `f1 00 70 01`（`0x3F` bit0=1）+ `evidence/probe-end-f1.log`：`row 9 left=true`（仅序章行 0 同时可播） |
| 10 | 尾声 10 | 站前最终选择「第三项」类分支（`f2`/`f3`/`f6` 路线） | **pass** | `accept-sram.log` 中 `f2 00 28 02`、`f6 00 70 02`（`0x3F` bit1=1）+ `evidence/probe-end-f2.log`：`row 10 left=true` |

本轮新增的实跑证据（4 个通关 title 状态的存档字段断言，一次运行全部读出）：

```
$ ./emulator/bizhawk/EmuHawk.exe --lua="D:/Code/Chobits/gba/tools/qa/accept-sram.lua" local/build/v094a.gba
$ cat docs/quality/evidence/accept-sram.log
f6 00 70 02 ...
f4 80 70 00 ...
f1 00 70 01 ...
f2 00 28 02 ...
```

断言：`f4.0x30 & 0x80`、`f1.0x3F & 0x01`、`f2.0x3F & 0x02`、`f6.0x3F & 0x02` 全部成立 → 尾声 8/9/10 的自然路线在成品构建上可复现。

---

### 2.3 小游戏等级矩阵（Lv 1–20）

现行判据采用实际命中写入和结果画面。字母条满格、序列变化和 `DISPCNT` 均不作为通过依据。等级通过以逐键日志和对应画面为准。

| 等级 | 游戏日期 | 结果 | 结算帧 |
| --- | --- | --- | --- |
| Lv 1 | 第 5 天 | **pass**，两组各 8/8 | [Lv 1](evidence/mg-journey-lv01.png) |
| Lv 2 | 第 5 天 | **pass**，两组各 8/8 | [Lv 2](evidence/mg-journey-lv02.png) |
| Lv 3 | 第 6 天 | **pass**，两组各 8/8 | [Lv 3](evidence/mg-journey-lv03.png) |
| Lv 4 | 第 6 天 | **pass**，两组各 8/8 | [Lv 4](evidence/mg-journey-lv04.png) |
| Lv 5 | 第 7 天 | **pass**，两组各 8/8 | [Lv 5](evidence/mg-journey-lv05.png) |
| Lv 6 | 第 7 天 | **pass**，两组各 8/8 | [Lv 6](evidence/mg-journey-lv06.png) |
| Lv 7 | 第 8 天 | **pass**，两组各 8/8 | [Lv 7](evidence/mg-journey-lv07.png) |
| Lv 8 | 第 8 天 | **pass**，两组各 8/8 | [Lv 8](evidence/mg-journey-lv08.png) |
| Lv 9 | 第 9 天 | **pass**，两组各 8/8 | [Lv 9](evidence/mg-journey-lv09.png) |
| Lv 10 | 第 9 天 | **pass**，两组各 8/8 | [Lv 10](evidence/mg-journey-lv10.png) |
| Lv 11 | 第 10 天 | **pass**，两组各 8/8 | [Lv 11](evidence/mg-journey-lv11.png) |
| Lv 12 | 第 10 天 | **pass**，两组各 8/8 | [Lv 12](evidence/mg-journey-lv12.png) |
| Lv 13 | 第 11 天 | **pass**，两组各 8/8 | [Lv 13](evidence/mg-journey-lv13.png) |
| Lv 14 | 第 11 天 | **pass**，两组各 8/8 | [Lv 14](evidence/mg-journey-lv14.png) |
| Lv 15 | 第 12 天 | **pass**，两组各 8/8 | [Lv 15](evidence/mg-journey-lv15.png) |
| Lv 16 | 第 12 天 | **pass**，两组各 8/8 | [Lv 16](evidence/mg-journey-lv16.png) |
| Lv 17 | 第 13 天 | **pass**，两组各 8/8 | [Lv 17](evidence/mg-journey-lv17.png) |
| Lv 18 | 第 13 天 | **pass**，两组各 8/8 | [Lv 18](evidence/mg-journey-lv18.png) |
| Lv 19 | 第 14 天 | **pass**，两组各 8/8 | [Lv 19](evidence/mg-journey-lv19.png) |
| Lv 20 | 第 14 天 | **pass**，两组各 8/8 | [Lv 20](evidence/mg-journey-lv20.png) |

[逐键计分与跨日衔接日志](evidence/mg-score-journey.log)

## 3. 未覆盖格的阻断原因（可核查，不是"应该能过"）

### 3.1 已实测路线未触发尾声 1–7

| 证据 | 内容 |
| --- | --- |
| `accept-sram.log` 四局 | `0x30` 只有 `f4` 是 `0x80`；其余三局 `0x30` 全为 `00` |
| 报告 §35.16 `day-sram.log` / `d14-sram.log` | 第 1–13 天 `0x30/0x3F` 恒 `00`；结局只写一位 |
| 报告 §35.18 `trace30.log` / `trace30row0.log` | 附加菜单、章节回顾、播放尾声 9、播放序章：`0x30` 全程 `00` |
| 报告 §35.22 | 现有全部自然路径都没有写过 `0x30` bit0–bit6 |

`0x30` bit0–7 可用受控写入点亮对应行。已试路线未定位 bit0–bit6 的自然触发源。本机 BizHawk 已验证 ROM 指令执行回调可用（§25）。尾声存档地址的写入回调在复跑时未触发，字段变化由逐帧读取确认。

满级晨练路线也做了对照。Lv 20 结束时 `0x30=00`、`0x3F=00`，站前走首项后 `0x3F=01`，第 9 行可播放。这条路线中的 `0x30` 一直为 `00`。[满级路线的阶段记录和章节回顾](evidence/mg-journey-ending.log)

西语攻略将尾声 2 与较高的智力属性关联，提供了另一条待验证的路线线索。[Shimura N 的流程攻略](https://gamefaqs.gamespot.com/gba/563129-chobits-for-gameboy-advance-atashi-dake-no-hito/faqs/19831)

### 3.2 晨练计分卡点已解除

以游戏自身的按键读取和计分指令核对实际命中，并用同进程结算画面验证等级。历次颜色和精灵采样保留在 §7–§24，当前判定见 §25。

---

## 4. 本轮修掉的真实缺陷（工具层，不是判据）

| # | 缺陷 | 证据（修复前） | 修复 | 修复后验证 |
| --- | --- | --- | --- | --- |
| D1 | `probe` 不清除上一轮的 `n*.png`，stale 采样被当成这一轮提示 | 历史 `driver.log`：`round3/round4 no stable prompt (max glyphs 0)`，而实际游戏正在显示新题 | `mg-run.py` 新增 `clear_samples()` | 本轮 `accept-sram` 之外的 probe 运行不再读到 0 字母的陈旧采样（`evidence/mg-driver-2026-11-28.log`） |
| D2 | 每轮固定先按一次 A 再 probe：单轮 PASS 后游戏已显示下一题，多按 A = 提交空答案 | 同上 | 改为 **probe 优先**，无提示才 advance | 本轮 round1 直接读到 `BBAABBAA`（8 字母，`stable_at=n01`），不再空转 |
| D3 | 采样窗口 130×6≈780 帧，揭示未完成即判定"稳定" | 报告/README 已记为已知限制；本轮实测 220 采样才出满第 8 个字母 | `TOTAL` 130 → 220 | 本轮 probe 在 `n217`–`n220` 稳定读到 8 字母 |

`mg-rounds.lua` 同步加了 `count` / `dump_iwram` / `dump_vram` 三个可选参数（默认行为不变），
用于本轮的取证与后续定位等级计数器。

> D1–D3 修复了早期采样工具。等级矩阵按 §25 的实际计分和结算取证更新。

---

## 5. 早期探针复跑方式

```bash
# 0) 前置：成品 ROM 与模拟器
ls local/build/v094a.gba emulator/bizhawk/EmuHawk.exe

# 1) 自然解锁：4 个通关状态的存档字段断言（约 40 s）
./emulator/bizhawk/EmuHawk.exe --lua="D:/Code/Chobits/gba/tools/qa/accept-sram.lua" local/build/v094a.gba
cat docs/quality/evidence/accept-sram.log
#   期望：f4 -> 0x30=80；f1 -> 0x3F=01；f2/f6 -> 0x3F=02

# 2) 小游戏读屏→回放（从"上一轮刚回放完"的存档续跑；约 90 s）
python -B tools/qa/mg-run.py r.state 2
tail -4 local/full-qa/mg/driver.log
#   本轮实际结果（见 evidence/mg-driver-2026-11-28.log）：
#     round1 ... FAIL   ← r.state 里残留的是上一轮已揭完的字母条
#     round2 ... PASS   ← 清采样 + probe 优先后，第二次才拿到真正的新提示
#   也就是说：单轮 PASS 可复现，但"起始状态即新提示"这一步仍不稳定 —— 这正是 §3.2 的阻断点

# 3) 尾声 8/9/10 的章节回顾逐行探测（历史脚本，约 60 s/局）
./emulator/bizhawk/EmuHawk.exe --lua="D:/Code/Chobits/gba/tools/qa/probe-end.lua" local/build/v094a.gba
```

存档前置件说明：`r.state`、`f1-title.state` 等位于 `local/full-qa/`（工作区未入库，体积与版权原因），
由 `tools/qa/run-route.lua`（报道见 §35.1）生成；本轮的 `accept-sram.log` 已把它们的关键字段固化进仓库。

---

### 5.1 本地产物现状（2026-11-28 清理后）

`local/` 与 `emulator/` 都被 `.gitignore` 排除，从来不进仓库。收尾时删除了可再生的实验中间物，
入库证据（`docs/quality/evidence/`）不受影响。正文里引用下表路径的旧段落不再能直接打开文件，
但结论所依据的入库日志与截图仍在，按"再生方式"可重建同名产物。

| 路径 | 现状 | 再生方式 |
| --- | --- | --- |
| `local/full-qa/mg/s09.state`（小游戏入口，`DISPCNT=0x1b40`） | **已重新生成**（2026-11-28 校验 `disp=1b40`） | `tools/qa/minigame-play.lua`：从 `f1-f1-d05-044-new-day.state` 纯 A 推至 `0x1b40`，再 `savestate.save` |
| `local/full-qa/mg/live-1b40.state` | 保留 | 同上 |
| `local/full-qa/mg/{r.state, live2-prompt.state, route-x1b40.state, verify-prompt.state}` | 保留 | — |
| `local/full-qa/mg/{n*, w*}.state`、`adv-end.state` | 已删 | `tools/qa/mg-rounds.lua` 的 `mode=probe` 重跑；`adv-end.state` 是早期从标题乱试的中间态，已由 §17 的攻略入口取代 |
| `local/full-qa/mg/*.bin`（`tm-f*`、`iw-*`、`st-*`、`sc-*`、`s2/s6-f*`、`lr-f*`、`r8a-*` / `r8b-*`） | 已删 | 对应轮次脚本重跑（`tilecheck.lua`、`mg-phase.lua`、`mg-8r.lua`）；关键结论已固化在 `evidence/` |
| `local/full-qa/mg/n18.state` | 已删（截图 `n18.png` 与 `local/port/vram.bin`、`pal.bin` 保留） | `tools/qa/mg-rounds.lua` 的 `mode=probe` |
| `local/full-qa/mg/*.lua` 归档探针（`mg-auto-v1.lua`、`watch.lua`、`dump-savebuf.lua`、`tilecheck.lua`、`inputtest*.lua` 等） | 保留 | — |
| `local/build/verify-*.gba`、`local/acceptance-*.gba`、`patched.gba`、`repro.gba`、`local/full-qa/minigame-proof.gba` | 已删（构建/拷贝的一次性产物） | 各章节给出的 `tools.build`、`tools.ips.py apply`、`Copy-Item` 命令会重新生成 |
| `local/analysis/ram_*.txt`（内存全量 dump） | 已删 | 用当时的内存转储脚本重跑；相关结论已写进报告正文 |

---

## 6. 全路线验收状态

| 条件 | 状态 |
| --- | --- |
| 尾声 1–10 自然解锁 | 通过 3/10，还缺尾声 1–7 |
| 默认晨练 Lv 1–20 | 通过 20/20 |
| 通关存档及回顾 | 尾声 8–10 的存档位和可播行一致 |

当前矩阵的专项覆盖为 23/30。发布物及主线结论见[完整验收报告](2026-11-28-acceptance-report.md)。

---

## 7. 第二轮：驱动改写与 ROM 级证据（2026-11-28 追加）

### 7.1 小游戏：能连续跑多少轮，卡在哪一层信号

新增/改写的工具（都已入库）：

| 文件 | 作用 |
| --- | --- |
| `tools/qa/mg-wait.lua` | `mode=wait`：按 **BG3 字母条 tilemap 校验值**连续稳定采样判定"揭示完成"，再截 1 张图 + 存 1 个状态；`mode=burst`：从给定状态按 `seq` 每 8 帧一键回放 |
| `tools/qa/mg-chain.py` | 无人工干预的多轮驱动：wait → OCR → burst → wait → 比对；**PASS 判据 = 回放后出现不同的满 8 字母序列** |
| `tools/qa/mg-run.py` | 修掉 stale 采样、去掉"每轮先按 A"、窗口 130→220（第一轮已做） |

实测到的三个帧级信号（`evidence/mg-wait.log`、`evidence/mg-chain.log`、`evidence/mg-disp.log`）：

| 信号 | 实测 | 依据 |
| --- | --- | --- |
| 状态入口 | `s09.state` 是唯一仍停留在小游戏的存档（`DISPCNT=0x1b40`；2026-11-28 重新生成，见 §5.1）；`n*.state`、`r.state`、`w*.state` 已被后续 probe 覆盖成地图（`0x1f40`） | `mg-disp.log` |
| 揭示耗时 | 从 round 开始约 **720–780 帧**字母条才出满 8 个 | `mg-wait.log` 的 `frames=780` 行 |
| 输入窗口 | 提示出现后约 **780 帧内**必须按完；再等字母条会被清空（同一状态 36 帧时 OCR=8，780 帧时 OCR=0） | `q1` 与 `w1n` 两次抓取对比 |
| 一轮被接受 | 序列 `AABBAABB → BBAABBAA`，`DISPCNT` 保持 `1b40` | `mg-chain.log` run6 round1 PASS |
| 第二轮被拒 | 从下一提示 `BBAABBAA` 回放后 `glyphs=0`（无新提示） | `mg-chain.log` run6 round2 FAIL |

**等级计数器**：在相邻两个提示态（`iw1.bin` 与 `q1.bin`）之间做 IWRAM 全量差分，结果 **0 字节差异**。
说明提示期间没有任何等级相关状态变化——等级只在"等级提升"那一刻写入。
本轮没有跑出等级提升，因此**计数器仍未定位**，也没有可断言的字段。
要拿到它，需要先让"第 2 轮回放被接受"，再对"提升前后"两个状态做差分；顺序不能反。

**为什么第 2 轮被拒**（这是当前唯一挡路的信号，不是"工具不可用"）：
第 1 轮通过后，游戏立刻给出下一题并要求在同一窗口内完成；
而 `mg-chain.py` 为了拿到"下一提示的完整 8 字母"必须先等 720–780 帧揭示，
等揭示完成时输入窗口已所剩无几，回放按键落空。
下一轮应当改成：**不等揭示完成就按已知序列回放**（或读 tilemap 拿到未揭示的完整序列），
把"读屏"从关键路径上移走。

### 7.2 尾声 1–7：ROM 里的 SRAM 写入点（可复核的技术结论）

工具：`tools/rom/disasm_scan.py`（capstone 5.0.7，Thumb 线性反汇编）。
命令：

```bash
python -B tools/rom/disasm_scan.py --rom local/build/v094a.gba \
    --window 0x0E000000 --out docs/quality/evidence/disasm-sram.txt
```

结果（整份 8 MB ROM 扫描，`disasm-sram.txt` 头部记录了 rom/size/capstone 版本）：

| 目标常量 | 命中数 | ROM 偏移（代码地址） |
| --- | --- | --- |
| `0x0E000000`（SRAM 基址） | **9** | `0x08160C18`、`0x085103F6`、`0x08511638`、`0x0851163E`、`0x08512BE8`、`0x085314CE` …（全表见日志） |
| `0x0E000030`（尾声 1–8 位掩码） | **0** | — |
| `0x0E00003F`（尾声 9–10 位掩码） | **0** | — |
| `0x0E000038`（`0x38` 字段） | **0** | — |
| `0x0E00001A` | 1 | `0x080C9E2E` |

配套的运行期证据：在 `f4-title` 状态同时 dump IWRAM（16 KB）、EWRAM（256 KB）与 SRAM，
用 SRAM[0x00–0x3F] 去搜镜像，**两处都是 0 命中**（`savebuf-iw.bin` / `savebuf-ew.bin` / `savebuf-sram.bin`，
脚本 `local/full-qa/mg/dump-savebuf.lua`）。

由此可以给出的确定结论（不是推测）：

1. 存档字段**不是**用「绝对地址 literal + strb」写入的——`0x0E000030/0x3F/0x38` 在 ROM 里没有任何 literal，
   写入只可能走「SRAM 基址 + 计算偏移」或结构体指针，基址引用点就是上表那 9 处。
2. 写路径**不经过 RAM 镜像**（IWRAM/EWRAM 里没有 SRAM 的副本），所以「在 RAM 里找谁写 0x30」这条路不成立，
   必须在代码层从这 9 个基址引用点向上追调用者。
3. 本轮**没有**完成函数边界还原：capstone 线性扫描在数据区会产生噪声（`disasm-sram.txt` 里可见
   `and lr, sb, #0x7d0000` 这类明显跑偏的指令），需要先定位 Thumb 函数入口（`push {…,lr}`）再反汇编。

**所以尾声 1–7 的判定仍然停在「未覆盖」，但阻断点已从「工具不可用」升级为下列具体任务**：
从 `0x08160C18` 等 9 个 SRAM 基址引用点向上追调用者，找出写 `base+0x30` 与 `base+0x3F` 的函数，
再判断其触发事件是否在本版本可自然到达。

### 7.3 复跑（本轮新增命令）

```bash
# 小游戏：无人工干预多轮（从唯一有效的小游戏状态起步）
python -B tools/qa/mg-chain.py s09.state 5
cat local/full-qa/mg/chain.log        # 本轮结果：round1 PASS，round2 glyphs=0
cat local/full-qa/mg/wait.log         # 每轮的帧数与稳定采样数

# 存档字段 / 章节回顾
./emulator/bizhawk/EmuHawk.exe --lua="D:/Code/Chobits/gba/tools/qa/accept-sram.lua" local/build/v094a.gba

# ROM 反汇编扫描
python -B tools/rom/disasm_scan.py --rom local/build/v094a.gba --out /tmp/disasm.txt
```

`local/full-qa/` 前置件的生成方式：`tools/qa/run-route.lua`（14 天路线）与 `tools/qa/route-policy.lua`
（每日地点表）生成 `f*-title.state`；`tools/qa/mg-rounds.lua` 的 `mode=probe` 生成 `n*.state`。
**注意**：`n*.state` 会被后续 probe 覆盖（本轮踩到），需要固定某个状态时请先复制成独立文件名。

---

## 8. 第三轮：小游戏机制的新实测与 ROM 追函数（2026-11-28 追加）

### 8.1 小游戏：提示条其实是「输入回显 + 光标」，不是单纯揭示

本轮把 `b1.state`（第 1 轮被接受之后的状态）用两种方式回放，并抓了结果帧：

| 做法 | 结果帧 | 读到的信息 |
| --- | --- | --- |
| 等 700 帧后按 `BBAABBAA`（8 帧/键） | `u1.png` | 字母条显示 `BBAABBAA`，**最后一个 `A` 是绿色**；右上角显示 `Lv 1`，下面 `00` |
| 按老节奏表（360/408/462/…每格 54 帧）输入 | `r.png`（未生成，schedule 模式未产出截图） | 无效，见下 |

`u1.png` 里同时出现「`Lv 1` + 两位数字 `00`」——这是**等级与连击/得分显示**，
说明「当前等级」在画面上是可直接读的（`Lv 1` 的像素区域在右上角），只是还没有和 WRAM 字段对上。

绿色字符的位置说明提示条有「光标」语义（绿色 = 当前要按的那一格），
这与最早被"证伪"的光标模型一致；本轮没有足够帧数重做时序表，故不作为结论，仅记录。

### 8.2 小游戏：9 个序列变体全部被拒（失败日志保留）

从 `w1n.state`（第 2 题的提示态）出发，试了原序列 `BBAABBAA` 以及 8 个单比特翻转，
**全部以失败收场**（`glyphs=0`，即弹出「主人完全不行 好差劲～」，`w2n.png`）：

```
try0 seq=BBAABBAA -> glyphs=0 next= reject
try1 seq=ABAABBAA -> glyphs=0 next= reject
...
try8 seq=BBAABBAB -> glyphs=0 next= reject
```

（`docs/quality/evidence/mg-search.log`）

结论：`w1n.state` 不是"新题刚开始"的状态，而是**输入窗口已经过去**的状态——
从它出发无论按什么都失败。所以第 2 轮的问题不是"序列读错"，而是"起点太晚"。
这与 §7.1 的窗口测量一致：提示出现后约 780 帧内必须按完。

### 8.3 小游戏：仍卡在哪一层

- 卡点：**第 2 题的序列必须在揭示结束前拿到**。当前链路是「Lua 存状态 → 进程退出 →
  Python 读 PNG → 开新进程回放」，跨进程开销本身就是数百帧，必然错过窗口。
- 需要的改动（下一轮）：把「读序列 + 按键」放进**同一个 Lua 进程**：
  在揭示过程中直接从 BG3 tilemap / OAM 复制字符图块，本地判定 A/B，然后立即按键。
  或者验证提示条在揭示前 tile id 已写入、只是调色板隐藏（本轮没验证完）。
- 实测数值：揭示 ≈720–780 帧；输入窗口 ≈780 帧；跨进程一次往返 ≈ 8–15 s（约 500–900 帧）。
- 本轮**没有**新的等级被记为 pass：Lv 2–20 仍是未覆盖，失败日志 `mg-search.log`、`w2n.png` 已保留。

### 8.4 尾声 1–7：从 SRAM literal 往上追函数（部分完成）

工具 `tools/rom/func_trace.py`：以 literal 地址向前 0x600 找 `push {…, lr}` 作为 Thumb 入口，
再从入口反汇编到 literal 之后 0x80 字节，筛出访问 `[reg,#0x30]/[#0x3f]/[#0x38]` 的指令。

```bash
python -B tools/rom/func_trace.py --rom local/build/v094a.gba \
    --literals 0x08160C18,0x085103F6,0x08511638,0x0851163E,0x08512BE8,0x085314CE \
    --out docs/quality/evidence/disasm-funcs.txt
```

结果（`disasm-funcs.txt`）：

| literal | 找到的函数入口 | 函数体内 `#0x30/#0x3f/#0x38` 命中 |
| --- | --- | --- |
| `0x08160C18` | `0x0816065C`（literal − 0x5BC） | 0 |
| `0x085103F6` | 向前 0x600 内无 `push {…,lr}` | — |
| `0x08511638` / `0x0851163E` | `0x085113CE` | 0 |
| `0x08512BE8` | `0x085127CE` | 1（`0x08512ACA: subs r4, #0x30`，是立即数减法，**不是**存储偏移，属误报） |

也就是说：这 4 个函数里**没有**对 `base+0x30/0x3f/0x38` 的直接存储。有两种可能，
都需要继续才能分辨：

1. 偏移是**运行期计算的**（`add rX, rX, rY` 后再 `strb`），静态常量匹配抓不到；
2. SRAM 写入走的是**拷贝例程**（如 `memcpy(0x0E000000, src, len)`），字段偏移只在源地址里体现。

下一步的具体做法：对这 4 个入口做完整反汇编（含 ARM 段），找出调用 `memcpy` 风格例程的位置，
再回溯源指针；这一步尚未完成，因此尾声 1–7 **仍为未覆盖**，但阻断点已经从
"没有 literal / 工具不可用"细化到"偏移是运行期计算或走拷贝例程"。

### 8.5 本轮新增命令（可逐字复制）

```bash
# 序列搜索（验证 OCR 读到的序列是否被接受）
python -B tools/qa/mg-search.py w1n.state BBAABBAA 1

# 回放 + 验收一次完成
printf 'state=b1.state
mode=burstwait
tag=u1
seq=BBAABBAA
gap=8
prewait=700
maxframes=400
minframes=120
stable=8
' \
  > local/full-qa/mg/plan.txt
./emulator/bizhawk/EmuHawk.exe --lua="D:/Code/Chobits/gba/tools/qa/mg-wait.lua" local/build/v094a.gba

# ROM 追函数
python -B tools/rom/func_trace.py --rom local/build/v094a.gba \
  --literals 0x08160C18,0x085103F6,0x08511638,0x0851163E,0x08512BE8,0x085314CE \
  --out docs/quality/evidence/disasm-funcs.txt
```

`local/full-qa` 前置件的生成：
`tools/qa/run-route.lua` + `tools/qa/route-policy.lua` → `f*-title.state`；
`tools/qa/minigame-play.lua` → 进入小游戏（`DISPCNT=0x1b40`）；
`tools/qa/mg-rounds.lua` 的 `mode=probe` → `n*.state` / `n*.png`。
**注意**：`n*.state` 会被后续 probe 覆盖，需要固定时先另存；`s09.state` 是当前唯一仍停在小游戏的状态（2026-11-28 按 §5.1 重新生成）。

---

## 9. 第四轮：字母不在 tilemap，而在字符块（实测数值）

### 9.1 一次性验证：BG3 tilemap 的 tile id 全程不变

从 `s09.state` 起，在第 20 / 300 / 800 帧分别 dump BG3（map base `0xE000`）与 BG0（`0xF800`）
的字母区（tile 行 15–19、列 5–24），三次结果**逐字节相同**：

```
第 20 帧   BG3 row16: 080 081 082 083 084 085 086 087 088 089 08a 08b 08c 08d 08e 08f 090 091 080 080
第 300 帧  BG3 row16: 080 081 082 083 084 085 086 087 088 089 08a 08b 08c 08d 08e 08f 090 091 080 080
第 800 帧  BG3 row16: 080 081 082 083 084 085 086 087 088 089 08a 08b 08c 08d 08e 08f 090 091 080 080
BG0 三帧: 124 124 …（平坦填充，无字母）
```

（`local/full-qa/mg/tm-f020.txt`、`tm-f0300.txt`、`tm-f0800.txt`，脚本 `local/full-qa/mg/tilecheck.lua`；
这些一次性 dump 已在 2026-11-28 清理，结论不变，重跑方式见 §5.1）

第 800 帧的画面（`tm-f0800.png`）明确显示 `AABBAABB` 八个字母，而同一帧的 tilemap 仍然是
0x080–0x0B5 的连续序列。**结论：字母不通过 tile id 表达**——tilemap 是静态边框，
字母字形被写进这些 tile 的**字符数据**里（BG3 char base = 2 × 0x4000 = `0x8000`，
tile *n* 位于 VRAM `0x8000 + n*32`，4bpp）。

这条推翻了本轮原计划的"揭示前读 tilemap"方案：**tilemap 没有可读的答案**，
要同一进程内读题只能读字符块（或 OAM），并自己把 8 个字形判成 A/B。

### 9.2 对下一步的具体要求（已可直接实现）

1. 在揭示进行到"8 个字位都已写入字符数据"的帧，读 `0x8000` 起的字符块，
   按 tile 序号取出 8 个字形位图；
2. 用两个参考字形（可从一个已知答案的题里取，例如 `s09` 的 `AABBAABB`）做模板匹配，
   得到 A/B 序列；
3. 在同一 Lua 进程里立即按键（每键 8 帧），不落盘、不跨进程；
4. 连续通过 2 轮后，对"提升前/后"两个状态做 IWRAM 差分定位等级字段。

### 9.3 本轮仍未达成的部分（如实记录）

- 本轮**没有**新增任何 pass：Lv 2–20 仍为未覆盖；矩阵总数仍是 4 pass / 26 未覆盖。
- 尾声 1–7：`func_trace.py` 已把 4 个 SRAM literal 追到函数入口
  （`0x0816065C`、`0x085113CE`、`0x085127CE`），函数体内无 `base+0x30/0x3f/0x38`
  的直接存储，只有一处 `subs r4, #0x30` 属于误报；是"运行期计算偏移"还是"走拷贝例程"
  尚未分辨，7 格仍为未覆盖（证据 `evidence/disasm-funcs.txt`）。

### 9.4 追加实测：从 b1.state 直接按 `BBAABBAA` 仍被判失败

| 用例 | 参数 | 结果帧 | 结论 |
| --- | --- | --- | --- |
| `u1` | `b1.state`，等 700 帧后 8 帧/键按 `BBAABBAA`，120 帧后截 | `u1.png`：字母条显示 `BBAABBAA`，**最后一个字符为绿色**；右上 `Lv 1` / `00` | 8 次按键都被接收（有回显），但判定尚未结束 |
| `v1` | 同上，等到 900 帧再截 | `v1.png`：**「主人完全不行 好差劲～」** | 该序列被判定为**错误** |

也就是说：`BBAABBAA` 并不是第 2 题的正确序列——它是我们在 `w1n.state` 上 OCR 读到的内容，
与真实答案不一致（或读的是回显而非题目）。**第 2 题的正确答案目前没有可靠来源**，
必须靠 §9.2 的字符块读题（同一进程内、揭示未完成时读，再立即按键）才能拿到。

这条同时说明：**该等级（Lv 2）没有被"顶替通过"** —— 我们试的是第 2 题本身所在的等级，
失败即失败，未记 pass。

---

## 10. 第五轮：同进程读屏 + 立即按键跑通（连过 3 轮，第 4 轮失败）

### 10.1 机制：读字符块 → 等记忆阶段结束 → 按键

`tools/qa/mg-auto.lua`（新增）在**同一个 Lua 进程**内完成闭环，关键路径不依赖任何 `*.state` 快照
（只在启动时 `savestate.load` 一次进入小游戏）：

1. 用 BG3 tilemap（`0xE000`）+ 字符块（`0x8000`，tile *n* 在 `0x8000+n*32`，4bpp）还原
   `x=59+15i, y=134` 处的 12×12 字形，得到 144 个调色板索引；
2. **归一名次**消除高亮：同一字形在题目态是 4/5、绿色回放在 7/8，按"非零索引排序后的名次"映射，
   两种状态得到同一表示（实测 A 与 B 的掩码距离 27，阈值取 144//4=36）；
3. 与本进程内起始题（已知 `AABBAABB`）pos0/pos2 的两个字形做模板比对，逐位判 A/B；
4. **等题目整条消失**（连续 3 次采样为空 = 记忆阶段结束），再按键；
5. 按键后先等回放清空，再等新题揭示完成（8 位皆可判成 A/B 且稳定 3 次）才算通过。

### 10.2 实测结果（`docs/quality/evidence/mg-auto.log`）

```
round1 guess=AABBAABB (read after 640 frames)  hidden_after=120 ACCEPT next=BBAABBAA
round2 guess=BBAABBAA (read after 640 frames)  hidden_after=220 ACCEPT next=AABBAABB
round3 guess=AABBAABB (read after 40  frames)  hidden_after=80  ACCEPT next=BBAABBAA
round4 guess=BBAABBAA (read after 40  frames)  hidden_after=180 REJECT（无新题）
== mg-auto done passed=3/6
```

- **同一进程内连续通过 3 轮，无人工干预**，每轮日志都带 8 个字位的 `tile` id、144 位原始调色板索引、
  归一化掩码和 A/B 判定（例：`round4 pos0 tile=082 raw=877777778880… -> B (dist=0)`）。
- 第 4 轮失败是**真实的失败**，不是判据放宽：`auto-r4-fail.png` 显示对白「哪也会失望的哦～」，
  右上角仍是 `Lv 1`。
- 第 4 轮的两条实测线索（都指向"这一轮的输入窗口/题目与前三轮不同"）：
  1. 读题只用了 40 帧，说明读到的仍是第 3 轮末尾那条红字题目（`BBAABBAA`），并非新题；
  2. 加了"按键后确认回显"的自适应版本里，pos4/pos5 **三次重按都没有回显**
     （`retry pos4 (attempt 1..3)`），即第 5、6 个键已经不被接收——输入窗口在这一轮更早关闭。

### 10.3 未达成与原因（不放宽）

- **Lv 2–20 仍无 pass**：3 轮连过后画面仍是 `Lv 1`（`auto-r3-accept.png`），
  第 4 轮失败；因此"等级提升前/后 IWRAM 差分"没有触发条件，等级字段仍未定位。
  已保存每轮前后 IWRAM 快照（`local/full-qa/mg/iw-before-r{1..4}.bin`、`iw-after-r{1..3}.bin`；
  这些 dump 已在 2026-11-28 清理，见 §5.1。该轮的"0 字节差分"结论不成立，已由 §25 的实际计分证据取代）。
- 决定性的下一步：第 4 轮必须先拿到"这一轮真正的新题"。做法是把"红字题目出现"与"绿色回放结束"
  两个状态用**调色板区间**严格区分（题目 max index ≤ 6，回放 ≥ 7），读到红字后**再等一次完整隐藏**，
  并把按键时机改为"每次按键后确认回显位置+1"，失败就整轮重来而不是继续按。

---

## 11. 第六轮：红/绿分离与逐键回显的实测（仍未拿到 Lv 2）

### 11.1 本轮改动（`tools/qa/mg-auto.lua`）

1. **红/绿分离**：题目态所有非零调色板索引 ≤ 6，绿色回放/高亮出现 ≥ 7；只有"先空 → 再红字"才算本轮新题；
2. **逐键回显校验**：按一次 → 读回显字位数；无回显才允许重按一次（避免重复字母打乱序列）；
3. **每轮前后 IWRAM dump**，为等级字段差分做准备，并预留 `leveladdr/level` 断言钩子。

### 11.2 盘上快照的 IWRAM 差分结果（0 命中）

对 `iw-before-r{1..4}.bin` 与 `iw-after-r{1..3}.bin` 做逐字节差分：

```
每轮 before→after 都递增的字节：0 个
after-r1 < after-r2 < after-r3 的字节：0 个
```

也就是说：**前 3 轮"通过"没有让 IWRAM 里任何计数器递增**。这与"连过 3 轮画面仍是 `Lv 1`"一致，
说明 Lv 的推进不由这几轮的本地计数驱动（或在 EWRAM/其它结构里），本轮未定位到等级字段。

### 11.3 逐键回显校验被实测证伪

`round1 echo_filled=1,1,2,2,1,1,2,2`、`round2 echo_filled=1,1,2,2,1,1,2,2`
（`docs/quality/evidence/mg-auto2.log`）

回显字位数**不随按键单调增加**，说明字母条不是"逐键回显输入"的输入框——
按位置读回显来校验按键在这版游戏里不成立，只能按"整轮结果"判定。

### 11.4 对齐测量：输入阶段比"题目消失"更晚

| 配置 | 结果 |
| --- | --- |
| 沿用旧流程（每轮重新等题，读题耗时约 640 帧） | 连过 3 轮（§10） |
| 本轮"红字读到即缓存、消失后 60 帧按键" | `round1 ACCEPT`、`round2 hidden_after=60 → REJECT` |
| 本轮同上但 `settle=600` | 同样 `round2 hidden_after=60 → REJECT` |

同一份读到的题目 `BBAABBAA`，在旧流程能过、在新流程过不了，唯一差别是**从"题目消失"到按键之间的实际间隔**：
旧流程约 640 帧（读题期间题目再次出现并稳定），新流程 60–600 帧都不够。
结论：这一版小游戏的输入阶段在题目消失后还要再经历一段（约 600+ 帧），
"消失即按键"太早；而"缓存上一轮末尾读到的题"会与这段延迟错位。

### 11.5 未达成

- **Lv 2 没有拿到**，本格不记 pass；等级字段仍未定位（地址/宽度/前后取值都没有）。
- 下一步唯一稳妥的做法：按键时机不再用固定帧，而是用**画面状态**判定输入阶段开始
  （例如左上进度条/右侧小人立绘的入场动画结束、或 `DISPCNT`/`BG3HOFS` 的相位），
  再配合"读题 → 等相位 → 按"三段状态机；并且每轮结束用 `Lv` 数字图块做交叉校验。

---

## 12. 第七轮：相位实测（按键后的画面状态序列）与仍未达成的 Lv 2

### 12.1 相位探针（`tools/qa/mg-phase.lua` → `evidence/mg-phase.log`）

从 `s09.state` 读到红字题目（第 100 帧）→ 等题目消失（60 帧）→ 按 `AABBAABB`，
之后每 10 帧采样字母条状态（B=空 / R=红字题 / G=绿色）：

```
f=   0 phase=B filled=1 BG3HOFS=0001
f= 460 phase=G filled=8 BG3HOFS=0001     <- 绿色回放，持续约 110 帧
f= 570 phase=B filled=0                  <- 清空，约 370 帧
f= 940 phase=R filled=8                  <- 红字题目，仅约 50 帧
f= 990 phase=B filled=1                  <- 又清空，约 580 帧
f=1570 phase=G filled=8                  <- 再次绿色
f=1790 phase=B filled=1
```

可判定的相位量是**字母条的三种状态及其时长**（B/R/G），`BG3HOFS` 全程为 1，不能作为相位量。
红字题目态只持续约 50 帧，因此"看到红字就按"和"红字消失再按"会落在完全不同的相位上——
这正是 §11.4 里同一序列有时过、有时不过的原因。

### 12.2 两种按键时机的对照（同一 seed，同一序列）

| 按键时机 | 结果（`evidence/mg-auto3.log`） |
| --- | --- |
| 红字题目显示期间立即按（`presswhen=red`，`gap=12`） | `round1 ACCEPT next=BBAABBAA`；`round2 REJECT` |
| 红字消失后按（`settle=60/600`） | `round1 ACCEPT`；`round2 hidden_after=60 → REJECT` |
| 旧流程（每轮重新等题、读题约 640 帧） | 连过 3 轮（§10） |

三者 round1 都能过，round2 只有"读题耗时 640 帧"的旧流程能过。把 12.1 的相位表对照起来，
唯一解释是：**round2 的正确按键相位落在"上一次按对之后约 940–990 帧那段红字题目"里**，
而这段红字只存在 50 帧，靠固定帧数或"消失即按"都容易错过或过早。

### 12.3 未达成（本格不记 pass）

- **Lv 仍为 1，Lv 2 未拿到**；没有截帧能证明等级提升，因此矩阵该格不记 pass。
- 等级字段未定位：本轮仍只拿到 IWRAM 的 0 命中结论，EWRAM 的跨轮差分尚未跑成
  （需要一次多轮连过的运行才能产出 `ew-before/after-r*`）。
- 没有 ROM 级的等级推进规则硬证据，因此也不能把该格判成"阻断"——它只是**未跑到**。

### 12.4 下一轮的唯一确定动作

用 12.1 的相位表把按键挂到"红字题目出现后的第 N 帧"而不是任何固定延迟：
先做一个**相位标定跑**——在 round2 上以 10 帧为步长扫描 N（50 帧窗口内 5 个候选），
记录每个 N 的 ACCEPT/REJECT，得到"round2 的可接受相位窗口"；再把它用到 round3..N。
同时每轮 dump EWRAM(0x02000000,256K)+IWRAM，等级一跳即可差分定位字段。

---

## 13. 第八轮：272KB WRAM 全扫——"连过 3 轮"并没有真的过轮

### 13.1 做法

用 §10 那版确实连过 3 轮的驱动（`local/full-qa/mg/mg-auto-v1.lua`，归档自 59fc04f）
重新跑 6 轮，并在**每轮按键前后**都 dump `IWRAM(0x03000000,16K)` 与 `EWRAM(0x02000000,256K)`：

```
round1 guess=AABBAABB (read after 640 frames) ACCEPT next=BBAABBAA
round2 guess=BBAABBAA (read after 40 frames)  ACCEPT next=AABBAABB
round3 guess=AABBAABB (read after 40 frames)  ACCEPT next=BBAABBAA
round4 guess=BBAABBAA (read after 40 frames)  REJECT（无新题）
== mg-auto done passed=3/6
```

（`evidence/mg-auto-v1.log`，7 个快照：`ew-before-r1..r4`、`ew-after-r1..r3`）

### 13.2 跨轮单调递增扫描：IWRAM 与 EWRAM 都是 0 命中

`tools/qa/mg-diff.py`（新增）对 `after-r1 / after-r2 / after-r3` 三份快照做 1/2/4 字节宽的
"严格递增且步长 < 8" 扫描，结果（`evidence/mg-wram-diff.txt`）：

```
== IWRAM base 0x03000000 size 16384
  width 1: 0 个单调递增字段
  width 2: 0 个单调递增字段
  width 4: 0 个单调递增字段
== EWRAM base 0x02000000 size 262144
  width 1: 0 个单调递增字段
  width 2: 0 个单调递增字段
  width 4: 0 个单调递增字段
```

272KB 里**没有任何一个计数器随这三轮"通过"递增**。这与画面右上角 `Lv 1 / 00` 三轮不变完全一致，
但更重要的推论是：**这三轮根本没有被游戏算作通过**——真正的通过必然会在某处留下计数痕迹。

### 13.3 因此当前阻断点（不是"等级没升"，而是"没真的过轮"）

现有 ACCEPT 判据是"按键后出现一条满 8 位、可判 A/B 且序列不同的红字题"。
实测相位表（§12.1）显示按对之后画面的相位序列是
`B(460) → G(110) → B(370) → R(50) → B(580) → G(220)`——
**红字题目在"未过关"时也会再出现一次**，所以"出现新红字题"无法区分"过关"与"同一题重放"。
这正是 0 命中的原因：判据本身把"题目重播"当成了"过关"。

硬证据链：
1. 3 次被判定为 ACCEPT 的轮次之后，IWRAM+EWRAM 全量无任何单调计数器（0 命中）；
2. 画面 `Lv` 与 `00` 计数三轮不变；
3. 相位表证明红字题会重复出现，因此"新红字题"不是过关信号。

### 13.4 结论（如实）

- **Lv 2 未达成**，矩阵该格不记 pass；没有任何截帧显示 Lv 变化；
- 等级字段未定位——因为从未发生等级提升，也从未发生真实过关，无法给出"提升前/后取值"；
- 真正的下一道门是**找到"过关"的可观测信号**（而不是等级字段）：最可能是左侧那条竖直进度条
  （多段黑块，截图里段数会变）或右上角 `Lv` 旁的两位数字。下一步应先把这两处的字位/段位读数做出来，
  用它当 ACCEPT 判据，再谈连轮与等级。

---

## 14. 第九轮：按键对画面完全没有影响——`s09` 不接受输入

### 14.1 左上进度的图层定位

对 `s09`（小游戏画面）逐层统计 `x=4..44, y=20..120` 的非零像素（`evidence/mg-layers.log`）：

```
BG0 cnt=1f03 map=0f800 chr=00000 lit=500
BG1 cnt=1e06 map=0f000 chr=04000 lit=3641
BG2 cnt=1d05 map=0e800 chr=04000 lit=0
BG3 cnt=1c08 map=0e000 chr=08000 lit=0
OBJ in region: 19
```

左侧竖直进度条在 **BG1**（map `0xF000`、char `0x4000`），不是 BG3。字母条仍在 BG3（`0xE000`/`0x8000`）。

### 14.2 按键后 2800 帧：BG1 进度区与右上角 Lv 框**一个像素都没变**

`tools/qa/mg-signal.lua` / `local/full-qa/mg/watch.lua`：从红字题目态按完 `AABBAABB`，
之后每 40 帧采样（a）BG1 进度区亮像素数 `lit`、（b）右上角 Lv 框（x196..236, y8..40）的像素哈希：

```
t0 frame=100 strip=3072 box=528945e2
pressed
end no-more-changes
```

即：**2800 帧内 `lit` 恒为 3072、`box` 恒为 `528945e2`，没有任何一行变化**。
（`evidence/mg-watch.log`）

### 14.3 在 `s09` 上按任何键都没有反应

`local/full-qa/mg/inputtest.lua`：依次按 Start / A / B / Up / Down / Start，每次 6 帧按住 + 60 帧观察：

```
start   disp=1b40 hash=1946d301
Start   disp=1b40 hash=1946d301
A       disp=1b40 hash=1946d301
B       disp=1b40 hash=1946d301
Up      disp=1b40 hash=1946d301
Down    disp=1b40 hash=1946d301
```

`DISPCNT` 与 BG1 哈希全程不变（`evidence/mg-inputtest.log`）。

### 14.4 因此本轮的确切阻断点

把 14.2 / 14.3 与上一轮的 272KB WRAM 零计数器合起来，唯一自洽的结论是：

**`s09` 这个状态不处于"可交互的小游戏流程"里——它是游戏自己播放的序列展示（demo/演出），
我们的按键既不改画面、也不改内存、更不会产生过关。** 之前所有"连过 N 轮"都是这种自动播放的相位推进。

**注意（未完成的验证）**：14.2/14.3 的画面量只覆盖 BG1（按 4/8 像素采样）与右上角框，
并未覆盖 BG0/BG2/BG3/OBJ 的全帧哈希；因此严格说"输入完全无效"还差一次全帧哈希实验。

### 14.5 下一步（唯一有意义的方向）

1. 先做**全帧哈希**（4 个 BG 全部像素 + OAM 128 项）验证 14.4；
2. 不再从 `s09` 这类演出态起步，改为**从标题/地图用真实按键进入小游戏**，并在进入后用同一全帧哈希
   确认"按键 → 画面变化"，即 `s09` 那样的状态被替换成真正可交互的状态；
3. 只有在可交互状态上，进度条/BG1 段数才可能是单调量，等级字段才可能被差分出来。

---

## 15. 第十轮：全帧哈希（VRAM+PALRAM+OAM）与真实按键进入路径

### 15.1 全帧哈希工具（`tools/qa/mg-vramhash.lua`）

对 `VRAM 96K + PALRAM 1K + OAM 1K` 做 32 位滚动哈希，每步按键 8 帧按住 + 60 帧观察，记录
`DISPCNT` 与三段哈希。两个状态各跑一次（`evidence/mg-vramhash.log`）：

**标题（`local/full-qa/f1-title.state`，DISPCNT=0x1F40）**

```
A      disp=1f40  hash=3949f30e/5f5df1f2/394bc301  changed=false
Start  disp=1f40  hash=3949f30e/5f5df1f2/09ad79ab  changed=true   <- 只有 OAM 变（光标）
Down   disp=1f40  hash=3949f30e/5f5df1f2/09ad79ab  changed=false
A      disp=1740  hash=02b64fd6/0fb1126b/697d61a5  changed=true   <- DISPCNT 变了
```

**小游戏态（`s09`，DISPCNT=0x1B40，PALRAM 恒为 `5cd68e62`）**

```
A      disp=1b40  hash=1951b98e/5cd68e62/4dd14216  changed=true
Start  disp=1b40  hash=372c071d/5cd68e62/6b0b5439  changed=true
Down   disp=1b40  hash=539b84e1/5cd68e62/01381176  changed=true
A      disp=1b40  hash=390118ad/5cd68e62/5824d9c2  changed=true
```

**关键判读**：`s09` 的哈希每步都"变"，但 `DISPCNT` 与 PALRAM 全程不变，变化全部来自
**字母条自身的自动循环**（§12.1 的 B→G→R 相位推进，约 68 帧一档）。所以
**全帧哈希不能用来判定按键是否生效**——只有 `DISPCNT` 与 BG1 进度区（§14）这两个稳定量可以。
用这两个量判定：标题上 `A` 让 `DISPCNT 1F40→1740`（真实交互），`s09` 上五个键零变化（非交互）。

### 15.2 真实按键进入路径：标题 → 名字输入，不是小游戏

`tools/qa/mg-nav.lua` 从标题按真实键序，逐步记录 `DISPCNT`（`evidence/mg-nav.log`）：

```
title disp=1f40
 1 Start disp=1f40
 2 A     disp=1740   <- 进入名字输入
 3 Down  disp=1740
 4 A     disp=1740
 ...（后续 Down/A 全在 1740，无法进入 1b40）
```

按 `A` 进入的是**名字输入界面**（`evidence/mg-nameentry.png`：键盘网格 +「请输入你的名字」），
`DISPCNT=0x1740`。这解释了为什么 `0x1740` 在早期记录里被当作"附录列表"——它其实是名字输入/
文本界面。**小游戏不能从标题直连进入**，必须走剧情。

### 15.3 本轮确定的答案

- **`s09` 不是可交互的小游戏流程**：稳定量（DISPCNT、BG1 进度区）零变化 + 272KB WRAM 零计数器，
  指认它是游戏自播的序列演出；
- **按键本身是有效的**（标题上 `A` 改变 DISPCNT 与 VRAM/PALRAM 哈希），所以问题不在输入通道；
- **卡在"进不到可交互状态"**：从标题按真实键序只能到名字输入（0x1740），
  小游戏入口必须经由剧情推进，本轮未能从标题走到。

### 15.4 下一步

从 `f4-title.state` / `f1-title.state` 开始，用真实按键完成"起名 → 剧情 → 小游戏"的导航，
每步用 `DISPCNT` 作路标（`1f40` 标题 / `1740` 文本或名字输入 / `1f80`? 地图 / `1b40` 小游戏），
沿途用 BG1 稳定量确认可交互；到 `1b40` 且 BG1 稳定量随按键变化时，才算拿到真正可交互的小游戏状态。

---

## 16. 第十一轮：名字输入完成、进入剧情（仍未到 0x1b40）

### 16.1 名字输入的实际键序（从标题起，全程真实按键）

| 步 | 按键 | DISPCNT | 观察 |
| --- | --- | --- | --- |
| 0 | —（`f1-title.state` + 90 帧） | `1F40` | 标题 |
| 1 | `Start` | `1F40` | 只有 OAM 变（光标出现） |
| 2 | `A` | `1740` | 进入名字输入（字符键盘网格） |
| 3 | `Right` `Right` `A` `A` `Down` `A` | `1740` | 顶部名字从 `本须和 秀树` 变成 `本须和 秀树C`（截帧 `mg-nameentry.png` 为初始态） |
| 4 | `Start` `Start` | `1740` | 弹出「这名字可以吗?」+「确认 / 取消」（截帧 `evidence/mg-name-confirm.png`） |
| 5 | **`Left` `A`** | **`1760`** | 光标默认在「取消」，左移一格按 A 才是「确认」→ **离开 0x1740** |

单键探测记录（`evidence/mg-nameconfirm.log`）：

```
Left+A    disp=1740->1760     <- 唯一能离开名字输入界面的组合
Right+A / A+A / Start+A / Down+A / Up+A / B+A  → 全部仍为 1740
```

**教训**：名字输入界面的键盘与光标不在 BG1（BG1 的 name/grid 哈希全程不变，§15 的稳定量在这里失效），
所以这一步只能靠 `DISPCNT` + 截帧判定；BG1 稳定量只适用于小游戏画面。

### 16.2 剧情推进与到达的最远状态

从 `ne3-hit.state`（0x1760）连按 `A` 120 次，逐步记录 `DISPCNT`（`evidence/mg-advance.log`）：

```
23 A disp=7760 (was 1760)
24 A disp=1740 (was 7760)
52 A disp=7760 (was 1740)
70 A disp=1760 (was 1740)
78 A disp=1340 (was 1760)
79 A disp=1760 (was 1340)
...
```

截帧证明已经**真正进入剧情**：

- `evidence/mg-day1-title.png`：黄色棋盘的「1 日目 朝」+ `Chobits` 标题卡；
- `evidence/mg-story-dialogue.png`：「这有什么不一样的？」+ 角色立绘 + 对话框。

即：`0x7760` = 对话/立绘，`0x1340` = 日次/标题卡过渡，`0x1740/0x1760` = 名字输入与文本。

### 16.3 本轮卡点（新的、可定位的）

- **名字输入已完成**，`0x1740` 是被 `Left+A`（选中「确认」）正常离开的；
- **进入路径走到的最远 DISPCNT 为 `0x7760`（对话）与 `0x1340`（日次卡）**，
  已经进入「1 日目 朝」的剧情，但**尚未到达 `0x1b40` 的小游戏**；
- 剧情推进是"按键 → 对话框 → 日次卡"的循环，需要按剧情文本继续推进（可能有选项分支），
  本轮 120 次 A 内没有走到小游戏。

### 16.4 下一步

从 `local/full-qa/mg/adv-end.state`（`0x1740`，对话中；该存档已在 2026-11-28 清理，见 §5.1；
本轮方向已被 §17 的攻略入口取代）继续，用 `A` 推进并在出现**选项**时按方向键选择；
把 `DISPCNT` 序列（`7760` 对话 / `1340` 日次卡 / `1740`·`1760` 文本 / `1B40` 小游戏）
写成状态机，直到进入 `1B40`；到达后立刻用 §15 的两条稳定量（`DISPCNT` + BG1 进度区）
验证"按键是否生效"，再做过关信号与等级字段。

---

## 17. 第十二轮：改走仓库里既有的攻略路线（22 次 A 到 0x1B40）

### 17.1 纠正：入口不是"标题起手"，而是既有 `route-policy.lua` 的早晨体操

前几轮我从标题开始乱试键序，方向错了。仓库里早就有攻略实现：
`tools/qa/route-policy.lua`（逐日地图路线 + 早晨提示 + `exercise_on` → `play_aerobic`），
`tools/qa/minigame-play.lua` 里写明了入口：从 **`f1-f1-d05-044-new-day.state`** 纯 A 推进，
DISPCNT 变成 `0x1b40` 就是小游戏。本轮照此执行：

```
== live start disp=1340                       (d05 new-day 状态)
after 22 A presses disp=1b40                  (进入小游戏)
```

（`tools/qa/mg-live.lua`，`evidence/mg-live-entry.log`）**22 次 A、约 2 分钟**就到，
比从标题逆向快了两个数量级。

### 17.2 0x1B40 一进来是教学对白，不是可玩画面

`evidence/mg-live-1b40-entry.png`：「起床体操 开始吧」；
继续按 A（`evidence/mg-live-1b40-dialogue.png`）：「记住丝茉茉的动作 然后照着」。

因此本轮在 0x1B40 上做的"按键零变化"检验（BG1 `lit=3072`、Lv 框 `528945e2` 600 帧不变，
A/B/Start 均无变化，见 `evidence/mg-live-entry.log`）**是在教学对白期间测的**，
不能用来判定"小游戏不可交互"——这也是之前对 `s09` 得出"不可交互"结论时需要重新校准的地方。

### 17.3 对白阶段读到的"字母数"是噪声

`local/full-qa/mg/live2.lua` 在 0x1B40 连按 A 并统计字母条字位数，得到
`4,6,3,3,2,2,4,5,7,1,1,2,1,3,5,6,8` 的抖动（`evidence/mg-live-dialogue.log`）——
这是**对话框文字落进了 y=134–145 的采样带**，不是提示条。
所以字母条判据必须在"对白结束、提示条真正出现"之后才可使用。

### 17.4 下一步

从 `local/full-qa/mg/live-1b40.state` 继续按 A 直到教学对白结束（判据：y=134–145 区域出现
**稳定的 8 字位、且为红/绿两态之一**，而不是文字抖动）；那之后才是真正的输入窗口，
届时再做"按键 → 画面/内存变化"的交互性检验，然后才是过关信号与等级字段。

---

## 18. 第十三轮：读屏修正（BG3 漏加 HOFS/VOFS），丝茉茉指令终于能读对

### 18.1 我先前错在哪

1. **把 A 当"推进对话"乱按**：体操里 A 就是输入键之一，连按 A 等于在瞎答，所以永远出不来可读的指令条。
2. **读屏漏了滚动**：`glyph()` 只用了 tilemap 坐标，没有加 `BG3HOFS(0x04000024)/BG3VOFS(0x04000026)`，
   取到的像素整体错位，于是 8 个字位全部判成 `?`——这就是"按攻略读不到"的直接原因。

### 18.2 修正后（`tools/qa/mg-verify2.lua`）

按攻略顺序执行：`f1-f1-d05-044-new-day.state` → 22 次 A 到 `0x1B40` → 6 次 A 跳过教学对白 →
**只读不按**，等丝茉茉把指令条显示满 8 位 → 读出序列 → 等它清空 → 按同一序列。

实测（`evidence/mg-verify2.log`）：

```
dialogue skipped, bar=AABBA...
round1 instruction=AABBAABB (waited 120 frames) lvhash=553bf809
round2 instruction=BBAABBAA (waited 330 frames)
round3 instruction=AABBAABB (waited 240 frames)
rounds=3 final lvhash=553bf809
```

读屏在真实体操画面上**连续三轮读对**（截帧 `evidence/mg-instruction-aabbaabb.png`：
绿色指令条 `AABBAABB`），这就是之前几轮一直没做到的。

### 18.3 仍未成立的部分（本轮实测）

- **输入窗口判定不可靠**：round1/round3 的"等清空"等满 1200 帧超时（round2 只用 210 帧），
  说明清空并不等于输入开始；在超时的情况下按下的是"还没到你的回合"。
- **0 字节内存差分**：跳过教学后与跑完三轮后的
  `IWRAM(0x03000000,16K)` 与 `EWRAM(0x02000000,256K)` 全量比对 **0 字节不同**
  （`local/full-qa/mg/st-iw0.bin` vs `st-iw1.bin`；两份 dump 已在 2026-11-28 清理，见 §5.1），说明这三轮没有被计分。
- `lvhash` 恒为 `553bf809`（右上 Lv 框，BG1 区域）。

结论：**读屏这关过了，按键相位这关还没过**。下一步只做一件事：把"输入窗口"的判据从
"指令条清空"换成可观测信号——在指令条清空后按一次 A/B，观察是否立刻出现"判定反馈"
（字符变红/闪烁，或进度条变化），用一个探测按键把窗口边界量出来，再按整串。

---

## 19. 第十四轮：输入窗口已量出（按键→指令条立刻回显），但计分仍未发生

### 19.1 这轮做对的部分

改成"闭环探测"：读取完整指令串后等条清空，**按第一个正确键并立刻回读**，
条上马上出现该键 → 这就是窗口打开的直接观测信号（不再靠拉长超时猜）。
随后按位闭环作答——第 i 位仍空白就再按一次该位正确键：

| 轮次 | 指令 | 窗口 | 作答后条面 |
|---|---|---|---|
| 1 | AABBAABB | probe 1 即开（回显 A） | `B.......` |
| 2 | BBAABBAA | probe 1 即开（回显 B） | **`BBAABBAA`（8/8 全回显）** |
| 3 | BBAABBAA | probe 1 即开 | `?.......` |

按键间隔也从 6 帧放宽到 22 帧后，回显从 3/8 提到 **7–8/8**（`evidence/mg-score.log`）。
所以"按键能不能被吃进去"这一步**已经解决**。

### 19.2 但计分没有发生（这是本轮的硬结论）

- 第 2 轮**八位全部回显正确**，`lvhash` 仍是 `553bf809`，左侧进度区 `strip` 恒为 `2977`。
- 跑完三轮后与开始时的 `IWRAM(16K)`、`EWRAM(256K)` 全量比对：**0 字节不同**
  （`local/full-qa/mg/sc-iw0.bin` vs `sc-iw1.bin`、`sc-ew0.bin` vs `sc-ew1.bin`；这些 dump 已在 2026-11-28 清理，见 §5.1）。
- 因此：**指令条是"显示/回显面"，不是判定面**。八位全对却没有分数、没有回合计数、
  没有任何内存改动，说明判定不在"条上出现 8 个字母"这件事上。

### 19.3 已排除的可能原因

1. ~~按键没吃到~~：八位全回显，排除。
2. ~~读屏错位~~：加了 HOFS/VOFS 后指令串连续多轮读对，排除。
3. ~~窗口没开就按~~：probe 1 立刻回显，说明按下去就在窗口内，排除。
4. ~~条清空=回合开始~~：这条假设本轮被推翻——清空后按键只是回显，不产生判定。

### 19.4 现在最可疑的方向（下一轮只验这一条）

攻略原文是"跟着**节奏**模仿"。最可能的是：**要在丝茉茉演示每一位的同一拍上按下**，
即输入必须与演示同步（节奏判定），而不是演示结束后再补一串。
下一步用逐帧观测验证：读满 8 位后**不等待清空**，直接按 15 帧一个的节拍，
按第 1 位时立刻看条面/进度条是否有"判定反馈"（颜色变化、进度条指针移动），
并用 `mg-diff.py` 对**单拍前后**做差分（而不是整轮前后），把计分的那一帧钉出来。

### 19.5 本轮状态

- 体操等级分支：**仍未成立**，等级仍为 Lv 1（`lvhash=553bf809`），无计分回合。
- 未发版，矩阵该格保持"未成立"。

---

## 20. 第十五轮：判定面找到了（逐格绿/红），拍长约 28 帧，但等级仍未升

### 20.0 先纠正一个会让前面结论失效的 bug

`§18/§19` 里"跑完整轮 IWRAM+EWRAM 全量差分 0 字节"的结论**作废**：
那些 dump 文件**全是 0**（`p0-vram.bin`/`sc-iw0.bin` 的 nonzero 计数为 0）。
原因是 BizHawk 的 `IWRAM`/`EWRAM`/`VRAM`/`PALRAM`/`OAM` 域接受**偏移**而不是绝对地址，
我却传了 `0x03000000` 这类绝对地址，越界后全部读成 0。
改用偏移后内存 dump 正常（`sc-iw0.bin` nonzero=5746，`sc-ew0.bin` nonzero=104789）。

### 20.1 判定面：条上每个字母的颜色

`evidence/mg-round-6green.png`（`local/full-qa/mg/pf-r1.png`）里八格分别是
**绿 / 红 / 红 / 绿 / 绿 / 绿 / 绿 / 绿**——绿=这一拍对，红=这一拍错。
这是本作真正的计分反馈，之前十几轮一直没看到，是因为**按错拍**：字母对、时机不对时全是红。

对照实验（`evidence/mg-color-sweep.log`）：同一段指令 `AABBAABB`，只改按键间隔：

| 间隔(帧) | 绿格数 |
|---|---|
| 12 | 3 |
| 18 | 0 |
| 20 | 5 |
| 22 | 1 |
| 24 | 6 |
| 26 | 0 |
| 28 | **7** |
| 30 | 0 |
| 36/48 | 0 |

→ 拍长约 **28 帧**，这是纯时序判定，与字母内容无关（字母每轮都读对）。

### 20.2 HUD 计数是精灵，不是 BG

`evidence/mg-hud.log` 证明 Lv 框区域在四层 BG 上哈希**恒定**；`evidence/mg-obj.log`
在 OAM 里找到了它：`(215,22,t=700)` 恒定 + `(226,22,t=684/686/688/690/692)` 递增——
即数字精灵，一档 2 个 tile，08→07→06…，**每轮 8 拍**，打完显示 `00`（见 `pf-r1.png` 右上）。

### 20.3 仍未升到 Lv 2

- 最好成绩 7/8 绿（gap=28），6/8 绿（gap=28 + 首键延迟 28 帧），等级仍是 `Lv 1`。
- 失败轮次（0 绿）的共同特征：开始时按得太早，条上只显示了 6 格（`AABBAA..`）——
  说明那一轮我们**在演示还没放完时就按了**，"等条清空"并不能可靠区分演示/输入两个阶段。
- 左侧分段条其实**在动**（`mg-round-6green.png` 底部出现黄色高亮段），但 `strip()`
  用"亮像素总数"统计恒为 2977，是个坏指标，需要换成"高亮段位置"。
- 有效内存差分（pf-iw0 vs pf-iw1）：IWRAM 只有 1 字节 `0x03000558` 63→62，
  EWRAM 数千字节（画面缓冲）。**没有任何可归因为"得分/等级"的字段**。

### 20.4 下一步唯一待解

需要一个**阶段判别器**（演示期 vs 输入期），而不是"条是否清空"：
候选是 `(215,22)` 与 `(226,22)` 两枚数字精灵在演示期不出现、输入期才出现（`mg-obj.log` 里
它们到 f≈340 才出现）。用这个信号开拍，再用 28 帧节拍打满 8 格绿，才谈得上得分与升级。

### 20.5 状态

- 体操等级分支：**未成立**（Lv 1 未变），未发版。
- 本轮新增可用资产：拍长 28 帧、逐格绿/红判定面、HUD 数字精灵地址、内存 dump 修正。

---

## 21. 第十六轮：OAM 开拍信号成立（帧号实测），30 帧网格 7/8 绿；并抓到一个假阳性

> 保留 §18/§19 的作废声明：`IWRAM/EWRAM/VRAM/PALRAM/OAM` 域必须传**偏移**，传绝对地址会整段读 0。

### 21.1 阶段判别器：OAM 计数精灵出现 = 输入期开始（帧号实测）

`evidence/mg-reveal.log` 逐帧记录（`local/full-qa/mg/reveal.log`）：

```
r1 f=770 bar=AABBA... ctr=-1,-1      ← 演示第1格
r1 f=785 bar=AABBAA.. ctr=-1,-1
r1 f=837 bar=AABBAAB. ctr=-1,-1
r1 f=889 bar=AABBAABB ctr=-1,-1      ← 演示满 8 格，计数精灵仍不存在
r1 counter sprites appear f=1094 ctr=700,684 bar=??......
r1 f=1146 bar=........ ctr=700,684   ← 条清空
r2 reveal 1710,1740,1792,1844,1896,1948,2000 → sprites appear f=2205 → clear f=2257
```

结论：
- 演示期 `(215,22)`/`(226,22)` **恒为 -1**（不存在），输入期才出现 `(700,684)` → 这就是可靠的
  **阶段判别器**，比"条是否清空"稳（清空发生在精灵出现后 ~50 帧）。
- 演示每格间隔约 **52 帧**（770→785→837→889），但按 52 帧网格作答测试为 **0 绿**
  （`cfg sp=52 dl=0 SENT=AABBAABB (8 keys) → colors=RRR.....`），所以 52 是**演示**节奏，不是作答窗口。

### 21.2 目前最好的一轮：30 帧网格 7/8 绿

`cfg sp=30 dl=0 OPEN_at_f=1146(+256) ctr=700,684 → RESULT colors=RGGGGGGG greens=7`（`evidence/mg-sync.log`，
帧 `sy-sp30-dl0.png` = `evidence/mg-7green-frame.png`）。同批 sp=30/dl=15 → GGGRRGGG(6)，
sp=32/dl=15 → 5，sp=34/dl=15 → 5，sp=29/sp=50/52 → 0。**30 帧是目前唯一稳定出绿格的网格。**

### 21.3 抓到一个假阳性（必须记下来，避免以后再被骗）

`evidence/mg-reveal.log` 里 r1 曾打出 `colors=GGGGGGGG greens=8`——**这是假的**。
那一轮的 `seq` 取到空串，`press(c,...)` 实际**一个键都没按**（日志里 `press=` 为空）；
八格全绿是**演示画面重新显示**，不是判定。为此在 `tools/qa/mg-sync.lua` 里加了
`SENT=… (N keys)` 日志行强制暴露"到底按了几个键"，后续所有轮次都带这条。

### 21.4 内存：仍然没有可分数字段

- 有效偏移全量差分（`sy-iw0/1.bin`、`pf-iw0/1.bin`）：IWRAM 仅 `0x03000558` 63→62，
  EWRAM 数千字节全部落在画面缓冲区。**没有得分/等级字段可归因**。
- 等级签名改为只取 `y<20`（避开计数精灵）后恒为 `00036c5f`，即 `Lv 1` 未变。

### 21.5 状态

- 体操等级分支：**仍未成立**——没有一轮"8/8 绿且被判定"的回合，等级仍 Lv 1，未发版。
- 可复用资产：OAM 开拍信号（帧号）、演示 52 帧节奏、作答 30 帧网格出 7 绿、`SENT` 防假阳性日志。
- 下一步：在 30 帧网格上做 dl 微扫（0–10），并**每次用 `SENT` 行确认按了 8 个键**，
  再判定第 1 格为何恒红。

---

## 22. 第十七轮：颜色条不是判定面（实验证伪），但找到每回合递减的真实状态字段

> 保留 §18/§19 作废声明（域必须传偏移）。

### 22.1 相位标定结果（单键法，`evidence/mg-phase-offsets.log`）

间隔固定、只按第 1 格字母，偏移 d 相对"计数精灵出现"：

| d | SENT | slot1 颜色 | 结果帧计数精灵 |
|---|---|---|---|
| 0 | A | G | GONE |
| 6 | A | G | PRESENT |
| 12 | A | **R** | GONE |
| 18 | B | G | GONE |
| 24 | B | G | PRESENT |
| 30 | B | **R** | GONE |

→ **不构成"绿灯区间"**：颜色与 d 无单调关系，且多档结果帧精灵已消失。
说明"计数精灵出现"这个锚点本身漂移（open 时 ctr 实测有 684/698/700 三种），
单键法在这套锚点上无法给出可信相位。**相位调参这条路到此为止，换手段。**

### 22.2 决定性观测：满 8 格的条可以在"零输入"下出现（`evidence/mg-settle.log`）

一轮按满 8 键（`SENT=AABBAABB (8 keys) end_f=1386`）后继续观察 1500 帧，
之后**再没按过任何键**，但条两次自行长满：

```
obs f=1656 bar=B....... col=R.......  ctr=-1,-1
obs f=2016 bar=BBAABBAA col=RRRRRRRR ctr=-1,-1     ← 全红，零输入
obs f=2286 bar=B....... col=G.......  ctr=700,-1
obs f=2646 bar=BBAABBAA col=GGGGGGGG ctr=700,700   ← 全绿，零输入
```

**结论：颜色不是"对/错"判定，而是显示阶段**——
绿色满条（计数精灵在场）＝丝茉茉演示；红色满条（计数精灵 **不在**）＝轮到你。
§20/§21 把"绿=对、红=错"当作判定面的结论**作废**：全绿/全红都能零输入出现。
因此 `colors=8 绿` 永远不能单独作为"满绿判定"的证据（即便 SENT=8 也可能只是演示重放）。

### 22.3 找到每回合递减的真实状态字段

`tools/qa/mg-settle.lua` 连续两轮，每轮窗口与结束时读 `IWRAM`：

```
r1 window f=1146 seq=AABBAABB b557=2 b558=63
r1 after  f=1546 bar=AABBAABB greens=7 ctr=700,700 b557=2 b558=63
r2 window f=2258 seq=BBAABBAA b557=2 b558=62
r2 after  f=2658 bar=BBAABBAA greens=7 ctr=700,700 b557=2 b558=62
```

- **`0x03000558` 每回合 −1（63 → 62）**，与我们的输入无关，是这个场景里唯一稳定变化的
  状态字节；跨脚本重跑也是 63→62，可复现。
- `IWRAM` 全量差分仍只有 `0x03000557/0x03000558`（`st2-iw0.bin` vs `st2-iw1.bin`：1 字节）；
  `VRAM` 768 字节、`OAM` 290 字节、`EWRAM` 3306 字节全部是画面/精灵（`st2-*0/1.bin`）。
- `Lv 1` 签名 `00036c5f` 在 2886 帧内**从未变化**。

### 22.4 目前能下的判断

- **颜色条 = 阶段指示（绿=演示 / 红=你的回合），不是判定面**——已用零输入观测证伪。
- 真正的计分触发点还没被我们的输入命中：两轮都是"按完 8 键后条被红色满条覆盖"，
  即**我们一直在绿（演示）阶段作答，红色（你的回合）阶段从未按下任何键**。
- `0x03000558` 每回合递减，是目前唯一可归因于"跑了一回合"的字段，但它不是分数/等级。

### 22.5 下一步（唯一方向，已排除参数微调）

红色阶段出现时（`ctr=(700,-1)` 或 `-1,-1` 且条面为红字母）**逐字母跟随**：
红色字母一个一个出现，读到哪个就按哪个，按完再读下一个。这才是"照抄丝茉茉输出"，
而且落在真正的回合窗口里；跑通后再看 `0x03000558`、`Lv` 签名与全域 diff 是否跟着动。

### 22.6 状态

- 体操等级分支：**未成立**（Lv 1 未变、无被判定的回合），未发版。
- 本轮作废结论：§20/§21 的"绿=对/红=错 判定面"。
- 新增可归因字段：`IWRAM 0x03000558`，每回合 −1（63→62→…）。

---

## 23. 第十八轮：八键全部落在红窗口内（有帧号证据），并用三组对照定位了真正的提交点

> 保留 §18/§19 的作废声明。

### 23.1 合规的一轮：8 键全在红窗口（计数精灵缺席）

`evidence/mg-red-window.log`（`tools/qa/mg-red.lua`）逐键记录帧号与精灵在场状态：

```
base f=770 b558=63 lvsig=00036c5f ctr=false
press slot1 f=770 letter=A ctr_present=false
press slot2 f=774 letter=A ctr_present=false
press slot3 f=778 letter=B ctr_present=false
press slot4 f=782 letter=B ctr_present=false
press slot5 f=786 letter=A ctr_present=false
press slot6 f=790 letter=A ctr_present=false
press slot7 f=838 letter=B ctr_present=false
press slot8 f=890 letter=B ctr_present=false
all 8 pressed at f=894
SENT=AABBAABB (8 keys) invalid=false end_f=894
```

`SENT=… (8 keys)`、每键帧号、每键 `ctr_present=false` 三项齐全，`invalid=false`。
截帧 `evidence/mg-red-8keys.png`（f=894）。

**但状态零变化**：`b558` 仍是 63，`lvsig` 仍是 `00036c5f`。
域偏移全量差分（`rd2-iw0/1.bin` 等）：IWRAM 1 字节（`0x558`，且是下一节证明的
"回合循环计数"，不是本轮按键造成）、VRAM 1119、OAM 263、EWRAM 3081、PALRAM 0 —— 全是画面。

### 23.2 对照组 1：八格之后再加提交键 → 毫无反应

```
after8           f=894  b558=63 lvsig=00036c5f ctr=false
after_extraA     f=957  b558=63 lvsig=00036c5f ctr=false
after_extraStart f=1020 b558=63 lvsig=00036c5f ctr=false
```

再按一次 A、再按 Start，画面/状态一字不动（`evidence/mg-red-submit-probe.png`）。
→ **不存在"八格之后的确认键"**，这条假设排除。

### 23.3 对照组 2：整轮不按（超时）→ 反而出现了那个递减

```
wait f=1560 b558=63 ctr=true
wait f=1600 b558=62 ctr=true     ← 递减发生在这里
```

不按任何键，`b558` 一样从 63 掉到 62。再结合 §22 的两轮数据（每轮 −1），
**`IWRAM 0x03000558` 是回合循环计数，与输入内容无关**，因此在 §22.3 里把它当成
"跑了回合的证据"只能说"跑了一回合"，不能当分数。

### 23.4 本轮的硬结论（提交/计分触发点）

1. 红窗口内按满 8 个正确字母，**没有任何状态变化**，也没有结算画面
   （`evidence/mg-red-8keys.png` / `mg-red-timeout.png` 对比：两者画面同构）。
2. 没有额外提交键（A/Start 无效，f=957/1020）。
3. 整轮不按与按满 8 格，回合循环走向完全一致，`b558` 都 −1。
4. 由此：**这个场景状态（`0x1B40` 教学后首回合）不会因为输入而产生分数/等级变化**，
   等级 `00036c5f` 全程未动。按键确实进了红窗口，但游戏没有把它记到任何 RAM 字段里。

### 23.5 还没排查的一条（下轮唯一方向）

分数/等级若存在，最可能在**回合结束整段结束**（8 格全过完 → 结算 → 回剧情）时写入，
或直接进 SRAM（存档）。本轮一直停在"循环播放"阶段，从未走到结算段。
下一步：连续跟完**整段 8 个回合**（红窗口逐键作答），观察是否出现结算画面，
并对 SRAM（`0x0E000000`，域偏移 0）与 IWRAM 做前后差分。

### 23.6 状态

- 体操等级分支：**未成立**（Lv 1 未变；无分数/等级字段变化），未发版。
- 已排除：颜色条=判定面（§22）、dl/sp 相位微扫（§22.1）、八格后提交键（§23.2）。
- 已定性：`IWRAM 0x03000558` = 回合循环计数，每回合 −1，与输入无关。

---

## 24. 第十九轮（收口）：8 回合 + 结算检测 + SRAM 差分 → 本场景状态下按键不计分

> 保留 §18/§19 作废声明（`IWRAM/EWRAM/VRAM/PALRAM/OAM/SRAM` 域必须传偏移）。

### 24.1 执行：连续 8 回合，红窗口逐格作答

`tools/qa/mg-8r.lua` → `evidence/mg-8rounds.log`。每键日志带帧号与 `ctr_present`：

```
base f=770 b558=63 lvsig=00036c5f disp=1b40
r1 red-window f=770  ctr=false
r1 press slot1 f=770 letter=A ctr_present=false
...（共 8 键）
r1 SENT=AABBAABB (8 keys) invalid=false end_f=894 b558=63 lvsig=00036c5f disp=1b40
r3 SENT=BBAABBAA (8 keys) invalid=false end_f=2004 b558=63 lvsig=00036c5f disp=1b40
r2 SENT=??BBAABB (8 keys) invalid=true   ← 自己判自己作废（有键落在精灵在场帧）
r4 SENT=??AABBAA (8 keys) invalid=true   ← 同上
r5..r8 SENT=??? (3 keys)                 ← 红阶段提前结束，未凑满 8 键
```

- **合规满 8 键回合：r1（f=770..894）、r3（f=1638..2004）**，逐键 `ctr_present=false`，
  `invalid=false`。截帧 `evidence/mg-8rounds-r1.png`。
- r2/r4 因有键落在精灵在场帧被标记 `invalid=true`，**按规则作废，不作结论**。
- r5–r8 只收到 3 键（红阶段在读到第 3 格后转为演示态），如实记为**未凑满**。

### 24.2 早期的画面检测

`disp`（DISPCNT）在 8 回合全程保持 `1b40`，日志里没有一条 `DISPCNT CHANGED`；
最后一帧 `evidence/mg-8rounds-final.png`（截于 `total keys` 之后，f≈12864；最后一条观测日志是 f=12774）仍是体操场景。
该实验以 `DISPCNT` 变化寻找新画面。§25 的零输入对照已看到 `DISPCNT` 保持 `0x1B40` 时显示失败结果。

### 24.3 全域差分（8 回合前后，含首次 SRAM dump）

文件：`local/full-qa/mg/r8a-*.bin`（开始）vs `r8b-*.bin`（结束）；两份 dump 已在 2026-11-28 清理，重跑命令见
[交接文档 §5-A](2026-11-28-handover.md)，下表数值是该次产物冻结的记录。

| 域 | 大小 | 变化字节 | 地址样例 | 判断 |
|---|---|---|---|---|
| IWRAM | 16384 | **1** | `0x03000558` 63→62 | 回合循环计数（§23.3 已证明与输入无关） |
| EWRAM | 262144 | 3255 | `0x02000000+` | 画面/缓冲 |
| VRAM | 98304 | 4083 | `0x902E…`（BG3 字符块） | 字母字形 |
| PALRAM | 1024 | **0** | — | 调色板未变 |
| OAM | 1024 | 383 | `0x08…` | 精灵位置/图块 |
| **SRAM** | **32768** | **0**（126 个非零字节一个没动） | — | **存档完全未写** |

**没有任何字段可以归因于"这两轮按对了"**：唯一的 IWRAM 变化在 §23.3 已被证明
（整轮不按也照样 −1），SRAM 一个字节都没写。

### 24.4 该次实验的观察

该次脚本在红字出现且计数精灵缺席时输入了八键。两端快照未显示可归因计分。§25 改为在实际按键扫描时按键，并在写入指令处捕获计分和等级递增。

同时把本轮自己踩的坑写进来：第一遍 8 回合跑（`r8a` 那次的日志）里 OAM 索引缓存
在 f=770 取不到（`idx215=-1 idx226=-1 ok=false`），导致 `ctr_present` 恒为 false——
**那份日志的 ctr_present 无效**，已改为每键实时扫描后重跑；上面 24.1 引用的是重跑结果。

### 24.5 矩阵对齐（本轮同步修正的旧陈述）

- §1 表里"小游戏通过的判据 = 回放后字母条仍有 ≥5 个字母"**作废**（§22：零输入也会满条）。
- 旧版 Lv 1 的 `pass` 只依赖序列变化，已经由 §25 的计分和结算证据替代。
- 尾声 8/9/10 的 pass 不受影响（依据是 SRAM 位 + 可播行，与颜色条无关）。
- 尾声 1–7 仍为未覆盖（ROM 内无 literal，只有受控写入可点亮）。

### 24.6 状态

- 该次实验未取得等级提升证据。复核结果见 §25。
- 本轮证据：`evidence/mg-8rounds.log`（r1 f=770..894、r3 f=1638..2004 合规满 8 键；
  r2/r4 invalid；r5–r8 只 3 键）、`evidence/mg-8rounds-final.png`（f≈12864，disp 仍 1b40）、
  `r8a-sram.bin` vs `r8b-sram.bin`（0 字节差异；dump 已清理，重跑见交接文档 §5-A）。
- 未发版。
- 交接给第二位验收者的文档：`docs/quality/2026-11-28-handover.md`，后续复核见 §25。


## 25. 交接复核：实际计分、跨日进阶与 Lv 20

- 从第 6 天日期牌用正常按键进入，零输入同样会出现红字和失败结算。`DISPCNT` 在结算时仍为 `0x1B40`。参见[零输入结果](evidence/mg-idle-result.png)。
- 读取 `0x08014186` 的按键轮询，用题目队列决定手柄键，再由 `0x08014238` 或 `0x08014304` 记录游戏的命中写入。命中字段为场景基址 `+0x4433`，每组依次写入 1–8。每级两组满分，阶段字段 `+0x4424` 到 `0x0D` 时截取结果。参见[第 6 天对照运行](evidence/mg-score-d06.log)和[计分脚本](../../tools/qa/minigame-score-proof.lua)。
- 连续实跑从第 5 天开始，每晨完成两级，按攻略推进日程并走游戏内夜间保存。每场晨练内都由游戏按键完成，没有恢复中间状态。日间路线与下一晨通过场景外的即时检查点衔接。
- 第 5–14 天共完成 20 级、40 组、320 次计分。Lv 20 的结算后可正常返回主线。参见[全部逐键与跨日日志](evidence/mg-score-journey.log)、[Lv 20](evidence/mg-journey-lv20.png)和[返回主线](evidence/mg-journey-exit.png)。

复跑参数见[验收报告](2026-11-28-acceptance-report.md#重跑晨练计分)。
