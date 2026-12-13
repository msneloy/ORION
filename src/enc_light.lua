-- Navigation-light rhythms (IALA Recommendation E-110 abbreviations).
-- Streaming encoder (see kstr.lua) yielding one keying string = one full
-- period; the player repeats it. Unit = 50 ms (set in job.lua), so 20 units = 1 s.
--
-- p = {
--   kind   = "F" | "Fl" | "LFl" | "Q" | "VQ" | "UQ" | "Iso" | "Oc" | "Mo",
--   n      = flashes per group (Fl, LFl, Q, VQ, UQ, Oc); 0 = continuous Q/VQ/UQ
--   period = seconds (0/nil = shortest legal period for the pattern)
--   letter = Morse letter for Mo, e.g. "U" or "A"
--   lfl    = true to add one long flash after the group (south cardinal)
-- }

local kstr = require("kstr")
local S = 20 -- units per second

local MORSE = {
  A = ".-", B = "-...", C = "-.-.", D = "-..", E = ".", F = "..-.",
  G = "--.", H = "....", I = "..", J = ".---", K = "-.-", L = ".-..",
  M = "--", N = "-.", O = "---", P = ".--.", Q = "--.-", R = ".-.",
  S = "...", T = "-", U = "..-", V = "...-", W = ".--", X = "-..-",
  Y = "-.--", Z = "--..",
}

-- Quick-flash rates: ON units, OFF units per flash.
local QUICK = {
  Q = { 6, 14 },  -- 60 flashes per minute
  VQ = { 4, 6 },  -- 120 per minute
  UQ = { 2, 3 },  -- 240 per minute
}

local function list_units(segs)
  local t = 0
  for i = 1, #segs do t = t + segs[i][2] end
  return t
end

return function(p)
  local kind = p.kind or "Fl"
  local n = math.floor(tonumber(p.n) or 1)
  if n < 0 then n = 0 end
  if n > 12 then n = 12 end
  local period = math.floor((tonumber(p.period) or 0) * S + 0.5)
  local segs = {} -- { on, units }
  local function add(on, u) segs[#segs + 1] = { on, u } end
  local trailing_on = false -- Oc: the remainder of the period is light

  if kind == "F" then
    add(true, S)
    period = 0
  elseif kind == "Fl" or kind == "LFl" then
    local on = kind == "Fl" and 10 or 40 -- 0.5 s flash, 2 s long flash
    if n < 1 then n = 1 end
    for k = 1, n do
      if k > 1 then add(false, 20) end
      add(true, on)
    end
    add(false, 3 * on)
  elseif QUICK[kind] then
    local r = QUICK[kind]
    local cnt = n == 0 and 1 or n
    for _ = 1, cnt do
      add(true, r[1]); add(false, r[2])
    end
    if p.lfl then add(true, 40); add(false, 20) end
    if n == 0 and not p.lfl then period = 0 end
  elseif kind == "Iso" then
    local half = period > 0 and math.floor(period / 2) or S
    if half < 2 then half = 2 end
    add(true, half); add(false, half)
    period = 0
  elseif kind == "Oc" then
    if n < 1 then n = 1 end
    for k = 1, n do
      if k > 1 then add(true, 20) end
      add(false, 20) -- 1 s eclipse
    end
    add(true, 60)
    trailing_on = true
  elseif kind == "Mo" then
    local code = MORSE[(p.letter or "U"):upper():sub(1, 1)] or MORSE.U
    for j = 1, #code do
      if j > 1 then add(false, 10) end
      add(true, code:sub(j, j) == "." and 10 or 30)
    end
    add(false, 30)
  else
    error("unknown light kind: " .. tostring(kind))
  end

  -- Pad to the requested period with dark (or light, for occulting).
  local used = list_units(segs)
  if period > used then add(trailing_on, period - used) end

  local b = kstr.new()
  for i = 1, #segs do kstr.emit(b, segs[i][1], segs[i][2]) end
  local ks = kstr.done(b)
  return function()
    local k = ks
    ks = nil
    return k
  end, 1
end
