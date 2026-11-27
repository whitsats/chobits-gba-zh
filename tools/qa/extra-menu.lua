client.speedmode(6400)
client.SetSoundOn(false)
out = "D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i = 1, n do emu.frameadvance() end end
function press(k, h, r) for i = 1, h do joypad.set({[k] = true}); emu.frameadvance() end for i = 1, r do joypad.set({}); emu.frameadvance() end end
function steps(k, n) for i = 1, n do press(k, 4, 18) end end
local log = assert(io.open(out .. "extra-menu.log", "w"))
local function mark(s) log:write(s .. " " .. emu.framecount() .. "\n"); log:flush() end
local function head()
  local t = {}
  for i = 0, 0x8f do t[#t + 1] = string.format("%02x", memory.read_u8(i, "SRAM")) end
  return table.concat(t)
end
local ok, err = pcall(function()
  savestate.load(out .. "f1-title.state"); adv(24)
  mark("base " .. head())
  press("Start", 5, 300); adv(20)
  press("Right", 5, 110); press("Right", 5, 110); press("A", 6, 250); adv(50)
  client.screenshot(out .. "em-menu.png")
  mark("menu-open " .. head())
  savestate.save(out .. "em-menu.state")
  for item = 0, 6 do
    savestate.load(out .. "em-menu.state"); adv(12)
    if item > 0 then steps("Down", item); adv(20) end
    client.screenshot(out .. "em-item" .. item .. "-sel.png")
    press("A", 6, 250); adv(60)
    client.screenshot(out .. "em-item" .. item .. "-open.png")
    mark(string.format("item%d afterA %s", item, head()))
    -- 在里面按几次 A / Down 看看有没有子选项
    for k = 1, 3 do
      press("A", 6, 200); adv(40)
      client.screenshot(out .. "em-item" .. item .. "-a" .. k .. ".png")
      mark(string.format("item%d a%d %s", item, k, head()))
    end
    press("B", 30, 260); adv(40)
    client.screenshot(out .. "em-item" .. item .. "-back.png")
    mark(string.format("item%d back %s", item, head()))
  end
end)
if not ok then mark("ERR " .. tostring(err)) end
mark("done"); log:close(); client.exit()
