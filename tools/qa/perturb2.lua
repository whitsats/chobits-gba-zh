client.speedmode(6400)
client.SetSoundOn(false)
out = "D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i = 1, n do emu.frameadvance() end end
function press(k, h, r) for i = 1, h do joypad.set({[k] = true}); emu.frameadvance() end for i = 1, r do joypad.set({}); emu.frameadvance() end end
function steps(k, n) for i = 1, n do press(k, 4, 16) end end
function skip(n) for i = 1, n do press("B", 194, 6) end end
local log = assert(io.open(out .. "perturb2.log", "w"))
function mark(s) log:write(s .. " " .. emu.framecount() .. "\n"); log:flush() end
local function in_list()
  local m = function(a) return memory.read_u16_le(a, "System Bus") end
  return m(0x4000000) == 0x1740 and m(0x4000008) == 0x1f03 and m(0x400000a) == 0x1e06
end
local function zero(dom, from, to, step)
  step = step or 1
  for a = from, to, step do memory.write_u8(a, 0, dom) end
end
local ok, err = pcall(function()
  savestate.load(out .. "f1-list.state"); adv(30)
  savestate.save(out .. "p2-base.state")
  mark("base in_list=" .. tostring(in_list()))
  local cases = {
    {name = "none", fn = function() end},
    {name = "sram", fn = function() zero("SRAM", 0, 0x1ffff, 1) end},
    {name = "ewram", fn = function() zero("EWRAM", 0, 0x3ffff, 1) end},
    {name = "iwram-low", fn = function() zero("IWRAM", 0, 0x6fff, 1) end},
  }
  for _, c in ipairs(cases) do
    savestate.load(out .. "p2-base.state"); adv(10)
    press("B", 30, 300); adv(40)
    mark("case " .. c.name .. " left_list=" .. tostring(not in_list()))
    c.fn(); adv(10)
    press("A", 6, 260); adv(50)
    local opened = in_list()
    mark("case " .. c.name .. " reopened=" .. tostring(opened))
    client.screenshot(out .. "p2-" .. c.name .. "-list.png")
    if opened then
      savestate.save(out .. "p2-open.state")
      for _, row in ipairs({0, 9}) do
        savestate.load(out .. "p2-open.state")
        steps("Down", row); adv(18)
        press("A", 6, 150); adv(30)
        mark(string.format("case %s row %d left=%s", c.name, row, tostring(not in_list())))
        client.screenshot(out .. "p2-" .. c.name .. "-row" .. row .. ".png")
        for i = 1, 20 do skip(1) end
      end
    end
  end
end)
if not ok then mark("ERR " .. tostring(err)) end
mark("done"); log:close(); client.exit()
