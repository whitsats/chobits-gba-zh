# 主线小游戏（起床体操 / 模仿按键）QA 工具

## 进入（已验证）
tools/qa/minigame-play.lua
  载入 local/full-qa/f1-f1-d05-044-new-day.state，循环 press("A",5,70)
  直到 DISPCNT==0x1b40。Lv 1 画面：左侧竖向量表、右上 "Lv 1"、
  台词「起床体操／开始吧～！」「模仿看看吧！」。

## 读屏调研结论（tools/qa/mg-probe2.lua、tools/qa/vb-test.lua）
1. 本机 BizHawk 没有 client.getVideoBuffer（vb-test.log: hasGetVideoBuffer=nil），
   无法直接取帧缓冲像素。
2. OAM 与 Palette 在 GBA 上是只写区：memory.read_u16_le(i,"OAM") 每次读出的值都不同
   （mg-probe2.log 里 oam=true 每一采样都变），不能当作画面内容使用。
3. VRAM 可读。逐 0x1000 块做 u16 签名比对（mg-probe2.log）显示：
   只有 0x09000（BG 字符数据）、0x15000、0x16000 会随帧变化；
   BG0/BG1 的 tilemap（0xF800/0xF000）在底部提示带（tile 行 15–19）恒为空白。
   => 提示图标与底部文字是 OBJ（精灵）层，靠 OAM 定位，而 OAM 不可读。
4. tools/qa/mg-screen.lua 是把 BG tilemap+字符数据解码成 BMP 的实验渲染器，
   输出的 mgs-bg0..3.png 是噪声，尚未校准，不能作为读屏依据。

## 因此
「读屏→回放」在本机现有条件下缺一环：OBJ 层的像素来源。
可行出路（未实施）：换用能暴露帧缓冲的模拟器前端（mGBA 的 Lua 有
emu:getScreenPixels，或 BizHawk 新版 client.getVideoBuffer），把底部
提示带截成模板后即可识别序列。
