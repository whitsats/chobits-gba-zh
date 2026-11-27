-- mg-capture.lua：小游戏对话推进 + 每步截图/存档，供 mg-scan.py 找提示帧
local out = "D:/Code/Chobits/gba/local/full-qa/"
local dir = out .. "mg/"
local function adv(n) for i=1,n do emu.frameadvance() end end
function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end for i=1,r do joypad.set({}); emu.frameadvance() end end
savestate.load(out .. "mp-game.state"); adv(20)
for i=1,26 do
  press("A",5,60)
  client.screenshot(string.format("%sp%02d.png", dir, i))
  savestate.save(string.format("%ss%02d.state", dir, i))
end
client.exit()
