-- ORION keying strings.
--
-- Every transmission mode compiles to "keying strings" that the player walks.
-- Each byte is one timed segment:
--   'A'..'Z'  output ON  for 1..26 units
--   'a'..'z'  output OFF for 1..26 units
-- Longer segments are split ('Zf' = ON 32 units). Adjacent segments of the
-- same level are merged by the player, so encoders never need to care.
--
-- Encoders are streaming: encoder(input) returns next, count, where each
-- next() call returns the keying string for one more input symbol (possibly
-- "") and nil when finished; count is the number of next() results, used for
-- progress. Nothing long is ever built in RAM: NodeMCU cannot hold a string
-- over ~4 KB, and encoding a whole message up front blocks the CPU for
-- seconds on an ESP8266.

local M = {}

function M.new()
  return { n = 0 }
end

-- Append a segment: on = true/false, units = positive integer.
function M.emit(b, on, units)
  units = math.floor(units + 0.5)
  local base = on and 64 or 96
  while units > 0 do
    local k = units > 26 and 26 or units
    b.n = b.n + 1
    b[b.n] = string.char(base + k)
    units = units - k
  end
end

function M.done(b)
  return table.concat(b, "", 1, b.n)
end

-- One segment as a keying string.
function M.seg(on, units)
  local b = M.new()
  M.emit(b, on, units)
  return M.done(b)
end

-- Total length of a keying string in units.
function M.units(ks)
  local t = 0
  for i = 1, #ks do
    local c = ks:byte(i)
    t = t + (c < 96 and c - 64 or c - 96)
  end
  return t
end

return M
