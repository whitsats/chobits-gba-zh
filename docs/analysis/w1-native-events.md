# W1 取证：ROM 脚本 VM 事件层已解出

**日期** 12 月 2 日（运行时复核更新）；12 月 5 日补资源表解码

**结论** 原版日程、选项、旗标/数值、资源触发和尾声判定都由 **ROM 脚本 VM** 执行。
`Event000…Event087`、`day01…day15`、`SelectDay01…15`、`ending` 的入口都是字节码
`0x32 <u24 body>`，不是独立的第二套原生事件函数。文本指针组只保留为回退层，不再决定
日期、选项或尾声。

本轮的实际交付：

- VM 解释器、128 项 opcode 分发表、符号表、字节码基址全部落到可复现脚本；
- `port/data/event_script_disasm.json`（约 28 MB）保存每条指令的 ROM 字节码偏移；
- `port/data/event_vm.json`（约 12.1 MB）保存按事件/天/选项/尾声组织的权威数据；
- `port/data/scenes.json` 现有 1,277 个场景、16,153 个 say，由 `event_vm.json`
  生成 `vm_Event*`、`vm_day*_flow`、`vm_SelectDay*`、`vm_ending` 场景；
  45 个 SelectDay 回退场景已删除，SelectDay15 不生成可玩场景；
- 17 个日程 flow（14 天 + Day8 Morning/Noon/Evening）共 394 块、167 个 Event 调用，
  `flow_unsupported=0`；
- Day8 子流程嵌在 `vm_day08_flow.subflows`，运行时用返回栈执行；
- 10 个尾声条件由 `GetEventFlag` / `GetChiTrust` / `GetChiIntelligence` /
  `GetChiEmotion` 与常量比较生成，`ending_registry.gd` 已直接读取并求值；
- `Event013/Event029/Event058` 在 ROM 符号表中不存在，显式记录为 missing，没有补造。

**12 月 5 日更新**：`DrawFace`（ROM `0x92a68`，`index = 角色号<<4 | 表情帧`，68 个唯一 index）、
`AddCloth`/`SetCurrentCloth`（ROM `0x925a0`，60 字节记录表，10 个唯一 index）与
`DrawBg`/`DrawEventBg`（482 条实资源 + 4 条 `dammy_asc` ROM 占位）均已解码，运行时
`resolution:"unknown"` 为 0；本节及 §12 的“仍未闭环”文字保留为 12 月 2 日的历史结论，
以 12 月 5 日数据与 [final_tree_2026-12-05.log](../quality/evidence/final_tree_2026-12-05.log) 为准。

**（历史，12 月 2 日）仍未闭环**：`DrawFace`/`DrawBg`/`DrawEventBg`/服装只有 index，缺少经过验证的 index→资源 id 表；
`AddChiParam0/1/2/3`、`Down`、`Data0/1/2/3`、`DataDown` 已由 VM body（符号索引
204–213）确认只调用 `PlaySound`/`DrawChiWindow`/`Print`（文本 id 184–193），不读写
属性槽；真正写属性的是紧邻的 `AddParam(channel,value)`（105 条，channel 0/1/2
→ intelligence/trust/affection，有符号 16 位）。`AddChiParam*` 在运行时已按 body
顺序执行 SE/DrawChi/Chi 窗口/Print（不是 no-op）；数据保留 236 条调用、48 个
helper 事件和逐函数文本/声音常量。资源 index 已按 12 月 5 日的 ROM 表解码，
`resolution:"unknown"` 为 0（见本节上方更新）。

## 1. VM 入口与运行时上下文

| 项 | 地址 | 取证 |
| --- | --- | --- |
| VM 初始化 | `0x0800264c` | 清上下文、写脚本基址/符号基址 |
| 解释循环 | `0x08003dc4` | 本轮主入口，循环取 opcode 并查表 |
| opcode 分发表 | `0x093690` | 128 × 4 字节；表项是 Thumb 地址，需清 bit0 |
| 符号表 | `0x04d140` | 460 × 16 字节，记录格式 `<IHHII>` |
| 字节码 ROM/file 基址 | CPU `0x086fffdc` / file `0x06fffdc` | 上下文 `ctx+0x2e88` |
| 文本指针表 | `0x084e74` | 9,109 × u32，指向 Shift-JIS 文本槽 |
| 声音表 | `0x093074` | 12 字节一项：`name_ptr`, `data_ptr`, `flags` |
| VM 上下文 | `0x03000578` | `cursor=ctx+0x2e74`, `script=ctx+0x2e88` |

解释循环的静态证据：

```text
0x8003df0: ldr  r1,[r7]        ; cursor
0x8003df2: adds r0,r0,r1      ; script + cursor
0x8003df4: ldrb r0,[r0]       ; opcode
0x8003e12: ands r0,#0x7f      ; 低 7 位索引
0x8003e18: ldr  r0,[table+r0*4]
0x8003e1a: bl   0x8042cf4     ; 调 handler
```

表项示例（ROM 文件偏移，数值为 Thumb 地址）：

```text
0x93690 + 0x36*4 -> 0x080052d1   call       (实际代码 0x080052d0)
0x93690 + 0x37*4 -> 0x0800a031   enter
0x93690 + 0x38*4 -> 0x0800542d   return_value
0x93690 + 0x39*4 -> 0x080055b5   return
0x93690 + 0x30*4 -> 0x08006c0d   jump_if_zero
0x93690 + 0x32*4 -> 0x08006bcd   jump / function entry header
```

## 2. Opcode 规格

参数宽度按解释循环实际消费的字节数确定；`0x36` 的 2 字节操作数是符号记录索引
`operand + 1`。`event_script_disasm.json` 的 `opcode_spec.opcodes` 保存完整 128 项，
下表是事件字节码实际使用的核心集合。

