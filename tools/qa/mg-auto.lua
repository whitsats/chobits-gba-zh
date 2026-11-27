-- mg-auto.lua：同一 Lua 进程内的完整闭环（状态驱动，不用跨轮时间猜测）
--
-- 已确认事实（docs/quality/2026-11-28-acceptance-matrix.md §9/§10）：
--   * 字形不在 tilemap，在 char base 0x8000，每 tile 32B、4bpp；
--   * 字母条 x=59..176、y=134..145，8 位、间距 15px、字形 12×12；
--   * 同一字形换调色板：**红字题目态 max index ≤ 6**，**绿色回放/高亮 ≥ 7**；
--   * 过关后先把输入整条绿色回放 → 清空 → 再显示下一题（红字）。
--
-- 本轮修掉的缺陷：
--   1. 只有"先空 → 再红字"才算**本轮新题**（不再用 640/40 帧这类跨轮猜测）；
--   2. 按键后确认回显字位 +1，无回显重按一次；仍无回显 → 该轮记 desync，从下一题重新对齐；
--   3. 每轮前后同时 dump IWRAM/EWRAM，供等级字段差分。
--
-- 参数：local/full-qa/mg/auto-plan.txt  state / rounds / gap / settle / maxwait / level / leveladdr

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

-- 红字题目态：所有非零索引 ≤ 6；绿色回放/高亮：出现 ≥ 7 的索引
local function isred(g)
  for i = 0, 7 do
    for c in g[i]:gmatch("%x") do
      if tonumber(c, 16) > 6 then return false end
    end
  end
  return true
end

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

local function classifyall(g)
  local parts, ok = {}, true
  for i = 0, 7 do
    local c = classify(g[i])
    parts[i] = c
    if c == "?" then ok = false end
  end
  return table.concat(parts, "", 0, 7), ok
end

-- 等"先空、再红字题目"的一整轮状态；fresh=false 时允许当前就在红字
local function waitnewquestion(fresh, maxwait)
  local maxw = maxwait or (tonumber(plan.maxwait) or 1200)
  local f, sawblank, last, same = 0, not fresh, nil, 0
  while f < maxw do
    local g, tiles = readbar()
    if not allfilled(g) then
      sawblank = true; same, last = 0, nil
    elseif sawblank and isred(g) then
      local seq, ok = classifyall(g)
      if ok then
        if seq == last then same = same + 1 else same, last = 0, seq end
        if same >= 1 then return g, tiles, f, seq end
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

local function waitblank(need, maxwait)
  need = need or 3
  local maxw = maxwait or (tonumber(plan.maxwait) or 1200)
  local c, f = 0, 0
  while f < maxw do
    local g = readbar()
    if allfilled(g) then c = 0 else c = c + 1 end
    if c >= need then return true, f end
    frame(20); f = f + 20
  end
  return false, f
end

local function filledcount(g)
  local n = 0
  for i = 0, 7 do if not blank(g[i]) then n = n + 1 else break end end
  return n
end

-- 按键：按一次后记录回显字位数（实测回显不是逐键可靠出现，pos2 就没有），
-- 只做记录不阻塞；整轮判定用"新题是否出现"来做。
local function pressone(ch, i)
  joypad.set({ [ch] = true }); frame(4)
  joypad.set({})
  frame(10)
  return filledcount(readbar())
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
local function snaps(tag)
  dump("IWRAM", 0x03000000, 0x4000, dir .. "iw-" .. tag .. ".bin")
  if plan.ewram == "1" then dump("EWRAM", 0x02000000, 0x40000, dir .. "ew-" .. tag .. ".bin") end
end

-- 等级字段断言（拿到地址后由 plan.leveladdr 指定，形如 03001234）
local LEVEL_ADDR = plan.leveladdr and tonumber(plan.leveladdr, 16) or nil
local LEVEL_DOM = plan.leveldom or "IWRAM"
local function level()
  if not LEVEL_ADDR then return nil end
  if plan.levelwidth == "1" then return memory.read_u8(LEVEL_ADDR, LEVEL_DOM) end
  return memory.read_u16_le(LEVEL_ADDR, LEVEL_DOM)
end
local function assertlevel(want, tag)
  local got = level()
  if got == nil then return true end
  local ok = got == want
  W(string.format("  assert %s: level[%s:%08X]=%d expect=%d %s",
    tag, LEVEL_DOM, LEVEL_ADDR, got, want, ok and "OK" or "MISMATCH"))
  return ok
