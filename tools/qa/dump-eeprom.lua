client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
function restore(tag) savestate.load(out..tag..".state") end
local log=assert(io.open(out.."dump-eeprom.log","w"))
function mark(s) log:write(s.." "..emu.framecount().."\n"); log:flush() end
local function hexdump(domain,a,n)
  local t={}
  for i=0,n-1 do
    local ok,v=pcall(memory.read_u8,a+i,domain)
    if not ok then return "ERR:"..tostring(v) end
    t[#t+1]=string.format("%02x",v)
  end
  return table.concat(t)
end
local ok,err=pcall(function()
  for _,tag in ipairs({"e1-final","retail-load-zero-resumed"}) do
    restore(tag); adv(30)
    mark(tag.." EEPROM512 "..hexdump("EEPROM",0,512))
    mark(tag.." EEPROM0 "..hexdump("EEPROM",0,64))
  end
end)
if not ok then mark("ERR "..tostring(err)) end
mark("done"); log:close(); client.exit()
