# port/ — Godot 4 引擎验证工程（P1 spike）

这一轮只做两件事的实证：**引擎能不能出手机级画面**、**超分能不能出可评判的图**。
不含剧情、小游戏、全量导入。

## 环境（实测）

| 项 | 实测值 |
| --- | --- |
| Godot | 4.7.2.stable.official.ed1daf0bf（`Godot_v4.7.2-stable_win64.exe`） |
| 渲染器 | `gl_compatibility`（Compatibility / OpenGL 3.3，AMD Radeon 780M） |
| 截图分辨率 | 2400×1080（横屏手机级），由 `SubViewport` 独立渲染后读回 |
| 字体 | `fonts/NotoSansSC-VF.ttf`（Noto Sans SC 变量字体，38px） |
| JDK / SDK | Temurin 21.0.12 / Android SDK 36.1（build-tools 36.0.0，platform android-36） |
| 导出模板 | `Godot_v4.7.2-stable_export_templates.tpz`（1.28 GB，只取 android_debug/release.apk） |

## 跑起来

```bash
# 首次：导入资源（无头即可，不需要窗口）
Godot_v4.7.2-stable_win64_console.exe --headless --path port --import

# 出帧：窗口会闪一下，脚本自己截图并退出
Godot_v4.7.2-stable_win64_console.exe --path port --resolution 1200x540
# -> port/screenshots/frame_2400x1080.png
```

`main.gd` 用 `SubViewport(2400×1080)` 独立渲染，所以窗口大小不影响出图分辨率。

## Android 导出（已实测成功）

```bash
Godot_v4.7.2-stable_win64_console.exe --headless --path port \
    --export-debug "Android" build/chobits-port-debug.apk
```

实测结果：

- `package: com.chobits.port  versionCode=1  versionName=0.1  minSdk=24  targetSdk=36`
- 42.6 MB（arm64-v8a + debug 模板），`apksigner verify` 通过，已签名
- APK **不入库**（`.gitignore` 已排除 `port/build/`）

两个必须知道的坑（都是本轮踩到的）：

1. **首次导出报错**：`导出 Android 版本需要 ETC2/ASTC 纹理压缩格式`。
   修复 = `project.godot` 里 `rendering/textures/vram_compression/import_etc2_astc=true`。
   这不是环境问题，是工程配置项，已写进工程。
2. **AAB 需要 Gradle 构建**（`gradle_build/use_gradle_build=true` + android build template），
   当前用的是 prebuilt 模板，只能出 APK。要上 Google Play 再开 Gradle，本轮没做。

## 素材与超分

真素材来源：`local/port/vram.bin` + `pal.bin`（BizHawk 在小游戏画面上 dump；当时的 `local/full-qa/mg/n18.state`
已在 2026-11-28 清理，截图 `n18.png` 与两份 bin 保留，重建方式见验收矩阵 §5.1），
由 `tools/port/extract_bg.py` 还原 BG 层。

```bash
python tools/port/extract_bg.py --vram local/port/vram.bin --pal local/port/pal.bin \
    --cnt 0x1f03 --out port/art/bg_classroom_1x.png --crop-to-content

python tools/port/upscale.py --in port/art/bg_classroom_1x.png \
    --out port/art/bg_classroom_4x.png --compare port/art/compare_bg_classroom.png \
    --label "..." --crop 60,30,50,40
```

算法：`cv2.dnn_superres` + **EDSR_x4**（TensorFlow 模型，CPU 推理）。
模型下载：`https://github.com/Saafke/EDSR_Tensorflow/raw/master/models/EDSR_x4.pb`（37 MB）。

实测耗时（CPU，单张）：

| 输入 | 输出 | 耗时 |
| --- | --- | --- |
| 160×120 | 640×480 | 2.49 s |
| 240×160 | 960×640 | 5.15 s |
| 640×480 | 2560×1920 | 55.4 s |
| 960×640 | 3840×2560 | 116.4 s |

耗时随像素数近似线性增长。

## 实测结论（判据见 docs/plans/2026-11-28-port-v2.md §10）

