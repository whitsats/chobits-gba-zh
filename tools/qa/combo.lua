client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end for i=1,r do joypad.set({}); emu.frameadvance() end end
function steps(k,n) for i=1,n do press(k,4,16) end end
local log=assert(io.open(out.."combo.log","a"))
local function mark(s) log:write(s.." "..emu.framecount().."\n"); log:flush() end
local function in_list()
  local m=function(a) return memory.read_u16_le(a,"System Bus") end
  return m(0x4000000)==0x1740 and m(0x4000008)==0x1f03 and m(0x400000a)==0x1e06
end
local function open_list()
  press("Start",5,300); adv(20)
  press("Right",5,110); press("Right",5,110); press("A",6,240); adv(40)
  steps("Down",3); adv(24); press("A",6,260); adv(40)
end
local ok,err=pcall(function()
  local cases={{t="m00-f01",m=0x00,f=0x01},{t="m00-f02",m=0x00,f=0x02},
               {t="mff-f00",m=0xFF,f=0x00},{t="mff-f03",m=0xFF,f=0x03}}
  for _,c in ipairs(cases) do
    savestate.load(out.."f1-title.state"); adv(22)
    memory.write_u8(0x30,c.m,"SRAM"); memory.write_u8(0x3f,c.f,"SRAM")
    open_list()
    if not in_list() then mark(c.t.." NOT IN LIST") else
      savestate.save(out.."cb-open.state")
      local plays={}
      for row=1,10 do
        savestate.load(out.."cb-open.state")
        memory.write_u8(0x30,c.m,"SRAM"); memory.write_u8(0x3f,c.f,"SRAM")
        steps("Down",row); adv(16); press("A",6,140); adv(24)
        if not in_list() then plays[#plays+1]=row end
      end
      mark(string.format("%s m=%02x f=%02x plays=%s",c.t,c.m,c.f,table.concat(plays,",")))
      client.screenshot(out.."cb-"..c.t..".png")
    end
  end
end)
if not ok then mark("ERR "..tostring(err)) end
mark("done"); log:close(); client.exit()
