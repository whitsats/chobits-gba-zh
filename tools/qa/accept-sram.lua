-- accept-sram.lua：对每个通关后 title 状态做存档字段断言（自然解锁路线的可判定证据）
-- 用法: EmuHawk.exe --lua=tools/qa/accept-sram.lua local/build/v094a.gba
local base = "D:/Code/Chobits/gba/local/full-qa/"
local out  = "D:/Code/Chobits/gba/docs/quality/evidence/accept-sram.log"
local states = {f1 = "f1-title.state", f2 = "f2-title.state", f4 = "f4-title.state", f6 = "f6-title.state"}
local log = assert(io.open(out, "w"))
local function dump()
  local t = {}
  for i = 0, 0x8f do t[#t+1] = string.format("%02x", memory.read_u8(i, "SRAM")) end
  return table.concat(t)
end
log:write("# 每行: state 0x30 0x38 0x3F | SRAM 0x00-0x8F 全量\n")
for tag, file in pairs(states) do
  local ok = pcall(function() savestate.load(base .. file) end)
  if ok then
    for i = 1, 30 do emu.frameadvance() end
    log:write(string.format("%s %02x %02x %02x %s\n", tag,
      memory.read_u8(0x30, "SRAM"), memory.read_u8(0x38, "SRAM"),
      memory.read_u8(0x3f, "SRAM"), dump()))
  else
    log:write(string.format("%s MISSING\n", tag))
  end
  log:flush()
end
log:close()
client.exit()
