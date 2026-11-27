client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end for i=1,r do joypad.set({}); emu.frameadvance() end end
function steps(k,n) for i=1,n do press(k,4,16) end end
local log=assert(io.open(out.."light10.log","a"))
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
  for ep=1,10 do
    local m,f = 0x00,0x00
    if ep<=8 then m=1<<(ep-1) else f=1<<(ep-9) end
    local tag=string.format("ep%02d",ep)
    savestate.load(out.."f1-title.state"); adv(22)
    memory.write_u8(0x30,m,"SRAM"); memory.write_u8(0x3f,f,"SRAM")
    open_list()
    if not in_list() then mark(tag.." NOT IN LIST") else
      client.screenshot(out.."lt-"..tag.."-list.png")
      savestate.save(out.."lt-open.state")
      local plays={}
      for row=0,10 do
        savestate.load(out.."lt-open.state")
        memory.write_u8(0x30,m,"SRAM"); memory.write_u8(0x3f,f,"SRAM")
        steps("Down",row); adv(16); press("A",6,140); adv(30)
        if not in_list() then plays[#plays+1]=row
          client.screenshot(out.."lt-"..tag.."-row"..row..".png") end
      end
      mark(string.format("%s m=%02x f=%02x plays=%s",tag,m,f,table.concat(plays,",")))
    end
  end
end)
if not ok then mark("ERR "..tostring(err)) end
mark("done"); log:close(); client.exit()
