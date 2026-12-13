-- ORION boot, run from the Lua Flash Store by the firmware's LUA_INIT_STRING
-- (firmware/config/user_config.h). Nothing ORION needs lives on the file
-- system: code, web page and version are all in LFS, which keeps updates to
-- one esptool write and leaves the settings in SPIFFS untouched.
--
-- Forces the output OFF at once, then waits 3 s before starting. To stay at
-- the Lua prompt (for recovery), type during the wait:  ORION_ABORT = true

-- Let require() find modules in LFS.
table.insert(package.loaders, 2, function(name)
  return node.LFS.get(name)
end)

do
  local c = require("config").load()
  gpio.mode(3, gpio.OUTPUT) -- GPIO0: the output
  gpio.write(3, c.active_low and gpio.HIGH or gpio.LOW)
  if c.led_mirror then
    gpio.mode(4, gpio.OUTPUT)
    gpio.write(4, gpio.HIGH) -- GPIO2: ESP-01S LED is active-low, so off
  end
  package.loaded.config = nil
end

print("ORION " .. require("version") .. ": starting in 3 s (ORION_ABORT = true to stop)")
tmr.create():alarm(3000, tmr.ALARM_SINGLE, function()
  if ORION_ABORT then
    print("ORION: boot aborted")
    return
  end
  local ok, err = pcall(require, "main")
  if not ok then print("ORION: start failed: " .. tostring(err)) end
end)
