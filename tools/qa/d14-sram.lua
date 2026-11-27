client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
local log=assert(io.open(out.."d14-sram.log","w"))
local function w(s) log:write(s.."\n"); log:flush() end
local list={"f1-f1-d14-140-entered","f1-f1-d14-141-limit","f1-f1-d14-142-title",
            "f2-f2-d14-137-title","f4-f4-d14-141-title"}
local ok,err=pcall(function()
  for _,n in ipairs(list) do
    local h=io.open(out..n..".state","r")
    if h then h:close()
      savestate.load(out..n..".state"); adv(8)
      w(string.format("%s 30=%02x 3f=%02x 3e=%02x 60=%02x 61=%02x 62=%02x 63=%02x 64=%02x",
        n, memory.read_u8(0x30,"SRAM"),memory.read_u8(0x3f,"SRAM"),memory.read_u8(0x3e,"SRAM"),
        memory.read_u8(0x60,"SRAM"),memory.read_u8(0x61,"SRAM"),memory.read_u8(0x62,"SRAM"),
        memory.read_u8(0x63,"SRAM"),memory.read_u8(0x64,"SRAM")))
    else w(n.." MISSING") end
  end
end)
if not ok then w("ERR "..tostring(err)) end
w("done"); log:close(); client.exit()