| opcode | 助记符 | 参数 | 语义 / 取证 |
| --- | --- | --- | --- |
| `0x00` | `nop` | 0 | 空操作（handler `0x0800a068`） |
| `0x01` | `load_global` | u16 | 压入 16 位全局槽值 |
| `0x02`–`0x05` | `load_arg0..3` | u8 | 压入参数/寄存器字节 |
| `0x06` | `push` | u16 | 压入 16 位立即数 |
| `0x08` | `set_global_bit` | u16 | 用栈值设置/清除全局位 |
| `0x09`–`0x0c` | `restore_slot0..3` | u8 | 恢复保存槽 |
| `0x1c` / `0x1d` | `logical_and` / `logical_or` | 0 | 两个栈布尔合并 |
| `0x24`–`0x27` | `cmp_eq/ne/lt/ge` | 0 | 弹两值，压比较结果 |
| `0x30` | `jump_if_zero` | u24 | 栈顶为 0 跳到目标 |
| `0x31` | `jump_if_nonzero` | u24 | 栈顶非 0 跳转 |
| `0x32` | `jump` | u24 | 无条件跳转；函数入口头也用它指向 body |
| `0x36` | `call` | u16 | `symbol = symbols[operand+1]`，调用后弹参数 |
| `0x37` | `enter` | 0 | 进入 VM 帧 |
| `0x38` | `return_value` | 0 | 返回栈顶值 |
| `0x39` | `return` | 0 | 从 VM 函数返回 |
| `0x3a` / `0x3b` | `save_frame` / `restore_frame` | 0 | 保存/恢复帧 |
| `0x6c` | `end_frame` | 0 | 帧收尾 |
| `0x6e` | `binary_op` | 0 | 弹运算 id 做二元运算 |

未在事件流中使用的 opcode 仍保留 handler 地址；没有把空 handler 猜成有语义指令。
`getter` 调用（`GetEventFlag`、`GetChiTrust`、`GetChiIntelligence`、`GetChiEmotion`、
`GetMoney` 等）在栈上留下值；普通调用不留下值。这个区别是 `_value()` 能把
`GetChiTrust >= 6` 还原成比较式的关键。

## 3. 符号表、入口与文本 id

符号记录 `<IHHII>`：

- `ident`：VM 函数是字节码偏移；原生辅助函数是带 Thumb bit 的 ROM 偏移；
- `flags/argc`：调用约定/参数计数；
- `p1`：参数描述符（如 `chAllParam`、`chValue_`、`chMoney_`）；
- `p2`：符号名 ASCII 指针，例如 `0x0804c03c -> "PlayMusic"`。

VM 函数入口是 `0x32 <body>`；body 不一定紧跟 entry：

```text
Event000 entry 0x08136 body 0x0813a
Event003 entry 0xb48c body 0xb6e8
day01    entry 0xad48  body 0xad4c
day08    entry 0x1b4f6 body 0x1b637   ; body 在 Morning/Noon/Night 之后
SelectDay01 entry 0x2da35 body 0x2da39
ending   entry 0x2d8a9 body 0x2d8ad
```

`day08` 的 body 超过下一个公开符号 `Morning`，所以解码时使用“body 之后的第一个符号”
作为代码上界，否则会把 `Morning/Noon/Night` 误判为函数外。

**文本 id 是 `0x84e74` 指针表的 refs 索引，不是 `lines` 排序槽位**：

```text
Print(221) -> refs[221] = 149 -> lines[149].id = AOCJ:0004f...
Print(222), Print(223) ... 连续
SelectDay01: Select(0, 8861, 8862, 8863)
  -> refs[8861/8862/8863] -> 「０００/００１/００２」
```

`9109` 及以上的 text id 不存在于 refs，数据里写 `status:"unknown"`，不伪造台词。

## 4. 可复现产物与统计

```text
python -B tools/port/disasm_event_vm.py
python -B tools/port/disasm_event_vm.py --verify
python -B tools/port/build_event_vm.py
python -B tools/port/build_event_vm.py --verify
python -B tools/port/build_scenes.py --verify
python -B tools/port/verify_translation_sync.py
python -B -m unittest tools.port.tests.test_build_scenes -q
```

当前 `--verify` 输出：

```text
EVENT_VM_OK
events=85 days=15 selects=15 endings=10
EVENT_VM_DATA_OK
{"events": 125, "events_000_087": 86, "events_missing":
 ["Event013", "Event029", "Event058"], "days": 15,
 "days_with_events": 14, "day_flows": 17, "flow_blocks": 394,
 "flow_unsupported": 0, "flow_events": 167, "selects": 15, "endings": 10}
BUILD_SCENES_OK
TRANSLATION_SYNC_VERIFY_OK
```

- `event_script_disasm.json`：`target_functions=160`（85 个编号 Event + 15 day +
  15 Select + ending 及其它公开 VM 函数），`vm_functions=160`，`unknown_blocks=0`；
- `event_vm.json`：125 个运行期 Event（含 `EventOmeza*`、`Event042_2` 等）、15 天、
  15 个 Select、10 个尾声；三个缺失编号是 ROM 符号表本身没有记录；
- `scenes.json`：当时 1,323 个场景（`say=16,153`）；最终树删除 SelectDay 回退后为 1,277。`vm_*` 场景及 Day8 子流程由 VM 生成。

运行时回归（12 月 2 日，本机实际输出）：

```text
Godot day_flow_checks.tscn       checks=50 failures=0  DAY_FLOW_CHECKS_OK
Godot ending_gallery_checks.tscn checks=37 failures=0  ENDING_GALLERY_CHECKS_OK
Godot scene_checks.tscn          17734 项检查，失败 0 项  SCENE_CHECKS_OK
Godot --script verify/day_flow_probe.gd   checks=56 failures=0  DAY_FLOW_E2E_OK
APPDATA=<temp> Godot --headless --fixed-fps 60 --path port \
  --script verify/full_route_probe.gd
  [full-route] DAY 1 … DAY 14
  [full-route] summary days=14 says=1989 choices=94 minigames=4 cold_starts=2
  checks=142 failures=0  FULL_ROUTE_OK
Godot --script verify/mainline_probe.gd   checks=57 failures=0  MAINLINE_PROBE_OK
```

`day_flow_probe.gd` 从真实 `touch_shell.tscn` 新建记录，经 OP、序章、
Event000 → 地图 2 → Event001（存档后回标题冷启动）→ 地图 1 → Event002 →
Event300（选项 2 + 真实小游戏 16/16）→ Event003 → 地图 7 → Event005，Day2
结束自动进入 Day3；随后用同一真实控制器进入 Day8，EventOmeza01 → Morning
Event201（晨练小游戏）→ Noon Event203（晨练小游戏）→ Evening Event206（小游戏）→
第 8 天结束并自动进入 Day9。它顺带暴露并修复了 branch 节点先被声明式条件跳过、
导致 jump 自递归的运行时 bug；另修复了 DayFlow 只在场景加载时记录事件节点、
中途存档 `event_node` 仍为 0 的问题——现在 VN 每个节点更新内存 flow，玩家
checkpoint 时才持久化。

