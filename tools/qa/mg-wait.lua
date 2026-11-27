-- mg-wait.lua：等到「字母条揭示完成」再截一帧 + 存状态。
-- 判据不靠固定帧数，而靠 BG3 tilemap 字母条区域的字节校验值连续 N 个采样不变。
-- plan.txt 参数: state, mode=wait|burst, maxframes, stable, dump, seq, gap, prewait
local out = "D:/Code/Chobits/gba/local/full-qa/"
local dir = out .. "mg/"
local function adv(n) for i = 1, n do emu.frameadvance() end end
local function press(k, h, r)
  for i = 1, h do joypad.set({[k] = true}); emu.frameadvance() end
  for i = 1, r do joypad.set({}); emu.frameadvance() end
end
local plan = {}
for line in io.lines(dir .. "plan.txt") do
  local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
  if k then plan[k] = v end
end
local log = assert(io.open(dir .. "wait.log", "a"))
local function mark(s) log:write(tostring(s) .. "\n"); log:flush() end
local function disp() return string.format("%04x", memory.read_u16_le(0x4000000, "System Bus")) end

-- 字母条：BG3 tilemap 0xE000 起，y=16..18 行（实测 y134-145），每行 32 项
local function bar_sum()
  local s = 0
  for ty = 16, 18 do
    for tx = 7, 22 do
      s = s + memory.read_u16_le(0xE000 + (ty * 32 + tx) * 2, "VRAM")
    end
  end
  return s
end
local function bar_bytes()
  local t = {}
  for i = 0, 0x2ff do t[#t + 1] = string.format("%02x", memory.read_u8(0xE000 + i, "VRAM")) end
  return table.concat(t)
end

client.speedmode(6400)
savestate.load(dir .. plan.state)
adv(20)
local mode = plan.mode or "wait"

if mode == "wait" then
  local maxf = tonumber(plan.maxframes or 3000)
  local need = tonumber(plan.stable or 20)
  local minf = tonumber(plan.minframes or 780)   -- 逐字母揭示实测需 ~720 帧，太早的"稳定"是假稳定
  local last, same, f = nil, 0, 0
  while f < maxf do
    local s = bar_sum()
    if s == last then same = same + 1 else same = 0; last = s end
    if f >= minf and same >= need then break end
    adv(6); f = f + 6
  end
  adv(2)
  mark(string.format("wait state=%s frames=%d stable_samples=%d disp=%s", plan.state, f, same, disp()))
  client.screenshot(dir .. plan.tag .. ".png")
  savestate.save(dir .. plan.tag .. ".state")
  if plan.dump and plan.dump ~= "" then
    local fh = assert(io.open(dir .. plan.dump, "wb"))
    local buf = {}
    for a = 0, 0x3fff do
      buf[#buf + 1] = string.char(memory.read_u8(a, "IWRAM"))
      if #buf == 4096 then fh:write(table.concat(buf)); buf = {} end
    end
    fh:write(table.concat(buf)); fh:close()
    local fv = assert(io.open(dir .. plan.dump .. ".vram", "wb"))
    fv:write(bar_bytes()); fv:close()
  end
elseif mode == "burstwait" then
  -- 回放后直接等到下一题揭示完成再截一帧：一次运行完成「回放 + 验收」
  adv(tonumber(plan.prewait or 0))
  local gap = tonumber(plan.gap or 8)
  for c in tostring(plan.seq):gmatch(".") do
    joypad.set({[c] = true}); adv(4)
    joypad.set({}); adv(math.max(gap - 4, 1))
  end
  local maxf = tonumber(plan.maxframes or 1100)
  local need = tonumber(plan.stable or 10)
  local minf = tonumber(plan.minframes or 760)
  local last, same, f = nil, 0, 0
  while f < maxf do
    local s = bar_sum()
    if s == last then same = same + 1 else same = 0; last = s end
    if f >= minf and same >= need then break end
    adv(6); f = f + 6
  end
  adv(2)
  mark(string.format("burstwait state=%s seq=%s waited=%d disp=%s", plan.state, plan.seq, f, disp()))
  client.screenshot(dir .. plan.tag .. ".png")
  savestate.save(dir .. plan.tag .. ".state")
elseif mode == "burst" then
  local pre = tonumber(plan.prewait or 0)
  adv(pre)
  local gap = tonumber(plan.gap or 8)
  for c in tostring(plan.seq):gmatch(".") do
    joypad.set({[c] = true}); adv(4)
    joypad.set({}); adv(math.max(gap - 4, 1))
  end
  adv(tonumber(plan.tailwait or 240))
  mark(string.format("burst state=%s seq=%s gap=%d disp=%s", plan.state, plan.seq, gap, disp()))
  client.screenshot(dir .. plan.tag .. ".png")
  savestate.save(dir .. plan.tag .. ".state")
end
log:close()
client.exit()
