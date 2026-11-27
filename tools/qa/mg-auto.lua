-- mg-auto.lua：同一 Lua 进程内的完整闭环——读字符块判题 → 等记忆阶段结束 → 立即按键 → 验证新题。
--
-- 实测依据（docs/quality/2026-11-28-acceptance-matrix.md §9）：
--   * 字形不在 tilemap（三帧 tile id 恒定），写在 char base = 2*0x4000 = 0x8000，每 tile 32B、4bpp；
--   * 字母条屏幕区域 x=59..176、y=134..145，8 个字位、间距 15px、字形 12×12；
--   * 同一字形会换调色板：题目为 4/5，绿色回放/高亮为 7/8 → 比较前按"非零索引名次"归一化；
--   * 过关后游戏把刚才的输入整条绿色回放，然后清空、再逐字揭示下一题；
--     所以必须"题目显示 → 等它消失 → 再按键"，在显示期间按键会被判错（实测 round4）。
--
-- 参数文件 local/full-qa/mg/auto-plan.txt：state / rounds / gap / settle / maxwait

local dir = "D:/Code/Chobits/gba/local/full-qa/mg/"
local plan = {}
for line in io.lines(dir .. "auto-plan.txt") do
  local k, v = line:match("^([%w_]+)=(.*)$")
  if k then plan[k] = v end
end
local log = assert(io.open(dir .. "auto.log", "a"))
local function W(s) log:write(s .. "\n"); log:flush() end
local function frame(n) for _ = 1, n do emu.frameadvance() end end

local MAP_BASE, CHR_BASE = 0xE000, 0x8000
local X0, Y0, PITCH, GW, GH = 59, 134, 15, 12, 12

