-- Tap code (5x5 Polybius square, K is sent as C), as light flashes.
--
--        1 2 3 4 5
--     1  A B C D E
--     2  F G H I J
--     3  L M N O P
--     4  Q R S T U
--     5  V W X Y Z
--
-- Each letter = <row> flashes, pause, <column> flashes.
-- Timing (units): flash 1, gap between flashes 1, row/column gap 3,
-- letter gap 7, word gap 14. Digits are spelled out; other characters
-- are skipped.

local kstr = require("kstr")

local SQUARE = "ABCDEFGHIJLMNOPQRSTUVWXYZ"
local DIGITS = { "ZERO", "ONE", "TWO", "THREE", "FOUR", "FIVE", "SIX",
  "SEVEN", "EIGHT", "NINE" }

local function flashes(b, n)
  for k = 1, n do
    if k > 1 then kstr.emit(b, false, 1) end
    kstr.emit(b, true, 1)
  end
end

-- Streaming encoder (see kstr.lua).
return function(text)
  text = text:upper():gsub("%d", function(d)
    return " " .. DIGITS[tonumber(d) + 1] .. " "
  end)
  local i, n = 0, #text
  local gap, sent, finished = 0, false, false

  local function next_piece()
    if finished then return nil end
    i = i + 1
    if i > n then
      finished = true
      return sent and kstr.seg(false, 14) or nil
    end
    local ch = text:sub(i, i)
    if ch == "K" then ch = "C" end
    local p = SQUARE:find(ch, 1, true)
    if p then
      local b = kstr.new()
      if gap > 0 then kstr.emit(b, false, gap) end
      flashes(b, math.floor((p - 1) / 5) + 1)
      kstr.emit(b, false, 3)
      flashes(b, (p - 1) % 5 + 1)
      sent, gap = true, 7
      return kstr.done(b)
    elseif ch:match("%s") and sent then
      gap = 14
    end
    return ""
  end

  return next_piece, n + 1
end
