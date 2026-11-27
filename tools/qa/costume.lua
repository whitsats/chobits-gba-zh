client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end for i=1,r do joypad.set({}); emu.frameadvance() end end
function steps(k,n) for i=1,n do press(k,4,18) end end
local log=assert(io.open(out.."costume.log","w"))
local function mark(s) log:write(s.." "..emu.framecount().."\n"); log:flush() end
local function head()
  local t={} for i=0,0x8f do t[#t+1]=string.format("%02x",memory.read_u8(i,"SRAM")) end
  return table.concat(t)
end
local ok,err=pcall(function()
  savestate.load(out.."em-menu.state"); adv(12)
  press("A",6,250); adv(60)
  mark("open "..head())
  savestate.save(out.."co-open.state")
  for i=1,6 do
    savestate.load(out.."co-open.state"); adv(10)
    steps("Down",i); adv(20)
    client.screenshot(out.."co-sel"..i..".png")
    press("A",6,220); adv(50)
    client.screenshot(out.."co-ok"..i..".png")
    mark(string.format("sel%d %s",i,head()))
  end
  -- 翻页
  savestate.load(out.."co-open.state"); adv(10)
  for p=1,4 do
    press("R",6,220); adv(40)
    client.screenshot(out.."co-page"..(p+1)..".png")
    mark(string.format("page%d %s",p+1,head()))
  end
end)
if not ok then mark("ERR "..tostring(err)) end
mark("done"); log:close(); client.exit()
