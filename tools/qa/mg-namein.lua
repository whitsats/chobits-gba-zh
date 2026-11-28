-- mg-namein.lua：在名字输入界面(0x1740)尝试真实键序并记录 DISPCNT / BG1 稳定量 / 画面差
local dir="D:/Code/Chobits/gba/local/full-qa/mg/"
local f=assert(io.open(dir.."namein.log","w"))
local function W(s) f:write(s.."\n"); f:flush() end
local function frame(n) for i=1,n do emu.frameadvance() end end
local function bgpx(bg,x,y)
  local cnt=memory.read_u16_le(0x04000008+bg*2)
  local map=((cnt>>8)&0x1f)*0x800; local chr=((cnt>>2)&0xf)*0x4000
  local ent=memory.read_u16_le(map+((y//8)*32+(x//8))*2,"VRAM")
  local tx,ty=x%8,y%8
  local b=memory.read_u8(chr+(ent&0x3FF)*32+ty*4+(tx//2),"VRAM")
  return (tx%2==0) and (b&0xF) or ((b>>4)&0xF)
end
local function namehash()  -- 顶部名字显示区（约 y=10..22, x=40..170）
  local h=5381
  for y=8,24 do for x=36,176 do h=((h*33)+bgpx(1,x,y))&0x7fffffff end end
  return h
end
local function gridhash()  -- 键盘网格区
  local h=5381
  for y=30,110 do for x=20,220,2 do h=((h*33)+bgpx(1,x,y))&0x7fffffff end end
  return h
end
local function press(k)
  joypad.set({[k]=true}); frame(8); joypad.set({}); frame(80)
end
savestate.load("D:/Code/Chobits/gba/local/full-qa/f1-title.state"); frame(90)
press("Start"); press("A")
W(string.format("after title A: disp=%04x name=%08x grid=%08x", memory.read_u16_le(0x04000000), namehash(), gridhash()))
local seq={"A","Right","Right","A","Start","A","Start","B","Start","Start"}
for i,k in ipairs(seq) do
  local n0,g0=namehash(),gridhash()
  local d0=memory.read_u16_le(0x04000000)
  press(k)
  local d=memory.read_u16_le(0x04000000)
  W(string.format("%2d %-5s disp=%04x name_changed=%s grid_changed=%s", i,k,d,
    tostring(namehash()~=n0), tostring(gridhash()~=g0)))
  if d~=d0 and d~=0x1740 then W("LEFT 0x1740 -> "..string.format("%04x",d))
    client.screenshot(dir.."namein-left.png"); savestate.save(dir.."namein-left.state"); break end
end
client.screenshot(dir.."namein-end.png")
client.exit()
