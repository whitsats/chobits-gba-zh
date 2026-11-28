-- mg-settle.lua：按满 8 键后长时间观察（1500 帧）看回合到底怎么结算：
-- 是否有结算面板/分数/等级变化，计数精灵何时消失，条何时清空。
local dir="D:/Code/Chobits/gba/local/full-qa/mg/"
local f=assert(io.open(dir.."settle.log","w"))
local function W(s) f:write(s.."\n"); f:flush() end
local FR=0
local function ff(n) for i=1,n do emu.frameadvance(); FR=FR+1 end end
local function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance(); FR=FR+1 end
  for i=1,r do joypad.set({}); emu.frameadvance(); FR=FR+1 end end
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
local function color(x0,y0) local red,grn=0,0
  for dy=0,11 do for dx=0,11 do local v=bgpx(3,x0+dx,y0+dy)
    if v>0 and v<=6 then red=red+1 elseif v>=7 then grn=grn+1 end end end
  if red==0 and grn==0 then return "." end return red>=grn and "R" or "G" end
local function slot(i) local x=59+15*i; local g=glyph(x,134)
  if blank(g) then return ".","." end return cls(g), color(x,134) end
local function readbar() local a,b="","" for i=0,7 do local c,k=slot(i); a=a..c; b=b..k end return a,b end
local function oam(px,py) for i=0,127 do local a=i*8
  local y=memory.read_u16_le(a,"OAM")&0xff; local x=memory.read_u16_le(a+2,"OAM")&0x1ff
  if x==px and y==py then return memory.read_u16_le(a+4,"OAM")&0x3ff end end return -1 end
local function lvsig() local h=5381
  for i=0,63 do local a=i*8 local y=memory.read_u16_le(a,"OAM")&0xff
    local x=memory.read_u16_le(a+2,"OAM")&0x1ff
    if y<20 and x>185 then h=((h*33)+memory.read_u16_le(a+4,"OAM"))&0x7fffffff end end
  return h end
local function dump(mem,len,path) local fh=assert(io.open(path,"wb"))
  local parts={} for o=0,len-1,4096 do local c={} local n=math.min(4096,len-o)
    for i=0,n-1,4 do local v=memory.read_u32_le(o+i,mem)
      c[#c+1]=string.char(v&0xFF,(v>>8)&0xFF,(v>>16)&0xFF,(v>>24)&0xFF) end
    parts[#parts+1]=table.concat(c) end
  fh:write(table.concat(parts)); fh:close() end
client.speedmode(0); client.SetSoundOn(false)
savestate.load(dir.."live-1b40.state"); ff(20)
for i=1,6 do press("A",5,120) end
W(string.format("base f=%d lvsig=%08x bar=%s", FR, lvsig(), (readbar())))
dump("IWRAM",0x4000,dir.."st2-iw0.bin"); dump("EWRAM",0x40000,dir.."st2-ew0.bin")
dump("VRAM",0x18000,dir.."st2-vram0.bin"); dump("PALRAM",0x400,dir.."st2-pal0.bin"); dump("OAM",0x400,dir.."st2-oam0.bin")
local function byte(a) return memory.read_u8(a,"IWRAM") end
for round=1,3 do
  local seq,wt=nil,0
  while wt<4000 do local s=readbar(); if s:find("^[AB]+$") and #s==8 then seq=s break end ff(8); wt=wt+8 end
  if not seq then W(string.format("r%d no demo f=%d bar=%s",round,FR,(readbar()))) break end
  local w=0
  while w<1200 do local s=readbar(); if s:match("^%.+$") and oam(226,22)>0 then break end ff(2); w=w+2 end
  W(string.format("r%d window f=%d ctr=%d,%d seq=%s b557=%d b558=%d lvsig=%08x",
     round, FR, oam(215,22), oam(226,22), seq, byte(0x557), byte(0x558), lvsig()))
  local sent={}
  for c in seq:gmatch(".") do sent[#sent+1]=c; press(c,2,28) end
  W(string.format("r%d SENT=%s (%d keys) end_f=%d", round, table.concat(sent), #sent, FR))
  ff(160)
  local b,col=readbar()
  local g=0 for k=1,8 do if col:sub(k,k)=="G" then g=g+1 end end
  local pr1,pr2=oam(215,22),oam(226,22)
  W(string.format("r%d after f=%d bar=%s col=%s greens=%d ctr=%d,%d b557=%d b558=%d lvsig=%08x",
     round, FR, b, col, g, pr1, pr2, byte(0x557), byte(0x558), lvsig()))
  client.screenshot(dir..string.format("st3-r%d.png", round))
  dump("IWRAM",0x4000,dir..string.format("st3-iw%d.bin", round))
  ff(200)
end
W(string.format("final f=%d lvsig=%08x bar=%s", FR, lvsig(), (readbar())))
W("done"); client.exit()
