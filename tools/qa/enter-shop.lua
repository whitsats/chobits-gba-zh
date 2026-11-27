client.speedmode(6400)
client.SetSoundOn(false)
out = "D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i = 1, n do emu.frameadvance() end end
function press(k, h, r) for i = 1, h do joypad.set({[k] = true}); emu.frameadvance() end for i = 1, r do joypad.set({}); emu.frameadvance() end end
function steps(k, n) for i = 1, n do press(k, 4, 18) end end
local log = assert(io.open(out .. "enter-shop.log", "w"))
local function mark(s) log:write(s .. " " .. emu.framecount() .. "\n"); log:flush() end
local function disp()
  return string.format("%04x/%04x/%04x",
    memory.read_u16_le(0x4000000, "System Bus"),
    memory.read_u16_le(0x4000008, "System Bus"),
    memory.read_u16_le(0x400000a, "System Bus"))
end
local function head()
  local t = {}
  for i = 0, 0x8f do t[#t + 1] = string.format("%02x", memory.read_u8(i, "SRAM")) end
  return table.concat(t)
end
local ok, err = pcall(function()
  savestate.load(out .. "f1-f1-d05-038-map.state"); adv(20)
  mark("map disp=" .. disp() .. " " .. head())
  local base = disp()
  local cases = {
    {n = "A-short", f = function() press("A", 4, 60) end},
    {n = "A-long", f = function() press("A", 20, 200) end},
    {n = "A-wait", f = function() press("A", 6, 400) end},
    {n = "A-A", f = function() press("A", 6, 60); press("A", 6, 200) end},
    {n = "Start", f = function() press("Start", 6, 200) end},
    {n = "B", f = function() press("B", 6, 200) end},
    {n = "Right-A", f = function() steps("Right", 1); adv(20); press("A", 6, 200) end},
    {n = "Up-A", f = function() steps("Up", 1); adv(20); press("A", 6, 200) end},
    {n = "A-Right", f = function() press("A", 6, 60); steps("Right", 1); adv(20); press("A", 6, 200) end},
  }
  for _, c in ipairs(cases) do
    savestate.load(out .. "f1-f1-d05-038-map.state"); adv(14)
    c.f(); adv(150)
    local d = disp()
    mark(string.format("%s disp=%s changed=%s %s", c.n, d, tostring(d ~= base), head()))
    client.screenshot(out .. "es-" .. c.n .. ".png")
  end
end)
if not ok then mark("ERR " .. tostring(err)) end
mark("done"); log:close(); client.exit()
