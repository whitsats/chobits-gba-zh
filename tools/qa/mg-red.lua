-- mg-red.lua：在红色（你的回合）窗口内逐字母作答。
-- 红阶段定义：条上有红字母 且 计数精灵 (215,22)/(226,22) 缺席。
-- 任何一次按下时精灵在场的，整轮标记 INVALID，不得作为结论。
local dir="D:/Code/Chobits/gba/local/full-qa/mg/"
local f=assert(io.open(dir.."red.log","w"))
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
local function color9(x0,y0) local red,grn=0,0
  for dy=1,10 do for dx=1,10 do local v=bgpx(3,x0+dx,y0+dy)
    if v>0 and v<=6 then red=red+1 elseif v>=7 then grn=grn+1 end end end
  if red==0 and grn==0 then return "." end return red>=grn and "R" or "G" end
local function oam(px,py) for i=0,127 do local a=i*8
  local y=memory.read_u16_le(a,"OAM")&0xff; local x=memory.read_u16_le(a+2,"OAM")&0x1ff
  if x==px and y==py then return memory.read_u16_le(a+4,"OAM")&0x3ff end end return -1 end
local function ctrp() return (oam(215,22)>0) or (oam(226,22)>0) end
local function lvsig() local h=5381
  for i=0,63 do local a=i*8 local y=memory.read_u16_le(a,"OAM")&0xff
    local x=memory.read_u16_le(a+2,"OAM")&0x1ff
    if y<20 and x>185 then h=((h*33)+memory.read_u16_le(a+4,"OAM"))&0x7fffffff end end
  return h end
local function b558() return memory.read_u8(0x558,"IWRAM") end
local function dump(mem,len,path) local fh=assert(io.open(path,"wb"))
  local parts={} for o=0,len-1,4096 do local c={} local n=math.min(4096,len-o)
    for i=0,n-1,4 do local v=memory.read_u32_le(o+i,mem)
      c[#c+1]=string.char(v&0xFF,(v>>8)&0xFF,(v>>16)&0xFF,(v>>24)&0xFF) end
    parts[#parts+1]=table.concat(c) end
  fh:write(table.concat(parts)); fh:close() end
client.speedmode(0); client.SetSoundOn(false)
savestate.load(dir.."live-1b40.state"); ff(20)
for i=1,6 do press("A",5,120) end
W(string.format("base f=%d b558=%d lvsig=%08x ctr=%s", FR, b558(), lvsig(), tostring(ctrp())))
dump("IWRAM",0x4000,dir.."rd2-iw0.bin"); dump("EWRAM",0x40000,dir.."rd2-ew0.bin")
dump("VRAM",0x18000,dir.."rd2-vram0.bin"); dump("PALRAM",0x400,dir.."rd2-pal0.bin"); dump("OAM",0x400,dir.."rd2-oam0.bin")
-- 主循环：找红阶段（红字母 + 精灵缺席）
local pressed,invalid,sent={},false,{}
local guard=0
while guard<6000 do
  local anyR,anyL,redInDemo=false,false,false
  for i=0,7 do
    local c=color9(59+15*i,134)
    if c=="R" then anyR=true end
    if c~="." then anyL=true; if ctrp() then redInDemo=true end end
  end
  if anyR and not ctrp() then
    -- 红阶段：逐格跟随
    for i=0,7 do
      if not pressed[i] then
        local c=color9(59+15*i,134)
        if c=="R" then
          local ch=cls(glyph(59+15*i,134))
          local inDemo=ctrp()
          pressed[i]=true; sent[#sent+1]=ch
          W(string.format("press slot%d f=%d letter=%s ctr_present=%s", i+1, FR, ch, tostring(inDemo)))
          if inDemo then invalid=true end
          press(ch,2,2)
        end
      end
    end
  end
  local done=true for i=0,7 do if not pressed[i] then done=false end end
  if done then W(string.format("all 8 pressed at f=%d", FR)) break end
  if guard>2400 and anyL and redInDemo then break end
  ff(2); guard=guard+2
end
W(string.format("SENT=%s (%d keys) invalid=%s end_f=%d", table.concat(sent), #sent, tostring(invalid), FR))
client.screenshot(dir.."rd2-after-input.png")
-- 对照1：八格之后再按 A 一次（提交键假设）
local function obs(tag)
  W(string.format("%s f=%d b558=%d lvsig=%08x ctr=%s", tag, FR, b558(), lvsig(), tostring(ctrp())))
end
obs("after8")
press("A",3,60); obs("after_extraA")
press("Start",3,60); obs("after_extraStart")
for i=1,6 do ff(30); obs("wait") end
client.screenshot(dir.."rd2-submit.png")
-- 对照2：整轮不按，等超时
local g2=0
while g2<3000 do
  local any=false
  for i=0,7 do if color9(59+15*i,134)~="." then any=true end end
  if any and ctrp() then obs("demo_start") break end
  ff(4); g2=g2+4
end
for i=1,10 do ff(40); obs("timeout") end
client.screenshot(dir.."rd2-timeout.png")
dump("IWRAM",0x4000,dir.."rd2-iw1.bin"); dump("EWRAM",0x40000,dir.."rd2-ew1.bin")
dump("VRAM",0x18000,dir.."rd2-vram1.bin"); dump("PALRAM",0x400,dir.."rd2-pal1.bin"); dump("OAM",0x400,dir.."rd2-oam1.bin")
W(string.format("final f=%d b558=%d lvsig=%08x", FR, b558(), lvsig()))
W("done"); client.exit()
