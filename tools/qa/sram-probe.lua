client.speedmode(6400)
client.SetSoundOn(false)
out = "D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i = 1, n do emu.frameadvance() end end
function press(k, h, r) for i = 1, h do joypad.set({[k] = true}); emu.frameadvance() end for i = 1, r do joypad.set({}); emu.frameadvance() end end
function steps(k, n) for i = 1, n do press(k, 4, 16) end end
function skip(n) for i = 1, n do press("B", 194, 6) end end
local log = assert(io.open(out .. "sram-probe.log", "w"))
function mark(s) log:write(s .. " " .. emu.framecount() .. "\n"); log:flush() end
local function in_list()
  local m = function(a) return memory.read_u16_le(a, "System Bus") end
  return m(0x4000000) == 0x1740 and m(0x4000008) == 0x1f03 and m(0x400000a) == 0x1e06
end
local function open_list()
  press("Start", 5, 300); adv(20)
  press("Right", 5, 110); press("Right", 5, 110); press("A", 6, 240); adv(40)
  steps("Down", 3); adv(24); press("A", 6, 260); adv(40)
end
local function probe_all(tag)
  for row = 0, 10 do
    savestate.load(out .. "sp-open.state")
    steps("Down", row); adv(18)
    press("A", 6, 150); adv(26)
    mark(string.format("%s row %d left=%s", tag, row, tostring(not in_list())))
    client.screenshot(out .. "sp-" .. tag .. "-row" .. string.format("%02d", row) .. ".png")
    for i = 1, 20 do skip(1) end
  end
end
local ok, err = pcall(function()
  local cases = {
    {tag = "base", fn = function() end},
    {tag = "b3f-00", fn = function() memory.write_u8(0x3f, 0x00, "SRAM") end},
    {tag = "b3f-02", fn = function() memory.write_u8(0x3f, 0x02, "SRAM") end},
    {tag = "b3f-ff", fn = function() memory.write_u8(0x3f, 0xFF, "SRAM") end},
  }
  for _, c in ipairs(cases) do
    savestate.load(out .. "f1-title.state"); adv(24)
    c.fn(); adv(4)
    mark(string.format("%s wrote, sram3f=%02x sram3e=%02x", c.tag,
      memory.read_u8(0x3f, "SRAM"), memory.read_u8(0x3e, "SRAM")))
    open_list()
    mark(string.format("%s list_open=%s sram3f=%02x", c.tag, tostring(in_list()), memory.read_u8(0x3f, "SRAM")))
    client.screenshot(out .. "sp-" .. c.tag .. "-list.png")
    if in_list() then
      savestate.save(out .. "sp-open.state")
      probe_all(c.tag)
    else
      mark(c.tag .. " NOT IN LIST")
    end
  end
end)
if not ok then mark("ERR " .. tostring(err)) end
mark("done"); log:close(); client.exit()
