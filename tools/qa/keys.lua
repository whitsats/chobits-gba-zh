out="D:/Code/Chobits/gba/local/full-qa/"
local log=assert(io.open(out.."keys.log","w"))
local function w(s) log:write(s.."\n"); log:flush() end
local ok,err=pcall(function()
  for _,t in ipairs({"memory","emu","client","event","savestate","joypad","movie"}) do
    local tab=_G[t]
    w("== "..t.." ("..type(tab)..")")
    if type(tab)=="table" then
      local ks={}
      for k in pairs(tab) do ks[#ks+1]=k end
      table.sort(ks)
      w(table.concat(ks," "))
    else
      local okk,v=pcall(function() return tab end)
      w("not a table: "..tostring(okk))
    end
  end
end)
if not ok then w("ERR "..tostring(err)) end
w("done"); log:close(); client.exit()
