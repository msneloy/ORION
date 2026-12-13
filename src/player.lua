-- Plays a streaming encoder (see kstr.lua) on a one-shot timer.
-- Keying pieces are pulled one at a time as the output plays, so memory use
-- and CPU time per timer tick stay small whatever the message length.

local relay = require("relay")

local M = { state = "idle", pos = 0, len = 0, rep = 0, reps = 0, unit = 0 }
local t = tmr.create()
local start_pass, next_piece, gap_ms
local cur, ci = "", 1
local due -- tmr.now() time (us) the current segment should end

-- Timer latency would add up over thousands of segments, so every segment
-- is scheduled against an absolute deadline instead. tmr.now() wraps at 2^31.
local WRAP = 2147483648
local function wait(ms)
  due = (due + ms * 1000) % WRAP
  local d = (due - tmr.now()) % WRAP
  if d > WRAP / 2 then d = 0 end -- already late
  d = math.floor(d / 1000)
  t:alarm(d < 1 and 1 or d, tmr.ALARM_SINGLE, M.step)
end

-- Make sure cur[ci] is a segment. Returns false at the end of the pass.
local function fill()
  while ci > #cur do
    if not next_piece then return false end
    local p = next_piece()
    if not p then
      next_piece = nil
      return false
    end
    M.pos = M.pos + 1
    cur, ci = p, 1
  end
  return true
end

local function new_pass()
  next_piece = start_pass()
  cur, ci, M.pos = "", 1, 0
end

function M.step()
  if not fill() then
    M.rep = M.rep + 1
    if M.reps > 0 and M.rep >= M.reps then
      M.stop()
      return
    end
    new_pass()
    if gap_ms > 0 then
      relay.set(false)
      M.state = "gap"
      wait(gap_ms)
      return
    end
    if not fill() then return M.stop() end
  end
  M.state = "sending"
  -- Merge adjacent segments of the same level into one timer period.
  local on = cur:byte(ci) < 96
  local units = 0
  while fill() do
    local c = cur:byte(ci)
    if (c < 96) ~= on then break end
    units = units + (on and c - 64 or c - 96)
    ci = ci + 1
  end
  relay.set(on)
  wait(units * M.unit)
end

-- starter(): returns a fresh next_piece function for each pass.
-- len: pieces per pass (progress). unit: ms. reps: 0 = forever.
-- gap: ms between repeats.
function M.play(starter, len, unit, reps, gap)
  M.stop()
  start_pass, gap_ms = starter, gap or 0
  M.unit, M.reps, M.rep, M.len = unit, reps or 1, 0, len
  new_pass()
  if not fill() then
    M.stop()
    error("nothing encodable in message")
  end
  due = tmr.now()
  M.step()
end

function M.stop()
  t:unregister()
  relay.set(false)
  M.state = "idle"
  start_pass, next_piece, cur, ci = nil, nil, "", 1
end

return M
