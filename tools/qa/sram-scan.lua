client.speedmode(6400)
client.SetSoundOn(false)
out = "D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i = 1, n do emu.frameadvance() end end
function press(k, h, r) for i = 1, h do joypad.set({[k] = true}); emu.frameadvance() end for i = 1, r do joypad.set({}); emu.frameadvance() end end
function steps(k, n) for i = 1, n do press(k, 4, 16) end end
local log = assert(io.open(out .. "sram-scan.log", "a"))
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
local addr = 0x3f
local ok, err = pcall(function()
  for line in io.lines(out .. "sram-cases.txt") do
    local v = tonumber(line)
    if v then
      local tag = string.format("v%02x", v)
      savestate.load(out .. "f1-title.state"); adv(24)
      memory.write_u8(addr, v, "SRAM")
      mark(string.format("%s write sram3f=%02x", tag, memory.read_u8(addr, "SRAM")))
      open_list()
      local opened = in_list()
      mark(string.format("%s list_open=%s", tag, tostring(opened)))
      if opened then
        client.screenshot(out .. "ss-" .. tag .. "-list.png")
        savestate.save(out .. "ss-open.state")
        local plays = {}
        for row = 0, 10 do
          savestate.load(out .. "ss-open.state")
          steps("Down", row); adv(16)
          press("A", 6, 140); adv(24)
          local left = not in_list()
          if left then plays[#plays + 1] = row end
          mark(string.format("%s row %d left=%s", tag, row, tostring(left)))
        end
        mark(tag .. " plays=" .. table.concat(plays, ","))
      else
        mark(tag .. " NOT IN LIST")
      end
    end
  end
end)
if not ok then mark("ERR " .. tostring(err)) end
mark("done"); log:close(); client.exit()
