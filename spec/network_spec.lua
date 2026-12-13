-- dns.lua (captive portal) and httpd.lua (parsing and request handling)

local mock = nodemcu_mock

describe("captive DNS", function()
  local dns = require("dns")
  local function query(qtype)
    return "\18\52\1\0\0\1\0\0\0\0\0\0" .. "\1a\3com\0" .. "\0" .. string.char(qtype) .. "\0\1"
  end

  it("answers A queries with 192.168.4.1", function()
    local q = query(1)
    local r = dns.answer(q)
    assert.equals("\18\52", r:sub(1, 2))
    assert.equals("\192\168\4\1", r:sub(-4))
    assert.equals(#q + 16, #r)
  end)

  it("answers other types with no records", function()
    assert.equals("\0\0", dns.answer(query(28)):sub(7, 8))
  end)

  it("ignores responses and short packets", function()
    assert.is_nil(dns.answer("\18\52\129\128" .. string.rep("\0", 20)))
    assert.is_nil(dns.answer("short"))
  end)
end)

describe("HTTP parsing", function()
  local httpd = require("httpd")

  it("waits for complete headers and body", function()
    assert.is_nil(httpd.parse("GET / HTTP/1.1\r\nHost: x\r\n"))
    local post = "POST /api/send HTTP/1.1\r\nContent-Length: 7\r\n\r\n{\"a\":1"
    assert.is_nil(httpd.parse(post))
    local r = httpd.parse(post .. "}")
    assert.equals("POST", r.method)
    assert.equals("/api/send", r.path)
    assert.equals('{"a":1}', r.body)
  end)

  it("strips the query string and reads Basic auth", function()
    local r = httpd.parse("GET /api/status?x=1 HTTP/1.1\r\nAuthorization: Basic b3Jpb246eA==\r\n\r\n")
    assert.equals("/api/status", r.path)
    assert.equals("b3Jpb246eA==", r.auth)
  end)

  it("rejects oversize and malformed requests", function()
    assert.is_false(httpd.parse("POST / HTTP/1.1\r\nContent-Length: 99999\r\n\r\n"))
    assert.is_false(httpd.parse(string.rep("x", 5000)))
    assert.is_false(httpd.parse("\r\n\r\n"))
  end)
end)

describe("HTTP request handling", function()
  local httpd, relay

  -- A fake connection that records everything sent on it, and pulls the
  -- next chunk whenever the server's "sent" callback asks for it.
  local function request(method, path, body, cfg)
    mock.json = body or {}
    local sock = { sent = {} }
    function sock:send(d) self.sent[#self.sent + 1] = d end
    function sock:close() self.closed = true end
    function sock:on(_, cb) self.cb = cb end
    httpd.handle(sock, { method = method, path = path, body = "{}" },
      cfg or { ui_auth = "", min_unit = 40 })
    while not sock.closed and sock.cb do sock.cb(sock) end
    return table.concat(sock.sent), sock
  end

  before_each(function()
    mock.reset()
    for _, m in ipairs({ "relay", "player", "job", "httpd" }) do package.loaded[m] = nil end
    relay = require("relay")
    relay.init({ active_low = true })
    httpd = require("httpd")
  end)

  it("serves the gzipped page from the www chunks", function()
    local r = request("GET", "/")
    assert.truthy(r:find("Content-Encoding: gzip", 1, true))
    assert.truthy(r:find("Content-Length: 7\r\n", 1, true))
    assert.equals("abcdefg", r:sub(-7))
  end)

  it("switches a manual 'on' off after 10 s", function()
    assert.truthy(request("POST", "/api/manual", { on = true }):find("200 OK"))
    assert.is_true(relay.get())
    assert.equals(10000, mock.tick())
    assert.is_false(relay.get())
  end)

  it("cancels the cut-off on manual 'off'", function()
    request("POST", "/api/manual", { on = true })
    request("POST", "/api/manual", { on = false })
    assert.is_nil(next(mock.timers))
  end)

  it("does not let a pending cut-off interrupt a transmission", function()
    request("POST", "/api/manual", { on = true })
    request("POST", "/api/send", { mode = "light", light = { kind = "F" }, ["repeat"] = 0 })
    for _ = 1, 15 do assert.equals(1000, mock.tick()) end
    assert.is_true(relay.get())
    request("POST", "/api/stop")
    assert.is_false(relay.get())
  end)

  it("serves the system facts as JSON", function()
    local r = request("GET", "/api/sys")
    assert.truthy(r:find("200 OK", 1, true))
    assert.truthy(r:find("application/json", 1, true))
  end)

  it("reports bad transmissions as 400 with a clean message", function()
    local r = request("POST", "/api/send", { mode = "nope", text = "x" })
    assert.truthy(r:find("400 Bad Request", 1, true))
  end)

  it("requires the login once a password is set", function()
    local r = request("GET", "/api/status", nil, { ui_auth = "b64:orion:x" })
    assert.truthy(r:find("401", 1, true))
  end)

  it("redirects unknown pages to the UI (captive portal)", function()
    local r = request("GET", "/generate_204")
    assert.truthy(r:find("302 Found", 1, true))
    assert.truthy(r:find("Location: http://192.168.4.1/", 1, true))
  end)
end)
