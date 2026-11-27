-- mg-vramhash.lua：全帧哈希（VRAM 96K + PALRAM + OAM），判断按键是否真的改变画面。
-- 用法：state 路径写在 local/full-qa/mg/hash-plan.txt 的 state=<path>
local dir="D:/Code/Chobits/gba/local/full-qa/mg/"
local plan={}
for line in io.lines(dir.."hash-plan.txt") do local k,v=line:match("^([%w_]+)=(.*)$"); if k then plan[k]=v end end
local f=assert(io.open(dir.."vramhash.log","a"))
local function W(s) f:write(s.."\n"); f:flush() end
local function h32(addr,domain,len)
  local h=5381
  for o=0,len-4,4 do local v=memory.read_u32_le(addr+o,domain) h=((h*33)+v)&0x7fffffff end
  return h
end
local function fullhash()
  local a=h32(0x00000,"VRAM",0x18000)
  local b=h32(0x00000000,"PALRAM",0x400)
  local c=h32(0x00000000,"OAM",0x400)
  return string.format("%08x/%08x/%08x",a,b,c)
end
local function frame(n) for i=1,n do emu.frameadvance() end end
savestate.load(plan.state); frame(60)
W(string.format("== state=%s disp=%04x hash=%s", plan.state, memory.read_u16_le(0x04000000), fullhash()))
for _,k in ipairs({"A","Start","Down","A"}) do
  local before=fullhash()
  joypad.set({[k]=true}); frame(8); joypad.set({}); frame(60)
  local after=fullhash()
  W(string.format("  %-5s disp=%04x hash=%s changed=%s", k, memory.read_u16_le(0x04000000), after, tostring(before~=after)))
end
W("end")
client.exit()
