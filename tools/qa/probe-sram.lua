out="D:/Code/Chobits/gba/local/full-qa/"
local log=assert(io.open(out.."probe-sram.log","w"))
local names={"SRAM","Save RAM","SaveRAM","FLASH","Flash","EEPROM","Battery RAM"}
savestate.load(out.."f1-title.state")
emu.frameadvance()
for _,n in ipairs(names) do
  local ok,v=pcall(memory.read_u8,0,n)
  log:write(string.format("%-12s ok=%s v=%s\n", n, tostring(ok), tostring(v)))
end
log:close(); client.exit()