1. **中文在 1080p 是真矢量**：38px Noto Sans SC 在 1620 宽的对话框里自动折行三行，
   放大 1:1 看笔画边缘是抗锯齿曲线，没有点阵方块。截图 `screenshots/frame_2400x1080.png`。
2. **九宫格对话框可用**：96×96 素材 + 28px margin 拉到 2120×300，圆角与描边无拉伸伪影。
3. **EDSR 对像素画偏软**：窗框、线稿这类硬边被"水彩化"，4× 结果观感比最近邻"高级"但**不如原版锐利**。
   → 支持「PS2 原素材优先」，B 级应换 anime 向模型（Real-ESRGAN anime / waifu2x）而不是 EDSR。
   证据 `art/compare_bg_classroom.png`（左=最近邻 baseline，右=EDSR）。
4. **场景可见区实测是 160×120，不是 240×160**：BG0 只绘制画面中间一块，其余索引为 0（透明）。
   1080p 满高需要 1440×1080 → 相当于 9× 于原始素材，单张要 16× 推理再降采样。

## 多算法对比（本轮新增）

⚠️ EDSR 那条线已被取代：它对像素画的硬边会"水彩化"。现在按同一素材、同一判据跑多个候选：

```bash
python tools/port/upscale_bench.py --in port/art/bg_classroom_1x.png --out-dir port/art/bench   --edl local/dl/EDSR_x4.pb   --waifu2x "<dir>/waifu2x-ncnn-vulkan.exe"   --realcugan "<dir>/realcugan-ncnn-vulkan.exe"   --dialog-crop 30,76,100,34 --detail-crop 52,10,46,26
```

外部依赖（二者都是免安装 zip，解压即用，需要 Vulkan 设备）：

- waifu2x-ncnn-vulkan 20220728：`https://github.com/nihui/waifu2x-ncnn-vulkan/releases/download/20220728/waifu2x-ncnn-vulkan-20220728-windows.zip`
- realcugan-ncnn-vulkan 20220728：`https://github.com/nihui/realcugan-ncnn-vulkan/releases/download/20220728/realcugan-ncnn-vulkan-20220728-windows.zip`

产物：

| 文件 | 内容 |
| --- | --- |
| `art/bench/compare_main.png` | 6 格总览（最近邻/Lanczos/EDSR/waifu2x×2/Real-CUGAN），每格标素材·倍数·算法·耗时·真跑/降级 |
| `art/bench/crop_detail.png` | 天花板与窗框高频区，4× 后再放大 3× 看像素台阶 |
| `art/bench/crop_dialog.png` | 对话框覆盖区（1× 坐标 x30 y76 100×34） |
| `art/bench/compare_1080p*.png` | EDSR 链 vs waifu2x 链的 1:1 成品裁切 |
| `art/bench/metrics.json` | lap_var / grad_p99 / flat_frac / ringing / 耗时 |

实测（GPU，单张 160×120）：

| 候选 | 耗时 | grad_p99 | ringing |
| --- | --- | --- | --- |
| nearest（降级） | 0.00 s | 299.7 | 0.004（锐度来自方块） |
| lanczos（降级） | 0.00 s | 176.0 | 0.028 |
| EDSR_x4 | 2.44 s | 243.1 | 0.015 |
| waifu2x cunet -n0 | 0.93 s | 331.0 | 0.009 |
| **waifu2x upconv_7 anime -n0** | **0.68 s** | **356.7** | 0.010 |
| Real-CUGAN se -n-1 | 0.78 s | 331.1 | 0.013 |

1080p 全链（4× → 4× → 面积降采样到 1440×1080）：EDSR 58 s/张 vs **waifu2x anime 2.7 s/张**，
对话框区 grad_p99 160.0 → **312.0**。`art/bg_classroom_hd.png` 与 `screenshots/frame_2400x1080.png` 已换成新链产物。

判据与结论见 `docs/plans/2026-11-28-port-v2.md` §10.7：硬边保留 ✅、无塑料感/光晕 ✅、细节密度实质增加 ❌（超分无法创造信息）。
