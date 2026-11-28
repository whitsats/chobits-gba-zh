-- mg-live.lua：按既有攻略状态（d05 new-day）纯 A 推进进入小游戏 0x1b40，并做交互性检验。
local dir="D:/Code/Chobits/gba/local/full-qa/"
local mgd=dir.."mg/"
local f=assert(io.open(mgd.."live.log","w"))
local function W(s) f:write(s.."\n"); f:flush() end
local function frame(n) for i=1,n do emu.frameadvance() end end
local function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end
  for i=1,r do joypad.set({}); emu.frameadvance() end end
local function bgpx(bg,x,y)
  local cnt=memory.read_u16_le(0x04000008+bg*2)
  local map=((cnt>>8)&0x1f)*0x800; local chr=((cnt>>2)&0xf)*0x4000
  local ent=memory.read_u16_le(map+((y//8)*32+(x//8))*2,"VRAM")
  local tx,ty=x%8,y%8
  local b=memory.read_u8(chr+(ent&0x3FF)*32+ty*4+(tx//2),"VRAM")
  return (tx%2==0) and (b&0xF) or ((b>>4)&0xF)
end
local function strip() local lit=0 for y=24,119 do for x=8,39 do if bgpx(1,x,y)~=0 then lit=lit+1 end end end return lit end
local function boxhash() local h=5381 for y=8,40 do for x=196,236 do h=((h*33)+bgpx(1,x,y))&0x7fffffff end end return h end
local function dump(mem,addr,len,path)
  local fh=assert(io.open(path,"wb")); local parts={}
  for o=0,len-1,4096 do local c,n={},math.min(4096,len-o)
    for i=0,n-1,4 do local v=memory.read_u32_le(addr+o+i,mem)
      c[#c+1]=string.char(v&0xFF,(v>>8)&0xFF,(v>>16)&0xFF,(v>>24)&0xFF) end
    parts[#parts+1]=table.concat(c) end
  fh:write(table.concat(parts)); fh:close()
end
client.speedmode(6400); client.SetSoundOn(false)
savestate.load(dir.."f1-f1-d05-044-new-day.state"); frame(30)
W(string.format("== live start disp=%04x", memory.read_u16_le(0x04000000)))
local n=0
for i=1,80 do
  press("A",5,70); n=i
  if memory.read_u16_le(0x04000000)==0x1b40 then break end
end
local d=memory.read_u16_le(0x04000000)
W(string.format("after %d A presses disp=%04x", n, d))
frame(30)
client.screenshot(mgd.."live-entry.png")
savestate.save(mgd.."live-1b40.state")
dump("IWRAM",0x03000000,0x4000,mgd.."live-iw-entry.bin")
dump("EWRAM",0x02000000,0x40000,mgd.."live-ew-entry.bin")
-- 空闲检验：不按键 600 帧
local lit0, box0 = strip(), boxhash()
local idle_changes=0
for i=1,20 do frame(30); if strip()~=lit0 or boxhash()~=box0 then idle_changes=idle_changes+1 end end
W(string.format("idle 600f: lit=%d box=%08x changes=%d", lit0, box0, idle_changes))
-- 按键检验
for _,k in ipairs({"A","B","Start"}) do
  local l0,b0=strip(),boxhash()
  press(k,6,60)
  W(string.format("press %-5s lit %d->%d box %08x->%08x changed=%s", k, l0, strip(), b0, boxhash(),
    tostring(l0~=lit0 or boxhash()~=box0)))
end
client.screenshot(mgd.."live-after.png")
W("done")
client.exit()
