client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end for i=1,r do joypad.set({}); emu.frameadvance() end end
function skip(n) for i=1,n do press("B",194,6) end end
function restore(tag) savestate.load(out..tag..".state") end
local log=assert(io.open(out.."trace-flags.log","w"))
function mark(s) log:write(s.." "..emu.framecount().."\n"); log:flush() end
local function hexdump(a,n)
  local t={}
  for i=0,n-1 do t[#t+1]=string.format("%02x",memory.read_u8(a+i,"System Bus")) end
  return table.concat(t)
end
local hits=0
local function onwrite(addr,value)
  if hits>40 then return end
  hits=hits+1
  local pc=memory.getregister("PC")
  local lr=memory.getregister("LR")
  local r0=memory.getregister("R0")
  local r1=memory.getregister("R1")
  local r2=memory.getregister("R2")
  local r3=memory.getregister("R3")
  mark(string.format("write %08x=%02x pc=%08x lr=%08x r0=%08x r1=%08x r2=%08x r3=%08x",
    addr,value,pc,lr,r0,r1,r2,r3))
  mark("  ram 2e80: "..hexdump(0x03002e80,0x50))
end
local ok,err=pcall(function()
  event.onmemorywrite(onwrite, 0x03002EC7, "System Bus")
  event.onmemorywrite(onwrite, 0x03002EC8, "System Bus")
  restore("e1-e1-d14-32-entered")
  mark("start "..hexdump(0x03002EC0,0x10))
  for i=1,120 do
    skip(1)
    if i%10==0 then mark(string.format("tick %d %s", i, hexdump(0x03002EC0,0x10))) end
  end
  mark("end "..hexdump(0x03002EC0,0x10))
end)
if not ok then mark("ERR "..tostring(err)) end
mark("done"); log:close(); client.exit()
