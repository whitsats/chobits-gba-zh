-- mg-advance.lua：从名字确认对话框开始，按真实键推进剧情，记录 DISPCNT 每一步变化并截帧/存状态。
local dir="D:/Code/Chobits/gba/local/full-qa/mg/"
local f=assert(io.open(dir.."advance.log","a"))
local function W(s) f:write(s.."\n"); f:flush() end
local function frame(n) for i=1,n do emu.frameadvance() end end
local function press(k) joypad.set({[k]=true}); frame(8); joypad.set({}); frame(70) end
savestate.load(dir.."ne3-hit.state"); frame(60)
local last=memory.read_u16_le(0x04000000)
W(string.format("== start disp=%04x", last))
for i=1,120 do
  press("A")
  local d=memory.read_u16_le(0x04000000)
  if d~=last then
    W(string.format("%2d A disp=%04x (was %04x)", i, d, last))
    client.screenshot(dir..string.format("adv-%02d.png", i))
    savestate.save(dir..string.format("adv-%02x.state", d))
    last=d
    if d==0x1b40 then W("REACHED 1b40"); break end
  end
  if i%20==0 then W(string.format("  ...i=%d disp=%04x", i, d)) end
end
client.screenshot(dir.."adv-end.png")
W(string.format("end disp=%04x", memory.read_u16_le(0x04000000)))
client.exit()
