-- mg-8r.lua：连续 8 回合，每回合在红色窗口逐格作答；前后全域 dump（含 SRAM），检测结算画面。
local dir="D:/Code/Chobits/gba/local/full-qa/mg/"
local f=assert(io.open(dir.."r8.log","w"))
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
local function c4(x0,y0) local red,grn=0,0
  for dy=4,7 do for dx=4,7 do local v=bgpx(3,x0+dx,y0+dy)
    if v>0 and v<=6 then red=red+1 elseif v>=7 then grn=grn+1 end end end
  if red==0 and grn==0 then return "." end return red>=grn and "R" or "G" end
-- OAM 索引缓存
local idx15,idx26=-1,-1
local function findidx()
  idx15,idx26=-1,-1
  for i=0,127 do local a=i*8
    local y=memory.read_u16_le(a,"OAM")&0xff; local x=memory.read_u16_le(a+2,"OAM")&0x1ff
    if y==22 and x==215 then idx15=i end
    if y==22 and x==226 then idx26=i end
  end
  return idx15>=0 or idx26>=0
end
local function oam_at(i) if i<0 then return -1 end return memory.read_u16_le(i*8+4,"OAM")&0x3ff end
local function ctrp()
  -- 实时扫描（不缓存；缓存曾在 f=770 取不到而让 ctr_present 恒 false）
  for i=0,127 do local a=i*8
    local y=memory.read_u16_le(a,"OAM")&0xff; local x=memory.read_u16_le(a+2,"OAM")&0x1ff
    if y==22 and (x==215 or x==226) then return true end end
  return false end
local function lvsig() local h=5381
  for i=0,63 do local a=i*8 local y=memory.read_u16_le(a,"OAM")&0xff
    local x=memory.read_u16_le(a+2,"OAM")&0x1ff
    if y<20 and x>185 then h=((h*33)+memory.read_u16_le(a+4,"OAM"))&0x7fffffff end end
  return h end
local function b558() return memory.read_u8(0x558,"IWRAM") end
local function disp() return string.format("%04x", memory.read_u16_le(0x04000000)) end
local function dump(mem,len,path) local fh=assert(io.open(path,"wb"))
  local parts={} for o=0,len-1,4096 do local c={} local n=math.min(4096,len-o)
    for i=0,n-1,4 do local ok,v=pcall(memory.read_u32_le,o+i,mem)
      if not ok then v=0 end
      c[#c+1]=string.char(v&0xFF,(v>>8)&0xFF,(v>>16)&0xFF,(v>>24)&0xFF) end
    parts[#parts+1]=table.concat(c) end
  fh:write(table.concat(parts)); fh:close() end
local function dumpall(tag)
  dump("IWRAM",0x4000,dir..tag.."-iw.bin"); dump("EWRAM",0x40000,dir..tag.."-ew.bin")
  dump("VRAM",0x18000,dir..tag.."-vram.bin"); dump("PALRAM",0x400,dir..tag.."-pal.bin")
  dump("OAM",0x400,dir..tag.."-oam.bin"); dump("SRAM",0x8000,dir..tag.."-sram.bin")
end
client.speedmode(0); client.SetSoundOn(false)
savestate.load(dir.."live-1b40.state"); ff(20)
for i=1,6 do press("A",5,120) end
W(string.format("base f=%d b558=%d lvsig=%08x disp=%s", FR, b558(), lvsig(), disp()))
dumpall("r8a")
local ok=findidx()
W(string.format("oam index cached idx215=%d idx226=%d ok=%s", idx15, idx26, tostring(ok)))
local total=0
for round=1,8 do
  -- 等红窗口（有红字母 且 ctr 缺席）
  local pressed,invalid,sent={},false,{}
  local g=0
  while g<3000 do
    local anyR=false
    for i=0,7 do if c4(59+15*i,134)=="R" then anyR=true break end end
    if anyR and not ctrp() then break end
    ff(3); g=g+3
  end
  W(string.format("r%d red-window f=%d ctr=%s", round, FR, tostring(ctrp())))
  -- 逐格跟随
  local g2=0
  while g2<2400 do
    for i=0,7 do
      if not pressed[i] then
        if c4(59+15*i,134)=="R" then
          local ch=cls(glyph(59+15*i,134))
          local inDemo=ctrp()
          pressed[i]=true; sent[#sent+1]=ch
          W(string.format("r%d press slot%d f=%d letter=%s ctr_present=%s", round, i+1, FR, ch, tostring(inDemo)))
          if inDemo then invalid=true end
          press(ch,2,2)
        end
      end
    end
    local done=true for i=0,7 do if not pressed[i] then done=false end end
    if done then break end
    ff(2); g2=g2+2
  end
  total=total+#sent
  W(string.format("r%d SENT=%s (%d keys) invalid=%s end_f=%d b558=%d lvsig=%08x disp=%s",
     round, table.concat(sent), #sent, tostring(invalid), FR, b558(), lvsig(), disp()))
  client.screenshot(dir..string.format("r8-r%d.png", round))
  -- 观察结算
  for k=1,3 do
    ff(30)
    W(string.format("r%d obs f=%d disp=%s ctr=%s b558=%d lvsig=%08x", round, FR, disp(), tostring(ctrp()), b558(), lvsig()))
    if disp()~="1b40" then
      W(string.format("r%d DISPCNT CHANGED f=%d disp=%s", round, FR, disp()))
      client.screenshot(dir..string.format("r8-r%d-settle.png", round)); break
    end
  end
end
W(string.format("total keys=%d final f=%d b558=%d lvsig=%08x disp=%s", total, FR, b558(), lvsig(), disp()))
client.screenshot(dir.."r8-final.png")
dumpall("r8b")
W("done"); client.exit()
