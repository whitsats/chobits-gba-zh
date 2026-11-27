client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end for i=1,r do joypad.set({}); emu.frameadvance() end end
local log=assert(io.open(out.."mg-probe2.log","w"))
local function mark(s) log:write(s.."\n"); log:flush() end
local function blk(a)
  local s=0
  for i=a,a+0xfff,2 do s=(s*31+memory.read_u16_le(i,"VRAM"))%1000003 end
  return s
end
local function oamsig()
  local s=0
  for i=0,1022,2 do s=(s*31+memory.read_u16_le(i,"OAM"))%1000003 end
  return s
end
local ok,err=pcall(function()
  savestate.load(out.."mp-game.state"); adv(20)
  local prev={}
  for b=0,0x17 do prev[b]=blk(b*0x1000) end
  local po=oamsig()
  local acc={}
  for i=0,8 do press("A",5,90) end
  for f=1,25 do
    adv(20)
    local line={}
    for b=0,0x17 do
      local v=blk(b*0x1000)
      if v~=prev[b] then line[#line+1]=string.format("%05x",b*0x1000); prev[b]=v end
    end
    local o=oamsig()
    mark(string.format("f%02d chg=[%s] oam=%s",f,table.concat(line,","), tostring(o~=po)))
    po=o
  end
end)
if not ok then mark("ERR "..tostring(err)) end
mark("done"); log:close(); client.exit()
