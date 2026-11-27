out="D:/Code/Chobits/gba/local/full-qa/"
local log=assert(io.open(out.."cb3.log","w"))
local function w(s) log:write(s.."\n"); log:flush() end
local fired=0
local function cb(a,v) fired=fired+1; w(string.format("HIT %08x=%02x pc=%08x",a,v,emu.getregister("PC"))) end
local ok,err=pcall(function()
  w("scopes: "..tostring(event.availableScopes and event.availableScopes() and table.concat(event.availableScopes(),",")))
  w("can_params: "..tostring(event.can_use_callback_params and event.can_use_callback_params()))
end)
if not ok then w("ERR "..tostring(err)) end
w("try A "..tostring(pcall(function() return event.on_bus_write("t1",cb,0x03002EC7) end)))
w("try B "..tostring(pcall(function() return event.on_bus_write("t2",cb,0x2EC7,"IWRAM") end)))
w("try C "..tostring(pcall(function() return event.onmemorywrite("t3",cb,0x2EC7,"IWRAM") end)))
w("try D "..tostring(pcall(function() return event.on_bus_write(cb,0x03002EC7,"System Bus") end)))
emu.frameadvance(); emu.frameadvance()
w("write "..tostring(pcall(function() memory.write_u8(0x2EC7,0x5A,"IWRAM") end)))
for i=1,3 do emu.frameadvance() end
w("fired="..fired)
w("done"); log:close(); client.exit()
