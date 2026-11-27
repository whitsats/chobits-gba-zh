client.speedmode(6400)
client.SetSoundOn(false)
out = "D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i = 1, n do emu.frameadvance() end end
function press(k, h, r) for i = 1, h do joypad.set({[k] = true}); emu.frameadvance() end for i = 1, r do joypad.set({}); emu.frameadvance() end end
function steps(k, n) for i = 1, n do press(k, 4, 16) end end
function skip(n) for i = 1, n do press("B", 150, 6) end end
local log = assert(io.open(out .. "trace30row0.log", "w"))
local function mark(s) log:write(s .. " " .. emu.framecount() .. "\n"); log:flush() end
local function in_list()
  local m = function(a) return memory.read_u16_le(a, "System Bus") end
  return m(0x4000000) == 0x1740 and m(0x4000008) == 0x1f03 and m(0x400000a) == 0x1e06
end
local function st(tag)
  mark(string.format("%s 30=%02x 3f=%02x 3e=%02x 60=%02x 61=%02x 62=%02x 63=%02x 64=%02x list=%s",
    tag, memory.read_u8(0x30, "SRAM"), memory.read_u8(0x3f, "SRAM"), memory.read_u8(0x3e, "SRAM"),
    memory.read_u8(0x60, "SRAM"), memory.read_u8(0x61, "SRAM"), memory.read_u8(0x62, "SRAM"),
    memory.read_u8(0x63, "SRAM"), memory.read_u8(0x64, "SRAM"), tostring(in_list())))
end
local ok, err = pcall(function()
  savestate.load(out .. "f1-title.state"); adv(24)
  st("A-title")
  press("Start", 5, 300); adv(20); st("B-start-menu")
  press("Right", 5, 110); press("Right", 5, 110); press("A", 6, 240); adv(40); st("C-extra-menu")
  client.screenshot(out .. "t30r0-extra.png")
  steps("Down", 3); adv(24); st("D-extra-item4")
  press("A", 6, 260); adv(40); st("E-list-open")
  client.screenshot(out .. "t30r0-list.png")
  steps("Down", 0); adv(18); st("F-cursor-row9")
  press("A", 6, 150); adv(40); st("G-play-start")
  client.screenshot(out .. "t30r0-play.png")
  for i = 1, 24 do
    skip(6)
    local a = memory.read_u8(0x30, "SRAM")
    st(string.format("H-skip%02d", i))
    if a ~= 0 then break end
  end
  st("I-after-play")
  client.screenshot(out .. "t30r0-afterplay.png")
end)
if not ok then mark("ERR " .. tostring(err)) end
mark("done"); log:close(); client.exit()
