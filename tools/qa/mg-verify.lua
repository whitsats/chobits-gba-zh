-- mg-verify.lua：攻略入口 → 穿过教学对白 → 真实可玩画面 → 一轮正确输入 → 分数/等级变化检验
-- 判据：提示条 = y=134..145 的 8 个字位全部非空，且每个都能按模板判成 A/B
--       （对白期文字无法匹配 A/B 模板，因此不会再被误判成提示条）
local dir="D:/Code/Chobits/gba/local/full-qa/"
local mgd=dir.."mg/"
local f=assert(io.open(mgd.."verify.log","a"))
local function W(s) f:write(s.."\n"); f:flush() end
local function frame(n) for i=1,n do emu.frameadvance() end end
local function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end
  for i=1,r do joypad.set({}); emu.frameadvance() end end
local function bgpx(bg,x,y)
  local cnt=memory.read_u16_le(0x04000008+bg*2)
  local map=((cnt>>8)&0x1f)*0x800; local chr=((cnt>>2)&0xf)*0x4000
  local ent=memory.read_u16_le(map+((y//8)*32+(x//8))*2,"VRAM")
  local tx,ty=x%8,y%8
  local b=memory.read_u8(chr+(ent&0x3FF)*32+ty*4+(tx//2),"VRAM")
  return (tx%2==0) and (b&0xF) or ((b>>4)&0xF)
end
local function barpx(x,y) return bgpx(3,x,y) end
local function glyph(x0,y0)
  local o={}
  for dy=0,11 do for dx=0,11 do o[#o+1]=string.format("%x",barpx(x0+dx,y0+dy)) end end
  return table.concat(o)
end
local function blank(g) return g:match("^0+$")~=nil end
local function norm(g)
  local v,order={},{}
  for c in g:gmatch("%x") do if c~="0" and not v[c] then v[c]=true end end
  for c in pairs(v) do order[#order+1]=c end
  table.sort(order)
  local r={} for i,c in ipairs(order) do r[c]=string.format("%x",i) end
  return (g:gsub("%x",function(c) if c=="0" then return "0" end return r[c] end))
end
local TA="222111122220221111112220221122112220211222211220211222211220211111111220211111111220211222211220211222211220211222211220222222222200000000000000"
local TB="211111112220211111111220211222211220211222211220211111112220211111111220211222211220211222211220211111111220211111112220222222222200000000000000"
local function dist(a,b) local d=0 for i=1,#a do if a:sub(i,i)~=b:sub(i,i) then d=d+1 end end return d end
local function classify(g)
  local m=norm(g)
  local da,db=dist(m,TA),dist(m,TB)
  if da<db and da<=36 then return "A" end
  if db<=da and db<=36 then return "B" end
  return "?"
end
local function bar()
  local g={}
  for i=0,7 do g[i]=glyph(59+15*i,134) end
  return g
end
local function prompt()
  local g=bar() local s={}
  for i=0,7 do if blank(g[i]) then return nil end end
  for i=0,7 do local c=classify(g[i]); if c=="?" then return nil end s[i]=c end
  return table.concat(s,"",0,7), g
end
local function lvhash() local h=5381 for y=8,44 do for x=196,236 do h=((h*33)+bgpx(1,x,y))&0x7fffffff end end return h end
local function dump(mem,addr,len,path)
  local fh=assert(io.open(path,"wb")); local parts={}
  for o=0,len-1,4096 do local c,n={},math.min(4096,len-o)
    for i=0,n-1,4 do local v=memory.read_u32_le(addr+o+i,mem)
      c[#c+1]=string.char(v&0xFF,(v>>8)&0xFF,(v>>16)&0xFF,(v>>24)&0xFF) end
    parts[#parts+1]=table.concat(c) end
  fh:write(table.concat(parts)); fh:close()
end
client.speedmode(6400); client.SetSoundOn(false)
-- 1) 攻略入口
savestate.load(dir.."f1-f1-d05-044-new-day.state"); frame(30)
local n=0
for i=1,80 do press("A",5,70); n=i
  if memory.read_u16_le(0x04000000)==0x1b40 then break end end
W(string.format("== entry: %d A presses, disp=%04x", n, memory.read_u16_le(0x04000000)))
-- 2) 穿过教学对白，等真正的提示条
local seq,g,rounds_seen
local tries=0
while tries<40 do
  press("A",5,90); tries=tries+1
  for s=1,6 do
    local q,gg=prompt()
    if q then seq,g=q,gg; break end
    frame(30)
  end
  if seq then break end
end
if not seq then W("NO PROMPT after "..tries.." A presses"); client.screenshot(mgd.."verify-noprompt.png"); client.exit() end
W(string.format("prompt found after %d A presses: %s", tries, seq))
client.screenshot(mgd.."verify-prompt.png"); savestate.save(mgd.."verify-prompt.state")
-- 3) 等提示消失后输入
local waited=0
while waited<1200 do local q=prompt(); if not q then break end frame(20); waited=waited+20 end
W(string.format("prompt hidden after %d frames", waited))
local H0=lvhash(); dump("IWRAM",0x03000000,0x4000,mgd.."v-iw0.bin"); dump("EWRAM",0x02000000,0x40000,mgd.."v-ew0.bin")
W(string.format("before input: lvhash=%08x", H0))
for c in seq:gmatch(".") do press(c,4,8) end
frame(60); client.screenshot(mgd.."verify-typed.png")
-- 4) 观察结果
local H1=lvhash()
W(string.format("after input: lvhash=%08x changed=%s", H1, tostring(H1~=H0)))
-- 按 A 收尾并再看下一题
for i=1,6 do
  press("A",5,80)
  local q=prompt()
  if q then W(string.format("next prompt=%s (presses=%d)", q, i)); client.screenshot(mgd.."verify-next.png"); savestate.save(mgd.."verify-next.state"); break end
end
dump("IWRAM",0x03000000,0x4000,mgd.."v-iw1.bin"); dump("EWRAM",0x02000000,0x40000,mgd.."v-ew1.bin")
W(string.format("end lvhash=%08x", lvhash()))
client.screenshot(mgd.."verify-end.png")
W("done"); client.exit()
