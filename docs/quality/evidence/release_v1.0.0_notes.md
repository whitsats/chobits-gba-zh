GBA《ちょびっツ ～アタシだけのヒト～》Godot 4 移植工程 v1.0.0。

## 本版要点

- **十个结局全部可达（10/10）**。结局判定取自 `port/data/event_vm.json` 中 10 个 END 块的 VM 指令，不再依赖攻略转述。
- **阈值修正**：比较 opcode `0x27` 在原版是严格「大于」（`cmp` + `ble`），此前按「大于等于」解码会让相邻路线互相顶替、看起来只剩 6 个结局。`0x24/0x25/0x26` 一并对齐。
- **补齐成长来源**：Day2 早操 `vm_Event300` 的 `AddParam(0,2)`/`AddParam(0,1)` 加知能；Day2–Day14 的 `vm_DailyTraining` 三项 +5 或休息。
- **`flag_18` 定位**：`vm_Event017` R-function 节点 16 的原版 `SetEventFlag(18,1)`（`0x0f68a`）。
- 验收：`ENDING_ROUTES_OK (10/10)`、画廊 10/10、边界用例 32/32、`scene_checks` 18,516 条断言、21 个无头套件 + 2 个端到端探针全绿；APK 329 条目 / 0 内嵌贴图 / 11 个 JSON 与磁盘一致。
- 真机复跑：逐案 checks、成长、事件写入与 `flag_18` 计数与 PC 完全相同；正式包另做「新建记录 → 跳过 OP → 序章 300 节点 → Day1」启动冒烟，无脚本错误。

## 附件

| 文件 | 大小 | SHA-256 |
| --- | --- | --- |
| `chobits-gba-port-v1.0.0.apk` | 118,101,271 B | `5455e2b16cb80b5b863f5f333b19b490331ea31ac1ebe300d939fc6ac5ddc8dd` |
| `chobits-gba-port-v1.0.0-src.zip` | 24,365,882 B | `c07ed5d1e78f2b627417baca85896c55b48490b0e479ecafc0e5b39e5aaddc95` |

APK 只含代码、场景、JSON 清单、63 条音频与图标，不含 1,925 张贴图；贴图包（`chobits_assets.pck`，658,439,972 B，SHA-256 `2fd6e6a8db3f445a4d88cca8c97d710f4bc3f176db24fe603c839333c92f5d1d`）属于 ROM 派生素材，不随 release 分发，按仓库文档用自己的素材重建。

源码包取自 `4b520c3`（含 `tools/qa/`、干净 clone 起步说明与验证留档）。APK 未变，哈希与真机验收包逐字节一致。

## 安装（安卓）

```bash
adb install -r chobits-gba-port-v1.0.0.apk
adb push chobits_assets.pck /sdcard/Android/data/com.chobits.chii/files/
```

包名 `com.chobits.chii`，应用名「人形电脑天使心」。桌面端可直接用 Godot 4.7.2 打开 `port/project.godot`；干净 clone 第一次运行前先 `--import`。

## 说明

仓库不含日版 ROM、ROM 直采贴图/音频与译稿全文。重建素材与导出预设的过滤器说明见 `port/README.md`；结局阈值与成长来源见 `docs/ending-thresholds.md`；干净 clone 的十结局验证见 `docs/quality/evidence/clean_clone_verify_2026-12-07.log`。