`full_route_probe.gd` 从另一个真实新档连续跑完 Day1–Day14：地图逐次选第一个
行动点，事件选项选第一个可用项，4 次真实小游戏均 16/16；Day3 与 Day10 各在
事件中途写自动档、回标题、继续游戏，分别恢复到 `vm_EventOmeza05` 节点 6 和
`vm_EventOmeza03` 节点 5。最终停在第 14 天结束卡，`flow` 清空，位置为
`vm_day14_flow`，全程没有 unsupported/子流程缺失/脚本错误。实际 summary：
`days=14 says=1989 choices=94 minigames=4 cold_starts=2 checks=142 failures=0`。
第 15 天不是独立可玩日程，只有 `ending` 入口；第 14 天结束卡会触发现有
`EndingRegistry.check_and_unlock`。本轮没有需要标记为 blocked 的日期或 flow。

## 5. 每日事件序列与选择条件

`days` 现在全部是 `vm_decoded`：

| 天 | VM entry / body | 事件（带地址） |
| --- | --- | --- |
| day01 | `0x0ad48` / `0x0ad4c` | Event000 无条件；Event001 `arg1==2`；Event002 `arg1==1` |
| day02 | `0x0c53e` / `0x0c542` | Event300；Event003/004/005 按 `arg1` |
| day03 | `0x0d5a1` / `0x0d5a5` | Event004/003/006/007/008/301 按 `arg1` |
| day04 | `0x0ef71` / `0x0ef75` | Event011/009/010/302/012/014 按 `arg1` |
| day05 | `0x11be4` / `0x11be8` | Event017/015/016/021/018/019/020/303/304；含重复分支 |
| day06 | `0x1547f` / `0x15483` | Event306/026/025/022/036/024/031/027/028/030 |
| day07 | `0x184d3` / `0x184d7` | Event032…044、068 等，按 `arg1` 分支 |
| day08 | `0x1b4f6` / `0x1b637` | EventOmeza01 / Event042_2、Event207/208/209 + `GetChiMostParam` 分支；Morning/Noon/Evening 是带返回栈的子流程 |
| day09 | `0x1ddab` / `0x1ddaf` | Event043/023/308/307/049/047/048 |
| day10 | `0x1fd8a` / `0x1fd8e` | Event050…057/309 |
| day11 | `0x2349f` / `0x234a3` | Event311/310/312/059…064 + flag[29] 分支 |
| day12 | `0x272ea` / `0x272ee` | Event065/039/067/072/066/069/070/071/313/314 |
| day13 | `0x2b4b4` / `0x2b4b8` | Event073…078/315/316/317/318 + flag[69] 分支 |
| day14 | `0x2d6d2` / `0x2d6d6` | Event080…087 |
| day15 | `0x2f906` / `0x2f90a` | 只调 `ending`；尾声条件在 `endings` |

`day08` 的 body 是 `0x1b637`，不是 symbol 旁的 `0x1b4fa`；调用表里有
`ViewDay`、`GetEventFlag(48)`、`SetEventPoint(1)`、`ViewMap(0)`、`Event042_2`、
`NextTime`、`Noon`、`Evening`、`GetChiAllParamOver(4)`、`GetChiMostParam`、
`Event207/208/209`、`EventOmeza01` 等。`Morning`/`Noon`/`Evening` 各自是
独立 VM 函数，编译成 `day08_morning/noon/evening` 三个 `returns=true` 的子流程；
`day08` 的 `subflow` 调用按顺序执行，返回点保存在 `DayFlow._stack` 和存档的
`flow.stack` 中。事件条件直接来自 `GetChiMostParam` 的比较分支，不是文本相邻关系。

每个 `SelectDayNN` 的 `option_text_ids` 来自 `Select` 调用的常量参数；选项到事件
的映射来自同一函数内的 `Event*` 调用和 `arg1 == N` 分支。例：

```text
SelectDay01: Select(0, 8861, 8862, 8863)
  option 0 -> Event000 (arg1 == 0)
  option 1 -> Event001 (arg1 == 1)
  option 2 -> Event002 (arg1 == 2)
```

嵌套菜单会多次出现同一个 Event；`event_vm.json` 保留全部分支记录（包括
`SelectDay02` 的 6 条映射），`scenes.json` 的 `choice` 只呈现 3 个文本选项，
把原始所有映射放在场景的 `vm.events` 里，避免把 6 条分支误当成 6 个按钮。

## 6. 状态效果

`scenes.json` 的 `set` 节点和 `event_vm.json` 的 `effects` 都由 `0x36` 调用还原：

- `AddMoney(u16)`：16 位有符号值写 `money`，例如 Event303 `+10`，
  Event034 `65532 -> -4`、`65535 -> -1`；
- `SetEventFlag(index, value)`：写 `flag_<index>`，本轮 137 条旗标全部带调用地址；
- `AddParam(channel, value)`：**唯一**的 Chi 属性变更。`channel` 0/1/2 分别写
  `intelligence` / `trust` / `affection`（与 `GetChiIntelligence` /
  `GetChiTrust` / `GetChiEmotion` 读取的同一组 global-41 槽）；`value` 按有符号
  16 位解释（`65535 -> -1`，`65532 -> -4`）。数据里是 `kind:"stat"`、
  `resolution:"channel_map"`，共 105 条；
- `AddChiParam0/1/2/3`、`AddChiParamDown`、`AddChiParamData0/1/2/3`、
  `AddChiParamDataDown`：**表现层反馈，不是属性变更**。这些函数的 VM body
  （符号索引 204–213）按顺序调用 `PlaySound`、`GetCurrentCloth`、`DrawChi`、
  `DrawChiWindow`、`Print`；文本 id 落在 184–193（「ちぃ」等语音/表情）；
  反汇编没有读或写 global-41 槽，也没有把参数转交给属性系统。数据里 236 条
  全部标 `kind:"chi_reaction"`、`cosmetic:true`、`resolution:"body_events_verified"`，
  每条都带按 body 顺序展开的 `events`；运行时真的发出 `play_sound` / `draw_chi` /
  `draw_chi_window` / `print` 事件，不是 no-op。`DrawChi` 的 pose 没有已验证的
  贴图映射，标 `resolution:"pose_only"` 并由运行时记录 pose；`PlaySound(10)`
  没有 `S10` 资源，标 `resolution:"missing_asset"` 并显式报告缺失，不猜别的 SE；
  调用参数（若有）仍保留在 `args` 里，但不会改变属性；
- `AddOmezaEmotion`：无参数，按名称推断 `affection +1`，标
  `resolution:"inferred_from_name"`。

