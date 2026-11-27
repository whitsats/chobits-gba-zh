client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end for i=1,r do joypad.set({}); emu.frameadvance() end end
function restore(tag) savestate.load(out..tag..".state") end
function steps(k,n) for i=1,n do press(k,4,16) end end
local log=assert(io.open(out.."probe-ep-list2.log","w"))
function mark(s) log:write(s.." "..emu.framecount().."\n"); log:flush() end
local ok,err=pcall(function()
  restore("e1-final")
  adv(40)
  press("Start",5,300); press("Right",5,90); press("Right",5,90); press("A",6,200)
  client.screenshot(out.."el-extra.png")
  for i=1,5 do
    steps("Down",1); adv(15)
    client.screenshot(out.."el-extra-item-"..i..".png")
  end
  -- 回到第一项再进第四项（Episode）
  steps("Up",4); adv(10)
  steps("Down",3); press("A",6,240); adv(30)
  client.screenshot(out.."el-list-top.png"); mark("list top")
  for i=1,11 do
    steps("Down",1); adv(18)
    client.screenshot(out..string.format("el-list-%02d.png",i))
  end
  mark("done scrolling")
end)
if not ok then mark("ERR "..tostring(err)) end
mark("done"); log:close(); client.exit()
