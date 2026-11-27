client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
local log=assert(io.open(out.."probe-day-flags.log","w"))
function mark(s) log:write(s.." "..emu.framecount().."\n"); log:flush() end
local ok,err=pcall(function()
  for d=1,14 do
    local found=false
    for k=1,200 do
      local name=string.format("f1-f1-d%02d-%03d-new-day", d, k)
      local f=io.open(out..name..".state","r")
      if f then
        f:close()
        savestate.load(out..name..".state")
        adv(6)
        mark(string.format("d%02d %s flags %02x/%02x", d, name,
          memory.read_u8(0x2ec7,"IWRAM"), memory.read_u8(0x2ec8,"IWRAM")))
        found=true
        break
      end
    end
    if not found then mark(string.format("d%02d no new-day state", d)) end
  end
end)
if not ok then mark("ERR "..tostring(err)) end
mark("done"); log:close(); client.exit()
