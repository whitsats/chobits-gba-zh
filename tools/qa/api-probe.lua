out="D:/Code/Chobits/gba/local/full-qa/"
local log=assert(io.open(out.."api-probe.log","w"))
local function w(s) log:write(s.."\n"); log:flush() end
w("start")
local names={"event.onmemorywrite","event.onmemoryexecute","event.on_bus_write","event.on_bus_exec",
 "memory.registerwrite","memory.registerexec","memory.registerread","memory.getregister",
 "memory.usememorydomain","memory.getcurrentmemorydomain",
 "emu.addmemorycallback","emu.addcodecallback","savestate.save","joypad.set"}
for _,n in ipairs(names) do
  local ok,v=pcall(function() return loadstring("return "..n)() end)
  w(string.format("%-30s ok=%s type=%s", n, tostring(ok), type(v)))
end
w("done"); log:close(); client.exit()
