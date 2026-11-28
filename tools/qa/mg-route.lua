-- mg-route.lua：单一脚本从干净启动走到小游戏（0x1B40），并记录整条 DISPCNT 路径。
-- 键序：Start → A（0x1740 名字输入）→ Start → Start（确认框）→ Left → A（0x1760）→ 之后纯 A。
local dir="D:/Code/Chobits/gba/local/full-qa/mg/"
local plan={}
for line in io.lines(dir.."route-plan.txt") do local k,v=line:match("^([%w_]+)=(.*)$"); if k then plan[k]=v end end
local f=assert(io.open(dir.."route.log","a"))
local function W(s) f:write(s.."\n"); f:flush() end
local function frame(n) for i=1,n do emu.frameadvance() end end
local function press(k)
  joypad.set({[k]=true}); frame(6); joypad.set({}); frame(34)
end
local target=tonumber(plan.target or "1b40",16)
local function disp() return memory.read_u16_le(0x04000000) end
savestate.load(plan.state or "D:/Code/Chobits/gba/local/full-qa/f1-title.state"); frame(90)
W(string.format("== route start state=%s target=%04x disp=%04x", plan.state or "f1-title.state", target, disp()))
local last=disp()
local function step(tag,k)
  press(k)
  local d=disp()
  if d~=last then W(string.format("  %-10s %-5s disp=%04x (was %04x)", tag, k, d, last)); last=d end
  return d
end
-- 入口序列
step("title","Start"); step("title","A")
if last~=0x1740 then W(string.format("WARN: 未进入名字输入，当前 %04x", last)) end
step("name","Start"); step("name","Start")
step("confirm","Left"); step("confirm","A")
W(string.format("after entry disp=%04x", last))
-- 纯 A 推进
local stuck, prev = 0, last
for i=1, tonumber(plan.presses or 500) do
  local d=step("story","A")
  if d==prev then stuck=stuck+1 else stuck=0; prev=d end
  if d==target then
    W(string.format("REACHED target %04x at press %d", target, i))
    client.screenshot(dir.."route-x1b40.png")
    savestate.save(dir.."route-x1b40.state")
    break
  end
  if stuck>=60 then W(string.format("stuck at %04x after %d presses", d, i)); break end
  if i%100==0 then W(string.format("  ...i=%d disp=%04x", i, d)) end
end
W(string.format("route end disp=%04x", disp()))
client.screenshot(dir.."route-end.png")
client.exit()
