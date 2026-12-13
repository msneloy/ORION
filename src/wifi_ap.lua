-- Soft access point. Open on first boot; WPA2 once a password is set.

local M = { ip = "192.168.4.1" }

function M.start(cfg)
  wifi.setmode(wifi.SOFTAP, false)
  local ssid = cfg.ssid
  if ssid == "" then
    ssid = "ORION-" .. wifi.ap.getmac():gsub(":", ""):sub(-4):upper()
  end
  local ap = { ssid = ssid, channel = cfg.channel, max = 4, save = false }
  if #cfg.wifi_pass >= 8 then
    ap.auth = wifi.WPA2_PSK
    ap.pwd = cfg.wifi_pass
  else
    ap.auth = wifi.OPEN
  end
  wifi.ap.config(ap)
  wifi.ap.setip({ ip = M.ip, netmask = "255.255.255.0", gateway = M.ip })
  M.ssid = ssid
  print("ORION: AP '" .. ssid .. "' " .. (ap.auth == wifi.OPEN and "OPEN" or "WPA2") .. " at " .. M.ip)
end

return M
