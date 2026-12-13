-- Turns a transmit request into a keying string and starts the player.
--
-- Request (JSON from the web UI; any cipher is applied in the browser so the
-- key never crosses the radio link):
-- { mode = "morse"|"tap"|"light"|"uart"|"manchester",
--   text = "...", wpm = 8, tap_ms = 150, bit_ms = 100,
--   light = { kind=..., n=..., period=..., letter=..., lfl=... },
--   repeat = 1 (0 = until stopped), gap = 0 (seconds), persist = false }

local player = require("player")
local relay = require("relay")

local M = { mode = "", text = "", unit = 0, persist = false }
local MAX_TEXT = 512
local LIGHT_UNIT_MS = 50

local function clamp(v, lo, hi, def)
  v = tonumber(v) or def
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

-- Returns starter, unit (ms). starter() gives a fresh streaming encoder
-- (next_piece, count) for each pass; see kstr.lua.
local function encode(j)
  local mode = j.mode
  if mode == "light" then
    local p = type(j.light) == "table" and j.light or {}
    local enc = require("enc_light")
    enc(p) -- validate now, so a bad request fails before anything plays
    return function() return enc(p) end, LIGHT_UNIT_MS
  end
  local text = tostring(j.text or "")
  if #text == 0 then error("message is empty") end
  if #text > MAX_TEXT then error("message longer than " .. MAX_TEXT) end
  if mode == "morse" then
    local enc = require("enc_morse")
    return function() return enc(text) end, math.floor(1200 / clamp(j.wpm, 1, 40, 8))
  elseif mode == "tap" then
    local enc = require("enc_tap")
    return function() return enc(text) end, clamp(j.tap_ms, 20, 2000, 150)
  elseif mode == "uart" or mode == "manchester" then
    local enc = require("enc_binary")
    local bit_ms = clamp(j.bit_ms, 2, 5000, 100)
    return function() return enc(text, mode) end,
      mode == "uart" and bit_ms or math.floor(bit_ms / 2)
  end
  error("unknown mode: " .. tostring(mode))
end

-- Starts a job from a decoded table. Returns the effective unit in ms.
function M.start(j, cfg)
  player.stop()
  local starter, unit = encode(j)
  local _, count = starter()
  unit = math.floor(unit)
  if unit < cfg.min_unit then unit = cfg.min_unit end
  local reps = math.floor(clamp(j["repeat"], 0, 100000, 1))
  local gap = math.floor(clamp(j.gap, 0, 3600, 0) * 1000)
  player.play(starter, count, unit, reps, gap)
  M.t0, M.sw0 = tmr.time(), relay.switches
  M.mode, M.unit, M.persist = j.mode, unit, j.persist == true
  M.text = j.mode == "light" and "" or tostring(j.text):sub(1, 64)
  if M.persist then
    file.putcontents("job.json", sjson.encode(j))
  else
    file.remove("job.json")
  end
  return unit
end

function M.stop()
  player.stop()
  file.remove("job.json")
  M.persist = false
end

-- Resume a persisted job after reboot (lighthouse / beacon use).
function M.resume(cfg)
  if not file.exists("job.json") then return end
  local ok, j = pcall(sjson.decode, file.getcontents("job.json"))
  if ok and type(j) == "table" then
    pcall(M.start, j, cfg)
  end
end

-- Measured OFF->ON switches per hour for the running job, once there is
-- enough data (10 s); nil otherwise.
function M.rate()
  if player.state == "idle" or not M.t0 then return nil end
  local dt = tmr.time() - M.t0
  if dt < 10 then return nil end
  return math.floor((relay.switches - M.sw0) * 3600 / dt)
end

function M.status()
  return {
    state = player.state, mode = M.mode, text = M.text,
    pos = player.pos, len = player.len, rep = player.rep, reps = player.reps,
    unit = M.unit, persist = M.persist,
    out = relay.get(), heap = node.heap(), rate = M.rate(),
    version = require("version"),
  }
end

return M
