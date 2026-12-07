# 结局判定阈值审计（原版 ROM ↔ 移植实现）

由 `tools/port/audit_ending_thresholds.py` 生成；该脚本直接读 ROM、`event_script_disasm.json` 与 `event_vm.json`，任一不一致即退出非零。

## 原版比较操作码（0x08093690 处理器表实读）

| opcode | handler | 指令 | 语义 |
| --- | --- | --- | --- |
| 0x24 | 0x08006894 | `cmp r1,r4; bne` | `==` |
| 0x25 | 0x08006960 | `eor/rsb/orr; lsr #31` | `!=` |
| 0x26 | 0x08006a34 | `cmp r1,r4; bge` | `<` |
| 0x27 | 0x08006b00 | `cmp r1,r4; ble` | `>`（严格大于） |
| 0x28/0x29 | 0x0800a068 | 默认 stub | 不是比较指令 |

结论：VM 没有 `>=`/`<=` 比较操作码。ending 函数实际只出现 `0x24` 与 `0x27`，所以任何“≥”都只能是解码错误。

## 移植侧实现

- `port/data/event_vm.json` 的 `endings` 是同一组比较的表达式树（`flag`/`stat`/`const` + `>`/`==`）。
- `port/game/ending_registry.gd` 读这些条件，`port/game/event_runner.gd::vm_condition_met` 用 `_vm_compare` 求值，支持 `>` 与 `==`，不做阈值重写。
- `port/verify/device_routes_runner.gd` 的 `BOUNDARY_ROWS` 在 N 与 N+1 各跑一次真实注册表，验证严格边界。

## 每个结局的原子条件（去重）

### END1

| 字段 | 比较 | 阈值 | 原版地址 |
| --- | --- | --- | --- |
| flag[101] | `==` | 1 | 0x2d8b7 |
| flag[89] | `==` | 1 | 0x2d911 |
| trust | `>` | 9 | 0x2d9ce |
| intelligence | `>` | 9 | 0x2d9d5 |
| affection | `>` | 9 | 0x2d9dd |
| flag[29] | `==` | 1 | 0x2d93e |
| trust | `>` | 22 | 0x2d945 |
| intelligence | `>` | 17 | 0x2d96f |
| affection | `>` | 17 | 0x2d977 |
| trust | `>` | 17 | 0x2d968 |
| intelligence | `>` | 22 | 0x2d983 |
| intelligence | `>` | affection | 0x2d98a |
| intelligence | `==` | affection | 0x2d991 |
| affection | `>` | 22 | 0x2d9a9 |
| affection | `>` | intelligence | 0x2d9b0 |

### END2

| 字段 | 比较 | 阈值 | 原版地址 |
| --- | --- | --- | --- |
| flag[101] | `==` | 1 | 0x2d8b7 |
| flag[89] | `==` | 1 | 0x2d911 |
| trust | `>` | 9 | 0x2d9ce |
| intelligence | `>` | 9 | 0x2d9d5 |
| affection | `>` | 9 | 0x2d9dd |
| flag[29] | `==` | 1 | 0x2d93e |
| trust | `>` | 22 | 0x2d945 |
| intelligence | `>` | 17 | 0x2d96f |
| affection | `>` | 17 | 0x2d977 |
| trust | `>` | 17 | 0x2d968 |
| intelligence | `>` | 22 | 0x2d983 |
| intelligence | `>` | affection | 0x2d98a |
| intelligence | `==` | affection | 0x2d991 |

### END3

| 字段 | 比较 | 阈值 | 原版地址 |
| --- | --- | --- | --- |
| flag[101] | `==` | 1 | 0x2d8b7 |
| flag[89] | `==` | 1 | 0x2d911 |
| trust | `>` | 9 | 0x2d9ce |
| intelligence | `>` | 9 | 0x2d9d5 |
| affection | `>` | 9 | 0x2d9dd |
| flag[29] | `==` | 1 | 0x2d93e |
| trust | `>` | 22 | 0x2d945 |
| intelligence | `>` | 17 | 0x2d96f |
| affection | `>` | 17 | 0x2d977 |
| trust | `>` | 17 | 0x2d968 |
| intelligence | `>` | 22 | 0x2d983 |
| intelligence | `>` | affection | 0x2d98a |
| intelligence | `==` | affection | 0x2d991 |
| affection | `>` | 22 | 0x2d9a9 |
| affection | `>` | intelligence | 0x2d9b0 |

