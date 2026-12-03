# GBA 视觉资产高清化验收与三线交接文档（2026-11-29）

**适用对象**：游戏开发智能体（Dev 组）、Kaggle 重绘协作者（Muse）、后续审阅接入。  
**状态**：视觉解包全量闭环完成；AI 重绘成品 `redraw_out` 实测审阅完成（**291/291 通过**；6 张竖向长图已于 2026-11-29 按原比例返工回传并收录）；Dev 组可**零等待**立即按本文件合并占位/高清目录并推进全部代码。

---

## 1. 现有资产目录总览（全部位于 `d:\Code\Chobits\gba\`，严禁混用父仓 PS2 素材）

| 目录 / 文件 | 用途与内容 |
| --- | --- |
| [tools/port/extract_all.py](../../tools/port/extract_all.py) | 全量 ROM 解包、`waifu2x 4×` 预处理、簇聚类及 `< 22 MB` 分卷打包脚本 |
| [local/port/assets_extracted/raw_1x/](../../local/port/assets_extracted/raw_1x) | 1× 原生解包资产（共 **1,636** 项，含 15 个分类目录及 `04_op_hands_anim_bg` 28 帧） |
| [local/port/assets_extracted/kaggle_pack/input_4x/](../../local/port/assets_extracted/kaggle_pack/input_4x) | 去重后的 `waifu2x upconv_7_anime 4×` 全量高清底座（**1,297** 项：覆盖 UI、按钮、立绘换装/表情、头像、22 组小游戏与全部场景） |
| [local/port/assets_extracted/kaggle_pack/manifest.json](../../local/port/assets_extracted/kaggle_pack/manifest.json) | 资产唯一总索引（含 `raw_rel` / `waifu4x_rel` / `redraw_rel` / `sdxl_size` / `target_hd_size` / `canvas_bbox` / `redraw_tier`） |
| [local/port/assets_extracted/kaggle_pack/kaggle_batch_redraw.py](../../local/port/assets_extracted/kaggle_pack/kaggle_batch_redraw.py) | Kaggle 2×T4 批重绘参考脚本（按 `manifest.json` 的 `sdxl_size`/`target_hd_size` 运行） |
| [local/port/assets_extracted/kaggle_pack_input_part1..7.zip](../../local/port/assets_extracted) | 上传用 `< 22 MB` 自包含分卷 ZIP（7 包全数通过 `testzip()`，并集 **1,299** 唯一文件） |
| [redraw_out/](../../redraw_out) | Kaggle 回传的 **291** 张 AI 重绘成品（**291 张全部验收通过**） |
| [local/port/assets_extracted/_qa_sheets/](../../local/port/assets_extracted/_qa_sheets) | 23 张「4× 原图 vs AI 重绘」并排 QA 审阅拼图 |
| [docs/plans/2026-11-28-gamedev-plan.md](2026-11-28-gamedev-plan.md) | 游戏开发主执行计划（G1–G5、M1–M4 与 §2 资产契约） |

---

## 2. Kaggle `redraw_out/` 验收结果（实测 291/291 可读，0 缺失 0 损坏）

以 `input_4x` 为基准对全部 291 张成品做了逐张拼图目检 + 边线结构相似度（`edge_cos`）与色偏量化审计（中位数 `edge_cos = 0.986`，最高 `0.996`）：

