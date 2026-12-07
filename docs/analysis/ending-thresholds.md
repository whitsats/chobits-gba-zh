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
