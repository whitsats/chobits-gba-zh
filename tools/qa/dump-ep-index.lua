client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
local log=assert(io.open(out.."dump-ep-index.log","w"))
local jobs={{"f1","f1-f1-d14-141-limit"},{"f2","f2-f2-d14-138-title"},{"f4","f4-f4-d14-142-title"}}
local ok,err=pcall(function()
  for _,j in ipairs(jobs) do
    savestate.load(out..j[2]..".state")
    adv(8)
    local f=assert(io.open(out.."epidx-"..j[1]..".bin","wb"))
    local buf={}
    for i=0,0x7fff do
      buf[#buf+1]=string.char(memory.read_u8(i,"IWRAM"))
      if #buf==8192 then f:write(table.concat(buf)); buf={} end
    end
    f:write(table.concat(buf)); f:close()
    log:write("dumped "..j[1].." "..j[2].."\n")
  end
end)
if not ok then log:write("ERR "..tostring(err).."\n") end
log:write("done\n"); log:close(); client.exit()
