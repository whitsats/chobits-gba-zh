-- mg-beat.lua：按拍作答。屏上（Lv 框下方）有 8→0 的节拍计数，指令条一次只显示一个字母；
-- 于是循环：读当前字母 → 按它 → 等它变化 → 再读。全程不"连按 A"。
local dir="D:/Code/Chobits/gba/local/full-qa/mg/"
local f=assert(io.open(dir.."beat.log","w"))
local function W(s) f:write(s.."\n"); f:flush() end
local function frame(n) for i=1,n do emu.frameadvance() end end
local function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end
  for i=1,r do joypad.set({}); emu.frameadvance() end end
local function bgpx(bg,x,y)
  local cnt=memory.read_u16_le(0x04000008+bg*2)
  local map=((cnt>>8)&0x1f)*0x800; local chr=((cnt>>2)&0xf)*0x4000
  local hofs=memory.read_u16_le(0x04000024); local vofs=memory.read_u16_le(0x04000026)
  local mx=(x+hofs)%512; local my=(y+vofs)%512
  local ent=memory.read_u16_le(map+(((my//8)%32)*32+(mx//8)%32)*2,"VRAM")
  local tx,ty=mx%8,my%8
  local b=memory.read_u8(chr+(ent&0x3FF)*32+ty*4+(tx//2),"VRAM")
  return (tx%2==0) and (b&0xF) or ((b>>4)&0xF)
end
local function glyph(x0,y0) local o={} for dy=0,11 do for dx=0,11 do o[#o+1]=string.format("%x",bgpx(3,x0+dx,y0+dy)) end end return table.concat(o) end
local function blank(g) return g:match("^0+$")~=nil end
local function norm(g) local v,o2={},{} for c in g:gmatch("%x") do if c~="0" and not v[c] then v[c]=true end end
  for c in pairs(v) do o2[#o2+1]=c end table.sort(o2)
  local r={} for i,c in ipairs(o2) do r[c]=string.format("%x",i) end
  return (g:gsub("%x",function(c) if c=="0" then return "0" end return r[c] end)) end
local TA="222111122220221111112220221122112220211222211220211222211220211111111220211111111220211222211220211222211220211222211220222222222200000000000000"
local TB="211111112220211111111220211222211220211222211220211111112220211111111220211222211220211222211220211111111220211111112220222222222200000000000000"
local function dist(a,b) local d=0 for i=1,#a do if a:sub(i,i)~=b:sub(i,i) then d=d+1 end end return d end
local function cls(g) local m=norm(g) local da,db=dist(m,TA),dist(m,TB)
  if da<db and da<=36 then return "A" end if db<=da and db<=36 then return "B" end return "?" end
local function readbar() local s="" for i=0,7 do local g=glyph(59+15*i,134)
  if blank(g) then s=s.."." else s=s..cls(g) end end return s end
local function lvbox() local h=5381 for y=8,48 do for x=190,242 do h=((h*33)+bgpx(1,x,y))&0x7fffffff end end return h end
local function counter() -- 两个 8x8 数字格，取"亮像素数"作为廉价指纹，并记录原样
  local s="" for c=0,1 do for dy=0,7 do for dx=0,7 do s=s..string.format("%x",bgpx(1,208+8*c+dx,26+dy)) end end s=s.."|" end return s end
local function strip() local n=0 for y=24,119 do for x=8,39 do if bgpx(1,x,y)~=0 then n=n+1 end end end return n end
client.speedmode(6400); client.SetSoundOn(false)
savestate.load(dir.."live-1b40.state"); frame(20)
for i=1,6 do press("A",5,120) end
W(string.format("start bar=%s lvbox=%08x strip=%d", readbar(), lvbox(), strip()))
local step=0
while step<48 do
  local s=readbar()
  local idx,ch=s:find("[AB]")
  if ch then
    W(string.format("beat %2d: press %s  (bar=%s lvbox=%08x strip=%d)", step+1, ch, s, lvbox(), strip()))
    client.screenshot(dir..string.format("bt-%02d.png", step+1))
    press(ch,3,4)
    -- 等这一位变化（最多 60 帧）
    local w=0
    while w<60 do frame(2); w=w+2; local t=readbar(); if t~=s then break end end
    step=step+1
  else
    frame(6)
    step=step+1
  end
end
W(string.format("end bar=%s lvbox=%08x strip=%d", readbar(), lvbox(), strip()))
client.screenshot(dir.."bt-end.png")
W("done"); client.exit()
