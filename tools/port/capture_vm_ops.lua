-- 在 VM 栈指针被读取时记录即将执行的 32 位命令字。
client.speedmode(6400)
client.SetSoundOn(false)
local out = "D:/Code/Chobits/gba/local/analysis/vm/"
local STATE, FRAMES = "cleanwalkb-d02-02-entered", 120
local BUF, PTR = 0x030023D0, 0x030033F0
local lines = {}
local ok, err = pcall(function()
    savestate.load("D:/Code/Chobits/gba/local/full-qa/" .. STATE .. ".state")
    for _ = 1, 10 do emu.frameadvance() end
    local id = event.on_bus_read(function(addr, value, size)
        local ptr = memory.read_u32_le(PTR, "IWRAM")
        local op = 0
        if ptr >= 4 then op = memory.read_u32_le(BUF + ptr - 4, "IWRAM") end
        local bytes = {}
        for k = 4, 1, -1 do
            if ptr >= k then bytes[#bytes + 1] = string.format("%02x", memory.read_u8(BUF + ptr - k, "IWRAM")) end
        end
        lines[#lines + 1] = string.format("%d %08x %08x %s", emu.framecount(), ptr, op, table.concat(bytes))
    end, 0x030033F0)
    for _ = 1, FRAMES do emu.frameadvance() end
    event.unregisterbyid(id)
end)
local f = assert(io.open(out .. "ops.txt", "w"))
f:write(table.concat(lines, "\n") .. "\n")
f:close()
local log = assert(io.open(out .. "ops.log", "w"))
log:write(string.format("%s events=%d err=%s\n", STATE, #lines, tostring(err)))
log:close()
client.exit()
