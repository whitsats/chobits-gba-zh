-- mg-signal.lua：找"过关"的可观测单调量。候选：左上竖直进度条的亮像素数与最低亮段 y。
local dir="D:/Code/Chobits/gba/local/full-qa/mg/"
local f=assert(io.open(dir.."signal.log","w"))
local function W(s) f:write(s.."\n"); f:flush() end
local MAP,CHR=0xE000,0x8000
local function px(x,y)
  local hofs=memory.read_u16_le(0x04000024); local vofs=memory.read_u16_le(0x04000026)
  local mx=(x+hofs)%512; local my=(y+vofs)%512
  local ent=memory.read_u16_le(MAP+((my//8)*32+(mx//8))*2,"VRAM")
  local tx,ty=mx%8,my%8
  local b=memory.read_u8(CHR+(ent&0x3FF)*32+ty*4+(tx//2),"VRAM")
  return (tx%2==0) and (b&0xF) or ((b>>4)&0xF)
end
-- 进度条区域（native）：x 8..40, y 24..120
local function strip()
  local lit, lo, n = 0, nil, 0
  for y=24,119 do
    for x=8,39 do
      local v=px(x,y)
      if v~=0 then lit=lit+1; if not lo then lo=y end end
    end
  end
  return lit, lo
end
local function glyph(x0,y0)
  local o={}
  for dy=0,11 do for dx=0,11 do o[#o+1]=string.format("%x",px(x0+dx,y0+dy)) end end
  return table.concat(o)
end
local function barclass()
  local g={}
  for i=0,7 do g[i]=glyph(59+15*i,134) end
  local all=true
  for i=0,7 do if g[i]:match("^0+$") then all=false end end
  if not all then return "B" end
  for i=0,7 do for c in g[i]:gmatch("%x") do if tonumber(c,16)>6 then return "G" end end end
  return "R"
end
local function frame(n) for i=1,n do emu.frameadvance() end end

savestate.load(dir.."s09.state"); frame(10)
local n=0
while n<1200 do if barclass()=="R" then break end; frame(20); n=n+20 end
local lit0,lo0=strip()
W(string.format("q0 at frame %d strip lit=%d lowest=%s", n, lit0, tostring(lo0)))
local seq="AABBAABB"
for c in seq:gmatch(".") do joypad.set({[c]=true}); frame(4); joypad.set({}); frame(10) end
W("pressed at red+0")
local prev_lit, prev_lo = lit0, lo0
for i=1,80 do
  frame(40)
  local lit,lo=strip()
  if lit~=prev_lit or lo~=prev_lo then
    W(string.format("f=%5d lit=%d (delta %+d) lowest=%s bar=%s", i*40, lit, lit-prev_lit, tostring(lo), barclass()))
    prev_lit, prev_lo = lit, lo
  end
end
W("end")
f:close(); client.exit()
