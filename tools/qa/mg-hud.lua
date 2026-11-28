-- mg-hud.lua：定位 Lv 框（含 8→0 计数）到底画在哪层 BG，并量出它的变化节奏
local dir="D:/Code/Chobits/gba/local/full-qa/mg/"
local f=assert(io.open(dir.."hud.log","w"))
local function W(s) f:write(s.."\n"); f:flush() end
local function frame(n) for i=1,n do emu.frameadvance() end end
local function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end
  for i=1,r do joypad.set({}); emu.frameadvance() end end
local function bgpx(bg,x,y)
  local cnt=memory.read_u16_le(0x04000008+bg*2)
  local map=((cnt>>8)&0x1f)*0x800; local chr=((cnt>>2)&0xf)*0x4000
  local hofs=memory.read_u16_le(0x04000010+bg*4); local vofs=memory.read_u16_le(0x04000012+bg*4)
  local mx=(x+hofs)%512; local my=(y+vofs)%512
  local ent=memory.read_u16_le(map+(((my//8)%32)*32+(mx//8)%32)*2,"VRAM")
  local tx,ty=mx%8,my%8
  local b=memory.read_u8(chr+(ent&0x3FF)*32+ty*4+(tx//2),"VRAM")
  return (tx%2==0) and (b&0xF) or ((b>>4)&0xF)
end
local function sig(bg,x0,x1,y0,y1) local h=5381
  for y=y0,y1 do for x=x0,x1 do h=((h*33)+bgpx(bg,x,y))&0x7fffffff end end return h end
client.speedmode(6400); client.SetSoundOn(false)
savestate.load(dir.."live-1b40.state"); frame(20)
for i=1,6 do press("A",5,120) end
W(string.format("dispcnt=%04x bgcnt=%04x %04x %04x %04x",memory.read_u16_le(0x04000000),
  memory.read_u16_le(0x04000008),memory.read_u16_le(0x0400000a),memory.read_u16_le(0x0400000c),memory.read_u16_le(0x0400000e)))
for i=1,40 do
  W(string.format("f=%4d Lvbox bg0=%08x bg1=%08x bg2=%08x bg3=%08x  bar bg3=%08x bg0=%08x",
    i*10, sig(0,190,242,8,48), sig(1,190,242,8,48), sig(2,190,242,8,48), sig(3,190,242,8,48),
    sig(3,50,180,130,150), sig(0,50,180,130,150)))
  frame(10)
end
client.screenshot(dir.."hud-end.png")
W("done"); client.exit()
