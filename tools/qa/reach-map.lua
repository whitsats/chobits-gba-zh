client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end for i=1,r do joypad.set({}); emu.frameadvance() end end
function steps(k,n) for i=1,n do press(k,5,22) end end
local log=assert(io.open(out.."reach-map.log","w"))
local function mark(s) log:write(s.." "..emu.framecount().."\n"); log:flush() end
local function disp()
  return string.format("%04x/%04x/%04x",memory.read_u16_le(0x4000000,"System Bus"),memory.read_u16_le(0x4000008,"System Bus"),memory.read_u16_le(0x400000a,"System Bus"))
end
local MAP="1f40/1f83/1e06"
local ok,err=pcall(function()
  savestate.load(out.."f1-f1-d05-044-new-day.state"); adv(30)
  mark("start disp="..disp())
  local reached=false
  for i=1,80 do
    press("A",5,70)
    if disp()==MAP then reached=true; mark("map at press "..i.." disp="..disp()); break end
  end
  if not reached then mark("no map after 80 A presses disp="..disp()) end
  client.screenshot(out.."rm-map.png")
  if reached then
    savestate.save(out.."rm-map.state")
    -- 试 A 进入
    press("A",6,240); adv(120)
    mark("afterA disp="..disp())
    client.screenshot(out.."rm-enter.png")
    -- 试方向移动后 A
    savestate.load(out.."rm-map.state"); adv(20)
    steps("Down",2); adv(30); client.screenshot(out.."rm-down2.png"); mark("down2 disp="..disp())
    press("A",6,260); adv(140); client.screenshot(out.."rm-down2-enter.png"); mark("down2A disp="..disp())
    savestate.load(out.."rm-map.state"); adv(20)
    steps("Up",1); adv(30); client.screenshot(out.."rm-up1.png"); mark("up1 disp="..disp())
    press("A",6,260); adv(140); client.screenshot(out.."rm-up1-enter.png"); mark("up1A disp="..disp())
  end
end)
if not ok then mark("ERR "..tostring(err)) end
mark("done"); log:close(); client.exit()