### END4

| 字段 | 比较 | 阈值 | 原版地址 |
| --- | --- | --- | --- |
| flag[101] | `==` | 1 | 0x2d8b7 |
| flag[89] | `==` | 1 | 0x2d911 |
| trust | `>` | 9 | 0x2d9ce |
| intelligence | `>` | 9 | 0x2d9d5 |
| affection | `>` | 9 | 0x2d9dd |
| flag[29] | `==` | 1 | 0x2d93e |
| trust | `>` | 22 | 0x2d945 |
| intelligence | `>` | 17 | 0x2d96f |
| affection | `>` | 17 | 0x2d977 |

### END5

| 字段 | 比较 | 阈值 | 原版地址 |
| --- | --- | --- | --- |
| flag[101] | `==` | 1 | 0x2d8b7 |
| flag[89] | `==` | 1 | 0x2d911 |
| trust | `>` | 9 | 0x2d9ce |
| intelligence | `>` | 9 | 0x2d9d5 |
| affection | `>` | 9 | 0x2d9dd |
| flag[29] | `==` | 1 | 0x2d93e |
| trust | `>` | 22 | 0x2d945 |
| intelligence | `>` | 17 | 0x2d96f |
| affection | `>` | 17 | 0x2d977 |
| trust | `>` | 17 | 0x2d968 |

### END6

| 字段 | 比较 | 阈值 | 原版地址 |
| --- | --- | --- | --- |
| flag[101] | `==` | 1 | 0x2d8b7 |
| flag[89] | `==` | 1 | 0x2d911 |
| trust | `>` | 9 | 0x2d9ce |
| intelligence | `>` | 9 | 0x2d9d5 |
| affection | `>` | 9 | 0x2d9dd |

### END7

| 字段 | 比较 | 阈值 | 原版地址 |
| --- | --- | --- | --- |
| flag[101] | `==` | 1 | 0x2d8b7 |
| trust | `>` | 6 | 0x2d9f0 |
| intelligence | `>` | 6 | 0x2d9f7 |
| affection | `>` | 6 | 0x2d9ff |

### END8

| 字段 | 比较 | 阈值 | 原版地址 |
| --- | --- | --- | --- |
| flag[101] | `==` | 1 | 0x2d8b7 |
| flag[89] | `==` | 1 | 0x2d911 |
| trust | `>` | 9 | 0x2d9ce |
| intelligence | `>` | 9 | 0x2d9d5 |
| affection | `>` | 9 | 0x2d9dd |
| flag[29] | `==` | 1 | 0x2d93e |
| trust | `>` | 22 | 0x2d945 |
| intelligence | `>` | 17 | 0x2d96f |
| affection | `>` | 17 | 0x2d977 |
| trust | `>` | 17 | 0x2d968 |
| trust | `>` | 6 | 0x2d9f0 |
| intelligence | `>` | 6 | 0x2d9f7 |
| affection | `>` | 6 | 0x2d9ff |
| trust | `>` | 2 | 0x2da12 |
| intelligence | `>` | 2 | 0x2da19 |
| affection | `>` | 2 | 0x2da21 |

### END9

| 字段 | 比较 | 阈值 | 原版地址 |
| --- | --- | --- | --- |
| flag[101] | `==` | 1 | 0x2d8b7 |
| trust | `>` | 6 | 0x2d9f0 |
| intelligence | `>` | 6 | 0x2d9f7 |
| affection | `>` | 6 | 0x2d9ff |
| trust | `>` | 2 | 0x2da12 |
| intelligence | `>` | 2 | 0x2da19 |
| affection | `>` | 2 | 0x2da21 |

### END10

| 字段 | 比较 | 阈值 | 原版地址 |
| --- | --- | --- | --- |
| flag[101] | `==` | 1 | 0x2d8b7 |
| trust | `>` | 6 | 0x2d9f0 |
| intelligence | `>` | 6 | 0x2d9f7 |
| affection | `>` | 6 | 0x2d9ff |
| trust | `>` | 2 | 0x2da12 |
| intelligence | `>` | 2 | 0x2da19 |
| affection | `>` | 2 | 0x2da21 |

## 日数与尾声选择

