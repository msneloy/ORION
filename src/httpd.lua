-- Minimal HTTP/1.1 server: serves the UI and the JSON API.
--
--   GET  /                 web UI (gzipped, from the LFS module "www")
--   GET  /api/status       transmitter state
--   GET  /api/sys          chip and firmware facts (see sysinfo.lua)
--   POST /api/send         start a transmission (see job.lua)
--   POST /api/stop         stop and clear "resume on boot"
--   POST /api/manual       {"on":true|false} drive the output by hand
--                          (an "on" times out after 10 s)
--   GET  /api/config       settings (never returns passwords)
--   POST /api/config       change settings; network changes restart the AP
--   POST /api/factory      erase settings and restart
--   anything else (GET)    302 to the UI, which triggers captive-portal popups

local job = require("job")
local relay = require("relay")
local config = require("config")

local M = {}
local MAX = 4096
local HOME = "http://192.168.4.1/"
local manual_off = tmr.create()

-- Parse a buffered request. Returns a request table, nil if more data is
-- needed, or false if the request is malformed or too large.
function M.parse(buf)
  local he = buf:find("\r\n\r\n", 1, true)
  if not he then
    if #buf > MAX then return false end
    return nil
  end
  local head = buf:sub(1, he - 1)
  local cl = tonumber(head:match("\n[Cc]ontent%-[Ll]ength:%s*(%d+)")) or 0
  if he + 3 + cl > MAX then return false end
  if #buf < he + 3 + cl then return nil end
  local method, path = head:match("^(%u+) (%S+)")
  if not method then return false end
  return {
    method = method,
    path = path:match("^[^?#]*"),
    body = buf:sub(he + 4, he + 3 + cl),
    auth = head:match("\n[Aa]uthorization:%s*Basic%s+(%S+)"),
  }
end

-- Send chunks produced by next_chunk() one at a time, then close.
local function stream(sock, next_chunk)
  local function go(s)
    local d = next_chunk()
    if d then s:send(d) else s:close() end
  end
  sock:on("sent", go)
  go(sock)
end

local function reply(sock, status, ctype, body, extra)
  local parts = {
    "HTTP/1.1 " .. status .. "\r\nContent-Type: " .. ctype ..
    "\r\nContent-Length: " .. #body ..
    "\r\nCache-Control: no-store\r\nConnection: close\r\n" ..
    (extra or "") .. "\r\n",
  }
  if #body > 0 then parts[2] = body end
  local i = 0
  stream(sock, function() i = i + 1; return parts[i] end)
end

local function json(sock, t, status)
  reply(sock, status or "200 OK", "application/json", sjson.encode(t))
end

local function fail(sock, err)
  err = tostring(err):gsub("^.-:%d+: ", "")
  json(sock, { error = err }, "400 Bad Request")
end

-- The gzipped page is compiled into LFS as the generated module "www": a
-- list of string chunks (NodeMCU cannot hold one string over ~4 KB), so
-- serving it costs no RAM beyond the chunk being sent.
local function serve_ui(sock)
  local www = require("www")
  local size = 0
  for i = 1, #www do size = size + #www[i] end
  local header = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\n" ..
    "Content-Encoding: gzip\r\nContent-Length: " .. size ..
    "\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
  local i = -1
  stream(sock, function()
    i = i + 1
    if i == 0 then return header end
    return www[i]
  end)
end

local function restart_soon()
  tmr.create():alarm(1500, tmr.ALARM_SINGLE, function() node.restart() end)
end

local function public_config(cfg)
  return {
    version = require("version"),
    ssid = require("wifi_ap").ssid, ssid_set = cfg.ssid, channel = cfg.channel,
    open = cfg.wifi_pass == "", login = cfg.ui_auth ~= "",
    active_low = cfg.active_low,
    led_mirror = cfg.led_mirror,
    min_unit = cfg.min_unit, callsign = cfg.callsign,
  }
end

