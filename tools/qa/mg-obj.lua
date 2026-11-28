-- mg-obj.lua：Lv 框里的数字是 OBJ（不是 BG）——按 OAM 列出该区域精灵，看哪个随计数变化
local dir="D:/Code/Chobits/gba/local/full-qa/mg/"
local f=assert(io.open(dir.."obj.log","w"))
local function W(s) f:write(s.."\n"); f:flush() end
local function frame(n) for i=1,n do emu.frameadvance() end end
local function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end
  for i=1,r do joypad.set({}); emu.frameadvance() end end
local function objs()
  local out={}
  for i=0,127 do
    local a=i*8
    local a0=memory.read_u16_le(a,"OAM")
    local y=a0&0xff; local x=memory.read_u16_le(a+2,"OAM")&0x1ff
    local t=memory.read_u16_le(a+4,"OAM")
    if y>0 and y<160 and x>180 and x<250 and y>4 and y<60 then
      out[#out+1]=string.format("(%d,%d,t=%d,p=%d)",x,y,t&0x3ff,(t>>12)&0xf)
    end
  end
  return table.concat(out," ")
end
client.speedmode(6400); client.SetSoundOn(false)
savestate.load(dir.."live-1b40.state"); frame(20)
for i=1,6 do press("A",5,120) end
local last=""
for i=1,60 do
  local o=objs()
  if o~=last then W(string.format("f=%4d %s", i*10, o)); last=o end
  frame(10)
end
client.screenshot(dir.."obj-end.png")
W("done"); client.exit()
