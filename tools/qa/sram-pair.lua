client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end for i=1,r do joypad.set({}); emu.frameadvance() end end
function steps(k,n) for i=1,n do press(k,4,16) end end
local log=assert(io.open(out.."sram-pair.log","a"))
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
  local cases={{tag="c00-1a80", b3f=0x00, b1a=0x80},
               {tag="c00-1a00", b3f=0x00, b1a=0x00},
               {tag="c02-1a00", b3f=0x02, b1a=0x00}}
  for _,c in ipairs(cases) do
    savestate.load(out.."f1-title.state"); adv(24)
    memory.write_u8(0x3f,c.b3f,"SRAM"); memory.write_u8(0x1a,c.b1a,"SRAM")
    open_list()
    mark(c.tag.." open="..tostring(in_list()))
    if in_list() then
      savestate.save(out.."pr-open.state")
      for _,row in ipairs({8,9,10}) do
        savestate.load(out.."pr-open.state")
        memory.write_u8(0x3f,c.b3f,"SRAM"); memory.write_u8(0x1a,c.b1a,"SRAM")
        steps("Down",row); adv(16); press("A",6,140); adv(24)
        mark(string.format("%s row %d left=%s",c.tag,row,tostring(not in_list())))
        client.screenshot(out.."pr-"..c.tag.."-row"..row..".png")
      end
    end
  end
end)
if not ok then mark("ERR "..tostring(err)) end
mark("done"); log:close(); client.exit()