- ending 函数本身不读天数；进入尾声由 Day15 流程决定，`day15` 无附加条件。
- 尾声选择只有两项（Select：文本 8851「家电就是家电」/ 8852「没法只当成家电」，0x2d639）；选项 0 执行 `SetEventFlag 101,1`，选项 1 不设 flag，没有数值阈值或第三项。
- `flag_29` 来自 Event026（0x13a39），`flag_89` 来自 Event078/Event079（0x289d7/0x2905c），`flag_18` 来自 Event017 R-function 选项 1（0xf5c9 链）。

## 早操/育成成长与 flag_18 来源（原版 ↔ 移植 ↔ 运行验证）

### 早操：Event300（第 2 天日程首个事件）

| 原版 | 位置 | 效果 | 移植 |
| --- | --- | --- | --- |
| `ViewExercisesWithLevel(1,2)` | Event300 `0x0b3a0` | 早操小游戏（结果只影响 `IsExercisesGood` 的跳舞/台词，不加属性） | `vm_Event300` node 164 `minigame`，真实 MinigameEngine |
| `AddParam(0,2)` | Event300 `0x0b31a` | 知能 +2（选项 0「答对了」） | `vm_Event300` node 148 `set stat=intelligence delta=2` |
| `AddParam(0,1)` | Event300 `0x0b43a` | 知能 +1（选项 2 的追加奖励） | `vm_Event300` node 182 `set stat=intelligence delta=1` |
| `AddOmezaEmotion` | Event300 `0x0ae52` | 无参数；移植按符号名推断感情 +1（`inferred_from_name`，未在 ROM 内找到数值写入） | `vm_Event300` node 18 `set stat=affection delta=1` |

写入链：`port/game/vn_screen.gd::_effects_settled` → `port/game/event_runner.gd::apply_effects` →
`port/game_state.gd::apply_event_effects`（`_add_stat_to` 前后取值并发出 `stat_added` 信号）。
`port/verify/full_route_probe.gd` / `device_routes_runner.gd` 订阅该信号，逐次打印
`[route-stat-write] scene=… key=… delta=… before=… after=…`。

### 育成：Day2–Day14 每日开头（移植层补充）

原版 ROM 的 `Morning`/`EventOmeza01–05` 没有 `AddParam` 属性写入；为了让 10 个结局在
14 天内可达，移植在每天日程开头插入 `vm_DailyTraining`（`tools/port/build_event_vm.py:1291`，
场景定义 `tools/port/build_scenes.py:678`）：三项训练各 +5，或休息 +0。
运行日志以 `[route-growth] scene=vm_DailyTraining choice=… before=… after=…` 记录。
第 1 天（`vm_day01_flow`）按原版没有早操/育成，直接 `Event000`；旧的 `day1_morning`
（+3 选项、小游戏→地图）只是旧入口的备用场景，不在新游戏主流程上。

### flag_18：Event017 R-function

| 原版 | 位置 | 效果 | 移植 |
| --- | --- | --- | --- |
| `SetEventFlag(18,1)` | Event017 R-function 节点 16，`0x0f68a` | 置 `flag_18` | `port/data/event_vm.json` `Event017_rfunc` node 16 `flag=flag_18` |

写入链：Event017 选项 1 → `SetRFunc` 续体 `vm_Event017_rfunc` → `set flag` 节点 →
`GameState.add_flag`（发出 `flag_added` 信号）。运行日志：`[route-flag] scene=vm_Event017_rfunc
option_set_flag_18 source=GameState.add_flag`。

### 敏感度（同一真实路线，只改一个来源）

| 来源 | 路线 | 正常结果 | 拿掉来源 | 恢复 |
| --- | --- | --- | --- | --- |
| 育成 +5 | end7（`CASE_STAT=total`） | `166_end7`，`training_growth=+25` | `CASE_TRAIN=rest`（`training_growth=+0`）→ `168_end9` | 恢复 `CASE_TRAIN=balanced` → `166_end7` |
| `flag_18` | end4（`CASE_FLAG18=1`） | `163_end4`，`flag18_writes=1` | 去掉 `CASE_FLAG18` → `162_end3` | 恢复 `CASE_FLAG18=1` → `163_end4` |

（`CASE_TRAIN=rest` 的 end1 路线会掉到无结局可匹配，说明 +5 育成是 END1 数值门槛的必要来源；
end7→end9 的翻转是更清晰的同路线对照。）