local function glyph(x0, y0)
  local hofs = memory.read_u16_le(0x04000024)
  local vofs = memory.read_u16_le(0x04000026)
  local out = {}
  for dy = 0, GH - 1 do
    for dx = 0, GW - 1 do
      local mx = (x0 + dx + hofs) % 512
      local my = (y0 + dy + vofs) % 512
      local ent = memory.read_u16_le(MAP_BASE + ((my // 8) * 32 + (mx // 8)) * 2, "VRAM")
      local tile = ent & 0x3FF
      local px, py = mx % 8, my % 8
      local b = memory.read_u8(CHR_BASE + tile * 32 + py * 4 + (px // 2), "VRAM")
      local nib = (px % 2 == 0) and (b & 0x0F) or ((b >> 4) & 0x0F)
      out[#out + 1] = string.format("%x", nib)
    end
  end
  return table.concat(out)
end

local function blank(g) return g:match("^0+$") ~= nil end

local function readbar()
  local g, tiles = {}, {}
  for i = 0, 7 do
    g[i] = glyph(X0 + PITCH * i, Y0)
    local ent = memory.read_u16_le(MAP_BASE + ((Y0 // 8) * 32 + ((X0 + PITCH * i) // 8)) * 2, "VRAM")
    tiles[i] = ent & 0x3FF
  end
  return g, tiles
end

local function allfilled(g)
  for i = 0, 7 do if blank(g[i]) then return false end end
  return true
end

-- 归一化：非零调色板索引按大小排名次，消除 4/5 ↔ 7/8 的高亮平移
local function mask(g)
  local vals, order = {}, {}
  for c in g:gmatch("%x") do if c ~= "0" and not vals[c] then vals[c] = true end end
  for c in pairs(vals) do order[#order + 1] = c end
  table.sort(order)
  local rank = {}
  for i, c in ipairs(order) do rank[c] = string.format("%x", i) end
  return (g:gsub("%x", function(c) if c == "0" then return "0" end return rank[c] end))
end

local function dist(a, b)
  local d = 0
  for i = 1, #a do if a:sub(i, i) ~= b:sub(i, i) then d = d + 1 end end
  return d
end

local refA, refB = nil, nil

local function classify(g)
  if not refA or not refB then return "?" end
  local m = mask(g)
  local da, db = dist(m, refA), dist(m, refB)
  local lim = #refA // 4
  if da < db and da <= lim then return "A", da end
  if db <= da and db <= lim then return "B", db end
  return "?", math.min(da, db)
end

-- 连续 need 次采样都"填满且全部可判成 A/B"，返回字形表
local function waitquestion(need, maxwait)
  need = need or 3
  local maxw = maxwait or (tonumber(plan.maxwait) or 900)
  local last, same, f = nil, 0, 0
  while f < maxw do
    local g, tiles = readbar()
    if allfilled(g) then
      local ok, s = true, {}
      for i = 0, 7 do
        local c = classify(g[i])
        s[i] = c
        if c == "?" then ok = false end
      end
      local key = table.concat(s)
      if ok then
        if key == last then same = same + 1 else same = 0; last = key end
        if same >= need - 1 then return g, tiles, f end
      else
        same, last = 0, nil
      end
    else
      same, last = 0, nil
    end
    frame(20); f = f + 20
  end
  return nil, nil, f
end

-- 连续 need 次采样都是空条（回放结束 / 记忆阶段结束）
local function waitblank(need, maxwait)
  need = need or 3
  local maxw = maxwait or (tonumber(plan.maxwait) or 900)
  local c, f = 0, 0
  while f < maxw do
    local g = readbar()
    if allfilled(g) then c = 0 else c = c + 1 end
    if c >= need then return true, f end
    frame(20); f = f + 20
  end
  return false, f
end

-- 按下第 i 个键后，确认回显位置 i 已亮起；没亮就重按（最多 3 次）。
-- 这是把"按键时机"从固定帧数改成看回显的自适应做法。
local function filledcount(g)
  local n = 0
  for i = 0, 7 do if not blank(g[i]) then n = n + 1 else break end end
  return n
end

local function pressverified(ch, i, gap, log)
  for attempt = 1, 3 do
    joypad.set({ [ch] = true }); frame(4)
    joypad.set({})
    local want = i + 1
    local f = 0
    while f < 160 do
      frame(10); f = f + 10
      local g = readbar()
      if filledcount(g) >= want then return true, attempt end
    end
    log(string.format("  retry pos%d (attempt %d)", i, attempt))
  end
  return false, 3
end

local function press(ch, gap)
  joypad.set({ [ch] = true }); frame(4)
  joypad.set({}); frame(math.max(gap - 4, 1))
end

local function dump(mem, addr, len, path)
  local f = assert(io.open(path, "wb"))
  local parts = {}
  for o = 0, len - 1, 4096 do
    local chunk, n = {}, math.min(4096, len - o)
    for i = 0, n - 1, 4 do
      local v = memory.read_u32_le(addr + o + i, mem)
      chunk[#chunk + 1] = string.char(v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF)
    end
    parts[#parts + 1] = table.concat(chunk)
  end
  f:write(table.concat(parts)); f:close()
end
local function iwram(tag) dump("IWRAM", 0x03000000, 0x4000, dir .. "iw-" .. tag .. ".bin") end

-- ------------------------------------------------------------------ 启动
savestate.load(dir .. (plan.state or "s09.state"))
frame(10)
W(string.format("== mg-auto start state=%s rounds=%s gap=%s settle=%s",
  plan.state or "s09.state", plan.rounds or "2", plan.gap or "12", plan.settle or "40"))

-- 起始题只能按"填满且稳定"来取（此时还没有 A/B 模板）
local g0 = nil
do
  local last, same, f = nil, 0, 0
  while f < (tonumber(plan.maxwait) or 900) do
    local gg = readbar()
    local key = table.concat(gg)
    if allfilled(gg) then
      if key == last then same = same + 1 else same = 0; last = key end
      if same >= 2 then g0 = gg; break end
    else
      same, last = 0, nil
    end
    frame(20); f = f + 20
  end
end
if not g0 then W("FATAL: 起始题读不到"); client.exit() end
refA, refB = mask(g0[0]), mask(g0[2])   -- 起始题已知 AABBAABB：pos0=A, pos2=B
W(string.format("template A vs B maskdist=%d lim=%d", dist(refA, refB), #refA // 4))
W("template A=" .. refA)
W("template B=" .. refB)

local rounds = tonumber(plan.rounds or 2)
local gap = tonumber(plan.gap or 12)
local settle = tonumber(plan.settle or 40)
local passed = 0

for r = 1, rounds do
  local g, tiles, wf = waitquestion(3)
  if not g then W(string.format("round%d ABORT: 读不到题目", r)); break end
  local parts = {}
  for i = 0, 7 do
    local c, dd = classify(g[i])
    parts[#parts + 1] = c
    W(string.format("round%d pos%d tile=%03x raw=%s mask=%s -> %s (dist=%s)",
      r, i, tiles[i], g[i], mask(g[i]), c, tostring(dd)))
  end
  local guess = table.concat(parts)
  if guess:find("?") then W(string.format("round%d ABORT: 判定有 ?", r)); break end
  W(string.format("round%d guess=%s (read after %d frames)", r, guess, wf))

  -- 记忆阶段：题目消失后才允许输入（实测在显示期间按键会被判错）
  local hid, hf = waitblank(3)
  W(string.format("round%d hidden_after=%d ok=%s", r, hf, tostring(hid)))
  if settle > 0 then frame(settle) end
  iwram("before-r" .. r)
  local idx = 0
  for c in guess:gmatch(".") do
    local ok, att = pressverified(c, idx, gap, W)
    if not ok then W(string.format("round%d pos%d 三次重按仍无回显", r, idx)) end
    idx = idx + 1
    frame(gap)
  end

  -- 验收：先等这次输入的回放清空，再等新题揭示完成
  local b1 = waitblank(3, 1200)
  W(string.format("round%d echo_cleared=%s", r, tostring(b1)))
  local g2, t2 = waitquestion(3, 1200)
  if not g2 then
    W(string.format("round%d REJECT（无新题）", r))
    client.screenshot(dir .. "auto-r" .. r .. "-fail.png")
    break
  end
  local p2 = {}
  for i = 0, 7 do p2[#p2 + 1] = classify(g2[i]) end
  local seq2 = table.concat(p2)
  if seq2 ~= guess then
    passed = passed + 1
    W(string.format("round%d ACCEPT next=%s", r, seq2))
    for i = 0, 7 do W(string.format("round%d next pos%d tile=%03x raw=%s", r, i, t2[i], g2[i])) end
    iwram("after-r" .. r)
    client.screenshot(dir .. "auto-r" .. r .. ".png")
  else
    W(string.format("round%d REJECT（新题与刚才相同，无法区分）", r))
    client.screenshot(dir .. "auto-r" .. r .. "-fail.png")
    break
  end
end

W(string.format("== mg-auto done passed=%d/%d", passed, rounds))
client.exit()
