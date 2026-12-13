-- Turn a file into a Lua module returning it as a list of string chunks,
-- so it can be compiled into the Lua Flash Store and served from flash.
-- NodeMCU cannot hold a single string over ~4 KB, hence the chunks.
--   lua-5.1 tools/embed.lua <input> <output.lua> [chunk_bytes]

local input, output, size = arg[1], arg[2], tonumber(arg[3] or 1024)
assert(input and output, "usage: embed.lua <input> <output.lua> [chunk_bytes]")

local f = assert(io.open(input, "rb"))
local data = f:read("*a")
f:close()

local out = assert(io.open(output, "wb"))
out:write("-- Generated from ", input, " by tools/embed.lua. Do not edit.\nreturn {\n")
for i = 1, #data, size do
  out:write(string.format("%q", data:sub(i, i + size - 1)), ",\n")
end
out:write("}\n")
out:close()