-- Apply settings from the UI. Returns true if a restart is needed.
local function apply_config(cfg, j)
  local restart = false
  if j.ssid ~= nil then
    local s = tostring(j.ssid)
    if #s > 32 then error("SSID is at most 32 characters") end
    if s ~= cfg.ssid then cfg.ssid, restart = s, true end
  end
  if j.wifi_open == true then
    if cfg.wifi_pass ~= "" then cfg.wifi_pass, restart = "", true end
  elseif type(j.wifi_pass) == "string" and j.wifi_pass ~= "" then
    if #j.wifi_pass < 8 or #j.wifi_pass > 63 then
      error("Wi-Fi password must be 8 to 63 characters")
    end
    cfg.wifi_pass, restart = j.wifi_pass, true
  end
  if j.ui_clear == true then
    cfg.ui_auth = ""
  elseif type(j.ui_pass) == "string" and j.ui_pass ~= "" then
    cfg.ui_auth = encoder.toBase64("orion:" .. j.ui_pass)
  end
  local ch = tonumber(j.channel)
  if ch and ch >= 1 and ch <= 13 and ch ~= cfg.channel then
    cfg.channel, restart = math.floor(ch), true
  end
  local hw = false
  if j.active_low ~= nil and (j.active_low == true) ~= cfg.active_low then
    cfg.active_low, hw = j.active_low == true, true
  end
  if j.led_mirror ~= nil and (j.led_mirror == true) ~= cfg.led_mirror then
    cfg.led_mirror, hw = j.led_mirror == true, true
  end
  local mu = tonumber(j.min_unit)
  if mu then cfg.min_unit = math.floor(mu < 10 and 10 or (mu > 1000 and 1000 or mu)) end
  if j.callsign ~= nil then
    cfg.callsign = tostring(j.callsign):upper():gsub("[^%w/]", ""):sub(1, 16)
  end
  if hw then
    job.stop()
    relay.init(cfg)
  end
  return restart
end

local function decode(body)
  local ok, j = pcall(sjson.decode, body)
  if not ok or type(j) ~= "table" then error("body must be a JSON object") end
  return j
end

local function handle(sock, req, cfg)
  if cfg.ui_auth ~= "" and req.auth ~= cfg.ui_auth then
    return reply(sock, "401 Unauthorized", "text/plain", "login required",
      'WWW-Authenticate: Basic realm="ORION"\r\n')
  end
  local m, p = req.method, req.path
  if m == "GET" and (p == "/" or p == "/index.html") then
    return serve_ui(sock)
  elseif p == "/api/status" then
    return json(sock, job.status())
  elseif m == "GET" and p == "/api/sys" then
    return json(sock, require("sysinfo").get())
  elseif m == "POST" and p == "/api/send" then
    manual_off:unregister() -- a pending manual cut-off must not cut a message
    local ok, r = pcall(function() return job.start(decode(req.body), cfg) end)
    if not ok then return fail(sock, r) end
    return json(sock, { ok = true, unit = r })
  elseif m == "POST" and p == "/api/stop" then
    manual_off:unregister()
    job.stop()
    return json(sock, { ok = true })
  elseif m == "POST" and p == "/api/manual" then
    local ok, j = pcall(decode, req.body)
    if not ok then return fail(sock, j) end
    job.stop()
    relay.set(j.on == true)
    -- If the phone drops off the network mid-press, the "off" never arrives:
    -- a manual "on" switches itself off after 10 s unless renewed.
    if j.on == true then
      manual_off:alarm(10000, tmr.ALARM_SINGLE, function() relay.set(false) end)
    else
      manual_off:unregister()
    end
    return json(sock, { ok = true, out = relay.get() })
  elseif m == "GET" and p == "/api/config" then
    return json(sock, public_config(cfg))
  elseif m == "POST" and p == "/api/config" then
    local ok, r = pcall(function() return apply_config(cfg, decode(req.body)) end)
    if not ok then return fail(sock, r) end
    config.save(cfg)
    if r then restart_soon() end
    return json(sock, { ok = true, restart = r })
  elseif m == "POST" and p == "/api/factory" then
    job.stop()
    file.remove("config.json")
    restart_soon()
    return json(sock, { ok = true, restart = true })
  elseif m == "GET" then
    return reply(sock, "302 Found", "text/plain", "", "Location: " .. HOME .. "\r\n")
  end
  reply(sock, "404 Not Found", "text/plain", "not found")
end

M.handle = handle -- exposed for tests

function M.start(cfg)
  local srv = net.createServer(net.TCP, 10)
  srv:listen(80, function(c)
    local buf = ""
    c:on("receive", function(sock, data)
      if not buf then return end
      buf = buf .. data
      local req = M.parse(buf)
      if req == nil then return end
      buf = nil
      if req == false then
        return reply(sock, "413 Payload Too Large", "text/plain", "bad request")
      end
      local ok, err = pcall(handle, sock, req, cfg)
      if not ok then reply(sock, "500 Internal Server Error", "text/plain", tostring(err)) end
    end)
  end)
  M.srv = srv
end

return M
