client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
local log=assert(io.open(out.."probe-d14-flags.log","w"))
function mark(s) log:write(s.."\n"); log:flush() end
local suffixes={"-map","-entered","-limit","-title"}
local ok,err=pcall(function()
  for k=130,160 do
    for _,suf in ipairs(suffixes) do
      local name=string.format("f1-f1-d14-%03d%s", k, suf)
      local f=io.open(out..name..".state","r")
      if f then
        f:close()
        savestate.load(out..name..".state")
        adv(4)
        mark(string.format("%s flags %02x/%02x", name,
          memory.read_u8(0x2ec7,"IWRAM"), memory.read_u8(0x2ec8,"IWRAM")))
      end
    end
  end
end)
if not ok then mark("ERR "..tostring(err)) end
mark("done"); log:close(); client.exit()
