local out="D:/Code/Chobits/gba/local/full-qa/"
local log=assert(io.open(out.."vb-test.log","w"))
local function mark(s) log:write(tostring(s).."\n"); log:flush() end
savestate.load(out.."mp-game.state")
for i=1,20 do emu.frameadvance() end
mark("hasGetVideoBuffer="..tostring(client.getVideoBuffer))
local ok,err=pcall(function()
  local vb=client.getVideoBuffer()
  mark("vb="..tostring(vb))
  local w,h=240,160
  if vb.getwidth then ok,err=pcall(function() mark("w="..vb:getwidth().." h="..vb:getheight()) end) end
  -- 采样底部区域，打印灰度字符图
  for y=140,159,1 do
    local line={}
    for x=0,239,4 do
      local p=vb:getpixel(x,y)
      local v=(p.getR and (p:getR()+p:getG()+p:getB())/3) or 0
      line[#line+1]= v>180 and "#" or (v>90 and "+" or ".")
    end
    mark(string.format("%3d %s",y,table.concat(line)))
  end
end)
if not ok then mark("ERR "..tostring(err)) end
log:close(); client.exit()
