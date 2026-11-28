-- mg-sync.lua：用 OAM (215,22)/(226,22) 出现作"开拍"信号，再逐拍跟随计数精灵（tile 变化）
-- 每拍按下此刻应送的字母，满 8 拍后统计绿格；同时做有效偏移的 IWRAM/EWRAM dump 差分。
local dir="D:/Code/Chobits/gba/local/full-qa/mg/"
local f=assert(io.open(dir.."sync.log","w"))
local function W(s) f:write(s.."\n"); f:flush() end
local function frame(n) for i=1,n do emu.frameadvance() end end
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
local function readbar() local g,c="",""
  for i=0,7 do local x=59+15*i; local gg=glyph(x,134)
    g=g..(blank(gg) and "." or cls(gg)); c=c..color(x,134) end
  return g,c end
local function oamfind(px,py) for i=0,127 do local a=i*8
  local y=memory.read_u16_le(a,"OAM")&0xff; local x=memory.read_u16_le(a+2,"OAM")&0x1ff
  if x==px and y==py then return memory.read_u16_le(a+4,"OAM")&0x3ff end end return -1 end
local function ctr() return oamfind(215,22), oamfind(226,22) end
local function lvsig() local h=5381
  for i=0,127 do local a=i*8 local y=memory.read_u16_le(a,"OAM")&0xff
    local x=memory.read_u16_le(a+2,"OAM")&0x1ff
    if y<20 and x>185 then h=((h*33)+memory.read_u16_le(a+4,"OAM"))&0x7fffffff end end
  return h end
local function dump(mem,len,path) local fh=assert(io.open(path,"wb"))
  local parts={} for o=0,len-1,4096 do local c={} local n=math.min(4096,len-o)
    for i=0,n-1,4 do local v=memory.read_u32_le(o+i,mem)
      c[#c+1]=string.char(v&0xFF,(v>>8)&0xFF,(v>>16)&0xFF,(v>>24)&0xFF) end
    parts[#parts+1]=table.concat(c) end
  fh:write(table.concat(parts)); fh:close() end
client.speedmode(6400); client.SetSoundOn(false)
savestate.load(dir.."live-1b40.state"); ff(20)
for i=1,6 do press("A",5,120) end
W(string.format("f=%d base bar=%s lvsig=%08x ctr=%d,%d", FR, (readbar()), lvsig(), ctr()))
dump("IWRAM",0x4000,dir.."sy-iw0.bin"); dump("EWRAM",0x40000,dir.."sy-ew0.bin")
local plan={{52,0},{52,52},{50,26}}
for r,pr in ipairs(plan) do
  local sp,dl=pr[1],pr[2]
  local seq,wt=nil,0
  while wt<3000 do local s=readbar(); if s:find("^[AB]+$") and #s==8 then seq=s break end ff(10); wt=wt+10 end
  if not seq then
    -- 没有演示串时先回读一次，避免把上一轮残留当演示
    ff(60); local s2=readbar()
    while wt<3000 do if s2:find("^[AB]+$") and #s2==8 then seq=s2 break end ff(10); wt=wt+10; s2=readbar() end
  end
  if not seq then W(string.format("cfg sp=%d dl=%d: no instruction f=%d bar=%s",sp,dl,FR,(readbar()))) break end
  local w=0
  while w<900 do local t1,t2=ctr(); local b=readbar()
    if t1>0 and t2>0 and b:match("^%.+$") then break end
    ff(1); w=w+1 end
  local o1,o2=ctr()
  W(string.format("cfg sp=%d dl=%d f=%d seq=%s OPEN_at_f=%d(+%d) ctr=%d,%d", sp, dl, FR, seq, FR, w, o1, o2))
  ff(dl)
  local sent={}
  for c in seq:gmatch(".") do sent[#sent+1]=c; press(c,2,sp-2) end
  W(string.format("cfg sp=%d dl=%d SENT=%s (%d keys)", sp, dl, table.concat(sent), #sent))
  ff(200)
  local b,col=readbar()
  local g=0 for k=1,8 do if col:sub(k,k)=="G" then g=g+1 end end
  W(string.format("cfg sp=%d dl=%d RESULT f=%d bar=%s colors=%s greens=%d lvsig=%08x", sp, dl, FR, b, col, g, lvsig()))
  client.screenshot(dir..string.format("sy-sp%d-dl%d.png", sp, dl))
end
dump("IWRAM",0x4000,dir.."sy-iw1.bin"); dump("EWRAM",0x40000,dir.."sy-ew1.bin")
W(string.format("end f=%d bar=%s lvsig=%08x", FR, (readbar()), lvsig()))
W("done"); client.exit()