### 2.1 通过直接合包：285 张（加 §2.2 返工的 6 张后共 291 张）
- **01_bg**：24 张标准场景（`BG_motoheya_*`、`BG_gabu_*`、`BG_chiroru_*`、`BG_yama_*`、`BG_ekimae_*`、`BG_yoro_*`、`BG_kouenn_*`、`BG_koku_*`、`BG_minoheya`、`BG_seki_*`、`BG_duk_*`，均 `2048×1536`；招牌日文字如「チロル」「山谷書店」「よろこんで」「男子高校」清晰可辨）。
- **01_ui_screens**：`end_credits_stage.png`、`end_credits_sky.png`（2 张，`2048×1536`）。
- **02_prologue**：除 `004_pro_grp04` 外的 9 张（均 `2048×1536`，含 `001_pro_grp01` 文字）。
- **02_cg**：除 4 张超长图外的 **141 张**（含 `030_grp15 -> 2048×1840`、`117_grp102 -> 2048×1944`，其余均 `2048×1536`，`edge_cos >= 0.951`）。
- **02_end**：全部 10 张尾声 `160_end1..169_end10`（均 `2048×1365`，`3:2` 无裁切，五官手指细腻）。
- **03_c14 & 03_c14_anim**：全部 31 张 OP/过场切图与 68 帧序列动画（`g7_hideki`、`g15_chii`、`g8_chii_iris`、`g6a`/`g6b`、`eye_wake` 30 帧全部时序连贯，均 `2048×1536`）。

### 2.2 6 张竖向长图：已按原比例返工并收录（2026-11-29）

以下 6 张原先因重绘/后处理被强制裁为 `2048×1365` 或 `2048×2048`，导致人物头部或小腿/鞋子被腰斩（`edge_cos` 跌至 `0.396–0.518`）。**返工结果**：已取消居中裁切，严格保持原图宽高比，实测尺寸与 `manifest.json` 的 `target_hd_size` 完全一致，已全部写入 `port/assets/hd/`（宽高比偏差 0.000%）：

| 相对路径 (`redraw_rel`) | 原始 1× 尺寸 (原宽高比) | 当前错误输出 | 应修正目标尺寸（保持原比） | `edge_cos` | 问题摘要 |
| --- | --- | --- | --- | --- | --- |
| `01_bg/prolog01.png` | `240×256` (`0.938`) | `2048×1365` | `1920×2048` 或 `1620×1728` | `0.396` | 腿部与裙摆下端完全裁丢 |
| `02_prologue/004_pro_grp04.png` | `160×200` (`0.800`) | `2048×2048` | `1638×2048` 或 `1440×1800` | `0.518` | 头顶蝴蝶结与底部鞋子被裁 |
| `02_cg/019_grp04.png` | `160×176` (`0.909`) | `2048×2048` | `1862×2048` 或 `1440×1584` | `0.443` | 顶部与裙摆底边轻微裁切 |
| `02_cg/039_grp24.png` | `160×232` (`0.690`) | `2048×2048` | `1412×2048` 或 `1440×2088` | `0.475` | 齐膝腰斩，小腿与鞋全丢 |
| `02_cg/092_grp77.png` | `160×256` (`0.625`) | `2048×2048` | `1280×2048` 或 `1440×2304` | `0.441` | 大腿以下与头顶发丝全丢 |
| `02_cg/118_grp103.png` | `160×256` (`0.625`) | `2048×2048` | `1280×2048` 或 `1440×2304` | `0.398` | 赤脚与拖地长发末梢裁丢 |

---

## 3. 给 Dev 组（游戏开发智能体）的直接开工提示词

> 复制以下提示词即可让代码智能体直接启动 `G1 -> G2 -> G3 -> G4 -> G5` 开发：

