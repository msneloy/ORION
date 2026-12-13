-- tools/embed.lua must round-trip arbitrary binary data (the gzipped page).

describe("embed tool", function()
  it("round-trips every byte value through a generated module", function()
    local bytes = {}
    for i = 0, 255 do bytes[#bytes + 1] = string.char(i) end
    local data = table.concat(bytes):rep(9) -- 2304 bytes, several chunks

    local input, output = os.tmpname(), os.tmpname()
    local f = assert(io.open(input, "wb"))
    f:write(data)
    f:close()

    local saved = _G.arg
    _G.arg = { input, output, "1000" }
    local ok, err = pcall(dofile, "tools/embed.lua")
    _G.arg = saved
    assert(ok, err)

    local chunks = dofile(output)
    os.remove(input)
    os.remove(output)
    assert.equals(3, #chunks)
    assert.equals(data, table.concat(chunks))
  end)
end)
