client.speedmode(6400)
client.SetSoundOn(false)
out = "D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i = 1, n do emu.frameadvance() end end
function press(k, h, r) for i = 1, h do joypad.set({[k] = true}); emu.frameadvance() end for i = 1, r do joypad.set({}); emu.frameadvance() end end
function steps(k, n) for i = 1, n do press(k, 4, 16) end end
function skip(n) for i = 1, n do press("B", 194, 6) end end
local log = assert(io.open(out .. "bit-calibrate.log", "w"))
function mark(s) log:write(s .. " " .. emu.framecount() .. "\n"); log:flush() end
local function in_list()
  local m = function(a) return memory.read_u16_le(a, "System Bus") end
  return m(0x4000000) == 0x1740 and m(0x4000008) == 0x1f03 and m(0x400000a) == 0x1e06
end
local function flags()
  return string.format("%02x/%02x", memory.read_u8(0x2ec7, "IWRAM"), memory.read_u8(0x2ec8, "IWRAM"))
end
local function open_list()
  press("Start", 5, 300); adv(20)
  press("Right", 5, 110); press("Right", 5, 110); press("A", 6, 240); adv(40)
  steps("Down", 3); adv(24); press("A", 6, 260); adv(40)
end
local ok, err = pcall(function()
  -- 同时给出已有实证的三种组合，作为对照
  local cases = {
    {name = "all-clear", b7 = 0x00, b8 = 0x00},
    {name = "known-9", b7 = 0x00, b8 = 0x01},
    {name = "known-10", b7 = 0x00, b8 = 0x02},
    {name = "known-8", b7 = 0x80, b8 = 0x00},
  }
  for bit = 0, 7 do
    cases[#cases + 1] = {name = "bit" .. bit .. "-2ec7", b7 = 1 << bit, b8 = 0x00}
  end
  for bit = 0, 1 do
    cases[#cases + 1] = {name = "bit" .. bit .. "-2ec8", b7 = 0x00, b8 = 1 << bit}
  end
  for _, c in ipairs(cases) do
    savestate.load(out .. "f1-title.state"); adv(24)
    memory.write_u8(0x2ec6, 0x00, "IWRAM")
    memory.write_u8(0x2ec7, c.b7, "IWRAM")
    memory.write_u8(0x2ec8, c.b8, "IWRAM")
    adv(10)
    mark(string.format("case %s set flags %s", c.name, flags()))
    open_list()
    client.screenshot(out .. "cal-" .. c.name .. "-list.png")
    mark(string.format("case %s list open=%s flags %s", c.name, tostring(in_list()), flags()))
    if in_list() then
      savestate.save(out .. "cal-base.state")
      for row = 0, 10 do
        savestate.load(out .. "cal-base.state")
        steps("Down", row); adv(18)
        press("A", 6, 150); adv(26)
        local left = not in_list()
        mark(string.format("case %s row %d left=%s", c.name, row, tostring(left)))
        client.screenshot(out .. "cal-" .. c.name .. "-row" .. string.format("%02d", row) .. ".png")
        for i = 1, 20 do skip(1) end
      end
    else
      mark(string.format("case %s ERROR not in list", c.name))
    end
  end
end)
if not ok then mark("ERR " .. tostring(err)) end
mark("done"); log:close(); client.exit()
