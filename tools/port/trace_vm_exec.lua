-- 在 VM 派发器入口下执行断点，记录真实命令字与栈指针。
client.speedmode(6400)
client.SetSoundOn(false)
local out = "D:/Code/Chobits/gba/local/analysis/vm/"
local STATE = "cleanwalkb-d02-02-entered"
local LIMIT = 4000
local log = assert(io.open(out .. "exec-" .. STATE .. ".log", "w"))
local n = 0
local function u32(a) return memory.read_u32_le(a, "IWRAM") end
local function cb(addr)
    n = n + 1
    if n > LIMIT then return end
    local ptr = u32(0x030033f0)
    local op = 0
    if ptr >= 4 then op = u32(0x030023d0 + ptr - 4) end
    log:write(string.format("%d pc=%08x ptr=%08x op=%08x r0=%08x r1=%08x r2=%08x r3=%08x lr=%08x\n",
        n, emu.getregister("PC"), ptr, op,
        emu.getregister("R0"), emu.getregister("R1"), emu.getregister("R2"),
        emu.getregister("R3"), emu.getregister("LR")))
    if n % 50 == 0 then log:flush() end
end
local ok, err = pcall(function()
    savestate.load("D:/Code/Chobits/gba/local/full-qa/" .. STATE .. ".state")
    for _ = 1, 3 do emu.frameadvance() end
    event.on_bus_exec(cb, 0x08007C60)
    for _ = 1, 180 do emu.frameadvance() end
end)
log:write("ERR " .. tostring(err) .. "\n")
log:write("hits " .. n .. " ok=" .. tostring(ok) .. "\n")
log:close()
client.exit()
