out="D:/Code/Chobits/gba/local/full-qa/"
local log=assert(io.open(out.."exit-list.log","w"))
local function w(s) log:write(s.."\n"); log:flush() end
function adv(n) for i=1,n do emu.frameadvance() end end
function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end for i=1,r do joypad.set({}); emu.frameadvance() end end
local function in_list()
  local m=function(a) return memory.read_u16_le(a,"System Bus") end
  return m(0x4000000)==0x1740 and m(0x4000008)==0x1f03 and m(0x400000a)==0x1e06
end
local ok,err=pcall(function()
  savestate.load(out.."f1-list.state"); adv(30)
  w("start in_list="..tostring(in_list()))
  local tries={{"B",10,200},{"B",30,300},{"Start",10,200},{"A",10,200}}
  for _,t in ipairs(tries) do
    press(t[1],t[2],t[3]); adv(30)
    w(t[1].." x"..t[2].." -> in_list="..tostring(in_list()).." dispcnt="..string.format("%04x",memory.read_u16_le(0x4000000,"System Bus")))
    if not in_list() then break end
  end
  client.screenshot(out.."exit-list.png")
end)
if not ok then w("ERR "..tostring(err)) end
w("done"); log:close(); client.exit()
