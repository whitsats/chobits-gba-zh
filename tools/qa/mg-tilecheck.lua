local dir="D:/Code/Chobits/gba/local/full-qa/mg/"
savestate.load(dir.."s09.state")
for i=1,10 do emu.frameadvance() end
local function dump(tag, f)
  for i=1,f do emu.frameadvance() end
  local fh=assert(io.open(dir.."tm-"..tag..".txt","w"))
  -- BG3 map 0xE000, 字母区 y16..18 行, x7..22 列
  for ty=15,19 do
    local row={}
    for tx=5,24 do
      row[#row+1]=string.format("%03x", memory.read_u16_le(0xE000+(ty*32+tx)*2,"VRAM") & 0x3ff)
    end
    fh:write(ty..": "..table.concat(row," ").."\n")
  end
  -- 也记录 BG0 (0xF800) 同区域
  for ty=15,19 do
    local row={}
    for tx=5,24 do
      row[#row+1]=string.format("%03x", memory.read_u16_le(0xF800+(ty*32+tx)*2,"VRAM") & 0x3ff)
    end
    fh:write("bg0 "..ty..": "..table.concat(row," ").."\n")
  end
  fh:close()
  client.screenshot(dir.."tm-"..tag..".png")
end
dump("f020", 20)
dump("f0300", 280)
dump("f0800", 500)
client.exit()
