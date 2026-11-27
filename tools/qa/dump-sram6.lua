client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
local log=assert(io.open(out.."dump-sram6.log","w"))
local function w(s) log:write(s.."\n"); log:flush() end
local function dump(lab,state)
  local f=assert(io.open(out.."s6-"..lab..".bin","wb"))
  local buf={}
  for i=0,0x1ffff do
    buf[#buf+1]=string.char(memory.read_u8(i,"SRAM"))
    if #buf==8192 then f:write(table.concat(buf)); buf={} end
  end
  f:write(table.concat(buf)); f:close()
end
local ok,err=pcall(function()
  for _,lab in ipairs({"f1","f2","f3","f4","f5","f6"}) do
    local st=out..lab.."-list.state"
    local h=io.open(st,"r")
    if not h then st=out..lab.."-title.state"
    else h:close() end
    savestate.load(st); adv(10)
    dump(lab,st)
    w("dumped "..lab.." from "..st.." flags "..string.format("%02x/%02x",memory.read_u8(0x2ec7,"IWRAM"),memory.read_u8(0x2ec8,"IWRAM")))
  end
end)
if not ok then w("ERR "..tostring(err)) end
w("done"); log:close(); client.exit()
