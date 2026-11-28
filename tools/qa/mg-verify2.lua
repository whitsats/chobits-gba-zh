-- mg-verify2.lua：按攻略「先看丝茉茉指令、再照做」——
-- 读屏时对 BG3 应用 HOFS/VOFS（上一版漏了，导致全部判成 ?），
-- 指令条满 8 位后读出序列，等它清空（输入窗口开始）再按同一序列。
local dir="D:/Code/Chobits/gba/local/full-qa/mg/"
local f=assert(io.open(dir.."verify2.log","w"))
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
local function norm(g)
  local v,o2={},{}
  for c in g:gmatch("%x") do if c~="0" and not v[c] then v[c]=true end end
  for c in pairs(v) do o2[#o2+1]=c end
  table.sort(o2)
  local r={} for i,c in ipairs(o2) do r[c]=string.format("%x",i) end
  return (g:gsub("%x",function(c) if c=="0" then return "0" end return r[c] end))
end
local TA="222111122220221111112220221122112220211222211220211222211220211111111220211111111220211222211220211222211220211222211220222222222200000000000000"
local TB="211111112220211111111220211222211220211222211220211111112220211111111220211222211220211222211220211111111220211111112220222222222200000000000000"
local function dist(a,b) local d=0 for i=1,#a do if a:sub(i,i)~=b:sub(i,i) then d=d+1 end end return d end
local function cls(g)
  local m=norm(g) local da,db=dist(m,TA),dist(m,TB)
  if da<db and da<=36 then return "A" end
  if db<=da and db<=36 then return "B" end
  return "?"
end
local function readbar()
  local s=""
  for i=0,7 do
    local g=glyph(59+15*i,134)
    if blank(g) then s=s.."." else s=s..cls(g) end
  end
  return s
end
local function lvhash() local h=5381 for y=8,44 do for x=196,236 do h=((h*33)+bgpx(1,x,y))&0x7fffffff end end return h end
client.speedmode(6400); client.SetSoundOn(false)
savestate.load(dir.."live-1b40.state"); frame(20)
for i=1,6 do press("A",5,120) end
W("dialogue skipped, bar="..readbar())
local function dump(mem,addr,len,path)
  local fh=assert(io.open(path,"wb")); local parts={}
  for o=0,len-1,4096 do local c,n={},math.min(4096,len-o)
    for i=0,n-1,4 do local v=memory.read_u32_le(addr+o+i,mem)
      c[#c+1]=string.char(v&0xFF,(v>>8)&0xFF,(v>>16)&0xFF,(v>>24)&0xFF) end
    parts[#parts+1]=table.concat(c) end
  fh:write(table.concat(parts)); fh:close()
end
dump("IWRAM",0x03000000,0x4000,dir.."st-iw0.bin"); dump("EWRAM",0x02000000,0x40000,dir.."st-ew0.bin")
local rounds=0
for r=1,3 do
  -- 等指令条满 8 位且全可判
  local seq,wait= nil,0
  while wait<2400 do
    local s=readbar()
    if s:find("^[AB]+$") and #s==8 then seq=s; break end
    frame(15); wait=wait+15
  end
  if not seq then W(string.format("round%d: 指令条未出现 (bar=%s)", r, readbar())); break end
  W(string.format("round%d instruction=%s (waited %d frames) lvhash=%08x", r, seq, wait, lvhash()))
  client.screenshot(dir..string.format("v2-r%d-demo.png", r))
  -- 等清空 = 输入窗口
  local w2=0
  while w2<1200 do local s=readbar(); if s:match("^%.+$") then break end frame(15); w2=w2+15 end
  W(string.format("round%d input window after %d frames", r, w2))
  for c in seq:gmatch(".") do press(c,4,8) end
  frame(120)
  W(string.format("round%d typed=%s lvhash=%08x bar=%s", r, seq, lvhash(), readbar()))
  client.screenshot(dir..string.format("v2-r%d-done.png", r))
  rounds=rounds+1
end
W(string.format("rounds=%d final lvhash=%08x", rounds, lvhash()))
dump("IWRAM",0x03000000,0x4000,dir.."st-iw1.bin"); dump("EWRAM",0x02000000,0x40000,dir.."st-ew1.bin")
client.screenshot(dir.."v2-end.png")
W("done"); client.exit()
