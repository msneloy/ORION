-- Persistent settings in config.json on SPIFFS.

local M = {}

M.DEFAULTS = {
  ssid = "",           -- "" = ORION-XXXX from the MAC address
  wifi_pass = "",      -- "" = open network (first boot); 8..63 chars = WPA2
  ui_auth = "",        -- "" = no login; else base64("orion:<password>")
  channel = 6,
  active_low = true,   -- output on GPIO0; most ESP-01S relay boards switch on LOW
  led_mirror = true,   -- blue LED on GPIO2 shows what the output sends
  min_unit = 40,       -- ms; shortest segment allowed (protects relays)
  callsign = "",
}

function M.load()
  local c = {}
  if file.exists("config.json") then
    local ok, t = pcall(sjson.decode, file.getcontents("config.json"))
    if ok and type(t) == "table" then c = t end
  end
  for k, v in pairs(M.DEFAULTS) do
    if c[k] == nil then c[k] = v end
  end
  return c
end

function M.save(c)
  file.putcontents("config.tmp", sjson.encode(c))
  file.remove("config.json")
  file.rename("config.tmp", "config.json")
end

return M
