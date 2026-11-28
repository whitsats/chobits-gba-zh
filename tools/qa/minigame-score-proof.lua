-- Replay the morning exercise using game inputs and verify the score writes.
-- Run against the AOCJ v0.9.4 ROM with BizHawk's mGBA core.
local out = (os.getenv("CHOBITS_QA_DIR") or "local/full-qa") .. "/"
local label = os.getenv("CHOBITS_QA_LABEL") or "minigame-proof"
local log = assert(io.open(out .. label .. ".log", "w"))

local bus = "System Bus"
local keyNames = {
    [0x001] = "A", [0x002] = "B", [0x010] = "Right", [0x020] = "Left",
    [0x040] = "Up", [0x080] = "Down", [0x100] = "R", [0x200] = "L",
}

local function write(message)
    log:write(string.format("f=%d %s\n", emu.framecount(), message))
    log:flush()
end

local function step(key)
    joypad.set(key and {[key] = true} or {})
    emu.frameadvance()
end

local function wait(frames)
    for _ = 1, frames do step() end
end

local function tap(key, hold, release)
    for _ = 1, hold do step(key) end
    wait(release)
end

local function display()
    return memory.read_u16_le(0x04000000, bus)
end

local function byte(address)
    return memory.read_u8(address, "EWRAM")
end

local scene, armed, lastCue, running = nil, nil, nil, false
local hitCounts, passed = {}, {}
local sent = 0

local function requestKey()
    if not running then return end
    local base = emu.getregister("R6") - 0x02000000
    if base < 0 or base + 0x4466 >= 0x40000 then return end
    local notesLeft = byte(base + 0x4428)
    if notesLeft < 1 or notesLeft > 8 then return end
    scene = base
    local slot = 8 - notesLeft
    local level = 1 + byte(base + 0x4427)
    local section = byte(base + 0x4435)
    local cue = string.format("%d/%d/%d", level, section, slot)
    if lastCue == cue then return end
    lastCue = cue
    local mask = memory.read_u16_le(base + 0x443A + 2 * slot, "EWRAM")
    armed = assert(keyNames[mask], string.format("unexpected exercise key %04x", mask))
    write(string.format("cue Lv %d set %d note %d %s", level, section + 1, slot + 1, armed))
end

local function recordHit()
    if not running or not scene then return end
    local r = emu.getregisters()
    assert(r.R1 == 0x02000000 + scene + 0x4433, "unexpected score field")
    local level = 1 + byte(scene + 0x4427)
    hitCounts[level] = (hitCounts[level] or 0) + 1
    write(string.format("hit Lv %d set %d score=%d field=%08x",
        level, 1 + byte(scene + 0x4435), r.R0, r.R1))
end

local function replay()
    local checkpoint = out .. (os.getenv("CHOBITS_QA_START") or "f1-f1-d05-044-new-day") .. ".state"
    local check = assert(io.open(checkpoint, "rb"))
    check:close()
    savestate.load(checkpoint)
    wait(30)
    local presses = 0
    while display() ~= 0x1B40 and presses < 80 do
        tap("A", 5, 70)
        presses = presses + 1
    end
    assert(display() == 0x1B40, "morning exercise did not open")
    write(string.format("morning entry confirmed after %d A presses", presses))
    wait(20)
    for _ = 1, 6 do tap("A", 5, 120) end

    event.onmemoryexecute(requestKey, 0x08014186, "exercise key poll", bus)
    event.onmemoryexecute(recordHit, 0x08014238, "exercise hit", bus)
    event.onmemoryexecute(recordHit, 0x08014304, "exercise early hit", bus)
    running = true

    local previousPhase, phaseStart = nil, 0
    local completed, previousLevel = 0, nil
    for frame = 0, 10000 do
        local key = armed
        armed = nil
        if key then sent = sent + 1 end
        if scene then
            if display() ~= 0x1B40 then
                assert(completed > 0, "exercise closed before a scored result")
                running = false
                wait(120)
                client.screenshot(out .. label .. "-exit.png")
                savestate.save(out .. label .. "-exit.state")
                write(string.format("complete levels=%d last_level=%d notes=%d", completed, previousLevel, sent))
                return
            end
            local phase = byte(scene + 0x4424)
            local level = 1 + byte(scene + 0x4427)
            if phase ~= previousPhase then
                phaseStart, previousPhase = frame, phase
            end
            if phase == 0x0D then
                local shownFrames = frame - phaseStart
                if shownFrames == 65 and not passed[level] then
                    local hits = hitCounts[level] or 0
                    assert(not previousLevel or level == previousLevel + 1,
                        "unexpected level order")
                    assert(hits == 16, string.format("Lv %d scored %d/16", level, hits))
                    passed[level] = true
                    completed, previousLevel = completed + 1, level
                    write(string.format("PASS Lv %d hits=%d/16 result=%02x display=%04x",
                        level, hits, phase, display()))
                    client.screenshot(out .. string.format("%s-lv%02d.png", label, level))
                end
                if shownFrames >= 100 and (shownFrames - 100) % 75 == 0 then key = "A" end
            end
        end
        step(key)
    end
    error(string.format("frame limit reached after %d scored levels", completed))
end

client.speedmode(6400)
client.SetSoundOn(false)
local ok, err = pcall(replay)
if not ok then write("FAIL " .. tostring(err)) end
write("done")
log:close()
client.exit()
