-- mg-story.lua：从给定 state 出发，用真实按键推进剧情，直到 DISPCNT 达到目标（默认 0x1b40）。
-- 每个 DISPCNT 变化都记录、截帧、另存 state；遇到疑似选项时插入方向键。
local dir="D:/Code/Chobits/gba/local/full-qa/mg/"
local plan={}
for line in io.lines(dir.."story-plan.txt") do local k,v=line:match("^([%w_]+)=(.*)$"); if k then plan[k]=v end end
local f=assert(io.open(dir.."story.log","a"))
local function W(s) f:write(s.."\n"); f:flush() end
local function frame(n) for i=1,n do emu.frameadvance() end end
local function press(k, hold)
  joypad.set({[k]=true}); frame(hold or 6); joypad.set({}); frame(34)
end
local target=tonumber(plan.target or "1b40",16)
savestate.load(dir..(plan.state or "adv-end.state")); frame(40)
W(string.format("== story start state=%s target=%04x", plan.state or "adv-end.state", target))
local last=memory.read_u16_le(0x04000000)
W(string.format("start disp=%04x", last))
local trail={last}
for i=1, tonumber(plan.presses or 400) do
  -- 每 6 次 A 插入一次 Down（应对上下排列的选项），每 12 次插入一次 Right
  local k="A"
  if i%12==0 then k="Right" elseif i%6==0 then k="Down" end
  press(k)
  local d=memory.read_u16_le(0x04000000)
  if d~=last then
    W(string.format("%3d %-5s disp=%04x (was %04x)", i, k, d, last))
    client.screenshot(dir..string.format("st-%03d-%04x.png", i, d))
    savestate.save(dir..string.format("st-%04x.state", d))
    last=d; trail[#trail+1]=d
    if d==target then W("REACHED TARGET"); break end
  end
  if i%50==0 then W(string.format("  ...i=%d disp=%04x", i, d)) end
end
W(string.format("end disp=%04x", memory.read_u16_le(0x04000000)))
client.screenshot(dir.."story-end.png")
client.exit()
