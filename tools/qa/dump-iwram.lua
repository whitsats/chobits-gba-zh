client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
local log=assert(io.open(out.."dump-iwram.log","w"))
function mark(s) log:write(s.."\n"); log:flush() end
local ok,err=pcall(function()
  for _,lab in ipairs({"f1","f2","f4"}) do
    savestate.load(out..lab.."-title.state")
    adv(8)
    local f=assert(io.open(out.."iwram-"..lab..".bin","wb"))
    local buf={}
    for i=0,0x7fff do
      buf[#buf+1]=string.char(memory.read_u8(i,"IWRAM"))
      if #buf==8192 then f:write(table.concat(buf)); buf={} end
    end
    f:write(table.concat(buf)); f:close()
    mark("dumped "..lab)
  end
end)
if not ok then mark("ERR "..tostring(err)) end
mark("done"); log:close(); client.exit()