这组结论来自反汇编 VM body 与调用参数布局，不是按名字猜测；`AddChiParam*`
与紧随其后的 `AddParam` 成对出现，前者负责语音/窗口，后者负责数值。
`event_vm.json` 的 effect 统计为 105 条 stat、236 条 cosmetic，没有
`resolution:"unknown"` 的 `AddChiParam*`。10 个 helper 共 48 个事件；
其中本轮点名的 `AddChiParam3` 10 条、`AddChiParamDown` 16 条、
`AddChiParamData*` 6 条，合计 32 条调用点全部有 `body_events_verified`
事件序列（`Data2` 在 shipped data 中调用数为 0，但 helper 定义和运行时序列仍存在）；
`event_rules_checks` 直接从真实 `vm_Event010` 节点取 `AddChiParam3`，
断言运行时事件序列为 `play_sound(S31) → get_current_cloth → draw_chi(9) →
draw_chi_window → print(187, 「唧——！」) → get_current_cloth → draw_chi(8)`，
并确认 `AudioLayer` 实际请求了 S31、Chi 文本窗口显示该文本；这条路径证明
运行时执行而不是 no-op。

逐函数的 body 常量（反汇编 `0x7624`–`0x772f`，即符号索引 204–213）：

| 调用 | body | `Print` 文本 id | `PlaySound` | `DrawChi` 参数序列 |
| --- | --- | --- | --- | --- |
| `AddChiParam0` | `0x7624` | 184 | 无 | 3, 2 |
| `AddChiParam1` | `0x7645` | 185 | 10 | 5, 4 |
| `AddChiParam2` | `0x766c` | 186 | 10 | 7, 6 |
| `AddChiParam3` | `0x7693` | 187 | 31 | 9, 8 |
| `AddChiParamDown` | `0x76ba` | 188 | 11 | 11, 10 |
| `AddChiParamData0` | `0x76e1` | 189 | 无 | 无 |
| `AddChiParamData1` | `0x76f0` | 190 | 10 | 无 |
| `AddChiParamData2` | `0x7705` | 191 | 10 | 无 |
| `AddChiParamData3` | `0x771a` | 192 | 31 | 无 |
| `AddChiParamDataDown` | `0x772f` | 193 | 11 | 无 |

这些常量与 `Print` 文本 id 184–193 一一对应。运行时按表顺序发出对应事件，
不写任何属性槽；`event_rules_checks` 的真实 `vm_Event010` 节点断言了
`play_sound → get_current_cloth → draw_chi(9) → draw_chi_window → print(187)
→ get_current_cloth → draw_chi(8)`，并确认 S31 实际播放、Chi 窗口显示「唧——！」。

## 7. 立绘 / CG / BGM / 选项触发

- **BGM**：`PlayMusic(n)` 用 `0x93074` 声音表按 **1-based** 解析：
  `n=17 -> table[16] = "B17_BGM17" @0x93134`；`n=0` 是停止音乐；
  表共 32 项（B01–B04、S06、B06–B20、B06 count、V01–V08 等）。`event_vm.json` 同时保存
  `index`、`table_index`、`table_entry`、`table_addr`；`B17` 等 id 与
  `audio_manifest.json` 交叉验证存在。
- **立绘（12 月 5 日已解码）**：`DrawFace(index)` 按 ROM `0x92a68` 的 KAO 表解析，
  `index = 角色号<<4 | 表情帧`；68 个唯一 index 全部命中 74 张 `05_kao_rgba`，
  数据写 `face`、`character_index`、`frame`、`table_entry` 和 `resolution:"rom_table_verified"`。
- **CG/背景（12 月 5 日已解码）**：`DrawBg`/`DrawEventBg` 按 ROM `0x9103c` 图形表解析，
  486 处中 482 处为实资源，4 条 `dammy_asc` 标 `rom_dummy_verified` 并按原版留空。
  此前的“只有 index”结论已不适用。
- **换装（12 月 5 日已解码）**：`AddCloth` / `SetCurrentCloth` 按 ROM `0x925a0` 的 18 条
  60 字节表映射到 `04_chii_bust_rgba/NN_BU_*`，10/10 命中，`chi_unknown=0`。
- **选项**：`vm_SelectDay*` 的 `choice` 选项带 `vm_text_id`、`vm_event`、
  `vm_condition`、`vm_condition_text` 和跳转目标；文本已用 refs 解析成译稿。

## 8. 尾声 1–10

`ending` 从 `0x2d8a9` 进入，body `0x2d8ad`；10 个 `ENDn` 调用都在 VM 块内，
没有用 SRAM 解锁位代替条件。当前解出的完整条件（原文见
`event_vm.json.endings[].condition_text`）：

```text
END7  flag[101] == 1 && trust >= 6 && intelligence >= 6 && affection >= 6
END9  flag[101] == 1 && !(三条都 >=6) && 三条都 >=2
END10 flag[101] == 1 && !(三条都 >=6) && !(三条都 >=2)
END6  !(flag[101]) && flag[89] && 三条都 >=9
END4  !(flag[101]) && !(flag[89] && 三条都 >=9) && flag[29] && 三条都 >=17
END1–3、5、8 是 flag[101]/flag[89]/flag[29]、trust/intelligence/affection 的
      >=2/6/9/17/22 组合；每条的块地址和 END 调用地址都在数据里
```

`END1` 是无其他条件命中时的 fallback，所以它的条件式最长；这不是解析污染，
而是 `ending` 的 `jump_if_zero` 路径逐级取反的结果。每条 `ending` 记录
`block`、`call_addr`、`init_addr`、`conditions`、`condition_text`。

运行期 `port/game/ending_registry.gd` 从 `event_vm.json` 读取这 10 条条件，
交给 `EventRunner.vm_condition_met` 求值；`port/tests/ending_gallery_checks.gd`
用 `flag_101 + trust/intelligence/affection = 20` 的状态验证只解锁 END7，
并确认未命中的 END1 保持锁定。

### 8.1 尾声路线实测与不可达证据（12 月 2 日）

