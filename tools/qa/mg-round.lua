-- mg-round.lua：一轮完整对局。Lv 框下两枚数字精灵 = 倒计时（684+2n，越大数字越小）。
-- 流程：读绿色指令串 → 等条清空（窗口）→ 按 30 帧间隔照抄 → 等回合结束 → 存帧 + 内存 dump
local dir="D:/Code/Chobits/gba/local/full-qa/mg/"
local f=assert(io.open(dir.."round.log","w"))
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
local function oamtile(px,py)
  for i=0,127 do local a=i*8
    local a0=memory.read_u16_le(a,"OAM"); local y=a0&0xff; local x=memory.read_u16_le(a+2,"OAM")&0x1ff
    if x==px and y==py then return memory.read_u16_le(a+4,"OAM")&0x3ff end
  end return -1 end
local function dig1() return oamtile(215,22) end
local function dig2() local t=oamtile(226,22); if t<0 then return -1 end return (t-684)/2 end
local function strip() local n=0 for y=24,119 do for x=8,39 do if bgpx(1,x,y)~=0 then n=n+1 end end end return n end
local function dump(mem,addr,len,path) local fh=assert(io.open(path,"wb"))
  local parts={} for o=0,len-1,4096 do local c={} local n=math.min(4096,len-o)
    for i=0,n-1,4 do local v=memory.read_u32_le(addr+o+i,mem)
      c[#c+1]=string.char(v&0xFF,(v>>8)&0xFF,(v>>16)&0xFF,(v>>24)&0xFF) end
    parts[#parts+1]=table.concat(c) end
  fh:write(table.concat(parts)); fh:close() end
client.speedmode(6400); client.SetSoundOn(false)
savestate.load(dir.."live-1b40.state"); frame(20)
for i=1,6 do press("A",5,120) end
W(string.format("base bar=%s d1=%d d2=%d strip=%d", readbar(), dig1(), dig2(), strip()))
dump("IWRAM",0,0x4000,dir.."rd-iw0.bin"); dump("EWRAM",0,0x40000,dir.."rd-ew0.bin")
for round=1,2 do
  local seq,wt=nil,0
  while wt<3000 do local s=readbar(); if s:find("^[AB]+$") and #s==8 then seq=s break end frame(10); wt=wt+10 end
  W(string.format("r%d instruction=%s d2=%d", round, seq or readbar(), dig2()))
  local wc=0
  while wc<400 do local s=readbar(); if s:match("^%.+$") then break end frame(5); wc=wc+5 end
  W(string.format("r%d window bar=%s d1=%d d2=%d strip=%d (clear %d)", round, readbar(), dig1(), dig2(), strip(), wc))
  client.screenshot(dir..string.format("rd-r%d-window.png", round))
  if seq then
    local keep=round==1
    for c in seq:gmatch(".") do
      local k=keep and c or ((c=="A") and "B" or "A")
      W(string.format("   press %s (wanted %s) d2=%d bar=%s", k, c, dig2(), readbar()))
      press(k,3,27)
    end
  end
  frame(240)
  W(string.format("r%d after d1=%d d2=%d strip=%d bar=%s", round, dig1(), dig2(), strip(), readbar()))
  client.screenshot(dir..string.format("rd-r%d-after.png", round))
end
dump("IWRAM",0,0x4000,dir.."rd-iw1.bin"); dump("EWRAM",0,0x40000,dir.."rd-ew1.bin")
W(string.format("end d1=%d d2=%d strip=%d bar=%s", dig1(), dig2(), strip(), readbar()))
W("done"); client.exit()
