client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
function adv(n) for i=1,n do emu.frameadvance() end end
function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end for i=1,r do joypad.set({}); emu.frameadvance() end end
local log=assert(io.open(out.."minigame-play.log","w"))
local function mark(s) log:write(s.." "..emu.framecount().."\n"); log:flush() end
local function head()
  local t={} for i=0,0x8f do t[#t+1]=string.format("%02x",memory.read_u8(i,"SRAM")) end
  return table.concat(t)
end
local function disp()
  return string.format("%04x/%04x/%04x",memory.read_u16_le(0x4000000,"System Bus"),memory.read_u16_le(0x4000008,"System Bus"),memory.read_u16_le(0x400000a,"System Bus"))
end
local ok,err=pcall(function()
  savestate.load(out.."f1-f1-d05-044-new-day.state"); adv(30)
  mark("start "..head())
  for i=1,80 do
    press("A",5,70)
    if memory.read_u16_le(0x4000000,"System Bus")==0x1b40 then break end
  end
  adv(30); client.screenshot(out.."mp-game0.png")
  mark("game disp="..disp().." "..head())
  savestate.save(out.."mp-game.state")
  -- 播 BBAABBAA
  for i=1,4 do
    press("B",20,30); press("A",20,40); adv(30)
    mark(string.format("round%d disp=%s %s",i,disp(),head()))
    client.screenshot(out.."mp-round"..i..".png")
  end
  adv(200); client.screenshot(out.."mp-after.png")
  mark("after disp="..disp().." "..head())
end)
if not ok then mark("ERR "..tostring(err)) end
mark("done"); log:close(); client.exit()
