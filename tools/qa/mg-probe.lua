-- mg-probe.lua：判定面定位 + 错键/对键对照实验
local dir="D:/Code/Chobits/gba/local/full-qa/mg/"
local f=assert(io.open(dir.."probe.log","w"))
local function W(s) f:write(s.."\n"); f:flush() end
local function frame(n) for i=1,n do emu.frameadvance() end end
local function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end
  for i=1,r do joypad.set({}); emu.frameadvance() end end
local function rd(mem,addr,len)
  local parts={}
  for o=0,len-1,4096 do local c={} local n=math.min(4096,len-o)
    for i=0,n-1,4 do local v=memory.read_u32_le(addr+o+i,mem)
      c[#c+1]=string.char(v&0xFF,(v>>8)&0xFF,(v>>16)&0xFF,(v>>24)&0xFF) end
    parts[#parts+1]=table.concat(c) end
  return table.concat(parts)
end
local function dump(path,mem,addr,len) local fh=assert(io.open(path,"wb")); fh:write(rd(mem,addr,len)); fh:close() end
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
  local v,o2={},{} for c in g:gmatch("%x") do if c~="0" and not v[c] then v[c]=true end end
  for c in pairs(v) do o2[#o2+1]=c end table.sort(o2)
  local r={} for i,c in ipairs(o2) do r[c]=string.format("%x",i) end
  return (g:gsub("%x",function(c) if c=="0" then return "0" end return r[c] end))
end
local TA="222111122220221111112220221122112220211222211220211222211220211111111220211111111220211222211220211222211220211222211220222222222200000000000000"
local TB="211111112220211111111220211222211220211222211220211111112220211111111220211222211220211222211220211111111220211111112220222222222200000000000000"
local function dist(a,b) local d=0 for i=1,#a do if a:sub(i,i)~=b:sub(i,i) then d=d+1 end end return d end
local function cls(g) local m=norm(g) local da,db=dist(m,TA),dist(m,TB)
  if da<db and da<=36 then return "A" end if db<=da and db<=36 then return "B" end return "?" end
local function readbar() local s="" for i=0,7 do local g=glyph(59+15*i,134)
  if blank(g) then s=s.."." else s=s..cls(g) end end return s end
local function lvhash() local h=5381 for y=8,44 do for x=196,236 do h=((h*33)+bgpx(1,x,y))&0x7fffffff end end return h end
local function strip() local n=0 for y=24,119 do for x=8,39 do if bgpx(1,x,y)~=0 then n=n+1 end end end return n end
client.speedmode(6400); client.SetSoundOn(false)
savestate.load(dir.."live-1b40.state"); frame(20)
for i=1,6 do press("A",5,120) end
-- P0 基线
dump(dir.."p0-vram.bin","VRAM",0,0x18000)
dump(dir.."p0-pal.bin","PALRAM",0,0x400)
dump(dir.."p0-oam.bin","OAM",0,0x400)
W("P0 baseline bar="..readbar())
-- 等指令满 8 位（演示态）
local seq,wt=nil,0
while wt<2400 do local s=readbar(); if s:find("^[AB]+$") and #s==8 then seq=s break end frame(10); wt=wt+10 end
W("P1 demo-full seq="..(seq or readbar()))
client.screenshot(dir.."pr-p1-demo.png")
dump(dir.."p1-vram.bin","VRAM",0,0x18000)
dump(dir.."p1-pal.bin","PALRAM",0,0x400)
dump(dir.."p1-oam.bin","OAM",0,0x400)
-- 等清空
local wc=0
while wc<400 do local s=readbar(); if s:match("^%.+$") then break end frame(5); wc=wc+5 end
W(string.format("P2 input-window (cleared after %d) bar=%s strip=%d lv=%08x", wc, readbar(), strip(), lvhash()))
client.screenshot(dir.."pr-p2-window.png")
dump(dir.."p2-vram.bin","VRAM",0,0x18000)
dump(dir.."p2-pal.bin","PALRAM",0,0x400)
dump(dir.."p2-oam.bin","OAM",0,0x400)
-- 错键对照：按一个与指令第 1 位相反的键
local wrong = (seq and seq:sub(1,1)=="A") and "B" or "A"
W("P3 press WRONG key "..wrong.." (instruction starts "..(seq or "?")..")")
press(wrong,3,10)
for i=1,8 do
  W(string.format("  P3+%2d bar=%s strip=%d lv=%08x", i*5, readbar(), strip(), lvhash()))
  frame(5)
end
client.screenshot(dir.."pr-p3-wrong.png")
dump(dir.."p3-vram.bin","VRAM",0,0x18000)
dump(dir.."p3-pal.bin","PALRAM",0,0x400)
dump(dir.."p3-oam.bin","OAM",0,0x400)
-- 再等下一轮，按正确键对照
local seq2,wt2=nil,0
while wt2<2400 do local s=readbar(); if s:find("^[AB]+$") and #s==8 then seq2=s break end frame(10); wt2=wt2+10 end
W("P4 next instruction="..(seq2 or readbar()))
local wc2=0
while wc2<400 do local s=readbar(); if s:match("^%.+$") then break end frame(5); wc2=wc2+5 end
W("P4 press CORRECT key "..((seq2 and seq2:sub(1,1)) or "?"))
press((seq2 and seq2:sub(1,1)) or "A",3,10)
for i=1,8 do
  W(string.format("  P4+%2d bar=%s strip=%d lv=%08x", i*5, readbar(), strip(), lvhash()))
  frame(5)
end
client.screenshot(dir.."pr-p4-correct.png")
dump(dir.."p4-vram.bin","VRAM",0,0x18000)
dump(dir.."p4-pal.bin","PALRAM",0,0x400)
dump(dir.."p4-oam.bin","OAM",0,0x400)
W("done"); client.exit()
