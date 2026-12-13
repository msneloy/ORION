-- Shared test utilities for keying strings and streaming encoders.

local M = {}

-- Drain a streaming encoder (next_piece, count) into one keying string,
-- checking the encoder contract on the way.
function M.drain(next_piece, count)
  local t, calls = {}, 0
  for p in next_piece do
    calls = calls + 1
    t[#t + 1] = p
  end
  assert(next_piece() == nil, "encoder stays finished")
  assert(calls <= count, "count " .. count .. " covers " .. calls .. " pieces")
  return table.concat(t)
end

-- A starter for player.play() that yields the given pieces each pass.
function M.pieces(...)
  local list = { ... }
  return function()
    local i = 0
    return function() i = i + 1; return list[i] end, #list
  end
end

-- Expand a keying string into one boolean (output on?) per unit.
function M.levels(ks)
  local t = {}
  for i = 1, #ks do
    local c = ks:byte(i)
    local on = c < 96
    for _ = 1, on and c - 64 or c - 96 do t[#t + 1] = on end
  end
  return t
end

return M
