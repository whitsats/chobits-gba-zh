-- 探针 2：确认存档是否载入、执行断点是否真的触发。
client.speedmode(6400)
client.SetSoundOn(false)
local out = "D:/Code/Chobits/gba/local/analysis/vm/"
local log = assert(io.open(out .. "hookprobe2.log", "w"))
local ok, err = pcall(function()
    savestate.load("D:/Code/Chobits/gba/local/full-qa/cleanwalkb-d02-02-entered.state")
    for _ = 1, 30 do emu.frameadvance() end
    log:write("frame=" .. emu.framecount() .. "\n")
    local regs = emu.getregisters()
    for k, v in pairs(regs) do log:write(string.format("reg %s=%s\n", tostring(k), tostring(v))) end
    client.screenshot(out .. "probe_state.png")
    local n = 0
    local seen = 0
    event.on_bus_exec_any(function(addr)
        n = n + 1
        if seen < 12 then
            seen = seen + 1
            log:write(string.format("exec %08x pc=%s\n", addr, tostring(emu.getregister("PC"))))
        end
    end)
    for _ = 1, 5 do emu.frameadvance() end
    log:write("exec_any hits=" .. n .. "\n")
end)
log:write("ERR " .. tostring(err) .. " ok=" .. tostring(ok) .. "\n")
log:close()
client.exit()
