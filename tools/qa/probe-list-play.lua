client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end for i=1,r do joypad.set({}); emu.frameadvance() end end
function restore(tag) savestate.load(out..tag..".state") end
function save(tag) savestate.save(out..tag..".state") end
function steps(k,n) for i=1,n do press(k,4,16) end end
function skip(n) for i=1,n do press("B",194,6) end end
local log=assert(io.open(out.."probe-list-play.log","w"))
function mark(s) log:write(s.." "..emu.framecount().."\n"); log:flush() end
local function flags()
  return string.format("%02x/%02x",memory.read_u8(0x2ec7,"IWRAM"),memory.read_u8(0x2ec8,"IWRAM"))
end
local function in_list()
  local m=function(a) return memory.read_u16_le(a,"System Bus") end
  return m(0x4000000)==0x1740 and m(0x4000008)==0x1f03 and m(0x400000a)==0x1e06
end
local function open_list(from_title)
  if from_title then
    press("Start",5,300); press("Right",5,90); press("Right",5,90); press("A",6,200)
    steps("Down",3); adv(20)
  end
  press("A",6,240); adv(30)
end
local function probe(prefix, row)
  steps("Down",row); adv(16)
  client.screenshot(out..prefix.."-row"..row.."-sel.png")
  press("A",6,150); adv(20)
  local left=not in_list()
  client.screenshot(out..prefix.."-row"..row.."-open.png")
  mark(string.format("%s row %d left_list=%s", prefix, row, tostring(left)))
  for i=1,10 do skip(1) end
  client.screenshot(out..prefix.."-row"..row.."-after.png")
end
local ok,err=pcall(function()
  restore("cleared-option-open"); adv(30)
  mark("state cleared-option-open flags "..flags())
  save("tmp-list-base")
  open_list(false)
  mark("list opened flags "..flags())
  for row=0,10 do
    restore("tmp-list-base"); open_list(false)
    probe("lpA", row)
  end
  restore("e1-final"); adv(30)
  mark("state e1-final flags "..flags())
  save("tmp-list-base2")
  open_list(true)
  mark("list2 opened flags "..flags())
  for row=0,10 do
    restore("tmp-list-base2"); open_list(true)
    probe("lpB", row)
  end
end)
if not ok then mark("ERR "..tostring(err)) end
mark("done"); log:close(); client.exit()
