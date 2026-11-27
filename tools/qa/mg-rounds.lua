-- mg-rounds.lua：plan.txt 驱动的三种模式
--   advance : 按一次 A 推进对白，存 a.state
--   probe   : 不按键，连拍 60 帧（间隔 4 帧）n01..n60.png
--   replay  : 先等 wait 帧（对齐提示显示完），再按 seq（字母串，如 AABBAABB）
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
  -- 每个采样点同时存 PNG 与 savestate：回放时直接从「提示已显示完」的那一帧起步，
  -- 避免跨进程的固定帧等待错位。
  for i = 1, tonumber(plan.count or 130) do
    client.screenshot(string.format("%sn%02d.png", dir, i))
    savestate.save(string.format("%sn%02d.state", dir, i))
    for f = 1, 6 do emu.frameadvance() end
  end
  if plan.dump_iwram and plan.dump_iwram ~= "" then
    local f = assert(io.open(dir .. plan.dump_iwram, "wb"))
    local buf = {}
    for a = 0, 0x3fff do
      buf[#buf + 1] = string.char(memory.read_u8(a, "IWRAM"))
      if #buf == 4096 then f:write(table.concat(buf)); buf = {} end
    end
    f:write(table.concat(buf)); f:close()
    mark("dump_iwram -> " .. plan.dump_iwram)
  end
  if plan.dump_vram and plan.dump_vram ~= "" then
    local f = assert(io.open(dir .. plan.dump_vram, "wb"))
    local buf = {}
    for a = 0, 0x17fff do
      buf[#buf + 1] = string.char(memory.read_u8(a, "VRAM"))
      if #buf == 4096 then f:write(table.concat(buf)); buf = {} end
    end
    f:write(table.concat(buf)); f:close()
    local g = assert(io.open(dir .. "pal.bin", "wb"))
    local pb = {}
    for a = 0, 0x3ff do pb[#pb+1] = string.char(memory.read_u8(a, "PALRAM")) end
    g:write(table.concat(pb)); g:close()
    mark("dump_vram -> " .. plan.dump_vram)
  end
elseif mode == "schedule" then
  -- 按「绿色光标到达第 i 个字母」的绝对帧偏移逐键输入（节奏对齐，非固定间隔）
  mark("sram_before " .. head())
  local cur, last = 0, 0
  for item in tostring(plan.offsets):gmatch("[^,]+") do
    local off, key = item:match("(%d+):(%a)")
    off, key = tonumber(off), key
    if off and key then
      if off > cur then adv(off - cur); cur = off end
      joypad.set({[key] = true}); emu.frameadvance(); emu.frameadvance()
      joypad.set({}); emu.frameadvance(); emu.frameadvance()
      cur = cur + 4
      mark(string.format("press %s at frame %d %s", key, off, head()))
    end
  end
  adv(180)
  client.screenshot(dir .. "r.png")
  mark("sram_final " .. head() .. " disp=" .. disp())
  savestate.save(dir .. "r.state")
else
  local wait = tonumber(plan.wait or "0")
  mark("sram_before " .. head())
  adv(wait)
  mark(string.format("wait=%d keys=%s", wait, tostring(plan.seq)))
  for c in tostring(plan.seq):gmatch(".") do
    press(c, 6, 26); adv(10)
    mark(string.format("after(%s) %s", c, head()))
  end
  adv(160)
  client.screenshot(dir .. "r.png")
  mark("sram_final " .. head() .. " disp=" .. disp())
  savestate.save(dir .. "r.state")
end
log:close(); client.exit()
