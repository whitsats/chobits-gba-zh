client.speedmode(6400)
client.SetSoundOn(false)
out="D:/Code/Chobits/gba/local/full-qa/"
local log=assert(io.open(out.."pc-sample.log","w"))
local function w(s) log:write(s.."\n"); log:flush() end
local hist={}
function adv(n) for i=1,n do emu.frameadvance() end end
local ok,err=pcall(function()
  savestate.load(out.."f1-f1-d14-140-entered.state")
  adv(10)
  local prev=memory.read_u8(0x2ec8,"IWRAM")
  w(string.format("start pc=%08x flags=%02x/%02x", emu.getregister("PC"),
    memory.read_u8(0x2ec7,"IWRAM"), prev))
  local flip=-1
  for f=1,40000 do
    local pc=emu.getregister("PC")
    hist[pc]=(hist[pc] or 0)+1
    emu.frameadvance()
    local cur=memory.read_u8(0x2ec8,"IWRAM")
    if cur~=prev then
      flip=f
      w(string.format("FLIP frame=%d prev=%02x cur=%02x pc_before=%08x pc_after=%08x",
        f, prev, cur, pc, emu.getregister("PC")))
      break
    end
  end
  if flip<0 then w("no flip within 40000 frames") end
  local arr={}
  for pc,n in pairs(hist) do arr[#arr+1]={pc,n} end
  table.sort(arr, function(a,b) return a[2]>b[2] end)
  w("top pcs:")
  for i=1,math.min(40,#arr) do
    w(string.format("  %08x x%d", arr[i][1], arr[i][2]))
  end
  local addrs={}
  for pc in pairs(hist) do addrs[#addrs+1]=pc end
  table.sort(addrs)
  w("all pcs: "..table.concat(addrs and (function() local t={} for i=1,#addrs do t[#t+1]=string.format("%08x",addrs[i]) end return t end)() or {}, " "))
end)
if not ok then w("ERR "..tostring(err)) end
w("done"); log:close(); client.exit()
