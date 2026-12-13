-- config.lua (persistence) and the settings endpoints in httpd.lua

local mock = nodemcu_mock

describe("config", function()
  local config

  before_each(function()
    mock.reset()
    package.loaded.config = nil
    config = require("config")
  end)

  it("uses the defaults on first boot", function()
    local c = config.load()
    assert.equals("", c.wifi_pass) -- open network until a password is set
    assert.is_true(c.active_low)
    assert.is_true(c.led_mirror)
    assert.equals(40, c.min_unit)
  end)

  it("fills missing keys of a saved file with defaults", function()
    mock.files["config.json"] = "{}"
    mock.json = { wifi_pass = "secret123" }
    local c = config.load()
    assert.equals("secret123", c.wifi_pass)
    assert.equals(6, c.channel)
  end)

  it("falls back to defaults when the file is corrupt", function()
    mock.files["config.json"] = "garbage"
    mock.json = "not a table"
    assert.equals("", config.load().wifi_pass)
  end)

  it("saves through a temporary file", function()
    config.save({ ssid = "X" })
    assert.truthy(mock.files["config.json"])
    assert.is_nil(mock.files["config.tmp"])
  end)
end)

describe("settings endpoints", function()
  local httpd, relay, cfg

  local function post(path, body, auth)
    mock.json = body or {}
    local sock = { sent = {} }
    function sock:send(d) self.sent[#self.sent + 1] = d end
    function sock:close() self.closed = true end
    function sock:on(_, cb) self.cb = cb end
    httpd.handle(sock, { method = "POST", path = path, body = "{}", auth = auth }, cfg)
    while not sock.closed and sock.cb do sock.cb(sock) end
    return table.concat(sock.sent)
  end

  local function restart_pending()
    return next(mock.timers) ~= nil
  end

  before_each(function()
    mock.reset()
    for _, m in ipairs({ "relay", "player", "job", "httpd", "config" }) do package.loaded[m] = nil end
    cfg = require("config").load()
    relay = require("relay")
    relay.init(cfg)
    httpd = require("httpd")
  end)

  it("rejects a Wi-Fi password shorter than 8 characters", function()
    assert.truthy(post("/api/config", { wifi_pass = "short" }):find("400", 1, true))
    assert.equals("", cfg.wifi_pass)
    assert.is_nil(mock.files["config.json"])
  end)

  it("sets a Wi-Fi password, saves, and restarts the access point", function()
    assert.truthy(post("/api/config", { wifi_pass = "longenough" }):find("200 OK", 1, true))
    assert.equals("longenough", cfg.wifi_pass)
    assert.truthy(mock.files["config.json"])
    assert.is_true(restart_pending())
  end)

  it("opens the network again on request", function()
    cfg.wifi_pass = "longenough"
    post("/api/config", { wifi_open = true })
    assert.equals("", cfg.wifi_pass)
  end)

  it("sets and clears the web login without restarting", function()
    post("/api/config", { ui_pass = "x" })
    assert.equals("b64:orion:x", cfg.ui_auth)
    assert.is_false(restart_pending())
    assert.truthy(post("/api/config", { ui_clear = true }):find("401", 1, true), "login now required")
    post("/api/config", { ui_clear = true }, "b64:orion:x")
    assert.equals("", cfg.ui_auth)
  end)

  it("applies output polarity and LED mirroring at once", function()
    mock.out, mock.led = {}, {}
    post("/api/config", { active_low = false, led_mirror = false })
    assert.is_false(cfg.active_low)
    assert.is_false(cfg.led_mirror)
    assert.same({ gpio.LOW }, mock.out) -- re-initialised: active-high, off
    assert.is_false(restart_pending())
  end)

  it("clamps the shortest segment and cleans the call sign", function()
    post("/api/config", { min_unit = 5, callsign = "s2-abc/p!" })
    assert.equals(10, cfg.min_unit)
    assert.equals("S2ABC/P", cfg.callsign)
  end)

  it("rejects an SSID over 32 characters", function()
    assert.truthy(post("/api/config", { ssid = string.rep("x", 33) }):find("400", 1, true))
  end)

  it("factory reset erases the settings and restarts", function()
    mock.files["config.json"] = "{}"
    post("/api/factory")
    assert.is_nil(mock.files["config.json"])
    assert.is_true(restart_pending())
  end)
end)
