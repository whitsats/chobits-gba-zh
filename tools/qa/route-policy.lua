-- 与 guide-route.lua 相同的地图路线，但支持「晨练开关」和「选项策略」。
local default = {"apartment","pub","prep","books","sweets","diner","station","minoru","park"}
local guide = {
 [2] = {{'apartment'},{'prep','apartment'},{'pub','apartment'}},
 [3] = {{'apartment'},{'pub','apartment'},{'apartment'}},
 [4] = {{'station','prep'},{'apartment'},{'pub','apartment'}},
 [5]  = {{"station","sweets","park"},{"park","minoru","pub","prep"},{"apartment","pub","books"}},
 [6]  = {{"apartment","park"},{"apartment","books","station"},{"apartment","pub","books","sweets"}},
 [7]  = {{"books","minoru","prep","station"},{"station","books"},{"apartment","minoru","pub"}},
 [8]  = {{"apartment","prep","pub"},{"diner","pub","sweets"},{"apartment"}},
 [9]  = {{"park","station"},{"apartment"},{"diner","park","books"}},
 [10] = {{"sweets","park","prep"},{"station","minoru","books","diner","pub"},{"apartment"}},
 [11] = {{"apartment"},{"apartment","park"},{"apartment","pub","diner","minoru"}},
 [12] = {{"prep","books","station"},{"books","apartment","station","sweets"},{"apartment"}},
 [13] = {{"pub","apartment"},{"apartment","pub"},{"books","apartment"}},
 [14] = {{"apartment"},{"minoru","apartment","books"},{"station","apartment"}},
}

local function places(day, part)
  local list, used={},{}
  for _,x in ipairs(guide[day] and guide[day][part] or {}) do
    list[#list+1]=x; used[x]=true
  end
  for _,x in ipairs(default) do if not used[x] then list[#list+1]=x end end
  return list
end

-- 选项策略：answer(n) 返回第 n 个选项要按几次 Down（0=第一项）
answer = answer or function(n) return (n-1)%3 end
exercise_on = exercise_on or false

function press_choice(n)
  local d=answer(n)
  if d>0 then steps("Down",d) end
  press("A",6,110)
end

function run_guide(first_day,last_day,start_label)
  local day=first_day
  local morning_prompt=false
  local kind=screen_kind()
  local attempts={}
  local prompt_no={}
  for turn=1,60 do
    local tag=string.format("%s-d%02d-%02d",start_label,day,turn)
    if kind=="scene" then
      kind=advance_to_boundary(tag,70,not morning_prompt)
    elseif kind=="map" then
      morning_prompt=false
      local part=1+memory.read_u8(0x3cde,"IWRAM")
      local last=attempts[day.."/"..part] or 0
      attempts[day.."/"..part]=last+1
      if last>=3 then save(tag.."-repeated-map"); break end
      local selected=pick_venue(tag,places(day,part))
      if not selected then mark("no confirmed venue"); break end
      mark(string.format("route day %d phase %d: %s",day,part,selected))
      kind="scene"
    elseif kind=="prompt" then
      if not morning_prompt then break end
      shot(tag.."-morning-prompt")
      local n=(prompt_no[day] or 0)+1
      prompt_no[day]=n
      if exercise_on then
        press_choice(1)          -- 第 1 项：做体操
        adv(60)
        press_choice(1)          -- 体操种类：第 1 项
        -- 交给外部 play_aerobic 处理，其余点击沿用默认
        mark(tag.." aerobic-entry")
        if play_aerobic then play_aerobic(tag) end
        morning_prompt=false
        kind=screen_kind()
      else
        steps("Down",1)
        press("A",6,115)
        morning_prompt=false
        kind=screen_kind()
      end
    elseif kind=="day" then
      day=day+1
      shot(tag.."-new-day")
      save(tag.."-new-day")
      dump_region(tag.."-day-oam","OAM",1024)
      if day>last_day then break end
      press("A",6,145)
      kind=screen_kind()
      morning_prompt=true
    elseif kind=="file" then
      press("A",6,130)
      steps("Left",1); press("A",6,125)
      steps("Left",1); press("A",6,155)
      shot(tag.."-saved")
      press("A",6,125)
      press("B",6,145)
      kind=screen_kind()
      if kind=="file" then
        shot(tag.."-file-block"); save(tag.."-file-block"); break
      end
    elseif kind=="title" then
      shot(tag.."-title"); save(tag.."-title"); break
    else
      mark("paused at "..kind); break
    end
  end
end
