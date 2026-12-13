-- Output driver: the one place that touches the hardware.
--   GPIO0 drives the relay / MOSFET / SSR input (fixed by the board).
--   GPIO2 drives the ESP-01S blue LED (active-low), which mirrors the output
--   when cfg.led_mirror is set. It is driven in software, not wired to the
--   output, so boot and flashing glitches on the LED pin never reach the lamp.
-- M.switches counts OFF->ON transitions, for the relay-wear estimate.

local M = { switches = 0 }
local OUT, LED = 3, 4 -- NodeMCU pin indexes: 3 = GPIO0, 4 = GPIO2
local on_level, off_level, led
local cur, ready

function M.init(cfg)
  on_level = cfg.active_low and gpio.LOW or gpio.HIGH
  off_level = cfg.active_low and gpio.HIGH or gpio.LOW
  gpio.mode(OUT, gpio.OUTPUT)
  led = cfg.led_mirror == true
  if led then gpio.mode(LED, gpio.OUTPUT) end
  cur, ready = nil, true
  M.set(false)
end

function M.set(on)
  if not ready or on == cur then return end -- no-op before init()
  if on and cur == false then M.switches = M.switches + 1 end
  cur = on
  gpio.write(OUT, on and on_level or off_level)
  if led then gpio.write(LED, on and gpio.LOW or gpio.HIGH) end
end

function M.get()
  return cur == true
end

return M
