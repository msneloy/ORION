-- player.lua (timing) and relay.lua (GPIO0 output, GPIO2 LED mirror)

local mock = nodemcu_mock
local pieces = require("support").pieces

describe("relay", function()
  local relay

  before_each(function()
    mock.reset()
    package.loaded.relay = nil
    relay = require("relay")
  end)

  it("ignores set() before init()", function()
    relay.set(true)
    assert.same({}, mock.out)
  end)

  it("starts off: HIGH when active-low", function()
    relay.init({ active_low = true })
    assert.same({ gpio.HIGH }, mock.out)
    assert.is_false(relay.get())
  end)

  it("drives an active-high output", function()
    relay.init({ active_low = false })
    relay.set(true)
    assert.same({ gpio.LOW, gpio.HIGH }, mock.out)
  end)

  it("mirrors the output on the active-low blue LED", function()
    relay.init({ active_low = true, led_mirror = true })
    relay.set(true)
    relay.set(false)
    assert.same({ 1, 0, 1 }, mock.out)
    assert.same({ 1, 0, 1 }, mock.led)
  end)

  it("leaves the LED alone when mirroring is off", function()
    relay.init({ active_low = true, led_mirror = false })
    relay.set(true)
    assert.same({}, mock.led)
  end)

  it("counts OFF to ON switches, not repeated writes", function()
    relay.init({ active_low = true })
    for _ = 1, 3 do
      relay.set(true)
      relay.set(true)
      relay.set(false)
    end
    assert.equals(3, relay.switches)
  end)
end)

describe("player", function()
  local relay, player

  before_each(function()
    mock.reset()
    package.loaded.relay, package.loaded.player = nil, nil
    relay = require("relay")
    player = require("player")
    relay.init({ active_low = true })
    mock.out = {}
  end)

  it("plays segments and stops after the repeat count", function()
    player.play(pieces("A", "g"), 2, 100, 2, 0) -- on 1, off 7, twice
    assert.same({ 100, 700, 100, 700 }, mock.run())
    assert.same({ 0, 1, 0, 1 }, mock.out) -- active-low: LOW = on
    assert.equals("idle", player.state)
  end)

  it("pauses between repeats and stops cleanly", function()
    player.play(pieces("AaA"), 1, 50, 0, 2000)
    assert.equals("sending", player.state)
    for _ = 1, 3 do assert.equals(50, mock.tick()) end
    assert.equals("gap", player.state)
    assert.equals(2000, mock.tick())
    player.stop()
    assert.is_nil(next(mock.timers))
    assert.is_false(relay.get())
  end)

  it("merges same-level segments across pieces and skips empty pieces", function()
    player.play(pieces("Aa", "", "bC", "Dz"), 4, 10, 1, 0)
    assert.same({ 10, 30, 70, 260 }, mock.run()) -- on1 | off1+2 | on3+4 | off26
    assert.equals(4, player.pos)
    assert.equals(4, player.len)
  end)

  it("schedules against deadlines, absorbing latency and clock wrap", function()
    mock.latency = 3000 -- every callback runs 3 ms late
    mock.now = 2147483648 - 150000 -- tmr.now() wraps 150 ms in
    player.play(pieces("JjJj"), 1, 10, 1, 0)
    assert.same({ 100, 97, 97, 97 }, mock.run())
  end)

  it("refuses a message with nothing to send", function()
    assert.has_error(function() player.play(pieces("", ""), 2, 10, 1, 0) end)
    assert.equals("idle", player.state)
  end)
end)
