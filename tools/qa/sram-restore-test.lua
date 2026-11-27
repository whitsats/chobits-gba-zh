out="D:/Code/Chobits/gba/local/full-qa/"
local log=assert(io.open(out.."sram-restore-test.log","w"))
local function w(s) log:write(s.."\n"); log:flush() end
function adv(n) for i=1,n do emu.frameadvance() end end
local ok,err=pcall(function()
  savestate.load(out.."f1-title.state"); adv(6)
  w(string.format("load1 30=%02x", memory.read_u8(0x30,"SRAM")))
  memory.write_u8(0x30,0xFF,"SRAM"); adv(4)
  w(string.format("wrote 30=%02x", memory.read_u8(0x30,"SRAM")))
  savestate.load(out.."f1-title.state"); adv(6)
  w(string.format("load2 30=%02x", memory.read_u8(0x30,"SRAM")))
  savestate.load(out.."f4-title.state"); adv(6)
  w(string.format("load-f4 30=%02x", memory.read_u8(0x30,"SRAM")))
end)
if not ok then w("ERR "..tostring(err)) end
w("done"); log:close(); client.exit()
