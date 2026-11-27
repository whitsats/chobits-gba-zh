client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
local log=assert(io.open(out.."dump-ewram.log","w"))
local ok,err=pcall(function()
  for _,lab in ipairs({"f1","f2","f4"}) do
    savestate.load(out..lab.."-title.state")
    adv(8)
    local f=assert(io.open(out.."ewram-"..lab..".bin","wb"))
    local buf={}
    for i=0,0x3ffff do
      buf[#buf+1]=string.char(memory.read_u8(i,"EWRAM"))
      if #buf==8192 then f:write(table.concat(buf)); buf={} end
    end
    f:write(table.concat(buf)); f:close()
    log:write("dumped "..lab.."\n")
  end
end)
if not ok then log:write("ERR "..tostring(err).."\n") end
log:write("done\n"); log:close(); client.exit()
