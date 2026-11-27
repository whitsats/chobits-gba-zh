client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
local log=assert(io.open(out.."dump-title-sram.log","w"))
local ok,err=pcall(function()
  savestate.load(out.."f1-title.state"); adv(10)
  local f=assert(io.open(out.."tt-f1title.bin","wb"))
  local buf={}
  for i=0,0x1ffff do
    buf[#buf+1]=string.char(memory.read_u8(i,"SRAM"))
    if #buf==8192 then f:write(table.concat(buf)); buf={} end
  end
  f:write(table.concat(buf)); f:close()
  log:write(string.format("dumped 30=%02x 3f=%02x\n",memory.read_u8(0x30,"SRAM"),memory.read_u8(0x3f,"SRAM")))
end)
if not ok then log:write("ERR "..tostring(err).."\n") end
log:close(); client.exit()
