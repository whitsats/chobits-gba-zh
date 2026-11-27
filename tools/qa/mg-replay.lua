-- mg-replay.lua：按 prompt.json 识别出的序列回放。plan 文件格式（每行 key=value）：
--   state=s09.state
--   seq=1,1,2,2,1
--   map=1A,2B          -- 模板编号→按键
local out = "D:/Code/Chobits/gba/local/full-qa/"
local dir = out .. "mg/"
local function adv(n) for i=1,n do emu.frameadvance() end end
function press(k,h,r) for i=1,h do joypad.set({[k]=true}); emu.frameadvance() end for i=1,r do joypad.set({}); emu.frameadvance() end end
local plan = {}
for line in io.lines(dir .. "plan.txt") do
  local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
  if k then plan[k] = v end
end
local map = {}
for id, key in (plan.map or "1A,2B"):gmatch("(%d+)(%a)") do map[tonumber(id)] = key end
local log = assert(io.open(dir .. "replay.log", "a"))
local function mark(s) log:write(tostring(s) .. "\n"); log:flush() end
local function head()
  local t = {} for i = 0, 0x8f do t[#t+1] = string.format("%02x", memory.read_u8(i, "SRAM")) end
  return table.concat(t)
end
savestate.load(dir .. (plan.state or "s09.state")); adv(20)
mark("-- replay state=" .. (plan.state or "s09.state") .. " seq=" .. (plan.seq or ""))
mark("before " .. head())
local keys = {}
for d in (plan.seq or ""):gmatch("%d+") do
  local id = tonumber(d)
  keys[#keys+1] = map[id] or "A"
end
mark("keys " .. table.concat(keys, ","))
for i, k in ipairs(keys) do
  press(k, 6, 26); adv(10)
  mark(string.format("after%d(%s) %s", i, k, head()))
end
adv(90)
client.screenshot(dir .. "r.png")
mark("final " .. head())
savestate.save(dir .. "r.state")
log:close(); client.exit()
