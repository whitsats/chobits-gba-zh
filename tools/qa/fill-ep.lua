client.speedmode(6400)
client.SetSoundOn(false)
out = "D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i = 1, n do emu.frameadvance() end end
function press(k, h, r) for i = 1, h do joypad.set({[k] = true}); emu.frameadvance() end for i = 1, r do joypad.set({}); emu.frameadvance() end end
function steps(k, n) for i = 1, n do press(k, 4, 16) end end
local log = assert(io.open(out .. "fill-ep.log", "a"))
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
local function probe(tag, rows)
  savestate.save(out .. "fe-open.state")
  local plays = {}
  for _, row in ipairs(rows) do
    savestate.load(out .. "fe-open.state")
    steps("Down", row); adv(16)
    press("A", 6, 140); adv(30)
    local left = not in_list()
    if left then plays[#plays + 1] = row end
    client.screenshot(out .. "fe-" .. tag .. "-row" .. string.format("%02d", row) .. ".png")
  end
  return plays
end
local ok, err = pcall(function()
  for line in io.lines(out .. "fill-eps.txt") do
    local ep = tonumber(line)
    if ep then
      local m, f = 0, 0
      if ep <= 8 then m = 1 << (ep - 1) else f = 1 << (ep - 9) end
      local tag = string.format("ep%02d", ep)
      savestate.load(out .. "f1-title.state"); adv(22)
      memory.write_u8(0x30, m, "SRAM"); memory.write_u8(0x3f, f, "SRAM")
      open_list()
      mark(string.format("%s set m=%02x f=%02x open=%s", tag, m, f, tostring(in_list())))
      client.screenshot(out .. "fe-" .. tag .. "-list.png")
      local plays = probe(tag, {0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10})
      mark(string.format("%s plays=%s", tag, table.concat(plays, ",")))
      -- 复原：清零后重进列表，确认该行变灰
      savestate.load(out .. "f1-title.state"); adv(22)
      memory.write_u8(0x30, 0, "SRAM"); memory.write_u8(0x3f, 0, "SRAM")
      open_list()
      local back = probe(tag .. "-revert", {ep})
      mark(string.format("%s revert plays=%s", tag, table.concat(back, ",")))
    end
  end
end)
if not ok then mark("ERR " .. tostring(err)) end
mark("done"); log:close(); client.exit()
