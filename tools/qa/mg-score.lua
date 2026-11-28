-- mg-score.lua：用"按第一个正确键 → 看指令条是否立刻出现该键"把输入窗口量出来，再作答整串。
local dir="D:/Code/Chobits/gba/local/full-qa/mg/"
local f=assert(io.open(dir.."score.log","w"))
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
local function cls(g) local m=norm(g) local da,db=dist(m,TA),dist(m,TB)
  if da<db and da<=36 then return "A" end
  if db<=da and db<=36 then return "B" end return "?" end
local function readbar() local s="" for i=0,7 do local g=glyph(59+15*i,134)
  if blank(g) then s=s.."." else s=s..cls(g) end end return s end
local function lvhash() local h=5381 for y=8,44 do for x=196,236 do h=((h*33)+bgpx(1,x,y))&0x7fffffff end end return h end
local function strip() local n=0 for y=24,119 do for x=8,39 do if bgpx(1,x,y)~=0 then n=n+1 end end end return n end
local function dump(mem,addr,len,path)
  local fh=assert(io.open(path,"wb")); local parts={}
  for o=0,len-1,4096 do local c,n={},math.min(4096,len-o)
    for i=0,n-1,4 do local v=memory.read_u32_le(addr+o+i,mem)
      c[#c+1]=string.char(v&0xFF,(v>>8)&0xFF,(v>>16)&0xFF,(v>>24)&0xFF) end
    parts[#parts+1]=table.concat(c) end
  fh:write(table.concat(parts)); fh:close()
end
client.speedmode(6400); client.SetSoundOn(false)
savestate.load(dir.."live-1b40.state"); frame(20)
for i=1,6 do press("A",5,120) end
W(string.format("start bar=%s lv=%08x strip=%d", readbar(), lvhash(), strip()))
dump("IWRAM",0x03000000,0x4000,dir.."sc-iw0.bin"); dump("EWRAM",0x02000000,0x40000,dir.."sc-ew0.bin")
for r=1,3 do
  local seq,wt=nil,0
  while wt<2400 do local s=readbar()
    if s:find("^[AB]+$") and #s==8 then seq=s break end
    frame(15); wt=wt+15 end
  if not seq then W(string.format("round%d no instruction (bar=%s)",r,readbar())) break end
  W(string.format("round%d instruction=%s",r,seq))
  -- 等指令条清空
  local wc=0
  while wc<600 do local s=readbar(); if s:match("^%.+$") then break end frame(5); wc=wc+5 end
  -- 探测窗口：按第一个正确键，看条上是否立刻出现
  local opened,attempt=nil,nil
  for a=1,90 do
    press(seq:sub(1,1),2,3)
    local s=readbar()
    if s:sub(1,1)~="." then opened=a; attempt=s; break end
    frame(4)
  end
  if not opened then W(string.format("round%d window never opened (after clear %d frames, bar=%s strip=%d lv=%08x)",
      r, wc, readbar(), strip(), lvhash())) break end
  W(string.format("round%d window opened at probe %d (bar=%s strip=%d)", r, opened, attempt, strip()))
  -- 闭环作答：第 i 位仍空白就再按一次该位的正确键（最多 6 次）
  for i=2,8 do
    local c=seq:sub(i,i)
    for t=1,6 do
      if readbar():sub(i,i)~="." then break end
      press(c,3,22)
    end
  end
  frame(150)
  W(string.format("round%d done bar=%s strip=%d lv=%08x", r, readbar(), strip(), lvhash()))
  client.screenshot(dir..string.format("sc-r%d.png",r))
end
dump("IWRAM",0x03000000,0x4000,dir.."sc-iw1.bin"); dump("EWRAM",0x02000000,0x40000,dir.."sc-ew1.bin")
W(string.format("end bar=%s lv=%08x strip=%d", readbar(), lvhash(), strip()))
client.screenshot(dir.."sc-end.png")
W("done"); client.exit()
