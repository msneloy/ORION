-- tools/lfs_offset.lua must place LFS where the firmware will look for it.

local function le32(n)
  local t = {}
  for i = 1, 4 do
    t[i] = string.char(n % 256)
    n = math.floor(n / 256)
  end
  return table.concat(t)
end

-- A firmware image with the partition table layout of user_main.c.
local function image(irom0_end, lfs_addr)
  local records = {
    { 101, 0x00000, 0x0B000 }, { 4, 0x0D000, 0x1000 }, { 5, 0x0F000, 0x1000 },
    { 102, 0x10000, 0 }, { 103, lfs_addr or 0, 0x10000 }, { 106, 0, 0xFFFFFFFF },
    { 6, 0, 0x3000 }, { 0, irom0_end, 0 },
  }
  local t = { string.rep("\255", 0x10000), le32(0x118) }
  for _, r in ipairs(records) do t[#t + 1] = le32(r[1]) .. le32(r[2]) .. le32(r[3]) end
  t[#t + 1] = string.rep("\255", 0x200)
  return table.concat(t)
end

describe("LFS offset", function()
  local lfs_offset = dofile("tools/lfs_offset.lua")

  it("matches what the chip reported for the v0.1 firmware (0x72000)", function()
    assert.equals(0x72000, lfs_offset(image(0x40271000)))
  end)

  it("aligns IROM0 to 8 KB, not 4 KB", function()
    assert.equals(0x72000, lfs_offset(image(0x40270001)))
    assert.equals(0x74000, lfs_offset(image(0x40272001)))
  end)

  it("honours a fixed LFS address in the table", function()
    assert.equals(0x80000, lfs_offset(image(0x40271000, 0x80000)))
  end)

  it("rejects images without a partition table", function()
    assert.has_error(function() lfs_offset(string.rep("\255", 0x10200)) end)
  end)
end)
