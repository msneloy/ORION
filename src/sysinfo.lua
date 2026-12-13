-- Chip and firmware facts for the UI's SYSTEM panel (GET /api/sys).
--
-- Only what the ESP8266 and NodeMCU can really report: the chip has no
-- temperature sensor and NodeMCU has no CPU-load figure. Values are sent raw
-- (node.info tables as NodeMCU returns them) and the page formats them, which
-- keeps this module small in the 64 KB Lua Flash Store.

local relay = require("relay")

local M = {}

function M.get()
  local n = 0
  for _ in pairs(wifi.ap.getclient()) do n = n + 1 end
  return {
    hw = node.info("hw"), lfs = node.info("lfs"), sw = node.info("sw_version"),
    fs = { file.fsinfo() }, boot = { node.bootreason() },
    cpu = node.getcpufreq(), up = tmr.time(), heap = node.heap(),
    clients = n, ch = wifi.getchannel(), switches = relay.switches,
  }
end

return M