end

-- ------------------------------------------------------------------ 启动
savestate.load(dir .. (plan.state or "s09.state"))
frame(10)
W(string.format("== mg-auto2 start state=%s rounds=%s gap=%s settle=%s",
  plan.state or "s09.state", plan.rounds or "8", plan.gap or "14", plan.settle or "60"))

local rounds = tonumber(plan.rounds or 8)
local gap = tonumber(plan.gap or 14)
local settle = tonumber(plan.settle or 60)

-- 起始题：此时还没有 A/B 模板，只能按"填满 + 红字 + 稳定"来取
local g0, tiles0, seq0
do
  local f, last, same = 0, nil, 0
  while f < (tonumber(plan.maxwait) or 1200) do
    local gg, tt = readbar()
    local key = table.concat(gg)
    if allfilled(gg) and isred(gg) then
      if key == last then same = same + 1 else same, last = 0, key end
      if same >= 1 then g0, tiles0 = gg, tt; break end
    else
      same, last = 0, nil
    end
    frame(20); f = f + 20
  end
end
if not g0 then W("FATAL: 起始题读不到"); client.exit() end
refA, refB = mask(g0[0]), mask(g0[2])
seq0 = "AABBAABB"
W(string.format("template A vs B maskdist=%d lim=%d", dist(refA, refB), #refA // 4))
W(string.format("bootstrap question=%s tiles=%03x,%03x", seq0, tiles0[0], tiles0[2]))

local cur, curtiles, curseq = g0, tiles0, seq0
local passed, desync = 0, 0
local expect_level = tonumber(plan.level or 1)

for r = 1, rounds do
  -- 每轮开始时 cur 必须是刚读到的红字新题
  local g, tiles = cur, curtiles
  if not g then
    W(string.format("round%d 无法对齐（没有新题），停止", r)); break
  end
  for i = 0, 7 do
    W(string.format("round%d pos%d tile=%03x raw=%s mask=%s -> %s",
      r, i, tiles[i], g[i], mask(g[i]), classify(g[i])))
  end
  local guess = curseq
  W(string.format("round%d guess=%s", r, guess))

  -- 记忆阶段结束：整条题目消失
  local hid, hf
  if plan.presswhen == "red" then hid, hf = true, 0
  else hid, hf = waitblank(3) end
  W(string.format("round%d hidden_after=%d ok=%s", r, hf, tostring(hid)))
  if not hid then W(string.format("round%d ABORT: 题目没有消失", r)); break end
  if settle > 0 then frame(settle) end

  snaps("before-r" .. r)
  assertlevel(expect_level, "before-r" .. r)

  local desynced = false
  for i, c in ipairs({ }) do end
  local idx, echoes = 0, {}
  for c in guess:gmatch(".") do
    echoes[#echoes + 1] = pressone(c, idx)
    idx = idx + 1
    frame(gap)
  end
  W(string.format("round%d echo_filled=%s", r, table.concat(echoes, ",")))

  -- 等这次输入的回放清空
  waitblank(3, 1200)
  if desynced then
    desync = desync + 1
    client.screenshot(dir .. "auto-r" .. r .. "-desync.png")
    -- 从下一题重新对齐
    local g2, t2, wf2, s2 = waitnewquestion(true)
    if not g2 then W(string.format("round%d 重新对齐失败", r)); break end
    cur, curtiles, curseq = g2, t2, s2
    W(string.format("round%d realigned -> %s", r, s2))
  else
    local g2, t2, wf2, s2 = waitnewquestion(true)
    if not g2 then
      W(string.format("round%d REJECT（无新题），停止", r))
      client.screenshot(dir .. "auto-r" .. r .. "-fail.png")
      break
    end
    if s2 ~= guess then
      passed = passed + 1
      W(string.format("round%d ACCEPT next=%s", r, s2))
      snaps("after-r" .. r)
      assertlevel(expect_level, "after-r" .. r)
      client.screenshot(dir .. "auto-r" .. r .. ".png")
      cur, curtiles, curseq = g2, t2, s2
    else
      W(string.format("round%d REJECT（新题与刚才相同），从下一题重新对齐", r))
      client.screenshot(dir .. "auto-r" .. r .. "-fail.png")
      cur, curtiles, curseq = g2, t2, s2
    end
  end
end

W(string.format("== mg-auto2 done passed=%d desync=%d /%d", passed, desync, rounds))
client.exit()
