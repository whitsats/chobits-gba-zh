-- 从即时存档转储 IWRAM，用于定位 VM 命令流缓冲区。
-- 用法: EmuHawk.exe --lua="D:/Code/Chobits/gba/tools/port/dump_vm_state.lua" <rom>
client.speedmode(6400)
client.SetSoundOn(false)
local out = "D:/Code/Chobits/gba/local/analysis/vm/"
local states = {
    { "prologue", "d01-after-name" },
    { "day1", "cleanwalk-d01-01-new-day" },
    { "map2", "cleanwalkb-d02-01-map" },
    { "title", "f1-title" },
}
local log = assert(io.open(out .. "dump.log", "w"))
local function adv(n) for _ = 1, n do emu.frameadvance() end end
local ok, err = pcall(function()
    for _, s in ipairs(states) do
        local tag, name = s[1], s[2]
        local okload = pcall(function() savestate.load(out .. name .. ".state") end)
        if not okload then
            -- 存档不在 vm/ 下，回退到 full-qa/
            savestate.load("D:/Code/Chobits/gba/local/full-qa/" .. name .. ".state")
        end
        adv(4)
        local f = assert(io.open(out .. "iwram-" .. tag .. ".bin", "wb"))
        local buf = {}
        for i = 0, 0x7fff do
            buf[#buf + 1] = string.char(memory.read_u8(0x03000000 + i, "IWRAM"))
            if #buf == 4096 then f:write(table.concat(buf)); buf = {} end
        end
        f:write(table.concat(buf)); f:close()
        local ptr = memory.read_u32_le(0x030033f0, "IWRAM")
        log:write(string.format("%s %s ptr=%08x frame=%d\n", tag, name, ptr, emu.framecount()))
    end
end)
if not ok then log:write("ERR " .. tostring(err) .. "\n") end
log:write("done\n")
log:close()
client.exit()
