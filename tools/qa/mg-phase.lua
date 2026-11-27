-- mg-phase.lua：记录一次"按对一轮"之后画面的相位序列，用来把按键时机挂到状态量上。
local dir="D:/Code/Chobits/gba/local/full-qa/mg/"
local f=assert(io.open(dir.."phase.log","w"))
local function W(s) f:write(s.."\n"); f:flush() end
local MAP,CHR=0xE000,0x8000
local function glyph(x0,y0)
  local hofs=memory.read_u16_le(0x04000024); local vofs=memory.read_u16_le(0x04000026)
  local o={}
  for dy=0,11 do for dx=0,11 do
    local mx=(x0+dx+hofs)%512; local my=(y0+dy+vofs)%512
    local ent=memory.read_u16_le(MAP+((my//8)*32+(mx//8))*2,"VRAM")
    local px,py=mx%8,my%8
    local b=memory.read_u8(CHR+(ent&0x3FF)*32+py*4+(px//2),"VRAM")
    o[#o+1]=string.format("%x",(px%2==0) and (b&0xF) or ((b>>4)&0xF))
  end end
  return table.concat(o)
end
local function bar() local g={} for i=0,7 do g[i]=glyph(59+15*i,134) end return g end
local function allf(g) for i=0,7 do if g[i]:match("^0+$") then return false end end return true end
local function filled(g) local n=0 for i=0,7 do if not g[i]:match("^0+$") then n=n+1 else break end end return n end
local function green(g) for i=0,7 do for c in g[i]:gmatch("%x") do if tonumber(c,16)>6 then return true end end end return false end
local function state()
  local g=bar()
  local cls="B"
  if allf(g) then cls = green(g) and "G" or "R" end
  return cls, filled(g)
end
local function frame(n) for i=1,n do emu.frameadvance() end end

savestate.load(dir.."s09.state"); frame(10)
-- 1) 等红字题目
local n=0
while n<1200 do local c=state(); if c=="R" then break end; frame(20); n=n+20 end
-- 读题
local g={} for i=0,7 do g[i]=glyph(59+15*i,134) end
W("question read at frame "..n)
-- 2) 等消失
local m=0 while m<1200 do local c=state(); if c~="R" then break end; frame(20); m=m+20 end
W("hidden after "..m)
-- 3) 按已知序列 AABBAABB
local seq="AABBAABB"; local t=0
for c in seq:gmatch(".") do
  joypad.set({[c]=true}); frame(4); joypad.set({}); frame(10); t=t+14
end
W("pressed, t="..t)
-- 4) 采样 3000 帧，记录相位
local last= nil
for i=0,300 do
  local c,fl=state()
  local hofs=memory.read_u16_le(0x04000024)
  if c~=last then W(string.format("f=%4d phase=%s filled=%d BG3HOFS=%04x", i*10, c, fl, hofs)); last=c end
  frame(10)
end
f:close(); client.exit()
