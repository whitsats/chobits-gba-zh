-- mg-reveal.lua：逐帧测演示期每格字母出现的帧号（这就是拍长与相位），
-- 输入期完全照抄这套偏移按键；同时记录计数精灵出现帧作交叉确认。
local dir="D:/Code/Chobits/gba/local/full-qa/mg/"
local f=assert(io.open(dir.."reveal.log","w"))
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
local function readbar() local g,c="",""
  for i=0,7 do local x=59+15*i; local gg=glyph(x,134)
    g=g..(blank(gg) and "." or cls(gg)); c=c..color(x,134) end
  return g,c end
local function oamfind(px,py) for i=0,127 do local a=i*8
  local y=memory.read_u16_le(a,"OAM")&0xff; local x=memory.read_u16_le(a+2,"OAM")&0x1ff
  if x==px and y==py then return memory.read_u16_le(a+4,"OAM")&0x3ff end end return -1 end
client.speedmode(6400); client.SetSoundOn(false)
savestate.load(dir.."live-1b40.state"); ff(20)
for i=1,6 do press("A",5,120) end
W(string.format("base f=%d bar=%s", FR, (readbar())))
for r=1,2 do
  -- 逐帧记录演示期：条面变化帧 + 计数精灵出现帧
  local last,seq,revealF,t0="","",{},nil
  local w=0
  while w<2400 do
    local s=readbar(); local a1,a2=oamfind(215,22),oamfind(226,22)
    if a1>0 and a2>0 and not t0 then t0=FR; W(string.format("r%d counter sprites appear f=%d ctr=%d,%d bar=%s", r, FR, a1, a2, s)) end
    if s~=last then
      W(string.format("r%d f=%d bar=%s ctr=%d,%d", r, FR, s, a1, a2))
      revealF[#revealF+1]=FR; last=s
    end
    if s:find("^[AB]+$") and #s==8 and not seq then seq=s end
    if seq and s:match("^%.+$") and t0 then break end
    ff(1); w=w+1
  end
  W(string.format("r%d seq=%s revealFrames=%s", r, seq or "none", table.concat(revealF,",")))
  client.screenshot(dir..string.format("rv-r%d-open.png", r))
  -- 用测到的偏移按键
  if seq then
    local base=revealF[#revealF]
    W(string.format("r%d press base f=%d", r, base))
    for i=1,8 do
      local c=seq:sub(i,i)
      local target=revealF[i] or (base+30*i)
      if target>FR then ff(target-FR) end
      W(string.format("   beat%d f=%d target=%d press=%s", i, FR, target, c))
      press(c,2,2)
    end
    ff(200)
    local b,col=readbar()
    local g=0 for k=1,8 do if col:sub(k,k)=="G" then g=g+1 end end
    W(string.format("r%d RESULT f=%d bar=%s colors=%s greens=%d", r, FR, b, col, g))
    client.screenshot(dir..string.format("rv-r%d-result.png", r))
  end
  ff(120)
end
W("done"); client.exit()