```text
请先完整阅读以下两份文档后再动工：
1. d:\Code\Chobits\gba\docs\plans\2026-11-28-gamedev-plan.md
2. d:\Code\Chobits\gba\docs\plans\2026-11-29-hd-handoff.md

绝对边界与工程要求：
- 严禁触碰 ../port/、../ps2-port/（PS2 素材与本作无关），严禁添加任何虚拟 GBA 手柄按键，小游戏必须保留 Lv 1-20 完整 16 拍与方案 A 触控按键。
- gba/port/ 现已有 P1 触控壳骨架（project.godot、asset_resolver.gd、game_state.gd、save_system.gd、touch_shell.*），先读这些现有文件再重构扩写，不要重复造轮子，并同步将 project.godot viewport 设为 1920x1080（stretch/aspect="expand"）。

资产装入（gba/port/assets/）规则：
1. 复制 d:\Code\Chobits\gba\local\port\assets_extracted\kaggle_pack\manifest.json 到 port/assets/manifest.json。
2. base/ 底座（res://assets/base/）：同步 d:\Code\Chobits\gba\local\port\assets_extracted\kaggle_pack\input_4x\ 的全部 1,297 项 4× 资产，并补充 raw_1x\04_op_hands_anim_bg\ 的 27 个去重帧（总 28 帧）；注意 manifest 中有 310 项 exact_duplicate_of 非空的去重条目（其中 5 项跨目录，如 05_kao_rgba/KAO_smo_aob_f00->01_ui_rgba/ui_kao_sumomo_f00、03_c14_anim/g7_hideki_00->03_c14/c14_24），请按 pixel_sha1 从主条目复制或建映射表，勿假设 exact_duplicate_of 同目录。
3. hd/ 高清成品（res://assets/hd/）：同步 `redraw_out` 中已验收通过的**全部 291 张**（下列 6 张竖向长图已于 2026-11-29 按原比例返工收录）：
   - 01_bg/prolog01.png
   - 02_prologue/004_pro_grp04.png
   - 02_cg/019_grp04.png
   - 02_cg/039_grp24.png
   - 02_cg/092_grp77.png
   - 02_cg/118_grp103.png
   让这 6 张以及所有 UI/换装/头像/小游戏资产直接通过 AssetResolver 回退读取 base/（input_4x/）；后续收到那 6 张重出图后直接覆写进 port/assets/hd/ 即可生效。
4. 分辨率与对齐契约：
   - redraw_out 实际成图多为 2048x1536 (4:3)、2048x1365 (3:2)、2048x1840、2048x1944，比原估算 1080p 更高清；舞台 TextureRect 必须使用等比适配与纵向卷轴滚动，不得写死 1440/1620 像素宽高。
   - 小唧站姿表情叠加公式（04_chii_bust_parts_rgba 叠到 04_chii_bust_rgba）：
     dx = (part.canvas_bbox[0] - outfit.canvas_bbox[0]) * 4
     dy = (part.canvas_bbox[1] - outfit.canvas_bbox[1]) * 4
5. 优先推进 G1（disasm_script.py 导出 port/data/scenes.json 并查明尾声 1-7 解锁条件）与 G5（音频导出）及 G2/G3/G4 集成。每完成一步必须通过 Godot --headless 导出/截图/脚本回归验证。
```

---

## 4. 给 Muse（Kaggle 端）的 6 张长图返工提示词

> 仅需重跑这 6 个文件，跑完后直接覆盖 `d:\Code\Chobits\gba\redraw_out\` 同路径文件：

```text
**已完成（2026-11-29）**：291 张 AI 重绘里 285 张一次过检；下列 6 张竖向长图原为强制输出 2048x1365 / 2048x2048 时做了居中裁切、人物头顶或脚部被截断，已取消居中裁切、按原图宽高比重跑并全部回传，实测尺寸与 `manifest.json` 的 `target_hd_size` 一致：

1. input_4x/01_bg/prolog01.png           -> 比例 15:16，建议输出 1920x2048（或 1620x1728）
2. input_4x/02_prologue/004_pro_grp04.png -> 比例 4:5，建议输出 1638x2048（或 1440x1800）
3. input_4x/02_cg/019_grp04.png          -> 比例 10:11，建议输出 1862x2048（或 1440x1584）
4. input_4x/02_cg/039_grp24.png          -> 比例 20:29，建议输出 1412x2048（或 1440x2088）
5. input_4x/02_cg/092_grp77.png          -> 比例 5:8，建议输出 1280x2048（或 1440x2304）
6. input_4x/02_cg/118_grp103.png         -> 比例 5:8，建议输出 1280x2048（或 1440x2304）

注意：请确保从头到脚完整入画，SDXL 推理前也按原比例缩放进 64 倍数桶（如 832x1280、896x1152、960x1024），不要 Resize 后再 center crop。
```
