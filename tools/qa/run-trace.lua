client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
label = "f7"
start_state = "fresh-file-key1"
first_day, last_day = 1, 14

function adv(n) for i=1,n do emu.frameadvance() end end
function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end for i=1,r do joypad.set({}); emu.frameadvance() end end
local log=assert(io.open(out.."run-"..label..".log","w"))
function mark(s) log:write(s.." "..emu.framecount().."\n"); log:flush() end
function save(tag) savestate.save(out..label.."-"..tag..".state"); mark("save "..tag) end
function restore(tag) savestate.load(out..tag..".state"); mark("load "..tag) end
function shot(name) mark(name); client.screenshot(out..label.."-"..name..".png") end
function steps(key,n) for i=1,n do press(key,4,16) end end
function skip(n) for i=1,n do press("B",194,6) end end
function telemetry(tag)
  local iw=function(a) return memory.read_u8(a,"IWRAM") end
  mark(string.format("%s schedule=%02x phase=%02x mode=%02x day=%02x",
    tag, iw(0x3cd0), iw(0x3cde), iw(0x3ce0), iw(0x3cdd)))
end
function corner() steps("Up",12); steps("Left",22) end
function locate(x,y) corner(); steps("Down",y); steps("Right",x); adv(18) end
function dump_region(tag,domain,size)
  local f=assert(io.open(out..tag..".bin","wb"))
  local buf={}
  for i=0,size-1 do
    buf[#buf+1]=string.char(memory.read_u8(i,domain))
    if #buf==4096 then f:write(table.concat(buf));buf={} end
  end
  f:write(table.concat(buf)); f:close()
end
function flags()
  return string.format("%02x/%02x",memory.read_u8(0x2ec7,"IWRAM"),memory.read_u8(0x2ec8,"IWRAM"))
end

local wlog=assert(io.open(out.."trace-writes-"..label..".log","w"))
local whits=0
local function onwrite(addr,value)
  if whits>80 then return end
  whits=whits+1
  local pc=memory.getregister("PC")
  local lr=memory.getregister("LR")
  local line=string.format("WRITE %08x=%02x pc=%08x lr=%08x r0=%08x r1=%08x r2=%08x r3=%08x r4=%08x r5=%08x r6=%08x r7=%08x",
    addr,value,pc,lr,
    memory.getregister("R0"),memory.getregister("R1"),memory.getregister("R2"),memory.getregister("R3"),
    memory.getregister("R4"),memory.getregister("R5"),memory.getregister("R6"),memory.getregister("R7"))
  wlog:write(line)
  wlog:write("\n")
  wlog:flush()
end

local ok,err=pcall(function()
  event.onmemorywrite(onwrite, 0x03002EC7, "System Bus")
  event.onmemorywrite(onwrite, 0x03002EC8, "System Bus")
  event.onmemorywrite(onwrite, 0x03002EC6, "System Bus")
  restore(start_state)
  dofile(out.."route.lua")
  dofile(out.."route-policy.lua")
  mark("start "..start_state.." flags "..flags())
  run_guide(first_day,last_day,label)
  mark("route end flags "..flags())
  for i=1,80 do
    skip(1)
    if i%10==0 then mark("flags "..flags()) end
  end
  shot("title")
  save("title")
  mark("title flags "..flags())
end)
if not ok then mark("ERR "..tostring(err)) end
mark("done"); wlog:close(); log:close(); client.exit()
