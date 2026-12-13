-- Print the flash offset of the Lua Flash Store for a NodeMCU firmware image.
--   lua-5.1 tools/lfs_offset.lua build/nodemcu.bin      ->  0x72000
--
-- NodeMCU keeps its partition table in the image's first IROM0 page (flash
-- offset 0x10000): a header word, then {type, addr, size} records ending with
-- {0, _irom0_text_end, 0}. At first boot the firmware places LFS right after
-- IROM0, aligned to 8 KB (PT_CHUNK in app/user/user_main.c). This reproduces
-- that rule, as NodeMCU's own tools/nodemcu-partition.py does.

local IROM0_FLASH = 0x10000      -- flash offset of IROM0 text
local IROM0_MAPPED = 0x40210000  -- its address in the memory map
local PT_CHUNK = 0x2000
local LFS_TYPE = 103             -- NODEMCU_PARTITION_LFS

local function u32(s, i)
  local a, b, c, d = s:byte(i, i + 3)
  return a + b * 0x100 + c * 0x10000 + d * 0x1000000
end

local function lfs_offset(image)
  assert(#image > IROM0_FLASH + 0x100, "image too small to hold a partition table")
  local pos = IROM0_FLASH + 1 + 4 -- 1-based, after the header word
  local lfs_addr, irom0_end
  for _ = 1, 32 do
    local ptype, addr = u32(image, pos), u32(image, pos + 4)
    if ptype == 0 then
      irom0_end = addr
      break
    elseif ptype == LFS_TYPE then
      lfs_addr = addr
    end
    pos = pos + 12
  end
  assert(irom0_end and irom0_end > IROM0_MAPPED, "no partition table end marker found")
  if lfs_addr and lfs_addr ~= 0 then return lfs_addr end -- fixed in user_main.c
  local size = irom0_end - IROM0_MAPPED
  return IROM0_FLASH + math.floor((size + PT_CHUNK - 1) / PT_CHUNK) * PT_CHUNK
end

-- Run as a script, the chunk's varargs are the command-line arguments;
-- loaded with dofile (as the tests do) they are empty.
local path = ...
if path then
  local f = assert(io.open(path, "rb"))
  local image = f:read("*a")
  f:close()
  print(string.format("0x%x", lfs_offset(image)))
end

return lfs_offset
