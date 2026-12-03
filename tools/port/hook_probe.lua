-- 验证执行断点 API 是否可用：钩住载入瞬间的 PC。
client.speedmode(6400)
client.SetSoundOn(false)
local out = "D:/Code/Chobits/gba/local/analysis/vm/"
local log = assert(io.open(out .. "hookprobe.log", "w"))
local hits_a, hits_b = 0, 0
savestate.load("D:/Code/Chobits/gba/local/full-qa/cleanwalkb-d02-02-entered.state")
for _ = 1, 3 do emu.frameadvance() end
local pc = emu.getregister("PC")
log:write(string.format("pc=%08x\n", pc))
local ok1, e1 = pcall(function()
    event.onmemoryexecute(function(addr) hits_a = hits_a + 1 end, pc)
end)
local ok2, e2 = pcall(function()
    event.on_bus_exec(function(addr) hits_b = hits_b + 1 end, pc)
end)
for _ = 1, 60 do emu.frameadvance() end
log:write(string.format("onmemoryexecute ok=%s hits=%d err=%s\n", tostring(ok1), hits_a, tostring(e1)))
log:write(string.format("on_bus_exec ok=%s hits=%d err=%s\n", tostring(ok2), hits_b, tostring(e2)))
log:write("done\n")
log:close()
client.exit()
