client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
local log=assert(io.open(out.."dump-sram.log","w"))
local jobs={{"f1","f1-title"},{"f2","f2-title"},{"f4","f4-title"},{"f1lim","f1-f1-d14-141-limit"}}
local ok,err=pcall(function()
  for _,j in ipairs(jobs) do
    savestate.load(out..j[2]..".state")
    adv(8)
    local f=assert(io.open(out.."sram-"..j[1]..".bin","wb"))
    local buf={}
    for i=0,0xffff do
      buf[#buf+1]=string.char(memory.read_u8(i,"Save RAM"))
      if #buf==8192 then f:write(table.concat(buf)); buf={} end
    end
    f:write(table.concat(buf)); f:close()
    log:write("dumped "..j[1].."\n")
  end
end)
if not ok then log:write("ERR "..tostring(err).."\n") end
log:write("done\n"); log:close(); client.exit()
