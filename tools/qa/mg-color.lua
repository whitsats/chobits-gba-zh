-- mg-color.lua：judgement = 条上每个字母的颜色（绿=对，红=错）。
-- 扫不同按键间隔，统计每轮绿格数，找出真正的拍长。
local dir="D:/Code/Chobits/gba/local/full-qa/mg/"
local f=assert(io.open(dir.."color.log","w"))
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
-- 颜色：红系索引 <=6，绿系 >=7（已由红/绿分离实验确定）
local function color(x0,y0)
  local red,grn=0,0
  for dy=0,11 do for dx=0,11 do local v=bgpx(3,x0+dx,y0+dy)
    if v>0 and v<=6 then red=red+1 elseif v>=7 then grn=grn+1 end end end
  if red==0 and grn==0 then return "." end
  return red>=grn and "R" or "G"
end
local function readbar() local g,c="",""
  for i=0,7 do local x=59+15*i; local gg=glyph(x,134)
    g=g..(blank(gg) and "." or cls(gg)); c=c..color(x,134) end
  return g,c end
client.speedmode(6400); client.SetSoundOn(false)
savestate.load(dir.."live-1b40.state"); frame(20)
for i=1,6 do press("A",5,120) end
local gaps={20,22,26,28}
for gi,gap in ipairs(gaps) do
  local seq,wt=nil,0
  while wt<3000 do local s=readbar(); if s:find("^[AB]+$") and #s==8 then seq=s break end frame(10); wt=wt+10 end
  W(string.format("gap=%2d round%2d instruction=%s", gap, gi, seq or "none"))
  local wc=0
  while wc<400 do local s=readbar(); if s:match("^%.+$") then break end frame(5); wc=wc+5 end
  if seq then for c in seq:gmatch(".") do press(c,2,gap) end end
  frame(200)
  local b,col=readbar()
  local greens=0 for k=1,8 do if col:sub(k,k)=="G" then greens=greens+1 end end
  W(string.format("gap=%2d result bar=%s colors=%s greens=%d", gap, b, col, greens))
  client.screenshot(dir..string.format("cl-gap%02d.png", gap))
end
W("done"); client.exit()
