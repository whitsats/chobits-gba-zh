client.speedmode(6400)
client.SetSoundOn(false)
out = "D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i = 1, n do emu.frameadvance() end end
function press(k, h, r) for i = 1, h do joypad.set({[k] = true}); emu.frameadvance() end for i = 1, r do joypad.set({}); emu.frameadvance() end end
function steps(k, n) for i = 1, n do press(k, 4, 16) end end
local log = assert(io.open(out .. "scan-diffbytes.log", "a"))
local function mark(s) log:write(s .. " " .. emu.framecount() .. "\n"); log:flush() end
local function in_list()
  local m = function(a) return memory.read_u16_le(a, "System Bus") end
  return m(0x4000000) == 0x1740 and m(0x4000008) == 0x1f03 and m(0x400000a) == 0x1e06
end
local function open_list()
  press("Start", 5, 300); adv(20)
  press("Right", 5, 110); press("Right", 5, 110); press("A", 6, 240); adv(40)
  steps("Down", 3); adv(24); press("A", 6, 260); adv(40)
end
local ok, err = pcall(function()
  for line in io.lines(out .. "diffbytes.txt") do
    local off, val = line:match("^(%d+)%s+(%d+)$")
    off, val = tonumber(off), tonumber(val)
    local tag = string.format("b%02x", off)
    savestate.load(out .. "f1-title.state"); adv(22)
    memory.write_u8(0x3f, 0x00, "SRAM")
    memory.write_u8(off, val, "SRAM")
    open_list()
    if not in_list() then mark(tag .. " NOT IN LIST") else
      savestate.save(out .. "sd-open.state")
      local plays = {}
      for _, row in ipairs({8, 9, 10}) do
        savestate.load(out .. "sd-open.state")
        memory.write_u8(0x3f, 0x00, "SRAM")
        memory.write_u8(off, val, "SRAM")
        steps("Down", row); adv(16); press("A", 6, 140); adv(24)
        if not in_list() then plays[#plays + 1] = row end
      end
      mark(string.format("%s val=%02x plays=%s", tag, val, table.concat(plays, ",")))
      if #plays > 0 then
        client.screenshot(out .. "sd-" .. tag .. "-hit.png")
      end
    end
  end
end)
if not ok then mark("ERR " .. tostring(err)) end
mark("done"); log:close(); client.exit()
