client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
local log=assert(io.open(out.."day-sram.log","w"))
local function w(s) log:write(s.."\n"); log:flush() end
local ok,err=pcall(function()
  for _,lab in ipairs({"f1","f2","f4"}) do
    for d=1,14 do
      local name=nil
      for k=1,240 do
        local n=string.format("%s-%s-d%02d-%03d-new-day",lab,lab,d,k)
        local h=io.open(out..n..".state","r")
        if h then h:close(); name=n; break end
      end
      if name then
        savestate.load(out..name..".state"); adv(6)
        local t={}
        for i=0,0x8f do t[#t+1]=string.format("%02x",memory.read_u8(i,"SRAM")) end
        w(string.format("%s d%02d 30=%02x 3f=%02x 3e=%02x | %s",lab,d,
          memory.read_u8(0x30,"SRAM"),memory.read_u8(0x3f,"SRAM"),memory.read_u8(0x3e,"SRAM"),
          table.concat(t,"")))
      else
        w(string.format("%s d%02d NO STATE",lab,d))
      end
    end
  end
end)
if not ok then w("ERR "..tostring(err)) end
w("done"); log:close(); client.exit()
