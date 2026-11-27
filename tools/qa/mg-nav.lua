-- mg-nav.lua：从标题用真实按键找小游戏入口（以 DISPCNT=1b40 为标志），每步记录全帧哈希与画面。
local dir="D:/Code/Chobits/gba/local/full-qa/mg/"
local f=assert(io.open(dir.."nav.log","w"))
local function W(s) f:write(s.."\n"); f:flush() end
local function frame(n) for i=1,n do emu.frameadvance() end end
local function press(k)
  joypad.set({[k]=true}); frame(8); joypad.set({}); frame(60)
end
savestate.load("D:/Code/Chobits/gba/local/full-qa/f1-title.state"); frame(60)
W(string.format("title disp=%04x", memory.read_u16_le(0x04000000)))
local seq={"Start","A","Down","A","Down","A","Down","A","Down","A","A","Down","A"}
for i,k in ipairs(seq) do
  press(k)
  local d=memory.read_u16_le(0x04000000)
  W(string.format("%2d %-5s disp=%04x", i, k, d))
  if d==0x1b40 then
    W("REACHED MINIGAME dispscnt=1b40")
    client.screenshot(dir.."nav-minigame.png")
    savestate.save(dir.."nav-minigame.state")
    break
  end
end
client.screenshot(dir.."nav-end.png")
client.exit()
