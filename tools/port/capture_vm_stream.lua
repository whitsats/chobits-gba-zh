-- 短窗口记录 VM 栈的压栈/出栈字节（内存缓冲，事后落盘）。
client.speedmode(6400)
client.SetSoundOn(false)
local out = "D:/Code/Chobits/gba/local/analysis/vm/"
local STATE, FRAMES, CAP = "cleanwalkb-d02-02-entered", 120, 30000
local BUF, PTR = 0x030023D0, 0x030033F0
local lines = {}
local ok, err = pcall(function()
    savestate.load("D:/Code/Chobits/gba/local/full-qa/" .. STATE .. ".state")
    for _ = 1, 10 do emu.frameadvance() end
    local last = memory.read_u32_le(PTR, "IWRAM")
    local id = event.on_bus_write(function(addr, value, size)
        if #lines >= CAP then return end
        local newp = memory.read_u32_le(PTR, "IWRAM")
        if newp == last + 1 then
            lines[#lines + 1] = string.format("P %d %02x", newp, memory.read_u8(BUF + newp - 1, "IWRAM"))
        elseif newp < last then
            lines[#lines + 1] = string.format("O %d", newp)
        end
        last = newp
    end, PTR)
    for _ = 1, FRAMES do emu.frameadvance() end
    event.unregisterbyid(id)
end)
local f = assert(io.open(out .. "stream-events.txt", "w"))
f:write(table.concat(lines, "\n") .. "\n")
f:close()
local log = assert(io.open(out .. "stream.log", "w"))
log:write(string.format("%s events=%d err=%s\n", STATE, #lines, tostring(err)))
log:close()
client.exit()
