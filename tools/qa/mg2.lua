client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end for i=1,r do joypad.set({}); emu.frameadvance() end end
local log=assert(io.open(out.."mg2.log","w"))
local function mark(s) log:write(s.." "..emu.framecount().."\n"); log:flush() end
local function head()
  local t={} for i=0,0x8f do t[#t+1]=string.format("%02x",memory.read_u8(i,"SRAM")) end
  return table.concat(t)
end
local ok,err=pcall(function()
  savestate.load(out.."mp-game.state"); adv(20)
  mark("at-game "..head())
  for i=1,6 do press("A",5,80) end
  adv(60); client.screenshot(out.."mg2-start.png"); mark("afterA6 "..head())
  for s=1,10 do
    adv(120); client.screenshot(out.."mg2-t"..s..".png"); mark("t"..s.." "..head())
  end
  -- 尝试按键序列
  for i=1,4 do press("B",12,20); press("A",12,26) end
  adv(120); client.screenshot(out.."mg2-input.png"); mark("afterinput "..head())
end)
if not ok then mark("ERR "..tostring(err)) end
mark("done"); log:close(); client.exit()
