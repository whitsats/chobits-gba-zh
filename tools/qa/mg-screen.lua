-- mg-screen.lua: render GBA BG layers (tile index maps) from VRAM to BMP.
-- Usage: run inside the mini-game state; writes mg-bgN-<tag>.bmp next to the ROM.
local out = "D:/Code/Chobits/gba/local/full-qa/"
local function adv(n) for i=1,n do emu.frameadvance() end end

local function bmp(path, w, h, px)
  local pad = (4 - (w*3) % 4) % 4
  local f = assert(io.open(path, "wb"))
  local size = 54 + (w*3+pad)*h
  local function u32(v) f:write(string.char(v%256, math.floor(v/256)%256, math.floor(v/65536)%256, math.floor(v/16777216)%256)) end
  local function u16(v) f:write(string.char(v%256, math.floor(v/256)%256)) end
  f:write("BM"); u32(size); u16(0); u16(0); u32(54)
  u32(40); u32(w); u32(h); u16(1); u16(24); u32(0); u32((w*3+pad)*h); u32(2835); u32(2835); u32(0); u32(0)
  for y=h-1,0,-1 do
    for x=0,w-1 do
      local r,g,b = px(x,y)
      f:write(string.char(b,g,r))
    end
    for i=1,pad do f:write("\0") end
  end
  f:close()
end

local COL = {
  {0,0,0},{255,255,255},{255,64,64},{64,255,64},{64,96,255},{255,255,64},{255,64,255},{64,255,255},
  {160,160,160},{128,64,0},{0,128,0},{0,0,128},{128,0,0},{255,160,0},{160,0,160},{96,96,96}}

local function render(bg, path)
  local cnt = memory.read_u16_le(0x4000008 + bg*2, "System Bus")
  local charb = ((cnt>>2)%4) * 0x4000
  local scrb  = ((cnt>>8)%32) * 0x800
  local big   = (cnt>>14)%4
  local size  = (big==0) and 256 or (big==1) and 512 or (big==2) and 256 or 512
  local hsize = (big==1 or big==3) and 512 or 256
  local bpp8  = (cnt%4)>=1
  local function tilepx(tile, pal, px, py)
    local addr
    if bpp8 then addr = charb + tile*64 else addr = charb + tile*32 end
    if bpp8 then
      return memory.read_u8(addr + py*8 + px, "VRAM")
    else
      local b = memory.read_u8(addr + py*4 + math.floor(px/2), "VRAM")
      local idx = (px%2==0) and (b%16) or math.floor(b/16)
      return idx
    end
  end
  bmp(path, 240, 160, function(x,y)
    local tx, ty = math.floor(x/8), math.floor(y/8)
    local sbx = math.floor(tx/32); local sby = math.floor(ty/32)
    local e = memory.read_u16_le(scrb + ((math.floor(ty/32)*(hsize/8)+sbx)*32 + (tx%32) + (ty%32)*32)*2, "VRAM")
    local tile = e % 1024
    local hf = math.floor(e/1024)%2 == 1
    local vf = math.floor(e/2048)%2 == 1
    local pal = math.floor(e/4096)
    local px, py = x%8, y%8
    if hf then px = 7-px end
    if vf then py = 7-py end
    local idx = tilepx(tile, pal, px, py)
    if idx==0 then return 0,0,0 end
    local c = COL[(idx%15)+2]
    return c[1],c[2],c[3]
  end)
end

render(0, out.."mgs-bg0.bmp")
render(1, out.."mgs-bg1.bmp")
render(2, out.."mgs-bg2.bmp")
render(3, out.."mgs-bg3.bmp")
client.screenshot(out.."mgs-real.png")
client.exit()
