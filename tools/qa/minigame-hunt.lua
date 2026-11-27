client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end for i=1,r do joypad.set({}); emu.frameadvance() end end
function steps(k,n) for i=1,n do press(k,4,18) end end
local log=assert(io.open(out.."minigame-hunt.log","w"))
local function mark(s) log:write(s.." "..emu.framecount().."\n"); log:flush() end
local function head()
  local t={} for i=0,0x8f do t[#t+1]=string.format("%02x",memory.read_u8(i,"SRAM")) end
  return table.concat(t)
end
local base=out.."f1-f1-d05-038-map"
local ok,err=pcall(function()
  savestate.load(base..".state"); adv(20)
  client.screenshot(out.."mg-day-start.png")
  mark("day-start "..head())
  press("A",6,240); adv(40)
  client.screenshot(out.."mg-map.png")
  mark("map "..head())
  savestate.save(out.."mg-map.state")
  for i=0,7 do
    savestate.load(out.."mg-map.state"); adv(10)
    if i>0 then steps("Down",i); adv(20) end
    client.screenshot(out.."mg-sel"..i..".png")
    press("A",6,240); adv(60)
    client.screenshot(out.."mg-enter"..i..".png")
    mark(string.format("loc%d %s",i,head()))
  end
end)
if not ok then mark("ERR "..tostring(err)) end
mark("done"); log:close(); client.exit()
