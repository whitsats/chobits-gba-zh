client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
label = label or "f2"
start_state = start_state or "fresh-file-key1"
first_day = first_day or 1
last_day = last_day or 14
down_every = down_every or 1
down_seq = down_seq or ""
local prompt_i = 0

function adv(n) for i=1,n do emu.frameadvance() end end
function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end for i=1,r do joypad.set({}); emu.frameadvance() end end
local log=assert(io.open(out.."run-"..label..".log","w"))
function mark(s) log:write(s.." "..emu.framecount().."\n"); log:flush() end
function save(tag) savestate.save(out..label.."-"..tag..".state"); mark("save "..tag) end
function restore(tag) savestate.load(out..tag..".state"); mark("load "..tag) end
function shot(name) mark(name); client.screenshot(out..label.."-"..name..".png") end
function steps(key,n) for i=1,n do press(key,4,16) end end
function skip(n) for i=1,n do press("B",194,6) end end
function telemetry(tag)
  local iw=function(a) return memory.read_u8(a,"IWRAM") end
  mark(string.format("%s schedule=%02x phase=%02x mode=%02x day=%02x",
    tag, iw(0x3cd0), iw(0x3cde), iw(0x3ce0), iw(0x3cdd)))
end
function corner() steps("Up",12); steps("Left",22) end
function locate(x,y) corner(); steps("Down",y); steps("Right",x); adv(18) end
function dump_region(tag,domain,size)
  local f=assert(io.open(out..tag..".bin","wb"))
  local buf={}
  for i=0,size-1 do
    buf[#buf+1]=string.char(memory.read_u8(i,domain))
    if #buf==4096 then f:write(table.concat(buf));buf={} end
  end
  f:write(table.concat(buf)); f:close()
end
function flags()
  return string.format("%02x/%02x",memory.read_u8(0x2ec7,"IWRAM"),memory.read_u8(0x2ec8,"IWRAM"))
end

local ok,err=pcall(function()
  restore(start_state)
  dofile(out.."route.lua")
  -- 策略化 boundary：死画面时按策略选择，而不是永远按 A
  function advance_to_boundary(tag,batches,defaults)
    local before=scene_sample()
    local unchanged=0
    for i=1,batches do
      local kind=screen_kind()
      if kind~="scene" then
        shot(tag.."-"..kind); save(tag.."-"..kind); telemetry(kind)
        return kind
      end
      skip(1)
      local after=scene_sample()
      unchanged = scene_delta(before,after)<=2 and unchanged+1 or 0
      if unchanged>=3 then
        if not defaults then
          shot(tag.."-prompt"); save(tag.."-prompt")
          return "prompt"
        end
        shot(tag.."-confirm-"..i)
        prompt_i = prompt_i + 1
        local d = down_every
        if down_seq ~= "" then
          local k = (prompt_i - 1) % #down_seq + 1
          d = tonumber(down_seq:sub(k,k)) or 0
        end
        if d>0 then steps("Down",d) end
        press("A",6,100)
        unchanged=0
        after=scene_sample()
      end
      before=after
    end
    shot(tag.."-limit"); save(tag.."-limit")
    return "limit"
  end
  dofile(out.."route-policy.lua")
  mark("start "..start_state.." flags "..flags())
  run_guide(first_day,last_day,label)
  mark("route end flags "..flags())
  for i=1,80 do
    skip(1)
    if i%10==0 then mark("flags "..flags()) end
  end
  shot("title")
  save("title")
  mark("title flags "..flags())
end)
if not ok then mark("ERR "..tostring(err)) end
mark("done"); log:close(); client.exit()