> **12 月 6 日更新：本节“END1–4 不可达”的结论已作废。** `0x27` 被误解码成
> `>=`（实际 `cmp r1,r4; ble`，严格 `>`）、缺少 Day2–14 育成成长、`flag_18`
> 来源不可达是当时的主因。修正后 END1–END4 均可由真实路线达成，十条路线
> `ENDING_ROUTES_OK (10/10)`；详见 [V3 §8](../plans/2026-11-28-port-v3.md#8-12-月-3-日-审阅修复与复验)
> 的 12 月 6 日条目。以下保留为当时的历史证据。

第 14 天结束就是原版 day15 进入尾声 VM 的时点。`port/game/game.gd` 在
`_on_day_flow_finished(14)` 里以真实 `GameState` 调
`EndingRegistry.check_and_unlock`；`vn_screen._show_end` 也走同一条注册表求值。
命中后结束卡标题取 `endings.json` 的标题，未命中仍是“第 14 天结束”。
没有新增 day15 剧情、没有把某个尾声写死成默认结局。

以下六条路线都由 `full_route_probe.gd` 从标题“开始游戏”创建新记录，经过 OP、
序章、Day1–Day14 的真实 DayFlow/VN/小游戏，选择策略只决定玩家在真实选项上点
哪一项；没有直接把状态写进结局分支。最终状态和记录来自自动档快照。

| 尾声 | 真实路线策略 | 最终状态（trust/intelligence/affection + flags） | 记录 | 结果 |
| --- | --- | --- | --- | --- |
| END7 | `CASE_STAT=total` | 10/6/18，`flag_101` | `166_end7` | 142/0 |
| END9 | `CASE_STAT=intelligence CASE_CAP=5 CASE_FINAL=0` | 7/5/12，`flag_101` | `168_end9` | 142/0 |
| END5 | `CASE_STAT=min CASE_FLOW=middle CASE_FINAL=1` | 10/9/10，无目标 flag | `164_end5` | 146/0 |
| END6 | `CASE_STAT=total CASE_FLOW=middle CASE_FLOW_DAY7_EVENT044=1 CASE_FLOW_DAY7_EVENT068=1 CASE_FLOW_FIRST_DAY=13 CASE_FLOW_LAST_DAY=13 CASE_FINAL=1` | 10/12/15，`flag_50/89/99` | `165_end6` | 144/0 |
| END8 | `CASE_STAT=intelligence CASE_CAP=5 CASE_FINAL=1` | 7/5/12，无目标 flag | `167_end8` | 142/0 |
| END10 | `CASE_MIN=affection CASE_FINAL=0` | 7/1/-2，`flag_101` | `169_end10` | 142/0 |

命令模板（每条路线使用独立 APPDATA，避免自动档串线）：

```bash
APPDATA="$(cygpath -w "$(pwd)/.tmp/ending_routes/end5")" \
  env EXPECT_ENDING=164_end5 CASE_STAT=min CASE_FLOW=middle CASE_FINAL=1 \
  timeout 600 ./local/dl/Godot_v4.7.2-stable_win64_console.exe --headless \
    --fixed-fps 60 --path port --script res://verify/full_route_probe.gd
```

每条真实路线都打印并断言：`Day14 只记录预期尾声 <id>`、
`结局回顾记录 <id>`、`Day14 结束卡标题为 尾声 <n>`、`结束位置指向 Day14 日程`。
END5 的 146 条来自 `CASE_FLOW=middle` 打开的第二组真实行动点；END6 的 144 条
来自 Day7 的 Event044/Event068 两处真实行动点和 Day13 的 Event074→Event078 路线；
其余四条为 142 条。所有路线仍然只点真实 UI 选项，没有写死状态。

12 月 3 日 已把小游戏胜负和有符号属性累加纳入枚举。下方数值保留为 12 月 2 日的验收记录，最新结果见 [V3 第 8 节](../plans/2026-11-28-port-v3.md#8-12-月-3-日-审阅修复与复验)。

**END1–4 的 verdict：deliberately out of scope（shipped 14 天内容不可达）。**

- 严格证据不再依赖“某条路线只跑到 36 点”，而是
  `tools/port/ending_reachability.py` 对 Day1–14 的**严格上界状态枚举**。它按
  真实 DayFlow/VN 语义展开每一天的地图点、事件和选项，跟踪 `trust` /
  `intelligence` / `affection` 与旗标；Day1–8 保留完整状态，Day9–14 因已无
  数值分支，按“旗标 → (结束旗标, 属性增量)”缓存并对同位置状态做 Pareto 剪枝。
  事件选项条件被有意忽略（多探索，不会少探索），因此结果是**上界**；上界里
  没有 END1–4，真实路线更不可能有。属性按 23 截断：所有尾声阈值不超过 22，
  Day8 前的数值分支只用到 9/4/1，而 `GetChiMostParam` 发生在数值仍低于 15 的
  Day8，因此截断不会改变任何分支或尾声判定。

  逐日累计上限（每项是该天结束时的可达最大值；最后一列是该天某个状态的最大
  总和，可能来自不同状态）：

| 天 | trust | intelligence | affection | 最大总和 |
| --- | ---: | ---: | ---: | ---: |
| 1 | 0 | 0 | 2 | 2 |
| 2 | 0 | 2 | 3 | 5 |
| 3 | 0 | 2 | 5 | 7 |
| 4 | 5 | 2 | 6 | 13 |
| 5 | 5 | 6 | 6 | 14 |
| 6 | 9 | 7 | 7 | 19 |
| 7 | 11 | 10 | 12 | 26 |
| 8 | 12 | 10 | 12 | 27 |
| 9 | 12 | 10 | 15 | 30 |
| 10 | 13 | 13 | 16 | 33 |
| 11 | 15 | 14 | 19 | 38 |
| 12 | 16 | 16 | 23 | 45 |
| 13 | 17 | 18 | 23 | 49 |
| 14 | 18 | 18 | 23 | 51 |

  最终 6,296 个保留状态中，最大总和状态是 `13/15/23`（总和 51），没有任何
  状态同时达到 `17/17/17`。盒式计数全为 0：`17/17/17` 0、END2 的
  `17/22/17` 0、END3 的 `17/17/22` 0、END4 的 `flag_29 + 22/17/17` 0；
  直接求值 10 个尾声 VM 条件时 END1–4 也全为 0。作为非空性对照，同一枚举
  下 END5/6/7 分别有 2,520 / 430 / 3,148 个模型状态，`0/0/0` 对照盒有
  6,296 个状态；所以“0”不是空集或计数器失效。END8–10 是低阈值条件，
  Day9–14 的 Pareto 剪枝只保留最大属性向量，会丢弃低属性状态，因此模型里
  它们的 0 不代表不可达；这三条由下面的真实路线单独验证。
- END4 还要求 `flag_29`。全数据只有一个 setter：`scenes.vm_Event026` 的
  节点 111（`events.Event026.effects[3]`，`SetEventFlag 29,1`）；进入
  Event026 的日程门是 `day_flows.day06.blocks[2].branch`，条件为 `flag_18 == 1`。
  扫描 `scenes.json` 和 `event_vm.json` 的 144 个 `SetEventFlag`，没有任何
  `flag_18` 的 setter（扫描结果 `flag18 setters: []`），所以 Event026 的自然
  路径本身不存在。上界枚举也确认 `flag_29 + 22/17/17` 为 0。
- `AddChiParam3` 10 处、`AddChiParamDown` 16 处、`AddChiParamData*` 6 处，
  另 1 处 `AddOmezaEmotion`；`AddChiParam*` 的 VM body 已确认只发出
  SE/DrawChi/Chi 窗口/Print（§6），不是属性写入，因此模型正确地不为它们改 `trust` / `intelligence` /
  `affection`。`AddOmezaEmotion` 按名称推断为 `affection +1`，是唯一的
  `inferred_from_name` 项。尾声条件只读这三项（脚本输出 `ending stat names`
  正好是这三项）。DayFlow 与事件里都不再有被忽略的 `AddChiParam*` 数值效果；
  这里的不可达结论不再依赖“unknown 保守忽略”的假设。
- 这三个缺失事件 `Event013/029/058` 只出现在 `stats.events_missing` 和场景
  元数据；对 17 个 day flow、`selects` 和 10 个 ending 的数据扫描引用数为 0，
  不会改变属性或尾声条件。

- 这两条不是注册表或比较符缺口：运行时用 `vm_condition_met` 正确求值；是
  shipped Day1–14 内容没有提供足够的属性点，且 `flag_29` 的事件门没有可满足的
  前置 flag。没有伪造 day15 剧情、没有用调试态直接塞结局条件，也没有加
  “默认结尾”来冒充。若以后补充内容或前置 flag，应重新跑这四条路线。

  复跑命令：

```bash
python -B -X utf8 tools/port/ending_reachability.py
# 末行应为 ENDING_REACHABILITY_OK

bash tools/qa/run_ending_routes.sh
# 六条真实路线均为 FULL_ROUTE_OK；末行应为 ENDING_ROUTES_OK (6/6)
```

可破坏性验证：临时让 `ending_counts` 把 `ending1` 记成非零状态数，脚本实际以
`ending1 unexpectedly reachable` / `ENDING_REACHABILITY_FAILED` 退出（exit=1）；
恢复后重新运行得到 `ENDING_REACHABILITY_OK`。当前正常输出的 `0/0/0` 对照盒有
6,296 个状态，END5/6/7 也分别为 2,520 / 430 / 3,148，因此 END1–4 的 0 不是空集
或恒假计数器。
**新增断言的可破坏性验证**：逐条临时在 `ending_registry.gd` 的 `evaluate` 中
跳过目标结局（不修改 `event_vm.json`），每条对应真实路线都变红：

| 跳过的目标 | 路线 | 失败结果 |
| --- | --- | --- |
| `166_end7` | 默认 | `checks=142 failures=3`，实际 `[]`，标题“第 14 天结束” |
| `168_end9` | trust/final0 | `checks=142 failures=3`，实际 `[]` |
| `164_end5` | affection/final1 | `checks=142 failures=3`，实际 `[]` |
| `165_end6` | affection/final1/flag89 | `checks=143 failures=3`，实际 `[]` |
| `167_end8` | trust/final1 | `checks=142 failures=3`，实际 `[]` |
| `169_end10` | min-affection/final0 | `checks=143 failures=3`，实际 `[]` |

默认路线的原始失败文本：

```text
[full-route] FAIL: Day14 只记录预期尾声 166_end7（实际 []）
[full-route] FAIL: 结局回顾记录 166_end7
[full-route] FAIL: Day14 结束卡标题为 尾声 7
[full-route] checks=142 failures=3
FULL_ROUTE_FAILED
```

恢复 `ending_registry.gd` 后 `sha256sum -c` OK；默认路线重新
`checks=142 failures=0`，六条路线在恢复后的正式重跑为 142/0、144/0、146/0，
全部 `failures=0`。

## 9. 原生函数 vs VM

已逐一检查入口：

- `Event000…Event087`：符号 `ident` 指向 `0x32` 头，body 是 VM 字节码；
- `day01…day15`：同上；
- `SelectDay01…15`：同上；
- `ending`：同上；
- `0x0800419e SetEventFlag`、`0x08004918 SetEventPoint`、`0x0800be5c Talk004`、
  `0x08002c26 DrawEventBg` 是 **VM 调用的原生辅助函数**，不是事件体本身。

所以不存在“VM 承载一部分、另一套原生函数承载另一部分”的分裂：

```text
Event*/day*/SelectDay*  --0x32--> bytecode body
                              --0x36--> native helper (SetEventFlag/DrawFace/...)
```

`Talk004` 旧的“不是对话函数”结论仍然成立；它在这里只是 VM 可调用的上下文/解密
辅助，不承载日程。

## 10. 旧的文本组层与地图

`port/data/event_groups.json` 仍保留 1,211 组（故事段 1,103 组）作为**回退证据**，
`event_g0038…g1140` 场景仍可查看文本指针顺序；但 `days` 不再由它们定日。
地图 8 个外地点与「回家」保留原有文本组理由；如果 VM 事件给出进入条件，以
`days`/`SelectDay`/`Event` 的 VM 数据为准。

## 11. 检查完整性审计（12 月 2 日）

这一节审计迁移期间改过的测试、探针和白名单；结论以当前文件与临时 mutation 的
实际运行结果为准，不以“看起来更严”代替验证。

| 检查 | before | after | 结论 |
| --- | --- | --- | --- |
| `day_flow_checks` 冷启动 map/event | 迁移前段没有从自动档 `flow` 恢复地图选择/事件节点的断言 | `mid_map.block == 0 && op > 0`、自动档 `flow.block == 0`、从自动档恢复后行动点 `[2]`、`flow_state.event_node = 42` 恢复后事件节点 42 | 新增恢复覆盖；本轮复核未改阈值。 |
| `day_flow_checks` 的 `GetChiAllParamOver(2)` | 只断言过 `affection=1` 时的一次结果；46 项 | `affection=1` 时断言为假，再 `+3` 到 4 后断言为真；47 项 | 更严格：同时覆盖阈值两侧，三项都确实参与判定；运行时判定未放宽。 |
| `day_flow_checks` 的 Day8 子流程 | 无 Day8 检查 | 新增 `day8.flow.start("day08")`、Morning/Noon/Evening 行动点、Event201/203/206、`finished == [8]`、`failures.is_empty()` | 新增覆盖，严格。 |
| `ending_gallery_checks` 的真实 END7 | 只有合成条件测试；旧计数 20 | 新增 `condition_status == "vm_decoded"`、`flag_101`、trust/intelligence/affection 各 +20（均 >=6）→ 只解锁 `166_end7`、END1 保持锁定；24 项 | 新增真实数据门控，严格。 |
| `runtime_text_whitelist` 的日程错误文案 | `"日程 %s 没有块"` | `"日程 %s 的流程 %s 没有块"`、`"日程 %s 的子流程 %s 不存在"` | 更具体；旧文案仍会被“白名单无失效项”检查判为残留，不放松。 |
| `runtime_text_whitelist` 的结束卡文案 | `"第 %d 天结束"`、`"已从标题新档经第 1 天进入第 2 天。"` | `"第 14 天结束"`、`"已从标题新档走完第 1～14 天的默认行动路线。"`、`"已达成%s，可在结局回顾中回放。"` | 新行为下的精确白名单；新增尾声达成文案，旧条目仍会被 stale 检查捕获。 |
| `day_flow_probe` Day2 结束断言 | 4 条：`_day_flow == null`、结束卡可见、flow 空、位置 `vm_day02_flow` | 4 条：`_day_flow != null`、场景 `vm_EventOmeza05`、`day03`、block 0 | 行为改变后的等价替换，未删断言；新断言额外检查自动跨日后的首个事件/块。 |
| `day_flow_probe` Day8 结束断言 | 2 条：`_day_flow == null`、结束卡可见/flow 空 | 2 条：场景 `vm_EventOmeza02`、`day09` | 行为改变后的等价替换；继续验证子流程后自动跨日。 |
| `day_flow_probe` Event001 中途存档点 | `target_node := 4` | `target_node := 6`，并注明不能是事件入口 jump 目标 | **更严格，且补上了真实缺口**：节点 4 恰好是入口 jump 落点，最初无法捕获 stale `event_node`；节点 6 能捕获。 |
| `full_route_probe` | 不存在 | 142 条：Day1–14、两次中途冷启动、4 次小游戏、结束卡/flow/位置、尾声 ID 与标题 | 新增端到端覆盖，严格；另有六条 `EXPECT_ENDING` 路线。 |
| `ending_reachability.py` | 不存在 | Day1–14 严格上界枚举：6,296 个最终状态；END1–4 条件/盒计数 0；END5/6/7 非零（2,520/430/3,148）；`0/0/0` 对照 6,296；END8–10 的低阈值状态由六条真实路线覆盖；临时伪造 END1 可达时 exit=1 | 新增不可达证据，零结果非空；恢复后 `ENDING_REACHABILITY_OK`。 |
| `sound_room_checks` 无头截图等待 | 直接 `await RenderingServer.frame_post_draw`，headless 永久挂起 | headless 分支记一条“跳过截图”断言后返回；非 headless 路径不变 | 不放松几何/音频断言；无头从“无法完成”变为可完成，且仍计一次检查。 |

`day_flow_probe` 的 Day2/Day8 替换没有降低总数：Day2 仍 4 条、Day8 仍 2 条；
`day_flow_probe` 最终 56 条。`day_flow_checks` 的 Day8 与 `ending_gallery_checks`
的真实 END7 是新增覆盖；`full_route_probe` 的尾声 ID/标题断言则覆盖 6 条真实
路线（见 §8.1）。

### Mutation A：复现“第 2 天停住”

临时把 `game.gd` 的跨日条件从 `if day < 14` 改回只允许第 1 天，并恢复 Day2 结束卡：

```text
- if day < 14:
+ if day < 2:
...
+ _vn.show_flow_end("第 %d 天结束" % day, "已从标题新档经第 1 天进入第 2 天。")
```

真实命令（两个探针各自使用独立 APPDATA）：

```bash
APPDATA="$(cygpath -w "$(pwd)/.tmp/appdata_mut_a1")" timeout 600 ./local/dl/Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path port --script res://verify/full_route_probe.gd
APPDATA="$(cygpath -w "$(pwd)/.tmp/appdata_mut_a2")" timeout 300 ./local/dl/Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path port --script res://verify/day_flow_probe.gd
```

真实失败：

```text
full_route_probe  exit=1
[full-route] FAIL: 第 2 天结束卡异常：第 2 天结束 / 已从标题新档经第 1 天进入第 2 天。
[full-route] checks=13 failures=1
FULL_ROUTE_FAILED

day_flow_probe    exit=1
[day-flow-e2e] FAIL: Event005 播完自动进入 Day3 日程
[day-flow-e2e] FAIL: Day2 结束自动播 Day3 首个事件
[day-flow-e2e] FAIL: Day3 flow 状态已切换
[day-flow-e2e] FAIL: Day3 flow 从第 0 块开始
[day-flow-e2e] FAIL: Day8 三个子流程播完后自动进入 Day9
[day-flow-e2e] FAIL: Day9 flow 状态已切换
[day-flow-e2e] checks=56 failures=6
DAY_FLOW_E2E_FAILED
```

### Mutation B：复现 stale `flow.event_node`

临时把 `_on_vn_node_changed` 改为 `pass`，让每个 VN 节点不再向 DayFlow 更新：

```text
- if _day_flow != null and _day_flow.is_active():
-     _day_flow.on_event_node(_scene_id, node_index)
+ pass
```

真实命令：

```bash
APPDATA="$(cygpath -w "$(pwd)/.tmp/appdata_mut_b1")" timeout 600 ./local/dl/Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path port --script res://verify/full_route_probe.gd
APPDATA="$(cygpath -w "$(pwd)/.tmp/appdata_mut_b3")" timeout 300 ./local/dl/Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path port --script res://verify/day_flow_probe.gd
```

真实失败：

```text
full_route_probe  exit=1
[full-route] FAIL: 第 3 天自动档保存事件 vm_EventOmeza05 节点 6
[full-route] FAIL: 第 3 天冷启动恢复到 vm_EventOmeza05 节点 6
[full-route] FAIL: 第 10 天自动档保存事件 vm_EventOmeza03 节点 5
[full-route] FAIL: 第 10 天冷启动恢复到 vm_EventOmeza03 节点 5
[full-route] checks=140 failures=4
FULL_ROUTE_FAILED

day_flow_probe（目标节点 6） exit=1
[day-flow-e2e] FAIL: 自动档保存 Event001 节点 6
[day-flow-e2e] FAIL: 冷启动恢复到 Event001 节点 6
[day-flow-e2e] checks=56 failures=2
DAY_FLOW_E2E_FAILED
```

审计发现：最初 `day_flow_probe` 用节点 4 时，这个 mutation **没有**让它失败
（`checks=56 failures=0`），因为节点 4 正是事件入口 jump 的落点；因此把目标改成
节点 6，并重新用 mutation B 验证它能红。这是审计后补强的真实断言，不是
把阈值改为更容易通过。

### Mutation 回滚与最终状态

两个 mutation 都从 `.tmp/audit_backup/` 恢复，并逐文件校验：

```text
sha256sum -c .tmp/audit_backup/before.sha
port/game/game.gd: OK
port/game/vn_screen.gd: OK
port/game/day_flow.gd: OK
NO_AUDIT_MUTATION_MARKERS
```

回滚后的真实命令与结果：

```bash
APPDATA="$(cygpath -w "$(pwd)/.tmp/appdata_finalroute")" timeout 600 ./local/dl/Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path port --script res://verify/full_route_probe.gd
APPDATA="$(cygpath -w "$(pwd)/.tmp/appdata_finaldayflow")" timeout 300 ./local/dl/Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path port --script res://verify/day_flow_probe.gd
```

```text
full_route_probe  checks=142 failures=0  FULL_ROUTE_OK  days=14 cold_starts=2
 day_flow_probe   checks=56 failures=0  DAY_FLOW_E2E_OK
```

最终全套命令：

```bash
mkdir -p .tmp/appdata_final_suite
export APPDATA="$(cygpath -w "$(pwd)/.tmp/appdata_final_suite")"
for t in scene_checks vn_click_checks minigame_checks event_rules_checks schedule_checks save_migration_checks save_recovery_checks startup_checks asset_checks audio_op_checks shop_wardrobe_checks pack_checks day_flow_checks ending_gallery_checks; do
  timeout 300 ./local/dl/Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path port "res://tests/$t.tscn"
done
python -B -X utf8 tools/port/build_event_vm.py
python -B -X utf8 tools/port/build_scenes.py
python -B -X utf8 tools/port/disasm_event_vm.py --verify
python -B -X utf8 tools/port/build_event_vm.py --verify
python -B -X utf8 tools/port/build_scenes.py --verify
python -B -X utf8 tools/port/verify_translation_sync.py --verify
python -B -X utf8 -m unittest discover -s tools/port/tests -p 'test_*.py'
```

最终全套（当前数字，逐项输出见 `docs/quality/evidence/final_suite_2026-12-05.log`）：`scene_checks` 17734/0、
`vn_click_checks` 82/0、`minigame_checks` 175/0、`event_rules_checks` 106/0、
`schedule_checks` 47/0、`save_migration_checks` 33/0、`save_recovery_checks` 12/0、
`startup_checks` 43/0、`asset_checks` 74/0、`audio_op_checks` 94/0、
`shop_wardrobe_checks` 36/0、`pack_checks` 23/0、`day_flow_checks` 50/0、
`ending_gallery_checks` 37/0；`full_route` 默认 142/0，
六条尾声路线 END5/6/7/8/9/10 分别 146/0、144/0、142/0、142/0、142/0、142/0；
核心探针 `mainline` 57/0、`op_handoff` 29/29、`gallery` 170/170、
`sound_room` 112/112。Python 的
`disasm`、`build_event_vm`、`build_scenes`、`translation_sync` 和 21 个 unittest
全部通过；生成物 `event_vm.json`/`scenes.json` 重生成前后哈希一致。

## 12. 显式缺口与已关闭卡点

1. **Event013 / Event029 / Event058**：ROM 符号表没有这三条记录，
   `event_vm.json.stats.events_missing` 显式列出；没有用 Event200+ 或文本组补位。
2. **立绘 / 事件背景 / 服装资源 id（12 月 5 日已关闭）**：`DrawFace` 4,984 处、
   `DrawBg`/`DrawEventBg` 486 处、`AddCloth`/`SetCurrentCloth` 30 处均已解析到资源：
   立绘用 ROM `0x92a68` 的 KAO 表（`index = 角色号<<4 | 表情帧`，68/68 命中 74 张
   `05_kao_rgba`）；服装用 ROM `0x925a0` 的 18 条 60 字节表（10/10 命中
   `04_chii_bust_rgba/NN_BU_*`）；背景 482 条实资源 + 4 条 `dammy_asc`，后者标
   `rom_dummy_verified` 并按原版留空。`event_vm.json` 现在 `chi_unknown=0`、
   `resolution:"unknown"` 为 0。下文“唯一候选 `0x731a04`”是 12 月 2 日未找到
   KAO 表时的历史记录，已被 `0x92a68` 表推翻。
3. **AddChiParam（已关闭，12 月 2 日）**：`AddChiParam0/1/2/3`、`Down`、`Data0/1/2/3`、
   `DataDown` 的 VM body（符号索引 204–213）只调用 `PlaySound`、`DrawChiWindow`、
   `Print`（文本 id 184–193），不读写 global-41 属性槽；真正的属性变更是紧邻的
   `AddParam(channel,value)`，channel 0/1/2 映射 intelligence/trust/affection，
   value 为有符号 16 位。数据里 105 条 stat、236 条 cosmetic；每条 cosmetic 都带
   按 body 顺序展开的事件，运行时实际播放 SE、记录 DrawChi pose、打开 Chi 窗口
   并显示 Print 文本。10 个 helper 定义全部 `body_events_verified`、unknown=0；
   `S10` 缺失显式标 `missing_asset`，DrawChi pose 显式标 `pose_only`。
4. **文本 id 0 / 9109+**：`0` 是空/占位文本，`9109+` 超出 refs；数据里已
   `status:"unknown"`，没有编造。
5. **全 14 天自然路线与尾声**：`full_route_probe.gd` 已从新档连续走通
   Day1–Day14，包含 Day8 三个子流程、Day3/Day10 两次中途冷启动和第 14 天
   结束卡；没有缺失的日/flow。END5/6/7/8/9/10 六条尾声已由真实控制器路线
   分别记录；END1–4 不是注册表/比较符缺口，而是 shipped 14 天内容不可达
   （严格上界枚举：最终 6,296 个状态、最高总和 51 但最大总和状态为
   `13/15/23`、没有任何 `17/17/17`；END4 的 `flag_29` 唯一 setter 依赖无 setter
   的 `flag_18`），已按 out of scope 记录，详见 §8.1。没有伪造 day15 内容。
