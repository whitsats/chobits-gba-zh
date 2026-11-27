-- mg-rounds.lua：三种模式，由 mg-run.py 写 plan.txt 驱动
--   advance : 按一次 A，保存 a.state（推进一句对白）
--   probe   : 不按键，连拍 capture 帧（提示序列会自动逐字母出现）
--   replay  : 先等 wait 帧（对齐到提示显示完），再按 seq 回放
local out = "D:/Code/Chobits/gba/local/full-qa/"
local dir = out .. "mg/"
local function adv(n) for i=1,n do emu.frameadvance() end end
function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end for i=1,r do joypad.set({}); emu.frameadvance() end end
local plan = {}
for line in io.lines(dir .. "plan.txt") do
  local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
  if k then plan[k] = v end
end
local log = assert(io.open(dir .. "run.log", "a"))
local function mark(s) log:write(tostring(s) .. "\n"); log:flush() end
local function head()
  local t = {} for i = 0, 0x8f do t[#t+1] = string.format("%02x", memory.read_u8(i, "SRAM")) end
  return table.concat(t)
end
local function disp() return string.format("%04x", memory.read_u16_le(0x4000000, "System Bus")) end
savestate.load(dir .. plan.state); adv(20)
local mode = plan.mode or "probe"
mark(string.format("== round%s mode=%s state=%s disp=%s", plan.round or "?", mode, plan.state, disp()))
if mode == "advance" then
  press("A", 5, 40); adv(40)
  savestate.save(dir .. "a.state")
  mark("advance -> a.state disp=" .. disp())
elseif mode == "probe" then
  mark("sram0 " .. head())
  for i = 1, 50 do
    client.screenshot(string.format("%sn%02d.png", dir, i))
    for f = 1, 5 do emu.frameadvance() end
  end
else
  mark("sram_before " .. head())
  local wait = tonumber(plan.wait or "0")
  adv(wait)
  local map = {}
  for id, key in tostring(plan.map):gmatch("(%d+)(%a)") do map[tonumber(id)] = key end
  local keys = {}
  for d in tostring(plan.seq):gmatch("%d+") do keys[#keys+1] = map[tonumber(d)] or "A" end
  mark("wait=" .. wait .. " keys " .. table.concat(keys, ","))
  for i, k in ipairs(keys) do
    press(k, 6, 30); adv(14)
    mark(string.format("after%d(%s) %s", i, k, head()))
  end
  adv(140)
  client.screenshot(dir .. "r.png")
  mark("sram_final " .. head() .. " disp=" .. disp())
  savestate.save(dir .. "r.state")
end
log:close(); client.exit()
