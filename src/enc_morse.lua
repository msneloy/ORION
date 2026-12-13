-- International Morse code (ITU-R M.1677-1) encoder.
--
-- Timing (in units): dot 1, dash 3, gap inside a character 1,
-- gap between characters 3, gap between words 7.
-- Prosigns are written in angle brackets and sent run together, with no
-- character gap: <AR> end of message, <BT> break, <SK> end of work,
-- <KN> go ahead (named station only), <SOS> distress, <AS> wait, <HH> error.
-- Unknown characters are skipped.

local kstr = require("kstr")

local T = {
  A = ".-", B = "-...", C = "-.-.", D = "-..", E = ".", F = "..-.",
  G = "--.", H = "....", I = "..", J = ".---", K = "-.-", L = ".-..",
  M = "--", N = "-.", O = "---", P = ".--.", Q = "--.-", R = ".-.",
  S = "...", T = "-", U = "..-", V = "...-", W = ".--", X = "-..-",
  Y = "-.--", Z = "--..",
  ["0"] = "-----", ["1"] = ".----", ["2"] = "..---", ["3"] = "...--",
  ["4"] = "....-", ["5"] = ".....", ["6"] = "-....", ["7"] = "--...",
  ["8"] = "---..", ["9"] = "----.",
  ["."] = ".-.-.-", [","] = "--..--", ["?"] = "..--..", ["'"] = ".----.",
  ["!"] = "-.-.--", ["/"] = "-..-.", ["("] = "-.--.", [")"] = "-.--.-",
  ["&"] = ".-...", [":"] = "---...", [";"] = "-.-.-.", ["="] = "-...-",
  ["+"] = ".-.-.", ["-"] = "-....-", ["_"] = "..--.-", ['"'] = ".-..-.",
  ["$"] = "...-..-", ["@"] = ".--.-.",
}

-- Streaming encoder (see kstr.lua). 1 unit = one dot.
return function(text)
  text = text:upper()
  local i, n = 0, #text
  local gap = 0        -- OFF units owed before the next mark
  local sent = false   -- anything emitted yet?
  local prosign = false
  local finished = false

  local function next_piece()
    if finished then return nil end
    i = i + 1
    if i > n then
      finished = true
      -- Trailing word gap keeps repeats separated.
      return sent and kstr.seg(false, 7) or nil
    end
    local ch = text:sub(i, i)
    if ch == "<" then
      prosign = true
    elseif ch == ">" then
      prosign = false
      if sent and gap < 3 then gap = 3 end
    elseif ch == " " or ch == "\n" or ch == "\r" or ch == "\t" then
      if sent then gap = 7 end
    else
      local code = T[ch]
      if code then
        local b = kstr.new()
        if gap > 0 then kstr.emit(b, false, gap) end
        for j = 1, #code do
          if j > 1 then kstr.emit(b, false, 1) end
          kstr.emit(b, true, code:sub(j, j) == "." and 1 or 3)
        end
        sent = true
        gap = prosign and 1 or 3
        return kstr.done(b)
      end
    end
    return ""
  end

  return next_piece, n + 1
end
