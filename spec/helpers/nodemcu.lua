-- busted helper (see .busted): stand-ins for the NodeMCU firmware modules
-- ORION uses, so its Lua code runs unchanged on a PC with Lua 5.1.
-- State lives in the global `nodemcu_mock`; call nodemcu_mock.reset() in
-- before_each. Timers are driven by hand with nodemcu_mock.tick().

local M = {}
nodemcu_mock = M

local WRAP = 2147483648 -- tmr.now() wraps at 2^31 us on NodeMCU

function M.reset()
  M.timers = {}  -- pending one-shot alarms (a set)
  M.now = 0      -- clock, microseconds
  M.latency = 0  -- extra microseconds per tick: simulates late callbacks
  M.out = {}     -- levels written to GPIO0 (NodeMCU pin 3), the output
  M.led = {}     -- levels written to GPIO2 (NodeMCU pin 4), the blue LED
  M.files = {}   -- the SPIFFS file system
  M.json = {}    -- what sjson.decode returns next
end
M.reset()

-- Fire the single pending timer; returns its interval in ms, or nil if none.
function M.tick()
  local t = next(M.timers)
  if not t then return nil end
  M.timers[t] = nil
  local ms = t.ms -- read first: the callback may re-arm this same timer
  M.now = M.now + ms * 1000 + M.latency
  t.cb(t)
  return ms
end

-- Fire timers until none is left; returns the list of intervals.
function M.run()
  local d = {}
  for ms in M.tick do d[#d + 1] = ms end
  return d
end

local function bitop(a, b, f)
  local r, p = 0, 1
  while a > 0 or b > 0 do
    if f(a % 2, b % 2) then r = r + p end
    a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
  end
  return r
end
bit = {
  bxor = function(a, b) return bitop(a, b, function(x, y) return x ~= y end) end,
  band = function(a, b) return bitop(a, b, function(x, y) return x == 1 and y == 1 end) end,
}

tmr = { ALARM_SINGLE = 0, ALARM_AUTO = 1 }
function tmr.now() return M.now % WRAP end
function tmr.time() return math.floor(M.now / 1000000) end
function tmr.create()
  local t = {}
  function t:alarm(ms, _, cb)
    assert(ms >= 1, "timer interval must be >= 1 ms, got " .. tostring(ms))
    self.ms, self.cb = ms, cb
    M.timers[self] = true
  end
  function t:unregister() M.timers[self] = nil end
  return t
end

gpio = { OUTPUT = 1, HIGH = 1, LOW = 0 }
function gpio.mode() end
function gpio.write(pin, level)
  local log = pin == 3 and M.out or pin == 4 and M.led
  assert(log, "write to unexpected pin " .. tostring(pin))
  log[#log + 1] = level
end

file = {
  exists = function(n) return M.files[n] ~= nil end,
  getcontents = function(n) return M.files[n] end,
  putcontents = function(n, s) M.files[n] = s; return true end,
  remove = function(n) M.files[n] = nil end,
  rename = function(a, b) M.files[b] = M.files[a]; M.files[a] = nil end,
}

node = {
  heap = function() return 40000 end,
  getcpufreq = function() return 80 end,
  bootreason = function() return 2, 6 end,
  info = function(group)
    return ({
      hw = { chip_id = 6424074, flash_size = 1024, flash_speed = 40000000 },
      lfs = { lfs_used = 55312, lfs_size = 65536 },
      sw_version = { node_version_major = 3, node_version_minor = 0, node_version_revision = 0,
        git_commit_id = "c8faff28e7e1676c7d14ece13e2cbb293860337e" },
    })[group]
  end,
}
file.fsinfo = function() return 459330, 1004, 460334 end
wifi = { getchannel = function() return 6 end, ap = { getclient = function() return { ["aa"] = "192.168.4.2" } end } }
sjson = {
  encode = function() return "{}" end,
  decode = function() return M.json end,
}
encoder = { toBase64 = function(s) return "b64:" .. s end }

-- Generated at build time (see Makefile); fixed stand-ins for the tests.
package.preload.version = function() return "test" end
package.preload.www = function() return { "abc", "defg" } end
