client.speedmode(6400)
client.SetSoundOn(false)
out = "D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i = 1, n do emu.frameadvance() end end
function press(k, h, r) for i = 1, h do joypad.set({[k] = true}); emu.frameadvance() end for i = 1, r do joypad.set({}); emu.frameadvance() end end
function steps(k, n) for i = 1, n do press(k, 4, 16) end end
function skip(n) for i = 1, n do press("B", 194, 6) end end
local log = assert(io.open(out .. "perturb-list.log", "w"))
function mark(s) log:write(s .. " " .. emu.framecount() .. "\n"); log:flush() end
local function in_list()
  local m = function(a) return memory.read_u16_le(a, "System Bus") end
  return m(0x4000000) == 0x1740 and m(0x4000008) == 0x1f03 and m(0x400000a) == 0x1e06
end
local function zero(dom, from, to)
  for a = from, to, 1 do memory.write_u8(a, 0, dom) end
end
-- 离开列表回到附加菜单，再重新打开
local function reopen()
  press("B", 6, 120)
  adv(20)
end
local function probe(row)
  steps("Down", row); adv(16)
  press("A", 6, 150); adv(26)
  local left = not in_list()
  for i = 1, 20 do skip(1) end
  return left
end
local ok, err = pcall(function()
  savestate.load(out .. "f1-list.state"); adv(20)
  savestate.save(out .. "pl-base.state")
  mark("base flags " .. string.format("%02x/%02x", memory.read_u8(0x2ec7, "IWRAM"), memory.read_u8(0x2ec8, "IWRAM")))
  local cases = {
    {name = "none", fn = function() end},
    {name = "ewram", fn = function() zero("EWRAM", 0, 0x3ffff) end},
    {name = "iwram-low", fn = function() zero("IWRAM", 0, 0x6fff) end},
    {name = "iwram-mid", fn = function() zero("IWRAM", 0x2000, 0x2fff) end},
  }
  for _, c in ipairs(cases) do
    savestate.load(out .. "pl-base.state"); adv(10)
    reopen()
    mark("case " .. c.name .. " back-in-menu in_list=" .. tostring(in_list()))
    c.fn()
    adv(10)
    press("A", 6, 240); adv(40)
    local opened = in_list()
    mark("case " .. c.name .. " reopened list=" .. tostring(opened))
    client.screenshot(out .. "pl-" .. c.name .. "-list.png")
    if opened then
      for _, row in ipairs({0, 9}) do
        savestate.save(out .. "pl-tmp.state")
        local left = probe(row)
        mark(string.format("case %s row %d left=%s", c.name, row, tostring(left)))
        client.screenshot(out .. "pl-" .. c.name .. "-row" .. row .. ".png")
        savestate.load(out .. "pl-tmp.state")
      end
    end
  end
end)
if not ok then mark("ERR " .. tostring(err)) end
mark("done"); log:close(); client.exit()
