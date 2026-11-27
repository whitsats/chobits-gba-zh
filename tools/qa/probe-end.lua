client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
label = label or "f1"
function adv(n) for i=1,n do emu.frameadvance() end end
function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end for i=1,r do joypad.set({}); emu.frameadvance() end end
function save(tag) savestate.save(out..label.."-"..tag..".state") end
function restore(tag) savestate.load(out..tag..".state") end
function steps(k,n) for i=1,n do press(k,4,16) end end
function skip(n) for i=1,n do press("B",194,6) end end
local log=assert(io.open(out.."probe-end-("..label..").log","w"))
function mark(s) log:write(s.." "..emu.framecount().."\n"); log:flush() end
local function flags()
  return string.format("%02x/%02x",memory.read_u8(0x2ec7,"IWRAM"),memory.read_u8(0x2ec8,"IWRAM"))
end
local function in_list()
  local m=function(a) return memory.read_u16_le(a,"System Bus") end
  return m(0x4000000)==0x1740 and m(0x4000008)==0x1f03 and m(0x400000a)==0x1e06
end
local ok,err=pcall(function()
  restore(label.."-title"); adv(30)
  mark("title flags "..flags())
  client.screenshot(out..label.."-title-check.png")
  -- 读档界面：看三项能力值
  press("Start",5,300); adv(20)
  client.screenshot(out..label.."-title-menu.png")
  press("Right",5,110); press("A",6,240); adv(50)
  client.screenshot(out..label.."-load-slots.png"); mark("load screen")
  for i=1,3 do steps("Down",1); adv(20); client.screenshot(out..label.."-slot-"..i..".png") end
  press("B",6,200); adv(30)
  -- 章节回顾
  press("Start",5,300); adv(20)
  press("Right",5,110); press("Right",5,110); press("A",6,240); adv(40)
  client.screenshot(out..label.."-extra-menu.png"); mark("extra menu")
  steps("Down",3); adv(24); press("A",6,260); adv(40)
  client.screenshot(out..label.."-list.png")
  mark("list open="..tostring(in_list()).." flags "..flags())
  save("list")
  if in_list() then
    for row=0,10 do
      restore(label.."-list")
      steps("Down",row); adv(18)
      press("A",6,150); adv(26)
      local left = not in_list()
      mark(string.format("row %d left=%s", row, tostring(left)))
      client.screenshot(out..label.."-row"..string.format("%02d",row)..".png")
      for i=1,10 do skip(1) end
    end
  else
    mark("ERROR not in list")
  end
end)
if not ok then mark("ERR "..tostring(err)) end
mark("done"); log:close(); client.exit()
