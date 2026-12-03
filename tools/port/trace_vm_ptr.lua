-- 用读写断点观察 VM 栈指针 0x030033F0 是否被访问。
client.speedmode(6400)
client.SetSoundOn(false)
local out = "D:/Code/Chobits/gba/local/analysis/vm/"
local states = { "cleanwalkb-d02-02-entered", "d01-after-name", "cleanwalk-d01-01-new-day" }
local log = assert(io.open(out .. "ptr-trace.log", "w"))
local function u32(a) return memory.read_u32_le(a, "IWRAM") end
local ok, err = pcall(function()
    for _, st in ipairs(states) do
        savestate.load("D:/Code/Chobits/gba/local/full-qa/" .. st .. ".state")
        for _ = 1, 10 do emu.frameadvance() end
        local nr, nw = 0, 0
        local idr = event.on_bus_read(function(addr, value, size)
            nr = nr + 1
            if nr <= 8 then
                log:write(string.format("%s R pc=%08x addr=%08x val=%08x ptr=%08x\n",
                    st, emu.getregister("PC"), addr, value or 0, u32(0x030033f0)))
            end
        end, 0x030033F0)
        local idw = event.on_bus_write(function(addr, value, size)
            nw = nw + 1
            if nw <= 8 then
                log:write(string.format("%s W pc=%08x addr=%08x val=%08x\n",
                    st, emu.getregister("PC"), addr, value or 0))
            end
        end, 0x030033F0)
        for _ = 1, 120 do emu.frameadvance() end
        log:write(string.format("%s reads=%d writes=%d ptr_end=%08x\n", st, nr, nw, u32(0x030033f0)))
        event.unregisterbyid(idr)
        event.unregisterbyid(idw)
    end
end)
log:write("ERR " .. tostring(err) .. "\n")
log:close()
client.exit()
